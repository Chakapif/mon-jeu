"""fabriquer_canon.py : le canon de la carte d'essai, à partir de « Cannon 01 » de Poly Haven (CC0).

  python3 outils/canon/fabriquer_canon.py <dossier de cannon_01> [assets/canon] [gltfpack]

Le fût et l'affût du modèle sont séparés : le fût tourne sur ses tourillons, l'affût
reste droit. Le canon est élargi (un héros entre dedans), et posé sur un plateau de bois
fabriqué ici, qui tourne avec lui. Repère : le fût regarde +z, l'origine du fût est sur
ses tourillons, celle de l'affût au sol, au milieu du plateau.
"""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../maison"))
from formes import Piece, ecrire  # noqa: E402

LARGE, HAUT, LONG = 1.62, 1.62, 1.10      # agrandissement en x, y, z
TOURILLONS = np.array([0, 0.6068, 0.4249])  # du modèle d'origine
PLATEAU = 0.17                            # hauteur du dessus du plateau
RECUL = 0.30                              # z des tourillons, depuis le milieu du plateau
AFFUT = ("frame", "wheel_01", "wheel_02", "wheel_03", "wheel_04")  # sans le coin : le fût monte à 65°


def lire(dossier, gltf="cannon_01_1k.gltf", bin="cannon_01.bin"):
	"""{nom: (points, normales, uv, triangles)} d'un modèle de Poly Haven."""
	d = json.load(open(f"{dossier}/{gltf}"))
	b = open(f"{dossier}/{bin}", "rb").read()
	taille = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
	genre = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}

	def tableau(i):
		a = d["accessors"][i]
		v = d["bufferViews"][a["bufferView"]]
		n = taille[a["type"]]
		pas = v.get("byteStride")
		t = np.dtype(genre[a["componentType"]])
		debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		if pas and pas != n * t.itemsize:
			return np.stack([np.frombuffer(b, t, n, debut + k * pas) for k in range(a["count"])])
		return np.frombuffer(b, t, n * a["count"], debut).reshape(-1, n) if n > 1 else np.frombuffer(b, t, a["count"], debut)

	pieces = {}
	for n in d["nodes"]:
		if "mesh" in n:
			p = d["meshes"][n["mesh"]]["primitives"][0]
			a = p["attributes"]
			pieces[n["name"].removeprefix("cannon_01_")] = (tableau(a["POSITION"]).astype(float), tableau(a["NORMAL"]).astype(float),
				tableau(a["TEXCOORD_0"]).astype(float), tableau(p["indices"]).reshape(-1, 3).astype(int))
	return pieces


def agrandir(P, N, echelle, milieu=np.zeros(3)):
	e = np.asarray(echelle, float)
	n = N / e
	return (P - milieu) * e, n / np.linalg.norm(n, axis=1, keepdims=True)


def reunir(L):
	d = np.cumsum([0] + [len(x[0]) for x in L[:-1]])
	P, N, UV = (np.concatenate([x[k] for x in L]) for k in range(3))
	return P, N, UV, np.ones((len(P), 3)), np.concatenate([x[3] + k for x, k in zip(L, d)])


def alleger(chemin, part, gltfpack):
	"""Moins de triangles, sans toucher aux noms des matières."""
	subprocess.run([gltfpack, "-i", chemin, "-o", chemin + ".tmp.glb", "-noq", "-kv", "-kn", "-km", "-si", str(part), "-se", "0.01"], check=True)
	os.replace(chemin + ".tmp.glb", chemin)


def plateau():
	p = Piece("Plateau", 7)
	R = 1.15
	n = 9
	l = 2 * R / n
	for k in range(n):  # des madriers, coupés en rond
		x = -R + (k + 0.5) * l
		z = np.sqrt(R * R - (abs(x) + 0.35 * l) ** 2)
		p.poutre("bois", (x, PLATEAU - 0.045, -z), (x, PLATEAU - 0.045, z), l - 0.012, 0.09, vers=(0, 1, 0), arete=0.012, tordu=0.007, pas=0.6)
	w = np.linspace(0, 2 * np.pi, 25)  # le fond, dans l'ombre, sous les madriers
	P = np.stack([np.stack([r * np.cos(w), np.full(25, PLATEAU - 0.03), r * np.sin(w)], -1) for r in (0.0, R)])
	p.grille("bois", P, P[..., [0, 2]], 0.5, retourner=True)
	for z in (-0.55, 0.55):
		p.poutre("bois", (-0.86, 0.045, z), (0.86, 0.045, z), 0.2, 0.09, vers=(0, 1, 0), arete=0.015, tordu=0.007)
	w = np.linspace(0, 2 * np.pi, 25)
	F = R + 0.02
	for a, b in zip(w[:-1], w[1:]):  # le cercle de fer
		p.poutre("fer", (F * np.cos(a), PLATEAU - 0.06, F * np.sin(a)), (F * np.cos(b), PLATEAU - 0.06, F * np.sin(b)), 0.022, 0.085,
			vers=(0, 1, 0), arete=0.004, tordu=0, pas=1, ton=1.0, bouts=False)
	p.ombre_boite((-3, -0.3, -3), (3, -0.02, 3))
	return p


if __name__ == "__main__":
	source, sortie = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "assets/canon"
	gltfpack = sys.argv[3] if len(sys.argv) > 3 else "gltfpack"
	m = lire(source)
	P, N, UV, T = m["barrel"]
	P, N = agrandir(P, N, (LARGE, HAUT, LONG), TOURILLONS)
	ecrire(f"{sortie}/fut.glb", {"canon": (P, N, UV, np.ones_like(P), T)}, "Fut")
	print("bouche du fût : z", round(P[:, 2].max(), 3), "rayon", round(np.abs(P[P[:, 2] > P[:, 2].max() - 0.05][:, 0]).max(), 3))
	alleger(f"{sortie}/fut.glb", 0.6, gltfpack)
	L = []
	pied = np.array([0, 0, TOURILLONS[2]])
	for nom in AFFUT:
		P, N, UV, T = m[nom]
		if nom.startswith("wheel"):  # les roues restent rondes
			c = (P.min(0) + P.max(0)) / 2
			e = np.array([LARGE, HAUT, LONG])
			q, N = agrandir(P, N, (LARGE, HAUT, HAUT), c)
			P = q + (c - pied) * e
		else:
			P, N = agrandir(P, N, (LARGE, HAUT, LONG), pied)
		L.append((P + [0, PLATEAU, RECUL], N, UV, T))
	ecrire(f"{sortie}/affut.glb", {"canon": reunir(L)}, "Affut")
	alleger(f"{sortie}/affut.glb", 0.22, gltfpack)
	p = plateau()
	print("plateau :", ecrire(f"{sortie}/plateau.glb", p.finir(), p.nom), "triangles")
	L = []
	for k, (x, z) in enumerate(((-0.86, 0.30), (-0.88, 0.05), (0.88, 0.12))):  # trois boulets
		P, N, UV, T = m["ball_%02d" % (k + 1)]
		c = (P.min(0) + P.max(0)) / 2
		P, N = agrandir(P, N, (1.35,) * 3, c)
		L.append((P + [x, PLATEAU - P[:, 1].min(), z], N, UV, T))
	ecrire(f"{sortie}/boulets.glb", {"canon": reunir(L)}, "Boulets")
	alleger(f"{sortie}/boulets.glb", 0.4, gltfpack)
	print("tourillons : y", round(TOURILLONS[1] * HAUT + PLATEAU, 3), "z", RECUL)
	for nom, carte in (("canon", "diff"), ("canon_relief", "nor_gl"), ("canon_orm", "arm")):
		image = Image.open(f"{source}/textures/cannon_01_{carte}_1k.jpg").convert("RGB")
		if nom == "canon":  # un bois gris et usé, comme celui de la maison, pas orange
			c = np.asarray(image, float)
			gris = c.mean(2, keepdims=True)
			c = (gris + (c - gris) * 0.55) * [0.80, 0.78, 0.76]
			fer = np.asarray(Image.open(f"{source}/textures/cannon_01_arm_1k.jpg").convert("RGB"), float)[..., 2:] / 255
			c = c * (1 + 0.45 * fer) + 5 * fer  # la fonte, presque noire, se perdait dans l'ombre
			image = Image.fromarray(np.clip(c, 0, 255).astype(np.uint8))
		image.save(f"{sortie}/{nom}.webp", quality=87, method=6)
