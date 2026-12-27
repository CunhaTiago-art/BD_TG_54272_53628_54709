"""Testes unitários da Aplicação C (sem base de dados).

Cobrem a verificação do BookLedger em Python (ledger.py) e as validações da camada de
lógica, com uma camada de dados falsa. Complementam os Testes Obrigatórios 3 e 4, que
correm contra o SQL Server.

Executar a partir da raiz do repositório:
    python tests/unitarios_app_c.py
"""

from __future__ import annotations

import hashlib
import os
import secrets
import sys
import tempfile
import unittest
from datetime import datetime
from decimal import Decimal
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
if str(RAIZ) not in sys.path:
    sys.path.insert(0, str(RAIZ))

from app_c_consumidor_auditoria import ledger  # noqa: E402
from app_c_consumidor_auditoria.logica import DemonstracaoFraude, LogicaAdmin  # noqa: E402
from common.auth import SessaoUtilizador, calcular_hash_password  # noqa: E402
from common.validacao import ErroValidacao  # noqa: E402

DATA = datetime(2026, 2, 20, 4, 0, 0)
# Palavras-passe de teste geradas a cada execução (nunca escritas no código)
PW_VALIDA = secrets.token_urlsafe(12)
PW_OUTRA = secrets.token_urlsafe(12)
PW_CURTA = PW_VALIDA[:5]


def _cadeia(n: int = 4, id_lote: int = 10) -> list[dict]:
    """Cadeia íntegra de n blocos, selada como na base de dados."""
    linhas, anterior = [], ledger.HASH_GENESE
    for i in range(1, n + 1):
        linha = {
            "id_lote": id_lote, "id_evento": 100 + i, "ordem_lote": i,
            "tipo_evento": "Transporte" if i > 1 else "Captura", "id_empresa": 3,
            "localizacao": f"Local {i} → destino", "data_hora": DATA.replace(day=i),
            "temperatura": Decimal("2.50") if i % 2 else None,
            "id_bloco": 500 + i, "hash_anterior": anterior, "valor_aleatorio": 1000 + i,
        }
        linha["hash_actual"] = ledger.calcular_hash(**{
            k: linha[k] for k in ("id_lote", "id_evento", "tipo_evento", "id_empresa", "localizacao",
                                  "data_hora", "temperatura", "hash_anterior", "valor_aleatorio")
        })
        anterior = linha["hash_actual"]
        linhas.append(linha)
    return linhas


class TestesLedger(unittest.TestCase):
    def test_formato_temperatura_igual_ao_sql(self) -> None:
        self.assertEqual(ledger.formatar_temperatura(None), "NULL")
        self.assertEqual(ledger.formatar_temperatura(Decimal("0")), "0.00")
        self.assertEqual(ledger.formatar_temperatura(Decimal("-0.00")), "0.00")
        self.assertEqual(ledger.formatar_temperatura(Decimal("4")), "4.00")
        self.assertEqual(ledger.formatar_temperatura(Decimal("-18.5")), "-18.50")

    def test_payload_e_hash(self) -> None:
        campos = dict(
            id_lote=10, id_evento=22, tipo_evento="Captura", id_empresa=None,
            localizacao="Mar de Barents", data_hora=DATA, temperatura=None,
            hash_anterior="ab" * 32, valor_aleatorio=987,
        )
        payload = ledger.montar_payload(**campos)
        self.assertEqual(
            payload, f"10|22|Captura||Mar de Barents|2026-02-20T04:00:00|NULL|{'AB' * 32}|987"
        )
        self.assertEqual(
            ledger.calcular_hash(**campos), hashlib.sha256(payload.encode("utf-8")).hexdigest().upper()
        )

    def test_hash_do_enunciado(self) -> None:
        """Exemplo da secção 7.1 do enunciado (SHA-256 de 'Bacalhau da Noruega')."""
        self.assertEqual(
            hashlib.sha256("Bacalhau da Noruega".encode("utf-8")).hexdigest().upper(),
            "B4FFF2AF574E0C2C6D710084A9DCB1B9A50044134FD298FC0506C8DD06D9D69A",
        )

    def test_cadeia_valida(self) -> None:
        res = ledger.verificar_cadeia(_cadeia())
        self.assertTrue(res.valida)
        self.assertEqual((res.num_eventos, res.num_blocos), (4, 4))
        self.assertIsNone(res.id_bloco_falha)

    def test_ordem_das_linhas_nao_interessa(self) -> None:
        self.assertTrue(ledger.verificar_cadeia(list(reversed(_cadeia()))).valida)

    def test_dados_alterados_cadeia_comprometida(self) -> None:
        linhas = _cadeia()
        linhas[2]["temperatura"] = Decimal("9.99")
        res = ledger.verificar_cadeia(linhas)
        self.assertEqual(res.resultado, ledger.CADEIA_COMPROMETIDA)
        self.assertEqual((res.id_bloco_falha, res.id_evento_falha), (503, 103))
        # Os blocos seguintes continuam encadeados: só o bloco alterado falha
        self.assertEqual([b.estado for b in res.blocos].count(ledger.VALIDA), 3)

    def test_bloco_apagado_encadeamento_quebrado(self) -> None:
        linhas = _cadeia()
        del linhas[1]
        res = ledger.verificar_cadeia(linhas)
        self.assertEqual(res.resultado, ledger.ENCADEAMENTO_QUEBRADO)
        self.assertEqual(res.id_bloco_falha, 503)

    def test_evento_sem_bloco(self) -> None:
        linhas = _cadeia()
        linhas[3].update(id_bloco=None, hash_anterior=None, hash_actual=None, valor_aleatorio=None)
        res = ledger.verificar_cadeia(linhas)
        self.assertEqual(res.resultado, ledger.EVENTO_NAO_SELADO)
        self.assertEqual((res.id_bloco_falha, res.id_evento_falha), (None, 104))

    def test_sem_eventos(self) -> None:
        self.assertEqual(ledger.verificar_cadeia([]).resultado, ledger.SEM_BLOCOS)


class DadosFalsos:
    """Camada de dados falsa: regista as chamadas em vez de aceder à BD."""

    def __init__(self) -> None:
        self.chamadas: list[tuple[str, dict]] = []

    def criar_utilizador(self, **kw):
        self.chamadas.append(("criar", kw))
        return {"id_utilizador": 99, "username": kw["username"], "perfil": kw["perfil"]}

    def atualizar_utilizador(self, **kw):
        self.chamadas.append(("atualizar", kw))
        return {"id_utilizador": kw["id_utilizador"], "username": "x"}

    def quebras_frio_evolucao(self):
        return [
            {"ano_mes": "2026-03", "total_quebras": 1, "quebras_nivel_3": 1, "quebras_nivel_4": 0},
            {"ano_mes": "2026-02", "total_quebras": 2, "quebras_nivel_3": 0, "quebras_nivel_4": 2},
            {"ano_mes": "2026-03", "total_quebras": 2, "quebras_nivel_3": 1, "quebras_nivel_4": 1},
        ]


# Ficheiro de alterações pendentes só destes testes (nunca o da pasta do utilizador)
os.environ["BOOKLEDGER_FRAUDE_PENDENTE"] = str(
    Path(tempfile.mkdtemp(prefix="unitarios_app_c_")) / "fraude_pendente.json"
)


def _admin() -> tuple[LogicaAdmin, DadosFalsos]:
    sessao = SessaoUtilizador(1, "admin", "Admin", "Administrador", None, None, None, None, True)
    dados = DadosFalsos()
    return LogicaAdmin(dados, sessao, abrir_fraude=lambda: None), dados  # type: ignore[arg-type]


class TestesLogicaAdmin(unittest.TestCase):
    def test_criar_utilizador_guarda_so_o_hash(self) -> None:
        logica, dados = _admin()
        logica.criar_utilizador(
            username="novo.user", nome=" Ana ", perfil="Consumidor", id_empresa=7,
            password=PW_VALIDA, confirmacao=PW_VALIDA,
        )
        kw = dados.chamadas[0][1]
        self.assertEqual((kw["nome"], kw["id_empresa"]), ("Ana", None))  # consumidor sem empresa
        self.assertNotIn(PW_VALIDA, str(kw))
        self.assertEqual(len(kw["password_salt"]), 32)
        self.assertEqual(
            kw["password_hash"], calcular_hash_password(PW_VALIDA, kw["password_salt"], kw["iteracoes"])
        )

    def test_validacoes_de_utilizador(self) -> None:
        logica, dados = _admin()
        base = dict(nome="Nome", perfil="Consumidor", id_empresa=None,
                    password=PW_VALIDA, confirmacao=PW_VALIDA)
        for alteracao, mensagem in (
            ({"username": "a b"}, "Nome de utilizador"),
            ({"username": "ok.user", "password": PW_CURTA, "confirmacao": PW_CURTA}, "pelo menos"),
            ({"username": "ok.user", "confirmacao": PW_OUTRA}, "não coincidem"),
            ({"username": "ok.user", "perfil": "Operador"}, "empresa fornecedora"),
            ({"username": "ok.user", "perfil": "GestorLoja"}, "loja"),
            ({"username": "ok.user", "perfil": "Root"}, "perfil válido"),
            ({"username": "ok.user", "nome": "  "}, "obrigatório"),
        ):
            with self.subTest(alteracao), self.assertRaisesRegex(ErroValidacao, mensagem):
                logica.criar_utilizador(**{**base, **alteracao})
        self.assertEqual(dados.chamadas, [])

    def test_admin_nao_se_pode_bloquear(self) -> None:
        logica, dados = _admin()
        for kw in ({"ativo": False, "perfil": "Administrador"}, {"ativo": True, "perfil": "Consumidor"}):
            with self.assertRaisesRegex(ErroValidacao, "própria conta"):
                logica.atualizar_utilizador(
                    id_utilizador=1, nome="Admin", id_empresa=None, notificar_alertas_alta=True, **kw
                )
        # Outra conta pode ser desativada; sem palavra-passe nova, não se envia hash
        logica.atualizar_utilizador(
            id_utilizador=2, nome="Outro", perfil="Consumidor", id_empresa=None, ativo=False,
            notificar_alertas_alta=False,
        )
        self.assertIsNone(dados.chamadas[0][1]["password_hash"])

    def test_serie_quebras_frio_por_mes(self) -> None:
        logica, _ = _admin()
        self.assertEqual(
            logica.serie_quebras_frio(),
            [
                {"ano_mes": "2026-02", "total": 2, "nivel_3": 0, "nivel_4": 2},
                {"ano_mes": "2026-03", "total": 3, "nivel_3": 2, "nivel_4": 1},
            ],
        )

    def test_valores_da_fraude(self) -> None:
        logica, _ = _admin()
        self.assertEqual(logica.fraude.validar_novo_valor("temperatura", "-3,5"), Decimal("-3.50"))
        self.assertEqual(logica.fraude.validar_novo_valor("localizacao", " Porto "), "Porto")
        for campo, valor in (("temperatura", "99"), ("temperatura", ""), ("localizacao", ""), ("id_empresa", "1")):
            with self.subTest(campo=campo, valor=valor), self.assertRaises(ErroValidacao):
                logica.fraude.validar_novo_valor(campo, valor)
        with self.assertRaisesRegex(ErroValidacao, "Não há nenhuma"):
            logica.fraude.repor()


class TestesFraudePendente(unittest.TestCase):
    """O valor original sobrevive a um fecho a meio da demonstração."""

    def tearDown(self) -> None:
        Path(os.environ["BOOKLEDGER_FRAUDE_PENDENTE"]).unlink(missing_ok=True)

    def test_grava_e_recupera_valores(self) -> None:
        logica, _ = _admin()
        self.assertFalse(logica.fraude.recuperada)
        for original, novo in ((Decimal("2.60"), Decimal("-0.90")), ("Mar de Barents", "Mar do Norte"), (None, Decimal("5"))):
            with self.subTest(original=original):
                pendente = {
                    "id_lote": 10, "id_evento": 26, "ordem_lote": 5, "campo": "temperatura",
                    "original": original, "novo": novo, "inicio": DATA,
                    "servidor": "srv", "base_dados": "RastreabilidadeBD",
                }
                logica.fraude._gravar_pendente(pendente)
                recuperada = DemonstracaoFraude(logica, lambda: None)  # type: ignore[arg-type]
                self.assertTrue(recuperada.recuperada)
                self.assertEqual(recuperada.pendente, pendente)
                self.assertIs(type(recuperada.pendente["original"]), type(original))

    def test_ficheiro_danificado_nao_impede_abrir(self) -> None:
        Path(os.environ["BOOKLEDGER_FRAUDE_PENDENTE"]).write_text("{ isto não é JSON", encoding="utf-8")
        logica, _ = _admin()  # a aplicação abre na mesma
        self.assertIsNone(logica.fraude.pendente)
        self.assertIn("não pode ser lido", logica.fraude.erro_pendente or "")
        with self.assertRaisesRegex(ErroValidacao, "não pode ser lido"):
            logica.fraude.adulterar(10, 26, "temperatura", "1")


class TestesEstatisticas(unittest.TestCase):
    def test_novos_lotes_por_fornecedor_e_por_pais(self) -> None:
        linhas = [
            {"nome_fornecedor": "Frutas", "pais_origem": "PT", "total_novos_lotes": 2},
            {"nome_fornecedor": "Pescas", "pais_origem": "NO", "total_novos_lotes": 1},
            {"nome_fornecedor": "Pescas", "pais_origem": "PT", "total_novos_lotes": 1},
        ]
        self.assertEqual(
            LogicaAdmin._agrupar_novos(linhas, "nome_fornecedor", "pais_origem"),
            [{"nome": "Frutas", "lotes": 2, "outros": "PT"}, {"nome": "Pescas", "lotes": 2, "outros": "NO, PT"}],
        )
        self.assertEqual(
            LogicaAdmin._agrupar_novos(linhas, "pais_origem", "nome_fornecedor"),
            [{"nome": "PT", "lotes": 3, "outros": "Frutas, Pescas"}, {"nome": "NO", "lotes": 1, "outros": "Pescas"}],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
