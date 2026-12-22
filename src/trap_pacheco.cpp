/* ===========================================================================
 *  trap_pacheco.cpp
 *  ---------------------------------------------------------------------------
 *  PROPUESTA 1 - DESCOMPOSICION POR BLOQUES CONTIGUOS
 *
 *  Integra  f(x) = x * sin^2(x)  sobre [0, 10000]  por la regla del trapecio
 *  compuesta, repartiendo el intervalo en P subintervalos contiguos, uno por
 *  proceso MPI.
 *
 *  FUNDAMENTO EN LA LITERATURA
 *  ---------------------------
 *  Estructura del algoritmo (funcion Trap, local_a, local_b, local_n):
 *      Pacheco, P. "An Introduction to Parallel Programming",
 *      Morgan Kaufmann. Seccion 3.3.2, pp. 100 y ss.
 *
 *  Regla del trapecio compuesta y su error de truncamiento:
 *      Burden, R. & Faires, J.D. "Analisis Numerico",
 *      Seccion 4.4 "Composite Numerical Integration", Teorema 4.5.
 *
 *  Descomposicion por bloques como caso particular de las distribuciones
 *  ciclicas por bloques ("A block distribution is a special case in which
 *  block size is n/p"):
 *      Grama, A., Gupta, A., Karypis, G. & Kumar, V.
 *      "Introduction to Parallel Computing", 2a ed., Addison Wesley 2003,
 *      Cap. 3, seccion "Cyclic and Block Cyclic Distributions".
 *
 *  NOTAS DE DISENO
 *  ---------------
 *  - El rank 0 calcula su propio subintervalo igual que los demas: no es un
 *    coordinador ocioso. Su unico trabajo extra es imprimir al final.
 *  - Requiere n divisible entre P (condicion del algoritmo de Pacheco). Con
 *    n multiplo de 60 se cumple para P = 1,2,3,4,5 sin logica de residuo.
 *  - Se usa 'long long' porque n ~ 4.2e9 desborda un int de 32 bits.
 *  - No se usa MPI_Bcast: mpirun replica argv a todos los procesos.
 *  - El cronometro interno arranca DESPUES de un MPI_Barrier, para no medir
 *    el desfase de lanzamiento entre nodos.
 *
 *  Compilacion:  mpic++ -O2 -std=c++11 -o trap_pacheco trap_pacheco.cpp -lm
 *  Uso:          mpirun -np <P> -hostfile hosts5.txt -bynode ./trap_pacheco <n>
 * ===========================================================================*/

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cerrno>
#include <cmath>
#include <sys/time.h>
#include <mpi.h>

/* ----------------------------- El problema ------------------------------- */
static const double A_INF = 0.0;        /* limite inferior de integracion    */
static const double B_SUP = 10000.0;    /* limite superior de integracion    */

/* Integrando:  f(x) = x * sin^2(x)   (no lineal, oscilante, siempre >= 0)   */
static inline double f(double x)
{
    double s = std::sin(x);
    return x * s * s;
}

/* Primitiva exacta:  F(x) = x^2/4 - x*sin(2x)/4 - cos(2x)/8
 * Verificada por derivacion: F'(x) = (x/2)(1 - cos 2x) = x*sin^2(x)
 * Sirve para validar el resultado numerico.                                 */
static double F(double x)
{
    return x * x / 4.0
         - x * std::sin(2.0 * x) / 4.0
         - std::cos(2.0 * x) / 8.0;
}

/* ---------------------------------------------------------------------------
 *  Trap - regla del trapecio compuesta sobre un subintervalo local.
 *
 *  Estructura segun Pacheco (IPP 3.3.2): los extremos del subintervalo LOCAL
 *  llevan medio peso; los puntos interiores, peso completo. Al sumar los P
 *  resultados parciales, los puntos frontera compartidos entre dos procesos
 *  vecinos reciben 1/2 + 1/2 = 1, que es el peso correcto. Los extremos
 *  reales del intervalo global (A_INF y B_SUP) quedan con 1/2, tambien
 *  correcto. La contiguidad de los bloques es lo que hace que esto cuadre.
 *
 *  Evaluaciones de f: local_n + 1 por proceso  ->  n + P en total.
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
    int rank, P;

    MPI_Init(&argc, &argv);
    MPI_Comm_rank(MPI_COMM_WORLD, &rank);
    MPI_Comm_size(MPI_COMM_WORLD, &P);

    /* ------------------------- Argumentos ------------------------------- */
    if (argc < 2) {
        if (rank == 0) {
            std::fprintf(stderr, "uso: %s <n_trapecios>\n", argv[0]);
            std::fprintf(stderr, "     n debe ser divisible entre el numero de procesos\n");
        }
        MPI_Finalize();
        return 1;
    }

    /* Parseo robusto: strtoll distingue basura ("abc") de un cero legitimo y
     * detecta desbordamiento. atoll no hace ninguna de las dos cosas.        */
    char *endp = NULL;
    errno = 0;
    long long n = std::strtoll(argv[1], &endp, 10);

    if (endp == argv[1] || *endp != '\0') {
        if (rank == 0)
            std::fprintf(stderr, "ERROR: '%s' no es un entero valido\n", argv[1]);
        MPI_Finalize();
        return 1;
    }
    if (errno == ERANGE) {
        if (rank == 0)
            std::fprintf(stderr, "ERROR: '%s' se sale del rango de long long\n", argv[1]);
        MPI_Finalize();
        return 1;
    }
    if (n <= 0) {
        if (rank == 0)
            std::fprintf(stderr, "ERROR: n debe ser positivo (recibido %lld)\n", n);
        MPI_Finalize();
        return 1;
    }
    if (n % (long long)P != 0) {
        if (rank == 0) {
            std::fprintf(stderr,
                "ERROR: n=%lld no es divisible entre P=%d.\n"
                "       La descomposicion por bloques de Pacheco lo requiere.\n"
                "       Usa un n multiplo de 60 (p.ej. 4200000000).\n", n, P);
        }
        MPI_Finalize();
        return 1;
    }

    /* --------------------- Descomposicion por bloques -------------------- */
    double    h       = (B_SUP - A_INF) / (double)n;   /* ancho del trapecio */
    long long local_n = n / (long long)P;              /* trapecios por proceso */
    double    local_a = A_INF + (double)((long long)rank * local_n) * h;
    double    local_b = local_a + (double)local_n * h;

#ifdef DEBUG
    /* Binario de verificacion: imprime que le toco a cada proceso.
     * NUNCA se compila asi el binario de medicion.                          */
    {
        long long ini = (long long)rank * local_n;
        long long fin = ini + local_n - 1;
        std::printf("[pacheco] rank %d: trapecios %lld..%lld  (local_n=%lld, "
                    "local_a=%.6f, local_b=%.6f)\n",
                    rank, ini, fin, local_n, local_a, local_b);
        std::fflush(stdout);
    }
#endif

    /* ===================== VENTANA CRONOMETRADA ========================== */
    struct timeval tv2, tv3;

    MPI_Barrier(MPI_COMM_WORLD);          /* todos listos antes de arrancar  */

    double w0 = MPI_Wtime();
    if (rank == 0) gettimeofday(&tv2, NULL);        /* <<< MARCA M2 >>>      */

    double local_int = Trap(local_a, local_b, local_n, h);

    double total = 0.0;
    MPI_Reduce(&local_int, &total, 1, MPI_DOUBLE, MPI_SUM, 0, MPI_COMM_WORLD);

    if (rank == 0) gettimeofday(&tv3, NULL);        /* <<< MARCA M3 >>>      */
    double w1 = MPI_Wtime();
    /* ===================== FIN VENTANA CRONOMETRADA ====================== */

    if (rank == 0) {
        double t_computo  = (double)(tv3.tv_sec - tv2.tv_sec)
                          + (double)(tv3.tv_usec - tv2.tv_usec) / 1e6;
        double t_mpiwtime = w1 - w0;

        double exacto   = F(B_SUP) - F(A_INF);
        double err_rel  = std::fabs(total - exacto) / std::fabs(exacto);

        /* Linea parseable por el script de benchmark:
         * propuesta,P,n,M2,M3,t_computo,t_mpiwtime,area,error_rel           */
        std::printf("pacheco,%d,%lld,%ld.%06ld,%ld.%06ld,%.6f,%.6f,%.17g,%.6e\n",
                    P, n,
                    (long)tv2.tv_sec, (long)tv2.tv_usec,
                    (long)tv3.tv_sec, (long)tv3.tv_usec,
                    t_computo, t_mpiwtime,
                    total, err_rel);
        std::fflush(stdout);
    }

    MPI_Finalize();
    return 0;
}
