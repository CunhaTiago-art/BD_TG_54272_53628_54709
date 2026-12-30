# Entrega — Ponto 5 do Plano de Divisão

Regras de entrega, integridade e confirmação, conforme a secção 17 do [enunciado](../docs/enunciado.pdf) e o ponto 5 do [Plano de Divisão de Trabalho](../docs/Plano%20de%20Divisão%20de%20Trabalho%20-%20BookLedger.pdf).

- **Prazo:** domingo, 3 de janeiro de 2027, até às 23h59, no Moodle (data ainda por confirmar).
- **Defesa:** de 4 a 8 de janeiro.

---

## 1. Ficheiros para submeter (nesta pasta)

Os números de aluno vão sempre **por ordem crescente**: `a53628-a54272-a54709`. O nome do repositório (`54272_53628_54709`) não segue essa ordem, por isso não serve de modelo.

| Ficheiro | Conteúdo | Estado (30/12/2026) |
|---|---|---|
| [`a53628-a54272-a54709-bd.sql`](a53628-a54272-a54709-bd.sql) | Script único que recria a estrutura e os dados (`sql/00_run_all.sql` com os scripts 01 a 09 incluídos) | **Pronto e testado** |
| [`a53628-a54272-a54709-app.zip`](a53628-a54272-a54709-app.zip) | Código-fonte das 3 aplicações (incl. «Terminar Sessão» e Makefiles), `common/`, `loader/`, `tests/`, `sql/`, `csv/`, `README.md`, `requirements.txt` e `config.example.ini` (59 ficheiros) | **Pronto e testado** |
| `a53628-a54272-a54709-rel.pdf` | Relatório (LaTeX, estrutura da secção 19) | **Em falta**: o relatório ainda não existe |
| [`SHA256SUMS.txt`](SHA256SUMS.txt) | SHA-256 dos ficheiros acima, para confirmar que o que se submete é o que foi testado | Pronto |

**Como foram testados** (SQL Server 2022, ODBC Driver 18):

- **`bd.sql`**
  - Corre sem erros sem o modo SQLCMD (como no SSMS) e cria a base com as 14 cadeias válidas.
  - Sobre essa base passam **os 6 testes obrigatórios**, os 17 testes unitários e um percurso de ponta a ponta: um lote criado na App A, recebido e vendido na App B e verificado na App C.
  - As três aplicações abrem todos os separadores sem erros.
- **`app.zip`**
  - Extraído numa pasta limpa, não tem `config.ini`, `.env`, executáveis, `__pycache__`, PDF nem a pasta `Moodle/`.
  - A partir dessa pasta, as três aplicações importam e passam os Testes 1, 3 e 6 e os testes unitários.

**O `bd.sql` não cria os logins das aplicações**, porque precisam de palavras-passe. Criam-se depois com `sql/10_logins.sql` (instância local) ou com `sql/10_utilizadores_ubi.sql` (servidor da UBI). O `README.md` do zip explica a instalação completa.

### Voltar a gerar (obrigatório se o código mudar e no dia da entrega)

```bash
python entrega/gerar_entrega.py --saida entrega --relatorio caminho/para/relatorio.pdf
```

O gerador corre primeiro a verificação das regras e aborta se alguma falhar. Depois escreve os 3 ficheiros e o `SHA256SUMS.txt` nesta pasta. Sem `--saida`, os ficheiros vão para `dist/`, que é ignorado pelo Git. Para um ensaio sem relatório, usa-se `--sem-relatorio`.

---

## 2. Verificação contra o enunciado (30/12/2026)

| Secção do enunciado | O que pede | Onde está | Estado |
|---|---|---|---|
| 5 — RF01 | Carregar os CSV validando-os | `loader/gerar_sql_csv.py`, `sql/08`, `sp_importar_*` | Feito: o carregador regenera exatamente o `08_dados_csv_oficiais.sql` versionado |
| 5 — RF02 a RF05, RF08 | App A | `app_a_produtores/` | Feito: Testes 1 e 5 e percurso de ponta a ponta |
| 5 — RF03, RF06, RF08, RF11 | App B | `app_b_lojas/` | Feito: Testes 2 e 6 e percurso de ponta a ponta |
| 5 — RF07 | Alertas automáticos | `sql/04_triggers.sql`, `sp_gerar_alertas_periodicos` | Feito: Teste 2. Os 6 critérios da secção 11 (2 por prioridade) existem no SQL; a base de teste tem alertas de 6 tipos |
| 5 — RF09 a RF12 | App C | `app_c_consumidor_auditoria/` | Feito: Testes 3 e 4 e percurso de ponta a ponta |
| 5 — RNF01 | 3FN, PK `IDENTITY`, FK, `UNIQUE`/`CHECK`/`NOT NULL` | `sql/01` | Feito: 31 FK e 62 CHECK; as 17 tabelas de domínio usam `IDENTITY(1,1)` |
| 5 — RNF02 | Blocos imutáveis | triggers `INSTEAD OF` e `DENY` | Feito: Testes 4 e 5 |
| 5 — RNF03 | Hash das palavras-passe, SQL parametrizado, privilégios mínimos | `common/`, `sql/07` | Feito: R2 e R3 abaixo; escritas recusadas nos Testes 3, 4 e 6 |
| 5 — RNF04 | Evento e bloco numa só transação | `sp_registar_evento` (`sp_getapplock`) | Feito: Teste 6 (nada fica registado quando a operação é recusada) |
| 5 — RNF05 | Índices justificados | `sql/06_indices.sql` (21 índices, comentados por grupo) | Feito; a justificação detalhada vai no relatório |
| 5 — RNF06 | Criar a BD de raiz sem erros; ≥ 10 registos nas tabelas sem CSV | `bd.sql`, `sql/09` | Feito para as 17 tabelas do modelo. **A justificar no relatório:** as tabelas técnicas `erro_importacao` (0 registos, enchida pelas importações) e `segredo_sessao` (1 registo, a chave da sessão) |
| 5 — RNF07 | Interface, lógica e dados separados; mensagens claras | `app_*/ui.py`, `logica.py`, `dados.py` | Feito: R4 abaixo |
| 6 e 7 | Selagem e validação do BookLedger | `sql/02`, `sql/03`, `ledger.py` | Feito: o hash do SQL é igual ao do Python em todos os blocos, também com a colação da UBI |
| 8 | Scripts, SP, UDF, triggers, 6 vistas, índices | `sql/` | Feito: 23 SP, 11 UDF, 8 triggers e 25 vistas, incluindo as 6 obrigatórias |
| 9 | Perfis e permissões | `sql/07`, `sql/10_*` | Feito: 4 roles |
| 10 | 3 aplicações e o percurso completo de um lote | `app_*` | Feito: percurso de ponta a ponta (App A → B → C) |
| 12 | Estatísticas globais e gráfico matplotlib | App C | Feito: valores iguais a contagens diretas na BD |
| 13 | 6 testes obrigatórios | `tests/` | Feito: todos passam numa BD criada pelo `bd.sql` |
| 14.1–14.2 | DER e modelo relacional em ERDPlus | `Diagramas/` | Feito; as imagens da evolução do DER estão em `relatorio/figuras/` |
| 17 | 3 ficheiros | esta pasta | **Falta o `rel.pdf`** |
| 19 | Relatório (capítulos 1 a 14) | — | **Em falta** |
| 20 | Declaração de IA assinada pelos três | [`cap11_declaracao_ia.tex`](cap11_declaracao_ia.tex) | **Rascunho**: faltam dados de cada elemento |

### Em aberto

**Do grupo:**

1. **Relatório** (`rel.pdf`), com o capítulo 11 completo e assinado pelos três.
2. **Nome de a54272** (App A), para o capítulo 11 e para a folha de confirmação (secção 5).
3. **Capítulo 11** ([`cap11_declaracao_ia.tex`](cap11_declaracao_ia.tex)): versões do Google Gemini, do Google Antigravity e do ChatGPT, o que cada elemento fez com elas e como declarar as palavras-passe que foram escritas no Claude Code (secção 20 do enunciado).
4. **Servidor da UBI (`BD_PL1_01`):**
   - Verificado em 30/12 só em leitura, com `~/bookledger-ubi/testar_ubi.sh --com-login`: as 4 roles (`app_operador`, `app_gestor_loja`, `app_consumidor`, `app_admin`) sem `db_owner`, as 4 contas de demonstração, as 14 cadeias oficiais válidas (servidor e Python de acordo) e os privilégios mínimos.
   - **Lote `252`** (criado com `op.gardunha`, sem eventos): apagado da `BD_PL1_01` em 30/12 com `~/bookledger-ubi/apagar_lote_252.sql`; a base voltou a 14 lotes, todos válidos.
   - **Falta aplicar a vista corrigida:** correr na `BD_PL1_01` o `CREATE OR ALTER VIEW dbo.v_estatisticas_globais` de `sql/05_vistas.sql` (há uma cópia pronta em `~/bookledger-ubi/aplicar_vista_estatisticas.sql`). Sem ela, um lote novo ainda sem eventos volta a aparecer como "cadeia comprometida".
5. **Folha de confirmação** (secção 5) assinada pelos três.
6. **No dia 2 ou 3 de janeiro:** voltar a gerar os ficheiros com o relatório e cumprir a lista da secção 4.

**Feito desde 30/12:** opção "Terminar Sessão" nas 3 aplicações (PR #6), Makefiles das Aplicações A e B, correção da vista `v_estatisticas_globais` e caminhos para `Diagramas/` (PR #7). O `bd.sql`, o `app.zip` e o `SHA256SUMS.txt` foram gerados de novo e testados (bd.sql num SQL Server vazio; 6 testes obrigatórios e 17 unitários OK).

---

## 3. Regras de desenvolvimento (verificação automática)

```bash
python entrega/verificar_regras.py
```

| Regra | Origem | Verificação | Resultado (30/12) |
|---|---|---|---|
| R1 — nomes exatos das 17 tabelas | Plano, ponto 5; `Diagramas/esquema_relacional.md` | `CREATE TABLE` em `sql/01_criar_bd_e_tabelas.sql` comparados com o esquema relacional final | OK |
| R2 — só consultas parametrizadas em `pyodbc` | Plano, ponto 5; RNF03 | AST: SQL construído com f-string, `+`, `%` ou `.format` é recusado. Única exceção justificada: `EXECUTE AS USER`, validado por lista branca, em `common/db.py` | OK |
| R3 — nenhuma palavra-passe em claro | Plano, ponto 5; enunciado, secção 20 | `config.ini`, `.env` e `CREDENCIAIS_LOCAIS.md` não estão no Git; não há valores literais de `password`/`PWD` | OK |
| R4 — separação UI / lógica / dados | RNF07 | Nenhum `app_*/ui.py` importa `dados` nem `pyodbc` | OK |

Não é possível verificar automaticamente a regra *"não introduzir dados pessoais em ferramentas de IA"*. Cada elemento confirma-a na folha abaixo. Ver também a nota no início de [`cap11_declaracao_ia.tex`](cap11_declaracao_ia.tex).

---

## 4. Lista de verificação final (2 a 3 de janeiro)

Os pontos 1, 2, 3 e 6 foram verificados em 30/12 na branch `reorganizacao`. Têm de ser repetidos com a versão final.

- [x] As três aplicações (A, B e C) estão na `main` e aparecem no `app.zip` (com PR #6 «Terminar Sessão» incluído). O gerador avisa se faltar alguma.
- [ ] `bd.sql` corre sem erros numa instância vazia e `sp_validar_todos` devolve 14/14 cadeias válidas.
- [ ] Os 6 testes obrigatórios passam sobre a BD recriada a partir do `bd.sql`.
- [ ] O relatório tem os capítulos 1 a 14 da secção 19, a capa com os elementos por ordem crescente do número de aluno e o cap. 11 ([cap11_declaracao_ia.tex](cap11_declaracao_ia.tex)) preenchido e assinado pelos três.
- [ ] `python entrega/gerar_entrega.py --saida entrega --relatorio …` corre sem avisos.
- [ ] O `app.zip` foi aberto numa pasta limpa e não contém `config.ini`, executáveis nem `__pycache__`.
- [ ] Os 3 ficheiros foram submetidos no Moodle antes das 23h59 e os SHA-256 conferidos com o `SHA256SUMS.txt`.
- [ ] **Plano B:** se o Moodle falhar, enviar os mesmos 3 ficheiros até à mesma hora ao docente do turno, com o assunto `[BD2627] TP a53628-a54272-a54709`. O endereço é `jmuranho@ubi.pt` para o TP1 e `rcardoso@ubi.pt` para os turnos TP2 a TP6.

---

## 5. Folha de confirmação (plano, ponto 5)

Cada elemento confirma que domina e sabe explicar, sem apoio de ferramentas externas, todo o código e SQL que entrega. Confirma também que declarou toda a utilização de IA no capítulo 11 e que não introduziu dados pessoais nem palavras-passe nessas ferramentas.

| Nome do elemento | N.º de aluno | Aplicação atribuída | Acordo / rubrica |
|---|---|---|---|
| Ivan Bonifácio | a53628 | App C — Consumidor e Auditoria | |
| | a54272 | App A — Produtores | |
| Rodrigo Cerdeira | a54709 | App B — Lojas | |
