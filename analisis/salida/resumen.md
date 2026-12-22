# Resultados del benchmark — clúster físico (modo performance)

Fuente: `resultados/mediciones.csv` · generado por `analisis/analizar.py`

## Integridad de los datos

- Filas totales: 120 · calentamiento descartado: 20 · **válidas: 100**
- Sesiones: perf_s1, perf_s2 · rondas: 1–10
- Corridas por configuración: [10]
- Error relativo máximo: 2.061e-12 (tolerancia 1e-10) · corridas fuera de tolerancia: **0**

## Tiempo de cómputo (M3 − M2)

| Propuesta | P | Media (s) | Mediana (s) | Desv. (s) | CV % | S (media) | E (media) | S (mediana) | Karp–Flatt |
|---|---|---|---|---|---|---|---|---|---|
| pacheco | 1 | 26.153 | 26.152 | 0.008 | 0.03 | 1.000 | 1.000 | 1.000 | — |
| pacheco | 2 | 13.079 | 13.079 | 0.003 | 0.02 | 2.000 | 1.000 | 2.000 | 2.19e-04 |
| pacheco | 3 | 8.723 | 8.724 | 0.002 | 0.03 | 2.998 | 0.999 | 2.998 | 3.39e-04 |
| pacheco | 4 | 6.547 | 6.544 | 0.009 | 0.14 | 3.995 | 0.999 | 3.997 | 4.24e-04 |
| pacheco | 5 | 5.236 | 5.236 | 0.001 | 0.02 | 4.995 | 0.999 | 4.995 | 2.69e-04 |
| ciclica | 1 | 50.776 | 50.774 | 0.022 | 0.04 | 1.000 | 1.000 | 1.000 | — |
| ciclica | 2 | 25.385 | 25.383 | 0.006 | 0.02 | 2.000 | 1.000 | 2.000 | -1.11e-04 |
| ciclica | 3 | 16.929 | 16.928 | 0.010 | 0.06 | 2.999 | 1.000 | 2.999 | 1.10e-04 |
| ciclica | 4 | 12.698 | 12.697 | 0.005 | 0.04 | 3.999 | 1.000 | 3.999 | 1.13e-04 |
| ciclica | 5 | 10.175 | 10.157 | 0.054 | 0.53 | 4.990 | 0.998 | 4.999 | 4.84e-04 |

## Tiempo total (M4 − M1)

| Propuesta | P | Media (s) | Mediana (s) | Desv. (s) | CV % | S (media) | E (media) | S (mediana) | Karp–Flatt |
|---|---|---|---|---|---|---|---|---|---|
| pacheco | 1 | 26.852 | 26.888 | 0.109 | 0.40 | 1.000 | 1.000 | 1.000 | — |
| pacheco | 2 | 13.633 | 13.636 | 0.011 | 0.08 | 1.970 | 0.985 | 1.972 | 1.54e-02 |
| pacheco | 3 | 9.293 | 9.292 | 0.007 | 0.08 | 2.889 | 0.963 | 2.894 | 1.92e-02 |
| pacheco | 4 | 7.114 | 7.115 | 0.012 | 0.16 | 3.775 | 0.944 | 3.779 | 1.99e-02 |
| pacheco | 5 | 5.815 | 5.817 | 0.016 | 0.27 | 4.618 | 0.924 | 4.623 | 2.07e-02 |
| ciclica | 1 | 51.276 | 51.274 | 0.018 | 0.03 | 1.000 | 1.000 | 1.000 | — |
| ciclica | 2 | 25.938 | 25.939 | 0.017 | 0.06 | 1.977 | 0.988 | 1.977 | 1.17e-02 |
| ciclica | 3 | 17.503 | 17.506 | 0.013 | 0.07 | 2.929 | 0.976 | 2.929 | 1.20e-02 |
| ciclica | 4 | 13.267 | 13.267 | 0.014 | 0.11 | 3.865 | 0.966 | 3.865 | 1.17e-02 |
| ciclica | 5 | 10.757 | 10.742 | 0.052 | 0.48 | 4.767 | 0.953 | 4.773 | 1.22e-02 |

## Ajuste de Amdahl: T(P) = a + b/P (mínimos cuadrados, todas las corridas)

| Propuesta | Métrica | a: serial (s) | b: paralelizable (s) | R² | Fracción serial | S∞ |
|---|---|---|---|---|---|---|
| pacheco | t_computo | 0.0086 | 26.144 | 0.999999 | 3.30e-04 | 3028.6 |
| pacheco | t_total | 0.5288 | 26.305 | 0.999950 | 1.97e-02 | 50.7 |
| ciclica | t_computo | 0.0120 | 50.760 | 0.999997 | 2.37e-04 | 4215.6 |
| ciclica | t_total | 0.6137 | 50.660 | 0.999997 | 1.20e-02 | 83.6 |

## Comparación entre propuestas (cíclica / pacheco, medias de cómputo)

| P | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| razón | 1.942 | 1.941 | 1.941 | 1.940 | 1.943 |

Se espera ≈ 2: la cíclica evalúa f unas 2n veces y pacheco n + P.

## Tiempo de administración de pacheco P=1 y la pausa entre rondas

- Primera ronda de cada sesión (tras el calentamiento): 0.515, 0.492 s
- Rondas tras la pausa de 60 s: mediana 0.743 s (rango 0.704–0.813)
- Resto de configuraciones: mediana 0.566 s
- Sensibilidad: con un t_admin de P=1 igual al del resto, S_total(5) de pacheco sería ≈ 4.595 en vez de 4.618.

