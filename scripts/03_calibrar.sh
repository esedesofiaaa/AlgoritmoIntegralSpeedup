#!/usr/bin/env bash
# =============================================================================
#  03_calibrar.sh   ***  CORRE EN EL NODO MAESTRO DE PelicanHPC  ***
#
#  Confirma que n produce corridas de 20-60 s con P=1 y, si no, calcula el n
#  que si lo consigue.
#
#  Por que esa ventana:
#    < 20 s  el arranque de mpirun y SSH (~1 s fijo) pesa demasiado y el
#            speedup sale artificialmente bajo.
#    > 60 s  las 110 corridas del benchmark se hacen interminables.
#
#  La propuesta ciclica hace 2n evaluaciones de f frente a las n+P de la de
#  bloques, asi que es ella la que marca el limite superior.
#
#  Uso:  bash scripts/03_calibrar.sh [n] [repeticiones]
#        n por defecto: 2100000000   repeticiones por defecto: 3
# =============================================================================
set -u

cd "$(dirname "$0")/.."
RAIZ=$(pwd)
N=${1:-2100000000}
REPS=${2:-3}
HOSTFILE="$RAIZ/scripts/hosts5.txt"

echo "======================================================================"
echo "  CALIBRACION DE n  -  $(date -Iseconds)"
echo "  n = $N     repeticiones = $REPS     P = 1"
echo "======================================================================"
echo
echo "  Primera corrida de cada propuesta = CALENTAMIENTO, se descarta."
echo "  (paga la copia del binario por NFS, el handshake SSH y las caches frias)"
echo

# Sintaxis de mapeo por nodo: Open MPI <= 1.6 usa -bynode; 1.7+ usa --map-by node.
# PelicanHPC v6.1 (Debian 13) trae Open MPI 4.x/5.x -> --map-by node.
if mpirun --version 2>&1 | head -1 | grep -qE " 1\.[0-6]\."; then
    MAPFLAG="-bynode"
else
    MAPFLAG="--map-by node"
fi
# Afinidad EXPLICITA: Open MPI 5 ata a UN nucleo si np<=2 pero al paquete
# entero (16 hilos) si np>2. Sin --bind-to core, P=1-2 y P=3-5 correrian con
# reglas distintas y eso contaminaria T(1)/T(P). Con core, cada rank queda fijo
# en un nucleo fisico en todos los P.
MAPFLAG="$MAPFLAG --bind-to core"

MEJOR_PACHECO=""; MEJOR_CICLICA=""

for prop in pacheco ciclica; do
    printf "  %s\n" "----------------------------------------------------------------"
    printf "  PROPUESTA: %s\n" "$prop"
    printf "  %s\n" "----------------------------------------------------------------"
    TIEMPOS=""
    for r in $(seq 0 "$REPS"); do
        T0=$(date +%s.%N)
        LINEA=$(mpirun -np 1 -hostfile "$HOSTFILE" $MAPFLAG "$RAIZ/bin/trap_$prop" "$N" 2>/dev/null)
        T1=$(date +%s.%N)
        if [ -z "$LINEA" ]; then echo "    corrida $r: FALLO"; continue; fi
        TTOT=$(awk -v A="$T0" -v B="$T1" 'BEGIN{
            pa=index(A,"."); pb=index(B,".")
            ea=substr(A,1,pa-1)+0; fa=substr(A,pa+1)
            eb=substr(B,1,pb-1)+0; fb=substr(B,pb+1)
            printf "%.3f", (eb-ea)+((fb+0)/(10^length(fb))-(fa+0)/(10^length(fa))) }')
        TCOMP=$(echo "$LINEA" | cut -d, -f6)
        if [ "$r" -eq 0 ]; then
            printf "    calentamiento : total=%7s s   computo=%9s s   (descartada)\n" "$TTOT" "$TCOMP"
        else
            printf "    corrida %d     : total=%7s s   computo=%9s s\n" "$r" "$TTOT" "$TCOMP"
            TIEMPOS="$TIEMPOS $TCOMP"
            ADMIN=$(awk -v t="$TTOT" -v c="$TCOMP" 'BEGIN{printf "%.3f", t-c}')
            printf "                    administracion (mpirun+SSH+Init+Finalize) = %s s\n" "$ADMIN"
        fi
    done
    MEDIA=$(echo "$TIEMPOS" | awk '{s=0;for(i=1;i<=NF;i++)s+=$i; printf "%.3f", s/NF}')
    printf "\n    MEDIA de computo (P=1): %s s\n\n" "$MEDIA"
    [ "$prop" = pacheco ] && MEJOR_PACHECO="$MEDIA" || MEJOR_CICLICA="$MEDIA"
done

# ------------------------------------------------------------- VEREDICTO
echo "======================================================================"
echo "  VEREDICTO"
echo "======================================================================"
awk -v n="$N" -v tp="$MEJOR_PACHECO" -v tc="$MEJOR_CICLICA" 'BEGIN{
    printf "  n actual = %d\n", n
    printf "    pacheco P=1 : %7.2f s   (n+P  evaluaciones de f)\n", tp
    printf "    ciclica P=1 : %7.2f s   (2n   evaluaciones de f)\n", tc
    printf "    razon ciclica/pacheco = %.2f   (se espera ~2)\n\n", tc/tp

    ok = (tp>=20 && tp<=60 && tc>=20 && tc<=60)
    if (ok) {
        print "  >>> n ES ADECUADO. Las dos propuestas caen en la ventana 20-60 s."
        printf "\n  Duracion estimada del benchmark completo:\n"
        s=1+1/2.0+1/3.0+1/4.0+1/5.0
        ronda=(tp+tc)*s
        printf "    por ronda (10 config.)  : %5.1f min\n", (ronda+15)/60
        printf "    10 rondas + calentamiento: %5.1f min\n", 11*(ronda+15)/60
        printf "    + pausas de 60 s (9)     : %5.1f min\n", 11*(ronda+15)/60 + 9
    } else {
        print "  >>> n NECESITA AJUSTE."
        # el limitante es la ciclica; apuntamos a ~48 s
        ns = n * 48.0 / tc
        # redondear a multiplo de 60 (mcm de 1..5) para que Pacheco no
        # necesite logica de residuo
        ns = int(ns/60)*60
        printf "\n  n recomendado = %d\n", ns
        printf "    deja pacheco en ~%.1f s y ciclica en ~%.1f s\n", tp*ns/n, tc*ns/n
        printf "    es multiplo de 60, asi que es divisible entre P=1,2,3,4,5\n"
        printf "\n  Vuelve a correr:  bash scripts/02_verificar.sh %d\n", ns
        printf "                     bash scripts/03_calibrar.sh  %d\n", ns
    }
}'

echo
echo "  Referencia medida en el host el 19-sep-2026 (2,3 GHz, sin turbo):"
echo "    11,55 ns por evaluacion de f  ->  pacheco ~24 s, ciclica ~49 s con n=2,1e9"
echo
echo "  Si todo cuadra:   bash scripts/04_benchmark.sh --n $N"
