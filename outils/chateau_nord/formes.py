"""formes.py : les briques de la Forteresse du Nord (voir forteresse.py).

Repère de Godot : x, y vers le haut, z ; mesures en mètres. Une « Piece » reçoit des
faces, puis lier() en fait un maillage Blender : ombre des creux, mousse et coulures
sont peintes une fois pour toutes dans les couleurs de points.
"""
import math
import os
import random

import bpy  # avant bmesh et mathutils : il les apporte
import bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

R = random.Random(7)
Q = R.uniform
# Rapports à la couleur moyenne de la pierre (images déjà teintées, voir matieres.py).
MOUSSE = Vector((0.47, 0.46, 0.27))  # le lichen ocre de la lande
NOIRS = {"noir": (0.02, 0.02, 0.025), "fer": (0.20, 0.19, 0.19),
	"herbe": (0.34, 0.42, 0.18), "plume": (0.80, 0.78, 0.74), "corde": (0.75, 0.62, 0.42), "drap": (0.50, 0.44, 0.36),
	"rouge": (0.17, 0.008, 0.01), "bleu": (0.012, 0.035, 0.16), "vert": (0.015, 0.075, 0.025), "ambre": (0.21, 0.08, 0.01),
	"terre": (0.24, 0.14, 0.09), "cire": (0.46, 0.40, 0.28)}
# Une couleur suffit : elle passe par l'image d'une matière déjà là.
PORTE_PAR = {"noir": "pierre", "fer": "bois", "herbe": "toile", "plume": "toile", "corde": "toile", "drap": "toile",
	"rouge": "verre", "bleu": "verre", "vert": "verre", "ambre": "verre", "terre": "verre", "cire": "verre"}
ORDRE = ["pierre", "moellon", "dalle", "bois", "ardoise", "sable", "braise", "toile", "paille", "cuir", "acier", "verre"]
SANS_LICHEN = ("bois", "sable", "braise", "toile", "paille", "cuir", "acier", "verre")
PLUS_CLAIR = 1.12


def tourne_y(angle):
	return Matrix.Rotation(angle, 4, "Y")


def place(x, y, z, angle=0.0):
	return Matrix.Translation((x, y, z)) @ tourne_y(angle)


class Piece:
	def __init__(self, nom):
		self.nom = nom
		self.points, self.faces, self.uv, self.matieres, self.tons, self.mousses = [], [], [], [], [], []
		self.chocs = []  # collisions : voir choc() et choc_plein()
		self.torches = []  # (place, angle autour de y) : forteresse.py y pose scenes/chateau_nord/torche.tscn
		self.meurtrieres = []  # (place au sol, au bord de l'ébrasement ; vers le dehors) : forteresse.py en fait des Marker3D

	def face(self, pts, uvs, matiere, ton=1.0, mousse=0.0):
		debut = len(self.points)
		self.points += [Vector(p) for p in pts]
		self.faces.append(tuple(range(debut, debut + len(pts))))
		self.uv.append(uvs)
		self.matieres.append(matiere)
		self.tons.append(ton)
		self.mousses.append(mousse)

	def grille(self, p, uv, ni, nj, matiere, ton=1.0, mousse=0.0):
		P = [[Vector(p(i, j)) for j in range(nj + 1)] for i in range(ni + 1)]
		for i in range(ni):
			for j in range(nj):
				self.face([P[i][j], P[i + 1][j], P[i + 1][j + 1], P[i][j + 1]],
					[uv(i, j), uv(i + 1, j), uv(i + 1, j + 1), uv(i, j + 1)], matiere, ton, mousse)

	def choc(self, nom, milieu, taille, angle=0.0):
		"""Une boîte de collision. L'angle est en radians, autour de y."""
		self.chocs.append({"nom": nom, "milieu": Vector(milieu), "taille": tuple(taille), "angle": angle})

	def choc_plein(self, nom, points):
		"""Une collision convexe : toit, rampe."""
		self.chocs.append({"nom": nom, "points": [Vector(p) for p in points]})

	def greffer(self, autre, ou):
		"""Ajoute une autre pièce, placée par la matrice « ou » (sans la retourner)."""
		for k, f in enumerate(autre.faces):
			self.face([ou @ autre.points[i] for i in f], autre.uv[k], autre.matieres[k], autre.tons[k], autre.mousses[k])
		angle = math.atan2(ou[0][2], ou[0][0])
		for c in autre.chocs:
			if "points" in c:
				self.choc_plein(c["nom"], [ou @ p for p in c["points"]])
			else:
				self.choc(c["nom"], ou @ c["milieu"], c["taille"], c["angle"] + angle)
		for lieu, cap in autre.torches:
			self.torches.append((ou @ Vector(lieu), cap + angle))
		for lieu, vers in autre.meurtrieres:
			self.meurtrieres.append((ou @ Vector(lieu), ou.to_3x3() @ Vector(vers)))

	def evider(self, plans):
		"""Retire ce qui est dans un volume convexe : liste de (normale vers dehors, distance)."""
		faces = list(zip(self.faces, self.uv, self.matieres, self.tons, self.mousses))
		points = self.points
		self.points, self.faces, self.uv, self.matieres, self.tons, self.mousses = [], [], [], [], [], []
		for f, uvs, matiere, ton, mousse in faces:
			reste = [(points[i], Vector(uvs[k])) for k, i in enumerate(f)]
			entiere = reste
			dehors = []
			for normale, distance in plans:
				if not reste:
					break
				devant, derriere = couper(reste, normale, distance)
				if devant:
					dehors.append(devant)
				reste = derriere
			for morceau in dehors if reste else [entiere]:
				self.face([p for p, _ in morceau], [tuple(u) for _, u in morceau], matiere, ton, mousse)


def couper(polygone, normale, distance):
	devant, derriere = [], []
	ecarts = [normale.dot(p) - distance for p, _ in polygone]
	if min(ecarts) > -1e-5:
		return polygone, []
	if max(ecarts) < 1e-5:
		return [], polygone
	for i, (p, u) in enumerate(polygone):
		q, v = polygone[(i + 1) % len(polygone)]
		a, b = ecarts[i], ecarts[(i + 1) % len(polygone)]
		if a >= 0:
			devant.append((p, u))
		if a <= 0:
			derriere.append((p, u))
		if a * b < 0:
			t = a / (a - b)
			m = (p.lerp(q, t), u.lerp(v, t))
			devant.append(m)
			derriere.append(m)
	return devant if len(devant) > 2 else [], derriere if len(derriere) > 2 else []


def volume_boite(x0, y0, z0, x1, y1, z1):
	return [(Vector((1, 0, 0)), x1), (Vector((-1, 0, 0)), -x0), (Vector((0, 1, 0)), y1), (Vector((0, -1, 0)), -y0),
		(Vector((0, 0, 1)), z1), (Vector((0, 0, -1)), -z0)]


def volume_debout(contour, y0, y1):
	"""Un contour convexe vu de dessus, (x, z), tiré de y0 à y1."""
	plans = [(Vector((0, 1, 0)), y1), (Vector((0, -1, 0)), -y0)]
	milieu = Vector((sum(p[0] for p in contour), 0, sum(p[1] for p in contour))) / len(contour)
	for i, a in enumerate(contour):
		b = contour[(i + 1) % len(contour)]
		n = Vector((b[1] - a[1], 0, a[0] - b[0])).normalized()
		p = Vector((a[0], 0, a[1]))
		if n.dot(p - milieu) < 0:
			n = -n
		plans.append((n, n.dot(p)))
	return plans


def bosse(p, force, taille=1.7, graine=0.0):
	q = Vector((p[0] / taille + graine, p[1] / taille, p[2] / taille))
	return Vector((noise.noise(q), noise.noise(q + Vector((31.7, 0, 0))) * 0.6, noise.noise(q + Vector((0, 57.1, 0))))) * force


def boite(P, c, t, m, sub=(1, 1, 1), bruit=0.0, fruit=0.0, tourne=0.0, faces="xXyYzZ", ton=1.0, mousse=0.0,
		desordre=0.0, M=None, graine=None, uvd=None, taille=1.7, calme=None, debout=None):
	"""c : milieu du dessous. fruit : ce que le haut perd de chaque côté. desordre : coins déplacés.
	debout : le fil du bois monte (dans l'image, les planches sont couchées). Sinon, il suit le plus long.
	calme(point) : de 0 à 1, la force des bosses à cet endroit."""
	X, Y, Z = t
	g = Q(0, 50) if graine is None else graine
	B = place(*c, tourne) if M is None else M
	du, dv = (Q(0, 3), Q(0, 3)) if uvd is None else uvd
	coins = {}
	if desordre:
		coins = {(a, b, d): Vector([Q(-desordre, desordre) for _ in range(3)]) for a in (0, 1) for b in (0, 1) for d in (0, 1)}

	def pt(x, y, z):  # de 0 à 1 dans la boîte
		q = Vector(((x - .5) * (X - 2 * fruit * y), y * Y, (z - .5) * (Z - 2 * fruit * y)))
		for (a, b, d), ecart in coins.items():
			q += ecart * ((x if a else 1 - x) * (y if b else 1 - y) * (z if d else 1 - z))
		q = B @ q
		return q + bosse(q, bruit, taille, g) * (calme(q) if calme else 1) if bruit else q

	nx, ny, nz = sub
	if debout is None:
		debout = m == "bois" and Y > 1.5 * max(X, Z)
	uv = lambda a, b: (lambda i, j: (a(i) + du, b(j) + dv))
	cote = (lambda a, b: (lambda i, j: (b(j) + dv, -a(i) - du))) if debout else uv
	x_, y_, z_ = (lambda i: i / nx * X), (lambda j: j / ny * Y), (lambda i: i / nz * Z)
	k = dict(ton=ton, mousse=mousse)
	if "Z" in faces: P.grille(lambda i, j: pt(i / nx, j / ny, 1), cote(x_, y_), nx, ny, m, **k)
	if "z" in faces: P.grille(lambda i, j: pt(1 - i / nx, j / ny, 0), cote(x_, y_), nx, ny, m, **k)
	if "X" in faces: P.grille(lambda i, j: pt(1, j / ny, 1 - i / nz), cote(z_, y_), nz, ny, m, **k)
	if "x" in faces: P.grille(lambda i, j: pt(0, j / ny, i / nz), cote(z_, y_), nz, ny, m, **k)
	if "Y" in faces: P.grille(lambda i, j: pt(i / nx, 1, 1 - j / nz), uv(x_, z_), nx, nz, m, **k)
	if "y" in faces: P.grille(lambda i, j: pt(i / nx, 0, j / nz), uv(x_, z_), nx, nz, m, **k)


def poutre(P, a, b, ep, m="bois", ton=1.0, ep2=None, faces="xXyYzZ"):
	"""Une poutre équarrie de a à b, le fil du bois dans sa longueur."""
	a, d = Vector(a), Vector(b) - Vector(a)
	M = Matrix.Translation(a) @ Vector((0, 1, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4()
	boite(P, (0, 0, 0), (ep, d.length, ep2 or ep), m, desordre=ep * 0.06, ton=ton * Q(.8, 1.05), M=M, faces=faces, debout=True)


def tube(P, c, r0, r1, h, m, n=16, k=4, bruit=0.0, ton=1.0, mousse=0.0, taille=1.7, dehors=True, bord_net=False):
	"""bord_net : pas de bosse sur le bord du haut, pour ce qui se pose dessus."""
	g = Q(0, 50)
	c = Vector(c)

	def pt(i, j):
		a = 2 * math.pi * (i % n) / n
		r = r0 + (r1 - r0) * j / k
		q = c + Vector((math.sin(a) * r, h * j / k, math.cos(a) * r))
		return q + bosse(q, bruit, taille, g) if bruit and not (bord_net and j == k) else q

	tour = 2 * math.pi * max(r0, r1)
	for i in range(n):
		for j in range(k):
			pts = [pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)]
			uv = [(tour * a / n, h * b / k) for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
			if m == "bois":  # le fil du bois monte
				uv = [(b, -a) for a, b in uv]
			P.face(pts if dehors else pts[::-1], uv if dehors else uv[::-1], m, ton, mousse)


def tourner(P, c, profil, m, n=14, ton=1.0, plat=1.0, M=None):
	"""Une forme ronde, comme au tour : profil = (rayon, hauteur) de bas en haut. plat : ce qui reste en profondeur."""
	B = Matrix.Translation(Vector(c)) if M is None else M
	pt = lambda i, j: B @ Vector((math.sin(2 * math.pi * (i % n) / n) * profil[j][0], profil[j][1], math.cos(2 * math.pi * (i % n) / n) * profil[j][0] * plat))
	long = [0.0]
	for a, b in zip(profil, profil[1:]):
		long.append(long[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
	tour = 2 * math.pi * max(r for r, _ in profil)
	for i in range(n):
		for j in range(len(profil) - 1):
			coins = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
			P.face([pt(*b) for b in coins], [(tour * a / n, long[b]) for a, b in coins], m, ton)


def toit(P, c, demi, h, n=4, k=5, releve=0.35, bruit=0.05, mousse=0.12):
	"""Toit d'ardoise pointu, bas des pentes relevé. n = 4 : carré ; plus : rond."""
	c = Vector(c)
	g = Q(0, 50)
	f = math.sqrt(2) if n == 4 else 1.0
	coin = lambda i: Vector((math.sin(a := 2 * math.pi * (i + (.5 if n == 4 else 0)) / n) * f * demi, 0, math.cos(a) * f * demi))
	rayon = lambda t: max((1 - t) + releve * (1 - t) ** 3 * 0.35, .02)
	parts = 2 if n == 4 else 1
	pente = math.hypot(h, demi)
	for i in range(n):
		A, B = coin(i), coin(i + 1)
		large = (B - A).length

		def pt(u, j):
			q = c + A.lerp(B, u) * rayon(j / k) + Vector((0, j / k * h, 0))
			return q + bosse(q, bruit, 1.1, g) if j < k else q

		uv = lambda u, j: ((u - .5) * large * rayon(j / k) + i * 1.37, pente * j / k)
		for j in range(k):
			for u in range(parts):
				bords = ((u / parts, j), ((u + 1) / parts, j), ((u + 1) / parts, j + 1), (u / parts, j + 1))
				P.face([pt(*b) for b in bords], [uv(*b) for b in bords], "ardoise", 1.0, mousse)
		dessous = 1 + releve * .35
		P.face([c, c + B * dessous, c + A * dessous], [(0, 0), (2, 0), (2, 2)], "bois", .35)
	P.choc_plein("CollisionToit", [c + coin(i) for i in range(n)] + [c + Vector((0, h, 0))])


def bati(P, c, X, Z, h, debord, axe="x", n=6, k=4, bruit=.06, creux=.25, mousse=.15, pignon="bois"):
	"""Toit à deux pans, faîte selon l'axe, un peu affaissé (creux, m) ; pignon : la matière du triangle, planches ou pierre."""
	B = place(*c, 0.0 if axe == "x" else math.pi / 2)
	g = Q(0, 50)
	L, D = X / 2 + debord, Z / 2 + debord
	pente = math.hypot(D, h)
	bas = Vector((0, -.14, 0))
	for s in (1, -1):
		def pt(i, j):
			t = j / k
			x = -L + 2 * L * i / n
			y = h * t - debord * h / (Z / 2) * (1 - t) * .6 - creux * (1 - (x / L) ** 2) * t + .18 * (1 - t) ** 2
			q = B @ Vector((x * s, y, s * D * (1 - t)))
			return q + bosse(q, bruit, 1.3, g)

		P.grille(pt, lambda i, j: (-L + 2 * L * i / n, pente * j / k), n, k, "ardoise", 1.0, mousse)
		P.grille(lambda i, j: pt(n - i, j) + bas, lambda i, j: (pente * j / k, 2 * L * i / n), n, k, "bois", .4)
		for e in (0, 1):
			for j in range(k):
				a, b = pt(n * e, j), pt(n * e, j + 1)
				P.face([a, a + bas, b + bas, b] if e else [a + bas, a, b, b + bas], [(0, 0), (0, .14), (1, .14), (1, 0)], "bois", .8)
		for i in range(n):
			a, b = pt(i, 0), pt(i + 1, 0)
			P.face([a + bas, b + bas, b, a], [(0, 0), (1, 0), (1, .14), (0, .14)], "ardoise")
		P.face([B @ Vector((s * X / 2, 0, Z / 2 * s)), B @ Vector((s * X / 2, 0, -Z / 2 * s)), B @ Vector((s * X / 2, h - creux * .3, 0))],
			[(0, 0), (0, Z), (h, Z / 2)] if pignon == "bois" else [(0, 0), (Z, 0), (Z / 2, h)], pignon, .85 if pignon == "bois" else 1.0)
	P.choc_plein("CollisionToit", [B @ Vector((x, 0, z)) for x in (-L, L) for z in (-D, D)] + [B @ Vector((x, h, 0)) for x in (-L, L)])


def chaines(P, c, ax, az, sens, y0, y1, H=.46, l1=.95, l2=.5, sail=.07, fruit=None):
	"""Pierres d'angle, longues et courtes en alternance. sens : (±1, ±1), vers le dedans."""
	y, i = y0, 0
	while y < y1 - .2:
		h = min(H * Q(.85, 1.15), y1 - y)
		lx, lz = (l1, l2) if i % 2 else (l2, l1)
		lx, lz = lx * Q(.85, 1.1), lz * Q(.85, 1.1)
		d = fruit(y) if fruit else 0
		boite(P, (c[0] + ax + sens[0] * (lx / 2 - sail + d), c[1] + y + .012, c[2] + az + sens[1] * (lz / 2 - sail + d)), (lx, h - .03, lz),
			"pierre", desordre=.035, ton=Q(.78, 1.08), faces=("X" if sens[0] < 0 else "x") + ("Z" if sens[1] < 0 else "z") + ("" if i % 3 else "Yy"))
		y += h
		i += 1


def merlons(P, x0, x1, z, y, ep, larg=1.15, vide=.75, haut=1.25, axe="x", chocs=False):
	n = max(1, round((x1 - x0 + vide) / (larg + vide)))
	pas = (x1 - x0 + vide) / n
	for i in range(n):
		w, h = pas - vide, haut * Q(.86, 1.06)
		a = x0 + i * pas + w / 2 + Q(-.05, .05)
		c = (a, y, z) if axe == "x" else (z, y, a)
		t = (w, h, ep) if axe == "x" else (ep, h, w)
		ecrete = R.random() < .10  # un merlon écrêté
		if chocs:
			hc = (h * .55 if ecrete else h + .18) if chocs == "ajustes" else h  # ajustés : le chapeau compte
			P.choc("CollisionCreneau" if chocs == "ajustes" else "CollisionMerlon", (c[0], y + hc / 2, c[2]), (t[0], hc, t[2]))
		if ecrete:
			boite(P, c, (t[0], h * .55, t[2]), "pierre", sub=(2, 1, 1), desordre=.12, ton=Q(.85, 1), faces="xXYzZ")
			continue
		boite(P, c, t, "pierre", sub=(2, 2, 1) if axe == "x" else (1, 2, 2), desordre=.03, bruit=.05, taille=.6, ton=Q(.88, 1.05), faces="xXzZ")
		boite(P, (c[0], y + h - .02, c[2]), (t[0] + .14, .2, t[2] + .14), "pierre", desordre=.03, ton=Q(.8, 1.0), fruit=.05, mousse=.45)


def _adoucir(a, b, x):
	t = max(0.0, min(1.0, (x - a) / (b - a)))
	return t * t * (3 - 2 * t)


def _couleur(ombre, mousse, coulure, p):
	tache = max(0.0, min(1.0, .5 + .9 * noise.noise(Vector(p) / 5.0 + Vector((3.1, 0, 0))) + .35 * noise.noise(Vector(p) / 1.6)))
	gris = (.45 + .55 * ombre) * (.72 + .40 * tache) * (1 - .45 * coulure * (.4 + .6 * tache))
	m = .8 * _adoucir(.45, .95, mousse * (.55 + tache) + .3 * noise.noise(Vector(p) / .7 + Vector((0, 9.3, 0))))
	return Vector((gris, gris, gris)).lerp(MOUSSE * (.55 + .45 * ombre), m) / PLUS_CLAIR


def lier(P, rayons=20, portee=2.2, coulures=(), angle=38, y_sol=0.0, humide=1.0):
	"""Le maillage Blender : points soudés, arêtes nettes, couleurs de points. Humide : la part de mousse."""
	index, sommets, faces, origine = {}, [], [], []
	for numero, f in enumerate(P.faces):
		soude, coins = [], []
		for k, i in enumerate(f):
			cle = tuple(round(a, 3) for a in P.points[i])
			if cle not in index:
				index[cle] = len(sommets)
				sommets.append(P.points[i])
			if index[cle] not in soude:
				soude.append(index[cle])
				coins.append(k)
		if len(soude) > 2:
			faces.append(soude)
			origine.append((numero, coins))
	arbre = BVHTree.FromPolygons([tuple(v) for v in sommets], faces)
	maille = bpy.data.meshes.new(P.nom)
	maille.from_pydata([(v.x, -v.z, v.y) for v in sommets], [], faces)
	noms = []
	for m in P.matieres:
		vraie = PORTE_PAR.get(m, m)
		if vraie not in noms:
			noms.append(vraie)
	noms.sort(key=ORDRE.index)  # la pierre d'abord : mur_cassable.gd la reprend
	for m in noms:
		maille.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
	uv = maille.uv_layers.new(name="UVMap")
	couleurs = maille.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
	directions = []
	for i in range(rayons):
		y = 1 - (i + .5) / rayons
		r = math.sqrt(1 - y * y)
		directions.append(Vector((math.cos(i * 2.399963) * r, y, math.sin(i * 2.399963) * r)))
	deja = {}

	def ombre(p, n):
		cle = tuple(round(a, 2) for a in p) + tuple(round(a, 1) for a in n)
		if cle not in deja:
			q = Vector((0, 1, 0)).rotation_difference(n)
			cache = 0
			for d in directions:
				w = q @ d
				depart = p + n * .05
				touche = arbre.ray_cast(depart, w, portee)
				if touche[0] is not None:
					cache += 1 - touche[3] / portee * .75
				elif w.y < 0 and (depart.y - y_sol) / -w.y < portee:
					cache += (1 - max(0, depart.y - y_sol) / -w.y / portee) * .8
			deja[cle] = max(0.0, 1 - cache / rayons)
		return deja[cle]

	for face in maille.polygons:
		numero, coins = origine[face.index]
		matiere = P.matieres[numero]
		face.material_index = noms.index(PORTE_PAR.get(matiere, matiere))
		face.use_smooth = True
		pts = [sommets[a] for a in faces[face.index]]
		n = sum((a.cross(b) for a, b in zip(pts, pts[1:] + pts[:1])), Vector((0, 0, 0)))
		n = n.normalized() if n.length > 1e-9 else Vector((0, 1, 0))
		for k, boucle in enumerate(face.loop_indices):
			uv.data[boucle].uv = P.uv[numero][coins[k]]
			if matiere in NOIRS:
				couleurs.data[boucle].color = (*NOIRS[matiere], 1)
				continue
			p = pts[k]
			coulure = max([0.0] + [1 - (y - p.y) / h for y, h in coulures if p.y < y + .02 and abs(n.y) < .5])
			mousse = P.mousses[numero] + max(0, n.y - .55) * .55 + max(0, 1 - (p.y - y_sol) / 1.7) * .62
			c = _couleur(ombre(p, n) ** 1.3 * P.tons[numero], 0.0 if matiere in SANS_LICHEN else min(1, mousse * humide), max(0, coulure), p)
			if matiere == "toile":  # poussière et pluie : des taches de la largeur d'une main
				c *= max(.45, .84 + .55 * noise.noise(Vector((p.x / .5, p.y / .8, p.z / .5))) + .3 * noise.noise(p / .17))
			couleurs.data[boucle].color = (*[max(0, min(1, a)) for a in c], 1)
	maille.set_sharp_from_angle(angle=math.radians(angle))
	maille.validate()
	b = bmesh.new()
	b.from_mesh(maille)
	bmesh.ops.triangulate(b, faces=b.faces[:])
	b.to_mesh(maille)
	b.free()
	print(f"{P.nom} : {len(maille.polygons)} triangles, {noms}, {len(P.chocs)} collisions", flush=True)
	return maille


def vider():
	bpy.ops.wm.read_factory_settings(use_empty=True)


def carreaux(maille, cote):
	"""Le maillage en carreaux de cote mètres, une pierre toujours entière : chaque carreau ne reçoit que les lumières
	proches, et Godot saute ceux qu'on ne voit pas."""
	b = bmesh.new()
	b.from_mesh(maille)
	b.faces.ensure_lookup_table()
	place, vues = {}, set()
	for f in b.faces:
		if f.index in vues:
			continue
		pierre, file = [], [f]
		vues.add(f.index)
		while file:
			g = file.pop()
			pierre.append(g.index)
			for v in g.verts:
				for h in v.link_faces:
					if h.index not in vues:
						vues.add(h.index)
						file.append(h)
		c = f.verts[0].co
		for i in pierre:
			place[i] = (math.floor(c.x / cote), math.floor(-c.y / cote))
	b.free()
	morceaux = []
	for k, case in enumerate(sorted(set(place.values()))):
		m = maille.copy()
		m.name = f"{maille.name}_{k + 1}"
		b = bmesh.new()
		b.from_mesh(m)
		b.faces.ensure_lookup_table()
		bmesh.ops.delete(b, geom=[f for f in b.faces if place[f.index] != case], context="FACES")
		b.to_mesh(m)
		b.free()
		morceaux.append(m)
	return morceaux


def sortir(maille, dossier, morceaux=None):
	"""Un fichier par pièce : dossier/<nom>.glb. Godot calcule les tangentes lui-même."""
	bpy.ops.object.select_all(action="DESELECT")
	for m in morceaux or [maille]:
		objet = bpy.data.objects.new(m.name, m)
		bpy.context.scene.collection.objects.link(objet)
		objet.select_set(True)
	fichier = os.path.join(dossier, maille.name + ".glb")
	bpy.ops.export_scene.gltf(filepath=fichier, export_format="GLB", export_yup=True, use_selection=True,
		export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=True)
	return os.path.getsize(fichier) // 1024
