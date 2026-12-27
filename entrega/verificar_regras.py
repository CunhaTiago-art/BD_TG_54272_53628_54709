"""Verificação automática das regras de desenvolvimento (ponto 5 do plano de divisão).

Regras verificadas antes de gerar os ficheiros de entrega:
  R1  As 17 tabelas de domínio do modelo relacional existem com os nomes exatos.
  R2  Todo o SQL executado a partir de Python é parametrizado (sem f-strings,
      concatenação, % ou .format no texto SQL).
  R3  Nenhuma palavra-passe em claro nos ficheiros versionados no git.
  R4  RNF07: os módulos ui.py das aplicações nunca importam a camada de dados.

Uso (a partir da raiz do repositório):
    python entrega/verificar_regras.py

Devolve código 0 se todas as regras passarem e 1 caso contrário.
"""

from __future__ import annotations

import ast
import re
import subprocess
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent

# Esquema relacional final (docs/diagramas/esquema_relacional.md, secção 1)
TABELAS_DOMINIO: tuple[str, ...] = (
    "categoria", "produto", "empresa", "loja", "certificacao", "utilizador",
    "lote", "historico_estado_lote", "evento", "documento", "evento_documento",
    "rececao_loja", "venda", "bloco", "alerta", "notificacao", "auditoria_validacao",
)
# Tabelas técnicas aceites além das 17 de domínio (staging do RF01/RF05 e sessão)
PREFIXOS_TECNICOS: tuple[str, ...] = ("stg_",)
TABELAS_TECNICAS: tuple[str, ...] = ("erro_importacao", "segredo_sessao")

# Métodos que recebem texto SQL como primeiro argumento
METODOS_SQL: frozenset[str] = frozenset({
    "execute", "executemany", "executar", "executar_lote",
    "executar_sp_com_resultado", "consultar", "consultar_um", "consultar_todos",
})

# Exceções justificadas a R2: (ficheiro, excerto do SQL) -> justificação
EXCECOES_R2: dict[tuple[str, str], str] = {
    ("common/db.py", "EXECUTE AS USER"): (
        "EXECUTE AS não aceita parâmetros; o identificador é validado antes "
        "contra a lista branca ROLES_POR_UTILIZADOR_IMPERSONACAO."
    ),
}

# Padrões de palavras-passe em claro (valores literais, não marcadores)
PADROES_PASSWORD: tuple[re.Pattern[str], ...] = (
    re.compile(r"^[ \t]*(db_)?password[ \t]*=[ \t]*(?P<v>\S.*)$", re.IGNORECASE | re.MULTILINE),
    re.compile(r"\bPWD=(?P<v>[^;$\"'{}\s][^;\"']*)", re.IGNORECASE),
    re.compile(r"\bpassword[ \t]*:[ \t]*(?P<v>\S+)", re.IGNORECASE),
)
VALORES_PERMITIDOS = re.compile(
    r"^(\.\.\.|<.*>|\$\(.*\)|\{.*\}|os\.environ.*|None|\"\"|''|\*+|\[.*\]|getpass.*)$"
)
FICHEIROS_PROIBIDOS: tuple[str, ...] = ("config.ini", ".env", "CREDENCIAIS_LOCAIS.md")
EXTENSOES_TEXTO: tuple[str, ...] = (".py", ".sql", ".ini", ".md", ".txt", ".csv", ".tex", ".json")


def ficheiros_git() -> list[Path]:
    """Ficheiros versionados no git (o que pode acabar no GitHub público ou no zip)."""
    saida = subprocess.run(
        ["git", "ls-files", "-z"], cwd=RAIZ, capture_output=True, check=True
    ).stdout.decode("utf-8")
    return [RAIZ / p for p in saida.split("\0") if p]


def verificar_tabelas() -> list[str]:
    script = (RAIZ / "sql" / "01_criar_bd_e_tabelas.sql").read_text(encoding="utf-8")
    criadas = set(re.findall(r"CREATE\s+TABLE\s+dbo\.(\w+)", script, re.IGNORECASE))
    erros = [f"tabela de domínio em falta: {t}" for t in TABELAS_DOMINIO if t not in criadas]
    for t in sorted(criadas - set(TABELAS_DOMINIO)):
        if not (t.startswith(PREFIXOS_TECNICOS) or t in TABELAS_TECNICAS):
            erros.append(f"tabela não prevista no modelo relacional: {t}")
    return erros


def _sql_dinamico(no: ast.expr) -> bool:
    """True se o texto SQL for construído dinamicamente a partir de valores."""
    if isinstance(no, ast.JoinedStr):
        return any(isinstance(v, ast.FormattedValue) for v in no.values)
    if isinstance(no, ast.BinOp) and isinstance(no.op, (ast.Add, ast.Mod)):
        return not (isinstance(no.left, ast.Constant) and isinstance(no.right, ast.Constant))
    if isinstance(no, ast.Call) and isinstance(no.func, ast.Attribute):
        return no.func.attr == "format"
    return False


def verificar_sql_parametrizado(ficheiros: list[Path]) -> list[str]:
    erros: list[str] = []
    for f in ficheiros:
        if f.suffix != ".py" or not f.exists():
            continue
        rel = f.relative_to(RAIZ).as_posix()
        if rel.startswith("entrega/"):
            continue
        arvore = ast.parse(f.read_text(encoding="utf-8"), filename=rel)
        for no in ast.walk(arvore):
            if not (isinstance(no, ast.Call) and isinstance(no.func, ast.Attribute)):
                continue
            if no.func.attr not in METODOS_SQL or not no.args:
                continue
            arg = no.args[0]
            if not _sql_dinamico(arg):
                continue
            texto = ast.unparse(arg)
            if any(rel == fx and trecho in texto for (fx, trecho) in EXCECOES_R2):
                continue
            erros.append(f"{rel}:{no.lineno}: SQL dinâmico em .{no.func.attr}(): {texto[:80]}")
    return erros


def verificar_passwords(ficheiros: list[Path]) -> list[str]:
    erros: list[str] = []
    for f in ficheiros:
        rel = f.relative_to(RAIZ).as_posix()
        if Path(rel).name in FICHEIROS_PROIBIDOS:
            erros.append(f"{rel}: ficheiro de credenciais locais está versionado no git")
            continue
        if f.suffix.lower() not in EXTENSOES_TEXTO or not f.exists() or rel.startswith("entrega/"):
            continue
        texto = f.read_text(encoding="utf-8", errors="replace")
        for padrao in PADROES_PASSWORD:
            for m in padrao.finditer(texto):
                valor = m.group("v").strip().split("#")[0].strip().rstrip(",;")
                if not valor or VALORES_PERMITIDOS.match(valor):
                    continue
                if f.suffix == ".py" and not valor.startswith(("'", '"')):
                    continue  # nome de variável/expressão, não um literal
                linha = texto.count("\n", 0, m.start()) + 1
                erros.append(f"{rel}:{linha}: possível palavra-passe em claro")
    return erros


def verificar_rnf07() -> list[str]:
    erros: list[str] = []
    for ui in sorted(RAIZ.glob("app_*/ui.py")):
        rel = ui.relative_to(RAIZ).as_posix()
        for no in ast.walk(ast.parse(ui.read_text(encoding="utf-8"))):
            nomes: list[str] = []
            if isinstance(no, ast.Import):
                nomes = [a.name for a in no.names]
            elif isinstance(no, ast.ImportFrom):
                nomes = [no.module or ""] + [a.name for a in no.names]
            if any(n == "dados" or n.endswith(".dados") or n == "pyodbc" for n in nomes):
                erros.append(f"{rel}:{no.lineno}: a interface importa a camada de dados")
    return erros


def main() -> int:
    ficheiros = ficheiros_git()
    regras = [
        ("R1 nomes das 17 tabelas", verificar_tabelas()),
        ("R2 SQL parametrizado (pyodbc)", verificar_sql_parametrizado(ficheiros)),
        ("R3 sem palavras-passe em claro", verificar_passwords(ficheiros)),
        ("R4 RNF07 (ui.py sem dados.py)", verificar_rnf07()),
    ]
    falhou = False
    for nome, erros in regras:
        print(f"[{'OK ' if not erros else 'ERRO'}] {nome}")
        for e in erros:
            print(f"       - {e}")
        falhou |= bool(erros)
    return 1 if falhou else 0


if __name__ == "__main__":
    sys.exit(main())
