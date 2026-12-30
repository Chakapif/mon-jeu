"""outillage.py : ce qui se tient et ce qui se chausse : hache, pioche, flèche, gantelets, bottes, pierre (voir forge.py)."""
import math
import os
import sys

from mathutils import Matrix, Vector, noise

from forge import Piece, tirer, unie
from pieces import TAU, au_sol, boucle, cercle, dehors, finir, manchon

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from controle_signes import verifier  # noqa: E402
from motifs_graves import ENTAILLES  # noqa: E402


def doux(points, pas=4):
	"""Une courbe douce par des points de n'importe quelle dimension (position et rayons)."""
	P = [Vector(p) for p in points]
	suite = []
	for i in range(len(P) - 1):
		a, b, c, d = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
		for k in range(pas):
			t = k / pas
			suite.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
	return suite + [P[-1]]


def manche(p, points, mat="bois_poli", plat=.72, n=12):
	"""Un manche taillé : (x, y, z, rayon) de bas en haut, ovale."""
	S = doux(points, 5)
	q = p.tube(mat, [Vector(s[:3]) for s in S], [s[3] for s in S], n, .45, plat=plat)
	p.bosseler(q, .0022, .07)
	return S


def prise_de_cuir(p, S, bas, haut, r=1.10):
	"""Une lanière enroulée là où la main serre."""
	dedans = [s for s in S if bas <= s[1] <= haut]
	pts, tours = [], int((haut - bas) / .024)
	for i in range(tours * 12 + 1):
		t = i / (tours * 12)
		y = bas + (haut - bas) * t
		s = min(dedans, key=lambda k: abs(k[1] - y))
		a = i / 12 * TAU
		pts.append(Vector((s[0] + s[3] * r * math.cos(a), y, s[2] + s[3] * r * .80 * math.sin(a))))
	p.ruban("cuir_noir", pts, dehors([q - Vector((0, 0, 0)) for q in pts]), .027, .004, .15)


def forge_a_plat(p, mat, coupes, n=16, ech=.3, ton=1., debut=0., fin=1.):
	"""Un fer battu : des coupes (x, centre y, demi-hauteur, demi-épaisseur, courbure) d'un bout à l'autre."""
	S = doux(coupes, 5)
	m = len(S) - 1
	i0, i1 = round(debut * m), round(fin * m)
	def f(u, v):
		s = S[i0 + round(v * (i1 - i0))]
		a = u * TAU
		c, d = math.cos(a), math.sin(a)
		y = math.copysign(abs(c) ** .55, c)
		z = math.copysign(abs(d) ** .75, d)
		return Vector((s[0] + s[4] * y * y, s[1] + s[2] * y, s[3] * z))
	q = p.surface(mat, f, n, i1 - i0, ech, True, ton)
	p.bosseler(q, .0022, .05)
	return q


def hache_bucheron():
	"""La main est à l'origine, le manche monte, le tranchant regarde -x : comme l'ancienne."""
	p = Piece("hache_bucheron")
	S = manche(p, [(.045, -.273, 0, .034), (.030, -.235, 0, .033), (.006, -.15, 0, .024), (-.004, 0, 0, .023), (-.004, .30, 0, .023), (.004, .62, 0, .025), (0, .80, 0, .027), (0, .93, 0, .026), (0, .965, 0, .023)])
	prise_de_cuir(p, S, -.12, .10)
	h = .825
	coupes = [(.100, h, .050, .034, 0, 0), (.092, h, .058, .040, 0, 0), (.040, h, .062, .044, 0, 0), (-.010, h, .064, .042, 0, 0), (-.060, h - .002, .056, .027, 0, 0),
		(-.130, h - .012, .070, .016, .004, 0), (-.210, h - .030, .115, .010, .012, 0), (-.285, h - .052, .165, .0055, .030, 0), (-.335, h - .062, .188, .0012, .058, 0)]
	forge_a_plat(p, "fer_noir", coupes, 22, .3, fin=.72)
	forge_a_plat(p, "acier", coupes, 22, .3, debut=.72)
	k = 22  # le talon, carré
	bout = [Vector((.1005, h + .050 * math.copysign(abs(math.cos(a)) ** .55, math.cos(a)), .034 * math.copysign(abs(math.sin(a)) ** .75, math.sin(a)))) for a in (i * TAU / k for i in range(k))]
	p.poser("fer", bout, [list(range(k))], [[(v.y * 3, v.z * 3) for v in bout]])
	verifier({"la marque de la hache": ENTAILLES})
	for z in (-1, 1):  # trois entailles frappées sur chaque joue
		for trait in ENTAILLES:
			o = [Vector((-.065 + .02 * u, h - .002 + .032 * v, z * (.0245 + .003 * u))) for u, v in trait]
			p.tube("fer_rouille", o, .0028, 4)
	p.boite("bois_brut", (0, .967, 0), (.012, .012, .034), None, .002, .2)  # le coin
	return finir(p)


def pioche():
	"""Un pic d'un côté, un ciseau large de l'autre."""
	p = Piece("pioche")
	S = manche(p, [(0, -.316, 0, .032), (0, -.28, 0, .034), (0, -.20, 0, .027), (0, 0, 0, .025), (0, .40, 0, .026), (0, .90, 0, .029), (0, 1.16, 0, .034), (0, 1.34, 0, .040), (0, 1.372, 0, .037)], "bois_brut", .82)
	prise_de_cuir(p, S, -.16, .12)
	y0 = 1.285
	arc = lambda x: y0 + .045 - .52 * x * x
	pic = [(-.575, .006, .006), (-.50, .017, .015), (-.36, .027, .022), (-.20, .035, .028), (-.075, .046, .036), (0, .056, .055), (.075, .046, .036), (.20, .034, .032), (.34, .024, .038), (.46, .013, .048), (.53, .003, .056)]
	S = doux([(x, arc(x), h, e) for x, h, e in pic], 4)
	def f(u, v):
		s = S[round(v * (len(S) - 1))]
		a = u * TAU
		c, d = math.cos(a), math.sin(a)
		return Vector((s[0], s[1] + s[2] * math.copysign(abs(c) ** .5, c), s[3] * math.copysign(abs(d) ** .5, d)))
	q = p.surface("fer_noir", f, 16, len(S) - 1, .3, True)
	p.bosseler(q, .004, .06)
	for bouts, mat in (((-.578, -.44), "acier"), ((.40, .533), "acier")):  # les bouts, usés jusqu'à l'acier
		T = [s for s in S if bouts[0] <= s[0] <= bouts[1]]
		def g(u, v, T=T):
			s = T[round(v * (len(T) - 1))]
			a = u * TAU
			c, d = math.cos(a), math.sin(a)
			return Vector((s[0], s[1] + (s[2] + .0012) * math.copysign(abs(c) ** .5, c), (s[3] + .0012) * math.copysign(abs(d) ** .5, d)))
		p.surface(mat, g, 16, len(T) - 1, .3, True)
	for y, r in ((y0 - .055, .052), (y0 + .078, .048)):
		c = [Vector((r * math.cos(a), y, r * .86 * math.sin(a))) for a in (i * TAU / 18 for i in range(18))]
		p.ruban("fer", c, dehors(c), .030, .008, .25, True)
	p.boite("fer_rouille", (0, 1.374, 0), (.012, .014, .05), None, .002, .2)
	return finir(p)


def fleche():
	"""La même longueur que l'ancienne. La pointe finit vers +y : c'est ce bout que le jeu lance devant."""
	p = Piece("fleche")
	p.tube("bois_brut", [Vector((0, y, 0)) for y in (-.31, -.1, .1, .355)], [.0085, .0095, .0095, .0085], 7, .3)
	pointe = [(-.383, 0), (-.352, .013), (-.318, .023), (-.304, .021), (-.300, .009), (-.262, .0095)]
	for k in range(2):  # deux ailerons en croix
		M = Matrix.Rotation(k * math.pi / 2, 4, "Y")
		V = [M @ Vector((s * x, y, z)) for z in (0,) for s in (-1, 1) for y, x in pointe[:5]]
		creux = [M @ Vector((0, y, s * .0045)) for s in (-1, 1) for y, x in pointe[:5]]
		for cote in (0, 1):
			for s in (0, 1):
				for i in range(4):
					q = [V[s * 5 + i], V[s * 5 + i + 1], creux[cote * 5 + i + 1], creux[cote * 5 + i]]
					if s != cote:
						q = q[::-1]
					p.poser("acier" if i < 2 else "fer", q, [[0, 1, 2, 3]], [[(v.x * 4, v.y * 4) for v in q]])
	p.tube("fer", [Vector((0, -.306, 0)), Vector((0, -.262, 0))], [.012, .0115], 8, .2)
	unie("plume_grise", (112, 104, 94), .95)
	unie("plume_noire", (44, 40, 38), .95)
	for k in range(3):
		d = Vector((math.cos(k * TAU / 3), 0, math.sin(k * TAU / 3)))
		cote = Vector((-d.z, 0, d.x))
		def f(u, v, d=d, cote=cote, k=k):
			haut = .024 * min(1, v / .28) ** .8 * (1 - max(0, v - .86) / .14 * .55)
			dent = .004 * noise.noise(Vector((v * 22, k, 1))) * u
			return d * (.008 + haut * u + dent) + Vector((0, .165 + v * .185 - .022 * u * (1 - v), 0)) + cote * .004 * math.sin(v * 3) * u
		for envers in (False, True):
			p.surface("plume_noire" if k == 0 else "plume_grise", f, 2, 9, .1, envers=envers, ton=tirer(.8, 1.1))
	for y in (.156, .345):
		p.tube("paille", cercle(.0105, y, 9) + cercle(.0105, y + .006, 9), .0022, 4, ton=.7)
	p.deformer(range(len(p.sommets)), lambda v: Vector((-v.x, -v.y, v.z)))
	return finir(p, ombre=.5)


def gantelets():
	"""Une paire de gants de cuir, le dos et la manchette couverts d'acier, posés au sol."""
	p = Piece("gantelets")
	for s in (-1, 1):
		pose = Matrix.Translation((s * .115, .062, 0)) @ Matrix.Rotation(s * .22, 4, "Y") @ Matrix.Rotation(s * -.10, 4, "Z")
		manchon(p, pose @ Matrix.Translation((0, 0, -.12)), .17, .084, .058, "acier", "fer", 0, 1, .9)
		p.repere = pose
		q = p.tube("cuir", [Vector((0, y, z)) for z, y in ((-.06, 0), (-.02, 0), (.03, -.002), (.075, -.006), (.095, -.010))], [.048, .050, .056, .054, .044], 14, .22, plat=.62)
		p.bosseler(q, .004, .04)
		for i in range(4):  # les doigts, à demi fermés
			x = (i - 1.5) * .0265
			long = (.072, .084, .080, .062)[i if s > 0 else 3 - i]
			o = Vector((x, -.004, .085))
			pts = [o, o + Vector((x * .10, .006, long * .42)), o + Vector((x * .16, -.004, long * .78)), o + Vector((x * .18, -.026, long))]
			S = doux([(*a, r) for a, r in zip(pts, (.0165, .0158, .0148, .0105))], 3)
			q = p.tube("cuir", [Vector(k[:3]) for k in S], [k[3] for k in S], 8, .2)
			p.bosseler(q, .0018, .02)
			for a, b_, r in ((0, 1, .0185), (1, 2, .0172)):  # deux lames par doigt
				A, B = pts[a].lerp(pts[b_], .12), pts[a].lerp(pts[b_], .92)
				def lame(u, v, A=A, B=B, r=r):
					g = math.pi / 2 + (u - .5) * 2.5
					o_ = A.lerp(B, v)
					return o_ + Vector((r * math.cos(g), r * math.sin(g) + .003 * (1 - v), 0))
				p.surface("acier", lame, 6, 2, .2, envers=True)
		o = Vector((-s * .040, -.004, .0))
		S = doux([(*a, r) for a, r in ((o, .020), (o + Vector((-s * .030, .002, .030)), .0185), (o + Vector((-s * .040, -.004, .062)), .0165), (o + Vector((-s * .036, -.012, .084)), .010))], 3)
		p.tube("cuir", [Vector(k[:3]) for k in S], [k[3] for k in S], 8, .2)
		for k in range(4):  # le dos de la main
			z = -.012 + k * .026
			def dos(u, v, z=z, k=k):
				g = math.pi / 2 + (u - .5) * 2.3
				r = .058 + .002 * k
				return Vector((r * math.cos(g), .040 * math.sin(g) + .004 * (1 - v) + .001 * k, z + v * .036))
			p.surface("acier", dos, 12, 3, .22, envers=True)
			p.tube("fer", [dos(i / 12, 1) for i in range(13)], .0022, 4)
			for u in (.12, .88):
				q_ = dos(u, .5)
				p.rivet("fer", q_, (q_.x, q_.y, 0), .0052)
		p.repere = Matrix.Identity(4)
	return au_sol(p)


def bottes():
	"""De hautes bottes de marche, sanglées, un revers de laine ; l'une a glissé contre l'autre."""
	p = Piece("bottes")
	unie("noir", (12, 9, 8), 1.)
	for s in (-1, 1):
		p.repere = Matrix.Translation((s * .098, 0, s * .02)) @ Matrix.Rotation(s * .20, 4, "Y") @ Matrix.Rotation(-.09 if s > 0 else .02, 4, "Z")
		chemin = [(0, .43, -.040, .074), (0, .36, -.042, .073), (0, .26, -.050, .066), (0, .17, -.052, .054), (0, .115, -.040, .057), (0, .080, .000, .060), (0, .064, .060, .054), (0, .055, .115, .052), (0, .047, .160, .044), (0, .043, .192, .028), (0, .042, .205, .010)]
		S = doux(chemin, 3)
		q = p.tube("cuir", [Vector(k[:3]) for k in S], [k[3] for k in S], 18, .24, bouts=False)
		p.caillou("cuir", (0, .040, .200), .016, 0, sub=1)  # le bout du pied
		p.deformer(q, lambda v, M=p.repere: M @ plis_de_botte(M.inverted() @ v))
		for y, r in ((.425, .068), (.31, .062)):
			p.poser("noir", [Vector((k.x, y, k.z - .040)) for k in cercle(r, 0, 16)], [list(range(16))[::-1]], [[(0, 0)] * 16])
		def revers(u, v):
			a = -u * TAU
			r = .079 + .006 * math.sin(v * math.pi) + .005 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, v * 2)))
			return Vector((r * math.cos(a), .350 + v * .088 + .006 * math.sin(a * 3), -.041 + r * math.sin(a)))
		q = p.surface("laine_brune", revers, 24, 4, .12, True)
		p.tube("laine_brune", [revers(i / 24, 1) - Vector((0, .002, 0)) for i in range(24)], .008, 6, .12, True)
		for z0, z1, l0, l1, h, y in ((-.100, -.022, .050, .046, .038, .019), (-.030, .212, .046, .020, .016, .026)):  # le talon, la semelle
			def bord(a, k):
				z = z0 + (z1 - z0) * (.5 - .5 * math.cos(a))
				t = (z - z0) / (z1 - z0)
				large = (.047 + .012 * math.sin(min(1, max(0, t)) * 2.6)) * abs(math.sin(a)) ** .45
				return Vector((math.copysign(large, math.sin(a)), y + (k - .5) * h, z))
			n = 24
			V = [bord(i * TAU / n + .01, k) for k in (0, 1) for i in range(n)]
			F = [[i, (i + 1) % n, n + (i + 1) % n, n + i][::-1] for i in range(n)] + [list(range(n)), list(range(n, 2 * n))[::-1]]
			p.poser("cuir_noir", V, F, [[((V[i].x + V[i].y) / .2, V[i].z / .2) for i in f] for f in F], .8)
		for y, r in ((.155, .059), (.215, .064), (.275, .070)):  # trois sangles
			c = [Vector((r * math.cos(a), y + .006 * math.sin(a), -.051 + r * math.sin(a))) for a in (i * TAU / 20 for i in range(20))]
			p.ruban("cuir_noir", c, [v - Vector((0, v.y, -.051)) for v in c], .024, .006, .2, True)
			d = Vector((s * .85, 0, .53)).normalized()
			boucle(p, Vector((0, y, -.051)) + d * (r + .006), d, (-d.z, 0, d.x), .032)
	p.repere = Matrix.Identity(4)
	return au_sol(p)


def plis_de_botte(v):
	"""La cheville et le cou-de-pied se marquent, l'avant du pied s'élargit."""
	plis = math.exp(-((v.y - .15) / .05) ** 2)
	large = 1 + .16 * math.exp(-((v.z - .11) / .05) ** 2) * (1 if v.y < .13 else 0)
	return Vector((v.x * large, max(v.y, .022), v.z)) + noise.noise_vector(v * 14.) * .006 + Vector((v.x, 0, v.z + .05)) * (.055 * plis * math.sin(v.y * 190.))


def pierre():
	"""Un bloc éclaté et deux morceaux : ce que rend un rocher sous la pioche."""
	p = Piece("pierre")
	for o, r, e in (((0, .10, 0), .15, (1.15, .78, .95)), ((.17, .045, .09), .068, (1, .75, 1.2)), ((-.13, .035, .12), .05, (1.2, .8, .9))):
		p.caillou("pierre_grise", o, r, .20, .7, 4 if r > .1 else 3, .35, tirer(.9, 1.08), 9, e)
	return au_sol(p, angle=38.)


OUTILS = [hache_bucheron, pioche, fleche, gantelets, bottes, pierre]
