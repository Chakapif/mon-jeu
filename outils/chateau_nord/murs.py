"""murs.py : pans, coins et porte de la Forteresse du Nord. Le dehors est vers -z.

Un pan fait 20 m, tour au milieu : c'est la mesure de mur_cassable.gd, qui ouvre ses
brèches à 6,3 m de la tour. Rien d'important entre 2,6 et 10 m, sauf une porte.
"""
from formes import *

EP, HM = 1.9, 6.2  # épaisseur et hauteur des murs, au chemin de ronde
PORTE_X, PORTE_L, PORTE_H = 6.3, 2.4, 3.4  # porte de côté : place, largeur, hauteur
APPUI = .9  # m : hauteur de l'appui des créneaux, au-dessus du chemin de ronde


def hourd(P, X, Z, y, h):
	"""Galerie de bois en surplomb autour d'une tour carrée ; X, Z : mesures du dehors."""
	for sx in (-1, 1):
		for sz in (-1, 1):
			poutre(P, (sx * (X / 2 - .12), y - .15, sz * (Z / 2 - .12)), (sx * (X / 2 - .12), y + h, sz * (Z / 2 - .12)), .26)
	for s in (-1, 1):
		poutre(P, (-X / 2 - .2, y, s * (Z / 2 - .1)), (X / 2 + .2, y, s * (Z / 2 - .1)), .3)
		poutre(P, (-X / 2, y + h, s * (Z / 2 - .1)), (X / 2, y + h, s * (Z / 2 - .1)), .24, faces="xXzZ")
		bardage(P, (-X / 2 + .1, X / 2 - .1), s * Z / 2, y, h, "x", s)
		poutre(P, (s * (X / 2 - .1), y + .02, -Z / 2 - .2), (s * (X / 2 - .1), y + .02, Z / 2 + .2), .3)
		poutre(P, (s * (X / 2 - .1), y + h, -Z / 2), (s * (X / 2 - .1), y + h, Z / 2), .24, faces="xXzZ")
		bardage(P, (-Z / 2 + .1, Z / 2 - .1), s * X / 2, y, h, "z", s)
	boite(P, (0, y - .08, 0), (X, .12, Z), "bois", ton=.6, faces="Yy")
	P.choc("CollisionGalerie", (0, y + h / 2, 0), (X, h, Z))


def bardage(P, bouts, ou, y, h, axe, s):
	"""Planches debout, inégales, avec des fentes de tir."""
	a, b = bouts
	n = max(2, round((b - a) / .36))
	w = (b - a) / n
	vue = {("x", 1): "Z", ("x", -1): "z", ("z", 1): "X", ("z", -1): "x"}[(axe, s)]
	for i in range(n):
		x, bas, q = a + (i + .5) * w, Q(-.22, .02), ou + Q(-.02, .02) * s
		fendue = i % 6 in (2, 3)
		for y0, y1 in ((bas, h * .52), (h * .52 + .34, h)) if fendue else ((bas, h),):
			t = (w * .97, y1 - y0, .07) if axe == "x" else (.07, y1 - y0, w * .97)
			boite(P, (x, y + y0, q) if axe == "x" else (q, y + y0, x), t, "bois",
				faces=vue + ("xX" if axe == "x" else "zZ") + ("Yy" if fendue else "y"), ton=Q(.62, 1.05), uvd=(Q(0, 2), Q(0, 2)))


def etais(P, X, Z, sX, sZ, y, d=1.7, n=2):
	"""Corbeaux de bois en biais sous une galerie."""
	for s in (-1, 1):
		for i in range(n):
			t = (-.5 + (i + .5) / n) * .86
			poutre(P, (t * sX, y - d, s * sZ / 2), (t * sX, y - .1, s * (Z / 2 - .1)), .2)
			poutre(P, (t * sX, y - .12, s * (sZ / 2 - .2)), (t * sX, y - .12, s * (Z / 2 + .18)), .22)
			poutre(P, (s * sX / 2, y - d, t * sZ), (s * (X / 2 - .1), y - .1, t * sZ), .2)
			poutre(P, (s * (sX / 2 - .2), y - .12, t * sZ), (s * (X / 2 + .18), y - .12, t * sZ), .22)


def fut(P, c, X, Z, h, fruit, m="pierre", sub=.95, bruit=.07, coins=True, base=1.5):
	"""Le corps d'une tour carrée, sur un pied de gros moellons."""
	boite(P, c, (X, h, Z), m, sub=[max(2, round(a / sub)) for a in (X, h, Z)], bruit=bruit, fruit=fruit, faces="xXzZ", uvd=(0, 0))
	if base:
		boite(P, (c[0], c[1] - .4, c[2]), (X + .55, base + .4, Z + .55), "moellon", sub=(max(2, round(X / .8)), 2, max(2, round(Z / .8))),
			bruit=.14, fruit=.24, faces="xXzZY", taille=.9, uvd=(0, 0))
	if coins:
		for sx in (-1, 1):
			for sz in (-1, 1):
				chaines(P, c, sx * X / 2, sz * Z / 2, (-sx, -sz), base * .9, h - .1, fruit=lambda y: fruit * y / h)


# Les meurtrières, percées de part en part. PROVISOIRE : mesures à juger en jeu. Dans le repère d'une meurtrière,
# x va en travers, y monte depuis le sol où l'on se tient, z va vers le dehors depuis la face du dedans.
MEURTRIERE_DEDANS = (.65, .45, 1.85)  # demi-largeur, appui, haut : large et haut là où l'on se tient
MEURTRIERE_DEHORS = (.12, .3, 1.9)   # les mêmes sur la face du dehors : une fente haute et étroite ; l'appui plonge
EBRASEMENT = .7                       # m, de la fin de la niche à la face du dehors : penché, l'œil est tout près de la fente
NICHE_H = 2.3                         # m : le haut d'une niche, où l'on entre à pied jusqu'à l'ébrasement


def _dans(F, plans):
	"""Des plans (normale vers dehors, distance) d'un repère à celui de la pièce."""
	R3, t = F.to_3x3(), F.translation
	return [(R3 @ n, d + (R3 @ n).dot(t)) for n, d in plans]


def _plans_du_tronc(pts):
	"""Les six plans d'un tronc à huit coins : quatre au dedans (bas, puis haut), quatre au dehors."""
	centre = sum(pts, Vector()) / len(pts)
	plans = []
	for q in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (0, 1, 2, 3), (4, 5, 6, 7)):
		a, b, c = (pts[i] for i in q[:3])
		n = (b - a).cross(c - a).normalized()
		if n.dot(a - centre) < 0:
			n = -n
		plans.append((n, n.dot(a)))
	return plans


def _bord(z, z0, z1):
	"""Le contour de l'ébrasement à la profondeur z, s'il va de z0 (dedans) à z1 (dehors)."""
	(hi, ai, si), (ho, ao, so) = MEURTRIERE_DEDANS, MEURTRIERE_DEHORS
	k = (z - z0) / (z1 - z0)
	l, a, h = hi + (ho - hi) * k, ai + (ao - ai) * k, si + (so - si) * k
	return [Vector(p) for p in ((-l, a, z), (l, a, z), (l, h, z), (-l, h, z))]


def _paroi(P, F, pts, vers, ton=.88):
	"""Une face de pierre, tournée vers le point « vers » (tous deux dans le repère F)."""
	a, b, c = pts[:3]
	if (b - a).cross(c - a).dot(vers - a) < 0:
		pts = pts[::-1]
	n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
	axes = (2, 1) if abs(n.x) >= max(abs(n.y), abs(n.z)) else (0, 2) if abs(n.y) >= abs(n.z) else (0, 1)
	P.face([F @ p for p in pts], [(p[axes[0]], p[axes[1]]) for p in pts], "pierre", ton)


def niche_de(prof):
	"""Ce qu'un mur de prof m garde de niche : tout, sauf l'ébrasement."""
	return max(0.0, prof - EBRASEMENT)


def meurtriere_ouverte(P, F, prof, niche=None):
	"""Une meurtrière ouverte : P perd ce qui la bouche, puis gagne ses ébrasements, une niche si niche > 0 (on y entre à pied),
	ses pierres de cadre au dehors et un repère (forteresse.py en fait un Marker3D « Meurtriere »). F : son repère (voir plus haut) ;
	prof : de la face du dedans à celle du dehors ; niche : par défaut, niche_de(prof). Les collisions sont à chocs_perces()."""
	niche = niche_de(prof) if niche is None else niche
	hi, ho, so = MEURTRIERE_DEDANS[0], MEURTRIERE_DEHORS[0], MEURTRIERE_DEHORS[2]
	ao = MEURTRIERE_DEHORS[1]
	P.evider(_dans(F, _plans_du_tronc(_bord(niche - .03, niche, prof) + _bord(prof + .4, niche, prof))))
	if niche:
		P.evider(_dans(F, volume_boite(-hi, .01, -.04, hi, NICHE_H, niche + .01)))
		ai, si = MEURTRIERE_DEDANS[1:]
		milieu = Vector((0, NICHE_H / 2, niche / 2))
		for pts in (((-hi, .02, -.04), (hi, .02, -.04), (hi, .02, niche), (-hi, .02, niche)),
				((-hi, NICHE_H, -.04), (hi, NICHE_H, -.04), (hi, NICHE_H, niche), (-hi, NICHE_H, niche)),
				((-hi, .02, -.04), (-hi, NICHE_H, -.04), (-hi, NICHE_H, niche), (-hi, .02, niche)),
				((hi, .02, -.04), (hi, NICHE_H, -.04), (hi, NICHE_H, niche), (hi, .02, niche)),
				((-hi, .02, niche), (hi, .02, niche), (hi, ai, niche), (-hi, ai, niche)),
				((-hi, si, niche), (hi, si, niche), (hi, NICHE_H, niche), (-hi, NICHE_H, niche))):
			_paroi(P, F, [Vector(p) for p in pts], milieu)
	A, B = _bord(niche, niche, prof), _bord(prof, niche, prof)
	axe = (sum(A, Vector()) + sum(B, Vector())) / 8
	for i in range(4):
		j = (i + 1) % 4
		_paroi(P, F, [A[i], A[j], B[j], B[i]], axe)
	# Au dehors, des pierres de taille autour de la fente : deux montants, un appui et un linteau.
	for sx in (-1, 1):
		for k in range(3):
			l = Q(.3, .42)
			boite(P, (0, 0, 0), (l, (so - ao + .1) / 3 - .02, .14), "pierre", M=F @ Matrix.Translation((sx * (ho + l / 2), ao - .1 + k * (so - ao + .1) / 3, prof + .01)),
				desordre=.015, ton=Q(.82, 1.02), faces="xXZYy")
	boite(P, (0, 0, 0), (2 * ho + .9, .3, .18), "pierre", M=F @ Matrix.Translation((0, so, prof + .03)), desordre=.015, ton=.95, faces="xXYyZ")
	boite(P, (0, 0, 0), (2 * ho + .5, .14, .2), "pierre", M=F @ Matrix.Translation((0, ao - .14, prof + .04)), desordre=.01, ton=.9, faces="xXYZ")
	P.meurtrieres.append((F @ Vector((0, 0, niche)), F.to_3x3() @ Vector((0, 0, 1))))


def porte_percee(P, F, demi, haut, prof):
	"""Une porte droite à travers un mur, dans le repère d'une meurtrière : ses joues, son linteau et son seuil, en pierre."""
	P.evider(_dans(F, volume_boite(-demi, -.01, -.04, demi, haut, prof + .3)))
	milieu = Vector((0, haut / 2, prof / 2))
	for pts in (((-demi, 0, -.04), (demi, 0, -.04), (demi, 0, prof), (-demi, 0, prof)),
			((-demi, haut, -.04), (demi, haut, -.04), (demi, haut, prof), (-demi, haut, prof)),
			((-demi, 0, -.04), (-demi, haut, -.04), (-demi, haut, prof), (-demi, 0, prof)),
			((demi, 0, -.04), (demi, haut, -.04), (demi, haut, prof), (demi, 0, prof))):
		_paroi(P, F, [Vector(p) for p in pts], milieu)


def salle_creuse(P, x0, x1, y0, y1, z0, z1):
	"""Le dedans d'une salle carrée : sol et murs de pierre, plafond de bois, tous tournés vers le dedans."""
	milieu = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
	coins = lambda axe, v: [Vector(p) for p in {
		"x": ((v, y0, z0), (v, y1, z0), (v, y1, z1), (v, y0, z1)), "y": ((x0, v, z0), (x1, v, z0), (x1, v, z1), (x0, v, z1)),
		"z": ((x0, y0, v), (x1, y0, v), (x1, y1, v), (x0, y1, v))}[axe]]
	I = Matrix.Identity(4)
	for axe, v in (("x", x0), ("x", x1), ("z", z0), ("z", z1), ("y", y0)):
		_paroi(P, I, coins(axe, v), milieu)
	pts = coins("y", y1)
	if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(milieu - pts[0]) < 0:
		pts = pts[::-1]
	P.face(pts, [(p.x, p.z) for p in pts], "bois", .7)


def chocs_perces(P, F, nom, x0, x1, y0, y1, prof, trous, niche=0.0, long=None):
	"""Les collisions d'un mur de prof m (z de 0 à prof dans le repère F), de x0 à x1 et de y0 à y1, percé de meurtrières aux x « trous ».
	De la pierre partout, sauf dans chaque niche (de 0 à niche, vide jusqu'à NICHE_H : on y entre) et dans chaque fente : la
	« CollisionMeurtriere » qui la bouche va sur la couche des créneaux (forteresse.py) ; elle arrête le héros et les ennemis, pas
	la vue, les flèches, les sorts ni les balles. long : la longueur de l'ébrasement dessiné, s'il va plus loin que le mur."""
	angle = math.atan2(F[0][2], F[0][0])
	(hi, ai, si), (ho, ao, so) = MEURTRIERE_DEDANS, MEURTRIERE_DEHORS
	bas, haut = min(ai, ao), max(si, so)
	long = long or prof - niche

	def bloc(a, b, c, d, z0=0.0, z1=prof):
		if b - a > .01 and d - c > .01 and z1 - z0 > .01:
			P.choc(nom, F @ Vector(((a + b) / 2, (c + d) / 2, (z0 + z1) / 2)), (b - a, d - c, z1 - z0), angle)

	n = niche
	x = x0
	for t in sorted(trous):
		bloc(x, t - hi, y0, y1)
		bloc(t - hi, t + hi, NICHE_H, y1, 0.0, n)
		bloc(t - hi, t + hi, y0, bas, n)
		bloc(t - hi, t + hi, haut, y1, n)
		decale = lambda p: p + Vector((t, 0, n))
		A = [decale(p) for p in _bord(0, 0, long)]
		B = [decale(p) for p in _bord(prof - n, 0, long)]
		# Entre la boîte de la fente et l'ébrasement : quatre coins de pierre.
		for pts in ([Vector((t - hi, v, w)) for v in (bas, haut) for w in (n, prof)] + [Vector((B[0].x, v, prof)) for v in (bas, haut)],
				[Vector((t + hi, v, w)) for v in (bas, haut) for w in (n, prof)] + [Vector((B[1].x, v, prof)) for v in (bas, haut)],
				[Vector((u, bas, w)) for u in (t - hi, t + hi) for w in (n, prof)] + [Vector((u, A[0].y, n)) for u in (t - hi, t + hi)],
				[Vector((u, haut, w)) for u in (t - hi, t + hi) for w in (n, prof)] + [Vector((u, B[2].y, prof)) for u in (t - hi, t + hi)]):
			P.choc_plein(nom, [F @ p for p in pts])
		P.choc_plein("CollisionMeurtriere", [F @ p for p in A + B])
		x = t + hi
	bloc(x, x1, y0, y1)


def fente_jetee(x, y, z, s, axe="z", h=1.3):
	"""Là où était une fausse fente, bouchée : on tire au sort ce qu'elle tirait, sans rien dessiner. Le reste de la pièce
	(merlons, pierres, et leurs collisions) ne bouge donc pas."""
	M = place(x, y, z, {("z", 1): 0, ("z", -1): math.pi, ("x", 1): math.pi / 2, ("x", -1): -math.pi / 2}[(axe, s)])
	cadre_de_fente(Piece("jetee"), M, h, .1)


def cadre_de_fente(P, M, h, saillie):
	boite(P, (0, 0, 0), (.16, h, .1), "noir", M=M @ Matrix.Translation((0, 0, .03)), faces="Z")
	for sx in (-1, 1):
		for k in range(3):
			boite(P, (0, 0, 0), (Q(.26, .4), h / 3 - .02, saillie), "pierre", M=M @ Matrix.Translation((sx * .25, k * h / 3, .03)),
				desordre=.02, ton=Q(.8, 1.05), faces="xXZ")
	boite(P, (0, 0, 0), (1.0, .26, saillie + .04), "pierre", M=M @ Matrix.Translation((0, h, .03)), desordre=.02, ton=.95, faces="xXYyZ")


def arche(P, z0, z1, demi, pied, haut, larg, n=9, x0=0.0):
	"""Claveaux d'une arche, de z0 à z1 ; « demi » : la moitié du passage libre."""
	point = lambda a, r: (x0 + math.cos(a) * r, pied + math.sin(a) * r * (haut - pied) / demi)
	for i in range(n):
		a0, a1 = math.pi * i / n + .003, math.pi * (i + 1) / n - .003
		e, t, d = larg * Q(.97, 1.06), Q(.8, 1.06), Q(0, .045)
		A, B, C, D = point(a0, demi), point(a1, demi), point(a1, demi + e), point(a0, demi + e)
		f = [A, D, C, B]
		P.face([(x, y, z1 + d) for x, y in f], f, "pierre", t)
		P.face([(x, y, z0 - d) for x, y in f[::-1]], f[::-1], "pierre", t)
		L = z1 - z0
		P.face([(*A, z0), (*A, z1), (*B, z1), (*B, z0)], [(0, 0), (L, 0), (L, .6), (0, .6)], "pierre", t * .8)
		P.face([(*D, z1), (*D, z0), (*C, z0), (*C, z1)], [(0, 0), (L, 0), (L, .6), (0, .6)], "pierre", t)


def au_dessus_de_l_arche(P, z, sens, demi, pied, haut, y1, x0=0.0, n=9):
	"""Le mur au-dessus d'une arche, jusqu'à y1, vu du côté « sens »."""
	point = lambda a: (x0 + math.cos(a) * (demi + .3), pied + math.sin(a) * (haut - pied + .3))
	for i in range(n):
		A, B = point(math.pi * i / n), point(math.pi * (i + 1) / n)
		f = [B, A, (A[0], y1), (B[0], y1)]
		f = f if sens > 0 else f[::-1]
		P.face([(x, y, z) for x, y in f], [(x + 20, y) for x, y in f], "pierre", .95)


def montants(P, x0, demi, y0, y1, z, epais, larg=(.42, .56)):
	"""Les pierres droites de chaque côté d'un passage. Un passage profond a ses pierres d'angle aux deux bouts, et entre elles un mur."""
	if epais > 1.2:
		for s in (-1, 1):
			boite(P, (x0 + s * (demi + .1), y0, z), (.204, y1 - y0, epais - .3), "pierre", sub=(1, max(1, round((y1 - y0) / .95)), max(1, round(epais / .95))),
				faces="X" if s < 0 else "x", ton=.97, uvd=(0, 0))
			for bout in (-1, 1):
				chaines(P, (x0, 0, z), s * demi, bout * (epais / 2 - .02), (s, -bout), y0, y1, H=.44, l1=.9, l2=larg[0], sail=.02)
		return
	for s in (-1, 1):
		y = y0
		while y < y1 - .05:
			h, l = min(Q(.4, .52), y1 - y), Q(*larg)
			boite(P, (x0 + s * (demi + l / 2), y + .01, z), (l, h - .03, epais + Q(.02, .1)), "pierre", desordre=.02, ton=Q(.8, 1.05), faces="xXzZ")
			y += h


def joints(P, demi, pied, haut, larg, *bouts, x0=0.0, n=12):
	"""Le mortier au cœur d'un passage : sans lui, on voit le jour entre les pierres. bouts : (z0, z1) de chaque arche."""
	a, b = min(z for z, _ in bouts) + .02, max(z for _, z in bouts) - .02
	for s in (-1, 1):
		boite(P, (x0 + s * (demi + .012 + larg / 2), 0, (a + b) / 2), (larg, pied + .02, b - a), "pierre", ton=.55, faces="xXzZ")
	point = lambda i, r: (x0 + math.cos(math.pi * i / n) * r, pied + math.sin(math.pi * i / n) * r * (haut - pied) / demi)
	for z0, z1 in bouts:
		for i in range(n):
			A, B, C, D = point(i, demi + .012), point(i + 1, demi + .012), point(i + 1, demi + .012 + larg), point(i, demi + .012 + larg)
			for f, z in (([A, D, C, B], z1 - .02), ([B, C, D, A], z0 + .02)):
				P.face([(x, y, z) for x, y in f], f, "pierre", .55)
			P.face([(*A, z0 + .02), (*A, z1 - .02), (*B, z1 - .02), (*B, z0 + .02)], [(0, 0), (1, 0), (1, .4), (0, .4)], "pierre", .55)


def vers_le_bout(p):
	"""Plus de bosse à 10 m du milieu : deux pans voisins se touchent sans fente."""
	return max(0.0, min(1.0, (10 - abs(p.x)) / .9))


def nu(P, x0, x1, y0=0.0, y1=HM):
	"""Un morceau de mur nu : image et bosses suivent d'un morceau à l'autre."""
	L = x1 - x0
	boite(P, ((x0 + x1) / 2, y0, 0), (L, y1 - y0, EP), "pierre", sub=(max(1, round(L / .95)), max(1, round((y1 - y0) / .95)), 1),
		bruit=.07, faces="zZ", graine=3.0, uvd=(x0 + 20, y0), calme=vers_le_bout)


def pied(P, x0, x1):
	"""Le pied plus épais : 1,3 m de demi-épaisseur jusqu'à 1,4 m (métadonnée profil_m du pan)."""
	L = x1 - x0
	k = max(1, round(L / .85))
	boite(P, ((x0 + x1) / 2, -.5, 0), (L, 1.9, EP + .7), "moellon", sub=(k, 2, 1), bruit=.12, faces="zZ", taille=.9, graine=9.0, uvd=(x0 + 20, 0),
		calme=vers_le_bout)
	boite(P, ((x0 + x1) / 2, 1.36, 0), (L, .16, EP + .62), "moellon", sub=(k, 1, 2), bruit=.05, faces="zZY", taille=.9, graine=9.0,
		uvd=(x0 + 20, 1.9), mousse=.3, calme=vers_le_bout)
	for s, bout in ((-1, "x"), (1, "X")):  # le bout du pied, quand il s'arrête avant une porte
		boite(P, ((x0 + x1) / 2, -.5, 0), (L, 1.96, EP + .66), "moellon", faces=bout, uvd=(0, 0))


def creneaux(P, x0, x1):
	L = x1 - x0
	boite(P, ((x0 + x1) / 2, HM - .16, 0), (L, .18, EP + .24), "pierre", sub=(max(1, round(L / 1.2)), 1, 1), bruit=.02, faces="zZY", graine=5.0,
		uvd=(x0 + 20, 1), mousse=.2, calme=vers_le_bout)
	merlons(P, x0 + .3, x1 - .3, -EP / 2 + .27, HM, .56, haut=1.45, larg=1.25, vide=.8, chocs="ajustes")
	# Entre deux merlons, l'appui d'un créneau : on ne sort pas du chemin de ronde en marchant.
	# PROVISOIRE : 0,9 m. Merlons et appuis sont sur la couche « creneaux » (forteresse.py) : la vue,
	# les tirs et les sorts passent.
	P.choc("CollisionAppui", ((x0 + x1) / 2, HM + APPUI / 2, -EP / 2 + .27), (L - .6, APPUI, .56))


def moitie(P, x0, x1, fentes=()):
	nu(P, x0, x1)
	pied(P, x0, x1)
	creneaux(P, x0, x1)
	for x in fentes:
		fente_jetee(x, 2.7, -EP / 2, -1)
		fente_jetee(x, 2.7, EP / 2, 1)


def moitie_percee(P, x0, x1, x):
	"""Une moitié avec sa petite porte voûtée, sans battants : porte_du_chateau.gd les pose."""
	d, D = PORTE_L / 2, EP / 2 + .13
	naissance, dessus = PORTE_H - d * .95, PORTE_H + .62
	nu(P, x0, x - d - .26)
	nu(P, x + d + .26, x1)
	nu(P, x - d - .3, x + d + .3, dessus - .12)  # les trois se recouvrent un peu : pas de jour au raccord
	pied(P, x0, x - d - .4)
	pied(P, x + d + .4, x1)
	creneaux(P, x0, x1)
	for sens in (-1, 1):
		au_dessus_de_l_arche(P, sens * (EP / 2 - .02), sens, d, naissance, PORTE_H, dessus, x)
	arche(P, -D - .04, D + .04, d, naissance, PORTE_H, .5, x0=x)
	montants(P, x, d, 0, naissance, 0, 2 * D)
	joints(P, d, naissance, PORTE_H, .36, (-D - .04, D + .04), x0=x)


# Le passage des tours, à la hauteur du chemin de ronde. PROVISOIRE : mesures à juger en jeu.
PASSAGE_DEMI, PASSAGE_MI = 1.1, .2  # demi-largeur libre ; son milieu, vers la cour (le chemin longe la cour)
PASSAGE_PIED = 1.9                  # m au-dessus du sol du passage, où la voûte commence
REHAUSSE = 1.0                      # m de plus aux tours carrées : de la pierre au-dessus de la voûte
REHAUSSE_PORTE = 1.2                # m de plus aux tours de la grande porte, et à leur logis
VERS_X = tourne_y(math.pi / 2)      # un passage dessiné le long de z, tourné le long de x


def volume_voute(x0, demi, y0, naissance, z0, z1, n=10, M=None):
	"""Le creux d'un passage voûté en plein cintre, le long de z : convexe, pour Piece.evider."""
	plans = [(Vector((1, 0, 0)), x0 + demi), (Vector((-1, 0, 0)), -(x0 - demi)), (Vector((0, -1, 0)), -y0),
		(Vector((0, 0, 1)), z1), (Vector((0, 0, -1)), -z0)]
	for i in range(n):
		a = math.pi * (i + .5) / n
		normale = Vector((math.cos(a), math.sin(a), 0))
		plans.append((normale, normale.dot(Vector((x0, naissance, 0))) + demi * math.cos(math.pi / (2 * n))))
	if M is None:
		return plans
	R3 = M.to_3x3()
	return [(R3 @ normale, d) for normale, d in plans]


def passage(P, x0, demi, y0, naissance, z0, z1, dehors=1, torche=True):
	"""Le dedans d'un passage voûté le long de z, de z0 à z1, sol à y0 : dalles, murs, voûte, claveaux aux deux bouts,
	deux poutres et une meurtrière. dehors : le côté (en x) qui donne sur le dehors."""
	cle, L = naissance + demi, z1 - z0
	sub = max(2, round(L / .8))
	boite(P, (x0, y0 - .12, (z0 + z1) / 2), (2 * demi + .1, .14, L), "pierre", sub=(3, 1, sub), desordre=.01, faces="Y", ton=.9, uvd=(0, 0))
	montants(P, x0, demi, y0, naissance, (z0 + z1) / 2, L)
	voute = lambda i: (x0 + math.cos(math.pi * i / 10) * (demi + .02), naissance + math.sin(math.pi * i / 10) * (demi + .02))
	for i in range(10):
		A, B = voute(i), voute(i + 1)
		P.face([(*A, z0), (*A, z1), (*B, z1), (*B, z0)], [(0, i * .5), (L, i * .5), (L, i * .5 + .5), (0, i * .5 + .5)], "moellon", .7)
	arche(P, z0 - .06, z0 + .5, demi, naissance, cle, .45, x0=x0)
	arche(P, z1 - .5, z1 + .06, demi, naissance, cle, .45, x0=x0)
	# Deux entraits pris dans la voûte, assez haut pour que ni la tête ni la caméra ne les traversent.
	y, d = naissance + demi * .7 + .12, demi * math.sqrt(1 - (.7 + .12 / demi) ** 2) + .06
	for z in (z0 + L * .3, z0 + L * .7):
		poutre(P, (x0 - d, y, z), (x0 + d, y, z), .2)
	fente_jetee(x0 + dehors * (demi - .02), y0 + .7, (z0 + z1) / 2, -dehors, "x", h=1.0)


COIN_MI, COIN_DEMI = .65, 1.0  # les couloirs de la tour ronde : leur milieu, vers la cour, et leur demi-largeur
VERS_MOINS_X = tourne_y(-math.pi / 2)  # un couloir dessiné le long de +z, tourné vers -x


def rond_coupe(r, x0, x1, z0, z1, n=32):
	"""Le contour (x, z) d'un disque de rayon r gardé dans le rectangle donné : convexe."""
	poly = [(math.sin(2 * math.pi * i / n) * r, math.cos(2 * math.pi * i / n) * r) for i in range(n)]
	for axe, borne, garde in ((0, x0, 1), (0, x1, -1), (1, z0, 1), (1, z1, -1)):
		dedans = lambda p: (p[axe] - borne) * garde >= -1e-9
		sortie = []
		for i, p in enumerate(poly):
			q = poly[(i + 1) % len(poly)]
			if dedans(p):
				sortie.append(p)
			if dedans(p) != dedans(q):
				k = (borne - p[axe]) / (q[axe] - p[axe])
				sortie.append((p[0] + k * (q[0] - p[0]), p[1] + k * (q[1] - p[1])))
		poly = sortie
	return poly


def hors_du_tube(P, r0, r1, h, n):
	"""Retire ce qui dépasse d'un tube (le fût d'une tour ronde) : facette par facette."""
	for i in range(n):
		a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
		A, B, C = (Vector((math.sin(a) * r, y, math.cos(a) * r)) for a, r, y in ((a0, r0, 0), (a1, r0, 0), (a0, r1, h)))
		normale = (B - A).cross(C - A).normalized()
		if normale.dot(Vector((math.sin(a0), 0, math.cos(a0)))) < 0:
			normale = -normale
		P.evider([(-normale, -normale.dot(A)), (Vector((-math.cos(a0), 0, math.sin(a0))), 0), (Vector((math.cos(a1), 0, -math.sin(a1))), 0)])


def fentes_du_coin():
	"""Les repères des deux meurtrières de la salle d'une tour d'angle : vers +x et vers +z (le dehors), au milieu de la salle."""
	b, m = -COIN_MI + COIN_DEMI, -COIN_MI
	return (Matrix.Translation((b, HM, m)) @ VERS_X, Matrix.Translation((m, HM, b)))


def _bout_du_coin(rayon, choix):
	"""Où la face ronde du dehors coupe la fente, la plus loin (max) ou la plus près (min) sur sa largeur."""
	m, l = -COIN_MI, MEURTRIERE_DEDANS[0]
	return choix(math.sqrt(rayon ** 2 - e ** 2) for e in (m - l, m + l, m))


def salle_de_la_tour_ronde(P, T, r0, r1, h, n):
	"""À la hauteur du chemin de ronde : deux couloirs voûtés, vers -x et vers -z, et entre eux une petite salle carrée
	à plafond de bois (poutres, torche, meurtrière). T : le fût, qu'on perce ici puis qu'on ajoute à P."""
	etat = R.getstate()  # les bras du coin se tirent après : ils restent comme avant
	demi, naissance = COIN_DEMI, HM + PASSAGE_PIED
	a, b = -COIN_MI - demi, -COIN_MI + demi  # la salle, de a à b en x comme en z
	cle, loin = naissance + demi, r0 + .5
	plafond = cle + .6
	# Chaque couloir est dessiné le long de +z, de la salle (z = -a) au dehors, puis tourné : vers -x, ou vers -z.
	for M, x0, dehors in ((VERS_MOINS_X, -COIN_MI, 1), (tourne_y(math.pi), COIN_MI, -1)):
		T.evider([(M.to_3x3() @ normale, d) for normale, d in volume_voute(x0, demi, HM, naissance, -a - .02, loin)])
		C = Piece("couloir")
		passage(C, x0, demi, HM, naissance, -a, loin, dehors=dehors)
		au_dessus_de_l_arche(C, -a + .01, -1, demi, naissance, cle, plafond, x0)
		place_ = Piece("couloir_place")
		place_.greffer(C, M)
		hors_du_tube(place_, r0, r1, h, n)
		P.greffer(place_, Matrix.Identity(4))
	P.greffer(T, Matrix.Identity(4))
	L, m = b - a, (a + b) / 2
	boite(P, (m, HM - .12, m), (L + .02, .14, L + .02), "pierre", sub=(3, 1, 3), desordre=.01, faces="Y", ton=.9, uvd=(0, 0))
	boite(P, (b + .1, HM, m), (.2, plafond - HM, L), "pierre", sub=(2, 3, 2), bruit=.02, faces="x", uvd=(0, 0))
	boite(P, (m, HM, b + .1), (L, plafond - HM, .2), "pierre", sub=(2, 3, 2), bruit=.02, faces="z", uvd=(0, 0))
	boite(P, (m, plafond, m), (L, .08, L), "bois", sub=(4, 1, 1), desordre=.01, faces="y", ton=.7)
	for z in (a + L * .3, a + L * .7):
		poutre(P, (a, plafond - .12, z), (b, plafond - .12, z), .22)
	fente_jetee(b - .02, HM + .7, m, -1, "x", h=1.0)
	for F in fentes_du_coin():
		meurtriere_ouverte(P, F, _bout_du_coin(r0 + (r1 - r0) * (HM + 1) / h, max) - b)
	R.setstate(etat)


def tour_carree(P):
	"""La tour au milieu d'un pan, percée à la hauteur du chemin de ronde (le passage va le long de x)."""
	X, h, G = 4.3, 9.6 + REHAUSSE, 5.7
	T = Piece("tour")
	fut(T, (0, 0, 0), X, X, h, .22)
	for s in (-1, 1):
		fente_jetee(0, 4.2, s * (X / 2 - .08), s)
		fente_jetee(0, 7.4 + REHAUSSE, s * (X / 2 - .14), s)
	bout = X / 2 + .3
	T.evider(volume_voute(-PASSAGE_MI, PASSAGE_DEMI, HM, HM + PASSAGE_PIED, -bout, bout, M=VERS_X))
	P.greffer(T, Matrix.Identity(4))
	# Le passage va jusqu'aux faces de la tour (le fruit les rentre un peu en haut).
	face = X / 2 - .22 * (HM + PASSAGE_PIED) / h
	Q_ = Piece("passage")
	passage(Q_, -PASSAGE_MI, PASSAGE_DEMI, HM, HM + PASSAGE_PIED, -face, face, dehors=1)
	P.greffer(Q_, VERS_X)
	etat = R.getstate()
	epais = X / 2 - .22 * (HM + 1) / h + .02 - (PASSAGE_DEMI - PASSAGE_MI)
	for x in FENTES_DE_LA_TOUR:
		meurtriere_ouverte(P, vers_le_dehors(x), epais)
	R.setstate(etat)
	etais(P, G, G, X - .3, X - .3, h)
	hourd(P, G, G, h, 2.5)
	toit(P, (0, h + 2.45, 0), G / 2 + .55, 6.6, k=6)
	poutre(P, (0, h + 8.8, 0), (0, h + 10.4, 0), .1, "fer")
	P.choc("CollisionPilier", (0, HM / 2, 0), (X, HM, X))
	chocs_du_passage(P, X, X, h, FENTES_DE_LA_TOUR, epais)
	P.torches.append((Vector((0, HM + 1.55, PASSAGE_MI + PASSAGE_DEMI - .45)), math.pi))  # contre le mur côté cour


def vers_le_dehors(x):
	"""Le repère d'une meurtrière du passage d'une tour, à x : le sol du passage, contre son mur du dehors."""
	return Matrix.Translation((x, HM, PASSAGE_MI - PASSAGE_DEMI)) @ tourne_y(math.pi)


FENTES_DE_LA_TOUR = (-1.0, 1.0)  # PROVISOIRE : les x des meurtrières des tours carrées, vers le dehors
FENTES_DE_LA_PORTE = (-3.2, 0.0, 3.2)  # et celles du passage au-dessus de la grande porte


def chocs_du_passage(P, long, large, h, fentes=(), face=None):
	"""Autour d'un passage le long de x, dans un bloc long × large (x, z) qui monte jusqu'à h : ses deux murs et sa voûte.
	fentes : les x des meurtrières du mur du dehors ; face : l'épaisseur de ce mur là où elles sont (le fruit le rentre),
	pour que rien d'invisible ne dépasse devant elles."""
	a, b = PASSAGE_MI - PASSAGE_DEMI, PASSAGE_MI + PASSAGE_DEMI
	prof = face or a + large / 2
	chocs_perces(P, vers_le_dehors(0), "CollisionPassageDehors", -long / 2, long / 2, 0, h - HM, prof, [-x for x in fentes], niche_de(prof))
	P.choc("CollisionPassageCour", (0, (HM + h) / 2, (b + large / 2) / 2), (long, h - HM, large / 2 - b))
	bas = HM + PASSAGE_PIED + PASSAGE_DEMI * .7  # la voûte arrête un peu plus bas que sa clé : on ne s'y cogne pas dans le vide
	P.choc("CollisionVoute", (0, (bas + h) / 2, PASSAGE_MI), (long, h - bas, b - a))


def pan(nom, porte=0, graine=11):
	"""Un pan de 20 m. porte : -1 ou 1, la moitié (en x) qui a une porte."""
	R.seed(graine)
	P = Piece(nom)
	P.choc("Collision", (0, HM / 2, 0), (20, HM, EP))
	for s in (-1, 1):
		x0, x1 = (-10, -2.0) if s < 0 else (2.0, 10)
		if s == porte:
			moitie_percee(P, x0, x1, s * PORTE_X)
		else:
			moitie(P, x0, x1, (s * 4.0, s * 8.6))
	tour_carree(P)
	return lier(P, coulures=((HM, 2.6), (9.6, 3.2))), P


def coursive(P, x0, x1, garde):
	"""Le chemin de ronde en bois, côté cour, au niveau du haut du mur. garde : où court la rambarde."""
	z, y, L = EP / 2, HM - .1, x1 - x0
	g0, g1 = garde
	n = max(2, round(L / 2.4))
	for i in range(n + 1):
		x = x0 + .2 + i * (L - .4) / n
		poutre(P, (x, -.2, z + 1.75), (x, y - .1, z + 1.75), .26)
		poutre(P, (x, y - 1.6, z), (x, y - .15, z + 1.2), .2)
		poutre(P, (x, y - .1, z - .1), (x, y - .1, z + 2.05), .22)
		if g0 <= x <= g1:
			poutre(P, (x, y, z + 1.87), (x, y + 1.15, z + 1.87), .15)
	for x in garde:
		poutre(P, (x, y, z + 1.87), (x, y + 1.15, z + 1.87), .15)
	poutre(P, (x0, y - .3, z + 1.75), (x1, y - .3, z + 1.75), .26)
	for k in range(6):
		boite(P, ((x0 + x1) / 2, y + .01, z + .17 + k * .335), (L, .08, .31), "bois", desordre=.015, ton=Q(.65, 1.05), faces="xXzZYy" if k in (0, 5) else "xXYy")
	poutre(P, (g0, y + 1.12, z + 1.87), (g1, y + 1.12, z + 1.87), .14)
	poutre(P, (g0, y + .62, z + 1.87), (g1, y + .62, z + 1.87), .1)
	P.choc("CollisionCoursive", ((x0 + x1) / 2, HM - .15, z + 1.0), (L, .3, 2.05))
	P.choc("CollisionRambarde", ((g0 + g1) / 2, HM + .5, z + 1.87), (g1 - g0, 1.1, .16))


def escalier(P, bas, haut):
	"""Une volée de bois, en x de « bas » à « haut », puis un palier de 0,75 m. Dessous fermé de planches."""
	n, z, sens = 22, EP / 2 + 2.85, 1 if haut > bas else -1
	L, large = abs(haut - bas), 1.5
	for s in (-1, 1):
		poutre(P, (bas, -.1, z + s * .7), (haut, HM - .14, z + s * .7), .14, ep2=.34)
	for i in range(n):
		boite(P, (bas + sens * (i + .55) * L / n, HM * (i + 1) / n - .07, z), (L / n + .1, .07, large), "bois", desordre=.012, ton=Q(.65, 1.05))
	k = round(L / .36)
	for i in range(k):  # le côté, planche par planche
		x = bas + sens * (i + .5) * L / k
		h = max(.2, HM * (i + .5) / k - .16)
		boite(P, (x, -.2, z + .7), (L / k * .97, h + .2, .07), "bois", ton=Q(.6, 1.0), faces="xXZz")
	for i in range(5):
		x = bas + sens * (.3 + i * (L - .5) / 4)
		y = HM * abs(x - bas) / L
		poutre(P, (x, y - .1, z + .7), (x, y + 1.05, z + .7), .12)
	poutre(P, (bas + sens * .3, 1.25, z + .7), (haut - sens * .2, HM + .9, z + .7), .12)
	fin = haut + sens * .75
	boite(P, ((haut + fin) / 2, HM - .09, z), (.75, .08, large), "bois", ton=.85)
	boite(P, ((haut + fin) / 2, -.2, z + .7), (.75, HM + .1, .07), "bois", faces="Z", ton=.7)
	P.choc("CollisionPalier", ((haut + fin) / 2, HM / 2, z), (.75, HM, large))
	bords = [(bas - sens * .15, -.3), (haut, HM), (haut, -.3)]
	P.choc_plein("CollisionEscalier", [(x, y, z + s * large / 2) for x, y in bords for s in (-1, 1)])
	P.choc_plein("CollisionRampe", [(x, y + d, z + .7 + e) for x, y in ((bas, 0), (haut, HM)) for d in (0, 1.05) for e in (-.04, .08)])


def tour_ronde(P):
	r, h, n = 3.5, 10.5, 22
	T = Piece("tour_ronde")
	tube(T, (0, 0, 0), r + .3, r - .1, h, "pierre", n=n, k=10, bruit=.08)
	tube(P, (0, -.5, 0), r + .8, r + .32, 2.2, "moellon", n=n, k=2, bruit=.15, taille=.9)
	tube(P, (0, 1.7, 0), r + .34, r + .2, .12, "moellon", n=n, k=1)
	for a in (0, 45, 90):  # les fausses fentes d'avant : leur tirage au sort seulement
		for y in (3.6, 7.2):
			t = math.radians(a)
			cadre_de_fente(Piece("jetee"), place(math.sin(t) * (r + .1), y, math.cos(t) * (r + .1), t), 1.4, .26)
	salle_de_la_tour_ronde(P, T, r + .3, r - .1, h, n)
	G, n = r + 1.0, 12
	bord = lambda i, y, f=1.0: Vector((math.sin(2 * math.pi * i / n) * G * f, y, math.cos(2 * math.pi * i / n) * G * f))
	for i in range(n):
		poutre(P, bord(i, h - .2), bord(i, h + 2.5), .24)
		poutre(P, bord(i, h), bord(i + 1, h), .26)
		poutre(P, bord(i, h + 2.45), bord(i + 1, h + 2.45), .2)
		poutre(P, bord(i, h - 1.7, .76), bord(i, h - .1, .98), .2)
		d = bord(i + 1, 0) - bord(i, 0)
		for k in range(7):
			c, bas = bord(i, 0).lerp(bord(i + 1, 0), (k + .5) / 7), Q(-.22, .02)
			fendue = k in (3, 4) and i % 2
			for y0, y1 in ((bas, 1.25), (1.6, 2.45)) if fendue else ((bas, 2.45),):
				boite(P, (c.x, h + y0, c.z), (d.length / 7 * .97, y1 - y0, .07), "bois", tourne=math.atan2(d.x, d.z) - math.pi / 2,
					ton=Q(.62, 1.05), faces="xXZ" + ("Yy" if fendue else "y"))
	rond = [bord(i, h - .05) for i in range(n)][::-1]
	P.face(rond, [(p.x, p.z) for p in rond], "bois", .5)
	toit(P, (0, h + 2.4, 0), G + .65, 8.2, n=14, k=6)
	poutre(P, (0, h + 10.4, 0), (0, h + 12.0, 0), .1, "fer")
	cercle = lambda rayon, y: [(math.sin(math.pi * i / 6) * rayon, y, math.cos(math.pi * i / 6) * rayon) for i in range(12)]
	rayon = lambda y: r + .35 - .35 * (y + .3) / (h + .3)
	P.choc_plein("CollisionPilier", cercle(r + .35, -.3) + cercle(rayon(HM), HM))
	# Au-dessus du sol du chemin de ronde : la pierre autour de la salle et des deux couloirs.
	a, b = -COIN_MI - COIN_DEMI, -COIN_MI + COIN_DEMI
	R_ = r + .4
	bas = HM + PASSAGE_PIED + COIN_DEMI * .7
	m, l, haut = -COIN_MI, MEURTRIERE_DEDANS[0], HM + NICHE_H
	# L'est et le nord sont percés d'une niche et de sa meurtrière, à z = m (est) et à x = m (nord).
	for nom, (x0, x1, z0, z1, y0, y1) in {
			"CollisionTourEst": (b, R_, -R_, m - l, HM, h), "CollisionTourEst2": (b, R_, m + l, R_, HM, h), "CollisionTourEst3": (b, R_, m - l, m + l, haut, h),
			"CollisionTourNord": (-R_, m - l, b, R_, HM, h), "CollisionTourNord2": (m + l, b, b, R_, HM, h), "CollisionTourNord3": (m - l, m + l, b, R_, haut, h),
			"CollisionTourCoin": (-R_, a, -R_, a, HM, h), "CollisionVouteOuest": (-R_, b, a, b, bas, h), "CollisionVouteSud": (a, b, -R_, a, bas, h)}.items():
		P.choc_plein(nom, [(x, y, z) for y in (y0, y1) for x, z in rond_coupe(rayon(y), x0, x1, z0, z1)])
	dessin = _bout_du_coin(r + .3 - .4 * (HM + 1) / h, max) - b  # où finit l'ébrasement dessiné (salle_de_la_tour_ronde)
	niche = niche_de(dessin)
	for F, nom in zip(fentes_du_coin(), ("CollisionNicheEst", "CollisionNicheNord")):
		chocs_perces(P, F @ Matrix.Translation((0, 0, niche)), nom, -l, l, 0, NICHE_H,
			_bout_du_coin(rayon(haut), min) - b - niche, [0], long=dessin - niche)
	P.choc_plein("CollisionGalerie", cercle(G, h) + cercle(G, h + 2.45))
	# Contre le mur est de la salle, entre sa niche et celle du nord.
	P.torches.append((Vector((b - .45, HM + 1.55, (m + l + b) / 2)), -math.pi / 2))


def coin(nom, volee, graine=22):
	"""Tour ronde et deux bras de 10 m, vers -x et -z : la cour est de ce côté. volee : un escalier, le long du bras « x » ou « z »."""
	R.seed(graine)
	P = Piece(nom)
	tour_ronde(P)
	x, z = Piece("bras_x"), Piece("bras_z")
	moitie(x, 2.9, 10, (5.2, 8.4))
	# Une rambarde s'arrête à 4,70 m : du palier au chemin de ronde, le héros passe large.
	x.choc("CollisionBrasX", (5, HM / 2, 0), (10, HM, EP))
	coursive(x, 2.95, 10, (4.7 if volee else 2.82, 9.9))
	if volee == "x":
		escalier(x, 10.9, 3.7)
	moitie(z, -10, -2.9, (-5.2, -8.4))
	z.choc("CollisionBrasZ", (-5, HM / 2, 0), (10, HM, EP))
	coursive(z, -10, -2.95, (-9.9, -4.7 if volee else -2.82))
	if volee == "z":
		escalier(z, -10.9, -3.7)
	P.greffer(x, tourne_y(math.pi))
	P.greffer(z, tourne_y(-math.pi / 2))
	return lier(P, coulures=((HM, 2.6), (10.5, 3.4))), P


def porte_ouest(nom="porte_ouest", graine=23):
	"""20 m : passage de 3 m entre deux tours, logis de bois au-dessus, une aile de 5 m de chaque côté."""
	R.seed(graine)
	P = Piece(nom)
	D, dm, naissance, cle, X, h = 5.2, 1.5, 3.3, 4.8, 3.5, 8.6 + REHAUSSE_PORTE
	T = Piece("tours_de_la_porte")  # percées d'un bout à l'autre, à la hauteur du chemin de ronde
	for s in (-1, 1):
		fut(T, (s * 3.35, 0, 0), X, D, h, .16, base=0)
		boite(P, (s * 3.42, -.4, 0), (3.35, 1.7, D + .5), "moellon", sub=(4, 2, 6), bruit=.1, fruit=.05, faces="xXzZY", taille=.9, uvd=(0, 0))
		fente_jetee(s * 3.35, 3.6, -D / 2 + .06, -1)
		fente_jetee(s * 3.35, 3.6, D / 2 - .06, 1)
		moitie(P, *((-10, -4.9) if s < 0 else (4.9, 10)), (s * 7.4,))
		cote = "Gauche" if s < 0 else "Droite"
		P.choc("CollisionTour" + cote, (s * 3.3, HM / 2, 0), (3.6, HM, 5.4))  # jusqu'aux battants, à 2,7 m
		P.choc("CollisionCote" + cote, (s * 7.5, HM / 2, 0), (5, HM, EP))
	T.evider(volume_voute(-PASSAGE_MI, PASSAGE_DEMI, HM, HM + PASSAGE_PIED, -5.6, 5.6, M=VERS_X))
	P.greffer(T, Matrix.Identity(4))
	etat = R.getstate()
	face = 3.35 + X / 2 - .16 * (HM + PASSAGE_PIED) / h
	C = Piece("passage_de_la_porte")
	passage(C, -PASSAGE_MI, PASSAGE_DEMI, HM, HM + PASSAGE_PIED, -face, face, dehors=1)
	P.greffer(C, VERS_X)
	R.setstate(etat)
	chocs_du_passage(P, 2 * (3.3 + 1.8), 5.4, h, FENTES_DE_LA_PORTE, D / 2 - .16 * (HM + 1) / h + .02 - (PASSAGE_DEMI - PASSAGE_MI))
	P.torches.append((Vector((0, HM + 1.55, PASSAGE_MI + PASSAGE_DEMI - .45)), math.pi))
	montants(P, 0, dm, 0, naissance, 0, D + .24, (.36, .5))
	for sens in (-1, 1):
		au_dessus_de_l_arche(P, sens * (D / 2 - .12), sens, dm, naissance, cle, h, n=10)
	arche(P, -D / 2 - .12, -D / 2 + .75, dm, naissance, cle, .62)
	arche(P, D / 2 - .75, D / 2 + .12, dm, naissance, cle, .62)
	joints(P, dm, naissance, cle, .36, (-D / 2 - .12, -D / 2 + .75), (D / 2 - .75, D / 2 + .12))
	voute = lambda i: (math.cos(math.pi * i / 10) * (dm + .1), naissance + math.sin(math.pi * i / 10) * (cle - naissance + .1))
	for i in range(10):
		A, B = voute(i), voute(i + 1)
		P.face([(*A, -D / 2 + .7), (*A, D / 2 - .7), (*B, D / 2 - .7), (*B, -D / 2 + .7)], [(0, i * .5), (D, i * .5), (D, i * .5 + .5), (0, i * .5 + .5)], "moellon", .7)
	P.choc("CollisionArche", (0, (cle + HM) / 2, 0), (3.2, HM - cle, D))
	etat = R.getstate()  # après le mur au-dessus de l'arche, que la meurtrière du milieu perce aussi
	for x in FENTES_DE_LA_PORTE:
		meurtriere_ouverte(P, vers_le_dehors(x), D / 2 - .16 * (HM + 1) / h + .02 - (PASSAGE_DEMI - PASSAGE_MI))
	R.setstate(etat)
	for i in range(8):  # la herse, relevée
		poutre(P, (-1.3 + i * .37, 3.75, -D / 2 + 1.0), (-1.3 + i * .37, 5.2, -D / 2 + 1.0), .07, "fer", faces="xXzZy")
	for y in (4.05, 4.5):
		poutre(P, (-1.45, y, -D / 2 + 1.0), (1.45, y, -D / 2 + 1.0), .06, "fer")
	LX, LZ = 10.6, 6.6
	for i in range(6):
		x = -LX / 2 + .4 + i * (LX - .8) / 5
		poutre(P, (x, h - .12, -LZ / 2 - .25), (x, h - .12, LZ / 2 + .25), .26)
		for s in (-1, 1):
			poutre(P, (x, h - 1.6, s * (D / 2 - .1)), (x, h - .2, s * (LZ / 2 - .1)), .2)
	hourd(P, LX, LZ, h + .12, 2.7)
	bati(P, (0, h + 2.8, 0), LX, LZ, 4.6, .75, n=8, k=5, creux=.3)
	for s in (-1, 1):
		for e in (-1, 1):
			poutre(P, (s * (LX / 2 + .78), h + 2.2, e * (LZ / 2 + .85)), (s * (LX / 2 + .78), h + 8.1, -e * .5), .24)
	return lier(P, coulures=((h, 2.8), (HM, 2.6))), P
