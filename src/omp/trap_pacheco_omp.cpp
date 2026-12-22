/* ===========================================================================
 *  trap_pacheco_omp.cpp
 *  ---------------------------------------------------------------------------
 *  PROPUESTA 1 - DESCOMPOSICION POR BLOQUES CONTIGUOS  (version OpenMP)
 *
 *  Migracion de src/trap_pacheco.cpp de MPI a OpenMP. El algoritmo es el
 *  mismo: el intervalo se reparte en P subintervalos contiguos, ahora uno por
 *  HILO en vez de uno por proceso, y cada hilo aplica la funcion Trap a su
 *  subintervalo. Solo cambia el mecanismo de paralelismo:
 *
 *      MPI                               OpenMP
 *      -------------------------------   -----------------------------------
 *      P procesos (mpirun -np P)         P hilos (OMP_NUM_THREADS=P)
 *      rank = MPI_Comm_rank              t = omp_get_thread_num()
 *      memoria separada por proceso      memoria compartida entre hilos
 *      MPI_Reduce(..., MPI_SUM, ...)     clausula reduction(+:total)
 *      MPI_Barrier antes de cronometrar  pool de hilos creado antes (ver abajo)
 *
 *  FUNDAMENTO EN LA LITERATURA
 *  ---------------------------
 *  Misma estructura (Trap, local_a, local_b, local_n) en sus dos versiones:
 *      Pacheco, P. "An Introduction to Parallel Programming", Morgan Kaufmann.
 *      Seccion 3.3.2 (MPI) y seccion 5.2 "The trapezoidal rule" (OpenMP),
 *      con la suma final por reduccion (seccion 5.4).
 *  Directivas y semantica de reduction, num_threads y afinidad:
 *      OpenMP API Specification 6.0 (2024).
 *
 *  POR QUE EL REPARTO ES MANUAL Y NO '#pragma omp for'
 *  ---------------------------------------------------
 *  Un 'omp for schedule(static)' sobre los n+1 puntos tambien daria bloques
 *  contiguos, pero evaluaria f n+1 veces en vez de n+P: cambiaria el
 *  algoritmo. Se conserva el de Pacheco tal cual (cada hilo evalua los dos
 *  extremos de su tramo), para que la comparacion con la version MPI sea del
 *  MISMO algoritmo con otro mecanismo de paralelismo.
 *
 *  NOTAS DE DISENO
 *  ---------------
 *  - Requiere n divisible entre P, igual que la version MPI.
 *  - El numero de hilos lo fija OMP_NUM_THREADS. Se desactiva el ajuste
 *    dinamico (omp_set_dynamic(0)) y se verifica que se obtuvieron
 *    EXACTAMENTE P hilos: si el runtime diera menos, el speedup seria falso.
 *  - Se crea el pool de hilos con una region paralela vacia ANTES de
 *    cronometrar. Es el equivalente de MPI_Init: un coste de arranque que
 *    no pertenece al algoritmo. Asi la marca M2 se toma con los hilos ya
 *    creados y la ventana M2-M3 mide el reparto, el calculo y la reduccion.
 *  - La afinidad (que hilo va a que nucleo) NO se fija en el codigo: la fijan
 *    OMP_PLACES y OMP_PROC_BIND desde los scripts, que son estandar OpenMP.
 *  - Mismo formato de salida que la version MPI, para reutilizar el analisis.
 *
 *  Compilacion:  g++ -O2 -std=c++11 -fopenmp -o trap_pacheco_omp trap_pacheco_omp.cpp -lm
 *  Uso:          OMP_NUM_THREADS=<P> OMP_PLACES=... OMP_PROC_BIND=close ./trap_pacheco_omp <n>
 * ===========================================================================*/

#include <cstdio>
#include <cstdlib>
#include <cerrno>
#include <cmath>
#include <sys/time.h>
#include <omp.h>
#if defined(DEBUG) && defined(__linux__)
#include <sched.h>
#endif

/* ----------------------------- El problema ------------------------------- */
static const double A_INF = 0.0;        /* limite inferior de integracion    */
static const double B_SUP = 10000.0;    /* limite superior de integracion    */

/* Integrando:  f(x) = x * sin^2(x)                                          */
static inline double f(double x)
{
    double s = std::sin(x);
    return x * s * s;
}

/* Primitiva exacta:  F(x) = x^2/4 - x*sin(2x)/4 - cos(2x)/8
 * Sirve para medir el error de cada corrida.                                */
static double F(double x)
{
    return x * x / 4.0
         - x * std::sin(2.0 * x) / 4.0
         - std::cos(2.0 * x) / 8.0;
}

/* ---------------------------------------------------------------------------
 *  Trap - regla del trapecio compuesta sobre un subintervalo local.
 *  Identica a la version MPI: los extremos del subintervalo llevan medio
 *  peso; al sumar los P resultados, las fronteras entre hilos vecinos
 *  reciben 1/2 + 1/2 = 1.
 * ------------------------------------------------------------------------- */
static double Trap(double local_a, double local_b, long long local_n, double h)
{
    double integral = (f(local_a) + f(local_b)) / 2.0;

    for (long long i = 1; i <= local_n - 1; i++) {
        integral += f(local_a + (double)i * h);
    }

    return integral * h;
}

int main(int argc, char **argv)
{
    /* ------------------------- Argumentos ------------------------------- */
    if (argc < 2) {
        std::fprintf(stderr, "uso: %s <n_trapecios>\n", argv[0]);
        std::fprintf(stderr, "     n debe ser divisible entre el numero de hilos\n");
        return 1;
    }

    char *endp = NULL;
    errno = 0;
    long long n = std::strtoll(argv[1], &endp, 10);
    if (endp == argv[1] || *endp != '\0') {
        std::fprintf(stderr, "ERROR: '%s' no es un entero valido\n", argv[1]);
        return 1;
    }
    if (errno == ERANGE) {
        std::fprintf(stderr, "ERROR: '%s' se sale del rango de long long\n", argv[1]);
        return 1;
    }
    if (n <= 0) {
        std::fprintf(stderr, "ERROR: n debe ser positivo (recibido %lld)\n", n);
        return 1;
    }

    omp_set_dynamic(0);                     /* exactamente los hilos pedidos */
    int P = omp_get_max_threads();

    if (n % (long long)P != 0) {
        std::fprintf(stderr,
            "ERROR: n=%lld no es divisible entre P=%d hilos.\n"
            "       La descomposicion por bloques de Pacheco lo requiere.\n", n, P);
        return 1;
    }

    double    h       = (B_SUP - A_INF) / (double)n;   /* ancho del trapecio */
    long long local_n = n / (long long)P;              /* trapecios por hilo */

    /* ---- Arranque del pool de hilos (equivale a MPI_Init): fuera del reloj */
    int hilos_reales = 0;
    #pragma omp parallel
    {
        #pragma omp single
        hilos_reales = omp_get_num_threads();
    }
    if (hilos_reales != P) {
        std::fprintf(stderr, "ERROR: se pidieron %d hilos y el runtime dio %d\n",
                     P, hilos_reales);
        return 1;
    }

#ifdef DEBUG
    /* Binario de verificacion: tramo de cada hilo y nucleo donde corre.     */
    #pragma omp parallel
    {
        int t = omp_get_thread_num();
        long long ini = (long long)t * local_n;
        int cpu = -1;
#ifdef __linux__
        cpu = sched_getcpu();
#endif
        #pragma omp critical
        {
            std::printf("[pacheco] hilo %d (cpu %d): trapecios %lld..%lld  (local_n=%lld)\n",
                        t, cpu, ini, ini + local_n - 1, local_n);
            std::fflush(stdout);
        }
    }
#endif

    /* ===================== VENTANA CRONOMETRADA ========================== */
    struct timeval tv2, tv3;
    double total = 0.0;

    double w0 = omp_get_wtime();
    gettimeofday(&tv2, NULL);                       /* <<< MARCA M2 >>>      */

    #pragma omp parallel reduction(+:total)
    {
        int       t       = omp_get_thread_num();
        double    local_a = A_INF + (double)((long long)t * local_n) * h;
        double    local_b = local_a + (double)local_n * h;
        total += Trap(local_a, local_b, local_n, h);
    }   /* barrera implicita: aqui termina la reduccion de los P parciales   */

    gettimeofday(&tv3, NULL);                       /* <<< MARCA M3 >>>      */
    double w1 = omp_get_wtime();
    /* ===================== FIN VENTANA CRONOMETRADA ====================== */

    double t_computo = (double)(tv3.tv_sec - tv2.tv_sec)
                     + (double)(tv3.tv_usec - tv2.tv_usec) / 1e6;
    double t_ompwtime = w1 - w0;

    double exacto  = F(B_SUP) - F(A_INF);
    double err_rel = std::fabs(total - exacto) / std::fabs(exacto);

    /* Mismo formato que la version MPI: la columna 7 es omp_get_wtime.    */
    std::printf("pacheco,%d,%lld,%ld.%06ld,%ld.%06ld,%.6f,%.6f,%.17g,%.6e\n",
                P, n,
                (long)tv2.tv_sec, (long)tv2.tv_usec,
                (long)tv3.tv_sec, (long)tv3.tv_usec,
                t_computo, t_ompwtime,
                total, err_rel);
    std::fflush(stdout);
    return 0;
}
