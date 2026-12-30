# Relatório (LaTeX)

Relatório do trabalho, com a estrutura da secção 19 do enunciado. Usa o modelo de relatórios de projeto do DI (classe `memoir`).

## Estrutura

| Ficheiro | Conteúdo |
|---|---|
| `main.tex` | Preâmbulo do modelo do DI |
| `estilo.tex` | Definições partilhadas: cores, `listings`, `\acompletar{}` e `\cod{}` |
| `corpo.tex` | Ordem dos capítulos (capa, elementos iniciais, capítulos 1 a 14) |
| `capitulos/` | Um ficheiro por capítulo. O capítulo 11 vem de [`../entrega/cap11_declaracao_ia.tex`](../entrega/cap11_declaracao_ia.tex) |
| `bibliografia.bib` | Referências (estilo IEEE, `ieeetr`) |
| `figuras/` | DER v1–v3 e esquema relacional (gerados dos `.erdplus`), esquemas da solução, logótipo e `capturas/` (capturas de ecrã das 3 aplicações) |
| `apendices/` | Cópias em ASCII dos scripts SQL incluídos no capítulo 14 |
| `scripts/` | Geradores das figuras e dos apêndices |

## Compilar

São precisos os pacotes LaTeX do modelo do DI. No Ubuntu, instalam-se com:

```bash
sudo apt install texlive-latex-extra texlive-lang-portuguese texlive-fonts-recommended texlive-fonts-extra
```

Depois, a partir desta pasta:

```bash
make check      # confirma os pacotes
make pdf        # gera main.pdf
make entrega    # gera main.pdf e os 3 ficheiros de entrega em ../entrega/
```

O `make figuras` volta a gerar as figuras e os apêndices (só é preciso se os `.erdplus` ou os scripts SQL mudarem).

## Antes da entrega

Procurar **`A COMPLETAR`** em `capitulos/` e em `../entrega/cap11_declaracao_ia.tex`. Todo o texto já está escrito; as marcas que restam são revisões que só cada elemento pode fazer:

- Agradecimentos: rever o texto.
- Capítulo 8: cada elemento revê e reescreve a sua subsecção (a proposta resume o histórico do repositório).
- Capítulo 10: o grupo revê o epílogo (proposta) e confirma que corresponde à sua opinião.
- Capítulo 11: o que cada elemento reviu, alterou ou testou; se as palavras-passe já foram alteradas; e cada elemento confirma a frase "As restantes partes foram realizadas sem IA".

O `make pdf` avisa se o PDF ainda tiver partes `A COMPLETAR`.

As capturas de ecrã foram tiradas na base de testes local, a 30/12/2026, com as contas de demonstração.
