#!/usr/bin/env python3
"""La literie du lit de la maison : une couverture de laine à plis (couverture.glb) et un drap de lin
usé, à la place du drap uni de « Gothic Bed 01 ».
Usage : literie.py <lit.glb d'origine>   écrit assets/maison/couverture.glb, lit.glb et ses images.
Les laines et la toile sont celles des objets du jeu (assets/objets/matieres, Poly Haven, CC0)."""
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from formes import bruit, ecrire

RACINE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
MAISON = os.path.join(RACINE, "assets/maison")
METRES = 0.42            # largeur d'une image de laine
COTE = 0.775             # demi-largeur, là où la couverture tombe (le matelas : 0,75)
CHUTE = 0.27             # ce qui pend de chaque côté
ROND = 0.07              # rayon de l'arête du matelas
TETE, PIED = -0.44, 0.985
RABAT = 0.24             # la partie repliée, côté oreiller


def lire(chemin):
	d = open(chemin, "rb").read()
	n = struct.unpack("<I", d[12:16])[0]
	return json.loads(d[20:20 + n]), bytearray(d[28 + n:])


def tableau(j, b, i):
	a = j["accessors"][i]
	v = j["bufferViews"][a["bufferView"]]
	t = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]
	c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
	return np.frombuffer(bytes(b), t, a["count"] * c, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, c)


def dessus(P, T):
	"""La hauteur du matelas, le long du lit (z) : le plus haut de ses points alentour."""
	z = np.linspace(TETE - 0.05, PIED + 0.05, 24)
	C = P[T].reshape(-1, 3)
	y = [C[(abs(C[:, 2] - k) < 0.16) & (abs(C[:, 0]) < 0.72)][:, 1].max(initial=0.40) for k in z]
	y = np.convolve(np.pad(np.minimum(y, 0.52), 2, mode="edge"), np.ones(5) / 5, "valid")
	return lambda q: np.interp(q, z, y)


def plis(s, z):
	"""De combien le tissu se soulève sur le dessus : quelques longs plis courbes, puis du froissé."""
	h = 0.0
	for (s0, z0, angle, long, large, haut) in [(-0.30, 0.25, 1.15, 0.55, 0.045, 0.030), (0.18, 0.45, 0.75, 0.50, 0.040, 0.026),
			(0.42, 0.05, 1.75, 0.45, 0.038, 0.024), (-0.12, 0.72, 0.25, 0.40, 0.042, 0.022), (-0.50, 0.62, 1.45, 0.35, 0.035, 0.022),
			(0.05, -0.05, 2.25, 0.38, 0.036, 0.018), (0.50, 0.70, 1.10, 0.32, 0.034, 0.022)]:
		le = (s - s0) * np.cos(angle) + (z - z0) * np.sin(angle)
		tr = -(s - s0) * np.sin(angle) + (z - z0) * np.cos(angle) + 0.35 * le ** 2 + 0.02 * np.sin(le * 9)
		h = h + 1.35 * haut * np.exp(-(tr / large) ** 2) * np.exp(-(le / long) ** 4)
	p = np.stack([s, np.zeros_like(s), z], -1).reshape(-1, 3)
	return h + 0.010 * bruit(p, 0.16, 3).reshape(s.shape) + 0.005 * bruit(p, 0.07, 8).reshape(s.shape)


def drape(s, z, haut, leve):
	"""Le point du tissu à [s] mètres du milieu en travers, à [z] le long du lit."""
	a = np.abs(s)
	cote = np.sign(s)
	plat = COTE - ROND
	arc = ROND * np.pi / 2
	t = np.clip((a - plat) / arc, 0, 1) * np.pi / 2
	bas = np.maximum(a - plat - arc, 0)
	x = np.minimum(a, plat) + ROND * np.sin(t)
	y = haut(z) - ROND * (1 - np.cos(t)) - bas
	nx, ny = np.sin(t), np.cos(t)
	# Sur les côtés, des plis verticaux qui s'ouvrent vers le bas.
	creux = np.sin(z * 21 + 1.7 * np.sin(z * 5.3 + cote) + cote * 0.8) + 0.5 * np.sin(z * 43 + 2 * cote)
	ouvre = 0.012 + 0.022 * np.clip((creux + 1) / 2, 0, 1.2) * np.clip(bas / CHUTE, 0, 1) ** 0.7
	e = leve + plis(s, z) * np.cos(t) + ouvre * np.sin(t)
	return np.stack([cote * (x + nx * e), y + ny * e, z], -1)


def tisser(haut, z0, z1, demi, nz, ns, leve, bords, graine):
	"""Une pièce de tissu, avec ses ourlets rentrés dessous. bords(v) : ce qui s'ajoute en hauteur."""
	s = np.concatenate([[-demi + 0.004], np.linspace(-demi, demi, ns), [demi - 0.004]])
	v = np.concatenate([[0.0], np.linspace(0, 1, nz), [1.0]])
	S, V = np.meshgrid(s, v)
	bruite = lambda q, g: bruit(np.stack([q, np.zeros_like(q), np.full_like(q, g)], -1).reshape(-1, 3), 0.23, graine).reshape(q.shape)
	# Ni les bouts ni l'ourlet ne sont droits.
	Z = z0 + (z1 - z0) * V + 0.018 * bruite(S, 1.0) * (1 - V) + 0.008 * bruite(S, 5.0) * V
	S = S * (1 + 0.045 * bruite(Z, 9.0) * (np.abs(S) / demi) ** 4)
	E = leve + bords(V)
	E[0] -= 0.016
	E[-1] -= 0.016
	E[:, 0] -= 0.014
	E[:, -1] -= 0.014
	P = drape(S, Z, haut, E)
	n = np.cross(np.gradient(P, axis=0), np.gradient(P, axis=1))
	n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-12
	# L'ombre des creux : ce qui est plus bas que ses voisins.
	h = E + plis(S, Z)
	lisse = h.copy()
	for _ in range(14):
		q = np.pad(lisse, 1, mode="edge")
		lisse = (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]) / 4
	ton = np.clip(0.86 + (h - lisse) * 26, 0.5, 1.0)
	ton *= 1 - 0.38 * np.clip((np.abs(S) - COTE) / (demi - COTE), 0, 1)     # sous le bord du lit
	ton *= 0.94 + 0.09 * bruit(P.reshape(-1, 3), 0.35, 21).reshape(S.shape)
	k = np.arange(P.shape[0] * P.shape[1]).reshape(P.shape[:2])
	a, b, c, d = k[:-1, :-1], k[:-1, 1:], k[1:, 1:], k[1:, :-1]
	T = np.concatenate([np.stack([a, c, b], -1).reshape(-1, 3), np.stack([a, d, c], -1).reshape(-1, 3)])
	p = P.reshape(-1, 3)
	# Vers le dehors : la face d'un triangle du milieu regarde en haut.
	g = np.cross(p[T[:, 1]] - p[T[:, 0]], p[T[:, 2]] - p[T[:, 0]])
	if g[:, 1].sum() < 0:
		T = T[:, ::-1]
	n *= np.sign(n[n.shape[0] // 2, n.shape[1] // 2, 1])
	UV = np.stack([S, Z], -1).reshape(-1, 2) / METRES
	return p, n.reshape(-1, 3), UV, np.repeat(np.clip(ton, 0, 1).reshape(-1, 1), 3, 1), T


def couverture(haut):
	grande = COTE - ROND + ROND * np.pi / 2 + CHUTE
	# Au pied, elle rentre entre le matelas et le bois.
	brune = tisser(haut, TETE + 0.03, PIED, grande, 46, 50, 0.020, lambda v: -0.07 * np.clip((v - 0.97) / 0.03, 0, 1) ** 2, 4)
	bourrelet = lambda v: 0.030 * np.clip(np.sin(np.pi * np.clip(v, 0, 1)), 0, 1) ** 0.35 - 0.006
	grise = tisser(haut, TETE, TETE + RABAT, grande - 0.015, 9, 50, 0.030, bourrelet, 5)
	return ecrire(os.path.join(MAISON, "couverture.glb"), {"laine_brune": brune, "laine_grise": grise}, "Couverture")


def drap(j, b):
	"""Le drap et l'oreiller, dans l'image du lit : une toile usée, et l'ombre de ses plis."""
	vues = [j["bufferViews"][i["bufferView"]] for i in j["images"]]
	img = [Image.open(io.BytesIO(bytes(b[v["byteOffset"]:v["byteOffset"] + v["byteLength"]]))).convert("RGB") for v in vues]
	nor, dif, arm = [np.asarray(i).astype(float) / 255 for i in img]
	clair = (dif.min(2) > 0.5) & (dif.max(2) - dif.min(2) < 0.14)
	masque = Image.fromarray((clair * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(7)).filter(ImageFilter.GaussianBlur(1.2))
	m = (np.asarray(masque) / 255.0)[..., None]
	n = dif.shape[0]
	toile = Image.open(os.path.join(RACINE, "assets/objets/matieres/toile_sale_c.jpg")).convert("RGB").resize((256, 256), Image.LANCZOS)
	toile = np.tile(np.asarray(toile) / 255.0, (n // 256, n // 256, 1))
	toile = toile.mean((0, 1)) + 0.35 * (toile - toile.mean((0, 1)))     # l'image du lit est grossière : trame légère
	# La pente du relief donne le creux des plis ; floutée, elle reste lisible de loin.
	lisse = np.stack([np.asarray(Image.fromarray(np.uint8(nor[..., c] * 255)).filter(ImageFilter.GaussianBlur(1.6))) / 127.5 - 1 for c in (0, 1)], -1)
	pli = np.clip(1 + 0.8 * lisse[..., 0] + 1.0 * lisse[..., 1], 0.6, 1.2)[..., None]
	y, x = np.mgrid[0:n, 0:n] / n
	tache = bruit(np.stack([x, np.zeros_like(x), y], -1).reshape(-1, 3), 0.09, 12).reshape(n, n)[..., None]
	lin = toile * np.array([0.90, 0.92, 0.98]) * pli * (0.92 + 0.14 * tache)
	dif = dif * (1 - m) + np.clip(lin, 0, 1) * m
	fort = nor * 2 - 1
	fort[..., :2] *= 1 + 1.2 * m
	fort /= np.linalg.norm(fort, axis=-1, keepdims=True)
	nor = fort / 2 + 0.5
	arm[..., 1] = arm[..., 1] * (1 - m[..., 0]) + 0.95 * m[..., 0]
	arm[..., 2] *= 1 - m[..., 0]                                     # du tissu, pas du métal
	return [Image.fromarray(np.uint8(np.clip(i, 0, 1) * 255 + 0.5)) for i in (nor, dif, arm)]


def recrire(chemin, j, b, images):
	debut = min(j["bufferViews"][i["bufferView"]]["byteOffset"] for i in j["images"])
	b = bytes(b[:debut])
	for i, image in zip(j["images"], images):
		o = io.BytesIO()
		image.save(o, "JPEG", quality=90, subsampling=0)
		b += b"\0" * (-len(b) % 4)
		j["bufferViews"][i["bufferView"]].update(byteOffset=len(b), byteLength=o.tell())
		b += o.getvalue()
		open("%s_%s.jpg" % (chemin[:-4], i["name"]), "wb").write(o.getvalue())
	b += b"\0" * (-len(b) % 4)
	j["buffers"] = [{"byteLength": len(b)}]
	t = json.dumps(j, separators=(",", ":")).encode()
	t += b" " * (-len(t) % 4)
	open(chemin, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(b)) + struct.pack("<I4s", len(t), b"JSON") + t
		+ struct.pack("<I4s", len(b), b"BIN\0") + b)


if __name__ == "__main__":
	j, b = lire(sys.argv[1])
	p = j["meshes"][0]["primitives"][0]
	P, U, T = tableau(j, b, p["attributes"]["POSITION"]), tableau(j, b, p["attributes"]["TEXCOORD_0"]), tableau(j, b, p["indices"]).reshape(-1, 3)
	v = j["bufferViews"][j["images"][1]["bufferView"]]
	im = np.asarray(Image.open(io.BytesIO(bytes(b[v["byteOffset"]:v["byteOffset"] + v["byteLength"]]))).convert("RGB")) / 255.0
	c = U[T].mean(1) % 1
	tissu = im[(c[:, 1] * (len(im) - 1)).astype(int), (c[:, 0] * (len(im) - 1)).astype(int)].min(1) > 0.5
	print("couverture : %d triangles" % couverture(dessus(P, T[tissu])))
	recrire(os.path.join(MAISON, "lit.glb"), j, b, drap(j, b))
