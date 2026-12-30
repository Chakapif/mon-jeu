"""Les deux trolls. Le vieux, énorme et voûté, pour les montagnes ; celui à la masse, pour la porte."""

import numpy as np

import corps
import glb
import maillage
from alleger import alleger
from commun import lire_image, ranger, source, ecrire_image


def _base(f, temoin):
	"""De la peau vers le monde du fichier, là où l'os [temoin] est au repos."""
	liens, inverses = f.peau(0)
	k = f.noeud(temoin)
	return f.mondes()[0][k] @ inverses[liens.index(k)]


def _lourds(f):
	"""Les os qui portent de la peau."""
	liens, _ = f.peau(0)
	return [k for k in liens if any((m["a"]["WEIGHTS_0"][m["a"]["JOINTS_0"] == liens.index(k)] > 0.02).any() for m in f.mailles() if m["peau"] is not None)]


def _alleger_les_os(c, seuil_m, gardes=()):
	"""Retire les os dont le parent fait le même travail, à [seuil_m] près, dans tous les gestes."""
	retires = []
	while True:
		m = {g: c.matrices_de_peau(p[::3]) for g, p in c.gestes.items()}
		meilleur = None
		for k, nom in enumerate(c.os):
			p = c.parent[k]
			if p < 0 or nom in gardes:
				continue
			ecart = 0.0
			for x in c.morceaux:
				w = np.where(x["J"] == k, x["W"], 0).max(1)
				if w.max() <= 0:
					continue
				ici = w > 0
				q = np.concatenate([x["P"][ici], np.ones((ici.sum(), 1))], 1)
				for a in m.values():
					d = np.einsum("tij,vj->tvi", (a[:, k] - a[:, p])[:, :3], q)
					ecart = max(ecart, float((np.linalg.norm(d, axis=2) * w[ici]).max()))
					if ecart > seuil_m:
						break
				if ecart > seuil_m:
					break
			if ecart <= seuil_m and (meilleur is None or ecart < meilleur[0]):
				meilleur = (ecart, k)
				if ecart == 0.0:
					break
		if meilleur is None:
			return retires
		k = meilleur[1]
		p = c.parent[k]
		retires.append(c.os[k])
		table = np.array([(i if i < k else i - 1) if i != k else (p if p < k else p - 1) for i in range(len(c.os))])
		for x in c.morceaux:
			x["J"], x["W"] = corps.quatre_poids(table[x["J"]], x["W"])
		c.parent = [-1 if (q := (p if q0 == k else q0)) < 0 else (q if q < k else q - 1) for i, q0 in enumerate(c.parent) if i != k]
		c.os.pop(k)
		c.repos = np.delete(c.repos, k, 0)
		c.gestes = {g: np.delete(a, k, 1) for g, a in c.gestes.items()}


# --- Le vieux troll --------------------------------------------------------------------------------

GESTES_A = {"Walk": "Walking", "Run": "Run", "Attack": "Attack.Powerfull", "Attack_gauche": "Attack_Left", "Attack_droite": "Attack.Right",
	"Attack_pied": "Attack.Light", "HitRecieve": "HitReact.Front", "HitRecieve_dos": "HitReact.Back", "Death": "Death",
	"Tourne_gauche": "Turn.Left", "Tourne_droite": "Turn.Right", "Menace": "Idle"}
PARENTS_A = {"DEF-shoulder.L": "DEF-spine.003", "DEF-shoulder.R": "DEF-spine.003", "DEF-upper_arm.L": "DEF-shoulder.L", "DEF-upper_arm.R": "DEF-shoulder.R",
	"DEF-thigh.L": "DEF-spine", "DEF-thigh.R": "DEF-spine", "DEF-pelvis.L": "DEF-spine", "DEF-pelvis.R": "DEF-spine"}
"""Le squelette de l'auteur passe par des os de commande, que l'on ne garde pas."""


def vieux_troll():
	f = glb.Fichier(source("troll-timsblends"))
	bruts = f.noms()
	court = lambda k: bruts[k].rsplit("_", 1)[0]
	gardes = _lourds(f)
	place = {court(k): k for k in gardes}
	parents = {place[a]: place[b] for a, b in PARENTS_A.items()}
	noms = {k: court(k).replace("DEF-", "") for k in gardes}
	noms[place["DEF-spine.006"]], noms[place["DEF-spine.003"]] = "Head", "Body"
	base = _base(f, bruts[place["DEF-spine"]])
	monde = np.linalg.inv(base)  # la peau de l'auteur est déjà debout, face vers +Z
	c, fond, inv = corps.depuis_la_peau(f, monde, base, gardes, parents, {g: (s, *f.bornes_du_geste(s)) for g, s in GESTES_A.items()}, noms)
	liens, _ = f.peau(0)
	remplace = corps.vers_l_ancetre(f, liens, set(gardes))
	tete = f.mondes()[0]
	morceaux = []
	for m in f.mailles():
		if m["peau"] is not None:
			x = corps.peau_du_morceau(f, m, c, monde, base, noms, remplace)
		else:  # les dents, portées par un os de commande de la tête
			k = place["DEF-spine.006"]
			x = corps.piece_rigide(m, monde @ base @ np.linalg.inv(inv[k]) @ np.linalg.inv(tete[k]) @ tete[m["noeud"]], c.n("Head"))
		morceaux.append({**x, "maillage": "Corps", "matiere": f.j["materials"][m["matiere"]]["name"]})
	return f, c, morceaux


def vieux_troll_fini():
	f, c, m = vieux_troll()
	c.morceaux = m
	# Son attente dure 14 s. On en garde le souffle calme, qui se répète, et le moment où il écarte les bras.
	attente = c.gestes["Menace"]
	c.gestes["Idle"], c.gestes["Menace"] = attente[108:180].copy(), attente[20:110].copy()
	c.boucler("Idle", 8)
	c.gestes["charge"] = c.gestes["Run"].copy()  # les deux noms que cherche le grand troll du jeu (elephant.gd)
	c.gestes["sonne"] = np.repeat(c.gestes["Idle"][:1], 49, 0)
	tour = np.linspace(0, 2 * np.pi, 49)
	for os_, fort in (("spine.002", 5), ("spine.004", 9), ("Head", 9)):
		c.tourner_monde("sonne", os_, (0, 0, 1), fort * np.sin(tour))
		c.tourner_monde("sonne", os_, (1, 0, 0), fort * (1 - np.cos(tour)) * 0.6)
	c.boucles.add("sonne")
	_finir(c, 5.2, "vieux_troll", f, {"HardSurface": 3000, "Limbs Torso Head HandsFeet": 6600, "TeethEye": 420}, ("foot.L", "toe.L", "foot.R", "toe.R"),
		("Walk", "Run", "charge"), 0.008, mains=[("Attack", "forearm." + cote, [o for o in c.os if o.endswith(cote) and o.split(".")[0] in ("hand", "palm", "thumb", "f_index", "f_pinky")]) for cote in "LR"])


# --- Le troll à la masse -----------------------------------------------------------------------------

GESTES_B = {"Idle": "idle", "Idle_long": "idle_break", "Walk": "walk", "Run": "run", "Attack": "attack2", "Attack_balaye": "attack1",
	"HitRecieve": "take_damage", "Death": "death"}


def troll_a_la_masse():
	f = glb.Fichier(source("troll-sjunior3d"))
	bruts = f.noms()
	liens, _ = f.peau(0)
	gardes = _lourds(f)
	main = next(k for k in liens if "RArmPalm" in bruts[k])
	noms = {k: bruts[k].replace("cave_troll_", "").replace("_dnu", "") for k in gardes}
	for morceau, nom in (("Hub003Bone001_068", "Head"), ("Hub002_030", "Body"), ("Hub001_05", "Hip"), ("LLegAnkle", "Foot_L"), ("RLegAnkle", "Foot_R"), ("RArmPalm", "Hand_R"),
			("LArmPalm", "Hand_L")):
		noms[next(k for k in gardes if bruts[k].replace("cave_troll_", "").startswith(morceau))] = nom
	base = _base(f, bruts[main])
	c, fond, inv = corps.depuis_la_peau(f, np.eye(4), base, gardes, {}, {g: (s, *f.bornes_du_geste(s)) for g, s in GESTES_B.items()}, noms)
	remplace = corps.vers_l_ancetre(f, liens, set(gardes))
	monde = f.mondes()[0]
	c.morceaux = []
	for m in f.mailles():
		if m["peau"] is not None:
			x = corps.peau_du_morceau(f, m, c, np.eye(4), base, noms, remplace)
		else:
			x = corps.piece_rigide(m, base @ np.linalg.inv(inv[main]) @ np.linalg.inv(monde[main]) @ monde[m["noeud"]], c.n("Hand_R"))
		c.morceaux.append({**x, "maillage": "Corps", "matiere": f.j["materials"][m["matiere"]]["name"]})
	masse_seule = next(x for x in c.morceaux if x["matiere"] == "weapon_mat")
	# Un os à elle : on peut la faire tomber, et elle ne compte pas quand on pose les pieds au sol.
	repos = c.repos[c.n("Hand_R")].copy()
	repos[:3, 3] = masse_seule["P"].mean(0)
	c.ajouter_os("Arme", "Hand_R", repos)
	masse_seule["J"][:, 0] = c.n("Arme")
	_finir(c, 3.0, "troll_a_la_masse", f, {"troll_body_mat": 6300, "tanga_mat": 400, "weapon_mat": 560, "hair_mat": 772}, ("Foot_L", "Foot_R"),
		("Walk", "Run"), 0.012, a_part=("hair_mat",))


def _un_cycle(c, geste):
	"""Une marche enregistrée plusieurs fois de suite : on n'en garde qu'une."""
	p = c.gestes[geste][:, :, :3, 3]
	n = len(p)
	for parts in (4, 3, 2):
		k = round((n - 1) / parts)
		pres = [(float(np.linalg.norm(p[i:n] - p[:n - i], axis=2).max()), i) for i in range(max(k - 3, 10), min(k + 4, n - 1))]
		if pres and min(pres)[0] < 0.4:
			c.gestes[geste] = c.gestes[geste][:min(pres)[1] + 1].copy()
			print("  un cycle de", geste, ":", min(pres)[1] + 1, "images sur", n, "écart", round(min(pres)[0], 3), "m")
			return True
	return False


def _finir(c, taille_m, nom, f, budgets, pieds, marches, seuil_m, a_part=(), mains=()):
	"""À la taille, au milieu, allégé, une seule image, écrit."""
	corps_seul = [x for x in c.morceaux if x["matiere"] not in ("HardSurface", "weapon_mat")]
	attente = c.poser(c.gestes["Idle"], corps_seul)
	haut, milieu = np.median(attente[..., 1].max(1)), (attente.min((0, 1)) + attente.max((0, 1))) / 2
	s = taille_m / haut
	grandir(c, s)
	c.repos[:, :3, 3] -= np.array([milieu[0], 0, milieu[2]]) * s
	for x in c.morceaux:
		x["P"] -= np.array([milieu[0], 0, milieu[2]]) * s
	for g in c.gestes:
		c.deplacer(g, -np.array([milieu[0], 0, milieu[2]]) * s)
	print(nom, "échelle", s, "os retirés", _alleger_les_os(c, seuil_m, ("Head", "Body", "Hip", "Arme", *pieds)))
	for g in marches:
		print("  avancée retirée,", g, c.sur_place(g, c.os[0], garder=1.0))
	repos = c.repos[c.n("Head")].copy()
	repos[1, 3] = taille_m  # le jeu mesure un ennemi du sol à cet os : sa vraie hauteur, voûté, au repos
	c.ajouter_os("Head_end", "Head", repos)
	finis = []
	for matieres, triangles in budgets.items():
		lot = corps.reunir([x for x in c.morceaux if x["matiere"] in matieres.split()])
		finis += alleger(lot, triangles)
		print("  ", matieres, sum(len(x["F"]) for x in lot), "->", sum(len(x["F"]) for x in finis), "en tout")
	numero = {m["name"]: m for m in f.j["materials"]}
	images = {}

	def planche(m):
		"""Couleur, relief, rugosité et métal d'une matière, l'un derrière l'autre."""
		x = numero[m]
		pbr = x["pbrMetallicRoughness"]
		prise = lambda t: lire_image(f, f.j["textures"][t["index"]]["source"])
		couleur = prise(pbr["baseColorTexture"])
		etat = prise(pbr["metallicRoughnessTexture"])
		relief = prise(x["normalTexture"])[..., :3] if "normalTexture" in x else np.broadcast_to(np.float32([0.5, 0.5, 1.0]), couleur.shape[:2] + (3,))
		alpha = couleur[..., 3:] if couleur.shape[2] == 4 else np.ones(couleur.shape[:2] + (1,), np.float32)
		if alpha.min() < 0.5:  # sous le transparent, la couleur du poil d'à côté
			couleur = maillage.deborder(couleur[..., :3], alpha[..., 0] > 0.6, 40)
		return np.concatenate([couleur[..., :3], relief, etat[..., 1:2] * pbr.get("roughnessFactor", 1.0), etat[..., 2:3] * pbr.get("metallicFactor", 1.0), alpha], 2)

	for lot, suffixe in ((  [x for x in finis if x["matiere"] not in a_part], ""), ([x for x in finis if x["matiere"] in a_part], "_poils")):
		if not lot:
			continue
		if suffixe:  # les mèches gardent leur place : l'image de l'auteur, deux fois plus petite
			feuille = maillage.reduire(planche(lot[0]["matiere"]), 2)
		else:
			taille = {"Head": 1.5, "TeethEye": 0.8, "HardSurface": 0.6}
			anciennes = maillage.remballer(lot, fois={k: taille.get(x["matiere"], 1.0) for k, x in enumerate(lot)})
			feuille = maillage.recopier(lot, anciennes, [planche(x["matiere"]) for x in lot], 1024)
		images[nom + suffixe] = feuille
		for x in lot:
			x["matiere"] = nom + suffixe
	c.morceaux = [x for k in images for x in finis if x["matiere"] == k]
	matieres, fichiers = {}, []
	for k, feuille in images.items():
		poils = k.endswith("_poils")
		fichiers.append(ecrire_image(feuille[..., [0, 1, 2, 8]] if poils else feuille[..., :3], k, 90))
		matieres[k] = {"pbrMetallicRoughness": {"baseColorTexture": k + ".webp", "metallicFactor": 0.0, "roughnessFactor": 0.9}, "doubleSided": True}
		if poils:
			matieres[k].update({"alphaMode": "MASK", "alphaCutoff": 0.45})
		else:
			fichiers.append(ecrire_image(maillage.droites(feuille[..., 3:6]), k + "_relief", 90))
			matieres[k]["normalTexture"] = k + "_relief.webp"
			etat = maillage.reduire(np.stack([np.ones(feuille.shape[:2]), feuille[..., 6], feuille[..., 7]], 2), 2)
			fichiers.append(ecrire_image(etat, k + "_etat", 82))
			matieres[k]["pbrMetallicRoughness"].update({"metallicRoughnessTexture": k + "_etat.webp", "metallicFactor": 1.0, "roughnessFactor": 1.0})
	for g in marches:
		c.boucler(g, 6 if _un_cycle(c, g) else 2)
	for g, os_, bouts in mains:  # elles frappent le sol sans s'y enfoncer
		c.au_sol(g, seuls=pieds)
		c.relever(g, os_, bouts)
	orteils = tuple(o for o in c.os if "LegDigit" in o)
	ranger(c, nom, matieres, fichiers, pieds=pieds, armes=("Arme",), sur=pieds + orteils)


def grandir(c, s):
	"""Tout à la même échelle, os et gestes compris."""
	c.repos[:, :3, 3] *= s
	for x in c.morceaux:
		x["P"] *= s
	for g in c.gestes:
		c.gestes[g][..., :3, 3] *= s
