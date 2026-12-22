# Fase 2 — Medición: qué cambió, por qué, y cómo ejecutarla

**Para:** equipo que opera el host Fedora y el clúster PelicanHPC
**Fecha:** 19 de septiembre de 2026
**Estado:** listo para ejecutar

---

## 1. Dónde estamos

El laboratorio calcula el área bajo `f(x) = x·sin²(x)` en `[0, 10000]` por la regla del
trapecio, paralelizada con MPI sobre 5 nodos, para medir el **speedup** del clúster.

| Fase | Qué es | Estado |
|---|---|---|
| 0 | Diagnóstico del host | ✅ hecho (19-sep) |
| 1 | Los dos algoritmos | ✅ hecho y verificado |
| **2** | **Tomar las 100 mediciones** | ⬅️ **esto** |
| 3 | Análisis: medias, medianas, speedup, ajuste de Amdahl, gráficas | pendiente |
| 4 | Informe | pendiente |

Se comparan **dos propuestas independientes**, cada una fiel a su fuente en la literatura,
sin nada de código compartido entre ellas:

| | `trap_pacheco` | `trap_ciclica` |
|---|---|---|
| Descomposición | bloques contiguos | cíclica (round-robin) |
| Fuente | Pacheco, *An Introduction to Parallel Programming*, §3.3.2 | Quinn, cap. 5 "Data Decomposition Options" + Grama, cap. 3 |
| Evaluaciones de `f` | `n + P` | `2n` |

La cíclica hace el doble de trabajo porque los trapecios vecinos viven en procesos
distintos y no pueden compartir la evaluación del punto frontera. **No es un defecto de
implementación: es una consecuencia estructural de la descomposición, y es justamente uno
de los resultados que el laboratorio busca medir.**

---

## 2. Qué encontró el diagnóstico del host (y qué cambió por eso)

### El hallazgo decisivo: el turbo sesga el speedup un 11 %

Con Turbo Boost activo, **un solo núcleo ocupado sube a más frecuencia que cinco núcleos
ocupados**. Como `P=1` usa un núcleo y `P=5` usa cinco, el punto `P=1` de la curva se mide
en un procesador más rápido que el punto `P=5`.

Medido con el micro-benchmark (misma carga, 400 M iteraciones, 1 hilo vs 5 hilos):

| | 1 hilo | 5 hilos | Speedup del hardware (ideal = 5) |
|---|---|---|---|
| Con turbo | 2,41 s | 2,71 s | **4,45** ← error del 11 % |
| Sin turbo | 4,62 s | 4,66 s | **4,96** |

Es decir: **con turbo activo, aunque el algoritmo fuera perfecto, la gráfica mostraría 4,45
y lo habríamos atribuido a MPI.** Es un sesgo sistemático, siempre en la misma dirección.

### Estabilidad de la frecuencia

| | Con turbo | Sin turbo |
|---|---|---|
| Frecuencia media bajo carga | 3 678 MHz | 2 299 MHz |
| **Coeficiente de variación** | **2,61 %** | **0,02 %** |
| Dispersión pico a pico | 16,3 % | 0,04 % |
| Temperatura | 95–97 °C | 61–68 °C |
| Potencia | 40–51 W | 18,5–19,7 W |

El ruido de hardware baja **130 veces** al apagar el turbo.

### El limitante es térmico, no de potencia

```
PL1 (sostenido) = 90,0 W    tau = 56 s
PL2 (ráfaga)    = 115,0 W   tau = 2,44 ms
Consumo real bajo carga = 41,9 W a 95,9 °C  (Tjmax = 100 °C)
```

El chip **podría** consumir 90 W, pero el chasis solo evacúa unos 40 W. No es un
presupuesto de vatios agotado: es un techo de disipación.

> Esto corrige una hipótesis previa: se había supuesto que el problema sería la transición
> PL2→PL1 con un `tau` de 30–55 s. La ventana real de PL2 son **2,44 ms**, y el PL1 de 90 W
> nunca se alcanza. El mecanismo es otro, aunque la conclusión (apagar el turbo) se mantiene.

### Consecuencias operativas

| Decisión | Motivo |
|---|---|
| ✅ **Turbo desactivado** durante toda la medición | Elimina el sesgo del 11 % y el 2,61 % de ruido |
| ✅ Perfil `performance`, no `balanced` | `balanced` permite turbo variable y cambia la curva del ventilador a mitad de prueba |
| ✅ vCPU ancladas a P-cores (0, 2, 4, 6, 8) | Evita que una VM caiga en un E-core |
| ✅ `intel_lpmd` pausado | Reubica tareas a E-cores y rompería el anclado |
| ❌ **Ventilador a 6600 RPM: innecesario** | Con el turbo apagado la CPU queda a 66 °C, con 34 °C de margen |
| ❌ **Apagar las VMs para medir: innecesario** | Los escenarios A y B difieren 0,2 pp y < 0,5 °C |
| ✅ Cerrar navegador, editor, Claude Desktop, Mission Center | Consumían más CPU que las propias VMs |

### Los tres errores del script de diagnóstico

El script original tenía tres defectos que el equipo de Fedora encontró y corrigió. **El
primero habría invalidado el diagnóstico completo:**

1. **Falso positivo de throttling (grave).** El muestreo hacía 145 iteraciones de más de 1 s
   cada una sobre una carga de 150 s, así que terminaba *después* que la carga. El veredicto
   promedia los últimos 10 s — que ya eran de reposo. Habría reportado una caída enorme de
   MHz en una máquina sana. *Corregido a 125 s de muestreo.*
2. **`virsh` sin URI.** Por defecto usa `qemu:///session`, que está vacío. La sección de VMs
   habría salido en blanco. *Corregido a `virsh -c qemu:///system`.*
3. **Potencia nunca marcada como no disponible.** Un fallo de lectura devolvía `0`, que el
   veredicto tomaba como dato válido. *Corregido a `n/d`.*

Hay un cuarto, de diseño: el veredicto automático compara los primeros 10 s contra los
últimos 10 s, lo que **no distingue un transitorio de arranque de una degradación
sostenida**. Los datos muestran que toda la caída del 6 % ocurre en los primeros ~25 s y
después la frecuencia es plana. Tenerlo en cuenta al leer el veredicto.

---

## 3. Qué cambió respecto a lo que teníamos antes

| Antes | Ahora | Por qué |
|---|---|---|
| `n = 4 200 000 000` | **`n = 2 100 000 000`** | Con `n=4,2e9` la cíclica tardaba **97 s** por corrida, fuera de la ventana de 20–60 s. El micro-benchmark dio la constante exacta: **11,55 ns por evaluación de `f`** a 2,3 GHz. Con `n=2,1e9`: pacheco ~24 s, cíclica ~49 s. Sigue siendo múltiplo de 60, así que es divisible entre P=1..5 |
| Turbo sin decidir | **Turbo apagado, obligatorio** | Sesgo del 11 % medido |
| Pausas de 4 min entre rondas | **60 s bastan** | Sin turbo la CPU se queda en 66 °C con frecuencia plana; el recalentamiento deja de ser un problema |
| Sin script de preparación del host | **`scripts/host/00_preparar_host.sh`** | El turbo, el anclado y `intel_lpmd` se pierden al reiniciar y hay que reaplicarlos en cada sesión |
| `--map-by node` | **`-bynode`** | Open MPI 1.6.5 no acepta la sintaxis nueva |
| `bhosts` de PelicanHPC | **`scripts/hosts5.txt` propio** | El `bhosts` pone el maestro al final; se necesita primero para que el rank 0 (que cronometra) caiga junto a la shell. Además `slots=1` fuerza un proceso por máquina |

### Correcciones en el código de los algoritmos

Tras una verificación ejecutando los `.cpp` reales contra un stub de MPI:

- **Bucle de depuración O(n/P) en `trap_ciclica.cpp`.** Recorría los 420 millones de índices
  solo para contarlos, aunque imprime 40. Desperdiciaba ~1 s. Ahora la cuenta es aritmética,
  en O(1).
- **`atoll` → `strtoll`.** `atoll("abc")` devolvía 0 y el mensaje decía "n debe ser positivo
  (recibido 0)", que engaña. Ahora distingue basura, desbordamiento y valor no positivo.
- **Bug en `02_verificar.sh`** (encontrado al probarlo): las claves de un arreglo `awk` son
  **cadenas**, así que `k >= n` comparaba `"2" >= "12"` lexicográficamente y marcaba como
  fuera de rango casi todos los índices válidos. Corregido con `k+0`.

### Una observación documentada, que NO es un defecto

Con `n = 2,1e9` y `P = 5`, las fronteras internas entre bloques de Pacheco son **idénticas
bit a bit** (verificado), pero el último `local_b` queda `1,8·10⁻¹²` corto de `B = 10000`,
porque se calcula por acumulación. Área no cubierta: `7,3·10⁻¹⁶` relativo — tres órdenes de
magnitud por debajo del error que realmente se observa (`~10⁻¹²`).

**No se corrige a propósito:** arreglarlo significaría apartarse de la formulación publicada
de Pacheco, y el requisito era fidelidad a la fuente. Va al informe como observación.

---

## 4. Cómo ejecutar

Son **dos máquinas distintas**. No confundirlas:

```
┌─ HOST FEDORA ────────────────┐      ┌─ PelicanHPC (VM maestra) ────┐
│  scripts/host/               │ ssh  │  scripts/                     │
│    00_preparar_host.sh       │ ───► │    01a, 01b  (compilar)       │
│  (turbo, anclado, servicios) │      │    02_verificar.sh            │
└──────────────────────────────┘      │    03_calibrar.sh             │
                                       │    04_benchmark.sh            │
                                       └───────────────────────────────┘
```

### Paso 0 — Host Fedora: preparar

```bash
bash scripts/host/00_preparar_host.sh
```

Apaga el turbo, fija el perfil `performance`, pausa `intel_lpmd`, arranca las 5 VMs y ancla
cada vCPU a un P-core distinto. Al final imprime una verificación; **confirmar que
`no_turbo = 1` y que la frecuencia ronda los 2300 MHz.**

Después, **cerrar a mano** navegador, editor, Claude Desktop y Mission Center.

### Paso 1 — Maestro: compilar

Copiar el proyecto a `/home/user/` en el maestro (tiene que estar bajo el home compartido
por NFS, o los esclavos no verán los binarios).

```bash
bash scripts/01a_compilar_pacheco.sh
bash scripts/01b_compilar_ciclica.sh
```

Ambos leen `scripts/flags.sh`, que es el **punto único de verdad** de las banderas
(`-O2 -std=c++11 -Wall -Wextra`). Están separados como scripts, pero comparten las banderas
a propósito: el algoritmo es el sujeto del experimento, el compilador es el instrumento, y
un instrumento tiene que ser el mismo para ambos sujetos. Si uno acabara con `-O3` y el otro
con `-O2`, mediríamos una diferencia entre compiladores creyendo que es entre algoritmos.

Cada script genera **dos binarios**: el de medición (sin ningún `printf` en el bucle) y el
`_debug` (que imprime el reparto).

### Paso 2 — Maestro: verificar (~4 min)

```bash
bash scripts/02_verificar.sh 2100000000
```

Cuatro chequeos. **Si alguno falla, no se mide.** Cuatro minutos que evitan repetir 45.

| Chequeo | Qué comprueba | Qué detecta |
|---|---|---|
| 1 | Con `n=12, P=3`, que la unión de los índices sea exactamente `{0..11}` | Errores de un índice: huecos, solapes, dobles conteos |
| 2 | Que el área coincida con la primitiva en las 10 configuraciones | Que una configuración concreta calcule mal |
| 3 | Que los 5 nodos tengan carga durante una corrida con `-np 5` | Que `-bynode` no funcione y los procesos se apilen en el maestro — **no da ningún error, pero invalida todas las mediciones** |
| 4 | Que `gettimeofday` y `MPI_Wtime` concuerden | Marcas de tiempo mal colocadas en el código |

Valor exacto de referencia: **`24 998 545.0614450537`**. Se espera un error relativo de
~10⁻¹²; la tolerancia es 10⁻¹⁰.

> Detalle esperado: **`P=5` da un resultado más preciso que `P=1`** (2,3·10⁻¹³ frente a
> 1,7·10⁻¹²). No es un error: cada proceso acumula menos términos y arrastra menos redondeo.

### Paso 3 — Maestro: calibrar (~4 min)

```bash
bash scripts/03_calibrar.sh 2100000000
```

Confirma que las dos propuestas caen en la ventana de 20–60 s con `P=1`. Si no, **calcula e
imprime el `n` corregido**, ya redondeado a múltiplo de 60. En ese caso hay que repetir el
paso 2 y este con el nuevo `n`.

### Paso 4 — Maestro: medir (~45 min)

```bash
bash scripts/04_benchmark.sh --n 2100000000
```

100 corridas (2 propuestas × 5 valores de P × 10 rondas) más 10 de calentamiento.

Para partirlo en sesiones:

```bash
bash scripts/04_benchmark.sh --n 2100000000 --ronda-inicial 1 --ronda-final 5
bash scripts/04_benchmark.sh --n 2100000000 --ronda-inicial 6 --ronda-final 10
```

> ⚠️ **Partir por RONDAS, nunca por propuesta ni por P.** Si una sesión fuera "todas las de
> Pacheco" y otra "todas las cíclicas", cualquier diferencia entre sesiones (temperatura
> ambiente, procesos de fondo) se disfrazaría de diferencia entre propuestas. Cada ronda
> contiene las 10 configuraciones una vez, así que está equilibrada por construcción.

**Se puede interrumpir con Ctrl-C**: lo medido queda guardado y el propio script imprime cómo
reanudar.

Opciones: `--pausa-entre-rondas` (60), `--pausa-entre-corridas` (5), `--salida`, `--sesion`,
`--sin-calentamiento`.

### Paso 5 — Host Fedora: restaurar

```bash
bash scripts/host/00_preparar_host.sh --restaurar
```

Reactiva el turbo y `intel_lpmd`.

---

## 5. Por qué el protocolo es así

| Decisión | Contra qué protege |
|---|---|
| **10 repeticiones** | Que un valor atípico se haga pasar por "el tiempo". Se reportan media, **mediana** (inmune al atípico) y **desviación** (que avisa de que lo hubo) |
| **Orden intercalado por rondas** | Que una deriva a lo largo de la sesión se disfrace de diferencia entre propuestas. Al intercalar, la penalización es la misma arriba y abajo del cociente `T(1)/T(P)` y **se cancela**. Es un diseño de bloques completos |
| **Corrida de calentamiento descartada** | La primera paga la copia del binario por NFS, el handshake SSH y las cachés frías. Se **marca** (`es_calentamiento=1`), no se borra |
| **4 marcas de tiempo** | Separar el coste del algoritmo del de arrancar MPI. El `T_total` penaliza sistemáticamente a los `P` altos porque el arranque SSH crece con el número de nodos |
| **Todas las marcas del maestro** | Los relojes de las 5 VMs no están sincronizados al microsegundo |
| **Guardar `M1..M4` crudas** | Poder rehacer una resta mal hecha sin repetir 45 minutos |
| **Guardar `area` y `error_rel`** | Un tiempo de una corrida que calculó mal no mide nada. Hay que poder detectarlo después |
| **`slots=1` + `-bynode` + chequeo de carga** | Medir 5 procesos apilados creyendo que son 5 nodos |

### Las cuatro marcas

```
  M1              M2                      M3            M4
   │               │                       │             │
───●───────────────●───────────────────────●─────────────●───►
   │ mpirun + SSH  │    ██ CÓMPUTO ██      │  Finalize   │
   │ + MPI_Init    │    ██ + Reduce ██     │  + cierre   │
   │               │◄──── T_cómputo ──────►│             │
   │◄──────────────────── T_total ──────────────────────►│

  M1, M4 = date +%s.%N en la shell
  M2, M3 = gettimeofday() en el rank 0, tras el Barrier y tras el Reduce
  T_admin = T_total − T_cómputo
```

---

## 6. Qué sale: el CSV

`resultados/mediciones.csv`, 17 columnas:

```
propuesta,P,ronda,sesion,es_calentamiento,M1,M2,M3,M4,
t_total,t_computo,t_admin,t_mpiwtime,area,error_rel,n,fecha
```

Se escribe **añadiendo** (`>>`), nunca se pisa. Filtrar `es_calentamiento == 1` en el
análisis.

---

## 7. Lo que viene después: el speedup

Con el CSV se calcula, **sobre las medias**:

```
                T(1)                    S(P)
      S(P) = ─────────        E(P) = ─────────
                T(P)                     P
```

Y el **ajuste por mínimos cuadrados a un modelo no lineal** (ley de Amdahl):

```
                b
     T(P) = a + ─          a = parte no paralelizable (MPI_Init, Reduce, SSH)
                P          b = parte paralelizable
```

Se resuelve sustituyendo `u = 1/P`, lo que lo vuelve lineal **en los parámetros** (no en
`P`: el modelo sigue siendo una hipérbola) y permite fórmula cerrada, sin librerías:

```
        Σ(uᵢ − ū)(Tᵢ − T̄)
   b = ───────────────────          a = T̄ − b·ū
           Σ(uᵢ − ū)²
```

De ahí sale la conclusión de ingeniería:

```
           a + b
    S∞ = ─────────     "por más nodos que le agregue, nunca paso de este speedup"
              a
```

Se harán dos juegos de tablas: uno con `t_computo` y otro con `t_total`. La brecha entre
ambos **es en sí misma un resultado**: cuantifica el coste fijo de desplegar el trabajo.

### Una adición recomendada

Correr el micro-benchmark con **1, 2, 3, 4 y 5 hilos** (no solo 1 vs 5), con el turbo
apagado. Son 10 corridas de 25 s. Da la **curva del techo de hardware**, y la gráfica pasa a
tener tres líneas:

```
   S │                              ╱ ideal (S = P)
     │                            ╱
   5 │                          ╱ ╌╌╌ techo de hardware (medido: 4,96 en P=5)
     │                        ╱╌╌
     │                    ╌╌╱─────●  resultado MPI
     │               ╌╌╱──────
   1 │───────────
     └─────────────────────────────► P
       1    2    3    4    5
```

Permite separar cuantitativamente **qué parte de la pérdida es del hardware y qué parte es
de MPI y del algoritmo** — que es exactamente lo que se va a preguntar en la sustentación.

---

## 8. Limitaciones a declarar en el informe

1. Las 5 "máquinas" son **VMs sobre un solo host físico**.
2. **Red `e1000` emulada**: latencia muy superior a una red real. En este experimento pesa
   poco (ambas propuestas mandan un solo `Reduce` de 8 bytes), pero **el `T_admin` medido es
   pesimista** respecto a hardware real.
3. **CPU heterogénea** (6 P-cores + 4 E-cores). Mitigado con el anclado, pero hay que
   declararlo.
4. **Caché L3 y controlador de memoria compartidos** entre los cinco "nodos", cosa que un
   clúster real no hace.
5. Se mide a **frecuencia base (2,3 GHz)** con el turbo apagado: los tiempos absolutos no son
   comparables con otra máquina, pero **sí lo son entre sí**, que es lo único que necesita un
   estudio de escalabilidad.
6. **El techo de hardware medido es 4,96, no 5,00.** La referencia honesta de la gráfica es
   esa, no la diagonal ideal.
7. La diferencia de ~2× entre propuestas es **estructural** (`2n` vs `n+P` evaluaciones), no
   ruido de medición. Debe declararse al presentar la comparación.

---

## 9. Inventario de archivos

```
src/
  trap_pacheco.cpp              Propuesta 1: bloques contiguos (Pacheco IPP §3.3.2)
  trap_ciclica.cpp              Propuesta 2: cíclica de trapecios completos (Quinn cap. 5)
scripts/
  flags.sh                      Banderas de compilación — punto único de verdad
  hosts5.txt                    Hostfile propio, maestro primero, slots=1
  01a_compilar_pacheco.sh
  01b_compilar_ciclica.sh
  02_verificar.sh               Los 4 chequeos previos
  03_calibrar.sh                Ajuste de n a la ventana 20-60 s
  04_benchmark.sh               Las 100 corridas → CSV
  host/
    00_preparar_host.sh         Turbo, anclado, servicios (y --restaurar)
diagnostico/
  00_diagnostico_host.sh        Diagnóstico original
diag-pack/                      Evidencia del diagnóstico del 19-sep (logs crudos y análisis)
resultados/
  mediciones.csv                Se genera en el paso 4
```
