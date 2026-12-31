extends StaticBody3D
## =============================================================================
## coffre_de_camp.gd — Le coffre d'un camp : fermé tant que le chef est debout
## =============================================================================
## Créé par points_tenus.gd. Une fois le camp pris, un clic droit (ou F) montre sa
## pièce fixe, sans hasard : celle de la source « coffre:<id du camp> » (butin.json,
## « sans_hasard »), au niveau du héros, en une version par style d'arme ; il en garde
## une. Une fois par héros (gains_fixes.gd) : vidé, il reste vide, même repris et
## reconquis ; un nouveau héros, après une mort, la retrouve.

signal vide

const Calques := preload("res://scripts/calques.gd")
const Butin := preload("res://scripts/butin.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const FenetreChoix := preload("res://scripts/fenetre_choix_coffre.gd")
const MODELE := preload("res://assets/objets/coffre_fer.glb")
const COUVERCLE_OUVERT := -105.0
const DUREE_COUVERCLE := 0.4
const FERME := "Fermé : bats d'abord le chef du camp"

enum Etat { GARDE, OUVRABLE, VIDE }

var etat := Etat.GARDE:
	set(nouveau):
		etat = nouveau
		_objets.clear()
		if _couvercle != null:
			_montrer_l_etat()
var nom := "coffre du camp"
## Sa ligne dans butin.json, « sans_hasard » : « coffre:camp_ouest ».
var source := ""
var fenetre: FenetreChoix

var _objets: Array[String] = []
var _couvercle: Node3D
var _invite: Label3D
var _f_a_servi := false


func _ready() -> void:
	collision_layer = Calques.DECOR
	collision_mask = 0
	add_to_group(ToucheFouiller.GROUPE)
	var modele: Node3D = MODELE.instantiate()
	add_child(modele)
	_couvercle = modele.find_child("couvercle", true, false)
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(1.5, 0.9, 0.95)
	forme.position.y = 0.45
	add_child(forme)
	_invite = Label3D.new()
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.pixel_size = 0.001
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.position.y = 1.7
	_invite.visible = false
	add_child(_invite)
	fenetre = FenetreChoix.new()
	fenetre.titre = "Le " + nom
	fenetre.pris.connect(_donner)
	add_child(fenetre)
	_montrer_l_etat()


func _process(_delta: float) -> void:
	var proche := a_portee()
	_invite.visible = proche and not fenetre.est_ouverte()
	if not proche:
		fenetre.fermer()


func _shortcut_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		return
	_f_a_servi = fenetre.est_ouverte() or a_portee()
	if fenetre.est_ouverte():
		fenetre.fermer()
	elif a_portee():
		clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


## Même portée que les coffres de butin. Faux pour un joueur mort, et une fois vidé.
func a_portee() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	return etat != Etat.VIDE and joueur != null and get_node("/root/Joueur").personnage.est_vivant() \
		and joueur.global_position.distance_to(global_position) \
			<= float(Catalogue.reglages_butin()["portee_fouille"])


func clic_droit() -> bool:
	if etat == Etat.VIDE:
		return false
	if etat == Etat.GARDE:
		_message(FERME, Color(1.0, 0.7, 0.4))
		get_node("/root/Debug").noter("camp", "%s fermé en %s : le chef est debout" % [nom, _ici()])
		return true
	var propose := objets()
	if propose.is_empty():  # rien dans les réglages, ou déjà gagné par ce héros
		get_node("/root/Debug").noter("camp", "%s ouvert en %s : vide pour ce héros (%s)" % [nom, _ici(), source])
		etat = Etat.VIDE
		vide.emit()
		return true
	get_node("/root/Debug").noter("camp", "%s ouvert en %s : %s propose %s" % [nom, _ici(), source, ", ".join(propose)])
	fenetre.ouvrir(propose)
	return true


## Ce qu'il propose : sa pièce fixe, en une version par style d'arme ; [] une fois gagnée.
func objets() -> Array[String]:
	if _objets.is_empty():
		_objets = GainsFixes.choix_en_versions(get_node("/root/Joueur"), source, nom)
	return _objets


## Le camp est pris : il s'ouvre s'il reste sa pièce pour ce héros, sinon il est vide.
func rendre_ouvrable() -> void:
	etat = Etat.VIDE if GainsFixes.contenu(get_node("/root/Joueur"), source).is_empty() else Etat.OUVRABLE


func _ici() -> String:
	return "(%.0f, %.0f)" % [global_position.x, global_position.z]


func _donner(cle: String) -> void:
	get_node("/root/Joueur").inventaire.ajouter(cle)
	GainsFixes.noter(get_node("/root/Joueur"), source)
	get_node("/root/Debug").noter_objet("reçu", cle, 1, nom)
	JournalObjets.noter({cle: 1}, nom)
	_message("+ " + Butin.nom(cle), Color(Catalogue.obtenir_rarete(Butin.objet_possede(cle)["rarete"])["couleur"]))
	etat = Etat.VIDE
	vide.emit()


func _message(texte: String, couleur: Color) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, couleur)


func _montrer_l_etat() -> void:
	_invite.text = FERME if etat == Etat.GARDE else ToucheFouiller.invite("ouvrir le " + nom)
	if etat != Etat.OUVRABLE:
		fenetre.fermer()
	create_tween().tween_property(_couvercle, "rotation_degrees:x",
		COUVERCLE_OUVERT if etat == Etat.VIDE else 0.0, DUREE_COUVERCLE)
