"""cour.py : la forge et l'arène de la cour (scenes/chateau_nord/cour.tscn les pose)."""
from murs import *


def forge(nom="forge", graine=26):
	"""Atelier ouvert de 8 x 6 m : mur du fond et foyer de pierre, charpente, ardoise. Ouvert vers -z."""
	R.seed(graine)
	P = Piece(nom)
	L, D, h = 8.0, 6.0, 3.9
	boite(P, (0, -.3, D / 2 - .3), (L, h + .3, .6), "moellon", sub=(8, 4, 1), bruit=.08, faces="xXzZ", uvd=(0, 0))
	boite(P, (0, -.25, 0), (L + .6, .32, D + .6), "moellon", sub=(6, 1, 5), bruit=.02, ton=.75, faces="xXzZY")
	P.choc("CollisionFond", (0, h / 2, D / 2 - .3), (L, h, .7))
	for s in (-1, 1):
		for z in (-D / 2 + .2, 0):
			poutre(P, (s * (L / 2 - .2), 0, z), (s * (L / 2 - .2), h, z), .34)
			poutre(P, (s * (L / 2 - .2), h - 1.1, z), (s * (L / 2 - 1.3), h, z), .2)
			P.choc("CollisionPoteau", (s * (L / 2 - .2), h / 2, z), (.36, h, .36))
		poutre(P, (s * (L / 2 - .2), h, -D / 2 - .4), (s * (L / 2 - .2), h, D / 2 + .2), .3)
	for z in (-D / 2 + .2, 0, D / 2 - .3):
		poutre(P, (-L / 2 - .3, h + .05, z), (L / 2 + .3, h + .05, z), .32)
	bati(P, (0, h + .15, 0), L, D, 2.7, .7, n=8, k=5, creux=.18)
	fut(P, (1.9, 0, D / 2 - 1.3), 2.6, 1.9, 1.15, .05, base=0, m="moellon", coins=False)
	boite(P, (1.9, 1.15, D / 2 - 1.3), (2.6, .12, 1.9), "pierre", desordre=.02)
	boite(P, (1.9, 1.24, D / 2 - 1.35), (1.5, .12, 1.0), "braise", faces="xXzZY", sub=(5, 1, 4), bruit=.05, taille=.3)
	boite(P, (1.9, 2.6, D / 2 - 1.1), (2.5, 1.5, 1.9), "moellon", sub=(3, 2, 2), fruit=.45, bruit=.05, faces="xXzZy")
	boite(P, (1.9, 4.0, D / 2 - .95), (1.35, 4.8, 1.2), "moellon", sub=(2, 6, 2), bruit=.06, fruit=.06, faces="xXzZ")
	boite(P, (1.9, 8.75, D / 2 - .95), (1.6, .3, 1.45), "pierre", desordre=.04)
	for i in range(5):  # des lances, contre le mur du fond
		x = -3.2 + i * .32 + Q(-.05, .05)
		haut = Q(2.2, 2.6)
		poutre(P, (x, .05, D / 2 - 1.05), (x + Q(-.08, .08), haut, D / 2 - .66), .045)
		tube(P, (x, haut - .03, D / 2 - .66), .05, .005, .38, "fer", n=4, k=1)
	P.choc("CollisionFoyer", (1.9, .65, D / 2 - 1.3), (2.6, 1.3, 1.9))
	return lier(P, humide=.4), P


def arene(nom="arene", graine=27, X=7.0, Z=5.8, SUD=-1.3, PILE=3.75):
	"""Enclos de rondins sur un muret, sol de terre battue. Deux entrées entre deux piles : vers -x, et vers +z, face à la grande tour.
	SUD : le milieu de la seconde, en x. PILE : du milieu d'une entrée à une pile, assez pour que l'éléphant trouve son chemin."""
	R.seed(graine)
	P = Piece(nom)
	bout = PILE + .3
	for x0, z0, x1, z1 in ((-X, -Z, X, -Z), (-X, Z, SUD - bout, Z), (SUD + bout, Z, X, Z), (X, -Z, X, Z), (-X, -Z, -X, -bout), (-X, bout, -X, Z)):
		long = math.hypot(x1 - x0, z1 - z0)
		I = Piece("cloture")
		boite(I, (0, -.3, 0), (long + .8, 1.0, .9), "moellon", sub=(round(long), 1, 1), bruit=.08, fruit=.08, uvd=(0, 0), faces="xXzZY")
		n = round(long / .44)
		for i in range(n):
			x, H = -long / 2 + (i + .5) * long / n, Q(1.4, 1.9)
			tube(I, (x, .5, Q(-.03, .03)), .2, .17, H, "bois", n=6, k=1, ton=Q(.65, 1))
			tube(I, (x, .5 + H, 0), .17, .02, .35, "bois", n=6, k=1, ton=.9)
		for s in (-1, 1):
			poutre(I, (-long / 2, 1.5, s * .24), (long / 2, 1.5, s * .24), .13)
		I.choc("CollisionCloture", (0, 1.15, 0), (long + .8, 2.3, .9))
		P.greffer(I, place((x0 + x1) / 2, 0, (z0 + z1) / 2, -math.atan2(z1 - z0, x1 - x0)))
	for M in (place(-X, 0, 0), place(SUD, 0, Z, math.pi / 2)):
		E = Piece("entree")
		for s in (-1, 1):
			fut(E, (0, 0, s * PILE), 1.2, 1.2, 4.6, .12, base=.7, sub=.8)
			boite(E, (0, 4.6, s * PILE), (1.35, .3, 1.35), "pierre", desordre=.04, mousse=.4)
			E.choc("CollisionPile", (0, 2.4, s * PILE), (1.3, 4.8, 1.3))
		poutre(E, (0, 4.95, -PILE - 1.0), (0, 4.95, PILE + 1.0), .42)
		poutre(E, (0, 5.4, -PILE - .5), (0, 5.4, PILE + .5), .3)
		P.greffer(E, M)
	boite(P, (0, .02, 0), (2 * X, .02, 2 * Z), "sable", faces="Y", sub=(9, 1, 9), uvd=(0, 0))
	return lier(P), P
