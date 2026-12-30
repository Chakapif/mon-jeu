"""foule_squelettes.py : les premiers rangs de l'armée, tirés des squelettes du jeu (assets/creatures/squelettes).

    python3 outils/grand_siege/foule_squelettes.py        (bpy, numpy et PIL)

Écrit assets/grand_siege/foule_pres_*.glb, puis relancer foule_image.py pour les rangs du fond. Le maillage
« Loin » du squelette est pris debout, arme en main, sans ses os, puis simplifié : foule.gdshader le place et
le fait marcher. Couleurs de points : sa peau, lue dans son image ; l'alpha à 0 sur ce qu'il tient (l'arme
monte et descend quand l'armée frappe le sol). Points partagés entre facettes : pas plus de points qu'avant.
"""
import io
import json
import os
import struct

import bpy  # avant bmesh et numpy
import numpy as np
from PIL import Image

RACINE = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
MODELES = os.path.join(RACINE, "assets/creatures/squelettes")
SORTIE = os.path.join(RACINE, "assets/grand_siege")
TYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
COMBIEN = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
TETE, CORPS, TENU = 230, 800, 120  # triangles voulus : la tête, le corps, ce que porte chaque main
BRAS = 32                   # degrés : au repos ils écartent les bras ; dans un rang serré, non
AU_BOUCLIER = 6             # degrés : le bras qui le porte reste devant
CLARTE = 1.35               # de loin et la nuit, le brun de leur peau se perdrait
# sortie : modèle, geste, sa lance à la place de son arme
SOLDATS = {
	"foule_pres_a": ("squelette-epee", "Idle", True),
	"foule_pres_b": ("squelette-bouclier", "Idle", False),
	"foule_pres_c": ("squelette-hache", "Idle", False),
}


class Glb:
	def __init__(self, nom):
		b = open(os.path.join(MODELES, nom + ".glb"), "rb").read()
		n = struct.unpack("<I", b[12:16])[0]
		self.j, self.b = json.loads(b[20:20 + n]), b[28 + n:]

	def lire(self, k):
		a = self.j["accessors"][k]
		v = self.j["bufferViews"][a["bufferView"]]
		t, c = np.dtype(TYPES[a["componentType"]]), COMBIEN[a["type"]]
		pas = v.get("byteStride", t.itemsize * c)
		d = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		x = np.stack([np.frombuffer(self.b, t, c, d + i * pas) for i in range(a["count"])])
		return x / np.iinfo(t).max if a.get("normalized") else x

	def image(self, matiere):
		t = self.j["textures"][self.j["materials"][matiere]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
		s = t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))
		v = self.j["bufferViews"][self.j["images"][s]["bufferView"]]
		return Image.open(io.BytesIO(self.b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGBA")

	def poses(self, geste, gauche):
		"""La place de chaque os au début du geste."""
		noeuds = [dict(n) for n in self.j["nodes"]]
		for c in next(a for a in self.j["animations"] if a["name"] == geste)["channels"]:
			s = next(a for a in self.j["animations"] if a["name"] == geste)["samplers"][c["sampler"]]
			noeuds[c["target"]["node"]][c["target"]["path"]] = self.lire(s["output"])[0].tolist()
		monde = {}

		def descendre(i, parent):
			n = noeuds[i]
			if "matrix" in n:
				m = np.array(n["matrix"], float).reshape(4, 4).T
			else:
				x, y, z, w = n.get("rotation", (0, 0, 0, 1))
				r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
					[2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
					[2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
				m = np.eye(4)
				m[:3, :3] = r * np.array(n.get("scale", (1, 1, 1)), float)
				m[:3, 3] = n.get("translation", (0, 0, 0))
			monde[i] = parent @ m
			if n.get("name", "").startswith("upperarm"):
				a = np.radians(BRAS if n["name"].endswith(".r") else -gauche)
				t = np.eye(4)
				t[:2, :2] = [[np.cos(a), -np.sin(a)], [np.sin(a), np.cos(a)]]
				ici = monde[i][:3, 3].copy()
				t[:3, 3] = ici - t[:3, :3] @ ici
				monde[i] = t @ monde[i]
			for e in n.get("children", []):
				descendre(e, monde[i])

		for i in self.j["scenes"][self.j.get("scene", 0)]["nodes"]:
			descendre(i, np.eye(4))
		return monde


def debout(nom, geste):
	"""Points, triangles, couleurs (lumière réelle) et ce qui est tenu, dans la pose du geste."""
	g = Glb(nom)
	noeud = next(n for n in g.j["nodes"] if n.get("name") == "Loin")
	p = g.j["meshes"][noeud["mesh"]]["primitives"][0]
	a = p["attributes"]
	points, uv = g.lire(a["POSITION"]).astype(float), g.lire(a["TEXCOORD_0"]).astype(float)
	os_, poids = g.lire(a["JOINTS_0"]).astype(int), g.lire(a["WEIGHTS_0"]).astype(float)
	faces = g.lire(p["indices"]).reshape(-1, 3).astype(int)
	peau = g.j["skins"][noeud["skin"]]
	inverses = g.lire(peau["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
	monde = g.poses(geste, AU_BOUCLIER if any(n.get("name") == "Bouclier" for n in g.j["nodes"]) else BRAS)
	matrices = np.stack([monde[n] @ inverses[k] for k, n in enumerate(peau["joints"])])
	poids = poids / poids.sum(1, keepdims=True)
	homogene = np.column_stack([points, np.ones(len(points))])
	points = np.einsum("vk,vkij,vj->vi", poids, matrices[os_], homogene)[:, :3]
	# loin.py range d'abord ce qu'il porte : tout ce qui ne suit que ses mains, au début.
	noms = [g.j["nodes"][n].get("name", "") for n in peau["joints"]]
	parts = np.stack([(poids * (os_ == noms.index(m))).sum(1) for m in ("hand.r", "hand.l")], 1)
	fin = int(np.argmin(parts.max(1) > .999))
	tenu = np.zeros(len(points), int)  # 0 : son corps ; 1 : sa main droite ; 2 : la gauche
	tenu[:fin] = 1 + parts[:fin].argmax(1)
	tete = (poids * (os_ == noms.index("head"))).sum(1) > .5
	image = np.asarray(g.image(p["material"]).resize((256, 256), Image.BOX), float) / 255
	y, x = np.clip((uv[:, 1] % 1) * 256, 0, 255).astype(int), np.clip((uv[:, 0] % 1) * 256, 0, 255).astype(int)
	couleurs = np.where(image[y, x, :3] <= .04045, image[y, x, :3] / 12.92, ((image[y, x, :3] + .055) / 1.055) ** 2.4)
	droite = next(n for n in peau["joints"] if g.j["nodes"][n]["name"] == "handslot.r")
	return points, faces, couleurs, tenu, tete, monde[droite][:3, 3]


def simplifier(points, faces, couleurs, voulu):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	_, un, q = np.unique(np.round(points, 4), axis=0, return_index=True, return_inverse=True)
	f = q.ravel()[faces]
	f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
	garde, f = np.unique(f, return_inverse=True)  # les points des autres morceaux ne partent pas
	un, f = un[garde], f.reshape(-1, 3)
	for ecart in (0, .006, .010, .015, .021, .028):  # la peau en lambeaux se soude de proche en proche
		me = bpy.data.meshes.new("soldat")
		me.from_pydata(points[un].tolist(), [], f.tolist())
		me.color_attributes.new("peau", "FLOAT_COLOR", "POINT").data.foreach_set(
			"color", np.column_stack([couleurs[un], np.ones(len(un))]).ravel())
		ob = bpy.data.objects.new("soldat", me)
		bpy.context.scene.collection.objects.link(ob)
		if ecart:
			s = ob.modifiers.new("soude", "WELD")
			s.merge_threshold = ecart
		m = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
		m.calc_loop_triangles()
		d = ob.modifiers.new("moins", "DECIMATE")
		d.use_collapse_triangulate = True
		d.ratio = min(1.0, voulu / len(m.loop_triangles))
		m = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
		m.calc_loop_triangles()
		if len(m.loop_triangles) <= voulu * 1.15:
			break
	p = np.array([v.co for v in m.vertices])
	n = np.array([v.normal for v in m.vertices])
	c = np.array([x.color for x in m.color_attributes["peau"].data])[:, :3]
	return p, n, c, np.array([t.vertices[:] for t in m.loop_triangles])


def lance(main):
	"""Une hampe à quatre faces et un fer en losange, plantés dans la main."""
	x, _, z = main
	p, f, c = [], [], []
	for y, r, teinte in ((.05, .020, (.10, .075, .055)), (2.70, .017, (.10, .075, .055))):
		p += [(x + r, y, z), (x, y, z + r), (x - r, y, z), (x, y, z - r)]
		c += [teinte] * 4
	for k in range(4):
		a, b = k, (k + 1) % 4
		f += [(a, a + 4, b), (b, a + 4, b + 4)]
	d, fer = len(p), (.20, .205, .21)
	p += [(x, 2.66, z), (x + .055, 2.82, z), (x, 2.82, z + .014), (x - .055, 2.82, z), (x, 2.82, z - .014), (x, 3.10, z)]
	c += [fer] * 6
	for k in range(4):
		a, b = d + 1 + k, d + 1 + (k + 1) % 4
		f += [(d, a, b), (d + 5, b, a)]
	p, f = np.array(p, float), np.array(f)
	n = np.zeros_like(p)
	for t in f:
		v = np.cross(p[t[1]] - p[t[0]], p[t[2]] - p[t[0]])
		for k in t:
			n[k] += v
	dehors = p - np.array([x, 0, z]) * [1, 0, 1] - np.column_stack([np.zeros(len(p)), p[:, 1], np.zeros(len(p))])
	if (n * dehors).sum() < 0:
		n, f = -n, f[:, ::-1]
	return p, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9), np.array(c), f


def ecrire(nom, morceaux):
	p, n, c, i, d = [], [], [], [], 0
	for (q, m, t, f), tenu in morceaux:
		p.append(q)
		n.append(m)
		bas = .60 + .40 * np.clip(q[:, 1:2] / 1.1, 0, 1)  # plus sombre vers le bas : la boue
		c.append(np.column_stack([np.clip(t * bas * CLARTE, 0, 1), np.full(len(q), 0.0 if tenu else 1.0)]))
		i.append(f + d)
		d += len(q)
	p, n = np.concatenate(p).astype("<f4"), np.concatenate(n).astype("<f4")
	c, i = (np.concatenate(c) * 255 + .5).astype("u1"), np.concatenate(i).astype("<u2").ravel()
	blocs, vues, ou = b"", [], 0
	for t, cible in ((p, 34962), (n, 34962), (c, 34962), (i, 34963)):
		o = t.tobytes()
		o += b"\0" * (-len(o) % 4)
		vues.append({"buffer": 0, "byteOffset": ou, "byteLength": len(o), "target": cible})
		blocs, ou = blocs + o, ou + len(o)
	acces = [{"bufferView": 0, "componentType": 5126, "count": len(p), "type": "VEC3", "min": p.min(0).tolist(), "max": p.max(0).tolist()},
		{"bufferView": 1, "componentType": 5126, "count": len(p), "type": "VEC3"},
		{"bufferView": 2, "componentType": 5121, "normalized": True, "count": len(p), "type": "VEC4"},
		{"bufferView": 3, "componentType": 5123, "count": len(i), "type": "SCALAR"}]
	j = json.dumps({"asset": {"version": "2.0", "generator": "foule_squelettes.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
		"nodes": [{"mesh": 0, "name": nom}], "meshes": [{"name": nom, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2}, "indices": 3}]}],
		"buffers": [{"byteLength": len(blocs)}], "bufferViews": vues, "accessors": acces}).encode()
	j += b" " * (-len(j) % 4)
	with open(os.path.join(SORTIE, nom + ".glb"), "wb") as f:
		f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(blocs)) + struct.pack("<I4s", len(j), b"JSON") + j
			+ struct.pack("<I4s", len(blocs), b"BIN\0") + blocs)
	print("%-14s %4d triangles, %4d points, de %.2f à %.2f m" % (nom, len(i) // 3, len(p), p[:, 1].min(), p[:, 1].max()))


if __name__ == "__main__":
	for nom, (modele, geste, sa_lance) in SOLDATS.items():
		points, faces, couleurs, tenu, tete, main = debout(modele, geste)
		sol = points[tenu == 0, 1].min()
		points[:, 1] -= sol  # les pieds à zéro
		main = main - [0, sol, 0]
		arme = tenu[faces].max(1)
		crane = tete[faces].all(1)
		morceaux = [(simplifier(points, faces[crane], couleurs, TETE), False), (simplifier(points, faces[(arme == 0) & ~crane], couleurs, CORPS), False)]
		# Ses deux mains à part : une épée et un bouclier ne se simplifient pas pareil.
		for cote in (1, 2):
			f = faces[arme == cote]
			if len(f) == 0 or (sa_lance and cote == 1):
				continue
			morceaux.append((simplifier(points, f, couleurs, TENU), True))
		if sa_lance:
			morceaux.append((lance(main), True))
		ecrire(nom, morceaux)
