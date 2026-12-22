#!/usr/bin/env bash
# =============================================================================
#  02_verificar.sh   ***  CORRE EN EL NODO MAESTRO DE PelicanHPC  ***
#
#  Cuatro chequeos que deben pasar TODOS antes de tomar una sola medicion.
#  Si alguno falla, sale con codigo != 0 y 04_benchmark.sh se negara a correr.
#
#  Son ~4 minutos que evitan repetir 45 minutos de mediciones invalidas.
#
#  Uso:  bash scripts/02_verificar.sh [n]
#        n por defecto: 2100000000
# =============================================================================
set -u

cd "$(dirname "$0")/.."
RAIZ=$(pwd)
N=${1:-2100000000}
HOSTFILE="$RAIZ/scripts/hosts5.txt"
TOL="1e-10"
FALLOS=0

tit()  { printf '\n======================================================================\n  %s\n======================================================================\n' "$1"; }
ok()   { printf '  [OK]    %s\n' "$1"; }
fail() { printf '  [FALLO] %s\n' "$1"; FALLOS=$((FALLOS+1)); }
info() { printf '          %s\n' "$1"; }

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
MPIRUN_OPTS="-hostfile $HOSTFILE $MAPFLAG"
correr() { mpirun -np "$1" $MPIRUN_OPTS "$RAIZ/bin/$2" "$3" 2>/dev/null; }

echo "======================================================================"
echo "  VERIFICACION PREVIA - $(date -Iseconds)"
echo "  n = $N        tolerancia de error relativo = $TOL"
echo "======================================================================"

# ------------------------------------------------------- CHEQUEO 0: entorno
tit "CHEQUEO 0 - Entorno"
for b in trap_pacheco trap_ciclica trap_pacheco_debug trap_ciclica_debug; do
    [ -x "$RAIZ/bin/$b" ] && ok "existe bin/$b" || fail "falta bin/$b (corre 01a y 01b)"
done
[ -r "$HOSTFILE" ] && ok "hostfile legible" || fail "no se encuentra $HOSTFILE"
command -v mpirun >/dev/null && ok "mpirun en el PATH" || fail "mpirun no esta en el PATH"
case "$RAIZ" in
    /home/*) ok "el proyecto esta bajo /home (compartido por NFS)" ;;
    *) fail "el proyecto NO esta bajo /home: los esclavos no veran los binarios" ;;
esac
if [ "$FALLOS" -gt 0 ]; then echo; echo "Entorno incompleto. Abortando."; exit 1; fi

NODOS=$(grep -vE '^[[:space:]]*(#|$)' "$HOSTFILE" | awk '{print $1}')
NNODOS=$(echo "$NODOS" | wc -l)
info "nodos en el hostfile: $(echo $NODOS | tr '\n' ' ')"

# ------------------------------------ CHEQUEO 1: cobertura del reparto (n=12)
tit "CHEQUEO 1 - El reparto cubre todos los trapecios, sin huecos ni repetidos"
echo "  Se usa n=12 y P=3 para poder verlo a simple vista."
echo
for prop in pacheco ciclica; do
    SALIDA=$(correr 3 "trap_${prop}_debug" 12 | grep '^\[')
    echo "$SALIDA" | sed 's/^/    /'
    VEREDICTO=$(echo "$SALIDA" | awk -v n=12 '
      /^\[pacheco\]/ {
        if (match($0, /trapecios [0-9]+\.\.[0-9]+/)) {
          s = substr($0, RSTART+10, RLENGTH-10); split(s, a, /\.\./)
          for (i = a[1]+0; i <= a[2]+0; i++) c[i]++
        }
      }
      /^\[ciclica\]/ {
        p = index($0,"trapecios"); r = substr($0, p+9)
        q = index(r,"("); if (q>0) r = substr(r,1,q-1)
        m = split(r, b, /[ \t]+/)
        for (j=1;j<=m;j++) if (b[j] ~ /^[0-9]+$/) c[b[j]+0]++
      }
      END {
        faltan=0; dup=0; extra=0
        for (i=0;i<n;i++) { if (!(i in c)) faltan++; else if (c[i]>1) dup++ }
        # OJO: las claves de un arreglo awk son CADENAS. Sin el "+0" la
        # comparacion seria lexicografica ("2" >= "12" es cierto) y marcaria
        # como fuera de rango casi todos los indices validos.
        for (k in c) { kk = k+0; if (kk < 0 || kk >= n+0) extra++ }
        if (faltan==0 && dup==0 && extra==0) print "COMPLETA"
        else printf "ROTA faltan=%d duplicados=%d fuera_de_rango=%d", faltan, dup, extra
      }')
    case "$VEREDICTO" in
      COMPLETA) ok "$prop: cobertura COMPLETA, union exacta = {0..11}" ;;
      *)        fail "$prop: $VEREDICTO" ;;
    esac
    echo
done

# ------------------------------- CHEQUEO 2: correctitud numerica (n real)
tit "CHEQUEO 2 - El area es correcta en las 10 configuraciones"
echo "  Corriendo con n=$N. Esto tarda unos 3 minutos."
echo
printf "  %-9s %2s  %-24s %-12s %s\n" "propuesta" "P" "area" "error_rel" "estado"
printf "  %s\n" "--------------------------------------------------------------------------"
AREAS=""
for prop in pacheco ciclica; do
    for P in 1 2 3 4 5; do
        LINEA=$(correr "$P" "trap_${prop}" "$N")
        if [ -z "$LINEA" ]; then fail "$prop P=$P: sin salida (la corrida fallo)"; continue; fi
        AREA=$(echo "$LINEA" | cut -d, -f8)
        ERR=$(echo  "$LINEA" | cut -d, -f9)
        BIEN=$(awk -v e="$ERR" -v t="$TOL" 'BEGIN{print (e+0 < t+0) ? "SI" : "NO"}')
        if [ "$BIEN" = "SI" ]; then
            printf "  %-9s %2d  %-24s %-12s %s\n" "$prop" "$P" "$AREA" "$ERR" "OK"
            AREAS="$AREAS $AREA"
        else
            printf "  %-9s %2d  %-24s %-12s %s\n" "$prop" "$P" "$AREA" "$ERR" "FUERA DE TOLERANCIA"
            fail "$prop P=$P: error_rel=$ERR supera $TOL"
        fi
    done
done
echo
CONSIST=$(echo "$AREAS" | awk '{
    mn=$1; mx=$1
    for(i=1;i<=NF;i++){ if($i+0<mn+0) mn=$i; if($i+0>mx+0) mx=$i }
    printf "%.3e", (mx-mn)/mx }')
DIFOK=$(awk -v d="$CONSIST" 'BEGIN{print (d+0 < 1e-10) ? "SI" : "NO"}')
if [ "$DIFOK" = "SI" ]; then
    ok "las 10 areas coinciden entre si (dispersion relativa $CONSIST)"
    info "P=1 y P=5 dan el mismo resultado: la paralelizacion no rompio la matematica"
else
    fail "las areas difieren entre configuraciones (dispersion $CONSIST)"
fi

# ---------------------------- CHEQUEO 3: distribucion fisica entre nodos
tit "CHEQUEO 3 - Los procesos van de verdad a maquinas distintas"
echo "  Se comprueba el PROCESO en cada nodo, no /proc/loadavg: la carga media"
echo "  de un minuto no alcanza a subir en los pocos segundos que dura la corrida."
echo "  Se usa la propuesta ciclica, que es la mas lenta, para tener margen."
# pgrep -x (nombre exacto) y NO -f: con -f, pgrep tambien cuenta el propio
# comando remoto que contiene "trap_ciclica", y un nodo ocioso daba 1.
echo
mpirun -np "$NNODOS" $MPIRUN_OPTS "$RAIZ/bin/trap_ciclica" "$N" >/dev/null 2>&1 &
MPIPID=$!
sleep 4
OCIOSOS=0
for h in $NODOS; do
    ACTIVO=$(ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 "$h" \
             "pgrep -c -x trap_ciclica 2>/dev/null || echo 0" 2>/dev/null)
    case "$ACTIVO" in ''|*[!0-9]*) ACTIVO=-1 ;; esac
    if [ "$ACTIVO" -lt 0 ]; then
        printf "    %-14s (sin respuesta SSH)\n" "$h"; OCIOSOS=$((OCIOSOS+1))
    elif [ "$ACTIVO" -ge 1 ]; then
        printf "    %-14s %d proceso(s) trap_ciclica  <- trabajando\n" "$h" "$ACTIVO"
    else
        printf "    %-14s 0 procesos                  <- OCIOSO\n" "$h"
        OCIOSOS=$((OCIOSOS+1))
    fi
done
wait $MPIPID 2>/dev/null
echo
if [ "$OCIOSOS" -eq 0 ]; then
    ok "los $NNODOS nodos estan trabajando: $MAPFLAG reparte correctamente"
else
    fail "$OCIOSOS nodo(s) ocioso(s): los procesos se estan apilando"
    info "revisa 'slots=1' en el hostfile y que $MAPFLAG sea el correcto para esta version de MPI"
fi

# --------------------------------- CHEQUEO 4: coherencia de los relojes
tit "CHEQUEO 4 - Los dos relojes internos concuerdan"
echo "  gettimeofday (marcas M2/M3) contra MPI_Wtime, en la misma corrida."
echo
for prop in pacheco ciclica; do
    LINEA=$(correr 5 "trap_${prop}" "$N")
    TC=$(echo "$LINEA" | cut -d, -f6)
    TW=$(echo "$LINEA" | cut -d, -f7)
    DIF=$(awk -v a="$TC" -v b="$TW" 'BEGIN{d=a-b; printf "%.6f", (d<0?-d:d)}')
    BIEN=$(awk -v d="$DIF" 'BEGIN{print (d < 0.01) ? "SI" : "NO"}')
    printf "    %-9s t_computo=%-12s t_mpiwtime=%-12s |dif|=%s s\n" "$prop" "$TC" "$TW" "$DIF"
    [ "$BIEN" = "SI" ] && ok "$prop: los relojes concuerdan" \
                       || fail "$prop: discrepancia de $DIF s entre relojes"
done

# ------------------------------------------------------------- RESULTADO
tit "RESULTADO"
if [ "$FALLOS" -eq 0 ]; then
    echo "  TODOS LOS CHEQUEOS PASARON."
    echo
    echo "  Siguiente paso:   bash scripts/03_calibrar.sh $N"
    exit 0
else
    echo "  $FALLOS CHEQUEO(S) FALLARON."
    echo
    echo "  NO ejecutes el benchmark hasta resolverlos: estarias midiendo"
    echo "  el tiempo de un programa que no calcula bien o no se reparte."
    exit 1
fi
