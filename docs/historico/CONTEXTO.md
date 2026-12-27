# Contexto do Projeto — Sistema de Rastreabilidade de Produtos numa Rede de Supermercados (BookLedger)

> **Finalidade deste documento:** Documento de contexto partilhado e auto-contido, concebido para orientar:
> 1. **O grupo de trabalho** (guia de requisitos, arquitetura, correções, testes, relatório e prazos);
> 2. **Antigravity** (referência canónica local para desenvolvimento, SQL, Python e validação);
> 3. **Google Gemini** (pode ser colado ou anexado diretamente numa conversa/Gem como base de conhecimento completa — não contém caminhos pessoais nem credenciais de produção).
>
> **Estrutura do documento (separada em 3 partes):**
> - **PARTE I — Especificação Oficial (`enunciado.pdf` + `csv/`):** requisitos canónicos e imutáveis do enunciado + esquema real dos 8 CSV oficiais do Moodle.
> - **PARTE II — Auditoria do Estado Atual do Workspace e Problemas a Corrigir:** diagnóstico vivo da pasta atual (`Res/`, `csv/`), bugs identificados por severidade, ficheiros a eliminar e ordem recomendada de correção.
> - **PARTE III — Modelo Unificado Definitivo e Progresso Concluído (`Diagramas/`):** especificação fechada do DER Conceptual (v1→v3) e do Esquema Relacional Final (17 tabelas `snake_case`, 31 FKs, 9 UKs compostas) que serve de contrato obrigatório para as fases seguintes (`Res/sql/`, `Res/loader/`, `Res/app_*`, `Res/tests/`).

---

## 0. Instruções para Assistentes de IA (Antigravity & Google Gemini)

Ao ajudar neste trabalho, respeita sempre estas diretrizes:
- **Distingue Parte I, Parte II e Parte III:** a **Parte I** define os requisitos imutáveis do enunciado; a **Parte II** lista o que ainda está mal em `Res/` e falta corrigir; a **Parte III** fixa o **modelo de dados definitivo já concluído em `Diagramas/`** (usar exatamente esses nomes de tabelas, colunas, FKs e UKs ao reescrever SQL, Python e testes).
- **Stack obrigatória:** Microsoft SQL Server (T-SQL), Python 3 com `Tkinter`, `pyodbc` (sempre consultas parametrizadas) e `matplotlib` (gráfico de evolução de quebras de cadeia de frio). Modelação em **ERDPlus** e relatório preferencialmente em **LaTeX** (modelo do DI-UBI).
- **Língua:** Português Europeu (PT-PT), alinhado com a terminologia do enunciado.
- **Regras técnicas inegociáveis:**
  - **Imutabilidade do BookLedger:** nunca permitir `UPDATE` ou `DELETE` em blocos (nem em eventos selados); correções fazem-se apenas inserindo um novo evento `Correcao` e novo bloco no fim da cadeia do lote.
  - **Determinismo do SHA-256 no SQL Server:** `VARCHAR` e `NVARCHAR` produzem *hashes* diferentes no `HASHBYTES('SHA2_256', ...)`. O tipo de dados, o formato de data/hora, as casas decimais da temperatura e a representação de `NULL` têm de ser **100% idênticos** ao selar e ao validar.
  - **Atomicidade e concorrência:** evento + bloco são gravados numa única transação; dois eventos simultâneos do mesmo lote não podem apontar para o mesmo `hash_anterior`.
  - **Segurança:** palavras-passe nunca em claro (apenas *hash*); privilégios mínimos por perfil via `GRANT`/`REVOKE` no SQL Server; consultas parametrizadas em `pyodbc`.
  - **Arquitetura Python:** separação clara entre **interface (UI)**, **lógica de negócio** e **acesso a dados** (`RNF07`).
  - **Decisões em aberto:** sempre que o enunciado não especificar um detalhe, propor uma opção fundamentada e assinalá-la para ser **justificada no relatório**.
- **Privacidade e integridade académica (UBI):** nunca incluir dados pessoais reais (nomes completos, emails pessoais, NIFs reais, palavras-passe de produção) nos *prompts*. Todo o código/SQL produzido deve ser compreendido e explicável por cada aluno na defesa (onde não há apoio de IA), e o uso de IA tem de constar na declaração obrigatória do relatório.

---

# PARTE I — ESPECIFICAÇÃO OFICIAL DO TRABALHO (`enunciado.pdf` + `csv/`)

> Esta parte contém exclusivamente os requisitos oficiais do trabalho (Versão 2 do enunciado, 2026-11-21) e a estrutura verificada dos 8 ficheiros CSV oficiais do Moodle em `csv/`.

---

## 1. Identificação do Trabalho

| Campo | Detalhe |
|---|---|
| **Instituição** | Universidade da Beira Interior (UBI) — Faculdade de Engenharia (FE) — Departamento de Informática (DI) |
| **Curso / UC** | Licenciatura em Engenharia Informática — Bases de Dados (2026/2027) |
| **Docentes** | João Muranho (`jmuranho@ubi.pt`, turno TP1) \| Rui Cardoso (`rcardoso@ubi.pt`, turnos TP2 a TP6) |
| **Título** | Sistema de rastreabilidade dos produtos vendidos numa rede de supermercados |
| **Versão do enunciado** | Versão 2 (2026-11-21) |
| **Constituição do grupo** | 3 elementos |
| **Data de entrega** | Domingo, **3 de janeiro de 2027**, até às **23h59**, no Moodle *(a confirmar)* |
| **Data de defesa** | **4 a 8 de janeiro de 2027** (1.ª semana de aulas de janeiro; sessão de 15–20 min por grupo; avaliação individual) *(a confirmar)* |

---

## 2. Contexto, Objectivos e Caso de Estudo

### 2.1 Problema e Solução
No setor alimentar, os produtos passam por várias empresas, países e operações logísticas, podendo a informação ser alterada, omitida ou falsificada entre etapas. O sistema a desenvolver permite identificar sem ambiguidade cada **lote** de produto e reconstituir todo o seu percurso desde a origem até à venda em loja, selando cada registo num livro-razão inspirado em *blockchain* — o **BookLedger** — que torna os registos inalteráveis e auditáveis.

O sistema destina-se aos **serviços de gestão da rede de supermercados**, aos **fornecedores** e aos **consumidores**.

### 2.2 Objectivos (Secção 2 do Enunciado)
1. Ter como núcleo o **produto** (código EAN) e o **lote** (código de lote único — unidade rastreada);
2. Registar as características do produto (categoria, descrição, unidade, prazo de validade e condições de conservação);
3. Registar a evolução temporal da cadeia: cada lote tem vários eventos, cada um identificado de forma única, com data/hora, entidade responsável, localização, temperatura e documentos;
4. Representar o contexto: entidades (produtor, transformador, transportadora, distribuidor, loja), utilizadores, documentos e certificações;
5. Gerar alertas automaticamente segundo critérios definidos (quebra da cadeia de frio, atraso, validade, recolha);
6. Garantir, através do **BookLedger**, que cada evento fica selado e é verificável;
7. Implementar em **Microsoft SQL Server**, com aplicações cliente em **Python (Tkinter)**, a partir de um modelo conceptual (**DER**) e de um modelo relacional normalizado até à **3FN**.

### 2.3 Caso de Estudo — Bacalhau da Noruega (Tabela 1)
O modelo deve suportar estas 7 etapas e ser **genérico** (aplicável também a carne, fruta, lacticínios, mercearia, etc.):

| # | Etapa | Exemplo (bacalhau) |
|---|---|---|
| 1 | Captura / produção | Pesca em águas norueguesas: embarcação, data, localização, método de pesca, quota. |
| 2 | Primeira transformação | Evisceração e congelação inicial: operador, condições de conservação. |
| 3 | Transporte internacional | Transportadora, temperatura controlada, documentos aduaneiros. |
| 4 | Transformação secundária | Salga, secagem ou demolha em Portugal. |
| 5 | Embalamento e rotulagem | Código de lote, validade e informação nutricional. |
| 6 | Distribuição | Centro de distribuição, armazenamento, expedição para as lojas. |
| 7 | Comercialização | Prateleira de uma loja concreta, venda ao consumidor. |

---

## 3. Domínio e Regras de Negócio (Base para DER e Modelo Relacional)

Extraído da Secção 4 do enunciado. O grupo deve deduzir o modelo de dados desta descrição e **justificar no relatório todas as decisões tomadas em situações não especificadas**.

1. **Produto**
   - Identificado pelo **código EAN**.
   - Atributos: nome, categoria (ex.: peixe, carne, fruta, lacticínios, mercearia), descrição, unidade de venda (`quilograma`, `unidade` ou `embalagem`), prazo de validade habitual, condições de conservação (incluindo **temperatura mínima** e **temperatura máxima** admissíveis).
   - Relação: 1 produto origina muitos lotes (`1:N`).

2. **Lote**
   - Unidade rastreada na cadeia (ex.: `BAC-NOR-2026-001`).
   - Atributos: código de lote único, produto associado, data de produção, data de validade, quantidade, país de origem e situação/estado que evolui no tempo (`disponível`, `esgotado` ou `recolhido do mercado`).
   - *Nota temporal (Tarefa 3):* não perder o histórico das mudanças de estado dos lotes, eventos e alertas.

3. **Empresa / Entidade**
   - Tipos: `produtor`, `transformador`, `transportadora`, `distribuidor` e `loja` da rede.
   - Identificada pelo **GLN** (código internacional GS1 para empresas e locais da cadeia de fornecimento).
   - Atributos: nome, identificador fiscal (em Portugal, NIPC), país, morada (e cidade).

4. **Certificação**
   - Uma empresa pode ter várias certificações (ex.: `MSC`, `IFS`, `GLOBALG.A.P.`, `DOP`, `IGP`).
   - Atributos de cada certificação: nome/tipo da certificação, organismo emissor, número e data de validade.

5. **Loja da Rede**
   - Além dos dados enquanto entidade/empresa (GLN, etc.), regista-se ainda: **código interno** (ex.: `LIS01`), **cidade** e **nome do responsável**.

6. **Utilizador**
   - Autenticação por **nome de utilizador único** e **palavra-passe** (nunca guardada em claro; apenas *hash*).
   - 4 perfis possíveis: `administrador`, `operador de um fornecedor`, `gestor de loja`, `consumidor`.
   - Vínculo organizacional:
     - **Operadores** e **gestores de loja** atuam em nome de uma empresa ou de uma loja;
     - **Administradores** e **consumidores** não estão associados a nenhuma empresa/loja.
   - Preferência de notificação: cada utilizador pode **ativar ou desativar notificações de novos alertas de prioridade alta**.

7. **Acontecimento / Evento**
   - Tipos: captura ou produção, transformação, transporte, receção num armazém/loja, armazenamento, embalamento, expedição, venda, recolha e correção (`Correcao`).
   - Atributos: data e hora, local (descrição e coordenadas — latitude/longitude), temperatura medida (quando aplicável), empresa responsável e utilizador que o registou.
   - **Nos transportes:** regista-se também a **origem** e o **destino**.
   - Cada lote tem vários acontecimentos ordenados no tempo.
   - **Imutabilidade e Correções:** nenhum registo pode ser alterado ou apagado. Um erro corrige-se criando um novo acontecimento de correção (`Correcao`) que identifica o registo errado e indica o motivo; ambos permanecem visíveis.

8. **Documento**
   - Muitos eventos são acompanhados de documentos (guias de transporte, declarações aduaneiras, certificados sanitários, análises laboratoriais, faturas, etc.).
   - Atributos: tipo, referência, data de emissão, entidade emissora e **hash do ficheiro** (comprova que o documento não foi alterado).

9. **BookLedger e Auditoria de Validações**
   - Cada evento é selado num bloco do BookLedger (Secção 5 abaixo).
   - Utilizadores autorizados podem pedir a validação da cadeia de um lote ou de todos os lotes.
   - Cada validação fica registada (auditoria): utilizador que pediu, data e hora, lote (ou indicação global), resultado e, em caso de falha, o **ponto onde falhou**.

10. **Venda (nas Lojas)**
    - Cada lote pode ser vendido em várias transações e em várias lojas até se esgotar.
    - Atributos: lote, loja, data e hora, quantidade, preço unitário.
    - **Regras obrigatórias:**
      - Proibido vender um lote **recolhido**;
      - Proibido vender uma quantidade **superior à existente/disponível**.

11. **Alerta**
    - Gerado automaticamente quando é detetada uma anomalia (quebra de cadeia de frio, atraso, validade próxima do fim, recolha, cadeia comprometida).
    - Atributos: lote associado, data e hora de geração, prioridade (`Alta`, `Média`, `Baixa`), nível de gravidade (`1` a `4`), motivo, situação/estado; quando resolvido, regista-se **por quem** e **quando**.

---

## 4. Requisitos Funcionais e Não Funcionais (Secção 5)

### 4.1 Requisitos Funcionais (Tabela 2)

| ID | Requisito | Descrição | Onde |
|---|---|---|---|
| **RF01** | Carregamento de dados | Carregar os dados de referência (produtos, empresas, certificações, lojas e lotes) a partir dos ficheiros CSV, validando-os. | Carregamento |
| **RF02** | Lotes | Criar lotes e consultar os lotes da empresa. | App A |
| **RF03** | Registo de eventos | Registar eventos, sem os alterar nem apagar; cada evento gera um bloco selado no BookLedger. | App A, B |
| **RF04** | Correcções e documentos | Registar correcções por um novo evento e associar documentos aos eventos. | App A |
| **RF05** | Importação de eventos | Importar eventos a partir de um ficheiro CSV, com pré-visualização, validação e relatório de erros. | App A |
| **RF06** | Vendas e existências | Registar recepções e vendas, consultar a quantidade disponível de cada lote e recusar a venda de lotes recolhidos. | App B |
| **RF07** | Alertas automáticos | Gerar alertas automaticamente, segundo os critérios da secção 11. | Base de dados |
| **RF08** | Gestão de alertas | Consultar os alertas, filtrar por prioridade e nível, resolver e activar ou desactivar notificações. | App A, B |
| **RF09** | Rastreabilidade | Pesquisar um lote pelo código ou pelo EAN e apresentar a linha cronológica da cadeia, a origem, as empresas e as certificações. | App C |
| **RF10** | Validação da cadeia | Validar, a pedido, a cadeia de um lote ou de todos os lotes e registar o resultado na auditoria (secção 7). | App C |
| **RF11** | Estatísticas | Apresentar as estatísticas da loja e as estatísticas globais (secção 12). | App B, C |
| **RF12** | Utilizadores | Gerir os utilizadores e os respectivos perfis. | App C |

### 4.2 Requisitos Não Funcionais (Tabela 3)

| ID | Requisito | Como se verifica |
|---|---|---|
| **RNF01** | Integridade dos dados | Modelo na 3FN; chaves primárias com `IDENTITY(1,1)` sempre que possível e chaves estrangeiras; restrições `UNIQUE`, `CHECK` e `NOT NULL` conforme o domínio de cada atributo. |
| **RNF02** | Imutabilidade do BookLedger | Os blocos não podem ser alterados nem apagados; um erro corrige-se apenas por um novo bloco; a validação detecta qualquer alteração. |
| **RNF03** | Segurança | Palavras-passe guardadas apenas como *hash*; consultas parametrizadas; utilizadores e funções (*roles*) da BD com privilégios mínimos de cada perfil (secção 9). |
| **RNF04** | Atomicidade | Um evento e o respectivo bloco registam-se numa única transacção; em caso de erro, nada fica registado. |
| **RNF05** | Desempenho | Índices justificados pelas consultas mais frequentes. |
| **RNF06** | Reprodutibilidade | Os scripts criam e povoam a BD sem erros a partir de uma base vazia, com **pelo menos 10 registos** em cada tabela que não tenha dados nos ficheiros CSV. |
| **RNF07** | Organização do código | Separação entre interface, lógica e acesso a dados nas aplicações; tratamento de erros com mensagens claras para o utilizador. |

---

## 5. BookLedger: Selagem, Hash e Validação (Secções 6 e 7)

### 5.1 Estrutura do Bloco e Encadeamento por Lote
- **Correspondência:** 1 bloco ↔ 1 evento.
- **Atributos do bloco:** identificador do bloco, evento (`id_evento`), lote (`id_lote`), `hash_anterior`, `hash_actual`, `valor_aleatorio` (*nonce*) e data/hora de registo.
- **Desnormalização obrigatória a justificar:** guardar `id_lote` no bloco é redundante porque deriva do evento; **deve ser explicitamente justificada no relatório** (desempenho de encadeamento/validação por lote e integridade da cadeia).
- **Cadeia por lote:**
  - **1.º bloco do lote (*genesis block*):** `hash_anterior = '0000000000000000000000000000000000000000000000000000000000000000'` (**64 zeros**).
  - **Blocos seguintes:** `hash_anterior` = `hash_actual` do bloco anterior do mesmo lote.
- **Nonce (`valor_aleatorio`):** número gerado no momento do registo e guardado no bloco, para tornar o *hash* único/imprevisível mesmo para eventos com dados idênticos. **Não existe prova de trabalho (PoW).**

### 5.2 Fórmula do Hash (SHA-256)
```text
hash_actual = SHA-256( id_lote | id_evento | tipo_evento | id_entidade | localizacao | data_hora | temperatura | hash_anterior | valor_aleatorio )
```

### 5.3 Cálculo no SQL Server (Secção 7.1)
```sql
SELECT HASHBYTES('SHA2_256', 'Bacalhau da Noruega') AS hash_binario,
       CONVERT(CHAR(64), HASHBYTES('SHA2_256', 'Bacalhau da Noruega'), 2) AS hash_hex;
GO
-- Resultado esperado: B4FFF2AF574E0C2C6D710084A9DCB1B9A50044134FD298FC0506C8DD06D9D69A
```
> **Atenção crítica:** um texto `NVARCHAR` (prefixo `N'...'`) e o mesmo texto em `VARCHAR` produzem *hashes* **diferentes** (codificação de bytes distinta). Usar **uma única função SQL (UDF)** de cálculo do *hash*, invocada tanto na selagem como na validação, com formatação determinística fixa (ex.: `CONVERT(VARCHAR(23), data_hora, 126)`, formato numérico fixo para temperatura, placeholder fixo para `NULL` como `'NULL'` ou `''`, e tipo único `VARCHAR(MAX)` ou `NVARCHAR(MAX)` consistente).

### 5.4 Concorrência, Atomicidade e Correções
- Evento e bloco são inseridos **numa única transação** (rollback total em caso de erro).
- **Concorrência no mesmo lote:** dois eventos simultâneos do mesmo lote **não podem** ficar ligados ao mesmo bloco anterior (aplicar bloqueio/serialização por lote na *stored procedure*, ex.: `WITH (UPDLOCK, HOLDLOCK)` ou `sp_getapplock`).
- **Correções:** nunca alterar/apagar blocos; criar novo evento com `tipo_evento = 'Correcao'`, gerando novo bloco no fim da cadeia do lote.

### 5.5 Algoritmo de Validação da Cadeia (Secção 7)
Parte-se do valor inicial esperado (`64 zeros`) e percorrem-se os blocos do lote por ordem:
1. Se `B.hash_anterior <> hash_esperado` → **encadeamento quebrado no bloco B** *(bloco apagado, inserido ou reordenado)*;
2. Recalcular `hash_recalculado` a partir dos dados atuais do evento + `B.hash_anterior` + `B.valor_aleatorio`. Se `hash_recalculado <> B.hash_actual` → **cadeia comprometida no bloco B** *(dados do evento alterados)*;
3. Caso contrário → atualizar `hash_esperado = B.hash_actual` e passar ao bloco seguinte.

Se todos os blocos passarem sem erro → **cadeia válida**. A validação global repete este algoritmo para todos os lotes e regista a auditoria.

---

## 6. Requisitos de Implementação em Microsoft SQL Server (Secção 8)

O trabalho em SQL Server deve incluir:
1. **DDL completo:** criação da BD, tabelas e restrições (`PK` com `IDENTITY(1,1)` sempre que possível, `FK`, `UNIQUE`, `CHECK`, `NOT NULL`).
2. **Stored Procedures:**
   - Registar evento com selagem atómica de bloco no BookLedger (e tratamento de concorrência por lote);
   - Registar venda (validando lote não recolhido e existência/stock disponível);
   - Gerar alertas;
   - Validar cadeia de um lote (com registo em auditoria);
   - Validar cadeias de todos os lotes (com registo em auditoria);
   - Importar ficheiros CSV.
3. **Funções definidas pelo utilizador (UDF):**
   - Calcular o *hash* de um bloco (determinística, usada na selagem e na validação);
   - Classificar alertas (prioridade / nível).
4. **Triggers:**
   - Gerar alertas automaticamente;
   - Impedir `UPDATE` e `DELETE` em blocos do BookLedger;
   - Impedir a venda de lotes recolhidos.
5. **Vistas (Views) obrigatórias:**
   - Os **cinco últimos lotes registados**;
   - Os **produtos por loja**;
   - Os **alertas activos**;
   - A **classificação dos fornecedores**;
   - A **rastreabilidade de um lote**;
   - O **estado das cadeias**.
6. **Índices:** criados e **justificados** no relatório pelas consultas mais frequentes.
7. **Povoamento (`RNF06`):** reprodutível a partir de BD vazia sem erros; dados dos CSV + **pelo menos 10 registos** em cada tabela que não tenha dados nos ficheiros CSV (ex.: utilizadores, documentos, auditoria/validações, alertas, etc.).

---

## 7. Controlo de Acessos e Segurança (Secção 9 — Tabela 4)

| Perfil | Pode | Não pode |
|---|---|---|
| **Administrador** | Validar cadeias, consultar a auditoria e as estatísticas globais, gerir utilizadores | Alterar ou apagar blocos |
| **Operador / fornecedor** | Registar eventos apenas em nome da sua empresa | Alterar eventos de outros; alterar ou apagar blocos |
| **Gestor de loja** | Registar recepções e vendas apenas na sua loja | Alterar blocos |
| **Consumidor** | Consultar a rastreabilidade de um lote e verificar a sua cadeia | Escrever em qualquer tabela |

- **Implementação na BD:** cada perfil corresponde a um utilizador ou *role* de BD com privilégios mínimos via `GRANT` e `REVOKE`. Nenhum utilizador das aplicações pode reescrever a cadeia; só acrescenta blocos através das operações previstas para o seu perfil, e os consumidores têm apenas leitura.
- **Defesa em profundidade (para o relatório/defesa):**
  - *Privilégios* **impedem** fraude pelos utilizadores das aplicações;
  - *Encadeamento por hash* **deteta** fraude praticada por administradores do servidor ou `dbo` (que mantêm privilégios totais no SQL Server).
- **4 vantagens a destacar:** (1) imutabilidade e prova de integridade; (2) identificação do responsável por etapa e recolha cirúrgica limitada aos lotes afetados; (3) transparência sem expor segredos comerciais; (4) registo único partilhado por todos os intervenientes.

---

## 8. Aplicações em Python / Tkinter (Secção 10 — Tabela 5)

### 8.1 Carregamento Inicial (em conjunto pelo grupo)
- Desenvolver no início o carregamento dos dados de referência (`produtos`, `empresas/fornecedores`, `certificações`, `lojas` e `lotes`) a partir dos CSV, validando-os (`RF01`). **Não é fornecido pelos docentes.** Permite que cada um dos 3 alunos desenvolva e teste a sua aplicação de forma independente.

### 8.2 Requisitos Comuns às 3 Aplicações
- Autenticação com o perfil correspondente (usando permissões da BD da Secção 9);
- Acesso à BD com `pyodbc` e **consultas parametrizadas**;
- Separação entre **interface (Tkinter)**, **lógica** e **acesso a dados** (`RNF07`);
- Tratamento de erros com mensagens claras para o utilizador.

### 8.3 Divisão das 3 Aplicações (1 por aluno)

| Aplicação | Utilizadores | Funções mínimas obrigatórias |
|---|---|---|
| **A. Produtores e intermediários** | Operadores de produtores, transformadores, transportadoras e distribuidores | Criar lotes da sua empresa e consultar os seus lotes (`RF02`); registar eventos com selagem do bloco (`RF03`); registar correcções e associar documentos a eventos (`RF04`); importar eventos a partir de CSV com **pré-visualização, validação e relatório de erros** (`RF05`); consultar/gerir alertas dos seus lotes — cadeia de frio, atrasos, notificações (`RF08`). |
| **B. Lojas** | Gestores de loja | Registar recepção de lotes na loja (`RF03`, `RF06`); registar vendas recusando lotes recolhidos e quantidades superiores ao stock (`RF06`); consultar quantidade disponível de cada lote (`RF06`); gerir alertas de validade e recolha — filtrar por prioridade e nível, resolver, activar/desactivar notificações (`RF08`); consultar estatísticas da loja (`RF11`). |
| **C. Consumidor e auditoria** | Consumidores e administradores | **Consumidor:** pesquisar lote por código do lote ou EAN; ver linha cronológica da cadeia, origem, empresas e certificações (`RF09`); verificar integridade da cadeia (`RF10`). **Administrador:** validar todas as cadeias (`RF10`); consultar auditoria (`RF10`); painel de estatísticas globais com gráfico `matplotlib` (`RF11`); gerir utilizadores e perfis (`RF12`); **ecrã de demonstração de fraude** (altera um dado diretamente e mostra a validação a falhar). |

---

## 9. Sistema de Alertas e Estatísticas (Secções 11 e 12)

### 9.1 Prioridades de Alertas (Secção 11)
- **Prioridade Alta:**
  - Quebra da cadeia de frio (**mais de 30 minutos** fora do intervalo `[temp_min, temp_max]` do produto);
  - Lote **recolhido** ainda à venda.
- **Prioridade Média:**
  - Atraso **superior a 24 horas** entre eventos de um produto perecível;
  - Validade **inferior a 7 dias** em armazém ou em prateleira.
- **Prioridade Baixa:**
  - **Mais de 5 alertas** do mesmo fornecedor no mesmo mês;
  - Tempo de trânsito do lote **muito acima da média histórica** do produto.

### 9.2 Níveis de Alerta (Tabela 6)

| Nível | Designação | Critério |
|---|---|---|
| **1** | Conforme | Cadeia válida, sem ocorrências. |
| **2** | Atenção | Atraso moderado ou validade inferior a 30 dias. |
| **3** | Grave | Quebra moderada da cadeia de frio ou atraso superior a 24 horas. |
| **4** | Crítico | Quebra grave, recolha ou cadeia comprometida. |

### 9.3 Estatísticas Obrigatórias (Secção 12)
1. Número de alertas de **nível 3 e 4**;
2. Número **total de lotes**;
3. Lotes com **validade inferior a 7 dias**;
4. Lotes **em transporte há mais de 48 horas**;
5. **Novos lotes no último mês**, por **fornecedor** e por **país**;
6. **Cadeias válidas e comprometidas**;
7. **Evolução das quebras da cadeia de frio ao longo do tempo** (**gráfico com `matplotlib`**).

---

## 10. Dados de Referência e 6 Testes Obrigatórios (Secção 13)

### 10.1 Dados Disponibilizados (Moodle)
- Ficheiros: `produtos.csv`, `fornecedores.csv`, `certificacoes.csv`, `lojas.csv`, `lotes.csv`, `eventos.csv`, `vendas.csv` e `eventos_com_erros.csv`.
- Conteúdo base: **14 produtos** (inclui mirtilo e cereja do Fundão, queijo Serra da Estrela, posta mirandesa, salmão da Noruega e bacalhau), **28 empresas** de 5 países, **5 lojas** (Lisboa, Coimbra, Covilhã, Viseu, Aveiro) e **14 lotes** (cada um com > 20 eventos).
- O grupo pode acrescentar dados, desde que os documente no relatório. Fontes complementares sugeridas: Open Food Facts, GS1, ASAE, DGAV.
- **Lote de teste obrigatório:** `BAC-NOR-2026-001` (bacalhau da Noruega), com a cadeia completa desde a captura no mar de Barents até à venda nas cinco lojas.

### 10.2 Os 6 Testes Obrigatórios (a documentar no relatório)
1. **Importação com erros (App A):** importar `eventos_com_erros.csv`, contendo linhas inválidas, com pré-visualização, validação e relatório de erros;
2. **Alerta de prioridade alta (BD + App B):** geração de um alerta de prioridade alta (ex.: quebra da cadeia de frio do lote `SAL-NOR-2026-014`) e o seu tratamento na App B;
3. **Validação de cadeia válida (App C):** validar uma cadeia íntegra (ex.: `BAC-NOR-2026-001`);
4. **Deteção de fraude (BD + App C):** alteração direta de um evento na BD, detetada pela validação como **cadeia comprometida**;
5. **Correção sem alteração do histórico (App A):** correção de um erro através de um novo evento/bloco `Correcao`;
6. **Bloqueio de venda de lote recolhido (App B):** tentativa de venda do lote recolhido `ALF-AND-2026-031`, recusada pela App B / BD.

---

## 11. Checklist das 15 Tarefas (Secção 14)

- [ ] **T01.** Criar o DER (a partir da secção 4), indicando entidades, atributos, relacionamentos, cardinalidades e opções para situações não especificadas (guardar imagens da evolução no ERDPlus).
- [ ] **T02.** Desenvolver o modelo relacional completo (PK, FK, tipos de dados, integridade referencial, normalização até 3FN e justificação das desnormalizações).
- [ ] **T03.** Tratar a natureza temporal dos dados sem perder histórico de eventos, mudanças de estado e alertas.
- [ ] **T04.** Implementar os mecanismos que suportam os critérios de geração de alertas.
- [ ] **T05.** Implementar inserção, consulta e análise de forma eficiente (no BookLedger só há inserção).
- [ ] **T06.** Produzir scripts SQL Server para BD, tabelas e chaves (`IDENTITY(1,1)` sempre que possível).
- [ ] **T07.** Incluir restrições `UNIQUE`, `CHECK` e `NOT NULL` adequadas aos domínios.
- [ ] **T08.** Criar *stored procedures* e funções definidas pelo utilizador (UDFs).
- [ ] **T09.** Criar *triggers* para gerar alertas, proteger o BookLedger e bloquear venda de lotes recolhidos.
- [ ] **T10.** Criar utilizadores e *roles* da BD para cada perfil com privilégios estritamente necessários (`GRANT`/`REVOKE`).
- [ ] **T11.** Criar as 6 vistas obrigatórias e outras necessárias às aplicações.
- [ ] **T12.** Criar os índices necessários e justificá-los.
- [ ] **T13.** Povoar a BD com os CSV e com ≥ 10 registos nas tabelas sem dados nos CSV.
- [ ] **T14.** Construir as 3 aplicações Tkinter (A, B e C) + carregamento inicial.
- [ ] **T15.** Elaborar o relatório pormenorizado (recomendado modelo LaTeX do DI).

---

## 12. Entrega, Relatório e Declaração de IA (Secções 17 a 20)

### 12.1 Ficheiros a Submeter no Moodle
Substituir `aXXXXX` pelos números de aluno por ordem crescente:
1. `aXXXXX-aXXXXX-aXXXXX-bd.sql` *(script completo de estrutura + dados)* **ou** `aXXXXX-aXXXXX-aXXXXX-bd.bak` *(cópia de segurança SQL Server)*;
2. `aXXXXX-aXXXXX-aXXXXX-app.zip` *(código-fonte das aplicações)*;
3. `aXXXXX-aXXXXX-aXXXXX-rel.pdf` *(relatório em PDF)*.

*Contingência (se o Moodle falhar):* enviar por email até à mesma hora com assunto `[BD2627] TP aXXXXX-aXXXXX-aXXXXX` para `jmuranho@ubi.pt` (TP1) ou `rcardoso@ubi.pt` (TP2–TP6).

### 12.2 Estrutura Obrigatória do Relatório (Secção 19)
- **Capa:** logótipos UBI/FE/DI; licenciatura; UC Bases de Dados; título; imagem ilustrativa; elementos do grupo por **ordem crescente do número de aluno**; local e data.
- **Elementos iniciais:** agradecimentos; resumo (~300 palavras) e **5 palavras-chave por ordem alfabética**; índice geral; listas de abreviaturas, figuras e tabelas.
- **Corpo do relatório:**
  1. **Introdução:** enquadramento, motivação, objectivos e organização do documento.
  2. **Aplicação cliente/servidor sobre bases de dados:** arquitetura cliente/servidor, SQL Server, configuração do acesso ao servidor e interface em Python.
  3. **Modelação:** notação usada; opções nas situações não especificadas; DER com **imagens da evolução no ERDPlus**; esquema relacional e normalização (3FN + desnormalizações justificadas); considerações finais.
  4. **Implementação da base de dados:** tabelas e restrições, *stored procedures*, UDFs, *triggers*, vistas, índices e BookLedger.
  5. **Acesso à base de dados:** como foi feito, com excertos de código ilustrativos.
  6. **Aplicações:** funcionalidade global (esquema da solução e percurso de um lote pelas 3 apps); cada aplicação do ponto de vista do utilizador (capturas de ecrã) e programador (excertos Python e SQL); cenários; verificação de **todos os RF e RNF pelos respetivos códigos**.
  7. **Testes:** resultados documentados dos **6 testes obrigatórios** (secção 13).
  8. **Distribuição de tarefas:** lista de tarefas/responsáveis + subsecção individual por elemento (com pseudocódigo se necessário).
  9. **Conclusões:** o que foi conseguido e o que não foi, com razões.
  10. **Epílogo:** reflexão crítica sobre a UC (pontos a manter, a alterar e a eliminar).
  11. **Declaração de utilização ou não utilização de IA:** assinada por todos os elementos (secção 20).
  12. **Referências bibliográficas:** seguindo uma norma.
  13. **Anexos:** elementos acessórios não desenvolvidos pelos autores.
  14. **Apêndices:** scripts SQL (BD, tabelas, restrições, excerto dos dados) e outros elementos desenvolvidos pelos autores.

### 12.3 Regras e Texto-Modelo da Declaração de IA (Secção 20)
- Permitida segundo o Guia de Utilização Responsável da IA da UBI (v1.0), desde que verificada, compreendida e declarada. **Utilização não declarada configura fraude académica.**
- **Proibido** introduzir dados pessoais ou palavras-passe em ferramentas de IA.
- **Modelo obrigatório (quando utilizada IA):**
  > **Declaração de utilização de inteligência artificial.** Os autores declaram que utilizaram as seguintes ferramentas de inteligência artificial: [nome e versão de cada ferramenta], com as seguintes finalidades: [por exemplo, explicação de conceitos, revisão de SQL, depuração de código, revisão do texto], nas seguintes partes do trabalho: [secções do relatório, scripts ou aplicações]. Os resultados obtidos foram verificados e alterados da seguinte forma: [descrição]. As restantes partes foram realizadas sem inteligência artificial. Os autores compreendem todo o trabalho entregue e assumem a responsabilidade pelo seu conteúdo.

---

## 13. Anexo Técnico da Parte I — Estrutura Real dos Ficheiros CSV Oficiais (`csv/`)

> **Nota:** Esta secção complementa a Secção 13 do enunciado com a inspeção direta dos 8 ficheiros CSV oficiais do Moodle extraídos na pasta `csv/`, para evitar erros de esquema, *parsing* ou restrições `CHECK`. Todos os 14 EANs, 28 GLNs e NIPCs portugueses oficiais têm **dígito de controlo GS1/NIPC válido**.

- **Formato geral:** delimitador ponto e vírgula (`;`), codificação `UTF-8` (contém caracteres fora de CP1252 como `−` `U+2212` e `→` `U+2192`), datas `YYYY-MM-DD`, datas/horas ISO `YYYY-MM-DDTHH:MM:SS`, decimais com ponto (`.`).

| Ficheiro (`csv/`) | Registos | Colunas exatas | Valores / Domínios e Particularidades Reais |
|---|---:|---|---|
| `produtos.csv` | 14 | `codigo_ean;nome;categoria;descricao;unidade;validade_dias;temp_min;temp_max;conservacao` | `categoria`: `Carne`, `Charcutaria`, `Fruta`, `Hortícolas`, `Lacticínios`, `Mercearia`, `Peixe`<br>`unidade`: `emb`, `kg`, `un`<br>**Sem coluna `perecivel`** (derivar e justificar no relatório, ex.: `validade_dias <= 30`) |
| `fornecedores.csv` | 28 | `gln;id_fiscal;nome;tipo;pais;morada;cidade` | `tipo`: `Distribuidor`, `Loja`, `Produtor`, `Transformador`, `Transportadora` (**inclui já as 5 lojas**)<br>`pais`: `BR`, `ES`, `MG`, `NO`, `PT`<br>Inclui 2 CNPJs brasileiros com pontuação (`12.345.678/0001-95`, `23.456.789/0001-95`) |
| `certificacoes.csv` | 24 | `gln;certificacao;organismo;numero;validade` | **Sem coluna `data_emissao`**; nomes até 27 chars (ex.: `DOP Queijo Serra da Estrela`, `GLOBALG.A.P. Aquacultura`, `IFS Food`, `BRCGS Food`, `RTRS Soja Responsável`) |
| `lojas.csv` | 5 | `codigo_loja;gln;cidade;responsavel` | `LIS01` (Lisboa, `5609524929894`), `COI01` (Coimbra), `COV01` (Covilhã), `VIS01` (Viseu), `AVE01` (Aveiro); cada `gln` já existe em `fornecedores.csv` com `tipo = 'Loja'` |
| `lotes.csv` | 14 | `codigo_lote;codigo_ean;data_producao;data_validade;quantidade;pais_origem;gln_produtor` | Inclui `BAC-NOR-2026-001` (38 eventos, 10 vendas), `SAL-NOR-2026-014` (quebra frio 50 min / desvio 4,40 °C em Irún), `ALF-AND-2026-031` (4 `Recolha`, 0 vendas). Nota: `PRE-BEJ-2026-021` tem `gln_produtor` com `tipo = 'Transformador'` |
| `eventos.csv` | 355 | `codigo_lote;ordem;tipo_evento;data_hora;gln_entidade;localizacao;latitude;longitude;temperatura;documento_tipo;documento_ref;ordem_corrigida;observacoes` | `tipo_evento`: `Armazenamento`, `Captura`, `Correcao` (1 — `QSE-SEI-2026-003`), `Embalamento`, `Expedicao`, `Producao`, `Recepcao` (**com `p`**, 69 linhas, **sem coluna `quantidade`**), `Recolha` (4 em `ALF-AND-2026-031` por distribuidor e 3 lojas), `Transformacao`, `Transporte` (**sem colunas `origem`/`destino`**; 6 leituras intermédias sem `→`), `Venda` (**82 linhas**, 1-a-1 com `vendas.csv`)<br>`documento_tipo` (294 eventos; **58 docs partilhados por 2–6 eventos**): `ANL`, `AWB`, `BL`, `CC`, `CERT`, `CF`, `CMR`, `CS`, `DAU`, `DSCE`, `FT`, `GCA`, `GR`, `NF`, `RASFF` |
| `vendas.csv` | 82 | `codigo_lote;codigo_loja;data_hora;quantidade;preco_unitario` | Correspondência 1-a-1 com os 82 eventos `Venda` de `eventos.csv`; 0 vendas para `ALF-AND-2026-031` |
| `eventos_com_erros.csv` | 8 | Mesmas 13 colunas que `eventos.csv` | **Todas as 8 linhas são inválidas:** lote inexistente (`XXX-NAO-2026-999`), tipo inválido (`Teletransporte`), data/hora inválida (`2026-13-45T25:61:00`), temperatura não numérica (`frio`), GLN inexistente (`5609999999999`), data anterior à produção/empresa (`ROB-CVI-2026-005`), latitude inválida (`123.0000`), `Correcao` sem `ordem_corrigida`/motivo (`POS-MIR-2026-009`) |

---

# PARTE II — AUDITORIA DO ESTADO ATUAL DO WORKSPACE E PROBLEMAS A CORRIGIR

> **Nota de estado:** Auditoria realizada a toda a pasta do projeto (`Diagramas/`, `Res/`, `Exemplo de aplicação em Python File/`, `csv/`). Esta secção **não faz parte do enunciado** — é a lista viva de tudo o que está mal, duplicado ou incompatível atualmente no repositório e que precisa de ser corrigido.

---

## A. Diagnóstico Estrutural — As 2 Causas Raiz

1. **Duas gerações/arquiteturas incompatíveis misturadas no mesmo projeto:**

| Aspeto | **Geração 1 (órfã/incompleta)** — `Diagramas/`, `Res/PLANO.md`, `Res/dados_exemplo/`, `Res/sql/01_criar_bd..04_procedures.sql` | **Geração 2 (ativa no Python)** — `Res/docs/`, `Res/GUIAO.md`, `Res/data/`, `Res/sql/00_run_all..09_dados_csv.sql`, `loader/`, `common/`, `app_*`, `tests/` | **Oficial Moodle (`csv/`)** |
|---|---|---|---|
| **Convenção / Tabelas** | `PascalCase` (15 tabelas) | `snake_case` (17 tabelas + 7 `stg_*`) | A unificar pelo grupo |
| **Receções / Vendas** | `Evento.quantidade` + `Venda(id_evento, tipo_evento='Venda', preco_unitario)` | `rececao_loja(id_evento, id_loja, quantidade)` + `venda(id_evento, id_loja, quantidade, preco_unitario)` | `csv/eventos.csv` já tem os 82 `Venda` e **não tem `quantidade`** nas `Recepcao` |
| **Notificações** | Flag + tabela `Notificacao` (N:M) | Apenas flag `utilizador.notificar_alertas_alta` (sem tabela) | Utilizador ativa/desativa notificações de alertas de prioridade alta |
| **Passwords / Perfis** | SHA-256 no SQL (`BINARY(32)`), perfis minúsculas | PBKDF2-HMAC-SHA256 em Python (`CHAR(64)`), `PascalCase` | Apenas hash (nunca em claro) |
| **Dataset CSV** | `Res/dados_exemplo/` (fictício, `;`, 33 empresas!) | `Res/data/` (fictício, `,`, 23+5 empresas, lojas `LJ001..LJ005`) | `csv/` (oficial, `;`, 28 empresas incl. 5 lojas `LIS01..AVE01`) |

2. **Todo o código, SQL, seed, guiões e testes foram feitos para dados fictícios (`Res/data/`), não para os CSV oficiais (`csv/`):**
   - Ao carregar os ficheiros oficiais de `csv/`, falham o *loader* (`RF01`), as restrições `CHECK`/`UNIQUE`, o `08_seed.sql`, o `09_dados_csv.sql`, a importação CSV da App A (`RF05`) e todos os 6 testes.

---

## B. Problemas CRÍTICOS

### B.1 Ficheiros Duplicados, Órfãos ou Fictícios
- **`Res/sql/` tem 2 pipelines incompatíveis misturadas:** os 4 ficheiros da Pipeline B (`01_criar_bd.sql`, `02_tabelas.sql`, `03_funcoes.sql`, `04_procedures.sql`) não são chamados por `00_run_all.sql`, fazem `DROP` das tabelas da Pipeline A e não têm scripts 05–10 (triggers, vistas, índices, segurança).
- **2 datasets fictícios + `09_dados_csv.sql` fictício:** `Res/dados_exemplo/` (Geração 1), `Res/data/` (Geração 2) e `Res/sql/09_dados_csv.sql` têm produtos, países (`NL`/`FR` em vez de `BR`/`MG`), empresas, lojas e 11/14 lotes inventados.
- **Diagramas desalinhados do código:** `Diagramas/` (`esquema_relacional.erdplus`, `der.md`, `esquema_relacional.md`) representa a Geração 1 enquanto as apps e `00_run_all.sql` correm sobre a Geração 2.

### B.2 Incompatibilidade Total com os CSV Oficiais (`csv/`)
1. **Delimitador e `BULK INSERT`:** `Res/common/validacao.py:80` e `Res/sql/03_procedures.sql:941` usam `,` em vez de `;`. Além disso, `BULK INSERT` não limpa `stg_*` antes de inserir e `ROWTERMINATOR = '0x0a'` deixa `\r` em ficheiros Windows CRLF.
2. **Cabeçalhos e staging errados em 7/8 ficheiros:** `Res/common/validacao.py:13-32`, `Res/loader/load_reference_data.py:62-68` e `Res/sql/01_create_db_tables.sql:321-354` exigem nomes/ordens de colunas fictícias (`ean`, `nif`, `tipo_empresa`, `gln_empresa`, `origem`, `destino`, `quantidade`, `perecivel`), rejeitando os cabeçalhos reais de `csv/`. Sem `perecivel` no CSV, `03_procedures.sql:994` marca erradamente todos os produtos como perecíveis.
3. **Lojas rejeitadas a 100%:** `CK_loja_codigo` (`01_create_db_tables.sql:92`) exige `LJ[0-9][0-9][0-9]`, rejeitando `LIS01`, `COI01`, `COV01`, `VIS01`, `AVE01`; `sp_importar_fornecedores:1022` rejeita `tipo='Loja'` em `fornecedores.csv`, enquanto `sp_importar_lojas:1055-1063` espera 7 colunas (em vez de 4) e falha se o GLN já existir em `empresa`.
4. **Datas ISO `T` rejeitadas pelo SQL Server:** `sp_importar_movimentos` (`03_procedures.sql:1162-1164`) usa `TRY_CONVERT(DATETIME2(0), data_hora, 120)` em vez do estilo `126`, devolvendo `NULL` para `YYYY-MM-DDTHH:MM:SS` e rejeitando 100% dos eventos e vendas oficiais.
5. **Grafia `Recepcao` vs `Rececao`:** `csv/eventos.csv` usa `Recepcao` (69 eventos), mas `CK_evento_tipo` (`01_create_db_tables.sql:173`), `03_procedures.sql` e `validacao.py:33` só aceitam `Rececao` — 100% das receções são rejeitadas.
6. **Certificações rejeitadas (21/24):** `01_create_db_tables.sql:75-82` impõe `tipo VARCHAR(20)`, lista `CHECK` fechada e `data_emissao NOT NULL`; `csv/certificacoes.csv` não tem `data_emissao` e tem nomes até 27 chars (`DOP Queijo Serra da Estrela`, `GLOBALG.A.P. Aquacultura`, `IFS Food`, `BRCGS Food`, `RTRS Soja Responsável`).
7. **CNPJs brasileiros rejeitados:** `CK_empresa_nif` (`01_create_db_tables.sql:68`) rejeita `.`, `/`, `-`, bloqueando os 2 fornecedores do Brasil e os lotes `PIC-BRA-2026-018` e `SOJ-BRA-2026-002`.
8. **Documentos partilhados e 15 códigos rejeitados:** `CK_documento_tipo` (`01_create_db_tables.sql:219`) rejeita os 15 códigos oficiais (`ANL`..`RASFF`), e `UQ_documento_tipo_ref` (modelo 1:N) colide com **58 documentos partilhados por 2–6 eventos** em `csv/eventos.csv` (em 3FN deve ser **N:M** `evento_documento`).
9. **Conflito `eventos.csv` ↔ `vendas.csv` + `Transporte` + `Recolha` + `Correcao`:**
   - `csv/eventos.csv` já inclui 82 eventos `Venda` (1:1 com `vendas.csv`), 1 `Correcao` (`QSE-SEI-2026-003`) e 4 `Recolha` (`ALF-AND-2026-031`, registadas pelo distribuidor e 3 lojas), mas `sp_importar_movimentos` rejeita `Venda`/`Correcao` e `sp_registar_evento:470` bloqueia `Recolha` por não-produtores.
   - `Recepcao` em loja no `csv/eventos.csv` **não tem coluna `quantidade`**, deixando `dbo.rececao_loja` vazia (stock 0) e fazendo falhar todas as 82 vendas e `v_produtos_por_loja`. É preciso definir e documentar em `decisoes.md` a regra de alocação/existências.
   - `CK_evento_transporte` (`01_create_db_tables.sql:180`) obriga `origem`/`destino NOT NULL`, mas `csv/eventos.csv` não tem essas colunas (e 6 leituras intermédias de temperatura nem têm `A → B` em `observacoes`).
10. **Colação não-UTF-8 corrompe caracteres oficiais:** `Latin1_General_100_CI_AS` (`01_create_db_tables.sql:21`) corrompe `−` e `→` em `VARCHAR` para `'?'` (usar `Latin1_General_100_CI_AS_SC_UTF8` em SQL Server 2019+).
11. **`08_seed.sql` quebra com `csv/` oficial e viola `RNF06` (`>= 10` registos):** `08_seed.sql:44-105` usa 15 GLNs e códigos de lote fictícios (`PMI-MIR-2026-006`, `QSE-SER-2026-005`, `GOU-NLD-2026-013`, etc.). Com os CSV oficiais cria **0 operadores/gestores** (`utilizador` fica com 6 `< 10`, impedindo login nas Apps A/B) e no máximo 8 documentos (`< 10`).

### B.3 BookLedger e Segurança Críticos
- **`fn_validar_lote` devolve falsamente `'Valida'` (`Res/sql/02_functions.sql:108-148`):** faz `INNER JOIN` a partir de `dbo.bloco` e usa `ISNULL(estado, 'Valida')`. Não deteta eliminação do **último bloco** (nem de todos os blocos), nem eventos não selados em `dbo.evento`, nem lote `NULL`/inexistente (criando falsos positivos em `teste1` e `teste5`).
- **Escalação de privilégios em `sp_autenticar` (`Res/sql/03_procedures.sql:41-75` + `07_security.sql:83`):** concedida às 4 roles sem verificar `IS_ROLEMEMBER` contra o perfil autenticado — confia no parâmetro cliente `@perfis_app`. Uma ligação `app_operador` pode autenticar-se como `admin` e chamar `sp_resolver_alerta` para resolver alertas de outras empresas/lojas.
- *(Pipeline B órfã)*: sem script de segurança, `SESSION_CONTEXT` não assinado (`03_funcoes.sql:189-197`) e `EXECUTE AS OWNER` em `sp_demo_fraude`/`sp_demo_repor` (`04_procedures.sql:1501-1541`) que contorna a verificação de administrador.

### B.4 Testes Críticos
- **Todos os 6 testes e `Res/tests/RESULTADOS_ESPERADOS.md`** estão amarrados aos dados fictícios (`GOU-NLD-2026-013`, `op.logiberica`, `op.barents`, `op.transfrio`, `gestor.lisboa`, 48 blocos em `BAC-NOR-2026-001` vs 38 oficiais, `SAL-NOR-2026-014` nível 3 vs nível 4 no oficial).
- **`Res/tests/teste4_fraude.py:47-60`:** `fraude.repor()` fora de `try...finally` (erro intermédio deixa `BAC-NOR-2026-001` corrompido) e nunca limpa/resolve o alerta `CadeiaComprometida` (nível 4), deixando `BAC-NOR-2026-001` permanentemente em Nível 4 (Crítico) e mascarando futuras execuções.

---

## C. Problemas ALTOS

### C.1 SQL Server, Alertas e Vistas (`Res/sql/`)
- **Critérios de alertas (Secção 11) incompletos:**
  - *Quebra de frio (> 30 min)* (`03_procedures.sql:153-182`): exige 2 leituras consecutivas fora do intervalo (1 leitura fora + recuperação >30 min depois não gera alerta) e não escala de nível 3 para 4 quando piora.
  - *Recolhido à venda* (`04_triggers.sql:166-195`): cria só 1 alerta genérico `Recolha` com `id_loja = NULL` e `id_empresa = NULL` (não gera alertas por loja com stock, e ignora `INSERT` direto como `'Recolhido'`).
  - *Atraso > 24 h em perecíveis* (`03_procedures.sql:185-205`): só avalia se o evento anterior for `Transporte` ou `Expedicao`, ignorando todas as restantes etapas.
- **Vistas com bugs ou fuga de dados (`05_views.sql`):**
  - `v_classificacao_fornecedores` (L56–72): conta alertas por `a.id_empresa`, mas `Validade`, `TransitoLongo`, `Recolha` e `CadeiaComprometida` têm `id_empresa = NULL` → ficam invisíveis.
  - `v_lotes_em_transporte` (L219–227): mede desde o **último** evento `Transporte` em vez do início do trânsito (leituras intermédias fazem reset ao contador de 48 h).
  - `v_documentos` (L132–136) e `v_lotes` concedidas a `rl_operador` (`07_security.sql:84,102`) sem filtro de empresa → expõem documentos e lotes de concorrentes.
- **Concorrência sem verificação:** `sp_registar_rececao_interno` (`03_procedures.sql:580`) e `sp_registar_venda_interno` (L627) chamam `sp_getapplock` sem validar `@r < 0`.
- **`CHECK LIKE` fraco em colação `CI_AS`:** `01_create_db_tables.sql:67-221` precisa de `COLLATE Latin1_General_BIN2` nos padrões hex/códigos para não aceitar minúsculas/acentos.
- **Lacunas no modelo e pipeline SQL:** falta `empresa.cidade`; falta tabela/trigger `notificacao` (coluna `notificar_alertas_alta` sem uso na BD); falta FK composta `(id_evento, id_lote)` em `dbo.bloco`; `auditoria_validacao.id_bloco_falha` tem FK rígida para `bloco` (impede auditar `SemBlocos`/`EventoNaoSelado`); falta SP de importação CSV acessível a `rl_operador` (RF05); `00_run_all.sql` não chama `09_dados_csv.sql` (executa `08_seed.sql` em tabelas vazias) e depende de SQLCMD Mode + `cwd=Res/`.

### C.2 Código Python (`Res/loader/`, `Res/common/`, `Res/app_*`)
- **Violação de `RNF07` (separação UI / lógica / dados):** `ui.py` nas 3 aplicações chama `self.dados.*` diretamente dezenas de vezes (inclusive escritas), saltando `logica.py`.
- **Crash `AttributeError` em `Res/common/ledger.py:52-62`:** `b["hash_anterior"].upper()` rebenta se `v_rastreabilidade` (`LEFT JOIN bloco`) devolver evento sem bloco (`None`).
- **Fugas de recursos ODBC:** `Res/common/db.py:120-163` tem `cur.close()` fora de `finally` e `executar()` não drena `nextset()`; `app_c/ui.py:313-316` nunca fecha a ligação `dono_bd` (`DadosFraude`); `common/ui.py:202` bloqueia `raiz.destroy()` se `conn.close()` lançar exceção.
- **Bugs no Ecrã de Fraude (`app_c/logica.py:91-111`, `dados.py:129-137`):** `DISABLE TRIGGER` sem transação (`autocommit=True` — queda a meio deixa `trg_evento_imutavel` desativado); clicar 2× em alterar sobrescreve `self.original`; `ValueError` ao tentar temperatura vazia.
- **Bugs na App B (`app_b/ui.py:13,88-93,187-193`):** `lbl_disp` não atualiza após venda nem limpa ao mudar de lote; combobox de receção não atualiza; `self.dados.lotes_stock()` fora de `@protegido()`; `TIPOS_ALERTA` omite `FornecedorAlertas`, `TransitoLongo`, `EncadeamentoQuebrado`.
- **Validação incompleta na App A e *loader*:** `app_a/logica.py:118-138` não valida `data_hora >= data_producao` na pré-visualização (falha a linha 7 oficial `ROB-CVI-2026-005`); `validacao.py:69` aceita vírgula decimal mas `load_reference_data.py:68` envia-a em bruto para SQL (onde `TRY_CONVERT` falha).

### C.3 Diagramas e Documentação
- ~~**Falta DER conceptual em ERDPlus (`diagramType: 1`)**~~ → **[CONCLUÍDO em `Diagramas/`]** criados `der_v1_nucleo.erdplus`, `der_v2_bookledger_alertas.erdplus` e `der_v3_final.erdplus` (ver Parte III).
- ~~**`gerar_erdplus.py` omite todas as `UK` compostas**~~ → **[CONCLUÍDO em `Diagramas/`]** corrigido com `groupNumbers`, `numberOfGroups` e `uniqueGroups` em `esquema_relacional_final.erdplus` (9 UKs compostas).
- ~~**Contradições em `Diagramas/`**~~ → **[CONCLUÍDO em `Diagramas/`]** `Diagramas/der.md` e `Diagramas/esquema_relacional.md` reescritos e 100% alinhados com os `.erdplus`.
- **Pendente em `Res/docs/` (`Res/docs/der.md`, `modelo_relacional.md`, `decisoes.md`, `plano.md`):** ainda contêm o modelo antigo (ex.: `EMPRESA ||--o{ UTILIZADOR` com `||` errado, FKs no DER conceptual, contradições de atributos e decisões de dados fictícios) — alinhar à Parte III quando se trabalhar em `Res/`.
- **Pendente:** `Res/PLANO.md` (obsoleto, eliminar) e `Res/GUIAO.md` (amarrado aos dados fictícios de `Res/data/`, atualizar após alinhar `Res/`).

### C.4 Testes (`Res/tests/`)
- **`teste2_alerta_quebra_frio.py:19-40`:** falha garantidamente na 2.ª execução (contradiz `RESULTADOS_ESPERADOS.md:17`), não dispara dinamicamente o trigger e faz `SELECT` sem `ORDER BY`.
- **`teste6_venda_lote_recolhido.py:42-54`:** nunca exercita `trg_evento_venda_recolhido`/`trg_venda_validar` (SP falha antes do `INSERT`), usa `@id_loja = 1`, `@id_utilizador = 1` e `'2026-12-08 10:00'` hardcoded, deixa alerta órfão e cria falso positivo na 2.ª execução.
- **`teste5_correcao.py:22-25`:** query sem `ORDER BY` existindo múltiplos transportes `TransFrio`, e sem guard contra `None`.
- **`teste4_fraude.py:24,35`:** `id_bloco = 1` hardcoded (se ausente, trigger não dispara) e `temperatura = 99` viola `CK_evento_temp`.
- **`teste4_fraude.sql:26-39`:** `DISABLE TRIGGER` sem `TRY...CATCH`, alerta crítico órfão e `USE RastreabilidadeBD;` hardcoded.
- **`_comum.py:13`:** `PASSWORD_TESTE = "Teste.2627"` hardcoded em claro no código (e `00_run_all.sql:19-22` tem as 4 passwords SQL em claro).

---

## D. Problemas MÉDIOS e BAIXOS

- **SQL / Vistas / Índices:**
  - `rececao_loja.id_loja` e `venda.id_loja` duplicam `evento.id_empresa` (3FN) sem constraint de igualdade; `historico_estado_lote` regista `ORIGINAL_LOGIN()` em vez de `id_utilizador`; `CK_venda_preco` aceita `0.00`.
  - `fn_classificar_alerta` (`02_functions.sql:157-176`) classifica lotes já expirados (`< 0 dias`) como nível 2 e tipo desconhecido como `Baixa` + nível 4; falta `trg_rececao_validar`; `sp_gerar_alertas_periodicos` sem exigência de sessão, duplica alerta entre `<30` e `<7` dias e não verifica se o lote está em armazém/prateleira.
  - Particularidades dos dados oficiais para estatísticas (Secção 12): só 1 lote tem quebra de frio (`SAL-NOR-2026-014` → gráfico `matplotlib` com 1 único ponto), 0 lotes estão em transporte atualmente e 0 lotes foram produzidos em dez/2026 (`novos_lotes_ultimo_mes` devolve 0 em jan/2027 sem dados complementares documentados); `lotes_validade_7_dias` também conta lotes já expirados há meses.
  - `06_indexes.sql` não é idempotente e faltam índices em `lote(estado, data_validade)` e `alerta(tipo_alerta)` / `alerta(nivel)`.
  - `sp_validar_todos` (`03_procedures.sql:814-829`) usa `id_validacao > @inicio` (corrida sob concorrência); `rl_gestor_loja` não pode registar `Correcao`/`Armazenamento`/`Recolha`.
- **Python / UI:**
  - `common/db.py:72`: `SERVER={servidor},{porta}` quebra com instâncias nomeadas (`localhost\SQLEXPRESS`) se `porta` estiver vazia.
  - Falhas de BD no `__init__` das 3 apps terminam sem `messagebox` nem fecho de `conn`.
  - `common/ledger.py:24-27,52-62`: comparação `.upper()` diverge do `BIN2` SQL; `-0.00` e `str` de data com espaço não normalizados.
  - App A: `pais_origem` não valida `CHAR(2)`; tab de lotes não refresca após evento; seletor de ficheiro em `associar_documento` abre só após fechar o diálogo; divergência menor entre `v_alertas_empresa` e `sp_resolver_alerta`.
  - App B: estatísticas iniciais carregam antes de `sp_gerar_alertas_periodicos`; quantidade formatada com `:f` (`120.000`).
  - App C: `rastrear()` pós-diálogo EAN sem `.strip().upper()`; cor de verificação ignora falha do cliente; `por_linha=8` corta rótulos; gráfico sem estado vazio; `alterar_utilizador` aceita `nome=""` e `_preencher_user` não casa texto da combobox; `alertas_ativos` ordena `prioridade` alfabeticamente (`Alta`, `Baixa`, `Media`).
  - `common/ui.py:105`: `Combobox` sem `state="readonly"`.
- **Testes:** asserções omissas (`data_hora_resolucao`, `motivo_correcao`, `num_blocos`, motivos individuais no teste 1, filtro por nível no teste 2, pesquisa EAN/certificações no teste 3, `EncadeamentoQuebrado` e validação cliente no teste 4); `IndexError` potencial em `teste3:40`; `conn.close()` fora de `try/finally` e `dono()` nunca fechado.
- **Higiene / Entrega:**
  - `Exemplo de aplicação em Python File/cliente_sqlserver.zip` contém apenas um `.exe` compilado (sem `.py`) — **não incluir** no `aXXXXX-aXXXXX-aXXXXX-app.zip`.
  - `Res/.gitignore` está dentro de `Res/` e não ignora `.venv/`, `*.bak`, `.vscode/`.

---

## E. Inventário de Ficheiros a Eliminar, Substituir ou Consolidar

| Ação | Ficheiro(s) | Motivo |
|---|---|---|
| **Eliminar** | `Res/sql/01_criar_bd.sql`, `02_tabelas.sql`, `03_funcoes.sql`, `04_procedures.sql` | Pipeline B órfã e incompatível (importar antes as boas ideias: FK composta em `bloco`, `notificacao`, deteção de `EventoNaoSelado`). |
| **Eliminar** | `Res/dados_exemplo/` (9 ficheiros) | Dataset fictício da Geração 1 (33 empresas, não usado). |
| **Eliminar** | `Res/PLANO.md` | Plano obsoleto da Geração 1 que contradiz `Res/docs/`. |
| ~~**Eliminar**~~ *(Feito)* | ~~`Diagramas/esquema_relacional_antigo.erdplus`~~ (e `esquema_relacional.erdplus` antigo) | **Já eliminados** e substituídos pelos 4 novos `.erdplus` da Parte III. |
| **Substituir** | `Res/data/` (9 ficheiros) e `Res/sql/09_dados_csv.sql` | Substituir pelos CSV oficiais em `csv/` (e, se necessário, script separado e documentado de dados complementares para o gráfico e estatísticas). |
| **Consolidar / Alinhar** | `Res/docs/` + `Res/GUIAO.md` *(a parte de `Diagramas/` já foi concluída)* | Alinhar `Res/docs/` e `Res/GUIAO.md` ao modelo definitivo da Parte III e aos CSV oficiais. |

---

## F. Ordem Recomendada de Correção (Roadmap)

- [x] **Fase 0 — Modelação Definitiva (`Diagramas/`):** concluída — DER conceptual em 3 versões (`der_v1_nucleo.erdplus`, `der_v2_bookledger_alertas.erdplus`, `der_v3_final.erdplus`), `esquema_relacional_final.erdplus` (17 tabelas `snake_case`, 31 FKs, 9 UKs compostas), `gerar_erdplus.py`, `der.md` e `esquema_relacional.md` validados com zero sobreposições (ver Parte III).
- [x] **Fase 1 — Base Limpa (`TG/`):** arranque em pasta limpa `TG/` com os 8 CSV oficiais em `TG/csv/` e modelação concluída em `TG/Diagramas/` (sem scripts órfãos nem datasets fictícios).
- [x] **Fase 2 — Base de Dados (`TG/sql/` + `TG/loader/gerar_sql_csv.py`):** concluída e validada estaticamente — scripts `00_run_all.sql` a `09_seed_complementar.sql` implementando integralmente a **Parte III** (17 tabelas `snake_case`, 31 FKs incl. 3 compostas, 9 UKs compostas, colação UTF-8, `CHECK`s com `BIN2`, BookLedger SHA-256 com `EventoNaoSelado`/`SemBlocos`, `sp_autenticar` com `IS_ROLEMEMBER` + `SESSION_CONTEXT` assinado, `sp_registar_evento` com `sp_getapplock`, triggers de imutabilidade/alertas/notificações, 6 vistas obrigatórias + estatísticas + isolamento por empresa/loja, 21 índices idempotentes, 4 roles `GRANT`/`REVOKE`/`DENY`, povoamento oficial dos 8 CSV e 19 utilizadores reais com PBKDF2). Ver detalhe completo em `TG/PROGRESSO.md`.
- [ ] **Fase 3 — Python (`TG/common/`, `TG/loader/`, `TG/app_*`):** implementar camada partilhada, `load_reference_data.py` e aplicações A, B e C sobre o contrato fechado de `TG/sql/` cumprindo `RNF07` (UI → lógica → dados).
- [ ] **Fase 4 — Testes (`TG/tests/`):** implementar os 6 testes obrigatórios sobre os dados oficiais de `TG/csv/`, com `try...finally`, limpeza de alertas/estado, idempotência e validação real dos triggers.
- [ ] **Fase 5 — Documentação Final e Relatório:** exportar imagens PNG dos 4 `.erdplus` no ERDPlus e finalizar o relatório LaTeX.

---

# PARTE III — MODELO UNIFICADO DEFINITIVO E PROGRESSO CONCLUÍDO (`Diagramas/`)

> **Contrato Canónico de Dados:** Esta secção fixa o modelo conceptual e relacional definitivo já produzido e validado em `Diagramas/`. **Todas as implementações futuras (`Res/sql/`, `Res/loader/`, `Res/common/`, `Res/app_*`, `Res/tests/`, `Res/docs/`) devem seguir exatamente estes nomes de tabelas, colunas, FKs e UKs.**

---

## 1. Ficheiros Prontos em `Diagramas/`

| Ficheiro | Formato | Conteúdo Validado |
|---|---|---|
| `Diagramas/der_v1_nucleo.erdplus` | ERDPlus `diagramType: 1` | **7 entidades**, **9 relacionamentos**, 49 atributos (65 nós, 67 arestas, zero sobreposições) — núcleo (`produto`, `lote`, `empresa`, `loja`, `certificacao`, `evento`, `venda`). |
| `Diagramas/der_v2_bookledger_alertas.erdplus` | ERDPlus `diagramType: 1` | **13 entidades**, **25 relacionamentos**, 95 atributos (133 nós, 145 arestas, zero sobreposições) — adiciona `utilizador` (`empresa 0..1 — 0..N utilizador`), `documento` (**N:M** com `evento` + `data_associacao`), `bloco`, `alerta`, `notificacao`, `auditoria_validacao`. |
| `Diagramas/der_v3_final.erdplus` | ERDPlus `diagramType: 1` | **16 entidades**, **30 relacionamentos**, 106 atributos (152 nós, 166 arestas, zero sobreposições) — extrai `categoria` (3FN), adiciona `historico_estado_lote`, `rececao_loja` (`quantidade` opcional), `produto.perecivel` derivado e `data_registo`. |
| `Diagramas/esquema_relacional_final.erdplus` | ERDPlus `diagramType: 2` | **17 tabelas**, **31 FKs** (3 compostas), **9 UKs compostas** em 7 tabelas (zero sobreposições; `groupNumbers`, `numberOfGroups`, `uniqueGroups`, `isForeignKey`/`foreignKeyProps` e direção `source=pai → target=filha` nativos do `erdplus.com`). |
| `Diagramas/gerar_erdplus.py` | Python 3 (stdlib) | Script gerador + validador JSON/geometria/integridade dos 4 ficheiros `.erdplus`. |
| `Diagramas/der.md` | Markdown + Mermaid | Evolução v1→v3, diagrama conceptual sem FKs, catálogo das 30 cardinalidades e 11 decisões de modelação (pronto para Secção 3 do relatório). |
| `Diagramas/esquema_relacional.md` | Markdown + Mermaid | 17 relações 3FN, tabela das 9 UKs compostas, restrições `CHECK`/`UNIQUE`/`NOT NULL` alinhadas a `csv/` e 5 desnormalizações justificadas. |

---

## 2. Contrato das 17 Tabelas Relacionais Definitivas (`snake_case`, 3FN)

Todas as PKs são `INT IDENTITY(1,1)`. Todo o texto usa `VARCHAR` / `CHAR` sob colação `Latin1_General_100_CI_AS_SC_UTF8` (SQL Server 2019+), preservando `−` e `→` dos CSV oficiais com SHA-256 determinístico.

1. **`categoria`**: `id_categoria PK`, `nome VARCHAR(40) UK` *(7 categorias oficiais)*.
2. **`produto`**: `id_produto PK`, `codigo_ean CHAR(13) UK`, `nome VARCHAR(120)`, `id_categoria FK→categoria`, `descricao VARCHAR(300) NULL`, `unidade VARCHAR(10)` (`emb`/`kg`/`un`), `validade_dias SMALLINT`, `conservacao VARCHAR(200)`, `temp_min DECIMAL(5,2)`, `temp_max DECIMAL(5,2)`, `perecivel BIT` *(derivado: `validade_dias <= 30`)*.
3. **`empresa`**: `id_empresa PK`, `gln CHAR(13) UK`, `nome VARCHAR(120)`, `id_fiscal VARCHAR(25)` *(NIPC/NIF/CNPJ)*, `tipo_empresa VARCHAR(20)` (`Produtor`/`Transformador`/`Transportadora`/`Distribuidor`/`Loja`), `pais CHAR(2)`, `morada VARCHAR(200)`, `cidade VARCHAR(80)`.
   - `Ugroup1` `uq_empresa_pais_fiscal (pais, id_fiscal)`.
4. **`loja`**: `id_loja PK`, `id_empresa FK→empresa UK`, `codigo_loja VARCHAR(10) UK` (`LIS01..AVE01`), `responsavel VARCHAR(100)` *(sem duplicar `cidade`, que fica em `empresa` — 3FN)*.
5. **`certificacao`**: `id_certificacao PK`, `id_empresa FK→empresa`, `nome_certificacao VARCHAR(50)` *(sem lista fechada)*, `organismo VARCHAR(100)`, `numero VARCHAR(50)`, `data_emissao DATE NULL`, `data_validade DATE`.
   - `Ugroup1` `uq_certificacao_org_num (organismo, numero)`.
6. **`utilizador`**: `id_utilizador PK`, `username VARCHAR(40) UK`, `nome VARCHAR(100)`, `password_hash CHAR(64)`, `password_salt CHAR(32)`, `iteracoes INT`, `perfil VARCHAR(20)` (`Administrador`/`Operador`/`GestorLoja`/`Consumidor`), `id_empresa FK→empresa NULL` *(obrigatória só para `Operador`/`GestorLoja`)*, `ativo BIT`, `notificar_alertas_alta BIT`, `data_criacao DATETIME2(0)`, `ultimo_acesso DATETIME2(0) NULL`.
7. **`lote`**: `id_lote PK`, `codigo_lote VARCHAR(30) UK`, `id_produto FK→produto`, `id_empresa_produtor FK→empresa` *(aceita `Produtor` ou `Transformador`, ex.: `PRE-BEJ-2026-021`)*, `data_producao DATE`, `data_validade DATE`, `quantidade_inicial DECIMAL(12,3)`, `pais_origem CHAR(2)`, `estado VARCHAR(15)` (`Disponivel`/`Esgotado`/`Recolhido`), `data_registo DATETIME2(0)`, `id_utilizador_registo FK→utilizador NULL`.
8. **`historico_estado_lote`**: `id_historico PK`, `id_lote FK→lote`, `estado_anterior VARCHAR(15) NULL`, `estado_novo VARCHAR(15)`, `data_hora DATETIME2(0)`, `id_utilizador FK→utilizador NULL`, `motivo VARCHAR(200) NULL`.
9. **`evento`**: `id_evento PK`, `id_lote FK→lote`, `ordem_lote INT`, `tipo_evento VARCHAR(20)` (`Captura`, `Producao`, `Transformacao`, `Transporte`, **`Recepcao`**, `Armazenamento`, `Embalamento`, `Expedicao`, `Venda`, `Recolha`, `Correcao`), `data_hora DATETIME2(0)`, `id_empresa FK→empresa`, `id_utilizador FK→utilizador`, `localizacao VARCHAR(200)`, `latitude DECIMAL(9,6) NULL`, `longitude DECIMAL(9,6) NULL`, `temperatura DECIMAL(6,2) NULL`, `origem VARCHAR(150) NULL`, `destino VARCHAR(150) NULL`, `id_evento_corrigido FK→evento NULL`, `motivo_correcao VARCHAR(300) NULL`, `observacoes VARCHAR(300) NULL`, `data_registo DATETIME2(3)`.
   - `Ugroup1` `uq_evento_lote_ordem (id_lote, ordem_lote)`;
   - `Ugroup2` `uq_evento_id_lote (id_evento, id_lote)` *(alvo FK composta de `bloco`)*;
   - `Ugroup3` `uq_evento_id_tipo (id_evento, tipo_evento)` *(alvo FKs compostas de `rececao_loja` e `venda`)*.
10. **`documento`**: `id_documento PK`, `tipo_documento VARCHAR(30)` (`ANL`..`RASFF`, `Outro`), `referencia VARCHAR(80)`, `data_emissao DATE NULL`, `entidade_emissora VARCHAR(120) NULL`, `hash_ficheiro CHAR(64) NULL`, `nome_ficheiro VARCHAR(200) NULL`, `id_utilizador FK→utilizador NULL`, `data_registo DATETIME2(0)`.
    - `Ugroup1` `uq_documento_tipo_ref (tipo_documento, referencia)`.
11. **`evento_documento`** *(N:M — resolve os 58 documentos partilhados em `csv/eventos.csv`)*: `id_evento_documento PK`, `id_evento FK→evento`, `id_documento FK→documento`, `data_associacao DATETIME2(0)`.
    - `Ugroup1` `uq_evento_documento (id_evento, id_documento)`.
12. **`rececao_loja`**: `id_rececao PK`, `id_evento UK`, `tipo_evento VARCHAR(20)` *(calculado persistido `'Recepcao'`)*, `id_loja FK→loja`, `quantidade DECIMAL(12,3) NULL` *(opcional na importação de `csv/eventos.csv`; obrigatória na App B)*.
    - **FK composta:** `(id_evento, tipo_evento) → evento(id_evento, tipo_evento)`.
13. **`venda`**: `id_venda PK`, `id_evento UK`, `tipo_evento VARCHAR(20)` *(calculado persistido `'Venda'`)*, `id_loja FK→loja`, `quantidade DECIMAL(12,3)`, `preco_unitario DECIMAL(10,2)`.
    - **FK composta:** `(id_evento, tipo_evento) → evento(id_evento, tipo_evento)`.
14. **`bloco`** *(BookLedger imutável)*: `id_bloco PK`, `id_evento UK`, `id_lote FK→lote` *(desnormalização do enunciado §6)*, `hash_anterior CHAR(64)`, `hash_actual CHAR(64) UK`, `valor_aleatorio BIGINT`, `data_hora_registo DATETIME2(3)`.
    - **FK composta:** `(id_evento, id_lote) → evento(id_evento, id_lote)` + **FK:** `id_lote → lote(id_lote)`;
    - `Ugroup1` `uq_bloco_lote_hash_ant (id_lote, hash_anterior)`.
15. **`alerta`**: `id_alerta PK`, `id_lote FK→lote`, `id_evento FK→evento NULL`, `id_empresa FK→empresa NULL`, `id_loja FK→loja NULL`, `tipo_alerta VARCHAR(30)`, `prioridade VARCHAR(10)`, `nivel TINYINT`, `motivo VARCHAR(400)`, `data_hora_geracao DATETIME2(0)`, `estado VARCHAR(15)`, `id_utilizador_resolucao FK→utilizador NULL`, `data_hora_resolucao DATETIME2(0) NULL`, `nota_resolucao VARCHAR(300) NULL`.
16. **`notificacao`**: `id_notificacao PK`, `id_alerta FK→alerta`, `id_utilizador FK→utilizador`, `data_hora_envio DATETIME2(0)`, `lida BIT`, `data_hora_leitura DATETIME2(0) NULL`.
    - `Ugroup1` `uq_notificacao_alerta_user (id_alerta, id_utilizador)`.
17. **`auditoria_validacao`**: `id_validacao PK`, `id_utilizador FK→utilizador`, `login_bd VARCHAR(128)`, `data_hora DATETIME2(3)`, `id_lote FK→lote`, `ambito VARCHAR(10)`, `resultado VARCHAR(25)` (`Valida`/`EncadeamentoQuebrado`/`CadeiaComprometida`/`EventoNaoSelado`/`SemBlocos`), `num_blocos INT`, `id_bloco_falha INT NULL` *(sem FK rígida para `bloco`)*, `detalhe VARCHAR(400) NULL`.

*(Nota: as tabelas técnicas `stg_*`, `erro_importacao` e `segredo_sessao` mantêm-se apenas na camada física SQL Server, fora do diagrama de domínio 3FN.)*
