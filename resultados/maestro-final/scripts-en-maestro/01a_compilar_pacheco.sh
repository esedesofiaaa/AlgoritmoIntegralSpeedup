#!/usr/bin/env bash
#  Compila la PROPUESTA 1 (bloques contiguos, Pacheco IPP 3.3.2).
#  Genera dos binarios del mismo fuente:
#     trap_pacheco        -> binario de MEDICION (sin ningun printf en el bucle)
#     trap_pacheco_debug  -> binario de VERIFICACION (imprime el reparto)
set -e
cd "$(dirname "$0")/.."
source scripts/flags.sh
mkdir -p bin

echo "Compilando propuesta 1 (bloques / Pacheco)"
echo "  banderas: $CXXFLAGS $LDFLAGS"

$CXX $CXXFLAGS          -o bin/trap_pacheco       src/trap_pacheco.cpp $LDFLAGS
$CXX $CXXFLAGS -DDEBUG  -o bin/trap_pacheco_debug src/trap_pacheco.cpp $LDFLAGS

echo "  -> bin/trap_pacheco"
echo "  -> bin/trap_pacheco_debug"
