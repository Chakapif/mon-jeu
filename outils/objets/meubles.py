"""meubles.py : ce qui est plus gros : coffres, mannequin, lutrin (voir forge.py)."""
import math

from mathutils import Matrix, Vector, noise

import forge
from forge import Piece, tirer, unie
from pieces import TAU, bosses_d_or, cercle, dehors, finir, lisser, meches_de_paille

# --- Les coffres --------------------------------------------------------------------------


def _planche(p, mat, centre, dims, M=None, ton=None):
	q = p.boite(mat, centre, dims, M, .008, .55, ton or tirer(.78, 1.08), 4)
	p.bosseler(q, .0035, .12)


def _anneau(p, mat, o, n, r=.075, e=.012):
	"""Une poignée : un anneau qui pend à son piton."""
	n = Vector(n).normalized()
	cote = n.cross(Vector((0, 1, 0))).normalized()
	c = [o + n * .028 + cote * math.sin(a) * r + Vector((0, -r * .92 + math.cos(a) * r, 0)) + n * .012 * (1 - math.cos(a)) for a in (i * TAU / 22 for i in range(22))]
	p.tube(mat, c, e, 8, ferme=True)
	p.tube(mat, [o - cote * .02 + n * .002, o - cote * .012 + n * .036, o + cote * .012 + n * .036, o + cote * .02 + n * .002], .009, 6)
	p.boite(mat, o + n * .003, [.11 if abs(a) < .5 else .012 for a in n][:1] + [.11] + [.11 if abs(n.z) < .5 else .012], None, .004, .3)
	for sy in (-1, 1):
		for sc in (-1, 1):
			p.rivet(mat, o + n * .008 + cote * sc * .042 + Vector((0, sy * .042, 0)), n, .010)


def coffre(nom, bois, fer, clous, L=1.46, P=.90, H=.62, fleche=.30, bandes=(-.50, 0, .50), cote=512, plein=None, garnir=None, couvercle="couvercle", ouvert=-0., planches=8, serrure=None):
	"""Un coffre de planches cerclé de fer, son couvercle à part : son origine est sur la charnière."""
	p = Piece(nom, cote)
	e = .042
	pieds = .07
	serrure = serrure or clous
	y0, y1 = pieds, pieds + H
	# la caisse : trois planches par face
	n = 3
	h = H / n
	for i in range(n):
		y = y0 + h * (i + .5)
		for s in (-1, 1):
			_planche(p, bois, (0, y, s * (P / 2 - e / 2)), (L, h - .004, e))
			_planche(p, bois, (s * (L / 2 - e / 2 - .001), y, 0), (e, h - .004, P - 2 * e))
	for i in range(4):
		_planche(p, bois, (0, y0 + .02, (i - 1.5) * (P - 2 * e) / 4), (L - 2 * e, .036, (P - 2 * e) / 4 - .003), ton=.6)
	for sx in (-1, 1):
		for sz in (-1, 1):  # les cornières et les pieds
			x, z = sx * (L / 2 + .003), sz * (P / 2 + .003)
			p.boite(fer, (x - sx * .045, (y0 + y1) / 2, z), (.10, H + .01, .012), None, .004, .3)
			p.boite(fer, (x, (y0 + y1) / 2, z - sz * .045), (.012, H + .01, .10), None, .004, .3)
			p.boite(bois, (sx * (L / 2 - .08), pieds / 2, sz * (P / 2 - .08)), (.14, pieds, .14), None, .012, .4, .7)
			for k in range(4):
				y = y0 + H * (k + .5) / 4
				p.rivet(clous, (x - sx * .062, y, z + sz * .005), (0, 0, sz), .013)
				p.rivet(clous, (x + sx * .005, y, z - sz * .062), (sx, 0, 0), .013)
	for y in (y0 + .035, y1 - .032):  # deux ceintures
		tour = [Vector((-L / 2, y, P / 2)), Vector((L / 2, y, P / 2)), Vector((L / 2, y, -P / 2)), Vector((-L / 2, y, -P / 2))]
		for a, b_ in zip(tour, tour[1:] + tour[:1]):
			m = (a + b_) / 2
			d = Vector((m.x, 0, 0)) if abs(m.x) > .1 else Vector((0, 0, m.z))
			d.normalize()
			long = (b_ - a).length
			p.boite(fer, m + d * .004, (long, .055, .012) if abs(d.z) > .5 else (.012, .055, long), None, .004, .3)
	for x in bandes:  # les bandes, qui montent devant et descendent derrière
		x *= L * .5
		for s in (-1, 1):
			p.boite(fer, (x, (y0 + y1) / 2, s * (P / 2 + .008)), (.075, H, .012), None, .004, .3)
			for k in range(5):
				for c in (-.022, .022):
					p.rivet(clous, (x + c, y0 + H * (k + .5) / 5, s * (P / 2 + .013)), (0, 0, s), .0105)
	for s in (-1, 1):
		_anneau(p, fer, Vector((s * (L / 2 + .006), y1 - .20, 0)), (s, 0, 0))
	# la serrure
	plaque = [(-.085, .09), (.085, .09), (.10, .0), (.06, -.09), (0, -.13), (-.06, -.09), (-.10, 0)]
	V = [Vector((x, y1 - .15 + y, P / 2 + z)) for z in (.014, .032) for x, y in plaque]
	k = len(plaque)
	p.poser(serrure, V, [[i, i + k, (i + 1) % k + k, (i + 1) % k] for i in range(k)] + [[k + i for i in range(k)][::-1]],
		[[(0, 0), (0, .1), (.1, .1), (.1, 0)]] * k + [[(x * 3, y * 3) for x, y in plaque][::-1]])
	for x, y in plaque[:3] + plaque[3::3] + [plaque[6]]:
		p.rivet(clous, (x * .84, y1 - .15 + y * .84, P / 2 + .032), (0, 0, 1), .011)
	unie("trou", (6, 5, 5), 1.)
	p.boite("trou", (0, y1 - .19, P / 2 + .030), (.014, .045, .008), None, .002)
	p.rivet("trou", (0, y1 - .165, P / 2 + .032), (0, 0, 1), .014, .2)
	for x in bandes:  # les charnières
		p.tube(fer, [Vector((x * L * .5 - .06, y1 + .002, -P / 2 - .018)), Vector((x * L * .5 + .06, y1 + .002, -P / 2 - .018))], .017, 8)
	if garnir:
		garnir(p, L - 2 * e, P - 2 * e, y0 + .04, y1)
	caisse = finir(p, plein or ())[0]
	# --- le couvercle, bombé : une planche par pas, l'origine sur la charnière
	p = Piece(couvercle, cote, nom + "c")
	R0 = (P * P / 4 + fleche * fleche) / (2 * fleche)
	demi = math.asin(min(1, P / 2 / R0))
	def arc(t, r=0.):  # t de -1 (charnière) à 1 (devant)
		a = t * demi
		return Vector((0, fleche - R0 + (R0 + r) * math.cos(a), P / 2 + (R0 + r) * math.sin(a))), Vector((0, math.cos(a), math.sin(a)))
	pas = 2 * demi * R0 / planches
	for i in range(planches):
		t = (i + .5) / planches * 2 - 1
		o, d = arc(t, -e / 2)
		_planche(p, bois, o, (L, e, pas * .995 + .004), Matrix.Rotation(t * demi, 4, "X"))
	for s in (-1, 1):  # les deux joues
		m = 14
		V = [Vector((s * (L / 2 - .002 - c * e), q.y, q.z)) for c in (0, 1) for q in ([arc(k / m * 2 - 1, -e * .9)[0] for k in range(m + 1)])]
		k = m + 1
		F = [[i for i in range(k)], [k + i for i in range(k)][::-1]]
		F = [f[::-1] for f in F] if s > 0 else F
		F.append([0, m, k + m, k] if s > 0 else [0, k, k + m, m])  # la tranche, qu'on voit le couvercle ouvert
		p.poser(bois, V, F, [[(V[i].z / .55, V[i].y / .55) for i in f] for f in F], .85)
		pts = [arc(k / m * 2 - 1, .001)[0] + Vector((s * (L / 2 - .035), 0, 0)) for k in range(m + 1)]
		nor = [arc(k / m * 2 - 1)[1] for k in range(m + 1)]
		p.ruban(fer, pts, nor, .075, .012, .3)
		for k in range(1, m, 2):
			p.rivet(clous, pts[k] + nor[k] * .012, nor[k], .0125)
	for x in bandes:
		m = 16
		pts = [arc(k / m * 2 - 1, .001)[0] + Vector((x * L * .5, 0, 0)) for k in range(m + 1)]
		nor = [arc(k / m * 2 - 1)[1] for k in range(m + 1)]
		p.ruban(fer, pts, nor, .075, .012, .3)
		for k in range(1, m, 2):
			for c in (-.022, .022):
				p.rivet(clous, pts[k] + nor[k] * .012 + Vector((c, 0, 0)), nor[k], .0105)
	for z, d in ((P + .004, 1), (-.004, -1)):
		p.boite(fer, (0, .012, z), (L, .042, .012), None, .004, .3)
	p.boite(serrure, (0, -.035, P + .022), (.05, .15, .012), None, .005, .3)  # le moraillon
	p.tube(serrure, [Vector((-.018, -.085, P + .026)), Vector((-.012, -.085, P + .05)), Vector((.012, -.085, P + .05)), Vector((.018, -.085, P + .026))], .007, 6)
	dessus = finir(p, plein or ())[0]
	dessus.location = forge.b((0, y1 + .003, -P / 2))
	dessus.rotation_euler.x = math.radians(ouvert)
	dessus.parent = caisse
	return [caisse, dessus]


def coffre_de_butin():
	"""Vieux chêne et fer forgé."""
	return coffre("coffre", "chene", "fer", "fer_noir")


def coffre_de_fer():
	"""Bas et large, presque tout en fer : cinq bandes, couvercle presque plat."""
	return coffre("coffre", "bois", "fer_rouille", "fer_noir", 1.5, .92, .66, .15, (-.72, -.36, 0, .36, .72), planches=6)


BOIS_FERRURES = (.56, .86, .42)  # ce qu'on garde du rouge, du vert et du bleu : un brun orangé, même en haut des tours


def coffre_ferre():
	"""Le « Treasure Chest » de Poly Haven, agrandi à la taille des nôtres : planches usées, ferrures plates."""
	import os

	import bpy
	import numpy as np
	bpy.ops.import_scene.gltf(filepath=os.path.join(forge.MATIERES, "..", "treasure_chest.glb"))
	morceaux = {o.name.replace("treasure_chest_", "").split(".")[0]: o for o in bpy.context.scene.objects if o.type == "MESH"}
	caisse = morceaux.pop("bottom")
	for o in [caisse] + list(morceaux.values()):  # plus large que haut, comme l'ancien
		o.matrix_world = Matrix.Diagonal((1.54, 1.62, 1.52, 1)) @ o.matrix_world
	caisse.name, morceaux["lid"].name = "coffre", "couvercle"
	for image in bpy.data.images:  # dans la nuit du jeu, l'original se perd : une fois et demie plus de lumière
		if image.name.startswith("treasure_chest_diff"):
			points = np.empty(len(image.pixels), "f4")
			image.pixels.foreach_get(points)
			points = points.reshape(-1, 4)
			points[:, :3] = np.minimum(points[:, :3] * 1.5 ** (1 / 2.2), 1)
			# Le bois seul (les ferrures sont grises) : sous la lumière violette des tours, il virait au rose.
			bois = np.clip((points[:, 0] - points[:, 2] - .08) / .10, 0, 1)[:, None]
			points[:, :3] *= 1 + bois * (np.array(BOIS_FERRURES) ** (1 / 2.2) - 1)
			image.pixels.foreach_set(points.ravel())
			image.pack()
	bpy.context.view_layer.update()
	for o in morceaux.values():
		parent = morceaux["lid"] if o.name.startswith("treasure_chest_lock") else caisse
		if o is not parent:
			ici = o.matrix_world.copy()
			o.parent = parent
			o.matrix_world = ici
	return [caisse] + list(morceaux.values())


def coffre_personnel():
	"""Bois poli et laiton, le couvercle entrouvert sur l'or : le nœud chest_gold_lid tourne."""
	return coffre("coffre_personnel", "bois_poli", "laiton", "laiton", 1.80, 1.12, .74, .36, garnir=bosses_d_or, couvercle="chest_gold_lid", planches=9, serrure="or")


def coffre_du_neant():
	"""Le même, brûlé et noir ; une lueur violette filtre du dedans."""
	forge.RECETTES["bois_neant"] = ("old_planks_02", (40, 35, 44), .1, 0, .6, 1.4, 1.6)
	forge.RECETTES["fer_neant"] = ("rust_coarse_01", (70, 62, 84), .1, .7, .42, 1., 1.6)
	forge.remous("lueur_neant", (12, 4, 26), (140, 72, 226), 3.)
	def gouffre(p, l, w, y0, y1):
		p.boite("lueur_neant", (0, y1 - .055, 0), (l - .01, .02, w - .01), None, 0)
		for i in range(26):  # des éclats de cristal noir sortent de la lueur
			o = Vector((tirer(-l * .42, l * .42), y1 - .06, tirer(-w * .36, w * .36)))
			p.tube("fer_neant", [o, o + Vector((tirer(-.02, .02), tirer(.05, .13), tirer(-.02, .02)))], [tirer(.012, .03), .001], 5)
	return coffre("coffre_du_neant", "bois_neant", "fer_neant", "fer_neant", garnir=gouffre, plein=("lueur_neant",), ouvert=-24)


# --- La cloche de la cour -------------------------------------------------------------------

def cloche_de_bronze():
	"""Une cloche coulée, ternie, verdie sous ses filets. Son origine est à l'anneau qui la pend : elle descend de là."""
	p = Piece("cloche_de_bronze")
	dedans = [(0, -.25), (.17, -.26), (.235, -.36), (.255, -.55), (.295, -.74), (.35, -.88), (.41, -.98)]
	dehors_ = [(.432, -1.062), (.452, -1.07), (.466, -1.05), (.455, -.98), (.40, -.87), (.345, -.73), (.307, -.55), (.287, -.38), (.262, -.27), (.20, -.20), (.09, -.165), (0, -.16)]
	profil = lisser(dedans, 3)[:-1] + lisser(dehors_, 4)
	coulee = list(p.tourner("bronze", profil, 44, .45))
	p.bosseler(coulee, .004, .16)
	def rayon(y):
		haut = lisser(dehors_[2:], 4)
		return next(r0 + (r1 - r0) * (y - h0) / (h1 - h0) for (r0, h0), (r1, h1) in zip(haut, haut[1:]) if h0 <= y <= h1)
	filets = (-.955, -.915, -.70, -.43, -.395, -.31)
	for y in filets:
		coulee += p.tube("bronze", cercle(rayon(y) + .002, y, 44), .010, 6, .3, True)
	for k in range(22):  # une frise de têtes rondes, entre deux filets
		a = k * TAU / 22
		n = Vector((math.cos(a), .12, math.sin(a)))
		coulee += p.rivet("bronze", Vector((rayon(-.355) * math.cos(a), -.355, rayon(-.355) * math.sin(a))), n, .015)
	for k in range(3):  # les anses, coulées avec elle
		a = k * TAU / 6
		d = Vector((math.cos(a), 0, math.sin(a)))
		coulee += p.tube("bronze", [d * .115 * math.cos(t) + Vector((0, -.185 + .15 * math.sin(t), 0)) for t in (i * math.pi / 10 for i in range(11))], .021, 8, .3)
	for i in coulee:
		v = p.sommets[i]
		r = math.hypot(v.x, v.z)
		coule = noise.fractal(Vector((v.x * 10, v.y * 1.6, v.z * 10)) + p.decalage, .8, 2., 4) * .5 + .5  # des traînées de pluie
		tache = noise.fractal(v * 6 + p.decalage, .8, 2., 3) * .5 + .5
		sous = max(math.exp(-((v.y - y + .03) / .035) ** 2) for y in filets)
		vert = min(max(coule * 1.25 - .52 + .30 * sous + .25 * max(0, (v.y + .35) / .2), 0), .85)
		c = .46 + .42 * tache
		if v.y > -1.0 and r < rayon(max(min(v.y, -.17), -1.04)) - .025 and v.y < -.2:
			c, vert = .20, .15  # l'intérieur ne voit pas le ciel
		p.nuances[i] = (c * (1 - .55 * vert), c * (1 + .10 * vert), c * (1 + .45 * vert), 1.)
	p.tube("fer_noir", [Vector((0, -.24, 0)), Vector((.004, -.6, 0)), Vector((0, -.94, 0))], [.013, .016, .022], 8, .3)
	p.caillou("fer_noir", (0, -.97, 0), .062, .05, etirer=(1, 1.15, 1), sub=2)
	p.tube("fer_noir", [Vector((0, -1.0, 0)), Vector((0, -1.13, 0))], [.020, .014], 8, .3)
	# l'étrier de fer qui la prend à la poutre
	for z in (-.045, .045):
		p.boite("fer_noir", (0, -.03, z), (.30, .034, .022), None, .005, .3)
		for x in (-.125, .125):
			p.rivet("fer_noir", (x, -.03, z + math.copysign(.011, z)), (0, 0, z), .013)
	p.tube("fer_noir", [Vector((-.17, -.012, 0)), Vector((.17, -.012, 0))], .024, 10, .3)
	return finir(p)


def portique_de_cloche():
	"""Deux poteaux, une poutre, des écharpes : du bois brut fendu par le temps, des ferrures. Posé au sol, il porte à 2,58 m."""
	p = Piece("portique_de_cloche")
	bois, fer = "bois_brut", "fer_rouille"
	def poutre(centre, dims, M=None, ton=None):
		q = p.boite(bois, centre, dims, M, .016, .8, ton or tirer(.72, 1.0), 9)
		p.bosseler(q, .011, .22)
	H, X = 2.7, .95
	poutre((0, H, 0), (2 * X + .7, .24, .24))
	for s in (-1, 1):
		poutre((s * X, (H - .1) / 2, 0), (.2, H - .1, .2))
		poutre((s * X, .1, 0), (.25, .2, 1.3), ton=.7)
		for z in (-1, 1):  # les jambes de force, vers les pieds
			poutre((s * X, .5, z * .33), (.12, .95, .12), Matrix.Rotation(-z * math.radians(38), 4, "X"))
		poutre((s * (X - .22), H - .33, 0), (.10, .60, .11), Matrix.Rotation(s * math.radians(45), 4, "Z"))
		# les ferrures : un collier en haut du poteau, un étrier au pied
		for y, h in ((H - .20, .07), (.27, .06)):
			for z in (-1, 1):
				p.boite(fer, (s * X, y, z * .108), (.24, h, .012), None, .004, .3)
				for x in (-.06, .06):
					p.rivet("fer_noir", (s * X + x, y, z * .114), (0, 0, z), .014)
			for x in (-1, 1):
				p.boite(fer, (s * X + x * .108, y, 0), (.012, h, .22), None, .004, .3)
		for z in (-1, 1):
			p.boite(fer, (s * X, H - .02, z * .128), (.09, .40, .012), None, .004, .3)
			for y in (.10, -.13):
				p.rivet("fer_noir", (s * X, H - .02 + y, z * .134), (0, 0, z), .016)
		# le palier où tourne l'axe de la cloche
		p.boite(fer, (s * .17, H - .13, 0), (.05, .07, .16), None, .006, .3)
		for z in (-1, 1):
			p.boite(fer, (s * .17, H, z * .130), (.05, .30, .012), None, .004, .3)
			p.rivet("fer_noir", (s * .17, H + .07, z * .136), (0, 0, z), .014)
		p.boite(fer, (s * .17, H + .130, 0), (.05, .012, .27), None, .004, .3)
	for k in range(7):  # les fentes du séchage
		s = -1 if k % 2 else 1
		o = Vector((s * X + tirer(-.05, .05), tirer(.6, 2.1), .1005))
		long = tirer(.16, .42)
		unie("fente", (22, 17, 13), 1.)
		p.ruban("fente", [o + Vector((tirer(-.004, .004), long * t, 0)) for t in (-1, -.4, .4, 1)], [(0, 0, 1)] * 4, [.001, .009, .008, .001], .004, .3)
	return finir(p)


# --- Le mannequin -------------------------------------------------------------------------

def mannequin():
	"""Un homme de paille : toile bourrée et ficelée sur un poteau, vieux cuir au torse. Il regarde vers +z."""
	p = Piece("mannequin")
	q = p.tube("bois_brut", [Vector((.0, -.12, -.02)), Vector((.008, .5, -.02)), Vector((0, 1.2, -.02)), Vector((-.01, 2.02, -.03))], [.065, .058, .054, .045], 9, .5)
	p.bosseler(q, .012, .2)
	for i in range(4):  # le pied : quatre jambes de force
		a = i * TAU / 4 + .6
		d = Vector((math.cos(a), 0, math.sin(a)))
		p.boite("bois_brut", d * .24 + Vector((0, .20, -.02)), (.07, .62, .06), Matrix.Rotation(-a, 4, "Y") @ Matrix.Rotation(.86, 4, "Z"), .008, .5, tirer(.8, 1), 3)
	# le torse : la toile tire sur ses liens
	liens = (.80, 1.08, 1.42)
	pr = lisser([(.05, .70), (.15, .72), (.195, .80), (.225, .92), (.205, 1.06), (.225, 1.18), (.262, 1.32), (.25, 1.44), (.17, 1.54), (.085, 1.60), (.066, 1.63)], 4)
	q = p.tourner("toile", pr, 34, .34, .78)
	def plis(v):
		a = math.atan2(v.z, v.x)
		pres = max(math.exp(-((v.y - y) / .045) ** 2) for y in liens + (1.62,))
		k = 1 - .09 * pres + (.022 * math.sin(a * 13 + v.y * 5) + .016 * math.sin(a * 8 - v.y * 9)) * (.4 + pres)
		w = Vector((v.x * k, v.y, v.z * k))
		return w + noise.noise_vector(v * 5.) * .030 + noise.noise_vector(v * 13.) * .009
	p.deformer(q, plis)
	for y in liens:
		r = max(a for a, h in pr if abs(h - y) < .03)
		c = [plis(v) for v in cercle(r + .006, y, 30, .78)]
		for k in range(2):
			p.corde("paille", [v + Vector((0, k * .022 - .01, 0)) for v in c], .013, ferme=True, ton=.8)
	# la tête, un sac noué au cou
	pr = lisser([(.07, 1.61), (.082, 1.66), (.125, 1.72), (.145, 1.81), (.135, 1.90), (.09, 1.97), (.03, 2.0), (0, 2.004)], 4)
	q = p.tourner("toile_sale", pr, 26, .3, .92)
	p.deformer(q, lambda v: v + noise.noise_vector(v * 8.) * .022 + Vector((0, 0, .02)))
	for k in range(3):
		p.corde("paille", [v + Vector((0, 0, .008)) for v in cercle(.080, 1.632 + k * .019, 20, .9)], .011, ferme=True, ton=.75)
	# les bras : une perche, deux fagots de paille ficelés
	q = p.tube("bois_brut", [Vector((-.80, 1.40, 0)), Vector((0, 1.44, -.03)), Vector((.80, 1.37, 0))], .032, 8, .5)
	p.bosseler(q, .008, .15)
	for s in (-1, 1):
		bras = [Vector((s * x, y, -.01)) for x, y in ((.18, 1.44), (.30, 1.435), (.42, 1.42), (.54, 1.405), (.64, 1.395))]
		q = p.tube("toile", bras, [.105, .100, .078, .088, .070], 16, .3)
		p.deformer(q, lambda v: v + noise.noise_vector(v * 12.) * .022)
		for x in (.24, .42, .62):
			o = Vector((s * x, 1.44 - abs(x - .2) * .10, -.01))
			r = .098 if x < .3 else .080
			p.corde("paille", [o + Vector((0, r * math.sin(a), r * math.cos(a))) for a in (i * TAU / 16 for i in range(16))], .011, ferme=True, ton=.8)
		meches_de_paille(p, Vector((s * .64, 1.395, -.01)), Vector((s, -.1, 0)), .065, 80, .19)
	meches_de_paille(p, Vector((0, .74, 0)), Vector((0, -1, 0)), .16, 130, .27)
	meches_de_paille(p, Vector((0, 1.60, .0)), Vector((0, -.2, 1)), .07, 34, .11)
	# un plastron de vieux cuir, balafré, sanglé par-dessus
	def cuir(u, v):
		a = math.pi / 2 + (u - .5) * 2.3
		y = 1.02 + v * .42
		r = max(x for x, h in [(.235, 1.0), (.235, 1.18), (.272, 1.32), (.262, 1.46)] if True) if False else .228 + .036 * math.sin((v * .8 + .15) * math.pi * .7)
		larg = 1 - .22 * max(0, v - .7) / .3
		a = math.pi / 2 + (a - math.pi / 2) * larg
		w = Vector((r * 1.03 * math.cos(a), y, r * .86 * math.sin(a)))
		return w + noise.noise_vector(w * 7.) * .014 + Vector((0, 0, .012))
	p.surface("cuir_use", cuir, 18, 10, .34, envers=True)
	p.surface("cuir_use", lambda u, v: cuir(u, v) * .985 + Vector((0, .018, 0)), 18, 4, .34, ton=.5)
	bord = [cuir(i / 18, 0) for i in range(19)] + [cuir(1, i / 10) for i in range(1, 11)] + [cuir(1 - i / 18, 1) for i in range(1, 19)] + [cuir(0, 1 - i / 10) for i in range(1, 10)]
	p.tube("cuir_noir", bord, .008, 6, .3, True)
	for y, dy in ((.22, .0), (.78, .0)):
		for s in (0, 1):
			q0 = cuir(s, y)
			d = Vector((-q0.x * .55, dy, -.34))
			pts = [q0 + d * t + Vector((math.copysign(.055 * math.sin(t * math.pi), q0.x), 0, 0)) for t in (0, .25, .5, .75, 1)]
			p.ruban("cuir_noir", pts, [Vector((v.x, 0, v.z)) for v in pts], .036, .007, .3)
	for i in range(7):  # les coups déjà reçus : la paille sort par les fentes
		u, v = tirer(.12, .88), tirer(.12, .9)
		o = cuir(u, v)
		n = Vector((o.x, 0, o.z)).normalized()
		biais = Vector((tirer(-.5, .5), tirer(.6, 1), 0)).normalized()
		long = tirer(.035, .075)
		unie("entaille", (24, 16, 11), 1.)
		p.ruban("entaille", [o + biais * long * t + n * (.003) for t in (-1, -.4, .4, 1)], [n] * 4, [.002, .012, .011, .002], .003, .3)
		if i % 2:
			meches_de_paille(p, o - n * .01, n, .014, 7, .06)
	return finir(p)


# --- Le lutrin de Mélusine ------------------------------------------------------------------

def lutrin():
	"""Un lutrin de bois noir et son grimoire ouvert. Le bas du pupitre est vers -z, comme l'ancien."""
	p = Piece("lutrin")
	b, noir = "bois_sombre", "fer_noir"
	for i in range(4):  # quatre pattes griffues
		a = i * TAU / 4 + TAU / 8
		d = Vector((math.cos(a), 0, math.sin(a)))
		pts = [d * .05 + Vector((0, .20, 0)), d * .13 + Vector((0, .17, 0)), d * .22 + Vector((0, .08, 0)), d * .29 + Vector((0, .035, 0)), d * .34 + Vector((0, .04, 0))]
		p.tube(b, pts, [.050, .046, .038, .032, .020], 8, .4, plat=.8)
		p.caillou(b, d * .31 + Vector((0, .035, 0)), .036, .04, sub=2, ton=.8)
	corps = [(.0, .12), (.075, .13), (.088, .17), (.062, .21), (.05, .25), (.072, .29), (.076, .32), (.048, .36), (.040, .50), (.046, .62), (.060, .68), (.064, .71), (.044, .75), (.038, .86), (.05, .93), (.085, .97), (.09, 1.0), (0, 1.0)]
	q = p.tourner(b, corps, 16, .4)
	p.bosseler(q, .002, .06)
	for y in (.27, .69):
		c = cercle(.070, y, 18)
		p.ruban(noir, c, dehors(c), .022, .006, .3, True)
	pente = -.40
	M = Matrix.Translation((0, 1.06, .0)) @ Matrix.Rotation(pente, 4, "X")
	p.repere = M
	for i in range(4):
		p.boite(b, ((i - 1.5) * .185, 0, 0), (.182, .030, .50), None, .006, .4, tirer(.85, 1.05), 3)
	p.boite(b, (0, .030, -.245), (.78, .055, .030), None, .008, .4)  # l'arrêt du livre
	p.boite(b, (0, -.032, 0), (.10, .05, .44), None, .008, .4, .7)
	for s in (-1, 1):
		p.boite(noir, (s * .372, .002, 0), (.012, .036, .50), None, .003, .3)
		for z in (-.2, 0, .2):
			p.rivet(noir, (s * .379, .002, z), (s, 0, 0), .009)
	grimoire_ouvert(p, .021)
	p.repere = Matrix.Identity(4)
	# une bougie éteinte de cire, sur un bras de fer
	bras = [Vector((.045, .93, 0)), Vector((.18, .92, .02)), Vector((.36, .98, .05)), Vector((.46, 1.10, .07)), Vector((.46, 1.17, .07))]
	p.tube(noir, bras, [.012, .011, .010, .010, .009], 7)
	o = Vector((.46, 1.17, .07))
	p.repere = Matrix.Translation(o)
	p.tourner(noir, [(0, 0), (.03, .002), (.055, .012), (.062, .022), (.055, .018), (0, .010)], 16, .2)
	unie("cire", (196, 178, 138), .5)
	q = p.tourner("cire", [(.026, .012), (.024, .05), (.0235, .11), (.022, .125), (.014, .118), (0, .116)], 14)
	p.bosseler(q, .003, .02)
	for i in range(5):
		a = tirer(0, TAU)
		d = Vector((math.cos(a), 0, math.sin(a))) * .024
		bas = tirer(.03, .08)
		p.tube("cire", [d + Vector((0, .12, 0)), d * 1.12 + Vector((0, (bas + .12) / 2, 0)), d * 1.14 + Vector((0, bas, 0))], [.004, .005, .006], 5)
	p.tube("cuir_noir", [Vector((0, .115, 0)), Vector((.002, .135, .001))], .002, 4)
	p.repere = Matrix.Identity(4)
	return finir(p)


def page_ecrite():
	"""Une double page : colonnes serrées, lettrines, un cercle dessiné. Aucune vraie écriture."""
	import bpy
	import numpy as np
	from PIL import Image, ImageDraw, ImageFilter
	if "page" in bpy.data.materials:
		return
	g = np.random.default_rng(12)
	L, H = 1024, 768
	fond = forge._photo("decrepit_wallpaper", "coul", 768)
	base = np.full((H, L, 3), (.72, .62, .45))
	if fond is not None:
		f = np.asarray(fond.convert("L").resize((L, H)), "f4") / 255
		base = base * (f / f.mean())[..., None] ** .8
	y, x = np.mgrid[0:H, 0:L]
	ub = np.minimum(np.minimum(x % 512, 511 - x % 512) / 512, np.minimum(y, H - 1 - y) / H)
	base *= (.62 + .38 * np.clip(ub / .10, 0, 1) ** .6)[..., None]
	encre = Image.new("L", (L * 2, H * 2), 0)
	d = ImageDraw.Draw(encre)
	def ligne(x0, x1, y):
		x = x0
		while x < x1 - 14:
			for _ in range(int(g.integers(2, 9))):
				h = g.choice([10, 10, 11, 19])
				up = g.random() < .5
				d.line([(x, y - (h if up else 10)), (x + g.integers(-2, 3), y + (0 if up else h - 10))], fill=int(g.integers(150, 230)), width=int(g.integers(2, 5)))
				if g.random() < .5:
					d.arc([x - 1, y - 10, x + 8, y + 1], int(g.integers(0, 180)), int(g.integers(200, 380)), fill=190, width=2)
				x += int(g.integers(7, 11))
			x += int(g.integers(8, 15))
	for page in range(2):
		x0 = page * L + 120
		for k in range(38):
			yy = 130 + k * 34
			if page == 1 and 9 < k < 27:
				continue
			ligne(x0 + (90 if k < 3 else 0), x0 + 780 - (int(g.integers(0, 400)) if k % 9 == 8 else 0), yy)
		d.rectangle([x0, 104, x0 + 72, 196], outline=220, width=5)
		d.line([(x0 + 18, 186), (x0 + 36, 114), (x0 + 54, 186)], fill=230, width=9)
	cx, cy = L + 510, 745
	for r in (250, 236, 170, 82):
		d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=210, width=4)
	for i in range(7):
		a, b_ = i * TAU / 7, (i + 3) * TAU / 7
		d.line([(cx + 170 * math.cos(a), cy + 170 * math.sin(a)), (cx + 170 * math.cos(b_), cy + 170 * math.sin(b_))], fill=200, width=4)
	for i in range(28):
		a = i * TAU / 28
		px, py = cx + 203 * math.cos(a), cy + 203 * math.sin(a)
		d.line([(px - 8, py - 10), (px + g.integers(-8, 9), py + 10), (px + 8, py - g.integers(0, 10))], fill=220, width=3)
	t = np.asarray(encre.resize((L, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(.4)), "f4")[..., None] / 255
	coul = base * (1 - t * .80) + np.array([.10, .06, .04]) * t * .80
	mat = bpy.data.materials.new("page")
	mat.use_nodes = True
	p = mat.node_tree.nodes["Principled BSDF"]
	p.inputs["Roughness"].default_value = .92
	n = mat.node_tree.nodes.new("ShaderNodeTexImage")
	n.image = forge._image("page_c", coul)
	mat.node_tree.links.new(n.outputs["Color"], p.inputs["Base Color"])


def grimoire_ouvert(p, y0):
	"""Ouvert à plat sur le pupitre : la page de droite est vers +x, le bas vers -z."""
	page_ecrite()
	l, h = .33, .44
	for s in (-1, 1):  # les plats de cuir
		p.boite("cuir_noir", (s * (l / 2 + .012), y0 + .006, 0), (l + .03, .012, h + .03), Matrix.Rotation(s * .03, 4, "Z"), .004, .3)
		for sz in (-1, 1):
			p.boite("laiton", (s * (l + .010), y0 + .010, sz * (h / 2 - .01)), (.05, .016, .05), None, .003, .2)
	def feuille(u, v, s, e=0., rang=0.):
		gonfle = .052 * math.sin(min(1, u * 1.06 + .02) * math.pi) ** .55 * (1 - .45 * u) + .010
		return Vector((s * (u * (l - rang) + .002), y0 + .014 + gonfle * (1 - e), (.5 - v) * -(h - .012 - rang)))
	for s in (-1, 1):
		def page(u, v, s=s):
			w = feuille(u, v, s)
			return w + Vector((0, .004 * noise.noise(Vector((u * 3 + s * 5, v * 2.4, 1))) * u, 0))
		n, m = 14, 8
		V = [page(i / n, j / m) for j in range(m + 1) for i in range(n + 1)]
		F, UV = [], []
		for j in range(m):
			for i in range(n):
				q = [j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i]
				# vu par qui se tient côté -z : sa gauche est vers +x
				uv = [((.5 - s * .5 * (k % (n + 1)) / n), (k // (n + 1)) / m) for k in q]
				if s > 0:
					q, uv = q[::-1], uv[::-1]
				F.append(q)
				UV.append(uv)
		p.poser("page", V, F, UV)
		for k in range(9):  # la tranche : des feuillets empilés
			e = k / 9
			for v in (0, 1):
				pts = [feuille(i / 10, v, s, e, tirer(-.003, .003)) for i in range(11)]
				p.tube("parchemin", pts, .0032, 4, .2, ton=tirer(.65, 1.))
			pts = [feuille(1, j / 4, s, e, tirer(-.003, .003)) for j in range(5)]
			p.tube("parchemin", pts, .0032, 4, .2, ton=tirer(.65, 1.))
	unie("signet", (92, 20, 22), .7)
	pts = [Vector((.004, y0 + .03, h / 2 - .01)), Vector((.006, y0 + .034, 0)), Vector((-.004, y0 + .03, -h / 2)), Vector((.01, y0 - .03, -h / 2 - .035)), Vector((.0, y0 - .12, -h / 2 - .03))]
	p.ruban("signet", pts, [(0, 1, 0), (0, 1, 0), (0, 1, -.4), (0, .2, -1), (0, 0, -1)], .018, .002, .2)


GRANDS = [("coffre_chene", coffre_de_butin), ("coffre_fer", coffre_de_fer), ("coffre_ferronnerie", coffre_ferre), ("coffre_personnel", coffre_personnel), ("coffre_du_neant", coffre_du_neant), ("mannequin", mannequin), ("cloche_de_bronze", cloche_de_bronze), ("portique_de_cloche", portique_de_cloche), ("lutrin", lutrin)]
