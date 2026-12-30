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

    def test_journal(self):
        self.regler(tags=[{"name": "NoAI"}])
        self.assertEqual(self.lancer("prendre", UID).returncode, 1)
        self.regler(code="429")
        self.assertEqual(self.lancer("prendre", "f" * 32).returncode, 76)
        self.assertEqual(self.lancer("etat").returncode, 0)
        journal = (self.d / "donnees/journal.txt").read_text()
        for attendu in ("commande : sketchfab prendre " + UID, "REFUS : l'auteur interdit", "fin, code 1",
                        "-> 429", "TOUT EST ARRÊTÉ", "fin, code 76", "[etat "):
            self.assertIn(attendu, journal)
        self.assertNotIn("CLExxx", journal)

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

    def compteur(self, n, quoi="recherche"):
        (self.d / "donnees").mkdir(exist_ok=True)
        ici = int(__import__("time").time())
        with open(self.d / "donnees/compteur.jsonl", "a") as f:
            f.writelines(json.dumps({"t": ici - i, "quoi": quoi}) + "\n" for i in range(n))

    def test_part_gardee_au_controle(self):
        self.assertEqual(self.lancer("declarer", UID, "--pour", "essai").returncode, 0)
        self.compteur(15)
        r = self.lancer("chercher", "shield")
        self.assertEqual(r.returncode, 75, r.stdout + r.stderr)
        self.assertIn("gardées au contrôle", r.stderr)
        r = self.lancer("controler")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("permis", r.stdout)
        self.compteur(5)
        self.assertEqual(self.lancer("controler").returncode, 0, "plus rien à contrôler")

    def test_liste_a_prendre(self):
        autre = "f" * 32
        r = self.lancer("retenir", UID, autre, "--pour", "bouclier")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("2. " + autre, self.lancer("a-prendre").stdout)
        self.assertEqual(self.lancer("prendre", "--liste").returncode, 0)
        self.assertTrue((self.d / f"donnees/fiches/{UID}.json").exists())
        r = self.lancer("a-prendre")
        self.assertNotIn(UID, r.stdout)
        self.assertIn("prochaine prise : dans", r.stdout)
        self.assertEqual(self.lancer("prendre", "--liste").returncode, 75, "la suivante attend le plafond")
        self.assertIn(autre, self.lancer("a-prendre").stdout, "et reste dans la liste")
        self.lancer("a-prendre", "--oublier", autre)
        self.assertIn("rien à prendre", self.lancer("a-prendre").stdout)

    def test_refus_quitte_la_liste(self):
        self.regler(tags=[{"name": "NoAI"}])
        self.lancer("retenir", UID, "--pour", "bouclier")
        self.assertEqual(self.lancer("prendre", "--liste").returncode, 1)
        self.assertIn("rien à prendre", self.lancer("a-prendre").stdout)

    def test_relire_et_non_commercial(self):
        self.regler(license={"label": "CC Attribution-NonCommercial"})
        recherche = {"results": [MODELE | {"license": {"label": "CC Attribution-NonCommercial"}, "user": {"displayName": "Autrice"}}]}
        (self.d / "modele.json").write_text(json.dumps(recherche))
        self.assertEqual(self.lancer("chercher", "shield").returncode, 0)
        demandes = (self.d / "demandes.txt").read_text()
        (self.d / "donnees/comptes-refuses.txt").write_text("Autrice | essai\n")
        r = self.lancer("relire", "1")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("REFUS : compte refusé", r.stdout)
        self.assertEqual((self.d / "demandes.txt").read_text(), demandes, "la relecture ne demande rien au site")
        (self.d / "donnees/comptes-refuses.txt").unlink()
        self.regler(license={"label": "CC Attribution-NonCommercial"})
        self.assertEqual(self.lancer("prendre", UID).returncode, 0)
        r = self.lancer("non-commercial")
        self.assertIn(UID, r.stdout)
        self.assertIn("1 modèle(s)", r.stdout)


if __name__ == "__main__":
    unittest.main()
