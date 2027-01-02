"""Une seule image pour tout un corps : Blender (en arrière-plan) range les îlots, numpy les redessine."""

import bpy
import numpy as np


def _choisir(o):
	bpy.ops.object.select_all(action="DESELECT")
	o.select_set(True)
	bpy.context.view_layer.objects.active = o


# --- Une seule image -----------------------------------------------------------------------------

def _ilots(x):
	"""Le numéro d'îlot de chaque face : celles qui se touchent dans l'image par une arête."""
	chef = np.arange(len(x["F"]))

	def monter(i):
		while chef[i] != i:
			chef[i] = chef[chef[i]]
			i = chef[i]
		return i

	coin = np.unique(np.concatenate([np.round(x["P"] * 20000), np.round(x["UV"] * 16384)], 1).astype(np.int64), axis=0, return_inverse=True)[1].ravel()[x["F"]]
	vues = {}
	for i, f in enumerate(coin):
		for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
			autre = vues.setdefault((min(a, b), max(a, b)), i)
			ra, rb = monter(i), monter(autre)
			chef[ra] = rb
	return np.array([monter(i) for i in range(len(chef))])


def remballer(morceaux, marge=0.003, fois=None, a_part=False):
	"""Range tous les îlots d'image côte à côte, à la même finesse. Rend, par morceau, l'ancienne place
	de chaque coin [face, 3, 2] ; la nouvelle est dans UV. [fois] : grossit ou réduit ceux d'un morceau.
	Deux îlots posés exactement l'un sur l'autre dans l'original le restent, sauf avec [a_part]."""
	anciennes = [x["UV"][x["F"]].copy() for x in morceaux]
	groupes = {}
	for k, (x, uv) in enumerate(zip(morceaux, anciennes)):
		numeros = _ilots(x)
		a, b, c = (x["P"][x["F"][:, i]] for i in range(3))
		aires = np.linalg.norm(np.cross(b - a, c - a), axis=1)
		plates = np.abs((uv[:, 1, 0] - uv[:, 0, 0]) * (uv[:, 2, 1] - uv[:, 0, 1]) - (uv[:, 1, 1] - uv[:, 0, 1]) * (uv[:, 2, 0] - uv[:, 0, 0]))
		for n in np.unique(numeros):
			f = np.flatnonzero(numeros == n)
			bas, haut = uv[f].min((0, 1)), uv[f].max((0, 1))
			g = groupes.setdefault((k, n) if a_part else (k, *np.round(np.concatenate([bas, haut]) * 200).astype(int)), {"k": k, "faces": [], "bas": bas, "haut": haut, "aire": 0.0, "plate": 0.0})
			g["faces"].append(f)
			g["aire"], g["plate"] = max(g["aire"], aires[f].sum()), max(g["plate"], plates[f].sum())
	points, faces, coins, retour = [], [], [], []
	for i, g in enumerate(groupes.values()):  # un rectangle par groupe, que Blender range
		echelle = np.sqrt(g["aire"] / max(g["plate"], 1e-12)) * (fois or {}).get(g["k"], 1.0)
		g["echelle"] = min(echelle, 0.5 / max(np.max(g["haut"] - g["bas"]), 1e-6) * 40)
		taille = (g["haut"] - g["bas"]) * g["echelle"]
		n = len(points)
		points += [(i * 3, 0, 0), (i * 3 + 1, 0, 0), (i * 3 + 1, 1, 0), (i * 3, 1, 0)]
		faces.append((n, n + 1, n + 2, n + 3))
		coins += [(0, 0), (taille[0], 0), (taille[0], taille[1]), (0, taille[1])]
	coins = np.array(coins) / max(np.max(coins), 1e-9)
	coins[:, 0] += np.repeat(np.arange(len(faces)), 4) * 1.5
	maille = bpy.data.meshes.new("uv")
	maille.from_pydata(points, [], faces)
	couche = maille.uv_layers.new(name="UV")
	couche.data.foreach_set("uv", coins.astype(np.float32).ravel())
	o = bpy.data.objects.new("uv", maille)
	bpy.context.scene.collection.objects.link(o)
	_choisir(o)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.select_all(action="SELECT")
	bpy.ops.uv.pack_islands(rotate=False, scale=True, merge_overlap=False, margin_method="FRACTION", margin=marge, shape_method="AABB")
	bpy.ops.object.mode_set(mode="OBJECT")
	uv = np.empty(len(maille.loops) * 2, np.float32)
	maille.uv_layers[0].data.foreach_get("uv", uv)
	uv = uv.reshape(-1, 4, 2).astype(np.float64)
	bpy.data.objects.remove(o)
	neuves = [np.zeros_like(a) for a in anciennes]
	for g, rect in zip(groupes.values(), uv):
		bas, haut = rect.min(0), rect.max(0)
		f = np.concatenate(g["faces"])
		neuves[g["k"]][f] = bas + (anciennes[g["k"]][f] - g["bas"]) / np.maximum(g["haut"] - g["bas"], 1e-9) * (haut - bas)
	for x, coins in zip(morceaux, neuves):
		_changer_d_image(x, coins)
	return anciennes


def _changer_d_image(x, coins):
	"""Une nouvelle place par coin : un point qui touchait deux îlots se dédouble."""
	cle = np.concatenate([x["F"].reshape(-1, 1), np.round(coins.reshape(-1, 2) * 65536).astype(np.int64)], 1)
	_, premier, vers = np.unique(cle, axis=0, return_index=True, return_inverse=True)
	point = x["F"].ravel()[premier]
	for quoi in ("P", "N", "J", "W"):
		x[quoi] = x[quoi][point]
	x["UV"] = coins.reshape(-1, 2)[premier]
	x["F"] = vers.reshape(-1, 3)


# --- Dessiner dans une image ------------------------------------------------------------------------

def etaler(uv, valeurs, cote):
	"""Remplit une image de [cote] pixels : chaque triangle [3, 2] y étale ses valeurs [3, k].
	Rend l'image et ce qui est couvert."""
	image = np.zeros((cote, cote, valeurs.shape[2]), np.float32)
	couvert = np.zeros((cote, cote), bool)
	t = uv * cote - 0.5
	bas = np.maximum(np.floor(t.min(1)).astype(int), 0)
	haut = np.minimum(np.ceil(t.max(1)).astype(int) + 1, cote)
	for i in range(len(uv)):
		(x0, y0), (x1, y1) = bas[i], haut[i]
		if x1 <= x0 or y1 <= y0:
			continue
		a, b, c = t[i]
		aire = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
		if abs(aire) < 1e-9:
			continue
		x, y = np.arange(x0, x1)[None, :], np.arange(y0, y1)[:, None]
		u = ((x - a[0]) * (c[1] - a[1]) - (y - a[1]) * (c[0] - a[0])) / aire
		v = ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) / aire
		dedans = (u >= -1e-4) & (v >= -1e-4) & (u + v <= 1.0001)
		if not dedans.any():
			continue
		u, v = u[dedans][:, None], v[dedans][:, None]
		image[y0:y1, x0:x1][dedans] = valeurs[i, 0] * (1 - u - v) + valeurs[i, 1] * u + valeurs[i, 2] * v
		couvert[y0:y1, x0:x1] |= dedans
	return image, couvert


def lire_a(image, uv):
	"""La couleur de l'image à ces places, adoucie, l'image se répétant."""
	h, l = image.shape[:2]
	x, y = uv[:, 0] * l - 0.5, uv[:, 1] * h - 0.5
	x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
	fx, fy = (x - x0)[:, None], (y - y0)[:, None]
	p = lambda yy, xx: image[yy % h, xx % l]
	return (p(y0, x0) * (1 - fx) + p(y0, x0 + 1) * fx) * (1 - fy) + (p(y0 + 1, x0) * (1 - fx) + p(y0 + 1, x0 + 1) * fx) * fy


def recopier(morceaux, anciennes, sources, cote):
	"""Les images de chaque morceau, redessinées à leur nouvelle place. [sources] : une par morceau."""
	fin = 2 * cote
	n = max(s.shape[2] for s in sources)
	tout, couvert = np.zeros((fin, fin, n), np.float32), np.zeros((fin, fin), bool)
	for x, ancienne, s in zip(morceaux, anciennes, sources):
		ou, la = etaler(x["UV"][x["F"]], ancienne, fin)
		la &= ~couvert
		tout[la] = lire_a(s, ou[la])
		couvert |= la
	return rapetisser(tout, couvert)


def rapetisser(image, couvert, fois=2):
	"""Moyenne des pixels dessinés, puis déborde un peu autour des îlots."""
	h, l = image.shape[0] // fois, image.shape[1] // fois
	n = couvert.reshape(h, fois, l, fois).sum((1, 3)).astype(np.float32)
	s = (image * couvert[..., None]).reshape(h, fois, l, fois, -1).sum((1, 3)) / np.maximum(n, 1)[..., None]
	return deborder(s, n > 0)


def deborder(image, plein, tours=12):
	image, plein = image.copy(), plein.copy()
	fond = image[plein].mean(0)
	for _ in range(tours):
		somme, n = np.zeros_like(image), np.zeros(plein.shape, np.float32)
		for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
			ici = np.roll(plein, (dy, dx), (0, 1))
			somme += np.roll(image, (dy, dx), (0, 1)) * ici[..., None]
			n += ici
		neufs = ~plein & (n > 0)
		image[neufs] = somme[neufs] / n[neufs][:, None]
		plein |= neufs
	image[~plein] = fond
	return image


def reduire(p, fois):
	h, l = p.shape[0] // fois, p.shape[1] // fois
	return p[:h * fois, :l * fois].reshape(h, fois, l, fois, -1).mean((1, 3))


def droites(relief):
	"""Un relief moyenné redevient une direction de longueur un."""
	n = relief[..., :3] * 2 - 1
	n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)
	return n * 0.5 + 0.5
