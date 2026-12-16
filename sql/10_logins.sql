/* ============================================================================
 * 10_logins.sql
 * Criação dos 4 logins SQL Server usados pelas aplicações e associação às
 * roles de privilégio mínimo criadas em 07_seguranca.sql (Secção 9 / RNF03).
 *
 *   app_admin       -> rl_admin        (Aplicação C — administrador)
 *   app_operador    -> rl_operador     (Aplicação A)
 *   app_gestor_loja -> rl_gestor_loja  (Aplicação B)
 *   app_consumidor  -> rl_consumidor   (Aplicação C — consumidor)
 *
 * As palavras-passe NUNCA ficam no script: são passadas por variáveis SQLCMD
 * (obrigatórias). Executar depois de 00_run_all.sql, a partir de sql/:
 *
 *   sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 10_logins.sql ^
 *     -v PWD_ADMIN="..." PWD_OPERADOR="..." PWD_GESTOR="..." PWD_CONSUMIDOR="..."
 *
 * Idempotente: se o login já existir, a palavra-passe é atualizada.
 * ============================================================================ */

:on error exit

USE RastreabilidadeBD;
GO

CREATE OR ALTER PROCEDURE #provisionar_login
    @login    SYSNAME,
    @role     SYSNAME,
    @password NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @sql NVARCHAR(MAX);

    IF @password IS NULL OR LEN(@password) = 0
        THROW 50100, N'Palavra-passe vazia: indique todas as variáveis PWD_* com -v.', 1;

    IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = @login)
        SET @sql = N'CREATE LOGIN ' + QUOTENAME(@login)
                 + N' WITH PASSWORD = ' + QUOTENAME(@password, N'''')
                 + N', DEFAULT_DATABASE = [RastreabilidadeBD], CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;';
    ELSE
        SET @sql = N'ALTER LOGIN ' + QUOTENAME(@login)
                 + N' WITH PASSWORD = ' + QUOTENAME(@password, N'''') + N';';
    EXEC sys.sp_executesql @sql;

    IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = @login)
    BEGIN
        SET @sql = N'CREATE USER ' + QUOTENAME(@login) + N' FOR LOGIN ' + QUOTENAME(@login) + N';';
        EXEC sys.sp_executesql @sql;
    END

    IF IS_ROLEMEMBER(@role, @login) = 0 OR IS_ROLEMEMBER(@role, @login) IS NULL
    BEGIN
        SET @sql = N'ALTER ROLE ' + QUOTENAME(@role) + N' ADD MEMBER ' + QUOTENAME(@login) + N';';
        EXEC sys.sp_executesql @sql;
    END
END;
GO

EXEC #provisionar_login @login = N'app_admin',       @role = N'rl_admin',       @password = N'$(PWD_ADMIN)';
EXEC #provisionar_login @login = N'app_operador',    @role = N'rl_operador',    @password = N'$(PWD_OPERADOR)';
EXEC #provisionar_login @login = N'app_gestor_loja', @role = N'rl_gestor_loja', @password = N'$(PWD_GESTOR)';
EXEC #provisionar_login @login = N'app_consumidor',  @role = N'rl_consumidor',  @password = N'$(PWD_CONSUMIDOR)';
GO

DROP PROCEDURE #provisionar_login;
GO

PRINT N'10_logins.sql concluído: 4 logins das aplicações criados/atualizados e associados às roles.';
GO
