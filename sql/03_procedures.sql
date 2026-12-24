/* ============================================================================
 * 03_procedures.sql
 * Stored Procedures transacionais, segurança de sessão, BookLedger, vendas,
 * alertas periódicos, auditoria e importação de ficheiros CSV oficiais.
 * SGBD: Microsoft SQL Server 2019+ (RastreabilidadeBD, colação UTF-8)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * 1. AUTENTICAÇÃO E SESSÃO ASSINADA (RNF03)
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_obter_parametros_auth
    @username VARCHAR(40)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @salt      CHAR(32);
    DECLARE @iteracoes INT;
    DECLARE @perfil    VARCHAR(20);

    SELECT
        @salt      = password_salt,
        @iteracoes = iteracoes,
        @perfil    = perfil
    FROM dbo.utilizador
    WHERE username = LTRIM(RTRIM(@username))
      AND ativo = 1;

    IF @perfil IS NULL
        RETURN;

    -- Impede enumeração/autenticação por role SQL incompatível com o perfil
    IF ISNULL(IS_ROLEMEMBER('db_owner'), 0) <> 1
    BEGIN
        IF (@perfil = 'Administrador' AND ISNULL(IS_ROLEMEMBER('rl_admin'), 0) <> 1)
        OR (@perfil = 'Operador'      AND ISNULL(IS_ROLEMEMBER('rl_operador'), 0) <> 1)
        OR (@perfil = 'GestorLoja'    AND ISNULL(IS_ROLEMEMBER('rl_gestor_loja'), 0) <> 1)
        OR (@perfil = 'Consumidor'    AND ISNULL(IS_ROLEMEMBER('rl_consumidor'), 0) <> 1)
        BEGIN
            RETURN;
        END
    END

    SELECT
        @salt      AS password_salt,
        @iteracoes AS iteracoes,
        @perfil    AS perfil;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_autenticar
    @username      VARCHAR(40),
    @password_hash CHAR(64)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @id_utilizador          INT;
    DECLARE @nome                   VARCHAR(100);
    DECLARE @hash_bd                CHAR(64);
    DECLARE @perfil                 VARCHAR(20);
    DECLARE @id_empresa             INT;
    DECLARE @notificar_alertas_alta BIT;

    SELECT
        @id_utilizador          = u.id_utilizador,
        @nome                   = u.nome,
        @hash_bd                = u.password_hash,
        @perfil                 = u.perfil,
        @id_empresa             = u.id_empresa,
        @notificar_alertas_alta = u.notificar_alertas_alta
    FROM dbo.utilizador AS u
    WHERE u.username = LTRIM(RTRIM(@username))
      AND u.ativo = 1;

    IF @id_utilizador IS NULL
    BEGIN
        RAISERROR(N'Credenciais inválidas ou utilizador inativo.', 16, 1);
        RETURN;
    END

    -- Validação obrigatória de IS_ROLEMEMBER contra o perfil do utilizador (bloqueia escalação de privilégios)
    IF ISNULL(IS_ROLEMEMBER('db_owner'), 0) <> 1
    BEGIN
        IF (@perfil = 'Administrador' AND ISNULL(IS_ROLEMEMBER('rl_admin'), 0) <> 1)
        OR (@perfil = 'Operador'      AND ISNULL(IS_ROLEMEMBER('rl_operador'), 0) <> 1)
        OR (@perfil = 'GestorLoja'    AND ISNULL(IS_ROLEMEMBER('rl_gestor_loja'), 0) <> 1)
        OR (@perfil = 'Consumidor'    AND ISNULL(IS_ROLEMEMBER('rl_consumidor'), 0) <> 1)
        BEGIN
            RAISERROR(N'Acesso recusado: o perfil "%s" não corresponde à função (role) da ligação à base de dados.', 16, 1, @perfil);
            RETURN;
        END
    END

    IF @password_hash IS NULL
       OR UPPER(@password_hash) COLLATE Latin1_General_BIN2 <> @hash_bd COLLATE Latin1_General_BIN2
    BEGIN
        RAISERROR(N'Credenciais inválidas ou utilizador inativo.', 16, 1);
        RETURN;
    END

    DECLARE @id_loja      INT          = NULL;
    DECLARE @codigo_loja  VARCHAR(10)  = NULL;
    DECLARE @nome_empresa VARCHAR(120) = NULL;
    DECLARE @gln_empresa  CHAR(13)     = NULL;
    DECLARE @tipo_empresa VARCHAR(20)  = NULL;

    IF @id_empresa IS NOT NULL
    BEGIN
        SELECT
            @nome_empresa = e.nome,
            @gln_empresa  = e.gln,
            @tipo_empresa = e.tipo_empresa
        FROM dbo.empresa AS e
        WHERE e.id_empresa = @id_empresa;

        IF @perfil = 'GestorLoja'
        BEGIN
            SELECT
                @id_loja     = l.id_loja,
                @codigo_loja = l.codigo_loja
            FROM dbo.loja AS l
            WHERE l.id_empresa = @id_empresa;

            IF @id_loja IS NULL
            BEGIN
                RAISERROR(N'Configuração inválida: utilizador GestorLoja sem loja associada.', 16, 1);
                RETURN;
            END
        END
    END

    DECLARE @chave VARBINARY(32);
    SELECT @chave = chave FROM dbo.segredo_sessao WHERE id_segredo = 1;

    DECLARE @texto VARCHAR(200) =
          CAST(@id_utilizador AS VARCHAR(20)) + '|'
        + @perfil + '|'
        + ISNULL(CAST(@id_empresa AS VARCHAR(20)), '') + '|'
        + ISNULL(CAST(@id_loja AS VARCHAR(20)), '') + '|'
        + CAST(@@SPID AS VARCHAR(20));

    DECLARE @sig VARBINARY(32) = HASHBYTES('SHA2_256', @chave + CAST(@texto AS VARBINARY(200)));

    EXEC sys.sp_set_session_context @key = N'id_utilizador', @value = @id_utilizador;
    EXEC sys.sp_set_session_context @key = N'perfil',        @value = @perfil;
    EXEC sys.sp_set_session_context @key = N'id_empresa',    @value = @id_empresa;
    EXEC sys.sp_set_session_context @key = N'id_loja',       @value = @id_loja;
    EXEC sys.sp_set_session_context @key = N'sessao_sig',    @value = @sig;

    UPDATE dbo.utilizador
    SET ultimo_acesso = SYSDATETIME()
    WHERE id_utilizador = @id_utilizador;

    SELECT
        @id_utilizador          AS id_utilizador,
        LTRIM(RTRIM(@username)) AS username,
        @nome                   AS nome,
        @perfil                 AS perfil,
        @id_empresa             AS id_empresa,
        @nome_empresa           AS nome_empresa,
        @gln_empresa            AS gln_empresa,
        @tipo_empresa           AS tipo_empresa,
        @id_loja                AS id_loja,
        @codigo_loja            AS codigo_loja,
        @notificar_alertas_alta AS notificar_alertas_alta;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_terminar_sessao
AS
BEGIN
    SET NOCOUNT ON;
    EXEC sys.sp_set_session_context @key = N'id_utilizador', @value = NULL;
    EXEC sys.sp_set_session_context @key = N'perfil',        @value = NULL;
    EXEC sys.sp_set_session_context @key = N'id_empresa',    @value = NULL;
    EXEC sys.sp_set_session_context @key = N'id_loja',       @value = NULL;
    EXEC sys.sp_set_session_context @key = N'sessao_sig',    @value = NULL;
END;
GO

/* ============================================================================
 * 2. GESTÃO DE LOTES (RF02)
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_criar_lote
    @codigo_lote         VARCHAR(30),
    @id_produto          INT,
    @data_producao       DATE,
    @data_validade       DATE,
    @quantidade_inicial  DECIMAL(12,3),
    @pais_origem         CHAR(2),
    @id_empresa_produtor INT = NULL,
    @id_lote_criado      INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user  INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil   VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_emp INT         = dbo.fn_sessao_empresa();
    DECLARE @is_dbo   BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada. Efetue autenticação antes de criar um lote.', 16, 1);
        RETURN;
    END

    IF @is_dbo = 0 AND @perfil NOT IN ('Operador', 'Administrador')
    BEGIN
        RAISERROR(N'Sem permissão para criar lotes com o perfil atual.', 16, 1);
        RETURN;
    END

    IF @perfil = 'Operador'
    BEGIN
        IF @id_empresa_produtor IS NOT NULL AND @id_empresa_produtor <> @sess_emp
        BEGIN
            RAISERROR(N'Um operador só pode criar lotes em nome da sua própria empresa.', 16, 1);
            RETURN;
        END
        SET @id_empresa_produtor = @sess_emp;
    END

    IF @id_empresa_produtor IS NULL
    BEGIN
        RAISERROR(N'A empresa produtora é obrigatória.', 16, 1);
        RETURN;
    END

    SET @codigo_lote = UPPER(LTRIM(RTRIM(@codigo_lote)));
    SET @pais_origem = UPPER(LTRIM(RTRIM(@pais_origem)));

    IF LEN(@codigo_lote) < 3
    BEGIN
        RAISERROR(N'O código do lote deve ter pelo menos 3 caracteres.', 16, 1);
        RETURN;
    END

    IF @pais_origem COLLATE Latin1_General_BIN2 NOT LIKE '[A-Z][A-Z]'
    BEGIN
        RAISERROR(N'O país de origem deve ser um código ISO de 2 letras maiúsculas (ex.: PT, NO, ES).', 16, 1);
        RETURN;
    END

    IF @quantidade_inicial IS NULL OR @quantidade_inicial <= 0
    BEGIN
        RAISERROR(N'A quantidade inicial do lote deve ser superior a zero.', 16, 1);
        RETURN;
    END

    IF @data_producao IS NULL OR @data_validade IS NULL OR @data_validade < @data_producao
    BEGIN
        RAISERROR(N'A data de validade deve ser igual ou posterior à data de produção.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.produto WHERE id_produto = @id_produto)
    BEGIN
        RAISERROR(N'Produto inexistente (id_produto = %d).', 16, 1, @id_produto);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.empresa WHERE id_empresa = @id_empresa_produtor)
    BEGIN
        RAISERROR(N'Empresa produtora inexistente (id_empresa = %d).', 16, 1, @id_empresa_produtor);
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.lote WHERE codigo_lote = @codigo_lote)
    BEGIN
        RAISERROR(N'Já existe um lote com o código "%s".', 16, 1, @codigo_lote);
        RETURN;
    END

    IF @id_user IS NULL AND @is_dbo = 1
    BEGIN
        SELECT TOP (1) @id_user = id_utilizador
        FROM dbo.utilizador
        WHERE perfil = 'Administrador' AND ativo = 1
        ORDER BY id_utilizador ASC;
    END

    BEGIN TRAN;
        EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = @id_user;
        EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = N'Criação inicial do lote';

        INSERT INTO dbo.lote (
            codigo_lote, id_produto, id_empresa_produtor,
            data_producao, data_validade, quantidade_inicial,
            pais_origem, estado, id_utilizador_registo
        )
        VALUES (
            @codigo_lote, @id_produto, @id_empresa_produtor,
            @data_producao, @data_validade, @quantidade_inicial,
            @pais_origem, 'Disponivel', @id_user
        );

        SET @id_lote_criado = CAST(SCOPE_IDENTITY() AS INT);

        EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = NULL;
        EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = NULL;
    COMMIT TRAN;

    SELECT
        @id_lote_criado AS id_lote,
        @codigo_lote    AS codigo_lote;
END;
GO

/* ============================================================================
 * 3. REGISTO ATÓMICO DE EVENTOS E SELAGEM NO BOOKLEDGER (RF03, RF04, RNF04)
 *    - Transação única evento + bloco (+ documento N:M / rececao_loja / Recolha)
 *    - Bloqueio exclusivo por lote via sp_getapplock com verificação @r < 0
 *    - Permite Recolha a Produtor, Transformador, Distribuidor, Loja e Admin
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_registar_evento
    @id_lote              INT,
    @tipo_evento          VARCHAR(20),
    @data_hora            DATETIME2(0),
    @localizacao          VARCHAR(200),
    @latitude             DECIMAL(9,6)  = NULL,
    @longitude            DECIMAL(9,6)  = NULL,
    @temperatura          DECIMAL(6,2)  = NULL,
    @origem               VARCHAR(150)  = NULL,
    @destino              VARCHAR(150)  = NULL,
    @id_evento_corrigido  INT           = NULL,
    @motivo_correcao      VARCHAR(300)  = NULL,
    @observacoes          VARCHAR(300)  = NULL,
    @id_empresa           INT           = NULL,
    @ordem_lote           INT           = NULL,
    @tipo_documento       VARCHAR(30)   = NULL,
    @referencia_documento VARCHAR(80)   = NULL,
    @criar_rececao_auto   BIT           = 1,
    @emitir_resultado     BIT           = 1,
    @id_evento_criado     INT           = NULL OUTPUT,
    @id_bloco_criado      INT           = NULL OUTPUT,
    @hash_criado          CHAR(64)      = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user  INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil   VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_emp INT         = dbo.fn_sessao_empresa();
    DECLARE @is_dbo   BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada. Efetue autenticação antes de registar eventos.', 16, 1);
        RETURN;
    END

    IF @perfil = 'Consumidor'
    BEGIN
        RAISERROR(N'O perfil Consumidor tem acesso apenas de leitura.', 16, 1);
        RETURN;
    END

    -- Isolamento de empresa para Operador e GestorLoja
    IF @perfil IN ('Operador', 'GestorLoja')
    BEGIN
        IF @id_empresa IS NOT NULL AND @id_empresa <> @sess_emp
        BEGIN
            RAISERROR(N'Só pode registar eventos em nome da sua própria empresa/loja.', 16, 1);
            RETURN;
        END
        SET @id_empresa = @sess_emp;
    END

    IF @perfil = 'Operador' AND @tipo_evento = 'Venda'
    BEGIN
        RAISERROR(N'O perfil Operador não pode registar vendas (operação exclusiva de Gestor de Loja).', 16, 1);
        RETURN;
    END

    IF @id_empresa IS NULL
    BEGIN
        RAISERROR(N'A empresa responsável pelo evento é obrigatória.', 16, 1);
        RETURN;
    END

    IF @id_user IS NULL AND @is_dbo = 1
    BEGIN
        SELECT TOP (1) @id_user = id_utilizador
        FROM dbo.utilizador
        WHERE perfil = 'Administrador' AND ativo = 1
        ORDER BY id_utilizador ASC;

        IF @id_user IS NULL
        BEGIN
            RAISERROR(N'Não existe nenhum utilizador Administrador ativo para registar o evento.', 16, 1);
            RETURN;
        END
    END

    -- Normalização de campos opcionais
    SET @tipo_evento          = LTRIM(RTRIM(@tipo_evento));
    SET @localizacao          = LTRIM(RTRIM(@localizacao));
    SET @origem               = NULLIF(LTRIM(RTRIM(@origem)), '');
    SET @destino              = NULLIF(LTRIM(RTRIM(@destino)), '');
    SET @motivo_correcao      = NULLIF(LTRIM(RTRIM(@motivo_correcao)), '');
    SET @observacoes          = NULLIF(LTRIM(RTRIM(@observacoes)), '');
    SET @tipo_documento       = NULLIF(LTRIM(RTRIM(@tipo_documento)), '');
    SET @referencia_documento = NULLIF(LTRIM(RTRIM(@referencia_documento)), '');

    IF @tipo_evento NOT IN (
        'Captura', 'Producao', 'Transformacao', 'Transporte', 'Recepcao',
        'Armazenamento', 'Embalamento', 'Expedicao', 'Venda', 'Recolha', 'Correcao'
    )
    BEGIN
        RAISERROR(N'Tipo de evento inválido: "%s".', 16, 1, @tipo_evento);
        RETURN;
    END

    IF @localizacao IS NULL OR LEN(@localizacao) = 0
    BEGIN
        RAISERROR(N'A localização do evento é obrigatória.', 16, 1);
        RETURN;
    END

    IF @data_hora IS NULL
    BEGIN
        RAISERROR(N'A data e hora do evento são obrigatórias.', 16, 1);
        RETURN;
    END

    IF (@latitude IS NULL AND @longitude IS NOT NULL) OR (@latitude IS NOT NULL AND @longitude IS NULL)
    BEGIN
        RAISERROR(N'Latitude e longitude devem ser indicadas em conjunto ou deixadas ambas em branco.', 16, 1);
        RETURN;
    END

    IF @latitude IS NOT NULL AND (@latitude < -90.000000 OR @latitude > 90.000000)
    BEGIN
        RAISERROR(N'Latitude fora do intervalo válido [-90, 90].', 16, 1);
        RETURN;
    END

    IF @longitude IS NOT NULL AND (@longitude < -180.000000 OR @longitude > 180.000000)
    BEGIN
        RAISERROR(N'Longitude fora do intervalo válido [-180, 180].', 16, 1);
        RETURN;
    END

    IF @temperatura IS NOT NULL AND (@temperatura < -60.00 OR @temperatura > 60.00)
    BEGIN
        RAISERROR(N'Temperatura fora do intervalo admissível [-60, 60] °C.', 16, 1);
        RETURN;
    END

    IF @tipo_evento <> 'Transporte' AND (@origem IS NOT NULL OR @destino IS NOT NULL)
    BEGIN
        RAISERROR(N'Os campos origem e destino apenas são permitidos em eventos de Transporte.', 16, 1);
        RETURN;
    END

    IF @tipo_evento = 'Correcao'
    BEGIN
        IF @id_evento_corrigido IS NULL OR @motivo_correcao IS NULL
        BEGIN
            RAISERROR(N'Um evento de Correcao exige o evento original (id_evento_corrigido) e um motivo obrigatório.', 16, 1);
            RETURN;
        END
    END
    ELSE
    BEGIN
        IF @id_evento_corrigido IS NOT NULL OR @motivo_correcao IS NOT NULL
        BEGIN
            RAISERROR(N'Os campos id_evento_corrigido e motivo_correcao apenas são permitidos no tipo Correcao.', 16, 1);
            RETURN;
        END
    END

    IF (@tipo_documento IS NOT NULL AND @referencia_documento IS NULL)
       OR (@tipo_documento IS NULL AND @referencia_documento IS NOT NULL)
    BEGIN
        RAISERROR(N'Para associar um documento é necessário indicar tipo e referência.', 16, 1);
        RETURN;
    END

    DECLARE @tipo_empresa VARCHAR(20);
    SELECT @tipo_empresa = tipo_empresa FROM dbo.empresa WHERE id_empresa = @id_empresa;

    IF @tipo_empresa IS NULL
    BEGIN
        RAISERROR(N'Empresa responsável inexistente (id_empresa = %d).', 16, 1, @id_empresa);
        RETURN;
    END

    -- Recolha permitida a Produtor, Transformador, Distribuidor, Loja (e Administrador/dbo)
    IF @tipo_evento = 'Recolha'
       AND @is_dbo = 0
       AND ISNULL(@perfil, '') <> 'Administrador'
       AND @tipo_empresa NOT IN ('Produtor', 'Transformador', 'Distribuidor', 'Loja')
    BEGIN
        RAISERROR(N'O tipo de empresa "%s" não está autorizado a registar eventos de Recolha.', 16, 1, @tipo_empresa);
        RETURN;
    END

    DECLARE @tran_iniciada BIT = 0;
    IF @@TRANCOUNT = 0
    BEGIN
        BEGIN TRAN;
        SET @tran_iniciada = 1;
    END

    BEGIN TRY
        -- Controlo de concorrência por lote: impede dois eventos simultâneos com o mesmo hash_anterior
        DECLARE @lock_res NVARCHAR(64) = CONCAT(N'BookLedger_Lote_', @id_lote);
        DECLARE @lock_ret INT;

        EXEC @lock_ret = sp_getapplock
            @Resource    = @lock_res,
            @LockMode    = 'Exclusive',
            @LockOwner   = 'Transaction',
            @LockTimeout = 10000;

        IF @lock_ret < 0
        BEGIN
            RAISERROR(N'Não foi possível obter bloqueio exclusivo sobre o lote %d (código sp_getapplock = %d).', 16, 1, @id_lote, @lock_ret);
        END

        DECLARE @data_producao DATE;
        DECLARE @estado_lote   VARCHAR(15);

        SELECT
            @data_producao = data_producao,
            @estado_lote   = estado
        FROM dbo.lote WITH (UPDLOCK, HOLDLOCK)
        WHERE id_lote = @id_lote;

        IF @data_producao IS NULL
        BEGIN
            RAISERROR(N'Lote inexistente (id_lote = %d).', 16, 1, @id_lote);
        END

        IF CAST(@data_hora AS DATE) < @data_producao
        BEGIN
            DECLARE @dp_str VARCHAR(10) = CONVERT(VARCHAR(10), @data_producao, 23);
            RAISERROR(N'A data/hora do evento não pode ser anterior à data de produção do lote (%s).', 16, 1, @dp_str);
        END

        IF @tipo_evento = 'Correcao'
        BEGIN
            DECLARE @orig_lote    INT;
            DECLARE @orig_empresa INT;

            SELECT
                @orig_lote    = id_lote,
                @orig_empresa = id_empresa
            FROM dbo.evento
            WHERE id_evento = @id_evento_corrigido;

            IF @orig_lote IS NULL OR @orig_lote <> @id_lote
            BEGIN
                RAISERROR(N'O evento a corrigir (%d) não pertence ao lote indicado.', 16, 1, @id_evento_corrigido);
            END

            IF @perfil IN ('Operador', 'GestorLoja') AND @orig_empresa <> @sess_emp
            BEGIN
                RAISERROR(N'Só pode registar correções sobre eventos da sua própria empresa/loja.', 16, 1);
            END
        END

        IF @ordem_lote IS NULL
        BEGIN
            SELECT @ordem_lote = ISNULL(MAX(ordem_lote), 0) + 1
            FROM dbo.evento WITH (UPDLOCK, HOLDLOCK)
            WHERE id_lote = @id_lote;
        END

        -- Obtém hash_anterior do último bloco selado deste lote (ou 64 zeros para o bloco génese)
        DECLARE @hash_anterior CHAR(64);
        SELECT TOP (1) @hash_anterior = hash_actual
        FROM dbo.bloco WITH (UPDLOCK, HOLDLOCK)
        WHERE id_lote = @id_lote
        ORDER BY id_bloco DESC;

        IF @hash_anterior IS NULL
            SET @hash_anterior = REPLICATE('0', 64);

        -- 1) Insere evento
        INSERT INTO dbo.evento (
            id_lote, ordem_lote, tipo_evento, data_hora,
            id_empresa, id_utilizador, localizacao,
            latitude, longitude, temperatura,
            origem, destino,
            id_evento_corrigido, motivo_correcao, observacoes
        )
        VALUES (
            @id_lote, @ordem_lote, @tipo_evento, @data_hora,
            @id_empresa, @id_user, @localizacao,
            @latitude, @longitude, @temperatura,
            @origem, @destino,
            @id_evento_corrigido, @motivo_correcao, @observacoes
        );

        SET @id_evento_criado = CAST(SCOPE_IDENTITY() AS INT);

        -- 2) Gera valor aleatório (nonce >= 0) e calcula hash SHA-256 determinístico
        DECLARE @nonce BIGINT =
            CAST(CRYPT_GEN_RANDOM(8) AS BIGINT) & CAST(9223372036854775807 AS BIGINT);

        SET @hash_criado = dbo.fn_calcular_hash(
            @id_lote,
            @id_evento_criado,
            @tipo_evento,
            @id_empresa,
            @localizacao,
            @data_hora,
            @temperatura,
            @hash_anterior,
            @nonce
        );

        -- 3) Sela bloco no BookLedger na mesma transação
        INSERT INTO dbo.bloco (
            id_evento, id_lote, hash_anterior, hash_actual, valor_aleatorio
        )
        VALUES (
            @id_evento_criado, @id_lote, @hash_anterior, @hash_criado, @nonce
        );

        SET @id_bloco_criado = CAST(SCOPE_IDENTITY() AS INT);

        -- 4) Se for Recepcao numa loja (e modo automático ativo), cria registo em rececao_loja
        IF @tipo_evento = 'Recepcao' AND @criar_rececao_auto = 1
        BEGIN
            DECLARE @id_loja_rec INT = NULL;
            SELECT @id_loja_rec = id_loja FROM dbo.loja WHERE id_empresa = @id_empresa;

            IF @id_loja_rec IS NOT NULL
            BEGIN
                INSERT INTO dbo.rececao_loja (id_evento, id_loja, quantidade)
                VALUES (@id_evento_criado, @id_loja_rec, NULL);
            END
        END

        -- 5) Se for Recolha e o lote ainda não estiver Recolhido, transita o estado
        IF @tipo_evento = 'Recolha' AND @estado_lote <> 'Recolhido'
        BEGIN
            DECLARE @motivo_rec VARCHAR(200) = LEFT(ISNULL(@observacoes, 'Evento de recolha registado na cadeia'), 200);
            EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = @id_user;
            EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = @motivo_rec;

            UPDATE dbo.lote
            SET estado = 'Recolhido'
            WHERE id_lote = @id_lote;

            EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = NULL;
            EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = NULL;
        END

        -- 6) Se incluir documento, cria/reutiliza documento e associa na tabela N:M evento_documento
        IF @tipo_documento IS NOT NULL AND @referencia_documento IS NOT NULL
        BEGIN
            DECLARE @id_doc INT = NULL;
            SELECT @id_doc = id_documento
            FROM dbo.documento
            WHERE tipo_documento = @tipo_documento
              AND referencia     = @referencia_documento;

            IF @id_doc IS NULL
            BEGIN
                INSERT INTO dbo.documento (tipo_documento, referencia, id_utilizador)
                VALUES (@tipo_documento, @referencia_documento, @id_user);
                SET @id_doc = CAST(SCOPE_IDENTITY() AS INT);
            END

            IF NOT EXISTS (
                SELECT 1 FROM dbo.evento_documento
                WHERE id_evento = @id_evento_criado AND id_documento = @id_doc
            )
            BEGIN
                INSERT INTO dbo.evento_documento (id_evento, id_documento)
                VALUES (@id_evento_criado, @id_doc);
            END
        END

        IF @tran_iniciada = 1
            COMMIT TRAN;
    END TRY
    BEGIN CATCH
        IF @tran_iniciada = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRAN;
        THROW;
    END CATCH

    IF @emitir_resultado = 1
    BEGIN
        SELECT
            @id_evento_criado AS id_evento,
            @id_bloco_criado  AS id_bloco,
            @ordem_lote       AS ordem_lote,
            @hash_criado      AS hash_actual;
    END
END;
GO

/* ============================================================================
 * 4. ASSOCIAÇÃO N:M DE DOCUMENTOS A EVENTOS (RF04)
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_associar_documento
    @id_evento         INT,
    @tipo_documento    VARCHAR(30),
    @referencia        VARCHAR(80),
    @data_emissao      DATE         = NULL,
    @entidade_emissora VARCHAR(120) = NULL,
    @hash_ficheiro     CHAR(64)     = NULL,
    @nome_ficheiro     VARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user  INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil   VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_emp INT         = dbo.fn_sessao_empresa();
    DECLARE @is_dbo   BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    IF @perfil = 'Consumidor'
    BEGIN
        RAISERROR(N'O perfil Consumidor não pode associar documentos.', 16, 1);
        RETURN;
    END

    DECLARE @ev_lote INT;
    DECLARE @ev_emp  INT;

    SELECT @ev_lote = id_lote, @ev_emp = id_empresa
    FROM dbo.evento
    WHERE id_evento = @id_evento;

    IF @ev_lote IS NULL
    BEGIN
        RAISERROR(N'Evento inexistente (id_evento = %d).', 16, 1, @id_evento);
        RETURN;
    END

    IF @perfil IN ('Operador', 'GestorLoja')
    BEGIN
        IF @ev_emp <> @sess_emp
           AND NOT EXISTS (
               SELECT 1 FROM dbo.lote
               WHERE id_lote = @ev_lote AND id_empresa_produtor = @sess_emp
           )
        BEGIN
            RAISERROR(N'Sem permissão para associar documentos a eventos de outra empresa.', 16, 1);
            RETURN;
        END
    END

    SET @tipo_documento    = UPPER(LTRIM(RTRIM(@tipo_documento)));
    IF @tipo_documento = 'OUTRO' SET @tipo_documento = 'Outro';
    SET @referencia        = LTRIM(RTRIM(@referencia));
    SET @entidade_emissora = NULLIF(LTRIM(RTRIM(@entidade_emissora)), '');
    SET @nome_ficheiro     = NULLIF(LTRIM(RTRIM(@nome_ficheiro)), '');
    SET @hash_ficheiro     = NULLIF(UPPER(LTRIM(RTRIM(@hash_ficheiro))), '');

    IF @tipo_documento NOT IN (
        'ANL', 'AWB', 'BL', 'CC', 'CERT', 'CF', 'CMR', 'CS',
        'DAU', 'DSCE', 'FT', 'GCA', 'GR', 'NF', 'RASFF', 'Outro'
    )
    BEGIN
        RAISERROR(N'Código de tipo de documento inválido: "%s".', 16, 1, @tipo_documento);
        RETURN;
    END

    IF @referencia IS NULL OR LEN(@referencia) = 0
    BEGIN
        RAISERROR(N'A referência do documento é obrigatória.', 16, 1);
        RETURN;
    END

    IF @hash_ficheiro IS NOT NULL
       AND (LEN(@hash_ficheiro) <> 64 OR @hash_ficheiro COLLATE Latin1_General_BIN2 LIKE '%[^0-9A-F]%')
    BEGIN
        RAISERROR(N'O hash SHA-256 do ficheiro deve ter exatamente 64 caracteres hexadecimais.', 16, 1);
        RETURN;
    END

    DECLARE @id_doc      INT = NULL;
    DECLARE @hash_atual  CHAR(64) = NULL;

    BEGIN TRAN;
        SELECT
            @id_doc     = id_documento,
            @hash_atual = hash_ficheiro
        FROM dbo.documento WITH (UPDLOCK, HOLDLOCK)
        WHERE tipo_documento = @tipo_documento
          AND referencia     = @referencia;

        IF @id_doc IS NULL
        BEGIN
            INSERT INTO dbo.documento (
                tipo_documento, referencia, data_emissao, entidade_emissora,
                hash_ficheiro, nome_ficheiro, id_utilizador
            )
            VALUES (
                @tipo_documento, @referencia, @data_emissao, @entidade_emissora,
                @hash_ficheiro, @nome_ficheiro, @id_user
            );
            SET @id_doc = CAST(SCOPE_IDENTITY() AS INT);
        END
        ELSE
        BEGIN
            IF @hash_atual IS NOT NULL AND @hash_ficheiro IS NOT NULL
               AND @hash_atual COLLATE Latin1_General_BIN2 <> @hash_ficheiro COLLATE Latin1_General_BIN2
            BEGIN
                ROLLBACK TRAN;
                RAISERROR(N'O documento "%s / %s" já existe com um hash SHA-256 diferente.', 16, 1, @tipo_documento, @referencia);
                RETURN;
            END

            UPDATE dbo.documento
            SET data_emissao      = COALESCE(data_emissao, @data_emissao),
                entidade_emissora = COALESCE(entidade_emissora, @entidade_emissora),
                hash_ficheiro     = COALESCE(hash_ficheiro, @hash_ficheiro),
                nome_ficheiro     = COALESCE(nome_ficheiro, @nome_ficheiro)
            WHERE id_documento = @id_doc;
        END

        IF NOT EXISTS (
            SELECT 1 FROM dbo.evento_documento
            WHERE id_evento = @id_evento AND id_documento = @id_doc
        )
        BEGIN
            INSERT INTO dbo.evento_documento (id_evento, id_documento)
            VALUES (@id_evento, @id_doc);
        END
    COMMIT TRAN;

    SELECT
        @id_doc         AS id_documento,
        @id_evento      AS id_evento,
        @tipo_documento AS tipo_documento,
        @referencia     AS referencia,
        COALESCE(@hash_ficheiro, @hash_atual) AS hash_ficheiro;
END;
GO

/* ============================================================================
 * 5. OPERAÇÕES DE LOJA — RECEÇÃO E VENDA (RF06)
 *    - sp_registar_rececao : exige quantidade > 0 e verifica sp_getapplock @r < 0
 *    - sp_registar_venda   : exige receção prévia, bloqueia lote recolhido,
 *                            valida stock do lote/loja e atualiza Esgotado
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_registar_rececao
    @id_lote              INT,
    @data_hora            DATETIME2(0),
    @quantidade           DECIMAL(12,3),
    @localizacao          VARCHAR(200)  = NULL,
    @latitude             DECIMAL(9,6)  = NULL,
    @longitude            DECIMAL(9,6)  = NULL,
    @temperatura          DECIMAL(6,2)  = NULL,
    @tipo_documento       VARCHAR(30)   = NULL,
    @referencia_documento VARCHAR(80)   = NULL,
    @observacoes          VARCHAR(300)  = NULL,
    @id_loja              INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user   INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil    VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_loja INT         = dbo.fn_sessao_loja();
    DECLARE @is_dbo    BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    IF @is_dbo = 0 AND @perfil NOT IN ('GestorLoja', 'Administrador')
    BEGIN
        RAISERROR(N'Apenas Gestores de Loja ou Administradores podem registar receções em loja.', 16, 1);
        RETURN;
    END

    IF @perfil = 'GestorLoja'
    BEGIN
        IF @id_loja IS NOT NULL AND @id_loja <> @sess_loja
        BEGIN
            RAISERROR(N'Um gestor de loja só pode registar receções na sua própria loja.', 16, 1);
            RETURN;
        END
        SET @id_loja = @sess_loja;
    END

    IF @id_loja IS NULL
    BEGIN
        RAISERROR(N'A loja de destino é obrigatória.', 16, 1);
        RETURN;
    END

    IF @quantidade IS NULL OR @quantidade <= 0
    BEGIN
        RAISERROR(N'A quantidade recebida na loja deve ser superior a zero.', 16, 1);
        RETURN;
    END

    DECLARE @id_empresa_loja INT;
    DECLARE @nome_loja       VARCHAR(120);
    DECLARE @cidade_loja     VARCHAR(80);

    SELECT
        @id_empresa_loja = l.id_empresa,
        @nome_loja       = e.nome,
        @cidade_loja     = e.cidade
    FROM dbo.loja AS l
    JOIN dbo.empresa AS e ON e.id_empresa = l.id_empresa
    WHERE l.id_loja = @id_loja;

    IF @id_empresa_loja IS NULL
    BEGIN
        RAISERROR(N'Loja inexistente (id_loja = %d).', 16, 1, @id_loja);
        RETURN;
    END

    IF @localizacao IS NULL OR LEN(LTRIM(RTRIM(@localizacao))) = 0
        SET @localizacao = CONCAT(@nome_loja, ' (', @cidade_loja, ')');

    DECLARE @id_evento INT;
    DECLARE @id_bloco  INT;
    DECLARE @hash_act  CHAR(64);
    DECLARE @id_rec    INT;

    BEGIN TRAN;
    BEGIN TRY
        DECLARE @lock_res NVARCHAR(64) = CONCAT(N'BookLedger_Lote_', @id_lote);
        DECLARE @lock_ret INT;

        EXEC @lock_ret = sp_getapplock
            @Resource    = @lock_res,
            @LockMode    = 'Exclusive',
            @LockOwner   = 'Transaction',
            @LockTimeout = 10000;

        IF @lock_ret < 0
        BEGIN
            RAISERROR(N'Não foi possível bloquear o lote %d para receção (código %d).', 16, 1, @id_lote, @lock_ret);
        END

        DECLARE @estado_lote VARCHAR(15);
        DECLARE @qtd_inicial DECIMAL(12,3);

        SELECT
            @estado_lote = estado,
            @qtd_inicial = quantidade_inicial
        FROM dbo.lote WITH (UPDLOCK, HOLDLOCK)
        WHERE id_lote = @id_lote;

        IF @estado_lote IS NULL
            RAISERROR(N'Lote inexistente (id_lote = %d).', 16, 1, @id_lote);

        IF @estado_lote = 'Recolhido'
            RAISERROR(N'Não é permitido receber em loja um lote recolhido do mercado.', 16, 1);

        DECLARE @ja_recebido DECIMAL(12,3);
        -- ISNULL dentro do SUM: evita o aviso 8153, que esconderia a mensagem do RAISERROR no pyodbc
        SELECT @ja_recebido = ISNULL(SUM(ISNULL(r.quantidade, 0)), 0)
        FROM dbo.rececao_loja AS r
        JOIN dbo.evento AS e ON e.id_evento = r.id_evento
        WHERE e.id_lote = @id_lote;

        IF (@ja_recebido + @quantidade) > @qtd_inicial
        BEGIN
            RAISERROR(N'A soma das quantidades recebidas excede a quantidade inicial do lote.', 16, 1);
        END

        EXEC dbo.sp_registar_evento
            @id_lote              = @id_lote,
            @tipo_evento          = 'Recepcao',
            @data_hora            = @data_hora,
            @localizacao          = @localizacao,
            @latitude             = @latitude,
            @longitude            = @longitude,
            @temperatura          = @temperatura,
            @observacoes          = @observacoes,
            @id_empresa           = @id_empresa_loja,
            @tipo_documento       = @tipo_documento,
            @referencia_documento = @referencia_documento,
            @criar_rececao_auto   = 0,
            @emitir_resultado     = 0,
            @id_evento_criado     = @id_evento OUTPUT,
            @id_bloco_criado      = @id_bloco  OUTPUT,
            @hash_criado          = @hash_act  OUTPUT;

        INSERT INTO dbo.rececao_loja (id_evento, id_loja, quantidade)
        VALUES (@id_evento, @id_loja, @quantidade);

        SET @id_rec = CAST(SCOPE_IDENTITY() AS INT);

        COMMIT TRAN;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        THROW;
    END CATCH

    SELECT
        @id_rec    AS id_rececao,
        @id_evento AS id_evento,
        @id_bloco  AS id_bloco,
        @hash_act  AS hash_actual;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_registar_venda
    @id_lote              INT,
    @data_hora            DATETIME2(0),
    @quantidade           DECIMAL(12,3),
    @preco_unitario       DECIMAL(10,2),
    @localizacao          VARCHAR(200)  = NULL,
    @latitude             DECIMAL(9,6)  = NULL,
    @longitude            DECIMAL(9,6)  = NULL,
    @tipo_documento       VARCHAR(30)   = NULL,
    @referencia_documento VARCHAR(80)   = NULL,
    @observacoes          VARCHAR(300)  = NULL,
    @id_loja              INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user   INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil    VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_loja INT         = dbo.fn_sessao_loja();
    DECLARE @is_dbo    BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    IF @is_dbo = 0 AND @perfil NOT IN ('GestorLoja', 'Administrador')
    BEGIN
        RAISERROR(N'Apenas Gestores de Loja ou Administradores podem registar vendas.', 16, 1);
        RETURN;
    END

    IF @perfil = 'GestorLoja'
    BEGIN
        IF @id_loja IS NOT NULL AND @id_loja <> @sess_loja
        BEGIN
            RAISERROR(N'Um gestor de loja só pode registar vendas na sua própria loja.', 16, 1);
            RETURN;
        END
        SET @id_loja = @sess_loja;
    END

    IF @id_loja IS NULL
    BEGIN
        RAISERROR(N'A loja da venda é obrigatória.', 16, 1);
        RETURN;
    END

    IF @quantidade IS NULL OR @quantidade <= 0
    BEGIN
        RAISERROR(N'A quantidade vendida deve ser superior a zero.', 16, 1);
        RETURN;
    END

    IF @preco_unitario IS NULL OR @preco_unitario <= 0
    BEGIN
        RAISERROR(N'O preço unitário da venda deve ser superior a zero.', 16, 1);
        RETURN;
    END

    DECLARE @id_empresa_loja INT;
    DECLARE @nome_loja       VARCHAR(120);
    DECLARE @cidade_loja     VARCHAR(80);

    SELECT
        @id_empresa_loja = l.id_empresa,
        @nome_loja       = e.nome,
        @cidade_loja     = e.cidade
    FROM dbo.loja AS l
    JOIN dbo.empresa AS e ON e.id_empresa = l.id_empresa
    WHERE l.id_loja = @id_loja;

    IF @id_empresa_loja IS NULL
    BEGIN
        RAISERROR(N'Loja inexistente (id_loja = %d).', 16, 1, @id_loja);
        RETURN;
    END

    IF @localizacao IS NULL OR LEN(LTRIM(RTRIM(@localizacao))) = 0
        SET @localizacao = CONCAT(@nome_loja, ' (', @cidade_loja, ')');

    DECLARE @id_evento INT;
    DECLARE @id_bloco  INT;
    DECLARE @hash_act  CHAR(64);
    DECLARE @id_venda  INT;
    DECLARE @restante  DECIMAL(12,3);

    BEGIN TRAN;
    BEGIN TRY
        DECLARE @lock_res NVARCHAR(64) = CONCAT(N'BookLedger_Lote_', @id_lote);
        DECLARE @lock_ret INT;

        EXEC @lock_ret = sp_getapplock
            @Resource    = @lock_res,
            @LockMode    = 'Exclusive',
            @LockOwner   = 'Transaction',
            @LockTimeout = 10000;

        IF @lock_ret < 0
        BEGIN
            RAISERROR(N'Não foi possível bloquear o lote %d para venda (código %d).', 16, 1, @id_lote, @lock_ret);
        END

        DECLARE @estado_lote VARCHAR(15);
        DECLARE @qtd_inicial DECIMAL(12,3);
        DECLARE @codigo_lote VARCHAR(30);

        SELECT
            @codigo_lote = codigo_lote,
            @estado_lote = estado,
            @qtd_inicial = quantidade_inicial
        FROM dbo.lote WITH (UPDLOCK, HOLDLOCK)
        WHERE id_lote = @id_lote;

        IF @estado_lote IS NULL
            RAISERROR(N'Lote inexistente (id_lote = %d).', 16, 1, @id_lote);

        IF @estado_lote = 'Recolhido'
            RAISERROR(N'Venda recusada: o lote "%s" encontra-se recolhido do mercado.', 16, 1, @codigo_lote);

        IF @estado_lote = 'Esgotado'
            RAISERROR(N'Venda recusada: o lote "%s" encontra-se esgotado.', 16, 1, @codigo_lote);

        -- Verifica receção prévia na loja
        DECLARE @num_rec_loja     INT;
        DECLARE @num_rec_sem_qtd  INT;
        DECLARE @qtd_rec_loja     DECIMAL(12,3);

        SELECT
            @num_rec_loja    = COUNT(*),
            @num_rec_sem_qtd = SUM(CASE WHEN r.quantidade IS NULL THEN 1 ELSE 0 END),
            @qtd_rec_loja    = ISNULL(SUM(ISNULL(r.quantidade, 0)), 0)  -- evita o aviso 8153 (ver sp_registar_rececao)
        FROM dbo.rececao_loja AS r
        JOIN dbo.evento AS e ON e.id_evento = r.id_evento
        WHERE e.id_lote = @id_lote
          AND r.id_loja = @id_loja;

        IF @num_rec_loja = 0
            RAISERROR(N'Venda recusada: o lote "%s" ainda não tem receção registada nesta loja.', 16, 1, @codigo_lote);

        DECLARE @vendido_lote DECIMAL(12,3);
        DECLARE @vendido_loja DECIMAL(12,3);

        SELECT
            @vendido_lote = ISNULL(SUM(v.quantidade), 0),
            @vendido_loja = ISNULL(SUM(CASE WHEN v.id_loja = @id_loja THEN v.quantidade ELSE 0 END), 0)
        FROM dbo.venda AS v
        JOIN dbo.evento AS e ON e.id_evento = v.id_evento
        WHERE e.id_lote = @id_lote;

        IF (@vendido_lote + @quantidade) > @qtd_inicial
        BEGIN
            DECLARE @disp_lote_str VARCHAR(30) = CONVERT(VARCHAR(30), @qtd_inicial - @vendido_lote);
            RAISERROR(N'Venda recusada: quantidade superior à existência disponível no lote (%s).', 16, 1, @disp_lote_str);
        END

        -- Se a loja tiver quantidades explícitas em todas as receções, aplica também o teto da loja
        IF @num_rec_sem_qtd = 0 AND (@vendido_loja + @quantidade) > @qtd_rec_loja
        BEGIN
            DECLARE @disp_loja_str VARCHAR(30) = CONVERT(VARCHAR(30), @qtd_rec_loja - @vendido_loja);
            RAISERROR(N'Venda recusada: quantidade superior à existência disponível nesta loja (%s).', 16, 1, @disp_loja_str);
        END

        EXEC dbo.sp_registar_evento
            @id_lote              = @id_lote,
            @tipo_evento          = 'Venda',
            @data_hora            = @data_hora,
            @localizacao          = @localizacao,
            @latitude             = @latitude,
            @longitude            = @longitude,
            @observacoes          = @observacoes,
            @id_empresa           = @id_empresa_loja,
            @tipo_documento       = @tipo_documento,
            @referencia_documento = @referencia_documento,
            @criar_rececao_auto   = 0,
            @emitir_resultado     = 0,
            @id_evento_criado     = @id_evento OUTPUT,
            @id_bloco_criado      = @id_bloco  OUTPUT,
            @hash_criado          = @hash_act  OUTPUT;

        INSERT INTO dbo.venda (id_evento, id_loja, quantidade, preco_unitario)
        VALUES (@id_evento, @id_loja, @quantidade, @preco_unitario);

        SET @id_venda = CAST(SCOPE_IDENTITY() AS INT);
        SET @restante = @qtd_inicial - (@vendido_lote + @quantidade);

        IF @restante <= 0
        BEGIN
            DECLARE @uid INT = COALESCE(@id_user, (SELECT TOP (1) id_utilizador FROM dbo.utilizador WHERE perfil = 'Administrador' AND ativo = 1 ORDER BY id_utilizador));
            EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = @uid;
            EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = N'Quantidade disponível esgotada após venda';

            UPDATE dbo.lote
            SET estado = 'Esgotado'
            WHERE id_lote = @id_lote
              AND estado = 'Disponivel';

            EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = NULL;
            EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = NULL;
        END

        COMMIT TRAN;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRAN;
        THROW;
    END CATCH

    SELECT
        @id_venda  AS id_venda,
        @id_evento AS id_evento,
        @id_bloco  AS id_bloco,
        @hash_act  AS hash_actual,
        @restante  AS quantidade_restante_lote;
END;
GO

/* ============================================================================
 * 6. VALIDAÇÃO DE CADEIAS E AUDITORIA (RF10)
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_validar_lote
    @id_lote            INT,
    @ambito             VARCHAR(10) = 'Lote',
    @registar_auditoria BIT         = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user INT = dbo.fn_sessao_utilizador();
    DECLARE @is_dbo  BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    IF @id_user IS NULL AND @is_dbo = 1
    BEGIN
        SELECT TOP (1) @id_user = id_utilizador
        FROM dbo.utilizador
        WHERE perfil = 'Administrador' AND ativo = 1
        ORDER BY id_utilizador ASC;
    END

    DECLARE @codigo_lote VARCHAR(30);
    DECLARE @id_produtor INT;
    SELECT
        @codigo_lote = codigo_lote,
        @id_produtor = id_empresa_produtor
    FROM dbo.lote
    WHERE id_lote = @id_lote;

    IF @codigo_lote IS NULL
    BEGIN
        RAISERROR(N'Lote inexistente (id_lote = %d).', 16, 1, @id_lote);
        RETURN;
    END

    DECLARE @resultado       VARCHAR(25);
    DECLARE @num_eventos     INT;
    DECLARE @num_blocos      INT;
    DECLARE @id_bloco_falha  INT;
    DECLARE @id_evento_falha INT;
    DECLARE @detalhe         VARCHAR(400);

    SELECT
        @resultado       = resultado,
        @num_eventos     = num_eventos,
        @num_blocos      = num_blocos,
        @id_bloco_falha  = id_bloco_falha,
        @id_evento_falha = id_evento_falha,
        @detalhe         = detalhe
    FROM dbo.fn_validar_lote(@id_lote);

    DECLARE @id_validacao INT = NULL;

    IF @registar_auditoria = 1
    BEGIN
        INSERT INTO dbo.auditoria_validacao (
            id_utilizador, login_bd, id_lote, ambito,
            resultado, num_blocos, id_bloco_falha, detalhe
        )
        VALUES (
            @id_user, ORIGINAL_LOGIN(), @id_lote,
            CASE WHEN @ambito IN ('Lote', 'Todos') THEN @ambito ELSE 'Lote' END,
            @resultado, @num_blocos, @id_bloco_falha, @detalhe
        );

        SET @id_validacao = CAST(SCOPE_IDENTITY() AS INT);

        IF @resultado IN ('CadeiaComprometida', 'EncadeamentoQuebrado', 'EventoNaoSelado')
        BEGIN
            DECLARE @tipo_al VARCHAR(30) =
                CASE WHEN @resultado = 'EncadeamentoQuebrado' THEN 'EncadeamentoQuebrado'
                     ELSE 'CadeiaComprometida'
                END;

            IF NOT EXISTS (
                SELECT 1 FROM dbo.alerta
                WHERE id_lote     = @id_lote
                  AND tipo_alerta = @tipo_al
                  AND estado      = 'Ativo'
            )
            BEGIN
                DECLARE @prio VARCHAR(10);
                DECLARE @niv  TINYINT;
                SELECT @prio = prioridade, @niv = nivel
                FROM dbo.fn_classificar_alerta(@tipo_al, NULL, NULL);

                INSERT INTO dbo.alerta (
                    id_lote, id_evento, id_empresa, id_loja,
                    tipo_alerta, prioridade, nivel, motivo
                )
                VALUES (
                    @id_lote, @id_evento_falha, @id_produtor, NULL,
                    @tipo_al, @prio, @niv, @detalhe
                );
            END
        END
    END

    SELECT
        @id_validacao   AS id_validacao,
        @id_lote        AS id_lote,
        @codigo_lote    AS codigo_lote,
        @resultado      AS resultado,
        @num_eventos    AS num_eventos,
        @num_blocos     AS num_blocos,
        @id_bloco_falha AS id_bloco_falha,
        @detalhe        AS detalhe;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_validar_todos
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil  VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @is_dbo  BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @is_dbo = 0 AND (@id_user IS NULL OR @perfil <> 'Administrador')
    BEGIN
        RAISERROR(N'Apenas Administradores podem validar todas as cadeias.', 16, 1);
        RETURN;
    END

    IF @id_user IS NULL AND @is_dbo = 1
    BEGIN
        SELECT TOP (1) @id_user = id_utilizador
        FROM dbo.utilizador
        WHERE perfil = 'Administrador' AND ativo = 1
        ORDER BY id_utilizador ASC;
    END

    -- Tabela local com OUTPUT evita qualquer condição de corrida sob concorrência
    DECLARE @inseridos TABLE (
        id_validacao   INT          NOT NULL,
        id_lote        INT          NOT NULL,
        resultado      VARCHAR(25)  NOT NULL,
        num_blocos     INT          NOT NULL,
        id_bloco_falha INT          NULL,
        detalhe        VARCHAR(400) NULL
    );

    INSERT INTO dbo.auditoria_validacao (
        id_utilizador, login_bd, id_lote, ambito,
        resultado, num_blocos, id_bloco_falha, detalhe
    )
    OUTPUT
        INSERTED.id_validacao,
        INSERTED.id_lote,
        INSERTED.resultado,
        INSERTED.num_blocos,
        INSERTED.id_bloco_falha,
        INSERTED.detalhe
    INTO @inseridos (id_validacao, id_lote, resultado, num_blocos, id_bloco_falha, detalhe)
    SELECT
        @id_user,
        ORIGINAL_LOGIN(),
        l.id_lote,
        'Todos',
        v.resultado,
        v.num_blocos,
        v.id_bloco_falha,
        v.detalhe
    FROM dbo.lote AS l
    CROSS APPLY dbo.fn_validar_lote(l.id_lote) AS v
    ORDER BY l.id_lote ASC;

    -- Gera alerta crítico (nível 4) para qualquer lote comprometido/quebrado sem alerta ativo
    INSERT INTO dbo.alerta (
        id_lote, id_evento, id_empresa, id_loja,
        tipo_alerta, prioridade, nivel, motivo
    )
    SELECT
        i.id_lote,
        v.id_evento_falha,
        l.id_empresa_produtor,
        NULL,
        CASE WHEN i.resultado = 'EncadeamentoQuebrado' THEN 'EncadeamentoQuebrado' ELSE 'CadeiaComprometida' END,
        'Alta',
        4,
        ISNULL(i.detalhe, 'Falha de integridade detetada na validação global.')
    FROM @inseridos AS i
    JOIN dbo.lote AS l ON l.id_lote = i.id_lote
    CROSS APPLY dbo.fn_validar_lote(i.id_lote) AS v
    WHERE i.resultado IN ('CadeiaComprometida', 'EncadeamentoQuebrado', 'EventoNaoSelado')
      AND NOT EXISTS (
          SELECT 1
          FROM dbo.alerta AS a
          WHERE a.id_lote = i.id_lote
            AND a.estado  = 'Ativo'
            AND a.tipo_alerta = CASE WHEN i.resultado = 'EncadeamentoQuebrado' THEN 'EncadeamentoQuebrado' ELSE 'CadeiaComprometida' END
      );

    SELECT
        i.id_validacao,
        i.id_lote,
        l.codigo_lote,
        i.resultado,
        i.num_blocos,
        i.id_bloco_falha,
        i.detalhe
    FROM @inseridos AS i
    JOIN dbo.lote AS l ON l.id_lote = i.id_lote
    ORDER BY l.codigo_lote ASC;
END;
GO

/* ============================================================================
 * 7. ALERTAS PERIÓDICOS, RESOLUÇÃO E PREFERÊNCIAS DE NOTIFICAÇÃO (RF07, RF08)
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_gerar_alertas_periodicos
    @data_referencia DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user INT = dbo.fn_sessao_utilizador();
    DECLARE @is_dbo  BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    DECLARE @ref DATE = ISNULL(@data_referencia, CAST(GETDATE() AS DATE));
    DECLARE @criados     INT = 0;
    DECLARE @atualizados INT = 0;

    -- 1) Validade: apenas lotes Disponivel em armazém ou loja (< 30 dias, < 7 dias ou já expirados)
    --    Evita duplicar <30 e <7: escala o alerta ativo existente se a gravidade/prioridade agravou.
    ;WITH candidatos_val AS (
        SELECT
            l.id_lote,
            l.codigo_lote,
            l.id_empresa_produtor,
            DATEDIFF(DAY, @ref, l.data_validade) AS dias_restantes,
            c.prioridade,
            c.nivel,
            CASE
                WHEN DATEDIFF(DAY, @ref, l.data_validade) < 0
                    THEN CONCAT('Lote ', l.codigo_lote, ' expirado há ', ABS(DATEDIFF(DAY, @ref, l.data_validade)), ' dia(s) (validade: ', CONVERT(VARCHAR(10), l.data_validade, 23), ').')
                WHEN DATEDIFF(DAY, @ref, l.data_validade) < 7
                    THEN CONCAT('Validade crítica: lote ', l.codigo_lote, ' vence em ', DATEDIFF(DAY, @ref, l.data_validade), ' dia(s) (', CONVERT(VARCHAR(10), l.data_validade, 23), ').')
                ELSE CONCAT('Validade próxima: lote ', l.codigo_lote, ' vence em ', DATEDIFF(DAY, @ref, l.data_validade), ' dia(s) (', CONVERT(VARCHAR(10), l.data_validade, 23), ').')
            END AS motivo
        FROM dbo.lote AS l
        CROSS APPLY dbo.fn_classificar_alerta('Validade', DATEDIFF(DAY, @ref, l.data_validade), NULL) AS c
        WHERE l.estado = 'Disponivel'
          AND DATEDIFF(DAY, @ref, l.data_validade) < 30
          AND EXISTS (
              SELECT 1
              FROM dbo.evento AS e
              WHERE e.id_lote = l.id_lote
                AND e.tipo_evento IN ('Armazenamento', 'Recepcao')
          )
    )
    UPDATE a
    SET a.prioridade = cv.prioridade,
        a.nivel      = cv.nivel,
        a.motivo     = cv.motivo
    FROM dbo.alerta AS a
    JOIN candidatos_val AS cv ON cv.id_lote = a.id_lote
    WHERE a.tipo_alerta = 'Validade'
      AND a.estado      = 'Ativo'
      AND (
          cv.nivel > a.nivel
          OR (a.prioridade = 'Baixa' AND cv.prioridade IN ('Media', 'Alta'))
          OR (a.prioridade = 'Media' AND cv.prioridade = 'Alta')
      );

    SET @atualizados = @atualizados + @@ROWCOUNT;

    ;WITH candidatos_val AS (
        SELECT
            l.id_lote,
            l.codigo_lote,
            l.id_empresa_produtor,
            c.prioridade,
            c.nivel,
            CASE
                WHEN DATEDIFF(DAY, @ref, l.data_validade) < 0
                    THEN CONCAT('Lote ', l.codigo_lote, ' expirado há ', ABS(DATEDIFF(DAY, @ref, l.data_validade)), ' dia(s) (validade: ', CONVERT(VARCHAR(10), l.data_validade, 23), ').')
                WHEN DATEDIFF(DAY, @ref, l.data_validade) < 7
                    THEN CONCAT('Validade crítica: lote ', l.codigo_lote, ' vence em ', DATEDIFF(DAY, @ref, l.data_validade), ' dia(s) (', CONVERT(VARCHAR(10), l.data_validade, 23), ').')
                ELSE CONCAT('Validade próxima: lote ', l.codigo_lote, ' vence em ', DATEDIFF(DAY, @ref, l.data_validade), ' dia(s) (', CONVERT(VARCHAR(10), l.data_validade, 23), ').')
            END AS motivo
        FROM dbo.lote AS l
        CROSS APPLY dbo.fn_classificar_alerta('Validade', DATEDIFF(DAY, @ref, l.data_validade), NULL) AS c
        WHERE l.estado = 'Disponivel'
          AND DATEDIFF(DAY, @ref, l.data_validade) < 30
          AND EXISTS (
              SELECT 1
              FROM dbo.evento AS e
              WHERE e.id_lote = l.id_lote
                AND e.tipo_evento IN ('Armazenamento', 'Recepcao')
          )
    )
    INSERT INTO dbo.alerta (
        id_lote, id_evento, id_empresa, id_loja,
        tipo_alerta, prioridade, nivel, motivo
    )
    SELECT
        cv.id_lote,
        NULL,
        cv.id_empresa_produtor,
        NULL,
        'Validade',
        cv.prioridade,
        cv.nivel,
        cv.motivo
    FROM candidatos_val AS cv
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.alerta AS a
        WHERE a.id_lote     = cv.id_lote
          AND a.tipo_alerta = 'Validade'
          AND a.estado      = 'Ativo'
    );

    SET @criados = @criados + @@ROWCOUNT;

    -- 2) Trânsito Longo (Secção 11 — Prioridade Baixa, Nível 2):
    --    Tempo de trânsito do lote muito acima da média histórica do produto (> 1,5x média)
    ;WITH transito_lote AS (
        SELECT
            l.id_lote,
            l.codigo_lote,
            l.id_produto,
            l.id_empresa_produtor,
            p.id_categoria,
            CAST(DATEDIFF(MINUTE,
                MIN(CASE WHEN e.tipo_evento IN ('Expedicao', 'Transporte') THEN e.data_hora END),
                COALESCE(
                    MIN(CASE WHEN r.id_rececao IS NOT NULL THEN e.data_hora END),
                    CAST(@ref AS DATETIME2(0))
                )
            ) AS DECIMAL(12,2)) / 60.0 AS horas_transito
        FROM dbo.lote AS l
        JOIN dbo.produto AS p ON p.id_produto = l.id_produto
        JOIN dbo.evento AS e  ON e.id_lote = l.id_lote
        LEFT JOIN dbo.rececao_loja AS r ON r.id_evento = e.id_evento
        GROUP BY l.id_lote, l.codigo_lote, l.id_produto, l.id_empresa_produtor, p.id_categoria
        HAVING MIN(CASE WHEN e.tipo_evento IN ('Expedicao', 'Transporte') THEN e.data_hora END) IS NOT NULL
    ),
    medias AS (
        SELECT
            tl.*,
            AVG(tl.horas_transito) OVER (PARTITION BY tl.id_produto)   AS media_prod,
            COUNT(*)               OVER (PARTITION BY tl.id_produto)   AS n_prod,
            AVG(tl.horas_transito) OVER (PARTITION BY tl.id_categoria) AS media_cat,
            COUNT(*)               OVER (PARTITION BY tl.id_categoria) AS n_cat
        FROM transito_lote AS tl
        WHERE tl.horas_transito > 0
    )
    INSERT INTO dbo.alerta (
        id_lote, id_evento, id_empresa, id_loja,
        tipo_alerta, prioridade, nivel, motivo
    )
    SELECT
        m.id_lote,
        NULL,
        m.id_empresa_produtor,
        NULL,
        'TransitoLongo',
        'Baixa',
        2,
        CONCAT(
            'Tempo de trânsito do lote ', m.codigo_lote, ' (',
            CAST(CAST(m.horas_transito AS DECIMAL(10,1)) AS VARCHAR(20)), ' h) muito acima da média histórica (',
            CAST(CAST(CASE WHEN m.n_prod >= 2 THEN m.media_prod ELSE m.media_cat END AS DECIMAL(10,1)) AS VARCHAR(20)), ' h).'
        )
    FROM medias AS m
    WHERE (
            (m.n_prod >= 2 AND m.horas_transito > m.media_prod * 1.5 AND m.horas_transito > 24.0)
         OR (m.n_prod <  2 AND m.n_cat  >= 3 AND m.horas_transito > m.media_cat  * 2.0 AND m.horas_transito > 48.0)
    )
      AND NOT EXISTS (
          SELECT 1
          FROM dbo.alerta AS a
          WHERE a.id_lote     = m.id_lote
            AND a.tipo_alerta = 'TransitoLongo'
            AND a.estado      = 'Ativo'
      );

    SET @criados = @criados + @@ROWCOUNT;

    SELECT
        @criados     AS alertas_criados,
        @atualizados AS alertas_atualizados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_resolver_alerta
    @id_alerta      INT,
    @nota_resolucao VARCHAR(300) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_user   INT         = dbo.fn_sessao_utilizador();
    DECLARE @perfil    VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_emp  INT         = dbo.fn_sessao_empresa();
    DECLARE @sess_loja INT         = dbo.fn_sessao_loja();
    DECLARE @is_dbo    BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @id_user IS NULL AND @is_dbo = 0
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    IF @perfil = 'Consumidor'
    BEGIN
        RAISERROR(N'O perfil Consumidor não pode resolver alertas.', 16, 1);
        RETURN;
    END

    IF @id_user IS NULL AND @is_dbo = 1
    BEGIN
        SELECT TOP (1) @id_user = id_utilizador
        FROM dbo.utilizador
        WHERE perfil = 'Administrador' AND ativo = 1
        ORDER BY id_utilizador ASC;
    END

    DECLARE @al_lote   INT;
    DECLARE @al_emp    INT;
    DECLARE @al_loja   INT;
    DECLARE @al_estado VARCHAR(15);
    DECLARE @lote_prod INT;

    SELECT
        @al_lote   = a.id_lote,
        @al_emp    = a.id_empresa,
        @al_loja   = a.id_loja,
        @al_estado = a.estado,
        @lote_prod = l.id_empresa_produtor
    FROM dbo.alerta AS a
    JOIN dbo.lote AS l ON l.id_lote = a.id_lote
    WHERE a.id_alerta = @id_alerta;

    IF @al_lote IS NULL
    BEGIN
        RAISERROR(N'Alerta inexistente (id_alerta = %d).', 16, 1, @id_alerta);
        RETURN;
    END

    IF @al_estado = 'Resolvido'
    BEGIN
        RAISERROR(N'O alerta #%d já se encontra resolvido.', 16, 1, @id_alerta);
        RETURN;
    END

    IF @is_dbo = 0 AND @perfil = 'Operador'
    BEGIN
        IF ISNULL(@al_emp, -1) <> @sess_emp
           AND @lote_prod <> @sess_emp
           AND NOT EXISTS (
               SELECT 1 FROM dbo.evento
               WHERE id_lote = @al_lote AND id_empresa = @sess_emp
           )
        BEGIN
            RAISERROR(N'Sem permissão para resolver alertas de lotes fora da sua empresa.', 16, 1);
            RETURN;
        END
    END

    IF @is_dbo = 0 AND @perfil = 'GestorLoja'
    BEGIN
        IF ISNULL(@al_loja, -1) <> @sess_loja
           AND NOT (
               @al_loja IS NULL
               AND EXISTS (
                   SELECT 1
                   FROM dbo.rececao_loja AS r
                   JOIN dbo.evento AS e ON e.id_evento = r.id_evento
                   WHERE e.id_lote = @al_lote AND r.id_loja = @sess_loja
               )
           )
        BEGIN
            RAISERROR(N'Sem permissão para resolver alertas de outra loja.', 16, 1);
            RETURN;
        END
    END

    BEGIN TRAN;
        UPDATE dbo.alerta
        SET estado                  = 'Resolvido',
            id_utilizador_resolucao = @id_user,
            data_hora_resolucao     = SYSDATETIME(),
            nota_resolucao          = NULLIF(LTRIM(RTRIM(@nota_resolucao)), '')
        WHERE id_alerta = @id_alerta;

        UPDATE dbo.notificacao
        SET lida              = 1,
            data_hora_leitura = SYSDATETIME()
        WHERE id_alerta     = @id_alerta
          AND id_utilizador = @id_user
          AND lida          = 0;
    COMMIT TRAN;

    SELECT
        id_alerta,
        estado,
        id_utilizador_resolucao,
        data_hora_resolucao,
        nota_resolucao
    FROM dbo.alerta
    WHERE id_alerta = @id_alerta;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_atualizar_pref_notificacoes
    @notificar_alertas_alta BIT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @id_user INT = dbo.fn_sessao_utilizador();
    IF @id_user IS NULL
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    UPDATE dbo.utilizador
    SET notificar_alertas_alta = @notificar_alertas_alta
    WHERE id_utilizador = @id_user;

    SELECT
        id_utilizador,
        username,
        notificar_alertas_alta
    FROM dbo.utilizador
    WHERE id_utilizador = @id_user;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_marcar_notificacao_lida
    @id_notificacao INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @id_user INT = dbo.fn_sessao_utilizador();
    IF @id_user IS NULL
    BEGIN
        RAISERROR(N'Sessão não autenticada.', 16, 1);
        RETURN;
    END

    UPDATE dbo.notificacao
    SET lida              = 1,
        data_hora_leitura = SYSDATETIME()
    WHERE id_utilizador = @id_user
      AND lida = 0
      AND (@id_notificacao IS NULL OR id_notificacao = @id_notificacao);

    SELECT @@ROWCOUNT AS notificacoes_marcadas;
END;
GO

/* ============================================================================
 * 8. GESTÃO DE UTILIZADORES (RF12 — APENAS ADMINISTRADOR)
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_criar_utilizador
    @username               VARCHAR(40),
    @nome                   VARCHAR(100),
    @password_hash          CHAR(64),
    @password_salt          CHAR(32),
    @iteracoes              INT         = 200000,
    @perfil                 VARCHAR(20),
    @id_empresa             INT         = NULL,
    @notificar_alertas_alta BIT         = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sess_perfil VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @is_dbo      BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @is_dbo = 0 AND ISNULL(@sess_perfil, '') <> 'Administrador'
    BEGIN
        RAISERROR(N'Apenas Administradores podem criar utilizadores.', 16, 1);
        RETURN;
    END

    SET @username = LTRIM(RTRIM(@username));
    SET @nome     = LTRIM(RTRIM(@nome));
    SET @perfil   = LTRIM(RTRIM(@perfil));

    IF LEN(@nome) = 0
    BEGIN
        RAISERROR(N'O nome do utilizador não pode ficar vazio.', 16, 1);
        RETURN;
    END

    IF @perfil = 'GestorLoja'
       AND NOT EXISTS (SELECT 1 FROM dbo.loja WHERE id_empresa = @id_empresa)
    BEGIN
        RAISERROR(N'Um GestorLoja tem de estar associado a uma empresa do tipo Loja.', 16, 1);
        RETURN;
    END

    IF @perfil = 'Operador'
       AND NOT EXISTS (SELECT 1 FROM dbo.empresa WHERE id_empresa = @id_empresa AND tipo_empresa <> 'Loja')
    BEGIN
        RAISERROR(N'Um Operador tem de estar associado a uma empresa fornecedora (não loja).', 16, 1);
        RETURN;
    END

    INSERT INTO dbo.utilizador (
        username, nome, password_hash, password_salt, iteracoes,
        perfil, id_empresa, ativo, notificar_alertas_alta
    )
    VALUES (
        @username, @nome, UPPER(@password_hash), UPPER(@password_salt), @iteracoes,
        @perfil, @id_empresa, 1, @notificar_alertas_alta
    );

    SELECT
        CAST(SCOPE_IDENTITY() AS INT) AS id_utilizador,
        @username                     AS username,
        @perfil                       AS perfil;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_atualizar_utilizador
    @id_utilizador          INT,
    @nome                   VARCHAR(100),
    @perfil                 VARCHAR(20),
    @id_empresa             INT          = NULL,
    @ativo                  BIT          = 1,
    @notificar_alertas_alta BIT          = 1,
    @password_hash          CHAR(64)     = NULL,
    @password_salt          CHAR(32)     = NULL,
    @iteracoes              INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sess_perfil VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @is_dbo      BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @is_dbo = 0 AND ISNULL(@sess_perfil, '') <> 'Administrador'
    BEGIN
        RAISERROR(N'Apenas Administradores podem alterar utilizadores.', 16, 1);
        RETURN;
    END

    SET @nome   = LTRIM(RTRIM(@nome));
    SET @perfil = LTRIM(RTRIM(@perfil));

    IF @nome IS NULL OR LEN(@nome) = 0
    BEGIN
        RAISERROR(N'O nome do utilizador é obrigatório.', 16, 1);
        RETURN;
    END

    IF NOT EXISTS (SELECT 1 FROM dbo.utilizador WHERE id_utilizador = @id_utilizador)
    BEGIN
        RAISERROR(N'Utilizador inexistente (id_utilizador = %d).', 16, 1, @id_utilizador);
        RETURN;
    END

    IF @perfil = 'GestorLoja'
       AND NOT EXISTS (SELECT 1 FROM dbo.loja WHERE id_empresa = @id_empresa)
    BEGIN
        RAISERROR(N'Um GestorLoja tem de estar associado a uma empresa do tipo Loja.', 16, 1);
        RETURN;
    END

    IF @perfil = 'Operador'
       AND NOT EXISTS (SELECT 1 FROM dbo.empresa WHERE id_empresa = @id_empresa AND tipo_empresa <> 'Loja')
    BEGIN
        RAISERROR(N'Um Operador tem de estar associado a uma empresa fornecedora (não loja).', 16, 1);
        RETURN;
    END

    IF @perfil IN ('Administrador', 'Consumidor')
        SET @id_empresa = NULL;

    UPDATE dbo.utilizador
    SET nome                   = @nome,
        perfil                 = @perfil,
        id_empresa             = @id_empresa,
        ativo                  = @ativo,
        notificar_alertas_alta = @notificar_alertas_alta,
        password_hash          = COALESCE(UPPER(@password_hash), password_hash),
        password_salt          = COALESCE(UPPER(@password_salt), password_salt),
        iteracoes              = COALESCE(@iteracoes, iteracoes)
    WHERE id_utilizador = @id_utilizador;

    SELECT id_utilizador, username, nome, perfil, id_empresa, ativo, notificar_alertas_alta
    FROM dbo.utilizador
    WHERE id_utilizador = @id_utilizador;
END;
GO

/* ============================================================================
 * 9. PROCEDIMENTOS DE IMPORTAÇÃO CSV (RF01 e RF05)
 *    - Delimitador ';', UTF-8 (CODEPAGE = '65001'), limpeza de CRLF (\r)
 *    - Datas/horas ISO com TRY_CONVERT(DATETIME2(0), ..., 126)
 *    - Documentos N:M partilhados em evento_documento
 *    - Vendas 1-a-1 associadas aos eventos Venda existentes sem duplicar blocos
 * ============================================================================ */

CREATE OR ALTER PROCEDURE dbo.sp_importar_produtos
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @is_admin BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 OR dbo.fn_sessao_perfil() = 'Administrador' THEN 1 ELSE 0 END;
    IF @is_admin = 0
    BEGIN
        RAISERROR(N'Apenas Administradores podem importar produtos.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_produtos;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_produtos FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    -- Limpeza de CR (\r) e espaços
    UPDATE dbo.stg_produtos
    SET codigo_ean    = LTRIM(RTRIM(REPLACE(ISNULL(codigo_ean, ''), CHAR(13), ''))),
        nome          = LTRIM(RTRIM(REPLACE(ISNULL(nome, ''), CHAR(13), ''))),
        categoria     = LTRIM(RTRIM(REPLACE(ISNULL(categoria, ''), CHAR(13), ''))),
        descricao     = NULLIF(LTRIM(RTRIM(REPLACE(ISNULL(descricao, ''), CHAR(13), ''))), ''),
        unidade       = LOWER(LTRIM(RTRIM(REPLACE(ISNULL(unidade, ''), CHAR(13), '')))),
        validade_dias = LTRIM(RTRIM(REPLACE(ISNULL(validade_dias, ''), CHAR(13), ''))),
        temp_min      = REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(temp_min, ''), CHAR(13), ''))), ',', '.'),
        temp_max      = REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(temp_max, ''), CHAR(13), ''))), ',', '.'),
        conservacao   = LTRIM(RTRIM(REPLACE(ISNULL(conservacao, ''), CHAR(13), '')));

    DECLARE @importados INT = 0;
    DECLARE @ignorados  INT = 0;
    DECLARE @rejeitados INT = 0;
    DECLARE @linha      INT = 1;

    DECLARE @ean VARCHAR(50), @nome VARCHAR(200), @cat VARCHAR(80), @desc VARCHAR(400),
            @uni VARCHAR(30), @val_s VARCHAR(30), @tmin_s VARCHAR(30), @tmax_s VARCHAR(30), @cons VARCHAR(250);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT codigo_ean, nome, categoria, descricao, unidade, validade_dias, temp_min, temp_max, conservacao
        FROM dbo.stg_produtos;

    OPEN cur;
    FETCH NEXT FROM cur INTO @ean, @nome, @cat, @desc, @uni, @val_s, @tmin_s, @tmax_s, @cons;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;
        DECLARE @val  SMALLINT     = TRY_CAST(@val_s  AS SMALLINT);
        DECLARE @tmin DECIMAL(5,2) = TRY_CAST(@tmin_s AS DECIMAL(5,2));
        DECLARE @tmax DECIMAL(5,2) = TRY_CAST(@tmax_s AS DECIMAL(5,2));
        DECLARE @err  VARCHAR(400) = NULL;

        IF dbo.fn_gs1_valido(@ean) <> 1
            SET @err = 'Código EAN-13 inválido (formato ou dígito de controlo GS1).';
        ELSE IF LEN(@nome) = 0
            SET @err = 'Nome do produto obrigatório.';
        ELSE IF @cat COLLATE Latin1_General_BIN2 NOT IN (
            CAST('Carne' AS VARCHAR(40)), CAST('Charcutaria' AS VARCHAR(40)),
            CAST('Fruta' AS VARCHAR(40)), CAST(N'Hortícolas' AS VARCHAR(40)),
            CAST(N'Lacticínios' AS VARCHAR(40)), CAST('Mercearia' AS VARCHAR(40)),
            CAST('Peixe' AS VARCHAR(40))
        )
            SET @err = CONCAT('Categoria não reconhecida: ', @cat);
        ELSE IF @uni NOT IN ('emb', 'kg', 'un')
            SET @err = CONCAT('Unidade inválida: ', @uni);
        ELSE IF @val IS NULL OR @val NOT BETWEEN 1 AND 3650
            SET @err = CONCAT('Validade em dias inválida: ', @val_s);
        ELSE IF @tmin IS NULL OR @tmax IS NULL OR @tmin > @tmax OR @tmin < -40 OR @tmax > 40
            SET @err = CONCAT('Intervalo de temperatura inválido: [', @tmin_s, ', ', @tmax_s, ']');

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'produtos.csv', @linha, 'codigo_ean', @ean, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE IF EXISTS (SELECT 1 FROM dbo.produto WHERE codigo_ean = @ean)
        BEGIN
            SET @ignorados = @ignorados + 1;
        END
        ELSE
        BEGIN
            DECLARE @id_cat INT = NULL;
            SELECT @id_cat = id_categoria FROM dbo.categoria WHERE nome = @cat;
            IF @id_cat IS NULL
            BEGIN
                INSERT INTO dbo.categoria (nome) VALUES (@cat);
                SET @id_cat = CAST(SCOPE_IDENTITY() AS INT);
            END

            INSERT INTO dbo.produto (
                codigo_ean, nome, id_categoria, descricao, unidade,
                validade_dias, conservacao, temp_min, temp_max, perecivel
            )
            VALUES (
                @ean, @nome, @id_cat, @desc, @uni,
                @val, @cons, @tmin, @tmax, CASE WHEN @val <= 30 THEN 1 ELSE 0 END
            );
            SET @importados = @importados + 1;
        END

        FETCH NEXT FROM cur INTO @ean, @nome, @cat, @desc, @uni, @val_s, @tmin_s, @tmax_s, @cons;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_importar_fornecedores
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @is_admin BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 OR dbo.fn_sessao_perfil() = 'Administrador' THEN 1 ELSE 0 END;
    IF @is_admin = 0
    BEGIN
        RAISERROR(N'Apenas Administradores podem importar fornecedores/empresas.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_fornecedores;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_fornecedores FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    UPDATE dbo.stg_fornecedores
    SET gln       = LTRIM(RTRIM(REPLACE(ISNULL(gln, ''), CHAR(13), ''))),
        id_fiscal = LTRIM(RTRIM(REPLACE(ISNULL(id_fiscal, ''), CHAR(13), ''))),
        nome      = LTRIM(RTRIM(REPLACE(ISNULL(nome, ''), CHAR(13), ''))),
        tipo      = LTRIM(RTRIM(REPLACE(ISNULL(tipo, ''), CHAR(13), ''))),
        pais      = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(pais, ''), CHAR(13), '')))),
        morada    = LTRIM(RTRIM(REPLACE(ISNULL(morada, ''), CHAR(13), ''))),
        cidade    = LTRIM(RTRIM(REPLACE(ISNULL(cidade, ''), CHAR(13), '')));

    DECLARE @importados INT = 0, @ignorados INT = 0, @rejeitados INT = 0, @linha INT = 1;
    DECLARE @gln VARCHAR(50), @idf VARCHAR(50), @nome VARCHAR(200), @tipo VARCHAR(50),
            @pais VARCHAR(20), @morada VARCHAR(250), @cidade VARCHAR(120);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT gln, id_fiscal, nome, tipo, pais, morada, cidade FROM dbo.stg_fornecedores;

    OPEN cur;
    FETCH NEXT FROM cur INTO @gln, @idf, @nome, @tipo, @pais, @morada, @cidade;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;
        DECLARE @err VARCHAR(400) = NULL;

        IF dbo.fn_gs1_valido(@gln) <> 1
            SET @err = 'GLN-13 inválido (formato ou dígito de controlo GS1).';
        ELSE IF @tipo COLLATE Latin1_General_BIN2 NOT IN ('Produtor', 'Transformador', 'Transportadora', 'Distribuidor', 'Loja')
            SET @err = CONCAT('Tipo de empresa inválido: ', @tipo);
        ELSE IF @pais COLLATE Latin1_General_BIN2 NOT LIKE '[A-Z][A-Z]'
            SET @err = CONCAT('Código de país inválido: ', @pais);
        ELSE IF @pais = 'PT' AND dbo.fn_nipc_pt_valido(@idf) <> 1
            SET @err = CONCAT('NIPC português inválido: ', @idf);
        ELSE IF LEN(@nome) = 0 OR LEN(@cidade) = 0 OR LEN(@morada) = 0
            SET @err = 'Nome, morada e cidade são obrigatórios.';

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'fornecedores.csv', @linha, 'gln', @gln, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE IF EXISTS (SELECT 1 FROM dbo.empresa WHERE gln = @gln)
        BEGIN
            SET @ignorados = @ignorados + 1;
        END
        ELSE
        BEGIN
            BEGIN TRY
                INSERT INTO dbo.empresa (gln, nome, id_fiscal, tipo_empresa, pais, morada, cidade)
                VALUES (@gln, @nome, @idf, @tipo, @pais, @morada, @cidade);
                SET @importados = @importados + 1;
            END TRY
            BEGIN CATCH
                INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
                VALUES (@exec_id, 'fornecedores.csv', @linha, 'gln', @gln, ERROR_MESSAGE());
                SET @rejeitados = @rejeitados + 1;
            END CATCH
        END

        FETCH NEXT FROM cur INTO @gln, @idf, @nome, @tipo, @pais, @morada, @cidade;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_importar_certificacoes
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @is_admin BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 OR dbo.fn_sessao_perfil() = 'Administrador' THEN 1 ELSE 0 END;
    IF @is_admin = 0
    BEGIN
        RAISERROR(N'Apenas Administradores podem importar certificações.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_certificacoes;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_certificacoes FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    UPDATE dbo.stg_certificacoes
    SET gln          = LTRIM(RTRIM(REPLACE(ISNULL(gln, ''), CHAR(13), ''))),
        certificacao = LTRIM(RTRIM(REPLACE(ISNULL(certificacao, ''), CHAR(13), ''))),
        organismo    = LTRIM(RTRIM(REPLACE(ISNULL(organismo, ''), CHAR(13), ''))),
        numero       = LTRIM(RTRIM(REPLACE(ISNULL(numero, ''), CHAR(13), ''))),
        validade     = LTRIM(RTRIM(REPLACE(ISNULL(validade, ''), CHAR(13), '')));

    DECLARE @importados INT = 0, @ignorados INT = 0, @rejeitados INT = 0, @linha INT = 1;
    DECLARE @gln VARCHAR(50), @cert VARCHAR(120), @org VARCHAR(150), @num VARCHAR(80), @val_s VARCHAR(30);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT gln, certificacao, organismo, numero, validade FROM dbo.stg_certificacoes;

    OPEN cur;
    FETCH NEXT FROM cur INTO @gln, @cert, @org, @num, @val_s;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;
        DECLARE @id_emp INT  = (SELECT id_empresa FROM dbo.empresa WHERE gln = @gln);
        DECLARE @dval   DATE = TRY_CONVERT(DATE, @val_s, 23);
        DECLARE @err    VARCHAR(400) = NULL;

        IF @id_emp IS NULL
            SET @err = CONCAT('GLN de empresa não encontrado: ', @gln);
        ELSE IF LEN(@cert) = 0 OR LEN(@org) = 0 OR LEN(@num) = 0
            SET @err = 'Certificação, organismo e número são obrigatórios.';
        ELSE IF @dval IS NULL
            SET @err = CONCAT('Data de validade inválida: ', @val_s);

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'certificacoes.csv', @linha, 'numero', @num, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE IF EXISTS (SELECT 1 FROM dbo.certificacao WHERE organismo = @org AND numero = @num)
        BEGIN
            SET @ignorados = @ignorados + 1;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.certificacao (id_empresa, nome_certificacao, organismo, numero, data_emissao, data_validade)
            VALUES (@id_emp, LEFT(@cert, 50), LEFT(@org, 100), LEFT(@num, 50), NULL, @dval);
            SET @importados = @importados + 1;
        END

        FETCH NEXT FROM cur INTO @gln, @cert, @org, @num, @val_s;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_importar_lojas
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @is_admin BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 OR dbo.fn_sessao_perfil() = 'Administrador' THEN 1 ELSE 0 END;
    IF @is_admin = 0
    BEGIN
        RAISERROR(N'Apenas Administradores podem importar lojas.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_lojas;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_lojas FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    UPDATE dbo.stg_lojas
    SET codigo_loja = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(codigo_loja, ''), CHAR(13), '')))),
        gln         = LTRIM(RTRIM(REPLACE(ISNULL(gln, ''), CHAR(13), ''))),
        cidade      = LTRIM(RTRIM(REPLACE(ISNULL(cidade, ''), CHAR(13), ''))),
        responsavel = LTRIM(RTRIM(REPLACE(ISNULL(responsavel, ''), CHAR(13), '')));

    DECLARE @importados INT = 0, @ignorados INT = 0, @rejeitados INT = 0, @linha INT = 1;
    DECLARE @cod VARCHAR(30), @gln VARCHAR(50), @cid VARCHAR(120), @resp VARCHAR(150);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT codigo_loja, gln, cidade, responsavel FROM dbo.stg_lojas;

    OPEN cur;
    FETCH NEXT FROM cur INTO @cod, @gln, @cid, @resp;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;
        DECLARE @id_emp INT = (SELECT id_empresa FROM dbo.empresa WHERE gln = @gln AND tipo_empresa = 'Loja');
        DECLARE @err    VARCHAR(400) = NULL;

        IF @cod COLLATE Latin1_General_BIN2 NOT LIKE '[A-Z][A-Z][A-Z][0-9][0-9]'
            SET @err = CONCAT('Código de loja inválido (esperado AAA00, ex.: LIS01): ', @cod);
        ELSE IF @id_emp IS NULL
            SET @err = CONCAT('GLN não encontrado em empresa com tipo Loja: ', @gln);
        ELSE IF LEN(@resp) = 0
            SET @err = 'Responsável da loja obrigatório.';

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'lojas.csv', @linha, 'codigo_loja', @cod, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE IF EXISTS (SELECT 1 FROM dbo.loja WHERE codigo_loja = @cod OR id_empresa = @id_emp)
        BEGIN
            SET @ignorados = @ignorados + 1;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.loja (id_empresa, codigo_loja, responsavel)
            VALUES (@id_emp, @cod, LEFT(@resp, 100));
            SET @importados = @importados + 1;
        END

        FETCH NEXT FROM cur INTO @cod, @gln, @cid, @resp;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_importar_lotes
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @is_admin BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 OR dbo.fn_sessao_perfil() = 'Administrador' THEN 1 ELSE 0 END;
    IF @is_admin = 0
    BEGIN
        RAISERROR(N'Apenas Administradores podem importar lotes em massa.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();
    DECLARE @uid INT = COALESCE(
        dbo.fn_sessao_utilizador(),
        (SELECT TOP (1) id_utilizador FROM dbo.utilizador WHERE perfil = 'Administrador' AND ativo = 1 ORDER BY id_utilizador)
    );

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_lotes;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_lotes FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    UPDATE dbo.stg_lotes
    SET codigo_lote   = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(codigo_lote, ''), CHAR(13), '')))),
        codigo_ean    = LTRIM(RTRIM(REPLACE(ISNULL(codigo_ean, ''), CHAR(13), ''))),
        data_producao = LTRIM(RTRIM(REPLACE(ISNULL(data_producao, ''), CHAR(13), ''))),
        data_validade = LTRIM(RTRIM(REPLACE(ISNULL(data_validade, ''), CHAR(13), ''))),
        quantidade    = REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(quantidade, ''), CHAR(13), ''))), ',', '.'),
        pais_origem   = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(pais_origem, ''), CHAR(13), '')))),
        gln_produtor  = LTRIM(RTRIM(REPLACE(ISNULL(gln_produtor, ''), CHAR(13), '')));

    DECLARE @importados INT = 0, @ignorados INT = 0, @rejeitados INT = 0, @linha INT = 1;
    DECLARE @cod VARCHAR(50), @ean VARCHAR(50), @dp_s VARCHAR(30), @dv_s VARCHAR(30),
            @qtd_s VARCHAR(30), @pais VARCHAR(20), @gln VARCHAR(50);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT codigo_lote, codigo_ean, data_producao, data_validade, quantidade, pais_origem, gln_produtor
        FROM dbo.stg_lotes;

    OPEN cur;
    FETCH NEXT FROM cur INTO @cod, @ean, @dp_s, @dv_s, @qtd_s, @pais, @gln;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;
        DECLARE @id_prod INT           = (SELECT id_produto FROM dbo.produto WHERE codigo_ean = @ean);
        DECLARE @id_emp  INT           = (SELECT id_empresa FROM dbo.empresa WHERE gln = @gln);
        DECLARE @dp      DATE          = TRY_CONVERT(DATE, @dp_s, 23);
        DECLARE @dv      DATE          = TRY_CONVERT(DATE, @dv_s, 23);
        DECLARE @qtd     DECIMAL(12,3) = TRY_CAST(@qtd_s AS DECIMAL(12,3));
        DECLARE @err     VARCHAR(400)  = NULL;

        IF @id_prod IS NULL
            SET @err = CONCAT('EAN de produto não encontrado: ', @ean);
        ELSE IF @id_emp IS NULL
            SET @err = CONCAT('GLN do produtor não encontrado: ', @gln);
        ELSE IF @dp IS NULL OR @dv IS NULL OR @dv < @dp
            SET @err = CONCAT('Datas de produção/validade inválidas: ', @dp_s, ' / ', @dv_s);
        ELSE IF @qtd IS NULL OR @qtd <= 0
            SET @err = CONCAT('Quantidade inválida: ', @qtd_s);
        ELSE IF @pais COLLATE Latin1_General_BIN2 NOT LIKE '[A-Z][A-Z]'
            SET @err = CONCAT('País de origem inválido: ', @pais);

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'lotes.csv', @linha, 'codigo_lote', @cod, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE IF EXISTS (SELECT 1 FROM dbo.lote WHERE codigo_lote = @cod)
        BEGIN
            SET @ignorados = @ignorados + 1;
        END
        ELSE
        BEGIN
            EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = @uid;
            EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = N'Importação inicial de lote (CSV)';

            INSERT INTO dbo.lote (
                codigo_lote, id_produto, id_empresa_produtor,
                data_producao, data_validade, quantidade_inicial,
                pais_origem, estado, id_utilizador_registo
            )
            VALUES (@cod, @id_prod, @id_emp, @dp, @dv, @qtd, @pais, 'Disponivel', @uid);

            EXEC sys.sp_set_session_context @key = N'motivo_estado_lote', @value = NULL;
            EXEC sys.sp_set_session_context @key = N'utilizador_acao',    @value = NULL;
            SET @importados = @importados + 1;
        END

        FETCH NEXT FROM cur INTO @cod, @ean, @dp_s, @dv_s, @qtd_s, @pais, @gln;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_importar_eventos
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @perfil   VARCHAR(20) = dbo.fn_sessao_perfil();
    DECLARE @sess_emp INT         = dbo.fn_sessao_empresa();
    DECLARE @is_dbo   BIT         = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 THEN 1 ELSE 0 END;

    IF @is_dbo = 0 AND ISNULL(@perfil, '') NOT IN ('Administrador', 'Operador')
    BEGIN
        RAISERROR(N'Apenas Administradores ou Operadores podem importar eventos.', 16, 1);
        RETURN;
    END

    IF @caminho_ficheiro IS NOT NULL AND @is_dbo = 0 AND ISNULL(@perfil, '') <> 'Administrador'
    BEGIN
        RAISERROR(N'A leitura direta de ficheiro no servidor (BULK INSERT) é exclusiva de Administradores; utilize stg_eventos.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_eventos;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_eventos FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    UPDATE dbo.stg_eventos
    SET codigo_lote     = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(codigo_lote, ''), CHAR(13), '')))),
        ordem           = LTRIM(RTRIM(REPLACE(ISNULL(ordem, ''), CHAR(13), ''))),
        tipo_evento     = LTRIM(RTRIM(REPLACE(ISNULL(tipo_evento, ''), CHAR(13), ''))),
        data_hora       = LTRIM(RTRIM(REPLACE(ISNULL(data_hora, ''), CHAR(13), ''))),
        gln_entidade    = LTRIM(RTRIM(REPLACE(ISNULL(gln_entidade, ''), CHAR(13), ''))),
        localizacao     = LTRIM(RTRIM(REPLACE(ISNULL(localizacao, ''), CHAR(13), ''))),
        latitude        = NULLIF(REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(latitude, ''), CHAR(13), ''))), ',', '.'), ''),
        longitude       = NULLIF(REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(longitude, ''), CHAR(13), ''))), ',', '.'), ''),
        temperatura     = NULLIF(REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(temperatura, ''), CHAR(13), ''))), ',', '.'), ''),
        documento_tipo  = NULLIF(LTRIM(RTRIM(REPLACE(ISNULL(documento_tipo, ''), CHAR(13), ''))), ''),
        documento_ref   = NULLIF(LTRIM(RTRIM(REPLACE(ISNULL(documento_ref, ''), CHAR(13), ''))), ''),
        ordem_corrigida = NULLIF(LTRIM(RTRIM(REPLACE(ISNULL(ordem_corrigida, ''), CHAR(13), ''))), ''),
        observacoes     = NULLIF(LTRIM(RTRIM(REPLACE(ISNULL(observacoes, ''), CHAR(13), ''))), '');

    DECLARE @importados INT = 0, @ignorados INT = 0, @rejeitados INT = 0, @linha INT = 1;

    DECLARE @clote VARCHAR(50), @ord_s VARCHAR(30), @tipo VARCHAR(50), @dh_s VARCHAR(50),
            @gln VARCHAR(50), @loc VARCHAR(250), @lat_s VARCHAR(40), @lon_s VARCHAR(40),
            @tmp_s VARCHAR(40), @dtipo VARCHAR(50), @dref VARCHAR(100), @ocorr_s VARCHAR(30),
            @obs VARCHAR(400);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT
            codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao,
            latitude, longitude, temperatura, documento_tipo, documento_ref,
            ordem_corrigida, observacoes
        FROM dbo.stg_eventos
        ORDER BY codigo_lote ASC, ISNULL(TRY_CAST(ordem AS INT), 2147483647) ASC;

    OPEN cur;
    FETCH NEXT FROM cur INTO @clote, @ord_s, @tipo, @dh_s, @gln, @loc, @lat_s, @lon_s,
                             @tmp_s, @dtipo, @dref, @ocorr_s, @obs;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;
        DECLARE @id_lote INT           = NULL;
        DECLARE @dprod   DATE          = NULL;
        DECLARE @id_emp  INT           = NULL;
        DECLARE @ord     INT           = TRY_CAST(@ord_s AS INT);
        DECLARE @dh      DATETIME2(0)  = TRY_CONVERT(DATETIME2(0), @dh_s, 126);
        DECLARE @lat     DECIMAL(9,6)  = CASE WHEN @lat_s IS NULL THEN NULL ELSE TRY_CAST(@lat_s AS DECIMAL(9,6)) END;
        DECLARE @lon     DECIMAL(9,6)  = CASE WHEN @lon_s IS NULL THEN NULL ELSE TRY_CAST(@lon_s AS DECIMAL(9,6)) END;
        DECLARE @tmp     DECIMAL(6,2)  = CASE WHEN @tmp_s IS NULL THEN NULL ELSE TRY_CAST(@tmp_s AS DECIMAL(6,2)) END;
        DECLARE @ocorr   INT           = CASE WHEN @ocorr_s IS NULL THEN NULL ELSE TRY_CAST(@ocorr_s AS INT) END;
        DECLARE @id_corr INT           = NULL;
        DECLARE @origem  VARCHAR(150)  = NULL;
        DECLARE @destino VARCHAR(150)  = NULL;
        DECLARE @motivo  VARCHAR(300)  = NULL;
        DECLARE @err     VARCHAR(400)  = NULL;

        SELECT @id_lote = id_lote, @dprod = data_producao FROM dbo.lote WHERE codigo_lote = @clote;
        SELECT @id_emp  = id_empresa FROM dbo.empresa WHERE gln = @gln;

        IF @id_lote IS NULL
            SET @err = CONCAT('Lote inexistente: ', @clote);
        ELSE IF @ord IS NULL OR @ord < 1
            SET @err = CONCAT('Ordem de evento inválida: ', @ord_s);
        ELSE IF @tipo COLLATE Latin1_General_BIN2 NOT IN (
            'Captura', 'Producao', 'Transformacao', 'Transporte', 'Recepcao',
            'Armazenamento', 'Embalamento', 'Expedicao', 'Venda', 'Recolha', 'Correcao'
        )
            SET @err = CONCAT('Tipo de evento inválido: ', @tipo);
        ELSE IF @dh IS NULL
            SET @err = CONCAT('Data/hora ISO inválida (esperado YYYY-MM-DDTHH:MM:SS): ', @dh_s);
        ELSE IF CAST(@dh AS DATE) < @dprod
            SET @err = CONCAT('Data/hora do evento (', @dh_s, ') anterior à data de produção do lote (', CONVERT(VARCHAR(10), @dprod, 23), ').');
        ELSE IF @id_emp IS NULL
            SET @err = CONCAT('GLN de entidade inexistente: ', @gln);
        ELSE IF @perfil = 'Operador' AND @id_emp <> @sess_emp
            SET @err = CONCAT('Operador não pode importar eventos em nome de outra empresa (GLN ', @gln, ').');
        ELSE IF LEN(@loc) = 0
            SET @err = 'Localização obrigatória.';
        ELSE IF (@lat_s IS NOT NULL AND @lat IS NULL) OR (@lon_s IS NOT NULL AND @lon IS NULL)
            SET @err = 'Coordenadas geográficas não numéricas.';
        ELSE IF (@lat IS NULL AND @lon IS NOT NULL) OR (@lat IS NOT NULL AND @lon IS NULL)
            SET @err = 'Latitude e longitude devem ser fornecidas em par.';
        ELSE IF @lat IS NOT NULL AND (@lat < -90.000000 OR @lat > 90.000000 OR @lon < -180.000000 OR @lon > 180.000000)
            SET @err = CONCAT('Coordenadas fora dos limites válidos (lat=', @lat_s, ', lon=', @lon_s, ').');
        ELSE IF @tmp_s IS NOT NULL AND (@tmp IS NULL OR @tmp < -60.00 OR @tmp > 60.00)
            SET @err = CONCAT('Temperatura inválida: ', @tmp_s);
        ELSE IF (@dtipo IS NOT NULL AND @dref IS NULL) OR (@dtipo IS NULL AND @dref IS NOT NULL)
            SET @err = 'Documento incompleto: tipo e referência são ambos obrigatórios.';
        ELSE IF @dtipo IS NOT NULL AND @dtipo COLLATE Latin1_General_BIN2 NOT IN (
            'ANL', 'AWB', 'BL', 'CC', 'CERT', 'CF', 'CMR', 'CS',
            'DAU', 'DSCE', 'FT', 'GCA', 'GR', 'NF', 'RASFF', 'Outro'
        )
            SET @err = CONCAT('Código de documento inválido: ', @dtipo);
        ELSE IF @tipo = 'Correcao'
        BEGIN
            IF @ocorr IS NULL
                SET @err = 'Evento Correcao exige ordem_corrigida válida.';
            ELSE IF @obs IS NULL OR LEN(@obs) = 0
                SET @err = 'Evento Correcao exige motivo nas observações.';
            ELSE
            BEGIN
                SELECT @id_corr = id_evento
                FROM dbo.evento
                WHERE id_lote = @id_lote AND ordem_lote = @ocorr;

                IF @id_corr IS NULL
                    SET @err = CONCAT('Evento corrigido (ordem ', @ocorr_s, ') não encontrado no lote ', @clote, '.');
                ELSE
                    SET @motivo = LEFT(@obs, 300);
            END
        END

        -- Extrai origem/destino em Transporte quando observacoes contém '→'
        IF @err IS NULL AND @tipo = 'Transporte' AND @obs IS NOT NULL AND CHARINDEX(CAST(N'→' AS VARCHAR(4)), @obs) > 0
        BEGIN
            DECLARE @pos_seta INT = CHARINDEX(CAST(N'→' AS VARCHAR(4)), @obs);
            SET @origem  = NULLIF(LTRIM(RTRIM(LEFT(@obs, @pos_seta - 1))), '');
            SET @destino = NULLIF(LTRIM(RTRIM(SUBSTRING(@obs, @pos_seta + 1, LEN(@obs)))), '');
        END

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'eventos.csv', @linha, 'codigo_lote', @clote, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE IF EXISTS (SELECT 1 FROM dbo.evento WHERE id_lote = @id_lote AND ordem_lote = @ord)
        BEGIN
            SET @ignorados = @ignorados + 1;
        END
        ELSE
        BEGIN
            BEGIN TRY
                EXEC dbo.sp_registar_evento
                    @id_lote              = @id_lote,
                    @tipo_evento          = @tipo,
                    @data_hora            = @dh,
                    @localizacao          = @loc,
                    @latitude             = @lat,
                    @longitude            = @lon,
                    @temperatura          = @tmp,
                    @origem               = @origem,
                    @destino              = @destino,
                    @id_evento_corrigido  = @id_corr,
                    @motivo_correcao      = @motivo,
                    @observacoes          = @obs,
                    @id_empresa           = @id_emp,
                    @ordem_lote           = @ord,
                    @tipo_documento       = @dtipo,
                    @referencia_documento = @dref,
                    @criar_rececao_auto   = 1,
                    @emitir_resultado     = 0;

                SET @importados = @importados + 1;
            END TRY
            BEGIN CATCH
                INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
                VALUES (@exec_id, 'eventos.csv', @linha, 'codigo_lote', @clote, ERROR_MESSAGE());
                SET @rejeitados = @rejeitados + 1;
            END CATCH
        END

        FETCH NEXT FROM cur INTO @clote, @ord_s, @tipo, @dh_s, @gln, @loc, @lat_s, @lon_s,
                                 @tmp_s, @dtipo, @dref, @ocorr_s, @obs;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_importar_vendas
    @caminho_ficheiro NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @is_admin BIT = CASE WHEN ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1 OR dbo.fn_sessao_perfil() = 'Administrador' THEN 1 ELSE 0 END;
    IF @is_admin = 0
    BEGIN
        RAISERROR(N'Apenas Administradores podem importar vendas em massa.', 16, 1);
        RETURN;
    END

    DECLARE @exec_id UNIQUEIDENTIFIER = NEWID();

    IF @caminho_ficheiro IS NOT NULL
    BEGIN
        TRUNCATE TABLE dbo.stg_vendas;
        DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT dbo.stg_vendas FROM N'''
            + REPLACE(@caminho_ficheiro, N'''', N'''''')
            + N''' WITH (FIELDTERMINATOR = '';'', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, CODEPAGE = ''65001'', TABLOCK);';
        EXEC sys.sp_executesql @sql;
    END

    UPDATE dbo.stg_vendas
    SET codigo_lote    = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(codigo_lote, ''), CHAR(13), '')))),
        codigo_loja    = UPPER(LTRIM(RTRIM(REPLACE(ISNULL(codigo_loja, ''), CHAR(13), '')))),
        data_hora      = LTRIM(RTRIM(REPLACE(ISNULL(data_hora, ''), CHAR(13), ''))),
        quantidade     = REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(quantidade, ''), CHAR(13), ''))), ',', '.'),
        preco_unitario = REPLACE(LTRIM(RTRIM(REPLACE(ISNULL(preco_unitario, ''), CHAR(13), ''))), ',', '.');

    DECLARE @importados INT = 0, @ignorados INT = 0, @rejeitados INT = 0, @linha INT = 1;
    DECLARE @clote VARCHAR(50), @cloja VARCHAR(30), @dh_s VARCHAR(50), @qtd_s VARCHAR(30), @pr_s VARCHAR(30);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT codigo_lote, codigo_loja, data_hora, quantidade, preco_unitario
        FROM dbo.stg_vendas
        ORDER BY codigo_lote ASC, data_hora ASC, codigo_loja ASC;

    OPEN cur;
    FETCH NEXT FROM cur INTO @clote, @cloja, @dh_s, @qtd_s, @pr_s;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @linha = @linha + 1;

        DECLARE @id_lote    INT           = NULL;
        DECLARE @estado     VARCHAR(15)   = NULL;
        DECLARE @id_loja    INT           = NULL;
        DECLARE @id_emp_lj  INT           = NULL;
        DECLARE @dh         DATETIME2(0)  = TRY_CONVERT(DATETIME2(0), @dh_s, 126);
        DECLARE @qtd        DECIMAL(12,3) = TRY_CAST(@qtd_s AS DECIMAL(12,3));
        DECLARE @preco      DECIMAL(10,2) = TRY_CAST(@pr_s  AS DECIMAL(10,2));
        DECLARE @err        VARCHAR(400)  = NULL;

        SELECT @id_lote = id_lote, @estado = estado FROM dbo.lote WHERE codigo_lote = @clote;
        SELECT @id_loja = id_loja, @id_emp_lj = id_empresa FROM dbo.loja WHERE codigo_loja = @cloja;

        IF @id_lote IS NULL
            SET @err = CONCAT('Lote inexistente: ', @clote);
        ELSE IF @estado = 'Recolhido'
            SET @err = CONCAT('Venda recusada: lote recolhido (', @clote, ').');
        ELSE IF @id_loja IS NULL
            SET @err = CONCAT('Loja inexistente: ', @cloja);
        ELSE IF @dh IS NULL
            SET @err = CONCAT('Data/hora ISO inválida: ', @dh_s);
        ELSE IF @qtd IS NULL OR @qtd <= 0
            SET @err = CONCAT('Quantidade inválida: ', @qtd_s);
        ELSE IF @preco IS NULL OR @preco <= 0
            SET @err = CONCAT('Preço unitário inválido: ', @pr_s);

        IF @err IS NOT NULL
        BEGIN
            INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
            VALUES (@exec_id, 'vendas.csv', @linha, 'codigo_lote', @clote, @err);
            SET @rejeitados = @rejeitados + 1;
        END
        ELSE
        BEGIN
            -- Associação 1-a-1 ao evento 'Venda' já existente (sem duplicar eventos nem blocos)
            DECLARE @id_ev_venda INT = NULL;

            SELECT TOP (1) @id_ev_venda = e.id_evento
            FROM dbo.evento AS e
            WHERE e.id_lote     = @id_lote
              AND e.tipo_evento = 'Venda'
              AND e.id_empresa  = @id_emp_lj
              AND e.data_hora   = @dh
            ORDER BY e.id_evento ASC;

            IF @id_ev_venda IS NOT NULL
            BEGIN
                IF EXISTS (SELECT 1 FROM dbo.venda WHERE id_evento = @id_ev_venda)
                BEGIN
                    SET @ignorados = @ignorados + 1;
                END
                ELSE
                BEGIN
                    BEGIN TRY
                        INSERT INTO dbo.venda (id_evento, id_loja, quantidade, preco_unitario)
                        VALUES (@id_ev_venda, @id_loja, @qtd, @preco);
                        SET @importados = @importados + 1;
                    END TRY
                    BEGIN CATCH
                        INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
                        VALUES (@exec_id, 'vendas.csv', @linha, 'codigo_lote', @clote, ERROR_MESSAGE());
                        SET @rejeitados = @rejeitados + 1;
                    END CATCH
                END
            END
            ELSE
            BEGIN
                -- Caso seja uma venda nova sem evento prévio em eventos.csv, regista venda + evento + bloco
                BEGIN TRY
                    EXEC dbo.sp_registar_venda
                        @id_lote        = @id_lote,
                        @data_hora      = @dh,
                        @quantidade     = @qtd,
                        @preco_unitario = @preco,
                        @id_loja        = @id_loja;
                    SET @importados = @importados + 1;
                END TRY
                BEGIN CATCH
                    INSERT INTO dbo.erro_importacao (id_execucao, ficheiro, linha, campo, valor, motivo)
                    VALUES (@exec_id, 'vendas.csv', @linha, 'codigo_lote', @clote, ERROR_MESSAGE());
                    SET @rejeitados = @rejeitados + 1;
                END CATCH
            END
        END

        FETCH NEXT FROM cur INTO @clote, @cloja, @dh_s, @qtd_s, @pr_s;
    END

    CLOSE cur;
    DEALLOCATE cur;

    SELECT @exec_id AS id_execucao, @importados AS importados, @ignorados AS ignorados_duplicados, @rejeitados AS rejeitados;
END;
GO

PRINT N'03_procedures.sql concluído: autenticação, lotes, eventos/BookLedger, documentos N:M, lojas, validação, alertas e importação CSV criados.';
GO
