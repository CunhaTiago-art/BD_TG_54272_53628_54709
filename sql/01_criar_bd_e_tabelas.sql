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
