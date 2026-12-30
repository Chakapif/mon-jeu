#!/usr/bin/env python3
"""Vérifie outils/sketchfab sans rien demander au site : un faux curl répond. python3 outils/sketchfab/test_sketchfab.py"""
import json
import os
import pathlib
import subprocess
import tempfile
import unittest

ICI = pathlib.Path(__file__).resolve().parent
UID = "0123456789abcdef0123456789abcdef"
MODELE = {"uid": UID, "name": "Old Shield", "user": {"displayName": "Autrice"}, "license": {"label": "CC Attribution"},
          "isDownloadable": True, "tags": [], "description": "", "faceCount": 1200}
FAUX_CURL = """#!/usr/bin/env python3
import json, os, sys
a = sys.argv
config = sys.stdin.read()
with open(os.environ["FAUX"] + "/demandes.txt", "a") as f:
    f.write(json.dumps([a[1:], config]) + "\\n")
modele = json.load(open(os.environ["FAUX"] + "/modele.json"))
if "-o" in a:
    open(a[a.index("-o") + 1], "wb").write(b"archive")
    sys.exit()
adresse = a[a.index("--url") + 1]
corps = {"gltf": {"url": "https://exemple.invalid/x.zip", "size": 7}} if adresse.endswith("/download") else modele
print(json.dumps(corps) + "\\n" + open(os.environ["FAUX"] + "/code").read() + " ", end="")
"""


class Sketchfab(unittest.TestCase):
    def setUp(self):
        dossier = tempfile.TemporaryDirectory(prefix="sketchfab-test-")
        self.addCleanup(dossier.cleanup)
        self.d = pathlib.Path(dossier.name)
        (self.d / "curl").write_text(FAUX_CURL)
        (self.d / "curl").chmod(0o755)
        (self.d / "cle").write_text("CLE" + "x" * 20)
        self.regler()

    def regler(self, code="200", **plus):
        (self.d / "code").write_text(code)
        (self.d / "modele.json").write_text(json.dumps(MODELE | plus))

    def lancer(self, *args):
        return subprocess.run([str(ICI / "sketchfab"), *args], capture_output=True, text=True, timeout=60, env={
            **os.environ, "PATH": f"{self.d}:{os.environ['PATH']}", "FAUX": str(self.d), "SKETCHFAB_CLE": str(self.d / "cle"),
            "SKETCHFAB_DOSSIER": str(self.d / "donnees")})

    def test_prendre(self):
        r = self.lancer("prendre", UID)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        fiche = json.loads((self.d / f"donnees/fiches/{UID}.json").read_text())
        self.assertEqual((fiche["auteur"], fiche["licence"], fiche["noai"]), ("Autrice", "CC-BY 4.0", False))
        self.assertEqual(pathlib.Path(fiche["fichier"]).read_bytes(), b"archive")
        self.assertNotIn("CLExxx", r.stdout + r.stderr)
        demandes = [json.loads(l) for l in (self.d / "demandes.txt").read_text().splitlines()]
        self.assertFalse(any("CLExxx" in " ".join(args) for args, _ in demandes), "la clé ne passe jamais en argument")
        self.assertNotIn("CLExxx", demandes[-1][1], "ni vers l'adresse de téléchargement")
        self.assertIn("Déjà pris", self.lancer("prendre", UID).stdout)

    def test_refus(self):
        for plus in ({"tags": [{"name": "NoAI"}]}, {"license": {"label": "CC Attribution-NoDerivs"}},
                     {"description": "ripped from the game"}):
            with self.subTest(plus):
                self.setUp()
                self.regler(**plus)
                r = self.lancer("prendre", UID)
                self.assertEqual(r.returncode, 1)
                self.assertIn("REFUS", r.stdout)
                self.assertFalse((self.d / "donnees/modeles").exists())

    def test_arret_au_premier_frein(self):
        self.regler(code="429")
        self.assertEqual(self.lancer("prendre", UID).returncode, 76)
        demandes = (self.d / "demandes.txt").read_text()
        self.assertEqual(self.lancer("prendre", UID).returncode, 76)
        self.assertEqual((self.d / "demandes.txt").read_text(), demandes, "plus rien n'est demandé au site")

    def test_plafond(self):
        self.assertEqual(self.lancer("prendre", UID).returncode, 0)
        r = self.lancer("prendre", "f" * 32)
        self.assertEqual(r.returncode, 75, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
