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


if __name__ == "__main__":
    unittest.main()
