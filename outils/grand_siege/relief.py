"""relief.py : les hauteurs de la gorge du grand siège, et où vont ses matières.

Écrit relief.exr (hauteurs en mètres) et matieres.png (rouge : dalles et chemin, vert : roche,
alpha : boue), 321 x 321 points, un par mètre : le format commun des mondes.

    python3 outils/grand_siege/relief.py

L'armée vient du nord (-z). Le grand mur est à z = 0, le second à z = 46.
"""
import os
import struct

import numpy as np
from PIL import Image

SORTIE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mondes/grand_siege")
COTE, PAS = 320, 1.0
N = int(COTE / PAS) + 1
FALAISE = 44.0
# La pente des cavaliers : elle descend de la crête, à l'est, dans la vallée, devant le premier mur, au
# flanc de l'armée. Les mêmes nombres
# que « charge.pente » dans nuit.json. Le dernier pas est un ressaut : on le saute à cheval, on ne le
# remonte pas à pied.
PIED, SENS = (46.5, -30.0), (0.900, -0.436)
LONGUE, CRETE, RESSAUT, BAS = 54.0, 31.0, 3.4, -5.0
# Les bords de la chaussée et du palier : 0,6 m de haut par mètre (31°). Le héros monte jusqu'à 45°.
PENTE = 0.6
# Le haut du glacis, contre le mur, sous la chaussée (m) : il touche la vallée vers z = -6,6.
GLACIS = 1.8
# Ce qu'on monte encore à pied d'un mètre au suivant, pour chercher les creux dont on ne sort pas.
MONTE_A_PIED = 0.8


def doux(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def bruit(x, z, taille, graine):
	"""Bruit de valeurs, lissé, entre -1 et 1."""
	hasard = np.random.default_rng(graine).uniform(-1, 1, (256, 256))
	u, v = x / taille + 91.3, z / taille + 57.7
	i, j = np.floor(u).astype(int), np.floor(v).astype(int)
	f, g = u - i, v - j
	f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
	p = lambda a, b: hasard[a % 256, b % 256]
	return (p(i, j) * (1 - f) + p(i + 1, j) * f) * (1 - g) + (p(i, j + 1) * (1 - f) + p(i + 1, j + 1) * f) * g


def fractal(x, z, taille, graine, couches=4):
	return sum(bruit(x, z, taille / 2 ** k, graine + k) / 2 ** k for k in range(couches)) / 1.8


def axe(z):
	"""Le milieu de la gorge : elle tourne vers l'ouest au loin, on ne voit pas d'où vient l'armée."""
	return -46.0 * doux(-88, -165, z) + 3.0 * np.sin(z / 27.0) * doux(-20, -50, z)


def demi_largeur(z):
	dehors = 43.0 + 7.0 * doux(-8, -45, z) - 17.0 * doux(-95, -160, z)
	dedans = 43.0 - 7.0 * doux(20, 46, z) - 6.0 * doux(80, 116, z)
	return np.where(z < 0, dehors, dedans)


def fond(z):
	"""Le sol au milieu de la gorge, dehors. La pente fait voir toute l'armée depuis le mur."""
	return -3.4 + 0.052 * np.minimum(z, 0)


def hauteurs():
	a = np.linspace(-COTE / 2, COTE / 2, N)
	x, z = np.meshgrid(a, a)
	dehors = fond(z) + 0.45 * fractal(x, z, 14, 3) + 0.9 * fractal(x, z, 46, 9)
	# Le fond de la vallée s'abaisse doucement vers le pied des échelles, où commence le glacis.
	dehors -= 0.5 * doux(-12, -6.6, z) * (1 - doux(-3.4, -2.2, z))
	cour = np.where(z < 47.0, 0.0, 7.0) + 0.05 * fractal(x, z, 6, 5)
	y = np.where(z < -1.0, dehors, cour)
	# La chaussée, 6 m de large, monte vers la porte (x = 12).
	t = doux(-46, -7, z)
	rampe = fond(np.full_like(z, -46.0)) * (1 - np.clip((z + 46) / 38.0, 0, 1))
	sur = (1 - doux(3.0, 4.3, np.abs(x - 12.0))) * (z > -47) * (z < -1.0)
	y = np.where(z < -1.0, y * (1 - sur) + np.where(z > -8, 0.0, rampe) * sur, y)
	# Le palier de la poterne (x = 24) rejoint la chaussée devant la tour. Il va jusqu'à la tour : entre
	# les deux, une fente de 4 m de fond gardait qui y tombait.
	palier = np.minimum(1 - doux(27.0, 28.2, x), doux(13.0, 14.0, x)) * doux(-12.4, -11.2, z) * (z < -1.0)
	y = y * (1 - palier) + -0.05 * palier
	# Leurs bords descendent en pente douce dans la vallée : qui tombe de la chaussée y remonte à pied.
	cote_chaussee = np.where(z > -8, 0.0, rampe) - PENTE * np.maximum(np.abs(x - 12.0) - 3.0, 0.0)
	cote_palier = -0.05 - PENTE * np.hypot(np.maximum(np.maximum(13.6 - x, x - 27.6), 0.0), np.maximum(-11.8 - z, 0.0))
	bords = np.where(z > -47, np.maximum(cote_chaussee, cote_palier), cote_palier)
	y = np.where(z < -1.0, np.maximum(y, bords), y)
	# Tout le pied du mur, comblé en glacis : du mur, il descend dans la vallée à la même pente, et
	# la rejoint au pied des échelles (« echelles.pied » dans nuit.json), qui ne bougent pas.
	glacis = -GLACIS - PENTE * np.maximum(-2.2 - z, 0.0)
	y = np.where(z < -1.0, np.maximum(y, glacis), y)
	# La rampe derrière la herse (x = -12), en tranchée dans la cour haute.
	tranchee = (np.abs(x + 12.0) < 2.6) & (z >= 47.0) & (z < 62.0)
	y = np.where(tranchee, 7.0 * np.clip((z - 48.5) / 12.5, 0, 1), y)
	# Les falaises : raides, en gradins, déchirées.
	ecart = np.maximum(np.abs(x - axe(z)) - demi_largeur(z) - 1.6 * fractal(x, z, 9, 21), z - 119.0)
	d = np.maximum(ecart, 0.0)
	paroi = FALAISE * (1 - np.exp(-d / 6.5)) * (1 + 0.28 * fractal(x, z, 30, 31))
	gradin = 6.5
	marche = np.floor(paroi / gradin) * gradin + gradin * doux(0.25, 1.0, (paroi / gradin) % 1.0)
	y = y + 0.45 * paroi + 0.55 * marche + np.minimum(d, 6) * 0.35 * fractal(x, z, 5, 41)
	# La pente des cavaliers, taillée dans les falaises : plus basse qu'elles, le soleil s'y lève.
	le_long = (x - PIED[0]) * SENS[0] + (z - PIED[1]) * SENS[1]
	travers = -(x - PIED[0]) * SENS[1] + (z - PIED[1]) * SENS[0]
	ouvre = np.clip(le_long / LONGUE, 0, 1)  # elle s'élargit en montant
	taille = np.minimum(doux(-16.0, -11.0, travers + 20 * ouvre), 1 - doux(23.0, 30.0, travers - 10 * ouvre)) * doux(-1.0, 0.0, le_long)
	montee = BAS + RESSAUT * doux(-0.6, 0.9, le_long) + (CRETE - RESSAUT - BAS) * np.clip(le_long / LONGUE, 0, 1) ** 1.12
	montee = np.where(le_long > LONGUE, CRETE - 0.02 * (le_long - LONGUE) ** 2, montee)
	montee = np.where(le_long > LONGUE, np.maximum(montee, 6.0), montee) + 0.55 * fractal(x, z, 9, 71) * doux(1.0, 8.0, le_long)
	y = y * (1 - taille) + montee * taille
	return x, z, y.astype(np.float32), ecart * (1 - taille) - 3.0 * taille, taille


def creux_sans_sortie(x, z, y):
	"""Les points où l'on peut tomber et d'où l'on ne revient plus à pied ni sur la chaussée, ni dans
	les cours. Un pas d'un mètre au suivant se marche s'il monte ou descend d'au plus MONTE_A_PIED ;
	plus bas, on tombe ; plus haut, on ne passe pas. Les murs et les tours ferment le passage, la
	grande porte comprise (fermée la nuit). Rend une liste de (x, z, hauteur, nombre de points)."""
	from scipy import ndimage, sparse
	from scipy.sparse import csgraph
	dans = lambda x0, x1, z0, z1: (x >= x0) & (x <= x1) & (z >= z0) & (z <= z1)
	ferme = dans(-51, 51, -2.4, 2.4) | dans(5.8, 10.2, -6.6, -1.2) | dans(13.8, 18.2, -6.6, -1.2)
	ferme |= dans(41.3, 50.7, -4.7, 4.7) | dans(-50.7, -41.3, -4.7, 4.7) | (dans(-60, 60, 44.4, 47.6) & ~dans(-14.4, -9.6, 44, 48))
	ferme |= (np.abs(x) > COTE / 2 - 4.0) | (np.abs(z) > COTE / 2 - 4.0)
	ici = np.arange(N * N).reshape(N, N)
	de, vers = [], []
	for dz, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
		coupe = (slice(0, N - dz), slice(max(0, -dx), N - max(0, dx)))  # le voisin (dx, dz) existe
		a, b = ici[coupe], np.roll(ici, (-dz, -dx), (0, 1))[coupe]
		ha, hb = y.ravel()[a], y.ravel()[b]
		libre = ~ferme.ravel()[a] & ~ferme.ravel()[b]
		pas = MONTE_A_PIED * np.hypot(dx, dz)
		marche = libre & (np.abs(ha - hb) <= pas)
		for u, v, ok in ((a, b, marche | (libre & (ha - hb > pas))), (b, a, marche | (libre & (hb - ha > pas)))):
			de.append(u[ok]); vers.append(v[ok])
	de, vers = np.concatenate(de), np.concatenate(vers)
	but = (dans(10, 14, -40, -8) | dans(-30, 30, 10, 40) | dans(0, 20, 55, 65)) & ~ferme
	source = N * N
	de = np.concatenate([de, np.full(but.sum(), source)])
	vers = np.concatenate([vers, ici[but]])
	g = sparse.coo_matrix((np.ones(len(de), bool), (de, vers)), shape=(N * N + 1,) * 2).tocsr()
	atteint = np.zeros(N * N + 1, bool)
	atteint[csgraph.breadth_first_order(g, source, return_predecessors=False)] = True
	# Pour revenir : les mêmes pas, à l'envers, depuis les buts.
	de_retour = np.concatenate([vers[:-but.sum()], np.full(but.sum(), source)])
	vers_retour = np.concatenate([de[:-but.sum()], ici[but]])
	r = sparse.coo_matrix((np.ones(len(de_retour), bool), (de_retour, vers_retour)), shape=(N * N + 1,) * 2).tocsr()
	revient = np.zeros(N * N + 1, bool)
	revient[csgraph.breadth_first_order(r, source, return_predecessors=False)] = True
	piege = (atteint & ~revient)[:-1].reshape(N, N)
	morceaux, n = ndimage.label(piege, np.ones((3, 3)))
	return [(float(x[morceaux == i].mean()), float(z[morceaux == i].mean()), float(y[morceaux == i].min()), int((morceaux == i).sum())) for i in range(1, n + 1)]


def ecrire_exr(chemin, y):
	"""Une image EXR d'un canal, 32 bits, sans compression : quelques lignes valent mieux qu'OpenCV
	à installer pour un seul fichier."""
	h, l = y.shape
	attribut = lambda nom, sorte, v: nom.encode() + b"\0" + sorte.encode() + b"\0" + struct.pack("<I", len(v)) + v
	boite = struct.pack("<4i", 0, 0, l - 1, h - 1)
	tete = struct.pack("<II", 20000630, 2) + attribut("channels", "chlist", b"R\0" + struct.pack("<iI2i", 2, 0, 1, 1) + b"\0") \
		+ attribut("compression", "compression", b"\0") + attribut("dataWindow", "box2i", boite) + attribut("displayWindow", "box2i", boite) \
		+ attribut("lineOrder", "lineOrder", b"\0") + attribut("pixelAspectRatio", "float", struct.pack("<f", 1)) \
		+ attribut("screenWindowCenter", "v2f", struct.pack("<2f", 0, 0)) + attribut("screenWindowWidth", "float", struct.pack("<f", 1)) + b"\0"
	debut, ligne = len(tete) + 8 * h, 8 + 4 * l
	with open(chemin, "wb") as f:
		f.write(tete + b"".join(struct.pack("<Q", debut + i * ligne) for i in range(h)))
		for i in range(h):
			f.write(struct.pack("<iI", i, 4 * l) + y[i].astype("<f4").tobytes())


def main():
	os.makedirs(SORTIE, exist_ok=True)
	x, z, y, ecart, pente_taillee = hauteurs()
	ecrire_exr(os.path.join(SORTIE, "relief.exr"), y)
	gz, gx = np.gradient(y, PAS)
	pente = np.hypot(gx, gz)
	roche = np.maximum(doux(0.75, 1.3, pente), doux(0.5, 2.5, ecart))
	chemin = np.where(z > -1.5, 1.0, (1 - doux(2.8, 5.5, np.abs(x - 12.0))) * doux(-52, -44, z))
	chemin = chemin * (1 - pente_taillee)
	boue = np.where(z < -1.5, 1.0, pente_taillee) * (0.55 + 0.45 * fractal(x, z, 11, 61))
	image = np.stack([chemin * (1 - roche), roche, np.zeros_like(roche), np.clip(boue * (1 - roche), 0, 1)], -1)
	Image.fromarray((np.clip(image, 0, 1) * 255 + .5).astype("uint8"), "RGBA").save(os.path.join(SORTIE, "matieres.png"))
	print("hauteurs de", y.min(), "à", y.max())
	for nom, px, pz in (("au pied du mur", -20, -6), ("chaussée, devant la porte", 12, -8), ("chaussée, en bas", 12, -44), ("poterne", 24, -5),
			("cour basse", 0, 20), ("cour haute", 10, 60), ("au loin", 0, -90)):
		print("  %-28s %.2f" % (nom, y[int(pz + COTE / 2), int(px + COTE / 2)]))
	creux = creux_sans_sortie(x, z, y)
	print("creux dont on ne sort pas à pied :", len(creux) or "aucun")
	for cx, cz, bas, n in creux:
		print("  vers (%.1f, %.1f), %d m², fond à %.2f m" % (cx, cz, n, bas))


if __name__ == "__main__":
	main()
