#!/usr/bin/env bash
# =============================================================================
#  02_verificar_omp.sh - BLOQUEANTE: si algun chequeo falla, no se mide.
#
#  Los mismos cuatro chequeos que la version MPI, adaptados a hilos:
#    1. El reparto cubre los n trapecios sin huecos ni repetidos (n=12, P=3).
#    2. El area es correcta en las 10 configuraciones (n del benchmark).
#    3. Cada hilo corre en el nucleo que le toca y no comparte nucleo
#       (el equivalente de "los procesos van a maquinas distintas").
#    4. Los dos relojes internos (gettimeofday y omp_get_wtime) concuerdan.
#
#  Uso:  bash scripts/omp/02_verificar_omp.sh [n]      (defecto 2100000000)
# =============================================================================
set -u
cd "$(dirname "$0")/../.."
RAIZ=$(pwd)
. scripts/omp/entorno_omp.sh

N="${1:-2100000000}"
TOL="1e-10"
FALLOS=0
B="$RAIZ/bin/omp"

ok()   { printf '  [OK]    %s\n' "$1"; }
err()  { printf '  [FALLO] %s\n' "$1"; FALLOS=$((FALLOS+1)); }
tit()  { printf '\n======================================================================\n  %s\n======================================================================\n' "$1"; }

echo "======================================================================"
echo "  VERIFICACION PREVIA (OpenMP) - $(date -Iseconds)"
echo "  n = $N   tolerancia = $TOL   lugares = $OMP_LUGARES"
echo "======================================================================"

tit "CHEQUEO 0 - Entorno"
for b in trap_pacheco_omp trap_ciclica_omp trap_pacheco_omp_debug trap_ciclica_omp_debug; do
    [ -x "$B/$b" ] && ok "existe bin/omp/$b" || err "falta bin/omp/$b (corre 01_compilar_omp.sh)"
done
NT=$(cat /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null)
[ "$NT" = "1" ] && ok "turbo desactivado (no_turbo=1)" || err "turbo ACTIVO o desconocido (no_turbo=$NT)"
[ "$FALLOS" -gt 0 ] && { echo; echo "Entorno incompleto. Abortando."; exit 1; }

# ------------------------------------------------------------------ 1
tit "CHEQUEO 1 - El reparto cubre todos los trapecios, sin huecos ni repetidos"
echo "  Se usa n=12 y P=3 para poder verlo a simple vista."
echo
for prop in pacheco ciclica; do
    SAL=$(ejecutar 3 "$B/trap_${prop}_omp_debug" 12 | grep '^\[')
    echo "$SAL" | sed 's/^/    /'
    # extrae los indices de cada hilo: rangos "a..b" (pacheco) o listas (ciclica)
    VEREDICTO=$(echo "$SAL" | awk '
        { sub(/.*trapecios /, ""); sub(/ +\(.*/, "")
          if ($0 ~ /\.\./) { split($0, r, /\.\./); for (i=r[1]; i<=r[2]; i++) c[i]++ }
          else { for (k=1; k<=NF; k++) c[$k]++ } }
        END { for (i=0; i<12; i++) { if (!(i in c)) f++; else if (c[i] > 1) d++ }
              for (i in c) if (i+0 < 0 || i+0 > 11) e++
              if (f+d+e == 0) print "COMPLETA"; else printf "faltan=%d repetidos=%d fuera=%d\n", f, d, e }')
    [ "$VEREDICTO" = "COMPLETA" ] && ok "$prop: cobertura COMPLETA, union exacta = {0..11}" \
                                   || err "$prop: $VEREDICTO"
    echo
done

# ------------------------------------------------------------------ 2
tit "CHEQUEO 2 - El area es correcta en las 10 configuraciones"
echo "  Corriendo con n=$N. Esto tarda unos 4 minutos."
echo
printf "  %-9s %-2s %-24s %-12s %s\n" propuesta P area error_rel estado
AREAS=""
for prop in pacheco ciclica; do
    for P in 1 2 3 4 5; do
        L=$(ejecutar "$P" "$B/trap_${prop}_omp" "$N")
        A=$(echo "$L" | cut -d, -f8); E=$(echo "$L" | cut -d, -f9)
        if [ -n "$L" ] && awk -v e="$E" -v t="$TOL" 'BEGIN{exit !(e+0 < t+0)}'; then EST=OK
        else EST=FALLO; FALLOS=$((FALLOS+1)); fi
        printf "  %-9s %-2s %-24s %-12s %s\n" "$prop" "$P" "$A" "$E" "$EST"
        AREAS="$AREAS $A"
    done
done
echo "$AREAS" | awk '{mn=$1; mx=$1; for(i=1;i<=NF;i++){if($i<mn)mn=$i; if($i>mx)mx=$i}
    d=(mx-mn)/mx; printf "\n  dispersion relativa entre las 10 areas: %.3e\n", d; exit !(d < 1e-10)}' \
    && ok "las 10 areas coinciden: P=1 y P=5 dan el mismo resultado" \
    || err "las areas no coinciden entre configuraciones"

# ------------------------------------------------------------------ 3
tit "CHEQUEO 3 - Cada hilo corre en su nucleo y no comparte nucleo"
ESPERADAS=$(echo "$OMP_LUGARES" | tr -d '{}' | tr ',' ' ')
echo "  lugares (OMP_PLACES): $OMP_LUGARES"
for prop in pacheco ciclica; do
    SAL=$(ejecutar 5 "$B/trap_${prop}_omp_debug" 60 | grep '^\[')
    BIEN=$(echo "$SAL" | awk -v esp="$ESPERADAS" '
        BEGIN { n = split(esp, e, " ") }
        { match($0, /hilo [0-9]+/); t = substr($0, RSTART+5, RLENGTH-5) + 0
          match($0, /cpu -?[0-9]+/); c = substr($0, RSTART+4, RLENGTH-4) + 0
          printf "    hilo %d -> CPU %d (esperada %s)\n", t, c, e[t+1] > "/dev/stderr"
          if (c != e[t+1]+0) mal++; if (c in vista) rep++; vista[c] = 1; tot++ }
        END { print (tot == 5 && mal + rep == 0) ? "SI" : "NO" }')
    [ "$BIEN" = "SI" ] && ok "$prop: 5 hilos en 5 nucleos P distintos, cada uno en el suyo" \
                       || err "$prop: algun hilo no esta en su nucleo o comparte nucleo"
done

# ------------------------------------------------------------------ 4
tit "CHEQUEO 4 - Los dos relojes internos concuerdan"
for prop in pacheco ciclica; do
    L=$(ejecutar 5 "$B/trap_${prop}_omp" "$N")
    TC=$(echo "$L" | cut -d, -f6); TW=$(echo "$L" | cut -d, -f7)
    DIF=$(awk -v a="$TC" -v b="$TW" 'BEGIN{d=a-b; if(d<0)d=-d; printf "%.6f", d}')
    printf "    %-9s t_computo=%-12s t_ompwtime=%-12s |dif|=%s s\n" "$prop" "$TC" "$TW" "$DIF"
    awk -v d="$DIF" 'BEGIN{exit !(d < 0.001)}' && ok "$prop: los relojes concuerdan" \
                                                 || err "$prop: los relojes difieren mas de 1 ms"
done

tit "RESULTADO"
if [ "$FALLOS" -eq 0 ]; then
    echo "  TODOS LOS CHEQUEOS PASARON."
    echo "  Siguiente paso:   bash scripts/omp/03_calibrar_omp.sh $N"
else
    echo "  $FALLOS chequeo(s) fallaron. NO medir hasta corregirlos."
    exit 1
fi
