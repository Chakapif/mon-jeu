extends RefCounted
## =============================================================================
## ouvreur_de_murs.gd — Quand un infernal ouvre un mur au lieu de passer la porte
## =============================================================================
##     var choix := ouvreur.choisir(infernal, coffre.global_position, false)
##     if not choix.is_empty(): infernal.marche.viser(choix["cible"])
## Son chemin normal passe par les portes, fermées ou non. Il abat un mur seulement si :
##   prévu    la vague le dit (« ouvre_un_mur » de son groupe) ;
##   bouché   aucun chemin n'arrive, ou il n'avance plus ;
##   défendu  il y a du monde devant la porte où il allait ;
##   trop long  le mur raccourcit son chemin de plus de « detour_m ».
## Une brèche déjà ouverte sur son chemin lui suffit : il la prend. Réglages :
## « ouvre_les_murs » de data/siege.json.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const MurAOuvrir := preload("res://scripts/mur_a_ouvrir.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const ARRIVE_M := 2.5  # le coffre est plein : le chemin s'arrête contre lui
const A_COTE_M := 1.0  # la place devant le mur est libre si la carte des chemins l'a, à ça près

var chateau: Node3D  # chateau_cassable.gd
var reglages: Dictionary

var _vises := {}  # la cible -> l'ennemi qui s'en charge


func _init(le_chateau: Node3D, les_reglages: Dictionary) -> void:
	chateau = le_chateau
	reglages = les_reglages


## {"cible", "nom", "pourquoi"}, ou {} s'il garde son chemin. [param but] : où il va.
func choisir(ennemi: CharacterBody3D, but: Vector3, prevu: bool) -> Dictionary:
	_oublier_les_finis()
	var navigation := Navigation.pour(ennemi)
	if not navigation.est_prete():
		return {}
	var route: PackedVector3Array = navigation.chemin(ennemi.global_position, but)
	var portes := _portes_sur(navigation, route)
	var pourquoi := ""
	if not _arrive(route, but):
		pourquoi = "bouché"
	elif portes.is_empty():
		return {}  # il est dans la cour, ou une brèche l'y mène
	elif prevu:
		pourquoi = "prévu"
	elif ennemi.marche.coince >= float(reglages["bouche_s"]):
		pourquoi = "bouché"
	elif portes.any(_defendue):
		pourquoi = "défendu"
	var longueur_max := INF if pourquoi != "" else Navigation.longueur_de(route) - float(reglages["detour_m"])
	var choisi := _le_plus_court(navigation, ennemi.global_position, but, longueur_max)
	if choisi.is_empty():
		return {}
	var cible := MurAOuvrir.creer(choisi["mur"], choisi["moitie"], choisi["place"], int(reglages["coups"]))
	_vises[cible] = ennemi
	return {"cible": cible, "nom": choisi["nom"], "pourquoi": pourquoi if pourquoi != "" else "trop long"}


## Les murs dont un ennemi s'occupe en ce moment.
func vises() -> Array:
	_oublier_les_finis()
	return _vises.keys()


func _oublier_les_finis() -> void:
	for cible in _vises.keys():
		var ennemi = _vises[cible]  # sans type : il a pu quitter le jeu
		if is_instance_valid(cible) and is_instance_valid(ennemi) and ennemi.est_vivant() \
				and ennemi.marche != null and ennemi.marche.cible == cible:
			continue
		_vises.erase(cible)
		if is_instance_valid(cible):
			cible.queue_free()


static func _arrive(route: PackedVector3Array, la: Vector3) -> bool:
	return not route.is_empty() and Bulle.distance_a_plat(route[-1], la) <= ARRIVE_M and absf(route[-1].y - la.y) < 2.0


func _portes_sur(navigation: Node, route: PackedVector3Array) -> Array:
	return navigation.passages_sur(route).filter(func(cle: String) -> bool: return chateau.portes.has(cle)) \
		.map(func(cle: String) -> Node3D: return chateau.portes[cle])


func _defendue(porte: Node3D) -> bool:
	var combien := 0
	for groupe: String in reglages["defenseurs"]:
		for un: Node3D in chateau.get_tree().get_nodes_in_group(groupe):
			var vie: Node = un if un.has_method("est_vivant") else un.get_node_or_null("CombatJoueur")
			if (vie == null or vie.est_vivant()) \
					and un.global_position.distance_to(porte.global_position) <= float(reglages["defendue_m"]):
				combien += 1
	return combien >= int(reglages["defendue_par"])


# La moitié de mur par laquelle son chemin est le plus court, sans passer par une autre
# ouverture ; {} si aucune ne fait moins de [param maximum] mètres.
func _le_plus_court(navigation: Node, de: Vector3, but: Vector3, maximum: float) -> Dictionary:
	var choix: Array[Dictionary] = []
	for nom: String in chateau.murs:
		var mur: Node3D = chateau.murs[nom]
		for moitie: int in [-1, 1]:
			if _libre(mur, moitie):
				choix.append(_mesurer(nom, mur, moitie, de, but))
	# À vol d'oiseau d'abord : les autres n'ont pas besoin d'être cherchés sur la carte.
	choix.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["au_moins"] < b["au_moins"])
	var meilleur := {}
	for un: Dictionary in choix:
		if un["au_moins"] >= maximum:
			break
		var longueur := _longueur_par(navigation, un, de, but)
		if longueur < maximum:
			maximum = longueur
			meilleur = un
	return meilleur


func _libre(mur: Node3D, moitie: int) -> bool:
	return mur.casse_ici(mur.milieu(moitie)) and mur.etat()[0 if moitie < 0 else 1] < int(mur.reglages["coups"]) \
		and not _vises.keys().any(func(c: Node3D) -> bool: return c.mur == mur and c.moitie == moitie)


func _mesurer(nom: String, mur: Node3D, moitie: int, de: Vector3, but: Vector3) -> Dictionary:
	var milieu: Vector3 = mur.milieu(moitie)
	var centre := Vector3(chateau.reglages["centre"][0], milieu.y, chateau.reglages["centre"][1])
	var dehors: Vector3 = mur.pan.global_basis.z.normalized()
	if dehors.dot(centre - milieu) > 0.0:
		dehors = -dehors
	var recul: float = mur.taille_courtine().z / 2.0 + float(reglages["recul_m"])
	return {"nom": nom, "mur": mur, "moitie": moitie, "place": milieu + dehors * recul, "derriere": milieu - dehors * recul,
		"au_moins": de.distance_to(milieu) + milieu.distance_to(but)}


# Dehors jusqu'au mur, puis de l'autre côté jusqu'au but ; INF s'il faut une autre ouverture.
func _longueur_par(navigation: Node, un: Dictionary, de: Vector3, but: Vector3) -> float:
	for cle: String in ["place", "derriere"]:
		var praticable: Vector3 = navigation.au_plus_pres(un[cle])
		if Bulle.distance_a_plat(praticable, un[cle]) > A_COTE_M:
			return INF
		un[cle] = praticable
	var longueur: float = un["place"].distance_to(un["derriere"])
	for bouts: Array in [[de, un["place"]], [un["derriere"], but]]:
		var route: PackedVector3Array = navigation.chemin(bouts[0], bouts[1])
		if not _arrive(route, bouts[1]) or navigation.par_un_passage(route):
			return INF
		longueur += Navigation.longueur_de(route)
	return longueur
