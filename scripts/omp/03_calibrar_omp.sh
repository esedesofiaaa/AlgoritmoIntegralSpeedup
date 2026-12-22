#!/usr/bin/env bash
# =============================================================================
#  03_calibrar_omp.sh - confirma que n deja cada corrida de P=1 entre 20 y 60 s
#  en el Fedora (sin turbo, ~2,3 GHz). Con n=2,1e9 el diagnostico predijo
#  pacheco ~24 s y ciclica ~49 s (11,55 ns por evaluacion de f).
#
#  Uso:  bash scripts/omp/03_calibrar_omp.sh [n]      (defecto 2100000000)
# =============================================================================
set -u
cd "$(dirname "$0")/../.."
RAIZ=$(pwd)
. scripts/omp/entorno_omp.sh
N="${1:-2100000000}"
REPS=3

echo "======================================================================"
echo "  CALIBRACION DE n (OpenMP)  -  $(date -Iseconds)"
echo "  n = $N   repeticiones = $REPS   P = 1 (un hilo, CPU $(echo "$OMP_LUGARES" | cut -d, -f1))"
echo "======================================================================"
for prop in pacheco ciclica; do
    echo
    echo "  PROPUESTA: $prop"
    TS=""
    for r in $(seq 0 $REPS); do
        M1=$(date +%s.%N)
        L=$(ejecutar 1 "$RAIZ/bin/omp/trap_${prop}_omp" "$N")
        M4=$(date +%s.%N)
        TC=$(echo "$L" | cut -d, -f6)
        TT=$(awk -v a="$M1" -v b="$M4" 'BEGIN{printf "%.3f", b-a}')
        if [ "$r" -eq 0 ]; then printf "    calentamiento : total=%7s s   computo=%9s s   (descartada)\n" "$TT" "$TC"
        else printf "    corrida %d     : total=%7s s   computo=%9s s\n" "$r" "$TT" "$TC"; TS="$TS $TC"; fi
    done
    MEDIA=$(echo "$TS" | awk '{s=0; for(i=1;i<=NF;i++) s+=$i; printf "%.3f", s/NF}')
    printf "    MEDIA de computo (P=1): %s s\n" "$MEDIA"
    eval "MEDIA_$prop=$MEDIA"
done
echo
echo "======================================================================"
echo "  VEREDICTO"
echo "======================================================================"
awk -v p="$MEDIA_pacheco" -v c="$MEDIA_ciclica" 'BEGIN{
    printf "  pacheco P=1 : %6.2f s\n  ciclica P=1 : %6.2f s\n  razon ciclica/pacheco = %.2f (se espera ~2)\n\n", p, c, c/p
    if (p >= 20 && c <= 60) print "  >>> n ES ADECUADO. Las dos propuestas caen en la ventana 20-60 s."
    else print "  >>> n FUERA DE LA VENTANA 20-60 s: ajustarlo antes del benchmark."
    t = 10*(p+c)*(1 + 1/2 + 1/3 + 1/4 + 1/5) / 60
    printf "\n  Duracion estimada del benchmark (10 rondas + calentamiento + pausas): ~%.0f min\n", t*1.1 + 10*1.5 }'
echo "  Si todo cuadra:   bash scripts/omp/04_benchmark_omp.sh --n $N"
