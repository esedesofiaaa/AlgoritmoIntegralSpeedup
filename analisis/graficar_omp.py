#!/usr/bin/env python3
# =============================================================================
#  graficar_omp.py - figuras del experimento OpenMP y de la comparacion con MPI
#
#  Reutiliza el estilo de graficar.py (colores, decimales con coma, guardado
#  en PNG 300 ppp + PDF) y los calculos de analizar.py, para que las figuras
#  de OpenMP se lean igual que las de MPI. Escribe en analisis/figuras/omp/.
#
#    omp1_tablas      Ts, Tp, mediana, desviacion y speedup por propuesta
#    omp2_tiempo      T(P) contra P hilos
#    omp3_speedup     Speedup = Ts / Tp contra el ideal
#    comp1_speedup    speedup total MPI (5 nodos) frente a OpenMP (5 hilos)
#    comp2_arranque   % del tiempo total que se va en arrancar: MPI frente a OpenMP
#
#  Uso:  .venv/bin/python analisis/graficar_omp.py
# =============================================================================
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import analizar as an          # noqa: E402
import graficar as g           # noqa: E402  (aplica el estilo al importarse)
from graficar import plt, FuncFormatter, MultipleLocator, coma, fmt, SERIE, Z  # noqa: E402

CSV_MPI = os.path.join(an.RAIZ, "resultados", "mediciones.csv")
CSV_OMP = os.path.join(an.RAIZ, "resultados", "omp", "mediciones_omp.csv")
SALIDA = os.path.join(an.RAIZ, "analisis", "figuras", "omp")
TEC = {"mpi": "MPI · 5 nodos", "omp": "OpenMP · 5 hilos"}


def eje_hilos(ax, pes, etiqueta="Número de hilos (P)"):
    ax.set_xticks(pes)
    ax.set_xlabel(etiqueta)
    ax.grid(axis="x", visible=False)


def estadisticos(ruta):
    _, validas = an.cargar(ruta)
    grupos = {}
    for r in validas:
        grupos.setdefault((r["propuesta"], int(r["P"])), []).append(r)
    pes = sorted({p for _, p in grupos})
    est = {(prop, p, met): an.describir([float(r[met]) for r in rs])
           for (prop, p), rs in grupos.items() for met in an.METRICAS}
    sp = {}
    for prop in an.PROPUESTAS:
        for met in ("t_computo", "t_total"):
            t1 = est[(prop, 1, met)]["media"]
            for p in pes:
                s = t1 / est[(prop, p, met)]["media"]
                sp[(prop, met, p)] = (s, s / p)
    return validas, pes, est, sp


def guardar(fig, nombre):
    g.guardar(fig, nombre, SALIDA)


# ------------------------------------------------------------------ OpenMP
def fig_tablas(pes, est, sp):
    COLS = [("P", None)] + [(c, m) for m in ("t_computo", "t_total")
                            for c in ("Promedio", "Mediana", "Desv. est.", "Speedup")]
    xs = [0.035] + [0.13 + i * 0.105 for i in range(8)]
    fig = plt.figure(figsize=(10.5, 6.5))
    ax = fig.add_axes([0, 0, 1, 1])
    ax.axis("off"); ax.set_xlim(0, 1); ax.set_ylim(0, 1)
    fila, y = 0.041, 0.965
    ax.text(0.02, y, "OpenMP: tiempos medidos por propuesta (10 corridas por fila)",
            fontsize=13, fontweight="bold", va="top")
    y -= 0.06
    for prop in an.PROPUESTAS:
        ax.add_patch(plt.Rectangle((0.02, y - 0.022), 0.006, 0.03, color=SERIE[prop]["color"], lw=0))
        ax.text(0.035, y, SERIE[prop]["nombre"], fontsize=11.5, fontweight="bold", va="center")
        y -= 0.045
        for gname, x0, x1 in (("Tiempo de cómputo (s)", xs[1], xs[4]), ("Tiempo total (s)", xs[5], xs[8])):
            ax.text((x0 + x1) / 2 + 0.04, y, gname, ha="center", va="center", fontsize=9.5,
                    color=g.TINTA_2, fontweight="bold")
            ax.plot([x0 - 0.035, x1 + 0.08], [y - 0.017, y - 0.017], color=g.REJILLA, lw=1)
        y -= fila
        for (nom, _m), x in zip(COLS, xs):
            ax.text(x + (0 if nom == "P" else 0.075), y, nom, ha="left" if nom == "P" else "right",
                    va="center", fontsize=9.5, color=g.TINTA_2)
        ax.plot([0.02, 0.98], [y - 0.018, y - 0.018], color=g.TINTA_3, lw=0.8)
        y -= fila
        for p in pes:
            vals = [str(p)]
            for met in ("t_computo", "t_total"):
                d = est[(prop, p, met)]
                vals += [coma(d["media"], dec=3), coma(d["mediana"], dec=3),
                         coma(d["desv"], dec=3), coma(sp[(prop, met, p)][0], dec=3)]
            for i, (v, x) in enumerate(zip(vals, xs)):
                ax.text(x + (0 if i == 0 else 0.075), y, v, ha="left" if i == 0 else "right",
                        va="center", fontsize=10, color=g.TINTA,
                        fontweight="bold" if COLS[i][0] == "Speedup" else "normal")
            ax.plot([0.02, 0.98], [y - 0.018, y - 0.018], color=g.REJILLA, lw=0.6)
            y -= fila
        y -= 0.03
    adm = [est[(k, p, "t_admin")]["media"] for k in an.PROPUESTAS for p in pes]
    notas = [
        "Ts = promedio con 1 hilo.   Tp = promedio medido con P hilos.   Speedup = Ts / Tp.",
        "Cómputo = la integral (M3 − M2).   Total = la corrida completa, incluido crear los hilos (M4 − M1).",
        f"Eficiencia con 5 hilos (cómputo): {coma(sp[('pacheco', 't_computo', 5)][1] * 100, dec=1)} % (bloques) y "
        f"{coma(sp[('ciclica', 't_computo', 5)][1] * 100, dec=1)} % (cíclica).   "
        f"Arranque por corrida: {coma(min(adm) * 1000, dec=0)}–{coma(max(adm) * 1000, dec=0)} ms.",
        "Portátil Fedora, Intel Core i7-12650H a 2,3 GHz fijos (sin turbo); un hilo por núcleo P (CPU 0, 2, 4, 6, 8).",
    ]
    for n_ in notas:
        ax.text(0.02, y, n_, fontsize=8.6, color=g.TINTA_2, va="center")
        y -= 0.031
    guardar(fig, "omp1_tablas")


def fig_tiempo(pes, est):
    fig, axs = plt.subplots(1, 2, figsize=(9, 4), sharey=True)
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye crear los hilos)")):
        for prop in an.PROPUESTAS:
            t = [est[(prop, p, met)]["media"] for p in pes]
            ax.plot(pes, t, color=SERIE[prop]["color"], marker=SERIE[prop]["marker"],
                    markersize=Z[prop][1], markeredgecolor=g.SUPERFICIE, markeredgewidth=1.2,
                    label=SERIE[prop]["nombre"], zorder=Z[prop][0])
            abajo = prop == "pacheco"
            ax.annotate(f"{coma(t[0], dec=1)} s", (pes[0], t[0]), xytext=(0, -11 if abajo else 9),
                        textcoords="offset points", ha="center", va="top" if abajo else "bottom",
                        fontsize=9, color=g.TINTA)
            ax.annotate(f"{coma(t[-1], dec=1)} s", (pes[-1], t[-1]),
                        xytext=(9, 0) if abajo else (0, 9), textcoords="offset points",
                        ha="left" if abajo else "center", va="center" if abajo else "bottom",
                        fontsize=9, color=g.TINTA)
        ax.set_title(titulo, loc="left")
        eje_hilos(ax, pes)
        ax.set_xlim(0.7, pes[-1] + 0.55)
        ax.set_ylim(0, 60)
        ax.yaxis.set_major_formatter(fmt(0))
    axs[0].set_ylabel("Tiempo promedio Tp (s)")
    axs[1].legend(loc="upper right")
    fig.suptitle("OpenMP: el tiempo baja al agregar hilos (promedios de 10 corridas)", x=0.07,
                 ha="left", fontsize=12, fontweight="bold")
    fig.tight_layout()
    guardar(fig, "omp2_tiempo")


def fig_speedup(pes, sp):
    fig, axs = plt.subplots(1, 2, figsize=(10, 4.4), sharey=True)
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye crear los hilos)")):
        ax.plot(pes, pes, ls="--", lw=1.5, color=g.NEUTRO, zorder=1)
        ax.text(pes[-1] - 0.35, pes[-1] - 0.05, "ideal = P", ha="right", va="bottom",
                color=g.TINTA_3, fontsize=8.5)
        for prop in an.PROPUESTAS:
            s = [sp[(prop, met, p)][0] for p in pes]
            ax.plot(pes, s, color=SERIE[prop]["color"], marker=SERIE[prop]["marker"],
                    markersize=Z[prop][1], markeredgecolor=g.SUPERFICIE, markeredgewidth=1.2,
                    label=SERIE[prop]["nombre"], zorder=Z[prop][0])
        ax.set_title(titulo, loc="left")
        eje_hilos(ax, pes)
        ax.set_xlim(0.8, pes[-1] + 0.55)
        ax.set_ylim(0.8, pes[-1] + 0.4)
        g.etiquetas_finales(ax, pes[-1], {k: sp[(k, met, pes[-1])][0] for k in an.PROPUESTAS}, 3)
        ax.yaxis.set_major_locator(MultipleLocator(1))
        ax.yaxis.set_major_formatter(fmt(0))
    axs[0].set_ylabel("Speedup = Ts / Tp")
    axs[0].legend(loc="upper left")
    fig.suptitle("OpenMP: Speedup = Ts / Tp  (promedios de 10 corridas)", x=0.07, ha="left",
                 fontsize=12, fontweight="bold")
    fig.tight_layout()
    guardar(fig, "omp3_speedup")


# -------------------------------------------------------------- comparacion
def fig_comp_speedup(pes, sp_mpi, sp_omp):
    """Speedup TOTAL (lo que espera el usuario) de las dos tecnologias. El de
    computo va anotado: es casi igual en ambas y no es donde se separan."""
    fig, axs = plt.subplots(1, 2, figsize=(10, 4.6), sharey=True)
    for ax, prop in zip(axs, an.PROPUESTAS):
        c = SERIE[prop]["color"]
        ax.plot(pes, pes, ls="--", lw=1.5, color=g.NEUTRO, zorder=1)
        ax.text(pes[-1] - 0.35, pes[-1] - 0.05, "ideal = P", ha="right", va="bottom",
                color=g.TINTA_3, fontsize=8.5)
        s_omp = [sp_omp[(prop, "t_total", p)][0] for p in pes]
        s_mpi = [sp_mpi[(prop, "t_total", p)][0] for p in pes]
        ax.plot(pes, s_omp, color=c, marker=SERIE[prop]["marker"], markersize=7,
                markeredgecolor=g.SUPERFICIE, markeredgewidth=1.2, label=TEC["omp"], zorder=4)
        ax.plot(pes, s_mpi, color=c, ls=(0, (4, 2)), lw=1.8, marker=SERIE[prop]["marker"],
                markersize=7, markerfacecolor=g.SUPERFICIE, markeredgecolor=c, markeredgewidth=1.6,
                label=TEC["mpi"], zorder=3)
        ax.set_title(f"{SERIE[prop]['nombre']}: speedup total", loc="left")
        eje_hilos(ax, pes, "P (hilos en OpenMP, nodos en MPI)")
        ax.set_xlim(0.8, pes[-1] + 0.55)
        ax.set_ylim(0.8, pes[-1] + 0.4)
        ax.yaxis.set_major_locator(MultipleLocator(1))
        ax.yaxis.set_major_formatter(fmt(0))
        g.etiquetas_finales(ax, pes[-1], {"omp": s_omp[-1], "mpi": s_mpi[-1]}, 3)
        ax.text(0.03, 0.70,
                f"Speedup de cómputo con P = 5\nOpenMP {coma(sp_omp[(prop, 't_computo', 5)][0], dec=3)}"
                f"   ·   MPI {coma(sp_mpi[(prop, 't_computo', 5)][0], dec=3)}",
                transform=ax.transAxes, fontsize=8.5, color=g.TINTA_2, va="top", linespacing=1.5)
        ax.legend(loc="upper left")
    axs[0].set_ylabel("Speedup total = Ts / Tp")
    fig.suptitle("MPI frente a OpenMP: el cómputo escala igual; el total, no", x=0.07,
                 ha="left", fontsize=12, fontweight="bold")
    fig.tight_layout()
    guardar(fig, "comp1_speedup")


def fig_comp_arranque(pes, est_mpi, est_omp):
    fig, ax = plt.subplots(figsize=(9.5, 4.2))
    for tec, est, estilo in (("mpi", est_mpi, "mpi"), ("omp", est_omp, "omp")):
        for prop in an.PROPUESTAS:
            c = SERIE[prop]["color"]
            pct = [100 * est[(prop, p, "t_admin")]["media"] / est[(prop, p, "t_total")]["media"] for p in pes]
            kw = dict(color=c, marker=SERIE[prop]["marker"], markersize=7, zorder=3,
                      label=f"{SERIE[prop]['nombre']} · {TEC[tec]}")
            if estilo == "mpi":
                kw.update(ls=(0, (4, 2)), lw=1.8, markerfacecolor=g.SUPERFICIE, markeredgecolor=c,
                          markeredgewidth=1.6)
            else:
                kw.update(markeredgecolor=g.SUPERFICIE, markeredgewidth=1.2)
            ax.plot(pes, pct, **kw)
            if tec == "mpi":
                ax.annotate(f"{coma(pct[-1], dec=1)} %", (pes[-1], pct[-1]), xytext=(9, 0),
                            textcoords="offset points", va="center", fontsize=9, color=g.TINTA)
            elif prop == an.PROPUESTAS[-1]:   # las dos de OpenMP coinciden: una sola etiqueta
                ax.annotate(f"OpenMP: {coma(pct[-1], dec=1)} %", (pes[-1], pct[-1]), xytext=(9, 7),
                            textcoords="offset points", va="bottom", ha="right", fontsize=9,
                            color=g.TINTA)
    a_mpi = st.median(est_mpi[(k, p, "t_admin")]["media"] for k in an.PROPUESTAS for p in pes)
    a_omp = st.median(est_omp[(k, p, "t_admin")]["media"] for k in an.PROPUESTAS for p in pes)
    ax.text(0.02, 0.96,
            f"Arranque por corrida (mediana): MPI {coma(a_mpi, dec=2)} s, lanzar procesos por SSH en 5 máquinas · "
            f"OpenMP {coma(a_omp * 1000, dec=0)} ms, crear hilos en una",
            transform=ax.transAxes, fontsize=8.6, color=g.TINTA_2, va="top")
    eje_hilos(ax, pes, "P (hilos en OpenMP, nodos en MPI)")
    ax.set_xlim(0.7, pes[-1] + 0.5)
    ax.set_ylim(0, 12.5)
    ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _p: f"{v:.0f} %"))
    ax.set_ylabel("Arranque / tiempo total")
    ax.legend(loc="center left", bbox_to_anchor=(0.0, 0.58), fontsize=8.5)
    ax.set_title("Parte del tiempo total que se va en arrancar: MPI frente a OpenMP", loc="left")
    fig.tight_layout()
    guardar(fig, "comp2_arranque")


def main():
    os.makedirs(SALIDA, exist_ok=True)
    _, pes, est_omp, sp_omp = estadisticos(CSV_OMP)
    _, _, est_mpi, sp_mpi = estadisticos(CSV_MPI)
    print(f"Figuras en {os.path.relpath(SALIDA, an.RAIZ)}/")
    fig_tablas(pes, est_omp, sp_omp)
    fig_tiempo(pes, est_omp)
    fig_speedup(pes, sp_omp)
    fig_comp_speedup(pes, sp_mpi, sp_omp)
    fig_comp_arranque(pes, est_mpi, est_omp)


if __name__ == "__main__":
    main()
