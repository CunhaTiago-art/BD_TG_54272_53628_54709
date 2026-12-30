SHELL := /bin/bash

PROJECT_ROOT := $(abspath ..)
VENV := $(PROJECT_ROOT)/.venv
PYTHON := $(VENV)/bin/python
SYSTEM_PYTHON ?= python3
PACKAGE := app_b_lojas
# Argumentos do Teste 2 (ex.: make test TESTE2_ARGS=--gerar)
TESTE2_ARGS ?=

.PHONY: all help venv setup install config check check-db compile run test clean

all: compile

venv:
	@if [ ! -x "$(PYTHON)" ]; then \
		cd "$(PROJECT_ROOT)" && $(SYSTEM_PYTHON) -m venv .venv; \
	fi

setup: install

install: venv
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" -m pip install -r requirements.txt

config:
	@if [ -f "$(PROJECT_ROOT)/config.ini" ]; then \
		echo "config.ini já existe; não foi alterado."; \
	else \
		cp "$(PROJECT_ROOT)/config.example.ini" "$(PROJECT_ROOT)/config.ini"; \
		echo "Criado config.ini; preencha as ligações ao SQL Server."; \
	fi

check: venv
	@"$(PYTHON)" -c "import pyodbc" 2>/dev/null || { echo "Faltam os requisitos Python no .venv (pyodbc, matplotlib). Execute primeiro: make setup"; exit 1; }
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" -c 'import pyodbc; drivers = pyodbc.drivers(); supported = ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server"); print("pyodbc:", pyodbc.version); print("Driver ODBC:", next((d for d in supported if d in drivers), "em falta")); assert any(d in drivers for d in supported), "Instale o Microsoft ODBC Driver 18 ou 17 for SQL Server";'
	@test -f "$(PROJECT_ROOT)/config.ini" || { echo "Falta config.ini; execute make config e preencha-o."; exit 1; }

check-db: check
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" -c 'from common.db import abrir_ligacao; bd = abrir_ligacao(secao_credenciais="gestor_loja"); print("Ligação ao SQL Server: OK"); bd.fechar()'

compile: venv
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" -m compileall -q "$(PACKAGE)" common

run: check
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" -m "$(PACKAGE)"

test: install check
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" tests/teste2_alerta_quebra_frio.py $(TESTE2_ARGS)
	cd "$(PROJECT_ROOT)" && "$(PYTHON)" tests/teste6_venda_lote_recolhido.py

clean:
	find "$(PROJECT_ROOT)/$(PACKAGE)" "$(PROJECT_ROOT)/common" -type f -name '*.py[co]' -delete
	find "$(PROJECT_ROOT)/$(PACKAGE)" "$(PROJECT_ROOT)/common" -type d -name '__pycache__' -empty -delete

help:
	@echo "Targets da Aplicação B (execute na pasta app_b_lojas):"
	@echo "  make setup     Cria o ambiente virtual e instala os requisitos Python"
	@echo "  make config    Cria config.ini a partir do exemplo, sem sobrescrever"
	@echo "  make check     Verifica pyodbc, ODBC Driver 18/17 e config.ini"
	@echo "  make check-db  Testa a ligação SQL Server com o perfil gestor_loja"
	@echo "  make compile   Compila a aplicação e os módulos comuns"
	@echo "  make run       Abre a Aplicação B"
	@echo "  make test      Executa os Testes obrigatórios 2 e 6 (escrevem na BD do config.ini)"
	@echo "                TESTE2_ARGS=--gerar cria nova quebra de frio se não houver alerta ativo"
	@echo "  make clean     Remove bytecode e diretórios __pycache__"
