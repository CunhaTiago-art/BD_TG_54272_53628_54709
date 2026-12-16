"""Ligação parametrizada a Microsoft SQL Server via pyodbc (RNF03 / RNF07).

Âmbito estrito do Elemento 1 (Aplicação A — perfil Operador / role rl_operador).
Nunca guarda palavras-passe em claro; lê credenciais de config.ini ou variáveis
de ambiente e garante fecho seguro de cursores e drenagem de result sets.
"""

from __future__ import annotations

import configparser
import os
import re
from pathlib import Path
from typing import Any, Sequence

try:
    import pyodbc
except ImportError:  # pragma: no cover - tratado em tempo de execução se faltar pyodbc
    pyodbc = None  # type: ignore[assignment]

RAIZ_PROJETO = Path(__file__).resolve().parent.parent
CAMINHO_CONFIG_PADRAO = RAIZ_PROJETO / "config.ini"

DRIVERS_PREFERIDOS = (
    "ODBC Driver 18 for SQL Server",
    "ODBC Driver 17 for SQL Server",
    "SQL Server Native Client 11.0",
    "SQL Server",
)


class ErroBaseDados(Exception):
    """Erro operacional ou de integridade devolvido pela base de dados."""

    def __init__(self, mensagem: str, causa: Exception | None = None) -> None:
        super().__init__(mensagem)
        self.causa = causa


class ErroConfiguracao(ErroBaseDados):
    """Erro de configuração de ligação ou credenciais em falta."""


_RE_IDENTIFICADOR_SQL = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def _escapar_valor_odbc(valor: str) -> str:
    """Envolve valores com caracteres especiais ODBC em chavetas, escapando '}'."""
    if any(ch in valor for ch in (";", "{", "}", " ")):
        return "{" + valor.replace("}", "}}") + "}"
    return valor


def _parse_bool_ini(valor: str, padrao: bool) -> bool:
    texto = (valor or "").strip().lower()
    if texto in ("1", "true", "yes", "sim", "on"):
        return True
    if texto in ("0", "false", "no", "nao", "não", "off"):
        return False
    return padrao


def carregar_config(caminho: Path | str | None = None) -> configparser.ConfigParser:
    """Carrega config.ini (ou caminho indicado / BOOKLEDGER_CONFIG)."""
    if caminho is not None:
        ficheiro = Path(caminho)
    elif os.environ.get("BOOKLEDGER_CONFIG"):
        ficheiro = Path(os.environ["BOOKLEDGER_CONFIG"])
    else:
        ficheiro = CAMINHO_CONFIG_PADRAO

    if not ficheiro.is_file():
        raise ErroConfiguracao(
            f"Ficheiro de configuração não encontrado: {ficheiro}\n"
            "Copie config.example.ini para config.ini e preencha o servidor SQL Server "
            "e a palavra-passe do login app_operador."
        )

    cfg = configparser.ConfigParser(interpolation=None)
    cfg.read(ficheiro, encoding="utf-8")

    if not cfg.has_section("sqlserver"):
        raise ErroConfiguracao(
            f"Secção [sqlserver] em falta no ficheiro de configuração: {ficheiro}"
        )
    return cfg


def _selecionar_driver(driver_configurado: str) -> str:
    if pyodbc is None:
        raise ErroBaseDados(
            "O módulo 'pyodbc' não está instalado. Execute: pip install -r requirements.txt"
        )

    disponiveis = list(pyodbc.drivers())
    driver_cfg = driver_configurado.strip()

    if driver_cfg:
        if not disponiveis or driver_cfg in disponiveis:
            return driver_cfg

    for candidato in DRIVERS_PREFERIDOS:
        if candidato in disponiveis:
            return candidato

    if driver_cfg:
        return driver_cfg

    raise ErroConfiguracao(
        "Nenhum driver ODBC para Microsoft SQL Server foi detetado neste sistema. "
        "Instale o 'ODBC Driver 18 for SQL Server' (ou 17)."
    )


def _obter_modo_autenticacao(cfg: configparser.ConfigParser) -> str:
    modo = (
        os.environ.get("BOOKLEDGER_DB_AUTH", "").strip().lower()
        or cfg["sqlserver"].get("autenticacao", "sql").strip().lower()
        or "sql"
    )
    if modo not in ("sql", "windows"):
        raise ErroConfiguracao(
            f"Valor inválido para 'autenticacao' em [sqlserver]: '{modo}'. Use 'sql' ou 'windows'."
        )
    return modo


def _obter_db_user(cfg: configparser.ConfigParser, secao_credenciais: str = "operador") -> str:
    if not cfg.has_section(secao_credenciais):
        raise ErroConfiguracao(f"Secção [{secao_credenciais}] em falta em config.ini.")
    db_user = (
        os.environ.get("BOOKLEDGER_DB_USER_OPERADOR", "").strip()
        or cfg[secao_credenciais].get("db_user", "").strip()
    )
    if not db_user:
        raise ErroConfiguracao(
            f"O campo 'db_user' em [{secao_credenciais}] é obrigatório (ex.: app_operador)."
        )
    return db_user


def construir_connection_string(
    cfg: configparser.ConfigParser,
    secao_credenciais: str = "operador",
) -> str:
    """Constrói a string de ligação ODBC para o perfil Operador sem hardcoding."""
    sec_sql = cfg["sqlserver"]
    driver = _selecionar_driver(sec_sql.get("driver", ""))
    servidor = sec_sql.get("servidor", "").strip()
    porta = sec_sql.get("porta", "").strip()
    base_dados = sec_sql.get("base_dados", "RastreabilidadeBD").strip()
    encrypt = _parse_bool_ini(sec_sql.get("encrypt", "yes"), True)
    trust_cert = _parse_bool_ini(sec_sql.get("trust_server_certificate", "yes"), True)
    modo_auth = _obter_modo_autenticacao(cfg)

    if not servidor:
        raise ErroConfiguracao("O campo 'servidor' em [sqlserver] é obrigatório.")
    if not base_dados:
        raise ErroConfiguracao("O campo 'base_dados' em [sqlserver] é obrigatório.")

    # Evita o erro SERVER=localhost\SQLEXPRESS, quando a porta está vazia
    destino_servidor = f"{servidor},{porta}" if porta else servidor
    db_user = _obter_db_user(cfg, secao_credenciais=secao_credenciais)

    partes = [
        f"DRIVER={{{driver}}}",
        f"SERVER={destino_servidor}",
        f"DATABASE={base_dados}",
    ]

    if modo_auth == "windows":
        partes.append("Trusted_Connection=yes")
    else:
        sec_cred = cfg[secao_credenciais]
        db_password = (
            os.environ.get("BOOKLEDGER_DB_PWD_OPERADOR", "")
            or sec_cred.get("db_password", "")
        )
        if not db_password:
            raise ErroConfiguracao(
                "Palavra-passe do login SQL em falta. Preencha 'db_password' em "
                f"[{secao_credenciais}] no config.ini local ou defina a variável de ambiente "
                "BOOKLEDGER_DB_PWD_OPERADOR."
            )
        partes.append(f"UID={_escapar_valor_odbc(db_user)}")
        partes.append(f"PWD={_escapar_valor_odbc(db_password)}")

    partes.extend(
        [
            f"Encrypt={'yes' if encrypt else 'no'}",
            f"TrustServerCertificate={'yes' if trust_cert else 'no'}",
            "APP=BookLedger-AppA",
        ]
    )
    return ";".join(partes) + ";"


def extrair_mensagem_sql(exc: Exception) -> str:
    """Extrai uma mensagem legível em PT-PT a partir de uma exceção pyodbc."""
    texto_bruto = ""
    if hasattr(exc, "args") and exc.args:
        if len(exc.args) >= 2 and isinstance(exc.args[1], str):
            texto_bruto = exc.args[1]
        else:
            texto_bruto = " ".join(str(a) for a in exc.args if a is not None)
    else:
        texto_bruto = str(exc)

    # Remove prefixos técnicos do driver ODBC ([42000] [Microsoft][ODBC ...][SQL Server])
    limpo = re.sub(r"^(?:\[[^\]]*\]\s*)+", "", texto_bruto).strip()
    # Remove sufixos técnicos como (50000) (SQLExecDirectW)
    limpo = re.sub(r"\s*\(\d+\)\s*\(SQL\w+\)\s*$", "", limpo).strip()
    # Caso haja múltiplas mensagens separadas por ; [Microsoft]...
    limpo = re.split(r";\s*\[", limpo, maxsplit=1)[0].strip()

    if "Login failed for user" in texto_bruto or "(18456)" in texto_bruto:
        return (
            "Falha de autenticação no SQL Server para o login configurado. "
            "Verifique db_user/db_password em config.ini (sql/10_logins.sql) ou, se a instância "
            "local estiver em modo Windows Authentication Only, ative Mixed Mode no SQL Server "
            "ou configure 'autenticacao = windows' em [sqlserver]."
        )
    if "SSL Provider" in texto_bruto or "certificado" in texto_bruto.lower():
        return (
            "Erro de certificado TLS/SSL ao ligar ao SQL Server. "
            "Confirme 'trust_server_certificate = yes' em [sqlserver] no config.ini."
        )
    if "Data source name not found" in texto_bruto or "[IM002]" in texto_bruto:
        return (
            "Driver ODBC para SQL Server não encontrado. "
            "Verifique o campo 'driver' em config.ini (ex.: ODBC Driver 18 for SQL Server)."
        )
    if (
        "Named Pipes Provider" in texto_bruto
        or "TCP Provider" in texto_bruto
        or "Login timeout expired" in texto_bruto
        or "Error Locating Server" in texto_bruto
    ):
        return (
            "Não foi possível contactar o servidor SQL Server. "
            "Verifique se o serviço SQL Server está ativo e se o campo 'servidor' em config.ini está correto."
        )
    if (
        "The SELECT permission was denied" in texto_bruto
        or "The EXECUTE permission was denied" in texto_bruto
        or "The UPDATE permission was denied" in texto_bruto
        or "The DELETE permission was denied" in texto_bruto
        or "The INSERT permission was denied" in texto_bruto
    ):
        return (
            "Acesso recusado pela base de dados (privilégios mínimos da role rl_operador)."
        )
    if "Violation of UNIQUE KEY constraint" in texto_bruto or "(2627)" in texto_bruto or "(2601)" in texto_bruto:
        return "Operação recusada: já existe um registo duplicado com este identificador único."
    if "conflicted with the CHECK constraint" in texto_bruto:
        return "Os dados introduzidos violam uma restrição de integridade da base de dados."
    if "conflicted with the FOREIGN KEY constraint" in texto_bruto:
        return "Referência inválida: o registo associado não existe na base de dados."

    # Remove códigos técnicos residuais caso alguma mensagem de sistema ainda os inclua
    limpo = re.sub(r"\s*\(\d+\)\s*$", "", limpo).strip()
    return limpo or "Erro inesperado na comunicação com o SQL Server."


class LigacaoBD:
    """Encapsula uma ligação pyodbc mantendo o SESSION_CONTEXT assinado na sessão."""

    def __init__(self, conn: Any, impersonado: bool = False) -> None:
        self._conn = conn
        self._impersonado = impersonado
        self._fechada = False

    @property
    def ativa(self) -> bool:
        return not self._fechada and self._conn is not None

    def __enter__(self) -> "LigacaoBD":
        return self

    def __exit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
        self.fechar()

    def fechar(self) -> None:
        """Fecha a ligação de forma idempotente sem propagar erros de rede no fecho."""
        if self._fechada:
            return
        self._fechada = True
        if self._conn is not None:
            if self._impersonado:
                try:
                    cur = self._conn.cursor()
                    try:
                        cur.execute("REVERT;")
                    finally:
                        cur.close()
                except Exception:
                    pass
                finally:
                    self._impersonado = False
            try:
                self._conn.close()
            except Exception:
                pass
            finally:
                self._conn = None

    def _garantir_ativa(self) -> Any:
        if not self.ativa:
            raise ErroBaseDados("A ligação à base de dados já foi encerrada.")
        return self._conn

    @staticmethod
    def _drenar_conjuntos(cur: Any) -> None:
        while True:
            try:
                if not cur.nextset():
                    break
            except Exception:
                break

    @staticmethod
    def _linhas_para_dicts(cur: Any) -> list[dict[str, Any]]:
        if cur.description is None:
            return []
        colunas = [col[0] for col in cur.description]
        return [dict(zip(colunas, row)) for row in cur.fetchall()]

    def consultar(self, sql: str, params: Sequence[Any] = ()) -> list[dict[str, Any]]:
        """Executa uma consulta SELECT parametrizada e devolve lista de dicionários."""
        conn = self._garantir_ativa()
        cur = conn.cursor()
        try:
            cur.execute(sql, tuple(params))
            while cur.description is None and cur.nextset():
                pass
            linhas = self._linhas_para_dicts(cur)
            self._drenar_conjuntos(cur)
            return linhas
        except Exception as exc:
            raise ErroBaseDados(extrair_mensagem_sql(exc), causa=exc) from exc
        finally:
            try:
                cur.close()
            except Exception:
                pass

    def consultar_um(self, sql: str, params: Sequence[Any] = ()) -> dict[str, Any] | None:
        """Executa uma consulta parametrizada e devolve apenas a primeira linha."""
        linhas = self.consultar(sql, params)
        return linhas[0] if linhas else None

    def executar_sp_com_resultado(
        self,
        sql: str,
        params: Sequence[Any] = (),
    ) -> list[dict[str, Any]]:
        """Invoca um Stored Procedure parametrizado e devolve o seu conjunto de resultados."""
        return self.consultar(sql, params)

    def executar(self, sql: str, params: Sequence[Any] = ()) -> int:
        """Executa uma instrução SQL parametrizada (DML ou SP sem resultado tabular)."""
        conn = self._garantir_ativa()
        cur = conn.cursor()
        try:
            cur.execute(sql, tuple(params))
            rowcount = cur.rowcount
            self._drenar_conjuntos(cur)
            return rowcount
        except Exception as exc:
            raise ErroBaseDados(extrair_mensagem_sql(exc), causa=exc) from exc
        finally:
            try:
                cur.close()
            except Exception:
                pass

    def executar_lote(self, sql: str, lista_params: Sequence[Sequence[Any]]) -> int:
        """Executa inserções/atualizações parametrizadas em lote (ex.: dbo.stg_eventos)."""
        if not lista_params:
            return 0
        conn = self._garantir_ativa()
        cur = conn.cursor()
        try:
            try:
                cur.fast_executemany = True
            except Exception:
                pass
            cur.executemany(sql, [tuple(p) for p in lista_params])
            rowcount = cur.rowcount
            self._drenar_conjuntos(cur)
            return rowcount
        except Exception as exc:
            raise ErroBaseDados(extrair_mensagem_sql(exc), causa=exc) from exc
        finally:
            try:
                cur.close()
            except Exception:
                pass


def abrir_ligacao(
    caminho_config: Path | str | None = None,
    secao_credenciais: str = "operador",
) -> LigacaoBD:
    """Abre uma ligação SQL Server com autocommit=True (compatível com SPs transacionais)."""
    if pyodbc is None:
        raise ErroBaseDados(
            "O módulo 'pyodbc' não está instalado. Execute: pip install -r requirements.txt"
        )

    cfg = carregar_config(caminho_config)
    modo_auth = _obter_modo_autenticacao(cfg)
    db_user = _obter_db_user(cfg, secao_credenciais=secao_credenciais)
    conn_str = construir_connection_string(cfg, secao_credenciais=secao_credenciais)
    timeout_str = cfg["sqlserver"].get("timeout", "10").strip()
    try:
        timeout = max(1, int(timeout_str))
    except ValueError:
        timeout = 10

    # Desativa pooling ODBC para garantir isolamento total de SESSION_CONTEXT e EXECUTE AS
    pyodbc.pooling = False

    try:
        conn = pyodbc.connect(conn_str, autocommit=True, timeout=timeout)
    except Exception as exc:
        raise ErroBaseDados(extrair_mensagem_sql(exc), causa=exc) from exc

    bd = LigacaoBD(conn, impersonado=False)
    if modo_auth == "windows":
        # Reduz os privilégios da ligação Windows local para o utilizador de aplicação (rl_operador)
        if not _RE_IDENTIFICADOR_SQL.match(db_user):
            bd.fechar()
            raise ErroConfiguracao(f"Nome de utilizador SQL inválido em db_user: '{db_user}'.")
        try:
            bd.executar(f"EXECUTE AS USER = N'{db_user}';")
            bd._impersonado = True
        except Exception as exc:
            bd.fechar()
            raise ErroBaseDados(
                f"Não foi possível aplicar privilégios mínimos via EXECUTE AS USER = '{db_user}'. "
                "Confirme que executou sql/10_logins.sql nesta base de dados.",
                causa=exc,
            ) from exc

    return bd
