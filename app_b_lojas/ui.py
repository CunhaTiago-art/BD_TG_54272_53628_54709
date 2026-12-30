"""Interface gráfica Tkinter da Aplicação B — Lojas (RNF07).

Este módulo nunca importa a camada de dados nem contém SQL: tudo passa pela
LogicaAppB. O decorador @protegido mostra ao gestor as mensagens de erro.
"""

from __future__ import annotations

import tkinter as tk
from datetime import datetime
from tkinter import messagebox, ttk
from typing import Any

from app_b_lojas.logica import TODOS, LogicaAppB
from common.ui import (
    COR_FUNDO,
    COR_PRIMARIA,
    COR_TEXTO_SUAVE,
    centrar_janela,
    confirmar_terminar_sessao,
    criar_treeview_com_scroll,
    formatar_valor,
    preencher_treeview,
    protegido,
)
from common.validacao import (
    ESTADOS_ALERTA,
    ESTADOS_LOTE,
    NIVEIS_ALERTA,
    PRIORIDADES_ALERTA,
    TIPOS_ALERTA,
    TIPOS_DOCUMENTO,
    ErroValidacao,
    formatar_data_hora_iso,
)

COR_BARRAS = "#2A78D6"
CORES_PRIORIDADE = {"Alta": "alta", "Media": "media", "Baixa": "baixa"}


def _agora() -> str:
    return formatar_data_hora_iso(datetime.now())


class AplicacaoB:
    """Janela principal com cinco separadores (RF03, RF06, RF08 e RF11)."""

    def __init__(self, raiz: tk.Tk, logica: LogicaAppB) -> None:
        self.raiz = raiz
        self.logica = logica
        # Rótulo mostrado na combobox -> dados do lote
        self._lotes_rececao: dict[str, dict[str, Any]] = {}
        self._lotes_venda: dict[str, dict[str, Any]] = {}
        # Fica True quando o utilizador termina a sessão (o arranque volta ao login)
        self.terminou_sessao = False

        raiz.title("BookLedger — Aplicação B (Lojas)")
        raiz.configure(background=COR_FUNDO)
        raiz.minsize(1150, 660)
        centrar_janela(raiz, 1180, 740)

        self._var_estado = tk.StringVar(value="Pronto.")
        self._var_nao_lidas = tk.StringVar()

        self._construir_cabecalho()
        ttk.Label(raiz, textvariable=self._var_estado, style="Status.TLabel", padding=(12, 4)).pack(
            side="bottom", fill="x"
        )
        abas = ttk.Notebook(raiz)
        abas.pack(fill="both", expand=True, padx=10, pady=8)
        for titulo, construir in (
            ("1. Existências", self._construir_existencias),
            ("2. Registar Receção", self._construir_rececao),
            ("3. Registar Venda", self._construir_venda),
            ("4. Alertas e Notificações", self._construir_alertas),
            ("5. Estatísticas", self._construir_estatisticas),
        ):
            aba = ttk.Frame(abas, padding=10)
            abas.add(aba, text=titulo)
            construir(aba)
        self.abas = abas

        self._arrancar()

    # ------------------------------------------------------------------
    # Estrutura comum
    # ------------------------------------------------------------------
    def _construir_cabecalho(self) -> None:
        sessao = self.logica.sessao
        cab = tk.Frame(self.raiz, bg=COR_PRIMARIA, padx=16, pady=10)
        cab.pack(fill="x")
        ttk.Button(cab, text="Terminar Sessão", command=self._terminar_sessao).pack(side="right")
        ttk.Button(cab, text="Atualizar Tudo", command=self._atualizar_tudo).pack(side="right", padx=(0, 8))
        tk.Label(
            cab, textvariable=self._var_nao_lidas, bg="#154360", fg="#FDEBD0",
            font=("Segoe UI", 9, "bold"), padx=10, pady=4,
        ).pack(side="right", padx=10)
        ttk.Label(cab, text="BookLedger — Aplicação B · Lojas", style="Titulo.TLabel").pack(anchor="w")
        ttk.Label(
            cab,
            text=f"Gestor: {sessao.nome} ({sessao.username})  |  "
            f"Loja: {sessao.codigo_loja} — {sessao.nome_empresa}",
            style="Subtitulo.TLabel",
        ).pack(anchor="w")

    def _terminar_sessao(self) -> None:
        """Fecha a janela como ao sair, mas pede ao arranque para voltar ao login."""
        if not confirmar_terminar_sessao(self.raiz):
            return
        self.terminou_sessao = True
        self.raiz.destroy()

    def _estado(self, texto: str) -> None:
        self._var_estado.set(f"{datetime.now():%H:%M:%S} — {texto}")

    @protegido("Arranque da Aplicação B")
    def _arrancar(self) -> None:
        # A validade depende do dia de hoje, por isso é verificada ao abrir a aplicação
        self.logica.gerar_alertas_periodicos()
        self._atualizar_tudo()

    @protegido("Atualização de Dados")
    def _atualizar_tudo(self) -> None:
        self._recarregar_existencias()
        self._recarregar_lotes()
        self._recarregar_alertas()
        self._recarregar_estatisticas()
        self._estado("Dados atualizados.")

    def _recarregar_lotes(self) -> None:
        """Atualiza as comboboxes de lotes das receções e das vendas."""
        self._lotes_rececao = {
            f"{l['codigo_lote']} — {l['nome_produto']}": l
            for l in self.logica.listar_lotes_para_rececao()
        }
        # Os lotes recolhidos também aparecem: a recusa da venda é feita pela BD
        self._lotes_venda = {
            f"{l['codigo_lote']} — {l['nome_produto']} [{l['estado_lote']}]": l
            for l in self.logica.listar_existencias()
        }
        for combo, var, lotes in (
            (self._cb_rec, self._rec["lote"], self._lotes_rececao),
            (self._cb_ven, self._ven["lote"], self._lotes_venda),
        ):
            combo["values"] = list(lotes)
            if var.get() not in lotes:
                var.set("")
        self._mostrar_info_rececao()
        self._mostrar_info_venda()

    @staticmethod
    def _combo_filtro(
        barra: ttk.Frame, texto: str, valores: tuple, inicial: str, ao_mudar: Any
    ) -> tk.StringVar:
        """Cria uma combobox de filtro (com a opção 'Todos') e devolve a sua variável."""
        var = tk.StringVar(value=inicial)
        ttk.Label(barra, text=texto).pack(side="left")
        opcoes = (TODOS,) + tuple(str(v) for v in valores)
        combo = ttk.Combobox(
            barra, textvariable=var, values=opcoes, state="readonly",
            width=max(len(o) for o in opcoes) + 1,
        )
        combo.pack(side="left", padx=(4, 12))
        combo.bind("<<ComboboxSelected>>", lambda _e: ao_mudar())
        return var

    @staticmethod
    def _formulario(
        aba: ttk.Frame, titulo: str, campos: tuple[tuple[str, str, tuple | None], ...]
    ) -> tuple[dict[str, tk.StringVar], dict[str, ttk.Widget]]:
        """Constrói um formulário a partir de (nome, rótulo, opções da combobox ou None)."""
        frm = ttk.LabelFrame(aba, text=titulo, padding=14)
        frm.pack(fill="x")
        frm.columnconfigure(1, weight=1)
        variaveis: dict[str, tk.StringVar] = {}
        widgets: dict[str, ttk.Widget] = {}
        for linha, (nome, rotulo, opcoes) in enumerate(campos):
            var = tk.StringVar()
            ttk.Label(frm, text=rotulo).grid(row=linha, column=0, sticky="w", padx=(0, 10), pady=4)
            if opcoes is None:
                widget: ttk.Widget = ttk.Entry(frm, textvariable=var)
            else:
                widget = ttk.Combobox(frm, textvariable=var, values=opcoes, state="readonly")
            widget.grid(row=linha, column=1, sticky="ew", pady=4)
            variaveis[nome] = var
            widgets[nome] = widget
        return variaveis, widgets

    @staticmethod
    def _confirmar(titulo: str, resumo: str, avisos: list[str]) -> bool:
        """Pede confirmação, porque um registo selado já não pode ser alterado."""
        texto = resumo
        if avisos:
            texto += "\n\nATENÇÃO:\n" + "\n".join(f"• {a}" for a in avisos)
        texto += "\n\nO registo fica selado no BookLedger e não pode ser alterado. Continuar?"
        return messagebox.askyesno(titulo, texto, icon="warning" if avisos else "question")

    # ------------------------------------------------------------------
    # 1. Existências (RF06)
    # ------------------------------------------------------------------
    def _construir_existencias(self, aba: ttk.Frame) -> None:
        barra = ttk.Frame(aba)
        barra.pack(fill="x", pady=(0, 8))
        self._var_pesquisa = tk.StringVar()
        ttk.Label(barra, text="Pesquisar (lote / produto / EAN):").pack(side="left")
        entrada = ttk.Entry(barra, textvariable=self._var_pesquisa, width=28)
        entrada.pack(side="left", padx=(4, 12))
        entrada.bind("<Return>", lambda _e: self._recarregar_existencias())
        self._var_estado_lote = self._combo_filtro(
            barra, "Estado:", ESTADOS_LOTE, TODOS, self._recarregar_existencias
        )
        ttk.Button(barra, text="Filtrar", command=self._recarregar_existencias).pack(side="left")

        colunas = (
            ("lote", "Lote", 150, "w"),
            ("produto", "Produto", 210, "w"),
            ("estado", "Estado", 85, "center"),
            ("validade", "Validade", 90, "center"),
            ("dias", "Dias p/ validade", 110, "e"),
            ("recebida", "Recebida", 85, "e"),
            ("vendida", "Vendida", 85, "e"),
            ("disponivel", "Disponível", 90, "e"),
            ("unidade", "Un.", 45, "center"),
            ("receita", "Receita (€)", 95, "e"),
        )
        frame, self._tab_existencias = criar_treeview_com_scroll(aba, colunas, altura=16)
        frame.pack(fill="both", expand=True)
        ttk.Label(
            aba,
            text="Os dados oficiais não indicam a quantidade entregue a cada loja: nesses lotes, "
            "a quantidade disponível é a que resta em toda a rede.",
            foreground=COR_TEXTO_SUAVE,
        ).pack(anchor="w", pady=(6, 0))

    @protegido("Consultar Existências")
    def _recarregar_existencias(self) -> None:
        linhas = []
        for l in self.logica.listar_existencias(
            self._var_pesquisa.get(), self._var_estado_lote.get()
        ):
            if l["estado_lote"] == "Recolhido":
                cor = "erro"
            elif l["dias_ate_validade"] < 7:
                cor = "aviso"
            else:
                cor = ""
            valores = (
                l["codigo_lote"], l["nome_produto"], l["estado_lote"],
                formatar_valor(l["data_validade"]), l["dias_ate_validade"],
                formatar_valor(l["quantidade_recebida_loja"]),
                formatar_valor(l["quantidade_vendida_loja"]),
                formatar_valor(l["quantidade_disponivel"]), l["unidade"],
                formatar_valor(l["receita_loja"], casas_decimais=2),
            )
            linhas.append((valores, cor))
        preencher_treeview(self._tab_existencias, linhas)

    # ------------------------------------------------------------------
    # 2. Receções (RF03, RF06)
    # ------------------------------------------------------------------
    def _construir_rececao(self, aba: ttk.Frame) -> None:
        self._rec, widgets = self._formulario(
            aba,
            "Receção de um lote na loja",
            (
                ("lote", "Lote*:", ()),
                ("data_hora", "Data/hora (AAAA-MM-DDTHH:MM:SS)*:", None),
                ("quantidade", "Quantidade recebida*:", None),
                ("temperatura", "Temperatura (°C):", None),
                ("localizacao", "Localização (vazio = nome da loja):", None),
                ("latitude", "Latitude:", None),
                ("longitude", "Longitude:", None),
                ("tipo_documento", "Tipo de documento:", ("",) + TIPOS_DOCUMENTO),
                ("referencia_documento", "Referência do documento:", None),
                ("observacoes", "Observações:", None),
            ),
        )
        self._rec["data_hora"].set(_agora())
        self._cb_rec = widgets["lote"]
        self._cb_rec.bind("<<ComboboxSelected>>", lambda _e: self._mostrar_info_rececao())
        self._var_info_rec = tk.StringVar()
        ttk.Label(aba, textvariable=self._var_info_rec, foreground=COR_PRIMARIA).pack(
            anchor="w", pady=10
        )
        ttk.Button(
            aba, text="Registar Receção", style="Acao.TButton", command=self._registar_rececao
        ).pack(anchor="e")

    def _mostrar_info_rececao(self) -> None:
        lote = self._lotes_rececao.get(self._rec["lote"].get())
        self._var_info_rec.set(
            f"Produtor: {lote['nome_produtor']}  |  Validade: {lote['data_validade']}  |  "
            f"Temperatura: {lote['temp_min']} a {lote['temp_max']} °C  |  "
            f"Quantidade total do lote: {formatar_valor(lote['quantidade_inicial'])} {lote['unidade']}"
            if lote
            else "Selecione um lote."
        )

    @protegido("Registar Receção")
    def _registar_rececao(self) -> None:
        campos = {nome: var.get() for nome, var in self._rec.items()}
        lote = self._lotes_rececao.get(campos.pop("lote"))
        if lote is None:
            raise ErroValidacao("Selecione um lote.")
        self.logica.validar_rececao(lote, **campos)  # erros antes do pedido de confirmação
        avisos = self.logica.avisos_rececao(lote, campos["temperatura"])
        resumo = f"Receber {campos['quantidade']} {lote['unidade']} do lote {lote['codigo_lote']}?"
        if not self._confirmar("Registar Receção", resumo, avisos):
            return

        res = self.logica.registar_rececao(lote, **campos)
        for var in self._rec.values():
            var.set("")
        self._rec["data_hora"].set(_agora())
        self._atualizar_tudo()
        self._estado(f"Receção do lote {lote['codigo_lote']} registada.")
        messagebox.showinfo(
            "Receção Registada",
            f"Evento {res['id_evento']} selado no bloco {res['id_bloco']}.\n"
            f"Hash: {res['hash_actual']}",
        )

    # ------------------------------------------------------------------
    # 3. Vendas (RF03, RF06)
    # ------------------------------------------------------------------
    def _construir_venda(self, aba: ttk.Frame) -> None:
        self._ven, widgets = self._formulario(
            aba,
            "Venda ao consumidor",
            (
                ("lote", "Lote*:", ()),
                ("data_hora", "Data/hora (AAAA-MM-DDTHH:MM:SS)*:", None),
                ("quantidade", "Quantidade*:", None),
                ("preco_unitario", "Preço unitário (€)*:", None),
                ("tipo_documento", "Tipo de documento:", ("",) + TIPOS_DOCUMENTO),
                ("referencia_documento", "Referência do documento:", None),
                ("observacoes", "Observações:", None),
            ),
        )
        self._ven["data_hora"].set(_agora())
        self._cb_ven = widgets["lote"]
        self._var_info_ven = tk.StringVar()
        # O texto informativo é recalculado sempre que muda o lote, a quantidade ou o preço
        for nome in ("lote", "quantidade", "preco_unitario"):
            self._ven[nome].trace_add("write", lambda *_a: self._mostrar_info_venda())
        ttk.Label(aba, textvariable=self._var_info_ven, foreground=COR_PRIMARIA).pack(
            anchor="w", pady=10
        )
        ttk.Button(
            aba, text="Registar Venda", style="Acao.TButton", command=self._registar_venda
        ).pack(anchor="e")

    def _mostrar_info_venda(self) -> None:
        lote = self._lotes_venda.get(self._ven["lote"].get())
        if lote is None:
            self._var_info_ven.set("Selecione um lote.")
            return
        texto = (
            f"Estado: {lote['estado_lote']}  |  Validade: {lote['data_validade']}  |  "
            f"Disponível: {formatar_valor(lote['quantidade_disponivel'])} {lote['unidade']}"
        )
        try:
            total = self.logica.calcular_total(
                self._ven["quantidade"].get(), self._ven["preco_unitario"].get(), lote["unidade"]
            )
            texto += f"  |  Total: {total} €"
        except ErroValidacao:
            pass  # O gestor ainda está a escrever: mostra-se o total quando for válido
        self._var_info_ven.set(texto)

    @protegido("Registar Venda")
    def _registar_venda(self) -> None:
        campos = {nome: var.get() for nome, var in self._ven.items()}
        lote = self._lotes_venda.get(campos.pop("lote"))
        if lote is None:
            raise ErroValidacao("Selecione um lote.")
        self.logica.validar_venda(lote, **campos)  # erros antes do pedido de confirmação
        total = self.logica.calcular_total(
            campos["quantidade"], campos["preco_unitario"], lote["unidade"]
        )
        resumo = (
            f"Vender {campos['quantidade']} {lote['unidade']} do lote {lote['codigo_lote']} "
            f"por {total} €?"
        )
        if not self._confirmar("Registar Venda", resumo, self.logica.avisos_venda(lote)):
            return

        res = self.logica.registar_venda(lote, **campos)
        for var in self._ven.values():
            var.set("")
        self._ven["data_hora"].set(_agora())
        self._atualizar_tudo()
        self._estado(f"Venda do lote {lote['codigo_lote']} registada.")
        messagebox.showinfo(
            "Venda Registada",
            f"Venda {res['id_venda']} selada no bloco {res['id_bloco']}.\n"
            f"Restam {formatar_valor(res['quantidade_restante_lote'])} {lote['unidade']} no lote.",
        )

    # ------------------------------------------------------------------
    # 4. Alertas e notificações (RF08)
    # ------------------------------------------------------------------
    def _construir_alertas(self, aba: ttk.Frame) -> None:
        barra = ttk.Frame(aba)
        barra.pack(fill="x", pady=(0, 8))
        recarregar = self._recarregar_alertas
        self._f_prioridade = self._combo_filtro(
            barra, "Prioridade:", PRIORIDADES_ALERTA, TODOS, recarregar
        )
        self._f_nivel = self._combo_filtro(barra, "Nível:", NIVEIS_ALERTA, TODOS, recarregar)
        self._f_estado = self._combo_filtro(barra, "Estado:", ESTADOS_ALERTA, "Ativo", recarregar)
        self._f_tipo = self._combo_filtro(barra, "Tipo:", TIPOS_ALERTA, TODOS, recarregar)
        self._var_notificar = tk.BooleanVar(value=self.logica.sessao.notificar_alertas_alta)
        ttk.Checkbutton(
            barra, text="Notificar alertas de prioridade alta",
            variable=self._var_notificar, command=self._mudar_notificacoes,
        ).pack(side="right")

        colunas = (
            ("id", "N.º", 45, "center"),
            ("lote", "Lote", 150, "w"),
            ("tipo", "Tipo", 120, "w"),
            ("prioridade", "Prioridade", 80, "center"),
            ("nivel", "Nível", 90, "center"),
            ("estado", "Estado", 80, "center"),
            ("gerado", "Gerado em", 140, "center"),
            ("motivo", "Motivo", 640, "w"),
            ("resolvido_por", "Resolvido por", 170, "w"),
            ("resolvido_em", "Resolvido em", 140, "center"),
            ("nota", "Nota de resolução", 260, "w"),
        )
        frame, self._tab_alertas = criar_treeview_com_scroll(aba, colunas, altura=9)
        frame.pack(fill="both", expand=True)

        resolver = ttk.Frame(aba)
        resolver.pack(fill="x", pady=8)
        self._var_nota = tk.StringVar()
        ttk.Label(resolver, text="Nota de resolução:").pack(side="left")
        ttk.Button(
            resolver, text="Resolver Alerta Selecionado", style="Acao.TButton",
            command=self._resolver_alerta,
        ).pack(side="right")
        ttk.Entry(resolver, textvariable=self._var_nota).pack(
            side="left", fill="x", expand=True, padx=8
        )

        caixa = ttk.LabelFrame(aba, text="As minhas notificações", padding=6)
        caixa.pack(fill="both", expand=True)
        colunas_not = (
            ("id", "N.º", 45, "center"),
            ("lida", "Lida", 50, "center"),
            ("enviada", "Enviada em", 140, "center"),
            ("lote", "Lote", 150, "w"),
            ("tipo", "Tipo", 120, "w"),
            ("estado", "Alerta", 80, "center"),
            ("motivo", "Motivo", 640, "w"),
        )
        frame_not, self._tab_notificacoes = criar_treeview_com_scroll(caixa, colunas_not, altura=4)
        frame_not.pack(fill="both", expand=True)
        botoes = ttk.Frame(caixa)
        botoes.pack(fill="x", pady=(6, 0))
        ttk.Button(botoes, text="Marcar como Lida", command=self._marcar_lida).pack(side="left")
        ttk.Button(botoes, text="Marcar Todas", command=self._marcar_todas).pack(
            side="left", padx=8
        )

    @protegido("Consultar Alertas")
    def _recarregar_alertas(self) -> None:
        alertas = self.logica.listar_alertas(
            prioridade=self._f_prioridade.get(),
            nivel=self._f_nivel.get(),
            estado=self._f_estado.get(),
            tipo_alerta=self._f_tipo.get(),
        )
        preencher_treeview(
            self._tab_alertas,
            [
                (
                    (
                        a["id_alerta"], a["codigo_lote"], a["tipo_alerta"], a["prioridade"],
                        f"{a['nivel']} — {a['designacao_nivel']}", a["estado"],
                        formatar_valor(a["data_hora_geracao"]), a["motivo"],
                        formatar_valor(a["resolvido_por"]),
                        formatar_valor(a["data_hora_resolucao"]),
                        formatar_valor(a["nota_resolucao"]),
                    ),
                    "resolvido" if a["estado"] == "Resolvido" else CORES_PRIORIDADE[a["prioridade"]],
                )
                for a in alertas
            ],
        )

        notificacoes = self.logica.listar_notificacoes()
        preencher_treeview(
            self._tab_notificacoes,
            [
                (
                    (
                        n["id_notificacao"], formatar_valor(bool(n["lida"])),
                        formatar_valor(n["data_hora_envio"]), n["codigo_lote"],
                        n["tipo_alerta"], n["estado_alerta"], n["motivo"],
                    ),
                    "lida" if n["lida"] else "nao_lida",
                )
                for n in notificacoes
            ],
        )
        nao_lidas = sum(1 for n in notificacoes if not n["lida"])
        self._var_nao_lidas.set(f"Notificações não lidas: {nao_lidas}")

    @staticmethod
    def _id_selecionado(tabela: ttk.Treeview, mensagem: str) -> int:
        """O id está sempre na primeira coluna das tabelas de alertas e notificações."""
        selecao = tabela.selection()
        if not selecao:
            raise ErroValidacao(mensagem)
        return int(tabela.item(selecao[0], "values")[0])

    @protegido("Resolver Alerta")
    def _resolver_alerta(self) -> None:
        id_alerta = self._id_selecionado(self._tab_alertas, "Selecione um alerta na tabela.")
        self.logica.resolver_alerta(id_alerta, self._var_nota.get())
        self._var_nota.set("")
        self._recarregar_alertas()
        self._recarregar_estatisticas()
        self._estado(f"Alerta {id_alerta} resolvido.")

    @protegido("Preferência de Notificações")
    def _mudar_notificacoes(self) -> None:
        try:
            ativas = self.logica.definir_notificacoes(self._var_notificar.get())
            self._estado(f"Notificações {'ativadas' if ativas else 'desativadas'}.")
        finally:
            # Se a BD recusar, a caixa volta a mostrar o valor que lá está guardado
            self._var_notificar.set(self.logica.sessao.notificar_alertas_alta)

    @protegido("Marcar Notificação")
    def _marcar_lida(self) -> None:
        self.logica.marcar_notificacao_lida(
            self._id_selecionado(self._tab_notificacoes, "Selecione uma notificação na tabela.")
        )
        self._recarregar_alertas()

    @protegido("Marcar Notificações")
    def _marcar_todas(self) -> None:
        self.logica.marcar_notificacao_lida(None)
        self._recarregar_alertas()

    # ------------------------------------------------------------------
    # 5. Estatísticas (RF11)
    # ------------------------------------------------------------------
    def _construir_estatisticas(self, aba: ttk.Frame) -> None:
        self._var_loja = tk.StringVar()
        ttk.Label(aba, textvariable=self._var_loja, font=("Segoe UI", 11, "bold")).pack(anchor="w")

        quadro = ttk.Frame(aba)
        quadro.pack(fill="x", pady=12)
        self._indicadores: dict[str, tk.StringVar] = {}
        for i, (coluna, rotulo) in enumerate(
            (
                ("total_lotes_recebidos", "Lotes recebidos"),
                ("lotes_disponiveis", "Lotes disponíveis"),
                ("lotes_validade_7_dias", "Validade < 7 dias"),
                ("lotes_recolhidos", "Lotes recolhidos"),
                ("total_vendas", "N.º de vendas"),
                ("receita_total", "Receita total (€)"),
                ("alertas_ativos_loja", "Alertas ativos"),
                ("alertas_nivel_3_4_loja", "Alertas de nível 3 e 4"),
            )
        ):
            quadro.columnconfigure(i % 4, weight=1, uniform="indicadores")
            cartao = tk.Frame(quadro, bg="white", padx=14, pady=8)
            cartao.grid(row=i // 4, column=i % 4, sticky="ew", padx=4, pady=4)
            var = tk.StringVar(value="—")
            tk.Label(cartao, text=rotulo, bg="white", fg=COR_TEXTO_SUAVE, font=("Segoe UI", 9)).pack(
                anchor="w"
            )
            tk.Label(cartao, textvariable=var, bg="white", font=("Segoe UI", 16, "bold")).pack(
                anchor="w"
            )
            self._indicadores[coluna] = var

        ttk.Label(aba, text="Receita por lote nesta loja (€)", font=("Segoe UI", 10, "bold")).pack(
            anchor="w"
        )
        self._grafico = tk.Canvas(aba, bg="white", highlightthickness=0)
        self._grafico.pack(fill="both", expand=True, pady=(6, 0))
        self._receitas: list[tuple[str, Any]] = []
        self._grafico.bind("<Configure>", lambda _e: self._desenhar_grafico())

    @protegido("Consultar Estatísticas")
    def _recarregar_estatisticas(self) -> None:
        est = self.logica.obter_estatisticas()
        self._var_loja.set(
            f"{est['codigo_loja']} — {est['nome_loja']} ({est['cidade']}) · "
            f"Responsável: {est['responsavel']}"
        )
        for coluna, var in self._indicadores.items():
            casas = 2 if coluna == "receita_total" else None
            var.set(formatar_valor(est[coluna], casas_decimais=casas))
        self._receitas = self.logica.receita_por_lote()
        self._desenhar_grafico()

    def _desenhar_grafico(self) -> None:
        """Barras horizontais: o comprimento é proporcional à receita do lote."""
        tela = self._grafico
        tela.delete("all")
        if not self._receitas:
            tela.create_text(16, 16, anchor="nw", text="Ainda não há vendas nesta loja.")
            return
        margem_esq, margem_dir = 170, 100
        largura_util = max(tela.winfo_width() - margem_esq - margem_dir, 50)
        altura_linha = min(tela.winfo_height() / len(self._receitas), 34)
        espessura = min(altura_linha * 0.6, 18)
        maximo = float(self._receitas[0][1])
        for i, (lote, receita) in enumerate(self._receitas):
            y = altura_linha * (i + 0.5)
            x_fim = margem_esq + largura_util * float(receita) / maximo
            tela.create_text(margem_esq - 10, y, anchor="e", text=lote, font=("Segoe UI", 9))
            tela.create_rectangle(
                margem_esq, y - espessura / 2, x_fim, y + espessura / 2, fill=COR_BARRAS, width=0
            )
            tela.create_text(
                x_fim + 8, y, anchor="w", text=formatar_valor(receita, casas_decimais=2),
                font=("Segoe UI", 9),
            )
