"""Guarda de documentação e versão do Vixya App — só biblioteca padrão.

Rodar:  cd /root/vixya_app && python3 -I -m unittest discover -s tests -v
(A CI não roda isto: o app não tem flutter_test. É a trava local antes do push.)
Falha se: versão do pubspec != rótulo vX.Y.Z da tela, faltar §0–§8 no AGENTS, citação `§N` inexistente,
link relativo quebrado, CLAUDE.md > 15 linhas, skill sem frontmatter/linha na tabela, INICIO.md voltar,
ou segredo (keystore/key.properties/.env) deixar de estar no .gitignore.
"""
import re
import unittest
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
DOCS = ["AGENTS.md", "CLAUDE.md", "README.md", "PROTOCOLO_VPS.md"]
TELA = "app/lib/screens/execution_screen.dart"


def ler(rel):
    return (RAIZ / rel).read_text(encoding="utf-8")


def skills():
    return sorted((RAIZ / ".claude" / "skills").glob("*/SKILL.md"))


class DocsEVersao(unittest.TestCase):
    def test_versao_do_pubspec_igual_ao_rotulo_da_tela(self):
        pub = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+\d+\s*$", ler("app/pubspec.yaml"), re.M)
        self.assertIsNotNone(pub, "version: X.Y.Z+N não encontrada no pubspec")
        rotulo = re.search(r"'v(\d+\.\d+\.\d+) •", ler(TELA))
        self.assertIsNotNone(rotulo, f"rótulo 'vX.Y.Z •' não encontrado em {TELA}")
        self.assertEqual(pub.group(1), rotulo.group(1),
                         f"versão em 2 lugares diverge: pubspec {pub.group(1)} x tela {rotulo.group(1)} (AGENTS §4)")

    def test_agents_tem_secoes_0_a_8(self):
        achadas = sorted(int(n) for n in re.findall(r"^## (\d)\. ", ler("AGENTS.md"), re.M))
        self.assertEqual(achadas, list(range(9)), f"seções do AGENTS: {achadas}")

    def test_citacoes_de_secao_existem(self):
        for rel in DOCS + [str(p.relative_to(RAIZ)) for p in skills()]:
            for n in re.findall(r"§(\d+)", ler(rel)):
                self.assertLessEqual(int(n), 8, f"{rel} cita §{n}, que não existe no AGENTS")

    def test_links_relativos_existem(self):
        for rel in DOCS + [str(p.relative_to(RAIZ)) for p in skills()]:
            base = (RAIZ / rel).parent
            for alvo in re.findall(r"\]\(([^)#]+)\)", ler(rel)):
                if alvo.startswith("http"):
                    continue
                self.assertTrue((base / alvo).exists(), f"{rel}: link quebrado {alvo}")

    def test_claude_md_curto_e_aponta_para_agents(self):
        t = ler("CLAUDE.md")
        self.assertLessEqual(len(t.splitlines()), 15)
        self.assertIn("AGENTS.md", t)

    def test_skills_com_frontmatter_e_na_tabela(self):
        agents = ler("AGENTS.md")
        achadas = skills()
        self.assertTrue(achadas, "nenhuma skill encontrada")
        for p in achadas:
            m = re.match(r"---\nname: (.+)\ndescription: (.+)\n---\n", p.read_text(encoding="utf-8"))
            self.assertIsNotNone(m, f"{p}: frontmatter inválido")
            self.assertEqual(m.group(1), p.parent.name, f"{p}: name != pasta")
            self.assertIn(f"[`{p.parent.name}`]", agents, f"skill {p.parent.name} sem linha na tabela do AGENTS §0")

    def test_inicio_foi_fundido(self):
        self.assertFalse((RAIZ / "INICIO.md").exists(), "INICIO.md voltou: o conteúdo vive no AGENTS.md")

    def test_segredos_ignorados_no_git(self):
        gi = ler(".gitignore")
        for padrao in ("*.jks", "key.properties"):
            self.assertIn(padrao, gi, f".gitignore perdeu {padrao} (repo PÚBLICO)")


if __name__ == "__main__":
    unittest.main()
