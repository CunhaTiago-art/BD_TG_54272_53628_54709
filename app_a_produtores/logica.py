"""Camada de lógica de negócio da Aplicação A (Produtores e Intermediários — RNF07).

Coordena validações de domínio, pré-visualização/importação CSV e chamadas à camada
DadosAppA. A interface gráfica (ui.py) comunica exclusivamente através desta classe.
"""

from __future__ import annotations

from datetime import date, datetime, timedelta
from decimal import Decimal
from pathlib import Path
from typing import Any

from app_a_produtores.dados import DadosAppA
from common.auth import SessaoUtilizador
from common.validacao import (
    ESTADOS_ALERTA,
    ESTADOS_LOTE,
    NIVEIS_ALERTA,
    PRIORIDADES_ALERTA,
    TIPOS_ALERTA,
    TIPOS_DOCUMENTO,
    TIPOS_EMPRESA_RECOLHA,
    TIPOS_EVENTO_OFICIAIS,
    TIPOS_EVENTO_REGISTO_OPERADOR,
    ErroValidacao,
    calcular_sha256_ficheiro,
    gs1_valido,
    ler_csv_eventos,
    validar_codigo_lote,
    validar_coordenadas,
    validar_data_hora_iso,
    validar_data_iso,
    validar_decimal,
    validar_hash_sha256,
    validar_pais_iso,
    validar_temperatura,
    validar_texto_obrigatorio,
    validar_texto_opcional,
    validar_tipo_documento,
)


class LogicaAppA:
    """Regras de negócio dos requisitos RF02, RF03, RF04, RF05 e RF08 (App A)."""

    def __init__(self, dados: DadosAppA, sessao: SessaoUtilizador) -> None:
        self._dados = dados
        self.sessao = sessao
        self._produtos_cache: list[dict[str, Any]] | None = None

    # ------------------------------------------------------------------
    # Catálogo e sessão
    # ------------------------------------------------------------------
    def listar_produtos(self, recarregar: bool = False) -> list[dict[str, Any]]:
        if self._produtos_cache is None or recarregar:
            self._produtos_cache = self._dados.listar_produtos()
        return list(self._produtos_cache)

    def sugerir_data_validade(self, id_produto: int, data_producao_str: str) -> str:
        """Calcula data_producao + validade_dias do produto selecionado."""
        data_prod = validar_data_iso(data_producao_str, "Data de produção")
        for prod in self.listar_produtos():
            if int(prod["id_produto"]) == int(id_produto):
                dias = int(prod["validade_dias"])
                return (data_prod + timedelta(days=dias)).isoformat()
        raise ErroValidacao("Produto selecionado inválido.")

    # ------------------------------------------------------------------
    # RF02 — Lotes da empresa
    # ------------------------------------------------------------------
    def listar_lotes(
        self,
        filtro_texto: str = "",
        filtro_estado: str = "Todos",
    ) -> list[dict[str, Any]]:
        if filtro_estado != "Todos" and filtro_estado not in ESTADOS_LOTE:
            raise ErroValidacao(f"Estado de lote inválido: '{filtro_estado}'.")
        return self._dados.listar_lotes_empresa(
            filtro_texto=filtro_texto.strip() or None,
            filtro_estado=filtro_estado,
        )

    def obter_lote(self, id_lote: int) -> dict[str, Any] | None:
        return self._dados.obter_lote_empresa(int(id_lote))

    def criar_lote(
        self,
        *,
        codigo_lote: str,
        id_produto: int,
        data_producao: str,
        data_validade: str,
        quantidade_inicial: str,
        pais_origem: str,
    ) -> dict[str, Any]:
        codigo = validar_codigo_lote(codigo_lote)
        if not id_produto:
            raise ErroValidacao("Selecione um produto.")
        dt_prod = validar_data_iso(data_producao, "Data de produção")
        dt_val = validar_data_iso(data_validade, "Data de validade")
        if dt_val < dt_prod:
            raise ErroValidacao(
                "A data de validade tem de ser igual ou posterior à data de produção."
            )
        qtd = validar_decimal(
            quantidade_inicial,
            "Quantidade inicial",
            estritamente_positivo=True,
            casas_decimais=3,
        )
        assert qtd is not None
        pais = validar_pais_iso(pais_origem)

        return self._dados.criar_lote(
            codigo_lote=codigo,
            id_produto=int(id_produto),
            data_producao=dt_prod,
            data_validade=dt_val,
            quantidade_inicial=qtd,
            pais_origem=pais,
        )

    # ------------------------------------------------------------------
    # RF03 — Registo de eventos com selagem atómica no BookLedger
    # ------------------------------------------------------------------
    def listar_eventos(
        self,
        id_lote: int | None = None,
        apenas_minha_empresa: bool = False,
    ) -> list[dict[str, Any]]:
        return self._dados.listar_eventos_empresa(
            id_lote=int(id_lote) if id_lote is not None else None,
            apenas_minha_empresa=apenas_minha_empresa,
        )

    def obter_detalhe_cadeia(self, id_lote: int) -> list[dict[str, Any]]:
        return self._dados.obter_detalhe_cadeia(int(id_lote))

    def validar_cadeia_lote(
        self,
        id_lote: int,
        registar_auditoria: bool = True,
    ) -> dict[str, Any]:
        if not id_lote:
            raise ErroValidacao("Selecione um lote para validar a cadeia.")
        return self._dados.validar_lote(int(id_lote), registar_auditoria=registar_auditoria)

    def _validar_par_documento(
        self,
        tipo_documento: str,
        referencia_documento: str,
    ) -> tuple[str | None, str | None]:
        tipo = validar_tipo_documento(tipo_documento, opcional=True)
        ref = validar_texto_opcional(referencia_documento, "Referência do documento", max_len=80)
        if bool(tipo) != bool(ref):
            raise ErroValidacao(
                "Para associar um documento no evento, preencha tanto o tipo como a referência."
            )
        return tipo, ref

    def registar_evento(
        self,
        *,
        id_lote: int,
        tipo_evento: str,
        data_hora: str,
        localizacao: str,
        latitude: str = "",
        longitude: str = "",
        temperatura: str = "",
        origem: str = "",
        destino: str = "",
        observacoes: str = "",
        tipo_documento: str = "",
        referencia_documento: str = "",
    ) -> dict[str, Any]:
        if not id_lote:
            raise ErroValidacao("Selecione um lote.")

        tipo = (tipo_evento or "").strip()
        if tipo == "Venda":
            raise ErroValidacao(
                "O perfil Operador não pode registar vendas (operação exclusiva de Gestor de Loja)."
            )
        if tipo == "Correcao":
            raise ErroValidacao(
                "Para registar uma correção utilize o separador 'Correções e Documentos'."
            )
        if tipo not in TIPOS_EVENTO_REGISTO_OPERADOR:
            raise ErroValidacao(f"Tipo de evento inválido: '{tipo}'.")

        if tipo == "Recolha" and self.sessao.tipo_empresa not in TIPOS_EMPRESA_RECOLHA:
            raise ErroValidacao(
                f"Empresas do tipo '{self.sessao.tipo_empresa}' não estão autorizadas "
                "a registar eventos de Recolha."
            )

        dt_evento = validar_data_hora_iso(data_hora, "Data/Hora do evento")
        lote = self._dados.obter_lote_empresa(int(id_lote))
        if lote is not None:
            data_prod = lote["data_producao"]
            if isinstance(data_prod, datetime):
                data_prod = data_prod.date()
            if isinstance(data_prod, date) and dt_evento.date() < data_prod:
                raise ErroValidacao(
                    f"A data/hora do evento não pode ser anterior à data de produção do lote "
                    f"({data_prod.isoformat()})."
                )

        loc = validar_texto_obrigatorio(localizacao, "Localização", max_len=200)
        lat, lon = validar_coordenadas(latitude, longitude)
        temp = validar_temperatura(temperatura, opcional=True)
        orig = validar_texto_opcional(origem, "Origem", max_len=150)
        dest = validar_texto_opcional(destino, "Destino", max_len=150)
        obs = validar_texto_opcional(observacoes, "Observações", max_len=300)
        doc_tipo, doc_ref = self._validar_par_documento(tipo_documento, referencia_documento)

        if tipo != "Transporte" and (orig is not None or dest is not None):
            raise ErroValidacao(
                "Os campos Origem e Destino apenas são permitidos em eventos do tipo Transporte."
            )

        return self._dados.registar_evento(
            id_lote=int(id_lote),
            tipo_evento=tipo,
            data_hora=dt_evento,
            localizacao=loc,
            latitude=lat,
            longitude=lon,
            temperatura=temp,
            origem=orig,
            destino=dest,
            observacoes=obs,
            tipo_documento=doc_tipo,
            referencia_documento=doc_ref,
        )

    # ------------------------------------------------------------------
    # RF04 — Correções (novo bloco imutável) e Documentos N:M
    # ------------------------------------------------------------------
    def listar_eventos_corrigiveis(self, id_lote: int) -> list[dict[str, Any]]:
        """Devolve apenas os eventos do lote registados pela empresa do operador."""
        return self._dados.listar_eventos_empresa(
            id_lote=int(id_lote),
            apenas_minha_empresa=True,
        )

    def registar_correcao(
        self,
        *,
        id_lote: int,
        id_evento_corrigido: int,
        motivo_correcao: str,
        data_hora: str,
        localizacao: str,
        latitude: str = "",
        longitude: str = "",
        temperatura: str = "",
        observacoes: str = "",
        tipo_documento: str = "",
        referencia_documento: str = "",
    ) -> dict[str, Any]:
        if not id_lote:
            raise ErroValidacao("Selecione um lote.")
        if not id_evento_corrigido:
            raise ErroValidacao("Selecione o evento original a corrigir.")

        motivo = validar_texto_obrigatorio(motivo_correcao, "Motivo da correção", max_len=300)
        dt_evento = validar_data_hora_iso(data_hora, "Data/Hora da correção")
        loc = validar_texto_obrigatorio(localizacao, "Localização", max_len=200)
        lat, lon = validar_coordenadas(latitude, longitude)
        temp = validar_temperatura(temperatura, opcional=True)
        obs = validar_texto_opcional(observacoes, "Observações", max_len=300)
        doc_tipo, doc_ref = self._validar_par_documento(tipo_documento, referencia_documento)

        # Confirma que o evento original pertence ao lote e à empresa autenticada
        eventos_empresa = self.listar_eventos_corrigiveis(int(id_lote))
        if not any(int(ev["id_evento"]) == int(id_evento_corrigido) for ev in eventos_empresa):
            raise ErroValidacao(
                "Só pode registar correções sobre eventos da sua própria empresa neste lote."
            )

        lote = self._dados.obter_lote_empresa(int(id_lote))
        if lote is not None:
            data_prod = lote["data_producao"]
            if isinstance(data_prod, datetime):
                data_prod = data_prod.date()
            if isinstance(data_prod, date) and dt_evento.date() < data_prod:
                raise ErroValidacao(
                    f"A data/hora da correção não pode ser anterior à produção do lote "
                    f"({data_prod.isoformat()})."
                )

        return self._dados.registar_evento(
            id_lote=int(id_lote),
            tipo_evento="Correcao",
            data_hora=dt_evento,
            localizacao=loc,
            latitude=lat,
            longitude=lon,
            temperatura=temp,
            id_evento_corrigido=int(id_evento_corrigido),
            motivo_correcao=motivo,
            observacoes=obs,
            tipo_documento=doc_tipo,
            referencia_documento=doc_ref,
        )

    def listar_documentos(
        self,
        id_lote: int | None = None,
        id_evento: int | None = None,
    ) -> list[dict[str, Any]]:
        return self._dados.listar_documentos_empresa(
            id_lote=int(id_lote) if id_lote is not None else None,
            id_evento=int(id_evento) if id_evento is not None else None,
        )

    def calcular_hash_ficheiro_local(self, caminho: Path | str) -> tuple[str, str]:
        """Devolve (nome_ficheiro, hash_sha256_hex) de um ficheiro local."""
        ficheiro = Path(caminho)
        hash_hex = calcular_sha256_ficheiro(ficheiro)
        return ficheiro.name, hash_hex

    def associar_documento(
        self,
        *,
        id_evento: int,
        tipo_documento: str,
        referencia: str,
        data_emissao: str = "",
        entidade_emissora: str = "",
        hash_ficheiro: str = "",
        nome_ficheiro: str = "",
    ) -> dict[str, Any]:
        if not id_evento:
            raise ErroValidacao("Selecione um evento ao qual associar o documento.")

        tipo = validar_tipo_documento(tipo_documento, opcional=False)
        assert tipo is not None
        ref = validar_texto_obrigatorio(referencia, "Referência do documento", max_len=80)
        dt_emissao = validar_data_iso(data_emissao, "Data de emissão") if data_emissao.strip() else None
        entidade = validar_texto_opcional(entidade_emissora, "Entidade emissora", max_len=120)
        hash_hex = validar_hash_sha256(hash_ficheiro, opcional=True)
        nome_fich = validar_texto_opcional(nome_ficheiro, "Nome do ficheiro", max_len=200)

        return self._dados.associar_documento(
            id_evento=int(id_evento),
            tipo_documento=tipo,
            referencia=ref,
            data_emissao=dt_emissao,
            entidade_emissora=entidade,
            hash_ficheiro=hash_hex,
            nome_ficheiro=nome_fich,
        )

    # ------------------------------------------------------------------
    # RF05 — Importação de eventos CSV com pré-visualização, validação e relatório
    # ------------------------------------------------------------------
    def _validar_linha_csv_local(
        self,
        campos: dict[str, str],
        lotes_empresa: dict[str, dict[str, Any]],
        empresas_por_gln: dict[str, dict[str, Any]],
    ) -> tuple[str, str]:
        """Valida localmente uma linha do CSV antes do envio para dbo.sp_importar_eventos.

        Devolve (estado, diagnostico) com estado em {'Valida', 'Pendente BD', 'Invalida'}.
        """
        erros: list[str] = []

        clote_raw = campos.get("codigo_lote", "").strip().upper()
        try:
            clote = validar_codigo_lote(clote_raw)
        except ErroValidacao as exc:
            clote = clote_raw
            erros.append(str(exc))

        ordem_s = campos.get("ordem", "").strip()
        try:
            ordem_val = int(ordem_s)
            if ordem_val < 1:
                erros.append(f"Ordem de evento inválida: '{ordem_s}'.")
        except ValueError:
            erros.append(f"Ordem de evento não inteira: '{ordem_s}'.")

        tipo = campos.get("tipo_evento", "").strip()
        if tipo not in TIPOS_EVENTO_OFICIAIS:
            erros.append(f"Tipo de evento inválido: '{tipo}'.")
        elif tipo == "Venda":
            erros.append("Operador não pode importar eventos do tipo Venda.")
        elif tipo == "Recolha" and self.sessao.tipo_empresa not in TIPOS_EMPRESA_RECOLHA:
            erros.append(
                f"Tipo de empresa '{self.sessao.tipo_empresa}' sem permissão para Recolha."
            )

        dt_evento: datetime | None = None
        dh_s = campos.get("data_hora", "").strip()
        try:
            dt_evento = validar_data_hora_iso(dh_s, "Data/Hora")
        except ErroValidacao:
            erros.append(f"Data/hora ISO inválida: '{dh_s}'.")

        gln = campos.get("gln_entidade", "").strip()
        if not gs1_valido(gln):
            erros.append(f"GLN inválido (GS1-13): '{gln}'.")
        elif gln not in empresas_por_gln:
            erros.append(f"GLN de entidade inexistente: '{gln}'.")
        elif self.sessao.gln_empresa and gln != self.sessao.gln_empresa:
            erros.append(
                f"Operador só pode importar eventos da sua empresa (GLN {self.sessao.gln_empresa}, encontrado {gln})."
            )

        loc = campos.get("localizacao", "").strip()
        if not loc:
            erros.append("Localização obrigatória.")

        try:
            validar_coordenadas(campos.get("latitude", ""), campos.get("longitude", ""))
        except ErroValidacao as exc:
            erros.append(str(exc))

        temp_s = campos.get("temperatura", "").strip()
        if temp_s:
            try:
                validar_temperatura(temp_s, opcional=False)
            except ErroValidacao as exc:
                erros.append(str(exc))

        dtipo = campos.get("documento_tipo", "").strip()
        dref = campos.get("documento_ref", "").strip()
        if bool(dtipo) != bool(dref):
            erros.append("Documento incompleto: tipo e referência são ambos obrigatórios.")
        elif dtipo:
            try:
                validar_tipo_documento(dtipo, opcional=False)
            except ErroValidacao as exc:
                erros.append(str(exc))

        if tipo == "Correcao":
            ocorr_s = campos.get("ordem_corrigida", "").strip()
            obs = campos.get("observacoes", "").strip()
            try:
                if not ocorr_s or int(ocorr_s) < 1:
                    erros.append("Evento Correcao exige ordem_corrigida válida.")
            except ValueError:
                erros.append(f"ordem_corrigida inválida: '{ocorr_s}'.")
            if not obs:
                erros.append("Evento Correcao exige motivo nas observações.")

        # Validação cruzada com a data de produção quando o lote já é visível à empresa
        lote_conhecido = lotes_empresa.get(clote)
        if lote_conhecido is not None and dt_evento is not None:
            dprod = lote_conhecido["data_producao"]
            if isinstance(dprod, datetime):
                dprod = dprod.date()
            if isinstance(dprod, date) and dt_evento.date() < dprod:
                erros.append(
                    f"Data/hora anterior à data de produção do lote ({dprod.isoformat()})."
                )

        if erros:
            return "Invalida", " | ".join(erros)

        if lote_conhecido is None:
            return (
                "Pendente BD",
                "Formato válido; existência do lote e data de produção serão validadas na BD.",
            )

        return "Valida", "OK (pronta a importar)"

    def previsualizar_csv_eventos(self, caminho_csv: Path | str) -> dict[str, Any]:
        """Lê e valida localmente um CSV de eventos para pré-visualização antes da importação."""
        ficheiro = Path(caminho_csv)
        linhas_lidas = ler_csv_eventos(ficheiro)

        lotes_empresa = {
            str(l["codigo_lote"]).strip().upper(): l
            for l in self._dados.listar_lotes_empresa()
        }
        empresas_por_gln = {
            str(e["gln"]).strip(): e
            for e in self._dados.listar_empresas_catalogo()
        }

        linhas_prev: list[dict[str, Any]] = []
        validas_local = 0
        pendentes_bd = 0
        invalidas_local = 0

        for num_linha, campos in linhas_lidas:
            estado, diagnostico = self._validar_linha_csv_local(
                campos,
                lotes_empresa=lotes_empresa,
                empresas_por_gln=empresas_por_gln,
            )
            if estado == "Valida":
                validas_local += 1
            elif estado == "Pendente BD":
                pendentes_bd += 1
            else:
                invalidas_local += 1

            linhas_prev.append(
                {
                    "linha_csv": num_linha,
                    "estado": estado,
                    "diagnostico": diagnostico,
                    "campos": campos,
                }
            )

        return {
            "ficheiro": str(ficheiro),
            "nome_ficheiro": ficheiro.name,
            "total_linhas": len(linhas_prev),
            "validas_local": validas_local,
            "pendentes_bd": pendentes_bd,
            "invalidas_local": invalidas_local,
            "linhas": linhas_prev,
        }

    def importar_csv_eventos(self, caminho_csv: Path | str) -> dict[str, Any]:
        """Executa a importação na BD via stg_eventos + sp_importar_eventos e devolve relatório."""
        prev = self.previsualizar_csv_eventos(caminho_csv)
        if prev["total_linhas"] == 0:
            raise ErroValidacao("O ficheiro CSV não contém linhas de dados para importar.")

        linhas_brutas = [item["campos"] for item in prev["linhas"]]
        resumo, erros_bd = self._dados.importar_eventos_via_staging(linhas_brutas)

        return {
            "ficheiro": prev["ficheiro"],
            "nome_ficheiro": prev["nome_ficheiro"],
            "id_execucao": str(resumo.get("id_execucao") or ""),
            "total_linhas": prev["total_linhas"],
            "importados": int(resumo.get("importados") or 0),
            "ignorados_duplicados": int(resumo.get("ignorados_duplicados") or 0),
            "rejeitados": int(resumo.get("rejeitados") or 0),
            "erros_bd": erros_bd,
            "previsualizacao": prev,
        }

    def contar_staging_eventos(self) -> int:
        return self._dados.contar_staging_eventos()

    def exportar_relatorio_erros_txt(
        self,
        relatorio: dict[str, Any],
        caminho_destino: Path | str,
    ) -> Path:
        """Grava o relatório de erros de importação CSV num ficheiro de texto UTF-8."""
        destino = Path(caminho_destino)
        linhas_txt = [
            "========================================================================",
            "BookLedger — Relatório de Importação de Eventos CSV (Aplicação A / RF05)",
            "========================================================================",
            f"Ficheiro       : {relatorio.get('ficheiro', '')}",
            f"ID Execução BD : {relatorio.get('id_execucao', '')}",
            f"Total linhas   : {relatorio.get('total_linhas', 0)}",
            f"Importados     : {relatorio.get('importados', 0)}",
            f"Duplicados     : {relatorio.get('ignorados_duplicados', 0)}",
            f"Rejeitados     : {relatorio.get('rejeitados', 0)}",
            "------------------------------------------------------------------------",
            "Erros registados em dbo.erro_importacao:",
        ]
        erros = relatorio.get("erros_bd", [])
        if not erros:
            linhas_txt.append("  (Sem erros registados na base de dados.)")
        else:
            for err in erros:
                linhas_txt.append(
                    f"  - [Erro #{err.get('id_erro')}] Linha {err.get('linha')} | "
                    f"{err.get('campo')}={err.get('valor')} | {err.get('motivo')}"
                )
        destino.write_text("\n".join(linhas_txt) + "\n", encoding="utf-8")
        return destino

    # ------------------------------------------------------------------
    # RF08 — Alertas da empresa e notificações
    # ------------------------------------------------------------------
    def atualizar_alertas_periodicos(self) -> dict[str, Any]:
        return self._dados.atualizar_alertas_periodicos()

    def listar_alertas(
        self,
        *,
        prioridade: str = "Todas",
        nivel: str = "Todos",
        estado: str = "Ativo",
        tipo_alerta: str = "Todos",
    ) -> list[dict[str, Any]]:
        if prioridade != "Todas" and prioridade not in PRIORIDADES_ALERTA:
            raise ErroValidacao(f"Prioridade inválida: '{prioridade}'.")
        if estado != "Todos" and estado not in ESTADOS_ALERTA:
            raise ErroValidacao(f"Estado de alerta inválido: '{estado}'.")
        if tipo_alerta != "Todos" and tipo_alerta not in TIPOS_ALERTA:
            raise ErroValidacao(f"Tipo de alerta inválido: '{tipo_alerta}'.")

        nivel_int: int | None = None
        if nivel and nivel != "Todos":
            try:
                nivel_int = int(nivel)
            except ValueError as exc:
                raise ErroValidacao(f"Nível de alerta inválido: '{nivel}'.") from exc
            if nivel_int not in NIVEIS_ALERTA:
                raise ErroValidacao("O nível de alerta deve estar entre 1 e 4.")

        return self._dados.listar_alertas_empresa(
            prioridade=prioridade,
            nivel=nivel_int,
            estado=estado,
            tipo_alerta=tipo_alerta,
        )

    def resolver_alerta(self, id_alerta: int, nota_resolucao: str = "") -> dict[str, Any]:
        if not id_alerta:
            raise ErroValidacao("Selecione um alerta ativo para resolver.")
        nota = validar_texto_opcional(nota_resolucao, "Nota de resolução", max_len=300)
        return self._dados.resolver_alerta(int(id_alerta), nota_resolucao=nota)

    def listar_notificacoes(self, apenas_nao_lidas: bool = False) -> list[dict[str, Any]]:
        return self._dados.listar_notificacoes(apenas_nao_lidas=apenas_nao_lidas)

    def obter_preferencia_notificacoes(self) -> bool:
        return bool(self.sessao.notificar_alertas_alta)

    def atualizar_preferencia_notificacoes(self, ativo: bool) -> bool:
        res = self._dados.atualizar_pref_notificacoes(bool(ativo))
        novo_estado = bool(res.get("notificar_alertas_alta", ativo))
        self.sessao.notificar_alertas_alta = novo_estado
        return novo_estado

    def marcar_notificacao_lida(self, id_notificacao: int | None = None) -> int:
        return self._dados.marcar_notificacao_lida(
            int(id_notificacao) if id_notificacao is not None else None
        )
