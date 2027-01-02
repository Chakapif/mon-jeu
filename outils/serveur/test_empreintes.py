#!/usr/bin/env python3
"""Vérifie cote-serveur/empreintes.py dans un dépôt jetable : python3 outils/serveur/test_empreintes.py"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "cote-serveur"))
import empreintes  # noqa: E402


class TestEmpreintes(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.d = pathlib.Path(self.tmp.name); self.avant = os.getcwd(); os.chdir(self.d)
        self.git("init", "-q", "-b", "main"); self.git("config", "user.name", "t"); self.git("config", "user.email", "t@exemple.invalid")
        for p, t in {"scripts/test_a.gd": 'if FileAccess.file_exists("res://autres/plus_tard.json"): pass\nconst D := "res://donnees/vues/"\n',
                     "scripts/lu.gd": "1", "scripts/autre.gd": "x", "donnees/x.json": "{}", "donnees/vues/a.json": "{}",
                     "assets/mur.glb": "mur 1", "assets/mur.glb.import": "[remap]", "bin/dans-cage/jeu-test": "grep 1",
                     "outils/erreurs_permises.txt": "rien",
                     ".gitignore": "/tache/\n/file/\n"}.items(): self.ecrire(p, t)   # ce que la file écrit n'est pas du dépôt
        self.ecrire("outils/godot/Godot_v4.8-stable_linux.x86_64", "godot")
        self.c1 = self.commit()
        self.G = ["git", "--git-dir", str(self.d / ".git")]
        self.T = self.d / "tache"; (self.T / "tmp").mkdir(parents=True)
        (self.T / "tmp/lus.json").write_text(json.dumps(dict(fichiers=["scripts/test_a.gd", "scripts/lu.gd", "assets/mur.glb.import"], dossiers=["donnees"], complet=True)))
        self.notes = []; empreintes.CONTROLE = 10 ** 9   # pas de contrôle au hasard, sauf dans le test qui le demande

    def tearDown(self): os.chdir(self.avant); self.tmp.cleanup()
    def git(self, *a): return subprocess.run(["git", *a], cwd=self.d, check=True, capture_output=True, text=True).stdout.strip()
    def ecrire(self, p, t): p = self.d / p; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(t)
    def commit(self): self.git("add", "-A"); self.git("commit", "-qm", "c", "--allow-empty"); return self.git("rev-parse", "HEAD")
    def noter(self, *x): self.notes.append(x)

    def vert(self, c, i="000001-t", **plus):
        empreintes.apres(self.G, "test_a", dict(id=i, git_commit=c, proprietaire="p", **plus), 0, str(self.T), self.noter)

    def test_saute_ce_qui_n_a_pas_change(self):
        self.vert(self.c1)
        self.ecrire("scripts/autre.gd", "y"); c2 = self.commit()
        e, v, ctl = empreintes.deja_vert(self.G, c2, "test_a", {})
        self.assertEqual(v["id"], "000001-t"); self.assertFalse(ctl)

    def test_rejoue_si_un_fichier_lu_change(self):
        self.vert(self.c1); self.ecrire("scripts/lu.gd", "2"); c2 = self.commit()
        self.assertIsNone(empreintes.deja_vert(self.G, c2, "test_a", {})[1])

    def test_rejoue_si_un_dossier_lu_gagne_un_fichier(self):
        self.vert(self.c1); self.ecrire("donnees/y.json", "{}"); c2 = self.commit()
        self.assertIsNone(empreintes.deja_vert(self.G, c2, "test_a", {})[1])

    # Chacun des quatre suivants donnait un faux vert avec l'empreinte 1 : le test était sauté.
    def test_rejoue_si_un_modele_change_sans_son_import(self):
        self.vert(self.c1); self.ecrire("assets/mur.glb", "mur 2"); c2 = self.commit()
        self.assertIsNone(empreintes.deja_vert(self.G, c2, "test_a", {})[1])

    def test_rejoue_si_la_facon_de_juger_change(self):
        self.vert(self.c1); self.ecrire("bin/dans-cage/jeu-test", "grep 2")
        self.assertIsNone(empreintes.deja_vert(self.G, self.c1, "test_a", {})[1], "jeu-test changé")
        self.vert(self.c1, "000002-t"); self.ecrire("outils/erreurs_permises.txt", "une"); c2 = self.commit()
        self.assertIsNone(empreintes.deja_vert(self.G, c2, "test_a", {})[1], "liste des erreurs permises changée")

    def test_rejoue_si_un_fichier_dont_il_demande_l_existence_arrive(self):
        self.vert(self.c1); self.ecrire("autres/plus_tard.json", "{}"); c2 = self.commit()
        self.assertIsNone(empreintes.deja_vert(self.G, c2, "test_a", {})[1])

    def test_rejoue_si_un_dossier_nomme_gagne_un_fichier(self):
        self.vert(self.c1); self.ecrire("donnees/vues/b.json", "{}"); c2 = self.commit()
        self.assertIsNone(empreintes.deja_vert(self.G, c2, "test_a", {})[1])

    def test_rejoue_tout_pour_l_integrateur_et_les_passes(self):
        self.vert(self.c1)
        for q in ({"priorite": True}, {"tous": True}, {"premiere": True}, {"mise_au_point": True}):
            self.assertIsNone(empreintes.deja_vert(self.G, self.c1, "test_a", q)[1], q)

    def test_rejoue_si_godot_change(self):
        self.vert(self.c1); os.utime(self.d / empreintes.GODOTS[1], (1, 1))
        self.assertIsNone(empreintes.deja_vert(self.G, self.c1, "test_a", {})[1])

    def test_liste_incomplete_ne_sert_pas(self):
        (self.T / "tmp/lus.json").write_text(json.dumps(dict(fichiers=["scripts/lu.gd"], dossiers=[], complet=False)))
        self.vert(self.c1); self.assertIsNone(empreintes.deja_vert(self.G, self.c1, "test_a", {})[1])

    def test_controle_au_hasard_et_mensonge(self):
        self.vert(self.c1); empreintes.CONTROLE = 1
        e, v, ctl = empreintes.deja_vert(self.G, self.c1, "test_a", {})
        self.assertTrue(ctl); self.assertIsNone(v)
        empreintes.apres(self.G, "test_a", dict(id="000002-t", git_commit=self.c1, proprietaire="p", controle_empreinte=True), 1, str(self.T), self.noter)
        self.assertEqual(self.notes[0][0], "EMPREINTE MENT"); empreintes.CONTROLE = 10 ** 9
        self.vert(self.c1, "000003-t")
        self.assertIsNone(empreintes.deja_vert(self.G, self.c1, "test_a", {})[1], "un test qui a menti n'est plus jamais sauté")


if __name__ == "__main__":
    unittest.main()
