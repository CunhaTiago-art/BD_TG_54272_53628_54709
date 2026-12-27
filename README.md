# Sistema de Rastreabilidade de Produtos — BookLedger

Projeto de **Bases de Dados (2026/2027)** — Licenciatura em Engenharia Informática, Departamento de Informática, Faculdade de Engenharia, **Universidade da Beira Interior (UBI)**.

Sistema de rastreabilidade de lotes alimentares numa rede de supermercados, desde a captura/produção até à venda em loja, selando cada acontecimento num livro-razão criptográfico imutável (**BookLedger** em Microsoft SQL Server 2019+ com aplicações cliente em Python/Tkinter).

---

## Estado do Projeto

- [x] **Fase 0 — Modelação Definitiva (`Diagramas/`):** DER conceptual em 3 versões (`v1` → `v3`) e Esquema Relacional Final em 3FN (**17 tabelas**, **31 FKs** incl. 3 compostas, **9 UKs compostas**).
- [x] **Fase 1 — Base Limpa (`csv/`):** Alinhamento a 100% com os 8 ficheiros CSV oficiais do Moodle (delimitador `;`, UTF-8, datas ISO `T`).
- [x] **Fase 2 — Base de Dados SQL Server (`sql/` + `loader/`):** Scripts `00` a `10` **validados em execução real em SQL Server 2022 e SQL Server 2025 Express** (`00_run_all.sql` sem erros, **14/14 cadeias `Valida`**, 4 *logins* das aplicações provisionados via `10_logins.sql`, 19 contas *seed* com hashes PBKDF2-HMAC-SHA256).
- [x] **Fase 3A / 4A — Elemento 1 (Concluído e Validado):** Camada comum mínima (`common/`), **Aplicação A** (`app_a_produtores/` — `RF02`, `RF03`, `RF04`, `RF05`, `RF08` com isolamento `RNF07` validado por AST) e **Testes Obrigatórios 1 e 5** (`tests/`) validados em execução real em SQL Server 2025 Express (incluindo idempotência do Teste 5).
- [x] **Fase 3B / 4B — Elemento 2:** **Aplicação B** (`app_b_lojas/` — `RF03`, `RF06`, `RF08`, `RF11`) e **Testes Obrigatórios 2 e 6**, executados em SQL Server 2022. Falta repetir no servidor da UBI.
- [x] **Fase 3B / 4B — Elemento 3:** **Aplicação C** (`app_c_consumidor_auditoria/` — `RF09`, `RF10`, `RF11` com `matplotlib`, `RF12` e ecrã de demonstração de fraude, com verificação do BookLedger em Python em `ledger.py`) e **Testes Obrigatórios 3 e 4**, executados em SQL Server 2022 (os 6 testes passam sobre a mesma BD). Falta repetir no servidor da UBI.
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
├── requirements.txt                       # Dependência Python do Elemento 1 (pyodbc)
├── config.example.ini                     # Modelo de configuração SQL Server + Operador (sem senhas)
├── common/                                # Camada comum reutilizável (RNF03 / RNF07)
│   ├── __init__.py
│   ├── db.py                              # Ligação pyodbc parametrizada (sql/windows + EXECUTE AS USER opcional)
│   ├── auth.py                            # PBKDF2-HMAC-SHA256 + SESSION_CONTEXT assinado
│   ├── validacao.py                       # Constantes oficiais, validadores GS1/ISO e leitor CSV ';' UTF-8
│   └── ui.py                              # Utilitários Tkinter/ttk e DialogoLogin (sem acesso à BD)
├── app_a_produtores/                      # Aplicação A — Produtores e Intermediários (Elemento 1)
│   ├── __init__.py
│   ├── __main__.py                        # Arranque: python -m app_a_produtores
│   ├── dados.py                           # Repositório SQL exclusivo rl_operador (consultas parametrizadas)
│   ├── logica.py                          # Regras de negócio (RF02–RF05, RF08)
│   └── ui.py                              # Interface Tkinter (5 separadores; RNF07: nunca importa dados.py)
├── app_b_lojas/                           # Aplicação B — Lojas (Elemento 2)
│   ├── __main__.py                        # Arranque: python -m app_b_lojas
│   ├── dados.py                           # Único módulo com SQL (role rl_gestor_loja)
│   ├── logica.py                          # Validações, avisos e regras da loja
│   └── ui.py                              # Interface Tkinter (5 separadores)
├── app_c_consumidor_auditoria/            # Aplicação C — Consumidor e Auditoria (Elemento 3)
│   ├── __main__.py                        # Arranque: python -m app_c_consumidor_auditoria
│   ├── dados.py                           # Único módulo com SQL (rl_consumidor, rl_admin e ligação [fraude])
│   ├── ledger.py                          # Verificação do BookLedger em Python (SHA-256 recalculado no cliente)
│   ├── logica.py                          # Login por perfil, validações, utilizadores e demonstração de fraude
│   └── ui.py                              # Interface Tkinter (1 separador Consumidor; 6 Administrador)
├── tests/                                 # Testes obrigatórios dos Elementos 1, 2 e 3
│   ├── _comum.py                          # Gestão de sessão Operador (credenciais via config.ini / env)
│   ├── teste1_importacao_eventos_com_erros.py
│   ├── teste5_correcao.py
│   ├── _comum_lojas.py                    # Gestão de sessão Gestor de Loja (Testes 2 e 6)
│   ├── teste2_alerta_quebra_frio.py
│   ├── teste6_venda_lote_recolhido.py
│   ├── _comum_app_c.py                    # Sessões Consumidor e Administrador (Testes 3 e 4)
│   ├── teste3_validacao_cadeia_valida.py
│   ├── teste4_fraude.py
│   └── unitarios_app_c.py                 # Testes unitários da App C (sem base de dados)
├── loader/
│   ├── gerar_sql_csv.py                   # Gera sql/08_dados_csv_oficiais.sql a partir de csv/
│   └── definir_passwords_seed.py          # Redefine o hash PBKDF2 local das 19 contas seed (sem senhas em claro)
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
    ├── 10_logins.sql                      # 4 logins SQL das aplicações para instância local (senhas via SQLCMD)
    └── 10_utilizadores_ubi.sql            # 4 utilizadores WITHOUT LOGIN + roles para servidor UBI (BD_PL1_01)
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
sqlcmd -S localhost\SQLEXPRESS -E -C -f 65001 -b -i 00_run_all.sql
```
*(Em `sqlcmd` com ODBC Driver 18 local, `-C` confia no certificado autoassinado da instância.)*

Depois, para criar os 4 *logins* SQL das aplicações (`app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor`) sem guardar palavras-passe em claro nos scripts (as 4 variáveis são obrigatórias; o script pode ser repetido para mudar as palavras-passe):

```powershell
sqlcmd -S localhost\SQLEXPRESS -E -C -f 65001 -b -i 10_logins.sql `
  -v PWD_ADMIN="SubstituirSenhaForte1!" `
     PWD_OPERADOR="SubstituirSenhaForte2!" `
     PWD_GESTOR="SubstituirSenhaForte3!" `
     PWD_CONSUMIDOR="SubstituirSenhaForte4!"
```

### 2. Palavra-Passe Local das 19 Contas *Seed* (Apps A, B e C)
As 19 contas *seed* em `sql/09_seed_complementar.sql` já trazem hashes `PBKDF2-HMAC-SHA256` válidos (200.000 iterações com *salt* único de 16 bytes), sem nenhuma palavra-passe em claro no repositório (`RNF03`). Para definir ou alterar localmente a palavra-passe de demonstração das 19 contas (ou de uma conta específica) na sua instância SQL Server:

```powershell
python loader/definir_passwords_seed.py
```
*(Pede a palavra-passe de forma oculta no terminal; aceita também `BOOKLEDGER_DEMO_PASSWORD` ou `--username op.pescasnorte`.)*

### 3. Regenerar o Script de Povoamento Oficial a partir de `csv/`
Sempre que os ficheiros em `csv/` sejam revistos:

```powershell
python loader/gerar_sql_csv.py
```

---

## Arranque Rápido — Aplicação A e Testes (Elemento 1)

### 1. Criar ambiente virtual e instalar `pyodbc`
A partir da pasta `TG/`:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

### 2. Configurar `config.ini` (ignorado pelo `.gitignore`)
```powershell
Copy-Item config.example.ini config.ini
```
Edite `config.ini` e escolha o modo de autenticação adequado à sua instância SQL Server:
- **`autenticacao = sql` (instância local em Mixed Mode)**: liga diretamente com `db_user = app_operador`, a respetiva `db_password` definida em `sql/10_logins.sql` (ou `BOOKLEDGER_DB_PWD_OPERADOR`) e `impersonate_user` vazio.
- **`autenticacao = windows` (SQLEXPRESS local Windows-only)**: liga via `Trusted_Connection=yes` e executa imediatamente `EXECUTE AS USER = N'app_operador'`, reduzindo a sessão para `is_dbo = 0` e aplicando os privilégios mínimos da *role* `rl_operador`.
- **`autenticacao = sql` com `impersonate_user` (Servidor da UBI — `BD_PL1_01`)**:
  1. Execute primeiro `sql/10_utilizadores_ubi.sql` na base de dados `BD_PL1_01` (cria de forma idempotente os 4 utilizadores `WITHOUT LOGIN` e associa-os às *roles* `rl_*`, sem alterar `sql/10_logins.sql`).
  2. No seu `config.ini` local (nunca enviar para o Git), configure o servidor da UBI e o login `db_owner` atribuído ao grupo, definindo `impersonate_user = app_operador` (validado contra a lista branca `app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor`) para que a ligação passe imediatamente a `is_dbo = 0` e `rl_operador = 1`:

```ini
[sqlserver]
driver = ODBC Driver 18 for SQL Server
servidor = <servidor_ubi>
porta = <porta_tcp_ou_vazio>
base_dados = BD_PL1_01
autenticacao = sql
encrypt = yes
trust_server_certificate = yes
timeout = 10

[operador]
db_user = User_BD_PL1_01
# Preencha apenas no config.ini local OU use a variável de ambiente BOOKLEDGER_DB_PWD_OPERADOR
db_password =
impersonate_user = app_operador
```

  3. Para atualizar localmente os hashes PBKDF2-HMAC-SHA256 das 19 contas *seed* em `BD_PL1_01`, basta executar `python loader/definir_passwords_seed.py` (reutiliza automaticamente o login `db_owner` configurado sem impersonação, ou aceita `--db-user User_BD_PL1_01` explicitamente).

Para os testes automáticos, indique em `[testes_operador]` a conta de aplicação (ex.: `op.gardunha`) ou use as variáveis de ambiente `BOOKLEDGER_APP_USER` e `BOOKLEDGER_APP_PASSWORD` (se `password` ficar vazia, os testes pedem-na de forma oculta no terminal).

### 3. Executar a Aplicação A e os Testes Obrigatórios 1 e 5
```powershell
# Abrir a Aplicação A (Produtores e Intermediários — Tkinter)
.\.venv\Scripts\python.exe -m app_a_produtores

# Teste Obrigatório 1 — Importação de csv/eventos_com_erros.csv (8 linhas inválidas)
.\.venv\Scripts\python.exe tests/teste1_importacao_eventos_com_erros.py

# Teste Obrigatório 5 — Correção por novo bloco Correcao (idempotente)
.\.venv\Scripts\python.exe tests/teste5_correcao.py
```

---

## Arranque Rápido — Aplicação B e Testes (Elemento 2)

Com o ambiente virtual e o `config.ini` da secção anterior, preencha também `[gestor_loja]` e `[testes_gestor_loja]` (ver `config.example.ini`). No servidor da UBI, use `db_user = User_BD_PL1_01` e `impersonate_user = app_gestor_loja`.

```powershell
# Abrir a Aplicação B (Lojas) com uma conta gestor.*, por exemplo gestor.lis01
python -m app_b_lojas

# Teste Obrigatório 2 — alerta de prioridade alta (SAL-NOR-2026-014) e tratamento
python tests/teste2_alerta_quebra_frio.py

# Teste Obrigatório 6 — venda do lote recolhido ALF-AND-2026-031 recusada
python tests/teste6_venda_lote_recolhido.py
```

O Teste 2 resolve o alerta existente, por isso só passa uma vez por cada povoamento da BD. Numa BD local pode repetir-se com `--gerar`, que provoca uma nova quebra de frio (acrescenta dois eventos selados, que não podem ser apagados).

---

## Arranque Rápido — Aplicação C e Testes (Elemento 3)

Preencha também `[consumidor]`, `[admin]`, `[fraude]`, `[testes_consumidor]` e `[testes_admin]` (ver `config.example.ini`) e instale o `matplotlib` (`pip install -r requirements.txt`). No servidor da UBI, use `db_user = User_BD_PL1_01` com `impersonate_user = app_consumidor` / `app_admin`; em `[fraude]`, o mesmo login **sem** `impersonate_user`.

```powershell
# Abrir a Aplicação C: entra como Consumidor (ex.: consumidor.ana) ou Administrador (ex.: admin)
python -m app_c_consumidor_auditoria

# Teste Obrigatório 3 — validação da cadeia válida do lote BAC-NOR-2026-001
python tests/teste3_validacao_cadeia_valida.py

# Teste Obrigatório 4 — fraude por alteração direta de um evento, detetada como cadeia comprometida
python tests/teste4_fraude.py

# Testes unitários da App C (não precisam de base de dados)
python tests/unitarios_app_c.py
```

- **Login:** a mesma janela serve os dois perfis. A conta entra com a ligação da sua role (`rl_consumidor` ou `rl_admin`), por isso cada perfil mantém os privilégios mínimos.
- **Verificação da cadeia:** a validação é feita no SQL Server (`sp_validar_lote`, registada na auditoria) e repetida em Python (`ledger.py`), que recalcula o SHA-256 de cada bloco sem usar o hash calculado pelo servidor.
- **Demonstração de fraude:** nem o perfil Administrador pode alterar eventos (`DENY` e trigger `trg_evento_imutavel`). O ecrã usa a ligação `[fraude]` (dono da BD) para desativar o trigger, alterar um evento e reativá-lo, mostrando que a validação deteta a alteração. O ecrã mostra o servidor, a base e o login da ligação `[fraude]` antes de alterar. O valor original é gravado em `~/.bookledger/fraude_pendente.json` **antes** da alteração; o botão **Repor** devolve-o e resolve os alertas gerados. Se a aplicação fechar a meio (mesmo de forma abrupta), propõe a reposição na próxima vez que for aberta. A alteração corre numa transação: se falhar, o trigger volta a ficar ativo.
- Os Testes 3 e 4 podem ser repetidos: o Teste 4 repõe sempre os valores originais, mesmo quando falha.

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
