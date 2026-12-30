#!/usr/bin/env python3
"""Vérifie la galerie avec son sujet d'exemple, dans un dossier temporaire : python3 outils/galerie/test_galerie.py"""
import json
import os
import pathlib
import re
import shutil
import socket
import subprocess
import tempfile
import unittest
import urllib.error
import urllib.request

ICI = pathlib.Path(__file__).resolve().parent
SUJET = "exemple-tours"


def port_libre():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def lancer(dossier, port, *args, galerie=ICI / "galerie"):
    return subprocess.run([str(galerie), *args], capture_output=True, text=True, timeout=30,
                          env={**os.environ, "GALERIE_DOSSIER": str(dossier), "GALERIE_PORT": str(port)})


class Galerie(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dossier = pathlib.Path(tempfile.mkdtemp(prefix="galerie-test-"))
        cls.port = port_libre()
        cls.addClassCleanup(shutil.rmtree, cls.dossier, ignore_errors=True)
        cls.addClassCleanup(lancer, cls.dossier, cls.port, "arreter")
        r = lancer(cls.dossier, cls.port, "demarrer")
        assert r.returncode == 0, r.stderr

    def demander(self, chemin, corps=None, **entetes):
        demande = urllib.request.Request(f"http://127.0.0.1:{self.port}{chemin}",
                                         data=corps and json.dumps(corps).encode(),
                                         headers={"Content-Type": "application/json", **entetes})
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(demande, timeout=10) as r:
            return r.read()

    def sujet(self):
        return next(s for s in json.loads(self.demander("/api/sujets")) if s["id"] == SUJET)

    def test_page_et_images(self):
        page = self.demander("/").decode()
        for fichier in re.findall(r'(?:src|href)="(/[^"]+)"', page):
            self.assertTrue(self.demander(fichier), fichier)
        for candidat in self.sujet()["candidats"]:
            self.assertEqual(len(candidat["images"]), 3)
            for image in candidat["images"]:
                self.assertEqual(self.demander(image["src"])[:2], b"\xff\xd8", image["src"])

    def test_reponse_enregistree(self):
        self.demander("/api/reponse", {"sujet": SUJET, "candidat": "1", "reponse": "prends"})
        self.demander("/api/reponse", {"sujet": SUJET, "candidat": "2", "reponse": "prends"})
        self.demander("/api/reponse", {"sujet": SUJET, "candidat": "2", "reponse": "commentaire", "texte": "essai"})
        self.assertEqual([c["reponse"] for c in self.sujet()["candidats"]], [None, "prends"])
        lignes = [json.loads(l) for l in (self.dossier / "reponses.jsonl").read_text(encoding="utf-8").splitlines()]
        self.assertEqual([(l["candidat"], l["reponse"]) for l in lignes],
                         [("1", "prends"), ("1", "annule"), ("2", "prends"), ("2", "commentaire")])
        etat = json.loads((self.dossier / "etat.json").read_text(encoding="utf-8"))["sujets"][SUJET]
        self.assertEqual([c["numero"] for c in etat["pris"]], ["2"])
        self.assertTrue(etat["complet"])

    def test_sujet_repondu_range_mais_garde(self):
        """Répondu, un sujet quitte les sujets en attente ; il reste servi, et on peut changer d'avis."""
        self.demander("/api/reponse", {"sujet": SUJET, "candidat": "1", "reponse": "prends"})
        self.assertTrue(self.sujet()["complet"])
        self.demander("/api/reponse", {"sujet": SUJET, "reponse": "aucun"})
        self.assertEqual(self.sujet()["candidats"][0]["reponse"], None)
        self.assertTrue(self.sujet()["aucun"])

    def test_page_et_script_accordes(self):
        """Chaque élément que le script cherche existe dans la page, dont la liste fermée des sujets répondus."""
        page, script = self.demander("/").decode(), self.demander("/page.js").decode()
        cherches = set(re.findall(r'\$\("([^"]+)"\)', script))
        self.assertIn("repondus-liste", cherches)
        self.assertEqual(cherches - set(re.findall(r'id="([^"]+)"', page)), set())
        self.assertRegex(page, r'<details id="repondus" hidden>')

    def test_autre_site_refuse(self):
        with self.assertRaises(urllib.error.HTTPError) as refus:
            self.demander("/api/reponse", {"sujet": SUJET, "reponse": "aucun"}, Origin="http://ailleurs.example")
        self.assertEqual(refus.exception.code, 403)
        refus.exception.close()


class Donnees(unittest.TestCase):
    def test_refuse_un_dossier_dans_le_depot(self):
        dedans = ICI / "donnees-du-test"
        r = lancer(dedans, port_libre(), "etat")
        self.assertEqual(r.returncode, 1)
        self.assertIn("privées", r.stderr)
        self.assertFalse(dedans.exists())

    def test_images_partagees(self):
        """« galerie images » lit la branche du dépôt d'origine, sans remplacer un sujet déjà là."""
        with tempfile.TemporaryDirectory(prefix="galerie-test-") as t:
            t = pathlib.Path(t)
            origine, copie, donnees = t / "origine", t / "copie", t / "donnees"
            for nom in (SUJET, "sujet-partage"):
                shutil.copytree(ICI / "exemple" / SUJET, origine / "sujets" / nom)
            (origine / "CREDITS.md").write_text("auteurs\n")
            git = ["git", "-c", "user.name=test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false"]
            subprocess.run([*git, "init", "-q", "-b", "galerie-images", str(origine)], check=True)
            subprocess.run([*git, "-C", str(origine), "add", "."], check=True)
            subprocess.run([*git, "-C", str(origine), "commit", "-q", "-m", "images"], check=True)
            shutil.copytree(ICI, copie / "outils" / "galerie")
            subprocess.run([*git, "init", "-q", str(copie)], check=True)
            subprocess.run([*git, "-C", str(copie), "remote", "add", "origin", str(origine)], check=True)
            r = lancer(donnees, port_libre(), "images", galerie=copie / "outils" / "galerie" / "galerie")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("1 sujet(s) ajouté(s), 1 déjà là", r.stdout)
            self.assertTrue((donnees / "sujets" / "sujet-partage" / "sujet.json").is_file())
            self.assertTrue((donnees / "CREDITS.md").is_file())
            self.assertFalse((donnees / ".images-en-cours").exists())


if __name__ == "__main__":
    unittest.main()
