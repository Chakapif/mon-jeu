#!/usr/bin/env python3
"""Vérifie les deux listes écrites d'après le dépôt (outils et banque) : python3 outils/depot/test_listes.py"""
import importlib.util
import pathlib
import tempfile
import unittest

ICI = pathlib.Path(__file__).resolve().parent


def charger(nom, chemin):
    spec = importlib.util.spec_from_file_location(nom, chemin)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


OUTILS = charger("lister_outils", ICI / "lister_outils.py")
BANQUE = charger("lister_banque", ICI.parent / "banque/lister.py")

SOURCES = """# polypizza/essai

- CC-BY 3.0 : https://creativecommons.org/licenses/by/3.0/ (**crédit obligatoire**)

| Fichier | Titre | Auteur | Licence | Page |
|---|---|---|---|---|
| `ours.glb` | Bear | Poly by Google | CC-BY 3.0 | https://poly.pizza/m/0PX |
| `dragon.glb` | Dragon | Quaternius | CC0 1.0 | https://poly.pizza/m/VBv |
"""
UN_SEUL = """# mesh2motion/gestes

- Auteur : Mesh2Motion et ses contributeurs.
- Licence : CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/
- Pris dans https://github.com/Mesh2Motion/mesh2motion-app.

| Fichier | Durée |
|---|---|
| `a.glb` | 1 s |
"""


class Listes(unittest.TestCase):
    def test_banque(self):
        self.assertEqual(BANQUE.lire_pack("polypizza/essai", SOURCES), [
            ("polypizza/essai", "Bear", "Poly by Google", "CC-BY 3.0", "https://poly.pizza/m/0PX"),
            ("polypizza/essai", "Dragon", "Quaternius", "CC0", "https://poly.pizza/m/VBv")])
        self.assertEqual(BANQUE.lire_pack("mesh2motion/gestes", UN_SEUL), [
            ("mesh2motion/gestes", "mesh2motion/gestes", "Mesh2Motion et ses contributeurs", "CC0",
             "https://github.com/Mesh2Motion/mesh2motion-app")])

    def test_en_tetes(self):
        cas = {
            "a.py": '#!/usr/bin/env python3\n"""Fait une chose.\n\nDétail."""\n',
            "b.gd": "extends SceneTree\n## ===\n## b.gd — Le titre seul\n## ===\n## Une autre phrase.\n",
            "c": "#!/usr/bin/env bash\n# c : lance une chose, puis\n# une autre. Et encore.\n",
            "d.py": "import os\n",
        }
        attendu = {"a.py": "Fait une chose.", "b.gd": "Le titre seul", "c": "lance une chose, puis une autre.", "d.py": ""}
        with tempfile.TemporaryDirectory() as d:
            for nom, texte in cas.items():
                chemin = pathlib.Path(d, nom)
                chemin.write_text(texte)
                with self.subTest(nom):
                    self.assertEqual(OUTILS.en_tete(chemin), attendu[nom])


if __name__ == "__main__":
    unittest.main()
