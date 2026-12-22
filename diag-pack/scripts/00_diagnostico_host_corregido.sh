#!/usr/bin/env bash
# =============================================================================
#  00_diagnostico_host.sh
#
#  CORRE EN EL HOST FEDORA (no dentro de las VMs de PelicanHPC).
#
#  Objetivo: determinar si la CPU reduce su frecuencia bajo carga sostenida y,
#  en caso afirmativo, si el limitante es la TEMPERATURA (el ventilador ayuda)
#  o el PRESUPUESTO DE POTENCIA PL1/PL2 (el ventilador no ayuda).
#
#  Genera un archivo .txt con todos los resultados.
#
#  Uso:   bash 00_diagnostico_host.sh
#  Dura:  ~4 minutos. No toques el equipo mientras corre.
# =============================================================================

set -u

DUR_REPOSO=15      # segundos de linea base en reposo
DUR_CARGA=150      # segundos de carga sostenida
DUR_ENFRIA=30      # segundos de observacion del enfriamiento
NHILOS=5           # 5 hilos = las 5 VMs del cluster

TS=$(date +%Y%m%d_%H%M%S)
OUT="diagnostico_host_${TS}.txt"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

exec > >(tee "$OUT") 2>&1

linea() { printf '%s\n' "----------------------------------------------------------------------"; }
titulo() { echo; linea; echo "  $1"; linea; }

echo "======================================================================"
echo "  DIAGNOSTICO DEL HOST - Laboratorio Integral MPI"
echo "  Fecha: $(date -Iseconds)"
echo "  Archivo de salida: $OUT"
echo "======================================================================"

# ---------------------------------------------------------------- 1. SISTEMA
titulo "1. IDENTIDAD DEL SISTEMA"
echo "Kernel  : $(uname -r)"
echo "Distro  : $(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME")"
echo "CPU     : $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//')"
echo "Cargador de bateria conectado:"
for ps in /sys/class/power_supply/A{C,DP}*/online /sys/class/power_supply/*/online; do
    [ -r "$ps" ] && echo "   $ps = $(cat "$ps")  (1=enchufado, 0=bateria)"
done 2>/dev/null | sort -u

# ------------------------------------------------------------- 2. TOPOLOGIA
titulo "2. TOPOLOGIA (deteccion de nucleos P y E)"
lscpu -e=CPU,CORE,SOCKET,MAXMHZ,MINMHZ 2>/dev/null || lscpu -e
echo
echo "Resumen:"
lscpu | grep -E '^(CPU\(s\)|Thread|Core|Socket|Model name|CPU max|CPU min)' || true

# Selecciona NHILOS CPUs logicas: una por nucleo fisico, de los de MAXMHZ mas alto (P-cores)
CPULIST=$(lscpu -e=CPU,CORE,MAXMHZ 2>/dev/null | tail -n +2 \
  | sort -k3,3gr -k2,2n \
  | awk '!seen[$2]++ {print $1}' \
  | head -n "$NHILOS" | paste -sd, -)

if [ -z "$CPULIST" ]; then
    CPULIST=$(seq 0 $((NHILOS-1)) | paste -sd, -)
    echo "AVISO: no se pudo detectar la topologia; usando CPUs $CPULIST"
fi
echo
echo ">>> CPUs logicas elegidas para la prueba de carga: $CPULIST"
echo "    (una por nucleo fisico, priorizando los de mayor frecuencia maxima = P-cores)"
IFS=',' read -ra CPUARR <<< "$CPULIST"

# ------------------------------------------------- 3. GOBERNADOR Y TURBO
titulo "3. ESTADO DEL ESCALADO DE FRECUENCIA"
echo "Driver de frecuencia:"
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null || echo "   (no disponible)"
echo "Gobernador actual:"
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo "   (no disponible)"
echo "Gobernadores disponibles:"
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors 2>/dev/null || echo "   (no disponible)"
echo
if [ -r /sys/devices/system/cpu/intel_pstate/no_turbo ]; then
    NT=$(cat /sys/devices/system/cpu/intel_pstate/no_turbo)
    echo "intel_pstate/no_turbo = $NT   ->  $([ "$NT" = "1" ] && echo 'TURBO DESACTIVADO' || echo 'TURBO ACTIVO')"
    echo "intel_pstate/max_perf_pct = $(cat /sys/devices/system/cpu/intel_pstate/max_perf_pct 2>/dev/null)"
else
    echo "intel_pstate/no_turbo: no existe (driver distinto de intel_pstate)"
    [ -r /sys/devices/system/cpu/cpufreq/boost ] && \
        echo "cpufreq/boost = $(cat /sys/devices/system/cpu/cpufreq/boost)  (1=turbo activo)"
fi
echo
echo "Perfil de plataforma (platform_profile):"
cat /sys/firmware/acpi/platform_profile 2>/dev/null && \
    echo "   opciones: $(cat /sys/firmware/acpi/platform_profile_choices 2>/dev/null)" || echo "   (no disponible)"

# ------------------------------------------------------- 4. LIMITES RAPL
titulo "4. LIMITES DE POTENCIA (RAPL)"
RAPL=/sys/class/powercap/intel-rapl:0
if [ -d "$RAPL" ]; then
    echo "Zona: $(cat $RAPL/name 2>/dev/null)"
    for c in "$RAPL"/constraint_*_name; do
        [ -r "$c" ] || continue
        base="${c%_name}"
        nm=$(cat "$c")
        pw=$(cat "${base}_power_limit_uw" 2>/dev/null)
        tw=$(cat "${base}_time_window_us" 2>/dev/null)
        [ -n "$pw" ] && printf "   %-12s limite = %6.1f W   ventana (tau) = %s us\n" \
            "$nm" "$(awk -v v="$pw" 'BEGIN{print v/1e6}')" "${tw:-n/d}"
    done
    echo
    echo "   PL1 = potencia sostenida (la que manda tras el tau)"
    echo "   PL2 = potencia de rafaga (los primeros 'tau' segundos)"
else
    echo "RAPL no disponible en $RAPL"
fi

# --------------------------------------------------------- 5. SENSORES
titulo "5. SENSORES DE TEMPERATURA DISPONIBLES"
if command -v sensors >/dev/null 2>&1; then
    echo "lm_sensors: SI"
    sensors 2>/dev/null | head -30
else
    echo "lm_sensors: NO instalado  (dnf install lm_sensors)  -> se usara /sys"
fi
echo
echo "Zonas termicas en /sys:"
for z in /sys/class/thermal/thermal_zone*; do
    [ -r "$z/temp" ] || continue
    printf "   %-28s tipo=%-20s temp=%.1f C\n" "$z" "$(cat $z/type 2>/dev/null)" \
        "$(awk -v v="$(cat $z/temp)" 'BEGIN{print v/1000}')"
done 2>/dev/null

# ------------------------------------------ 6. COMPILAR CARGA REPRESENTATIVA
titulo "6. COMPILANDO LA CARGA DE PRUEBA"
cat > "$TMP/carga.c" <<'C_EOF'
/* Carga identica a la del laboratorio: f(x) = x*sin^2(x) */
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <time.h>
static double ahora(void){
    struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t);
    return t.tv_sec + t.tv_nsec/1e9;
}
int main(int argc,char**argv){
    double seg = (argc>1)? atof(argv[1]) : 60.0;
    double t0 = ahora(), acc = 0.0, h = 1e-6;
    long long i = 0, vueltas = 0;
    while (ahora() - t0 < seg) {
        for (i = 0; i < 20000000LL; i++) {
            double x = (double)i * h;
            double s = sin(x);
            acc += x*s*s;
        }
        vueltas++;
    }
    fprintf(stderr,"vueltas=%lld acc=%.3f\n", vueltas, acc);
    return 0;
}
C_EOF
if gcc -O2 -o "$TMP/carga" "$TMP/carga.c" -lm 2>"$TMP/gcc.log"; then
    echo "OK - carga compilada"
else
    echo "ERROR compilando la carga:"; cat "$TMP/gcc.log"; exit 1
fi

# ------------------------------------------------- funciones de muestreo
leer_mhz() {   # promedio de MHz de las CPUs bajo carga
    local suma=0 n=0 f
    for c in "${CPUARR[@]}"; do
        f=$(cat /sys/devices/system/cpu/cpu$c/cpufreq/scaling_cur_freq 2>/dev/null)
        [ -n "$f" ] && { suma=$((suma + f/1000)); n=$((n+1)); }
    done
    if [ "$n" -gt 0 ]; then echo $((suma/n)); else
        awk '/cpu MHz/{s+=$4;n++} END{if(n)printf "%d",s/n; else print 0}' /proc/cpuinfo
    fi
}
leer_temp() {  # temperatura maxima observada, en C
    local max=0 t
    for f in /sys/class/thermal/thermal_zone*/temp /sys/class/hwmon/hwmon*/temp*_input; do
        [ -r "$f" ] || continue
        t=$(cat "$f" 2>/dev/null)
        case "$t" in ''|*[!0-9]*) continue;; esac
        [ "$t" -gt 200000 ] && continue
        [ "$t" -gt "$max" ] && max=$t
    done
    awk -v v="$max" 'BEGIN{printf "%.1f", v/1000}'
}
ENERGY_FILE="$RAPL/energy_uj"
leer_energia() { cat "$ENERGY_FILE" 2>/dev/null || echo "n/d"; }

muestrear() {  # $1=etiqueta  $2=duracion
    local etiqueta="$1" dur="$2" i e0 e1 pw
    for ((i=1;i<=dur;i++)); do
        e0=$(leer_energia); sleep 1; e1=$(leer_energia)
        if [ "$e1" -ge "$e0" ] 2>/dev/null; then
            pw=$(awk -v a="$e0" -v b="$e1" 'BEGIN{printf "%.1f",(b-a)/1e6}')
        else pw="n/d"; fi
        printf "%-8s t=%3ds  MHz=%-6s  Temp=%-6s C  Potencia=%-6s W\n" \
               "$etiqueta" "$i" "$(leer_mhz)" "$(leer_temp)" "$pw"
    done
}

# --------------------------------------------------------- 7. LINEA BASE
titulo "7. LINEA BASE EN REPOSO (${DUR_REPOSO}s) - no toques el equipo"
muestrear "REPOSO" "$DUR_REPOSO" | tee "$TMP/reposo.log"

# ------------------------------------------------------ 8. CARGA SOSTENIDA
titulo "8. CARGA SOSTENIDA (${DUR_CARGA}s, $NHILOS hilos en CPUs $CPULIST)"
echo "Esta es la parte importante. Observa si la columna MHz cae con el tiempo."
echo
for c in "${CPUARR[@]}"; do
    taskset -c "$c" "$TMP/carga" "$DUR_CARGA" >/dev/null 2>>"$TMP/carga.err" &
done
sleep 2
muestrear "CARGA" "$((DUR_CARGA-25))" | tee "$TMP/carga.log"
wait 2>/dev/null

# ------------------------------------------------------- 9. ENFRIAMIENTO
titulo "9. ENFRIAMIENTO (${DUR_ENFRIA}s) - cuanto tarda en volver a reposo"
muestrear "ENFRIA" "$DUR_ENFRIA" | tee "$TMP/enfria.log"

# ---------------------------------------------------------- 10. VEREDICTO
titulo "10. VEREDICTO AUTOMATICO"
awk '
  /^CARGA/ {
    for(i=1;i<=NF;i++){
      if($i ~ /^MHz=/)      {split($i,a,"="); mhz[++n]=a[2]}
      if($i ~ /^Temp=/)     {split($i,b,"="); tmp[n]=b[2]}
      if($i ~ /^Potencia=/) {split($i,c,"="); if(c[2]!="n/d") pw[n]=c[2]}
    }
  }
  END{
    if(n<20){print "Muestras insuficientes."; exit}
    ini=0; for(i=1;i<=10;i++) ini+=mhz[i]; ini/=10
    fin=0; for(i=n-9;i<=n;i++) fin+=mhz[i]; fin/=10
    tini=0; for(i=1;i<=10;i++) tini+=tmp[i]; tini/=10
    tfin=0; for(i=n-9;i<=n;i++) tfin+=tmp[i]; tfin/=10
    pini=0; k=0; for(i=1;i<=10;i++) if(pw[i]!=""){pini+=pw[i];k++}; if(k)pini/=k
    pfin=0; k=0; for(i=n-9;i<=n;i++) if(pw[i]!=""){pfin+=pw[i];k++}; if(k)pfin/=k
    caida = (ini>0)? 100*(ini-fin)/ini : 0

    printf "  Frecuencia  primeros 10 s : %8.0f MHz\n", ini
    printf "  Frecuencia  ultimos  10 s : %8.0f MHz\n", fin
    printf "  CAIDA DE FRECUENCIA       : %8.1f %%\n\n", caida
    printf "  Temperatura primeros 10 s : %8.1f C\n", tini
    printf "  Temperatura ultimos  10 s : %8.1f C\n\n", tfin
    printf "  Potencia    primeros 10 s : %8.1f W\n", pini
    printf "  Potencia    ultimos  10 s : %8.1f W\n\n", pfin

    print  "  ------------------------------------------------------------------"
    if (caida < 3) {
      print "  >>> SIN THROTTLING SIGNIFICATIVO (caida < 3%)"
      print "      No hace falta apagar el turbo ni forzar el ventilador."
    } else {
      printf "  >>> HAY THROTTLING (caida del %.1f%%)\n", caida
      if (tfin >= 90) {
        print "      CAUSA PROBABLE: TEMPERATURA (>= 90 C)."
        print "      -> Forzar el ventilador al maximo SI deberia ayudar."
        print "      -> Apagar el turbo tambien lo elimina."
      } else if (pfin>0 && pini>0 && pfin < pini*0.85) {
        print "      CAUSA PROBABLE: LIMITE DE POTENCIA PL1/PL2 (la potencia cayo"
        printf "      de %.0f W a %.0f W con la CPU a solo %.0f C).\n", pini, pfin, tfin
        print "      -> El ventilador NO ayuda: es un presupuesto de vatios."
        print "      -> La solucion es APAGAR EL TURBO."
      } else {
        print "      CAUSA NO CONCLUYENTE. Revisa las columnas a mano."
      }
    }
    print  "  ------------------------------------------------------------------"
  }
' "$TMP/carga.log"

# ------------------------------------------------------------- 11. VMs
titulo "11. ESTADO DE LAS MAQUINAS VIRTUALES"
if command -v virsh >/dev/null 2>&1; then
    virsh -c qemu:///system list --all 2>/dev/null || echo "(virsh sin permisos; prueba con sudo)"
    echo
    for vm in $(virsh -c qemu:///system list --name 2>/dev/null); do
        echo "--- $vm ---"
        virsh -c qemu:///system vcpuinfo "$vm" 2>/dev/null | grep -E 'VCPU|CPU:|CPU Affinity' || true
    done
else
    echo "virsh no disponible en el PATH."
fi

titulo "FIN"
echo "Resultados guardados en: $(pwd)/$OUT"
echo "Envia ese archivo completo."
