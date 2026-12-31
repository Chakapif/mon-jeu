extends MeshInstance3D
## orbe.gd — L'orbe que le Sorcier lance, à parer : une boule de vide aux veines violettes.
## Les couleurs du Néant : c'est le cercle d'or au sol, sous le joueur, qui dit « à parer ».
## Elle grossit de chaque tir qu'elle avale. Purement visuel : vide.gd la déplace.

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const BOULE := preload("res://scripts/effets_zone/point_noir.gdshader")
const ECLAT_S := 0.35

var rayon := 0.0:
	set(metres):
		rayon = metres
		_matiere.set_shader_parameter("taille", rayon)
		# Le shader tourne et agrandit le carré : Godot ne le sait pas, et le cacherait trop tôt.
		custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(rayon * 3.0)

var _matiere := ShaderMaterial.new()


## [param teinte] : celle de ses veines (sorcier.json, « couleurs », « orbe »).
func _init(metres: float, teinte: Color) -> void:
	top_level = true
	mesh = EffetZone.carre_nu()
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_matiere.shader = BOULE
	_matiere.set_shader_parameter("bruit", EffetZone.BRUIT)
	_matiere.set_shader_parameter("magie", teinte)
	material_override = _matiere
	rayon = metres


## [param part] : de 0 à 1, elle se charge en approchant.
func charger(part: float) -> void:
	_matiere.set_shader_parameter("force", part)


## Elle éclate sur [param metres] autour d'elle, puis s'efface toute seule.
func eclater(metres: float) -> void:
	rayon = metres / 2.2  # l'éclat est 2,2 fois plus large que la boule
	var eclat := create_tween()
	eclat.tween_method(func(part: float) -> void: _matiere.set_shader_parameter("eclat", part), 1.0, 0.0, ECLAT_S)
	eclat.tween_callback(queue_free)
