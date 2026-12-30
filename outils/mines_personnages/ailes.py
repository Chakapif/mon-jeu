"""Les grandes ailes rouges, prises sur un autre démon : une aile, sa jumelle en miroir, des os neufs.

L'auteur n'avait mis d'os que dans le bras de l'aile. Ici chaque nervure a les siens : l'aile bat,
se bombe, et se replie comme un éventail."""

import numpy as np

import corps
import glb
import maillage
import peinture
from commun import source

A_PLAT = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float)  # l'auteur regarde vers +X, nous vers +Z
# Le bras de l'aile et ses six nervures, vus de face, dans les unités de l'auteur.
BRAS = [(30, 467), (46, 504), (82, 541), (137, 585), (191, 616), (218, 642), (250, 680), (270, 703), (307, 723)]
NERVURES = [
	[(52, 487), (100, 480), (143, 466), (170, 448), (190, 427), (211, 396)],
	[(100, 545), (167, 527), (216, 508), (257, 488), (275, 454), (275, 408)],
	[(155, 581), (226, 565), (275, 538), (315, 500), (334, 463), (334, 416)],
	[(200, 613), (276, 597), (327, 562), (370, 520), (396, 474), (389, 424)],
	[(228, 643), (317, 631), (374, 595), (420, 544), (447, 488), (445, 435)],
	[(258, 686), (355, 670), (416, 629), (477, 569), (511, 502), (503, 449)]]
MIROIR = np.diag([-1.0, 1, 1, 1])


def _le_long(p, ligne):
	"""Distance de chaque point à une ligne brisée, et où il en est (0 au début, 1 au bout)."""
	ligne = np.array(ligne, float)
	pas = np.linalg.norm(np.diff(ligne, axis=0), axis=1)
	mieux, ou = np.full(len(p), np.inf), np.zeros(len(p))
	for i in range(len(pas)):
		d = ligne[i + 1] - ligne[i]
		t = np.clip((p - ligne[i]) @ d / (d @ d), 0, 1)
		loin = np.linalg.norm(p - ligne[i] - t[:, None] * d, axis=1)
		la = loin < mieux
		mieux = np.where(la, loin, mieux)
		ou = np.where(la, (pas[:i].sum() + t * pas[i]) / pas.sum(), ou)
	return mieux, ou


class Aile:
	"""Une aile ouverte, en mètres, sa racine à [ancre] sur le dos."""

	def __init__(self, ancre, echelle, tourner):
		f = glb.Fichier(source("demon-ailes-deus369"))
		m = next(x for x in f.mailles() if x["peau"] is not None)
		liens, inv = f.peau(m["peau"])
		w = m["a"]["WEIGHTS_0"].astype(np.float64)
		w /= w.sum(1, keepdims=True)
		j = m["a"]["JOINTS_0"].astype(int)
		peau = np.einsum("nk,nkab->nab", w, (f.mondes()[0][liens] @ inv)[j])
		p = np.einsum("nab,nb->na", peau, np.c_[m["a"]["POSITION"], np.ones(len(w))])[:, :3] @ A_PLAT.T
		n = np.einsum("nab,nb->na", np.linalg.inv(peau[:, :3, :3]).transpose(0, 2, 1), m["a"]["NORMAL"].astype(np.float64)) @ A_PLAT.T
		noms = f.noms()
		d_aile = [k for k, x in enumerate(liens) if noms[x].split("_")[0] in ["spine.%03d" % i for i in range(6, 13)]]
		tient = np.where(np.isin(j, d_aile), w, 0).sum(1)
		faces = m["faces"][(tient[m["faces"]] > 0.5).all(1)]
		gardes, faces = np.unique(faces, return_inverse=True)
		p, n = p[gardes], n[gardes]
		self.F = faces.reshape(-1, 3)
		p, n = self._fermer(p, n)
		self.face = p[:, :2].copy()     # vue de face, pour les os et pour la peinture
		milieu = p.mean(0)
		_, _, axes = np.linalg.svd(p - milieu, full_matrices=False)
		z = lambda xy: milieu[2] - ((np.array(xy) - milieu[:2]) @ axes[2][:2]) / axes[2][2]
		racine = np.array([*BRAS[0], z(BRAS[0])])
		self.place = lambda q: ancre + (tourner @ ((np.asarray(q, float) - racine) * echelle).T).T
		self.P = self.place(p)
		self.N = n @ tourner.T
		self.N /= np.linalg.norm(self.N, axis=1, keepdims=True)
		self.normale = tourner @ (axes[2] * np.sign(axes[2][2]))
		self.pivot = lambda xy: self.place([xy[0], xy[1], z(xy)])
		self._accrocher()

	def _fermer(self, p, n):
		"""La racine était cousue à la robe de l'auteur : on bouche le trou."""
		_, lieu = np.unique(np.round(p, 2), axis=0, return_inverse=True)
		lieu = lieu.ravel()
		aretes = {}
		for f in self.F:
			for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
				aretes.setdefault((min(lieu[a], lieu[b]), max(lieu[a], lieu[b])), []).append((a, b))
		bord = [x[0] for x in aretes.values() if len(x) == 1]
		ici = np.array([p[a] for a, _ in bord])
		vers = ici.mean(0) - p.mean(0)
		k = len(p)
		p, n = np.concatenate([p, ici.mean(0)[None]]), np.concatenate([n, (vers / np.linalg.norm(vers))[None]])
		self.F = np.concatenate([self.F, [(b, a, k) for a, b in bord]])
		print("  trou de la racine bouché :", len(bord), "côtés, de", ici.min(0).round(0), "à", ici.max(0).round(0))
		return p, n

	def _accrocher(self):
		d_bras, t_bras = _le_long(self.face, BRAS)
		d, t = zip(*(_le_long(self.face, x) for x in NERVURES))
		d, t = np.array(d), np.array(t)
		k = d.argmin(0)
		s = t[k, np.arange(len(k))]
		self.os = ["Aile", "Aile_bout"] + ["Nervure_%d" % (i + 1) for i in range(6)] + ["Griffe_%d" % (i + 1) for i in range(6)]
		w = np.zeros((len(self.P), len(self.os)))
		bout = peinture.marche(0.34, 0.54, t_bras)
		au_bras = np.where((d_bras < 15) | ((t_bras > 0.93) & (d_bras < 34)), 1.0, 0.0)
		au_bras = np.maximum(au_bras, 1 - peinture.marche(0.0, 0.1, s))
		w[:, 0], w[:, 1] = au_bras * (1 - bout), au_bras * bout
		plie = peinture.marche(0.35, 0.65, s)
		for i in range(6):
			la = np.where(k == i, 1 - au_bras, 0)
			w[:, 2 + i], w[:, 8 + i] = la * (1 - plie), la * plie
		self.J = np.argsort(-w, axis=1)[:, :4]
		self.W = np.take_along_axis(w, self.J, 1)
		self.W /= self.W.sum(1, keepdims=True)

	def pivots(self):
		milieu = [(np.array(x[2]) + np.array(x[3])) / 2 for x in NERVURES]
		return np.array([self.pivot(BRAS[0]), self.pivot((150, 592))] + [self.pivot(x[0]) for x in NERVURES] + [self.pivot(x) for x in milieu])

	def parents(self):
		return [None, "Aile"] + ["Aile" if i < 3 else "Aile_bout" for i in range(6)] + ["Nervure_%d" % (i + 1) for i in range(6)]

	def bouger(self, ouvre, leve, arriere, bombe):
		"""[image, os, 4, 4] : ce que fait chaque os de l'aile. Un nombre par image.
		[ouvre] : 1 ouverte, 0 repliée. [leve], [arriere], [bombe] : en degrés."""
		piv, n = self.pivots(), len(ouvre)
		autour = lambda k, axe, a: _autour(piv[k], axe, a)
		ferme = 1 - ouvre
		m = np.zeros((n, len(self.os), 4, 4))
		m[:, 0] = autour(0, (0, 1, 0), arriere) @ autour(0, (0, 0, 1), leve) @ autour(0, self.normale, 34 * ferme)
		m[:, 1] = m[:, 0] @ autour(1, self.normale, 10 * ferme) @ autour(1, (0, 0, 1), 0.55 * leve)
		for i in range(6):
			porte = m[:, 0 if i < 3 else 1]
			le_long = self.pivot(NERVURES[i][3]) - self.pivot(NERVURES[i][0])
			travers = np.cross(self.normale, le_long / np.linalg.norm(le_long))
			m[:, 2 + i] = porte @ autour(2 + i, self.normale, -(110 - i) * ferme) @ autour(2 + i, travers, 0.6 * bombe)
			m[:, 8 + i] = m[:, 2 + i] @ autour(8 + i, travers, bombe) @ autour(8 + i, self.normale, 30 * ferme)
		return m

	def poser_sur(self, c, dos, gestes, maillage_, matiere):
		"""Ajoute les deux ailes au corps. [gestes] : nom -> (ouvre, leve, arriere, bombe), un par image."""
		k = c.n(dos)
		suit = {g: x[:, k] @ np.linalg.inv(c.repos[k]) for g, x in c.gestes.items()}
		fait = {g: self.bouger(*gestes[g]) for g in c.gestes}
		piv = self.pivots()
		for cote, miroir in (("G", np.eye(4)), ("D", MIROIR)):
			debut = len(c.os)
			for i, (nom, parent) in enumerate(zip(self.os, self.parents())):
				repos = np.eye(4)
				repos[:3, 3] = miroir[:3, :3] @ piv[i]
				c.ajouter_os("%s_%s" % (nom, cote), "%s_%s" % (parent, cote) if parent else dos, repos,
					{g: suit[g] @ (miroir @ fait[g][:, i] @ miroir) @ repos for g in c.gestes})
			c.morceaux.append({"maillage": maillage_, "matiere": matiere, "P": self.P @ miroir[:3, :3], "N": self.N @ miroir[:3, :3], "UV": self.uv(),
				"J": self.J + debut, "W": self.W.copy(), "F": self.F if cote == "G" else self.F[:, ::-1]})
		return ["%s_%s" % (o, x) for x in "GD" for o in self.os]

	def uv(self):
		bas, cote = self._cadre()
		q = (self.face - bas) / cote
		return np.stack([q[:, 0], 1 - q[:, 1]], 1)

	def _cadre(self):
		bas, haut = self.face.min(0), self.face.max(0)
		cote = (haut - bas).max() * 1.02
		return (bas + haut) / 2 - cote / 2, cote

	def peindre(self, cote):
		"""Membrane rouge sang, veines sombres, nervures presque noires. Rend couleur, relief, état."""
		fin = cote * 2
		bas, taille = self._cadre()
		y, x = np.mgrid[0:fin, 0:fin]
		p = np.stack([bas[0] + (x.ravel() + 0.5) / fin * taille, bas[1] + (1 - (y.ravel() + 0.5) / fin) * taille], 1)
		d_bras, t_bras = _le_long(p, BRAS)
		d, t = zip(*(_le_long(p, x) for x in NERVURES))
		d, t = np.array(d), np.array(t)
		k = d.argmin(0)
		pres, s = d[k, np.arange(len(k))], t[k, np.arange(len(k))]
		p3 = np.c_[p, np.zeros(len(p))]
		os_ = np.maximum(1 - peinture.marche(9, 15, d_bras), 1 - peinture.marche(5.5, 9.5, pres))
		griffe = np.maximum(peinture.marche(0.9, 0.97, s) * (1 - peinture.marche(14, 20, pres)), peinture.marche(0.86, 0.94, t_bras) * (1 - peinture.marche(26, 34, d_bras)))
		tordu = p3 + 9 * np.stack([peinture.nuages(p3 / 22, g, 3) - 0.5 for g in (1, 2, 3)], 1)
		veine, _ = peinture.fentes(tordu / np.array([30, 30, 30]), 5)
		fine, _ = peinture.fentes(tordu / 11, 7)
		veines = np.exp(-(veine * 30 / 1.1) ** 2) * 0.8 + np.exp(-(fine * 11 / 0.55) ** 2) * 0.3
		taches, grain = peinture.nuages(p3 / 60, 9, 4), peinture.nuages(p3 / 5, 13, 3)
		tendue = peinture.marche(8, 34, pres)                    # au milieu, la membrane est plus fine et plus claire
		bord = peinture.marche(0.72, 1.0, s) * (1 - os_)
		rouge = np.array([0.30, 0.012, 0.010]) * (0.55 + 0.75 * taches)[:, None] * (0.6 + 0.75 * tendue)[:, None]
		rouge = rouge + np.array([0.16, 0.022, 0.006]) * (tendue * taches)[:, None]
		rouge = rouge * (1 - 0.45 * np.clip(veines, 0, 1))[:, None] * (1 - 0.55 * bord)[:, None] * (0.88 + 0.24 * grain)[:, None]
		sombre = np.array([0.075, 0.010, 0.009]) * (0.6 + 0.9 * grain)[:, None]
		corne = np.array([0.045, 0.034, 0.030]) * (0.7 + 0.8 * grain)[:, None]
		couleur = rouge * (1 - os_[:, None]) + sombre * os_[:, None]
		couleur = couleur * (1 - griffe[:, None]) + corne * griffe[:, None]
		haut = (0.9 * np.clip(veines, 0, 1) + 1.2 * peinture.nuages(p3 * np.array([1 / 40, 1 / 9, 1]), 15, 3) * (1 - os_) + 0.5 * grain).reshape(fin, fin)
		pas = taille / fin
		gx = (np.roll(haut, -1, 1) - np.roll(haut, 1, 1)) / (2 * pas)
		gy = (np.roll(haut, -1, 0) - np.roll(haut, 1, 0)) / (2 * pas)
		n = np.stack([-gx, gy, np.ones_like(gx) * 1.6], 2)
		n /= np.linalg.norm(n, axis=2, keepdims=True)
		etat = np.stack([np.ones(len(p)), np.clip(0.62 + 0.2 * os_ + 0.16 * (grain - 0.5) - 0.12 * tendue, 0.3, 1), np.zeros(len(p))], 1)
		return (maillage.reduire(peinture._vers_l_ecran(couleur).reshape(fin, fin, 3), 2), maillage.droites(maillage.reduire(n * 0.5 + 0.5, 2)),
			maillage.reduire(etat.reshape(fin, fin, 3), 2))


def _autour(pivot, axe, degres):
	"""[image, 4, 4] : tourner autour d'un point."""
	m = np.stack([glb.rot4(axe, a) for a in degres])
	m[:, :3, 3] = pivot - m[:, :3, :3] @ pivot
	return m


def courbe(images, cles):
	"""Passe par toutes les clés (instant de 0 à 1, valeur), en douceur."""
	t, v = np.array([k[0] for k in cles], float), np.array([k[1] for k in cles], float)
	x = np.linspace(0, 1, images)
	i = np.clip(np.searchsorted(t, x, side="right") - 1, 0, len(t) - 2)
	pente = np.zeros(len(t))
	if len(t) > 2:
		a, b = np.diff(v)[:-1] / np.diff(t)[:-1], np.diff(v)[1:] / np.diff(t)[1:]
		pente[1:-1] = np.where(a * b > 0, 2 * a * b / np.where(a * b > 0, a + b, 1), 0)
	l = t[i + 1] - t[i]
	u = (x - t[i]) / l
	return ((2 * u ** 3 - 3 * u ** 2 + 1) * v[i] + (u ** 3 - 2 * u ** 2 + u) * l * pente[i] + (-2 * u ** 3 + 3 * u ** 2) * v[i + 1] + (u ** 3 - u ** 2) * l * pente[i + 1])
