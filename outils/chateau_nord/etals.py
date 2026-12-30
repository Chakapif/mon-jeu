"""etals.py : les étals des marchands, l'allée de pavés et le mannequin de la cour.

scenes/chateau_nord/etals.tscn les pose aux places de scenes/marche.tscn, avec leurs collisions (à la main : à revoir
si un modèle change, test_chateau_nord.gd les compare) ; le client est vers +z. Les vraies armes d'Isaure sont des objets à part (objets.py), dans la scène.
"""
from allees import _distance
from dedans import *

TABLE = .93  # hauteur du plateau : les marchandises sont posées dessus


def _abri(P, avant=2.55, arriere=3.2, L=1.56, z0=-2.05, z1=.97, ton=1.0, fond=True):
	"""Quatre poteaux de bois brut, une toile lourde qui pend entre eux, et une autre dans le dos."""
	for s in (-1, 1):
		for z, h in ((z0, arriere), (z1, avant + .12)):
			tube(P, (s * L, -.1, z), .105, .075, h + .2, "bois", n=7, k=3, bruit=.03, taille=.5, ton=Q(.75, 1))
			tube(P, (s * L, h - .2, z), .1, .1, .09, "corde", n=7, k=1)
		poutre(P, (s * L, arriere - .02, z0 - .25), (s * L, avant - .12, z1 + .75), .1)
	poutre(P, (-L - .35, arriere, z0), (L + .35, arriere, z0), .1)
	poutre(P, (-L - .4, avant - .02, z1 + .62), (L + .4, avant - .02, z1 + .62), .09)
	g, large, zf, zd = Q(0, 50), L + .42, z1 + .95, z0 - .3

	def dessus(u, v):  # u de 0 à 1 en largeur, v de l'avant vers l'arrière
		creux = .17 * math.sin(math.pi * u) * math.sin(math.pi * min(1, max(0, v)))
		q = Vector(((2 * u - 1) * large, avant + (arriere - avant) * v + .1 - creux, zf + (zd - zf) * v))
		return q + bosse(q, .05, .8, g)

	_laizes(P, dessus, 5, 2 * large, zf - zd, ton)
	_pan_use(P, lambda u: dessus(u, 0), 2 * large, .3, ton * .92)
	for u in (0, 1):
		_pan_use(P, lambda t: dessus(u, t if u else 1 - t), zf - zd, .2, ton * .92)
	if fond:
		def dos(i, j):
			x, y = (2 * i / 16 - 1) * (L + .1), .12 + (arriere - .1) * j / 5
			q = Vector((x, y, z0 - .12 + .07 * math.sin(i * 1.45) * (1.25 - j / 5)))
			return q + bosse(q, .04, .6, g)
		_drap(P, dos, 16, 5, 2 * L, arriere, ton * .8)


def _laizes(P, p, n, large, long, ton=1.0):
	"""Des bandes de toile cousues, chacune sa teinte ; une pièce rapportée ici ou là."""
	for k in range(n):
		_drap(P, lambda i, j: p((k + i / 3) / n, j / 8), 3, 8, large / n, long, ton * Q(.72, 1.08))
		if R.random() < .6:
			u, v, a, b = (k + Q(.1, .35)) / n, Q(.1, .6), Q(.35, .55) / n, Q(.12, .22)
			P.grille(lambda i, j: Vector(p(u + a * i / 2, v + b * j / 2)) + Vector((0, .012, 0)), lambda i, j: (a * large * i / 2, b * long * j / 2), 2, 2, "toile", ton * Q(.5, .7))


def _pan_use(P, haut, large, chute, ton=1.0):
	"""Le bord qui pend : presque droit, effiloché ; chaque bande de toile a sa longueur."""
	n, bandes = max(8, round(large / .08)), max(1, round(large / .75))
	longs = [chute * Q(.84, 1.12) for _ in range(bandes + 1)]
	bas = [longs[i * bandes // n] + .014 * math.sin(i * .5) + Q(-.009, .009) for i in range(n + 1)]
	pli = Q(0, 6)
	_drap(P, lambda i, j: Vector(haut(i / n)) + Vector((0, -(1 - j) * bas[i], (1 - j) * .035 * math.sin(i * .4 + pli))), n, 1, large, chute, ton)


def _drap(P, p, ni, nj, large, haut, ton=1.0, m="toile"):
	"""Une toile vue des deux côtés."""
	uv = lambda i, j: (large * i / ni, haut * j / nj)
	P.grille(p, uv, ni, nj, m, ton)
	recul = lambda i, j: Vector(p(i, j)) + (Vector(p(max(i - 1, 0), j)) - Vector(p(min(i + 1, ni), j))).cross(
		Vector(p(i, max(j - 1, 0))) - Vector(p(i, min(j + 1, nj)))).normalized() * .012 * -1
	P.grille(lambda i, j: recul(ni - i, j), lambda i, j: uv(ni - i, j), ni, nj, m, ton * .75)


def _table(P, L=2.8, D=1.05, z=1.25, nappe=None):
	n = 5
	for i in range(n):
		boite(P, (Q(-.03, .03), TABLE - .07, z - D / 2 + (i + .5) * D / n), (L + Q(-.08, .06), .07, D / n - .012), "bois", desordre=.012, ton=Q(.7, 1.05), uvd=(Q(0, 2), Q(0, 2)))
	for s in (-1, 1):
		for t in (-1, 1):
			poutre(P, (s * (L / 2 - .1), 0, z + t * (D / 2 - .03)), (s * (L / 2 - .32), TABLE - .07, z + t * (D / 2 - .16)), .1)
		poutre(P, (s * (L / 2 - .2), .32, z - D / 2 + .05), (s * (L / 2 - .2), .32, z + D / 2 - .05), .08)
	poutre(P, (-L / 2 + .1, .36, z), (L / 2 - .1, .36, z), .08)
	if nappe:
		a, b, ton = nappe
		bas = [.38 + .03 * math.sin(i * .8) + Q(-.025, .025) for i in range(13)]

		def tissu(i, j):
			x = a + (b - a) * i / 12
			y, zz = ((TABLE + .008, z - D / 2 + .1), (TABLE + .012, z), (TABLE + .008, z + D / 2 - .02), (TABLE - .06, z + D / 2 + .035), (TABLE - bas[i], z + D / 2 + .05 + .03 * math.sin(i * 1.7)))[4 - j]
			return Vector((x, y, zz))
		_drap(P, tissu, 12, 4, b - a, 1.4, ton, "drap")


def _lame(P, x, y0, z, h):
	"""Une lance debout contre le râtelier."""
	poutre(P, (x, y0, z + .22), (x + Q(-.05, .05), h, z), .042)
	tourner(P, (x, h - .02, z), [(.03, 0), (.055, .1), (.0, .42)], "acier", n=4, plat=.35)


def etal_armes(nom="etal_armes", graine=51):
	R.seed(graine)
	P = Piece(nom)
	_abri(P)
	_table(P, nappe=(-.6, .75, 1.0))
	for s in (-1, 1):  # le râtelier du fond
		poutre(P, (s * .98, 0, -1.72), (s * .98, 1.75, -1.95), .1)
		poutre(P, (s * .98, 0, -2.0), (s * .98, .9, -1.86), .08)
	for y, z in ((.32, -1.72), (1.38, -1.84)):
		poutre(P, (-1.15, y, z), (1.15, y, z), .1)
		for i in range(8):
			tube(P, (-.95 + i * .27, y + .02, z + .06), .018, .018, .12, "fer", n=5, k=1)
	for x, h in ((-1.32, 2.5), (-1.22, 2.3), (1.27, 2.42)):
		_lame(P, x, 0, -1.7, h)
	_arc(P, (1.02, 1.9, -1.72), 1.45)
	tonneau(P, -1.62, 0, .2, .27, .62)  # des flèches, dans un petit tonneau
	for i in range(13):
		a, r = Q(0, 6.28), Q(.02, .19)
		x, z, d = -1.62 + math.cos(a) * r, .2 + math.sin(a) * r, Vector((math.cos(a) * .1, 0, math.sin(a) * .1))
		haut = Vector((x, Q(.98, 1.12), z)) + d
		poutre(P, (x, .5, z), haut, .013)
		for q in (0, 1.57):
			u = Vector((math.cos(q) * .017, 0, math.sin(q) * .017))
			for v in (u, -u):
				P.face([haut - v * .4 - Vector((0, .12, 0)), haut + v * .4 - Vector((0, .12, 0)), haut + v, haut - v], [(0, 0), (.03, 0), (.03, .12), (0, .12)], "plume")
	_rondache(P, (-1.58, 1.72, 1.13), .42, 0, -.06)  # accrochée au poteau de gauche, vers le client
	caisse(P, 1.15, 0, -.95, .62)
	boite(P, (1.15, .63, -.95), (.5, .1, .4), "cuir", desordre=.03, sub=(3, 1, 3), bruit=.02, taille=.3)
	return lier(P, rayons=16, portee=1.5, humide=0), P


def _arc(P, milieu, h):
	"""Un arc long, pendu à plat contre le râtelier."""
	c, n = Vector(milieu), 10
	courbe = [Vector((.24 * (1 - (2 * i / n - 1) ** 2) + (.05 if i in (0, n) else 0), h * (i / n - .5), 0)) for i in range(n + 1)]
	for a, b in zip(courbe, courbe[1:]):
		epais = .034 - .016 * abs((a.y + b.y) / h)
		poutre(P, c + a, c + b, epais, ton=.9)
	poutre(P, c + courbe[4] - Vector((.0, .02, 0)), c + courbe[6] + Vector((0, .02, 0)), .042, "cuir")
	poutre(P, c + courbe[0], c + courbe[-1], .008, "corde")


def _rondache(P, c, r, tourne=0.0, penche=0.0, ton=1.0):
	"""Un bouclier rond : planches, cercle et bosse de fer. Il regarde vers +z, penché vers l'arrière."""
	B = place(*c, tourne) @ Matrix.Rotation(penche, 4, "X")
	n = 20
	rond = [(math.sin(2 * math.pi * i / n) * r, math.cos(2 * math.pi * i / n) * r) for i in range(n)][::-1]
	k = 6
	for i in range(k):  # les planches, une bande chacune
		x0, x1 = -r + 2 * r * i / k, -r + 2 * r * (i + 1) / k
		y0, y1 = math.sqrt(max(0, r * r - x0 * x0)), math.sqrt(max(0, r * r - x1 * x1))
		t, d = ton * Q(.65, 1.05), Q(0, 2)
		for z, sens in ((.02, 1), (-.02, -1)):
			pts = [(x0, -y0), (x1, -y1), (x1, y1), (x0, y0)][::sens]
			P.face([B @ Vector((x, y, z)) for x, y in pts], [(y + d, d - x) for x, y in pts], "bois", t if sens > 0 else t * .6)
	for i in range(n):
		(a, b), (c_, d_) = rond[i], rond[(i + 1) % n]
		for f0, f1, z0, z1 in ((.9, .9, .02, .035), (.9, 1.02, .035, .035), (1.02, 1.02, .035, -.03), (1.02, .9, -.03, -.03)):
			P.face([B @ Vector((a * f0, b * f0, z0)), B @ Vector((a * f1, b * f1, z1)), B @ Vector((c_ * f1, d_ * f1, z1)), B @ Vector((c_ * f0, d_ * f0, z0))],
				[(0, 0), (.05, 0), (.05, .1), (0, .1)], "acier", .3)
	M = B @ Matrix.Translation((0, 0, .02)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	tourner(P, None, [(r * .3, 0), (r * .27, .02), (r * .2, .06), (r * .1, .095), (0, .105)], "acier", n=12, ton=.4, M=M)


def _casque(P, c, tourne=0.0, ton=1.0, cimier=False):
	M = place(*c, tourne)
	tourner(P, None, [(.128, 0), (.134, .03), (.13, .1), (.108, .17), (.066, .225), (0, .25)], "acier", n=14, ton=ton, plat=1.15, M=M)
	tourner(P, None, [(.139, -.005), (.142, .035), (.134, .04)], "fer", n=14, plat=1.15, M=M)
	boite(P, None, (.034, .13, .018), "acier", ton=ton * .8, M=M @ Matrix.Translation((0, -.08, .152)))
	for s in (-1, 1):  # les garde-joues, et le bloc de bois qui porte le casque
		boite(P, None, (.018, .13, .12), "acier", ton=ton * .7, fruit=.01, M=M @ Matrix.Translation((s * .118, -.12, .03)))
	tourner(P, None, [(.1, -.13), (.085, -.1), (.085, .02)], "bois", n=9, ton=.8, M=M)
	if cimier:
		boite(P, None, (.022, .25, .03), "fer", M=M @ Matrix.Translation((0, .03, .13)) @ Matrix.Rotation(-.75, 4, "X"))


def _sur_un_pied(P, x, z, m, ton=1.0, tourne=0.0):
	"""Une cuirasse sur son pied de bois. Le devant est vers +z."""
	B = place(x, 0, z, tourne)
	I = Piece("pied")
	poutre(I, (0, 0, 0), (0, 1.72, 0), .08)
	for q in range(4):
		a = q * math.pi / 2 + .4
		poutre(I, (math.cos(a) * .32, .02, math.sin(a) * .32), (0, .42, 0), .06)
	poutre(I, (-.3, 1.5, 0), (.3, 1.5, 0), .07)
	torse = [(.175, .98), (.168, 1.06), (.198, 1.2), (.226, 1.34), (.215, 1.45), (.15, 1.53), (.085, 1.57), (.082, 1.6)]
	tourner(I, (0, 0, 0), torse, m, n=16, ton=ton, plat=.74)
	if m == "acier":
		poutre(I, (0, 1.0, .128), (0, 1.42, .166), .025, "acier", ton=ton * 1.1)  # l'arête du devant
		for y in (1.04, 1.5):
			tourner(I, (0, 0, 0), [((.181 if y < 1.2 else .176), y - .015), ((.183 if y < 1.2 else .172), y + .02)], "fer", n=16, plat=.76)
	else:
		for y in (1.1, 1.24, 1.38):  # les sangles et leurs boucles
			r = .172 + (y - 1.06) * .19
			tourner(I, (0, 0, 0), [(r + .012, y - .02), (r + .014, y + .02)], "fer", n=16, plat=.75)
			boite(I, (0, y - .035, r * .75 + .012), (.06, .07, .015), "acier")
	for s in (-1, 1):  # les épaulières : quatre lames qui se recouvrent, du cou vers le bras
		for q in range(4):
			def lame(i, j):
				a, bord = (i / 10 * 2 - 1) * (1.75 - .12 * q), j / 2
				r = .108 - .006 * q + .012 * bord
				return Vector((s * (.125 + .042 * q + .056 * bord), 1.445 - .008 * q * q - .012 * bord * (q + 1) + math.cos(a) * r, math.sin(a) * r))
			I.grille((lambda i, j: lame(i, j)) if s < 0 else (lambda i, j: lame(10 - i, j)), lambda i, j: (i * .035, j * .03), 10, 2, m, ton * (1 - .07 * q))
	for i in range(11):  # la jupe de lanières
		a = 2 * math.pi * i / 11
		u, r = Vector((math.sin(a), 0, math.cos(a) * .76)), .182
		d = Vector((math.cos(a), 0, -math.sin(a))) * .048
		haut, bas = u * r + Vector((0, 1.0, 0)), u * (r + .05) + Vector((0, Q(.7, .76), 0))
		P_ = [bas - d, bas + d, haut + d, haut - d]
		I.face(P_, [(0, 0), (.1, 0), (.1, .3), (0, .3)], "cuir", Q(.7, 1))
		I.face([p - u * .012 for p in P_[::-1]], [(0, 0), (.1, 0), (.1, .3), (0, .3)], "cuir", .5)
	P.greffer(I, B)


def etal_armures(nom="etal_armures", graine=52):
	R.seed(graine)
	P = Piece(nom)
	_abri(P, avant=2.6, arriere=3.1, ton=.82)
	_table(P, nappe=(-1.1, .1, .8))
	_sur_un_pied(P, -.95, -1.35, "acier", tourne=.18)
	_sur_un_pied(P, .95, -1.35, "cuir", ton=.95, tourne=-.2)
	_casque(P, (-.85, TABLE + .13, 1.18), .25)
	_casque(P, (-.38, TABLE + .13, 1.32), -.15, .8, cimier=True)
	_casque(P, (0, 1.6, -1.55), 0, .9)
	poutre(P, (0, 0, -1.6), (0, 1.72, -1.55), .07)
	for i in range(3):  # des peaux et des cuirs pliés
		boite(P, (.42 + .02 * i, TABLE + .075 * i, 1.22), (.5 - .04 * i, .075, .42 - .03 * i), "cuir", sub=(4, 1, 3), desordre=.025, bruit=.02, taille=.25, tourne=Q(-.12, .12), ton=(.75, 1.05, .9)[i])
	for s in (-1, 1):  # une paire de bottes
		x = 1.02 + s * .09
		tube(P, (x, TABLE, 1.12), .06, .075, .4, "cuir", n=9, k=3, bruit=.012, taille=.2, ton=.75)
		boite(P, (x, TABLE, 1.22), (.1, .085, .24), "cuir", sub=(2, 1, 3), fruit=.018, ton=.75)
	for x, z, a in ((-1.32, 1.0, .3), (-1.2, 1.5, -.4)):  # des brassards
		tube(P, (x, TABLE, z), .055, .042, .24, "acier", n=9, k=2, ton=.8)
	_rondache(P, (-1.62, .5, 1.42), .47, -.12, -.24)
	_rondache(P, (1.58, 1.74, 1.13), .36, 0, -.06, ton=.8)
	tonneau(P, 1.6, 0, .1, .3, .72)
	boite(P, (1.6, .72, .1), (.44, .12, .4), "cuir", sub=(4, 1, 3), desordre=.03, bruit=.02, taille=.25, ton=.85, tourne=.4)
	return lier(P, rayons=16, portee=1.5, humide=0), P


FLACONS = {  # profil d'un flacon, de bas en haut, pour 1 de haut
	"rond": [(0, 0), (.24, .01), (.36, .12), (.4, .3), (.34, .48), (.16, .62), (.1, .68), (.1, .88), (.14, .9), (.14, .95)],
	"haut": [(0, 0), (.19, .01), (.21, .06), (.21, .55), (.17, .65), (.08, .74), (.08, .9), (.115, .92), (.115, .96)],
	"cone": [(0, 0), (.36, .01), (.38, .06), (.24, .4), (.1, .62), (.08, .88), (.12, .9), (.12, .95)],
}


def _flacon(P, x, y, z, h, couleur, genre="rond", ton=1.0):
	tourner(P, (x, y, z), [(r * h, a * h) for r, a in FLACONS[genre]], couleur, n=9)
	tourner(P, (x, y + h * .94, z), [(h * .075, 0), (h * .085, h * .13), (0, h * .13)], "bois", n=8, ton=.9)
	tourner(P, (x, y + h * (.7 if genre != "haut" else .76), z), [(h * .125, 0), (h * .125, h * .05)], "corde", n=8)


def etal_potions(nom="etal_potions", graine=53):
	"""La table de l'apothicaire : elle est basse d'épaisseur, on tourne autour. Le client est vers +z."""
	R.seed(graine)
	P = Piece(nom)
	_table(P, D=1.0, z=0, nappe=(-.55, .6, .9))
	for s in (-1, 1):  # un petit auvent, planté dans la table
		tube(P, (s * 1.3, .0, -.42), .07, .055, 2.55, "bois", n=7, k=3, bruit=.02, taille=.5, ton=Q(.75, 1))
		poutre(P, (s * 1.3, 2.1, -.42), (s * 1.3, 2.42, .55), .07)
		poutre(P, (s * 1.3, 1.5, -.42), (s * 1.3, 2.25, .1), .06)
	poutre(P, (-1.5, 2.5, -.42), (1.5, 2.5, -.42), .08)
	poutre(P, (-1.5, 2.44, .55), (1.5, 2.44, .55), .07)
	g = Q(0, 50)

	def dessus(i, j):
		u, v = i / 9, j / 4
		q = Vector(((2 * u - 1) * 1.6, 2.46 + .2 * v - .12 * math.sin(math.pi * u) * math.sin(math.pi * v), .72 - 1.35 * v))
		return q + bosse(q, .035, .7, g)
	_laizes(P, lambda u, v: dessus(u * 9, v * 4), 4, 3.2, 1.35, .95)
	_pan_use(P, lambda u: dessus(u * 9, 0), 3.2, .2, .88)
	for k, (y, z, d) in enumerate(((TABLE, -.3, .3), (TABLE + .2, -.4, .16))):  # le gradin
		boite(P, (-.25, y, z), (1.75, .2, d), "bois", desordre=.008, ton=.85 - .1 * k)
	rang = [("rouge", "rond"), ("bleu", "rond"), ("rouge", "cone"), ("vert", "haut"), ("bleu", "cone"), ("ambre", "haut"), ("rouge", "rond"), ("bleu", "haut")]
	for i, (couleur, genre) in enumerate(rang):
		_flacon(P, -1.02 + i * .22, TABLE + .4, -.4, Q(.2, .27), couleur, genre)
	for i, (couleur, genre) in enumerate(rang[::-1][:7]):
		_flacon(P, -.98 + i * .235, TABLE + .2, -.23, Q(.19, .25), couleur, genre)
	for x, z, h, couleur, genre in ((-1.02, .1, .34, "rouge", "rond"), (-.7, .22, .3, "rouge", "rond"), (-.42, .08, .36, "bleu", "rond"), (-.12, .24, .28, "bleu", "cone"), (.14, .1, .3, "ambre", "haut")):
		_flacon(P, x, TABLE + .012, z, h, couleur, genre)
	tourner(P, (.62, TABLE, .12), [(.09, 0), (.1, .03), (.075, .06), (.12, .11), (.145, .2), (.125, .2), (.09, .1), (0, .08)], "pierre", n=12)  # mortier et pilon
	poutre(P, (.62, TABLE + .1, .12), (.75, TABLE + .33, .2), .035, "pierre")
	for x, z, h in ((1.0, -.28, .3), (1.2, -.1, .24), (.86, -.36, .22)):  # des pots
		tourner(P, (x, TABLE, z), [(h * .3, 0), (h * .45, h * .3), (h * .48, h * .6), (h * .3, h * .85), (h * .34, h), (h * .27, h), (h * .24, h * .85), (0, h * .8)], "terre", n=12)
	boite(P, (1.02, TABLE, .24), (.36, .07, .27), "cuir", tourne=-.35, desordre=.006, ton=.8)  # un grimoire
	boite(P, (1.02, TABLE + .012, .24), (.34, .046, .28), "cire", tourne=-.35, desordre=.004)
	for x, h in ((.38, .17), (.46, .11)):
		tourner(P, (x, TABLE + .012, -.12 - h), [(.03, 0), (.03, h), (0, h - .008)], "cire", n=8)
	for i in range(9):  # des bouquets d'herbes pendus à sécher
		x, haut = -1.15 + i * .29 + Q(-.05, .05), Q(.26, .4)
		poutre(P, (x, 2.42, .52), (x, 2.3, .52), .01, "corde")
		for q in range(15):
			a, r = Q(0, 6.28), Q(.01, .075)
			d, e = Vector((math.cos(a) * r, -haut * Q(.75, 1), math.sin(a) * r)), Vector((-math.sin(a), 0, math.cos(a))) * Q(.007, .016)
			c = Vector((x, 2.32, .52))
			pts = [c, c + d * .55 - e, c + d, c + d * .55 + e]
			for f in (pts, pts[::-1]):
				P.face(f, [(0, 0), (.05, .1), (0, .2), (-.05, .1)], "herbe" if i % 3 else "paille", Q(.6, 1.1))
	tonneau(P, -1.85, 0, .1, .36, .92)
	_flacon(P, -1.93, .92, .02, .36, "ambre", "haut")
	_flacon(P, -1.73, .92, .2, .27, "vert", "rond")
	caisse(P, 1.85, 0, .1, .8)
	for i in range(14):  # des fioles dans la paille
		_flacon(P, 1.62 + (i % 4) * .155, .78, -.12 + (i // 4) * .15, .2, ("rouge", "bleu", "rouge", "vert")[(i * 5 // 3) % 4], "haut")
	return lier(P, rayons=16, portee=1.5, humide=0), P


def mannequin(nom="mannequin", graine=54):
	"""Le mannequin d'entraînement : un sac bourré de paille sur un poteau. Il regarde vers +z."""
	R.seed(graine)
	P = Piece(nom)
	tube(P, (0, -.2, 0), .075, .06, 1.5, "bois", n=7, k=2, bruit=.02, taille=.4)
	for q in range(4):
		a = q * math.pi / 2 + .5
		poutre(P, (math.cos(a) * .4, 0, math.sin(a) * .4), (0, .5, 0), .07)
	poutre(P, (-.62, 1.42, 0), (.62, 1.36, 0), .07)
	corps = [(.06, .72), (.17, .76), (.215, .9), (.2, 1.06), (.235, 1.22), (.25, 1.36), (.18, 1.48), (.07, 1.54), (.075, 1.57), (.125, 1.64), (.14, 1.74), (.115, 1.85), (.04, 1.92), (0, 1.925)]
	g = Q(0, 50)
	tourner(P, (0, 0, 0), corps, "toile", n=14, plat=.82)
	P.points = [q + bosse(q, .025, .3, g) if .6 < q.y and abs(q.x) < .3 else q for q in P.points]
	for y, r in ((.98, .212), (1.3, .25), (1.55, .083)):
		tourner(P, (0, 0, 0), [(r, y - .022), (r + .016, y), (r, y + .022)], "corde", n=14, plat=.84)
	for s in (-1, 1):  # les manches, et la paille qui dépasse
		M = Matrix.Translation((s * .2, 1.41, 0)) @ Matrix.Rotation(-s * 1.63, 4, "Z")
		tourner(P, None, [(.1, 0), (.095, .12), (.075, .27), (.06, .3)], "toile", n=9, ton=.9, M=M)
		for i in range(9):
			b = Vector((s * .5, 1.4, 0)) + Vector((0, Q(-.05, .05), Q(-.05, .05)))
			_brin(P, b, b + Vector((s * Q(.1, .2), Q(-.09, .06), Q(-.08, .08))))
	for i in range(22):
		a = Q(0, 6.28)
		b = Vector((math.cos(a) * .13, .77, math.sin(a) * .11))
		_brin(P, b, b + Vector((math.cos(a) * Q(.02, .12), -Q(.12, .24), math.sin(a) * Q(.02, .1))))
	for i in range(3):  # une cible peinte sur le ventre
		r = .13 - i * .045
		M = Matrix.Translation((0, 1.17, .178 + i * .004)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		tourner(P, None, [(r, 0), (0, .004)], ("drap", "paille", "drap")[i], n=14, M=M)
	boite(P, (.53, 1.02, .07), (.44, .52, .04), "bois", desordre=.02, ton=.8, sub=(2, 2, 1))  # l'écu de planches au bras
	for y in (1.12, 1.4):
		boite(P, (.53, y, .095), (.46, .05, .015), "fer")
	return lier(P, rayons=16, portee=1.0, humide=0), P


def _brin(P, a, b):
	d = (b - a).cross(Vector((.3, .2, 1))).normalized() * .008
	for s in (1, -1):
		P.face([a - d * s, a + d * s, b], [(0, 0), (.02, 0), (.01, .2)], "paille", Q(.7, 1.15))


# --- Le sol -----------------------------------------------------------------------------

def _pierre_usee(P, contour, h, bord, ton):
	"""Une pierre au ras du sol : coins mangés, dessus à peine bombé, bord arrondi qui s'enfonce dans la terre."""
	n = len(contour)
	mx, mz = sum(p[0] for p in contour) / n, sum(p[1] for p in contour) / n
	rond = []
	for k in range(n):
		(ax, az), (bx, bz), (cx, cz) = contour[k - 1], contour[k], contour[(k + 1) % n]
		a, b = (Q(.12, .28), Q(.12, .28)) if bord > .03 and R.random() < .6 else (0, None)  # un coin mangé, ou gardé
		rond.append((bx + (ax - bx) * a, bz + (az - bz) * a))
		if b:
			rond.append((bx + (cx - bx) * b, bz + (cz - bz) * b))
	px, pz, u, v = Q(-.02, .02), Q(-.02, .02), Q(0, 3), Q(0, 3)
	y = lambda x, z: h + (x - mx) * px + (z - mz) * pz
	dedans = []
	for x, z in rond:
		f = max(.3, 1 - bord * Q(.7, 1.3) / max(.02, math.hypot(x - mx, z - mz)))
		dedans.append((mx + (x - mx) * f, mz + (z - mz) * f))
	haut, bas = [(x, y(x, z), z) for x, z in dedans], [(x, .001, z) for x, z in rond]
	uv = lambda p: (p[0] + u, p[-1] + v)
	P.face(haut, [uv(p) for p in haut], "dalle", ton)
	for k in range(len(rond)):
		q = (k + 1) % len(rond)
		f = [bas[k], bas[q], haut[q], haut[k]]
		P.face(f, [uv(p) for p in f], "dalle", ton * .74)


def paves(nom="paves", graine=55):
	"""Des dalles usées, prises dans la terre, certaines fendues en deux ; des petites pierres calent les coins. Aux places du monde."""
	R.seed(graine)
	P = Piece(nom)
	pas, coins, cales = .72, {}, {}

	def coin_(i, j):
		if (i, j) not in coins:
			coins[(i, j)] = ((i + (.5 if j % 2 else 0) + Q(-.2, .2)) * pas, (j + Q(-.2, .2)) * pas)
		return coins[(i, j)]
	entre = lambda a, b, t: (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
	for j in range(round(-30 / pas), round(30 / pas)):
		for i in range(round(56 / pas), round(100 / pas)):
			cles = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
			if j % 2:
				cles = [(i, j), (i + 1, j + 1), (i + 2, j + 1), (i + 1, j)]
			contour = [coin_(*c) for c in cles]
			mx, mz = sum(p[0] for p in contour) / 4, sum(p[1] for p in contour) / 4
			d = _distance(mx, mz)
			if d > .25 or R.random() < (.03 if d < -.5 else .24):
				continue
			for c in cles:
				cales[c] = cales.get(c, 0) + 1
			morceaux = [contour]
			if R.random() < .36:  # fendue, ou deux pierres plus petites
				k, t, s = R.randrange(2), Q(.38, .62), Q(.38, .62)
				A, B, C, D = contour[k:] + contour[:k]
				E, F = entre(A, B, t), entre(D, C, s)
				morceaux = [[A, E, F, D], [E, B, C, F]]
			for m in morceaux:
				cx, cz = sum(p[0] for p in m) / 4, sum(p[1] for p in m) / 4
				serre = Q(.94, .985)
				_pierre_usee(P, [(cx + (x - cx) * serre, cz + (z - cz) * serre) for x, z in m], Q(.014, .034), Q(.035, .065), Q(.62, 1.05))
	for (i, j), voisines in cales.items():
		if voisines < 2 or R.random() < .25:
			continue
		x, z = coins[(i, j)]
		for _ in range(R.choice((1, 1, 2))):
			r, a0, cx, cz = Q(.04, .085), Q(0, 6), x + Q(-.05, .05), z + Q(-.05, .05)
			tour = [a0 - 2 * math.pi * k / 5 for k in range(5)]
			_pierre_usee(P, [(cx + math.cos(a) * r * Q(.8, 1.3), cz + math.sin(a) * r * Q(.8, 1.3)) for a in tour], Q(.010, .024), .02, Q(.55, 1.0))
	return lier(P, rayons=4, portee=.3, humide=.5, angle=34), P
