"""Camada de acesso a dados da Aplicação A (Produtores e Intermediários — RNF07).

Utiliza exclusivamente consultas parametrizadas (pyodbc) e objetos autorizados
à role rl_operador em sql/07_seguranca.sql (isolamento estrito por empresa).
"""

from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal
from typing import Any, Sequence

from common.db import LigacaoBD
from common.validacao import COLUNAS_CSV_EVENTOS


class DadosAppA:
    """Repositório SQL da Aplicação A sobre a ligação autenticada de Operador."""

    def __init__(self, bd: LigacaoBD) -> None:
        self._bd = bd

    # ------------------------------------------------------------------
    # Catálogos de apoio (leitura)
    # ------------------------------------------------------------------
    def listar_produtos(self) -> list[dict[str, Any]]:
        sql = """
            SELECT
                id_produto,
                codigo_ean,
                nome,
                id_categoria,
                categoria,
                descricao,
                unidade,
                validade_dias,
                conservacao,
                temp_min,
                temp_max,
                perecivel
            FROM dbo.v_produtos_catalogo
            ORDER BY nome ASC
        """
        return self._bd.consultar(sql)

    def listar_empresas_catalogo(self) -> list[dict[str, Any]]:
        sql = """
            SELECT
                id_empresa,
                gln,
                nome,
                tipo_empresa,
                pais,
                cidade,
                id_loja,
                codigo_loja
            FROM dbo.v_empresas_catalogo
            ORDER BY nome ASC
        """
        return self._bd.consultar(sql)

    # ------------------------------------------------------------------
    # RF02 — Lotes da empresa
    # ------------------------------------------------------------------
    def listar_lotes_empresa(
        self,
        filtro_texto: str | None = None,
        filtro_estado: str | None = None,
    ) -> list[dict[str, Any]]:
        condicoes: list[str] = []
        params: list[Any] = []

        if filtro_texto:
            termo = f"%{filtro_texto.strip()}%"
            condicoes.append(
                "(codigo_lote LIKE ? OR nome_produto LIKE ? OR codigo_ean LIKE ? OR categoria LIKE ?)"
            )
            params.extend([termo, termo, termo, termo])

        if filtro_estado and filtro_estado != "Todos":
            condicoes.append("estado = ?")
            params.append(filtro_estado)

        where = f"WHERE {' AND '.join(condicoes)}" if condicoes else ""
        sql = f"""
            SELECT
                id_lote,
                codigo_lote,
                id_produto,
                codigo_ean,
                nome_produto,
                categoria,
                unidade,
                temp_min,
                temp_max,
                id_empresa_produtor,
                gln_produtor,
                nome_produtor,
                data_producao,
                data_validade,
                quantidade_inicial,
                pais_origem,
                estado,
                data_registo,
                total_eventos,
                total_blocos
            FROM dbo.v_lotes_empresa
            {where}
            ORDER BY data_registo DESC, id_lote DESC
        """
        return self._bd.consultar(sql, params)

    def obter_lote_empresa(self, id_lote: int) -> dict[str, Any] | None:
        sql = """
            SELECT
                id_lote,
                codigo_lote,
                id_produto,
                codigo_ean,
                nome_produto,
                categoria,
                unidade,
                temp_min,
                temp_max,
                id_empresa_produtor,
                gln_produtor,
                nome_produtor,
                data_producao,
                data_validade,
                quantidade_inicial,
                pais_origem,
                estado,
                data_registo,
                total_eventos,
                total_blocos
            FROM dbo.v_lotes_empresa
            WHERE id_lote = ?
        """
        return self._bd.consultar_um(sql, (id_lote,))

    def criar_lote(
        self,
        codigo_lote: str,
        id_produto: int,
        data_producao: date,
        data_validade: date,
        quantidade_inicial: Decimal,
        pais_origem: str,
    ) -> dict[str, Any]:
        sql = """
            EXEC dbo.sp_criar_lote
                @codigo_lote        = ?,
                @id_produto         = ?,
                @data_producao      = ?,
                @data_validade      = ?,
                @quantidade_inicial = ?,
                @pais_origem        = ?
        """
        linhas = self._bd.executar_sp_com_resultado(
            sql,
            (
                codigo_lote,
                id_produto,
                data_producao,
                data_validade,
                quantidade_inicial,
                pais_origem,
            ),
        )
        return linhas[0] if linhas else {"id_lote": None, "codigo_lote": codigo_lote}

    # ------------------------------------------------------------------
    # RF03 / RF04 — Eventos, Correções, Cadeia e Documentos N:M
    # ------------------------------------------------------------------
    def listar_eventos_empresa(
        self,
        id_lote: int | None = None,
        apenas_minha_empresa: bool = False,
    ) -> list[dict[str, Any]]:
        condicoes: list[str] = []
        params: list[Any] = []

        if id_lote is not None:
            condicoes.append("id_lote = ?")
            params.append(id_lote)
        if apenas_minha_empresa:
            condicoes.append("pertence_minha_empresa = 1")

        where = f"WHERE {' AND '.join(condicoes)}" if condicoes else ""
        sql = f"""
            SELECT
                id_evento,
                id_lote,
                codigo_lote,
                ordem_lote,
                tipo_evento,
                data_hora,
                id_empresa,
                gln_entidade,
                nome_entidade,
                localizacao,
                latitude,
                longitude,
                temperatura,
                origem,
                destino,
                id_evento_corrigido,
                motivo_correcao,
                observacoes,
                id_bloco,
                hash_actual,
                pertence_minha_empresa
            FROM dbo.v_eventos_empresa
            {where}
            ORDER BY id_lote ASC, ordem_lote ASC, id_evento ASC
        """
        return self._bd.consultar(sql, params)

    def obter_detalhe_cadeia(self, id_lote: int) -> list[dict[str, Any]]:
        sql = """
            SELECT
                ordem_cadeia,
                id_lote,
                id_evento,
                ordem_lote,
                tipo_evento,
                data_hora,
                id_empresa,
                localizacao,
                temperatura,
                id_bloco,
                hash_anterior,
                hash_anterior_esperado,
                hash_actual,
                hash_recalculado,
                valor_aleatorio,
                data_hora_registo,
                estado_bloco
            FROM dbo.fn_detalhe_cadeia(?)
            ORDER BY ordem_cadeia ASC
        """
        return self._bd.consultar(sql, (id_lote,))

    def validar_lote(self, id_lote: int, registar_auditoria: bool = True) -> dict[str, Any]:
        sql = """
            EXEC dbo.sp_validar_lote
                @id_lote            = ?,
                @ambito             = 'Lote',
                @registar_auditoria = ?
        """
        linhas = self._bd.executar_sp_com_resultado(
            sql,
            (id_lote, 1 if registar_auditoria else 0),
        )
        return linhas[0] if linhas else {}

    def registar_evento(
        self,
        *,
        id_lote: int,
        tipo_evento: str,
        data_hora: datetime,
        localizacao: str,
        latitude: Decimal | None = None,
        longitude: Decimal | None = None,
        temperatura: Decimal | None = None,
        origem: str | None = None,
        destino: str | None = None,
        id_evento_corrigido: int | None = None,
        motivo_correcao: str | None = None,
        observacoes: str | None = None,
        tipo_documento: str | None = None,
        referencia_documento: str | None = None,
    ) -> dict[str, Any]:
        sql = """
            EXEC dbo.sp_registar_evento
                @id_lote              = ?,
                @tipo_evento          = ?,
                @data_hora            = ?,
                @localizacao          = ?,
                @latitude             = ?,
                @longitude            = ?,
                @temperatura          = ?,
                @origem               = ?,
                @destino              = ?,
                @id_evento_corrigido  = ?,
                @motivo_correcao      = ?,
                @observacoes          = ?,
                @tipo_documento       = ?,
                @referencia_documento = ?,
                @criar_rececao_auto   = 1,
                @emitir_resultado     = 1
        """
        linhas = self._bd.executar_sp_com_resultado(
            sql,
            (
                id_lote,
                tipo_evento,
                data_hora.replace(microsecond=0),
                localizacao,
                latitude,
                longitude,
                temperatura,
                origem,
                destino,
                id_evento_corrigido,
                motivo_correcao,
                observacoes,
                tipo_documento,
                referencia_documento,
            ),
        )
        return linhas[0] if linhas else {}

    def listar_documentos_empresa(
        self,
        id_lote: int | None = None,
        id_evento: int | None = None,
    ) -> list[dict[str, Any]]:
        condicoes: list[str] = []
        params: list[Any] = []

        if id_lote is not None:
            condicoes.append("id_lote = ?")
            params.append(id_lote)
        if id_evento is not None:
            condicoes.append("id_evento = ?")
            params.append(id_evento)

        where = f"WHERE {' AND '.join(condicoes)}" if condicoes else ""
        sql = f"""
            SELECT
                id_evento_documento,
                id_evento,
                id_lote,
                codigo_lote,
                ordem_lote,
                tipo_evento,
                id_documento,
                tipo_documento,
                referencia,
                data_emissao,
                entidade_emissora,
                hash_ficheiro,
                nome_ficheiro,
                data_associacao
            FROM dbo.v_documentos_empresa
            {where}
            ORDER BY data_associacao DESC, id_evento_documento DESC
        """
        return self._bd.consultar(sql, params)

    def associar_documento(
        self,
        *,
        id_evento: int,
        tipo_documento: str,
        referencia: str,
        data_emissao: date | None = None,
        entidade_emissora: str | None = None,
        hash_ficheiro: str | None = None,
        nome_ficheiro: str | None = None,
    ) -> dict[str, Any]:
        sql = """
            EXEC dbo.sp_associar_documento
                @id_evento         = ?,
                @tipo_documento    = ?,
                @referencia        = ?,
                @data_emissao      = ?,
                @entidade_emissora = ?,
                @hash_ficheiro     = ?,
                @nome_ficheiro     = ?
        """
        linhas = self._bd.executar_sp_com_resultado(
            sql,
            (
                id_evento,
                tipo_documento,
                referencia,
                data_emissao,
                entidade_emissora,
                hash_ficheiro,
                nome_ficheiro,
            ),
        )
        return linhas[0] if linhas else {}

    # ------------------------------------------------------------------
    # RF05 — Importação CSV de eventos via dbo.stg_eventos + sp_importar_eventos
    # ------------------------------------------------------------------
    def importar_eventos_via_staging(
        self,
        linhas_csv: Sequence[dict[str, str]],
    ) -> tuple[dict[str, Any], list[dict[str, Any]]]:
        """Carrega stg_eventos (DELETE+INSERT), invoca sp_importar_eventos e lê erro_importacao."""
        colunas_sql = ", ".join(COLUNAS_CSV_EVENTOS)
        placeholders = ", ".join("?" for _ in COLUNAS_CSV_EVENTOS)
        sql_insert = f"INSERT INTO dbo.stg_eventos ({colunas_sql}) VALUES ({placeholders})"

        lote_valores = [
            tuple(linha.get(col, "") for col in COLUNAS_CSV_EVENTOS)
            for linha in linhas_csv
        ]

        try:
            # rl_operador tem DELETE (e não TRUNCATE) em dbo.stg_eventos
            self._bd.executar("DELETE FROM dbo.stg_eventos")
            if lote_valores:
                self._bd.executar_lote(sql_insert, lote_valores)

            res_lista = self._bd.executar_sp_com_resultado("EXEC dbo.sp_importar_eventos")
            resumo = res_lista[0] if res_lista else {
                "id_execucao": None,
                "importados": 0,
                "ignorados_duplicados": 0,
                "rejeitados": 0,
            }

            erros_bd: list[dict[str, Any]] = []
            id_exec = resumo.get("id_execucao")
            if id_exec is not None:
                erros_bd = self._bd.consultar(
                    """
                    SELECT
                        id_erro,
                        id_execucao,
                        ficheiro,
                        linha,
                        campo,
                        valor,
                        motivo,
                        data_hora
                    FROM dbo.erro_importacao
                    WHERE id_execucao = ?
                    ORDER BY id_erro ASC
                    """,
                    (str(id_exec),),
                )
            return resumo, erros_bd
        finally:
            try:
                self._bd.executar("DELETE FROM dbo.stg_eventos")
            except Exception:
                pass

    def contar_staging_eventos(self) -> int:
        linha = self._bd.consultar_um("SELECT COUNT(*) AS total FROM dbo.stg_eventos")
        return int(linha["total"]) if linha else 0

    # ------------------------------------------------------------------
    # RF08 — Alertas da empresa e notificações do utilizador
    # ------------------------------------------------------------------
    def atualizar_alertas_periodicos(self) -> dict[str, Any]:
        linhas = self._bd.executar_sp_com_resultado("EXEC dbo.sp_gerar_alertas_periodicos")
        return linhas[0] if linhas else {"alertas_criados": 0, "alertas_atualizados": 0}

    def listar_alertas_empresa(
        self,
        *,
        prioridade: str | None = None,
        nivel: int | None = None,
        estado: str | None = None,
        tipo_alerta: str | None = None,
    ) -> list[dict[str, Any]]:
        condicoes: list[str] = []
        params: list[Any] = []

        if prioridade and prioridade != "Todas":
            condicoes.append("prioridade = ?")
            params.append(prioridade)
        if nivel is not None:
            condicoes.append("nivel = ?")
            params.append(nivel)
        if estado and estado != "Todos":
            condicoes.append("estado = ?")
            params.append(estado)
        if tipo_alerta and tipo_alerta != "Todos":
            condicoes.append("tipo_alerta = ?")
            params.append(tipo_alerta)

        where = f"WHERE {' AND '.join(condicoes)}" if condicoes else ""
        sql = f"""
            SELECT
                id_alerta,
                id_lote,
                codigo_lote,
                estado_lote,
                codigo_ean,
                nome_produto,
                id_evento,
                id_empresa,
                nome_empresa,
                id_loja,
                codigo_loja,
                tipo_alerta,
                prioridade,
                prioridade_ordem,
                nivel,
                designacao_nivel,
                motivo,
                data_hora_geracao,
                estado,
                id_utilizador_resolucao,
                resolvido_por,
                data_hora_resolucao,
                nota_resolucao
            FROM dbo.v_alertas_empresa
            {where}
            ORDER BY
                CASE WHEN estado = 'Ativo' THEN 0 ELSE 1 END ASC,
                prioridade_ordem ASC,
                nivel DESC,
                data_hora_geracao DESC,
                id_alerta DESC
        """
        return self._bd.consultar(sql, params)

    def resolver_alerta(
        self,
        id_alerta: int,
        nota_resolucao: str | None = None,
    ) -> dict[str, Any]:
        sql = """
            EXEC dbo.sp_resolver_alerta
                @id_alerta      = ?,
                @nota_resolucao = ?
        """
        linhas = self._bd.executar_sp_com_resultado(sql, (id_alerta, nota_resolucao))
        return linhas[0] if linhas else {}

    def listar_notificacoes(self, apenas_nao_lidas: bool = False) -> list[dict[str, Any]]:
        where = "WHERE lida = 0" if apenas_nao_lidas else ""
        sql = f"""
            SELECT
                id_notificacao,
                id_alerta,
                id_utilizador,
                data_hora_envio,
                lida,
                data_hora_leitura,
                id_lote,
                codigo_lote,
                nome_produto,
                tipo_alerta,
                prioridade,
                nivel,
                motivo,
                estado_alerta
            FROM dbo.v_notificacoes_utilizador
            {where}
            ORDER BY lida ASC, data_hora_envio DESC, id_notificacao DESC
        """
        return self._bd.consultar(sql)

    def atualizar_pref_notificacoes(self, notificar: bool) -> dict[str, Any]:
        sql = "EXEC dbo.sp_atualizar_pref_notificacoes @notificar_alertas_alta = ?"
        linhas = self._bd.executar_sp_com_resultado(sql, (1 if notificar else 0,))
        return linhas[0] if linhas else {}

    def marcar_notificacao_lida(self, id_notificacao: int | None = None) -> int:
        sql = "EXEC dbo.sp_marcar_notificacao_lida @id_notificacao = ?"
        linhas = self._bd.executar_sp_com_resultado(sql, (id_notificacao,))
        if linhas and "notificacoes_marcadas" in linhas[0]:
            return int(linhas[0]["notificacoes_marcadas"])
        return 0
