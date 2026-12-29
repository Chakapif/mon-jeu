"""foule.py : les silhouettes de l'armée au loin. Dessinées ici, aucun modèle repris ailleurs.

    python3 outils/grand_siege/foule.py        (numpy seulement)

Écrit assets/mondes/grand_siege/foule_*.glb. Chaque soldat est figé, debout, le visage vers +z :
c'est foule.gdshader qui le place et le fait marcher. Couleurs de points : la teinte, et l'alpha à
0 sur ce qu'il tient (l'arme monte et descend quand l'armée frappe le sol).
"""
import json
import math
import os
import struct

import numpy as np

SORTIE = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/mondes/grand_siege"))
OS, FER, CUIR, TOILE, NOIR = (.30, .285, .25), (.115, .12, .13), (.10, .075, .055), (.085, .088, .092), (.012, .012, .014)


class Corps:
	def __init__(self, graine):
		self.p, self.n, self.c, self.i = [], [], [], []
		self.h = np.random.default_rng(graine)

	def facette(self, points, teinte, tenu=False):
		"""Un polygone plat, dans le sens inverse des aiguilles d'une montre vu du dehors."""
		points = [np.array(q, float) for q in points]
		n = np.cross(points[1] - points[0], points[2] - points[0])
		if np.linalg.norm(n) < 1e-9:
			return
		n /= np.linalg.norm(n)
		d, ton = len(self.p), self.h.uniform(.75, 1.2)
		for q in points:
			sale = .55 + .45 * min(1.0, max(0.0, q[1] / 1.1))  # plus sombre vers le bas : la boue
			self.p.append(q)
			self.n.append(n)
			self.c.append([min(1, t * ton * sale) for t in teinte] + [0.0 if tenu else 1.0])
		for k in range(1, len(points) - 1):
			self.i += [d, d + k, d + k + 1]

	def fuseau(self, anneaux, faces, teinte, tenu=False, bouts=True, tourne=0.0):
		"""Des anneaux (centre, rayon en x, rayon en z) reliés entre eux, de bas en haut."""
		ronds = []
		for (x, y, z), rx, rz in anneaux:
			ronds.append([(x + math.cos(tourne + 2 * math.pi * k / faces) * rx, y, z + math.sin(tourne + 2 * math.pi * k / faces) * rz) for k in range(faces)])
		for a, b in zip(ronds, ronds[1:]):
			for k in range(faces):
				j = (k + 1) % faces
				self.facette([a[k], b[k], b[j], a[j]], teinte, tenu)
		if bouts:
			self.facette(ronds[0], teinte, tenu)
			self.facette(ronds[-1][::-1], teinte, tenu)
		return ronds

	def membre(self, a, b, ra, rb, faces, teinte, tenu=False):
		"""Un tronçon entre deux points quelconques."""
		a, b = np.array(a, float), np.array(b, float)
		axe = (b - a) / np.linalg.norm(b - a)
		u = np.cross(axe, (0, 0, 1) if abs(axe[2]) < .9 else (1, 0, 0))
		u /= np.linalg.norm(u)
		v = np.cross(axe, u)
		rond = lambda q, r: [q + r * (math.cos(2 * math.pi * k / faces) * u + math.sin(2 * math.pi * k / faces) * v) for k in range(faces)]
		A, B = rond(a, ra), rond(b, rb)
		for k in range(faces):
			j = (k + 1) % faces
			self.facette([A[k], A[j], B[j], B[k]], teinte, tenu)
		self.facette(B, teinte, tenu)

	def ecrire(self, nom):
		p, n = np.array(self.p, "<f4"), np.array(self.n, "<f4")
		c, i = (np.array(self.c) * 255 + .5).astype("u1"), np.array(self.i, "<u2")
		blocs, vues, d = b"", [], 0
		for t, cible in ((p, 34962), (n, 34962), (c, 34962), (i, 34963)):
			o = t.tobytes()
			o += b"\0" * (-len(o) % 4)
			vues.append({"buffer": 0, "byteOffset": d, "byteLength": len(o), "target": cible})
			blocs, d = blocs + o, d + len(o)
		acces = [{"bufferView": 0, "componentType": 5126, "count": len(p), "type": "VEC3", "min": p.min(0).tolist(), "max": p.max(0).tolist()},
			{"bufferView": 1, "componentType": 5126, "count": len(p), "type": "VEC3"},
			{"bufferView": 2, "componentType": 5121, "normalized": True, "count": len(p), "type": "VEC4"},
			{"bufferView": 3, "componentType": 5123, "count": len(i), "type": "SCALAR"}]
		g = {"asset": {"version": "2.0", "generator": "foule.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
			"meshes": [{"name": nom, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2}, "indices": 3}]}],
			"buffers": [{"byteLength": len(blocs)}], "bufferViews": vues, "accessors": acces}
		j = json.dumps(g).encode()
		j += b" " * (-len(j) % 4)
		with open(os.path.join(SORTIE, nom + ".glb"), "wb") as f:
			f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(blocs)) + struct.pack("<I4s", len(j), b"JSON") + j
				+ struct.pack("<I4s", len(blocs), b"BIN\0") + blocs)
		print("%-14s %4d triangles, %.2f m de haut" % (nom, len(i) // 3, p[:, 1].max()))


def soldat(nom, graine, arme, bouclier, casque, pres):
	C = Corps(graine)
	q = C.h.uniform
	f = 6 if pres else 4  # le nombre de faces d'un membre épais
	m = 4 if pres else 3
	for s in (-1, 1):  # les jambes : maigres, le tibia en os, une botte
		x = s * .13
		C.membre((x, .92, 0), (x * 1.15, .50, .05), .095, .062, m, CUIR)
		C.membre((x * 1.15, .52, .05), (x * 1.2, .06, -.02), .055, .042, m, OS)
		if pres:
			C.fuseau([((x * 1.2, 0, .05), .062, .14), ((x * 1.2, .09, .02), .055, .10)], 4, CUIR, tourne=math.pi / 4)
	# Une tunique en loques, serrée à la taille, puis le torse voûté.
	bas = [(math.cos(2 * math.pi * k / f) * .235, .62 + q(-.10, .12), math.sin(2 * math.pi * k / f) * .18) for k in range(f)]
	taille = [(math.cos(2 * math.pi * k / f) * .165, 1.02, math.sin(2 * math.pi * k / f) * .12) for k in range(f)]
	for k in range(f):
		j = (k + 1) % f
		C.facette([bas[k], taille[k], taille[j], bas[j]], TOILE)
	C.fuseau([((0, 1.0, 0), .165, .12), ((0, 1.26, .02), .215, .145), ((0, 1.47, .05), .23, .13), ((0, 1.56, .07), .09, .08)], f, FER if casque else TOILE)
	for s in (-1, 1):
		main = (s * .36, 1.02, .22) if s < 0 else (s * .34, 1.06, .25)
		coude = (s * .36, 1.17, -.02)
		C.membre((s * .23, 1.46, .05), coude, .07, .05, m, TOILE)
		C.membre(coude, main, .045, .035, m, OS)
		if pres:  # les épaulières
			C.fuseau([((s * .27, 1.38, .05), .12, .12), ((s * .24, 1.52, .05), .07, .08)], 5, FER)
	# La tête, penchée en avant. Un trou noir à la place du visage : de loin, c'est ce qu'on voit.
	C.fuseau([((0, 1.55, .09), .06, .07), ((0, 1.66, .12), .095, .11), ((0, 1.80, .11), .10, .115), ((0, 1.88, .09), .05, .06)], f, OS)
	C.facette([(-.065, 1.64, .222), (.065, 1.64, .222), (.07, 1.77, .232), (-.07, 1.77, .232)], NOIR)
	if casque:
		C.fuseau([((0, 1.76, .10), .125, .14), ((0, 1.87, .09), .105, .12), ((0, 1.99, .07), .015, .015)], f, FER)
		if pres:
			C.facette([(-.018, 1.62, .25), (.018, 1.62, .25), (.02, 1.79, .245), (-.02, 1.79, .245)], FER)
	else:  # un capuchon
		C.fuseau([((0, 1.50, .02), .17, .14), ((0, 1.72, .05), .135, .15), ((0, 1.90, .02), .06, .08)], f, TOILE, bouts=pres)
	x, y, z = -.36, 1.02, .22  # sa main droite
	if arme == "lance":
		C.membre((x, .05, z), (x, 2.75, z), .021, .018, 3, CUIR, True)
		C.fuseau([((x, 2.72, z), .012, .012), ((x, 2.84, z), .05, .016), ((x, 3.10, z), .003, .003)], 4, OS, True, bouts=False)
	elif arme == "hache":
		C.membre((x, .55, z), (x, 1.95, z), .022, .02, 3, CUIR, True)
		for face in (1, -1):
			lame = [(x, 1.70, z + .012 * face), (x - .26, 1.60, z), (x - .31, 1.80, z), (x - .24, 1.98, z), (x, 1.90, z + .012 * face)]
			C.facette(lame if face < 0 else lame[::-1], FER, True)
	else:
		C.fuseau([((x, 1.10, z), .045, .012), ((x, 1.85, z), .036, .01), ((x, 2.02, z), .003, .003)], 4, OS, True, bouts=False)
		C.membre((x - .11, 1.09, z), (x + .11, 1.09, z), .02, .02, 3, FER, True)
	if bouclier:
		cx, cy, cz, k = .36, 1.08, .32, (9 if pres else 6)
		rond = [(cx + math.cos(2 * math.pi * a / k) * .37, cy + math.sin(2 * math.pi * a / k) * .37, cz) for a in range(k)]
		for a in range(k):
			C.facette([(cx, cy, cz + .09), rond[a], rond[(a + 1) % k]], CUIR if a % 3 else FER)
			C.facette([(cx, cy, cz + .05), rond[(a + 1) % k], rond[a]], CUIR)
	C.ecrire(nom)


if __name__ == "__main__":
	os.makedirs(SORTIE, exist_ok=True)
	soldat("foule_pres_a", 1, "lance", False, True, True)
	soldat("foule_pres_b", 2, "epee", True, True, True)
	soldat("foule_pres_c", 3, "hache", False, False, True)
	soldat("foule_loin_a", 4, "lance", False, True, False)
	soldat("foule_loin_b", 5, "hache", False, False, False)
	soldat("foule_loin_c", 6, "epee", True, True, False)
