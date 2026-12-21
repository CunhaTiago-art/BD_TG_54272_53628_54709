/* ============================================================================
 * 02_funcoes.sql
 * Funções definidas pelo utilizador (UDFs) — BookLedger, Validação, Alertas e Sessão
 * SGBD: Microsoft SQL Server 2019+ (RastreabilidadeBD, colação UTF-8)
 *
 * Inclui:
 *   - dbo.fn_gs1_valido        : validação de dígito de controlo EAN-13 / GLN-13
 *   - dbo.fn_nipc_pt_valido    : validação de dígito de controlo NIPC português
 *   - dbo.fn_sessao_valida     : verificação HMAC-SHA256 do SESSION_CONTEXT + role SQL
 *   - dbo.fn_sessao_utilizador / fn_sessao_perfil / fn_sessao_empresa / fn_sessao_loja
 *   - dbo.fn_calcular_hash     : SHA-256 determinístico (ISO 126, VARCHAR UTF-8)
 *   - dbo.fn_detalhe_cadeia    : análise bloco a bloco a partir de evento LEFT JOIN bloco
 *   - dbo.fn_validar_lote      : resumo da cadeia (SemBlocos, EventoNaoSelado,
 *                                EncadeamentoQuebrado, CadeiaComprometida, Valida)
 *   - dbo.fn_classificar_alerta: prioridade e nível (1..4) segundo a Secção 11 e Tabela 6
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * 1. VALIDAÇÃO DE CÓDIGOS OFICIAIS (GS1-13 e NIPC PT)
 * ============================================================================ */

CREATE OR ALTER FUNCTION dbo.fn_gs1_valido (
    @codigo VARCHAR(20)
)
RETURNS BIT
AS
BEGIN
    IF @codigo IS NULL OR LEN(@codigo) <> 13
        RETURN 0;

    IF @codigo COLLATE Latin1_General_BIN2 NOT LIKE '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
        RETURN 0;

    DECLARE @soma INT =
          CAST(SUBSTRING(@codigo, 1, 1)  AS INT)
        + CAST(SUBSTRING(@codigo, 2, 1)  AS INT) * 3
        + CAST(SUBSTRING(@codigo, 3, 1)  AS INT)
        + CAST(SUBSTRING(@codigo, 4, 1)  AS INT) * 3
        + CAST(SUBSTRING(@codigo, 5, 1)  AS INT)
        + CAST(SUBSTRING(@codigo, 6, 1)  AS INT) * 3
        + CAST(SUBSTRING(@codigo, 7, 1)  AS INT)
        + CAST(SUBSTRING(@codigo, 8, 1)  AS INT) * 3
        + CAST(SUBSTRING(@codigo, 9, 1)  AS INT)
        + CAST(SUBSTRING(@codigo, 10, 1) AS INT) * 3
        + CAST(SUBSTRING(@codigo, 11, 1) AS INT)
        + CAST(SUBSTRING(@codigo, 12, 1) AS INT) * 3;

    DECLARE @digito INT = (10 - (@soma % 10)) % 10;
    RETURN CASE WHEN @digito = CAST(SUBSTRING(@codigo, 13, 1) AS INT) THEN 1 ELSE 0 END;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_nipc_pt_valido (
    @nipc VARCHAR(20)
)
RETURNS BIT
AS
BEGIN
    IF @nipc IS NULL OR LEN(@nipc) <> 9
        RETURN 0;

    IF @nipc COLLATE Latin1_General_BIN2 NOT LIKE '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
        RETURN 0;

    DECLARE @soma INT =
          CAST(SUBSTRING(@nipc, 1, 1) AS INT) * 9
        + CAST(SUBSTRING(@nipc, 2, 1) AS INT) * 8
        + CAST(SUBSTRING(@nipc, 3, 1) AS INT) * 7
        + CAST(SUBSTRING(@nipc, 4, 1) AS INT) * 6
        + CAST(SUBSTRING(@nipc, 5, 1) AS INT) * 5
        + CAST(SUBSTRING(@nipc, 6, 1) AS INT) * 4
        + CAST(SUBSTRING(@nipc, 7, 1) AS INT) * 3
        + CAST(SUBSTRING(@nipc, 8, 1) AS INT) * 2;

    DECLARE @resto INT = 11 - (@soma % 11);
    DECLARE @digito INT = CASE WHEN @resto >= 10 THEN 0 ELSE @resto END;

    RETURN CASE WHEN @digito = CAST(SUBSTRING(@nipc, 9, 1) AS INT) THEN 1 ELSE 0 END;
END;
GO

/* ============================================================================
 * 2. FUNÇÕES DE VERIFICAÇÃO DA SESSÃO ASSINADA (SESSION_CONTEXT + HMAC + ROLE)
 * ============================================================================ */

CREATE OR ALTER FUNCTION dbo.fn_sessao_valida ()
RETURNS BIT
AS
BEGIN
    DECLARE @id_user INT          = TRY_CAST(SESSION_CONTEXT(N'id_utilizador') AS INT);
    DECLARE @perfil  VARCHAR(20)  = TRY_CAST(SESSION_CONTEXT(N'perfil') AS VARCHAR(20));
    DECLARE @id_emp  INT          = TRY_CAST(SESSION_CONTEXT(N'id_empresa') AS INT);
    DECLARE @id_loja INT          = TRY_CAST(SESSION_CONTEXT(N'id_loja') AS INT);
    DECLARE @sig     VARBINARY(32)= TRY_CAST(SESSION_CONTEXT(N'sessao_sig') AS VARBINARY(32));

    IF @id_user IS NULL OR @perfil IS NULL OR @sig IS NULL
        RETURN 0;

    -- Verifica que o perfil autenticado é compatível com a role SQL da ligação
    IF ISNULL(IS_ROLEMEMBER('db_owner'), 0) <> 1
    BEGIN
        IF @perfil = 'Administrador' AND ISNULL(IS_ROLEMEMBER('rl_admin'), 0) <> 1 RETURN 0;
        IF @perfil = 'Operador'      AND ISNULL(IS_ROLEMEMBER('rl_operador'), 0) <> 1 RETURN 0;
        IF @perfil = 'GestorLoja'    AND ISNULL(IS_ROLEMEMBER('rl_gestor_loja'), 0) <> 1 RETURN 0;
        IF @perfil = 'Consumidor'    AND ISNULL(IS_ROLEMEMBER('rl_consumidor'), 0) <> 1 RETURN 0;
        IF @perfil NOT IN ('Administrador', 'Operador', 'GestorLoja', 'Consumidor') RETURN 0;
    END

    DECLARE @chave VARBINARY(32);
    SELECT @chave = chave FROM dbo.segredo_sessao WHERE id_segredo = 1;
    IF @chave IS NULL
        RETURN 0;

    DECLARE @texto VARCHAR(200) =
          CAST(@id_user AS VARCHAR(20)) + '|'
        + @perfil + '|'
        + ISNULL(CAST(@id_emp AS VARCHAR(20)), '') + '|'
        + ISNULL(CAST(@id_loja AS VARCHAR(20)), '') + '|'
        + CAST(@@SPID AS VARCHAR(20));

    DECLARE @esperada VARBINARY(32) = HASHBYTES('SHA2_256', @chave + CAST(@texto AS VARBINARY(200)));

    RETURN CASE WHEN @sig = @esperada THEN 1 ELSE 0 END;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_sessao_utilizador ()
RETURNS INT
AS
BEGIN
    IF dbo.fn_sessao_valida() <> 1
        RETURN NULL;
    RETURN TRY_CAST(SESSION_CONTEXT(N'id_utilizador') AS INT);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_sessao_perfil ()
RETURNS VARCHAR(20)
AS
BEGIN
    IF dbo.fn_sessao_valida() <> 1
        RETURN NULL;
    RETURN TRY_CAST(SESSION_CONTEXT(N'perfil') AS VARCHAR(20));
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_sessao_empresa ()
RETURNS INT
AS
BEGIN
    IF dbo.fn_sessao_valida() <> 1
        RETURN NULL;
    RETURN TRY_CAST(SESSION_CONTEXT(N'id_empresa') AS INT);
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_sessao_loja ()
RETURNS INT
AS
BEGIN
    IF dbo.fn_sessao_valida() <> 1
        RETURN NULL;
    RETURN TRY_CAST(SESSION_CONTEXT(N'id_loja') AS INT);
END;
GO

/* ============================================================================
 * 3. BOOKLEDGER — CÁLCULO DETERMINÍSTICO DO HASH SHA-256
 *    Fórmula oficial (Secção 6 / 7.1):
 *    SHA-256( id_lote | id_evento | tipo_evento | id_empresa | localizacao |
 *             data_hora | temperatura | hash_anterior | valor_aleatorio )
 *    - Codificação fixa: VARCHAR(MAX) sob colação UTF-8 da BD
 *    - Data/hora fixa  : ISO 126 (YYYY-MM-DDTHH:MM:SS)
 *    - Temperatura fixa: DECIMAL(6,2) com -0.00 normalizado para 0.00, ou 'NULL'
 *    - Resultado       : CHAR(64) hexadecimal em MAIÚSCULAS
 * ============================================================================ */

CREATE OR ALTER FUNCTION dbo.fn_calcular_hash (
    @id_lote         INT,
    @id_evento       INT,
    @tipo_evento     VARCHAR(20),
    @id_empresa      INT,
    @localizacao     VARCHAR(200),
    @data_hora       DATETIME2(0),
    @temperatura     DECIMAL(6,2),
    @hash_anterior   CHAR(64),
    @valor_aleatorio BIGINT
)
RETURNS CHAR(64)
AS
BEGIN
    DECLARE @temp_str VARCHAR(20) =
        CASE
            WHEN @temperatura IS NULL THEN 'NULL'
            WHEN @temperatura = 0     THEN '0.00'
            ELSE CONVERT(VARCHAR(20), CAST(@temperatura AS DECIMAL(6,2)))
        END;

    DECLARE @payload VARCHAR(MAX) =
          ISNULL(CAST(@id_lote AS VARCHAR(20)), '') + '|'
        + ISNULL(CAST(@id_evento AS VARCHAR(20)), '') + '|'
        + ISNULL(@tipo_evento, '') + '|'
        + ISNULL(CAST(@id_empresa AS VARCHAR(20)), '') + '|'
        + ISNULL(@localizacao, '') + '|'
        + ISNULL(CONVERT(VARCHAR(19), @data_hora, 126), '') + '|'
        + @temp_str + '|'
        + UPPER(ISNULL(@hash_anterior, '')) + '|'
        + ISNULL(CAST(@valor_aleatorio AS VARCHAR(30)), '');

    RETURN CONVERT(CHAR(64), HASHBYTES('SHA2_256', @payload COLLATE Latin1_General_100_CI_AS_SC_UTF8), 2);
END;
GO

/* ============================================================================
 * 4. BOOKLEDGER — ANÁLISE DETALHADA E VALIDAÇÃO DA CADEIA DE UM LOTE
 *    Parte sempre de dbo.evento LEFT JOIN dbo.bloco para detetar:
 *      - SemBlocos           : lote inexistente ou sem eventos/blocos
 *      - EventoNaoSelado     : evento sem bloco correspondente (ex.: último bloco apagado)
 *      - EncadeamentoQuebrado: hash_anterior <> hash_actual do bloco anterior (ou 64 zeros)
 *      - CadeiaComprometida  : hash recalculado <> hash_actual guardado no bloco
 *      - Valida              : todos os eventos selados e hashes íntegros
 * ============================================================================ */

CREATE OR ALTER FUNCTION dbo.fn_detalhe_cadeia (
    @id_lote INT
)
RETURNS TABLE
AS
RETURN
(
    WITH base AS (
        SELECT
            e.id_lote,
            e.id_evento,
            e.ordem_lote,
            e.tipo_evento,
            e.data_hora,
            e.id_empresa,
            e.localizacao,
            e.temperatura,
            b.id_bloco,
            b.hash_anterior,
            b.hash_actual,
            b.valor_aleatorio,
            b.data_hora_registo,
            ROW_NUMBER() OVER (
                ORDER BY
                    CASE WHEN b.id_bloco IS NULL THEN 1 ELSE 0 END ASC,
                    b.id_bloco ASC,
                    e.ordem_lote ASC,
                    e.id_evento ASC
            ) AS ordem_cadeia,
            CASE
                WHEN b.id_bloco IS NULL THEN NULL
                ELSE LAG(b.hash_actual, 1, REPLICATE('0', 64)) OVER (
                    ORDER BY
                        CASE WHEN b.id_bloco IS NULL THEN 1 ELSE 0 END ASC,
                        b.id_bloco ASC,
                        e.ordem_lote ASC,
                        e.id_evento ASC
                )
            END AS hash_anterior_esperado,
            CASE
                WHEN b.id_bloco IS NULL THEN NULL
                ELSE dbo.fn_calcular_hash(
                    e.id_lote,
                    e.id_evento,
                    e.tipo_evento,
                    e.id_empresa,
                    e.localizacao,
                    e.data_hora,
                    e.temperatura,
                    b.hash_anterior,
                    b.valor_aleatorio
                )
            END AS hash_recalculado
        FROM dbo.evento AS e
        LEFT JOIN dbo.bloco AS b
               ON b.id_evento = e.id_evento
              AND b.id_lote   = e.id_lote
        WHERE e.id_lote = @id_lote
    )
    SELECT
        ordem_cadeia,
        id_lote,
        id_evento,
        ordem_lote,
        tipo_evento,
        data_hora,
        id_empresa,
        localizacao,
        temperatura,
        id_bloco,
        hash_anterior,
        hash_anterior_esperado,
        hash_actual,
        hash_recalculado,
        valor_aleatorio,
        data_hora_registo,
        CASE
            WHEN id_bloco IS NULL
                THEN 'EventoNaoSelado'
            WHEN hash_anterior COLLATE Latin1_General_BIN2 <> hash_anterior_esperado COLLATE Latin1_General_BIN2
                THEN 'EncadeamentoQuebrado'
            WHEN hash_actual COLLATE Latin1_General_BIN2 <> hash_recalculado COLLATE Latin1_General_BIN2
                THEN 'CadeiaComprometida'
            ELSE 'Valida'
        END AS estado_bloco
    FROM base
);
GO

CREATE OR ALTER FUNCTION dbo.fn_validar_lote (
    @id_lote INT
)
RETURNS @res TABLE (
    id_lote         INT          NULL,
    resultado       VARCHAR(25)  NOT NULL,
    num_eventos     INT          NOT NULL,
    num_blocos      INT          NOT NULL,
    id_bloco_falha  INT          NULL,
    id_evento_falha INT          NULL,
    detalhe         VARCHAR(400) NOT NULL
)
AS
BEGIN
    IF @id_lote IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.lote WHERE id_lote = @id_lote)
    BEGIN
        INSERT INTO @res (id_lote, resultado, num_eventos, num_blocos, id_bloco_falha, id_evento_falha, detalhe)
        VALUES (@id_lote, 'SemBlocos', 0, 0, NULL, NULL, 'Lote inexistente ou identificador nulo.');
        RETURN;
    END

    DECLARE @num_eventos INT = 0;
    DECLARE @num_blocos  INT = 0;

    SELECT
        @num_eventos = COUNT(*),
        @num_blocos  = COUNT(id_bloco)
    FROM dbo.fn_detalhe_cadeia(@id_lote);

    -- Deteta blocos órfãos improváveis (defesa adicional) ou lote vazio
    IF @num_eventos = 0 AND @num_blocos = 0
    BEGIN
        INSERT INTO @res (id_lote, resultado, num_eventos, num_blocos, id_bloco_falha, id_evento_falha, detalhe)
        VALUES (@id_lote, 'SemBlocos', 0, 0, NULL, NULL, 'Lote sem eventos nem blocos registados no BookLedger.');
        RETURN;
    END

    DECLARE @falha_estado    VARCHAR(25);
    DECLARE @falha_id_bloco  INT;
    DECLARE @falha_id_evento INT;
    DECLARE @falha_ordem     INT;

    SELECT TOP (1)
        @falha_estado    = estado_bloco,
        @falha_id_bloco  = id_bloco,
        @falha_id_evento = id_evento,
        @falha_ordem     = ordem_lote
    FROM dbo.fn_detalhe_cadeia(@id_lote)
    WHERE estado_bloco <> 'Valida'
    ORDER BY ordem_cadeia ASC;

    IF @falha_estado IS NOT NULL
    BEGIN
        DECLARE @msg VARCHAR(400) =
            CASE @falha_estado
                WHEN 'EventoNaoSelado'
                    THEN CONCAT('Evento #', @falha_id_evento, ' (ordem ', @falha_ordem, ') não possui bloco selado no BookLedger.')
                WHEN 'EncadeamentoQuebrado'
                    THEN CONCAT('Encadeamento quebrado no bloco #', @falha_id_bloco, ' (evento #', @falha_id_evento, ', ordem ', @falha_ordem, '): hash_anterior divergente.')
                WHEN 'CadeiaComprometida'
                    THEN CONCAT('Cadeia comprometida no bloco #', @falha_id_bloco, ' (evento #', @falha_id_evento, ', ordem ', @falha_ordem, '): hash recalculado não coincide com hash_actual.')
                ELSE 'Falha de integridade detetada na cadeia.'
            END;

        INSERT INTO @res (id_lote, resultado, num_eventos, num_blocos, id_bloco_falha, id_evento_falha, detalhe)
        VALUES (@id_lote, @falha_estado, @num_eventos, @num_blocos, @falha_id_bloco, @falha_id_evento, @msg);
        RETURN;
    END

    INSERT INTO @res (id_lote, resultado, num_eventos, num_blocos, id_bloco_falha, id_evento_falha, detalhe)
    VALUES (
        @id_lote,
        'Valida',
        @num_eventos,
        @num_blocos,
        NULL,
        NULL,
        CONCAT('Cadeia íntegra: ', @num_blocos, ' bloco(s) selado(s) e validado(s) sem divergências.')
    );
    RETURN;
END;
GO

/* ============================================================================
 * 5. CLASSIFICAÇÃO DE ALERTAS (SECÇÃO 11 E TABELA 6 DO ENUNCIADO)
 *    @valor_metrica  : desvio de temperatura (°C) para QuebraFrio;
 *                      dias até validade para Validade;
 *                      contagem mensal para FornecedorAlertas;
 *                      rácio de duração para TransitoLongo.
 *    @duracao_minutos: duração em minutos para QuebraFrio ou Atraso.
 * ============================================================================ */

CREATE OR ALTER FUNCTION dbo.fn_classificar_alerta (
    @tipo_alerta     VARCHAR(30),
    @valor_metrica   DECIMAL(12,2) = NULL,
    @duracao_minutos INT           = NULL
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        c.prioridade,
        c.nivel,
        CASE c.nivel
            WHEN 1 THEN 'Conforme'
            WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
            WHEN 3 THEN 'Grave'
            WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
            ELSE CAST(N'Atenção' AS VARCHAR(20))
        END AS designacao
    FROM (
        SELECT
            CASE
                WHEN @tipo_alerta IN ('QuebraFrio', 'Recolha', 'VendaLoteRecolhido', 'CadeiaComprometida', 'EncadeamentoQuebrado')
                    THEN 'Alta'
                WHEN @tipo_alerta = 'Atraso' AND ISNULL(@duracao_minutos, 0) > 1440
                    THEN 'Media'
                WHEN @tipo_alerta = 'Validade' AND ISNULL(@valor_metrica, 999) < 7
                    THEN 'Media'
                ELSE 'Baixa'
            END AS prioridade,
            CAST(
                CASE
                    WHEN @tipo_alerta IN ('Recolha', 'VendaLoteRecolhido', 'CadeiaComprometida', 'EncadeamentoQuebrado')
                        THEN 4
                    WHEN @tipo_alerta = 'QuebraFrio'
                        THEN CASE
                                 WHEN ISNULL(@valor_metrica, 0) >= 4.00 OR ISNULL(@duracao_minutos, 0) >= 120
                                     THEN 4
                                 ELSE 3
                             END
                    WHEN @tipo_alerta = 'Atraso'
                        THEN CASE
                                 WHEN ISNULL(@duracao_minutos, 0) > 1440 THEN 3
                                 ELSE 2
                             END
                    WHEN @tipo_alerta = 'Validade'
                        THEN CASE
                                 WHEN @valor_metrica IS NOT NULL AND @valor_metrica < 0  THEN 3
                                 WHEN @valor_metrica IS NOT NULL AND @valor_metrica < 30 THEN 2
                                 ELSE 1
                             END
                    WHEN @tipo_alerta IN ('FornecedorAlertas', 'TransitoLongo')
                        THEN 2
                    ELSE 2
                END
            AS TINYINT) AS nivel
    ) AS c
);
GO

PRINT N'02_funcoes.sql concluído: funções GS1/NIPC, sessão assinada, BookLedger SHA-256, validação e classificação criadas.';
GO
