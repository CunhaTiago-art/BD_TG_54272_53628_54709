"""Ponto de entrada da Aplicação C — Consumidor e Auditoria.

Executar a partir da raiz do repositório:
    python -m app_c_consumidor_auditoria

A mesma janela de login serve os dois perfis: a conta entra com a ligação da sua role
(rl_consumidor ou rl_admin, secções [consumidor] e [admin] do config.ini).
"""

from __future__ import annotations

import sys
import tkinter as tk

from app_c_consumidor_auditoria.dados import DadosAdmin, DadosConsumidor
from app_c_consumidor_auditoria.logica import (
    PERFIL_ADMIN,
    LogicaAdmin,
    LogicaConsumidor,
    iniciar_sessao,
)
from app_c_consumidor_auditoria.ui import AplicacaoC
from common.auth import terminar_sessao
from common.ui import DialogoLogin, aplicar_estilo_ttk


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

    # 1) Login: escolhe a ligação (e os privilégios mínimos) de acordo com o perfil da conta
    dialogo = DialogoLogin(
        pai=raiz,
        titulo="BookLedger — Login (Aplicação C)",
        func_autenticar=iniciar_sessao,
        cabecalho="BookLedger — Aplicação C",
        subtitulo="Autenticação de Consumidor ou Administrador",
    )
    raiz.wait_window(dialogo)
    if dialogo.resultado is None:
        raiz.destroy()
        return 0, False

    bd, sessao = dialogo.resultado
    logica: LogicaConsumidor | None = None
    try:
        # 2) Interface -> lógica -> dados
        if sessao.perfil == PERFIL_ADMIN:
            logica = LogicaAdmin(DadosAdmin(bd), sessao)
        else:
            logica = LogicaConsumidor(DadosConsumidor(bd), sessao)
        app = AplicacaoC(raiz, logica)
        raiz.deiconify()
        raiz.mainloop()
        return 0, app.terminou_sessao
    finally:
        if isinstance(logica, LogicaAdmin):
            logica.fraude.fechar()
        terminar_sessao(bd)
        bd.fechar()


if __name__ == "__main__":
    sys.exit(main())
