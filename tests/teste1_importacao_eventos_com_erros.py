"""Teste Obrigatório 1 (Secção 13 / RF05 — Aplicação A):
Importação do ficheiro oficial csv/eventos_com_erros.csv (8 linhas inválidas).

Valida:
  1. Leitura e pré-visualização local pela lógica da Aplicação A (LogicaAppA);
  2. Importação via dbo.stg_eventos + dbo.sp_importar_eventos sob role rl_operador;
  3. Rejeição integral das 8 linhas inválidas (0 importados, 0 duplicados, 8 rejeitados);
  4. Registo dos 8 motivos individuais em dbo.erro_importacao;
  5. Nenhuma alteração indevida em eventos/blocos e limpeza de dbo.stg_eventos.

Executar a partir da pasta TG/:
    python tests/teste1_importacao_eventos_com_erros.py
"""

from __future__ import annotations

import sys

from _comum import (
    RAIZ_TG,
    imprimir_aviso,
    imprimir_cabecalho,
    imprimir_ok,
    sessao_operador,
)

CSV_ERROS = RAIZ_TG / "csv" / "eventos_com_erros.csv"
GLN_GARDUNHA = "5603045499874"

# Motivos esperados em dbo.erro_importacao para cada um dos 8 lotes de eventos_com_erros.csv
# quando executado pelo operador op.gardunha (GLN 5603045499874).
MOTIVOS_ESPERADOS_GARDUNHA: dict[str, tuple[str, str]] = {
    "XXX-NAO-2026-999": ("Lote inexistente", "lote inexistente"),
    "MIR-FUN-2026-007": ("Tipo de evento inválido", "tipo de evento inválido (Teletransporte)"),
    "CER-FUN-2026-012": ("Data/hora ISO inválida", "data/hora ISO inválida (2026-13-45T25:61:00)"),
    "TRU-MAN-2026-004": ("Temperatura inválida", "temperatura não numérica ('frio')"),
    "DOU-VIA-2026-011": ("GLN de entidade inexistente", "GLN inexistente (5609999999999)"),
    "ROB-CVI-2026-005": ("anterior à data de produção", "data anterior à produção do lote"),
    "SAL-NOR-2026-014": ("Coordenadas fora dos limites", "latitude inválida (123.0000)"),
    "POS-MIR-2026-009": ("ordem_corrigida", "Correcao sem ordem_corrigida / motivo"),
}


def executar() -> int:
    imprimir_cabecalho("TESTE 1 — Importação de eventos_com_erros.csv (Aplicação A / RF05)")

    assert CSV_ERROS.is_file(), f"Ficheiro oficial em falta: {CSV_ERROS}"
    imprimir_ok(f"Ficheiro oficial localizado: {CSV_ERROS}")

    with sessao_operador() as (_bd, _dados, logica, sessao):
        imprimir_ok(
            f"Autenticado como '{sessao.username}' ({sessao.nome_empresa}, GLN {sessao.gln_empresa})."
        )

        # 1. Pré-visualização e validação local (App A)
        prev = logica.previsualizar_csv_eventos(CSV_ERROS)
        assert prev["total_linhas"] == 8, f"Esperadas 8 linhas no CSV, obtidas {prev['total_linhas']}."
        assert prev["validas_local"] == 0, (
            f"Nenhuma linha de eventos_com_erros.csv deveria ser válida localmente, "
            f"mas obteve-se validas_local={prev['validas_local']}."
        )
        assert prev["invalidas_local"] >= 6, (
            f"A pré-visualização local devia sinalizar >= 6 erros imediatos, "
            f"obteve {prev['invalidas_local']}."
        )
        imprimir_ok(
            f"Pré-visualização local concluída: total={prev['total_linhas']}, "
            f"válidas={prev['validas_local']}, pendentes BD={prev['pendentes_bd']}, "
            f"inválidas locais={prev['invalidas_local']}."
        )

        # 2. Contagem de eventos e blocos da empresa ANTES da importação
        eventos_antes = logica.listar_eventos()
        qtd_eventos_antes = len(eventos_antes)
        qtd_blocos_antes = sum(1 for e in eventos_antes if e.get("id_bloco") is not None)

        # 3. Importação via staging + sp_importar_eventos (App A / role rl_operador)
        rel = logica.importar_csv_eventos(CSV_ERROS)

        assert rel["total_linhas"] == 8, f"Total esperado 8, obtido {rel['total_linhas']}."
        assert rel["importados"] == 0, f"Esperados 0 importados, obtidos {rel['importados']}."
        assert rel["ignorados_duplicados"] == 0, (
            f"Esperados 0 duplicados, obtidos {rel['ignorados_duplicados']}."
        )
        assert rel["rejeitados"] == 8, f"Esperados 8 rejeitados, obtidos {rel['rejeitados']}."
        assert rel["id_execucao"], "id_execucao da importação não foi devolvido."

        erros_bd = rel["erros_bd"]
        assert len(erros_bd) == 8, (
            f"Esperados 8 registos em dbo.erro_importacao para esta execução, obtidos {len(erros_bd)}."
        )
        imprimir_ok(
            f"sp_importar_eventos (execução {rel['id_execucao']}): "
            f"importados={rel['importados']}, duplicados={rel['ignorados_duplicados']}, "
            f"rejeitados={rel['rejeitados']}."
        )

        # 4. Verifica que todos os 8 lotes constam do relatório de erros com motivos individuais
        erros_por_lote = {str(e["valor"]).strip().upper(): str(e["motivo"]) for e in erros_bd}
        for codigo_lote, (trecho_esperado, descricao) in MOTIVOS_ESPERADOS_GARDUNHA.items():
            assert codigo_lote in erros_por_lote, (
                f"Lote '{codigo_lote}' ausente do relatório dbo.erro_importacao."
            )
            motivo_real = erros_por_lote[codigo_lote]
            if sessao.gln_empresa == GLN_GARDUNHA:
                assert trecho_esperado.lower() in motivo_real.lower(), (
                    f"Motivo inesperado para {codigo_lote} ({descricao}): "
                    f"esperava '{trecho_esperado}', obteve '{motivo_real}'."
                )
            else:
                assert motivo_real.strip(), f"Motivo vazio para {codigo_lote}."

        if sessao.gln_empresa != GLN_GARDUNHA:
            imprimir_aviso(
                f"Teste executado com GLN {sessao.gln_empresa} (em vez de op.gardunha/{GLN_GARDUNHA}); "
                "as 8 linhas foram rejeitadas, incluindo rejeições por isolamento de empresa."
            )
        else:
            imprimir_ok("Todos os 8 motivos específicos de rejeição foram validados individualmente.")

        # 5. Confirma que nenhum evento/bloco foi inserido e que stg_eventos ficou limpa
        eventos_depois = logica.listar_eventos()
        qtd_eventos_depois = len(eventos_depois)
        qtd_blocos_depois = sum(1 for e in eventos_depois if e.get("id_bloco") is not None)
        assert qtd_eventos_depois == qtd_eventos_antes, (
            f"Contagem de eventos alterada indevidamente: {qtd_eventos_antes} -> {qtd_eventos_depois}."
        )
        assert qtd_blocos_depois == qtd_blocos_antes, (
            f"Contagem de blocos alterada indevidamente: {qtd_blocos_antes} -> {qtd_blocos_depois}."
        )

        restantes_stg = logica.contar_staging_eventos()
        assert restantes_stg == 0, f"dbo.stg_eventos deveria estar vazia, contém {restantes_stg} linha(s)."
        imprimir_ok(
            f"Integridade preservada: 0 eventos/blocos inseridos ({qtd_eventos_depois} mantidos) "
            "e dbo.stg_eventos limpa."
        )

        # Tabela resumo pronta para documentação no Capítulo 7 do relatório
        print("\nRelatório de Erros (dbo.erro_importacao):")
        for e in erros_bd:
            print(f"  - Linha {e['linha']:>2} | {e['valor']:<18} | {e['motivo']}")

    print("\nTESTE 1 CONCLUÍDO COM SUCESSO.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(executar())
    except AssertionError as exc:
        print(f"\n[FALHA DE ASSERÇÃO] {exc}", file=sys.stderr)
        sys.exit(1)
    except Exception as exc:
        print(f"\n[ERRO] {exc}", file=sys.stderr)
        sys.exit(2)
