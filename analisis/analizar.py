#!/usr/bin/env python3
# =============================================================================
#  analizar.py - FASE 3: analisis del benchmark (sin librerias externas)
#
#  Lee resultados/mediciones.csv, descarta el calentamiento y produce:
#    analisis/salida/estadisticos.csv   media, mediana, desviacion, CV, min, max
#    analisis/salida/speedup.csv        S(P) y E(P) sobre medias y sobre medianas
#    analisis/salida/amdahl.csv         ajuste T(P) = a + b/P por minimos cuadrados
#    analisis/salida/resumen.md         todo lo anterior, legible, para el informe
#
#  DECISIONES
#  ----------
#  * Dos metricas de tiempo, siempre por separado (FASE-2 §7):
#      t_computo = M3-M2  el algoritmo (tras Barrier, hasta el Reduce)
#      t_total   = M4-M1  lo que espera el usuario (incluye mpirun, SSH, Init)
#    La brecha entre ambas es en si misma un resultado: el coste fijo de
#    desplegar el trabajo.
#  * S(P) y E(P) sobre MEDIAS, como fija el protocolo. Se repiten sobre
#    MEDIANAS como control de robustez: si difieren, hay un atipico que pesa.
#  * Amdahl se ajusta con TODAS las corridas (10 por P), no con las medias,
#    para que el R^2 refleje la dispersion real. Con igual numero de corridas
#    por P, a y b salen identicos a ajustar las medias.
#    Sustitucion u = 1/P -> T = a + b*u, lineal en los parametros:
#        b = sum((u-u_)(T-T_)) / sum((u-u_)^2)      a = T_ - b*u_
#    Fraccion serial f = a/(a+b)        Speedup limite S_inf = (a+b)/a
#  * Metrica de Karp-Flatt: e(P) = (1/S - 1/P) / (1 - 1/P). Es la fraccion
#    serial EXPERIMENTAL en cada P. Si e crece con P, la perdida no es solo
#    serial fija (Amdahl): hay un coste que aumenta con el numero de nodos.
#
#  Uso:  python3 analisis/analizar.py [ruta/al/mediciones.csv]
# =============================================================================
import csv
import math
import os
import statistics as st
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CSV_IN = sys.argv[1] if len(sys.argv) > 1 else os.path.join(RAIZ, "resultados", "mediciones.csv")
SALIDA = os.path.join(RAIZ, "analisis", "salida")
PROPUESTAS = ["pacheco", "ciclica"]
METRICAS = ["t_computo", "t_total", "t_admin"]
TOL_ERROR = 1e-10


def cargar(ruta):
    with open(ruta, newline="") as f:
        filas = list(csv.DictReader(f))
    validas = [r for r in filas if r["es_calentamiento"] == "0"]
    return filas, validas


def describir(xs):
    m = st.mean(xs)
    sd = st.stdev(xs) if len(xs) > 1 else 0.0
    return {
        "n": len(xs), "media": m, "mediana": st.median(xs), "desv": sd,
        "cv_pct": 100 * sd / m if m else 0.0, "min": min(xs), "max": max(xs),
    }


def ajustar_amdahl(ps, ts):
    us = [1.0 / p for p in ps]
    u_, t_ = st.mean(us), st.mean(ts)
    sxy = sum((u - u_) * (t - t_) for u, t in zip(us, ts))
    sxx = sum((u - u_) ** 2 for u in us)
    b = sxy / sxx
    a = t_ - b * u_
    ss_res = sum((t - (a + b * u)) ** 2 for u, t in zip(us, ts))
    ss_tot = sum((t - t_) ** 2 for t in ts)
    return {
        "a": a, "b": b, "r2": 1 - ss_res / ss_tot,
        "f_serial": a / (a + b), "s_inf": (a + b) / a if a > 0 else math.inf,
    }


def karp_flatt(s, p):
    return (1 / s - 1 / p) / (1 - 1 / p) if p > 1 else float("nan")


def main():
    filas, validas = cargar(CSV_IN)
    os.makedirs(SALIDA, exist_ok=True)

    # --------------------------------------------------------- integridad
    malas = [r for r in validas if not r["area"] or float(r["error_rel"]) > TOL_ERROR]
    rondas = sorted({int(r["ronda"]) for r in validas})
    sesiones = sorted({r["sesion"] for r in validas})

    # ------------------------------------------------- estadisticos por celda
    grupos = {}
    for r in validas:
        grupos.setdefault((r["propuesta"], int(r["P"])), []).append(r)
    pes = sorted({p for _, p in grupos})

    est = {}
    for (prop, p), rs in grupos.items():
        for met in METRICAS:
            est[(prop, p, met)] = describir([float(r[met]) for r in rs])

    with open(os.path.join(SALIDA, "estadisticos.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["propuesta", "P", "metrica", "n", "media", "mediana", "desv", "cv_pct", "min", "max"])
        for prop in PROPUESTAS:
            for p in pes:
                for met in METRICAS:
                    d = est[(prop, p, met)]
                    w.writerow([prop, p, met, d["n"]] + [f"{d[k]:.6f}" for k in
                               ("media", "mediana", "desv", "cv_pct", "min", "max")])

    # ------------------------------------------------------ speedup y eficiencia
    sp = {}
    for prop in PROPUESTAS:
        for met in ("t_computo", "t_total"):
            for base in ("media", "mediana"):
                t1 = est[(prop, 1, met)][base]
                for p in pes:
                    s = t1 / est[(prop, p, met)][base]
                    sp[(prop, met, base, p)] = {"S": s, "E": s / p, "kf": karp_flatt(s, p)}

    with open(os.path.join(SALIDA, "speedup.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["propuesta", "metrica", "sobre", "P", "S", "E", "karp_flatt"])
        for (prop, met, base, p), v in sp.items():
            w.writerow([prop, met, base, p, f"{v['S']:.6f}", f"{v['E']:.6f}",
                        "" if math.isnan(v["kf"]) else f"{v['kf']:.6e}"])

    # ------------------------------------------------------------------ Amdahl
    am = {}
    for prop in PROPUESTAS:
        for met in ("t_computo", "t_total"):
            rs = [r for r in validas if r["propuesta"] == prop]
            am[(prop, met)] = ajustar_amdahl([int(r["P"]) for r in rs], [float(r[met]) for r in rs])

    with open(os.path.join(SALIDA, "amdahl.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["propuesta", "metrica", "a_serial_s", "b_paralelo_s", "r2", "fraccion_serial", "S_infinito"])
        for (prop, met), v in am.items():
            w.writerow([prop, met, f"{v['a']:.6f}", f"{v['b']:.6f}", f"{v['r2']:.8f}",
                        f"{v['f_serial']:.6e}", f"{v['s_inf']:.2f}"])

    # --------------------------------------- efecto de la pausa en pacheco P=1
    adm_p1 = sorted(((int(r["ronda"]), float(r["t_admin"])) for r in grupos[("pacheco", 1)]))
    primeras = {min(int(r["ronda"]) for r in validas if r["sesion"] == s) for s in sesiones}
    adm_tras_cal = [a for rd, a in adm_p1 if rd in primeras]
    adm_tras_pausa = [a for rd, a in adm_p1 if rd not in primeras]
    adm_resto = [float(r["t_admin"]) for (prop, p), rs in grupos.items()
                 if not (prop == "pacheco" and p == 1) for r in rs]

    # -------------------------------------------------------------- resumen.md
    L = []
    L.append("# Resultados del benchmark — clúster físico (modo performance)\n")
    L.append(f"Fuente: `{os.path.relpath(CSV_IN, RAIZ)}` · generado por `analisis/analizar.py`\n")
    L.append("## Integridad de los datos\n")
    L.append(f"- Filas totales: {len(filas)} · calentamiento descartado: {len(filas) - len(validas)} · "
             f"**válidas: {len(validas)}**")
    L.append(f"- Sesiones: {', '.join(sesiones)} · rondas: {rondas[0]}–{rondas[-1]}")
    L.append(f"- Corridas por configuración: {sorted({len(v) for v in grupos.values()})}")
    L.append(f"- Error relativo máximo: {max(float(r['error_rel']) for r in validas):.3e} "
             f"(tolerancia {TOL_ERROR:g}) · corridas fuera de tolerancia: **{len(malas)}**\n")

    for met, titulo in (("t_computo", "Tiempo de cómputo (M3 − M2)"), ("t_total", "Tiempo total (M4 − M1)")):
        L.append(f"## {titulo}\n")
        L.append("| Propuesta | P | Media (s) | Mediana (s) | Desv. (s) | CV % | S (media) | E (media) | S (mediana) | Karp–Flatt |")
        L.append("|---|---|---|---|---|---|---|---|---|---|")
        for prop in PROPUESTAS:
            for p in pes:
                d = est[(prop, p, met)]
                a = sp[(prop, met, "media", p)]
                m = sp[(prop, met, "mediana", p)]
                kf = "—" if math.isnan(a["kf"]) else f"{a['kf']:.2e}"
                L.append(f"| {prop} | {p} | {d['media']:.3f} | {d['mediana']:.3f} | {d['desv']:.3f} | "
                         f"{d['cv_pct']:.2f} | {a['S']:.3f} | {a['E']:.3f} | {m['S']:.3f} | {kf} |")
        L.append("")

    L.append("## Ajuste de Amdahl: T(P) = a + b/P (mínimos cuadrados, todas las corridas)\n")
    L.append("| Propuesta | Métrica | a: serial (s) | b: paralelizable (s) | R² | Fracción serial | S∞ |")
    L.append("|---|---|---|---|---|---|---|")
    for (prop, met), v in am.items():
        L.append(f"| {prop} | {met} | {v['a']:.4f} | {v['b']:.3f} | {v['r2']:.6f} | "
                 f"{v['f_serial']:.2e} | {v['s_inf']:.1f} |")
    L.append("")

    L.append("## Comparación entre propuestas (cíclica / pacheco, medias de cómputo)\n")
    L.append("| P | " + " | ".join(str(p) for p in pes) + " |")
    L.append("|---|" + "---|" * len(pes))
    L.append("| razón | " + " | ".join(
        f"{est[('ciclica', p, 't_computo')]['media'] / est[('pacheco', p, 't_computo')]['media']:.3f}"
        for p in pes) + " |")
    L.append("\nSe espera ≈ 2: la cíclica evalúa f unas 2n veces y pacheco n + P.\n")

    L.append("## Tiempo de administración de pacheco P=1 y la pausa entre rondas\n")
    L.append(f"- Primera ronda de cada sesión (tras el calentamiento): "
             f"{', '.join(f'{a:.3f}' for a in adm_tras_cal)} s")
    L.append(f"- Rondas tras la pausa de 60 s: mediana {st.median(adm_tras_pausa):.3f} s "
             f"(rango {min(adm_tras_pausa):.3f}–{max(adm_tras_pausa):.3f})")
    L.append(f"- Resto de configuraciones: mediana {st.median(adm_resto):.3f} s")
    t1_corr = est[("pacheco", 1, "t_computo")]["media"] + st.median(adm_resto)
    s5_corr = t1_corr / est[("pacheco", 5, "t_total")]["media"]
    L.append(f"- Sensibilidad: con un t_admin de P=1 igual al del resto, "
             f"S_total(5) de pacheco sería ≈ {s5_corr:.3f} en vez de "
             f"{sp[('pacheco', 't_total', 'media', 5)]['S']:.3f}.\n")

    with open(os.path.join(SALIDA, "resumen.md"), "w") as f:
        f.write("\n".join(L) + "\n")
    print("\n".join(L))


if __name__ == "__main__":
    main()
