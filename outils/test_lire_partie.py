#!/usr/bin/env python3
"""Vérifie outils/lire_partie.py sur une petite partie inventée : python3 outils/test_lire_partie.py"""
import contextlib
import io
import pathlib
import tempfile
import unittest
import xml.dom.minidom

import lire_partie

PARTIE = """\
[PARTIE] [00:01.000] [INFO] [carte] ouverte : essai
[PARTIE] [00:02.000] [INFO] [ennemi] apparu : squelette_hache#7, vie 75, arme Skeleton_Axe, en (10.0, 0.0, 5.0), vague 1
[PARTIE] [00:05.250] [INFO] [ennemi] coincé : squelette_hache#7 en (12.1, 0.0, 5.2), voulait aller en (15.0, 0.0, 5.0), joueur en (20.0, 0.1, -4.0), contre Mur_Sud_2 + squelette_hache#8
[PARTIE] [00:09.500] [INFO] [ennemi] dégagé : squelette_hache#7 en (16.5, 0.0, 5.0), après 5.2 s, déblocage
[PARTIE] [00:11.000] [INFO] [ennemi] coincé : squelette_guerrier#77 en (12.9, 0.0, 5.9), voulait aller en (15.0, 0.0, 5.0), joueur en ?, contre Mur_Sud_2
[PARTIE] [01:02.000] [INFO] [ennemi] coincé : dragon_boss#9 en (-40.0, 1.0, -30.4), voulait aller en (15.0, 0.0, 5.0), joueur en (0.0, 0.0, 0.0), contre rien
[PARTIE] [01:04.000] [INFO] [ennemi] dégagé : dragon_boss#9 en (-44.0, 1.0, -30.4), après 9.0 s, mort
[PARTIE] [01:05.000] [INFO] [carte] ouverte : jeu
[PARTIE] [01:06.000] [INFO] [ennemi] coincé : squelette_hache#90 en (12.1, 0.0, 5.2), voulait aller en (15.0, 0.0, 5.0), joueur en (20.0, 0.1, -4.0), contre rien
"""
TRAJETS = """\
temps,id,x,y,z,but_x,but_y,but_z,etat,veut_avancer
2.00,squelette_hache#7,10.0,0.0,5.0,15.0,0.0,5.0,poursuite,1
2.00,joueur,20.0,0.1,-4.0,,,,,
2.50,squelette_hache#7,12.1,0.0,5.2,,,,attaque,0
3.00,squel"""


class Lecture(unittest.TestCase):
    def setUp(self):
        self.dossier = tempfile.TemporaryDirectory()
        self.addCleanup(self.dossier.cleanup)
        self.partie = pathlib.Path(self.dossier.name) / "partie_20260101_120000.log"
        self.partie.write_text(PARTIE, encoding="utf-8")
        self.partie.with_name("deplacements_20260101_120000.csv").write_text(TRAJETS, encoding="utf-8")

    def lancer(self, *arguments):
        sortie = io.StringIO()
        with contextlib.redirect_stdout(sortie):
            lire_partie.main([str(a) for a in arguments])
        return sortie.getvalue()

    def test_classement(self):
        blocages, _ = lire_partie.lire_blocages([self.partie])
        cases = lire_partie.classement(blocages)
        # Le plus de temps perdu d'abord ; les deux cartes ne se mélangent pas.
        self.assertEqual([[b.ennemi for b in case] for case in cases], [
            ["dragon_boss#9"], ["squelette_hache#7", "squelette_guerrier#77"], ["squelette_hache#90"]])
        self.assertEqual(blocages[1].fin, "pas dégagé avant la fin")
        texte = self.lancer("blocages", self.dossier.name)
        self.assertIn("4 blocages, 16 s perdues", texte)
        self.assertIn("contre : Mur_Sud_2 ×2, squelette_hache#8", texte)

    def test_trajet(self):
        texte = self.lancer("trajet", "7", self.partie)
        self.assertIn("2 positions relevées", texte)
        self.assertIn("apparu : squelette_hache#7", texte)
        self.assertNotIn("#77", texte)
        self.assertEqual(texte, self.lancer("trajet", "squelette_hache#7", self.partie))

    def test_partie_en_plusieurs_fichiers(self):
        lignes = PARTIE.splitlines(keepends=True)
        self.partie.write_text("".join(lignes[:3]), encoding="utf-8")
        self.partie.with_name("partie_20260101_120000_2.log").write_text("".join(lignes[3:5]), encoding="utf-8")
        dernier = self.partie.with_name("partie_20260101_120000_10.log")
        dernier.write_text("".join(lignes[5:]), encoding="utf-8")
        for ou in ([self.dossier.name], [dernier], [self.partie, dernier]):
            self.assertIn("4 blocages, 16 s perdues, dans 1 partie(s)", self.lancer("blocages", *ou))
        self.assertIn("2 positions relevées", self.lancer("trajet", "7", dernier))

    def test_image(self):
        sortie = pathlib.Path(self.dossier.name) / "plan.svg"
        self.lancer("image", self.partie, "--sortie", sortie)
        essai = xml.dom.minidom.parse(str(sortie.with_name("plan_essai.svg")))
        self.assertEqual(len(essai.getElementsByTagName("circle")), 3)
        self.assertEqual(len(essai.getElementsByTagName("polyline")), 2)
        jeu = xml.dom.minidom.parse(str(sortie.with_name("plan_jeu.svg")))
        self.assertEqual(len(jeu.getElementsByTagName("circle")), 1)


if __name__ == "__main__":
    unittest.main()
