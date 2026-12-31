extends Node
## =============================================================================
## temoin_du_combat.gd — Il regarde le combat contre Sauron, du début à la fin
## =============================================================================
## Sans rien montrer ni rien dire : il note, à chaque image du combat (combat_final.gd,
## groupe « boss_final »), ce que le héros porte et ce qui le protège. À la victoire, il dit
## quels titres elle vaut (titres.json, « quand ») :
##   « sauron »              toute victoire qui compte ;
##   « sauron_sans_violet »  la même, sans aucune pièce interdite portée un seul instant.
## Ne compte pas : un essai (/phase, /sauron), /immortel ou « Invincible » allumé un seul
## instant, une commande d'essai lancée pendant le combat (commandes_terminal.gd, « lancees »),
## une mort sans risque (« mort_gratuite »). Posé par exploits.gd, qui donne les titres.
## Tout ce qu'il voit va au journal de partie (catégorie « titres »).

## La victoire vaut ces titres. [param portes] : ce qu'il portait à la fin (emplacement -> clé).
signal victoire(titres: Array[String], portes: Dictionary)

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Titres := preload("res://scripts/titres/titres.gd")

var _combat: Node
var _suivi := false
var _gache := ""                     # "" : rien vu ; sinon ce qui retire tous les titres
var _interdits: Array[String] = []   # les pièces interdites vues sur lui
var _commandes := 0                  # Commandes.lancees au début du combat
var _portes := {}


func _init() -> void:
	name = "TemoinDuCombat"


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_combat):
		_suivi = false
		_combat = get_tree().get_first_node_in_group("boss_final")
		if _combat == null:
			return
		if not _combat.termine.is_connected(_sur_la_fin):
			_combat.termine.connect(_sur_la_fin)
	var en_cours: bool = _combat.en_cours()
	if en_cours and not _suivi:
		_commencer()
	elif not en_cours and _suivi:
		_suivi = false  # fini sans « termine » : la carte change, rien n'est donné
		_noter("combat contre le Sorcier fini sans issue : aucun titre")
	if _suivi:
		regarder()


## Vrai du début du combat jusqu'à sa fin.
func suit() -> bool:
	return _suivi


## Ce qui retire tous les titres, "" si rien.
func gache() -> String:
	return _gache


## Les pièces interdites vues pendant ce combat.
func interdits() -> Array[String]:
	return _interdits.duplicate()


func _commencer() -> void:
	_suivi = true
	_gache = ""
	_interdits = []
	_commandes = Commandes.lancees
	var personnage: Personnage = get_node("/root/Joueur").personnage
	_noter("combat contre le Sorcier commencé : niveau %d, porte %s" % [personnage.obtenir_niveau(), personnage.equipement.portes()])
	regarder()


## Un regard : appelé à chaque image du combat, et une dernière fois à la fin.
func regarder() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if _gache == "":
		_gache = _ce_qui_gache(personnage)
		if _gache != "":
			_noter("aucun titre pour ce combat : %s" % _gache)
	_portes = personnage.equipement.portes()
	for cle in Titres.interdits(_portes):
		if cle not in _interdits:
			_interdits.append(cle)
			_noter("pièce interdite portée : %s (%s)" % [cle, Catalogue.obtenir_objet(cle).get("rarete", "")])


func _ce_qui_gache(personnage: Personnage) -> String:
	if "essai" in _combat and _combat.essai != null and _combat.essai.en_essai:
		return "un essai"
	if personnage.immortel:
		return "/immortel"
	if _invincible():
		return "Invincible"
	if get_tree().get_first_node_in_group("mort_gratuite") != null:
		return "une mort sans risque"
	if Commandes.lancees != _commandes:
		return "une commande d'essai"
	return ""


# La case « Invincible » de F1, comme combat_final.gd.
func _invincible() -> bool:
	return get_tree().get_nodes_in_group("joueur").any(func(joueur: Node) -> bool:
		return joueur.has_node("StatsVitales") and joueur.get_node("StatsVitales").invincible)


# termine est émis une fois le combat démonté : un dernier regard, puis le verdict.
func _sur_la_fin(gagne: bool) -> void:
	if not _suivi:
		return
	regarder()
	_suivi = false
	if not gagne or _gache != "":
		_noter("combat contre le Sorcier %s : aucun titre%s" % ["gagné" if gagne else "perdu", " (%s)" % _gache if _gache != "" else ""])
		return
	var titres := Titres.donnes_par("sauron")
	if _interdits.is_empty():
		titres.append_array(Titres.donnes_par("sauron_sans_violet"))
	_noter("combat contre le Sorcier gagné : vaut %s ; pièces interdites vues : %s ; porte à la fin %s" % [titres, _interdits, _portes])
	victoire.emit(titres, _portes.duplicate())


func _noter(message: String) -> void:
	var debug := get_node("/root/Debug")
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	debug.noter("titres", "%s ; héros %s" % [message, debug.id_et_lieu(heros) if heros != null else "absent"])
