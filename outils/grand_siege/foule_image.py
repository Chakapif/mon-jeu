"""foule_image.py : les soldats du fond de l'armée, en images plates (assets/grand_siege/foule_plate.png).

Au-delà des premiers rangs, un soldat fait vingt points de haut : 165 triangles chacun ne se voient
pas, et coûtent cher par milliers. Ici, chacun des trois modèles foule_loin_*.glb est vu de face et
rangé dans une case. L'image ne porte pas des couleurs mais ce qu'il faut pour l'éclairer
(plate.gdshader) : rouge, sa clarté ; vert, ce qu'il reçoit de la lune ; bleu, son contour ; alpha, où il est.

    python3 outils/grand_siege/foule_image.py
"""
import json
import os
import struct

import numpy as np
from PIL import Image

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/grand_siege")
LARGE, HAUT = 1.6, 3.2      # m, une case
CASE = (128, 256)           # points
FIN = 4                     # points calculés par point gardé
LUNE = np.array([-0.62, 0.50, -0.60])
LUNE = LUNE / np.linalg.norm(LUNE)
PLONGE = np.radians(8)      # on les voit du haut du mur


def lire(nom):
	d = open(os.path.join(ASSETS, nom + ".glb"), "rb").read()
	n = struct.unpack("<I", d[12:16])[0]
	j, b = json.loads(d[20:20 + n]), d[28 + n:]
	sortes = {5121: ("B", 1), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
	combien = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}

	def tableau(k):
		a = j["accessors"][k]
		v = j["bufferViews"][a["bufferView"]]
		s, o = sortes[a["componentType"]]
		c = combien[a["type"]]
		pas = v.get("byteStride", c * o)
		debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		t = np.array([struct.unpack_from("<%d%s" % (c, s), b, debut + i * pas) for i in range(a["count"])], float)
		return t / {"B": 255.0, "H": 65535.0}.get(s, 1.0) if a.get("normalized") else t

	p = j["meshes"][0]["primitives"][0]
	t = p["attributes"]
	return tableau(t["POSITION"]), tableau(t["NORMAL"]), tableau(t["COLOR_0"])[:, :3], tableau(p["indices"]).astype(int).reshape(-1, 3)


def dessiner(nom):
	points, normales, couleurs, faces = lire(nom)
	l, h = CASE[0] * FIN, CASE[1] * FIN
	image, profondeur = np.zeros((h, l, 4)), np.full((h, l), -1e9)
	c, s = np.cos(PLONGE), np.sin(PLONGE)
	clarte = couleurs @ [0.3, 0.55, 0.15]
	recue = np.clip(normales @ LUNE, 0, 1)
	bord = (1 - np.clip(normales[:, 2] * c + normales[:, 1] * s, 0, 1)) ** 3
	valeurs = np.stack([clarte, recue, bord], -1)
	x = (points[:, 0] / LARGE + 0.5) * l
	y = (1 - (points[:, 1] * c - points[:, 2] * s) / HAUT) * h
	z = points[:, 2] * c + points[:, 1] * s
	for f in faces:
		(xa, xb, xc), (ya, yb, yc) = x[f], y[f]
		aire = (xb - xa) * (yc - ya) - (xc - xa) * (yb - ya)
		if abs(aire) < 1e-6:
			continue
		x0, x1 = max(int(min(xa, xb, xc)), 0), min(int(max(xa, xb, xc)) + 2, l)
		y0, y1 = max(int(min(ya, yb, yc)), 0), min(int(max(ya, yb, yc)) + 2, h)
		if x0 >= x1 or y0 >= y1:
			continue
		u, v = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
		b = ((u - xa) * (yc - ya) - (xc - xa) * (v - ya)) / aire
		g = ((xb - xa) * (v - ya) - (u - xa) * (yb - ya)) / aire
		a = 1 - b - g
		ou = z[f[0]] * a + z[f[1]] * b + z[f[2]] * g
		dedans = (a >= 0) & (b >= 0) & (g >= 0) & (ou > profondeur[y0:y1, x0:x1])
		profondeur[y0:y1, x0:x1][dedans] = ou[dedans]
		for k in range(3):
			image[y0:y1, x0:x1, k][dedans] = (valeurs[f[0], k] * a + valeurs[f[1], k] * b + valeurs[f[2], k] * g)[dedans]
		image[y0:y1, x0:x1, 3][dedans] = 1
	petite = image.reshape(CASE[1], FIN, CASE[0], FIN, 4)
	poids = petite[..., 3:].sum((1, 3))
	rgb = (petite[..., :3] * petite[..., 3:]).sum((1, 3)) / np.maximum(poids, 1)
	return np.concatenate([rgb, poids / FIN ** 2], -1)


def etaler(case):
	"""Sous l'alpha nul, la couleur du voisin : sinon, de loin, chacun aurait un liseré noir."""
	for _ in range(24):
		vide = case[..., 3] <= 0
		plein = (~vide) | (case[..., :3].sum(-1) > 0)
		somme, n = np.zeros_like(case[..., :3]), np.zeros(case.shape[:2])
		for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
			somme += np.roll(case[..., :3] * plein[..., None], (dy, dx), (0, 1))
			n += np.roll(plein, (dy, dx), (0, 1))
		neuf = ~plein & (n > 0)
		case[neuf, :3] = somme[neuf] / n[neuf, None]
	return case


if __name__ == "__main__":
	cases = [etaler(dessiner("foule_loin_" + k)) for k in "abc"]
	image = np.concatenate(cases, 1)
	print("couverte à %d %%, clarté moyenne %.2f" % (100 * (image[..., 3] > .5).mean(), image[..., 0][image[..., 3] > .5].mean()))
	Image.fromarray((np.clip(image, 0, 1) * 255 + .5).astype("uint8"), "RGBA").save(os.path.join(ASSETS, "foule_plate.png"))
