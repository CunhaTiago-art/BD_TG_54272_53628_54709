# BookLedger — Rastreabilidade de Produtos numa Rede de Supermercados

Trabalho prático de **Bases de Dados (2026/2027)** · Licenciatura em Engenharia Informática · Departamento de Informática, Faculdade de Engenharia, **Universidade da Beira Interior**.

O sistema acompanha cada lote de produto alimentar desde a captura ou produção até à venda em loja. Cada acontecimento fica selado no **BookLedger**, um livro-razão inspirado em *blockchain* (SHA-256 encadeado por lote), que torna qualquer alteração detetável. Assenta em **Microsoft SQL Server** e em três aplicações cliente em **Python + Tkinter**.

- **Enunciado:** [`docs/enunciado.pdf`](docs/enunciado.pdf) (versão 2, 21/11/2026).
- **Plano de divisão de trabalho:** [`docs/Plano de Divisão de Trabalho - BookLedger.pdf`](<docs/Plano de Divisão de Trabalho - BookLedger.pdf>).
- **Modelação conceptual e relacional:** [`Diagramas/der.md`](Diagramas/der.md) e [`Diagramas/esquema_relacional.md`](Diagramas/esquema_relacional.md).

---

## Índice

1. [Estado do projeto](#estado-do-projeto)
2. [Estrutura do repositório](#estrutura-do-repositório)
3. [Pré-requisitos](#pré-requisitos)
4. [Instalação e arranque](#instalação-e-arranque)
5. [As três aplicações](#as-três-aplicações)
6. [Testes](#testes)
7. [Entrega no Moodle (ponto 5)](#entrega-no-moodle-ponto-5)
8. [Arquitetura da base de dados e BookLedger](#arquitetura-da-base-de-dados-e-bookledger)
9. [Divisão de trabalho](#divisão-de-trabalho)
10. [Documentação](#documentação)

---

## Estado do projeto

- [x] **Modelação:** DER conceptual em 3 versões e esquema relacional final em 3FN, com 17 tabelas, 31 chaves estrangeiras (3 compostas) e 9 chaves únicas compostas (`Diagramas/`).
- [x] **Dados:** os 8 CSV oficiais do Moodle (`csv/`), carregados sem alterações.
- [x] **Base de dados:** scripts `00` a `10` (`sql/`). Criam e povoam a base de raiz sem erros, com as 14 cadeias válidas. Testados em SQL Server 2022 e 2025 Express.
- [x] **Aplicação A — Produtores e Intermediários** e **Testes 1 e 5** (Elemento 1).
- [x] **Aplicação B — Lojas** e **Testes 2 e 6** (Elemento 2).
- [x] **Aplicação C — Consumidor e Auditoria** e **Testes 3 e 4** (Elemento 3).
- [x] **Terminar Sessão:** disponível nas 3 aplicações (fecha a janela principal e regressa ao ecrã de login).
- [x] **Os 6 testes obrigatórios** (SQL Server 2022) e os **17 testes unitários** passam; as 3 aplicações foram testadas contra a BD da UBI (`BD_PL1_01`).
- [x] **Ferramentas e artefactos de entrega** (`entrega/`): regras R1–R4 verificadas; `bd.sql`, `app.zip` (59 ficheiros), `rel.pdf` (80 páginas, Cap. 11 assinado pelos três) e `SHA256SUMS.txt` prontos.
- [ ] **Submissão no Moodle** até 3 de janeiro de 2027, às 23h59.

---

## Estrutura do repositório

A raiz tem apenas o código e a configuração. A documentação está em `docs/`.

```text
.
├── README.md                          # Este documento
├── config.example.ini                 # Modelo do config.ini (sem palavras-passe)
├── requirements.txt                   # pyodbc e matplotlib
├── .gitignore                         # Exclui config.ini, CREDENCIAIS_LOCAIS.md, CONTAS_APPS.txt, .env, .venv/, dist/, __pycache__/
│
├── app_a_produtores/                  # Aplicação A — Produtores e Intermediários (Elemento 1)
│   ├── __main__.py                    #   python -m app_a_produtores
│   ├── dados.py                       #   Único módulo com SQL (role rl_operador)
│   ├── logica.py                      #   Regras de negócio (RF02–RF05, RF08)
│   ├── ui.py                          #   Interface Tkinter (5 separadores + Terminar Sessão)
│   └── Makefile                       #   Atalhos Linux (setup, config, check-db, run, test)
├── app_b_lojas/                       # Aplicação B — Lojas (Elemento 2)
│   ├── __main__.py                    #   python -m app_b_lojas
│   ├── dados.py                       #   Único módulo com SQL (role rl_gestor_loja)
│   ├── logica.py                      #   Validações e regras da loja (RF03, RF06, RF08, RF11)
│   ├── ui.py                          #   Interface Tkinter (5 separadores + Terminar Sessão)
│   └── Makefile                       #   Atalhos Linux (setup, config, check-db, run, test)
├── app_c_consumidor_auditoria/        # Aplicação C — Consumidor e Auditoria (Elemento 3)
│   ├── __main__.py                    #   python -m app_c_consumidor_auditoria
│   ├── dados.py                       #   Único módulo com SQL (rl_consumidor, rl_admin e ligação [fraude])
│   ├── ledger.py                      #   Verificação do BookLedger em Python (SHA-256 recalculado no cliente)
│   ├── logica.py                      #   Login por perfil, validação, utilizadores e demonstração de fraude
│   ├── ui.py                          #   Interface Tkinter (Consumidor: 1 separador; Admin: 6 + Terminar Sessão)
│   └── Makefile                       #   Atalhos Linux (setup, config, check-db, run, test)
├── common/                            # Camada comum às três aplicações
│   ├── db.py                          #   Ligação pyodbc parametrizada (SQL/Windows, EXECUTE AS USER)
│   ├── auth.py                        #   PBKDF2-HMAC-SHA256 e sessão assinada (SESSION_CONTEXT)
│   ├── validacao.py                   #   Constantes do domínio, validadores GS1/ISO e leitor de CSV
│   └── ui.py                          #   Utilitários Tkinter, janela de login e confirmação de terminar sessão
│
├── csv/                               # 8 CSV oficiais do Moodle (';', UTF-8)
│   ├── produtos.csv · fornecedores.csv · certificacoes.csv · lojas.csv
│   ├── lotes.csv · eventos.csv · vendas.csv
│   └── eventos_com_erros.csv          #   8 linhas inválidas (Teste 1)
├── sql/                               # Base de dados (SQL Server 2019+)
│   ├── 00_run_all.sql                 #   Script mestre (corre 01 a 09)
│   ├── 01_criar_bd_e_tabelas.sql      #   Base de dados e 26 tabelas (17 de domínio + 9 técnicas)
│   ├── 02_funcoes.sql                 #   11 funções (GS1, NIPC, sessão, hash SHA-256, validação, alertas)
│   ├── 03_procedures.sql              #   23 stored procedures
│   ├── 04_triggers.sql                #   8 triggers (imutabilidade, recolhas, alertas, notificações)
│   ├── 05_vistas.sql                  #   25 vistas (6 obrigatórias, estatísticas, isolamento por perfil)
│   ├── 06_indices.sql                 #   21 índices (RNF05)
│   ├── 07_seguranca.sql               #   4 roles com privilégios mínimos
│   ├── 08_dados_csv_oficiais.sql      #   Povoamento gerado a partir de csv/
│   ├── 09_seed_complementar.sql       #   19 utilizadores, documentos, alertas, notificações e auditoria
│   ├── 10_logins.sql                  #   4 logins das aplicações (instância local)
│   ├── 10_utilizadores_ubi.sql        #   4 utilizadores WITHOUT LOGIN (servidor da UBI)
│   └── Ordem para meter na BD.png     #   Ordem de execução dos scripts
├── loader/
│   ├── gerar_sql_csv.py               #   Gera sql/08_dados_csv_oficiais.sql a partir de csv/
│   └── definir_passwords_seed.py      #   Define a palavra-passe das 19 contas de demonstração
├── tests/                             # Testes obrigatórios (secção 13) e unitários
│   ├── _comum.py · _comum_lojas.py · _comum_app_c.py      # Sessões de teste por perfil
│   ├── teste1_importacao_eventos_com_erros.py             # Aplicação A
│   ├── teste2_alerta_quebra_frio.py                       # Aplicação B
│   ├── teste3_validacao_cadeia_valida.py                  # Aplicação C
│   ├── teste4_fraude.py                                   # Aplicação C
│   ├── teste5_correcao.py                                 # Aplicação A
│   ├── teste6_venda_lote_recolhido.py                     # Aplicação B
│   └── unitarios_app_c.py                                 # 17 testes sem base de dados
├── entrega/                           # Ponto 5 do plano: entrega, integridade e confirmação
│   ├── verificar_regras.py            #   17 tabelas, SQL parametrizado, sem palavras-passe, RNF07
│   ├── gerar_entrega.py               #   Gera os 3 ficheiros do Moodle em dist/ (ou --saida entrega)
│   ├── a53628-a54272-a54709-bd.sql    #   Script único da base de dados (pronto a submeter)
│   ├── a53628-a54272-a54709-app.zip   #   Código-fonte das aplicações (pronto a submeter)
│   ├── a53628-a54272-a54709-rel.pdf   #   Relatório em PDF (80 páginas, Cap. 11 assinado)
│   ├── SHA256SUMS.txt                 #   Hashes SHA-256 dos artefactos de entrega
│   ├── cap11_declaracao_ia.tex        #   Rascunho do capítulo 11 (declaração de IA)
│   └── README.md                      #   Lista de verificação final e folha de confirmação
├── Diagramas/                         # Modelação conceptual e relacional
│   ├── der.md                         #   Evolução do DER (v1 → v3) e decisões de modelação
│   ├── esquema_relacional.md          #   Esquema relacional final (3FN) e restrições
│   ├── der_v1_nucleo.erdplus · der_v2_bookledger_alertas.erdplus · der_v3_final.erdplus
│   ├── esquema_relacional_final.erdplus
│   ├── Explicação dos Diagramas.png
│   └── gerar_erdplus.py               #   Regenera os 4 ficheiros .erdplus
├── relatorio/                         # Figuras e scripts do relatório LaTeX
│   ├── figuras/                       #   der_v1.pdf, der_v2.pdf, der_v3.pdf, esquema_relacional.pdf
│   └── scripts/gerar_diagramas_erdplus.py
└── docs/                              # Enunciado, plano de trabalho e referências
    ├── enunciado.pdf
    ├── Plano de Divisão de Trabalho - BookLedger.pdf
    └── referencias/                   #   Exemplos de relatórios (de outros trabalhos)
```

Cada elemento pode ter também uma pasta **`Moodle/`** local com o material dado pelo professor (enunciado, CSV, exemplo de aplicação e capturas de acesso ao servidor). Essa pasta é **ignorada pelo Git**, porque inclui credenciais e um executável. A aplicação usa sempre os CSV de `csv/`, que são iguais aos do Moodle.

---

## Pré-requisitos

- **Microsoft SQL Server 2019 ou superior** (precisa da colação UTF-8 `Latin1_General_100_CI_AS_SC_UTF8`), com o `sqlcmd` (ou o SSMS em **SQLCMD Mode**).
- **ODBC Driver 18 for SQL Server** (ou 17).
- **Python 3.10 ou superior**, com Tkinter.

---

## Instalação e arranque

Todos os comandos correm **a partir da raiz do repositório**, exceto quando se indica a pasta `sql/`.

### 1. Ambiente Python

**Windows (PowerShell):**

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

**Linux:**

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
```

No Ubuntu, instala primeiro o `python3-venv`, o `python3-tk` e o `msodbcsql18`, a partir do repositório da Microsoft.

### 2. Criar e povoar a base de dados

A partir da pasta `sql/` (atenção: **apaga e recria** a base `RastreabilidadeBD`):

```powershell
sqlcmd -S localhost\SQLEXPRESS -E -C -f 65001 -b -i 00_run_all.sql
```

`-C` confia no certificado autoassinado da instância local. Com um login SQL, usa `-U sa` em vez de `-E`.

### 3. Logins das aplicações

As 4 palavras-passe são obrigatórias e nunca ficam escritas nos scripts. O script pode ser repetido para as alterar.

```powershell
sqlcmd -S localhost\SQLEXPRESS -E -C -f 65001 -b -i 10_logins.sql `
  -v PWD_ADMIN="<forte_1>" PWD_OPERADOR="<forte_2>" PWD_GESTOR="<forte_3>" PWD_CONSUMIDOR="<forte_4>"
```

O script cria `app_admin`, `app_operador`, `app_gestor_loja` e `app_consumidor`, cada um com a sua role (`rl_*`).

### 4. `config.ini`

Copia `config.example.ini` para `config.ini` e preenche-o. O `config.ini` é ignorado pelo Git. As palavras-passe também podem ser passadas por variáveis de ambiente, por exemplo `BOOKLEDGER_DB_PWD_OPERADOR`.

| Secção | Para quê |
|---|---|
| `[sqlserver]` | Servidor, porta, base de dados e modo de autenticação |
| `[operador]`, `[gestor_loja]`, `[consumidor]`, `[admin]` | Ligação de cada aplicação ou perfil, com a sua role |
| `[fraude]` | Login **dono da BD**, só para o ecrã de demonstração de fraude e o Teste 4 |
| `[testes_operador]`, `[testes_gestor_loja]`, `[testes_consumidor]`, `[testes_admin]` | Contas de aplicação usadas pelos testes |

Há três modos de autenticação:

- **`autenticacao = sql` (instância local em Mixed Mode):** cada secção usa o seu login (`app_operador`, ...) e o `impersonate_user` fica vazio.
- **`autenticacao = windows` (SQLEXPRESS só com Windows Authentication):** liga com `Trusted_Connection` e faz logo `EXECUTE AS USER` para o utilizador da role.
- **Servidor da UBI (`BD_PL1_01`):**
  1. Corre primeiro `sql/10_utilizadores_ubi.sql` nessa base.
  2. Em cada secção, usa `db_user = User_BD_PL1_01` e `impersonate_user` com o utilizador da role (`app_operador`, `app_gestor_loja`, `app_consumidor` ou `app_admin`).
  3. Em `[fraude]`, usa o mesmo login **sem** `impersonate_user`.

  A ligação fica com `is_dbo = 0` e com os privilégios mínimos da role.

### 5. Palavras-passe das contas de demonstração

As 19 contas do `09_seed_complementar.sql` só guardam o hash PBKDF2-HMAC-SHA256 (200 000 iterações, *salt* de 16 bytes). Para definir a palavra-passe de demonstração na tua instância:

```powershell
python loader/definir_passwords_seed.py
```

A palavra-passe é pedida no terminal, sem aparecer. O script também aceita `BOOKLEDGER_DEMO_PASSWORD` ou `--username <conta>`. Para uma instância com login SQL: `--servidor localhost --porta 1433 --db-user sa`.

### 6. Regenerar o povoamento (só se os CSV mudarem)

```powershell
python loader/gerar_sql_csv.py
```

---

## As três aplicações

| Aplicação | Comando | Conta de demonstração | O que faz |
|---|---|---|---|
| **A — Produtores e Intermediários** | `python -m app_a_produtores` | `op.gardunha` | Lotes da empresa (RF02); eventos selados no BookLedger (RF03); correções e documentos (RF04); importação de CSV com pré-visualização e relatório de erros (RF05); alertas e notificações (RF08) |
| **B — Lojas** | `python -m app_b_lojas` | `gestor.lis01` | Receções e vendas com controlo de existências e recusa de lotes recolhidos (RF03, RF06); alertas e notificações (RF08); estatísticas da loja (RF11) |
| **C — Consumidor e Auditoria** | `python -m app_c_consumidor_auditoria` | `consumidor.ana` ou `admin` | Pesquisa por código ou EAN, com cronologia, origem, empresas e certificações (RF09); validação de um lote ou de todos, com auditoria (RF10); estatísticas globais com gráfico matplotlib (RF11); utilizadores (RF12); demonstração de fraude |

**Notas sobre as aplicações:**

- **Terminar Sessão:** disponível nas 3 aplicações; encerra a sessão atual (`SESSION_CONTEXT`) e volta a apresentar o ecrã de login sem fechar o processo.
- **Makefiles (Linux):** cada aplicação (`app_a_produtores/`, `app_b_lojas/` e `app_c_consumidor_auditoria/`) inclui um `Makefile` com `make setup`, `make config`, `make check-db`, `make run` e `make test` (`make help` lista todos os alvos). O Microsoft ODBC Driver 18 e o SQL Server têm de estar instalados/configurados à parte.
- **Login na Aplicação C:** a mesma janela serve os dois perfis, e cada conta entra com a ligação da sua role (`rl_consumidor` ou `rl_admin`).
- **Verificação da cadeia:** é feita no SQL Server (`sp_validar_lote`, que fica na auditoria) e repetida em Python (`ledger.py`), que recalcula o SHA-256 sem usar o hash do servidor.
- **Demonstração de fraude:** nem o perfil Administrador pode alterar eventos (`DENY` e trigger `trg_evento_imutavel`). O ecrã usa a ligação `[fraude]` para desativar o trigger, alterar um evento e reativá-lo, tudo numa só transação, e mostra a deteção.
  - Antes de alterar, mostra o servidor, a base e o login, e grava o valor original em `~/.bookledger/fraude_pendente.json`.
  - O botão **Repor** devolve o valor original e resolve os alertas gerados.
  - Se a aplicação fechar a meio, propõe a reposição na próxima abertura.

---

## Testes

Os testes obrigatórios da secção 13 do enunciado correm contra o SQL Server, com as ligações e contas do `config.ini`. Se faltar alguma palavra-passe, é pedida no terminal.

```powershell
python tests/teste1_importacao_eventos_com_erros.py
python tests/teste2_alerta_quebra_frio.py
python tests/teste3_validacao_cadeia_valida.py
python tests/teste4_fraude.py
python tests/teste5_correcao.py
python tests/teste6_venda_lote_recolhido.py
python tests/unitarios_app_c.py
```

| Teste | Aplicação | O que prova | Pode repetir-se? |
|---|---|---|---|
| **1** | A | Importação de `eventos_com_erros.csv`: as 8 linhas inválidas são rejeitadas, com os motivos | Sim |
| **2** | B | Alerta de prioridade alta (quebra de frio do `SAL-NOR-2026-014`) e o seu tratamento | Só uma vez por povoamento; `--gerar` cria uma nova quebra (só numa BD local, porque acrescenta 2 eventos selados) |
| **3** | C | Cadeia válida do `BAC-NOR-2026-001`, no servidor e em Python; o consumidor não consegue escrever; o registo fica na auditoria | Sim (acrescenta auditoria) |
| **4** | C | Fraude por alteração direta de um evento, detetada como cadeia comprometida no bloco certo; erro a meio da alteração; fecho a meio com reposição | Sim (repõe sempre os valores); usa a ligação `[fraude]` |
| **5** | A | Correção por um novo bloco `Correcao`, mantendo o evento original | Sim (acrescenta 1 bloco de correção por execução) |
| **6** | B | Venda do lote recolhido `ALF-AND-2026-031` recusada pela aplicação, pelo trigger e pelas permissões | Sim |
| **Unitários** | C | `ledger.py`, validações, ficheiro de alterações pendentes e estatísticas | Sim (sem BD) |

> Os Testes 2, 4 e 5 escrevem na base de dados. **Não os corras na base partilhada da UBI** sem combinar com o grupo.

---

## Entrega no Moodle (ponto 5)

```powershell
python entrega/verificar_regras.py
python entrega/gerar_entrega.py --relatorio <caminho>/relatorio.pdf
```

- **`verificar_regras.py`** confirma as regras de desenvolvimento do plano:
  - R1: os nomes exatos das 17 tabelas;
  - R2: SQL sempre parametrizado;
  - R3: nenhuma palavra-passe em claro no Git;
  - R4: nenhuma `ui.py` importa a camada de dados.
- **`gerar_entrega.py`** corre essa verificação e cria em `dist/` (ignorado pelo Git) os três ficheiros, com os números de aluno por ordem crescente, e um `SHA256SUMS.txt`:
  - `a53628-a54272-a54709-bd.sql`: script único, corre sem SQLCMD Mode;
  - `a53628-a54272-a54709-app.zip`: só código-fonte;
  - `a53628-a54272-a54709-rel.pdf`.

  Para um ensaio sem relatório, usa `--sem-relatorio`.

A lista de verificação final e a folha de confirmação estão em [`entrega/README.md`](entrega/README.md).

---

## Arquitetura da base de dados e BookLedger

### Modelo relacional (3FN)

- **17 tabelas de domínio:** `categoria`, `produto`, `empresa`, `loja`, `certificacao`, `utilizador`, `lote`, `historico_estado_lote`, `evento`, `documento`, `evento_documento` (N:M), `rececao_loja`, `venda`, `bloco`, `alerta`, `notificacao` e `auditoria_validacao`. Todas usam chaves primárias `INT IDENTITY(1,1)`.
- **31 chaves estrangeiras:** 3 são compostas, em `bloco(id_evento, id_lote)`, `rececao_loja(id_evento, tipo_evento)` e `venda(id_evento, tipo_evento)`.
- **9 chaves únicas compostas.**
- **9 tabelas técnicas:** 7 `stg_*` (as de carregamento dos CSV), `erro_importacao` e `segredo_sessao`.

### Hash de cada bloco (`dbo.fn_calcular_hash`)

```text
SHA-256( id_lote | id_evento | tipo_evento | id_empresa | localizacao | data_hora | temperatura | hash_anterior | valor_aleatorio )
```

- **Formato fixo:** texto em UTF-8; data/hora ISO (`AAAA-MM-DDTHH:MM:SS`); temperatura com 2 casas decimais (`0.00` ou `NULL`); resultado em hexadecimal maiúsculo. O primeiro bloco de cada lote usa 64 zeros (bloco génese).
- **Selagem atómica:** o evento e o seu bloco são gravados na mesma transação, com um bloqueio por lote (`sp_getapplock`).
- **Imutabilidade:** triggers `INSTEAD OF UPDATE, DELETE` em `evento` e `bloco`, e `DENY` para todas as roles das aplicações.
- **Validação (`dbo.fn_validar_lote`):** devolve `Valida`, `SemBlocos`, `EventoNaoSelado`, `EncadeamentoQuebrado` ou `CadeiaComprometida`.

### Dados carregados

| Tabela | Registos | Notas |
|---|---:|---|
| `categoria` / `produto` | 7 / 14 | EAN-13 validado; `perecivel` derivado (`validade_dias <= 30`) |
| `empresa` / `loja` | 28 / 5 | 23 fornecedores e intermediários + 5 lojas (`LIS01` a `AVE01`) |
| `certificacao` | 24 | — |
| `lote` | 14 | Inclui `BAC-NOR-2026-001`, `SAL-NOR-2026-014` e `ALF-AND-2026-031` |
| `evento` / `bloco` | 355 / 355 | 44 receções em loja, 82 vendas, 1 correção, 4 recolhas |
| `venda` | 82 | Uma por cada evento `Venda` |
| `documento` / `evento_documento` | 184 / 294 | Documentos partilhados entre eventos (N:M) |
| `utilizador` | 19 | Só hash PBKDF2-HMAC-SHA256 |

### Perfis, roles e contas de demonstração

| Perfil | Role | Contas (`09_seed_complementar.sql`) |
|---|---|---|
| Administrador | `rl_admin` | `admin`, `auditor.qualidade` |
| Operador / Fornecedor | `rl_operador` | `op.gardunha`, `op.queijaria`, `op.pescasnorte`, `op.gafanha`, `op.fjordlaks`, `op.nordlys`, `op.transfrio`, `op.logcentro`, `op.mirandes`, `op.hortalizas` |
| Gestor de Loja | `rl_gestor_loja` | `gestor.lis01`, `gestor.coi01`, `gestor.cov01`, `gestor.vis01`, `gestor.ave01` |
| Consumidor | `rl_consumidor` | `consumidor.ana`, `consumidor.joao` |

---

## Divisão de trabalho

| Elemento | Aplicação | Requisitos | Testes |
|---|---|---|---|
| **Elemento 1** | A — Produtores e Intermediários (`rl_operador`) | RF02, RF03, RF04, RF05, RF08 | 1 e 5 |
| **Elemento 2** | B — Lojas (`rl_gestor_loja`) | RF03, RF06, RF08, RF11 | 2 e 6 |
| **Elemento 3** | C — Consumidor e Auditoria (`rl_consumidor` / `rl_admin`) | RF09, RF10, RF11, RF12, demonstração de fraude | 3 e 4 |

O trabalho comum, a cargo de todo o grupo, inclui a base de dados, o carregamento dos CSV (RF01), a camada `common/` e a entrega (`entrega/`).

---

## Documentação

- [`Diagramas/der.md`](Diagramas/der.md): evolução do DER conceptual (v1 → v3) e decisões de modelação.
- [`Diagramas/esquema_relacional.md`](Diagramas/esquema_relacional.md): esquema relacional em 3FN, chaves únicas compostas e desnormalizações justificadas.
- `Diagramas/*.erdplus`: abrem no ERDPlus. Regeneram-se com `python Diagramas/gerar_erdplus.py`.
- [`entrega/README.md`](entrega/README.md): regras e lista de verificação da entrega.
