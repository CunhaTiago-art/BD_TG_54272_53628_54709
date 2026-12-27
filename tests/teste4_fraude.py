"""Teste Obrigatório 4 (Secção 13 / RNF02, RF10 — Aplicação C):
fraude por alteração direta de um evento na base de dados, detetada pela validação
como cadeia comprometida.

  1. Confirma que a role da aplicação (rl_admin) não consegue alterar eventos nem blocos.
  2. Com a ligação privilegiada [fraude] (dono da BD), altera diretamente:
       a) a temperatura de um transporte do lote BAC-NOR-2026-001 (esconder uma quebra de frio);
       b) a localização da captura (falsificar a origem).
  3. Em cada caso, a validação do servidor e a verificação em Python indicam
     'CadeiaComprometida' no bloco do evento alterado; a validação global também o deteta
     e é gerado um alerta crítico (nível 4).
  4. Repõe sempre o valor original (mesmo se o teste falhar), volta a validar e resolve os
     alertas gerados, deixando as 14 cadeias válidas. Pode ser repetido.

Executar a partir da raiz do repositório:
    python tests/teste4_fraude.py
"""

from __future__ import annotations

import sys
from decimal import Decimal

from _comum_app_c import imprimir_cabecalho, imprimir_ok, procurar_lote, sessao_admin
from app_c_consumidor_auditoria.ledger import CADEIA_COMPROMETIDA, VALIDA
from app_c_consumidor_auditoria.logica import LogicaAdmin
from common.db import ErroBaseDados

CODIGO_LOTE = "BAC-NOR-2026-001"


def _tem_de_ser_recusada(descricao: str, operacao) -> None:
    try:
        operacao()
    except ErroBaseDados as exc:
        imprimir_ok(f"{descricao}: recusado ({exc})")
    else:
        raise AssertionError(f"{descricao}: a operação foi aceite!")


def _todas_validas(admin: LogicaAdmin) -> int:
    estado = admin.estado_cadeias()
    invalidas = [c["codigo_lote"] for c in estado if c["estado_cadeia"] != VALIDA]
    assert not invalidas, f"Cadeias inválidas: {invalidas}"
    return len(estado)


def _simular(admin: LogicaAdmin, id_lote: int, evento: dict, campo: str, novo: str) -> None:
    """Adultera um campo do evento, confirma a deteção e repõe o valor original."""
    try:
        res = admin.fraude.adulterar(id_lote, int(evento["id_evento"]), campo, novo)
        alt = res["alteracao"]
        assert res["antes"]["servidor"]["resultado"] == VALIDA, "A cadeia não era válida antes."
        assert res["trigger_ativo"], "O trigger trg_evento_imutavel ficou desativado."
        imprimir_ok(
            f"Evento #{alt['ordem_lote']} ({evento['tipo_evento']}): campo '{campo}' alterado na BD "
            f"de '{alt['original']}' para '{alt['novo']}' (trigger de imutabilidade reativado)."
        )

        servidor, cliente = res["depois"]["servidor"], res["depois"]["cliente"]
        bloco = int(evento["id_bloco"])
        assert servidor["resultado"] == CADEIA_COMPROMETIDA, f"Servidor: {servidor['detalhe']}"
        assert int(servidor["id_bloco_falha"]) == bloco, f"Bloco da falha: {servidor['id_bloco_falha']}"
        assert cliente.resultado == CADEIA_COMPROMETIDA and cliente.id_bloco_falha == bloco
        assert cliente.id_evento_falha == int(evento["id_evento"])
        assert res["depois"]["concordam"]
        imprimir_ok(f"Servidor: {servidor['detalhe']}")
        imprimir_ok(f"Python: {cliente.detalhe}")

        # A validação global (auditoria 'Todos') também deteta a fraude, e só neste lote
        global_ = admin.validar_todos()
        invalidas = {l["codigo_lote"]: l for l in global_["invalidas"]}
        assert list(invalidas) == [CODIGO_LOTE], f"Lotes inválidos: {list(invalidas)}"
        assert invalidas[CODIGO_LOTE]["resultado"] == CADEIA_COMPROMETIDA
        imprimir_ok(
            f"Validação de todas as cadeias: {global_['validas']} válidas e só {CODIGO_LOTE} comprometida."
        )

        alertas = admin.alertas_integridade_ativos(id_lote)
        assert any(a["tipo_alerta"] == CADEIA_COMPROMETIDA and a["nivel"] == 4 for a in alertas)
        imprimir_ok("Gerado um alerta crítico (nível 4) de cadeia comprometida.")
    finally:
        if admin.fraude.pendente is not None:
            rep = admin.fraude.repor()
            assert rep["validacao"]["servidor"]["resultado"] == VALIDA, "A reposição não validou."
            assert rep["validacao"]["cliente"].resultado == VALIDA
            assert rep["trigger_ativo"], "O trigger trg_evento_imutavel ficou desativado."
            imprimir_ok(
                f"Valor original reposto: cadeia válida de novo; alertas resolvidos: "
                f"{rep['alertas_resolvidos']}."
            )

    assert not admin.alertas_integridade_ativos(id_lote), "Ficaram alertas de integridade ativos."
    reposto = next(e for e in admin.obter_cronologia(id_lote) if e["id_evento"] == evento["id_evento"])
    assert reposto[campo] == evento[campo], f"O valor não foi reposto: {reposto[campo]!r}"


def executar() -> int:
    imprimir_cabecalho("TESTE 4 — Deteção de Fraude por Alteração Direta (Aplicação C / RNF02)")

    with sessao_admin() as (bd, admin):
        total = _todas_validas(admin)
        imprimir_ok(f"Situação inicial: as {total} cadeias estão válidas.")

        lote = procurar_lote(admin, CODIGO_LOTE)
        id_lote = int(lote["id_lote"])
        cronologia = admin.obter_cronologia(id_lote)
        transporte = next(
            e for e in cronologia if e["tipo_evento"] == "Transporte" and e["temperatura"] is not None
        )
        captura = next(e for e in cronologia if e["tipo_evento"] == "Captura")

        # 1. Os privilégios impedem a fraude pelos utilizadores das aplicações
        _tem_de_ser_recusada(
            "UPDATE em dbo.evento pela role rl_admin",
            lambda: bd.executar(
                "UPDATE dbo.evento SET temperatura = ? WHERE id_evento = ?",
                (Decimal("-1.00"), transporte["id_evento"]),
            ),
        )
        _tem_de_ser_recusada(
            "DELETE em dbo.bloco pela role rl_admin",
            lambda: bd.executar("DELETE FROM dbo.bloco WHERE id_evento = ?", (transporte["id_evento"],)),
        )

        # 2 e 3. Fraude feita por quem tem todos os privilégios: a validação deteta-a
        temperatura_falsa = Decimal(transporte["temperatura"]) - Decimal("3.50")
        _simular(admin, id_lote, transporte, "temperatura", str(temperatura_falsa))
        _simular(admin, id_lote, captura, "localizacao", "Mar do Norte (origem falsificada)")

        # 4. Tudo reposto
        _todas_validas(admin)
        imprimir_ok(f"Situação final: as {total} cadeias voltaram a estar válidas.")

    print("\nTESTE 4 CONCLUÍDO COM SUCESSO.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(executar())
    except AssertionError as exc:
        print(f"\n[FALHA] {exc}", file=sys.stderr)
        sys.exit(1)
    except Exception as exc:
        print(f"\n[ERRO] {exc}", file=sys.stderr)
        sys.exit(2)
