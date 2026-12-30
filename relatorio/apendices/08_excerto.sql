-- Excerto: carga dos CSV oficiais pelas tabelas de staging e pelos sp_importar_*
-- ... (linhas 43 a 59 de sql/08_dados_csv_oficiais.sql)
INSERT INTO dbo.stg_produtos (codigo_ean, nome, categoria, descricao, unidade, validade_dias, temp_min, temp_max, conservacao) VALUES
    (N'5602640478901', N'Mirtilo do Fundao (125 g)', N'Fruta', N'Mirtilo fresco em cuvete de 125 g', N'emb', N'14', N'0.00', N'4.00', N'Refrigerado, 0 a 4 oC'),
    (N'5606950388417', N'Cereja do Fundao IGP', N'Fruta', N'Cereja fresca a granel, calibre 28+', N'kg', N'10', N'0.00', N'4.00', N'Refrigerado, 0 a 4 oC'),
    (N'5607141152756', N'Queijo Serra da Estrela DOP (Seia)', N'Lacticinios', N'Queijo de ovelha amanteigado, peca de cerca de 1 kg', N'un', N'60', N'2.00', N'8.00', N'Refrigerado, 2 a 8 oC'),
    (N'5602941231502', N'Presunto de Beja', N'Charcutaria', N'Presunto curado de porco alentejano, ao corte', N'kg', N'365', N'0.00', N'20.00', N'Local fresco e seco, ate 20 oC'),
    (N'5606488940231', N'Posta Mirandesa DOP', N'Carne', N'Posta de novilho de raca Mirandesa, embalada em vacuo', N'kg', N'6', N'0.00', N'4.00', N'Refrigerado, 0 a 4 oC'),
    (N'7036844084084', N'Salmao da Noruega (viveiro)', N'Peixe', N'Salmao fresco inteiro, de aquacultura', N'kg', N'7', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 oC'),
    (N'5602018548052', N'Robalo da Costa Vicentina (viveiro)', N'Peixe', N'Robalo fresco inteiro, de aquacultura', N'kg', N'7', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 oC'),
    (N'5603043835629', N'Dourada de Viana do Castelo (aquacultura)', N'Peixe', N'Dourada fresca inteira, de aquacultura', N'kg', N'7', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 oC'),
    (N'5607878942248', N'Truta de Manteigas', N'Peixe', N'Truta arco-iris fresca, eviscerada', N'kg', N'6', N'0.00', N'2.00', N'Refrigerado em gelo, 0 a 2 oC'),
    (N'5602670851804', N'Bacalhau da Noruega (graudo)', N'Peixe', N'Bacalhau seco e salgado, cura tradicional', N'kg', N'365', N'0.00', N'20.00', N'Local fresco e seco, ate 20 oC'),
    (N'7891043302410', N'Picanha do Brasil (congelada)', N'Carne', N'Picanha de bovino, congelada e embalada em vacuo', N'kg', N'540', N'-25.00', N'-18.00', N'Congelado, ?25 a ?18 oC'),
    (N'5601492901698', N'Soja em grao do Brasil (1 kg)', N'Mercearia', N'Soja amarela em grao, saco de 1 kg', N'un', N'365', N'5.00', N'25.00', N'Local fresco e seco'),
    (N'8462374262026', N'Alface romana da Andaluzia', N'Horticolas', N'Alface romana fresca, unidade', N'un', N'7', N'1.00', N'5.00', N'Refrigerado, 1 a 5 oC'),
    (N'5607079711346', N'Lichias de Madagascar (500 g)', N'Fruta', N'Lichias frescas em cuvete de 500 g', N'un', N'21', N'1.00', N'5.00', N'Refrigerado, 1 a 5 oC');
GO
EXEC dbo.sp_importar_produtos;
-- ... (linhas 130 a 137 de sql/08_dados_csv_oficiais.sql)
INSERT INTO dbo.stg_lojas (codigo_loja, gln, cidade, responsavel) VALUES
    (N'LIS01', N'5609524929894', N'Lisboa', N'Ana Ribeiro'),
    (N'COI01', N'5607088435424', N'Coimbra', N'Pedro Marques'),
    (N'COV01', N'5605435732752', N'Covilha', N'Marta Fonseca'),
    (N'VIS01', N'5604943302686', N'Viseu', N'Rui Gaspar'),
    (N'AVE01', N'5601449115413', N'Aveiro', N'Ines Tavares');
GO
EXEC dbo.sp_importar_lojas;
-- ... (linhas 142 a 158 de sql/08_dados_csv_oficiais.sql)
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
-- ... (linhas 163 a 172 de sql/08_dados_csv_oficiais.sql)
INSERT INTO dbo.stg_eventos (codigo_lote, ordem, tipo_evento, data_hora, gln_entidade, localizacao, latitude, longitude, temperatura, documento_tipo, documento_ref, ordem_corrigida, observacoes) VALUES
    (N'MIR-FUN-2026-007', N'1', N'Producao', N'2026-07-14T06:30:00', N'5603045499874', N'Pomar, Alcongosta (Fundao)', N'40.1180', N'-7.4870', NULL, NULL, NULL, NULL, N'Colheita manual'),
    (N'MIR-FUN-2026-007', N'2', N'Armazenamento', N'2026-07-14T09:30:00', N'5603045499874', N'Central fruteira, Fundao', N'40.1405', N'-7.5013', N'2.00', NULL, NULL, NULL, N'Pre-refrigeracao'),
    (N'MIR-FUN-2026-007', N'3', N'Embalamento', N'2026-07-14T14:30:00', N'5603045499874', N'Central fruteira, Fundao', N'40.1405', N'-7.5013', N'3.10', NULL, NULL, NULL, N'Cuvetes de 125 g'),
    (N'MIR-FUN-2026-007', N'4', N'Armazenamento', N'2026-07-14T18:30:00', N'5603045499874', N'Central fruteira, Fundao', N'40.1405', N'-7.5013', N'1.60', NULL, NULL, NULL, NULL),
    (N'MIR-FUN-2026-007', N'5', N'Expedicao', N'2026-07-15T04:30:00', N'5603045499874', N'Central fruteira, Fundao', N'40.1405', N'-7.5013', N'2.20', N'GR', N'GR-FG-2026-0714', NULL, NULL),
    (N'MIR-FUN-2026-007', N'6', N'Transporte', N'2026-07-15T05:30:00', N'5606628898903', N'Central fruteira, Fundao', N'40.1405', N'-7.5013', N'2.60', N'GR', N'GR-FG-2026-0714', NULL, N'Fundao -> Pombal'),
    (N'MIR-FUN-2026-007', N'7', N'Recepcao', N'2026-07-15T09:30:00', N'5608310505236', N'Centro de distribuicao, Pombal', N'39.9160', N'-8.6280', N'0.90', N'GR', N'GR-REC-007-0715', NULL, N'Recepcao no centro de distribuicao'),
    (N'MIR-FUN-2026-007', N'8', N'Armazenamento', N'2026-07-15T11:30:00', N'5608310505236', N'Centro de distribuicao, Pombal', N'39.9160', N'-8.6280', N'1.20', NULL, NULL, NULL, NULL),
    (N'MIR-FUN-2026-007', N'9', N'Expedicao', N'2026-07-16T04:30:00', N'5608310505236', N'Centro de distribuicao, Pombal', N'39.9160', N'-8.6280', N'1.10', N'GR', N'GR-LAC-MIR007-01', NULL, N'Para Loja Covilha Centro'),
-- ... (linhas 532 a 540 de sql/08_dados_csv_oficiais.sql)
INSERT INTO dbo.stg_vendas (codigo_lote, codigo_loja, data_hora, quantidade, preco_unitario) VALUES
    (N'MIR-FUN-2026-007', N'COV01', N'2026-07-16T14:17:00', N'304', N'2.49'),
    (N'MIR-FUN-2026-007', N'COV01', N'2026-07-17T12:05:00', N'168', N'2.49'),
    (N'MIR-FUN-2026-007', N'COI01', N'2026-07-16T18:18:00', N'234', N'2.49'),
    (N'MIR-FUN-2026-007', N'COI01', N'2026-07-17T12:06:00', N'145', N'2.49'),
    (N'MIR-FUN-2026-007', N'VIS01', N'2026-07-16T14:19:00', N'246', N'2.49'),
    (N'MIR-FUN-2026-007', N'VIS01', N'2026-07-17T11:19:00', N'138', N'2.49'),
    (N'CER-FUN-2026-012', N'LIS01', N'2026-06-12T13:05:00', N'157.0', N'7.99'),
    (N'CER-FUN-2026-012', N'LIS01', N'2026-06-13T12:32:00', N'71.1', N'7.99'),
-- ...
