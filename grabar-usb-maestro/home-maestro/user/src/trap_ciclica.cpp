/* ===========================================================================
 *  trap_ciclica.cpp
 *  ---------------------------------------------------------------------------
 *  PROPUESTA 2 - DESCOMPOSICION CICLICA (INTERLEAVED) DE TRAPECIOS COMPLETOS
 *
 *  Integra  f(x) = x * sin^2(x)  sobre [0, 10000]  por la regla del trapecio,
 *  tratando cada trapecio como un objeto geometrico completo e independiente
 *  y repartiendo los n trapecios entre los P procesos en round-robin.
 *
 *  FUNDAMENTO EN LA LITERATURA
 *  ---------------------------
 *  Descomposicion ciclica ("interleaved"), contrastada explicitamente contra
 *  la descomposicion por bloques:
 *      Quinn, M.J. "Parallel Programming in C with MPI and OpenMP",
 *      McGraw-Hill 2003/2004. Cap. 5, "Data Decomposition Options":
 *         "Interleaved (cyclic): easy to determine owner of each index"
 *         "Block: balances loads"
 *
 *  Marco teorico que unifica ambas ("A cyclic distribution is a special case
 *  in which block size is one"):
 *      Grama, A., Gupta, A., Karypis, G. & Kumar, V.
 *      "Introduction to Parallel Computing", 2a ed., Addison Wesley 2003,
 *      Cap. 3, seccion "Cyclic and Block Cyclic Distributions".
 *
 *  Precedente de reparto ciclico en integracion numerica con MPI
 *  (for i = myid+1; i <= n; i += numprocs):
 *      Gropp, W., Lusk, E. & Skjellum, A. "Using MPI", MIT Press.
 *      Programa cpi.c, distribuido con MPICH.
 *
 *  Regla del trapecio simple  area_i = h*(f(x_i) + f(x_{i+1}))/2:
 *      Burden, R. & Faires, J.D. "Analisis Numerico", Seccion 4.4.
 *
 *  POR QUE NO HAY TRATAMIENTO ESPECIAL DE LOS EXTREMOS
 *  ---------------------------------------------------
 *  Cada trapecio se calcula completo, con sus dos lados. Al sumar los n
 *  trapecios, los puntos interiores aparecen dos veces (son lado derecho de
 *  un trapecio y lado izquierdo del siguiente) aportando h/2 cada vez, es
 *  decir h en total; los extremos A_INF y B_SUP aparecen una sola vez,
 *  aportando h/2. Los medios-pesos de los extremos EMERGEN SOLOS de la
 *  propia suma:
 *
 *      SUM_i h/2*(f_i + f_{i+1}) = h*[ f_0/2 + f_1 + ... + f_{n-1} + f_n/2 ]
 *
 *  Por eso el reparto puede ser cualquiera (ciclico, por bloques, aleatorio)
 *  sin romper la formula: no hay fronteras compartidas entre procesos, cada
 *  trapecio pertenece por completo a un unico proceso.
 *
 *  COSTE: 2 evaluaciones de f por trapecio -> 2n en total, frente a las n+P
 *  de la descomposicion por bloques. Esa redundancia es una consecuencia
 *  estructural de la descomposicion ciclica, no un defecto de implementacion:
 *  los trapecios vecinos viven en procesos distintos y no pueden compartir
 *  la evaluacion del punto frontera.
 *
 *  NOTAS DE DISENO
 *  ---------------
 *  - El rank 0 calcula su parte igual que los demas.
 *  - NO requiere que n sea divisible entre P: el reparto ciclico absorbe el
 *    residuo automaticamente. Se usa el mismo n que la otra propuesta solo
 *    para que las mediciones sean comparables.
 *  - 'long long' obligatorio: n ~ 4.2e9 desborda un int de 32 bits.
 *  - El cronometro interno arranca DESPUES de un MPI_Barrier.
 *
 *  Compilacion:  mpic++ -O2 -std=c++11 -o trap_ciclica trap_ciclica.cpp -lm
 *  Uso:          mpirun -np <P> -hostfile hosts5.txt -bynode ./trap_ciclica <n>
 * ===========================================================================*/

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cerrno>
#include <cmath>
#include <sys/time.h>
#include <mpi.h>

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
    int rank, P;

    MPI_Init(&argc, &argv);
    MPI_Comm_rank(MPI_COMM_WORLD, &rank);
    MPI_Comm_size(MPI_COMM_WORLD, &P);

    /* ------------------------- Argumentos ------------------------------- */
    if (argc < 2) {
        if (rank == 0) std::fprintf(stderr, "uso: %s <n_trapecios>\n", argv[0]);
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

    double h = (B_SUP - A_INF) / (double)n;

#ifdef DEBUG
    /* Binario de verificacion: lista los indices que toma cada proceso.     */
    {
        /* La cuenta se calcula en O(1); NO se recorren los n/P indices.
         * Antes este bucle recorria todos los indices solo para contarlos,
         * lo que con n=4.2e9 costaba ~1 s inutil en el binario de depuracion. */
        long long cuenta = (n - (long long)rank + (long long)P - 1) / (long long)P;
        if (cuenta < 0) cuenta = 0;

        long long mostrados = (cuenta < 40) ? cuenta : 40;

        std::printf("[ciclica] rank %d: trapecios", rank);
        long long k = 0;
        for (long long i = (long long)rank; i < n && k < mostrados; i += (long long)P) {
            std::printf(" %lld", i);
            k++;
        }
        if (cuenta > mostrados) std::printf(" ...");
        std::printf("   (%lld en total)\n", cuenta);
        std::fflush(stdout);
    }
#endif

    /* ===================== VENTANA CRONOMETRADA ========================== */
    struct timeval tv2, tv3;

    MPI_Barrier(MPI_COMM_WORLD);

    double w0 = MPI_Wtime();
    if (rank == 0) gettimeofday(&tv2, NULL);        /* <<< MARCA M2 >>>      */

    /* ------------------- Reparto ciclico de trapecios --------------------
     * El proceso 'rank' se queda con los trapecios rank, rank+P, rank+2P...
     * Para cada uno suma sus DOS lados; el factor h/2 se saca fuera y lo
     * aplica el rank 0 al final (simple factor comun, no un caso especial).
     * -------------------------------------------------------------------- */
    double suma_local = 0.0;

    for (long long i = (long long)rank; i < n; i += (long long)P) {
        double xi   = A_INF + (double)i * h;          /* lado izquierdo      */
        double xi1  = A_INF + (double)(i + 1) * h;    /* lado derecho        */
        suma_local += f(xi) + f(xi1);
    }

    double total = 0.0;
    MPI_Reduce(&suma_local, &total, 1, MPI_DOUBLE, MPI_SUM, 0, MPI_COMM_WORLD);

    if (rank == 0) gettimeofday(&tv3, NULL);        /* <<< MARCA M3 >>>      */
    double w1 = MPI_Wtime();
    /* ===================== FIN VENTANA CRONOMETRADA ====================== */

    if (rank == 0) {
        double area = total * h / 2.0;              /* factor comun          */

        double t_computo  = (double)(tv3.tv_sec - tv2.tv_sec)
                          + (double)(tv3.tv_usec - tv2.tv_usec) / 1e6;
        double t_mpiwtime = w1 - w0;

        double exacto  = F(B_SUP) - F(A_INF);
        double err_rel = std::fabs(area - exacto) / std::fabs(exacto);

        std::printf("ciclica,%d,%lld,%ld.%06ld,%ld.%06ld,%.6f,%.6f,%.17g,%.6e\n",
                    P, n,
                    (long)tv2.tv_sec, (long)tv2.tv_usec,
                    (long)tv3.tv_sec, (long)tv3.tv_usec,
                    t_computo, t_mpiwtime,
                    area, err_rel);
        std::fflush(stdout);
    }

    MPI_Finalize();
    return 0;
}
