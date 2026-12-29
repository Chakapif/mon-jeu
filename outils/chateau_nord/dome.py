"""dome.py : une tour du dôme (dome_magique.gd la pose quatre fois), dans la pierre du château.

Mesures à garder, lues par scenes/tour_du_dome.tscn : la porte est vers +z, son cadre à
z = 8,07 ; rien en deçà de 5,9 m de l'axe ; la terrasse à 33,6 m, entre six murs droits qui
se rejoignent à 6,65 m de l'axe ; le haut des merlons à 36 m, aux six coins. Le cristal reste celui du jeu.
Aucun cordon où se tenir debout (pente de plus de 45°), et rien qui dépasse au bord du parapet :
une lèvre de 2 cm arrête le héros qui saute.
"""
from tours import *

TERRASSE, PARAPET, SOMMET, COIN = 33.6, 34.8, 36.0, 6.65
SEUIL = 1.2


def tour_du_dome(nom="tour_du_dome", graine=61):
	R.seed(graine)
	P = Piece(nom)
	r, n, h = 6.75, 32, 30.3
	tube(P, (0, 0, 0), r + .4, r, h, "pierre", n=n, k=26, bruit=.07)
	tube(P, (0, -.8, 0), r + 1.35, r + .62, 3.8, "moellon", n=n, k=3, bruit=.12, taille=.9)
	tube(P, (0, 3.0, 0), r + .62, r + .3, .36, "moellon", n=n, k=1)
	for y in (12.2, 20.4):
		tube(P, (0, y, 0), r + .36, r + .36, .4, "pierre", n=n, k=1, ton=.85)
		tube(P, (0, y + .4, 0), r + .36, r + .1, .3, "pierre", n=n, k=1, mousse=.4)
	for a, y in ((62, 6.4), (118, 9.6), (180, 6.0), (236, 9.2), (298, 6.8), (32, 15.6), (150, 16.4), (270, 15.2)):
		t = math.radians(a)
		e = r + .43 - .4 * y / h
		cadre_de_fente(P, place(math.sin(t) * e, y, math.cos(t) * e, t), 1.7, .32)
	_galerie(P, r, 22.7)
	_couronne(P, r, h)
	_entree_de_la_tour(P)
	return lier(P, rayons=14, coulures=((h, 5.0), (20.4, 2.2), (12.2, 2.2))), P


def _galerie(P, r, y, haut=2.4, n=16):
	"""Une galerie de bois tout autour, sous un toit d'ardoise appuyé au fût."""
	G = r + 1.15
	bord = lambda i, h, f=0.0: Vector((math.sin(2 * math.pi * i / n) * (G + f), h, math.cos(2 * math.pi * i / n) * (G + f)))
	for i in range(n):
		poutre(P, bord(i, y - .2), bord(i, y + haut), .24)
		poutre(P, bord(i, y), bord(i + 1, y), .28)
		poutre(P, bord(i, y + haut), bord(i + 1, y + haut), .22)
		poutre(P, bord(i, y - 1.9, -1.1), bord(i, y - .1, -.05), .22)
		poutre(P, bord(i, y - .14, -1.2), bord(i, y - .14, .25), .22)
		a, b = bord(i, 0), bord(i + 1, 0)
		d = b - a
		for k in range(7):
			c, bas = a.lerp(b, (k + .5) / 7), Q(-.24, .02)
			fendue = k in (3, 4) and i % 2
			for y0, y1 in ((bas, 1.2), (1.55, haut)) if fendue else ((bas, haut),):
				boite(P, (c.x, y + y0, c.z), (d.length / 7 * .97, y1 - y0, .07), "bois", tourne=math.atan2(d.x, d.z) - math.pi / 2,
					ton=Q(.62, 1.05), faces="xXZ" + ("Yy" if fendue else "y"))
	tourner(P, (0, y - .05, 0), [(r - .1, 0), (G, 0)], "bois", n=n, ton=.5)
	t = y + haut
	tourner(P, (0, t, 0), [(r - .1, .15), (G + .75, -.2)], "bois", n=n, ton=.4)
	toit_ = [(G + .75, -.2), (G + .1, .22), (G - .55, .95), (r - .05, 2.5)]
	g = Q(0, 50)
	debut = len(P.points)
	tourner(P, (0, t, 0), toit_, "ardoise", n=2 * n)
	for i in range(debut, len(P.points)):
		P.points[i] = P.points[i] + bosse(P.points[i], .05, 1.1, g)
	tube(P, (0, t + 2.35, 0), r + .28, r + .1, .3, "pierre", n=2 * n, k=1, ton=.85, mousse=.3)


def _couronne(P, r, h):
	G, n = 8.3, 36
	for i in range(26):
		a = 2 * math.pi * i / 26
		for y, e in ((h - 1.25, .6), (h - .65, 1.15)):
			boite(P, (math.sin(a) * (r - .2 + e / 2), y, math.cos(a) * (r - .2 + e / 2)), (.6, .66, e + .2), "pierre", tourne=a, desordre=.04, ton=Q(.8, 1), faces="xXZy")
	tube(P, (0, h, 0), G, G, PARAPET - h, "pierre", n=n, k=4, bruit=.05, bord_net=True)
	tourner(P, (0, h, 0), [(r - .1, 0), (G, 0)], "pierre", n=n, ton=.6)
	six = [(math.sin(math.pi * i / 3) * COIN, math.cos(math.pi * i / 3) * COIN) for i in range(7)]
	for (ax, az), (bx, bz) in zip(six, six[1:]):
		f = [(0, TERRASSE, 0), (ax, TERRASSE, az), (bx, TERRASSE, bz)]
		P.face(f, [(p[0], p[2]) for p in f], "moellon", .85)
		p = lambda i, j: (bx + (ax - bx) * i / 6, TERRASSE + (PARAPET - TERRASSE) * j, bz + (az - bz) * i / 6)
		P.grille(p, lambda i, j: (COIN * i / 6, 1.2 * j), 6, 1, "pierre")
	for i in range(n):  # le dessus du parapet, des six murs droits du dedans au rond du dehors
		pts = []
		for q in (i, i + 1):
			a = 2 * math.pi * q / n
			k = COIN * math.cos(math.pi / 6) / math.cos((a % (math.pi / 3)) - math.pi / 6)
			pts.append(((math.sin(a) * G, PARAPET, math.cos(a) * G), (math.sin(a) * k, PARAPET, math.cos(a) * k)))
		f = [pts[0][0], pts[1][0], pts[1][1], pts[0][1]]
		P.face(f, [(p[0], p[2]) for p in f], "pierre", .95, .25)
	# Un merlon à chaque coin, en deux blocs : le héros saute par-dessus les six côtés, qui
	# gardent 4 m de libre (_tester_saut de test_tour_du_dome.gd).
	for i in range(12):
		a = math.pi / 3 * (i // 2) + (.105 if i % 2 else -.105)
		m = (math.sin(a) * 7.55, PARAPET - .03, math.cos(a) * 7.55)
		H = SOMMET - PARAPET - .13 if i == 0 else (SOMMET - PARAPET - .13) * Q(.9, 1)
		boite(P, m, (1.58, H, 1.05), "pierre", tourne=a, sub=(2, 2, 1), bruit=.04, desordre=.03, taille=.6, ton=Q(.88, 1.05), faces="xXzZ")
		boite(P, (m[0], m[1] + H - .02, m[2]), (1.66, .18, 1.2), "pierre", tourne=a, desordre=.03, ton=Q(.8, 1), fruit=.05, mousse=.4)


def _entree_de_la_tour(P):
	"""Le porche : la porte s'ouvre dessous, sur 2,24 m de large et 7,9 m de haut."""
	z0, z1, X, y1, demi, naissance, cle = 4.6, 8.1, 5.9, 10.2, 1.12, 6.7, 7.92
	boite(P, (0, -.8, 8.2), (X + .5, SEUIL + .8, 1.7), "moellon", sub=(6, 2, 2), bruit=.05, faces="xXZY", uvd=(0, 0), calme=lambda p: 0 if p.y > SEUIL - .1 else 1)
	for s in (-1, 1):
		boite(P, (s * (X / 2 - .3), SEUIL, (z0 + z1) / 2), (.6, y1 - SEUIL, z1 - z0), "pierre", sub=(1, 8, 4), bruit=.05, faces="X" if s > 0 else "x", uvd=(0, 0))
		chaines(P, (0, SEUIL, 0), s * X / 2, z1, (-s, -1), 0, y1 - SEUIL)
		large = X / 2 - demi - .28
		boite(P, (s * (X / 2 - large / 2), SEUIL, z1 - .01), (large, y1 - SEUIL, .02), "pierre", faces="Z", sub=(1, 8, 1), uvd=(0, 0))
	au_dessus_de_l_arche(P, z1, 1, demi, naissance, cle, y1)
	arche(P, z1 + .01, z1 + .24, demi, naissance, cle, .62, n=11)
	montants(P, 0, demi, SEUIL, naissance, z1 + .12, .24, (.44, .6))
	I = Piece("toit")
	bati(I, (0, 0, 0), z1 - z0, X, 3.4, .5, axe="x", n=5, k=5, creux=.06, pignon="pierre")
	P.greffer(I, place(0, y1 - .05, (z0 + z1) / 2, math.pi / 2))
