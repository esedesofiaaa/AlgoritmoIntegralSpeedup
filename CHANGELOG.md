# Changelog

Historial del proyecto *Algoritmo Integral Speedup*. Cada entrada explica **qué cambió y por
qué**; el detalle exacto de cada archivo está en el repositorio Git local (`git log`,
`git show <commit>`). Una entrada por día de trabajo, lo más reciente arriba.

Convención: **Experimento** = cambia qué o cómo se mide (hay que declararlo en el informe) ·
**Scripts** = cambia la herramienta sin cambiar la medición · **Docs** = solo texto.

---

## 2026-10-12 — Medición OpenMP en el Fedora (Raul)

### Figuras y diapositivas
- `analisis/graficar_omp.py`: figuras de OpenMP con el estilo de las de MPI (`omp1_tablas`,
  `omp2_tiempo`, `omp3_speedup`) y comparativas (`comp1_speedup`: speedup total MPI frente a
  OpenMP; `comp2_arranque`: % del total que va en arrancar). En `analisis/figuras/omp/`.
- `sustentacion/omp_paneles/`: tres paneles de texto (migración, montaje, conclusiones) en HTML,
  exportados a PNG con Chrome.
- **Presentación aparte** `sustentacion/diapositivas-OpenMP-RaulLozano_SofiaSantis.pptx` (9
  diapositivas, mismo estilo): portada, la corrida OpenMP (2–6) y la comparación con MPI (7–9).
  Se armó insertándolas primero en la presentación MPI y separándolas después; la presentación
  MPI quedó restaurada byte a byte (md5 `f75a5bf2…`). Borrador propio:
  `sustentacion/BORRADOR-OPENMP.md`, en el mismo orden.

### Mediciones
- Corrido en el ASUS TUF Dash F15 (i7-12650H, Fedora 44, GCC 16.2.1 con libgomp = OpenMP 5.2),
  15:57–16:59, con `scripts/omp/correr_todo.sh`. **100 corridas válidas + 20 de calentamiento, 0
  fallidas, error relativo máximo 2,06e-12.** CSV en `resultados/omp/mediciones_omp.csv`
  (md5 `7bceb427…`), registros en `resultados/omp/logs/`, resumen de Raul en
  `resultados/omp/LEEME-RESULTADOS.md` y sus gráficas en `resultados/omp/analisis_fedora/`.
- Verificación 02 completa: reparto exacto, 10 áreas correctas (idénticas bit a bit a las de MPI),
  cada hilo en su núcleo (CPU 0,2,4,6,8), relojes a 1–2 µs.
- Recalculado de forma independiente desde el CSV con `analisis/analizar.py`: speedup de cómputo
  P=5 **4,970 (bloques) / 4,978 (cíclica)**; total 4,965 / 4,975; CV ≤ 0,88 %; razón
  cíclica/bloques 1,90 en todo P. Coincide con el LEEME.
- **`t_admin` ≈ 6 ms** (máximo 8 ms) frente a ~0,57 s en MPI: por eso en OpenMP el speedup total
  casi iguala al de cómputo.
- Frecuencia cruzada con las ventanas M2–M3: en los núcleos activos, mediana 2300 MHz, 99,8 % de las
  lecturas ≥ 2274 MHz, mínimo aislado 2082 MHz. Nunca por encima de ~2300 (turbo apagado).
  Temperatura 43–63 °C.

### Scripts
- `00_preparar_fedora.sh` (versión de Raul, la que se usó): además fija el gobernador en
  `performance` y `min_perf_pct=50` (~2,3 GHz), para que el procesador no baje la frecuencia por su
  cuenta; `--restaurar` vuelve a `powersave` y `min_perf_pct=10`.
- `correr_todo.sh` (nuevo, de Raul): encadena 00→02→03→04 sin cambiar el protocolo (llama a 04 ronda
  a ronda, calentamiento al inicio de cada sesión, mismas pausas), muestra la tabla en vivo, evita
  la suspensión y registra la frecuencia cada 2 s con un muestreador fijado en la CPU 15 (núcleo E,
  fuera de la medición). Corta si la velocidad se desvía > 3 % de la calibración.

## 2026-10-11 — Migración a OpenMP para medir en el Fedora

### Contexto
El docente pide migrar el código MPI a OpenMP y repetir el experimento. OpenMP estándar es un
modelo de memoria compartida (OpenMP API 6.0, §1.3 «Memory Model»): corre en **una sola máquina**, con hilos.
OMPC (Yviquel et al., 2022) lo extiende a clústeres, pero no es estándar y usa MPI por debajo.
Decisión: medir en el portátil Fedora (i7-12650H), cuyo techo de hardware con 1–5 hilos sin turbo
ya se midió el 19-sep (4,96, CV de frecuencia 0,02 %).

### Experimento
- `src/omp/trap_pacheco_omp.cpp` y `src/omp/trap_ciclica_omp.cpp`: **el mismo algoritmo** que la
  versión MPI, con hilos en vez de procesos. Reparto manual por número de hilo (tramos en bloques,
  `i = t; i += P` en la cíclica), suma final con `reduction(+:...)`. No se usa `omp for` en bloques
  porque cambiaría las evaluaciones de f de n + P a n + 1.
- El pool de hilos se crea antes de la marca M2 (equivale a `MPI_Init` fuera del reloj).
  `omp_set_dynamic(0)` y comprobación de que el runtime dio exactamente P hilos.
- Afinidad con variables estándar: `OMP_PLACES` (un hilo lógico por núcleo **físico P**, detectado
  de `/sys/devices/cpu_core/cpus`; en el i7-12650H, CPU 0,2,4,6,8) y `OMP_PROC_BIND=close`.
  Equivale a `--bind-to core` de MPI y evita núcleos E y hyperthreading.
- Mismo `n` (2,1 × 10⁹), mismo protocolo (10 rondas intercaladas + calentamiento) y mismo formato
  de salida y de CSV, para reutilizar `analisis/analizar.py`.

### Scripts (`scripts/omp/`)
- `00_preparar_fedora.sh`: turbo apagado, perfil `performance`, `intel_lpmd` pausado, elección de
  núcleos (`lugares.txt`); `--restaurar`.
- `01_compilar_omp.sh` (`flags_omp.sh`: `-O2 -std=c++11 -fopenmp`), `entorno_omp.sh` (única forma de
  lanzar una corrida), `02_verificar_omp.sh` (4 chequeos; el 3 comprueba que cada hilo está en su
  núcleo y no comparte núcleo), `03_calibrar_omp.sh`, `04_benchmark_omp.sh` (derivado de
  `scripts/04_benchmark.sh`; salida en `resultados/omp/`).
- Probado en la Mac solo en modo serial (sin libomp): compila sin avisos y da la misma área que la
  versión MPI. **Pendiente probar con hilos reales en el Fedora.**

## 2026-09-27 — Fase 3: análisis y figuras

### Scripts
- `analisis/analizar.py` (Python puro, sin dependencias): filtra el calentamiento, verifica
  integridad y calcula media, mediana, desviación y CV por configuración; S(P) y E(P) sobre
  medias (y sobre medianas como control); métrica de Karp–Flatt; ajuste de Amdahl
  T(P) = a + b/P por mínimos cuadrados sobre las 100 corridas. Salida en `analisis/salida/`
  (`estadisticos.csv`, `speedup.csv`, `amdahl.csv`, `resumen.md`).
- `analisis/graficar.py` (matplotlib, en `.venv` fuera de Git; `analisis/requirements.txt`):
  reutiliza los cálculos de `analizar.py` y genera 5 figuras en PNG (300 ppp) y PDF en
  `analisis/figuras/`. Pacheco = azul/círculo, cíclica = naranja/cuadrado en todas; paleta
  validada para daltonismo. Decimales con coma.

- **Figuras reorganizadas para la sustentación (2026-09-28).** Juego principal:
  `fig1_tablas` (tablas de las dos propuestas en una imagen: promedio, mediana, desviación y
  speedup), `fig2_tiempo` (T contra P), `fig3_speedup`, `fig4_amdahl`, `fig5_administracion`
  (% del total que va en arrancar/cerrar MPI; reemplaza las barras apiladas, donde la parte
  de administración de la cíclica no se veía). Eficiencia y arranque por ronda pasan a
  `analisis/figuras/respaldo/`; su contenido queda como notas bajo las tablas.
- Notación del curso: Ts = promedio con P = 1, Tp = promedio medido con P nodos,
  Speedup = Ts / Tp (idéntico a T(1)/T(P)). Pendiente de confirmar con el profesor: la
  indicación de dividir Tp entre P haría Speedup = P·Ts/Tp (ideal P², 25 con 5 nodos), por
  lo que no se aplicó.

### Resultados clave
- S_cómputo(5): pacheco 4,995, cíclica 4,990 (medias). E_cómputo ≥ 0,998 en todo P.
- S_total(5): pacheco 4,618, cíclica 4,767. La diferencia la explica el coste fijo de
  administración (~0,57 s), que pesa 9,9 % del total en pacheco P=5 y 5,4 % en cíclica.
- Amdahl sobre `t_total`: a = 0,529 s / 0,614 s (serial), R² ≥ 0,99995.
- Razón cíclica/pacheco en cómputo: 1,94 constante en todo P (estructural: 2n vs n + P
  evaluaciones).

## 2026-09-25 — Montaje del clúster físico (5 × HP ProDesk 405 G6)

### Contexto
Se pasa del clúster virtual (5 VMs sobre un host Fedora) a 5 computadores físicos idénticos
en un switch aislado. Hardware verificado en los 5: HP ProDesk 405 G6 SFF, BIOS
S15 02.22.00, AMD Ryzen 7 PRO 4750G (8 núcleos / 16 hilos), 1 × 16 GB DDR4-3200
(canal simple). La USB resultó ser **PelicanHPC v6 (Debian 13, Open MPI 5.0.7, GCC 14.2)**,
no v4.1.

Red: maestro `pel1` = 10.11.12.1, esclavos `pel2`–`pel5` = 10.11.12.2–.5 por PXE. Portátil de
control con IP fija 10.11.12.250 sin puerta de enlace (fuera del pool DHCP `.2–.5`).

### Experimento
- **`--bind-to core` explícito** en 00b, 02, 03 y 04. Open MPI 5 ata un rank a un núcleo si
  `np ≤ 2`, pero al paquete completo (16 hilos) si `np > 2` (comprobado con
  `--report-bindings`). Sin fijarlo, P=1–2 y P=3–5 corrían con reglas de afinidad distintas,
  lo que contamina T(1)/T(P). Ahora cada rank queda en `core:0` de su máquina para todo P.
- **Turbo desactivado en AMD.** `00_preparar_nodos.sh` solo manejaba `intel_pstate/no_turbo`.
  Se añadió `/sys/devices/system/cpu/cpufreq/boost` (0 = apagado), también en `--restaurar`.
  Verificado: `boost=0`, frecuencia máxima 3,6 GHz (base) en los 5 nodos.
- **Modo de energía como variable controlada.** Nuevo `05_modo_energia.sh`, que fija y
  verifica `energy_performance_preference` en todos los núcleos de los 5 nodos. Medición
  principal en `performance`; `balance_performance` queda como comparación opcional si sobra
  tiempo, con diseño ABBA para no confundir el modo con la deriva temporal.
- **Se mantiene 1 proceso MPI por nodo** (`slots=1`, `--map-by node`). El programa es MPI puro
  sin hilos; usar los 16 hilos lógicos (8 físicos con SMT) mezclaría comunicación intra-nodo
  con la de red y cambiaría la pregunta del experimento.

### Scripts
- Scripts 02, 03 y 04: se adoptan las versiones que ya estaban en el maestro (más nuevas que
  las locales). Detectan la versión de Open MPI y usan `--map-by node` en ≥ 1.7 (`-bynode` en
  ≤ 1.6). Nota: en Open MPI 5.0.7 `-bynode` también funciona; el cambio es por ser la forma
  estándar. Versiones previas en `scripts/obsoleto/pre-mapby/`.
- `02_verificar.sh`: el chequeo de carga usa `pgrep` en cada nodo en vez de `/proc/loadavg`
  (venía en la versión del maestro); se corrigió un mensaje que decía `-bynode` fijo.
- `00_preparar_nodos.sh` y `00b_linea_base.sh` copiados al maestro (faltaban).
- `00b_linea_base.sh`: usa un hostfile temporal de una línea por máquina en vez de
  `-host <IP>`. Con Open MPI 5, `-host 10.11.12.1` no reconoce al maestro como nodo local y
  falla con "not enough slots", así que el maestro salía `SIN DATOS`.
- `02_verificar.sh`, chequeo 3: **falso positivo corregido.** Usaba `pgrep -c -f trap_ciclica`,
  que también cuenta el propio comando remoto que contiene ese texto; un nodo ocioso daba 1 y
  salía "trabajando", así que el chequeo pasaba siempre. Ahora usa `pgrep -x` (nombre exacto
  del proceso). La primera ejecución se conserva como
  `resultados/verificacion_02_chequeo3-falso-positivo.txt` y el 02 se repitió completo.
- Maestro: se liberó una concesión DHCP obsoleta (MAC `a0:36:bc:6e:a3:c4`) que ocupaba uno de
  los 4 puestos del pool; se ejecutó `pelican_restart_hpc` para regenerar `bhosts`.

### Docs
- `04_benchmark.sh`: la cabecera ya no pide revisar el "host Fedora" ni vCPU ancladas; el
  mensaje final indica copiar el CSV con `scp user@10.11.12.1:…` o a una USB (antes apuntaba
  a la VM 192.168.50.114). Se aclara que `/tmp` del maestro también vive en RAM.
- `04_benchmark.sh`: el recordatorio final pedía `scripts/host/00_preparar_host.sh --restaurar`
  en el host Fedora; ahora indica `00_preparar_nodos.sh --restaurar` al terminar todas las
  sesiones. Cambio solo de texto, hecho entre la sesión 1 y la 2 (no afecta a la medición).
- `flags.sh`: el comentario refleja GCC 14.2; `-O2 -std=c++11` se mantienen sin cambios.

### Mediciones
- **Sesión `perf_s1`** (rondas 1–5, modo `performance`, 27 min 10 s): 50 corridas válidas +
  10 de calentamiento, error relativo máximo 2,06e-12. Speedup de cómputo con P=5: pacheco
  4,995, cíclica 4,981. Speedup total (incluye administración MPI): 4,617 y 4,760.
- Observado para el análisis: el `t_admin` de pacheco P=1 sube de 0,51 s (ronda 1) a
  0,70–0,81 s (rondas 2–5). Es la primera corrida de cada ronda, justo después de la pausa
  de 60 s; el resto de configuraciones queda en ~0,55 s. Afecta a `t_total`, no a
  `t_computo`. Hipótesis (sin confirmar): arranque en frío de `mpirun` tras la pausa.
- Pico aislado: cíclica P=5 ronda 5, cómputo 10,33 s frente a ~10,16 s en las demás rondas.
- **Sesión `perf_s2`** (rondas 6–10, 27 min 10 s). **Benchmark en `performance` completo:**
  100 corridas válidas + 20 de calentamiento, sin fallos, error relativo máximo 2,06e-12.
  Copia íntegra en la Mac (md5 `8b5179eb…`) como `resultados/mediciones_performance_completo.csv`.
  Medianas, P=5: S_cómputo pacheco 4,995 / cíclica 4,999; S_total 4,623 / 4,773.
- El efecto de `t_admin` en pacheco P=1 se **repite**: 0,49–0,52 s en la primera ronda de cada
  sesión (1 y 6, que siguen al calentamiento) y 0,70–0,81 s en las rondas que siguen a la
  pausa de 60 s. Esto apoya la hipótesis del arranque en frío tras la pausa. Infla el T(1)
  total de pacheco y, con ello, su S_total (con admin ≈ 0,5 s, S_total(5) ≈ 4,58).
- El pico de cíclica P=5 ronda 5 no se repitió en la sesión 2: fue el único valor > 1 % sobre
  la mediana en las 100 corridas.

### Cierre
- **Decisión:** el informe usa solo el modo `performance`. La comparación con
  `balance_performance` no se hace.
- Turbo reactivado en los 5 nodos (`00_preparar_nodos.sh --restaurar`, `boost=1`, 4,45 GHz).
- Copia completa de `~/resultados` y `~/scripts` del maestro en `resultados/maestro-final/`
  antes de apagar (PelicanHPC vive en RAM).

### Repositorio
- Se crea el repositorio Git local (sin remoto) y este changelog. El primer commit es el
  estado del proyecto al empezar a versionar e incluye los cambios de ese mismo día hechos
  antes de crearlo.
