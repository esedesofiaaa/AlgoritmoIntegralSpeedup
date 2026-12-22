# Diagnóstico del host — Laboratorio MPI sobre PelicanHPC

Paquete de evidencia: metodología, scripts, logs crudos y análisis.
Fecha de las pruebas: **19 de septiembre de 2026**.

---

## 1. Objetivo

Determinar si el host reduce su frecuencia bajo carga sostenida (*throttling*) y, en tal
caso, si el limitante es la **temperatura** o el **presupuesto de potencia PL1/PL2**. El
propósito final es garantizar que las mediciones de *speedup* del laboratorio MPI reflejen
el algoritmo y no el comportamiento del hardware.

## 2. Entorno

- **Host**: Fedora 44, kernel 6.x, Intel Core i7-12650H.
  - 10 núcleos físicos: 6 P (CPUs lógicas 0-11, 2 hilos cada uno) + 4 E (CPUs 12-15).
  - 16 GiB de RAM. Perfil de plataforma: `performance`. Equipo enchufado a la red.
- **Clúster**: 5 VMs KVM/QEMU con PelicanHPC v4.1 — 1 PelicanMaster + 4 PelicanNode, con
  1 GiB de RAM y 1 vCPU cada una.
- **Anclado de vCPU**: cada VM fijada a un núcleo P distinto (CPUs 0, 2, 4, 6, 8); los hilos
  de emulación de QEMU a los núcleos E (12-15).

## 3. Metodología

Cada ejecución de `00_diagnostico_host_corregido.sh` consta de:

1. Inventario del sistema: topología, gobernador, estado del turbo, límites RAPL y sensores.
2. Selección automática de 5 CPUs lógicas, una por núcleo físico, priorizando los P-cores.
   En las cuatro corridas eligió `4,6,0,2,8`, coincidiendo con el anclado de las VMs.
3. **Línea base en reposo**: 15 s.
4. **Carga sostenida**: 150 s con 5 hilos (uno por CPU elegida, vía `taskset`), ejecutando
   `f(x) = x·sin²(x)` — la misma carga del laboratorio. Muestreo de 125 s.
5. **Enfriamiento**: 30 s.
6. Veredicto automático comparando los primeros y los últimos 10 s de carga.

El orquestador `run_diagnostico.sh` ejecuta dos escenarios seguidos y controla las variables
de entorno:

- **Escenario A** — VMs apagadas con `managedsave`: línea base limpia del host.
- **Escenario B** — VMs restauradas, ancladas y en reposo: escenario real del laboratorio.

Además pausa 16 servicios prescindibles durante la medición y los restaura al terminar
(mediante `trap EXIT`, así que se restauran incluso si se interrumpe). El más relevante es
**`intel_lpmd`**, que reubica tareas en los núcleos E y habría falseado el anclado. Se
dejaron activos a propósito `thermald` y `asusd`, porque gobiernan la protección térmica y
los ventiladores: pararlos habría alterado justo lo que se quería medir.

Antes de cada corrida se cerraron manualmente Claude Desktop, Mission Center y el navegador,
que consumían en conjunto más CPU que las propias VMs.

## 4. Correcciones al script original

El script recibido (`00_diagnostico_host_original.sh`) tenía tres defectos; ver
`scripts/correcciones.diff`.

1. **Falso positivo de throttling (grave).** La carga duraba 150 s y el muestreo hacía 145
   iteraciones, pero cada iteración tarda más de 1 s (el `sleep 1` más la lectura de
   sensores). El muestreo terminaba después que la carga, así que las últimas muestras se
   tomaban con la CPU ya en reposo. El veredicto promedia justo esos últimos 10 s y habría
   reportado una caída enorme de MHz que no era throttling, sino el final de la prueba.
   *Corregido*: muestrear 125 s sobre 150 s de carga.
2. **`virsh` sin URI.** Por defecto usa `qemu:///session`, que está vacío; las VMs viven en
   `qemu:///system`. La sección 11 habría salido en blanco.
   *Corregido*: `virsh -c qemu:///system` en las tres llamadas.
3. **Potencia nunca marcada como no disponible.** Si `energy_uj` fallaba, `leer_energia`
   devolvía `0`, con lo que la resta daba `0.0 W` en lugar de `n/d` y el veredicto habría
   tomado ese cero como dato válido.
   *Corregido*: devuelve `n/d`.

*Limitación conocida no corregida*: `leer_temp` toma el máximo de todos los sensores del
sistema, incluidos NVMe y batería. Se verificó a mano que el valor dominante proviene de
`coretemp` (paquete de CPU), por lo que los datos son válidos.

## 5. Resultados

### Iteración 1 — con turbo activo

| | A (VMs apagadas) | B (VMs encendidas) |
|---|---|---|
| Frecuencia primeros 10 s | 3.924 MHz | 3.895 MHz |
| Frecuencia últimos 10 s | 3.683 MHz | 3.660 MHz |
| Caída | 6,2 % | 6,0 % |
| Temperatura | 96,1 °C | 96,5 → 95,8 °C |
| Potencia | 49,1 → 41,0 W | 48,4 → 41,2 W |

Dispersión de frecuencia durante la carga (escenario B): 3.399-3.999 MHz = **16,3 %**.

### Iteración 2 — con turbo desactivado

| | A (VMs apagadas) | B (VMs encendidas) |
|---|---|---|
| Frecuencia primeros 10 s | 2.299 MHz | 2.299 MHz |
| Frecuencia últimos 10 s | 2.299 MHz | 2.299 MHz |
| Caída | 0,0 % | 0,0 % |
| Temperatura | 62,4 → 66,1 °C | 62,5 → 66,2 °C |
| Potencia | 19,0 → 18,4 W | 19,1 → 18,6 W |

Dispersión de frecuencia durante la carga (escenario B): 2.299-2.300 MHz = **0,04 %**.

### Micro-benchmark del sesgo del turbo

Ejecutado aparte con `microbenchmark_turbo.c` (misma carga, 400 M iteraciones), comparando
1 hilo contra 5 hilos en núcleos P distintos:

| | 1 hilo | 5 hilos | Penalización a P=5 | Speedup medido (ideal = 5) |
|---|---|---|---|---|
| Con turbo | 2,41 s | 2,71 s | 12,4 % | **4,45** |
| Sin turbo | 4,62 s | 4,66 s | 0,9 % | **4,96** |

## 6. Análisis

**El limitante es la temperatura, no la potencia.** El límite PL1 del paquete es de 90 W,
pero bajo carga la CPU se estabiliza en ~40 W a 95-97 °C, con Tjmax en 100 °C. Es decir: el
procesador *podría* consumir más del doble, pero la refrigeración del portátil solo evacúa
unos 40 W. No es un presupuesto de vatios agotado, sino un techo de disipación.

**La frecuencia no decae de forma progresiva.** Cae en los primeros ~20 s y luego oscila
entre 3.486 y 3.700 MHz. Por tanto, el 6,2 % del veredicto no describe una degradación
sostenida, sino la transición del estado inicial frío al régimen estacionario, más una
oscilación permanente del 16 % pico a pico.

**Las VMs en reposo no influyen.** A y B difieren en 0,2 puntos porcentuales y menos de
0,5 °C en ambas iteraciones. Se puede medir con el clúster encendido.

**El sesgo del turbo es el hallazgo determinante para el laboratorio.** Con turbo, un único
hilo activo sube a la frecuencia máxima de un núcleo, mientras que con cinco hilos la
potencia se reparte y todos bajan. Consecuencia: el punto P=1 de la curva se mide en un
hardware más rápido que el punto P=5. Aun con una paralelización perfecta, el *speedup*
medido sería 4,45 en lugar de 5, un error del 11 % atribuible solo al procesador.

Apagar el turbo elimina ese sesgo casi por completo: la penalización baja del 12,4 % al
0,9 % y el *speedup* de una carga perfectamente paralela pasa a 4,96. El coste es que todo
corre 1,9 veces más lento en términos absolutos, lo cual es irrelevante en un estudio de
escalabilidad, donde se comparan tiempos entre sí y no contra un reloj externo.

**Nota sobre el veredicto automático de la iteración 2.** Dice "no hace falta apagar el
turbo". Es una lectura ingenua: está evaluando un sistema que *ya* lo tiene apagado, y por
eso no observa throttling. No debe interpretarse como que el turbo sea inocuo.

## 7. Conclusiones operativas

1. **Medir con el turbo desactivado.** Es la única intervención que elimina el sesgo
   sistemático entre P=1 y P=5.
   ```bash
   pkexec sh -c 'echo 1 > /sys/devices/system/cpu/intel_pstate/no_turbo'   # antes
   pkexec sh -c 'echo 0 > /sys/devices/system/cpu/intel_pstate/no_turbo'   # al terminar
   ```
2. **Mantener el perfil `performance`**, no *balanced*: este último sigue permitiendo turbo
   variable y además cambia la curva del ventilador a mitad de prueba.
3. **Forzar el ventilador no es necesario** con el turbo apagado: la CPU queda a 66 °C, muy
   lejos del techo térmico.
4. **Anclar las vCPU antes de cada sesión de medición.** El anclado se aplica con `--live`
   para no invalidar el estado guardado, así que no sobrevive a un apagado real.
5. **Pausar `intel_lpmd`** durante las mediciones.
6. **No hace falta apagar las VMs** para medir.
7. **Repetir cada punto y reportar mediana y dispersión**, aunque con el turbo apagado la
   varianza del hardware sea ya del 0,04 %.

## 8. Limitaciones a declarar en el informe del laboratorio

1. Las 5 "máquinas" son VMs sobre **un solo host físico**.
2. **Red `e1000` emulada**: latencia muy superior a una red real. Domina el tiempo en
   programas con comunicación frecuente; ninguna configuración de CPU lo corrige.
3. **CPU heterogénea** (P y E): sin anclado, una vCPU en un núcleo E ralentizaría todo el
   trabajo síncrono.
4. Memoria, caché L3 y controlador de memoria **compartidos** entre los cinco "nodos".
5. Con el turbo apagado se mide a **frecuencia base (2,3 GHz)**: los tiempos absolutos no
   son comparables con los de otra máquina, pero sí lo son entre sí.

## 9. Contenido del paquete

```
README.md                          Este documento
scripts/
  00_diagnostico_host_original.sh  Script tal como se recibió
  00_diagnostico_host_corregido.sh Versión usada en las pruebas
  correcciones.diff                Diferencias entre ambos
  run_diagnostico.sh               Orquestador de los escenarios A y B
  microbenchmark_turbo.c           Carga del micro-benchmark 1 vs 5 hilos
logs/
  iteracion-1-con-turbo/           Logs crudos, sin editar
  iteracion-2-sin-turbo/           Logs crudos, sin editar
analisis/
  LAB-PelicanHPC.md                Ficha completa del laboratorio
```

Los archivos de `logs/` son la salida literal del script, sin ningún filtrado: incluyen las
125 muestras por segundo de cada fase, el inventario del sistema y el veredicto automático.
