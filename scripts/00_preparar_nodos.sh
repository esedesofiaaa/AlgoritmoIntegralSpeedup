#!/usr/bin/env bash
# =============================================================================
#  00_preparar_nodos.sh   ***  CORRE EN EL NODO MAESTRO DE PelicanHPC  ***
#
#  Sustituye a scripts/host/00_preparar_host.sh, que era para el montaje con
#  VMs sobre un solo host Fedora (virsh, vcpupin, intel_lpmd). Con 5 maquinas
#  fisicas nada de eso aplica.
#
#  Que hace:
#    1. Descubre los nodos vivos del cluster y GENERA scripts/hosts5.txt con
#       el maestro primero y slots=1 en todas las lineas.
#    2. Desactiva el turbo en las 5 maquinas (si el SO lo permite).
#    3. Verifica NFS, SSH sin contrasena y version de MPI.
#
#  Uso:  bash scripts/00_preparar_nodos.sh
#        bash scripts/00_preparar_nodos.sh --restaurar    (reactiva el turbo)
# =============================================================================
set -u
cd "$(dirname "$0")/.."
RAIZ=$(pwd)
HOSTFILE="$RAIZ/scripts/hosts5.txt"
NOTURBO=/sys/devices/system/cpu/intel_pstate/no_turbo
AMDBOOST=/sys/devices/system/cpu/cpufreq/boost   # AMD (amd-pstate/acpi-cpufreq): 1=turbo, 0=apagado

ok()   { printf '  [OK]    %s\n' "$1"; }
warn() { printf '  [AVISO] %s\n' "$1"; }
err()  { printf '  [ERROR] %s\n' "$1"; }
tit()  { printf '\n== %s ==\n' "$1"; }
SSHO="-o StrictHostKeyChecking=no -o ConnectTimeout=5 -o BatchMode=yes"

# ------------------------------------------------- descubrir los nodos vivos
descubrir() {
    local yo lista=""
    yo=$(hostname -I 2>/dev/null | awk '{print $1}')
    [ -z "$yo" ] && yo=$(hostname -i 2>/dev/null | awk '{print $1}')
    lista="$yo"                                  # el maestro SIEMPRE primero
    # PelicanHPC mantiene su propia lista de nodos; se prueban las rutas usuales
    for f in /home/user/tmp/bhosts /home/user/bhosts /etc/bhosts; do
        [ -r "$f" ] || continue
        while read -r ip _; do
            case "$ip" in ''|\#*) continue;; esac
            [ "$ip" = "$yo" ] && continue
            lista="$lista $ip"
        done < "$f"
        break
    done
    # si no aparecio ningun bhosts, se barre la subred del maestro
    if [ "$(echo $lista | wc -w)" -le 1 ]; then
        local base
        base=$(echo "$yo" | cut -d. -f1-3)
        for i in $(seq 1 20); do
            [ "$base.$i" = "$yo" ] && continue
            ping -c1 -W1 "$base.$i" >/dev/null 2>&1 && lista="$lista $base.$i"
        done
    fi
    echo "$lista"
}

# ---------------------------------------------------------------- RESTAURAR
if [ "${1:-}" = "--restaurar" ]; then
    echo "REACTIVANDO EL TURBO EN TODOS LOS NODOS"
    for h in $(descubrir); do
        if sudo -n true 2>/dev/null; then
            ssh $SSHO "$h" "
                if [ -e $NOTURBO ]; then echo 0 | sudo tee $NOTURBO >/dev/null 2>&1
                else echo 1 | sudo tee $AMDBOOST >/dev/null 2>&1; fi" 2>/dev/null \
                && ok "$h: turbo reactivado" || warn "$h: no se pudo"
        fi
    done
    echo "Si lo desactivaste desde la BIOS, hay que revertirlo alli."
    exit 0
fi

echo "======================================================================"
echo "  PREPARACION DEL CLUSTER FISICO  -  $(date -Iseconds)"
echo "======================================================================"

# ------------------------------------------------------------- 1. TOPOLOGIA
tit "1. Descubrimiento de nodos"
NODOS=$(descubrir)
NN=$(echo $NODOS | wc -w)
MAESTRO=$(echo $NODOS | awk '{print $1}')
echo "  maestro : $MAESTRO"
echo "  nodos   : $NODOS"
echo "  total   : $NN"
if [ "$NN" -lt 2 ]; then
    err "solo se encontro el maestro. Los esclavos no arrancaron por PXE."
    err "Revisa: switch encendido, cables, PXE habilitado en la BIOS de cada nodo."
    exit 1
fi
[ "$NN" -ne 5 ] && warn "se esperaban 5 nodos y hay $NN. Ajusta el experimento o revisa el arranque."

# ------------------------------------------------------------- 2. HOSTFILE
tit "2. Generando el hostfile"
{
  echo "# Generado por 00_preparar_nodos.sh el $(date -Iseconds)"
  echo "# El maestro va PRIMERO: el rank 0 toma las marcas de tiempo y debe"
  echo "# caer en la misma maquina que la shell que ejecuta el benchmark."
  echo "# slots=1 fuerza UN proceso por maquina."
  for h in $NODOS; do printf "%-15s slots=1\n" "$h"; done
} > "$HOSTFILE"
ok "escrito $HOSTFILE"
sed 's/^/    /' "$HOSTFILE"

# ------------------------------------------------ 3. SSH SIN CONTRASENA
tit "3. SSH sin contrasena hacia cada nodo"
FALLOS=0
for h in $NODOS; do
    [ "$h" = "$MAESTRO" ] && { ok "$h (maestro, local)"; continue; }
    if ssh $SSHO "$h" 'echo vivo' >/dev/null 2>&1; then ok "$h responde"
    else err "$h NO responde por SSH"; FALLOS=$((FALLOS+1)); fi
done

# ----------------------------------------------------------- 4. NFS
tit "4. Directorio compartido por NFS"
MARCA="$HOME/.nfs_test_$$"
touch "$MARCA"
for h in $NODOS; do
    [ "$h" = "$MAESTRO" ] && continue
    if ssh $SSHO "$h" "test -f $MARCA" 2>/dev/null; then ok "$h ve $HOME"
    else err "$h NO ve $HOME (sin NFS no hay binarios en los esclavos)"; FALLOS=$((FALLOS+1)); fi
done
rm -f "$MARCA"

# ----------------------------------------------------------- 5. TURBO
tit "5. Desactivar el turbo en cada nodo"
echo "  Con una maquina por nodo, el sesgo de turbo multinucleo desaparece,"
echo "  pero queda el efecto de DURACION: la corrida de P=1 dura ~5 veces mas"
echo "  que la de P=5 en el maestro, y si la CPU hace boost solo al principio,"
echo "  la corrida larga queda penalizada."
echo
SIN_TURBO=0
for h in $NODOS; do
    R=$(ssh $SSHO "$h" "
        if [ -w $NOTURBO ] || sudo -n test -w $NOTURBO 2>/dev/null; then
            echo 1 | sudo -n tee $NOTURBO >/dev/null 2>&1
            echo \"ESTADO:\$(cat $NOTURBO 2>/dev/null)\"
        elif [ -r $NOTURBO ]; then echo \"SOLO_LECTURA:\$(cat $NOTURBO)\"
        elif [ -e $AMDBOOST ]; then
            echo 0 | sudo -n tee $AMDBOOST >/dev/null 2>&1
            [ \"\$(cat $AMDBOOST 2>/dev/null)\" = 0 ] && echo ESTADO:1 || echo ESTADO:0
        else echo NO_EXISTE; fi" 2>/dev/null)
    case "$R" in
        ESTADO:1)        ok  "$h: turbo desactivado" ;;
        ESTADO:0|SOLO*)  warn "$h: no se pudo desactivar desde el SO"; SIN_TURBO=$((SIN_TURBO+1)) ;;
        NO_EXISTE)       warn "$h: sin control de turbo (ni intel_pstate ni cpufreq/boost)"; SIN_TURBO=$((SIN_TURBO+1)) ;;
        *)               warn "$h: sin respuesta"; SIN_TURBO=$((SIN_TURBO+1)) ;;
    esac
done
if [ "$SIN_TURBO" -gt 0 ]; then
    echo
    warn "$SIN_TURBO nodo(s) sin turbo desactivado desde el sistema."
    echo "  ALTERNATIVA (mejor, y persiste): desactivarlo en la BIOS de cada"
    echo "  maquina. Busca 'Intel Turbo Boost', 'Turbo Mode' o 'Core Performance"
    echo "  Boost' y ponlo en Disabled. Al ser maquinas identicas, el menu es"
    echo "  el mismo en las cinco."
    echo "  Si no se puede en ninguna de las dos formas: se mide igual, pero hay"
    echo "  que declararlo como limitacion y esperar mas dispersion."
fi

# ------------------------------------------------------- 6. ENTORNO MPI
tit "6. Entorno MPI"
MPIV=$(mpirun --version 2>&1 | head -1)
echo "  $MPIV"
if echo "$MPIV" | grep -qE ' 1\.[0-6]\.'; then
    ok "Open MPI antiguo -> los scripts 02/03/04 usaran '-bynode'"
else
    ok "Open MPI reciente -> los scripts 02/03/04 usaran '--map-by node'"
fi
for h in $NODOS; do
    V=$(ssh $SSHO "$h" 'mpirun --version 2>&1 | head -1' 2>/dev/null)
    [ "$V" = "$MPIV" ] && ok "$h: misma version" || warn "$h: version distinta ($V)"
done

# --------------------------------------------------------------- RESULTADO
tit "RESULTADO"
if [ "$FALLOS" -eq 0 ]; then
    echo "  Cluster listo con $NN nodos."
    echo
    echo "  Siguiente:  bash scripts/00b_linea_base.sh"
    exit 0
else
    echo "  $FALLOS problema(s). Resuelvelos antes de seguir."
    exit 1
fi
