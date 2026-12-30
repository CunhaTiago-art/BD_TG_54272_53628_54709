"""Teste Obrigatório 2 (Secção 13 / RF07, RF08 — Aplicação B):
geração de um alerta de prioridade alta e o seu tratamento na Aplicação B.

O alerta é gerado pelo trigger trg_evento_alertas_automaticos quando a quebra da cadeia
de frio do lote SAL-NOR-2026-014 dura mais de 30 minutos. O teste:
  1. encontra o alerta ativo através dos filtros da aplicação;
  2. confirma a prioridade Alta, o nível 3 ou 4 e o evento que o originou;
  3. resolve-o e confirma quem o resolveu, quando e com que nota;
  4. confirma que não pode ser resolvido duas vezes.

Executar a partir da raiz do repositório:
    python tests/teste2_alerta_quebra_frio.py
    python tests/teste2_alerta_quebra_frio.py --gerar

Com --gerar, se já não houver alerta ativo, provoca uma nova quebra de frio com duas
receções de 1 kg fora do intervalo de temperatura. ATENÇÃO: esses dois eventos ficam
selados e não podem ser apagados, por isso convém usar a opção só numa BD local.
"""

from __future__ import annotations

import sys
from datetime import datetime, timedelta

from _comum_lojas import (
    imprimir_cabecalho,
    imprimir_ok,
    obter_lote_da_loja,
    sessao_gestor,
    validar_cadeia,
)
from common.db import ErroBaseDados
from common.validacao import formatar_data_hora_iso

CODIGO_LOTE = "SAL-NOR-2026-014"
NOTA = "Teste 2: lote retirado da prateleira e transportadora notificada."


def _alertas_frio(logica, estado: str) -> list[dict]:
    alertas = logica.listar_alertas(prioridade="Alta", estado=estado, tipo_alerta="QuebraFrio")
    return [a for a in alertas if a["codigo_lote"] == CODIGO_LOTE]


def _provocar_quebra(logica) -> None:
    """Duas leituras a 9 °C (máximo do produto: 2 °C) separadas por 40 minutos."""
    lote = next(l for l in logica.listar_lotes_para_rececao() if l["codigo_lote"] == CODIGO_LOTE)
    fim = datetime.now().replace(microsecond=0)
    for momento in (fim - timedelta(minutes=40), fim):
        logica.registar_rececao(
            lote,
            data_hora=formatar_data_hora_iso(momento),
            quantidade="1",
            temperatura="9",
            observacoes="Teste 2: leitura fora do intervalo de temperatura.",
        )


def executar(gerar: bool) -> int:
    imprimir_cabecalho("TESTE 2 — Alerta de Prioridade Alta e Tratamento (Aplicação B / RF08)")

    with sessao_gestor() as (bd, logica):
        id_lote = int(obter_lote_da_loja(logica, CODIGO_LOTE)["id_lote"])

        ativos = _alertas_frio(logica, "Ativo")
        if not ativos and gerar:
            _provocar_quebra(logica)
            imprimir_ok("Quebra de frio provocada: duas receções a 9 °C com 40 minutos de intervalo.")
            ativos = _alertas_frio(logica, "Ativo")
        assert ativos, (
            "Não há nenhum alerta de quebra de frio ativo: provavelmente já foi resolvido numa "
            "execução anterior. Reponha a BD ou use a opção --gerar numa BD local."
        )

        # 1 e 2. Alerta gerado automaticamente, visível com os filtros da aplicação
        alerta = ativos[0]
        id_alerta = int(alerta["id_alerta"])
        assert alerta["nivel"] in (3, 4), f"Nível inesperado: {alerta['nivel']}."
        assert alerta["id_evento"] is not None, "O alerta não indica o evento de origem."
        imprimir_ok(
            f"Alerta {id_alerta}: prioridade {alerta['prioridade']}, nível {alerta['nivel']} "
            f"({alerta['designacao_nivel']}), gerado pelo evento {alerta['id_evento']}."
        )
        imprimir_ok(alerta["motivo"])

        # 3. Tratamento
        logica.resolver_alerta(id_alerta, NOTA)
        assert id_alerta not in [a["id_alerta"] for a in _alertas_frio(logica, "Ativo")]
        resolvido = next(
            a for a in _alertas_frio(logica, "Resolvido") if a["id_alerta"] == id_alerta
        )
        assert resolvido["resolvido_por"] == logica.sessao.nome
        assert resolvido["data_hora_resolucao"] is not None
        assert resolvido["nota_resolucao"] == NOTA
        imprimir_ok(
            f"Resolvido por {resolvido['resolvido_por']} em {resolvido['data_hora_resolucao']}."
        )
        assert all(
            n["lida"] for n in logica.listar_notificacoes() if n["id_alerta"] == id_alerta
        ), "A notificação do alerta resolvido continua por ler."

        # 4. Um alerta resolvido não volta a ser resolvido
        try:
            logica.resolver_alerta(id_alerta, "Segunda tentativa")
        except ErroBaseDados as exc:
            imprimir_ok(f"Segunda resolução recusada: {exc}")
        else:
            raise AssertionError("O mesmo alerta foi resolvido duas vezes.")

        cadeia = validar_cadeia(bd, id_lote)
        assert cadeia["resultado"] == "Valida", cadeia
        imprimir_ok(f"Cadeia do lote continua válida ({cadeia['num_blocos']} blocos).")

    print("\nTESTE 2 CONCLUÍDO COM SUCESSO.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(executar("--gerar" in sys.argv[1:]))
    except AssertionError as exc:
        print(f"\n[FALHA] {exc}", file=sys.stderr)
        sys.exit(1)
    except Exception as exc:
        print(f"\n[ERRO] {exc}", file=sys.stderr)
        sys.exit(2)
