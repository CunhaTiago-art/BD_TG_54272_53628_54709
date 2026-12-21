/* ============================================================================
 * 10_utilizadores_ubi.sql
 * Criação idempotente dos 4 utilizadores de base de dados WITHOUT LOGIN para
 * o servidor partilhado da UBI (BD_PL1_01, SQL Server 2019), onde o grupo
 * dispõe de um único login SQL com permissão db_owner e sem privilégio
 * CREATE LOGIN a nível de instância.
 *
 *   app_admin       -> rl_admin        (Aplicação C — administrador)
 *   app_operador    -> rl_operador     (Aplicação A)
 *   app_gestor_loja -> rl_gestor_loja  (Aplicação B)
 *   app_consumidor  -> rl_consumidor   (Aplicação C — consumidor)
 *
 * Como funciona o princípio do privilégio mínimo (RNF03) na UBI:
 *   1. Executar este script depois de 07_seguranca.sql em BD_PL1_01.
 *   2. Configurar no config.ini local: autenticacao = sql, db_user = login UBI
 *      e impersonate_user = app_operador (ou o perfil respetivo).
 *   3. A camada common/db.py executa imediatamente EXECUTE AS USER após ligar,
 *      garantindo is_dbo = 0 e pertença exclusiva à role mínima da aplicação.
 *
 * Nota: sql/10_logins.sql mantém-se intacto para instâncias locais.
 * ============================================================================ */

USE BD_PL1_01;
GO

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Utilizadores WITHOUT LOGIN (idempotente) */
IF DATABASE_PRINCIPAL_ID(N'app_admin') IS NULL
    CREATE USER [app_admin] WITHOUT LOGIN;

IF DATABASE_PRINCIPAL_ID(N'app_operador') IS NULL
    CREATE USER [app_operador] WITHOUT LOGIN;

IF DATABASE_PRINCIPAL_ID(N'app_gestor_loja') IS NULL
    CREATE USER [app_gestor_loja] WITHOUT LOGIN;

IF DATABASE_PRINCIPAL_ID(N'app_consumidor') IS NULL
    CREATE USER [app_consumidor] WITHOUT LOGIN;
GO

/* 2. Associação às roles de privilégio mínimo criadas em 07_seguranca.sql (idempotente) */
IF ISNULL(IS_ROLEMEMBER(N'rl_admin', N'app_admin'), 0) = 0
    ALTER ROLE [rl_admin] ADD MEMBER [app_admin];

IF ISNULL(IS_ROLEMEMBER(N'rl_operador', N'app_operador'), 0) = 0
    ALTER ROLE [rl_operador] ADD MEMBER [app_operador];

IF ISNULL(IS_ROLEMEMBER(N'rl_gestor_loja', N'app_gestor_loja'), 0) = 0
    ALTER ROLE [rl_gestor_loja] ADD MEMBER [app_gestor_loja];

IF ISNULL(IS_ROLEMEMBER(N'rl_consumidor', N'app_consumidor'), 0) = 0
    ALTER ROLE [rl_consumidor] ADD MEMBER [app_consumidor];
GO

PRINT N'10_utilizadores_ubi.sql concluído: 4 utilizadores WITHOUT LOGIN criados/associados às respetivas roles.';
GO
