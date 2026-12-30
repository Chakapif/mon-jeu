#!/usr/bin/env python3
"""Fabrique assets/planeur/planeur.glb : un deltaplane de toile, de cuir et de bois.

    python3 outils/fabriquer_planeur.py

Le point (0, 0, 0) du modèle est le milieu de la barre que tiennent les mains ; le
nez est vers +Z. Trois morceaux : « Aile » ; « Barre », la barre et ses montants, quand
les mains la tiennent ; « Armature », qui fixe l'aile au dos quand elles sont libres.
scripts/planeur.gd montre l'une ou l'autre.
"""
import json
import math
import random
import struct
from pathlib import Path

SORTIE = Path(__file__).resolve().parent.parent / "assets/planeur/planeur.glb"

# (couleur, rugosité) : du lin écru, qui se détache des arbres et du ciel, et les tons
# de cuir de la tenue du rôdeur.
MATIERES = {
	"toile": ((0.3, 0.22, 0.125), 0.95),
	"cuir": ((0.085, 0.036, 0.015), 0.8),
	"bois": ((0.115, 0.057, 0.025), 0.85),
	"corde": ((0.27, 0.2, 0.11), 0.95),
}

NEZ = (0.0, 1.12, 0.65)
QUEUE = (0.0, 1.10, -1.45)
BOUT = (2.35, 1.30, -1.05)        # le bout de l'aile, au bord d'attaque
BOUT_ARRIERE = (2.25, 1.27, -1.55)
LATTES = [0.0, 0.34, 0.67, 1.0]   # où des lattes tendent la toile, du milieu au bout
CREUX = 0.16                      # la toile rentre entre deux lattes, au bord de fuite
GONFLE = 0.17                     # la toile se bombe sous le vent
MONTANT = (0.0, 1.10, -0.3)
BARRE = 0.62                      # demi-largeur de la barre
PIED_ARMATURE = (0.0, 0.45, -0.3) # planeur.gd le pose contre le dos

random.seed(7)


def entre(a, b, t):
	return tuple(x + (y - x) * t for x, y in zip(a, b))


def moins(a, b):
	return tuple(x - y for x, y in zip(a, b))


def croix(a, b):
	return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unite(a):
	n = math.sqrt(sum(x * x for x in a)) or 1.0
	return tuple(x / n for x in a)


class Morceau:
	"""Des triangles, rangés par matière, avec une couleur par point."""

	def __init__(self):
		self.parts = {}

	def grille(self, matiere, points, teinte=lambda i, j: 1.0, tourne=False):
		"""points[i][j] : une nappe lisse. La toile se voit des deux côtés."""
		p, n, c, f = self.parts.setdefault(matiere, ([], [], [], []))
		base, l, h = len(p), len(points), len(points[0])
		for i in range(l):
			for j in range(h):
				du = moins(points[min(i + 1, l - 1)][j], points[max(i - 1, 0)][j])
				dv = moins(points[i][min(j + 1, h - 1)], points[i][max(j - 1, 0)])
				normale = unite(croix(dv, du) if tourne else croix(du, dv))
				t = teinte(i, j)
				p.append(points[i][j])
				n.append(normale)
				c.append((t, t, t))
		for i in range(l - 1):
			for j in range(h - 1):
				a, b = base + i * h + j, base + (i + 1) * h + j
				quads = [(a, b, b + 1), (a, b + 1, a + 1)]
				f.extend([(x, z, y) for x, y, z in quads] if tourne else quads)

	def tube(self, matiere, a, b, rayon, bout=None, cotes=7):
		axe = unite(moins(b, a))
		u = unite(croix(axe, (0.0, 1.0, 0.0) if abs(axe[1]) < 0.9 else (1.0, 0.0, 0.0)))
		v = croix(axe, u)
		points = []
		for k in range(cotes + 1):
			angle = 2.0 * math.pi * k / cotes
			tour = tuple(math.cos(angle) * x + math.sin(angle) * y for x, y in zip(u, v))
			points.append([tuple(x + y * r for x, y in zip(o, tour))
				for o, r in ((a, 0.0), (a, rayon), (b, bout or rayon), (b, 0.0))])
		self.grille(matiere, points, lambda i, j: random.uniform(0.82, 1.1), tourne=True)


def attaque(s):
	return entre(NEZ, BOUT, s)


def fuite(s):
	for a, b in zip(LATTES, LATTES[1:]):
		if s <= b + 1e-9:
			part = math.sin(math.pi * (s - a) / (b - a))
			x, y, z = entre(QUEUE, BOUT_ARRIERE, s)
			return (x, y, z + CREUX * part)


def toile(s, v):
	"""s : du milieu au bout ; v : du bord d'attaque au bord de fuite."""
	x, y, z = entre(attaque(s), fuite(s), v)
	bombe = GONFLE * (1.0 - 0.55 * s) * math.sin(math.pi * v ** 0.75)
	for a, b in zip(LATTES, LATTES[1:]):
		if a <= s <= b:
			bombe += 0.05 * v * math.sin(math.pi * (s - a) / (b - a))
	return (x, y + bombe, z)


def en_miroir(p):
	return (-p[0], p[1], p[2])


def fabriquer_l_aile():
	aile = Morceau()
	pas_s, pas_v = 18, 7
	usure = {}
	for cote in (1, -1):
		def point(s, v, haut=0.0):
			x, y, z = toile(s, v)
			return (x * cote, y + haut, z)
		aile.grille("toile", [[point(i / pas_s, j / pas_v) for j in range(pas_v + 1)] for i in range(pas_s + 1)],
			lambda i, j: usure.setdefault((i, j), random.uniform(0.8, 1.2) * (1.12 if i % 6 == 0 else 1.0)),
			tourne=cote > 0)
		# Un ourlet de cuir au bord de fuite, et une bande près du milieu.
		aile.grille("cuir", [[point(i / pas_s, v, 0.008) for v in (0.93, 1.0)] for i in range(pas_s + 1)],
			lambda i, j: random.uniform(0.85, 1.15), tourne=cote > 0)
		aile.grille("cuir", [[point(s, j / pas_v, 0.008) for j in range(pas_v + 1)] for s in (0.0, 0.045)],
			lambda i, j: random.uniform(0.85, 1.15), tourne=cote > 0)
		m = (lambda p: p) if cote > 0 else en_miroir
		aile.tube("bois", m(NEZ), m(BOUT), 0.036, 0.022)
		for s in LATTES[1:]:
			points = [point(s, j / 4, 0.02) for j in range(5)]
			for a, b in zip(points, points[1:]):
				aile.tube("bois", a, b, 0.013, cotes=5)
		aile.tube("bois", m((0.0, 1.10, -0.55)), m(attaque(0.55)), 0.026)
		aile.tube("cuir", m(attaque(0.525)), m(attaque(0.575)), 0.05)
	aile.tube("bois", (0.0, 1.10, 0.7), (0.0, 1.08, -1.55), 0.036)
	for z in (0.58, -0.3, -0.55, -1.4):
		aile.tube("cuir", (0.0, 1.10, z - 0.05), (0.0, 1.10, z + 0.05), 0.056)
	return aile


def fabriquer_la_barre():
	barre = Morceau()
	barre.tube("bois", (-BARRE, 0.0, 0.0), (BARRE, 0.0, 0.0), 0.019)
	for cote in (1, -1):
		coin = (BARRE * cote, 0.0, 0.0)
		barre.tube("bois", coin, (0.03 * cote, MONTANT[1], MONTANT[2]), 0.024)
		barre.tube("cuir", (0.12 * cote, 0.0, 0.0), (0.42 * cote, 0.0, 0.0), 0.025)
		barre.tube("cuir", (0.57 * cote, 0.0, 0.0), (0.65 * cote, 0.0, 0.0), 0.034)
		for but in (NEZ, QUEUE, attaque(0.55)):
			barre.tube("corde", coin, but if cote > 0 else en_miroir(but), 0.006, cotes=4)
	return barre


def fabriquer_l_armature():
	armature = Morceau()
	x, y, z = PIED_ARMATURE
	for cote in (1, -1):
		armature.tube("bois", (0.17 * cote, y - 0.12, z), (0.1 * cote, MONTANT[1], z), 0.022)
		armature.tube("cuir", (0.17 * cote, y - 0.14, z), (0.165 * cote, y + 0.06, z), 0.032)
		armature.tube("corde", (0.13 * cote, y + 0.3, z), en_miroir(attaque(0.55)) if cote < 0 else attaque(0.55), 0.006, cotes=4)
	for haut in (-0.06, 0.02):
		armature.tube("cuir", (-0.17, y + haut, z), (0.17, y + haut, z), 0.026)
	return armature


def ecrire(morceaux):
	noms = list(MATIERES)
	donnees = bytearray()
	vues, acces, maillages, noeuds = [], [], [], []

	def ajouter(valeurs, genre, forme, cible):
		while len(donnees) % 4:
			donnees.append(0)
		plat = [x for v in valeurs for x in v]
		octets = struct.pack("<%d%s" % (len(plat), genre), *plat)
		vues.append({"buffer": 0, "byteOffset": len(donnees), "byteLength": len(octets), "target": cible})
		donnees.extend(octets)
		a = {"bufferView": len(vues) - 1, "componentType": {"f": 5126, "H": 5123}[genre], "type": forme,
			"count": len(plat) if forme == "SCALAR" else len(valeurs)}
		if cible == 34962:
			a["min"] = [min(v[k] for v in valeurs) for k in range(len(valeurs[0]))]
			a["max"] = [max(v[k] for v in valeurs) for k in range(len(valeurs[0]))]
		acces.append(a)
		return len(acces) - 1

	triangles = 0
	for nom, morceau in morceaux.items():
		surfaces = []
		for matiere, (p, n, c, f) in morceau.parts.items():
			triangles += len(f)
			surfaces.append({"material": noms.index(matiere), "indices": ajouter(f, "H", "SCALAR", 34963),
				"attributes": {"POSITION": ajouter(p, "f", "VEC3", 34962),
					"NORMAL": ajouter(n, "f", "VEC3", 34962), "COLOR_0": ajouter(c, "f", "VEC3", 34962)}})
		maillages.append({"name": nom, "primitives": surfaces})
		noeuds.append({"name": nom, "mesh": len(maillages) - 1})
	while len(donnees) % 4:
		donnees.append(0)
	gltf = {"asset": {"version": "2.0", "generator": "outils/fabriquer_planeur.py"}, "scene": 0,
		"scenes": [{"nodes": list(range(len(noeuds)))}], "nodes": noeuds, "meshes": maillages,
		"materials": [{"name": n, "doubleSided": n in ("toile", "cuir"), "pbrMetallicRoughness": {
			"baseColorFactor": [*MATIERES[n][0], 1.0], "metallicFactor": 0.0,
			"roughnessFactor": MATIERES[n][1]}} for n in noms],
		"accessors": acces, "bufferViews": vues, "buffers": [{"byteLength": len(donnees)}]}
	texte = json.dumps(gltf, separators=(",", ":")).encode()
	texte += b" " * (-len(texte) % 4)
	SORTIE.parent.mkdir(parents=True, exist_ok=True)
	SORTIE.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(donnees))
		+ struct.pack("<I4s", len(texte), b"JSON") + texte
		+ struct.pack("<I4s", len(donnees), b"BIN\0") + bytes(donnees))
	print("%s : %d triangles, %d Ko" % (SORTIE.name, triangles, SORTIE.stat().st_size // 1024))


ecrire({"Aile": fabriquer_l_aile(), "Barre": fabriquer_la_barre(),
	"Armature": fabriquer_l_armature()})
