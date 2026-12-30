"""Ce que partagent les fabriques : où sont les choses, les images, et les contrôles de sortie."""

import os
import tempfile

import numpy as np
import OpenImageIO as oiio

import corps
import glb

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "..", "assets", "mines", "personnages")
IMAGES = os.environ.get("MINES_ORIGINAUX", "")
FICHES = {}
COUCHES = ("Death", "SeRelever", "Mort")  # tout le corps touche le sol, pas seulement les pieds


def source(nom):
	"""Une copie du fichier téléchargé : $MINES_ORIGINAUX/<nom>/<un seul .glb>."""
	dossier = os.path.join(IMAGES, nom)
	return os.path.join(dossier, next(x for x in sorted(os.listdir(dossier)) if x.endswith(".glb")))


# --- Images : [ligne du haut d'abord, colonne, rouge vert bleu], de 0 à 1 -------------------------

def ouvrir_image(octets):
	with tempfile.NamedTemporaryFile(suffix=".png" if octets[:4] == b"\x89PNG" else ".jpg") as f:
		f.write(octets)
		f.flush()
		brut = oiio.ImageSpec()
		brut.attribute("oiio:UnassociatedAlpha", 1)  # la couleur telle quelle, même sous le transparent
		entree = oiio.ImageInput.open(f.name, brut)
		p = np.asarray(entree.read_image(oiio.FLOAT)).reshape(entree.spec().height, entree.spec().width, -1)
		entree.close()
	return p if p.shape[2] >= 3 else np.repeat(p[..., :1], 3, 2)


def lire_image(nom, numero):
	return ouvrir_image((glb.Fichier(source(nom)) if isinstance(nom, str) else nom).image(numero))


def ecrire_image(p, nom, qualite=88):
	p = np.clip(np.asarray(p, np.float32), 0, 1)
	fiche = oiio.ImageSpec(p.shape[1], p.shape[0], p.shape[2], "uint8")
	fiche.attribute("compression", "webp:%d" % qualite)
	fiche.attribute("oiio:UnassociatedAlpha", 1)
	image = oiio.ImageBuf(fiche)
	image.set_pixels(oiio.ROI.All, np.ascontiguousarray(p))
	os.makedirs(SORTIE, exist_ok=True)
	chemin = os.path.join(SORTIE, nom + ".webp")
	if not image.write(chemin):
		raise RuntimeError(image.geterror())
	return nom + ".webp"


# --- Le modèle fini ----------------------------------------------------------------------------

def sommet_du_crane(c, os_, nom="Head_end", hauteur=None):
	"""Le jeu mesure un ennemi du sol à cet os."""
	k = c.n(os_)
	tous = [x["P"][(x["J"][:, 0] == k) & (x["W"][:, 0] > 0.6)] for x in c.morceaux]
	haut = hauteur or np.concatenate(tous)[:, 1].max()
	repos = c.repos[k].copy()
	repos[1, 3] = haut
	c.ajouter_os(nom, os_, repos)
	return haut


def ranger(c, nom, matieres, images, pieds=(), armes=(), sur=(), libres=()):
	"""Pose chaque geste au sol, écrit le modèle, note ses mesures. [sur] : les os des pieds, si les mains
	peuvent toucher terre. [libres] : les gestes qui passent sous le sol exprès."""
	fiche = {"triangles": int(sum(len(x["F"]) for x in c.morceaux)), "points": int(sum(len(x["P"]) for x in c.morceaux)), "gestes": {}}
	hors = [c.n(o) for o in armes if o in c.os]
	corps_seul = [{**x, **{k: x[k][ici] for k in ("P", "J", "W")}} for x in c.morceaux if x["maillage"] == "Corps" for ici in [~np.isin(x["J"][:, 0], hors)] if ici.any()]
	for g in (x for x in c.gestes if x not in libres):
		c.au_sol(g, armes, seuls=() if g in COUCHES else sur)
	for g, poses in c.gestes.items():
		p = c.poser(poses, corps_seul)
		fiche["gestes"][g] = {"duree_s": round((len(poses) - 1) / corps.IPS, 3), "bas_m": np.round([p[..., 1].min(), p[..., 1].min(1).max()], 3).tolist(),
			"haut_m": round(float(p[..., 1].max()), 2), "large_m": round(float(np.ptp(p[..., 0], axis=1).max()), 2),
			"allure_m_s": round(c.allure(g, pieds, 0.06), 2) if pieds else 0.0}
	os.makedirs(SORTIE, exist_ok=True)
	c.ecrire(os.path.join(SORTIE, nom + ".glb"), nom, matieres, images)
	fiche["os"] = len(c.os)
	fiche["poids_ko"] = os.path.getsize(os.path.join(SORTIE, nom + ".glb")) // 1024
	FICHES[nom] = fiche
	print(nom, {k: v for k, v in fiche.items() if k != "gestes"})
	for g, x in fiche["gestes"].items():
		print("   ", g, x)
