extends Node
## =============================================================================
## etourdissement.gd — Le joueur étourdi : ni déplacement, ni dash, ni sort
## =============================================================================
## Un état réutilisable (boss, futur sort...) :
##     const Etourdissement := preload("res://scripts/etourdissement.gd")
##     Etourdissement.appliquer(joueur, 3.0)
##     Etourdissement.est_etourdi(joueur)
## Lu par player.gd (déplacement, saut) et combat_joueur.gd (sorts, dash).
## Des étoiles tournent au-dessus de la tête et le temps restant s'affiche.

const NOM := "Etourdissement"
const HAUTEUR_ETOILES := 2.4

var restant := 0.0

var _etoiles: Node3D
var _texte: Label
var _calque: CanvasLayer


static func appliquer(joueur: Node, duree: float) -> void:
	var combat := joueur.get_node_or_null("CombatJoueur")
	if duree <= 0.0 or (combat != null and (not combat.est_vivant() or combat.bouclier_leve())):
		return
	var etat := joueur.get_node_or_null(NOM)
	if etat == null:
		etat = (load("res://scripts/etourdissement.gd") as GDScript).new()
		etat.name = NOM
		joueur.add_child(etat)
	etat.restant = maxf(etat.restant, duree)
	etat._afficher()
	if combat != null:
		combat.interrompre()


static func est_etourdi(joueur: Node) -> bool:
	var etat := joueur.get_node_or_null(NOM)
	return etat != null and etat.restant > 0.0


func _ready() -> void:
	_etoiles = Node3D.new()
	_etoiles.position = Vector3(0.0, HAUTEUR_ETOILES, 0.0)
	for i in 3:
		var etoile := Label3D.new()
		etoile.text = "★"
		etoile.font_size = 64
		etoile.pixel_size = 0.005
		etoile.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etoile.modulate = Color(1.0, 0.9, 0.2)
		etoile.position = Vector3(0.45, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 3.0)
		_etoiles.add_child(etoile)
	add_child(_etoiles)
	_calque = CanvasLayer.new()
	_texte = Label.new()
	_texte.set_anchors_preset(Control.PRESET_CENTER)
	_texte.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_texte.offset_top = 90.0
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.add_theme_font_size_override("font_size", 28)
	_texte.add_theme_constant_override("outline_size", 8)
	_texte.add_theme_color_override("font_outline_color", Color.BLACK)
	_calque.add_child(_texte)
	add_child(_calque)
	_afficher()


func _physics_process(delta: float) -> void:
	if restant <= 0.0:
		return
	restant = maxf(restant - delta, 0.0)
	var combat := get_parent().get_node_or_null("CombatJoueur")
	if combat != null and not combat.est_vivant():
		restant = 0.0  # la mort lève l'étourdissement
	_etoiles.rotate_y(delta * 5.0)
	# Un Node simple ne transmet pas la position : on la recopie.
	_etoiles.global_position = (get_parent() as Node3D).global_position \
		+ Vector3(0.0, HAUTEUR_ETOILES, 0.0)
	_afficher()


func _afficher() -> void:
	if _texte == null:
		return
	_texte.text = "Étourdi : %.1f s" % restant
	_etoiles.visible = restant > 0.0
	_calque.visible = restant > 0.0
