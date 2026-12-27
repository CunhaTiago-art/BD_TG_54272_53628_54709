"""Utilitários comuns dos Testes 3 e 4 (Elemento 3 — perfis Consumidor e Administrador).

Sem palavras-passe no código: lê [consumidor], [admin], [fraude], [testes_consumidor] e
[testes_admin] do config.ini, ou as variáveis de ambiente BOOKLEDGER_CONSUMIDOR_USER,
BOOKLEDGER_CONSUMIDOR_PASSWORD, BOOKLEDGER_ADMIN_USER e BOOKLEDGER_ADMIN_PASSWORD.
"""

from __future__ import annotations

import getpass
import os
from contextlib import contextmanager
from typing import Iterator

from _comum import imprimir_aviso, imprimir_cabecalho, imprimir_ok  # noqa: F401 (reexportados)
from app_c_consumidor_auditoria.dados import DadosAdmin, DadosConsumidor
from app_c_consumidor_auditoria.logica import (
    PERFIL_ADMIN,
    PERFIL_CONSUMIDOR,
    LogicaAdmin,
    LogicaConsumidor,
    iniciar_sessao,
)
from common.auth import terminar_sessao
from common.db import LigacaoBD, carregar_config


def _credenciais(secao: str, prefixo_env: str, utilizador_padrao: str, perfil: str) -> tuple[str, str]:
    cfg = carregar_config()
    sec = cfg[secao] if cfg.has_section(secao) else {}
    username = (
        os.environ.get(f"{prefixo_env}_USER", "").strip()
        or str(sec.get("username", "")).strip()
        or utilizador_padrao
    )
    password = os.environ.get(f"{prefixo_env}_PASSWORD", "") or str(sec.get("password", ""))
    if not password:
        password = getpass.getpass(f"Palavra-passe da conta '{username}' ({perfil}): ")
        # Só no ambiente deste processo: os processos filhos do Teste 4 não voltam a perguntar
        os.environ[f"{prefixo_env}_USER"] = username
        os.environ[f"{prefixo_env}_PASSWORD"] = password
    return username, password


@contextmanager
def sessao_consumidor() -> Iterator[tuple[LigacaoBD, LogicaConsumidor]]:
    """Entra pela App C com uma conta Consumidor e encerra sempre a sessão no fim."""
    username, password = _credenciais(
        "testes_consumidor", "BOOKLEDGER_CONSUMIDOR", "consumidor.ana", PERFIL_CONSUMIDOR
    )
    bd, sessao = iniciar_sessao(username, password)
    try:
        assert sessao.perfil == PERFIL_CONSUMIDOR, f"Perfil inesperado: {sessao.perfil}"
        imprimir_ok(f"Autenticado como '{username}' (perfil {sessao.perfil}).")
        yield bd, LogicaConsumidor(DadosConsumidor(bd), sessao)
    finally:
        terminar_sessao(bd)
        bd.fechar()


@contextmanager
def sessao_admin() -> Iterator[tuple[LigacaoBD, LogicaAdmin]]:
    """Entra pela App C com uma conta Administrador e encerra sempre a sessão no fim."""
    username, password = _credenciais("testes_admin", "BOOKLEDGER_ADMIN", "admin", PERFIL_ADMIN)
    bd, sessao = iniciar_sessao(username, password)
    logica = None
    try:
        assert sessao.perfil == PERFIL_ADMIN, f"Perfil inesperado: {sessao.perfil}"
        imprimir_ok(f"Autenticado como '{username}' (perfil {sessao.perfil}).")
        logica = LogicaAdmin(DadosAdmin(bd), sessao)
        yield bd, logica
    finally:
        if logica is not None:
            logica.fraude.fechar()
        terminar_sessao(bd)
        bd.fechar()


def procurar_lote(logica: LogicaConsumidor, codigo_lote: str) -> dict:
    """Pesquisa um lote pelo código exato, como o consumidor faria na aplicação."""
    lotes = [l for l in logica.pesquisar_lotes(codigo_lote) if l["codigo_lote"] == codigo_lote]
    assert len(lotes) == 1, f"O lote {codigo_lote} não foi encontrado."
    return lotes[0]
