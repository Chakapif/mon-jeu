"""fabriquer.py : les pièces de la maison à construire, en deux ensembles (« torchis », « rondins »).

  python3 outils/maison/fabriquer.py [assets/maison] [pièce…]

Même grille que plan_maison.gd : une case fait 8/3 m, un mur 4,16 m de haut et 0,33 m
d'épaisseur, le dehors vers +z. Chaque pièce tient dans la place de l'ancienne : les
collisions ne changent pas. Les toits sont calculés dans le jeu ; ici, seulement leur
faîte et leurs perches.
"""
import sys

import numpy as np

from formes import Hasard, Piece, bruit, ecrire

CASE = 8 / 3
D = CASE / 2          # d'un bout du mur à son milieu
HAUT = 4.16
EP = 0.33
PASSAGE = (1.5, 2.85)
DEHORS, DEDANS = -0.05, -0.28  # les deux faces de l'enduit, en retrait des poutres
MILIEU = -EP / 2
RETRAIT = 0.07  # l'enduit s'arrête avant le coin : il ne perce pas le mur d'à côté


def salir(matiere, P, N, clair):
	"""Terre et mousse au pied, traînées sous le toit : une couleur qui multiplie l'image."""
	bas = np.clip(1 - P[:, 1] / 0.9, 0, 1) ** 1.5 * (0.7 + 0.3 * bruit(P, 0.35, 11))
	taches = 0.5 + 0.5 * bruit(P * [1, 0.45, 1], 0.7, 23)
	C = np.ones((len(P), 3))
	if matiere == "torchis":
		C *= (np.maximum(clair, 0.5) / np.maximum(clair, 0.05))[:, None]  # pas de tache noire sous une poutre
		C *= 1 - 0.20 * (taches * np.clip(P[:, 1] / HAUT, 0, 1))[:, None]
		C *= 1 - bas[:, None] * np.array([0.45, 0.46, 0.55])
	elif matiere == "bois":
		C *= (np.maximum(clair, 0.42) / np.maximum(clair, 0.05))[:, None]
		C *= 1 - bas[:, None] * np.array([0.42, 0.34, 0.44])
	elif matiere == "flamme":
		C /= np.maximum(clair, 0.05)[:, None]
	elif matiere in ("roche", "muret"):
		C *= (np.maximum(clair, 0.34) / np.maximum(clair, 0.05))[:, None]
		C *= 1 - bas[:, None] * np.array([0.30, 0.20, 0.36])
	return C


def voisins(p, sol=True, debord=0.35):
	"""Ce qui fait de l'ombre autour d'un mur : le toit, le plancher et la terre, les poteaux."""
	p.ombre_boite((-3, HAUT - 0.12, -1.2), (3, HAUT + 0.2, 0.3 + debord))
	if sol:
		p.ombre_boite((-3, -0.6, -2), (3, -0.02, 2))
	for x in (-D, D):
		p.ombre_boite((x - 0.2, 0, MILIEU - 0.1), (x + 0.2, HAUT, 0.2))


def enduit(p, x0, x1, y0, y1, trou=None):
	"""Un panneau de torchis, des deux côtés, bombé entre les poutres. trou : (x, y, rayon)
	où l'enduit est tombé, dehors. Il passe un peu sous les poutres du haut et du bas."""
	x0, x1, y0, y1 = max(x0, -D + RETRAIT), min(x1, D - RETRAIT), y0 - 0.05, y1 + 0.05
	nu, nv = max(2, round((x1 - x0) / 0.16)), max(2, round((y1 - y0) / 0.16))
	g = int(p.h.integers(1, 999))

	def bombe(P):
		u, v = np.clip((P[..., 0] - x0) / (x1 - x0), 0, 1), np.clip((P[..., 1] - y0) / (y1 - y0), 0, 1)
		return 0.028 * (np.sin(np.pi * u) * np.sin(np.pi * v)) ** 0.6 + 0.012 * bruit(P, 0.38, g) - 0.008

	def creuse(P):
		r = bombe(P)
		if trou is None:
			return r
		loin = np.hypot((P[..., 0] - trou[0]), (P[..., 1] - trou[1]) * 0.8) / trou[2] + 0.35 * bruit(P, 0.25, g + 5)
		return np.where(loin < 1, -0.12, r)

	ton = lambda P: 1 + 0.10 * bruit(P, 0.9, g + 2)
	fin = 1.5 if trou else 1
	p.plaque("torchis", (x0, y0, DEHORS), (x1 - x0, 0, 0), (0, y1 - y0, 0), round(nu * fin), round(nv * fin), p.h.random(2), creuse, ton)
	p.plaque("torchis", (x1, y0, DEDANS), (x0 - x1, 0, 0), (0, y1 - y0, 0), nu, nv, p.h.random(2), bombe, ton)


def claie(p, x0, x1, y0, y1):
	"""Les branches tressées sous l'enduit tombé."""
	pieux = np.arange(x0 + 0.1, x1, 0.2)
	for x in pieux:
		p.rondin("bois", (x, y0, -0.115), (x + p.h.entre(-0.02, 0.02), y1, -0.115), 0.018, 5, 0.5, 0.75, 0.004, False)
	for k, y in enumerate(np.arange(y0 + 0.03, y1, 0.055)):
		s = np.linspace(x0, x1, 2 * len(pieux) + 1)
		z = -0.112 + 0.024 * np.cos((s - pieux[0]) / 0.2 * np.pi + k * np.pi)
		for a in range(len(s) - 1):
			p.rondin("bois", (s[a], y + p.h.entre(-0.006, 0.006), z[a]), (s[a + 1], y + p.h.entre(-0.006, 0.006), z[a + 1]), 0.013, 4, 1, p.h.entre(0.6, 0.95), 0, False)


def soubassement(p, haut=0.42, x0=-D, x1=D, rangs=2, dedans=True):
	"""Des pierres sèches au pied du mur, dehors ; dedans, une seule face enduite de terre."""
	y = 0.0
	for r in range(rangs):
		h = haut / rangs
		x = x0 - (p.h.entre(0, 0.12) if r % 2 else 0)
		while x < x1 - 0.04:
			l = min(p.h.entre(0.26, 0.52), x1 - x)
			if x1 - x - l < 0.14:
				l = x1 - x
			a, b = max(x, x0), x + l
			p.pierre("roche", ((a + b) / 2, y + h / 2, -0.085 + p.h.entre(-0.012, 0.012)), (b - a - 0.012, h - 0.008 + p.h.entre(-0.01, 0.012), 0.24),
				finesse=2, ronde=0.26, bosse=0.08, faces="xXyYZ", vrille=0.05)
			x += l
		y += h
	p.plaque("noir", (x0, 0, -0.10), (x1 - x0, 0, 0), (0, haut, 0), 1, 1, ton=1.0)
	if dedans:
		x0, x1 = max(x0, -D + RETRAIT), min(x1, D - RETRAIT)
		p.plaque("torchis", (x1, 0, DEDANS), (x0 - x1, 0, 0), (0, haut + 0.05, 0), max(2, round((x1 - x0) / 0.3)), 2, p.h.random(2), lambda P: 0.012 * bruit(P, 0.4, 3))


def bois_de_long(p, x0, x1, y0, y1, ep=0.35, bouts=False, **k):
	p.poutre("bois", (x0, (y0 + y1) / 2, MILIEU), (x1, (y0 + y1) / 2, MILIEU), y1 - y0, ep, bouts=bouts, **k)


def bois_debout(p, x, y0, y1, large=0.2, ep=0.35, **k):
	p.poutre("bois", (x, y0, MILIEU), (x, y1, MILIEU), large, ep, bouts=False, **k)


def montants(p, z, ep):
	"""Dedans, un demi-montant à chaque bout : avec celui du mur voisin, il couvre le joint."""
	for s in (-1, 1):
		p.poutre("bois", (s * (D - 0.062), 0, z), (s * (D - 0.062), HAUT, z), 0.135, ep, arete=0.012, tordu=0.006, bouts=False, ton=0.95)


def echarpe(p, a, b, large=0.17, ep=0.345):
	p.poutre("bois", (a[0], a[1], MILIEU), (b[0], b[1], MILIEU), large, ep, bouts=False)


def volet(p, x0, x1, y0, y1):
	"""Une petite fenêtre, son volet fermé dehors, des planches dedans."""
	n = 3
	l = (x1 - x0) / n
	for k in range(n):
		x = x0 + (k + 0.5) * l
		p.poutre("bois", (x, y0, -0.035), (x, y1 + p.h.entre(-0.01, 0.01), -0.035), l - 0.008, 0.035, arete=0.006, tordu=0.004, bouts=True, pas=1)
	for y in (y0 + 0.16, y1 - 0.16):
		p.poutre("fer", (x0 - 0.05, y, -0.008), (x1 - 0.06, y, -0.008), 0.045, 0.014, arete=0.004, tordu=0.002, pas=1, ton=1.0)
		p.rondin("fer", (x0 - 0.05, y - 0.05, -0.005), (x0 - 0.05, y + 0.05, -0.005), 0.016, 6, 1, 1.0, 0)
	p.plaque("bois", (x1, y0, -0.24), (x0 - x1, 0, 0), (0, y1 - y0, 0), 2, 2, p.h.random(2), ton=0.6)


# --- Torchis et colombages, sous un toit de chaume ------------------------------------

PIED, SEUIL, LISSE, HAUTE = (0, 0.42), (0.42, 0.64), (2.02, 2.20), (3.60, 3.86)


def pignon(p):
	"""L'enduit au-dessus de la sablière, et les montants du dedans."""
	x, y = D - RETRAIT, HAUTE[1] - 0.05
	p.plaque("torchis", (-x, y, DEHORS), (2 * x, 0, 0), (0, HAUT - y, 0), 6, 1, p.h.random(2))
	p.plaque("torchis", (x, y, DEDANS), (-2 * x, 0, 0), (0, HAUT - y, 0), 6, 1, p.h.random(2))
	montants(p, -0.305, 0.09)


def cadre(p, lisse=True, x0=-D, x1=D):
	soubassement(p, PIED[1], x0, x1)
	bois_de_long(p, x0, x1, *SEUIL)
	bois_de_long(p, -D, D, *HAUTE, ep=0.36)
	pignon(p)
	if lisse:
		bois_de_long(p, x0, x1, *LISSE, ep=0.34)


def mur_torchis(variante):
	p = Piece("Mur", 20 + variante)
	voisins(p)
	if variante == 1:  # une croix en bas, deux montants en haut
		cadre(p)
		bois_debout(p, 0.02, SEUIL[1], HAUTE[0])
		for x0, x1 in ((-D, 0.02), (0.02, D)):
			enduit(p, x0, x1, SEUIL[1], LISSE[0])
			enduit(p, x0, x1, LISSE[1], HAUTE[0])
		echarpe(p, (-D + 0.16, SEUIL[1] - 0.05), (-0.06, LISSE[0] + 0.05))
		echarpe(p, (D - 0.16, SEUIL[1] - 0.05), (0.10, LISSE[0] + 0.05))
	elif variante == 2:  # une petite fenêtre au volet fermé
		cadre(p, False)
		a, b, bas, haut = -0.42, 0.42, 1.62, 2.72
		for x in (a - 0.09, b + 0.09):
			bois_debout(p, x, SEUIL[1], HAUTE[0], 0.18)
		bois_de_long(p, a - 0.02, b + 0.02, bas - 0.17, bas, ep=0.37, bouts=True)
		bois_de_long(p, a - 0.02, b + 0.02, haut, haut + 0.17, ep=0.36, bouts=True)
		volet(p, a, b, bas, haut)
		enduit(p, a, b, SEUIL[1], bas - 0.15)
		enduit(p, a, b, haut + 0.15, HAUTE[0])
		enduit(p, -D, a - 0.1, SEUIL[1], HAUTE[0])
		enduit(p, b + 0.1, D, SEUIL[1], HAUTE[0])
		echarpe(p, (-D + 0.14, HAUTE[0] + 0.03), (a - 0.12, 2.45), 0.15)
		echarpe(p, (D - 0.14, HAUTE[0] + 0.03), (b + 0.12, 2.45), 0.15)
	else:  # l'enduit est tombé par endroits : on voit les branches
		cadre(p)
		for x in (-0.46, 0.46):
			bois_debout(p, x, SEUIL[1], HAUTE[0], 0.18)
		enduit(p, -D, -0.46, SEUIL[1], LISSE[0])
		enduit(p, -0.46, 0.46, SEUIL[1], LISSE[0], (0.08, 1.35, 0.36))
		claie(p, -0.45, 0.45, 0.72, 1.98)
		enduit(p, 0.46, D, SEUIL[1], LISSE[0])
		for x0, x1 in ((-D, -0.46), (-0.46, 0.46), (0.46, D)):
			enduit(p, x0, x1, LISSE[1], HAUTE[0])
		echarpe(p, (-D + 0.12, LISSE[1] - 0.04), (-0.52, HAUTE[0] + 0.04), 0.15)
		echarpe(p, (D - 0.12, LISSE[1] - 0.04), (0.52, HAUTE[0] + 0.04), 0.15)
	return p


def huisserie(p, large=0.2, ep=0.42):
	"""Les deux jambages, le linteau et le seuil d'une porte."""
	x, h = PASSAGE[0] / 2, PASSAGE[1]
	for s in (-1, 1):
		p.poutre("bois", (s * (x + large / 2 + 0.012), 0, MILIEU), (s * (x + large / 2 + 0.012), h + 0.02, MILIEU), large, ep, tordu=0.008)
	p.poutre("bois", (-x - large - 0.12, h + 0.135, MILIEU), (x + large + 0.12, h + 0.135, MILIEU), 0.24, ep + 0.04, tordu=0.008, arete=0.035)
	p.poutre("bois", (-x - 0.05, -0.005, MILIEU), (x + 0.05, -0.005, MILIEU), 0.05, 0.4, vers=(0, 0, 1), tordu=0.003, ton=0.7)


def porte_torchis():
	p = Piece("Porte", 31)
	voisins(p)
	bord = PASSAGE[0] / 2 + 0.2
	for x0, x1 in ((-D, -bord), (bord, D)):
		soubassement(p, PIED[1], x0, x1)
		bois_de_long(p, x0, x1, *SEUIL)
		enduit(p, x0, x1, SEUIL[1], PASSAGE[1] + 0.2)
	bois_de_long(p, -D, D, *HAUTE, ep=0.36)
	enduit(p, -D, D, PASSAGE[1] + 0.2, HAUTE[0])
	for x in (-0.45, 0.45):
		bois_debout(p, x, PASSAGE[1] + 0.2, HAUTE[0], 0.16)
	pignon(p)
	huisserie(p)
	return p


def poteau_torchis():
	p = Piece("Poteau", 41)
	p.ombre_boite((-3, HAUT - 0.12, -3), (3, HAUT + 0.2, 3))
	p.ombre_boite((-2, -0.6, -2), (2, -0.02, 2))
	p.pierre("roche", (0, 0.05, 0), (0.54, 0.34, 0.54), 0.3, 3, 0.3, 0.06)
	p.poutre("bois", (0, 0.1, 0), (0, HAUT, 0), 0.40, 0.40, arete=0.045, tordu=0.014, ton=0.95, bouts=False)
	return p


# --- Rondins sur un mur de pierre sèche, sous un toit de bardeaux -----------------------

MURET = 1.02


# Une pièce frappée : (où en x, en y, cran). Au premier cran les troncs se fendent, au
# second deux ou trois sont rompus et l'on voit à travers.
IMPACTS = {"mur_1": (0.12, 1.85), "mur_2": (-0.90, 2.05), "mur_3": (0.48, 1.90), "battant": (0.05, 1.05)}
PORTEE = (0, 0.36, 0.50)   # jusqu'où, en hauteur, selon le cran
BOIS_FRAIS = 1.55          # le cœur du bois, plus clair que sa peau


def echardes(p, bout, vers, rayon, combien):
	"""Des éclats de bois frais au bout d'un tronc ou d'une planche rompus."""
	bout, vers = np.asarray(bout, float), np.asarray(vers, float)
	for _ in range(combien):
		d = p.h.normal(size=3)
		d -= vers * np.dot(d, vers)
		depart = bout + d / max(np.linalg.norm(d), 1e-6) * rayon * p.h.entre(0.1, 0.8) - vers * 0.03
		long = p.h.entre(0.07, 0.24)
		p.rondin("bois", depart, depart + vers * long + p.h.normal(size=3) * 0.02, rayon * p.h.entre(0.12, 0.26), 4, 1, BOIS_FRAIS, 0.0, False, 0.93)


def rompre(p, a, b, ici, vide, rayon, dessiner):
	"""Remplace ce qui va de a à b par ses deux moitiés, écartées de vide autour de ici (0 à 1)."""
	a, b = np.asarray(a, float), np.asarray(b, float)
	axe = (b - a) / np.linalg.norm(b - a)
	coupe = a + (b - a) * ici
	for bout, sens in ((a, 1), (b, -1)):
		fin = coupe - axe * sens * vide * p.h.entre(0.35, 0.65)
		fin = fin + np.array([0, -0.10 * vide, -0.16 * vide])  # le coup vient de dehors
		dessiner(bout, fin)
		echardes(p, fin, axe * sens, rayon, 7)


def abimer(p, depuis, graine, casse):
	"""Efface ce qui vient d'être dessiné et le refait cassé, avec un autre hasard : le reste
	de la pièce ne change pas."""
	del p.morceaux[depuis:]
	garde, p.h = p.h, Hasard(graine)
	casse()
	p.h = garde


def rondins(p, x0, x1, y0, y1, bouts=False):
	n = max(1, round((y1 - y0) / 0.31))
	h = (y1 - y0) / n
	x, haut, cran = getattr(p, "coup", (0, 0, 0))
	touche = cran > 0 and x0 < x < x1
	perces = []
	for k in range(n):
		y = y0 + (k + 0.5) * h
		a, b = (x0, x1) if (k + p.nom.count("x")) % 2 else (x1, x0)
		depuis = len(p.morceaux)
		p.rondin("bois", (a, y, MILIEU), (b, y, MILIEU), h * 0.53, 10, 0.55, None, 0.012, bouts, 0.05)
		loin = abs(y - haut) / PORTEE[cran] if touche else 1
		if loin < 1:
			vide = 0.05 if cran == 1 else 0.62 - 0.34 * loin
			ici = (x - a) / (b - a)
			abimer(p, depuis, 1000 + k * 7 + int(100 * haut), lambda: rompre(p, (a, y, MILIEU), (b, y, MILIEU), ici + p.h.entre(-0.05, 0.05), vide, h * 0.5,
				lambda u, v: p.rondin("bois", u, v, h * 0.53, 10, 0.3, None, 0.014, True, 0.03)))
			if cran == 2:
				perces.append(k)
	for z, s in ((-0.095, 1), (-0.235, -1)):  # la mousse et la terre entre les troncs
		def terre(g, d, bas, sommet, rangs):
			a, b = (g, d) if s > 0 else (d, g)
			p.plaque("terre", (a, bas, z), (b - a, 0, 0), (0, sommet - bas, 0), 6, rangs, ton=0.45)
		if not perces:
			terre(x0, x1, y0, y1, n)
			continue
		k0, k1 = perces[0], perces[-1] + 1
		if k0 > 0:
			terre(x0, x1, y0, y0 + k0 * h, k0)
		if k1 < n:
			terre(x0, x1, y0 + k1 * h, y1, n - k1)
		terre(x0, max(x - 0.42, x0 + 0.02), y0 + k0 * h, y0 + k1 * h, k1 - k0)
		terre(min(x + 0.42, x1 - 0.02), x1, y0 + k0 * h, y0 + k1 * h, k1 - k0)


def pierres_seches(p, x0, x1, y1, face=1):
	"""Un muret : des pierres une à une dehors, l'image d'un mur en relief dedans."""
	soubassement(p, y1, x0, x1, 4, False)
	p.plaque("muret", (x1, 0, -0.30), (x0 - x1, 0, 0), (0, y1, 0), max(2, round((x1 - x0) / 0.2)), 5, p.h.random(2), lambda P: 0.03 * bruit(P, 0.22, 4))
	p.plaque("muret", (x0, y1, 0.0), (x1 - x0, 0, 0), (0, 0, -0.36), max(2, round((x1 - x0) / 0.3)), 1, p.h.random(2), lambda P: 0.012 * bruit(P, 0.2, 9))


def mur_rondins(variante, cran=0):
	p = Piece("Mur", 60 + variante)
	p.coup = (*IMPACTS[f"mur_{variante}"], cran)
	voisins(p)
	pierres_seches(p, -D, D, MURET)
	montants(p, -0.335, 0.11)
	if variante == 1:
		rondins(p, -D, D, MURET, HAUT)
	elif variante == 2:
		a, b, bas, haut = -0.42, 0.42, 1.64, 2.56
		rondins(p, -D, D, MURET, bas)
		rondins(p, -D, a - 0.06, bas, haut)
		rondins(p, b + 0.06, D, bas, haut)
		rondins(p, -D, D, haut, HAUT)
		for x in (a - 0.07, b + 0.07):
			bois_debout(p, x, bas - 0.03, haut + 0.03, 0.15, 0.40)
		volet(p, a, b, bas, haut)
	else:
		rondins(p, -D, D, MURET, HAUT)
		for x in (-0.1,):  # un montant tient les troncs
			p.poutre("bois", (x, MURET - 0.1, 0.03), (x + 0.03, HAUT - 0.2, 0.03), 0.17, 0.10, ton=0.9)
	return p


def porte_rondins():
	p = Piece("Porte", 71)
	voisins(p)
	bord = PASSAGE[0] / 2 + 0.2
	haut = PASSAGE[1] + 0.22
	for x0, x1 in ((-D, -bord), (bord, D)):
		pierres_seches(p, x0, x1, MURET)
		rondins(p, x0, x1, MURET, haut)
	rondins(p, -D, D, haut, HAUT)
	montants(p, -0.335, 0.11)
	huisserie(p, 0.22, 0.44)
	return p


def poteau_rondins():
	p = Piece("Poteau", 81)
	p.ombre_boite((-3, HAUT - 0.12, -3), (3, HAUT + 0.2, 3))
	p.ombre_boite((-2, -0.6, -2), (2, -0.02, 2))
	for k in range(3):
		p.pierre("roche", (0, 0.17 + k * 0.34, 0), (0.55 - k * 0.015, 0.335, 0.55 - k * 0.015), k * 1.3, 3, 0.2, 0.06)
	p.poutre("bois", (0, MURET - 0.03, 0), (0, HAUT, 0), 0.44, 0.44, arete=0.05, tordu=0.014, ton=0.95)
	return p


# --- Communes aux deux ensembles --------------------------------------------------------

def sol():
	p = Piece("Sol", 91)
	n = 10
	l = CASE / n
	for k in range(n):
		x = -D + (k + 0.5) * l
		creux = p.h.entre(-0.006, 0.002)
		p.poutre("bois", (x, creux - 0.03, -D), (x, creux - 0.03, D), l - 0.007, 0.06, vers=(0, 1, 0), arete=0.007, tordu=0.004, pas=0.67, bouts=True)
	p.plaque("noir", (-D, -0.05, D), (CASE, 0, 0), (0, 0, -CASE), 1, 1)
	return p


def battant(cran=0):
	"""Le vantail, son origine au milieu du bas : la charnière sera à gauche ou à droite.
	Frappé, ses planches se rompent entre les ferrures, qui tiennent."""
	p = Piece("Battant", 95)
	coup, haut = IMPACTS["battant"]
	L, H = PASSAGE[0] - 0.02, PASSAGE[1] - 0.03
	n = 6
	l = L / n
	for k in range(n):
		x = -L / 2 + (k + 0.5) * l
		depuis = len(p.morceaux)
		p.poutre("bois", (x, 0.015, 0), (x, H, 0), l - 0.006, 0.055, arete=0.008, tordu=0.004, pas=0.36)
		loin = abs(x - coup) / (0, 0.27, 0.45)[cran] if cran else 1
		if loin < 1:
			vide = 0.07 if cran == 1 else 0.60 - 0.30 * loin
			abimer(p, depuis, 2000 + k, lambda: rompre(p, (x, 0.015, 0), (x, H, 0), (haut + p.h.entre(-0.12, 0.12)) / H, vide, 0.05,
				lambda u, v: p.poutre("bois", u, v, l - 0.006, 0.055, arete=0.008, tordu=0.004, pas=0.36)))
	for y in (0.38, 1.42, 2.46):
		for z in (0.036,):
			p.poutre("fer", (-L / 2, y, z), (L / 2 - 0.16, y, z), 0.075, 0.016, arete=0.005, tordu=0.003, pas=0.6, ton=1.0)
		for x in np.linspace(-L / 2 + 0.12, L / 2 - 0.25, 6):
			p.pierre("fer", (x, y, z + 0.01), (0.028, 0.028, 0.02), 0, 1, 0.9, 0, 1.2, "xXyYZ", 0)
	for y in (0.42, 1.46, 2.50):
		p.poutre("bois", (-L / 2 + 0.05, y, -0.045), (L / 2 - 0.05, y, -0.045), 0.17, 0.045, arete=0.01, tordu=0.004, ton=0.85)
	p.poutre("bois", (-L / 2 + 0.12, 0.5, -0.043), (L / 2 - 0.12, 1.40, -0.043), 0.15, 0.04, arete=0.01, tordu=0.004, ton=0.8)
	p.poutre("bois", (-L / 2 + 0.12, 1.54, -0.043), (L / 2 - 0.12, 2.42, -0.043), 0.15, 0.04, arete=0.01, tordu=0.004, ton=0.8)
	for z, s in ((0.05, 1), (-0.05, -1)):  # l'anneau
		w = np.linspace(0, 2 * np.pi, 9)
		c = np.array([L / 2 - 0.13, 1.22, z])
		for a in range(8):
			p.rondin("fer", c + [0.075 * np.sin(w[a]), 0.075 * np.cos(w[a]) - 0.07, s * 0.012], c + [0.075 * np.sin(w[a + 1]), 0.075 * np.cos(w[a + 1]) - 0.07, s * 0.012], 0.011, 5, 1, 1.2, 0, False)
		p.pierre("fer", c, (0.11, 0.11, 0.03), 0, 1, 0.2, 0, 1.0, "xXyYzZ", 0)
	return p


def eclat():
	"""Un morceau de tronc rompu aux deux bouts : ce qui vole quand un mur cède."""
	p = Piece("Eclat", 111)
	p.rondin("bois", (-0.24, 0, 0), (0.24, 0.01, 0), 0.085, 7, 0.3, 0.95, 0.012, True, 0.1)
	for s in (-1, 1):
		echardes(p, (s * 0.24, 0, 0), (s, 0, 0), 0.08, 6)
	return p


def lanterne():
	"""Une lanterne de fer et sa bougie, pendue à une potence. L'origine est sur le mur, à
	l'attache ; elle avance vers -z, le dedans."""
	p = Piece("Lanterne", 99)
	fer = lambda a, b, l=0.016, e=0.012, **k: p.poutre("fer", a, b, l, e, arete=0.003, tordu=0.001, pas=1, ton=1.0, **k)
	p.poutre("bois", (0, -0.24, -0.015), (0, 0.10, -0.015), 0.10, 0.045, arete=0.008, tordu=0.004, pas=1)
	fer((0, 0, -0.03), (0, 0.01, -0.27), 0.022, 0.018, vers=(1, 0, 0))
	fer((0, -0.19, -0.035), (0, -0.01, -0.17), vers=(1, 0, 0))
	z, haut, bas = -0.24, -0.13, -0.40
	fer((0, 0.0, z), (0, haut + 0.07, z), 0.010, 0.010)
	n, r = 6, 0.075
	w = np.linspace(0, 2 * np.pi, n + 1)
	rond = lambda y, r: np.stack([r * np.cos(w), np.full(n + 1, y), z + r * np.sin(w)], -1)
	P = np.stack([rond(haut + 0.075, 0.004), rond(haut + 0.05, 0.02), rond(haut, r + 0.022), rond(haut - 0.012, r + 0.022), rond(haut - 0.012, 0.0)])
	p.grille("fer", P, P[..., [0, 2]], 1.0, retourner=True)  # le chapeau
	P = np.stack([rond(bas + 0.012, 0.0), rond(bas + 0.012, r + 0.012), rond(bas - 0.012, r + 0.012), rond(bas - 0.012, 0.0)])
	p.grille("fer", P, P[..., [0, 2]], 1.0, retourner=True)
	for a in w[:-1]:
		x, q = r * np.cos(a), z + r * np.sin(a)
		fer((x, bas, q), (x, haut, q), 0.009, 0.009, bouts=False)
	p.rondin("cire", (0, bas + 0.01, z), (0, bas + 0.125, z), 0.026, 8, 1, 1.0, 0.002)
	f = np.array([[0.0, 0.003], [0.012, 0.011], [0.028, 0.013], [0.050, 0.007], [0.072, 0.001]])
	P = np.stack([rond(bas + 0.127 + y, q) for y, q in f])
	p.grille("flamme", P, P[..., [0, 1]], 1.0, retourner=False)
	return p


def faite_chaume():
	"""Un morceau de faîte, long d'une demi-case (x) : un bourrelet de paille tenu par des
	perches croisées. L'origine est sur l'arête du toit."""
	p = Piece("Faite", 101)
	L = CASE / 4
	k, m = 5, 9
	s = np.linspace(-L - 0.05, L + 0.05, k)
	w = np.linspace(-1.12, 1.12, m)
	P = np.zeros((k, m, 3))
	for i in range(k):
		for j in range(m):
			r = 0.52 - 0.14 * np.cos(w[j]) ** 2
			P[i, j] = (s[i], 0.30 * np.cos(w[j] * 1.25) - 0.13 + (0.02 if j % 2 else -0.01) - abs(w[j]) * 0.02, np.sin(w[j]) * r)
	P += 0.022 * bruit(P, 0.25, 5)[..., None]
	UV = np.stack(np.broadcast_arrays(s[:, None], w[None] * 0.5), -1)
	p.grille("chaume", P, UV, 1.05, retourner=True)
	for x in np.linspace(-L + 0.16, L - 0.16, 3):
		for cote in (-1, 1):
			d = p.h.entre(-0.05, 0.05)
			a = np.array([x + d + cote * 0.04, 0.42 + p.h.entre(-0.05, 0.08), -cote * 0.20])
			b = np.array([x - d + cote * 0.04, -0.27, cote * 0.66])
			p.rondin("bois", a, b, 0.036, 6, 0.4, None, 0.012, True, 0.25)
	return p


def epi_chaume():
	"""Le sommet d'un toit en pointe : une gerbe nouée."""
	p = Piece("Epi", 103)
	k, m = 6, 13
	profil = [(-0.30, 0.62), (-0.06, 0.33), (0.10, 0.18), (0.17, 0.125), (0.27, 0.145), (0.42, 0.09)]
	w = np.linspace(0, 2 * np.pi, m)
	P = np.array([[(r * np.cos(a), y, r * np.sin(a)) for a in w] for y, r in profil])
	P += 0.03 * bruit(P, 0.2, 6)[..., None]
	P[:, -1] = P[:, 0]
	p.grille("chaume", P, np.stack(np.broadcast_arrays(w[None] * 0.3, -np.array(profil)[:, :1]), -1), 1.0, boucle=True)
	haut = np.concatenate([[P[-1, :-1].mean(0) - [0, -0.13, 0]], P[-1, :-1]])
	T = np.array([[0, 1 + (i + 1) % (m - 1), 1 + i] for i in range(m - 1)])
	p.morceaux.append(("chaume", haut, haut[:, [0, 2]], T, np.full(len(haut), 0.9), False))
	for a in np.arange(5) * 2 * np.pi / 5:
		p.rondin("bois", (0.10 * np.cos(a), 0.42, 0.10 * np.sin(a)), (0.74 * np.cos(a + 0.15), -0.36, 0.74 * np.sin(a + 0.15)), 0.03, 6, 0.4, None, 0.01, True, 0.2)
	return p


def faite_planches():
	"""Un morceau de faîte pour les bardeaux : deux planches croisées."""
	p = Piece("Faite", 105)
	L = CASE / 4 + 0.01
	for s in (-1, 1):
		c, d = np.array([0, 0.055 - 0.085, s * 0.135]), np.array([L, 0, 0])
		p.poutre("bois", c - d, c + d, 0.34, 0.04, vers=(0, np.cos(0.555), s * np.sin(0.555)), arete=0.008, tordu=0.006, pas=0.7, ton=p.h.entre(0.85, 1.0))
	return p


def arete():
	"""Une perche d'un mètre (x), qui couvre une arête penchée ; le jeu l'allonge."""
	p = Piece("Arete", 107)
	p.poutre("bois", (-0.5, 0.0, 0), (0.5, 0.0, 0), 0.20, 0.07, vers=(0, 1, 0), arete=0.015, tordu=0.006, pas=0.5, ton=0.9)
	return p


PIECES = {
	"sol": sol, "battant": battant, "lanterne": lanterne, "eclat": eclat,
	"battant_fendu": lambda: battant(1), "battant_perce": lambda: battant(2),
	"torchis/mur_1": lambda: mur_torchis(1), "torchis/mur_2": lambda: mur_torchis(2), "torchis/mur_3": lambda: mur_torchis(3),
	"torchis/porte": porte_torchis, "torchis/poteau": poteau_torchis, "torchis/faite": faite_chaume, "torchis/epi": epi_chaume,
	"rondins/mur_1": lambda: mur_rondins(1), "rondins/mur_2": lambda: mur_rondins(2), "rondins/mur_3": lambda: mur_rondins(3),
	**{f"rondins/mur_{v}_{nom}": (lambda v=v, cran=cran: mur_rondins(v, cran)) for v in (1, 2, 3) for cran, nom in ((1, "fendu"), (2, "perce"))},
	"rondins/porte": porte_rondins, "rondins/poteau": poteau_rondins, "rondins/faite": faite_planches, "rondins/arete": arete,
}

if __name__ == "__main__":
	dossier = sys.argv[1] if len(sys.argv) > 1 else "assets/maison"
	for nom in sys.argv[2:] or [n for n in PIECES if not n.startswith("torchis/")]:  # torchis : dans la banque, sur demande
		piece = PIECES[nom]()
		rendu = piece.finir(salir=salir)
		n = ecrire(f"{dossier}/{nom}.glb", rendu, piece.nom)
		P = np.concatenate([x[0] for x in rendu.values()])
		print(f"{nom} : {n} triangles, {list(rendu)}, de {np.round(P.min(0), 2)} à {np.round(P.max(0), 2)}", flush=True)
