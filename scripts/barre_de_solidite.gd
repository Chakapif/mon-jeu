extends CanvasLayer
## =============================================================================
## barre_de_solidite.gd — La vie d'une porte ou d'un mur, au survol ou quand on le frappe
## =============================================================================
##     BarreDeSolidite.installer(get_tree())
## Le pointeur sur une porte, une herse, un mur, une tour ou un reste de mur qui se casse : une petite barre
## avec ce qu'il lui reste, sa solidité, son état (intacte, abîmée, éventrée) et le texte de
## ce qu'on peut y faire (« Clic droit : ouvrir la porte », « réparer : 6 bûches »). Elle
## reste à l'écran, au-dessus de la pièce, quand un ennemi la frappe et que le héros est
## assez près. Réglages : chateau_cassable.json, « solidite ».
##
## Une pièce se montre si elle a solidite(point) -> {"nom", "vie", "max", "solidite", "etat",
## "texte"} : la vie se lit dans la pièce, jamais recopiée. frappee_il_y_a() -> float : les
## secondes depuis le dernier coup reçu (INF sans coup). Groupe : GROUPE.

const Calques := preload("res://scripts/calques.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")
const SourisSurLeJeu := preload("res://scripts/souris_sur_le_jeu.gd")
const DONNEES := "res://scripts/bdd/data/chateau_cassable.json"
const GROUPE := &"solidites"
const NOM := "BarreDeSolidite"
const PORTEE_DU_POINTEUR := 120.0  # m
const LARGEUR := 190.0
const PLEINE := Color(0.72, 0.68, 0.60)
const BASSE := Color(0.70, 0.18, 0.10)

var reglages: Dictionary

var _cadre := PanelContainer.new()
var _titre := Label.new()
var _barre := ProgressBar.new()
var _remplie := StyleBoxFlat.new()
var _details := Label.new()
var _texte := Label.new()
var _montree := ""  # la dernière écrite au journal : on n'écrit que ce qui change


## Une seule par arbre : la pose si elle manque, la rend sinon.
static func installer(arbre: SceneTree) -> CanvasLayer:
	var deja := arbre.get_first_node_in_group(NOM)
	if deja != null:
		return deja
	var barre: CanvasLayer = (load("res://scripts/barre_de_solidite.gd") as GDScript).new()
	(arbre.current_scene if arbre.current_scene != null else arbre.root).add_child(barre)
	return barre


func _init() -> void:
	name = NOM
	layer = 0  # sous l'interface : une fenêtre ouverte passe devant
	add_to_group(NOM)


func _ready() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))["solidite"]
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.visible = false
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.05, 0.05, 0.06, 0.78)
	fond.set_content_margin_all(6)
	fond.set_corner_radius_all(3)
	_cadre.add_theme_stylebox_override("panel", fond)
	add_child(_cadre)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 2)
	_cadre.add_child(colonne)
	for ligne: Label in [_titre, _details, _texte]:
		ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ligne.add_theme_font_size_override("font_size", 14 if ligne == _titre else 12)
		ligne.add_theme_color_override("font_outline_color", Color.BLACK)
		ligne.add_theme_constant_override("outline_size", 3)
	colonne.add_child(_titre)
	_barre.custom_minimum_size = Vector2(LARGEUR, 12.0)
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barre.show_percentage = false
	_barre.add_theme_stylebox_override("fill", _remplie)
	var vide := StyleBoxFlat.new()
	vide.bg_color = Color(0.15, 0.13, 0.12, 0.9)
	_barre.add_theme_stylebox_override("background", vide)
	colonne.add_child(_barre)
	colonne.add_child(_details)
	colonne.add_child(_texte)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_cacher()
		return
	var souris := get_viewport().get_mouse_position()
	# Le pointeur sur une fenêtre ou un bouton : ce qui est derrière ne se montre pas (souris_sur_le_jeu.gd).
	var survol := sous(souris) if SourisSurLeJeu.oui(self) else {}
	if not survol.is_empty():
		_montrer(survol, souris + Vector2(18, 18), "survol")
		return
	var frappee := _frappee_pres_du_heros()
	if frappee.is_empty() or camera.is_position_behind(frappee["au_dessus"]):
		_cacher()
		return
	_montrer(frappee, camera.unproject_position(frappee["au_dessus"]) - Vector2(LARGEUR / 2.0, 0.0), "frappée")


## Ce que montre la pièce sous ce point de l'écran : sa solidite(), et "piece", "point" ; {} si
## le pointeur n'est sur rien qui se casse.
func sous(point: Vector2) -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {}
	var depart := camera.project_ray_origin(point)
	var rayon := PhysicsRayQueryParameters3D.create(depart, depart + camera.project_ray_normal(point) * PORTEE_DU_POINTEUR,
		Calques.OBSTACLES | Calques.CLIC_PNJ)
	rayon.collide_with_areas = true
	for joueur: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		rayon.exclude += [joueur.get_rid()]
	var touche := camera.get_world_3d().direct_space_state.intersect_ray(rayon)
	var noeud: Node = touche.get("collider")
	var place: Node = null  # une place à réparer sous le pointeur : son texte passe avant
	for i in 5:
		if noeud == null:
			return {}
		if place == null and noeud.has_method("texte") and noeud.has_method("clic_droit"):
			place = noeud
		var piece: Node = noeud if noeud.has_method("solidite") else MurCassable.de(noeud)
		if piece != null and piece.has_method("solidite"):
			var fiche: Dictionary = piece.solidite(touche["position"])
			if fiche.is_empty():  # un trou, ou ce qui ne se casse pas
				return {}
			if place != null and place.texte() != "":
				fiche["texte"] = place.texte()
			fiche["piece"] = piece
			fiche["point"] = touche["position"]
			return fiche
		noeud = noeud.get_parent()
	return {}


# La pièce la plus proche du héros qu'un ennemi frappe en ce moment, à portée.
func _frappee_pres_du_heros() -> Dictionary:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return {}
	var plus_pres := {}
	var loin := float(reglages["visible_frappee_m"])
	for piece: Node3D in get_tree().get_nodes_in_group(GROUPE):
		if piece.frappee_il_y_a() > float(reglages["apres_coup_s"]):
			continue
		var milieu: Vector3 = piece.milieu_de_la_vie()
		var distance := heros.global_position.distance_to(milieu)
		var fiche: Dictionary = piece.solidite(milieu)
		if distance <= loin and not fiche.is_empty():
			loin = distance
			plus_pres = fiche
			plus_pres["piece"] = piece
			plus_pres["au_dessus"] = milieu + Vector3.UP * float(reglages["au_dessus_m"])
	return plus_pres


func _montrer(fiche: Dictionary, ou: Vector2, pourquoi: String) -> void:
	var vie := int(fiche["vie"])
	var maximum := maxi(int(fiche["max"]), 1)
	_titre.text = "%s — %s" % [fiche["nom"], fiche["etat"]]
	_barre.max_value = maximum
	_barre.value = vie
	_remplie.bg_color = BASSE.lerp(PLEINE, float(vie) / maximum)
	_details.text = "%d / %d · %s" % [vie, maximum, fiche["solidite"]]
	_texte.text = fiche.get("texte", "")
	_texte.visible = _texte.text != ""
	_cadre.reset_size()
	var ecran := get_viewport().get_visible_rect().size
	_cadre.position = ou.clamp(Vector2.ZERO, ecran - _cadre.size)
	_cadre.visible = true
	var ligne := "%s : %s, %d/%d, %s" % [pourquoi, fiche["nom"], vie, maximum, fiche["etat"]]
	if ligne != _montree:
		_montree = ligne
		get_node("/root/Debug").noter("solidite", ligne)


func _cacher() -> void:
	_cadre.visible = false
	_montree = ""


## L'état dit en un mot, pour toutes les pièces, accordé au mot : la porte intacte, abîmée,
## éventrée ; le mur intact, abîmé, éventré.
static func etat(vie: int, maximum: int, feminin := true) -> String:
	var mot := "intact" if vie >= maximum else "éventré" if vie <= 0 else "abîmé"
	return mot + "e" if feminin else mot
