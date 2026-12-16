/* ============================================================================
 * 07_seguranca.sql
 * Controlo de acessos e princípio do privilégio mínimo (Secção 9 / RNF03):
 *   - 4 roles de base de dados: rl_admin, rl_operador, rl_gestor_loja, rl_consumidor
 *   - Nenhum utilizador de aplicação pode alterar ou apagar blocos/eventos
 *   - Consumidor tem acesso apenas de leitura (+ validação auditada via SP)
 *   - Operador tem isolamento por empresa e permissão para importação CSV (RF05)
 *   - Sem palavras-passe hardcoded em claro no script (criação de logins opcional via SQLCMD)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * 1. CRIAÇÃO IDEMPOTENTE DAS 4 ROLES DE PERFIL
 * ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'rl_admin' AND type = 'R')
    CREATE ROLE rl_admin;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'rl_operador' AND type = 'R')
    CREATE ROLE rl_operador;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'rl_gestor_loja' AND type = 'R')
    CREATE ROLE rl_gestor_loja;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'rl_consumidor' AND type = 'R')
    CREATE ROLE rl_consumidor;
GO

/* ============================================================================
 * 2. RESTRIÇÕES GLOBAIS (DEFESA EM PROFUNDIDADE — RNF02 e RNF03)
 * ============================================================================ */

-- Nenhum perfil de aplicação pode alterar/apagar blocos ou eventos nem escrever diretamente no BookLedger
DENY INSERT, UPDATE, DELETE ON dbo.bloco            TO rl_admin, rl_operador, rl_gestor_loja, rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.evento           TO rl_admin, rl_operador, rl_gestor_loja, rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.segredo_sessao TO rl_admin, rl_operador, rl_gestor_loja, rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.utilizador     TO rl_admin, rl_operador, rl_gestor_loja, rl_consumidor;

-- Consumidor nunca escreve em nenhuma tabela de domínio ou staging
DENY INSERT, UPDATE, DELETE ON dbo.categoria             TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.produto               TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.empresa               TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.loja                  TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.certificacao          TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.lote                  TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.historico_estado_lote TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.documento             TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.evento_documento      TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.rececao_loja          TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.venda                 TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.alerta                TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.notificacao           TO rl_consumidor;
DENY INSERT, UPDATE, DELETE ON dbo.auditoria_validacao   TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_produtos      TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_fornecedores  TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_certificacoes TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_lojas         TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_lotes         TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_eventos       TO rl_consumidor;
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.stg_vendas        TO rl_consumidor;
GO

/* ============================================================================
 * 3. PERMISSÕES DE rl_consumidor (App C — Consumidor: leitura + verificação cadeia)
 * ============================================================================ */

GRANT EXECUTE ON dbo.sp_obter_parametros_auth TO rl_consumidor;
GRANT EXECUTE ON dbo.sp_autenticar            TO rl_consumidor;
GRANT EXECUTE ON dbo.sp_terminar_sessao       TO rl_consumidor;
GRANT EXECUTE ON dbo.sp_validar_lote          TO rl_consumidor;

GRANT SELECT  ON dbo.v_lotes_publico          TO rl_consumidor;
GRANT SELECT  ON dbo.v_rastreabilidade_lote   TO rl_consumidor;
GRANT SELECT  ON dbo.v_certificacoes_lote     TO rl_consumidor;
GRANT SELECT  ON dbo.v_estado_cadeias         TO rl_consumidor;
GRANT SELECT  ON dbo.v_produtos_catalogo      TO rl_consumidor;
GRANT SELECT  ON dbo.v_empresas_catalogo      TO rl_consumidor;
GRANT SELECT  ON dbo.fn_detalhe_cadeia        TO rl_consumidor;
GRANT SELECT  ON dbo.fn_validar_lote          TO rl_consumidor;
GO

/* ============================================================================
 * 4. PERMISSÕES DE rl_operador (App A — Produtores e Intermediários)
 *    Isolamento estrito por empresa via vistas filtradas por fn_sessao_empresa()
 *    + permissão para importação CSV de eventos (RF05)
 * ============================================================================ */

GRANT EXECUTE ON dbo.sp_obter_parametros_auth      TO rl_operador;
GRANT EXECUTE ON dbo.sp_autenticar                 TO rl_operador;
GRANT EXECUTE ON dbo.sp_terminar_sessao            TO rl_operador;
GRANT EXECUTE ON dbo.sp_criar_lote                 TO rl_operador;
GRANT EXECUTE ON dbo.sp_registar_evento            TO rl_operador;
GRANT EXECUTE ON dbo.sp_associar_documento         TO rl_operador;
GRANT EXECUTE ON dbo.sp_importar_eventos           TO rl_operador;
GRANT EXECUTE ON dbo.sp_validar_lote               TO rl_operador;
GRANT EXECUTE ON dbo.sp_gerar_alertas_periodicos   TO rl_operador;
GRANT EXECUTE ON dbo.sp_resolver_alerta            TO rl_operador;
GRANT EXECUTE ON dbo.sp_atualizar_pref_notificacoes TO rl_operador;
GRANT EXECUTE ON dbo.sp_marcar_notificacao_lida    TO rl_operador;

GRANT SELECT  ON dbo.v_lotes_empresa               TO rl_operador;
GRANT SELECT  ON dbo.v_eventos_empresa             TO rl_operador;
GRANT SELECT  ON dbo.v_documentos_empresa          TO rl_operador;
GRANT SELECT  ON dbo.v_alertas_empresa             TO rl_operador;
GRANT SELECT  ON dbo.v_notificacoes_utilizador     TO rl_operador;
GRANT SELECT  ON dbo.v_produtos_catalogo           TO rl_operador;
GRANT SELECT  ON dbo.v_empresas_catalogo           TO rl_operador;
GRANT SELECT  ON dbo.fn_detalhe_cadeia             TO rl_operador;
GRANT SELECT  ON dbo.fn_validar_lote               TO rl_operador;

-- Staging para importação CSV (RF05) sem conceder acesso direto às tabelas de domínio
GRANT SELECT, INSERT, DELETE ON dbo.stg_eventos    TO rl_operador;
GRANT SELECT                 ON dbo.erro_importacao TO rl_operador;

-- Revoga explicitamente vistas globais para evitar fuga de dados entre concorrentes
REVOKE SELECT ON dbo.v_lotes_publico               FROM rl_operador;
REVOKE SELECT ON dbo.v_alertas_ativos              FROM rl_operador;
REVOKE SELECT ON dbo.v_produtos_por_loja           FROM rl_operador;
REVOKE SELECT ON dbo.v_auditoria_validacoes        FROM rl_operador;
REVOKE SELECT ON dbo.v_utilizadores_admin          FROM rl_operador;
GO

/* ============================================================================
 * 5. PERMISSÕES DE rl_gestor_loja (App B — Lojas)
 *    Isolamento estrito pela loja autenticada (fn_sessao_loja())
 * ============================================================================ */

GRANT EXECUTE ON dbo.sp_obter_parametros_auth      TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_autenticar                 TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_terminar_sessao            TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_registar_rececao           TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_registar_venda             TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_registar_evento            TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_gerar_alertas_periodicos   TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_resolver_alerta            TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_atualizar_pref_notificacoes TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_marcar_notificacao_lida    TO rl_gestor_loja;
GRANT EXECUTE ON dbo.sp_validar_lote               TO rl_gestor_loja;

GRANT SELECT  ON dbo.v_produtos_minha_loja         TO rl_gestor_loja;
GRANT SELECT  ON dbo.v_alertas_minha_loja          TO rl_gestor_loja;
GRANT SELECT  ON dbo.v_estatisticas_minha_loja     TO rl_gestor_loja;
GRANT SELECT  ON dbo.v_notificacoes_utilizador     TO rl_gestor_loja;
GRANT SELECT  ON dbo.v_lotes_publico               TO rl_gestor_loja;
GRANT SELECT  ON dbo.v_produtos_catalogo           TO rl_gestor_loja;
GRANT SELECT  ON dbo.v_empresas_catalogo           TO rl_gestor_loja;
GRANT SELECT  ON dbo.fn_detalhe_cadeia             TO rl_gestor_loja;
GRANT SELECT  ON dbo.fn_validar_lote               TO rl_gestor_loja;

REVOKE SELECT ON dbo.v_produtos_por_loja           FROM rl_gestor_loja;
REVOKE SELECT ON dbo.v_alertas_ativos              FROM rl_gestor_loja;
REVOKE SELECT ON dbo.v_auditoria_validacoes        FROM rl_gestor_loja;
REVOKE SELECT ON dbo.v_utilizadores_admin          FROM rl_gestor_loja;
GO

/* ============================================================================
 * 6. PERMISSÕES DE rl_admin (App C — Administrador e Carregamento RF01)
 * ============================================================================ */

GRANT EXECUTE ON dbo.sp_obter_parametros_auth      TO rl_admin;
GRANT EXECUTE ON dbo.sp_autenticar                 TO rl_admin;
GRANT EXECUTE ON dbo.sp_terminar_sessao            TO rl_admin;
GRANT EXECUTE ON dbo.sp_criar_lote                 TO rl_admin;
GRANT EXECUTE ON dbo.sp_registar_evento            TO rl_admin;
GRANT EXECUTE ON dbo.sp_associar_documento         TO rl_admin;
GRANT EXECUTE ON dbo.sp_registar_rececao           TO rl_admin;
GRANT EXECUTE ON dbo.sp_registar_venda             TO rl_admin;
GRANT EXECUTE ON dbo.sp_validar_lote               TO rl_admin;
GRANT EXECUTE ON dbo.sp_validar_todos              TO rl_admin;
GRANT EXECUTE ON dbo.sp_gerar_alertas_periodicos   TO rl_admin;
GRANT EXECUTE ON dbo.sp_resolver_alerta            TO rl_admin;
GRANT EXECUTE ON dbo.sp_atualizar_pref_notificacoes TO rl_admin;
GRANT EXECUTE ON dbo.sp_marcar_notificacao_lida    TO rl_admin;
GRANT EXECUTE ON dbo.sp_criar_utilizador           TO rl_admin;
GRANT EXECUTE ON dbo.sp_atualizar_utilizador       TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_produtos          TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_fornecedores      TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_certificacoes     TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_lojas             TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_lotes             TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_eventos           TO rl_admin;
GRANT EXECUTE ON dbo.sp_importar_vendas            TO rl_admin;

GRANT SELECT  ON dbo.v_ultimos_cinco_lotes         TO rl_admin;
GRANT SELECT  ON dbo.v_produtos_por_loja           TO rl_admin;
GRANT SELECT  ON dbo.v_produtos_minha_loja         TO rl_admin;
GRANT SELECT  ON dbo.v_alertas_ativos              TO rl_admin;
GRANT SELECT  ON dbo.v_alertas_empresa             TO rl_admin;
GRANT SELECT  ON dbo.v_alertas_minha_loja          TO rl_admin;
GRANT SELECT  ON dbo.v_notificacoes_utilizador     TO rl_admin;
GRANT SELECT  ON dbo.v_classificacao_fornecedores  TO rl_admin;
GRANT SELECT  ON dbo.v_rastreabilidade_lote        TO rl_admin;
GRANT SELECT  ON dbo.v_certificacoes_lote          TO rl_admin;
GRANT SELECT  ON dbo.v_estado_cadeias              TO rl_admin;
GRANT SELECT  ON dbo.v_lotes_em_transporte         TO rl_admin;
GRANT SELECT  ON dbo.v_novos_lotes_ultimo_mes      TO rl_admin;
GRANT SELECT  ON dbo.v_quebras_frio_evolucao       TO rl_admin;
GRANT SELECT  ON dbo.v_estatisticas_globais        TO rl_admin;
GRANT SELECT  ON dbo.v_estatisticas_loja           TO rl_admin;
GRANT SELECT  ON dbo.v_estatisticas_minha_loja     TO rl_admin;
GRANT SELECT  ON dbo.v_lotes_empresa               TO rl_admin;
GRANT SELECT  ON dbo.v_eventos_empresa             TO rl_admin;
GRANT SELECT  ON dbo.v_documentos_empresa          TO rl_admin;
GRANT SELECT  ON dbo.v_produtos_catalogo           TO rl_admin;
GRANT SELECT  ON dbo.v_empresas_catalogo           TO rl_admin;
GRANT SELECT  ON dbo.v_lotes_publico               TO rl_admin;
GRANT SELECT  ON dbo.v_auditoria_validacoes        TO rl_admin;
GRANT SELECT  ON dbo.v_utilizadores_admin          TO rl_admin;
GRANT SELECT  ON dbo.fn_detalhe_cadeia             TO rl_admin;
GRANT SELECT  ON dbo.fn_validar_lote               TO rl_admin;
GRANT SELECT  ON dbo.erro_importacao               TO rl_admin;

-- Staging para carregamento inicial de dados de referência (RF01)
GRANT SELECT, INSERT, DELETE ON dbo.stg_produtos      TO rl_admin;
GRANT SELECT, INSERT, DELETE ON dbo.stg_fornecedores  TO rl_admin;
GRANT SELECT, INSERT, DELETE ON dbo.stg_certificacoes TO rl_admin;
GRANT SELECT, INSERT, DELETE ON dbo.stg_lojas         TO rl_admin;
GRANT SELECT, INSERT, DELETE ON dbo.stg_lotes         TO rl_admin;
GRANT SELECT, INSERT, DELETE ON dbo.stg_eventos       TO rl_admin;
GRANT SELECT, INSERT, DELETE ON dbo.stg_vendas        TO rl_admin;
GO

/* ============================================================================
 * 7. PROVISIONAMENTO OPCIONAL DOS 4 LOGINS / UTILIZADORES DE BD VIA SQLCMD
 *    Nunca guarda palavras-passe em claro no script.
 *    Para provisionar automaticamente, invoque via sqlcmd passando:
 *      -v PWD_ADMIN="..." PWD_OPERADOR="..." PWD_GESTOR="..." PWD_CONSUMIDOR="..."
 * ============================================================================ */

DECLARE @pwd_admin      NVARCHAR(128) = N'$(PWD_ADMIN)';
DECLARE @pwd_operador   NVARCHAR(128) = N'$(PWD_OPERADOR)';
DECLARE @pwd_gestor     NVARCHAR(128) = N'$(PWD_GESTOR)';
DECLARE @pwd_consumidor NVARCHAR(128) = N'$(PWD_CONSUMIDOR)';
DECLARE @sql            NVARCHAR(MAX);

IF @pwd_admin NOT IN (N'', N'$(PWD_ADMIN)')
BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'app_admin')
    BEGIN
        SET @sql = N'CREATE LOGIN [app_admin] WITH PASSWORD = N''' + REPLACE(@pwd_admin, N'''', N'''''') + N''', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;';
        EXEC sys.sp_executesql @sql;
    END
    IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_admin')
        CREATE USER [app_admin] FOR LOGIN [app_admin];
    ALTER ROLE rl_admin ADD MEMBER [app_admin];
END

IF @pwd_operador NOT IN (N'', N'$(PWD_OPERADOR)')
BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'app_operador')
    BEGIN
        SET @sql = N'CREATE LOGIN [app_operador] WITH PASSWORD = N''' + REPLACE(@pwd_operador, N'''', N'''''') + N''', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;';
        EXEC sys.sp_executesql @sql;
    END
    IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_operador')
        CREATE USER [app_operador] FOR LOGIN [app_operador];
    ALTER ROLE rl_operador ADD MEMBER [app_operador];
END

IF @pwd_gestor NOT IN (N'', N'$(PWD_GESTOR)')
BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'app_gestor_loja')
    BEGIN
        SET @sql = N'CREATE LOGIN [app_gestor_loja] WITH PASSWORD = N''' + REPLACE(@pwd_gestor, N'''', N'''''') + N''', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;';
        EXEC sys.sp_executesql @sql;
    END
    IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_gestor_loja')
        CREATE USER [app_gestor_loja] FOR LOGIN [app_gestor_loja];
    ALTER ROLE rl_gestor_loja ADD MEMBER [app_gestor_loja];
END

IF @pwd_consumidor NOT IN (N'', N'$(PWD_CONSUMIDOR)')
BEGIN
    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'app_consumidor')
    BEGIN
        SET @sql = N'CREATE LOGIN [app_consumidor] WITH PASSWORD = N''' + REPLACE(@pwd_consumidor, N'''', N'''''') + N''', CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;';
        EXEC sys.sp_executesql @sql;
    END
    IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'app_consumidor')
        CREATE USER [app_consumidor] FOR LOGIN [app_consumidor];
    ALTER ROLE rl_consumidor ADD MEMBER [app_consumidor];
END
GO

PRINT N'07_seguranca.sql concluído: 4 roles com privilégios mínimos (GRANT/REVOKE/DENY) configuradas.';
GO
