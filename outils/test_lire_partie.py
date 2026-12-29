#!/usr/bin/env python3
"""Vérifie outils/lire_partie.py sur une petite partie inventée : python3 outils/test_lire_partie.py"""
import contextlib
import io
import json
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
FICHES = """\
{"id":"squelette_hache#7","sorte":"squelette_hache","partie":"p","carte":"essai","origine":"vague 1","apparu":{"temps":2.0,"heure":"12:00:02","ou":[10.0,0.0,5.0]},"vie":75,"arme":"Skeleton_Axe","histoire":[{"temps":3.0,"heure":"12:00:03","ou":[11.0,0.0,5.0],"quoi":"attaque","nom":"coup","joueur":"touché","degats":5},{"temps":4.0,"heure":"12:00:04","ou":[11.0,0.0,5.0],"quoi":"touché","par":"foudre","degats":75,"vie":0,"etourdi":true}],"etapes_coupees":0,"mort":{"temps":4.0,"heure":"12:00:04","ou":[40.0,0.0,5.0],"par":"foudre"},"butin":{"objet":"epee:rare","quantite":1,"pris_par":"joueur"},"fin":"disparu, fouillé"}
{"id":"squelette_hache#77","sorte":"squelette_hache","partie":"p","carte":"essai","origine":"vague 2","apparu":{"temps":65.0,"heure":"12:01:05","ou":[-20.0,0.0,5.0]},"vie":75,"arme":"Skeleton_Axe","histoire":[],"etapes_coupees":0,"mort":null,"butin":null,"fin":"en vie à la fermeture"}
{"id":"dragon_boss#9","sorte":"dragon_b"""
TRAJETS = """\
temps,id,x,y,z,but_x,but_y,but_z,etat,veut_avancer
2.00,squelette_hache#7,10.0,0.0,5.0,15.0,0.0,5.0,poursuite,1
2.00,joueur,20.0,0.1,-4.0,,,,,
2.50,squelette_hache#7,12.1,0.0,5.2,,,,attaque,0
3.00,squel"""

COMBAT = """\
{"t":1.0,"quoi":"carte","nom":"essai","combat_fini_apres_s":5.0}
{"t":10.0,"quoi":"coup","de":"joueur","a":"squelette_hache#7","avec":"boule_de_feu","brut":60,"pris":60,"vie":40,"max":100}
{"t":10.0,"quoi":"coup","de":"joueur","a":"mannequin#2","avec":"boule_de_feu","brut":60,"pris":0,"evite":"mannequin","vie":1,"max":1}
{"t":12.0,"quoi":"coup","de":"squelette_hache#7","a":"joueur","avec":"coup","brut":120,"pris":85,"vie":215,"max":300}
{"t":13.0,"quoi":"coup","de":"squelette_hache#7","a":"joueur","avec":"coup","brut":120,"pris":0,"vie":215,"max":300,"evite":"bouclier"}
{"t":14.0,"quoi":"coup","de":"joueur","a":"squelette_hache#7","avec":"foudre","brut":90,"critique":true,"pris":40,"vie":0,"max":100,"mortel":true}
{"t":30.0,"quoi":"vie","a":"joueur","par":"potion_soin","change":50,"vie":265,"max":300}
{"t":40.0,"quoi":"coup","de":"dragon_boss#9","a":"joueur","avec":"charge","brut":265,"pris":265,"vie":0,"max":300,"mortel":true}
{"t":42.0,"quoi":"vie","a":"joueur","par":"retour après la mort","change":300,"vie":300,"max":300}
{"t":43.0,"quoi":"cou"""


class Lecture(unittest.TestCase):
    def setUp(self):
        self.dossier = tempfile.TemporaryDirectory()
        self.addCleanup(self.dossier.cleanup)
        self.partie = pathlib.Path(self.dossier.name) / "partie_20260101_120000.log"
        self.partie.write_text(PARTIE, encoding="utf-8")
        self.partie.with_name("mobs_20260101_120000.jsonl").write_text(FICHES, encoding="utf-8")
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

    def test_boss(self):
        avec = PARTIE + ("[PARTIE] [02:00.000] [INFO] [boss] début : dragon_boss#9, vie 5000\n"
                         "[PARTIE] [02:10.000] [INFO] [boss final] étape DUEL, posés :\n"
                         "[PARTIE] [02:20.000] [INFO] [combat] tué par dragon_boss#9, charge : 265 points\n"
                         "[PARTIE] [02:20.500] [INFO] [combat] écran noir\n")
        self.partie.write_text(avec, encoding="utf-8")
        texte = self.lancer("boss", self.partie).splitlines()
        self.assertEqual(texte, ["2:00.0 [boss] début : dragon_boss#9, vie 5000", "2:10.0 [boss final] étape DUEL, posés :",
                                 "2:20.0 [combat] tué par dragon_boss#9, charge : 265 points"])
        self.partie.write_text(PARTIE, encoding="utf-8")
        self.assertIn("Aucun combat de boss", self.lancer("boss", self.partie))

    def test_trajet(self):
        texte = self.lancer("trajet", "7", self.partie)
        self.assertIn("2 positions relevées", texte)
        self.assertIn("apparu : squelette_hache#7", texte)
        self.assertNotIn("#77", texte)
        self.assertEqual(texte, self.lancer("trajet", "squelette_hache#7", self.partie))

    def test_mob(self):
        texte = self.lancer("mob", "7", self.dossier.name)
        self.assertIn("squelette_hache#7, vague 1", texte)
        self.assertIn("12:00:04 0:04.0 (11.0, 0.0, 5.0) touché : par foudre, degats 75, vie 0, etourdi oui", texte)
        self.assertIn("butin : epee:rare ×1\nfin : disparu, fouillé", texte)
        self.assertIn("Aucun ennemi n° 9 ", self.lancer("mob", "9", self.dossier.name))

    def test_mobs(self):
        def vus(*filtres):
            texte = self.lancer("mobs", self.dossier.name, *filtres)
            return [n for n in ("#7 ", "#77 ") if n in texte]
        self.assertEqual(vus(), ["#7 ", "#77 "])
        self.assertEqual(vus("--vague", 2), ["#77 "])
        self.assertEqual(vus("--vivants"), ["#77 "])
        self.assertEqual(vus("--sorte", "dragon_boss"), [])
        self.assertEqual(vus("--pres", "41,5"), ["#7 "])  # mort là, apparu ailleurs
        self.assertEqual(vus("--pres=-20,8", "--rayon", 2), [])

    def test_objets(self):
        def fiche(numero, cle, lieu, *histoire):
            return {"numero": numero, "cle": cle, "lieu": lieu, "coupees": 0, "histoire": [
                {"date": "2026-01-01 12:00:0%d" % i, "quoi": q, "lieu": l, "detail": d}
                for i, (q, l, d) in enumerate(histoire)]}
        epee = fiche(104, "epee:rare:25", "porté/arme", ("ramassé", "sac", "sur squelette_hache#7"),
                     ("équipé", "porté/arme", ""))
        registre = pathlib.Path(self.dossier.name) / "sauvegarde_objets.json"
        registre.write_text(json.dumps({"dernier": 105, "objets": [epee, fiche(105, "ecu", "sac", ("reçu", "sac", ""))]}),
                            encoding="utf-8")
        logs = registre.parent / "logs"
        logs.mkdir()
        self.assertIn("0 objet(s).", self.lancer("objets", registre, "--finis"))
        finis = [fiche(0, "", "", ("registre commencé", "", "")), fiche(104, "epee:rare:25", "", ("perdu", "", "")),
                 fiche(12, "dague", "", ("reçu", "sac", ""), ("vendu", "", ""))]
        registre.with_name("sauvegarde_objets_finis.jsonl").write_text(
            "\n".join(json.dumps(f) for f in finis) + "\n{\"numero\": 9", encoding="utf-8")
        texte = self.lancer("objets", logs)
        self.assertIn("epee:rare:25#104  porté/arme ; ramassé le 2026-01-01 12:00:00, sur squelette_hache#7", texte)
        self.assertIn("2 objet(s).", texte)
        self.assertNotIn("#105", self.lancer("objets", registre, "--lieu", "porté"))
        self.assertNotIn("#104", self.lancer("objets", registre, "--sorte", "ecu"))
        texte = self.lancer("objets", registre, "--finis")
        self.assertIn("dague#12  vendu le 2026-01-01 12:00:01 ; reçu le 2026-01-01 12:00:00\n1 objet(s).", texte)
        self.assertIn("2026-01-01 12:00:01 équipé -> porté/arme\n", self.lancer("objet", "104", registre))
        self.assertIn("le joueur ne l'a plus", self.lancer("objet", "dague#12", self.dossier.name))
        self.assertIn("Aucun objet n° 3 ", self.lancer("objet", "3", registre))

    def test_partie_en_plusieurs_fichiers(self):
        lignes = PARTIE.splitlines(keepends=True)
        self.partie.write_text("".join(lignes[:3]), encoding="utf-8")
        self.partie.with_name("partie_20260101_120000_2.log").write_text("".join(lignes[3:5]), encoding="utf-8")
        dernier = self.partie.with_name("partie_20260101_120000_10.log")
        dernier.write_text("".join(lignes[5:]), encoding="utf-8")
        for ou in ([self.dossier.name], [dernier], [self.partie, dernier]):
            self.assertIn("4 blocages, 16 s perdues, dans 1 partie(s)", self.lancer("blocages", *ou))
        self.assertIn("2 positions relevées", self.lancer("trajet", "7", dernier))

    def test_combat(self):
        journal = self.partie.with_name("combat_20260101_120000.jsonl")
        self.assertIn("Aucun coup noté", self.lancer("combat", self.partie))
        journal.write_text(COMBAT, encoding="utf-8")
        texte = self.lancer("combat", self.dossier.name)
        # De 10 à 14 s, puis à 40 s, plus 5 s à chaque fois.
        self.assertIn("2 combats, 0:14.0 en tout. Carte : essai", texte)
        self.assertRegex(texte, r"Donnés par le joueur : 160 dégâts, 11 par seconde")
        self.assertRegex(texte, r"boule_de_feu +2 +120 ")
        self.assertRegex(texte, r"squelette_hache, coup +2 +85 +6\.1 +85 bouclier\n")
        self.assertIn("Vie la plus basse, sans mourir : 215/300 à 0:12.0", texte)
        self.assertIn("à 0:40.0, par dragon_boss#9, charge : 265 dégâts", texte)
        self.assertIn("Ennemis tués : squelette_hache\n", texte)
        self.assertRegex(texte, r"potion_soin +\+50 +\(1 fois\)")
        self.assertIn("Compte de la vie : juste", texte)
        self.assertIn("0:12.0 [DEGATS] squelette_hache#7 -> joueur : coup 120, pris 85, vie 215/300",
                      self.lancer("combat", "--lignes", self.partie))
        self.assertIn("foudre 90 critique, pris 40, vie 0/100, MORT", self.lancer("combat", "--lignes", self.partie))
        # Rester dans le feu : 60 coups en une ligne comptent pour 60.
        journal.write_text(COMBAT + '''
{"t":50.0,"quoi":"coup","de":"dragon#9","a":"joueur","avec":"pique","brut":299,"pris":299,"vie":1,"max":300}
{"t":51.0,"quoi":"coup","de":"dragon#9","a":"joueur","avec":"pique","brut":60,"pris":0,"evite":"immortel","vie":1,"max":300,"depuis":50.0,"coups":60}
''', encoding="utf-8")
        texte = self.lancer("combat", self.partie)
        self.assertRegex(texte, r"dragon, pique +61 +299 .* +299 immortel ×60\n")
        self.assertIn("Compte de la vie : juste", texte)
        self.assertIn("0:51.0 [DEGATS] dragon#9 -> joueur : pique 60, pris 0 (immortel), vie 1/300, en 60 coups",
                      self.lancer("combat", "--lignes", self.partie))
        # Une ligne perdue se voit.
        journal.write_text("".join(l for l in COMBAT.splitlines(True) if "potion" not in l), encoding="utf-8")
        self.assertIn("1 trou(s), le premier à 0:40.0 pour joueur", self.lancer("combat", self.partie))

    def test_sorts(self):
        # Combat de 10 à 25 s. La foudre : prête dès 1 s, lancée à 10 et à 20, prête à 16.
        self.partie.with_name("combat_20260101_120000.jsonl").write_text("""\
{"t":0.5,"quoi":"carte","nom":"essai","combat_fini_apres_s":5.0}
{"t":1.0,"quoi":"barre","cases":["foudre","dash","coup_puissant"]}
{"t":10.0,"quoi":"sort","sort":"foudre","case":"foudre","etat":"utilisé","cible":"squelette_hache#7","mana_avant":100,"mana":80,"recharge_s":6.0}
{"t":10.0,"quoi":"coup","de":"joueur","a":"squelette_hache#7","avec":"foudre","brut":30,"pris":30,"vie":70,"max":100}
{"t":12.0,"quoi":"sort","sort":"tir_puissant","case":"coup_puissant","etat":"utilisé","cible":null,"mana_avant":80,"mana":80,"recharge_s":3.0}
{"t":13.0,"quoi":"refus","sort":"foudre","pourquoi":"recharge","appuis":12,"depuis":11.0,"reste_s":5.0,"pendant_s":2.0}
{"t":14.0,"quoi":"coup","de":"joueur","a":"squelette_hache#7","avec":"tir_puissant","brut":60,"pris":60,"vie":10,"max":100}
{"t":15.0,"quoi":"coup","de":"dragon_boss#9","a":"joueur","avec":"griffe","brut":5,"pris":5,"vie":95,"max":100}
{"t":15.0,"quoi":"effet","a":"joueur","nom":"étourdi","etat":"début"}
{"t":15.0,"quoi":"sort","sort":"tir_puissant","case":"coup_puissant","etat":"prêt","apres_s":3.0}
{"t":16.0,"quoi":"sort","sort":"foudre","case":"foudre","etat":"prêt","apres_s":6.0}
{"t":18.0,"quoi":"effet","a":"joueur","nom":"étourdi","etat":"fin","duree_s":3.0}
{"t":18.5,"quoi":"incantation","sort":"foudre","etat":"début","duree_s":2.0,"cible":"squelette_hache#7"}
{"t":19.0,"quoi":"incantation","sort":"foudre","etat":"interrompue","pourquoi":"mouvement","apres_s":0.5}
{"t":20.0,"quoi":"sort","sort":"foudre","case":"foudre","etat":"utilisé","cible":"squelette_hache#7","mana_avant":80,"mana":60,"recharge_s":6.0}
{"t":20.0,"quoi":"coup","de":"joueur","a":"squelette_hache#7","avec":"foudre","brut":30,"pris":10,"vie":0,"max":100,"mortel":true}
{"t":21.0,"quoi":"attaque","de":"dragon_boss#9","avec":"souffle","etat":"lancée"}
{"t":24.0,"quoi":"attaque","de":"dragon_boss#9","avec":"souffle","etat":"évitée"}
{"t":25.0,"quoi":"barre","cases":["foudre","dash","coup_puissant"]}
""", encoding="utf-8")
        texte = self.lancer("combat", self.partie)
        self.assertIn("Sorts du joueur, sur 0:15.0 de combat", texte)
        # 4 s prête et inutile sur 15 ; 0 s d'attente au début du combat, puis 4 s.
        self.assertRegex(texte, r"foudre +2 +40 +2\.7 +27% +2\.0 s")
        # Prêt de 10 à 12 s, puis de 15 à 25 s : 12 s sur 15.
        self.assertRegex(texte, r"tir_puissant +1 +60 +4\.0 +80% +2\.0 s")
        self.assertRegex(texte, r"dash +0 +0 +0\.0 +100% +-")
        self.assertIn("Appuis refusés : foudre, recharge ×12", texte)
        self.assertIn("Incantations : 1 commencées, 1 coupées (foudre, mouvement)", texte)
        self.assertRegex(texte, r"joueur, étourdi +1 fois, 3\.0 s en tout, actif 20% du combat")
        self.assertRegex(texte, r"dragon_boss, souffle +1 lancées, 0 touchées, 1 évitées")

    def test_essais(self):
        self.partie.write_text("""\
[PARTIE] [00:01.000] [INFO] [carte] ouverte : jeu
[PARTIE] [00:02.000] [INFO] [butin] bu : potion_vie (Potion) ×1
[PARTIE] [00:03.000] [INFO] [carte] ouverte : essai
[PARTIE] [00:10.000] [INFO] [sorts] rangé : foudre, case 6 -> case 2, échangé avec blocage
[PARTIE] [01:10.000] [INFO] [sorts] rangé : foudre, case 2 -> case 6, échangé avec blocage
[PARTIE] [01:11.000] [INFO] [essai] coché : ranger_la_barre, par le journal, fiche deplacer_sorts, à 12:01:11
[PARTIE] [01:12.000] [INFO] [essai] coché : cascades, au clic, fiche cascades, à 12:01:12
[PARTIE] [01:13.000] [INFO] [essai] coché : curseur, au clic, fiche curseur, à 12:01:13
[PARTIE] [01:14.000] [INFO] [essai] décoché : curseur, au clic, fiche curseur, à 12:01:14
[PARTIE] [01:15.000] [INFO] [essai] coché : [sorts] rangé, au clic, à 12:01:15
""", encoding="utf-8")
        self.partie.with_name("combat_20260101_120000.jsonl").write_text(COMBAT, encoding="utf-8")
        texte = self.lancer("essais", self.partie)
        self.assertRegex(texte, r"deplacer_sorts +2 fois, la dernière à 12:01:10 : \[sorts\] rangé : foudre, case 2 ")
        self.assertRegex(texte, r"bouclier +1 fois, la dernière à 12:00:13 ")
        faits, reste = texte.split("Pas de trace :")
        self.assertRegex(faits, r"Cochés dans la liste, sans trace :\n  cascades +au clic à 12:01:12\n\n$")
        self.assertNotIn("potions", faits)  # bue sur l'autre carte
        self.assertRegex(reste, r"potions +Perdre de la vie")
        self.assertRegex(reste, r"sans évènement à chercher .*cascades")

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
