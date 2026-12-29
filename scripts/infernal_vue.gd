extends Node3D
## =============================================================================
## infernal_vue.gd — Ce qu'on voit de l'infernal, en plus de son corps
## =============================================================================
## Enfant d'infernal.gd, dont il suit les signaux : zone rouge de son coup, poussière
## quand il frappe, braises et lueur autour de lui, flammes sur ceux qu'il brûle.
## Affichage seulement. Aucun son : l'utilisateur les fournira.

const Effets := preload("res://scripts/effets_danger.gd")
const BRAISES := preload("res://scenes/effets/infernal_braises.tscn")
const BRULURE := preload("res://scenes/effets/infernal_brulure.tscn")
const CHOC := preload("res://scenes/effets/meteorite_choc.tscn")
const NOM_BRULURE := "BrulureInfernal"
const RAYON_DU_CHOC := 4.0  # celui pour lequel cette scène est faite
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)

var _zone: Node3D
var _braises: Node3D

@onready var _infernal: Node3D = get_parent()


func _ready() -> void:
	_infernal.coup_annonce.connect(_montrer_la_zone)
	_infernal.coup_fini.connect(_retirer_la_zone)
	_infernal.brule.connect(_bruler)
	_infernal.mort.connect(_s_eteindre)
	_braises = BRAISES.instantiate()
	# Par le catalogue : le parent n'est pas encore prêt quand son enfant l'est.
	_braises.position.y = Catalogue.obtenir_pnj(_infernal.id_pnj)["taille_m"] * 0.5
	add_child(_braises)


# La zone reste où elle est, même s'il est poussé.
func _montrer_la_zone(zone: Dictionary) -> void:
	_zone = Node3D.new()
	_zone.top_level = true
	_zone.position = zone["centre"]
	add_child(_zone)
	Effets.disque(_zone, zone["rayon"], ROUGE)


func _retirer_la_zone(porte: bool) -> void:
	if not is_instance_valid(_zone):
		return
	for enfant in _zone.get_children():
		enfant.queue_free()
	if porte:
		_soulever_la_terre(_zone)
	get_tree().create_timer(1.6, false, true).timeout.connect(_zone.queue_free)
	_zone = null


# La terre et la poussière du choc d'une météorite, sans son feu.
func _soulever_la_terre(ou: Node3D) -> void:
	var choc: Node3D = CHOC.instantiate()
	choc.scale = Vector3.ONE * float(_infernal.infernal["rayon_m"]) / RAYON_DU_CHOC
	choc.get_node("Eclair").free()
	ou.add_child(choc)
	for gerbe: String in ["Anneau", "Terre"]:
		choc.get_node(gerbe).emitting = true


# Avec le feu de lave, une seule à la fois sur le héros, même si plusieurs le brûlent.
func _bruler(cible: Node3D) -> void:
	if not _infernal.donnees["feu"].is_empty() and cible.has_node(NOM_BRULURE):
		return
	var flammes: CPUParticles3D = BRULURE.instantiate()
	flammes.name = NOM_BRULURE
	cible.add_child(flammes)
	flammes.emitting = true
	flammes.finished.connect(flammes.queue_free)


func _s_eteindre() -> void:
	for source: CPUParticles3D in _braises.find_children("*", "CPUParticles3D"):
		source.emitting = false
	create_tween().tween_property(_braises.get_node("Lueur"), "light_energy", 0.0, 1.5)
