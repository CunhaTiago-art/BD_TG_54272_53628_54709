# Entrega — Ponto 5 do Plano de Divisão

Regras de entrega, integridade e confirmação, conforme a secção 17 do [enunciado](../docs/enunciado.pdf) e o ponto 5 do [Plano de Divisão de Trabalho](../docs/Plano%20de%20Divisão%20de%20Trabalho%20-%20BookLedger.pdf).

**Prazo:** domingo, 3 de janeiro de 2027, até às 23h59, no Moodle (data ainda por confirmar). **Defesa:** de 4 a 8 de janeiro.

## Estado (27 dez 2026)

- [x] Verificador de regras e gerador de entrega concluídos: as 4 regras passam.
- [x] As três aplicações (A, B e C) estão no `app.zip`, que tem 56 ficheiros, só código-fonte, sem `config.ini`, executáveis, `__pycache__`, PDF nem `Moodle/`.
- [x] `bd.sql` gerado a partir da versão atual e testado em SQL Server 2022, sem modo SQLCMD:
  - corre sem erros;
  - 14/14 cadeias `Valida`;
  - **os 6 testes obrigatórios passam sobre a base criada por ele**.
- [ ] **Falta (depende do grupo):**
  - o relatório em PDF (`rel.pdf`);
  - os nomes de cada número de aluno;
  - as ferramentas de IA usadas por cada elemento (cap. 11 e folha de confirmação);
  - o teste no servidor da UBI;
  - o ensaio final de 2 a 3 de janeiro (lista abaixo).

## Ficheiros a submeter

Os números de aluno vão sempre **por ordem crescente**: `a53628-a54272-a54709`. O nome do repositório (`54272_53628_54709`) não segue essa ordem, por isso não serve de modelo.

| Ficheiro | Conteúdo | Origem |
|---|---|---|
| `a53628-a54272-a54709-bd.sql` | Script único que recria a estrutura e os dados | `sql/00_run_all.sql` com os `:r` expandidos (01 a 09) |
| `a53628-a54272-a54709-app.zip` | Código-fonte limpo das aplicações | ficheiros versionados no git, sem PDF, zip, imagens nem `config.ini` |
| `a53628-a54272-a54709-rel.pdf` | Relatório | PDF final compilado do LaTeX |

```bash
python entrega/gerar_entrega.py --relatorio caminho/para/relatorio.pdf
```

Os ficheiros ficam em `dist/` (ignorado pelo git), juntamente com o `SHA256SUMS.txt`. Para um ensaio sem o relatório, usar `--sem-relatorio`.

O `bd.sql` corre no SSMS sem o modo SQLCMD. Os logins das aplicações não estão incluídos, porque precisam de palavras-passe. Criam-se depois com `sql/10_logins.sql`, ou com `sql/10_utilizadores_ubi.sql` no servidor da UBI.

## Regras de desenvolvimento (verificação automática)

```bash
python entrega/verificar_regras.py
```

| Regra | Origem | Verificação |
|---|---|---|
| R1 — nomes exatos das 17 tabelas | Plano, ponto 5; `docs/diagramas/esquema_relacional.md` | `CREATE TABLE` em `sql/01_criar_bd_e_tabelas.sql` comparados com o esquema relacional final |
| R2 — só consultas parametrizadas em `pyodbc` | Plano, ponto 5; RNF03 | AST: SQL construído com f-string, `+`, `%` ou `.format` é recusado. Única exceção justificada: `EXECUTE AS USER`, validado por lista branca, em `common/db.py` |
| R3 — nenhuma palavra-passe em claro | Plano, ponto 5; enunciado, secção 20 | `config.ini`, `.env` e `CREDENCIAIS_LOCAIS.md` não estão no git; não há valores literais de `password`/`PWD` |
| R4 — separação UI / lógica / dados | RNF07 | Nenhum `app_*/ui.py` importa `dados` nem `pyodbc` |

O gerador corre a verificação primeiro e aborta se alguma regra falhar. Não é possível verificar automaticamente a regra *"não introduzir dados pessoais em ferramentas de IA"*: cada elemento confirma-a na folha abaixo.

## Lista de verificação final (2 a 3 de janeiro)

- [ ] As três aplicações (A, B, C) estão na `main` e aparecem no `app.zip`. O gerador avisa se faltar alguma.
- [ ] `bd.sql` corre sem erros numa instância vazia e `sp_validar_todos` devolve 14/14 cadeias válidas.
- [ ] Os 6 testes obrigatórios passam sobre a BD recriada a partir do `bd.sql`.
- [ ] O relatório tem os capítulos 1 a 14 da secção 19, a capa com os elementos por ordem crescente do número de aluno e o cap. 11 ([cap11_declaracao_ia.tex](cap11_declaracao_ia.tex)) preenchido e assinado pelos três.
- [ ] `python entrega/gerar_entrega.py --relatorio …` corre sem avisos.
- [ ] O `app.zip` foi aberto numa pasta limpa e não contém `config.ini`, executáveis nem `__pycache__`.
- [ ] Os 3 ficheiros foram submetidos no Moodle antes das 23h59 e os SHA-256 conferidos com o `SHA256SUMS.txt`.
- [ ] **Plano B:** se o Moodle falhar, enviar os mesmos 3 ficheiros até à mesma hora ao docente do turno, com o assunto `[BD2627] TP a53628-a54272-a54709`. O endereço é `jmuranho@ubi.pt` para o TP1 e `rcardoso@ubi.pt` para os turnos TP2 a TP6.

## Folha de confirmação (plano, ponto 5)

Cada elemento confirma que domina e sabe explicar, sem apoio de ferramentas externas, todo o código e SQL que entrega. Confirma também que declarou toda a utilização de IA no cap. 11 e que não introduziu dados pessoais nem palavras-passe nessas ferramentas.

| Nome do elemento | N.º de aluno | Aplicação atribuída | Acordo / rubrica |
|---|---|---|---|
| | a53628 | | |
| | a54272 | | |
| | a54709 | | |
