"""Camada de lógica de negócio da Aplicação B — Lojas (RNF07).

Converte e valida o texto escrito nos formulários e chama a camada DadosAppB.
As regras críticas (lote recolhido, quantidade disponível, loja da sessão) são sempre
decididas na base de dados, dentro da transação. A verificação da quantidade feita aqui
serve apenas para avisar o gestor mais cedo.
"""

from __future__ import annotations

from datetime import datetime, timedelta
from decimal import Decimal
from typing import Any

from app_b_lojas.dados import DadosAppB
from common.auth import SessaoUtilizador
from common.validacao import (
    ErroValidacao,
    validar_coordenadas,
    validar_data_hora_iso,
    validar_decimal,
    validar_temperatura,
    validar_texto_opcional,
    validar_tipo_documento,
)

# Unidades que não se podem dividir (só 'kg' aceita casas decimais)
UNIDADES_INTEIRAS = ("un", "emb")
# Tolerância para pequenas diferenças entre relógios
TOLERANCIA_FUTURO = timedelta(minutes=5)
TODOS = "Todos"


def _filtro(valor: str) -> str | None:
    """Converte a opção 'Todos' de uma combobox na ausência de filtro."""
    return None if valor in ("", TODOS) else valor


class LogicaAppB:
    """Regras dos requisitos RF03, RF06, RF08 e RF11 (Aplicação B)."""

    def __init__(self, dados: DadosAppB, sessao: SessaoUtilizador) -> None:
        self._dados = dados
        self.sessao = sessao

    # ------------------------------------------------------------------
    # Validações partilhadas por receções e vendas
    # ------------------------------------------------------------------
    @staticmethod
    def _validar_quantidade(texto: str, unidade: str) -> Decimal:
        qtd = validar_decimal(texto, "Quantidade", estritamente_positivo=True)
        assert qtd is not None
        if unidade in UNIDADES_INTEIRAS and qtd != qtd.to_integral_value():
            raise ErroValidacao(f"A quantidade tem de ser um número inteiro (unidade: {unidade}).")
        if qtd != qtd.quantize(Decimal("0.001")):
            raise ErroValidacao("A quantidade aceita no máximo 3 casas decimais.")
        return qtd

    @staticmethod
    def _validar_data_hora(texto: str) -> datetime:
        dt = validar_data_hora_iso(texto, "Data/Hora")
        if dt > datetime.now() + TOLERANCIA_FUTURO:
            raise ErroValidacao("A data/hora não pode estar no futuro.")
        return dt

    @staticmethod
    def _validar_documento(tipo: str, referencia: str) -> tuple[str | None, str | None]:
        tipo_ok = validar_tipo_documento(tipo, opcional=True)
        ref_ok = validar_texto_opcional(referencia, "Referência do documento", max_len=80)
        if bool(tipo_ok) != bool(ref_ok):
            raise ErroValidacao("Para associar um documento, preencha o tipo e a referência.")
        return tipo_ok, ref_ok

    # ------------------------------------------------------------------
    # RF06 — Existências
    # ------------------------------------------------------------------
    def listar_existencias(self, texto: str = "", estado: str = TODOS) -> list[dict[str, Any]]:
        return self._dados.listar_existencias(texto.strip() or None, _filtro(estado))

    # ------------------------------------------------------------------
    # RF03 / RF06 — Receção de lotes
    # ------------------------------------------------------------------
    def listar_lotes_para_rececao(self) -> list[dict[str, Any]]:
        return self._dados.listar_lotes_para_rececao()

    def avisos_rececao(self, lote: dict[str, Any], temperatura: str) -> list[str]:
        """Situações anómalas que não impedem a receção, mas que o gestor deve confirmar."""
        avisos: list[str] = []
        temp = validar_temperatura(temperatura, opcional=True)
        if temp is not None and not lote["temp_min"] <= temp <= lote["temp_max"]:
            avisos.append(
                f"Temperatura de {temp} °C fora do intervalo do produto "
                f"({lote['temp_min']} a {lote['temp_max']} °C)."
            )
        if lote["data_validade"] < datetime.now().date():
            avisos.append(f"O lote está fora do prazo de validade ({lote['data_validade']}).")
        return avisos

    def validar_rececao(
        self,
        lote: dict[str, Any],
        *,
        data_hora: str,
        quantidade: str,
        temperatura: str = "",
        localizacao: str = "",
        latitude: str = "",
        longitude: str = "",
        tipo_documento: str = "",
        referencia_documento: str = "",
        observacoes: str = "",
    ) -> dict[str, Any]:
        """Valida o formulário e devolve os parâmetros prontos para a BD."""
        lat, lon = validar_coordenadas(latitude, longitude)
        tipo, ref = self._validar_documento(tipo_documento, referencia_documento)
        return {
            "id_lote": int(lote["id_lote"]),
            "data_hora": self._validar_data_hora(data_hora),
            "quantidade": self._validar_quantidade(quantidade, lote["unidade"]),
            "localizacao": validar_texto_opcional(localizacao, "Localização", max_len=200),
            "latitude": lat,
            "longitude": lon,
            "temperatura": validar_temperatura(temperatura, opcional=True),
            "tipo_documento": tipo,
            "referencia_documento": ref,
            "observacoes": validar_texto_opcional(observacoes, "Observações"),
        }

    def registar_rececao(self, lote: dict[str, Any], **campos: str) -> dict[str, Any]:
        return self._dados.registar_rececao(**self.validar_rececao(lote, **campos))

    # ------------------------------------------------------------------
    # RF03 / RF06 — Vendas
    # ------------------------------------------------------------------
    def calcular_total(self, quantidade: str, preco_unitario: str, unidade: str) -> Decimal:
        """Valor da venda: serve para a pré-visualização e para a confirmação."""
        qtd = self._validar_quantidade(quantidade, unidade)
        return (qtd * self._validar_preco(preco_unitario)).quantize(Decimal("0.01"))

    @staticmethod
    def _validar_preco(texto: str) -> Decimal:
        preco = validar_decimal(texto, "Preço unitário", estritamente_positivo=True)
        assert preco is not None
        if preco != preco.quantize(Decimal("0.01")):
            raise ErroValidacao("O preço unitário aceita no máximo 2 casas decimais.")
        return preco

    def avisos_venda(self, lote: dict[str, Any]) -> list[str]:
        """O enunciado só proíbe vender lotes recolhidos: a validade gera um aviso."""
        if lote["dias_ate_validade"] < 0:
            return [f"O lote está fora do prazo de validade ({lote['data_validade']})."]
        return []

    def validar_venda(
        self,
        lote: dict[str, Any],
        *,
        data_hora: str,
        quantidade: str,
        preco_unitario: str,
        tipo_documento: str = "",
        referencia_documento: str = "",
        observacoes: str = "",
    ) -> dict[str, Any]:
        """Valida o formulário e devolve os parâmetros prontos para a BD."""
        dt = self._validar_data_hora(data_hora)
        if dt < lote["data_primeira_rececao"]:
            raise ErroValidacao(
                "A venda não pode ser anterior à receção do lote na loja "
                f"({lote['data_primeira_rececao']})."
            )
        qtd = self._validar_quantidade(quantidade, lote["unidade"])
        # Num lote recolhido ou esgotado, deixa-se a BD recusar e indicar o motivo
        if lote["estado_lote"] == "Disponivel" and qtd > lote["quantidade_disponivel"]:
            raise ErroValidacao(
                f"Quantidade superior à disponível ({lote['quantidade_disponivel']} "
                f"{lote['unidade']})."
            )
        tipo, ref = self._validar_documento(tipo_documento, referencia_documento)
        return {
            "id_lote": int(lote["id_lote"]),
            "data_hora": dt,
            "quantidade": qtd,
            "preco_unitario": self._validar_preco(preco_unitario),
            "tipo_documento": tipo,
            "referencia_documento": ref,
            "observacoes": validar_texto_opcional(observacoes, "Observações"),
        }

    def registar_venda(self, lote: dict[str, Any], **campos: str) -> dict[str, Any]:
        return self._dados.registar_venda(**self.validar_venda(lote, **campos))

    # ------------------------------------------------------------------
    # RF08 — Alertas e notificações
    # ------------------------------------------------------------------
    def gerar_alertas_periodicos(self) -> dict[str, Any]:
        return self._dados.gerar_alertas_periodicos()

    def listar_alertas(
        self,
        *,
        prioridade: str = TODOS,
        nivel: str = TODOS,
        estado: str = TODOS,
        tipo_alerta: str = TODOS,
    ) -> list[dict[str, Any]]:
        nivel_txt = _filtro(nivel)
        return self._dados.listar_alertas(
            prioridade=_filtro(prioridade),
            nivel=int(nivel_txt) if nivel_txt else None,
            estado=_filtro(estado),
            tipo_alerta=_filtro(tipo_alerta),
        )

    def resolver_alerta(self, id_alerta: int, nota: str = "") -> dict[str, Any]:
        nota_ok = validar_texto_opcional(nota, "Nota de resolução", max_len=300)
        return self._dados.resolver_alerta(int(id_alerta), nota_ok)

    def listar_notificacoes(self) -> list[dict[str, Any]]:
        return self._dados.listar_notificacoes()

    def marcar_notificacao_lida(self, id_notificacao: int | None = None) -> int:
        return self._dados.marcar_notificacao_lida(id_notificacao)

    def definir_notificacoes(self, ativas: bool) -> bool:
        novo = self._dados.atualizar_pref_notificacoes(ativas)
        self.sessao.notificar_alertas_alta = novo
        return novo

    # ------------------------------------------------------------------
    # RF11 — Estatísticas da loja
    # ------------------------------------------------------------------
    def obter_estatisticas(self) -> dict[str, Any]:
        return self._dados.obter_estatisticas()

    def receita_por_lote(self) -> list[tuple[str, Decimal]]:
        """Pares (código do lote, receita) por ordem decrescente, para o gráfico."""
        pares = [
            (str(e["codigo_lote"]), e["receita_loja"])
            for e in self._dados.listar_existencias()
            if e["receita_loja"] > 0
        ]
        return sorted(pares, key=lambda par: par[1], reverse=True)
