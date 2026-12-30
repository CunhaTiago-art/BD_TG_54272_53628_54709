"""Utilitários comuns exclusivos dos Testes do Elemento 1 (Testes 1 e 5 — perfil Operador).

Sem palavras-passe em claro no código: lê credenciais do perfil Operador a partir
de config.ini ([operador] e [testes_operador]) ou variáveis de ambiente
BOOKLEDGER_DB_PWD_OPERADOR, BOOKLEDGER_APP_USER e BOOKLEDGER_APP_PASSWORD.
"""

from __future__ import annotations

import getpass
import os
import sys
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator

RAIZ_TG = Path(__file__).resolve().parent.parent
if str(RAIZ_TG) not in sys.path:
    sys.path.insert(0, str(RAIZ_TG))

from app_a_produtores.dados import DadosAppA
from app_a_produtores.logica import LogicaAppA
from common.auth import SessaoUtilizador, autenticar, terminar_sessao
from common.db import ErroConfiguracao, LigacaoBD, abrir_ligacao, carregar_config


def obter_credenciais_operador_teste() -> tuple[str, str]:
    """Obtém (username, password) do utilizador Operador para os Testes 1 e 5."""
    cfg = carregar_config()
    sec = cfg["testes_operador"] if cfg.has_section("testes_operador") else {}

    username = (
        os.environ.get("BOOKLEDGER_APP_USER", "").strip()
        or str(sec.get("username", "")).strip()
        or "op.gardunha"
    )
    password = (
        os.environ.get("BOOKLEDGER_APP_PASSWORD", "")
        or str(sec.get("password", ""))
    )

    if not password:
        if sys.stdin.isatty():
            password = getpass.getpass(
                f"Palavra-passe da conta de aplicação '{username}' (Operador): "
            )
        if not password:
            raise ErroConfiguracao(
                f"Palavra-passe da conta de aplicação '{username}' em falta.\n"
                "Preencha 'password' em [testes_operador] no config.ini local ou defina "
                "a variável de ambiente BOOKLEDGER_APP_PASSWORD."
            )

    return username, password


@contextmanager
def sessao_operador() -> Iterator[tuple[LigacaoBD, DadosAppA, LogicaAppA, SessaoUtilizador]]:
    """Abre ligação SQL com app_operador, autentica Operador e encerra sempre em finally."""
    username, password = obter_credenciais_operador_teste()
    bd = abrir_ligacao(secao_credenciais="operador")
    try:
        sessao = autenticar(bd, username=username, password=password, perfil_esperado="Operador")
        dados = DadosAppA(bd)
        logica = LogicaAppA(dados=dados, sessao=sessao)
        yield bd, dados, logica, sessao
    finally:
        terminar_sessao(bd)
        bd.fechar()


def imprimir_cabecalho(titulo: str) -> None:
    barra = "=" * 76
    print(barra)
    print(titulo)
    print(barra)


def imprimir_ok(mensagem: str) -> None:
    print(f"  [OK] {mensagem}")


def imprimir_aviso(mensagem: str) -> None:
    print(f"  [AVISO] {mensagem}")
