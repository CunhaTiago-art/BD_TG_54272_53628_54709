"""Constantes de domínio e validadores para a Aplicação A (Elemento 1).

Alinhado estritamente com as restrições CHECK/UNIQUE de sql/01_criar_bd_e_tabelas.sql,
sql/03_procedures.sql e o formato oficial dos ficheiros em TG/csv/.
"""

from __future__ import annotations

import csv
import hashlib
import re
from datetime import date, datetime
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from pathlib import Path

TIPOS_EVENTO_OFICIAIS: tuple[str, ...] = (
    "Captura",
    "Producao",
    "Transformacao",
    "Transporte",
    "Recepcao",
    "Armazenamento",
    "Embalamento",
    "Expedicao",
    "Venda",
    "Recolha",
    "Correcao",
)

# Eventos registáveis no separador normal da App A (exclui Venda [App B] e Correcao [aba dedicada])
TIPOS_EVENTO_REGISTO_OPERADOR: tuple[str, ...] = (
    "Captura",
    "Producao",
    "Transformacao",
    "Transporte",
    "Recepcao",
    "Armazenamento",
    "Embalamento",
    "Expedicao",
    "Recolha",
)

TIPOS_EMPRESA_RECOLHA: tuple[str, ...] = (
    "Produtor",
    "Transformador",
    "Distribuidor",
    "Loja",
)

TIPOS_DOCUMENTO: tuple[str, ...] = (
    "ANL",
    "AWB",
    "BL",
    "CC",
    "CERT",
    "CF",
    "CMR",
    "CS",
    "DAU",
    "DSCE",
    "FT",
    "GCA",
    "GR",
    "NF",
    "RASFF",
    "Outro",
)

DESCRICOES_DOCUMENTO: dict[str, str] = {
    "ANL": "ANL — Análise Laboratorial",
    "AWB": "AWB — Carta de Porte Aéreo",
    "BL": "BL — Conhecimento de Embarque Marítimo",
    "CC": "CC — Certificado de Captura",
    "CERT": "CERT — Certificado de Qualidade / Origem",
    "CF": "CF — Certificado Fitossanitário",
    "CMR": "CMR — Guia de Transporte Rodoviário",
    "CS": "CS — Certificado Sanitário",
    "DAU": "DAU — Declaração Aduaneira Única",
    "DSCE": "DSCE — Documento Sanitário Comum de Entrada",
    "FT": "FT — Fatura",
    "GCA": "GCA — Guia de Circulação / Abate",
    "GR": "GR — Guia de Remessa / Transporte",
    "NF": "NF — Nota Fiscal",
    "RASFF": "RASFF — Notificação de Alerta Alimentar",
    "Outro": "Outro — Outro Documento",
}

ESTADOS_LOTE: tuple[str, ...] = ("Disponivel", "Esgotado", "Recolhido")
PRIORIDADES_ALERTA: tuple[str, ...] = ("Alta", "Media", "Baixa")
NIVEIS_ALERTA: tuple[int, ...] = (1, 2, 3, 4)
ESTADOS_ALERTA: tuple[str, ...] = ("Ativo", "Resolvido")
TIPOS_ALERTA: tuple[str, ...] = (
    "QuebraFrio",
    "Atraso",
    "Validade",
    "Recolha",
    "VendaLoteRecolhido",
    "FornecedorAlertas",
    "TransitoLongo",
    "CadeiaComprometida",
    "EncadeamentoQuebrado",
)

COLUNAS_CSV_EVENTOS: tuple[str, ...] = (
    "codigo_lote",
    "ordem",
    "tipo_evento",
    "data_hora",
    "gln_entidade",
    "localizacao",
    "latitude",
    "longitude",
    "temperatura",
    "documento_tipo",
    "documento_ref",
    "ordem_corrigida",
    "observacoes",
)

_RE_CODIGO_LOTE = re.compile(r"^[A-Z0-9_-]{3,30}$")
_RE_PAIS_ISO = re.compile(r"^[A-Z]{2}$")
_RE_HEX_64 = re.compile(r"^[0-9A-F]{64}$")
_RE_DATA_ISO = re.compile(r"^\d{4}-\d{2}-\d{2}$")
_RE_DATA_HORA_ISO = re.compile(r"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}$")


class ErroValidacao(ValueError):
    """Erro de validação dos dados introduzidos pelo utilizador ou lidos de CSV."""


def gs1_valido(codigo: str) -> bool:
    """Valida formato e dígito de controlo GS1-13 (EAN-13 / GLN-13)."""
    limpo = (codigo or "").strip()
    if len(limpo) != 13 or not limpo.isdigit():
        return False
    soma = sum(int(d) * (1 if idx % 2 == 0 else 3) for idx, d in enumerate(limpo[:12]))
    digito = (10 - (soma % 10)) % 10
    return digito == int(limpo[12])


def validar_texto_obrigatorio(valor: str, nome_campo: str, max_len: int = 200) -> str:
    limpo = (valor or "").strip()
    if not limpo:
        raise ErroValidacao(f"O campo '{nome_campo}' é obrigatório.")
    if len(limpo) > max_len:
        raise ErroValidacao(
            f"O campo '{nome_campo}' excede o limite máximo de {max_len} caracteres."
        )
    return limpo


def validar_texto_opcional(valor: str, nome_campo: str, max_len: int = 300) -> str | None:
    limpo = (valor or "").strip()
    if not limpo:
        return None
    if len(limpo) > max_len:
        raise ErroValidacao(
            f"O campo '{nome_campo}' excede o limite máximo de {max_len} caracteres."
        )
    return limpo


def validar_codigo_lote(valor: str) -> str:
    codigo = (valor or "").strip().upper()
    if not _RE_CODIGO_LOTE.match(codigo):
        raise ErroValidacao(
            "Código de lote inválido: use 3 a 30 caracteres (letras A-Z, dígitos 0-9, '-' ou '_')."
        )
    return codigo


def validar_pais_iso(valor: str) -> str:
    pais = (valor or "").strip().upper()
    if not _RE_PAIS_ISO.match(pais):
        raise ErroValidacao(
            "País de origem inválido: indique o código ISO de 2 letras maiúsculas (ex.: PT, NO, ES)."
        )
    return pais


def validar_data_iso(valor: str, nome_campo: str = "Data") -> date:
    texto = (valor or "").strip()
    if not _RE_DATA_ISO.match(texto):
        raise ErroValidacao(f"{nome_campo} inválida: use o formato YYYY-MM-DD (ex.: 2026-12-16).")
    try:
        return date.fromisoformat(texto)
    except ValueError as exc:
        raise ErroValidacao(f"{nome_campo} inexistente no calendário: '{texto}'.") from exc


def validar_data_hora_iso(valor: str, nome_campo: str = "Data/Hora") -> datetime:
    texto = (valor or "").strip()
    if not _RE_DATA_HORA_ISO.match(texto):
        raise ErroValidacao(
            f"{nome_campo} inválida: use o formato ISO YYYY-MM-DDTHH:MM:SS (ex.: 2026-12-16T14:30:00)."
        )
    normalizado = texto.replace(" ", "T")
    try:
        return datetime.fromisoformat(normalizado).replace(microsecond=0)
    except ValueError as exc:
        raise ErroValidacao(f"{nome_campo} inválida: '{texto}'.") from exc


def formatar_data_hora_iso(dt: datetime) -> str:
    return dt.replace(microsecond=0).strftime("%Y-%m-%dT%H:%M:%S")


def validar_decimal(
    valor: str,
    nome_campo: str,
    *,
    minimo: Decimal | None = None,
    maximo: Decimal | None = None,
    estritamente_positivo: bool = False,
    opcional: bool = False,
    casas_decimais: int | None = None,
) -> Decimal | None:
    texto = (valor or "").strip()
    if not texto:
        if opcional:
            return None
        raise ErroValidacao(f"O campo '{nome_campo}' é obrigatório.")

    normalizado = texto.replace(",", ".")
    try:
        numero = Decimal(normalizado)
    except InvalidOperation as exc:
        raise ErroValidacao(f"{nome_campo} inválida (valor não numérico): '{texto}'.") from exc

    if not numero.is_finite():
        raise ErroValidacao(f"{nome_campo} inválida: '{texto}'.")

    if estritamente_positivo and numero <= Decimal("0"):
        raise ErroValidacao(f"O campo '{nome_campo}' tem de ser superior a zero.")
    if minimo is not None and numero < minimo:
        raise ErroValidacao(f"O campo '{nome_campo}' não pode ser inferior a {minimo}.")
    if maximo is not None and numero > maximo:
        raise ErroValidacao(f"O campo '{nome_campo}' não pode ser superior a {maximo}.")

    if casas_decimais is not None:
        quant = Decimal("1").scaleb(-casas_decimais)
        numero = numero.quantize(quant, rounding=ROUND_HALF_UP)

    # Normaliza -0.00 para 0.00
    if numero == Decimal("0"):
        numero = abs(numero)

    return numero


def validar_coordenadas(
    lat_str: str,
    lon_str: str,
) -> tuple[Decimal | None, Decimal | None]:
    lat_limpo = (lat_str or "").strip()
    lon_limpo = (lon_str or "").strip()

    if not lat_limpo and not lon_limpo:
        return None, None
    if bool(lat_limpo) != bool(lon_limpo):
        raise ErroValidacao(
            "Latitude e longitude têm de ser preenchidas em conjunto ou deixadas ambas vazias."
        )

    lat = validar_decimal(
        lat_limpo,
        "Latitude",
        minimo=Decimal("-90"),
        maximo=Decimal("90"),
        casas_decimais=6,
    )
    lon = validar_decimal(
        lon_limpo,
        "Longitude",
        minimo=Decimal("-180"),
        maximo=Decimal("180"),
        casas_decimais=6,
    )
    return lat, lon


def validar_temperatura(valor: str, *, opcional: bool = True) -> Decimal | None:
    return validar_decimal(
        valor,
        "Temperatura (°C)",
        minimo=Decimal("-60.00"),
        maximo=Decimal("60.00"),
        opcional=opcional,
        casas_decimais=2,
    )


def validar_tipo_documento(valor: str, *, opcional: bool = True) -> str | None:
    texto = (valor or "").strip()
    if not texto:
        if opcional:
            return None
        raise ErroValidacao("Indique o tipo de documento.")

    upper = texto.upper()
    normalizado = "Outro" if upper == "OUTRO" else upper
    if normalizado not in TIPOS_DOCUMENTO:
        raise ErroValidacao(
            f"Tipo de documento inválido: '{texto}'. "
            f"Valores aceites: {', '.join(TIPOS_DOCUMENTO)}."
        )
    return normalizado


def validar_hash_sha256(valor: str, *, opcional: bool = True) -> str | None:
    texto = (valor or "").strip().upper()
    if not texto:
        if opcional:
            return None
        raise ErroValidacao("O hash SHA-256 do ficheiro é obrigatório.")
    if not _RE_HEX_64.match(texto):
        raise ErroValidacao(
            "O hash SHA-256 deve conter exatamente 64 caracteres hexadecimais (0-9, A-F)."
        )
    return texto


def calcular_sha256_ficheiro(caminho: Path | str) -> str:
    """Calcula o hash SHA-256 (hexadecimal maiúsculo) de um ficheiro local."""
    ficheiro = Path(caminho)
    if not ficheiro.is_file():
        raise ErroValidacao(f"Ficheiro não encontrado: {ficheiro}")
    h = hashlib.sha256()
    with ficheiro.open("rb") as f:
        while True:
            bloco = f.read(65536)
            if not bloco:
                break
            h.update(bloco)
    return h.hexdigest().upper()


def ler_csv_eventos(caminho: Path | str) -> list[tuple[int, dict[str, str]]]:
    """Lê um ficheiro CSV de eventos (delimitador ';', UTF-8) validando o cabeçalho oficial."""
    ficheiro = Path(caminho)
    if not ficheiro.is_file():
        raise ErroValidacao(f"Ficheiro CSV não encontrado: {ficheiro}")

    try:
        with ficheiro.open("r", encoding="utf-8-sig", newline="") as f:
            reader = csv.DictReader(f, delimiter=";")
            if reader.fieldnames is None:
                raise ErroValidacao("O ficheiro CSV está vazio ou não possui cabeçalho.")

            cabecalho = [c.strip() for c in reader.fieldnames]
            esperado = list(COLUNAS_CSV_EVENTOS)
            if cabecalho != esperado:
                raise ErroValidacao(
                    "Cabeçalho CSV inválido (esperado delimitador ';' e as 13 colunas oficiais).\n"
                    f"Esperado: {';'.join(esperado)}\n"
                    f"Encontrado: {';'.join(cabecalho)}"
                )

            linhas: list[tuple[int, dict[str, str]]] = []
            for num_linha, row in enumerate(reader, start=2):
                # Ignora linhas completamente em branco no fim do ficheiro
                valores = {
                    col: (row.get(col) or "").replace("\r", "").strip()
                    for col in COLUNAS_CSV_EVENTOS
                }
                if not any(valores.values()):
                    continue
                linhas.append((num_linha, valores))
            return linhas
    except UnicodeDecodeError as exc:
        raise ErroValidacao(
            "Codificação inválida: o ficheiro CSV tem de estar guardado em UTF-8."
        ) from exc
    except csv.Error as exc:
        raise ErroValidacao(f"Erro de leitura CSV: {exc}") from exc
