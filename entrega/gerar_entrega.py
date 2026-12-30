"""Gera os 3 ficheiros de entrega no Moodle (enunciado, secção 17; plano, ponto 5).

    aXXXXX-aXXXXX-aXXXXX-bd.sql   script único que recria a estrutura e os dados
    aXXXXX-aXXXXX-aXXXXX-app.zip  código-fonte das aplicações (só ficheiros versionados)
    aXXXXX-aXXXXX-aXXXXX-rel.pdf  relatório (cópia do PDF indicado em --relatorio)

Os números de aluno são sempre ordenados por ordem crescente. Antes de gerar,
corre entrega/verificar_regras.py e aborta se alguma regra falhar. No fim
escreve SHA256SUMS.txt para confirmar a integridade do que foi submetido.

Uso (a partir da raiz do repositório):
    python entrega/gerar_entrega.py --relatorio relatorio/main.pdf
    python entrega/gerar_entrega.py --sem-relatorio      # ensaio antes do relatório
"""

from __future__ import annotations

import argparse
import hashlib
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
NUMEROS_GRUPO: tuple[str, ...] = ("54272", "53628", "54709")

# Pastas e ficheiros da raiz que entram no app.zip (apenas se versionados no git)
INCLUIR_APP: tuple[str, ...] = (
    "app_a_produtores/", "app_b_lojas/", "app_c_consumidor_auditoria/",
    "common/", "loader/", "tests/", "csv/", "sql/",
    "README.md", "requirements.txt", "config.example.ini",
)
APLICACOES_ESPERADAS: tuple[str, ...] = (
    "app_a_produtores", "app_b_lojas", "app_c_consumidor_auditoria",
)
EXTENSOES_EXCLUIDAS: tuple[str, ...] = (".pdf", ".zip", ".png", ".bak", ".exe", ".pyc")


def prefixo(numeros: list[str]) -> str:
    return "-".join(f"a{n}" for n in sorted(numeros, key=int))


def gerar_bd_sql(destino: Path) -> None:
    """Expande as diretivas :r de sql/00_run_all.sql num único script T-SQL.

    O resultado corre no SSMS sem SQLCMD Mode. Os logins (10_logins.sql) ficam de
    fora porque exigem palavras-passe passadas por variável no momento da instalação.
    """
    pasta_sql = RAIZ / "sql"
    mestre = (pasta_sql / "00_run_all.sql").read_text(encoding="utf-8")
    # O comentário inicial descreve o uso com SQLCMD; é substituído pelo cabeçalho abaixo
    mestre = re.sub(r"^\s*/\*.*?\*/", "", mestre, count=1, flags=re.DOTALL)
    partes = [
        f"/* {destino.name}\n"
        " * Script único gerado por entrega/gerar_entrega.py a partir de sql/00_run_all.sql.\n"
        " * Recria a base de dados RastreabilidadeBD (estrutura, dados oficiais e seed).\n"
        " * Logins das aplicações: executar depois sql/10_logins.sql (SQLCMD Mode). */\n"
    ]
    for linha in mestre.splitlines():
        m = re.match(r"^\s*:r\s+(\S+)\s*$", linha)
        if m:
            nome = m.group(1)
            corpo = (pasta_sql / nome).read_text(encoding="utf-8").rstrip()
            partes.append(f"\n/* ===== {nome} ===== */\n{corpo}\nGO\n")
        elif re.match(r"^\s*:", linha):
            continue  # restantes diretivas SQLCMD (:on error exit)
        else:
            partes.append(linha + "\n")
    texto = "".join(partes)
    if re.search(r"^\s*:(r|setvar|on)\b|\$\(", texto, re.MULTILINE):
        raise SystemExit("bd.sql ainda contém diretivas/variáveis SQLCMD.")
    # BOM UTF-8 para o SSMS detetar corretamente os acentos e o '→'
    destino.write_text(texto, encoding="utf-8-sig", newline="\r\n")


def ficheiros_versionados() -> list[str]:
    saida = subprocess.run(
        ["git", "ls-files", "-z"], cwd=RAIZ, capture_output=True, check=True
    ).stdout.decode("utf-8")
    return [p for p in saida.split("\0") if p]


def gerar_app_zip(destino: Path, raiz_zip: str) -> list[str]:
    selecionados = [
        p for p in ficheiros_versionados()
        if p.startswith(INCLUIR_APP) and not p.lower().endswith(EXTENSOES_EXCLUIDAS)
    ]
    with zipfile.ZipFile(destino, "w", compression=zipfile.ZIP_DEFLATED) as z:
        for p in sorted(selecionados):
            origem = RAIZ / p
            arcname = f"{raiz_zip}/{p}"
            if origem.name == "Makefile":
                # Garante LF nos Makefiles mesmo quando o zip é gerado em Windows
                dados = origem.read_bytes().replace(b"\r\n", b"\n")
                z.writestr(arcname, dados)
            else:
                z.write(origem, arcname)
    return selecionados


def sha256(caminho: Path) -> str:
    h = hashlib.sha256()
    with caminho.open("rb") as f:
        for bloco in iter(lambda: f.read(1 << 16), b""):
            h.update(bloco)
    return h.hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--numeros", nargs=3, default=list(NUMEROS_GRUPO), metavar="N")
    ap.add_argument("--saida", type=Path, default=RAIZ / "dist")
    grupo = ap.add_mutually_exclusive_group(required=True)
    grupo.add_argument("--relatorio", type=Path, help="PDF final do relatório")
    grupo.add_argument("--sem-relatorio", action="store_true", help="ensaio sem o PDF")
    args = ap.parse_args()

    if subprocess.run([sys.executable, str(RAIZ / "entrega" / "verificar_regras.py")]).returncode:
        print("Entrega abortada: corrija as regras acima.")
        return 1

    pref = prefixo(args.numeros)
    args.saida.mkdir(parents=True, exist_ok=True)
    gerados: list[Path] = []

    bd = args.saida / f"{pref}-bd.sql"
    gerar_bd_sql(bd)
    gerados.append(bd)

    app = args.saida / f"{pref}-app.zip"
    incluidos = gerar_app_zip(app, f"{pref}-app")
    gerados.append(app)

    avisos: list[str] = []
    for nome in APLICACOES_ESPERADAS:
        if not any(p.startswith(nome + "/") for p in incluidos):
            avisos.append(f"{nome}/ não está no git: a aplicação não vai no zip")
    if args.relatorio:
        if not args.relatorio.is_file():
            print(f"Relatório não encontrado: {args.relatorio}")
            return 1
        rel = args.saida / f"{pref}-rel.pdf"
        if args.relatorio.resolve() != rel.resolve():
            shutil.copyfile(args.relatorio, rel)
        gerados.append(rel)
    else:
        avisos.append("relatório não incluído (--sem-relatorio): isto é só um ensaio")

    somas = args.saida / "SHA256SUMS.txt"
    somas.write_text("".join(f"{sha256(f)}  {f.name}\n" for f in gerados), encoding="utf-8")

    print(f"\nFicheiros gerados em {args.saida}:")
    for f in gerados:
        print(f"  {f.name:<32} {f.stat().st_size / 1024:8.1f} KiB")
    print(f"  {somas.name} (integridade)")
    print(f"  app.zip: {len(incluidos)} ficheiros")
    for a in avisos:
        print(f"AVISO: {a}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
