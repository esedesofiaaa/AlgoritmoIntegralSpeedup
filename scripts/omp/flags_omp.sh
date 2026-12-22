#!/usr/bin/env bash
# =============================================================================
#  flags_omp.sh - PUNTO UNICO DE VERDAD para compilar la version OpenMP.
#
#  Mismas banderas que la version MPI (scripts/flags.sh) mas -fopenmp: el
#  compilador es el instrumento de medicion y debe ser el mismo para las dos
#  propuestas. -O2 y no -O3 por la misma razon que en MPI: -O3 podria
#  vectorizar el bucle contiguo de Pacheco pero no el bucle con salto de la
#  ciclica, y se mediria al compilador en vez del patron de acceso.
# =============================================================================
export CXX="g++"
export CXXFLAGS="-O2 -std=c++11 -Wall -Wextra -fopenmp"
export LDFLAGS="-lm"
