#!/usr/bin/env bash
# =============================================================================
#  prueba_previa.sh   ***  CORRE DENTRO DE PelicanHPC, EN UNA SOLA MAQUINA ***
#
#  Recoge todo lo que hace falta saber ANTES de montar el cluster completo.
#  Tarda 30 segundos y deja un .txt que hay que enviar.
#
#  Uso:   bash prueba_previa.sh
#         (luego copiar el .txt generado a la USB)
# =============================================================================
set -u
OUT="prueba_previa_$(hostname)_$(date +%Y%m%d_%H%M%S).txt"
exec > >(tee "$OUT") 2>&1
t() { printf '\n========================================\n %s\n========================================\n' "$1"; }

echo "PRUEBA PREVIA - $(date -Iseconds)"

t "1. SISTEMA (¿que version de PelicanHPC es?)"
uname -a
[ -r /etc/os-release ] && (. /etc/os-release; echo "Distro: $PRETTY_NAME")
for f in /etc/pelican* /etc/*release; do [ -r "$f" ] && { echo "--- $f"; head -3 "$f"; }; done 2>/dev/null

t "2. MODO DE ARRANQUE"
if [ -d /sys/firmware/efi ]; then
    echo "UEFI  <-- si PelicanHPC v4.1 no arranca, habilita CSM/Legacy en la BIOS"
else
    echo "Legacy/BIOS (CSM)  <-- es lo que v4.1 prefiere"
fi

t "3. *** RED: ESTE ES EL CHEQUEO CRITICO ***"
echo "--- Interfaces detectadas ---"
ip -br link 2>/dev/null || ifconfig -a 2>/dev/null | grep -E '^[a-z]'
echo
echo "--- Direcciones ---"
ip -br addr 2>/dev/null || ifconfig 2>/dev/null | grep -E 'inet |^[a-z]'
echo
echo "--- Hardware Ethernet y driver ---"
lspci -k 2>/dev/null | grep -iA3 'ethernet' || lspci 2>/dev/null | grep -i ethernet
echo
echo "--- Modulos de red cargados ---"
lsmod 2>/dev/null | grep -iE 'e1000|r8169|igb|igc|tg3|atl1|alx|r8168|e100' || echo "(ninguno de los habituales)"
echo
ETH=$(ip -br link 2>/dev/null | awk '$1!="lo"{print $1; exit}')
if [ -n "${ETH:-}" ]; then
    echo ">>> VEREDICTO: interfaz '$ETH' DETECTADA. PelicanHPC v4.1 SIRVE."
    echo "    Estado del enlace: $(cat /sys/class/net/$ETH/operstate 2>/dev/null)"
    echo "    (si dice 'down', conecta el cable y repite)"
else
    echo ">>> VEREDICTO: NO SE DETECTO NINGUNA INTERFAZ ETHERNET."
    echo "    v4.1 NO SIRVE con estas maquinas. Hay que usar v6.1 y cambiar"
    echo "    '-bynode' por '--map-by node' en los scripts 02, 03 y 04."
fi

t "4. CPU (para el inventario y para elegir n)"
grep -m1 'model name' /proc/cpuinfo
echo "nucleos logicos : $(nproc 2>/dev/null || grep -c processor /proc/cpuinfo)"
lscpu 2>/dev/null | grep -E 'Core|Thread|Socket|CPU max|CPU min|Model name' || true
echo "RAM             : $(free -h 2>/dev/null | awk '/Mem/{print $2}')"

t "5. CONTROL DEL TURBO"
if [ -r /sys/devices/system/cpu/intel_pstate/no_turbo ]; then
    echo "intel_pstate/no_turbo = $(cat /sys/devices/system/cpu/intel_pstate/no_turbo)"
    echo "Probando a desactivarlo..."
    echo 1 | sudo tee /sys/devices/system/cpu/intel_pstate/no_turbo >/dev/null 2>&1
    echo "resultado = $(cat /sys/devices/system/cpu/intel_pstate/no_turbo)  (1 = desactivado)"
    echo 0 | sudo tee /sys/devices/system/cpu/intel_pstate/no_turbo >/dev/null 2>&1
elif [ -r /sys/devices/system/cpu/cpufreq/boost ]; then
    echo "cpufreq/boost = $(cat /sys/devices/system/cpu/cpufreq/boost)  (AMD u otro driver)"
else
    echo "NO se puede controlar el turbo desde el sistema."
    echo "-> Hay que desactivarlo en la BIOS de cada maquina, o declararlo como limitacion."
fi
echo "driver de frecuencia: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null || echo 'no disponible')"

t "6. ENTORNO MPI Y COMPILADOR"
for c in mpic++ mpicxx mpiCC mpicc; do
    command -v $c >/dev/null && echo "$c -> $($c --version 2>&1 | head -1)"
done
command -v mpirun >/dev/null && echo "mpirun -> $(mpirun --version 2>&1 | head -1)" || echo "mpirun NO encontrado"
echo "g++ -> $(g++ --version 2>&1 | head -1)"
echo
echo "--- ¿que flag de reparto acepta este mpirun? ---"
if mpirun --version 2>&1 | head -1 | grep -qE ' 1\.[0-6]\.'; then
    echo ">>> Open MPI antiguo: usar '-bynode'  (los scripts ya lo usan)"
else
    echo ">>> Open MPI reciente: probablemente '--map-by node'"
    echo "    Hay que cambiarlo en scripts/02, 03 y 04."
fi

t "7. PRUEBA DE COMPILACION Y EJECUCION"
cat > /tmp/p.cpp <<'EOF'
#include <cstdio>
#include <cmath>
#include <mpi.h>
int main(int c,char**v){int r,p;MPI_Init(&c,&v);
MPI_Comm_rank(MPI_COMM_WORLD,&r);MPI_Comm_size(MPI_COMM_WORLD,&p);
double s=0;for(long long i=0;i<3000000LL;i++){double x=i*1e-6,q=sin(x);s+=x*q*q;}
double t=0;MPI_Reduce(&s,&t,1,MPI_DOUBLE,MPI_SUM,0,MPI_COMM_WORLD);
if(r==0)printf("OK: %d proceso(s), suma=%.6f\n",p,t);MPI_Finalize();return 0;}
EOF
CXX=$(command -v mpic++ || command -v mpicxx || command -v mpiCC)
if [ -n "${CXX:-}" ] && $CXX -O2 -std=c++11 -o /tmp/p /tmp/p.cpp -lm 2>/tmp/e.log; then
    echo "compilacion con -std=c++11: OK"
    mpirun -np 1 /tmp/p 2>/dev/null && echo ">>> MPI FUNCIONA" || echo ">>> mpirun fallo"
else
    echo "FALLO LA COMPILACION:"; cat /tmp/e.log 2>/dev/null
fi

t "8. VELOCIDAD DE ESTA MAQUINA (para fijar n)"
cat > /tmp/mb.c <<'EOF'
#include <stdio.h>
#include <math.h>
#include <time.h>
static double a(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);
return t.tv_sec+t.tv_nsec/1e9;}
int main(void){double t0=a(),s=0;long long i;
for(i=0;i<100000000LL;i++){double x=i*1e-6,q=sin(x);s+=x*q*q;}
double d=a()-t0;printf("100M evaluaciones en %.3f s  =  %.2f ns por evaluacion\n",d,d*10.0);
printf("=> con n=2.1e9:  pacheco ~%.0f s   ciclica ~%.0f s\n",d*21,d*42);
return s>1e99;}
EOF
gcc -O2 -o /tmp/mb /tmp/mb.c -lm 2>/dev/null && /tmp/mb || echo "(no se pudo compilar el micro-benchmark)"
echo
echo "Objetivo: ambas entre 20 y 60 s. Si se salen, 03_calibrar.sh dara el n correcto."

t "FIN"
echo "Archivo generado: $(pwd)/$OUT"
echo "Copialo a la USB y enrutalo:  cp $OUT /media/<tu-usb>/"
