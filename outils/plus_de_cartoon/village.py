"""village.py : ce qui reste dans le village vide (quête 3) : tables de ferme, gobelets, pains, porte griffée, trappe.

    python3 outils/plus_de_cartoon/village.py <dossier> [table_longue …]

Avec Blender en module Python (bpy), comme outils/objets/fabriquer.py, dont il prend les outils
(forge.py) et les matières (photos de Poly Haven, CC0). Repère de Godot : y en haut, mètres.
Les tabourets et les assiettes ne sont pas ici : ce sont des modèles de Poly Haven
(outils/plus_de_cartoon/emballer_gltf.py).
"""
import math
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../objets"))
import forge  # noqa: E402
from forge import Piece, tirer, unie  # noqa: E402
from mathutils import Matrix, Vector, noise  # noqa: E402
from pieces import TAU, finir, lisser  # noqa: E402


def _planche(p, mat, centre, dims, M=None, ton=None):
	q = p.boite(mat, centre, dims, M, .008, .55, ton or tirer(.72, 1.05), 4)
	p.bosseler(q, .003, .12)


def _table(nom, L):
	"""Une table de ferme : quatre planches épaisses sur deux tréteaux, une barre en long. Dessus à 0,79 m, 0,82 de large."""
	p = Piece(nom)
	larges = [.21, .20, .19, .22]
	z = -.41
	for l in larges:
		_planche(p, "chene", (tirer(-.01, .01), .755, z + l / 2), (L - tirer(0, .03), .07, l - .006))
		z += l
	for s in (-1, 1):
		x = s * (L / 2 - .32)
		_planche(p, "bois", (x, .69, 0), (.09, .06, .78))  # la traverse sous le plateau
		for c in (-1, 1):  # deux pieds en biais
			_planche(p, "bois", (x, .34, c * .24), (.08, .74, .08), Matrix.Rotation(c * math.radians(9), 4, "X"))
		_planche(p, "bois", (x, .12, 0), (.07, .07, .62))
	_planche(p, "bois", (0, .40, 0), (L - .62, .07, .06))
	for k in range(int(L * 6)):  # des clous, et des taches sombres où l'on a mangé
		p.rivet("fer_noir", (tirer(-L / 2 + .1, L / 2 - .1), .791, -.41 + sum(larges[:k % 4]) + .03), (0, 1, 0), .008)
	return finir(p, (), .8, 40.)


def table_longue():
	return _table("table_longue", 3.2)


def table_courte():
	return _table("table_courte", 2.4)


def gobelet():
	"""Un gobelet d'étain cabossé, 9,5 cm de haut, le fond à l'origine."""
	p = Piece("gobelet")
	profil = [(0, 0), (.030, 0), (.032, .006), (.029, .012), (.031, .05), (.036, .093), (.037, .095), (.034, .095), (.0325, .09), (.027, .05), (.025, .014), (0, .012)]
	q = p.tourner("fer", profil, 22, .1)
	p.bosseler(q, .0012, .02)
	return finir(p, (), .7, 40.)


def pain():
	"""Une miche entamée : la croûte brune, fendue dessus, et la mie là où on l'a rompue. Posée à plat."""
	p = Piece("pain")
	unie("croute", (112, 70, 36), .8)
	unie("mie", (196, 168, 120), .95)
	def miche(v):
		a = math.atan2(v.z, v.x)
		k = 1 + .05 * noise.noise(Vector((v.x * 18, v.y * 18, v.z * 18)))
		fente = .010 * math.exp(-((math.sin(a * 2) * .5) ** 2) / .004) if v.y > .03 else 0
		return Vector((v.x * k * 1.35, max(v.y - fente, 0), v.z * k))
	profil = lisser([(0, 0), (.06, 0), (.075, .012), (.075, .03), (.06, .055), (.035, .07), (0, .074)], 3)
	p.deformer(p.tourner("croute", profil, 28, .15), miche)
	p.caillou("mie", (.098, .035, 0), .03, .25, sub=2, etirer=(.25, 1, 1))
	return finir(p, (), .75, 40.)


def porte_griffee():
	"""Une porte de planches, 0,95 × 1,9 m, deux barres et une écharpe derrière, ferrée. Devant (+z),
	des griffures par quatre, claires dans le bois sombre, plus serrées vers le bas. Le bas au milieu à l'origine."""
	p = Piece("porte_griffee")
	unie("bois_vif", (150, 118, 84), .9)
	for i in range(5):
		_planche(p, "bois", (-.39 + i * .195, .95, 0), (.188, 1.9 - tirer(0, .03), .045))
	for y in (.35, 1.55):
		_planche(p, "bois_brut", (0, y, -.045), (.93, .12, .04))
		for x in (-.32, .32):
			p.rivet("fer_noir", (x, y, .024), (0, 0, 1), .011)
	_planche(p, "bois_brut", (0, .95, -.045), (1.4, .11, .035), Matrix.Rotation(math.radians(51), 4, "Z"))
	for y in (.32, 1.58):  # les pentures
		p.boite("fer_noir", (-.2, y, .028), (.55, .05, .006), None, .003, .2)
	p.boite("fer_noir", (.36, 1.0, .03), (.03, .14, .012), None, .004, .2)  # la poignée
	R = forge.R
	R.seed(31)
	for g in range(9):
		o = Vector((tirer(-.35, .3), tirer(.15, 1.25), .0235))
		sens = Vector((tirer(-.3, .3), -1, 0)).normalized()
		long = tirer(.15, .45) * (1.3 if o.y < .7 else 1)
		for d in range(4):
			a = o + Vector((d * .028, d * .012, 0))
			pts = [a + sens * long * t for t in (0, .35, .7, 1)]
			p.ruban("bois_vif", pts, [(0, 0, 1)] * 4, [.002, .007, .006, .001], .004, .3)
	return finir(p, ("bois_vif",), .8, 30.)


def trappe():
	"""Le couvercle d'une trappe de 0,88 m : trois planches sur deux barres, un anneau de fer.
	La charnière est à x = 0, la trappe s'étend vers +x ; son dessus à y = 0."""
	p = Piece("trappe")
	C = .88
	for i in range(3):
		_planche(p, "bois", (C / 2, -.022, -C / 2 + (i + .5) * C / 3), (C, .044, C / 3 - .006))
	for x in (.15, C - .15):
		_planche(p, "bois_brut", (x, -.062, 0), (.10, .035, C - .06))
	for z in (-.3, .3):
		p.boite("fer_noir", (.10, .003, z), (.18, .006, .04), None, .002, .2)
	anneau = [Vector((C - .12 + .045 * math.cos(a), .006, .045 * math.sin(a) * .25)) for a in (i * TAU / 16 for i in range(16))]
	p.tube("fer_noir", anneau, .007, 6, ferme=True)
	return finir(p, (), .8, 50.)


FAITS = [table_longue, table_courte, gobelet, pain, porte_griffee, trappe]

if __name__ == "__main__":
	suite = [a for a in sys.argv[1:] if a != "--"]
	os.makedirs(suite[0], exist_ok=True)
	for f in FAITS:
		if len(suite) == 1 or f.__name__ in suite[1:]:
			debut = time.time()
			forge.nettoyer()
			forge.ecrire(f(), os.path.join(suite[0], "village_" + f.__name__ + ".glb"))
			print("   en %.1f s" % (time.time() - debut), flush=True)
