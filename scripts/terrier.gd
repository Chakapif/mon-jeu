extends Node3D
## Un terrier de gobelin : un trou noir sous des pierres et de la terre retournée. Il ne
## bloque personne et ne change pas la carte des chemins. Posé par gobelin_voleur.gd.

const PIERRES := ["res://assets/kaykit/forest/Assets/gltf/Rock_1_G_Color1.gltf",
	"res://assets/kaykit/forest/Assets/gltf/Rock_2_C_Color1.gltf",
	"res://assets/kaykit/forest/Assets/gltf/Rock_3_C_Color1.gltf"]
const NOIR := Color(0.02, 0.018, 0.015)
const TERRE := Color(0.17, 0.125, 0.085)
## [pierre, position, taille] autour du trou, qui s'ouvre vers +Z.
const TOUR := [
	[0, Vector3(-0.95, 0.1, 0.05), 0.75], [1, Vector3(0.95, 0.08, 0.0), 0.7],
	[2, Vector3(-0.5, 0.72, -0.2), 0.7], [0, Vector3(0.45, 0.75, -0.25), 0.65],
	[1, Vector3(-1.15, 0.0, 0.75), 0.4], [2, Vector3(1.1, 0.0, 0.7), 0.42],
]

static var _matieres := {}


func _ready() -> void:
	add_to_group("terriers")
	# Toujours le même au même endroit, mais pas deux pareils.
	rotation.y = fposmod(position.x * 12.9898 + position.z * 78.233, TAU)
	_boule(Vector3(0.0, 0.0, -0.75), Vector3(3.0, 1.7, 2.3), TERRE)
	_boule(Vector3(0.0, 0.28, 0.1), Vector3(1.35, 1.25, 1.0), NOIR)
	for pierre: Array in TOUR:
		var bloc := (load(PIERRES[pierre[0]]) as PackedScene).instantiate() as Node3D
		bloc.position = pierre[1]
		bloc.scale = Vector3.ONE * pierre[2]
		bloc.rotation.y = pierre[1].x * 7.0
		add_child(bloc)
		for corps in bloc.find_children("*", "CollisionObject3D", true, false):
			corps.queue_free()


func _boule(ou: Vector3, taille: Vector3, couleur: Color) -> void:
	var boule := MeshInstance3D.new()
	var forme := SphereMesh.new()
	forme.radial_segments = 20
	forme.rings = 10
	boule.mesh = forme
	boule.position = ou
	boule.scale = taille
	if not _matieres.has(couleur):
		var matiere := StandardMaterial3D.new()
		matiere.albedo_color = couleur
		matiere.roughness = 1.0
		matiere.metallic_specular = 0.0
		if couleur == NOIR:  # aucun soleil n'y entre
			matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_matieres[couleur] = matiere
	boule.material_override = _matieres[couleur]
	add_child(boule)
