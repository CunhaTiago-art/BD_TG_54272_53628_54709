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
