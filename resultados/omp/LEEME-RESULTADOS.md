# Experimento OpenMP — resultados (12 de octubre de 2026)

Mismos dos algoritmos del experimento MPI (regla del trapecio compuesta, descomposición por
bloques de Pacheco y descomposición cíclica), ahora con hilos OpenMP en un solo computador.

## Resultado en una línea

Las dos propuestas escalan casi linealmente y de forma equivalente: con 5 hilos el speedup de
cómputo es **4,970 (bloques)** y **4,978 (cíclica)**, con eficiencia del 99,4 % y 99,6 %.

## Tabla de resultados

100 corridas válidas (2 propuestas × 5 valores de P × 10 rondas), 0 fallidas, 0 fuera de
tolerancia numérica. Tiempos de cómputo en segundos (media de 10 rondas).

| Propuesta | P | T cómputo | Desv. est. | CV | Speedup | Eficiencia | Speedup total |
|---|---|---|---|---|---|---|---|
| Bloques | 1 | 26,265 | 0,026 | 0,10 % | 1,000 | 100,0 % | 1,000 |
| Bloques | 2 | 13,142 | 0,033 | 0,25 % | 1,999 | 99,9 % | 1,998 |
| Bloques | 3 | 8,797 | 0,077 | 0,88 % | 2,986 | 99,5 % | 2,984 |
| Bloques | 4 | 6,586 | 0,035 | 0,52 % | 3,988 | 99,7 % | 3,985 |
| Bloques | 5 | 5,284 | 0,038 | 0,72 % | 4,970 | 99,4 % | 4,965 |
| Cíclica | 1 | 49,992 | 0,103 | 0,21 % | 1,000 | 100,0 % | 1,000 |
| Cíclica | 2 | 25,051 | 0,151 | 0,60 % | 1,996 | 99,8 % | 1,995 |
| Cíclica | 3 | 16,692 | 0,083 | 0,50 % | 2,995 | 99,8 % | 2,994 |
| Cíclica | 4 | 12,507 | 0,066 | 0,53 % | 3,997 | 99,9 % | 3,996 |
| Cíclica | 5 | 10,043 | 0,051 | 0,51 % | 4,978 | 99,6 % | 4,975 |

- **Speedup** = T(1)/T(P) sobre el tiempo de cómputo (ventana M2–M3, dentro del programa).
- **Speedup total** = lo mismo sobre el tiempo total (M1–M4, incluye lanzar el proceso).
  Casi coinciden porque el tiempo de administración es de unos 6 ms por corrida.
- **CV** = desviación estándar / media. Las desviaciones son muestrales (n−1).

## Observaciones para el documento

1. **La cíclica tarda 1,90 veces más que bloques con cualquier P** (49,99 s frente a 26,26 s
   con un hilo). Es el coste del algoritmo, no del paralelismo: evalúa `f` 2n veces (los dos
   lados de cada trapecio) frente a n+P de bloques. En MPI la razón fue 1,94.
2. **El patrón de reparto no afecta al escalado.** La diferencia de speedup entre las dos
   propuestas con 5 hilos (4,970 frente a 4,978) es menor que la variación entre rondas.
3. **Comparación con MPI** (5 nodos): speedup de cómputo 4,995 (bloques) y 4,990 (cíclica).
   OpenMP queda entre un 0,2 % y un 0,5 % por debajo.
4. **El tiempo de administración es despreciable** (≈ 6 ms), frente a los ≈ 0,5–0,6 s de
   arranque de MPI: crear hilos cuesta mucho menos que lanzar procesos en 5 máquinas.
5. **El área es correcta en las 120 ejecuciones**: error relativo máximo 2,1·10⁻¹², con
   tolerancia de 10⁻¹⁰. P=1 y P=5 dan el mismo resultado.

## Cómo se midió

| | |
|---|---|
| Equipo | ASUS TUF Dash F15, Intel Core i7-12650H (6 núcleos P + 4 núcleos E), 16 GB |
| Sistema | Fedora 44, kernel 7.2.9 |
| Compilador | g++ (GCC) 16.2.1, `-O2 -std=c++11 -Wall -Wextra -fopenmp` |
| OpenMP | libgomp de GCC 16 (`_OPENMP = 202111`, es decir, OpenMP 5.2) |
| Problema | ∫₀¹⁰⁰⁰⁰ x·sin²(x) dx, n = 2.100.000.000 trapecios |
| Hilos | P = 1 a 5, con `OMP_NUM_THREADS`, `OMP_DYNAMIC=false` |
| Afinidad | `OMP_PLACES={0},{2},{4},{6},{8}`, `OMP_PROC_BIND=close`: un hilo por núcleo físico P, sin compartir núcleo (sin hyperthreading) ni usar núcleos E |
| Frecuencia | turbo desactivado y gobernador `performance`: 2300 MHz fijos, registrados cada 2 s durante toda la medición (`logs/frecuencias.csv`) |
| Lectura de `frecuencias.csv` | dentro de las corridas, los núcleos activos marcan entre 2274 y 2300 MHz (mediana 2300); los valores menores del archivo son de las pausas entre corridas, con los núcleos en reposo |
| Otros | portátil enchufado, máquinas virtuales apagadas, `intel_lpmd` detenido |
| Protocolo | 10 rondas intercaladas (en cada ronda, las 10 configuraciones una vez), en dos sesiones de 5; una ronda de calentamiento descartada al inicio de cada sesión; 5 s entre corridas y 60 s entre rondas |
| Verificación previa | reparto sin huecos ni repetidos, área correcta en las 10 configuraciones, cada hilo en su núcleo, relojes concordantes (`logs/02_verificar.txt`) |
| Fecha | 12 de octubre de 2026, 15:57–16:59 |

Nota sobre la versión de OpenMP: las fuentes citan la especificación 6.0 como referencia, pero
GCC 16 implementa la 5.2. No afecta: solo se usan `parallel`, `single`, `critical`,
`reduction`, `omp_get_wtime` y las variables de afinidad, que no cambian entre versiones.

## Qué hay en este paquete

| Carpeta / archivo | Contenido |
|---|---|
| `LEEME-RESULTADOS.md` | este resumen |
| `analisis/resumen.csv` | la tabla de arriba con todas las columnas (media, mediana, desviación, mínimo, máximo, speedups) |
| `analisis/speedup.png`, `eficiencia.png`, `tiempos.png` | gráficas listas para las diapositivas |
| `resultados/omp/mediciones_omp.csv` | **las mediciones crudas**: 120 filas (100 válidas + 20 de calentamiento, columna `es_calentamiento`), con las cuatro marcas de tiempo, área y error de cada corrida |
| `resultados/omp/mediciones_omp_omp_s1.csv`, `_s2.csv` | copias de seguridad por sesión |
| `src/omp/` | las dos fuentes: `trap_pacheco_omp.cpp` y `trap_ciclica_omp.cpp` |
| `scripts/omp/` | preparación del equipo (00), compilación (01), verificación (02), calibración (03), benchmark (04) y `correr_todo.sh`, que los encadena y muestra la tabla en vivo |
| `logs/` | la salida de cada paso y `frecuencias.csv` |
| `MANUAL-OPENMP-FEDORA.md` | el manual del procedimiento paso a paso |

La cabecera del CSV es la misma que la del experimento MPI, así que `analisis/analizar.py`
sirve sin cambios. La columna `t_mpiwtime` guarda aquí `omp_get_wtime()`.
