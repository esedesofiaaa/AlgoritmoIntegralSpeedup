#!/usr/bin/env bash
# =============================================================================
#  00_preparar_fedora.sh   ***  CORRE EN EL PORTATIL FEDORA (sin VMs)  ***
#
#  Deja el portatil en el estado de medicion validado por el diagnostico del
#  19-sep-2026 (diag-pack/) y elige los nucleos donde iran los hilos OpenMP.
#
#  Que hace y por que:
#    1. Apaga el turbo. Con turbo, 1 nucleo activo sube mas que 5 activos:
#       el techo de speedup del hardware cae de 4,96 a 4,45 (sesgo del 11 %).
#    2. Perfil de plataforma 'performance'.
#    3. Pausa intel_lpmd, que mueve tareas a los nucleos E y romperia el
#       anclado de los hilos.
#    4. Elige UN hilo logico por nucleo FISICO de tipo P (rapido) y escribe la
#       lista en scripts/omp/lugares.txt con la sintaxis de OMP_PLACES. Asi:
#         - ningun hilo cae en un nucleo E (lento), y
#         - dos hilos nunca comparten un nucleo fisico (hyperthreading).
#       En el i7-12650H del diagnostico salen las CPU 0,2,4,6,8.
#
#  Uso:
#      bash scripts/omp/00_preparar_fedora.sh              # preparar
#      bash scripts/omp/00_preparar_fedora.sh --restaurar  # devolver todo
#
#  Se pierde al reiniciar: hay que ejecutarlo en cada sesion de medicion.
# =============================================================================
set -u

cd "$(dirname "$0")/../.."
RAIZ=$(pwd)
LUGARES="$RAIZ/scripts/omp/lugares.txt"
NOTURBO=/sys/devices/system/cpu/intel_pstate/no_turbo
PERFIL=/sys/firmware/acpi/platform_profile
MINPCT=/sys/devices/system/cpu/intel_pstate/min_perf_pct
SERVICIOS="intel_lpmd"
NHILOS=5                       # P = 1..5, igual que el experimento MPI

ok()   { printf '  [OK]    %s\n' "$1"; }
warn() { printf '  [AVISO] %s\n' "$1"; }
err()  { printf '  [ERROR] %s\n' "$1"; }
tit()  { printf '\n== %s ==\n' "$1"; }

# ----------------------------------------------------------------- RESTAURAR
if [ "${1:-}" = "--restaurar" ]; then
    echo "RESTAURANDO EL PORTATIL"
    pkexec sh -c "echo 0 > $NOTURBO; echo 10 > $MINPCT; for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo powersave > \$g; done" \
        && ok "turbo reactivado (no_turbo=0) y gobernador 'powersave'" \
        || err "no se pudo reactivar el turbo"
    for s in $SERVICIOS; do
        pkexec systemctl start "$s" 2>/dev/null && ok "reiniciado: $s" || warn "no se pudo reiniciar: $s"
    done
    exit 0
fi

echo "======================================================================"
echo "  PREPARACION DEL FEDORA PARA MEDIR OPENMP  -  $(date -Iseconds)"
echo "======================================================================"

# --------------------------------------------------------------- 1. TURBO
tit "1. Desactivar el turbo"
if [ ! -e "$NOTURBO" ]; then err "no existe $NOTURBO (¿driver intel_pstate?)"; exit 1; fi
pkexec sh -c "echo 1 > $NOTURBO"
if [ "$(cat $NOTURBO)" = "1" ]; then ok "turbo DESACTIVADO (no_turbo=1)"
else err "el turbo sigue activo: el speedup tendria un sesgo del ~11 %"; exit 1; fi

# --------------------------------------------------- 2. PERFIL DE PLATAFORMA
tit "2. Perfil de plataforma"
if [ -e "$PERFIL" ]; then
    ACTUAL=$(cat "$PERFIL")
    if [ "$ACTUAL" != "performance" ]; then
        pkexec sh -c "echo performance > $PERFIL" 2>/dev/null \
            && ok "perfil cambiado a 'performance'" || warn "no se pudo cambiar (estaba en '$ACTUAL')"
    else ok "ya estaba en 'performance'"; fi
else warn "platform_profile no disponible"; fi
# Gobernador 'performance' y minimo = maximo sin turbo (50 % de 4600 MHz en
# los nucleos P): el hardware no puede elegir por su cuenta una frecuencia
# menor y todas las corridas se miden a la misma velocidad.
GOV=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)
if [ "$GOV" != "performance" ] || [ "$(cat $MINPCT)" != "50" ]; then
    pkexec sh -c "for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo performance > \$g; done; echo 50 > $MINPCT"
fi
GOV=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)
[ "$GOV" = "performance" ] && ok "gobernador 'performance', min_perf_pct=$(cat $MINPCT)" \
                           || { err "el gobernador sigue en '$GOV'"; exit 1; }

# ------------------------------------------------------------ 3. SERVICIOS
tit "3. Pausar servicios que mueven tareas entre nucleos"
for s in $SERVICIOS; do
    if systemctl is-active --quiet "$s"; then
        pkexec systemctl stop "$s" && ok "parado: $s" || warn "no se pudo parar: $s"
    else ok "$s ya estaba parado (o no existe)"; fi
done

# ------------------------------------------------ 4. NUCLEOS PARA LOS HILOS
tit "4. Elegir un hilo logico por nucleo fisico P"
# En los Intel hibridos el kernel publica la lista de CPU de los nucleos P en
# /sys/devices/cpu_core/cpus (los E estan en cpu_atom). Si no existe, la CPU
# no es hibrida y valen todos los nucleos.
expandir() {   # "0-3,8" -> "0 1 2 3 8"
    echo "$1" | tr ',' '\n' | while IFS=- read -r a b; do
        [ -n "$b" ] && seq "$a" "$b" || echo "$a"; done | tr '\n' ' '
}
if [ -r /sys/devices/cpu_core/cpus ]; then
    CANDIDATAS=$(expandir "$(cat /sys/devices/cpu_core/cpus)")
    ok "CPU hibrida: nucleos P = $(cat /sys/devices/cpu_core/cpus), E = $(cat /sys/devices/cpu_atom/cpus 2>/dev/null)"
else
    CANDIDATAS=$(expandir "$(cat /sys/devices/system/cpu/online)")
    warn "no se detectaron nucleos P/E: se usan todos los nucleos"
fi
ELEGIDAS=""
for c in $CANDIDATAS; do
    # primer hilo de su nucleo fisico = el menor de sus hermanos
    hermanos=$(cat /sys/devices/system/cpu/cpu$c/topology/thread_siblings_list)
    primero=$(expandir "$hermanos" | awk '{print $1}')
    [ "$primero" = "$c" ] && ELEGIDAS="$ELEGIDAS $c"
done
ELEGIDAS=$(echo $ELEGIDAS | cut -d' ' -f1-$NHILOS)
if [ "$(echo $ELEGIDAS | wc -w)" -lt "$NHILOS" ]; then
    err "solo hay $(echo $ELEGIDAS | wc -w) nucleos P fisicos; se necesitan $NHILOS"; exit 1
fi
PLACES=$(echo $ELEGIDAS | sed 's/\([0-9]*\)/{\1}/g; s/ /,/g')
echo "$PLACES" > "$LUGARES"
ok "hilos 0..$((NHILOS-1)) -> CPU $ELEGIDAS"
ok "escrito $LUGARES:  OMP_PLACES=\"$PLACES\""

# ------------------------------------------------------------ 5. VERIFICAR
tit "5. Verificacion final"
echo "  no_turbo          = $(cat $NOTURBO)  (debe ser 1)"
echo "  platform_profile  = $(cat $PERFIL 2>/dev/null)"
echo "  frecuencia actual = $(awk '/cpu MHz/{s+=$4;n++} END{printf "%.0f", s/n}' /proc/cpuinfo) MHz (debe rondar 2300)"
echo "  compilador        = $(g++ --version | head -1)"
echo
echo "======================================================================"
echo "  PORTATIL LISTO. Antes de medir:"
echo "    - enchufado a la corriente"
echo "    - cierra navegador, editor, Claude Desktop, Mission Center"
echo "    - NO enciendas las maquinas virtuales de Pelican"
echo "  Siguiente:  bash scripts/omp/01_compilar_omp.sh"
echo "  Al terminar: bash scripts/omp/00_preparar_fedora.sh --restaurar"
echo "======================================================================"
