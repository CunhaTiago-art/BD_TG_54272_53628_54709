# Registo de Progresso — Projeto BookLedger (`TG/`)

> Documento vivo de acompanhamento do que já foi implementado, validado e decidido na pasta limpa `TG/`. Atualizado a cada marco concluído.

---

## Marco 1 — Base de Dados SQL Server Definitiva (`TG/sql/` + `TG/loader/gerar_sql_csv.py`)

**Estado:** Concluído e validado estaticamente e em execução real em **SQL Server 2022 vazio e SQL Server 2025 Express (17.0.1000.7)** (`00_run_all.sql` sem erros, 14/14 cadeias válidas e 4 *logins* das aplicações provisionados via `10_logins.sql`).

### Ficheiros Criados

| Ficheiro | Finalidade | Objetos / Conteúdo Principal |
|---|---|---|
| `TG/sql/01_criar_bd_e_tabelas.sql` | DDL completo da BD `RastreabilidadeBD` sob colação `Latin1_General_100_CI_AS_SC_UTF8` | **17 tabelas de domínio** (`snake_case`, PKs `INT IDENTITY(1,1)`), **31 FKs** (incl. 3 compostas em `bloco`, `rececao_loja` e `venda`), **9 UKs compostas**, `CHECK`s com `COLLATE Latin1_General_BIN2` + **9 tabelas técnicas** (`7 stg_*`, `erro_importacao`, `segredo_sessao`). |
| `TG/sql/02_funcoes.sql` | Funções definidas pelo utilizador (UDFs) | `fn_gs1_valido`, `fn_nipc_pt_valido`, `fn_sessao_valida`, `fn_sessao_utilizador`, `fn_sessao_perfil`, `fn_sessao_empresa`, `fn_sessao_loja`, `fn_calcular_hash` (SHA-256 determinístico em `VARCHAR(MAX)` com `COLLATE Latin1_General_100_CI_AS_SC_UTF8` explícito, ISO 126), `fn_detalhe_cadeia`, `fn_validar_lote` (`SemBlocos`, `EventoNaoSelado`, `EncadeamentoQuebrado`, `CadeiaComprometida`, `Valida`), `fn_classificar_alerta`. |
| `TG/sql/03_procedures.sql` | Stored Procedures transacionais e importação CSV | `sp_obter_parametros_auth`, `sp_autenticar` (validação obrigatória de `IS_ROLEMEMBER` + `SESSION_CONTEXT` assinado por HMAC + `@@SPID`), `sp_terminar_sessao`, `sp_criar_lote`, `sp_registar_evento` (atómico + `sp_getapplock` com verificação `@lock_ret < 0` + `Recolha` para Produtor/Transformador/Distribuidor/Loja), `sp_associar_documento` (N:M), `sp_registar_rececao`, `sp_registar_venda`, `sp_validar_lote`, `sp_validar_todos` (com `OUTPUT` sem corrida), `sp_gerar_alertas_periodicos`, `sp_resolver_alerta`, `sp_atualizar_pref_notificacoes`, `sp_marcar_notificacao_lida`, `sp_criar_utilizador`, `sp_atualizar_utilizador`, e os 7 `sp_importar_*` (`;`, UTF-8, limpeza `\r`, ISO 126, documentos N:M e vendas 1-a-1 sem duplicar eventos). |
| `TG/sql/04_triggers.sql` | Triggers de imutabilidade, integridade e alertas | `trg_bloco_imutavel`, `trg_evento_imutavel`, `trg_evento_venda_recolhido`, `trg_rececao_validar`, `trg_venda_validar`, `trg_evento_alertas_automaticos` (quebra de frio > 30 min com 2 leituras fora ou 1 fora + recuperação e escalonamento 3→4; atraso > 24 h em perecíveis após qualquer etapa operacional), `trg_lote_historico_e_recolha` (`id_utilizador` real em `historico_estado_lote`; recolha por loja com stock incluindo `INSERT` direto; `CASE` com referência externa `lj.id_loja` isolado em subconsulta antes do `SUM`, eliminando `Msg 8124`), `trg_alerta_notificar_e_fornecedor` (inserção automática em `notificacao` quando `notificar_alertas_alta = 1`; regra > 5 alertas/fornecedor/mês). |
| `TG/sql/05_vistas.sql` | 6 vistas obrigatórias + estatísticas + isolamento por perfil | Obrigatórias: `v_ultimos_cinco_lotes`, `v_produtos_por_loja`, `v_alertas_ativos`, `v_classificacao_fornecedores` (inclui alertas sem `id_empresa` via `COALESCE`), `v_rastreabilidade_lote`, `v_estado_cadeias`. Estatísticas: `v_lotes_em_transporte` (desde início do trânsito sem reset), `v_novos_lotes_ultimo_mes`, `v_quebras_frio_evolucao`, `v_estatisticas_globais`, `v_estatisticas_loja`, `v_estatisticas_minha_loja`. Isolamento/suporte: `v_lotes_empresa`, `v_eventos_empresa`, `v_documentos_empresa`, `v_alertas_empresa`, `v_alertas_minha_loja`, `v_produtos_minha_loja`, `v_notificacoes_utilizador`, `v_certificacoes_lote`, `v_produtos_catalogo`, `v_empresas_catalogo`, `v_lotes_publico`, `v_auditoria_validacoes`, `v_utilizadores_admin`. |
| `TG/sql/06_indices.sql` | Índices idempotentes (`IF NOT EXISTS`) | **21 índices**, incluindo `ix_bloco_lote_bloco`, `ix_lote_estado_validade`, `ix_alerta_tipo_alerta`, `ix_alerta_nivel`, `ix_alerta_estado_prio_nivel`, `ix_notificacao_utilizador_lida`, `ix_evento_lote_data`, `ix_ev_doc_documento`, `ix_auditoria_lote_data`. |
| `TG/sql/07_seguranca.sql` | Controlo de acessos e privilégios mínimos | 4 roles (`rl_admin`, `rl_operador`, `rl_gestor_loja`, `rl_consumidor`), `DENY` global em `bloco`/`evento`/`segredo_sessao`/`utilizador`, isolamento de vistas por empresa/loja, permissão de importação CSV (`sp_importar_eventos` + `stg_eventos`) para `rl_operador`, sem criação de logins (passou para `10_logins.sql`). |
| `TG/sql/10_logins.sql` | Logins SQL das aplicações (instância local) | Cria/atualiza `app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor` e associa-os às 4 roles; palavras-passe obrigatórias via `-v PWD_*` (sem passwords hardcoded). |
| `TG/sql/10_utilizadores_ubi.sql` | Utilizadores `WITHOUT LOGIN` (servidor UBI) | Provisionamento idempotente em `BD_PL1_01` dos 4 utilizadores `WITHOUT LOGIN` (`app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor`) e associação às roles `rl_*`, para uso com `EXECUTE AS USER`. |
| `TG/loader/gerar_sql_csv.py` | Gerador Python reprodutível a partir de `TG/csv/` | Lê e valida os 7 CSV oficiais (GS1, cabeçalhos, vendas 1-a-1) e gera `TG/sql/08_dados_csv_oficiais.sql` via `stg_*` + `sp_importar_*`. |
| `TG/sql/08_dados_csv_oficiais.sql` | Povoamento oficial gerado diretamente de `TG/csv/` | **7** categorias, **14** produtos, **28** empresas (incl. 5 lojas), **24** certificações, **5** lojas, **14** lotes, **355** eventos/blocos (incl. **44** receções em loja), **82** vendas (1-a-1), **184** documentos únicos (**294** associações N:M). |
| `TG/sql/09_seed_complementar.sql` | Povoamento complementar oficial (`RNF06`) | **19** utilizadores (2 Admin, 10 Operadores alinhados a GLNs reais, 5 Gestores `LIS01..AVE01`, 2 Consumidores — apenas hashes PBKDF2-HMAC-SHA256), enriquecimento de metadados/hashes dos 184 documentos, `sp_gerar_alertas_periodicos`, backfill de `notificacao` e `sp_validar_todos` (14 registos de auditoria). |
| `TG/sql/00_run_all.sql` | Script mestre SQLCMD (`01` → `09`) | Execução reprodutível de raiz (`sqlcmd -S localhost\SQLEXPRESS -E -f 65001 -b -i 00_run_all.sql`). |

### Contas de Utilizador Seed (`09_seed_complementar.sql` — PBKDF2-HMAC-SHA256, 200.000 iterações)

- **Administradores:** `admin`, `auditor.qualidade`
- **Operadores (App A):** `op.gardunha`, `op.queijaria`, `op.pescasnorte`, `op.gafanha`, `op.fjordlaks`, `op.nordlys`, `op.transfrio`, `op.logcentro`, `op.mirandes`, `op.hortalizas`
- **Gestores de Loja (App B):** `gestor.lis01`, `gestor.coi01`, `gestor.cov01`, `gestor.vis01`, `gestor.ave01`
- **Consumidores (App C):** `consumidor.ana`, `consumidor.joao`

- `TG/README.md` — Documentação principal do repositório GitHub (arranque rápido SQL Server, arquitetura BookLedger, contagens oficiais, perfis/contas e divisão de trabalho).
- `TG/CONTEXTO_NOVO.md` — Documento de contexto limpo e auto-contido da pasta `TG/` com todo o trabalho realizado nesta conversa e o contrato fechado de `TG/sql/`.
- `TG/.gitignore` — Exclusões de `.venv/`, `__pycache__/`, `config.ini`, `.env`, `*.bak` e ficheiros de editor/SO.

### Validações Efetuadas

- `py_compile` e execução de `TG/loader/gerar_sql_csv.py` sobre `TG/csv/`: **OK** (todas as contagens exatas verificadas).
- Validação estática completa de `TG/sql/00..10`: 17 tabelas de domínio, 31 FKs (3 compostas), 9 UKs compostas, balanço de parênteses e `BEGIN`/`END`, resolução de todas as referências `dbo.*` por ordem de dependência, ausência de `NVARCHAR` em `fn_calcular_hash`, ausência do antipadrão `SET NOCOUNT ON; IF @@ROWCOUNT = 0`, ausência de palavras-passe em claro nos scripts SQL.
- **Execução real em SQL Server 2022 vazio (concluída após PR #1):** `00_run_all.sql` correu sem erros após a correção de `trg_lote_historico_e_recolha` (`Msg 8124` em `04_triggers.sql`), todas as **14 cadeias** do BookLedger ficaram validadas como `Valida` e `10_logins.sql` criou/associou corretamente os 4 *logins* (`app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor`) às respetivas *roles*.

---

## Marco 1.5 — Auditoria de Âmbito Estrito do Elemento 1 (`TG/`)

**Estado:** Concluído — pasta `TG/` verificada a 100% limpa antes de iniciar o código da Aplicação A.

### Resultado da Auditoria
- **Base partilhada intacta:** `TG/csv/` (8 CSV oficiais), `TG/Diagramas/` (7 ficheiros), `TG/sql/` (`00..10`), `TG/loader/gerar_sql_csv.py`, `TG/enunciado.pdf`, `TG/Plano de Divisão de Trabalho - BookLedger.pdf`, `TG/.gitignore`, `TG/README.md`, `TG/CONTEXTO.md`, `TG/CONTEXTO_NOVO.md` e `TG/PROGRESSO.md`.
- **Ficheiros/pastas fora do Elemento 1 encontrados e apagados:** **0** (nenhum dos ficheiros/pastas dos Elementos 2 ou 3 — `app_b_lojas/`, `app_c_consumidor_auditoria/`, `common/ledger.py`, `loader/load_reference_data.py`, `tests/teste2_*`/`teste3_*`/`teste4_*`/`teste6_*`/`run_all.py` — existia em `TG/`).
- **Código interno removido de ficheiros Python de aplicação:** **0** (`TG/common/`, `TG/app_a_produtores/`, `TG/tests/`, `TG/requirements.txt` e `TG/config.example.ini` ainda não foram criados).
- **Validação `py_compile`:** `TG/Diagramas/gerar_erdplus.py` e `TG/loader/gerar_sql_csv.py` compilam sem erros nem *imports* partidos.

---

## Marco 2 — Elemento 1 (Âmbito Estrito: `common/`, `app_a_produtores/` e Testes 1 e 5)

**Estado:** Implementado na branch `feat/elemento1-app-a` e **validado estaticamente e em execução real** em **SQL Server 2025 Express (17.0.1000.7)** (`Teste 1` e `Teste 5` 2× consecutivas sem erros).

### Ficheiros Criados (Elemento 1)
- `TG/requirements.txt` (`pyodbc>=5.0.0`) e `TG/config.example.ini` (alinhado ao login `app_operador` de `sql/10_logins.sql`, sem palavras-passe em claro).
- `TG/loader/definir_passwords_seed.py`: utilitário parametrizado sem palavras-passe em claro para redefinir localmente os hashes `PBKDF2-HMAC-SHA256` das 19 contas *seed* (mantendo o *salt* único por conta).
- `TG/common/`: `__init__.py`, `db.py` (modos `autenticacao = sql` e `autenticacao = windows` com `EXECUTE AS USER`, e tradução PT-PT de erros SQL/ODBC), `auth.py`, `validacao.py`, `ui.py` (`stretch=False` com scroll horizontal/vertical nas `Treeview` e `DialogoLogin` visível em Windows).
- `TG/app_a_produtores/`: `__init__.py`, `__main__.py`, `dados.py`, `logica.py`, `ui.py` (`RF02`, `RF03`, `RF04`, `RF05` e `RF08` com separação rigorosa `ui.py` → `logica.py` → `dados.py`, formatos ISO explícitos e persistência de `notificar_alertas_alta`).
- `TG/tests/`: `_comum.py`, `teste1_importacao_eventos_com_erros.py` e `teste5_correcao.py`.

### Validações Efetuadas (Marco 2)
- `py_compile` sobre todos os 15 ficheiros `.py` do repositório: **OK**.
- Auditoria AST `RNF07`: `app_a_produtores/ui.py` e `common/ui.py` sem quaisquer imports ou referências a `dados.py`, `common.db`, `common.auth` ou `pyodbc`.
- Auditoria de privilégios `rl_operador`: todos os 19 objetos `dbo.*` usados em `dados.py` estão concedidos a `rl_operador` em `07_seguranca.sql` (zero `TRUNCATE`, apenas consultas parametrizadas).
- Testes unitários em memória: `PBKDF2-HMAC-SHA256` alinhado com `loader/gerar_sql_csv.py`, leitura dos CSV oficiais (`355` e `8` linhas), construção de connection string ODBC (instância nomeada e TCP) e pré-visualização CSV de `eventos_com_erros.csv`.
- **Execução real em SQL Server 2025 Express (`localhost\SQLEXPRESS`, `rl_operador` via `EXECUTE AS USER = 'app_operador'`):**
  - `sql/00_run_all.sql` + `sql/10_logins.sql`: **OK** (17 tabelas povoadas, 14 cadeias `Valida`, 4 *logins* provisionados).
  - `tests/teste1_importacao_eventos_com_erros.py`: **OK** (8/8 linhas rejeitadas com os 8 motivos específicos em `dbo.erro_importacao`, 0 eventos/blocos inseridos, `stg_eventos` limpa).
  - `tests/teste5_correcao.py` (**2 execuções consecutivas**): **OK** (imutabilidade confirmada com recusa de `UPDATE dbo.evento` e `DELETE dbo.bloco`; novos blocos `Correcao` #356 e #357 encadeados por SHA-256 em `MIR-FUN-2026-007` mantendo o evento original #132 intacto; `sp_validar_lote` devolveu `Valida` com 24 e 25 blocos).

### Preparação para o Servidor da UBI (`BD_PL1_01` — SQL Server 2019)
- **`sql/10_utilizadores_ubi.sql` + `impersonate_user = app_operador` em `autenticacao = sql`:** criado script idempotente para os 4 utilizadores `WITHOUT LOGIN` + *roles* `rl_*` (sem alterar `sql/10_logins.sql`) e adicionado suporte opcional em `common/db.py` / `config.example.ini` / `loader/definir_passwords_seed.py` para `EXECUTE AS USER` com lista branca (`app_admin`, `app_operador`, `app_gestor_loja`, `app_consumidor`), verificação de privilégios mínimos (`is_dbo = 0`, `rl_operador = 1`) e `REVERT` no fecho; revalidado com `py_compile`, AST `RNF07` e Testes 1 e 5 na instância local.
- **UTF-8 explícito em `dbo.fn_calcular_hash` (`sql/02_funcoes.sql`):** adicionado `COLLATE Latin1_General_100_CI_AS_SC_UTF8` ao `@payload` antes de `HASHBYTES('SHA2_256', ...)` para garantir hashes idênticos ao Python UTF-8 em `BD_PL1_01` (`Latin1_General_CI_AI`), requerendo resselagem dos blocos existentes em `BD_PL1_01`.

---

## Próximos Marcos Pendentes

- [ ] **Capturas de ecrã da App A (Elemento 1):** abrir `python -m app_a_produtores` para recolha de capturas de ecrã para o Capítulo 6 do relatório.
- [ ] **Marco 3 — Elemento 2 e Elemento 3 (outros colegas):** `app_b_lojas/` (+ Testes 2 e 6) e `app_c_consumidor_auditoria/` (+ `common/ledger.py` + Testes 3 e 4).
- [ ] **Marco 4 — Relatório Final e Empacotamento.**
