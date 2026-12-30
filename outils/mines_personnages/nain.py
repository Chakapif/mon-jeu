"""Le roi nain : des pièces rigides, un seul enregistrement à découper. Il parle, et il fait le mort."""

import numpy as np

from commun import ecrire_image, lire_image, ranger, sommet_du_crane
from gobelins import pieces, tomber

OS = {"Lower_body": "Hip", "Body": "Body", "Head": "Head", "Beard": "Barbe", "Leg_Leg": "LegUpper_L", "Left_foot": "Foot_L", "Right_leg": "LegUpper_R",
	"Right_foot": "Foot_R", "Left_shoulder": "ArmUpper_L", "Left_arm": "ArmLower_L", "Sphere004": "Hand_L", "Shield": "Bouclier",
	"Right_shoulder": "ArmUpper_R", "Right_arm": "ArmLower_R", "Right_hand": "Hand_R", "Axe": "Arme"}
MATIERE = {"roi_nain": {"pbrMetallicRoughness": {"baseColorTexture": "roi_nain.webp", "metallicFactor": 0.15, "roughnessFactor": 0.6}, "doubleSided": False}}


def roi_nain(taille_m=1.5):
	c = pieces("nain-roi-yanez", {"Idle": (0.0, 1.0), "Walk": (4 / 3, 7 / 3), "Attack": (8 / 3, 10 / 3)}, OS, taille_m, "Head")
	_couleurs(c)
	c.etirer("Idle", 73)
	c.boucler("Idle", 8)
	c.boucler("Walk", 6)
	_parler(c)
	tomber(c)  # quand les gobelins entrent (scripts/mines/manches.gd)
	sommet_du_crane(c, "Head", hauteur=taille_m)
	ranger(c, "roi_nain", MATIERE, ["roi_nain.webp"], pieds=("Foot_L", "Foot_R"), armes=("Arme", "Bouclier"))


def _couleurs(c):
	"""Une bande par couleur de l'auteur, plus sombre vers le bas du corps."""
	import glb
	from commun import source
	f = glb.Fichier(source("nain-roi-yanez"))
	noms = [m["name"] for m in f.j["materials"]]
	bandes = [np.median(lire_image(f, f.j["textures"][m["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"])[..., :3].reshape(-1, 3), axis=0) for m in f.j["materials"]]
	image = np.zeros((64, 64, 3), np.float32)
	for k, rgb in enumerate(bandes):
		image[:, k * 8:(k + 1) * 8] = np.maximum(rgb, 0.03) * np.linspace(1.0, 0.55, 64)[:, None, None]
	ecrire_image(image, "roi_nain", 100)
	haut = max(x["P"][:, 1].max() for x in c.morceaux)
	for x in c.morceaux:
		part = np.clip(x["P"][:, 1] / haut, 0, 1)
		x["UV"] = np.stack([np.full(len(part), (noms.index(x["matiere"]) * 8 + 4) / 64), 0.06 + 0.88 * (1 - part)], 1)
		x["matiere"] = "roi_nain"


def _parler(c):
	"""La barbe remue, la tête acquiesce, le marteau appuie ses mots."""
	n = 73
	c.gestes["Parler"] = np.repeat(c.gestes["Idle"][:1], n, 0)
	t = np.linspace(0, 2 * np.pi, n)
	mots = np.sin(9 * t) * (0.55 + 0.45 * np.sin(2 * t))
	c.tourner_monde("Parler", "Body", (0, 1, 0), 6 * np.sin(t))
	c.tourner_monde("Parler", "Body", (1, 0, 0), 3 - 3 * np.cos(2 * t))
	c.tourner_monde("Parler", "Head", (1, 0, 0), 4 * np.sin(2 * t) + 2.0 * mots)
	c.tourner_monde("Parler", "Head", (0, 1, 0), 7 * np.sin(t + 0.6) - 7 * np.sin(0.6))
	c.tourner_monde("Parler", "Barbe", (1, 0, 0), -5 * np.abs(mots))
	appuie = np.clip(np.sin(2 * t), 0, 1) ** 2
	c.tourner_monde("Parler", "ArmUpper_R", (1, 0, 0), -28 * appuie)
	c.tourner_monde("Parler", "ArmUpper_L", (0, 0, 1), 14 * np.clip(-np.sin(2 * t), 0, 1) ** 2)
	c.boucles.add("Parler")
