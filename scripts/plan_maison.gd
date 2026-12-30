extends RefCounted
## =============================================================================
## plan_maison.gd — Le plan d'une maison : quelles pièces, où, et les règles
## =============================================================================
## Rien que des cases et des règles : ni dessin, ni souris, ni matériaux. Le sol
## du monde est quadrillé en cases carrées, toujours les mêmes. Un sol ou un toit
## remplit une case ; un mur ou une porte est sur un bord, entre deux cases ; un meuble est
## sur un sol, un lustre pend sous un toit.
##
## Une pièce a une place (Vector3i : case x, case z, genre) et ses données :
##   {"piece": "sol", "tour": 0 à 3, "y": dessus du sol, "bas": pied du soubassement}
## "y" et "bas" ne servent qu'aux sols : le reste suit le sol voisin.

enum { SOL, BORD_X, BORD_Z, TOIT, MEUBLE, PLAFOND }  # BORD_X : bord en x = i ; BORD_Z : en z = j

const BORDS := [BORD_X, BORD_Z]
const PIECES := ["sol", "mur", "porte", "toit"]
## Système « lit_et_coffre ». Un seul de chaque, sur un sol.
const UNIQUES := ["lit", "coffre"]
## Système « meubles_maison ». L'armoire a son dos nu : contre un mur. Le lustre : sous un toit.
const DECOR := ["armoire", "brasero", "lustre"]
const MEUBLES := UNIQUES + DECOR
## De quel côté de la case est le dos d'un meuble, selon son tour.
const DOS: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT]
## Côté d'une case, en mètres : les pièces du kit font 2 m, agrandies 4/3 fois.
const CASE := 8.0 / 3.0
const VOISINES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

var pieces := {}  # place -> données


static func case_de(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CASE), floori(point.z / CASE))


static func sol(case: Vector2i) -> Vector3i:
	return Vector3i(case.x, case.y, SOL)


static func toit(case: Vector2i) -> Vector3i:
	return Vector3i(case.x, case.y, TOIT)


static func meuble(case: Vector2i, nom := "") -> Vector3i:
	return Vector3i(case.x, case.y, PLAFOND if nom == "lustre" else MEUBLE)


## Le bord entre une case et sa voisine du côté [param cote] (voir VOISINES).
static func bord(case: Vector2i, cote: Vector2i) -> Vector3i:
	var de := case + Vector2i(maxi(cote.x, 0), maxi(cote.y, 0))
	return Vector3i(de.x, de.y, BORD_X if cote.x != 0 else BORD_Z)


## Où irait cette pièce si on montrait ce point du sol : la case, ou son bord le
## plus proche.
static func place(piece: String, point: Vector3) -> Vector3i:
	var case := case_de(point)
	if piece == "sol":
		return sol(case)
	if piece == "toit":
		return toit(case)
	if piece in MEUBLES:
		return meuble(case, piece)
	var dedans := Vector2(point.x / CASE - case.x - 0.5, point.z / CASE - case.y - 0.5)
	if absf(dedans.x) > absf(dedans.y):
		return bord(case, Vector2i(1 if dedans.x > 0.0 else -1, 0))
	return bord(case, Vector2i(0, 1 if dedans.y > 0.0 else -1))


## La ou les deux cases que touche une place.
static func cases_de(ou: Vector3i) -> Array[Vector2i]:
	var case := Vector2i(ou.x, ou.y)
	match ou.z:
		BORD_X:
			return [case, case + Vector2i.LEFT]
		BORD_Z:
			return [case, case + Vector2i.UP]
	return [case]


## Le milieu d'une place, à la hauteur zéro.
static func centre(ou: Vector3i) -> Vector3:
	return Vector3(ou.x + (0.0 if ou.z == BORD_X else 0.5), 0.0,
		ou.y + (0.0 if ou.z == BORD_Z else 0.5)) * CASE


func a_un_sol(case: Vector2i) -> bool:
	return pieces.has(sol(case))


func a_un_toit(case: Vector2i) -> bool:
	return pieces.has(toit(case))


## Où est ce meuble, ou null.
func place_du_meuble(nom: String) -> Variant:
	for ou: Vector3i in pieces:
		if pieces[ou]["piece"] == nom:
			return ou
	return null


## Le tour qui met un meuble de cette case dos à un mur, à partir de [param tour] ; -1 : aucun.
func dos_au_mur(case: Vector2i, tour := 0) -> int:
	for i in 4:
		if pieces.get(bord(case, DOS[(tour + i) % 4]), {}).get("piece", "") == "mur":
			return (tour + i) % 4
	return -1


# Vrai si ce meuble a encore ce qui le tient : le mur derrière l'armoire, le toit du lustre.
func _meuble_tenu(ou: Vector3i) -> bool:
	var case := Vector2i(ou.x, ou.y)
	match pieces[ou]["piece"]:
		"armoire":
			return dos_au_mur(case, pieces[ou]["tour"]) == pieces[ou]["tour"]
		"lustre":
			return a_un_toit(case)
	return true


## La hauteur du sol que touche cette place, ou null.
func niveau(ou: Vector3i) -> Variant:
	for case in cases_de(ou):
		if a_un_sol(case):
			return pieces[sol(case)]["y"]
	return null


## Les hauteurs des sols collés à cette case, sans doublon.
func niveaux_voisins(case: Vector2i) -> Array:
	var trouves := []
	for cote in VOISINES:
		var y: Variant = niveau(sol(case + cote))
		if y != null and not trouves.has(y):
			trouves.append(y)
	return trouves


## Vers où regarde la face extérieure d'un mur posé ici (0 : +Z, 1 : +X, 2 : -Z,
## 3 : -X) : du côté sans sol, ou à l'opposé si [param retourne].
func dehors(ou: Vector3i, retourne := false) -> int:
	var tour := 1 if ou.z == BORD_X else 0
	if a_un_sol(cases_de(ou)[0]):
		tour += 2
	return (tour + (2 if retourne else 0)) % 4


## Pourquoi cette pièce ne tiendrait pas là ; "" si elle tient.
func refus(piece: String, ou: Vector3i) -> String:
	if pieces.has(ou):
		return "Il y a déjà une pièce ici"
	if piece == "sol":
		return ""
	if cases_de(ou).all(func(c: Vector2i) -> bool: return not a_un_sol(c)):
		return "Il faut un sol à côté" if ou.z in BORDS else "Il faut un sol en dessous"
	if piece == "armoire" and dos_au_mur(Vector2i(ou.x, ou.y)) < 0:
		return "Il faut un mur derrière"
	if piece == "lustre" and not a_un_toit(Vector2i(ou.x, ou.y)):
		return "Il faut un toit au-dessus"
	if piece in UNIQUES and place_du_meuble(piece) != null:
		return "Ta maison a déjà un %s" % piece
	if piece == "toit" and not _toit_tenu(ou):
		return "Il faut un mur au bord, ou un toit à côté"
	return ""


## Pourquoi on ne peut pas reprendre cette pièce ; "" si rien ne repose dessus.
func refus_de_reprendre(ou: Vector3i) -> String:
	if not pieces.has(ou):
		return "Il n'y a pas de pièce ici"
	var gardee: Dictionary = pieces[ou]
	pieces.erase(ou)
	var raison := ""
	for autre: Vector3i in pieces:
		if autre.z == SOL:
			continue
		if cases_de(autre).all(func(c: Vector2i) -> bool: return not a_un_sol(c)):
			raison = "Reprends d'abord " + ("le toit" if autre.z == TOIT
				else _le(pieces[autre]["piece"]) if autre.z in [MEUBLE, PLAFOND] else "le mur ou la porte")
		elif autre.z in [MEUBLE, PLAFOND] and not _meuble_tenu(autre):
			raison = "Reprends d'abord " + _le(pieces[autre]["piece"])
		elif autre.z == TOIT and not _toit_tenu(autre):
			raison = "Ce qui reste du toit ne tiendrait plus"
	pieces[ou] = gardee
	return raison


static func _le(nom: String) -> String:
	return "l'armoire" if nom == "armoire" else "le " + nom


## Une pièce est détruite : elle s'en va, et ce qui ne tient plus avec elle. Renvoie
## les places vidées, la sienne d'abord.
func casser(ou: Vector3i) -> Array[Vector3i]:
	var perdues: Array[Vector3i] = [ou]
	pieces.erase(ou)
	# Un toit tient par ses voisins : ceux d'un même groupe tombent ensemble.
	for autre: Vector3i in pieces.keys():
		if autre.z == TOIT and not _toit_tenu(autre):
			perdues.append(autre)
	for autre in perdues:
		pieces.erase(autre)
	for autre: Vector3i in pieces.keys():
		if autre.z in [MEUBLE, PLAFOND] and not _meuble_tenu(autre):
			perdues.append(autre)
			pieces.erase(autre)
	return perdues


# Un toit tient si, de toit en toit, on arrive à une case avec un mur au bord.
func _toit_tenu(depuis: Vector3i) -> bool:
	var a_voir: Array[Vector2i] = [Vector2i(depuis.x, depuis.y)]
	var vues := {a_voir[0]: true}
	while not a_voir.is_empty():
		var case: Vector2i = a_voir.pop_back()
		for cote in VOISINES:
			if pieces.has(bord(case, cote)):
				return true
			if a_un_toit(case + cote) and not vues.has(case + cote):
				vues[case + cote] = true
				a_voir.append(case + cote)
	return false


## Les cases d'où on ne sort que par une porte : {case: vrai}. Les ennemis n'y
## entrent pas, porte ouverte ou non, comme au donjon.
func fermees() -> Dictionary:
	var dedans := {}
	var ouvertes: Array[Vector2i] = []
	for ou: Vector3i in pieces:
		if ou.z != SOL:
			continue
		var case := Vector2i(ou.x, ou.y)
		dedans[case] = true
		if VOISINES.any(func(cote: Vector2i) -> bool:
				return not a_un_sol(case + cote) and not pieces.has(bord(case, cote))):
			ouvertes.append(case)
	while not ouvertes.is_empty():
		var case: Vector2i = ouvertes.pop_back()
		if not dedans.erase(case):
			continue
		for cote in VOISINES:
			if dedans.has(case + cote) and not pieces.has(bord(case, cote)):
				ouvertes.append(case + cote)
	return dedans


## Ce qui s'écrit dans la sauvegarde.
func vers_liste() -> Array:
	var liste := []
	for ou: Vector3i in pieces:
		var p: Dictionary = pieces[ou]
		var ligne := {"piece": p["piece"], "place": [ou.x, ou.y, ou.z], "tour": p["tour"]}
		if ou.z == SOL:
			ligne["y"] = p["y"]
			ligne["bas"] = p["bas"]
		liste.append(ligne)
	return liste


## Relit une liste : une pièce illisible ou qui ne tient pas est laissée de côté.
## Renvoie le nombre de pièces perdues.
func lire(liste: Variant) -> int:
	pieces.clear()
	if not liste is Array:
		return 0 if liste == null else 1
	var lues := {}
	for ligne in liste:
		var piece := _lire_piece(ligne)
		if not piece.is_empty():
			lues[piece["place"]] = piece
	# Les sols, puis les murs, puis les toits et les meubles : chacun a besoin des précédents.
	for genres: Array in [[SOL], BORDS, [TOIT, MEUBLE], [PLAFOND]]:
		for ou: Vector3i in lues:
			if ou.z in genres:
				pieces[ou] = lues[ou]
	for ou: Vector3i in pieces.keys():
		var piece: Dictionary = pieces[ou]
		piece.erase("place")
		if ou.z != SOL:
			pieces.erase(ou)
			if refus(piece["piece"], ou).is_empty():
				pieces[ou] = piece
	return (liste as Array).size() - pieces.size()


static func _lire_piece(ligne: Variant) -> Dictionary:
	if not ligne is Dictionary or not ligne.get("piece") in PIECES + MEUBLES:
		return {}
	var nombres: Variant = ligne.get("place")
	if not nombres is Array or nombres.size() != 3 \
			or not nombres.all(func(n: Variant) -> bool: return n is float or n is int):
		return {}
	var ou := Vector3i(int(nombres[0]), int(nombres[1]), int(nombres[2]))
	var genres := {"sol": [SOL], "mur": [BORD_X, BORD_Z], "porte": [BORD_X, BORD_Z], "toit": [TOIT],
		"lit": [MEUBLE], "coffre": [MEUBLE], "armoire": [MEUBLE], "brasero": [MEUBLE], "lustre": [PLAFOND]}
	if not ou.z in genres[ligne["piece"]]:
		return {}
	var tour: Variant = ligne.get("tour", 0)
	var piece := {"place": ou, "piece": ligne["piece"], "tour": posmod(int(tour), 4) if tour is float or tour is int else 0}
	if ou.z == SOL:
		for cle: String in ["y", "bas"]:
			var hauteur: Variant = ligne.get(cle)
			if not (hauteur is float or hauteur is int) or not is_finite(hauteur):
				return {}
			piece[cle] = float(hauteur)
	return piece
