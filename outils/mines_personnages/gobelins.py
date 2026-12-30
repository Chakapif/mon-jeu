"""Les trois gobelins : le coureur à la massue, le chamane et l'archer. Une seule image pour les trois."""

import re

import numpy as np

import corps
import glb
from commun import IMAGES, lire_image, sommet_du_crane, ranger, source, ecrire_image

PEAU = {"gobelin": {"pbrMetallicRoughness": {"baseColorTexture": "gobelin.webp", "metallicFactor": 0.0, "roughnessFactor": 0.75}, "doubleSided": False}}


def court(nom):
	return re.sub(r"_\d+$", "", nom)


def _fichier(nom, gestes):
	"""Les os et les gestes de l'un des deux frères : le même squelette, les mêmes places."""
	f = glb.Fichier(source(nom))
	liens, _ = f.peau(0)
	poids = set()
	mailles = list(f.mailles())
	for m in mailles:
		if m["peau"] is not None:
			poids |= {liens[k] for k in np.unique(m["a"]["JOINTS_0"][m["a"]["WEIGHTS_0"] > 0])}
	noms = {k: court(f.noms()[k]) for k in liens}
	porte = next(k for k in liens if noms[k] == "WeaponSlot")
	noms[porte] = "Arme"
	gardes = [k for k in liens if k in poids or k == porte]
	c, _, _ = corps.depuis_la_peau(f, np.eye(4), np.eye(4), gardes, {}, {g: (s, *f.bornes_du_geste(s)) for g, s in gestes.items()}, noms)
	morceaux = []
	repos = f.mondes()[0]
	for m in mailles:
		if f.j["materials"][m["matiere"]]["name"] != "Goblin":
			continue  # le carré de sol
		if m["peau"] is not None:
			x = corps.peau_du_morceau(f, m, c, np.eye(4), np.eye(4), noms, corps.vers_l_ancetre(f, liens, set(gardes)))
		else:
			x = corps.piece_rigide(m, c.repos[c.n("Arme")] @ np.linalg.inv(corps.rigide(repos[porte])) @ repos[m["noeud"]], c.n("Arme"))
		morceaux.append({**x, "maillage": "Corps", "matiere": "gobelin"})
	c.morceaux = morceaux
	return c


def _emprunter(c, autre, gestes):
	"""Les gestes d'un frère : les mêmes os, au même endroit."""
	assert np.abs(c.repos - autre.repos[[autre.n(o) for o in c.os]]).max() < 0.003
	for notre, sien in gestes.items():
		c.gestes[notre] = autre.gestes[sien][:, [autre.n(o) for o in c.os]].copy()


def les_deux_freres():
	a = _fichier("gobelin-simple-semezdar", {"Idle": "Idle1", "Walk": "Walk", "Run": "Run", "Attack": "Attack1", "Attack2": "Attack2",
		"HitRecieve": "Stagger1", "Death": "FallOver", "SeRelever": "GetUp", "Jump": "RunScared"})
	b = _fichier("gobelin-chamane-semezdar", {"Idle": "Idle", "Walk": "Walk", "Attack": "Cast1", "HitRecieve": "Stagger1", "Death": "FallOver",
		"SeRelever": "GetUp", "Jump": "Channel"})
	_emprunter(b, a, {"Run": "Run"})
	part = np.arange(len(a.gestes["Jump"])) / (len(a.gestes["Jump"]) - 1)
	a.deplacer("Jump", np.stack([part * 0, 0.16 * np.abs(np.sin(2 * np.pi * part)), part * 0], 1))  # il saute de joie
	for c in (a, b):
		for g in ("Idle", "Walk", "Run", "Jump"):
			c.sur_place(g, "Hip", garder=1.0)
			c.boucler(g, 3)
	debout = a.locales(a.gestes["Idle"][:1])[0]
	l = a.locales(a.gestes["HitRecieve"])
	for o in ("Hip", "LegUpper_L", "LegLower_L", "Foot_L", "LegUpper_R", "LegLower_R", "Foot_R"):
		l[:, a.n(o)] = debout[a.n(o)]  # l'auteur le bouscule en pleine course : ici, debout
	a.gestes["HitRecieve"] = a.globales(l)
	a.tourner_monde("Idle", "Arme", (1, 0, 0), 55)  # la massue le long de la jambe
	a.tourner_monde("Walk", "Arme", (1, 0, 0), 35)
	ecrire_image(lire_image("gobelin-simple-semezdar", 0)[..., :3], "gobelin", 95)
	for c, nom in ((a, "gobelin"), (b, "gobelin_chamane")):
		sommet_du_crane(c, "Head")
		ranger(c, nom, PEAU, ["gobelin.webp"], pieds=("Foot_L", "Foot_R"), armes=("Arme",))


# --- L'archer : des pièces rigides ----------------------------------------------------------

# Où prendre chaque couleur dans l'image commune : (à droite, en haut, en bas).
VERT, BRUN, SOMBRE, OS, ROUGE = (0.11, 0.30, 0.62), (0.33, 0.12, 0.80), (0.85, 0.02, 0.20), (0.64, 0.80, 0.95), (0.51, 0.06, 0.16)
COULEURS = {"01_-_Default": VERT, "07_-_Default": BRUN, "02_-_Default": SOMBRE, "08_-_Default": SOMBRE, "09_-_Default": OS, "03_-_Default": ROUGE}
OS_DE_L_ARCHER = {"Lower_body": "Hip", "Body": "Body", "Head": "Head", "Leg_Leg": "LegUpper_L", "Left_foot": "Foot_L", "Right_leg": "LegUpper_R",
	"Right_foot": "Foot_R", "Left_shoulder": "ArmUpper_L", "Left_arm": "ArmLower_L", "Left_hand": "Hand_L", "Right_shoulder": "ArmUpper_R",
	"Right_arm": "ArmLower_R", "Right_hand": "Hand_R", "Spear": "Arme"}


def pieces(nom, coupes, os_du, taille_m, crane):
	"""Un modèle en pièces rigides : un os par pièce qui bouge à sa façon. [coupes] : geste -> (début, fin)."""
	f = glb.Fichier(source(nom))
	enregistrement = next(iter(f.gestes))
	mailles = list(f.mailles())
	noms = [x.strip() for x in f.noms()]
	debut = f.mondes(enregistrement, [0.0])[0]
	pose = {i: debut[i] for i in range(len(noms))}
	points = {id(m): m["a"]["POSITION"] @ pose[m["noeud"]][:3, :3].T + pose[m["noeud"]][:3, 3] for m in mailles}
	bas = min(p[:, 1].min() for p in points.values())
	haut = max(p[:, 1].max() for m in mailles for p in [points[id(m)]] if crane in noms[m["noeud"]])
	milieu = pose[noms.index("Lower_body")][:3, 3]
	s = taille_m / (haut - bas)
	monde = glb.matrices(-s * np.array([milieu[0], bas, milieu[2]]), np.array([0, 0, 0, 1.0]), np.full(3, s))
	c = corps.Corps()
	temps = {g: corps.temps_de(*t) for g, t in coupes.items()}
	mondes = {g: f.mondes(enregistrement, t) for g, t in temps.items()}
	for g, t in temps.items():
		c.gestes[g] = np.zeros((len(t), 0, 4, 4))
	porteur = {}
	for i in f.ordre:
		p = f.parent.get(i)
		porteur[i] = i if noms[i] in os_du else porteur.get(p)
		if noms[i] in os_du:
			repos = corps.rigide(monde @ pose[i])
			repos[:3, :3] = np.eye(3)  # les os droits : plus simple à relire
			suit = np.linalg.inv(monde @ pose[i]) @ repos
			mere = porteur.get(p)
			c.ajouter_os(os_du[noms[i]], os_du[noms[mere]] if mere is not None else None, repos,
				{g: corps.rigide(monde @ mondes[g][:, i] @ suit) for g in temps})
	c.morceaux = [{**corps.piece_rigide(m, monde @ pose[m["noeud"]], c.n(os_du[noms[porteur[m["noeud"]]]])), "maillage": "Corps",
		"matiere": f.j["materials"][m["matiere"]]["name"]} for m in mailles]
	return c


def repeindre(c, couleurs, matiere):
	"""Chaque pièce prend sa couleur dans une image commune, plus sombre vers le bas."""
	haut = max(x["P"][:, 1].max() for x in c.morceaux)
	for x in c.morceaux:
		droite, a, b = couleurs[x["matiere"]]
		part = np.clip(x["P"][:, 1] / haut, 0, 1)
		x["UV"] = np.stack([np.full(len(part), droite), b + (a - b) * part], 1)
		x["matiere"] = matiere


def archer():
	c = pieces("gobelin-archer-yanez", {"Idle": (0.0, 1.0), "Walk": (4 / 3, 7 / 3), "Run": (4 / 3, 7 / 3), "Attack": (8 / 3, 10 / 3)},
		OS_DE_L_ARCHER, 1.45, "Head")
	repeindre(c, COULEURS, "gobelin")
	c.etirer("Idle", 49)
	for g in ("Idle", "Walk", "Run"):
		c.boucler(g, 6)
	sommet_du_crane(c, "Head", hauteur=1.45)
	courir(c)
	encaisser(c)
	tomber(c)
	sauter(c)
	ranger(c, "gobelin_archer", PEAU, ["gobelin.webp"], pieds=("Foot_L", "Foot_R"), armes=("Arme",))


def _geste(c, nom, images, depuis="Idle"):
	"""Une pose tenue, à faire bouger ensuite. Rend la part du temps passé, de 0 à 1."""
	c.gestes[nom] = np.repeat(c.gestes[depuis][:1], images, 0)
	return np.linspace(0, 1, images)


def courir(c):
	"""Sa marche, avec de plus grandes jambes et le buste en avant."""
	for os in ("LegUpper_L", "LegUpper_R"):
		c.amplifier("Run", os, 2.6)
	for os in ("ArmUpper_L", "ArmUpper_R"):
		c.amplifier("Run", os, 1.3)
	c.etirer("Run", 21)
	part = np.linspace(0, 1, 21)
	c.tourner_monde("Run", "Body", (1, 0, 0), 12)
	c.au_sol("Run", ("Arme",), colle=True)
	c.deplacer("Run", np.stack([part * 0, 0.05 * np.abs(np.sin(2 * np.pi * part)), part * 0], 1))
	c.boucles.add("Run")


def encaisser(c):
	"""Le buste part en arrière et revient."""
	part = _geste(c, "HitRecieve", 9)
	coup = np.sin(np.pi * np.sqrt(part))
	c.tourner_monde("HitRecieve", "Body", (1, 0, 0), -24 * coup)
	c.tourner_monde("HitRecieve", "Head", (1, 0, 0), -5 * coup)
	c.tourner_monde("HitRecieve", "ArmUpper_L", (0, 0, 1), 35 * coup)
	c.tourner_monde("HitRecieve", "ArmUpper_R", (0, 0, 1), -35 * coup)


def tomber(c):
	"""Raide, sur le dos, les bras qui battent l'air, et un petit rebond."""
	part = _geste(c, "Death", 25)
	chute = np.clip(part / 0.6, 0, 1) ** 2.2
	rebond = np.where(part > 0.6, np.sin(np.pi * np.clip((part - 0.6) / 0.22, 0, 1)), 0)
	c.tourner_monde("Death", "ArmUpper_L", (0, 0, 1), 75 * np.clip(part / 0.4, 0, 1))
	c.tourner_monde("Death", "ArmUpper_R", (0, 0, 1), -75 * np.clip(part / 0.4, 0, 1))
	c.tourner_monde("Death", "Head", (1, 0, 0), 18 * chute)
	c.tourner_monde("Death", "LegUpper_L", (1, 0, 0), -30 * np.sin(np.pi * np.clip(part / 0.7, 0, 1)) + 4 * chute)
	c.tourner_monde("Death", "LegUpper_R", (1, 0, 0), -18 * np.sin(np.pi * np.clip(part / 0.8, 0, 1)))
	c.tourner_monde("Death", c.os[0], (1, 0, 0), -90 * chute + 9 * rebond)
	c.au_sol("Death", ("Arme",), colle=True)


def sauter(c):
	"""La danse autour du héros tombé : un bond, l'arc en l'air."""
	part = _geste(c, "Jump", 16)
	bond = np.abs(np.sin(np.pi * part))
	c.tourner_monde("Jump", "ArmUpper_L", (1, 0, 0), -135 - 20 * bond)
	c.tourner_monde("Jump", "ArmUpper_R", (1, 0, 0), -135 - 20 * bond)
	for os, sens in (("LegUpper_L", 1), ("LegUpper_R", -1)):
		c.tourner_monde("Jump", os, (1, 0, 0), sens * 22 * bond)
	c.au_sol("Jump", ("Arme",), colle=True)
	c.deplacer("Jump", np.stack([part * 0, 0.28 * bond, part * 0], 1))
	c.boucles.add("Jump")
