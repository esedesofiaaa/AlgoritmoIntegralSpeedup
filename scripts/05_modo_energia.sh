#!/usr/bin/env bash
# =============================================================================
#  05_modo_energia.sh   ***  CORRE EN EL NODO MAESTRO DE PelicanHPC  ***
#
#  Fija el modo de energia (energy_performance_preference del driver
#  amd-pstate-epp) en TODOS los nucleos de los nodos del hostfile y VERIFICA
#  que quedo aplicado. Sin argumento, solo muestra el estado actual.
#
#  El modo es una variable del experimento: cada sesion del benchmark debe
#  arrancar en un modo conocido y comprobado. Se pierde al reiniciar un nodo.
#
#  Uso:
#    bash scripts/05_modo_energia.sh                  # ver estado
#    bash scripts/05_modo_energia.sh performance      # medicion principal
#    bash scripts/05_modo_energia.sh balance          # = balance_performance
#
#  Sale con codigo 1 si algun nodo no quedo en el modo pedido.
# =============================================================================
set -u

cd "$(dirname "$0")/.."
RAIZ=$(pwd)
HOSTFILE="$RAIZ/scripts/hosts5.txt"
SSHO="-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no"

case "${1:-}" in
    "")          MODO="" ;;
    performance) MODO="performance" ;;
    balance)     MODO="balance_performance" ;;
    *) echo "Uso: $0 [performance|balance]"; exit 1 ;;
esac

[ -r "$HOSTFILE" ] || { echo "ERROR: falta $HOSTFILE (corre 00_preparar_nodos.sh)"; exit 1; }
NODOS=$(awk '!/^#/ && NF {print $1}' "$HOSTFILE")

FALLOS=0
for h in $NODOS; do
    R=$(ssh $SSHO "$h" "
        if [ -n '$MODO' ]; then
            for f in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
                echo $MODO | sudo -n tee \$f >/dev/null 2>&1
            done
        fi
        EPP=\$(cat /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference 2>/dev/null | sort -u | tr '\n' ' ')
        echo \"\$EPP|\$(cat /sys/devices/system/cpu/cpufreq/boost 2>/dev/null)|\$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null)\"
    " 2>/dev/null)
    EPP=$(echo "$R" | cut -d'|' -f1 | sed 's/ *$//')
    BOOST=$(echo "$R" | cut -d'|' -f2)
    FMAX=$(echo "$R" | cut -d'|' -f3)
    ESTADO="ok"
    if [ -z "$R" ]; then ESTADO="SIN RESPUESTA"
    elif [ -n "$MODO" ] && [ "$EPP" != "$MODO" ]; then ESTADO="NO APLICADO"; fi
    [ "$ESTADO" = "ok" ] || FALLOS=$((FALLOS+1))
    printf "  %-12s epp=%-20s boost=%-2s fmax=%-8s %s\n" "$h" "$EPP" "$BOOST" "$FMAX" "$ESTADO"
done

if [ "$FALLOS" -gt 0 ]; then echo "  $FALLOS nodo(s) con problemas."; exit 1; fi
[ -n "$MODO" ] && echo "  Modo '$MODO' aplicado y verificado en todos los nodos."
exit 0
