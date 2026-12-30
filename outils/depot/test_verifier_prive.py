#!/usr/bin/env python3
"""Vérifie verifier_prive.py dans un dépôt jetable : python3 outils/depot/test_verifier_prive.py"""
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

OUTIL = pathlib.Path(__file__).resolve().parent / "verifier_prive.py"
# Écrits en deux morceaux, pour que ce fichier passe lui-même le contrôle.
MAUVAIS = {"clé": "cle = gh" + "p_" + "a1" * 12, "courriel": "quelqu.un@" + "exemple.fr", "machine": "ssh 192.168." + "1.20",
           "dossier": "/ho" + "me/marie/jeu", "windows": "/mnt/c/Us" + "ers/Marie Dupont/Bureau", "agent": "a" + "0123456789abcdef",
           "mot": "demande à Zébulon"}
# Les tracés des sept icônes de l'arbre de talents (assets/icones/talents/), là où leurs nombres collés ressemblent à une
# adresse de machine. Coupés en deux, eux aussi, pour que ce fichier passe le contrôle.
TRACES = {"belier": "25.875 3.25." + "5.5-108.938 108.938", "carquois_vivant": "13.883-19.154." + "04.002 29.424-40.588",
          "clouante": "11.26 19.447." + "134.276c1.7 3.442", "dernier_souffle": "-30.5 153.53." + "003.01-.005.023",
          "feinte": "-41.277 7.29." + "484.607-15.91 2.47", "foudre_en_chaine": "9.343 27.406." + "03.03L191 280.22",
          "tempete_fleches": "-305.5 259.374." + "69.687 104.75-47.467"}
ICONE = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><path fill="#fff" d="M10 10l{}z"/></svg>'
ADRESSE = "10.20." + "30.40"
BONS = ["~/.config/mon-jeu/outils.conf", "/home/<nom>/jeu", "/mnt/c/Users/$NOM/x", "http://127.0.0.1:8080", "mcp==2.4.1",
        "les zébulons sautent", "secret = tirer()", 'SECRET = "secret-du-test"']


class TestVerifier(unittest.TestCase):
    def setUp(self):
        dossier = tempfile.TemporaryDirectory()
        self.addCleanup(dossier.cleanup)
        self.depot = pathlib.Path(dossier.name)
        (self.depot / ".config/mon-jeu").mkdir(parents=True)
        (self.depot / ".config/mon-jeu/mots-prives.txt").write_text("# à moi\nzébulon\n", encoding="utf-8")
        subprocess.run(["git", "init", "-q", self.depot], check=True)

    def verifier(self, nom, texte):
        (self.depot / nom).write_text(texte + "\n", encoding="utf-8")
        subprocess.run(["git", "add", nom], cwd=self.depot, check=True)
        return subprocess.run([sys.executable, "-I", OUTIL], cwd=self.depot, capture_output=True, text=True,
                              env=dict(os.environ, HOME=str(self.depot)))

    def test_ce_qui_est_prive_est_trouve_et_pas_recopie(self):
        for quoi, texte in MAUVAIS.items():
            with self.subTest(quoi):
                fini = self.verifier("note.md", "rien ici\n" + texte)
                self.assertEqual(fini.returncode, 1, fini.stdout + fini.stderr)
                self.assertIn("note.md:2", fini.stdout)
                self.assertNotIn(texte, fini.stdout)

    def test_le_reste_passe(self):
        fini = self.verifier("note.md", "\n".join(BONS))
        self.assertEqual(fini.returncode, 0, fini.stdout + fini.stderr)

    def test_un_fichier_prive_est_refuse_a_son_nom(self):
        self.assertEqual(self.verifier("DEMANDES.md", "rien").returncode, 1)

    def test_les_traces_des_icones_passent(self):
        for nom, trace in TRACES.items():
            with self.subTest(nom):
                fini = self.verifier(nom + ".svg", ICONE.format(trace))
                self.assertEqual(fini.returncode, 0, fini.stdout + fini.stderr)

    def test_le_meme_trace_hors_d_un_svg_est_refuse(self):
        fini = self.verifier("belier.txt", ICONE.format(TRACES["belier"]))
        self.assertEqual(fini.returncode, 1, fini.stdout + fini.stderr)
        self.assertIn("adresse de machine", fini.stdout)

    def test_une_adresse_hors_du_trace_d_un_svg_est_refusee(self):
        for quoi, texte in {"texte": f'<svg><text x="1">{ADRESSE}</text></svg>',
                            "commentaire": f'<svg><!-- {ADRESSE} --><path d="M1 1"/></svg>',
                            "autre attribut": f'<svg><path id="{ADRESSE}" d="M1 1"/></svg>',
                            "lien": f'<svg><a href="http://{ADRESSE}/"><path d="M1 1"/></a></svg>',
                            "d dans un texte": f'<svg><text>d="{ADRESSE}"</text></svg>',
                            "tracé sur deux lignes": f'<svg><path fill="#fff"\nd="M{ADRESSE}"/></svg>',
                            "fichier qui a un commentaire": f'<svg><!-- un mot -->\n<path d="M{ADRESSE}"/></svg>'}.items():
            with self.subTest(quoi):
                fini = self.verifier("icone.svg", texte)
                self.assertEqual(fini.returncode, 1, fini.stdout + fini.stderr)
                self.assertIn("adresse de machine", fini.stdout)
                self.assertNotIn(ADRESSE, fini.stdout)

    def test_une_adresse_dans_un_script_est_refusee(self):
        for nom in ("x.gd", "x.py", "x.svg.gd"):
            with self.subTest(nom):
                fini = self.verifier(nom, f'var trace = \'d="M{ADRESSE}"\'')
                self.assertEqual(fini.returncode, 1, fini.stdout + fini.stderr)

    def test_les_autres_regles_valent_dans_le_trace(self):
        fini = self.verifier("icone.svg", ICONE.format("1 1 " + MAUVAIS["dossier"]))
        self.assertEqual(fini.returncode, 1, fini.stdout + fini.stderr)
        self.assertIn("dossier personnel", fini.stdout)


if __name__ == "__main__":
    unittest.main()
