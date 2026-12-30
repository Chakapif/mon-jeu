#!/usr/bin/env python3
"""Les huit pièges de l'intégrateur pour empreintes.py : chacun doit être « rejoué », aucun « SAUTÉ (faux vert) ».
  python3 outils/serveur/test_empreintes_pieges.py"""
import os, sys, json, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_empreintes as T, empreintes  # noqa: E402


class P(T.TestEmpreintes):
    def essai(self, nom, avant, lus, apres, dossiers=()):
        for p, t in avant.items(): self.ecrire(p, t)
        c1 = self.commit(); (self.T / 'tmp/lus.json').write_text(json.dumps(dict(fichiers=lus, dossiers=list(dossiers), complet=True)))
        self.vert(c1)
        for p, t in apres.items(): self.ecrire(p, t)
        c2 = self.commit(); saute = empreintes.deja_vert(self.G, c2, 'test_a', {})[1]
        print(f'{nom:62}', 'SAUTÉ (faux vert)' if saute else 'rejoué'); self.assertFalse(saute, nom)

    def test_1(self): self.essai('modèle changé', {'m.glb': 'a', 'm.glb.import': 's'}, ['m.glb.import'], {'m.glb': 'b'})
    def test_2(self): self.essai('fichier ajouté, chemin écrit en entier', {'s.gd': 'file_exists("res://d/neuf.json")'}, ['s.gd'], {'d/neuf.json': '{}'})
    def test_3(self): self.essai('fichier ajouté, "res://d/essai/" + nom', {'d/essai/a.json': '1', 's.gd': 'file_exists("res://d/essai/" + nom)'}, ['s.gd'], {'d/essai/neuf.json': '{}'})
    def test_4(self): self.essai('fichier ajouté, "res://d/essai/%s.json" % nom', {'d/essai/a.json': '1', 's.gd': 'file_exists("res://d/essai/%s.json" % nom)'}, ['s.gd'], {'d/essai/neuf.json': '{}'})
    def test_5(self): self.essai('fichier ajouté, "res://d/%s/x.json" % carte', {'d/essai/a.json': '1', 's.gd': 'file_exists("res://d/%s/x.json" % carte)'}, ['s.gd'], {'d/essai/x.json': '{}'})
    def test_6(self): self.essai('fichier ajouté, "res://d/" + carte + "/x.json"', {'d/essai/a.json': '1', 's.gd': 'file_exists("res://d/" + carte + "/x.json")'}, ['s.gd'], {'d/essai/x.json': '{}'})
    def test_7(self): self.essai('fichier ajouté, DOSSIER = "res://d" puis path_join', {'d/essai/a.json': '1', 's.gd': 'const D := "res://d"\nD.path_join(c).path_join("x.json")'}, ['s.gd'], {'d/essai/x.json': '{}'})
    def test_8(self): self.essai('morceau de shader changé (ouvert)', {'x.gdshaderinc': '1', 'x.gdshader': '#include "res://x.gdshaderinc"'}, ['x.gdshader', 'x.gdshaderinc'], {'x.gdshaderinc': '2'})


if __name__ == '__main__':
    unittest.main(argv=['x'] + ['P.test_%d' % i for i in range(1, 9)])
