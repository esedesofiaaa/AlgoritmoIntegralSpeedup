# RUNBOOK EJECUTABLE — Fase 2: toma de mediciones MPI

**Destinatario:** agente que opera el host Fedora.
**Formato:** procedimiento determinista. Cada paso tiene comando, criterio de éxito y acción ante fallo.
**Tiempo total estimado:** 60–75 min (≈45 min desatendidos).

---

## 0. ROL Y LÍMITES

Vas a ejecutar un experimento de medición de *speedup* ya diseñado y verificado. **Tu tarea
es ejecutarlo fielmente y reportar, no rediseñarlo.**

### PROHIBIDO (invalida el experimento)

| No hagas | Por qué |
|---|---|
| Modificar `src/*.cpp` | Los algoritmos están verificados contra la literatura y contra la primitiva exacta. Cualquier cambio invalida la comparación |
| Modificar `scripts/flags.sh` ni añadir banderas al compilador | Las dos propuestas DEBEN compilarse idénticas (`-O2 -std=c++11`). Con `-O3` una se vectoriza y la otra no, y mediríamos el compilador en vez del algoritmo |
| Cambiar `-bynode` por `--map-by node` | Open MPI 1.6.5 no acepta la sintaxis nueva |
| Reordenar los bucles de `04_benchmark.sh` | El orden intercalado por rondas es lo que cancela la deriva térmica. Agrupar por propuesta o por P introduce un sesgo indetectable |
| Borrar filas del CSV | Las de calentamiento se **marcan** (`es_calentamiento=1`), se filtran en el análisis. Nunca se borran |
| "Arreglar" que `P=5` dé un área distinta de `P=1` | Es correcto y esperado: menos acumulación de redondeo. Difieren en el dígito 12 |
| Reactivar el turbo a mitad del benchmark | Sesga el resultado un 11 % |

### Si algo no está previsto en este documento

**Detente y reporta.** No improvises un arreglo. Un experimento que corre con un parche no
documentado produce datos que nadie puede defender.

---

## 1. CONTEXTO MÍNIMO

Se integra `f(x) = x·sin²(x)` sobre `[0, 10000]` por la regla del trapecio, con MPI, sobre
5 nodos, para medir cómo escala el tiempo con el número de procesos.

Dos implementaciones **independientes** que se comparan entre sí:

- `trap_pacheco` — descomposición por **bloques contiguos**. `n + P` evaluaciones de `f`.
- `trap_ciclica` — descomposición **cíclica** de trapecios completos. `2n` evaluaciones.

Que la cíclica haga el doble de trabajo es **esperado y es uno de los resultados buscados**,
no un bug.

### Topología

```
HOST FEDORA (donde estás)                 PelicanHPC (VMs KVM)
  i7-12650H, 6 P-cores + 4 E-cores  ───►  PelicanMaster  → P-core 0  → 10.11.12.1
  scripts/host/00_preparar_host.sh        PelicanNode1   → P-core 2  → 10.11.12.2
                                          PelicanNode2   → P-core 4  → 10.11.12.3
                                          PelicanNode3   → P-core 6  → 10.11.12.4
                                          PelicanNode4   → P-core 8  → 10.11.12.5
```

Los pasos 3 a 7 se ejecutan **dentro de PelicanMaster**, por SSH.

### Constantes de referencia

```
n (trapecios)            = 2100000000     (múltiplo de 60 → divisible entre P=1..5)
Valor exacto de la integral = 24998545.0614450537
Error relativo esperado  ≈ 1e-12          (tolerancia del chequeo: 1e-10)
Tiempo esperado P=1      : pacheco ~24 s  |  ciclica ~49 s
Frecuencia esperada sin turbo = ~2299 MHz
```

---

## 2. PASO 1 — Recibir y verificar los archivos

Coloca el proyecto en el host. Estructura obligatoria:

```
<PROYECTO>/
  src/trap_pacheco.cpp
  src/trap_ciclica.cpp
  scripts/flags.sh
  scripts/hosts5.txt
  scripts/01a_compilar_pacheco.sh
  scripts/01b_compilar_ciclica.sh
  scripts/02_verificar.sh
  scripts/03_calibrar.sh
  scripts/04_benchmark.sh
  scripts/host/00_preparar_host.sh
```

**Verifica la integridad** (evita depurar un archivo corrupto durante 40 minutos):

```bash
cd <PROYECTO>
cat > /tmp/manifest.md5 <<'EOF'
fbbb0fbff52da0a92032256494791828  src/trap_pacheco.cpp
b96a8eead6a1c22362296d4526f0eff6  src/trap_ciclica.cpp
ffee4981200085e838b126ca141bffa7  scripts/flags.sh
1eff897ffdd872ffb3e96c51d683cbf7  scripts/hosts5.txt
e24ccb43ba0878919739464b787249a0  scripts/01a_compilar_pacheco.sh
286bd86563c63ee11172a39632de2d03  scripts/01b_compilar_ciclica.sh
19cd12607bf26abee11d7a3814993164  scripts/02_verificar.sh
340631b05d1c8894496ef59b08ab2d0e  scripts/03_calibrar.sh
159a95ff9346300431350b7a64a7ae3e  scripts/04_benchmark.sh
2fb1e554f56307c7fa23472b6a02bd38  scripts/host/00_preparar_host.sh
EOF
md5sum -c /tmp/manifest.md5
```

- **ÉXITO:** las 10 líneas dicen `OK` → paso 2.
- **FALLO:** alguna dice `FAILED` → **DETENTE.** Reporta cuáles y pide reenvío. No edites el archivo.

> `hosts5.txt` tiene IPs de ejemplo (`10.11.12.1`–`.5`). Si las reales difieren, **este es el
> único archivo que puedes editar**, y solo las IPs. Verifícalas con
> `virsh -c qemu:///system domifaddr PelicanMaster`. El maestro debe ir **primero** y todas
> las líneas deben conservar `slots=1`.

---

## 3. PASO 2 — Preparar el host

```bash
bash scripts/host/00_preparar_host.sh
```

Desactiva el turbo, fija el perfil `performance`, pausa `intel_lpmd`, arranca las 5 VMs y
ancla cada vCPU a un P-core.

**Criterio de éxito** (en el bloque "5. Verificacion final"):

```
no_turbo          = 1          ← DEBE ser 1
platform_profile  = performance
frecuencia actual ≈ 2300 MHz   ← si ronda 3500-4000, el turbo NO se apagó
Anclado: cinco máscaras con UN SOLO bit (y---..., --y--..., etc.)
```

Luego **cierra las aplicaciones pesadas del host**:

**Cierralas a mano, desde su propia ventana**, guardando lo que tengas abierto:
navegador, editor, Claude Desktop, Mission Center.

> No uses `pkill -f code` ni equivalentes: mata el editor sin guardar y sin
> preguntar, y `-f` puede coincidir con procesos que no esperabas. Perder trabajo
> no medido es peor que esperar treinta segundos.

Para comprobar que no queda nada pesado:

```bash
ps -eo pcpu,comm --sort=-pcpu | head -8
```

Ningun proceso ajeno a `qemu-system-x86` deberia pasar del 2 % de CPU.

(En el diagnóstico del 19-sep consumían más CPU que las propias VMs.)

### Ante fallos

| Síntoma | Acción |
|---|---|
| `no_turbo` sigue en `0` | **DETENTE.** Sin esto hay un sesgo del 11 % y los datos no sirven. Verifica `cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver` — debe decir `intel_pstate`. Reporta |
| `pkexec` pide contraseña y no hay interacción | **DETENTE** y reporta: necesitas que un humano ejecute este paso |
| Alguna VM no arranca | Reintenta `virsh -c qemu:///system start <VM>` una vez. Si vuelve a fallar, **DETENTE** y reporta cuál |
| El anclado muestra máscara con varios bits | Reintenta el script. Si persiste, verifica que `intel_lpmd` esté parado: `systemctl is-active intel_lpmd` |

---

## 4. PASO 3 — Entrar al maestro y copiar el proyecto

```bash
ssh user@10.11.12.1 'echo CONECTADO; hostname; mpic++ --version | head -1; df -h /home | tail -1'
```

**Criterio de éxito:** imprime `CONECTADO`, el hostname del maestro y una versión de `mpic++`.

Copia el proyecto **bajo `/home/user/`** (obligatorio: es el directorio compartido por NFS;
fuera de ahí los esclavos no verán los binarios):

```bash
rsync -a --delete <PROYECTO>/ user@10.11.12.1:/home/user/integral-mpi/
ssh user@10.11.12.1 'ls -R /home/user/integral-mpi | head -30'
```

Verifica que el home es realmente compartido:

```bash
ssh user@10.11.12.1 'touch /home/user/.nfs_test && for h in 10.11.12.2 10.11.12.3 10.11.12.4 10.11.12.5; do echo -n "$h: "; ssh -o StrictHostKeyChecking=no $h "ls /home/user/.nfs_test 2>/dev/null && echo VE || echo NO_VE"; done; rm -f /home/user/.nfs_test'
```

- **ÉXITO:** los 4 esclavos dicen `VE`.
- **FALLO:** alguno dice `NO_VE` o no responde → **DETENTE.** El NFS o el SSH sin contraseña no están operativos; sin eso nada funciona.

**A partir de aquí todos los comandos van dentro del maestro.** Abre una sesión:

```bash
ssh user@10.11.12.1
cd /home/user/integral-mpi
```

---

## 5. PASO 4 — Compilar

```bash
bash scripts/01a_compilar_pacheco.sh
bash scripts/01b_compilar_ciclica.sh
```

**Criterio de éxito:** ambos imprimen las banderas `-O2 -std=c++11 -Wall -Wextra` y generan
4 binarios, **sin advertencias**:

```bash
ls -1 bin/
# trap_ciclica
# trap_ciclica_debug
# trap_pacheco
# trap_pacheco_debug
```

| Síntoma | Acción |
|---|---|
| `mpic++: command not found` | Prueba `mpiCC` o `mpicxx`; si existe, edita `CXX` en `scripts/flags.sh` **solo el nombre del compilador**, nunca las banderas. Reporta el cambio |
| Error `strtoll was not declared` | Falta `-std=c++11`. No lo añadas a mano: verifica que `flags.sh` no fue alterado (md5 del paso 1) |
| Aparecen advertencias | Regístralas y repórtalas, pero continúa: en la verificación local no salía ninguna |

---

## 6. PASO 5 — Verificar (≈4 min). **BLOQUEANTE**

```bash
bash scripts/02_verificar.sh 2100000000
echo "CODIGO DE SALIDA: $?"
```

Cuatro chequeos:

1. Cobertura del reparto con `n=12, P=3` (debe decir `COMPLETA` en ambas propuestas)
2. Área correcta en las 10 configuraciones (error relativo `< 1e-10`)
3. Los 5 nodos con carga durante una corrida con `-np 5`
4. `gettimeofday` y `MPI_Wtime` concuerdan

**Criterio de éxito: código de salida `0` y "TODOS LOS CHEQUEOS PASARON".**

> ⚠️ **Si el código de salida no es `0`, NO ejecutes el paso 7.** Medirías el tiempo de un
> programa que calcula mal o que no se está repartiendo. Son 45 minutos tirados.

| Chequeo que falla | Diagnóstico y acción |
|---|---|
| 0 — "el proyecto NO esta bajo /home" | Muévelo a `/home/user/`. Es requisito del NFS |
| 1 — `ROTA faltan=…` | Los binarios no corresponden a los fuentes verificados. Recompila; si persiste, **DETENTE** y reporta la salida completa |
| 2 — error fuera de tolerancia | Compara el área contra `24998545.0614450537`. Si difiere en más del dígito 10, **DETENTE** y reporta |
| 3 — "N nodo(s) ocioso(s)" | **El más importante.** Verifica que `hosts5.txt` tenga `slots=1` en las 5 líneas y que las IPs sean correctas. No cambies `-bynode`. Si persiste, **DETENTE** |
| 3 — "sin respuesta SSH" | SSH sin contraseña no operativo hacia ese nodo. **DETENTE** y reporta cuál |
| 4 — discrepancia entre relojes | Anómalo. **DETENTE** y reporta la salida completa |

Guarda la salida:

```bash
bash scripts/02_verificar.sh 2100000000 2>&1 | tee resultados/verificacion_$(date +%Y%m%d_%H%M%S).txt
```

---

## 7. PASO 6 — Calibrar (≈4 min)

```bash
bash scripts/03_calibrar.sh 2100000000 2>&1 | tee resultados/calibracion_$(date +%Y%m%d_%H%M%S).txt
```

Confirma que ambas propuestas tardan entre 20 y 60 s con `P=1`.

### Caso A — "n ES ADECUADO"

Continúa al paso 7 con `n = 2100000000`.

### Caso B — "n NECESITA AJUSTE"

El script **imprime el `n` corregido**, ya redondeado a múltiplo de 60. Úsalo y **repite los
pasos 5 y 6** con ese valor:

```bash
N_NUEVO=<el que imprimió el script>
bash scripts/02_verificar.sh $N_NUEVO && bash scripts/03_calibrar.sh $N_NUEVO
```

Si tras el reajuste sigue diciendo "NECESITA AJUSTE", **DETENTE** y reporta ambas salidas:
algo no encaja con el modelo de tiempos.

> **Registra el `n` final.** Es el que usarás en el paso 7 y el que debes reportar.

---

## 8. PASO 7 — Benchmark (≈45 min, desatendido)

Ejecútalo en `screen` o `nohup` para que sobreviva a una caída de la sesión SSH:

```bash
cd /home/user/integral-mpi
nohup bash scripts/04_benchmark.sh --n <N_FINAL> \
      > resultados/benchmark_$(date +%Y%m%d_%H%M%S).log 2>&1 &
echo "PID: $!"
```

Seguimiento:

```bash
tail -f resultados/benchmark_*.log
```

### Qué debe verse

```
    pacheco  P=1  total=  24.9 s  computo=  24.3 s  admin=  0.6 s
    pacheco  P=2  total=  12.8 s  computo=  12.2 s  admin=  0.6 s
    ...
    ciclica  P=5  total=  10.4 s  computo=   9.7 s  admin=  0.7 s
```

- `computo` debe **bajar** al subir `P` (≈ la mitad al duplicar procesos)
- `admin` debe rondar 0,5–2 s y **crecer levemente** con `P`
- Ninguna línea debe llevar `<== ERROR NUMERICO FUERA DE TOLERANCIA`

### Monitoreo opcional del host (desde el Fedora, en paralelo)

```bash
watch -n 30 'cat /sys/devices/system/cpu/intel_pstate/no_turbo; \
  awk "/cpu MHz/{s+=\$4;n++} END{printf \"%.0f MHz\n\", s/n}" /proc/cpuinfo'
```

`no_turbo` debe seguir en `1` y la frecuencia estable en ~2300 MHz durante los 45 minutos.

### Si se interrumpe

Lo medido queda guardado. El script imprime cómo reanudar:

```bash
bash scripts/04_benchmark.sh --n <N_FINAL> --ronda-inicial <K> --ronda-final 10 --sin-calentamiento
```

donde `K` es la primera ronda incompleta. Compruébalo con:

```bash
awk -F, 'NR>1 && $5==0 {print $3}' resultados/mediciones.csv | sort -n | uniq -c
```

Cada ronda completa debe mostrar **10** filas (2 propuestas × 5 valores de P).

> ⚠️ **Si partes el benchmark, pártelo por RONDAS, nunca por propuesta ni por P.** Cada ronda
> contiene las 10 configuraciones una vez y está equilibrada por construcción. Partir por
> propuesta haría que cualquier diferencia entre sesiones se disfrazara de diferencia entre
> algoritmos.

---

> **`/home` de PelicanHPC vive en RAM** (`tmpfs`, 400 MB). Los binarios, los
> fuentes y el CSV desaparecen si las VMs se apagan sin `managedsave`. El
> benchmark deja una copia en `/tmp/mediciones_<sesion>.csv` dentro del maestro,
> pero **eso tambien esta en RAM**. Copia el CSV al host Fedora en cuanto
> termine la tanda:
>
> ```bash
> scp user@192.168.50.114:<PROYECTO>/resultados/mediciones.csv ~/Documents/ClaudeCode/pelican-backup/
> ```

## 9. PASO 8 — Validar el CSV

```bash
CSV=resultados/mediciones.csv

echo "--- filas totales (esperado 111 = 1 encabezado + 10 calentamiento + 100) ---"
wc -l < $CSV

echo "--- filas de medicion por configuracion (esperado 10 en las 10 filas) ---"
awk -F, 'NR>1 && $5==0 {print $1, $2}' $CSV | sort | uniq -c

echo "--- corridas fuera de tolerancia (esperado 0) ---"
awk -F, 'NR>1 && $5==0 && $15+0 >= 1e-10 {print $1,$2,$3,$15}' $CSV | wc -l

echo "--- coherencia t_total = t_computo + t_admin (esperado 0 incoherentes) ---"
awk -F, 'NR>1 {d=$10-($11+$12); if(d<0)d=-d; if(d>1e-6) m++} END{print m+0}' $CSV

echo "--- dispersion de areas (esperado < 1e-10) ---"
awk -F, 'NR>1 {if(mn==""||$14+0<mn){mn=$14+0}; if($14+0>mx){mx=$14+0}} END{printf "%.3e\n",(mx-mn)/mx}' $CSV

echo "--- CV por configuracion: senal de calidad, se quiere < 2% ---"
awk -F, 'NR>1 && $5==0 {s[$1"_"$2]+=$11; ss[$1"_"$2]+=$11*$11; n[$1"_"$2]++}
  END{for(k in n){m=s[k]/n[k]; v=ss[k]/n[k]-m*m; if(v<0)v=0;
  printf "  %-12s media=%8.3f s  sigma=%7.4f  CV=%5.2f%%\n", k, m, sqrt(v), 100*sqrt(v)/m}}' $CSV | sort
```

### Criterios

| Métrica | Esperado | Si falla |
|---|---|---|
| Filas totales | 111 | Faltan corridas: reanuda las rondas incompletas |
| Filas por configuración | 10 en las 10 | Ídem |
| Fuera de tolerancia | 0 | **Reporta cuáles.** No promedies esas corridas |
| Incoherencias `t_total` | 0 | Anómalo. Reporta |
| Dispersión de áreas | `< 1e-10` | Reporta: las configuraciones no calcularon lo mismo |
| CV por configuración | `< 2 %` | Entre 2 % y 5 %: acéptalo y repórtalo. `> 5 %`: algo contaminó la sesión (¿se reactivó el turbo? ¿un proceso de fondo?). Repite esa configuración |

---

## 10. PASO 9 — Restaurar el host

```bash
# de vuelta en el Fedora
bash scripts/host/00_preparar_host.sh --restaurar
cat /sys/devices/system/cpu/intel_pstate/no_turbo   # debe ser 0
systemctl is-active intel_lpmd                       # debe ser active
```

---

## 11. PASO 10 (OPCIONAL, recomendado) — Curva del techo de hardware

10 corridas de ~25 s. Da la línea de referencia honesta de la gráfica de speedup: cuánto
podría escalar este hardware aunque el software fuera perfecto.

**Con el turbo aún apagado**, en el host Fedora:

```bash
cat > /tmp/mb.c <<'EOF'
#include <stdio.h>
#include <math.h>
#include <time.h>
static double ahora(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);
    return t.tv_sec+t.tv_nsec/1e9;}
int main(void){double t0=ahora(),acc=0,h=1e-6;long long i;
for(i=0;i<400000000LL;i++){double x=i*h,s=sin(x);acc+=x*s*s;}
printf("%.3f\n",ahora()-t0);return acc>1e99?1:0;}
EOF
gcc -O2 -o /tmp/mb /tmp/mb.c -lm

for T in 1 2 3 4 5; do
  CPUS=$(echo "0 2 4 6 8" | cut -d' ' -f1-$T | tr ' ' ',')
  echo "=== $T hilo(s) en CPUs $CPUS  (debajo: tiempo de cada hilo) ==="
  for c in $(echo $CPUS | tr ',' ' '); do taskset -c $c /tmp/mb & done
  wait
  sleep 5   # deja enfriar entre tandas
done 2>&1 | tee resultados_techo_hardware.txt
```

El tiempo del **hilo más lento** de cada tanda es el que cuenta. El speedup del hardware con
`T` hilos es `T × t(1 hilo) / t(T hilos)`.

Referencia del 19-sep: con 1 hilo 4,62 s y con 5 hilos 4,66 s → **techo = 4,96** (no 5,00).

---

## 12. QUÉ REPORTAR AL TERMINAR

Devuelve, en este orden:

1. **`resultados/mediciones.csv`** — el entregable principal, completo, sin filtrar
2. **`n` final utilizado** y si hubo que recalibrar
3. **Salida de `02_verificar.sh`** (el .txt guardado)
4. **Salida de `03_calibrar.sh`** (el .txt guardado)
5. **Log del benchmark** (el .log)
6. **Resultado de las validaciones del paso 8**, literal
7. **`resultados_techo_hardware.txt`** si hiciste el paso 10
8. **Incidencias**: cualquier desviación de este runbook, cualquier fallo, cualquier cosa que
   tuviste que decidir. Sé explícito. Un dato con una anomalía documentada sirve; un dato
   limpio en apariencia con una anomalía oculta, no.

### Plantilla de reporte

```
FASE 2 — RESULTADO
n final:                  ______        ¿recalibrado?: SI / NO
Verificación (02):        PASO / FALLO  (chequeos fallidos: ____)
Calibración (03):         pacheco P=1 = ____ s   ciclica P=1 = ____ s
Benchmark:                ____ corridas válidas, ____ fallidas, ____ fuera de tolerancia
Filas en el CSV:          ____ (esperado 111)
CV máximo observado:      ____ %
Dispersión de áreas:      ____
Turbo durante la medición: no_turbo = ____ al inicio y al final
Techo de hardware (paso 10): ____ (o "no ejecutado")
Incidencias:              ____________________________________
```

---

## 13. TABLA DE DECISIÓN RÁPIDA

| Situación | Acción |
|---|---|
| `md5sum -c` falla | DETENTE. Pide reenvío |
| `no_turbo` no queda en 1 | DETENTE. Sin esto los datos no sirven |
| Un esclavo no ve `/home` por NFS | DETENTE |
| `02_verificar.sh` sale con código ≠ 0 | DETENTE. No midas |
| Calibración pide otro `n` | Usa el que imprimió y repite pasos 5 y 6 |
| Una corrida falla durante el benchmark | El script la marca y sigue. Repórtala; repite esa configuración si fueron varias |
| CV > 5 % en alguna configuración | Repite esa configuración. Verifica que el turbo siga apagado |
| El benchmark se interrumpe | Reanuda por rondas con `--sin-calentamiento` |
| Algo no previsto aquí | DETENTE y reporta. **No improvises** |

---

## 14. DESPUÉS DE ESTO

Con el CSV se hará la Fase 3: medias, medianas y desviaciones por configuración; speedup
`S(P) = T(1)/T(P)`; eficiencia `E(P) = S(P)/P`; ajuste por mínimos cuadrados al modelo no
lineal de Amdahl `T(P) = a + b/P`; y las gráficas.

**No hagas tú el análisis.** Entrega los datos crudos.
