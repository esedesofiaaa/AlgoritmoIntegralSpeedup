#!/usr/bin/env bash
#  Compila la PROPUESTA 2 (ciclica de trapecios completos, Quinn cap. 5).
set -e
cd "$(dirname "$0")/.."
source scripts/flags.sh
mkdir -p bin

echo "Compilando propuesta 2 (ciclica / trapecios completos)"
echo "  banderas: $CXXFLAGS $LDFLAGS"

$CXX $CXXFLAGS          -o bin/trap_ciclica       src/trap_ciclica.cpp $LDFLAGS
$CXX $CXXFLAGS -DDEBUG  -o bin/trap_ciclica_debug src/trap_ciclica.cpp $LDFLAGS

echo "  -> bin/trap_ciclica"
echo "  -> bin/trap_ciclica_debug"
