#!/usr/bin/env bash
# =============================================================================
#  entorno_omp.sh - se incluye (". scripts/omp/entorno_omp.sh") desde 02, 03 y
#  04. Define UNA sola forma de lanzar una corrida OpenMP, para que la
#  verificacion, la calibracion y el benchmark usen exactamente la misma
#  configuracion de hilos y afinidad.
#
#    OMP_NUM_THREADS=P      P hilos (P = 1..5)
#    OMP_PLACES=<lista>     un lugar por nucleo fisico P, de lugares.txt
#    OMP_PROC_BIND=close    el hilo t va al lugar t y NO se mueve: P=1 usa la
#                           primera CPU de la lista, P=5 las cinco. Es el
#                           equivalente de '--bind-to core' en la version MPI.
#    OMP_DYNAMIC=false      el runtime no puede dar menos hilos de los pedidos
#
#  Los cuatro son variables de entorno estandar (OpenMP API 6.0, cap. 4).
# =============================================================================
LUGARES_ARCHIVO="$RAIZ/scripts/omp/lugares.txt"
if [ ! -r "$LUGARES_ARCHIVO" ]; then
    echo "ERROR: falta $LUGARES_ARCHIVO. Corre antes scripts/omp/00_preparar_fedora.sh"
    exit 1
fi
OMP_LUGARES=$(cat "$LUGARES_ARCHIVO")

# ejecutar <P> <binario> <n>   -> imprime la linea CSV del programa
ejecutar() {
    OMP_NUM_THREADS="$1" OMP_PLACES="$OMP_LUGARES" OMP_PROC_BIND=close OMP_DYNAMIC=false \
        "$2" "$3"
}
