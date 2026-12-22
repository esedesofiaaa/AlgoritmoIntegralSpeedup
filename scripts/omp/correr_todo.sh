#!/usr/bin/env bash
# =============================================================================
#  correr_todo.sh - lanza el experimento OpenMP completo con UN solo comando:
#  preparar (00, solo si hace falta) -> verificar (02) -> calibrar (03) ->
#  benchmark (04, 10 rondas en dos sesiones) -> empaquetar.
#  No pide contrasena si el portatil ya esta preparado, y no restaura el turbo.
#
#  No cambia el protocolo de 04_benchmark_omp.sh: lo invoca ronda a ronda con
#  sus mismas opciones (calentamiento al empezar cada sesion, 5 s entre
#  corridas, 60 s entre rondas) y, en la pausa entre rondas, imprime la tabla
#  de speedup acumulada. Asi los resultados se ven en vivo sin que nada
#  compita por CPU mientras se mide.
#
#  Uso:
#      bash scripts/omp/correr_todo.sh             # experimento real (~65 min)
#      bash scripts/omp/correr_todo.sh --prueba    # ensayo de ~4 min, n/10,
#                                                  # 4 rondas, salida aparte
#      bash scripts/omp/correr_todo.sh --desde K   # retoma en la ronda K
# =============================================================================
set -u
set -o pipefail

cd "$(dirname "$0")/../.."
RAIZ=$(pwd)

PRUEBA=0
DESDE=1
while [ $# -gt 0 ]; do
    case "$1" in
        --prueba) PRUEBA=1; shift ;;
        --desde)  DESDE="$2"; shift 2 ;;
        -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
        *) echo "Opcion desconocida: $1"; exit 1 ;;
    esac
done

if [ "$PRUEBA" -eq 1 ]; then
    N=210000000; R_TOTAL=4; R_MITAD=2; PAUSA_RONDA=2; PAUSA_CORRIDA=1
    LOGS="$RAIZ/logs/prueba"; SALIDA="$RAIZ/resultados/prueba/mediciones_prueba.csv"
    PREFIJO=prueba
    rm -rf "$LOGS" "$RAIZ/resultados/prueba"
else
    N=2100000000; R_TOTAL=10; R_MITAD=5; PAUSA_RONDA=60; PAUSA_CORRIDA=5
    LOGS="$RAIZ/logs"; SALIDA="$RAIZ/resultados/omp/mediciones_omp.csv"
    PREFIJO=omp
fi
mkdir -p "$LOGS"

# El equipo no debe suspenderse a mitad de la medicion.
if [ -z "${OMP_INHIBIDO:-}" ] && command -v systemd-inhibit >/dev/null 2>&1; then
    ARGS=""; [ "$PRUEBA" -eq 1 ] && ARGS="--prueba"; [ "$DESDE" -ne 1 ] && ARGS="$ARGS --desde $DESDE"
    OMP_INHIBIDO=1 exec systemd-inhibit --what=idle:sleep --who="experimento OpenMP" \
        --why="midiendo speedup" bash "$0" $ARGS
fi

NOTURBO=/sys/devices/system/cpu/intel_pstate/no_turbo
INICIO=$(date +%s)

tit()  { printf '\n\033[1m######################################################################\n#  %s\n######################################################################\033[0m\n' "$1"; }
fin()  { printf '\n\033[1;31m*** %s ***\033[0m\n' "$1"; exit 1; }
paso() { local s=$(( $(date +%s) - INICIO )); printf '  [transcurrido %dm %02ds]\n' $((s/60)) $((s%60)); }

# Tabla acumulada: media y dispersion del tiempo de computo, speedup y
# eficiencia por configuracion, sobre las corridas que no son calentamiento.
tabla() {
    [ -f "$SALIDA" ] || return
    awk -F, -v total="$R_TOTAL" '
        NR > 1 && $5 == 0 { k = $1 "," $2; c[k]++; s[k] += $11; q[k] += $11*$11; t[k] += $10
                            if ($15 + 0 >= 1e-10) malas++; validas++ }
        END {
            printf "\n  %-9s %-2s %-7s %-12s %-7s %-9s %-11s %s\n", "propuesta", "P", "rondas", "computo (s)", "CV %", "speedup", "eficiencia", "speedup total"
            np = split("pacheco ciclica", props, " ")
            for (i = 1; i <= np; i++) {
                p = props[i]
                for (P = 1; P <= 5; P++) {
                    k = p "," P; if (!(k in c)) continue
                    m = s[k]/c[k]; v = q[k]/c[k] - m*m; if (v < 0) v = 0
                    m1 = s[p ",1"]/c[p ",1"]; mt = t[k]/c[k]; mt1 = t[p ",1"]/c[p ",1"]
                    printf "  %-9s %-2d %-7d %-12.4f %-7.3f %-9.3f %-11s %.3f\n", p, P, c[k], m, 100*sqrt(v)/m, m1/m, sprintf("%.1f %%", 100*m1/m/P), mt1/mt
                }
            }
            printf "\n  corridas validas: %d de %d      fuera de tolerancia numerica: %d\n", validas, total*10, malas + 0
        }' "$SALIDA"
}

trap 'echo; echo "  INTERRUMPIDO. Para retomar:  bash scripts/omp/correr_todo.sh --desde <ronda>"; echo "  Recuerda restaurar el turbo: bash scripts/omp/00_preparar_fedora.sh --restaurar"; exit 130' INT TERM

# ------------------------------------------------------------ condiciones
tit "CONDICIONES DEL PORTATIL  -  $(date -Iseconds)$([ "$PRUEBA" -eq 1 ] && echo '   (MODO PRUEBA)')"
[ "$(cat /sys/class/power_supply/A*/online 2>/dev/null | head -1)" = "1" ] \
    && echo "  [OK]    enchufado a la corriente" || fin "el portatil esta con bateria: enchufalo"
VMS=$(virsh -c qemu:///system list --state-running --name 2>/dev/null | grep -c . || true)
[ "$VMS" -eq 0 ] && echo "  [OK]    ninguna maquina virtual encendida" || fin "hay $VMS maquina(s) virtual(es) encendida(s): apagalas"
for b in trap_pacheco_omp trap_ciclica_omp trap_pacheco_omp_debug trap_ciclica_omp_debug; do
    [ -x "bin/omp/$b" ] || { bash scripts/omp/01_compilar_omp.sh 2>&1 | tee "$LOGS/01_compilar.txt" || fin "no compilo"; break; }
done
echo "  [OK]    binarios compilados"
if [ "$(cat $NOTURBO 2>/dev/null)" != "1" ] || [ ! -r scripts/omp/lugares.txt ] || systemctl is-active --quiet intel_lpmd \
   || [ "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor)" != "performance" ]; then
    echo "  [..]    el portatil no esta preparado: ejecutando el paso 00 (pedira la contrasena)"
    bash scripts/omp/00_preparar_fedora.sh 2>&1 | tee "$LOGS/00_preparar.txt" || fin "fallo el paso 00"
fi
[ "$(cat $NOTURBO)" = "1" ] && echo "  [OK]    turbo desactivado, hilos en $(cat scripts/omp/lugares.txt)" || fin "el turbo sigue activo"
if [ "$PRUEBA" -eq 0 ]; then
    PESADOS=$(ps -eo comm= | grep -E -x 'msedge|chrome|firefox|claude-desktop|code|missioncenter' | sort | uniq -c | awk '{printf "%s(%d) ", $2, $1}')
    if [ -n "$PESADOS" ]; then
        printf '  [AVISO] programas pesados abiertos: %s\n          Cierralos y pulsa Enter (o Enter para seguir igual, Ctrl+C para cancelar): ' "$PESADOS"
        read -r _
    else echo "  [OK]    sin programas pesados abiertos"; fi
    if [ "$DESDE" -eq 1 ] && [ -f "$SALIDA" ]; then
        fin "ya existe $SALIDA: muevelo, o retoma con --desde <ronda>"
    fi
fi

# ------------------------------------------------------- verificar y calibrar
if [ "$DESDE" -eq 1 ]; then
    tit "PASO 02 - VERIFICACION"
    bash scripts/omp/02_verificar_omp.sh "$N" 2>&1 | tee "$LOGS/02_verificar.txt" \
        || fin "la verificacion fallo: no se mide. Revisa $LOGS/02_verificar.txt"
    paso

    tit "PASO 03 - CALIBRACION"
    bash scripts/omp/03_calibrar_omp.sh "$N" 2>&1 | tee "$LOGS/03_calibrar.txt" || fin "la calibracion fallo"
    if [ "$PRUEBA" -eq 0 ]; then
        grep -q "n ES ADECUADO" "$LOGS/03_calibrar.txt" || fin "n fuera de la ventana 20-60 s: no se mide"
    else
        echo "  (modo prueba: con n/10 es normal que diga FUERA DE LA VENTANA)"
    fi
    paso
fi

# ---------------------------------------------------- vigilancia de frecuencia
# Un muestreador minimo, anclado a un nucleo E que no se mide, anota cada 2 s
# la frecuencia de los cinco nucleos de medicion. Y tras cada ronda se compara
# el tiempo por evaluacion de f con el de la calibracion: si la CPU cambiara
# de velocidad, se corta en esa ronda en vez de seguir midiendo.
FREC="$LOGS/frecuencias.csv"
[ -f "$FREC" ] || echo "t,cpu0,cpu2,cpu4,cpu6,cpu8,pkg_temp" > "$FREC"
taskset -c 15 bash -c 'while :; do
    L=$(date +%s); for c in 0 2 4 6 8; do read -r f < /sys/devices/system/cpu/cpu$c/cpufreq/scaling_cur_freq; L="$L,$((f/1000))"; done
    read -r t < /sys/class/thermal/thermal_zone7/temp; echo "$L,$((t/1000))"; sleep 2; done' >> "$FREC" &
MUESTREADOR=$!
trap 'kill $MUESTREADOR 2>/dev/null' EXIT

# Referencia: la corrida MAS RAPIDA de la calibracion de cada propuesta (una
# media se contamina si una sola corrida de calibracion sufre una interferencia).
REF=$(awk '/PROPUESTA:/ { p = $2 } /corrida [0-9]/ { sub(/.*computo= */, ""); v = $1 + 0; if (!(p in m) || v < m[p]) m[p] = v }
           END { print m["pacheco"], m["ciclica"] }' "$LOGS/03_calibrar.txt" 2>/dev/null)
vigilar() {   # $1 = ronda. Devuelve 1 si 3 o mas corridas se desvian > 3 %
    [ "$(echo $REF | wc -w)" -eq 2 ] || return 0
    awk -F, -v r="$1" -v ref="$REF" -v n="$N" 'BEGIN { split(ref, m, " "); b["pacheco"] = m[1]/n; b["ciclica"] = m[2]/(2*n) }
        NR > 1 && $5 == 0 && $3 == r { k = ($1 == "ciclica") ? 2 : 1; d = ($11*$2/(k*n)) / b[$1]
            if (d > 1.03 || d < 0.97) { mal++; printf "  [AVISO] %s P=%d va a %.1f %% de la velocidad de la calibracion\n", $1, $2, 100/d } }
        END { exit (mal >= 3) }' "$SALIDA"
}

# ------------------------------------------------------------------ benchmark
for ronda in $(seq "$DESDE" "$R_TOTAL"); do
    if [ "$ronda" -le "$R_MITAD" ]; then S=1; PRIMERA=1; else S=2; PRIMERA=$((R_MITAD+1)); fi
    CAL="--sin-calentamiento"; [ "$ronda" -eq "$PRIMERA" ] && CAL=""
    tit "PASO 04 - SESION $S - RONDA $ronda DE $R_TOTAL"
    bash scripts/omp/04_benchmark_omp.sh --n "$N" --ronda-inicial "$ronda" --ronda-final "$ronda" \
        --pausa-entre-corridas "$PAUSA_CORRIDA" --salida "$SALIDA" --sesion "${PREFIJO}_s$S" $CAL 2>&1 \
        | grep --line-buffered -E '^    (pacheco|ciclica) |RONDA|ERROR|ATENCION' \
        | tee -a "$LOGS/04_sesion$S.txt" || fin "el benchmark se detuvo en la ronda $ronda. Retoma con --desde $ronda"
    echo
    echo "  ===== RESULTADOS ACUMULADOS TRAS LA RONDA $ronda ====="
    tabla | tee "$LOGS/tabla_en_vivo.txt"
    paso
    vigilar "$ronda" || fin "LA CPU CAMBIO DE VELOCIDAD en la ronda $ronda: medicion detenida. Revisa $FREC"
    if [ "$ronda" -lt "$R_TOTAL" ]; then
        echo "  ... pausa de $PAUSA_RONDA s entre rondas ..."
        sleep "$PAUSA_RONDA"
    fi
done

# ---------------------------------------------------------------------- cierre
tit "TERMINADO  -  $(date -Iseconds)"
tabla
paso
echo "  mediciones : $SALIDA"
echo "  registros  : $LOGS/"
if [ "$PRUEBA" -eq 0 ]; then
    tar czf resultados-openmp.tar.gz --exclude=prueba resultados logs && echo "  paquete    : $RAIZ/resultados-openmp.tar.gz"
    echo
    echo "  El turbo sigue APAGADO. Para devolver el portatil a su estado normal:"
    echo "      bash scripts/omp/00_preparar_fedora.sh --restaurar"
fi
