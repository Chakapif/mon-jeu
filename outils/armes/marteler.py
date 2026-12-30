"""Refait l'acier du marteau de guerre d'Isaure : martelé, sombre, usé aux arêtes ; et amincit son manche.

Le « War hammer » de Danila a une bonne forme mais un gris uni, sans grain : en jeu, on dirait
du plastique. Ses arêtes et son cuir restent ; l'acier prend le grain du fer du jeu
(assets/objets/matieres/fer_*, Poly Haven, CC0) et des creux de marteau calculés ici.

    python3 outils/armes/marteler.py <modèle d'origine>.glb assets/armes_heros/marteau.glb
Les images à côté du modèle (marteau_Image_*.jpg) sont récrites avec, comme Godot les range.
"""
import hashlib, io, json, os, re, struct, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom
from scipy.spatial import cKDTree

ACIER = (92, 88, 83)       # le fond, un peu chaud : le ciel violet le refroidit déjà
USE = (158, 152, 142)      # les arêtes frottées
ROUILLE = (84, 60, 44)     # dans les creux
METAL = .78                # au-delà, il ne montre plus que le ciel
CREUX = 40                 # largeur d'un coup de marteau, en pixels (image de 1024)
PROFONDEUR = 4.2
FER = "assets/objets/matieres/fer_%s.jpg"
MANCHE = .068              # m : tout ce qui est plus près de l'axe que ça, c'est le manche
MANCHE_FIN = .033 / .061   # à 6 cm de rayon, la main ne se refermait pas dessus


def lire(fichier):
	b = open(fichier, "rb").read()
	n = struct.unpack("<I", b[12:16])[0]
	return json.loads(b[20:20 + n]), b[28 + n:]


def tuile(fichier, cote, grain=512):
	im = Image.open(fichier).convert("RGB").resize((grain, grain), Image.LANCZOS)
	n = -(-cote // grain)
	return np.tile(np.asarray(im, float) / 255, (n, n, 1))[:cote, :cote]


def nuages(rng, cote, taille):
	n = max(4, cote // taille)
	return np.clip(gaussian_filter(zoom(rng.random((n, n)), cote / n, order=1), taille / 4)[:cote, :cote], 0, 1)


def coups(rng, cote):
	"""La hauteur d'une tôle frappée : chaque point est au fond du coup le plus proche."""
	pas = CREUX * .72
	g = np.stack(np.meshgrid(np.arange(-1, cote / pas + 1), np.arange(-1, cote / pas + 1)), -1).reshape(-1, 2)
	p = (g + rng.uniform(-.42, .42, g.shape)) * pas
	y, x = np.mgrid[:cote, :cote]
	d = cKDTree(p).query(np.stack([x, y], -1).reshape(-1, 2))[0].reshape(cote, cote) / (CREUX / 2)
	return gaussian_filter(np.minimum(d, 1.3) ** 2, 1.6)


def refaire(couleur, orm, relief):
	cote = couleur.shape[0]
	rng = np.random.default_rng(690)
	metal = gaussian_filter((orm[..., 2] > .5).astype(float), .8)[..., None]
	gris = couleur.mean(-1)
	# Le gris d'origine vaut 0,44 sur les plats et monte sur les arêtes frottées.
	arete = np.clip((gris - .47) / .22, 0, 1)
	arete = np.clip(arete * (.55 + .9 * nuages(rng, cote, 24)), 0, 1)[..., None]
	h = coups(rng, cote) * (.65 + .7 * nuages(rng, cote, 120))
	grain = tuile(FER % "c", cote).mean(-1)
	grain = grain / grain.mean()
	sale = np.clip((nuages(rng, cote, 90) - .48) * 4, 0, 1) * np.clip(1.1 - h, 0, 1)
	c = np.array(ACIER) / 255 * (grain ** 1.3 * (.80 + .26 * np.clip(h, 0, 1.4)))[..., None]
	c = c * (1 - .55 * sale[..., None]) + np.array(ROUILLE) / 255 * .55 * sale[..., None]
	c = c * (1 - .8 * arete) + np.array(USE) / 255 * grain[..., None] * .8 * arete
	c = c * metal + couleur * (1 - metal)
	rugueux = np.clip(.50 + .5 * (tuile(FER % "m", cote)[..., 1] - .56) + .16 * sale - .10 * np.clip(h - .5, 0, 1) - .10 * arete[..., 0], .3, .85)
	o = np.stack([np.ones((cote, cote)), rugueux, np.full((cote, cote), METAL)], -1) * metal \
		+ np.stack([np.ones((cote, cote)), orm[..., 1], np.zeros((cote, cote))], -1) * (1 - metal)
	# Les pentes s'ajoutent : arêtes et dragons d'origine, coups de marteau, grain du fer.
	def pentes(n):
		n = n * 2 - 1
		return n[..., :2] / np.maximum(n[..., 2:], .2)
	gy, gx = np.gradient(h * PROFONDEUR)
	p = pentes(relief) + (np.stack([-gx, gy], -1) + .5 * pentes(tuile(FER % "n", cote))) * metal
	n = np.dstack([p, np.ones((cote, cote))])
	n /= np.linalg.norm(n, axis=-1, keepdims=True)
	return c, o, n * .5 + .5


def amincir(d, vues):
	"""Le manche seul, vers son axe : les normales d'un cylindre n'y changent pas, la tête non plus."""
	acces = d["accessors"][d["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
	p = np.frombuffer(vues[acces["bufferView"]], "<f4").reshape(-1, 3).copy()
	manche = np.hypot(p[:, 0], p[:, 2]) < MANCHE
	p[manche] *= (MANCHE_FIN, 1, MANCHE_FIN)
	vues[acces["bufferView"]] = p.astype("<f4").tobytes()


def main(source, sortie):
	d, b = lire(source)
	vues = [b[v.get("byteOffset", 0):][:v["byteLength"]] for v in d["bufferViews"]]
	amincir(d, vues)
	pbr = d["materials"][0]["pbrMetallicRoughness"]
	ou = [d["textures"][t["index"]]["source"] for t in
		(pbr["baseColorTexture"], pbr["metallicRoughnessTexture"], d["materials"][0]["normalTexture"])]
	images = [np.asarray(Image.open(io.BytesIO(vues[d["images"][i]["bufferView"]])).convert("RGB"), float) / 255 for i in ou]
	for i, im in zip(ou, refaire(*images)):
		f = io.BytesIO()
		Image.fromarray((np.clip(im, 0, 1) * 255).round().astype("uint8")).save(f, "JPEG", quality=88, subsampling=0)
		octets = f.getvalue()
		vues[d["images"][i]["bufferView"]] = octets
		a_cote = "%s_%s.jpg" % (sortie[:-4], d["images"][i]["name"])
		open(a_cote, "wb").write(octets)
		if os.path.exists(a_cote + ".import"):
			t = open(a_cote + ".import").read()
			# Godot y garde l'empreinte des pixels, pas celle du fichier.
			empreinte = hashlib.md5(Image.open(io.BytesIO(octets)).convert("RGB").tobytes()).hexdigest()
			open(a_cote + ".import", "w").write(re.sub(r'"md5": "\w+"', '"md5": "%s"' % empreinte, t))
	pbr["metallicFactor"] = 1.0
	tout = b""
	for v, octets in zip(d["bufferViews"], vues):
		v["byteOffset"], v["byteLength"] = len(tout), len(octets)
		tout += octets + b"\0" * (-len(octets) % 4)
	d["buffers"][0]["byteLength"] = len(tout)
	j = json.dumps(d, separators=(",", ":"), ensure_ascii=False).encode()
	j += b" " * (-len(j) % 4)
	open(sortie, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(tout))
		+ struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(tout), 0x004E4942) + tout)


main(*sys.argv[1:3])
