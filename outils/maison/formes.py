"""formes.py : les briques de fabriquer.py (poutres, pierres, enduit), en Python et numpy.

Repère de Godot : x, y vers le haut, z ; mesures en mètres. Une Piece reçoit des grilles
de points ; finir() calcule les normales, assombrit les creux une fois pour toutes dans
les couleurs de points, et ecrire() en fait un .glb. Sans « habits », les images ne sont
pas dans le fichier : chaque matière porte seulement son nom (voir scripts/habits_maison.gd).
"""
import io
import json
import struct

import numpy as np


class Hasard(np.random.Generator):
	def __init__(self, graine):
		super().__init__(np.random.PCG64(graine))

	def entre(self, a, b):
		return float(self.uniform(a, b))


def _hache(i):
	i = i.astype(np.uint32)
	i = (i ^ (i >> 13)) * np.uint32(1274126177)
	return ((i ^ (i >> 16)) & 0xFFFFFF) / float(0xFFFFFF) * 2 - 1


def bruit(p, taille=1.0, graine=0):
	"""Bosses douces de -1 à 1, de la taille donnée."""
	q = np.asarray(p, float) / taille + graine * 17.31
	b = np.floor(q).astype(np.int64)
	f = q - b
	f = f * f * (3 - 2 * f)
	r = 0
	with np.errstate(over="ignore"):
		for k in range(8):
			d = np.array([k & 1, k >> 1 & 1, k >> 2])
			c = b + d
			h = _hache((c[..., 0] * 374761393 + c[..., 1] * 668265263 + c[..., 2] * 2147483647 + graine * 974711) & 0xFFFFFFFF)
			r = r + h * np.prod(np.where(d, f, 1 - f), axis=-1)
	return r


def bosses(p, taille, graine=0):
	return np.stack([bruit(p, taille, graine + k * 101) for k in range(3)], -1)


def repere(axe, vers):
	"""Trois axes : le premier suit axe, le troisième est au plus près de vers."""
	a = np.asarray(axe, float) / np.linalg.norm(axe)
	n = np.asarray(vers, float) - a * np.dot(a, vers)
	if np.linalg.norm(n) < 1e-6:  # vers est le long de l'axe : n'importe quel autre côté
		n = np.cross(a, (0.0, 1.0, 0.0) if abs(a[1]) < 0.9 else (1.0, 0.0, 0.0))
	n /= np.linalg.norm(n)
	return a, np.cross(n, a), n


class Piece:
	def __init__(self, nom, graine=1):
		self.nom = nom
		self.h = Hasard(graine)
		self.morceaux = []  # (matière, points, uv, triangles, ton)
		self.ombres = []    # triangles qui font de l'ombre sans être dessinés

	def grille(self, matiere, P, UV, ton=1.0, retourner=False, boucle=False):
		"""P : points [n, m, 3] ; UV : [n, m, 2] ; ton : nombre, ou [n, m]. boucle : le
		dernier rang de m est le premier (cylindre), ses normales sont mises en commun."""
		n, m = P.shape[:2]
		i = np.arange(n * m).reshape(n, m)
		a, b, c, d = i[:-1, :-1].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel(), i[:-1, 1:].ravel()
		T = np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])
		if retourner:
			T = T[:, ::-1]
		self.morceaux.append((matiere, P.reshape(-1, 3).astype(float), UV.reshape(-1, 2).astype(float), T,
			np.broadcast_to(np.asarray(ton, float), (n, m)).ravel().copy(), boucle and (n, m)))

	def plaque(self, matiere, coin, u, v, nu, nv, uv0=(0, 0), relief=None, ton=1.0, tourne_uv=False):
		"""Un rectangle : coin, puis ses deux côtés u et v ; il regarde vers u x v.
		relief(P) : de combien chaque point avance vers l'avant."""
		u, v, coin = np.asarray(u, float), np.asarray(v, float), np.asarray(coin, float)
		s, t = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1), indexing="ij")
		P = coin + s[..., None] * u + t[..., None] * v
		N = np.cross(u, v)
		N /= np.linalg.norm(N)
		UV = np.stack([s * np.linalg.norm(u), -t * np.linalg.norm(v)], -1)
		if tourne_uv:
			UV = UV[..., ::-1]
		if callable(ton):
			ton = ton(P)
		if relief is not None:
			P = P + N * relief(P)[..., None]
		self.grille(matiere, P, UV + np.asarray(uv0), ton)

	def poutre(self, matiere, a, b, large, epais, vers=(0, 0, 1), ton=None, arete=0.025, tordu=0.012, bouts=True,
			pas=0.45, uv0=None):
		"""Une poutre équarrie à la hache, de a à b. large : en travers ; epais : le long de vers."""
		a, b = np.asarray(a, float), np.asarray(b, float)
		long = np.linalg.norm(b - a)
		A, X, Z = repere(b - a, vers)
		n = max(1, round(long / pas))
		g = int(self.h.integers(1, 9999))
		L, E = large / 2, epais / 2
		c = min(arete, L * 0.6, E * 0.6)
		tour = [(-L, -E + c), (-L + c, -E), (L - c, -E), (L, -E + c), (L, E - c), (L - c, E), (-L + c, E), (-L, E - c), (-L, -E + c)]
		s = np.linspace(0, 1, n + 1)
		P = np.stack([a + (b - a) * s[:, None] + X * x + Z * z for x, z in tour], 1)
		milieu = a + (b - a) * s[:, None]
		P = P + bosses(P * [1, 1, 1], 0.55, g) * tordu + (bosses(milieu, 1.3, g + 7) * tordu * 1.3)[:, None]
		P[:, -1] = P[:, 0]
		pas_u = np.concatenate([[0], np.cumsum([np.hypot(tour[k + 1][0] - tour[k][0], tour[k + 1][1] - tour[k][1]) for k in range(8)])])
		u0, v0 = (self.h.entre(0, 3), self.h.entre(0, 3)) if uv0 is None else uv0
		UV = np.stack(np.broadcast_arrays(u0 + pas_u[None, :], v0 + s[:, None] * long), -1)
		t = self.h.entre(0.78, 1.08) if ton is None else ton
		self.grille(matiere, P, UV, t, retourner=True, boucle=True)
		if bouts:
			for bout, signe in ((0, -1), (-1, 1)):
				self._bout(matiere, P[bout, :8], A * signe, t * 0.8)

	def rondin(self, matiere, a, b, rayon, cotes=10, pas=0.5, ton=None, bosse=0.02, bouts=True, maigre=0.0, vers=(0, 0, 1)):
		"""Un tronc ou une perche ; maigre : ce que le bout b perd de rayon (part)."""
		a, b = np.asarray(a, float), np.asarray(b, float)
		long = np.linalg.norm(b - a)
		A, X, Z = repere(b - a, vers)
		n = max(1, round(long / pas))
		g = int(self.h.integers(1, 9999))
		s, w = np.linspace(0, 1, n + 1), np.linspace(0, 2 * np.pi, cotes + 1)
		R = rayon * (1 - maigre * s[:, None]) * np.ones(cotes + 1)
		dirs = X * np.cos(w)[:, None] + Z * np.sin(w)[:, None]
		milieu = a + (b - a) * s[:, None]
		R = R * (1 + bruit(milieu[:, None] * 1.0 + dirs * rayon * 2, 0.5, g) * bosse / max(rayon, 1e-3))
		P = milieu[:, None] + dirs * R[..., None] + (bosses(milieu, 0.9, g + 3) * bosse)[:, None]
		P[:, -1] = P[:, 0]
		UV = np.stack(np.broadcast_arrays(self.h.entre(0, 3) + w[None] * rayon, self.h.entre(0, 3) + s[:, None] * long), -1)
		t = self.h.entre(0.78, 1.08) if ton is None else ton
		self.grille(matiere, P, UV, t, retourner=True, boucle=True)
		if bouts:
			self._bout(matiere, P[0, :-1], -A, t * 0.85)
			self._bout(matiere, P[-1, :-1], A, t * 0.85)

	def _bout(self, matiere, tour, vers, ton):
		"""Ferme le bout d'une poutre par un éventail."""
		c = tour.mean(0)
		P = np.concatenate([[c], tour])
		n = len(tour)
		T = np.array([[0, 1 + k, 1 + (k + 1) % n] for k in range(n)])
		if np.dot(np.cross(P[1] - c, P[2] - c), vers) < 0:
			T = T[:, ::-1]
		_, X, Z = repere(vers, (0.3, 1, 0.2))
		self.morceaux.append((matiere, P, np.stack([(P - c) @ X, (P - c) @ Z], 1) + self.h.random(2), T,
			np.full(len(P), ton, float), False))

	def pierre(self, matiere, centre, taille, tourne=0.0, finesse=2, ronde=0.35, bosse=0.12, ton=None, faces="xXyYzZ", vrille=0.06):
		"""Un bloc brut, plus ou moins arrondi."""
		g = int(self.h.integers(1, 9999))
		D = np.asarray(taille, float) / 2
		t = self.h.entre(0.72, 1.12) if ton is None else ton
		uv0 = self.h.random(2) * 3
		ax, az = self.h.entre(-vrille, vrille), self.h.entre(-vrille, vrille)
		c, s = np.cos(tourne), np.sin(tourne)
		M = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]) @ np.array([[1, 0, 0], [0, 1, -ax], [0, ax, 1]]) @ np.array([[1, -az, 0], [az, 1, 0], [0, 0, 1]])
		k = np.linspace(-1, 1, finesse + 1)
		p, q = np.meshgrid(k, k, indexing="ij")
		o = np.ones_like(p)
		for f, (P, retourner) in {"X": ((o, p, q), False), "x": ((-o, p, q), True), "Y": ((p, o, q), True), "y": ((p, -o, q), False),
				"Z": ((p, q, o), False), "z": ((p, q, -o), True)}.items():
			if f not in faces:
				continue
			C = np.stack(P, -1).astype(float)
			S = C / np.linalg.norm(C, axis=-1, keepdims=True)
			C = C * (1 - ronde) + S * ronde * 1.25
			W = C * D * (1 + bruit(C * 1.0, 0.8, g)[..., None] * bosse * 1.6)
			W = W @ M.T + np.asarray(centre)
			axes = {"x": (2, 1), "y": (0, 2), "z": (0, 1)}[f.lower()]
			self.grille(matiere, W, np.stack([C[..., axes[0]] * D[axes[0]], -C[..., axes[1]] * D[axes[1]]], -1) + uv0, t, retourner)

	def ombre_boite(self, bas, haut):
		"""Un volume voisin (toit, poteau, terre) : il assombrit la pièce, sans être dedans."""
		(x, y, z), (X, Y, Z) = bas, haut
		p = np.array([[x, y, z], [X, y, z], [X, y, Z], [x, y, Z], [x, Y, z], [X, Y, z], [X, Y, Z], [x, Y, Z]], float)
		f = np.array([[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6], [0, 4, 5], [0, 5, 1], [1, 5, 6], [1, 6, 2], [2, 6, 7], [2, 7, 3], [3, 7, 4], [3, 4, 0]])
		self.ombres.append(p[f])

	# --- Finition ---------------------------------------------------------------

	def finir(self, portee=0.55, rayons=40, force=1.0, salir=None):
		"""Rend {matière: (points, normales, uv, couleurs, triangles)}."""
		tout = {}
		for matiere, P, UV, T, ton, boucle in self.morceaux:
			N = np.zeros_like(P)
			f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
			for k in range(3):
				np.add.at(N, T[:, k], f)
			if boucle:
				n, m = boucle
				N = N.reshape(n, m, 3)
				N[:, 0] = N[:, -1] = N[:, 0] + N[:, -1]
				N = N.reshape(-1, 3)
			N[np.linalg.norm(N, axis=1) < 1e-12] = (0, 1, 0)  # au bout d'une pointe
			N /= np.linalg.norm(N, axis=1, keepdims=True)
			tout.setdefault(matiere, []).append((P, N, UV, ton, T))
		plein = np.concatenate([P[T] for L in tout.values() for P, _, _, _, T in L] + self.ombres)
		rendu = {}
		for matiere, L in tout.items():
			decalages = np.cumsum([0] + [len(x[0]) for x in L[:-1]])
			P, N, UV, ton = (np.concatenate([x[k] for x in L]) for k in range(4))
			T = np.concatenate([x[4] + d for x, d in zip(L, decalages)])
			clair = 1 - (1 - eclairage(P, N, plein, portee, rayons)) * force
			C = np.repeat((clair * ton)[:, None], 3, 1)
			if salir is not None:
				C = C * salir(matiere, P, N, clair)
			rendu[matiere] = (P, N, UV, np.clip(C, 0, 1), T)
		return rendu


def eclairage(P, N, plein, portee, rayons, graine=5):
	"""Part du ciel que voit chaque point, à moins de « portee » mètres (de 0 à 1)."""
	h = Hasard(graine)
	r, w = np.sqrt((np.arange(rayons) + 0.5) / rayons), np.arange(rayons) * 2.399963 + h.entre(0, 6)
	local = np.stack([r * np.cos(w), r * np.sin(w), np.sqrt(1 - r * r)], 1)
	A, E1, E2 = plein[:, 0], plein[:, 1] - plein[:, 0], plein[:, 2] - plein[:, 0]
	bas, haut = plein.min(1), plein.max(1)
	vu = np.zeros(len(P))
	ordre = np.lexsort(np.floor(P / 0.4).T)
	for debut in range(0, len(P), 64):
		ids = ordre[debut:debut + 64]
		p, n = P[ids], N[ids]
		pres = np.all((haut > p.min(0) - portee) & (bas < p.max(0) + portee), 1)
		a, e1, e2 = A[pres], E1[pres], E2[pres]
		aide = np.where(np.abs(n[:, :1]) > 0.7, [[0, 1.0, 0]], [[1.0, 0, 0]])
		t = np.cross(n, aide)
		t /= np.linalg.norm(t, axis=1, keepdims=True)
		b = np.cross(n, t)
		D = local[None, :, :1] * t[:, None] + local[None, :, 1:2] * b[:, None] + local[None, :, 2:] * n[:, None]
		o = (p + n * 0.004)[:, None]
		pire = np.full(D.shape[:2], np.inf)
		for k in range(0, len(a), 512):
			ak, uk, vk = a[k:k + 512], e1[k:k + 512], e2[k:k + 512]
			q = np.cross(D[:, :, None], vk[None, None])
			det = (q * uk).sum(-1)
			with np.errstate(divide="ignore", invalid="ignore"):
				inv = 1 / det
				s = o[:, :, None] - ak
				u = (s * q).sum(-1) * inv
				r2 = np.cross(s, uk[None, None])
				v = (D[:, :, None] * r2).sum(-1) * inv
				d = (vk * r2).sum(-1) * inv
			touche = (u >= 0) & (v >= 0) & (u + v <= 1) & (d > 1e-4) & (np.abs(det) > 1e-12)
			pire = np.minimum(pire, np.where(touche, d, np.inf).min(-1, initial=np.inf))
		vu[ids] = np.clip(pire / portee, 0, 1).mean(1)
	return vu


def ecrire(chemin, morceaux, extras=None, habits=None):
	"""Écrit un .glb d'un seul maillage. morceaux : ce que rend finir(). habits : pour un
	modèle qui porte ses images, {matière: {"image", "relief": images PIL, "metres": taille
	d'une image, "couleur", "metal", "rugueux", "deux_faces", "decoupe"}}, tout facultatif."""
	donnees, vues, acces, prims = b"", [], [], []
	matieres, images = [], []
	for m in morceaux:
		h = (habits or {}).get(m, {})
		fiche = {"name": m, "pbrMetallicRoughness": {"metallicFactor": h.get("metal", 0.0), "roughnessFactor": h.get("rugueux", 0.95),
			"baseColorFactor": [*h.get("couleur", (1, 1, 1)), 1]}}
		if "image" in h:
			fiche["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(images)}
			images.append(h["image"])
		if "relief" in h:
			fiche["normalTexture"] = {"index": len(images)}
			images.append(h["relief"])
		if h.get("deux_faces"):
			fiche["doubleSided"] = True
		if h.get("decoupe"):
			fiche.update(alphaMode="MASK", alphaCutoff=0.5)
		matieres.append(fiche)

	def ajouter(tableau, type_, cible, bornes=False):
		nonlocal donnees
		donnees += b"\0" * (-len(donnees) % 4)
		vues.append({"buffer": 0, "byteOffset": len(donnees), "byteLength": tableau.nbytes, "target": cible})
		donnees += tableau.tobytes()
		a = {"bufferView": len(vues) - 1, "count": len(tableau) if tableau.ndim > 1 else tableau.size, "type": type_,
			"componentType": {"float32": 5126, "uint16": 5123, "uint32": 5125, "uint8": 5121}[tableau.dtype.name]}
		if tableau.dtype == np.uint8:
			a["normalized"] = True
		if bornes:
			a["min"], a["max"] = tableau.min(0).tolist(), tableau.max(0).tolist()
		acces.append(a)
		return len(acces) - 1

	for k, (matiere, (P, N, UV, C, T)) in enumerate(morceaux.items()):
		UV = UV / np.asarray((habits or {}).get(matiere, {}).get("metres", (1, 1)), float)
		couleurs = np.concatenate([np.round(C * 255), np.full((len(C), 1), 255)], 1).astype(np.uint8)
		prims.append({"attributes": {"POSITION": ajouter(P.astype(np.float32), "VEC3", 34962, True),
			"NORMAL": ajouter(N.astype(np.float32), "VEC3", 34962), "TEXCOORD_0": ajouter(UV.astype(np.float32), "VEC2", 34962),
			"COLOR_0": ajouter(couleurs, "VEC4", 34962)},
			"indices": ajouter(T.astype(np.uint16 if len(P) < 65536 else np.uint32).ravel(), "SCALAR", 34963), "material": k})
	doc = {"asset": {"version": "2.0", "generator": "outils/maison/fabriquer.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
		"nodes": [{"mesh": 0, "name": extras or "Piece"}], "meshes": [{"name": extras or "Piece", "primitives": prims}],
		"materials": matieres, "accessors": acces, "bufferViews": vues}
	for image in images:
		octets = io.BytesIO()
		image.save(octets, "WEBP", quality=86, method=6)
		donnees += b"\0" * (-len(donnees) % 4)
		vues.append({"buffer": 0, "byteOffset": len(donnees), "byteLength": octets.tell()})
		donnees += octets.getvalue()
	if images:
		debut = len(vues) - len(images)
		doc["images"] = [{"bufferView": debut + k, "mimeType": "image/webp"} for k in range(len(images))]
		doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
		doc["textures"] = [{"sampler": 0, "extensions": {"EXT_texture_webp": {"source": k}}} for k in range(len(images))]
		doc["extensionsUsed"] = doc["extensionsRequired"] = ["EXT_texture_webp"]
	doc["buffers"] = [{"byteLength": len(donnees)}]
	texte = json.dumps(doc, separators=(",", ":")).encode()
	texte += b" " * (-len(texte) % 4)
	donnees += b"\0" * (-len(donnees) % 4)
	with open(chemin, "wb") as f:
		f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(donnees)))
		f.write(struct.pack("<I4s", len(texte), b"JSON") + texte + struct.pack("<I4s", len(donnees), b"BIN\0") + donnees)
	return sum(len(m[4]) for m in morceaux.values())
