extends RefCounted
## =============================================================================
## contenus_fenetres.gd — Ce qu'une petite fenêtre peut dire
## =============================================================================
## Une fonction par contenu de data/petites_fenetres.json, appelée deux fois par seconde
## tant que sa fenêtre est là (petites_fenetres.gd). La liste est écrite ici, à la main :
## aucun nom venu du chat ou d'un fichier ne sert à lire une propriété ni à lancer du code.
## Un contenu de plus : sa ligne dans les données, sa ligne dans texte(), sa fonction.

const Coulisses := preload("res://scripts/coulisses.gd")
const MANNEQUIN := "mannequin"  # coup_donne.gd : il ne perd rien, mais sert à mesurer

var _reglages: Dictionary
var _arbre: SceneTree
var _horloge: Timer       # le temps de jeu : arrêté en pause
var _coups: Array = []    # [instant, dégâts], du plus ancien au plus récent
var _debut_coups := 0.0
var _debut_combat := -1.0
var _vu_en_combat := 0.0
var _dernier_combat := 0.0


func _init(reglages: Dictionary, arbre: SceneTree, horloge: Timer) -> void:
	_reglages = reglages
	_arbre = arbre
	_horloge = horloge


## [param note] : ce que le joueur a écrit, pour la note seulement.
func texte(contenu: String, note := "") -> String:
	match contenu:
		"images": return _images()
		"degats": return _degats()
		"cible": return _cible()
		"sorts": return _sorts()
		"ennemis": return _ennemis()
		"position": return _position()
		"heure": return _heure()
		"chrono": return _chrono()
		"note": return note
	return ""


## Les coups ne sont comptés que si une fenêtre les montre.
func ecouter(oui: bool) -> void:
	var signal_coup: Signal = _joueur().coup_donne
	if oui and not signal_coup.is_connected(_sur_coup):
		signal_coup.connect(_sur_coup)
	elif not oui and signal_coup.is_connected(_sur_coup):
		signal_coup.disconnect(_sur_coup)
		_coups.clear()


func _joueur() -> Node:
	return _arbre.root.get_node("Joueur")


func _heros() -> Node3D:
	return _arbre.get_first_node_in_group("joueur")


func _maintenant() -> float:
	return _horloge.wait_time - _horloge.time_left


func _images() -> String:
	return "%d FPS" % roundi(Engine.get_frames_per_second())


func _sur_coup(_cible_touchee: Node3D, _sort: String, voulu: int, pris: int, evite: String, _critique: bool) -> void:
	_oublier_les_vieux_coups()
	if _coups.is_empty():
		_debut_coups = _maintenant()
	_coups.append([_maintenant(), voulu if evite == MANNEQUIN else pris])


func _oublier_les_vieux_coups() -> void:
	var limite := _maintenant() - float(_reglages["degats_sur_s"])
	while not _coups.is_empty() and _coups[0][0] < limite:
		_coups.pop_front()


func _degats() -> String:
	_oublier_les_vieux_coups()
	var total := 0
	for coup: Array in _coups:
		total += coup[1]
	# Au début d'un combat, la moyenne ne compte pas les secondes d'avant.
	var duree := clampf(_maintenant() - _debut_coups, 1.0, float(_reglages["degats_sur_s"]))
	return "Dégâts : %d /s" % roundi(total / duree)


func _cible() -> String:
	var ciblage := _arbre.get_first_node_in_group("ciblage")
	var cible: Node3D = ciblage.cible_actuelle() if ciblage != null else null
	if cible == null or not cible.get("personnage") is Personnage:
		return "Cible : aucune\n "  # deux lignes, toujours : la fenêtre ne change pas de taille
	var p: Personnage = cible.personnage
	return "%s\n%d / %d, à %d m" % [p.obtenir_nom(), p.obtenir_pv(), p.obtenir_pv_max(),
		roundi(cible.global_position.distance_to(_heros().global_position))]


func _sorts() -> String:
	var combat := _heros().get_node("CombatJoueur")
	var lignes: PackedStringArray = []
	for id: String in _joueur().personnage.sorts.obtenir_barre():
		if id != "":
			var reste: float = combat.recharge_restante(id)
			lignes.append("%s : %s" % [_joueur().capacite(id).get("nom", id), "%d s" % ceili(reste) if reste > 0.0 else "prêt"])
	return "\n".join(lignes) if not lignes.is_empty() else "Aucun sort"


func _ennemis() -> String:
	var ici := _heros().global_position
	var rayon := float(_reglages["ennemis_rayon_m"])
	var nombre := 0
	for ennemi: Node3D in _arbre.get_nodes_in_group("ennemis"):
		if ennemi.global_position.distance_squared_to(ici) <= rayon * rayon and ennemi.est_vivant() and not Coulisses.y_est(ennemi):
			nombre += 1
	return "Ennemis : %d à moins de %d m" % [nombre, int(rayon)]


func _position() -> String:
	var ici := _heros().global_position
	return "x %d, z %d, hauteur %d" % [roundi(ici.x), roundi(ici.z), roundi(ici.y)]


func _heure() -> String:
	return Time.get_time_string_from_system().left(5)


# Un combat dure jusqu'à cinq secondes sans coup donné ni reçu (regeneration.gd).
func _chrono() -> String:
	var regeneration := _heros().get_node("Regeneration")
	if regeneration.en_combat():
		if _debut_combat < 0.0:
			_debut_combat = _maintenant()
		_vu_en_combat = _maintenant()
		return "Combat : %s" % _duree(_vu_en_combat - _debut_combat)
	if _debut_combat >= 0.0:
		_dernier_combat = maxf(_vu_en_combat - _debut_combat - regeneration.DELAI_SANS_COMBAT, 0.0)
		_debut_combat = -1.0
	return "Dernier combat : %s" % _duree(_dernier_combat)


static func _duree(secondes: float) -> String:
	return "%d:%02d" % [int(secondes) / 60, int(secondes) % 60]
