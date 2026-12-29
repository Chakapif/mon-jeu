extends Node3D
## =============================================================================
## meteore_vue.gd — Ce qu'on voit d'un météore du magicien, en réaliste
## =============================================================================
## Enfant de meteore_du_heros.gd, à la place de meteorite_vue.gd quand « beaux_sorts » est
## allumé. Le sol se fend et rougeoie jusqu'au bord exact, la roche en feu tombe pendant ce
## temps, puis se plante : c'est la « gerbe » de effets_zone/choc.gd, en matière « feu ».

const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")

var _choc: Node3D

@onready var _meteore: Node3D = get_parent()
@onready var _rayon := float(_meteore.reglages["rayon_m"])


func _ready() -> void:
	_meteore.tombee.connect(_sur_choc.unbind(1))
	_choc = CHOC.instantiate()
	_choc.boss = "feu"
	_choc.geste = "aucun"
	_choc.forme = "gerbe"
	_choc.relief = EffetZone.relief_du_monde(self)
	add_child(_choc)
	var zone: Array = EffetZone.rond(_rayon)
	_choc.annoncer(global_transform, zone[0], zone[1], global_position)
	Effets.de(self).enflammer(_choc._rocher)


func _process(_delta: float) -> void:
	if is_instance_valid(_choc) and _meteore.etape == _meteore.Etape.ANNONCE:
		_choc.suivre(_meteore.temps / float(_meteore.reglages["annonce_s"]))


func _sur_choc() -> void:
	_choc.suivre(1.0)
	_choc.frapper()
	Effets.de(self).faire_sauter(_meteore.get_parent(), global_position + Vector3.UP * 0.3, _rayon)
