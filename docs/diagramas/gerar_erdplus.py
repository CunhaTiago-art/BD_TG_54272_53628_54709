# -*- coding: utf-8 -*-
"""
Gera a evolução completa do DER Conceptual (diagramType: 1) e o Esquema Relacional Final
(diagramType: 2) em formato nativo ERDPlus (.erdplus), 100% alinhados com o modelo unificado
em snake_case adaptado aos 8 ficheiros CSV oficiais de csv/.

Ficheiros gerados em docs/diagramas/:
  1. der_v1_nucleo.erdplus                (diagramType: 1 — 7 entidades, 9 relacionamentos)
  2. der_v2_bookledger_alertas.erdplus    (diagramType: 1 — 13 entidades, 25 relacionamentos)
  3. der_v3_final.erdplus                 (diagramType: 1 — 16 entidades, 30 relacionamentos)
  4. esquema_relacional_final.erdplus     (diagramType: 2 — 17 tabelas, 31 FKs, 9 UKs compostas)

Formato nativo verificado no motor React Flow atual do erdplus.com:
  - ER Diagram (diagramType: 1):
      * Nós Entity, Attribute (parentId com posição relativa) e Relationship.
      * Arestas Attribute, Relationship e SelfRelationship (com minCardinality/maxCardinality).
  - Relational Schema (diagramType: 2):
      * Nós Table com columns, isPrimaryKey, isOptional, isUnique, isForeignKey,
        foreignKeyProps, groupNumbers (renderiza "UgroupN" nativamente), numberOfGroups
        e uniqueGroups (metadados explícitos das chaves únicas compostas).
      * Arestas Relational (source=tabela pai, target=tabela filha, targetHandle=foreign-key-handle-<gid>).

Execução:
    python docs/diagramas/gerar_erdplus.py
"""
from __future__ import annotations

import json
import math
import os
import re
from typing import Any

PASTA = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------------------
# Dimensões conservadoras (px) usadas para garantir ZERO sobreposições visuais
# ---------------------------------------------------------------------------
ER_BOX = {
    "Entity": (150, 58),
    "Relationship": (132, 62),
    "Attribute": (136, 44),
}
ER_MARGEM = 14

REL_TABLE_W = 310
REL_TABLE_HEADER_H = 54
REL_TABLE_ROW_H = 28
REL_DX = 440
REL_DY_GAP = 130

# ===========================================================================
# PARTE A — DEFINIÇÃO CANÓNICA DO DER CONCEPTUAL (v1 → v2 → v3)
# Nota: ZERO chaves estrangeiras dentro das entidades conceptuais!
# ===========================================================================
# Atributos: (nome, flags) onde flags pode conter "U" (Unique), "O" (Optional),
# "D" (Derived), "M" (Multivalued), "P" (Partially Unique), "C" (Composite).

ENTIDADES_V1: dict[str, list[tuple[str, str]]] = {
    "produto": [
        ("id_produto", "U"),
        ("codigo_ean", "U"),
        ("nome", ""),
        ("categoria", ""),
        ("descricao", "O"),
        ("unidade", ""),
        ("validade_dias", ""),
        ("conservacao", ""),
        ("temp_min", ""),
        ("temp_max", ""),
    ],
    "lote": [
        ("id_lote", "U"),
        ("codigo_lote", "U"),
        ("data_producao", ""),
        ("data_validade", ""),
        ("quantidade_inicial", ""),
        ("pais_origem", ""),
        ("estado", ""),
    ],
    "empresa": [
        ("id_empresa", "U"),
        ("gln", "U"),
        ("nome", ""),
        ("id_fiscal", ""),
        ("tipo_empresa", ""),
        ("pais", ""),
        ("morada", ""),
        ("cidade", ""),
    ],
    "loja": [
        ("id_loja", "U"),
        ("codigo_loja", "U"),
        ("responsavel", ""),
    ],
    "certificacao": [
        ("id_certificacao", "U"),
        ("nome_certificacao", ""),
        ("organismo", ""),
        ("numero", ""),
        ("data_emissao", "O"),
        ("data_validade", ""),
    ],
    "evento": [
        ("id_evento", "U"),
        ("ordem_lote", ""),
        ("tipo_evento", ""),
        ("data_hora", ""),
        ("localizacao", ""),
        ("latitude", "O"),
        ("longitude", "O"),
        ("temperatura", "O"),
        ("origem", "O"),
        ("destino", "O"),
        ("motivo_correcao", "O"),
        ("observacoes", "O"),
    ],
    "venda": [
        ("id_venda", "U"),
        ("quantidade", ""),
        ("preco_unitario", ""),
    ],
}

# Relacionamentos: (id_rel, rotulo, ent_a, card_a, ent_b, card_b, extra)
# Convenção look-across: card_a aparece junto a ent_a; card_b aparece junto a ent_b.
# card ∈ {"1..1", "0..1", "1..N", "0..N"}
RELS_V1: list[tuple[str, str, str, str, str, str, dict[str, Any]]] = [
    ("da_origem_a", "da_origem_a", "produto", "1..1", "lote", "0..N", {}),
    ("produz", "produz", "empresa", "1..1", "lote", "0..N", {}),
    ("especializa_em", "especializa_em", "empresa", "1..1", "loja", "0..1", {}),
    ("possui", "possui", "empresa", "1..1", "certificacao", "0..N", {}),
    ("tem", "tem", "lote", "1..1", "evento", "0..N", {}),
    ("executa", "executa", "empresa", "1..1", "evento", "0..N", {}),
    ("corrige", "corrige", "evento", "0..1", "evento", "0..N", {
        "self": True,
        "role_a": "evento corrigido",
        "role_b": "correcao",
    }),
    ("detalha_venda", "detalha_venda", "evento", "1..1", "venda", "0..1", {}),
    ("realiza", "realiza", "loja", "1..1", "venda", "0..N", {}),
]

ENTIDADES_V2_NOVAS: dict[str, list[tuple[str, str]]] = {
    "utilizador": [
        ("id_utilizador", "U"),
        ("username", "U"),
        ("nome", ""),
        ("password_hash", ""),
        ("password_salt", ""),
        ("iteracoes", ""),
        ("perfil", ""),
        ("ativo", ""),
        ("notificar_alertas_alta", ""),
        ("data_criacao", ""),
        ("ultimo_acesso", "O"),
    ],
    "documento": [
        ("id_documento", "U"),
        ("tipo_documento", ""),
        ("referencia", ""),
        ("data_emissao", "O"),
        ("entidade_emissora", "O"),
        ("hash_ficheiro", "O"),
        ("nome_ficheiro", "O"),
        ("data_registo", ""),
    ],
    "bloco": [
        ("id_bloco", "U"),
        ("hash_anterior", ""),
        ("hash_actual", "U"),
        ("valor_aleatorio", ""),
        ("data_hora_registo", ""),
    ],
    "alerta": [
        ("id_alerta", "U"),
        ("tipo_alerta", ""),
        ("prioridade", ""),
        ("nivel", ""),
        ("motivo", ""),
        ("data_hora_geracao", ""),
        ("estado", ""),
        ("data_hora_resolucao", "O"),
        ("nota_resolucao", "O"),
    ],
    "notificacao": [
        ("id_notificacao", "U"),
        ("data_hora_envio", ""),
        ("lida", ""),
        ("data_hora_leitura", "O"),
    ],
    "auditoria_validacao": [
        ("id_validacao", "U"),
        ("login_bd", ""),
        ("data_hora", ""),
        ("ambito", ""),
        ("resultado", ""),
        ("num_blocos", ""),
        ("id_bloco_falha", "O"),
        ("detalhe", "O"),
    ],
}

RELS_V2_NOVOS: list[tuple[str, str, str, str, str, str, dict[str, Any]]] = [
    # Participação opcional corrigida: administradores e consumidores não pertencem a empresa/loja
    ("emprega", "emprega", "empresa", "0..1", "utilizador", "0..N", {}),
    ("cria", "cria", "utilizador", "0..1", "lote", "0..N", {}),
    ("regista", "regista", "utilizador", "1..1", "evento", "0..N", {}),
    # Relação N:M entre evento e documento (58 documentos partilhados em csv/eventos.csv)
    ("acompanha", "acompanha", "evento", "0..N", "documento", "0..N", {
        "atributos": [("data_associacao", "")],
    }),
    ("carrega", "carrega", "utilizador", "0..1", "documento", "0..N", {}),
    ("sela", "sela", "evento", "1..1", "bloco", "1..1", {}),
    ("encadeia", "encadeia", "lote", "1..1", "bloco", "0..N", {}),
    ("gera", "gera", "lote", "1..1", "alerta", "0..N", {}),
    ("origina", "origina", "evento", "0..1", "alerta", "0..N", {}),
    ("responsabiliza", "responsabiliza", "empresa", "0..1", "alerta", "0..N", {}),
    ("afeta", "afeta", "loja", "0..1", "alerta", "0..N", {}),
    ("resolve", "resolve", "utilizador", "0..1", "alerta", "0..N", {}),
    ("emite", "emite", "alerta", "1..1", "notificacao", "0..N", {}),
    ("recebe", "recebe", "utilizador", "1..1", "notificacao", "0..N", {}),
    ("e_validado_em", "e_validado_em", "lote", "1..1", "auditoria_validacao", "0..N", {}),
    ("solicita", "solicita", "utilizador", "1..1", "auditoria_validacao", "0..N", {}),
]

ENTIDADES_V3_NOVAS: dict[str, list[tuple[str, str]]] = {
    "categoria": [
        ("id_categoria", "U"),
        ("nome", "U"),
    ],
    "historico_estado_lote": [
        ("id_historico", "U"),
        ("estado_anterior", "O"),
        ("estado_novo", ""),
        ("data_hora", ""),
        ("motivo", "O"),
    ],
    "rececao_loja": [
        ("id_rececao", "U"),
        ("quantidade", "O"),
    ],
}

RELS_V3_NOVOS: list[tuple[str, str, str, str, str, str, dict[str, Any]]] = [
    ("classifica", "classifica", "categoria", "1..1", "produto", "0..N", {}),
    ("regista_estado", "regista_estado", "lote", "1..1", "historico_estado_lote", "0..N", {}),
    ("altera_estado", "altera_estado", "utilizador", "0..1", "historico_estado_lote", "0..N", {}),
    ("detalha_rececao", "detalha_rececao", "evento", "1..1", "rececao_loja", "0..1", {}),
    ("recebe_lote", "recebe_lote", "loja", "1..1", "rececao_loja", "0..N", {}),
]


def _construir_entidades_v2() -> dict[str, list[tuple[str, str]]]:
    ent = {k: list(v) for k, v in ENTIDADES_V1.items()}
    ent.update({k: list(v) for k, v in ENTIDADES_V2_NOVAS.items()})
    return ent


def _construir_entidades_v3() -> dict[str, list[tuple[str, str]]]:
    ent = _construir_entidades_v2()
    # Normalização 3FN: extrair categoria de produto para entidade própria e adicionar perecivel + data_registo
    ent["produto"] = [
        ("id_produto", "U"),
        ("codigo_ean", "U"),
        ("nome", ""),
        ("descricao", "O"),
        ("unidade", ""),
        ("validade_dias", ""),
        ("conservacao", ""),
        ("temp_min", ""),
        ("temp_max", ""),
        ("perecivel", "D"),
    ]
    ent["lote"] = ent["lote"] + [("data_registo", "")]
    ent["evento"] = ent["evento"] + [("data_registo", "")]
    ent.update({k: list(v) for k, v in ENTIDADES_V3_NOVAS.items()})
    return ent


# Posições espaçadas das entidades (em grelha generosa para acomodar halos de atributos e losangos)
POS_V1: dict[str, tuple[int, int]] = {
    "produto": (420, 320),
    "lote": (1360, 320),
    "evento": (2320, 320),
    "certificacao": (420, 1140),
    "empresa": (1360, 1140),
    "loja": (2320, 1140),
    "venda": (3240, 740),
}

POS_V2: dict[str, tuple[int, int]] = {
    "produto": (420, 340),
    "lote": (1460, 340),
    "bloco": (2500, 340),
    "auditoria_validacao": (3520, 340),
    "certificacao": (420, 1200),
    "empresa": (1460, 1200),
    "evento": (2500, 1200),
    "documento": (3560, 1200),
    "loja": (420, 2060),
    "utilizador": (1460, 2060),
    "alerta": (2500, 2060),
    "notificacao": (3560, 2060),
    "venda": (1460, 2860),
}

POS_V3: dict[str, tuple[int, int]] = {
    "categoria": (420, 340),
    "produto": (1440, 340),
    "lote": (2480, 340),
    "historico_estado_lote": (3540, 340),
    "auditoria_validacao": (4560, 340),
    "certificacao": (420, 1220),
    "empresa": (1440, 1220),
    "evento": (2480, 1220),
    "bloco": (3540, 1220),
    "documento": (4560, 1220),
    "loja": (420, 2120),
    "utilizador": (1440, 2120),
    "alerta": (2480, 2120),
    "notificacao": (3540, 2120),
    "rececao_loja": (1440, 2960),
    "venda": (2480, 2960),
}


def _card_para_erdplus(card: str) -> tuple[str, str]:
    mapa = {
        "1..1": ("Mandatory", "One"),
        "0..1": ("Optional", "One"),
        "1..N": ("Mandatory", "Many"),
        "0..N": ("Optional", "Many"),
    }
    if card not in mapa:
        raise ValueError(f"Cardinalidade inválida: {card}")
    return mapa[card]


def _flags_atributo(flags: str) -> dict[str, bool]:
    mapa = {
        "U": "Unique",
        "P": "Partially Unique",
        "M": "Multivalued",
        "O": "Optional",
        "C": "Composite",
        "D": "Derived",
    }
    return {mapa[ch]: True for ch in flags if ch in mapa}


def _colide(ax: float, ay: float, aw: float, ah: float,
            bx: float, by: float, bw: float, bh: float, margem: float) -> bool:
    return not (
        ax + aw + margem <= bx
        or bx + bw + margem <= ax
        or ay + ah + margem <= by
        or by + bh + margem <= ay
    )


def _livre(x: float, y: float, w: float, h: float,
           ocupados: list[tuple[float, float, float, float]], margem: float = ER_MARGEM) -> bool:
    return all(not _colide(x, y, w, h, ox, oy, ow, oh, margem) for ox, oy, ow, oh in ocupados)


def _alocar_ponto_livre(cx: float, cy: float, w: float, h: float,
                        ocupados: list[tuple[float, float, float, float]],
                        passo: int = 35, max_aneis: int = 28) -> tuple[int, int]:
    """Encontra a posição mais próxima de (cx, cy) sem colidir com caixas já colocadas."""
    bx, by = round(cx), round(cy)
    if _livre(bx, by, w, h, ocupados):
        return bx, by
    for anel in range(1, max_aneis + 1):
        raio = anel * passo
        passos_ang = max(8, anel * 8)
        for k in range(passos_ang):
            ang = 2.0 * math.pi * k / passos_ang
            tx = round(cx + raio * math.cos(ang))
            ty = round(cy + raio * math.sin(ang))
            if _livre(tx, ty, w, h, ocupados):
                return tx, ty
    raise RuntimeError(f"Não foi possível alocar posição livre perto de ({cx}, {cy})")


def _posicoes_halo_atributos(n: int) -> list[tuple[int, int]]:
    """Devolve posições relativas (dx, dy) limpas em torno de uma entidade/relacionamento."""
    pos: list[tuple[int, int]] = []
    # Anel 1: até 8 atributos em ângulos desalinhados dos eixos cardinais (mantém corredores limpos)
    rx1, ry1 = 215, 130
    angulos1 = [math.radians(22.5 + 45.0 * i) for i in range(8)]
    for i in range(min(n, 8)):
        a = angulos1[i]
        pos.append((round(rx1 * math.cos(a)), round(ry1 * math.sin(a))))
    # Anel 2: atributos excedentes (9..16)
    if n > 8:
        rx2, ry2 = 365, 225
        angulos2 = [math.radians(45.0 * i) for i in range(8)]
        for i in range(n - 8):
            a = angulos2[i % len(angulos2)]
            pos.append((round(rx2 * math.cos(a)), round(ry2 * math.sin(a))))
    return pos


def construir_der_erdplus(
    nome_diagrama: str,
    diagram_id: int,
    entidades: dict[str, list[tuple[str, str]]],
    relacionamentos: list[tuple[str, str, str, str, str, str, dict[str, Any]]],
    posicoes: dict[str, tuple[int, int]],
    zoom: float = 0.35,
) -> dict[str, Any]:
    """Constrói um documento ERDPlus diagramType: 1 completo, sem sobreposições."""
    nodes: list[dict[str, Any]] = []
    edges: list[dict[str, Any]] = []
    ocupados: list[tuple[float, float, float, float]] = []

    ent_w, ent_h = ER_BOX["Entity"]
    rel_w, rel_h = ER_BOX["Relationship"]
    attr_w, attr_h = ER_BOX["Attribute"]

    # 1. Reservar e criar nós das entidades
    for ent_nome in entidades:
        ex, ey = posicoes[ent_nome]
        eid = f"e-{ent_nome}"
        ocupados.append((ex, ey, ent_w, ent_h))
        nodes.append({
            "id": eid,
            "type": "Entity",
            "position": {"x": ex, "y": ey},
            "data": {
                "label": ent_nome,
                "type": "Regular",
                "isConnectable": True,
                "isSelected": False,
            },
            "measured": {"width": 100, "height": 50},
            "selected": False,
            "dragging": False,
        })

    # 2. Colocar atributos das entidades (parentId com posição relativa)
    for ent_nome, attrs in entidades.items():
        ex, ey = posicoes[ent_nome]
        eid = f"e-{ent_nome}"
        candidatos = _posicoes_halo_atributos(len(attrs))
        for idx, (anome, aflags) in enumerate(attrs):
            dx, dy = candidatos[idx]
            ax, ay = _alocar_ponto_livre(ex + dx, ey + dy, attr_w, attr_h, ocupados)
            ocupados.append((ax, ay, attr_w, attr_h))
            aid = f"a-{ent_nome}-{anome}"
            nodes.append({
                "id": aid,
                "parentId": eid,
                "type": "Attribute",
                "position": {"x": ax - ex, "y": ay - ey},
                "data": {
                    "label": anome,
                    "types": _flags_atributo(aflags),
                    "isSelected": False,
                },
                "measured": {"width": 75, "height": 50},
                "selected": False,
                "dragging": False,
            })
            edges.append({
                "id": f"ea-{eid}-{aid}",
                "type": "Attribute",
                "source": eid,
                "target": aid,
            })

    # 3. Colocar relacionamentos (losangos) e respetivas arestas de cardinalidade
    contagem_pares: dict[tuple[str, str], int] = {}
    for rel_id, rotulo, ent_a, card_a, ent_b, card_b, extra in relacionamentos:
        rid = f"r-{rel_id}"
        eida = f"e-{ent_a}"
        eidb = f"e-{ent_b}"
        min_a, max_a = _card_para_erdplus(card_a)
        min_b, max_b = _card_para_erdplus(card_b)

        xa, ya = posicoes[ent_a]
        xb, yb = posicoes[ent_b]
        eh_self = bool(extra.get("self"))

        if eh_self:
            cx, cy = xa + 330, ya - 250
        else:
            par = tuple(sorted((ent_a, ent_b)))
            n_par = contagem_pares.get(par, 0)
            contagem_pares[par] = n_par + 1
            mx, my = (xa + xb) / 2.0, (ya + yb) / 2.0
            vx, vy = xb - xa, yb - ya
            dist = math.hypot(vx, vy) or 1.0
            # Deslocamento perpendicular se existirem múltiplos relacionamentos entre o mesmo par
            sinal = 1 if n_par % 2 == 0 else -1
            offset = 0 if n_par == 0 else sinal * (110 * ((n_par + 1) // 2))
            cx = mx + (-vy / dist) * offset
            cy = my + (vx / dist) * offset

        rx, ry = _alocar_ponto_livre(cx, cy, rel_w, rel_h, ocupados)
        ocupados.append((rx, ry, rel_w, rel_h))

        src_details: dict[str, Any] = {
            "id": eida,
            "minCardinality": min_a,
            "maxCardinality": max_a,
        }
        tgt_details: dict[str, Any] = {
            "id": eidb,
            "minCardinality": min_b,
            "maxCardinality": max_b,
        }
        if extra.get("role_a"):
            src_details["exactConstraints"] = {"role": extra["role_a"]}
        if extra.get("role_b"):
            tgt_details["exactConstraints"] = {"role": extra["role_b"]}

        rel_node_data: dict[str, Any] = {
            "label": rotulo,
            "sourceEntityDetails": src_details,
            "targetEntityDetails": tgt_details,
            "isIdentifying": bool(extra.get("identifying", False)),
            "isSelected": False,
        }
        if eh_self:
            rel_node_data["isSelfReferencing"] = True

        nodes.append({
            "id": rid,
            "type": "Relationship",
            "position": {"x": rx, "y": ry},
            "data": rel_node_data,
            "measured": {"width": 100, "height": 50},
            "selected": False,
            "dragging": False,
        })

        if eh_self:
            # Convenção nativa ERDPlus SelfRelationship:
            # (1): source=rel, target=ent -> targetEntityDetails (role_b)
            # (2): source=ent, target=rel -> sourceEntityDetails (role_a)
            d1: dict[str, Any] = {
                "id": f"{rid}->{eida}(1)",
                "minCardinality": min_b,
                "maxCardinality": max_b,
            }
            if extra.get("role_b"):
                d1["exactConstraints"] = {"role": extra["role_b"]}
            d2: dict[str, Any] = {
                "id": f"{rid}->{eida}(2)",
                "minCardinality": min_a,
                "maxCardinality": max_a,
            }
            if extra.get("role_a"):
                d2["exactConstraints"] = {"role": extra["role_a"]}
            edges.append({
                "id": f"{rid}->{eida}(1);{eida}->{eida}",
                "type": "SelfRelationship",
                "source": rid,
                "target": eida,
                "data": d1,
            })
            edges.append({
                "id": f"{rid}->{eida}(2);{eida}->{eida}",
                "type": "SelfRelationship",
                "source": eida,
                "target": rid,
                "data": d2,
            })
        else:
            edges.append({
                "id": f"{rid}->{eida};{eida}->{eidb}",
                "type": "Relationship",
                "source": rid,
                "target": eida,
                "data": {
                    "id": f"{rid}->{eida}",
                    "minCardinality": min_a,
                    "maxCardinality": max_a,
                },
            })
            edges.append({
                "id": f"{rid}->{eidb};{eida}->{eidb}",
                "type": "Relationship",
                "source": rid,
                "target": eidb,
                "data": {
                    "id": f"{rid}->{eidb}",
                    "minCardinality": min_b,
                    "maxCardinality": max_b,
                },
            })

        # Atributos de relacionamento (ex.: data_associacao na relação N:M evento—documento)
        for idx_ra, (ranome, raflags) in enumerate(extra.get("atributos", [])):
            ax, ay = _alocar_ponto_livre(rx, ry - 95 - idx_ra * 60, attr_w, attr_h, ocupados)
            ocupados.append((ax, ay, attr_w, attr_h))
            aid = f"a-{rel_id}-{ranome}"
            nodes.append({
                "id": aid,
                "parentId": rid,
                "type": "Attribute",
                "position": {"x": ax - rx, "y": ay - ry},
                "data": {
                    "label": ranome,
                    "types": _flags_atributo(raflags),
                    "isSelected": False,
                },
                "measured": {"width": 75, "height": 50},
                "selected": False,
                "dragging": False,
            })
            edges.append({
                "id": f"ea-{rid}-{aid}",
                "type": "Attribute",
                "source": rid,
                "target": aid,
            })

    return {
        "diagramType": 1,
        "data": {
            "nodes": nodes,
            "edges": edges,
            "viewport": {"x": 40, "y": 40, "zoom": zoom},
        },
        "name": nome_diagrama,
        "folder": {"name": "Diagrams", "folderType": 1, "depth": 0, "id": 1},
        "id": diagram_id,
        "updatedAtTimestamp": 0,
    }


# ===========================================================================
# PARTE B — DEFINIÇÃO CANÓNICA DO ESQUEMA RELACIONAL FINAL (diagramType: 2)
# 17 tabelas (snake_case, 3FN), 31 FKs (incl. compostas), 9 UKs compostas
# ===========================================================================

def _tipo_erdplus(sql_tipo: str) -> tuple[str, str | None]:
    """Converte tipo SQL Server para o par (type, size) nativo do ERDPlus."""
    m = re.fullmatch(r"VARCHAR\((\d+)\)", sql_tipo)
    if m:
        return "VARCHAR(n)", m.group(1)
    m = re.fullmatch(r"CHAR\((\d+)\)", sql_tipo)
    if m:
        return "CHAR(n)", m.group(1)
    m = re.fullmatch(r"(?:DECIMAL|NUMERIC)\((\d+),(\d+)\)", sql_tipo)
    if m:
        return "NUMERIC(p s)", f"{m.group(1)},{m.group(2)}"
    if sql_tipo == "INT":
        return "INT", None
    if sql_tipo == "DATE":
        return "DATE", None
    if sql_tipo == "FLOAT":
        return "FLOAT", None
    return "Custom", sql_tipo


# Definição das 17 tabelas relacionais:
#   "colunas": lista de (nome, sql_type, flags) onde flags pode incluir "PK", "NULL", "UK"
#              (colunas que entram APENAS como FK são geradas a partir de "fks" sem duplicação visual)
#   "fks": lista de dicts:
#       {"nome": str, "pai": str, "colunas": [(col_filha, col_pai, sql_type)],
#        "opc": bool, "uk": bool, "partilha_handle_de": str | None}
#   "uks_compostas": lista de (nome_constraint, [col1, col2, ...])
TABELAS_REL: list[dict[str, Any]] = [
    # --- Linha 0: Catálogo & Organização ---
    {
        "nome": "categoria",
        "grelha": (0, 0),
        "colunas": [
            ("id_categoria", "INT", ("PK",)),
            ("nome", "VARCHAR(40)", ("UK",)),
        ],
        "fks": [],
        "uks_compostas": [],
    },
    {
        "nome": "produto",
        "grelha": (1, 0),
        "colunas": [
            ("id_produto", "INT", ("PK",)),
            ("codigo_ean", "CHAR(13)", ("UK",)),
            ("nome", "VARCHAR(120)", ()),
            ("descricao", "VARCHAR(300)", ("NULL",)),
            ("unidade", "VARCHAR(10)", ()),
            ("validade_dias", "SMALLINT", ()),
            ("conservacao", "VARCHAR(200)", ()),
            ("temp_min", "DECIMAL(5,2)", ()),
            ("temp_max", "DECIMAL(5,2)", ()),
            ("perecivel", "BIT", ()),
        ],
        "fks": [
            {"nome": "fk_produto_categoria", "pai": "categoria",
             "colunas": [("id_categoria", "id_categoria", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "empresa",
        "grelha": (2, 0),
        "colunas": [
            ("id_empresa", "INT", ("PK",)),
            ("gln", "CHAR(13)", ("UK",)),
            ("nome", "VARCHAR(120)", ()),
            ("id_fiscal", "VARCHAR(25)", ()),
            ("tipo_empresa", "VARCHAR(20)", ()),
            ("pais", "CHAR(2)", ()),
            ("morada", "VARCHAR(200)", ()),
            ("cidade", "VARCHAR(80)", ()),
        ],
        "fks": [],
        "uks_compostas": [
            ("uq_empresa_pais_fiscal", ["pais", "id_fiscal"]),
        ],
    },
    {
        "nome": "loja",
        "grelha": (3, 0),
        "colunas": [
            ("id_loja", "INT", ("PK",)),
            ("codigo_loja", "VARCHAR(10)", ("UK",)),
            ("responsavel", "VARCHAR(100)", ()),
        ],
        "fks": [
            {"nome": "fk_loja_empresa", "pai": "empresa",
             "colunas": [("id_empresa", "id_empresa", "INT")], "opc": False, "uk": True},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "certificacao",
        "grelha": (4, 0),
        "colunas": [
            ("id_certificacao", "INT", ("PK",)),
            ("nome_certificacao", "VARCHAR(50)", ()),
            ("organismo", "VARCHAR(100)", ()),
            ("numero", "VARCHAR(50)", ()),
            ("data_emissao", "DATE", ("NULL",)),
            ("data_validade", "DATE", ()),
        ],
        "fks": [
            {"nome": "fk_certificacao_empresa", "pai": "empresa",
             "colunas": [("id_empresa", "id_empresa", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [
            ("uq_certificacao_org_num", ["organismo", "numero"]),
        ],
    },
    # --- Linha 1: Utilizadores, Lotes, Histórico & Auditoria ---
    {
        "nome": "utilizador",
        "grelha": (0, 1),
        "colunas": [
            ("id_utilizador", "INT", ("PK",)),
            ("username", "VARCHAR(40)", ("UK",)),
            ("nome", "VARCHAR(100)", ()),
            ("password_hash", "CHAR(64)", ()),
            ("password_salt", "CHAR(32)", ()),
            ("iteracoes", "INT", ()),
            ("perfil", "VARCHAR(20)", ()),
            ("ativo", "BIT", ()),
            ("notificar_alertas_alta", "BIT", ()),
            ("data_criacao", "DATETIME2(0)", ()),
            ("ultimo_acesso", "DATETIME2(0)", ("NULL",)),
        ],
        "fks": [
            {"nome": "fk_utilizador_empresa", "pai": "empresa",
             "colunas": [("id_empresa", "id_empresa", "INT")], "opc": True, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "lote",
        "grelha": (1, 1),
        "colunas": [
            ("id_lote", "INT", ("PK",)),
            ("codigo_lote", "VARCHAR(30)", ("UK",)),
            ("data_producao", "DATE", ()),
            ("data_validade", "DATE", ()),
            ("quantidade_inicial", "DECIMAL(12,3)", ()),
            ("pais_origem", "CHAR(2)", ()),
            ("estado", "VARCHAR(15)", ()),
            ("data_registo", "DATETIME2(0)", ()),
        ],
        "fks": [
            {"nome": "fk_lote_produto", "pai": "produto",
             "colunas": [("id_produto", "id_produto", "INT")], "opc": False, "uk": False},
            {"nome": "fk_lote_empresa_produtor", "pai": "empresa",
             "colunas": [("id_empresa_produtor", "id_empresa", "INT")], "opc": False, "uk": False},
            {"nome": "fk_lote_utilizador_registo", "pai": "utilizador",
             "colunas": [("id_utilizador_registo", "id_utilizador", "INT")], "opc": True, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "historico_estado_lote",
        "grelha": (2, 1),
        "colunas": [
            ("id_historico", "INT", ("PK",)),
            ("estado_anterior", "VARCHAR(15)", ("NULL",)),
            ("estado_novo", "VARCHAR(15)", ()),
            ("data_hora", "DATETIME2(0)", ()),
            ("motivo", "VARCHAR(200)", ("NULL",)),
        ],
        "fks": [
            {"nome": "fk_hist_estado_lote", "pai": "lote",
             "colunas": [("id_lote", "id_lote", "INT")], "opc": False, "uk": False},
            {"nome": "fk_hist_estado_utilizador", "pai": "utilizador",
             "colunas": [("id_utilizador", "id_utilizador", "INT")], "opc": True, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "auditoria_validacao",
        "grelha": (3, 1),
        "colunas": [
            ("id_validacao", "INT", ("PK",)),
            ("login_bd", "VARCHAR(128)", ()),
            ("data_hora", "DATETIME2(3)", ()),
            ("ambito", "VARCHAR(10)", ()),
            ("resultado", "VARCHAR(25)", ()),
            ("num_blocos", "INT", ()),
            ("id_bloco_falha", "INT", ("NULL",)),
            ("detalhe", "VARCHAR(400)", ("NULL",)),
        ],
        "fks": [
            {"nome": "fk_auditoria_utilizador", "pai": "utilizador",
             "colunas": [("id_utilizador", "id_utilizador", "INT")], "opc": False, "uk": False},
            {"nome": "fk_auditoria_lote", "pai": "lote",
             "colunas": [("id_lote", "id_lote", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [],
    },
    # --- Linha 2: Eventos, BookLedger e Documentos (N:M) ---
    {
        "nome": "evento",
        "grelha": (0, 2),
        "colunas": [
            ("id_evento", "INT", ("PK",)),
            ("ordem_lote", "INT", ()),
            ("tipo_evento", "VARCHAR(20)", ()),
            ("data_hora", "DATETIME2(0)", ()),
            ("localizacao", "VARCHAR(200)", ()),
            ("latitude", "DECIMAL(9,6)", ("NULL",)),
            ("longitude", "DECIMAL(9,6)", ("NULL",)),
            ("temperatura", "DECIMAL(6,2)", ("NULL",)),
            ("origem", "VARCHAR(150)", ("NULL",)),
            ("destino", "VARCHAR(150)", ("NULL",)),
            ("motivo_correcao", "VARCHAR(300)", ("NULL",)),
            ("observacoes", "VARCHAR(300)", ("NULL",)),
            ("data_registo", "DATETIME2(3)", ()),
        ],
        "fks": [
            {"nome": "fk_evento_lote", "pai": "lote",
             "colunas": [("id_lote", "id_lote", "INT")], "opc": False, "uk": False},
            {"nome": "fk_evento_empresa", "pai": "empresa",
             "colunas": [("id_empresa", "id_empresa", "INT")], "opc": False, "uk": False},
            {"nome": "fk_evento_utilizador", "pai": "utilizador",
             "colunas": [("id_utilizador", "id_utilizador", "INT")], "opc": False, "uk": False},
            {"nome": "fk_evento_corrigido", "pai": "evento",
             "colunas": [("id_evento_corrigido", "id_evento", "INT")], "opc": True, "uk": False},
        ],
        "uks_compostas": [
            ("uq_evento_lote_ordem", ["id_lote", "ordem_lote"]),
            ("uq_evento_id_lote", ["id_evento", "id_lote"]),
            ("uq_evento_id_tipo", ["id_evento", "tipo_evento"]),
        ],
    },
    {
        "nome": "bloco",
        "grelha": (1, 2),
        "colunas": [
            ("id_bloco", "INT", ("PK",)),
            ("hash_anterior", "CHAR(64)", ()),
            ("hash_actual", "CHAR(64)", ("UK",)),
            ("valor_aleatorio", "BIGINT", ()),
            ("data_hora_registo", "DATETIME2(3)", ()),
        ],
        "fks": [
            # FK composta (id_evento, id_lote) -> evento(id_evento, id_lote) protege a desnormalização de id_lote
            {"nome": "fk_bloco_evento_lote", "pai": "evento",
             "colunas": [("id_evento", "id_evento", "INT"), ("id_lote", "id_lote", "INT")],
             "opc": False, "uk": True},
            # FK adicional id_lote -> lote(id_lote) partilha o mesmo bloco visual sem duplicar a coluna id_lote
            {"nome": "fk_bloco_lote", "pai": "lote",
             "colunas": [("id_lote", "id_lote", "INT")],
             "opc": False, "uk": False, "partilha_handle_de": "fk_bloco_evento_lote"},
        ],
        "uks_compostas": [
            ("uq_bloco_lote_hash_ant", ["id_lote", "hash_anterior"]),
        ],
    },
    {
        "nome": "evento_documento",
        "grelha": (2, 2),
        "colunas": [
            ("id_evento_documento", "INT", ("PK",)),
            ("data_associacao", "DATETIME2(0)", ()),
        ],
        "fks": [
            {"nome": "fk_evdoc_evento", "pai": "evento",
             "colunas": [("id_evento", "id_evento", "INT")], "opc": False, "uk": False},
            {"nome": "fk_evdoc_documento", "pai": "documento",
             "colunas": [("id_documento", "id_documento", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [
            ("uq_evento_documento", ["id_evento", "id_documento"]),
        ],
    },
    {
        "nome": "documento",
        "grelha": (3, 2),
        "colunas": [
            ("id_documento", "INT", ("PK",)),
            ("tipo_documento", "VARCHAR(30)", ()),
            ("referencia", "VARCHAR(80)", ()),
            ("data_emissao", "DATE", ("NULL",)),
            ("entidade_emissora", "VARCHAR(120)", ("NULL",)),
            ("hash_ficheiro", "CHAR(64)", ("NULL",)),
            ("nome_ficheiro", "VARCHAR(200)", ("NULL",)),
            ("data_registo", "DATETIME2(0)", ()),
        ],
        "fks": [
            {"nome": "fk_documento_utilizador", "pai": "utilizador",
             "colunas": [("id_utilizador", "id_utilizador", "INT")], "opc": True, "uk": False},
        ],
        "uks_compostas": [
            ("uq_documento_tipo_ref", ["tipo_documento", "referencia"]),
        ],
    },
    # --- Linha 3: Comercialização em Loja & Alertas/Notificações ---
    {
        "nome": "rececao_loja",
        "grelha": (0, 3),
        "colunas": [
            ("id_rececao", "INT", ("PK",)),
            ("quantidade", "DECIMAL(12,3)", ("NULL",)),
        ],
        "fks": [
            # tipo_evento é coluna calculada persistida = 'Recepcao'
            {"nome": "fk_rececao_evento_tipo", "pai": "evento",
             "colunas": [("id_evento", "id_evento", "INT"), ("tipo_evento", "tipo_evento", "VARCHAR(20)")],
             "opc": False, "uk": True},
            {"nome": "fk_rececao_loja", "pai": "loja",
             "colunas": [("id_loja", "id_loja", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "venda",
        "grelha": (1, 3),
        "colunas": [
            ("id_venda", "INT", ("PK",)),
            ("quantidade", "DECIMAL(12,3)", ()),
            ("preco_unitario", "DECIMAL(10,2)", ()),
        ],
        "fks": [
            # tipo_evento é coluna calculada persistida = 'Venda'
            {"nome": "fk_venda_evento_tipo", "pai": "evento",
             "colunas": [("id_evento", "id_evento", "INT"), ("tipo_evento", "tipo_evento", "VARCHAR(20)")],
             "opc": False, "uk": True},
            {"nome": "fk_venda_loja", "pai": "loja",
             "colunas": [("id_loja", "id_loja", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "alerta",
        "grelha": (2, 3),
        "colunas": [
            ("id_alerta", "INT", ("PK",)),
            ("tipo_alerta", "VARCHAR(30)", ()),
            ("prioridade", "VARCHAR(10)", ()),
            ("nivel", "TINYINT", ()),
            ("motivo", "VARCHAR(400)", ()),
            ("data_hora_geracao", "DATETIME2(0)", ()),
            ("estado", "VARCHAR(15)", ()),
            ("data_hora_resolucao", "DATETIME2(0)", ("NULL",)),
            ("nota_resolucao", "VARCHAR(300)", ("NULL",)),
        ],
        "fks": [
            {"nome": "fk_alerta_lote", "pai": "lote",
             "colunas": [("id_lote", "id_lote", "INT")], "opc": False, "uk": False},
            {"nome": "fk_alerta_evento", "pai": "evento",
             "colunas": [("id_evento", "id_evento", "INT")], "opc": True, "uk": False},
            {"nome": "fk_alerta_empresa", "pai": "empresa",
             "colunas": [("id_empresa", "id_empresa", "INT")], "opc": True, "uk": False},
            {"nome": "fk_alerta_loja", "pai": "loja",
             "colunas": [("id_loja", "id_loja", "INT")], "opc": True, "uk": False},
            {"nome": "fk_alerta_utilizador_res", "pai": "utilizador",
             "colunas": [("id_utilizador_resolucao", "id_utilizador", "INT")], "opc": True, "uk": False},
        ],
        "uks_compostas": [],
    },
    {
        "nome": "notificacao",
        "grelha": (3, 3),
        "colunas": [
            ("id_notificacao", "INT", ("PK",)),
            ("data_hora_envio", "DATETIME2(0)", ()),
            ("lida", "BIT", ()),
            ("data_hora_leitura", "DATETIME2(0)", ("NULL",)),
        ],
        "fks": [
            {"nome": "fk_notif_alerta", "pai": "alerta",
             "colunas": [("id_alerta", "id_alerta", "INT")], "opc": False, "uk": False},
            {"nome": "fk_notif_utilizador", "pai": "utilizador",
             "colunas": [("id_utilizador", "id_utilizador", "INT")], "opc": False, "uk": False},
        ],
        "uks_compostas": [
            ("uq_notificacao_alerta_user", ["id_alerta", "id_utilizador"]),
        ],
    },
]


def construir_esquema_relacional_erdplus() -> dict[str, Any]:
    """Constrói esquema_relacional_final.erdplus (diagramType: 2) com UKs compostas e FKs nativas."""
    tid = {t["nome"]: idx + 1 for idx, t in enumerate(TABELAS_REL)}

    # Calcular alturas dinâmicas por linha para evitar qualquer sobreposição vertical
    alturas_por_linha: dict[int, int] = {}
    tabela_altura: dict[str, int] = {}
    for t in TABELAS_REL:
        fks_visiveis = [f for f in t["fks"] if not f.get("partilha_handle_de")]
        num_linhas_visuais = len(t["colunas"]) + sum(len(f["colunas"]) for f in fks_visiveis)
        h = max(84, REL_TABLE_HEADER_H + REL_TABLE_ROW_H * num_linhas_visuais)
        tabela_altura[t["nome"]] = h
        lin = t["grelha"][1]
        alturas_por_linha[lin] = max(alturas_por_linha.get(lin, 0), h)

    y_por_linha: dict[int, int] = {}
    y_atual = 60
    for lin in sorted(alturas_por_linha):
        y_por_linha[lin] = y_atual
        y_atual += alturas_por_linha[lin] + REL_DY_GAP

    nodes: list[dict[str, Any]] = []
    edges: list[dict[str, Any]] = []

    for t in TABELAS_REL:
        nome = t["nome"]
        t_num = tid[nome]
        node_id = f"t-{t_num}"
        col_g, lin_g = t["grelha"]
        x = 60 + col_g * REL_DX
        y = y_por_linha[lin_g]

        # Mapear coluna -> lista de números de grupos únicos compostos (1-based)
        col_grupos: dict[str, list[int]] = {}
        unique_groups_meta: list[dict[str, Any]] = []
        for g_idx, (uk_nome, uk_cols) in enumerate(t["uks_compostas"], start=1):
            for col_nome in uk_cols:
                col_grupos.setdefault(col_nome, []).append(g_idx)
            unique_groups_meta.append({
                "groupNumber": g_idx,
                "name": uk_nome,
                "columns": list(uk_cols),
            })

        columns_json: list[dict[str, Any]] = []
        pos_idx = 0

        # 1. Colunas próprias (PK + atributos não-FK)
        for col_nome, sql_tipo, flags in t["colunas"]:
            erd_tipo, erd_size = _tipo_erdplus(sql_tipo)
            col_obj: dict[str, Any] = {
                "id": f"c-{t_num}-{pos_idx + 1}",
                "name": col_nome,
                "type": erd_tipo,
                "position": pos_idx,
                "isPrimaryKey": "PK" in flags,
                "isOptional": "NULL" in flags,
                "isUnique": "UK" in flags,
            }
            if erd_size is not None:
                col_obj["size"] = erd_size
            if col_nome in col_grupos:
                col_obj["groupNumbers"] = sorted(col_grupos[col_nome])
            columns_json.append(col_obj)
            pos_idx += 1

        # 2. Colunas FK (nativo ERDPlus: isForeignKey=True + foreignKeyProps) e arestas Relational
        handle_por_fk: dict[str, str] = {}
        for fk_idx, fk in enumerate(t["fks"], start=1):
            pai = fk["pai"]
            pai_id = f"t-{tid[pai]}"
            partilha = fk.get("partilha_handle_de")
            gid = handle_por_fk[partilha] if partilha else f"g-{t_num}-{tid[pai]}-{fk_idx}"
            handle_por_fk[fk["nome"]] = gid

            fk_cols_json = []
            grupos_fk: set[int] = set()
            for sub_idx, (col_f, _col_p, sql_t) in enumerate(fk["colunas"], start=1):
                erd_t, erd_s = _tipo_erdplus(sql_t)
                item: dict[str, Any] = {
                    "id": f"fk-{t_num}-{fk_idx}-{sub_idx}",
                    "name": col_f,
                    "type": erd_t,
                }
                if erd_s is not None:
                    item["size"] = erd_s
                fk_cols_json.append(item)
                for g in col_grupos.get(col_f, []):
                    grupos_fk.add(g)

            fk_props = {
                "foreignKeyGroupId": gid,
                "sourceTableId": pai_id,
                "columns": fk_cols_json,
            }

            if not partilha:
                fk_col_obj: dict[str, Any] = {
                    "id": f"fk-col-{t_num}-{fk_idx}",
                    "name": fk["nome"],
                    "type": "None",
                    "position": pos_idx,
                    "isPrimaryKey": False,
                    "isForeignKey": True,
                    "isOptional": bool(fk["opc"]),
                    "isUnique": bool(fk["uk"]),
                    "foreignKeyProps": fk_props,
                }
                if grupos_fk:
                    fk_col_obj["groupNumbers"] = sorted(grupos_fk)
                columns_json.append(fk_col_obj)
                pos_idx += 1

            # Convenção nativa ERDPlus: source = tabela PAI (onde aponta a seta), target = tabela FILHA (onde está a FK)
            edges.append({
                "id": f"{pai_id}->{node_id}_{gid}_{fk['nome']}",
                "type": "Relational",
                "source": pai_id,
                "target": node_id,
                "targetHandle": f"foreign-key-handle-{gid}",
                "markerStart": {"type": "arrow"},
                "data": {"foreignKeyProps": fk_props},
            })

        # Garantir que todas as colunas referenciadas em uks_compostas existem na tabela
        nomes_colunas_tabela = set(c[0] for c in t["colunas"])
        for fk in t["fks"]:
            for col_f, _, _ in fk["colunas"]:
                nomes_colunas_tabela.add(col_f)
        for uk_nome, uk_cols in t["uks_compostas"]:
            for c in uk_cols:
                if c not in nomes_colunas_tabela:
                    raise KeyError(f"Coluna '{c}' da UK composta '{uk_nome}' não existe em '{nome}'")

        nodes.append({
            "id": node_id,
            "type": "Table",
            "position": {"x": x, "y": y},
            "data": {
                "label": nome,
                "isConnectable": True,
                "columns": columns_json,
                "numberOfGroups": len(unique_groups_meta),
                "uniqueGroups": unique_groups_meta,
                "isSelected": False,
            },
            "measured": {"width": 260, "height": tabela_altura[nome]},
            "selected": False,
            "dragging": False,
        })

    return {
        "diagramType": 2,
        "data": {
            "nodes": nodes,
            "edges": edges,
            "viewport": {"x": 30, "y": 30, "zoom": 0.45},
        },
        "name": "Rastreabilidade BookLedger — Esquema Relacional Final (3FN)",
        "folder": {"name": "Diagrams", "folderType": 1, "depth": 0, "id": 1},
        "id": 4,
        "updatedAtTimestamp": 0,
    }


# ===========================================================================
# VALIDADORES AUTOMÁTICOS (JSON, INTEGRIDADE REFERENCIAL, UKs E ZERO COLISÕES)
# ===========================================================================

def _posicoes_absolutas_er(doc: dict[str, Any]) -> list[tuple[str, float, float, float, float]]:
    por_id = {n["id"]: n for n in doc["data"]["nodes"]}
    caixas: list[tuple[str, float, float, float, float]] = []
    for n in doc["data"]["nodes"]:
        x = float(n["position"]["x"])
        y = float(n["position"]["y"])
        pid = n.get("parentId")
        if pid:
            p = por_id[pid]
            x += float(p["position"]["x"])
            y += float(p["position"]["y"])
        w, h = ER_BOX[n["type"]]
        caixas.append((n["id"], x, y, w, h))
    return caixas


def validar_er(doc: dict[str, Any], esperado_entidades: int, esperado_rels: int) -> None:
    assert doc["diagramType"] == 1
    nodes = doc["data"]["nodes"]
    edges = doc["data"]["edges"]
    por_id = {n["id"]: n for n in nodes}

    ents = [n for n in nodes if n["type"] == "Entity"]
    rels = [n for n in nodes if n["type"] == "Relationship"]
    attrs = [n for n in nodes if n["type"] == "Attribute"]
    assert len(ents) == esperado_entidades, f"Esperadas {esperado_entidades} entidades, obtidas {len(ents)}"
    assert len(rels) == esperado_rels, f"Esperados {esperado_rels} relacionamentos, obtidos {len(rels)}"

    # Verificar que não há atributos FK dentro de entidades conceptuais
    for a in attrs:
        pid = a["parentId"]
        assert pid in por_id, f"parentId inexistente: {pid}"
        pai = por_id[pid]
        if pai["type"] == "Entity":
            enome = pai["data"]["label"]
            anome = a["data"]["label"]
            if anome.startswith("id_") and anome not in {"id_fiscal", "id_bloco_falha"}:
                pk_esperada = {
                    "historico_estado_lote": "id_historico",
                    "rececao_loja": "id_rececao",
                    "auditoria_validacao": "id_validacao",
                }.get(enome, f"id_{enome}")
                assert anome == pk_esperada, f"Possível FK conceptual encontrada: {enome}.{anome}"

    # Verificar todas as arestas
    for e in edges:
        assert e["source"] in por_id, f"Edge source inexistente: {e['source']}"
        assert e["target"] in por_id, f"Edge target inexistente: {e['target']}"

    # Verificar zero sobreposições entre todas as caixas
    caixas = _posicoes_absolutas_er(doc)
    for i in range(len(caixas)):
        id1, x1, y1, w1, h1 = caixas[i]
        for j in range(i + 1, len(caixas)):
            id2, x2, y2, w2, h2 = caixas[j]
            assert not _colide(x1, y1, w1, h1, x2, y2, w2, h2, 2), (
                f"Sobreposição detetada em '{doc['name']}': {id1} ({x1},{y1}) vs {id2} ({x2},{y2})"
            )


def validar_relacional(doc: dict[str, Any]) -> tuple[int, int, int]:
    assert doc["diagramType"] == 2
    nodes = doc["data"]["nodes"]
    edges = doc["data"]["edges"]
    por_id = {n["id"]: n for n in nodes}

    handles_por_tabela: dict[str, set[str]] = {}
    total_uks_compostas = 0
    for n in nodes:
        assert n["type"] == "Table"
        d = n["data"]
        ug = d.get("uniqueGroups", [])
        assert d["numberOfGroups"] == len(ug), f"numberOfGroups divergente em {d['label']}"
        total_uks_compostas += len(ug)

        # Validar correspondência entre uniqueGroups e groupNumbers nas colunas
        grupos_em_cols: set[int] = set()
        handles: set[str] = set()
        for c in d["columns"]:
            for g in c.get("groupNumbers", []):
                grupos_em_cols.add(g)
            if c.get("isForeignKey"):
                gid = c["foreignKeyProps"]["foreignKeyGroupId"]
                handles.add(f"foreign-key-handle-{gid}")
        esperados = {g["groupNumber"] for g in ug}
        assert grupos_em_cols == esperados, (
            f"groupNumbers {grupos_em_cols} != uniqueGroups {esperados} em {d['label']}"
        )
        handles_por_tabela[n["id"]] = handles

    # Validar arestas FK e targetHandles
    for e in edges:
        assert e["type"] == "Relational"
        assert e["source"] in por_id, f"Tabela pai inexistente: {e['source']}"
        assert e["target"] in por_id, f"Tabela filha inexistente: {e['target']}"
        assert e["targetHandle"] in handles_por_tabela[e["target"]], (
            f"targetHandle '{e['targetHandle']}' não encontrado em {por_id[e['target']]['data']['label']}"
        )

    # Validar zero sobreposições entre tabelas
    caixas = [
        (n["data"]["label"], float(n["position"]["x"]), float(n["position"]["y"]),
         float(REL_TABLE_W), float(n["measured"]["height"]))
        for n in nodes
    ]
    for i in range(len(caixas)):
        n1, x1, y1, w1, h1 = caixas[i]
        for j in range(i + 1, len(caixas)):
            n2, x2, y2, w2, h2 = caixas[j]
            assert not _colide(x1, y1, w1, h1, x2, y2, w2, h2, 20), (
                f"Sobreposição de tabelas: {n1} vs {n2}"
            )

    return len(nodes), len(edges), total_uks_compostas


def gravar_e_validar_json(caminho: str, obj: dict[str, Any]) -> None:
    texto = json.dumps(obj, ensure_ascii=False, indent=2)
    with open(caminho, "w", encoding="utf-8", newline="\n") as f:
        f.write(texto + "\n")
    # Round-trip JSON
    with open(caminho, "r", encoding="utf-8") as f:
        lido = json.load(f)
    assert lido["diagramType"] == obj["diagramType"]


def main() -> None:
    der_v1 = construir_der_erdplus(
        "DER v1 — Núcleo do Domínio (BookLedger)",
        1,
        ENTIDADES_V1,
        RELS_V1,
        POS_V1,
        zoom=0.36,
    )
    validar_er(der_v1, esperado_entidades=7, esperado_rels=9)

    der_v2 = construir_der_erdplus(
        "DER v2 — BookLedger, Documentos N:M, Alertas e Auditoria",
        2,
        _construir_entidades_v2(),
        RELS_V1 + RELS_V2_NOVOS,
        POS_V2,
        zoom=0.28,
    )
    validar_er(der_v2, esperado_entidades=13, esperado_rels=25)

    der_v3 = construir_der_erdplus(
        "DER v3 — Modelo Conceptual Final Completo (3FN / CSV Oficiais)",
        3,
        _construir_entidades_v3(),
        RELS_V1 + RELS_V2_NOVOS + RELS_V3_NOVOS,
        POS_V3,
        zoom=0.24,
    )
    validar_er(der_v3, esperado_entidades=16, esperado_rels=30)

    rel_final = construir_esquema_relacional_erdplus()
    n_tabs, n_fks, n_uks = validar_relacional(rel_final)

    saidas = [
        ("der_v1_nucleo.erdplus", der_v1),
        ("der_v2_bookledger_alertas.erdplus", der_v2),
        ("der_v3_final.erdplus", der_v3),
        ("esquema_relacional_final.erdplus", rel_final),
    ]
    for ficheiro, conteudo in saidas:
        gravar_e_validar_json(os.path.join(PASTA, ficheiro), conteudo)

    print("Ficheiros .erdplus gerados e validados com sucesso:")
    print(f"  - der_v1_nucleo.erdplus: 7 entidades, 9 relacionamentos, {len(der_v1['data']['nodes'])} nós")
    print(f"  - der_v2_bookledger_alertas.erdplus: 13 entidades, 25 relacionamentos, {len(der_v2['data']['nodes'])} nós")
    print(f"  - der_v3_final.erdplus: 16 entidades, 30 relacionamentos, {len(der_v3['data']['nodes'])} nós")
    print(f"  - esquema_relacional_final.erdplus: {n_tabs} tabelas, {n_fks} FKs, {n_uks} UKs compostas")


if __name__ == "__main__":
    main()
