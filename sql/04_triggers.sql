/* ============================================================================
 * 04_triggers.sql
 * Triggers de imutabilidade (BookLedger), integridade de vendas/receções,
 * alertas automáticos (Secção 11), notificações e histórico de estado de lotes.
 * SGBD: Microsoft SQL Server 2019+ (RastreabilidadeBD, colação UTF-8)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * 1. IMUTABILIDADE DO BOOKLEDGER (RNF02 — BLOCOS E EVENTOS SELADOS)
 * ============================================================================ */

CREATE OR ALTER TRIGGER dbo.trg_bloco_imutavel
ON dbo.bloco
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    RAISERROR(
        N'Violação de imutabilidade (BookLedger): não é permitido alterar nem eliminar blocos selados. Registe um novo evento de Correcao.',
        16, 1
    );
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_evento_imutavel
ON dbo.evento
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    RAISERROR(
        N'Violação de imutabilidade (BookLedger): eventos registados não podem ser alterados nem eliminados. Crie um novo evento do tipo Correcao.',
        16, 1
    );
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
END;
GO

/* ============================================================================
 * 2. PROTEÇÃO DIRETA CONTRA VENDA DE LOTES RECOLHIDOS E CONSISTÊNCIA 3FN
 * ============================================================================ */

CREATE OR ALTER TRIGGER dbo.trg_evento_venda_recolhido
ON dbo.evento
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM INSERTED WHERE tipo_evento = 'Venda') RETURN;

    IF EXISTS (
        SELECT 1
        FROM INSERTED AS i
        JOIN dbo.lote AS l ON l.id_lote = i.id_lote
        WHERE i.tipo_evento = 'Venda'
          AND l.estado = 'Recolhido'
    )
    BEGIN
        RAISERROR(N'Operação bloqueada: é proibido registar um evento de Venda para um lote recolhido do mercado.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_rececao_validar
ON dbo.rececao_loja
AFTER INSERT
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    -- Garante coerência 3FN: a loja tem de coincidir com a empresa do evento
    IF EXISTS (
        SELECT 1
        FROM INSERTED AS i
        JOIN dbo.evento AS e  ON e.id_evento = i.id_evento
        JOIN dbo.loja   AS lj ON lj.id_loja  = i.id_loja
        WHERE lj.id_empresa <> e.id_empresa
    )
    BEGIN
        RAISERROR(N'Inconsistência de dados: a loja da receção não coincide com a empresa do evento.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- Impede receção em loja de lote já recolhido
    IF EXISTS (
        SELECT 1
        FROM INSERTED AS i
        JOIN dbo.evento AS e ON e.id_evento = i.id_evento
        JOIN dbo.lote   AS l ON l.id_lote   = e.id_lote
        WHERE l.estado = 'Recolhido'
    )
    BEGIN
        RAISERROR(N'Operação bloqueada: não é permitido registar receção em loja de um lote recolhido.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_venda_validar
ON dbo.venda
AFTER INSERT
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    -- 1) Coerência 3FN: loja da venda = empresa do evento
    IF EXISTS (
        SELECT 1
        FROM INSERTED AS i
        JOIN dbo.evento AS e  ON e.id_evento = i.id_evento
        JOIN dbo.loja   AS lj ON lj.id_loja  = i.id_loja
        WHERE lj.id_empresa <> e.id_empresa
    )
    BEGIN
        RAISERROR(N'Inconsistência de dados: a loja da venda não coincide com a empresa do evento.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2) Proibido vender lote recolhido (defesa direta na tabela dbo.venda)
    IF EXISTS (
        SELECT 1
        FROM INSERTED AS i
        JOIN dbo.evento AS e ON e.id_evento = i.id_evento
        JOIN dbo.lote   AS l ON l.id_lote   = e.id_lote
        WHERE l.estado = 'Recolhido'
    )
    BEGIN
        RAISERROR(N'Venda recusada pelo trigger: é proibido vender unidades de um lote recolhido do mercado.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 3) Exige receção prévia do lote na loja
    IF EXISTS (
        SELECT 1
        FROM INSERTED AS i
        JOIN dbo.evento AS e ON e.id_evento = i.id_evento
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.rececao_loja AS r
            JOIN dbo.evento       AS er ON er.id_evento = r.id_evento
            WHERE er.id_lote = e.id_lote
              AND r.id_loja  = i.id_loja
        )
    )
    BEGIN
        RAISERROR(N'Venda recusada pelo trigger: o lote ainda não foi recebido nesta loja.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 4) Total vendido no lote não pode exceder quantidade_inicial
    IF EXISTS (
        SELECT 1
        FROM (
            SELECT DISTINCT e.id_lote
            FROM INSERTED AS i
            JOIN dbo.evento AS e ON e.id_evento = i.id_evento
        ) AS afetados
        JOIN dbo.lote AS l ON l.id_lote = afetados.id_lote
        CROSS APPLY (
            SELECT ISNULL(SUM(v.quantidade), 0) AS total_vendido
            FROM dbo.venda  AS v
            JOIN dbo.evento AS ev ON ev.id_evento = v.id_evento
            WHERE ev.id_lote = l.id_lote
        ) AS s
        WHERE s.total_vendido > l.quantidade_inicial
    )
    BEGIN
        RAISERROR(N'Venda recusada pelo trigger: a quantidade total vendida excede a quantidade inicial do lote.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 5) Quando a loja tem receções com quantidade explícita, valida stock da loja
    IF EXISTS (
        SELECT 1
        FROM (
            SELECT DISTINCT e.id_lote, i.id_loja
            FROM INSERTED AS i
            JOIN dbo.evento AS e ON e.id_evento = i.id_evento
        ) AS pares
        CROSS APPLY (
            SELECT
                SUM(CASE WHEN r.quantidade IS NULL THEN 1 ELSE 0 END) AS sem_qtd,
                ISNULL(SUM(r.quantidade), 0)                          AS qtd_recebida
            FROM dbo.rececao_loja AS r
            JOIN dbo.evento       AS er ON er.id_evento = r.id_evento
            WHERE er.id_lote = pares.id_lote
              AND r.id_loja  = pares.id_loja
        ) AS rec
        CROSS APPLY (
            SELECT ISNULL(SUM(v.quantidade), 0) AS qtd_vendida
            FROM dbo.venda  AS v
            JOIN dbo.evento AS ev ON ev.id_evento = v.id_evento
            WHERE ev.id_lote = pares.id_lote
              AND v.id_loja  = pares.id_loja
        ) AS vnd
        WHERE rec.sem_qtd = 0
          AND vnd.qtd_vendida > rec.qtd_recebida
    )
    BEGIN
        RAISERROR(N'Venda recusada pelo trigger: quantidade vendida excede a quantidade recebida nesta loja.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

/* ============================================================================
 * 3. ALERTAS AUTOMÁTICOS EM EVENTOS (SECÇÃO 11 — RF07)
 *    - Quebra da cadeia de frio (> 30 min fora de [temp_min, temp_max]):
 *        * 2+ leituras consecutivas fora do intervalo (> 30 min), OU
 *        * 1 leitura fora + recuperação > 30 min depois;
 *        * escala automaticamente de nível 3 -> 4 se o desvio ou duração agravar.
 *    - Atraso > 24 h em produto perecível após QUALQUER etapa operacional.
 * ============================================================================ */

CREATE OR ALTER TRIGGER dbo.trg_evento_alertas_automaticos
ON dbo.evento
AFTER INSERT
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    DECLARE @id_evento   INT;
    DECLARE @id_lote     INT;
    DECLARE @tipo_evento VARCHAR(20);
    DECLARE @data_hora   DATETIME2(0);
    DECLARE @id_empresa  INT;
    DECLARE @temp        DECIMAL(6,2);
    DECLARE @codigo_lote VARCHAR(30);
    DECLARE @temp_min    DECIMAL(5,2);
    DECLARE @temp_max    DECIMAL(5,2);
    DECLARE @perecivel   BIT;

    DECLARE cur_ev CURSOR LOCAL FAST_FORWARD FOR
        SELECT
            i.id_evento, i.id_lote, i.tipo_evento, i.data_hora, i.id_empresa, i.temperatura,
            l.codigo_lote, p.temp_min, p.temp_max, p.perecivel
        FROM INSERTED AS i
        JOIN dbo.lote    AS l ON l.id_lote    = i.id_lote
        JOIN dbo.produto AS p ON p.id_produto = l.id_produto
        ORDER BY i.id_lote ASC, i.data_hora ASC, i.id_evento ASC;

    OPEN cur_ev;
    FETCH NEXT FROM cur_ev INTO @id_evento, @id_lote, @tipo_evento, @data_hora, @id_empresa,
                                @temp, @codigo_lote, @temp_min, @temp_max, @perecivel;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        /* --------------------------------------------------------------------
         * 3.1 QUEBRA DA CADEIA DE FRIO (> 30 min fora de [temp_min, temp_max])
         * -------------------------------------------------------------------- */
        IF @temp IS NOT NULL
        BEGIN
            DECLARE @fora_atual BIT = CASE WHEN @temp < @temp_min OR @temp > @temp_max THEN 1 ELSE 0 END;

            DECLARE @prev_ev_id   INT          = NULL;
            DECLARE @prev_ev_emp  INT          = NULL;
            DECLARE @prev_dh      DATETIME2(0) = NULL;
            DECLARE @prev_temp    DECIMAL(6,2) = NULL;

            SELECT TOP (1)
                @prev_ev_id  = e.id_evento,
                @prev_ev_emp = e.id_empresa,
                @prev_dh     = e.data_hora,
                @prev_temp   = e.temperatura
            FROM dbo.evento AS e
            WHERE e.id_lote = @id_lote
              AND e.temperatura IS NOT NULL
              AND (e.data_hora < @data_hora OR (e.data_hora = @data_hora AND e.id_evento < @id_evento))
            ORDER BY e.data_hora DESC, e.id_evento DESC;

            IF @prev_temp IS NOT NULL AND (@prev_temp < @temp_min OR @prev_temp > @temp_max)
            BEGIN
                -- Encontra o último registo DENTRO do intervalo antes desta sequência fora de gama
                DECLARE @ultima_ok_dh DATETIME2(0) = NULL;
                DECLARE @ultima_ok_id INT          = 0;

                SELECT TOP (1)
                    @ultima_ok_dh = e.data_hora,
                    @ultima_ok_id = e.id_evento
                FROM dbo.evento AS e
                WHERE e.id_lote = @id_lote
                  AND e.temperatura IS NOT NULL
                  AND e.temperatura BETWEEN @temp_min AND @temp_max
                  AND (e.data_hora < @prev_dh OR (e.data_hora = @prev_dh AND e.id_evento < @prev_ev_id))
                ORDER BY e.data_hora DESC, e.id_evento DESC;

                -- Início e desvio máximo da sequência contígua fora de gama
                DECLARE @inicio_quebra DATETIME2(0) = NULL;
                DECLARE @max_desvio    DECIMAL(6,2) = NULL;

                SELECT
                    @inicio_quebra = MIN(e.data_hora),
                    @max_desvio    = MAX(
                        CASE
                            WHEN e.temperatura < @temp_min THEN @temp_min - e.temperatura
                            WHEN e.temperatura > @temp_max THEN e.temperatura - @temp_max
                            ELSE CAST(0.00 AS DECIMAL(6,2))
                        END
                    )
                FROM dbo.evento AS e
                WHERE e.id_lote = @id_lote
                  AND e.temperatura IS NOT NULL
                  AND (e.temperatura < @temp_min OR e.temperatura > @temp_max)
                  AND (e.data_hora < @data_hora OR (e.data_hora = @data_hora AND e.id_evento <= @id_evento))
                  AND (
                      @ultima_ok_dh IS NULL
                      OR e.data_hora > @ultima_ok_dh
                      OR (e.data_hora = @ultima_ok_dh AND e.id_evento > @ultima_ok_id)
                  );

                DECLARE @duracao_min INT = DATEDIFF(MINUTE, @inicio_quebra, @data_hora);

                IF @duracao_min > 30 AND @max_desvio > 0
                BEGIN
                    DECLARE @prio_frio  VARCHAR(10);
                    DECLARE @nivel_frio TINYINT;

                    SELECT
                        @prio_frio  = prioridade,
                        @nivel_frio = nivel
                    FROM dbo.fn_classificar_alerta('QuebraFrio', @max_desvio, @duracao_min);

                    DECLARE @id_ev_alerta  INT = CASE WHEN @fora_atual = 1 THEN @id_evento  ELSE @prev_ev_id  END;
                    DECLARE @id_emp_alerta INT = CASE WHEN @fora_atual = 1 THEN @id_empresa ELSE @prev_ev_emp END;
                    DECLARE @motivo_frio   VARCHAR(400) = CONCAT(
                        'Quebra da cadeia de frio no lote ', @codigo_lote,
                        ': temperatura fora de [', CONVERT(VARCHAR(10), @temp_min), ', ', CONVERT(VARCHAR(10), @temp_max),
                        '] °C durante ', @duracao_min, ' min (desvio máximo ', CONVERT(VARCHAR(10), @max_desvio), ' °C).'
                    );

                    DECLARE @id_al_ativo    INT     = NULL;
                    DECLARE @nivel_al_ativo TINYINT = NULL;

                    SELECT TOP (1)
                        @id_al_ativo    = id_alerta,
                        @nivel_al_ativo = nivel
                    FROM dbo.alerta
                    WHERE id_lote     = @id_lote
                      AND tipo_alerta = 'QuebraFrio'
                      AND estado      = 'Ativo'
                    ORDER BY id_alerta DESC;

                    IF @id_al_ativo IS NULL
                    BEGIN
                        INSERT INTO dbo.alerta (
                            id_lote, id_evento, id_empresa, id_loja,
                            tipo_alerta, prioridade, nivel, motivo
                        )
                        VALUES (
                            @id_lote, @id_ev_alerta, @id_emp_alerta, NULL,
                            'QuebraFrio', @prio_frio, @nivel_frio, @motivo_frio
                        );
                    END
                    ELSE IF @nivel_frio > @nivel_al_ativo
                    BEGIN
                        -- Escala gravidade (ex.: nível 3 -> nível 4) se a quebra agravar
                        UPDATE dbo.alerta
                        SET nivel      = @nivel_frio,
                            prioridade = @prio_frio,
                            id_evento  = @id_ev_alerta,
                            motivo     = @motivo_frio
                        WHERE id_alerta = @id_al_ativo;
                    END
                END
            END
        END

        /* --------------------------------------------------------------------
         * 3.2 ATRASO > 24 HORAS EM PRODUTO PERECÍVEL (APÓS QUALQUER ETAPA)
         * -------------------------------------------------------------------- */
        IF @perecivel = 1 AND @tipo_evento NOT IN ('Venda', 'Correcao', 'Recolha')
        BEGIN
            DECLARE @prev_op_dh   DATETIME2(0) = NULL;
            DECLARE @prev_op_tipo VARCHAR(20)  = NULL;

            SELECT TOP (1)
                @prev_op_dh   = e.data_hora,
                @prev_op_tipo = e.tipo_evento
            FROM dbo.evento AS e
            WHERE e.id_lote = @id_lote
              AND e.tipo_evento NOT IN ('Venda', 'Correcao', 'Recolha')
              AND (e.data_hora < @data_hora OR (e.data_hora = @data_hora AND e.id_evento < @id_evento))
            ORDER BY e.data_hora DESC, e.id_evento DESC;

            IF @prev_op_dh IS NOT NULL
            BEGIN
                DECLARE @atraso_min INT = DATEDIFF(MINUTE, @prev_op_dh, @data_hora);

                IF @atraso_min > 1440
                   AND NOT EXISTS (
                       SELECT 1
                       FROM dbo.alerta
                       WHERE id_lote     = @id_lote
                         AND id_evento   = @id_evento
                         AND tipo_alerta = 'Atraso'
                   )
                BEGIN
                    DECLARE @prio_atr  VARCHAR(10);
                    DECLARE @nivel_atr TINYINT;

                    SELECT
                        @prio_atr  = prioridade,
                        @nivel_atr = nivel
                    FROM dbo.fn_classificar_alerta('Atraso', NULL, @atraso_min);

                    DECLARE @horas_str VARCHAR(20) = CONVERT(VARCHAR(20), CAST(@atraso_min / 60.0 AS DECIMAL(10,1)));
                    DECLARE @motivo_atr VARCHAR(400) = CONCAT(
                        'Atraso de ', @horas_str, ' h em produto perecível (lote ', @codigo_lote,
                        ') entre ', @prev_op_tipo, ' e ', @tipo_evento, '.'
                    );

                    INSERT INTO dbo.alerta (
                        id_lote, id_evento, id_empresa, id_loja,
                        tipo_alerta, prioridade, nivel, motivo
                    )
                    VALUES (
                        @id_lote, @id_evento, @id_empresa, NULL,
                        'Atraso', @prio_atr, @nivel_atr, @motivo_atr
                    );
                END
            END
        END

        FETCH NEXT FROM cur_ev INTO @id_evento, @id_lote, @tipo_evento, @data_hora, @id_empresa,
                                    @temp, @codigo_lote, @temp_min, @temp_max, @perecivel;
    END

    CLOSE cur_ev;
    DEALLOCATE cur_ev;
END;
GO

/* ============================================================================
 * 4. HISTÓRICO TEMPORAL DE ESTADO DO LOTE (COM id_utilizador REAL) +
 *    ALERTAS DE RECOLHA POR LOJA COM STOCK (INCLUINDO INSERT DIRETO RECOLHIDO)
 * ============================================================================ */

CREATE OR ALTER TRIGGER dbo.trg_lote_historico_e_recolha
ON dbo.lote
AFTER INSERT, UPDATE
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    DECLARE @sess_user INT          = COALESCE(
        TRY_CAST(SESSION_CONTEXT(N'utilizador_acao') AS INT),
        dbo.fn_sessao_utilizador()
    );
    DECLARE @sess_motivo VARCHAR(200) = TRY_CAST(SESSION_CONTEXT(N'motivo_estado_lote') AS VARCHAR(200));

    -- 4.1 Regista histórico temporal de criação e mudanças de estado (com id_utilizador real)
    INSERT INTO dbo.historico_estado_lote (
        id_lote, estado_anterior, estado_novo, data_hora, id_utilizador, motivo
    )
    SELECT
        i.id_lote,
        d.estado AS estado_anterior,
        i.estado AS estado_novo,
        SYSDATETIME(),
        COALESCE(@sess_user, i.id_utilizador_registo),
        COALESCE(
            @sess_motivo,
            CASE
                WHEN d.id_lote IS NULL THEN 'Registo inicial do lote'
                ELSE CONCAT('Alteração de estado: ', d.estado, ' -> ', i.estado)
            END
        )
    FROM INSERTED AS i
    LEFT JOIN DELETED AS d ON d.id_lote = i.id_lote
    WHERE d.id_lote IS NULL
       OR d.estado <> i.estado;

    -- 4.2 Alertas de Recolha (Alta / Nível 4):
    --     Gera um alerta por cada loja que recebeu o lote e ainda tem stock > 0;
    --     se nenhuma loja tiver stock, gera 1 alerta ao nível do lote/produtor.
    --     Cobre tanto UPDATE para 'Recolhido' como INSERT direto como 'Recolhido'.
    ;WITH lotes_recolhidos AS (
        SELECT
            i.id_lote,
            i.codigo_lote,
            i.id_empresa_produtor,
            i.quantidade_inicial
        FROM INSERTED AS i
        LEFT JOIN DELETED AS d ON d.id_lote = i.id_lote
        WHERE i.estado = 'Recolhido'
          AND (d.id_lote IS NULL OR d.estado <> 'Recolhido')
    ),
    lojas_com_stock AS (
        SELECT
            lr.id_lote,
            lr.codigo_lote,
            lj.id_loja,
            lj.codigo_loja,
            lj.id_empresa AS id_empresa_loja,
            e_lj.nome     AS nome_loja
        FROM lotes_recolhidos AS lr
        JOIN (
            SELECT
                e.id_lote,
                r.id_loja,
                SUM(CASE WHEN r.quantidade IS NULL THEN 1 ELSE 0 END) AS sem_qtd,
                ISNULL(SUM(r.quantidade), 0)                          AS qtd_recebida
            FROM dbo.rececao_loja AS r
            JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
            GROUP BY e.id_lote, r.id_loja
        ) AS rec ON rec.id_lote = lr.id_lote
        JOIN dbo.loja    AS lj   ON lj.id_loja     = rec.id_loja
        JOIN dbo.empresa AS e_lj ON e_lj.id_empresa = lj.id_empresa
        CROSS APPLY (
            SELECT
                ISNULL(SUM(x.quantidade), 0) AS vend_lote,
                ISNULL(SUM(x.qtd_loja), 0)   AS vend_loja
            FROM (
                -- O CASE com referência externa (lj.id_loja) é calculado fora do SUM,
                -- porque o SQL Server não aceita agregar expressões que misturam
                -- colunas externas e internas (Msg 8124).
                SELECT
                    v.quantidade,
                    CASE WHEN v.id_loja = lj.id_loja THEN v.quantidade ELSE 0 END AS qtd_loja
                FROM dbo.venda  AS v
                JOIN dbo.evento AS ev ON ev.id_evento = v.id_evento
                WHERE ev.id_lote = lr.id_lote
            ) AS x
        ) AS vnd
        WHERE (lr.quantidade_inicial - vnd.vend_lote) > 0
          AND (rec.sem_qtd > 0 OR (rec.qtd_recebida - vnd.vend_loja) > 0)
    )
    INSERT INTO dbo.alerta (
        id_lote, id_evento, id_empresa, id_loja,
        tipo_alerta, prioridade, nivel, motivo
    )
    SELECT
        lcs.id_lote,
        (SELECT TOP (1) e.id_evento FROM dbo.evento AS e WHERE e.id_lote = lcs.id_lote AND e.tipo_evento = 'Recolha' ORDER BY e.id_evento DESC),
        lcs.id_empresa_loja,
        lcs.id_loja,
        'Recolha',
        'Alta',
        4,
        CONCAT('Lote recolhido ainda com stock na loja ', lcs.codigo_loja, ' (', lcs.nome_loja, '): retirar imediatamente de venda (lote ', lcs.codigo_lote, ').')
    FROM lojas_com_stock AS lcs
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.alerta AS a
        WHERE a.id_lote     = lcs.id_lote
          AND a.id_loja     = lcs.id_loja
          AND a.tipo_alerta = 'Recolha'
          AND a.estado      = 'Ativo'
    );

    -- Fallback: se o lote recolhido ainda não tiver stock em nenhuma loja, regista alerta ao nível do produtor/lote
    ;WITH lotes_recolhidos AS (
        SELECT
            i.id_lote,
            i.codigo_lote,
            i.id_empresa_produtor
        FROM INSERTED AS i
        LEFT JOIN DELETED AS d ON d.id_lote = i.id_lote
        WHERE i.estado = 'Recolhido'
          AND (d.id_lote IS NULL OR d.estado <> 'Recolhido')
    )
    INSERT INTO dbo.alerta (
        id_lote, id_evento, id_empresa, id_loja,
        tipo_alerta, prioridade, nivel, motivo
    )
    SELECT
        lr.id_lote,
        (SELECT TOP (1) e.id_evento FROM dbo.evento AS e WHERE e.id_lote = lr.id_lote AND e.tipo_evento = 'Recolha' ORDER BY e.id_evento DESC),
        lr.id_empresa_produtor,
        NULL,
        'Recolha',
        'Alta',
        4,
        CONCAT('Recolha do mercado ativada para o lote ', lr.codigo_lote, '.')
    FROM lotes_recolhidos AS lr
    WHERE NOT EXISTS (
        SELECT 1
        FROM dbo.alerta AS a
        WHERE a.id_lote     = lr.id_lote
          AND a.tipo_alerta = 'Recolha'
          AND a.estado      = 'Ativo'
    );
END;
GO

/* ============================================================================
 * 5. NOTIFICAÇÕES AUTOMÁTICAS (notificar_alertas_alta = 1) E
 *    REGRA > 5 ALERTAS DO MESMO FORNECEDOR NO MESMO MÊS (FornecedorAlertas)
 * ============================================================================ */

CREATE OR ALTER TRIGGER dbo.trg_alerta_notificar_e_fornecedor
ON dbo.alerta
AFTER INSERT, UPDATE
AS
BEGIN
    IF @@ROWCOUNT = 0 RETURN;
    SET NOCOUNT ON;

    -- 5.1 Inserção automática em dbo.notificacao para alertas de prioridade Alta ativos
    INSERT INTO dbo.notificacao (id_alerta, id_utilizador, data_hora_envio, lida, data_hora_leitura)
    SELECT DISTINCT
        i.id_alerta,
        u.id_utilizador,
        SYSDATETIME(),
        0,
        NULL
    FROM INSERTED AS i
    JOIN dbo.lote       AS l  ON l.id_lote = i.id_lote
    JOIN dbo.utilizador AS u  ON u.ativo = 1 AND u.notificar_alertas_alta = 1
    LEFT JOIN dbo.loja  AS lj ON lj.id_empresa = u.id_empresa
    WHERE i.prioridade = 'Alta'
      AND i.estado     = 'Ativo'
      AND (
          u.perfil = 'Administrador'
          OR (
              u.perfil = 'Operador'
              AND (
                  u.id_empresa = i.id_empresa
                  OR u.id_empresa = l.id_empresa_produtor
                  OR EXISTS (
                      SELECT 1
                      FROM dbo.evento AS e
                      WHERE e.id_lote    = i.id_lote
                        AND e.id_empresa = u.id_empresa
                  )
              )
          )
          OR (
              u.perfil = 'GestorLoja'
              AND lj.id_loja IS NOT NULL
              AND (
                  lj.id_loja = i.id_loja
                  OR (
                      i.id_loja IS NULL
                      AND EXISTS (
                          SELECT 1
                          FROM dbo.rececao_loja AS r
                          JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
                          WHERE e.id_lote = i.id_lote
                            AND r.id_loja = lj.id_loja
                      )
                  )
              )
          )
      )
      AND NOT EXISTS (
          SELECT 1
          FROM dbo.notificacao AS n
          WHERE n.id_alerta     = i.id_alerta
            AND n.id_utilizador = u.id_utilizador
      );

    -- 5.2 Mais de 5 alertas do mesmo fornecedor no mesmo mês -> FornecedorAlertas (Baixa / Nível 2)
    IF NOT EXISTS (SELECT 1 FROM DELETED)
       AND EXISTS (SELECT 1 FROM INSERTED WHERE tipo_alerta <> 'FornecedorAlertas')
    BEGIN
        ;WITH empresas_afetadas AS (
            SELECT DISTINCT
                COALESCE(i.id_empresa, l.id_empresa_produtor) AS id_empresa_resp,
                YEAR(i.data_hora_geracao)                     AS ano,
                MONTH(i.data_hora_geracao)                    AS mes,
                MAX(i.id_lote)                                AS id_lote_ref
            FROM INSERTED AS i
            JOIN dbo.lote AS l ON l.id_lote = i.id_lote
            WHERE i.tipo_alerta <> 'FornecedorAlertas'
            GROUP BY
                COALESCE(i.id_empresa, l.id_empresa_produtor),
                YEAR(i.data_hora_geracao),
                MONTH(i.data_hora_geracao)
        ),
        contagens AS (
            SELECT
                ea.id_empresa_resp,
                ea.ano,
                ea.mes,
                ea.id_lote_ref,
                emp.nome AS nome_empresa,
                COUNT(*) AS total_mes
            FROM empresas_afetadas AS ea
            JOIN dbo.empresa AS emp ON emp.id_empresa = ea.id_empresa_resp
            JOIN dbo.alerta  AS a   ON YEAR(a.data_hora_geracao)  = ea.ano
                                   AND MONTH(a.data_hora_geracao) = ea.mes
                                   AND a.tipo_alerta <> 'FornecedorAlertas'
            JOIN dbo.lote    AS al  ON al.id_lote = a.id_lote
            WHERE COALESCE(a.id_empresa, al.id_empresa_produtor) = ea.id_empresa_resp
            GROUP BY ea.id_empresa_resp, ea.ano, ea.mes, ea.id_lote_ref, emp.nome
            HAVING COUNT(*) > 5
        )
        INSERT INTO dbo.alerta (
            id_lote, id_evento, id_empresa, id_loja,
            tipo_alerta, prioridade, nivel, motivo
        )
        SELECT
            c.id_lote_ref,
            NULL,
            c.id_empresa_resp,
            NULL,
            'FornecedorAlertas',
            'Baixa',
            2,
            CONCAT(
                'Fornecedor "', c.nome_empresa, '" acumulou ', c.total_mes,
                ' alertas em ', c.ano, '-', RIGHT('0' + CAST(c.mes AS VARCHAR(2)), 2),
                ' (limite mensal: 5).'
            )
        FROM contagens AS c
        WHERE NOT EXISTS (
            SELECT 1
            FROM dbo.alerta AS ex
            WHERE ex.id_empresa               = c.id_empresa_resp
              AND ex.tipo_alerta              = 'FornecedorAlertas'
              AND YEAR(ex.data_hora_geracao)  = c.ano
              AND MONTH(ex.data_hora_geracao) = c.mes
        );
    END
END;
GO

PRINT N'04_triggers.sql concluído: triggers de imutabilidade, vendas/receções, alertas automáticos, notificações e histórico criados.';
GO
