#!/usr/bin/env bash
# =============================================================================
#  01_compilar_omp.sh - compila las dos propuestas OpenMP con las mismas
#  banderas (scripts/omp/flags_omp.sh). Deja en bin/omp/ el binario de
#  medicion y el de verificacion (-DDEBUG, imprime el reparto y el nucleo
#  de cada hilo).
# =============================================================================
set -eu
cd "$(dirname "$0")/../.."
. scripts/omp/flags_omp.sh
mkdir -p bin/omp
for prop in pacheco ciclica; do
    echo "Compilando $prop (OpenMP)"
    echo "  banderas: $CXXFLAGS $LDFLAGS"
    $CXX $CXXFLAGS          -o "bin/omp/trap_${prop}_omp"       "src/omp/trap_${prop}_omp.cpp" $LDFLAGS
    $CXX $CXXFLAGS -DDEBUG  -o "bin/omp/trap_${prop}_omp_debug" "src/omp/trap_${prop}_omp.cpp" $LDFLAGS
    echo "  -> bin/omp/trap_${prop}_omp"
    echo "  -> bin/omp/trap_${prop}_omp_debug"
done
