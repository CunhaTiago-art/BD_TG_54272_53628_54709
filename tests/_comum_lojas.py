"""Utilitários comuns dos Testes 2 e 6 (Elemento 2 — perfil Gestor de Loja).

Sem palavras-passe no código: lê [gestor_loja] e [testes_gestor_loja] do config.ini
ou as variáveis de ambiente BOOKLEDGER_LOJA_USER e BOOKLEDGER_LOJA_PASSWORD.
"""

from __future__ import annotations

import getpass
import os
from contextlib import contextmanager
from typing import Any, Iterator

from _comum import imprimir_aviso, imprimir_cabecalho, imprimir_ok  # noqa: F401 (reexportados)
from app_b_lojas.dados import DadosAppB
from app_b_lojas.logica import LogicaAppB
from common.auth import autenticar, terminar_sessao
from common.db import LigacaoBD, abrir_ligacao, carregar_config


@contextmanager
def sessao_gestor() -> Iterator[tuple[LigacaoBD, LogicaAppB]]:
    """Abre a ligação, autentica o gestor de loja e encerra sempre a sessão no fim."""
    cfg = carregar_config()
    sec = cfg["testes_gestor_loja"] if cfg.has_section("testes_gestor_loja") else {}
    username = os.environ.get("BOOKLEDGER_LOJA_USER") or sec.get("username") or "gestor.lis01"
    password = os.environ.get("BOOKLEDGER_LOJA_PASSWORD") or sec.get("password")
    if not password:
        password = getpass.getpass(f"Palavra-passe da conta '{username}' (Gestor de Loja): ")

    bd = abrir_ligacao(secao_credenciais="gestor_loja")
    try:
        sessao = autenticar(bd, username, password, perfil_esperado="GestorLoja")
        imprimir_ok(f"Autenticado como '{username}', loja {sessao.codigo_loja}.")
        yield bd, LogicaAppB(DadosAppB(bd), sessao)
    finally:
        terminar_sessao(bd)
        bd.fechar()


def obter_lote_da_loja(logica: LogicaAppB, codigo_lote: str) -> dict[str, Any]:
    lotes = logica.listar_existencias(texto=codigo_lote)
    assert len(lotes) == 1, f"O lote {codigo_lote} não foi recebido nesta loja (use LIS01)."
    return lotes[0]


def validar_cadeia(bd: LigacaoBD, id_lote: int) -> dict[str, Any]:
    linha = bd.consultar_um(
        "SELECT resultado, num_eventos, num_blocos FROM dbo.fn_validar_lote(?)", (id_lote,)
    )
    assert linha is not None
    return linha
