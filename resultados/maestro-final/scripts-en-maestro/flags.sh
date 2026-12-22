#!/usr/bin/env bash
# =============================================================================
#  flags.sh - PUNTO UNICO DE VERDAD para las banderas de compilacion.
#
#  Las DOS propuestas deben compilarse EXACTAMENTE con las mismas banderas.
#  El algoritmo es el sujeto del experimento; el compilador es el instrumento
#  de medicion, y un instrumento tiene que ser el mismo para ambos sujetos.
#
#  -O2 (y no -O3) a proposito: -O3 activa vectorizacion automatica agresiva
#  que podria aplicarse al bucle contiguo de Pacheco pero no al bucle con
#  salto de la ciclica. Con -O2 se mide el patron de acceso, no lo listo que
#  es el compilador.
#
#  Cluster fisico (PelicanHPC v6, Debian 13): GCC 14.2. -std=c++11 se
#  mantiene para que el codigo compile igual que en el montaje con VMs
#  (GCC 4.9.2, que usaba C++98 por defecto).
# =============================================================================
export CXX="mpic++"
export CXXFLAGS="-O2 -std=c++11 -Wall -Wextra"
export LDFLAGS="-lm"
