#!/usr/bin/env bash
# =============================================================================
#  run_diagnostico.sh — Orquesta el diagnostico del host en dos escenarios
#
#    A) VMs apagadas (estado guardado)  -> linea base limpia del host
#    B) VMs encendidas en reposo        -> escenario real del laboratorio
#
#  Uso (en una terminal del HOST, NO dentro de Claude Code):
#      setsid bash ~/Documents/ClaudeCode/pelican-backup/run_diagnostico.sh
#
#  Duracion: ~12 minutos. Pide la contrasena de polkit UNA vez al inicio.
#  Tras esa pregunta tienes 60 s para cerrar Claude Code, navegador y editor.
# =============================================================================
set -u
DIR="$HOME/Documents/ClaudeCode/pelican-backup"
DIAG="$DIR/00_diagnostico_host.sh"
V="virsh -c qemu:///system"
VMS="PelicanMaster PelicanNode1 PelicanNode2 PelicanNode3 PelicanNode4"
ESPERA=60

# Servicios que se pausan durante la medicion y se restauran al final.
# intel_lpmd es el importante: mueve tareas a los nucleos E.
SERVICIOS="intel_lpmd ollama docker containerd gnome-remote-desktop geoclue \
fwupd avahi-daemon ModemManager tailscaled dnf5daemon-server packagekit \
bolt pcscd udisks2 uresourced"

cd "$DIR" || exit 1
echo "== Pausando servicios no esenciales (se pedira la contrasena) =="
pkexec bash -c 'for s in '"$SERVICIOS"'; do systemctl is-active --quiet "$s" && { systemctl stop "$s" && echo "  parado: $s"; }; done' \
  || { echo "ERROR: no se pudieron parar los servicios"; exit 1; }

restaurar() {
    echo "== Restaurando servicios =="
    pkexec bash -c 'for s in '"$SERVICIOS"'; do systemctl start "$s" 2>/dev/null; done'
}
trap restaurar EXIT

echo
echo "########################################################################"
echo "#  CIERRA AHORA: Claude Code, navegador, editor, Spotify...            #"
echo "#  Empieza en $ESPERA segundos. No toques el equipo despues.            #"
echo "########################################################################"
for i in $(seq "$ESPERA" -10 10); do echo "   faltan ${i}s..."; sleep 10; done

# ---------------------------------------------------------------- ESCENARIO A
echo; echo "=== ESCENARIO A: guardando y apagando las VMs ==="
for v in PelicanNode1 PelicanNode2 PelicanNode3 PelicanNode4 PelicanMaster; do
    $V managedsave "$v" >/dev/null 2>&1 && echo "  guardada: $v"
done
sleep 30                      # que el host se estabilice tras el volcado a disco
echo "=== ESCENARIO A: midiendo (VMs apagadas) ==="
bash "$DIAG"
A=$(ls -t diagnostico_host_*.txt | head -1)
mv "$A" "diagnostico_A_vms_apagadas_${A#diagnostico_host_}"
echo "  -> diagnostico_A_vms_apagadas_${A#diagnostico_host_}"

# ---------------------------------------------------------------- ESCENARIO B
echo; echo "=== ESCENARIO B: restaurando las VMs ==="
$V start PelicanMaster >/dev/null && sleep 15
for i in 1 2 3 4; do $V start "PelicanNode$i" >/dev/null; done
sleep 45                      # que terminen de restaurar y queden en reposo

echo "=== Reaplicando anclado de vCPU ==="
i=0
for v in $VMS; do
    $V vcpupin "$v" 0 $((i*2)) --live && $V emulatorpin "$v" 12-15 --live
    printf "  %-14s -> CPU %s\n" "$v" $((i*2))
    i=$((i+1))
done
sleep 30                      # reposo antes de medir

echo "=== ESCENARIO B: midiendo (VMs encendidas en reposo) ==="
bash "$DIAG"
B=$(ls -t diagnostico_host_*.txt | head -1)
mv "$B" "diagnostico_B_vms_encendidas_${B#diagnostico_host_}"
echo "  -> diagnostico_B_vms_encendidas_${B#diagnostico_host_}"

echo
echo "======================================================================"
echo "  TERMINADO. Archivos en $DIR :"
ls -1 diagnostico_A_* diagnostico_B_* 2>/dev/null | tail -2
echo "  Las VMs quedan ENCENDIDAS y ancladas."
echo "======================================================================"
