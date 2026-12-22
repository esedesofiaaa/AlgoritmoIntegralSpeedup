#!/usr/bin/env bash
# =============================================================================
#  00b_linea_base.sh   ***  CORRE EN EL NODO MAESTRO DE PelicanHPC  ***
#
#  PASO NUEVO, no existia en el montaje con VMs.
#
#  Mide cada maquina POR SEPARADO con -np 1, para responder tres preguntas:
#
#   1. ¿Son realmente equivalentes? Dos equipos del mismo modelo NO rinden
#      igual si uno tiene el disipador con polvo, la pasta termica seca, la
#      RAM en un solo canal o un ajuste distinto de BIOS. Una maquina 15%
#      mas lenta contamina TODAS las mediciones y no se ve en el CSV final.
#
#   2. ¿Cual debe ser el maestro? Con reparto estatico, el tiempo total lo
#      marca el nodo MAS LENTO. Si el maestro es el mas lento, el es siempre
#      el cuello de botella y el speedup mide la paralelizacion limpiamente;
#      si el maestro es el mas rapido, el cuello de botella cambia cada vez
#      que se anade una maquina y la curva se deforma.
#
#   3. ¿Es correcto el n? Debe dar 20-60 s en la maquina MAS LENTA.
#
#  Uso:  bash scripts/00b_linea_base.sh [n] [repeticiones]
#        n por defecto 2100000000, repeticiones por defecto 3
# =============================================================================
set -u
cd "$(dirname "$0")/.."
RAIZ=$(pwd)
N=${1:-2100000000}
REPS=${2:-3}
HOSTFILE="$RAIZ/scripts/hosts5.txt"
SAL="$RAIZ/resultados/linea_base_$(date +%Y%m%d_%H%M%S).txt"
mkdir -p "$RAIZ/resultados"

[ -r "$HOSTFILE" ] || { echo "ERROR: falta $HOSTFILE. Corre 00_preparar_nodos.sh"; exit 1; }
[ -x "$RAIZ/bin/trap_pacheco" ] || { echo "ERROR: falta bin/trap_pacheco. Corre 01a."; exit 1; }

NODOS=$(grep -vE '^[[:space:]]*(#|$)' "$HOSTFILE" | awk '{print $1}')
MAESTRO=$(echo $NODOS | awk '{print $1}')

exec > >(tee "$SAL") 2>&1

echo "======================================================================"
echo "  LINEA BASE POR MAQUINA  -  $(date -Iseconds)"
echo "  n = $N    repeticiones = $REPS    (mas 1 de calentamiento, descartada)"
echo "  Se usa trap_pacheco con -np 1 forzado a cada maquina."
echo "======================================================================"
echo

RES=""
for h in $NODOS; do
    printf "  %-15s " "$h"
    TS=""
    # Hostfile de UNA linea por maquina: con Open MPI 5, '-host <IP del maestro>'
    # no reconoce al maestro como nodo local y falla con "not enough slots".
    H1=$(mktemp)
    echo "$h slots=1" > "$H1"
    for r in $(seq 0 "$REPS"); do
        LINEA=$(mpirun -np 1 -hostfile "$H1" --bind-to core "$RAIZ/bin/trap_pacheco" "$N" 2>/dev/null)
        if [ -z "$LINEA" ]; then printf " FALLO"; continue; fi
        T=$(echo "$LINEA" | cut -d, -f6)
        E=$(echo "$LINEA" | cut -d, -f9)
        if [ "$r" -eq 0 ]; then printf " [cal:%ss]" "$T"
        else printf " %ss" "$T"; TS="$TS $T"; fi
    done
    rm -f "$H1"
    if [ -z "$TS" ]; then echo "   <-- SIN DATOS"; continue; fi
    MED=$(echo "$TS" | awk '{s=0;for(i=1;i<=NF;i++)s+=$i; printf "%.3f", s/NF}')
    CV=$(echo "$TS" | awk '{s=0;ss=0;for(i=1;i<=NF;i++){s+=$i;ss+=$i*$i}
         m=s/NF; v=ss/NF-m*m; if(v<0)v=0; printf "%.2f", 100*sqrt(v)/m}')
    printf "   media=%ss  CV=%s%%  err=%s\n" "$MED" "$CV" "$E"
    RES="$RES $h:$MED"
done

echo
echo "======================================================================"
echo "  ANALISIS"
echo "======================================================================"
echo "$RES" | tr ' ' '\n' | grep ':' | awk -F: -v maestro="$MAESTRO" '
{ h[NR]=$1; t[NR]=$2+0; n=NR }
END{
  if(n<2){print "  Datos insuficientes."; exit}
  mn=t[1]; mx=t[1]; imn=1; imx=1
  for(i=1;i<=n;i++){ if(t[i]<mn){mn=t[i];imn=i}; if(t[i]>mx){mx=t[i];imx=i} }
  s=0; for(i=1;i<=n;i++) s+=t[i]; media=s/n

  printf "  maquinas medidas      : %d\n", n
  printf "  mas rapida            : %-15s %7.3f s\n", h[imn], mn
  printf "  mas lenta             : %-15s %7.3f s\n", h[imx], mx
  printf "  media                 : %7.3f s\n", media
  printf "  FACTOR DE HETEROGENEIDAD (lenta/rapida) = %.3f\n\n", mx/mn

  print "  Desviacion de cada maquina respecto de la media:"
  for(i=1;i<=n;i++)
    printf "    %-15s %7.3f s   %+6.1f %%%s\n", h[i], t[i], 100*(t[i]-media)/media,
           (h[i]==maestro ? "   <- MAESTRO ACTUAL" : "")
  print ""
  print "  ------------------------------------------------------------------"

  # 1) equivalencia
  het = mx/mn
  if (het <= 1.05) {
      print "  [1] EQUIVALENCIA: maquinas equivalentes (< 5% de diferencia)."
      print "      Es lo esperado en una sala de computo. Sin problema."
  } else if (het <= 1.15) {
      printf "  [1] EQUIVALENCIA: diferencia del %.1f%%. Aceptable pero conviene\n", 100*(het-1)
      printf "      declararla. Revisa si %s tiene el disipador sucio o un\n", h[imx]
      print  "      ajuste distinto de BIOS."
  } else {
      printf "  [1] EQUIVALENCIA: ATENCION, diferencia del %.1f%%.\n", 100*(het-1)
      printf "      %s es notablemente mas lenta. NO es normal entre maquinas\n", h[imx]
      print  "      del mismo modelo. Causas tipicas: polvo en el disipador, pasta"
      print  "      termica seca, RAM en un solo canal, turbo apagado solo en esa,"
      print  "      o perfil de energia distinto en la BIOS."
      print  "      Revisala antes de medir, o aceptala como maestro (ver [2])."
  }
  print ""

  # 2) eleccion de maestro
  if (h[imx]==maestro) {
      print "  [2] MAESTRO: correcto. El maestro es la maquina mas lenta, asi que"
      print "      es siempre el cuello de botella del reparto estatico y el"
      print "      speedup medido aisla la eficiencia de la paralelizacion."
  } else if (het <= 1.05) {
      print "  [2] MAESTRO: da igual cual sea, las maquinas son equivalentes."
  } else {
      printf "  [2] MAESTRO: conviene cambiarlo a %s (la mas lenta).\n", h[imx]
      print  "      Con el maestro rapido, el cuello de botella cambia cada vez que"
      print  "      se anade una maquina y el speedup puede incluso BAJAR al pasar"
      print  "      de 4 a 5 nodos, sin que sea culpa del algoritmo."
      printf "      Edita scripts/hosts5.txt y pon %s en la PRIMERA linea.\n", h[imx]
      print  "      (El benchmark debe ejecutarse desde esa maquina.)"
  }
  print ""

  # 3) n
  printf "  [3] VALOR DE n: la maquina mas lenta tarda %.1f s con pacheco.\n", mx
  print  "      La propuesta ciclica tardara aproximadamente el doble:"
  printf "      ~%.1f s. La ventana objetivo es 20-60 s para ambas.\n", 2*mx
  if (mx >= 20 && 2*mx <= 60) {
      print "      -> n ES ADECUADO."
  } else {
      ns_alto = 48.0/(2*mx)
      print  "      -> n NECESITA AJUSTE. Ejecuta 03_calibrar.sh, que calcula"
      print  "         el valor exacto y lo redondea a multiplo de 60."
  }
  print "  ------------------------------------------------------------------"
}'

echo
echo "  Guardado en: $SAL"
echo "  Siguiente:   bash scripts/02_verificar.sh $N"
