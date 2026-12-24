"""Ponto de entrada da Aplicação B — Lojas.

Executar a partir da raiz do repositório:
    python -m app_b_lojas
"""

from __future__ import annotations

import sys
import tkinter as tk
from tkinter import messagebox

from app_b_lojas.dados import DadosAppB
from app_b_lojas.logica import LogicaAppB
from app_b_lojas.ui import AplicacaoB
from common.auth import autenticar, terminar_sessao
from common.db import ErroBaseDados, abrir_ligacao
from common.ui import DialogoLogin, aplicar_estilo_ttk


def main() -> int:
    raiz = tk.Tk()
    raiz.withdraw()
    aplicar_estilo_ttk(raiz)

    # 1) Ligação com os privilégios mínimos da role rl_gestor_loja
    try:
        bd = abrir_ligacao(secao_credenciais="gestor_loja")
    except ErroBaseDados as exc:
        messagebox.showerror("Erro de Ligação — Aplicação B", str(exc), parent=raiz)
        raiz.destroy()
        return 1

    try:
        # 2) Autenticação do gestor: só o perfil GestorLoja pode entrar
        dialogo = DialogoLogin(
            pai=raiz,
            titulo="BookLedger — Login (Aplicação B)",
            func_autenticar=lambda u, p: autenticar(bd, u, p, perfil_esperado="GestorLoja"),
            cabecalho="BookLedger — Aplicação B",
            subtitulo="Autenticação de Gestor de Loja",
        )
        raiz.wait_window(dialogo)
        if dialogo.resultado is None:
            raiz.destroy()
            return 0

        # 3) Interface -> lógica -> dados
        logica = LogicaAppB(DadosAppB(bd), dialogo.resultado)
        AplicacaoB(raiz, logica)
        raiz.deiconify()
        raiz.mainloop()
        return 0
    finally:
        terminar_sessao(bd)
        bd.fechar()


if __name__ == "__main__":
    sys.exit(main())
