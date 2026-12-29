extends Node3D
## =============================================================================
## cour_chateau_nord.gd — La cour de la Forteresse du Nord : ses portes, sa vitesse
## =============================================================================
## Posé sur la cour (scenes/chateau_nord/cour.tscn).
##
## Au journal de partie, les images par seconde tant que le héros est dans la cour : une
## ligne en entrant, une toutes les 30 secondes, une en sortant.
##     [cour] entré : 57 images/s
##     [cour] 30 s dans la cour : 56 images/s en moyenne, 41 au plus bas (sur une seconde)
##
## Les petites portes : un pan garde une collision d'un seul
## bloc : c'est ce que mur_cassable.gd attend, et chateau_cassable.gd y perce lui-même la
## porte, avec ses battants. Quand ce système est éteint, personne ne le fait : l'arche se
## voit, mais on se cogne dans le vide. On l'ouvre donc ici, sans battants.
##
## Les cotes viennent de la métadonnée « porte » du pan (outils/chateau_nord/forteresse.py).

const PORTE := "porte"
const COUR := Rect2(61.0, -29.0, 58.0, 58.0)  # entre les murs : x et z du monde
const SEUIL := 2.0  # m : il faut sortir d'autant pour être dehors, sinon la porte écrirait sans fin

## Secondes entre deux lignes, dans la cour.
var bilan_s := 30.0

var _dedans := false
var _avant := 0         # l'heure de l'image d'avant, en µs
var _images := 0        # depuis la dernière ligne
var _duree := 0.0       # s, depuis la dernière ligne
var _depuis := 0.0      # s, depuis l'entrée
var _images_s := 0      # dans la seconde en cours
var _duree_s := 0.0
var _plus_bas := INF

@onready var _debug: Node = get_node("/root/Debug")


# Avant le _ready de la carte : les chemins des ennemis se lisent après.
func _enter_tree() -> void:
	if Catalogue.systeme_actif("chateau_cassable"):
		return
	for pan: Node in get_parent().get_node("Chateau").get_children():
		var cotes: Dictionary = pan.get_meta(PORTE, {})
		if cotes.has("arche_m"):
			_percer(pan, cotes["arche_m"], Vector2(cotes["ouverture_m"][0], cotes["ouverture_m"][1]))


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_UNPAUSED:
		_avant = Time.get_ticks_usec()  # le temps en pause ne compte pas


# À l'horloge : le delta de Godot est plafonné quand le jeu rame.
func _process(_delta: float) -> void:
	var ici := Time.get_ticks_usec()
	var duree := (ici - _avant) / 1000000.0
	_avant = ici
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return
	var place := Vector2(heros.global_position.x, heros.global_position.z)
	if not _dedans:
		if COUR.has_point(place):
			_dedans = true
			_depuis = 0.0
			_remettre_a_zero()
			_debug.noter("cour", "entré : %d images/s" % Engine.get_frames_per_second())
		return
	_images += 1
	_duree += duree
	_depuis += duree
	_images_s += 1
	_duree_s += duree
	if _duree_s >= 1.0:
		_plus_bas = minf(_plus_bas, _images_s / _duree_s)
		_images_s = 0
		_duree_s = 0.0
	if not COUR.grow(SEUIL).has_point(place):
		_dedans = false
		_debug.noter("cour", "sorti après %s" % _bilan())
	elif _duree >= bilan_s:
		_debug.noter("cour", _bilan())
		_remettre_a_zero()


func _bilan() -> String:
	var moyenne := _images / maxf(_duree, 0.001)
	return "%d s dans la cour : %d images/s en moyenne, %d au plus bas (sur une seconde)" % [
		roundi(_depuis), roundi(moyenne), roundi(minf(_plus_bas, moyenne))]


func _remettre_a_zero() -> void:
	_images = 0
	_duree = 0.0
	_images_s = 0
	_duree_s = 0.0
	_plus_bas = INF


# Le bloc devient trois : à gauche de l'arche, à droite, et au-dessus. [param x] : le milieu
# de l'arche, le long du pan.
func _percer(pan: Node, x: float, ouverture: Vector2) -> void:
	var bloc: CollisionShape3D = pan.get_node("Collision")
	var taille := (bloc.shape as BoxShape3D).size
	var bas := bloc.position - taille / 2.0
	var gauche := x - ouverture.x / 2.0
	var droite := x + ouverture.x / 2.0
	for boite: AABB in [
		AABB(bas, Vector3(gauche - bas.x, taille.y, taille.z)),
		AABB(Vector3(droite, bas.y, bas.z), Vector3(bas.x + taille.x - droite, taille.y, taille.z)),
		AABB(Vector3(gauche, bas.y + ouverture.y, bas.z), Vector3(ouverture.x, taille.y - ouverture.y, taille.z)),
	]:
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = boite.size
		forme.position = boite.get_center()
		pan.add_child(forme)
	bloc.disabled = true
