extends Node
## =============================================================================
## metier_sur_place.gd — La base des métiers qui se font sur place
## =============================================================================
## Ce que partagent equarrisseur.gd et forgeron.gd : se mettre au travail, rester en
## place, s'arrêter si on bouge ou si on est touché. Le travail va tout seul au bout
## (geste_travail.gd) ; un panneau le montre. Arrêté, il n'a rien coûté.
##
## Dans le groupe des métiers de bucheron.gd : un héros n'en fait qu'un à la fois.

const Bucheron := preload("res://scripts/bucheron.gd")
const Metiers := preload("res://scripts/metiers.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const FICHIERS_ANIMATIONS := ["res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Tools.glb"]
const BIBLIOTHEQUE := "metiers"
const RATE := Color(1.0, 0.5, 0.4)
const REUSSI := Color(0.93, 0.86, 0.7)
const DORE := Color(1.0, 0.85, 0.3)
## À quelle distance de son point de départ le héros compte comme parti (m).
const BOUGE := 0.15
## En commençant, il fait un pas vers son ouvrage : au plus ces mètres, en ces secondes.
const PAS := 1.2
const DUREE_DU_PAS := 0.3

var metier := ""
var reglages := {}
var geste: RefCounted  # null : pas au travail

var _joueur: CharacterBody3D
var _donnees: Node   # l'autoload Joueur
var _messages: Node  # butin_joueur.gd
var _ciblage: Node
var _lecteur: AnimationPlayer
var _panneau: Control
var _calque: CanvasLayer
var _outil: Node3D
var _depart := Vector3.ZERO
var _pv := 0
var _pas := Vector3.ZERO  # ce qu'il en reste à faire


func configurer(joueur: CharacterBody3D, _dialogue: Node, messages: Node) -> void:
	_joueur = joueur
	_messages = messages
	_donnees = get_node("/root/Joueur")
	_ciblage = joueur.get_node_or_null("Ciblage")
	reglages = Metiers.reglages(metier)
	add_to_group(Bucheron.GROUPE)


func au_travail() -> bool:
	return geste != null


## Demandé aux métiers par construction.gd : rien ne repousse ici.
func revient_dans(_zone: Rect2) -> bool:
	return false


## Demandé par butin_joueur.gd : ce clic est-il pour ce métier ?
func clic_pour_un_arbre(_point: Vector2) -> bool:
	return false


## Le geste s'arrête sans aller au bout ; [param pourquoi] va au journal. Les autres
## métiers et le rocher qui roule l'appellent sans rien dire.
func interrompre(pourquoi := "autre chose à faire") -> void:
	if not au_travail():
		return
	get_node("/root/Debug").noter("metier", _dire_l_arret(pourquoi))
	_ranger()


# La ligne du journal quand le geste est arrêté.
func _dire_l_arret(pourquoi: String) -> String:
	return "%s arrêté : %s" % [metier, pourquoi]


# [param vers] : ce que le héros regarde. [param outil] : un objet du catalogue, ou une
# fiche écrite dans metiers.json (modele, rotation_degres, taille).
func _se_mettre_au_travail(nouveau: RefCounted, panneau: Control, vers: Vector3, outil: Variant) -> void:
	for autre in get_tree().get_nodes_in_group(Bucheron.GROUPE):
		if autre._joueur == _joueur:
			autre.interrompre()
	geste = nouveau
	_depart = _joueur.global_position
	_pv = _donnees.personnage.obtenir_pv()
	var chevalier := _joueur.get_node("Knight") as Node3D
	var ecart := vers - _joueur.global_position
	ecart.y = 0.0
	_pas = ecart.normalized() * clampf(ecart.length() - float(reglages["distance_m"]), 0.0, PAS)
	if ecart.length() > 0.1:
		chevalier.rotation.y = atan2(ecart.x, ecart.z)
		# Le cap aussi, sinon player.gd l'y ramène pendant le geste.
		_joueur.cap = chevalier.rotation.y - _joueur.decalage_orientation
	_prendre_en_main(chevalier, outil)
	_calque = CanvasLayer.new()
	_calque.layer = 2
	add_child(_calque)
	_panneau = panneau
	_calque.add_child(panneau)


func _ranger() -> void:
	geste = null
	if _calque != null:
		_calque.queue_free()
		_calque = null
		_panneau = null
	_montrer_equipement(true)
	if _outil != null:
		_outil.queue_free()
		_outil = null
	if _lecteur != null and String(_lecteur.current_animation).begins_with(BIBLIOTHEQUE + "/"):
		_lecteur.stop()
	_joueur.reprendre_animation()


# Un mur ou le corps l'arrêtent. Ce pas-là n'interrompt pas le geste.
func _faire_un_pas(delta: float) -> void:
	if _pas.length() < 0.01:
		return
	var avant := _joueur.global_position
	var bout := _pas.limit_length(PAS / DUREE_DU_PAS * delta)
	_pas -= bout
	_joueur.move_and_collide(bout)
	_depart += _joueur.global_position - avant


# Bouger, sauter, être touché, mourir ou lancer une capacité.
func _derange() -> String:
	var ecart := _joueur.global_position - _depart
	if not _donnees.personnage.est_vivant():
		return "mort"
	if Vector2(ecart.x, ecart.z).length() > BOUGE or _joueur.velocity.y > 1.0:
		return "a bougé"
	if _donnees.personnage.obtenir_pv() < _pv:
		return "touché"
	_pv = _donnees.personnage.obtenir_pv()
	if _lecteur != null and String(_lecteur.current_animation).begins_with("combat/"):
		return "a combattu"
	return ""


# --- Le héros --------------------------------------------------------------------

# [param vitesse] à 0 : il tient la première pose du clip, celle de « debut_s ».
func _animer(vitesse := 1.0, fondu := 0.15) -> void:
	var clip := "%s/%s" % [BIBLIOTHEQUE, reglages["animation"]]
	if _lecteur == null or not _lecteur.has_animation(clip):
		return
	_lecteur.play(clip, fondu, vitesse)
	_lecteur.seek(float(reglages.get("debut_s", 0.0)))


func _prendre_en_main(chevalier: Node3D, outil: Variant) -> void:
	if _lecteur == null:
		_lecteur = _joueur.get_node_or_null("AnimationPlayer")
	if _lecteur != null and not _lecteur.has_animation_library(BIBLIOTHEQUE):
		_charger_les_gestes(chevalier)
	_montrer_equipement(false)
	var fiche: Dictionary = outil if outil is Dictionary else Catalogue.obtenir_objet(outil)
	var squelettes := chevalier.find_children("*", "Skeleton3D", true, false)
	if str(fiche.get("modele", "")) == "" or squelettes.is_empty():
		return
	_outil = BoneAttachment3D.new()
	_outil.name = "OutilDeMetier"
	_outil.bone_name = "handslot.r"
	squelettes[0].add_child(_outil)
	var modele := ArmeEnMain.modele(fiche)
	modele.scale *= float(fiche.get("taille", 1.0))
	_outil.add_child(modele)


# Le clip de chaque métier : celui de son fichier « gestes » (un mouvement humain, déjà écrit
# pour ce squelette), sinon celui des outils de KayKit.
func _charger_les_gestes(chevalier: Node3D) -> void:
	var a_nous := {}
	var de_kaykit: Array = []
	for nom: String in Metiers.NOMS:
		var fiche := Metiers.reglages(nom)
		if fiche.has("gestes"):
			a_nous[fiche["animation"]] = load(fiche["gestes"])
		else:
			de_kaykit.append(fiche["animation"])
	if not AnimationsKayKit.charger(_lecteur, chevalier, BIBLIOTHEQUE, de_kaykit, [], FICHIERS_ANIMATIONS):
		return
	var squelette: Node = chevalier.find_children("*", "Skeleton3D", true, false)[0]
	var chemin := str(_lecteur.get_node(_lecteur.root_node).get_path_to(squelette))
	for clip: String in a_nous:
		var anim := (a_nous[clip] as AnimationLibrary).get_animation(clip).duplicate(true) as Animation
		for piste in anim.get_track_count():
			anim.track_set_path(piste, NodePath(chemin + ":" + anim.track_get_path(piste).get_concatenated_subnames()))
		_lecteur.get_animation_library(BIBLIOTHEQUE).add_animation(clip, anim)


func _montrer_equipement(montre: bool) -> void:
	for nom: String in Bucheron.RANGES:
		var piece := _joueur.get_node("Knight").find_child(nom, true, false) as Node3D
		if piece != null:
			piece.visible = montre


func _son(evenement: String, ou: Vector3) -> void:
	get_node("/root/Sons").jouer(evenement, ou)


func _annoncer_le_rang(fiche: Dictionary) -> void:
	if not fiche.is_empty():
		_messages.message("%s : %s. %s" % [Metiers.NOMS[metier], fiche["nom"], fiche["dit"]], DORE)
