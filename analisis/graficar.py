#!/usr/bin/env python3
# =============================================================================
#  graficar.py - FASE 3: figuras del informe
#
#  Reutiliza los calculos de analizar.py (mismas funciones, mismo filtrado),
#  asi las cifras de las figuras y las de resumen.md no pueden divergir.
#  Escribe cada figura en PNG (300 ppp, para Word) y PDF (vectorial, LaTeX)
#  en analisis/figuras/.
#
#  JUEGO PRINCIPAL (sustentacion), en analisis/figuras/
#    fig0a_corridas_total   las 100 corridas (tiempo total), ronda x P, por propuesta
#    fig0b_corridas_computo las 100 corridas (tiempo de computo), ronda x P
#    fig0c_linea_base       cada maquina sola (P=1): justifica que los nodos son iguales
#    fig1_tablas          tablas de tiempos de las dos propuestas en una imagen:
#                         promedio, mediana, desviacion y speedup = Ts / Tp
#    fig2_tiempo          T(P) contra P: el tiempo baja al agregar nodos
#    fig3_speedup         Speedup(P) contra P, frente al ideal Speedup = P, con
#                         los apuntes que la sustentan (fig3_speedup_grafica: sin
#                         apuntes, para la diapositiva)
#    fig4_amdahl          las 100 corridas de t_total y el ajuste T = a + b/P
#    fig5_administracion  % del tiempo total que se va en arrancar/cerrar MPI
#    fig6_desviacion      desviacion estandar de las 10 corridas por P (en ms)
#    fig7_rango           minimo, maximo y barras de error (+-1 desv.) de cada
#                         configuracion, como diferencia respecto a su promedio
#    fig_integral         f(x) = x sin^2(x) en el plano: todo el intervalo y un
#                         acercamiento con la regla del trapecio (diapositiva 2)
#    fig_evaluaciones     cuantas veces se calcula f en cada punto: bloques (n + P)
#                         frente a ciclica (2n), con 6 trapecios y 2 procesos
#  RESPALDO (preguntas del jurado), en analisis/figuras/respaldo/
#    eficiencia           E(P) = Speedup / P
#    arranque_por_ronda   t_admin de bloques P=1 por ronda: el efecto de la pausa
#
#  NOTACION (la del curso): Ts = tiempo secuencial = promedio con P = 1;
#  Tp = tiempo paralelo = promedio MEDIDO con P nodos; Speedup = Ts / Tp.
#
#  COLOR: una propuesta = un color en todas las figuras (azul pacheco,
#  naranja ciclica), validado para daltonismo. La identidad nunca depende solo
#  del color: pacheco usa circulos y ciclica cuadrados.
#
#  Uso:  .venv/bin/python analisis/graficar.py [ruta/al/mediciones.csv]
# =============================================================================
import math
import os
import re
import statistics as st
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter, MultipleLocator

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import analizar as an  # noqa: E402

CSV_IN = sys.argv[1] if len(sys.argv) > 1 else an.CSV_IN
FIGURAS = os.path.join(an.RAIZ, "analisis", "figuras")
RESPALDO = os.path.join(FIGURAS, "respaldo")

# ------------------------------------------------------------------- estilo
SUPERFICIE = "#ffffff"
TINTA = "#0b0b0b"
TINTA_2 = "#52514e"
TINTA_3 = "#8a8983"
REJILLA = "#e6e5e1"
NEUTRO = "#b9b8b2"          # ideal y coste de administracion: sin identidad
SERIE = {
    "pacheco": {"color": "#2a78d6", "marker": "o", "nombre": "Bloques (Pacheco)"},
    "ciclica": {"color": "#eb6834", "marker": "s", "nombre": "Cíclica"},
}

plt.rcParams.update({
    "figure.facecolor": SUPERFICIE, "axes.facecolor": SUPERFICIE,
    "savefig.facecolor": SUPERFICIE, "font.size": 10,
    "font.family": "sans-serif", "text.color": TINTA,
    "axes.edgecolor": TINTA_3, "axes.labelcolor": TINTA_2,
    "axes.titlesize": 11, "axes.titleweight": "bold", "axes.titlecolor": TINTA,
    "axes.spines.top": False, "axes.spines.right": False,
    "axes.grid": True, "grid.color": REJILLA, "grid.linewidth": 0.8,
    "xtick.color": TINTA_2, "ytick.color": TINTA_2,
    "lines.linewidth": 2, "lines.markersize": 7,
    "legend.frameon": False, "legend.fontsize": 9,
})


def coma(x, _pos=None, dec=2):
    """Separador decimal en coma, como pide un informe en espanol."""
    return f"{x:.{dec}f}".replace(".", ",")


def fmt(dec):
    return FuncFormatter(lambda x, p: coma(x, p, dec))


def guardar(fig, nombre, carpeta=FIGURAS):
    for ext in ("png", "pdf"):
        fig.savefig(os.path.join(carpeta, f"{nombre}.{ext}"), dpi=300, bbox_inches="tight")
    plt.close(fig)
    print(f"  {os.path.relpath(carpeta, FIGURAS)}/{nombre}.png / .pdf".replace("./", ""))


def etiquetas_finales(ax, x, valores, dec):
    """Etiqueta directa del ultimo punto de cada serie, en tinta de texto.
    Si dos valores quedan a menos del 7 % del alto del eje, se separan."""
    y0, y1 = ax.get_ylim()
    orden = sorted(valores, key=lambda k: valores[k])
    juntos = abs(valores[orden[1]] - valores[orden[0]]) < 0.07 * (y1 - y0)
    for i, k in enumerate(orden):
        dy = (-7 if i == 0 else 7) if juntos else 0
        ax.annotate(coma(valores[k], dec=dec), (x, valores[k]), xytext=(9, dy),
                    textcoords="offset points", va="center", fontsize=9, color=TINTA)


# Pacheco se dibuja encima y con marcador menor: cuando las dos curvas
# coinciden (computo), el circulo azul queda visible dentro del cuadrado.
Z = {"ciclica": (3, 8), "pacheco": (4, 5.5)}


def eje_p(ax, pes):
    ax.set_xticks(pes)
    ax.set_xlabel("Número de nodos (P)")
    ax.grid(axis="x", visible=False)


# ----------------------------------------------------------------- datos
def preparar():
    _, validas = an.cargar(CSV_IN)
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
    am = {}
    for prop in an.PROPUESTAS:
        rs = [r for r in validas if r["propuesta"] == prop]
        am[prop] = an.ajustar_amdahl([int(r["P"]) for r in rs], [float(r["t_total"]) for r in rs])
    return validas, grupos, pes, est, sp, am


# ---------------------------------------------------------------- figuras
def leer_linea_base():
    """Promedio por maquina de 00b_linea_base.sh: {ip: [t1, t2, t3]}."""
    ruta = os.path.join(an.RAIZ, "resultados", "linea_base_performance.txt")
    filas = {}
    with open(ruta) as f:
        for linea in f:
            m = re.match(r"\s+(10\.11\.12\.\d+)\s+\[cal:[\d.]+s\]\s+(.*?)\s+media=", linea)
            if m:
                filas[m.group(1)] = [float(x) for x in re.findall(r"([\d.]+)s", m.group(2))]
    return filas


def fig_speedup(pes, sp, est, con_apuntes=True):
    """Con apuntes: figura para el documento. Sin apuntes: solo la grafica, para
    la diapositiva (los apuntes van en el texto de la diapositiva y sus notas)."""
    fig, axs = plt.subplots(1, 2, figsize=(10, 8.2) if con_apuntes else (10, 4.4), sharey=True)
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye arranque MPI)")):
        ax.plot(pes, pes, ls="--", lw=1.5, color=NEUTRO, zorder=1)
        ax.text(pes[-1] - 0.35, pes[-1] - 0.05, "ideal = P", ha="right", va="bottom",
                color=TINTA_3, fontsize=8.5)
        for prop in an.PROPUESTAS:
            s = [sp[(prop, met, p)][0] for p in pes]
            ax.plot(pes, s, color=SERIE[prop]["color"], marker=SERIE[prop]["marker"],
                    markersize=Z[prop][1], markeredgecolor=SUPERFICIE, markeredgewidth=1.2,
                    label=SERIE[prop]["nombre"], zorder=Z[prop][0])
        ax.set_title(titulo, loc="left")
        eje_p(ax, pes)
        ax.set_xlim(0.8, pes[-1] + 0.55)
        ax.set_ylim(0.8, pes[-1] + 0.4)
        etiquetas_finales(ax, pes[-1], {k: sp[(k, met, pes[-1])][0] for k in an.PROPUESTAS}, 3)
        ax.yaxis.set_major_locator(MultipleLocator(1))
        ax.yaxis.set_major_formatter(fmt(0))
    axs[0].set_ylabel("Speedup = Ts / Tp")
    axs[0].legend(loc="upper left")
    fig.suptitle("Speedup = Ts / Tp  (promedios de 10 corridas)", x=0.07, ha="left",
                 fontsize=12, fontweight="bold")
    if not con_apuntes:
        fig.tight_layout()
        guardar(fig, "fig3_speedup_grafica")
        return
    fig.tight_layout(rect=(0, 0.43, 1, 1))

    # ---- apuntes que sustentan la grafica (preguntas previstas del jurado)
    lb = {ip: st.mean(ts) for ip, ts in leer_linea_base().items()}
    ts_b = est[("pacheco", 1, "t_computo")]["media"]
    tp_b = est[("pacheco", pes[-1], "t_computo")]["media"]
    bloques = [
        ("Cómo se calcula",
         "Ts (tiempo secuencial) = promedio de las 10 corridas con P = 1.   "
         "Tp (tiempo paralelo) = promedio medido con P nodos.",
         f"Ejemplo, Bloques con 5 nodos (cómputo):  Speedup = {coma(ts_b, dec=3)} / "
         f"{coma(tp_b, dec=3)} = {coma(ts_b / tp_b, dec=3)}."),
        ("Tp incluye a los 5 nodos",
         "Tp es el tiempo de reloj de la corrida completa, no una división. El maestro toma la "
         "marca final después de MPI_Reduce,",
         "que no termina hasta que el último nodo entrega su parte: Tp lo marca el nodo más lento. "
         "Si uno tardara más, el speedup bajaría."),
        ("Los nodos son equivalentes",
         f"Medido antes del benchmark: cada máquina sola con P = 1 tardó entre "
         f"{coma(min(lb.values()), dec=3)} y {coma(max(lb.values()), dec=3)} s "
         f"(más lenta / más rápida = {coma(max(lb.values()) / min(lb.values()), dec=3)}; "
         f"menos de 1,05 = equivalentes).",
         "En cada corrida paralela se verificó un proceso trabajando en cada uno de los 5 nodos."),
        ("Por qué el cómputo llega al ideal y el total no",
         "El cómputo se reparte entre P nodos; arrancar y cerrar MPI (~0,57 s por corrida) no se "
         "reparte y pesa más al crecer P.",
         "Pesa más en Bloques porque su cómputo dura la mitad que el de la Cíclica."),
        ("Limitación",
         "No se midió el tiempo de cada nodo dentro de una corrida paralela: solo el maestro toma "
         "marcas de tiempo.", None),
    ]
    y = 0.395
    for titulo_b, l1, l2 in bloques:
        fig.text(0.065, y, titulo_b, fontsize=9, fontweight="bold", color=TINTA, va="top")
        y -= 0.024
        for linea in (l1, l2):
            if linea:
                fig.text(0.065, y, linea, fontsize=8.5, color=TINTA_2, va="top")
                y -= 0.021
        y -= 0.012
    guardar(fig, "fig3_speedup")


def fig_eficiencia(pes, sp):
    fig, axs = plt.subplots(1, 2, figsize=(9, 3.6), sharey=True)
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye arranque MPI)")):
        ax.axhline(1.0, ls="--", lw=1.5, color=NEUTRO, zorder=1)
        for prop in an.PROPUESTAS:
            e = [sp[(prop, met, p)][1] for p in pes]
            ax.plot(pes, e, color=SERIE[prop]["color"], marker=SERIE[prop]["marker"],
                    markersize=Z[prop][1], markeredgecolor=SUPERFICIE, markeredgewidth=1.2,
                    label=SERIE[prop]["nombre"], zorder=Z[prop][0])
        ax.set_title(titulo, loc="left")
        eje_p(ax, pes)
        ax.set_xlim(0.8, pes[-1] + 0.55)
        ax.set_ylim(0.90, 1.01)
        etiquetas_finales(ax, pes[-1], {k: sp[(k, met, pes[-1])][1] for k in an.PROPUESTAS}, 3)
        ax.yaxis.set_major_formatter(fmt(2))
    axs[0].set_ylabel("Eficiencia E(P) = S(P) / P")
    axs[0].legend(loc="lower left")
    fig.suptitle("Eficiencia paralela (eje vertical desde 0,90)", x=0.07, ha="left",
                 fontsize=12, fontweight="bold")
    fig.tight_layout()
    guardar(fig, "eficiencia", RESPALDO)


def fig_amdahl(validas, pes, est, am):
    fig, axs = plt.subplots(1, 2, figsize=(9, 3.8))
    for ax, prop in zip(axs, an.PROPUESTAS):
        c = SERIE[prop]["color"]
        # las 10 corridas de cada P, con un leve desplazamiento horizontal
        for i, p in enumerate(pes):
            ts = sorted(float(r["t_total"]) for r in validas
                        if r["propuesta"] == prop and int(r["P"]) == p)
            xs = [p + (k - (len(ts) - 1) / 2) * 0.025 for k in range(len(ts))]
            ax.scatter(xs, ts, s=14, color=c, alpha=0.55, linewidths=0, zorder=3,
                       label="corridas (10 por P)" if i == 0 else None)
        v = am[prop]
        xf = [1 + k * (pes[-1] - 1) / 200 for k in range(201)]
        ax.plot(xf, [v["a"] + v["b"] / x for x in xf], color=TINTA_2, lw=1.5, zorder=2,
                label="ajuste T(P) = a + b/P")
        ax.text(0.97, 0.95,
                f"a = {coma(v['a'], dec=3)} s (serial)\n"
                f"b = {coma(v['b'], dec=2)} s (paralelizable)\n"
                f"R² = {coma(v['r2'], dec=6)}",
                transform=ax.transAxes, ha="right", va="top", fontsize=8.5, color=TINTA_2,
                linespacing=1.5)
        ax.set_title(SERIE[prop]["nombre"], loc="left")
        eje_p(ax, pes)
        ax.set_ylim(0, est[(prop, 1, "t_total")]["max"] * 1.1)
        ax.yaxis.set_major_formatter(fmt(0))
        ax.legend(loc="center right", bbox_to_anchor=(1.0, 0.45))
    axs[0].set_ylabel("Tiempo total T(P) (s)")
    fig.suptitle("Ley de Amdahl: ajuste por mínimos cuadrados sobre las 100 corridas",
                 x=0.07, ha="left", fontsize=12, fontweight="bold")
    fig.tight_layout()
    guardar(fig, "fig4_amdahl")


def fig_administracion(pes, est):
    """Porcentaje del tiempo total que se va en administracion MPI
    (mpirun + SSH + Init + Finalize). Reemplaza a las barras apiladas, donde
    ~0,5 s sobre barras de 10-51 s no se veian."""
    fig, ax = plt.subplots(figsize=(9, 3.8))
    for prop in an.PROPUESTAS:
        pct = [100 * est[(prop, p, "t_admin")]["media"] / est[(prop, p, "t_total")]["media"]
               for p in pes]
        ax.plot(pes, pct, color=SERIE[prop]["color"], marker=SERIE[prop]["marker"],
                markersize=Z[prop][1], markeredgecolor=SUPERFICIE, markeredgewidth=1.2,
                label=SERIE[prop]["nombre"], zorder=Z[prop][0])
        for p, v in zip(pes, pct):
            ax.annotate(f"{coma(v, dec=1)} %", (p, v), xytext=(0, 9), textcoords="offset points",
                        ha="center", va="bottom", fontsize=8.5, color=TINTA)
    adm = [est[(prop, p, "t_admin")]["media"] for prop in an.PROPUESTAS for p in pes]
    ax.text(0.01, 0.97,
            f"El arranque de MPI cuesta casi lo mismo en toda corrida "
            f"({coma(min(adm), dec=2)}–{coma(max(adm), dec=2)} s),\n"
            "pero el cómputo se reparte entre P nodos: por eso pesa más al crecer P.",
            transform=ax.transAxes, ha="left", va="top", fontsize=8.5, color=TINTA_2,
            linespacing=1.5)
    eje_p(ax, pes)
    ax.set_xlim(0.7, pes[-1] + 0.3)
    ax.set_ylim(0, 13)
    ax.yaxis.set_major_formatter(FuncFormatter(lambda x, _p: f"{x:.0f} %"))
    ax.set_ylabel("Administración / tiempo total")
    ax.legend(loc="upper left", bbox_to_anchor=(0.0, 0.80))
    ax.set_title("Parte del tiempo total que se va en arrancar y cerrar MPI", loc="left")
    fig.tight_layout()
    guardar(fig, "fig5_administracion")


def fig_desviacion(pes, est):
    """Desviacion estandar de las 10 corridas de cada configuracion, en ms.
    Barras agrupadas: Bloques y Ciclica lado a lado en cada P."""
    fig, axs = plt.subplots(1, 2, figsize=(10, 5.4), sharey=True)
    ancho = 0.36
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye arranque MPI)")):
        for k, prop in enumerate(an.PROPUESTAS):
            xs = [p + (k - 0.5) * (ancho + 0.02) for p in pes]
            ds = [1000 * est[(prop, p, met)]["desv"] for p in pes]
            ax.bar(xs, ds, width=ancho, color=SERIE[prop]["color"], label=SERIE[prop]["nombre"],
                   edgecolor=SUPERFICIE, linewidth=1, zorder=3)
            for x, d in zip(xs, ds):
                ax.annotate(coma(d, dec=0), (x, d), xytext=(0, 2), textcoords="offset points",
                            ha="center", va="bottom", fontsize=8, color=TINTA)
        ax.set_title(titulo, loc="left")
        eje_p(ax, pes)
        ax.set_ylim(0, 125)
        ax.grid(axis="y", zorder=0)
    axs[0].set_ylabel("Desviación estándar (ms)")
    axs[0].legend(loc="upper left")
    # las dos columnas que sobresalen, con su causa
    axs[1].annotate("arranque de MPI tras la\npausa entre rondas",
                    (1 - 0.19, 1000 * est[("pacheco", 1, "t_total")]["desv"]),
                    xytext=(22, -6), textcoords="offset points", fontsize=8, color=TINTA_2,
                    va="top", arrowprops=dict(arrowstyle="-", color=TINTA_3, lw=0.8))
    for ax, met in zip(axs, ("t_computo", "t_total")):
        ax.annotate("un pico aislado\n(ronda 5)",
                    (5 + 0.19, 1000 * est[("ciclica", 5, met)]["desv"]),
                    xytext=(-18, 30), textcoords="offset points", fontsize=8, color=TINTA_2,
                    ha="right", arrowprops=dict(arrowstyle="-", color=TINTA_3, lw=0.8))
    fig.suptitle("Desviación estándar de las 10 corridas de cada configuración", x=0.07,
                 ha="left", fontsize=12, fontweight="bold")
    fig.tight_layout(rect=(0, 0.16, 1, 1))
    cv = [100 * est[(k, p, m)]["desv"] / est[(k, p, m)]["media"]
          for k in an.PROPUESTAS for p in pes for m in ("t_computo", "t_total")]
    notas = [
        f"1 ms = 0,001 s. Ninguna desviación supera el {coma(math.ceil(10 * max(cv)) / 10, dec=1)} % "
        f"del promedio de su configuración (coeficiente de variación máximo: {coma(max(cv), dec=2)} %).",
        "La desviación absoluta crece con la duración de la corrida: compararla entre P distintos "
        "exige mirarla como % del promedio.",
        "Fuera de Bloques P = 1 (total) y Cíclica P = 5 (pico de la ronda 5, visible en los dos "
        "paneles), ninguna supera 22 ms: la medición es muy repetible.",
    ]
    y = 0.13
    for n_ in notas:
        fig.text(0.065, y, n_, fontsize=8.5, color=TINTA_2, va="top")
        y -= 0.035
    guardar(fig, "fig6_desviacion")


def fig_rango(validas, pes, est):
    """Minimo-maximo (bigote), +-1 desviacion estandar (barra de error gruesa)
    y promedio (marcador) de las 10 corridas de cada configuracion. El eje es la
    diferencia respecto al promedio en ms: en segundos absolutos la variacion
    (milisegundos sobre 5-51 s) seria invisible."""
    fig, axs = plt.subplots(1, 2, figsize=(10, 5.6), sharey=True)
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye arranque MPI)")):
        ax.axhline(0, color=TINTA_3, lw=1, zorder=1)
        for k, prop in enumerate(an.PROPUESTAS):
            c = SERIE[prop]["color"]
            for p in pes:
                x = p + (k - 0.5) * 0.34
                ts = [float(r[met]) for r in validas if r["propuesta"] == prop and int(r["P"]) == p]
                m = est[(prop, p, met)]["media"]
                d = est[(prop, p, met)]["desv"]
                lo, hi = 1000 * (min(ts) - m), 1000 * (max(ts) - m)
                ax.plot([x, x], [lo, hi], color=c, lw=1.2, zorder=2)                 # min-max
                for yv in (lo, hi):
                    ax.plot([x - 0.07, x + 0.07], [yv, yv], color=c, lw=1.2, zorder=2)
                ax.plot([x, x], [-1000 * d, 1000 * d], color=c, lw=6, alpha=0.45,
                        solid_capstyle="butt", zorder=3)                              # +-1 desv
                ax.plot([x], [0], marker=SERIE[prop]["marker"], color=c, markersize=Z[prop][1],
                        markeredgecolor=SUPERFICIE, markeredgewidth=1.2, zorder=4,
                        label=SERIE[prop]["nombre"] if p == pes[0] else None)
                if hi > 60:
                    ax.annotate(f"máx +{coma(hi, dec=0)} ms", (x, hi), xytext=(6, 0),
                                textcoords="offset points", fontsize=8, color=TINTA_2, va="center")
                if lo < -60:
                    ax.annotate(f"mín −{coma(-lo, dec=0)} ms: rondas 1 y 6,\nsin pausa previa",
                                (x, lo), xytext=(6, 0), textcoords="offset points", fontsize=8,
                                color=TINTA_2, va="center")
        ax.set_title(titulo, loc="left")
        eje_p(ax, pes)
        ax.set_xlim(0.5, pes[-1] + 0.6)
        ax.set_ylim(-230, 230)
        ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _p: f"{v:+.0f}".replace("+0", "0")))
    axs[0].set_ylabel("Diferencia respecto al promedio (ms)")
    axs[0].legend(loc="lower left")
    fig.suptitle("Mínimo, máximo y barras de error de las 10 corridas de cada configuración",
                 x=0.07, ha="left", fontsize=12, fontweight="bold")
    fig.tight_layout(rect=(0, 0.15, 1, 1))
    notas = [
        "Marcador = promedio (0 en este eje).  Barra gruesa = ± 1 desviación estándar.  "
        "Línea fina con topes = de la corrida más rápida a la más lenta.",
        "Eje en milisegundos respecto al promedio de cada configuración: sobre el tiempo absoluto "
        "(5–51 s) estas barras no se verían.",
        "Los dos casos que sobresalen tienen causa conocida: Bloques P = 1 (total), arranque de MPI "
        "tras la pausa; Cíclica P = 5, un pico en la ronda 5.",
    ]
    y = 0.12
    for n_ in notas:
        fig.text(0.065, y, n_, fontsize=8.5, color=TINTA_2, va="top")
        y -= 0.034
    guardar(fig, "fig7_rango")


def fig_integral():
    """La integral en el plano cartesiano. No usa las mediciones."""
    import numpy as np
    f = lambda x: x * np.sin(x) ** 2
    F = lambda x: x * x / 4 - x * np.sin(2 * x) / 4 - np.cos(2 * x) / 8
    area = F(10000.0) - F(0.0)
    TRAPECIO, RELLENO = "#3d4a5c", "#c9d3df"

    fig, axs = plt.subplots(1, 2, figsize=(9.5, 5.4), gridspec_kw={"width_ratios": [1, 1.15]})
    # todo el intervalo: sin^2 tiene periodo pi, asi que hay ~3 183 oscilaciones y a esta
    # escala se ven como un area llena bajo la envolvente y = x
    ax = axs[0]
    x = np.linspace(0, 10000, 400001)
    ax.fill_between(x, 0, f(x), color=RELLENO, linewidth=0, zorder=2)
    ax.plot([0, 10000], [0, 10000], ls="--", lw=1.4, color=TINTA_3, zorder=3)
    ax.text(6400, 7300, "y = x (envolvente)", rotation=38, rotation_mode="anchor",
            fontsize=8.5, color=TINTA_2)
    ax.text(5600, 1500, f"Área = {coma(area / 1e7, dec=4)} × 10⁷", ha="center", fontsize=10,
            fontweight="bold", color=TINTA)
    ax.text(300, 9700, f"~{10000 / np.pi:,.0f} oscilaciones: a esta escala\n".replace(",", " ") +
            "se ven como un área llena", fontsize=8.5, color=TINTA_2, va="top", linespacing=1.4)
    ax.set_title("Todo el intervalo [0, 10 000]", loc="left")
    ax.set_xlim(0, 10000)
    ax.set_ylim(0, 10500)
    ax.xaxis.set_major_formatter(FuncFormatter(lambda v, _p: f"{v:,.0f}".replace(",", " ")))
    ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _p: f"{v:,.0f}".replace(",", " ")))
    ax.set_xlabel("x")
    ax.set_ylabel("f(x)")

    # acercamiento: los trapecios (relleno) frente a la curva real (linea)
    ax = axs[1]
    a, b, n = 0.0, 10.0, 12
    xs = np.linspace(a, b, 1001)
    xt = np.linspace(a, b, n + 1)
    for i in range(n):
        xi, xj = xt[i], xt[i + 1]
        ax.fill([xi, xi, xj, xj], [0, f(xi), f(xj), 0], facecolor=RELLENO, edgecolor=TRAPECIO,
                lw=1, zorder=2)
    ax.plot(xs, f(xs), color=TINTA, lw=2, zorder=4, label="f(x) = x · sin²(x)")
    ax.fill([], [], facecolor=RELLENO, edgecolor=TRAPECIO, lw=1, label=f"{n} trapecios de ancho h")
    ax.set_title("Acercamiento a [0, 10]: la regla del trapecio", loc="left")
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 10.5)
    ax.set_xlabel("x")
    ax.legend(loc="upper left")
    for ax in axs:
        ax.grid(axis="x", visible=False)
    fig.suptitle("∫ x · sin²(x) dx en [0, 10 000]", x=0.07, ha="left", fontsize=12,
                 fontweight="bold")
    fig.tight_layout(rect=(0, 0.08, 1, 1))
    h = 10000 / 2.1e9
    fig.text(0.07, 0.035,
             "El área de los trapecios aproxima el área bajo la curva; lo que queda entre ambos es el "
             f"error. En el experimento: n = 2,1 × 10⁹ trapecios de ancho h = {coma(h * 1e6, dec=2)} × 10⁻⁶,"
             "\nunos 660 000 por oscilación, y el error relativo medido es de 2 × 10⁻¹².",
             fontsize=8.5, color=TINTA_2, va="center", linespacing=1.4)
    guardar(fig, "fig_integral")


def fig_evaluaciones(unidad="proceso"):
    """Esquema didactico, no usa las mediciones: n = 6 trapecios, P = 2 procesos
    (o hilos, con unidad="hilo", para la presentacion OpenMP)."""
    U = unidad
    Us = "procesos" if U == "proceso" else "hilos"
    pref = "P" if U == "proceso" else "H"
    razon = "1,94" if U == "proceso" else "1,90"     # medida en MPI / en OpenMP
    # Encima de cada punto x_i: cuantas veces se evalua f en el.
    import numpy as np
    n, P = 6, 2
    curva = lambda x: 2.1 + 1.1 * np.sin(0.95 * x + 0.3) + 0.12 * x
    TONO = {0: ("#2F3E50", SUPERFICIE), 1: ("#B4C0CC", TINTA)}   # relleno, texto
    casos = [
        ("pacheco", f"Bloques (Pacheco): cada {U} recibe un tramo seguido",
         lambda i: i // (n // P),
         f"Total: {n + P} evaluaciones = n + P",
         "Dentro de un tramo, el punto que comparten dos trapecios vecinos se calcula una vez.\n"
         f"Solo la frontera entre {Us} (x₃) se calcula dos veces: una por cada {U}."),
        ("ciclica", "Cíclica: los trapecios se reparten intercalados",
         lambda i: i % P,
         f"Total: {2 * n} evaluaciones = 2n",
         f"Cada trapecio calcula sus dos lados, porque su vecino está en otro {U}.\n"
         "Todo punto interior se calcula dos veces: una por el trapecio de cada lado."),
    ]
    fig, axs = plt.subplots(2, 1, figsize=(10, 7.4))
    xs = np.linspace(0, n, 400)
    for ax, (prop, titulo, dueño, total, explica) in zip(axs, casos):
        cuenta = [0] * (n + 1)
        if prop == "pacheco":
            for p_ in range(P):                      # cada proceso: sus local_n + 1 puntos
                for j in range(p_ * n // P, (p_ + 1) * n // P + 1):
                    cuenta[j] += 1
        else:
            for i in range(n):                        # cada trapecio: sus dos lados
                cuenta[i] += 1
                cuenta[i + 1] += 1
        for i in range(n):
            relleno, tinta = TONO[dueño(i)]
            ax.fill([i, i, i + 1, i + 1], [0, curva(i), curva(i + 1), 0], facecolor=relleno,
                    edgecolor=SUPERFICIE, lw=2, zorder=2)
            ax.text(i + 0.5, 0.45, f"{pref}{dueño(i)}", ha="center", va="center", fontsize=10,
                    fontweight="bold", color=tinta, zorder=3)
            ax.text(i + 0.5, -0.45, f"trapecio {i}", ha="center", va="center", fontsize=8,
                    color=TINTA_3)
        ax.plot(xs, curva(xs), color=TINTA, lw=1.6, zorder=4)
        for j in range(n + 1):
            y = curva(j)
            doble = cuenta[j] == 2
            ax.plot([j], [y], marker="o", markersize=8, color=SERIE[prop]["color"] if doble else TINTA,
                    markeredgecolor=SUPERFICIE, markeredgewidth=1.5, zorder=5)
            ax.text(j, y + 0.32, f"{cuenta[j]}×", ha="center", va="bottom", fontsize=11,
                    fontweight="bold", color=SERIE[prop]["color"] if doble else TINTA, zorder=6)
            ax.text(j, -0.95, f"x{'₀₁₂₃₄₅₆'[j]}", ha="center", va="center", fontsize=10,
                    color=TINTA_2)
        c = SERIE[prop]["color"]
        ax.plot([-0.05], [4.95], marker=SERIE[prop]["marker"], markersize=9, color=c,
                clip_on=False)
        ax.text(0.12, 4.95, titulo, fontsize=11.5, fontweight="bold", va="center", color=TINTA)
        ax.text(6.35, 3.5, total, fontsize=12, fontweight="bold", va="center", color=c)
        ax.text(6.35, 2.3, explica, fontsize=8.8, va="center", color=TINTA_2, linespacing=1.5,
                wrap=True)
        ax.set_xlim(-0.3, 10.6)
        ax.set_ylim(-1.2, 5.15)
        ax.axis("off")
    fig.suptitle(f"¿Cuántas veces se calcula f en cada punto? (6 trapecios, 2 {Us})",
                 x=0.03, ha="left", fontsize=13, fontweight="bold")
    fig.text(0.03, 0.02, "Número sobre cada punto = veces que se calcula f(x) en él. "
             f"Con n = 2,1 × 10⁹ y P = 5: bloques ≈ 2,1 × 10⁹ evaluaciones y cíclica 4,2 × 10⁹, "
             f"por eso la cíclica tarda ~{razon} veces más.", fontsize=8.8, color=TINTA_2)
    fig.tight_layout(rect=(0, 0.04, 1, 0.985), h_pad=0.2)
    guardar(fig, "fig_evaluaciones" if U == "proceso" else "fig_evaluaciones_hilos")


def fig_tiempo(pes, est):
    fig, axs = plt.subplots(1, 2, figsize=(9, 4), sharey=True)
    for ax, met, titulo in zip(axs, ("t_computo", "t_total"),
                               ("Tiempo de cómputo", "Tiempo total (incluye arranque MPI)")):
        for prop in an.PROPUESTAS:
            t = [est[(prop, p, met)]["media"] for p in pes]
            ax.plot(pes, t, color=SERIE[prop]["color"], marker=SERIE[prop]["marker"],
                    markersize=Z[prop][1], markeredgecolor=SUPERFICIE, markeredgewidth=1.2,
                    label=SERIE[prop]["nombre"], zorder=Z[prop][0])
            # bloques: bajo el punto en P=1 y a la derecha en P max (cerca del eje);
            # ciclica: siempre encima
            abajo = prop == "pacheco"
            ax.annotate(f"{coma(t[0], dec=1)} s", (pes[0], t[0]), xytext=(0, -11 if abajo else 9),
                        textcoords="offset points", ha="center",
                        va="top" if abajo else "bottom", fontsize=9, color=TINTA)
            ax.annotate(f"{coma(t[-1], dec=1)} s", (pes[-1], t[-1]),
                        xytext=(9, 0) if abajo else (0, 9), textcoords="offset points",
                        ha="left" if abajo else "center", va="center" if abajo else "bottom",
                        fontsize=9, color=TINTA)
        ax.set_title(titulo, loc="left")
        eje_p(ax, pes)
        ax.set_xlim(0.7, pes[-1] + 0.55)
        ax.set_ylim(0, 60)
        ax.yaxis.set_major_formatter(fmt(0))
    axs[0].set_ylabel("Tiempo promedio Tp (s)")
    axs[1].legend(loc="upper right")
    fig.suptitle("El tiempo baja al agregar nodos (promedios de 10 corridas)", x=0.07,
                 ha="left", fontsize=12, fontweight="bold")
    fig.tight_layout()
    guardar(fig, "fig2_tiempo")


def fig_corridas(validas, met, nombre, titulo):
    """El CSV en limpio: cada celda es UNA corrida (ronda x P). Debajo, el
    promedio, la mediana y la desviacion de cada columna."""
    rondas = sorted({int(r["ronda"]) for r in validas})
    sesiones = sorted({r["sesion"] for r in validas})
    corte = [min(int(r["ronda"]) for r in validas if r["sesion"] == s_) for s_ in sesiones][1:]
    pes = sorted({int(r["P"]) for r in validas})
    val = {(r["propuesta"], int(r["ronda"]), int(r["P"])): float(r[met]) for r in validas}

    fig = plt.figure(figsize=(11, 7.6))
    ax = fig.add_axes([0, 0, 1, 1])
    ax.axis("off")
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.text(0.02, 0.965, titulo, fontsize=13, fontweight="bold", va="top")
    ax.text(0.02, 0.925, "Cada celda es una corrida, en segundos. Columnas = número de nodos (P).",
            fontsize=9, color=TINTA_2, va="top")
    fila = 0.042
    for k, prop in enumerate(an.PROPUESTAS):
        x0 = 0.02 + k * 0.495
        xc = [x0 + 0.08 + i * 0.079 for i in range(len(pes))]     # borde derecho de cada col.
        y = 0.86
        ax.add_patch(plt.Rectangle((x0, y - 0.016), 0.006, 0.03, color=SERIE[prop]["color"], lw=0))
        ax.text(x0 + 0.014, y, SERIE[prop]["nombre"], fontsize=11.5, fontweight="bold", va="center")
        y -= 0.05
        ax.text(x0 + 0.005, y, "Ronda", fontsize=9.5, color=TINTA_2, va="center")
        for p, x in zip(pes, xc):
            ax.text(x + 0.06, y, f"P = {p}", ha="right", va="center", fontsize=9.5, color=TINTA_2)
        ax.plot([x0, x0 + 0.475], [y - 0.02, y - 0.02], color=TINTA_3, lw=0.8)
        y -= fila
        for rd in rondas:
            if rd in corte:
                ax.plot([x0, x0 + 0.475], [y + fila / 2, y + fila / 2], color=TINTA_3, lw=0.8, ls=":")
            ax.text(x0 + 0.005, y, str(rd), fontsize=9.5, va="center")
            for p, x in zip(pes, xc):
                v = coma(val[(prop, rd, p)], dec=3)
                ax.text(x + 0.06, y, v, ha="right", va="center", fontsize=9.5, color=TINTA)
            y -= fila
        ax.plot([x0, x0 + 0.475], [y + fila / 2, y + fila / 2], color=TINTA_3, lw=0.8)
        for etiqueta, fn in (("Promedio", st.mean), ("Mediana", st.median), ("Desv. est.", st.stdev),
                             ("Mínimo", min), ("Máximo", max)):
            ax.text(x0 + 0.005, y, etiqueta, fontsize=9.5, fontweight="bold", va="center")
            for p, x in zip(pes, xc):
                v = fn([val[(prop, rd, p)] for rd in rondas])
                ax.text(x + 0.06, y, coma(v, dec=3), ha="right", va="center", fontsize=9.5,
                        fontweight="bold", color=TINTA)
            y -= fila
    notas = ["Línea punteada = inicio de la sesión 2 (rondas 6–10). Orden intercalado: en cada ronda se "
             "ejecutan una vez las 10 configuraciones.",
             "No incluye la ronda de calentamiento de cada sesión (se mide y se descarta)."]
    if met == "t_total":
        notas.append("Bloques P = 1, rondas 2–5 y 7–10: arranque de MPI más lento tras la pausa de 60 s "
                     "entre rondas (ver nota † de la tabla resumen).")
    y = 0.085
    for n_ in notas:
        ax.text(0.02, y, n_, fontsize=8.6, color=TINTA_2, va="center")
        y -= 0.027
    guardar(fig, nombre)


def fig_linea_base():
    """Cada maquina sola con P = 1 (00b_linea_base.sh), antes del benchmark."""
    ruta = os.path.join(an.RAIZ, "resultados", "linea_base_performance.txt")
    filas = []
    with open(ruta) as f:
        for linea in f:
            m = re.match(r"\s+(10\.11\.12\.\d+)\s+\[cal:[\d.]+s\]\s+(.*?)\s+media=", linea)
            if m:
                filas.append((m.group(1), [float(x) for x in re.findall(r"([\d.]+)s", m.group(2))]))
    medias = {ip: st.mean(ts) for ip, ts in filas}
    gm = st.mean(medias.values())
    fig = plt.figure(figsize=(10, 4.0))
    ax = fig.add_axes([0, 0, 1, 1])
    ax.axis("off")
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.text(0.02, 0.94, "Línea base: cada máquina trabajando sola (P = 1, Bloques, mismo n)",
            fontsize=13, fontweight="bold", va="top")
    cols = ["Nodo", "Corrida 1", "Corrida 2", "Corrida 3", "Promedio", "vs. promedio de los 5"]
    xs = [0.02, 0.30, 0.43, 0.56, 0.71, 0.93]
    y = 0.78
    for c, x in zip(cols, xs):
        ax.text(x, y, c, ha="left" if c == "Nodo" else "right", va="center", fontsize=9.5, color=TINTA_2)
    ax.plot([0.02, 0.95], [y - 0.045, y - 0.045], color=TINTA_3, lw=0.8)
    y -= 0.1
    for i, (ip, ts) in enumerate(filas):
        nodo = f"pel{ip.split('.')[-1]}  ({ip})" + ("  maestro" if ip.endswith(".1") else "")
        vals = [nodo] + [coma(t, dec=3) for t in ts] + [coma(medias[ip], dec=3),
                f"{'+' if medias[ip] >= gm else '−'}{coma(abs(100 * (medias[ip] / gm - 1)), dec=1)} %"]
        for j, (v, x) in enumerate(zip(vals, xs)):
            ax.text(x, y, v, ha="left" if j == 0 else "right", va="center", fontsize=10,
                    fontweight="bold" if j == 4 else "normal")
        ax.plot([0.02, 0.95], [y - 0.045, y - 0.045], color=REJILLA, lw=0.6)
        y -= 0.09
    rapida, lenta = min(medias.values()), max(medias.values())
    ax.text(0.02, y - 0.02,
            f"Factor de heterogeneidad = más lenta / más rápida = {coma(lenta, dec=3)} / {coma(rapida, dec=3)}"
            f" = {coma(lenta / rapida, dec=3)}   (< 1,05 = máquinas equivalentes)",
            fontsize=9, color=TINTA_2, va="center")
    ax.text(0.02, y - 0.075,
            "pel3: una corrida de 26,549 s y dos de ~26,15 s (pico aislado, no una máquina más lenta).",
            fontsize=9, color=TINTA_2, va="center")
    guardar(fig, "fig0c_linea_base")


def fig_tablas(pes, est, sp):
    """Las dos tablas de tiempos en una imagen, con las mismas columnas y en
    el mismo orden, para comparar fila a fila bloques contra ciclica."""
    COLS = [("P", None, None)]
    for met, grupo in (("t_computo", "Tiempo de cómputo (s)"), ("t_total", "Tiempo total (s)")):
        COLS += [("Promedio", met, grupo), ("Mediana", met, grupo),
                 ("Desv. est.", met, grupo), ("Speedup", met, grupo)]
    xs = [0.035] + [0.13 + i * 0.105 for i in range(8)]
    fig = plt.figure(figsize=(10.5, 6.5))
    ax = fig.add_axes([0, 0, 1, 1])
    ax.axis("off")
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    fila = 0.041
    y = 0.965
    ax.text(0.02, y, "Tiempos medidos por propuesta (10 corridas por fila)",
            fontsize=13, fontweight="bold", va="top")
    y -= 0.06
    for prop in an.PROPUESTAS:
        c = SERIE[prop]["color"]
        ax.add_patch(plt.Rectangle((0.02, y - 0.022), 0.006, 0.03, color=c, lw=0))
        ax.text(0.035, y, SERIE[prop]["nombre"], fontsize=11.5, fontweight="bold", va="center")
        y -= 0.045
        # encabezado de grupo
        for g, x0, x1 in (("Tiempo de cómputo (s)", xs[1], xs[4]), ("Tiempo total (s)", xs[5], xs[8])):
            ax.text((x0 + x1) / 2 + 0.04, y, g, ha="center", va="center", fontsize=9.5,
                    color=TINTA_2, fontweight="bold")
            ax.plot([x0 - 0.035, x1 + 0.08], [y - 0.017, y - 0.017], color=REJILLA, lw=1)
        y -= fila
        for (nom, _m, _g), x in zip(COLS, xs):
            ax.text(x + (0 if nom == "P" else 0.075), y, nom, ha="left" if nom == "P" else "right",
                    va="center", fontsize=9.5, color=TINTA_2)
        ax.plot([0.02, 0.98], [y - 0.018, y - 0.018], color=TINTA_3, lw=0.8)
        y -= fila
        for p in pes:
            vals = [str(p)]
            for met in ("t_computo", "t_total"):
                d = est[(prop, p, met)]
                s_ = sp[(prop, met, p)][0]
                vals += [coma(d["media"], dec=3), coma(d["mediana"], dec=3),
                         coma(d["desv"], dec=3), coma(s_, dec=3)]
            if prop == "pacheco" and p == 1:
                vals[5] += " †"
            for i, (v, x) in enumerate(zip(vals, xs)):
                negrita = COLS[i][0] == "Speedup"
                ax.text(x + (0 if i == 0 else 0.075), y, v, ha="left" if i == 0 else "right",
                        va="center", fontsize=10, color=TINTA,
                        fontweight="bold" if negrita else "normal")
            ax.plot([0.02, 0.98], [y - 0.018, y - 0.018], color=REJILLA, lw=0.6)
            y -= fila
        y -= 0.03
    notas = [
        "Ts (tiempo secuencial) = promedio con P = 1.   Tp (tiempo paralelo) = promedio medido con P nodos."
        "   Speedup = Ts / Tp.",
        "Cómputo = solo la integral (M3 − M2).   Total = lo que tarda la corrida completa, "
        "incluido arrancar y cerrar MPI (M4 − M1).",
        f"Eficiencia = Speedup / P: con 5 nodos, en tiempo total, "
        f"{coma(sp[('pacheco', 't_total', 5)][1], dec=3)} (bloques) y "
        f"{coma(sp[('ciclica', 't_total', 5)][1], dec=3)} (cíclica); en cómputo ≥ "
        f"{coma(min(sp[(k, 't_computo', p)][1] for k in an.PROPUESTAS for p in pes), dec=3)}.",
        "† Bloques P=1 es la primera corrida de cada ronda: tras la pausa de 60 s entre rondas, "
        "arrancar MPI tarda ~0,74 s en vez de ~0,57 s.",
        "   Afecta solo al tiempo total de esa fila; el cómputo no cambia.",
    ]
    for n_ in notas:
        ax.text(0.02, y, n_, fontsize=8.6, color=TINTA_2, va="center")
        y -= 0.031
    guardar(fig, "fig1_tablas")


def fig_admin_ronda(validas, grupos):
    fig, ax = plt.subplots(figsize=(9, 3.6))
    sesiones = sorted({r["sesion"] for r in validas})
    primeras = sorted({min(int(r["ronda"]) for r in validas if r["sesion"] == s) for s in sesiones})
    rondas = sorted({int(r["ronda"]) for r in validas})

    # resto de configuraciones: rango (min-max) y mediana por ronda
    resto = {rd: [float(r["t_admin"]) for (prop, p), rs in grupos.items()
                  if not (prop == "pacheco" and p == 1) for r in rs if int(r["ronda"]) == rd]
             for rd in rondas}
    ax.fill_between(rondas, [min(resto[rd]) for rd in rondas], [max(resto[rd]) for rd in rondas],
                    color=NEUTRO, alpha=0.35, linewidth=0, label="resto de configuraciones (mín–máx)")
    ax.plot(rondas, [st.median(resto[rd]) for rd in rondas], color=TINTA_3, lw=1.5,
            label="resto de configuraciones (mediana)")

    p1 = sorted((int(r["ronda"]), float(r["t_admin"])) for r in grupos[("pacheco", 1)])
    ax.plot([x for x, _ in p1], [y for _, y in p1], color=SERIE["pacheco"]["color"],
            marker="o", markeredgecolor=SUPERFICIE, markeredgewidth=1.5,
            label="Bloques P=1 (primera corrida de la ronda)", zorder=3)
    for rd, y in p1:
        if rd in primeras:
            ax.annotate("tras el\ncalentamiento", (rd, y), xytext=(0, -26),
                        textcoords="offset points", ha="center", va="top", fontsize=8,
                        color=TINTA_2)
    for rd in primeras[1:]:
        ax.axvline(rd - 0.5, color=TINTA_3, lw=1, ls=":")
        ax.text(rd - 0.45, 0.95, "sesión 2", transform=ax.get_xaxis_transform(),
                fontsize=8, color=TINTA_3, va="top")
    ax.set_xticks(rondas)
    ax.set_xlabel("Ronda")
    ax.set_ylabel("Tiempo de administración (s)")
    ax.set_ylim(0.3, 0.9)
    ax.yaxis.set_major_formatter(fmt(2))
    ax.grid(axis="x", visible=False)
    ax.legend(loc="lower right", ncol=1)
    ax.set_title("El arranque de P=1 es más lento después de la pausa de 60 s entre rondas",
                 loc="left")
    fig.tight_layout()
    guardar(fig, "arranque_por_ronda", RESPALDO)


def main():
    os.makedirs(RESPALDO, exist_ok=True)
    validas, grupos, pes, est, sp, am = preparar()
    print(f"Figuras en {os.path.relpath(FIGURAS, an.RAIZ)}/")
    fig_corridas(validas, "t_total", "fig0a_corridas_total",
                 "Las 100 corridas del benchmark: tiempo total (M4 − M1)")
    fig_corridas(validas, "t_computo", "fig0b_corridas_computo",
                 "Las 100 corridas del benchmark: tiempo de cómputo (M3 − M2)")
    fig_linea_base()
    fig_integral()
    fig_evaluaciones()
    fig_evaluaciones("hilo")
    fig_tablas(pes, est, sp)
    fig_tiempo(pes, est)
    fig_speedup(pes, sp, est)
    fig_speedup(pes, sp, est, con_apuntes=False)
    fig_amdahl(validas, pes, est, am)
    fig_administracion(pes, est)
    fig_desviacion(pes, est)
    fig_rango(validas, pes, est)
    fig_eficiencia(pes, sp)
    fig_admin_ronda(validas, grupos)


if __name__ == "__main__":
    main()
