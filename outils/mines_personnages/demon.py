"""Le démon des profondeurs : le corps d'un modèle, les ailes d'un autre, une épée et un fouet.

La peau est peinte ici, à nous : pierre noire craquelée, lave dans les fissures, yeux de braise."""

import json
import os

import numpy as np

import ailes
import corps
import glb
import maillage
import peinture
import trolls
from alleger import alleger
from commun import SORTIE, ecrire_image, lire_image, ranger, sommet_du_crane, source

NOM = "demon_des_profondeurs"
PEINDRE = not os.environ.get("MINES_SANS_PEINDRE")  # les images déjà là restent
HEROS_M = 2.27    # crâne du guerrier, mesuré dans le jeu
CRANE_M = 4.0 * HEROS_M
IMPACT_AVANT_S, IMPACT_S = 1.85, 1.3  # le coup, chez l'auteur et dans le jeu
SURGIT_S, DESSOUS_M = 3.6, 8.6
PENCHE = 14                           # degrés, deux fois, quand la lame s'abat
MARCHE_S = 2.8                        # ses pas font 3,5 m/s, l'allure que le jeu attend d'un corps (ennemi.gd)
ANCRE = (0.42, 7.35, -0.72)           # la racine de l'aile gauche, un peu sous la peau du dos
ENVERGURE_M = 0.0202                  # un mètre pour cinquante unités de l'auteur des ailes
EPEE, EPEE_VERS_LE_BAS = 3.5, 0.45    # sa taille ; à quel point la lame pique vers le sol
FOUET, HANCHE = 0.33, (1.6, 4.3, 0.05)
# (instant, (ouvre, leve, arriere, bombe)) : ouverte à 1, repliée à 0 ; le reste en degrés.
REPOS = (0.95, 2.0, 10.7, -3.0)
BATTEMENTS = {
	"Ecrase": [(0, REPOS), (0.3, (1.0, 24, 18, -12)), (0.43, (1.0, 28, 20, -14)), (0.51, (0.95, -22, -6, 24)), (0.7, (0.9, -12, 2, 14)), (1, REPOS)],
	"Touche": [(0, REPOS), (0.16, (0.55, -16, 30, 24)), (0.45, (0.7, 6, 20, 4)), (1, REPOS)],
	"Mort": [(0, REPOS), (0.1, (0.8, 22, 10, -8)), (0.32, (0.5, -10, 24, 18)), (0.7, (0.4, -14, 22, 16)), (0.8, (0.6, 6, 40, 0)), (0.95, (0.95, 0, 40, 0)), (1, (0.95, 0, 40, 0))],  # puis _ailes_par_terre
	"Rage": [(0, REPOS), (0.28, (0.35, -14, 34, 20)), (0.46, (1.0, 26, 4, -10)), (0.58, (1.0, 14, 4, 12)), (0.7, (1.0, 22, 4, -4)), (1, REPOS)],
	"Menace": [(0, REPOS), (0.3, (1.0, 18, -2, -6)), (0.5, (1.0, 8, -2, 12)), (0.7, (1.0, 18, -2, -6)), (1, REPOS)],
	"SautAvant": [(0, REPOS), (0.25, (1.0, 30, 10, -12)), (0.42, (1.0, -26, 6, 26)), (0.62, (1.0, 16, 8, -6)), (0.78, (0.85, -8, 16, 14)), (1, REPOS)],
	"SautArriere": [(0, REPOS), (0.25, (1.0, 26, 4, -12)), (0.45, (1.0, -24, -4, 24)), (0.7, (0.9, 6, 8, 2)), (1, REPOS)],
	"GrandSaut": [(0, REPOS), (0.22, (1.0, 34, 10, -14)), (0.4, (1.0, -30, 4, 28)), (0.6, (1.0, 24, 8, -8)), (0.8, (0.9, -14, 12, 18)), (1, REPOS)],
	"GrandSautArriere": [(0, REPOS), (0.22, (1.0, 30, 4, -14)), (0.42, (1.0, -28, -6, 26)), (0.68, (1.0, 14, 6, -4)), (1, REPOS)],
	"EsquiveGauche": [(0, REPOS), (0.3, (0.6, 20, 30, 4)), (0.6, (0.85, 2, 18, 12)), (1, REPOS)],
	"DemiTour": [(0, REPOS), (0.3, (0.5, -4, 36, 12)), (0.65, (0.6, 4, 30, 6)), (1, REPOS)],
	"Surgit": [(0, (0.0, -4, -10, 4)), (0.5, (0.0, -4, -10, 6)), (0.62, (0.9, 32, 30, -14)), (0.72, (0.95, -18, 28, 24)), (0.84, (0.9, 12, 32, -4)), (1, (0.68, -8, 34, 4))]}  # il marche aussitôt
GESTES = {"Repos": "Idle", "Marche": "Walk", "Ecrase": "Attack", "Touche": "Hit", "Mort": "Death", "Rage": "Angry", "Menace": "Intimidate",
	"SautAvant": "ForwardJump", "SautArriere": "BackwardJump", "GrandSaut": "Acting", "GrandSautArriere": "OtherBackwardJump",
	"EsquiveGauche": "StrafeLeft", "DemiTour": "Return"}
NOMS = {"Hips": "Bassin", "Spine": "Dos_1", "Spine1": "Dos_2", "Spine2": "Dos_3", "Neck": "Cou", "Head": "Tete", "LeftHand": "Main_G", "RightHand": "Main_D",
	"LeftFoot": "Pied_G", "RightFoot": "Pied_D", "LeftToe": "Orteils_G", "RightToe": "Orteils_D", "LeftForeArm": "AvantBras_G", "RightForeArm": "AvantBras_D",
	"LeftArm": "Bras_G", "RightArm": "Bras_D", "LeftShoulder": "Epaule_G", "RightShoulder": "Epaule_D", "LeftUpLeg": "Cuisse_G", "RightUpLeg": "Cuisse_D",
	"LeftLeg": "Jambe_G", "RightLeg": "Jambe_D"}


def corps_nu():
	"""Le corps de l'auteur, à sa taille, avec ses gestes."""
	f = glb.Fichier(source("dantalion"))
	liens, _ = f.peau(0)
	bruts = f.noms()
	poids = np.zeros(len(liens))
	for m in f.mailles():
		np.add.at(poids, m["a"]["JOINTS_0"].astype(int).ravel(), m["a"]["WEIGHTS_0"].ravel())
	gardes = [k for i, k in enumerate(liens) if poids[i] > 0.5]
	noms = {}
	for k in gardes:
		court = bruts[k].rsplit("_", 1)[0] if not bruts[k].endswith("_0") else bruts[k].rsplit("_", 2)[0] + "_b"
		noms[k] = NOMS.get(court, court.replace("Left", "G_").replace("Right", "D_"))
	c, _, _ = corps.depuis_la_peau(f, np.eye(4), np.eye(4), gardes, {}, {g: (s, *f.bornes_du_geste(s)) for g, s in GESTES.items()}, noms)
	remplace = corps.vers_l_ancetre(f, liens, set(gardes))
	for m in f.mailles():
		x = corps.peau_du_morceau(f, m, c, np.eye(4), np.eye(4), noms, remplace)
		c.morceaux.append({**x, "maillage": "Corps" if m["nom"].startswith("Body") else "Armure", "matiere": m["nom"].split("_")[0]})
	return f, c


def _visage(c):
	"""L'auteur le fait regarder ses pieds : on relève la tête, sauf quand il meurt."""
	for g in c.gestes:
		n = len(c.gestes[g])
		part = ailes.courbe(n, [(0, 1), (0.6, 1), (0.8, 0), (1, 0)]) if g == "Mort" else np.ones(n)
		cote = c.gestes[g][:, c.n("Dos_3"), :3, 0]  # sa gauche, où qu'il soit tourné
		for i, os_ in enumerate(("Cou", "Tete")):
			l = c.locales(c.gestes[g])
			k = c.n(os_)
			axe = np.einsum("tji,tj->ti", c.gestes[g][:, k, :3, :3], cote)
			q = np.concatenate([axe * np.sin(np.radians(-11 * part) / 2)[:, None], np.cos(np.radians(-11 * part) / 2)[:, None]], 1)
			l[:, k] = l[:, k] @ glb.matrices(np.zeros((n, 3)), q, np.ones((n, 3)))
			c.gestes[g] = c.globales(l)


def _poing_ferme(c, cote, d_apres, image):
	"""Les doigts restent serrés sur la poignée, dans tous les gestes."""
	doigts = [c.n(o) for o in c.os if o.startswith(cote + "_Hand")]
	serre = c.locales(c.gestes[d_apres][image:image + 1])[0]
	for g in c.gestes:
		l = c.locales(c.gestes[g])
		l[:, doigts] = serre[doigts]
		c.gestes[g] = c.globales(l)
	l = c.locales(c.repos[None])
	l[:, doigts] = serre[doigts]
	return c.globales(l)[0]


def _epee(c, serre):
	"""Dans la main droite, la lame du côté de l'index."""
	main = c.n("Main_D")
	ou = lambda o: serre[c.n(o), :3, 3]
	milieu = (ou("D_HandIndex2") + ou("D_HandPinky2") + ou("D_HandThumb2") + ou("D_HandIndex1") + ou("D_HandPinky1")) / 5
	lame = ou("D_HandIndex1") - ou("D_HandPinky1")
	bras = (ou("D_HandIndex1") + ou("D_HandPinky1")) / 2 - ou("Main_D")
	bras /= np.linalg.norm(bras)
	lame = lame / np.linalg.norm(lame) + EPEE_VERS_LE_BAS * bras
	lame /= np.linalg.norm(lame)
	bras -= bras @ lame * lame
	bras /= np.linalg.norm(bras)
	f = glb.Fichier(source("epee-infernale-convertie"))
	m = next(f.mailles())
	place = np.eye(4)
	place[:3, :3] = np.stack([bras, np.cross(lame, bras), lame], 1) * EPEE
	place[:3, 3] = milieu - place[:3, :3] @ [-0.03, 0, -0.27]
	repos = np.eye(4)
	repos[:3, 3] = milieu
	k = c.ajouter_os("Epee", "Main_D", serre[main] @ np.linalg.inv(c.repos[main]) @ repos)
	c.repos[k] = c.repos[main] @ np.linalg.inv(serre[main]) @ repos
	for g in c.gestes:
		c.gestes[g][:, k] = c.gestes[g][:, main] @ np.linalg.inv(c.repos[main]) @ c.repos[k]
	vers = c.repos[main] @ np.linalg.inv(serre[main]) @ place
	x = corps.piece_rigide(m, vers @ f.mondes()[0][m["noeud"]], k)
	c.morceaux.append({**x, "maillage": "Lame", "matiere": "epee"})
	return maillage.reduire(np.repeat(np.repeat(lire_image(f, 0), 2, 0), 2, 1), 1)


def _fouet(c):
	"""Enroulé à sa hanche gauche, le manche passé dans la ceinture."""
	f = glb.Fichier(source("fouet-austinhicks"))
	mondes = f.mondes()[0]
	place = np.eye(4)
	place[:3, :3] = np.array([[0, 1, 0], [0, 0, -1], [-1, 0, 0]], float) * FOUET
	place[:3, 3] = np.array(HANCHE) - place[:3, :3] @ [2.4, 0.1, 0.9]
	k = c.ajouter_os("Fouet", "Bassin", _ici(HANCHE))
	pieces = []
	for m in f.mailles():
		pieces.append({**corps.piece_rigide(m, place @ mondes[m["noeud"]], k), "maillage": "Laniere", "matiere": "fouet"})
	for x in pieces:
		x["UV"] = np.zeros_like(x["UV"])
	c.morceaux += alleger(corps.reunir(pieces), 1500)


def _ici(p):
	m = np.eye(4)
	m[:3, 3] = p
	return m


def _surgir(c):
	"""Il monte de sous le sol, accroupi, puis se redresse d'un coup et ouvre tout."""
	bas = c.gestes["Rage"][:, c.n("Bassin"), 1, 3]
	creux = int(bas.argmin())
	apres = c.gestes["Rage"][creux:]
	n = int(round(SURGIT_S * corps.IPS)) + 1
	monte, tient = int(n * 0.5), 6
	debout = n - monte
	choix = np.linspace(0, len(apres) - 1, debout)
	i = np.minimum(choix.astype(int), len(apres) - 2)
	fin = c.entre(apres[i], apres[i + 1], choix - i)
	part = peinture.marche(0.72, 1.0, np.linspace(0, 1, debout))
	fin = c.entre(fin, np.repeat(c.gestes["Repos"][:1], debout, 0), part)
	debut = np.repeat(apres[:1], monte, 0)
	x = np.linspace(0, 1, monte)
	debut[:, :, 1, 3] -= (DESSOUS_M * (1 - peinture.marche(0.0, 1.0, x)))[:, None]
	c.gestes["Surgit"] = np.concatenate([debut, fin])
	c.tourner_monde("Surgit", "Dos_1", (0, 1, 0), np.concatenate([14 * np.sin(x * np.pi * 3) * (1 - x), np.zeros(debout)]))


def _battements(c):
	"""(ouvre, leve, arriere, bombe) pour chaque geste, une valeur par image. Les boucles se referment."""
	sortie = {}
	for g, poses in c.gestes.items():
		n = len(poses)
		tour = np.linspace(0, 2 * np.pi, n)
		if g == "Repos":
			sortie[g] = (0.95 + 0.05 * np.sin(tour), 2 + 6 * np.sin(tour), 9 - 3 * np.sin(tour - 0.6), 5 + 9 * np.sin(tour - 1.1))
		elif g == "Marche":
			sortie[g] = (0.68 + 0.05 * np.sin(2 * tour), -8 + 4 * np.sin(2 * tour), np.full(n, 34.0), 9 + 6 * np.sin(2 * tour - 1.0))
		else:
			cles = BATTEMENTS[g]
			sortie[g] = tuple(ailes.courbe(n, [(t, v[k]) for t, v in cles]) for k in range(4))
	return sortie


def _recaler(c, geste, avant_s, impact_s):
	"""L'impact, à [avant_s] chez l'auteur, tombe à [impact_s]. La suite garde son allure."""
	k = int(round(avant_s * corps.IPS))
	suite = c.gestes[geste][k + 1:]
	c.gestes[geste] = c.gestes[geste][:k + 1]
	c.etirer(geste, int(round(impact_s * corps.IPS)) + 1)
	c.gestes[geste] = np.concatenate([c.gestes[geste], suite])


def _se_pencher(c):
	"""L'auteur frappait du poing, à hauteur de colosse. Le buste s'abat pour atteindre un héros."""
	t = np.arange(len(c.gestes["Ecrase"])) / corps.IPS
	part = peinture.marche(1.12, 1.3, t) * (1 - peinture.marche(1.6, 2.15, t))
	for os_ in ("Dos_1", "Dos_2"):
		c.tourner_monde("Ecrase", os_, (1, 0, 0), PENCHE * part)


def _abattre_la_lame(c):
	"""De tout en haut jusqu'au sol, droit devant lui : la lame couvre le rond que le jeu dessine."""
	k, m = c.n("Epee"), c.gestes["Ecrase"]
	x = c.morceaux_du("Lame")[0]
	p = (x["P"] - c.repos[k][:3, 3]) @ c.repos[k][:3, :3]
	siennes = m[:, k, :3, :3] @ (p[np.linalg.norm(p, axis=1).argmax()] / np.linalg.norm(p, axis=1).max())
	unit = lambda v: v / np.linalg.norm(v, axis=-1, keepdims=True)
	haute, basse = unit(np.array([-0.05, 0.93, 0.35])), unit(np.array([-0.2, -0.62, 0.8]))
	for i in range(len(m)):
		t = i / corps.IPS
		if t < 1.17:
			voulue = _entre_deux(siennes[i], haute, peinture.marche(0.95, 1.17, t))
		elif t < 1.62:
			voulue = _entre_deux(haute, basse, np.clip((t - 1.17) / 0.13, 0, 1) ** 1.4)
		else:
			voulue = _entre_deux(basse, siennes[i], peinture.marche(1.62, 2.2, t))
		m[i, k, :3, :3] = _amener(siennes[i], voulue) @ m[i, k, :3, :3]


def _entre_deux(a, b, part):
	angle = np.arccos(np.clip(a @ b, -1, 1))
	return a if angle < 1e-4 else (np.sin((1 - part) * angle) * a + np.sin(part * angle) * b) / np.sin(angle)


def _amener(a, b):
	"""La plus petite rotation de la direction [a] à la direction [b]."""
	axe = np.cross(a, b)
	long_ = np.linalg.norm(axe)
	return np.eye(3) if long_ < 1e-6 else glb.rot4(axe / long_, np.degrees(np.arctan2(long_, a @ b)))[:3, :3]


def _chaleur(p):
	"""Le feu monte de la poitrine, des avant-bras, du dos et des cornes ; les jambes sont plus froides."""
	x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
	poitrine = np.exp(-((x / 1.1) ** 2 + ((y - 7.2) / 1.3) ** 2)) * np.where(z > 0, 0.42, 0.16)
	bras = peinture.marche(1.7, 2.3, x) * 0.14 - peinture.marche(2.4, 2.8, x) * 0.3
	cornes = peinture.marche(0.45, 0.62, x) * (y > 8.4) * 0.45
	bout = peinture.marche(9.05, 9.5, y) * (x > 0.45)
	return poitrine + bras + cornes - 0.6 * bout - 0.12 * peinture.marche(4.5, 2.5, y)


def demon():
	f, c = corps_nu()
	_visage(c)
	fait = {g: c.sur_place(g, "Bassin") for g in ("SautAvant", "SautArriere", "GrandSaut", "GrandSautArriere", "EsquiveGauche")}
	print("  avancées retirées, en unités de l'auteur :", {g: round(x[0], 2) for g, x in fait.items()})
	peau_du_crane = [x for x in c.morceaux if x["maillage"] == "Corps"]
	pose = c.poser(c.gestes["Repos"], peau_du_crane)
	x = peau_du_crane[0]
	haut = (x["J"][:, 0] == c.n("Tete")) & (np.abs(x["P"][:, 0]) < 0.2)
	k = CRANE_M / float((pose[:, haut, 1].max(1) - pose[..., 1].min(1)).mean())
	print("  agrandi", round(k, 4))
	trolls.grandir(c, k)
	sommet_du_crane(c, "Tete", hauteur=float(x["P"][haut][:, 1].max()))
	_recaler(c, "Ecrase", IMPACT_AVANT_S, IMPACT_S)
	for g, images in (("Repos", 3), ("Marche", 3)):
		c.boucler(g, images)
	_se_pencher(c)
	c.etirer("Marche", int(round(MARCHE_S * corps.IPS)) + 1)
	_surgir(c)
	serre = _poing_ferme(c, "D", "GrandSaut", 37)
	images = _peindre(c, k)
	images["epee"] = _epee(c, serre)
	_abattre_la_lame(c)
	_fouet(c)
	aile = ailes.Aile(np.array(ANCRE), ENVERGURE_M, glb.rot4((0, 1, 0), 4)[:3, :3])
	battements = _battements(c)
	les_os = aile.poser_sur(c, "Dos_3", battements, "Ailes", "ailes")
	images["ailes"], images["ailes_relief"], images["ailes_etat"] = aile.peindre(1024) if PEINDRE else (None,) * 3
	nom_de = lambda n: NOM + ("" if n == "peau" else "_" + n)
	fichiers = {n: ecrire_image(p, nom_de(n), 86) if PEINDRE else nom_de(n) + ".webp" for n, p in images.items()}
	texture = lambda n, **reste: {"pbrMetallicRoughness": {"baseColorTexture": fichiers[n], "metallicRoughnessTexture": fichiers[n + "_etat" if n != "peau" else "etat"],
		"metallicFactor": 1.0 if n == "armure" else 0.0, "roughnessFactor": 1.0}, "normalTexture": fichiers[n + "_relief" if n != "peau" else "relief"], **reste}
	matieres = {
		"peau": texture("peau", emissiveTexture=fichiers["lave"], emissiveFactor=[1, 1, 1], extensions={"KHR_materials_emissive_strength": {"emissiveStrength": 2.4}}),
		"armure": texture("armure"), "ailes": texture("ailes", doubleSided=True),
		"epee": {"pbrMetallicRoughness": {"baseColorTexture": fichiers["epee"], "metallicFactor": 0.35, "roughnessFactor": 0.42}, "doubleSided": True},
		"fouet": {"pbrMetallicRoughness": {"baseColorFactor": [0.055, 0.012, 0.007, 1], "metallicFactor": 0.0, "roughnessFactor": 0.55}}}
	for x in c.morceaux:
		if x["maillage"] == "Armure":
			x["matiere"] = "armure"
	porte = ("Epee", "Fouet", *les_os)
	for g in c.gestes:
		if g != "Surgit":
			c.au_sol(g, porte)
	_lame_hors_du_sol(c)
	_ailes_par_terre(c)
	ranger(c, NOM, matieres, list(fichiers.values()), pieds=("Pied_G", "Pied_D"), armes=porte, libres=("Surgit",))
	_mesurer(c, les_os)
	return c


def _lame_hors_du_sol(c):
	"""La pointe ne s'enfonce pas : la lame tourne dans le poing, juste assez, et en douceur."""
	k = c.n("Epee")
	x = c.morceaux_du("Lame")[0]
	p = (x["P"] - c.repos[k][:3, 3]) @ c.repos[k][:3, :3]
	lame = p[np.linalg.norm(p, axis=1).argmax()]
	for g, m in c.gestes.items():
		if g == "Surgit":
			continue
		r, ou = m[:, k, :3, :3], m[:, k, :3, 3]
		vers = np.einsum("tij,j->ti", r, lame)
		axe = np.cross(vers, [0, 1.0, 0])
		axe /= np.maximum(np.linalg.norm(axe, axis=1, keepdims=True), 1e-6)
		dans = np.einsum("tij,vj->tvi", r, p)

		def bas(angles):
			a = np.radians(angles)[:, None]
			le_long = np.einsum("tvi,ti->tv", dans, axe)
			tourne = dans[..., 1] * np.cos(a) + np.cross(axe[:, None], dans)[..., 1] * np.sin(a) + axe[:, None, 1] * le_long * (1 - np.cos(a))
			return ou[:, 1] + tourne.min(1)

		peu, trop = np.zeros(len(m)), np.where(bas(np.zeros(len(m))) < 0.05, 100.0, 0.0)
		for _ in range(9):
			milieu = (peu + trop) / 2
			reste = bas(milieu) < 0.05
			peu, trop = np.where(reste, milieu, peu), np.where(reste, trop, milieu)
		large = np.array([trop[max(i - 3, 0):i + 4].max() for i in range(len(trop))])
		doux = np.maximum(np.convolve(np.pad(large, 3, "edge"), np.array([1, 2, 3, 4, 3, 2, 1]) / 16, "valid"), trop)
		if trop.max() > 0:
			print("    la lame tourne dans le poing, %s : %.0f degrés au plus" % (g, doux.max()))
			for i in range(len(m)):
				m[i, k, :3, :3] = glb.rot4(axe[i], doux[i])[:3, :3] @ r[i]


def _ailes_par_terre(c):
	"""Mort, il s'écroule de travers. Chaque aile finit étalée sur le sol, de son côté : elle ne s'enfonce pas,
	et ne cache ni le héros ni le corps à fouiller."""
	m = c.gestes["Mort"]
	unit = lambda v: v / np.linalg.norm(v)
	tete = m[-1, c.n("Dos_3"), :3, 3] - m[-1, c.n("Bassin"), :3, 3]
	tete = unit(tete * (1, 0, 1))
	part = peinture.marche(0.8, 0.97, np.arange(len(m)) / (len(m) - 1))  # un instant après lui
	for x, cote, sens in zip(c.morceaux_du("Ailes"), "GD", (1, -1)):
		racine = c.n("Aile_" + cote)
		les_siens = np.unique(x["J"])
		ici = c.poser(m[-1:], [x])[0] - m[-1, racine, :3, 3]
		haut = m[-1, racine, 1, 3]
		pointe = unit(ici[np.linalg.norm(ici, axis=1).argmax()])
		traine = ici.mean(0)
		traine = unit(traine - pointe * (traine @ pointe))
		avant = np.stack([pointe, traine, np.cross(pointe, traine)], 1)
		cote_ = sens * np.cross([0, 1.0, 0], tete)
		pointe = unit(cote_ - 0.35 * tete)
		traine = unit(-tete - pointe * (-tete @ pointe))
		a_plat = np.stack([pointe, traine, np.cross(pointe, traine)], 1) @ avant.T
		meilleur = (np.inf, None)
		for penche in range(-50, 51, 2):  # la pointe vers le sol
			une = glb.rot4(traine, penche)[:3, :3] @ a_plat
			for roule in range(-50, 51, 2):  # puis le bord de la toile
				tourne = glb.rot4(pointe, roule)[:3, :3] @ une
				y = haut + ici @ tourne[1]
				if y.min() > 0.03 and y.mean() < meilleur[0]:
					meilleur = (y.mean(), tourne)
		print("    aile %s par terre : %.2f m au-dessus du sol en moyenne" % (cote, meilleur[0]))
		voulue = meilleur[1] @ m[-1, racine, :3, :3]
		for i in np.flatnonzero(part > 0):
			depart = m[i, racine].copy()
			ecart = voulue @ depart[:3, :3].T
			angle = np.arccos(np.clip((np.trace(ecart) - 1) / 2, -1, 1))
			if angle < 1e-4:
				continue
			axe = np.array([ecart[2, 1] - ecart[1, 2], ecart[0, 2] - ecart[2, 0], ecart[1, 0] - ecart[0, 1]]) / (2 * np.sin(angle))
			autour = np.eye(4)
			autour[:3, :3] = glb.rot4(axe, np.degrees(angle) * part[i])[:3, :3]
			autour[:3, 3] = depart[:3, 3] - autour[:3, :3] @ depart[:3, 3]
			m[i, les_siens] = autour @ m[i, les_siens]
		_au_dessus_du_sol(c, m, x, racine, les_siens)
		y = c.poser(m, [x])[..., 1].min(1)
		print("      au plus bas : %.2f m, à l'image %d sur %d" % (y.min(), y.argmin(), len(y)))


def _au_dessus_du_sol(c, m, x, racine, les_siens):
	"""En chemin, l'aile se relève autour de sa racine juste ce qu'il faut pour ne pas passer sous le sol."""
	ici = c.poser(m, [x]) - m[:, None, racine, :3, 3]
	angles, axes = np.zeros(len(m)), np.zeros((len(m), 3))
	for i in range(len(m)):
		vers = ici[i, np.linalg.norm(ici[i], axis=1).argmax()] * (1, 0, 1)
		axes[i] = np.cross(vers, [0, 1.0, 0]) / np.linalg.norm(vers)
		while m[i, racine, 1, 3] + (ici[i] @ glb.rot4(axes[i], angles[i])[1, :3]).min() < 0.02 and angles[i] < 150:
			angles[i] += 1.5
	large = np.array([angles[max(i - 3, 0):i + 4].max() for i in range(len(m))])
	doux = np.maximum(np.convolve(np.pad(large, 3, "edge"), np.array([1, 2, 3, 4, 3, 2, 1]) / 16, "valid"), angles)
	doux[-1] = angles[-1]
	for i in np.flatnonzero(doux > 0):
		autour = glb.rot4(axes[i], doux[i])
		autour[:3, 3] = m[i, racine, :3, 3] - autour[:3, :3] @ m[i, racine, :3, 3]
		m[i, les_siens] = autour @ m[i, les_siens]
	print("      relevée de %.0f degrés au plus" % doux.max())


def _peindre(c, k):
	relief = lire_image("dantalion", 0)
	peau = [x for x in c.morceaux if x["maillage"] == "Corps"]
	armure = [x for x in c.morceaux if x["maillage"] == "Armure"]
	noms = [x["matiere"] for x in armure]
	print("  armure :", noms, [len(x["F"]) for x in armure])
	avant = maillage.remballer(peau, 0.004, a_part=True)
	toile = peinture.Toile(peau, 1024, avant)
	print("  peau : %.0f %% de l'image, %.1f pixels par mètre" % (100 * toile.vu.mean(), 0.5 / toile.m_par_pixel))
	yeux = []
	for cote in (-1, 1):
		centre = np.array([cote * 0.19, 9.665, 0.50]) * k
		long_, haut_ = np.array([cote * 0.78, 0.34, -0.52]), np.array([-cote * 0.1, 0.9, 0.42])
		yeux.append((centre, long_ / np.linalg.norm(long_), haut_ / np.linalg.norm(haut_), 0.115 * k, 0.05 * k))
	i = dict.fromkeys(("peau", "relief", "etat", "lave", "armure", "armure_relief", "armure_etat"))
	if PEINDRE:
		i["peau"], i["relief"], i["etat"], i["lave"] = peinture.peau_de_lave(toile, relief, _chaleur, yeux)
		_points_de_flamme(c, i["lave"])
	for x in peau:
		x["matiere"] = "peau"
	avant = maillage.remballer(armure, 0.004, a_part=True)
	toile = peinture.Toile(armure, 1024, avant)
	print("  armure : %.0f %% de l'image, %.1f pixels par mètre" % (100 * toile.vu.mean(), 0.5 / toile.m_par_pixel))
	if PEINDRE:
		i["armure"], i["armure_relief"], i["armure_etat"] = peinture.fer_noir(toile, relief, [noms.index("Torso")], [noms.index("Belt"), noms.index("Torso")])
	return i


def _points_de_flamme(c, lave, nombre=72):
	"""Où le jeu plante ses flammes : les endroits les plus chauds, de plus en plus serrés, le dos d'abord.
	Même format que assets/creatures/infernal_lave/flammes.json."""
	x = corps.reunir(c.morceaux_du("Corps"))[0]
	coins = x["P"][x["F"]]
	aires = np.linalg.norm(np.cross(coins[:, 1] - coins[:, 0], coins[:, 2] - coins[:, 0]), axis=1)
	hasard = np.random.default_rng(5)
	f = x["F"][hasard.choice(len(aires), 16000, p=aires / aires.sum())]
	part = hasard.dirichlet([1, 1, 1], len(f))
	p, n, uv = (np.einsum("nk,nkj->nj", part, x[quoi][f]) for quoi in ("P", "N", "UV"))
	n /= np.linalg.norm(n, axis=1, keepdims=True)
	chaud = np.clip((maillage.lire_a(lave, uv).max(1) - 0.3) / 0.6, 0, 1)
	masse = np.array([chaud[np.linalg.norm(p - q, axis=1) < 0.25].mean() for q in p])
	os_ = x["J"][f[:, 0], 0]
	fort = {"Dos_3": 1.7, "Dos_2": 1.5, "Dos_1": 1.3, "Tete": 1.1}
	note = np.sqrt(masse * (0.55 + 0.45 * np.clip(n[:, 1] + 0.4, 0, 1))) * (chaud > 0.2) * (p[:, 1] > 0.5) * np.array([fort.get(c.os[k], 1.0) for k in os_])
	# Rien qui monte devant son visage : ses cornes, ses yeux et sa barbe se voient.
	note[(p[:, 1] > 5.6) & (p[:, 2] > -0.3) & (abs(p[:, 0]) < 1.7)] = 0.0
	choisis = []
	for jusqu_a, ecart in ((6, 1.9), (24, 0.9), (48, 0.58), (nombre, 0.4), (nombre, 0.25)):
		libre = note > 0.12
		for i in choisis:
			libre &= np.linalg.norm(p - p[i], axis=1) > ecart
		for i in np.argsort(-note):
			if len(choisis) >= jusqu_a:
				break
			if libre[i]:
				choisis.append(i)
				libre &= np.linalg.norm(p - p[i], axis=1) > ecart
	fiche = []
	for i in choisis:
		m = np.linalg.inv(c.repos[os_[i]])
		fiche.append({"os": c.os[os_[i]], "place": (m[:3, :3] @ p[i] + m[:3, 3]).round(4).tolist(), "sens": (m[:3, :3] @ n[i]).round(3).tolist(),
			"taille": round(float(np.clip(note[i] / note[choisis].max(), 0.22, 1)), 2)})
	with open(os.path.join(SORTIE, NOM + "_flammes.json"), "w") as sortie:
		json.dump(fiche, sortie, separators=(",", ":"))
	print("  flammes :", len(fiche), {o: sum(x["os"] == o for x in fiche) for o in sorted({x["os"] for x in fiche})})


def _mesurer(c, les_os):
	"""Ce qu'il faut de place, geste par geste."""
	n_ailes, epee = c.morceaux_du("Ailes"), c.morceaux_du("Lame")
	for g, poses in c.gestes.items():
		a, e, t = c.poser(poses, n_ailes), c.poser(poses, epee), c.poser(poses, c.morceaux_du("Corps"))
		print("    %-17s ailes : %5.1f m de large, de %4.1f à %4.1f m, derrière %5.1f | bout de l'épée au plus bas %5.2f m, devant %4.1f m | corps haut %.1f m" % (g,
			np.ptp(a[..., 0], axis=1).max(), a[..., 1].min(), a[..., 1].max(), a[..., 2].min(), e[..., 1].min(), e[..., 2].max(), t[..., 1].max()))
		tour = poses[-1, c.n("Bassin"), :3, :3] @ poses[0, c.n("Bassin"), :3, :3].T
		if tour[2, 2] < 0.8:
			print("      finit tourné de %.0f degrés" % np.degrees(np.arctan2(tour[0, 2], tour[2, 2])))
	tout = c.poser(c.repos[None])[0]
	print("  boîte au repos des os : haut", tout.max(0).round(3), "bas", tout.min(0).round(3))
