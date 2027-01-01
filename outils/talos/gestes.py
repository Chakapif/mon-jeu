"""gestes.py : les gestes de Talos, écrits dans son fichier, et leurs mesures.

    python3 outils/talos/gestes.py talos-pieces.glb talos.glb [mesures.json]

talos-pieces.glb vient de decouper.py : le corps en pièces sur son squelette, sans geste. Ici on ajoute
se tenir, dormir, s'éveiller, marcher, lever le pied, frapper des mains, tomber à genoux, rester à genoux,
se relever, arracher son pied du sol, tomber vaincu. Les poses sont données par mannequin.py ; chaque pièce tourne d'un bloc.
Puis chaque geste est mesuré, image par image, sur tous les sommets : largeur, point le plus bas, et
glissement des pieds posés. Sans Blender : numpy, quelques secondes.
"""
import json
import os
import re
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mannequin  # noqa: E402
from mannequin import des_deux_cotes, miroir  # noqa: E402

PAR_SECONDE = 30
## De l'atelier (Z en haut, il regarde -Y) au fichier (Y en haut, il regarde +Z).
VERS_FICHIER = np.array([[1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, -1.0, 0.0]])
REGLAGES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts", "bdd", "data", "mondes", "labyrinthe", "talos.json")


# --- Le fichier ---------------------------------------------------------------------------

def lire(fichier):
	with open(fichier, "rb") as f:
		d = f.read()
	n = struct.unpack("<I", d[12:16])[0]
	return json.loads(d[20:20 + n]), bytearray(d[20 + n + 8:])


def ecrire(fichier, j, binaire):
	binaire = bytes(binaire) + b"\0" * (-len(binaire) % 4)
	j["buffers"][0]["byteLength"] = len(binaire)
	texte = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
	texte += b" " * (-len(texte) % 4)
	with open(fichier, "wb") as f:
		f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(texte) + 8 + len(binaire)))
		f.write(struct.pack("<I4s", len(texte), b"JSON") + texte)
		f.write(struct.pack("<I4s", len(binaire), b"BIN\0") + binaire)


def tableau(j, binaire, numero):
	a = j["accessors"][numero]
	vue = j["bufferViews"][a["bufferView"]]
	genre = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
	combien = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
	debut = vue.get("byteOffset", 0) + a.get("byteOffset", 0)
	return np.frombuffer(bytes(binaire[debut:debut + a["count"] * combien * np.dtype(genre).itemsize]), genre).reshape(a["count"], combien)


def ajouter(j, binaire, valeurs, genre, bornes=False):
	valeurs = np.ascontiguousarray(valeurs, "<f4")
	binaire.extend(b"\0" * (-len(binaire) % 4))
	j["bufferViews"].append({"buffer": 0, "byteOffset": len(binaire), "byteLength": valeurs.nbytes})
	binaire.extend(valeurs.tobytes())
	a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": 5126, "count": len(valeurs), "type": genre}
	if bornes:
		a["min"] = [float(valeurs.min())]
		a["max"] = [float(valeurs.max())]
	j["accessors"].append(a)
	return len(j["accessors"]) - 1


def _locale(noeud):
	m = np.eye(4)
	if "matrix" in noeud:
		return np.array(noeud["matrix"], float).reshape(4, 4).T
	if "rotation" in noeud:
		x, y, z, w = noeud["rotation"]
		m[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
			[2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
			[2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
	m[:3, 3] = noeud.get("translation", (0, 0, 0))
	return m


class Corps:
	"""Le squelette lu dans le fichier : les os, leurs parents, leur place au repos."""

	def __init__(self, j, binaire):
		self.j, self.binaire = j, binaire
		noeuds = j["nodes"]
		for n in noeuds:
			n.pop("scale", None)  # 0,9999999 : une poussière de l'écriture
		self.parent = {e: i for i, n in enumerate(noeuds) for e in n.get("children", [])}
		self.os = list(j["skins"][0]["joints"])
		self.nom = {i: noeuds[i]["name"] for i in self.os}
		self.numero = {nom: i for i, nom in self.nom.items()}
		self.repos = {}

		def monde(i):
			if i not in self.repos:
				self.repos[i] = (monde(self.parent[i]) if i in self.parent else np.eye(4)) @ _locale(noeuds[i])
			return self.repos[i]

		for i in self.os:
			monde(i)
		# Du plus proche de la racine au plus loin.
		self.os.sort(key=lambda i: self._rang(i))
		self.pivots = {self.nom[i]: VERS_FICHIER.T @ self.repos[i][:3, 3] for i in self.os}
		self.mannequin = mannequin.Mannequin(self.pivots)

	def _rang(self, i):
		return 0 if i not in self.parent else 1 + self._rang(self.parent[i])

	def mondes(self, pose):
		"""Les matrices des os dans le fichier, pour une pose de l'atelier."""
		M = {}
		for nom, (R, Q) in self.mannequin.poser(pose).items():
			m = np.eye(4)
			m[:3, :3] = VERS_FICHIER @ R @ VERS_FICHIER.T
			m[:3, 3] = VERS_FICHIER @ Q
			M[self.numero[nom]] = m
		return M

	def sommets(self, maillage=0):
		"""Rend (positions au repos, os de chaque sommet), dans le fichier."""
		P, O = [], []
		joints = self.j["skins"][0]["joints"]
		for primitive in self.j["meshes"][maillage]["primitives"]:
			A = primitive["attributes"]
			P.append(tableau(self.j, self.binaire, A["POSITION"]).astype(float))
			J = tableau(self.j, self.binaire, A["JOINTS_0"]).astype(int)
			W = tableau(self.j, self.binaire, A["WEIGHTS_0"]).astype(float)
			O.append(np.array(joints)[J[np.arange(len(J)), W.argmax(1)]])
			if W.max(1).min() < 0.999:
				raise SystemExit("un sommet tient à plusieurs os : les pièces doivent rester rigides")
		return np.concatenate(P), np.concatenate(O)


def _quaternion(R):
	t = np.trace(R)
	if t > 0:
		s = np.sqrt(t + 1.0) * 2
		q = [(R[2, 1] - R[1, 2]) / s, (R[0, 2] - R[2, 0]) / s, (R[1, 0] - R[0, 1]) / s, 0.25 * s]
	elif R[0, 0] > R[1, 1] and R[0, 0] > R[2, 2]:
		s = np.sqrt(1.0 + R[0, 0] - R[1, 1] - R[2, 2]) * 2
		q = [0.25 * s, (R[0, 1] + R[1, 0]) / s, (R[0, 2] + R[2, 0]) / s, (R[2, 1] - R[1, 2]) / s]
	elif R[1, 1] > R[2, 2]:
		s = np.sqrt(1.0 + R[1, 1] - R[0, 0] - R[2, 2]) * 2
		q = [(R[0, 1] + R[1, 0]) / s, 0.25 * s, (R[1, 2] + R[2, 1]) / s, (R[0, 2] - R[2, 0]) / s]
	else:
		s = np.sqrt(1.0 + R[2, 2] - R[0, 0] - R[1, 1]) * 2
		q = [(R[0, 2] + R[2, 0]) / s, (R[1, 2] + R[2, 1]) / s, 0.25 * s, (R[1, 0] - R[0, 1]) / s]
	q = np.array(q)
	return q / np.linalg.norm(q)


def inscrire(corps, nom, images):
	"""Écrit le geste [nom] dans le fichier. images : [(seconde, pose)]."""
	j, binaire = corps.j, corps.binaire
	temps = np.array([t for t, _ in images], "f4")
	tours = {i: [] for i in corps.os}
	places = []
	for _, pose in images:
		M = corps.mondes(pose)
		for i in corps.os:
			parent = corps.parent.get(i)
			amont = M[parent] if parent in M else corps.repos[parent] if parent is not None else np.eye(4)
			locale = np.linalg.inv(amont) @ M[i]
			q = _quaternion(locale[:3, :3])
			if tours[i] and tours[i][-1] @ q < 0:
				q = -q
			tours[i].append(q)
			if parent not in M:
				places.append(locale[:3, 3])
	entree = ajouter(j, binaire, temps.reshape(-1, 1), "SCALAR", bornes=True)
	geste = {"name": nom, "channels": [], "samplers": []}

	def piste(noeud, valeurs, genre, quoi):
		geste["samplers"].append({"input": entree, "output": ajouter(j, binaire, valeurs, genre), "interpolation": "LINEAR"})
		geste["channels"].append({"sampler": len(geste["samplers"]) - 1, "target": {"node": noeud, "path": quoi}})

	for i in corps.os:
		piste(i, np.array(tours[i]), "VEC4", "rotation")
	racine = next(i for i in corps.os if corps.parent.get(i) not in corps.os)
	piste(racine, np.array(places), "VEC3", "translation")
	j.setdefault("animations", []).append(geste)


# --- Mesurer ------------------------------------------------------------------------------

def mesurer(corps, images, P, O, vitesse_m_s=0.0):
	"""Sur tous les sommets, image par image : largeur, épaisseur, point le plus bas (et la pièce qui le porte), sommet ; et le
	glissement des pieds posés, d'une image à la suivante. Un geste sur place se mesure comme si le corps avançait à [vitesse_m_s]."""
	large, epais, bas, haut = 0.0, 0.0, np.inf, 0.0
	plus_basse = ""
	large_sous = {}
	glisse = 0.0
	avant = {}
	# Les points d'appui de chaque pied : ses sommets les plus bas au repos.
	semelles = {}
	for c in mannequin.COTES:
		i = corps.numero["pied_" + c]
		s = P[O == i]
		semelles[c] = s[s[:, 1] < s[:, 1].min() + 0.05]
	corps.mannequin.manque = {}
	for t, pose in images:
		M = corps.mondes(pose)
		tout = np.empty_like(P)
		for i in corps.os:
			quels = O == i
			delta = M[i] @ np.linalg.inv(corps.repos[i])
			tout[quels] = P[quels] @ delta[:3, :3].T + delta[:3, 3]
		large = max(large, tout[:, 0].max() - tout[:, 0].min())
		epais = max(epais, tout[:, 2].max() - tout[:, 2].min())
		if tout[:, 1].min() < bas:
			bas = tout[:, 1].min()
			plus_basse = corps.nom[int(O[tout[:, 1].argmin()])]
		haut = max(haut, tout[:, 1].max())
		for plafond in (7.0, 10.0):
			sous = tout[tout[:, 1] < plafond]
			large_sous[plafond] = max(large_sous.get(plafond, 0.0), sous[:, 0].max() - sous[:, 0].min())
		for c in mannequin.COTES:
			i = corps.numero["pied_" + c]
			delta = M[i] @ np.linalg.inv(corps.repos[i])
			s = semelles[c] @ delta[:3, :3].T + delta[:3, 3]
			s[:, 2] += vitesse_m_s * t  # il regarde +Z dans le fichier
			pose_au_sol = s[:, 1].max() < 0.03
			if pose_au_sol and avant.get(c) is not None:
				glisse = max(glisse, float(np.abs(s[:, [0, 2]] - avant[c][:, [0, 2]]).max()))
			avant[c] = s if pose_au_sol else None
	return {"largeur_m": round(float(large), 2), "epaisseur_m": round(float(epais), 2), "plus_bas_m": round(float(bas), 3), "piece_la_plus_basse": plus_basse, "sommet_m": round(float(haut), 2),
		"largeur_sous_7_m": round(float(large_sous[7.0]), 2), "largeur_sous_10_m": round(float(large_sous[10.0]), 2),
		"glissement_par_image_m": round(glisse, 4), "but_manque_m": {k: round(v, 3) for k, v in corps.mannequin.manque.items() if v > 0.002}, "duree_s": round(float(images[-1][0]), 2)}


# --- Les gestes ---------------------------------------------------------------------------

def _reglages():
	with open(REGLAGES, encoding="utf-8") as f:
		return json.load(f)


## Debout : les pieds rapprochés, les bras le long du corps. Tout geste part de là et y revient.
DEBOUT = des_deux_cotes({
	"pied_g": (-0.55, 0.0, 0.0),
	"bras_g": (0.0, 9.0, 0.0), "avant_bras_g": (-4.0, 15.0, 0.0), "main_g": (0.0, 0.0, 0.0),
	"epauliere_g": (0.0, 0.0, 0.0),
	"bassin": (0.0, 0.0, 0.0), "bassin_tour": (0.0, 0.0, 0.0), "torse": (0.0, 0.0, 0.0),
	"pied_g_tour": (0.0, 0.0, 0.0), "genou_g": 0.0,
})


def _des_deux(cle, valeur):
	"""« _s » dans une clé (main_s_vers, bras_s) : des deux côtés, en miroir ; la valeur donnée est celle de gauche."""
	gauche = re.sub(r"_s(?=$|_)", "_g", cle)
	return des_deux_cotes({gauche: valeur}) if gauche != cle else {cle: valeur}


def sur(base, **regles):
	"""La pose [base], avec quelques réglages changés."""
	pose = dict(base)
	for cle, valeur in regles.items():
		pose.update(_des_deux(cle, valeur))
	return pose


def plus(pose, **ecarts):
	"""Ajoute des écarts aux réglages de [pose]."""
	r = dict(pose)
	for cle, valeur in ecarts.items():
		for k, v in _des_deux(cle, valeur).items():
			r[k] = np.asarray(r.get(k, 0.0), float) + np.asarray(v, float)
	return r


def un_pas(depuis, vers, debut_s, duree_s, pied, avance, leve_m, pointe=10.0, combien=8):
	"""Les clés d'un pas : le pied [pied] (« g » ou « d ») quitte le sol, avance de [avance] (dx, dy) en l'air et se repose, sans
	glisser : il ne bouge à plat que levé. La pose passe de [depuis] à [vers] pendant ce temps."""
	cles = []
	base = np.asarray(depuis.get("pied_" + pied, (0.0, 0.0, 0.0)), float)
	for i in range(1, combien + 1):
		u = i / combien
		doux = u * u * (3 - 2 * u)
		en_l_air = float(np.clip((u - 0.12) / 0.76, 0.0, 1.0))
		va = en_l_air * en_l_air * (3 - 2 * en_l_air)
		pose = {k: np.asarray(depuis.get(k, 0.0), float) * (1 - doux) + np.asarray(vers.get(k, depuis.get(k, 0.0)), float) * doux for k in {**depuis, **vers}}
		pose["pied_" + pied] = base + np.array([avance[0] * va, avance[1] * va, leve_m * np.sin(np.pi * u) ** 0.85])
		pose["pied_%s_tour" % pied] = (pointe * np.sin(np.pi * u) * (1.0 - 1.5 * u), 0.0, 0.0)
		cles.append((debut_s + duree_s * u, pose, "droit"))
	return cles


def geste_debout():
	"""Il se tient : une machine qui tourne au ralenti. Le poids passe d'une jambe à l'autre, les épaulières suivent avec retard."""
	cles = []
	duree = 6.0
	for i in range(25):
		a = 2 * np.pi * i / 24
		cles.append((duree * i / 24, plus(DEBOUT,
			bassin=(0.10 * np.sin(a), 0.0, -0.035 - 0.035 * np.cos(2 * a)), bassin_tour=(0.0, 0.8 * np.sin(a), 0.0),
			torse=(1.0 + 1.0 * np.sin(2 * a - 0.6), -1.2 * np.sin(a), 1.5 * np.sin(a - 0.4)),
			epauliere_s=(0.0, 1.5 * np.sin(2 * a - 1.2), 0.0), bras_s=(1.5 * np.sin(2 * a - 0.9), 0.0, 0.0),
			avant_bras_s=(2.0 * np.sin(2 * a - 1.4), 0.0, 0.0)), "droit"))
	return cles, {"boucle": True}


ENDORMI = plus(DEBOUT, bassin=(0.0, -0.05, -0.12), torse=(17.0, 0.0, 0.0), epauliere_s=(0.0, -5.0, 0.0), bras_s=(-6.0, 0.0, 0.0), avant_bras_s=(-8.0, 3.0, 0.0), main_s=(10.0, 0.0, 0.0))


def geste_endormi():
	"""Avant le combat : affaissé, immobile, comme une statue."""
	return [(0.0, ENDORMI), (1.0, ENDORMI)], {"boucle": True}


def geste_eveil():
	"""Il s'éveille, par à-coups, comme un mécanisme grippé qui se débloque cran par cran. Dure ce que dure l'éveil du combat."""
	d = 2.5
	return [
		(0.0, ENDORMI),
		(0.18 * d, plus(ENDORMI, torse=(-3.0, 0.0, 0.0), epauliere_s=(0.0, 2.0, 0.0)), "arrive"),
		(0.26 * d, plus(ENDORMI, torse=(-2.0, 0.0, 0.0), epauliere_s=(0.0, 1.0, 0.0))),
		(0.42 * d, plus(ENDORMI, torse=(-9.0, 0.0, 5.0), bassin=(0.0, 0.0, 0.05), epauliere_s=(0.0, 6.0, 0.0), avant_bras_s=(6.0, 0.0, 0.0)), "arrive"),
		(0.50 * d, plus(ENDORMI, torse=(-8.0, 0.0, 4.0), bassin=(0.0, 0.0, 0.04), epauliere_s=(0.0, 4.0, 0.0), avant_bras_s=(5.0, 0.0, 0.0))),
		(0.70 * d, plus(DEBOUT, torse=(-5.0, 0.0, -6.0), bassin=(0.0, 0.03, 0.10), epauliere_s=(0.0, 7.0, 0.0), bras_s=(4.0, -3.0, 0.0), avant_bras_s=(-10.0, -4.0, 0.0)), "arrive"),
		(0.86 * d, plus(DEBOUT, torse=(2.0, 0.0, 1.0), bassin=(0.0, 0.0, -0.10), epauliere_s=(0.0, -2.0, 0.0)), "part"),
		(d, DEBOUT),
	], {}


def geste_marche():
	"""Il marche sur place : le corps avancerait à « vitesse_m_s », et un pied posé ne glisse pas. Le bassin tombe sur le pied qui se pose."""
	r = _reglages()["corps"]
	pas_m, pas_s = float(r["pas_m"]), float(r["pas_s"])
	duree = 2.0 * pas_s
	appui = 0.60  # la part du cycle où un pied est posé
	vitesse = pas_m / (appui * duree) * 1.0
	demi = vitesse * appui * duree / 2.0
	leve = 0.85
	combien = 44
	cles = []

	def pied(phase):
		"""Où est la cheville, de 0 à 1 : posé et reculant, puis levé et ramené. Rend (avance, hauteur, pointe)."""
		if phase < appui:
			return demi - 2.0 * demi * phase / appui, 0.0, 0.0
		u = (phase - appui) / (1.0 - appui)
		# Il ne repart vers l'avant qu'une fois décollé, et se pose sans avancer.
		v = float(np.clip((u - 0.1) / 0.8, 0.0, 1.0))
		s = v * v * (3 - 2 * v)
		return -demi + 2.0 * demi * s, leve * np.sin(np.pi * u) ** 0.7, 16.0 * np.sin(np.pi * u) * (1.0 - 1.6 * u)

	for i in range(combien + 1):
		phase = i / combien
		ag, hg, pg = pied(phase)
		ad, hd, pd = pied((phase + 0.5) % 1.0)
		a = 2 * np.pi * phase
		# Le poids : vers le pied gauche quand il porte seul (autour de 0,3), vers le droit autour de 0,8.
		cote = 0.34 * np.sin(a - 0.3)
		# Le bassin tombe juste après chaque pose (phase 0 et 0,5) et remonte au milieu de l'appui.
		chute = -0.13 - 0.11 * np.cos(2 * a - 0.9)
		cles.append((duree * phase, plus(DEBOUT,
			pied_g=(0.0, -ag, hg), pied_g_tour=(pg, 0.0, 0.0), pied_d=(0.0, -ad, hd), pied_d_tour=(pd, 0.0, 0.0),
			bassin=(cote, 0.0, chute), bassin_tour=(2.0, 2.2 * np.sin(a - 0.3), 5.0 * np.cos(a)),
			torse=(3.0 + 1.5 * np.cos(2 * a - 1.2), -2.6 * np.sin(a - 0.3), -8.0 * np.cos(a - 0.25)),
			epauliere_s=(0.0, 2.2 * np.cos(2 * a - 1.6), 0.0),
			bras_g=(7.0 * np.cos(a), 0.0, 0.0), bras_d=(-7.0 * np.cos(a), 0.0, 0.0),
			avant_bras_g=(5.0 * np.cos(a - 0.5) - 3.0, 0.0, 0.0), avant_bras_d=(-5.0 * np.cos(a - 0.5) - 3.0, 0.0, 0.0)), "droit"))
	return cles, {"boucle": True, "vitesse_m_s": round(vitesse, 3), "pas_m": round(2 * demi, 3), "pose_pied_g_s": 0.0, "pose_pied_d_s": round(duree / 2, 3)}


def geste_lever_pied():
	"""Il lève le pied gauche, haut, le tient, puis l'abat. Le temps d'avant le coup est l'annonce de l'écrasement du combat."""
	r = _reglages()
	annonce = float(r["attaques"]["ecrasement"]["annonce_s"])
	haut = float(r["corps"]["leve_m"])
	porte = plus(DEBOUT, bassin=(-0.62, 0.05, -0.05), bassin_tour=(0.0, -3.0, 0.0), torse=(0.0, 4.0, 0.0))
	leve = plus(porte, pied_g=(0.15, -0.9, haut), pied_g_tour=(-14.0, 0.0, 0.0), bassin=(-0.08, 0.1, 0.12), torse=(-5.0, 1.0, -4.0),
		bras_s=(0.0, -5.0, 0.0), avant_bras_g=(-14.0, -6.0, 0.0), avant_bras_d=(10.0, 6.0, 0.0), epauliere_s=(0.0, 4.0, 0.0))
	tenu = plus(leve, pied_g=(0.0, -0.25, 0.28), bassin=(0.0, 0.0, 0.04), torse=(-3.0, 0.0, 0.0))
	frappe = plus(DEBOUT, pied_g=(0.1, -1.5, 0.0), bassin=(0.15, -0.55, -0.42), bassin_tour=(6.0, 2.0, 0.0), torse=(12.0, -2.0, 3.0),
		bras_s=(10.0, -3.0, 0.0), avant_bras_s=(-12.0, 0.0, 0.0), epauliere_s=(0.0, -6.0, 0.0))
	rebond = plus(frappe, bassin=(0.0, 0.0, 0.16), torse=(-5.0, 0.0, 0.0), epauliere_s=(0.0, 5.0, 0.0))
	retour = plus(DEBOUT, pied_g=(0.1, -1.5, 0.0), bassin=(0.1, -0.7, -0.1))
	fin = plus(DEBOUT, pied_g=(0.0, 0.0, 0.0), pied_d=(0.0, 0.0, 0.0))
	return [
		(0.0, DEBOUT),
		(0.28 * annonce, porte, "doux"),
		(0.72 * annonce, leve, "arrive"),
		(annonce - 0.14, tenu, "doux"),
		(annonce, frappe, "tombe"),
		(annonce + 0.22, rebond, "arrive"),
		(annonce + 0.55, frappe, "doux"),
		(annonce + 1.2, retour, "doux"),
	] + un_pas(retour, plus(DEBOUT, pied_g=(0.1, -1.5, 0.0), bassin=(0.05, -1.5, -0.14)), annonce + 1.2, 0.8, "d", (0.0, -1.5), 0.6) + [
		(annonce + 2.5, plus(DEBOUT, pied_g=(0.1, -1.5, 0.0), pied_d=(0.0, -1.5, 0.0), bassin=(0.05, -1.5, 0.0)), "doux"),
	], {"coup_s": round(annonce, 3), "avance_m": 1.5}


def _mains(corps, pose):
	"""Pour les gestes où les mains visent un point : où sont les poignets dans [pose], comment la main est tournée, et
	l'angle du coude qui redonne exactement la même pose. Le geste part ainsi de la pose debout sans à-coup."""
	P = corps.mannequin.poser(pose)
	vers = {"main_g_vers": P["main_g"][1], "main_d_vers": P["main_d"][1]}
	tours = {}
	for c, s_ in (("g", 1.0), ("d", -1.0)):
		b, a = np.asarray(pose.get("bras_" + c, (0, 0, 0)), float), np.asarray(pose.get("avant_bras_" + c, (0, 0, 0)), float)
		tours["main_%s_tour" % c] = (b[0] + a[0], b[1] + a[1], b[2] + a[2])  # juste tant que le bras ne tourne que dans un plan
	return {**vers, **tours, **corps.mannequin.coudes({**pose, **vers})}


def geste_frappe_mains(corps):
	"""Il frappe le sol des deux mains : il se dresse, les bras montent, puis tout le buste tombe avec elles."""
	r = _reglages()["attaques"]["main"]
	annonce = float(r["annonce_s"])
	debout = {**DEBOUT, **_mains(corps, DEBOUT)}
	arme = sur(plus(debout, bassin=(0.0, 0.25, 0.14), bassin_tour=(-4.0, 0.0, 0.0), torse=(-14.0, 0.0, 0.0), epauliere_s=(0.0, 12.0, 0.0)),
		main_g_vers=(3.3, -1.6, 11.2), main_d_vers=(-3.3, -1.6, 11.2), main_s_tour=(-150.0, 0.0, 0.0))
	haut = sur(plus(arme, bassin=(0.0, 0.1, 0.05), torse=(-4.0, 0.0, 0.0)), main_g_vers=(3.1, -0.9, 11.9), main_d_vers=(-3.1, -0.9, 11.9))
	coup = sur(plus(debout, bassin=(0.0, -1.3, -2.0), bassin_tour=(28.0, 0.0, 0.0), torse=(42.0, 0.0, 0.0), epauliere_s=(0.0, -8.0, 0.0)),
		main_g_vers=(2.8, -6.6, 1.3), main_d_vers=(-2.8, -6.6, 1.3), main_s_tour=(-82.0, 0.0, 0.0))
	ecrase = plus(coup, bassin=(0.0, -0.1, -0.18), torse=(4.0, 0.0, 0.0), epauliere_s=(0.0, -5.0, 0.0))
	pousse = sur(plus(debout, bassin=(0.0, -0.6, -1.0), bassin_tour=(12.0, 0.0, 0.0), torse=(22.0, 0.0, 0.0)),
		main_g_vers=(3.0, -4.6, 3.2), main_d_vers=(-3.0, -4.6, 3.2), main_s_tour=(-60.0, 0.0, 0.0))
	fin = debout
	return [
		(0.0, fin),
		(0.55 * annonce, arme, "doux"),
		(annonce - 0.12, haut, "doux"),
		(annonce, coup, "tombe"),
		(annonce + 0.18, ecrase, "arrive"),
		(annonce + 0.75, coup, "doux"),
		(annonce + 1.35, pousse, "doux"),
		(annonce + 2.3, fin, "doux"),
	], {"coup_s": round(annonce, 3), "portee_m": 8.0}


def _a_genoux(corps):
	"""À genoux : les pieds restent à plat où ils étaient, les genoux sont au sol devant, le buste affaissé, les mains par terre."""
	debout = {**DEBOUT, **_mains(corps, DEBOUT)}
	return sur(plus(debout, bassin=(0.0, -1.72, -2.28), bassin_tour=(6.0, 0.0, 0.0), torse=(50.0, 0.0, 0.0), epauliere_s=(0.0, -10.0, 0.0)),
		main_g_vers=(3.5, -5.7, 1.2), main_d_vers=(-3.5, -5.7, 1.2), main_s_tour=(-78.0, 0.0, 0.0))


def geste_tombe_a_genoux(corps):
	"""Il tombe à genoux : il vacille, les genoux cèdent et cognent le sol, le buste suit, les mains arrêtent la chute."""
	debout = {**DEBOUT, **_mains(corps, DEBOUT)}
	genoux = _a_genoux(corps)
	vacille = plus(debout, bassin=(0.22, 0.12, 0.05), bassin_tour=(-3.0, 3.0, 0.0), torse=(-8.0, 4.0, 6.0), epauliere_s=(0.0, 6.0, 0.0))
	cede = sur(plus(debout, bassin=(0.0, -1.55, -2.10), bassin_tour=(2.0, 0.0, 0.0), torse=(4.0, 0.0, -3.0), epauliere_s=(0.0, 9.0, 0.0)),
		main_g_vers=(4.3, -2.2, 3.4), main_d_vers=(-4.3, -2.2, 3.4), main_s_tour=(-20.0, 0.0, 0.0))
	cogne = plus(cede, bassin=(0.0, -0.17, -0.16), torse=(10.0, 0.0, 3.0), epauliere_s=(0.0, -14.0, 0.0))
	tasse = plus(genoux, bassin=(0.0, 0.0, -0.05), torse=(5.0, 0.0, 0.0), epauliere_s=(0.0, -6.0, 0.0))
	return [
		(0.0, debout),
		(0.32, vacille, "arrive"),
		(0.80, cede, "tombe"),
		(0.92, cogne, "arrive"),
		(1.30, tasse, "part"),
		(1.60, genoux, "doux"),
	], {"genoux_au_sol_s": 0.8, "mains_au_sol_s": 1.3}


def geste_a_genoux(corps):
	"""À genoux, sonné : c'est là qu'on le frappe. Il pèse sur ses mains, le buste pend et cherche à se redresser, sans y arriver."""
	genoux = _a_genoux(corps)
	cles = []
	duree = 4.0
	for i in range(25):
		a = 2 * np.pi * i / 24
		effort = max(np.sin(a), 0.0) ** 2
		cles.append((duree * i / 24, plus(genoux, bassin=(0.05 * np.sin(a), 0.0, 0.06 * effort - 0.02), torse=(-5.0 * effort + 1.5 * np.sin(2 * a), 1.5 * np.sin(a), 2.0 * np.sin(a - 0.5)),
			epauliere_s=(0.0, 5.0 * effort - 2.0, 0.0)), "droit"))
	return cles, {"boucle": True}


def geste_se_releve(corps):
	"""Il se relève, plus en colère : il pousse sur ses mains, se dresse d'un coup, plus haut qu'avant, les bras écartés, puis retombe en garde."""
	debout = {**DEBOUT, **_mains(corps, DEBOUT)}
	genoux = _a_genoux(corps)
	pousse = plus(genoux, bassin=(0.0, 0.15, 0.25), torse=(-14.0, 0.0, 0.0), epauliere_s=(0.0, 8.0, 0.0))
	monte = sur(plus(debout, bassin=(0.0, -0.5, -0.9), bassin_tour=(4.0, 0.0, 0.0), torse=(6.0, 0.0, 0.0), epauliere_s=(0.0, 6.0, 0.0)),
		main_g_vers=(4.4, -2.6, 4.2), main_d_vers=(-4.4, -2.6, 4.2), main_s_tour=(-35.0, 0.0, 0.0))
	colere = sur(plus(debout, bassin=(0.0, 0.12, 0.30), bassin_tour=(-5.0, 0.0, 0.0), torse=(-13.0, 0.0, 0.0), epauliere_s=(0.0, 16.0, 0.0)),
		main_g_vers=(5.5, -2.4, 6.9), main_d_vers=(-5.5, -2.4, 6.9), main_s_tour=(-30.0, 0.0, 0.0))
	secoue = plus(colere, torse=(3.0, 0.0, 9.0), bassin=(0.0, 0.0, -0.06))
	secoue2 = plus(colere, torse=(1.0, 0.0, -9.0), bassin=(0.0, 0.0, -0.03))
	garde = plus(debout, bassin=(0.0, 0.0, -0.16), torse=(5.0, 0.0, 0.0), epauliere_s=(0.0, -4.0, 0.0))
	return [
		(0.0, genoux),
		(0.45, pousse, "doux"),
		(1.05, monte, "part"),
		(1.50, colere, "arrive"),
		(1.72, secoue, "doux"),
		(1.94, secoue2, "doux"),
		(2.16, colere, "doux"),
		(2.55, garde, "tombe"),
		(2.95, debout, "doux"),
	], {"debout_s": 1.5, "colere_s": 1.5}


def geste_abattu(corps):
	"""Vaincu : à genoux, ses bras cèdent, le buste tombe face contre terre et n'en bouge plus."""
	genoux = _a_genoux(corps)
	cede = sur(plus(genoux, bassin=(0.0, -0.1, 0.05), torse=(-6.0, 0.0, 5.0), epauliere_s=(0.0, 6.0, 0.0)),
		main_g_vers=(4.0, -6.0, 1.3), main_d_vers=(-3.9, -5.9, 1.3))
	tombe = sur(plus(genoux, bassin=(0.0, -0.45, -0.02), torse=(22.0, 0.0, 6.0), epauliere_s=(0.0, -16.0, 0.0)),
		main_g_vers=(4.9, -6.4, 1.0), main_d_vers=(-4.6, -7.0, 1.0), main_s_tour=(-88.0, 0.0, 0.0))
	repose = plus(tombe, torse=(-2.5, 0.0, 0.0), epauliere_s=(0.0, 5.0, 0.0))
	return [
		(0.0, genoux),
		(0.45, cede, "doux"),
		(1.05, tombe, "tombe"),
		(1.25, repose, "arrive"),
		(1.6, tombe, "doux"),
	], {"au_sol_s": 1.05}


def geste_arrache_pied():
	"""Son pied gauche est pris dans le sol : il tire, le corps s'arc-boute de l'autre côté, rien ne vient ; puis le pied cède d'un coup."""
	pris = plus(DEBOUT, pied_g=(0.0, 0.0, -0.32))
	tire = plus(pris, bassin=(-0.45, 0.1, 0.05), bassin_tour=(0.0, -7.0, 0.0), torse=(-4.0, 8.0, -8.0), epauliere_s=(0.0, 6.0, 0.0), bras_g=(0.0, -10.0, 0.0), avant_bras_g=(-18.0, 0.0, 0.0))
	force = plus(tire, bassin=(-0.10, 0.0, 0.04), torse=(-2.0, 3.0, -3.0), pied_g=(0.0, 0.0, 0.05))
	lache = plus(tire, bassin=(0.1, 0.0, -0.06), torse=(1.0, -2.0, 2.0))
	cede = plus(DEBOUT, pied_g=(0.25, -0.2, 1.35), pied_g_tour=(-18.0, 0.0, 0.0), bassin=(-0.95, 0.25, 0.22), bassin_tour=(-3.0, -10.0, 0.0), torse=(-9.0, 10.0, -12.0),
		epauliere_s=(0.0, 12.0, 0.0), bras_g=(0.0, -22.0, 0.0), avant_bras_g=(-25.0, 0.0, 0.0), bras_d=(0.0, 8.0, 0.0))
	rattrape = plus(DEBOUT, pied_g=(0.3, -0.1, 0.0), bassin=(-0.2, 0.05, -0.30), torse=(6.0, -3.0, 4.0), epauliere_s=(0.0, -7.0, 0.0))
	return [
		(0.0, pris),
		(0.50, tire, "doux"),
		(0.80, force, "arrive"),
		(1.00, lache, "doux"),
		(1.30, force, "arrive"),
		(1.42, plus(force, pied_g=(0.0, 0.0, 0.10), bassin=(-0.05, 0.0, 0.03)), "droit"),
		(1.62, cede, "arrive"),
		(1.86, plus(cede, pied_g=(0.05, 0.1, -0.35), bassin=(0.3, -0.1, -0.1), torse=(5.0, -6.0, 8.0)), "doux"),
		(2.05, rattrape, "tombe"),
		(2.60, plus(DEBOUT, pied_g=(0.3, -0.1, 0.0)), "doux"),
	], {"cede_s": 1.42, "enfonce_m": 0.32}


def tous_les_gestes(corps):
	"""Rend {nom: (clés, ce qu'il faut savoir du geste)}."""
	gestes = {
		"debout": geste_debout(), "endormi": geste_endormi(), "eveil": geste_eveil(), "marche": geste_marche(),
		"lever_pied_g": geste_lever_pied(), "frappe_mains": geste_frappe_mains(corps),
		"tombe_a_genoux": geste_tombe_a_genoux(corps), "a_genoux": geste_a_genoux(corps), "se_releve": geste_se_releve(corps),
		"arrache_pied_g": geste_arrache_pied(), "abattu": geste_abattu(corps),
	}
	for nom in ("lever_pied", "arrache_pied"):
		cles, infos = gestes[nom + "_g"]
		gestes[nom + "_d"] = ([(c[0], miroir(c[1])) + tuple(c[2:]) for c in cles], dict(infos))
	return gestes


def fabriquer(entree, sortie, fichier_mesures=""):
	j, binaire = lire(entree)
	j.pop("animations", None)
	corps = Corps(j, binaire)
	P, O = corps.sommets(0)
	mesures = {"pivots_m": {nom: [round(float(x), 3) for x in p] for nom, p in corps.pivots.items()}, "gestes": {}}
	for nom, (cles, infos) in tous_les_gestes(corps).items():
		images = mannequin.derouler(cles, PAR_SECONDE)
		inscrire(corps, nom, images)
		m = {**mesurer(corps, images, P, O, float(infos.get("vitesse_m_s", 0.0))), **infos}
		mesures["gestes"][nom] = m
		print("%-16s %s" % (nom, json.dumps(m, ensure_ascii=False)), flush=True)
	repos = mesurer(corps, [(0.0, {})], P, O)
	mesures["repos_du_modele"] = repos
	print("%-16s %s" % ("(repos du modèle)", json.dumps(repos, ensure_ascii=False)), flush=True)
	# L'ombre des creux est dans la même image que la rugosité et le métal ; rien n'est dessiné de l'intérieur.
	for matiere in j.get("materials", []):
		matiere.pop("doubleSided", None)
		image = matiere.get("pbrMetallicRoughness", {}).get("metallicRoughnessTexture")
		if image is not None:
			matiere["occlusionTexture"] = {"index": image["index"]}
	ecrire(sortie, j, binaire)
	if fichier_mesures:
		with open(fichier_mesures, "w", encoding="utf-8") as f:
			json.dump(mesures, f, ensure_ascii=False, indent="\t")
			f.write("\n")
	print("ÉCRIT %s, %d gestes, %.2f Mo" % (sortie, len(j["animations"]), os.path.getsize(sortie) / 1e6))


if __name__ == "__main__":
	fabriquer(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "")
