"""Utilitários de interface Tkinter/ttk partilhados para a Aplicação A (RNF07).

Não importa módulos de base de dados nem executa SQL: toda a interação com dados
é delegada através de callbacks fornecidos pela camada de lógica/arranque.
"""

from __future__ import annotations

import functools
import tkinter as tk
from datetime import date, datetime
from decimal import Decimal
from tkinter import messagebox, ttk
from typing import Any, Callable, Sequence

from common.validacao import ErroValidacao

COR_FUNDO = "#F4F6F9"
COR_PRIMARIA = "#1B4F72"
COR_TEXTO_SUAVE = "#4A5568"


def aplicar_estilo_ttk(raiz: tk.Misc) -> ttk.Style:
    """Configura um estilo ttk limpo e legível em PT-PT."""
    estilo = ttk.Style(raiz)
    temas = estilo.theme_names()
    if "clam" in temas:
        estilo.theme_use("clam")
    elif "vista" in temas:
        estilo.theme_use("vista")

    estilo.configure("TFrame", background=COR_FUNDO)
    estilo.configure("TLabelframe", background=COR_FUNDO)
    estilo.configure("TLabelframe.Label", background=COR_FUNDO, font=("Segoe UI", 9, "bold"), foreground=COR_PRIMARIA)
    estilo.configure("TLabel", background=COR_FUNDO, font=("Segoe UI", 9))
    estilo.configure("Titulo.TLabel", background=COR_PRIMARIA, foreground="white", font=("Segoe UI", 12, "bold"))
    estilo.configure("Subtitulo.TLabel", background=COR_PRIMARIA, foreground="#D6EAF8", font=("Segoe UI", 9))
    estilo.configure("Status.TLabel", background="#E2E8F0", foreground="#1A202C", font=("Segoe UI", 9))
    estilo.configure("TButton", font=("Segoe UI", 9), padding=(10, 4))
    estilo.configure("Acao.TButton", font=("Segoe UI", 9, "bold"), padding=(12, 5))
    estilo.configure("TNotebook.Tab", font=("Segoe UI", 9, "bold"), padding=(12, 6))
    estilo.configure("Treeview", font=("Segoe UI", 9), rowheight=24)
    estilo.configure("Treeview.Heading", font=("Segoe UI", 9, "bold"))
    return estilo


def centrar_janela(janela: tk.Tk | tk.Toplevel, largura: int, altura: int) -> None:
    """Centra uma janela no ecrã principal."""
    janela.update_idletasks()
    ecra_w = janela.winfo_screenwidth()
    ecra_h = janela.winfo_screenheight()
    pos_x = max(0, (ecra_w - largura) // 2)
    pos_y = max(0, (ecra_h - altura) // 2)
    janela.geometry(f"{largura}x{altura}+{pos_x}+{pos_y}")


def protegido(titulo: str = "Erro na Operação") -> Callable[[Callable[..., Any]], Callable[..., Any]]:
    """Decorador para callbacks Tkinter: apresenta mensagens claras ao utilizador (RNF07)."""

    def decorador(func: Callable[..., Any]) -> Callable[..., Any]:
        @functools.wraps(func)
        def wrapper(*args: Any, **kwargs: Any) -> Any:
            try:
                return func(*args, **kwargs)
            except ErroValidacao as exc:
                messagebox.showwarning("Validação", str(exc))
            except Exception as exc:
                nome_cls = exc.__class__.__name__
                if nome_cls in ("ErroAutenticacao", "ErroConfiguracao"):
                    messagebox.showwarning(titulo, str(exc))
                elif nome_cls == "ErroBaseDados":
                    messagebox.showerror(titulo, str(exc))
                else:
                    messagebox.showerror(
                        titulo,
                        f"Ocorreu um erro inesperado:\n{exc}",
                    )
            return None

        return wrapper

    return decorador


def formatar_valor(valor: Any, vazio: str = "—", casas_decimais: int | None = None) -> str:
    """Formata valores Python/SQL para apresentação limpa nas tabelas Tkinter."""
    if valor is None:
        return vazio
    if isinstance(valor, bool):
        return "Sim" if valor else "Não"
    if isinstance(valor, datetime):
        return valor.strftime("%Y-%m-%d %H:%M:%S")
    if isinstance(valor, date):
        return valor.strftime("%Y-%m-%d")
    if isinstance(valor, Decimal):
        if casas_decimais is not None:
            return f"{valor:.{casas_decimais}f}"
        normalizado = valor.normalize()
        texto = format(normalizado, "f")
        return "0" if texto in ("-0", "-0.0") else texto
    if isinstance(valor, float):
        if casas_decimais is not None:
            return f"{valor:.{casas_decimais}f}"
        return f"{valor:g}"
    texto = str(valor).strip()
    return texto if texto else vazio


def _ordenar_treeview(tree: ttk.Treeview, col: str, decrescente: bool) -> None:
    itens = [(tree.set(item_id, col), item_id) for item_id in tree.get_children("")]

    def chave(par: tuple[str, str]) -> tuple[int, Any]:
        val = par[0].strip()
        if not val or val == "—":
            return (2, "")
        try:
            return (0, float(val.replace(",", ".")))
        except ValueError:
            return (1, val.lower())

    itens.sort(key=chave, reverse=decrescente)
    for idx, (_, item_id) in enumerate(itens):
        tree.move(item_id, "", idx)

    tree.heading(col, command=lambda: _ordenar_treeview(tree, col, not decrescente))


def criar_treeview_com_scroll(
    pai: tk.Widget,
    colunas: Sequence[tuple[str, str, int, str]],
    *,
    altura: int = 11,
    selectmode: str = "browse",
) -> tuple[ttk.Frame, ttk.Treeview]:
    """Cria uma Treeview com barras de deslocação vertical/horizontal e ordenação por coluna."""
    frame = ttk.Frame(pai)
    ids = [c[0] for c in colunas]
    tree = ttk.Treeview(
        frame,
        columns=ids,
        show="headings",
        height=altura,
        selectmode=selectmode,
    )

    for idx, (col_id, titulo, largura, ancora) in enumerate(colunas):
        tree.heading(
            col_id,
            text=titulo,
            anchor=ancora,  # type: ignore[arg-type]
            command=lambda c=col_id: _ordenar_treeview(tree, c, False),
        )
        # stretch=False nas colunas fixas evita esmagamento e ativa corretamente o scroll horizontal
        esticar = idx == len(colunas) - 1
        tree.column(
            col_id,
            width=largura,
            minwidth=largura,
            stretch=esticar,
            anchor=ancora,  # type: ignore[arg-type]
        )

    # Tags visuais partilhadas (alertas, estados e pré-visualização CSV)
    tree.tag_configure("alta", background="#FADBD8", foreground="#78281F")
    tree.tag_configure("media", background="#FCF3CF", foreground="#7D6608")
    tree.tag_configure("baixa", background="#EBF5FB", foreground="#1B4F72")
    tree.tag_configure("resolvido", background="#EAECEE", foreground="#566573")
    tree.tag_configure("ok", background="#D5F5E3", foreground="#145A32")
    tree.tag_configure("aviso", background="#FEF9E7", foreground="#7D6608")
    tree.tag_configure("erro", background="#FADBD8", foreground="#78281F")
    tree.tag_configure("nao_lida", background="#FDEDEC", foreground="#78281F")
    tree.tag_configure("lida", background="#F8F9F9", foreground="#566573")

    scroll_y = ttk.Scrollbar(frame, orient="vertical", command=tree.yview)
    scroll_x = ttk.Scrollbar(frame, orient="horizontal", command=tree.xview)
    tree.configure(yscrollcommand=scroll_y.set, xscrollcommand=scroll_x.set)

    frame.columnconfigure(0, weight=1)
    frame.rowconfigure(0, weight=1)
    tree.grid(row=0, column=0, sticky="nsew")
    scroll_y.grid(row=0, column=1, sticky="ns")
    scroll_x.grid(row=1, column=0, sticky="ew")

    return frame, tree


def preencher_treeview(
    tree: ttk.Treeview,
    linhas: Sequence[tuple[Sequence[Any], str | tuple[str, ...]]],
) -> None:
    """Limpa e repovoa uma Treeview preservando a estrutura de colunas."""
    tree.delete(*tree.get_children())
    for valores, tags in linhas:
        tag_tuple = (tags,) if isinstance(tags, str) and tags else (tags if isinstance(tags, tuple) else ())
        tree.insert("", "end", values=valores, tags=tag_tuple)


def confirmar_terminar_sessao(janela: tk.Misc) -> bool:
    """Pergunta se o utilizador quer terminar a sessão e voltar ao ecrã de login."""
    return messagebox.askyesno(
        "Terminar Sessão",
        "Terminar a sessão e voltar ao ecrã de login?",
        parent=janela,
    )


class DialogoLogin(tk.Toplevel):
    """Janela modal de autenticação (textos por omissão: Aplicação A)."""

    def __init__(
        self,
        pai: tk.Tk,
        titulo: str,
        func_autenticar: Callable[[str, str], Any],
        username_inicial: str = "",
        cabecalho: str = "BookLedger — Aplicação A",
        subtitulo: str = "Autenticação de Operador / Fornecedor",
    ) -> None:
        super().__init__(pai)
        self.title(titulo)
        self.resizable(False, False)
        self.configure(background=COR_FUNDO)
        self._func_autenticar = func_autenticar
        self._cabecalho = cabecalho
        self._subtitulo = subtitulo
        self.resultado: Any = None

        self._var_user = tk.StringVar(value=username_inicial)
        self._var_pwd = tk.StringVar()
        self._var_erro = tk.StringVar()

        self._construir()
        centrar_janela(self, 410, 260)
        self.protocol("WM_DELETE_WINDOW", self._cancelar)
        # Em Windows, transient() sobre uma janela pai oculta (withdrawn) esconde o diálogo
        if pai.winfo_viewable():
            self.transient(pai)
        self.deiconify()
        self.lift()
        self.attributes("-topmost", True)
        self.after(250, lambda: self.winfo_exists() and self.attributes("-topmost", False))
        self.focus_force()
        self.grab_set()
        self.bind("<Return>", lambda _e: self._submeter())
        self.bind("<Escape>", lambda _e: self._cancelar())

    def _construir(self) -> None:
        cab = tk.Frame(self, bg=COR_PRIMARIA, padx=16, pady=12)
        cab.pack(fill="x")
        tk.Label(
            cab,
            text=self._cabecalho,
            bg=COR_PRIMARIA,
            fg="white",
            font=("Segoe UI", 12, "bold"),
        ).pack(anchor="w")
        tk.Label(
            cab,
            text=self._subtitulo,
            bg=COR_PRIMARIA,
            fg="#D6EAF8",
            font=("Segoe UI", 9),
        ).pack(anchor="w")

        corpo = ttk.Frame(self, padding=16)
        corpo.pack(fill="both", expand=True)
        corpo.columnconfigure(1, weight=1)

        ttk.Label(corpo, text="Utilizador:").grid(row=0, column=0, sticky="w", pady=(2, 6))
        ent_user = ttk.Entry(corpo, textvariable=self._var_user, width=30)
        ent_user.grid(row=0, column=1, sticky="ew", padx=(10, 0), pady=(2, 6))

        ttk.Label(corpo, text="Palavra-passe:").grid(row=1, column=0, sticky="w", pady=6)
        ent_pwd = ttk.Entry(corpo, textvariable=self._var_pwd, show="•", width=30)
        ent_pwd.grid(row=1, column=1, sticky="ew", padx=(10, 0), pady=6)

        lbl_erro = tk.Label(
            corpo,
            textvariable=self._var_erro,
            bg=COR_FUNDO,
            fg="#922B21",
            wraplength=360,
            justify="left",
            font=("Segoe UI", 8),
        )
        lbl_erro.grid(row=2, column=0, columnspan=2, sticky="w", pady=(4, 8))

        botoes = ttk.Frame(corpo)
        botoes.grid(row=3, column=0, columnspan=2, sticky="e")
        ttk.Button(botoes, text="Cancelar", command=self._cancelar).pack(side="right", padx=(8, 0))
        ttk.Button(botoes, text="Entrar", style="Acao.TButton", command=self._submeter).pack(side="right")

        if self._var_user.get().strip():
            ent_pwd.focus_set()
        else:
            ent_user.focus_set()

    def _submeter(self) -> None:
        self._var_erro.set("")
        try:
            self.resultado = self._func_autenticar(
                self._var_user.get().strip(),
                self._var_pwd.get(),
            )
        except Exception as exc:
            self._var_erro.set(str(exc))
            self._var_pwd.set("")
            return
        self.destroy()

    def _cancelar(self) -> None:
        self.resultado = None
        self.destroy()
