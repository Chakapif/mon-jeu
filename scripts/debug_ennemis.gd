extends Node
## =============================================================================
## debug_ennemis.gd — Qui apparaît, qui meurt (fichier de partie)
## =============================================================================
## Module de debug.gd (--debug). Une ligne quand un ennemi apparaît, une quand il
## meurt, avec le même identifiant que toutes les autres lignes (Debug.id_de) :
##   [ennemi] apparu : squelette_hache#37, vie 60, arme Skeleton_Axe, en (…), vague 3
##   [ennemi] mort : squelette_hache#37 en (…), par boule_de_feu
## Un corps réaliste, ses armes sculptées avec lui, ajoute son modèle après l'arme : « corps squelette-hache ».
## Rien à chaque image : seulement les signaux de l'arbre et des points de vie.
##
## D'où il vient : la meta "origine", posée par qui le crée avant add_child
## (vagues.gd, gardiens_iles.gd...). Sans elle, c'est un poste de la carte.

const Coulisses := preload("res://scripts/coulisses.gd")

var _en_sursis := {}  # identifiant d'instance -> le coup qui l'a fait tomber

@onready var _debug: Node = get_node("/root/Debug")


func _ready() -> void:
	get_tree().node_added.connect(_sur_noeud_ajoute)
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		_suivre(ennemi)


func _sur_noeud_ajoute(noeud: Node) -> void:
	if noeud is CharacterBody3D and not noeud.is_node_ready():
		noeud.ready.connect(_suivre.bind(noeud), CONNECT_ONE_SHOT)


func _suivre(noeud: Node) -> void:
	if not noeud.is_in_group("ennemis"):
		return
	if _debug.module("combat") != null:
		_debug.module("combat").suivre(noeud)
	if _debug.module("sorts") != null:
		_debug.module("sorts").suivre(noeud)
	if _debug.module("boss") != null:
		_debug.module("boss").suivre(noeud)
	noeud.personnage.pv_change.connect(_sur_pv.bind(noeud))
	# Qui le crée règle souvent sa place et sa vie juste après.
	await get_tree().process_frame
	if is_instance_valid(noeud) and noeud.is_inside_tree() and not Coulisses.y_est(noeud):
		_apparaitre(noeud)


## Voir Debug.noter_entree().
func entrer(acteur: Node, origine: String) -> void:
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi == acteur or acteur.is_ancestor_of(ennemi):
			_apparaitre(ennemi, origine)


func _apparaitre(ennemi: Node3D, origine := "") -> void:
	# Sorti de la bulle puis revenu (bulle_ennemis.gd), c'est toujours le même.
	var historique: Node = _debug.module("historique")
	if ennemi.has_meta("apparu"):
		if historique != null:
			historique.revenir(ennemi)
		return
	ennemi.set_meta("apparu", true)
	if origine == "":
		origine = ennemi.get_meta("origine", "poste %s" % ennemi.name)
	_debug.noter("ennemi", "apparu : %s, vie %d, arme %s%s, en %s, %s" % [_debug.id_de(ennemi),
		ennemi.personnage.obtenir_pv(), _arme(ennemi), _corps(ennemi), _debug.lieu(ennemi.global_position), origine])
	if historique != null:
		historique.ouvrir(ennemi, origine, _arme(ennemi))


func _corps(ennemi: Node) -> String:
	if not ennemi.donnees.get("armes_dans_le_modele", false):
		return ""
	return ", corps " + str(ennemi.donnees["modele"]).get_file().get_basename()


func _arme(ennemi: Node) -> String:
	var portes := PackedStringArray()
	for objet: Dictionary in ennemi.donnees.get("equipement", []):
		portes.append(str(objet["modele"]).get_file().get_basename())
	return " + ".join(portes) if not portes.is_empty() else "aucune"


func _sur_pv(pv: int, _pv_max: int, ennemi: Node3D) -> void:
	if ennemi.has_meta("mort_notee"):
		return
	var coup: String = _debug.coup_en_cours()
	var historique: Node = _debug.module("historique")
	if historique != null:
		historique.changer_la_vie(ennemi, pv, coup)
	if pv > 0:
		return
	# Mort en sursis (ennemi.gd) : il peut être relevé, rien n'est joué.
	if ennemi.get("retenir_mort") == true:
		_en_sursis[ennemi.get_instance_id()] = coup
		return
	ennemi.set_meta("mort_notee", true)
	_apparaitre(ennemi)  # tué avant même d'avoir été noté
	var par: String = _en_sursis.get(ennemi.get_instance_id(), coup)
	_debug.noter("ennemi", "mort : %s, par %s" % [_debug.id_et_lieu(ennemi), par])
	if historique != null:
		historique.mourir(ennemi, par)
