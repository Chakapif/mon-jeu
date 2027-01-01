"""mannequin.py : pose les pièces de Talos à partir de quelques réglages (bassin, buste, pieds, mains). Une bibliothèque, pas une commande.

Repère de l'atelier : Z vers le haut, Talos regarde -Y, sa gauche (« g ») est en +X. Mètres et degrés.
Une pose est un dictionnaire ; ce qui manque vaut zéro :
  bassin        (dx, dy, dz)   le bassin, depuis sa place de repos
  bassin_tour   (rx, ry, rz)   rx : il penche en avant ; ry : il penche vers sa droite ; rz : il tourne vers sa gauche
  torse         (rx, ry, rz)   le buste sur le bassin (la taille)
  epauliere_g   (rx, ry, rz)   l'épaulière sur le buste
  bras_g, avant_bras_g, main_g (rx, ry, rz)   chacun sur la pièce d'avant
  main_g_vers   (x, y, z)      ou bien : où va le poignet ; l'épaule et le coude suivent. coude_g : degrés, tourne le coude autour de l'axe épaule-poignet
  main_g_tour   (rx, ry, rz)   la main, dans le monde et non plus sur l'avant-bras
  pied_g        (dx, dy, dz)   la cheville, depuis sa place de repos, dans le monde : un pied posé ne bouge pas quand le corps bouge
  pied_g_tour   (rx, ry, rz)   le pied, dans le monde (rx > 0 : sur la pointe)
  genou_g       degrés, tourne le genou autour de l'axe hanche-cheville
Pareil avec _d. Chaque pièce tourne d'un bloc autour de son pivot : rien ne se tord.
"""
import re

import numpy as np

COTES = ("g", "d")


def axe(direction, degres):
	d = np.asarray(direction, float)
	d = d / np.linalg.norm(d)
	a = np.radians(degres)
	K = np.array([[0, -d[2], d[1]], [d[2], 0, -d[0]], [-d[1], d[0], 0]])
	return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K


def tour(angles):
	rx, ry, rz = angles
	return axe((0, 0, 1), rz) @ axe((0, 1, 0), ry) @ axe((1, 0, 0), rx)


def unite(v):
	return v / max(np.linalg.norm(v), 1e-12)


def _repere(a, n):
	a = unite(a)
	return np.stack([a, n, np.cross(a, n)], 1)


_TOURS = ("bassin_tour", "torse", "epauliere", "bras", "avant_bras", "main")


def miroir(pose):
	"""La même pose, gauche et droite échangées."""
	autre = {}
	for cle, valeur in pose.items():
		nom = re.sub(r"_(g|d)(?=$|_)", lambda m: "_d" if m.group(1) == "g" else "_g", cle)
		v = np.asarray(valeur, float)
		if v.ndim == 0:
			v = -v  # genou, coude
		elif cle.endswith("_vers") or cle == "bassin" or (cle.startswith("pied") and not cle.endswith("_tour")):
			v = v * np.array([-1.0, 1.0, 1.0])
		else:
			v = v * np.array([1.0, -1.0, -1.0])
		autre[nom] = v
	return autre


def des_deux_cotes(pose_gauche):
	"""Une pose donnée pour le côté gauche (clés en _g) et ce qui est au milieu : la droite fait pareil, en miroir."""
	milieu = {k: v for k, v in pose_gauche.items() if not re.search(r"_g(?=$|_)", k)}
	gauche = {k: v for k, v in pose_gauche.items() if re.search(r"_g(?=$|_)", k)}
	return {**milieu, **gauche, **miroir(gauche)}


class Mannequin:
	def __init__(self, pivots):
		"""pivots : {nom de l'os: (x, y, z)} au repos, dans le repère de l'atelier."""
		self.p = {nom: np.asarray(v, float) for nom, v in pivots.items()}
		self.manque = {}

	def _deux_os(self, depart, but, haut, bas, bout, normale_voulue, vrille):
		"""Deux pièces bout à bout (cuisse et jambe, bras et avant-bras) qui plient dans un plan, comme une charnière.
		Rend les deux rotations et où arrive le bout."""
		v1 = self.p[bas] - self.p[haut]
		v2 = self.p[bout] - self.p[bas]
		l1, l2 = np.linalg.norm(v1), np.linalg.norm(v2)
		n0 = unite(np.cross(v1, v2))
		ecart = but - depart
		d = float(np.clip(np.linalg.norm(ecart), abs(l1 - l2) * 1.02 + 1e-3, (l1 + l2) * 0.999))
		# Ce qui manque pour atteindre le but (0 : atteint) : un membre tendu à fond n'arrive pas, et le pied ou la main décroche.
		self.manque[bout] = max(self.manque.get(bout, 0.0), float(np.linalg.norm(ecart)) - d)
		u = unite(ecart)
		n = normale_voulue - (normale_voulue @ u) * u
		n = unite(n) if np.linalg.norm(n) > 1e-6 else unite(np.cross(u, (0.3, 0.5, 0.8)))
		n = axe(u, vrille) @ n
		a = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		h = np.sqrt(max(l1 * l1 - a * a, 0.0))
		w = np.cross(u, n)
		milieu = depart + u * a + w * h
		fin = depart + u * d
		r1 = _repere(milieu - depart, n) @ _repere(v1, n0).T
		r2 = _repere(fin - milieu, n) @ _repere(v2, n0).T
		return r1, r2, n0

	def coudes(self, pose):
		"""Pour une pose dont les bras sont donnés par leurs angles mais dont « main_*_vers » vaut déjà la place du poignet :
		l'angle « coude_* » qui fait retrouver le même bras quand c'est la main qui vise."""
		angles = {}
		sans = {k: v for k, v in pose.items() if not k.endswith("_vers") and not k.startswith("coude")}
		voulu = self.poser(sans)
		for c in COTES:
			br, ab, ma = "bras_" + c, "avant_bras_" + c, "main_" + c
			n0 = unite(np.cross(self.p[ab] - self.p[br], self.p[ma] - self.p[ab]))
			n_voulue = voulu[br][0] @ n0
			u = unite(voulu[ma][1] - voulu[br][1])
			depart = voulu["torse"][0] @ n0
			depart = unite(depart - (depart @ u) * u)
			angles["coude_" + c] = float(np.degrees(np.arctan2(np.cross(depart, n_voulue) @ u, depart @ n_voulue)))
		return angles

	def poser(self, pose):
		"""Rend {os: (rotation 3×3, place du pivot)} : un point x de la pièce va en R (x - pivot au repos) + place."""
		g = lambda cle: np.asarray(pose.get(cle, (0.0, 0.0, 0.0)), float)
		p = self.p
		R, Q = {}, {}

		def suivre(nom, parent):
			Q[nom] = R[parent] @ (p[nom] - p[parent]) + Q[parent]

		R["bassin"] = tour(g("bassin_tour"))
		Q["bassin"] = p["bassin"] + g("bassin")
		R["torse"] = R["bassin"] @ tour(g("torse"))
		suivre("torse", "bassin")
		for c in COTES:
			ep, br, ab, ma = "epauliere_" + c, "bras_" + c, "avant_bras_" + c, "main_" + c
			R[ep] = R["torse"] @ tour(g(ep))
			suivre(ep, "torse")
			suivre(br, "torse")
			if ma + "_vers" in pose:
				v1 = p[ab] - p[br]
				v2 = p[ma] - p[ab]
				n0 = unite(np.cross(v1, v2))
				R[br], R[ab], _ = self._deux_os(Q[br], g(ma + "_vers"), br, ab, ma, R["torse"] @ n0, float(pose.get("coude_" + c, 0.0)))
			else:
				R[br] = R["torse"] @ tour(g(br))
				R[ab] = R[br] @ tour(g(ab))
			suivre(ab, br)
			suivre(ma, ab)
			R[ma] = tour(g(ma + "_tour")) if ma + "_tour" in pose else R[ab] @ tour(g(ma))
			cu, ja, pi = "cuisse_" + c, "jambe_" + c, "pied_" + c
			suivre(cu, "bassin")
			v1 = p[ja] - p[cu]
			v2 = p[pi] - p[ja]
			n0 = unite(np.cross(v1, v2))
			lacet = axe((0, 0, 1), g(pi + "_tour")[2] * 0.5 + g("bassin_tour")[2] * 0.5)
			R[cu], R[ja], _ = self._deux_os(Q[cu], p[pi] + g(pi), cu, ja, pi, lacet @ n0, float(pose.get("genou_" + c, 0.0)))
			suivre(ja, cu)
			suivre(pi, ja)
			R[pi] = tour(g(pi + "_tour"))
		return {nom: (R[nom], Q[nom]) for nom in R}


DOUCEURS = {
	"doux": lambda u: u * u * (3 - 2 * u),
	"part": lambda u: u * u,            # part lentement, arrive vite : une chute
	"arrive": lambda u: 1 - (1 - u) ** 2,  # part vite, arrive lentement : un effort qui s'épuise
	"tombe": lambda u: u ** 2.6,
	"droit": lambda u: u,
}


def derouler(cles, par_seconde=30):
	"""cles : [(seconde, pose, douceur)] ; un réglage absent d'une clé garde sa valeur d'avant. Rend [(seconde, pose complète)], image par image."""
	pleines = []
	courant = {}
	for cle in cles:
		t, pose = cle[0], cle[1]
		courant = {**courant, **{k: np.asarray(v, float) for k, v in pose.items()}}
		pleines.append((float(t), dict(courant), cle[2] if len(cle) > 2 else "doux"))
	# Un réglage qui paraît tard vaut sa première valeur depuis le début.
	for k in pleines[-1][1]:
		premier = next(p[k] for _, p, _ in pleines if k in p)
		for _, p, _ in pleines:
			p.setdefault(k, premier)
	duree = pleines[-1][0]
	images = []
	for i in range(int(round(duree * par_seconde)) + 1):
		t = min(i / par_seconde, duree)
		k = max(j for j in range(len(pleines)) if pleines[j][0] <= t + 1e-9)
		k = min(k, len(pleines) - 2)
		(t0, a, _), (t1, b, douceur) = pleines[k], pleines[k + 1]
		u = DOUCEURS[douceur](float(np.clip((t - t0) / max(t1 - t0, 1e-9), 0.0, 1.0)))
		images.append((t, {cle: a[cle] * (1 - u) + b[cle] * u for cle in b}))
	return images
