"""Range les modèles du décor des mines en scènes prêtes à poser, avec des formes solides simples.

	python3 outils/mines_decor/scenes.py <fiches.json de fabriquer.py>

Écrit les scènes de scenes/mines/decor/ et, une seule fois, les réglages d'import des modèles, des
images et des sons des mines : les matières partagées sont reliées par leur nom. Rien de solide au-dessus
d'un passage : les vagues cherchent le sol d'en haut.
"""

import json
import os
import re
import sys

RACINE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DECOR = "res://assets/mines/decor/"
FEU = "res://scenes/effets/flamme_torche.tscn"
SCRIPT_DU_FEU = "res://scripts/mines/decor/feu.gd"
K = 7.08  # la crypte, en mètres


# --- Les formes : ce qu'elles valent, et où ---------------------------------------------------

def bloc(large, haut, long_, x=0.0, y=0.0, z=0.0):
	"""Une boîte posée à la hauteur [y]."""
	return ("BoxShape3D", {"size": "Vector3(%g, %g, %g)" % (large, haut, long_)}, (x, y + haut / 2.0, z))


def rond(rayon, haut, x=0.0, y=0.0, z=0.0):
	return ("CylinderShape3D", {"radius": "%g" % rayon, "height": "%g" % haut}, (x, y + haut / 2.0, z))


def pente(x0, x1, points):
	"""Un bloc penché : [points] = quatre coins (y, z) vus de côté."""
	coins = [v for x in (x0, x1) for y, z in points for v in (x, y, z)]
	return ("ConvexPolygonShape3D", {"points": "PackedVector3Array(%s)" % ", ".join("%g" % round(v, 3) for v in coins)}, (0.0, 0.0, 0.0))


def formes_du_pont(large=1.0, haut=1.0, long_=1.0):
	"""Le dessus se marche en dix pentes, et deux parapets bordent le chemin."""
	profil = [(-10.13, 0.03), (-8.0, 0.85), (-6.4, 1.41), (-5.0, 1.86), (-3.3, 2.22), (0.0, 2.5), (3.3, 2.22), (5.0, 1.86), (6.4, 1.41), (8.0, 0.85), (10.13, 0.03)]
	formes = []
	for (z0, y0), (z1, y1) in zip(profil, profil[1:]):
		z0, z1, y0, y1 = z0 * long_, z1 * long_, y0 * haut, y1 * haut
		sol = [(y0, z0), (y1, z1), (max(y1 - 0.6, -0.4), z1), (max(y0 - 0.6, -0.4), z0)]
		formes.append(pente(-2.94 * large, 2.94 * large, sol))
		for cote in (-1.0, 1.0):
			mur = [(y0, z0), (y1, z1), (y1 + 0.95 * haut, z1), (y0 + 0.95 * haut, z0)]
			formes.append(pente(cote * 2.07 * large, cote * 2.94 * large, mur))
	return formes


def formes_de_la_salle():
	formes = [bloc(13.9, 0.5, 21.3, 0, -0.5, -10.6), bloc(13.9, 1.74, 7.4, 0, 0, -17.6)]
	formes += [bloc(0.5, 6.94, 21.3, 7.19 * c, 0, -10.6) for c in (-1, 1)] + [bloc(14.9, 6.94, 0.5, 0, 0, -21.5)]
	formes += [bloc(2.1, 6.94, 1.8, 6.94 * c, 0, z) for c in (-1, 1) for z in (-6.94, -14.31, -21.25)]
	formes += [bloc(0.7, 2.13, 0.95, x, 0, -13.97) for x in (-5.2, -1.74, 1.74, 5.2)]
	formes += [bloc(0.7, 2.13, 0.95, x, 1.73, -19.78) for x in (-3.17, 3.17)]
	formes += [pente(m - 1.75, m + 1.75, [(0.0, -12.05), (1.74, -13.95), (0.0, -13.95)]) for m in (-3.47, 3.47)]
	return formes + [bloc(2.5, 1.9, 5.0, 0, 1.74, -17.55)]


# --- Les scènes : [modèle, où, taille], les formes, et le reste ------------------------------------

def simple(modele, *formes):
	return {"modeles": [(modele, (0, 0, 0), (1, 1, 1))], "formes": list(formes)}


def feu(modele, hauteur, *formes):
	return {**simple(modele, *formes), "feu": hauteur}


COLONNE = {"Pres": ["visibility_range_end = 45.0", "visibility_range_end_margin = 3.0"], "Loin": ["visibility_range_begin = 45.0", "visibility_range_begin_margin = 3.0"]}
CERCUEIL = [bloc(4.8, 0.3, 6.6), bloc(3.8, 0.3, 5.6, 0, 0.3), bloc(2.5, 1.9, 5.0, 0, 0.6)]
PIEDS_DE_GALERIE = [bloc(3.1, 3.4, 3.7, 9.55 * c) for c in (-1, 1)]

SCENES = {
	"cercueil_des_rois": {"modeles": [("socle", (0, 0, 0), (1, 1, 1)), ("cercueil", (0, 0.6, 0), (1, 1, 1))], "formes": CERCUEIL},
	"salle_des_rois": simple("salle_des_rois", *formes_de_la_salle()),
	"marches": simple("marches", pente(-1.9, 1.9, [(0.0, 1.05), (1.74, -0.95), (0.0, -0.95)])),
	"niche": simple("niche", bloc(2.8, 3.7, 0.7, 0, 0, -0.14)),
	"petit_pilier": simple("petit_pilier", bloc(0.7, 2.13, 0.95)),
	"pilier_bleu": simple("pilier_bleu", bloc(3.0, 13.0, 3.0)),
	"pilier_bleu_haut": {"modeles": [("pilier_bleu", (0, 0, 0), (1, 1, 1)), ("pilier_bleu", (0, 13, 0), (1, 1, 1))], "formes": [bloc(3.0, 26.0, 3.0)]},
	"colonne_antique": {**simple("colonne_antique", bloc(2.6, 13.0, 2.6)), "retouches": COLONNE},
	"colonne_antique_haute": {"modeles": [("colonne_antique", (0, 0, 0), (1, 1, 1)), ("colonne_antique", (0, 12.98, 0), (1, 1, 1))],
		"formes": [bloc(2.6, 26.0, 2.6)], "retouches": COLONNE},
	"gardien": simple("gardien", rond(2.0, 1.0), rond(1.4, 5.0, 0, 1.0)),
	"arche": simple("arche", *[bloc(3.1, 4.2, 3.9, 3.6 * c) for c in (-1, 1)]),
	"arche_de_galerie": simple("arche_de_galerie", *PIEDS_DE_GALERIE),
	"arche_de_boyau": {"modeles": [("arche_de_galerie", (0, 0, 0), (0.5625, 0.5625, 0.5625))], "formes": [bloc(1.75, 1.9, 2.1, 5.37 * c) for c in (-1, 1)]},
	"porte_naine": {**simple("porte_naine", *[bloc(1.45, 5.0, 1.5, 2.78 * c) for c in (-1, 1)]),
		"battants": {"BattantGauche": bloc(2.05, 4.95, 0.3, 1.025, 0, 0.2), "BattantDroit": bloc(2.05, 4.95, 0.3, -1.025, 0, 0.2)}},
	"pont": simple("pont", *formes_du_pont()),
	"pont_du_vide": {"modeles": [("pont", (0, 0, 0), (2.38, 0.72, 1.45))], "formes": formes_du_pont(2.38, 0.72, 1.45)},
	"vasque": feu("vasque", 1.85, rond(0.45, 1.9)),
	"brasero_cage": feu("brasero_cage", 1.55, bloc(0.85, 1.9, 0.85)),
	"brasero_coupe": feu("brasero_coupe", 1.7, bloc(0.85, 1.8, 0.85)),
	"pierre_dressee": simple("pierre_dressee", bloc(1.0, 3.0, 0.85)),
	"wagonnet_mine": simple("wagonnet_mine", bloc(1.4, 1.75, 2.5)),
	"wagonnet_rouille": simple("wagonnet_rouille", bloc(1.1, 1.4, 1.65)),
	"cadre_de_mine": simple("cadre_de_mine", *[bloc(0.9, 5.7, 0.9, 7.2 * c) for c in (-1, 1)]),
	"jarre_ronde": simple("jarre_ronde", rond(0.33, 0.9)),
	"jarre_haute": simple("jarre_haute", rond(0.38, 0.9)),
	"tonneau": simple("tonneau", rond(0.44, 0.95)),
	"barriere": simple("barriere", bloc(2.25, 1.3, 0.12)),
	"roche_1": simple("roche_1", bloc(1.2, 1.0, 1.1)),
	"roche_2": simple("roche_2", bloc(1.1, 1.0, 1.1)),
	"roche_3": simple("roche_3", bloc(1.0, 1.0, 1.1)),
	"rochers": simple("rochers", bloc(1.7, 0.75, 1.5)),
	"rochers_hauts": simple("rochers_hauts", bloc(1.6, 1.15, 1.6)),
	"urne_ronde": simple("urne_ronde", rond(0.27, 0.82)),
	"urne_carree": simple("urne_carree", bloc(0.5, 0.82, 0.5)),
	"autel": simple("autel", bloc(2.2, 1.0, 1.35)),
}


def place(ou, taille=(1, 1, 1)):
	if tuple(ou) == (0, 0, 0) and tuple(taille) == (1, 1, 1):
		return []
	return ["transform = Transform3D(%g, 0, 0, 0, %g, 0, 0, 0, %g, %g, %g, %g)" % (*taille, *ou)]


def ecrire_scene(nom, fiche):
	racine = "".join(m.capitalize() for m in nom.split("_"))
	dehors, formes, noeuds = [], [], []

	def fichier(genre, chemin):
		id_ = re.sub(r"\W", "_", os.path.basename(chemin).split(".")[0])
		ligne = '[ext_resource type="%s" path="%s" id="%s"]' % (genre, chemin, id_)
		if ligne not in dehors:
			dehors.append(ligne)
		return 'ExtResource("%s")' % id_

	def noeud(ligne, *lignes):
		noeuds.append("\n".join([ligne, *lignes]))

	def forme(genre_valeurs_ou, parent, nom_noeud):
		genre, valeurs, ou = genre_valeurs_ou
		id_ = "Forme%d" % (len(formes) + 1)
		formes.append("\n".join(['[sub_resource type="%s" id="%s"]' % (genre, id_)] + ["%s = %s" % v for v in valeurs.items()]))
		noeud('[node name="%s" type="CollisionShape3D" parent="%s"]' % (nom_noeud, parent), *place(ou), 'shape = SubResource("%s")' % id_)

	en_tete = ['script = %s' % fichier("Script", SCRIPT_DU_FEU)] if "feu" in fiche else []
	noeud('[node name="%s" type="StaticBody3D"]' % racine, "collision_mask = 0", *en_tete)
	instances = []
	for i, (modele, ou, taille) in enumerate(fiche["modeles"]):
		sien = "Modele" if len(fiche["modeles"]) == 1 else "%s%s" % ("".join(m.capitalize() for m in modele.split("_")), "" if [m[0] for m in fiche["modeles"]].count(modele) == 1 else i + 1)
		noeud('[node name="%s" parent="." instance=%s]' % (sien, fichier("PackedScene", DECOR + modele + ".glb")), *place(ou, taille))
		instances.append(sien)
	for sien in instances:
		for objet, lignes in fiche.get("retouches", {}).items():
			noeud('[node name="%s" parent="%s" index="%d"]' % (objet, sien, list(fiche["retouches"]).index(objet)), *lignes)
	for i, f in enumerate(fiche["formes"]):
		forme(f, ".", "Forme" if len(fiche["formes"]) == 1 else "Forme%d" % (i + 1))
	for battant, f in fiche.get("battants", {}).items():
		noeud('[node name="Corps" type="StaticBody3D" parent="Modele/%s"]' % battant, "collision_mask = 0")
		forme(f, "Modele/%s/Corps" % battant, "Forme")
	if "feu" in fiche:
		noeud('[node name="Feu" parent="." instance=%s]' % fichier("PackedScene", FEU), *place((0, fiche["feu"], 0)))
	if "retouches" in fiche or "battants" in fiche:
		for sien in instances:
			noeud('[editable path="%s"]' % sien)
	chemin = os.path.join(RACINE, "scenes/mines/decor", nom + ".tscn")
	os.makedirs(os.path.dirname(chemin), exist_ok=True)
	with open(chemin, "w") as f:
		f.write("\n\n".join(["[gd_scene format=3]", "\n".join(dehors), *formes, *noeuds]) + "\n")


# --- Les réglages d'import, sur le modèle de assets/chateau_nord/ ------------------------------------

def reglages(modele):
	texte = open(os.path.join(RACINE, "assets/chateau_nord", modele + ".import")).read()
	return texte[texte.index("[params]"):]


def ecrire_import(chemin, importeur, genre, parametres):
	if os.path.exists(chemin + ".import"):
		return
	with open(chemin + ".import", "w") as f:
		f.write('[remap]\n\nimporter="%s"\ntype="%s"\n\n[deps]\n\n' % (importeur, genre) + parametres)


def importer(fiches):
	dossier = os.path.join(RACINE, "assets/mines/decor")
	for nom, fiche in fiches["modeles"].items():
		liens = ",\n".join('"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (m, DECOR + m + ".tres", DECOR + m + ".tres") for m in fiche["matieres"])
		subs = '"materials": {\n%s\n}' % liens
		if "rouler" in fiche.get("gestes", []):
			subs = '"animations": {\n"rouler": {\n"settings/loop_mode": 1\n}\n},\n' + subs
		texte = re.sub(r"_subresources=\{.*?\n\}\n(?=gltf)", lambda _: "_subresources={\n%s\n}\n" % subs, reglages("battant.glb"), flags=re.S)
		ecrire_import(os.path.join(dossier, nom + ".glb"), "scene", "PackedScene", texte)
	for nom, fiche in fiches["matieres"].items():
		for genre, image in fiche.get("images", {}).items():
			ecrire_import(os.path.join(dossier, image), "texture", "CompressedTexture2D", reglages("pierre_relief.webp" if genre == "relief" else "pierre.webp"))


def importer_les_sons():
	"""Une boucle se reconnaît à son nom : elle est réglée pour tourner sans fin."""
	for dossier in ("assets/sons/mines", "assets/musiques/mines"):
		for nom in sorted(os.listdir(os.path.join(RACINE, dossier))):
			if nom.endswith(".ogg"):
				boucle = "true" if nom.endswith("_boucle.ogg") else "false"
				ecrire_import(os.path.join(RACINE, dossier, nom), "oggvorbisstr", "AudioStreamOggVorbis",
					"[params]\n\nloop=%s\nloop_offset=0\nbpm=0\nbeat_count=0\nbar_beats=4\n" % boucle)


if __name__ == "__main__":
	importer_les_sons()
	importer(json.load(open(sys.argv[1])))
	for nom, fiche in SCENES.items():
		ecrire_scene(nom, fiche)
	print("%d scènes" % len(SCENES))
