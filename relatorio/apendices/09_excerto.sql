-- Excerto: povoamento complementar (19 utilizadores, so com hash PBKDF2)
-- ... (linhas 1 a 12 de sql/09_seed_complementar.sql)
/* ============================================================================
 * 09_seed_complementar.sql
 * Povoamento complementar oficial alinhado aos GLNs reais de TG/csv/ (RNF06):
 *   - 19 utilizadores reais nos 4 perfis (2 Admin, 10 Operadores, 5 Gestores
 *     de Loja LIS01..AVE01, 2 Consumidores), apenas com hash PBKDF2-HMAC-SHA256
 *   - Enriquecimento de metadados/hashes dos 184 documentos oficiais
 *   - Execucao de sp_gerar_alertas_periodicos (Validade e TransitoLongo)
 *   - Povoamento de dbo.notificacao para os alertas de prioridade Alta existentes
 *   - Execucao de sp_validar_todos (14 registos em auditoria_validacao e prova
 *     de integridade de todos os 355 blocos do BookLedger)
 *   - Garante >= 10 registos em TODAS as tabelas sem CSV (RNF06)
 * ============================================================================ */
-- ... (linhas 20 a 80 de sql/09_seed_complementar.sql)
GO

/* ============================================================================
 * 1. UTILIZADORES (19 REGISTOS >= 10 - ALINHADOS AOS GLNs OFICIAIS)
 *    Apenas hashes PBKDF2-HMAC-SHA256 (200.000 iteracoes) + salt unico de 16 bytes
 * ============================================================================ */

DECLARE @seed_users TABLE (
    username               VARCHAR(40)  NOT NULL,
    nome                   VARCHAR(100) NOT NULL,
    perfil                 VARCHAR(20)  NOT NULL,
    gln_empresa            CHAR(13)     NULL,
    password_salt          CHAR(32)     NOT NULL,
    password_hash          CHAR(64)     NOT NULL,
    notificar_alertas_alta BIT          NOT NULL
);

INSERT INTO @seed_users (username, nome, perfil, gln_empresa, password_salt, password_hash, notificar_alertas_alta)
VALUES
    -- Administradores (2)
    ('admin',             N'Administrador do Sistema',            'Administrador', NULL,            'A1B2C3D4E5F60718293A4B5C6D7E8F90', '1275A2A4109270AA719CC01EB4A94721FE2C64CD0D0F193791B1F4F345D12920', 1),
    ('auditor.qualidade', N'Auditora de Qualidade Central',       'Administrador', NULL,            'B2C3D4E5F60718293A4B5C6D7E8F90A1', '0AA4D43CD28F46BC986B83E942AB9379DF6D437AC535273D984F5EACAEFD840E', 1),

    -- Operadores de Fornecedores alinhados aos GLNs de TG/csv/fornecedores.csv (10)
    ('op.gardunha',       N'Operador Frutas da Gardunha',         'Operador',      '5603045499874', 'C3D4E5F60718293A4B5C6D7E8F90A1B2', 'B53D2B1399D406CC46A8978021587E2B7EF809AB53D595D369206F7437EAD621', 1),
    ('op.queijaria',      N'Operador Queijaria Encosta Estrela',  'Operador',      '5606802351842', 'D4E5F60718293A4B5C6D7E8F90A1B2C3', 'DD918C3FD6DACC69EE84D8C207D4D55AB5354F72AF1203B566CC2B184A946612', 1),
    ('op.pescasnorte',    N'Operador Pescas do Norte',            'Operador',      '7023113377343', 'E5F60718293A4B5C6D7E8F90A1B2C3D4', '2273EE6B99DAB857D7F2625615E3D8FE49822E681A4F36A2CC8B8532548CC8BD', 1),
    ('op.gafanha',        N'Operador Secagem Gafanha',            'Operador',      '5602487119371', 'F60718293A4B5C6D7E8F90A1B2C3D4E5', '87DAE3ACC09BBA9177BFB8B4A1991112DCB2F8CA742AE1C0694FF3F43C315155', 1),
    ('op.fjordlaks',      N'Operador Fjordlaks Havbruk',          'Operador',      '7010587286318', '0718293A4B5C6D7E8F90A1B2C3D4E5F6', '5328D3D5F302AE4EB033C27E25E8A55F829B03FC24659A55509014BA103A1B78', 1),
    ('op.nordlys',        N'Operador Nordlys Frakt',              'Operador',      '7095262556818', '18293A4B5C6D7E8F90A1B2C3D4E5F607', 'E23E88EF1B0D4A05F286D0381944394801B61745F75B4974944C533E67F75405', 1),
    ('op.transfrio',      N'Operador TransFrio Iberica',          'Operador',      '5606135374426', '293A4B5C6D7E8F90A1B2C3D4E5F60718', '885F1D192AD9B427E8ED7823257708DC8CC328E899D7F4E6E5F029EEF720428B', 1),
    ('op.logcentro',      N'Operador Logistica Alimentar Centro', 'Operador',      '5608310505236', '3A4B5C6D7E8F90A1B2C3D4E5F6071829', 'EF3A8E2E820938D1FEA45B26D08253F7E1E283E09210BE6F9C73B2A02F660685', 1),
    ('op.mirandes',       N'Operador Planalto Mirandes',          'Operador',      '5600617871458', '4B5C6D7E8F90A1B2C3D4E5F60718293A', '38CF05D98E09D8345F96AE6701B4C9C426897CF6D154F0868CDE31529C23D852', 1),
    ('op.hortalizas',     N'Operador Hortalizas del Poniente',    'Operador',      '8471678673506', '5C6D7E8F90A1B2C3D4E5F60718293A4B', 'BF461C4BBC0FF3E34A48A49267DE3150B3CC695522164CF2C27EEF2EE7728975', 1),

    -- Gestores de Loja para TODAS as 5 lojas oficiais de TG/csv/lojas.csv (5)
    ('gestor.lis01',      N'Ana Ribeiro (Loja LIS01)',            'GestorLoja',    '5609524929894', '6D7E8F90A1B2C3D4E5F60718293A4B5C', '860FA7B47996EF03606AB4A6B6485FA851D1B7F9C1DD2CE2BD16277802783B47', 1),
    ('gestor.coi01',      N'Pedro Marques (Loja COI01)',          'GestorLoja',    '5607088435424', '7E8F90A1B2C3D4E5F60718293A4B5C6D', '1C8D3D874E404C2C93E2580AE4ECD7E2750DA9283C87045828C747764096D03E', 1),
    ('gestor.cov01',      N'Marta Fonseca (Loja COV01)',          'GestorLoja',    '5605435732752', '8F90A1B2C3D4E5F60718293A4B5C6D7E', '22693F6075D31A055244ED708C028BB37D95F100EBB60D543BEE1C3A55D0D8C4', 1),
    ('gestor.vis01',      N'Rui Gaspar (Loja VIS01)',             'GestorLoja',    '5604943302686', '90A1B2C3D4E5F60718293A4B5C6D7E8F', '946C9ECC0B255B9625AD9070244393A18EA2C6C6C6587BF8F96747E26F718016', 1),
    ('gestor.ave01',      N'Ines Tavares (Loja AVE01)',           'GestorLoja',    '5601449115413', '11223344556677889900AABBCCDDEEFF', '7FC42AEB66579C7141E92922A3C7D41930F76E9F610374835C94DA9387082830', 1),

    -- Consumidores (2)
    ('consumidor.ana',    N'Ana Silva (Consumidora)',             'Consumidor',    NULL,            '223344556677889900AABBCCDDEEFF11', '2BC4F6F03B31031FEDE69C104F181984FF4839965437D9CA024B1909B5DDC98F', 0),
    ('consumidor.joao',   N'Joao Pereira (Consumidor)',           'Consumidor',    NULL,            '3344556677889900AABBCCDDEEFF1122', '596AE888F6F6DB21FC1DAA75F56984CB59DD751F94B238D798D0DB28400C242A', 0);

INSERT INTO dbo.utilizador (
    username, nome, password_hash, password_salt, iteracoes,
    perfil, id_empresa, ativo, notificar_alertas_alta
)
SELECT
    s.username,
    s.nome,
    s.password_hash,
    s.password_salt,
    200000,
    s.perfil,
    emp.id_empresa,
    1,
    s.notificar_alertas_alta
FROM @seed_users AS s
-- ...
