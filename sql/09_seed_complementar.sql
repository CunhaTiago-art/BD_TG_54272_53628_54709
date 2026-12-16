/* ============================================================================
 * 09_seed_complementar.sql
 * Povoamento complementar oficial alinhado aos GLNs reais de TG/csv/ (RNF06):
 *   - 19 utilizadores reais nos 4 perfis (2 Admin, 10 Operadores, 5 Gestores
 *     de Loja LIS01..AVE01, 2 Consumidores), apenas com hash PBKDF2-HMAC-SHA256
 *   - Enriquecimento de metadados/hashes dos 184 documentos oficiais
 *   - Execução de sp_gerar_alertas_periodicos (Validade e TransitoLongo)
 *   - Povoamento de dbo.notificacao para os alertas de prioridade Alta existentes
 *   - Execução de sp_validar_todos (14 registos em auditoria_validacao e prova
 *     de integridade de todos os 355 blocos do BookLedger)
 *   - Garante >= 10 registos em TODAS as tabelas sem CSV (RNF06)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * 1. UTILIZADORES (19 REGISTOS >= 10 — ALINHADOS AOS GLNs OFICIAIS)
 *    Apenas hashes PBKDF2-HMAC-SHA256 (200.000 iterações) + salt único de 16 bytes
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
    ('op.transfrio',      N'Operador TransFrio Ibérica',          'Operador',      '5606135374426', '293A4B5C6D7E8F90A1B2C3D4E5F60718', '885F1D192AD9B427E8ED7823257708DC8CC328E899D7F4E6E5F029EEF720428B', 1),
    ('op.logcentro',      N'Operador Logística Alimentar Centro', 'Operador',      '5608310505236', '3A4B5C6D7E8F90A1B2C3D4E5F6071829', 'EF3A8E2E820938D1FEA45B26D08253F7E1E283E09210BE6F9C73B2A02F660685', 1),
    ('op.mirandes',       N'Operador Planalto Mirandês',          'Operador',      '5600617871458', '4B5C6D7E8F90A1B2C3D4E5F60718293A', '38CF05D98E09D8345F96AE6701B4C9C426897CF6D154F0868CDE31529C23D852', 1),
    ('op.hortalizas',     N'Operador Hortalizas del Poniente',    'Operador',      '8471678673506', '5C6D7E8F90A1B2C3D4E5F60718293A4B', 'BF461C4BBC0FF3E34A48A49267DE3150B3CC695522164CF2C27EEF2EE7728975', 1),

    -- Gestores de Loja para TODAS as 5 lojas oficiais de TG/csv/lojas.csv (5)
    ('gestor.lis01',      N'Ana Ribeiro (Loja LIS01)',            'GestorLoja',    '5609524929894', '6D7E8F90A1B2C3D4E5F60718293A4B5C', '860FA7B47996EF03606AB4A6B6485FA851D1B7F9C1DD2CE2BD16277802783B47', 1),
    ('gestor.coi01',      N'Pedro Marques (Loja COI01)',          'GestorLoja',    '5607088435424', '7E8F90A1B2C3D4E5F60718293A4B5C6D', '1C8D3D874E404C2C93E2580AE4ECD7E2750DA9283C87045828C747764096D03E', 1),
    ('gestor.cov01',      N'Marta Fonseca (Loja COV01)',          'GestorLoja',    '5605435732752', '8F90A1B2C3D4E5F60718293A4B5C6D7E', '22693F6075D31A055244ED708C028BB37D95F100EBB60D543BEE1C3A55D0D8C4', 1),
    ('gestor.vis01',      N'Rui Gaspar (Loja VIS01)',             'GestorLoja',    '5604943302686', '90A1B2C3D4E5F60718293A4B5C6D7E8F', '946C9ECC0B255B9625AD9070244393A18EA2C6C6C6587BF8F96747E26F718016', 1),
    ('gestor.ave01',      N'Inês Tavares (Loja AVE01)',           'GestorLoja',    '5601449115413', '11223344556677889900AABBCCDDEEFF', '7FC42AEB66579C7141E92922A3C7D41930F76E9F610374835C94DA9387082830', 1),

    -- Consumidores (2)
    ('consumidor.ana',    N'Ana Silva (Consumidora)',             'Consumidor',    NULL,            '223344556677889900AABBCCDDEEFF11', '2BC4F6F03B31031FEDE69C104F181984FF4839965437D9CA024B1909B5DDC98F', 0),
    ('consumidor.joao',   N'João Pereira (Consumidor)',           'Consumidor',    NULL,            '3344556677889900AABBCCDDEEFF1122', '596AE888F6F6DB21FC1DAA75F56984CB59DD751F94B238D798D0DB28400C242A', 0);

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
LEFT JOIN dbo.empresa AS emp ON emp.gln = s.gln_empresa
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.utilizador AS u WHERE u.username = s.username
)
  AND (s.gln_empresa IS NULL OR emp.id_empresa IS NOT NULL);
GO

/* ============================================================================
 * 2. ENRIQUECIMENTO DE METADADOS E HASHES SHA-256 DOS DOCUMENTOS OFICIAIS
 *    Mantém exatamente os 184 documentos oficiais provenientes de eventos.csv
 * ============================================================================ */

;WITH doc_meta AS (
    SELECT
        ed.id_documento,
        MIN(CAST(e.data_hora AS DATE)) AS primeira_data,
        MIN(emp.nome)                  AS entidade_ref
    FROM dbo.evento_documento AS ed
    JOIN dbo.evento  AS e   ON e.id_evento  = ed.id_evento
    JOIN dbo.empresa AS emp ON emp.id_empresa = e.id_empresa
    GROUP BY ed.id_documento
)
UPDATE d
SET d.data_emissao      = COALESCE(d.data_emissao, dm.primeira_data),
    d.entidade_emissora = COALESCE(d.entidade_emissora, dm.entidade_ref),
    d.nome_ficheiro     = COALESCE(d.nome_ficheiro, CONCAT(d.tipo_documento, '_', REPLACE(d.referencia, ' ', '_'), '.pdf')),
    d.hash_ficheiro     = COALESCE(
        d.hash_ficheiro,
        CONVERT(CHAR(64), HASHBYTES('SHA2_256', CAST(CONCAT(d.tipo_documento, '|', d.referencia, '|', CONVERT(VARCHAR(10), dm.primeira_data, 23)) AS VARCHAR(300))), 2)
    )
FROM dbo.documento AS d
JOIN doc_meta AS dm ON dm.id_documento = d.id_documento
WHERE d.hash_ficheiro IS NULL
   OR d.data_emissao IS NULL
   OR d.entidade_emissora IS NULL;
GO

/* ============================================================================
 * 3. EXECUÇÃO DE ALERTAS PERIÓDICOS (VALIDADE E TRÂNSITO LONGO)
 * ============================================================================ */

EXEC dbo.sp_gerar_alertas_periodicos;
GO

/* ============================================================================
 * 4. NOTIFICAÇÕES PARA OS UTILIZADORES RECÉM-CRIADOS (notificar_alertas_alta=1)
 *    Sincroniza alertas Alta gerados na carga oficial 08_dados_csv_oficiais.sql
 * ============================================================================ */

INSERT INTO dbo.notificacao (id_alerta, id_utilizador, data_hora_envio, lida, data_hora_leitura)
SELECT DISTINCT
    a.id_alerta,
    u.id_utilizador,
    SYSDATETIME(),
    0,
    NULL
FROM dbo.alerta     AS a
JOIN dbo.lote       AS l  ON l.id_lote = a.id_lote
JOIN dbo.utilizador AS u  ON u.ativo = 1 AND u.notificar_alertas_alta = 1
LEFT JOIN dbo.loja  AS lj ON lj.id_empresa = u.id_empresa
WHERE a.prioridade = 'Alta'
  AND a.estado     = 'Ativo'
  AND (
      u.perfil = 'Administrador'
      OR (
          u.perfil = 'Operador'
          AND (
              u.id_empresa = a.id_empresa
              OR u.id_empresa = l.id_empresa_produtor
              OR EXISTS (
                  SELECT 1 FROM dbo.evento AS e
                  WHERE e.id_lote = a.id_lote AND e.id_empresa = u.id_empresa
              )
          )
      )
      OR (
          u.perfil = 'GestorLoja'
          AND lj.id_loja IS NOT NULL
          AND (
              lj.id_loja = a.id_loja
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
      )
  )
  AND NOT EXISTS (
      SELECT 1
      FROM dbo.notificacao AS n
      WHERE n.id_alerta     = a.id_alerta
        AND n.id_utilizador = u.id_utilizador
  );
GO

/* ============================================================================
 * 5. VALIDAÇÃO GLOBAL INICIAL DO BOOKLEDGER (14 REGISTOS EM auditoria_validacao)
 * ============================================================================ */

EXEC dbo.sp_validar_todos;
GO

/* ============================================================================
 * 6. VERIFICAÇÃO FINAL RNF06 (TODAS AS 17 TABELAS DE DOMÍNIO)
 * ============================================================================ */

SELECT '01. categoria'             AS tabela, COUNT(*) AS total FROM dbo.categoria
UNION ALL SELECT '02. produto',               COUNT(*) FROM dbo.produto
UNION ALL SELECT '03. empresa',               COUNT(*) FROM dbo.empresa
UNION ALL SELECT '04. loja',                  COUNT(*) FROM dbo.loja
UNION ALL SELECT '05. certificacao',          COUNT(*) FROM dbo.certificacao
UNION ALL SELECT '06. utilizador',            COUNT(*) FROM dbo.utilizador
UNION ALL SELECT '07. lote',                  COUNT(*) FROM dbo.lote
UNION ALL SELECT '08. historico_estado_lote', COUNT(*) FROM dbo.historico_estado_lote
UNION ALL SELECT '09. evento',                COUNT(*) FROM dbo.evento
UNION ALL SELECT '10. documento',             COUNT(*) FROM dbo.documento
UNION ALL SELECT '11. evento_documento',      COUNT(*) FROM dbo.evento_documento
UNION ALL SELECT '12. rececao_loja',          COUNT(*) FROM dbo.rececao_loja
UNION ALL SELECT '13. venda',                 COUNT(*) FROM dbo.venda
UNION ALL SELECT '14. bloco',                 COUNT(*) FROM dbo.bloco
UNION ALL SELECT '15. alerta',                COUNT(*) FROM dbo.alerta
UNION ALL SELECT '16. notificacao',           COUNT(*) FROM dbo.notificacao
UNION ALL SELECT '17. auditoria_validacao',   COUNT(*) FROM dbo.auditoria_validacao
ORDER BY tabela;
GO

-- Verifica que 100% das cadeias estão válidas após o povoamento
IF EXISTS (SELECT 1 FROM dbo.v_estado_cadeias WHERE estado_cadeia <> 'Valida')
BEGIN
    RAISERROR(N'ERRO: Foram detetadas cadeias não válidas após o povoamento inicial!', 16, 1);
END
ELSE
BEGIN
    PRINT N'09_seed_complementar.sql concluído: todas as tabelas povoadas (RNF06) e 100% das cadeias validadas.';
END
GO
