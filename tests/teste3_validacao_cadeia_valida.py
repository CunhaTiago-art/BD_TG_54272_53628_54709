"""Teste Obrigatório 3 (Secção 13 / RF09, RF10 — Aplicação C):
validação de uma cadeia válida, com o lote de teste obrigatório BAC-NOR-2026-001.

Como consumidor, na Aplicação C:
  1. pesquisa o lote pelo código e pelo EAN (RF09);
  2. confirma a cadeia completa: captura no mar de Barents e venda nas cinco lojas;
  3. verifica a integridade: o servidor (sp_validar_lote) e a verificação em Python
     (ledger.py, que recalcula o SHA-256 de todos os blocos) dão 'Valida';
  4. confirma que o consumidor não consegue escrever na base de dados.
No fim, como administrador, confirma que a validação ficou na auditoria (RF10).
Pode ser repetido: só acrescenta registos de auditoria.

Executar a partir da raiz do repositório:
    python tests/teste3_validacao_cadeia_valida.py
"""

from __future__ import annotations

import sys

from _comum_app_c import (
    imprimir_cabecalho,
    imprimir_ok,
    procurar_lote,
    sessao_admin,
    sessao_consumidor,
)
from app_c_consumidor_auditoria.ledger import VALIDA
from common.db import ErroBaseDados

CODIGO_LOTE = "BAC-NOR-2026-001"
# Eventos dos dados oficiais (o Teste 5 pode acrescentar correções a um lote)
EVENTOS_OFICIAIS = 38
LOJAS_ESPERADAS = 5


def _tem_de_ser_recusada(descricao: str, operacao) -> None:
    try:
        operacao()
    except ErroBaseDados as exc:
        imprimir_ok(f"{descricao}: recusado ({exc})")
    else:
        raise AssertionError(f"{descricao}: a operação foi aceite!")


def executar() -> int:
    imprimir_cabecalho("TESTE 3 — Validação de uma Cadeia Válida (Aplicação C / RF09, RF10)")

    with sessao_consumidor() as (bd, logica):
        # 1. Pesquisa pelo código do lote e pelo EAN do produto
        lote = procurar_lote(logica, CODIGO_LOTE)
        id_lote = int(lote["id_lote"])
        por_ean = logica.pesquisar_lotes(lote["codigo_ean"])
        assert any(l["id_lote"] == id_lote for l in por_ean), "A pesquisa pelo EAN não encontrou o lote."
        imprimir_ok(
            f"Lote {CODIGO_LOTE} encontrado pelo código e pelo EAN {lote['codigo_ean']} "
            f"({lote['nome_produto']}, produtor {lote['nome_produtor']})."
        )

        # 2. Rastreabilidade: cadeia completa, da captura à venda nas cinco lojas
        ficha = logica.obter_ficha_lote(id_lote)
        cronologia = ficha["cronologia"]
        oficiais = [e for e in cronologia if e["tipo_evento"] != "Correcao"]
        assert len(oficiais) == EVENTOS_OFICIAIS, f"Eventos: {len(oficiais)}"
        primeiro = cronologia[0]
        assert primeiro["tipo_evento"] == "Captura", f"Primeiro evento: {primeiro['tipo_evento']}"
        assert "Barents" in (primeiro["localizacao"] or ""), f"Local: {primeiro['localizacao']}"
        datas = [e["data_hora"] for e in cronologia]
        assert datas == sorted(datas), "A linha cronológica não está ordenada no tempo."
        lojas = {e["gln_entidade"] for e in cronologia if e["tipo_evento"] == "Venda"}
        assert len(lojas) == LOJAS_ESPERADAS, f"Lojas com vendas: {len(lojas)}"
        assert ficha["origem"]["pais"] == "NO", f"País de origem: {ficha['origem']['pais']}"
        assert ficha["empresas"] and ficha["certificacoes"], "Faltam empresas ou certificações."
        imprimir_ok(
            f"Cadeia com {len(cronologia)} eventos: captura em '{primeiro['localizacao']}' "
            f"({primeiro['data_hora']}) e vendas em {len(lojas)} lojas; "
            f"{len(ficha['empresas'])} empresas e {len(ficha['certificacoes'])} certificações."
        )

        # 3. Verificação da integridade: servidor e Python
        res = logica.verificar_integridade(id_lote)
        servidor, cliente = res["servidor"], res["cliente"]
        assert servidor["resultado"] == VALIDA, f"Servidor: {servidor['detalhe']}"
        assert cliente.resultado == VALIDA, f"Python: {cliente.detalhe}"
        assert res["concordam"], "O servidor e a verificação em Python não coincidem."
        assert servidor["num_blocos"] == cliente.num_blocos == len(cronologia), "Há eventos sem bloco."
        assert all(b.hash_recalculado == b.hash_actual for b in cliente.blocos)
        assert cliente.blocos[0].hash_anterior == "0" * 64, "O primeiro bloco não parte do génese."
        assert servidor["id_validacao"] is not None, "A validação não ficou na auditoria."
        imprimir_ok(f"Servidor: {servidor['detalhe']}")
        imprimir_ok(f"Python: {cliente.detalhe}")
        id_validacao = int(servidor["id_validacao"])
        username = logica.sessao.username

        # 4. O consumidor só consulta: não pode escrever nem validar todas as cadeias
        _tem_de_ser_recusada(
            "UPDATE direto em dbo.evento",
            lambda: bd.executar("UPDATE dbo.evento SET temperatura = 0 WHERE id_lote = ?", (id_lote,)),
        )
        _tem_de_ser_recusada(
            "INSERT direto na auditoria",
            lambda: bd.executar(
                "INSERT INTO dbo.auditoria_validacao (id_utilizador, id_lote, ambito, resultado, "
                "num_blocos, detalhe) VALUES (?, ?, ?, ?, ?, ?)",
                (logica.sessao.id_utilizador, id_lote, "Lote", VALIDA, 0, "Teste 3"),
            ),
        )
        _tem_de_ser_recusada("Validar todas as cadeias", lambda: bd.consultar("EXEC dbo.sp_validar_todos"))

    # 5. O administrador vê a validação do consumidor na auditoria
    with sessao_admin() as (_bd, admin):
        registos = admin.listar_auditoria(CODIGO_LOTE)
        registo = next((r for r in registos if int(r["id_validacao"]) == id_validacao), None)
        assert registo is not None, f"Registo de auditoria n.º {id_validacao} não encontrado."
        assert registo["username"] == username and registo["resultado"] == VALIDA
        assert registo["ambito"] == "Lote" and registo["id_bloco_falha"] is None
        imprimir_ok(
            f"Auditoria n.º {id_validacao}: {registo['data_hora']}, utilizador {registo['username']}, "
            f"lote {registo['codigo_lote']}, resultado {registo['resultado']}."
        )

    print("\nTESTE 3 CONCLUÍDO COM SUCESSO.")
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
