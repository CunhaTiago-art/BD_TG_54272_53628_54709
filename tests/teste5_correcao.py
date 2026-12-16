"""Teste Obrigatório 5 (Secção 13 / RF04 / RNF02 — Aplicação A):
Correção de um erro através de um novo evento/bloco do tipo Correcao.

Valida:
  1. Escolha determinística de um lote e evento original pertencente à empresa do operador;
  2. Integridade inicial da cadeia (sp_validar_lote == 'Valida');
  3. Imutabilidade (RNF02): tentativas diretas de UPDATE em dbo.evento e DELETE em dbo.bloco
     são recusadas pelo SQL Server (privilégios + triggers);
  4. Registo de um novo evento Correcao via LogicaAppA.registar_correcao (sp_registar_evento);
  5. Preservação integral do evento original (inalterado e visível) + visibilidade da correção
     com id_evento_corrigido e motivo_correcao preenchidos;
  6. Encadeamento criptográfico (hash_anterior do novo bloco == hash_actual anterior) e
     validação auditada da cadeia final (sp_validar_lote == 'Valida', +1 bloco).

Repetível/idempotente: pode ser executado várias vezes com sucesso (cada execução
acrescenta um novo bloco Correcao válido no final da cadeia).

Executar a partir da pasta TG/:
    python tests/teste5_correcao.py
"""

from __future__ import annotations

import sys
from datetime import date, datetime, time, timedelta
from decimal import Decimal

from _comum import imprimir_cabecalho, imprimir_ok, sessao_operador
from common.db import ErroBaseDados
from common.validacao import formatar_data_hora_iso


def _escolher_lote_e_evento_alvo(logica) -> tuple[dict, dict]:
    """Seleciona deterministicamente o primeiro evento não-Correcao da empresa do operador."""
    lotes = sorted(logica.listar_lotes(), key=lambda item: int(item["id_lote"]))
    assert lotes, (
        "Nenhum lote encontrado para a empresa do operador autenticado. "
        "Verifique o povoamento oficial (08_dados_csv_oficiais.sql / 09_seed_complementar.sql)."
    )

    for lote in lotes:
        id_lote = int(lote["id_lote"])
        eventos_empresa = logica.listar_eventos_corrigiveis(id_lote)
        candidatos = [
            ev
            for ev in eventos_empresa
            if ev.get("tipo_evento") != "Correcao" and ev.get("id_bloco") is not None
        ]
        candidatos.sort(key=lambda ev: (int(ev["ordem_lote"]), int(ev["id_evento"])))
        if candidatos:
            return lote, candidatos[0]

    raise AssertionError(
        "Não foi encontrado nenhum evento selado da empresa do operador para testar correção."
    )


def _calcular_data_hora_segura(lote: dict, eventos_lote: list[dict]) -> datetime:
    """Garante data_hora >= data_producao e >= último evento da cadeia."""
    agora = datetime.now().replace(microsecond=0)
    data_prod = lote["data_producao"]
    if isinstance(data_prod, datetime):
        data_prod = data_prod.date()
    minimo = datetime.combine(data_prod, time(12, 0)) if isinstance(data_prod, date) else agora

    datas_ev = [ev["data_hora"] for ev in eventos_lote if isinstance(ev.get("data_hora"), datetime)]
    if datas_ev:
        ultima = max(datas_ev).replace(microsecond=0) + timedelta(minutes=1)
        if ultima > minimo:
            minimo = ultima

    return agora if agora >= minimo else minimo


def _calcular_temperatura_segura(lote: dict) -> str:
    """Devolve uma temperatura válida dentro de [temp_min, temp_max] do produto."""
    tmin = Decimal(str(lote["temp_min"]))
    tmax = Decimal(str(lote["temp_max"]))
    media = ((tmin + tmax) / Decimal("2")).quantize(Decimal("0.01"))
    return f"{media:.2f}"


def executar() -> int:
    imprimir_cabecalho("TESTE 5 — Correção por Novo Bloco Correcao (Aplicação A / RF04 / RNF02)")

    with sessao_operador() as (bd, _dados, logica, sessao):
        imprimir_ok(
            f"Autenticado como '{sessao.username}' ({sessao.nome_empresa}, GLN {sessao.gln_empresa})."
        )

        # 1. Seleção determinística do lote e evento alvo
        lote, ev_orig = _escolher_lote_e_evento_alvo(logica)
        id_lote = int(lote["id_lote"])
        codigo_lote = str(lote["codigo_lote"])
        id_ev_orig = int(ev_orig["id_evento"])
        id_bloco_orig = int(ev_orig["id_bloco"])

        eventos_antes = logica.listar_eventos(id_lote=id_lote)
        assert eventos_antes, f"O lote {codigo_lote} não devolveu eventos."

        cadeia_antes = logica.obter_detalhe_cadeia(id_lote)
        assert cadeia_antes, f"A cadeia do lote {codigo_lote} está vazia."

        val_antes = logica.validar_cadeia_lote(id_lote, registar_auditoria=False)
        assert val_antes.get("resultado") == "Valida", (
            f"A cadeia inicial do lote {codigo_lote} não está válida: {val_antes}"
        )

        qtd_eventos_antes = int(val_antes["num_eventos"])
        qtd_blocos_antes = int(val_antes["num_blocos"])
        max_ordem_antes = max(int(e["ordem_lote"]) for e in eventos_antes)
        ultimo_hash_antes = str(cadeia_antes[-1]["hash_actual"]).strip().upper()

        snapshot_orig = (
            ev_orig["tipo_evento"],
            ev_orig["data_hora"],
            ev_orig["localizacao"],
            ev_orig["temperatura"],
            ev_orig["observacoes"],
            ev_orig["id_bloco"],
            ev_orig["hash_actual"],
        )

        imprimir_ok(
            f"Alvo selecionado: lote {codigo_lote} (ID {id_lote}) | "
            f"evento #{id_ev_orig} (ordem {ev_orig['ordem_lote']}, {ev_orig['tipo_evento']}, "
            f"bloco #{id_bloco_orig}) | cadeia inicial válida com {qtd_blocos_antes} bloco(s)."
        )

        # 2. Confirmação de imutabilidade (RNF02): UPDATE evento e DELETE bloco têm de falhar
        try:
            bd.executar(
                "UPDATE dbo.evento SET observacoes = ? WHERE id_evento = ?",
                ("Tentativa indevida de alteração direta (Teste 5)", id_ev_orig),
            )
        except ErroBaseDados:
            imprimir_ok("Imutabilidade confirmada: UPDATE direto em dbo.evento foi recusado.")
        else:
            raise AssertionError("ERRO CRÍTICO (RNF02): UPDATE direto em dbo.evento não foi bloqueado!")

        try:
            bd.executar("DELETE FROM dbo.bloco WHERE id_bloco = ?", (id_bloco_orig,))
        except ErroBaseDados:
            imprimir_ok("Imutabilidade confirmada: DELETE direto em dbo.bloco foi recusado.")
        else:
            raise AssertionError("ERRO CRÍTICO (RNF02): DELETE direto em dbo.bloco não foi bloqueado!")

        # 3. Registo da correção através da lógica real da Aplicação A (novo bloco Correcao)
        dt_corr = _calcular_data_hora_segura(lote, eventos_antes)
        temp_corr = _calcular_temperatura_segura(lote)
        motivo_esperado = (
            f"Teste 5: retificação de registo do evento #{id_ev_orig} "
            f"(ordem {ev_orig['ordem_lote']}) sem alterar o histórico original."
        )
        obs_esperada = f"Leitura aferida para {temp_corr} °C dentro do intervalo do produto."

        res_corr = logica.registar_correcao(
            id_lote=id_lote,
            id_evento_corrigido=id_ev_orig,
            motivo_correcao=motivo_esperado,
            data_hora=formatar_data_hora_iso(dt_corr),
            localizacao=str(ev_orig["localizacao"]),
            temperatura=temp_corr,
            observacoes=obs_esperada,
        )

        id_ev_novo = int(res_corr["id_evento"])
        id_bloco_novo = int(res_corr["id_bloco"])
        ordem_nova = int(res_corr["ordem_lote"])
        hash_novo = str(res_corr["hash_actual"]).strip().upper()

        assert id_ev_novo != id_ev_orig, "A correção tem de gerar um novo id_evento."
        assert id_bloco_novo > id_bloco_orig, "A correção tem de gerar um novo id_bloco."
        assert ordem_nova == max_ordem_antes + 1, (
            f"Esperada ordem {max_ordem_antes + 1}, obtida {ordem_nova}."
        )
        assert len(hash_novo) == 64, f"Hash SHA-256 inválido: '{hash_novo}'."

        imprimir_ok(
            f"Novo bloco de correção selado: evento #{id_ev_novo} (ordem {ordem_nova}), "
            f"bloco #{id_bloco_novo}, hash {hash_novo[:16]}..."
        )

        # 4. Verifica que o evento original permanece visível e inalterado, e a correção está ligada
        eventos_depois = logica.listar_eventos(id_lote=id_lote)
        ev_orig_depois = next((e for e in eventos_depois if int(e["id_evento"]) == id_ev_orig), None)
        ev_novo_depois = next((e for e in eventos_depois if int(e["id_evento"]) == id_ev_novo), None)

        assert ev_orig_depois is not None, "O evento original desapareceu da vista v_eventos_empresa!"
        assert ev_novo_depois is not None, "O novo evento Correcao não aparece em v_eventos_empresa!"

        snapshot_orig_depois = (
            ev_orig_depois["tipo_evento"],
            ev_orig_depois["data_hora"],
            ev_orig_depois["localizacao"],
            ev_orig_depois["temperatura"],
            ev_orig_depois["observacoes"],
            ev_orig_depois["id_bloco"],
            ev_orig_depois["hash_actual"],
        )
        assert snapshot_orig_depois == snapshot_orig, (
            "O evento original foi alterado!\n"
            f"Antes : {snapshot_orig}\nDepois: {snapshot_orig_depois}"
        )

        assert ev_novo_depois["tipo_evento"] == "Correcao", (
            f"Tipo esperado 'Correcao', obtido '{ev_novo_depois['tipo_evento']}'."
        )
        assert int(ev_novo_depois["id_evento_corrigido"]) == id_ev_orig, (
            f"id_evento_corrigido esperado {id_ev_orig}, obtido {ev_novo_depois['id_evento_corrigido']}."
        )
        assert str(ev_novo_depois["motivo_correcao"]).strip() == motivo_esperado, (
            f"motivo_correcao divergente: '{ev_novo_depois['motivo_correcao']}'."
        )
        imprimir_ok(
            "Evento original preservado intacto e evento Correcao ligado via id_evento_corrigido "
            "com motivo_correcao confirmado."
        )

        # 5. Verifica encadeamento criptográfico bloco a bloco (fn_detalhe_cadeia)
        cadeia_depois = logica.obter_detalhe_cadeia(id_lote)
        assert len(cadeia_depois) == qtd_blocos_antes + 1, (
            f"Esperados {qtd_blocos_antes + 1} blocos na cadeia, obtidos {len(cadeia_depois)}."
        )
        ultimo_bloco = cadeia_depois[-1]
        assert int(ultimo_bloco["id_bloco"]) == id_bloco_novo
        assert str(ultimo_bloco["hash_anterior"]).strip().upper() == ultimo_hash_antes, (
            "Encadeamento incorreto: hash_anterior do novo bloco não coincide com o hash anterior."
        )
        assert str(ultimo_bloco["hash_actual"]).strip().upper() == hash_novo
        assert all(b["estado_bloco"] == "Valida" for b in cadeia_depois), (
            "Foram detetados blocos inválidos em fn_detalhe_cadeia."
        )
        imprimir_ok(
            f"Encadeamento SHA-256 verificado: hash_anterior={ultimo_hash_antes[:16]}... "
            f"-> hash_actual={hash_novo[:16]}..."
        )

        # 6. Validação auditada final via sp_validar_lote
        val_depois = logica.validar_cadeia_lote(id_lote, registar_auditoria=True)
        assert val_depois.get("resultado") == "Valida", (
            f"Validação final falhou: {val_depois}"
        )
        assert int(val_depois["num_eventos"]) == qtd_eventos_antes + 1
        assert int(val_depois["num_blocos"]) == qtd_blocos_antes + 1
        assert val_depois.get("id_bloco_falha") is None
        assert val_depois.get("id_validacao") is not None

        imprimir_ok(
            f"Validação auditada (auditoria #{val_depois['id_validacao']}): "
            f"resultado='{val_depois['resultado']}', eventos={val_depois['num_eventos']}, "
            f"blocos={val_depois['num_blocos']}."
        )

    print("\nTESTE 5 CONCLUÍDO COM SUCESSO.")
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
