"""Camada de lógica de negócio da Aplicação C — Consumidor e Auditoria (RNF07).

Valida o que é escrito nos formulários, organiza os dados para a interface e chama a
camada de dados. As regras críticas (permissões, imutabilidade, registo da auditoria)
são sempre decididas na base de dados.
"""

from __future__ import annotations

import json
import os
import re
import secrets
from collections import OrderedDict
from datetime import datetime, timedelta
from decimal import Decimal
from pathlib import Path
from typing import Any, Callable

from app_c_consumidor_auditoria import ledger
from app_c_consumidor_auditoria.dados import (
    CAMPOS_FRAUDE,
    DadosAdmin,
    DadosConsumidor,
    DadosFraude,
    abrir_ligacao_fraude,
)
from common.auth import (
    ITERACOES_PADRAO,
    ErroAutenticacao,
    SessaoUtilizador,
    autenticar,
    calcular_hash_password,
)
from common.db import ErroConfiguracao, LigacaoBD, abrir_ligacao
from common.validacao import (
    ErroValidacao,
    validar_temperatura,
    validar_texto_obrigatorio,
)

TODOS = "Todos"
PERFIL_CONSUMIDOR = "Consumidor"
PERFIL_ADMIN = "Administrador"
# Perfil da conta -> secção do config.ini com a ligação da role correspondente
SECOES_POR_PERFIL: tuple[tuple[str, str], ...] = (
    (PERFIL_CONSUMIDOR, "consumidor"),
    (PERFIL_ADMIN, "admin"),
)
PERFIS_UTILIZADOR: tuple[str, ...] = ("Administrador", "Operador", "GestorLoja", "Consumidor")
RESULTADOS_VALIDACAO: tuple[str, ...] = (
    ledger.VALIDA,
    ledger.CADEIA_COMPROMETIDA,
    ledger.ENCADEAMENTO_QUEBRADO,
    ledger.EVENTO_NAO_SELADO,
    ledger.SEM_BLOCOS,
)
AMBITOS_VALIDACAO: tuple[str, ...] = ("Lote", "Todos")
ESTADOS_UTILIZADOR: tuple[str, ...] = ("Ativo", "Inativo")
ROTULOS_CAMPOS_FRAUDE: dict[str, str] = {
    "temperatura": "Temperatura (°C)",
    "localizacao": "Localização",
}
LIMITE_AUDITORIA = 500
MIN_PASSWORD = 8
_RE_USERNAME = re.compile(r"^[A-Za-z0-9._-]{3,40}$")
# Eventos de transformação de um lote em que a empresa responsável é, de facto, o produtor
TIPOS_ORIGEM = ("Captura", "Producao")


def _filtro(valor: str) -> str | None:
    """Converte a opção 'Todos' de uma combobox na ausência de filtro."""
    return None if valor in ("", TODOS) else valor


def iniciar_sessao(
    username: str,
    password: str,
    caminho_config: Path | str | None = None,
) -> tuple[LigacaoBD, SessaoUtilizador]:
    """Autentica uma conta Consumidor ou Administrador na ligação da sua role.

    Cada perfil liga-se com a sua própria role (rl_consumidor ou rl_admin). Como o
    sp_obter_parametros_auth só responde quando o perfil da conta corresponde à role da
    ligação, experimenta-se primeiro a ligação de consumidor e depois a de administrador.
    """
    utilizador = (username or "").strip()
    if not utilizador or not password:
        raise ErroAutenticacao("Indique o nome de utilizador e a palavra-passe.")

    secoes_por_configurar: list[str] = []
    for perfil, secao in SECOES_POR_PERFIL:
        try:
            bd = abrir_ligacao(caminho_config, secao_credenciais=secao)
        except ErroConfiguracao:
            secoes_por_configurar.append(f"[{secao}]")
            continue
        try:
            if DadosConsumidor(bd).perfil_da_conta(utilizador) == perfil:
                return bd, autenticar(bd, utilizador, password, perfil_esperado=perfil)
        except Exception:
            bd.fechar()
            raise
        bd.fechar()

    mensagem = (
        "Credenciais inválidas, conta inativa ou perfil sem acesso à Aplicação C "
        "(só Consumidor e Administrador)."
    )
    if secoes_por_configurar:
        mensagem += (
            "\nNota: a ligação " + " e ".join(secoes_por_configurar)
            + " não está configurada no config.ini."
        )
    raise ErroAutenticacao(mensagem)


class LogicaConsumidor:
    """Regras do perfil Consumidor: RF09 e verificação da cadeia de um lote."""

    def __init__(self, dados: DadosConsumidor, sessao: SessaoUtilizador) -> None:
        self._dados = dados
        self.sessao = sessao

    @property
    def administrador(self) -> bool:
        return False

    # ------------------------------------------------------------------
    # RF09 — Pesquisa e ficha do lote
    # ------------------------------------------------------------------
    def pesquisar_lotes(self, termo: str = "") -> list[dict[str, Any]]:
        texto = (termo or "").strip()
        if len(texto) > 60:
            raise ErroValidacao("O texto de pesquisa não pode ter mais de 60 caracteres.")
        return self._dados.pesquisar_lotes(texto or None)

    def obter_ficha_lote(self, id_lote: int) -> dict[str, Any]:
        """Dados do lote, linha cronológica, origem, empresas e certificações."""
        lote = self._dados.obter_lote(int(id_lote))
        if lote is None:
            raise ErroValidacao("O lote selecionado já não existe.")
        cronologia = self.obter_cronologia(id_lote)
        return {
            "lote": lote,
            "cronologia": cronologia,
            "origem": self._origem(lote, cronologia),
            "empresas": self._empresas(lote, cronologia),
            "certificacoes": self._dados.obter_certificacoes(int(id_lote)),
        }

    def obter_cronologia(self, id_lote: int) -> list[dict[str, Any]]:
        return self._dados.obter_cronologia(int(id_lote))

    @staticmethod
    def _origem(lote: dict[str, Any], cronologia: list[dict[str, Any]]) -> dict[str, Any]:
        primeiro = next((e for e in cronologia if e["tipo_evento"] in TIPOS_ORIGEM), None)
        if primeiro is None and cronologia:
            primeiro = cronologia[0]
        return {
            "pais": lote["pais_origem"],
            "produtor": lote["nome_produtor"],
            "gln_produtor": lote["gln_produtor"],
            "evento": primeiro["tipo_evento"] if primeiro else None,
            "local": primeiro["localizacao"] if primeiro else None,
            "data_hora": primeiro["data_hora"] if primeiro else None,
        }

    @staticmethod
    def _empresas(lote: dict[str, Any], cronologia: list[dict[str, Any]]) -> list[dict[str, Any]]:
        """Empresas por ordem da primeira intervenção, com o número de eventos de cada uma."""
        empresas: OrderedDict[str, dict[str, Any]] = OrderedDict()
        for e in cronologia:
            gln = e["gln_entidade"]
            if gln not in empresas:
                empresas[gln] = {
                    "gln": gln,
                    "nome": e["nome_entidade"],
                    "tipo": e["tipo_entidade"],
                    "pais": e["pais_entidade"],
                    "cidade": e["cidade_entidade"],
                    "produtor": gln == lote["gln_produtor"],
                    "num_eventos": 0,
                    "primeira": e["data_hora"],
                    "ultima": e["data_hora"],
                }
            emp = empresas[gln]
            emp["num_eventos"] += 1
            emp["ultima"] = e["data_hora"]
        return list(empresas.values())

    @staticmethod
    def temperatura_fora_intervalo(evento: dict[str, Any], lote: dict[str, Any]) -> bool:
        temp = evento["temperatura"]
        return temp is not None and not lote["temp_min"] <= temp <= lote["temp_max"]

    # ------------------------------------------------------------------
    # Verificação da integridade da cadeia (BookLedger)
    # ------------------------------------------------------------------
    def verificar_integridade(self, id_lote: int) -> dict[str, Any]:
        """Valida a cadeia no servidor (fica na auditoria) e volta a verificá-la em Python."""
        servidor = self._dados.validar_lote(int(id_lote))
        cliente = ledger.verificar_cadeia(self._dados.obter_blocos(int(id_lote)))
        return {
            "servidor": servidor,
            "cliente": cliente,
            "concordam": (
                servidor["resultado"] == cliente.resultado
                and servidor["id_bloco_falha"] == cliente.id_bloco_falha
            ),
        }


class LogicaAdmin(LogicaConsumidor):
    """Regras do perfil Administrador: RF09 a RF12 e demonstração de fraude."""

    def __init__(
        self,
        dados: DadosAdmin,
        sessao: SessaoUtilizador,
        abrir_fraude: Callable[[], LigacaoBD] = abrir_ligacao_fraude,
    ) -> None:
        super().__init__(dados, sessao)
        self._dados: DadosAdmin = dados
        self.fraude = DemonstracaoFraude(self, abrir_fraude)

    @property
    def administrador(self) -> bool:
        return True

    # ------------------------------------------------------------------
    # RF10 — Validação de todas as cadeias e auditoria
    # ------------------------------------------------------------------
    def validar_todos(self) -> dict[str, Any]:
        linhas = self._dados.validar_todos()
        return {
            "linhas": linhas,
            "validas": sum(1 for l in linhas if l["resultado"] == ledger.VALIDA),
            "invalidas": [l for l in linhas if l["resultado"] != ledger.VALIDA],
        }

    def estado_cadeias(self) -> list[dict[str, Any]]:
        return self._dados.estado_cadeias()

    def listar_auditoria(
        self, codigo_lote: str = "", resultado: str = TODOS, ambito: str = TODOS
    ) -> list[dict[str, Any]]:
        texto = (codigo_lote or "").strip()
        if len(texto) > 30:
            raise ErroValidacao("O código do lote não pode ter mais de 30 caracteres.")
        return self._dados.listar_auditoria(
            codigo_lote=texto or None,
            resultado=_filtro(resultado),
            ambito=_filtro(ambito),
            limite=LIMITE_AUDITORIA,
        )

    # ------------------------------------------------------------------
    # RF11 — Estatísticas globais (secção 12)
    # ------------------------------------------------------------------
    def obter_estatisticas(self) -> dict[str, Any]:
        novos = self._dados.novos_lotes_ultimo_mes()
        return {
            "globais": self._dados.estatisticas_globais(),
            "novos_lotes": novos,
            "novos_por_fornecedor": self._agrupar_novos(novos, "nome_fornecedor", "pais_origem"),
            "novos_por_pais": self._agrupar_novos(novos, "pais_origem", "nome_fornecedor"),
            "transporte": self._dados.lotes_em_transporte(),
            "fornecedores": self._dados.classificacao_fornecedores(),
            "ultimos_lotes": self._dados.ultimos_cinco_lotes(),
            "quebras_frio": self.serie_quebras_frio(),
        }

    @staticmethod
    def _agrupar_novos(linhas: list[dict[str, Any]], chave: str, outra: str) -> list[dict[str, Any]]:
        """Novos lotes do último mês somados por fornecedor ou por país (secção 12).

        A vista agrupa por (fornecedor, país); aqui obtêm-se as duas desagregações pedidas.
        """
        grupos: dict[str, dict[str, Any]] = {}
        for linha in linhas:
            grupo = grupos.setdefault(
                str(linha[chave]), {"nome": str(linha[chave]), "lotes": 0, "outros": set()}
            )
            grupo["lotes"] += int(linha["total_novos_lotes"])
            grupo["outros"].add(str(linha[outra]))
        return [
            {"nome": g["nome"], "lotes": g["lotes"], "outros": ", ".join(sorted(g["outros"]))}
            for g in sorted(grupos.values(), key=lambda g: (-g["lotes"], g["nome"]))
        ]

    def serie_quebras_frio(self) -> list[dict[str, Any]]:
        """Quebras da cadeia de frio por mês (AAAA-MM), para o gráfico matplotlib."""
        meses: OrderedDict[str, dict[str, Any]] = OrderedDict()
        for linha in self._dados.quebras_frio_evolucao():
            mes = str(linha["ano_mes"])
            agregado = meses.setdefault(
                mes, {"ano_mes": mes, "total": 0, "nivel_3": 0, "nivel_4": 0}
            )
            agregado["total"] += int(linha["total_quebras"])
            agregado["nivel_3"] += int(linha["quebras_nivel_3"])
            agregado["nivel_4"] += int(linha["quebras_nivel_4"])
        return [meses[m] for m in sorted(meses)]

    # ------------------------------------------------------------------
    # RF12 — Gestão de utilizadores
    # ------------------------------------------------------------------
    def listar_utilizadores(
        self, texto: str = "", perfil: str = TODOS, estado: str = TODOS
    ) -> list[dict[str, Any]]:
        estado_ok = _filtro(estado)
        return self._dados.listar_utilizadores(
            texto=(texto or "").strip() or None,
            perfil=_filtro(perfil),
            ativo=None if estado_ok is None else estado_ok == "Ativo",
        )

    def empresas_para_perfil(self, perfil: str) -> list[dict[str, Any]]:
        """Operador: empresas fornecedoras; GestorLoja: lojas; restantes: nenhuma."""
        if perfil == "Operador":
            return [e for e in self._dados.listar_empresas() if e["tipo_empresa"] != "Loja"]
        if perfil == "GestorLoja":
            return [e for e in self._dados.listar_empresas() if e["tipo_empresa"] == "Loja"]
        return []

    @staticmethod
    def _validar_perfil_empresa(perfil: str, id_empresa: int | None) -> int | None:
        if perfil not in PERFIS_UTILIZADOR:
            raise ErroValidacao("Selecione um perfil válido.")
        if perfil in ("Operador", "GestorLoja"):
            if id_empresa is None:
                tipo = "a empresa fornecedora" if perfil == "Operador" else "a loja"
                raise ErroValidacao(f"Um utilizador {perfil} tem de ficar associado a {tipo}.")
            return int(id_empresa)
        return None

    @staticmethod
    def _gerar_credenciais(password: str, confirmacao: str) -> tuple[str, str]:
        """Valida a palavra-passe e devolve (hash, salt) PBKDF2; nunca se guarda em claro."""
        if len(password) < MIN_PASSWORD:
            raise ErroValidacao(f"A palavra-passe tem de ter pelo menos {MIN_PASSWORD} caracteres.")
        if password != confirmacao:
            raise ErroValidacao("A palavra-passe e a confirmação não coincidem.")
        salt = secrets.token_bytes(16).hex().upper()
        return calcular_hash_password(password, salt, ITERACOES_PADRAO), salt

    def criar_utilizador(
        self,
        *,
        username: str,
        nome: str,
        perfil: str,
        id_empresa: int | None,
        password: str,
        confirmacao: str,
        notificar_alertas_alta: bool = True,
    ) -> dict[str, Any]:
        user = (username or "").strip()
        if not _RE_USERNAME.match(user):
            raise ErroValidacao(
                "Nome de utilizador inválido: use 3 a 40 caracteres (letras, dígitos, '.', '_' ou '-')."
            )
        nome_ok = validar_texto_obrigatorio(nome, "Nome", max_len=100)
        empresa_ok = self._validar_perfil_empresa(perfil, id_empresa)
        password_hash, salt = self._gerar_credenciais(password, confirmacao)
        return self._dados.criar_utilizador(
            username=user,
            nome=nome_ok,
            password_hash=password_hash,
            password_salt=salt,
            iteracoes=ITERACOES_PADRAO,
            perfil=perfil,
            id_empresa=empresa_ok,
            notificar_alertas_alta=notificar_alertas_alta,
        )

    def atualizar_utilizador(
        self,
        *,
        id_utilizador: int,
        nome: str,
        perfil: str,
        id_empresa: int | None,
        ativo: bool,
        notificar_alertas_alta: bool,
        password: str = "",
        confirmacao: str = "",
    ) -> dict[str, Any]:
        nome_ok = validar_texto_obrigatorio(nome, "Nome", max_len=100)
        empresa_ok = self._validar_perfil_empresa(perfil, id_empresa)
        if int(id_utilizador) == self.sessao.id_utilizador and (not ativo or perfil != PERFIL_ADMIN):
            raise ErroValidacao(
                "Não pode desativar a sua própria conta nem retirar-lhe o perfil Administrador."
            )
        password_hash = salt = None
        iteracoes = None
        if password or confirmacao:
            password_hash, salt = self._gerar_credenciais(password, confirmacao)
            iteracoes = ITERACOES_PADRAO
        return self._dados.atualizar_utilizador(
            id_utilizador=int(id_utilizador),
            nome=nome_ok,
            perfil=perfil,
            id_empresa=empresa_ok,
            ativo=ativo,
            notificar_alertas_alta=notificar_alertas_alta,
            password_hash=password_hash,
            password_salt=salt,
            iteracoes=iteracoes,
        )

    # ------------------------------------------------------------------
    # Usado pela demonstração de fraude
    # ------------------------------------------------------------------
    def hora_servidor(self) -> datetime:
        return self._dados.hora_servidor()

    def alertas_integridade_ativos(self, id_lote: int) -> list[dict[str, Any]]:
        """Alertas ativos de cadeia comprometida ou encadeamento quebrado do lote."""
        return self._dados.alertas_ativos_integridade(int(id_lote))

    def resolver_alertas_integridade(self, id_lote: int, desde: datetime, nota: str) -> list[int]:
        """Resolve os alertas de integridade do lote gerados a partir de 'desde'."""
        resolvidos = []
        for alerta in self.alertas_integridade_ativos(id_lote):
            if alerta["data_hora_geracao"] >= desde:
                self._dados.resolver_alerta(int(alerta["id_alerta"]), nota)
                resolvidos.append(int(alerta["id_alerta"]))
        return resolvidos


def _caminho_pendente() -> Path:
    """Ficheiro onde fica a alteração por repor (fora do repositório, na pasta do utilizador)."""
    caminho = os.environ.get("BOOKLEDGER_FRAUDE_PENDENTE", "").strip()
    return Path(caminho) if caminho else Path.home() / ".bookledger" / "fraude_pendente.json"


def _valor_para_json(valor: Any) -> dict[str, Any]:
    if valor is None:
        return {"tipo": "nulo", "valor": None}
    if isinstance(valor, Decimal):
        return {"tipo": "decimal", "valor": str(valor)}
    return {"tipo": "texto", "valor": str(valor)}


def _valor_de_json(dado: dict[str, Any]) -> Any:
    if dado["tipo"] == "nulo":
        return None
    return Decimal(dado["valor"]) if dado["tipo"] == "decimal" else dado["valor"]


class DemonstracaoFraude:
    """Ecrã de demonstração de fraude: altera um evento diretamente na BD e mostra a deteção.

    A alteração usa uma ligação privilegiada à parte (secção [fraude]), porque as roles das
    aplicações não podem alterar eventos nem blocos. O valor original é gravado num ficheiro
    ANTES da alteração: assim pode ser reposto mesmo que a aplicação feche a meio (por
    exemplo, por um erro ou por falta de energia), na próxima vez que for aberta.
    """

    # As datas DATETIME2(0) arredondam ao segundo: 1 s de margem evita perder um alerta
    _MARGEM_ARREDONDAMENTO = timedelta(seconds=1)

    def __init__(self, admin: LogicaAdmin, abrir: Callable[[], LigacaoBD]) -> None:
        self._admin = admin
        self._abrir = abrir
        self._dados: DadosFraude | None = None
        self._info: dict[str, Any] | None = None
        self.ficheiro_pendente = _caminho_pendente()
        # Se o ficheiro existir mas estiver danificado, a aplicação abre na mesma, avisa e
        # recusa novas alterações até o ficheiro ser verificado
        self.erro_pendente: str | None = None
        try:
            self.pendente: dict[str, Any] | None = self._ler_pendente()
        except ErroValidacao as exc:
            self.pendente = None
            self.erro_pendente = str(exc)
        # True quando a alteração por repor vem de uma sessão anterior que fechou a meio
        self.recuperada = self.pendente is not None

    # ------------------------------------------------------------------
    # Ligação privilegiada
    # ------------------------------------------------------------------
    def _ligacao(self) -> DadosFraude:
        if self._dados is None:
            dados = DadosFraude(self._abrir())
            if not dados.tem_privilegios_de_dono():
                dados.fechar()
                raise ErroValidacao(
                    "A ligação [fraude] não tem privilégios de dono da base de dados "
                    "(db_owner ou sysadmin), por isso não consegue simular a fraude."
                )
            self._info = dados.info_ligacao()
            self._dados = dados
        return self._dados

    def info_ligacao(self) -> dict[str, Any]:
        """Servidor, base de dados e login da ligação [fraude] (abre-a se for preciso)."""
        self._ligacao()
        assert self._info is not None
        return dict(self._info)

    # ------------------------------------------------------------------
    # Alteração por repor, guardada em ficheiro
    # ------------------------------------------------------------------
    def _ler_pendente(self) -> dict[str, Any] | None:
        if not self.ficheiro_pendente.is_file():
            return None
        try:
            dados = json.loads(self.ficheiro_pendente.read_text(encoding="utf-8"))
            return {
                **dados,
                "original": _valor_de_json(dados["original"]),
                "novo": _valor_de_json(dados["novo"]),
                "inicio": datetime.fromisoformat(dados["inicio"]),
            }
        except (OSError, ValueError, KeyError, TypeError) as exc:
            raise ErroValidacao(
                f"O ficheiro {self.ficheiro_pendente} existe mas não pode ser lido ({exc}). "
                "Verifique-o antes de usar a demonstração de fraude."
            ) from exc

    def _gravar_pendente(self, pendente: dict[str, Any]) -> None:
        texto = json.dumps(
            {
                **pendente,
                "original": _valor_para_json(pendente["original"]),
                "novo": _valor_para_json(pendente["novo"]),
                "inicio": pendente["inicio"].isoformat(),
            },
            ensure_ascii=False,
            indent=2,
        )
        self.ficheiro_pendente.parent.mkdir(parents=True, exist_ok=True)
        temporario = self.ficheiro_pendente.with_suffix(".tmp")
        temporario.write_text(texto, encoding="utf-8")
        temporario.replace(self.ficheiro_pendente)  # escrita atómica

    def _apagar_pendente(self) -> None:
        self.ficheiro_pendente.unlink(missing_ok=True)

    # ------------------------------------------------------------------
    def eventos_do_lote(self, id_lote: int) -> list[dict[str, Any]]:
        return self._admin.obter_cronologia(id_lote)

    @staticmethod
    def validar_novo_valor(campo: str, texto: str) -> Decimal | str:
        if campo not in CAMPOS_FRAUDE:
            raise ErroValidacao("Selecione o campo a alterar.")
        if campo == "temperatura":
            valor = validar_temperatura(texto, opcional=False)
            assert valor is not None
            return valor
        return validar_texto_obrigatorio(texto, "Localização", max_len=200)

    def adulterar(self, id_lote: int, id_evento: int, campo: str, novo_texto: str) -> dict[str, Any]:
        """Altera o evento diretamente na BD e valida a cadeia (servidor e Python)."""
        if self.pendente is not None:
            raise ErroValidacao("Já existe uma alteração por repor. Reponha-a antes de fazer outra.")
        if self.ficheiro_pendente.is_file():
            raise ErroValidacao(
                self.erro_pendente
                or f"Existe uma alteração por repor em {self.ficheiro_pendente}. Reabra a aplicação."
            )
        novo = self.validar_novo_valor(campo, novo_texto)
        dados = self._ligacao()
        evento = dados.ler_evento(int(id_evento))
        if evento is None or int(evento["id_lote"]) != int(id_lote):
            raise ErroValidacao("O evento selecionado não pertence a este lote.")
        original = evento[campo]
        if original == novo:
            raise ErroValidacao("O novo valor é igual ao atual: não haveria alteração a detetar.")

        antes = self._admin.verificar_integridade(int(id_lote))
        info = self.info_ligacao()
        pendente = {
            "id_lote": int(id_lote),
            "id_evento": int(id_evento),
            "ordem_lote": int(evento["ordem_lote"]),
            "campo": campo,
            "original": original,
            "novo": novo,
            # Hora do servidor (e não do cliente): é com ela que os alertas ficam datados
            "inicio": self._admin.hora_servidor() - self._MARGEM_ARREDONDAMENTO,
            "servidor": info["servidor"],
            "base_dados": info["base_dados"],
        }
        # 1.º grava o valor original; só depois altera a base de dados
        self._gravar_pendente(pendente)
        try:
            dados.alterar_evento(int(id_evento), campo, novo)
        except Exception:
            self._apagar_pendente()  # a transação foi anulada: não há nada a repor
            raise
        self.pendente = pendente
        self.recuperada = False
        depois = self._admin.verificar_integridade(int(id_lote))
        return {
            "antes": antes,
            "depois": depois,
            "alteracao": dict(pendente),
            "ligacao": info,
            "trigger_ativo": dados.trigger_imutabilidade_ativo(),
        }

    def repor(self) -> dict[str, Any]:
        """Repõe o valor original, volta a validar e resolve os alertas que a fraude gerou."""
        if self.pendente is None:
            raise ErroValidacao("Não há nenhuma alteração por repor.")
        pend = self.pendente
        info = self.info_ligacao()
        if (info["servidor"], info["base_dados"]) != (pend["servidor"], pend["base_dados"]):
            raise ErroValidacao(
                f"A alteração por repor foi feita em {pend['servidor']} / {pend['base_dados']}, "
                f"mas a ligação [fraude] está em {info['servidor']} / {info['base_dados']}."
            )
        dados = self._ligacao()
        dados.alterar_evento(pend["id_evento"], pend["campo"], pend["original"])
        self.pendente = None
        self.recuperada = False
        self._apagar_pendente()
        validacao = self._admin.verificar_integridade(pend["id_lote"])
        resolvidos: list[int] = []
        if validacao["servidor"]["resultado"] == ledger.VALIDA:
            resolvidos = self._admin.resolver_alertas_integridade(
                pend["id_lote"],
                pend["inicio"],
                "Demonstração de fraude: valor original reposto e cadeia validada de novo.",
            )
        return {
            "alteracao": pend,
            "validacao": validacao,
            "alertas_resolvidos": resolvidos,
            "ligacao": info,
            "trigger_ativo": dados.trigger_imutabilidade_ativo(),
        }

    def trigger_imutabilidade_ativo(self) -> bool:
        return self._ligacao().trigger_imutabilidade_ativo()

    def fechar(self) -> None:
        if self._dados is not None:
            self._dados.fechar()
            self._dados = None
