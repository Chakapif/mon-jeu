"""forge.py : de quoi fabriquer un objet du jeu dans Blender (bpy), pièce par pièce.

Tout se donne dans le repère de Godot : x à droite, y en haut, z vers soi, en mètres.
Une Piece reçoit des formes (tourner, tube, ruban, plaque, boite, surface…), chacune dans une
matière. A la fin, `finir` pose les ombres des creux dans la couleur des sommets et écrit le .glb.
Les matières partent des photos de Poly Haven (CC0) ramenées à la couleur voulue.
"""
import math
import os
import random
import tempfile

import bpy  # avant bmesh : c'est lui qui l'apporte
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree
from PIL import Image

MATIERES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../banque/polyhaven/objets/matieres")
R = random.Random()

# nom : (photo, couleur moyenne voulue en sRVB, part de la teinte d'origine, métal, rugosité moyenne, relief, contraste)
RECETTES = {
	"cuir": ("brown_leather", (74, 50, 36), .35, 0, .62, 1, 1.2),
	"cuir_noir": ("fabric_leather_02", (60, 50, 46), .2, 0, .58, 1, 1.2),
	"cuir_use": ("fabric_leather_02", (88, 66, 46), .4, 0, .66, 1.1, 1.15),
	"cuir_bleu": ("brown_leather", (42, 48, 62), .15, 0, .6, 1, 1.2),
	"cuir_rouge": ("fabric_leather_02", (70, 32, 27), .4, 0, .6, 1, 1.2),
	"toile": ("hessian_380", (122, 106, 82), .5, 0, .95, 1.4, 1.5),
	"toile_sale": ("hessian_230", (108, 92, 68), .5, 0, .97, 1.5, 1.2),
	"toile_suie": ("hessian_230", (60, 55, 50), .3, 0, .97, 1.6, 1.5),
	"laine_brune": ("hessian_380", (74, 60, 47), .2, 0, .96, 1.6, 1.7),
	"laine_verte": ("poly_wool_herringbone", (56, 62, 46), .1, 0, .96, 1.6, 1.9),
	"laine_nuit": ("poly_wool_herringbone", (44, 49, 61), .05, 0, .95, 1.6, 1.9),
	"laine_grise": ("hessian_380", (62, 58, 54), .1, 0, .96, 1.6, 1.7),
	"velours": ("caban", (70, 26, 28), .1, 0, .9, 1, 1.4),
	"bois": ("weathered_planks", (122, 98, 76), .5, 0, .82, 1.2, 1.1),
	"chene": ("old_planks_02", (150, 116, 82), .5, 0, .8, 1.2, 1.1),
	"bois_sombre": ("old_planks_02", (84, 64, 48), .5, 0, .78, 1.2, 1.1),
	"bois_brut": ("rough_wood", (100, 86, 68), .5, 0, .9, 1.2, 1.1),
	"bois_poli": ("fine_grained_wood", (104, 72, 48), .5, 0, .55, .8, 1.3),
	"ecorce": ("pine_bark", (86, 70, 58), .5, 0, .95, 1.5, 1.1),
	"paille": ("thatch_roof_angled", (168, 142, 88), .2, 0, .95, 1.4, 1.2),
	"parchemin": ("decrepit_wallpaper", (158, 136, 100), .5, 0, .9, .5, 1.0),
	"argile": ("clay_plaster", (108, 72, 54), .3, 0, .88, 1.0, 1.4),
	"fer": ("rust_coarse_01", (114, 110, 105), .12, 0.7, .56, 1.0, 1.5),
	"fer_noir": ("rust_coarse_01", (78, 76, 74), .15, 0.65, .58, 1.0, 1.5),
	"fer_rouille": ("rusty_metal_04", (108, 84, 68), .5, 0.4, .78, 1.2, .8),
	"acier": ("rust_coarse_01", (138, 137, 136), .08, 0.8, .40, .8, 1.5),
	"laiton": ("rust_coarse_01", (134, 102, 56), .25, 0.7, 0.5, .8, 1.8),
	"or": ("rust_coarse_01", (164, 122, 60), .25, 0.75, .42, .8, 1.8),
	"argent": ("rust_coarse_01", (160, 160, 162), .05, 0.75, .34, .7, 1.4),
	"pierre_grise": ("rust_coarse_01", (82, 80, 77), .06, 0, .95, 1.6, 1.0),
	"bronze": ("rust_coarse_01", (116, 84, 52), .3, 0.7, .5, .9, 1.4),
}
# Étoffes : (trame agrandie, part de saleté). Au vrai grain, une laine vue à deux mètres est lisse comme du plastique.
TRAMES = {"laine_brune": (2.6, .5), "laine_verte": (2.2, .5), "laine_nuit": (2.2, .5), "laine_grise": (2.6, .5), "toile_suie": (2., .55), "toile": (1.4, .35),
	"toile_sale": (1.4, .35)}
SALETE = .28  # les autres matières


def b(p):
	"""Du repère de Godot vers celui de Blender."""
	return Vector((p[0], -p[2], p[1]))


def _photo(nom, genre, cote):
	chemin = os.path.join(MATIERES, "%s_%s.jpg" % (nom, genre))
	return Image.open(chemin).resize((cote, cote), Image.LANCZOS) if os.path.exists(chemin) else None


def _image(nom, tableau, couleur=True):
	fichier = os.path.join(tempfile.gettempdir(), "forge_%d_%s.png" % (os.getpid(), nom))
	Image.fromarray(np.clip(tableau * 255, 0, 255).astype("u1")).save(fichier)
	image = bpy.data.images.load(fichier)
	image.name = nom
	image.pack()
	image.colorspace_settings.name = "sRGB" if couleur else "Non-Color"
	os.remove(fichier)
	return image


def matiere(nom, cote=512):
	"""La matière [nom] des RECETTES, faite une fois."""
	if nom in bpy.data.materials:
		return bpy.data.materials[nom]
	photo, voulu, garde, metal, rugueux, relief, contraste = RECETTES[nom]
	mat = bpy.data.materials.new(nom)
	mat.use_nodes = True
	arbre = mat.node_tree
	p = arbre.nodes["Principled BSDF"]
	voulu = np.array(voulu) / 255.
	p.inputs["Metallic"].default_value = metal
	p.inputs["Roughness"].default_value = rugueux
	p.inputs["Base Color"].default_value = (*(voulu ** 2.2), 1)
	coul = _photo(photo, "coul", cote)
	if coul is None:
		return mat
	c = np.asarray(coul.convert("RGB"), "f4") / 255
	lum = c.mean(2, keepdims=True)
	teinte = c / np.maximum(lum, .02)
	teinte = teinte / teinte.mean((0, 1))
	c = voulu * (lum / lum.mean()) ** contraste * (1 - garde + garde * teinte)
	c *= voulu.mean() / c.mean()
	rug = _photo(photo, "rug", cote)
	r = np.asarray(rug.convert("L"), "f4") / 255 if rug else np.full((cote, cote), rugueux, "f4")
	r = np.clip(rugueux + (r - r.mean()) * 1.2, .12, 1)
	orm = np.dstack([np.ones_like(r), r, np.full_like(r, metal)])
	rel = _photo(photo, "rel", cote)

	def noeud(image):
		n = arbre.nodes.new("ShaderNodeTexImage")
		n.image = image
		return n
	arbre.links.new(noeud(_image(nom + "_c", c)).outputs["Color"], p.inputs["Base Color"])
	separer = arbre.nodes.new("ShaderNodeSeparateColor")
	arbre.links.new(noeud(_image(nom + "_m", orm, False)).outputs["Color"], separer.inputs["Color"])
	arbre.links.new(separer.outputs["Green"], p.inputs["Roughness"])
	arbre.links.new(separer.outputs["Blue"], p.inputs["Metallic"])
	if rel is not None:
		carte = arbre.nodes.new("ShaderNodeNormalMap")
		carte.inputs["Strength"].default_value = relief
		arbre.links.new(noeud(_image(nom + "_n", np.asarray(rel.convert("RGB"), "f4") / 255, False)).outputs["Color"], carte.inputs["Color"])
		arbre.links.new(carte.outputs["Normal"], p.inputs["Normal"])
	return mat


def unie(nom, couleur, rugueux=.4, metal=0., lueur=0., alpha=1., teinte_lueur=None):
	"""Une matière sans photo : verre, liquide, pierre fine, braise. Couleur en sRVB (0 à 255)."""
	if nom in bpy.data.materials:
		return bpy.data.materials[nom]
	mat = bpy.data.materials.new(nom)
	mat.use_nodes = True
	p = mat.node_tree.nodes["Principled BSDF"]
	c = (np.array(couleur) / 255.) ** 2.2
	p.inputs["Base Color"].default_value = (*c, 1)
	p.inputs["Roughness"].default_value = rugueux
	p.inputs["Metallic"].default_value = metal
	p.inputs["Alpha"].default_value = alpha
	if alpha < 1:
		mat.surface_render_method = "BLENDED"
		mat.use_backface_culling = True
	if lueur:
		p.inputs["Emission Color"].default_value = (*((np.array(teinte_lueur or couleur) / 255.) ** 2.2), 1)
		p.inputs["Emission Strength"].default_value = lueur
	return mat


def remous(nom, sombre, clair, force=2., cote=512):
	"""Une lueur qui tourne au fond d'une ombre : des volutes [clair] sur du [sombre], jamais un aplat."""
	if nom in bpy.data.materials:
		return bpy.data.materials[nom]
	mat = unie(nom, sombre, 1.)
	fx, fy = np.meshgrid(np.fft.fftfreq(cote) * cote, np.fft.fftfreq(cote) * cote)
	f = np.maximum(np.hypot(fx, fy), 1)
	tirage = np.random.default_rng(7)
	def nuage(pente):
		n = np.fft.ifft2(np.fft.fft2(tirage.standard_normal((cote, cote))) / f ** pente).real
		return n / n.std()
	volutes = np.exp(-np.abs(nuage(1.9)) * 5.) * np.clip(.55 + nuage(1.7) * .45, 0, 1.3)
	brume = np.clip(.10 + nuage(1.8) * .07, 0, 1)
	k = np.clip(volutes + brume, 0, 1)[..., None]
	c = np.array(sombre) / 255. * (1 - k) + np.array(clair) / 255. * k
	n = mat.node_tree.nodes.new("ShaderNodeTexImage")
	n.image = _image(nom + "_c", c)
	p = mat.node_tree.nodes["Principled BSDF"]
	mat.node_tree.links.new(n.outputs["Color"], p.inputs["Emission Color"])
	p.inputs["Emission Strength"].default_value = force
	return mat


def tirer(a, b_):
	return R.uniform(a, b_)


class Piece:
	"""Des formes réunies en un seul maillage. `repere` se compose avec chaque forme posée."""

	def __init__(self, nom, cote=512, graine=None):
		self.nom, self.cote = nom, cote
		self.sommets, self.faces, self.uv, self.mats, self.tons = [], [], [], [], []
		self.noms = []
		self.nuances = {}  # sommet -> (r, v, b, a), à la place de son ombre
		self.repere = Matrix.Identity(4)
		R.seed(graine if graine is not None else nom)
		self.decalage = Vector((tirer(0, 50), tirer(0, 50), tirer(0, 50)))

	def poser(self, mat, V, F, UV, ton=1.):
		"""Ajoute des sommets V, des faces F (indices) et les UV de chaque coin."""
		if mat not in self.noms:
			self.noms.append(mat)
		i = self.noms.index(mat)
		n = len(self.sommets)
		trame = TRAMES.get(mat, (1.,))[0]
		self.sommets += [self.repere @ Vector(v) for v in V]
		for f, u in zip(F, UV):
			self.faces.append([n + k for k in f])
			self.uv.append([(c[0] / trame, c[1] / trame) for c in u])
			self.mats.append(i)
			self.tons.append(ton)
		return range(n, len(self.sommets))

	def deformer(self, quels, fonction):
		for i in quels:
			self.sommets[i] = Vector(fonction(self.sommets[i]))

	def bosseler(self, quels, amplitude, taille):
		"""Un travail à la main n'est jamais parfait."""
		for i in quels:
			v = self.sommets[i]
			self.sommets[i] = v + noise.noise_vector(v / taille + self.decalage) * amplitude

	# --- Les formes ---

	def surface(self, mat, f, nu, nv, ech=.25, boucle=False, ton=1., envers=False, taille=None):
		"""Une nappe f(u, v) avec u et v de 0 à 1 ; boucle : u se referme. Vue du côté où u × v sort."""
		V = [f(i / nu, j / nv) for j in range(nv + 1) for i in range(nu + 1)]
		P = np.array([tuple(v) for v in V]).reshape(nv + 1, nu + 1, 3)
		lu = taille[0] if taille else np.linalg.norm(np.diff(P, axis=1), axis=2).sum(1).max()
		lv = taille[1] if taille else np.linalg.norm(np.diff(P, axis=0), axis=2).sum(0).max()
		ku = max(1, round(lu / ech)) if boucle else lu / ech
		kv = lv / ech
		m = nu if boucle else nu + 1
		W = [V[j * (nu + 1) + i] for j in range(nv + 1) for i in range(m)]
		F, UV = [], []
		for j in range(nv):
			for i in range(nu):
				q = [j * m + i, j * m + (i + 1) % m, (j + 1) * m + (i + 1) % m, (j + 1) * m + i]
				u = [(i / nu * ku, j / nv * kv), ((i + 1) / nu * ku, j / nv * kv), ((i + 1) / nu * ku, (j + 1) / nv * kv), (i / nu * ku, (j + 1) / nv * kv)]
				if envers:
					q, u = q[::-1], u[::-1]
				F.append(q)
				UV.append(u)
		return self.poser(mat, W, F, UV, ton)

	def tourner(self, mat, profil, n=24, ech=.25, plat=1., ton=1., envers=False):
		"""Le tour de potier : profil = [(rayon, hauteur)…] de bas en haut."""
		P = np.array(profil, "f4")
		longueurs = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
		total = longueurs[-1]

		def f(u, v):
			i = min(int(round(v * (len(P) - 1))), len(P) - 1)
			a = -u * math.tau
			return Vector((P[i, 0] * math.cos(a), P[i, 1], P[i, 0] * math.sin(a) * plat))
		quels = self.surface(mat, f, n, len(P) - 1, ech, True, ton, envers, (math.tau * P[:, 0].max(), total))
		return quels

	def tube(self, mat, points, rayon, n=8, ech=.12, ferme=False, bouts=True, ton=1., plat=1.):
		"""Une corde, un fil, une branche : rayon fixe ou un par point."""
		P = [Vector(p) for p in points]
		m = len(P)
		rayons = rayon if isinstance(rayon, (list, tuple)) else [rayon] * m
		T = [(P[(i + 1) % m] - P[i - 1] if ferme else P[min(i + 1, m - 1)] - P[max(i - 1, 0)]).normalized() for i in range(m)]
		N = T[0].orthogonal().normalized()
		V, longueur, reperes = [], [0.], []
		for i in range(m):
			N = (N - T[i] * N.dot(T[i])).normalized()
			reperes.append((N, T[i].cross(N)))
			if i:
				longueur.append(longueur[-1] + (P[i] - P[i - 1]).length)
		for i in range(m):
			N, B = reperes[i]
			V += [P[i] + (N * math.cos(a) + B * math.sin(a) * plat) * rayons[i] for a in (k * math.tau / n for k in range(n))]
		F, UV = [], []
		for i in range(m if ferme else m - 1):
			j = (i + 1) % m
			v0, v1 = longueur[i] / ech, (longueur[j] if j else longueur[-1] + (P[0] - P[-1]).length) / ech
			for k in range(n):
				l = (k + 1) % n
				F.append([i * n + k, i * n + l, j * n + l, j * n + k])
				UV.append([(k / n, v0), ((k + 1) / n, v0), ((k + 1) / n, v1), (k / n, v1)])
		if bouts and not ferme:
			F += [list(range(n))[::-1], [(m - 1) * n + k for k in range(n)]]
			UV += [[(.5 + .5 * math.cos(k), .5 + .5 * math.sin(k)) for k in range(n)]] * 2
		return self.poser(mat, V, F, UV, ton)

	def corde(self, mat, points, rayon, tours=10., brins=3, ech=.1, ferme=False, ton=1.):
		"""Des brins tordus : on voit la torsion, sans image."""
		P = [Vector(p) for p in points]
		if ferme:
			P.append(P[0])
		pas = max(rayon * 1.6, .006)
		fins = [P[0]]
		for x, y in zip(P, P[1:]):
			k = max(1, int((y - x).length / pas))
			fins += [x.lerp(y, i / k) for i in range(1, k + 1)]
		s, quels = 0., []
		T = [(fins[min(i + 1, len(fins) - 1)] - fins[max(i - 1, 0)]).normalized() for i in range(len(fins))]
		N = T[0].orthogonal().normalized()
		chemins = [[] for _ in range(brins)]
		for i, p in enumerate(fins):
			N = (N - T[i] * N.dot(T[i])).normalized()
			B = T[i].cross(N)
			s += (p - fins[i - 1]).length if i else 0
			for q in range(brins):
				a = s * tours / rayon * .06 + q * math.tau / brins
				chemins[q].append(p + (N * math.cos(a) + B * math.sin(a)) * rayon * .5)
		for c in chemins:
			quels += list(self.tube(mat, c, rayon * .58, 4, ech, ton=ton * tirer(.92, 1.06)))
		return quels

	def ruban(self, mat, points, normales, largeur, epais, ech=.2, ferme=False, ton=1., trous=0):
		"""Une sangle ou un cerclage : il suit ses points, à plat contre leurs normales."""
		P, N = [Vector(p) for p in points], [Vector(q).normalized() for q in normales]
		m = len(P)
		larges = largeur if isinstance(largeur, (list, tuple)) else [largeur] * m
		V, s = [], [0.]
		coupe = [(-.5, 0), (-.5, .55), (-.40, 1), (.40, 1), (.5, .55), (.5, 0)]
		for i in range(m):
			t = (P[(i + 1) % m] - P[i - 1] if ferme else P[min(i + 1, m - 1)] - P[max(i - 1, 0)]).normalized()
			c = t.cross(N[i]).normalized()
			V += [P[i] + c * x * larges[i] + N[i] * y * epais for x, y in coupe]
			if i:
				s.append(s[-1] + (P[i] - P[i - 1]).length)
		F, UV = [], []
		k = len(coupe)
		bords = np.cumsum([0] + [math.hypot((coupe[(j + 1) % k][0] - coupe[j][0]) * max(larges), (coupe[(j + 1) % k][1] - coupe[j][1]) * epais) for j in range(k)]) / ech
		for i in range(m if ferme else m - 1):
			q = (i + 1) % m
			v0, v1 = s[i] / ech, (s[q] if q else s[-1] + (P[0] - P[-1]).length) / ech
			for j in range(k):
				l = (j + 1) % k
				F.append([i * k + j, q * k + j, q * k + l, i * k + l])
				UV.append([(bords[j], v0), (bords[j], v1), (bords[j + 1], v1), (bords[j + 1], v0)])
		if not ferme:
			F += [list(range(k)), [(m - 1) * k + j for j in range(k)][::-1]]
			UV += [[(x * .2, y * .05) for x, y in coupe], [(x * .2, y * .05) for x, y in coupe][::-1]]
		return self.poser(mat, V, F, UV, ton)

	def boite(self, mat, centre, dims, M=None, biseau=.01, ech=.4, ton=1., sub=1, fil=None, segments=2):
		"""Un bloc aux arêtes adoucies. fil : l'axe du bois (0, 1, 2), par défaut le plus long."""
		bm = bmesh.new()
		bmesh.ops.create_cube(bm, size=1.)
		for v in bm.verts:
			v.co = Vector((v.co.x * dims[0], v.co.y * dims[1], v.co.z * dims[2]))
		if sub > 1:
			long = max(range(3), key=lambda i: dims[i])
			bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co)[long]) > dims[long] * .9], cuts=sub - 1, use_grid_fill=True)
		if biseau:
			bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > .5], offset=biseau, segments=segments, affect="EDGES", profile=.5)
		fil = max(range(3), key=lambda i: dims[i]) if fil is None else fil
		du, dv = tirer(0, 1), tirer(0, 1)
		bm.verts.index_update()
		V, F, UV = [v.co.copy() for v in bm.verts], [], []
		for f in bm.faces:
			axe = max(range(3), key=lambda i: abs(f.normal[i]))
			reste = [i for i in range(3) if i != axe]
			if fil in reste:
				w, h = [i for i in reste if i != fil][0], fil
			else:
				w, h = reste
			F.append([v.index for v in f.verts])
			UV.append([(v.co[w] / ech + du, v.co[h] / ech + dv) for v in f.verts])
		bm.free()
		pose = Matrix.Translation(centre) @ (M or Matrix.Identity(4))
		return self.poser(mat, [pose @ v for v in V], F, UV, ton)

	def rivet(self, mat, p, n, r=.012, haut=.6, ton=1., cotes=8):
		"""Une tête de clou bombée."""
		p, n = Vector(p), Vector(n).normalized()
		t = n.orthogonal().normalized()
		s = n.cross(t)
		V = []
		for rr, h in ((1, 0), (.85, .55 * haut), (.45, .92 * haut)):
			V += [p + (t * math.cos(a) + s * math.sin(a)) * r * rr + n * r * h for a in (k * math.tau / cotes for k in range(cotes))]
		V.append(p + n * r * haut)
		F = [[a * cotes + k, a * cotes + (k + 1) % cotes, (a + 1) * cotes + (k + 1) % cotes, (a + 1) * cotes + k] for a in range(2) for k in range(cotes)]
		F += [[2 * cotes + k, 2 * cotes + (k + 1) % cotes, 3 * cotes] for k in range(cotes)]
		return self.poser(mat, V, F, [[(.5 + v.x * 4, .5 + v.z * 4) for v in (V[i] for i in f)] for f in F], ton)

	def caillou(self, mat, centre, rayon, bosses=.2, taille=.6, sub=3, ech=.25, ton=1., facettes=0, etirer=(1, 1, 1)):
		"""Une boule irrégulière ; facettes : combien de coups de burin l'aplatissent."""
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.)
		plans = []
		for _ in range(facettes):
			d = Vector((R.gauss(0, 1), R.gauss(0, 1), R.gauss(0, 1))).normalized()
			plans.append((d, tirer(.72, .92)))
		V, F, UV = [], [], []
		for v in bm.verts:
			d = v.co.normalized()
			q = d * (1 + bosses * noise.fractal(d / taille + self.decalage, .8, 2., 4))
			for n, h in plans:
				if q.dot(n) > h:
					q -= n * (q.dot(n) - h) * .92
			V.append(Vector(centre) + Vector((q.x * etirer[0], q.y * etirer[1], q.z * etirer[2])) * rayon)
		bm.verts.index_update()
		for f in bm.faces:
			axe = max(range(3), key=lambda i: abs(f.normal[i]))
			w, h = [i for i in range(3) if i != axe]
			F.append([v.index for v in f.verts])
			UV.append([(v.co[w] * rayon / ech, v.co[h] * rayon / ech) for v in f.verts])
		bm.free()
		return self.poser(mat, V, F, UV, ton)

	# --- La fin ---

	def _ombres(self, sans, rayons=28, portee=None):
		"""Combien de ciel voit chaque sommet : les creux et le bas sont plus sombres."""
		V = self.sommets
		faces = [f for f, m in zip(self.faces, self.mats) if self.noms[m] not in sans]
		if not faces:
			return np.ones(len(V))
		arbre = BVHTree.FromPolygons(V, faces)
		normales = [Vector() for _ in V]
		for f in self.faces:
			n = (V[f[1]] - V[f[0]]).cross(V[f[2]] - V[f[0]])
			if len(f) > 3:
				n += (V[f[2]] - V[f[0]]).cross(V[f[3]] - V[f[0]])
			for i in f:
				normales[i] += n
		P = np.array([tuple(v) for v in V])
		bas, haut = P[:, 1].min(), P[:, 1].max()
		portee = portee or np.linalg.norm(P.max(0) - P.min(0)) * .35
		g = random.Random(5)
		sphere = []
		while len(sphere) < rayons:
			d = Vector((g.uniform(-1, 1), g.uniform(-1, 1), g.uniform(-1, 1)))
			if .1 < d.length <= 1:
				sphere.append(d.normalized())
		sortie = np.ones(len(V))
		for i, v in enumerate(V):
			n = normales[i].normalized() if normales[i].length > 1e-9 else Vector((0, 1, 0))
			lumiere = total = 0.
			for d in sphere:
				if d.dot(n) < 0:
					d = -d
				poids = d.dot(n)
				total += poids
				touche = arbre.ray_cast(v + n * .002 + d * .001, d, portee)
				loin = touche[3] / portee if touche[0] is not None else 1.
				if d.y < -.05:  # le sol
					loin = min(loin, max(0., (v.y - bas) / -d.y) / portee)
				lumiere += poids * min(1., loin) ** .6
			sortie[i] = lumiere / max(total, 1e-6)
		return sortie

	def en_objet(self, brillantes=(), ombre=.75, angle=38.):
		"""L'objet Blender. brillantes : les matières qui ne prennent pas d'ombre (verre, liquide)."""
		maille = bpy.data.meshes.new(self.nom)
		maille.from_pydata([b(v) for v in self.sommets], [], self.faces)
		for nom in self.noms:
			maille.materials.append(bpy.data.materials[nom] if nom in bpy.data.materials else matiere(nom, self.cote))
		maille.polygons.foreach_set("material_index", self.mats)
		uv = maille.uv_layers.new(name="UVMap")
		uv.data.foreach_set("uv", [c for f in self.uv for q in f for c in q])
		vues = 1 - ombre * (1 - self._ombres(set(brillantes)))
		# Des taches larges comme la main : rien n'est d'une seule couleur.
		sales = [min(max(noise.fractal(v * 9 + self.decalage, .8, 2., 3) * .8 + .5, 0), 1) for v in self.sommets]
		couleurs = maille.color_attributes.new("ombre", "FLOAT_COLOR", "CORNER")
		valeurs = []
		for f, m, ton in zip(self.faces, self.mats, self.tons):
			for i in f:
				if i in self.nuances:
					valeurs += [min(max(c, 0.), 1.) for c in self.nuances[i]]
					continue
				c = ton
				if self.noms[m] not in brillantes:
					c *= vues[i] * (1.05 - TRAMES.get(self.noms[m], (1, SALETE))[1] * sales[i])
				valeurs += [min(c, 1.), min(c, 1.), min(c, 1.), 1.]
		couleurs.data.foreach_set("color", valeurs)
		maille.color_attributes.active_color = couleurs
		maille.polygons.foreach_set("use_smooth", [True] * len(maille.polygons))
		maille.validate()
		maille.set_sharp_from_angle(angle=math.radians(angle))
		objet = bpy.data.objects.new(self.nom, maille)
		bpy.context.scene.collection.objects.link(objet)
		return objet


def ecrire(objets, fichier):
	bpy.ops.object.select_all(action="DESELECT")
	for o in objets:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objets[0]
	bpy.ops.export_scene.gltf(filepath=fichier, export_format="GLB", use_selection=True, export_animations=False,
		export_image_format="JPEG", export_image_quality=86, export_vertex_color="ACTIVE", export_yup=True, export_tangents=False)
	tri = sum(len(p.vertices) - 2 for o in objets if o.type == "MESH" for p in o.data.polygons)
	print("fait : %s, %d Ko, %d triangles" % (os.path.basename(fichier), os.path.getsize(fichier) // 1024, tri), flush=True)


def nettoyer():
	bpy.ops.wm.read_factory_settings(use_empty=True)
