extends "res://scripts/effets_zone/effet_zone.gd"
## annonce.gd — L'annonce seule : au coup, tout retombe et le sol reste entier.
## Pour toute attaque qui a déjà son propre effet de coup. Donner « boss » et « geste »
## avant annoncer() ; mode d'emploi en tête de effet_zone.gd.

const PARER_M := 2.2  # la lumière autour de celui qui doit parer

## Après le coup, le sol garde sa trace aussi longtemps, en secondes. À 0, il se referme.
@export var trace_s := 0.0


func _init() -> void:
	super()
	style = "annonce"
	boss = "pierre"
	geste = "esquiver"


func duree_apres() -> float:
	return maxf(super(), trace_s)


func _preparer() -> void:
	_nappe.material_override.set_shader_parameter("trace_s", trace_s)


## La lumière sous [param cible], quand un coup la suit et qu'elle doit le parer.
## [param depuis] : d'où il vient. Ensuite, à chaque pas : accompagner().
static func sous(parent: Node3D, de_qui: String, cible: Node3D, depuis: Vector3) -> Node3D:
	var effet: Node3D = (load("res://scenes/effets_zone/annonce.tscn") as PackedScene).instantiate()
	effet.boss = de_qui
	effet.geste = "parer"
	effet.etourdit = false  # elle suit sa cible : c'est le coup qui dit s'il l'a touchée
	parent.add_child(effet)
	var zone := rond(PARER_M)
	effet.annoncer(Transform3D(Basis.IDENTITY, cible.global_position), zone[0], zone[1], depuis)
	return effet


## Elle reste au sol, même s'il saute.
func accompagner(cible: Node3D, part: float) -> void:
	var ici := cible.global_position
	if cible is CharacterBody3D and not cible.is_on_floor():
		ici.y = global_position.y
	global_position = ici
	suivre(part)


## Le coup est là, ou il l'a manqué : ce qui reste de l'annonce finit chez [param parent],
## même si celui qui frappait s'en va.
func lacher(parent: Node3D, il_frappe := true) -> void:
	if not il_frappe:
		annuler()
		return
	reparent(parent)
	frapper()
