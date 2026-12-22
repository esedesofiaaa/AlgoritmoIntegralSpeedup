# Notas para el borrador de la sustentación

Apuntes que se van decidiendo antes de redactar el borrador. No es el borrador.

## Pregunta prevista: ¿el speedup contempla el tiempo de cada nodo?

**Duda planteada (2026-09-28):** la fórmula Speedup = Ts / Tp no está mal, pero parece no
contemplar todos los tiempos absolutos medidos: al dividir una sola vez por el número de
nodos se estaría suponiendo que todos los nodos cumplieron el mismo estándar de tiempo. La
alternativa sería medir el tiempo de cada nodo y sacar la media, lo que depende de si se
midió la velocidad y el tiempo de cada nodo.

**Respuesta, con lo que se midió:**

1. **Tp ya depende de los 5 nodos, no supone que sean iguales.** Tp no se calcula dividiendo:
   es el tiempo de reloj medido de la corrida completa. La marca M3 se toma en el maestro
   *después* de `MPI_Reduce`, y el Reduce no termina hasta que el último nodo entrega su
   suma parcial. Por eso Tp es el tiempo del nodo **más lento**: si uno tardara más, Tp
   subiría y el speedup bajaría. (`src/trap_pacheco.cpp`, líneas 169–180.)
2. **Sí se midió cada nodo por separado**, antes del benchmark (`00b_linea_base.sh`): cada
   máquina sola con P = 1, 3 corridas. Promedios de 26,153 a 26,286 s; factor de
   heterogeneidad 1,005 (< 1,05 = equivalentes). Tabla: `analisis/figuras/fig0c_linea_base.png`.
   Eso justifica tratar los 5 nodos como iguales.
3. **Lo que NO se midió:** el tiempo de cada nodo *dentro* de una corrida paralela (solo el
   maestro toma marcas). Es una limitación que se puede declarar; el chequeo 3 de
   `02_verificar.sh` sí confirmó que los 5 nodos trabajan en cada corrida (1 proceso por nodo).

## Fórmula

- Ts = promedio de las 10 corridas con P = 1. Tp = promedio medido con P nodos.
  Speedup = Ts / Tp.
- Pendiente con el profesor: si Tp se dividiera además entre P, con 5 nodos el speedup sería
  ≈ 25 (ideal P²). Pregunta sugerida: "con 5 nodos, ¿el speedup esperado es 5 o 25?".
