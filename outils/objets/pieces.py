"""pieces.py : la forme de chaque objet (voir forge.py). Une fonction par objet, un .glb par fonction."""
import math
import os
import sys

from mathutils import Matrix, Vector, noise

import forge
from forge import Piece, tirer, unie

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from controle_signes import verifier  # noqa: E402
from motifs_graves import BARRES  # noqa: E402

TAU = math.tau


def cercle(r, y, n=32, plat=1., phase=0., ondule=0.):
	return [Vector((r * math.cos(a) , y + ondule * math.sin(a * 3 + phase), r * plat * math.sin(a))) for a in (i * TAU / n for i in range(n))]


def dehors(points, y=0.):
	return [Vector((p.x, y, p.z)) for p in points]


def lisser(profil, pas=3):
	"""Une courbe douce qui passe par les points donnés."""
	P = [Vector((x, y, 0)) for x, y in profil]
	suite = []
	for i in range(len(P) - 1):
		a, b, c, d = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
		for k in range(pas):
			t = k / pas
			q = .5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3)
			suite.append((max(q.x, 0), q.y))
	return suite + [tuple(P[-1][:2])]


# --- Les fioles --------------------------------------------------------------------------

def fiole(nom, corps, niveau, liquide, lueur, habit=None, verre=(116, 128, 104), n=28, plat=1., crasse=.5, bouchon="liege", haut=.89):
	"""corps : le profil du verre, du fond au goulot. niveau : hauteur du liquide. habit(p, rayon) l'habille.
	Le liquide est trouble, sombre au fond ; le verre est épais, et sale là où personne n'essuie."""
	p = Piece(nom)
	profil = lisser(corps, 4)
	k = haut / (profil[-1][1] + .055)
	profil = [(r * k, y * k) for r, y in profil]
	niveau *= k
	epais = .016
	def rayon(y):
		return max([r for r, h in profil if abs(h - y) < .02] + [r0 + (r1 - r0) * (y - h0) / (h1 - h0) for (r0, h0), (r1, h1) in zip(profil, profil[1:]) if h0 <= y < h1])
	unie(nom + "_liquide", liquide, .22, 0, lueur)
	unie("verre_" + nom, verre, .16, 0, 0, .95)
	dedans = [(max(r - epais, 0), max(y, epais * 1.8)) for r, y in profil if y < niveau]
	dedans = [(0, epais * 1.8)] + dedans + [(max(dedans[-1][0], .01), niveau), (0, niveau + .001)]
	for i in p.tourner(nom + "_liquide", dedans, n, plat=plat):
		v = p.sommets[i]
		t = min(1, v.y / niveau)
		volute = noise.fractal(Vector((v.x * 7, v.y * 4.5 + v.x * 3, v.z * 7)) + p.decalage, .7, 2., 4)
		c = .16 + .50 * t ** 1.4 + .30 * volute + (.35 if t > .985 else 0)  # le dépôt, les volutes, la surface
		p.nuances[i] = (c, c * (.9 + .1 * t), c, 1.)
	r0, y0 = profil[-1]
	bague = [(r0 + .012, y0 + .004), (r0 + .014, y0 + .018), (r0, y0 + .024), (r0 - .012, y0 + .016)]
	for i in p.tourner("verre_" + nom, [(0, 0)] + profil + bague, n, plat=plat):
		v = p.sommets[i]
		sale = noise.fractal(v * 9 + p.decalage, .8, 2., 4) * .5 + .5
		fond = math.exp(-v.y / .05) + math.exp(-((v.y - y0) / .035) ** 2)  # l'épaisseur du fond et du col
		a = .13 + crasse * sale ** 2 + .35 * min(1, fond)
		c = .55 + .45 * sale
		p.nuances[i] = (c, c, c * .92, a)
	if bouchon:
		p.tourner("bois_brut", [(r0 - .014, y0 - .035), (r0 - .010, y0 + .02), (r0 + .002, y0 + .05), (r0 - .006, y0 + .058), (0, y0 + .056)], 12, .12, ton=.8)
	if habit:
		habit(p, rayon, k, r0, y0, plat)
	return finir(p, [nom + "_liquide", "verre_" + nom])


def finir(p, brillantes=(), ombre=.75, angle=38.):
	return [p.en_objet(brillantes, ombre, angle)]


def lien(p, rayon, y, tours=3, r=.007, mat="paille", plat=1., bout=True):
	"""Une ficelle serrée autour du goulot."""
	pts = []
	for i in range(int(tours * 14) + 1):
		a = i / 14 * TAU
		rr = rayon + r * .7
		pts.append(Vector((rr * math.cos(a), y + i / 14 * r * 1.7, rr * math.sin(a) * plat)))
	p.corde(mat, pts, r, brins=2, tours=9)
	if bout:
		for s in (-1, 1):
			d = pts[0]
			p.corde(mat, [d, d + Vector((.012, .004, s * .012)), d + Vector((.018, -.04, s * .02)), d + Vector((.012, -.085, s * .026))], r * .8, brins=2)


def cire(p, r0, y0, mat):
	"""Le bouchon trempé dans la cire, avec ses coulures."""
	pr = [(r0 + .017, y0 - .012), (r0 + .021, y0 + .01), (r0 + .014, y0 + .052), (r0 - .004, y0 + .066), (0, y0 + .067)]
	q = p.tourner(mat, pr, 16)
	m = 16
	for i in list(q)[:m]:
		p.sommets[i].y -= max(0, noise.noise(p.sommets[i] * 40)) * .07


def etiquette(p, rayon, y, h, larg, plat=1.):
	"""Un bout de parchemin collé sur la panse."""
	def f(u, v):
		a = math.pi / 2 + (u - .5) * larg
		yy = y + (v - .5) * h + .004 * math.sin(u * 9)
		rr = rayon(yy) + .004
		return Vector((rr * math.cos(a), yy, rr * math.sin(a) * plat))
	p.surface("parchemin", f, 8, 4, .2, envers=True, ton=.8)


def potion_vie():
	corps = [(.13, 0), (.165, .02), (.20, .10), (.205, .20), (.17, .32), (.09, .40), (.062, .46), (.058, .62), (.064, .72)]
	def habit(p, rayon, k, r0, y0, plat):
		unie("cire_rouge", (74, 17, 15), .55)
		cire(p, r0, y0, "cire_rouge")
		lien(p, rayon(.45 * k), .45 * k, 3)
		etiquette(p, rayon, .15 * k, .10, .85)
	return fiole("potion_vie", corps, .30, (150, 12, 16), .10, habit)


def grande_potion_vie():
	corps = [(.15, 0), (.21, .03), (.265, .14), (.27, .26), (.22, .39), (.12, .48), (.078, .54), (.074, .66), (.082, .74)]
	def habit(p, rayon, k, r0, y0, plat):
		unie("cire_rouge", (74, 17, 15), .55)
		cire(p, r0, y0, "cire_rouge")
		armature(p, rayon, k, [.05, .30], "fer_noir")
	return fiole("grande_potion_vie", corps, .37, (150, 12, 16), .10, habit)


def armature(p, rayon, k, hauteurs, mat, montants=4, col=.52):
	"""Une cage de fer : deux cercles et des montants, comme sur les bouteilles précieuses."""
	for y in hauteurs + [col]:
		c = cercle(rayon(y * k) + .003, y * k, 28)
		p.ruban(mat, c, dehors(c), .03, .008, .2, True)
	for i in range(montants):
		a = i * TAU / montants + .4
		pts, nor = [], []
		for j in range(15):
			y = (hauteurs[0] + (col - hauteurs[0]) * j / 14) * k
			d = Vector((math.cos(a), 0, math.sin(a)))
			pts.append(d * (rayon(y) + .006) + Vector((0, y, 0)))
			nor.append(d)
		p.ruban(mat, pts, nor, .022, .007, .2)
		for y in hauteurs:
			d = Vector((math.cos(a), 0, math.sin(a)))
			p.rivet(mat, d * (rayon(y * k) + .012) + Vector((0, y * k, 0)), d, .011)


def potion_mana():
	corps = [(.20, 0), (.212, .02), (.20, .07), (.155, .22), (.10, .38), (.066, .48), (.06, .62), (.066, .72)]
	def habit(p, rayon, k, r0, y0, plat):
		lien(p, rayon(.52 * k), .52 * k, 5, mat="cuir_noir")
		etiquette(p, rayon, .13 * k, .10, .80)
	return fiole("potion_mana", corps, .27, (30, 62, 150), .12, habit, (104, 118, 124))


def grande_potion_mana():
	corps = [(.25, 0), (.268, .025), (.25, .09), (.19, .27), (.12, .43), (.082, .52), (.076, .66), (.084, .74)]
	def habit(p, rayon, k, r0, y0, plat):
		armature(p, rayon, k, [.05, .27], "argent", 5, .54)
	return fiole("grande_potion_mana", corps, .36, (30, 62, 150), .12, habit, (104, 118, 124))


def potion_vitesse():
	corps = [(.075, 0), (.105, .015), (.112, .06), (.112, .42), (.10, .50), (.055, .57), (.048, .64), (.05, .76), (.056, .82)]
	def habit(p, rayon, k, r0, y0, plat):
		lien(p, rayon(.62 * k), .62 * k, 4)
		plume(p, Vector((.04, .66 * k, .085)), Vector((.10, -.36, .035)))
		plume(p, Vector((.0, .66 * k, .09)), Vector((-.04, -.30, .05)))
	return fiole("potion_vitesse", corps, .44, (196, 136, 30), .10, habit, (124, 120, 92), 20)


def plume(p, pied, vers):
	"""Une plume grise : la hampe et ses deux barbes, un peu creusées."""
	unie("plume", (118, 112, 104), .85)
	cote = vers.cross(Vector((0, 0, 1))).normalized()
	for s in (-1, 1):
		def f(u, v):
			large = .038 * math.sin(min(1, v * 1.25 + .06) * math.pi) ** .6 * (1 if v > .2 else v / .2)
			return pied + vers * v + cote * s * u * large + Vector((0, 0, .012 * u * u + .03 * v * v))
		p.surface("plume", f, 2, 9, .1, ton=.9 if s > 0 else 1.05)
		p.surface("plume", f, 2, 9, .1, envers=True, ton=.8)
	p.tube("parchemin", [pied, pied + vers * .5 + Vector((0, 0, .01)), pied + vers + Vector((0, 0, .03))], [.004, .003, .0012], 5)


def potion_resistance():
	corps = [(.17, 0), (.20, .012), (.212, .05), (.212, .40), (.19, .46), (.10, .505), (.074, .54), (.07, .62), (.08, .68)]
	def habit(p, rayon, k, r0, y0, plat):
		for y in (.09, .36):
			c = cercle(rayon(y * k) + .003, y * k, 28)
			p.ruban("fer", c, dehors(c), .055, .012, .2, True)
			for i in range(10):
				d = Vector((math.cos(i * TAU / 10), 0, math.sin(i * TAU / 10)))
				p.rivet("fer", d * (rayon(y * k) + .014) + Vector((0, y * k, 0)), d, .013)
		p.boite("fer", (0, .225 * k, rayon(.225 * k) + .006), (.11, .13, .02), None, .012, .2)
		p.rivet("fer", (0, .225 * k, rayon(.225 * k) + .014), (0, 0, 1), .028, .5)
	return fiole("potion_resistance", corps, .40, (150, 158, 166), .04, habit, (104, 108, 110))


def potion_force():
	corps = [(.15, 0), (.20, .03), (.215, .12), (.185, .22), (.12, .29), (.118, .32), (.15, .38), (.145, .46), (.085, .53), (.066, .58), (.064, .66), (.072, .73)]
	def habit(p, rayon, k, r0, y0, plat):
		c = cercle(rayon(.305 * k) + .004, .305 * k, 24)
		p.ruban("cuir", c, dehors(c), .06, .009, .2, True)
		for i, (a, long) in enumerate(((1.25, .15), (1.75, .19), (2.2, .13))):  # des crocs pendus au cuir
			d = Vector((math.cos(a), 0, math.sin(a)))
			o = d * (rayon(.305 * k) + .016) + Vector((0, .30 * k, 0))
			pts = [o + Vector((0, -long * t, 0)) + d * (.030 * math.sin(t * 2.6)) for t in (0, .2, .4, .6, .8, 1)]
			unie("os", (176, 160, 128), .6)
			p.tube("os", pts, [.018, .021, .019, .014, .008, .001], 8)
			p.tube("cuir_noir", [o + Vector((0, .02, 0)) - d * .01, o + d * .006, o + Vector((0, -.02, 0))], .008, 6)
		lien(p, rayon(.58 * k), .58 * k, 4, mat="cuir_noir")
	return fiole("potion_force", corps, .46, (184, 78, 22), .12, habit, (122, 106, 82))


def potion_regeneration():
	corps = [(.12, 0), (.17, .02), (.21, .09), (.20, .19), (.15, .27), (.105, .35), (.095, .46), (.10, .54), (.112, .58)]
	def habit(p, rayon, k, r0, y0, plat):
		lien(p, rayon(.40 * k), .39 * k, 4)
		unie("feuille", (58, 82, 34), .75)
		for i in range(9):  # un brin d'herbes attaché au goulot
			a = 1.1 + i * .14
			d = Vector((math.cos(a), 0, math.sin(a)))
			pied = d * (rayon(.4 * k) + .012) + Vector((0, .41 * k, 0))
			vers = Vector((d.x * tirer(.02, .08), tirer(-.20, -.12) if i % 3 else tirer(.12, .2), d.z * tirer(.05, .09)))
			cote = vers.cross(d).normalized()
			def f(u, v, pied=pied, vers=vers, cote=cote, d=d):
				return pied + vers * v + cote * (u - .5) * .036 * math.sin(v * math.pi * .95 + .1) + d * .012 * abs(u - .5) * 2
			ton = tirer(.7, 1.2)
			p.surface("feuille", f, 2, 5, ton=ton)
			p.surface("feuille", f, 2, 5, ton=ton * .8, envers=True)
	return fiole("potion_regeneration", corps, .24, (74, 118, 42), .10, habit, (108, 126, 98))


def fiole_givre():
	"""Un gros ballon de verre givré, les épaules prises dans la glace."""
	corps = [(.13, 0), (.23, .03), (.33, .15), (.345, .28), (.29, .42), (.17, .52), (.095, .58), (.085, .68), (.095, .76)]
	def habit(p, rayon, k, r0, y0, plat):
		unie("glace", (150, 176, 190), .18, 0, .06, 1., (90, 160, 210))
		for i in range(34):
			a, y = tirer(0, TAU), (tirer(.40, .60) if i % 3 else tirer(.02, .10)) * k
			d = Vector((math.cos(a), tirer(-.1, .9), math.sin(a))).normalized()
			o = Vector((math.cos(a), 0, math.sin(a))) * (rayon(y) - .012) + Vector((0, y, 0))
			long, large = tirer(.05, .15), tirer(.012, .026)
			t = d.orthogonal().normalized()
			s = d.cross(t)
			coupe = [(t * math.cos(q) + s * math.sin(q)) * large for q in (j * TAU / 5 for j in range(5))]
			V = [o + c for c in coupe] + [o + d * long * .7 + c * .8 for c in coupe] + [o + d * long]
			F = [[j, (j + 1) % 5, 5 + (j + 1) % 5, 5 + j] for j in range(5)] + [[5 + j, 5 + (j + 1) % 5, 10] for j in range(5)]
			p.poser("glace", V, F, [[(0, 0)] * len(f) for f in F], tirer(.75, 1.1))
		lien(p, rayon(.66 * k), .66 * k, 3)
	return fiole("fiole_givre", corps, .40, (132, 178, 200), .16, habit, (168, 184, 192), 30, crasse=.6, haut=.906)


# --- Les bombes --------------------------------------------------------------------------

def meche(p, pied, vers, r=.011):
	pts = [pied + vers * t + Vector((.02 * math.sin(t * 5), 0, .015 * math.sin(t * 4 + 1))) for t in (0, .25, .5, .75, 1)]
	p.corde("toile", pts, r, brins=3)
	unie("braise", (44, 14, 8), .9, 0, 1.6, 1., (210, 62, 12))
	p.caillou("braise", pts[-1], r * .95, .5, sub=2, etirer=(1, 1.5, 1))


def filet(p, rayon, y0, y1, n=7, r=.006, mat="paille"):
	"""Une résille de corde nouée autour d'un pot."""
	for s in (-1, 1):
		for i in range(n):
			pts = []
			for j in range(11):
				t = j / 10
				y = y0 + (y1 - y0) * t
				a = i * TAU / n + s * t * TAU / n * 1.5
				rr = rayon(y) + r * .8
				pts.append(Vector((rr * math.cos(a), y, rr * math.sin(a))))
			p.corde(mat, pts, r, brins=2)


def bombe_feu():
	"""Un pot de feu grégeois : terre cuite, résille de corde, bouchon de cire, mèche allumée."""
	p = Piece("bombe_feu")
	pr = lisser([(0, -.168), (.09, -.165), (.155, -.11), (.184, -.02), (.165, .07), (.105, .13), (.066, .15), (.066, .175), (.084, .19)], 3)
	q = p.tourner("argile", pr, 24, .22)
	p.bosseler(q, .006, .09)
	rayon = lambda y: max((r for r, h in pr if abs(h - y) < .03), default=.06)
	filet(p, rayon, -.13, .12)
	c = cercle(.076, .152, 20)
	p.corde("paille", c, .009, brins=3, ferme=True)
	unie("poix", (26, 20, 16), .35)
	p.tourner("poix", [(.078, .176), (.07, .20), (.03, .212), (0, .212)], 14)
	meche(p, Vector((0, .205, 0)), Vector((.03, .055, 0)))
	return finir(p, ["braise"])


def bombe_choc():
	"""Une boule de fonte cerclée de laiton, hérissée de têtes de clous : elle sonne, elle étourdit."""
	p = Piece("bombe_choc")
	q = p.tourner("fer_noir", [(.168 * math.cos(a), .168 * math.sin(a)) for a in (-math.pi / 2 + i * math.pi / 14 for i in range(15))], 28, .2)
	p.bosseler(q, .003, .05)
	for axe in range(3):
		c = [v * 1. for v in cercle(.169, 0, 36)]
		M = (Matrix.Identity(3), Matrix.Rotation(math.pi / 2, 3, "X"), Matrix.Rotation(math.pi / 2, 3, "Z"))[axe]
		c = [M @ v for v in c]
		p.ruban("laiton", c, c, .04, .009, .2, True)
		for i in range(12):
			v = c[i * 3 + 1].normalized()
			p.rivet("laiton", v * .177, v, .010)
	p.tourner("laiton", [(.05, .158), (.052, .195), (.036, .205), (.018, .206), (0, .204)], 16, .2)
	meche(p, Vector((0, .2, 0)), Vector((-.02, .05, .01)))
	return finir(p, ["braise"])


def bombe_fumigene():
	"""Un ballot de toile noircie de suie, bourré et ficelé."""
	p = Piece("bombe_fumigene")
	pr = lisser([(0, -.168), (.10, -.16), (.17, -.09), (.18, 0), (.15, .09), (.07, .14), (.04, .165), (.06, .20), (.095, .235)], 3)
	q = p.tourner("toile_suie", pr, 30, .16)
	def plis(v):
		a = math.atan2(v.z, v.x)
		t = max(0., (v.y + .02) / .25)
		k = 1 + (.10 * math.sin(a * 11) + .06 * math.sin(a * 7 + 2)) * min(1, t * 1.4) - .04 * abs(math.sin(a * 2 + .4))
		return Vector((v.x * k, v.y + .012 * math.sin(a * 5) * t, v.z * k))
	p.deformer(q, plis)
	p.tourner("toile_suie", pr[-7:], 30, .16, envers=True, ton=.6)
	for i in range(2):
		M = Matrix.Rotation(math.pi / 2, 3, "X") @ Matrix.Rotation(i * math.pi / 2 + .3, 3, "Z") if False else Matrix.Rotation(i * math.pi / 2 + .3, 3, "Y") @ Matrix.Rotation(math.pi / 2, 3, "X")
		pts = []
		for j in range(33):
			a = -math.pi / 2 + (j / 32 - .5) * TAU * .86
			pts.append(M @ Vector((.182 * math.cos(a), 0, -.172 * math.sin(a))))
		p.corde("toile", [Vector((v.x, v.y - .003, v.z)) for v in pts], .009)
	c = cercle(.05, .162, 18)
	p.corde("toile", c, .010, ferme=True)
	p.corde("toile", [v + Vector((0, .016, 0)) for v in c], .010, ferme=True)
	meche(p, Vector((0, .19, 0)), Vector((.02, .07, .02)), .012)
	return finir(p, ["braise"])


def sac_de_butin():
	"""Le sac du gobelin voleur : une grosse toile bourrée de ce qu'il a pris, étranglée par une corde.
	Même place que l'ancien : 1,07 m de large, 0,95 de haut, 0,80 d'épaisseur, le milieu à l'origine."""
	p = Piece("sac_de_butin")
	bosses = [(Vector((.36, -.20, .16)), .20, .10), (Vector((-.30, -.02, .24)), .17, .09), (Vector((.12, .04, -.30)), .20, .08),
		(Vector((-.38, -.26, -.08)), .19, .09), (Vector((.05, -.28, .32)), .15, .08), (Vector((.30, .06, .10)), .13, .06)]
	def tendre(v):
		a = math.atan2(v.z, v.x)
		t = max(0., min(1., (v.y + .06) / .28))  # du ventre au col : la toile se fronce
		k = 1 + t * (.09 * math.sin(a * 9 + 1.3 * math.sin(a * 2)) + .05 * math.sin(a * 17 + 2)) + .03 * noise.noise(Vector((v.x * 3, v.y * 3, v.z * 3)))
		w = Vector((v.x * k, v.y, v.z * k))
		pousse = sum(f * math.exp(-((w - c).length / r) ** 2) for c, r, f in bosses)  # le butin pousse dessous
		w += Vector((w.x, w.y * .4, w.z)).normalized() * pousse
		pli = noise.fractal(Vector((w.x * 5, w.y * 11, w.z * 5)) + p.decalage, .8, 2., 3)
		w += Vector((w.x, 0, w.z)).normalized() * pli * .016
		w.y -= .05 * max(0., -w.y) * math.cos(a * 2)  # il pend plus d'un côté
		return w
	corps = lisser([(0, -.42), (.20, -.42), (.36, -.35), (.43, -.20), (.41, -.04), (.30, .10), (.17, .20), (.085, .26), (.075, .30)], 4)
	p.deformer(p.tourner("toile_sale", corps, 44, .22, .74), tendre)
	def evaser(v):
		a = math.atan2(v.z, v.x)
		t = max(0., (v.y - .29) / .17)
		k = 1 + t * (.22 * math.sin(a * 7) + .13 * math.sin(a * 11 + 1))
		return Vector((v.x * k, v.y + .035 * t * math.sin(a * 3 + .5), v.z * k))
	col = lisser([(.075, .29), (.085, .33), (.13, .39), (.17, .44)], 3)
	p.deformer(p.tourner("toile_sale", col, 44, .22, .85), evaser)
	p.deformer(p.tourner("toile_sale", col, 44, .22, .85, envers=True, ton=.5), evaser)
	for i in range(3):
		p.corde("paille", cercle(.088, .272 + i * .020, 18, .85), .013, tours=8, ferme=True)
	for s in (-1, 1):  # les deux bouts du nœud retombent devant
		d = Vector((.02 * s, .29, .085))
		p.corde("paille", [d, d + Vector((.05 * s, .01, .05)), d + Vector((.10 * s, -.07, .10)), d + Vector((.12 * s, -.18, .17))], .011, tours=9)
	return finir(p, (), .8, 60.)


def torche_a_main():
	"""Une torche qu'on tient : un bâton brut, une tête de chiffons trempés dans la poix, serrée de deux liens.
	La flamme est à l'origine ; le bois descend jusqu'à 0,86 m dessous, la main le tient vers -0,6."""
	p = Piece("torche_a_main")
	unie("poix", (26, 20, 16), .35)
	unie("braise", (44, 14, 8), .9, 0, 1.6, 1., (210, 62, 12))
	manche = [Vector((.006 * math.sin(y * 9), y, .005 * math.cos(y * 7))) for y in (-.86 + i * .06 for i in range(15))]
	p.bosseler(p.tube("bois_brut", manche, [.017 + .006 * (i / 14) for i in range(15)], n=9, ech=.2), .002, .05)
	def chiffons(v):  # des tours de toile, chacun un peu plus gros
		a = math.atan2(v.z, v.x)
		k = 1 + .10 * math.sin(v.y * 95 + a) + .06 * noise.noise(Vector((v.x * 30, v.y * 30, v.z * 30)))
		return Vector((v.x * k, v.y, v.z * k))
	tete = lisser([(.024, -.17), (.040, -.15), (.050, -.10), (.054, -.05), (.050, -.01), (.038, .02), (.018, .035), (0, .04)], 3)
	p.deformer(p.tourner("toile_suie", tete, 20, .15), chiffons)
	p.deformer(p.tourner("poix", [(r * .9, y + .006) for r, y in tete[-8:]], 20, .15), chiffons)
	p.caillou("braise", (0, .02, 0), .03, .4, sub=2, etirer=(1.3, .5, 1.3))
	for y, r in ((-.145, .043), (-.035, .055)):
		lien(p, r, y, tours=2.5, r=.0055, mat="cuir_use", bout=y < -.1)
	return finir(p, ["braise"], .8, 60.)


def aimant():
	"""Une pierre d'aimant noire, serrée dans du fer, où clous et limaille se sont collés."""
	p = Piece("aimant")
	unie("magnetite", (44, 44, 50), .38, .75)
	p.caillou("magnetite", (0, .01, 0), .165, .28, .55, 3, facettes=16, etirer=(1, .98, .95))
	c = cercle(.155, .0, 26)
	c = [v * (1 + .05 * noise.noise(v * 9)) for v in c]
	p.ruban("fer_rouille", c, c, .035, .010, .2, True)
	for i in range(26):  # clous et éclats, dressés le long du champ
		a, h = tirer(0, TAU), tirer(-.8, 1.)
		d = Vector((math.cos(a) * math.sqrt(1 - h * h), h, math.sin(a) * math.sqrt(1 - h * h)))
		o = d * .135
		w = (d + Vector((tirer(-.5, .5), tirer(-.5, .5), tirer(-.5, .5)))).normalized()
		long = tirer(.05, .10)
		if i % 3 == 0:
			p.tube("fer", [o, o + w * long], [.0045, .0055], 5)
			p.rivet("fer", o + w * long, w, .013, .5, cotes=6)
		else:
			p.tube("fer_rouille", [o, o + w * long * .5, o + w * long * .8], [.012, .009, .001], 4)
	return finir(p)


# --- Monnaie, livres ---------------------------------------------------------------------

def monnaie(p, centre, rayon, M, mat):
	"""Une pièce frappée au marteau : bord irrégulier, grènetis, tête effacée ; au revers, trois barres."""
	def f(u, v, signe):
		a = u * TAU * -signe
		r = v
		bord = 1 + .035 * noise.noise(Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, centre[0] * 40)))
		h = .10
		if r > .88:
			h = .125 if r < .97 else .06
		elif r > .74:
			h = .10 + .028 * max(0, math.cos(a * 22))
		elif signe > 0:  # un profil presque effacé
			x, y = r * math.cos(a), r * math.sin(a)
			h += .055 * max(0, 1 - ((x + .05) ** 2 / .16 + (y - .05) ** 2 / .22)) ** .5 + .02 * max(0, 1 - abs(x - .35) * 9) * (abs(y) < .3)
		return Vector((r * math.cos(a) * bord, h * signe, r * math.sin(a) * bord))
	pose = Matrix.Translation(centre) @ M.to_4x4() @ Matrix.Scale(rayon, 4)
	avant, p.repere = p.repere, p.repere @ pose
	for s in (1, -1):
		p.surface(mat, lambda u, v: f(u, v, s), 26, 9, .9, True, tirer(.75, 1.05))
	n = 26
	haut, bas = [f(-i / n, 1, 1) for i in range(n)], [f(i / n, 1, -1) for i in range(n)]
	V = haut + bas
	F = [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
	p.poser(mat, V, F, [[(i / 9, 0), ((i + 1) / 9, 0), ((i + 1) / 9, .1), (i / 9, .1)] for i in range(n)], .8)
	# Les trois barres du revers, en faible relief, arrondies comme par l'usure.
	for (x0, z), (x1, _) in BARRES:
		def barre(u, v):
			s, t = math.sin((u - .5) * math.pi), 2 * v - 1  # les points se serrent aux bouts, qui sont ronds
			bout = (1 - s ** 8) ** .5
			return Vector((((x0 + x1) + (x1 - x0) * s) * .25, -.097 - .036 * bout * (1 - t ** 4), z * .4 + .105 * bout * t))
		quels = p.surface(mat, barre, 6, 4, .9)
		for k, i in enumerate(quels):  # le dessus poli, le pied encrassé : on les voit de loin
			c = (.15, .6, .7, .6, .15)[k // 7]
			p.nuances[i] = (c, c, c, 1.)
	p.repere = avant


def piece():
	"""Une poignée de pièces : or terni, argent noirci. La plus grande fait la taille de l'ancienne."""
	verifier({"le revers des pièces": BARRES})
	p = Piece("piece")
	tas = [((0, -.045, 0), .095, (.02, 0, .03), "or"), ((.085, -.047, .06), .085, (.05, .4, -.04), "argent"), ((-.09, -.046, .05), .09, (-.03, 1, .05), "or"),
		((-.02, -.047, -.095), .088, (.06, 2, .02), "or"), ((.075, -.030, -.03), .082, (.22, .5, -.24), "or"), ((-.055, -.026, -.02), .086, (-.18, 2.1, .16), "argent"),
		((.015, -.018, .05), .09, (.20, 1.3, .06), "or"), ((.135, -.05, -.08), .07, (0, 1.7, .0), "argent")]
	for c, r, (x, y, z), mat in tas:
		M = Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y")
		monnaie(p, c, r, M, mat)
	return finir(p, angle=50)


def reliure(p, L, H, E, cuir, metal, nerfs=5, coins=True, fermoirs=2, ornement=None, us=.012):
	"""Un livre debout, le dos vers -z : L (z) × H (y) × E (x), centré."""
	ais = .022
	for s in (-1, 1):  # les plats, qui débordent un peu
		q = p.boite(cuir, (s * (E / 2 - ais / 2), 0, .004), (ais, H, L), None, .008, .3, sub=3)
		p.bosseler(q, .002, .05)
	# les feuilles : un bloc un peu bombé, strié
	n = 22
	for i in range(n):
		x = (i / (n - 1) - .5) * (E - 2 * ais - .004)
		creux = .012 * (1 - (2 * i / (n - 1) - 1) ** 2)
		p.boite("parchemin", (x, tirer(-.001, .001), .0), ((E - 2 * ais) / n * 1.05, H - .034 + tirer(-.004, .003), L - .03 - creux + tirer(-.004, .003)), None, 0, .3, tirer(.62, 1.02))
	def dos(u, v):
		a = math.pi * u
		return Vector((-math.cos(a) * E / 2, (v - .5) * H, -L / 2 + .012 - math.sin(a) * .035))
	p.surface(cuir, dos, 10, 12, .3, envers=True)
	for i in range(nerfs):
		y = (i + .5) / nerfs * H - H / 2
		pts = [dos(k / 10, .5) + Vector((0, y, 0)) for k in range(11)]
		p.tube(cuir, pts, .010, 6, .3, ton=.85)
	for s in (-1, 1):
		x = s * E / 2
		n_ = Vector((s, 0, 0))
		if coins:
			for sy in (-1, 1):
				o = Vector((x + s * .001, sy * (H / 2 - .032), L / 2 - .03))
				p.boite(metal, o, (.007, .07, .07), None, .003, .2)
				p.rivet(metal, o + n_ * .003, n_, .012, .8)
		pts = [Vector((x + s * .001, y, z)) for y, z in ((-H * .36, -L * .34), (H * .36, -L * .34), (H * .36, L * .34), (-H * .36, L * .34))]
		for q, r in zip(pts, pts[1:] + pts[:1]):  # un filet repoussé dans le cuir
			p.tube(cuir, [q, r], .0035, 4, .3, ton=.55)
		if ornement:
			ornement(p, Vector((x + s * .002, 0, 0)), n_)
	for i in range(fermoirs):
		y = (i - (fermoirs - 1) / 2) * H * .5
		pts = [Vector((-E / 2 - .002, y, L / 2 - .07)), Vector((-E / 2 - .003, y, L / 2 + .006)), Vector((-E * .3, y, L / 2 + .012)), Vector((E * .3, y, L / 2 + .012)), Vector((E / 2 + .003, y, L / 2 + .006)), Vector((E / 2 + .002, y, L / 2 - .05))]
		nor = [(-1, 0, 0), (-1, 0, 1), (0, 0, 1), (0, 0, 1), (1, 0, 1), (1, 0, 0)]
		p.ruban("cuir_noir", pts, nor, .035, .005, .2)
		p.boite(metal, (E / 2 + .004, y, L / 2 - .04), (.010, .045, .045), None, .004, .2)
		p.rivet(metal, (E / 2 + .008, y, L / 2 - .04), (1, 0, 0), .011, .8)


def cercle_grave(metal, r=.075, pierre=None):
	def poser(p, o, n):
		c = [o + Vector((0, r * math.cos(a), r * math.sin(a))) for a in (i * TAU / 26 for i in range(26))]
		p.tube(metal, c, .006, 6, ferme=True)
		for i in range(4):
			a = i * math.pi / 2 + math.pi / 4
			d = Vector((0, math.cos(a), math.sin(a)))
			p.tube(metal, [o + d * r, o + d * r * 1.55, o + d * r * 1.75], [.006, .005, .001], 5)
		if pierre:
			p.caillou(pierre, o + n * .004, .028, .02, sub=2, facettes=7, etirer=(.55, 1, 1))
			c = [o + n * .002 + Vector((0, .031 * math.cos(a), .031 * math.sin(a))) for a in (i * TAU / 16 for i in range(16))]
			p.tube(metal, c, .006, 6, ferme=True)
	return poser


def livre_magicien():
	"""Tenu au bras gauche : même centre et même hauteur que l'ancien."""
	p = Piece("livre_magicien")
	unie("saphir", (14, 30, 96), .08, 0, .25)
	reliure(p, .40, .57, .15, "cuir_bleu", "argent", 5, ornement=cercle_grave("argent", .085, "saphir"))
	return finir(p, ["saphir"])


def grimoire():
	"""Le grimoire de poche, couché sur le flanc."""
	p = Piece("grimoire")
	p.repere = Matrix.Translation((0, .066, 0)) @ Matrix.Rotation(.35, 4, "Y") @ Matrix.Rotation(math.pi / 2, 4, "Z")
	reliure(p, .30, .40, .12, "cuir_use", "laiton", 4, fermoirs=1, ornement=cercle_grave("laiton", .06))
	return finir(p)


# --- Les pièces d'armure -------------------------------------------------------------------

def casque():
	"""Un casque à nasal : quatre plaques, leurs cerclages rivetés, une bavière de mailles."""
	p = Piece("casque")
	rx, plat, h0, h1 = .175, 1.18, .14, .24
	def dome(a, t, e=0.):
		r = (rx + e) * math.cos(t * math.pi / 2) ** .82
		return Vector((r * math.cos(a), h0 + (h1 + e) * math.sin(t * math.pi / 2) ** .95, r * math.sin(a) * plat))
	q = p.surface("acier", lambda u, v: dome(-u * TAU, v), 36, 12, .3, True)
	p.bosseler(q, .004, .07)
	p.surface("acier", lambda u, v: dome(-u * TAU, v * .98, -.006), 24, 6, .3, True, .45, True)
	for i in range(4):  # les nervures
		a = i * math.pi / 2 + math.pi / 2
		pts = [dome(a, t / 12 * .97, .002) for t in range(13)]
		nor = [Vector((v.x, (v.y - h0) * .8, v.z)) for v in pts]
		p.ruban("fer", pts, nor, [.05 - .02 * t / 12 for t in range(13)], .006, .25)
		for t in (1, 3, 5, 7, 9):
			for s in (-1, 1):
				d = nor[t].normalized()
				cote = Vector((-math.sin(a), 0, math.cos(a)))
				p.rivet("fer", pts[t] + d * .005 + cote * s * .016, d, .0075)
	p.rivet("fer", (0, h0 + h1, 0), (0, 1, 0), .034, .55, cotes=12)
	c = [dome(i * TAU / 36, 0, .003) for i in range(36)]
	c = [Vector((v.x, h0 + .004, v.z)) for v in c]
	p.ruban("fer", c, dehors(c), .055, .008, .25, True)
	for i in range(18):
		v = c[i * 2 + 1]
		p.rivet("fer", v + Vector((v.x, 0, v.z)).normalized() * .007, (v.x, 0, v.z), .0085)
	# le nasal, vers +z
	z = rx * plat
	pts = [Vector((0, h0 + .06, z + .008)), Vector((0, h0, z + .012)), Vector((0, h0 - .06, z + .024)), Vector((0, h0 - .12, z + .030))]
	p.ruban("fer", pts, [(0, .1, 1)] * 4, [.055, .042, .038, .05], .010, .25)
	for s in (-1, 1):  # l'arcade des yeux
		pts = [Vector((math.sin(a) * rx * s * 1.03, h0 - .020 + .018 * math.sin(a * 2), math.cos(a) * z * 1.05)) for a in (.12, .35, .6, .85, 1.1)]
		p.tube("fer", pts, .008, 6)
	mailles(p, lambda u: Vector((-math.sin((u - .5) * 4.3) * rx * 1.0, h0 - .012, -math.cos((u - .5) * 4.3) * rx * plat * 1.0)), .135, 30, 5)
	return finir(p)


def mailles(p, bord, haut, nu, nv):
	"""Un pan de mailles : des anneaux dessinés dans l'image, le pan ondule."""
	anneaux()
	def f(u, v):
		o = bord(u)
		d = Vector((o.x, 0, o.z)).normalized()
		w = v * haut
		return o + Vector((0, -w, 0)) + d * (.012 * math.sin(u * 40) * v + .02 * v)
	p.surface("mailles", f, nu, nv, .11)
	p.surface("mailles", f, nu, nv, .11, envers=True, ton=.5)


def anneaux():
	import bpy
	import numpy as np
	if "mailles" in bpy.data.materials:
		return
	c, n = 256, 8
	y, x = np.mgrid[0:c, 0:c] / c * n
	h = np.zeros((c, c))
	for dx, dy in ((0, 0), (.5, .5), (1, 0), (0, 1), (1, 1), (.5, -.5), (-.5, .5), (1.5, .5), (.5, 1.5)):
		u, v = (x % 1) - dx, (y % 1) - dy
		r = np.sqrt(u * u + (v * 1.05) ** 2)
		h = np.maximum(h, np.clip(1 - np.abs(r - .42) / .13, 0, 1) ** .5 * (.75 + .25 * np.sign(u) * (1 if dx % 1 else -1)))
	gris = .035 + .42 * h
	coul = np.dstack([gris * 1.02, gris, gris * .97])
	gy, gx = np.gradient(h, 1 / c * n)
	nor = np.dstack([-gx * .22, gy * .22, np.ones_like(h)])
	nor /= np.linalg.norm(nor, axis=2, keepdims=True)
	mat = bpy.data.materials.new("mailles")
	mat.use_nodes = True
	a = mat.node_tree
	b = a.nodes["Principled BSDF"]
	b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = .75, .5
	t = a.nodes.new("ShaderNodeTexImage")
	t.image = forge._image("mailles_c", coul)
	a.links.new(t.outputs["Color"], b.inputs["Base Color"])
	t = a.nodes.new("ShaderNodeTexImage")
	t.image = forge._image("mailles_n", nor * .5 + .5, False)
	m = a.nodes.new("ShaderNodeNormalMap")
	a.links.new(t.outputs["Color"], m.inputs["Color"])
	a.links.new(m.outputs["Normal"], b.inputs["Normal"])


def boucle(p, o, n, haut, taille=.04, mat="laiton"):
	"""Une boucle de ceinture posée sur la sangle ; haut : le sens de la sangle."""
	n, haut = Vector(n).normalized(), Vector(haut).normalized()
	c = n.cross(haut)
	coins = [o + c * x * taille + haut * y * taille + n * .006 for x, y in ((-.6, -.5), (.6, -.5), (.6, .5), (-.6, .5))]
	p.tube(mat, coins, taille * .11, 6, ferme=True)
	p.tube(mat, [o + n * .008 - haut * taille * .5, o + n * .012 + haut * taille * .55], taille * .08, 5)


def cuirasse():
	"""Un plastron et sa dossière, posés debout : arête, bords roulés, tassettes, sangles."""
	p = Piece("cuirasse")
	H = .56
	def coupe(t):  # largeur et profondeur selon la hauteur
		tours = [(0, .205, .150), (.18, .185, .135), (.42, .215, .165), (.68, .235, .178), (.86, .215, .150), (1, .175, .115)]
		for (a, w, d), (b, w2, d2) in zip(tours, tours[1:]):
			if t <= b:
				k = (t - a) / (b - a)
				k = k * k * (3 - 2 * k)
				return w + (w2 - w) * k, d + (d2 - d) * k
		return tours[-1][1:]
	def peau(a, t, e=0.):
		w, d = coupe(t)
		s, c = math.sin(a), math.cos(a)
		x = math.copysign(abs(s) ** .85, s) * (w + e)
		z = math.copysign(abs(c) ** .9, c) * (d + e)
		if c > 0:  # l'arête du plastron
			z += .030 * max(0, 1 - abs(x) / .10) * math.sin(min(1, t * 1.15) * math.pi)
		return Vector((x, .10 + t * H, z))
	n, m = 44, 18
	def ouvert(u, v):
		a = (u * 2 - 1) * math.pi
		cote = abs(abs(a) - math.pi / 2)  # sous les bras
		if v > .56 and cote < .36 * ((v - .56) / .44) ** .5 + .12:
			return True
		return v > .90 and (abs(a) < .62 or math.pi - abs(a) < .5) and v > .90 + .1 * (abs(a) / .62) ** 2 * (abs(a) < .62)
	for e, ton, envers in ((0., 1., False), (-.006, .4, True)):
		V = [peau((i / n * 2 - 1) * math.pi, j / m, e) for j in range(m + 1) for i in range(n)]
		F, UV = [], []
		for j in range(m):
			for i in range(n):
				if ouvert((i + .5) / n, (j + .5) / m):
					continue
				q = [j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i]
				u = [(i / n * 5, j / m * 2), ((i + 1) / n * 5, j / m * 2), ((i + 1) / n * 5, (j + 1) / m * 2), (i / n * 5, (j + 1) / m * 2)]
				F.append(q[::-1] if envers else q)
				UV.append(u[::-1] if envers else u)
		p.bosseler(p.poser("acier", V, F, UV, ton), .003, .09)
	# les tassettes : trois lames sous la taille
	for k in range(3):
		def lame(u, v, k=k):
			a = (u * 2 - 1) * math.pi
			q = peau(a, 0, .010 + .016 * k + .012 * v)
			return Vector((q.x, .115 - k * .036 - v * .046, q.z))
		p.surface("acier", lame, n, 2, .3, True, .92, True)
		c = [lame(i / n, 1) for i in range(n)]
		p.tube("fer", c, .0045, 5, ferme=True)
	bord = [peau((i / n * 2 - 1) * math.pi, .02, .004) for i in range(n)]
	p.ruban("cuir_noir", bord, dehors(bord), .042, .008, .2, True)
	boucle(p, peau(0, .02, .012), (0, 0, 1), (1, 0, 0), .055)
	for s in (-1, 1):  # l'emmanchure et l'encolure roulées, les épaulières de cuir
		tour = []
		for i in range(25):
			b = i / 24 * TAU
			v = .80 + .23 * math.sin(b)
			larg = .30 * math.cos(b)
			tour.append(peau(s * (math.pi / 2 + larg * (1.15 if v > .8 else .9)), min(v, .985), .003))
		p.tube("fer", tour[:-1], .009, 6, ferme=True)
		pts = [peau(s * .92, .93, .006), peau(s * .98, 1, .004) + Vector((0, .02, -.01)), Vector((s * .165, .10 + H + .035, 0)), peau(s * (math.pi - .98), 1, .004) + Vector((0, .02, .01)), peau(s * (math.pi - .92), .93, .006)]
		nor = [(0, .5, 1), (0, 1, .5), (0, 1, 0), (0, 1, -.5), (0, .5, -1)]
		p.ruban("cuir_noir", pts, nor, .05, .008, .2)
		boucle(p, pts[0] + Vector((0, .0, .006)), (0, .5, 1), (0, 1, -.5), .045)
	for z, borne in ((1, .62), (-1, .5)):
		pts = []
		for i in range(11):
			a = (i / 10 * 2 - 1) * borne
			v = .90 + .1 * (abs(a) / .62) ** 2
			pts.append(peau(a if z > 0 else math.pi - a, min(v, 1), .003))
		p.tube("fer", pts, .009, 6)
	for s in (-1, 1):
		for y in (.2, .36):
			pts = [peau(s * (math.pi / 2 + d), y, .006) for d in (-.42, -.2, 0, .2, .42)]
			p.ruban("cuir_noir", pts, dehors(pts), .034, .007, .2)
			boucle(p, pts[1], (pts[1].x, 0, pts[1].z), pts[2] - pts[0], .036)
	return finir(p, angle=45)


def lames(p, M, n, large, recouvre, rayon, mat, bord, pas=.052):
	"""Des lames qui se chevauchent, chacune un arc au bord roulé."""
	avant, p.repere = p.repere, p.repere @ M
	for k in range(n):
		t = k / max(n - 1, 1)
		r = rayon * (1 - .16 * t)
		def f(u, v, k=k, r=r):
			a = (u - .5) * large * (1 - .10 * t)
			return Vector((r * math.sin(a), r * math.cos(a) * .92 - v * .010 + .004 * (n - k), k * pas + (v - .5) * pas * recouvre + .018 * math.cos(a * 1.4)))
		p.surface(mat, f, 16, 3, .3, envers=True, ton=tirer(.88, 1.05))
		p.surface(mat, lambda u, v: f(u, v) - Vector((0, .005, 0)), 16, 1, .3, ton=.45)
		p.tube(bord, [f(i / 16, 1) for i in range(17)], .006, 5)
		for u in (.08, .5, .92):
			q = f(u, .45)
			p.rivet(bord, q, (q.x, q.y, 0), .009)
	p.repere = avant


def epaulieres():
	"""Une paire, posée au sol : une coque et trois lames, sur leur cuir."""
	p = Piece("epaulieres")
	for s in (-1, 1):
		M = Matrix.Translation((s * .17, -.02, -.06)) @ Matrix.Rotation(s * .28, 4, "Y")
		lames(p, M, 4, 2.5, 1.45, .155, "acier", "fer")
		p.repere = M
		def coque(u, v):
			a, t = (u - .5) * 2.7, v * math.pi / 2
			return Vector((.162 * math.sin(a) * math.cos(t), .162 * math.cos(a) * math.cos(t) * .92 + .018, -.02 - .13 * math.sin(t)))
		p.surface("acier", coque, 16, 7, .3, ton=1.02)
		p.tube("fer", [coque(i / 16, 0) for i in range(17)], .008, 6)
		p.ruban("cuir_noir", [Vector((-.15, .03, .04)), Vector((-.1, .008, .05)), Vector((0, .002, .055)), Vector((.1, .008, .05)), Vector((.15, .03, .04))], [(0, 1, 0)] * 5, .04, .007, .2)
		p.repere = Matrix.Identity(4)
	return au_sol(p)


def au_sol(p, brillantes=(), **k):
	bas = min(v.y for v in p.sommets)
	for v in p.sommets:
		v.y -= bas
	return finir(p, brillantes, **k)


def manchon(p, M, L, r0, r1, mat, bord, attelles=0, sangles=3, ouverture=.5, metal="fer"):
	"""Une gaine d'avant-bras ou de jambe, couchée le long de z, ouverte dessous."""
	avant, p.repere = p.repere, p.repere @ M
	def f(u, v, e=0.):
		a = math.pi / 2 + (u - .5) * (TAU - ouverture)
		r = r0 + (r1 - r0) * v + .008 * math.sin(v * math.pi) + e
		return Vector((r * math.cos(a), r * math.sin(a) * .92, (v - .5) * L))
	q = p.surface(mat, f, 22, 8, .25, envers=False)
	p.surface(mat, lambda u, v: f(u, v, -.007), 22, 4, .25, envers=True, ton=.5)
	for v in (0, 1):
		p.tube(bord, [f(i / 22, v) for i in range(23)], .007, 6)
	for k in range(attelles):
		u = .5 + (k - (attelles - 1) / 2) * .13
		pts = [f(u, v, .003) for v in (.08, .3, .55, .8, .94)]
		p.ruban(metal, pts, [Vector((q_.x, q_.y, 0)) for q_ in pts], .026, .007, .2)
		for v in (.12, .5, .9):
			q_ = f(u, v, .009)
			p.rivet(metal, q_, (q_.x, q_.y, 0), .007)
	for k in range(sangles):
		v = (k + .5) / sangles
		pts = [f(i / 14, v, .004) for i in range(15)]
		p.ruban("cuir_noir", pts, [Vector((q_.x, q_.y, 0)) for q_ in pts], .028, .006, .2)
		boucle(p, f(.24, v, .008), Vector((f(.24, v).x, f(.24, v).y, 0)), f(.28, v) - f(.2, v), .034)
	p.repere = avant
	return q


def brassards():
	p = Piece("brassards")
	for s in (-1, 1):
		manchon(p, Matrix.Translation((s * .115, .08, 0)) @ Matrix.Rotation(s * .16, 4, "Y") @ Matrix.Rotation(s * .3, 4, "Z"), .34, .085, .062, "cuir", "cuir_noir", 5, 2)
	return au_sol(p)


def jambieres():
	"""Des grèves d'acier et leur genouillère."""
	p = Piece("jambieres")
	for s in (-1, 1):
		M = Matrix.Translation((s * .13, .1, 0)) @ Matrix.Rotation(s * .12, 4, "Y") @ Matrix.Rotation(s * .22, 4, "Z")
		manchon(p, M, .44, .088, .066, "acier", "fer", 0, 3, 1.5)
		p.repere = M
		p.tube("acier", [Vector((0, (.088 - .022 * t) * .92 + .002, (t - .5) * .44)) for t in (0, .5, 1)], [.007, .009, .006], 6, .3)
		def genou(u, v):
			a, t = u * TAU, v * math.pi / 2
			return Vector((.088 * math.cos(a) * math.cos(t), .055 + .075 * math.sin(t), -.27 + .085 * math.sin(a) * math.cos(t)))
		p.surface("acier", genou, 20, 6, .3, True, envers=True)
		p.tube("fer", [genou(i / 20, 0) for i in range(20)], .007, 5, ferme=True)
		p.rivet("fer", (0, .13, -.27), (0, 1, 0), .02, .5)
		p.repere = Matrix.Identity(4)
	return au_sol(p)


def ceinturon():
	"""Une ceinture large, enroulée sur elle-même, sa boucle devant."""
	p = Piece("ceinturon")
	pts, nor = [], []
	for i in range(75):
		t = i / 74
		a = t * TAU * 2.35 + .6
		r = .075 + .095 * t
		q = Vector((r * math.cos(a), .045, r * math.sin(a)))
		if t > .93:
			q += Vector((math.cos(a), 0, math.sin(a))) * (t - .93) * .5
		pts.append(q)
		nor.append(Vector((math.cos(a), 0, math.sin(a))))
	p.ruban("cuir", pts, nor, .085, .010, .22)
	for i in range(6, 72, 5):
		for y in (-.024, .024):
			p.rivet("laiton", pts[i] + nor[i] * .010 + Vector((0, y, 0)), nor[i], .0085)
	fin = pts[-1]
	boucle(p, fin + nor[-1] * .006, nor[-1], Vector((-nor[-1].z, 0, nor[-1].x)), .10)
	return au_sol(p)


def chapeau_magicien():
	"""Un vieux feutre à larges bords, la pointe affaissée."""
	p = Piece("chapeau_magicien")
	pr = lisser([(.20, .055), (.185, .10), (.155, .19), (.11, .30), (.065, .40), (.03, .48), (0, .50)], 3)
	q = p.tourner("laine_grise", pr, 30, .22)
	def tombe(v):
		t = max(0, (v.y - .16) / .34)
		return Vector((v.x + .16 * t ** 2.2, v.y - .10 * t ** 2.4, v.z + .05 * t ** 2)) + noise.noise_vector(v * 11) * .012 * min(1, t * 2 + .3)
	p.deformer(q, tombe)
	def bord(u, v):
		a = -u * TAU
		r = .195 + .165 * v
		y = .055 - .028 * math.sin(v * 2.2) + v * v * (.040 * math.sin(a * 2 + .6) + .022 * math.sin(a * 3 + 2))
		return Vector((r * math.cos(a), y, r * math.sin(a) * .95))
	p.surface("laine_grise", bord, 40, 6, .22, True, envers=True)
	p.surface("laine_grise", lambda u, v: bord(u, v) - Vector((0, .007, 0)), 40, 3, .22, True, .6)
	p.tube("laine_grise", [bord(i / 40, 1) - Vector((0, .003, 0)) for i in range(40)], .006, 6, .2, True, ton=.8)
	c = cercle(.193, .075, 30, 1.)
	p.ruban("cuir_noir", c, dehors(c), .032, .006, .2, True)
	boucle(p, Vector((0, .075, .200)), (0, 0, 1), (1, 0, 0), .044)
	return au_sol(p)


def couronne_elfe():
	"""Deux fils d'argent tressés, des feuilles, une pierre pâle."""
	p = Piece("couronne_elfe")
	unie("pierre_de_lune", (150, 164, 170), .14, .2, .03, 1., (120, 170, 200))
	R0 = .165
	haut = lambda a: .075 + .035 * max(0, math.cos(a - math.pi / 2)) ** 3
	for s in range(3):
		pts = []
		for i in range(72):
			a = i / 72 * TAU
			b = a * 9 + s * TAU / 3
			pts.append(Vector(((R0 + .009 * math.cos(b)) * math.cos(a), haut(a) - .03 + .009 * math.sin(b), (R0 + .009 * math.cos(b)) * math.sin(a))))
		p.tube("argent", pts, .0055, 5, ferme=True)
	for i in range(18):
		a = i / 18 * TAU + .09
		d = Vector((math.cos(a), 0, math.sin(a)))
		cote = Vector((-d.z, 0, d.x)) * (1 if i % 2 else -1)
		long = .06 + .05 * max(0, math.cos(a - math.pi / 2)) ** 2
		o = d * R0 + Vector((0, haut(a) - .022, 0))
		vers = (Vector((0, 1, 0)) + cote * .55 + d * .12).normalized() * long
		large = vers.cross(d).normalized()
		def f(u, v, o=o, vers=vers, large=large, d=d):
			return o + vers * v + large * (u - .5) * .034 * math.sin(math.pi * min(1, v * .93 + .05)) + d * (.008 * abs(u - .5) * 2 + .012 * v * v)
		p.surface("argent", f, 4, 6, .2)
		p.surface("argent", f, 4, 6, .2, envers=True, ton=.7)
		p.tube("argent", [f(.5, t) + d * .001 for t in (0, .5, .97)], [.003, .0025, .0008], 4)
	o = Vector((0, haut(math.pi / 2) - .012, R0 + .014))
	p.caillou("pierre_de_lune", o, .021, 0, sub=2, etirer=(.8, 1.2, .6))
	p.tube("argent", [o + Vector((.019 * math.cos(a), .027 * math.sin(a), .0)) for a in (i * TAU / 16 for i in range(16))], .0045, 5, ferme=True)
	return au_sol(p, ["pierre_de_lune"])


# --- Les bijoux : posés sur un bout de cuir, sinon on ne les verrait pas -------------------

def napperon(p, taille=.19, mat="cuir_use"):
	"""Un carré de cuir souple jeté au sol, les coins relevés."""
	def f(u, v, e=0.):
		x, z = (u - .5) * 2, (v - .5) * 2
		r = max(abs(x), abs(z))
		y = .012 + .030 * (abs(x) * abs(z)) ** 1.5 + .012 * noise.noise(Vector((x * 1.6, z * 1.6, 3))) * r + e
		k = 1 + .05 * noise.noise(Vector((x * 2, z * 2, 9)))
		return Vector((x * taille * k, max(y, .003 + e), z * taille * k))
	p.surface(mat, f, 14, 14, .28, envers=True)
	p.surface(mat, lambda u, v: f(u, v, -.004), 14, 6, .28, ton=.6)
	bords = [f(i / 14, 0) for i in range(15)] + [f(1, i / 14) for i in range(1, 15)] + [f(1 - i / 14, 1) for i in range(1, 15)] + [f(0, 1 - i / 14) for i in range(1, 14)]
	p.tube(mat, bords, .004, 5, .2, True, ton=.7)


def eclats(p, mat, V, F):
	"""Chaque facette à part, plus ou moins sombre : la lumière ne passe pas partout pareil."""
	for f in F:
		p.poser(mat, [V[i] for i in f], [list(range(len(f)))], [[(0, 0)] * len(f)], tirer(.35, 1.))


def pierre_taillee(p, mat, o, n, r, metal, griffes=4):
	n = Vector(n).normalized()
	t = n.orthogonal().normalized()
	s = n.cross(t)
	k = 8
	V = []
	for rr, h in ((.55, -.35), (1, .0), (.72, .38), (.42, .48)):
		V += [Vector(o) + (t * math.cos(a) + s * math.sin(a)) * r * rr + n * r * h for a in (i * TAU / k for i in range(k))]
	F = [[a * k + i, a * k + (i + 1) % k, (a + 1) * k + (i + 1) % k, (a + 1) * k + i] for a in range(3) for i in range(k)] + [[3 * k + i for i in range(k)]]
	eclats(p, mat, V, F)
	p.tube(metal, [Vector(o) + (t * math.cos(a) + s * math.sin(a)) * r * .98 - n * r * .12 for a in (i * TAU / 18 for i in range(18))], r * .16, 6, ferme=True)
	for i in range(griffes):
		a = i * TAU / griffes + .4
		d = t * math.cos(a) + s * math.sin(a)
		p.tube(metal, [Vector(o) + d * r * 1.06 - n * r * .1, Vector(o) + d * r * 1.02 + n * r * .2, Vector(o) + d * r * .76 + n * r * .42], [r * .13, r * .12, r * .07], 5)


def pierres():
	unie("rubis", (128, 12, 22), .12, .5, .03)
	unie("saphir", (22, 46, 124), .12, .5, .03)
	unie("emeraude", (20, 92, 50), .12, .5, .03)


def anneau(nom, metal, gemme, feuilles=False):
	p = Piece(nom)
	pierres()
	napperon(p, .17)
	r = .078
	M = Matrix.Translation((0, .034, .01)) @ Matrix.Rotation(-1.15, 4, "X") @ Matrix.Rotation(.3, 4, "Y")
	M = Matrix.Translation((.0, .062, .0)) @ Matrix.Rotation(.45, 4, "Y") @ Matrix.Rotation(.55, 4, "X")
	p.repere = M
	pts = [Vector((r * math.cos(a), r * math.sin(a), 0)) for a in (i * TAU / 40 for i in range(40))]
	if feuilles:  # deux tiges d'argent qui se tordent
		for q in range(2):
			p.tube(metal, [v * (1 + .10 * math.cos(i / 40 * TAU * 7 + q * math.pi)) + Vector((0, 0, .010 * math.sin(i / 40 * TAU * 7 + q * math.pi))) for i, v in enumerate(pts)], .0075, 6, ferme=True)
	else:
		p.ruban(metal, [v * .96 for v in pts], pts, [.022 + .016 * max(0, v.y / r) ** 3 for v in pts], .013, .2, True)
		p.tube(metal, [v * 1.12 + Vector((0, 0, .011)) for v in pts], .003, 5, ferme=True, ton=.8)
		p.tube(metal, [v * 1.12 - Vector((0, 0, .011)) for v in pts], .003, 5, ferme=True, ton=.8)
	pierre_taillee(p, gemme, (0, r * 1.20, 0), (0, 1, 0), .032, metal)
	p.repere = Matrix.Identity(4)
	return finir(p, ["rubis", "saphir", "emeraude"])


def anneau_vie():
	return anneau("anneau_vie", "or", "rubis")


def anneau_esprit():
	return anneau("anneau_esprit", "argent", "saphir")


def anneau_elfique():
	return anneau("anneau_elfique", "argent", "emeraude", True)


def chaine(p, points, mat, long=.022, r=.0032):
	P = [Vector(q) for q in points]
	s = [0.]
	for a, c in zip(P, P[1:]):
		s.append(s[-1] + (c - a).length)
	pas = long * .72
	i = 0
	for k in range(int(s[-1] / pas)):
		d = (k + .5) * pas
		while s[i + 1] < d:
			i += 1
		o = P[i].lerp(P[i + 1], (d - s[i]) / (s[i + 1] - s[i]))
		t = (P[i + 1] - P[i]).normalized()
		c = t.cross(Vector((0, 1, 0))).normalized()
		if k % 2:
			c = (c + Vector((0, 1, 0)) * .75).normalized()
		p.tube(mat, [o + t * math.cos(a) * long * .5 + c * math.sin(a) * long * .30 for a in (j * TAU / 8 for j in range(8))], r, 4, ferme=True)


def pendeloque(nom, metal, gemme, forme):
	p = Piece(nom)
	pierres()
	napperon(p, .20, "cuir_noir" if gemme == "rubis" else "cuir_use")
	pts = [Vector((.135 * math.sin(a) * (1 + .12 * math.sin(a * 3)), .026 + .006 * math.sin(a * 5), -.02 - .105 * math.cos(a) * (1 + .1 * math.sin(a * 2)))) for a in (math.pi * .94 - i / 60 * TAU * .94 for i in range(61))]
	chaine(p, pts, metal)
	o = Vector((0, .034, .115))
	forme(p, o, metal, gemme)
	return finir(p, ["rubis", "saphir", "emeraude"])


def collier():
	def forme(p, o, metal, gemme):
		n = Vector((0, 1, .25)).normalized()
		p.tourner(metal, [(0, 0)], 3) if False else None
		c = [o + Vector((.050 * math.cos(a), .0, .050 * math.sin(a))) for a in (i * TAU / 24 for i in range(24))]
		p.tube(metal, c, .009, 7, ferme=True)
		for i in range(8):
			a = i * TAU / 8
			d = Vector((math.cos(a), 0, math.sin(a)))
			p.tube(metal, [o + d * .048, o + d * .066, o + d * .078], [.009, .006, .001], 5)
		pierre_taillee(p, gemme, o + Vector((0, .012, 0)), n, .040, metal, 6)
	return pendeloque("collier", "or", "rubis", forme)


def pendentif():
	def forme(p, o, metal, gemme):
		goutte = [o + Vector((.034 * math.sin(a) * (1 - .35 * math.cos(a)), 0, .052 * -math.cos(a) + .02)) for a in (i * TAU / 26 for i in range(26))]
		p.tube(metal, goutte, .008, 7, ferme=True)
		pierre_taillee(p, gemme, o + Vector((0, .010, .030)), (0, 1, .15), .030, metal)
		p.tube(metal, [o + Vector((0, .004, -.036)), o + Vector((0, .010, -.052)), o + Vector((0, .002, -.066))], .006, 6)
	return pendeloque("pendentif", "argent", "saphir", forme)


def gemme():
	"""Un rubis brut, gros comme le poing, pris dans des griffes de fer."""
	p = Piece("gemme")
	unie("rubis_brut", (112, 14, 24), .16, .45, .03)
	n, h = 7, .19
	p.repere = Matrix.Translation((0, .085, 0)) @ Matrix.Rotation(.5, 4, "Z") @ Matrix.Rotation(.3, 4, "X")
	ray = [tirer(.062, .082) for _ in range(n)]
	V = [Vector((ray[i] * math.cos(i * TAU / n) * k, y, ray[i] * math.sin(i * TAU / n) * k)) for y, k in ((-h * .5, .55), (-h * .30, 1), (h * .28, 1), (h * .44, .5)) for i in range(n)] + [Vector((.01, h * .56, .006)), Vector((0, -h * .55, 0))]
	F = [[a * n + i, (a + 1) * n + i, (a + 1) * n + (i + 1) % n, a * n + (i + 1) % n] for a in range(3) for i in range(n)]
	F += [[3 * n + i, 4 * n, 3 * n + (i + 1) % n] for i in range(n)] + [[i, (i + 1) % n, 4 * n + 1] for i in range(n)]
	eclats(p, "rubis_brut", V, F)
	for f in range(5):
		a = f * TAU / 5
		d = Vector((math.cos(a), 0, math.sin(a)))
		p.tube("fer_noir", [Vector((0, -h * .62, 0)) + d * .02, d * .085 + Vector((0, -h * .34, 0)), d * .092 + Vector((0, 0, 0)), d * .078 + Vector((0, h * .20, 0))], [.012, .011, .008, .003], 6)
	p.tourner("fer_noir", [(0, -h * .70), (.03, -h * .68), (.036, -h * .58), (.02, -h * .5)], 12)
	return au_sol(p, ["rubis_brut"], angle=20)


# --- Étoffes ------------------------------------------------------------------------------

def rouleau(p, mat, L, tours, epais, r0, ton=1.):
	"""Une étoffe roulée le long de x."""
	n = int(tours * 22)
	def f(u, v):
		a = v * tours * TAU
		r = r0 + epais * tours * v
		x = (u - .5) * L * (1 - .06 * v + .05 * math.sin(v * 17)) + .010 * math.sin(a * 2 + u * 3)
		q = Vector((x, r * math.sin(a), r * math.cos(a)))
		return q + noise.noise_vector(q * 9) * .012
	p.surface(mat, f, 12, n, .2, envers=True, ton=ton)
	p.surface(mat, lambda u, v: f(u, v) * .985, 6, n // 2, .2, ton=ton * .6)
	return r0 + epais * tours


def cape():
	"""Roulée et sanglée, comme derrière une selle."""
	p = Piece("cape")
	r = rouleau(p, "laine_brune", .46, 3.6, .024, .018)
	fin = 3.6 * TAU
	serre = lambda a: r - .024 * ((fin - a) % TAU) / TAU + .004  # le rouleau est une spirale
	for x in (-.13, .13):
		c = [Vector((x, serre(a) * math.sin(a), serre(a) * math.cos(a))) for a in (i * TAU / 26 for i in range(26))]
		p.ruban("cuir_noir", c, [Vector((0, v.y, v.z)) for v in c], .032, .007, .2, True)
		boucle(p, c[5] + Vector((0, .004, .004)), (0, c[5].y, c[5].z), Vector((0, c[6].y - c[4].y, c[6].z - c[4].z)), .036)
	return au_sol(p)


def pliee(p, mat, L, W, plis, epais=.030, y0=0., ton=1.):
	"""Une étoffe pliée en pile : des plis épais, serrés les uns sur les autres, aux tranches rondes."""
	for k in range(plis):
		dx, dz, tourne = tirer(-.008, .008), tirer(-.010, .010), tirer(-.03, .03)
		l, w = L * (1 - .02 * k) * tirer(.97, 1.02), W * (1 - .02 * k) * tirer(.96, 1.02)
		def f(u, v, k=k):
			a = -u * TAU
			c, d = math.cos(a), math.sin(a)
			x = (v - .5) * l
			bout = 1 - .35 * abs(2 * v - 1) ** 10
			z = w * .5 * math.copysign(abs(c) ** .30, c) + .006 * math.sin(v * 9 + k)
			y = y0 + (k + .5 + .56 * bout * math.copysign(abs(d) ** .55, d)) * epais
			y += .014 * (1 - (2 * v - 1) ** 2) * k / plis - .010 * k / plis * (2 * z / w) ** 2
			q = Vector((x * math.cos(tourne) - z * math.sin(tourne) + dx, y, x * math.sin(tourne) + z * math.cos(tourne) + dz))
			return q + noise.noise_vector(q * 7 + Vector((k * 2., 0, 0))) * .009
		n, m = 26, 12
		p.surface(mat, f, n, m, .2, True, ton=ton * tirer(.88, 1.05))
		for v in (0, 1):  # la tranche
			V = [f(i / n, v) for i in range(n)]
			F = [list(range(n)) if v == 0 else list(range(n))[::-1]]
			p.poser(mat, V, F, [[(V[i].z / .2, V[i].y / .2) for i in g] for g in F], ton * .7)


def cape_elfe():
	"""Pliée, une feuille d'argent en broche."""
	p = Piece("cape_elfe")
	pliee(p, "laine_verte", .38, .28, 5)
	haut = .150
	o = Vector((.05, haut + .004, .05))
	def f(u, v):
		w = (v - .5) * .13
		return o + Vector((w * .8 + (u - .5) * .06 * math.sin(math.pi * (v * .94 + .03)) * .6, .004 + .012 * (1 - (2 * u - 1) ** 2), w * .6 - (u - .5) * .06 * math.sin(math.pi * (v * .94 + .03)) * .8))
	p.surface("argent", f, 6, 10, .2, envers=True)
	p.surface("argent", f, 6, 10, .2, ton=.6)
	p.tube("argent", [f(.5, t / 6) + Vector((0, .002, 0)) for t in range(7)] + [o + Vector((.075, .012, .055))], .0035, 5)
	return au_sol(p)


def robe_magicien():
	"""Pliée, sa cordelière et ses deux glands posés dessus."""
	p = Piece("robe_magicien")
	pliee(p, "laine_nuit", .40, .30, 6, .028)
	haut = .176
	pts = [Vector((.13 * math.cos(a) * (1 + .25 * math.sin(a * 2)), haut + .016, .075 * math.sin(a))) for a in (.9 + i / 40 * TAU * 1.6 for i in range(41))]
	pts += [Vector((.0, haut + .012, .11)), Vector((-.02, haut - .012, .158)), Vector((-.03, .10, .170)), Vector((-.03, .05, .170))]
	p.corde("paille", pts, .010)
	o = pts[-1]
	for i in range(9):
		a = i * TAU / 9
		p.tube("paille", [o, o + Vector((.013 * math.cos(a), -.018, .013 * math.sin(a))), o + Vector((.018 * math.cos(a), -.046, .014 * math.sin(a)))], [.004, .005, .003], 4)
	return au_sol(p)


# --- Bois, longue-vue ----------------------------------------------------------------------

def bout_de_bois(p, M, L, r, fendue=False):
	"""Un rondin d'écorce, ses cernes aux deux bouts ; fendu, il montre son cœur."""
	cernes()
	avant, p.repere = p.repere, p.repere @ M
	arc = math.pi * .98 if fendue else TAU
	n = 11 if fendue else 20
	def peau(u, v):
		a = u * arc
		q = Vector((math.cos(a), math.sin(a), (v - .5) * L / r))
		k = 1 + .07 * noise.noise(Vector((q.x * 1.3, q.y * 1.3, q.z * .35)) + p.decalage)
		return Vector((q.x * r * k, q.y * r * k, q.z * r))
	if fendue:
		p.surface("ecorce", peau, n, 7, .22, envers=False)
		def coeur(u, v):
			a, c = peau(0, v), peau(1, v)
			q = c.lerp(a, u)
			return q + Vector((0, .010 * noise.noise(Vector((u * 7, v * 1.2, 2)) + p.decalage), 0))
		p.surface("bois_brut", coeur, 8, 7, .22, ton=1.1, envers=False)
	else:
		p.surface("ecorce", peau, n, 7, .22, True)
	for v in (0, 1):
		bord = [peau(i / n, v) for i in range(n + (1 if fendue else 0))]
		c = Vector((0, 0, bord[0].z))
		V = [c] + bord
		m = len(bord)
		F = [[0, i + 1, (i + 1) % m + 1] for i in range(m if not fendue else m - 1)]
		if v == 0:
			F = [f[::-1] for f in F]
		p.poser("cernes", V, F, [[(.5 + V[i].x / r * .47, .5 + V[i].y / r * .47) for i in f] for f in F])
	p.repere = avant


def cernes():
	import bpy
	import numpy as np
	if "cernes" in bpy.data.materials:
		return
	c = 256
	y, x = (np.mgrid[0:c, 0:c] / c - .5) * 2
	rng = np.random.default_rng(4)
	a = np.arctan2(y, x)
	r = np.sqrt((x + .06) ** 2 + (y - .04) ** 2) * (1 + .03 * np.sin(a * 3 + 1) + .015 * np.sin(a * 7))
	an = .5 + .5 * np.sin(r * 95 + 2.5 * np.sin(r * 11))
	g = .60 + .16 * an - .12 * (r > .86) - .22 * np.exp(-(r / .05) ** 2)
	g -= .30 * (np.abs(np.sin(a * 2.5 + 1.2 * r)) < .02 * (1.2 - r)) + .05 * rng.random((c, c))
	coul = np.dstack([g * .66, g * .54, g * .39])
	mat = bpy.data.materials.new("cernes")
	mat.use_nodes = True
	b = mat.node_tree.nodes["Principled BSDF"]
	b.inputs["Roughness"].default_value = .9
	t = mat.node_tree.nodes.new("ShaderNodeTexImage")
	t.image = forge._image("cernes_c", coul)
	mat.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])


def buche():
	"""Un rondin et une bûche fendue."""
	p = Piece("buche")
	bout_de_bois(p, Matrix.Translation((-.07, .085, 0)) @ Matrix.Rotation(.10, 4, "Y"), .56, .085)
	bout_de_bois(p, Matrix.Translation((.11, .035, .02)) @ Matrix.Rotation(-.18, 4, "Y") @ Matrix.Rotation(-.55, 4, "Z"), .50, .10, True)
	return au_sol(p, angle=50)


def longue_vue():
	"""Trois tubes de laiton, le plus gros gainé de cuir."""
	p = Piece("longue_vue")
	p.repere = Matrix.Translation((0, .058, 0)) @ Matrix.Rotation(.3, 4, "Y") @ Matrix.Rotation(math.pi / 2, 4, "X")
	unie("lentille", (22, 34, 40), .04, 0, .06)
	def tube(r, y0, y1, mat, bague=.006):
		p.tourner(mat, [(r, y0), (r, y1)], 22, .2)
		for y in (y0, y1):
			p.tourner("laiton", [(r - .002, y - .014), (r + bague, y - .012), (r + bague + .002, y), (r + bague, y + .012), (r - .002, y + .014)], 22, .2)
	tube(.052, -.34, .02, "cuir_noir")
	tube(.043, .02, .19, "laiton")
	tube(.034, .19, .33, "laiton")
	p.tourner("laiton", [(.034, .33), (.046, .345), (.046, .362), (.022, .366)], 22, .2)
	p.tourner("lentille", [(.022, .362), (0, .364)], 16)
	p.tourner("laiton", [(.053, -.40), (.060, -.395), (.060, -.345), (.052, -.335)], 22, .2)
	p.tourner("lentille", [(0, -.392), (.030, -.390), (.053, -.384)], 22)
	for y in (-.29, -.03):
		p.corde("cuir", [Vector((.054 * math.cos(a), y, .054 * math.sin(a))) for a in (i * TAU / 18 for i in range(18))], .004, brins=2, ferme=True)
	return au_sol(p, ["lentille"])


def longue_vue_commune():
	"""La longue-vue du marchand : un fût de bois ciré, un seul tirage de laiton, plus fine que l'autre. Tenue en main."""
	p = Piece("longue_vue_commune")
	p.repere = Matrix.Rotation(math.pi, 4, "X")  # la main serre le fût, la grande lentille vers le haut
	unie("lentille", (22, 34, 40), .04, 0, .06)
	def bague(r, y, demi=.012):
		p.tourner("laiton", [(r - .002, y - demi - .002), (r + .004, y - demi), (r + .006, y), (r + .004, y + demi), (r - .002, y + demi + .002)], 22, .2)
	p.tourner("bois_poli", [(.041, -.31), (.0405, -.16), (.038, 0), (.035, .10)], 24, .3)
	p.tourner("laiton", [(.028, .09), (.028, .27)], 22, .2)
	bague(.041, -.30, .016)
	bague(.035, .095, .016)
	p.tourner("laiton", [(.028, .27), (.036, .280), (.036, .296), (.018, .300)], 22, .2)
	p.tourner("lentille", [(.018, .296), (0, .298)], 16)
	p.tourner("laiton", [(.041, -.345), (.046, -.342), (.046, -.316), (.041, -.31)], 22, .2)
	p.tourner("lentille", [(0, -.338), (.024, -.336), (.042, -.331)], 22)
	return finir(p, ["lentille"])


PETITS = [potion_vie, grande_potion_vie, potion_mana, grande_potion_mana, potion_vitesse, potion_resistance, potion_force,
	potion_regeneration, fiole_givre, bombe_feu, bombe_choc, bombe_fumigene, sac_de_butin, torche_a_main, aimant, piece, livre_magicien, grimoire, casque,
	cuirasse, epaulieres, brassards, jambieres, ceinturon, chapeau_magicien, couronne_elfe, anneau_vie, anneau_esprit,
	anneau_elfique, collier, pendentif, gemme, cape, cape_elfe, robe_magicien, buche, longue_vue, longue_vue_commune]


# --- Partagé avec meubles.py ---------------------------------------------------------------

def bosses_d_or(p, l, w, y0, y1):
	"""Un tas de pièces : la bosse, puis des pièces couchées dessus."""
	haut = lambda x, z: y1 - .13 + .15 * math.cos(x / l * 2.4) * math.cos(z / w * 2.2) + .035 * noise.noise(Vector((x * 6, z * 6, 1)))
	p.surface("or", lambda u, v: Vector(((u - .5) * l, haut((u - .5) * l, (v - .5) * w), (v - .5) * w)), 26, 16, .14, envers=True, ton=.55)
	for i in range(150):
		x, z = tirer(-.47, .47) * l, tirer(-.46, .46) * w
		o = Vector((x, haut(x, z) + tirer(.002, .014), z))
		M = Matrix.Translation(o) @ Matrix.Rotation(tirer(0, TAU), 4, "Y") @ Matrix.Rotation(tirer(-.42, .42) + (.9 if i % 11 == 0 else 0), 4, "X")
		avant, p.repere = p.repere, p.repere @ M
		r, n = tirer(.034, .046), 12
		p.tourner("argent" if i % 6 == 0 else "or", [(0, -.004), (r, -.004), (r, .003), (r * .84, .0045), (r * .80, .003), (0, .0034)], n, .1, ton=tirer(.75, 1.1))
		p.repere = avant
	pierres()
	for mat in ("rubis", "saphir", "emeraude", "rubis"):
		x, z = tirer(-.36, .36) * l, tirer(-.1, .38) * w
		p.caillou(mat, (x, haut(x, z) + .02, z), .028, 0, sub=1, facettes=6)
	x, z = .22 * l, .14 * w  # une coupe renversée
	p.repere = Matrix.Translation((x, haut(x, z) + .05, z)) @ Matrix.Rotation(1.2, 4, "Z") @ Matrix.Rotation(.4, 4, "X")
	p.tourner("argent", [(0, -.11), (.05, -.108), (.045, -.10), (.012, -.085), (.012, -.03), (.03, -.01), (.055, .02), (.062, .07), (.057, .07), (.05, .02), (0, .0)], 18, .2)
	p.repere = Matrix.Identity(4)


def meches_de_paille(p, o, vers, rayon, combien, long):
	"""Des brins qui dépassent, chacun un ruban plié vu des deux côtés."""
	vers = vers.normalized()
	t = vers.orthogonal().normalized()
	s = vers.cross(t)
	for _ in range(combien):
		a, r = tirer(0, TAU), rayon * tirer(0, 1) ** .5
		pied = o + (t * math.cos(a) + s * math.sin(a)) * r - vers * .03
		d = (vers + (t * math.cos(a) + s * math.sin(a)) * tirer(0, .55) + Vector((tirer(-.2, .2), tirer(-.25, .15), tirer(-.2, .2)))).normalized()
		fin = d * long * tirer(.55, 1.15)
		cote = d.cross(Vector((tirer(-1, 1), tirer(-1, 1), tirer(-1, 1)))).normalized() * tirer(.0035, .007)
		mi = pied + fin * .55 + Vector((0, tirer(-.01, .012), 0))
		bout = pied + fin + Vector((0, -tirer(0, .03), 0))
		V = [pied - cote, pied + cote, mi - cote, mi + cote, bout]
		u0 = tirer(0, 1)
		uv = [(u0, 0), (u0 + .03, 0), (u0, .4), (u0 + .03, .4), (u0 + .015, .8)]
		ton = tirer(.7, 1.15)
		for F in ([[0, 1, 3, 2], [2, 3, 4]], [[1, 0, 2, 3], [3, 2, 4]]):
			p.poser("paille", V, F, [[uv[i] for i in f] for f in F], ton)
