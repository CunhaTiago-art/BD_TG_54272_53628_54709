"""Teste Obrigatório 6 (Secção 13 / RF06, RNF04 — Aplicação B):
tentativa de venda de um lote recolhido (ALF-AND-2026-031), que tem de ser recusada.

O teste tenta contornar a proibição de três formas:
  1. pela Aplicação B (sp_registar_venda recusa);
  2. registando diretamente um evento de Venda (o trigger trg_evento_venda_recolhido recusa);
  3. escrevendo diretamente na tabela dbo.venda (a role rl_gestor_loja não tem permissão).
No fim confirma que nada ficou registado. Pode ser repetido sem alterar os dados.

Executar a partir da raiz do repositório:
    python tests/teste6_venda_lote_recolhido.py
"""

from __future__ import annotations

import sys
from datetime import datetime

from _comum_lojas import (
    imprimir_cabecalho,
    imprimir_ok,
    obter_lote_da_loja,
    sessao_gestor,
    validar_cadeia,
)
from common.db import ErroBaseDados
from common.validacao import formatar_data_hora_iso

CODIGO_LOTE = "ALF-AND-2026-031"


def _tem_de_falhar(descricao: str, texto_esperado: str, operacao) -> None:
    """Executa a operação e exige que falhe pelo motivo certo, e não por outro erro."""
    try:
        operacao()
    except ErroBaseDados as exc:
        assert texto_esperado in str(exc).lower(), f"{descricao}: recusada por outro motivo: {exc}"
        imprimir_ok(f"{descricao}: {exc}")
    else:
        raise AssertionError(f"{descricao}: a operação foi aceite!")


def executar() -> int:
    imprimir_cabecalho("TESTE 6 — Venda de um Lote Recolhido (Aplicação B / RF06)")

    with sessao_gestor() as (bd, logica):
        lote = obter_lote_da_loja(logica, CODIGO_LOTE)
        id_lote = int(lote["id_lote"])
        assert lote["estado_lote"] == "Recolhido", f"Estado inesperado: {lote['estado_lote']}."
        cadeia_antes = validar_cadeia(bd, id_lote)
        imprimir_ok(f"Lote {CODIGO_LOTE} recolhido, com {cadeia_antes['num_eventos']} eventos.")

        agora = datetime.now().replace(microsecond=0)
        _tem_de_falhar(
            "Venda pela Aplicação B",
            "recolhido",
            lambda: logica.registar_venda(
                lote,
                data_hora=formatar_data_hora_iso(agora),
                quantidade="1",
                preco_unitario="1.99",
            ),
        )
        _tem_de_falhar(
            "Evento de Venda direto",
            "recolhido",
            lambda: bd.consultar(
                "EXEC dbo.sp_registar_evento @id_lote = ?, @tipo_evento = ?, "
                "@data_hora = ?, @localizacao = ?",
                (id_lote, "Venda", agora, "Teste 6"),
            ),
        )
        _tem_de_falhar(
            "INSERT direto em dbo.venda",
            "acesso recusado",
            lambda: bd.executar(
                "INSERT INTO dbo.venda (id_evento, id_loja, quantidade, preco_unitario) "
                "VALUES (?, ?, ?, ?)",
                (1, logica.sessao.id_loja, 1, 1),
            ),
        )

        # Atomicidade (RNF04): nenhuma das tentativas deixou eventos, blocos ou vendas
        depois = obter_lote_da_loja(logica, CODIGO_LOTE)
        assert depois["num_vendas_loja"] == lote["num_vendas_loja"], "Ficou registada uma venda."
        cadeia_depois = validar_cadeia(bd, id_lote)
        assert cadeia_depois == cadeia_antes, f"A cadeia mudou: {cadeia_depois}"
        assert cadeia_depois["resultado"] == "Valida"
        imprimir_ok("Nada ficou registado: mesmos eventos, blocos e vendas, e cadeia válida.")

    print("\nTESTE 6 CONCLUÍDO COM SUCESSO.")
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
