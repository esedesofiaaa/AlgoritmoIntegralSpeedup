#!/usr/bin/env bash
# =============================================================================
#  00_preparar_host.sh   ***  CORRE EN EL HOST FEDORA, NO EN LAS VMs  ***
#
#  Deja el host en el estado de medicion validado por el diagnostico del
#  19-sep-2026, y lo restaura al terminar.
#
#  Que hace y por que (todo respaldado por diag-pack/):
#    1. Apaga el turbo. Con turbo, 1 nucleo activo sube mas que 5 activos, lo
#       que infla T(1) respecto de T(5): el techo de speedup medido cae de
#       4,96 a 4,45 (error del 11% atribuible solo a la CPU).
#       Ademas la frecuencia pasa de CV 2,61% a CV 0,02%.
#    2. Ancla cada vCPU a un P-core distinto (0,2,4,6,8) y los hilos de
#       emulacion de QEMU a los E-cores (12-15).
#    3. Pausa intel_lpmd, que reubica tareas a los E-cores y romperia el
#       anclado.
#    4. Fija el perfil de plataforma en 'performance'.
#
#  NO fuerza el ventilador: con el turbo apagado la CPU se queda en 66 C,
#  con 34 C de margen. Medido, no supuesto.
#
#  Uso:
#      bash 00_preparar_host.sh              # preparar
#      bash 00_preparar_host.sh --restaurar  # devolver todo a como estaba
#
#  Nota: se pierde al reiniciar. Hay que volver a ejecutarlo en cada sesion.
# =============================================================================
set -u

V="virsh -c qemu:///system"
VMS="PelicanMaster PelicanNode1 PelicanNode2 PelicanNode3 PelicanNode4"
PCORES="0 2 4 6 8"
ECORES="12-15"
SERVICIOS="intel_lpmd"

ok()   { printf '  [OK]   %s\n' "$1"; }
warn() { printf '  [AVISO] %s\n' "$1"; }
err()  { printf '  [ERROR] %s\n' "$1"; }
tit()  { printf '\n== %s ==\n' "$1"; }

# ----------------------------------------------------------------- RESTAURAR
if [ "${1:-}" = "--restaurar" ]; then
    echo "RESTAURANDO EL HOST AL ESTADO NORMAL"
    tit "Turbo"
    if pkexec sh -c 'echo 0 > /sys/devices/system/cpu/intel_pstate/no_turbo'; then
        ok "turbo reactivado (no_turbo=0)"
    else err "no se pudo reactivar el turbo"; fi
    tit "Servicios"
    for s in $SERVICIOS; do
        pkexec systemctl start "$s" 2>/dev/null && ok "reiniciado: $s" || warn "no se pudo reiniciar: $s"
    done
    echo
    echo "El anclado de vCPU se deja puesto (no estorba)."
    echo "Host restaurado."
    exit 0
fi

echo "======================================================================"
echo "  PREPARACION DEL HOST PARA UNA SESION DE MEDICION"
echo "  $(date -Iseconds)"
echo "======================================================================"

# --------------------------------------------------------------- 1. TURBO
tit "1. Desactivar el turbo"
if [ ! -w /sys/devices/system/cpu/intel_pstate/no_turbo ] && [ ! -r /sys/devices/system/cpu/intel_pstate/no_turbo ]; then
    err "no existe intel_pstate/no_turbo; revisa el driver de frecuencia"
    exit 1
fi
pkexec sh -c 'echo 1 > /sys/devices/system/cpu/intel_pstate/no_turbo'
NT=$(cat /sys/devices/system/cpu/intel_pstate/no_turbo)
if [ "$NT" = "1" ]; then ok "turbo DESACTIVADO (no_turbo=1)"
else err "el turbo sigue activo; las mediciones tendran un sesgo del ~11%"; exit 1; fi

# --------------------------------------------------- 2. PERFIL DE PLATAFORMA
tit "2. Perfil de plataforma"
if [ -w /sys/firmware/acpi/platform_profile ] || [ -r /sys/firmware/acpi/platform_profile ]; then
    ACTUAL=$(cat /sys/firmware/acpi/platform_profile 2>/dev/null)
    if [ "$ACTUAL" != "performance" ]; then
        pkexec sh -c 'echo performance > /sys/firmware/acpi/platform_profile' 2>/dev/null \
            && ok "perfil cambiado a 'performance'" || warn "no se pudo cambiar (estaba en '$ACTUAL')"
    else ok "ya estaba en 'performance'"; fi
else warn "platform_profile no disponible"; fi

# ------------------------------------------------------------ 3. SERVICIOS
tit "3. Pausar servicios que interfieren"
for s in $SERVICIOS; do
    if systemctl is-active --quiet "$s"; then
        pkexec systemctl stop "$s" && ok "parado: $s" || warn "no se pudo parar: $s"
    else ok "$s ya estaba parado"; fi
done
echo "  (thermald y asusd se dejan activos a proposito: gobiernan la"
echo "   proteccion termica y el ventilador)"

# -------------------------------------------------------- 4. VMs Y ANCLADO
FALLO_ANCLADO=0
tit "4. Encender las VMs y anclar vCPU"
for v in $VMS; do
    estado=$($V domstate "$v" 2>/dev/null)
    case "$estado" in
        running) ok "$v ya esta corriendo" ;;
        *)       $V start "$v" >/dev/null 2>&1 && ok "$v arrancada" \
                 || { err "no se pudo arrancar $v"; } ;;
    esac
done
# Espera adaptativa: restaurar un managedsave tarda segundos, pero un arranque
# real por PXE tarda ~2 min. Se espera a que las 5 respondan, con tope.
echo "  esperando a que las VMs esten listas (hasta 180 s)..."
ESPERADAS=$(echo $VMS | wc -w)
t=0
while [ "$t" -lt 180 ]; do
    LISTAS=0
    for v in $VMS; do
        [ "$($V domstate "$v" 2>/dev/null)" = "running" ] && LISTAS=$((LISTAS+1))
    done
    [ "$LISTAS" -eq "$ESPERADAS" ] && break
    sleep 5; t=$((t+5))
done
if [ "$LISTAS" -eq "$ESPERADAS" ]; then ok "las $ESPERADAS VMs estan corriendo (${t}s)"
else err "solo $LISTAS de $ESPERADAS VMs corriendo tras ${t}s; revisa antes de medir"; fi
sleep 10
i=0
for v in $VMS; do
    c=$(echo $PCORES | cut -d' ' -f$((i+1)))
    if $V vcpupin "$v" 0 "$c" --live >/dev/null 2>&1; then
        $V emulatorpin "$v" "$ECORES" --live >/dev/null 2>&1
        ok "$v: vCPU 0 -> P-core $c   (emulador -> E-cores $ECORES)"
    else
        err "$v: NO se pudo anclar la vCPU. Las mediciones tendrian ruido por"
        err "    migracion entre nucleos P y E. Corrige esto antes de medir."
        FALLO_ANCLADO=1
    fi
    i=$((i+1))
done

# ------------------------------------------------------------ 5. VERIFICAR
tit "5. Verificacion final"
echo "  no_turbo          = $(cat /sys/devices/system/cpu/intel_pstate/no_turbo)  (debe ser 1)"
echo "  platform_profile  = $(cat /sys/firmware/acpi/platform_profile 2>/dev/null)"
echo "  frecuencia actual = $(awk '/cpu MHz/{s+=$4;n++} END{printf "%.0f", s/n}' /proc/cpuinfo) MHz (debe rondar 2300)"
echo
echo "  Anclado:"
for v in $VMS; do
    a=$($V vcpuinfo "$v" 2>/dev/null | awk '/CPU Affinity/{print $3}')
    printf "    %-16s %s\n" "$v" "${a:-no disponible}"
done

echo
echo "======================================================================"
echo "  $([ "$FALLO_ANCLADO" -eq 0 ] && echo "HOST LISTO." || echo "HOST NO LISTO: fallo el anclado de alguna VM.")"
echo
echo "  ANTES de lanzar el benchmark, cierra a mano:"
echo "     navegador, editor, Claude Desktop, Mission Center"
echo "  (consumian mas CPU que las propias VMs)"
echo
echo "  Ahora entra al maestro por SSH y sigue con 02_verificar.sh."
echo
echo "  AL TERMINAR:   bash 00_preparar_host.sh --restaurar"
echo "======================================================================"
