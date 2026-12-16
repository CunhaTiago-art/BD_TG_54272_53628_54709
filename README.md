# Sistema de Rastreabilidade de Produtos — BookLedger

Projeto de **Bases de Dados (2026/2027)** — Licenciatura em Engenharia Informática, Departamento de Informática, Faculdade de Engenharia, **Universidade da Beira Interior (UBI)**.

Sistema de rastreabilidade de lotes alimentares numa rede de supermercados, desde a captura/produção até à venda em loja, selando cada acontecimento num livro-razão criptográfico imutável (**BookLedger** em Microsoft SQL Server 2019+ com aplicações cliente em Python/Tkinter).

---

## Estado do Projeto

- [x] **Fase 0 — Modelação Definitiva (`Diagramas/`):** DER conceptual em 3 versões (`v1` → `v3`) e Esquema Relacional Final em 3FN (**17 tabelas**, **31 FKs** incl. 3 compostas, **9 UKs compostas**).
- [x] **Fase 1 — Base Limpa (`csv/`):** Alinhamento a 100% com os 8 ficheiros CSV oficiais do Moodle (delimitador `;`, UTF-8, datas ISO `T`).
- [x] **Fase 2 — Base de Dados SQL Server (`sql/` + `loader/gerar_sql_csv.py`):** Scripts `00` a `09` prontos e validados estaticamente (BookLedger SHA-256 determinístico, segurança com 4 *roles*, triggers de imutabilidade/alertas/notificações, 6 vistas obrigatórias + estatísticas, 21 índices idempotentes, povoamento oficial + 19 contas *seed*).
- [ ] **Fase 3 — Aplicações Python/Tkinter (`common/`, `loader/`, `app_a_*`, `app_b_*`, `app_c_*`):** Camada partilhada, carregador de dados de referência (`RF01`) e Apps A, B e C com separação rigorosa UI → Lógica → Dados (`RNF07`).
- [ ] **Fase 4 — Os 6 Testes Obrigatórios (`tests/`):** Testes automatizados e idempotentes sobre os dados oficiais.
- [ ] **Fase 5 — Relatório Final (LaTeX) e Empacotamento Moodle.**

> Para o detalhe técnico completo (assinaturas de todas as UDFs, *stored procedures*, *triggers* e vistas), consulta [CONTEXTO_NOVO.md](CONTEXTO_NOVO.md) e [PROGRESSO.md](PROGRESSO.md).

---

## Estrutura do Repositório

```text
.
├── README.md                              # Este documento
├── CONTEXTO_NOVO.md                       # Contexto limpo e contrato técnico completo
├── PROGRESSO.md                           # Registo detalhado de marcos e validações
├── CONTEXTO.md                            # Especificação oficial + auditoria inicial
├── enunciado.pdf                          # Enunciado oficial (Versão 2, 2026-11-21)
├── Plano de Divisão de Trabalho - BookLedger.pdf
├── csv/                                   # 8 ficheiros CSV oficiais do Moodle
│   ├── produtos.csv                       # 14 produtos, 7 categorias
│   ├── fornecedores.csv                   # 28 empresas (23 fornecedores/interm. + 5 lojas)
│   ├── certificacoes.csv                  # 24 certificações
│   ├── lojas.csv                          # 5 lojas (LIS01, COI01, COV01, VIS01, AVE01)
│   ├── lotes.csv                          # 14 lotes (incl. BAC-NOR-2026-001, SAL-NOR-2026-014, ALF-AND-2026-031)
│   ├── eventos.csv                        # 355 eventos (44 receções em loja, 82 vendas, 1 correção, 4 recolhas)
│   ├── vendas.csv                         # 82 vendas (correspondência 1-a-1 com eventos Venda)
│   └── eventos_com_erros.csv              # 8 linhas inválidas (Teste 1)
├── Diagramas/                             # Modelação ERDPlus + documentação
│   ├── der_v1_nucleo.erdplus
│   ├── der_v2_bookledger_alertas.erdplus
│   ├── der_v3_final.erdplus
│   ├── esquema_relacional_final.erdplus
│   ├── gerar_erdplus.py
│   ├── der.md
│   └── esquema_relacional.md
├── loader/
│   ├── gerar_sql_csv.py                   # Gera sql/08_dados_csv_oficiais.sql a partir de csv/
│   └── definir_passwords_seed.py          # Define o hash PBKDF2 local das 19 contas seed (sem passwords em claro)
└── sql/                                   # Scripts definitivos T-SQL (SQL Server 2019+)
    ├── 00_run_all.sql                     # Script mestre SQLCMD (executa 01 -> 09)
    ├── 01_criar_bd_e_tabelas.sql          # BD UTF-8 + 17 tabelas domínio + 9 técnicas
    ├── 02_funcoes.sql                     # 11 UDFs (GS1/NIPC, sessão HMAC, SHA-256, validação, alertas)
    ├── 03_procedures.sql                  # 23 Stored Procedures transacionais e importação CSV
    ├── 04_triggers.sql                    # 8 Triggers (imutabilidade, bloqueio recolha, alertas, notificações)
    ├── 05_vistas.sql                      # 25 Vistas (6 obrigatórias, estatísticas Sec. 12, isolamento por perfil)
    ├── 06_indices.sql                     # 21 Índices idempotentes (RNF05)
    ├── 07_seguranca.sql                   # 4 Roles (rl_admin, rl_operador, rl_gestor_loja, rl_consumidor)
    ├── 08_dados_csv_oficiais.sql          # Povoamento oficial gerado de csv/
    ├── 09_seed_complementar.sql           # 19 utilizadores PBKDF2, metadados docs, alertas, notificações e auditoria
    └── 10_logins.sql                      # 4 logins SQL das aplicações (palavras-passe via variáveis SQLCMD)
```

---

## Arranque Rápido — Base de Dados SQL Server

### Pré-requisitos
- Microsoft SQL Server 2019+ (suporte nativo a colação UTF-8 `Latin1_General_100_CI_AS_SC_UTF8`)
- `sqlcmd` (ou SSMS em **SQLCMD Mode**)
- Python 3.10+ (apenas para regenerar `08_dados_csv_oficiais.sql` ou correr as aplicações)

### 1. Criar e Povoar a Base de Dados de Raiz
A partir da pasta `sql/`:

```powershell
cd sql
sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 00_run_all.sql
```

Depois, para criar os 4 *logins* SQL das aplicações (`app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor`) sem guardar palavras-passe em claro nos scripts (as 4 variáveis são obrigatórias; o script pode ser repetido para mudar as palavras-passe):

```powershell
sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 10_logins.sql `
  -v PWD_ADMIN="SubstituirSenhaForte1!" `
     PWD_OPERADOR="SubstituirSenhaForte2!" `
     PWD_GESTOR="SubstituirSenhaForte3!" `
     PWD_CONSUMIDOR="SubstituirSenhaForte4!"
```

### 2. Definir a Palavra-Passe Local das 19 Contas *Seed* (Apps A, B e C)
Como o repositório nunca guarda palavras-passe em claro (`RNF03`), cada colega pode definir em 1 comando a palavra-passe de demonstração local (guardada apenas como hash PBKDF2-HMAC-SHA256 único por conta na sua instância SQL Server):

```powershell
python loader/definir_passwords_seed.py
```
*(Pede a palavra-passe de forma oculta no terminal, ou aceita `BOOKLEDGER_DEMO_PASSWORD` / `--username op.pescasnorte`.)*

### 3. Regenerar o Script de Povoamento Oficial a partir de `csv/`
Sempre que os ficheiros em `csv/` sejam revistos:

```powershell
python loader/gerar_sql_csv.py
```

---

## Arquitetura da Base de Dados e BookLedger

### Modelo Relacional (3FN)
- **17 tabelas de domínio (`snake_case`, PKs `INT IDENTITY(1,1)`):** `categoria`, `produto`, `empresa`, `loja`, `certificacao`, `utilizador`, `lote`, `historico_estado_lote`, `evento`, `documento`, `evento_documento` (N:M), `rececao_loja`, `venda`, `bloco`, `alerta`, `notificacao`, `auditoria_validacao`.
- **31 chaves estrangeiras** (incluindo 3 compostas em `bloco(id_evento, id_lote)`, `rececao_loja(id_evento, tipo_evento)` e `venda(id_evento, tipo_evento)`) e **9 chaves únicas compostas**.
- **9 tabelas técnicas:** 7 tabelas `stg_*` alinhadas exatamente aos cabeçalhos de `csv/`, `erro_importacao` e `segredo_sessao`.

### Fórmula Determinística do BookLedger (`dbo.fn_calcular_hash`)
```text
SHA-256( id_lote | id_evento | tipo_evento | id_empresa | localizacao | data_hora | temperatura | hash_anterior | valor_aleatorio )
```
- Texto em `VARCHAR(MAX)` sob colação UTF-8, data/hora ISO `126` (`YYYY-MM-DDTHH:MM:SS`), temperatura `DECIMAL(6,2)` (`0.00` normalizado ou `'NULL'`), bloco génese com 64 zeros e saída hexadecimal em maiúsculas (`CHAR(64)`).
- Selagem atómica (`evento` + `bloco` na mesma transação) com bloqueio exclusivo por lote via `sp_getapplock`.
- Imutabilidade garantida por *triggers* `INSTEAD OF UPDATE, DELETE` em `bloco` e `evento` + `DENY` para todas as *roles* de aplicação.
- Validação em `dbo.fn_validar_lote` a partir de `evento LEFT JOIN bloco`, detetando `SemBlocos`, `EventoNaoSelado`, `EncadeamentoQuebrado` e `CadeiaComprometida`.

### Dados Oficiais Carregados (`08_dados_csv_oficiais.sql` + `09_seed_complementar.sql`)

| Tabela | Registos | Notas |
|---|---:|---|
| `categoria` / `produto` | 7 / 14 | EAN-13 GS1 validado; `perecivel` derivado (`validade_dias <= 30`) |
| `empresa` / `loja` | 28 / 5 | 23 fornecedores/intermediários + 5 lojas (`LIS01..AVE01`) |
| `certificacao` | 24 | Sem lista fechada; `data_emissao = NULL` |
| `lote` | 14 | Inclui `BAC-NOR-2026-001`, `SAL-NOR-2026-014` e `ALF-AND-2026-031` |
| `evento` / `bloco` | 355 / 355 | 44 receções em loja, 82 vendas, 1 correção, 4 recolhas |
| `venda` | 82 | Associação 1-a-1 aos eventos `Venda` sem duplicar blocos |
| `documento` / `evento_documento` | 184 / 294 | 58 documentos partilhados (relação N:M) |
| `utilizador` | 19 | 2 Admin, 10 Operadores (GLNs reais), 5 Gestores (`LIS01..AVE01`), 2 Consumidores (PBKDF2-HMAC-SHA256) |

### Perfis, Roles e Contas Seed

| Perfil | Role SQL | Contas de Demonstração (`09_seed_complementar.sql`) |
|---|---|---|
| **Administrador** | `rl_admin` | `admin`, `auditor.qualidade` |
| **Operador / Fornecedor** | `rl_operador` | `op.gardunha`, `op.queijaria`, `op.pescasnorte`, `op.gafanha`, `op.fjordlaks`, `op.nordlys`, `op.transfrio`, `op.logcentro`, `op.mirandes`, `op.hortalizas` |
| **Gestor de Loja** | `rl_gestor_loja` | `gestor.lis01`, `gestor.coi01`, `gestor.cov01`, `gestor.vis01`, `gestor.ave01` |
| **Consumidor** | `rl_consumidor` | `consumidor.ana`, `consumidor.joao` |

*(Palavras-passe nunca são armazenadas em claro na base de dados nem no repositório — apenas hash PBKDF2-HMAC-SHA256 de 200.000 iterações com salt único por conta.)*

---

## Divisão de Trabalho (Grupo de 3 Elementos)

| Elemento | Aplicação e Perfil | Funcionalidades (`RF`) | Testes Obrigatórios |
|---|---|---|---|
| **Elemento 1** | **App A — Produtores e Intermediários** (`rl_operador`) | Lotes (`RF02`), Eventos/BookLedger (`RF03`), Correções e Documentos N:M (`RF04`), Importação CSV com pré-visualização e relatório de erros (`RF05`), Alertas e Notificações (`RF08`) | **Teste 1** (`eventos_com_erros.csv`) · **Teste 5** (`Correcao`) |
| **Elemento 2** | **App B — Lojas** (`rl_gestor_loja`) | Receções e Vendas com controlo de existências e bloqueio de recolhidos (`RF03`, `RF06`), Alertas e Notificações (`RF08`), Estatísticas da loja (`RF11`) | **Teste 2** (`SAL-NOR-2026-014`) · **Teste 6** (`ALF-AND-2026-031`) |
| **Elemento 3** | **App C — Consumidor e Auditoria** (`rl_consumidor` / `rl_admin`) | Rastreabilidade por lote/EAN (`RF09`), Validação de cadeias e Auditoria (`RF10`), Estatísticas globais + `matplotlib` (`RF11`), Utilizadores (`RF12`), Demonstração de fraude | **Teste 3** (`BAC-NOR-2026-001`) · **Teste 4** (Fraude) |

---

## Documentação Complementar

- [CONTEXTO_NOVO.md](CONTEXTO_NOVO.md) — Contrato completo e atualizado da pasta limpa (tabelas, UDFs, SPs, vistas e *roles*).
- [PROGRESSO.md](PROGRESSO.md) — Histórico de marcos concluídos e validações executadas.
- [Diagramas/der.md](Diagramas/der.md) — Evolução do DER conceptual (`v1` → `v3`) e decisões de modelação.
- [Diagramas/esquema_relacional.md](Diagramas/esquema_relacional.md) — Esquema relacional em 3FN, 9 UKs compostas e justificação das desnormalizações.
