"""sol_images.py : les images de la terre battue de la cour, lues par assets/chateau_nord/sol_cour.gdshader.

    python3 outils/chateau_nord/sol_images.py
- sol_masque.webp : 68 x 68 m autour du milieu de la cour (90, 0), un point tous les 6,6 cm.
  Rouge = creux où l'eau reste, vert = passage, bleu = brins de paille, opacité = il y a de la terre.
- sol_pas.webp : 5 x 5 m de traces de bottes, à répéter. Rouge et vert = relief, bleu = creux.
- paille.webp et paille_relief.webp : 80 x 80 cm de brins emmêlés, à répéter. Opacité = hauteur du brin, 0 = rien.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw

from allees import _distance

SORTIE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "chateau_nord")
N, COTE, CX, CZ = 1024, 68.0, 90.0, 0.0
PASSAGES = [(60, -10, 5.0), (93.7, -30, 4.0), (93.7, 30, 4.0)]  # portes : la terre déborde dehors (m)
# x, z, rayon, allongement, angle (degrés) : hors des étals et de ce qui se casse.
FLAQUES = [(65.6, -8.2, 1.5, 1.6, 20), (71.5, -8.6, .9, 1.4, -30), (72.6, -17.6, 1.3, 1.3, 60), (88.4, -7.4, 1.6, 1.9, 12),
	(90.8, 5.6, 1.4, 1.5, -40), (84.6, 12.6, 1.8, 1.7, 25), (75.2, 7.2, 1.2, 1.5, -15), (94.6, 16.8, 1.0, 1.8, 80),
	(94.4, -13.6, .9, 1.4, 70), (66.6, 5.2, 1.0, 1.5, 40), (109.5, 18.5, 1.5, 1.4, 10), (99.5, 12.2, 1.1, 1.6, -20)]
PAILLES = [(64.8, -20.4, 2.6), (66.0, -17.0, 1.2), (99.0, 18.4, 2.4), (80.6, -14.4, 1.8), (74.4, -11.6, 1.2), (86.4, -12.2, 1.4),
	(63.8, -5.6, 1.3), (65.0, -13.8, 1.4), (92.6, -15.2, 1.6), (92.4, -19.0, 1.4)]
ORNIERES = [[(54, -10), (66, -10), (67.4, -14), (65.4, -17.5)], [(66, -10), (74, -7.5), (82, -1), (89, 8), (97, 16), (99, 19)]]


def bruit(taille, graine, n=N, etages=4):
	"""Des taches douces entre 0 et 1, de « taille » points, qui se répètent."""
	hasard, total, poids = np.random.default_rng(graine), np.zeros((n, n)), 0.0
	for e in range(etages):
		k = max(2, round(n / taille * 2 ** e))
		grille = hasard.random((k, k))
		u = np.arange(n) * k / n
		i, t = u.astype(int) % k, u % 1
		t, j = t * t * (3 - 2 * t), (i + 1) % k
		lignes = grille[i] * (1 - t)[:, None] + grille[j] * t[:, None]
		total += (lignes[:, i] * (1 - t) + lignes[:, j] * t) * .5 ** e
		poids += .5 ** e
	return total / poids


def seuil(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def _segments(points, x, z):
	mieux = np.full(x.shape, 99.0)
	for (ax, az), (bx, bz) in zip(points, points[1:]):
		t = np.clip(((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2), 0, 1)
		mieux = np.minimum(mieux, np.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)))
	return mieux


def masque():
	u = (np.arange(N) + .5) / N * COTE - COTE / 2
	x, z = np.meshgrid(CX + u, CZ + u)
	taches, fin = bruit(90, 1), bruit(22, 2)
	dedans = np.minimum(30 - np.abs(x - 90), 30 - np.abs(z))
	for px, pz, r in PASSAGES:
		dedans = np.maximum(dedans, r - np.hypot(x - px, z - pz) + (fin - .5) * 3.0)
	terre = seuil(-.1, .5, dedans)
	eau = np.zeros((N, N))
	for px, pz, r, long, angle in FLAQUES:
		a = math.radians(angle)
		dx, dz = x - px, z - pz
		d = np.hypot((dx * math.cos(a) + dz * math.sin(a)) / long, -dx * math.sin(a) + dz * math.cos(a)) / r
		eau = np.maximum(eau, np.clip(1.45 - d + (fin - .5) * .9 + (taches - .5) * .8, 0, 1))
	for points in ORNIERES:
		d = np.abs(_segments(points, x, z) - .82)
		eau = np.maximum(eau, (1 - seuil(.03, .17, d)) * (.24 + .3 * seuil(.45, .75, taches)))
	pas = 4  # la distance aux allées, un point sur quatre
	gros = np.array([[_distance(float(x[j, i]), float(z[j, i])) for i in range(0, N, pas)] for j in range(0, N, pas)])
	allee = np.asarray(Image.fromarray(gros.astype("float32")).resize((N, N), Image.BILINEAR))
	passage = np.clip((1 - seuil(-.2, 5.0, allee)) * .8 + taches * .45 - .1, 0, 1)
	paille = np.zeros((N, N))
	for px, pz, r in PAILLES:
		paille = np.maximum(paille, 1 - seuil(.25, 1.15, np.hypot(x - px, z - pz) / r + (fin - .5) * .5))
	image = np.stack([eau, passage, paille, terre], -1)
	Image.fromarray((image * 255 + .5).astype("uint8"), "RGBA").save(f"{SORTIE}/sol_masque.webp", quality=90, method=6)
	print("masque : %.1f %% d'eau" % (100 * (eau > .5).mean()))


def _semelle(n=48):
	"""Une botte de 31 cm, creux de 0 à 1 : la plante large, le milieu à peine marqué, le talon plus enfoncé."""
	v, u = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, n), indexing="ij")
	large = np.interp(v, [-.96, -.88, -.7, -.4, 0, .3, .5, .8, .92, .97], [0, .22, .34, .38, .31, .25, .28, .29, .2, 0])
	creux = np.interp(v, [-1, -.5, 0, .28, .4, 1], [.85, .75, .5, .25, 1.0, .95])
	return creux * (np.abs(u - .05 * np.cos(v * 2.5)) < large)


def traces(cote=5.0, graine=9):
	hasard = np.random.default_rng(graine)
	creux, m = np.zeros((N, N)), N / cote
	semelle = Image.fromarray((_semelle() * 255).astype("uint8"))
	for _ in range(13):  # des gens qui passent, chacun à son pas
		x, z, cap = hasard.uniform(0, cote), hasard.uniform(0, cote), hasard.uniform(0, 2 * math.pi)
		force, foulee = hasard.uniform(.35, 1.0), hasard.uniform(.62, .8)
		for k in range(hasard.integers(5, 11)):
			cap += hasard.normal(0, .10)
			x, z = x + math.sin(cap) * foulee, z - math.cos(cap) * foulee
			cote_pied = .11 if k % 2 else -.11
			px, pz = x + math.cos(cap) * cote_pied, z + math.sin(cap) * cote_pied
			t = round(.34 * m)
			botte = semelle.resize((t, t), Image.LANCZOS)
			if k % 2:
				botte = botte.transpose(Image.FLIP_LEFT_RIGHT)
			tour = cap + (.14 if k % 2 else -.14)
			botte = np.asarray(botte.rotate(-math.degrees(tour), Image.BICUBIC, expand=True)) / 255.0
			i = (np.arange(botte.shape[1]) + round(px * m) - botte.shape[1] // 2) % N
			j = (np.arange(botte.shape[0]) + round(pz * m) - botte.shape[0] // 2) % N
			ou = np.ix_(j, i)
			creux[ou] = np.maximum(creux[ou], botte * force * hasard.uniform(.75, 1.0))
	flou = lambda a: sum(np.roll(a, (dj, di), (0, 1)) for dj in (-1, 0, 1) for di in (-1, 0, 1)) / 9
	creux = flou(creux * (.7 + .6 * bruit(14, 3)))
	bourrelet = flou(flou(flou(flou(creux)))) - creux  # la terre repoussée autour
	hauteur = -creux + np.clip(bourrelet, 0, 1) * .5
	gx = (np.roll(hauteur, -1, 1) - np.roll(hauteur, 1, 1)) * 2.2
	gz = (np.roll(hauteur, -1, 0) - np.roll(hauteur, 1, 0)) * 2.2
	long = np.sqrt(gx ** 2 + gz ** 2 + 1)
	image = np.stack([.5 - gx / long / 2, .5 + gz / long / 2, np.clip(creux, 0, 1)], -1)  # vert vers le haut, comme Poly Haven
	Image.fromarray((image * 255 + .5).astype("uint8")).save(f"{SORTIE}/sol_pas.webp", quality=88, method=6)


def brins(cote=.8, graine=5, n=1024):
	"""De la paille jetée brin par brin, les derniers par-dessus."""
	hasard, m = np.random.default_rng(graine), n / cote
	couleur, hauteur = Image.new("RGB", (n, n), (92, 74, 44)), Image.new("L", (n, n), 0)
	dc, dh = ImageDraw.Draw(couleur), ImageDraw.Draw(hauteur)
	clair, sombre = np.array([222, 196, 138.0]), np.array([128, 98, 54.0])
	nombre = 1900
	for k in range(nombre):
		x, z, a = hasard.uniform(0, n), hasard.uniform(0, n), hasard.uniform(0, math.pi)
		long, large, plie = hasard.uniform(.08, .30) * m, hasard.uniform(3.0, 6.5), hasard.normal(0, .12)
		haut = .12 + .88 * k / nombre
		teinte = (sombre + (clair - sombre) * hasard.beta(2.2, 1.6)) * (.55 + .45 * haut)
		milieu = (x + math.cos(a) * long / 2, z + math.sin(a) * long / 2)
		bout = (milieu[0] + math.cos(a + plie) * long / 2, milieu[1] + math.sin(a + plie) * long / 2)
		for dx in (-n, 0, n):
			for dz in (-n, 0, n):
				pts = [(p[0] + dx, p[1] + dz) for p in ((x, z), milieu, bout)]
				if max(p[0] for p in pts) < -9 or min(p[0] for p in pts) > n + 9 or max(p[1] for p in pts) < -9 or min(p[1] for p in pts) > n + 9:
					continue
				dc.line(pts, tuple(int(c * .62) for c in teinte), round(large), "curve")  # le bord, dans l'ombre
				dc.line([(px - 1, pz - 1) for px, pz in pts], tuple(int(c) for c in teinte), max(1, round(large * .55)), "curve")
				dh.line(pts, int(255 * haut * .82), round(large), "curve")
				dh.line(pts, int(255 * haut), max(1, round(large * .4)), "curve")
	petit = lambda image: image.resize((n // 2, n // 2), Image.LANCZOS)
	h = np.asarray(petit(hauteur)) / 255.0
	gx, gz = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 1.6, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 1.6
	long = np.sqrt(gx ** 2 + gz ** 2 + 1)
	relief = np.stack([.5 - gx / long / 2, .5 + gz / long / 2, .5 + .5 / long], -1)
	image = np.dstack([np.asarray(petit(couleur)), (h * 255 + .5).astype("uint8")])
	Image.fromarray(image, "RGBA").save(f"{SORTIE}/paille.webp", quality=88, method=6, exact=True)
	Image.fromarray((relief * 255 + .5).astype("uint8")).save(f"{SORTIE}/paille_relief.webp", quality=88, method=6)
	print("paille :", ((np.asarray(petit(couleur)) / 255.0) ** 2.2).mean((0, 1)).round(3), "couverte à %.0f %%" % (100 * (h > .05).mean()))


if __name__ == "__main__":
	masque()
	traces()
	brins()
