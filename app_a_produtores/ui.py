"""Interface gráfica Tkinter da Aplicação A — Produtores e Intermediários (RNF07).

Separação rigorosa de camadas (RNF07): este módulo NUNCA importa nem acede à camada
de acesso a dados (dados.py / common.db / pyodbc). Todas as leituras e escritas
passam exclusivamente pela instância de LogicaAppA.
"""

from __future__ import annotations

import tkinter as tk
from datetime import date, datetime
from pathlib import Path
from tkinter import filedialog, messagebox, ttk
from typing import Any, Callable

from app_a_produtores.logica import LogicaAppA
from common.ui import (
    COR_FUNDO,
    COR_PRIMARIA,
    aplicar_estilo_ttk,
    centrar_janela,
    confirmar_terminar_sessao,
    criar_treeview_com_scroll,
    formatar_valor,
    preencher_treeview,
    protegido,
)
from common.validacao import (
    DESCRICOES_DOCUMENTO,
    ESTADOS_ALERTA,
    ESTADOS_LOTE,
    NIVEIS_ALERTA,
    PRIORIDADES_ALERTA,
    TIPOS_ALERTA,
    TIPOS_DOCUMENTO,
    TIPOS_EVENTO_REGISTO_OPERADOR,
    formatar_data_hora_iso,
)

PASTA_CSV_PADRAO = Path(__file__).resolve().parent.parent / "csv"


class AplicacaoA:
    """Janela principal da Aplicação A (RF02, RF03, RF04, RF05 e RF08)."""

    def __init__(
        self,
        raiz: tk.Tk,
        logica: LogicaAppA,
        ao_fechar: Callable[[], None] | None = None,
    ) -> None:
        self.raiz = raiz
        self.logica = logica
        self._ao_fechar = ao_fechar
        # Fica True quando o utilizador termina a sessão (o arranque volta ao login)
        self.terminou_sessao = False

        self._produtos_mapa: dict[str, dict[str, Any]] = {}
        self._lotes_mapa: dict[str, dict[str, Any]] = {}
        self._eventos_corr_mapa: dict[int, dict[str, Any]] = {}
        self._ultimo_relatorio_csv: dict[str, Any] | None = None

        self.raiz.title("BookLedger — Aplicação A (Produtores e Intermediários)")
        self.raiz.configure(background=COR_FUNDO)
        self.raiz.minsize(1060, 700)
        aplicar_estilo_ttk(self.raiz)
        centrar_janela(self.raiz, 1220, 780)
        self.raiz.protocol("WM_DELETE_WINDOW", self._encerrar)

        self._var_status = tk.StringVar(value="Pronto.")
        self._var_badge_notif = tk.StringVar(value="Notificações não lidas: 0")

        self._construir_cabecalho()
        self._construir_abas()
        self._construir_rodape()

        self._carregar_dados_iniciais()

    # ------------------------------------------------------------------
    # Estrutura principal da janela
    # ------------------------------------------------------------------
    def _construir_cabecalho(self) -> None:
        sessao = self.logica.sessao
        cab = tk.Frame(self.raiz, bg=COR_PRIMARIA, padx=16, pady=10)
        cab.pack(fill="x")

        # Os botões à direita são empacotados primeiro para nunca ficarem cortados
        dir_box = tk.Frame(cab, bg=COR_PRIMARIA)
        dir_box.pack(side="right")
        esq = tk.Frame(cab, bg=COR_PRIMARIA)
        esq.pack(side="left", fill="x", expand=True)

        tk.Label(
            esq,
            text="BookLedger — Aplicação A · Produtores e Intermediários",
            bg=COR_PRIMARIA,
            fg="white",
            font=("Segoe UI", 13, "bold"),
        ).pack(anchor="w")

        info_emp = (
            f"Operador: {sessao.nome} ({sessao.username})\n"
            f"Empresa: {sessao.nome_empresa or '—'} "
            f"[{sessao.tipo_empresa or '—'} · GLN {sessao.gln_empresa or '—'}]"
        )
        tk.Label(
            esq,
            text=info_emp,
            justify="left",
            bg=COR_PRIMARIA,
            fg="#D6EAF8",
            font=("Segoe UI", 9),
        ).pack(anchor="w", pady=(2, 0))

        tk.Label(
            dir_box,
            textvariable=self._var_badge_notif,
            bg="#154360",
            fg="#FDEBD0",
            font=("Segoe UI", 9, "bold"),
            padx=10,
            pady=4,
        ).pack(side="left", padx=(0, 10))

        ttk.Button(dir_box, text="Atualizar Tudo", command=self._atualizar_tudo).pack(side="left")
        ttk.Button(dir_box, text="Terminar Sessão", command=self._terminar_sessao).pack(
            side="left", padx=(8, 0)
        )

    def _construir_abas(self) -> None:
        self.notebook = ttk.Notebook(self.raiz)
        self.notebook.pack(fill="both", expand=True, padx=10, pady=(8, 6))

        self._tab_lotes = ttk.Frame(self.notebook, padding=10)
        self._tab_eventos = ttk.Frame(self.notebook, padding=10)
        self._tab_corr_docs = ttk.Frame(self.notebook, padding=10)
        self._tab_csv = ttk.Frame(self.notebook, padding=10)
        self._tab_alertas = ttk.Frame(self.notebook, padding=10)

        self.notebook.add(self._tab_lotes, text="1. Lotes (RF02)")
        self.notebook.add(self._tab_eventos, text="2. Registar Evento (RF03)")
        self.notebook.add(self._tab_corr_docs, text="3. Correções e Documentos (RF04)")
        self.notebook.add(self._tab_csv, text="4. Importar CSV (RF05)")
        self.notebook.add(self._tab_alertas, text="5. Alertas e Notificações (RF08)")

        self._construir_aba_lotes()
        self._construir_aba_eventos()
        self._construir_aba_corr_docs()
        self._construir_aba_csv()
        self._construir_aba_alertas()

    def _construir_rodape(self) -> None:
        rodape = ttk.Frame(self.raiz, padding=(12, 4))
        rodape.pack(fill="x", side="bottom")
        ttk.Label(rodape, textvariable=self._var_status, style="Status.TLabel", anchor="w").pack(
            fill="x"
        )

    def _definir_status(self, texto: str) -> None:
        self._var_status.set(f"{datetime.now().strftime('%H:%M:%S')} — {texto}")

    @protegido("Arranque da Aplicação A")
    def _carregar_dados_iniciais(self) -> None:
        self._carregar_catalogo_produtos()
        # Atualiza alertas periódicos da sessão antes de listar alertas/notificações
        self.logica.atualizar_alertas_periodicos()
        self._atualizar_tudo()

    @protegido("Atualização de Dados")
    def _atualizar_tudo(self) -> None:
        self._recarregar_lotes()
        self._sincronizar_comboboxes_lotes()
        self._recarregar_eventos_aba_registo()
        self._recarregar_eventos_aba_corr()
        self._recarregar_documentos_aba_corr()
        self._recarregar_alertas_e_notificacoes()
        self._definir_status("Dados sincronizados com a base de dados.")

    def _carregar_catalogo_produtos(self) -> None:
        produtos = self.logica.listar_produtos(recarregar=True)
        self._produtos_mapa.clear()
        rotulos: list[str] = []
        for p in produtos:
            rotulo = (
                f"{p['nome']} ({p['codigo_ean']} · {p['unidade']} · "
                f"{formatar_valor(p['temp_min'])}..{formatar_valor(p['temp_max'])} °C)"
            )
            self._produtos_mapa[rotulo] = p
            rotulos.append(rotulo)
        self._cb_lote_produto["values"] = rotulos
        if rotulos and not self._var_lote_produto.get():
            self._var_lote_produto.set(rotulos[0])
            self._ao_alterar_produto_lote()

    def _sincronizar_comboboxes_lotes(self) -> None:
        lotes = self.logica.listar_lotes(filtro_texto="", filtro_estado="Todos")
        self._lotes_mapa.clear()
        rotulos: list[str] = []
        for l in lotes:
            rotulo = f"{l['codigo_lote']} — {l['nome_produto']} [{l['estado']}]"
            self._lotes_mapa[rotulo] = l
            rotulos.append(rotulo)

        for cb, var in (
            (self._cb_ev_lote, self._var_ev_lote),
            (self._cb_corr_lote, self._var_corr_lote),
        ):
            anterior = var.get()
            cb["values"] = rotulos
            if anterior in self._lotes_mapa:
                var.set(anterior)
            elif rotulos:
                var.set(rotulos[0])
            else:
                var.set("")

        self._atualizar_dica_temperatura_evento()

    def _obter_lote_selecionado(self, var: tk.StringVar) -> dict[str, Any] | None:
        return self._lotes_mapa.get(var.get())

    # ==================================================================
    # ABA 1 — LOTES (RF02)
    # ==================================================================
    def _construir_aba_lotes(self) -> None:
        self._tab_lotes.columnconfigure(0, weight=1)
        self._tab_lotes.rowconfigure(1, weight=1)

        # Barra de filtros
        filtros = ttk.Frame(self._tab_lotes)
        filtros.grid(row=0, column=0, sticky="ew", pady=(0, 8))

        self._var_lote_pesq = tk.StringVar()
        self._var_lote_estado = tk.StringVar(value="Todos")

        ttk.Label(filtros, text="Pesquisar (código / produto / EAN):").pack(side="left")
        ent_pesq = ttk.Entry(filtros, textvariable=self._var_lote_pesq, width=28)
        ent_pesq.pack(side="left", padx=(6, 12))
        ent_pesq.bind("<Return>", lambda _e: self._recarregar_lotes())

        ttk.Label(filtros, text="Estado:").pack(side="left")
        cb_est = ttk.Combobox(
            filtros,
            textvariable=self._var_lote_estado,
            values=("Todos",) + ESTADOS_LOTE,
            state="readonly",
            width=13,
        )
        cb_est.pack(side="left", padx=(6, 12))
        cb_est.bind("<<ComboboxSelected>>", lambda _e: self._recarregar_lotes())

        ttk.Button(filtros, text="Filtrar", command=self._recarregar_lotes).pack(side="left")
        ttk.Button(filtros, text="Limpar", command=self._limpar_filtros_lotes).pack(
            side="left", padx=(6, 0)
        )

        # Tabela de lotes da empresa
        colunas = (
            ("codigo_lote", "Código Lote", 155, "w"),
            ("nome_produto", "Produto", 220, "w"),
            ("codigo_ean", "EAN-13", 120, "center"),
            ("categoria", "Categoria", 105, "w"),
            ("data_producao", "Produção", 100, "center"),
            ("data_validade", "Validade", 100, "center"),
            ("quantidade_inicial", "Qtd. Inicial", 95, "e"),
            ("unidade", "Un.", 55, "center"),
            ("pais_origem", "País", 55, "center"),
            ("estado", "Estado", 95, "center"),
            ("total_eventos", "Eventos", 75, "center"),
            ("total_blocos", "Blocos", 75, "center"),
        )
        frame_tbl, self._tree_lotes = criar_treeview_com_scroll(
            self._tab_lotes, colunas, altura=12
        )
        frame_tbl.grid(row=1, column=0, sticky="nsew")

        # Formulário de criação de lote (RF02)
        frm = ttk.LabelFrame(self._tab_lotes, text="Criar Novo Lote da Empresa (RF02)", padding=10)
        frm.grid(row=2, column=0, sticky="ew", pady=(10, 0))
        for col_i in (1, 3, 5):
            frm.columnconfigure(col_i, weight=1)

        hoje_str = date.today().isoformat()
        self._var_novo_codigo = tk.StringVar()
        self._var_lote_produto = tk.StringVar()
        self._var_novo_dprod = tk.StringVar(value=hoje_str)
        self._var_novo_dval = tk.StringVar(value=hoje_str)
        self._var_novo_qtd = tk.StringVar()
        self._var_novo_pais = tk.StringVar(value="PT")

        ttk.Label(frm, text="Código do Lote*:").grid(row=0, column=0, sticky="w", padx=(0, 6), pady=4)
        ttk.Entry(frm, textvariable=self._var_novo_codigo, width=22).grid(
            row=0, column=1, sticky="ew", padx=(0, 14), pady=4
        )

        ttk.Label(frm, text="Produto*:").grid(row=0, column=2, sticky="w", padx=(0, 6), pady=4)
        self._cb_lote_produto = ttk.Combobox(
            frm, textvariable=self._var_lote_produto, state="readonly", width=44
        )
        self._cb_lote_produto.grid(row=0, column=3, columnspan=3, sticky="ew", pady=4)
        self._cb_lote_produto.bind("<<ComboboxSelected>>", lambda _e: self._ao_alterar_produto_lote())

        ttk.Label(frm, text="Data Produção (YYYY-MM-DD)*:").grid(
            row=1, column=0, sticky="w", padx=(0, 6), pady=4
        )
        ent_dp = ttk.Entry(frm, textvariable=self._var_novo_dprod, width=16)
        ent_dp.grid(row=1, column=1, sticky="ew", padx=(0, 14), pady=4)
        ent_dp.bind("<FocusOut>", lambda _e: self._ao_alterar_produto_lote())

        ttk.Label(frm, text="Data Validade (YYYY-MM-DD)*:").grid(
            row=1, column=2, sticky="w", padx=(0, 6), pady=4
        )
        ttk.Entry(frm, textvariable=self._var_novo_dval, width=16).grid(
            row=1, column=3, sticky="ew", padx=(0, 14), pady=4
        )

        ttk.Label(frm, text="Quantidade Inicial*:").grid(
            row=1, column=4, sticky="w", padx=(0, 6), pady=4
        )
        ttk.Entry(frm, textvariable=self._var_novo_qtd, width=14).grid(
            row=1, column=5, sticky="ew", pady=4
        )

        ttk.Label(frm, text="País Origem (ISO 2, ex.: PT)*:").grid(
            row=2, column=0, sticky="w", padx=(0, 6), pady=4
        )
        ttk.Entry(frm, textvariable=self._var_novo_pais, width=10).grid(
            row=2, column=1, sticky="w", padx=(0, 14), pady=4
        )

        ttk.Button(
            frm,
            text="Sugerir Validade",
            command=self._clicar_sugerir_validade,
        ).grid(row=2, column=3, sticky="w", pady=4)

        ttk.Button(
            frm,
            text="Criar Lote",
            style="Acao.TButton",
            command=self._criar_lote,
        ).grid(row=2, column=5, sticky="e", pady=4)

    def _limpar_filtros_lotes(self) -> None:
        self._var_lote_pesq.set("")
        self._var_lote_estado.set("Todos")
        self._recarregar_lotes()

    @protegido("Consultar Lotes")
    def _recarregar_lotes(self) -> None:
        lotes = self.logica.listar_lotes(
            filtro_texto=self._var_lote_pesq.get(),
            filtro_estado=self._var_lote_estado.get(),
        )
        linhas = []
        for l in lotes:
            tag = "erro" if l["estado"] == "Recolhido" else ("resolvido" if l["estado"] == "Esgotado" else "")
            linhas.append(
                (
                    (
                        l["codigo_lote"],
                        l["nome_produto"],
                        l["codigo_ean"],
                        l["categoria"],
                        formatar_valor(l["data_producao"]),
                        formatar_valor(l["data_validade"]),
                        formatar_valor(l["quantidade_inicial"]),
                        l["unidade"],
                        l["pais_origem"],
                        l["estado"],
                        l["total_eventos"],
                        l["total_blocos"],
                    ),
                    tag,
                )
            )
        preencher_treeview(self._tree_lotes, linhas)
        self._definir_status(f"{len(lotes)} lote(s) da empresa carregado(s).")

    def _ao_alterar_produto_lote(self) -> None:
        prod = self._produtos_mapa.get(self._var_lote_produto.get())
        if not prod:
            return
        try:
            sugestao = self.logica.sugerir_data_validade(
                int(prod["id_produto"]),
                self._var_novo_dprod.get(),
            )
            self._var_novo_dval.set(sugestao)
        except Exception:
            pass

    @protegido("Sugerir Data de Validade")
    def _clicar_sugerir_validade(self) -> None:
        prod = self._produtos_mapa.get(self._var_lote_produto.get())
        if not prod:
            messagebox.showwarning("Validação", "Selecione primeiro um produto do catálogo.")
            return
        sugestao = self.logica.sugerir_data_validade(
            int(prod["id_produto"]),
            self._var_novo_dprod.get(),
        )
        self._var_novo_dval.set(sugestao)
        self._definir_status(f"Data de validade sugerida: {sugestao}.")

    @protegido("Criar Lote")
    def _criar_lote(self) -> None:
        prod = self._produtos_mapa.get(self._var_lote_produto.get())
        if not prod:
            messagebox.showwarning("Validação", "Selecione um produto do catálogo.")
            return

        res = self.logica.criar_lote(
            codigo_lote=self._var_novo_codigo.get(),
            id_produto=int(prod["id_produto"]),
            data_producao=self._var_novo_dprod.get(),
            data_validade=self._var_novo_dval.get(),
            quantidade_inicial=self._var_novo_qtd.get(),
            pais_origem=self._var_novo_pais.get(),
        )
        self._var_novo_codigo.set("")
        self._var_novo_qtd.set("")
        self._atualizar_tudo()
        messagebox.showinfo(
            "Lote Criado",
            f"Lote '{res.get('codigo_lote')}' criado com sucesso (ID #{res.get('id_lote')}).",
        )
        self._definir_status(f"Lote {res.get('codigo_lote')} criado com sucesso.")

    # ==================================================================
    # ABA 2 — REGISTAR EVENTO (RF03)
    # ==================================================================
    def _construir_aba_eventos(self) -> None:
        self._tab_eventos.columnconfigure(0, weight=1)
        self._tab_eventos.rowconfigure(2, weight=1)

        topo = ttk.Frame(self._tab_eventos)
        topo.grid(row=0, column=0, sticky="ew", pady=(0, 8))

        self._var_ev_lote = tk.StringVar()
        self._var_ev_dica_temp = tk.StringVar(value="")

        ttk.Label(topo, text="Lote:").pack(side="left")
        self._cb_ev_lote = ttk.Combobox(
            topo, textvariable=self._var_ev_lote, state="readonly", width=48
        )
        self._cb_ev_lote.pack(side="left", padx=(6, 10))
        self._cb_ev_lote.bind("<<ComboboxSelected>>", lambda _e: self._ao_mudar_lote_evento())

        ttk.Button(
            topo, text="Atualizar Eventos", command=self._recarregar_eventos_aba_registo
        ).pack(side="left")
        ttk.Button(
            topo, text="Validar Cadeia (BookLedger)", command=self._validar_cadeia_lote_atual
        ).pack(side="left", padx=(8, 0))
        ttk.Label(topo, textvariable=self._var_ev_dica_temp, foreground=COR_PRIMARIA).pack(
            side="right"
        )

        # Formulário de registo de evento
        frm = ttk.LabelFrame(
            self._tab_eventos,
            text="Registar Novo Evento com Selagem Atómica de Bloco (RF03 / RNF04)",
            padding=10,
        )
        frm.grid(row=1, column=0, sticky="ew", pady=(0, 8))
        for col_i in (1, 3, 5):
            frm.columnconfigure(col_i, weight=1)

        self._var_ev_tipo = tk.StringVar(value=TIPOS_EVENTO_REGISTO_OPERADOR[0])
        self._var_ev_dh = tk.StringVar(value=formatar_data_hora_iso(datetime.now()))
        self._var_ev_loc = tk.StringVar()
        self._var_ev_temp = tk.StringVar()
        self._var_ev_lat = tk.StringVar()
        self._var_ev_lon = tk.StringVar()
        self._var_ev_orig = tk.StringVar()
        self._var_ev_dest = tk.StringVar()
        self._var_ev_doc_tipo = tk.StringVar(value="")
        self._var_ev_doc_ref = tk.StringVar()
        self._var_ev_obs = tk.StringVar()

        ttk.Label(frm, text="Tipo de Evento*:").grid(row=0, column=0, sticky="w", padx=(0, 6), pady=4)
        cb_tipo = ttk.Combobox(
            frm,
            textvariable=self._var_ev_tipo,
            values=TIPOS_EVENTO_REGISTO_OPERADOR,
            state="readonly",
            width=18,
        )
        cb_tipo.grid(row=0, column=1, sticky="ew", padx=(0, 12), pady=4)
        cb_tipo.bind("<<ComboboxSelected>>", lambda _e: self._atualizar_campos_transporte())

        ttk.Label(frm, text="Data/Hora (YYYY-MM-DDTHH:MM:SS)*:").grid(
            row=0, column=2, sticky="w", padx=(0, 6), pady=4
        )
        box_dh = ttk.Frame(frm)
        box_dh.grid(row=0, column=3, sticky="ew", padx=(0, 12), pady=4)
        box_dh.columnconfigure(0, weight=1)
        ttk.Entry(box_dh, textvariable=self._var_ev_dh).grid(row=0, column=0, sticky="ew")
        ttk.Button(
            box_dh,
            text="Agora",
            width=6,
            command=lambda: self._var_ev_dh.set(formatar_data_hora_iso(datetime.now())),
        ).grid(row=0, column=1, padx=(4, 0))

        ttk.Label(frm, text="Temperatura (°C):").grid(row=0, column=4, sticky="w", padx=(0, 6), pady=4)
        ttk.Entry(frm, textvariable=self._var_ev_temp, width=14).grid(row=0, column=5, sticky="ew", pady=4)

        ttk.Label(frm, text="Localização*:").grid(row=1, column=0, sticky="w", padx=(0, 6), pady=4)
        ttk.Entry(frm, textvariable=self._var_ev_loc).grid(
            row=1, column=1, columnspan=3, sticky="ew", padx=(0, 12), pady=4
        )

        ttk.Label(frm, text="Lat / Lon (opcional):").grid(row=1, column=4, sticky="w", padx=(0, 6), pady=4)
        box_coord = ttk.Frame(frm)
        box_coord.grid(row=1, column=5, sticky="ew", pady=4)
        box_coord.columnconfigure(0, weight=1)
        box_coord.columnconfigure(1, weight=1)
        ttk.Entry(box_coord, textvariable=self._var_ev_lat, width=10).grid(
            row=0, column=0, sticky="ew", padx=(0, 4)
        )
        ttk.Entry(box_coord, textvariable=self._var_ev_lon, width=10).grid(
            row=0, column=1, sticky="ew"
        )

        ttk.Label(frm, text="Origem (Transporte):").grid(row=2, column=0, sticky="w", padx=(0, 6), pady=4)
        self._ent_ev_orig = ttk.Entry(frm, textvariable=self._var_ev_orig)
        self._ent_ev_orig.grid(row=2, column=1, sticky="ew", padx=(0, 12), pady=4)

        ttk.Label(frm, text="Destino (Transporte):").grid(row=2, column=2, sticky="w", padx=(0, 6), pady=4)
        self._ent_ev_dest = ttk.Entry(frm, textvariable=self._var_ev_dest)
        self._ent_ev_dest.grid(row=2, column=3, sticky="ew", padx=(0, 12), pady=4)

        ttk.Label(frm, text="Doc. (Tipo / Ref.):").grid(row=2, column=4, sticky="w", padx=(0, 6), pady=4)
        box_doc = ttk.Frame(frm)
        box_doc.grid(row=2, column=5, sticky="ew", pady=4)
        box_doc.columnconfigure(1, weight=1)
        ttk.Combobox(
            box_doc,
            textvariable=self._var_ev_doc_tipo,
            values=("",) + TIPOS_DOCUMENTO,
            state="readonly",
            width=8,
        ).grid(row=0, column=0, padx=(0, 4))
        ttk.Entry(box_doc, textvariable=self._var_ev_doc_ref).grid(row=0, column=1, sticky="ew")

        ttk.Label(frm, text="Observações:").grid(row=3, column=0, sticky="w", padx=(0, 6), pady=4)
        ttk.Entry(frm, textvariable=self._var_ev_obs).grid(
            row=3, column=1, columnspan=4, sticky="ew", padx=(0, 12), pady=4
        )
        ttk.Button(
            frm,
            text="Registar e Selar Bloco",
            style="Acao.TButton",
            command=self._registar_evento,
        ).grid(row=3, column=5, sticky="e", pady=4)

        self._atualizar_campos_transporte()

        # Histórico imutável de eventos do lote
        box_hist = ttk.LabelFrame(
            self._tab_eventos,
            text="Cadeia Cronológica do Lote (Registos Imutáveis — RNF02)",
            padding=6,
        )
        box_hist.grid(row=2, column=0, sticky="nsew")
        box_hist.columnconfigure(0, weight=1)
        box_hist.rowconfigure(0, weight=1)

        colunas_ev = (
            ("ordem_lote", "Ord.", 55, "center"),
            ("id_evento", "ID Ev.", 65, "center"),
            ("tipo_evento", "Tipo", 115, "w"),
            ("data_hora", "Data / Hora", 150, "center"),
            ("nome_entidade", "Empresa", 210, "w"),
            ("localizacao", "Localização", 220, "w"),
            ("temperatura", "Temp. (°C)", 85, "e"),
            ("id_bloco", "Bloco", 65, "center"),
            ("hash_actual", "Hash SHA-256 (BookLedger)", 460, "w"),
            ("id_evento_corrigido", "Corr. Ev.", 75, "center"),
            ("observacoes", "Observações / Motivo", 300, "w"),
        )
        frame_ev, self._tree_eventos = criar_treeview_com_scroll(box_hist, colunas_ev, altura=10)
        frame_ev.grid(row=0, column=0, sticky="nsew")

    def _atualizar_campos_transporte(self) -> None:
        eh_transporte = self._var_ev_tipo.get() == "Transporte"
        estado = "normal" if eh_transporte else "disabled"
        self._ent_ev_orig.configure(state=estado)
        self._ent_ev_dest.configure(state=estado)
        if not eh_transporte:
            self._var_ev_orig.set("")
            self._var_ev_dest.set("")

    def _atualizar_dica_temperatura_evento(self) -> None:
        lote = self._obter_lote_selecionado(self._var_ev_lote)
        if lote:
            self._var_ev_dica_temp.set(
                f"Intervalo do produto: [{formatar_valor(lote['temp_min'])}, "
                f"{formatar_valor(lote['temp_max'])}] °C · Produção: {formatar_valor(lote['data_producao'])}"
            )
        else:
            self._var_ev_dica_temp.set("")

    def _ao_mudar_lote_evento(self) -> None:
        self._atualizar_dica_temperatura_evento()
        self._recarregar_eventos_aba_registo()

    @protegido("Consultar Eventos do Lote")
    def _recarregar_eventos_aba_registo(self) -> None:
        lote = self._obter_lote_selecionado(self._var_ev_lote)
        if not lote:
            preencher_treeview(self._tree_eventos, [])
            return
        eventos = self.logica.listar_eventos(id_lote=int(lote["id_lote"]))
        linhas = []
        for ev in eventos:
            hash_completo = str(ev["hash_actual"]).strip() if ev.get("hash_actual") else "—"
            texto_obs = ev.get("motivo_correcao") or ev.get("observacoes")
            tag = "aviso" if ev["tipo_evento"] == "Correcao" else ("erro" if ev["tipo_evento"] == "Recolha" else "")
            linhas.append(
                (
                    (
                        ev["ordem_lote"],
                        ev["id_evento"],
                        ev["tipo_evento"],
                        formatar_valor(ev["data_hora"]),
                        ev["nome_entidade"],
                        ev["localizacao"],
                        formatar_valor(ev["temperatura"], casas_decimais=2),
                        formatar_valor(ev["id_bloco"]),
                        hash_completo,
                        formatar_valor(ev["id_evento_corrigido"]),
                        formatar_valor(texto_obs),
                    ),
                    tag,
                )
            )
        preencher_treeview(self._tree_eventos, linhas)

    @protegido("Registar Evento")
    def _registar_evento(self) -> None:
        lote = self._obter_lote_selecionado(self._var_ev_lote)
        if not lote:
            messagebox.showwarning("Validação", "Selecione um lote primeiro.")
            return

        res = self.logica.registar_evento(
            id_lote=int(lote["id_lote"]),
            tipo_evento=self._var_ev_tipo.get(),
            data_hora=self._var_ev_dh.get(),
            localizacao=self._var_ev_loc.get(),
            latitude=self._var_ev_lat.get(),
            longitude=self._var_ev_lon.get(),
            temperatura=self._var_ev_temp.get(),
            origem=self._var_ev_orig.get(),
            destino=self._var_ev_dest.get(),
            observacoes=self._var_ev_obs.get(),
            tipo_documento=self._var_ev_doc_tipo.get(),
            referencia_documento=self._var_ev_doc_ref.get(),
        )

        self._var_ev_obs.set("")
        self._var_ev_doc_tipo.set("")
        self._var_ev_doc_ref.set("")
        self._var_ev_dh.set(formatar_data_hora_iso(datetime.now()))
        self._atualizar_tudo()

        messagebox.showinfo(
            "Bloco Selado no BookLedger",
            f"Evento registado e selado com sucesso!\n\n"
            f"Lote: {lote['codigo_lote']}\n"
            f"ID Evento: #{res.get('id_evento')} (ordem {res.get('ordem_lote')})\n"
            f"ID Bloco: #{res.get('id_bloco')}\n"
            f"Hash SHA-256: {res.get('hash_actual')}",
        )
        self._definir_status(
            f"Evento #{res.get('id_evento')} / Bloco #{res.get('id_bloco')} selado em {lote['codigo_lote']}."
        )

    @protegido("Validar Cadeia do Lote")
    def _validar_cadeia_lote_atual(self) -> None:
        lote = self._obter_lote_selecionado(self._var_ev_lote)
        if not lote:
            messagebox.showwarning("Validação", "Selecione um lote.")
            return
        res = self.logica.validar_cadeia_lote(int(lote["id_lote"]), registar_auditoria=True)
        estado = res.get("resultado", "Desconhecido")
        msg = (
            f"Lote: {res.get('codigo_lote')}\n"
            f"Resultado: {estado}\n"
            f"Eventos / Blocos: {res.get('num_eventos')} / {res.get('num_blocos')}\n"
            f"Detalhe: {res.get('detalhe')}"
        )
        if estado == "Valida":
            messagebox.showinfo("Cadeia Íntegra", msg)
        else:
            messagebox.showerror("Falha de Integridade", msg)
        self._definir_status(f"Validação de {lote['codigo_lote']}: {estado}.")

    # ==================================================================
    # ABA 3 — CORREÇÕES E DOCUMENTOS N:M (RF04)
    # ==================================================================
    def _construir_aba_corr_docs(self) -> None:
        self._tab_corr_docs.columnconfigure(0, weight=1)
        self._tab_corr_docs.rowconfigure(1, weight=1)
        self._tab_corr_docs.rowconfigure(2, weight=1)

        topo = ttk.Frame(self._tab_corr_docs)
        topo.grid(row=0, column=0, sticky="ew", pady=(0, 8))

        self._var_corr_lote = tk.StringVar()
        ttk.Label(topo, text="Lote:").pack(side="left")
        self._cb_corr_lote = ttk.Combobox(
            topo, textvariable=self._var_corr_lote, state="readonly", width=48
        )
        self._cb_corr_lote.pack(side="left", padx=(6, 10))
        self._cb_corr_lote.bind("<<ComboboxSelected>>", lambda _e: self._ao_mudar_lote_corr())
        ttk.Button(topo, text="Atualizar", command=self._ao_mudar_lote_corr).pack(side="left")

        # Parte superior: eventos da empresa no lote (seleção para corrigir ou associar doc)
        sec_ev = ttk.LabelFrame(
            self._tab_corr_docs,
            text="Eventos da Sua Empresa neste Lote (selecione um evento para corrigir ou associar documento)",
            padding=6,
        )
        sec_ev.grid(row=1, column=0, sticky="nsew", pady=(0, 8))
        sec_ev.columnconfigure(0, weight=1)
        sec_ev.rowconfigure(0, weight=1)

        colunas_corr = (
            ("id_evento", "ID Ev.", 65, "center"),
            ("ordem_lote", "Ord.", 55, "center"),
            ("tipo_evento", "Tipo", 115, "w"),
            ("data_hora", "Data / Hora", 150, "center"),
            ("localizacao", "Localização", 220, "w"),
            ("temperatura", "Temp. (°C)", 85, "e"),
            ("id_bloco", "Bloco", 65, "center"),
            ("id_evento_corrigido", "Corr. Ev.", 75, "center"),
            ("observacoes", "Observações / Motivo", 320, "w"),
        )
        frame_ce, self._tree_corr_eventos = criar_treeview_com_scroll(
            sec_ev, colunas_corr, altura=7
        )
        frame_ce.grid(row=0, column=0, sticky="nsew")
        self._tree_corr_eventos.bind(
            "<<TreeviewSelect>>", lambda _e: self._ao_selecionar_evento_corr()
        )

        # Parte inferior: dois painéis lado a lado (Correção | Documentos N:M)
        inferior = ttk.Frame(self._tab_corr_docs)
        inferior.grid(row=2, column=0, sticky="nsew")
        inferior.columnconfigure(0, weight=1)
        inferior.columnconfigure(1, weight=1)
        inferior.rowconfigure(0, weight=1)

        # Painel Esquerdo: Registar Correção
        pnl_corr = ttk.LabelFrame(
            inferior, text="Registar Correção (Novo Bloco Correcao — RNF02)", padding=8
        )
        pnl_corr.grid(row=0, column=0, sticky="nsew", padx=(0, 6))
        pnl_corr.columnconfigure(1, weight=1)

        self._var_corr_sel = tk.StringVar(value="Nenhum evento selecionado.")
        self._var_corr_motivo = tk.StringVar()
        self._var_corr_dh = tk.StringVar(value=formatar_data_hora_iso(datetime.now()))
        self._var_corr_loc = tk.StringVar()
        self._var_corr_temp = tk.StringVar()
        self._var_corr_obs = tk.StringVar()

        ttk.Label(pnl_corr, textvariable=self._var_corr_sel, foreground=COR_PRIMARIA).grid(
            row=0, column=0, columnspan=2, sticky="w", pady=(0, 6)
        )
        ttk.Label(pnl_corr, text="Motivo da Correção*:").grid(row=1, column=0, sticky="w", pady=3)
        ttk.Entry(pnl_corr, textvariable=self._var_corr_motivo).grid(
            row=1, column=1, sticky="ew", padx=(8, 0), pady=3
        )
        ttk.Label(pnl_corr, text="Data/Hora (YYYY-MM-DDTHH:MM:SS)*:").grid(
            row=2, column=0, sticky="w", pady=3
        )
        box_cdh = ttk.Frame(pnl_corr)
        box_cdh.grid(row=2, column=1, sticky="ew", padx=(8, 0), pady=3)
        box_cdh.columnconfigure(0, weight=1)
        ttk.Entry(box_cdh, textvariable=self._var_corr_dh).grid(row=0, column=0, sticky="ew")
        ttk.Button(
            box_cdh,
            text="Agora",
            width=6,
            command=lambda: self._var_corr_dh.set(formatar_data_hora_iso(datetime.now())),
        ).grid(row=0, column=1, padx=(4, 0))

        ttk.Label(pnl_corr, text="Localização*:").grid(row=3, column=0, sticky="w", pady=3)
        ttk.Entry(pnl_corr, textvariable=self._var_corr_loc).grid(
            row=3, column=1, sticky="ew", padx=(8, 0), pady=3
        )
        ttk.Label(pnl_corr, text="Temp. Corrigida (°C):").grid(row=4, column=0, sticky="w", pady=3)
        ttk.Entry(pnl_corr, textvariable=self._var_corr_temp).grid(
            row=4, column=1, sticky="ew", padx=(8, 0), pady=3
        )
        ttk.Label(pnl_corr, text="Observações:").grid(row=5, column=0, sticky="w", pady=3)
        ttk.Entry(pnl_corr, textvariable=self._var_corr_obs).grid(
            row=5, column=1, sticky="ew", padx=(8, 0), pady=3
        )
        ttk.Button(
            pnl_corr,
            text="Registar Bloco de Correção",
            style="Acao.TButton",
            command=self._registar_correcao,
        ).grid(row=6, column=1, sticky="e", pady=(8, 2))

        # Painel Direito: Associar Documento N:M + lista de documentos do lote
        pnl_doc = ttk.LabelFrame(
            inferior, text="Associar Documento ao Evento Selecionado (N:M — RF04)", padding=8
        )
        pnl_doc.grid(row=0, column=1, sticky="nsew", padx=(6, 0))
        pnl_doc.columnconfigure(1, weight=1)
        pnl_doc.rowconfigure(6, weight=1)

        self._var_doc_tipo = tk.StringVar(value=DESCRICOES_DOCUMENTO["GR"])
        self._var_doc_ref = tk.StringVar()
        self._var_doc_data = tk.StringVar()
        self._var_doc_entidade = tk.StringVar(value=self.logica.sessao.nome_empresa or "")
        self._var_doc_nome = tk.StringVar()
        self._var_doc_hash = tk.StringVar()

        ttk.Label(pnl_doc, text="Tipo Documento*:").grid(row=0, column=0, sticky="w", pady=2)
        ttk.Combobox(
            pnl_doc,
            textvariable=self._var_doc_tipo,
            values=tuple(DESCRICOES_DOCUMENTO[t] for t in TIPOS_DOCUMENTO),
            state="readonly",
        ).grid(row=0, column=1, sticky="ew", padx=(8, 0), pady=2)

        ttk.Label(pnl_doc, text="Referência*:").grid(row=1, column=0, sticky="w", pady=2)
        ttk.Entry(pnl_doc, textvariable=self._var_doc_ref).grid(
            row=1, column=1, sticky="ew", padx=(8, 0), pady=2
        )

        ttk.Label(pnl_doc, text="Emissão (YYYY-MM-DD) / Entidade:").grid(
            row=2, column=0, sticky="w", pady=2
        )
        box_de = ttk.Frame(pnl_doc)
        box_de.grid(row=2, column=1, sticky="ew", padx=(8, 0), pady=2)
        box_de.columnconfigure(1, weight=1)
        ttk.Entry(box_de, textvariable=self._var_doc_data, width=12).grid(
            row=0, column=0, padx=(0, 6)
        )
        ttk.Entry(box_de, textvariable=self._var_doc_entidade).grid(row=0, column=1, sticky="ew")

        ttk.Label(pnl_doc, text="Ficheiro / SHA-256:").grid(row=3, column=0, sticky="w", pady=2)
        box_f = ttk.Frame(pnl_doc)
        box_f.grid(row=3, column=1, sticky="ew", padx=(8, 0), pady=2)
        box_f.columnconfigure(0, weight=1)
        ttk.Entry(box_f, textvariable=self._var_doc_nome).grid(row=0, column=0, sticky="ew")
        ttk.Button(
            box_f, text="Ficheiro + SHA-256...", command=self._escolher_ficheiro_documento
        ).grid(row=0, column=1, padx=(6, 0))

        ttk.Label(pnl_doc, text="Hash SHA-256 (64 hex):").grid(row=4, column=0, sticky="w", pady=2)
        ttk.Entry(pnl_doc, textvariable=self._var_doc_hash).grid(
            row=4, column=1, sticky="ew", padx=(8, 0), pady=2
        )

        ttk.Button(
            pnl_doc,
            text="Associar Documento",
            style="Acao.TButton",
            command=self._associar_documento,
        ).grid(row=5, column=1, sticky="e", pady=(4, 6))

        colunas_docs = (
            ("ordem_lote", "Ev.", 50, "center"),
            ("tipo_documento", "Tipo", 65, "center"),
            ("referencia", "Referência", 165, "w"),
            ("data_emissao", "Emissão", 100, "center"),
            ("entidade_emissora", "Entidade Emissora", 180, "w"),
            ("nome_ficheiro", "Ficheiro", 190, "w"),
            ("hash_ficheiro", "Hash SHA-256", 460, "w"),
        )
        frame_docs, self._tree_docs = criar_treeview_com_scroll(pnl_doc, colunas_docs, altura=5)
        frame_docs.grid(row=6, column=0, columnspan=2, sticky="nsew")

    def _ao_mudar_lote_corr(self) -> None:
        self._recarregar_eventos_aba_corr()
        self._recarregar_documentos_aba_corr()

    @protegido("Carregar Eventos Corrigíveis")
    def _recarregar_eventos_aba_corr(self) -> None:
        lote = self._obter_lote_selecionado(self._var_corr_lote)
        self._eventos_corr_mapa.clear()
        self._var_corr_sel.set("Nenhum evento selecionado.")
        if not lote:
            preencher_treeview(self._tree_corr_eventos, [])
            return

        eventos = self.logica.listar_eventos_corrigiveis(int(lote["id_lote"]))
        linhas = []
        for ev in eventos:
            ev_id = int(ev["id_evento"])
            self._eventos_corr_mapa[ev_id] = ev
            texto_obs = ev.get("motivo_correcao") or ev.get("observacoes")
            tag = "aviso" if ev["tipo_evento"] == "Correcao" else ""
            linhas.append(
                (
                    (
                        ev_id,
                        ev["ordem_lote"],
                        ev["tipo_evento"],
                        formatar_valor(ev["data_hora"]),
                        ev["localizacao"],
                        formatar_valor(ev["temperatura"], casas_decimais=2),
                        formatar_valor(ev["id_bloco"]),
                        formatar_valor(ev["id_evento_corrigido"]),
                        formatar_valor(texto_obs),
                    ),
                    tag,
                )
            )
        preencher_treeview(self._tree_corr_eventos, linhas)

    @protegido("Carregar Documentos")
    def _recarregar_documentos_aba_corr(self) -> None:
        lote = self._obter_lote_selecionado(self._var_corr_lote)
        if not lote:
            preencher_treeview(self._tree_docs, [])
            return
        docs = self.logica.listar_documentos(id_lote=int(lote["id_lote"]))
        linhas = [
            (
                (
                    d["ordem_lote"],
                    d["tipo_documento"],
                    d["referencia"],
                    formatar_valor(d["data_emissao"]),
                    formatar_valor(d["entidade_emissora"]),
                    formatar_valor(d["nome_ficheiro"]),
                    formatar_valor(d["hash_ficheiro"]),
                ),
                "",
            )
            for d in docs
        ]
        preencher_treeview(self._tree_docs, linhas)

    def _obter_id_evento_corr_selecionado(self) -> int | None:
        sel = self._tree_corr_eventos.selection()
        if not sel:
            return None
        valores = self._tree_corr_eventos.item(sel[0], "values")
        if not valores:
            return None
        return int(valores[0])

    def _ao_selecionar_evento_corr(self) -> None:
        ev_id = self._obter_id_evento_corr_selecionado()
        if ev_id is None or ev_id not in self._eventos_corr_mapa:
            self._var_corr_sel.set("Nenhum evento selecionado.")
            return
        ev = self._eventos_corr_mapa[ev_id]
        self._var_corr_sel.set(
            f"Evento selecionado: #{ev_id} (ordem {ev['ordem_lote']} · {ev['tipo_evento']} · "
            f"{formatar_valor(ev['data_hora'])})"
        )
        self._var_corr_loc.set(str(ev["localizacao"]))
        if ev.get("temperatura") is not None:
            self._var_corr_temp.set(formatar_valor(ev["temperatura"], casas_decimais=2))
        else:
            self._var_corr_temp.set("")

    @protegido("Registar Correção")
    def _registar_correcao(self) -> None:
        lote = self._obter_lote_selecionado(self._var_corr_lote)
        ev_id = self._obter_id_evento_corr_selecionado()
        if not lote or ev_id is None:
            messagebox.showwarning(
                "Validação", "Selecione um lote e um evento da sua empresa na tabela superior."
            )
            return

        res = self.logica.registar_correcao(
            id_lote=int(lote["id_lote"]),
            id_evento_corrigido=ev_id,
            motivo_correcao=self._var_corr_motivo.get(),
            data_hora=self._var_corr_dh.get(),
            localizacao=self._var_corr_loc.get(),
            temperatura=self._var_corr_temp.get(),
            observacoes=self._var_corr_obs.get(),
        )

        self._var_corr_motivo.set("")
        self._var_corr_obs.set("")
        self._var_corr_dh.set(formatar_data_hora_iso(datetime.now()))
        self._atualizar_tudo()

        messagebox.showinfo(
            "Correção Registada",
            f"Novo bloco de Correcao selado sem alterar o evento original #{ev_id}!\n\n"
            f"ID Evento Correção: #{res.get('id_evento')} (ordem {res.get('ordem_lote')})\n"
            f"ID Bloco: #{res.get('id_bloco')}\n"
            f"Hash SHA-256: {res.get('hash_actual')}",
        )
        self._definir_status(
            f"Bloco de correção #{res.get('id_bloco')} selado para o evento #{ev_id}."
        )

    @protegido("Calcular Hash de Ficheiro")
    def _escolher_ficheiro_documento(self) -> None:
        caminho = filedialog.askopenfilename(
            parent=self.raiz,
            title="Selecionar ficheiro do documento (cálculo SHA-256)",
        )
        if not caminho:
            return
        nome, hash_hex = self.logica.calcular_hash_ficheiro_local(caminho)
        self._var_doc_nome.set(nome)
        self._var_doc_hash.set(hash_hex)
        self._definir_status(f"SHA-256 calculado para '{nome}'.")

    @protegido("Associar Documento")
    def _associar_documento(self) -> None:
        ev_id = self._obter_id_evento_corr_selecionado()
        if ev_id is None:
            messagebox.showwarning(
                "Validação", "Selecione primeiro um evento na tabela superior."
            )
            return

        tipo_label = self._var_doc_tipo.get()
        codigo_tipo = tipo_label.split(" — ", 1)[0].strip()

        res = self.logica.associar_documento(
            id_evento=ev_id,
            tipo_documento=codigo_tipo,
            referencia=self._var_doc_ref.get(),
            data_emissao=self._var_doc_data.get(),
            entidade_emissora=self._var_doc_entidade.get(),
            hash_ficheiro=self._var_doc_hash.get(),
            nome_ficheiro=self._var_doc_nome.get(),
        )
        self._var_doc_ref.set("")
        self._var_doc_nome.set("")
        self._var_doc_hash.set("")
        self._recarregar_documentos_aba_corr()
        messagebox.showinfo(
            "Documento Associado",
            f"Documento {res.get('tipo_documento')} / {res.get('referencia')} "
            f"associado ao evento #{ev_id} (ID documento #{res.get('id_documento')}).",
        )
        self._definir_status(
            f"Documento {res.get('tipo_documento')}:{res.get('referencia')} associado ao evento #{ev_id}."
        )

    # ==================================================================
    # ABA 4 — IMPORTAR EVENTOS CSV (RF05)
    # ==================================================================
    def _construir_aba_csv(self) -> None:
        self._tab_csv.columnconfigure(0, weight=1)
        self._tab_csv.rowconfigure(2, weight=1)
        self._tab_csv.rowconfigure(3, weight=1)

        topo = ttk.Frame(self._tab_csv)
        topo.grid(row=0, column=0, sticky="ew", pady=(0, 6))
        topo.columnconfigure(1, weight=1)

        self._var_csv_caminho = tk.StringVar()
        self._var_csv_resumo = tk.StringVar(
            value="Selecione um ficheiro CSV (delimitador ';', UTF-8) e clique em Pré-visualizar."
        )

        ttk.Label(topo, text="Ficheiro CSV:").grid(row=0, column=0, sticky="w")
        ttk.Entry(topo, textvariable=self._var_csv_caminho).grid(
            row=0, column=1, sticky="ew", padx=(6, 6)
        )
        ttk.Button(topo, text="Escolher CSV...", command=self._escolher_csv).grid(
            row=0, column=2, padx=(0, 6)
        )
        ttk.Button(
            topo, text="Pré-visualizar e Validar", command=self._previsualizar_csv
        ).grid(row=0, column=3, padx=(0, 6))
        self._btn_importar_csv = ttk.Button(
            topo,
            text="Importar para a BD",
            style="Acao.TButton",
            command=self._importar_csv,
            state="disabled",
        )
        self._btn_importar_csv.grid(row=0, column=4)

        ttk.Label(
            self._tab_csv,
            textvariable=self._var_csv_resumo,
            foreground=COR_PRIMARIA,
            font=("Segoe UI", 9, "bold"),
        ).grid(row=1, column=0, sticky="w", pady=(0, 6))

        # Tabela de pré-visualização
        box_prev = ttk.LabelFrame(
            self._tab_csv, text="Pré-visualização e Validação Prévia (RF05)", padding=6
        )
        box_prev.grid(row=2, column=0, sticky="nsew", pady=(0, 8))
        box_prev.columnconfigure(0, weight=1)
        box_prev.rowconfigure(0, weight=1)

        colunas_prev = (
            ("linha_csv", "Linha", 55, "center"),
            ("estado", "Estado Local", 105, "center"),
            ("codigo_lote", "Código Lote", 155, "w"),
            ("ordem", "Ord.", 55, "center"),
            ("tipo_evento", "Tipo", 115, "w"),
            ("data_hora", "Data/Hora (YYYY-MM-DDTHH:MM:SS)", 190, "center"),
            ("gln_entidade", "GLN", 120, "center"),
            ("localizacao", "Localização", 210, "w"),
            ("temperatura", "Temp.", 70, "e"),
            ("diagnostico", "Diagnóstico", 420, "w"),
        )
        frame_prev, self._tree_csv_prev = criar_treeview_com_scroll(
            box_prev, colunas_prev, altura=8
        )
        frame_prev.grid(row=0, column=0, sticky="nsew")

        # Relatório de erros da BD
        box_err = ttk.LabelFrame(
            self._tab_csv,
            text="Relatório de Erros da Importação na Base de Dados (dbo.erro_importacao)",
            padding=6,
        )
        box_err.grid(row=3, column=0, sticky="nsew")
        box_err.columnconfigure(0, weight=1)
        box_err.rowconfigure(0, weight=1)

        colunas_err = (
            ("id_erro", "ID Erro", 70, "center"),
            ("linha", "Linha BD", 75, "center"),
            ("campo", "Campo", 115, "w"),
            ("valor", "Código / Valor", 165, "w"),
            ("motivo", "Motivo da Rejeição", 580, "w"),
        )
        frame_err, self._tree_csv_erros = criar_treeview_com_scroll(
            box_err, colunas_err, altura=7
        )
        frame_err.grid(row=0, column=0, sticky="nsew")

        rod_err = ttk.Frame(box_err)
        rod_err.grid(row=1, column=0, sticky="ew", pady=(6, 0))
        self._btn_exportar_rel = ttk.Button(
            rod_err,
            text="Guardar Relatório de Erros (.txt)",
            command=self._exportar_relatorio_csv,
            state="disabled",
        )
        self._btn_exportar_rel.pack(side="right")

    @protegido("Selecionar CSV")
    def _escolher_csv(self) -> None:
        pasta_ini = str(PASTA_CSV_PADRAO) if PASTA_CSV_PADRAO.is_dir() else str(Path.cwd())
        caminho = filedialog.askopenfilename(
            parent=self.raiz,
            title="Selecionar ficheiro CSV de eventos",
            initialdir=pasta_ini,
            filetypes=(("Ficheiros CSV", "*.csv"), ("Todos os ficheiros", "*.*")),
        )
        if caminho:
            self._var_csv_caminho.set(caminho)
            self._previsualizar_csv()

    @protegido("Pré-visualizar CSV")
    def _previsualizar_csv(self) -> None:
        caminho = self._var_csv_caminho.get().strip()
        if not caminho:
            messagebox.showwarning("Validação", "Selecione primeiro um ficheiro CSV.")
            return

        prev = self.logica.previsualizar_csv_eventos(caminho)
        linhas_ui = []
        for item in prev["linhas"]:
            c = item["campos"]
            est = item["estado"]
            tag = "ok" if est == "Valida" else ("aviso" if est == "Pendente BD" else "erro")
            linhas_ui.append(
                (
                    (
                        item["linha_csv"],
                        est,
                        c.get("codigo_lote", ""),
                        c.get("ordem", ""),
                        c.get("tipo_evento", ""),
                        c.get("data_hora", ""),
                        c.get("gln_entidade", ""),
                        c.get("localizacao", ""),
                        c.get("temperatura", ""),
                        item["diagnostico"],
                    ),
                    tag,
                )
            )
        preencher_treeview(self._tree_csv_prev, linhas_ui)
        preencher_treeview(self._tree_csv_erros, [])
        self._ultimo_relatorio_csv = None
        self._btn_exportar_rel.configure(state="disabled")
        self._btn_importar_csv.configure(
            state="normal" if prev["total_linhas"] > 0 else "disabled"
        )
        self._var_csv_resumo.set(
            f"Pré-visualização de '{prev['nome_ficheiro']}': "
            f"{prev['total_linhas']} linha(s) | "
            f"Válidas (local): {prev['validas_local']} | "
            f"Pendentes BD: {prev['pendentes_bd']} | "
            f"Inválidas (local): {prev['invalidas_local']}"
        )
        self._definir_status(f"Pré-visualização de {prev['nome_ficheiro']} concluída.")

    @protegido("Importar CSV de Eventos")
    def _importar_csv(self) -> None:
        caminho = self._var_csv_caminho.get().strip()
        if not caminho:
            messagebox.showwarning("Validação", "Selecione primeiro um ficheiro CSV.")
            return

        rel = self.logica.importar_csv_eventos(caminho)
        self._ultimo_relatorio_csv = rel

        linhas_err = [
            (
                (
                    e["id_erro"],
                    formatar_valor(e["linha"]),
                    formatar_valor(e["campo"]),
                    formatar_valor(e["valor"]),
                    e["motivo"],
                ),
                "erro",
            )
            for e in rel["erros_bd"]
        ]
        preencher_treeview(self._tree_csv_erros, linhas_err)
        self._btn_exportar_rel.configure(state="normal")

        self._var_csv_resumo.set(
            f"Importação concluída ({rel['nome_ficheiro']}) — "
            f"Importados: {rel['importados']} | "
            f"Duplicados ignorados: {rel['ignorados_duplicados']} | "
            f"Rejeitados: {rel['rejeitados']} | "
            f"Execução: {rel['id_execucao']}"
        )
        self._atualizar_tudo()

        msg = (
            f"Ficheiro: {rel['nome_ficheiro']}\n"
            f"Total de linhas processadas: {rel['total_linhas']}\n"
            f"Importados e selados no BookLedger: {rel['importados']}\n"
            f"Duplicados ignorados: {rel['ignorados_duplicados']}\n"
            f"Rejeitados (ver relatório de erros): {rel['rejeitados']}"
        )
        if rel["rejeitados"] > 0:
            messagebox.showwarning("Importação Concluída com Rejeições", msg)
        else:
            messagebox.showinfo("Importação Concluída", msg)

        self._definir_status(
            f"Importação CSV: {rel['importados']} importado(s), {rel['rejeitados']} rejeitado(s)."
        )

    @protegido("Guardar Relatório de Erros")
    def _exportar_relatorio_csv(self) -> None:
        if not self._ultimo_relatorio_csv:
            return
        caminho = filedialog.asksaveasfilename(
            parent=self.raiz,
            title="Guardar relatório de erros",
            defaultextension=".txt",
            initialfile="relatorio_erros_importacao.txt",
            filetypes=(("Ficheiros de texto", "*.txt"), ("Todos os ficheiros", "*.*")),
        )
        if not caminho:
            return
        destino = self.logica.exportar_relatorio_erros_txt(self._ultimo_relatorio_csv, caminho)
        messagebox.showinfo("Relatório Guardado", f"Relatório guardado em:\n{destino}")
        self._definir_status(f"Relatório exportado para {destino.name}.")

    # ==================================================================
    # ABA 5 — ALERTAS E NOTIFICAÇÕES (RF08)
    # ==================================================================
    def _construir_aba_alertas(self) -> None:
        self._tab_alertas.columnconfigure(0, weight=1)
        self._tab_alertas.rowconfigure(1, weight=2)
        self._tab_alertas.rowconfigure(3, weight=1)

        # Filtros e preferência de notificações
        barra = ttk.Frame(self._tab_alertas)
        barra.grid(row=0, column=0, sticky="ew", pady=(0, 8))

        self._var_al_estado = tk.StringVar(value="Ativo")
        self._var_al_prio = tk.StringVar(value="Todas")
        self._var_al_nivel = tk.StringVar(value="Todos")
        self._var_al_tipo = tk.StringVar(value="Todos")
        self._var_pref_notif = tk.BooleanVar(
            value=self.logica.obter_preferencia_notificacoes()
        )

        ttk.Label(barra, text="Estado:").pack(side="left")
        cb_e = ttk.Combobox(
            barra,
            textvariable=self._var_al_estado,
            values=("Todos",) + ESTADOS_ALERTA,
            state="readonly",
            width=10,
        )
        cb_e.pack(side="left", padx=(4, 10))
        cb_e.bind("<<ComboboxSelected>>", lambda _e: self._recarregar_alertas_e_notificacoes())

        ttk.Label(barra, text="Prioridade:").pack(side="left")
        cb_p = ttk.Combobox(
            barra,
            textvariable=self._var_al_prio,
            values=("Todas",) + PRIORIDADES_ALERTA,
            state="readonly",
            width=8,
        )
        cb_p.pack(side="left", padx=(4, 10))
        cb_p.bind("<<ComboboxSelected>>", lambda _e: self._recarregar_alertas_e_notificacoes())

        ttk.Label(barra, text="Nível:").pack(side="left")
        cb_n = ttk.Combobox(
            barra,
            textvariable=self._var_al_nivel,
            values=("Todos",) + tuple(str(n) for n in NIVEIS_ALERTA),
            state="readonly",
            width=7,
        )
        cb_n.pack(side="left", padx=(4, 10))
        cb_n.bind("<<ComboboxSelected>>", lambda _e: self._recarregar_alertas_e_notificacoes())

        ttk.Label(barra, text="Tipo:").pack(side="left")
        cb_t = ttk.Combobox(
            barra,
            textvariable=self._var_al_tipo,
            values=("Todos",) + TIPOS_ALERTA,
            state="readonly",
            width=18,
        )
        cb_t.pack(side="left", padx=(4, 10))
        cb_t.bind("<<ComboboxSelected>>", lambda _e: self._recarregar_alertas_e_notificacoes())

        ttk.Button(
            barra, text="Atualizar Periódicos", command=self._executar_alertas_periodicos
        ).pack(side="left")

        ttk.Checkbutton(
            barra,
            text="Notificar alertas de prioridade Alta",
            variable=self._var_pref_notif,
            command=self._alterar_preferencia_notificacoes,
        ).pack(side="right")

        # Tabela de alertas da empresa
        colunas_al = (
            ("id_alerta", "ID", 55, "center"),
            ("codigo_lote", "Código Lote", 155, "w"),
            ("nome_produto", "Produto", 185, "w"),
            ("tipo_alerta", "Tipo", 135, "w"),
            ("prioridade", "Prioridade", 85, "center"),
            ("nivel", "Nível", 55, "center"),
            ("designacao_nivel", "Gravidade", 90, "center"),
            ("estado", "Estado", 85, "center"),
            ("data_hora_geracao", "Gerado em", 150, "center"),
            ("motivo", "Motivo", 420, "w"),
            ("resolvido_por", "Resolvido por", 155, "w"),
            ("nota_resolucao", "Nota", 220, "w"),
        )
        frame_al, self._tree_alertas = criar_treeview_com_scroll(
            self._tab_alertas, colunas_al, altura=10
        )
        frame_al.grid(row=1, column=0, sticky="nsew")

        # Barra de resolução de alerta
        barra_res = ttk.Frame(self._tab_alertas, padding=(0, 8))
        barra_res.grid(row=2, column=0, sticky="ew")
        barra_res.columnconfigure(1, weight=1)

        self._var_al_nota = tk.StringVar()
        ttk.Label(barra_res, text="Nota de resolução:").grid(row=0, column=0, sticky="w")
        ttk.Entry(barra_res, textvariable=self._var_al_nota).grid(
            row=0, column=1, sticky="ew", padx=(8, 8)
        )
        ttk.Button(
            barra_res,
            text="Resolver Alerta Selecionado",
            style="Acao.TButton",
            command=self._resolver_alerta_selecionado,
        ).grid(row=0, column=2)

        # Painel inferior: Notificações pessoais de prioridade Alta
        box_not = ttk.LabelFrame(
            self._tab_alertas, text="Minhas Notificações de Prioridade Alta", padding=6
        )
        box_not.grid(row=3, column=0, sticky="nsew")
        box_not.columnconfigure(0, weight=1)
        box_not.rowconfigure(0, weight=1)

        colunas_not = (
            ("id_notificacao", "ID", 55, "center"),
            ("lida", "Lida", 60, "center"),
            ("data_hora_envio", "Enviada em", 150, "center"),
            ("codigo_lote", "Código Lote", 155, "w"),
            ("tipo_alerta", "Tipo", 135, "w"),
            ("nivel", "Nível", 55, "center"),
            ("estado_alerta", "Alerta", 85, "center"),
            ("motivo", "Motivo", 480, "w"),
        )
        frame_not, self._tree_notificacoes = criar_treeview_com_scroll(
            box_not, colunas_not, altura=6
        )
        frame_not.grid(row=0, column=0, sticky="nsew")

        rod_not = ttk.Frame(box_not)
        rod_not.grid(row=1, column=0, sticky="ew", pady=(6, 0))
        ttk.Button(
            rod_not, text="Marcar Selecionada como Lida", command=self._marcar_notificacao_sel
        ).pack(side="left")
        ttk.Button(
            rod_not, text="Marcar Todas como Lidas", command=self._marcar_todas_notificacoes
        ).pack(side="left", padx=(8, 0))

    @protegido("Consultar Alertas e Notificações")
    def _recarregar_alertas_e_notificacoes(self) -> None:
        alertas = self.logica.listar_alertas(
            prioridade=self._var_al_prio.get(),
            nivel=self._var_al_nivel.get(),
            estado=self._var_al_estado.get(),
            tipo_alerta=self._var_al_tipo.get(),
        )
        linhas_al = []
        for a in alertas:
            if a["estado"] == "Resolvido":
                tag = "resolvido"
            elif a["prioridade"] == "Alta":
                tag = "alta"
            elif a["prioridade"] == "Media":
                tag = "media"
            else:
                tag = "baixa"

            linhas_al.append(
                (
                    (
                        a["id_alerta"],
                        a["codigo_lote"],
                        a["nome_produto"],
                        a["tipo_alerta"],
                        a["prioridade"],
                        a["nivel"],
                        a["designacao_nivel"],
                        a["estado"],
                        formatar_valor(a["data_hora_geracao"]),
                        a["motivo"],
                        formatar_valor(a["resolvido_por"]),
                        formatar_valor(a["nota_resolucao"]),
                    ),
                    tag,
                )
            )
        preencher_treeview(self._tree_alertas, linhas_al)

        notifs = self.logica.listar_notificacoes(apenas_nao_lidas=False)
        nao_lidas = 0
        linhas_not = []
        for n in notifs:
            lida = bool(n["lida"])
            if not lida:
                nao_lidas += 1
            linhas_not.append(
                (
                    (
                        n["id_notificacao"],
                        "Sim" if lida else "Não",
                        formatar_valor(n["data_hora_envio"]),
                        n["codigo_lote"],
                        n["tipo_alerta"],
                        n["nivel"],
                        n["estado_alerta"],
                        n["motivo"],
                    ),
                    "lida" if lida else "nao_lida",
                )
            )
        preencher_treeview(self._tree_notificacoes, linhas_not)
        self._var_badge_notif.set(f"Notificações não lidas: {nao_lidas}")
        self._var_pref_notif.set(self.logica.obter_preferencia_notificacoes())

    @protegido("Verificar Alertas Periódicos")
    def _executar_alertas_periodicos(self) -> None:
        res = self.logica.atualizar_alertas_periodicos()
        self._recarregar_alertas_e_notificacoes()
        self._definir_status(
            f"Alertas periódicos verificados: {res.get('alertas_criados', 0)} criado(s), "
            f"{res.get('alertas_atualizados', 0)} atualizado(s)."
        )

    @protegido("Resolver Alerta")
    def _resolver_alerta_selecionado(self) -> None:
        sel = self._tree_alertas.selection()
        if not sel:
            messagebox.showwarning("Validação", "Selecione um alerta ativo na tabela.")
            return
        valores = self._tree_alertas.item(sel[0], "values")
        id_alerta = int(valores[0])
        estado = str(valores[7])
        if estado == "Resolvido":
            messagebox.showinfo("Alerta já Resolvido", f"O alerta #{id_alerta} já está resolvido.")
            return

        self.logica.resolver_alerta(id_alerta, nota_resolucao=self._var_al_nota.get())
        self._var_al_nota.set("")
        self._recarregar_alertas_e_notificacoes()
        self._definir_status(f"Alerta #{id_alerta} marcado como resolvido.")

    @protegido("Preferências de Notificações")
    def _alterar_preferencia_notificacoes(self) -> None:
        pretendido = self._var_pref_notif.get()
        try:
            novo = self.logica.atualizar_preferencia_notificacoes(pretendido)
        except Exception:
            self._var_pref_notif.set(self.logica.obter_preferencia_notificacoes())
            raise
        self._var_pref_notif.set(novo)
        estado_txt = "ativadas" if novo else "desativadas"
        self._definir_status(f"Notificações de alertas de prioridade Alta {estado_txt}.")

    @protegido("Marcar Notificação como Lida")
    def _marcar_notificacao_sel(self) -> None:
        sel = self._tree_notificacoes.selection()
        if not sel:
            messagebox.showwarning("Validação", "Selecione uma notificação na tabela.")
            return
        id_notif = int(self._tree_notificacoes.item(sel[0], "values")[0])
        qtd = self.logica.marcar_notificacao_lida(id_notif)
        self._recarregar_alertas_e_notificacoes()
        self._definir_status(f"{qtd} notificação(ões) marcada(s) como lida(s).")

    @protegido("Marcar Notificações como Lidas")
    def _marcar_todas_notificacoes(self) -> None:
        qtd = self.logica.marcar_notificacao_lida(None)
        self._recarregar_alertas_e_notificacoes()
        self._definir_status(f"{qtd} notificação(ões) marcada(s) como lida(s).")

    def _terminar_sessao(self) -> None:
        """Fecha a janela como ao sair, mas pede ao arranque para voltar ao login."""
        if not confirmar_terminar_sessao(self.raiz):
            return
        self.terminou_sessao = True
        self._encerrar()
        try:
            if self.raiz.winfo_exists():
                self.terminou_sessao = False  # o fecho foi cancelado: a sessão continua
        except tk.TclError:
            pass

    def _encerrar(self) -> None:
        try:
            if self._ao_fechar is not None:
                self._ao_fechar()
        finally:
            self.raiz.destroy()
