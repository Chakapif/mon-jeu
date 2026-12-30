"""Prépare le décor des mines : retire, retouche, allège, met à la taille, range.

	FICHES=<fiches.json> blender --background --factory-startup --disable-autoexec \
		--python outils/mines_decor/fabriquer.py -- <dossier des originaux> <assets/mines/decor> [groupe...]

Les fiches (tailles, matières) servent ensuite à scenes.py.
Groupes : communes (les matières sans image à elles), crypte, bougies, colonne, statue, arche, porte, pont, vasque, braseros, pierre, os,
mine, wagonnet, rails, cimetiere. Sans groupe, tout. En mètres, le milieu du bas en zéro, la face vers +Z
de Godot (-Y de Blender). Les modèles n'ont pas d'image dedans : ils nomment une matière du
dossier, partagée. Pages et auteurs : assets/mines/decor/CREDITS.md.
"""

import math
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np
from mathutils import Matrix, Vector

import commun as c
import signes

COFFRE = "crypte-des-rois-brettmurphy/crypte-des-rois-brettmurphy.glb"
K = 7.08          # la crypte, en mètres : le cercueil fait 5,1 m, comme la tombe de la carte
ECART_RAILS = 1.0  # du milieu d'un rail au milieu de l'autre, pour les trois ensembles


def _images(*noms):
	return [c.pixels(n).copy() for n in noms]


# --- La crypte -------------------------------------------------------------------------------

def crypte(source):
	tout = c.ouvrir(os.path.join(source, COFFRE))
	for o in tout.values():
		c.bouger(o, Matrix.Diagonal((K, K, K, 1.0)))

	def pris(*debuts):
		return [o for n, o in tout.items() if n.startswith(debuts)]

	# Les écritures : effacées partout où il y en avait, remplacées par nos signes.
	couleur, orm, relief = _images("Image_0", "Image_1", "Image_2")
	plaque = (0.775, 0.08, 0.91, 0.135)
	signes.effacer([relief], plaque, tout=True)
	signes.effacer([couleur, relief], (0.325, 0.625, 0.5, 0.725), tout=True)  # une seconde plaque, à peine visible
	signes.graver(couleur, orm, relief, tout["Coffin_Coffin1_0"], plaque, [["couronne", "marteau", "chope", "sablier"]], 0.3, sombre=0.55)
	c.matiere("crypte_cercueil", couleur, relief, orm, metal=0.55)

	couleur, orm, relief = _images("Image_6", "Image_7", "Image_8")
	niche, plaque, bout = (0.555, 0.08, 0.715, 0.205), (0.85, 0.54, 0.93, 0.592), (0.034, 0.003, 0.059, 0.047)
	signes.effacer([couleur, relief], niche, 0.02)
	signes.effacer([couleur, relief], plaque, tout=True)
	signes.effacer([relief], bout, tout=True)
	signes.effacer([couleur, relief], (0.545, 0.31, 0.785, 0.336), tout=True)
	signes.graver(couleur, orm, relief, tout["WallArch_001_StairsArchTrimBrazier_0"], niche,
		[["couronne", "chope", "marteau"], ["montagne", "gemme", "porte"], ["wagonnet", "pioche", "sablier"]], 0.34, sombre=0.6)
	signes.graver(couleur, orm, relief, tout["WallArch_001_StairsArchTrimBrazier_0"], plaque, [["pioche", "gemme", "flamme"]], 0.15)
	signes.graver(couleur, orm, relief, tout["Stairs_001_StairsArchTrimBrazier_0"], bout, [["marteau"]], 0.16)
	c.matiere("crypte_taille", couleur, relief, orm, metal=0.55, creux=False)

	couleur, orm, relief = _images("Image_12", "Image_13", "Image_14")
	bandes = [(0.448, 0.476), (0.574, 0.6), (0.74, 0.766), (0.892, 0.922)]
	places = [0.063, 0.136, 0.221, 0.294]
	noms = [["chope", "couronne", "pioche", "gemme"], ["maillon", "porte", "marteau", "flamme"],
		["montagne", "sablier", "wagonnet", "escalier"], ["pioche", "gemme", "chope", "maillon"]]
	pilier = tout["Pillar_002_Pillar_Texture_0"]
	for (haut, bas), rangee in zip(bandes, noms):
		signes.effacer([couleur, relief], (0.045, haut, 0.33, bas), 0.012)
		for x, nom in zip(places, rangee):
			signes.graver(couleur, orm, relief, pilier, (x - 0.01, haut, x + 0.01, bas), [[nom]], 0.24, creux=1.2)
	c.matiere("crypte_pilier", couleur, relief, orm, metal=0.45)

	for nom, i in (("crypte_mur", 3), ("crypte_sol", 9)):
		couleur, orm, relief = _images(*["Image_%d" % j for j in (i, i + 1, i + 2)])
		c.matiere(nom, couleur, relief, orm, creux=True)

	# Le tapis : sa bande seulement, sans la tête de loup qui est à côté dans l'image.
	tapis = tout["Carpet_001_Banner_Cloth_0"]
	image = c.adoucir(c.pixels("Image_15"), 0.5, 0.4, 0.75)
	image[..., 3] = image[..., 3] > 0.5
	image[..., :3] = np.where(image[..., 3:] > 0.5, image[..., :3], np.array([0.09, 0.16, 0.25], dtype=np.float32))
	uv = tapis.data.uv_layers[0].data
	coins = np.array([u.uv for u in uv])
	bas, haut = np.floor(coins.min(0) * 1024).astype(int), np.ceil(coins.max(0) * 1024).astype(int)
	bande = image[max(bas[1], 0):haut[1], max(bas[0], 0):haut[0]]
	ligne = (np.arange(1024) * bande.shape[0] / 1024).astype(int)
	colonne = (np.arange(256) * bande.shape[1] / 256).astype(int)
	bande = bande[ligne][:, colonne]
	for u in uv:
		u.uv = ((u.uv[0] * 1024 - bas[0]) / (haut[0] - bas[0]), (u.uv[1] * 1024 - bas[1]) / (haut[1] - bas[1]))
	c.matiere("crypte_tapis", bande, cotes=(256, 0, 0), lignes=["roughness = 0.95", "metallic_specular = 0.2", "transparency = 2",
		"alpha_scissor_threshold = 0.5", "cull_mode = 2"], decoupe=True)
	for v in tapis.data.vertices:
		v.co.z = 0.02

	matieres = {"Coffin1": "crypte_cercueil", "StairsArchTrimBrazier": "crypte_taille", "Pillar_Texture": "crypte_pilier",
		"Wall_Tiles": "crypte_mur", "Floor_Tiles": "crypte_sol", "Banner_Cloth": "crypte_tapis"}
	for o in list(tout.values()):
		nom = o.data.materials[0].name
		if nom in matieres:
			c.habiller([o], matieres[nom])

	# Les pièces, une par une.
	seul = [c.copie(tout["Coffin_Coffin1_0"], "Cercueil")]
	c.poser(seul, 1.0)
	c.sortir("cercueil", seul)
	bois = c.copie(pilier, "Pilier")
	bas, haut = c.bornes([bois])
	c.poser([bois], (3.5 / (haut[0] - bas[0]), 3.5 / (haut[1] - bas[1]), 13.0 / (haut[2] - bas[2])))
	c.sortir("pilier_bleu", [bois])
	petit = c.copie(tout["PillarSmall_001_Pillar_Texture_0"], "PetitPilier")
	c.alleger(petit, 380)
	c.poser([petit], 1.0)
	c.sortir("petit_pilier", [petit])
	niche_ = c.copie(tout["WallArch_001_StairsArchTrimBrazier_0"], "Niche")
	c.poser([niche_], 1.0, -90.0)
	c.sortir("niche", [niche_])
	marches = [c.copie(tout["Stairs_001_StairsArchTrimBrazier_0"], "Marches"), c.copie(tout["Stairs_001_Wall_Tiles_0"], "Cotes")]
	c.poser(marches, 1.0)
	c.sortir("marches", marches)
	mur = c.copie(tout["Wall_004_Wall_Tiles_0"], "Mur")
	c.poser([mur], 1.0)
	c.sortir("mur_crypte", [mur])
	sol = c.copie(tout["Floor_001_Floor_Tiles_0"], "Sol")
	c.poser([sol], 1.0)
	c.sortir("sol_crypte", [sol])
	plinthe = c.copie(tout["WallTrim_004_StairsArchTrimBrazier_0"], "Plinthe")
	c.poser([plinthe], 1.0)
	c.sortir("plinthe", [plinthe])
	long_ = c.copie(tapis, "Tapis")
	c.poser([long_], 1.0)
	c.bouger(long_, Matrix.Translation((0, 0, 0.02)))
	c.sortir("tapis", [long_])
	_socle()

	# L'original est une maquette sans mur à droite : le même mur, retourné, la ferme.
	bpy.data.objects.remove(tout.pop("SideCover_Wall_Tiles_0"))
	for nom in [n for n in tout if n.startswith(("Wall_001", "Wall_002", "Wall_003", "WallTrim_001", "WallTrim_002", "WallTrim_003", "WallArch_"))]:
		o = c.copie(tout[nom])
		bas, haut = c.bornes([o])
		c.bouger(o, Matrix.Translation((0, bas[1] + haut[1], 0)) @ Matrix.Rotation(math.pi, 4, "Z"))
		tout[nom + "_droite"] = o

	# Toute la salle, sans le drap, la bannière, les bougies, les toiles, la poussière ni les rayons.
	salle = {"Mur": pris("Wall_", "QWall_", "Stairs_001_Wall", "Stairs_002_Wall"),
		"Sol": pris("Floor_") + [o for o in pris("RaisedTile") if _dans_la_salle(o)],
		"Taille": pris("Stairs_001_Stairs", "Stairs_002_Stairs", "WallArch_", "WallTrim_"),
		"Piliers": pris("Pillar_") + pris("PillarSmall_"), "Cercueil": [tout["Coffin_Coffin1_0"]]}
	for o in pris("PillarSmall_"):
		c.alleger(o, 380)
	autre = c.copie(tapis, "Tapis2")
	c.bouger(autre, Matrix.Translation((0.99 * K, 0, 0)))
	salle["Tapis"] = [tapis, autre]
	faits = [c.reunir(objets, nom) for nom, objets in salle.items()]
	for o in faits:
		c.bouger(o, Matrix.Translation((0, 0.98 * K, 0)))
	c.sortir("salle_des_rois", faits, "origine au milieu de l'entrée, au niveau du sol")


def _dans_la_salle(o):
	bas, haut = c.bornes([o])
	return max(abs(bas[0]), abs(haut[0])) < 0.97 * K and bas[1] > -0.95 * K


# Les deux marches sous le cercueil, aux mesures de la tombe de la première version.
def _socle():
	bas = c.boite("Socle", (4.8, 6.6, 0.3), biseau=0.04, carreau_m=4.0)
	haut = c.boite("Haut", (3.8, 5.6, 0.3), (0, 0, 0.3), 0.04, 4.0)
	socle = c.reunir([bas, haut], "Socle")
	c.habiller([socle], "crypte_sol")
	c.sortir("socle", [socle])


def bougies(source):
	tout = c.ouvrir(os.path.join(source, COFFRE))
	cire = [tout[n] for n in ("Candle_001_low_Candles1_0.001", "Candle_002_low_Candles1_0.001", "Candle_002_low_Candles1_0.002")]
	couleur, orm, relief = _images("Image_20", "Image_21", "Image_22")
	c.matiere("bougie", c.adoucir(couleur, 0.8, 0.6, 0.85), relief, orm, cotes=(256, 256, 256), creux=False, metal=0.0)
	flammes = []
	for o in cire:
		c.alleger(o, 90)
		bas, haut = c.bornes([o])
		bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.0022, radius2=0.0, depth=0.012, location=(0, 0, 0))
		f = bpy.context.active_object
		c.bouger(f, Matrix.Translation(((bas[0] + haut[0]) / 2.0, (bas[1] + haut[1]) / 2.0, haut[2] + 0.004)))
		flammes.append(f)
	c.habiller(cire, "bougie")
	c.habiller(flammes, "braises")
	faits = [c.reunir(cire, "Bougies"), c.reunir(flammes, "Flammes")]
	c.poser(faits, 5.2)
	c.sortir("bougies", faits, "« Flammes » se cache pour les éteindre")


# --- La salle des colonnes ----------------------------------------------------------------------

def colonne(source):
	pres = list(c.ouvrir(os.path.join(source, "colonne-undredem/colonne-undredem.glb")).values())[0]
	couleur, orm, relief = _images("Image_0", "Image_1", "Image_2")
	c.matiere("colonne_antique", c.adoucir(couleur, 0.6, 0.6, 1.5, (0.94, 0.98, 1.06)), relief, orm, metal=0.0)
	pres.name = "Pres"
	c.poser([pres], (3.6 / 2.42, 3.6 / 2.42, 13.0 / 9.99))
	c.habiller([pres], "colonne_antique")
	loin = c.copie(pres, "Loin")
	c.alleger(pres, 3000)
	c.alleger(loin, 700)
	c.sortir("colonne_antique", [pres, loin], "« Pres » jusqu'à 45 m, « Loin » au-delà")


def statue(source):
	tout = c.ouvrir(os.path.join(source, "statue-tombeau-undredem/statue-tombeau-undredem.glb"))
	couleur, orm = _images("Image_0", "Image_1")
	c.matiere("gardien", c.adoucir(couleur, 0.6, 0.5, 1.15), None, orm, cotes=(512, 512, 512), creux=False)
	fait = c.reunir(list(tout.values()), "Gardien")
	c.poser([fait], 6.0 / 5590.78)
	c.habiller([fait], "gardien")
	c.sortir("gardien", [fait])


def arche(source):
	fichier = os.path.join(source, "arche-bitgem/arche-bitgem.glb")
	petite = list(c.ouvrir(fichier).values())[0]
	couleur, orm = _images("Image_0", "Image_1")
	c.matiere("arche", couleur, None, orm, creux=False)
	petite.name = "Arche"
	c.poser([petite], 0.0155)
	c.habiller([petite], "arche")
	c.sortir("arche", [petite], "passage libre : 4,0 m sur 5,8 m au milieu")

	# La même en grand, pour une bouche de galerie : les pierres gardent leur taille, il y en a plus.
	pierre = list(c.ouvrir(fichier).values())[0]
	coupe, centre, rayon = 275.0, 237.0, 144.0
	pied = c.copie(pierre)
	c.couper(pied, (0, 0, coupe), (0, 0, 1), False)
	c.couper(pied, (0, 0, 0), (1, 0, 0), True)
	secteur = c.copie(pierre)
	debut, fin = math.radians(25.0), math.radians(90.0)
	c.couper(secteur, (0, 0, centre), (math.sin(fin), 0, -math.cos(fin)), True)
	c.couper(secteur, (0, 0, centre), (-math.sin(debut), 0, math.cos(debut)), True)
	taille, profond, naissance = 0.016, 0.014, 3.4
	demi, haute = 8.0, 10.0 - naissance
	faits = []
	combien = 6
	for i in range(combien):
		o = c.copie(secteur)
		points = np.array([v.co for v in o.data.vertices])
		r = np.hypot(points[:, 0], points[:, 2] - centre)
		part = (np.arctan2(points[:, 2] - centre, points[:, 0]) - debut) / (fin - debut)
		if i % 2:
			part = 1.0 - part
		angle = (i + part) * math.pi / combien
		trop = (r - rayon) * taille
		neufs = np.stack([(demi + trop) * np.cos(angle), points[:, 1] * profond, naissance + (haute + trop) * np.sin(angle)], 1)
		for v, p in zip(o.data.vertices, neufs):
			v.co = p
		if i % 2:
			o.data.flip_normals()
		faits.append(o)
	for cote in (1.0, -1.0):
		o = c.copie(pied)
		c.bouger(o, Matrix.Diagonal((cote, 1, 1, 1)) @ Matrix.Translation((demi - 139.0 * taille, 0, 0)) @ Matrix.Diagonal((taille, profond, naissance / coupe, 1.0)))
		faits.append(o)
	for o in (pierre, pied, secteur):
		bpy.data.objects.remove(o)
	grande = c.reunir(faits, "ArcheDeGalerie")
	if grande.data.has_custom_normals:
		c.choisir([grande])
		bpy.ops.mesh.customdata_custom_splitnormals_clear()
	c.choisir([grande])
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.remove_doubles(threshold=0.004)
	bpy.ops.object.mode_set(mode="OBJECT")
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38.0))
	bas, _ = c.bornes([grande])
	c.bouger(grande, Matrix.Translation((0, 0, -bas[2])))
	c.habiller([grande], "arche")
	c.sortir("arche_de_galerie", [grande], "passage libre : 16 m sur 10 m")


def porte(source):
	"""Le cadre, un panneau fixe au-dessus de 5 m, et deux battants faits de planches séparées."""
	large, haut, demi = 0.02316, 0.0195, 603.5
	coupe = 5.0 / haut
	entiere = list(c.ouvrir(os.path.join(source, "porte-naine-slayver/porte-naine-slayver.glb")).values())[0]
	couleur, relief = _images("Image_0", "Image_1")
	c.matiere("porte", c.adoucir(couleur, 0.75, 0.42, 0.85), relief, lignes=["roughness = 0.8", "metallic_specular = 0.25", "cull_mode = 2"])
	c.habiller([entiere], "porte")
	cadre, planches, ferrures, clous, poignee = [], [], [], [], []
	for o in c.morceaux(entiere):
		bas, sommet = c.bornes([o])
		faces = len(o.data.polygons)
		if faces == 8:
			planches.append(o)
		elif faces == 34:
			ferrures.append(o)
		elif faces == 30:
			clous.append(o)
		elif bas[1] > 520.0 and sommet[1] < 690.0 and faces in (18, 72):
			poignee.append(o)
		else:
			cadre.append(o)
	planches.sort(key=lambda o: c.bornes([o])[0][1])
	assert len(planches) == 7 and len(ferrures) == 2 and len(poignee) == 2
	# Les planches se touchent, et les bords passent derrière le cadre : aucun jour.
	bords = [c.bornes([o]) for o in planches]
	limites = [510.0] + [(bords[i][1][1] + bords[i + 1][0][1]) / 2.0 for i in range(6)] + [697.0]
	for i, o in enumerate(planches):
		fois = (limites[i + 1] - limites[i]) / (bords[i][1][1] - bords[i][0][1])
		for v in o.data.vertices:
			v.co.y = limites[i] + (v.co.y - bords[i][0][1]) * fois
			v.co.z += max(v.co.z - coupe, 0.0) * 0.1
	hautes, gauche, droite = [], [], []
	for o in planches:
		dessus = c.copie(o)
		c.couper(dessus, (0, 0, coupe), (0, 0, 1), True)
		for v in dessus.data.vertices:  # l'arc du cadre est plus large que ses montants
			cote = -1.0 if v.co.y < 522.0 else 1.0 if v.co.y > 685.0 else 0.0
			v.co.y += 28.0 * cote
			v.co.z += 40.0 * abs(cote) if v.co.z > coupe + 1.0 else 0.0
		hautes.append(dessus)
		c.couper(o, (0, 0, coupe), (0, 0, 1), False)
		bas, sommet = c.bornes([o])
		if bas[1] < demi < sommet[1]:
			autre = c.copie(o)
			c.couper(autre, (0, demi, 0), (0, 1, 0), True)
			droite.insert(0, autre)
			c.couper(o, (0, demi, 0), (0, 1, 0), False)
			gauche.append(o)
		else:
			(gauche if sommet[1] <= demi else droite).append(o)
	miroir = Matrix.Translation((0, 2.0 * demi, 0)) @ Matrix.Diagonal((1, -1, 1, 1))
	fers = {"G": [], "D": []}
	for o in ferrures:
		c.couper(o, (0, 598.0, 0), (0, 1, 0), False)
		milieu = c.bornes([o])
		siens = [k for k in clous if c.bornes([k])[1][1] < 598.0 and milieu[0][2] < c.bornes([k])[0][2] < milieu[1][2]]
		clous = [k for k in clous if k not in siens]
		fer = c.reunir([o] + siens, "Fer")
		fers["G"].append(fer)
		autre = c.copie(fer)
		c.bouger(autre, miroir)
		fers["D"].append(autre)
	for o in clous:
		bpy.data.objects.remove(o)
	anneau = c.reunir(poignee, "Anneau")
	c.bouger(anneau, Matrix.Translation((0, 622.0 - 656.0, 0)))
	autre = c.copie(anneau)
	c.bouger(autre, miroir)

	pose = Matrix.Diagonal((large, haut, haut, 1.0)) @ Matrix.Rotation(math.radians(-90.0), 4, "Z") @ Matrix.Translation((0, -demi, 0))
	poutre = c.boite("Poutre", (4.8, 0.34, 0.36), (0, -0.2, 4.84), 0.03)
	for face in poutre.data.polygons:
		for boucle in face.loop_indices:
			p = poutre.data.vertices[poutre.data.loops[boucle].vertex_index].co
			poutre.data.uv_layers[0].data[boucle].uv = (0.1 + (p.x + 2.4) / 4.8 * 0.3, 0.24 - (p.z - 4.84 + p.y + 0.37) * 0.05)
	c.habiller([poutre], "porte")
	poutre.data.uv_layers[0].name = "UVMap"
	fait = [c.reunir(cadre, "Cadre")]
	for o in fait + hautes:
		c.bouger(o, pose)
	fait.append(c.reunir(hautes + [poutre], "Tympan"))
	for cote, planches_, fers_, prise in (("Gauche", gauche, fers["G"], autre), ("Droit", droite, fers["D"], anneau)):
		gond = bpy.data.objects.new("Battant" + cote, None)
		bpy.context.scene.collection.objects.link(gond)
		gond.location = (-2.05 if cote == "Gauche" else 2.05, 0, 0)
		pieces = [("Planche", o) for o in planches_] + [("Ferrure", o) for o in fers_] + [("Poignee", prise)]
		rangs = {}
		for genre, o in pieces:
			rangs[genre] = rangs.get(genre, 0) + 1
			o.name = "%s%s%d" % (genre, cote[0], rangs[genre])
			c.bouger(o, pose)
			bas, sommet = c.bornes([o])
			milieu = Vector((bas + sommet) / 2.0)
			c.bouger(o, Matrix.Translation(-milieu))
			o.parent = gond
			o.location = milieu - gond.location
			fait.append(o)
	bpy.context.view_layer.update()
	c.sortir("porte_naine", fait, "battants de 2 m sur 5 m, un gond par battant, chaque planche à part")


def pont(source):
	o = list(c.ouvrir(os.path.join(source, "pont-gravityjack/pont-gravityjack.glb")).values())[0]
	couleur, orm, relief = _images("Image_0", "Image_1", "Image_2")
	c.matiere("pont", c.adoucir(couleur, 0.35, 0.4, 0.78, (0.93, 0.98, 1.08)), relief, orm, rugueux=(0.25, 0.7))
	o.name = "Pont"
	c.poser([o], 1.0)
	c.habiller([o], "pont")
	c.sortir("pont", [o])


# --- Le feu, les pierres, les os ------------------------------------------------------------------

def _charbons(source):
	tout = c.ouvrir(os.path.join(source, "brasero-artisscary/brasero-artisscary.glb"))
	return tout["Coal .012_Coal_0"], tout["CoalpitBase_Material_0"], tout


def vasque(source):
	charbon, braise, tout = _charbons(source)
	pierre, fer = tout["BaseStone_Base Stone_0"], tout["Cage.001_Dark Iron_0"]
	c.peindre(pierre, np.full((len(pierre.data.loops), 3), (0.36, 0.38, 0.41)))
	c.peindre(fer, np.full((len(fer.data.loops), 3), (0.25, 0.18, 0.15)))
	c.peindre(charbon, np.full((len(charbon.data.loops), 3), (0.1, 0.095, 0.1)))
	c.habiller([pierre, fer, charbon], "peint")
	cendre = c.copie(braise, "Cendre")
	c.peindre(cendre, np.full((len(cendre.data.loops), 3), (0.14, 0.13, 0.13)))
	c.habiller([cendre], "peint")
	c.bouger(cendre, Matrix.Translation((0, 0, -2.0)))
	c.habiller([braise], "braises")
	corps = c.reunir([pierre, fer, charbon, cendre], "Vasque")
	braise.name = "Braises"
	c.poser([corps, braise], 1.9 / 456.8)
	c.sortir("vasque", [corps, braise], "« Braises » se cache pour l'éteindre")


def braseros(source):
	charbon, braise, tout = _charbons(source)
	for nom, o in (("Charbon", charbon), ("Braise", braise)):
		o.name = nom
		o.data.name = nom
	c.peindre(charbon, np.full((len(charbon.data.loops), 3), (0.1, 0.095, 0.1)))
	dossier = tempfile.TemporaryDirectory()  # Blender vide le sien en ouvrant le fichier suivant
	chemin = os.path.join(dossier.name, "charbons.blend")
	bpy.data.libraries.write(chemin, {charbon, braise})
	tout = c.ouvrir(os.path.join(source, "braseros-burnedhrum/braseros-burnedhrum.glb"))
	couleur, orm, relief = _images("Image_0", "Image_1", "Image_2")
	c.matiere("brasero_or", c.adoucir(couleur, 0.8, 0.45, 0.75), relief, orm, cotes=(512, 512, 512), metal=0.0, rugueux=(0.1, 0.7))
	couleur, orm, relief = _images("Image_3", "Image_4", "Image_5")
	c.matiere("brasero_socle", c.adoucir(couleur, 0.35, 0.4, 0.72, (0.95, 0.98, 1.06)), relief, orm, cotes=(512, 512, 512), metal=0.0)
	c.habiller([tout["Object_2"]], "brasero_or")
	c.habiller([tout["Object_3"]], "brasero_socle")
	with bpy.data.libraries.load(chemin) as (de, vers):
		vers.objects = ["Charbon", "Braise"]
	for o in vers.objects:
		bpy.context.scene.collection.objects.link(o)
	for nom, cote, rayon, fond in (("brasero_cage", -1.0, 34.0, 262.0), ("brasero_coupe", 1.0, 52.0, 292.0)):
		morceaux = []
		for cle, sien in (("Object_2", "Coupe"), ("Object_3", "Pied")):
			o = c.copie(tout[cle], sien)
			c.couper(o, (0, 0, 0), (1, 0, 0), cote > 0.0)
			morceaux.append(o)
		c.alleger(morceaux[0], 1100)
		bas, haut = c.bornes([morceaux[1]])
		milieu = (bas + haut) / 2.0
		siens = [c.copie(bpy.data.objects["Charbon"], "Charbons"), c.copie(bpy.data.objects["Braise"], "Braises")]
		c.habiller([siens[0]], "peint")
		c.habiller([siens[1]], "braises")
		for o in siens:
			c.bouger(o, Matrix.Translation((milieu[0], milieu[1], fond)) @ Matrix.Diagonal((rayon / 112.0,) * 3 + (1.0,)) @ Matrix.Translation((0, 0, -388.0)))
		tous = morceaux + siens
		c.poser(tous, 0.0055)
		c.sortir(nom, tous, "« Braises » se cache pour l'éteindre")


def pierre(source):
	o = list(c.ouvrir(os.path.join(source, "pierre-runes-danciu/pierre-runes-danciu.glb")).values())[0]
	couleur, orm, relief, lueur = _images("Image_0", "Image_1", "Image_3", "Image_2")
	# Seulement la ligne de signes, plus forte : l'image d'origine a aussi des taches ailleurs.
	force = np.clip(c.gris(lueur) * 2.6, 0.0, 1.0)
	garde = np.zeros_like(force)
	h, l = force.shape
	garde[int(0.56 * h):, int(0.32 * l):int(0.44 * l)] = 1.0
	force *= garde
	c.matiere("pierre_runes", c.adoucir(couleur, 1.0, 0.45, 0.8, (0.92, 0.97, 1.08)), relief, orm, cotes=(1024, 1024, 512), creux=False, metal=0.0)
	fiche = c.MATIERES["pierre_runes"]
	fiche["images"]["lueur"] = c.ecrire(c.reduire(force[..., None] * np.array([0.5, 0.88, 1.0], dtype=np.float32), 1024), "pierre_runes_lueur", 80)
	fiche["lignes"] = ["emission_energy_multiplier = 3.0"]
	c.ecrire_matiere("pierre_runes", fiche)
	o.name = "PierreDressee"
	c.poser([o], 3.6 / 874.2, 180.0)
	c.bouger(o, Matrix.Translation((0, 0, -0.4)))
	c.habiller([o], "pierre_runes")
	c.sortir("pierre_dressee", [o], "40 cm sous le sol, 3,2 m au-dessus")


def os_(source):
	o = list(c.ouvrir(os.path.join(source, "tas-os-3dsauce/tas-os-3dsauce.glb")).values())[0]
	couleur, = _images("Image_0")
	c.matiere("os", c.adoucir(couleur, 0.8, 0.55, 0.8), cotes=(512, 0, 0), lignes=["roughness = 0.9", "metallic_specular = 0.25"])
	o.name = "TasDOs"
	c.poser([o], 0.0128)
	c.bouger(o, Matrix.Translation((0, 0, -0.04)))
	c.habiller([o], "os")
	c.sortir("tas_d_os", [o])


# --- La mine ----------------------------------------------------------------------------------------

def mine(source):
	tout = c.ouvrir(os.path.join(source, "mine-loafbrr/contenu/GLTF/MinesPack.gltf"))
	petit = {"cotes": (512, 512, 512), "creux": False}

	def trois(debut, rugueux="METALLIC-%s_ROUGHNESS"):
		return _images(debut + "_Base Color", debut + "_NORMAL", debut + "_" + rugueux % debut)

	# Le trait blanc des arêtes brillait par une image à part (EdgeMask) : elle n'est pas reprise.
	couleur, relief, orm = trois("Cart_1k")
	c.matiere("mine_wagonnet", c.adoucir(couleur, 0.2, 0.3, 0.85, (1.12, 0.98, 0.86)), relief, orm, metal=0.35, rugueux=(0.3, 0.7), **petit)
	couleur, relief, orm = _images("Rails_albedo", "Rails_normal", "Rails_metalness-Rails_roughness")
	droit = relief[..., :3]
	relief[..., :3] = np.where(droit <= 0.0031308, droit * 12.92, 1.055 * np.maximum(droit, 1e-6) ** (1.0 / 2.4) - 0.055)
	c.matiere("mine_bois", c.adoucir(couleur, 0.12, 0.3, 0.75, (1.08, 0.98, 0.84)), relief, orm, metal=0.35, rugueux=(0.3, 0.7), **petit)
	couleur, relief, orm = trois("Jars_1k")
	c.matiere("mine_jarres", c.adoucir(couleur, 0.24, 0.35, 0.9, (1.14, 0.97, 0.82)), relief, orm, metal=0.0, rugueux=(0.2, 0.7), **petit)
	couleur, relief, orm = trois("Tools_1k")
	c.matiere("mine_outils", c.adoucir(couleur, 0.55, 0.3, 0.75), relief, orm, metal=0.35, rugueux=(0.2, 0.8), **petit)
	couleur, relief, orm = _images("Rocks_1k_Base Color", "Rocks_1k_NORMAL", "Rocks_1k_ROUGHNESS")
	c.matiere("mine_roche", c.adoucir(couleur, 0.5, 0.3, 0.95), relief, orm, metal=0.0, **petit)
	noms = {"Cart_1k_mat": "mine_wagonnet", "RailsTrim": "mine_bois", "Jars_1k bake preview": "mine_jarres", "Tools_1k_mat": "mine_outils",
		"Rocks_1k bake preview": "mine_roche"}
	for o in tout.values():
		nom = noms.get(o.data.materials[0].name)
		if nom:
			c.habiller([o], nom)
	fois = 1.5 * ECART_RAILS

	pieces = [c.copie(tout[n], nouveau) for n, nouveau in (("Cart_1", "Caisse"), ("CartFrame", "Chassis"), ("CartWheel_2", "RouesAvant"), ("CartWheels_1", "RouesArriere"))]
	c.poser(pieces, fois)
	for o in pieces[2:]:
		bas, haut = c.bornes([o])
		milieu = Vector((bas + haut) / 2.0)
		c.bouger(o, Matrix.Translation(-milieu))
		o.location = milieu
	bpy.context.view_layer.update()
	c.sortir("wagonnet_mine", pieces, "les roues tournent autour de leur axe x")

	for nom, sien, tourne in (("rail_mine_droit", "Rail", 90.0), ("rail_mine_courbe", "Rail_C", 0.0), ("rail_mine_aiguillage", "Rail_Y", 0.0), ("rail_mine_croisement", "Rail_+", 0.0)):
		o = c.copie(tout[sien], "Rail")
		c.bouger(o, Matrix.Rotation(math.radians(tourne), 4, "Z") @ Matrix.Diagonal((fois, fois, fois, 1.0)) @ Matrix.Translation((12.0, -19.0, 0)))
		c.sortir(nom, [o], "carreau de 3 m, son milieu en zéro")

	# Un cadre de tunnel : deux poteaux, une poutre en trois morceaux, deux jambes de force.
	grand = 6.4 / 2.5
	cadre = []
	for cote in (-1.0, 1.0):
		ou = Matrix.Translation((cote * 7.2, 0, 0)) @ Matrix.Diagonal((grand * 1.25, grand * 1.25, grand, 1.0)) @ Matrix.Translation((9.0, -19.0, 0))
		for n in ("WoodPost", "PostBase", "PostBase.001", "WoodSupport_2" if cote < 0.0 else "WoodSupport_4"):
			o = c.copie(tout[n])
			c.bouger(o, ou)
			cadre.append(o)
	for i in range(3):
		o = c.copie(tout["WoodPostBeams_2"])
		bas, haut = c.bornes([o])
		c.bouger(o, Matrix.Translation((-7.8 + 5.2 * i, 0, 5.75)) @ Matrix.Diagonal((5.2 / (haut[0] - bas[0]), 0.62 / (haut[1] - bas[1]), 0.62 / (haut[2] - bas[2]), 1.0)) @ Matrix.Translation((-bas[0], -19.0, -bas[2])))
		cadre.append(o)
	fait = c.reunir(cadre, "Cadre")
	c.sortir("cadre_de_mine", [fait], "passage libre : 14 m sur 5,7 m")

	for nom, siens, taille, tourne in (("pioche", ("ToolHandle", "PickAxe"), 1.35, 0.0), ("pelle", ("ToolHandle", "Shovel"), 1.0, 0.0), ("marteau", ("ToolHandle", "Hammer"), 1.3, 0.0),
			("jarre_ronde", ("Jar_1", "Jar_Handle_2"), 1.0, 0.0), ("jarre_haute", ("Jar_3",), 1.0, 0.0), ("tonneau", ("JarWood", "Cylinder.025"), 1.0, 0.0), ("seau", ("Bucket",), 0.9, 0.0),
			("barriere", ("Fence",), 1.5, 0.0), ("roche_1", ("Rocks_5",), 1.6, 0.0), ("roche_2", ("Rocks_6",), 1.6, 0.0), ("roche_3", ("Rocks_7",), 1.6, 0.0)):
		o = c.reunir([c.copie(tout[n]) for n in siens], nom.replace("_", " ").title().replace(" ", ""))
		c.poser([o], taille, tourne)
		if nom.startswith("roche"):
			c.bouger(o, Matrix.Translation((0, 0, -0.12)))
		c.sortir(nom, [o])


def wagonnet(source):
	"""Celui-ci garde son squelette : il roule, crève une roue et tombe en morceaux."""
	c.vider()
	bpy.ops.import_scene.gltf(filepath=os.path.join(source, "wagonnet-blender3d/wagonnet-blender3d.glb"))
	couleur, orm, relief = _images("Image_0", "Image_1", "Image_2")
	c.matiere("wagonnet_rouille", c.adoucir(couleur, 0.75, 0.4, 1.3), relief, orm, cotes=(1024, 512, 512), metal=0.35, rugueux=(0.2, 0.8))
	for o in list(bpy.data.objects):
		if o.name.startswith("Icosphere") or o.name == "Minecart" or o.name == "Object_20":
			bpy.data.objects.remove(o)
	corps, os_du_corps, racine = bpy.data.objects["Object_21"], bpy.data.objects["Object_5"], bpy.data.objects["Sketchfab_model"]
	for m in list(corps.modifiers):
		corps.modifiers.remove(m)
	c.alleger(corps, 2400)
	corps.modifiers.new("squelette", "ARMATURE").object = os_du_corps
	c.habiller([corps], "wagonnet_rouille")
	corps.name, os_du_corps.name, racine.name = "Wagonnet", "Squelette", "Racine"
	gestes = {"Minecart_skeleton|roll": "rouler", "Minecart_skeleton|flat tire": "roue_crevee", "Minecart_skeleton|Dismantle": "demonter"}
	for ancien, nouveau in gestes.items():
		bpy.data.actions[ancien].name = nouveau
	# À l'origine, « rouler » oublie la hauteur du châssis, et « demonter » le remonte dans sa seconde moitié.
	hauteur = 'pose.bones["Bone.001_00"].location'
	roule, casse = bpy.data.actions["rouler"], bpy.data.actions["demonter"]
	roule.fcurves.new(hauteur, index=2).keyframe_points.insert(0, casse.fcurves.find(hauteur, index=2).evaluate(0))
	for courbe in casse.fcurves:
		valeur = courbe.evaluate(45)
		for cle in reversed([k for k in courbe.keyframe_points if k.co.x >= 45]):
			courbe.keyframe_points.remove(cle)
		courbe.keyframe_points.insert(45, valeur)
	os_du_corps.animation_data.action = roule
	bpy.context.scene.frame_set(0)
	racine.scale = (ECART_RAILS / 390.0,) * 3
	bpy.context.view_layer.update()
	pose = corps.evaluated_get(bpy.context.evaluated_depsgraph_get())
	racine.location.z = -min((corps.matrix_world @ v.co).z for v in pose.data.vertices)
	bpy.context.view_layer.update()
	c.sortir("wagonnet_rouille", [corps], "mesures au repos du squelette", tuple(gestes.values()))


def _bois_et_acier(rgb):
	g = rgb @ np.array([0.299, 0.587, 0.114])
	bois = rgb[:, 0] > rgb[:, 2] + 0.08
	sortie = np.where(bois[:, None], g[:, None] * np.array([0.62, 0.46, 0.34]), g[:, None] * np.array([0.5, 0.48, 0.47]))
	return sortie


def _pierre_grise(rgb):
	g = rgb @ np.array([0.299, 0.587, 0.114])
	bois = rgb[:, 0] > rgb[:, 2] + 0.08
	return np.where(bois[:, None], g[:, None] * np.array([0.6, 0.46, 0.35]), (0.12 + g * 0.5)[:, None] * np.array([0.9, 0.97, 1.06]))


RAILS = {"rail_droit": "railroad-straight", "rail_abime": "railroad-damaged-straight", "rail_grand_virage": "railroad-corner-large",
	"rail_petit_virage": "railroad-corner-small", "rail_decale": "railroad-curve", "rail_cote": "railroad-straight-hill-complete",
	"rail_cote_abimee": "railroad-damaged-straight-hill-complete", "rail_virage_en_cote": "railroad-corner-large-ramp"}


def rails(source):
	fois = ECART_RAILS / 0.6
	for nom, fichier in RAILS.items():
		o = list(c.ouvrir(os.path.join(source, "kenney-trains/contenu/Models/GLB format", fichier + ".glb")).values())[0]
		c.peindre(o, c.couleurs_de_la_palette(o, "colormap", _bois_et_acier))
		c.habiller([o], "peint")
		o.name = "Rail"
		c.bouger(o, Matrix.Diagonal((fois, fois, fois, 1.0)) @ Matrix.Translation((0, 0, 1.0)))
		c.sortir(nom, [o], "part de zéro vers +Z")


CIMETIERE = {"gravats": ("debris", 2.6), "gravats_de_bois": ("debris-wood", 2.6), "rochers": ("rocks", 2.2), "rochers_hauts": ("rocks-tall", 2.2),
	"urne_ronde": ("urn-round", 2.2), "urne_carree": ("urn-square", 2.2), "autel": ("altar-stone", 2.2)}


def cimetiere(source):
	for nom, (fichier, fois) in CIMETIERE.items():
		tous = list(c.ouvrir(os.path.join(source, "kenney-cimetiere/contenu/Models/GLB format", fichier + ".glb")).values())
		o = c.reunir(tous, nom.replace("_", " ").title().replace(" ", ""))
		c.sans_doublon(o)
		c.peindre(o, c.couleurs_de_la_palette(o, "colormap", _pierre_grise))
		c.habiller([o], "peint")
		c.poser([o], fois)
		c.sortir(nom, [o])


# --- Les matières sans image à elles --------------------------------------------------------------

def communes(_source):
	"""« peint » : les couleurs sont dans les points, le grain vient de la roche déjà dans le dépôt."""
	peint = {"du_depot": {"relief": "res://assets/matieres/roche_relief.webp"}, "lignes": ["vertex_color_use_as_albedo = true", "roughness = 0.9",
		"metallic_specular = 0.25", "normal_scale = 0.7", "uv1_scale = Vector3(0.6, 0.6, 0.6)", "uv1_triplanar = true"]}
	braises = {"lignes": ["shading_mode = 0", "albedo_color = Color(1, 0.42, 0.1, 1)"], "couleur": [1.0, 0.42, 0.1]}
	for nom, fiche in (("peint", peint), ("braises", braises)):
		c.MATIERES[nom] = fiche
		c.ecrire_matiere(nom, fiche)


GROUPES = {"communes": communes, "crypte": crypte, "bougies": bougies, "colonne": colonne, "statue": statue, "arche": arche, "porte": porte, "pont": pont,
	"vasque": vasque, "braseros": braseros, "pierre": pierre, "os": os_, "mine": mine, "wagonnet": wagonnet, "rails": rails, "cimetiere": cimetiere}

if __name__ == "__main__":
	arguments = sys.argv[sys.argv.index("--") + 1:]
	c.SORTIE = os.path.abspath(arguments[1])
	os.makedirs(c.SORTIE, exist_ok=True)
	for groupe in arguments[2:] or GROUPES:
		GROUPES[groupe](os.path.abspath(arguments[0]))
	c.rendre_les_fiches(os.environ.get("FICHES", os.path.join(bpy.app.tempdir, "fiches.json")))
