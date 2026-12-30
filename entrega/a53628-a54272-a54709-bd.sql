/* a53628-a54272-a54709-bd.sql
 * Script único gerado por entrega/gerar_entrega.py a partir de sql/00_run_all.sql.
 * Recria a base de dados RastreabilidadeBD (estrutura, dados oficiais e seed).
 * Logins das aplicações: executar depois sql/10_logins.sql (SQLCMD Mode). */



PRINT N'=== [1/9] A criar base de dados e tabelas (01_criar_bd_e_tabelas.sql) ===';

/* ===== 01_criar_bd_e_tabelas.sql ===== */
/* ============================================================================
 * 01_criar_bd_e_tabelas.sql
 * Sistema de Rastreabilidade de Produtos numa Rede de Supermercados (BookLedger)
 * SGBD: Microsoft SQL Server 2019+ (colação UTF-8)
 *
 * Contrato obrigatório: TG/CONTEXTO.md (Partes I e III) e
 *                       TG/Diagramas/esquema_relacional.md
 *   - 17 tabelas de domínio em snake_case (3FN), todas com PK INT IDENTITY(1,1)
 *   - 31 chaves estrangeiras (incluindo 3 compostas em bloco, rececao_loja e venda)
 *   - 9 chaves únicas compostas em 7 tabelas
 *   - Tabelas técnicas de infraestrutura: 7 stg_* alinhadas a TG/csv/,
 *     erro_importacao e segredo_sessao
 * ============================================================================ */

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

USE master;
GO

IF DB_ID(N'RastreabilidadeBD') IS NOT NULL
BEGIN
    ALTER DATABASE RastreabilidadeBD SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE RastreabilidadeBD;
END
GO

CREATE DATABASE RastreabilidadeBD
    COLLATE Latin1_General_100_CI_AS_SC_UTF8;
GO

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

/* ============================================================================
 * 1. TABELAS DE DOMÍNIO (17 TABELAS — 3FN)
 * ============================================================================ */

-- 1.1 categoria (7 categorias oficiais de TG/csv/produtos.csv)
CREATE TABLE dbo.categoria (
    id_categoria INT IDENTITY(1,1) NOT NULL,
    nome         VARCHAR(40)       NOT NULL,
    CONSTRAINT pk_categoria PRIMARY KEY CLUSTERED (id_categoria),
    CONSTRAINT uq_categoria_nome UNIQUE (nome),
    CONSTRAINT ck_categoria_nome CHECK (
        nome COLLATE Latin1_General_BIN2 IN (
            CAST('Carne' AS VARCHAR(40)),
            CAST('Charcutaria' AS VARCHAR(40)),
            CAST('Fruta' AS VARCHAR(40)),
            CAST(N'Hortícolas' AS VARCHAR(40)),
            CAST(N'Lacticínios' AS VARCHAR(40)),
            CAST('Mercearia' AS VARCHAR(40)),
            CAST('Peixe' AS VARCHAR(40))
        )
    )
);
GO

-- 1.2 produto (14 produtos oficiais; perecivel derivado validade_dias <= 30)
CREATE TABLE dbo.produto (
    id_produto    INT IDENTITY(1,1) NOT NULL,
    codigo_ean    CHAR(13)          NOT NULL,
    nome          VARCHAR(120)      NOT NULL,
    id_categoria  INT               NOT NULL,
    descricao     VARCHAR(300)      NULL,
    unidade       VARCHAR(10)       NOT NULL,
    validade_dias SMALLINT          NOT NULL,
    conservacao   VARCHAR(200)      NOT NULL,
    temp_min      DECIMAL(5,2)      NOT NULL,
    temp_max      DECIMAL(5,2)      NOT NULL,
    perecivel     BIT               NOT NULL,
    CONSTRAINT pk_produto PRIMARY KEY CLUSTERED (id_produto),
    CONSTRAINT uq_produto_ean UNIQUE (codigo_ean),
    CONSTRAINT fk_produto_categoria FOREIGN KEY (id_categoria)
        REFERENCES dbo.categoria (id_categoria),
    CONSTRAINT ck_produto_ean_gs1 CHECK (
        CASE
            WHEN codigo_ean COLLATE Latin1_General_BIN2 LIKE '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
            THEN CASE
                     WHEN (10 - ((
                           TRY_CAST(SUBSTRING(codigo_ean, 1, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(codigo_ean, 2, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(codigo_ean, 3, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(codigo_ean, 4, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(codigo_ean, 5, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(codigo_ean, 6, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(codigo_ean, 7, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(codigo_ean, 8, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(codigo_ean, 9, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(codigo_ean, 10, 1) AS INT) * 3
                         + TRY_CAST(SUBSTRING(codigo_ean, 11, 1) AS INT)
                         + TRY_CAST(SUBSTRING(codigo_ean, 12, 1) AS INT) * 3
                     ) % 10)) % 10 = TRY_CAST(SUBSTRING(codigo_ean, 13, 1) AS INT)
                     THEN 1 ELSE 0
                 END
            ELSE 0
        END = 1
    ),
    CONSTRAINT ck_produto_nome CHECK (LEN(LTRIM(RTRIM(nome))) > 0),
    CONSTRAINT ck_produto_unidade CHECK (
        unidade COLLATE Latin1_General_BIN2 IN ('emb', 'kg', 'un')
    ),
    CONSTRAINT ck_produto_validade CHECK (validade_dias BETWEEN 1 AND 3650),
    CONSTRAINT ck_produto_temp_limites CHECK (
        temp_min BETWEEN -40.00 AND 40.00
        AND temp_max BETWEEN -40.00 AND 40.00
        AND temp_min <= temp_max
    )
);
GO

-- 1.3 empresa (28 empresas oficiais incluindo 5 lojas; cidade em 3FN; CNPJs BR aceites)
CREATE TABLE dbo.empresa (
    id_empresa   INT IDENTITY(1,1) NOT NULL,
    gln          CHAR(13)          NOT NULL,
    nome         VARCHAR(120)      NOT NULL,
    id_fiscal    VARCHAR(25)       NOT NULL,
    tipo_empresa VARCHAR(20)       NOT NULL,
    pais         CHAR(2)           NOT NULL,
    morada       VARCHAR(200)      NOT NULL,
    cidade       VARCHAR(80)       NOT NULL,
    CONSTRAINT pk_empresa PRIMARY KEY CLUSTERED (id_empresa),
    CONSTRAINT uq_empresa_gln UNIQUE (gln),
    CONSTRAINT uq_empresa_pais_fiscal UNIQUE (pais, id_fiscal),
    CONSTRAINT ck_empresa_gln_gs1 CHECK (
        CASE
            WHEN gln COLLATE Latin1_General_BIN2 LIKE '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
            THEN CASE
                     WHEN (10 - ((
                           TRY_CAST(SUBSTRING(gln, 1, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(gln, 2, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(gln, 3, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(gln, 4, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(gln, 5, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(gln, 6, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(gln, 7, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(gln, 8, 1)  AS INT) * 3
                         + TRY_CAST(SUBSTRING(gln, 9, 1)  AS INT)
                         + TRY_CAST(SUBSTRING(gln, 10, 1) AS INT) * 3
                         + TRY_CAST(SUBSTRING(gln, 11, 1) AS INT)
                         + TRY_CAST(SUBSTRING(gln, 12, 1) AS INT) * 3
                     ) % 10)) % 10 = TRY_CAST(SUBSTRING(gln, 13, 1) AS INT)
                     THEN 1 ELSE 0
                 END
            ELSE 0
        END = 1
    ),
    CONSTRAINT ck_empresa_nome CHECK (LEN(LTRIM(RTRIM(nome))) > 0),
    CONSTRAINT ck_empresa_cidade CHECK (LEN(LTRIM(RTRIM(cidade))) > 0),
    CONSTRAINT ck_empresa_pais CHECK (
        pais COLLATE Latin1_General_BIN2 LIKE '[A-Z][A-Z]'
    ),
    CONSTRAINT ck_empresa_tipo CHECK (
        tipo_empresa COLLATE Latin1_General_BIN2 IN (
            'Produtor', 'Transformador', 'Transportadora', 'Distribuidor', 'Loja'
        )
    ),
    CONSTRAINT ck_empresa_id_fiscal CHECK (
        CASE
            -- Portugal: NIPC de 9 dígitos com dígito de controlo válido
            WHEN pais = 'PT' THEN
                CASE
                    WHEN id_fiscal COLLATE Latin1_General_BIN2 LIKE '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
                    THEN CASE
                             WHEN (
                                 CASE
                                     WHEN (11 - ((
                                           TRY_CAST(SUBSTRING(id_fiscal, 1, 1) AS INT) * 9
                                         + TRY_CAST(SUBSTRING(id_fiscal, 2, 1) AS INT) * 8
                                         + TRY_CAST(SUBSTRING(id_fiscal, 3, 1) AS INT) * 7
                                         + TRY_CAST(SUBSTRING(id_fiscal, 4, 1) AS INT) * 6
                                         + TRY_CAST(SUBSTRING(id_fiscal, 5, 1) AS INT) * 5
                                         + TRY_CAST(SUBSTRING(id_fiscal, 6, 1) AS INT) * 4
                                         + TRY_CAST(SUBSTRING(id_fiscal, 7, 1) AS INT) * 3
                                         + TRY_CAST(SUBSTRING(id_fiscal, 8, 1) AS INT) * 2
                                     ) % 11)) >= 10
                                     THEN 0
                                     ELSE 11 - ((
                                           TRY_CAST(SUBSTRING(id_fiscal, 1, 1) AS INT) * 9
                                         + TRY_CAST(SUBSTRING(id_fiscal, 2, 1) AS INT) * 8
                                         + TRY_CAST(SUBSTRING(id_fiscal, 3, 1) AS INT) * 7
                                         + TRY_CAST(SUBSTRING(id_fiscal, 4, 1) AS INT) * 6
                                         + TRY_CAST(SUBSTRING(id_fiscal, 5, 1) AS INT) * 5
                                         + TRY_CAST(SUBSTRING(id_fiscal, 6, 1) AS INT) * 4
                                         + TRY_CAST(SUBSTRING(id_fiscal, 7, 1) AS INT) * 3
                                         + TRY_CAST(SUBSTRING(id_fiscal, 8, 1) AS INT) * 2
                                     ) % 11)
                                 END
                             ) = TRY_CAST(SUBSTRING(id_fiscal, 9, 1) AS INT)
                             THEN 1 ELSE 0
                         END
                    ELSE 0
                END
            -- Brasil: CNPJ com ou sem pontuação (ex.: 12.345.678/0001-95)
            WHEN pais = 'BR' THEN
                CASE
                    WHEN LEN(id_fiscal) BETWEEN 14 AND 18
                         AND id_fiscal COLLATE Latin1_General_BIN2 NOT LIKE '%[^0-9./-]%'
                    THEN 1 ELSE 0
                END
            -- Restantes países (NO, ES, MG, etc.)
            ELSE
                CASE
                    WHEN LEN(LTRIM(RTRIM(id_fiscal))) >= 5
                         AND id_fiscal COLLATE Latin1_General_BIN2 NOT LIKE '%[^A-Za-z0-9./ -]%'
                    THEN 1 ELSE 0
                END
        END = 1
    )
);
GO

-- 1.4 loja (5 lojas oficiais: LIS01..AVE01; cidade reside em empresa — 3FN)
CREATE TABLE dbo.loja (
    id_loja     INT IDENTITY(1,1) NOT NULL,
    id_empresa  INT               NOT NULL,
    codigo_loja VARCHAR(10)       NOT NULL,
    responsavel VARCHAR(100)      NOT NULL,
    CONSTRAINT pk_loja PRIMARY KEY CLUSTERED (id_loja),
    CONSTRAINT uq_loja_empresa UNIQUE (id_empresa),
    CONSTRAINT uq_loja_codigo UNIQUE (codigo_loja),
    CONSTRAINT fk_loja_empresa FOREIGN KEY (id_empresa)
        REFERENCES dbo.empresa (id_empresa),
    CONSTRAINT ck_loja_codigo CHECK (
        codigo_loja COLLATE Latin1_General_BIN2 LIKE '[A-Z][A-Z][A-Z][0-9][0-9]'
    ),
    CONSTRAINT ck_loja_responsavel CHECK (LEN(LTRIM(RTRIM(responsavel))) > 0)
);
GO

-- 1.5 certificacao (24 certificações oficiais; sem lista fechada; data_emissao NULL)
CREATE TABLE dbo.certificacao (
    id_certificacao   INT IDENTITY(1,1) NOT NULL,
    id_empresa        INT               NOT NULL,
    nome_certificacao VARCHAR(50)       NOT NULL,
    organismo         VARCHAR(100)      NOT NULL,
    numero            VARCHAR(50)       NOT NULL,
    data_emissao      DATE              NULL,
    data_validade     DATE              NOT NULL,
    CONSTRAINT pk_certificacao PRIMARY KEY CLUSTERED (id_certificacao),
    CONSTRAINT uq_certificacao_org_num UNIQUE (organismo, numero),
    CONSTRAINT fk_certificacao_empresa FOREIGN KEY (id_empresa)
        REFERENCES dbo.empresa (id_empresa),
    CONSTRAINT ck_certificacao_nome CHECK (LEN(LTRIM(RTRIM(nome_certificacao))) > 0),
    CONSTRAINT ck_certificacao_organismo CHECK (LEN(LTRIM(RTRIM(organismo))) > 0),
    CONSTRAINT ck_certificacao_numero CHECK (LEN(LTRIM(RTRIM(numero))) > 0),
    CONSTRAINT ck_certificacao_datas CHECK (
        data_emissao IS NULL OR data_validade > data_emissao
    )
);
GO

-- 1.6 utilizador (passwords apenas como hash PBKDF2-HMAC-SHA256; vínculo por perfil)
CREATE TABLE dbo.utilizador (
    id_utilizador          INT IDENTITY(1,1) NOT NULL,
    username               VARCHAR(40)       NOT NULL,
    nome                   VARCHAR(100)      NOT NULL,
    password_hash          CHAR(64)          NOT NULL,
    password_salt          CHAR(32)          NOT NULL,
    iteracoes              INT               NOT NULL CONSTRAINT df_utilizador_iteracoes DEFAULT (200000),
    perfil                 VARCHAR(20)       NOT NULL,
    id_empresa             INT               NULL,
    ativo                  BIT               NOT NULL CONSTRAINT df_utilizador_ativo DEFAULT (1),
    notificar_alertas_alta BIT               NOT NULL CONSTRAINT df_utilizador_notificar DEFAULT (1),
    data_criacao           DATETIME2(0)      NOT NULL CONSTRAINT df_utilizador_criacao DEFAULT (SYSDATETIME()),
    ultimo_acesso          DATETIME2(0)      NULL,
    CONSTRAINT pk_utilizador PRIMARY KEY CLUSTERED (id_utilizador),
    CONSTRAINT uq_utilizador_username UNIQUE (username),
    CONSTRAINT fk_utilizador_empresa FOREIGN KEY (id_empresa)
        REFERENCES dbo.empresa (id_empresa),
    CONSTRAINT ck_utilizador_username CHECK (
        LEN(username) >= 3
        AND username COLLATE Latin1_General_BIN2 NOT LIKE '%[^A-Za-z0-9._-]%'
    ),
    CONSTRAINT ck_utilizador_nome CHECK (LEN(LTRIM(RTRIM(nome))) > 0),
    CONSTRAINT ck_utilizador_hash_hex CHECK (
        LEN(password_hash) = 64
        AND password_hash COLLATE Latin1_General_BIN2 NOT LIKE '%[^0-9A-F]%'
    ),
    CONSTRAINT ck_utilizador_salt_hex CHECK (
        LEN(password_salt) = 32
        AND password_salt COLLATE Latin1_General_BIN2 NOT LIKE '%[^0-9A-F]%'
    ),
    CONSTRAINT ck_utilizador_iteracoes CHECK (iteracoes >= 100000),
    CONSTRAINT ck_utilizador_perfil CHECK (
        perfil COLLATE Latin1_General_BIN2 IN (
            'Administrador', 'Operador', 'GestorLoja', 'Consumidor'
        )
    ),
    CONSTRAINT ck_utilizador_vinculo_empresa CHECK (
        (perfil IN ('Operador', 'GestorLoja') AND id_empresa IS NOT NULL)
        OR (perfil IN ('Administrador', 'Consumidor') AND id_empresa IS NULL)
    )
);
GO

-- 1.7 lote (14 lotes oficiais; produtor aceita Produtor ou Transformador ex.: PRE-BEJ-2026-021)
CREATE TABLE dbo.lote (
    id_lote               INT IDENTITY(1,1) NOT NULL,
    codigo_lote           VARCHAR(30)       NOT NULL,
    id_produto            INT               NOT NULL,
    id_empresa_produtor   INT               NOT NULL,
    data_producao         DATE              NOT NULL,
    data_validade         DATE              NOT NULL,
    quantidade_inicial    DECIMAL(12,3)     NOT NULL,
    pais_origem           CHAR(2)           NOT NULL,
    estado                VARCHAR(15)       NOT NULL CONSTRAINT df_lote_estado DEFAULT ('Disponivel'),
    data_registo          DATETIME2(0)      NOT NULL CONSTRAINT df_lote_registo DEFAULT (SYSDATETIME()),
    id_utilizador_registo INT               NULL,
    CONSTRAINT pk_lote PRIMARY KEY CLUSTERED (id_lote),
    CONSTRAINT uq_lote_codigo UNIQUE (codigo_lote),
    CONSTRAINT fk_lote_produto FOREIGN KEY (id_produto)
        REFERENCES dbo.produto (id_produto),
    CONSTRAINT fk_lote_empresa_produtor FOREIGN KEY (id_empresa_produtor)
        REFERENCES dbo.empresa (id_empresa),
    CONSTRAINT fk_lote_utilizador_registo FOREIGN KEY (id_utilizador_registo)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT ck_lote_codigo CHECK (
        LEN(LTRIM(RTRIM(codigo_lote))) >= 3
        AND codigo_lote COLLATE Latin1_General_BIN2 NOT LIKE '%[^A-Z0-9_-]%'
    ),
    CONSTRAINT ck_lote_datas CHECK (data_validade >= data_producao),
    CONSTRAINT ck_lote_quantidade CHECK (quantidade_inicial > 0),
    CONSTRAINT ck_lote_pais CHECK (
        pais_origem COLLATE Latin1_General_BIN2 LIKE '[A-Z][A-Z]'
    ),
    CONSTRAINT ck_lote_estado CHECK (
        estado COLLATE Latin1_General_BIN2 IN ('Disponivel', 'Esgotado', 'Recolhido')
    )
);
GO

-- 1.8 historico_estado_lote (auditoria temporal de mudanças de estado — T03)
CREATE TABLE dbo.historico_estado_lote (
    id_historico    INT IDENTITY(1,1) NOT NULL,
    id_lote         INT               NOT NULL,
    estado_anterior VARCHAR(15)       NULL,
    estado_novo     VARCHAR(15)       NOT NULL,
    data_hora       DATETIME2(0)      NOT NULL CONSTRAINT df_hist_estado_data DEFAULT (SYSDATETIME()),
    id_utilizador   INT               NULL,
    motivo          VARCHAR(200)      NULL,
    CONSTRAINT pk_historico_estado_lote PRIMARY KEY CLUSTERED (id_historico),
    CONSTRAINT fk_hist_estado_lote FOREIGN KEY (id_lote)
        REFERENCES dbo.lote (id_lote),
    CONSTRAINT fk_hist_estado_utilizador FOREIGN KEY (id_utilizador)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT ck_hist_estado_anterior CHECK (
        estado_anterior IS NULL
        OR estado_anterior COLLATE Latin1_General_BIN2 IN ('Disponivel', 'Esgotado', 'Recolhido')
    ),
    CONSTRAINT ck_hist_estado_novo CHECK (
        estado_novo COLLATE Latin1_General_BIN2 IN ('Disponivel', 'Esgotado', 'Recolhido')
    ),
    CONSTRAINT ck_hist_estado_diff CHECK (
        estado_anterior IS NULL OR estado_anterior <> estado_novo
    )
);
GO

-- 1.9 evento (355 eventos oficiais; Recepcao com p; origem/destino NULL; 3 UKs compostas)
CREATE TABLE dbo.evento (
    id_evento           INT IDENTITY(1,1) NOT NULL,
    id_lote             INT               NOT NULL,
    ordem_lote          INT               NOT NULL,
    tipo_evento         VARCHAR(20)       NOT NULL,
    data_hora           DATETIME2(0)      NOT NULL,
    id_empresa          INT               NOT NULL,
    id_utilizador       INT               NOT NULL,
    localizacao         VARCHAR(200)      NOT NULL,
    latitude            DECIMAL(9,6)      NULL,
    longitude           DECIMAL(9,6)      NULL,
    temperatura         DECIMAL(6,2)      NULL,
    origem              VARCHAR(150)      NULL,
    destino             VARCHAR(150)      NULL,
    id_evento_corrigido INT               NULL,
    motivo_correcao     VARCHAR(300)      NULL,
    observacoes         VARCHAR(300)      NULL,
    data_registo        DATETIME2(3)      NOT NULL CONSTRAINT df_evento_registo DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_evento PRIMARY KEY CLUSTERED (id_evento),
    CONSTRAINT uq_evento_lote_ordem UNIQUE (id_lote, ordem_lote),
    CONSTRAINT uq_evento_id_lote UNIQUE (id_evento, id_lote),
    CONSTRAINT uq_evento_id_tipo UNIQUE (id_evento, tipo_evento),
    CONSTRAINT fk_evento_lote FOREIGN KEY (id_lote)
        REFERENCES dbo.lote (id_lote),
    CONSTRAINT fk_evento_empresa FOREIGN KEY (id_empresa)
        REFERENCES dbo.empresa (id_empresa),
    CONSTRAINT fk_evento_utilizador FOREIGN KEY (id_utilizador)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT fk_evento_corrigido FOREIGN KEY (id_evento_corrigido)
        REFERENCES dbo.evento (id_evento),
    CONSTRAINT ck_evento_ordem CHECK (ordem_lote >= 1),
    CONSTRAINT ck_evento_tipo CHECK (
        tipo_evento COLLATE Latin1_General_BIN2 IN (
            'Captura', 'Producao', 'Transformacao', 'Transporte', 'Recepcao',
            'Armazenamento', 'Embalamento', 'Expedicao', 'Venda', 'Recolha', 'Correcao'
        )
    ),
    CONSTRAINT ck_evento_localizacao CHECK (LEN(LTRIM(RTRIM(localizacao))) > 0),
    CONSTRAINT ck_evento_coordenadas CHECK (
        (latitude IS NULL AND longitude IS NULL)
        OR (
            latitude BETWEEN -90.000000 AND 90.000000
            AND longitude BETWEEN -180.000000 AND 180.000000
        )
    ),
    CONSTRAINT ck_evento_temperatura CHECK (
        temperatura IS NULL OR temperatura BETWEEN -60.00 AND 60.00
    ),
    CONSTRAINT ck_evento_transporte_origem_destino CHECK (
        tipo_evento = 'Transporte'
        OR (origem IS NULL AND destino IS NULL)
    ),
    CONSTRAINT ck_evento_correcao CHECK (
        (
            tipo_evento = 'Correcao'
            AND id_evento_corrigido IS NOT NULL
            AND motivo_correcao IS NOT NULL
            AND LEN(LTRIM(RTRIM(motivo_correcao))) > 0
        )
        OR (
            tipo_evento <> 'Correcao'
            AND id_evento_corrigido IS NULL
            AND motivo_correcao IS NULL
        )
    ),
    CONSTRAINT ck_evento_nao_autocorrecao CHECK (
        id_evento_corrigido IS NULL OR id_evento_corrigido <> id_evento
    )
);
GO

-- 1.10 documento (15 códigos oficiais ANL..RASFF + Outro; UK composta tipo+referencia)
CREATE TABLE dbo.documento (
    id_documento      INT IDENTITY(1,1) NOT NULL,
    tipo_documento    VARCHAR(30)       NOT NULL,
    referencia        VARCHAR(80)       NOT NULL,
    data_emissao      DATE              NULL,
    entidade_emissora VARCHAR(120)      NULL,
    hash_ficheiro     CHAR(64)          NULL,
    nome_ficheiro     VARCHAR(200)      NULL,
    id_utilizador     INT               NULL,
    data_registo      DATETIME2(0)      NOT NULL CONSTRAINT df_documento_registo DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_documento PRIMARY KEY CLUSTERED (id_documento),
    CONSTRAINT uq_documento_tipo_ref UNIQUE (tipo_documento, referencia),
    CONSTRAINT fk_documento_utilizador FOREIGN KEY (id_utilizador)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT ck_documento_tipo CHECK (
        tipo_documento COLLATE Latin1_General_BIN2 IN (
            'ANL', 'AWB', 'BL', 'CC', 'CERT', 'CF', 'CMR', 'CS',
            'DAU', 'DSCE', 'FT', 'GCA', 'GR', 'NF', 'RASFF', 'Outro'
        )
    ),
    CONSTRAINT ck_documento_referencia CHECK (LEN(LTRIM(RTRIM(referencia))) > 0),
    CONSTRAINT ck_documento_hash_hex CHECK (
        hash_ficheiro IS NULL
        OR (
            LEN(hash_ficheiro) = 64
            AND hash_ficheiro COLLATE Latin1_General_BIN2 NOT LIKE '%[^0-9A-F]%'
        )
    )
);
GO

-- 1.11 evento_documento (N:M — resolve os 58 documentos partilhados em eventos.csv)
CREATE TABLE dbo.evento_documento (
    id_evento_documento INT IDENTITY(1,1) NOT NULL,
    id_evento           INT               NOT NULL,
    id_documento        INT               NOT NULL,
    data_associacao     DATETIME2(0)      NOT NULL CONSTRAINT df_ev_doc_data DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_evento_documento PRIMARY KEY CLUSTERED (id_evento_documento),
    CONSTRAINT uq_evento_documento UNIQUE (id_evento, id_documento),
    CONSTRAINT fk_ev_doc_evento FOREIGN KEY (id_evento)
        REFERENCES dbo.evento (id_evento),
    CONSTRAINT fk_ev_doc_documento FOREIGN KEY (id_documento)
        REFERENCES dbo.documento (id_documento)
);
GO

-- 1.12 rececao_loja (FK composta (id_evento, tipo_evento) -> evento; quantidade opcional em CSV)
CREATE TABLE dbo.rececao_loja (
    id_rececao  INT IDENTITY(1,1) NOT NULL,
    id_evento   INT               NOT NULL,
    tipo_evento AS (CAST('Recepcao' AS VARCHAR(20))) PERSISTED NOT NULL,
    id_loja     INT               NOT NULL,
    quantidade  DECIMAL(12,3)     NULL,
    CONSTRAINT pk_rececao_loja PRIMARY KEY CLUSTERED (id_rececao),
    CONSTRAINT uq_rececao_evento UNIQUE (id_evento),
    CONSTRAINT fk_rececao_loja FOREIGN KEY (id_loja)
        REFERENCES dbo.loja (id_loja),
    CONSTRAINT fk_rececao_evento_tipo FOREIGN KEY (id_evento, tipo_evento)
        REFERENCES dbo.evento (id_evento, tipo_evento),
    CONSTRAINT ck_rececao_quantidade CHECK (quantidade IS NULL OR quantidade > 0)
);
GO

-- 1.13 venda (FK composta (id_evento, tipo_evento) -> evento; preco_unitario > 0)
CREATE TABLE dbo.venda (
    id_venda       INT IDENTITY(1,1) NOT NULL,
    id_evento      INT               NOT NULL,
    tipo_evento    AS (CAST('Venda' AS VARCHAR(20))) PERSISTED NOT NULL,
    id_loja        INT               NOT NULL,
    quantidade     DECIMAL(12,3)     NOT NULL,
    preco_unitario DECIMAL(10,2)     NOT NULL,
    CONSTRAINT pk_venda PRIMARY KEY CLUSTERED (id_venda),
    CONSTRAINT uq_venda_evento UNIQUE (id_evento),
    CONSTRAINT fk_venda_loja FOREIGN KEY (id_loja)
        REFERENCES dbo.loja (id_loja),
    CONSTRAINT fk_venda_evento_tipo FOREIGN KEY (id_evento, tipo_evento)
        REFERENCES dbo.evento (id_evento, tipo_evento),
    CONSTRAINT ck_venda_quantidade CHECK (quantidade > 0),
    CONSTRAINT ck_venda_preco CHECK (preco_unitario > 0)
);
GO

-- 1.14 bloco (BookLedger imutável; FK composta (id_evento, id_lote) + UK (id_lote, hash_anterior))
CREATE TABLE dbo.bloco (
    id_bloco          INT IDENTITY(1,1) NOT NULL,
    id_evento         INT               NOT NULL,
    id_lote           INT               NOT NULL,
    hash_anterior     CHAR(64)          NOT NULL,
    hash_actual       CHAR(64)          NOT NULL,
    valor_aleatorio   BIGINT            NOT NULL,
    data_hora_registo DATETIME2(3)      NOT NULL CONSTRAINT df_bloco_registo DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_bloco PRIMARY KEY CLUSTERED (id_bloco),
    CONSTRAINT uq_bloco_evento UNIQUE (id_evento),
    CONSTRAINT uq_bloco_hash_actual UNIQUE (hash_actual),
    CONSTRAINT uq_bloco_lote_hash_ant UNIQUE (id_lote, hash_anterior),
    CONSTRAINT fk_bloco_lote FOREIGN KEY (id_lote)
        REFERENCES dbo.lote (id_lote),
    CONSTRAINT fk_bloco_evento_lote FOREIGN KEY (id_evento, id_lote)
        REFERENCES dbo.evento (id_evento, id_lote),
    CONSTRAINT ck_bloco_hash_ant_hex CHECK (
        LEN(hash_anterior) = 64
        AND hash_anterior COLLATE Latin1_General_BIN2 NOT LIKE '%[^0-9A-F]%'
    ),
    CONSTRAINT ck_bloco_hash_act_hex CHECK (
        LEN(hash_actual) = 64
        AND hash_actual COLLATE Latin1_General_BIN2 NOT LIKE '%[^0-9A-F]%'
    ),
    CONSTRAINT ck_bloco_hashes_diff CHECK (hash_anterior <> hash_actual),
    CONSTRAINT ck_bloco_nonce CHECK (valor_aleatorio >= 0)
);
GO

-- 1.15 alerta (alertas automáticos Secção 11; 5 FKs)
CREATE TABLE dbo.alerta (
    id_alerta               INT IDENTITY(1,1) NOT NULL,
    id_lote                 INT               NOT NULL,
    id_evento               INT               NULL,
    id_empresa              INT               NULL,
    id_loja                 INT               NULL,
    tipo_alerta             VARCHAR(30)       NOT NULL,
    prioridade              VARCHAR(10)       NOT NULL,
    nivel                   TINYINT           NOT NULL,
    motivo                  VARCHAR(400)      NOT NULL,
    data_hora_geracao       DATETIME2(0)      NOT NULL CONSTRAINT df_alerta_geracao DEFAULT (SYSDATETIME()),
    estado                  VARCHAR(15)       NOT NULL CONSTRAINT df_alerta_estado DEFAULT ('Ativo'),
    id_utilizador_resolucao INT               NULL,
    data_hora_resolucao     DATETIME2(0)      NULL,
    nota_resolucao          VARCHAR(300)      NULL,
    CONSTRAINT pk_alerta PRIMARY KEY CLUSTERED (id_alerta),
    CONSTRAINT fk_alerta_lote FOREIGN KEY (id_lote)
        REFERENCES dbo.lote (id_lote),
    CONSTRAINT fk_alerta_evento FOREIGN KEY (id_evento)
        REFERENCES dbo.evento (id_evento),
    CONSTRAINT fk_alerta_empresa FOREIGN KEY (id_empresa)
        REFERENCES dbo.empresa (id_empresa),
    CONSTRAINT fk_alerta_loja FOREIGN KEY (id_loja)
        REFERENCES dbo.loja (id_loja),
    CONSTRAINT fk_alerta_utilizador_resolucao FOREIGN KEY (id_utilizador_resolucao)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT ck_alerta_tipo CHECK (
        tipo_alerta COLLATE Latin1_General_BIN2 IN (
            'QuebraFrio', 'Atraso', 'Validade', 'Recolha',
            'VendaLoteRecolhido', 'FornecedorAlertas', 'TransitoLongo',
            'CadeiaComprometida', 'EncadeamentoQuebrado'
        )
    ),
    CONSTRAINT ck_alerta_prioridade CHECK (
        prioridade COLLATE Latin1_General_BIN2 IN ('Alta', 'Media', 'Baixa')
    ),
    CONSTRAINT ck_alerta_nivel CHECK (nivel BETWEEN 1 AND 4),
    CONSTRAINT ck_alerta_estado CHECK (
        estado COLLATE Latin1_General_BIN2 IN ('Ativo', 'Resolvido')
    ),
    CONSTRAINT ck_alerta_resolucao CHECK (
        (
            estado = 'Resolvido'
            AND id_utilizador_resolucao IS NOT NULL
            AND data_hora_resolucao IS NOT NULL
        )
        OR (
            estado = 'Ativo'
            AND id_utilizador_resolucao IS NULL
            AND data_hora_resolucao IS NULL
        )
    )
);
GO

-- 1.16 notificacao (notificações automáticas de alertas Alta — UK (id_alerta, id_utilizador))
CREATE TABLE dbo.notificacao (
    id_notificacao    INT IDENTITY(1,1) NOT NULL,
    id_alerta         INT               NOT NULL,
    id_utilizador     INT               NOT NULL,
    data_hora_envio   DATETIME2(0)      NOT NULL CONSTRAINT df_notificacao_envio DEFAULT (SYSDATETIME()),
    lida              BIT               NOT NULL CONSTRAINT df_notificacao_lida DEFAULT (0),
    data_hora_leitura DATETIME2(0)      NULL,
    CONSTRAINT pk_notificacao PRIMARY KEY CLUSTERED (id_notificacao),
    CONSTRAINT uq_notificacao_alerta_user UNIQUE (id_alerta, id_utilizador),
    CONSTRAINT fk_notificacao_alerta FOREIGN KEY (id_alerta)
        REFERENCES dbo.alerta (id_alerta),
    CONSTRAINT fk_notificacao_utilizador FOREIGN KEY (id_utilizador)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT ck_notificacao_leitura CHECK (
        (lida = 0 AND data_hora_leitura IS NULL)
        OR (lida = 1 AND data_hora_leitura IS NOT NULL)
    )
);
GO

-- 1.17 auditoria_validacao (id_bloco_falha INT NULL sem FK rígida para bloco)
CREATE TABLE dbo.auditoria_validacao (
    id_validacao   INT IDENTITY(1,1) NOT NULL,
    id_utilizador  INT               NOT NULL,
    login_bd       VARCHAR(128)      NOT NULL CONSTRAINT df_auditoria_login DEFAULT (ORIGINAL_LOGIN()),
    data_hora      DATETIME2(3)      NOT NULL CONSTRAINT df_auditoria_data DEFAULT (SYSDATETIME()),
    id_lote        INT               NOT NULL,
    ambito         VARCHAR(10)       NOT NULL,
    resultado      VARCHAR(25)       NOT NULL,
    num_blocos     INT               NOT NULL,
    id_bloco_falha INT               NULL,
    detalhe        VARCHAR(400)      NULL,
    CONSTRAINT pk_auditoria_validacao PRIMARY KEY CLUSTERED (id_validacao),
    CONSTRAINT fk_auditoria_utilizador FOREIGN KEY (id_utilizador)
        REFERENCES dbo.utilizador (id_utilizador),
    CONSTRAINT fk_auditoria_lote FOREIGN KEY (id_lote)
        REFERENCES dbo.lote (id_lote),
    CONSTRAINT ck_auditoria_ambito CHECK (
        ambito COLLATE Latin1_General_BIN2 IN ('Lote', 'Todos')
    ),
    CONSTRAINT ck_auditoria_resultado CHECK (
        resultado COLLATE Latin1_General_BIN2 IN (
            'Valida', 'EncadeamentoQuebrado', 'CadeiaComprometida',
            'EventoNaoSelado', 'SemBlocos'
        )
    ),
    CONSTRAINT ck_auditoria_num_blocos CHECK (num_blocos >= 0),
    CONSTRAINT ck_auditoria_bloco_falha CHECK (
        resultado <> 'Valida' OR id_bloco_falha IS NULL
    )
);
GO

/* ============================================================================
 * 2. TABELAS TÉCNICAS DE INFRAESTRUTURA (STAGING CSV, ERROS E SESSÃO)
 *    Alinhadas exatamente às colunas e ordem dos 8 ficheiros em TG/csv/
 * ============================================================================ */

CREATE TABLE dbo.stg_produtos (
    codigo_ean    VARCHAR(50)  NULL,
    nome          VARCHAR(200) NULL,
    categoria     VARCHAR(80)  NULL,
    descricao     VARCHAR(400) NULL,
    unidade       VARCHAR(30)  NULL,
    validade_dias VARCHAR(30)  NULL,
    temp_min      VARCHAR(30)  NULL,
    temp_max      VARCHAR(30)  NULL,
    conservacao   VARCHAR(250) NULL
);
GO

CREATE TABLE dbo.stg_fornecedores (
    gln       VARCHAR(50)  NULL,
    id_fiscal VARCHAR(50)  NULL,
    nome      VARCHAR(200) NULL,
    tipo      VARCHAR(50)  NULL,
    pais      VARCHAR(20)  NULL,
    morada    VARCHAR(250) NULL,
    cidade    VARCHAR(120) NULL
);
GO

CREATE TABLE dbo.stg_certificacoes (
    gln          VARCHAR(50)  NULL,
    certificacao VARCHAR(120) NULL,
    organismo    VARCHAR(150) NULL,
    numero       VARCHAR(80)  NULL,
    validade     VARCHAR(30)  NULL
);
GO

CREATE TABLE dbo.stg_lojas (
    codigo_loja VARCHAR(30)  NULL,
    gln         VARCHAR(50)  NULL,
    cidade      VARCHAR(120) NULL,
    responsavel VARCHAR(150) NULL
);
GO

CREATE TABLE dbo.stg_lotes (
    codigo_lote   VARCHAR(50) NULL,
    codigo_ean    VARCHAR(50) NULL,
    data_producao VARCHAR(30) NULL,
    data_validade VARCHAR(30) NULL,
    quantidade    VARCHAR(30) NULL,
    pais_origem   VARCHAR(20) NULL,
    gln_produtor  VARCHAR(50) NULL
);
GO

CREATE TABLE dbo.stg_eventos (
    codigo_lote     VARCHAR(50)  NULL,
    ordem           VARCHAR(30)  NULL,
    tipo_evento     VARCHAR(50)  NULL,
    data_hora       VARCHAR(50)  NULL,
    gln_entidade    VARCHAR(50)  NULL,
    localizacao     VARCHAR(250) NULL,
    latitude        VARCHAR(40)  NULL,
    longitude       VARCHAR(40)  NULL,
    temperatura     VARCHAR(40)  NULL,
    documento_tipo  VARCHAR(50)  NULL,
    documento_ref   VARCHAR(100) NULL,
    ordem_corrigida VARCHAR(30)  NULL,
    observacoes     VARCHAR(400) NULL
);
GO

CREATE TABLE dbo.stg_vendas (
    codigo_lote    VARCHAR(50) NULL,
    codigo_loja    VARCHAR(30) NULL,
    data_hora      VARCHAR(50) NULL,
    quantidade     VARCHAR(30) NULL,
    preco_unitario VARCHAR(30) NULL
);
GO

CREATE TABLE dbo.erro_importacao (
    id_erro     INT IDENTITY(1,1) NOT NULL,
    id_execucao UNIQUEIDENTIFIER  NOT NULL,
    ficheiro    VARCHAR(100)      NOT NULL,
    linha       INT               NULL,
    campo       VARCHAR(60)       NULL,
    valor       VARCHAR(300)      NULL,
    motivo      VARCHAR(400)      NOT NULL,
    data_hora   DATETIME2(0)      NOT NULL CONSTRAINT df_erro_imp_data DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_erro_importacao PRIMARY KEY CLUSTERED (id_erro)
);
GO

CREATE TABLE dbo.segredo_sessao (
    id_segredo   TINYINT       NOT NULL,
    chave        VARBINARY(32) NOT NULL,
    data_criacao DATETIME2(0)  NOT NULL CONSTRAINT df_segredo_criacao DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_segredo_sessao PRIMARY KEY CLUSTERED (id_segredo),
    CONSTRAINT ck_segredo_singleton CHECK (id_segredo = 1)
);
GO

INSERT INTO dbo.segredo_sessao (id_segredo, chave)
VALUES (1, CRYPT_GEN_RANDOM(32));
GO

PRINT N'01_criar_bd_e_tabelas.sql concluído: 17 tabelas de domínio (31 FKs, 9 UKs compostas) + tabelas técnicas criadas.';
GO
GO

PRINT N'=== [2/9] A criar funções UDF e BookLedger SHA-256 (02_funcoes.sql) ===';

/* ===== 02_funcoes.sql ===== */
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
GO

PRINT N'=== [3/9] A criar stored procedures (03_procedures.sql) ===';

/* ===== 03_procedures.sql ===== */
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
GO

PRINT N'=== [4/9] A criar triggers (04_triggers.sql) ===';

/* ===== 04_triggers.sql ===== */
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
GO

PRINT N'=== [5/9] A criar vistas obrigatórias e estatísticas (05_vistas.sql) ===';

/* ===== 05_vistas.sql ===== */
/* ============================================================================
 * 05_vistas.sql
 * As 6 vistas obrigatórias (Secção 8), vistas de estatísticas (Secção 12) e
 * vistas com isolamento estrito por empresa/loja/utilizador (RNF03).
 * SGBD: Microsoft SQL Server 2019+ (RastreabilidadeBD, colação UTF-8)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 1: OS CINCO ÚLTIMOS LOTES REGISTADOS
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_ultimos_cinco_lotes
AS
SELECT TOP (5)
    l.id_lote,
    l.codigo_lote,
    p.codigo_ean,
    p.nome                  AS nome_produto,
    c.nome                  AS categoria,
    emp.gln                 AS gln_produtor,
    emp.nome                AS nome_produtor,
    l.pais_origem,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    p.unidade,
    l.estado,
    l.data_registo,
    (SELECT COUNT(*) FROM dbo.evento AS e WHERE e.id_lote = l.id_lote) AS total_eventos,
    (SELECT COUNT(*) FROM dbo.bloco  AS b WHERE b.id_lote = l.id_lote) AS total_blocos
FROM dbo.lote      AS l
JOIN dbo.produto   AS p   ON p.id_produto   = l.id_produto
JOIN dbo.categoria AS c   ON c.id_categoria = p.id_categoria
JOIN dbo.empresa   AS emp ON emp.id_empresa = l.id_empresa_produtor
ORDER BY l.data_registo DESC, l.id_lote DESC;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 2: OS PRODUTOS POR LOJA (+ versão isolada para GestorLoja)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_produtos_por_loja
AS
WITH rec_loja AS (
    SELECT
        e.id_lote,
        r.id_loja,
        COUNT(*)                                              AS num_rececoes,
        SUM(CASE WHEN r.quantidade IS NULL THEN 1 ELSE 0 END) AS tem_qtd_nula,
        SUM(r.quantidade)                                     AS qtd_recebida_loja,
        MIN(e.data_hora)                                      AS data_primeira_rececao,
        MAX(e.data_hora)                                      AS data_ultima_rececao
    FROM dbo.rececao_loja AS r
    JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
    GROUP BY e.id_lote, r.id_loja
),
vnd_loja AS (
    SELECT
        e.id_lote,
        v.id_loja,
        COUNT(*)            AS num_vendas_loja,
        SUM(v.quantidade)   AS qtd_vendida_loja,
        SUM(v.quantidade * v.preco_unitario) AS receita_loja,
        MAX(e.data_hora)    AS data_ultima_venda
    FROM dbo.venda  AS v
    JOIN dbo.evento AS e ON e.id_evento = v.id_evento
    GROUP BY e.id_lote, v.id_loja
),
vnd_lote AS (
    SELECT
        e.id_lote,
        SUM(v.quantidade) AS qtd_vendida_lote
    FROM dbo.venda  AS v
    JOIN dbo.evento AS e ON e.id_evento = v.id_evento
    GROUP BY e.id_lote
)
SELECT
    lj.id_loja,
    lj.codigo_loja,
    el.nome                                              AS nome_loja,
    el.cidade                                            AS cidade_loja,
    lj.responsavel,
    l.id_lote,
    l.codigo_lote,
    l.estado                                             AS estado_lote,
    p.id_produto,
    p.codigo_ean,
    p.nome                                               AS nome_produto,
    c.nome                                               AS categoria,
    p.unidade,
    p.temp_min,
    p.temp_max,
    l.data_producao,
    l.data_validade,
    DATEDIFF(DAY, CAST(GETDATE() AS DATE), l.data_validade) AS dias_ate_validade,
    l.quantidade_inicial                                 AS quantidade_inicial_lote,
    rl.qtd_recebida_loja                                 AS quantidade_recebida_loja,
    ISNULL(vl.qtd_vendida_loja, CAST(0.000 AS DECIMAL(12,3))) AS quantidade_vendida_loja,
    ISNULL(vt.qtd_vendida_lote, CAST(0.000 AS DECIMAL(12,3))) AS quantidade_vendida_lote,
    CAST(
        CASE
            WHEN l.estado IN ('Recolhido', 'Esgotado') THEN 0.000
            WHEN rl.tem_qtd_nula = 0 THEN
                CASE
                    WHEN (ISNULL(rl.qtd_recebida_loja, 0) - ISNULL(vl.qtd_vendida_loja, 0))
                         < (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0))
                    THEN CASE
                             WHEN (ISNULL(rl.qtd_recebida_loja, 0) - ISNULL(vl.qtd_vendida_loja, 0)) > 0
                             THEN (ISNULL(rl.qtd_recebida_loja, 0) - ISNULL(vl.qtd_vendida_loja, 0))
                             ELSE 0.000
                         END
                    ELSE CASE
                             WHEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0)) > 0
                             THEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0))
                             ELSE 0.000
                         END
                END
            ELSE
                CASE
                    WHEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0)) > 0
                    THEN (l.quantidade_inicial - ISNULL(vt.qtd_vendida_lote, 0))
                    ELSE 0.000
                END
        END
    AS DECIMAL(12,3))                                    AS quantidade_disponivel,
    ISNULL(vl.num_vendas_loja, 0)                        AS num_vendas_loja,
    ISNULL(vl.receita_loja, CAST(0.00 AS DECIMAL(14,2))) AS receita_loja,
    rl.data_primeira_rececao,
    rl.data_ultima_rececao,
    vl.data_ultima_venda
FROM rec_loja      AS rl
JOIN dbo.loja      AS lj ON lj.id_loja      = rl.id_loja
JOIN dbo.empresa   AS el ON el.id_empresa   = lj.id_empresa
JOIN dbo.lote      AS l  ON l.id_lote       = rl.id_lote
JOIN dbo.produto   AS p  ON p.id_produto    = l.id_produto
JOIN dbo.categoria AS c  ON c.id_categoria  = p.id_categoria
LEFT JOIN vnd_loja AS vl ON vl.id_lote      = rl.id_lote AND vl.id_loja = rl.id_loja
LEFT JOIN vnd_lote AS vt ON vt.id_lote      = rl.id_lote;
GO

CREATE OR ALTER VIEW dbo.v_produtos_minha_loja
AS
SELECT v.*
FROM dbo.v_produtos_por_loja AS v
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR v.id_loja = dbo.fn_sessao_loja();
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 3: OS ALERTAS ATIVOS (+ vistas isoladas por empresa/loja)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_alertas_ativos
AS
SELECT
    a.id_alerta,
    a.id_lote,
    l.codigo_lote,
    l.estado        AS estado_lote,
    p.codigo_ean,
    p.nome          AS nome_produto,
    a.id_evento,
    a.id_empresa,
    emp.nome        AS nome_empresa,
    a.id_loja,
    lj.codigo_loja,
    a.tipo_alerta,
    a.prioridade,
    CASE a.prioridade
        WHEN 'Alta'  THEN 1
        WHEN 'Media' THEN 2
        ELSE 3
    END             AS prioridade_ordem,
    a.nivel,
    CASE a.nivel
        WHEN 1 THEN 'Conforme'
        WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
        WHEN 3 THEN 'Grave'
        WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
    END             AS designacao_nivel,
    a.motivo,
    a.data_hora_geracao,
    a.estado
FROM dbo.alerta      AS a
JOIN dbo.lote        AS l   ON l.id_lote      = a.id_lote
JOIN dbo.produto     AS p   ON p.id_produto   = l.id_produto
LEFT JOIN dbo.empresa AS emp ON emp.id_empresa = a.id_empresa
LEFT JOIN dbo.loja   AS lj  ON lj.id_loja     = a.id_loja
WHERE a.estado = 'Ativo';
GO

CREATE OR ALTER VIEW dbo.v_alertas_empresa
AS
SELECT
    a.id_alerta,
    a.id_lote,
    l.codigo_lote,
    l.estado          AS estado_lote,
    p.codigo_ean,
    p.nome            AS nome_produto,
    a.id_evento,
    a.id_empresa,
    emp.nome          AS nome_empresa,
    a.id_loja,
    lj.codigo_loja,
    a.tipo_alerta,
    a.prioridade,
    CASE a.prioridade
        WHEN 'Alta'  THEN 1
        WHEN 'Media' THEN 2
        ELSE 3
    END               AS prioridade_ordem,
    a.nivel,
    CASE a.nivel
        WHEN 1 THEN 'Conforme'
        WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
        WHEN 3 THEN 'Grave'
        WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
    END               AS designacao_nivel,
    a.motivo,
    a.data_hora_geracao,
    a.estado,
    a.id_utilizador_resolucao,
    ur.nome           AS resolvido_por,
    a.data_hora_resolucao,
    a.nota_resolucao
FROM dbo.alerta          AS a
JOIN dbo.lote            AS l   ON l.id_lote       = a.id_lote
JOIN dbo.produto         AS p   ON p.id_produto    = l.id_produto
LEFT JOIN dbo.empresa    AS emp ON emp.id_empresa  = a.id_empresa
LEFT JOIN dbo.loja       AS lj  ON lj.id_loja      = a.id_loja
LEFT JOIN dbo.utilizador AS ur  ON ur.id_utilizador = a.id_utilizador_resolucao
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           a.id_empresa = dbo.fn_sessao_empresa()
           OR l.id_empresa_produtor = dbo.fn_sessao_empresa()
           OR EXISTS (
               SELECT 1
               FROM dbo.evento AS e
               WHERE e.id_lote    = a.id_lote
                 AND e.id_empresa = dbo.fn_sessao_empresa()
           )
       )
   );
GO

CREATE OR ALTER VIEW dbo.v_alertas_minha_loja
AS
SELECT
    a.id_alerta,
    a.id_lote,
    l.codigo_lote,
    l.estado          AS estado_lote,
    p.codigo_ean,
    p.nome            AS nome_produto,
    a.id_evento,
    a.id_empresa,
    emp.nome          AS nome_empresa,
    a.id_loja,
    lj.codigo_loja,
    a.tipo_alerta,
    a.prioridade,
    CASE a.prioridade
        WHEN 'Alta'  THEN 1
        WHEN 'Media' THEN 2
        ELSE 3
    END               AS prioridade_ordem,
    a.nivel,
    CASE a.nivel
        WHEN 1 THEN 'Conforme'
        WHEN 2 THEN CAST(N'Atenção' AS VARCHAR(20))
        WHEN 3 THEN 'Grave'
        WHEN 4 THEN CAST(N'Crítico' AS VARCHAR(20))
    END               AS designacao_nivel,
    a.motivo,
    a.data_hora_geracao,
    a.estado,
    a.id_utilizador_resolucao,
    ur.nome           AS resolvido_por,
    a.data_hora_resolucao,
    a.nota_resolucao
FROM dbo.alerta          AS a
JOIN dbo.lote            AS l   ON l.id_lote       = a.id_lote
JOIN dbo.produto         AS p   ON p.id_produto    = l.id_produto
LEFT JOIN dbo.empresa    AS emp ON emp.id_empresa  = a.id_empresa
LEFT JOIN dbo.loja       AS lj  ON lj.id_loja      = a.id_loja
LEFT JOIN dbo.utilizador AS ur  ON ur.id_utilizador = a.id_utilizador_resolucao
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_loja() IS NOT NULL
       AND (
           a.id_loja = dbo.fn_sessao_loja()
           OR (
               a.id_loja IS NULL
               AND EXISTS (
                   SELECT 1
                   FROM dbo.rececao_loja AS r
                   JOIN dbo.evento       AS e ON e.id_evento = r.id_evento
                   WHERE e.id_lote = a.id_lote
                     AND r.id_loja = dbo.fn_sessao_loja()
               )
           )
       )
   );
GO

CREATE OR ALTER VIEW dbo.v_notificacoes_utilizador
AS
SELECT
    n.id_notificacao,
    n.id_alerta,
    n.id_utilizador,
    n.data_hora_envio,
    n.lida,
    n.data_hora_leitura,
    a.id_lote,
    l.codigo_lote,
    p.nome       AS nome_produto,
    a.tipo_alerta,
    a.prioridade,
    a.nivel,
    a.motivo,
    a.estado     AS estado_alerta
FROM dbo.notificacao AS n
JOIN dbo.alerta      AS a ON a.id_alerta  = n.id_alerta
JOIN dbo.lote        AS l ON l.id_lote    = a.id_lote
JOIN dbo.produto     AS p ON p.id_produto = l.id_produto
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR n.id_utilizador = dbo.fn_sessao_utilizador();
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 4: CLASSIFICAÇÃO DOS FORNECEDORES
 *   Corrige C.1: atribui alertas sem id_empresa (Validade, TransitoLongo,
 *   Recolha, CadeiaComprometida) ao produtor do lote via COALESCE.
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_classificacao_fornecedores
AS
WITH alertas_por_empresa AS (
    SELECT
        COALESCE(a.id_empresa, l.id_empresa_produtor) AS id_empresa_resp,
        COUNT(*)                                      AS total_alertas,
        SUM(CASE WHEN a.estado = 'Ativo' THEN 1 ELSE 0 END) AS alertas_ativos,
        SUM(CASE WHEN a.prioridade = 'Alta' THEN 1 ELSE 0 END) AS alertas_alta,
        SUM(CASE WHEN a.nivel IN (3, 4) THEN 1 ELSE 0 END) AS alertas_nivel_3_4,
        SUM(CASE WHEN a.nivel = 4 THEN 1 ELSE 0 END)  AS alertas_nivel_4,
        SUM(CASE WHEN a.nivel = 3 THEN 1 ELSE 0 END)  AS alertas_nivel_3,
        SUM(CASE WHEN a.nivel = 2 THEN 1 ELSE 0 END)  AS alertas_nivel_2
    FROM dbo.alerta AS a
    JOIN dbo.lote   AS l ON l.id_lote = a.id_lote
    GROUP BY COALESCE(a.id_empresa, l.id_empresa_produtor)
),
base AS (
    SELECT
        emp.id_empresa,
        emp.gln,
        emp.nome,
        emp.tipo_empresa,
        emp.pais,
        emp.cidade,
        (SELECT COUNT(*) FROM dbo.lote   AS l WHERE l.id_empresa_produtor = emp.id_empresa) AS total_lotes_produzidos,
        (SELECT COUNT(*) FROM dbo.evento AS e WHERE e.id_empresa          = emp.id_empresa) AS total_eventos,
        (SELECT COUNT(*) FROM dbo.certificacao AS ct WHERE ct.id_empresa  = emp.id_empresa AND ct.data_validade >= CAST(GETDATE() AS DATE)) AS certificacoes_validas,
        ISNULL(ap.total_alertas, 0)     AS total_alertas,
        ISNULL(ap.alertas_ativos, 0)    AS alertas_ativos,
        ISNULL(ap.alertas_alta, 0)      AS alertas_alta,
        ISNULL(ap.alertas_nivel_3_4, 0) AS alertas_nivel_3_4,
        CASE
            WHEN 100 - (ISNULL(ap.alertas_nivel_4, 0) * 15 + ISNULL(ap.alertas_nivel_3, 0) * 8 + ISNULL(ap.alertas_nivel_2, 0) * 3) < 0
            THEN 0
            ELSE 100 - (ISNULL(ap.alertas_nivel_4, 0) * 15 + ISNULL(ap.alertas_nivel_3, 0) * 8 + ISNULL(ap.alertas_nivel_2, 0) * 3)
        END AS pontuacao_conformidade
    FROM dbo.empresa AS emp
    LEFT JOIN alertas_por_empresa AS ap ON ap.id_empresa_resp = emp.id_empresa
    WHERE emp.tipo_empresa <> 'Loja'
)
SELECT
    id_empresa,
    gln,
    nome,
    tipo_empresa,
    pais,
    cidade,
    total_lotes_produzidos,
    total_eventos,
    certificacoes_validas,
    total_alertas,
    alertas_ativos,
    alertas_alta,
    alertas_nivel_3_4,
    pontuacao_conformidade,
    CASE
        WHEN pontuacao_conformidade >= 90 AND alertas_alta = 0 THEN 'Excelente'
        WHEN pontuacao_conformidade >= 75                      THEN 'Conforme'
        WHEN pontuacao_conformidade >= 50                      THEN CAST(N'Atenção' AS VARCHAR(20))
        ELSE CAST(N'Crítico' AS VARCHAR(20))
    END AS classificacao
FROM base;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 5: RASTREABILIDADE COMPLETA DE UM LOTE (+ certificações)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_rastreabilidade_lote
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    l.estado               AS estado_lote,
    l.pais_origem,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    p.id_produto,
    p.codigo_ean,
    p.nome                 AS nome_produto,
    c.nome                 AS categoria,
    p.unidade,
    p.temp_min,
    p.temp_max,
    p.conservacao,
    l.id_empresa_produtor,
    ep.gln                 AS gln_produtor,
    ep.nome                AS nome_produtor,
    ep.pais                AS pais_produtor,
    e.id_evento,
    e.ordem_lote,
    e.tipo_evento,
    e.data_hora,
    e.id_empresa,
    ee.gln                 AS gln_entidade,
    ee.nome                AS nome_entidade,
    ee.tipo_empresa        AS tipo_entidade,
    ee.pais                AS pais_entidade,
    ee.cidade              AS cidade_entidade,
    e.localizacao,
    e.latitude,
    e.longitude,
    e.temperatura,
    e.origem,
    e.destino,
    e.id_evento_corrigido,
    e.motivo_correcao,
    e.observacoes,
    u.nome                 AS registado_por,
    b.id_bloco,
    b.hash_anterior,
    b.hash_actual,
    b.valor_aleatorio,
    b.data_hora_registo    AS data_hora_bloco,
    v.quantidade           AS quantidade_vendida,
    v.preco_unitario,
    rl.quantidade          AS quantidade_recebida_loja,
    docs.documentos_resumo
FROM dbo.lote         AS l
JOIN dbo.produto      AS p  ON p.id_produto    = l.id_produto
JOIN dbo.categoria    AS c  ON c.id_categoria  = p.id_categoria
JOIN dbo.empresa      AS ep ON ep.id_empresa   = l.id_empresa_produtor
JOIN dbo.evento       AS e  ON e.id_lote       = l.id_lote
JOIN dbo.empresa      AS ee ON ee.id_empresa   = e.id_empresa
JOIN dbo.utilizador   AS u  ON u.id_utilizador = e.id_utilizador
LEFT JOIN dbo.bloco   AS b  ON b.id_evento     = e.id_evento AND b.id_lote = e.id_lote
LEFT JOIN dbo.venda   AS v  ON v.id_evento     = e.id_evento
LEFT JOIN dbo.rececao_loja AS rl ON rl.id_evento = e.id_evento
OUTER APPLY (
    SELECT STRING_AGG(
        CAST(CONCAT(d.tipo_documento, ':', d.referencia) AS VARCHAR(MAX)),
        ', '
    ) WITHIN GROUP (ORDER BY d.tipo_documento ASC, d.referencia ASC) AS documentos_resumo
    FROM dbo.evento_documento AS ed
    JOIN dbo.documento        AS d  ON d.id_documento = ed.id_documento
    WHERE ed.id_evento = e.id_evento
) AS docs;
GO

CREATE OR ALTER VIEW dbo.v_certificacoes_lote
AS
SELECT DISTINCT
    l.id_lote,
    l.codigo_lote,
    emp.id_empresa,
    emp.gln,
    emp.nome               AS nome_empresa,
    emp.tipo_empresa,
    ct.id_certificacao,
    ct.nome_certificacao,
    ct.organismo,
    ct.numero,
    ct.data_emissao,
    ct.data_validade,
    CASE WHEN ct.data_validade >= CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END AS valida_hoje
FROM dbo.lote         AS l
JOIN dbo.empresa      AS emp ON emp.id_empresa = l.id_empresa_produtor
                             OR EXISTS (
                                 SELECT 1
                                 FROM dbo.evento AS e
                                 WHERE e.id_lote    = l.id_lote
                                   AND e.id_empresa = emp.id_empresa
                             )
JOIN dbo.certificacao AS ct  ON ct.id_empresa = emp.id_empresa;
GO

/* ============================================================================
 * VISTA OBRIGATÓRIA 6: ESTADO DAS CADEIAS (BOOKLEDGER)
 * ============================================================================ */

CREATE OR ALTER VIEW dbo.v_estado_cadeias
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    p.codigo_ean,
    p.nome                AS nome_produto,
    emp.nome              AS nome_produtor,
    l.estado              AS estado_lote,
    val.num_eventos       AS total_eventos,
    val.num_blocos        AS total_blocos,
    val.resultado         AS estado_cadeia,
    val.id_bloco_falha,
    val.detalhe           AS detalhe_validacao,
    ult.data_hora         AS ultima_validacao_auditoria,
    ult.resultado         AS ultimo_resultado_auditoria
FROM dbo.lote    AS l
JOIN dbo.produto AS p   ON p.id_produto = l.id_produto
JOIN dbo.empresa AS emp ON emp.id_empresa = l.id_empresa_produtor
CROSS APPLY dbo.fn_validar_lote(l.id_lote) AS val
OUTER APPLY (
    SELECT TOP (1) av.data_hora, av.resultado
    FROM dbo.auditoria_validacao AS av
    WHERE av.id_lote = l.id_lote
    ORDER BY av.data_hora DESC, av.id_validacao DESC
) AS ult;
GO

/* ============================================================================
 * VISTAS DE ESTATÍSTICAS OBRIGATÓRIAS (SECÇÃO 12 — RF11)
 * ============================================================================ */

-- Lotes atualmente em transporte: mede desde o INÍCIO do trânsito atual
-- (após o último evento não-Transporte/não-Expedicao), sem reset em leituras intermédias!
CREATE OR ALTER VIEW dbo.v_lotes_em_transporte
AS
WITH ult_op AS (
    SELECT
        e.id_lote,
        e.tipo_evento,
        e.data_hora,
        e.localizacao,
        e.ordem_lote,
        ROW_NUMBER() OVER (PARTITION BY e.id_lote ORDER BY e.data_hora DESC, e.ordem_lote DESC, e.id_evento DESC) AS rn
    FROM dbo.evento AS e
    WHERE e.tipo_evento <> 'Correcao'
),
ult_nao_transporte AS (
    SELECT
        e.id_lote,
        MAX(e.ordem_lote) AS max_ordem_nao_trans
    FROM dbo.evento AS e
    WHERE e.tipo_evento NOT IN ('Transporte', 'Expedicao', 'Correcao')
    GROUP BY e.id_lote
),
inicio_leg AS (
    SELECT
        e.id_lote,
        MIN(e.data_hora) AS inicio_transporte
    FROM dbo.evento AS e
    LEFT JOIN ult_nao_transporte AS u ON u.id_lote = e.id_lote
    WHERE e.tipo_evento IN ('Transporte', 'Expedicao')
      AND e.ordem_lote > ISNULL(u.max_ordem_nao_trans, 0)
    GROUP BY e.id_lote
)
SELECT
    l.id_lote,
    l.codigo_lote,
    p.nome                                                         AS nome_produto,
    il.inicio_transporte,
    uo.data_hora                                                   AS ultimo_evento_transporte,
    uo.localizacao                                                 AS ultima_localizacao,
    CAST(DATEDIFF(MINUTE, il.inicio_transporte, GETDATE()) / 60.0 AS DECIMAL(10,2)) AS horas_em_transporte,
    CASE WHEN DATEDIFF(MINUTE, il.inicio_transporte, GETDATE()) > 2880 THEN 1 ELSE 0 END AS mais_de_48h
FROM ult_op      AS uo
JOIN dbo.lote    AS l  ON l.id_lote    = uo.id_lote
JOIN dbo.produto AS p  ON p.id_produto = l.id_produto
JOIN inicio_leg  AS il ON il.id_lote   = l.id_lote
WHERE uo.rn = 1
  AND uo.tipo_evento IN ('Transporte', 'Expedicao')
  AND l.estado = 'Disponivel';
GO

-- Novos lotes no último mês por fornecedor e por país (Secção 12 #5)
CREATE OR ALTER VIEW dbo.v_novos_lotes_ultimo_mes
AS
SELECT
    emp.id_empresa,
    emp.gln,
    emp.nome            AS nome_fornecedor,
    l.pais_origem,
    COUNT(*)            AS total_novos_lotes,
    SUM(l.quantidade_inicial) AS quantidade_total
FROM dbo.lote    AS l
JOIN dbo.empresa AS emp ON emp.id_empresa = l.id_empresa_produtor
WHERE l.data_producao >= DATEADD(MONTH, -1, CAST(GETDATE() AS DATE))
   OR l.data_registo  >= DATEADD(MONTH, -1, SYSDATETIME())
GROUP BY emp.id_empresa, emp.gln, emp.nome, l.pais_origem;
GO

-- Evolução das quebras da cadeia de frio ao longo do tempo (Secção 12 #7 — matplotlib)
CREATE OR ALTER VIEW dbo.v_quebras_frio_evolucao
AS
SELECT
    CAST(COALESCE(e.data_hora, a.data_hora_geracao) AS DATE) AS data_ocorrencia,
    CONVERT(CHAR(7), COALESCE(e.data_hora, a.data_hora_geracao), 126) AS ano_mes,
    COUNT(*)                                                 AS total_quebras,
    SUM(CASE WHEN a.nivel = 3 THEN 1 ELSE 0 END)             AS quebras_nivel_3,
    SUM(CASE WHEN a.nivel = 4 THEN 1 ELSE 0 END)             AS quebras_nivel_4,
    COUNT(DISTINCT a.id_lote)                                AS lotes_afetados
FROM dbo.alerta      AS a
LEFT JOIN dbo.evento AS e ON e.id_evento = a.id_evento
WHERE a.tipo_alerta = 'QuebraFrio'
GROUP BY
    CAST(COALESCE(e.data_hora, a.data_hora_geracao) AS DATE),
    CONVERT(CHAR(7), COALESCE(e.data_hora, a.data_hora_geracao), 126);
GO

-- Estatísticas globais consolidadas (Secção 12 #1..#6)
CREATE OR ALTER VIEW dbo.v_estatisticas_globais
AS
SELECT
    (SELECT COUNT(*) FROM dbo.alerta WHERE estado = 'Ativo' AND nivel IN (3, 4)) AS alertas_ativos_nivel_3_4,
    (SELECT COUNT(*) FROM dbo.alerta WHERE nivel IN (3, 4))                      AS alertas_total_nivel_3_4,
    (SELECT COUNT(*) FROM dbo.lote)                                              AS total_lotes,
    (SELECT COUNT(*) FROM dbo.lote WHERE estado = 'Disponivel')                  AS lotes_disponiveis,
    (SELECT COUNT(*) FROM dbo.lote WHERE estado = 'Esgotado')                    AS lotes_esgotados,
    (SELECT COUNT(*) FROM dbo.lote WHERE estado = 'Recolhido')                   AS lotes_recolhidos,
    (
        SELECT COUNT(*)
        FROM dbo.lote
        WHERE estado = 'Disponivel'
          AND data_validade >= CAST(GETDATE() AS DATE)
          AND DATEDIFF(DAY, CAST(GETDATE() AS DATE), data_validade) < 7
    ) AS lotes_validade_7_dias,
    (
        SELECT COUNT(*)
        FROM dbo.lote
        WHERE estado = 'Disponivel'
          AND data_validade < CAST(GETDATE() AS DATE)
    ) AS lotes_expirados,
    (SELECT COUNT(*) FROM dbo.v_lotes_em_transporte WHERE mais_de_48h = 1)       AS lotes_em_transporte_48h,
    (SELECT COUNT(*) FROM dbo.v_estado_cadeias WHERE estado_cadeia = 'Valida')   AS cadeias_validas,
    -- Mesmo critério dos alertas de sp_validar_lote: um lote acabado de criar, ainda sem
    -- eventos (SemBlocos), não tem cadeia e por isso não conta como comprometido
    (SELECT COUNT(*) FROM dbo.v_estado_cadeias
      WHERE estado_cadeia IN ('CadeiaComprometida', 'EncadeamentoQuebrado', 'EventoNaoSelado')) AS cadeias_comprometidas;
GO

-- Estatísticas por loja (+ versão isolada para GestorLoja — App B, RF11)
CREATE OR ALTER VIEW dbo.v_estatisticas_loja
AS
SELECT
    lj.id_loja,
    lj.codigo_loja,
    emp.nome        AS nome_loja,
    emp.cidade,
    lj.responsavel,
    COUNT(DISTINCT pl.id_lote) AS total_lotes_recebidos,
    SUM(CASE WHEN pl.estado_lote = 'Disponivel' AND pl.quantidade_disponivel > 0 THEN 1 ELSE 0 END) AS lotes_disponiveis,
    SUM(CASE WHEN pl.estado_lote = 'Recolhido' THEN 1 ELSE 0 END) AS lotes_recolhidos,
    SUM(CASE WHEN pl.estado_lote = 'Disponivel' AND pl.dias_ate_validade BETWEEN 0 AND 6 THEN 1 ELSE 0 END) AS lotes_validade_7_dias,
    ISNULL(SUM(pl.num_vendas_loja), 0)       AS total_vendas,
    ISNULL(SUM(pl.quantidade_vendida_loja), CAST(0.000 AS DECIMAL(12,3))) AS quantidade_total_vendida,
    ISNULL(SUM(pl.receita_loja), CAST(0.00 AS DECIMAL(14,2))) AS receita_total,
    (
        SELECT COUNT(*)
        FROM dbo.alerta AS a
        WHERE a.estado = 'Ativo'
          AND (
              a.id_loja = lj.id_loja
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
    ) AS alertas_ativos_loja,
    (
        SELECT COUNT(*)
        FROM dbo.alerta AS a
        WHERE a.estado = 'Ativo'
          AND a.nivel IN (3, 4)
          AND (
              a.id_loja = lj.id_loja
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
    ) AS alertas_nivel_3_4_loja
FROM dbo.loja AS lj
JOIN dbo.empresa AS emp ON emp.id_empresa = lj.id_empresa
LEFT JOIN dbo.v_produtos_por_loja AS pl ON pl.id_loja = lj.id_loja
GROUP BY lj.id_loja, lj.codigo_loja, emp.nome, emp.cidade, lj.responsavel;
GO

CREATE OR ALTER VIEW dbo.v_estatisticas_minha_loja
AS
SELECT el.*
FROM dbo.v_estatisticas_loja AS el
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR el.id_loja = dbo.fn_sessao_loja();
GO

/* ============================================================================
 * VISTAS OPERACIONAIS COM ISOLAMENTO POR EMPRESA / PERFIL (App A e App C)
 * ============================================================================ */

-- Lotes isolados à empresa do Operador autenticado (produtor OU interveniente em eventos)
CREATE OR ALTER VIEW dbo.v_lotes_empresa
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    l.id_produto,
    p.codigo_ean,
    p.nome                AS nome_produto,
    c.nome                AS categoria,
    p.unidade,
    p.temp_min,
    p.temp_max,
    l.id_empresa_produtor,
    emp.gln               AS gln_produtor,
    emp.nome              AS nome_produtor,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    l.pais_origem,
    l.estado,
    l.data_registo,
    (SELECT COUNT(*) FROM dbo.evento AS e WHERE e.id_lote = l.id_lote) AS total_eventos,
    (SELECT COUNT(*) FROM dbo.bloco  AS b WHERE b.id_lote = l.id_lote) AS total_blocos
FROM dbo.lote      AS l
JOIN dbo.produto   AS p   ON p.id_produto   = l.id_produto
JOIN dbo.categoria AS c   ON c.id_categoria = p.id_categoria
JOIN dbo.empresa   AS emp ON emp.id_empresa = l.id_empresa_produtor
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           l.id_empresa_produtor = dbo.fn_sessao_empresa()
           OR EXISTS (
               SELECT 1
               FROM dbo.evento AS e
               WHERE e.id_lote    = l.id_lote
                 AND e.id_empresa = dbo.fn_sessao_empresa()
           )
       )
   );
GO

-- Eventos isolados aos lotes da empresa do Operador autenticado
CREATE OR ALTER VIEW dbo.v_eventos_empresa
AS
SELECT
    e.id_evento,
    e.id_lote,
    l.codigo_lote,
    e.ordem_lote,
    e.tipo_evento,
    e.data_hora,
    e.id_empresa,
    emp.gln         AS gln_entidade,
    emp.nome        AS nome_entidade,
    e.localizacao,
    e.latitude,
    e.longitude,
    e.temperatura,
    e.origem,
    e.destino,
    e.id_evento_corrigido,
    e.motivo_correcao,
    e.observacoes,
    b.id_bloco,
    b.hash_actual,
    CASE WHEN e.id_empresa = dbo.fn_sessao_empresa() THEN 1 ELSE 0 END AS pertence_minha_empresa
FROM dbo.evento    AS e
JOIN dbo.lote      AS l   ON l.id_lote    = e.id_lote
JOIN dbo.empresa   AS emp ON emp.id_empresa = e.id_empresa
LEFT JOIN dbo.bloco AS b  ON b.id_evento  = e.id_evento AND b.id_lote = e.id_lote
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           l.id_empresa_produtor = dbo.fn_sessao_empresa()
           OR EXISTS (
               SELECT 1
               FROM dbo.evento AS ex
               WHERE ex.id_lote    = e.id_lote
                 AND ex.id_empresa = dbo.fn_sessao_empresa()
           )
       )
   );
GO

-- Documentos isolados aos eventos da empresa (N:M — impede fuga de docs entre concorrentes)
CREATE OR ALTER VIEW dbo.v_documentos_empresa
AS
SELECT
    ed.id_evento_documento,
    ed.id_evento,
    e.id_lote,
    l.codigo_lote,
    e.ordem_lote,
    e.tipo_evento,
    d.id_documento,
    d.tipo_documento,
    d.referencia,
    d.data_emissao,
    d.entidade_emissora,
    d.hash_ficheiro,
    d.nome_ficheiro,
    ed.data_associacao
FROM dbo.evento_documento AS ed
JOIN dbo.documento        AS d ON d.id_documento = ed.id_documento
JOIN dbo.evento           AS e ON e.id_evento    = ed.id_evento
JOIN dbo.lote             AS l ON l.id_lote      = e.id_lote
WHERE ISNULL(IS_ROLEMEMBER('db_owner'), 0) = 1
   OR dbo.fn_sessao_perfil() = 'Administrador'
   OR (
       dbo.fn_sessao_empresa() IS NOT NULL
       AND (
           e.id_empresa          = dbo.fn_sessao_empresa()
           OR l.id_empresa_produtor = dbo.fn_sessao_empresa()
       )
   );
GO

-- Catálogos de apoio (sem dados sensíveis)
CREATE OR ALTER VIEW dbo.v_produtos_catalogo
AS
SELECT
    p.id_produto,
    p.codigo_ean,
    p.nome,
    c.id_categoria,
    c.nome AS categoria,
    p.descricao,
    p.unidade,
    p.validade_dias,
    p.conservacao,
    p.temp_min,
    p.temp_max,
    p.perecivel
FROM dbo.produto   AS p
JOIN dbo.categoria AS c ON c.id_categoria = p.id_categoria;
GO

CREATE OR ALTER VIEW dbo.v_empresas_catalogo
AS
SELECT
    emp.id_empresa,
    emp.gln,
    emp.nome,
    emp.tipo_empresa,
    emp.pais,
    emp.cidade,
    lj.id_loja,
    lj.codigo_loja
FROM dbo.empresa  AS emp
LEFT JOIN dbo.loja AS lj ON lj.id_empresa = emp.id_empresa;
GO

-- Pesquisa pública de lotes por código ou EAN (App C — Consumidor e Administrador, RF09)
CREATE OR ALTER VIEW dbo.v_lotes_publico
AS
SELECT
    l.id_lote,
    l.codigo_lote,
    p.codigo_ean,
    p.nome             AS nome_produto,
    c.nome             AS categoria,
    p.unidade,
    p.conservacao,
    p.temp_min,
    p.temp_max,
    emp.gln            AS gln_produtor,
    emp.nome           AS nome_produtor,
    l.pais_origem,
    l.data_producao,
    l.data_validade,
    l.quantidade_inicial,
    l.estado,
    (SELECT COUNT(*) FROM dbo.bloco AS b WHERE b.id_lote = l.id_lote) AS total_blocos
FROM dbo.lote      AS l
JOIN dbo.produto   AS p   ON p.id_produto   = l.id_produto
JOIN dbo.categoria AS c   ON c.id_categoria = p.id_categoria
JOIN dbo.empresa   AS emp ON emp.id_empresa = l.id_empresa_produtor;
GO

-- Auditoria de validações (App C — exclusivo Administrador)
CREATE OR ALTER VIEW dbo.v_auditoria_validacoes
AS
SELECT
    av.id_validacao,
    av.data_hora,
    av.id_utilizador,
    u.username,
    u.nome        AS nome_utilizador,
    av.login_bd,
    av.id_lote,
    l.codigo_lote,
    av.ambito,
    av.resultado,
    av.num_blocos,
    av.id_bloco_falha,
    av.detalhe
FROM dbo.auditoria_validacao AS av
JOIN dbo.utilizador          AS u ON u.id_utilizador = av.id_utilizador
JOIN dbo.lote                AS l ON l.id_lote       = av.id_lote;
GO

-- Gestão de utilizadores (App C — exclusivo Administrador, nunca expõe password_hash/salt)
CREATE OR ALTER VIEW dbo.v_utilizadores_admin
AS
SELECT
    u.id_utilizador,
    u.username,
    u.nome,
    u.perfil,
    u.id_empresa,
    emp.nome       AS nome_empresa,
    emp.gln        AS gln_empresa,
    lj.codigo_loja,
    u.ativo,
    u.notificar_alertas_alta,
    u.data_criacao,
    u.ultimo_acesso
FROM dbo.utilizador   AS u
LEFT JOIN dbo.empresa AS emp ON emp.id_empresa = u.id_empresa
LEFT JOIN dbo.loja    AS lj  ON lj.id_empresa  = u.id_empresa;
GO

PRINT N'05_vistas.sql concluído: 6 vistas obrigatórias, vistas de estatísticas e vistas isoladas por perfil criadas.';
GO
GO

PRINT N'=== [6/9] A criar índices idempotentes (06_indices.sql) ===';

/* ===== 06_indices.sql ===== */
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
GO

PRINT N'=== [7/9] A configurar roles e privilégios mínimos (07_seguranca.sql) ===';

/* ===== 07_seguranca.sql ===== */
/* ============================================================================
 * 07_seguranca.sql
 * Controlo de acessos e princípio do privilégio mínimo (Secção 9 / RNF03):
 *   - 4 roles de base de dados: rl_admin, rl_operador, rl_gestor_loja, rl_consumidor
 *   - Nenhum utilizador de aplicação pode alterar ou apagar blocos/eventos
 *   - Consumidor tem acesso apenas de leitura (+ validação auditada via SP)
 *   - Operador tem isolamento por empresa e permissão para importação CSV (RF05)
 *   - Sem palavras-passe hardcoded em claro (logins criados à parte em 10_logins.sql)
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
 * 7. LOGINS / UTILIZADORES DE BD DAS APLICAÇÕES
 *    A criação dos 4 logins (app_admin, app_operador, app_gestor_loja,
 *    app_consumidor) está em 10_logins.sql, executado à parte com as
 *    palavras-passe passadas por variáveis SQLCMD (nunca guardadas em claro).
 * ============================================================================ */

PRINT N'07_seguranca.sql concluído: 4 roles com privilégios mínimos (GRANT/REVOKE/DENY) configuradas.';
GO
GO

PRINT N'=== [8/9] A carregar dados oficiais de TG/csv/ (08_dados_csv_oficiais.sql) ===';

/* ===== 08_dados_csv_oficiais.sql ===== */
/* ============================================================================
 * 08_dados_csv_oficiais.sql
 * GERADO AUTOMATICAMENTE por TG/loader/gerar_sql_csv.py a partir de TG/csv/.
 * NÃO editar manualmente — execute novamente gerar_sql_csv.py se atualizar CSVs.
 *
 * Contagens oficiais verificadas:
 *   - categorias      : 7
 *   - produtos        : 14
 *   - empresas        : 28 (inclui 5 lojas)
 *   - certificacoes   : 24
 *   - lojas           : 5
 *   - lotes           : 14
 *   - eventos / blocos: 355 (inclui 44 receções em loja e 82 vendas)
 *   - vendas          : 82 (associação 1-a-1 sem duplicar eventos)
 *   - documentos      : 184 únicos (294 associações N:M)
 * ============================================================================ */

USE RastreabilidadeBD;
GO

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Garante o utilizador Administrador inicial para autoria da carga oficial (FK evento.id_utilizador)
IF NOT EXISTS (SELECT 1 FROM dbo.utilizador WHERE username = 'admin')
BEGIN
    INSERT INTO dbo.utilizador (
        username, nome, password_hash, password_salt, iteracoes,
        perfil, id_empresa, ativo, notificar_alertas_alta
    )
    VALUES (
        'admin', N'Administrador do Sistema',
        '1275A2A4109270AA719CC01EB4A94721FE2C64CD0D0F193791B1F4F345D12920', 'A1B2C3D4E5F60718293A4B5C6D7E8F90', 200000,
        'Administrador', NULL, 1, 1
    );
END
GO

-- 1) Produtos (TG/csv/produtos.csv)
TRUNCATE TABLE dbo.stg_produtos;
INSERT INTO dbo.stg_produtos (codigo_ean, nome, categoria, descricao, unidade, validade_dias, temp_min, temp_max, conservacao) VALUES
    (N'5602640478901', N'Mirtilo do Fundão (125 g)', N'Fruta', N'Mirtilo fresco em cuvete de 125 g', N'emb', N'14', N'0.00', N'4.00', N'Refrigerado, 0 a 4 °C'),
    (N'5606950388417', N'Cereja do Fundão IGP', N'Fruta', N'Cereja fresca a granel, calibre 28+', N'kg', N'10', N'0.00', N'4.00', N'Refrigerado, 0 a 4 °C'),
    (N'5607141152756', N'Queijo Serra da Estrela DOP (Seia)', N'Lacticínios', N'Queijo de ovelha amanteigado, peça de cerca de 1 kg', N'un', N'60', N'2.00', N'8.00', N'Refrigerado, 2 a 8 °C'),
    (N'5602941231502', N'Presunto de Beja', N'Charcutaria', N'Presunto curado de porco alentejano, ao corte', N'kg', N'365', N'0.00', N'20.00', N'Local fresco e seco, até 20 °C'),
    (N'5606488940231', N'Posta Mirandesa DOP', N'Carne', N'Posta de novilho de raça Mirandesa, embalada em vácuo', N'kg', N'6', N'0.00', N'4.00', N'Refrigerado, 0 a 4 °C'),
    (N'7036844084084', N'Salmão da Noruega (viveiro)', N'Peixe', N'Salmão fresco inteiro, de aquacultura', N'kg', N'7', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 °C'),
    (N'5602018548052', N'Robalo da Costa Vicentina (viveiro)', N'Peixe', N'Robalo fresco inteiro, de aquacultura', N'kg', N'7', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 °C'),
    (N'5603043835629', N'Dourada de Viana do Castelo (aquacultura)', N'Peixe', N'Dourada fresca inteira, de aquacultura', N'kg', N'7', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 °C'),
    (N'5607878942248', N'Truta de Manteigas', N'Peixe', N'Truta arco-íris fresca, eviscerada', N'kg', N'6', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 °C'),
    (N'5602670851804', N'Bacalhau da Noruega (graúdo)', N'Peixe', N'Bacalhau seco e salgado, cura tradicional', N'kg', N'365', N'0.00', N'20.00', N'Local fresco e seco, até 20 °C'),
    (N'7891043302410', N'Picanha do Brasil (congelada)', N'Carne', N'Picanha de bovino, congelada e embalada em vácuo', N'kg', N'540', N'-25.00', N'-18.00', N'Congelado, −25 a −18 °C'),
    (N'5601492901698', N'Soja em grão do Brasil (1 kg)', N'Mercearia', N'Soja amarela em grão, saco de 1 kg', N'un', N'365', N'5.00', N'25.00', N'Local fresco e seco'),
    (N'8462374262026', N'Alface romana da Andaluzia', N'Hortícolas', N'Alface romana fresca, unidade', N'un', N'7', N'1.00', N'5.00', N'Refrigerado, 1 a 5 °C'),
    (N'5607079711346', N'Líchias de Madagáscar (500 g)', N'Fruta', N'Líchias frescas em cuvete de 500 g', N'un', N'21', N'1.00', N'5.00', N'Refrigerado, 1 a 5 °C');
GO
EXEC dbo.sp_importar_produtos;
GO

-- 2) Fornecedores e Lojas enquanto Empresas (TG/csv/fornecedores.csv)
TRUNCATE TABLE dbo.stg_fornecedores;
INSERT INTO dbo.stg_fornecedores (gln, id_fiscal, nome, tipo, pais, morada, cidade) VALUES
    (N'5603045499874', N'510939759', N'Frutas da Gardunha, Lda.', N'Produtor', N'PT', N'Estrada da Gardunha, 12', N'Fundão'),
    (N'5606802351842', N'511709145', N'Queijaria Encosta da Estrela, Lda.', N'Produtor', N'PT', N'Rua do Mondego, 45', N'Seia'),
    (N'5604113960579', N'512398011', N'Salsicharia Planície de Beja, Lda.', N'Transformador', N'PT', N'Zona Industrial, lote 8', N'Beja'),
    (N'5600617871458', N'513421106', N'Criadores do Planalto Mirandês, CRL', N'Produtor', N'PT', N'Largo da Feira, 3', N'Miranda do Douro'),
    (N'5603026207467', N'514997052', N'Matadouro Terra Fria, S.A.', N'Transformador', N'PT', N'Estrada Nacional 218', N'Miranda do Douro'),
    (N'5608581427787', N'515973483', N'Aquicultura Costa Vicentina, Lda.', N'Produtor', N'PT', N'Sítio da Carrapateira', N'Aljezur'),
    (N'5608047999667', N'516746529', N'Aquacultura Foz do Lima, Lda.', N'Produtor', N'PT', N'Doca Comercial, armazém 4', N'Viana do Castelo'),
    (N'5602537642965', N'517214237', N'Truticultura da Estrela, Lda.', N'Produtor', N'PT', N'Vale do Zêzere', N'Manteigas'),
    (N'5602487119371', N'518541959', N'Secagem Gafanha, Lda.', N'Transformador', N'PT', N'Rua da Seca, 21', N'Ílhavo'),
    (N'5605782299427', N'519186966', N'Grãos do Tejo, Lda.', N'Transformador', N'PT', N'Parque Industrial, pavilhão 6', N'Vila Franca de Xira'),
    (N'5609382078222', N'520413946', N'Frutas do Índico Importação, Lda.', N'Distribuidor', N'PT', N'MARL, pavilhão C', N'Loures'),
    (N'5606135374426', N'521251249', N'TransFrio Ibérica, Lda.', N'Transportadora', N'PT', N'Rua dos Camionistas, 7', N'Pombal'),
    (N'5606628898903', N'522923860', N'Transportes Serra da Estrela, Lda.', N'Transportadora', N'PT', N'Zona Industrial do Tortosendo', N'Covilhã'),
    (N'5601967985024', N'523140479', N'Linha Atlântica de Contentores, S.A.', N'Transportadora', N'PT', N'Avenida Infante D. Henrique, 300', N'Lisboa'),
    (N'5608310505236', N'524434921', N'Logística Alimentar Centro, S.A.', N'Distribuidor', N'PT', N'Parque Logístico de Pombal', N'Pombal'),
    (N'5609524929894', N'525178406', N'Supermercados Rede Lusa Lisboa, Lda.', N'Loja', N'PT', N'Avenida da Igreja, 50', N'Lisboa'),
    (N'5607088435424', N'526506415', N'Supermercados Rede Lusa Coimbra, Lda.', N'Loja', N'PT', N'Rua General Humberto Delgado, 210', N'Coimbra'),
    (N'5605435732752', N'527816574', N'Supermercados Rede Lusa Covilhã, Lda.', N'Loja', N'PT', N'Avenida 25 de Abril, 18', N'Covilhã'),
    (N'5604943302686', N'528862383', N'Supermercados Rede Lusa Viseu, Lda.', N'Loja', N'PT', N'Rua do Comércio, 88', N'Viseu'),
    (N'5601449115413', N'529432854', N'Supermercados Rede Lusa Aveiro, Lda.', N'Loja', N'PT', N'Rua de São Bernardo, 15', N'Aveiro'),
    (N'7023113377343', N'912345688', N'Pescas do Norte AS', N'Produtor', N'NO', N'Havnegata 12', N'Ålesund'),
    (N'7061873340962', N'923456716', N'Ålesund Saltfisk AS', N'Transformador', N'NO', N'Kaiveien 4', N'Ålesund'),
    (N'7010587286318', N'934567129', N'Fjordlaks Havbruk AS', N'Produtor', N'NO', N'Fillan næringspark 2', N'Hitra'),
    (N'7095262556818', N'945671238', N'Nordlys Frakt AS', N'Transportadora', N'NO', N'Terminalveien 9', N'Trondheim'),
    (N'7897813586677', N'12.345.678/0001-95', N'Frigorífico Pampa Ltda.', N'Produtor', N'BR', N'Rodovia BR-163, km 470', N'Campo Grande'),
    (N'7894317736546', N'23.456.789/0001-95', N'Cooperativa Agrícola do Cerrado', N'Produtor', N'BR', N'Avenida Presidente Vargas, 1200', N'Rio Verde'),
    (N'8471678673506', N'B04123458', N'Hortalizas del Poniente S.L.', N'Produtor', N'ES', N'Carretera de Almerimar, km 3', N'El Ejido'),
    (N'3007735517732', N'4000123456', N'Litchi Tamatave SARL', N'Produtor', N'MG', N'Route d’Ivoloina, BP 210', N'Toamasina');
GO
EXEC dbo.sp_importar_fornecedores;
GO

-- 3) Certificações (TG/csv/certificacoes.csv)
TRUNCATE TABLE dbo.stg_certificacoes;
INSERT INTO dbo.stg_certificacoes (gln, certificacao, organismo, numero, validade) VALUES
    (N'5603045499874', N'GLOBALG.A.P.', N'SGS Portugal', N'GGN-4063061852371', N'2027-03-31'),
    (N'5603045499874', N'IGP Cereja do Fundão', N'Agrocert', N'IGP-CF-0112', N'2027-12-31'),
    (N'5606802351842', N'DOP Queijo Serra da Estrela', N'Estrelacoop', N'DOP-QSE-0457', N'2027-06-30'),
    (N'5606802351842', N'IFS Food', N'Bureau Veritas', N'IFS-PT-20811', N'2027-02-28'),
    (N'5604113960579', N'IFS Food', N'Lloyd’s Register', N'IFS-PT-19934', N'2027-05-31'),
    (N'5600617871458', N'DOP Carne Mirandesa', N'Tradição e Qualidade', N'DOP-CM-0233', N'2027-09-30'),
    (N'5603026207467', N'ISO 22000', N'APCER', N'APCER-22000-0871', N'2028-01-31'),
    (N'5608581427787', N'ASC', N'Control Union', N'ASC-C-02651', N'2027-08-31'),
    (N'5608047999667', N'ASC', N'Control Union', N'ASC-C-02817', N'2027-04-30'),
    (N'5602537642965', N'ISO 22000', N'SGS Portugal', N'SGS-22000-1450', N'2027-10-31'),
    (N'7023113377343', N'MSC', N'DNV', N'MSC-C-50213', N'2027-11-30'),
    (N'7061873340962', N'MSC Cadeia de Custódia', N'DNV', N'MSC-C-50877', N'2027-07-31'),
    (N'5602487119371', N'MSC Cadeia de Custódia', N'Bureau Veritas', N'MSC-C-51102', N'2027-03-31'),
    (N'5602487119371', N'IFS Food', N'Bureau Veritas', N'IFS-PT-21047', N'2027-03-31'),
    (N'7010587286318', N'ASC', N'DNV', N'ASC-C-01944', N'2027-06-30'),
    (N'7010587286318', N'GLOBALG.A.P. Aquacultura', N'DNV', N'GGN-7090012345678', N'2027-06-30'),
    (N'7897813586677', N'BRCGS Food', N'SGS do Brasil', N'BRC-BR-77812', N'2027-01-31'),
    (N'7894317736546', N'RTRS Soja Responsável', N'Control Union', N'RTRS-BR-0391', N'2027-09-30'),
    (N'8471678673506', N'GLOBALG.A.P.', N'Bureau Veritas', N'GGN-4049928815260', N'2027-02-28'),
    (N'3007735517732', N'GLOBALG.A.P.', N'Ecocert', N'GGN-4052852112342', N'2027-05-31'),
    (N'5605782299427', N'IFS Food', N'APCER', N'IFS-PT-20590', N'2027-11-30'),
    (N'5608310505236', N'IFS Logistics', N'SGS Portugal', N'IFS-L-PT-0412', N'2027-12-31'),
    (N'5606135374426', N'IFS Logistics', N'SGS Portugal', N'IFS-L-PT-0388', N'2027-06-30'),
    (N'5609382078222', N'IFS Broker', N'APCER', N'IFS-B-PT-0077', N'2027-08-31');
GO
EXEC dbo.sp_importar_certificacoes;
GO

-- 4) Lojas da Rede (TG/csv/lojas.csv)
TRUNCATE TABLE dbo.stg_lojas;
INSERT INTO dbo.stg_lojas (codigo_loja, gln, cidade, responsavel) VALUES
    (N'LIS01', N'5609524929894', N'Lisboa', N'Ana Ribeiro'),
    (N'COI01', N'5607088435424', N'Coimbra', N'Pedro Marques'),
    (N'COV01', N'5605435732752', N'Covilhã', N'Marta Fonseca'),
    (N'VIS01', N'5604943302686', N'Viseu', N'Rui Gaspar'),
    (N'AVE01', N'5601449115413', N'Aveiro', N'Inês Tavares');
GO
EXEC dbo.sp_importar_lojas;
GO

-- 5) Lotes (TG/csv/lotes.csv)
TRUNCATE TABLE dbo.stg_lotes;
INSERT INTO dbo.stg_lotes (codigo_lote, codigo_ean, data_producao, data_validade, quantidade, pais_origem, gln_produtor) VALUES
    (N'MIR-FUN-2026-007', N'5602640478901', N'2026-07-14', N'2026-07-28', N'2400', N'PT', N'5603045499874'),
    (N'CER-FUN-2026-012', N'5606950388417', N'2026-06-10', N'2026-06-20', N'1800.0', N'PT', N'5603045499874'),
    (N'QSE-SEI-2026-003', N'5607141152756', N'2026-09-21', N'2026-12-25', N'380', N'PT', N'5606802351842'),
    (N'PRE-BEJ-2026-021', N'5602941231502', N'2026-03-02', N'2027-10-28', N'820.0', N'PT', N'5604113960579'),
    (N'POS-MIR-2026-009', N'5606488940231', N'2026-11-09', N'2026-11-19', N'240.0', N'PT', N'5600617871458'),
    (N'SAL-NOR-2026-014', N'7036844084084', N'2026-10-26', N'2026-11-02', N'1500.0', N'NO', N'7010587286318'),
    (N'ROB-CVI-2026-005', N'5602018548052', N'2026-11-03', N'2026-11-10', N'900.0', N'PT', N'5608581427787'),
    (N'DOU-VIA-2026-011', N'5603043835629', N'2026-11-04', N'2026-11-11', N'1100.0', N'PT', N'5608047999667'),
    (N'TRU-MAN-2026-004', N'5607878942248', N'2026-11-05', N'2026-11-11', N'450.0', N'PT', N'5602537642965'),
    (N'BAC-NOR-2026-001', N'5602670851804', N'2026-02-20', N'2027-05-06', N'3000.0', N'NO', N'7023113377343'),
    (N'PIC-BRA-2026-018', N'7891043302410', N'2026-09-01', N'2028-02-25', N'2000.0', N'BR', N'7897813586677'),
    (N'SOJ-BRA-2026-002', N'5601492901698', N'2026-04-15', N'2027-06-25', N'6000', N'BR', N'7894317736546'),
    (N'ALF-AND-2026-031', N'8462374262026', N'2026-11-10', N'2026-11-17', N'3000', N'ES', N'8471678673506'),
    (N'LIC-MAD-2026-006', N'5607079711346', N'2026-11-02', N'2026-11-24', N'1600', N'MG', N'3007735517732');
GO
EXEC dbo.sp_importar_lotes;
GO

-- 6) Eventos e selagem atómica no BookLedger (TG/csv/eventos.csv)
TRUNCATE TABLE dbo.stg_eventos;
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'MIR-FUN-2026-007', N'1', N'Producao', N'2026-07-14T06:30:00', N'5603045499874', N'Pomar, Alcongosta (Fundão)', N'40.1180', N'-7.4870', NULL, NULL, NULL, NULL, N'Colheita manual'),
    (N'MIR-FUN-2026-007', N'2', N'Armazenamento', N'2026-07-14T09:30:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.00', NULL, NULL, NULL, N'Pré-refrigeração'),
    (N'MIR-FUN-2026-007', N'3', N'Embalamento', N'2026-07-14T14:30:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'3.10', NULL, NULL, NULL, N'Cuvetes de 125 g'),
    (N'MIR-FUN-2026-007', N'4', N'Armazenamento', N'2026-07-14T18:30:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'1.60', NULL, NULL, NULL, NULL),
    (N'MIR-FUN-2026-007', N'5', N'Expedicao', N'2026-07-15T04:30:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.20', N'GR', N'GR-FG-2026-0714', NULL, NULL),
    (N'MIR-FUN-2026-007', N'6', N'Transporte', N'2026-07-15T05:30:00', N'5606628898903', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.60', N'GR', N'GR-FG-2026-0714', NULL, N'Fundão → Pombal'),
    (N'MIR-FUN-2026-007', N'7', N'Recepcao', N'2026-07-15T09:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.90', N'GR', N'GR-REC-007-0715', NULL, N'Recepção no centro de distribuição'),
    (N'MIR-FUN-2026-007', N'8', N'Armazenamento', N'2026-07-15T11:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.20', NULL, NULL, NULL, NULL),
    (N'MIR-FUN-2026-007', N'9', N'Expedicao', N'2026-07-16T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.10', N'GR', N'GR-LAC-MIR007-01', NULL, N'Para Loja Covilhã Centro'),
    (N'MIR-FUN-2026-007', N'10', N'Transporte', N'2026-07-16T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.80', N'GR', N'GR-LAC-MIR007-01', NULL, N'Pombal → Covilhã Centro'),
    (N'MIR-FUN-2026-007', N'11', N'Expedicao', N'2026-07-16T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.40', N'GR', N'GR-LAC-MIR007-02', NULL, N'Para Loja Coimbra Solum'),
    (N'MIR-FUN-2026-007', N'12', N'Transporte', N'2026-07-16T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.70', N'GR', N'GR-LAC-MIR007-02', NULL, N'Pombal → Coimbra Solum'),
    (N'MIR-FUN-2026-007', N'13', N'Expedicao', N'2026-07-16T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.30', N'GR', N'GR-LAC-MIR007-03', NULL, N'Para Loja Viseu Jugueiros'),
    (N'MIR-FUN-2026-007', N'14', N'Transporte', N'2026-07-16T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.70', N'GR', N'GR-LAC-MIR007-03', NULL, N'Pombal → Viseu Jugueiros'),
    (N'MIR-FUN-2026-007', N'15', N'Recepcao', N'2026-07-16T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'2.40', N'GR', N'GR-LAC-MIR007-02', NULL, N'Recepção na loja'),
    (N'MIR-FUN-2026-007', N'16', N'Recepcao', N'2026-07-16T06:37:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'2.00', N'GR', N'GR-LAC-MIR007-03', NULL, N'Recepção na loja'),
    (N'MIR-FUN-2026-007', N'17', N'Recepcao', N'2026-07-16T06:53:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'1.30', N'GR', N'GR-LAC-MIR007-01', NULL, N'Recepção na loja'),
    (N'MIR-FUN-2026-007', N'18', N'Venda', N'2026-07-16T14:17:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-260716-274', NULL, NULL),
    (N'MIR-FUN-2026-007', N'19', N'Venda', N'2026-07-16T14:19:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-260716-536', NULL, NULL),
    (N'MIR-FUN-2026-007', N'20', N'Venda', N'2026-07-16T18:18:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-260716-668', NULL, NULL),
    (N'MIR-FUN-2026-007', N'21', N'Venda', N'2026-07-17T11:19:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-260717-595', NULL, NULL),
    (N'MIR-FUN-2026-007', N'22', N'Venda', N'2026-07-17T12:05:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-260717-676', NULL, NULL),
    (N'MIR-FUN-2026-007', N'23', N'Venda', N'2026-07-17T12:06:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-260717-978', NULL, NULL),
    (N'CER-FUN-2026-012', N'1', N'Producao', N'2026-06-10T06:00:00', N'5603045499874', N'Pomar, Alcongosta (Fundão)', N'40.1180', N'-7.4870', NULL, N'CERT', N'IGP-CF-0112', NULL, N'Colheita manual'),
    (N'CER-FUN-2026-012', N'2', N'Armazenamento', N'2026-06-10T08:00:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'1.80', NULL, NULL, NULL, N'Hidro-arrefecimento'),
    (N'CER-FUN-2026-012', N'3', N'Transformacao', N'2026-06-10T11:00:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.40', NULL, NULL, NULL, N'Calibragem e selecção óptica'),
    (N'CER-FUN-2026-012', N'4', N'Embalamento', N'2026-06-10T14:00:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.90', NULL, NULL, NULL, N'Caixas de 5 kg'),
    (N'CER-FUN-2026-012', N'5', N'Expedicao', N'2026-06-11T02:00:00', N'5603045499874', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.10', N'GR', N'GR-FG-2026-0610', NULL, NULL),
    (N'CER-FUN-2026-012', N'6', N'Transporte', N'2026-06-11T03:00:00', N'5606628898903', N'Central fruteira, Fundão', N'40.1405', N'-7.5013', N'2.50', N'GR', N'GR-FG-2026-0610', NULL, N'Fundão → Pombal'),
    (N'CER-FUN-2026-012', N'7', N'Recepcao', N'2026-06-11T07:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.90', N'GR', N'GR-REC-012-0611', NULL, N'Recepção no centro de distribuição'),
    (N'CER-FUN-2026-012', N'8', N'Armazenamento', N'2026-06-11T09:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.10', NULL, NULL, NULL, NULL),
    (N'CER-FUN-2026-012', N'9', N'Expedicao', N'2026-06-12T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.90', N'GR', N'GR-LAC-CER012-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'CER-FUN-2026-012', N'10', N'Transporte', N'2026-06-12T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.10', N'GR', N'GR-LAC-CER012-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'CER-FUN-2026-012', N'11', N'Expedicao', N'2026-06-12T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.80', N'GR', N'GR-LAC-CER012-02', NULL, N'Para Loja Coimbra Solum'),
    (N'CER-FUN-2026-012', N'12', N'Transporte', N'2026-06-12T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.00', N'GR', N'GR-LAC-CER012-02', NULL, N'Pombal → Coimbra Solum'),
    (N'CER-FUN-2026-012', N'13', N'Expedicao', N'2026-06-12T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.40', N'GR', N'GR-LAC-CER012-03', NULL, N'Para Loja Aveiro Esgueira'),
    (N'CER-FUN-2026-012', N'14', N'Transporte', N'2026-06-12T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.80', N'GR', N'GR-LAC-CER012-03', NULL, N'Pombal → Aveiro Esgueira'),
    (N'CER-FUN-2026-012', N'15', N'Recepcao', N'2026-06-12T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'2.50', N'GR', N'GR-LAC-CER012-02', NULL, N'Recepção na loja'),
    (N'CER-FUN-2026-012', N'16', N'Recepcao', N'2026-06-12T06:07:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'1.80', N'GR', N'GR-LAC-CER012-03', NULL, N'Recepção na loja'),
    (N'CER-FUN-2026-012', N'17', N'Recepcao', N'2026-06-12T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'2.30', N'GR', N'GR-LAC-CER012-01', NULL, N'Recepção na loja'),
    (N'CER-FUN-2026-012', N'18', N'Venda', N'2026-06-12T13:05:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-260612-454', NULL, NULL),
    (N'CER-FUN-2026-012', N'19', N'Venda', N'2026-06-12T16:34:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-260612-920', NULL, NULL),
    (N'CER-FUN-2026-012', N'20', N'Venda', N'2026-06-12T18:06:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-260612-987', NULL, NULL),
    (N'CER-FUN-2026-012', N'21', N'Venda', N'2026-06-13T12:32:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-260613-407', NULL, NULL),
    (N'CER-FUN-2026-012', N'22', N'Venda', N'2026-06-13T14:50:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-260613-958', NULL, NULL),
    (N'CER-FUN-2026-012', N'23', N'Venda', N'2026-06-13T16:18:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-260613-979', NULL, NULL),
    (N'QSE-SEI-2026-003', N'1', N'Producao', N'2026-09-21T07:00:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', NULL, NULL, NULL, NULL, N'Fabrico com leite cru de ovelha Bordaleira'),
    (N'QSE-SEI-2026-003', N'2', N'Transformacao', N'2026-09-21T13:00:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', N'7.50', NULL, NULL, NULL, N'Início da cura em câmara'),
    (N'QSE-SEI-2026-003', N'3', N'Armazenamento', N'2026-10-06T07:00:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', N'7.10', N'ANL', N'ANL-QEE-2026-118', NULL, N'Controlo de cura e análise microbiológica'),
    (N'QSE-SEI-2026-003', N'4', N'Embalamento', N'2026-10-26T07:00:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', N'6.00', N'CERT', N'DOP-QSE-0457', NULL, N'Rotulagem DOP, 400 peças');
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'QSE-SEI-2026-003', N'5', N'Armazenamento', N'2026-10-26T13:00:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', N'5.40', NULL, NULL, NULL, NULL),
    (N'QSE-SEI-2026-003', N'6', N'Expedicao', N'2026-10-27T07:00:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', N'5.00', N'GR', N'GR-QEE-2026-0311', NULL, NULL),
    (N'QSE-SEI-2026-003', N'7', N'Transporte', N'2026-10-27T08:00:00', N'5606628898903', N'Queijaria, Seia', N'40.4214', N'-7.7045', N'5.60', N'GR', N'GR-QEE-2026-0311', NULL, N'Seia → Pombal'),
    (N'QSE-SEI-2026-003', N'8', N'Recepcao', N'2026-10-27T11:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'6.20', N'GR', N'GR-REC-003-1027', NULL, N'Recepção no centro de distribuição'),
    (N'QSE-SEI-2026-003', N'9', N'Correcao', N'2026-10-27T11:30:00', N'5606802351842', N'Queijaria, Seia', N'40.4214', N'-7.7045', NULL, NULL, NULL, N'4', N'Corrige a quantidade embalada: 380 peças e não 400'),
    (N'QSE-SEI-2026-003', N'10', N'Armazenamento', N'2026-10-27T13:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'6.40', NULL, NULL, NULL, NULL),
    (N'QSE-SEI-2026-003', N'11', N'Expedicao', N'2026-10-28T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'6.00', N'GR', N'GR-LAC-QSE003-01', NULL, N'Para Loja Covilhã Centro'),
    (N'QSE-SEI-2026-003', N'12', N'Transporte', N'2026-10-28T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.90', N'GR', N'GR-LAC-QSE003-01', NULL, N'Pombal → Covilhã Centro'),
    (N'QSE-SEI-2026-003', N'13', N'Expedicao', N'2026-10-28T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'6.00', N'GR', N'GR-LAC-QSE003-02', NULL, N'Para Loja Viseu Jugueiros'),
    (N'QSE-SEI-2026-003', N'14', N'Transporte', N'2026-10-28T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.60', N'GR', N'GR-LAC-QSE003-02', NULL, N'Pombal → Viseu Jugueiros'),
    (N'QSE-SEI-2026-003', N'15', N'Expedicao', N'2026-10-28T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.20', N'GR', N'GR-LAC-QSE003-03', NULL, N'Para Loja Lisboa Alvalade'),
    (N'QSE-SEI-2026-003', N'16', N'Transporte', N'2026-10-28T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'6.00', N'GR', N'GR-LAC-QSE003-03', NULL, N'Pombal → Lisboa Alvalade'),
    (N'QSE-SEI-2026-003', N'17', N'Recepcao', N'2026-10-28T06:27:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'4.30', N'GR', N'GR-LAC-QSE003-02', NULL, N'Recepção na loja'),
    (N'QSE-SEI-2026-003', N'18', N'Recepcao', N'2026-10-28T06:43:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'3.40', N'GR', N'GR-LAC-QSE003-03', NULL, N'Recepção na loja'),
    (N'QSE-SEI-2026-003', N'19', N'Recepcao', N'2026-10-28T06:53:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'5.50', N'GR', N'GR-LAC-QSE003-01', NULL, N'Recepção na loja'),
    (N'QSE-SEI-2026-003', N'20', N'Venda', N'2026-10-28T12:50:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261028-374', NULL, NULL),
    (N'QSE-SEI-2026-003', N'21', N'Venda', N'2026-10-28T18:18:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261028-736', NULL, NULL),
    (N'QSE-SEI-2026-003', N'22', N'Venda', N'2026-10-28T18:32:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261028-117', NULL, NULL),
    (N'QSE-SEI-2026-003', N'23', N'Venda', N'2026-10-29T12:19:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261029-898', NULL, NULL),
    (N'QSE-SEI-2026-003', N'24', N'Venda', N'2026-10-29T14:33:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261029-490', NULL, NULL),
    (N'QSE-SEI-2026-003', N'25', N'Venda', N'2026-10-29T19:05:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261029-970', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'1', N'Producao', N'2026-03-02T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'2.00', NULL, NULL, NULL, N'Abate e desmancha, 110 pernas'),
    (N'PRE-BEJ-2026-021', N'2', N'Transformacao', N'2026-03-03T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'3.00', NULL, NULL, NULL, N'Salga'),
    (N'PRE-BEJ-2026-021', N'3', N'Transformacao', N'2026-03-22T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'4.20', NULL, NULL, NULL, N'Pós-salga'),
    (N'PRE-BEJ-2026-021', N'4', N'Transformacao', N'2026-05-01T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'14.00', NULL, NULL, NULL, N'Secagem e cura em adega'),
    (N'PRE-BEJ-2026-021', N'5', N'Armazenamento', N'2026-09-18T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'15.30', N'ANL', N'ANL-SPB-2026-044', NULL, N'Controlo de cura'),
    (N'PRE-BEJ-2026-021', N'6', N'Embalamento', N'2026-10-28T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'12.00', NULL, NULL, NULL, N'820 kg em peças desossadas'),
    (N'PRE-BEJ-2026-021', N'7', N'Expedicao', N'2026-10-29T06:00:00', N'5604113960579', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'12.40', N'GR', N'GR-SPB-2026-1029', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'8', N'Transporte', N'2026-10-29T08:00:00', N'5606135374426', N'Salsicharia, Beja', N'38.0151', N'-7.8632', N'10.00', N'GR', N'GR-SPB-2026-1029', NULL, N'Beja → Pombal'),
    (N'PRE-BEJ-2026-021', N'9', N'Recepcao', N'2026-10-29T11:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'12.80', N'GR', N'GR-REC-021-1029', NULL, N'Recepção no centro de distribuição'),
    (N'PRE-BEJ-2026-021', N'10', N'Armazenamento', N'2026-10-29T13:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'11.90', NULL, NULL, NULL, NULL),
    (N'PRE-BEJ-2026-021', N'11', N'Expedicao', N'2026-10-30T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'13.90', N'GR', N'GR-LAC-PRE021-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'PRE-BEJ-2026-021', N'12', N'Transporte', N'2026-10-30T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'8.70', N'GR', N'GR-LAC-PRE021-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'PRE-BEJ-2026-021', N'13', N'Expedicao', N'2026-10-30T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'7.10', N'GR', N'GR-LAC-PRE021-02', NULL, N'Para Loja Coimbra Solum'),
    (N'PRE-BEJ-2026-021', N'14', N'Transporte', N'2026-10-30T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'5.00', N'GR', N'GR-LAC-PRE021-02', NULL, N'Pombal → Coimbra Solum'),
    (N'PRE-BEJ-2026-021', N'15', N'Expedicao', N'2026-10-30T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'13.80', N'GR', N'GR-LAC-PRE021-03', NULL, N'Para Loja Aveiro Esgueira'),
    (N'PRE-BEJ-2026-021', N'16', N'Transporte', N'2026-10-30T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.40', N'GR', N'GR-LAC-PRE021-03', NULL, N'Pombal → Aveiro Esgueira'),
    (N'PRE-BEJ-2026-021', N'17', N'Recepcao', N'2026-10-30T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'6.70', N'GR', N'GR-LAC-PRE021-02', NULL, N'Recepção na loja'),
    (N'PRE-BEJ-2026-021', N'18', N'Recepcao', N'2026-10-30T06:07:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'12.80', N'GR', N'GR-LAC-PRE021-03', NULL, N'Recepção na loja'),
    (N'PRE-BEJ-2026-021', N'19', N'Recepcao', N'2026-10-30T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'8.20', N'GR', N'GR-LAC-PRE021-01', NULL, N'Recepção na loja'),
    (N'PRE-BEJ-2026-021', N'20', N'Venda', N'2026-10-30T10:06:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261030-366', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'21', N'Venda', N'2026-10-30T10:19:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261030-260', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'22', N'Venda', N'2026-10-30T14:32:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261030-125', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'23', N'Venda', N'2026-10-31T10:33:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261031-574', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'24', N'Venda', N'2026-10-31T14:17:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261031-435', NULL, NULL),
    (N'PRE-BEJ-2026-021', N'25', N'Venda', N'2026-10-31T19:34:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261031-433', NULL, NULL),
    (N'POS-MIR-2026-009', N'1', N'Producao', N'2026-11-09T05:00:00', N'5600617871458', N'Exploração pecuária, Malhadas (Miranda do Douro)', N'41.5180', N'-6.3330', NULL, N'GCA', N'GCA-PM-2026-3381', NULL, N'Saída de 1 novilho de raça Mirandesa'),
    (N'POS-MIR-2026-009', N'2', N'Transformacao', N'2026-11-09T11:00:00', N'5603026207467', N'Matadouro, Miranda do Douro', N'41.4960', N'-6.2738', N'3.10', N'CS', N'CS-DGAV-2026-77120', NULL, N'Abate e inspecção sanitária'),
    (N'POS-MIR-2026-009', N'3', N'Armazenamento', N'2026-11-11T05:00:00', N'5603026207467', N'Matadouro, Miranda do Douro', N'41.4960', N'-6.2738', N'1.50', NULL, NULL, NULL, N'Maturação em câmara'),
    (N'POS-MIR-2026-009', N'4', N'Transformacao', N'2026-11-13T05:00:00', N'5603026207467', N'Matadouro, Miranda do Douro', N'41.4960', N'-6.2738', N'2.00', NULL, NULL, NULL, N'Desmancha e corte em postas');
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'POS-MIR-2026-009', N'5', N'Embalamento', N'2026-11-13T08:00:00', N'5603026207467', N'Matadouro, Miranda do Douro', N'41.4960', N'-6.2738', N'2.40', N'CERT', N'DOP-CM-0233', NULL, N'Embalagem em vácuo'),
    (N'POS-MIR-2026-009', N'6', N'Expedicao', N'2026-11-13T11:00:00', N'5603026207467', N'Matadouro, Miranda do Douro', N'41.4960', N'-6.2738', N'2.10', N'GR', N'GR-MTF-2026-1113', NULL, NULL),
    (N'POS-MIR-2026-009', N'7', N'Transporte', N'2026-11-13T12:00:00', N'5606135374426', N'Matadouro, Miranda do Douro', N'41.4960', N'-6.2738', N'2.60', N'GR', N'GR-MTF-2026-1113', NULL, N'Miranda do Douro → Pombal'),
    (N'POS-MIR-2026-009', N'8', N'Recepcao', N'2026-11-13T17:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.00', N'GR', N'GR-REC-009-1113', NULL, N'Recepção no centro de distribuição'),
    (N'POS-MIR-2026-009', N'9', N'Armazenamento', N'2026-11-13T19:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.00', NULL, NULL, NULL, NULL),
    (N'POS-MIR-2026-009', N'10', N'Expedicao', N'2026-11-13T22:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.50', N'GR', N'GR-LAC-POS009-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'POS-MIR-2026-009', N'11', N'Transporte', N'2026-11-13T22:05:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.50', N'GR', N'GR-LAC-POS009-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'POS-MIR-2026-009', N'12', N'Expedicao', N'2026-11-13T22:10:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.90', N'GR', N'GR-LAC-POS009-02', NULL, N'Para Loja Covilhã Centro'),
    (N'POS-MIR-2026-009', N'13', N'Transporte', N'2026-11-13T22:15:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.80', N'GR', N'GR-LAC-POS009-02', NULL, N'Pombal → Covilhã Centro'),
    (N'POS-MIR-2026-009', N'14', N'Expedicao', N'2026-11-13T22:20:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.70', N'GR', N'GR-LAC-POS009-03', NULL, N'Para Loja Viseu Jugueiros'),
    (N'POS-MIR-2026-009', N'15', N'Transporte', N'2026-11-13T22:25:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.10', N'GR', N'GR-LAC-POS009-03', NULL, N'Pombal → Viseu Jugueiros'),
    (N'POS-MIR-2026-009', N'16', N'Recepcao', N'2026-11-13T23:53:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'1.30', N'GR', N'GR-LAC-POS009-01', NULL, N'Recepção na loja'),
    (N'POS-MIR-2026-009', N'17', N'Recepcao', N'2026-11-14T00:07:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'1.50', N'GR', N'GR-LAC-POS009-03', NULL, N'Recepção na loja'),
    (N'POS-MIR-2026-009', N'18', N'Recepcao', N'2026-11-14T00:33:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'2.00', N'GR', N'GR-LAC-POS009-02', NULL, N'Recepção na loja'),
    (N'POS-MIR-2026-009', N'19', N'Venda', N'2026-11-14T02:53:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261114-671', NULL, NULL),
    (N'POS-MIR-2026-009', N'20', N'Venda', N'2026-11-14T11:34:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261114-765', NULL, NULL),
    (N'POS-MIR-2026-009', N'21', N'Venda', N'2026-11-14T17:05:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261114-561', NULL, NULL),
    (N'POS-MIR-2026-009', N'22', N'Venda', N'2026-11-14T17:49:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261114-387', NULL, NULL),
    (N'POS-MIR-2026-009', N'23', N'Venda', N'2026-11-15T12:33:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261115-702', NULL, NULL),
    (N'POS-MIR-2026-009', N'24', N'Venda', N'2026-11-15T13:50:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261115-107', NULL, NULL),
    (N'SAL-NOR-2026-014', N'1', N'Producao', N'2026-10-26T06:00:00', N'7010587286318', N'Viveiro e fábrica, Hitra (NO)', N'63.5500', N'8.8000', NULL, NULL, NULL, NULL, N'Recolha do viveiro e abate'),
    (N'SAL-NOR-2026-014', N'2', N'Transformacao', N'2026-10-26T10:00:00', N'7010587286318', N'Viveiro e fábrica, Hitra (NO)', N'63.5500', N'8.8000', N'0.60', NULL, NULL, NULL, N'Sangria e lavagem'),
    (N'SAL-NOR-2026-014', N'3', N'Embalamento', N'2026-10-26T12:00:00', N'7010587286318', N'Viveiro e fábrica, Hitra (NO)', N'63.5500', N'8.8000', N'0.80', NULL, NULL, NULL, N'Caixas de esferovite com gelo'),
    (N'SAL-NOR-2026-014', N'4', N'Expedicao', N'2026-10-26T14:00:00', N'7010587286318', N'Viveiro e fábrica, Hitra (NO)', N'63.5500', N'8.8000', N'1.00', N'CS', N'NO-CS-2026-448810', NULL, NULL),
    (N'SAL-NOR-2026-014', N'5', N'Transporte', N'2026-10-26T15:00:00', N'7095262556818', N'Viveiro e fábrica, Hitra (NO)', N'63.5500', N'8.8000', N'1.20', N'CMR', N'CMR-NF-2026-10917', NULL, N'Hitra (NO) → Pombal'),
    (N'SAL-NOR-2026-014', N'6', N'Transporte', N'2026-10-27T12:00:00', N'7095262556818', N'Ferry Kristiansand → Hirtshals (DK)', N'57.5940', N'9.9640', N'1.40', N'CMR', N'CMR-NF-2026-10917', NULL, N'Leitura do registador de temperatura'),
    (N'SAL-NOR-2026-014', N'7', N'Transporte', N'2026-10-28T18:00:00', N'7095262556818', N'Fronteira de Irún (ES)', N'43.3390', N'-1.7890', N'6.40', N'CMR', N'CMR-NF-2026-10917', NULL, N'Leitura do registador de temperatura, avaria do grupo de frio'),
    (N'SAL-NOR-2026-014', N'8', N'Transporte', N'2026-10-28T18:50:00', N'7095262556818', N'Fronteira de Irún (ES)', N'43.3390', N'-1.7890', N'5.90', N'CMR', N'CMR-NF-2026-10917', NULL, N'Leitura do registador de temperatura'),
    (N'SAL-NOR-2026-014', N'9', N'Transporte', N'2026-10-28T19:30:00', N'7095262556818', N'Fronteira de Irún (ES)', N'43.3390', N'-1.7890', N'1.80', N'CMR', N'CMR-NF-2026-10917', NULL, N'Grupo de frio reparado'),
    (N'SAL-NOR-2026-014', N'10', N'Transporte', N'2026-10-29T09:00:00', N'7095262556818', N'Fronteira de Vilar Formoso', N'40.6170', N'-6.8380', N'1.30', N'CMR', N'CMR-NF-2026-10917', NULL, N'Leitura do registador de temperatura'),
    (N'SAL-NOR-2026-014', N'11', N'Recepcao', N'2026-10-29T14:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.90', N'GR', N'GR-REC-014-1029', NULL, N'Recepção no centro de distribuição'),
    (N'SAL-NOR-2026-014', N'12', N'Armazenamento', N'2026-10-29T16:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.10', NULL, NULL, NULL, NULL),
    (N'SAL-NOR-2026-014', N'13', N'Expedicao', N'2026-10-30T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.70', N'GR', N'GR-LAC-SAL014-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'SAL-NOR-2026-014', N'14', N'Transporte', N'2026-10-30T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.00', N'GR', N'GR-LAC-SAL014-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'SAL-NOR-2026-014', N'15', N'Expedicao', N'2026-10-30T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.10', N'GR', N'GR-LAC-SAL014-02', NULL, N'Para Loja Coimbra Solum'),
    (N'SAL-NOR-2026-014', N'16', N'Transporte', N'2026-10-30T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.00', N'GR', N'GR-LAC-SAL014-02', NULL, N'Pombal → Coimbra Solum'),
    (N'SAL-NOR-2026-014', N'17', N'Expedicao', N'2026-10-30T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.80', N'GR', N'GR-LAC-SAL014-03', NULL, N'Para Loja Aveiro Esgueira'),
    (N'SAL-NOR-2026-014', N'18', N'Transporte', N'2026-10-30T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.70', N'GR', N'GR-LAC-SAL014-03', NULL, N'Pombal → Aveiro Esgueira'),
    (N'SAL-NOR-2026-014', N'19', N'Recepcao', N'2026-10-30T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'1.10', N'GR', N'GR-LAC-SAL014-02', NULL, N'Recepção na loja'),
    (N'SAL-NOR-2026-014', N'20', N'Recepcao', N'2026-10-30T06:07:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'1.50', N'GR', N'GR-LAC-SAL014-03', NULL, N'Recepção na loja'),
    (N'SAL-NOR-2026-014', N'21', N'Recepcao', N'2026-10-30T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'1.20', N'GR', N'GR-LAC-SAL014-01', NULL, N'Recepção na loja'),
    (N'SAL-NOR-2026-014', N'22', N'Venda', N'2026-10-30T13:19:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261030-245', NULL, NULL),
    (N'SAL-NOR-2026-014', N'23', N'Venda', N'2026-10-30T15:17:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261030-909', NULL, NULL),
    (N'SAL-NOR-2026-014', N'24', N'Venda', N'2026-10-30T15:33:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261030-234', NULL, NULL),
    (N'SAL-NOR-2026-014', N'25', N'Venda', N'2026-10-31T10:18:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261031-438', NULL, NULL),
    (N'SAL-NOR-2026-014', N'26', N'Venda', N'2026-10-31T12:05:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261031-747', NULL, NULL),
    (N'SAL-NOR-2026-014', N'27', N'Venda', N'2026-10-31T13:07:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261031-884', NULL, NULL),
    (N'ROB-CVI-2026-005', N'1', N'Producao', N'2026-11-03T05:30:00', N'5608581427787', N'Aquicultura, Aljezur', N'37.3190', N'-8.8033', NULL, NULL, NULL, NULL, N'Recolha do tanque'),
    (N'ROB-CVI-2026-005', N'2', N'Transformacao', N'2026-11-03T06:30:00', N'5608581427787', N'Aquicultura, Aljezur', N'37.3190', N'-8.8033', N'0.50', NULL, NULL, NULL, N'Abate em água gelada'),
    (N'ROB-CVI-2026-005', N'3', N'Embalamento', N'2026-11-03T08:30:00', N'5608581427787', N'Aquicultura, Aljezur', N'37.3190', N'-8.8033', N'0.80', N'CERT', N'ASC-C-02651', NULL, N'Caixas de 6 kg com gelo');
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'ROB-CVI-2026-005', N'4', N'Armazenamento', N'2026-11-03T10:30:00', N'5608581427787', N'Aquicultura, Aljezur', N'37.3190', N'-8.8033', N'1.00', NULL, NULL, NULL, NULL),
    (N'ROB-CVI-2026-005', N'5', N'Expedicao', N'2026-11-03T12:30:00', N'5608581427787', N'Aquicultura, Aljezur', N'37.3190', N'-8.8033', N'1.10', N'GR', N'GR-ACV-2026-1103', NULL, NULL),
    (N'ROB-CVI-2026-005', N'6', N'Transporte', N'2026-11-03T13:30:00', N'5606135374426', N'Aquicultura, Aljezur', N'37.3190', N'-8.8033', N'1.20', N'GR', N'GR-ACV-2026-1103', NULL, N'Aljezur → Pombal'),
    (N'ROB-CVI-2026-005', N'7', N'Recepcao', N'2026-11-03T17:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.50', N'GR', N'GR-REC-005-1103', NULL, N'Recepção no centro de distribuição'),
    (N'ROB-CVI-2026-005', N'8', N'Armazenamento', N'2026-11-03T19:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.70', NULL, NULL, NULL, NULL),
    (N'ROB-CVI-2026-005', N'9', N'Expedicao', N'2026-11-04T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.50', N'GR', N'GR-LAC-ROB005-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'ROB-CVI-2026-005', N'10', N'Transporte', N'2026-11-04T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.20', N'GR', N'GR-LAC-ROB005-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'ROB-CVI-2026-005', N'11', N'Expedicao', N'2026-11-04T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.80', N'GR', N'GR-LAC-ROB005-02', NULL, N'Para Loja Coimbra Solum'),
    (N'ROB-CVI-2026-005', N'12', N'Transporte', N'2026-11-04T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.00', N'GR', N'GR-LAC-ROB005-02', NULL, N'Pombal → Coimbra Solum'),
    (N'ROB-CVI-2026-005', N'13', N'Expedicao', N'2026-11-04T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.90', N'GR', N'GR-LAC-ROB005-03', NULL, N'Para Loja Covilhã Centro'),
    (N'ROB-CVI-2026-005', N'14', N'Transporte', N'2026-11-04T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.50', N'GR', N'GR-LAC-ROB005-03', NULL, N'Pombal → Covilhã Centro'),
    (N'ROB-CVI-2026-005', N'15', N'Recepcao', N'2026-11-04T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'1.30', N'GR', N'GR-LAC-ROB005-02', NULL, N'Recepção na loja'),
    (N'ROB-CVI-2026-005', N'16', N'Recepcao', N'2026-11-04T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'1.00', N'GR', N'GR-LAC-ROB005-01', NULL, N'Recepção na loja'),
    (N'ROB-CVI-2026-005', N'17', N'Recepcao', N'2026-11-04T07:13:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'1.50', N'GR', N'GR-LAC-ROB005-03', NULL, N'Recepção na loja'),
    (N'ROB-CVI-2026-005', N'18', N'Venda', N'2026-11-04T14:32:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261104-155', NULL, NULL),
    (N'ROB-CVI-2026-005', N'19', N'Venda', N'2026-11-04T15:06:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261104-808', NULL, NULL),
    (N'ROB-CVI-2026-005', N'20', N'Venda', N'2026-11-04T18:34:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261104-615', NULL, NULL),
    (N'ROB-CVI-2026-005', N'21', N'Venda', N'2026-11-05T11:06:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261105-754', NULL, NULL),
    (N'ROB-CVI-2026-005', N'22', N'Venda', N'2026-11-05T13:07:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261105-296', NULL, NULL),
    (N'ROB-CVI-2026-005', N'23', N'Venda', N'2026-11-05T17:48:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261105-154', NULL, NULL),
    (N'DOU-VIA-2026-011', N'1', N'Producao', N'2026-11-04T05:00:00', N'5608047999667', N'Aquacultura, Viana do Castelo', N'41.6932', N'-8.8329', NULL, NULL, NULL, NULL, N'Recolha do tanque'),
    (N'DOU-VIA-2026-011', N'2', N'Transformacao', N'2026-11-04T06:00:00', N'5608047999667', N'Aquacultura, Viana do Castelo', N'41.6932', N'-8.8329', N'0.60', NULL, NULL, NULL, N'Abate em água gelada'),
    (N'DOU-VIA-2026-011', N'3', N'Embalamento', N'2026-11-04T08:00:00', N'5608047999667', N'Aquacultura, Viana do Castelo', N'41.6932', N'-8.8329', N'0.90', N'CERT', N'ASC-C-02817', NULL, N'Caixas de 6 kg com gelo'),
    (N'DOU-VIA-2026-011', N'4', N'Armazenamento', N'2026-11-04T09:00:00', N'5608047999667', N'Aquacultura, Viana do Castelo', N'41.6932', N'-8.8329', N'1.10', NULL, NULL, NULL, NULL),
    (N'DOU-VIA-2026-011', N'5', N'Expedicao', N'2026-11-04T11:00:00', N'5608047999667', N'Aquacultura, Viana do Castelo', N'41.6932', N'-8.8329', N'1.00', N'GR', N'GR-AFL-2026-1104', NULL, NULL),
    (N'DOU-VIA-2026-011', N'6', N'Transporte', N'2026-11-04T12:00:00', N'5606135374426', N'Aquacultura, Viana do Castelo', N'41.6932', N'-8.8329', N'1.30', N'GR', N'GR-AFL-2026-1104', NULL, N'Viana do Castelo → Pombal'),
    (N'DOU-VIA-2026-011', N'7', N'Recepcao', N'2026-11-04T17:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.40', N'GR', N'GR-REC-011-1104', NULL, N'Recepção no centro de distribuição'),
    (N'DOU-VIA-2026-011', N'8', N'Armazenamento', N'2026-11-04T19:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.50', NULL, NULL, NULL, NULL),
    (N'DOU-VIA-2026-011', N'9', N'Expedicao', N'2026-11-05T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.30', N'GR', N'GR-LAC-DOU011-01', NULL, N'Para Loja Aveiro Esgueira'),
    (N'DOU-VIA-2026-011', N'10', N'Transporte', N'2026-11-05T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.60', N'GR', N'GR-LAC-DOU011-01', NULL, N'Pombal → Aveiro Esgueira'),
    (N'DOU-VIA-2026-011', N'11', N'Expedicao', N'2026-11-05T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.50', N'GR', N'GR-LAC-DOU011-02', NULL, N'Para Loja Viseu Jugueiros'),
    (N'DOU-VIA-2026-011', N'12', N'Transporte', N'2026-11-05T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.60', N'GR', N'GR-LAC-DOU011-02', NULL, N'Pombal → Viseu Jugueiros'),
    (N'DOU-VIA-2026-011', N'13', N'Expedicao', N'2026-11-05T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.50', N'GR', N'GR-LAC-DOU011-03', NULL, N'Para Loja Coimbra Solum'),
    (N'DOU-VIA-2026-011', N'14', N'Transporte', N'2026-11-05T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.50', N'GR', N'GR-LAC-DOU011-03', NULL, N'Pombal → Coimbra Solum'),
    (N'DOU-VIA-2026-011', N'15', N'Recepcao', N'2026-11-05T05:37:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'0.90', N'GR', N'GR-LAC-DOU011-03', NULL, N'Recepção na loja'),
    (N'DOU-VIA-2026-011', N'16', N'Recepcao', N'2026-11-05T05:47:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'0.80', N'GR', N'GR-LAC-DOU011-01', NULL, N'Recepção na loja'),
    (N'DOU-VIA-2026-011', N'17', N'Recepcao', N'2026-11-05T06:27:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'0.80', N'GR', N'GR-LAC-DOU011-02', NULL, N'Recepção na loja'),
    (N'DOU-VIA-2026-011', N'18', N'Venda', N'2026-11-05T10:07:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261105-595', NULL, NULL),
    (N'DOU-VIA-2026-011', N'19', N'Venda', N'2026-11-05T11:05:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261105-572', NULL, NULL),
    (N'DOU-VIA-2026-011', N'20', N'Venda', N'2026-11-05T14:18:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261105-639', NULL, NULL),
    (N'DOU-VIA-2026-011', N'21', N'Venda', N'2026-11-06T12:05:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261106-277', NULL, NULL),
    (N'DOU-VIA-2026-011', N'22', N'Venda', N'2026-11-06T12:06:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261106-945', NULL, NULL),
    (N'DOU-VIA-2026-011', N'23', N'Venda', N'2026-11-06T12:07:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261106-596', NULL, NULL),
    (N'TRU-MAN-2026-004', N'1', N'Producao', N'2026-11-05T06:00:00', N'5602537642965', N'Posto aquícola, Manteigas', N'40.4026', N'-7.5383', NULL, NULL, NULL, NULL, N'Recolha do tanque'),
    (N'TRU-MAN-2026-004', N'2', N'Transformacao', N'2026-11-05T07:00:00', N'5602537642965', N'Posto aquícola, Manteigas', N'40.4026', N'-7.5383', N'0.70', NULL, NULL, NULL, N'Abate e evisceração'),
    (N'TRU-MAN-2026-004', N'3', N'Embalamento', N'2026-11-05T09:00:00', N'5602537642965', N'Posto aquícola, Manteigas', N'40.4026', N'-7.5383', N'0.90', NULL, NULL, NULL, N'Caixas de 5 kg com gelo'),
    (N'TRU-MAN-2026-004', N'4', N'Armazenamento', N'2026-11-05T10:00:00', N'5602537642965', N'Posto aquícola, Manteigas', N'40.4026', N'-7.5383', N'1.20', NULL, NULL, NULL, NULL),
    (N'TRU-MAN-2026-004', N'5', N'Expedicao', N'2026-11-05T12:00:00', N'5602537642965', N'Posto aquícola, Manteigas', N'40.4026', N'-7.5383', N'1.10', N'GR', N'GR-TE-2026-1105', NULL, NULL),
    (N'TRU-MAN-2026-004', N'6', N'Transporte', N'2026-11-05T13:00:00', N'5606628898903', N'Posto aquícola, Manteigas', N'40.4026', N'-7.5383', N'1.40', N'GR', N'GR-TE-2026-1105', NULL, N'Manteigas → Pombal'),
    (N'TRU-MAN-2026-004', N'7', N'Recepcao', N'2026-11-05T15:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.90', N'GR', N'GR-REC-004-1105', NULL, N'Recepção no centro de distribuição');
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'TRU-MAN-2026-004', N'8', N'Armazenamento', N'2026-11-05T17:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.60', NULL, NULL, NULL, NULL),
    (N'TRU-MAN-2026-004', N'9', N'Expedicao', N'2026-11-06T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.10', N'GR', N'GR-LAC-TRU004-01', NULL, N'Para Loja Covilhã Centro'),
    (N'TRU-MAN-2026-004', N'10', N'Transporte', N'2026-11-06T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.10', N'GR', N'GR-LAC-TRU004-01', NULL, N'Pombal → Covilhã Centro'),
    (N'TRU-MAN-2026-004', N'11', N'Expedicao', N'2026-11-06T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.30', N'GR', N'GR-LAC-TRU004-02', NULL, N'Para Loja Viseu Jugueiros'),
    (N'TRU-MAN-2026-004', N'12', N'Transporte', N'2026-11-06T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'0.70', N'GR', N'GR-LAC-TRU004-02', NULL, N'Pombal → Viseu Jugueiros'),
    (N'TRU-MAN-2026-004', N'13', N'Expedicao', N'2026-11-06T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.00', N'GR', N'GR-LAC-TRU004-03', NULL, N'Para Loja Coimbra Solum'),
    (N'TRU-MAN-2026-004', N'14', N'Transporte', N'2026-11-06T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'1.30', N'GR', N'GR-LAC-TRU004-03', NULL, N'Pombal → Coimbra Solum'),
    (N'TRU-MAN-2026-004', N'15', N'Recepcao', N'2026-11-06T05:37:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'0.90', N'GR', N'GR-LAC-TRU004-03', NULL, N'Recepção na loja'),
    (N'TRU-MAN-2026-004', N'16', N'Recepcao', N'2026-11-06T06:27:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'0.60', N'GR', N'GR-LAC-TRU004-02', NULL, N'Recepção na loja'),
    (N'TRU-MAN-2026-004', N'17', N'Recepcao', N'2026-11-06T06:53:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'1.30', N'GR', N'GR-LAC-TRU004-01', NULL, N'Recepção na loja'),
    (N'TRU-MAN-2026-004', N'18', N'Venda', N'2026-11-06T10:32:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261106-228', NULL, NULL),
    (N'TRU-MAN-2026-004', N'19', N'Venda', N'2026-11-06T15:49:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261106-374', NULL, NULL),
    (N'TRU-MAN-2026-004', N'20', N'Venda', N'2026-11-06T16:50:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261106-402', NULL, NULL),
    (N'TRU-MAN-2026-004', N'21', N'Venda', N'2026-11-07T13:07:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261107-332', NULL, NULL),
    (N'TRU-MAN-2026-004', N'22', N'Venda', N'2026-11-07T17:33:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-261107-417', NULL, NULL),
    (N'TRU-MAN-2026-004', N'23', N'Venda', N'2026-11-07T18:48:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-261107-190', NULL, NULL),
    (N'BAC-NOR-2026-001', N'1', N'Captura', N'2026-02-20T04:00:00', N'7023113377343', N'Mar de Barents', N'71.5000', N'25.0000', NULL, N'CC', N'NO-CC-2026-0021187', NULL, N'Pesca à linha, navio Nordkapp'),
    (N'BAC-NOR-2026-001', N'2', N'Transformacao', N'2026-02-23T04:00:00', N'7061873340962', N'Fábrica de salga, Ålesund (NO)', N'62.4722', N'6.1495', N'2.00', NULL, NULL, NULL, N'Evisceração e salga inicial'),
    (N'BAC-NOR-2026-001', N'3', N'Armazenamento', N'2026-03-02T04:00:00', N'7061873340962', N'Fábrica de salga, Ålesund (NO)', N'62.4722', N'6.1495', N'2.40', NULL, NULL, NULL, N'Salga em pilha'),
    (N'BAC-NOR-2026-001', N'4', N'Expedicao', N'2026-03-22T04:00:00', N'7061873340962', N'Fábrica de salga, Ålesund (NO)', N'62.4722', N'6.1495', N'2.20', N'CS', N'NO-CS-2026-102233', NULL, NULL),
    (N'BAC-NOR-2026-001', N'5', N'Transporte', N'2026-03-22T08:00:00', N'5601967985024', N'Fábrica de salga, Ålesund (NO)', N'62.4722', N'6.1495', N'2.60', N'BL', N'BL-LAC-2026-0388', NULL, N'Ålesund (NO) → Porto de Aveiro'),
    (N'BAC-NOR-2026-001', N'6', N'Recepcao', N'2026-03-28T04:00:00', N'5602487119371', N'Porto de Aveiro', N'40.6430', N'-8.7440', N'3.00', N'DAU', N'PT26-DAU-0047731', NULL, N'Desalfandegamento'),
    (N'BAC-NOR-2026-001', N'7', N'Transformacao', N'2026-03-29T04:00:00', N'5602487119371', N'Secagem de bacalhau, Gafanha da Nazaré (Ílhavo)', N'40.6100', N'-8.7300', N'4.00', NULL, NULL, NULL, N'Ressalga'),
    (N'BAC-NOR-2026-001', N'8', N'Transformacao', N'2026-04-21T04:00:00', N'5602487119371', N'Secagem de bacalhau, Gafanha da Nazaré (Ílhavo)', N'40.6100', N'-8.7300', N'18.50', NULL, NULL, NULL, N'Secagem em túnel'),
    (N'BAC-NOR-2026-001', N'9', N'Embalamento', N'2026-05-06T04:00:00', N'5602487119371', N'Secagem de bacalhau, Gafanha da Nazaré (Ílhavo)', N'40.6100', N'-8.7300', N'12.00', N'CERT', N'MSC-C-51102', NULL, N'Bacalhau graúdo, caixas de 25 kg'),
    (N'BAC-NOR-2026-001', N'10', N'Expedicao', N'2026-05-07T04:00:00', N'5602487119371', N'Secagem de bacalhau, Gafanha da Nazaré (Ílhavo)', N'40.6100', N'-8.7300', N'12.50', N'GR', N'GR-SG-2026-0506', NULL, NULL),
    (N'BAC-NOR-2026-001', N'11', N'Transporte', N'2026-05-07T05:00:00', N'5606135374426', N'Secagem de bacalhau, Gafanha da Nazaré (Ílhavo)', N'40.6100', N'-8.7300', N'11.80', N'GR', N'GR-SG-2026-0506', NULL, N'Ílhavo → Pombal'),
    (N'BAC-NOR-2026-001', N'12', N'Recepcao', N'2026-05-07T07:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'5.10', N'GR', N'GR-REC-001-0507', NULL, N'Recepção no centro de distribuição'),
    (N'BAC-NOR-2026-001', N'13', N'Armazenamento', N'2026-05-07T09:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'15.70', NULL, NULL, NULL, NULL),
    (N'BAC-NOR-2026-001', N'14', N'Expedicao', N'2026-05-08T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'9.30', N'GR', N'GR-LAC-BAC001-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'BAC-NOR-2026-001', N'15', N'Transporte', N'2026-05-08T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'7.10', N'GR', N'GR-LAC-BAC001-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'BAC-NOR-2026-001', N'16', N'Expedicao', N'2026-05-08T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'5.80', N'GR', N'GR-LAC-BAC001-02', NULL, N'Para Loja Coimbra Solum'),
    (N'BAC-NOR-2026-001', N'17', N'Transporte', N'2026-05-08T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.90', N'GR', N'GR-LAC-BAC001-02', NULL, N'Pombal → Coimbra Solum'),
    (N'BAC-NOR-2026-001', N'18', N'Expedicao', N'2026-05-08T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'12.70', N'GR', N'GR-LAC-BAC001-03', NULL, N'Para Loja Covilhã Centro'),
    (N'BAC-NOR-2026-001', N'19', N'Transporte', N'2026-05-08T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.80', N'GR', N'GR-LAC-BAC001-03', NULL, N'Pombal → Covilhã Centro'),
    (N'BAC-NOR-2026-001', N'20', N'Expedicao', N'2026-05-08T05:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'15.70', N'GR', N'GR-LAC-BAC001-04', NULL, N'Para Loja Viseu Jugueiros'),
    (N'BAC-NOR-2026-001', N'21', N'Transporte', N'2026-05-08T05:05:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'12.60', N'GR', N'GR-LAC-BAC001-04', NULL, N'Pombal → Viseu Jugueiros'),
    (N'BAC-NOR-2026-001', N'22', N'Expedicao', N'2026-05-08T05:10:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'10.70', N'GR', N'GR-LAC-BAC001-05', NULL, N'Para Loja Aveiro Esgueira'),
    (N'BAC-NOR-2026-001', N'23', N'Transporte', N'2026-05-08T05:15:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.40', N'GR', N'GR-LAC-BAC001-05', NULL, N'Pombal → Aveiro Esgueira'),
    (N'BAC-NOR-2026-001', N'24', N'Recepcao', N'2026-05-08T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'12.50', N'GR', N'GR-LAC-BAC001-02', NULL, N'Recepção na loja'),
    (N'BAC-NOR-2026-001', N'25', N'Recepcao', N'2026-05-08T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'8.70', N'GR', N'GR-LAC-BAC001-01', NULL, N'Recepção na loja'),
    (N'BAC-NOR-2026-001', N'26', N'Recepcao', N'2026-05-08T06:27:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'15.50', N'GR', N'GR-LAC-BAC001-05', NULL, N'Recepção na loja'),
    (N'BAC-NOR-2026-001', N'27', N'Recepcao', N'2026-05-08T06:47:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'15.40', N'GR', N'GR-LAC-BAC001-04', NULL, N'Recepção na loja'),
    (N'BAC-NOR-2026-001', N'28', N'Recepcao', N'2026-05-08T07:13:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'10.50', N'GR', N'GR-LAC-BAC001-03', NULL, N'Recepção na loja'),
    (N'BAC-NOR-2026-001', N'29', N'Venda', N'2026-05-08T12:18:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-260508-501', NULL, NULL),
    (N'BAC-NOR-2026-001', N'30', N'Venda', N'2026-05-08T13:19:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-260508-611', NULL, NULL),
    (N'BAC-NOR-2026-001', N'31', N'Venda', N'2026-05-08T16:08:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-260508-970', NULL, NULL),
    (N'BAC-NOR-2026-001', N'32', N'Venda', N'2026-05-08T18:36:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-260508-432', NULL, NULL),
    (N'BAC-NOR-2026-001', N'33', N'Venda', N'2026-05-08T19:32:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-260508-102', NULL, NULL),
    (N'BAC-NOR-2026-001', N'34', N'Venda', N'2026-05-09T10:35:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-260509-472', NULL, NULL);
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'BAC-NOR-2026-001', N'35', N'Venda', N'2026-05-09T11:48:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-260509-580', NULL, NULL),
    (N'BAC-NOR-2026-001', N'36', N'Venda', N'2026-05-09T14:19:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-260509-190', NULL, NULL),
    (N'BAC-NOR-2026-001', N'37', N'Venda', N'2026-05-09T14:49:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-260509-566', NULL, NULL),
    (N'BAC-NOR-2026-001', N'38', N'Venda', N'2026-05-09T16:09:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-260509-531', NULL, NULL),
    (N'PIC-BRA-2026-018', N'1', N'Producao', N'2026-09-01T06:00:00', N'7897813586677', N'Frigorífico, Campo Grande (BR)', N'-20.4697', N'-54.6201', NULL, NULL, NULL, NULL, N'Abate'),
    (N'PIC-BRA-2026-018', N'2', N'Transformacao', N'2026-09-02T06:00:00', N'7897813586677', N'Frigorífico, Campo Grande (BR)', N'-20.4697', N'-54.6201', N'-20.00', NULL, NULL, NULL, N'Desmancha e congelação'),
    (N'PIC-BRA-2026-018', N'3', N'Embalamento', N'2026-09-03T06:00:00', N'7897813586677', N'Frigorífico, Campo Grande (BR)', N'-20.4697', N'-54.6201', N'-20.50', NULL, NULL, NULL, N'Embalagem em vácuo'),
    (N'PIC-BRA-2026-018', N'4', N'Armazenamento', N'2026-09-04T06:00:00', N'7897813586677', N'Frigorífico, Campo Grande (BR)', N'-20.4697', N'-54.6201', N'-22.00', NULL, NULL, NULL, NULL),
    (N'PIC-BRA-2026-018', N'5', N'Expedicao', N'2026-09-11T06:00:00', N'7897813586677', N'Frigorífico, Campo Grande (BR)', N'-20.4697', N'-54.6201', N'-21.00', N'CS', N'BR-CSI-2026-55120', NULL, NULL),
    (N'PIC-BRA-2026-018', N'6', N'Transporte', N'2026-09-11T08:00:00', N'7897813586677', N'Frigorífico, Campo Grande (BR)', N'-20.4697', N'-54.6201', N'-20.20', NULL, NULL, NULL, N'Campo Grande → Porto de Santos'),
    (N'PIC-BRA-2026-018', N'7', N'Transporte', N'2026-09-15T06:00:00', N'5601967985024', N'Porto de Santos (BR)', N'-23.9608', N'-46.3336', N'-21.00', N'BL', N'BL-LAC-2026-0912', NULL, N'Porto de Santos (BR) → Porto de Lisboa'),
    (N'PIC-BRA-2026-018', N'8', N'Recepcao', N'2026-10-01T06:00:00', N'5608310505236', N'Porto de Lisboa, posto de controlo fronteiriço', N'38.7050', N'-9.1100', N'-20.40', N'DSCE', N'DSCE-PT-2026-08812', NULL, N'Controlo veterinário e desalfandegamento'),
    (N'PIC-BRA-2026-018', N'9', N'Transporte', N'2026-10-02T06:00:00', N'5606135374426', N'Porto de Lisboa, posto de controlo fronteiriço', N'38.7050', N'-9.1100', N'-19.60', N'DAU', N'PT26-DAU-0081120', NULL, N'Lisboa → Pombal'),
    (N'PIC-BRA-2026-018', N'10', N'Recepcao', N'2026-10-02T08:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-20.20', N'GR', N'GR-REC-018-1002', NULL, N'Recepção no centro de distribuição'),
    (N'PIC-BRA-2026-018', N'11', N'Armazenamento', N'2026-10-02T10:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-22.20', NULL, NULL, NULL, NULL),
    (N'PIC-BRA-2026-018', N'12', N'Expedicao', N'2026-10-03T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-21.40', N'GR', N'GR-LAC-PIC018-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'PIC-BRA-2026-018', N'13', N'Transporte', N'2026-10-03T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-22.80', N'GR', N'GR-LAC-PIC018-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'PIC-BRA-2026-018', N'14', N'Expedicao', N'2026-10-03T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-23.50', N'GR', N'GR-LAC-PIC018-02', NULL, N'Para Loja Coimbra Solum'),
    (N'PIC-BRA-2026-018', N'15', N'Transporte', N'2026-10-03T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-22.40', N'GR', N'GR-LAC-PIC018-02', NULL, N'Pombal → Coimbra Solum'),
    (N'PIC-BRA-2026-018', N'16', N'Expedicao', N'2026-10-03T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-20.30', N'GR', N'GR-LAC-PIC018-03', NULL, N'Para Loja Aveiro Esgueira'),
    (N'PIC-BRA-2026-018', N'17', N'Transporte', N'2026-10-03T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'-20.00', N'GR', N'GR-LAC-PIC018-03', NULL, N'Pombal → Aveiro Esgueira'),
    (N'PIC-BRA-2026-018', N'18', N'Recepcao', N'2026-10-03T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'-20.30', N'GR', N'GR-LAC-PIC018-02', NULL, N'Recepção na loja'),
    (N'PIC-BRA-2026-018', N'19', N'Recepcao', N'2026-10-03T06:07:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'-22.10', N'GR', N'GR-LAC-PIC018-03', NULL, N'Recepção na loja'),
    (N'PIC-BRA-2026-018', N'20', N'Recepcao', N'2026-10-03T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'-23.00', N'GR', N'GR-LAC-PIC018-01', NULL, N'Recepção na loja'),
    (N'PIC-BRA-2026-018', N'21', N'Venda', N'2026-10-03T11:34:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261003-466', NULL, NULL),
    (N'PIC-BRA-2026-018', N'22', N'Venda', N'2026-10-03T13:05:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261003-648', NULL, NULL),
    (N'PIC-BRA-2026-018', N'23', N'Venda', N'2026-10-03T16:18:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261003-782', NULL, NULL),
    (N'PIC-BRA-2026-018', N'24', N'Venda', N'2026-10-04T14:34:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261004-372', NULL, NULL),
    (N'PIC-BRA-2026-018', N'25', N'Venda', N'2026-10-04T16:49:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261004-595', NULL, NULL),
    (N'PIC-BRA-2026-018', N'26', N'Venda', N'2026-10-04T17:32:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261004-570', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'1', N'Producao', N'2026-04-15T08:00:00', N'7894317736546', N'Silo da cooperativa, Rio Verde (BR)', N'-17.7923', N'-50.9192', NULL, N'CERT', N'RTRS-BR-0391', NULL, N'Colheita mecânica'),
    (N'SOJ-BRA-2026-002', N'2', N'Armazenamento', N'2026-04-20T08:00:00', N'7894317736546', N'Silo da cooperativa, Rio Verde (BR)', N'-17.7923', N'-50.9192', N'22.00', NULL, NULL, NULL, N'Secagem e silagem'),
    (N'SOJ-BRA-2026-002', N'3', N'Expedicao', N'2026-05-25T08:00:00', N'7894317736546', N'Silo da cooperativa, Rio Verde (BR)', N'-17.7923', N'-50.9192', N'23.00', N'NF', N'NF-e 351204-0001', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'4', N'Transporte', N'2026-05-25T11:00:00', N'7894317736546', N'Silo da cooperativa, Rio Verde (BR)', N'-17.7923', N'-50.9192', N'24.00', NULL, NULL, NULL, N'Rio Verde → Porto de Santos'),
    (N'SOJ-BRA-2026-002', N'5', N'Transporte', N'2026-05-30T08:00:00', N'5601967985024', N'Porto de Santos (BR)', N'-23.9608', N'-46.3336', N'21.00', N'BL', N'BL-LAC-2026-0410', NULL, N'Porto de Santos (BR) → Porto de Leixões'),
    (N'SOJ-BRA-2026-002', N'6', N'Recepcao', N'2026-06-19T08:00:00', N'5605782299427', N'Porto de Leixões', N'41.1850', N'-8.7020', N'18.00', N'DAU', N'PT26-DAU-0033015', NULL, N'Desalfandegamento'),
    (N'SOJ-BRA-2026-002', N'7', N'Transporte', N'2026-06-20T08:00:00', N'5606135374426', N'Porto de Leixões', N'41.1850', N'-8.7020', N'17.50', N'GR', N'GR-GT-2026-0620', NULL, N'Leixões → Alverca'),
    (N'SOJ-BRA-2026-002', N'8', N'Transformacao', N'2026-06-24T08:00:00', N'5605782299427', N'Unidade de embalamento, Alverca do Ribatejo', N'38.8960', N'-9.0390', N'19.00', N'ANL', N'ANL-GT-2026-071', NULL, N'Limpeza e calibragem'),
    (N'SOJ-BRA-2026-002', N'9', N'Embalamento', N'2026-06-25T08:00:00', N'5605782299427', N'Unidade de embalamento, Alverca do Ribatejo', N'38.8960', N'-9.0390', N'19.50', NULL, NULL, NULL, N'Sacos de 1 kg'),
    (N'SOJ-BRA-2026-002', N'10', N'Expedicao', N'2026-06-26T08:00:00', N'5605782299427', N'Unidade de embalamento, Alverca do Ribatejo', N'38.8960', N'-9.0390', N'19.00', N'GR', N'GR-GT-2026-0626', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'11', N'Transporte', N'2026-06-26T10:00:00', N'5606135374426', N'Unidade de embalamento, Alverca do Ribatejo', N'38.8960', N'-9.0390', N'18.40', N'GR', N'GR-GT-2026-0626', NULL, N'Alverca → Pombal'),
    (N'SOJ-BRA-2026-002', N'12', N'Recepcao', N'2026-06-26T13:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'10.30', N'GR', N'GR-REC-002-0626', NULL, N'Recepção no centro de distribuição'),
    (N'SOJ-BRA-2026-002', N'13', N'Armazenamento', N'2026-06-26T15:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'14.30', NULL, NULL, NULL, NULL),
    (N'SOJ-BRA-2026-002', N'14', N'Expedicao', N'2026-06-27T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'9.60', N'GR', N'GR-LAC-SOJ002-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'SOJ-BRA-2026-002', N'15', N'Transporte', N'2026-06-27T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'19.80', N'GR', N'GR-LAC-SOJ002-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'SOJ-BRA-2026-002', N'16', N'Expedicao', N'2026-06-27T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'14.30', N'GR', N'GR-LAC-SOJ002-02', NULL, N'Para Loja Viseu Jugueiros'),
    (N'SOJ-BRA-2026-002', N'17', N'Transporte', N'2026-06-27T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'10.30', N'GR', N'GR-LAC-SOJ002-02', NULL, N'Pombal → Viseu Jugueiros'),
    (N'SOJ-BRA-2026-002', N'18', N'Expedicao', N'2026-06-27T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'11.70', N'GR', N'GR-LAC-SOJ002-03', NULL, N'Para Loja Covilhã Centro'),
    (N'SOJ-BRA-2026-002', N'19', N'Transporte', N'2026-06-27T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'18.90', N'GR', N'GR-LAC-SOJ002-03', NULL, N'Pombal → Covilhã Centro'),
    (N'SOJ-BRA-2026-002', N'20', N'Recepcao', N'2026-06-27T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'14.30', N'GR', N'GR-LAC-SOJ002-01', NULL, N'Recepção na loja');
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'SOJ-BRA-2026-002', N'21', N'Recepcao', N'2026-06-27T06:27:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'17.50', N'GR', N'GR-LAC-SOJ002-02', NULL, N'Recepção na loja'),
    (N'SOJ-BRA-2026-002', N'22', N'Recepcao', N'2026-06-27T07:13:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', N'20.70', N'GR', N'GR-LAC-SOJ002-03', NULL, N'Recepção na loja'),
    (N'SOJ-BRA-2026-002', N'23', N'Venda', N'2026-06-27T13:50:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-260627-919', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'24', N'Venda', N'2026-06-27T16:05:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-260627-717', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'25', N'Venda', N'2026-06-27T18:33:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-260627-839', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'26', N'Venda', N'2026-06-28T14:19:00', N'5605435732752', N'Loja Covilhã Centro', N'40.2806', N'-7.5040', NULL, N'FT', N'FT-COV01-260628-913', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'27', N'Venda', N'2026-06-28T15:48:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-260628-225', NULL, NULL),
    (N'SOJ-BRA-2026-002', N'28', N'Venda', N'2026-06-28T19:49:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'FT', N'FT-VIS01-260628-317', NULL, NULL),
    (N'ALF-AND-2026-031', N'1', N'Producao', N'2026-11-10T06:00:00', N'8471678673506', N'Estufa e central hortícola, El Ejido (ES)', N'36.7764', N'-2.8146', NULL, N'CERT', N'GGN-4049928815260', NULL, N'Colheita em estufa'),
    (N'ALF-AND-2026-031', N'2', N'Armazenamento', N'2026-11-10T09:00:00', N'8471678673506', N'Estufa e central hortícola, El Ejido (ES)', N'36.7764', N'-2.8146', N'3.00', NULL, NULL, NULL, N'Hidro-arrefecimento'),
    (N'ALF-AND-2026-031', N'3', N'Embalamento', N'2026-11-10T11:00:00', N'8471678673506', N'Estufa e central hortícola, El Ejido (ES)', N'36.7764', N'-2.8146', N'3.40', NULL, NULL, NULL, N'Caixas de 12 unidades'),
    (N'ALF-AND-2026-031', N'4', N'Expedicao', N'2026-11-10T14:00:00', N'8471678673506', N'Estufa e central hortícola, El Ejido (ES)', N'36.7764', N'-2.8146', N'3.10', N'CMR', N'CMR-HP-2026-55821', NULL, NULL),
    (N'ALF-AND-2026-031', N'5', N'Transporte', N'2026-11-10T15:00:00', N'5606135374426', N'Estufa e central hortícola, El Ejido (ES)', N'36.7764', N'-2.8146', N'3.50', N'CMR', N'CMR-HP-2026-55821', NULL, N'El Ejido (ES) → Pombal'),
    (N'ALF-AND-2026-031', N'6', N'Transporte', N'2026-11-10T22:00:00', N'5606135374426', N'Badajoz (ES)', N'38.8794', N'-6.9707', N'3.80', N'CMR', N'CMR-HP-2026-55821', NULL, N'Leitura do registador de temperatura'),
    (N'ALF-AND-2026-031', N'7', N'Recepcao', N'2026-11-11T00:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.10', N'GR', N'GR-REC-031-1111', NULL, N'Recepção no centro de distribuição'),
    (N'ALF-AND-2026-031', N'8', N'Armazenamento', N'2026-11-11T02:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.10', NULL, NULL, NULL, NULL),
    (N'ALF-AND-2026-031', N'9', N'Expedicao', N'2026-11-12T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.90', N'GR', N'GR-LAC-ALF031-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'ALF-AND-2026-031', N'10', N'Transporte', N'2026-11-12T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.20', N'GR', N'GR-LAC-ALF031-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'ALF-AND-2026-031', N'11', N'Expedicao', N'2026-11-12T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.10', N'GR', N'GR-LAC-ALF031-02', NULL, N'Para Loja Coimbra Solum'),
    (N'ALF-AND-2026-031', N'12', N'Transporte', N'2026-11-12T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'4.10', N'GR', N'GR-LAC-ALF031-02', NULL, N'Pombal → Coimbra Solum'),
    (N'ALF-AND-2026-031', N'13', N'Expedicao', N'2026-11-12T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.60', N'GR', N'GR-LAC-ALF031-03', NULL, N'Para Loja Viseu Jugueiros'),
    (N'ALF-AND-2026-031', N'14', N'Transporte', N'2026-11-12T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.10', N'GR', N'GR-LAC-ALF031-03', NULL, N'Pombal → Viseu Jugueiros'),
    (N'ALF-AND-2026-031', N'15', N'Recepcao', N'2026-11-12T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'1.90', N'GR', N'GR-LAC-ALF031-02', NULL, N'Recepção na loja'),
    (N'ALF-AND-2026-031', N'16', N'Recepcao', N'2026-11-12T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'3.30', N'GR', N'GR-LAC-ALF031-01', NULL, N'Recepção na loja'),
    (N'ALF-AND-2026-031', N'17', N'Recepcao', N'2026-11-12T06:37:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', N'3.90', N'GR', N'GR-LAC-ALF031-03', NULL, N'Recepção na loja'),
    (N'ALF-AND-2026-031', N'18', N'Recolha', N'2026-11-13T02:37:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', NULL, N'RASFF', N'RASFF-2026.8841', NULL, N'Recolha preventiva: resíduos de fitofármaco acima do LMR'),
    (N'ALF-AND-2026-031', N'19', N'Recolha', N'2026-11-13T03:37:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'RASFF', N'RASFF-2026.8841', NULL, N'Lote retirado da prateleira'),
    (N'ALF-AND-2026-031', N'20', N'Recolha', N'2026-11-13T04:37:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'RASFF', N'RASFF-2026.8841', NULL, N'Lote retirado da prateleira'),
    (N'ALF-AND-2026-031', N'21', N'Recolha', N'2026-11-13T05:37:00', N'5604943302686', N'Loja Viseu Jugueiros', N'40.6566', N'-7.9125', NULL, N'RASFF', N'RASFF-2026.8841', NULL, N'Lote retirado da prateleira'),
    (N'LIC-MAD-2026-006', N'1', N'Producao', N'2026-11-02T06:00:00', N'3007735517732', N'Pomar e central, Toamasina (MG)', N'-18.1492', N'49.4023', NULL, N'CERT', N'GGN-4052852112342', NULL, N'Colheita'),
    (N'LIC-MAD-2026-006', N'2', N'Transformacao', N'2026-11-03T06:00:00', N'3007735517732', N'Pomar e central, Toamasina (MG)', N'-18.1492', N'49.4023', N'4.20', N'CF', N'MG-CF-2026-01187', NULL, N'Tratamento, calibragem e certificado fitossanitário'),
    (N'LIC-MAD-2026-006', N'3', N'Embalamento', N'2026-11-03T12:00:00', N'3007735517732', N'Pomar e central, Toamasina (MG)', N'-18.1492', N'49.4023', N'4.00', NULL, NULL, NULL, N'Cuvetes de 500 g'),
    (N'LIC-MAD-2026-006', N'4', N'Transporte', N'2026-11-04T06:00:00', N'3007735517732', N'Pomar e central, Toamasina (MG)', N'-18.1492', N'49.4023', N'4.50', NULL, NULL, NULL, N'Toamasina → Aeroporto de Antananarivo'),
    (N'LIC-MAD-2026-006', N'5', N'Expedicao', N'2026-11-05T06:00:00', N'3007735517732', N'Aeroporto de Antananarivo (MG)', N'-18.7969', N'47.4788', N'4.10', N'AWB', N'AWB-176-48812030', NULL, N'Carga aérea'),
    (N'LIC-MAD-2026-006', N'6', N'Transporte', N'2026-11-05T08:00:00', N'5609382078222', N'Aeroporto de Antananarivo (MG)', N'-18.7969', N'47.4788', N'4.80', N'AWB', N'AWB-176-48812030', NULL, N'Antananarivo → Paris-Charles de Gaulle'),
    (N'LIC-MAD-2026-006', N'7', N'Transporte', N'2026-11-06T06:00:00', N'5609382078222', N'Aeroporto Paris-Charles de Gaulle (FR)', N'49.0097', N'2.5479', N'4.40', N'AWB', N'AWB-176-48812030', NULL, N'Paris-Charles de Gaulle → Lisboa'),
    (N'LIC-MAD-2026-006', N'8', N'Recepcao', N'2026-11-06T12:00:00', N'5609382078222', N'Aeroporto de Lisboa, posto de controlo fronteiriço', N'38.7742', N'-9.1342', N'4.00', N'DAU', N'PT26-DAU-0090412', NULL, N'Controlo fitossanitário e desalfandegamento'),
    (N'LIC-MAD-2026-006', N'9', N'Transporte', N'2026-11-06T15:00:00', N'5606135374426', N'Aeroporto de Lisboa, posto de controlo fronteiriço', N'38.7742', N'-9.1342', N'3.60', N'GR', N'GR-FI-2026-1106', NULL, N'Lisboa → Pombal'),
    (N'LIC-MAD-2026-006', N'10', N'Recepcao', N'2026-11-06T19:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.50', N'GR', N'GR-REC-006-1106', NULL, N'Recepção no centro de distribuição'),
    (N'LIC-MAD-2026-006', N'11', N'Armazenamento', N'2026-11-06T21:00:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.30', NULL, NULL, NULL, NULL),
    (N'LIC-MAD-2026-006', N'12', N'Expedicao', N'2026-11-07T04:30:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.80', N'GR', N'GR-LAC-LIC006-01', NULL, N'Para Loja Lisboa Alvalade'),
    (N'LIC-MAD-2026-006', N'13', N'Transporte', N'2026-11-07T04:35:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.20', N'GR', N'GR-LAC-LIC006-01', NULL, N'Pombal → Lisboa Alvalade'),
    (N'LIC-MAD-2026-006', N'14', N'Expedicao', N'2026-11-07T04:40:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.70', N'GR', N'GR-LAC-LIC006-02', NULL, N'Para Loja Coimbra Solum'),
    (N'LIC-MAD-2026-006', N'15', N'Transporte', N'2026-11-07T04:45:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'2.00', N'GR', N'GR-LAC-LIC006-02', NULL, N'Pombal → Coimbra Solum'),
    (N'LIC-MAD-2026-006', N'16', N'Expedicao', N'2026-11-07T04:50:00', N'5608310505236', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.30', N'GR', N'GR-LAC-LIC006-03', NULL, N'Para Loja Aveiro Esgueira'),
    (N'LIC-MAD-2026-006', N'17', N'Transporte', N'2026-11-07T04:55:00', N'5606135374426', N'Centro de distribuição, Pombal', N'39.9160', N'-8.6280', N'3.00', N'GR', N'GR-LAC-LIC006-03', NULL, N'Pombal → Aveiro Esgueira'),
    (N'LIC-MAD-2026-006', N'18', N'Recepcao', N'2026-11-07T05:27:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', N'4.00', N'GR', N'GR-LAC-LIC006-02', NULL, N'Recepção na loja'),
    (N'LIC-MAD-2026-006', N'19', N'Recepcao', N'2026-11-07T06:07:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', N'2.60', N'GR', N'GR-LAC-LIC006-03', NULL, N'Recepção na loja'),
    (N'LIC-MAD-2026-006', N'20', N'Recepcao', N'2026-11-07T06:23:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', N'2.00', N'GR', N'GR-LAC-LIC006-01', NULL, N'Recepção na loja'),
    (N'LIC-MAD-2026-006', N'21', N'Venda', N'2026-11-07T11:49:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261107-879', NULL, NULL);
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'LIC-MAD-2026-006', N'22', N'Venda', N'2026-11-07T13:19:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261107-106', NULL, NULL),
    (N'LIC-MAD-2026-006', N'23', N'Venda', N'2026-11-07T15:48:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261107-958', NULL, NULL),
    (N'LIC-MAD-2026-006', N'24', N'Venda', N'2026-11-08T10:49:00', N'5607088435424', N'Loja Coimbra Solum', N'40.2056', N'-8.4196', NULL, N'FT', N'FT-COI01-261108-322', NULL, NULL),
    (N'LIC-MAD-2026-006', N'25', N'Venda', N'2026-11-08T10:50:00', N'5601449115413', N'Loja Aveiro Esgueira', N'40.6405', N'-8.6538', NULL, N'FT', N'FT-AVE01-261108-106', NULL, NULL),
    (N'LIC-MAD-2026-006', N'26', N'Venda', N'2026-11-08T17:17:00', N'5609524929894', N'Loja Lisboa Alvalade', N'38.7520', N'-9.1440', NULL, N'FT', N'FT-LIS01-261108-984', NULL, NULL);
GO
EXEC dbo.sp_importar_eventos;
GO

-- 7) Vendas 1-a-1 sem duplicar eventos (TG/csv/vendas.csv)
TRUNCATE TABLE dbo.stg_vendas;
INSERT INTO dbo.stg_vendas (codigo_lote, codigo_loja, data_hora, quantidade, preco_unitario) VALUES
    (N'MIR-FUN-2026-007', N'COV01', N'2026-07-16T14:17:00', N'304', N'2.49'),
    (N'MIR-FUN-2026-007', N'COV01', N'2026-07-17T12:05:00', N'168', N'2.49'),
    (N'MIR-FUN-2026-007', N'COI01', N'2026-07-16T18:18:00', N'234', N'2.49'),
    (N'MIR-FUN-2026-007', N'COI01', N'2026-07-17T12:06:00', N'145', N'2.49'),
    (N'MIR-FUN-2026-007', N'VIS01', N'2026-07-16T14:19:00', N'246', N'2.49'),
    (N'MIR-FUN-2026-007', N'VIS01', N'2026-07-17T11:19:00', N'138', N'2.49'),
    (N'CER-FUN-2026-012', N'LIS01', N'2026-06-12T13:05:00', N'157.0', N'7.99'),
    (N'CER-FUN-2026-012', N'LIS01', N'2026-06-13T12:32:00', N'71.1', N'7.99'),
    (N'CER-FUN-2026-012', N'COI01', N'2026-06-12T18:06:00', N'255.0', N'7.99'),
    (N'CER-FUN-2026-012', N'COI01', N'2026-06-13T16:18:00', N'103.7', N'7.99'),
    (N'CER-FUN-2026-012', N'AVE01', N'2026-06-12T16:34:00', N'194.7', N'7.99'),
    (N'CER-FUN-2026-012', N'AVE01', N'2026-06-13T14:50:00', N'91.7', N'7.99'),
    (N'QSE-SEI-2026-003', N'COV01', N'2026-10-28T18:32:00', N'46', N'24.90'),
    (N'QSE-SEI-2026-003', N'COV01', N'2026-10-29T19:05:00', N'24', N'24.90'),
    (N'QSE-SEI-2026-003', N'VIS01', N'2026-10-28T18:18:00', N'43', N'24.90'),
    (N'QSE-SEI-2026-003', N'VIS01', N'2026-10-29T14:33:00', N'32', N'24.90'),
    (N'QSE-SEI-2026-003', N'LIS01', N'2026-10-28T12:50:00', N'54', N'24.90'),
    (N'QSE-SEI-2026-003', N'LIS01', N'2026-10-29T12:19:00', N'37', N'24.90'),
    (N'PRE-BEJ-2026-021', N'LIS01', N'2026-10-30T14:32:00', N'81.6', N'29.90'),
    (N'PRE-BEJ-2026-021', N'LIS01', N'2026-10-31T14:17:00', N'52.4', N'29.90'),
    (N'PRE-BEJ-2026-021', N'COI01', N'2026-10-30T10:06:00', N'111.1', N'29.90'),
    (N'PRE-BEJ-2026-021', N'COI01', N'2026-10-31T10:33:00', N'79.2', N'29.90'),
    (N'PRE-BEJ-2026-021', N'AVE01', N'2026-10-30T10:19:00', N'86.5', N'29.90'),
    (N'PRE-BEJ-2026-021', N'AVE01', N'2026-10-31T19:34:00', N'34.6', N'29.90'),
    (N'POS-MIR-2026-009', N'LIS01', N'2026-11-14T02:53:00', N'34.0', N'18.90'),
    (N'POS-MIR-2026-009', N'LIS01', N'2026-11-14T17:05:00', N'16.9', N'18.90'),
    (N'POS-MIR-2026-009', N'COV01', N'2026-11-14T17:49:00', N'33.8', N'18.90'),
    (N'POS-MIR-2026-009', N'COV01', N'2026-11-15T12:33:00', N'25.7', N'18.90'),
    (N'POS-MIR-2026-009', N'VIS01', N'2026-11-14T11:34:00', N'29.9', N'18.90'),
    (N'POS-MIR-2026-009', N'VIS01', N'2026-11-15T13:50:00', N'22.7', N'18.90'),
    (N'SAL-NOR-2026-014', N'LIS01', N'2026-10-30T15:17:00', N'129.3', N'16.99'),
    (N'SAL-NOR-2026-014', N'LIS01', N'2026-10-31T12:05:00', N'65.6', N'16.99'),
    (N'SAL-NOR-2026-014', N'COI01', N'2026-10-30T15:33:00', N'160.8', N'16.99'),
    (N'SAL-NOR-2026-014', N'COI01', N'2026-10-31T10:18:00', N'98.7', N'16.99'),
    (N'SAL-NOR-2026-014', N'AVE01', N'2026-10-30T13:19:00', N'218.7', N'16.99'),
    (N'SAL-NOR-2026-014', N'AVE01', N'2026-10-31T13:07:00', N'118.3', N'16.99'),
    (N'ROB-CVI-2026-005', N'LIS01', N'2026-11-04T14:32:00', N'113.8', N'13.49'),
    (N'ROB-CVI-2026-005', N'LIS01', N'2026-11-05T17:48:00', N'89.1', N'13.49'),
    (N'ROB-CVI-2026-005', N'COI01', N'2026-11-04T15:06:00', N'81.9', N'13.49'),
    (N'ROB-CVI-2026-005', N'COI01', N'2026-11-05T11:06:00', N'37.7', N'13.49'),
    (N'ROB-CVI-2026-005', N'COV01', N'2026-11-04T18:34:00', N'121.3', N'13.49'),
    (N'ROB-CVI-2026-005', N'COV01', N'2026-11-05T13:07:00', N'56.9', N'13.49'),
    (N'DOU-VIA-2026-011', N'AVE01', N'2026-11-05T11:05:00', N'164.1', N'11.99'),
    (N'DOU-VIA-2026-011', N'AVE01', N'2026-11-06T12:05:00', N'125.3', N'11.99'),
    (N'DOU-VIA-2026-011', N'VIS01', N'2026-11-05T14:18:00', N'108.1', N'11.99'),
    (N'DOU-VIA-2026-011', N'VIS01', N'2026-11-06T12:06:00', N'56.5', N'11.99'),
    (N'DOU-VIA-2026-011', N'COI01', N'2026-11-05T10:07:00', N'94.6', N'11.99'),
    (N'DOU-VIA-2026-011', N'COI01', N'2026-11-06T12:07:00', N'40.3', N'11.99'),
    (N'TRU-MAN-2026-004', N'COV01', N'2026-11-06T10:32:00', N'56.3', N'7.99'),
    (N'TRU-MAN-2026-004', N'COV01', N'2026-11-07T18:48:00', N'42.6', N'7.99');
INSERT INTO dbo.stg_vendas (codigo_lote, codigo_loja, data_hora, quantidade, preco_unitario) VALUES
    (N'TRU-MAN-2026-004', N'VIS01', N'2026-11-06T15:49:00', N'53.6', N'7.99'),
    (N'TRU-MAN-2026-004', N'VIS01', N'2026-11-07T17:33:00', N'37.4', N'7.99'),
    (N'TRU-MAN-2026-004', N'COI01', N'2026-11-06T16:50:00', N'53.8', N'7.99'),
    (N'TRU-MAN-2026-004', N'COI01', N'2026-11-07T13:07:00', N'40.0', N'7.99'),
    (N'BAC-NOR-2026-001', N'LIS01', N'2026-05-08T19:32:00', N'153.4', N'12.99'),
    (N'BAC-NOR-2026-001', N'LIS01', N'2026-05-09T11:48:00', N'74.0', N'12.99'),
    (N'BAC-NOR-2026-001', N'COI01', N'2026-05-08T12:18:00', N'243.1', N'12.99'),
    (N'BAC-NOR-2026-001', N'COI01', N'2026-05-09T14:49:00', N'172.4', N'12.99'),
    (N'BAC-NOR-2026-001', N'COV01', N'2026-05-08T13:19:00', N'244.3', N'12.99'),
    (N'BAC-NOR-2026-001', N'COV01', N'2026-05-09T14:19:00', N'154.2', N'12.99'),
    (N'BAC-NOR-2026-001', N'VIS01', N'2026-05-08T16:08:00', N'236.3', N'12.99'),
    (N'BAC-NOR-2026-001', N'VIS01', N'2026-05-09T10:35:00', N'152.8', N'12.99'),
    (N'BAC-NOR-2026-001', N'AVE01', N'2026-05-08T18:36:00', N'260.4', N'12.99'),
    (N'BAC-NOR-2026-001', N'AVE01', N'2026-05-09T16:09:00', N'119.9', N'12.99'),
    (N'PIC-BRA-2026-018', N'LIS01', N'2026-10-03T13:05:00', N'190.1', N'21.99'),
    (N'PIC-BRA-2026-018', N'LIS01', N'2026-10-04T17:32:00', N'111.1', N'21.99'),
    (N'PIC-BRA-2026-018', N'COI01', N'2026-10-03T16:18:00', N'275.7', N'21.99'),
    (N'PIC-BRA-2026-018', N'COI01', N'2026-10-04T16:49:00', N'167.6', N'21.99'),
    (N'PIC-BRA-2026-018', N'AVE01', N'2026-10-03T11:34:00', N'272.5', N'21.99'),
    (N'PIC-BRA-2026-018', N'AVE01', N'2026-10-04T14:34:00', N'155.7', N'21.99'),
    (N'SOJ-BRA-2026-002', N'LIS01', N'2026-06-27T16:05:00', N'744', N'3.29'),
    (N'SOJ-BRA-2026-002', N'LIS01', N'2026-06-28T15:48:00', N'567', N'3.29'),
    (N'SOJ-BRA-2026-002', N'VIS01', N'2026-06-27T18:33:00', N'592', N'3.29'),
    (N'SOJ-BRA-2026-002', N'VIS01', N'2026-06-28T19:49:00', N'389', N'3.29'),
    (N'SOJ-BRA-2026-002', N'COV01', N'2026-06-27T13:50:00', N'740', N'3.29'),
    (N'SOJ-BRA-2026-002', N'COV01', N'2026-06-28T14:19:00', N'427', N'3.29'),
    (N'LIC-MAD-2026-006', N'LIS01', N'2026-11-07T15:48:00', N'190', N'4.99'),
    (N'LIC-MAD-2026-006', N'LIS01', N'2026-11-08T17:17:00', N'111', N'4.99'),
    (N'LIC-MAD-2026-006', N'COI01', N'2026-11-07T11:49:00', N'170', N'4.99'),
    (N'LIC-MAD-2026-006', N'COI01', N'2026-11-08T10:49:00', N'100', N'4.99'),
    (N'LIC-MAD-2026-006', N'AVE01', N'2026-11-07T13:19:00', N'237', N'4.99'),
    (N'LIC-MAD-2026-006', N'AVE01', N'2026-11-08T10:50:00', N'176', N'4.99');
GO
EXEC dbo.sp_importar_vendas;
GO

-- Limpeza das tabelas de staging após carga oficial
TRUNCATE TABLE dbo.stg_produtos;
TRUNCATE TABLE dbo.stg_fornecedores;
TRUNCATE TABLE dbo.stg_certificacoes;
TRUNCATE TABLE dbo.stg_lojas;
TRUNCATE TABLE dbo.stg_lotes;
TRUNCATE TABLE dbo.stg_eventos;
TRUNCATE TABLE dbo.stg_vendas;
GO

-- Verificação imediata das contagens carregadas
SELECT 'categoria'        AS tabela, COUNT(*) AS total FROM dbo.categoria
UNION ALL SELECT 'produto',          COUNT(*) FROM dbo.produto
UNION ALL SELECT 'empresa',          COUNT(*) FROM dbo.empresa
UNION ALL SELECT 'certificacao',     COUNT(*) FROM dbo.certificacao
UNION ALL SELECT 'loja',             COUNT(*) FROM dbo.loja
UNION ALL SELECT 'lote',             COUNT(*) FROM dbo.lote
UNION ALL SELECT 'evento',           COUNT(*) FROM dbo.evento
UNION ALL SELECT 'bloco',            COUNT(*) FROM dbo.bloco
UNION ALL SELECT 'rececao_loja',     COUNT(*) FROM dbo.rececao_loja
UNION ALL SELECT 'venda',            COUNT(*) FROM dbo.venda
UNION ALL SELECT 'documento',        COUNT(*) FROM dbo.documento
UNION ALL SELECT 'evento_documento', COUNT(*) FROM dbo.evento_documento
UNION ALL SELECT 'erro_importacao',  COUNT(*) FROM dbo.erro_importacao;
GO

PRINT N'08_dados_csv_oficiais.sql concluído sem erros.';
GO
GO

PRINT N'=== [9/9] A carregar seed complementar e validar cadeias (09_seed_complementar.sql) ===';

/* ===== 09_seed_complementar.sql ===== */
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
GO

PRINT N'=== RastreabilidadeBD criada, povoada e validada com sucesso! ===';
GO
