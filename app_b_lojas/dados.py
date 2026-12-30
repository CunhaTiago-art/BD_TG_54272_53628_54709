"""Camada de acesso a dados da Aplicação B — Lojas (RNF07).

É o único módulo da aplicação que contém SQL. Usa apenas consultas parametrizadas
e os objetos concedidos à role rl_gestor_loja em sql/07_seguranca.sql. As vistas
*_minha_loja já filtram pela loja da sessão, por isso nunca se envia o id da loja.
"""

from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from typing import Any

from common.db import LigacaoBD


class DadosAppB:
    """Consultas e stored procedures usadas pelo gestor de loja."""

    def __init__(self, bd: LigacaoBD) -> None:
        self._bd = bd

    # ------------------------------------------------------------------
    # RF06 — Existências, receções e vendas
    # ------------------------------------------------------------------
    def listar_existencias(
        self,
        texto: str | None = None,
        estado: str | None = None,
    ) -> list[dict[str, Any]]:
        """Lotes já recebidos na loja, com a quantidade disponível de cada um."""
        condicoes: list[str] = []
        params: list[Any] = []
        if texto:
            termo = f"%{texto}%"
            condicoes.append("(codigo_lote LIKE ? OR nome_produto LIKE ? OR codigo_ean LIKE ?)")
            params.extend([termo, termo, termo])
        if estado:
            condicoes.append("estado_lote = ?")
            params.append(estado)
        where = f"WHERE {' AND '.join(condicoes)}" if condicoes else ""
        sql = f"""
            SELECT
                id_lote, codigo_lote, estado_lote, codigo_ean, nome_produto,
                categoria, unidade, data_validade, dias_ate_validade,
                quantidade_recebida_loja, quantidade_vendida_loja,
                quantidade_disponivel, num_vendas_loja, receita_loja,
                data_primeira_rececao, data_ultima_venda
            FROM dbo.v_produtos_minha_loja
            {where}
            ORDER BY codigo_lote
        """
        return self._bd.consultar(sql, params)

    def listar_lotes_para_rececao(self) -> list[dict[str, Any]]:
        """Lotes da rede que ainda podem ser recebidos em loja."""
        sql = """
            SELECT
                id_lote, codigo_lote, nome_produto, unidade, temp_min, temp_max,
                nome_produtor, data_producao, data_validade, quantidade_inicial
            FROM dbo.v_lotes_publico
            WHERE estado = ?
            ORDER BY codigo_lote
        """
        return self._bd.consultar(sql, ("Disponivel",))

    def registar_rececao(
        self,
        *,
        id_lote: int,
        data_hora: datetime,
        quantidade: Decimal,
        localizacao: str | None,
        latitude: Decimal | None,
        longitude: Decimal | None,
        temperatura: Decimal | None,
        tipo_documento: str | None,
        referencia_documento: str | None,
        observacoes: str | None,
    ) -> dict[str, Any]:
        """Regista evento + bloco + receção numa única transação (sp_registar_rececao)."""
        sql = """
            EXEC dbo.sp_registar_rececao
                @id_lote              = ?,
                @data_hora            = ?,
                @quantidade           = ?,
                @localizacao          = ?,
                @latitude             = ?,
                @longitude            = ?,
                @temperatura          = ?,
                @tipo_documento       = ?,
                @referencia_documento = ?,
                @observacoes          = ?
        """
        linha = self._bd.consultar_um(
            sql,
            (
                id_lote, data_hora, quantidade, localizacao, latitude, longitude,
                temperatura, tipo_documento, referencia_documento, observacoes,
            ),
        )
        return linha or {}

    def registar_venda(
        self,
        *,
        id_lote: int,
        data_hora: datetime,
        quantidade: Decimal,
        preco_unitario: Decimal,
        tipo_documento: str | None,
        referencia_documento: str | None,
        observacoes: str | None,
    ) -> dict[str, Any]:
        """Regista evento + bloco + venda numa única transação (sp_registar_venda)."""
        sql = """
            EXEC dbo.sp_registar_venda
                @id_lote              = ?,
                @data_hora            = ?,
                @quantidade           = ?,
                @preco_unitario       = ?,
                @tipo_documento       = ?,
                @referencia_documento = ?,
                @observacoes          = ?
        """
        linha = self._bd.consultar_um(
            sql,
            (
                id_lote, data_hora, quantidade, preco_unitario,
                tipo_documento, referencia_documento, observacoes,
            ),
        )
        return linha or {}

    # ------------------------------------------------------------------
    # RF08 — Alertas e notificações
    # ------------------------------------------------------------------
    def gerar_alertas_periodicos(self) -> dict[str, Any]:
        return self._bd.consultar_um("EXEC dbo.sp_gerar_alertas_periodicos") or {}

    def listar_alertas(
        self,
        *,
        prioridade: str | None = None,
        nivel: int | None = None,
        estado: str | None = None,
        tipo_alerta: str | None = None,
    ) -> list[dict[str, Any]]:
        # Cada filtro preenchido acrescenta uma condição; os valores vão sempre em '?'
        condicoes: list[str] = []
        params: list[Any] = []
        for coluna, valor in (
            ("prioridade", prioridade),
            ("nivel", nivel),
            ("estado", estado),
            ("tipo_alerta", tipo_alerta),
        ):
            if valor is not None:
                condicoes.append(f"{coluna} = ?")
                params.append(valor)
        where = f"WHERE {' AND '.join(condicoes)}" if condicoes else ""
        sql = f"""
            SELECT
                id_alerta, id_lote, codigo_lote, nome_produto, id_evento, codigo_loja,
                tipo_alerta, prioridade, nivel, designacao_nivel, motivo,
                data_hora_geracao, estado, resolvido_por, data_hora_resolucao,
                nota_resolucao
            FROM dbo.v_alertas_minha_loja
            {where}
            ORDER BY estado, prioridade_ordem, nivel DESC, id_alerta DESC
        """
        return self._bd.consultar(sql, params)

    def resolver_alerta(self, id_alerta: int, nota: str | None) -> dict[str, Any]:
        sql = "EXEC dbo.sp_resolver_alerta @id_alerta = ?, @nota_resolucao = ?"
        return self._bd.consultar_um(sql, (id_alerta, nota)) or {}

    def listar_notificacoes(self) -> list[dict[str, Any]]:
        sql = """
            SELECT
                id_notificacao, id_alerta, codigo_lote, tipo_alerta, nivel,
                motivo, estado_alerta, data_hora_envio, lida
            FROM dbo.v_notificacoes_utilizador
            ORDER BY lida, data_hora_envio DESC, id_notificacao DESC
        """
        return self._bd.consultar(sql)

    def marcar_notificacao_lida(self, id_notificacao: int | None) -> int:
        """Marca uma notificação como lida, ou todas se o id for None."""
        linha = self._bd.consultar_um(
            "EXEC dbo.sp_marcar_notificacao_lida @id_notificacao = ?", (id_notificacao,)
        )
        return int(linha["notificacoes_marcadas"]) if linha else 0

    def atualizar_pref_notificacoes(self, notificar: bool) -> bool:
        linha = self._bd.consultar_um(
            "EXEC dbo.sp_atualizar_pref_notificacoes @notificar_alertas_alta = ?",
            (1 if notificar else 0,),
        )
        return bool(linha["notificar_alertas_alta"]) if linha else notificar

    # ------------------------------------------------------------------
    # RF11 — Estatísticas da loja
    # ------------------------------------------------------------------
    def obter_estatisticas(self) -> dict[str, Any]:
        sql = """
            SELECT
                codigo_loja, nome_loja, cidade, responsavel, total_lotes_recebidos,
                lotes_disponiveis, lotes_recolhidos, lotes_validade_7_dias,
                total_vendas, quantidade_total_vendida, receita_total,
                alertas_ativos_loja, alertas_nivel_3_4_loja
            FROM dbo.v_estatisticas_minha_loja
        """
        return self._bd.consultar_um(sql) or {}
