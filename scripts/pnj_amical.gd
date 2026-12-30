extends "res://scripts/pnj.gd"
## =========================================================================
## pnj_amical.gd — PNJ à qui l'on parle
## =========================================================================
## scenes/pnj_amical.tscn. Comme tout PNJ, il est décrit par son entrée de
## pnjs.json ("attitude": "amical") et la scène ne donne que "id_pnj". Ses
## quêtes sont celles de quetes.json dont il est le "donneur". Un nouveau PNJ
## ne demande donc que des données et une instance de la scène.
##
## Il reste sur place, sauf si son entrée a un bloc "rejoint" : il va alors au
## devant du joueur pour qu'on lui rende sa quête (accompagnement.gd). Il n'a pas
## de subir_degats() (invulnérable) et n'est pas dans le groupe "ennemis" (les
## attaques ne le visent pas). Le dialogue (dialogue.gd) et les cartes le trouvent
## par le groupe "pnj_amicaux".

const Accompagnement := preload("res://scripts/accompagnement.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const COURSE := "Running_A"
const ALLURE_COURSE := 5.0  # m/s où le clip est à sa cadence normale (player.gd)
const CADENCE_MAX := 2.0
const FONDU_GESTE := 0.3  # s
const NOUVEAUX_MODELES := "res://assets/habitants/"
## Au-delà, une maille « X » qui a sa version simple « X_loin » lui laisse la place.
const VERSION_SIMPLE := 15.0  # m, de la caméra
const MARQUES := {"a_donner": "!", "a_rendre": "?", "": ""}

## Vrai tant que sa fenêtre de dialogue est ouverte (dialogue.gd). Il parle alors avec
## les mains, si son modèle a ce geste ("parler" dans ses animations).
var en_dialogue := false:
	set(oui):
		en_dialogue = oui
		_parler(oui)
## Vrai pendant un combat à côté de lui : un clic sur lui prend d'abord l'ennemi qui
## serait juste derrière (accompagnement.gd, dialogue.gd).
var laisse_viser_derriere := false

@onready var marque: Label3D = $Marque


func _ready() -> void:
	add_to_group("pnj_amicaux")
	super()
	if donnees["attitude"] != "amical":
		push_warning("pnj_amical.gd : '%s' n'est pas amical dans le catalogue" % id_pnj)
	_quetes().change.connect(_actualiser_marque)
	_actualiser_marque()
	_simplifier_au_loin()
	_allumer(donnees.get("lueur", {}))
	_teindre(donnees.get("teintes", {}), donnees.get("sans", []))
	if Catalogue.systeme_actif("habitants_realistes") and chemin_modele.begins_with(NOUVEAUX_MODELES):
		get_node("/root/Debug").noter("habitant", "%s sous son nouveau modèle, %s" % [donnees["nom"], chemin_modele.get_file()])
	if _geste_parler() != "" and modele_racine.get_child_count() > 0:
		_prendre_du_modele(modele_racine.get_child(0), _geste_parler(), "paroles")
	if not donnees["rejoint"].is_empty():
		if modele_racine.get_child_count() > 0:
			_apprendre_a_courir(modele_racine.get_child(0))
		add_child(Accompagnement.new(self))


func _clips_en_plus() -> Array:
	return donnees["gestes"].values()


## Joue un de ses gestes (« gestes » de pnjs.json) puis revient au repos. Rien s'il ne l'a pas.
func faire(geste: String) -> void:
	var clip: String = bibliotheque_animations + "/" + donnees["gestes"].get(geste, "")
	if lecteur.has_animation(clip):
		lecteur.play(clip, FONDU_GESTE)
		lecteur.queue(bibliotheque_animations + "/" + anim_repos)


## "a_donner", "a_rendre" ou "" : ce que ce PNJ attend du joueur.
func etat_quete() -> String:
	# L'histoire d'abord (ecran_histoire.gd) : « ! » s'il commence une quête, « ? » si l'étape l'attend.
	var ecran := get_tree().root.get_node_or_null("Histoire/EcranHistoire") if is_inside_tree() else null
	if ecran != null:
		var sien: String = ecran.signe_de_quete(id_pnj)
		if sien != "":
			return sien
	var id_quete: String = _quetes().quete_du_donneur(id_pnj)
	if id_quete == "":
		return ""
	var situation: String = _quetes().situation(id_quete)
	return situation if situation in ["a_donner", "a_rendre"] else ""


## Les cartes lui donnent son propre repère.
func est_marchand() -> bool:
	return donnees.get("marchand", false)


## Chemin de son icône sur les cartes, "" : le repère ordinaire.
func icone_carte() -> String:
	return donnees.get("icone_carte", "")


func tourner_vers(position_visee: Vector3) -> void:
	var direction := position_visee - global_position
	modele_racine.global_rotation.y = atan2(direction.x, direction.z) + decalage_orientation


func _simplifier_au_loin() -> void:
	for simple: MeshInstance3D in modele_racine.find_children("*_loin", "MeshInstance3D", true, false):
		var pleine := simple.get_parent().get_node_or_null(simple.name.trim_suffix("_loin")) as MeshInstance3D
		if pleine != null:
			simple.visibility_range_begin = VERSION_SIMPLE
			pleine.visibility_range_end = VERSION_SIMPLE


# Le corps d'un autre habitant, sous d'autres couleurs : [param teintes], nom d'une matière ->
# couleur qui l'assombrit ; [param sans], les pièces qu'il ne porte pas (de près comme de loin).
func _teindre(teintes: Dictionary, sans: Array) -> void:
	if teintes.is_empty() and sans.is_empty():
		return
	var faites := {}
	for maille: MeshInstance3D in modele_racine.find_children("*", "MeshInstance3D", true, false):
		if sans.any(func(piece: String) -> bool: return String(maille.name).begins_with(piece)):
			maille.visible = false
			continue
		for rang in maille.mesh.get_surface_count() if maille.mesh != null else 0:
			var matiere := maille.get_active_material(rang) as BaseMaterial3D
			if matiere == null or not teintes.has(matiere.resource_name):
				continue
			if not faites.has(matiere):
				var teinte := matiere.duplicate() as BaseMaterial3D
				teinte.albedo_color *= Color(teintes[matiere.resource_name])
				faites[matiere] = teinte
			maille.set_surface_override_material(rang, faites[matiere])
	get_node("/root/Debug").noter("habitant", "%s : %d matière(s) teinte(s), sans %s" % [donnees["nom"], faites.size(), sans])


# La lampe qu'il porte éclaire un peu son visage. Sans ombre, et éteinte au loin : elle ne coûte presque rien.
func _allumer(lueur: Dictionary) -> void:
	if lueur.is_empty():
		return
	var lampe := OmniLight3D.new()
	lampe.name = "Lueur"
	lampe.position = Vector3(lueur["place"][0], lueur["place"][1], lueur["place"][2])
	lampe.light_color = Color(lueur["couleur"])
	lampe.light_energy = lueur["energie"]
	lampe.omni_range = lueur["portee_m"]
	lampe.distance_fade_enabled = true
	lampe.distance_fade_begin = VERSION_SIMPLE
	lampe.distance_fade_length = 5.0
	modele_racine.add_child(lampe)


# Un modèle qui a sa propre course la garde, sinon il prend celle de KayKit.
func _apprendre_a_courir(modele: Node) -> void:
	if not _prendre_du_modele(modele, COURSE, "course"):
		AnimationsKayKit.charger(lecteur, modele, "course", [COURSE], [COURSE],
			AnimationsKayKit.FICHIERS_ANIMATIONS, false)


# Copie en boucle un clip que le modèle apporte. Faux s'il ne l'a pas.
func _prendre_du_modele(modele: Node, clip: String, nom_bibliotheque: String) -> bool:
	for sien: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		if sien.has_animation(clip):
			var geste := sien.get_animation(clip).duplicate() as Animation
			geste.loop_mode = Animation.LOOP_LINEAR
			var bibliotheque := AnimationLibrary.new()
			bibliotheque.add_animation(clip, geste)
			lecteur.add_animation_library(nom_bibliotheque, bibliotheque)
			return true
	return false


func _geste_parler() -> String:
	return donnees.get("animations", {}).get("parler", "")


func _parler(oui: bool) -> void:
	var geste := "paroles/" + _geste_parler()
	if lecteur != null and lecteur.has_animation(geste):
		lecteur.play(geste if oui else bibliotheque_animations + "/" + anim_repos, FONDU_GESTE)


## Passe de la course au repos, et retour (accompagnement.gd).
func courir(oui: bool, vitesse := 0.0) -> void:
	var clip := "course/" + COURSE if oui else bibliotheque_animations + "/" + anim_repos
	if lecteur.has_animation(clip) and lecteur.current_animation != clip:
		lecteur.play(clip, 0.2, minf(vitesse / ALLURE_COURSE, CADENCE_MAX) if oui else 1.0)


func _actualiser_marque() -> void:
	if not is_inside_tree():
		return  # la carte se ferme
	var voulue: String = MARQUES[etat_quete()]
	if voulue == marque.text and marque.has_node(Signes.NOM):
		return
	marque.text = voulue
	if voulue != "":
		Signes.habiller(marque, "quete_a_donner" if voulue == "!" else "quete_a_rendre")
	elif marque.has_node(Signes.NOM):
		marque.get_node(Signes.NOM).queue_free()


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _quetes() -> GestionnaireQuetes:
	return get_node("/root/Joueur").quetes
