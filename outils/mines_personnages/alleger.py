"""Moins de triangles sans rien inventer : on glisse un point sur son voisin, jamais ailleurs.

Un bord d'image, un bord de matière ou le bord d'un trou ne se réduisent que le long d'eux-mêmes :
aucune image ne s'étire. Les points gardés ont exactement leur place, leur lumière et leurs os."""

import heapq

import numpy as np


def alleger(morceaux, triangles, poids_des_os=0.35, retourne=0.25):
	"""Les mêmes morceaux avec [triangles] triangles en tout, ou le moins possible au-dessus."""
	p = np.concatenate([x["P"] for x in morceaux])
	n = np.concatenate([x["N"] for x in morceaux])
	uv = np.concatenate([x["UV"] for x in morceaux])
	j, w = np.concatenate([x["J"] for x in morceaux]), np.concatenate([x["W"] for x in morceaux])
	decale = np.cumsum([0] + [len(x["P"]) for x in morceaux])
	f = np.concatenate([x["F"] + d for x, d in zip(morceaux, decale)])
	piece = np.concatenate([np.full(len(x["F"]), k) for k, x in enumerate(morceaux)])
	de = np.concatenate([np.full(len(x["P"]), k) for k, x in enumerate(morceaux)])
	taille = np.ptp(p, axis=0).max()
	# Deux points au même endroit de l'image et de l'espace n'en font qu'un, si la lumière y est proche.
	cle = np.concatenate([np.round(p / taille * 20000), np.round(uv * 8192), np.round(n * 1.5), de[:, None]], 1).astype(np.int64)
	_, premier, vers = np.unique(cle, axis=0, return_index=True, return_inverse=True)
	f = premier[vers.ravel()][f]
	_, lieu = np.unique(np.round(p / taille * 20000).astype(np.int64), axis=0, return_inverse=True)
	lieu = lieu.ravel()
	fl = lieu[f]
	bon = (fl[:, 0] != fl[:, 1]) & (fl[:, 1] != fl[:, 2]) & (fl[:, 0] != fl[:, 2])
	f, piece = f[bon], piece[bon]
	reste = _glisser(p, f, lieu, j, w, triangles, poids_des_os, retourne)
	sortie = []
	for k, x in enumerate(morceaux):
		siennes = f[reste & (piece == k)]
		if len(siennes):
			gardes, faces = np.unique(siennes, return_inverse=True)
			sortie.append({**x, "P": p[gardes], "N": n[gardes], "UV": uv[gardes], "J": j[gardes], "W": w[gardes], "F": faces.reshape(-1, 3)})
	return sortie


def _glisser(p, f, lieu, j, w, triangles, poids_des_os, retourne):
	nb = lieu.max() + 1
	place = np.zeros((nb, 3))
	place[lieu] = p
	os_max = int(j.max()) + 1
	peau = np.zeros((nb, os_max))
	for k in range(4):
		peau[lieu, j[:, k]] = np.maximum(peau[lieu, j[:, k]], w[:, k])
	faces = [list(map(int, x)) for x in f]
	vivante = np.ones(len(faces), bool)
	autour = [set() for _ in range(nb)]
	for i, x in enumerate(faces):
		for c in x:
			autour[lieu[c]].add(i)
	lieu = lieu.tolist()
	q = np.zeros((nb, 4, 4))
	compte = {}
	for i, x in enumerate(faces):
		a, b, c = (place[lieu[s]] for s in x)
		n = np.cross(b - a, c - a)
		aire = np.linalg.norm(n)
		if aire > 0:
			n = n / aire
			plan = np.append(n, -n @ a)
			for s in x:
				q[lieu[s]] += np.outer(plan, plan) * aire / 2
		for s, t in ((0, 1), (1, 2), (2, 0)):
			u, v = lieu[x[s]], lieu[x[t]]
			compte.setdefault((min(u, v), max(u, v)), []).append((i, n))
	bord = set()
	for (u, v), liste in compte.items():
		if len(liste) != 2:
			bord |= {u, v}
			arete = place[v] - place[u]
			long = np.linalg.norm(arete)
			m = np.cross(arete, liste[0][1])
			m /= max(np.linalg.norm(m), 1e-12)
			plan = np.append(m, -m @ place[u])
			for s in (u, v):
				q[s] += np.outer(plan, plan) * long * long * 3

	def essai(u, v):
		"""Peut-on poser u sur v ? Rend le coût, et à quel point de v va chaque point de u."""
		communes = autour[u] & autour[v]
		if not communes or (u in bord and len(communes) != 1):
			return None
		passe = {}
		for i in communes:
			x = faces[i]
			passe[next(s for s in x if lieu[s] == u)] = next(s for s in x if lieu[s] == v)
		voisins = set()
		for i in autour[u] - communes:
			x = faces[i]
			ici = next(s for s in x if lieu[s] == u)
			if ici not in passe:
				return None
			a, b, c = (place[lieu[s]] for s in x)
			avant = np.cross(b - a, c - a)
			a, b, c = (place[v if lieu[s] == u else lieu[s]] for s in x)
			apres = np.cross(b - a, c - a)
			la, lb = np.sqrt(avant @ avant), np.sqrt(apres @ apres)
			if lb < 1e-12 or avant @ apres < retourne * la * lb:
				return None
			voisins |= {lieu[s] for s in x}
		ceux_de_v = {lieu[s] for i in autour[v] for s in faces[i]}
		if len((voisins & ceux_de_v) - {u, v}) > len(communes):
			return None  # deux feuillets se colleraient
		h = np.append(place[v], 1.0)
		d = place[u] - place[v]
		loin = d @ d
		cout = float(h @ (q[u] + q[v]) @ h) + 1e-3 * loin * loin
		return cout + poids_des_os * loin * loin * float(np.abs(peau[u] - peau[v]).sum()), passe

	tour = [0] * nb
	tas = []

	def proposer(u):
		for v in {lieu[s] for i in autour[u] for s in faces[i]} - {u}:
			for a, b in ((u, v), (v, u)):
				r = essai(a, b)
				if r:
					heapq.heappush(tas, (r[0], a, b, tour[a], tour[b]))

	for (u, v) in compte:
		for a, b in ((u, v), (v, u)):
			r = essai(a, b)
			if r:
				heapq.heappush(tas, (r[0], a, b, 0, 0))
	nombre = len(faces)
	while nombre > triangles and tas:
		_, u, v, tu, tv = heapq.heappop(tas)
		if tour[u] != tu or tour[v] != tv:
			continue
		r = essai(u, v)
		if not r:
			continue
		passe = r[1]
		for i in autour[u] & autour[v]:
			vivante[i] = False
			nombre -= 1
			for s in faces[i]:
				if lieu[s] not in (u, v):
					autour[lieu[s]].discard(i)
		morts = autour[u] & autour[v]
		autour[v] -= morts
		for i in autour[u] - morts:
			faces[i] = [passe.get(s, s) if lieu[s] == u else s for s in faces[i]]
			autour[v].add(i)
		autour[u] = set()
		q[v] += q[u]
		tour[u] += 1
		tour[v] += 1
		if u in bord:
			bord.add(v)
		proposer(v)
	f[:] = np.array(faces)
	return vivante
