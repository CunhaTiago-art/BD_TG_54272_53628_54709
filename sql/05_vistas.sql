/* ============================================================================
 * 05_vistas.sql
 * As 6 vistas obrigatórias (Secção 8), vistas de estatísticas (Secção 12) e
 * vistas com isolamento estrito por empresa/loja/utilizador (RNF03).
 * SGBD: Microsoft SQL Server 2019+ (RastreabilidadeBD, colação UTF-8)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 1: OS CINCO ÚLTIMOS LOTES REGISTADOS
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_ultimos_cinco_lotes
AS
SELECT TOP (5)
    l.id_lote,
    l.codigo_lote,
    p.codigo_ean,
    p.nome                  AS nome_produto,
    c.nome                  AS categoria,
    emp.gln                 AS gln_produtor,
    emp.nome                AS nome_produtor,
    l.pais_origem,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    p.unidade,
    l.estado,
    l.data_registo,
    (SELECT COUNT(*) FROM dbo.evento AS e WHERE e.id_lote = l.id_lote) AS total_eventos,
    (SELECT COUNT(*) FROM dbo.bloco  AS b WHERE b.id_lote = l.id_lote) AS total_blocos
FROM dbo.lote      AS l
JOIN dbo.produto   AS p   ON p.id_produto   = l.id_produto
JOIN dbo.categoria AS c   ON c.id_categoria = p.id_categoria
JOIN dbo.empresa   AS emp ON emp.id_empresa = l.id_empresa_produtor
ORDER BY l.data_registo DESC, l.id_lote DESC;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 2: OS PRODUTOS POR LOJA (+ versão isolada para GestorLoja)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_produtos_por_loja
AS
WITH rec_loja AS (
    SELECT
        e.id_lote,
        r.id_loja,
        COUNT(*)                                              AS num_rececoes,
        SUM(CASE WHEN r.quantidade IS NULL THEN 1 ELSE 0 END) AS tem_qtd_nula,
        SUM(r.quantidade)                                     AS qtd_recebida_loja,
        MIN(e.data_hora)                                      AS data_primeira_rececao,
        MAX(e.data_hora)                                      AS data_ultima_rececao
    FROM dbo.rececao_loja AS r
    JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
    GROUP BY e.id_lote, r.id_loja
),
vnd_loja AS (
    SELECT
        e.id_lote,
        v.id_loja,
        COUNT(*)            AS num_vendas_loja,
        SUM(v.quantidade)   AS qtd_vendida_loja,
        SUM(v.quantidade * v.preco_unitario) AS receita_loja,
        MAX(e.data_hora)    AS data_ultima_venda
    FROM dbo.venda  AS v
    JOIN dbo.evento AS e ON e.id_evento = v.id_evento
    GROUP BY e.id_lote, v.id_loja
),
vnd_lote AS (
    SELECT
        e.id_lote,
        SUM(v.quantidade) AS qtd_vendida_lote
    FROM dbo.venda  AS v
    JOIN dbo.evento AS e ON e.id_evento = v.id_evento
    GROUP BY e.id_lote
)
SELECT
    lj.id_loja,
    lj.codigo_loja,
    el.nome                                              AS nome_loja,
    el.cidade                                            AS cidade_loja,
    lj.responsavel,
    l.id_lote,
    l.codigo_lote,
    l.estado                                             AS estado_lote,
    p.id_produto,
    p.codigo_ean,
    p.nome                                               AS nome_produto,
    c.nome                                               AS categoria,
    p.unidade,
    p.temp_min,
    p.temp_max,
    l.data_producao,
    l.data_validade,
    DATEDIFF(DAY, CAST(GETDATE() AS DATE), l.data_validade) AS dias_ate_validade,
    l.quantidade_inicial                                 AS quantidade_inicial_lote,
    rl.qtd_recebida_loja                                 AS quantidade_recebida_loja,
    ISNULL(vl.qtd_vendida_loja, CAST(0.000 AS DECIMAL(12,3))) AS quantidade_vendida_loja,
    ISNULL(vt.qtd_vendida_lote, CAST(0.000 AS DECIMAL(12,3))) AS quantidade_vendida_lote,
    CAST(
        CASE
            WHEN l.estado IN ('Recolhido', 'Esgotado') THEN 0.000
            WHEN rl.tem_qtd_nula = 0 THEN
                CASE
                    WHEN (ISNULL(rl.qtd_recebida_loja, 0) - ISNULL(vl.qtd_vendida_loja, 0))
                         < (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0))
                    THEN CASE
                             WHEN (ISNULL(rl.qtd_recebida_loja, 0) - ISNULL(vl.qtd_vendida_loja, 0)) > 0
                             THEN (ISNULL(rl.qtd_recebida_loja, 0) - ISNULL(vl.qtd_vendida_loja, 0))
                             ELSE 0.000
                         END
                    ELSE CASE
                             WHEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0)) > 0
                             THEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0))
                             ELSE 0.000
                         END
                END
            ELSE
                CASE
                    WHEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0)) > 0
                    THEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0))
                    ELSE 0.000
                END
        END
    AS DECIMAL(12,3))                                    AS quantidade_disponivel,
    ISNULL(vl.num_vendas_loja, 0)                        AS num_vendas_loja,
    ISNULL(vl.receita_loja, CAST(0.00 AS DECIMAL(14,2))) AS receita_loja,
    rl.data_primeira_rececao,
    rl.data_ultima_rececao,
    vl.data_ultima_venda
FROM rec_loja      AS rl
JOIN dbo.loja      AS lj ON lj.id_loja      = rl.id_loja
JOIN dbo.empresa   AS el ON el.id_empresa   = lj.id_empresa
JOIN dbo.lote      AS l  ON l.id_lote       = rl.id_lote
JOIN dbo.produto   AS p  ON p.id_produto    = l.id_produto
JOIN dbo.categoria AS c  ON c.id_categoria  = p.id_categoria
LEFT JOIN vnd_loja AS vl ON vl.id_lote      = rl.id_lote AND vl.id_loja = rl.id_loja
LEFT JOIN vnd_lote AS vt ON vt.id_lote      = rl.id_lote;
GO

CREATE OR ALTER VIEW dbo.v_produtos_minha_loja
AS
SELECT v.*
FROM dbo.v_produtos_por_loja AS v
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR v.id_loja = dbo.fn_sessao_loja();
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 3: OS ALERTAS ATIVOS (+ vistas isoladas por empresa/loja)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_alertas_ativos
AS
SELECT
    a.id_alerta,
    a.id_lote,
    l.codigo_lote,
    l.estado        AS estado_lote,
    p.codigo_ean,
    p.nome          AS nome_produto,
    a.id_evento,
    a.id_empresa,
    emp.nome        AS nome_empresa,
    a.id_loja,
    lj.codigo_loja,
    a.tipo_alerta,
    a.prioridade,
    CASE a.prioridade
        WHEN 'Alta'  THEN 1
        WHEN 'Media' THEN 2
        ELSE 3
    END             AS prioridade_ordem,
    a.nivel,
    CASE a.nivel
        WHEN 1 THEN 'Conforme'
        WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
        WHEN 3 THEN 'Grave'
        WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
    END             AS designacao_nivel,
    a.motivo,
    a.data_hora_geracao,
    a.estado
FROM dbo.alerta      AS a
JOIN dbo.lote        AS l   ON l.id_lote      = a.id_lote
JOIN dbo.produto     AS p   ON p.id_produto   = l.id_produto
LEFT JOIN dbo.empresa AS emp ON emp.id_empresa = a.id_empresa
LEFT JOIN dbo.loja   AS lj  ON lj.id_loja     = a.id_loja
WHERE a.estado = 'Ativo';
GO

CREATE OR ALTER VIEW dbo.v_alertas_empresa
AS
SELECT
    a.id_alerta,
    a.id_lote,
    l.codigo_lote,
    l.estado          AS estado_lote,
    p.codigo_ean,
    p.nome            AS nome_produto,
    a.id_evento,
    a.id_empresa,
    emp.nome          AS nome_empresa,
    a.id_loja,
    lj.codigo_loja,
    a.tipo_alerta,
    a.prioridade,
    CASE a.prioridade
        WHEN 'Alta'  THEN 1
        WHEN 'Media' THEN 2
        ELSE 3
    END               AS prioridade_ordem,
    a.nivel,
    CASE a.nivel
        WHEN 1 THEN 'Conforme'
        WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
        WHEN 3 THEN 'Grave'
        WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
    END               AS designacao_nivel,
    a.motivo,
    a.data_hora_geracao,
    a.estado,
    a.id_utilizador_resolucao,
    ur.nome           AS resolvido_por,
    a.data_hora_resolucao,
    a.nota_resolucao
FROM dbo.alerta          AS a
JOIN dbo.lote            AS l   ON l.id_lote       = a.id_lote
JOIN dbo.produto         AS p   ON p.id_produto    = l.id_produto
LEFT JOIN dbo.empresa    AS emp ON emp.id_empresa  = a.id_empresa
LEFT JOIN dbo.loja       AS lj  ON lj.id_loja      = a.id_loja
LEFT JOIN dbo.utilizador AS ur  ON ur.id_utilizador = a.id_utilizador_resolucao
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           a.id_empresa = dbo.fn_sessao_empresa()
           OR l.id_empresa_produtor = dbo.fn_sessao_empresa()
           OR EXISTS (
               SELECT 1
               FROM dbo.evento AS e
               WHERE e.id_lote    = a.id_lote
                 AND e.id_empresa = dbo.fn_sessao_empresa()
           )
       )
   );
GO

CREATE OR ALTER VIEW dbo.v_alertas_minha_loja
AS
SELECT
    a.id_alerta,
    a.id_lote,
    l.codigo_lote,
    l.estado          AS estado_lote,
    p.codigo_ean,
    p.nome            AS nome_produto,
    a.id_evento,
    a.id_empresa,
    emp.nome          AS nome_empresa,
    a.id_loja,
    lj.codigo_loja,
    a.tipo_alerta,
    a.prioridade,
    CASE a.prioridade
        WHEN 'Alta'  THEN 1
        WHEN 'Media' THEN 2
        ELSE 3
    END               AS prioridade_ordem,
    a.nivel,
    CASE a.nivel
        WHEN 1 THEN 'Conforme'
        WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
        WHEN 3 THEN 'Grave'
        WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
    END               AS designacao_nivel,
    a.motivo,
    a.data_hora_geracao,
    a.estado,
    a.id_utilizador_resolucao,
    ur.nome           AS resolvido_por,
    a.data_hora_resolucao,
    a.nota_resolucao
FROM dbo.alerta          AS a
JOIN dbo.lote            AS l   ON l.id_lote       = a.id_lote
JOIN dbo.produto         AS p   ON p.id_produto    = l.id_produto
LEFT JOIN dbo.empresa    AS emp ON emp.id_empresa  = a.id_empresa
LEFT JOIN dbo.loja       AS lj  ON lj.id_loja      = a.id_loja
LEFT JOIN dbo.utilizador AS ur  ON ur.id_utilizador = a.id_utilizador_resolucao
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_loja() IS NOT NULL
       AND (
           a.id_loja = dbo.fn_sessao_loja()
           OR (
               a.id_loja IS NULL
               AND EXISTS (
                   SELECT 1
                   FROM dbo.rececao_loja AS r
                   JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
                   WHERE e.id_lote = a.id_lote
                     AND r.id_loja = dbo.fn_sessao_loja()
               )
           )
       )
   );
GO

CREATE OR ALTER VIEW dbo.v_notificacoes_utilizador
AS
SELECT
    n.id_notificacao,
    n.id_alerta,
    n.id_utilizador,
    n.data_hora_envio,
    n.lida,
    n.data_hora_leitura,
    a.id_lote,
    l.codigo_lote,
    p.nome       AS nome_produto,
    a.tipo_alerta,
    a.prioridade,
    a.nivel,
    a.motivo,
    a.estado     AS estado_alerta
FROM dbo.notificacao AS n
JOIN dbo.alerta      AS a ON a.id_alerta  = n.id_alerta
JOIN dbo.lote        AS l ON l.id_lote    = a.id_lote
JOIN dbo.produto     AS p ON p.id_produto = l.id_produto
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR n.id_utilizador = dbo.fn_sessao_utilizador();
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 4: CLASSIFICAÇÃO DOS FORNECEDORES
 *   Corrige C.1: atribui alertas sem id_empresa (Validade, TransitoLongo,
 *   Recolha, CadeiaComprometida) ao produtor do lote via COALESCE.
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_classificacao_fornecedores
AS
WITH alertas_por_empresa AS (
    SELECT
        COALESCE(a.id_empresa, l.id_empresa_produtor) AS id_empresa_resp,
        COUNT(*)                                      AS total_alertas,
        SUM(CASE WHEN a.estado = 'Ativo' THEN 1 ELSE 0 END) AS alertas_ativos,
        SUM(CASE WHEN a.prioridade = 'Alta' THEN 1 ELSE 0 END) AS alertas_alta,
        SUM(CASE WHEN a.nivel IN (3, 4) THEN 1 ELSE 0 END) AS alertas_nivel_3_4,
        SUM(CASE WHEN a.nivel = 4 THEN 1 ELSE 0 END)  AS alertas_nivel_4,
        SUM(CASE WHEN a.nivel = 3 THEN 1 ELSE 0 END)  AS alertas_nivel_3,
        SUM(CASE WHEN a.nivel = 2 THEN 1 ELSE 0 END)  AS alertas_nivel_2
    FROM dbo.alerta AS a
    JOIN dbo.lote   AS l ON l.id_lote = a.id_lote
    GROUP BY COALESCE(a.id_empresa, l.id_empresa_produtor)
),
base AS (
    SELECT
        emp.id_empresa,
        emp.gln,
        emp.nome,
        emp.tipo_empresa,
        emp.pais,
        emp.cidade,
        (SELECT COUNT(*) FROM dbo.lote   AS l WHERE l.id_empresa_produtor = emp.id_empresa) AS total_lotes_produzidos,
        (SELECT COUNT(*) FROM dbo.evento AS e WHERE e.id_empresa          = emp.id_empresa) AS total_eventos,
        (SELECT COUNT(*) FROM dbo.certificacao AS ct WHERE ct.id_empresa  = emp.id_empresa AND ct.data_validade >= CAST(GETDATE() AS DATE)) AS certificacoes_validas,
        ISNULL(ap.total_alertas, 0)     AS total_alertas,
        ISNULL(ap.alertas_ativos, 0)    AS alertas_ativos,
        ISNULL(ap.alertas_alta, 0)      AS alertas_alta,
        ISNULL(ap.alertas_nivel_3_4, 0) AS alertas_nivel_3_4,
        CASE
            WHEN 100 - (ISNULL(ap.alertas_nivel_4, 0) * 15 + ISNULL(ap.alertas_nivel_3, 0) * 8 + ISNULL(ap.alertas_nivel_2, 0) * 3) < 0
            THEN 0
            ELSE 100 - (ISNULL(ap.alertas_nivel_4, 0) * 15 + ISNULL(ap.alertas_nivel_3, 0) * 8 + ISNULL(ap.alertas_nivel_2, 0) * 3)
        END AS pontuacao_conformidade
    FROM dbo.empresa AS emp
    LEFT JOIN alertas_por_empresa AS ap ON ap.id_empresa_resp = emp.id_empresa
    WHERE emp.tipo_empresa <> 'Loja'
)
SELECT
    id_empresa,
    gln,
    nome,
    tipo_empresa,
    pais,
    cidade,
    total_lotes_produzidos,
    total_eventos,
    certificacoes_validas,
    total_alertas,
    alertas_ativos,
    alertas_alta,
    alertas_nivel_3_4,
    pontuacao_conformidade,
    CASE
        WHEN pontuacao_conformidade >= 90 AND alertas_alta = 0 THEN 'Excelente'
        WHEN pontuacao_conformidade >= 75                      THEN 'Conforme'
        WHEN pontuacao_conformidade >= 50                      THEN CAST(N'Atenção' AS VARCHAR(20))
        ELSE CAST(N'Crítico' AS VARCHAR(20))
    END AS classificacao
FROM base;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 5: RASTREABILIDADE COMPLETA DE UM LOTE (+ certificações)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_rastreabilidade_lote
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    l.estado               AS estado_lote,
    l.pais_origem,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    p.id_produto,
    p.codigo_ean,
    p.nome                 AS nome_produto,
    c.nome                 AS categoria,
    p.unidade,
    p.temp_min,
    p.temp_max,
    p.conservacao,
    l.id_empresa_produtor,
    ep.gln                 AS gln_produtor,
    ep.nome                AS nome_produtor,
    ep.pais                AS pais_produtor,
    e.id_evento,
    e.ordem_lote,
    e.tipo_evento,
    e.data_hora,
    e.id_empresa,
    ee.gln                 AS gln_entidade,
    ee.nome                AS nome_entidade,
    ee.tipo_empresa        AS tipo_entidade,
    ee.pais                AS pais_entidade,
    ee.cidade              AS cidade_entidade,
    e.localizacao,
    e.latitude,
    e.longitude,
    e.temperatura,
    e.origem,
    e.destino,
    e.id_evento_corrigido,
    e.motivo_correcao,
    e.observacoes,
    u.nome                 AS registado_por,
    b.id_bloco,
    b.hash_anterior,
    b.hash_actual,
    b.valor_aleatorio,
    b.data_hora_registo    AS data_hora_bloco,
    v.quantidade           AS quantidade_vendida,
    v.preco_unitario,
    rl.quantidade          AS quantidade_recebida_loja,
    docs.documentos_resumo
FROM dbo.lote         AS l
JOIN dbo.produto      AS p  ON p.id_produto    = l.id_produto
JOIN dbo.categoria    AS c  ON c.id_categoria  = p.id_categoria
JOIN dbo.empresa      AS ep ON ep.id_empresa   = l.id_empresa_produtor
JOIN dbo.evento       AS e  ON e.id_lote       = l.id_lote
JOIN dbo.empresa      AS ee ON ee.id_empresa   = e.id_empresa
JOIN dbo.utilizador   AS u  ON u.id_utilizador = e.id_utilizador
LEFT JOIN dbo.bloco   AS b  ON b.id_evento     = e.id_evento AND b.id_lote = e.id_lote
LEFT JOIN dbo.venda   AS v  ON v.id_evento     = e.id_evento
LEFT JOIN dbo.rececao_loja AS rl ON rl.id_evento = e.id_evento
OUTER APPLY (
    SELECT STRING_AGG(
        CAST(CONCAT(d.tipo_documento, ':', d.referencia) AS VARCHAR(MAX)),
        ', '
    ) WITHIN GROUP (ORDER BY d.tipo_documento ASC, d.referencia ASC) AS documentos_resumo
    FROM dbo.evento_documento AS ed
    JOIN dbo.documento        AS d  ON d.id_documento = ed.id_documento
    WHERE ed.id_evento = e.id_evento
) AS docs;
GO

CREATE OR ALTER VIEW dbo.v_certificacoes_lote
AS
SELECT DISTINCT
    l.id_lote,
    l.codigo_lote,
    emp.id_empresa,
    emp.gln,
    emp.nome               AS nome_empresa,
    emp.tipo_empresa,
    ct.id_certificacao,
    ct.nome_certificacao,
    ct.organismo,
    ct.numero,
    ct.data_emissao,
    ct.data_validade,
    CASE WHEN ct.data_validade >= CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END AS valida_hoje
FROM dbo.lote         AS l
JOIN dbo.empresa      AS emp ON emp.id_empresa = l.id_empresa_produtor
                             OR EXISTS (
                                 SELECT 1
                                 FROM dbo.evento AS e
                                 WHERE e.id_lote    = l.id_lote
                                   AND e.id_empresa = emp.id_empresa
                             )
JOIN dbo.certificacao AS ct  ON ct.id_empresa = emp.id_empresa;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 6: ESTADO DAS CADEIAS (BOOKLEDGER)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_estado_cadeias
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    p.codigo_ean,
    p.nome                AS nome_produto,
    emp.nome              AS nome_produtor,
    l.estado              AS estado_lote,
    val.num_eventos       AS total_eventos,
    val.num_blocos        AS total_blocos,
    val.resultado         AS estado_cadeia,
    val.id_bloco_falha,
    val.detalhe           AS detalhe_validacao,
    ult.data_hora         AS ultima_validacao_auditoria,
    ult.resultado         AS ultimo_resultado_auditoria
FROM dbo.lote    AS l
JOIN dbo.produto AS p   ON p.id_produto = l.id_produto
JOIN dbo.empresa AS emp ON emp.id_empresa = l.id_empresa_produtor
CROSS APPLY dbo.fn_validar_lote(l.id_lote) AS val
OUTER APPLY (
    SELECT TOP (1) av.data_hora, av.resultado
    FROM dbo.auditoria_validacao AS av
    WHERE av.id_lote = l.id_lote
    ORDER BY av.data_hora DESC, av.id_validacao DESC
) AS ult;
GO

/* ============================================================================
 * VISTAS DE ESTATÍSTICAS OBRIGATÓRIAS (SECÇÃO 12 — RF11)
 * ============================================================================ */

-- Lotes atualmente em transporte: mede desde o INÍCIO do trânsito atual
-- (após o último evento não-Transporte/não-Expedicao), sem reset em leituras intermédias!
CREATE OR ALTER VIEW dbo.v_lotes_em_transporte
AS
WITH ult_op AS (
    SELECT
        e.id_lote,
        e.tipo_evento,
        e.data_hora,
        e.localizacao,
        e.ordem_lote,
        ROW_NUMBER() OVER (PARTITION BY e.id_lote ORDER BY e.data_hora DESC, e.ordem_lote DESC, e.id_evento DESC) AS rn
    FROM dbo.evento AS e
    WHERE e.tipo_evento <> 'Correcao'
),
ult_nao_transporte AS (
    SELECT
        e.id_lote,
        MAX(e.ordem_lote) AS max_ordem_nao_trans
    FROM dbo.evento AS e
    WHERE e.tipo_evento NOT IN ('Transporte', 'Expedicao', 'Correcao')
    GROUP BY e.id_lote
),
inicio_leg AS (
    SELECT
        e.id_lote,
        MIN(e.data_hora) AS inicio_transporte
    FROM dbo.evento AS e
    LEFT JOIN ult_nao_transporte AS u ON u.id_lote = e.id_lote
    WHERE e.tipo_evento IN ('Transporte', 'Expedicao')
      AND e.ordem_lote > ISNULL(u.max_ordem_nao_trans, 0)
    GROUP BY e.id_lote
)
SELECT
    l.id_lote,
    l.codigo_lote,
    p.nome                                                         AS nome_produto,
    il.inicio_transporte,
    uo.data_hora                                                   AS ultimo_evento_transporte,
    uo.localizacao                                                 AS ultima_localizacao,
    CAST(DATEDIFF(MINUTE, il.inicio_transporte, GETDATE()) / 60.0 AS DECIMAL(10,2)) AS horas_em_transporte,
    CASE WHEN DATEDIFF(MINUTE, il.inicio_transporte, GETDATE()) > 2880 THEN 1 ELSE 0 END AS mais_de_48h
FROM ult_op      AS uo
JOIN dbo.lote    AS l  ON l.id_lote    = uo.id_lote
JOIN dbo.produto AS p  ON p.id_produto = l.id_produto
JOIN inicio_leg  AS il ON il.id_lote   = l.id_lote
WHERE uo.rn = 1
  AND uo.tipo_evento IN ('Transporte', 'Expedicao')
  AND l.estado = 'Disponivel';
GO

-- Novos lotes no último mês por fornecedor e por país (Secção 12 #5)
CREATE OR ALTER VIEW dbo.v_novos_lotes_ultimo_mes
AS
SELECT
    emp.id_empresa,
    emp.gln,
    emp.nome            AS nome_fornecedor,
    l.pais_origem,
    COUNT(*)            AS total_novos_lotes,
    SUM(l.quantidade_inicial) AS quantidade_total
FROM dbo.lote    AS l
JOIN dbo.empresa AS emp ON emp.id_empresa = l.id_empresa_produtor
WHERE l.data_producao >= DATEADD(MONTH, -1, CAST(GETDATE() AS DATE))
   OR l.data_registo  >= DATEADD(MONTH, -1, SYSDATETIME())
GROUP BY emp.id_empresa, emp.gln, emp.nome, l.pais_origem;
GO

-- Evolução das quebras da cadeia de frio ao longo do tempo (Secção 12 #7 — matplotlib)
CREATE OR ALTER VIEW dbo.v_quebras_frio_evolucao
AS
SELECT
    CAST(COALESCE(e.data_hora, a.data_hora_geracao) AS DATE) AS data_ocorrencia,
    CONVERT(CHAR(7), COALESCE(e.data_hora, a.data_hora_geracao), 126) AS ano_mes,
    COUNT(*)                                                 AS total_quebras,
    SUM(CASE WHEN a.nivel = 3 THEN 1 ELSE 0 END)             AS quebras_nivel_3,
    SUM(CASE WHEN a.nivel = 4 THEN 1 ELSE 0 END)             AS quebras_nivel_4,
    COUNT(DISTINCT a.id_lote)                                AS lotes_afetados
FROM dbo.alerta      AS a
LEFT JOIN dbo.evento AS e ON e.id_evento = a.id_evento
WHERE a.tipo_alerta = 'QuebraFrio'
GROUP BY
    CAST(COALESCE(e.data_hora, a.data_hora_geracao) AS DATE),
    CONVERT(CHAR(7), COALESCE(e.data_hora, a.data_hora_geracao), 126);
GO

-- Estatísticas globais consolidadas (Secção 12 #1..#6)
CREATE OR ALTER VIEW dbo.v_estatisticas_globais
AS
SELECT
    (SELECT COUNT(*) FROM dbo.alerta WHERE estado = 'Ativo' AND nivel IN (3, 4)) AS alertas_ativos_nivel_3_4,
    (SELECT COUNT(*) FROM dbo.alerta WHERE nivel IN (3, 4))                      AS alertas_total_nivel_3_4,
    (SELECT COUNT(*) FROM dbo.lote)                                              AS total_lotes,
    (SELECT COUNT(*) FROM dbo.lote WHERE estado = 'Disponivel')                  AS lotes_disponiveis,
    (SELECT COUNT(*) FROM dbo.lote WHERE estado = 'Esgotado')                    AS lotes_esgotados,
    (SELECT COUNT(*) FROM dbo.lote WHERE estado = 'Recolhido')                   AS lotes_recolhidos,
    (
        SELECT COUNT(*)
        FROM dbo.lote
        WHERE estado = 'Disponivel'
          AND data_validade >= CAST(GETDATE() AS DATE)
          AND DATEDIFF(DAY, CAST(GETDATE() AS DATE), data_validade) < 7
    ) AS lotes_validade_7_dias,
    (
        SELECT COUNT(*)
        FROM dbo.lote
        WHERE estado = 'Disponivel'
          AND data_validade < CAST(GETDATE() AS DATE)
    ) AS lotes_expirados,
    (SELECT COUNT(*) FROM dbo.v_lotes_em_transporte WHERE mais_de_48h = 1)       AS lotes_em_transporte_48h,
    (SELECT COUNT(*) FROM dbo.v_estado_cadeias WHERE estado_cadeia = 'Valida')   AS cadeias_validas,
    -- Mesmo critério dos alertas de sp_validar_lote: um lote acabado de criar, ainda sem
    -- eventos (SemBlocos), não tem cadeia e por isso não conta como comprometido
    (SELECT COUNT(*) FROM dbo.v_estado_cadeias
      WHERE estado_cadeia IN ('CadeiaComprometida', 'EncadeamentoQuebrado', 'EventoNaoSelado')) AS cadeias_comprometidas;
GO

-- Estatísticas por loja (+ versão isolada para GestorLoja — App B, RF11)
CREATE OR ALTER VIEW dbo.v_estatisticas_loja
AS
SELECT
    lj.id_loja,
    lj.codigo_loja,
    emp.nome        AS nome_loja,
    emp.cidade,
    lj.responsavel,
    COUNT(DISTINCT pl.id_lote) AS total_lotes_recebidos,
    SUM(CASE WHEN pl.estado_lote = 'Disponivel' AND pl.quantidade_disponivel > 0 THEN 1 ELSE 0 END) AS lotes_disponiveis,
    SUM(CASE WHEN pl.estado_lote = 'Recolhido' THEN 1 ELSE 0 END) AS lotes_recolhidos,
    SUM(CASE WHEN pl.estado_lote = 'Disponivel' AND pl.dias_ate_validade BETWEEN 0 AND 6 THEN 1 ELSE 0 END) AS lotes_validade_7_dias,
    ISNULL(SUM(pl.num_vendas_loja), 0)       AS total_vendas,
    ISNULL(SUM(pl.quantidade_vendida_loja), CAST(0.000 AS DECIMAL(12,3))) AS quantidade_total_vendida,
    ISNULL(SUM(pl.receita_loja), CAST(0.00 AS DECIMAL(14,2))) AS receita_total,
    (
        SELECT COUNT(*)
        FROM dbo.alerta AS a
        WHERE a.estado = 'Ativo'
          AND (
              a.id_loja = lj.id_loja
              OR (
                  a.id_loja IS NULL
                  AND EXISTS (
                      SELECT 1
                      FROM dbo.rececao_loja AS r
                      JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
                      WHERE e.id_lote = a.id_lote AND r.id_loja = lj.id_loja
                  )
              )
          )
    ) AS alertas_ativos_loja,
    (
        SELECT COUNT(*)
        FROM dbo.alerta AS a
        WHERE a.estado = 'Ativo'
          AND a.nivel IN (3, 4)
          AND (
              a.id_loja = lj.id_loja
              OR (
                  a.id_loja IS NULL
                  AND EXISTS (
                      SELECT 1
                      FROM dbo.rececao_loja AS r
                      JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
                      WHERE e.id_lote = a.id_lote AND r.id_loja = lj.id_loja
                  )
              )
          )
    ) AS alertas_nivel_3_4_loja
FROM dbo.loja AS lj
JOIN dbo.empresa AS emp ON emp.id_empresa = lj.id_empresa
LEFT JOIN dbo.v_produtos_por_loja AS pl ON pl.id_loja = lj.id_loja
GROUP BY lj.id_loja, lj.codigo_loja, emp.nome, emp.cidade, lj.responsavel;
GO

CREATE OR ALTER VIEW dbo.v_estatisticas_minha_loja
AS
SELECT el.*
FROM dbo.v_estatisticas_loja AS el
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR el.id_loja = dbo.fn_sessao_loja();
GO

/* ============================================================================
 * VISTAS OPERACIONAIS COM ISOLAMENTO POR EMPRESA / PERFIL (App A e App C)
 * ============================================================================ */

-- Lotes isolados à empresa do Operador autenticado (produtor OU interveniente em eventos)
CREATE OR ALTER VIEW dbo.v_lotes_empresa
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    l.id_produto,
    p.codigo_ean,
    p.nome                AS nome_produto,
    c.nome                AS categoria,
    p.unidade,
    p.temp_min,
    p.temp_max,
    l.id_empresa_produtor,
    emp.gln               AS gln_produtor,
    emp.nome              AS nome_produtor,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    l.pais_origem,
    l.estado,
    l.data_registo,
    (SELECT COUNT(*) FROM dbo.evento AS e WHERE e.id_lote = l.id_lote) AS total_eventos,
    (SELECT COUNT(*) FROM dbo.bloco  AS b WHERE b.id_lote = l.id_lote) AS total_blocos
FROM dbo.lote      AS l
JOIN dbo.produto   AS p   ON p.id_produto   = l.id_produto
JOIN dbo.categoria AS c   ON c.id_categoria = p.id_categoria
JOIN dbo.empresa   AS emp ON emp.id_empresa = l.id_empresa_produtor
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           l.id_empresa_produtor = dbo.fn_sessao_empresa()
           OR EXISTS (
               SELECT 1
               FROM dbo.evento AS e
               WHERE e.id_lote    = l.id_lote
                 AND e.id_empresa = dbo.fn_sessao_empresa()
           )
       )
   );
GO

-- Eventos isolados aos lotes da empresa do Operador autenticado
CREATE OR ALTER VIEW dbo.v_eventos_empresa
AS
SELECT
    e.id_evento,
    e.id_lote,
    l.codigo_lote,
    e.ordem_lote,
    e.tipo_evento,
    e.data_hora,
    e.id_empresa,
    emp.gln         AS gln_entidade,
    emp.nome        AS nome_entidade,
    e.localizacao,
    e.latitude,
    e.longitude,
    e.temperatura,
    e.origem,
    e.destino,
    e.id_evento_corrigido,
    e.motivo_correcao,
    e.observacoes,
    b.id_bloco,
    b.hash_actual,
    CASE WHEN e.id_empresa = dbo.fn_sessao_empresa() THEN 1 ELSE 0 END AS pertence_minha_empresa
FROM dbo.evento    AS e
JOIN dbo.lote      AS l   ON l.id_lote    = e.id_lote
JOIN dbo.empresa   AS emp ON emp.id_empresa = e.id_empresa
LEFT JOIN dbo.bloco AS b  ON b.id_evento  = e.id_evento AND b.id_lote = e.id_lote
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           l.id_empresa_produtor = dbo.fn_sessao_empresa()
           OR EXISTS (
               SELECT 1
               FROM dbo.evento AS ex
               WHERE ex.id_lote    = e.id_lote
                 AND ex.id_empresa = dbo.fn_sessao_empresa()
           )
       )
   );
GO

-- Documentos isolados aos eventos da empresa (N:M — impede fuga de docs entre concorrentes)
CREATE OR ALTER VIEW dbo.v_documentos_empresa
AS
SELECT
    ed.id_evento_documento,
    ed.id_evento,
    e.id_lote,
    l.codigo_lote,
    e.ordem_lote,
    e.tipo_evento,
    d.id_documento,
    d.tipo_documento,
    d.referencia,
    d.data_emissao,
    d.entidade_emissora,
    d.hash_ficheiro,
    d.nome_ficheiro,
    ed.data_associacao
FROM dbo.evento_documento AS ed
JOIN dbo.documento        AS d ON d.id_documento = ed.id_documento
JOIN dbo.evento           AS e ON e.id_evento    = ed.id_evento
JOIN dbo.lote             AS l ON l.id_lote      = e.id_lote
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           e.id_empresa          = dbo.fn_sessao_empresa()
           OR l.id_empresa_produtor = dbo.fn_sessao_empresa()
       )
   );
GO

-- Catálogos de apoio (sem dados sensíveis)
CREATE OR ALTER VIEW dbo.v_produtos_catalogo
AS
SELECT
    p.id_produto,
    p.codigo_ean,
    p.nome,
    c.id_categoria,
    c.nome AS categoria,
    p.descricao,
    p.unidade,
    p.validade_dias,
    p.conservacao,
    p.temp_min,
    p.temp_max,
    p.perecivel
FROM dbo.produto   AS p
JOIN dbo.categoria AS c ON c.id_categoria = p.id_categoria;
GO

CREATE OR ALTER VIEW dbo.v_empresas_catalogo
AS
SELECT
    emp.id_empresa,
    emp.gln,
    emp.nome,
    emp.tipo_empresa,
    emp.pais,
    emp.cidade,
    lj.id_loja,
    lj.codigo_loja
FROM dbo.empresa  AS emp
LEFT JOIN dbo.loja AS lj ON lj.id_empresa = emp.id_empresa;
GO

-- Pesquisa pública de lotes por código ou EAN (App C — Consumidor e Administrador, RF09)
CREATE OR ALTER VIEW dbo.v_lotes_publico
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    p.codigo_ean,
    p.nome             AS nome_produto,
    c.nome             AS categoria,
    p.unidade,
    p.conservacao,
    p.temp_min,
    p.temp_max,
    emp.gln            AS gln_produtor,
    emp.nome           AS nome_produtor,
    l.pais_origem,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    l.estado,
    (SELECT COUNT(*) FROM dbo.bloco AS b WHERE b.id_lote = l.id_lote) AS total_blocos
FROM dbo.lote      AS l
JOIN dbo.produto   AS p   ON p.id_produto   = l.id_produto
JOIN dbo.categoria AS c   ON c.id_categoria = p.id_categoria
JOIN dbo.empresa   AS emp ON emp.id_empresa = l.id_empresa_produtor;
GO

-- Auditoria de validações (App C — exclusivo Administrador)
CREATE OR ALTER VIEW dbo.v_auditoria_validacoes
AS
SELECT
    av.id_validacao,
    av.data_hora,
    av.id_utilizador,
    u.username,
    u.nome        AS nome_utilizador,
    av.login_bd,
    av.id_lote,
    l.codigo_lote,
    av.ambito,
    av.resultado,
    av.num_blocos,
    av.id_bloco_falha,
    av.detalhe
FROM dbo.auditoria_validacao AS av
JOIN dbo.utilizador          AS u ON u.id_utilizador = av.id_utilizador
JOIN dbo.lote                AS l ON l.id_lote       = av.id_lote;
GO

-- Gestão de utilizadores (App C — exclusivo Administrador, nunca expõe password_hash/salt)
CREATE OR ALTER VIEW dbo.v_utilizadores_admin
AS
SELECT
    u.id_utilizador,
    u.username,
    u.nome,
    u.perfil,
    u.id_empresa,
    emp.nome       AS nome_empresa,
    emp.gln        AS gln_empresa,
    lj.codigo_loja,
    u.ativo,
    u.notificar_alertas_alta,
    u.data_criacao,
    u.ultimo_acesso
FROM dbo.utilizador   AS u
LEFT JOIN dbo.empresa AS emp ON emp.id_empresa = u.id_empresa
LEFT JOIN dbo.loja    AS lj  ON lj.id_empresa  = u.id_empresa;
GO

PRINT N'05_vistas.sql concluído: 6 vistas obrigatórias, vistas de estatísticas e vistas isoladas por perfil criadas.';
GO
