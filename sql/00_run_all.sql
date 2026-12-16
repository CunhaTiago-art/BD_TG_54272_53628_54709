/* ============================================================================
 * 00_run_all.sql
 * Script mestre de criação e povoamento reprodutível da BD RastreabilidadeBD
 * (RNF06 — arranca de uma base vazia sem erros).
 *
 * Como executar via linha de comandos (PowerShell / CMD) a partir de TG/sql/:
 *   sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 00_run_all.sql
 *
 * Depois, para criar os 4 logins SQL das aplicações (app_admin, app_operador,
 * app_gestor_loja, app_consumidor) sem palavras-passe hardcoded nos scripts:
 *   sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 10_logins.sql ^
 *     -v PWD_ADMIN="..." PWD_OPERADOR="..." PWD_GESTOR="..." PWD_CONSUMIDOR="..."
 *
 * No SSMS: ativar Query -> SQLCMD Mode antes de executar (e garantir caminho
 * relativo ou ajustar :setvar SQL_DIR).
 * ============================================================================ */

:on error exit

PRINT N'=== [1/9] A criar base de dados e tabelas (01_criar_bd_e_tabelas.sql) ===';
:r 01_criar_bd_e_tabelas.sql

PRINT N'=== [2/9] A criar funções UDF e BookLedger SHA-256 (02_funcoes.sql) ===';
:r 02_funcoes.sql

PRINT N'=== [3/9] A criar stored procedures (03_procedures.sql) ===';
:r 03_procedures.sql

PRINT N'=== [4/9] A criar triggers (04_triggers.sql) ===';
:r 04_triggers.sql

PRINT N'=== [5/9] A criar vistas obrigatórias e estatísticas (05_vistas.sql) ===';
:r 05_vistas.sql

PRINT N'=== [6/9] A criar índices idempotentes (06_indices.sql) ===';
:r 06_indices.sql

PRINT N'=== [7/9] A configurar roles e privilégios mínimos (07_seguranca.sql) ===';
:r 07_seguranca.sql

PRINT N'=== [8/9] A carregar dados oficiais de TG/csv/ (08_dados_csv_oficiais.sql) ===';
:r 08_dados_csv_oficiais.sql

PRINT N'=== [9/9] A carregar seed complementar e validar cadeias (09_seed_complementar.sql) ===';
:r 09_seed_complementar.sql

PRINT N'=== RastreabilidadeBD criada, povoada e validada com sucesso! ===';
GO
