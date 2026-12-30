"""Ponto de entrada da Aplicação A — Produtores e Intermediários.

Executar a partir da pasta TG/:
    python -m app_a_produtores
"""

from __future__ import annotations

import os
import sys
import tkinter as tk
from tkinter import messagebox

from app_a_produtores.dados import DadosAppA
from app_a_produtores.logica import LogicaAppA
from app_a_produtores.ui import AplicacaoA
from common.auth import autenticar, terminar_sessao
from common.db import ErroBaseDados, LigacaoBD, abrir_ligacao, carregar_config
from common.ui import DialogoLogin, aplicar_estilo_ttk


def _obter_username_inicial() -> str:
    env_user = os.environ.get("BOOKLEDGER_APP_USER", "").strip()
    if env_user:
        return env_user
    try:
        cfg = carregar_config()
        if cfg.has_section("testes_operador"):
            return cfg["testes_operador"].get("username", "").strip()
    except Exception:
        pass
    return ""


def main() -> int:
    # "Terminar Sessão" fecha a janela principal e volta a pedir o login
    while True:
        codigo, terminou_sessao = _executar_sessao()
        if not terminou_sessao:
            return codigo


def _executar_sessao() -> tuple[int, bool]:
    """Corre um login e a janela principal; devolve (código de saída, terminou a sessão)."""
    raiz = tk.Tk()
    raiz.withdraw()
    aplicar_estilo_ttk(raiz)

    bd: LigacaoBD | None = None
    try:
        try:
            bd = abrir_ligacao(secao_credenciais="operador")
        except ErroBaseDados as exc:
            messagebox.showerror("Erro de Ligação — Aplicação A", str(exc), parent=raiz)
            return 1, False

        dialogo = DialogoLogin(
            pai=raiz,
            titulo="BookLedger — Login (Aplicação A)",
            func_autenticar=lambda u, p: autenticar(bd, u, p, perfil_esperado="Operador"),
            username_inicial=_obter_username_inicial(),
        )
        raiz.wait_window(dialogo)
        sessao = dialogo.resultado
        if sessao is None:
            return 0, False

        dados = DadosAppA(bd)
        logica = LogicaAppA(dados=dados, sessao=sessao)

        def _limpar_ao_fechar() -> None:
            if bd is not None:
                terminar_sessao(bd)
                bd.fechar()

        raiz.deiconify()
        app = AplicacaoA(raiz=raiz, logica=logica, ao_fechar=_limpar_ao_fechar)
        raiz.lift()
        raiz.focus_force()
        raiz.mainloop()
        return 0, app.terminou_sessao
    finally:
        if bd is not None:
            terminar_sessao(bd)
            bd.fechar()
        try:
            if raiz.winfo_exists():
                raiz.destroy()
        except Exception:
            pass


if __name__ == "__main__":
    sys.exit(main())
