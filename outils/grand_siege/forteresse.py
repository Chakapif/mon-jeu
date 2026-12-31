"""Fabrique les pièces du Verrou, la forteresse du grand siège : assets/grand_siege/*.glb.

Les briques (pierre, bois, créneaux, ombres peintes) sont celles de la Forteresse du Nord,
outils/chateau_nord/. Avec Blender en module Python (bpy) :

    python3 outils/grand_siege/forteresse.py            # toutes les pièces
    python3 outils/grand_siege/forteresse.py mur porte  # ces pièces-là seulement

Repère : y vers le haut, le dehors vers -z, mesures en mètres. À côté de chaque modèle, un
fichier .json donne ses collisions : lieu_du_siege.gd les pose, rien n'est à refaire à la main.
"""
import json
import os
import sys

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(ICI, "../chateau_nord"))
from murs import *

SORTIE = os.path.abspath(os.path.join(ICI, "../../assets/grand_siege"))

L = 12.0            # un pan : un multiple de 3 m, la taille de l'image de pierre
H, EP = 9.0, 4.4    # le grand mur : hauteur du chemin de ronde, épaisseur
SOUS = 4.0          # le mur descend sous le sol : le terrain est plus bas dehors
H2, EP2 = 8.0, 3.0  # le second mur
PASSAGE, CLE = 4.0, 5.0  # la porte : largeur, hauteur sous la clé
AVANCEE = 4.2       # la porte et ses tours dépassent du mur


def au_calme(p):
	"""Pas de bosse au bout d'un pan : deux pans voisins se touchent sans fente."""
	return max(0.0, min(1.0, (L / 2 - abs(p.x)) / .9))


def face_de_mur(P, x0, x1, y0, y1, z, cote, graine=3.0):
	l = x1 - x0
	boite(P, ((x0 + x1) / 2, y0, z), (l, y1 - y0, .02), "pierre", sub=(max(1, round(l / .95)), max(1, round((y1 - y0) / .95)), 1), bruit=.08,
		faces=cote, graine=graine, uvd=(x0 + 18, y0), calme=au_calme)


def dessus(P, x0, x1, z0, z1, y):
	"""Les dalles du chemin de ronde."""
	boite(P, ((x0 + x1) / 2, y - .1, (z0 + z1) / 2), (x1 - x0, .1, z1 - z0), "moellon", sub=(max(1, round((x1 - x0) / 1.2)), 1, 3), bruit=.02,
		faces="Y", graine=5.0, uvd=(x0 + 18, 0), calme=au_calme)


def parapet(P, x0, x1, z, y, trous=(), haut=.8, ep=.6, creneles=True):
	"""Le mur bas au bord, et ses merlons. trous : (début, fin) sans rien."""
	morceaux, debut = [], x0
	for a, b in sorted(trous):
		if a > debut:
			morceaux.append((debut, a))
		debut = b
	if debut < x1:
		morceaux.append((debut, x1))
	for a, b in morceaux:
		l = b - a
		boite(P, ((a + b) / 2, y - .02, z), (l, haut, ep), "pierre", sub=(max(1, round(l / 1.1)), 1, 1), bruit=.03, faces="xXzZY", graine=6.0,
			uvd=(a + 18, y), mousse=.15, calme=au_calme)
		P.choc("CollisionParapet", ((a + b) / 2, y + haut / 2, z), (l, haut, ep))
		if creneles and l > 1.5:
			merlons(P, a + .15, b - .15, z, y + haut - .04, ep - .06, larg=1.2, vide=.8, haut=1.0, chocs=True)


def contrefort(P, x, haut):
	boite(P, (x, -SOUS, -EP / 2 - .5), (1.7, SOUS + haut - 2.2, 1.3), "pierre", sub=(2, 10, 2), bruit=.06, fruit=.16, faces="xXzY", mousse=.1)
	for i in range(4):
		boite(P, (x, -1.0 + i * 1.9, -EP / 2 - 1.05 + i * .05), (Q(1.75, 1.95), .5, .5), "pierre", desordre=.05, ton=Q(.8, 1.05), faces="xXzYy")


def pan_de_mur(nom, graine, poste=False, escalier_a=0, poterne=None, merlonne=True):
	"""12 m de grand mur. poste : une large ouverture au milieu, là où montent les échelles.
	escalier_a : -1 ou 1, le bout où arrive un escalier. poterne : le x d'une petite porte."""
	R.seed(graine)
	P = Piece(nom)
	d = L / 2
	for cote, z in (("z", -EP / 2), ("Z", EP / 2)):
		if poterne is None:
			face_de_mur(P, -d, d, -SOUS, H, z, cote)
		else:
			demi, haut = .9, 2.5
			face_de_mur(P, -d, poterne - demi - .3, -SOUS, H, z, cote)
			face_de_mur(P, poterne + demi + .3, d, -SOUS, H, z, cote)
			face_de_mur(P, poterne - demi - .3, poterne + demi + .3, haut + .6, H, z, cote)
			face_de_mur(P, poterne - demi - .3, poterne + demi + .3, -SOUS, 0, z, cote)
			sens = -1 if cote == "z" else 1
			au_dessus_de_l_arche(P, z, sens, demi, haut - .85, haut, haut + .6, poterne)
	if poterne is None:
		P.choc("Collision", (0, (H - SOUS) / 2, 0), (L, H + SOUS, EP))
	else:
		demi, haut = .9, 2.5
		arche(P, -EP / 2 - .1, EP / 2 + .1, demi, haut - .85, haut, .5, x0=poterne)
		montants(P, poterne, demi, 0, haut - .85, 0, EP + .2)
		for s in (-1, 1):  # les joues et le fond noir du passage
			boite(P, (poterne + s * (demi + .02), 0, 0), (.04, haut, EP), "moellon", faces="x" if s > 0 else "X", sub=(1, 3, 4), ton=.6)
		boite(P, (poterne, -.08, 0), (2 * demi, .08, EP + .3), "moellon", faces="Y", ton=.8)
		a, b = -d, poterne - demi
		P.choc("CollisionGauche", ((a + b) / 2, (H - SOUS) / 2, 0), (b - a, H + SOUS, EP))
		a, b = poterne + demi, d
		P.choc("CollisionDroite", ((a + b) / 2, (H - SOUS) / 2, 0), (b - a, H + SOUS, EP))
		P.choc("CollisionDessus", (poterne, (haut + H) / 2, 0), (2 * demi, H - haut, EP))
		P.choc("CollisionSeuil", (poterne, -SOUS / 2, 0), (2 * demi, SOUS, EP + .3))
	boite(P, (0, -SOUS, -EP / 2 - .25), (L, SOUS + 1.6, .6), "moellon", sub=(13, 5, 1), bruit=.12, faces="zY", taille=.9, graine=9.0, uvd=(12, 0),
		calme=au_calme) if poterne is None else None
	for s in (-1, 1):
		contrefort(P, s * 3.0 if not poste else s * 4.2, H)
	dessus(P, -d, d, -EP / 2, EP / 2, H)
	boite(P, (0, H - .5, -EP / 2 - .12), (L, .34, .4), "pierre", sub=(10, 1, 1), bruit=.03, faces="zYy", graine=5.0, uvd=(12, 1), calme=au_calme)
	if merlonne:
		parapet(P, -d, d, -EP / 2 + .3, H, trous=((-1.1, 1.1),) if poste else ())
	trou = {-1: ((-d, -d + 2.0),), 1: ((d - 2.0, d),)}.get(escalier_a, ())
	parapet(P, -d, d, EP / 2 - .2, H, trous=trou, haut=.55, ep=.4, creneles=False)
	for x in (-4.6, 4.6):  # les fausses fentes d'avant, bouchées : leur tirage au sort seulement
		if poterne is None or abs(x - poterne) > 1.6:
			fente_jetee(x, 4.6, -EP / 2 - .02, -1)
	return lier(P, coulures=((H, 3.6), (4.6, 2.0)), y_sol=-3.0), P


def escalier_de_pierre(nom, sens, graine=31, voute=None):
	"""Le long du mur, côté cour. Palier de 2 m en haut, puis 13 m de marches qui descendent vers
	« sens » (en x). L'origine : le milieu du palier, au pied du mur (z = EP / 2).
	voute : le x d'un passage qui traverse l'escalier (la poterne s'ouvre dessous)."""
	R.seed(graine)
	P = Piece(nom)
	large, longueur, n = 2.6, 13.0, 30
	z, demi, cle = large / 2, 1.1, 2.9
	bas, haut = sens * (1 + longueur), sens * 1.0
	monte = lambda x: H * (1 - (abs(x) - 1.0) / longueur)
	for i in range(n):
		x0 = haut + (bas - haut) * i / n
		x1 = haut + (bas - haut) * (i + 1) / n
		y = H * (1 - i / n)
		boite(P, ((x0 + x1) / 2, y - .32, z), (abs(x1 - x0) + .05, .32, large), "moellon", desordre=.015, ton=Q(.8, 1.05), faces="xXYZ")
	coupes = [haut + (bas - haut) * i / 12 for i in range(13)]
	if voute is not None:  # la joue s'arrête net au bord du passage
		coupes = sorted([x for x in coupes if abs(x - voute) > demi + .35] + [voute - demi, voute + demi], key=abs)
	for x0, x1 in zip(coupes, coupes[1:]):  # la joue, du côté de la cour
		y, dessous = monte((x0 + x1) / 2) - .1, -1.0
		if voute is not None and abs((x0 + x1) / 2 - voute) < demi:
			dessous = cle
		boite(P, ((x0 + x1) / 2, dessous, large - .1), (abs(x1 - x0), y - dessous, .2), "pierre", sub=(1, max(1, round((y - dessous) / 1.1)), 1), bruit=.03,
			graine=4.0, faces="ZYy", uvd=(x0 + 30, dessous), calme=lambda p: .6)
	boite(P, (0, -1.0, z), (2.0, H + 1.0 - .3, large), "pierre", sub=(2, 9, 2), bruit=.03, faces="xXZ")
	boite(P, (0, H - .3, z), (2.1, .3, large + .1), "moellon", sub=(2, 1, 2), desordre=.02, faces="xXZY")
	boite(P, (0, H - .02, large - .12), (2.0, .75, .3), "pierre", sub=(2, 1, 1), desordre=.03, faces="xXzZY", mousse=.2)
	P.choc("CollisionPalier", (0, H / 2, z), (2.0, H, large))
	P.choc("CollisionGarde", (0, H + .37, large - .12), (2.0, .75, .3))
	coin = lambda *L: [(x, y, z_) for x, y in L for z_ in (0, large)]
	if voute is None:
		P.choc_plein("CollisionMarches", coin((haut, H), (haut, -.6), (bas + sens * .15, -.1), (bas + sens * .15, -.6)))
		return lier(P, coulures=((H, 3.0),)), P
	pres, loin = voute - sens * demi, voute + sens * demi  # le bord d'en haut, le bord d'en bas
	for s in (-1, 1):
		boite(P, (voute + s * (demi + .02), -.1, z), (.04, cle + .1, large), "moellon", faces="x" if s > 0 else "X", sub=(1, 3, 3), ton=.6)
		montants(P, voute, demi, 0, cle - .5, large - .1, .45, (.35, .5))
	boite(P, (voute, cle - .02, z), (2 * demi, .04, large), "moellon", faces="y", sub=(2, 1, 2), ton=.5)
	boite(P, (voute, cle - .5, large - .05), (2 * demi + 1.1, .55, .4), "pierre", sub=(4, 1, 1), desordre=.03, faces="xXyYZ")
	boite(P, (voute, -.08, z), (2 * demi, .08, large + .3), "moellon", faces="Y", ton=.8)
	P.choc_plein("CollisionMarchesHaut", coin((haut, H), (haut, -.6), (pres, monte(pres)), (pres, -.6)))
	P.choc_plein("CollisionMarchesVoute", coin((pres, monte(pres)), (pres, cle - .5), (loin, monte(loin)), (loin, cle - .5)))
	P.choc_plein("CollisionMarchesBas", coin((loin, monte(loin)), (loin, -.6), (bas + sens * .15, -.1), (bas + sens * .15, -.6)))
	return lier(P, coulures=((H, 3.0),)), P


# La salle des tours de la porte, à la hauteur du chemin de ronde. PROVISOIRE : mesures à juger en jeu.
SALLE_X, SALLE_Z, SALLE_H = 1.3, (-1.75, 1.4), 2.7  # sa demi-largeur, son devant et son fond, sa hauteur
PORTE_SALLE = (.1, 1.3, 2.3)                         # sa porte, côté passage : de z à z, et sa hauteur


def _tour_de_porte(graine, s):
	"""s : le côté de la grande porte où elle est (-1 ou 1). Au niveau du chemin de ronde, une salle : on y entre par
	le dessus de la porte, et l'on tire par deux meurtrières, devant (vers l'armée) et de flanc (le long du mur)."""
	R.seed(graine)
	P = Piece("tour")
	X, Z, haut = 4.0, AVANCEE + .8, H + 4.2
	fut(P, (0, -SOUS, 0), X, Z, SOUS + haut, .2, base=0)
	boite(P, (0, -SOUS, -.1), (X + .4, SOUS + 1.4, Z + .5), "moellon", sub=(5, 5, 6), bruit=.12, fruit=.1, faces="xXzY", taille=.9, uvd=(0, 0))
	for y in (2.6, 6.4, 10.4):  # les fausses fentes d'avant : leur tirage au sort seulement
		fente_jetee(0, y, -Z / 2 + .06 + .012 * (y + SOUS), -1)
	etais(P, X + .9, Z + .9, X - .3, Z - .3, haut)
	hourd(P, X + .9, Z + .9, haut, 2.2)
	toit(P, (0, haut + 2.15, 0), max(X, Z) / 2 + .8, 5.4, k=6)
	etat = R.getstate()
	(a, b), x, rentre = SALLE_Z, SALLE_X, .2 * (H + 1 + SOUS) / (SOUS + haut)  # le fruit, à hauteur de tir
	salle_creuse(P, -x, x, H, H + SALLE_H, a, b)
	devant = Matrix.Translation((0, H, a)) @ tourne_y(math.pi)
	flanc = Matrix.Translation((s * x, H, -.4)) @ tourne_y(s * math.pi / 2)
	cote = Matrix.Translation((-s * x, H, (PORTE_SALLE[0] + PORTE_SALLE[1]) / 2)) @ tourne_y(-s * math.pi / 2)
	meurtriere_ouverte(P, devant, Z / 2 - rentre - (-a) + .02)
	meurtriere_ouverte(P, flanc, X / 2 - rentre - x + .02)
	porte_percee(P, cote, (PORTE_SALLE[1] - PORTE_SALLE[0]) / 2, PORTE_SALLE[2], X / 2 - x + .1)
	R.setstate(etat)
	P.choc("CollisionTour", (0, (H - SOUS) / 2, 0), (X, H + SOUS, Z))
	P.choc("CollisionTour", (0, (H + SALLE_H + haut) / 2, 0), (X, haut - H - SALLE_H, Z))
	chocs_perces(P, devant, "CollisionTour", -X / 2, X / 2, 0, SALLE_H, Z / 2 - rentre + a + .02, [0])  # jusqu'à la face, pas plus
	P.choc("CollisionTour", (0, H + SALLE_H / 2, (b + Z / 2) / 2), (X, SALLE_H, Z / 2 - b))
	cotes = sorted((-s * (a + .4), -s * (b + .4)))  # le flanc, de a à b, dans le repère de sa meurtrière
	chocs_perces(P, flanc, "CollisionTour", cotes[0], cotes[1], 0, SALLE_H, X / 2 - rentre - x + .02, [0])
	for z0, z1, y0 in ((a, PORTE_SALLE[0], H), (PORTE_SALLE[1], b, H), (PORTE_SALLE[0], PORTE_SALLE[1], H + PORTE_SALLE[2])):
		P.choc("CollisionTour", (-s * (x + X / 2) / 2, (y0 + H + SALLE_H) / 2, (z0 + z1) / 2), (X / 2 - x, H + SALLE_H - y0, z1 - z0))
	return P


def grande_porte(nom="porte"):
	R.seed(41)
	P = Piece(nom)
	demi, naissance, d = PASSAGE / 2, 3.2, L / 2
	z0, z1 = -EP / 2 - AVANCEE + 1.0, EP / 2  # le devant et le derrière du passage
	for s in (-1, 1):
		P.greffer(_tour_de_porte(42 + s, s), place(s * (demi + 2.0), 0, -EP / 2 - AVANCEE / 2 + .4))
		a, b = (-d, -demi - .3) if s < 0 else (demi + .3, d)
		face_de_mur(P, a, b, -SOUS, H, EP / 2, "Z")
		boite(P, (s * (demi + .02), -.1, (z0 + z1) / 2), (.04, naissance + .1, z1 - z0), "pierre", faces="x" if s > 0 else "X", sub=(1, 4, 8), bruit=.03, ton=.75)
		P.choc("CollisionCote", (s * (demi + (d - demi) / 2), (H - SOUS) / 2, 0), (d - demi, H + SOUS, EP))
	for z, sens in ((z0, -1), (z1, 1)):
		au_dessus_de_l_arche(P, z, sens, demi, naissance, CLE, H, n=12)
	arche(P, z0 - .14, z0 + .7, demi, naissance, CLE, .65, n=11)
	arche(P, z1 - .7, z1 + .14, demi, naissance, CLE, .65, n=11)
	montants(P, 0, demi, 0, naissance, z0 + .3, .9, (.4, .55))
	montants(P, 0, demi, 0, naissance, z1 - .3, .9, (.4, .55))
	voute = lambda i: (math.cos(math.pi * i / 10) * (demi + .05), naissance + math.sin(math.pi * i / 10) * (CLE - naissance + .05))
	for i in range(10):
		A, B, l = voute(i), voute(i + 1), z1 - z0
		P.face([(*A, z0 + .6), (*A, z1 - .6), (*B, z1 - .6), (*B, z0 + .6)], [(0, i * .6), (l, i * .6), (l, i * .6 + .6), (0, i * .6 + .6)], "moellon", .6)
	boite(P, (0, -.1, (z0 + z1) / 2), (PASSAGE + .2, .1, z1 - z0 + 1.0), "moellon", faces="Y", sub=(3, 1, 6), ton=.85, uvd=(0, 0))
	P.choc("CollisionSeuil", (0, -SOUS / 2, (z0 + z1) / 2), (PASSAGE, SOUS, z1 - z0 + 1.0))
	P.choc("CollisionArche", (0, (CLE + H) / 2, (z0 + z1) / 2), (PASSAGE, H - CLE, z1 - z0))
	dessus(P, -d, d, -EP / 2, EP / 2, H)
	dessus(P, -demi, demi, z0, -EP / 2, H)
	parapet(P, -demi, demi, z0 + .3, H, haut=.85)
	parapet(P, -d, d, EP / 2 - .2, H, haut=.55, ep=.4, creneles=False)
	return lier(P, coulures=((H, 3.6),), y_sol=-1.0), P


def tour_du_bout(nom="tour_du_bout"):
	"""Aux deux bouts du grand mur, prise dans la falaise."""
	R.seed(51)
	P = Piece(nom)
	X, haut = 9.0, H + 5.0
	fut(P, (0, -SOUS, 0), X, X, SOUS + haut, .3, base=0)
	boite(P, (0, -SOUS, 0), (X + .7, SOUS + 1.6, X + .7), "moellon", sub=(10, 5, 10), bruit=.14, fruit=.2, faces="xXzZY", taille=.9, uvd=(0, 0))
	for y in (3.0, 7.0, 11.0):  # les fausses fentes d'avant : leur tirage au sort seulement
		for x in (-2.2, 2.2):
			fente_jetee(x, y, -X / 2 + .06 + .017 * (y + SOUS), -1)
	boite(P, (0, haut - .5, 0), (X + .3, .5, X + .3), "pierre", sub=(9, 1, 9), bruit=.04, faces="xXzZyY", mousse=.15)
	e = X / 2 - .3
	merlons(P, -X / 2, X / 2, -e, haut - .02, .6, larg=1.2, vide=.9, haut=1.6)
	merlons(P, -X / 2, X / 2, e, haut - .02, .6, larg=1.2, vide=.9, haut=1.6)
	merlons(P, -X / 2, X / 2, -e, haut - .02, .6, larg=1.2, vide=.9, haut=1.6, axe="z")
	merlons(P, -X / 2, X / 2, e, haut - .02, .6, larg=1.2, vide=.9, haut=1.6, axe="z")
	P.choc("Collision", (0, (haut - SOUS) / 2, 0), (X, haut + SOUS, X))
	return lier(P, coulures=((haut, 5.0),), y_sol=-3.0), P


def second_mur(nom, graine, herse=False):
	"""12 m du second mur : il retient la cour haute, son dessus en est le bord."""
	R.seed(graine)
	P = Piece(nom)
	d, demi, haut = L / 2, 2.0, 4.6
	if herse:
		naissance = 3.0
		for s in (-1, 1):
			a, b = (-d, -demi - .3) if s < 0 else (demi + .3, d)
			face_de_mur(P, a, b, -1.0, H2, -EP2 / 2, "z")
			boite(P, (s * (demi + .02), -.1, 0), (.04, naissance + .1, EP2), "pierre", faces="x" if s > 0 else "X", sub=(1, 3, 3), ton=.75)
			P.choc("CollisionCote", (s * (demi + (d - demi) / 2), (H2 - 1) / 2, 0), (d - demi, H2 + 1, EP2))
			fut(P, (s * (demi + 1.5), -1.0, -EP2 / 2 - .4), 2.6, 1.8, H2 + 1.6, .1, base=0)
			P.choc("CollisionContrefort", (s * (demi + 1.5), H2 / 2, -EP2 / 2 - .4), (2.6, H2 + 2, 1.8))
		for z, sens in ((-EP2 / 2, -1), (EP2 / 2, 1)):
			au_dessus_de_l_arche(P, z, sens, demi, naissance, haut, H2, n=12)
			arche(P, z - .14 if sens < 0 else z - .6, z + .6 if sens < 0 else z + .14, demi, naissance, haut, .6, n=11)
		montants(P, 0, demi, 0, naissance, -EP2 / 2 + .2, .8, (.4, .55))
		boite(P, (0, -.1, 0), (2 * demi + .2, .1, EP2 + .6), "moellon", faces="Y", sub=(3, 1, 3), ton=.85, uvd=(0, 0))
		P.choc("CollisionArche", (0, (haut + H2) / 2, 0), (2 * demi, H2 - haut, EP2))
	else:
		face_de_mur(P, -d, d, -1.0, H2, -EP2 / 2, "z")
		boite(P, (0, -1.0, -EP2 / 2 - .2), (L, 2.4, .5), "moellon", sub=(13, 2, 1), bruit=.12, faces="zY", taille=.9, graine=9.0, uvd=(12, 0), calme=au_calme)
		P.choc("Collision", (0, (H2 - 1) / 2, 0), (L, H2 + 1, EP2))
		for s in (-1, 1):  # les fausses fentes d'avant : leur tirage au sort seulement
			fente_jetee(s * 3.4, 3.4, -EP2 / 2 - .02, -1)
	dessus(P, -d, d, -EP2 / 2, EP2 / 2, H2)
	face_de_mur(P, -d, d, H2 - 1.6, H2, EP2 / 2, "Z")
	parapet(P, -d, d, -EP2 / 2 + .3, H2, haut=.8)
	return lier(P, coulures=((H2, 3.0),)), P


def grande_salle_du_verrou(nom="salle"):
	"""La grande salle vue du dehors : 20 m de large, 34 m de long, le pignon vers -z."""
	R.seed(61)
	P = Piece(nom)
	X, Z, h = 20.0, 34.0, 9.5
	demi, naissance, cle = 2.0, 3.0, 4.8
	F = Piece("facade")
	boite(F, (0, -1.0, 0), (X, h + 1.0, .3), "pierre", sub=(21, 11, 1), bruit=.07, faces="z", graine=3.0, uvd=(0, 0))
	F.evider(volume_boite(-demi - .3, -.1, -1, demi + .3, cle + .6, 1))
	P.greffer(F, place(0, 0, -Z / 2))
	au_dessus_de_l_arche(P, -Z / 2 - .14, -1, demi, naissance, cle, cle + .62, n=12)
	arche(P, -Z / 2 - .5, -Z / 2 + .5, demi, naissance, cle, .7, n=11)
	montants(P, 0, demi, 0, naissance, -Z / 2, 1.1, (.5, .65))
	boite(P, (0, 0, -Z / 2 + .55), (2 * demi, cle, .1), "bois", faces="z", ton=.7, uvd=(0, 0))
	for i in range(5):
		poutre(P, (-demi, .5 + i * .95, -Z / 2 + .42), (demi, .5 + i * .95, -Z / 2 + .42), .16, "fer")
	for s in (-1, 1):
		boite(P, (s * X / 2, -1.0, 0), (.3, h + 1.0, Z), "pierre", sub=(1, 11, 34), bruit=.07, faces="X" if s > 0 else "x", graine=3.0, uvd=(0, 0))
		for i in range(6):
			z = -Z / 2 + 2.6 + i * (Z - 5.2) / 5
			boite(P, (s * (X / 2 + .75), -1.0, z), (1.6, h - .4, 1.3), "pierre", sub=(2, 9, 2), bruit=.05, fruit=.2, faces="xXzZY")
			if i < 5:
				fenetre_haute(P, s * (X / 2 + .16), 4.4, z + (Z - 5.2) / 10, s)
		chaines(P, (0, 0, 0), s * X / 2, -Z / 2, (-s, 1), 0, h)
	bati(P, (0, h, 0), Z, X, 8.5, 1.1, axe="z", n=12, k=6, creux=.4)
	for x in (-6.2, 6.2):
		fenetre_haute(P, x, 4.4, -Z / 2 - .1, -1, "z")
	P.choc("Collision", (0, h / 2, 0), (X, h + 2, Z))
	return lier(P, coulures=((h, 4.0),)), P


def fenetre_haute(P, x, y, z, s, axe="x"):
	"""Une fenêtre étroite, éclairée de l'intérieur (matière « braise »)."""
	M = place(x, y, z, {("x", 1): math.pi / 2, ("x", -1): -math.pi / 2, ("z", -1): math.pi}[(axe, s)])
	boite(P, (0, 0, 0), (.8, 2.6, .1), "braise", M=M @ Matrix.Translation((0, 0, .02)), faces="Z")
	for sx in (-1, 1):
		for k in range(5):
			boite(P, (0, 0, 0), (Q(.3, .45), .52, .34), "pierre", M=M @ Matrix.Translation((sx * .56, k * .54, .04)), desordre=.03, ton=Q(.8, 1.05), faces="xXYyZ")
	boite(P, (0, 0, 0), (1.6, .34, .4), "pierre", M=M @ Matrix.Translation((0, 2.62, .04)), desordre=.03, faces="xXYyZ")
	boite(P, (0, 0, 0), (1.5, .2, .46), "pierre", M=M @ Matrix.Translation((0, -.2, .04)), desordre=.03, faces="xXYyZ")
	for y_ in (.65, 1.3, 1.95):
		boite(P, (0, 0, 0), (.8, .07, .1), "fer", M=M @ Matrix.Translation((0, y_, .08)), faces="YyZ")
	boite(P, (0, 0, 0), (.07, 2.6, .1), "fer", M=M @ Matrix.Translation((0, 0, .08)), faces="xXZ")


# --- Le bois : porte, échelle, bélier, barricade --------------------------------------


def planche(nom="planche", brisee=False):
	"""Une planche de la grande porte, 0,5 m sur 5 m, le dehors vers -z. Brisée : le milieu a éclaté."""
	R.seed(71 + brisee)
	P = Piece(nom)
	if not brisee:
		boite(P, (0, 0, 0), (.5, CLE + .1, .16), "bois", sub=(1, 6, 1), desordre=.02, bruit=.012, uvd=(0, 0))
	else:
		for y0, y1, sens in ((0, 1.3, 1), (2.9, CLE + .1, -1)):
			boite(P, (0, y0, 0), (.5, y1 - y0, .16), "bois", sub=(1, 2, 1), desordre=.03, uvd=(0, y0))
			for i in range(6):  # les échardes
				x, bout = -.21 + i * .084, y1 if sens > 0 else y0
				poutre(P, (x, bout - sens * .1, Q(-.04, .04)), (x + Q(-.05, .05), bout + sens * Q(.15, .65), Q(-.02, .16)), .07, ton=1.3)
	return lier(P, rayons=12, portee=.6, humide=0), P


def battant_de_poterne(nom="poterne_battant"):
	"""La petite porte : 1,7 m sur 2,35 m, ses planches et trois bandes de fer. Le dehors vers -z."""
	R.seed(76)
	P = Piece(nom)
	for i in range(5):
		boite(P, (-.68 + i * .34, 0, 0), (.335, 2.35, .1), "bois", sub=(1, 3, 1), desordre=.012, ton=Q(.7, .95))
	for y in (.35, 1.15, 1.95):
		for z in (-.065, .065):
			boite(P, (0, y, z), (1.66, .13, .03), "fer", desordre=.008)
	for z in (-.12, .12):
		tube(P, (.6, 1.0, z), .05, .05, .16, "fer", n=7, k=1)
	return lier(P, rayons=8, portee=.4, humide=0), P


def ferrure(nom="ferrure"):
	"""Une bande de fer en travers de la porte, avec ses clous."""
	R.seed(73)
	P = Piece(nom)
	boite(P, (0, 0, 0), (PASSAGE + .1, .22, .05), "fer", desordre=.01)
	for i in range(8):
		boite(P, (-PASSAGE / 2 + .25 + i * .5, .05, -.04), (.12, .12, .06), "fer", desordre=.02)
	return lier(P, rayons=8, portee=.3, humide=0), P


def etai(nom="etai"):
	"""Une grosse poutre en biais, avec sa cale : elle pousse la porte depuis la cour."""
	R.seed(74)
	P = Piece(nom)
	poutre(P, (0, 0, 3.0), (0, 2.6, .1), .3)
	boite(P, (0, 0, 3.05), (.9, .3, .4), "bois", desordre=.03)
	boite(P, (0, 2.35, .08), (.9, .5, .12), "bois", desordre=.02)
	return lier(P, rayons=10, portee=.8, humide=0), P


def echelle(nom="echelle"):
	"""14,8 m, ses pieds à l'origine, debout. En haut, deux crochets de fer."""
	R.seed(81)
	P = Piece(nom)
	h = 14.8
	for s in (-1, 1):
		k = 5
		for i in range(k):
			decale = lambda y: s * (.52 - .08 * y / h) + .03 * math.sin(y * 1.3 + s)
			y0, y1 = h * i / k, h * (i + 1) / k
			poutre(P, (decale(y0), y0, 0), (decale(y1), y1 + .06, 0), .13)
		poutre(P, (s * .44, h - .3, 0), (s * .44, h + .12, .5), .08, "fer")
		poutre(P, (s * .44, h + .12, .5), (s * .44, h - .35, .62), .07, "fer")
	n = 34
	for i in range(n):
		y = .35 + i * (h - .6) / (n - 1)
		poutre(P, (-.56, y + Q(-.03, .03), 0), (.54, y + Q(-.03, .03), 0), .07, ton=Q(.8, 1.2))
	return lier(P, rayons=8, portee=.5, humide=0), P


def roue(P, x, z, r=.62):
	M = place(x, r, z, math.pi / 2)
	for i in range(14):
		a, b = 2 * math.pi * i / 14, 2 * math.pi * (i + 1) / 14
		p = lambda t, ray, zz: M @ Vector((math.cos(t) * ray, math.sin(t) * ray, zz))
		for z0, sens in ((-.11, -1), (.11, 1)):
			f = [p(a, .1, z0), p(a, r, z0), p(b, r, z0), p(b, .1, z0)]
			P.face(f if sens > 0 else f[::-1], [(0, 0), (.6, 0), (.6, .27), (0, .27)], "bois", Q(.7, 1))
		P.face([p(a, r, -.11), p(b, r, -.11), p(b, r, .11), p(a, r, .11)], [(0, 0), (.3, 0), (.3, .2), (0, .2)], "fer", 1)


def chassis_du_belier(nom="belier"):
	"""L'abri roulant : 8 m de long, un toit de grosses planches et de peaux. L'avant vers +z, vers la porte."""
	R.seed(91)
	P = Piece(nom)
	X, Z, h = 3.0, 8.0, 2.5
	for s in (-1, 1):
		poutre(P, (s * X / 2, .75, -Z / 2), (s * X / 2, .75, Z / 2), .3)
		for i in range(5):
			z = -Z / 2 + .3 + i * (Z - .6) / 4
			poutre(P, (s * X / 2, .7, z), (s * X / 2, h, z), .22)
			poutre(P, (s * X / 2, h - .1, z), (0, h + 1.6, z), .2)
		poutre(P, (s * X / 2, h, -Z / 2 - .2), (s * X / 2, h, Z / 2 + .2), .24)
		for z in (-2.9, 0, 2.9):
			roue(P, s * (X / 2 + .28), z)
		n = 20
		for i in range(n):  # les planches du toit, irrégulières
			z = -Z / 2 - .3 + (i + .5) * (Z + .6) / n
			a, b = Vector((s * (X / 2 + .45), h - .35, z)), Vector((s * -.02, h + 1.75, z))
			M = Matrix.Translation(a) @ Vector((0, 1, 0)).rotation_difference((b - a).normalized()).to_matrix().to_4x4()
			boite(P, (0, 0, 0), (.1, (b - a).length + Q(-.1, .05), (Z + .6) / n * .97), "bois", M=M, desordre=.02, ton=Q(.55, .95))
		for i in range(3):  # des peaux mouillées jetées dessus
			z = -2.6 + i * 2.6 + Q(-.2, .2)
			a, b = Vector((s * (X / 2 + .5), h - .45, z)), Vector((s * .02, h + 1.85, z))
			M = Matrix.Translation(a) @ Vector((0, 1, 0)).rotation_difference((b - a).normalized()).to_matrix().to_4x4()
			boite(P, (0, 0, 0), (.07, (b - a).length * .95, 2.3), "bois", M=M, sub=(1, 4, 4), bruit=.09, taille=.6, ton=.42)
	poutre(P, (0, h + 1.62, -Z / 2 - .3), (0, h + 1.62, Z / 2 + .3), .22)
	for z in (-2.2, 2.2):
		for s in (-1, 1):
			poutre(P, (0, h + 1.4, z), (s * .4, 1.75, z), .06, "fer")
	return lier(P, rayons=14, portee=1.6, humide=.2), P


def tronc_du_belier(nom="belier_tronc"):
	"""Le tronc ferré, pendu dans l'abri : il se balance. L'avant vers +z."""
	R.seed(92)
	P = Piece(nom)
	T = Piece("tronc")
	tube(T, (0, 0, 0), .42, .36, 7.4, "bois", n=10, k=6, bruit=.05, taille=.7)
	for y in (1.2, 3.6, 5.6):
		tube(T, (0, y, 0), .45, .44, .22, "fer", n=10, k=1)
	tube(T, (0, 7.0, 0), .46, .5, .5, "fer", n=8, k=1, bruit=.02)
	tube(T, (0, 7.5, 0), .5, .1, .75, "fer", n=8, k=2)
	P.greffer(T, Matrix.Translation((0, 1.55, -3.9)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
	return lier(P, rayons=10, portee=.8, humide=0), P


def barricade(nom="barricade"):
	R.seed(95)
	P = Piece(nom)
	for i in range(7):
		x = -2.7 + i * .9
		poutre(P, (x + Q(-.2, .2), 0, .5), (x + Q(-.3, .3), 1.9, -.7), .17)
	for y, z in ((.35, .25), (.9, -.1), (1.35, -.4)):
		poutre(P, (-3.1, y, z), (3.1, y + Q(-.1, .1), z), .22)
	for x, r in ((-2.2, .5), (-.7, .45), (1.0, .52), (2.4, .46)):
		tonneau_simple(P, x, .1, 1.0 + Q(-.1, .2), r, 1.2)
	for i in range(5):
		boite(P, (-2.4 + i * 1.2, .9 + Q(0, .3), -.35), (1.3, .5, .1), "bois", tourne=Q(-.2, .2), desordre=.06, ton=Q(.6, 1))
	P.choc("Collision", (0, .95, .2), (6.2, 1.9, 1.9))
	return lier(P, rayons=12, portee=1.2, humide=.2), P


def tonneau_simple(P, x, y, z, r, h):
	for bas, r0, r1 in ((0, .84, 1), (.5, 1, .84)):
		tube(P, (x, y + bas * h, z), r * r0, r * r1, h / 2, "bois", n=10, k=1, ton=Q(.7, 1))
	rond = [(x + math.sin(math.pi * i / 5) * r * .84, y + h - .04, z + math.cos(math.pi * i / 5) * r * .84) for i in range(10)]
	P.face(rond, [(p[0], p[2]) for p in rond], "bois", .8)
	for v in (.12, .82):
		tube(P, (x, y + v * h, z), r * .95, r * .95, .07, "fer", n=10, k=1)


def herse(nom="herse"):
	R.seed(97)
	P = Piece(nom)
	for i in range(9):
		x = -1.9 + i * .475
		poutre(P, (x, 0, 0), (x, 4.7, 0), .11, "fer")
	for i in range(8):
		poutre(P, (-2.0, .35 + i * .58, .05), (2.0, .35 + i * .58, .05), .09, "fer")
	P.choc("Collision", (0, 2.35, 0), (4.0, 4.7, .3))
	return lier(P, rayons=6, portee=.3, humide=0), P


def pierre_a_jeter(nom="bloc"):
	R.seed(98)
	P = Piece(nom)
	boite(P, (0, 0, 0), (.9, .75, .8), "pierre", sub=(3, 3, 3), bruit=.16, taille=.5, desordre=.12)
	return lier(P, rayons=8, portee=.4, humide=.3), P


def gravats(nom, graine, large, haut):
	"""Un tas de pierres tombées : gros blocs dessous, petits dessus."""
	R.seed(graine)
	P = Piece(nom)
	for i in range(46):
		r = R.random() ** .7
		a = Q(0, 2 * math.pi)
		x, z = math.cos(a) * r * large / 2, math.sin(a) * r * large / 2
		t = Q(.5, 1.5) * (1.15 - .5 * r)
		y = haut * (1 - r) ** 1.3 * Q(.55, 1.0) - .35
		M = place(x, y, z, Q(0, 3)) @ Matrix.Rotation(Q(-.6, .6), 4, "X") @ Matrix.Rotation(Q(-.6, .6), 4, "Z")
		boite(P, (0, 0, 0), (t * Q(.8, 1.5), t * .7, t), "pierre", M=M, desordre=.12 * t, ton=Q(.7, 1.1), uvd=(Q(0, 3), Q(0, 3)))
	n = 10
	cercle = [(math.cos(2 * math.pi * i / n) * large / 2, -.3, math.sin(2 * math.pi * i / n) * large / 2) for i in range(n)]
	P.choc_plein("CollisionTas", cercle + [(c[0] * .25, haut * .72, c[2] * .25) for c in cercle])
	return lier(P, rayons=12, portee=1.5), P


def brasero(nom="brasero"):
	"""Une corbeille de fer sur trois pieds, pleine de braises. La flamme se pose à 0,95 m."""
	R.seed(111)
	P = Piece(nom)
	for i in range(3):
		a = 2 * math.pi * i / 3 + .3
		poutre(P, (math.sin(a) * .5, 0, math.cos(a) * .5), (math.sin(a) * .24, .95, math.cos(a) * .24), .07, "fer")
	n = 10
	rond = lambda r: [(math.sin(2 * math.pi * i / n) * r, math.cos(2 * math.pi * i / n) * r) for i in range(n)]
	for y, r in ((.62, .30), (.80, .39), (.98, .46)):
		tube(P, (0, y, 0), r, r, .05, "fer", n=n, k=1)
	for (x, z), (u, w) in zip(rond(.30), rond(.46)):
		poutre(P, (x, .62, z), (u, 1.02, w), .04, "fer")
	tube(P, (0, .58, 0), .22, .30, .06, "fer", n=n, k=1)
	for i in range(16):
		a, r = Q(0, 6.28), Q(0, .3)
		boite(P, (math.sin(a) * r, .64 + Q(0, .2), math.cos(a) * r), (Q(.14, .24),) * 3, "braise", desordre=.05, tourne=Q(0, 3))
	for i in range(5):
		a = Q(0, 6.28)
		poutre(P, (math.sin(a) * .3, .72, math.cos(a) * .3), (math.sin(a + 2.6) * .3, 1.02, math.cos(a + 2.6) * .3), .09, ton=.35)
	P.choc("Collision", (0, .5, 0), (.8, 1.0, .8))
	return lier(P, rayons=8, portee=.4, humide=0), P


def torche(nom="torche"):
	"""Accrochée au mur, qui est à 0,45 m derrière elle (vers -z). La flamme est à l'origine."""
	R.seed(112)
	P = Piece(nom)
	poutre(P, (0, -.62, -.24), (0, -.06, 0), .075, ton=.6)
	poutre(P, (0, -.5, -.45), (0, -.42, -.12), .04, "fer")
	poutre(P, (0, -.25, -.45), (0, -.22, -.06), .035, "fer")
	boite(P, (0, -.62, -.43), (.12, .48, .04), "fer", desordre=.01)
	tube(P, (0, -.12, 0), .055, .085, .14, "fer", n=7, k=1)
	boite(P, (0, -.04, 0), (.1, .06, .1), "braise", desordre=.02)
	return lier(P, rayons=6, portee=.3, humide=0), P


def chaudron(nom="chaudron"):
	"""Une marmite de fer noirci, pendue par son anse au crochet d'un trépied, sur un lit de braises :
	l'huile. Parois épaisses, fond et dedans : elle se voit pleine de tous les côtés. Deux maillages
	dans le même fichier : « chaudron » (le trépied, le feu) et « chaudron_marmite », qui bascule
	seule vers le dehors (-z) autour de x, à la hauteur du crochet (preparatifs.gd). Le fer est
	« acier » : sa matière à lui, fer_noirci.tres (dans le .import), pas l'image du bois."""
	R.seed(113)
	P = Piece(nom)
	sommet = 2.05
	for i in range(3):  # trois perches liées en haut, un pied côté cour, deux vers le dehors
		a = math.pi * (.0 + 2 * i / 3)
		pied = Vector((math.sin(a) * .95, 0, math.cos(a) * .95))
		haut = Vector((0, sommet, 0))
		poutre(P, pied, haut + (haut - pied) * .1, .075, ton=Q(.6, .8))
	for i in range(3):  # la corde qui les lie
		tube(P, (0, sommet - .12 + i * .045, 0), .07, .07, .035, "corde", n=8, k=1)
	poutre(P, (0, sommet - .05, 0), (0, 1.62, 0), .022, "acier", ton=.8)  # la chaîne
	for k in range(5):
		y = sommet - .12 - k * .09
		boite(P, (0, y, 0), (.05 if k % 2 else .012, .07, .012 if k % 2 else .05), "acier", ton=.8)
	poutre(P, (0, 1.62, 0), (.045, 1.54, 0), .024, "acier", ton=.8)  # le crochet
	poutre(P, (.045, 1.54, 0), (0, 1.49, 0), .024, "acier", ton=.8)
	for i in range(5):  # les bûches, en étoile, et leurs braises
		a = 2 * math.pi * i / 5 + Q(-.2, .2)
		poutre(P, (math.sin(a) * .42, .05, math.cos(a) * .42), (math.sin(a) * .06, .1, math.cos(a) * .06), .09, ton=.3)
	for i in range(9):
		a, r = Q(0, 6.28), Q(0, .2)
		boite(P, (math.sin(a) * r, 0, math.cos(a) * r), (Q(.08, .15),) * 3, "braise", desordre=.03, tourne=Q(0, 3))
	for i in range(10):  # des pierres autour du feu : le chemin de ronde ne brûle pas
		a = 2 * math.pi * i / 10
		boite(P, (math.sin(a) * .55, 0, math.cos(a) * .55), (.2, .12, .16), "pierre", desordre=.03, tourne=a, bruit=.02)
	P.choc("Collision", (0, .6, 0), (1.15, 1.2, 1.15))
	trepied = lier(P, rayons=8, portee=.4, humide=0)

	M = Piece(nom + "_marmite")
	bas = .34
	dehors = [(0, bas), (.18, bas + .006), (.33, bas + .05), (.44, bas + .15), (.49, bas + .30), (.485, .80), (.455, .87),
		(.47, .90), (.53, .915), (.535, .95)]
	dedans = [(.46, .95), (.445, .91), (.43, .87), (.45, .80), (.455, bas + .30), (.41, bas + .17), (.31, bas + .095),
		(.17, bas + .06), (0, bas + .055)]
	tourner(M, (0, 0, 0), dehors + dedans, "acier", n=22)
	for s in (-1, 1):  # les oreilles, où passe l'anse
		boite(M, (s * .55, .86, 0), (.08, .08, .07), "acier", desordre=.006, ton=.85)
	n = 10
	arc = [(-.56 * math.cos(math.pi * k / n), .9 + .6 * math.sin(math.pi * k / n)) for k in range(n + 1)]
	for (x0, y0), (x1, y1) in zip(arc, arc[1:]):
		poutre(M, (x0, y0, 0), (x1, y1, 0), .024, "acier", ton=.8)
	for k in range(3):  # trois pieds courts sous le ventre
		a = 2 * math.pi * k / 3 + .5
		poutre(M, (math.sin(a) * .28, bas + .04, math.cos(a) * .28), (math.sin(a) * .33, bas - .1, math.cos(a) * .33), .05, "acier", ton=.75)
	marmite = lier(M, rayons=10, portee=.5, humide=0)
	P.morceaux = [trepied, marmite]
	return trepied, P


# --- Ce que la nuit laisse par terre -----------------------------------------------------
# De petites pièces sans collision, posées par dizaines (traces.gd). Ce qui se plante a sa pointe
# à l'origine et monte ; ce qui se couche est à plat, son dessus vers +y.

def epee(nom="epee"):
	R.seed(121)
	P = Piece(nom)
	for s in (-1, 1):  # une lame à arête : deux pentes de chaque côté
		for a in (-1, 1):
			f = [(0, 0, 0), (a * .032, .09, 0), (a * .036, .78, 0), (0, .78, s * .009)]
			P.face(f if a * s < 0 else f[::-1], [(0, 0), (.1, .1), (.1, .8), (0, .8)], "fer", 1.15)
	poutre(P, (-.13, .79, 0), (.13, .79, 0), .035, "fer", ton=.7)
	poutre(P, (0, .79, 0), (0, .95, 0), .032, ton=.45)
	boite(P, (0, .94, 0), (.055, .05, .055), "fer", desordre=.006, ton=.7)
	return lier(P, rayons=4, portee=.2, humide=0), P


def hampe(P, y0, y1, courbe=.0):
	k = 3
	at = lambda i: (courbe * math.sin(math.pi * i / k), y0 + (y1 - y0) * i / k, 0)
	for i in range(k):
		poutre(P, at(i), at(i + 1), .036, ton=.75)


def fer_de_lance(P):
	for s in (-1, 1):
		for a in (-1, 1):
			f = [(0, 0, 0), (a * .045, .20, 0), (0, .34, s * .018)]
			P.face(f if a * s < 0 else f[::-1], [(0, 0), (.1, .2), (0, .34)], "fer", 1.1)


def lance(nom="lance", brisee=False):
	R.seed(122)
	P = Piece(nom)
	fer_de_lance(P)
	hampe(P, .28, 1.0 if brisee else 2.3, .015)
	if brisee:
		for i in range(4):  # les éclats
			poutre(P, (Q(-.012, .012), .97, Q(-.012, .012)), (Q(-.05, .05), Q(1.06, 1.2), Q(-.05, .05)), .014, ton=1.3)
	return lier(P, rayons=4, portee=.2, humide=0), P


def bouclier(nom="bouclier", fendu=False):
	"""Des planches, un cercle de fer, une bosse. Fendu : il en reste un peu plus de la moitié."""
	R.seed(123)
	P = Piece(nom)
	r, n = .46, 7
	for i in range(n):
		x = -r + (i + .5) * 2 * r / n
		demi = math.sqrt(max(r * r - x * x, .02))
		z0, z1 = -demi, demi
		if fendu:
			if i > 4:
				continue
			if i > 2:
				z0 += Q(.1, .4)
		boite(P, (x, .03 - .05 * abs(x) / r, (z0 + z1) / 2), (2 * r / n * .96, .025, z1 - z0), "bois", desordre=.008, ton=Q(.55, .95))
	tour = 14
	for i in range(tour):
		if fendu and i in (0, 1, 2, 3):
			continue
		a, b = 2 * math.pi * i / tour, 2 * math.pi * (i + 1) / tour
		p = lambda t: (math.sin(t) * r, .015, math.cos(t) * r)
		poutre(P, p(a), p(b), .035, "fer", ton=.8)
	tube(P, (0, .05, 0), .11, .03, .07, "fer", n=8, k=2)
	return lier(P, rayons=5, portee=.25, humide=0), P


def fleche(nom="fleche"):
	"""Plantée : la pointe est sous le sol."""
	R.seed(124)
	P = Piece(nom)
	poutre(P, (0, -.06, 0), (0, .74, 0), .016, ton=1.1)
	for a in (0, math.pi / 2):  # l'empennage, vu des deux côtés
		x, z = math.cos(a) * .04, math.sin(a) * .04
		f = [(-x, .56, -z), (x, .56, z), (x, .72, z), (-x, .72, -z)]
		for g in (f, f[::-1]):
			P.face(g, [(0, 0), (.1, 0), (.1, .2), (0, .2)], "bois", 1.7)
	return lier(P, rayons=4, portee=.2, humide=0), P


def casque(nom="casque"):
	R.seed(125)
	P = Piece(nom)
	for y0, r0, r1, h in ((0, .125, .13, .08), (.08, .13, .10, .09), (.17, .10, .02, .06)):
		tube(P, (0, y0, 0), r0, r1, h, "fer", n=10, k=1)
		tube(P, (0, y0, 0), r0 - .006, r1 - .006, h, "fer", n=10, k=1, ton=.4, dehors=False)
	boite(P, (0, -.08, .13), (.03, .14, .012), "fer")
	return lier(P, rayons=5, portee=.2, humide=0), P


PIECES = {
	"mur_a": lambda: pan_de_mur("mur_a", 11),
	"mur_b": lambda: pan_de_mur("mur_b", 12, escalier_a=-1),
	"mur_poste": lambda: pan_de_mur("mur_poste", 13, poste=True),
	"mur_poste_escalier": lambda: pan_de_mur("mur_poste_escalier", 14, poste=True, escalier_a=1),
	"mur_poterne": lambda: pan_de_mur("mur_poterne", 15, escalier_a=1, poterne=0.0),
	"escalier_droite": lambda: escalier_de_pierre("escalier_droite", 1),
	"escalier_gauche": lambda: escalier_de_pierre("escalier_gauche", -1),
	"escalier_poterne": lambda: escalier_de_pierre("escalier_poterne", -1, voute=-5.0),
	"porte": grande_porte,
	"tour_du_bout": tour_du_bout,
	"second_mur": lambda: second_mur("second_mur", 21),
	"second_mur_herse": lambda: second_mur("second_mur_herse", 22, True),
	"salle": grande_salle_du_verrou,
	"planche": planche,
	"planche_brisee": lambda: planche("planche_brisee", True),
	"ferrure": ferrure,
	"poterne_battant": battant_de_poterne,
	"etai": etai,
	"echelle": echelle,
	"belier": chassis_du_belier,
	"belier_tronc": tronc_du_belier,
	"barricade": barricade,
	"herse": herse,
	"bloc": pierre_a_jeter,
	"brasero": brasero,
	"torche": torche,
	"chaudron": chaudron,
	"gravats_grand": lambda: gravats("gravats_grand", 101, 9.0, 3.4),
	"gravats_petit": lambda: gravats("gravats_petit", 102, 4.5, 1.4),
	"epee": epee,
	"lance": lance,
	"lance_brisee": lambda: lance("lance_brisee", True),
	"bouclier": bouclier,
	"bouclier_fendu": lambda: bouclier("bouclier_fendu", True),
	"fleche": fleche,
	"casque": casque,
}


def ecrire_les_chocs(P):
	liste = []
	for c in P.chocs:
		if "points" in c:
			liste.append({"nom": c["nom"], "points": [[round(a, 3) for a in p] for p in c["points"]]})
		else:
			liste.append({"nom": c["nom"], "milieu": [round(a, 3) for a in c["milieu"]], "taille": [round(a, 3) for a in c["taille"]],
				"angle": round(c["angle"], 4)})
	with open(os.path.join(SORTIE, P.nom + ".json"), "w") as fichier:
		json.dump(liste, fichier, separators=(",", ":"))
	# Les meurtrières : forteresse.gd en fait des Marker3D « Meurtriere* » (au sol, au bord de l'ébrasement ; vers le dehors).
	chemin = os.path.join(SORTIE, P.nom + "_meurtrieres.json")
	if P.meurtrieres:
		with open(chemin, "w") as fichier:
			json.dump([{"lieu": [round(a, 3) for a in lieu], "vers": [round(a, 3) for a in vers]} for lieu, vers in P.meurtrieres],
				fichier, separators=(",", ":"))
	elif os.path.exists(chemin):
		os.remove(chemin)


if __name__ == "__main__":
	os.makedirs(SORTIE, exist_ok=True)
	for nom, fabriquer in PIECES.items():
		if sys.argv[1:] and nom not in sys.argv[1:]:
			continue
		vider()
		maille, piece = fabriquer()
		ecrire_les_chocs(piece)
		print("   ", sortir(maille, SORTIE, getattr(piece, "morceaux", None)), "Ko", flush=True)
