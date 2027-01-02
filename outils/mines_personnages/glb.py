"""Lire et écrire un .glb avec numpy seul, et poser ses os comme le ferait Godot.

Blender réoriente les os à l'ouverture, et il en déforme certains. Ici, rien n'est réorienté :
les matrices viennent du fichier. Les fichiers téléchargés sont seulement lus.
"""

import json
import struct

import numpy as np

TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
TAILLES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# --- Matrices et rotations (x, y, z, w) ---------------------------------------------------

def matrices(t, r, s):
	"""Des positions, rotations et échelles vers des matrices 4 x 4. Accepte des tableaux."""
	t, r, s = (np.asarray(v, np.float64) for v in (t, r, s))
	x, y, z, w = np.moveaxis(r / np.linalg.norm(r, axis=-1, keepdims=True), -1, 0)
	m = np.zeros(t.shape[:-1] + (4, 4))
	m[..., 0, 0], m[..., 0, 1], m[..., 0, 2] = 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)
	m[..., 1, 0], m[..., 1, 1], m[..., 1, 2] = 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)
	m[..., 2, 0], m[..., 2, 1], m[..., 2, 2] = 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)
	m[..., :3, :3] *= s[..., None, :]
	m[..., :3, 3] = t
	m[..., 3, 3] = 1.0
	return m


def rotation(m):
	"""Rotations pures 3 x 3 vers (x, y, z, w), w positif."""
	m = np.asarray(m, np.float64)
	k = np.zeros(m.shape[:-2] + (4, 4))
	xx, yy, zz = m[..., 0, 0], m[..., 1, 1], m[..., 2, 2]
	k[..., 0, 0], k[..., 1, 1], k[..., 2, 2], k[..., 3, 3] = xx - yy - zz, yy - xx - zz, zz - xx - yy, xx + yy + zz
	k[..., 1, 0] = k[..., 0, 1] = m[..., 1, 0] + m[..., 0, 1]
	k[..., 2, 0] = k[..., 0, 2] = m[..., 2, 0] + m[..., 0, 2]
	k[..., 2, 1] = k[..., 1, 2] = m[..., 2, 1] + m[..., 1, 2]
	k[..., 3, 0] = k[..., 0, 3] = m[..., 2, 1] - m[..., 1, 2]
	k[..., 3, 1] = k[..., 1, 3] = m[..., 0, 2] - m[..., 2, 0]
	k[..., 3, 2] = k[..., 2, 3] = m[..., 1, 0] - m[..., 0, 1]
	q = np.linalg.eigh(k)[1][..., -1]
	return q * np.where(q[..., 3:] < 0, -1.0, 1.0)


def decomposer(m):
	"""Position, rotation, échelle. La déformation en biais, s'il y en a, est perdue."""
	s = np.linalg.norm(m[..., :3, :3], axis=-2)
	r = m[..., :3, :3] / np.maximum(s[..., None, :], 1e-12)
	u, _, v = np.linalg.svd(r)
	return m[..., :3, 3].copy(), rotation(u @ v), s


def tourner(axe, degres):
	a = np.radians(degres) / 2
	axe = np.asarray(axe, np.float64)
	return np.append(axe / np.linalg.norm(axe) * np.sin(a), np.cos(a))


def rot4(axe, degres):
	return matrices(np.zeros(3), tourner(axe, degres), np.ones(3))


def quat_fois(a, b):
	ax, ay, az, aw = np.moveaxis(np.asarray(a, np.float64), -1, 0)
	bx, by, bz, bw = np.moveaxis(np.asarray(b, np.float64), -1, 0)
	return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


def melanger(a, b, part):
	"""D'une rotation à l'autre par le plus court chemin."""
	b = np.where((a * b).sum(-1, keepdims=True) < 0, -b, b)
	cos = np.clip((a * b).sum(-1, keepdims=True), -1, 1)
	angle = np.arccos(cos)
	sin = np.sin(angle)
	droit = sin < 1e-5
	sur = np.where(droit, 1.0, sin)
	q = np.where(droit, a + (b - a) * part, a * np.sin((1 - part) * angle) / sur + b * np.sin(part * angle) / sur)
	return q / np.linalg.norm(q, axis=-1, keepdims=True)


# --- Lire ------------------------------------------------------------------------------------

class Fichier:
	def __init__(self, chemin):
		octets = open(chemin, "rb").read()
		n = struct.unpack("<I", octets[12:16])[0]
		self.j = json.loads(octets[20:20 + n])
		self.bin = octets[28 + n:]
		self.noeuds = self.j["nodes"]
		self.parent = {c: i for i, x in enumerate(self.noeuds) for c in x.get("children", [])}
		self.ordre = []
		pile = [i for i in range(len(self.noeuds)) if i not in self.parent]
		while pile:
			i = pile.pop()
			self.ordre.append(i)
			pile.extend(self.noeuds[i].get("children", []))
		self.repos = [self._repos(x) for x in self.noeuds]
		self.gestes = {a["name"]: self._geste(a) for a in self.j.get("animations", [])}

	def noms(self):
		return [x.get("name", "") for x in self.noeuds]

	def noeud(self, nom):
		return self.noms().index(nom)

	def lire(self, i):
		a = self.j["accessors"][i]
		c, genre = TAILLES[a["type"]], TYPES[a["componentType"]]
		if "bufferView" not in a:
			return np.zeros((a["count"], c), genre)
		assert "sparse" not in a
		v = self.j["bufferViews"][a["bufferView"]]
		debut = v.get("byteOffset", 0) + a.get("byteOffset", 0)
		pas = v.get("byteStride", 0) or c * np.dtype(genre).itemsize
		brut = np.frombuffer(self.bin, np.uint8, pas * (a["count"] - 1) + c * np.dtype(genre).itemsize, debut)
		tout = np.lib.stride_tricks.as_strided(brut, (a["count"], c * np.dtype(genre).itemsize), (pas, 1))
		tout = np.ascontiguousarray(tout).view(genre).reshape(a["count"], c)
		if a.get("normalized"):
			tout = tout.astype(np.float32) / np.iinfo(genre).max
		return tout

	def image(self, i):
		v = self.j["bufferViews"][self.j["images"][i]["bufferView"]]
		o = v.get("byteOffset", 0)
		return self.bin[o:o + v["byteLength"]]

	@staticmethod
	def _repos(x):
		if "matrix" in x:
			return decomposer(np.array(x["matrix"], np.float64).reshape(4, 4).T)
		return (np.array(x.get("translation", (0, 0, 0)), np.float64), np.array(x.get("rotation", (0, 0, 0, 1)), np.float64),
			np.array(x.get("scale", (1, 1, 1)), np.float64))

	def _geste(self, a):
		pistes = []
		for c in a["channels"]:
			e = a["samplers"][c["sampler"]]
			assert e.get("interpolation", "LINEAR") in ("LINEAR", "STEP")
			pistes.append((c["target"]["node"], c["target"]["path"], self.lire(e["input"])[:, 0].astype(np.float64),
				self.lire(e["output"]).astype(np.float64)))
		return pistes

	def bornes_du_geste(self, nom):
		temps = [p[2] for p in self.gestes[nom]]
		return min(t[0] for t in temps), max(t[-1] for t in temps)

	def locales(self, geste, temps):
		"""[temps, noeud, 4, 4] : chaque noeud par rapport à son parent."""
		temps = np.asarray(temps, np.float64)
		t, r, s = (np.repeat(np.stack([x[i] for x in self.repos])[None], len(temps), 0) for i in range(3))
		for noeud, quoi, cles, valeurs in self.gestes[geste] if geste else []:
			if quoi == "weights":
				continue
			i = np.clip(np.searchsorted(cles, temps, "right") - 1, 0, max(len(cles) - 2, 0))
			j = np.minimum(i + 1, len(cles) - 1)
			part = np.clip((temps - cles[i]) / np.maximum(cles[j] - cles[i], 1e-9), 0, 1)[:, None]
			if quoi == "rotation":
				r[:, noeud] = melanger(valeurs[i], valeurs[j], part)
			else:
				(t if quoi == "translation" else s)[:, noeud] = valeurs[i] * (1 - part) + valeurs[j] * part
		return matrices(t, r, s)

	def poids_de_forme(self, geste, temps, noeud):
		"""Les déformations du visage, si le geste en a."""
		for n, quoi, cles, valeurs in self.gestes[geste] if geste else []:
			if n == noeud and quoi == "weights":
				v = valeurs.reshape(len(cles), -1)
				return np.stack([np.interp(temps, cles, v[:, k]) for k in range(v.shape[1])], 1)
		return None

	def mondes(self, geste=None, temps=(0.0,)):
		"""[temps, noeud, 4, 4] : chaque noeud dans le monde du fichier."""
		m = self.locales(geste, temps)
		for i in self.ordre:
			if i in self.parent:
				m[:, i] = m[:, self.parent[i]] @ m[:, i]
		return m

	def mailles(self):
		"""Chaque morceau : son noeud, sa peau, ses points."""
		for i, x in enumerate(self.noeuds):
			if "mesh" not in x:
				continue
			for p in self.j["meshes"][x["mesh"]]["primitives"]:
				a = {k: self.lire(v) for k, v in p["attributes"].items()}
				faces = self.lire(p["indices"]).reshape(-1, 3).astype(np.int64)
				formes = [{k: self.lire(v) for k, v in c.items()} for c in p.get("targets", [])]
				yield {"noeud": i, "nom": self.j["meshes"][x["mesh"]].get("name", ""), "peau": x.get("skin"), "matiere": p.get("material"),
					"a": a, "faces": faces, "formes": formes}

	def peau(self, i):
		p = self.j["skins"][i]
		inverses = self.lire(p["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(np.float64)
		return p["joints"], inverses


# --- Écrire ------------------------------------------------------------------------------------

class Ecrivain:
	def __init__(self):
		self.j = {"asset": {"version": "2.0", "generator": "mon-jeu, outils/mines_personnages"}, "scene": 0, "scenes": [{"nodes": [0]}],
			"nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "buffers": []}
		self.bin = bytearray()

	def vue(self, octets, cible=None):
		while len(self.bin) % 4:
			self.bin.append(0)
		v = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(octets)}
		if cible:
			v["target"] = cible
		self.bin += octets
		self.j["bufferViews"].append(v)
		return len(self.j["bufferViews"]) - 1

	def valeurs(self, tableau, genre, bornes=False, cible=None, norme=False):
		tableau = np.asarray(tableau)
		code = {v: k for k, v in TYPES.items()}[tableau.dtype.type]
		a = {"bufferView": self.vue(tableau.tobytes(), cible), "componentType": code, "count": len(tableau), "type": genre}
		if norme:
			a["normalized"] = True
		if bornes:
			plat = tableau.reshape(len(tableau), -1)
			a["min"], a["max"] = plat.min(0).tolist(), plat.max(0).tolist()
		self.j["accessors"].append(a)
		return len(self.j["accessors"]) - 1

	def ajouter(self, liste, chose):
		self.j.setdefault(liste, []).append(chose)
		return len(self.j[liste]) - 1

	def fermer(self, chemin):
		while len(self.bin) % 4:
			self.bin.append(0)
		self.j["buffers"] = [{"byteLength": len(self.bin)}]
		texte = json.dumps(self.j, ensure_ascii=False, separators=(",", ":")).encode()
		texte += b" " * (-len(texte) % 4)
		with open(chemin, "wb") as f:
			f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(self.bin)))
			f.write(struct.pack("<I4s", len(texte), b"JSON") + texte)
			f.write(struct.pack("<I4s", len(self.bin), b"BIN\0") + bytes(self.bin))
