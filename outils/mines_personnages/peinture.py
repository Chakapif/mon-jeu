"""La peau du démon, peinte dans l'espace : la fissure d'un bras continue sur l'épaule, sans couture."""

import numpy as np

import maillage


# --- Le hasard, toujours le même ----------------------------------------------------------------

def _hasard(i, j, k, graine):
	h = (i.astype(np.int64) * 374761393 + j.astype(np.int64) * 668265263 + k.astype(np.int64) * 2147483647 + graine * 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 2246822519) & 0xFFFFFFFF
	return ((h ^ (h >> 15)) & 0xFFFFFF).astype(np.float32) / 0xFFFFFF


def bruit(p, graine=0):
	"""Un bruit doux, de 0 à 1, dont les bosses font une unité."""
	bas = np.floor(p).astype(np.int64)
	f = (p - bas).astype(np.float32)
	f = f * f * (3 - 2 * f)
	total = np.zeros(len(p), np.float32)
	for dx in (0, 1):
		for dy in (0, 1):
			for dz in (0, 1):
				part = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
				total += part * _hasard(bas[:, 0] + dx, bas[:, 1] + dy, bas[:, 2] + dz, graine)
	return total


def nuages(p, graine=0, fois=4):
	somme, poids, force = np.zeros(len(p), np.float32), 0.0, 1.0
	for k in range(fois):
		somme += bruit(p * 2.03 ** k, graine + 17 * k) * force
		poids, force = poids + force, force * 0.5
	return somme / poids


def fentes(p, graine=0, peau=None):
	"""Des plaques irrégulières d'environ une unité : la distance à la fissure la plus proche, et le numéro de la
	plaque. [peau] : la direction de la surface, pour qu'une fissure rasante ne s'étale pas."""
	bas = np.floor(p).astype(np.int64)
	voisins = [(dx, dy, dz) for dx in (-1, 0, 1) for dy in (-1, 0, 1) for dz in (-1, 0, 1)]
	centres = np.empty((27, len(p), 3), np.float32)
	un, numero, premier = np.full(len(p), 9.0, np.float32), np.zeros(len(p), np.float32), np.zeros((len(p), 3), np.float32)
	for v, (dx, dy, dz) in enumerate(voisins):
		i, j, k = bas[:, 0] + dx, bas[:, 1] + dy, bas[:, 2] + dz
		h = _hasard(i, j, k, graine)
		autre = [h, (h * 977.0) % 1.0, (h * 7919.0) % 1.0]
		centres[v] = np.stack([i + autre[0] - p[:, 0], j + autre[1] - p[:, 1], k + autre[2] - p[:, 2]], 1)
		d = (centres[v] ** 2).sum(1)
		mieux = d < un
		un, numero = np.where(mieux, d, un), np.where(mieux, (h * 331.0) % 1.0, numero)
		premier[mieux] = centres[v][mieux]
	pres = np.full(len(p), 9.0, np.float32)
	for c in centres:
		vers = c - premier
		long_ = np.sqrt((vers ** 2).sum(1))
		vers = vers / np.maximum(long_, 1e-6)[:, None]
		d = ((c + premier) * 0.5 * vers).sum(1)
		if peau is not None:
			d = d / np.maximum(np.sqrt(np.clip(1 - (vers * peau).sum(1) ** 2, 0, 1)), 0.2)
		pres = np.where(long_ > 1e-4, np.minimum(pres, d), pres)
	return pres, numero


def marche(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def rampe(x, etapes):
	"""[etapes] : (valeur, couleur), de la plus basse à la plus haute."""
	ou = [e[0] for e in etapes]
	return np.stack([np.interp(x, ou, [e[1][k] for e in etapes]) for k in range(3)], 1).astype(np.float32)


# --- Le dessin ----------------------------------------------------------------------------------

LAVE = [(0.0, (0, 0, 0)), (0.12, (0.1, 0.004, 0)), (0.35, (0.55, 0.035, 0.0)), (0.6, (1.0, 0.2, 0.01)), (0.82, (1.0, 0.52, 0.08)), (1.0, (1.0, 0.86, 0.45))]


def creux(x):
	"""Par point : positif au fond d'un pli, négatif sur une arête."""
	_, lieu = np.unique(np.round(x["P"], 4), axis=0, return_inverse=True)
	lieu = lieu.ravel()
	nb = lieu.max() + 1
	p, n = np.zeros((nb, 3)), np.zeros((nb, 3))
	p[lieu] = x["P"]
	np.add.at(n, lieu, x["N"])
	n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
	somme, compte = np.zeros(nb), np.zeros(nb)
	f = lieu[x["F"]]
	for a, b in ((0, 1), (1, 2), (2, 0), (1, 0), (2, 1), (0, 2)):
		vers = p[f[:, b]] - p[f[:, a]]
		pente = (vers * n[f[:, a]]).sum(1) / np.maximum(np.linalg.norm(vers, axis=1), 1e-9)
		np.add.at(somme, f[:, a], pente)
		np.add.at(compte, f[:, a], 1)
	v = somme / np.maximum(compte, 1)
	for _ in range(2):
		voisins, compte = v.copy(), np.ones(nb)
		for a, b in ((0, 1), (1, 2), (2, 0), (1, 0), (2, 1), (0, 2)):
			np.add.at(voisins, f[:, a], v[f[:, b]])
			np.add.at(compte, f[:, a], 1)
		v = voisins / compte
	return v[lieu]


class Toile:
	"""Une image double de [cote], où chaque point sait où il est sur le corps."""

	def __init__(self, morceaux, cote, anciennes=None):
		self.cote, self.fin = cote, cote * 2
		self.vu = np.zeros((self.fin, self.fin), bool)
		self.p, self.n = np.zeros((self.fin, self.fin, 3), np.float32), np.zeros((self.fin, self.fin, 3), np.float32)
		self.pli, self.quoi = np.zeros((self.fin, self.fin), np.float32), np.full((self.fin, self.fin), -1, np.int8)
		self.avant = np.zeros((self.fin, self.fin, 2), np.float32)
		reel = plat = 0.0
		for k, x in enumerate(morceaux):
			f = x["F"]
			coins = [x["P"][f], x["N"][f], creux(x)[f][..., None], anciennes[k] if anciennes else x["UV"][f]]
			dessin, la = maillage.etaler(x["UV"][f], np.concatenate(coins, 2), self.fin)
			la &= ~self.vu
			self.p[la], self.n[la], self.pli[la], self.avant[la], self.quoi[la] = dessin[la][:, :3], dessin[la][:, 3:6], dessin[la][:, 6], dessin[la][:, 7:9], k
			self.vu |= la
			a, b, c = (x["P"][f[:, i]] for i in range(3))
			u, v, w = (x["UV"][f[:, i]] for i in range(3))
			reel += np.linalg.norm(np.cross(b - a, c - a), axis=1).sum()
			plat += np.abs((v - u)[:, 0] * (w - u)[:, 1] - (v - u)[:, 1] * (w - u)[:, 0]).sum()
		self.m_par_pixel = float(np.sqrt(reel / plat) / self.fin)

	def points(self):
		return self.p[self.vu].astype(np.float64)

	def plein(self, valeurs):
		image = np.zeros((self.fin, self.fin) + valeurs.shape[1:], np.float32)
		image[self.vu] = valeurs
		return image

	def finir(self, valeurs):
		"""Valeurs par point vu -> image rétrécie, débordée autour des îlots."""
		return maillage.rapetisser(self.plein(valeurs if valeurs.ndim == 2 else valeurs[:, None]), self.vu)

	def relief(self, hauteur, base=None):
		"""Des hauteurs en mètres deviennent un relief, ajouté à [base] (celui de l'auteur, de -1 à 1)."""
		h = self.plein(hauteur.astype(np.float32))
		pente = np.zeros((self.fin, self.fin, 2), np.float32)
		for axe, dans in ((1, 0), (0, 1)):
			suivant, avant = np.roll(h, -1, axe), np.roll(h, 1, axe)
			bon = np.roll(self.vu, -1, axe) & np.roll(self.vu, 1, axe) & self.vu
			pente[..., dans] = np.where(bon, (suivant - avant) / (2 * self.m_par_pixel), 0)
		pente = np.clip(pente[self.vu], -1.6, 1.6)
		n = np.stack([-pente[:, 0], pente[:, 1], np.ones(len(pente), np.float32)], 1)
		if base is not None:
			n = np.concatenate([n[:, :2] + base[:, :2], np.maximum(base[:, 2:3], 0.2)], 1)
		n /= np.linalg.norm(n, axis=1, keepdims=True)
		return maillage.droites(self.finir(n * 0.5 + 0.5))


def peau_de_lave(toile, relief_d_avant, chaleur, yeux):
	"""Pierre noire, fissures de lave, yeux de braise. [chaleur] : p -> en plus ou en moins, par endroit.
	[yeux] : [(centre, axe long, axe haut, long, haut)] en mètres. Rend couleur, relief, état, lave."""
	p = toile.points()
	tordu = p + 0.16 * np.stack([nuages(p * 1.6, g, 3) - 0.5 for g in (1, 2, 3)], 1) * 2 + 0.03 * np.stack([bruit(p * 9, g) - 0.5 for g in (4, 5, 6)], 1) * 2
	peau = toile.n[toile.vu]
	grande, plaque = fentes(tordu / 0.95, 11, peau)
	petite, _ = fentes(tordu / 0.36, 23, peau)
	grande, petite = grande * 0.95, petite * 0.36
	pli = np.clip(toile.pli[toile.vu], -0.5, 0.5)
	chaud = np.clip(nuages(p * 0.55, 31, 3) * 2.4 - 1.02 + chaleur(p) + pli * 0.35, 0, 1)
	large = 0.012 + 0.03 * chaud
	coeur = np.exp(-(grande / large) ** 2)
	halo = np.exp(-(grande / (large * 3.0)) ** 2)
	fine = np.exp(-(petite / (0.006 + 0.008 * chaud)) ** 2) * marche(0.45, 0.95, chaud)
	vif = np.clip(coeur * (0.4 + 0.6 * chaud) + halo * 0.16 * chaud + fine * 0.5, 0, 1)
	grain = nuages(p * 7, 41, 4)
	taches = nuages(p * 1.9, 51, 4)
	pierre = 0.009 + 0.018 * grain + 0.012 * plaque + 0.026 * marche(0.55, 0.8, taches) + np.clip(-pli, 0, 1) * 0.07 - np.clip(pli, 0, 1) * 0.03
	pierre = np.clip(pierre, 0.004, 1)[:, None] * np.array([1.0, 0.86, 0.8])
	brule = np.clip(halo * 0.5 + fine * 0.25, 0, 1)[:, None]
	pierre = pierre * (1 - 0.7 * brule) + np.array([0.09, 0.012, 0.004]) * brule * (0.35 + 0.65 * chaud[:, None])
	for centre, long_, haut_, a, b in yeux:
		d = p - centre
		x, y = d @ long_ / a, d @ haut_ / b
		loin = np.linalg.norm(d, axis=1)
		oeil = np.sqrt(x * x + (y + 0.35 * x * x) ** 2) + np.maximum(loin / a - 1.6, 0) * 9
		vif = np.maximum(vif * np.where(loin < a * 1.9, marche(1.0, 1.9, loin / a), 1.0), np.maximum(1.25 * np.exp(-(oeil / 0.95) ** 4), 0.34 * np.exp(-(oeil / 1.7) ** 2)))
		pierre *= (1 - 0.6 * np.exp(-(oeil / 2.0) ** 2))[:, None]
	vif = np.clip(vif, 0, 1)
	hauteur = -0.055 * np.exp(-(grande / 0.05) ** 2) - 0.012 * np.exp(-(petite / 0.02) ** 2) + 0.018 * grain + 0.02 * plaque
	lisse = 0.9 - 0.32 * marche(0.5, 0.75, taches) + 0.12 * (grain - 0.5) - 0.2 * np.clip(-pli, 0, 1)
	base = maillage.lire_a(relief_d_avant, toile.avant[toile.vu])[:, :3] * 2 - 1
	etat = np.stack([1 - np.clip(pli, 0, 0.5), np.clip(lisse, 0.35, 1), np.zeros(len(p))], 1)
	return toile.finir(_vers_l_ecran(pierre)), toile.relief(hauteur, base), toile.finir(etat), toile.finir(rampe(vif, LAVE))


def fer_noir(toile, relief_d_avant, os_, avec_relief):
	"""L'armure : fer noirci, arêtes usées couleur de cuivre. [os_] : les morceaux peints en os brûlé."""
	p = toile.points()
	pli = np.clip(toile.pli[toile.vu] * 2.2, -1, 1)
	quoi = toile.quoi[toile.vu]
	grain, taches = nuages(p * 9, 61, 4), nuages(p * 2.4, 71, 4)
	raye = nuages(p * np.array([3.0, 24.0, 3.0]), 81, 3)
	use = marche(0.3, 0.8, -pli + (grain - 0.5) * 0.5)
	crasse = marche(0.0, 0.5, pli + (taches - 0.5) * 0.4)
	fer = np.array([0.034, 0.030, 0.031]) * (0.6 + 0.8 * grain)[:, None]
	fer = fer * (1 - use[:, None]) + np.array([0.30, 0.115, 0.045]) * (0.6 + 0.6 * raye)[:, None] * use[:, None]
	os_brule = np.array([0.30, 0.215, 0.13]) * (0.45 + 0.75 * taches)[:, None] * (0.75 + 0.5 * raye)[:, None]
	en_os = np.isin(quoi, os_)
	couleur = np.where(en_os[:, None], os_brule, fer) * (1 - 0.82 * crasse)[:, None]
	metal = np.where(en_os, 0.0, 0.55 + 0.3 * use) * (1 - crasse)
	lisse = np.where(en_os, 0.78, 0.62 - 0.22 * use) + 0.2 * crasse + 0.1 * (grain - 0.5)
	base = maillage.lire_a(relief_d_avant, toile.avant[toile.vu])[:, :3] * 2 - 1
	base = np.where(np.isin(quoi, avec_relief)[:, None], base, np.array([0, 0, 1.0]))
	etat = np.stack([1 - 0.7 * crasse, np.clip(lisse, 0.25, 1), metal], 1)
	return toile.finir(_vers_l_ecran(couleur)), toile.relief(0.012 * grain + 0.02 * taches + 0.006 * raye, base), toile.finir(etat)


def _vers_l_ecran(c):
	"""De la lumière aux couleurs d'une image."""
	c = np.clip(c, 0, 1)
	return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055).astype(np.float32)
