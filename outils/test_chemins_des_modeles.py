#!/usr/bin/env python3
"""test_chemins_des_modeles.py — Un modèle ou une archive piégés ne font lire aucun fichier hors de leur dossier.

    python3 outils/test_chemins_des_modeles.py

Fabrique de faux modèles qui citent un fichier voisin (« ../secret.bin », le même écrit « %2e%2e/ », un
chemin entier, un dossier qui commence pareil), et les donne aux outils qui lisent un modèle venu d'ailleurs :
chacun doit refuser, et accepter un modèle honnête. Ni Blender ni gltfpack n'est lancé.
"""
import json
import os
import struct
import subprocess
import sys
import tempfile
import types
import unittest
import zipfile
from pathlib import Path

ICI = Path(__file__).resolve().parent


def modele(tampon, image=None):
    j = {"asset": {"version": "2.0"}, "buffers": [{"uri": tampon, "byteLength": 4}], "accessors": [], "meshes": []}
    if image:
        j["images"] = [{"uri": image}]
    return json.dumps(j)


class Chemins(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = Path(self.tmp.name)
        (self.d / "secret.bin").write_bytes(b"SECR")
        (self.d / "modele").mkdir()
        (self.d / "modele-voisin").mkdir()
        (self.d / "modele-voisin" / "secret.bin").write_bytes(b"SECR")
        (self.d / "modele" / "bon.bin").write_bytes(b"BON!")
        self.pieges = ["../secret.bin", str(self.d / "secret.bin"), "../modele-voisin/secret.bin"]

    def tearDown(self):
        self.tmp.cleanup()

    def test_matieres(self):
        # L'outil se lance dès qu'on l'importe : on ne prend que ce qui lit un modèle.
        texte = (ICI / "matieres" / "matieres.py").read_text(encoding="utf-8").split("\ndef mesurer(")[0]
        matieres = types.ModuleType("matieres")
        exec(compile(texte, "matieres.py", "exec"), matieres.__dict__)
        f = self.d / "modele" / "m.gltf"
        for piege in self.pieges:
            f.write_text(modele(piege))
            with self.assertRaises(SystemExit, msg=piege):
                matieres.Modele(str(f))
        f.write_text(modele("bon.bin", "../secret.bin"))
        m = matieres.Modele(str(f))  # le tampon est honnête, l'image non
        with self.assertRaises(SystemExit):
            m.image(0)
        self.assertEqual(matieres.a_cote(str(f), "bon.bin"), b"BON!")

    def test_lecture(self):
        sys.modules.setdefault("bpy", types.ModuleType("bpy"))
        sys.path.insert(0, str(ICI / "infernal_lave"))
        import lecture
        f = self.d / "modele" / "m.gltf"
        for piege in self.pieges + ["%2e%2e/secret.bin"]:
            for texte in (modele(piege), modele("bon.bin", piege)):
                f.write_text(texte)
                with self.assertRaises(SystemExit, msg=piege):
                    lecture.verifier_chemins(str(f), str(f.parent))
        f.write_text(modele("bon.bin", "data:image/png;base64,AAAA"))
        lecture.verifier_chemins(str(f), str(f.parent))
        # Dans une archive : le modèle est dans un sous-dossier, il peut citer un dossier frère, pas dehors.
        j = modele("../images/a.bin").encode()
        g = self.d / "modele" / "m.glb"
        g.write_bytes(b"glTF" + struct.pack("<IIII", 2, 20 + len(j), len(j), 0x4E4F534A) + j)
        with self.assertRaises(SystemExit):
            lecture.verifier_chemins(str(g), str(g.parent))
        lecture.verifier_chemins(str(g), str(self.d))

    def test_alleger(self):
        banque = self.d / "banque"
        banque.mkdir()
        for piege in self.pieges[:1] + ["%2e%2e/%2e%2e/secret.bin"]:
            with zipfile.ZipFile(banque / "piege.zip", "w") as z:
                z.writestr("m/scene.gltf", modele(piege if piege.startswith("%") else "../../secret.bin"))
            fini = subprocess.run([sys.executable, str(ICI / "benkei" / "alleger.py"), "piege", str(self.d / "s.glb")],
                                  cwd=self.d, env=dict(os.environ, BANQUE=str(banque)), capture_output=True, text=True)
            self.assertNotEqual(fini.returncode, 0)
            self.assertIn("chemin refusé", fini.stderr, fini.stderr[-300:])
            self.assertFalse((self.d / "s.glb").exists())


    def _lancer(self, outil, *mots, **env):
        return subprocess.run([sys.executable, str(ICI / outil), *map(str, mots)], cwd=self.d, env=dict(os.environ, **env),
                              capture_output=True, text=True)

    def test_carre_uv(self):
        f = self.d / "modele" / "m.gltf"
        for piege in self.pieges + ["%2e%2e/secret.bin"]:
            f.write_text(modele(piege))
            fini = self._lancer("remplacements/carre_uv.py", f)
            self.assertNotEqual(fini.returncode, 0)
            self.assertIn("chemin refusé", fini.stderr, fini.stderr[-300:])
        f.write_text(modele("bon.bin"))
        self.assertNotIn("chemin refusé", self._lancer("remplacements/carre_uv.py", f).stderr)

    def test_nature(self):
        d = self.d / "sources" / "m"
        d.mkdir(parents=True)
        (d / "bon.bin").write_bytes(b"BON!")
        code = "import sys; sys.path.insert(0, %r); import lire; print(bytes(lire.Gltf('m').b))" % str(ICI / "nature")
        for tampon, refuse in (("../../secret.bin", True), (str(self.d / "secret.bin"), True), ("bon.bin", False)):
            (d / "m.gltf").write_text(modele(tampon))
            fini = subprocess.run([sys.executable, "-c", code], env=dict(os.environ, NATURE_TRAVAIL=str(self.d)), capture_output=True, text=True)
            if refuse:
                self.assertIn("chemin refusé", fini.stderr, fini.stderr[-300:])
            else:
                self.assertIn("BON!", fini.stdout, fini.stderr[-300:])

    def test_chaine(self):
        sys.path.insert(0, str(ICI / "chevaliers"))
        import chaine
        f = self.d / "modele" / "m.gltf"
        for piege in self.pieges:
            f.write_text(modele(piege))
            with self.assertRaises(SystemExit, msg=piege):
                chaine.source(str(f), str(self.d))
        f.write_text(modele("bon.bin"))
        self.assertEqual(chaine.source(str(f), str(self.d)), str(f))
        for tampon, refuse in (("../../secret.bin", True), ("bon.bin", False)):
            with zipfile.ZipFile(self.d / "a.zip", "w") as z:
                z.writestr("m/scene.gltf", modele(tampon))
                z.writestr("m/bon.bin", b"BON!")
            if refuse:
                with self.assertRaises(SystemExit):
                    chaine.source(str(self.d / "a.zip"), str(self.d / "travail"))
            else:
                self.assertTrue(chaine.source(str(self.d / "a.zip"), str(self.d / "travail")).endswith("scene.gltf"))

    def test_leger(self):
        # De faux modules de Blender : s'il en arrive à ouvrir le modèle, il le dit et s'arrête.
        faux = self.d / "faux"
        faux.mkdir()
        (faux / "bpy.py").write_text("class _R:\n    def __getattr__(self, n): return self\n    def __call__(self, *a, **k):\n"
                                     "        if 'merge_vertices' in k: raise SystemExit('OUVERT')\nops = _R()\n")
        (faux / "bmesh.py").write_text("")
        (faux / "mathutils.py").write_text("Matrix = Vector = Euler = None\n")
        f = self.d / "modele" / "m.gltf"
        for tampon, attendu in [(p, "chemin refusé") for p in self.pieges] + [("bon.bin", "OUVERT")]:
            f.write_text(modele(tampon))
            fini = self._lancer("mondes/leger.py", "--", json.dumps({"nom": "m", "source": str(f)}), PYTHONPATH=str(faux), SORTIE=str(self.d / "s"))
            self.assertIn(attendu, fini.stderr, fini.stderr[-300:])


if __name__ == "__main__":
    unittest.main(verbosity=1)
