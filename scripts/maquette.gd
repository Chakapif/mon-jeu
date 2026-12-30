extends Node3D
## =============================================================================
## maquette.gd — Poser et retirer du décor pendant la partie
## =============================================================================
## Système « maquette », carte d'essai, posé par main.gd. /poser et /retirer au chat, les
## actions « poser » et « poser_retirer » par la porte de l'assistant (actions_essai.gd).
## Ce qu'on peut poser : data/maquette.json, une liste fermée, une ligne par modèle.
##
## Ce qui est posé s'écrit à part, à côté de la sauvegarde (<sauvegarde>_maquette.json) :
## ni la partie ni la carte d'origine ne changent, et l'effacer remet tout comme au départ.
## Absent ou abîmé, le jeu s'ouvre quand même (l'abîmé est mis de côté). On n'y lit que des
## noms de la liste et des nombres.
##
## Une maison posée est faite avec maison.gd, comme celle du joueur, mais ce n'est pas la
## sienne : construction.gd ne la voit pas, elle ne coûte rien, et rien ne la casse. Son
## coffre est le coffre personnel : son contenu est dans le compte, pas dans la maison.

const Plan := preload("res://scripts/plan_maison.gd")
const Maison := preload("res://scripts/maison.gd")
const ChosePosee := preload("res://scripts/chose_posee.gd")
const GrandeMaison := preload("res://scripts/grande_maison.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Souris := preload("res://scripts/souris_maquette.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const SYSTEME := "maquette"
const CHEMIN := "res://scripts/bdd/data/maquette.json"
const GROUPE := &"maquette"
const VERSION := 1
const SOUS_TERRE := 0.3
const MARCHE := 0.3   # du terrain au plancher
const MARGE_M := 0.6  # de large, autour des murs
const PETITE := [3, 3, 1]  # cases de large, de profond, étages : la maison d'une seule pièce
const PIEDS_ETAGE := 4     # cases de côté, au moins, pour loger un escalier
const SANS_TERRAIN := "il n'y a pas de terrain partout"

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
## Ce qui est posé : {"id", "modele", "x", "z", "angle", "par"}.
var posees: Array = []

var souris: Node3D       # /souris : souris_maquette.gd
var _noeuds := {}      # id -> Node3D
var _depart_vu := []   # les « cle » du départ déjà posées un jour


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _init() -> void:
	name = "Maquette"
	add_to_group(GROUPE)


func _ready() -> void:
	souris = Souris.new(self)
	add_child(souris)
	_lire()
	# Le terrain n'a de collisions qu'après une image de physique.
	await get_tree().physics_frame
	await get_tree().physics_frame
	for fiche: Dictionary in posees.duplicate():
		var refus := _monter(fiche)
		if refus != "":
			_noter("n° %d, %s : pas posé cette fois, %s" % [fiche["id"], fiche["modele"], refus])
	Navigation.refaire(self)
	if not _noeuds.is_empty():
		_noter("%d chose(s) en place à l'ouverture" % _noeuds.size())


# --- Poser ----------------------------------------------------------------------

## Pose [param modele] à [param point], tourné de [param angle] degrés (0 : sa porte vers
## +z). Renvoie {"ok", "texte", "id"}.
func poser(modele: String, point: Vector3, angle: float, par: String, taille := 1.0, mesures := PETITE) -> Dictionary:
	var nom := _modele(modele)
	if nom == "":
		return _non("Je ne sais pas poser « %s ». Je connais : %s." % [modele, ", ".join(reglages["modeles"].keys())])
	if posees.size() >= int(reglages["posees_max"]):
		return _non("Déjà %d choses posées, c'est le maximum : /retirer d'abord." % posees.size())
	var fiche := _fiche(_suivant(), nom, point, angle, taille, par, mesures)
	var refus := refus_de(fiche)
	var debut := Time.get_ticks_usec()
	if refus == "":
		refus = _monter(fiche)
	if refus != "":
		_noter("%s refusé en (%.1f ; %.1f) : %s" % [nom, point.x, point.z, refus])
		return _non("Impossible ici : %s." % refus)
	posees.append(fiche)
	Navigation.refaire(self)  # les ennemis le contournent
	var ecrit := _ecrire()
	_noter("%s, par %s, en %.0f ms%s" % [_ligne(fiche, "posé"), par, (Time.get_ticks_usec() - debut) / 1000.0, "" if ecrit else ", pas écrit"])
	_mesurer(fiche["id"])
	return {"ok": true, "id": fiche["id"], "texte": "Voilà %s%s (n° %d), à %.0f m de toi. /retirer l'enlève.%s" % [
		reglages["modeles"][nom]["nom"], _dire_les_mesures(fiche), fiche["id"], _loin(_noeuds[fiche["id"]].get_meta("milieu")),
		"" if ecrit else " Le fichier n'a pas pu être écrit : ce ne sera pas gardé."]}


## Des mètres aux cases : [largeur, profondeur, étages]. Un texte si ce n'est pas permis.
func mesures_de(largeur: float, profondeur: float, etages: int) -> Variant:
	var modele: Dictionary = reglages["modeles"]["maison"]
	var petit: float = modele["cotes_m"][0]
	var grand: float = modele["cotes_m"][1]
	if minf(largeur, profondeur) < petit - 1.0 or maxf(largeur, profondeur) > grand or etages < 1 or etages > int(modele["etages_max"]):
		return "Une maison fait de %d à %d m de côté, %d étages au plus. Pour un endroit précis : /poser maison x=26 z=159" % [petit, grand, modele["etages_max"]]
	var mesures := [_en_cases(largeur), _en_cases(profondeur), etages]
	if etages > 1 and mini(mesures[0], mesures[1]) < PIEDS_ETAGE:
		return "Pour loger l'escalier d'un étage, il faut au moins %.0f m de côté" % (PIEDS_ETAGE * Plan.CASE)
	return mesures


func _en_cases(metres: float) -> int:
	var cotes: Array = reglages["modeles"]["maison"]["cotes_m"]
	return clampi(roundi(metres / Plan.CASE), roundi(cotes[0] / Plan.CASE), roundi(cotes[1] / Plan.CASE))


func _dire_les_mesures(fiche: Dictionary) -> String:
	if not _est_grande(fiche):
		return ""
	return " de %.0f m sur %.0f%s" % [fiche["largeur"] * Plan.CASE, fiche["profondeur"] * Plan.CASE, ", %d étages" % fiche["etages"] if fiche["etages"] > 1 else ""]


static func _est_grande(fiche: Dictionary) -> bool:
	return fiche.has("largeur") and [fiche["largeur"], fiche["profondeur"], fiche["etages"]] != PETITE


# --- La vitesse du jeu, avant et après une pose ------------------------------------

const IMAGES_MESUREES := 60
var _durees := PackedFloat32Array()  # ms des dernières images
var _derniere := 0


func _process(_delta: float) -> void:
	var ici := Time.get_ticks_usec()
	if _derniere > 0:
		_durees.append((ici - _derniere) / 1000.0)
		if _durees.size() > IMAGES_MESUREES:
			_durees.remove_at(0)
	_derniere = ici


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_UNPAUSED:
		_derniere = 0  # le temps en pause ne compte pas


func _image_du_milieu() -> float:
	var triees := _durees.duplicate()
	triees.sort()
	return triees[triees.size() / 2] if not triees.is_empty() else 0.0


func _mesurer(id: int) -> void:
	var avant := _image_du_milieu()
	for i in IMAGES_MESUREES * 2 + 30:  # l'à-coup de la pose et les chemins ne comptent pas
		if not is_inside_tree():  # carte fermée entre-temps
			return
		await get_tree().process_frame
	if is_inside_tree():
		_noter("n° %d : une image prend %.1f ms, avant la pose %.1f ms ; %d dessins" % [id, _image_du_milieu(), avant,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


## Déplace, tourne ou agrandit une chose posée. [param numero] : 0, celle qu'on vise, sinon
## la dernière. [param change] : ce qui change parmi "x", "z", "taille" ; [param tourne] : degrés en plus. Refusé,
## rien ne bouge.
func changer(numero: int, corps_vise: Node, change: Dictionary, par: String, tourne := 0.0) -> Dictionary:
	var ancienne := _posee_de(corps_vise) if numero == 0 else _numero(numero)
	if ancienne.is_empty() and numero == 0 and not posees.is_empty():
		ancienne = posees.back()
	if ancienne.is_empty():
		return _non("Rien de posé par /poser%s." % ("" if numero == 0 else " au n° %d" % numero))
	var modele: Dictionary = reglages["modeles"][ancienne["modele"]]
	if change.has("taille") and modele["genre"] == "maison":
		return _non("Une maison garde sa taille.")
	var fiche := fiche_voulue(ancienne, change, tourne)
	if _heros_dessus(ancienne):
		return _non("Tu es dessus ou dedans (n° %d) : sors d'abord." % ancienne["id"])
	# La sienne ne doit pas la gêner : sans calque le temps de regarder.
	var corps: Array = _noeuds[ancienne["id"]].find_children("*", "StaticBody3D", true, false) if _noeuds.has(ancienne["id"]) else []
	var calques := corps.map(func(c: StaticBody3D) -> int: return c.collision_layer)
	for c: StaticBody3D in corps:
		c.collision_layer = 0
	var refus := refus_de(fiche)
	if refus != "":
		for i in corps.size():
			corps[i].collision_layer = calques[i]
		_noter("n° %d, changement refusé : %s" % [ancienne["id"], refus])
		return _non("Impossible : %s. Rien n'a bougé." % refus)
	_oter_le_noeud(ancienne)
	_monter(fiche)
	posees[posees.find(ancienne)] = fiche
	Navigation.refaire(self)
	var ecrit := _ecrire()
	_noter("%s, avant %s, par %s" % [_ligne(fiche, "changé"), _ligne(ancienne, ""), par])
	return {"ok": true, "id": fiche["id"], "texte": "C'est fait : %s (n° %d), angle %d, taille %s.%s" % [modele["nom"], fiche["id"],
		fiche["angle"], fiche["taille"], "" if ecrit else " Le fichier n'a pas pu être écrit : ce ne sera pas gardé."]}


## [param ancienne] avec ces changements, ramenée aux valeurs permises.
func fiche_voulue(ancienne: Dictionary, change: Dictionary, tourne := 0.0) -> Dictionary:
	var voulue := ancienne.merged(change, true)
	return _fiche(ancienne["id"], ancienne["modele"], Vector3(voulue["x"], 0.0, voulue["z"]), voulue["angle"] + tourne,
		voulue["taille"], ancienne["par"], _mesures(ancienne))


func est_une_maison(fiche: Dictionary) -> bool:
	return reglages["modeles"][fiche["modele"]]["genre"] == "maison"


## Le milieu qu'aurait la chose, au plancher ; null s'il n'y a pas de terrain dessous.
func milieu_de(fiche: Dictionary) -> Variant:
	if est_une_maison(fiche):
		var sol := _terrain(_cases(fiche))
		return null if sol["refus"] == SANS_TERRAIN else GrandeMaison.milieu(_cases(fiche)) + Vector3.UP * float(sol["y"])
	var chose := ChosePosee.new(reglages["modeles"][fiche["modele"]])
	var repere := _repere(fiche, chose)
	chose.free()
	return repere["place"].origin if repere.has("place") else null


# Une fiche aux valeurs permises : la maison au quart de tour, la taille dans ses bornes.
func _fiche(id: int, nom: String, point: Vector3, angle: float, taille: float, par: String, mesures := PETITE) -> Dictionary:
	var modele: Dictionary = reglages["modeles"][nom]
	var maison: bool = modele["genre"] == "maison"
	var fiche := {"id": id, "modele": nom, "x": snappedf(point.x, 0.01), "z": snappedf(point.z, 0.01),
		"angle": posmod(roundi(angle / 90.0) * 90 if maison else roundi(angle), 360),
		"taille": 1.0 if maison else snappedf(clampf(taille, modele["tailles"][0], modele["tailles"][1]), 0.01), "par": par}
	if maison:
		fiche.merge({"largeur": int(mesures[0]), "profondeur": int(mesures[1]), "etages": int(mesures[2])})  # en cases
	return fiche


static func _mesures(fiche: Dictionary) -> Array:
	return [fiche.get("largeur", PETITE[0]), fiche.get("profondeur", PETITE[1]), fiche.get("etages", PETITE[2])]


func _ligne(fiche: Dictionary, fait: String) -> String:
	return "n° %d, %s%s %s en (%.1f ; %.1f), angle %d, taille %s" % [fiche["id"], fiche["modele"], _dire_les_mesures(fiche), fait, fiche["x"], fiche["z"], fiche["angle"], fiche["taille"]]


func _numero(numero: int) -> Dictionary:
	for fiche: Dictionary in posees:
		if int(fiche["id"]) == numero:
			return fiche
	return {}


func _oter_le_noeud(fiche: Dictionary) -> void:
	if _noeuds.has(fiche["id"]):
		_noeuds[fiche["id"]].free()
		_noeuds.erase(fiche["id"])


## Pourquoi [param fiche] ne peut pas être posée ; "" si elle peut.
func refus_de(fiche: Dictionary) -> String:
	if reglages["modeles"][fiche["modele"]]["genre"] == "modele":
		return _refus_du_modele(fiche)
	var construction := get_node_or_null("../Construction")
	if construction != null:
		for case: Vector2i in _cases(fiche):
			var raison: String = construction._refus_du_lieu(Plan.sol(case))
			if raison != "":
				return raison.left(1).to_lower() + raison.substr(1)
	var sol := _terrain(_cases(fiche))
	return sol["refus"] if sol["refus"] != "" else _qui_gene(fiche, sol)


# --- Un modèle --------------------------------------------------------------------

# Son repère dans la carte, posé au plus bas du terrain qu'il couvre : rien ne flotte.
func _repere(fiche: Dictionary, chose: Node3D) -> Dictionary:
	var tour := Basis(Vector3.UP, deg_to_rad(fiche["angle"])).scaled(Vector3.ONE * float(fiche["taille"]))
	var ici := Vector3(fiche["x"], 0.0, fiche["z"])
	var haut := -INF
	var bas := INF
	var gene := ""
	for i in 5:
		for j in 5:
			var coin: Vector3 = chose.boite.position + chose.boite.size * Vector3(i / 4.0, 0.0, j / 4.0)
			var point := ici + tour * Vector3(coin.x, 0.0, coin.z)
			var touche := _rayon(point + Vector3.UP * 200.0, point + Vector3.DOWN * 40.0, Calques.OBSTACLES, _les_heros())
			if touche.is_empty():
				return {"refus": SANS_TERRAIN}
			if gene == "" and not _est_le_terrain(touche["collider"]):
				gene = _nom_de(touche["collider"])
			haut = maxf(haut, touche["position"].y)
			bas = minf(bas, touche["position"].y)
	var refus := ""
	if gene != "":
		refus = "quelque chose gêne (%s)" % gene
	elif bas < PlaceDeCombat.NIVEAU_EAU + 0.1:
		refus = "c'est dans l'eau, ou trop près"
	elif haut - bas > float(reglages["modeles"][fiche["modele"]].get("pente_m", 1.5)):
		refus = "le terrain est trop en pente (%.1f m d'un bord à l'autre)" % (haut - bas)
	return {"refus": refus, "place": Transform3D(tour, Vector3(ici.x, bas, ici.z))}


func _refus_du_modele(fiche: Dictionary) -> String:
	var construction := get_node_or_null("../Construction")
	if construction != null:
		var raison: String = construction._refus_du_lieu(Plan.sol(Plan.case_de(Vector3(fiche["x"], 0.0, fiche["z"]))))
		if raison != "":
			return raison.left(1).to_lower() + raison.substr(1)
	var chose := ChosePosee.new(reglages["modeles"][fiche["modele"]])
	var repere := _repere(fiche, chose)
	if repere["refus"] != "":
		chose.free()
		return repere["refus"]
	var forme := BoxShape3D.new()
	forme.size = chose.boite.size * float(fiche["taille"]) + Vector3(0.4, 0.0, 0.4)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = forme
	var place: Transform3D = repere["place"]
	demande.transform = Transform3D(place.basis.orthonormalized(), place * chose.boite.get_center() + Vector3.UP * 0.05)
	demande.collision_mask = Calques.OBSTACLES | Calques.PERSONNAGES
	chose.free()
	return _qui_est_la(demande)


# La hauteur du plancher, et ce qui empêche. [param cases] : tout ce que prend la maison.
func _terrain(cases: Array) -> Dictionary:
	var haut := -INF
	var bas := INF
	var gene := ""
	for case: Vector2i in cases:
		var milieu := Plan.centre(Plan.sol(case))
		for i in 5:
			for j in 5:
				var point := milieu + Vector3(i / 4.0 - 0.5, 0.0, j / 4.0 - 0.5) * Plan.CASE
				var touche := _rayon(point + Vector3.UP * 200.0, point + Vector3.DOWN * 40.0, Calques.OBSTACLES, _les_heros())
				if touche.is_empty():
					return {"y": 0.0, "bas": 0.0, "refus": SANS_TERRAIN}
				if gene == "" and not _est_le_terrain(touche["collider"]):
					gene = _nom_de(touche["collider"])
				haut = maxf(haut, touche["position"].y)
				bas = minf(bas, touche["position"].y)
	var refus := ""
	if gene != "":
		refus = "quelque chose gêne (%s)" % gene
	elif bas < PlaceDeCombat.NIVEAU_EAU + 0.1:
		refus = "c'est dans l'eau, ou trop près"
	elif haut - bas > float(reglages["denivele_max_m" if cases.size() <= PETITE[0] * PETITE[1] else "denivele_grande_m"]):
		refus = "le terrain est trop en pente (%.1f m d'un bord à l'autre)" % (haut - bas)
	return {"y": snappedf(haut + MARCHE, 0.01), "bas": snappedf(bas - SOUS_TERRE, 0.01), "refus": refus}


func _qui_gene(fiche: Dictionary, sol: Dictionary) -> String:
	var cases := _cases(fiche)
	var coins := Rect2(Vector2(cases[0]), Vector2.ONE)
	for case: Vector2i in cases:
		coins = coins.merge(Rect2(Vector2(case), Vector2.ONE))
	var taille := coins.size * Plan.CASE
	var centre := GrandeMaison.milieu(cases)
	var haut := Maison.HAUT_MUR * int(_mesures(fiche)[2]) + 2.0
	# Les murs, puis le soubassement, qui s'évase jusqu'au bas de la pente.
	var pied: float = (sol["y"] - sol["bas"]) * Maison.EVASEMENT if _est_grande(fiche) else 0.0
	for volume: Array in [[Vector3(taille.x + 2.0 * MARGE_M, haut, taille.y + 2.0 * MARGE_M), sol["y"] + 0.05 + haut / 2.0],
			[Vector3(taille.x + 2.0 * pied, 1.6, taille.y + 2.0 * pied), sol["bas"] + SOUS_TERRE + 0.9]]:
		if volume[0].x <= taille.x:
			continue
		var forme := BoxShape3D.new()
		forme.size = volume[0]
		var demande := PhysicsShapeQueryParameters3D.new()
		demande.shape = forme
		demande.transform = Transform3D(Basis.IDENTITY, centre + Vector3.UP * float(volume[1]))
		demande.collision_mask = Calques.OBSTACLES | Calques.PERSONNAGES
		var refus := _qui_est_la(demande)
		if refus != "":
			return refus
	return ""


func _qui_est_la(demande: PhysicsShapeQueryParameters3D) -> String:
	for touche in get_world_3d().direct_space_state.intersect_shape(demande, 32):
		if touche["collider"].is_in_group("joueur"):
			return "tu es dessus, recule un peu"
		if touche["collider"] is CharacterBody3D:
			return "quelqu'un est là"
		if not _est_le_terrain(touche["collider"]):
			return "quelque chose gêne (%s)" % _nom_de(touche["collider"])
	return ""


# Construit le nœud. "" si c'est fait.
func _monter(fiche: Dictionary) -> String:
	if reglages["modeles"][fiche["modele"]]["genre"] == "modele":
		var chose := ChosePosee.new(reglages["modeles"][fiche["modele"]])
		var repere := _repere(fiche, chose)
		if repere["refus"] == SANS_TERRAIN:
			chose.free()
			return SANS_TERRAIN
		chose.name = "Posee%d" % fiche["id"]
		chose.transform = repere["place"]
		chose.set_meta("milieu", chose.position)
		chose.set_meta("maquette", fiche["id"])
		add_child(chose)
		_noeuds[fiche["id"]] = chose
		return ""
	if _est_grande(fiche):
		var sol_large := _terrain(_cases(fiche))
		if sol_large["refus"] == SANS_TERRAIN:
			return SANS_TERRAIN
		var grande := GrandeMaison.new(_cases(fiche), _cote_de_la_porte(fiche), sol_large, fiche["etages"])
		_installer(fiche, grande, GrandeMaison.milieu(_cases(fiche)) + Vector3.UP * float(sol_large["y"]))
		return ""
	var cases := _cases(fiche)
	var sol := _terrain(cases)
	if sol["refus"] == SANS_TERRAIN:
		return SANS_TERRAIN
	var maison := Maison.new()
	maison.name = "Posee%d" % fiche["id"]
	for case: Vector2i in cases:
		maison.plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": sol["y"], "bas": sol["bas"]}
	var milieu := _case_du_milieu(fiche)
	var vers := _cote_de_la_porte(fiche)
	var porte := Plan.bord(milieu + vers * (PETITE[0] / 2), vers)
	for case: Vector2i in cases:
		for cote in Plan.VOISINES:
			if case + cote not in cases:
				var ou := Plan.bord(case, cote)
				maison.plan.pieces[ou] = {"piece": "porte" if ou == porte else "mur", "tour": maison.plan.dehors(ou)}
	for case: Vector2i in cases:
		maison.plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
	var centre := Plan.centre(Plan.sol(milieu)) + Vector3.UP * float(sol["y"])
	_installer(fiche, maison, centre)
	return ""


# Dans la carte, meublée. [param centre] : au milieu du plancher.
func _installer(fiche: Dictionary, maison: Node3D, centre: Vector3) -> void:
	maison.name = "Posee%d" % fiche["id"]
	maison.set_meta("milieu", centre)
	maison.set_meta("maquette", fiche["id"])
	add_child(maison)
	# En construction, le clic droit ne doit pas prendre ses pièces pour celles du joueur.
	for corps: Node in maison.find_children("*", "StaticBody3D", true, false):
		if corps.has_meta("place"):
			corps.remove_meta("place")
	# Chaque meuble garde son coin ; avec un étage, celui de l'escalier passe devant.
	var mesures := _mesures(fiche)
	for meuble: Array in reglages["modeles"][fiche["modele"]].get("meubles", []):
		var place := meuble.duplicate()
		place[1] += signf(place[1]) * (mesures[0] - PETITE[0]) * Plan.CASE / 2.0
		place[2] += signf(place[2]) * (mesures[1] - PETITE[1]) * Plan.CASE / 2.0
		if mesures[2] > 1 and place[1] < 0.0 and place[2] < 0.0:
			place[2] = -place[2]
			place[3] += 180
		_meubler(maison, centre, place, fiche["angle"])
	_noeuds[fiche["id"]] = maison


func _meubler(maison: Node3D, centre: Vector3, meuble: Array, angle: float) -> void:
	if not ResourceLoader.exists(meuble[0]):
		push_warning("maquette.gd : meuble absent, %s" % meuble[0])
		return
	var objet := (load(meuble[0]) as PackedScene).instantiate() as Node3D
	var tour := Basis(Vector3.UP, deg_to_rad(angle))
	objet.position = centre + tour * Vector3(meuble[1], 0.05, meuble[2])
	objet.basis = (tour * Basis(Vector3.UP, deg_to_rad(meuble[3]))).scaled(Vector3.ONE * float(meuble[4]))
	maison.add_child(objet)


# --- Retirer --------------------------------------------------------------------

## [param quoi] : "" (celle qu'on vise, sinon la dernière), un numéro, ou « tout ».
func retirer(quoi: String, corps_vise: Node, par: String) -> Dictionary:
	if posees.is_empty():
		return _non("Rien à retirer : il n'y a rien de posé par /poser. La maison que tu as construite se reprend avec H.")
	quoi = Mots.simple(quoi)
	var a_oter := []
	if quoi in ["tout", "tous", "toutes"]:
		a_oter = posees.duplicate()
	elif quoi.is_valid_int():
		a_oter = posees.filter(func(f: Dictionary) -> bool: return int(f["id"]) == int(quoi))
		if a_oter.is_empty():
			return _non("Pas de n° %s. Il y a : %s." % [quoi, ", ".join(posees.map(func(f: Dictionary) -> String: return "n° %d (%s)" % [f["id"], f["modele"]]))])
	else:
		var visee := _posee_de(corps_vise)
		a_oter = [visee if not visee.is_empty() else posees.back()]
	for fiche: Dictionary in a_oter:
		for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
			if _noeuds.has(fiche["id"]) and _est_dedans(joueur.global_position, fiche):
				return _non("Tu es dedans, ou sur son toit (n° %d) : sors d'abord." % fiche["id"])
	for fiche: Dictionary in a_oter:
		if _noeuds.has(fiche["id"]):
			_noeuds[fiche["id"]].free()
			_noeuds.erase(fiche["id"])
		posees.erase(fiche)
		_noter("%s, par %s" % [_ligne(fiche, "retiré"), par])
	Navigation.refaire(self)
	var dit: String = "C'est retiré : %s, n° %d." % [reglages["modeles"][a_oter[0]["modele"]]["nom"], a_oter[0]["id"]]
	if a_oter.size() > 1:
		dit = "Tout ce qui était posé par /poser est retiré (%d)." % a_oter.size()
	return {"ok": true, "id": a_oter[0]["id"], "texte": dit if _ecrire() else dit + " Le fichier n'a pas pu être écrit : ça reviendra."}


func _posee_de(noeud: Node) -> Dictionary:
	while noeud != null and noeud != self:
		if noeud.has_meta("maquette"):
			for fiche: Dictionary in posees:
				if fiche["id"] == noeud.get_meta("maquette"):
					return fiche
		noeud = noeud.get_parent()
	return {}


func _est_dedans(point: Vector3, fiche: Dictionary) -> bool:
	var noeud: Node3D = _noeuds[fiche["id"]]
	if noeud is ChosePosee:
		return noeud.boite.grow(0.3).has_point(noeud.global_transform.affine_inverse() * (point + Vector3.UP * 0.3))
	var milieu: Vector3 = noeud.get_meta("milieu")
	return Plan.case_de(point) in _cases(fiche) and point.y > milieu.y - 1.0 and point.y < milieu.y + 25.0


func _heros_dessus(fiche: Dictionary) -> bool:
	return _noeuds.has(fiche["id"]) and get_tree().get_nodes_in_group("joueur").any(func(joueur: Node3D) -> bool:
		return _est_dedans(joueur.global_position, fiche))


# --- Où -------------------------------------------------------------------------

## Ce que montre le joueur : {"point", "corps"}. En visant à la longue-vue, son point ;
## sinon le milieu de l'écran. Trop près (moins de [param recul]) ou rien : devant lui.
func vise(recul := 0.0) -> Dictionary:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	for noeud in get_tree().get_nodes_in_group("contexte_terminal"):
		var contexte: Dictionary = noeud.contexte_terminal()
		var lu = contexte.get("point_vise")
		if lu is Array:
			var objet = contexte.get("objet_vise")
			return {"point": Vector3(lu[0], lu[1], lu[2]), "corps": get_node_or_null(str(objet["chemin"])) if objet is Dictionary else null}
	var pres := maxf(float(reglages["devant_m"]), recul)
	var devant: Vector3 = heros.global_position + heros.devant() * pres
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {"point": devant, "corps": null}
	var de := camera.global_position
	var touche := _rayon(de, de - camera.global_basis.z * float(reglages["portee_m"]), Calques.OBSTACLES, [heros.get_rid()])
	if touche.is_empty():
		return {"point": devant, "corps": null}
	var point: Vector3 = touche["position"]
	var ecart := (point - heros.global_position) * Vector3(1, 0, 1)
	if ecart.length() < pres:
		point = heros.global_position + ecart.normalized() * pres if ecart.length() > 0.5 else devant
	return {"point": point, "corps": touche["collider"]}


## L'angle qui tourne la porte vers le joueur.
func angle_vers_le_joueur(point: Vector3) -> float:
	var vers := (get_tree().get_first_node_in_group("joueur") as Node3D).global_position - point
	return rad_to_deg(atan2(vers.x, vers.z))


func _modele(voulu: String) -> String:
	voulu = Mots.simple(voulu)
	var trouve := ""
	var mieux := 0.7
	for nom: String in reglages["modeles"]:
		for autre: String in [nom] + reglages["modeles"][nom].get("noms", []):
			var ressemble := Mots.ressemblance(Mots.simple(autre), voulu)
			if ressemble >= mieux:
				trouve = nom
				mieux = ressemble
	return trouve


static func _case_du_milieu(fiche: Dictionary) -> Vector2i:
	return Plan.case_de(Vector3(fiche["x"], 0.0, fiche["z"]))


func _cases(fiche: Dictionary) -> Array:
	var milieu := _case_du_milieu(fiche)
	var mesures := _mesures(fiche)
	var de_face := _cote_de_la_porte(fiche).x == 0  # la largeur est celle de la façade
	var en_x: int = mesures[0] if de_face else mesures[1]
	var en_z: int = mesures[1] if de_face else mesures[0]
	var cases := []
	for i in en_x:
		for j in en_z:
			cases.append(milieu + Vector2i(i - (en_x - 1) / 2, j - (en_z - 1) / 2))
	return cases


static func _cote_de_la_porte(fiche: Dictionary) -> Vector2i:
	return [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT][posmod(roundi(float(fiche.get("angle", 0)) / 90.0), 4)]


func _loin(point: Vector3) -> float:
	return (get_tree().get_first_node_in_group("joueur") as Node3D).global_position.distance_to(point)


func _rayon(de: Vector3, vers: Vector3, masque: int, exclus: Array[RID] = []) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, vers, masque, exclus))


# Une partie reprise dans la maison : le héros est là avant elle, et ce n'est pas du sol.
func _les_heros() -> Array[RID]:
	var corps: Array[RID] = []
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		corps.append(heros.get_rid())
	return corps


static func _est_le_terrain(noeud: Node) -> bool:
	while noeud != null and noeud.name != "Terrain":
		noeud = noeud.get_parent()
	return noeud != null


# Un nom qui parle : celui du plus proche parent nommé à la main.
static func _nom_de(noeud: Node) -> String:
	var parent := noeud
	while parent != null:
		if parent.has_meta("maquette"):
			return "le n° %d, déjà posé" % parent.get_meta("maquette")
		parent = parent.get_parent()
	while noeud.name.begins_with("@") and noeud.get_parent() != null:
		noeud = noeud.get_parent()
	return noeud.name


# --- Le fichier ------------------------------------------------------------------

func _chemin() -> String:
	var sauvegarde := get_node("/root/Sauvegarde")
	# Sans partie qui s'écrit (tests, --nouvelle-partie), rien ne s'écrit ici non plus.
	return sauvegarde.chemin.get_basename() + "_maquette.json" if sauvegarde.actif else ""


func _suivant() -> int:
	var plus_grand := 0
	for fiche: Dictionary in posees:
		plus_grand = maxi(plus_grand, int(fiche["id"]))
	return plus_grand + 1


func _lire() -> void:
	posees = []
	_depart_vu = []
	var chemin := _chemin()
	if chemin != "" and FileAccess.file_exists(chemin):
		var lecteur := JSON.new()  # parse_string ferait une erreur au journal
		if lecteur.parse(FileAccess.get_file_as_string(chemin)) == OK and lecteur.data is Dictionary and lecteur.data.get("posees") is Array:
			var vu = lecteur.data.get("depart_vu")
			_depart_vu = vu if vu is Array else []
			for fiche in lecteur.data["posees"]:
				if _fiche_saine(fiche):
					posees.append(_fiche(_suivant(), fiche["modele"], Vector3(fiche["x"], 0.0, fiche["z"]), fiche["angle"],
						fiche.get("taille", 1.0), str(fiche.get("par", "")), _mesures(fiche)))
				else:
					_noter("une ligne illisible est laissée de côté")
		else:
			var cote := "%s.abime-%d" % [chemin, int(Time.get_unix_time_from_system())]
			DirAccess.rename_absolute(chemin, cote)
			_noter("fichier abîmé, mis de côté (%s) : on repart du début" % cote.get_file())
	for fiche: Dictionary in reglages["depart"]:
		if fiche["cle"] not in _depart_vu:
			_depart_vu.append(fiche["cle"])
			posees.append(_fiche(_suivant(), fiche["modele"], Vector3(fiche["x"], 0.0, fiche["z"]), fiche["angle"],
				fiche.get("taille", 1.0), "la maquette de départ"))


func _fiche_saine(fiche: Variant) -> bool:
	if posees.size() >= int(reglages["posees_max"]) or not fiche is Dictionary or not fiche.get("modele") is String \
			or not reglages["modeles"].has(fiche["modele"]):
		return false
	# Les premières versions n'avaient ni taille ni mesures.
	var defauts := {"taille": 1.0, "largeur": PETITE[0], "profondeur": PETITE[1], "etages": PETITE[2]}
	for cle: String in ["x", "z", "angle"] + defauts.keys():
		var lu = fiche.get(cle, defauts.get(cle))
		if not (lu is float or lu is int) or not is_finite(lu) or absf(lu) >= 1000.0:
			return false
	var maison: Dictionary = reglages["modeles"]["maison"]
	var mesures := _mesures(fiche)
	return mini(mesures[0], mesures[1]) >= PETITE[0] and maxi(mesures[0], mesures[1]) <= roundi(maison["cotes_m"][1] / Plan.CASE) \
		and mesures[2] >= 1 and mesures[2] <= maison["etages_max"] and (mesures[2] < 2 or mini(mesures[0], mesures[1]) >= PIEDS_ETAGE)


# D'abord à côté, puis à la place : une écriture coupée ne perd rien.
func _ecrire() -> bool:
	var chemin := _chemin()
	if chemin == "":
		return true
	var texte := JSON.stringify({"version": VERSION, "depart_vu": _depart_vu, "posees": posees}, "\t")
	var fichier := FileAccess.open(chemin + ".tmp", FileAccess.WRITE)
	if fichier == null:
		push_warning("maquette.gd : maisons posées pas écrites, %s (%s)" % [chemin, error_string(FileAccess.get_open_error())])
		return false
	fichier.store_string(texte)
	fichier.close()
	return FileAccess.get_file_as_string(chemin + ".tmp") == texte and DirAccess.rename_absolute(chemin + ".tmp", chemin) == OK


static func _non(texte: String) -> Dictionary:
	return {"ok": false, "texte": texte, "id": 0}


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("maquette", texte)
