"""Interface gráfica Tkinter da Aplicação C — Consumidor e Auditoria (RNF07).

Este módulo nunca importa a camada de dados nem contém SQL: tudo passa pela
LogicaConsumidor ou pela LogicaAdmin. O decorador @protegido mostra ao utilizador
as mensagens de erro.
"""

from __future__ import annotations

import tkinter as tk
from datetime import datetime
from tkinter import messagebox, ttk
from typing import Any

from app_c_consumidor_auditoria.ledger import VALIDA
from app_c_consumidor_auditoria.logica import (
    AMBITOS_VALIDACAO,
    ESTADOS_UTILIZADOR,
    PERFIS_UTILIZADOR,
    RESULTADOS_VALIDACAO,
    ROTULOS_CAMPOS_FRAUDE,
    TODOS,
    LogicaAdmin,
    LogicaConsumidor,
)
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
from common.validacao import ErroValidacao

try:  # O gráfico usa matplotlib; sem ele, o resto da aplicação continua a funcionar
    from matplotlib.backends.backend_tkagg import FigureCanvasTkAgg
    from matplotlib.figure import Figure
except ImportError:  # pragma: no cover - depende da instalação
    FigureCanvasTkAgg = None  # type: ignore[assignment,misc]
    Figure = None  # type: ignore[assignment,misc]

COR_NIVEL_3 = "#E69F00"
COR_NIVEL_4 = "#B71C1C"
COR_VALIDA = "#1E7B34"
COR_INVALIDA = "#B71C1C"


def _hash_curto(valor: str | None) -> str:
    return "—" if not valor else f"{valor[:10]}…{valor[-6:]}"


def _texto_resultado(resultado: str) -> str:
    return {
        "Valida": "Cadeia válida",
        "CadeiaComprometida": "Cadeia comprometida",
        "EncadeamentoQuebrado": "Encadeamento quebrado",
        "EventoNaoSelado": "Evento não selado",
        "SemBlocos": "Sem blocos",
    }.get(resultado, resultado)


def _combo_filtro(barra: ttk.Frame, texto: str, valores: tuple, ao_mudar: Any) -> tk.StringVar:
    """Combobox de filtro com a opção 'Todos'; devolve a variável associada."""
    var = tk.StringVar(value=TODOS)
    ttk.Label(barra, text=texto).pack(side="left")
    opcoes = (TODOS,) + tuple(str(v) for v in valores)
    combo = ttk.Combobox(
        barra, textvariable=var, values=opcoes, state="readonly",
        width=max(len(o) for o in opcoes) + 1,
    )
    combo.pack(side="left", padx=(4, 12))
    combo.bind("<<ComboboxSelected>>", lambda _e: ao_mudar())
    return var


def _id_selecionado(tabela: ttk.Treeview, mensagem: str) -> str:
    """Identificador da linha selecionada (o iid de cada linha é o id do registo)."""
    selecao = tabela.selection()
    if not selecao:
        raise ErroValidacao(mensagem)
    return selecao[0]


class PainelRastreabilidade(ttk.Frame):
    """RF09: pesquisa de um lote e a sua cadeia, origem, empresas e certificações."""

    def __init__(self, pai: tk.Widget, app: "AplicacaoC") -> None:
        super().__init__(pai)
        self.app = app
        self.logica = app.logica
        self._ficha: dict[str, Any] | None = None
        self._construir()

    def _construir(self) -> None:
        barra = ttk.Frame(self)
        barra.pack(fill="x", pady=(0, 6))
        ttk.Label(barra, text="Código do lote, EAN ou nome do produto:").pack(side="left")
        self._var_pesquisa = tk.StringVar()
        entrada = ttk.Entry(barra, textvariable=self._var_pesquisa, width=32)
        entrada.pack(side="left", padx=(6, 8))
        entrada.bind("<Return>", lambda _e: self.pesquisar())
        ttk.Button(barra, text="Pesquisar", style="Acao.TButton", command=self.pesquisar).pack(
            side="left"
        )
        ttk.Button(barra, text="Ver todos", command=self._ver_todos).pack(side="left", padx=6)

        colunas = (
            ("lote", "Lote", 140, "w"),
            ("produto", "Produto", 240, "w"),
            ("ean", "EAN", 115, "center"),
            ("produtor", "Produtor", 210, "w"),
            ("pais", "Origem", 60, "center"),
            ("producao", "Produção", 90, "center"),
            ("validade", "Validade", 90, "center"),
            ("estado", "Estado", 90, "center"),
            ("blocos", "Blocos", 60, "e"),
        )
        frame, self.tab_lotes = criar_treeview_com_scroll(self, colunas, altura=5)
        frame.pack(fill="x")
        self.tab_lotes.bind("<<TreeviewSelect>>", lambda _e: self._abrir_selecionado())

        self._var_ficha = tk.StringVar(value="Pesquise e selecione um lote para ver a sua cadeia.")
        tk.Label(
            self, textvariable=self._var_ficha, bg=COR_FUNDO, fg=COR_PRIMARIA,
            justify="left", anchor="w", font=("Segoe UI", 9, "bold"), wraplength=1100,
        ).pack(fill="x", pady=(8, 4))

        self.sub_abas = ttk.Notebook(self)
        self.sub_abas.pack(fill="both", expand=True)
        for titulo, construir in (
            ("Linha cronológica", self._construir_cronologia),
            ("Empresas e certificações", self._construir_empresas),
            ("Integridade da cadeia (BookLedger)", self._construir_integridade),
        ):
            aba = ttk.Frame(self.sub_abas, padding=6)
            self.sub_abas.add(aba, text=titulo)
            construir(aba)

    # ------------------------------------------------------------------
    def _construir_cronologia(self, aba: ttk.Frame) -> None:
        colunas = (
            ("ordem", "Ordem", 55, "e"),
            ("data", "Data/hora", 150, "center"),
            ("tipo", "Evento", 120, "w"),
            ("entidade", "Empresa responsável", 210, "w"),
            ("tipo_ent", "Tipo", 115, "w"),
            ("pais", "País", 45, "center"),
            ("local", "Localização", 230, "w"),
            ("temp", "Temp. (°C)", 90, "e"),
            ("trajeto", "Origem → destino", 200, "w"),
            ("qtd", "Quantidade", 80, "e"),
            ("docs", "Documentos", 200, "w"),
            ("bloco", "Bloco", 60, "e"),
            ("notas", "Correção / observações", 300, "w"),
        )
        frame, self.tab_cronologia = criar_treeview_com_scroll(aba, colunas, altura=10)
        frame.pack(fill="both", expand=True)
        self.tab_cronologia.tag_configure("correcao", background="#EDE7F6", foreground="#4527A0")
        ttk.Label(
            aba,
            text="Linhas a amarelo: temperatura fora do intervalo do produto. "
            "Linhas a roxo: correções (o registo errado e a correção ficam ambos visíveis).",
            foreground=COR_TEXTO_SUAVE,
        ).pack(anchor="w", pady=(4, 0))

    def _construir_empresas(self, aba: ttk.Frame) -> None:
        ttk.Label(aba, text="Empresas que intervieram na cadeia", font=("Segoe UI", 9, "bold")).pack(
            anchor="w"
        )
        colunas = (
            ("gln", "GLN", 115, "center"),
            ("nome", "Empresa", 230, "w"),
            ("tipo", "Tipo", 110, "w"),
            ("pais", "País", 45, "center"),
            ("cidade", "Cidade", 120, "w"),
            ("eventos", "Eventos", 65, "e"),
            ("primeira", "Primeira intervenção", 135, "center"),
            ("ultima", "Última intervenção", 135, "center"),
            ("papel", "Papel", 90, "w"),
        )
        frame, self.tab_empresas = criar_treeview_com_scroll(aba, colunas, altura=6)
        frame.pack(fill="both", expand=True)
        ttk.Label(aba, text="Certificações", font=("Segoe UI", 9, "bold")).pack(anchor="w", pady=(8, 0))
        colunas = (
            ("empresa", "Empresa", 230, "w"),
            ("cert", "Certificação", 170, "w"),
            ("organismo", "Organismo", 170, "w"),
            ("numero", "Número", 140, "w"),
            ("emissao", "Emissão", 90, "center"),
            ("validade", "Validade", 90, "center"),
            ("valida", "Válida hoje", 80, "center"),
        )
        frame, self.tab_certificacoes = criar_treeview_com_scroll(aba, colunas, altura=5)
        frame.pack(fill="both", expand=True)

    def _construir_integridade(self, aba: ttk.Frame) -> None:
        topo = ttk.Frame(aba)
        topo.pack(fill="x")
        ttk.Button(
            topo, text="Verificar integridade da cadeia", style="Acao.TButton",
            command=self.verificar,
        ).pack(side="left")
        self._var_resultado = tk.StringVar(value="Ainda não verificada.")
        self._lbl_resultado = tk.Label(
            topo, textvariable=self._var_resultado, bg=COR_FUNDO, fg=COR_TEXTO_SUAVE,
            font=("Segoe UI", 11, "bold"), justify="left", anchor="w",
        )
        self._lbl_resultado.pack(side="left", padx=14)
        self._var_detalhe = tk.StringVar()
        tk.Label(
            aba, textvariable=self._var_detalhe, bg=COR_FUNDO, fg=COR_TEXTO_SUAVE,
            justify="left", anchor="w", wraplength=1100,
        ).pack(fill="x", pady=(6, 6))
        colunas = (
            ("n", "N.º", 45, "e"),
            ("bloco", "Bloco", 60, "e"),
            ("evento", "Evento", 65, "e"),
            ("ordem", "Ordem", 55, "e"),
            ("tipo", "Tipo", 120, "w"),
            ("anterior", "hash_anterior", 170, "w"),
            ("actual", "hash_actual (guardado)", 185, "w"),
            ("recalculado", "Hash recalculado (Python)", 200, "w"),
            ("estado", "Estado do bloco", 170, "w"),
        )
        frame, self.tab_blocos = criar_treeview_com_scroll(aba, colunas, altura=9)
        frame.pack(fill="both", expand=True)
        ttk.Label(
            aba,
            text="A validação é feita na base de dados (e fica registada na auditoria) e repetida "
            "aqui em Python a partir dos dados de cada bloco, sem usar o hash calculado pelo servidor.",
            foreground=COR_TEXTO_SUAVE,
        ).pack(anchor="w", pady=(4, 0))

    # ------------------------------------------------------------------
    @protegido("Pesquisar Lotes")
    def pesquisar(self) -> None:
        lotes = self.logica.pesquisar_lotes(self._var_pesquisa.get())
        self.tab_lotes.delete(*self.tab_lotes.get_children())
        for l in lotes:
            tag = "erro" if l["estado"] == "Recolhido" else ""
            self.tab_lotes.insert(
                "", "end", iid=str(l["id_lote"]), tags=(tag,) if tag else (),
                values=(
                    l["codigo_lote"], l["nome_produto"], l["codigo_ean"], l["nome_produtor"],
                    l["pais_origem"], formatar_valor(l["data_producao"]),
                    formatar_valor(l["data_validade"]), l["estado"], l["total_blocos"],
                ),
            )
        self.app.estado(f"{len(lotes)} lote(s) encontrado(s).")
        if len(lotes) == 1:  # um só resultado (pesquisa por código): abre-o logo
            self.tab_lotes.selection_set(str(lotes[0]["id_lote"]))
        elif not lotes:
            self._limpar_ficha("Nenhum lote corresponde à pesquisa.")

    def _ver_todos(self) -> None:
        self._var_pesquisa.set("")
        self.pesquisar()

    def _limpar_ficha(self, texto: str) -> None:
        self._ficha = None
        self._var_ficha.set(texto)
        for tabela in (self.tab_cronologia, self.tab_empresas, self.tab_certificacoes, self.tab_blocos):
            tabela.delete(*tabela.get_children())
        self._mostrar_resultado("Ainda não verificada.", COR_TEXTO_SUAVE, "")

    def _abrir_selecionado(self) -> None:
        selecao = self.tab_lotes.selection()
        if selecao:
            self.abrir_lote(int(selecao[0]))

    @protegido("Rastreabilidade do Lote")
    def abrir_lote(self, id_lote: int) -> None:
        ficha = self.logica.obter_ficha_lote(id_lote)
        self._ficha = ficha
        lote, origem = ficha["lote"], ficha["origem"]
        primeiro = (
            f"{origem['evento']} em {origem['local']} ({formatar_valor(origem['data_hora'])})"
            if origem["evento"] else "—"
        )
        self._var_ficha.set(
            f"{lote['codigo_lote']} · {lote['nome_produto']} (EAN {lote['codigo_ean']}, "
            f"{lote['categoria']}) · Estado: {lote['estado']}\n"
            f"Origem: {origem['pais']} — produtor {origem['produtor']} (GLN {origem['gln_produtor']})"
            f" · Primeiro registo: {primeiro}\n"
            f"Produção {formatar_valor(lote['data_producao'])} · Validade "
            f"{formatar_valor(lote['data_validade'])} · Quantidade {formatar_valor(lote['quantidade_inicial'])} "
            f"{lote['unidade']} · Conservação: {lote['conservacao']} "
            f"({formatar_valor(lote['temp_min'])} a {formatar_valor(lote['temp_max'])} °C)"
        )

        self.tab_cronologia.delete(*self.tab_cronologia.get_children())
        for e in ficha["cronologia"]:
            if e["tipo_evento"] == "Correcao":
                tag = "correcao"
            elif self.logica.temperatura_fora_intervalo(e, lote):
                tag = "aviso"
            else:
                tag = ""
            trajeto = (
                f"{e['origem'] or '?'} → {e['destino'] or '?'}"
                if e["origem"] or e["destino"] else ""
            )
            quantidade = e["quantidade_vendida"] or e["quantidade_recebida_loja"]
            if e["tipo_evento"] == "Correcao":
                notas = f"Corrige o evento #{e['id_evento_corrigido']}: {e['motivo_correcao']}"
            else:
                notas = e["observacoes"] or ""
            # O iid da linha é o id do evento, para se poder assinalar onde a cadeia falha
            self.tab_cronologia.insert(
                "", "end", iid=str(e["id_evento"]), tags=(tag,) if tag else (),
                values=(
                    e["ordem_lote"], formatar_valor(e["data_hora"]), e["tipo_evento"],
                    e["nome_entidade"], e["tipo_entidade"], e["pais_entidade"],
                    formatar_valor(e["localizacao"]), formatar_valor(e["temperatura"]),
                    trajeto, formatar_valor(quantidade, vazio=""),
                    formatar_valor(e["documentos_resumo"], vazio=""),
                    formatar_valor(e["id_bloco"]), notas,
                ),
            )

        preencher_treeview(
            self.tab_empresas,
            [
                (
                    (
                        emp["gln"], emp["nome"], emp["tipo"], emp["pais"], emp["cidade"],
                        emp["num_eventos"], formatar_valor(emp["primeira"]),
                        formatar_valor(emp["ultima"]),
                        "Produtor" if emp["produtor"] else "Interveniente",
                    ),
                    "",
                )
                for emp in ficha["empresas"]
            ],
        )
        preencher_treeview(
            self.tab_certificacoes,
            [
                (
                    (
                        c["nome_empresa"], c["nome_certificacao"], c["organismo"], c["numero"],
                        formatar_valor(c["data_emissao"]), formatar_valor(c["data_validade"]),
                        formatar_valor(bool(c["valida_hoje"])),
                    ),
                    "" if c["valida_hoje"] else "aviso",
                )
                for c in ficha["certificacoes"]
            ],
        )
        self.tab_blocos.delete(*self.tab_blocos.get_children())
        self._mostrar_resultado("Ainda não verificada.", COR_TEXTO_SUAVE, "")
        self.app.estado(
            f"Lote {lote['codigo_lote']}: {len(ficha['cronologia'])} evento(s), "
            f"{len(ficha['empresas'])} empresa(s), {len(ficha['certificacoes'])} certificação(ões)."
        )

    def _mostrar_resultado(self, texto: str, cor: str, detalhe: str) -> None:
        self._var_resultado.set(texto)
        self._lbl_resultado.configure(fg=cor)
        self._var_detalhe.set(detalhe)

    @protegido("Verificar Integridade")
    def verificar(self) -> None:
        if self._ficha is None:
            raise ErroValidacao("Selecione primeiro um lote.")
        lote = self._ficha["lote"]
        res = self.logica.verificar_integridade(int(lote["id_lote"]))
        self.mostrar_verificacao(res)
        self.sub_abas.select(2)
        self.app.estado(
            f"Cadeia do lote {lote['codigo_lote']} verificada: {_texto_resultado(res['servidor']['resultado'])}."
        )

    def mostrar_verificacao(self, res: dict[str, Any]) -> None:
        """Mostra o resultado do servidor e o da verificação em Python, bloco a bloco."""
        servidor, cliente = res["servidor"], res["cliente"]
        valida = servidor["resultado"] == VALIDA and cliente.resultado == VALIDA
        texto = (
            f"Servidor: {_texto_resultado(servidor['resultado'])}  ·  "
            f"Python: {_texto_resultado(cliente.resultado)}"
        )
        if not res["concordam"]:
            texto += "  ·  ATENÇÃO: os resultados não coincidem"
        detalhe = f"Servidor: {servidor['detalhe']}\nPython: {cliente.detalhe}"
        if servidor["id_validacao"] is not None:
            detalhe += f"\nRegistado na auditoria com o n.º {servidor['id_validacao']}."
        self._mostrar_resultado(texto, COR_VALIDA if valida else COR_INVALIDA, detalhe)

        self.tab_blocos.delete(*self.tab_blocos.get_children())
        for n, b in enumerate(cliente.blocos, start=1):
            self.tab_blocos.insert(
                "", "end", tags=("ok" if b.estado == VALIDA else "erro",),
                values=(
                    n, formatar_valor(b.id_bloco), b.id_evento, b.ordem_lote, b.tipo_evento,
                    _hash_curto(b.hash_anterior), _hash_curto(b.hash_actual),
                    _hash_curto(b.hash_recalculado), _texto_resultado(b.estado),
                ),
            )
        # Assinala na linha cronológica o evento onde a cadeia falhou
        iid_falha = str(cliente.id_evento_falha)
        if cliente.id_evento_falha is not None and self.tab_cronologia.exists(iid_falha):
            self.tab_cronologia.item(iid_falha, tags=("erro",))
            self.tab_cronologia.see(iid_falha)


class AplicacaoC:
    """Janela principal: um separador para o Consumidor; seis para o Administrador."""

    def __init__(self, raiz: tk.Tk, logica: LogicaConsumidor) -> None:
        self.raiz = raiz
        self.logica = logica
        self._var_estado = tk.StringVar(value="Pronto.")
        # Fica True quando o utilizador termina a sessão (o arranque volta ao login)
        self.terminou_sessao = False

        perfil = "Administrador" if logica.administrador else "Consumidor"
        raiz.title(f"BookLedger — Aplicação C (Consumidor e Auditoria) · {perfil}")
        raiz.configure(background=COR_FUNDO)
        raiz.minsize(1150, 680)
        centrar_janela(raiz, 1240, 780)

        self._construir_cabecalho(perfil)
        ttk.Label(raiz, textvariable=self._var_estado, style="Status.TLabel", padding=(12, 4)).pack(
            side="bottom", fill="x"
        )
        self.abas = ttk.Notebook(raiz)
        self.abas.pack(fill="both", expand=True, padx=10, pady=8)

        self.rastreabilidade = PainelRastreabilidade(self.abas, self)
        self.rastreabilidade.configure(padding=10)
        self.abas.add(self.rastreabilidade, text="1. Rastreabilidade")

        if isinstance(logica, LogicaAdmin):
            self.admin: LogicaAdmin = logica
            for titulo, construir in (
                ("2. Validação de Cadeias", self._construir_validacao),
                ("3. Auditoria", self._construir_auditoria),
                ("4. Estatísticas Globais", self._construir_estatisticas),
                ("5. Utilizadores", self._construir_utilizadores),
                ("6. Demonstração de Fraude", self._construir_fraude),
            ):
                aba = ttk.Frame(self.abas, padding=10)
                self.abas.add(aba, text=titulo)
                construir(aba)
            raiz.protocol("WM_DELETE_WINDOW", self._fechar)

        self._arrancar()

    # ------------------------------------------------------------------
    # Estrutura comum
    # ------------------------------------------------------------------
    def _construir_cabecalho(self, perfil: str) -> None:
        sessao = self.logica.sessao
        cab = tk.Frame(self.raiz, bg=COR_PRIMARIA, padx=16, pady=10)
        cab.pack(fill="x")
        ttk.Button(cab, text="Terminar Sessão", command=self._terminar_sessao).pack(side="right")
        if self.logica.administrador:
            ttk.Button(cab, text="Atualizar Tudo", command=self._atualizar_tudo).pack(
                side="right", padx=(0, 8)
            )
        ttk.Label(
            cab, text="BookLedger — Aplicação C · Consumidor e Auditoria", style="Titulo.TLabel"
        ).pack(anchor="w")
        ttk.Label(
            cab, text=f"{perfil}: {sessao.nome} ({sessao.username})", style="Subtitulo.TLabel"
        ).pack(anchor="w")

    def _terminar_sessao(self) -> None:
        """Fecha a janela como ao sair, mas pede ao arranque para voltar ao login."""
        if not confirmar_terminar_sessao(self.raiz):
            return
        self.terminou_sessao = True
        if self.logica.administrador:
            self._fechar()  # propõe repor uma fraude pendente antes de sair
        else:
            self.raiz.destroy()
        try:
            if self.raiz.winfo_exists():
                self.terminou_sessao = False  # o fecho foi cancelado: a sessão continua
        except tk.TclError:
            pass

    def estado(self, texto: str) -> None:
        self._var_estado.set(f"{datetime.now():%H:%M:%S} — {texto}")

    @protegido("Arranque da Aplicação C")
    def _arrancar(self) -> None:
        self.rastreabilidade.pesquisar()
        if self.logica.administrador:
            self._atualizar_tudo()
            self._avisar_fraude_pendente()

    @protegido("Atualização de Dados")
    def _atualizar_tudo(self) -> None:
        self._recarregar_estado_cadeias()
        self._recarregar_auditoria()
        self._recarregar_estatisticas()
        self._recarregar_utilizadores()
        self._recarregar_lotes_fraude()
        self.estado("Dados atualizados.")

    def _fechar(self) -> None:
        """Não deixa a base de dados adulterada se a janela for fechada a meio da demonstração."""
        if self.admin.fraude.pendente is not None:
            if messagebox.askyesno(
                "Demonstração de Fraude",
                "Há um evento adulterado que ainda não foi reposto.\n"
                "Repor o valor original antes de sair?\n\n"
                "Se responder Não, a alteração fica guardada e a aplicação volta a "
                "propor a reposição na próxima vez que for aberta.",
                icon="warning",
            ):
                self._repor_fraude()
                if self.admin.fraude.pendente is not None:
                    return  # a reposição falhou: a janela fica aberta
        self.admin.fraude.fechar()
        self.raiz.destroy()

    # ------------------------------------------------------------------
    # 2. Validação de cadeias (RF10)
    # ------------------------------------------------------------------
    def _construir_validacao(self, aba: ttk.Frame) -> None:
        barra = ttk.Frame(aba)
        barra.pack(fill="x", pady=(0, 8))
        ttk.Button(
            barra, text="Validar todas as cadeias", style="Acao.TButton", command=self._validar_todos
        ).pack(side="left")
        ttk.Button(barra, text="Validar lote selecionado", command=self._validar_selecionado).pack(
            side="left", padx=8
        )
        ttk.Button(barra, text="Ver cadeia do lote", command=self._ver_cadeia_selecionada).pack(
            side="left"
        )
        self._var_resumo_cadeias = tk.StringVar()
        ttk.Label(barra, textvariable=self._var_resumo_cadeias, font=("Segoe UI", 10, "bold")).pack(
            side="left", padx=16
        )
        colunas = (
            ("lote", "Lote", 140, "w"),
            ("produto", "Produto", 230, "w"),
            ("produtor", "Produtor", 220, "w"),
            ("estado_lote", "Estado do lote", 105, "center"),
            ("eventos", "Eventos", 65, "e"),
            ("blocos", "Blocos", 60, "e"),
            ("cadeia", "Estado da cadeia", 150, "w"),
            ("ultima", "Última validação", 150, "center"),
            ("ultimo", "Último resultado", 150, "w"),
            ("detalhe", "Detalhe", 420, "w"),
        )
        frame, self._tab_cadeias = criar_treeview_com_scroll(aba, colunas, altura=18)
        frame.pack(fill="both", expand=True)
        ttk.Label(
            aba,
            text="O estado da cadeia é calculado agora pela vista v_estado_cadeias (sem registo). "
            "Os botões de validação ficam registados na auditoria e geram um alerta crítico se "
            "a cadeia estiver comprometida.",
            foreground=COR_TEXTO_SUAVE,
        ).pack(anchor="w", pady=(6, 0))

    @protegido("Estado das Cadeias")
    def _recarregar_estado_cadeias(self) -> None:
        cadeias = self.admin.estado_cadeias()
        self._tab_cadeias.delete(*self._tab_cadeias.get_children())
        for c in cadeias:
            self._tab_cadeias.insert(
                "", "end", iid=str(c["id_lote"]),
                tags=("ok" if c["estado_cadeia"] == VALIDA else "erro",),
                values=(
                    c["codigo_lote"], c["nome_produto"], c["nome_produtor"], c["estado_lote"],
                    c["total_eventos"], c["total_blocos"], _texto_resultado(c["estado_cadeia"]),
                    formatar_valor(c["ultima_validacao_auditoria"]),
                    _texto_resultado(c["ultimo_resultado_auditoria"] or "—"), c["detalhe_validacao"],
                ),
            )
        validas = sum(1 for c in cadeias if c["estado_cadeia"] == VALIDA)
        self._var_resumo_cadeias.set(f"{validas} de {len(cadeias)} cadeias válidas")

    @protegido("Validar Todas as Cadeias")
    def _validar_todos(self) -> None:
        res = self.admin.validar_todos()
        self._recarregar_estado_cadeias()
        self._recarregar_auditoria()
        self._recarregar_estatisticas()
        total = len(res["linhas"])
        texto = f"{res['validas']} de {total} cadeias válidas."
        if res["invalidas"]:
            texto += "\n\nCadeias com problemas:\n" + "\n".join(
                f"• {l['codigo_lote']}: {l['detalhe']}" for l in res["invalidas"]
            )
        self.estado(f"Validação global concluída: {res['validas']}/{total} cadeias válidas.")
        if res["invalidas"]:
            messagebox.showwarning("Validação de Todas as Cadeias", texto)
        else:
            messagebox.showinfo("Validação de Todas as Cadeias", texto)

    @protegido("Validar Lote")
    def _validar_selecionado(self) -> None:
        id_lote = int(_id_selecionado(self._tab_cadeias, "Selecione um lote na tabela."))
        res = self.admin.verificar_integridade(id_lote)
        self._recarregar_estado_cadeias()
        self._recarregar_auditoria()
        servidor, cliente = res["servidor"], res["cliente"]
        texto = (
            f"Lote {servidor['codigo_lote']}\n\nServidor: {servidor['detalhe']}\n"
            f"Python: {cliente.detalhe}\n\nRegisto de auditoria n.º {servidor['id_validacao']}."
        )
        self.estado(f"Lote {servidor['codigo_lote']} validado: {_texto_resultado(servidor['resultado'])}.")
        if servidor["resultado"] == VALIDA and cliente.valida:
            messagebox.showinfo("Validação do Lote", texto)
        else:
            messagebox.showwarning("Validação do Lote", texto)

    @protegido("Ver Cadeia")
    def _ver_cadeia_selecionada(self) -> None:
        id_lote = int(_id_selecionado(self._tab_cadeias, "Selecione um lote na tabela."))
        self.rastreabilidade.abrir_lote(id_lote)
        self.abas.select(0)

    # ------------------------------------------------------------------
    # 3. Auditoria (RF10)
    # ------------------------------------------------------------------
    def _construir_auditoria(self, aba: ttk.Frame) -> None:
        barra = ttk.Frame(aba)
        barra.pack(fill="x", pady=(0, 8))
        ttk.Label(barra, text="Lote:").pack(side="left")
        self._var_aud_lote = tk.StringVar()
        entrada = ttk.Entry(barra, textvariable=self._var_aud_lote, width=20)
        entrada.pack(side="left", padx=(4, 12))
        entrada.bind("<Return>", lambda _e: self._recarregar_auditoria())
        self._var_aud_resultado = _combo_filtro(
            barra, "Resultado:", RESULTADOS_VALIDACAO, self._recarregar_auditoria
        )
        self._var_aud_ambito = _combo_filtro(
            barra, "Âmbito:", AMBITOS_VALIDACAO, self._recarregar_auditoria
        )
        ttk.Button(barra, text="Filtrar", command=self._recarregar_auditoria).pack(side="left")
        self._var_aud_total = tk.StringVar()
        ttk.Label(barra, textvariable=self._var_aud_total).pack(side="left", padx=12)
        colunas = (
            ("id", "N.º", 60, "e"),
            ("data", "Data/hora", 135, "center"),
            ("utilizador", "Utilizador", 170, "w"),
            ("login", "Login BD", 120, "w"),
            ("lote", "Lote", 140, "w"),
            ("ambito", "Âmbito", 65, "center"),
            ("resultado", "Resultado", 150, "w"),
            ("blocos", "Blocos", 60, "e"),
            ("falha", "Bloco da falha", 95, "e"),
            ("detalhe", "Detalhe", 460, "w"),
        )
        frame, self._tab_auditoria = criar_treeview_com_scroll(aba, colunas, altura=20)
        frame.pack(fill="both", expand=True)

    @protegido("Consultar Auditoria")
    def _recarregar_auditoria(self) -> None:
        registos = self.admin.listar_auditoria(
            self._var_aud_lote.get(), self._var_aud_resultado.get(), self._var_aud_ambito.get()
        )
        preencher_treeview(
            self._tab_auditoria,
            [
                (
                    (
                        r["id_validacao"], formatar_valor(r["data_hora"]),
                        f"{r['nome_utilizador']} ({r['username']})", r["login_bd"],
                        r["codigo_lote"], r["ambito"], _texto_resultado(r["resultado"]),
                        r["num_blocos"], formatar_valor(r["id_bloco_falha"]), r["detalhe"],
                    ),
                    "" if r["resultado"] == VALIDA else "erro",
                )
                for r in registos
            ],
        )
        self._var_aud_total.set(f"{len(registos)} registo(s) (mais recentes primeiro)")

    # ------------------------------------------------------------------
    # 4. Estatísticas globais (RF11, secção 12)
    # ------------------------------------------------------------------
    def _construir_estatisticas(self, aba: ttk.Frame) -> None:
        quadro = ttk.Frame(aba)
        quadro.pack(fill="x")
        self._indicadores: dict[str, tk.StringVar] = {}
        for i, (coluna, rotulo) in enumerate(
            (
                ("alertas_ativos_nivel_3_4", "Alertas nível 3 e 4 (ativos)"),
                ("alertas_total_nivel_3_4", "Alertas nível 3 e 4 (total)"),
                ("total_lotes", "Total de lotes"),
                ("lotes_validade_7_dias", "Lotes com validade < 7 dias"),
                ("lotes_em_transporte_48h", "Lotes em transporte > 48 h"),
                ("cadeias_validas", "Cadeias válidas"),
                ("cadeias_comprometidas", "Cadeias comprometidas"),
                ("lotes_recolhidos", "Lotes recolhidos"),
            )
        ):
            quadro.columnconfigure(i % 4, weight=1, uniform="indicadores")
            cartao = tk.Frame(quadro, bg="white", padx=12, pady=6)
            cartao.grid(row=i // 4, column=i % 4, sticky="ew", padx=4, pady=4)
            var = tk.StringVar(value="—")
            tk.Label(cartao, text=rotulo, bg="white", fg=COR_TEXTO_SUAVE, font=("Segoe UI", 9)).pack(
                anchor="w"
            )
            tk.Label(cartao, textvariable=var, bg="white", font=("Segoe UI", 15, "bold")).pack(anchor="w")
            self._indicadores[coluna] = var

        corpo = ttk.PanedWindow(aba, orient="horizontal")
        corpo.pack(fill="both", expand=True, pady=(8, 0))
        tabelas = ttk.Notebook(corpo)
        corpo.add(tabelas, weight=3)
        self._tab_novos_fornecedor = self._sub_tabela(
            tabelas, "Novos por fornecedor",
            (
                ("fornecedor", "Fornecedor (último mês)", 260, "w"),
                ("lotes", "Novos lotes", 95, "e"), ("paises", "País(es)", 120, "w"),
            ),
        )
        self._tab_novos_pais = self._sub_tabela(
            tabelas, "Novos por país",
            (
                ("pais", "País (último mês)", 140, "w"), ("lotes", "Novos lotes", 95, "e"),
                ("fornecedores", "Fornecedores", 420, "w"),
            ),
        )
        self._tab_transporte = self._sub_tabela(
            tabelas, "Em transporte",
            (
                ("lote", "Lote", 140, "w"), ("produto", "Produto", 170, "w"),
                ("inicio", "Início do transporte", 135, "center"),
                ("horas", "Horas", 70, "e"), ("mais48", "> 48 h", 60, "center"),
                ("local", "Última localização", 200, "w"),
            ),
        )
        self._tab_fornecedores = self._sub_tabela(
            tabelas, "Fornecedores",
            (
                ("nome", "Fornecedor", 210, "w"), ("tipo", "Tipo", 100, "w"),
                ("pais", "País", 45, "center"), ("lotes", "Lotes", 50, "e"),
                ("alertas", "Alertas", 60, "e"), ("certs", "Cert. válidas", 85, "e"),
                ("pontos", "Pontuação", 75, "e"), ("classe", "Classificação", 100, "w"),
            ),
        )
        self._tab_ultimos = self._sub_tabela(
            tabelas, "Últimos 5 lotes",
            (
                ("lote", "Lote", 140, "w"), ("produto", "Produto", 170, "w"),
                ("produtor", "Produtor", 180, "w"), ("registo", "Registo", 135, "center"),
                ("estado", "Estado", 85, "center"), ("blocos", "Blocos", 60, "e"),
            ),
        )

        grafico = ttk.LabelFrame(corpo, text="Evolução das quebras da cadeia de frio", padding=4)
        corpo.add(grafico, weight=2)
        if Figure is None:
            ttk.Label(
                grafico, text="Instale o matplotlib (pip install -r requirements.txt) para ver o gráfico."
            ).pack(padx=10, pady=10)
            self._figura = None
        else:
            self._figura = Figure(figsize=(5.2, 3.6), dpi=90)
            self._canvas_grafico = FigureCanvasTkAgg(self._figura, master=grafico)
            self._canvas_grafico.get_tk_widget().pack(fill="both", expand=True)

    @staticmethod
    def _sub_tabela(abas: ttk.Notebook, titulo: str, colunas: tuple) -> ttk.Treeview:
        aba = ttk.Frame(abas, padding=4)
        abas.add(aba, text=titulo)
        frame, tabela = criar_treeview_com_scroll(aba, colunas, altura=10)
        frame.pack(fill="both", expand=True)
        return tabela

    @protegido("Estatísticas Globais")
    def _recarregar_estatisticas(self) -> None:
        est = self.admin.obter_estatisticas()
        for coluna, var in self._indicadores.items():
            var.set(formatar_valor(est["globais"][coluna]))
        for tabela, chave in (
            (self._tab_novos_fornecedor, "novos_por_fornecedor"),
            (self._tab_novos_pais, "novos_por_pais"),
        ):
            preencher_treeview(tabela, [((g["nome"], g["lotes"], g["outros"]), "") for g in est[chave]])
        preencher_treeview(
            self._tab_transporte,
            [
                ((t["codigo_lote"], t["nome_produto"], formatar_valor(t["inicio_transporte"]),
                  formatar_valor(t["horas_em_transporte"]), formatar_valor(bool(t["mais_de_48h"])),
                  t["ultima_localizacao"]), "aviso" if t["mais_de_48h"] else "")
                for t in est["transporte"]
            ],
        )
        preencher_treeview(
            self._tab_fornecedores,
            [
                ((f["nome"], f["tipo_empresa"], f["pais"], f["total_lotes_produzidos"],
                  f["total_alertas"], f["certificacoes_validas"], f["pontuacao_conformidade"],
                  f["classificacao"]),
                 "erro" if f["classificacao"] in ("Crítico", "Atenção") else "")
                for f in est["fornecedores"]
            ],
        )
        preencher_treeview(
            self._tab_ultimos,
            [
                ((u["codigo_lote"], u["nome_produto"], u["nome_produtor"],
                  formatar_valor(u["data_registo"]), u["estado"], u["total_blocos"]), "")
                for u in est["ultimos_lotes"]
            ],
        )
        self._desenhar_grafico(est["quebras_frio"])

    def _desenhar_grafico(self, serie: list[dict[str, Any]]) -> None:
        """Barras empilhadas por mês: quebras de nível 3 (grave) e de nível 4 (crítico)."""
        if self._figura is None:
            return
        self._figura.clear()
        eixo = self._figura.add_subplot(111)
        if not serie:
            eixo.text(0.5, 0.5, "Sem quebras da cadeia de frio registadas.", ha="center", va="center")
            eixo.set_axis_off()
        else:
            meses = [s["ano_mes"] for s in serie]
            nivel_3 = [s["nivel_3"] for s in serie]
            nivel_4 = [s["nivel_4"] for s in serie]
            outros = [s["total"] - s["nivel_3"] - s["nivel_4"] for s in serie]
            eixo.bar(meses, nivel_3, color=COR_NIVEL_3, label="Nível 3 (grave)")
            eixo.bar(meses, nivel_4, bottom=nivel_3, color=COR_NIVEL_4, label="Nível 4 (crítico)")
            if any(outros):
                base = [a + b for a, b in zip(nivel_3, nivel_4)]
                eixo.bar(meses, outros, bottom=base, color="#7F8C8D", label="Outros níveis")
            for x, total in enumerate(s["total"] for s in serie):
                eixo.annotate(str(total), (x, total), ha="center", va="bottom", fontsize=8)
            eixo.set_ylabel("Quebras da cadeia de frio")
            eixo.set_xlabel("Mês")
            eixo.set_ylim(0, max(s["total"] for s in serie) * 1.2 + 0.5)
            eixo.yaxis.get_major_locator().set_params(integer=True)
            eixo.legend(fontsize=8, frameon=False)
            eixo.tick_params(axis="x", labelrotation=45, labelsize=8)
            for lado in ("top", "right"):
                eixo.spines[lado].set_visible(False)
        self._figura.tight_layout()
        self._canvas_grafico.draw()  # desenho imediato: nada fica agendado se a janela fechar

    # ------------------------------------------------------------------
    # 5. Utilizadores (RF12)
    # ------------------------------------------------------------------
    def _construir_utilizadores(self, aba: ttk.Frame) -> None:
        barra = ttk.Frame(aba)
        barra.pack(fill="x", pady=(0, 8))
        ttk.Label(barra, text="Pesquisar:").pack(side="left")
        self._var_uti_texto = tk.StringVar()
        entrada = ttk.Entry(barra, textvariable=self._var_uti_texto, width=20)
        entrada.pack(side="left", padx=(4, 12))
        entrada.bind("<Return>", lambda _e: self._recarregar_utilizadores())
        self._var_uti_perfil = _combo_filtro(
            barra, "Perfil:", PERFIS_UTILIZADOR, self._recarregar_utilizadores
        )
        self._var_uti_estado = _combo_filtro(
            barra, "Estado:", ESTADOS_UTILIZADOR, self._recarregar_utilizadores
        )
        ttk.Button(barra, text="Filtrar", command=self._recarregar_utilizadores).pack(side="left")

        corpo = ttk.Frame(aba)
        corpo.pack(fill="both", expand=True)
        corpo.columnconfigure(0, weight=3)
        corpo.columnconfigure(1, weight=2)
        corpo.rowconfigure(0, weight=1)
        colunas = (
            ("username", "Utilizador", 130, "w"),
            ("nome", "Nome", 170, "w"),
            ("perfil", "Perfil", 100, "w"),
            ("empresa", "Empresa / loja", 190, "w"),
            ("ativo", "Ativo", 50, "center"),
            ("notif", "Notificações", 85, "center"),
            ("acesso", "Último acesso", 135, "center"),
        )
        frame, self._tab_utilizadores = criar_treeview_com_scroll(corpo, colunas, altura=18)
        frame.grid(row=0, column=0, sticky="nsew", padx=(0, 10))
        self._tab_utilizadores.bind("<<TreeviewSelect>>", lambda _e: self._carregar_utilizador())

        form = ttk.LabelFrame(corpo, text="Dados do utilizador", padding=12)
        form.grid(row=0, column=1, sticky="nsew")
        form.columnconfigure(1, weight=1)
        self._uti: dict[str, tk.Variable] = {
            "username": tk.StringVar(), "nome": tk.StringVar(), "perfil": tk.StringVar(),
            "empresa": tk.StringVar(), "password": tk.StringVar(), "confirmacao": tk.StringVar(),
            "ativo": tk.BooleanVar(value=True), "notificar": tk.BooleanVar(value=True),
        }
        self._id_utilizador: int | None = None
        self._empresas_form: dict[str, int] = {}

        def linha(n: int, rotulo: str, widget: tk.Widget) -> None:
            ttk.Label(form, text=rotulo).grid(row=n, column=0, sticky="w", pady=4, padx=(0, 8))
            widget.grid(row=n, column=1, sticky="ew", pady=4)

        self._ent_username = ttk.Entry(form, textvariable=self._uti["username"])
        linha(0, "Utilizador*:", self._ent_username)
        linha(1, "Nome*:", ttk.Entry(form, textvariable=self._uti["nome"]))
        cb_perfil = ttk.Combobox(
            form, textvariable=self._uti["perfil"], values=PERFIS_UTILIZADOR, state="readonly"
        )
        cb_perfil.bind("<<ComboboxSelected>>", lambda _e: self._atualizar_empresas_form())
        linha(2, "Perfil*:", cb_perfil)
        self._cb_empresa = ttk.Combobox(form, textvariable=self._uti["empresa"], state="readonly")
        linha(3, "Empresa / loja:", self._cb_empresa)
        linha(4, "Palavra-passe:", ttk.Entry(form, textvariable=self._uti["password"], show="•"))
        linha(5, "Confirmar:", ttk.Entry(form, textvariable=self._uti["confirmacao"], show="•"))
        ttk.Checkbutton(form, text="Conta ativa", variable=self._uti["ativo"]).grid(
            row=6, column=1, sticky="w", pady=2
        )
        ttk.Checkbutton(
            form, text="Notificar alertas prioritários", variable=self._uti["notificar"]
        ).grid(row=7, column=1, sticky="w", pady=2)
        self._var_modo_uti = tk.StringVar()
        ttk.Label(form, textvariable=self._var_modo_uti, foreground=COR_TEXTO_SUAVE, wraplength=300).grid(
            row=8, column=0, columnspan=2, sticky="w", pady=(10, 6)
        )
        botoes = ttk.Frame(form)
        botoes.grid(row=9, column=0, columnspan=2, sticky="e")
        ttk.Button(botoes, text="Novo", command=self._novo_utilizador).pack(side="left")
        ttk.Button(botoes, text="Guardar", style="Acao.TButton", command=self._guardar_utilizador).pack(
            side="left", padx=(8, 0)
        )
        self._novo_utilizador()

    @protegido("Consultar Utilizadores")
    def _recarregar_utilizadores(self) -> None:
        utilizadores = self.admin.listar_utilizadores(
            self._var_uti_texto.get(), self._var_uti_perfil.get(), self._var_uti_estado.get()
        )
        self._utilizadores = {str(u["id_utilizador"]): u for u in utilizadores}
        self._tab_utilizadores.delete(*self._tab_utilizadores.get_children())
        for u in utilizadores:
            empresa = u["nome_empresa"] or ""
            if u["codigo_loja"]:
                empresa = f"{u['codigo_loja']} — {empresa}"
            self._tab_utilizadores.insert(
                "", "end", iid=str(u["id_utilizador"]), tags=("" if u["ativo"] else "resolvido",),
                values=(
                    u["username"], u["nome"], u["perfil"], empresa or "—",
                    formatar_valor(bool(u["ativo"])), formatar_valor(bool(u["notificar_alertas_alta"])),
                    formatar_valor(u["ultimo_acesso"]),
                ),
            )

    def _atualizar_empresas_form(self, id_empresa: int | None = None) -> None:
        """Mostra só as empresas compatíveis com o perfil escolhido."""
        empresas = self.admin.empresas_para_perfil(self._uti["perfil"].get())
        self._empresas_form = {
            (f"{e['codigo_loja']} — {e['nome']}" if e["codigo_loja"] else f"{e['nome']} ({e['tipo_empresa']})"):
            int(e["id_empresa"])
            for e in empresas
        }
        self._cb_empresa.configure(
            values=list(self._empresas_form), state="readonly" if empresas else "disabled"
        )
        rotulo = next((r for r, i in self._empresas_form.items() if i == id_empresa), "")
        self._uti["empresa"].set(rotulo)

    def _novo_utilizador(self) -> None:
        self._id_utilizador = None
        for nome in ("username", "nome", "password", "confirmacao"):
            self._uti[nome].set("")
        self._uti["perfil"].set("Consumidor")
        self._uti["ativo"].set(True)
        self._uti["notificar"].set(True)
        self._ent_username.configure(state="normal")
        self._atualizar_empresas_form()
        self._tab_utilizadores.selection_remove(self._tab_utilizadores.selection())
        self._var_modo_uti.set("Novo utilizador: a palavra-passe é obrigatória (mínimo 8 caracteres).")

    @protegido("Utilizador")
    def _carregar_utilizador(self) -> None:
        selecao = self._tab_utilizadores.selection()
        if not selecao:
            return
        u = self._utilizadores[selecao[0]]
        self._id_utilizador = int(u["id_utilizador"])
        self._uti["username"].set(u["username"])
        self._uti["nome"].set(u["nome"])
        self._uti["perfil"].set(u["perfil"])
        self._uti["ativo"].set(bool(u["ativo"]))
        self._uti["notificar"].set(bool(u["notificar_alertas_alta"]))
        self._uti["password"].set("")
        self._uti["confirmacao"].set("")
        self._ent_username.configure(state="disabled")
        self._atualizar_empresas_form(u["id_empresa"])
        self._var_modo_uti.set(
            f"A editar '{u['username']}'. Deixe a palavra-passe vazia para manter a atual."
        )

    @protegido("Guardar Utilizador")
    def _guardar_utilizador(self) -> None:
        campos = {
            "nome": self._uti["nome"].get(),
            "perfil": self._uti["perfil"].get(),
            "id_empresa": self._empresas_form.get(self._uti["empresa"].get()),
            "notificar_alertas_alta": bool(self._uti["notificar"].get()),
            "password": self._uti["password"].get(),
            "confirmacao": self._uti["confirmacao"].get(),
        }
        if self._id_utilizador is None:
            res = self.admin.criar_utilizador(username=self._uti["username"].get(), **campos)
            texto = f"Utilizador '{res['username']}' criado com o perfil {res['perfil']}."
        else:
            res = self.admin.atualizar_utilizador(
                id_utilizador=self._id_utilizador, ativo=bool(self._uti["ativo"].get()), **campos
            )
            texto = f"Utilizador '{res['username']}' atualizado."
        self._recarregar_utilizadores()
        self._novo_utilizador()
        self.estado(texto)
        messagebox.showinfo("Utilizadores", texto)

    # ------------------------------------------------------------------
    # 6. Demonstração de fraude (secção 9 e Teste 4)
    # ------------------------------------------------------------------
    def _construir_fraude(self, aba: ttk.Frame) -> None:
        ttk.Label(
            aba,
            text="Os privilégios impedem que os utilizadores das aplicações alterem a cadeia: "
            "nem o perfil Administrador pode alterar eventos ou blocos. Quem administra o servidor "
            "mantém, porém, todos os privilégios. Este ecrã simula essa fraude com a ligação "
            "[fraude] do config.ini (dono da base de dados): desativa o trigger de imutabilidade, "
            "altera um evento e volta a ativá-lo. A validação da cadeia deteta a alteração.",
            wraplength=1150, justify="left",
        ).pack(anchor="w", pady=(0, 8))

        form = ttk.LabelFrame(aba, text="Alteração direta de um evento", padding=12)
        form.pack(fill="x")
        form.columnconfigure(1, weight=1)
        self._var_fr_lote = tk.StringVar()
        self._var_fr_evento = tk.StringVar()
        self._var_fr_campo = tk.StringVar(value=ROTULOS_CAMPOS_FRAUDE["temperatura"])
        self._var_fr_atual = tk.StringVar(value="—")
        self._var_fr_novo = tk.StringVar()
        self._lotes_fraude: dict[str, int] = {}
        self._eventos_fraude: dict[str, dict[str, Any]] = {}

        self._cb_fr_lote = ttk.Combobox(form, textvariable=self._var_fr_lote, state="readonly")
        self._cb_fr_lote.bind("<<ComboboxSelected>>", lambda _e: self._carregar_eventos_fraude())
        self._cb_fr_evento = ttk.Combobox(form, textvariable=self._var_fr_evento, state="readonly")
        self._cb_fr_evento.bind("<<ComboboxSelected>>", lambda _e: self._mostrar_valor_atual())
        cb_campo = ttk.Combobox(
            form, textvariable=self._var_fr_campo,
            values=list(ROTULOS_CAMPOS_FRAUDE.values()), state="readonly",
        )
        cb_campo.bind("<<ComboboxSelected>>", lambda _e: self._mostrar_valor_atual())
        for n, (rotulo, widget) in enumerate(
            (
                ("Lote:", self._cb_fr_lote),
                ("Evento:", self._cb_fr_evento),
                ("Campo a alterar:", cb_campo),
                ("Valor atual:", ttk.Label(form, textvariable=self._var_fr_atual)),
                ("Novo valor (adulterado):", ttk.Entry(form, textvariable=self._var_fr_novo)),
            )
        ):
            ttk.Label(form, text=rotulo).grid(row=n, column=0, sticky="w", pady=4, padx=(0, 10))
            widget.grid(row=n, column=1, sticky="ew", pady=4)

        ligacao = ttk.Frame(aba)
        ligacao.pack(fill="x", pady=(8, 0))
        ttk.Button(ligacao, text="Verificar ligação [fraude]", command=self._verificar_ligacao_fraude).pack(
            side="left"
        )
        self._var_fr_ligacao = tk.StringVar(value="Ligação [fraude]: ainda não verificada.")
        ttk.Label(ligacao, textvariable=self._var_fr_ligacao, font=("Segoe UI", 9, "bold")).pack(
            side="left", padx=12
        )

        botoes = ttk.Frame(aba)
        botoes.pack(fill="x", pady=8)
        self._btn_adulterar = ttk.Button(
            botoes, text="1. Adulterar na BD e validar", style="Acao.TButton",
            command=self._adulterar,
        )
        self._btn_adulterar.pack(side="left")
        self._btn_repor = ttk.Button(
            botoes, text="2. Repor valor original e validar", command=self._repor_fraude,
            state="disabled",
        )
        self._btn_repor.pack(side="left", padx=8)
        self._var_fr_estado = tk.StringVar(value="Sem alterações pendentes.")
        self._lbl_fr_estado = tk.Label(
            botoes, textvariable=self._var_fr_estado, bg=COR_FUNDO, fg=COR_VALIDA,
            font=("Segoe UI", 10, "bold"),
        )
        self._lbl_fr_estado.pack(side="left", padx=12)

        relatorio = ttk.LabelFrame(aba, text="Registo da demonstração", padding=6)
        relatorio.pack(fill="both", expand=True)
        self._txt_fraude = tk.Text(
            relatorio, height=12, wrap="word", font=("DejaVu Sans Mono", 9), relief="flat"
        )
        scroll = ttk.Scrollbar(relatorio, orient="vertical", command=self._txt_fraude.yview)
        self._txt_fraude.configure(yscrollcommand=scroll.set, state="disabled")
        self._txt_fraude.pack(side="left", fill="both", expand=True)
        scroll.pack(side="right", fill="y")
        self._txt_fraude.tag_configure("ok", foreground=COR_VALIDA)
        self._txt_fraude.tag_configure("erro", foreground=COR_INVALIDA)
        self._txt_fraude.tag_configure("titulo", font=("DejaVu Sans Mono", 9, "bold"))

    def _registo_fraude(self, texto: str, tag: str = "") -> None:
        self._txt_fraude.configure(state="normal")
        self._txt_fraude.insert("end", texto + "\n", (tag,) if tag else ())
        self._txt_fraude.see("end")
        self._txt_fraude.configure(state="disabled")

    @protegido("Demonstração de Fraude")
    def _recarregar_lotes_fraude(self) -> None:
        if self.admin.fraude.pendente is not None:
            return  # não muda a seleção enquanto há uma alteração por repor
        lotes = self.admin.pesquisar_lotes("")
        self._lotes_fraude = {f"{l['codigo_lote']} — {l['nome_produto']}": int(l["id_lote"]) for l in lotes}
        self._cb_fr_lote.configure(values=list(self._lotes_fraude))
        if self._var_fr_lote.get() not in self._lotes_fraude:
            self._var_fr_lote.set(next(iter(self._lotes_fraude), ""))
            self._carregar_eventos_fraude()

    @protegido("Demonstração de Fraude")
    def _carregar_eventos_fraude(self) -> None:
        id_lote = self._lotes_fraude.get(self._var_fr_lote.get())
        eventos = self.admin.fraude.eventos_do_lote(id_lote) if id_lote else []
        self._eventos_fraude = {
            f"#{e['ordem_lote']} · {e['tipo_evento']} · {formatar_valor(e['data_hora'])} · "
            f"{formatar_valor(e['localizacao'])}": e
            for e in eventos
        }
        self._cb_fr_evento.configure(values=list(self._eventos_fraude))
        # Mantém o evento escolhido (por exemplo, depois de repor o valor original)
        if self._var_fr_evento.get() not in self._eventos_fraude:
            self._var_fr_evento.set(next(iter(self._eventos_fraude), ""))
        self._mostrar_valor_atual()

    def _campo_fraude(self) -> str:
        rotulo = self._var_fr_campo.get()
        return next(c for c, r in ROTULOS_CAMPOS_FRAUDE.items() if r == rotulo)

    def _mostrar_valor_atual(self) -> None:
        evento = self._eventos_fraude.get(self._var_fr_evento.get())
        self._var_fr_atual.set(formatar_valor(evento[self._campo_fraude()]) if evento else "—")

    def _verificar_ligacao_fraude(self) -> dict[str, Any] | None:
        """Mostra a que servidor, base de dados e login a ligação [fraude] está ligada."""
        try:
            info = self.admin.fraude.info_ligacao()
        except Exception as exc:
            self._var_fr_ligacao.set("Ligação [fraude]: indisponível.")
            messagebox.showwarning("Ligação [fraude]", str(exc))
            return None
        self._var_fr_ligacao.set(
            f"Ligação [fraude]: servidor {info['servidor']} · base {info['base_dados']} · "
            f"login {info['login']}"
        )
        return info

    def _avisar_fraude_pendente(self) -> None:
        """No arranque, propõe repor uma alteração que ficou por repor numa sessão anterior."""
        fraude = self.admin.fraude
        if fraude.erro_pendente:
            messagebox.showwarning("Demonstração de Fraude", fraude.erro_pendente)
            return
        if not fraude.recuperada or fraude.pendente is None:
            return
        pend = fraude.pendente
        self._definir_pendente(True)
        self._registo_fraude(
            f"Encontrada uma alteração por repor de uma sessão anterior: evento #{pend['ordem_lote']} "
            f"(id {pend['id_evento']}), {pend['campo']} = {formatar_valor(pend['novo'])} "
            f"(original {formatar_valor(pend['original'])}), em {pend['servidor']} / {pend['base_dados']}.",
            "erro",
        )
        self.abas.select(5)
        if messagebox.askyesno(
            "Demonstração de Fraude",
            "A aplicação foi fechada a meio de uma demonstração de fraude e há um evento "
            f"adulterado (evento #{pend['ordem_lote']}, campo {pend['campo']}).\n\n"
            "Repor agora o valor original?",
            icon="warning",
        ):
            self._repor_fraude()

    def _registo_trigger(self, ativo: bool) -> None:
        if ativo:
            self._registo_fraude("  Trigger trg_evento_imutavel ativo de novo: a tabela continua protegida.", "ok")
        else:
            self._registo_fraude("  ATENÇÃO: o trigger trg_evento_imutavel ficou desativado!", "erro")

    def _escrever_validacao(self, titulo: str, res: dict[str, Any]) -> None:
        servidor, cliente = res["servidor"], res["cliente"]
        tag = "ok" if servidor["resultado"] == VALIDA and cliente.valida else "erro"
        self._registo_fraude(f"  {titulo}", "titulo")
        self._registo_fraude(f"    Servidor (sp_validar_lote): {servidor['detalhe']}", tag)
        self._registo_fraude(f"    Python (ledger.py):         {cliente.detalhe}", tag)
        self._registo_fraude(f"    Registo de auditoria n.º {servidor['id_validacao']}.")

    @protegido("Demonstração de Fraude")
    def _adulterar(self) -> None:
        id_lote = self._lotes_fraude.get(self._var_fr_lote.get())
        evento = self._eventos_fraude.get(self._var_fr_evento.get())
        if id_lote is None or evento is None:
            raise ErroValidacao("Selecione o lote e o evento a adulterar.")
        campo = self._campo_fraude()
        self.admin.fraude.validar_novo_valor(campo, self._var_fr_novo.get())
        info = self._verificar_ligacao_fraude()
        if info is None:
            return
        if not messagebox.askyesno(
            "Demonstração de Fraude",
            f"Alterar diretamente na base de dados o campo '{ROTULOS_CAMPOS_FRAUDE[campo]}' do evento "
            f"#{evento['ordem_lote']} ({evento['tipo_evento']})?\n\n"
            f"Servidor: {info['servidor']}\nBase de dados: {info['base_dados']}\n"
            f"Login: {info['login']}\n\nO valor original fica guardado (também em ficheiro) "
            "para ser reposto no fim da demonstração.",
            icon="warning",
        ):
            return
        res = self.admin.fraude.adulterar(id_lote, int(evento["id_evento"]), campo, self._var_fr_novo.get())
        alt = res["alteracao"]
        self._registo_fraude(
            f"[{datetime.now():%H:%M:%S}] Fraude no lote {res['antes']['servidor']['codigo_lote']}, "
            f"evento #{alt['ordem_lote']} (id {alt['id_evento']})", "titulo",
        )
        self._registo_fraude(
            f"  Ligação [fraude]: servidor {alt['servidor']}, base {alt['base_dados']}. "
            f"Valor original guardado em {self.admin.fraude.ficheiro_pendente}."
        )
        self._escrever_validacao("Antes da alteração:", res["antes"])
        self._registo_fraude(
            f"  Ligação [fraude]: DISABLE TRIGGER trg_evento_imutavel; UPDATE dbo.evento SET "
            f"{campo} = {formatar_valor(alt['novo'])} (era {formatar_valor(alt['original'])}); "
            "ENABLE TRIGGER trg_evento_imutavel"
        )
        self._registo_trigger(res["trigger_ativo"])
        self._escrever_validacao("Depois da alteração:", res["depois"])
        self._registo_fraude("")
        self._definir_pendente(True)
        self.rastreabilidade.abrir_lote(id_lote)
        self.rastreabilidade.mostrar_verificacao(res["depois"])
        self._recarregar_estado_cadeias()
        self._recarregar_auditoria()
        self._recarregar_estatisticas()
        self.estado("Fraude simulada: a validação detetou a alteração.")

    @protegido("Demonstração de Fraude")
    def _repor_fraude(self) -> None:
        res = self.admin.fraude.repor()
        alt = res["alteracao"]
        info = res["ligacao"]
        self._var_fr_ligacao.set(
            f"Ligação [fraude]: servidor {info['servidor']} · base {info['base_dados']} · "
            f"login {info['login']}"
        )
        self._registo_fraude(
            f"[{datetime.now():%H:%M:%S}] Reposição do evento #{alt['ordem_lote']} "
            f"(id {alt['id_evento']}): {alt['campo']} = {formatar_valor(alt['original'])}", "titulo",
        )
        self._registo_trigger(res["trigger_ativo"])
        self._escrever_validacao("Depois da reposição:", res["validacao"])
        if res["alertas_resolvidos"]:
            self._registo_fraude(
                "  Alertas gerados pela demonstração resolvidos: "
                + ", ".join(f"#{a}" for a in res["alertas_resolvidos"])
            )
        self._registo_fraude("")
        self._definir_pendente(False)
        self._recarregar_lotes_fraude()  # vazia se a alteração vinha de uma sessão anterior
        self._carregar_eventos_fraude()
        self._recarregar_estado_cadeias()
        self._recarregar_auditoria()
        self._recarregar_estatisticas()
        self.estado("Valor original reposto e cadeia validada de novo.")

    def _definir_pendente(self, pendente: bool) -> None:
        self._btn_repor.configure(state="normal" if pendente else "disabled")
        self._btn_adulterar.configure(state="disabled" if pendente else "normal")
        for combo in (self._cb_fr_lote, self._cb_fr_evento):
            combo.configure(state="disabled" if pendente else "readonly")
        if pendente:
            self._var_fr_estado.set("Evento adulterado: reponha o valor original no fim da demonstração.")
            self._lbl_fr_estado.configure(fg=COR_INVALIDA)
        else:
            self._var_fr_estado.set("Sem alterações pendentes.")
            self._lbl_fr_estado.configure(fg=COR_VALIDA)
