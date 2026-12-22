#!/usr/bin/env bash
# =============================================================================
#  04_benchmark.sh   ***  CORRE EN EL NODO MAESTRO DE PelicanHPC  ***
#
#  Toma las mediciones. 2 propuestas x 5 valores de P x 10 rondas = 100 corridas
#  (mas 10 de calentamiento que se marcan y se descartan en el analisis).
#
#  DECISIONES DE PROTOCOLO Y QUE DEFIENDE CADA UNA
#  -----------------------------------------------
#  * ORDEN INTERCALADO POR RONDAS. El bucle externo es la ronda; dentro de
#    cada ronda se ejecutan las 10 configuraciones una vez. Asi, cualquier
#    deriva a lo largo de la sesion afecta por igual a todas las
#    configuraciones y se cancela al dividir T(1)/T(P). Si se corrieran las 10
#    repeticiones seguidas de cada configuracion, la deriva se disfrazaria de
#    diferencia entre propuestas. Es un diseno de bloques completos.
#
#  * CORRIDA DE CALENTAMIENTO por configuracion, marcada y descartada. La
#    primera paga la copia del binario por NFS, el handshake SSH y las caches
#    frias: costes que solo se pagan una vez.
#
#  * CUATRO MARCAS DE TIEMPO, todas del maestro (los relojes de las 5 VMs no
#    estan sincronizados al microsegundo):
#       M1 = date, antes de mpirun            M4 = date, despues de mpirun
#       M2 = gettimeofday tras el MPI_Barrier M3 = gettimeofday tras el Reduce
#    ->  T_total = M4-M1    T_computo = M3-M2    T_admin = T_total - T_computo
#
#  * SE GUARDAN LAS MARCAS CRUDAS. Si una resta sale mal se rehace sin volver
#    a medir.
#
#  * SE GUARDA area Y error_rel de cada corrida. Un tiempo de una corrida que
#    calculo mal no sirve, y hay que poder detectarlo despues.
#
#  Uso:
#    bash scripts/04_benchmark.sh --n 2100000000
#    bash scripts/04_benchmark.sh --ronda-inicial 1 --ronda-final 5   # sesion 1
#    bash scripts/04_benchmark.sh --ronda-inicial 6 --ronda-final 10  # sesion 2
#
#  Opciones:
#    --n N                     trapecios (defecto 2100000000)
#    --ronda-inicial K         (defecto 1)
#    --ronda-final K           (defecto 10)
#    --pausa-entre-rondas S    segundos (defecto 60)
#    --pausa-entre-corridas S  segundos (defecto 5)
#    --salida ARCHIVO          CSV (defecto resultados/mediciones.csv)
#    --sesion ETIQUETA         identifica la tanda (defecto: fecha-hora)
#    --sin-calentamiento       omite la ronda de calentamiento
# =============================================================================
set -u

cd "$(dirname "$0")/.."
RAIZ=$(pwd)

N=2100000000
R_INI=1
R_FIN=10
PAUSA_RONDA=60
PAUSA_CORRIDA=5
SALIDA="$RAIZ/resultados/mediciones.csv"
SESION=$(date +%Y%m%d_%H%M%S)
CALENTAR=1

while [ $# -gt 0 ]; do
    case "$1" in
        --n)                    N="$2"; shift 2 ;;
        --ronda-inicial)        R_INI="$2"; shift 2 ;;
        --ronda-final)          R_FIN="$2"; shift 2 ;;
        --pausa-entre-rondas)   PAUSA_RONDA="$2"; shift 2 ;;
        --pausa-entre-corridas) PAUSA_CORRIDA="$2"; shift 2 ;;
        --salida)               SALIDA="$2"; shift 2 ;;
        --sesion)               SESION="$2"; shift 2 ;;
        --sin-calentamiento)    CALENTAR=0; shift ;;
        -h|--help)              sed -n '2,50p' "$0"; exit 0 ;;
        *) echo "Opcion desconocida: $1"; exit 1 ;;
    esac
done

HOSTFILE="$RAIZ/scripts/hosts5.txt"
PROPUESTAS="pacheco ciclica"
PES="1 2 3 4 5"
TOL="1e-10"

# ----------------------------------------------------------- comprobaciones
for b in trap_pacheco trap_ciclica; do
    [ -x "$RAIZ/bin/$b" ] || { echo "ERROR: falta bin/$b. Corre 01a y 01b."; exit 1; }
done
[ -r "$HOSTFILE" ] || { echo "ERROR: falta $HOSTFILE"; exit 1; }
mkdir -p "$(dirname "$SALIDA")"

# resta de dos marcas 'segundos.fraccion' sin perder precision
dif() {
    awk -v A="$1" -v B="$2" 'BEGIN{
        pa=index(A,"."); pb=index(B,".")
        ea=(pa?substr(A,1,pa-1):A)+0; fa=(pa?substr(A,pa+1):"0")
        eb=(pb?substr(B,1,pb-1):B)+0; fb=(pb?substr(B,pb+1):"0")
        printf "%.6f", (eb-ea)+((fb+0)/(10^length(fb))-(fa+0)/(10^length(fa))) }'
}

# encabezado solo si el archivo es nuevo (el resto se APILA, nunca se pisa)
if [ ! -f "$SALIDA" ]; then
    echo "propuesta,P,ronda,sesion,es_calentamiento,M1,M2,M3,M4,t_total,t_computo,t_admin,t_mpiwtime,area,error_rel,n,fecha" > "$SALIDA"
fi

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

TOTAL_CORRIDAS=0; SOSPECHOSAS=0; FALLIDAS=0
INICIO=$(date +%s)

limpiar() {
    echo
    echo "----------------------------------------------------------------------"
    echo "  INTERRUMPIDO. Lo medido hasta ahora esta guardado en:"
    echo "    $SALIDA"
    echo "  Para continuar desde la ronda que falte:"
    echo "    bash scripts/04_benchmark.sh --n $N --ronda-inicial <K> --ronda-final $R_FIN --sin-calentamiento"
    exit 130
}
trap limpiar INT TERM

# --------------------------------------------------------------- una corrida
corrida() {  # $1=propuesta  $2=P  $3=ronda  $4=es_calentamiento
    local prop="$1" P="$2" ronda="$3" cal="$4"
    local M1 M4 LINEA M2 M3 TCOMP TW AREA ERR TTOT TADM

    M1=$(date +%s.%N)
    LINEA=$(mpirun -np "$P" -hostfile "$HOSTFILE" $MAPFLAG "$RAIZ/bin/trap_$prop" "$N" 2>/dev/null)
    M4=$(date +%s.%N)

    if [ -z "$LINEA" ]; then
        printf "    %-8s P=%d  *** LA CORRIDA FALLO (sin salida) ***\n" "$prop" "$P"
        FALLIDAS=$((FALLIDAS+1)); return
    fi

    M2=$(echo    "$LINEA" | cut -d, -f4)
    M3=$(echo    "$LINEA" | cut -d, -f5)
    TCOMP=$(echo "$LINEA" | cut -d, -f6)
    TW=$(echo    "$LINEA" | cut -d, -f7)
    AREA=$(echo  "$LINEA" | cut -d, -f8)
    ERR=$(echo   "$LINEA" | cut -d, -f9)

    TTOT=$(dif "$M1" "$M4")
    TADM=$(awk -v t="$TTOT" -v c="$TCOMP" 'BEGIN{printf "%.6f", t-c}')

    printf "%s,%d,%d,%s,%d,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n" \
        "$prop" "$P" "$ronda" "$SESION" "$cal" \
        "$M1" "$M2" "$M3" "$M4" "$TTOT" "$TCOMP" "$TADM" "$TW" \
        "$AREA" "$ERR" "$N" "$(date -Iseconds)" >> "$SALIDA"
    sync 2>/dev/null

    local MARCA=""
    if awk -v e="$ERR" -v t="$TOL" 'BEGIN{exit !(e+0 >= t+0)}'; then
        MARCA="  <== ERROR NUMERICO FUERA DE TOLERANCIA"
        SOSPECHOSAS=$((SOSPECHOSAS+1))
    fi
    if [ "$cal" -eq 1 ]; then
        printf "    %-8s P=%d  total=%8s s  computo=%8s s  admin=%7s s  (calentamiento)%s\n" \
               "$prop" "$P" "$TTOT" "$TCOMP" "$TADM" "$MARCA"
    else
        printf "    %-8s P=%d  total=%8s s  computo=%8s s  admin=%7s s%s\n" \
               "$prop" "$P" "$TTOT" "$TCOMP" "$TADM" "$MARCA"
        TOTAL_CORRIDAS=$((TOTAL_CORRIDAS+1))
    fi
}

# ------------------------------------------------------------------- cabecera
cat <<FIN
======================================================================
  BENCHMARK  -  $(date -Iseconds)
======================================================================
  n                     : $N
  rondas                : $R_INI a $R_FIN
  sesion                : $SESION
  pausa entre rondas    : $PAUSA_RONDA s
  pausa entre corridas  : $PAUSA_CORRIDA s
  salida                : $SALIDA
  calentamiento         : $([ "$CALENTAR" -eq 1 ] && echo si || echo no)

  ANTES DE SEGUIR, confirma en los 5 nodos (cluster fisico):
    - turbo desactivado          (cpufreq/boost = 0 en AMD)
    - modo de energia fijado     (energy_performance_preference)
    - un proceso por nodo, atado a un nucleo (slots=1, --bind-to core)
    - nadie usando las maquinas ni el switch
  Turbo y comprobaciones:  scripts/00_preparar_nodos.sh
======================================================================
FIN

# -------------------------------------------------------------- calentamiento
if [ "$CALENTAR" -eq 1 ]; then
    echo
    echo "  RONDA DE CALENTAMIENTO (se marca es_calentamiento=1 y el analisis la filtra)"
    for prop in $PROPUESTAS; do
        for P in $PES; do
            corrida "$prop" "$P" 0 1
            sleep "$PAUSA_CORRIDA"
        done
    done
fi

# ------------------------------------------------------------------- rondas
for ronda in $(seq "$R_INI" "$R_FIN"); do
    echo
    echo "  ---------------- RONDA $ronda de $R_FIN ----------------"
    for prop in $PROPUESTAS; do
        for P in $PES; do
            corrida "$prop" "$P" "$ronda" 0
            sleep "$PAUSA_CORRIDA"
        done
    done
    if [ "$ronda" -lt "$R_FIN" ] && [ "$PAUSA_RONDA" -gt 0 ]; then
        echo "    ... pausa de $PAUSA_RONDA s entre rondas ..."
        sleep "$PAUSA_RONDA"
    fi
done

# ------------------------------------------------------------------ resumen
FINAL=$(date +%s)
MIN=$(( (FINAL-INICIO)/60 )); SEG=$(( (FINAL-INICIO)%60 ))
GUARDADAS=$(( $(wc -l < "$SALIDA") - 1 ))

cat <<FIN

======================================================================
  RESUMEN
======================================================================
  corridas validas de esta tanda : $TOTAL_CORRIDAS
  corridas fallidas              : $FALLIDAS
  fuera de tolerancia numerica   : $SOSPECHOSAS
  lineas totales en el CSV       : $GUARDADAS
  duracion                       : ${MIN}m ${SEG}s
  archivo                        : $SALIDA
FIN

if [ "$FALLIDAS" -gt 0 ] || [ "$SOSPECHOSAS" -gt 0 ]; then
cat <<'FIN'

  ATENCION: hubo corridas fallidas o con error numerico fuera de
  tolerancia. NO las promedies sin revisarlas: un tiempo de una corrida
  que calculo mal no mide nada. Reviselas en el CSV (columna error_rel)
  y repite esas configuraciones.
FIN
fi

# ------------------------------------------------- respaldo fuera de la RAM
# PelicanHPC es un sistema live: /home y /tmp viven en RAM. Un apagado o un
# corte de luz borra el CSV. La copia en /tmp solo protege contra borrar el
# archivo por error; el respaldo real es sacarlo del maestro (ver abajo).
RESP="${PELICAN_RESPALDO:-}"
cp "$SALIDA" "/tmp/mediciones_${SESION}.csv" 2>/dev/null \
    && echo "  copia de seguridad: /tmp/mediciones_${SESION}.csv"
if [ -n "$RESP" ]; then
    if cp "$SALIDA" "$RESP" 2>/dev/null; then echo "  copia de seguridad: $RESP"
    else echo "  AVISO: no se pudo copiar a $RESP"; fi
fi
echo
echo "  IMPORTANTE: /home vive en RAM. Copia el CSV FUERA del maestro ANTES"
echo "  de apagar nada. Desde el portatil conectado al switch:"
echo "    scp user@10.11.12.1:$SALIDA ./resultados/"
echo "  o a una USB montada en el maestro:  cp $SALIDA /media/<usb>/ && sync"

cat <<FIN

  AL TERMINAR TODAS LAS SESIONES (no entre una y otra):
      bash scripts/00_preparar_nodos.sh --restaurar   # reactiva el turbo

  Siguiente fase: analisis (medias, medianas, desviacion, speedup,
  eficiencia, ajuste de Amdahl por minimos cuadrados y graficas).
======================================================================
FIN
