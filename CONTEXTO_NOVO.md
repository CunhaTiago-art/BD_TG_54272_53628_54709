# Contexto Limpo do Projeto — Sistema de Rastreabilidade BookLedger (`TG/`)

> **Finalidade:** Documento de contexto único, limpo e auto-contido da pasta `TG/`, refletindo **exclusivamente** o trabalho definitivo reconstruído de raiz sobre os 8 ficheiros CSV oficiais do Moodle (sem legado nem dados fictícios). Pode ser usado diretamente em novas conversas com assistentes de IA ou partilhado entre os 3 elementos do grupo no GitHub.
>
> **Regra de manutenção:** sempre que for concluído um novo módulo, atualizar este documento e o [PROGRESSO.md](PROGRESSO.md).

---

## 1. Identificação, Stack e Regras Inegociáveis

- **Instituição / UC:** UBI — FE — DI · Licenciatura em Engenharia Informática · Bases de Dados (2026/2027)
- **Docentes:** João Muranho (TP1) · Rui Cardoso (TP2–TP6)
- **Enunciado:** Versão 2 (2026-11-21) — `TG/enunciado.pdf` · Plano de divisão: `TG/Plano de Divisão de Trabalho - BookLedger.pdf`
- **Stack obrigatória:** Microsoft SQL Server 2019+ (T-SQL, colação UTF-8 `Latin1_General_100_CI_AS_SC_UTF8`), Python 3 (`Tkinter`, `pyodbc` sempre parametrizado, `matplotlib`), ERDPlus e relatório em LaTeX.
- **Língua:** Português Europeu (PT-PT) na interface, mensagens e documentação.
- **Regras obrigatórias:**
  1. **Imutabilidade (`RNF02`):** `bloco` e `evento` nunca sofrem `UPDATE` nem `DELETE`; erros corrigem-se apenas inserindo um novo evento `Correcao` + novo bloco.
  2. **Determinismo SHA-256:** fórmula oficial em `VARCHAR(MAX)` UTF-8, datas ISO `126` (`YYYY-MM-DDTHH:MM:SS`), temperatura `DECIMAL(6,2)` (`-0.00` normalizado para `0.00`, `NULL` → `'NULL'`), saída hex maiúscula (`CHAR(64)`).
  3. **Atomicidade e concorrência (`RNF04`):** `evento` + `bloco` na mesma transação com `sp_getapplock` por lote e verificação `@lock_ret < 0`.
  4. **Segurança (`RNF03`):** palavras-passe nunca em claro (PBKDF2-HMAC-SHA256, 200.000 iterações); consultas `pyodbc` parametrizadas; 4 *roles* de privilégio mínimo (`GRANT`/`REVOKE`/`DENY`); `sp_autenticar` valida `IS_ROLEMEMBER` e assina `SESSION_CONTEXT` com HMAC-SHA256 + `@@SPID`.
  5. **Separação de camadas (`RNF07`):** `ui.py` **nunca** importa nem chama `dados.py` diretamente — todas as leituras e escritas passam por `logica.py`.
  6. **Reprodutibilidade (`RNF06`):** `TG/sql/00_run_all.sql` cria e povoa `RastreabilidadeBD` de raiz sem erros, com ≥ 10 registos em todas as tabelas sem CSV.
  7. **Privacidade:** nunca colocar dados pessoais reais nem palavras-passe em claro em código, SQL ou *prompts*.

---

## 2. Estrutura Atual da Pasta Limpa `TG/`

```text
TG/
├── README.md                            # Página principal do repositório GitHub
├── CONTEXTO.md                          # Especificação original + auditoria histórica
├── CONTEXTO_NOVO.md                     # Este ficheiro (estado atual limpo e contrato fechado)
├── PROGRESSO.md                         # Registo detalhado de marcos concluídos
├── .gitignore                           # Exclusões de ambiente Python, config.ini e temporários
├── enunciado.pdf                        # Enunciado oficial v2 (2026-11-21)
├── Plano de Divisão de Trabalho - BookLedger.pdf
├── csv/                                 # 8 CSV oficiais do Moodle (delimitador ';', UTF-8)
│   ├── produtos.csv                     # 14 produtos, 7 categorias, unidade emb/kg/un
│   ├── fornecedores.csv                 # 28 empresas (23 fornecedores/interm. + 5 lojas)
│   ├── certificacoes.csv                # 24 certificações (sem data_emissao, sem lista fechada)
│   ├── lojas.csv                        # 5 lojas (LIS01, COI01, COV01, VIS01, AVE01)
│   ├── lotes.csv                        # 14 lotes (incl. BAC-NOR-2026-001, SAL-NOR-2026-014, ALF-AND-2026-031)
│   ├── eventos.csv                      # 355 eventos (incl. 44 receções em loja, 82 vendas, 1 correção, 4 recolhas)
│   ├── vendas.csv                       # 82 vendas (correspondência 1-a-1 com eventos Venda)
│   └── eventos_com_erros.csv            # 8 linhas — TODAS inválidas (Teste 1)
├── Diagramas/                           # Modelação final concluída (Fase 0)
│   ├── der_v1_nucleo.erdplus
│   ├── der_v2_bookledger_alertas.erdplus
│   ├── der_v3_final.erdplus
│   ├── esquema_relacional_final.erdplus # 17 tabelas, 31 FKs (3 compostas), 9 UKs compostas
│   ├── gerar_erdplus.py
│   ├── der.md
│   └── esquema_relacional.md
├── loader/
│   ├── gerar_sql_csv.py                 # Gerador validado de sql/08_dados_csv_oficiais.sql
│   └── definir_passwords_seed.py        # Utilitário parametrizado para redefinir hashes PBKDF2 locais das 19 contas seed
├── requirements.txt                     # Dependência Python estrita do Elemento 1 (pyodbc)
├── config.example.ini                   # Modelo de configuração SQL Server + perfil Operador (sem passwords)
├── common/                              # Camada comum mínima da App A (sem ledger.py)
│   ├── __init__.py
│   ├── db.py                            # Ligação pyodbc parametrizada (sql/windows + impersonate_user)
│   ├── auth.py                          # PBKDF2-HMAC-SHA256 + SESSION_CONTEXT assinado
│   ├── validacao.py                     # Constantes oficiais, validadores e leitor CSV ';' UTF-8
│   └── ui.py                            # Helpers Tkinter/ttk e DialogoLogin (sem acesso a BD)
├── app_a_produtores/                    # Aplicação A — Produtores e Intermediários (RF02–RF05, RF08)
│   ├── __init__.py
│   ├── __main__.py                      # Arranque: python -m app_a_produtores
│   ├── dados.py                         # Repositório SQL exclusivo rl_operador (consultas parametrizadas)
│   ├── logica.py                        # Regras de negócio, pré-visualização/importação CSV e alertas
│   └── ui.py                            # Interface Tkinter (5 abas; RNF07: nunca importa dados.py)
├── tests/                               # Testes obrigatórios do Elemento 1
│   ├── _comum.py                        # Sessão de teste Operador (credenciais via config.ini/env)
│   ├── teste1_importacao_eventos_com_erros.py
│   └── teste5_correcao.py
└── sql/                                 # Base de dados completa construída de raiz (Fase 2)
    ├── 00_run_all.sql                   # Script mestre SQLCMD (01 -> 09)
    ├── 01_criar_bd_e_tabelas.sql        # DDL: 17 tabelas domínio + 9 técnicas (stg_*, erro_importacao, segredo_sessao)
    ├── 02_funcoes.sql                   # 11 UDFs (GS1, NIPC, sessão HMAC, BookLedger SHA-256, validação, alertas)
    ├── 03_procedures.sql                # 23 Stored Procedures (auth, lotes, eventos, docs N:M, lojas, alertas, CSV)
    ├── 04_triggers.sql                  # 8 Triggers (imutabilidade, bloqueio recolha, alertas Sec. 11, notificações, histórico)
    ├── 05_vistas.sql                    # 25 Vistas (6 obrigatórias + estatísticas Sec. 12 + isolamento por perfil)
    ├── 06_indices.sql                   # 21 Índices idempotentes (RNF05)
    ├── 07_seguranca.sql                 # 4 Roles (rl_admin, rl_operador, rl_gestor_loja, rl_consumidor) — sem logins
    ├── 08_dados_csv_oficiais.sql        # Povoamento gerado de TG/csv/ via stg_* + sp_importar_*
    ├── 09_seed_complementar.sql         # 19 utilizadores PBKDF2, metadados docs, alertas periódicos, notificações e validação global
    ├── 10_logins.sql                    # Provisionamento idempotente dos 4 logins SQL das aplicações (-v PWD_*)
    └── 10_utilizadores_ubi.sql          # 4 utilizadores WITHOUT LOGIN + roles para servidor UBI (BD_PL1_01)
```

---

## 3. O Que Já Foi Feito (Fases Concluídas)

### 3.1 Fase 0 — Modelação Definitiva (`TG/Diagramas/`)
- DER conceptual em 3 versões (`der_v1_nucleo` → `der_v2_bookledger_alertas` → `der_v3_final`) e Esquema Relacional Final em 3FN (`esquema_relacional_final.erdplus`), com **17 tabelas `snake_case`**, **31 FKs** (3 compostas) e **9 UKs compostas**, sem sobreposições.

### 3.2 Fase 2 — Base de Dados SQL Server Completa (`TG/sql/` + `TG/loader/gerar_sql_csv.py`)
- **Validação real em SQL Server 2022 e SQL Server 2025 Express concluída:** `00_run_all.sql` executa sem erros (após correção de `trg_lote_historico_e_recolha` em `04_triggers.sql`, eliminando `Msg 8124` por agregação com referência externa), as **14 cadeias** do BookLedger passam `sp_validar_todos` como `Valida` e `10_logins.sql` cria/atualiza os 4 *logins* das aplicações associados às respetivas *roles*.

#### A. As 17 Tabelas de Domínio (`01_criar_bd_e_tabelas.sql`)
Todas com PK `INT IDENTITY(1,1)`, colação `Latin1_General_100_CI_AS_SC_UTF8` e restrições `CHECK` com `COLLATE Latin1_General_BIN2`:
1. `categoria` (`id_categoria`, `nome` UK — 7 categorias oficiais)
2. `produto` (`id_produto`, `codigo_ean` UK+GS1, `nome`, `id_categoria` FK, `descricao`, `unidade` `emb`/`kg`/`un`, `validade_dias`, `conservacao`, `temp_min`, `temp_max`, `perecivel` derivado `validade_dias <= 30`)
3. `empresa` (`id_empresa`, `gln` UK+GS1, `nome`, `id_fiscal` — NIPC PT / CNPJ BR / internacional, `tipo_empresa`, `pais` `CHAR(2)`, `morada`, `cidade`; UK1 `(pais, id_fiscal)`)
4. `loja` (`id_loja`, `id_empresa` UK+FK, `codigo_loja` UK `[A-Z]{3}[0-9]{2}`, `responsavel`)
5. `certificacao` (`id_certificacao`, `id_empresa` FK, `nome_certificacao` sem lista fechada, `organismo`, `numero`, `data_emissao NULL`, `data_validade`; UK2 `(organismo, numero)`)
6. `utilizador` (`id_utilizador`, `username` UK, `nome`, `password_hash CHAR(64)`, `password_salt CHAR(32)`, `iteracoes >= 100000`, `perfil`, `id_empresa` FK NULL consoante perfil, `ativo`, `notificar_alertas_alta`, `data_criacao`, `ultimo_acesso`)
7. `lote` (`id_lote`, `codigo_lote` UK, `id_produto` FK, `id_empresa_produtor` FK, `data_producao`, `data_validade >= data_producao`, `quantidade_inicial > 0`, `pais_origem CHAR(2)`, `estado` `Disponivel`/`Esgotado`/`Recolhido`, `data_registo`, `id_utilizador_registo` FK)
8. `historico_estado_lote` (`id_historico`, `id_lote` FK, `estado_anterior`, `estado_novo`, `data_hora`, `id_utilizador` FK real, `motivo`)
9. `evento` (`id_evento`, `id_lote` FK, `ordem_lote`, `tipo_evento` incl. **`Recepcao`** com `p`, `data_hora DATETIME2(0)`, `id_empresa` FK, `id_utilizador` FK, `localizacao`, `latitude`/`longitude` par ou NULL, `temperatura` `[-60, 60]`, `origem`/`destino` opcionais só em `Transporte`, `id_evento_corrigido` FK, `motivo_correcao`, `observacoes`, `data_registo`; UK3 `(id_lote, ordem_lote)`, UK4 `(id_evento, id_lote)`, UK5 `(id_evento, tipo_evento)`)
10. `documento` (`id_documento`, `tipo_documento` 15 códigos `ANL..RASFF` + `'Outro'`, `referencia`, `data_emissao`, `entidade_emissora`, `hash_ficheiro`, `nome_ficheiro`, `id_utilizador` FK, `data_registo`; UK6 `(tipo_documento, referencia)`)
11. `evento_documento` (N:M: `id_evento_documento`, `id_evento` FK, `id_documento` FK, `data_associacao`; UK7 `(id_evento, id_documento)`)
12. `rececao_loja` (`id_rececao`, `id_evento` UK, `tipo_evento` calculado persistido `'Recepcao'`, `id_loja` FK, `quantidade NULL`; **FK composta** `(id_evento, tipo_evento) → evento`)
13. `venda` (`id_venda`, `id_evento` UK, `tipo_evento` calculado persistido `'Venda'`, `id_loja` FK, `quantidade > 0`, `preco_unitario > 0`; **FK composta** `(id_evento, tipo_evento) → evento`)
14. `bloco` (`id_bloco`, `id_evento` UK, `id_lote` FK, `hash_anterior`, `hash_actual` UK, `valor_aleatorio >= 0`, `data_hora_registo`; **FK composta** `(id_evento, id_lote) → evento`; UK8 `(id_lote, hash_anterior)`)
15. `alerta` (`id_alerta`, `id_lote` FK, `id_evento` FK NULL, `id_empresa` FK NULL, `id_loja` FK NULL, `tipo_alerta`, `prioridade` `Alta`/`Media`/`Baixa`, `nivel` `1..4`, `motivo`, `data_hora_geracao`, `estado` `Ativo`/`Resolvido`, `id_utilizador_resolucao` FK, `data_hora_resolucao`, `nota_resolucao`)
16. `notificacao` (`id_notificacao`, `id_alerta` FK, `id_utilizador` FK, `data_hora_envio`, `lida`, `data_hora_leitura`; UK9 `(id_alerta, id_utilizador)`)
17. `auditoria_validacao` (`id_validacao`, `id_utilizador` FK, `login_bd`, `data_hora`, `id_lote` FK, `ambito`, `resultado`, `num_blocos`, `id_bloco_falha INT NULL` **sem FK rígida para `bloco`**, `detalhe`)

*Tabelas técnicas adicionais:* `stg_produtos`, `stg_fornecedores`, `stg_certificacoes`, `stg_lojas`, `stg_lotes`, `stg_eventos`, `stg_vendas`, `erro_importacao`, `segredo_sessao`.

#### B. Contrato de Funções (`02_funcoes.sql`)
- `dbo.fn_gs1_valido(@codigo)` · `dbo.fn_nipc_pt_valido(@nipc)`
- `dbo.fn_sessao_valida()` · `dbo.fn_sessao_utilizador()` · `dbo.fn_sessao_perfil()` · `dbo.fn_sessao_empresa()` · `dbo.fn_sessao_loja()`
- `dbo.fn_calcular_hash(@id_lote, @id_evento, @tipo_evento, @id_empresa, @localizacao, @data_hora, @temperatura, @hash_anterior, @valor_aleatorio)` → `CHAR(64)`
  - *Payload exato (para replicar em Python `common/ledger.py`):*
    `f"{id_lote}|{id_evento}|{tipo_evento}|{id_empresa}|{localizacao}|{YYYY-MM-DDTHH:MM:SS}|{temp_str}|{hash_anterior.upper()}|{valor_aleatorio}"` em UTF-8 (`temp_str` = `'NULL'`, `'0.00'` se `0`, ou `f"{t:.2f}"`). Aplica explicitamente `COLLATE Latin1_General_100_CI_AS_SC_UTF8` antes de `HASHBYTES('SHA2_256', ...)` para garantir paridade UTF-8 com Python também em BDs com colação não UTF-8 (como `BD_PL1_01` na UBI em `Latin1_General_CI_AI`, que exige resselagem dos blocos caso já tenha sido povoada antes desta atualização).
- `dbo.fn_detalhe_cadeia(@id_lote)` (TVF sobre `evento LEFT JOIN bloco`)
- `dbo.fn_validar_lote(@id_lote)` → `(id_lote, resultado, num_eventos, num_blocos, id_bloco_falha, id_evento_falha, detalhe)` com estados `Valida`, `SemBlocos`, `EventoNaoSelado`, `EncadeamentoQuebrado`, `CadeiaComprometida`
- `dbo.fn_classificar_alerta(@tipo_alerta, @valor_metrica, @duracao_minutos)` → `(prioridade, nivel, designacao)`

#### C. Contrato de Stored Procedures (`03_procedures.sql`)
- **Autenticação:**
  - `dbo.sp_obter_parametros_auth(@username)` → `(password_salt, iteracoes, perfil)`
  - `dbo.sp_autenticar(@username, @password_hash)` → valida `IS_ROLEMEMBER`, assina `SESSION_CONTEXT` e devolve `(id_utilizador, username, nome, perfil, id_empresa, nome_empresa, gln_empresa, tipo_empresa, id_loja, codigo_loja, notificar_alertas_alta)`
  - `dbo.sp_terminar_sessao`
- **App A / Operações de cadeia (RF02, RF03, RF04):**
  - `dbo.sp_criar_lote(@codigo_lote, @id_produto, @data_producao, @data_validade, @quantidade_inicial, @pais_origem, @id_empresa_produtor=NULL, @id_lote_criado OUTPUT)`
  - `dbo.sp_registar_evento(@id_lote, @tipo_evento, @data_hora, @localizacao, @latitude=NULL, @longitude=NULL, @temperatura=NULL, @origem=NULL, @destino=NULL, @id_evento_corrigido=NULL, @motivo_correcao=NULL, @observacoes=NULL, @id_empresa=NULL, @ordem_lote=NULL, @tipo_documento=NULL, @referencia_documento=NULL, @criar_rececao_auto=1, @emitir_resultado=1, @id_evento_criado OUTPUT, @id_bloco_criado OUTPUT, @hash_criado OUTPUT)`
  - `dbo.sp_associar_documento(@id_evento, @tipo_documento, @referencia, @data_emissao=NULL, @entidade_emissora=NULL, @hash_ficheiro=NULL, @nome_ficheiro=NULL)`
- **App B / Lojas (RF06):**
  - `dbo.sp_registar_rececao(@id_lote, @data_hora, @quantidade, @localizacao=NULL, @latitude=NULL, @longitude=NULL, @temperatura=NULL, @tipo_documento=NULL, @referencia_documento=NULL, @observacoes=NULL, @id_loja=NULL)`
  - `dbo.sp_registar_venda(@id_lote, @data_hora, @quantidade, @preco_unitario, @localizacao=NULL, @latitude=NULL, @longitude=NULL, @tipo_documento=NULL, @referencia_documento=NULL, @observacoes=NULL, @id_loja=NULL)`
- **Validação / Auditoria (RF10):**
  - `dbo.sp_validar_lote(@id_lote, @ambito='Lote', @registar_auditoria=1)`
  - `dbo.sp_validar_todos`
- **Alertas e Notificações (RF07, RF08):**
  - `dbo.sp_gerar_alertas_periodicos(@data_referencia=NULL)`
  - `dbo.sp_resolver_alerta(@id_alerta, @nota_resolucao=NULL)`
  - `dbo.sp_atualizar_pref_notificacoes(@notificar_alertas_alta)`
  - `dbo.sp_marcar_notificacao_lida(@id_notificacao=NULL)`
- **Utilizadores (RF12):**
  - `dbo.sp_criar_utilizador(...)` · `dbo.sp_atualizar_utilizador(...)`
- **Importação CSV (RF01, RF05):**
  - `dbo.sp_importar_produtos`, `sp_importar_fornecedores`, `sp_importar_certificacoes`, `sp_importar_lojas`, `sp_importar_lotes`, `sp_importar_eventos` (também acessível a `rl_operador`), `sp_importar_vendas`

#### D. Vistas (`05_vistas.sql`) e Roles (`07_seguranca.sql`)
- **6 Obrigatórias:** `v_ultimos_cinco_lotes`, `v_produtos_por_loja`, `v_alertas_ativos`, `v_classificacao_fornecedores`, `v_rastreabilidade_lote`, `v_estado_cadeias`.
- **Estatísticas (Secção 12):** `v_lotes_em_transporte`, `v_novos_lotes_ultimo_mes`, `v_quebras_frio_evolucao`, `v_estatisticas_globais`, `v_estatisticas_loja`, `v_estatisticas_minha_loja`.
- **Isoladas por perfil:**
  - `rl_operador`: `v_lotes_empresa`, `v_eventos_empresa`, `v_documentos_empresa`, `v_alertas_empresa`, `v_notificacoes_utilizador`, `v_produtos_catalogo`, `v_empresas_catalogo`, `stg_eventos`, `erro_importacao`.
  - `rl_gestor_loja`: `v_produtos_minha_loja`, `v_alertas_minha_loja`, `v_estatisticas_minha_loja`, `v_notificacoes_utilizador`, `v_lotes_publico`, `v_produtos_catalogo`, `v_empresas_catalogo`.
  - `rl_consumidor`: apenas leitura em `v_lotes_publico`, `v_rastreabilidade_lote`, `v_certificacoes_lote`, `v_estado_cadeias`, `v_produtos_catalogo`, `v_empresas_catalogo`, `fn_detalhe_cadeia`, `fn_validar_lote` + `EXECUTE` em `sp_validar_lote`/auth.
  - `rl_admin`: todas as vistas, SPs e staging, mantendo `DENY INSERT, UPDATE, DELETE` em `bloco` e `evento`.

#### E. Dados Oficiais Carregados e Contas Seed (`08` + `09`)
- **Dados oficiais (`TG/csv/` → `08_dados_csv_oficiais.sql`):** 7 categorias, 14 produtos, 28 empresas (incl. 5 lojas), 24 certificações, 5 lojas (`LIS01..AVE01`), 14 lotes, 355 eventos/blocos (44 receções em loja, 82 vendas, 1 correção, 4 recolhas), 82 vendas 1-a-1, 184 documentos únicos (294 associações N:M).
- **19 Utilizadores seed (`09_seed_complementar.sql`, PBKDF2-HMAC-SHA256 200.000 iterações):**
  - *Admin:* `admin`, `auditor.qualidade`
  - *Operadores (App A):* `op.gardunha`, `op.queijaria`, `op.pescasnorte`, `op.gafanha`, `op.fjordlaks`, `op.nordlys`, `op.transfrio`, `op.logcentro`, `op.mirandes`, `op.hortalizas`
  - *Gestores de Loja (App B):* `gestor.lis01`, `gestor.coi01`, `gestor.cov01`, `gestor.vis01`, `gestor.ave01`
  - *Consumidores (App C):* `consumidor.ana`, `consumidor.joao`
- **Comandos de criação/povoamento e criação de *logins* no SQL Server (a partir de `TG/sql/`):**
  ```powershell
  sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 00_run_all.sql
  sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 10_logins.sql `
    -v PWD_ADMIN="..." PWD_OPERADOR="..." PWD_GESTOR="..." PWD_CONSUMIDOR="..."
  ```
  *(Cria/atualiza de forma idempotente `app_admin` → `rl_admin`, `app_operador` → `rl_operador`, `app_gestor_loja` → `rl_gestor_loja` e `app_consumidor` → `rl_consumidor`, sem palavras-passe em claro nos scripts.)*

---

## 4. Próximas Fases Pendentes (Divisão de Trabalho — Âmbito Estrito)

- [x] **Elemento 1 (âmbito estrito deste ramo `feat/elemento1-app-a`) — Base Comum App A + Aplicação A + Testes 1 e 5:**
  - `TG/requirements.txt`: **apenas** `pyodbc` (sem `matplotlib`).
  - `TG/config.example.ini`: **apenas** configuração de ligação SQL Server e perfil `Operador` (`app_operador` de `sql/10_logins.sql`, sem palavras-passe em claro).
  - `TG/common/`: `__init__.py`, `db.py`, `auth.py`, `validacao.py`, `ui.py` — **apenas** o necessário para a App A (sem `ledger.py`, sem funções/constantes exclusivas de App B ou App C).
  - **Fora do âmbito do Elemento 1 (não incluído):** `TG/loader/load_reference_data.py`, `TG/app_b_lojas/`, `TG/app_c_consumidor_auditoria/`, `TG/common/ledger.py`, `TG/tests/teste2_*`, `teste3_*`, `teste4_*`, `teste6_*` e `run_all.py` multi-elemento.
  - `TG/app_a_produtores/`: `__init__.py`, `__main__.py`, `dados.py`, `logica.py`, `ui.py` — estritamente `RF02`, `RF03`, `RF04`, `RF05` e `RF08` isolados à empresa do operador (`ui.py` validado por AST sem imports nem chamadas a `dados.py`, `RNF07`).
  - `TG/tests/`: `_comum.py` (apenas ligação/credenciais do perfil `Operador`), `teste1_importacao_eventos_com_erros.py` (8 linhas inválidas de `TG/csv/eventos_com_erros.csv`) e `teste5_correcao.py`. *(Validado estaticamente com `py_compile`, auditoria AST `RNF07`/`rl_operador`, testes unitários em memória e **em execução real em SQL Server 2025 Express**: `Teste 1` 8/8 rejeições e `Teste 5` com `Valida` e imutabilidade confirmada; suporta `autenticacao = sql` direto, `autenticacao = windows` e servidor UBI `BD_PL1_01` via `sql/10_utilizadores_ubi.sql` + `impersonate_user = app_operador` em `autenticacao = sql`, mantendo `is_dbo = 0` e `rl_operador = 1`.)*
- [x] **Elemento 2 — Aplicação B (Lojas) + Testes 2 e 6** *(executados em SQL Server 2022; falta repetir no servidor da UBI)*:
  - `app_b_lojas/` (`RF03`, `RF06`, `RF08`, `RF11`), `teste2_alerta_quebra_frio.py` (`SAL-NOR-2026-014`), `teste6_venda_lote_recolhido.py` (`ALF-AND-2026-031`).
- [x] **Elemento 3 — Aplicação C (Consumidor e Auditoria) + Testes 3 e 4** *(executados em SQL Server 2022; falta repetir no servidor da UBI)*:
  - `app_c_consumidor_auditoria/` (`RF09`, `RF10`, `RF11` com `matplotlib`, `RF12`, ecrã de fraude com a ligação privilegiada `[fraude]`). A verificação em Python ficou em `app_c_consumidor_auditoria/ledger.py` (e não em `common/`), para não alterar a camada comum das Apps A e B; `teste3_validacao_cadeia_valida.py` (`BAC-NOR-2026-001`), `teste4_fraude.py` e `unitarios_app_c.py`.
- [ ] **Relatório Final (LaTeX) e Empacotamento Moodle** (até 3 de janeiro de 2027, 23h59).
