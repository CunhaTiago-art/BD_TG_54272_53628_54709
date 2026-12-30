"""Prepara os scripts SQL incluídos nos apêndices do relatório (capítulo 14).

O pacote listings do pdflatex não aceita todos os caracteres UTF-8 dos comentários
(acentos, setas, travessões). Este script escreve em relatorio/apendices/ cópias
só em ASCII (acentos removidos, símbolos trocados por equivalentes) de:
  - 01_criar_bd_e_tabelas.sql  (completo: base de dados, tabelas e restrições)
  - 08_excerto.sql             (excerto do povoamento a partir dos CSV oficiais)
  - 09_excerto.sql             (excerto do povoamento complementar: utilizadores)

Uso (a partir da raiz do repositório):
    python relatorio/scripts/gerar_apendices.py
"""

from __future__ import annotations

import unicodedata
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
DESTINO = RAIZ / "relatorio" / "apendices"

SIMBOLOS = {
    "→": "->", "←": "<-", "⟷": "<->", "↔": "<->", "≥": ">=", "≤": "<=", "≠": "<>",
    "—": "-", "–": "-", "…": "...", "·": "-", "°": "o", "“": '"', "”": '"',
    "‘": "'", "’": "'", "×": "x", "º": "o", "ª": "a", "•": "-", "✓": "OK",
}


def para_ascii(texto: str) -> str:
    saida = []
    for c in texto:
        if ord(c) < 128:
            saida.append(c)
        elif c in SIMBOLOS:
            saida.append(SIMBOLOS[c])
        else:
            base = unicodedata.normalize("NFKD", c).encode("ascii", "ignore").decode("ascii")
            saida.append(base or "?")
    return "".join(saida)


def linhas(nome: str) -> list[str]:
    return (RAIZ / "sql" / nome).read_text(encoding="utf-8-sig").splitlines()


def excerto(nome: str, intervalos: list[tuple[int, int]], nota: str) -> str:
    todas = linhas(nome)
    partes = [f"-- {nota}"]
    for ini, fim in intervalos:
        partes.append(f"-- ... (linhas {ini} a {fim} de sql/{nome})")
        partes.extend(todas[ini - 1:fim])
    partes.append("-- ...")
    return "\n".join(partes) + "\n"


if __name__ == "__main__":
    DESTINO.mkdir(parents=True, exist_ok=True)
    (DESTINO / "01_criar_bd_e_tabelas.sql").write_text(
        para_ascii("\n".join(linhas("01_criar_bd_e_tabelas.sql")) + "\n"), encoding="ascii")
    (DESTINO / "08_excerto.sql").write_text(para_ascii(excerto(
        "08_dados_csv_oficiais.sql", [(43, 59), (130, 137), (142, 158), (163, 172), (532, 540)],
        "Excerto: carga dos CSV oficiais pelas tabelas de staging e pelos sp_importar_*")), encoding="ascii")
    (DESTINO / "09_excerto.sql").write_text(para_ascii(excerto(
        "09_seed_complementar.sql", [(1, 12), (20, 80)],
        "Excerto: povoamento complementar (19 utilizadores, só com hash PBKDF2)")), encoding="ascii")
    print("Apêndices gerados em", DESTINO)
