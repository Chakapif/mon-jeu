extends "res://scripts/ennemi.gd"
## =============================================================================
## mannequin.gd — Mannequin d'entraînement (scenes/mannequin.tscn)
## =============================================================================
## Un ennemi qui ne bouge pas (distance_detection 0 dans pnjs.json) et ne perd
## jamais de points de vie : la force de chaque coup s'affiche au-dessus de lui,
## comme les dégâts sur les autres ennemis (chiffres_degats.gd). Sur Jeanzantest, si
## F1 éteint ce système, il montre ses chiffres lui-même.

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")

const DUREE_CHIFFRE := 1.0
## La secousse du mannequin de paille : de combien il penche (degrés), en combien de temps.
const PENCHE := 9.0
const DUREE_SECOUSSE := 0.7

## La taille du mannequin de paille : 1, un homme de deux mètres.
@export var echelle := 1.0
## Faux : ni la carte ni la minimap n'en font un ennemi (vue_carte.gd).
@export var sur_la_carte := true
## Le bloc invisible posé à son pied pour que les chemins des ennemis le contournent
## (maitre_d_armes.tscn) : il ne doit pas le repousser, lui, vers le haut.
@export var socle: PhysicsBody3D

var ne_perd_jamais_de_vie := true  # lu par coup_donne.gd

var _paille: Node3D
var _secousse: Tween


## Sur la carte d'essai, un mannequin de paille à la place du squelette, qui reste
## dessous, caché : tout le reste (vie, cible, chiffres) ne voit pas la différence.
func _ready() -> void:
	super()
	if socle != null:
		add_collision_exception_with(socle)
		get_node("/root/Debug").noter("objets", "%s : ne bute plus sur son socle %s, posé à %s" % [name, socle.name, global_position])
	if not ObjetsRealistes.actif():
		return
	for ancien: Node3D in modele_racine.find_children("*", "VisualInstance3D", true, false):
		ancien.visible = false
	_paille = ObjetsRealistes.decor("mannequin")
	_paille.scale = Vector3.ONE * echelle
	modele_racine.add_child(_paille)
	get_node("/root/Debug").noter("objets", "%s : modèle %s" % [name, _paille.scene_file_path.get_file()])


# Il penche à l'opposé du héros, puis revient en se balançant : son poteau est planté.
func _secouer() -> void:
	var de := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
	var loin := (global_position - de.global_position) * Vector3(1, 0, 1) if de != null else Vector3.FORWARD
	var axe := (_paille.get_parent() as Node3D).global_basis.inverse() * Vector3.UP.cross(loin.normalized())
	if _secousse != null:
		_secousse.kill()
	_secousse = create_tween()
	_secousse.tween_method(_pencher.bind(axe.normalized()), 0.0, 1.0, DUREE_SECOUSSE)


func _pencher(t: float, axe: Vector3) -> void:
	var angle := deg_to_rad(PENCHE) * exp(-4.0 * t) * (1.0 - t) * sin(t * TAU * 2.0)
	_paille.basis = (Basis(axe, angle) if axe != Vector3.ZERO else Basis()).scaled_local(Vector3.ONE * echelle)


func repoussable() -> bool:
	return false


func subir_degats(montant: int) -> void:
	if montant <= 0:
		return
	get_node("/root/Debug").noter("mannequin", "%s frappé : %d" % [name, montant])
	if _paille != null:
		_secouer()
	_jouer(anim_touche, true)
	get_tree().create_timer(0.6).timeout.connect(_jouer.bind(anim_repos))
	if Styles.actif() and not Catalogue.systeme_actif("chiffres_degats"):
		_montrer(montant)


func _montrer(montant: int) -> void:
	var chiffre := Label3D.new()
	chiffre.text = str(montant)
	chiffre.add_to_group("chiffres_de_degats")
	chiffre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chiffre.no_depth_test = true
	chiffre.pixel_size = 0.01
	chiffre.font_size = 64
	chiffre.outline_size = 12
	chiffre.modulate = Color(1.0, 0.85, 0.3)
	chiffre.position = Vector3(randf_range(-0.4, 0.4), 2.2, 0.0)
	add_child(chiffre)
	var glisse := chiffre.create_tween()
	glisse.tween_property(chiffre, "position:y", 3.2, DUREE_CHIFFRE)
	glisse.tween_callback(chiffre.queue_free)


## Il ne marche pas, ne frappe pas et ne perd pas de vie.
func valeurs_d_essai() -> Array:
	return []
