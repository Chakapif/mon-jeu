"""Fabrique la Forteresse du Nord : assets/chateau_nord/*.glb et scenes/chateau_nord.tscn.

Le château de la carte d'essai, dessiné pour ce jeu. Il garde les places et les noms de
scenes/chateau.tscn, que lisent murs_cassables.gd, donjon_ouvert.gd et tour_ouverte.gd.
Avec Blender en module Python (bpy 5), environ 2 minutes :

    python3 outils/chateau_nord/forteresse.py            # tout, scène comprise
    python3 outils/chateau_nord/forteresse.py pan coin   # ces pièces-là seulement

Les images viennent de matieres.py. La scène est réécrite en entier : ce qui se règle à
la main va ailleurs (scenes/chateau_nord/*.tscn).
"""
import os
import sys

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
from tours import *
from cour import *
from dome import *
from etals import *
from sol import *
from vantaux import vantail

ASSETS = os.path.abspath(os.path.join(ICI, "../../assets/chateau_nord"))
SCENE = os.path.abspath(os.path.join(ICI, "../../scenes/chateau_nord.tscn"))

PIECES = {
	"pan": lambda: pan("pan"),
	"pan_porte_nord": lambda: pan("pan_porte_nord", -1, 12),
	"pan_porte_sud": lambda: pan("pan_porte_sud", 1, 13),  # retourné : sa porte passe à x = -6,3
	"coin": lambda: coin("coin", ""),
	"coin_escalier": lambda: coin("coin_escalier", "x"),
	"coin_escalier_sud": lambda: coin("coin_escalier_sud", "z"),  # contre le mur sud : à l'ouest, il fermait la brèche à l'éléphant
	"porte_ouest": porte_ouest,
	"grande_tour": grande_tour,
	"tour_de_guet": tour_de_guet,
	"puits": puits,
	"forge": forge,
	"arene": arene,
	"grande_salle": grande_salle,
	"salle_du_guet": salle_du_guet,
	"battant": battant,
	"etal_armes": etal_armes,
	"etal_armures": etal_armures,
	"etal_potions": etal_potions,
	"mannequin": mannequin,
	"paves": paves,
	"tour_du_dome": tour_du_dome,
	"charrette": charrette,
	"paille": paille,
	"vantail_grande_porte": lambda: vantail("vantail_grande_porte", 1.5, 3.3, 4.8, 51),
	"vantail_porte_de_cote": lambda: vantail("vantail_porte_de_cote", PORTE_L / 2, PORTE_H - PORTE_L / 2 * .95, PORTE_H, 52),
}

DROIT, DEMI_TOUR = "1, 0, 0, 0, 1, 0, 0, 0, 1", "-1, 0, 0, 0, 1, 0, 0, 0, -1"
VERS_EST, VERS_SUD = "0, 0, 1, 0, 1, 0, -1, 0, 0", "0, 0, -1, 0, 1, 0, 1, 0, 0"
PROFIL = {"profil_m": "PackedVector2Array(0, 1.3, 1.4, 1.26, 1.5, 0.95, 6.2, 0.95)", "image_m": "3.0"}
PORTE_DE_COTE = '{"arche_faite": true, "arche_m": -6.3, "ouverture_m": [2.4, 3.4], "gond_m": 1.3, "battant_m": 3.5, "recul_m": 1.34, "demi_passage_m": 1.25, "battant": "res://assets/chateau_nord/vantail_porte_de_cote.glb"}'
GRANDE_PORTE = '{"ouverture_m": [3.0, 4.7], "gond_m": 1.6, "battant_m": 4.9, "recul_m": 2.84, "demi_passage_m": 2.75, "battant": "res://assets/chateau_nord/vantail_grande_porte.glb"}'
CREUX = {"deja_creux": "true"}


def interieur(salle, matieres=""):
	"""Ce que batiment_ouvert.gd met à la place des pièces KayKit de l'intérieur."""
	return {**CREUX, "interieur": '{"scene": "res://scenes/chateau_nord/%s.tscn", "battant": "res://assets/chateau_nord/battant.glb", '
		'"torche": "res://scenes/chateau_nord/torche.tscn"%s}' % (salle, matieres)}


MARCHES = ', "matieres": {"Salle/Escalier": {"matiere_pierre": "res://assets/chateau_nord/pierre_sans_uv.tres", "matiere_bois": "res://assets/chateau_nord/bois_sans_uv.tres"}}'
TREMPLIN = ', "tremplin": Vector3(0, 13.25, 2.6)'  # au milieu de l'estrade : on monte sans toucher le logis ni les tours
# nom : pièce, orientation, x, z, modèle retourné (le dehors est alors vers +z), métadonnées
PLACES = {
	"Corner_NW": ("coin_escalier", DEMI_TOUR, 60, -30, False, {}),
	"Corner_NE": ("coin", VERS_EST, 120, -30, False, {}),  # sans escalier : l'arène est contre lui
	"Corner_SW": ("coin_escalier_sud", VERS_SUD, 60, 30, False, {}),
	"Corner_SE": ("coin_escalier", DROIT, 120, 30, False, {}),
	"Mur_Nord_1": ("pan", DROIT, 80, -30, False, PROFIL),
	"Mur_Nord_2": ("pan_porte_nord", DROIT, 100, -30, False, {**PROFIL, "porte": PORTE_DE_COTE}),
	"Mur_Sud_1": ("pan", DROIT, 80, 30, True, PROFIL),
	"Mur_Sud_2": ("pan_porte_sud", DROIT, 100, 30, True, {**PROFIL, "porte": PORTE_DE_COTE}),
	"Mur_Est_1": ("pan", VERS_EST, 120, -10, True, PROFIL),
	"Mur_Est_2": ("pan", VERS_EST, 120, 10, True, PROFIL),
	"Mur_Ouest": ("pan", VERS_EST, 60, 10, False, PROFIL),
	"Porte_Ouest": ("porte_ouest", VERS_EST, 60, -10, False, {"porte": GRANDE_PORTE}),
	"Donjon": ("grande_tour", DROIT, 105, 0, False, interieur("grande_salle", TREMPLIN)),
	"Tour_Guet": ("tour_de_guet", DROIT, 70, 16, False, interieur("salle_du_guet", MARCHES)),
	"Puits": ("puits", DROIT, 70, -20, False, {}),
}


def _rond(rayon, z=0.0):
	return [(rayon * math.cos(math.pi * i / 8), z + rayon * math.sin(math.pi * i / 8)) for i in range(16)]


def _carre(x, z, z0=0.0):
	return [(-x, z0 - z), (x, z0 - z), (x, z0 + z), (-x, z0 + z)]


# Un socle bas serait un sol de plus pour la carte des chemins : ces contours l'en retirent.
# Le perron s'arrête avant ses marches : les ennemis les montent (ennemis_dans_les_tours).
SOCLES = {
	"Donjon": {"NavSocle": _carre(7.1, 7.1), "NavPerron": _carre(2.92, .98, 6.87)},
	"Tour_Guet": {"NavSocle": _rond(4.77, -4.03), "NavPorche": _carre(2.48, 2.4, 1.37)},
	"Puits": {"NavSocle": _rond(1.7)},
}


# Ces collisions vont dans un corps à part, « Creneaux », sur la couche du même nom (calques.gd) :
# elles arrêtent les corps, et laissent passer la vue, les tirs et les sorts.
CRENEAUX, COUCHE_CRENEAUX = ("CollisionCreneau", "CollisionAppui", "CollisionMeurtriere"), 256


def nombre(a):
	return f"{round(a, 4) + 0.0:g}"


def ecrire_la_scene(chocs, torches, meurtrieres):
	noms = list(dict.fromkeys(place[0] for place in PLACES.values()))
	formes, noeuds = {}, []

	def forme(texte, genre):
		if texte not in formes:
			formes[texte] = (f"{genre}_{len(formes) + 1}", genre)
		return formes[texte][0]

	for nom, (piece, tour, x, z, retourne, metas) in PLACES.items():
		noeuds.append(f'[node name="{nom}" type="StaticBody3D" parent="."]\ntransform = Transform3D({tour}, {x}, 0, {z})\n'
			+ "".join(f"metadata/{cle} = {valeur}\n" for cle, valeur in metas.items()))
		noeuds.append(f'[node name="Mesh" parent="{nom}" instance=ExtResource("{piece}")]\n'
			+ (f"transform = Transform3D({DEMI_TOUR}, 0, 0, 0)\n" if retourne else ""))
		sens, deja = -1 if retourne else 1, {}
		for choc in chocs[piece]:
			deja[choc["nom"]] = deja.get(choc["nom"], 0) + 1
			ici = choc["nom"] + (str(deja[choc["nom"]]) if deja[choc["nom"]] > 1 else "")
			if "points" in choc:
				points = ", ".join(nombre(a) for p in choc["points"] for a in (p.x * sens, p.y, p.z * sens))
				shape, place_ = forme(f"points = PackedVector3Array({points})", "ConvexPolygonShape3D"), ""
			else:
				shape = forme("size = Vector3(%s)" % ", ".join(nombre(a) for a in choc["taille"]), "BoxShape3D")
				m, c, s = choc["milieu"], math.cos(choc["angle"]), math.sin(choc["angle"])
				place_ = "transform = Transform3D(%s)\n" % ", ".join(nombre(a) for a in
					(c, 0, s, 0, 1, 0, -s, 0, c, m.x * sens, m.y, m.z * sens))
			parent = nom
			if choc["nom"] in CRENEAUX:
				parent = f"{nom}/Creneaux"
				if not any(n.startswith(f'[node name="Creneaux" type="StaticBody3D" parent="{nom}"]') for n in noeuds):
					noeuds.append(f'[node name="Creneaux" type="StaticBody3D" parent="{nom}"]\n'
						f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)\ncollision_layer = {COUCHE_CRENEAUX}\ncollision_mask = 0\n")
			noeuds.append(f'[node name="{ici}" type="CollisionShape3D" parent="{parent}"]\n{place_}shape = SubResource("{shape}")\n')
		for k, (lieu, cap) in enumerate(torches.get(piece, [])):
			cap += math.pi if retourne else 0.0
			c, s = math.cos(cap), math.sin(cap)
			noeuds.append(f'[node name="TorchePassage{k + 1 if k else ""}" parent="{nom}" instance=ExtResource("torche")]\n'
				"transform = Transform3D(%s)\n" % ", ".join(nombre(a) for a in (c, 0, s, 0, 1, 0, -s, 0, c, lieu.x * sens, lieu.y, lieu.z * sens)))
		# Les meurtrières : leur -z regarde le dehors ; elles sont au sol, au bord de l'ébrasement (test_meurtrieres.gd).
		for k, (lieu, vers) in enumerate(meurtrieres.get(piece, [])):
			cap = math.atan2(-vers.x * sens, -vers.z * sens)
			c, s = math.cos(cap), math.sin(cap)
			noeuds.append(f'[node name="Meurtriere{k + 1}" type="Marker3D" parent="{nom}"]\n'
				"transform = Transform3D(%s)\n" % ", ".join(nombre(a) for a in (c, 0, s, 0, 1, 0, -s, 0, c, lieu.x * sens, lieu.y, lieu.z * sens)))
		for ici, contour in SOCLES.get(nom, {}).items():
			points = ", ".join(nombre(a) for x_, z_ in contour for a in (x_, 0, z_))
			noeuds.append(f'[node name="{ici}" type="NavigationObstacle3D" parent="{nom}"]\nheight = 2.0\n'
				f"vertices = PackedVector3Array({points})\naffect_navigation_mesh = true\navoidance_enabled = false\n")
	entete = ["[gd_scene format=3]\n"]
	entete += [f'[ext_resource type="PackedScene" path="res://assets/chateau_nord/{nom}.glb" id="{nom}"]' for nom in noms]
	entete += ['[ext_resource type="PackedScene" path="res://scenes/chateau_nord/torche.tscn" id="torche"]']
	entete += [""] + [f'[sub_resource type="{genre}" id="{nom}"]\n{texte}\n' for texte, (nom, genre) in formes.items()]
	# ambiance_matieres.gd assombrit les modèles d'origine ; ceux-ci ont déjà leur teinte.
	racine = '[node name="Chateau" type="Node3D"]\nmetadata/matieres_finies = true\n'
	with open(SCENE, "w") as fichier:
		fichier.write("\n".join(entete + [racine] + noeuds))
	print(f"{SCENE} : {len(formes)} formes, {len(noeuds)} nœuds")


if __name__ == "__main__":
	voulues = sys.argv[1:]
	chocs, torches, meurtrieres = {}, {}, {}
	for nom, fabriquer in PIECES.items():
		if voulues and nom not in voulues:
			continue
		vider()
		maille, piece = fabriquer()
		chocs[nom] = piece.chocs
		torches[nom] = piece.torches
		meurtrieres[nom] = piece.meurtrieres
		print("   ", sortir(maille, ASSETS, carreaux(maille, 15.0) if nom == "paves" else None), "Ko", flush=True)
	if not voulues:
		ecrire_la_scene(chocs, torches, meurtrieres)
