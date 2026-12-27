"""Camada de acesso a dados da Aplicação C — Consumidor e Auditoria (RNF07).

É o único módulo da aplicação que contém SQL. Usa apenas consultas parametrizadas e
os objetos concedidos em sql/07_seguranca.sql:
  - DadosConsumidor: role rl_consumidor (leitura das vistas públicas e sp_validar_lote);
  - DadosAdmin: role rl_admin (validações, auditoria, estatísticas e utilizadores);
  - DadosFraude: ligação privilegiada à parte, só para a demonstração de fraude.
"""

from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from pathlib import Path
from typing import Any

from common.db import (
    ErroBaseDados,
    ErroConfiguracao,
    LigacaoBD,
    carregar_config,
    construir_connection_string,
    extrair_mensagem_sql,
)

try:
    import pyodbc
except ImportError:  # pragma: no cover - tratado ao abrir a ligação
    pyodbc = None  # type: ignore[assignment]

SECAO_FRAUDE = "fraude"


def _padrao_like(texto: str) -> str:
    """Padrão LIKE com os carateres especiais escapados (pesquisa literal)."""
    escapado = texto.replace("[", "[[]").replace("%", "[%]").replace("_", "[_]")
    return f"%{escapado}%"


class DadosConsumidor:
    """Consultas permitidas ao perfil Consumidor (e reutilizadas pelo Administrador)."""

    def __init__(self, bd: LigacaoBD) -> None:
        self._bd = bd

    def hora_servidor(self) -> datetime:
        """Hora atual do SQL Server, arredondada ao segundo como as colunas DATETIME2(0)."""
        linha = self._bd.consultar_um("SELECT CAST(SYSDATETIME() AS DATETIME2(0)) AS agora")
        assert linha is not None
        return linha["agora"]

    def perfil_da_conta(self, username: str) -> str | None:
        """Perfil da conta, se for compatível com a role desta ligação (senão, None)."""
        linha = self._bd.consultar_um("EXEC dbo.sp_obter_parametros_auth @username = ?", (username,))
        return None if linha is None else str(linha["perfil"]).strip()

    # ------------------------------------------------------------------
    # RF09 — Rastreabilidade
    # ------------------------------------------------------------------
    def pesquisar_lotes(self, termo: str | None) -> list[dict[str, Any]]:
        """Lotes cujo código, EAN ou nome do produto contêm o termo (todos, se vazio)."""
        sql = """
            SELECT
                id_lote, codigo_lote, codigo_ean, nome_produto, categoria, unidade,
                conservacao, temp_min, temp_max, gln_produtor, nome_produtor,
                pais_origem, data_producao, data_validade, quantidade_inicial,
                estado, total_blocos
            FROM dbo.v_lotes_publico
            WHERE ? IS NULL
               OR codigo_lote  LIKE ?
               OR codigo_ean   LIKE ?
               OR nome_produto LIKE ?
            ORDER BY codigo_lote
        """
        padrao = _padrao_like(termo) if termo else None
        return self._bd.consultar(sql, (termo, padrao, padrao, padrao))

    def obter_lote(self, id_lote: int) -> dict[str, Any] | None:
        sql = """
            SELECT
                id_lote, codigo_lote, codigo_ean, nome_produto, categoria, unidade,
                conservacao, temp_min, temp_max, gln_produtor, nome_produtor,
                pais_origem, data_producao, data_validade, quantidade_inicial,
                estado, total_blocos
            FROM dbo.v_lotes_publico
            WHERE id_lote = ?
        """
        return self._bd.consultar_um(sql, (id_lote,))

    def obter_cronologia(self, id_lote: int) -> list[dict[str, Any]]:
        """Linha cronológica completa do lote (vista obrigatória v_rastreabilidade_lote)."""
        sql = """
            SELECT
                id_evento, ordem_lote, tipo_evento, data_hora,
                id_empresa, gln_entidade, nome_entidade, tipo_entidade,
                pais_entidade, cidade_entidade, localizacao, latitude, longitude,
                temperatura, origem, destino, id_evento_corrigido, motivo_correcao,
                observacoes, registado_por, id_bloco, hash_anterior, hash_actual,
                quantidade_vendida, preco_unitario, quantidade_recebida_loja,
                documentos_resumo
            FROM dbo.v_rastreabilidade_lote
            WHERE id_lote = ?
            ORDER BY data_hora, ordem_lote, id_evento
        """
        return self._bd.consultar(sql, (id_lote,))

    def obter_certificacoes(self, id_lote: int) -> list[dict[str, Any]]:
        """Certificações do produtor e das empresas que intervieram na cadeia do lote."""
        sql = """
            SELECT
                id_empresa, gln, nome_empresa, tipo_empresa, id_certificacao,
                nome_certificacao, organismo, numero, data_emissao, data_validade,
                valida_hoje
            FROM dbo.v_certificacoes_lote
            WHERE id_lote = ?
            ORDER BY nome_empresa, nome_certificacao, numero
        """
        return self._bd.consultar(sql, (id_lote,))

    def obter_blocos(self, id_lote: int) -> list[dict[str, Any]]:
        """Dados brutos dos eventos e blocos para a verificação em Python.

        Não se pede a coluna hash_recalculado: o hash é recalculado no cliente.
        """
        sql = """
            SELECT
                ordem_cadeia, id_lote, id_evento, ordem_lote, tipo_evento, data_hora,
                id_empresa, localizacao, temperatura, id_bloco, hash_anterior,
                hash_actual, valor_aleatorio
            FROM dbo.fn_detalhe_cadeia(?)
            ORDER BY ordem_cadeia
        """
        return self._bd.consultar(sql, (id_lote,))

    # ------------------------------------------------------------------
    # RF10 — Validação de um lote (fica registada na auditoria)
    # ------------------------------------------------------------------
    def validar_lote(self, id_lote: int) -> dict[str, Any]:
        linha = self._bd.consultar_um(
            "EXEC dbo.sp_validar_lote @id_lote = ?, @ambito = ?, @registar_auditoria = ?",
            (id_lote, "Lote", 1),
        )
        if linha is None:
            raise ErroBaseDados("A validação do lote não devolveu resultado.")
        return linha


class DadosAdmin(DadosConsumidor):
    """Consultas e procedimentos exclusivos do perfil Administrador."""

    # ------------------------------------------------------------------
    # RF10 — Validação de todas as cadeias e estado atual
    # ------------------------------------------------------------------
    def validar_todos(self) -> list[dict[str, Any]]:
        return self._bd.consultar("EXEC dbo.sp_validar_todos")

    def estado_cadeias(self) -> list[dict[str, Any]]:
        """Estado atual de todas as cadeias (vista obrigatória; não regista auditoria)."""
        sql = """
            SELECT
                id_lote, codigo_lote, codigo_ean, nome_produto, nome_produtor,
                estado_lote, total_eventos, total_blocos, estado_cadeia,
                id_bloco_falha, detalhe_validacao, ultima_validacao_auditoria,
                ultimo_resultado_auditoria
            FROM dbo.v_estado_cadeias
            ORDER BY codigo_lote
        """
        return self._bd.consultar(sql)

    def listar_auditoria(
        self,
        *,
        codigo_lote: str | None,
        resultado: str | None,
        ambito: str | None,
        limite: int,
    ) -> list[dict[str, Any]]:
        sql = """
            SELECT TOP (?)
                id_validacao, data_hora, username, nome_utilizador, login_bd,
                codigo_lote, ambito, resultado, num_blocos, id_bloco_falha, detalhe
            FROM dbo.v_auditoria_validacoes
            WHERE (? IS NULL OR codigo_lote LIKE ?)
              AND (? IS NULL OR resultado = ?)
              AND (? IS NULL OR ambito = ?)
            ORDER BY data_hora DESC, id_validacao DESC
        """
        padrao = _padrao_like(codigo_lote) if codigo_lote else None
        return self._bd.consultar(
            sql, (limite, codigo_lote, padrao, resultado, resultado, ambito, ambito)
        )

    # ------------------------------------------------------------------
    # RF11 — Estatísticas globais (secção 12)
    # ------------------------------------------------------------------
    def estatisticas_globais(self) -> dict[str, Any]:
        sql = """
            SELECT
                alertas_ativos_nivel_3_4, alertas_total_nivel_3_4, total_lotes,
                lotes_disponiveis, lotes_esgotados, lotes_recolhidos,
                lotes_validade_7_dias, lotes_expirados, lotes_em_transporte_48h,
                cadeias_validas, cadeias_comprometidas
            FROM dbo.v_estatisticas_globais
        """
        linha = self._bd.consultar_um(sql)
        if linha is None:
            raise ErroBaseDados("A vista de estatísticas globais não devolveu dados.")
        return linha

    def novos_lotes_ultimo_mes(self) -> list[dict[str, Any]]:
        sql = """
            SELECT nome_fornecedor, gln, pais_origem, total_novos_lotes, quantidade_total
            FROM dbo.v_novos_lotes_ultimo_mes
            ORDER BY total_novos_lotes DESC, nome_fornecedor, pais_origem
        """
        return self._bd.consultar(sql)

    def lotes_em_transporte(self) -> list[dict[str, Any]]:
        sql = """
            SELECT
                codigo_lote, nome_produto, inicio_transporte, ultimo_evento_transporte,
                ultima_localizacao, horas_em_transporte, mais_de_48h
            FROM dbo.v_lotes_em_transporte
            ORDER BY horas_em_transporte DESC
        """
        return self._bd.consultar(sql)

    def quebras_frio_evolucao(self) -> list[dict[str, Any]]:
        sql = """
            SELECT data_ocorrencia, ano_mes, total_quebras, quebras_nivel_3,
                   quebras_nivel_4, lotes_afetados
            FROM dbo.v_quebras_frio_evolucao
            ORDER BY data_ocorrencia
        """
        return self._bd.consultar(sql)

    def classificacao_fornecedores(self) -> list[dict[str, Any]]:
        sql = """
            SELECT
                nome, gln, tipo_empresa, pais, total_lotes_produzidos, total_eventos,
                certificacoes_validas, total_alertas, alertas_ativos, alertas_alta,
                pontuacao_conformidade, classificacao
            FROM dbo.v_classificacao_fornecedores
            ORDER BY pontuacao_conformidade DESC, nome
        """
        return self._bd.consultar(sql)

    def ultimos_cinco_lotes(self) -> list[dict[str, Any]]:
        sql = """
            SELECT
                codigo_lote, nome_produto, nome_produtor, pais_origem, data_producao,
                estado, data_registo, total_eventos, total_blocos
            FROM dbo.v_ultimos_cinco_lotes
            ORDER BY data_registo DESC, id_lote DESC
        """
        return self._bd.consultar(sql)

    # ------------------------------------------------------------------
    # Alertas criados pela validação de uma cadeia
    # ------------------------------------------------------------------
    def alertas_ativos_integridade(self, id_lote: int) -> list[dict[str, Any]]:
        sql = """
            SELECT id_alerta, tipo_alerta, prioridade, nivel, motivo, data_hora_geracao
            FROM dbo.v_alertas_ativos
            WHERE id_lote = ?
              AND tipo_alerta IN (?, ?)
            ORDER BY id_alerta
        """
        return self._bd.consultar(sql, (id_lote, "CadeiaComprometida", "EncadeamentoQuebrado"))

    def resolver_alerta(self, id_alerta: int, nota: str) -> dict[str, Any] | None:
        return self._bd.consultar_um(
            "EXEC dbo.sp_resolver_alerta @id_alerta = ?, @nota_resolucao = ?",
            (id_alerta, nota),
        )

    # ------------------------------------------------------------------
    # RF12 — Utilizadores
    # ------------------------------------------------------------------
    def listar_utilizadores(
        self,
        *,
        texto: str | None,
        perfil: str | None,
        ativo: bool | None,
    ) -> list[dict[str, Any]]:
        sql = """
            SELECT
                id_utilizador, username, nome, perfil, id_empresa, nome_empresa,
                gln_empresa, codigo_loja, ativo, notificar_alertas_alta,
                data_criacao, ultimo_acesso
            FROM dbo.v_utilizadores_admin
            WHERE (? IS NULL OR username LIKE ? OR nome LIKE ?)
              AND (? IS NULL OR perfil = ?)
              AND (? IS NULL OR ativo = ?)
            ORDER BY perfil, username
        """
        padrao = _padrao_like(texto) if texto else None
        flag = None if ativo is None else int(ativo)
        return self._bd.consultar(sql, (texto, padrao, padrao, perfil, perfil, flag, flag))

    def listar_empresas(self) -> list[dict[str, Any]]:
        sql = """
            SELECT id_empresa, gln, nome, tipo_empresa, pais, cidade, codigo_loja
            FROM dbo.v_empresas_catalogo
            ORDER BY tipo_empresa, nome
        """
        return self._bd.consultar(sql)

    def criar_utilizador(
        self,
        *,
        username: str,
        nome: str,
        password_hash: str,
        password_salt: str,
        iteracoes: int,
        perfil: str,
        id_empresa: int | None,
        notificar_alertas_alta: bool,
    ) -> dict[str, Any]:
        linha = self._bd.consultar_um(
            "EXEC dbo.sp_criar_utilizador @username = ?, @nome = ?, @password_hash = ?, "
            "@password_salt = ?, @iteracoes = ?, @perfil = ?, @id_empresa = ?, "
            "@notificar_alertas_alta = ?",
            (
                username, nome, password_hash, password_salt, iteracoes, perfil,
                id_empresa, int(notificar_alertas_alta),
            ),
        )
        if linha is None:
            raise ErroBaseDados("A criação do utilizador não devolveu resultado.")
        return linha

    def atualizar_utilizador(
        self,
        *,
        id_utilizador: int,
        nome: str,
        perfil: str,
        id_empresa: int | None,
        ativo: bool,
        notificar_alertas_alta: bool,
        password_hash: str | None,
        password_salt: str | None,
        iteracoes: int | None,
    ) -> dict[str, Any]:
        linha = self._bd.consultar_um(
            "EXEC dbo.sp_atualizar_utilizador @id_utilizador = ?, @nome = ?, @perfil = ?, "
            "@id_empresa = ?, @ativo = ?, @notificar_alertas_alta = ?, @password_hash = ?, "
            "@password_salt = ?, @iteracoes = ?",
            (
                id_utilizador, nome, perfil, id_empresa, int(ativo),
                int(notificar_alertas_alta), password_hash, password_salt, iteracoes,
            ),
        )
        if linha is None:
            raise ErroBaseDados("A atualização do utilizador não devolveu resultado.")
        return linha


# ----------------------------------------------------------------------
# Demonstração de fraude (secção 9 e Teste 4 do enunciado)
# ----------------------------------------------------------------------
# Cada campo alterável tem uma instrução fixa: o nome da coluna nunca vem do utilizador.
# O trigger trg_evento_imutavel recusa qualquer UPDATE em dbo.evento, mesmo ao dono da BD.
# Um administrador do servidor pode, ainda assim, desativá-lo; é isso que se simula aqui.
# O DISABLE/ENABLE TRIGGER fica dentro da transação: se algo falhar, o trigger volta a
# ficar ativo com o ROLLBACK.
_SQL_ALTERAR_EVENTO: dict[str, str] = {
    "temperatura": """
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        BEGIN TRAN;
            DISABLE TRIGGER dbo.trg_evento_imutavel ON dbo.evento;
            UPDATE dbo.evento SET temperatura = ? WHERE id_evento = ?;
            ENABLE TRIGGER dbo.trg_evento_imutavel ON dbo.evento;
        COMMIT TRAN;
    """,
    "localizacao": """
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        BEGIN TRAN;
            DISABLE TRIGGER dbo.trg_evento_imutavel ON dbo.evento;
            UPDATE dbo.evento SET localizacao = ? WHERE id_evento = ?;
            ENABLE TRIGGER dbo.trg_evento_imutavel ON dbo.evento;
        COMMIT TRAN;
    """,
}
CAMPOS_FRAUDE: tuple[str, ...] = tuple(_SQL_ALTERAR_EVENTO)


def abrir_ligacao_fraude(caminho_config: Path | str | None = None) -> LigacaoBD:
    """Abre a ligação privilegiada da secção [fraude] do config.ini, sem impersonação.

    Representa o dono da base de dados (ou o administrador do servidor), que mantém
    todos os privilégios: por isso tem de ser db_owner ou sysadmin.
    """
    if pyodbc is None:
        raise ErroBaseDados(
            "O módulo 'pyodbc' não está instalado. Execute: pip install -r requirements.txt"
        )
    cfg = carregar_config(caminho_config)
    if not cfg.has_section(SECAO_FRAUDE):
        raise ErroConfiguracao(
            "A demonstração de fraude precisa da secção [fraude] no config.ini, com um login "
            "dono da base de dados (ver config.example.ini)."
        )
    conn_str = construir_connection_string(cfg, secao_credenciais=SECAO_FRAUDE)
    try:
        timeout = max(1, int(cfg["sqlserver"].get("timeout", "10").strip()))
    except ValueError:
        timeout = 10
    pyodbc.pooling = False
    try:
        conn = pyodbc.connect(conn_str, autocommit=True, timeout=timeout)
    except Exception as exc:
        raise ErroBaseDados(extrair_mensagem_sql(exc), causa=exc) from exc
    return LigacaoBD(conn)


class DadosFraude:
    """Operações da ligação privilegiada usadas apenas na demonstração de fraude."""

    def __init__(self, bd: LigacaoBD) -> None:
        self._bd = bd

    def tem_privilegios_de_dono(self) -> bool:
        linha = self._bd.consultar_um(
            "SELECT ISNULL(IS_ROLEMEMBER('db_owner'), 0) AS is_dbo, "
            "ISNULL(IS_SRVROLEMEMBER('sysadmin'), 0) AS is_sysadmin"
        )
        return bool(linha) and (int(linha["is_dbo"]) == 1 or int(linha["is_sysadmin"]) == 1)

    def info_ligacao(self) -> dict[str, Any]:
        """Servidor, base de dados e login desta ligação (mostrados antes de alterar)."""
        linha = self._bd.consultar_um(
            "SELECT CAST(@@SERVERNAME AS NVARCHAR(128)) AS servidor, "
            "CAST(DB_NAME() AS NVARCHAR(128)) AS base_dados, "
            "CAST(SUSER_SNAME() AS NVARCHAR(128)) AS login"
        )
        assert linha is not None
        return linha

    def trigger_imutabilidade_ativo(self) -> bool:
        """Confirma que o trigger que protege dbo.evento voltou a ficar ativo."""
        linha = self._bd.consultar_um(
            "SELECT is_disabled FROM sys.triggers WHERE name = ? AND parent_id = OBJECT_ID(?)",
            ("trg_evento_imutavel", "dbo.evento"),
        )
        return linha is not None and not linha["is_disabled"]

    def ler_evento(self, id_evento: int) -> dict[str, Any] | None:
        return self._bd.consultar_um(
            "SELECT id_evento, id_lote, ordem_lote, tipo_evento, localizacao, temperatura "
            "FROM dbo.evento WHERE id_evento = ?",
            (id_evento,),
        )

    def alterar_evento(self, id_evento: int, campo: str, valor: str | Decimal | None) -> None:
        sql = _SQL_ALTERAR_EVENTO.get(campo)
        if sql is None:
            raise ValueError(f"Campo não suportado na demonstração de fraude: {campo}")
        self._bd.executar(sql, (valor, id_evento))

    def fechar(self) -> None:
        self._bd.fechar()
