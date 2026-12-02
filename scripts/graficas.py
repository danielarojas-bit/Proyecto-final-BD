"""
graficas.py — Fase 4 · Dibuja las gráficas del README a partir de resultados/*.csv

Este script NO calcula nada: lee los CSV que exporta sql/10_exportar_resultados.sql
(donde ocurre todo el análisis, en SQL) y solo los dibuja.

Genera cada gráfica en dos versiones, clara y oscura (docs/img/*_light.png y
*_dark.png). El README usa <picture> para mostrar la que corresponda al tema
de GitHub de quien lo lee.

Uso (desde la raíz del repositorio):
    pip install matplotlib
    python scripts/graficas.py
"""
import csv
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager

RAIZ = Path(__file__).resolve().parent.parent
RESULTADOS = RAIZ / "resultados"
SALIDA = RAIZ / "docs" / "img"

# Paleta de referencia validada (claro / oscuro). Serie 1 = azul, serie 2 = naranja.
TEMAS = {
    "light": dict(surface="#ffffff", ink="#191919", ink2="#666666", grid="#e7e7e7",
                  axis="#c2c2c2", s1="#257de0", s2="#f47230"),
    "dark":  dict(surface="#191919", ink="#efefef", ink2="#9c9c9c", grid="#303030",
                  axis="#474747", s1="#338ced", s2="#e76624"),
}

# Tipografía: Inter si está instalada; si no, la sans del sistema.
_familias = {f.name for f in font_manager.fontManager.ttflist}
FUENTE = "Inter" if "Inter" in _familias else "DejaVu Sans"


def leer(nombre):
    with open(RESULTADOS / f"{nombre}.csv", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def estilo(ax, t, eje_valor="x"):
    """Ejes discretos: rejilla fina solo en el eje de valores, sin marco."""
    ax.set_facecolor(t["surface"])
    for lado in ("top", "right", "left", "bottom"):
        ax.spines[lado].set_visible(False)
    base = "left" if eje_valor == "x" else "bottom"
    ax.spines[base].set_visible(True)
    ax.spines[base].set_color(t["axis"])
    ax.grid(axis=eje_valor, color=t["grid"], linewidth=0.8)
    ax.set_axisbelow(True)
    ax.tick_params(colors=t["ink2"], labelsize=9, length=0)


def figura(t, ancho, alto, filas=1, columnas=1, **kw):
    fig, axes = plt.subplots(filas, columnas, figsize=(ancho, alto), dpi=150, **kw)
    fig.patch.set_facecolor(t["surface"])
    return fig, axes


def titulo(fig, t, texto, subtitulo):
    fig.text(0.01, 0.98, texto, ha="left", va="top", fontsize=13,
             fontweight="semibold", color=t["ink"])
    fig.text(0.01, 0.925, subtitulo, ha="left", va="top", fontsize=9.5, color=t["ink2"])


def guardar(fig, nombre, tema):
    fig.savefig(SALIDA / f"{nombre}_{tema}.png", facecolor=fig.get_facecolor())
    plt.close(fig)


def etiquetas_barras(ax, barras, valores, t, fmt="{:.1f}", horizontal=True):
    """Valor al final de cada barra, en tinta secundaria (no en el color de la serie)."""
    for b, v in zip(barras, valores):
        if horizontal:
            ax.text(b.get_width(), b.get_y() + b.get_height() / 2, " " + fmt.format(v),
                    va="center", ha="left", fontsize=8, color=t["ink2"])
        else:
            ax.text(b.get_x() + b.get_width() / 2, b.get_height(), fmt.format(v),
                    va="bottom", ha="center", fontsize=8.5, color=t["ink2"])


# ---------------------------------------------------------------------------
# 1. Alcaldías: tres criterios, tres rankings distintos (small multiples)
# ---------------------------------------------------------------------------
def g_alcaldias(t, tema):
    filas = leer("a1_alcaldias")                      # ya viene ordenado por hechos
    nombres = [f["alcaldia"] for f in filas][::-1]
    paneles = [
        ("pct_hechos", "% de los hechos", "{:.1f}"),
        ("victimas_100k_anual", "Víctimas por 100 mil hab. al año", "{:.0f}"),
        ("letalidad_pct", "Letalidad (%)", "{:.2f}"),
    ]
    fig, axes = figura(t, 12, 6.2, 1, 3, sharey=True)
    for ax, (col, rotulo, fmt) in zip(axes, paneles):
        valores = [float(f[col]) for f in filas][::-1]
        estilo(ax, t, "x")
        barras = ax.barh(nombres, valores, height=0.62, color=t["s1"])
        etiquetas_barras(ax, barras, valores, t, fmt)
        ax.set_title(rotulo, loc="left", fontsize=10, color=t["ink"], pad=8)
        ax.set_xlim(0, max(valores) * 1.22)
    axes[0].tick_params(axis="y", labelsize=9, colors=t["ink"])
    titulo(fig, t, "La alcaldía que encabeza depende de cómo se mida",
           "Hechos de tránsito con víctimas, CDMX 2018–2023 · ordenadas por número de hechos")
    fig.subplots_adjust(left=0.15, right=0.98, top=0.83, bottom=0.05, wspace=0.12)
    guardar(fig, "fig1_alcaldias", tema)


# ---------------------------------------------------------------------------
# 2. Tipo de persona usuaria: % de víctimas vs. % de muertes
# ---------------------------------------------------------------------------
def g_tipo_persona(t, tema):
    filas = sorted(leer("b1_tipo_persona"), key=lambda f: float(f["pct_victimas"]))
    nombres = [f["tipo_persona"].capitalize() for f in filas]
    victimas = [float(f["pct_victimas"]) for f in filas]
    muertes = [float(f["pct_fallecidas"]) for f in filas]
    y = range(len(nombres))
    h = 0.36
    fig, ax = figura(t, 8.5, 4.6)
    estilo(ax, t, "x")
    b1 = ax.barh([i + h / 2 + 0.02 for i in y], victimas, height=h, color=t["s1"], label="% de las víctimas")
    b2 = ax.barh([i - h / 2 - 0.02 for i in y], muertes, height=h, color=t["s2"], label="% de las muertes")
    etiquetas_barras(ax, b1, victimas, t)
    etiquetas_barras(ax, b2, muertes, t)
    ax.set_yticks(list(y), nombres, color=t["ink"], fontsize=10)
    ax.set_xlim(0, 50)
    leg = ax.legend(loc="lower right", frameon=False, fontsize=9)
    for txt in leg.get_texts():
        txt.set_color(t["ink2"])
    titulo(fig, t, "Los peatones son el 14 % de las víctimas, pero el 31 % de las muertes",
           "Víctimas por tipo de persona usuaria de la vía, CDMX 2020–2023")
    fig.subplots_adjust(left=0.16, right=0.97, top=0.82, bottom=0.08)
    guardar(fig, "fig2_tipo_persona", tema)


# ---------------------------------------------------------------------------
# 3. Letalidad por grupo de edad
# ---------------------------------------------------------------------------
def g_edad(t, tema):
    filas = [f for f in leer("b3_grupo_edad") if f["grupo_edad"] != "Sin dato"]
    grupos = [f["grupo_edad"] for f in filas]
    valores = [float(f["letalidad_pct"]) for f in filas]
    fig, ax = figura(t, 7.5, 4.2)
    estilo(ax, t, "y")
    barras = ax.bar(grupos, valores, width=0.62, color=t["s1"])
    etiquetas_barras(ax, barras, valores, t, "{:.2f} %", horizontal=False)
    ax.set_ylim(0, max(valores) * 1.18)
    ax.set_xlabel("Edad (años)", color=t["ink2"], fontsize=9)
    ax.tick_params(axis="x", colors=t["ink"], labelsize=10)
    titulo(fig, t, "A mayor edad, mayor probabilidad de morir en un hecho de tránsito",
           "Letalidad (% de víctimas que fallecen) por grupo de edad, CDMX 2018–2023")
    fig.subplots_adjust(left=0.08, right=0.98, top=0.8, bottom=0.14)
    guardar(fig, "fig3_edad", tema)


# ---------------------------------------------------------------------------
# 4. Hora del día: cuándo hay más hechos vs. cuándo son más letales
# ---------------------------------------------------------------------------
def g_hora(t, tema):
    filas = leer("d2_hora")
    horas = [int(f["hora"]) for f in filas]
    hechos = [int(f["hechos"]) for f in filas]
    letalidad = [float(f["letalidad_pct"]) for f in filas]
    fig, (a1, a2) = figura(t, 9, 5.6, 2, 1, sharex=True)
    for ax, valores, rotulo in ((a1, hechos, "Hechos registrados"),
                                (a2, letalidad, "Letalidad (%)")):
        estilo(ax, t, "y")
        ax.bar(horas, valores, width=0.72, color=t["s1"])
        ax.set_title(rotulo, loc="left", fontsize=10, color=t["ink"], pad=6)
    # Anotaciones encima de la barra destacada, sin cruzar otras barras
    a1.set_ylim(0, max(hechos) * 1.2)
    a2.set_ylim(0, max(letalidad) * 1.2)
    a1.text(8, hechos[8] * 1.04, "8 h: más hechos", ha="center", va="bottom",
            fontsize=8.5, color=t["ink2"])
    a2.text(4, letalidad[4] * 1.04, "4 h: 5.1 %", ha="center", va="bottom",
            fontsize=8.5, color=t["ink2"])
    a2.set_xticks(range(0, 24, 2))
    a2.set_xlabel("Hora del día", color=t["ink2"], fontsize=9)
    titulo(fig, t, "De madrugada ocurren menos hechos, pero son hasta 7 veces más letales",
           "Hechos y letalidad por hora del día, CDMX 2018–2023")
    fig.subplots_adjust(left=0.08, right=0.98, top=0.84, bottom=0.1, hspace=0.35)
    guardar(fig, "fig4_hora", tema)


# ---------------------------------------------------------------------------
# 5. Serie mensual: % de hechos con motocicleta
# ---------------------------------------------------------------------------
def g_moto(t, tema):
    filas = leer("d3_serie_mensual")
    meses = list(range(len(filas)))
    pct = [float(f["pct_con_moto"]) for f in filas]
    etiquetas = [f["mes"][:4] if f["mes"][5:7] == "01" else "" for f in filas]
    fig, ax = figura(t, 9, 4.2)
    estilo(ax, t, "y")
    ax.plot(meses, pct, color=t["s1"], linewidth=2)
    ax.set_xticks([i for i, e in enumerate(etiquetas) if e], [e for e in etiquetas if e])
    ax.set_ylim(0, 70)
    ax.set_ylabel("% de hechos con al menos una motocicleta", color=t["ink2"], fontsize=9)
    for i in (0, len(pct) - 1):
        ax.plot(meses[i], pct[i], "o", markersize=6, color=t["s1"],
                markeredgecolor=t["surface"], markeredgewidth=2)
        ax.text(meses[i], pct[i] + 3.5, f"{pct[i]:.1f} %", ha="center", fontsize=8.5, color=t["ink2"])
    titulo(fig, t, "La motocicleta pasó de estar en 1 de cada 3 hechos a 6 de cada 10",
           "Participación mensual de la motocicleta en los hechos registrados, CDMX 2018–2023")
    fig.subplots_adjust(left=0.09, right=0.97, top=0.8, bottom=0.1)
    guardar(fig, "fig5_motocicleta", tema)


# ---------------------------------------------------------------------------
# 6. Letalidad por clasificación de la vialidad
# ---------------------------------------------------------------------------
def g_vialidad(t, tema):
    filas = sorted(leer("e2_vialidad"), key=lambda f: float(f["letalidad_pct"]))
    nombres = [f["clasificacion_vialidad"].replace("VAC", "Acceso controlado").capitalize()
               .replace("Via ", "Vía ") for f in filas]
    valores = [float(f["letalidad_pct"]) for f in filas]
    fig, ax = figura(t, 8.5, 4.2)
    estilo(ax, t, "x")
    barras = ax.barh(nombres, valores, height=0.62, color=t["s1"])
    etiquetas_barras(ax, barras, valores, t, "{:.2f} %")
    ax.set_xlim(0, max(valores) * 1.18)
    ax.tick_params(axis="y", colors=t["ink"], labelsize=9.5)
    titulo(fig, t, "Las vías rápidas concentran los hechos más letales",
           "Letalidad (%) por clasificación de la vialidad, CDMX 2020–2023")
    fig.subplots_adjust(left=0.27, right=0.97, top=0.8, bottom=0.08)
    guardar(fig, "fig6_vialidad", tema)


if __name__ == "__main__":
    SALIDA.mkdir(parents=True, exist_ok=True)
    plt.rcParams["font.family"] = FUENTE
    for tema, t in TEMAS.items():
        for g in (g_alcaldias, g_tipo_persona, g_edad, g_hora, g_moto, g_vialidad):
            g(t, tema)
    print(f"Gráficas guardadas en {SALIDA}")
