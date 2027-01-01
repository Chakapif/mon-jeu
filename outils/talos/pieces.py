"""pieces.py : où Talos s'articule. Les pièces rigides, les coupes qui les séparent et leurs pivots. Une bibliothèque, pas une commande.

Mètres, dans le repère de l'atelier : Z vers le haut, Talos debout à 11 m, les pieds à 0, regardant -Y.
« X » est la distance au milieu du corps, du côté de la pièce : les deux côtés se coupent pareil.
Mesuré sur l'original (regarder.py) : la taille est un étranglement à 5,9 m ; sous 7,7 m, un vide de 40 cm
sépare le bras du coffre ; l'avant-bras commence sous le bloc du coude, la main sous 3,25 m ; le genou est
sous la plaque de la cuisse, la cheville au-dessus du pied. Il n'a pas de cou : son œil est dans le coffre.
"""

TAILLE_Z = 5.9
EPAULE_X = 2.40
EPAULE_Z = 7.7
COUDE_Z = 6.72
POIGNET_Z = 4.42
GENOU_Z = 3.45
CHEVILLE_Z = 1.15
## La hanche : un plan penché, qui longe le seau du bassin ; X = HANCHE_X + HANCHE_PENTE × (z - 4,6).
HANCHE_X = 1.42
HANCHE_PENTE = 0.10

COTES = (("g", 1.0), ("d", -1.0))  # la gauche de Talos est du côté +X de l'atelier
## Le parent de chaque pièce, dans l'ordre où le squelette se construit.
PARENTS = [("bassin", None), ("torse", "bassin")]
for _c, _ in COTES:
	PARENTS += [("epauliere_" + _c, "torse"), ("bras_" + _c, "torse"), ("avant_bras_" + _c, "bras_" + _c), ("main_" + _c, "avant_bras_" + _c),
		("cuisse_" + _c, "bassin"), ("jambe_" + _c, "cuisse_" + _c), ("pied_" + _c, "jambe_" + _c)]
NOMS = [nom for nom, _ in PARENTS]


def du_bras(X, z):
	return (X > 3.25 and z > 1.9) or (X > EPAULE_X and z > EPAULE_Z) or (X > 2.6 and z > 6.0)


def hanche(z):
	return HANCHE_X + HANCHE_PENTE * (z - 4.6)


def piece(x, y, z):
	"""Le nom de la pièce qui tient le point (x, y, z)."""
	cote = "g" if x >= 0.0 else "d"
	X = abs(x)
	if du_bras(X, z):
		if z > EPAULE_Z:
			return "epauliere_" + cote
		if z > COUDE_Z:
			return "bras_" + cote
		if z > POIGNET_Z:
			return "avant_bras_" + cote
		return "main_" + cote
	if z > TAILLE_Z:
		return "torse"
	if X > hanche(z):
		if z > GENOU_Z:
			return "cuisse_" + cote
		if z > CHEVILLE_Z:
			return "jambe_" + cote
		return "pied_" + cote
	return "bassin"


def coupes():
	"""Les plans de coupe : (nom, point, normale, boîte [xmin, xmax, zmin, zmax] où la coupe vaut). La normale va vers l'enfant."""
	liste = [("taille", (0.0, 0.0, TAILLE_Z), (0.0, 0.0, 1.0), (-2.6, 2.6, TAILLE_Z - 0.5, TAILLE_Z + 0.5))]
	for cote, s in COTES:
		def boite(x0, x1, z0, z1):
			return (min(s * x0, s * x1), max(s * x0, s * x1), z0, z1)
		liste += [
			("epaule_" + cote, (s * EPAULE_X, 0.0, 9.0), (s, 0.0, 0.0), boite(EPAULE_X - 0.4, EPAULE_X + 0.4, EPAULE_Z, 11.5)),
			("sous_epauliere_" + cote, (s * 3.5, 0.0, EPAULE_Z), (0.0, 0.0, -1.0), boite(EPAULE_X, 6.0, EPAULE_Z - 0.4, EPAULE_Z + 0.4)),
			("coude_" + cote, (s * 4.0, 0.0, COUDE_Z), (0.0, 0.0, -1.0), boite(2.6, 6.0, COUDE_Z - 0.4, COUDE_Z + 0.4)),
			("poignet_" + cote, (s * 4.8, 0.0, POIGNET_Z), (0.0, 0.0, -1.0), boite(3.25, 6.0, POIGNET_Z - 0.4, POIGNET_Z + 0.4)),
			("hanche_" + cote, (s * HANCHE_X, 0.0, 4.6), (s, 0.0, -HANCHE_PENTE), boite(0.6, 2.4, GENOU_Z, TAILLE_Z)),
			("genou_" + cote, (s * 2.3, 0.0, GENOU_Z), (0.0, 0.0, -1.0), boite(0.6, 3.25, GENOU_Z - 0.4, GENOU_Z + 0.4)),
			("cheville_" + cote, (s * 2.0, 0.0, CHEVILLE_Z), (0.0, 0.0, -1.0), boite(0.6, 3.6, CHEVILLE_Z - 0.4, CHEVILLE_Z + 0.4)),
		]
	return liste


## Quelle coupe attache chaque pièce à son parent, et le rayon de la rotule sombre qu'on y pose (mètres).
## Le pivot est le milieu de la coupe, sauf pour le bras : son épaule est cachée sous l'épaulière.
ATTACHES = {"torse": ("taille", 0.95)}
PIVOTS = {}
for _c, _s in COTES:
	ATTACHES.update({
		"epauliere_" + _c: ("epaule_" + _c, 0.55), "bras_" + _c: ("sous_epauliere_" + _c, 0.62),
		"avant_bras_" + _c: ("coude_" + _c, 0.40), "main_" + _c: ("poignet_" + _c, 0.45),
		"cuisse_" + _c: ("hanche_" + _c, 0.55), "jambe_" + _c: ("genou_" + _c, 0.55), "pied_" + _c: ("cheville_" + _c, 0.45),
	})
	PIVOTS["bras_" + _c] = (_s * 3.6, -0.15, 8.45)
## Le bassin porte tout : son os part du sol, entre les pieds.
PIVOTS["bassin"] = (0.0, 0.0, 4.8)
