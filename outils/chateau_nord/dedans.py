"""dedans.py : l'intérieur de la grande tour et de la tour de guet, et leurs battants.

On ne refait que ce qui se voit : les collisions, l'escalier rond, les portes et le tremplin
restent ceux de donjon_ouvert.tscn et de tour_ouverte.tscn, aux mêmes mesures.
"""
from murs import *

SOL, HAUT = .96, 11.9  # de la salle


def grande_salle(nom="grande_salle", graine=41):
	R.seed(graine)
	P = Piece(nom)
	M, e = 5.89, .2
	k = dict(sub=(11, 10, 11), bruit=.03, uvd=(0, 0))
	for s, face in ((1, "x"), (-1, "X")):
		boite(P, (s * (M + e / 2), SOL - .06, 0), (e, HAUT - SOL + .1, 2 * M + .1), "pierre", faces=face, **k)
	boite(P, (0, SOL - .06, -M - e / 2), (2 * M + .1, HAUT - SOL + .1, e), "pierre", faces="Z", **k)
	F = Piece("face")
	boite(F, (0, SOL - .06, M + e / 2), (2 * M + .1, HAUT - SOL + .1, e), "pierre", faces="z", **k)
	F.evider(volume_boite(-1.77, 0, M - 1, 1.77, 5.36, M + 1))
	au_dessus_de_l_arche(F, M, -1, 1.47, 3.4, 4.98, 5.36)
	P.greffer(F, place(0, 0, 0))
	arche(P, M - .12, M + .12, 1.47, 3.4, 4.98, .5, n=11)
	montants(P, 0, 1.47, SOL, 3.4, M, .24, (.45, .6))
	boite(P, (0, SOL - .02, .4), (2 * M, .02, 2 * M + .8), "moellon", faces="Y", sub=(8, 1, 8), uvd=(0, 0))
	for s in (-1, 1):  # un pied de moellons, contre les murs libres
		boite(P, (-M + .06, SOL, s * 2.95), (.14, .9, 5.92), "moellon", faces="XY", sub=(1, 1, 6), bruit=.02, uvd=(s, 0))
	_plafond(P, M)
	_volee(P, (4.74, SOL, 3.6), (4.74, 5.0, -3.59))
	_volee(P, (3.59, 5.0, -4.74), (-3.59, 9.05, -4.74))
	_volee(P, (-4.74, 9.05, -3.59), (-4.74, 13.22, 3.8))
	for x, y in ((4.74, 5.0), (-4.74, 9.05)):
		for i in range(6):
			boite(P, (x, y - .08, -5.68 + i * .383), (2.3, .08, .37), "bois", desordre=.01, ton=Q(.65, 1.05))
		for z in (-5.5, -3.9):
			poutre(P, (x - 1.15, y - .2, z), (x + 1.15, y - .2, z), .22)
	poutre(P, (3.89, SOL, -3.89), (3.89, 4.8, -3.89), .42)
	poutre(P, (-3.89, SOL, -3.89), (-3.89, 8.9, -3.89), .42)
	for a, b in (((3.89, 3.6, -3.89), (4.9, 4.75, -3.89)), ((-3.89, 7.6, -3.89), (-4.9, 8.75, -3.89))):
		poutre(P, a, b, .2)
	_trappe(P)
	for x, y, z, r, h in ((4.2, SOL, -.5, .45, 1.15), (5.25, SOL, -.55, .5, 1.25), (4.15, SOL, -1.6, .42, 1.1)):  # sous l'escalier
		tonneau(P, x, y, z, r, h)
	for x, y, z, c in ((5.2, SOL, -1.75, 1.1), (4.2, SOL, -2.65, .95), (5.25, SOL, -2.75, .85), (5.2, SOL + 1.1, -1.7, .75)):
		caisse(P, x, y, z, c)
	for i in range(6):  # les écussons des trophées, sur le mur de gauche en entrant
		_ecusson(P, -M + .1, 2.55 + 2.75 * (i % 2), -2.3 + 3.0 * (i // 2))
	return lier(P, rayons=16, portee=1.6, y_sol=SOL, humide=0), P


def tonneau(P, x, y, z, r, h):
	for bas, r0, r1 in ((0, .84, 1), (.5, 1, .84)):
		tube(P, (x, y + bas * h, z), r * r0, r * r1, h / 2, "bois", n=12, k=1, ton=Q(.75, 1))
	rond = [(x + math.sin(math.pi * i / 6) * r * .84, y + h - .04, z + math.cos(math.pi * i / 6) * r * .84) for i in range(12)]
	P.face(rond, [(p[0], p[2]) for p in rond], "bois", .8)
	for v in (.08, .3, .66, .88):
		tube(P, (x, y + v * h - .03, z), r * (1.02 - .62 * (v - .5) ** 2), r * (1.02 - .62 * (v - .5) ** 2), .06, "fer", n=12, k=1)


def caisse(P, x, y, z, c):
	a = Q(-.12, .12)
	boite(P, (x, y, z), (c * .94, c * .97, c * .94), "bois", tourne=a, ton=Q(.7, 1), uvd=(Q(0, 2), Q(0, 2)), faces="xXzZY")
	I = Piece("cadre")
	for s in (-1, 1):
		for t in (-1, 1):
			poutre(I, (s * c * .46, 0, t * c * .46), (s * c * .46, c, t * c * .46), .1)
			poutre(I, (-c * .5, (c - .06) if t > 0 else .06, s * c * .46), (c * .5, (c - .06) if t > 0 else .06, s * c * .46), .1)
	P.greffer(I, place(x, y, z, a))


def _plafond(P, M):
	"""Planches et poutres, percées au-dessus de la dernière volée."""
	for x0, z0, x1, z1 in ((-3.5, -M, M, M), (-M, -M, -3.5, -3.3), (-M, 2.1, -3.5, M)):
		n = max(1, round((z1 - z0) / .4))
		for i in range(n):
			w = (z1 - z0) / n
			boite(P, ((x0 + x1) / 2, HAUT - .02, z0 + (i + .5) * w), (x1 - x0, .06, w * .97), "bois", faces="yzZ", ton=Q(.55, .9), uvd=(Q(0, 2), Q(0, 2)))
	for x in (-3.4, -1.1, 1.2, 3.5):
		poutre(P, (x, HAUT - .2, -M), (x, HAUT - .2, M), .34, faces="xXzZ")
	poutre(P, (-M, HAUT - .15, -3.3), (-3.4, HAUT - .15, -3.3), .26)
	poutre(P, (-M, HAUT - .15, 2.1), (-3.4, HAUT - .15, 2.1), .26)


def _volee(P, bas, haut, large=2.3):
	"""Marches de bois entre deux limons ; la rampe est du côté de la salle."""
	a, b = Vector(bas), Vector(haut)
	plat = Vector((b.x - a.x, 0, b.z - a.z))
	long, sens = plat.length, plat.normalized()
	cote = Vector((sens.z, 0, -sens.x))
	if cote.dot(Vector((-a.x, 0, -a.z))) < 0:
		cote = -cote
	n = round(long / .36)
	angle = math.atan2(sens.x, sens.z)
	for i in range(n):
		c = a.lerp(b, (i + .5) / n)
		y = a.y + (b.y - a.y) * (i + 1) / n
		boite(P, (c.x, y - .1, c.z), (large - .1, .08, long / n + .08), "bois", tourne=angle, desordre=.01, ton=Q(.65, 1.05))
	bas_ = Vector((0, .2, 0))
	for s in (-1, 1):
		d = cote * (s * (large / 2 - .08))
		poutre(P, a + d - bas_, b + d - bas_, .14, ep2=.34)
	d = cote * (large / 2 - .06)
	m = max(2, round(long / 1.5))
	for i in range(m + 1):
		c = a.lerp(b, (i + .04) / (m + .08)) + d
		poutre(P, c - bas_, c + Vector((0, 1.05, 0)), .12)
	poutre(P, a + d + Vector((0, 1.05, 0)), b + d + Vector((0, 1.05, 0)), .13)


def _trappe(P):
	"""Le garde-corps autour de la trappe, sur le toit, et le palier de l'estrade."""
	for a, b in (((-3.47, 12.14, -3.25), (-3.47, 12.14, 1.9)), ((-5.8, 12.14, -3.3), (-3.47, 12.14, -3.3))):
		a, b = Vector(a), Vector(b)
		for y in (.55, 1.05):
			poutre(P, a + Vector((0, y, 0)), b + Vector((0, y, 0)), .12)
		m = max(1, round((b - a).length / 1.3))
		for i in range(m + 1):
			c = a.lerp(b, i / m)
			poutre(P, c, c + Vector((0, 1.1, 0)), .14)
	for i in range(5):
		boite(P, (-4.28, 13.16, 4.02 + i * .4), (3.1, .08, .39), "bois", desordre=.01, ton=Q(.65, 1.05))
	boite(P, (-4.28, 12.14, 4.82), (3.0, 1.03, 1.96), "moellon", faces="xXzZ", sub=(3, 1, 2), bruit=.02)


def _ecusson(P, x, y, z, large=1.15, haut=1.5):
	contour = [(-.5, .5), (-.5, -.05), (-.3, -.35), (0, -.5), (.3, -.35), (.5, -.05), (.5, .5)]
	pts = [(z - u * large, y + v * haut) for u, v in contour]
	P.face([(x + .09, b, a) for a, b in pts], pts, "bois", .85)
	for (a, b), (c, d) in zip(pts, pts[1:] + pts[:1]):
		P.face([(x + .09, b, a), (x, b, a), (x, d, c), (x + .09, d, c)], [(0, 0), (.09, 0), (.09, .4), (0, .4)], "fer", 1.0)


def salle_du_guet(nom="salle_du_guet", graine=42):
	"""La salle ronde et le couloir de la porte. Axe à z = -4,03, comme le fût."""
	R.seed(graine)
	P = Piece(nom)
	sol, r, n = .91, 3.93, 24
	F = Piece("rond")
	tube(F, (0, sol - .05, 0), r, r, 17.3, "pierre", n=n, k=15, bruit=.03, dehors=False)
	P.greffer(F, place(0, 0, -4.03))
	P.evider(volume_boite(-1.5, .5, -1.6, 1.5, 3.92, 1.0))
	rond = [(math.sin(2 * math.pi * i / n) * (r + .1), sol - .01, math.cos(2 * math.pi * i / n) * (r + .1) - 4.03) for i in range(n)]
	P.face(rond, [(p[0], p[2]) for p in rond], "moellon", .85)
	for s, face in ((1, "x"), (-1, "X")):
		boite(P, (s * 1.56, sol - .05, .8), (.12, 3.1, 3.4), "pierre", faces=face, sub=(1, 3, 3), bruit=.02, uvd=(0, 0))
	boite(P, (0, sol - .03, 1.0), (3.1, .02, 3.4), "moellon", faces="Y", sub=(3, 1, 3), uvd=(0, 0), ton=.85)
	for i in range(8):
		boite(P, (-1.31 + i * .375, 3.9, .8), (.36, .06, 3.4), "bois", faces="yxX", ton=Q(.6, .95))
	for z in (-.6, .7, 2.0):
		poutre(P, (-1.5, 3.8, z), (1.5, 3.8, z), .2)
	tonneau(P, -2.95, sol, -4.13, .62, 1.4)
	tonneau(P, -1.29, sol, -1.27, .38, .9)
	F = Piece("devant")
	boite(F, (0, sol, 2.32), (3.1, 3.0, .1), "pierre", faces="z", sub=(3, 3, 1), uvd=(0, 0))
	F.evider(volume_boite(-1.227, .5, 2.0, 1.227, 3.85, 2.6))
	au_dessus_de_l_arche(F, 2.27, -1, .927, 2.59, 3.51, 3.86)
	P.greffer(F, place(0, 0, 0))
	montants(P, 0, .927, sol, 2.59, 2.3, .16, (.32, .42))
	return lier(P, rayons=16, portee=1.6, y_sol=sol, humide=0), P


def battant(nom="battant", graine=43):
	"""Un battant de planches ferré, de 1 m sur 2 : porte_battante.gd le met à la taille de l'ouverture."""
	R.seed(graine)
	P = Piece(nom)
	for i in range(6):
		boite(P, ((i - 2.5) / 6, 0, 0), (.163, 2.0, .12), "bois", ton=Q(.7, 1.05), uvd=(Q(0, 2), Q(0, 2)), faces="xXzZYy")
	for y in (.22, 1.0, 1.78):
		for s in (-1, 1):
			boite(P, (0, y - .06, s * .065), (.98, .12, .03), "fer", faces="xXYyzZ")
			for x in (-.42, -.21, 0, .21, .42):
				boite(P, (x, y - .025, s * .085), (.05, .05, .03), "fer", ton=1.0)
	return lier(P, portee=.4, y_sol=-9), P
