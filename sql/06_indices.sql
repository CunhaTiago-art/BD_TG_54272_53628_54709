/* ============================================================================
 * 06_indices.sql
 * Índices justificados pelas consultas mais frequentes (RNF05), 100% idempotentes.
 * SGBD: Microsoft SQL Server 2019+ (RastreabilidadeBD)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ----------------------------------------------------------------------------
 * 1. BOOKLEDGER — Encadeamento e validação por lote (Secção 6 / 7)
 * ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_bloco_lote_bloco' AND object_id = OBJECT_ID(N'dbo.bloco')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_bloco_lote_bloco
        ON dbo.bloco (id_lote ASC, id_bloco ASC)
        INCLUDE (id_evento, hash_anterior, hash_actual, valor_aleatorio, data_hora_registo);
END
GO

/* ----------------------------------------------------------------------------
 * 2. EVENTOS — Linha cronológica, pesquisa por empresa e deteção de quebras/atrasos
 * ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_evento_lote_data' AND object_id = OBJECT_ID(N'dbo.evento')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_evento_lote_data
        ON dbo.evento (id_lote ASC, data_hora ASC, id_evento ASC)
        INCLUDE (ordem_lote, tipo_evento, id_empresa, temperatura, localizacao);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_evento_empresa_lote' AND object_id = OBJECT_ID(N'dbo.evento')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_evento_empresa_lote
        ON dbo.evento (id_empresa ASC, id_lote ASC)
        INCLUDE (tipo_evento, data_hora);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_evento_corrigido' AND object_id = OBJECT_ID(N'dbo.evento')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_evento_corrigido
        ON dbo.evento (id_evento_corrigido ASC)
        WHERE id_evento_corrigido IS NOT NULL;
END
GO

/* ----------------------------------------------------------------------------
 * 3. LOTES — Consulta por produto, produtor, estado/validade e últimos lotes
 * ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_lote_estado_validade' AND object_id = OBJECT_ID(N'dbo.lote')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_lote_estado_validade
        ON dbo.lote (estado ASC, data_validade ASC)
        INCLUDE (codigo_lote, id_produto, id_empresa_produtor, quantidade_inicial);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_lote_produto' AND object_id = OBJECT_ID(N'dbo.lote')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_lote_produto
        ON dbo.lote (id_produto ASC)
        INCLUDE (codigo_lote, estado, data_producao, data_validade);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_lote_produtor_data' AND object_id = OBJECT_ID(N'dbo.lote')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_lote_produtor_data
        ON dbo.lote (id_empresa_produtor ASC, data_producao DESC)
        INCLUDE (codigo_lote, id_produto, pais_origem, estado, quantidade_inicial);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_lote_data_registo' AND object_id = OBJECT_ID(N'dbo.lote')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_lote_data_registo
        ON dbo.lote (data_registo DESC, id_lote DESC);
END
GO

/* ----------------------------------------------------------------------------
 * 4. ALERTAS E NOTIFICAÇÕES — Filtros por estado, prioridade, nível, tipo e loja
 * ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_alerta_estado_prio_nivel' AND object_id = OBJECT_ID(N'dbo.alerta')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_alerta_estado_prio_nivel
        ON dbo.alerta (estado ASC, prioridade ASC, nivel DESC, data_hora_geracao DESC)
        INCLUDE (id_lote, id_empresa, id_loja, tipo_alerta);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_alerta_tipo_alerta' AND object_id = OBJECT_ID(N'dbo.alerta')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_alerta_tipo_alerta
        ON dbo.alerta (tipo_alerta ASC, estado ASC, data_hora_geracao DESC)
        INCLUDE (id_lote, id_evento, nivel, prioridade);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_alerta_nivel' AND object_id = OBJECT_ID(N'dbo.alerta')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_alerta_nivel
        ON dbo.alerta (nivel DESC, estado ASC)
        INCLUDE (id_lote, id_empresa, id_loja, tipo_alerta, prioridade, data_hora_geracao);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_alerta_lote_tipo' AND object_id = OBJECT_ID(N'dbo.alerta')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_alerta_lote_tipo
        ON dbo.alerta (id_lote ASC, tipo_alerta ASC, estado ASC)
        INCLUDE (id_loja, id_empresa, nivel, prioridade);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_alerta_empresa_data' AND object_id = OBJECT_ID(N'dbo.alerta')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_alerta_empresa_data
        ON dbo.alerta (id_empresa ASC, data_hora_geracao DESC)
        INCLUDE (id_lote, tipo_alerta, prioridade, nivel, estado);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_notificacao_utilizador_lida' AND object_id = OBJECT_ID(N'dbo.notificacao')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_notificacao_utilizador_lida
        ON dbo.notificacao (id_utilizador ASC, lida ASC, data_hora_envio DESC)
        INCLUDE (id_alerta);
END
GO

/* ----------------------------------------------------------------------------
 * 5. LOJAS, VENDAS, DOCUMENTOS N:M, CERTIFICAÇÕES E AUDITORIA
 * ---------------------------------------------------------------------------- */
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_rececao_loja_loja' AND object_id = OBJECT_ID(N'dbo.rececao_loja')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_rececao_loja_loja
        ON dbo.rececao_loja (id_loja ASC)
        INCLUDE (id_evento, quantidade);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_venda_loja' AND object_id = OBJECT_ID(N'dbo.venda')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_venda_loja
        ON dbo.venda (id_loja ASC)
        INCLUDE (id_evento, quantidade, preco_unitario);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_ev_doc_documento' AND object_id = OBJECT_ID(N'dbo.evento_documento')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_ev_doc_documento
        ON dbo.evento_documento (id_documento ASC)
        INCLUDE (id_evento, data_associacao);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_certificacao_empresa_val' AND object_id = OBJECT_ID(N'dbo.certificacao')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_certificacao_empresa_val
        ON dbo.certificacao (id_empresa ASC, data_validade DESC);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_auditoria_lote_data' AND object_id = OBJECT_ID(N'dbo.auditoria_validacao')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_auditoria_lote_data
        ON dbo.auditoria_validacao (id_lote ASC, data_hora DESC, id_validacao DESC)
        INCLUDE (resultado, num_blocos, id_bloco_falha);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_hist_estado_lote_data' AND object_id = OBJECT_ID(N'dbo.historico_estado_lote')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_hist_estado_lote_data
        ON dbo.historico_estado_lote (id_lote ASC, data_hora DESC);
END
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'ix_erro_importacao_exec' AND object_id = OBJECT_ID(N'dbo.erro_importacao')
)
BEGIN
    CREATE NONCLUSTERED INDEX ix_erro_importacao_exec
        ON dbo.erro_importacao (id_execucao ASC, linha ASC);
END
GO

PRINT N'06_indices.sql concluído: 21 índices idempotentes verificados/criados.';
GO
