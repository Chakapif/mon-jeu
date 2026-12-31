#!/usr/bin/env python3
"""Vérifie train.py dans un dépôt jetable, sans serveur : python3 outils/depot/test_train.py"""
import os
import pathlib
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import train  # noqa: E402


def git(d, *a, env=None):
    return subprocess.run(["git", *a], cwd=d, check=True, capture_output=True, text=True,
                          env=dict(os.environ, **(env or {}))).stdout.strip()


AUTRE = dict(GIT_AUTHOR_NAME="Autre", GIT_AUTHOR_EMAIL="autre@exemple.invalid")


class TestTrain(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); d = self.d = self.tmp.name
        git(d, "init", "-q", "-b", "main"); git(d, "config", "user.name", "Moi"); git(d, "config", "user.email", "moi@exemple.invalid")
        self.ecrire("project.godot", '[autoload]\nJ="*res://scripts/j.gd"\n')
        self.ecrire("scripts/j.gd", "extends Node\n")
        self.ecrire("scripts/x.gd", "extends RefCounted\nconst V := 1\n")
        self.ecrire("scripts/y.gd", "extends RefCounted\nconst W := 1\n")
        self.ecrire("scripts/c.gd", "extends RefCounted\n# ROUGE\n")
        for t, lu in (("a", "x"), ("b", "y"), ("c", "c")):
            self.ecrire(f"scripts/test_{t}.gd", f'extends SceneTree\nconst L := preload("res://scripts/{lu}.gd")\n')
        self.commit("base")
        self.branche("chantier-bon", "scripts/y.gd", "extends RefCounted\nconst W := 2\n")
        self.branche("chantier-casse", "scripts/x.gd", "extends RefCounted\nconst V := 1 # CASSE\n")
        self.branche("chantier-conflit", "scripts/y.gd", "extends RefCounted\nconst W := 3\n")
        self.branche("chantier-etranger", "scripts/z.gd", "extends Node\n", env=AUTRE)
        self.branche("chantier-bon2", "scripts/c.gd", "extends RefCounted\n# ROUGE\n# et une ligne de plus\n")
        self.joues = []

    def tearDown(self): self.tmp.cleanup()

    def ecrire(self, p, t):
        p = pathlib.Path(self.d, p); p.parent.mkdir(parents=True, exist_ok=True); p.write_text(t)

    def commit(self, m, env=None): git(self.d, "add", "-A"); git(self.d, "commit", "-qm", m, env=env)

    def branche(self, b, p, t, env=None):
        git(self.d, "checkout", "-qb", b, "main"); self.ecrire(p, t); self.commit(b, env); git(self.d, "checkout", "-q", "main")

    def joueur(self, commit, tests, ou, quoi):
        """Faux serveur : test_a rougit si x.gd dit CASSE, test_c est rouge partout (déjà rouge sur la base)."""
        self.joues.append((quoi, sorted(tests))); R = {}
        for t in tests:
            lu = git(self.d, "show", f"{commit}:{t}").split('"')[1].removeprefix("res://")
            contenu = git(self.d, "show", f"{commit}:{lu}")
            rouge = "CASSE" in contenu or "ROUGE" in contenu
            R[t] = (1, 2.0, f"  [ECHEC] {t}\n   at: f (res://{lu}:2)\n") if rouge else (0, 1.0, "  [OK] tout va bien\n")
        return R

    def test_train(self):
        sortie = os.path.join(self.d, "sortie")
        code = train.main(["--locales", "--sans-controle", "--base", "main", "--sortie", sortie, "chantier-bon", "chantier-casse",
                           "chantier-conflit", "chantier-etranger", "chantier-bon2"], joueur=self.joueur, cwd=self.d)
        res = pathlib.Path(sortie, "resultat.txt").read_text()
        print(res)
        self.assertEqual(code, 0)
        self.assertIn("PRÊT À FUSIONNER : 2 branche(s)", res)
        self.assertRegex(res, r"chantier-bon @ [0-9a-f]{40}")
        self.assertRegex(res, r"chantier-bon2 @ [0-9a-f]{40}")
        self.assertIn("DE CÔTÉ  chantier-casse : rouge : test_a", res)
        self.assertIn("DE CÔTÉ  chantier-conflit : en conflit avec les branches réunies avant elle : chantier-bon", res)
        self.assertIn("DE CÔTÉ  chantier-etranger : des commits d'un autre auteur", res)
        self.assertRegex(res, r"ECHEC  test_c .*scripts/c.gd:2 .*déjà rouge sur la base")
        # le fautif ne reçoit que ses lignes
        a_lui = pathlib.Path(sortie, "pour-chantier-casse.txt").read_text()
        self.assertIn("DE CÔTÉ : rouge : test_a", a_lui); self.assertNotIn("test_c", a_lui); self.assertNotIn("chantier-bon", a_lui)
        # jamais une branche fusionnée, jamais main bougé
        self.assertEqual(git(self.d, "rev-parse", "main"), git(self.d, "rev-parse", "chantier-bon~1"))
        # un seul passage complet, puis seulement des rouges
        self.assertIn("test_a", " ".join(self.joues[0][1]))
        self.assertTrue(all(len(t) <= 2 for _, t in self.joues[1:]), self.joues)

    def lancer(self, *branches, joueur=None, plus=()):
        sortie = os.path.join(self.d, "sortie")
        code = train.main(["--locales", "--sans-controle", "--base", "main", "--sortie", sortie, *plus, *branches],
                          joueur=joueur or self.joueur, cwd=self.d)
        return code, pathlib.Path(sortie, "resultat.txt").read_text()

    # Chacun des trois suivants donnait un faux vert, ou une accusation sans preuve, avant d'être corrigé.
    def test_serveur_qui_ne_joue_rien_n_est_pas_pret(self):
        for nom, joueur in (("rien rendu", lambda c, t, o, q: {}), ("tout en 75", lambda c, t, o, q: {x: (75, 0.0, "") for x in t})):
            code, res = self.lancer("chantier-bon", "chantier-casse", joueur=joueur)
            self.assertNotEqual(code, 0, nom); self.assertNotIn("PRÊT À FUSIONNER", res, nom)
            self.assertNotIn("DE CÔTÉ  chantier", res, nom)   # aucune branche accusée
            self.assertIn("non joué", res, nom)

    def test_non_joue_pendant_la_coupe_n_accuse_personne(self):
        def joueur(c, t, o, q):
            return {x: (75, 0.0, "") for x in t} if q.startswith("moitié") else self.joueur(c, t, o, q)
        code, res = self.lancer("chantier-bon", "chantier-casse", joueur=joueur)
        self.assertNotEqual(code, 0); self.assertNotIn("DE CÔTÉ  chantier", res); self.assertNotIn("PRÊT À FUSIONNER", res)

    def test_fichier_trop_lu_dit_les_tests_laisses(self):
        self.ecrire("scripts/w.gd", 'extends RefCounted\nconst Y := preload("res://scripts/y.gd")\n')
        self.ecrire("scripts/test_d.gd", 'extends SceneTree\nconst L := preload("res://scripts/w.gd")\n')
        self.commit("un test qui lit y.gd sans le nommer")
        self.branche("chantier-y", "scripts/y.gd", "extends RefCounted\nconst W := 5\n")
        code, res = self.lancer("chantier-y", plus=("--max-touches", "1"))
        self.assertRegex(res, r"LAISSÉS  scripts/y.gd : lu par 2 tests.*1 laissé\(s\) de côté : test_d")

    def test_les_moities_une_a_la_fois(self):
        verrou = threading.Lock(); n = [0, 0]
        def joueur(c, t, o, q):
            with verrou: n[0] += 1; n[1] = max(n[1], n[0])
            time.sleep(0.2); R = self.joueur(c, t, o, q)
            with verrou: n[0] -= 1
            return R
        code, res = self.lancer("chantier-bon", "chantier-casse", "chantier-bon2", joueur=joueur)
        self.assertIn("DE CÔTÉ  chantier-casse : rouge : test_a", res)
        self.assertEqual(n[1], 1, "deux passages en même temps : deux copies du dépôt sur le PC")

    def test_un_morceau_de_shader_fait_venir_ses_tests(self):
        """Inclus par son nom seul, de proche en proche : le test qui charge le premier shader le lit."""
        self.ecrire("effets/onde.gdshader", '#include "commun.gdshaderinc"\n')
        self.ecrire("effets/commun.gdshaderinc", '#include "bruit.gdshaderinc"\n')
        self.ecrire("effets/bruit.gdshaderinc", "// 1\n")
        self.ecrire("scripts/test_onde.gd", 'extends SceneTree\nconst O := preload("res://effets/onde.gdshader")\n')
        self.commit("un shader en trois morceaux")
        self.assertEqual(train.empreinte.Arbre("HEAD", cwd=self.d).touches(["effets/bruit.gdshaderinc"]), ["scripts/test_onde.gd"])

    def test_refuse_les_commandes_de_fusion(self):
        for c in ("merge", "push", "pull", "rebase", "reset", "checkout"):
            with self.assertRaises(RuntimeError): train.Depot(self.d).git(c)


if __name__ == "__main__":
    unittest.main()
