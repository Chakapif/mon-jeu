"""matiere.py : le bronze verdi de Talos. Part des images recuites (alleger.py) et rend celles du jeu.

    python3 outils/talos/matiere.py <dossier d'alleger.py> <dossier de sortie>

L'original est en laiton neuf et en acier sombre. Ici : le laiton tire vers le bronze, le vert-de-gris prend
les creux, les dessus et de longues coulures, où le métal devient mat. L'œil garde sa couleur et éclaire
(lueur.webp). Les couleurs sont celles de « corps » dans scripts/bdd/data/mondes/labyrinthe/talos.json.
Le coin gardé libre par alleger.py reçoit le métal sombre des articulations.
Écrit couleur.webp et relief.webp (4096), orm.webp (ombre, rugosité, métal) et lueur.webp (2048), sans perte : le .glb les compresse.
"""
import json
import os
import struct
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ICI = os.path.dirname(os.path.abspath(__file__))
REGLAGES = os.path.join(ICI, "..", "..", "scripts", "bdd", "data", "mondes", "labyrinthe", "talos.json")
PART_DEPLIEE = 0.97
## L'œil : son milieu (x, hauteur, devant) en mètres, et son rayon.
OEIL = (0.0, 9.47, 2.1)
OEIL_RAYON_M = 0.8
## Le métal des articulations : couleur (0 à 1), rugosité, métal.
SOMBRE = ((0.17, 0.135, 0.10), 0.5, 1.0)
## Combien le laiton d'origine devient bronze (0 : pas du tout), et combien il s'assombrit.
VERS_LE_BRONZE = 0.72
SOMBRE_BRONZE = 0.80
## Le vert-de-gris des données est celui d'un bronze à peine verdi : sur la croûte, il est plus clair et mat.
CROUTE_CLAIRE = 1.55


def lire_glb(fichier):
	"""Rend (positions, normales, uv, triangles) du premier maillage, dans le repère du fichier (Y vers le haut, +Z devant)."""
	with open(fichier, "rb") as f:
		donnees = f.read()
	taille = struct.unpack("<I", donnees[12:16])[0]
	j = json.loads(donnees[20:20 + taille])
	binaire = donnees[20 + taille + 8:]

	def tableau(numero):
		a = j["accessors"][numero]
		vue = j["bufferViews"][a["bufferView"]]
		genre = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
		combien = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
		debut = vue.get("byteOffset", 0) + a.get("byteOffset", 0)
		pas = vue.get("byteStride", 0)
		if pas and pas != np.dtype(genre).itemsize * combien:
			brut = np.frombuffer(binaire, "u1", pas * a["count"], debut).reshape(a["count"], pas)[:, :np.dtype(genre).itemsize * combien]
			return np.ascontiguousarray(brut).view(genre).reshape(a["count"], combien)
		return np.frombuffer(binaire, genre, a["count"] * combien, debut).reshape(a["count"], combien)

	P, N, U, T = [], [], [], []
	decalage = 0
	for primitive in j["meshes"][0]["primitives"]:
		p = tableau(primitive["attributes"]["POSITION"])
		P.append(p)
		N.append(tableau(primitive["attributes"]["NORMAL"]))
		U.append(tableau(primitive["attributes"]["TEXCOORD_0"]))
		T.append(tableau(primitive["indices"]).reshape(-1, 3).astype("i8") + decalage)
		decalage += len(p)
	return np.concatenate(P).astype("f8"), np.concatenate(N).astype("f8"), np.concatenate(U).astype("f8"), np.concatenate(T)


def cartes(fichier, cote):
	"""Pour chaque point de l'image : où il est sur Talos, sa normale, et s'il est couvert par le dépliage."""
	P, N, U, T = lire_glb(fichier)
	ou = np.zeros((cote, cote, 3))
	normale = np.zeros((cote, cote, 3))
	couvert = np.zeros((cote, cote), bool)
	pix = U * cote - 0.5  # le fichier compte déjà les lignes depuis le haut
	for a, b, c in T:
		pa, pb, pc = pix[a], pix[b], pix[c]
		x0 = max(int(np.floor(min(pa[0], pb[0], pc[0]))) - 1, 0)
		x1 = min(int(np.ceil(max(pa[0], pb[0], pc[0]))) + 1, cote - 1)
		y0 = max(int(np.floor(min(pa[1], pb[1], pc[1]))) - 1, 0)
		y1 = min(int(np.ceil(max(pa[1], pb[1], pc[1]))) + 1, cote - 1)
		aire = (pb[0] - pa[0]) * (pc[1] - pa[1]) - (pc[0] - pa[0]) * (pb[1] - pa[1])
		if abs(aire) < 1e-9 or x1 < x0 or y1 < y0:
			continue
		X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
		w1 = ((X - pa[0]) * (pc[1] - pa[1]) - (pc[0] - pa[0]) * (Y - pa[1])) / aire
		w2 = ((pb[0] - pa[0]) * (Y - pa[1]) - (X - pa[0]) * (pb[1] - pa[1])) / aire
		w0 = 1.0 - w1 - w2
		dedans = (w0 >= -0.35) & (w1 >= -0.35) & (w2 >= -0.35)  # un peu large : les bords de l'image sont couverts aussi
		if not dedans.any():
			continue
		strict = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
		libre = dedans & (strict | ~couvert[y0:y1 + 1, x0:x1 + 1])
		w = np.dstack([w0, w1, w2])[libre]
		ou[y0:y1 + 1, x0:x1 + 1][libre] = w @ np.stack([P[a], P[b], P[c]])
		normale[y0:y1 + 1, x0:x1 + 1][libre] = w @ np.stack([N[a], N[b], N[c]])
		couvert[y0:y1 + 1, x0:x1 + 1] |= strict
	return ou, normale, couvert


def bruit(points, graine):
	"""Un bruit doux entre 0 et 1, le même partout où l'on repasse au même endroit."""
	base = np.floor(points).astype("i8")
	f = points - base
	f = f * f * (3.0 - 2.0 * f)
	total = np.zeros(len(points))
	for dx in (0, 1):
		for dy in (0, 1):
			for dz in (0, 1):
				n = (base[:, 0] + dx) * 73856093 ^ (base[:, 1] + dy) * 19349663 ^ (base[:, 2] + dz) * 83492791 ^ graine * 2654435761
				n = (n ^ (n >> 13)) * 1274126177
				h = ((n ^ (n >> 16)) & 0xFFFF) / 65535.0
				total += h * (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
	return total


def nuages(points, graine):
	return (bruit(points, graine) + 0.5 * bruit(points * 2.03, graine + 1) + 0.25 * bruit(points * 4.1, graine + 2)) / 1.75


def marche(x, a, b):
	t = np.clip((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def lineaire(a):
	return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(a):
	return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.maximum(a, 1e-9) ** (1 / 2.4) - 0.055)


def lire(fichier):
	return np.asarray(Image.open(fichier).convert("RGB"), "f4") / 255.0


def ecrire(fichier, tableau):
	Image.fromarray(np.clip(tableau * 255.0 + 0.5, 0, 255).astype("u1")).save(fichier, lossless=True)
	print("écrit", fichier, flush=True)


def fabriquer(entree, sortie):
	os.makedirs(sortie, exist_ok=True)
	with open(REGLAGES, encoding="utf-8") as f:
		corps = json.load(f)["corps"]
	bronze = lineaire(np.array(corps["bronze"], "f8"))
	vert = lineaire(np.array(corps["vert_de_gris"], "f8"))
	verdi = float(corps["verdi"])
	couleur = lire(os.path.join(entree, "couleur.webp"))
	relief = lire(os.path.join(entree, "relief.webp"))
	orm = lire(os.path.join(entree, "orm.webp"))
	cote = couleur.shape[0]
	# Le métal, l'ombre et la marque de ce qui a été retrouvé sont recuits deux fois plus petits : on les agrandit pour travailler.
	petit = orm.shape[0]
	if petit != cote:
		orm = np.asarray(Image.fromarray((orm * 255.0 + 0.5).astype("u1")).resize((cote, cote), Image.BILINEAR), "f4") / 255.0
	touche = np.asarray(Image.open(os.path.join(entree, "touche.webp")).convert("L").resize((cote, cote), Image.NEAREST)) > 127
	ou, normale, couvert = cartes(os.path.join(entree, "leger.glb"), cote)
	manque = couvert & ~touche
	print("dépliage : %.1f %% de l'image ; l'original n'y est pas retrouvé sur %.2f %%" % (100.0 * couvert.mean(), 100.0 * manque.sum() / max(couvert.sum(), 1)), flush=True)
	# Là où l'original n'a pas été retrouvé, et entre les îlots : la valeur du plus proche point retrouvé.
	sur = touche & couvert
	_, (iy, ix) = ndimage.distance_transform_edt(~sur, return_indices=True)
	couleur, relief, orm = couleur[iy, ix], relief[iy, ix], orm[iy, ix]
	_, (jy, jx) = ndimage.distance_transform_edt(~couvert, return_indices=True)
	ou, normale = ou[jy, jx], normale[jy, jx]

	points = ou.reshape(-1, 3)
	haut = normale.reshape(-1, 3)[:, 1]
	creux = 1.0 - orm.reshape(-1, 3)[:, 0]
	taches = nuages(points * 0.8, 11)
	coulures = nuages(points * np.array([3.1, 0.55, 3.1]), 23)
	grain = nuages(points * 6.0, 37)
	envie = 1.5 * marche(creux, 0.12, 0.6) + 0.45 * np.clip(haut, 0.0, 1.0) + 1.0 * (taches - 0.5) + 0.9 * (coulures - 0.5)
	# Le seuil est cherché pour que la part verdie soit celle des données (« verdi »).
	bas, hautb = -2.0, 3.0
	for _ in range(30):
		seuil = (bas + hautb) / 2.0
		part = marche(envie, seuil - 0.22, seuil + 0.22)[couvert.reshape(-1)].mean()
		bas, hautb = (seuil, hautb) if part > verdi else (bas, seuil)
	croute = marche(envie, seuil - 0.22, seuil + 0.22)
	print("verdi : %.1f %% du corps (voulu %.0f %%)" % (100.0 * croute[couvert.reshape(-1)].mean(), 100.0 * verdi), flush=True)

	c = lineaire(couleur.reshape(-1, 3))
	clarte = c @ np.array([0.2126, 0.7152, 0.0722])
	en_bronze = clarte[:, None] * bronze / (bronze @ np.array([0.2126, 0.7152, 0.0722]))
	metal_nu = (c * (1.0 - VERS_LE_BRONZE) + en_bronze * VERS_LE_BRONZE) * SOMBRE_BRONZE
	vert_ici = vert * CROUTE_CLAIRE * (0.7 + 0.6 * grain[:, None]) * (0.55 + 0.45 * np.clip(clarte * 3.0, 0.0, 1.0)[:, None])
	patine = metal_nu * (1.0 - croute[:, None]) + vert_ici * croute[:, None]

	# L'œil : il garde sa couleur, et il éclaire.
	loin_de_l_oeil = np.linalg.norm(points - np.array(OEIL), axis=1)
	s = couleur.reshape(-1, 3)
	ambre = marche(s[:, 0] - s[:, 2], 0.25, 0.5) * marche(s[:, 0], 0.55, 0.8)
	oeil = ambre * (1.0 - marche(loin_de_l_oeil, OEIL_RAYON_M * 0.8, OEIL_RAYON_M))
	print("œil : %d points de l'image éclairent" % int((oeil > 0.5).sum()), flush=True)
	patine = patine * (1.0 - oeil[:, None]) + c * oeil[:, None]
	lueur = c * oeil[:, None]

	o = orm.reshape(-1, 3).copy()
	o[:, 1] = np.maximum(o[:, 1], 0.40) * (1.0 - croute) + 0.92 * croute
	o[:, 2] = o[:, 2] * (1.0 - croute) + 0.08 * croute
	o[:, 1] = o[:, 1] * (1.0 - oeil) + 0.15 * oeil

	patine = srgb(patine).reshape(cote, cote, 3)
	lueur = srgb(lueur).reshape(cote, cote, 3)
	o = o.reshape(cote, cote, 3)
	# Le coin des articulations : à droite et en haut de l'image.
	bord = int(np.floor(cote * PART_DEPLIEE)) + 2
	coin = np.zeros((cote, cote), bool)
	coin[:, bord:] = True
	coin[:cote - bord, :] = True
	patine[coin] = SOMBRE[0]
	relief[coin] = (0.5, 0.5, 1.0)
	o[coin] = (0.75, SOMBRE[1], SOMBRE[2])
	lueur[coin] = 0.0
	ecrire(os.path.join(sortie, "couleur.webp"), patine)
	ecrire(os.path.join(sortie, "relief.webp"), relief)
	if petit != cote:
		pas = cote // petit
		o = o.reshape(petit, pas, petit, pas, 3).mean((1, 3))
		lueur = lueur.reshape(petit, pas, petit, pas, 3).mean((1, 3))
	ecrire(os.path.join(sortie, "orm.webp"), o)
	ecrire(os.path.join(sortie, "lueur.webp"), lueur)


if __name__ == "__main__":
	fabriquer(sys.argv[1], sys.argv[2])
