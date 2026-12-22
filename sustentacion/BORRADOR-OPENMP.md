# Borrador de la sustentación — Experimento OpenMP

**Qué es este documento.** El borrador que acompaña a
`sustentacion/diapositivas-OpenMP-RaulLozano_SofiaSantis.pptx`. Cada sección corresponde a una
diapositiva, **en el mismo orden y con el mismo número**. Orden: el algoritmo, la corrida OpenMP, la
comparación con el experimento MPI (`BORRADOR-SUSTENTACION.md`) y las conclusiones con su
fundamento.

Datos: `resultados/omp/mediciones_omp.csv` (100 corridas válidas + 20 de calentamiento, medidas
por Raul el 12-oct-2026 en el portátil Fedora). Figuras: `analisis/graficar_omp.py`.
Notación: P = número de hilos; Ts = promedio con P = 1; Tp = promedio medido con P hilos;
Speedup = Ts / Tp.

---


### Diapositiva 1 · Portada

**Qué decir:** "Repetimos el experimento con OpenMP: el mismo cálculo y los mismos dos
algoritmos, ahora repartidos entre hilos de un solo computador. Primero mostramos la corrida
OpenMP y después la comparamos con la de MPI en el clúster."

---

## Parte I — El algoritmo

### Diapositiva 2 · El problema: la regla del trapecio

**En la diapositiva:** `fig_integral`.

**Qué decir:** se calcula el área bajo f(x) = x · sin²(x) en [0, 10 000]. La regla del trapecio
divide el intervalo en n trapecios de ancho h y suma sus áreas; con n = 2,1 × 10⁹ cada
oscilación de la curva lleva unos 660 000 trapecios y el error relativo es de 2 × 10⁻¹². La
función tiene primitiva exacta, así que cada corrida se comprueba contra el valor real.

### Diapositiva 3 · Dos formas de repartir los trapecios entre hilos

**En la diapositiva:** `fig_evaluaciones_hilos` (6 trapecios, 2 hilos).

**Qué decir:** en **bloques** (Pacheco) cada hilo recibe un tramo seguido; dentro del tramo,
el punto que comparten dos vecinos se calcula una vez: n + P evaluaciones de f. En la
**cíclica**, el hilo t toma los trapecios t, t+P, t+2P…; el vecino de cada trapecio está en
otro hilo, así que cada uno calcula sus dos lados: 2n evaluaciones. Las dos reparten la misma
cantidad de trapecios a cada hilo; lo que cambia es el trabajo total.

### Diapositiva 4 · Cómo se ejecuta una corrida OpenMP

**En la diapositiva:** `panel_flujo`.

**Qué decir:** (1) el hilo inicial lee n y crea P hilos que comparten la memoria; (2) cada hilo
calcula su parte según su número; (3) cada uno suma en una copia privada (`reduction`), así
que no hay carreras de datos; (4) al final de la región paralela se combinan las P sumas y se
verifica el área. El cronómetro (M2–M3) mide reparto, cálculo y suma; crear los hilos queda
fuera, igual que `MPI_Init` en MPI.

---

## Parte II — La corrida OpenMP

### Diapositiva 5 · De MPI a OpenMP: el mismo algoritmo, con hilos

**En la diapositiva:** `panel_migracion`: tabla MPI frente a OpenMP y esquema del código.

**Qué decir:** el docente pidió repetir el experimento con OpenMP. Los dos algoritmos se
conservan idénticos; solo cambian los procesos por hilos: `MPI_Comm_rank` pasa a
`omp_get_thread_num()`, `MPI_Reduce` a la cláusula `reduction`, y `--bind-to core` a
`OMP_PLACES` + `OMP_PROC_BIND`. Prueba de que es el mismo algoritmo: las 10 áreas salen bit a
bit iguales a las de MPI. OpenMP es de memoria compartida (especificación 6.0, §1.3), así que
corre en un solo computador.

**Si preguntan — ¿por qué no `#pragma omp for`?** En bloques cambiaría las evaluaciones de f de
n + P a n + 1, es decir, otro algoritmo. En la cíclica, `schedule(static,1)` sería equivalente;
se dejó el bucle explícito para que se lea igual que el de MPI.

**Si preguntan — ¿y OpenMP en el clúster?** Existe OMPC (Yviquel et al., 2022), una extensión
de investigación que lleva OpenMP a varios nodos usando MPI por debajo. No es estándar.

### Diapositiva 6 · Montaje: un portátil, cinco núcleos fijos

**En la diapositiva:** `panel_montaje`.

**Qué decir:** portátil ASUS TUF Dash F15 con Intel Core i7-12650H (6 núcleos P y 4 E), Fedora
44 y GCC 16.2 (que implementa OpenMP 5.2). Cada hilo, fijo en un núcleo P físico (CPU 0, 2, 4,
6, 8): ni núcleos E ni hyperthreading. Turbo apagado y gobernador fijo: 2,3 GHz, registrados
cada 2 s (mediana 2300 MHz, 99,8 % de las lecturas en cómputo ≥ 2274 MHz). Mismo protocolo que
MPI y la verificación previa pasó 4 de 4.

### Diapositiva 7 · Tiempos y speedup

**En la diapositiva:** `omp1_tablas`.

**Qué decir:** con 5 hilos, bloques baja de 26,265 s a 5,284 s (speedup 4,970) y la cíclica de
49,992 s a 10,043 s (4,978). La variación entre corridas no pasa del 0,88 %. El tiempo total
casi iguala al de cómputo: crear los hilos cuesta 5–6 ms.

### Diapositiva 8 · El tiempo baja al agregar hilos

**En la diapositiva:** `omp2_tiempo`. Misma lectura que en el experimento MPI; la cíclica sigue
arriba (razón 1,90 en todo P).

### Diapositiva 9 · Speedup casi ideal en cómputo y en total

**En la diapositiva:** `omp3_speedup`.

**Qué decir:** a diferencia de MPI, los paneles de cómputo y de total son casi iguales:
4,970 / 4,965 en bloques y 4,978 / 4,975 en la cíclica. Eficiencia del 99,4 % y 99,6 %.

---

## Parte III — Comparación con MPI

### Diapositiva 10 · MPI frente a OpenMP: el speedup total

**En la diapositiva:** `comp1_speedup`.

**Qué decir:** en cómputo las dos tecnologías escalan igual (OpenMP 4,970 / 4,978, MPI 4,995 /
4,990). Donde se separan es en el total: con 5, bloques da 4,965 en OpenMP y 4,618 en MPI.

**Si preguntan — ¿por qué OpenMP queda un poco por debajo en cómputo?** Probablemente por el
hardware: los 5 hilos comparten un chip (caché, memoria y energía), y el techo medido en ese
portátil sin turbo fue 4,96 (19-sep). En MPI cada nodo tenía su propio procesador. Confianza
media-alta: no se midió por separado en esta sesión.

### Diapositiva 11 · Por qué OpenMP se acerca más al ideal

**En la diapositiva:** `comp2_arranque`.

**Qué decir:** arrancar una corrida MPI cuesta ~0,57 s (lanzar procesos por SSH en 5 máquinas);
en OpenMP, ~6 ms (crear hilos en una). Con P = 5 eso es el 9,9 % del tiempo total en bloques con
MPI y el 0,1 % con OpenMP. Es la parte serial de Amdahl: OpenMP casi no la tiene.

### Diapositiva 12 · Resumen de resultados

**En la diapositiva:** `panel_conclusiones`: tres cifras y tres conclusiones.

**Qué decir:** (1) el algoritmo escala igual con las dos tecnologías; (2) en el speedup total,
OpenMP queda casi en el ideal porque su arranque es ~100 veces más barato; (3) la cíclica sigue
costando ~1,9 veces más: el costo es del algoritmo, no de la tecnología.

**Cuidado al exponer:** son procesadores distintos (AMD Ryzen en el clúster, Intel en el
portátil). Se comparan speedups y eficiencias, no tiempos absolutos, aunque casualmente salgan
parecidos (26,3 s frente a 26,2 s).

---

## Parte IV — Conclusiones con fundamento

### Diapositiva 13 · Conclusión 1 · Escalabilidad

**Tesis:** OpenMP escala casi linealmente hasta 5 hilos, con las dos propuestas.

**Datos:** speedup de cómputo 4,970 (bloques) y 4,978 (cíclica); eficiencia ≥ 99,4 % en todo P;
CV ≤ 0,88 %; fracción serial del tiempo total 0,17 % (bloques).

**Fundamento:** el problema es casi perfectamente paralelo: cada trapecio es independiente y
solo hay una sincronización, la suma de P valores. Con Amdahl, S(P) = 1 / (f + (1 − f)/P) y
f = 0,17 %, sale S(5) ≈ 4,97, lo medido (ajuste sobre 100 corridas, R² ≥ 0,99996). La métrica
de Karp–Flatt queda entre 0,02 % y 0,24 % sin crecer con P: no hay un costo que aumente con los
hilos.

### Diapositiva 14 · Conclusión 2 · El costo de arrancar

**Tesis:** el arranque decide el speedup total; crear hilos es ~100 veces más barato que lanzar
procesos.

**Datos:** arranque 6 ms (OpenMP) frente a 0,57 s (MPI); parte serial de Amdahl 0,046 s frente
a 0,529 s (bloques); speedup total de bloques 4,97 frente a 4,62.

**Fundamento:** `mpirun` lanza un proceso por SSH en cada máquina y cada uno inicializa MPI; el
runtime de OpenMP crea hilos dentro del mismo proceso, que ya comparten la memoria (OpenMP 6.0,
§1.2 y §1.3). Esa parte no se reparte entre P (Amdahl): con 5 nodos era el 9,9 % del tiempo
total; con 5 hilos, el 0,1 %.

### Diapositiva 15 · Conclusión 3 · Cómputo: MPI frente a OpenMP

**Tesis:** en cómputo puro MPI quedó un poco más cerca del ideal; la diferencia es del
hardware, no de OpenMP.

**Datos:** MPI 4,995 / 4,990; OpenMP 4,970 / 4,978; techo del portátil con 5 hilos sin turbo
4,96 (19-sep); diferencia 0,3–0,5 %.

**Fundamento:** los 5 hilos comparten un chip (caché L3, controlador de memoria, presupuesto de
energía y temperatura); en MPI cada proceso tenía su procesador. Sin MPI ni OpenMP, ese portátil
ya daba 4,96 con 5 hilos: la diferencia medida es del mismo tamaño. Confianza media-alta: el
techo se midió en otra sesión.

### Diapositiva 16 · Conclusión 4 · El costo del algoritmo

**Tesis:** el costo de la cíclica es del algoritmo, no de la tecnología; bloques es la mejor
elección en las dos.

**Datos:** cíclica / bloques = 1,90 en OpenMP (igual en P = 1 a 5) y 1,94 en MPI; evaluaciones
2n frente a n + P.

**Fundamento:** la cíclica calcula cada trapecio completo porque su vecino es de otro hilo;
bloques reutiliza el punto compartido. Por eso la diferencia existe con un solo hilo y no
cambia con P. No llega a 2 porque el control del bucle se paga una vez por vuelta en las dos.

### Diapositiva 17 · Conclusión 5 · Cuándo usar cada tecnología

**Tesis:** OpenMP dentro de un computador, MPI entre computadores.

**Fundamento:** OpenMP es de memoria compartida (§1.3): sus hilos no cruzan de un equipo a otro;
su límite son los núcleos de la máquina (aquí 6 rápidos). MPI escala a varias máquinas, pagando
arranque y comunicación. En clústeres reales se combinan (programación híbrida: MPI entre
nodos, OpenMP dentro de cada uno). OMPC (Yviquel et al., 2022) intenta llevar OpenMP a varios
nodos, pero usa MPI por debajo.

### Diapositiva 18 · Limitaciones

1. Procesadores distintos (AMD en el clúster, Intel en el portátil): se comparan speedups, no
   tiempos absolutos.
2. Solo hasta 5 hilos; núcleos E e hyperthreading excluidos a propósito.
3. Frecuencia base fija: 99,8 % de las lecturas en cómputo ≥ 2274 MHz, mínimos de 2082 MHz.
4. n fijo (escalabilidad fuerte); no se midió escalabilidad débil.
5. El techo del hardware (4,96) es del 19-sep, no del 12-oct.
6. GCC 16 implementa OpenMP 5.2; las directivas usadas son iguales en la 6.0.
