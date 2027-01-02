#!/usr/bin/env python3
"""Vérifie la clé d'import de cote-serveur/jeu.py (cle_import) : deux versions qui n'ont changé ni image, ni modèle, ni son,
ni classe, ni réglage partagent un import ; toute autre différence en demande un autre, jamais celui d'une version qui diffère.
  python3 outils/serveur/test_import_partage.py"""
import importlib.util, os, pathlib, shutil, tempfile, unittest

ICI = pathlib.Path(__file__).resolve().parent / 'cote-serveur'
BASE = {'project.godot': '[application]\nconfig/name="x"\n', 'assets/mur.png': 'PNG1', 'assets/mur.png.import': '[remap]\nimporter="texture"\n',
        'assets/ver.glb': 'GLB1', 'assets/ver.glb.import': '[remap]\n', 'sons/cri.ogg': 'OGG1', 'sons/cri.ogg.import': '[remap]\n',
        'scripts/a.gd': 'class_name A\nextends Node\nvar x := 1\n', 'scripts/a.gd.uid': 'uid://a', 'scenes/s.tscn': '[gd_scene format=3 uid="uid://s"]\n[node name="S" type="Node"]\n',
        'scripts/bdd/data/x.json': '{"a": 1}', 'nuanceurs/eau.gdshader': 'shader_type spatial;\n', 'nuanceurs/eau.gdshader.uid': 'uid://e',
        'outils/x.py': 'print(1)\n', 'LISEZ.md': 'x', 'fichiers.txt': 'x'}


class TestImportPartage(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.avant = os.getcwd(); b = pathlib.Path(self.tmp.name, 'bin'); b.mkdir()
        for f in ('jeu.py', 'limites'): shutil.copy(ICI / f, b / f)
        s = importlib.util.spec_from_file_location('jeu_essai', b / 'jeu.py'); self.j = importlib.util.module_from_spec(s); s.loader.exec_module(self.j)

    def tearDown(self): os.chdir(self.avant); self.tmp.cleanup()

    def cle(self, **change):
        d = tempfile.mkdtemp(dir=self.tmp.name)
        for p, t in dict(BASE, **{k.replace('__', '/').replace('_POINT_', '.'): v for k, v in change.items()}).items():
            if t is None: continue
            q = pathlib.Path(d, p); q.parent.mkdir(parents=True, exist_ok=True); q.write_text(t)
        return self.j.cle_import(d)

    def test_partage_quand_rien_d_importe_ne_change(self):
        k = self.cle()
        for nom, ch in {'données': {'scripts__bdd__data__x_POINT_json': '{"a": 2}'}, 'corps d\'un script': {'scripts__a_POINT_gd': 'class_name A\nextends Node\nvar x := 2\n'},
                        'nuanceur': {'nuanceurs__eau_POINT_gdshader': 'shader_type spatial; // autre\n'}, 'outil': {'outils__x_POINT_py': 'print(2)\n'},
                        'texte': {'LISEZ_POINT_md': 'y', 'fichiers_POINT_txt': 'y'}, 'corps d\'une scène': {'scenes__s_POINT_tscn': '[gd_scene format=3 uid="uid://s"]\n[node name="T" type="Node"]\n'}}.items():
            self.assertEqual(self.cle(**ch), k, nom)

    def test_un_autre_import_des_qu_une_chose_importee_differe(self):
        k = self.cle()
        for nom, ch in {'image': {'assets__mur_POINT_png': 'PNG2'}, 'modèle': {'assets__ver_POINT_glb': 'GLB2'}, 'son': {'sons__cri_POINT_ogg': 'OGG2'},
                        'réglage d\'import': {'assets__mur_POINT_png_POINT_import': '[remap]\nimporter="autre"\n'}, 'son ajouté': {'sons__neuf_POINT_ogg': 'OGG3'},
                        'image ôtée': {'assets__mur_POINT_png': None}, 'classe': {'scripts__a_POINT_gd': 'class_name B\nextends Node\n'},
                        'uid': {'scripts__a_POINT_gd_POINT_uid': 'uid://b'}, 'projet': {'project_POINT_godot': '[application]\nconfig/name="y"\n'},
                        'tête d\'une scène': {'scenes__s_POINT_tscn': '[gd_scene format=3 uid="uid://t"]\n'}}.items():
            self.assertNotEqual(self.cle(**ch), k, nom)


if __name__ == '__main__':
    unittest.main()
