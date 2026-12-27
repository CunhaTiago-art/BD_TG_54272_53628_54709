# Esquema Relacional Final (Normalizado até à 3FN)

Modelo relacional unificado em `snake_case`, 100% alinhado com `esquema_relacional_final.erdplus` (`diagramType: 2`), com `der_v3_final.erdplus` (`diagramType: 1`), com o enunciado (Versão 2, 2026-11-21) e com os 8 ficheiros CSV oficiais de `csv/`.

- **Notação:** **PK** chave primária (`INT IDENTITY(1,1)` em todas as 17 tabelas — `RNF01`); *FK* chave estrangeira → tabela referenciada; **UK** chave única simples; **UgroupN** chave única composta (representada nativamente no ERDPlus via `groupNumbers`, `numberOfGroups` e `uniqueGroups`).
- **Tipos de texto e codificação:** todo o texto usa `VARCHAR` / `CHAR` (com colação `Latin1_General_100_CI_AS_SC_UTF8` em SQL Server 2019+ para preservar caracteres UTF-8 dos CSV oficiais como `−` e `→` mantendo determinismo no `HASHBYTES('SHA2_256', ...)` sobre `VARCHAR`, Secção 7.1).

---

## 1. Relações (17 Tabelas de Domínio, 31 FKs, 9 UKs Compostas)

```text
categoria (id_categoria PK, nome UK)

produto (id_produto PK, codigo_ean UK, nome, id_categoria FK→categoria, descricao NULL,
         unidade, validade_dias, conservacao, temp_min, temp_max, perecivel)

empresa (id_empresa PK, gln UK, nome, id_fiscal, tipo_empresa, pais, morada, cidade)
         Ugroup1: UK uq_empresa_pais_fiscal (pais, id_fiscal)

loja (id_loja PK, id_empresa FK→empresa UK, codigo_loja UK, responsavel)

certificacao (id_certificacao PK, id_empresa FK→empresa, nome_certificacao, organismo,
              numero, data_emissao NULL, data_validade)
              Ugroup1: UK uq_certificacao_org_num (organismo, numero)

utilizador (id_utilizador PK, username UK, nome, password_hash, password_salt, iteracoes,
            perfil, id_empresa FK→empresa NULL, ativo, notificar_alertas_alta,
            data_criacao, ultimo_acesso NULL)

lote (id_lote PK, codigo_lote UK, id_produto FK→produto, id_empresa_produtor FK→empresa,
      data_producao, data_validade, quantidade_inicial, pais_origem, estado, data_registo,
      id_utilizador_registo FK→utilizador NULL)

historico_estado_lote (id_historico PK, id_lote FK→lote, estado_anterior NULL, estado_novo,
                       data_hora, id_utilizador FK→utilizador NULL, motivo NULL)

evento (id_evento PK, id_lote FK→lote, ordem_lote, tipo_evento, data_hora,
        id_empresa FK→empresa, id_utilizador FK→utilizador, localizacao, latitude NULL,
        longitude NULL, temperatura NULL, origem NULL, destino NULL,
        id_evento_corrigido FK→evento NULL, motivo_correcao NULL, observacoes NULL,
        data_registo)
        Ugroup1: UK uq_evento_lote_ordem (id_lote, ordem_lote)
        Ugroup2: UK uq_evento_id_lote    (id_evento, id_lote)      -- alvo FK composta de bloco
        Ugroup3: UK uq_evento_id_tipo    (id_evento, tipo_evento)  -- alvo FK composta de rececao_loja/venda

documento (id_documento PK, tipo_documento, referencia, data_emissao NULL,
           entidade_emissora NULL, hash_ficheiro NULL, nome_ficheiro NULL,
           id_utilizador FK→utilizador NULL, data_registo)
           Ugroup1: UK uq_documento_tipo_ref (tipo_documento, referencia)

evento_documento (id_evento_documento PK, id_evento FK→evento, id_documento FK→documento,
                  data_associacao)
                  Ugroup1: UK uq_evento_documento (id_evento, id_documento)

rececao_loja (id_rececao PK, id_evento UK, tipo_evento = 'Recepcao' [calculado persistido],
              id_loja FK→loja, quantidade NULL)
              FK composta (id_evento, tipo_evento) → evento (id_evento, tipo_evento)

venda (id_venda PK, id_evento UK, tipo_evento = 'Venda' [calculado persistido],
       id_loja FK→loja, quantidade, preco_unitario)
       FK composta (id_evento, tipo_evento) → evento (id_evento, tipo_evento)

bloco (id_bloco PK, id_evento UK, id_lote FK→lote, hash_anterior, hash_actual UK,
       valor_aleatorio, data_hora_registo)
       FK composta (id_evento, id_lote) → evento (id_evento, id_lote)
       Ugroup1: UK uq_bloco_lote_hash_ant (id_lote, hash_anterior)

alerta (id_alerta PK, id_lote FK→lote, id_evento FK→evento NULL, id_empresa FK→empresa NULL,
        id_loja FK→loja NULL, tipo_alerta, prioridade, nivel, motivo, data_hora_geracao,
        estado, id_utilizador_resolucao FK→utilizador NULL, data_hora_resolucao NULL,
        nota_resolucao NULL)

notificacao (id_notificacao PK, id_alerta FK→alerta, id_utilizador FK→utilizador,
             data_hora_envio, lida, data_hora_leitura NULL)
             Ugroup1: UK uq_notificacao_alerta_user (id_alerta, id_utilizador)

auditoria_validacao (id_validacao PK, id_utilizador FK→utilizador, login_bd, data_hora,
                     id_lote FK→lote, ambito, resultado, num_blocos,
                     id_bloco_falha NULL, detalhe NULL)
```

> **Nota sobre tabelas técnicas da implementação SQL Server:** na base de dados física existem ainda tabelas auxiliares de infraestrutura fora do modelo conceptual de domínio (`stg_*` para carga temporária de CSV, `erro_importacao` para relatório de erros e `segredo_sessao` para assinatura do `SESSION_CONTEXT`). Por não representarem entidades do domínio, não entram no DER nem no diagrama relacional de domínio.

---

## 2. Diagrama do Esquema Relacional (`esquema_relacional_final.erdplus`)

```mermaid
erDiagram
    categoria ||--o{ produto : "id_categoria"
    produto ||--o{ lote : "id_produto"
    empresa ||--o{ lote : "id_empresa_produtor"
    utilizador |o--o{ lote : "id_utilizador_registo"
    empresa ||--o| loja : "id_empresa"
    empresa ||--o{ certificacao : "id_empresa"
    empresa |o--o{ utilizador : "id_empresa"
    lote ||--o{ historico_estado_lote : "id_lote"
    utilizador |o--o{ historico_estado_lote : "id_utilizador"
    lote ||--o{ evento : "id_lote"
    empresa ||--o{ evento : "id_empresa"
    utilizador ||--o{ evento : "id_utilizador"
    evento |o--o{ evento : "id_evento_corrigido"
    utilizador |o--o{ documento : "id_utilizador"
    evento ||--o{ evento_documento : "id_evento"
    documento ||--o{ evento_documento : "id_documento"
    evento ||--o| rececao_loja : "id_evento, tipo_evento"
    loja ||--o{ rececao_loja : "id_loja"
    evento ||--o| venda : "id_evento, tipo_evento"
    loja ||--o{ venda : "id_loja"
    evento ||--|| bloco : "id_evento, id_lote"
    lote ||--o{ bloco : "id_lote"
    lote ||--o{ alerta : "id_lote"
    evento |o--o{ alerta : "id_evento"
    empresa |o--o{ alerta : "id_empresa"
    loja |o--o{ alerta : "id_loja"
    utilizador |o--o{ alerta : "id_utilizador_resolucao"
    alerta ||--o{ notificacao : "id_alerta"
    utilizador ||--o{ notificacao : "id_utilizador"
    lote ||--o{ auditoria_validacao : "id_lote"
    utilizador ||--o{ auditoria_validacao : "id_utilizador"

    categoria {
        INT id_categoria PK
        VARCHAR_40 nome UK
    }
    produto {
        INT id_produto PK
        CHAR_13 codigo_ean UK
        VARCHAR_120 nome
        INT id_categoria FK
        VARCHAR_300 descricao
        VARCHAR_10 unidade
        SMALLINT validade_dias
        VARCHAR_200 conservacao
        DECIMAL_5_2 temp_min
        DECIMAL_5_2 temp_max
        BIT perecivel
    }
    empresa {
        INT id_empresa PK
        CHAR_13 gln UK
        VARCHAR_120 nome
        VARCHAR_25 id_fiscal "Ugroup1"
        VARCHAR_20 tipo_empresa
        CHAR_2 pais "Ugroup1"
        VARCHAR_200 morada
        VARCHAR_80 cidade
    }
    loja {
        INT id_loja PK
        INT id_empresa FK,UK
        VARCHAR_10 codigo_loja UK
        VARCHAR_100 responsavel
    }
    certificacao {
        INT id_certificacao PK
        INT id_empresa FK
        VARCHAR_50 nome_certificacao
        VARCHAR_100 organismo "Ugroup1"
        VARCHAR_50 numero "Ugroup1"
        DATE data_emissao
        DATE data_validade
    }
    utilizador {
        INT id_utilizador PK
        VARCHAR_40 username UK
        VARCHAR_100 nome
        CHAR_64 password_hash
        CHAR_32 password_salt
        INT iteracoes
        VARCHAR_20 perfil
        INT id_empresa FK
        BIT ativo
        BIT notificar_alertas_alta
        DATETIME2_0 data_criacao
        DATETIME2_0 ultimo_acesso
    }
    lote {
        INT id_lote PK
        VARCHAR_30 codigo_lote UK
        INT id_produto FK
        INT id_empresa_produtor FK
        DATE data_producao
        DATE data_validade
        DECIMAL_12_3 quantidade_inicial
        CHAR_2 pais_origem
        VARCHAR_15 estado
        DATETIME2_0 data_registo
        INT id_utilizador_registo FK
    }
    historico_estado_lote {
        INT id_historico PK
        INT id_lote FK
        VARCHAR_15 estado_anterior
        VARCHAR_15 estado_novo
        DATETIME2_0 data_hora
        INT id_utilizador FK
        VARCHAR_200 motivo
    }
    evento {
        INT id_evento PK "Ugroup2,Ugroup3"
        INT id_lote FK "Ugroup1,Ugroup2"
        INT ordem_lote "Ugroup1"
        VARCHAR_20 tipo_evento "Ugroup3"
        DATETIME2_0 data_hora
        INT id_empresa FK
        INT id_utilizador FK
        VARCHAR_200 localizacao
        DECIMAL_9_6 latitude
        DECIMAL_9_6 longitude
        DECIMAL_6_2 temperatura
        VARCHAR_150 origem
        VARCHAR_150 destino
        INT id_evento_corrigido FK
        VARCHAR_300 motivo_correcao
        VARCHAR_300 observacoes
        DATETIME2_3 data_registo
    }
    documento {
        INT id_documento PK
        VARCHAR_30 tipo_documento "Ugroup1"
        VARCHAR_80 referencia "Ugroup1"
        DATE data_emissao
        VARCHAR_120 entidade_emissora
        CHAR_64 hash_ficheiro
        VARCHAR_200 nome_ficheiro
        INT id_utilizador FK
        DATETIME2_0 data_registo
    }
    evento_documento {
        INT id_evento_documento PK
        INT id_evento FK "Ugroup1"
        INT id_documento FK "Ugroup1"
        DATETIME2_0 data_associacao
    }
    rececao_loja {
        INT id_rececao PK
        INT id_evento FK,UK
        VARCHAR_20 tipo_evento FK "calculado = Recepcao"
        INT id_loja FK
        DECIMAL_12_3 quantidade
    }
    venda {
        INT id_venda PK
        INT id_evento FK,UK
        VARCHAR_20 tipo_evento FK "calculado = Venda"
        INT id_loja FK
        DECIMAL_12_3 quantidade
        DECIMAL_10_2 preco_unitario
    }
    bloco {
        INT id_bloco PK
        INT id_evento FK,UK
        INT id_lote FK "redundante, Ugroup1"
        CHAR_64 hash_anterior "Ugroup1"
        CHAR_64 hash_actual UK
        BIGINT valor_aleatorio
        DATETIME2_3 data_hora_registo
    }
    alerta {
        INT id_alerta PK
        INT id_lote FK
        INT id_evento FK
        INT id_empresa FK
        INT id_loja FK
        VARCHAR_30 tipo_alerta
        VARCHAR_10 prioridade
        TINYINT nivel
        VARCHAR_400 motivo
        DATETIME2_0 data_hora_geracao
        VARCHAR_15 estado
        INT id_utilizador_resolucao FK
        DATETIME2_0 data_hora_resolucao
        VARCHAR_300 nota_resolucao
    }
    notificacao {
        INT id_notificacao PK
        INT id_alerta FK "Ugroup1"
        INT id_utilizador FK "Ugroup1"
        DATETIME2_0 data_hora_envio
        BIT lida
        DATETIME2_0 data_hora_leitura
    }
    auditoria_validacao {
        INT id_validacao PK
        INT id_utilizador FK
        VARCHAR_128 login_bd
        DATETIME2_3 data_hora
        INT id_lote FK
        VARCHAR_10 ambito
        VARCHAR_25 resultado
        INT num_blocos
        INT id_bloco_falha
        VARCHAR_400 detalhe
    }
```

---

## 3. Chaves Únicas Compostas (`numberOfGroups` / `uniqueGroups` / `groupNumbers`)

Todas as **9 chaves únicas compostas** abaixo estão explicitamente codificadas em `esquema_relacional_final.erdplus` (no campo `groupNumbers` de cada coluna, em `numberOfGroups` e em `uniqueGroups` de cada nó `Table`):

| # | Tabela | Restrição | Grupo ERDPlus | Colunas | Finalidade |
|---:|---|---|---|---|---|
| 1 | `empresa` | `uq_empresa_pais_fiscal` | `Ugroup1` | `(pais, id_fiscal)` | Unicidade do identificador fiscal dentro de cada país (NIPC, NIF/CIF, CNPJ, org.nr) |
| 2 | `certificacao` | `uq_certificacao_org_num` | `Ugroup1` | `(organismo, numero)` | Unicidade do número do certificado por organismo emissor |
| 3 | `evento` | `uq_evento_lote_ordem` | `Ugroup1` | `(id_lote, ordem_lote)` | Unicidade da ordem sequencial de cada lote (suporte a `ordem` e `ordem_corrigida` dos CSV) |
| 4 | `evento` | `uq_evento_id_lote` | `Ugroup2` | `(id_evento, id_lote)` | Alvo da **FK composta** `bloco(id_evento, id_lote)` |
| 5 | `evento` | `uq_evento_id_tipo` | `Ugroup3` | `(id_evento, tipo_evento)` | Alvo das **FKs compostas** `rececao_loja(id_evento, tipo_evento)` e `venda(id_evento, tipo_evento)` |
| 6 | `documento` | `uq_documento_tipo_ref` | `Ugroup1` | `(tipo_documento, referencia)` | Evita duplicação de documentos partilhados (58 refs partilhadas em `csv/eventos.csv`) |
| 7 | `evento_documento` | `uq_evento_documento` | `Ugroup1` | `(id_evento, id_documento)` | Evita associar o mesmo documento duas vezes ao mesmo evento (N:M) |
| 8 | `bloco` | `uq_bloco_lote_hash_ant` | `Ugroup1` | `(id_lote, hash_anterior)` | Impede bifurcação da cadeia (dois eventos simultâneos ligados ao mesmo bloco anterior) |
| 9 | `notificacao` | `uq_notificacao_alerta_user` | `Ugroup1` | `(id_alerta, id_utilizador)` | Impede duplicar a notificação do mesmo alerta para o mesmo utilizador |

---

## 4. Restrições de Domínio (`CHECK`, `UNIQUE`, `NOT NULL`) Alinhadas com `csv/`

| Tabela | Restrições principais (usando `COLLATE Latin1_General_BIN2` nos `LIKE` de códigos/hex) |
|---|---|
| `categoria` | `nome NOT NULL UNIQUE` (7 categorias oficiais: `Carne`, `Charcutaria`, `Fruta`, `Hortícolas`, `Lacticínios`, `Mercearia`, `Peixe`) |
| `produto` | `codigo_ean` 13 dígitos + dígito de controlo GS1 válido (`fn_gs1_valido`); `unidade IN ('emb','kg','un')`; `validade_dias BETWEEN 1 AND 3650`; `temp_min <= temp_max`, entre `-40` e `40` °C; `perecivel` derivado (`1` se `validade_dias <= 30`) |
| `empresa` | `gln` 13 dígitos + dígito GS1 válido; `pais` 2 letras maiúsculas (`[A-Z][A-Z]`); `id_fiscal` compatível com NIPC PT (9 dígitos + dígito de controlo), CNPJ BR (`[0-9./-]`), NIF/org.nr internacionais (`LEN >= 5`); `tipo_empresa IN ('Produtor','Transformador','Transportadora','Distribuidor','Loja')`; `cidade NOT NULL` |
| `loja` | `codigo_loja` compatível com `LIS01..AVE01` (`LIKE '[A-Z][A-Z][A-Z][0-9][0-9]'`); `id_empresa UNIQUE` (1:1 com empresa de tipo `Loja`) |
| `certificacao` | `nome_certificacao VARCHAR(50)` (sem lista fechada — aceita as 14 designações oficiais); `data_emissao NULL`; `data_emissao IS NULL OR data_validade > data_emissao` |
| `utilizador` | `perfil IN ('Administrador','Operador','GestorLoja','Consumidor')`; `password_hash` 64 hex maiúsculos; `password_salt` 32 hex maiúsculos; `iteracoes >= 100000`; `Operador`/`GestorLoja` ⇒ `id_empresa IS NOT NULL`, `Administrador`/`Consumidor` ⇒ `id_empresa IS NULL` |
| `lote` | `data_validade >= data_producao`; `quantidade_inicial > 0`; `pais_origem` 2 letras maiúsculas; `estado IN ('Disponivel','Esgotado','Recolhido')` |
| `historico_estado_lote` | `estado_novo IN ('Disponivel','Esgotado','Recolhido')`; `estado_anterior IS NULL OR estado_anterior <> estado_novo` |
| `evento` | `ordem_lote >= 1`; `tipo_evento IN ('Captura','Producao','Transformacao','Transporte','Recepcao','Armazenamento','Embalamento','Expedicao','Venda','Recolha','Correcao')`; `latitude BETWEEN -90 AND 90`, `longitude BETWEEN -180 AND 180`, ambas preenchidas ou ambas `NULL`; `temperatura BETWEEN -60 AND 60`; `tipo_evento = 'Correcao'` ⇔ `id_evento_corrigido IS NOT NULL AND motivo_correcao IS NOT NULL`; `id_evento_corrigido <> id_evento`; `origem`/`destino` permitidos apenas em `Transporte` (opcionais para suportar leituras intermédias em `csv/eventos.csv`) |
| `documento` | `tipo_documento IN ('ANL','AWB','BL','CC','CERT','CF','CMR','CS','DAU','DSCE','FT','GCA','GR','NF','RASFF','Outro')`; `hash_ficheiro IS NULL OR` 64 hex maiúsculos |
| `rececao_loja` | `tipo_evento = 'Recepcao'` (calculado persistido); `quantidade IS NULL OR quantidade > 0` |
| `venda` | `tipo_evento = 'Venda'` (calculado persistido); `quantidade > 0`; `preco_unitario > 0` |
| `bloco` | `hash_anterior` e `hash_actual` com 64 hex maiúsculos e `hash_anterior <> hash_actual`; `valor_aleatorio >= 0`; imutabilidade por triggers `INSTEAD OF UPDATE, DELETE` |
| `alerta` | `tipo_alerta IN ('QuebraFrio','Atraso','Validade','Recolha','VendaLoteRecolhido','FornecedorAlertas','TransitoLongo','CadeiaComprometida','EncadeamentoQuebrado')`; `prioridade IN ('Alta','Media','Baixa')`; `nivel BETWEEN 1 AND 4`; `estado = 'Resolvido'` ⇔ `id_utilizador_resolucao IS NOT NULL AND data_hora_resolucao IS NOT NULL` |
| `notificacao` | `lida = 0` ⇒ `data_hora_leitura IS NULL`; `lida = 1` ⇒ `data_hora_leitura IS NOT NULL` |
| `auditoria_validacao` | `ambito IN ('Lote','Todos')`; `resultado IN ('Valida','EncadeamentoQuebrado','CadeiaComprometida','EventoNaoSelado','SemBlocos')`; `num_blocos >= 0`; `resultado = 'Valida'` ⇒ `id_bloco_falha IS NULL` |

---

## 5. Normalização (1FN → 2FN → 3FN) e Desnormalizações Justificadas

### 5.1 Verificação das Formas Normais
- **1FN (Atomicidade):** todos os atributos são atómicos. Coordenadas separadas em `latitude`/`longitude`; grupos repetidos (certificações, eventos, documentos, vendas, notificações, mudanças de estado) extraídos para tabelas próprias.
- **2FN (Ausência de dependências parciais):** todas as 17 tabelas possuem chave primária simples (`INT IDENTITY(1,1)`), eliminando dependências parciais; todas as chaves naturais simples e compostas estão protegidas por restrições `UNIQUE`.
- **3FN (Ausência de dependências transitivas):**
  - `categoria` separada de `produto` (`id_produto → id_categoria → nome`);
  - `cidade` reside apenas em `empresa` (evitando duplicação em `loja`), enquanto `codigo_loja` e `responsavel` residem apenas em `loja` (evitando nulos nas restantes 23 empresas);
  - `documento` e `evento_documento` (N:M) evitam repetir metadados e *hash* de ficheiro nos 58 documentos partilhados por múltiplos eventos;
  - `unidade`, `validade_dias`, `temp_min` e `temp_max` ficam em `produto`, não repetidos em `lote` nem em `evento`;
  - existências disponíveis não são armazenadas — são calculadas dinamicamente a partir das receções/lote e vendas;
  - `prioridade` e `nivel` em `alerta` representam factos históricos dependentes das medições no instante do disparo, não apenas de `tipo_alerta`.

### 5.2 Desnormalizações Intencionais e Justificadas (Secção 3 do Relatório)
1. **`bloco.id_lote` (exigida pelo enunciado, Secção 6):** é derivável de `bloco.id_evento → evento.id_lote`. Justifica-se porque:
   - a cadeia é mantida e validada **por lote**, permitindo obter o último bloco e percorrer a cadeia via índice `(id_lote, id_bloco)` sem *join* prévio;
   - viabiliza a restrição declarativa `UNIQUE (id_lote, hash_anterior)`, impedindo bifurcações concorrentes no mesmo lote;
   - a consistência fica garantida declarativamente pela **FK composta** `(id_evento, id_lote) → evento(id_evento, id_lote)` e pela imutabilidade de `bloco`/`evento`.
2. **`rececao_loja.tipo_evento` e `venda.tipo_evento`:** colunas calculadas constantes (`'Recepcao'` e `'Venda'`) que permitem às FKs compostas garantir declarativamente que uma receção ou venda referencia exclusivamente um evento do tipo correspondente.
3. **`rececao_loja.id_loja` e `venda.id_loja`:** deriváveis de `evento.id_empresa → loja.id_empresa`. Mantêm-se para indexação direta de existências e estatísticas por loja (`v_produtos_por_loja`, App B) sem múltiplos *joins*, sendo validadas pelos procedimentos/triggers de inserção.
4. **`lote.estado`:** parcialmente derivável de eventos (`Recolha`) e soma de vendas (`Esgotado`). Mantém-se em `lote` pelo elevado volume de consultas operacionais (validação de vendas, alertas, vistas), preservando o histórico temporal integral em `historico_estado_lote`.
5. **`produto.perecivel`:** derivável de `validade_dias <= 30` na carga oficial; guardado em `produto` para simplificar e acelerar o trigger de alertas de atraso (`> 24 h`) e permitir exceções explícitas por produto.

---

## 6. Validação e Regeneração dos Ficheiros `.erdplus`

Os quatro ficheiros ERDPlus em `Diagramas/` são gerados e validados automaticamente por `Diagramas/gerar_erdplus.py`:
- Verificação de integridade JSON (*round-trip*), ausência de FKs nas entidades conceptuais, correspondência entre `numberOfGroups`, `uniqueGroups` e `groupNumbers` em todas as tabelas, correspondência de todos os `targetHandle` das FKs e garantia matemática de **zero sobreposições de caixas** em todos os diagramas.
- Para abrir no ERDPlus: aceder a [erdplus.com](https://erdplus.com) → **Import** → selecionar qualquer um dos 4 ficheiros `.erdplus` (`der_v1_nucleo.erdplus`, `der_v2_bookledger_alertas.erdplus`, `der_v3_final.erdplus` ou `esquema_relacional_final.erdplus`).
