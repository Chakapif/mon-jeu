extends "res://scripts/elephant.gd"
## =============================================================================
## ennemis_grand_troll.gd — Le grand troll des montagnes, à la place de l'éléphant
## =============================================================================
## Tout son comportement est celui de l'éléphant de guerre (elephant.gd) : il cherche le héros
## partout dehors, annonce une charge en ligne droite, bouscule tout, et reste sonné s'il
## percute une colonne ou un mur. Deux archers tirent depuis ses épaules et sautent à terre à
## sa mort. Ici, seulement ce que son corps a de différent : debout sur deux jambes, sans
## nacelle, et avec d'autres os.

const PORTE_ARCHER := "res://scenes/mines/ennemis_archer_porte.tscn"
const TETE := "Head"
const EPAULES := "Body"
## Les deux gestes d'elephant.gd que son modèle n'a pas, tirés des siens.
const COURSE := "EnemyArmature|EnemyArmature|EnemyArmature|Run"
const ATTENTE := "EnemyArmature|EnemyArmature|EnemyArmature|Idle"
const GESTES := {ANIM_CHARGE: COURSE, ANIM_SONNE: ATTENTE}
const BARRE_M := 6.3  # sa barre de vie, au-dessus des archers

var _squelette: Skeleton3D


func _ready() -> void:
	super()
	if _vue != null:  # système « elephant_sauvage » : elle cherche les os d'un éléphant
		_vue.queue_free()
		_vue = null
	ready.connect(func() -> void: $BarreVie.position.y = BARRE_M, CONNECT_ONE_SHOT)


# Le même corps, que le système « elephant_sauvage » soit allumé ou non.
func _varier_les_animations() -> void:
	reglages = donnees["elephant"]


func _installer_modele() -> void:
	super()
	_squelette = modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var gestes := lecteur.get_animation_library(bibliotheque_animations)
	for nom: String in GESTES:
		if not gestes.has_animation(nom):
			gestes.add_animation(nom, gestes.get_animation(GESTES[nom]))


func _clips_en_plus() -> Array:
	return [COURSE]


func _boucles_en_plus() -> Array:
	return [COURSE]


func _regler_la_cadence(nom: String, recule: bool, variete: Dictionary) -> void:
	super("marche" if nom == anim_poursuite else nom, recule, variete)


func _tete() -> Vector3:
	return (_squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone(TETE))).origin


func _tourner_les_etoiles(delta: float) -> void:
	if _etoiles != null:
		_etoiles.rotate_y(delta * 5.0)
		_etoiles.global_position = _tete() + Vector3.UP * HAUTEUR_ETOILES


func _faire_monter_les_archers() -> void:
	var fiche: Dictionary = reglages["equipage"]
	_nacelle = BoneAttachment3D.new()
	_nacelle.bone_name = EPAULES
	_squelette.add_child(_nacelle)
	for place: Array in fiche["places_m"].slice(0, int(fiche["nombre"])):
		var archer: CharacterBody3D = (load(PORTE_ARCHER) as PackedScene).instantiate()
		archer.id_pnj = fiche["pnj"]
		archer.monture = self
		archer.place = Vector3(place[0], place[1], place[2])
		add_child(archer)
		equipage.append(archer)
