"""definir_passwords_seed.py — Utilitário de equipa (Apps A, B e C) sem passwords em claro.

Define ou atualiza o hash PBKDF2-HMAC-SHA256 (200.000 iterações, mantendo o salt
único de 16 bytes de cada conta) nas 19 contas de demonstração criadas por
sql/09_seed_complementar.sql (ou numa conta específica com --username).

A palavra-passe NUNCA fica guardada no código nem no repositório Git: é fornecida
por prompt interativo (oculto), pela variável de ambiente BOOKLEDGER_DEMO_PASSWORD
ou pelo argumento --password.

Exemplos de execução (a partir de TG/):
  python loader/definir_passwords_seed.py
  python loader/definir_passwords_seed.py --username op.pescasnorte
  python loader/definir_passwords_seed.py --servidor localhost\\SQLEXPRESS
"""

from __future__ import annotations

import argparse
import getpass
import os
import sys
from pathlib import Path
from typing import Any

RAIZ_TG = Path(__file__).resolve().parent.parent
if str(RAIZ_TG) not in sys.path:
    sys.path.insert(0, str(RAIZ_TG))

import pyodbc  # noqa: E402

from common.auth import calcular_hash_password  # noqa: E402
from common.db import (  # noqa: E402
    DRIVERS_PREFERIDOS,
    ErroBaseDados,
    ErroConfiguracao,
    LigacaoBD,
    carregar_config,
    extrair_mensagem_sql,
)


def _escolher_driver(driver_cfg: str) -> str:
    disponiveis = list(pyodbc.drivers())
    if driver_cfg and (not disponiveis or driver_cfg in disponiveis):
        return driver_cfg
    for cand in DRIVERS_PREFERIDOS:
        if cand in disponiveis:
            return cand
    return driver_cfg or DRIVERS_PREFERIDOS[0]


def _abrir_ligacao_admin(args: argparse.Namespace) -> LigacaoBD:
    driver_cfg = args.driver or ""
    servidor = (args.servidor or "").strip()
    porta = (args.porta or "").strip()
    base_dados = (args.base_dados or "").strip()

    if not servidor:
        try:
            cfg = carregar_config()
            sec = cfg["sqlserver"]
            driver_cfg = driver_cfg or sec.get("driver", "").strip()
            servidor = sec.get("servidor", "").strip()
            porta = porta or sec.get("porta", "").strip()
            base_dados = base_dados or sec.get("base_dados", "RastreabilidadeBD").strip()
        except ErroConfiguracao:
            servidor = r"localhost\SQLEXPRESS"
            base_dados = base_dados or "RastreabilidadeBD"

    base_dados = base_dados or "RastreabilidadeBD"
    driver = _escolher_driver(driver_cfg)
    destino = f"{servidor},{porta}" if porta else servidor

    partes = [
        f"DRIVER={{{driver}}}",
        f"SERVER={destino}",
        f"DATABASE={base_dados}",
    ]

    db_user = (args.db_user or "").strip()
    if db_user:
        db_pwd = args.db_password or os.environ.get("BOOKLEDGER_DB_PWD_ADMIN", "")
        if not db_pwd:
            db_pwd = getpass.getpass(f"Palavra-passe do login SQL '{db_user}': ")
        partes.append(f"UID={{{db_user.replace('}', '}}')}}}")
        partes.append(f"PWD={{{db_pwd.replace('}', '}}')}}}")
    else:
        partes.append("Trusted_Connection=yes")

    partes.extend(["Encrypt=yes", "TrustServerCertificate=yes", "APP=BookLedger-SeedPasswords"])
    conn_str = ";".join(partes) + ";"

    try:
        conn = pyodbc.connect(conn_str, autocommit=True, timeout=10)
    except Exception as exc:
        raise ErroBaseDados(extrair_mensagem_sql(exc), causa=exc) from exc

    return LigacaoBD(conn)


def _obter_password_alvo(args: argparse.Namespace) -> str:
    pwd = args.password or os.environ.get("BOOKLEDGER_DEMO_PASSWORD", "")
    if pwd:
        return pwd

    if not sys.stdin.isatty():
        raise SystemExit(
            "Erro: indique a palavra-passe via BOOKLEDGER_DEMO_PASSWORD, --password ou terminal interativo."
        )

    p1 = getpass.getpass("Nova palavra-passe de demonstração para as contas seed: ")
    if len(p1) < 8:
        raise SystemExit("Erro: a palavra-passe deve ter pelo menos 8 caracteres.")
    p2 = getpass.getpass("Confirmar palavra-passe: ")
    if p1 != p2:
        raise SystemExit("Erro: as palavras-passe não coincidem.")
    return p1


def _ler_contas(bd: LigacaoBD, username: str | None) -> list[dict[str, Any]]:
    if username:
        return bd.consultar(
            """
            SELECT
                id_utilizador, username, nome, perfil, id_empresa,
                password_salt, iteracoes, ativo, notificar_alertas_alta
            FROM dbo.utilizador
            WHERE username = ?
            ORDER BY id_utilizador ASC
            """,
            (username.strip(),),
        )
    return bd.consultar(
        """
        SELECT
            id_utilizador, username, nome, perfil, id_empresa,
            password_salt, iteracoes, ativo, notificar_alertas_alta
        FROM dbo.utilizador
        ORDER BY perfil ASC, username ASC
        """
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Define o hash PBKDF2-HMAC-SHA256 das contas seed na BD local (sem passwords em claro no Git)."
    )
    parser.add_argument("--servidor", help="Instância SQL Server (padrão: config.ini ou localhost\\SQLEXPRESS)")
    parser.add_argument("--porta", help="Porta TCP opcional (vazia para instância nomeada)")
    parser.add_argument("--base-dados", dest="base_dados", help="Nome da base de dados (padrão: RastreabilidadeBD)")
    parser.add_argument("--driver", help="Driver ODBC (opcional; detetado automaticamente)")
    parser.add_argument("--db-user", dest="db_user", help="Login SQL dbo/sa opcional (vazio = Windows Auth)")
    parser.add_argument("--db-password", dest="db_password", help="Password do login SQL (ou env BOOKLEDGER_DB_PWD_ADMIN)")
    parser.add_argument("--username", help="Atualizar apenas uma conta específica (ex.: op.pescasnorte)")
    parser.add_argument("--password", help="Password de demonstração (ou env BOOKLEDGER_DEMO_PASSWORD / prompt)")
    args = parser.parse_args()

    password_alvo = _obter_password_alvo(args)
    if len(password_alvo) < 8:
        print("Erro: a palavra-passe deve ter pelo menos 8 caracteres.", file=sys.stderr)
        return 1

    with _abrir_ligacao_admin(args) as bd:
        contas = _ler_contas(bd, args.username)
        if not contas:
            alvo = f" '{args.username}'" if args.username else ""
            print(f"Nenhuma conta encontrada em dbo.utilizador{alvo}.", file=sys.stderr)
            return 1

        atualizadas = 0
        for conta in contas:
            novo_hash = calcular_hash_password(
                password=password_alvo,
                salt_hex=str(conta["password_salt"]),
                iteracoes=int(conta["iteracoes"]),
            )
            bd.executar_sp_com_resultado(
                """
                EXEC dbo.sp_atualizar_utilizador
                    @id_utilizador          = ?,
                    @nome                   = ?,
                    @perfil                 = ?,
                    @id_empresa             = ?,
                    @ativo                  = ?,
                    @notificar_alertas_alta = ?,
                    @password_hash          = ?,
                    @password_salt          = ?,
                    @iteracoes              = ?
                """,
                (
                    int(conta["id_utilizador"]),
                    str(conta["nome"]),
                    str(conta["perfil"]),
                    int(conta["id_empresa"]) if conta["id_empresa"] is not None else None,
                    1 if conta["ativo"] else 0,
                    1 if conta["notificar_alertas_alta"] else 0,
                    novo_hash,
                    str(conta["password_salt"]).strip().upper(),
                    int(conta["iteracoes"]),
                ),
            )
            atualizadas += 1
            print(f"  [OK] {conta['perfil']:<14} | {conta['username']:<20} | {conta['nome']}")

    print(f"\nConcluído: {atualizadas} conta(s) atualizada(s) com hash PBKDF2-HMAC-SHA256 único.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"[ERRO] {exc}", file=sys.stderr)
        sys.exit(1)
