"""vantaux.py : les battants ferrés de la grande porte et des portes de côté.

Un battant a ses gonds en x = 0 et va vers x > 0 ; le dehors est vers +z. Dehors, des
planches debout, cloutées et ferrées ; dedans, des planches couchées. Il déborde de
l'arche de « BORD » tout autour : aucun jour ne reste quand la porte est fermée.
porte_du_chateau.gd le retourne pour l'autre côté.
"""
from formes import *

BORD = .10
DEHORS, DEDANS = .035, -.035  # z du milieu de chaque épaisseur de planches
# Dans l'image du bois (2 m de côté), neuf planches couchées : le haut et le bas de chacune,
# sans leurs joints, en part de la hauteur. La planche coupée en deux est laissée de côté.
BANDES = [(.060, .155), (.166, .263), (.274, .374), (.386, .493), (.505, .607), (.619, .719), (.730, .826)]


def vantail(nom, demi, naissance, cle, graine):
	"""demi, naissance, cle : l'arche libre (demi-largeur, départ de la courbe, sommet)."""
	R.seed(graine)
	P = Piece(nom)
	L, haut = demi + BORD, cle + BORD
	libre = L - .004  # presque jointifs : le couvre-joint ferme le reste

	def dessus(x):  # le haut du battant, à x des gonds
		return naissance + (haut - naissance) * math.sqrt(max(0.0, 1 - ((L - x) / L) ** 2))

	def bord(y):  # à cette hauteur, où le bois commence
		t = (y - naissance) / (haut - naissance)
		return 0.0 if t <= 0 else L * (1 - math.sqrt(max(0.0, 1 - min(1.0, t) ** 2)))

	_debout(P, libre, dessus)
	_couchees(P, libre, haut, bord)
	hauteurs = [.42, (naissance + .3) * .5, naissance - .12]
	for y in hauteurs:
		_penture(P, y, L * .80, .068, 1)
		_penture(P, y, L * .72, -.068, -1)
		tube(P, (-.005, y - .13, -.085), .038, .038, .26, "fer", n=8, k=1)  # le gond
	_cercler(P, L, naissance, haut)
	_ferrer_le_bas(P, libre)
	_couvrir_le_joint(P, L, dessus)
	_clouer(P, libre, dessus, hauteurs)
	_anneau(P, L - .26, min(1.35, naissance * .45), .075, 1)
	_anneau(P, L - .26, min(1.35, naissance * .45), -.082, -1)
	return lier(P, rayons=16, portee=.5, y_sol=-.05, humide=0), P


def _largeurs(total, voulue):
	n = max(3, round(total / voulue))
	parts = [Q(.82, 1.18) for _ in range(n)]
	return [p * total / sum(parts) for p in parts]


# Une planche : son contour vu de dehors, dans l'ordre des aiguilles inverse, et son épaisseur.
# Elle prend toute la largeur d'une planche de l'image, et le fil du bois suit sa longueur.
def _planche(P, contour, z, ep, ton, couchee=False):
	depart, (en_haut, en_bas) = Q(0, 2), R.choice(BANDES)
	travers = 1 if couchee else 0
	debut, fin = min(p[travers] for p in contour), max(p[travers] for p in contour)

	def uv(x, y, bord=False):
		part = ((x, y)[travers] - debut) / (fin - debut)
		if bord:  # l'épaisseur : une bande étroite, juste à côté
			part += (.5 - part) * .25
		return ((y if not couchee else x) + depart + (.05 if bord else 0), 1 - 2 * (en_bas + (en_haut - en_bas) * part))

	avant, arriere = z + ep / 2, z - ep / 2
	mx, my = (sum(p[k] for p in contour) / len(contour) for k in (0, 1))
	rentre = lambda p: (p[0] + max(-.008, min(.008, mx - p[0])), p[1] + max(-.008, min(.008, my - p[1])))
	dedans = [rentre(p) for p in contour]  # l'arête est usée, pas vive
	P.face([(x, y, avant) for x, y in dedans], [uv(x, y) for x, y in dedans], "bois", ton)
	P.face([(x, y, arriere) for x, y in dedans[::-1]], [uv(x, y) for x, y in dedans[::-1]], "bois", ton)
	for i, a in enumerate(contour):
		b, a2, b2 = contour[(i + 1) % len(contour)], dedans[i], dedans[(i + 1) % len(contour)]
		zs = (avant - .008, arriere + .008)
		P.face([(*a, zs[1]), (*b, zs[1]), (*b, zs[0]), (*a, zs[0])], [uv(*a), uv(*b), uv(*b, True), uv(*a, True)], "bois", ton * .8)
		P.face([(*a, zs[0]), (*b, zs[0]), (*b2, avant), (*a2, avant)], [uv(*a), uv(*b), uv(*b2), uv(*a2)], "bois", ton * 1.1)
		P.face([(*a2, arriere), (*b2, arriere), (*b, zs[1]), (*a, zs[1])], [uv(*a2), uv(*b2), uv(*b), uv(*a)], "bois", ton * 1.1)


def _debout(P, libre, dessus):
	x = 0.0
	for large in _largeurs(libre, .25):
		a, b = x + .0015, x + large - .0015
		pas = [b + (a - b) * i / 4 for i in range(5)]
		bas = Q(.015, .05)
		_planche(P, [(a, bas), (b, bas)] + [(p, dessus(p)) for p in pas], DEHORS + Q(-.006, .006), .062, Q(.55, .98))
		x += large


def _couchees(P, libre, haut, bord):
	y = .03
	for large in _largeurs(haut - .05, .30):
		a, b = y + .0015, min(y + large - .0015, haut - .03)
		y += large
		cotes = [a + (b - a) * i / 3 for i in range(4)]
		gauche = [(bord(c) + .012, c) for c in cotes]
		if gauche[-1][0] > libre - .06:  # la pointe de l'arche : trop petite pour une planche
			continue
		_planche(P, [(libre - .004, a), (libre - .004, b)] + gauche[::-1], DEDANS + Q(-.005, .005), .062, Q(.5, .9), True)


# La penture : une bande forgée qui s'affine et finit en fer de lance, rivetée.
def _penture(P, y, longue, z, sens):
	n, ep = 6, .016
	demi = lambda t: .058 - .026 * t
	haut = [(longue * i / n, y + demi(i / n)) for i in range(n + 1)]
	bas = [(x, 2 * y - h) for x, h in haut]
	fer = lambda pts: _tole(P, pts, z, ep, sens)
	for i in range(n):
		fer([bas[i], bas[i + 1], haut[i + 1], haut[i]])
	x = longue
	fer([(x, y - .032), (x + .05, y - .075), (x + .17, y), (x + .05, y + .075), (x, y + .032)])
	for i in range(1, n + 1):
		_rivet(P, longue * (i - .5) / n, y, z + sens * ep, .024, sens)


def _tole(P, pts, z, ep, sens):
	"""Une tôle posée sur le bois. pts : dans l'ordre inverse des aiguilles, vus de dehors."""
	devant = z + sens * ep
	f = pts if sens > 0 else pts[::-1]
	P.face([(x, y, devant) for x, y in f], [(x, y) for x, y in f], "fer")
	for i, a in enumerate(f):
		b = f[(i + 1) % len(f)]
		P.face([(*a, z), (*b, z), (*b, devant), (*a, devant)], [(0, 0), (.1, 0), (.1, .02), (0, .02)], "fer")


def _rivet(P, x, y, z, r, sens):
	"""Une tête forgée à la main : quatre pans, jamais tout à fait droite."""
	tour, pointe = Q(0, .5), (x + Q(-.003, .003), y + Q(-.003, .003), z + sens * r * .75)
	coins = [(x + math.cos(tour + math.pi / 2 * i) * r, y + math.sin(tour + math.pi / 2 * i) * r, z - sens * .004) for i in range(4)]
	for i in range(4):
		a, b = coins[i], coins[(i + 1) % 4]
		P.face([a, b, pointe] if sens > 0 else [b, a, pointe], [(0, 0), (.04, 0), (.02, .04)], "fer")


# Une bande de fer suit le bord de l'arche, des deux côtés.
def _cercler(P, L, naissance, haut):
	def point(i, n, rentre):
		if i == 0:
			return (rentre, .04)
		a = math.pi / 2 * (i - 1) / (n - 1)
		return (L - math.cos(a) * (L - rentre), naissance + math.sin(a) * (haut - naissance - rentre))

	n = 9
	for sens, z in ((1, .068), (-1, -.068)):
		for i in range(n):
			a, b, c, d = point(i, n, .006), point(i, n, .075), point(i + 1, n, .075), point(i + 1, n, .006)
			_tole(P, [(min(x, L - .008), y) for x, y in (a, b, c, d)], z, .012, sens)
			_rivet(P, min((a[0] + c[0]) / 2, L - .05), (a[1] + c[1]) / 2, z + sens * .012, .017, sens)


def _ferrer_le_bas(P, libre):
	for sens, z in ((1, .068), (-1, -.068)):
		_tole(P, [(.08, .05), (libre, .05), (libre, .20), (.08, .20)], z, .010, sens)
		for i in range(6):
			_rivet(P, .16 + (libre - .24) * i / 5, .125, z + sens * .010, .018, sens)


# Dehors, une bande de fer au bord de chaque battant : fermés, les deux se touchent.
def _couvrir_le_joint(P, L, dessus):
	haut, n = dessus(L), 5
	for i in range(n):
		a, b = .04 + (haut - .04) * i / n, .04 + (haut - .04) * (i + 1) / n
		_tole(P, [(L - .062, a), (L, a), (L, b), (L - .062, b)], .066, .018, 1)
		_rivet(P, L - .034, (a + b) / 2, .084, .019, 1)


# Deux clous par rangée et par largeur de planche, entre les pentures.
def _clouer(P, libre, dessus, hauteurs):
	y = .62
	while y < dessus(libre) - .2:
		if min(abs(y - h) for h in hauteurs) > .12:
			for i in range(round(libre / .21)):
				x = .15 + i * .21 + Q(-.012, .012)
				if x < libre - .05 and y < dessus(x) - .13:
					_rivet(P, x, y + Q(-.012, .012), .066, .019, 1)
		y += .34


# L'anneau qui sert à tirer, pendu à sa platine.
def _anneau(P, x, y, z, sens):
	_tole(P, [(x + math.cos(math.pi / 4 * i) * .085, y + math.sin(math.pi / 4 * i) * .085) for i in range(8)], z - sens * .012, .014, sens)
	_rivet(P, x, y, z, .034, sens)
	r, n = .105, 12
	tour = [(x + math.sin(2 * math.pi * i / n) * r, y - r + math.cos(2 * math.pi * i / n) * r, z + sens * (.022 + .010 * (i % n > 0))) for i in range(n)]
	for i in range(n):
		poutre(P, tour[i], tour[(i + 1) % n], .020, "fer", faces="xXzZ")
