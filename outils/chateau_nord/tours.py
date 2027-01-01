"""tours.py : la grande tour et la tour de guet, creuses. La porte est vers +z, comme dans l'ancien château.

Les mesures du dedans sont celles de donjon_ouvert.tscn et de tour_ouverte.tscn, qui
apportent escaliers, sols et murs intérieurs : même porte, mêmes trous, mêmes étages.
"""
from murs import *

TERRASSE, ESTRADE = 12.16, 13.24  # sols du toit de la grande tour
W_ANGLE = 3.7                      # côté de ses tours d'angle


def grande_tour(nom="grande_tour", graine=24):
	"""12,6 m de côté, quatre tours d'angle, un logis de bois au fond de la terrasse."""
	R.seed(graine)
	P = Piece(nom)
	X, T, W, Y = 12.6, 5.15, W_ANGLE, TERRASSE
	boite(P, (0, -.3, 0), (14.2, 1.25, 14.2), "moellon", sub=(12, 2, 12), bruit=.1, fruit=.12, taille=.9, faces="xXzZY")
	boite(P, (0, .9, 0), (X, Y - 1.0, X), "pierre", sub=(12, 11, 12), bruit=.07, fruit=.1, faces="xXzZ", uvd=(0, 0))
	for sx in (-1, 1):
		for sz in (-1, 1):
			_tour_d_angle(P, sx, sz, T, W, 17.6 if sz < 0 else 19.2, ouverte=(sx, sz) == (-1, 1))
	# L'intérieur, la porte et la trappe.
	P.evider(volume_boite(-6.02, -.5, -6.02, 6.02, Y - .03, 6.02))
	P.evider(volume_boite(-1.75, .97, 5.7, 1.75, 5.35, 6.9))
	for s in (-1, 1):
		_parapet(P, s)
	boite(P, (0, Y - .02, 0), (X + 1.0, .02, X + 1.0), "moellon", faces="Y", sub=(6, 1, 6), uvd=(0, 0))
	P.evider(volume_boite(-5.84, Y - .3, -3.2, -3.59, Y + .1, 2.0))
	boite(P, (0, Y - .02, 2.61), (5.46, ESTRADE - Y + .02, 7.36), "moellon", faces="xXzZY", sub=(5, 1, 6), uvd=(0, 0))
	P.choc("CollisionEstrade", (0, (Y + ESTRADE) / 2, 2.61), (5.46, ESTRADE - Y, 7.36))
	_volets(P)
	_logis(P)
	_entree(P)
	for x in (-3.0, 0, 3.0):  # les fausses fentes d'avant : leur tirage au sort seulement
		fente_jetee(x, 7.6, X / 2 - .06, 1)
	for x in (-2.2, 2.2):
		for y in (4.2, 7.6):
			fente_jetee(x, y, -X / 2 + .06, -1)
			fente_jetee(X / 2 - .06, y, x, 1, "x")
			fente_jetee(-X / 2 + .06, y, x, -1, "x")
	_chocs_de_la_grande_tour(P)
	return lier(P, rayons=16, coulures=((Y - 1.8, 3.0),)), P


def _tour_d_angle(P, sx, sz, T, W, H, ouverte):
	"""ouverte : l'escalier du dedans arrive ici, sous un belvédère à quatre piles."""
	c = (sx * T, .9, sz * T)
	haut = TERRASSE if ouverte else H
	boite(P, c, (W, haut - .9, W), "pierre", sub=(3, round((haut - .9) / 1.15), 3), bruit=.06, fruit=.12, faces="xXzZ", uvd=(sx, 0))
	for a in (-1, 1):
		for b in (-1, 1):
			if ouverte or a == sx or b == sz:
				chaines(P, c, a * W / 2, b * W / 2, (-a, -b), 0, haut - 1.2, fruit=lambda y: .12 * y / (haut - .9))
			if ouverte:
				boite(P, (sx * T + a * 1.55, TERRASSE - .1, sz * T + b * 1.55), (.62, H - TERRASSE, .62), "pierre", sub=(1, 5, 1), bruit=.04, faces="xXzZ")
				P.choc("CollisionPile", (sx * T + a * 1.55, (TERRASSE + H) / 2, sz * T + b * 1.55), (.6, H - TERRASSE, .6))
	for y in (5.2,) if ouverte else (5.2, 14.9):
		fente_jetee(sx * T, y, sz * (T + W / 2 - .1), sz)
		fente_jetee(sx * (T + W / 2 - .1), y, sz * T, sx, "x")
	for k in (-1, 1):
		for e in (-1, 1):
			poutre(P, (sx * T + k * 1.2, H - 1.3, sz * T + e * (W / 2 - .1)), (sx * T + k * 1.2, H - .1, sz * T + e * 2.4), .2)
			poutre(P, (sx * T + e * (W / 2 - .1), H - 1.3, sz * T + k * 1.2), (sx * T + e * 2.4, H - .1, sz * T + k * 1.2), .2)
	galerie = Piece("galerie")
	hourd(galerie, 4.9, 4.9, H, 2.0)
	toit(galerie, (0, H + 1.95, 0), 2.95, 5.6, k=6)
	poutre(galerie, (0, H + 7.4, 0), (0, H + 8.8, 0), .1, "fer")
	P.greffer(galerie, place(sx * T, 0, sz * T))
	if not ouverte:
		P.choc("CollisionTourelle", (sx * T, (TERRASSE + H) / 2, sz * T), (W, H - TERRASSE, W))


def _parapet(P, s):
	"""Le parapet en surplomb, sur ses corbeaux, des deux côtés s des deux axes."""
	h, bord = TERRASSE - .9, 6.3 + .62
	for i in range(8):
		t = -3.1 + i * 6.2 / 7
		for axe in "xz":
			for y, large in ((h - 1.0, .7), (h - .5, 1.15)):
				a, b = (t, s * 6.72), (.44, large)
				boite(P, (a[0], y, a[1]) if axe == "x" else (a[1], y, a[0]), (b[0], .52, b[1]) if axe == "x" else (b[1], .52, b[0]),
					"pierre", desordre=.03, ton=Q(.8, 1), faces="xXzZy")
	boite(P, (0, h - .05, s * bord), (7.2, 2.0, .7), "pierre", sub=(7, 2, 1), bruit=.04, uvd=(0, 0), faces="zZYy")
	boite(P, (s * bord, h - .05, 0), (.7, 2.0, 7.2), "pierre", sub=(1, 2, 7), bruit=.04, uvd=(0, 0), faces="xXYy")
	P.choc("CollisionParapet", (0, h + .95, s * bord), (7.2, 2.0, .7))
	P.choc("CollisionParapet", (s * bord, h + .95, 0), (.7, 2.0, 7.2))
	merlons(P, -3.3, 3.3, s * bord, h + 1.93, .6, haut=1.3, chocs=True)
	merlons(P, -3.3, 3.3, s * bord, h + 1.93, .6, haut=1.3, axe="z", chocs=True)


def _volets(P):
	"""Devant l'estrade, des volets de bois ferment les créneaux : on ne tombe pas du toit en marchant tout droit.
	Leur haut (14,25 m) est celui de l'ancien parapet : l'utilisateur a choisi les dégâts de chute sur ces hauteurs (#347)."""
	etat = R.getstate()  # le reste de la tour garde son dessin
	bas, haut, z = 13.2, 14.25, 6.6
	for k in range(3):
		# Coupées en sept : l'ombre se calcule aux points, et leurs deux bouts sont pris dans les tours.
		boite(P, (0, bas + k * .35, z), (6.56, .34, .07), "bois", sub=(7, 1, 1), desordre=.012, ton=Q(.72, 1.05), uvd=(Q(0, 2), Q(0, 2)))
	for x in (-2.85, -1.85, -.9, 0, .9, 1.85, 2.85):
		poutre(P, (x, bas - .02, z - .08), (x, haut + .04, z - .08), .11)
	P.choc("CollisionVolets", (0, (bas + haut) / 2, 6.92), (7.2, haut - bas, .7))
	R.setstate(etat)


def _logis(P):
	"""Au fond de la terrasse : la trappe (x < -3,59) et l'estrade restent libres."""
	I = Piece("logis")
	fut(I, (0, 0, 0), 7.0, 4.4, 4.0, .05, base=0)
	I.choc("CollisionLogis", (0, 2.0, 0), (7.0, 4.0, 4.4))
	hourd(I, 7.8, 5.2, 4.0, 2.2)
	bati(I, (0, 6.2, 0), 5.2, 7.8, 5.4, .8, axe="z", n=8, k=6, creux=.25)
	boite(I, (0, 0, 2.2), (1.7, 2.7, .12), "bois", faces="Z", ton=.7)
	boite(I, (0, 2.65, 2.24), (2.3, .4, .36), "pierre", desordre=.03, faces="xXYyZ")
	for s in (-1, 1):
		boite(I, (s * 1.0, 0, 2.24), (.36, 2.7, .3), "pierre", sub=(1, 4, 1), bruit=.03, faces="xXZ")
		for e in (-1, 1):
			poutre(I, (e * (3.9 + .85), 5.5, s * (2.6 + .78)), (-e * .5, 12.3, s * (2.6 + .78)), .26)
	P.greffer(I, place(0, TERRASSE - .02, -3.75))


def _entree(P):
	"""La grande porte : arche de 2,94 m sur 4 m, sol du seuil à 0,96 m."""
	d, naissance, cle = 1.47, 3.4, 4.98
	au_dessus_de_l_arche(P, 6.28, 1, d, naissance, cle, 5.36)
	arche(P, 5.9, 6.62, d, naissance, cle, .7, n=11)
	montants(P, 0, d, .96, naissance, 6.3, .7, (.62, .76))
	boite(P, (0, .9, 6.9), (5.84, .06, 1.9), "pierre", faces="YZxX", sub=(5, 1, 2), uvd=(0, 0))
	for k in range(3):
		boite(P, (0, -.2, 7.75 + .5 * (2 - k)), (5.84, .2 + .24 * (k + 1), .55), "pierre", sub=(5, 1, 1), desordre=.015, faces="xXZY")


def _chocs_de_la_grande_tour(P):
	Y = TERRASSE
	P.choc("CollisionSocle", (0, .48, 0), (14.0, .96, 14.0))
	# Il finit où commence la rampe des marches (donjon_ouvert.tscn) : plus loin, son arête arrête un squelette.
	P.choc("CollisionPerron", (0, .48, 7.35), (5.84, .96, .8))
	for s in (-1, 1):
		P.choc("CollisionMur", (s * 6.3, (Y + .96) / 2, 0), (.6, Y - .96, 12.6))
		P.choc("CollisionFace", (s * 4.15, (Y + .96) / 2, 6.3), (5.3, Y - .96, .6))
		for z in (-1, 1):  # le dehors des tours d'angle, en équerre
			P.choc("CollisionAngle", (s * 6.75, (Y + .96) / 2, z * 5.15), (.5, Y - .96, W_ANGLE))
			P.choc("CollisionAngle", (s * 5.15, (Y + .96) / 2, z * 6.75), (W_ANGLE, Y - .96, .5))
	P.choc("CollisionMur", (0, (Y + .96) / 2, -6.3), (12.6, Y - .96, .6))
	P.choc("CollisionFace", (0, (Y + 5.0) / 2, 6.3), (3.1, Y - 5.0, .6))
	for x0, z0, x1, z1 in ((-3.59, -6.8, 6.8, 6.8), (-6.8, -6.8, -3.59, -3.2), (-6.8, 2.0, -3.59, 6.8), (-6.8, -3.2, -5.84, 2.0)):
		P.choc("CollisionTerrasse", ((x0 + x1) / 2, Y - .12, (z0 + z1) / 2), (x1 - x0, .24, z1 - z0))



# Le trou du plancher, comme escalier_colimacon.gd le calcule (contours_du_trou).
def _trou_du_plancher(hauteur=17.59, depart=50.0, total=1172.0, r1=1.1, r2=2.85, plafond=.4, degagement=2.1):
	debut = total * (hauteur - plafond - degagement) / hauteur
	parts = math.ceil((total - debut) / 20.0)
	ici = lambda t, r: (math.sin(a := math.radians(debut + (total - debut) * t / parts + depart)) * r, math.cos(a) * r - 4.03)
	return [[ici(i, r1), ici(i, r2), ici(i + 1, r2), ici(i + 1, r1)] for i in range(parts)]


def tour_de_guet(nom="tour_de_guet", graine=25):
	"""Fût de 4,35 m de rayon, axe à z = -4,03, plate-forme à 18,5 m, sans toit : le canon tire de là."""
	R.seed(graine)
	P = Piece(nom)
	r, sol, n, bas = 4.35, 18.5, 26, .9
	h = sol - 1.05
	F = Piece("fut")
	tube(F, (0, 0, 0), r + .25, r - .1, h, "pierre", n=n, k=18, bruit=.07)
	tube(F, (0, -.5, 0), r + .75, r + .25, 2.4, "moellon", n=n, k=2, bruit=.13, taille=.9)
	tube(F, (0, 8.2, 0), r + .22, r + .22, .35, "pierre", n=n, k=1, ton=.85)
	tube(F, (0, 8.55, 0), r + .22, r + .02, .12, "pierre", n=n, k=1, mousse=.4)
	P.greffer(F, place(0, 0, -4.03))
	P.evider(volume_boite(-1.56, .85, -1.6, 1.56, 4.0, 1.5))
	G, S = r + .75, Piece("sommet")
	for i in range(20):
		a = 2 * math.pi * i / 20
		for y, e in ((h - .95, .45), (h - .45, .8)):
			boite(S, (math.sin(a) * (r - .2 + e / 2), y, math.cos(a) * (r - .2 + e / 2)), (.45, .5, e), "pierre", tourne=a, desordre=.03, ton=Q(.8, 1), faces="xXZy")
	haut = sol + .55
	tube(S, (0, h, 0), G, G, haut - h, "pierre", n=n, k=2, bruit=.04)
	tube(S, (0, sol, 0), G - .6, G - .6, haut - sol, "pierre", n=n, k=1, dehors=False)
	rond = lambda q, y: [(math.sin(2 * math.pi * i / n) * q, y, math.cos(2 * math.pi * i / n) * q) for i in range(n)]
	sol_rond = rond(G - .6, sol)
	for i in range(n):
		j = (i + 1) % n
		A, B, C = rond(G, haut), rond(G - .6, haut), rond(G, h)
		S.face([A[i], A[j], B[j], B[i]], [(i * .7, 0), (i * .7 + .7, 0), (i * .7 + .7, .6), (i * .7, .6)], "pierre", .9, .3)
		S.face([C[j], C[i], (0, h, 0)], [(p[0], p[2]) for p in (C[j], C[i])] + [(0, 0)], "pierre", .6)
		f = [sol_rond[i], sol_rond[j], (0, sol, 0)]
		S.face(f, [(p[0], p[2]) for p in f], "moellon", .85)
	for i in range(13):
		a = 2 * math.pi * i / 13
		m = (math.sin(a) * (G - .3), haut - .02, math.cos(a) * (G - .3))
		boite(S, m, (1.45, .95 * Q(.9, 1.05), .6), "pierre", tourne=a, sub=(2, 2, 1), bruit=.04, desordre=.03, taille=.6, ton=Q(.88, 1.05), faces="xXzZY")
		S.choc("CollisionMerlon", (m[0], haut + .45, m[2]), (1.45, .95, .6), a)
	for i in range(16):
		a = 2 * math.pi * i / 16
		large = 2 * G * math.tan(math.pi / 16)
		S.choc("CollisionParapet", (math.sin(a) * (G - .3), (h + haut) / 2, math.cos(a) * (G - .3)), (large, haut - h, .6), a)
		S.choc("CollisionPlateforme", (math.sin(a) * 4.2, sol - .2, math.cos(a) * 4.2), (large, .4, .8), a)
		dessus_porte = i in (0, 1, 15)  # le couloir de la porte passe dessous
		y0 = 4.0 if dessus_porte else bas
		S.choc("CollisionFut", (math.sin(a) * 4.32, (y0 + h) / 2, math.cos(a) * 4.32), (1.8, h - y0, .55), a)
	P.greffer(S, place(0, 0, -4.03))
	for contour in _trou_du_plancher():
		P.evider(volume_debout(contour, h - .1, sol + .1))
	for a, y in ((70, 5.2), (110, 11.6), (200, 6.4), (250, 12.4), (320, 11.0), (20, 13.2)):  # les fausses fentes d'avant : le tirage seul
		t = math.radians(a)
		e = r + .22 - .35 * y / h
		cadre_de_fente(Piece("jetee"), place(math.sin(t) * e, y, math.cos(t) * e - 4.03, t), 1.5, .3)
	_porche(P, bas)
	cercle = lambda y: [(math.sin(math.pi * i / 8) * 4.77, y, math.cos(math.pi * i / 8) * 4.77 - 4.03) for i in range(16)]
	P.choc_plein("CollisionSocle", cercle(-.3) + cercle(bas))
	return lier(P, rayons=16, coulures=((h, 4.0), (8.2, 1.6))), P


def _porche(P, bas):
	"""L'entrée de pierre, devant le fût : passage de 1,86 m sur 2,6 m."""
	z0, z1, X, y1 = -.6, 2.72, 4.3, 4.3
	boite(P, (0, -.2, 1.37), (4.96, bas + .19, 4.8), "moellon", sub=(5, 1, 5), bruit=.05, faces="xXZY", uvd=(0, 0))
	P.choc("CollisionPorche", (0, bas / 2, 1.37), (4.96, bas, 4.8))
	for s in (-1, 1):
		boite(P, (s * (X / 2 - .3), bas, (z0 + z1) / 2), (.6, y1 - bas, z1 - z0), "pierre", sub=(1, 4, 4), bruit=.05, faces="X" if s > 0 else "x", uvd=(0, 0))
		chaines(P, (0, bas, 0), s * X / 2, z1, (-s, -1), 0, y1 - bas, l1=.8, l2=.45)
		P.choc("CollisionMurPorche", (s * (X / 2 - .28), (bas + y1) / 2, (z0 + z1) / 2), (.56, y1 - bas, z1 - z0))
	demi, naissance, cle = .927, 2.59, 3.51
	au_dessus_de_l_arche(P, z1 - .02, 1, demi, naissance, cle, y1)
	for s in (-1, 1):
		large = X / 2 - demi - .28
		boite(P, (s * (X / 2 - large / 2), bas, z1 - .03), (large, y1 - bas, .02), "pierre", faces="Z", sub=(1, 4, 1), uvd=(0, 0))
	arche(P, z1 - .5, z1 + .1, demi, naissance, cle, .46)
	montants(P, 0, demi, bas, naissance, z1 - .2, .6, (.36, .48))
	P.choc("CollisionLinteau", (0, (cle + y1) / 2 + .1, z1 - .25), (3.2, y1 - cle, .5))
	toit_du_porche = Piece("toit")
	bati(toit_du_porche, (0, 0, 0), z1 - z0, X, 2.5, .35, axe="x", n=5, k=4, creux=.06)
	# Le toit s'arrête dans l'épaisseur du mur du fût : plus loin, il sortait dans l'escalier.
	pose = Piece("toit_pose")
	pose.greffer(toit_du_porche, place(0, y1 - .05, (z0 + z1) / 2, math.pi / 2))
	mur = 4.43  # entre le dedans (4,25 m) et le dehors (4,6 m) du fût, axe à z = -4,03
	pose.evider(volume_debout([(math.sin(math.pi * i / 16) * mur, math.cos(math.pi * i / 16) * mur - 4.03) for i in range(32)], y1 - 1, y1 + 4))
	for choc in pose.chocs:  # la collision, convexe, s'arrête au même mur : au faîte, puis aux deux rives
		fond = min(p.z for p in choc["points"])
		choc["points"] = [Vector((p.x, p.y, math.sqrt(4.6 ** 2 - p.x ** 2) - 4.03)) if p.z < fond + .01 else p for p in choc["points"]]
	P.greffer(pose, place(0, 0, 0))


def puits(nom="puits", graine=29):
	R.seed(graine)
	P = Piece(nom)
	n = 14
	tube(P, (0, -.3, 0), 1.6, 1.5, 1.35, "moellon", n=n, k=2, bruit=.06, taille=.6)
	tube(P, (0, 0, 0), 1.1, 1.1, 1.05, "moellon", n=n, k=1, dehors=False, ton=.6)
	for i in range(12):
		a = 2 * math.pi * i / 12
		boite(P, (math.sin(a) * 1.32, 1.0, math.cos(a) * 1.32), (.68, .2, .56), "pierre", tourne=a, desordre=.03, ton=Q(.8, 1.05), mousse=.3)
	eau = [(math.sin(2 * math.pi * i / n) * 1.1, .35, math.cos(2 * math.pi * i / n) * 1.1) for i in range(n)]
	P.face(eau, [(0, 0)] * n, "noir")
	for s in (-1, 1):
		poutre(P, (s * 1.45, .2, 0), (s * 1.45, 3.3, 0), .26)
	poutre(P, (-1.7, 2.2, 0), (1.7, 2.2, 0), .2)
	poutre(P, (-1.8, 3.3, 0), (1.8, 3.3, 0), .22)
	bati(P, (0, 3.3, 0), 3.6, 2.6, 1.6, .3, n=4, k=3, creux=.06)
	poutre(P, (.1, 2.2, 0), (.1, 1.4, 0), .04, "fer")
	tube(P, (.1, 1.0, 0), .2, .25, .42, "bois", n=8, k=1)
	cercle = lambda y: [(math.sin(math.pi * i / 6) * 1.6, y, math.cos(math.pi * i / 6) * 1.6) for i in range(12)]
	P.choc_plein("Collision", cercle(0) + cercle(1.2))
	return lier(P), P
