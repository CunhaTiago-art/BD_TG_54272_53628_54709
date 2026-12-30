# Diagrama Entidade-Relacionamento (DER Conceptual)

Sistema de rastreabilidade dos produtos vendidos numa rede de supermercados (**BookLedger**).  
Modelo conceptual unificado em `snake_case`, 100% alinhado com o enunciado (Versão 2, 2026-11-21), com os 8 ficheiros CSV oficiais de `csv/` e com os ficheiros ERDPlus gerados por `gerar_erdplus.py`.

> **Regra conceptual cumprida:** nenhuma entidade abaixo contém atributos de chave estrangeira (`FK`). Todas as ligações são expressas exclusivamente através de relacionamentos e respetivas cardinalidades (*look-across*).

---

## 1. Evolução do DER no ERDPlus (Secção 3 do Relatório)

Para documentar a evolução iterativa do modelo conceptual no relatório (Secção 19), foram gerados três ficheiros ERDPlus (`diagramType: 1`), prontos a importar em [erdplus.com](https://erdplus.com) e exportar como imagem:

| Versão | Ficheiro ERDPlus | Entidades | Relacionamentos | Atributos | O que introduz / refina |
|---|---|---:|---:|---:|---|
| **v1 — Núcleo** | `der_v1_nucleo.erdplus` | 7 | 9 | 49 | Núcleo do domínio: `produto` (com `categoria` ainda como atributo), `lote`, `empresa`, `loja`, `certificacao`, `evento` (incluindo auto-relacionamento `corrige`) e `venda`. |
| **v2 — BookLedger & Alertas** | `der_v2_bookledger_alertas.erdplus` | 13 | 25 | 95 | Acrescenta `utilizador` (participação opcional `empresa 0..1 — 0..N utilizador`), `documento` (relação **N:M** `acompanha` com `evento`, atributo `data_associacao`), `bloco` (BookLedger), `alerta`, `notificacao` e `auditoria_validacao`. |
| **v3 — Final** | `der_v3_final.erdplus` | 16 | 30 | 106 | Normaliza `categoria` para entidade própria (3FN, 7 categorias oficiais), acrescenta `historico_estado_lote` (natureza temporal), `rececao_loja` (`quantidade` opcional para compatibilidade com `csv/eventos.csv`), atributo derivado `produto.perecivel` e `data_registo` em `lote`/`evento`. |

---

## 2. Diagrama Conceptual Final (`der_v3_final.erdplus`)

Notação Mermaid (pé-de-galinha / *look-across*): `||` exatamente um (`1..1`) · `|o` / `o|` zero ou um (`0..1`) · `|{` um ou mais (`1..N`) · `o{` zero ou mais (`0..N`).  
`PK` = identificador único da entidade; `UK` = identificador alternativo único.

```mermaid
erDiagram
    categoria ||--o{ produto : "classifica"
    produto ||--o{ lote : "da_origem_a"
    empresa ||--o{ lote : "produz"
    utilizador |o--o{ lote : "cria"
    empresa ||--o| loja : "especializa_em"
    empresa ||--o{ certificacao : "possui"
    empresa |o--o{ utilizador : "emprega"
    lote ||--o{ historico_estado_lote : "regista_estado"
    utilizador |o--o{ historico_estado_lote : "altera_estado"
    lote ||--o{ evento : "tem"
    empresa ||--o{ evento : "executa"
    utilizador ||--o{ evento : "regista"
    evento |o--o{ evento : "corrige"
    evento }o--o{ documento : "acompanha (N:M)"
    utilizador |o--o{ documento : "carrega"
    evento ||--o| rececao_loja : "detalha_rececao"
    loja ||--o{ rececao_loja : "recebe_lote"
    evento ||--o| venda : "detalha_venda"
    loja ||--o{ venda : "realiza"
    evento ||--|| bloco : "sela"
    lote ||--o{ bloco : "encadeia"
    lote ||--o{ alerta : "gera"
    evento |o--o{ alerta : "origina"
    empresa |o--o{ alerta : "responsabiliza"
    loja |o--o{ alerta : "afeta"
    utilizador |o--o{ alerta : "resolve"
    alerta ||--o{ notificacao : "emite"
    utilizador ||--o{ notificacao : "recebe"
    lote ||--o{ auditoria_validacao : "e_validado_em"
    utilizador ||--o{ auditoria_validacao : "solicita"

    categoria {
        int id_categoria PK
        string nome UK "7 categorias oficiais"
    }
    produto {
        int id_produto PK
        string codigo_ean UK "EAN-13 GS1"
        string nome
        string descricao "Opcional"
        string unidade "emb, kg, un"
        int validade_dias
        string conservacao
        decimal temp_min
        decimal temp_max
        bool perecivel "Derivado (validade_dias <= 30)"
    }
    empresa {
        int id_empresa PK
        string gln UK "GS1 13 digitos"
        string nome
        string id_fiscal "NIPC, NIF/CIF, CNPJ, org.nr"
        string tipo_empresa "Produtor, Transformador, Transportadora, Distribuidor, Loja"
        string pais "ISO 3166-1 alfa-2"
        string morada
        string cidade
    }
    loja {
        int id_loja PK
        string codigo_loja UK "LIS01, COI01, COV01, VIS01, AVE01"
        string responsavel
    }
    certificacao {
        int id_certificacao PK
        string nome_certificacao "Ate 50 chars"
        string organismo
        string numero
        date data_emissao "Opcional"
        date data_validade
    }
    utilizador {
        int id_utilizador PK
        string username UK
        string nome
        string password_hash "PBKDF2-HMAC-SHA256"
        string password_salt
        int iteracoes
        string perfil "Administrador, Operador, GestorLoja, Consumidor"
        bool ativo
        bool notificar_alertas_alta
        datetime data_criacao
        datetime ultimo_acesso "Opcional"
    }
    lote {
        int id_lote PK
        string codigo_lote UK "ex.: BAC-NOR-2026-001"
        date data_producao
        date data_validade
        decimal quantidade_inicial
        string pais_origem
        string estado "Disponivel, Esgotado, Recolhido"
        datetime data_registo
    }
    historico_estado_lote {
        int id_historico PK
        string estado_anterior "Opcional"
        string estado_novo
        datetime data_hora
        string motivo "Opcional"
    }
    evento {
        int id_evento PK
        int ordem_lote "Ordem sequencial no lote"
        string tipo_evento "inclui Recepcao, Correcao, Venda, Recolha"
        datetime data_hora
        string localizacao
        decimal latitude "Opcional"
        decimal longitude "Opcional"
        decimal temperatura "Opcional"
        string origem "Opcional"
        string destino "Opcional"
        string motivo_correcao "Opcional"
        string observacoes "Opcional"
        datetime data_registo
    }
    documento {
        int id_documento PK
        string tipo_documento "ANL, AWB, BL, CMR, DAU, FT, GR, RASFF, ..."
        string referencia
        date data_emissao "Opcional na importacao historica"
        string entidade_emissora "Opcional na importacao historica"
        string hash_ficheiro "SHA-256, opcional na importacao historica"
        string nome_ficheiro "Opcional"
        datetime data_registo
    }
    rececao_loja {
        int id_rececao PK
        decimal quantidade "Opcional (compatibilidade csv/eventos.csv)"
    }
    venda {
        int id_venda PK
        decimal quantidade
        decimal preco_unitario
    }
    bloco {
        int id_bloco PK
        string hash_anterior "64 zeros no bloco genese"
        string hash_actual UK "SHA-256 hex"
        bigint valor_aleatorio "Nonce sem PoW"
        datetime data_hora_registo
    }
    alerta {
        int id_alerta PK
        string tipo_alerta
        string prioridade "Alta, Media, Baixa"
        int nivel "1 a 4"
        string motivo
        datetime data_hora_geracao
        string estado "Ativo, Resolvido"
        datetime data_hora_resolucao "Opcional"
        string nota_resolucao "Opcional"
    }
    notificacao {
        int id_notificacao PK
        datetime data_hora_envio
        bool lida
        datetime data_hora_leitura "Opcional"
    }
    auditoria_validacao {
        int id_validacao PK
        string login_bd
        datetime data_hora
        string ambito "Lote, Todos"
        string resultado "Valida, EncadeamentoQuebrado, CadeiaComprometida, EventoNaoSelado, SemBlocos"
        int num_blocos
        int id_bloco_falha "Opcional (sem FK rigida)"
        string detalhe "Opcional"
    }
```

---

## 3. Catálogo Completo dos 30 Relacionamentos e Cardinalidades

As cardinalidades abaixo são **100% idênticas** em `der_v1_nucleo.erdplus` (#2–#3, #5–#6, #10–#11, #13, #18–#19), `der_v2_bookledger_alertas.erdplus` (+ #4, #7, #12, #14–#15, #20–#30) e `der_v3_final.erdplus` (+ #1, #8–#9, #16–#17):

| # | Versão | Relacionamento | Entidade A | Card. A | Entidade B | Card. B | Observações |
|---:|---|---|---|---|---|---|---|
| 1 | v3 | `classifica` | `categoria` | `1..1` | `produto` | `0..N` | Normalização 3FN das 7 categorias oficiais |
| 2 | v1 | `da_origem_a` | `produto` | `1..1` | `lote` | `0..N` | Um produto origina zero ou mais lotes |
| 3 | v1 | `produz` | `empresa` | `1..1` | `lote` | `0..N` | Entidade produtora/transformadora de origem (ex.: `PRE-BEJ-2026-021`) |
| 4 | v2 | `cria` | `utilizador` | `0..1` | `lote` | `0..N` | Opcional para lotes carregados em lote via CSV |
| 5 | v1 | `especializa_em` | `empresa` | `1..1` | `loja` | `0..1` | Especialização 1:1 (toda a loja é uma empresa `tipo_empresa = 'Loja'`) |
| 6 | v1 | `possui` | `empresa` | `1..1` | `certificacao` | `0..N` | Uma empresa possui zero ou mais certificações |
| 7 | v2 | `emprega` | `empresa` | **`0..1`** | `utilizador` | `0..N` | **Opcional em `empresa`**: `Administrador` e `Consumidor` não pertencem a nenhuma empresa/loja |
| 8 | v3 | `regista_estado` | `lote` | `1..1` | `historico_estado_lote` | `0..N` | Histórico temporal completo das mudanças de estado |
| 9 | v3 | `altera_estado` | `utilizador` | `0..1` | `historico_estado_lote` | `0..N` | Utilizador aplicacional responsável pela transição |
| 10 | v1 | `tem` | `lote` | `1..1` | `evento` | `0..N` | Um lote tem zero ou mais acontecimentos ordenados no tempo |
| 11 | v1 | `executa` | `empresa` | `1..1` | `evento` | `0..N` | Empresa responsável pela etapa |
| 12 | v2 | `regista` | `utilizador` | `1..1` | `evento` | `0..N` | Utilizador que registou o evento |
| 13 | v1 | `corrige` *(recursivo)* | `evento` *(evento corrigido)* | `0..1` | `evento` *(correcao)* | `0..N` | Imutabilidade: o erro e a correção permanecem ambos visíveis |
| 14 | v2 | `acompanha` *(**N:M**)* | `evento` | **`0..N`** | `documento` | **`0..N`** | Relação N:M (atributo `data_associacao`); suporta os 58 documentos partilhados em `csv/eventos.csv` |
| 15 | v2 | `carrega` | `utilizador` | `0..1` | `documento` | `0..N` | Opcional na importação histórica de CSV |
| 16 | v3 | `detalha_rececao` | `evento` | `1..1` | `rececao_loja` | `0..1` | Apenas eventos `tipo_evento = 'Recepcao'` em loja |
| 17 | v3 | `recebe_lote` | `loja` | `1..1` | `rececao_loja` | `0..N` | Loja onde o lote foi recebido |
| 18 | v1 | `detalha_venda` | `evento` | `1..1` | `venda` | `0..1` | Apenas eventos `tipo_evento = 'Venda'` |
| 19 | v1 | `realiza` | `loja` | `1..1` | `venda` | `0..N` | Loja onde a venda foi efetuada |
| 20 | v2 | `sela` | `evento` | `1..1` | `bloco` | `1..1` | Correspondência estrita 1:1 (evento + bloco na mesma transação) |
| 21 | v2 | `encadeia` | `lote` | `1..1` | `bloco` | `0..N` | Cadeia BookLedger por lote (desnormalização obrigatória do enunciado §6) |
| 22 | v2 | `gera` | `lote` | `1..1` | `alerta` | `0..N` | Todo o alerta refere-se a um lote |
| 23 | v2 | `origina` | `evento` | `0..1` | `alerta` | `0..N` | Opcional: alertas periódicos (validade/fornecedor) não têm evento específico |
| 24 | v2 | `responsabiliza` | `empresa` | `0..1` | `alerta` | `0..N` | Entidade/fornecedor imputado (suporta `> 5 alertas/mês` e classificação de fornecedores) |
| 25 | v2 | `afeta` | `loja` | `0..1` | `alerta` | `0..N` | Alertas de validade e recolha afetando uma loja concreta |
| 26 | v2 | `resolve` | `utilizador` | `0..1` | `alerta` | `0..N` | Preenchido apenas quando `estado = 'Resolvido'` |
| 27 | v2 | `emite` | `alerta` | `1..1` | `notificacao` | `0..N` | Alertas de prioridade alta geram notificações |
| 28 | v2 | `recebe` | `utilizador` | `1..1` | `notificacao` | `0..N` | Apenas para utilizadores com `notificar_alertas_alta = 1` |
| 29 | v2 | `e_validado_em` | `lote` | `1..1` | `auditoria_validacao` | `0..N` | Validação global (`ambito = 'Todos'`) regista uma entrada por lote |
| 30 | v2 | `solicita` | `utilizador` | `1..1` | `auditoria_validacao` | `0..N` | Utilizador autorizado que pediu a validação |

---

## 4. Decisões Tomadas nas Situações Não Especificadas (Secção 3 do Relatório)

1. **`loja` como especialização 1:1 de `empresa` e `cidade` em `empresa` (3FN):** nos ficheiros oficiais (`csv/fornecedores.csv` e `csv/lojas.csv`), as 5 lojas (`LIS01`..`AVE01`) constam nas 28 empresas com `tipo = 'Loja'`, GLN, NIPC, morada e exatamente a mesma `cidade`. Manter `cidade` apenas em `empresa` e os atributos exclusivos (`codigo_loja`, `responsavel`) em `loja` elimina redundância e evita divergências.
2. **Participação opcional `empresa (0..1) — (0..N) utilizador`:** de acordo com a Secção 4 do enunciado, apenas `Operador` e `GestorLoja` atuam em nome de uma empresa/loja; `Administrador` e `Consumidor` não estão associados a nenhuma entidade.
3. **Relacionamento N:M `evento` — `documento` (`acompanha`):** a inspeção de `csv/eventos.csv` revelou **58 documentos partilhados por 2 a 6 eventos** (guias `GR`, `CMR`, `BL`, avisos `RASFF`). A modelação N:M evita duplicar `data_emissao`, `entidade_emissora` e `hash_ficheiro` (preservando a 3FN) e origina a tabela associativa `evento_documento`.
4. **Atributos opcionais em `documento` para importação histórica:** `csv/eventos.csv` fornece apenas `documento_tipo` e `documento_ref` (sem `data_emissao`, `entidade_emissora` nem `hash_ficheiro`). Assim, esses campos são opcionais na tabela para suportar a carga histórica oficial, mantendo-se obrigatórios na associação de novos documentos pela Aplicação A (RF04).
5. **Receções e vendas como eventos selados + detalhes `rececao_loja` e `venda`:** para que `BAC-NOR-2026-001` apresente a cadeia completa «da captura à venda» no BookLedger, tanto receções (`Recepcao`) como vendas (`Venda`) são acontecimentos selados em `bloco`. Como `csv/eventos.csv` não traz coluna `quantidade` nas receções em loja, `rececao_loja.quantidade` é opcional no esquema (obrigatória na Aplicação B; a estratégia de cálculo de existências na carga inicial é documentada na implementação).
6. **`origem` e `destino` opcionais em eventos de `Transporte`:** embora o enunciado mencione origem e destino nos transportes, `csv/eventos.csv` inclui 6 leituras intermédias de temperatura durante o transporte (ex.: `SAL-NOR-2026-014` ordens 6–10) sem indicação de rota. Tornar `origem`/`destino` opcionais (preenchidos sempre que conhecidos ou propagados no carregamento) garante compatibilidade total sem perder a informação de rota.
7. **Produtor do lote pode ser `Transformador`:** em `csv/lotes.csv`, o lote `PRE-BEJ-2026-021` (Presunto de Beja) tem como entidade de origem uma empresa classificada como `Transformador` em `csv/fornecedores.csv`; por isso o relacionamento `produz` liga `empresa` (não apenas o subtipo `Produtor`) a `lote`.
8. **`produto.perecivel` como atributo derivado:** não existe coluna `perecivel` em `csv/produtos.csv`, mas a Secção 11 exige a regra de atraso > 24 h para produtos perecíveis. Deriva-se por critério explícito (`validade_dias <= 30`) e guarda-se em `produto` para eficiência de triggers e consultas.
9. **`certificacao` sem `data_emissao` obrigatória e sem lista fechada:** `csv/certificacoes.csv` omite `data_emissao` e inclui 14 designações reais até 27 caracteres (ex.: `DOP Queijo Serra da Estrela`, `GLOBALG.A.P. Aquacultura`); `nome_certificacao` suporta até 50 caracteres e `data_emissao` é opcional.
10. **`auditoria_validacao.id_bloco_falha` sem ligação rígida a `bloco`:** permite auditar lotes sem blocos (`SemBlocos`), eventos por selar (`EventoNaoSelado`) e preservar o registo de auditoria mesmo perante eliminação ilícita de blocos por um DBA.
11. **Temporalidade sem perda de histórico:** `historico_estado_lote` preserva todas as transições de estado do lote (evitando registos redundantes `Recolhido → Recolhido` face às 4 recolhas de `ALF-AND-2026-031`), `alerta` preserva o estado e resolução, `notificacao` regista o envio/leitura por utilizador, e `evento` + `bloco` são estritamente imutáveis (erros corrigidos apenas por novos eventos `Correcao`).
