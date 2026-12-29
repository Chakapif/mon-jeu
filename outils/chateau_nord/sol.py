"""sol.py : ce qui traîne dans la cour, la charrette de foin et la paille. La terre, ses flaques et ses traces
de pas sont une matière (assets/chateau_nord/sol_cour.gdshader, images de sol_images.py)."""
from etals import *
from etals import _brin

# Paille tombée : x, z (dans le monde), rayon (m), brins. Autour de la charrette, des étals et de l'arène.
PAILLE = [
	(64.8, -20.6, 2.0, 420), (66.0, -17.0, 1.0, 110), (99.0, 18.4, 1.8, 170), (95.8, 20.4, 1.0, 70),
	(80.6, -14.4, 1.2, 160), (74.4, -11.6, 1.0, 90), (86.4, -12.2, 1.1, 110), (63.8, -5.6, 1.0, 110),
	(65.0, -13.8, 1.2, 130), (92.6, -15.2, 1.2, 150), (92.4, -19.0, 1.0, 100), (99.0, -17.4, 2.4, 170),
]


def paille(nom="paille", graine=71):
	"""Des brins couchés par terre, aux places du monde. Un seul maillage : un seul dessin."""
	R.seed(graine)
	P = Piece(nom)
	for x, z, r, n in PAILLE:
		for _ in range(n):
			a, d, t, long = Q(0, 2 * math.pi), r * Q(0, 1) ** .8, Q(0, math.pi), Q(.12, .38)
			A = Vector((x + math.cos(a) * d, Q(.012, .035), z + math.sin(a) * d))
			_couche(P, A, A + Vector((math.cos(t) * long, Q(-.004, .03), math.sin(t) * long)))
	return lier(P, rayons=4, portee=.2, humide=0), P


def _couche(P, a, b):
	"""Un brin à plat, vu d'en haut."""
	d = Vector((b.z - a.z, 0, a.x - b.x)).normalized() * Q(.005, .009)
	P.face([a - d, a + d, b + d * .5, b - d * .5], [(0, 0), (.02, 0), (.02, .3), (0, .3)], "paille", Q(.65, 1.15))


def _roue(P, x, y, z, r=.66, rayons=10):
	"""Une roue cerclée de fer, dans le plan yz."""
	bord = lambda i, k: Vector((x, y + math.cos(2 * math.pi * i / 20) * k, z + math.sin(2 * math.pi * i / 20) * k))
	for i in range(20):
		poutre(P, bord(i, r - .06), bord(i + 1, r - .06), .085, ep2=.1, ton=.9, faces="xXzZ")
		poutre(P, bord(i, r), bord(i + 1, r), .095, "fer", ep2=.025, faces="xXzZ")
	for i in range(rayons):
		poutre(P, bord(i * 20 / rayons, .08), bord(i * 20 / rayons, r - .08), .05, ton=.95, faces="xXzZ")
	poutre(P, (x - .15, y, z), (x + .15, y, z), .19, ton=.8)
	for s in (-1, 1):
		poutre(P, (x + s * .1, y, z), (x + s * .13, y, z), .22, "fer")


def charrette(nom="charrette", graine=72):
	"""Une charrette à deux roues, chargée de foin, posée sur ses brancards. L'avant est vers -z."""
	R.seed(graine)
	P, I = Piece(nom), Piece("caisse")
	axe, L, l, y = .66, 2.5, 1.16, .82
	for k in range(6):  # le plancher
		boite(I, (-l / 2 + (k + .5) * l / 6, y, 0), (l / 6 * .95, .05, L), "bois", ton=Q(.6, 1.0), desordre=.006)
	for x in (-.42, .42):  # les deux longerons, qui deviennent les brancards
		poutre(I, (x, y - .06, L / 2 + .1), (x, y - .06, -L / 2), .11)
		poutre(I, (x, y - .06, -L / 2 + .05), (x * .92, y - .05, -L / 2 - 1.75), .085)
	poutre(I, (-.42, y - .06, -L / 2 - 1.1), (.42, y - .06, -L / 2 - 1.1), .06)
	for s in (-1, 1):  # les ridelles, un peu ouvertes
		for z in (-1.12, -.4, .4, 1.12):
			poutre(I, (s * (l / 2), y - .04, z), (s * (l / 2 + .16), y + .72, z), .06)
		for k in range(3):
			e, h = .04 + k * .052, .1 + k * .24
			boite(I, (s * (l / 2 + e), y + h, 0), (.035, .17, L), "bois", ton=Q(.6, 1.05), desordre=.012)
		poutre(I, (s * (l / 2 + .165), y + .75, -L / 2 - .08), (s * (l / 2 + .165), y + .75, L / 2 + .08), .06)
	for k in range(3):  # le devant et le derrière
		for s in (-1, 1):
			if s > 0 and k == 2:
				continue  # une planche du derrière manque
			boite(I, (0, y + .1 + k * .24, s * (L / 2 - .02)), (l + .1 + k * .1, .17, .035), "bois", ton=Q(.6, 1.0), desordre=.015)
	g = Q(0, 50)

	def tas(i, j):  # le foin
		u, v = i / 8 * 2 - 1, j / 10 * 2 - 1
		h = max(0.0, 1 - abs(u) ** 3) * max(0.0, 1 - abs(v) ** 4)
		q = Vector((-u * (l / 2 + .06 + .08 * h), y + .32 + .62 * h, v * (L / 2 - .06)))
		return q + bosse(q, .16, .35, g)
	I.grille(tas, lambda i, j: (i * .16, j * .24), 8, 10, "paille", .8)
	for _ in range(420):
		u, v = Q(-1, 1), Q(-1, 1)
		c = tas((u + 1) * 4, (v + 1) * 5)
		a = Q(0, 2 * math.pi)
		_brin(I, c, c + Vector((math.cos(a) * Q(.08, .26), Q(-.05, .16), math.sin(a) * Q(.08, .26))))
	M = Matrix.Translation((0, axe, 0)) @ Matrix.Rotation(-math.asin((y - .1) / (L / 2 + 1.75)), 4, "X") @ Matrix.Translation((0, -axe, 0))
	P.greffer(I, M)
	poutre(P, (-.82, axe, 0), (.82, axe, 0), .09)
	for s in (-1, 1):
		_roue(P, s * .82, axe, 0)
	P.choc("CollisionCharrette", (0, .85, 0), (1.8, 1.7, 2.7))
	P.choc("CollisionBrancards", (0, .3, -2.1), (1.0, .6, 1.6))
	return lier(P, rayons=16, portee=.8, humide=.3), P
