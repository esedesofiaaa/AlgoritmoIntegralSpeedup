/* ===========================================================================
 *  trap_ciclica_omp.cpp
 *  ---------------------------------------------------------------------------
 *  PROPUESTA 2 - DESCOMPOSICION CICLICA DE TRAPECIOS COMPLETOS  (version OpenMP)
 *
 *  Migracion de src/trap_ciclica.cpp de MPI a OpenMP. El algoritmo es el
 *  mismo: el hilo t se queda con los trapecios t, t+P, t+2P... y calcula cada
 *  uno completo, con sus dos lados (2n evaluaciones de f en total).
 *
 *      MPI                               OpenMP
 *      -------------------------------   -----------------------------------
 *      P procesos (mpirun -np P)         P hilos (OMP_NUM_THREADS=P)
 *      rank = MPI_Comm_rank              t = omp_get_thread_num()
 *      for (i = rank; i < n; i += P)     for (i = t; i < n; i += P)
 *      MPI_Reduce(..., MPI_SUM, ...)     clausula reduction(+:suma)
 *
 *  FUNDAMENTO EN LA LITERATURA
 *  ---------------------------
 *  Descomposicion ciclica ("interleaved"):
 *      Quinn, M.J. "Parallel Programming in C with MPI and OpenMP",
 *      McGraw-Hill 2003/2004. Cap. 5, "Data Decomposition Options".
 *      Grama, A. et al. "Introduction to Parallel Computing", 2a ed., cap. 3.
 *  Regla del trapecio simple  area_i = h*(f(x_i) + f(x_{i+1}))/2:
 *      Burden, R. & Faires, J.D. "Analisis Numerico", Seccion 4.4.
 *  Directivas y semantica de reduction y schedule:
 *      OpenMP API Specification 6.0 (2024).
 *
 *  POR QUE EL BUCLE ES MANUAL Y NO '#pragma omp for schedule(static,1)'
 *  -------------------------------------------------------------------
 *  'schedule(static,1)' reparte las iteraciones exactamente en round-robin:
 *  seria equivalente. Se deja el bucle explicito para que el codigo sea
 *  linea a linea el de la version MPI y no dependa de como cada compilador
 *  implemente el schedule. La equivalencia se puede mencionar en la
 *  sustentacion: es la forma idiomatica de escribir lo mismo en OpenMP.
 *
 *  NOTAS DE DISENO
 *  ---------------
 *  - NO requiere n divisible entre P (el reparto ciclico absorbe el residuo).
 *  - omp_set_dynamic(0) y verificacion de que hay EXACTAMENTE P hilos.
 *  - Pool de hilos creado antes de cronometrar (equivale a MPI_Init).
 *  - Afinidad fijada desde fuera con OMP_PLACES / OMP_PROC_BIND.
 *  - 'reduction' da a cada hilo su propia copia de la suma: no hay
 *    escrituras compartidas en el bucle (sin condiciones de carrera ni
 *    falso compartimiento).
 *
 *  Compilacion:  g++ -O2 -std=c++11 -fopenmp -o trap_ciclica_omp trap_ciclica_omp.cpp -lm
 *  Uso:          OMP_NUM_THREADS=<P> OMP_PLACES=... OMP_PROC_BIND=close ./trap_ciclica_omp <n>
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
static const double A_INF = 0.0;
static const double B_SUP = 10000.0;

/* Integrando:  f(x) = x * sin^2(x)                                          */
static inline double f(double x)
{
    double s = std::sin(x);
    return x * s * s;
}

/* Primitiva exacta:  F(x) = x^2/4 - x*sin(2x)/4 - cos(2x)/8                 */
static double F(double x)
{
    return x * x / 4.0
         - x * std::sin(2.0 * x) / 4.0
         - std::cos(2.0 * x) / 8.0;
}

int main(int argc, char **argv)
{
    /* ------------------------- Argumentos ------------------------------- */
    if (argc < 2) {
        std::fprintf(stderr, "uso: %s <n_trapecios>\n", argv[0]);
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

    omp_set_dynamic(0);
    int P = omp_get_max_threads();
    double h = (B_SUP - A_INF) / (double)n;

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
    /* Binario de verificacion: indices de cada hilo y nucleo donde corre.   */
    #pragma omp parallel
    {
        int t = omp_get_thread_num();
        long long cuenta = (n - (long long)t + (long long)P - 1) / (long long)P;
        if (cuenta < 0) cuenta = 0;
        long long mostrados = (cuenta < 40) ? cuenta : 40;
        int cpu = -1;
#ifdef __linux__
        cpu = sched_getcpu();
#endif
        #pragma omp critical
        {
            std::printf("[ciclica] hilo %d (cpu %d): trapecios", t, cpu);
            long long k = 0;
            for (long long i = (long long)t; i < n && k < mostrados; i += (long long)P) {
                std::printf(" %lld", i);
                k++;
            }
            if (cuenta > mostrados) std::printf(" ...");
            std::printf("   (%lld en total)\n", cuenta);
            std::fflush(stdout);
        }
    }
#endif

    /* ===================== VENTANA CRONOMETRADA ========================== */
    struct timeval tv2, tv3;
    double suma = 0.0;

    double w0 = omp_get_wtime();
    gettimeofday(&tv2, NULL);                       /* <<< MARCA M2 >>>      */

    /* ------------------- Reparto ciclico de trapecios --------------------
     * El hilo 't' se queda con los trapecios t, t+P, t+2P... Para cada uno
     * suma sus DOS lados; el factor h/2 se aplica una vez al final.
     * -------------------------------------------------------------------- */
    #pragma omp parallel reduction(+:suma)
    {
        long long t = (long long)omp_get_thread_num();
        for (long long i = t; i < n; i += (long long)P) {
            double xi  = A_INF + (double)i * h;           /* lado izquierdo  */
            double xi1 = A_INF + (double)(i + 1) * h;     /* lado derecho    */
            suma += f(xi) + f(xi1);
        }
    }   /* barrera implicita: aqui termina la reduccion de los P parciales   */

    gettimeofday(&tv3, NULL);                       /* <<< MARCA M3 >>>      */
    double w1 = omp_get_wtime();
    /* ===================== FIN VENTANA CRONOMETRADA ====================== */

    double area = suma * h / 2.0;                   /* factor comun          */

    double t_computo = (double)(tv3.tv_sec - tv2.tv_sec)
                     + (double)(tv3.tv_usec - tv2.tv_usec) / 1e6;
    double t_ompwtime = w1 - w0;

    double exacto  = F(B_SUP) - F(A_INF);
    double err_rel = std::fabs(area - exacto) / std::fabs(exacto);

    std::printf("ciclica,%d,%lld,%ld.%06ld,%ld.%06ld,%.6f,%.6f,%.17g,%.6e\n",
                P, n,
                (long)tv2.tv_sec, (long)tv2.tv_usec,
                (long)tv3.tv_sec, (long)tv3.tv_usec,
                t_computo, t_ompwtime,
                area, err_rel);
    std::fflush(stdout);
    return 0;
}
