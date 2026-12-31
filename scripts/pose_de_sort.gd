extends Node
## =============================================================================
## pose_de_sort.gd — Mettre un sort appris dans la case voulue de la barre
## =============================================================================
## Posé par panneau_talents.gd. Trois façons, fenêtre des talents ouverte :
##   - glisser le sort vers la case (case_talent.gd, emplacement_sort.gd) ;
##   - le survoler et presser la touche de la case, 1 à 6 : le sort s'y met, il ne part pas ;
##   - clic droit dessus, puis un clic sur la case : elles s'éclairent. Échap annule.
## Une case déjà prise : les deux sorts s'échangent, ou l'ancien quitte la barre. Il reste
## appris, et se reprend dans « Sans case » (panneau_talents.gd). Un clic droit sur une case
## de la barre la vide.
## Chaque sort posé et chaque glissement raté, avec sa raison, est écrit au journal :
##   [sorts] posé : pluie_fleches, case 6, à la place de foudre (touche)
##   [sorts] glissement raté : pluie_fleches, lâché hors de la barre

## Une phrase pour le joueur.
signal dit(texte: String)
## La barre a changé : à enregistrer.
signal change

const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const EMPLACEMENT := "pose"  # le motif du liseré, voir EmplacementSort.briller()
const PEUT_POSER := Color(0.55, 0.85, 1.0)
const CLIGNOTE_S := 0.9

## Le sort sous la souris, "" : aucun.
var survole := ""
## Le sort qui attend sa case après un clic droit, "" : aucun.
var choisi := ""

var _hud: CanvasLayer
var _panneau: Control
var _sorts: CarnetSorts


func _init(hud: CanvasLayer, panneau: Control, sorts: CarnetSorts) -> void:
	_hud = hud
	_panneau = panneau
	_sorts = sorts
	name = "PoseDeSort"


static func nom_de(id: String) -> String:
	return Catalogue.obtenir_capacite(id).get("nom", id)


## « 1 à 6 » : les touches des cases, celles que hud.gd écoute.
func touches() -> String:
	return "%s à %s" % [NomsDeTouches.de_la_case(0), NomsDeTouches.de_la_case(mini(_hud.emplacements_sorts.size(), 9) - 1)]


## Met [param id] dans la case [param case], à partir de 0. [param comment] : pour le journal.
func poser(case: int, id: String, comment: String) -> bool:
	var avant := _sorts.barre_a_lui()
	if case < 0 or case >= avant.size() or not _sorts.connait(id):
		_noter("refusé : %s, %s" % [id, "pas de case %d" % (case + 1) if _sorts.connait(id) else "sort pas appris"])
		return false
	if avant[case] == id:
		dit.emit("« %s » est déjà en case %d" % [nom_de(id), case + 1])
		return false
	if not _sorts.deplacer_dans_barre(case, id):
		return false
	var depuis := avant.find(id)
	var ancien: String = avant[case]
	var suite := ""
	if ancien != "" and depuis >= 0:
		suite = ". « %s » passe en case %d" % [nom_de(ancien), depuis + 1]
	elif ancien != "":
		suite = ". « %s » quitte la barre, il reste appris" % nom_de(ancien)
	dit.emit("« %s » est en case %d%s" % [nom_de(id), case + 1, suite])
	_noter("posé : %s, case %d%s%s (%s)" % [id, case + 1, ", à la place de " + ancien if ancien != "" else "",
		", vient de la case %d" % (depuis + 1) if depuis >= 0 else "", comment])
	change.emit()
	return true


## Vide la case [param case]. Le sort reste appris.
func vider(case: int) -> void:
	var id: String = _sorts.barre_a_lui()[case]
	if id == "" or _sorts.est_pretee():  # la case montrée serait celle d'une barre prêtée
		return
	_sorts.ecarter_de_la_barre(case)
	dit.emit("Case %d vidée. « %s » reste appris" % [case + 1, nom_de(id)])
	_noter("case %d vidée : %s" % [case + 1, id])
	change.emit()


## [param id] vient d'être appris : talents.gd l'a mis dans une case vide, s'il y en avait une.
func annoncer(id: String) -> void:
	var case := _sorts.barre_a_lui().find(id)
	if case >= 0:
		dit.emit("« %s » est en case %d" % [nom_de(id), case + 1])
		_noter("sort entré dans la case %d : %s (appris)" % [case + 1, id])
		_eclater(case)
		return
	dit.emit("« %s » est appris, mais ta barre est pleine : glisse-le, ou survole-le et appuie sur %s" % [nom_de(id), touches()])
	_noter("sans case : %s, barre pleine" % id)
	_clignoter()


## Clic droit sur un sort : les cases s'éclairent, la prochaine cliquée le reçoit.
func choisir(id: String) -> void:
	choisi = id
	_eclairer(true)
	dit.emit("« %s » : clique la case voulue. Échap annule" % nom_de(id))


func annuler() -> void:
	if choisi != "":
		_noter("choix annulé : " + choisi)
		choisi = ""
		_eclairer(false)
		dit.emit("")


## Un glissement qui n'a rien posé.
func rater(id: String, raison: String) -> void:
	_noter("glissement raté : %s, %s" % [id, raison])


## Avant hud.gd, qui lancerait le sort de la case.
func _input(evenement: InputEvent) -> void:
	# Fenêtre fermée : seulement pour un sort de la rangée au-dessus de la barre.
	if not _panneau.is_visible_in_tree() and survole == "" and choisi == "":
		return
	if evenement is InputEventKey and evenement.pressed and not evenement.echo:
		_sur_touche(evenement)
	elif evenement is InputEventMouseButton and evenement.pressed and choisi != "" \
			and evenement.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var id := choisi
		for case: Control in _hud.emplacements_sorts:
			if case.get_global_rect().has_point(evenement.position):
				annuler_sans_le_dire()
				poser(case.index_emplacement, id, "clic")
				get_viewport().set_input_as_handled()
				return
		annuler()  # à côté : le clic garde son effet


func _sur_touche(touche: InputEventKey) -> void:
	var saisie := get_viewport().gui_get_focus_owner()
	if saisie is LineEdit or saisie is TextEdit or touche.alt_pressed or touche.ctrl_pressed or touche.meta_pressed:
		return
	if choisi != "" and touche.is_action_pressed("pause"):
		annuler()
		get_viewport().set_input_as_handled()
		return
	var case: int = _hud.case_de(touche)
	var id := choisi if choisi != "" else survole
	if id == "" or case < 0 or case >= mini(_hud.emplacements_sorts.size(), 9):
		return
	annuler_sans_le_dire()
	poser(case, id, "touche")
	get_viewport().set_input_as_handled()


func annuler_sans_le_dire() -> void:
	choisi = ""
	_eclairer(false)


## La fenêtre se ferme : plus rien n'attend.
func oublier() -> void:
	annuler()
	survole = ""


func _eclairer(oui: bool) -> void:
	for case: EmplacementSort in _hud.emplacements_sorts:
		case.briller(oui, EMPLACEMENT, PEUT_POSER)


# La case où le sort vient d'entrer : un éclat doré, et le son d'un sort neuf.
func _eclater(case: int) -> void:
	if case >= _hud.emplacements_sorts.size():
		return
	var emplacement: EmplacementSort = _hud.emplacements_sorts[case]
	emplacement.briller(true, "appris", Color(1.0, 0.82, 0.35))
	var fondu := emplacement.create_tween()
	fondu.tween_property(emplacement, "self_modulate", Color(2.0, 1.7, 0.9), 0.25)
	fondu.tween_property(emplacement, "self_modulate", Color.WHITE, 0.9)
	fondu.tween_callback(emplacement.briller.bind(false, "appris")).set_delay(1.5)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("nouveau_sort")


# Une fois, doucement.
func _clignoter() -> void:
	for case: EmplacementSort in _hud.emplacements_sorts:
		var fondu := case.create_tween()
		fondu.tween_property(case, "self_modulate", Color(1.7, 1.5, 0.9), CLIGNOTE_S * 0.4)
		fondu.tween_property(case, "self_modulate", Color.WHITE, CLIGNOTE_S * 0.6)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("sorts", message)
