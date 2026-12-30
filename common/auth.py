"""Autenticação PBKDF2-HMAC-SHA256 e gestão de sessão assinada (RNF03).

Alinhado com dbo.sp_obter_parametros_auth, dbo.sp_autenticar e dbo.sp_terminar_sessao
(sql/03_procedures.sql) e com o povoamento em sql/09_seed_complementar.sql.
"""

from __future__ import annotations

import hashlib
from dataclasses import dataclass

from common.db import ErroBaseDados, LigacaoBD

ITERACOES_PADRAO = 200_000


class ErroAutenticacao(Exception):
    """Credenciais inválidas, conta inativa ou perfil incompatível."""


@dataclass
class SessaoUtilizador:
    """Informação da sessão autenticada e assinada no SQL Server (SESSION_CONTEXT)."""

    id_utilizador: int
    username: str
    nome: str
    perfil: str
    id_empresa: int | None
    nome_empresa: str | None
    gln_empresa: str | None
    tipo_empresa: str | None
    notificar_alertas_alta: bool
    # Preenchidos apenas no perfil GestorLoja (Aplicação B)
    id_loja: int | None = None
    codigo_loja: str | None = None


def calcular_hash_password(
    password: str,
    salt_hex: str,
    iteracoes: int = ITERACOES_PADRAO,
) -> str:
    """Calcula o hash PBKDF2-HMAC-SHA256 em hexadecimal maiúsculo (CHAR(64))."""
    if not password:
        raise ErroAutenticacao("Indique a palavra-passe.")
    try:
        salt_bytes = bytes.fromhex(salt_hex.strip())
    except ValueError as exc:
        raise ErroAutenticacao("Parâmetros criptográficos inválidos na base de dados.") from exc

    dk = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        salt_bytes,
        int(iteracoes),
    )
    return dk.hex().upper()


def autenticar(
    bd: LigacaoBD,
    username: str,
    password: str,
    perfil_esperado: str = "Operador",
) -> SessaoUtilizador:
    """Autentica um utilizador e ativa o SESSION_CONTEXT assinado na ligação SQL."""
    utilizador = (username or "").strip()
    if not utilizador or not password:
        raise ErroAutenticacao("Indique o nome de utilizador e a palavra-passe.")

    try:
        params = bd.consultar_um(
            "EXEC dbo.sp_obter_parametros_auth @username = ?",
            (utilizador,),
        )
    except ErroBaseDados as exc:
        raise ErroAutenticacao(str(exc)) from exc

    if not params:
        raise ErroAutenticacao(
            "Credenciais inválidas, conta inativa ou perfil incompatível com esta aplicação."
        )

    perfil_bd = str(params["perfil"]).strip()
    if perfil_esperado and perfil_bd != perfil_esperado:
        raise ErroAutenticacao(
            f"A conta '{utilizador}' tem perfil '{perfil_bd}', "
            f"mas esta aplicação requer o perfil '{perfil_esperado}'."
        )

    hash_hex = calcular_hash_password(
        password=password,
        salt_hex=str(params["password_salt"]),
        iteracoes=int(params["iteracoes"]),
    )

    try:
        linha = bd.consultar_um(
            "EXEC dbo.sp_autenticar @username = ?, @password_hash = ?",
            (utilizador, hash_hex),
        )
    except ErroBaseDados as exc:
        raise ErroAutenticacao(str(exc)) from exc

    if not linha:
        raise ErroAutenticacao("Não foi possível iniciar a sessão na base de dados.")

    return SessaoUtilizador(
        id_utilizador=int(linha["id_utilizador"]),
        username=str(linha["username"]).strip(),
        nome=str(linha["nome"]).strip(),
        perfil=str(linha["perfil"]).strip(),
        id_empresa=int(linha["id_empresa"]) if linha.get("id_empresa") is not None else None,
        nome_empresa=(
            str(linha["nome_empresa"]).strip() if linha.get("nome_empresa") is not None else None
        ),
        gln_empresa=(
            str(linha["gln_empresa"]).strip() if linha.get("gln_empresa") is not None else None
        ),
        tipo_empresa=(
            str(linha["tipo_empresa"]).strip() if linha.get("tipo_empresa") is not None else None
        ),
        notificar_alertas_alta=bool(linha.get("notificar_alertas_alta")),
        id_loja=int(linha["id_loja"]) if linha.get("id_loja") is not None else None,
        codigo_loja=(
            str(linha["codigo_loja"]).strip() if linha.get("codigo_loja") is not None else None
        ),
    )


def terminar_sessao(bd: LigacaoBD) -> None:
    """Limpa o SESSION_CONTEXT no SQL Server de forma segura."""
    if not bd.ativa:
        return
    try:
        bd.executar("EXEC dbo.sp_terminar_sessao")
    except Exception:
        pass
