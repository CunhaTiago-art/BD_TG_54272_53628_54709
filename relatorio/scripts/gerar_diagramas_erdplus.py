"""Desenha (Graphviz) os diagramas do relatório a partir dos ficheiros .erdplus do grupo.

Lê docs/diagramas/*.erdplus e escreve em relatorio/figuras/:
  - der_v1.pdf, der_v2.pdf, der_v3.pdf  (DER conceptual: entidades, relacionamentos e cardinalidades)
  - esquema_relacional.pdf               (17 tabelas, colunas, PK, FK e chaves únicas)

Uso (a partir da raiz do repositório):
    python relatorio/scripts/gerar_diagramas_erdplus.py
"""

from __future__ import annotations

import html
import json
import subprocess
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
ORIGEM = RAIZ / "docs" / "diagramas"
DESTINO = RAIZ / "relatorio" / "figuras"

CARD = {("Mandatory", "One"): "1", ("Optional", "One"): "0..1",
        ("Mandatory", "Many"): "1..N", ("Optional", "Many"): "0..N"}


def _card(d: dict) -> str:
    return CARD.get((d.get("minCardinality"), d.get("maxCardinality")), "?")


def der(ficheiro: str, saida: str, com_atributos: bool) -> None:
    """Desenha o DER nas posições guardadas no próprio .erdplus (a disposição do ERDPlus)."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Ellipse, FancyBboxPatch, Polygon

    dados = json.loads((ORIGEM / ficheiro).read_text(encoding="utf-8"))["data"]
    nos = {n["id"]: n for n in dados["nodes"] if com_atributos or n["type"] != "Attribute"}

    todos = {n["id"]: n for n in dados["nodes"]}

    def caixa(n):
        """Posição absoluta: os atributos guardam a posição relativa à entidade (parentId)."""
        w = n.get("measured", {}).get("width", 100)
        h = n.get("measured", {}).get("height", 50)
        x, y = n["position"]["x"], n["position"]["y"]
        pai = todos.get(n.get("parentId", ""))
        if pai is not None:
            x, y = x + pai["position"]["x"], y + pai["position"]["y"]
        return x, y, w, h

    def centro(n):
        x, y, w, h = caixa(n)
        return x + w / 2, y + h / 2

    xs = [caixa(n)[0] for n in nos.values()] + [caixa(n)[0] + caixa(n)[2] for n in nos.values()]
    ys = [caixa(n)[1] for n in nos.values()] + [caixa(n)[1] + caixa(n)[3] for n in nos.values()]
    larg, alt = max(xs) - min(xs) + 80, max(ys) - min(ys) + 80
    escala = 16 / max(larg, alt)
    fig, ax = plt.subplots(figsize=(larg * escala, alt * escala))
    ax.set_xlim(min(xs) - 40, max(xs) + 40)
    ax.set_ylim(max(ys) + 40, min(ys) - 40)  # o eixo y do ERDPlus cresce para baixo
    ax.axis("off")
    fs = 7.5
    pt_por_unidade = escala * 72  # pontos tipográficos por unidade do ERDPlus

    def letra(texto: str, largura: float, maximo: float) -> float:
        """Tamanho de letra para o texto caber na largura da forma (≈0.6 em por carácter)."""
        return min(maximo, 0.92 * largura * pt_por_unidade / (0.6 * max(len(texto), 1)))

    for e in dados["edges"]:
        a, b = nos.get(e["source"]), nos.get(e["target"])
        if a is None or b is None:
            continue
        (x1, y1), (x2, y2) = centro(a), centro(b)
        atributo = "Attribute" in (a["type"], b["type"])
        ax.plot([x1, x2], [y1, y2], color="#90A4AE" if atributo else "#455A64", lw=0.6 if atributo else 0.9, zorder=1)
        if not atributo and "minCardinality" in e.get("data", {}):
            ent = b if b["type"] == "Entity" else a
            ex, ey = centro(ent)
            rx, ry = (x1, y1) if ent is b else (x2, y2)
            tx, ty = ex + (rx - ex) * 0.22, ey + (ry - ey) * 0.22
            ax.text(tx, ty, _card(e["data"]), fontsize=fs - 1, ha="center", va="center", zorder=4,
                    bbox=dict(boxstyle="round,pad=0.1", fc="white", ec="none"))

    for n in nos.values():
        x, y, w, h = caixa(n)
        cx, cy = x + w / 2, y + h / 2
        rotulo = n["data"]["label"]
        if n["type"] == "Entity":
            ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="square,pad=0", fc="#DCE9F5", ec="#1F4E79", lw=1.2, zorder=3))
            ax.text(cx, cy, rotulo, ha="center", va="center", fontsize=letra(rotulo, w, fs + 0.5), weight="bold", zorder=5)
        elif n["type"] == "Relationship":
            ax.add_patch(Polygon([(cx, y), (x + w, cy), (cx, y + h), (x, cy)], closed=True, fc="#FCE9D6", ec="#B85C00", lw=1, zorder=3))
            ax.text(cx, cy, rotulo, ha="center", va="center", fontsize=letra(rotulo, w * 0.75, fs - 1), zorder=5)
        else:
            ax.add_patch(Ellipse((cx, cy), w, h, fc="white", ec="#607D8B", lw=0.7, zorder=3))
            chave = n["data"].get("types", {}).get("Unique")
            ax.text(cx, cy, rotulo, ha="center", va="center", fontsize=letra(rotulo, w * 0.85, fs - 1.5),
                    weight="bold" if chave else "normal", zorder=5)
    DESTINO.mkdir(parents=True, exist_ok=True)
    fig.savefig(DESTINO / saida, bbox_inches="tight", pad_inches=0.05)
    plt.close(fig)


def relacional(ficheiro: str, saida: str) -> None:
    dados = json.loads((ORIGEM / ficheiro).read_text(encoding="utf-8"))["data"]
    fks: dict[str, set[str]] = {}
    for e in dados["edges"]:
        for c in e.get("data", {}).get("foreignKeyProps", {}).get("columns", []):
            fks.setdefault(e["target"], set()).add(c.get("name") or c.get("id"))
    linhas = [
        "digraph G {",
        '  graph [rankdir=LR, splines=true, nodesep=0.35, ranksep=1.1, fontname="Helvetica"];',
        '  node [shape=plain, fontname="Helvetica", fontsize=9];',
        '  edge [color="#455A64", arrowsize=0.6];',
    ]
    for n in dados["nodes"]:
        tabela = n["data"]["label"]
        linhas_html = [f'<TR><TD BGCOLOR="#1F4E79"><FONT COLOR="white"><B>{tabela}</B></FONT></TD></TR>']
        for c in n["data"]["columns"]:
            nome = html.escape(c["name"])
            marca = []
            if c.get("isPrimaryKey"):
                nome = f"<U><B>{nome}</B></U>"
                marca.append("PK")
            if c["name"] in fks.get(n["id"], set()) or c.get("isForeignKey"):
                marca.append("FK")
            if c.get("isUnique"):
                marca.append("UK")
            sufixo = f' <FONT COLOR="#555555">({", ".join(marca)})</FONT>' if marca else ""
            linhas_html.append(f'<TR><TD ALIGN="LEFT">{nome}{sufixo}</TD></TR>')
        corpo = "".join(linhas_html)
        linhas.append(f'  "{n["id"]}" [label=<<TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" CELLPADDING="2">{corpo}</TABLE>>];')
    for e in dados["edges"]:
        linhas.append(f'  "{e["source"]}" -> "{e["target"]}";')
    linhas.append("}")
    _desenhar("\n".join(linhas), saida)


def _desenhar(fonte: str, saida: str) -> None:
    DESTINO.mkdir(parents=True, exist_ok=True)
    subprocess.run(["dot", "-Tpdf", "-o", str(DESTINO / saida)], input=fonte.encode("utf-8"), check=True)


if __name__ == "__main__":
    der("der_v1_nucleo.erdplus", "der_v1.pdf", com_atributos=True)
    der("der_v2_bookledger_alertas.erdplus", "der_v2.pdf", com_atributos=True)
    der("der_v3_final.erdplus", "der_v3.pdf", com_atributos=True)
    relacional("esquema_relacional_final.erdplus", "esquema_relacional.pdf")
    print("Diagramas gerados em", DESTINO)
