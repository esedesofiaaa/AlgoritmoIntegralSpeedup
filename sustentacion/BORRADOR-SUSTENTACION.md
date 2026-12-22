# Borrador de la sustentación — Speedup de la regla del trapecio con MPI

**Qué es este documento.** El borrador que acompaña a `sustentacion/diapositivasRaulLozano_SofiaSantis.pptx`. Cada sección corresponde a **una diapositiva, en el mismo orden y con el mismo número**. En cada una:

-   **En la diapositiva:** lo que se ve.
-   **Qué decir:** el guion (está también en las notas del orador de cada diapositiva).
-   **Datos y fuente:** de dónde sale cada cifra, para poder verificarla.
-   **Si preguntan:** respuestas preparadas.

Las cifras vienen de `resultados/mediciones.csv` (100 corridas válidas) a través de `analisis/analizar.py` y `analisis/graficar.py`. Si se regeneran las figuras, las cifras de este borrador siguen siendo las mismas mientras no cambie el CSV.

Notación del curso, usada en todo el documento: **P** = número de nodos; **Ts** (tiempo secuencial) = promedio de las 10 corridas con P = 1; **Tp** (tiempo paralelo) = promedio medido con P nodos; **Speedup = Ts / Tp**.

* * *

## Parte I — El problema

### Diapositiva 1 · Portada

**En la diapositiva:** título, subtítulo (5 computadores físicos, 2 algoritmos, 100 corridas), curso y fecha.

**Qué decir:** "Vamos a mostrar cuánto se acelera un cálculo numérico cuando se reparte entre varios computadores, y por qué la forma de repartirlo importa tanto como el número de máquinas."

> Pendiente: añadir los nombres de quienes presentan.

* * *

### Diapositiva 2 · El problema

**En la diapositiva:** la integral, el método y el tamaño del problema; tres cifras clave.

-   Calcular el área bajo **f(x) = x · sin²(x)** en **\[0, 10 000\]**.
-   Método: **regla del trapecio compuesta** con **n = 2 100 000 000** trapecios.
-   Paralelizado con **MPI** sobre **1 a 5 nodos**.
-   Pregunta: ¿cuánto baja el tiempo al agregar nodos (**speedup**) y qué lo limita?

**Qué decir:** la función tiene primitiva conocida, así que cada corrida se compara contra el valor exacto: un tiempo solo cuenta si el resultado es correcto. n se eligió para que cada corrida dure entre 20 y 60 s: suficiente para que el ruido de arranque pese poco, sin que el experimento se vuelva eterno.

**Datos y fuente:** `src/trap_pacheco.cpp` (líneas 51–68: intervalo, f y primitiva exacta F(x) = x²/4 − x·sin(2x)/4 − cos(2x)/8). Error relativo máximo de las 100 corridas: 2,06 × 10⁻¹² (tolerancia 10⁻¹⁰).

**Si preguntan — ¿por qué n = 2,1 × 10⁹?** Con 4,2 × 10⁹ la cíclica tardaba 97 s por corrida, fuera de la ventana de 20–60 s. Además 2,1 × 10⁹ es divisible entre 1, 2, 3, 4 y 5. La calibración (`03_calibrar.sh`) lo confirmó en el clúster: 26,2 s y 50,8 s con P = 1.

* * *

### Diapositiva nueva (tras la 2) · La integral en el plano cartesiano

**En la diapositiva:** `fig_integral`. Sin número en la etiqueta superior, para no renumerar
las demás.

**Qué decir:** a la izquierda, todo el intervalo. sin²(x) se repite cada π, así que en
[0, 10 000] hay unas 3 183 oscilaciones: a esa escala se ven como un área llena bajo la recta
y = x, que acota la curva por arriba. El área es 2,4999 × 10⁷. A la derecha, un acercamiento a
[0, 10] con 12 trapecios: la regla del trapecio aproxima el área con esos trapecios, y lo que
queda entre la curva y ellos es el error. En el experimento cada trapecio mide
h = 4,76 × 10⁻⁶: unos 660 000 trapecios por oscilación, y el error medido es de 2 × 10⁻¹².

**Datos y fuente:** `analisis/graficar.py` (`fig_integral`), primitiva exacta en
`src/trap_pacheco.cpp:61-68`.

---

### Diapositiva 3 · Dos formas de repartir el trabajo

**En la diapositiva:** esquema de 12 trapecios repartidos entre 3 procesos, en bloques y en forma cíclica; fuentes de cada propuesta.

|  | Bloques (Pacheco) | Cíclica |
| --- | --- | --- |
| Reparto | tramos contiguos: 0–3, 4–7, 8–11 | intercalado: 0,3,6,9 / 1,4,7,10 / 2,5,8,11 |
| Fuente | Pacheco, _An Introduction to Parallel Programming_, §3.3.2 | Quinn, _Parallel Programming in C with MPI and OpenMP_, cap. 5; Grama et al., cap. 3 |
| Evaluaciones de f | n + P | 2n |

**Qué decir:** las dos propuestas son independientes y fieles a su fuente; no comparten código. Las dos reparten bien la carga (cada proceso recibe n/P trapecios), pero la cíclica hace el doble de evaluaciones de f. Ese es el punto de la siguiente diapositiva.

**Datos y fuente:** el chequeo 1 de `02_verificar.sh` imprimió exactamente estos repartos con n = 12 y P = 3 y comprobó que la unión es {0..11}, sin huecos ni repetidos (`resultados/verificacion_02.txt`).

* * *

### Diapositiva nueva (tras la 3) · Cuántas veces se calcula f en cada punto

**En la diapositiva:** `fig_evaluaciones`: 6 trapecios repartidos entre 2 procesos, en
bloques arriba y en forma cíclica abajo; sobre cada punto, cuántas veces se calcula f. Sin
número en la etiqueta superior.

**Qué decir:** en bloques, dos trapecios vecinos del mismo proceso comparten un punto y ese
punto se calcula una sola vez. Solo la frontera entre procesos (x₃) se calcula dos veces, una
por cada proceso: 8 evaluaciones = n + P. En la cíclica, el vecino de cada trapecio está en
otro proceso, así que cada trapecio calcula sus dos lados y todo punto interior se calcula
dos veces: 12 evaluaciones = 2n. Con n = 2,1 × 10⁹, eso es ≈ 2,1 × 10⁹ contra 4,2 × 10⁹
evaluaciones: por eso la cíclica tarda ~1,94 veces más.

**Si preguntan — ¿entonces bloques también repite puntos?** Sí, pero solo las P − 1 fronteras
entre procesos: hay n + 1 puntos y se hacen n + P evaluaciones, o sea P − 1 de más. Con P = 5,
4 evaluaciones extra sobre 2,1 × 10⁹: despreciable.

**Datos y fuente:** `src/trap_pacheco.cpp:85` (cada proceso evalúa los dos extremos de su
tramo) y `src/trap_ciclica.cpp:177` (`f(xi) + f(xi1)` por trapecio).

---

### Diapositiva 4 · Por qué la cíclica tarda casi el doble

**En la diapositiva:** los dos bucles lado a lado y la cifra 26,2 s contra 50,8 s.

```cpp
// Bloques: 1 evaluación por punto (los puntos compartidos se reutilizan)
for (i = 1; i <= local_n - 1; i++)
    integral += f(local_a + i*h);

// Cíclica: 2 evaluaciones por trapecio
for (i = rank; i < n; i += P)
    suma_local += f(xi) + f(xi1);
```

**Qué decir:** dos trapecios vecinos comparten un lado. En bloques, los vecinos viven en el mismo proceso y el punto compartido se calcula una vez. En la cíclica, el vecino del trapecio i está en otro proceso, así que cada trapecio calcula sus dos lados. El algoritmo es el mismo para cualquier P, por eso la diferencia existe **incluso con un solo nodo**: la razón es 1,94 en P = 1, 2, 3, 4 y 5. No es un problema de red ni de nodos: es estructural.

**Datos y fuente:** `src/trap_pacheco.cpp:87-89`, `src/trap_ciclica.cpp:174-178`. Razón cíclica/bloques en cómputo: 1,942 · 1,941 · 1,941 · 1,940 · 1,943 (`analisis/salida/resumen.md`).

**Si preguntan — ¿por qué 1,94 y no 2?** Duplicar las evaluaciones no duplica todo: el control del bucle (contar, comparar, acumular) se paga una vez por vuelta en las dos. Probablemente el procesador también superpone parte de las dos evaluaciones, que son independientes. No lo medimos por separado.

* * *

## Parte II — El montaje

### Diapositiva 5 · El clúster

**En la diapositiva:** esquema del maestro y los 4 esclavos en un switch aislado; especificaciones.

-   5 × **HP ProDesk 405 G6 SFF**, BIOS S15 02.22.00 (idénticos, verificado en los 5).
-   CPU **AMD Ryzen 7 PRO 4750G** (8 núcleos / 16 hilos), **16 GB DDR4-3200** (un módulo).
-   **PelicanHPC v6** (Debian 13, **Open MPI 5.0.7**, GCC 14.2), arrancado desde USB en el maestro; los esclavos arrancan por red (**PXE**) y corren en RAM.
-   Red **Gigabit aislada**: maestro 10.11.12.1, esclavos .2–.5. `/home` compartido por NFS.

**Qué decir:** el maestro reparte las direcciones por DHCP y el sistema operativo a los esclavos por la red; los discos de las máquinas no se tocan. La red va aislada porque el DHCP de Pelican, conectado a la red de la universidad, repartiría direcciones a equipos ajenos.

**Datos y fuente:** `dmidecode` y `lscpu` en los 5 nodos (CHANGELOG, 2026-09-25).

**Si preguntan — ¿por qué un proceso por nodo si hay 16 hilos?** El programa es MPI puro, sin hilos. Los 16 hilos son 8 núcleos físicos con SMT, y dos procesos en un mismo núcleo se reparten sus unidades de cálculo. Además mezclar comunicación dentro de una máquina con la de red cambiaría la pregunta: aquí medimos escalabilidad **entre nodos**.

* * *

### Diapositiva 6 · Cómo llegamos aquí

**En la diapositiva:** línea de tiempo en cuatro hitos.

1.  **Clúster virtual (19-sep):** 5 máquinas virtuales sobre un portátil con Fedora.
2.  **Hallazgo:** con Turbo Boost activo el hardware solo daba un speedup de **4,45** con 5 hilos (ideal 5): un sesgo del 11 % que se habría atribuido a MPI. Sin turbo, 4,96.
3.  **Clúster físico (25-sep):** 5 computadores reales; elimina el hardware compartido de las máquinas virtuales.
4.  **Medición y análisis (25–28 sep):** 100 corridas y análisis reproducible.

**Qué decir:** el primer montaje enseñó que el hardware puede fingir un resultado. Con turbo, un núcleo solo va más rápido que cinco a la vez, así que P = 1 se medía en un procesador más rápido que P = 5. Por eso el turbo se apaga en todo el experimento. El montaje físico quita las demás limitaciones de las máquinas virtuales: red emulada, caché y memoria compartidas.

**Datos y fuente:** `scripts/FASE-2-MEDICION.md` §2 (micro-benchmark de 1 contra 5 hilos), `diag-pack/` (logs del diagnóstico del 19-sep), `MONTAJE-CLUSTER-FISICO.md`.

* * *

### Diapositiva 7 · Controles para medir el algoritmo y no el hardware

**En la diapositiva:** seis controles, cada uno con lo que evita.

| Control | Qué evita |
| --- | --- |
| **Turbo apagado** en los 5 nodos (tope 3,6 GHz) | que P = 1 corra en un procesador más rápido que P = 5 |
| **Modo de energía `performance`** | que la frecuencia suba y baje entre corridas |
| **Un proceso por nodo** (`slots=1`, `--map-by node`) | medir 5 procesos apilados creyendo que son 5 nodos |
| **Proceso fijo en un núcleo** (`--bind-to core`) | que Open MPI use reglas distintas para P ≤ 2 y P > 2 |
| **Red aislada** | tráfico ajeno y el DHCP de Pelican en la red de la universidad |
| **Resultado verificado** en cada corrida | contar el tiempo de una corrida que calculó mal |

**Qué decir:** cada control responde a algo que vimos o que el protocolo tenía que descartar. El del núcleo fijo lo descubrimos en el propio clúster: Open MPI 5 ata el proceso a un núcleo si hay 1 o 2 procesos, pero al procesador entero (16 hilos) si hay más. Sin fijarlo, P = 1–2 y P = 3–5 habrían corrido con reglas distintas.

**Datos y fuente:** `scripts/05_modo_energia.sh` (verifica el modo en los 5 nodos), `00_preparar_nodos.sh` (turbo, `boost=0`), `--report-bindings` (todos en `core:0`).

* * *

### Diapositiva 8 · ¿Los 5 nodos son iguales?

**En la diapositiva:** tabla `fig0c_linea_base` (cada máquina sola, 3 corridas).

**Qué decir:** antes de medir, cada máquina corrió sola el mismo trabajo. Tardaron entre 26,153 y 26,286 s: la más lenta es 0,5 % más lenta que la más rápida (factor 1,005; se consideran equivalentes por debajo de 1,05). Esto importa porque, con reparto estático, el tiempo en paralelo lo marca el nodo más lento. pel3 tuvo una corrida de 26,55 s y dos de 26,15 s: un pico aislado, no una máquina más lenta.

**Datos y fuente:** `resultados/linea_base_performance.txt` (`00b_linea_base.sh`).

**Si preguntan — ¿qué pasa si un nodo fuera más lento?** El tiempo total subiría al del nodo más lento y el speedup bajaría. Por eso se midió antes; si alguno hubiera salido > 15 % más lento, el protocolo pedía revisarlo o ponerlo de maestro.

* * *

### Diapositiva 9 · Verificación antes de medir

**En la diapositiva:** los cuatro chequeos de `02_verificar.sh` y la calibración.

1.  **Reparto completo:** las dos propuestas cubren los n trapecios sin huecos ni repetidos.
2.  **Resultado correcto:** las 10 configuraciones dan la misma área (error 10⁻¹² a 10⁻¹⁴).
3.  **Los 5 nodos trabajan:** 1 proceso en cada nodo durante una corrida.
4.  **Relojes coherentes:** el reloj del sistema y el de MPI difieren en 1–2 µs.
5.  **Calibración:** con P = 1, bloques 26,2 s y cíclica 50,8 s, dentro de la ventana 20–60 s.

**Qué decir:** el chequeo 3 tenía un error que corregimos: la primera versión contaba su propio comando y habría pasado aunque un nodo no trabajara. Tras corregirlo mostró 1 proceso por nodo, que es lo esperado. En máquinas físicas, un nodo sin trabajo no se nota en el resultado final; por eso este chequeo es clave.

**Datos y fuente:** `resultados/verificacion_02.txt`, `resultados/calibracion_03.txt`, `resultados/verificacion_02_chequeo3-falso-positivo.txt` (la ejecución con el error).

* * *

### Diapositiva 10 · Protocolo de medición

**En la diapositiva:** esquema de rondas intercaladas y las cuatro marcas de tiempo.

-   **10 configuraciones** (2 propuestas × P = 1…5) × **10 repeticiones** = **100 corridas**.
-   **Orden intercalado por rondas:** en cada ronda se ejecuta una vez cada configuración.
-   **Calentamiento** **al inicio de cada sesión: se mide, se marca y se descarta.**
-   Dos sesiones de 5 rondas (27 min cada una), copiando el CSV entre una y otra.
-   **Cuatro marcas, todas en el maestro:** M1 antes de `mpirun`, M2 tras el `MPI_Barrier`, M3 tras el `MPI_Reduce`, M4 al terminar. **Cómputo = M3 − M2; total = M4 − M1.**

**Qué decir:** si se hicieran las 10 repeticiones seguidas de cada configuración, cualquier cambio durante la hora de medición (calentamiento de las máquinas, temperatura de la sala) caería sobre una configuración y parecería una diferencia entre propuestas. Intercalando, afecta a todas por igual. Separar cómputo y total permite ver cuánto cuesta arrancar MPI.

**Datos y fuente:** `scripts/04_benchmark.sh` (cabecera: decisiones de protocolo), `resultados/benchmark_perf_s1.log`, `benchmark_perf_s2.log`.

* * *

## Parte III — Resultados

### Diapositiva 11 · Los datos: las 100 corridas

**En la diapositiva:** `fig0a_corridas_total` (cada corrida, tiempo total, con promedio, mediana, desviación, mínimo y máximo por columna).

**Qué decir:** este es el CSV completo en limpio. Cada celda es una corrida. Se ve a simple vista que las 10 repeticiones de cada columna son casi iguales, y que el tiempo baja al agregar nodos. La tabla de tiempo de cómputo está en el anexo A1.

**Datos y fuente:** `resultados/mediciones.csv` (120 filas: 100 válidas + 20 de calentamiento).

* * *

### Diapositiva 12 · Resumen: Ts, Tp y speedup

**En la diapositiva:** `fig1_tablas` (las dos propuestas, cómputo y total).

**Qué decir:** Ts es el promedio con un nodo; Tp el promedio con P nodos. Con 5 nodos, el cómputo de bloques baja de 26,153 s a 5,236 s: speedup 4,995. La cíclica: 50,776 s a 10,175 s, speedup 4,990. En tiempo total los speedups bajan a 4,618 y 4,767 porque se suma el arranque de MPI.

| Con 5 nodos | Bloques | Cíclica |
| --- | --- | --- |
| Speedup de cómputo | 4,995 | 4,990 |
| Speedup total | 4,618 | 4,767 |
| Eficiencia total (speedup / P) | 0,924 | 0,953 |

**Datos y fuente:** `analisis/salida/resumen.md`, `analisis/salida/speedup.csv`.

**Si preguntan — la marca † en Bloques P = 1:** es la primera corrida de cada ronda; tras la pausa de 60 s entre rondas, arrancar MPI tarda ~0,74 s en vez de ~0,57 s. Solo afecta al tiempo total de esa fila (anexo A3).

* * *

### Diapositiva 13 · El tiempo baja al agregar nodos

**En la diapositiva:** `fig2_tiempo`.

**Qué decir:** esta es la curva que baja. Con 5 nodos, bloques pasa de 26,2 s a 5,2 s y la cíclica de 50,8 s a 10,2 s. La cíclica está siempre arriba porque hace el doble de trabajo. La siguiente diapositiva muestra lo mismo como speedup, que sube.

* * *

### Diapositiva 14 · Speedup = Ts / Tp

**En la diapositiva:** `fig3_speedup_grafica` (solo la gráfica, para que se lea en pantalla) y la fórmula con su ejemplo al lado. La versión con todos los apuntes, `fig3_speedup`, es para el documento de respaldo.

**Qué decir:** el speedup dice cuántas veces más rápido es con P nodos que con uno. Como Tp está en el denominador, cuando el tiempo baja el speedup sube; el ideal es la diagonal Speedup = P. En cómputo las dos propuestas quedan prácticamente sobre la diagonal. En tiempo total se separan del ideal por el arranque de MPI, que no se reparte.

**Datos y fuente:** ejemplo del apunte: 26,153 / 5,236 = 4,995.

**Si preguntan — ¿la fórmula contempla el tiempo de cada nodo?** Sí. Tp no se obtiene dividiendo: es el tiempo de reloj medido de la corrida completa. El maestro toma la marca final después de `MPI_Reduce`, que no termina hasta que el último nodo entrega su parte: Tp lo marca el nodo más lento. Y cada nodo se midió por separado antes (diapositiva 8). Lo que no se midió es el tiempo de cada nodo _dentro_ de una corrida paralela (diapositiva 20).

**Si preguntan — ¿y si Tp se divide entre P?** Ver anexo A4: el speedup saldría P veces mayor (≈ 25 con 5 nodos), por encima del máximo teórico P.

* * *

### Diapositiva 15 · ¿Qué tan repetible es la medición?

**En la diapositiva:** `fig6_desviacion` (desviación estándar en ms).

**Qué decir:** casi todas las configuraciones varían menos de 22 ms entre sus 10 corridas; ninguna supera el 0,6 % de su promedio. Dos columnas sobresalen, las dos con causa conocida: Bloques P = 1 en tiempo total (109 ms, el arranque de MPI tras la pausa) y Cíclica P = 5 (54 ms, un pico aislado en la ronda 5). La desviación absoluta crece con la duración de la corrida: la cíclica con P = 1 tiene 22 ms, pero dura 51 s.

* * *

### Diapositiva 16 · Mínimo, máximo y barras de error

**En la diapositiva:** `fig7_rango`.

**Qué decir:** marcador = promedio, barra gruesa = ± 1 desviación estándar, línea fina = de la corrida más rápida a la más lenta. El eje está en milisegundos respecto al promedio porque sobre el tiempo absoluto (5–51 s) las barras no se verían. Casi todo cae dentro de ± 55 ms. Bloques P = 1 total va de −207 a +125 ms: el mínimo son las rondas 1 y 6, las únicas sin pausa previa.

* * *

### Diapositiva 17 · Por qué el total no llega al ideal

**En la diapositiva:** `fig5_administracion`.

**Qué decir:** arrancar y cerrar MPI (lanzar procesos por SSH, `MPI_Init`, `MPI_Finalize`) cuesta casi lo mismo en toda corrida, unos 0,5–0,6 s. El cómputo se divide entre P nodos; ese costo no. Por eso pesa más al crecer P: en bloques pasa del 2,6 % del total con 1 nodo al 9,9 % con 5; en la cíclica del 1,0 % al 5,4 %. Pesa más en bloques porque su cómputo dura la mitad.

* * *

### Diapositiva 18 · Ley de Amdahl

**En la diapositiva:** `fig4_amdahl`.

**Qué decir:** Amdahl modela el tiempo como una parte fija que no se reparte más una parte que se divide entre P: T(P) = a + b/P. Ajustado por mínimos cuadrados sobre las 100 corridas de tiempo total: bloques a = 0,529 s y b = 26,30 s; cíclica a = 0,614 s y b = 50,66 s, con R² ≥ 0,99995. La parte fija "a" coincide con el costo de arrancar MPI de la diapositiva anterior.

**Datos y fuente:** `analisis/salida/amdahl.csv`. Sustitución u = 1/P, fórmula cerrada (`FASE-2-MEDICION.md` §7).

**Si preguntan — ¿cuál es el speedup máximo?** El modelo da S∞ = (a + b)/a ≈ 51 para bloques y ≈ 84 para la cíclica, pero es una extrapolación muy lejos de los datos (solo hasta P = 5) y supone que el arranque no crece con más nodos, cuando crece un poco (0,555 s con P = 2 a 0,580 s con P = 5). Tómese como cota teórica, no como predicción.

* * *

## Parte IV — Balance

### Diapositiva 19 · Incidencias y cómo se resolvieron

**En la diapositiva:** tabla de problemas encontrados durante el montaje.

| Incidencia | Causa | Solución |
| --- | --- | --- |
| El portátil perdía internet al conectarse al switch | el DHCP de Pelican le daba ruta por defecto | IP fija 10.11.12.250 sin puerta de enlace |
| El 4.º esclavo se habría quedado sin IP | concesión DHCP vieja ocupando 1 de las 4 direcciones | liberar la concesión |
| La USB era PelicanHPC v6, no v4.1 | — | adaptar scripts a Open MPI 5 |
| El turbo no se apagaba | las máquinas son AMD, el script solo manejaba Intel | soporte para AMD en el script |
| Afinidad distinta según P | regla por defecto de Open MPI 5 | `--bind-to core` explícito |
| La línea base fallaba en el maestro | Open MPI 5 no acepta `-host` con la IP del maestro | hostfile de una línea |
| El chequeo 3 siempre pasaba | contaba su propio comando | buscar el nombre exacto del proceso |

**Qué decir:** ningún problema afectó las mediciones, porque todos se detectaron y corrigieron antes del benchmark. El del chequeo 3 es el más serio: una verificación que siempre pasa no verifica nada. Todo está registrado en `CHANGELOG.md` y en el historial de Git.

* * *

### Diapositiva 20 · Limitaciones

**En la diapositiva:** lo que el experimento no cubre.

1.  **Tiempo por nodo dentro de la corrida paralela:** no medido (solo el maestro toma marcas).
2.  **Solo hasta 5 nodos:** cualquier afirmación más allá es extrapolación.
3.  **Turbo apagado:** los tiempos absolutos no son comparables con otra máquina; sí entre sí.
4.  **Arranque de MPI tras la pausa entre rondas** (Bloques P = 1): infla un poco el speedup total de bloques; sin ese efecto, 4,618 bajaría a ≈ 4,595.
5.  **Un solo modo de energía** (`performance`); no se comparó con otros.
6.  **Memoria en canal simple** (un módulo): igual en las 5 máquinas, así que no las diferencia.

**Qué decir:** declararlas es parte del resultado. Ninguna invalida la comparación entre propuestas ni la curva de speedup hasta 5 nodos.

* * *

### Diapositiva 21 · Conclusiones

**En la diapositiva:** tres cifras grandes y tres frases.

-   **4,99** — speedup de cómputo con 5 nodos, en las dos propuestas.
-   **1,94×** — la cíclica tarda casi el doble con cualquier P.
-   **~0,57 s** — costo fijo de arrancar MPI, que limita el speedup total.

1.  El algoritmo escala casi al ideal: la parte serial del cómputo no se distingue de cero.
2.  Escalar bien no es lo mismo que ser eficiente: la cíclica escala igual de bien, pero parte del doble de trabajo. Bloques es la mejor propuesta en tiempo absoluto.
3.  Lo que separa el total del ideal es el costo fijo de desplegar el trabajo, tal como predice la ley de Amdahl.

* * *

### Diapositiva 22 · Preguntas

**En la diapositiva:** cierre y dónde están los datos.

**Qué decir:** "Todos los datos, scripts y figuras están en el repositorio del proyecto; cada figura se regenera desde el CSV con un comando."

* * *

## Anexos (diapositivas de respaldo)

### Diapositiva A1 · Las 100 corridas: tiempo de cómputo

`fig0b_corridas_computo`. Misma estructura que la diapositiva 11, con M3 − M2.

### Diapositiva A2 · Eficiencia

`respaldo/eficiencia`. Eficiencia = speedup / P: qué fracción de lo ideal aporta cada nodo. Cómputo ≥ 0,998 en todo P; total 0,924 (bloques) y 0,953 (cíclica) con 5 nodos.

### Diapositiva A3 · El arranque de P = 1 después de la pausa

`respaldo/arranque_por_ronda`. Cada ronda empieza con Bloques P = 1. Tras la pausa de 60 s entre rondas, arrancar MPI tarda 0,70–0,81 s; en las rondas 1 y 6 (tras el calentamiento, sin pausa) 0,49–0,52 s. El resto de configuraciones: ~0,57 s. Afecta solo al tiempo total de esa configuración. Causa probable (no comprobada): arranque en frío de `mpirun` tras la pausa.

### Diapositiva A4 · Sobre la fórmula del speedup

Si Tp se dividiera además entre P, Speedup = Ts / (Tp/P) = P · Ts / Tp:

| P | Tp medido | Ts / Tp | Ts / (Tp/P) |
| --- | --- | --- | --- |
| 1 | 26,153 s | 1,00 | 1,0 |
| 2 | 13,079 s | 2,00 | 4,0 |
| 5 | 5,236 s | 4,99 | 25,0 |

Con 5 nodos daría 25, por encima del máximo teórico P = 5. Dividir entre P sí corresponde si Tp fuera la **suma** de los tiempos de todos los nodos (por ejemplo, tiempo de CPU); aquí Tp es el tiempo de reloj de la corrida completa. **Pendiente de confirmar con el profesor.**

* * *

## Bitácora completa del proyecto (referencia, no va en diapositivas)

| Fecha | Qué pasó |
| --- | --- |
| 19-sep | Diagnóstico del host del clúster virtual: el turbo sesga el speedup del hardware un 11 %; se decide apagarlo. Se ajusta n a 2,1 × 10⁹. |
| 25-sep | Guías de montaje (`MONTAJE-CLUSTER-FISICO.md`, `PRUEBA-PREVIA.md`) y USB del maestro preparadas. |
| 25-sep | Montaje: portátil con IP fija; conexión al maestro; esclavos pel2–pel5 por PXE; concesión DHCP liberada; `pelican_restart_hpc`. |
| 25-sep | Scripts adaptados a Open MPI 5 (`--map-by node`, `--bind-to core`), turbo AMD, `05_modo_energia.sh`. Se crea el repositorio Git y el CHANGELOG. |
| 25-sep | Línea base (factor 1,005), verificación 02 (chequeo 3 corregido y repetido), calibración 03. |
| 25-sep | Benchmark en `performance`: sesiones `perf_s1` y `perf_s2`, 27 min cada una, 100 corridas sin fallos. Turbo restaurado; datos copiados antes de apagar. |
| 27-sep | Análisis (`analizar.py`) y figuras (`graficar.py`). |
| 28-sep | Figuras reorganizadas para la sustentación; tablas de corridas, línea base, desviación y rango. Este borrador y las diapositivas. |

Detalle de cada cambio: `CHANGELOG.md` y `git log`.
