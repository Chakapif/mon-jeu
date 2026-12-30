"""Nos signes, à la place des écritures des modèles téléchargés.

Des dessins de mineur, faits de traits droits : ils ne viennent d'aucun livre, d'aucun film et
d'aucune police. `graver` efface une écriture dans les trois images d'une matière, puis creuse
les nôtres, tournés comme on les lit sur le modèle.
"""

import numpy as np

# Chaque trait va de point en point, dans un carré de 1 sur 1, le bas en zéro.
SIGNES = {
	"montagne": [[(0, 0), (0.42, 1), (0.62, 0.6), (0.74, 0.75), (1, 0)], [(0.25, 0.32), (0.55, 0.32)]],
	"gemme": [[(0.5, 0), (1, 0.62), (0.75, 1), (0.25, 1), (0, 0.62), (0.5, 0)], [(0, 0.62), (1, 0.62)]],
	"pioche": [[(0.5, 0), (0.5, 0.92)], [(0, 0.62), (0.28, 0.92), (0.72, 0.92), (1, 0.62)]],
	"marteau": [[(0.5, 0), (0.5, 0.58)], [(0.05, 0.58), (0.95, 0.58), (0.95, 1), (0.05, 1), (0.05, 0.58)]],
	"porte": [[(0.08, 0), (0.08, 0.66), (0.5, 1), (0.92, 0.66), (0.92, 0), (0.08, 0)], [(0.66, 0.3), (0.66, 0.42)]],
	"escalier": [[(0, 0), (0.33, 0), (0.33, 0.33), (0.66, 0.33), (0.66, 0.66), (1, 0.66), (1, 1)]],
	"flamme": [[(0.5, 0), (0.08, 0.36), (0.3, 0.7), (0.38, 0.5), (0.6, 1), (0.92, 0.36), (0.5, 0)]],
	"wagonnet": [[(0, 1), (0.18, 0.38), (0.82, 0.38), (1, 1), (0, 1)], [(0.3, 0.2), (0.18, 0.1), (0.3, 0), (0.42, 0.1), (0.3, 0.2)],
		[(0.7, 0.2), (0.58, 0.1), (0.7, 0), (0.82, 0.1), (0.7, 0.2)]],
	"couronne": [[(0.04, 0), (0.04, 0.9), (0.28, 0.48), (0.5, 1), (0.72, 0.48), (0.96, 0.9), (0.96, 0), (0.04, 0)]],
	"chope": [[(0.05, 0), (0.05, 0.72), (0.68, 0.72), (0.68, 0), (0.05, 0)], [(0.68, 0.56), (1, 0.56), (1, 0.16), (0.68, 0.16)],
		[(0.05, 0.72), (0.16, 0.98), (0.32, 0.82), (0.46, 1), (0.68, 0.72)]],
	"maillon": [[(0.1, 0.4), (0.1, 1), (0.6, 1), (0.6, 0.4), (0.1, 0.4)], [(0.4, 0), (0.4, 0.6), (0.9, 0.6), (0.9, 0), (0.4, 0)]],
	"sablier": [[(0.1, 0), (0.9, 0), (0.1, 1), (0.9, 1), (0.1, 0)]],
}


def _flou(a, fois):
	for _ in range(fois):
		a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 5.0
	return a


def _pres_des_traits(a, seuil):
	"""Là où l'image change plus vite que son fond : les traits d'une écriture."""
	ecart = np.abs(a - _flou(a, 60)).max(axis=2)
	masque = (ecart > seuil).astype(np.float32)
	return _flou(masque, 5) > 0.03


def _reboucher(a, masque):
	"""Remplit un trou avec ce qu'il y a autour, en pente douce."""
	plein = a.copy()
	dehors = ~masque
	if not dehors.any():
		return a
	plein[masque] = a[dehors].mean(axis=0)
	for _ in range(700):
		autour = (np.roll(plein, 1, 0) + np.roll(plein, -1, 0) + np.roll(plein, 1, 1) + np.roll(plein, -1, 1)) / 4.0
		plein[masque] = autour[masque]
	return plein


def effacer(images, zone, seuil=0.035, tout=False):
	"""[zone] : gauche, haut, droite, bas, en parts d'image vue à l'endroit."""
	masque = None
	for p in images:
		coin = _coin(p, zone)
		if tout:
			m = np.zeros(coin.shape[:2], dtype=bool)
			m[2:-2, 2:-2] = True
		else:
			m = _pres_des_traits(coin[..., :3], seuil)
			m[:2], m[-2:], m[:, :2], m[:, -2:] = False, False, False, False
		masque = m if masque is None or masque.shape != m.shape else masque | m
	for p in images:
		coin = _coin(p, zone)
		coin[..., :3] = _reboucher(coin[..., :3], masque)


def _coin(p, zone):
	haut, large = p.shape[:2]
	return p[int((1.0 - zone[3]) * haut):int((1.0 - zone[1]) * haut), int(zone[0] * large):int(zone[2] * large)]


def repere(objet, zone):
	"""Où sont la droite et le haut de celui qui lit, dans l'image : deux vecteurs par mètre."""
	milieu = np.array([(zone[0] + zone[2]) / 2.0, 1.0 - (zone[1] + zone[3]) / 2.0])
	uv = objet.data.uv_layers[0].data
	objet.data.calc_loop_triangles()
	mieux, choisi = 1e9, None
	for t in objet.data.loop_triangles:
		coins = np.array([uv[i].uv for i in t.loops])
		loin = np.abs(coins.mean(0) - milieu).max()
		d = np.linalg.det(np.array([coins[1] - coins[0], coins[2] - coins[0]]))
		if abs(d) > 1e-9:
			ab = np.linalg.solve(np.array([coins[1] - coins[0], coins[2] - coins[0]]).T, milieu - coins[0])
			dedans = ab.min() >= -0.01 and ab.sum() <= 1.01
			if (0.0 if dedans else 1.0 + loin) < mieux:
				mieux, choisi = 0.0 if dedans else 1.0 + loin, (t, coins)
	t, coins = choisi
	points = np.array([objet.data.vertices[i].co for i in t.vertices])
	vers_monde = np.linalg.solve(np.array([coins[1] - coins[0], coins[2] - coins[0]]), np.array([points[1] - points[0], points[2] - points[0]]))
	normale = np.array(t.normal)
	haut = np.array([0.0, 0.0, 1.0]) if abs(normale[2]) < 0.9 else np.array([0.0, 1.0, 0.0])
	haut = haut - normale * haut.dot(normale)
	haut /= np.linalg.norm(haut)
	droite = np.cross(haut, normale)
	vers_image = np.linalg.pinv(vers_monde)  # monde -> image
	return droite @ vers_image, haut @ vers_image


def graver(couleur, orm, relief, objet, zone, rangees, haut_m, creux=1.6, sombre=0.45, marge=1.25):
	"""Écrit les [rangees] de noms de signes au milieu de la [zone], hauts de [haut_m] mètres."""
	droite, haut = repere(objet, zone)
	h, l = couleur.shape[:2]
	centre = np.array([(zone[0] + zone[2]) / 2.0 * l, (1.0 - (zone[1] + zone[3]) / 2.0) * h])
	droite, haut = droite * haut_m * [l, h], haut * haut_m * [l, h]
	distance = np.full((h, l), 1e9, dtype=np.float32)
	ligne, colonne = np.mgrid[0:h, 0:l].astype(np.float32)
	for r, rangee in enumerate(rangees):
		for i, nom in enumerate(rangee):
			pied = centre + droite * ((i - len(rangee) / 2.0) * marge + (marge - 1.0) / 2.0) + haut * (((len(rangees) - 1) / 2.0 - r) * marge * 1.1 - 0.5)
			for trait in SIGNES[nom]:
				for a, b in zip(trait, trait[1:]):
					p, q = pied + droite * a[0] + haut * a[1], pied + droite * b[0] + haut * b[1]
					d = q - p
					t = np.clip(((colonne - p[0]) * d[0] + (ligne - p[1]) * d[1]) / max(d.dot(d), 1e-6), 0.0, 1.0)
					distance = np.minimum(distance, np.hypot(colonne - p[0] - t * d[0], ligne - p[1] - t * d[1]))
	epais = max(np.linalg.norm(haut) * 0.055, 0.9)
	fond = np.clip(1.5 - distance / epais, 0.0, 1.0)
	fond = fond * fond * (3.0 - 2.0 * fond)
	couleur[..., :3] *= (1.0 - fond * sombre)[..., None]
	reduit = fond
	if orm.shape[0] != h:
		pas = h // orm.shape[0]
		reduit = fond[::pas, ::pas]
	orm[..., 0] *= 1.0 - reduit * 0.4
	pente_l, pente_c = np.gradient(-_flou(fond, 1) * creux)
	n = relief[..., :3] * 2.0 - 1.0
	n[..., 0] -= pente_c
	n[..., 1] -= pente_l
	n /= np.linalg.norm(n, axis=2, keepdims=True)
	relief[..., :3] = n * 0.5 + 0.5
