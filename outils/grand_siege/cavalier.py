"""cavalier.py : les cavaliers de l'aube, un seul maillage et une image où tous leurs gestes sont écrits.

Aucun squelette dans le jeu : cinquante chevaux au galop coûtent deux dessins. Pour chaque instant
d'un geste, l'image donne la place et la normale de chaque point (cavalier.gdshader la lit).

    python3 outils/grand_siege/cavalier.py banque/mesh2motion/cheval [<images d'essai>]

Le dossier donné est celui du cheval : model.glb, run.glb, rear.glb, idle.glb (Mesh2Motion, CC0). Changer de cheval :
donner un autre dossier, avec les mêmes noms d'os. Le cavalier est notre garde (garde/garde.glb),
assis ici. Housse, chanfrein, lance et cape sont faits ici, unis, sans aucun signe.
Il faut numpy, Pillow et bpy (pour alléger le cavalier du fond).
Écrit assets/grand_siege/cavaliers/ (pres.glb, loin.glb) et, dans assets/mondes/grand_siege/,
cavaliers_pres.exr, cavaliers_loin.exr et cavaliers.json.
"""
import io
import json
import os
import struct
import sys
import zlib

import numpy as np
from PIL import Image

ICI = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.abspath(os.path.join(ICI, "../../assets/grand_siege"))
SORTIE = os.path.join(ASSETS, "cavaliers")
DONNEES = os.path.abspath(os.path.join(ASSETS, "../mondes/grand_siege"))  # lues telles quelles par le jeu, sans import
SELLE = np.array([0.0, 1.62, 0.10])    # où s'assied le bassin, dans le repère du cheval
DOS, TETE = "spine_2", "head"          # l'os qui porte le cavalier et la housse, celui du chanfrein
GESTES = {"galop": ("run", 12), "cabre": ("rear", 20), "attente": ("idle", 8)}
LARGE = 1024                           # points par ligne de l'image
# L'alpha de la couleur dit ce que c'est, pour le shader.
ROBE, HOMME, HOUSSE, CAPE, FANION, LANCE = 1.0, 0.8, 0.65, 0.5, 0.35, 0.15
SORTES = {5120: ("i1", 127.0), 5121: ("u1", 255.0), 5122: ("<i2", 32767.0), 5123: ("<u2", 65535.0), 5125: ("<u4", 1.0), 5126: ("<f4", 1.0)}
COMBIEN = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
	def __init__(self, chemin):
		d = open(chemin, "rb").read()
		n = struct.unpack("<I", d[12:16])[0]
		self.j, self.b = json.loads(d[20:20 + n]), d[28 + n:]
		self.noms = [k.get("name", str(i)) for i, k in enumerate(self.j["nodes"])]
		self.par = {c: i for i, k in enumerate(self.j["nodes"]) for c in k.get("children", [])}

	def lire(self, k, brut=False):
		a = self.j["accessors"][k]
		v = self.j["bufferViews"][a["bufferView"]]
		t, echelle = SORTES[a["componentType"]]
		c = COMBIEN[a["type"]]
		pas = v.get("byteStride", c * np.dtype(t).itemsize)
		debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		r = np.stack([np.frombuffer(self.b, t, c, debut + i * pas) for i in range(a["count"])]).astype(float)
		return r / echelle if a.get("normalized") and not brut else r

	def couleurs(self, prim):
		"""La couleur de chaque point, lue dans l'image du modèle."""
		mat = self.j["materials"][prim["material"]].get("pbrMetallicRoughness", {}) if "material" in prim else {}
		n = self.j["accessors"][prim["attributes"]["POSITION"]]["count"]
		if "baseColorTexture" not in mat or "TEXCOORD_0" not in prim["attributes"]:
			return np.tile(mat.get("baseColorFactor", [.5, .5, .5, 1])[:3], (n, 1)).astype(float)
		t = self.j["textures"][mat["baseColorTexture"]["index"]]
		i = self.j["images"][t["source"] if "source" in t else t["extensions"]["EXT_texture_webp"]["source"]]
		v = self.j["bufferViews"][i["bufferView"]]
		o = v.get("byteOffset", 0)
		im = np.asarray(Image.open(io.BytesIO(self.b[o:o + v["byteLength"]])).convert("RGB")).astype(float) / 255
		uv = self.lire(prim["attributes"]["TEXCOORD_0"]) % 1.0
		return im[(uv[:, 1] * (im.shape[0] - 1)).astype(int), (uv[:, 0] * (im.shape[1] - 1)).astype(int)]


def tourne(q):
	x, y, z, w = np.array(q, float) / np.linalg.norm(q)
	return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
		[2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def placer(t, r, s):
	m = np.eye(4)
	m[:3, :3] = tourne(r) * np.array(s, float)
	m[:3, 3] = t
	return m


def local(n):
	if "matrix" in n:
		return np.array(n["matrix"], float).reshape(4, 4).T
	return placer(n.get("translation", [0, 0, 0]), n.get("rotation", [0, 0, 0, 1]), n.get("scale", [1, 1, 1]))


def monde(g, locaux):
	W = {}

	def w(i):
		if i not in W:
			W[i] = w(g.par[i]) @ locaux[i] if i in g.par else locaux[i]
		return W[i]
	for i in range(len(g.noms)):
		w(i)
	return W


def gestes_de(g, chemin, combien):
	"""Les os de [g] à chaque instant du geste de ce fichier, repris os par os, par leur nom."""
	f = Glb(chemin)
	a = f.j["animations"][0]
	pistes, fin = {}, 0.0
	for c in a["channels"]:
		s = a["samplers"][c["sampler"]]
		t, v = f.lire(s["input"])[:, 0], f.lire(s["output"])
		pistes.setdefault(f.noms[c["target"]["node"]], {})[c["target"]["path"]] = (t, v)
		fin = max(fin, t[-1])
	tous = []
	for k in range(combien):
		ou, locaux = fin * k / combien, {}
		for i, n in enumerate(g.j["nodes"]):
			p = pistes.get(g.noms[i])
			if p is None:
				locaux[i] = local(n)
				continue
			prises = {"translation": n.get("translation", [0, 0, 0]), "rotation": n.get("rotation", [0, 0, 0, 1]), "scale": n.get("scale", [1, 1, 1])}
			for quoi, (t, v) in p.items():
				if len(t) == 1:
					prises[quoi] = v[0]
					continue
				h = int(np.clip(np.searchsorted(t, ou) - 1, 0, len(t) - 2))
				u = np.clip((ou - t[h]) / max(t[h + 1] - t[h], 1e-9), 0, 1)
				x, y = v[h], v[h + 1]
				prises[quoi] = x * (1 - u) + (-y if quoi == "rotation" and x @ y < 0 else y) * u
			locaux[i] = placer(prises["translation"], prises["rotation"], prises["scale"])
		tous.append(monde(g, locaux))
	return tous, fin


def peau(g, W, prim, skin):
	"""Les points et les normales de ce maillage, os placés en W."""
	t = prim["attributes"]
	p, n = g.lire(t["POSITION"]), g.lire(t["NORMAL"])
	js, ws = g.lire(t["JOINTS_0"], True).astype(int), g.lire(t["WEIGHTS_0"])
	ws /= ws.sum(1, keepdims=True)
	inv = g.lire(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
	M = np.stack([W[k] @ inv[i] for i, k in enumerate(skin["joints"])])
	B = np.einsum("vk,vkij->vij", ws, M[js])
	q = np.einsum("vij,vj->vi", B[:, :3, :3], p) + B[:, :3, 3]
	m = np.einsum("vij,vj->vi", B[:, :3, :3], n)
	return q, m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)


def aligner(a, b):
	a, b = a / np.linalg.norm(a), np.array(b, float) / np.linalg.norm(b)
	v, c = np.cross(a, b), a @ b
	if c < -0.9999:
		return np.diag([1.0, -1.0, -1.0])
	k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
	return np.eye(3) + k + k @ k / (1 + c)


def cavalier():
	"""Notre garde, assis, la lance à l'horizontale : points, normales, couleurs, triangles ; sa main droite et son cou."""
	g = Glb(os.path.join(ASSETS, "garde/garde.glb"))
	W = monde(g, {i: local(n) for i, n in enumerate(g.j["nodes"])})
	nom = {n: i for i, n in enumerate(g.noms)}

	def descendants(i):
		return [i] + [d for c in g.j["nodes"][i].get("children", []) for d in descendants(c)]

	def pivoter(os_, R):
		c = W[nom[os_]][:3, 3].copy()
		T = np.eye(4)
		T[:3, :3], T[:3, 3] = R, c - R @ c
		for d in descendants(nom[os_]):
			W[d] = T @ W[d]

	def vers(os_, enfant, sens):
		pivoter(os_, aligner(W[nom[enfant]][:3, 3] - W[nom[os_]][:3, 3], sens))

	a = np.radians(16)
	pivoter("Spine_55", np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]]))
	for s, n in ((1, ("Thigh.L_60", "LowerLeg.L_58", "Foot.L_56")), (-1, ("Thigh.R_66", "LowerLeg.R_64", "Foot.R_62"))):
		vers(n[0], n[1], (s * .70, -.50, .55))
		vers(n[1], n[2], (s * .06, -.97, -.22))
	vers("Upperarm.R_50", "Forearm.R_48", (-.38, -.82, -.30))
	vers("Forearm.R_48", "Hand.R_47", (.05, -.10, .99))
	vers("Upperarm.L_25", "Forearm.L_23", (.30, -.86, .30))
	vers("Forearm.L_23", "Hand.L_22", (-.42, .02, .90))
	vers("FrontDrape1_72", "FrontDrape2_71", (0, -.35, 1))
	vers("RearDrape1_75", "RearDrape2_74", (0, -.35, -1))
	decale = SELLE - W[nom["Pelvis_76"]][:3, 3]
	P, N, C, T, d = [], [], [], [], 0
	for m in g.j["meshes"]:
		for prim in m["primitives"]:
			p, n = peau(g, W, prim, g.j["skins"][0])
			P.append(p + decale), N.append(n), C.append(np.c_[g.couleurs(prim) ** 2.2 * .55, np.full(len(p), HOMME)])
			T.append(g.lire(prim["indices"], True).astype(int).reshape(-1, 3) + d)
			d += len(p)
	return [np.concatenate(x) for x in (P, N, C, T)] + [W[nom["Hand.R_47"]][:3, 3] + decale, W[nom["Neck_1"]][:3, 3] + decale]


def alleger(p, n, c, t, combien):
	import bpy
	bpy.ops.wm.read_factory_settings(use_empty=True)
	m = bpy.data.meshes.new("m")
	# Les points doublés par les coutures, réunis : sinon la surface se déchire.
	_, u, inv = np.unique(np.round(p, 4), axis=0, return_index=True, return_inverse=True)
	inv = inv.reshape(-1)
	m.from_pydata(p[u].tolist(), [], [f for f in inv[t].tolist() if len(set(f)) == 3])
	o = bpy.data.objects.new("o", m)
	bpy.context.scene.collection.objects.link(o)
	o.modifiers.new("d", "DECIMATE").ratio = combien / len(m.polygons)
	r = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
	r.calc_loop_triangles()
	q, k = np.array([v.co for v in r.vertices]), np.array([v.normal for v in r.vertices])
	return q, k, c[[np.argmin(((p - x) ** 2).sum(1)) for x in q]], np.array([x.vertices for x in r.loop_triangles])


def tube(a, b, ra, rb, couleur, faces=6):
	a, b = np.array(a, float), np.array(b, float)
	axe = (b - a) / np.linalg.norm(b - a)
	u = np.cross(axe, [0, 1, 0])
	u /= np.linalg.norm(u)
	v = np.cross(axe, u)
	n = np.array([np.cos(x) * u + np.sin(x) * v for x in 2 * np.pi * np.arange(faces) / faces])
	f = [f for k in range(faces) for f in ((k, k + faces, (k + 1) % faces), ((k + 1) % faces, k + faces, (k + 1) % faces + faces))]
	return np.r_[a + n * ra, b + n * rb], np.tile(couleur, (2 * faces, 1)), np.array(f), np.zeros(2 * faces)


def grille(points, couleur, souple):
	"""Une étoffe donnée ligne par ligne ; [souple] : de 0 (tenue) à 1 (libre), une valeur par ligne."""
	h, l = points.shape[:2]
	f = [t for j in range(h - 1) for i in range(l - 1) for t in ((j * l + i, j * l + i + 1, (j + 1) * l + i), (j * l + i + 1, (j + 1) * l + i + 1, (j + 1) * l + i))]
	return points.reshape(-1, 3), np.tile(couleur, (h * l, 1)), np.array(f), np.repeat(souple, l)


def nappe(a, b, c, e, nx, ny, couleur):
	"""De a-b (tenus) à c-e (libres)."""
	a, b, c, e = [np.array(x, float) for x in (a, b, c, e)]
	v, u = np.linspace(0, 1, ny + 1)[:, None, None], np.linspace(0, 1, nx + 1)[None, :, None]
	return grille((a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + e * u) * v, couleur, v[:, 0, 0])


def normales(p, t):
	n = np.zeros_like(p)
	k = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
	for i in range(3):
		np.add.at(n, t[:, i], k)
	return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def housse(q):
	"""Le drap de guerre du cheval, du garrot à la croupe et jusqu'aux genoux : mesuré sur [q], son corps."""
	zs, rangs = np.linspace(-.84, .60, 11), 9
	dos, large = [], []
	for z in zs:
		tranche = q[np.abs(q[:, 2] - z) < .11]
		dos.append(tranche[np.abs(tranche[:, 0]) < .10][:, 1].max() + .035)
		corps = tranche[(tranche[:, 1] > 1.0) & (tranche[:, 1] < 1.45)]
		large.append(np.abs(corps[:, 0]).max() + .05 if len(corps) else .2)
	dos, large = np.array(dos), np.maximum(np.array(large), .24)
	dos = np.minimum(dos, np.median(dos) + .10)  # la crinière et la queue ne le soulèvent pas
	hem = .60 + .05 * np.cos(np.arange(len(zs)) * 2.4)
	pieces = []
	for cote in (-1, 1):
		lignes, souple = [], []
		for k in range(rangs):
			if k < 4:  # le dos, arrondi
				a = np.pi / 2 * k / 3
				x, y = large * np.sin(a), dos - (dos - 1.28) * (1 - np.cos(a))
			else:      # les flancs, qui s'évasent
				v = (k - 3) / (rangs - 4)
				x, y = large + .13 * v + .035 * v * np.sin(np.arange(len(zs)) * 1.9), 1.28 * (1 - v) + hem * v
			lignes.append(np.c_[cote * x, y, zs])
			souple.append(max(k - 3, 0) / (rangs - 4))
		p, c, f, w = grille(np.array(lignes), [.115, .020, .016, HOUSSE], np.array(souple))
		c[-len(zs):, :3] *= .35            # la boue de l'ourlet
		pieces.append((p, c, f if cote > 0 else f[:, ::-1], w))
	y = np.median(dos)
	pieces.append(nappe([-.30, 1.30, .60], [.30, 1.30, .60], [-.34, .70, .86], [.34, .70, .86], 5, 5, [.075, .045, .028, HOUSSE]))      # le poitrail, en cuir
	pieces.append(nappe([-.26, y - .10, -.84], [.26, y - .10, -.84], [-.36, .66, -1.04], [.36, .66, -1.04], 5, 5, [.115, .020, .016, HOUSSE]))  # derrière
	return pieces


def equiper(p, c, t, main, cou, q):
	"""Au cavalier assis, on ajoute sa lance, son fanion uni, sa cape et la housse de son cheval."""
	s = np.zeros(len(p))
	grip = main + [0, -.02, .06]
	bois, fer, etoffe = [.045, .028, .016, LANCE], [.24, .24, .25, LANCE], [.15, .016, .012]
	h = cou + [0, -.06, -.10]
	pieces = [tube(grip + [0, 0, -1.0], grip + [0, 0, 2.3], .024, .016, bois), tube(grip + [0, 0, 2.3], grip + [0, 0, 2.42], .034, .040, fer), tube(grip + [0, 0, 2.42], grip + [0, 0, 2.74], .040, .002, fer),
		nappe(grip + [0, 0, 2.25], grip + [0, -.42, 2.25], grip + [0, -.06, 1.25], grip + [0, -.30, 1.35], 2, 5, etoffe + [FANION]),
		nappe(h + [-.24, 0, 0], h + [.24, 0, 0], h + [-.42, -.62, -1.15], h + [.42, -.62, -1.15], 4, 7, etoffe + [CAPE])] + housse(q)
	for a, b, f, w in pieces:
		t = np.r_[t, f + len(p)]
		p, c, s = np.r_[p, a], np.r_[c, b], np.r_[s, w]
	return p, c, t, s, grip


def ecrire_glb(nom, p, n, c, t, uv, uv2):
	blocs, vues, acces = b"", [], []
	for x, sorte, taille, cible in ((p, "<f4", "VEC3", 34962), (n, "<f4", "VEC3", 34962), (np.clip(c * 255 + .5, 0, 255), "u1", "VEC4", 34962), (uv, "<f4", "VEC2", 34962), (uv2, "<f4", "VEC2", 34962), (t.reshape(-1), "<u4", "SCALAR", 34963)):
		o = np.asarray(x).astype(sorte).tobytes()
		o += b"\0" * (-len(o) % 4)
		acces.append({"bufferView": len(vues), "componentType": {"<f4": 5126, "u1": 5121, "<u4": 5125}[sorte], "count": len(x), "type": taille})
		if sorte == "u1":
			acces[-1]["normalized"] = True
		vues.append({"buffer": 0, "byteOffset": len(blocs), "byteLength": len(o), "target": cible})
		blocs += o
	acces[0]["min"], acces[0]["max"] = p.min(0).tolist(), p.max(0).tolist()
	g = {"asset": {"version": "2.0", "generator": "cavalier.py"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
		"meshes": [{"name": nom, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2, "TEXCOORD_0": 3, "TEXCOORD_1": 4}, "indices": 5}]}],
		"buffers": [{"byteLength": len(blocs)}], "bufferViews": vues, "accessors": acces}
	j = json.dumps(g).encode()
	j += b" " * (-len(j) % 4)
	with open(os.path.join(SORTIE, nom + ".glb"), "wb") as f:
		f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(blocs)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(blocs), b"BIN\0") + blocs)


def ecrire_exr(chemin, image):
	"""Une image EXR en demi-précision, compressée (ZIP) : trois canaux, rien d'autre à installer."""
	h, l = image.shape[:2]
	lignes = image.astype("<f2")
	attribut = lambda nom, sorte, v: nom.encode() + b"\0" + sorte.encode() + b"\0" + struct.pack("<I", len(v)) + v
	boite = struct.pack("<4i", 0, 0, l - 1, h - 1)
	canaux = b"".join(k + b"\0" + struct.pack("<iI2i", 1, 0, 1, 1) for k in (b"B", b"G", b"R")) + b"\0"
	tete = struct.pack("<II", 20000630, 2) + attribut("channels", "chlist", canaux) + attribut("compression", "compression", b"\3") \
		+ attribut("dataWindow", "box2i", boite) + attribut("displayWindow", "box2i", boite) + attribut("lineOrder", "lineOrder", b"\0") \
		+ attribut("pixelAspectRatio", "float", struct.pack("<f", 1)) + attribut("screenWindowCenter", "v2f", struct.pack("<2f", 0, 0)) \
		+ attribut("screenWindowWidth", "float", struct.pack("<f", 1)) + b"\0"
	blocs = []
	for y in range(0, h, 16):
		brut = np.frombuffer(lignes[y:y + 16, :, ::-1].transpose(0, 2, 1).tobytes(), "u1").astype(int)
		b = np.r_[brut[0::2], brut[1::2]]
		b[1:] = (b[1:] - b[:-1] + 128) & 255
		serre = zlib.compress(b.astype("u1").tobytes(), 9)
		serre = serre if len(serre) < len(brut) else brut.astype("u1").tobytes()
		blocs.append(struct.pack("<iI", y, len(serre)) + serre)
	ou, debuts = len(tete) + 8 * len(blocs), []
	for b in blocs:
		debuts.append(struct.pack("<Q", ou))
		ou += len(b)
	with open(chemin, "wb") as f:
		f.write(tete + b"".join(debuts) + b"".join(blocs))


def apercu(chemin, prises, c, t):
	"""Un dessin sans Blender ni carte graphique, pour voir si tout est en place."""
	h, l, planche = 420, 560, []
	for q, cote in prises:
		im, z = np.full((h, l, 3), .72), np.full((h, l), -1e9)
		x = -q[:, 2] * 95 + l / 2 + 30 if cote else q[:, 0] * 95 + l / 2
		y, prof = h - 25 - q[:, 1] * 120, (q[:, 0] if cote else q[:, 2])
		k = np.cross(q[t[:, 1]] - q[t[:, 0]], q[t[:, 2]] - q[t[:, 0]])
		lum = .35 + .65 * np.abs(k @ [.5, .7, .5]) / (np.linalg.norm(k, axis=1) + 1e-9)
		for f, e in zip(t, lum):
			a = (x[f[1]] - x[f[0]]) * (y[f[2]] - y[f[0]]) - (x[f[2]] - x[f[0]]) * (y[f[1]] - y[f[0]])
			x0, x1, y0, y1 = max(int(x[f].min()), 0), min(int(x[f].max()) + 2, l), max(int(y[f].min()), 0), min(int(y[f].max()) + 2, h)
			if abs(a) < 1e-6 or x0 >= x1 or y0 >= y1:
				continue
			u, v = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
			b = ((u - x[f[0]]) * (y[f[2]] - y[f[0]]) - (x[f[2]] - x[f[0]]) * (v - y[f[0]])) / a
			g = ((x[f[1]] - x[f[0]]) * (v - y[f[0]]) - (u - x[f[0]]) * (y[f[1]] - y[f[0]])) / a
			ou = prof[f[0]] * (1 - b - g) + prof[f[1]] * b + prof[f[2]] * g
			d = (b >= 0) & (g >= 0) & (b + g <= 1) & (ou > z[y0:y1, x0:x1])
			z[y0:y1, x0:x1][d] = ou[d]
			im[y0:y1, x0:x1][d] = np.clip(c[f[0], :3] * 2.2, 0, 1) ** .45 * e
		planche.append(im)
	Image.fromarray((np.concatenate([np.concatenate(planche[k:k + 3], 1) for k in range(0, len(planche), 3)]) * 255).astype("uint8")).save(chemin, quality=88)


def main():
	source = sys.argv[1]
	os.makedirs(SORTIE, exist_ok=True)
	g = Glb(os.path.join(source, "model.glb"))
	prim, skin = g.j["meshes"][0]["primitives"][0], g.j["skins"][0]
	repos = monde(g, {i: local(n) for i, n in enumerate(g.j["nodes"])})
	tc, cc = g.lire(prim["indices"], True).astype(int).reshape(-1, 3), g.couleurs(prim)
	q0, n0 = peau(g, repos, prim, skin)
	for x in np.unique(np.round(cc, 1), axis=0):
		k = np.abs(cc - x).max(1) < .08
		if k.any():
			print("couleur", x, k.sum(), "de", q0[k].min(0).round(2), "à", q0[k].max(0).round(2))
	clarte = cc.mean(1)
	robe = np.where(clarte > np.median(clarte) * .75, 1.0, .22)           # crins, sabots et yeux restent sombres
	robe *= np.clip(.40 + q0[:, 1] * .70, .40, 1.0)                       # les jambes plus foncées que le corps
	cc = np.c_[np.tile(robe[:, None], (1, 3)), np.full(len(q0), ROBE)]
	# Le chanfrein : une plaque d'acier sur le devant de la tête.
	js, ws = g.lire(prim["attributes"]["JOINTS_0"], True).astype(int), g.lire(prim["attributes"]["WEIGHTS_0"])
	poids = (ws * (np.array(skin["joints"])[js] == g.noms.index(TETE))).sum(1)
	cc[(poids > .5) & (n0 @ [0, .55, .83] > .25) & (q0[:, 1] < 1.86)] = [.20, .20, .21, HOMME]
	p, n, c, t, main_, cou = cavalier()
	infos, poses, debut = {"gestes": {}, "large": LARGE}, [], 0
	for nom, (fichier, combien) in GESTES.items():
		W, duree = gestes_de(g, os.path.join(source, fichier + ".glb"), combien)
		infos["gestes"][nom] = {"debut": debut, "images": combien, "duree_s": round(float(duree), 3)}
		poses += W
		debut += combien
	dos = g.noms.index(DOS)
	for version in ("pres", "loin"):
		hp, hn, hc, ht = (p, n, c, t) if version == "pres" else alleger(p, n, c, t, 620)
		avant = len(hp)
		hp, hc, ht, souple, grip = equiper(hp, hc, ht, main_, cou, q0)
		hn = np.r_[hn, normales(hp, ht)[avant:]]
		points = len(q0) + len(hp)
		lignes = -(-(points + 1) // LARGE)
		image, vues = np.zeros((lignes * 2 * len(poses), LARGE, 3), np.float32), []
		for k, W in enumerate(poses):
			a, b = peau(g, W, prim, skin)
			M = W[dos] @ np.linalg.inv(repos[dos])
			x = np.r_[a, hp @ M[:3, :3].T + M[:3, 3], [M[:3, :3] @ grip + M[:3, 3]]]  # le dernier point : la main, où la lance tourne
			y = np.r_[b, hn @ M[:3, :3].T, [[0, 1, 0]]]
			for d, v in ((0, x), (1, y)):
				bloc = np.zeros((lignes * LARGE, 3), np.float32)
				bloc[:len(v)] = v
				image[(2 * k + d) * lignes:(2 * k + d + 1) * lignes] = bloc.reshape(lignes, LARGE, 3)
			vues.append(x)
		ecrire_exr(os.path.join(DONNEES, "cavaliers_%s.exr" % version), image)
		k = np.arange(points)
		tout_t, tout_c = np.r_[tc, ht + len(q0)], np.r_[cc, hc]
		ecrire_glb(version, np.r_[q0, hp], np.r_[n0, hn], tout_c, tout_t, np.c_[np.zeros(points), np.r_[np.zeros(len(q0)), souple]],
			np.c_[(k % LARGE + .5) / LARGE, (k // LARGE + .5) / lignes])
		infos[version] = {"points": points, "lignes": lignes, "triangles": len(tout_t)}
		print(version, infos[version], image.shape)
		if len(sys.argv) > 2:
			vrai = np.where(tout_c[:, 3:] == ROBE, tout_c[:, :3] * [.10, .055, .03], tout_c[:, :3])
			apercu(os.path.join(sys.argv[2], version + ".jpg"), [(vues[i][:-1], cote) for i, cote in ((0, 1), (3, 1), (6, 1), (9, 1), (0, 0), (21, 1))], vrai, tout_t)
	with open(os.path.join(DONNEES, "cavaliers.json"), "w") as f:
		json.dump(infos, f, indent="\t")


if __name__ == "__main__":
	main()
