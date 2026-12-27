"""Verificação do BookLedger do lado do cliente (secções 6 e 7 do enunciado).

Recalcula em Python o SHA-256 de cada bloco com o mesmo formato de
dbo.fn_calcular_hash (sql/02_funcoes.sql) e percorre a cadeia de um lote a partir
do valor inicial de 64 zeros. Recebe as linhas de dbo.fn_detalhe_cadeia, mas nunca
usa o hash recalculado pela base de dados: a verificação é independente do servidor.

Não contém SQL nem depende de pyodbc.
"""

from __future__ import annotations

import hashlib
from dataclasses import dataclass, field
from datetime import datetime
from decimal import Decimal
from typing import Any, Iterable

HASH_GENESE = "0" * 64

VALIDA = "Valida"
SEM_BLOCOS = "SemBlocos"
EVENTO_NAO_SELADO = "EventoNaoSelado"
ENCADEAMENTO_QUEBRADO = "EncadeamentoQuebrado"
CADEIA_COMPROMETIDA = "CadeiaComprometida"


def formatar_temperatura(temperatura: Any) -> str:
    """Texto da temperatura igual ao do SQL Server: 'NULL', '0.00' ou duas casas decimais."""
    if temperatura is None:
        return "NULL"
    valor = Decimal(str(temperatura))
    if valor == 0:
        return "0.00"  # também normaliza -0.00
    return f"{valor:.2f}"


def formatar_data_hora(data_hora: datetime | None) -> str:
    """Formato ISO 126 do SQL Server para DATETIME2(0): AAAA-MM-DDTHH:MM:SS."""
    return "" if data_hora is None else data_hora.strftime("%Y-%m-%dT%H:%M:%S")


def _texto(valor: Any) -> str:
    return "" if valor is None else str(valor)


def montar_payload(
    id_lote: int,
    id_evento: int,
    tipo_evento: str,
    id_empresa: int | None,
    localizacao: str | None,
    data_hora: datetime | None,
    temperatura: Any,
    hash_anterior: str,
    valor_aleatorio: int,
) -> str:
    """Texto selado no bloco: os campos do evento separados por '|' (secção 6)."""
    return "|".join(
        (
            _texto(id_lote),
            _texto(id_evento),
            _texto(tipo_evento),
            _texto(id_empresa),
            _texto(localizacao),
            formatar_data_hora(data_hora),
            formatar_temperatura(temperatura),
            _texto(hash_anterior).upper(),
            _texto(valor_aleatorio),
        )
    )


def calcular_hash(**campos: Any) -> str:
    """SHA-256 do payload em UTF-8, em hexadecimal maiúsculo (64 caracteres)."""
    payload = montar_payload(**campos)
    return hashlib.sha256(payload.encode("utf-8")).hexdigest().upper()


@dataclass
class ResultadoBloco:
    """Estado de um evento/bloco depois da verificação."""

    id_evento: int
    ordem_lote: int
    tipo_evento: str
    id_bloco: int | None
    hash_anterior: str | None
    hash_anterior_esperado: str | None
    hash_actual: str | None
    hash_recalculado: str | None
    estado: str


@dataclass
class ResultadoCadeia:
    """Resultado da verificação de uma cadeia, no mesmo formato de dbo.fn_validar_lote."""

    resultado: str
    num_eventos: int
    num_blocos: int
    id_bloco_falha: int | None
    id_evento_falha: int | None
    detalhe: str
    blocos: list[ResultadoBloco] = field(default_factory=list)

    @property
    def valida(self) -> bool:
        return self.resultado == VALIDA


def _normalizar_hash(valor: Any) -> str | None:
    return None if valor is None else str(valor).strip().upper()


def _ordem_cadeia(linha: dict[str, Any]) -> tuple:
    """Mesma ordem de dbo.fn_detalhe_cadeia: blocos por id_bloco e eventos sem bloco no fim."""
    sem_bloco = linha["id_bloco"] is None
    return (sem_bloco, linha["id_bloco"] or 0, linha["ordem_lote"], linha["id_evento"])


def verificar_cadeia(linhas: Iterable[dict[str, Any]]) -> ResultadoCadeia:
    """Percorre a cadeia de um lote e devolve o primeiro ponto onde falha (secção 7).

    Em cada bloco B:
      - hash_anterior de B diferente do hash_actual do bloco anterior (ou de 64 zeros)
        -> encadeamento quebrado (bloco apagado, inserido ou reordenado);
      - hash recalculado diferente do hash_actual de B -> cadeia comprometida;
      - caso contrário, passa ao bloco seguinte.
    """
    ordenadas = sorted(linhas, key=_ordem_cadeia)
    blocos: list[ResultadoBloco] = []
    anterior_esperado = HASH_GENESE

    for linha in ordenadas:
        if linha["id_bloco"] is None:
            blocos.append(
                ResultadoBloco(
                    id_evento=linha["id_evento"],
                    ordem_lote=linha["ordem_lote"],
                    tipo_evento=linha["tipo_evento"],
                    id_bloco=None,
                    hash_anterior=None,
                    hash_anterior_esperado=None,
                    hash_actual=None,
                    hash_recalculado=None,
                    estado=EVENTO_NAO_SELADO,
                )
            )
            continue

        hash_anterior = _normalizar_hash(linha["hash_anterior"])
        hash_actual = _normalizar_hash(linha["hash_actual"])
        recalculado = calcular_hash(
            id_lote=linha["id_lote"],
            id_evento=linha["id_evento"],
            tipo_evento=linha["tipo_evento"],
            id_empresa=linha["id_empresa"],
            localizacao=linha["localizacao"],
            data_hora=linha["data_hora"],
            temperatura=linha["temperatura"],
            hash_anterior=hash_anterior or "",
            valor_aleatorio=linha["valor_aleatorio"],
        )
        if hash_anterior != anterior_esperado:
            estado = ENCADEAMENTO_QUEBRADO
        elif recalculado != hash_actual:
            estado = CADEIA_COMPROMETIDA
        else:
            estado = VALIDA
        blocos.append(
            ResultadoBloco(
                id_evento=linha["id_evento"],
                ordem_lote=linha["ordem_lote"],
                tipo_evento=linha["tipo_evento"],
                id_bloco=linha["id_bloco"],
                hash_anterior=hash_anterior,
                hash_anterior_esperado=anterior_esperado,
                hash_actual=hash_actual,
                hash_recalculado=recalculado,
                estado=estado,
            )
        )
        # Tal como na BD, o bloco seguinte compara-se com o hash guardado neste bloco
        anterior_esperado = hash_actual or ""

    num_eventos = len(blocos)
    num_blocos = sum(1 for b in blocos if b.id_bloco is not None)
    if num_eventos == 0:
        return ResultadoCadeia(
            SEM_BLOCOS, 0, 0, None, None, "Lote sem eventos nem blocos registados no BookLedger."
        )

    falha = next((b for b in blocos if b.estado != VALIDA), None)
    if falha is None:
        return ResultadoCadeia(
            VALIDA,
            num_eventos,
            num_blocos,
            None,
            None,
            f"Cadeia íntegra: {num_blocos} bloco(s) selado(s) e verificado(s) em Python.",
            blocos,
        )

    if falha.estado == EVENTO_NAO_SELADO:
        detalhe = (
            f"Evento #{falha.id_evento} (ordem {falha.ordem_lote}) não possui bloco selado "
            "no BookLedger."
        )
    elif falha.estado == ENCADEAMENTO_QUEBRADO:
        detalhe = (
            f"Encadeamento quebrado no bloco #{falha.id_bloco} (evento #{falha.id_evento}, "
            f"ordem {falha.ordem_lote}): hash_anterior divergente."
        )
    else:
        detalhe = (
            f"Cadeia comprometida no bloco #{falha.id_bloco} (evento #{falha.id_evento}, "
            f"ordem {falha.ordem_lote}): hash recalculado não coincide com hash_actual."
        )
    return ResultadoCadeia(
        falha.estado,
        num_eventos,
        num_blocos,
        falha.id_bloco,
        falha.id_evento,
        detalhe,
        blocos,
    )
