SHELL := /bin/bash
PROJECT_ROOT := $(abspath ..)
PYTHON ?= $(PROJECT_ROOT)/.venv/bin/python

.PHONY: all pdf figuras check entrega clean help

all: pdf

# Gera as figuras (diagramas ERDPlus, esquemas) e os apêndices SQL; não precisa de base de dados
figuras:
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" relatorio/scripts/gerar_diagramas_erdplus.py
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" relatorio/scripts/gerar_esquemas.py
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" relatorio/scripts/gerar_apendices.py

# Verifica se os pacotes LaTeX do modelo do DI estão instalados
check:
	@falta=0; for f in memoir.cls fourier.sty listings.sty float.sty tocbibind.sty ptmr8t.tfm; do \
		kpsewhich $$f >/dev/null || { echo "Falta: $$f"; falta=1; }; done; \
	kpsewhich portuguese.ldf >/dev/null || kpsewhich portuges.ldf >/dev/null || { echo "Falta: babel (português)"; falta=1; }; \
	if [ $$falta = 1 ]; then echo "Instale: sudo apt install texlive-latex-extra texlive-lang-portuguese texlive-fonts-recommended texlive-fonts-extra"; exit 1; fi; \
	echo "Pacotes LaTeX: OK"

pdf: check
	pdflatex -interaction=nonstopmode -halt-on-error main.tex >/dev/null
	bibtex main >/dev/null
	pdflatex -interaction=nonstopmode -halt-on-error main.tex >/dev/null
	pdflatex -interaction=nonstopmode -halt-on-error main.tex >/dev/null
	@grep -q "A COMPLETAR" <(pdftotext main.pdf - 2>/dev/null) && echo "AVISO: o PDF ainda tem partes [A COMPLETAR]" || true
	@echo "Gerado: relatorio/main.pdf"

# Gera os 3 ficheiros de entrega com este relatório (ver entrega/README.md)
entrega: pdf
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" entrega/gerar_entrega.py --saida entrega --relatorio relatorio/main.pdf

clean:
	rm -f main.{aux,bbl,blg,lof,lot,lol,toc,out,log} capitulos/*.aux

help:
	@echo "make figuras   Gera as figuras e os apêndices SQL"
	@echo "make check     Verifica os pacotes LaTeX necessários"
	@echo "make pdf       Compila relatorio/main.pdf (pdflatex + bibtex)"
	@echo "make entrega   Compila e gera os ficheiros de entrega em entrega/"
	@echo "make clean     Remove os ficheiros temporários do LaTeX"
