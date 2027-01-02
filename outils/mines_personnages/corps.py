"""Un personnage en cours de fabrication : ses os, ses morceaux de peau, ses gestes.

Tout est en mètres, face vers +Z, pieds à y = 0. Une pose est la matrice de chaque os dans le
repère du modèle, sans échelle. Chaque geste est relevé à 30 images par seconde, puis on ne
garde que les clés utiles.
"""

import numpy as np

import glb

IPS = 30.0


def rigide(m):
	"""La même matrice sans son échelle."""
	u, _, v = np.linalg.svd(m[..., :3, :3])
	droit = np.sign(np.linalg.det(u @ v))[..., None, None]
	sortie = m.copy()
	sortie[..., :3, :3] = u @ (v * np.concatenate([np.ones_like(droit), np.ones_like(droit), droit], -2))
	return sortie


def temps_de(debut, fin):
	"""Les instants à relever : pile au début et pile à la fin."""
	n = max(int(round((fin - debut) * IPS)), 1)
	return np.linspace(debut, fin, n + 1)


class Corps:
	def __init__(self):
		self.os, self.parent, self.repos = [], [], np.zeros((0, 4, 4))
		self.gestes = {}     # nom -> [image, os, 4, 4]
		self.boucles = set()
		self.morceaux = []   # {maillage, matiere, P, N, UV, J, W, F}

	def n(self, nom):
		return self.os.index(nom)

	def ajouter_os(self, nom, parent, repos, gestes=None):
		"""[gestes] : sa pose dans chaque geste ; sans elle, il suit son parent."""
		p = self.os.index(parent) if parent else -1
		suit = np.linalg.inv(self.repos[p]) @ repos if p >= 0 else None
		for g in self.gestes:
			siennes = gestes[g] if gestes and g in gestes else (self.gestes[g][:, p] @ suit if p >= 0 else np.repeat(repos[None], len(self.gestes[g]), 0))
			self.gestes[g] = np.concatenate([self.gestes[g], siennes[:, None]], 1)
		self.os.append(nom)
		self.parent.append(p)
		self.repos = np.concatenate([self.repos, repos[None]])
		return len(self.os) - 1

	def renommer(self, noms):
		self.os = [noms.get(o, o) for o in self.os]

	# --- Poser ---------------------------------------------------------------------------

	def matrices_de_peau(self, poses):
		return poses @ np.linalg.inv(self.repos)

	def poser(self, poses, morceaux=None):
		"""[image, point, 3] : les points de la peau dans ces poses."""
		m = self.matrices_de_peau(poses).astype(np.float32)
		sortie = []
		for x in self.morceaux if morceaux is None else morceaux:
			p = np.concatenate([x["P"], np.ones((len(x["P"]), 1))], 1).astype(np.float32)
			tout = np.zeros((len(m), len(p), 3), np.float32)
			for k in range(x["J"].shape[1]):
				if x["W"][:, k].max() <= 0:
					continue
				tout += np.einsum("tvij,vj->tvi", m[:, x["J"][:, k], :3], p, optimize=True) * x["W"][None, :, k, None].astype(np.float32)
			sortie.append(tout)
		return np.concatenate(sortie, 1)

	def morceaux_du(self, *maillages):
		return [x for x in self.morceaux if x["maillage"] in maillages]

	# --- Retoucher les gestes -----------------------------------------------------------

	def deplacer(self, geste, decalages):
		self.gestes[geste][..., :3, 3] += np.asarray(decalages)[:, None] if np.ndim(decalages) == 2 else np.asarray(decalages)

	def sur_place(self, geste, os, garder=0.0):
		"""Retire l'avancée à plat de [os] et rend, en mètres, ce qui a été retiré."""
		ou = self.gestes[geste][:, self.n(os), :3, 3]
		part = np.linspace(0, 1, len(ou))[:, None]
		if garder:  # une marche : la dérive seule, le balancement reste
			retire = (ou[-1] - ou[0]) * part
		else:
			retire = ou - ou[0]
		retire = retire * [1, 0, 1]
		self.deplacer(geste, -retire)
		return float(np.linalg.norm(retire[-1])), float(np.linalg.norm(retire, axis=1).max())

	def centrer(self, geste, os, ici=(0.0, 0.0)):
		"""La moyenne de cet os tombe sur le milieu du modèle."""
		m = self.gestes[geste][:, self.n(os), :3, 3].mean(0)
		self.deplacer(geste, np.array([ici[0] - m[0], 0, ici[1] - m[2]]))

	def boucler(self, geste, images):
		"""Les dernières images rejoignent la première, si l'auteur ne l'a pas déjà fait."""
		g = self.gestes[geste]
		self.boucles.add(geste)
		if np.linalg.norm(g[-1, :, :3, 3] - g[0, :, :3, 3], axis=1).max() < 0.01:
			g[-1] = g[0]
			return
		images = min(images, len(g) - 1)
		part = np.linspace(0, 1, images + 1)[1:]
		part = part * part * (3 - 2 * part)
		self.gestes[geste] = np.concatenate([g[:-images], self.entre(g[-images:], np.repeat(g[:1], images, 0), part)])

	def locales(self, poses):
		m = poses.copy()
		for i, p in enumerate(self.parent):
			if p >= 0:
				m[:, i] = np.linalg.inv(poses[:, p]) @ poses[:, i]
		return m

	def globales(self, locales):
		m = locales.copy()
		for i, p in enumerate(self.parent):
			if p >= 0:
				m[:, i] = m[:, p] @ m[:, i]
		return m

	def entre(self, a, b, part):
		"""De la pose [a] à la pose [b], os par os. [part] : un nombre par image."""
		la, lb = self.locales(a), self.locales(b)
		part = np.asarray(part)[:, None, None]
		t = la[..., :3, 3] * (1 - part) + lb[..., :3, 3] * part
		r = glb.melanger(glb.rotation(la[..., :3, :3]), glb.rotation(lb[..., :3, :3]), part)
		return self.globales(glb.matrices(t, r, np.ones(t.shape)))

	def etirer(self, geste, images):
		"""Le même geste en [images] images, sans rien sauter."""
		g = self.gestes[geste]
		ou = np.linspace(0, len(g) - 1, images)
		i = np.minimum(ou.astype(int), len(g) - 2)
		self.gestes[geste] = self.entre(g[i], g[i + 1], ou - i)

	def tourner_os(self, geste, os, quaternions):
		"""Ajoute une rotation à un os, dans son propre repère ; ce qu'il porte suit."""
		l = self.locales(self.gestes[geste])
		q = np.asarray(quaternions)
		q = np.repeat(q[None], len(l), 0) if q.ndim == 1 else q
		l[:, self.n(os)] = l[:, self.n(os)] @ glb.matrices(np.zeros((len(l), 3)), q, np.ones((len(l), 3)))
		self.gestes[geste] = self.globales(l)

	def tourner_monde(self, geste, os, axe, degres):
		"""La même chose autour d'un axe du modèle. [degres] : un par image, ou un seul."""
		g = self.gestes[geste]
		degres = np.broadcast_to(np.asarray(degres, np.float64), len(g))
		d = np.stack([glb.rot4(axe, a) for a in degres])
		p, k = self.parent[self.n(os)], self.n(os)
		l = self.locales(g)
		neuve = g[:, k].copy()
		neuve[:, :3, :3] = d[:, :3, :3] @ neuve[:, :3, :3]
		l[:, k] = np.linalg.inv(g[:, p]) @ neuve if p >= 0 else neuve
		self.gestes[geste] = self.globales(l)

	def amplifier(self, geste, os, fois):
		"""Le même mouvement, en plus grand : l'écart de cet os à sa place de repos est multiplié."""
		k = self.n(os)
		l = self.locales(self.gestes[geste])
		repos = self.locales(self.repos[None])[0, k]
		q = glb.rotation(np.linalg.inv(repos)[:3, :3] @ l[:, k, :3, :3])
		angle = 2 * np.arctan2(np.linalg.norm(q[:, :3], axis=1), q[:, 3])
		axe = q[:, :3] / np.maximum(np.linalg.norm(q[:, :3], axis=1, keepdims=True), 1e-9)
		q = np.concatenate([axe * np.sin(angle * fois / 2)[:, None], np.cos(angle * fois / 2)[:, None]], 1)
		l[:, k, :3, :3] = repos[:3, :3] @ glb.matrices(np.zeros((len(q), 3)), q, np.ones((len(q), 3)))[:, :3, :3]
		self.gestes[geste] = self.globales(l)

	def au_sol(self, geste, sans=(), colle=False, seuls=()):
		"""Aucune image sous le sol. [colle] : aucune au-dessus non plus. [sans] : les os d'une arme.
		[seuls] : ne regarder que ces os."""
		hors = [self.n(o) for o in sans if o in self.os]
		bas = np.full(len(self.gestes[geste]), np.inf)
		for x in self.morceaux:
			compte = np.isin(x["J"][:, 0], [self.n(o) for o in seuls]) if seuls else ~np.isin(x["J"][:, 0], hors)
			if compte.any():
				reste = {**x, **{k: x[k][compte] for k in ("P", "J", "W")}}
				bas = np.minimum(bas, self.poser(self.gestes[geste], [reste])[..., 1].min(1))
		haut = -bas if colle else np.maximum(-bas, 0)
		self.deplacer(geste, np.stack([haut * 0, haut, haut * 0], 1))

	def relever(self, geste, os, bouts, axe=(1, 0, 0), jusqu_a=-70.0):
		"""Plie [os] juste assez pour que [bouts] ne passent pas sous le sol. Adouci dans le temps."""
		liens = [self.n(o) for o in bouts]
		siens = [{**x, **{k: x[k][ici] for k in ("P", "J", "W")}} for x in self.morceaux for ici in [np.isin(x["J"][:, 0], liens)] if ici.any()]
		depart = self.gestes[geste].copy()

		def bas(angles):
			self.gestes[geste] = depart.copy()
			self.tourner_monde(geste, os, axe, angles)
			return self.poser(self.gestes[geste], siens)[..., 1].min(1)

		n = len(depart)
		peu, trop = np.zeros(n), np.where(bas(np.zeros(n)) < -0.01, 1.0, 0.0)
		for _ in range(9):
			milieu = (peu + trop) / 2
			reste = bas(milieu * jusqu_a) < -0.01
			peu, trop = np.where(reste, milieu, peu), np.where(reste, trop, milieu)
		large = np.array([trop[max(i - 1, 0):i + 2].max() for i in range(n)])
		doux = np.convolve(np.pad(large, 2, "edge"), [0.1, 0.2, 0.4, 0.2, 0.1], "valid")
		bas(np.maximum(doux, trop) * jusqu_a)

	def allure(self, geste, os_des_pieds, sol):
		"""Vitesse au sol, en m/s : celle d'un pied pendant qu'il touche terre."""
		vitesses = []
		for o in os_des_pieds:
			ou = self.gestes[geste][:, self.n(o), :3, 3]
			v = np.diff(ou, axis=0) * IPS
			bas = ou[:-1, 1] < ou[:, 1].min() + sol
			recule = -v[bas, 2]
			vitesses += recule[recule > 0].tolist()
		return float(np.median(vitesses)) if vitesses else 0.0

	# --- Écrire --------------------------------------------------------------------------

	def ranger_les_os(self):
		"""Le parent toujours avant l'enfant."""
		ordre, faits = [], set()
		while len(ordre) < len(self.os):
			for i, p in enumerate(self.parent):
				if i not in faits and (p < 0 or p in faits):
					ordre.append(i)
					faits.add(i)
		place = {v: k for k, v in enumerate(ordre)}
		self.os = [self.os[i] for i in ordre]
		self.parent = [place.get(self.parent[i], -1) for i in ordre]
		self.repos = self.repos[ordre]
		self.gestes = {g: m[:, ordre] for g, m in self.gestes.items()}
		table = np.array([place[i] for i in range(len(ordre))])
		for x in self.morceaux:
			x["J"] = table[x["J"]]

	def ecrire(self, chemin, nom, matieres, images, tolerance_m=0.0008, tolerance_deg=0.12):
		"""[matieres] : nom -> matière glTF, ses images données par leur nom de fichier."""
		self.ranger_les_os()
		e = glb.Ecrivain()
		for image in images:
			e.ajouter("images", {"uri": image, "name": image.rsplit(".", 1)[0]})
			e.ajouter("textures", {"sampler": 0, "extensions": {"EXT_texture_webp": {"source": len(e.j["images"]) - 1}}})
		if images:
			e.j["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]
			e.j["extensionsUsed"] = e.j["extensionsRequired"] = ["EXT_texture_webp"]
		numero = {}
		for n, m in matieres.items():
			numero[n] = e.ajouter("materials", {"name": n, **_relier(m, images)})
			if "extensions" in m:
				e.j["extensionsUsed"] = sorted(set(e.j.get("extensionsUsed", [])) | set(m["extensions"]))
		locale = self.locales(self.repos[None])[0]
		e.j["nodes"].append({"name": nom, "children": []})
		decale = 1
		for i, o in enumerate(self.os):
			t, r, _ = glb.decomposer(locale[i])
			x = {"name": o, "translation": t.tolist(), "rotation": r.tolist()}
			siens = [decale + k for k, p in enumerate(self.parent) if p == i]
			if siens:
				x["children"] = siens
			e.j["nodes"].append(x)
			if self.parent[i] < 0:
				e.j["nodes"][0]["children"].append(decale + i)
		inverses = np.linalg.inv(self.repos).transpose(0, 2, 1).reshape(-1, 16).astype(np.float32)
		inverses[:, [3, 7, 11]], inverses[:, 15] = 0.0, 1.0
		e.j["skins"] = [{"joints": list(range(decale, decale + len(self.os))), "inverseBindMatrices": e.valeurs(inverses, "MAT4")}]
		maillages = {}
		for x in self.morceaux:
			maillages.setdefault(x["maillage"], []).append(x)
		for m, liste in maillages.items():
			e.j["meshes"].append({"name": m, "primitives": [self._morceau(e, x, numero) for x in reunir(liste)]})
			e.j["nodes"][0]["children"].append(e.ajouter("nodes", {"name": m, "mesh": len(e.j["meshes"]) - 1, "skin": 0}))
		self._ecrire_les_gestes(e, locale, decale, tolerance_m, tolerance_deg)
		e.fermer(chemin)

	@staticmethod
	def _morceau(e, x, numero):
		genre = np.uint16 if len(x["P"]) < 65536 else np.uint32
		return {
			"attributes": {
				"POSITION": e.valeurs(x["P"].astype(np.float32), "VEC3", True, 34962),
				"NORMAL": e.valeurs(x["N"].astype(np.float32), "VEC3", False, 34962),
				"TEXCOORD_0": e.valeurs(x["UV"].astype(np.float32), "VEC2", False, 34962),
				"JOINTS_0": e.valeurs(x["J"].astype(np.uint8), "VEC4", False, 34962),
				"WEIGHTS_0": e.valeurs(x["W"].astype(np.float32), "VEC4", False, 34962)},
			"indices": e.valeurs(x["F"].reshape(-1, 1).astype(genre), "SCALAR", False, 34963),
			"material": numero[x["matiere"]]}

	def _ecrire_les_gestes(self, e, repos, decale, tol_m, tol_deg):
		loc = {g: self.locales(m) for g, m in self.gestes.items()}
		t0, r0, _ = glb.decomposer(repos)
		pistes = {g: (m[..., :3, 3], glb.rotation(m[..., :3, :3])) for g, m in loc.items()}
		bouge_t = np.zeros(len(self.os), bool)
		bouge_r = np.zeros(len(self.os), bool)
		for t, r in pistes.values():  # un os qui bouge une fois a sa piste partout
			bouge_t |= np.linalg.norm(t - t0, axis=2).max(0) > tol_m
			bouge_r |= _angle(r, np.broadcast_to(r0, r.shape)).max(0) > tol_deg
		for g, (t, r) in pistes.items():
			temps = np.arange(len(t)) / IPS
			canaux, prises, connus = [], [], {}
			for i in range(len(self.os)):
				for quoi, oui, v, tol in (("translation", bouge_t[i], t[:, i], tol_m), ("rotation", bouge_r[i], r[:, i], tol_deg)):
					if not oui:
						continue
					if quoi == "rotation":
						v = _continue(v)
					cles = _cles_utiles(temps, v, tol, quoi == "rotation")
					marque = tuple(cles)
					if marque not in connus:
						connus[marque] = e.valeurs(temps[cles].astype(np.float32)[:, None], "SCALAR", True)
					prises.append({"input": connus[marque], "output": e.valeurs(v[cles].astype(np.float32), "VEC4" if quoi == "rotation" else "VEC3"),
						"interpolation": "LINEAR"})
					canaux.append({"sampler": len(prises) - 1, "target": {"node": decale + i, "path": quoi}})
			e.ajouter("animations", {"name": g, "channels": canaux, "samplers": prises})


def _relier(matiere, images):
	"""Remplace les noms d'images par leur numéro."""
	if isinstance(matiere, dict):
		return {k: ({"index": images.index(v)} if k.endswith("Texture") and isinstance(v, str) else _relier(v, images)) for k, v in matiere.items()}
	return matiere


def reunir(morceaux):
	"""Un seul morceau par matière."""
	par = {}
	for x in morceaux:
		par.setdefault(x["matiere"], []).append(x)
	sortie = []
	for liste in par.values():
		decale = np.cumsum([0] + [len(x["P"]) for x in liste])
		sortie.append({**liste[0], **{k: np.concatenate([x[k] for x in liste]) for k in ("P", "N", "UV", "J", "W")},
			"F": np.concatenate([x["F"] + d for x, d in zip(liste, decale)])})
	return sortie


def _angle(a, b):
	return np.degrees(2 * np.arccos(np.clip(np.abs((a * b).sum(-1)), 0, 1)))


def _continue(q):
	"""Deux rotations voisines du même côté : pas de tour complet entre deux clés."""
	signe = np.cumprod(np.where((q[1:] * q[:-1]).sum(1) < 0, -1.0, 1.0))
	return q * np.concatenate([[1.0], signe])[:, None]


def _cles_utiles(temps, v, tol, tourne):
	"""Les clés sans lesquelles le geste changerait de plus que [tol]."""
	garde, pile = {0, len(v) - 1}, [(0, len(v) - 1)]
	while pile:
		a, b = pile.pop()
		if b - a < 2:
			continue
		part = ((temps[a + 1:b] - temps[a]) / (temps[b] - temps[a]))[:, None]
		if tourne:
			ecart = _angle(glb.melanger(np.repeat(v[a:a + 1], b - a - 1, 0), np.repeat(v[b:b + 1], b - a - 1, 0), part), v[a + 1:b])
		else:
			ecart = np.linalg.norm(v[a] * (1 - part) + v[b] * part - v[a + 1:b], axis=1)
		if ecart.max() > tol:
			m = a + 1 + int(ecart.argmax())
			garde.add(m)
			pile += [(a, m), (m, b)]
	cles = sorted(garde)
	return cles[:1] if len(cles) == 2 and (np.abs(v[0] - v[-1]).max() < 1e-5) else cles


# --- Prendre dans un fichier ---------------------------------------------------------------

def vers_l_ancetre(f, noeuds, gardes):
	"""Pour chaque noeud, le plus proche de ses ancêtres gardés (lui compris)."""
	sortie = {}
	for x in noeuds:
		y = x
		while y not in gardes and y in f.parent:
			y = f.parent[y]
		sortie[x] = y if y in gardes else None
	return sortie


def quatre_poids(j, w, garder=4):
	"""Réunit les poids du même os et n'en garde que quatre."""
	n = len(j)
	sortie_j, sortie_w = np.zeros((n, 4), np.int64), np.zeros((n, 4))
	for i in range(n):
		os, place = np.unique(j[i], return_inverse=True)
		s = np.bincount(place.ravel(), w[i])
		rang = np.argsort(-s)[:garder]
		sortie_j[i, :len(rang)], sortie_w[i, :len(rang)] = os[rang], s[rang]
	sortie_j[sortie_w <= 0.004] = 0
	sortie_w[sortie_w <= 0.004] = 0
	return sortie_j, sortie_w / np.maximum(sortie_w.sum(1, keepdims=True), 1e-9)


def depuis_la_peau(f, monde, base, gardes, parents, gestes, noms):
	"""Les os [gardes] d'un modèle à squelette.

	[monde] : du fichier vers nos mètres. [base] : de la peau vers le monde du fichier, au repos.
	[gestes] : notre nom -> (nom du fichier, début, fin). [parents] : os -> os, sinon l'ancêtre."""
	c = Corps()
	liens, inverses = f.peau(0)
	inv = {k: inverses[i] for i, k in enumerate(liens)}
	fond = np.linalg.inv(monde @ base)
	repos = {k: rigide(monde @ base @ np.linalg.inv(inv[k])) for k in gardes}
	pose = {}
	for g, (source, debut, fin) in gestes.items():
		w = f.mondes(source, temps_de(debut, fin))
		pose[g] = {k: rigide(monde @ w[:, k] @ inv[k] @ fond @ repos[k]) for k in gardes}
		c.gestes[g] = np.zeros((len(w), 0, 4, 4))
	proche = vers_l_ancetre(f, [f.parent.get(k) for k in gardes], set(gardes))
	reste = list(gardes)
	while reste:
		for k in list(reste):
			p = parents.get(k, proche.get(f.parent.get(k)))
			if p is None or p not in reste:
				c.ajouter_os(noms[k], noms[p] if p is not None else None, repos[k], {g: pose[g][k] for g in gestes})
				reste.remove(k)
	return c, fond, inv


def peau_du_morceau(f, m, c, monde, base, noms, remplace):
	"""Un morceau à squelette, dans nos mètres et accroché à nos os."""
	liens, _ = f.peau(m["peau"])
	place = monde @ base
	p = m["a"]["POSITION"].astype(np.float64) @ place[:3, :3].T + place[:3, 3]
	n = m["a"]["NORMAL"].astype(np.float64) @ np.linalg.inv(place[:3, :3])
	table = np.array([c.n(noms[remplace[k]]) if remplace.get(k) is not None else 0 for k in liens])
	j, w = quatre_poids(table[m["a"]["JOINTS_0"].astype(int)], m["a"]["WEIGHTS_0"].astype(np.float64))
	return {"P": p, "N": n / np.linalg.norm(n, axis=1, keepdims=True), "UV": m["a"]["TEXCOORD_0"].astype(np.float64), "J": j, "W": w, "F": m["faces"].copy()}


def piece_rigide(m, place, os):
	"""Un morceau sans squelette, tout entier sur un os."""
	p = m["a"]["POSITION"].astype(np.float64) @ place[:3, :3].T + place[:3, 3]
	n = m["a"]["NORMAL"].astype(np.float64) @ np.linalg.inv(place[:3, :3])
	faces = m["faces"].copy()
	if np.linalg.det(place[:3, :3]) < 0:
		faces = faces[:, ::-1]
	j, w = np.zeros((len(p), 4), np.int64), np.zeros((len(p), 4))
	j[:, 0], w[:, 0] = os, 1.0
	uv = m["a"].get("TEXCOORD_0", np.zeros((len(p), 2)))
	return {"P": p, "N": n / np.linalg.norm(n, axis=1, keepdims=True), "UV": uv.astype(np.float64), "J": j, "W": w, "F": faces}
