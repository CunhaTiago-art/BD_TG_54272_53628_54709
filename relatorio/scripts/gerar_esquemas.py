"""Desenha (Graphviz) os esquemas da solução usados no relatório.

Escreve em relatorio/figuras/:
  - arquitetura.pdf    (3 aplicações Tkinter -> camada comum -> SQL Server, com as roles)
  - percurso_lote.pdf  (percurso de um lote pelas Aplicações A, B e C)

Uso (a partir da raiz do repositório):
    python relatorio/scripts/gerar_esquemas.py
"""

from __future__ import annotations

import subprocess
from pathlib import Path

DESTINO = Path(__file__).resolve().parents[1] / "figuras"

ARQUITETURA = r"""
digraph G {
  graph [rankdir=TB, fontname="Helvetica", nodesep=0.35, ranksep=0.55, compound=true];
  node  [shape=box, style="rounded,filled", fontname="Helvetica", fontsize=10, color="#1F4E79", fillcolor="#DCE9F5"];
  edge  [color="#455A64", fontname="Helvetica", fontsize=8];

  subgraph cluster_cliente {
    label="Cliente (Python 3 + Tkinter)"; fontsize=11; color="#90A4AE"; style="rounded";
    A [label="Aplicação A\nProdutores e intermediários\n(perfil Operador)"];
    B [label="Aplicação B\nLojas\n(perfil Gestor de Loja)"];
    C [label="Aplicação C\nConsumidor e auditoria\n(perfis Consumidor e Administrador)"];
    comum [label="Camada comum (common/)\nligação pyodbc · autenticação PBKDF2 · validação\nSQL sempre parametrizado", fillcolor="#FCE9D6", color="#B85C00"];
    A -> comum; B -> comum; C -> comum;
  }

  odbc [label="ODBC Driver 18 for SQL Server\n(TCP 1433, TLS)", shape=box, style="filled", fillcolor="#ECEFF1", color="#607D8B"];
  comum -> odbc;

  subgraph cluster_servidor {
    label="Servidor (Microsoft SQL Server)"; fontsize=11; color="#90A4AE"; style="rounded";
    roles [label="EXECUTE AS USER → roles de privilégio mínimo\nrl_operador · rl_gestor_loja · rl_consumidor · rl_admin", fillcolor="#FFF8E1", color="#B8860B"];
    obj [label="Stored procedures · UDF · triggers · vistas\n(regras de negócio, alertas e selagem)"];
    dados [label="17 tabelas do modelo\n+ BookLedger (evento ⟷ bloco, SHA-256 encadeado por lote)", fillcolor="#E8F5E9", color="#2E7D32"];
    roles -> obj -> dados;
  }
  odbc -> roles;
}
"""

PERCURSO = r"""
digraph G {
  graph [rankdir=LR, fontname="Helvetica", nodesep=0.3, ranksep=0.45];
  node  [shape=box, style="rounded,filled", fontname="Helvetica", fontsize=9, color="#1F4E79", fillcolor="#DCE9F5"];
  edge  [color="#455A64", fontname="Helvetica", fontsize=8];

  subgraph cluster_a { label="Aplicação A (operador)"; color="#90A4AE"; style="rounded"; fontsize=10;
    a1 [label="Criar lote\n(sp_criar_lote)"];
    a2 [label="Captura / transformação /\ntransporte / armazenamento\n(sp_registar_evento)"];
    a3 [label="Correção e documentos\n(evento Correcao,\nsp_associar_documento)"];
    a1 -> a2 -> a3;
  }
  subgraph cluster_b { label="Aplicação B (gestor de loja)"; color="#90A4AE"; style="rounded"; fontsize=10;
    b1 [label="Receção na loja\n(sp_registar_rececao)"];
    b2 [label="Vendas\n(sp_registar_venda)"];
    b1 -> b2;
  }
  subgraph cluster_c { label="Aplicação C (consumidor / administrador)"; color="#90A4AE"; style="rounded"; fontsize=10;
    c1 [label="Pesquisa por código\nou EAN e linha\ncronológica"];
    c2 [label="Verificação da cadeia\n(servidor + Python)\ne auditoria"];
    c1 -> c2;
  }
  a3 -> b1; b2 -> c1;

  bl [label="BookLedger: cada evento é selado num bloco\nhash_actual = SHA-256(dados do evento | hash_anterior | valor_aleatorio)",
      shape=box, style="filled", fillcolor="#E8F5E9", color="#2E7D32", fontsize=9];
  {a2 a3 b1 b2} -> bl [style=dashed, arrowhead=vee];
  bl -> c2 [style=dashed, arrowhead=vee, label="recalcula e compara"];
}
"""


def desenhar(fonte: str, saida: str) -> None:
    DESTINO.mkdir(parents=True, exist_ok=True)
    subprocess.run(["dot", "-Tpdf", "-o", str(DESTINO / saida)], input=fonte.encode("utf-8"), check=True)


if __name__ == "__main__":
    desenhar(ARQUITETURA, "arquitetura.pdf")
    desenhar(PERCURSO, "percurso_lote.pdf")
    print("Esquemas gerados em", DESTINO)
