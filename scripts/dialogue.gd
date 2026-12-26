extends CanvasLayer
## =============================================================================
## dialogue.gd — Parler à un PNJ amical : message de touche, panneau, quêtes
## =============================================================================
## Scène scenes/dialogue.tscn, instanciée dans main.tscn. Cherche les nœuds du
## groupe "pnj_amicaux" près du joueur. Ce qu'on attend d'un tel nœud :
##   id_pnj : String            identifiant dans pnjs.json
##   tourner_vers(Vector3)      se tourner vers le joueur
## Les textes viennent des données (quetes.json, pnjs.json). Aucune branche :
## une réplique, et au plus deux boutons.
##
## Touche "interagir" : ouvre et ferme. "pause" (Échap) : ferme. Le panneau
## arrête la souris, un clic dedans n'attaque donc pas. Les boutons ne prennent
## pas le focus clavier, sinon la barre d'espace (saut) les presserait.

const PORTEE := 3.0  # m, à l'horizontale

@onready var invite: Label = $Invite
@onready var panneau: PanelContainer = $Panneau
@onready var nom: Label = $Panneau/Marge/Contenu/Nom
@onready var texte: Label = $Panneau/Marge/Contenu/Texte
@onready var bouton_accepter: Button = $Panneau/Marge/Contenu/Boutons/Accepter
@onready var bouton_refuser: Button = $Panneau/Marge/Contenu/Boutons/Refuser
@onready var bouton_rendre: Button = $Panneau/Marge/Contenu/Boutons/Rendre
@onready var bouton_fermer: Button = $Panneau/Marge/Contenu/Boutons/Fermer

var _interlocuteur: Node3D  # PNJ du panneau ouvert, sinon null
var _quete := ""


func _ready() -> void:
	panneau.visible = false
	invite.visible = false
	bouton_accepter.pressed.connect(_sur_accepter)
	bouton_refuser.pressed.connect(fermer)
	bouton_rendre.pressed.connect(_sur_rendre)
	bouton_fermer.pressed.connect(fermer)


func est_ouvert() -> bool:
	return panneau.visible


func fermer() -> void:
	panneau.visible = false
	_interlocuteur = null


func _process(_delta: float) -> void:
	# Le joueur peut marcher pendant le dialogue : trop loin, il se ferme.
	if est_ouvert() and not _a_portee(_interlocuteur):
		fermer()
	var proche := _pnj_proche()
	invite.visible = proche != null and not est_ouvert()
	if invite.visible:
		invite.text = "%s : parler à %s" % [_nom_touche(), _donnees(proche).get("nom", "?")]


func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("interagir") and not evenement.is_echo():
		if est_ouvert():
			fermer()
		else:
			var proche := _pnj_proche()
			if proche == null:
				return
			_ouvrir(proche)
		get_viewport().set_input_as_handled()
	elif evenement.is_action_pressed("pause") and est_ouvert():
		fermer()
		get_viewport().set_input_as_handled()


func _ouvrir(pnj: Node3D) -> void:
	_interlocuteur = pnj
	var joueur := _joueur()
	if joueur != null:
		pnj.tourner_vers(joueur.global_position)
	_afficher()
	panneau.visible = true


func _afficher() -> void:
	var donnees := _donnees(_interlocuteur)
	var quetes: GestionnaireQuetes = _donnees_joueur().quetes
	nom.text = donnees.get("nom", "?")
	_quete = quetes.quete_du_donneur(_interlocuteur.id_pnj)
	var situation := ""
	if _quete == "":
		texte.text = Catalogue.obtenir_dialogue(donnees.get("dialogue_id", "")).get("texte", "…")
	else:
		situation = quetes.situation(_quete)
		var cle := "proposition" if situation == "a_donner" else situation
		texte.text = Catalogue.obtenir_quete(_quete)["textes"][cle]
	bouton_accepter.visible = situation == "a_donner"
	bouton_refuser.visible = situation == "a_donner"
	bouton_rendre.visible = situation == "a_rendre"
	bouton_fermer.visible = situation != "a_donner"


func _sur_accepter() -> void:
	_donnees_joueur().quetes.accepter(_quete)
	_afficher()  # l'objectif est peut-être déjà atteint : on peut rendre aussitôt


func _sur_rendre() -> void:
	_donnees_joueur().quetes.rendre(_quete, _donnees_joueur().personnage)
	_afficher()


func _pnj_proche() -> Node3D:
	var meilleur: Node3D = null
	for pnj in get_tree().get_nodes_in_group("pnj_amicaux"):
		if _a_portee(pnj) and (meilleur == null or _distance(pnj) < _distance(meilleur)):
			meilleur = pnj
	return meilleur


func _a_portee(pnj: Node3D) -> bool:
	return is_instance_valid(pnj) and _distance(pnj) <= PORTEE


func _distance(pnj: Node3D) -> float:
	var joueur := _joueur()
	if joueur == null:
		return INF
	var vers := pnj.global_position - joueur.global_position
	return Vector2(vers.x, vers.z).length()


func _joueur() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _donnees_joueur() -> Node:
	return get_node("/root/Joueur")


func _donnees(pnj: Node3D) -> Dictionary:
	return Catalogue.obtenir_pnj(pnj.id_pnj)


# La lettre réellement imprimée sur le clavier pour la touche physique.
func _nom_touche() -> String:
	for evenement in InputMap.action_get_events("interagir"):
		if evenement is InputEventKey:
			var code: int = evenement.physical_keycode
			var lettre := DisplayServer.keyboard_get_keycode_from_physical(code)
			return OS.get_keycode_string(lettre if lettre != KEY_NONE else code)
	return "?"
