extends Control
## =============================================================================
## degats_recus.gd — La vie que le héros vient de perdre, en gris sur sa barre
## =============================================================================
## Système « degats_recus » (data/systemes.json), posé par main.gd sur la barre de
## vie du HUD. À chaque coup, la partie perdue devient grise avec le nombre reçu,
## puis se vide. Des coups rapprochés s'additionnent. Il écoute le signal blesse des
## points de vie, et ne fait que montrer. Réglages : data/degats_recus.json.
##
## Dessiné ici : une deuxième barre de Godot derrière la première demanderait de
## rendre son fond transparent, donc de changer aussi la carte de jeu.

const CHEMIN := "res://scripts/bdd/data/degats_recus.json"
const COINS := 4           # arrondi de la barre (hud.tscn)
const MARGE := 4.0         # pixels entre le nombre et les bords, ou les points de vie
const CONTOUR := 4

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))

## Ce qui est montré : la vie d'avant le premier coup, et le total reçu depuis.
var haut := 0.0
var total := 0

var _stats: StatsVitales
var _barre: ProgressBar
var _coups := 0
var _depuis := 0.0         # secondes depuis le dernier coup
var _boite := StyleBoxFlat.new()


func _init(stats: StatsVitales) -> void:
	name = "DegatsRecus"
	_stats = stats
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_boite.bg_color = Color(str(reglages["couleur"]))
	_boite.corner_radius_top_right = COINS
	_boite.corner_radius_bottom_right = COINS


func _ready() -> void:
	_barre = get_parent()
	_barre.move_child(self, 0)  # sous les points de vie écrits
	_barre.value_changed.connect(func(_valeur: float) -> void: queue_redraw())
	_stats.blesse.connect(_sur_blesse)
	set_process(false)


func _sur_blesse(pris: int) -> void:
	if total == 0:
		haut = _stats.pv_courants + pris
	_depuis = 0.0
	_coups += 1
	total += pris
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_depuis += delta
	if _depuis >= float(reglages["gris_s"]) + float(reglages["vidage_s"]):
		get_node("/root/Debug").noter("degats_recus", "barre grise : %d reçus en %d coup%s, vie de %d à %d" % [
			total, _coups, "s" if _coups > 1 else "", haut, _stats.pv_courants])
		total = 0
		_coups = 0
		set_process(false)
		queue_redraw()
	elif _depuis >= float(reglages["gris_s"]):
		queue_redraw()


## Ce qui reste de la partie grise : 1 tant qu'elle attend, puis jusqu'à 0.
func reste() -> float:
	if total == 0:
		return 0.0
	return clampf(1.0 - (_depuis - float(reglages["gris_s"])) / float(reglages["vidage_s"]), 0.0, 1.0)


## La vie perdue, dans la barre. Un soin la recouvre par la gauche.
func partie_perdue() -> Rect2:
	var gauche := size.x * _barre.ratio
	var droite := size.x * clampf(haut / maxf(_barre.max_value, 1.0), 0.0, 1.0)
	return Rect2(gauche, 0.0, maxf(droite - gauche, 0.0), size.y)


## Ce qui en est encore gris.
func partie_grise() -> Rect2:
	var gris := partie_perdue()
	gris.size.x *= reste()
	return gris


## La place du nombre : sur la vie perdue, sans toucher les points de vie écrits au
## milieu de la barre.
func place_du_nombre() -> Rect2:
	var police := get_theme_default_font()
	var corps := int(reglages["taille_nombre"])
	var largeur := police.get_string_size(texte(), HORIZONTAL_ALIGNMENT_LEFT, -1, corps).x
	var x := partie_perdue().get_center().x - largeur / 2.0
	var ecrit := _place_des_points_de_vie()
	if x + largeur > ecrit.position.x - MARGE and x < ecrit.end.x + MARGE:
		if x + largeur / 2.0 < ecrit.get_center().x:
			x = ecrit.position.x - MARGE - largeur
		else:
			x = ecrit.end.x + MARGE
	return Rect2(clampf(x, MARGE, size.x - MARGE - largeur), 0.0, largeur, size.y)


func _place_des_points_de_vie() -> Rect2:
	var etiquette: Label = _barre.get_node("EtiquettePV")
	var largeur := etiquette.get_theme_font("font").get_string_size(etiquette.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, etiquette.get_theme_font_size("font_size")).x
	return Rect2((size.x - largeur) / 2.0, 0.0, largeur, size.y)


func texte() -> String:
	return "−%d" % total


func _draw() -> void:
	if total == 0:
		return
	var gris := partie_grise()
	if gris.size.x >= 1.0:
		var bord := _barre.get_theme_constant("bord")  # le cadre de la barre, selon le thème
		draw_style_box(_boite, gris.grow_individual(0.0, -bord, 0.0, -bord))
	var police := get_theme_default_font()
	var corps := int(reglages["taille_nombre"])
	var place := place_du_nombre()
	var bas := Vector2(place.position.x,
		(size.y + police.get_ascent(corps) - police.get_descent(corps)) / 2.0)
	draw_string_outline(police, bas, texte(), HORIZONTAL_ALIGNMENT_LEFT, -1, corps, CONTOUR,
		Color(0.0, 0.0, 0.0, reste()))
	draw_string(police, bas, texte(), HORIZONTAL_ALIGNMENT_LEFT, -1, corps,
		Color(Color(str(reglages["couleur_nombre"])), reste()))
