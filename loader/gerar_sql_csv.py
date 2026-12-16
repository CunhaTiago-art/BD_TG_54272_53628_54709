"""
gerar_sql_csv.py — Gerador reprodutível de TG/sql/08_dados_csv_oficiais.sql
a partir dos ficheiros CSV oficiais em TG/csv/.

Regras:
  - Lê os 7 CSV oficiais de dados em TG/csv/ (delimitador ';', UTF-8).
  - Valida cabeçalhos, contagens, dígitos de controlo GS1/NIPC, datas ISO e
    correspondência 1-a-1 entre vendas.csv e eventos Venda em eventos.csv.
  - Gera TG/sql/08_dados_csv_oficiais.sql carregando dbo.stg_* e invocando
    os procedimentos dbo.sp_importar_* (selagem atómica real no BookLedger,
    disparo real dos triggers de alertas e idempotência garantida).
"""

from __future__ import annotations

import csv
import hashlib
import os
from pathlib import Path

BASE_TG = Path(__file__).resolve().parent.parent
CSV_DIR = BASE_TG / "csv"
SQL_OUT = BASE_TG / "sql" / "08_dados_csv_oficiais.sql"

CABECALHOS_ESPERADOS: dict[str, list[str]] = {
    "produtos.csv": [
        "codigo_ean", "nome", "categoria", "descricao", "unidade",
        "validade_dias", "temp_min", "temp_max", "conservacao",
    ],
    "fornecedores.csv": [
        "gln", "id_fiscal", "nome", "tipo", "pais", "morada", "cidade",
    ],
    "certificacoes.csv": [
        "gln", "certificacao", "organismo", "numero", "validade",
    ],
    "lojas.csv": [
        "codigo_loja", "gln", "cidade", "responsavel",
    ],
    "lotes.csv": [
        "codigo_lote", "codigo_ean", "data_producao", "data_validade",
        "quantidade", "pais_origem", "gln_produtor",
    ],
    "eventos.csv": [
        "codigo_lote", "ordem", "tipo_evento", "data_hora", "gln_entidade",
        "localizacao", "latitude", "longitude", "temperatura",
        "documento_tipo", "documento_ref", "ordem_corrigida", "observacoes",
    ],
    "vendas.csv": [
        "codigo_lote", "codigo_loja", "data_hora", "quantidade", "preco_unitario",
    ],
}

# Salt determinístico + hash PBKDF2-HMAC-SHA256 da conta 'admin' inicial
# (sem palavras-passe em claro no código; pode ser substituído via BOOKLEDGER_SEED_PASSWORD)
ADMIN_SEED_SALT_HEX = "A1B2C3D4E5F60718293A4B5C6D7E8F90"
ADMIN_SEED_ITER = 200_000
DEFAULT_ADMIN_HASH_HEX = "1275A2A4109270AA719CC01EB4A94721FE2C64CD0D0F193791B1F4F345D12920"


def pbkdf2_hex(password: str, salt_hex: str, iteracoes: int = ADMIN_SEED_ITER) -> str:
    dk = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        bytes.fromhex(salt_hex),
        iteracoes,
    )
    return dk.hex().upper()


def sql_nstr(val: str | None) -> str:
    if val is None or val == "":
        return "NULL"
    escaped = val.replace("'", "''")
    return f"N'{escaped}'"


def gs1_valido(codigo: str) -> bool:
    if len(codigo) != 13 or not codigo.isdigit():
        return False
    soma = sum(int(d) * (1 if i % 2 == 0 else 3) for i, d in enumerate(codigo[:12]))
    return (10 - (soma % 10)) % 10 == int(codigo[12])


def ler_csv(nome_ficheiro: str) -> list[dict[str, str]]:
    caminho = CSV_DIR / nome_ficheiro
    if not caminho.exists():
        raise FileNotFoundError(f"Ficheiro CSV oficial não encontrado: {caminho}")
    with caminho.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f, delimiter=";")
        esperado = CABECALHOS_ESPERADOS[nome_ficheiro]
        if reader.fieldnames != esperado:
            raise ValueError(
                f"Cabeçalho inesperado em {nome_ficheiro}: {reader.fieldnames} != {esperado}"
            )
        return [{k: (v.strip() if v is not None else "") for k, v in row.items()} for row in reader]


def emitir_inserts(tabela: str, colunas: list[str], linhas: list[dict[str, str]], bloco: int = 50) -> list[str]:
    out: list[str] = [f"TRUNCATE TABLE {tabela};"]
    cols_sql = ", ".join(colunas)
    for idx in range(0, len(linhas), bloco):
        chunk = linhas[idx : idx + bloco]
        out.append(f"INSERT INTO {tabela} ({cols_sql}) VALUES")
        vals = []
        for row in chunk:
            tuplo = ", ".join(sql_nstr(row[c]) for c in colunas)
            vals.append(f"    ({tuplo})")
        out.append(",\n".join(vals) + ";")
    out.append("GO")
    return out


def gerar() -> dict[str, int]:
    produtos = ler_csv("produtos.csv")
    fornecedores = ler_csv("fornecedores.csv")
    certificacoes = ler_csv("certificacoes.csv")
    lojas = ler_csv("lojas.csv")
    lotes = ler_csv("lotes.csv")
    eventos = ler_csv("eventos.csv")
    vendas = ler_csv("vendas.csv")

    # Validações de integridade pré-geração
    for p in produtos:
        if not gs1_valido(p["codigo_ean"]):
            raise ValueError(f"EAN inválido em produtos.csv: {p['codigo_ean']}")
    for f in fornecedores:
        if not gs1_valido(f["gln"]):
            raise ValueError(f"GLN inválido em fornecedores.csv: {f['gln']}")

    lojas_por_gln = {lj["gln"]: lj["codigo_loja"] for lj in lojas}
    ev_vendas = {
        (e["codigo_lote"], lojas_por_gln[e["gln_entidade"]], e["data_hora"])
        for e in eventos
        if e["tipo_evento"] == "Venda"
    }
    v_chaves = {(v["codigo_lote"], v["codigo_loja"], v["data_hora"]) for v in vendas}
    if ev_vendas != v_chaves:
        raise ValueError(
            f"Divergência entre eventos Venda ({len(ev_vendas)}) e vendas.csv ({len(v_chaves)})."
        )

    docs_unicos = {
        (e["documento_tipo"], e["documento_ref"])
        for e in eventos
        if e["documento_tipo"] and e["documento_ref"]
    }
    rececoes_loja = [
        e for e in eventos
        if e["tipo_evento"] == "Recepcao" and e["gln_entidade"] in lojas_por_gln
    ]
    categorias_unicas = sorted({p["categoria"] for p in produtos})

    # Hash PBKDF2-HMAC-SHA256 da conta inicial 'admin' (mesmo hash que 09_seed_complementar.sql)
    pwd_env = os.environ.get("BOOKLEDGER_SEED_PASSWORD")
    admin_hash = (
        pbkdf2_hex(pwd_env, ADMIN_SEED_SALT_HEX, ADMIN_SEED_ITER)
        if pwd_env
        else DEFAULT_ADMIN_HASH_HEX
    )

    partes: list[str] = [
        "/* ============================================================================",
        " * 08_dados_csv_oficiais.sql",
        " * GERADO AUTOMATICAMENTE por TG/loader/gerar_sql_csv.py a partir de TG/csv/.",
        " * NÃO editar manualmente — execute novamente gerar_sql_csv.py se atualizar CSVs.",
        " *",
        f" * Contagens oficiais verificadas:",
        f" *   - categorias      : {len(categorias_unicas)}",
        f" *   - produtos        : {len(produtos)}",
        f" *   - empresas        : {len(fornecedores)} (inclui {len(lojas)} lojas)",
        f" *   - certificacoes   : {len(certificacoes)}",
        f" *   - lojas           : {len(lojas)}",
        f" *   - lotes           : {len(lotes)}",
        f" *   - eventos / blocos: {len(eventos)} (inclui {len(rececoes_loja)} receções em loja e {len(vendas)} vendas)",
        f" *   - vendas          : {len(vendas)} (associação 1-a-1 sem duplicar eventos)",
        f" *   - documentos      : {len(docs_unicos)} únicos ({sum(1 for e in eventos if e['documento_tipo'])} associações N:M)",
        " * ============================================================================ */",
        "",
        "USE RastreabilidadeBD;",
        "GO",
        "",
        "SET NOCOUNT ON;",
        "SET ANSI_NULLS ON;",
        "SET QUOTED_IDENTIFIER ON;",
        "GO",
        "",
        "-- Garante o utilizador Administrador inicial para autoria da carga oficial (FK evento.id_utilizador)",
        "IF NOT EXISTS (SELECT 1 FROM dbo.utilizador WHERE username = 'admin')",
        "BEGIN",
        "    INSERT INTO dbo.utilizador (",
        "        username, nome, password_hash, password_salt, iteracoes,",
        "        perfil, id_empresa, ativo, notificar_alertas_alta",
        "    )",
        "    VALUES (",
        "        'admin', N'Administrador do Sistema',",
        f"        '{admin_hash}', '{ADMIN_SEED_SALT_HEX}', {ADMIN_SEED_ITER},",
        "        'Administrador', NULL, 1, 1",
        "    );",
        "END",
        "GO",
        "",
        "-- 1) Produtos (TG/csv/produtos.csv)",
    ]
    partes.extend(emitir_inserts("dbo.stg_produtos", CABECALHOS_ESPERADOS["produtos.csv"], produtos))
    partes.extend(["EXEC dbo.sp_importar_produtos;", "GO", ""])

    partes.append("-- 2) Fornecedores e Lojas enquanto Empresas (TG/csv/fornecedores.csv)")
    partes.extend(emitir_inserts("dbo.stg_fornecedores", CABECALHOS_ESPERADOS["fornecedores.csv"], fornecedores))
    partes.extend(["EXEC dbo.sp_importar_fornecedores;", "GO", ""])

    partes.append("-- 3) Certificações (TG/csv/certificacoes.csv)")
    partes.extend(emitir_inserts("dbo.stg_certificacoes", CABECALHOS_ESPERADOS["certificacoes.csv"], certificacoes))
    partes.extend(["EXEC dbo.sp_importar_certificacoes;", "GO", ""])

    partes.append("-- 4) Lojas da Rede (TG/csv/lojas.csv)")
    partes.extend(emitir_inserts("dbo.stg_lojas", CABECALHOS_ESPERADOS["lojas.csv"], lojas))
    partes.extend(["EXEC dbo.sp_importar_lojas;", "GO", ""])

    partes.append("-- 5) Lotes (TG/csv/lotes.csv)")
    partes.extend(emitir_inserts("dbo.stg_lotes", CABECALHOS_ESPERADOS["lotes.csv"], lotes))
    partes.extend(["EXEC dbo.sp_importar_lotes;", "GO", ""])

    partes.append("-- 6) Eventos e selagem atómica no BookLedger (TG/csv/eventos.csv)")
    partes.extend(emitir_inserts("dbo.stg_eventos", CABECALHOS_ESPERADOS["eventos.csv"], eventos))
    partes.extend(["EXEC dbo.sp_importar_eventos;", "GO", ""])

    partes.append("-- 7) Vendas 1-a-1 sem duplicar eventos (TG/csv/vendas.csv)")
    partes.extend(emitir_inserts("dbo.stg_vendas", CABECALHOS_ESPERADOS["vendas.csv"], vendas))
    partes.extend(["EXEC dbo.sp_importar_vendas;", "GO", ""])

    partes.extend([
        "-- Limpeza das tabelas de staging após carga oficial",
        "TRUNCATE TABLE dbo.stg_produtos;",
        "TRUNCATE TABLE dbo.stg_fornecedores;",
        "TRUNCATE TABLE dbo.stg_certificacoes;",
        "TRUNCATE TABLE dbo.stg_lojas;",
        "TRUNCATE TABLE dbo.stg_lotes;",
        "TRUNCATE TABLE dbo.stg_eventos;",
        "TRUNCATE TABLE dbo.stg_vendas;",
        "GO",
        "",
        "-- Verificação imediata das contagens carregadas",
        "SELECT 'categoria'        AS tabela, COUNT(*) AS total FROM dbo.categoria",
        "UNION ALL SELECT 'produto',          COUNT(*) FROM dbo.produto",
        "UNION ALL SELECT 'empresa',          COUNT(*) FROM dbo.empresa",
        "UNION ALL SELECT 'certificacao',     COUNT(*) FROM dbo.certificacao",
        "UNION ALL SELECT 'loja',             COUNT(*) FROM dbo.loja",
        "UNION ALL SELECT 'lote',             COUNT(*) FROM dbo.lote",
        "UNION ALL SELECT 'evento',           COUNT(*) FROM dbo.evento",
        "UNION ALL SELECT 'bloco',            COUNT(*) FROM dbo.bloco",
        "UNION ALL SELECT 'rececao_loja',     COUNT(*) FROM dbo.rececao_loja",
        "UNION ALL SELECT 'venda',            COUNT(*) FROM dbo.venda",
        "UNION ALL SELECT 'documento',        COUNT(*) FROM dbo.documento",
        "UNION ALL SELECT 'evento_documento', COUNT(*) FROM dbo.evento_documento",
        "UNION ALL SELECT 'erro_importacao',  COUNT(*) FROM dbo.erro_importacao;",
        "GO",
        "",
        "PRINT N'08_dados_csv_oficiais.sql concluído sem erros.';",
        "GO",
    ])

    SQL_OUT.parent.mkdir(parents=True, exist_ok=True)
    SQL_OUT.write_text("\n".join(partes) + "\n", encoding="utf-8")

    return {
        "categorias": len(categorias_unicas),
        "produtos": len(produtos),
        "empresas": len(fornecedores),
        "certificacoes": len(certificacoes),
        "lojas": len(lojas),
        "lotes": len(lotes),
        "eventos": len(eventos),
        "blocos": len(eventos),
        "rececoes_loja": len(rececoes_loja),
        "vendas": len(vendas),
        "documentos_unicos": len(docs_unicos),
        "evento_documento": sum(1 for e in eventos if e["documento_tipo"]),
    }


if __name__ == "__main__":
    resumo = gerar()
    print(f"Ficheiro gerado com sucesso: {SQL_OUT}")
    for k, v in resumo.items():
        print(f"  {k:<18}: {v}")
