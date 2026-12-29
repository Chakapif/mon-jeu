extends Node3D
## =============================================================================
## prechauffage_dragons.gd — Dessine une fois, sous le sol, tout ce qu'un dragon va montrer
## =============================================================================
## Une matière se compile à son premier dessin : sans cela, le premier souffle saccade.
## Même principe que prechauffage_evenement.gd : des échantillons minuscules sous le sol,
## devant la caméra, quelques images pendant le chargement, puis cachés mais gardés.
## Une fois par carte, demandé par effets_dragons.gd.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const Rayon := preload("res://scripts/effets_dragons/rayon.gd")
const SolBrise := preload("res://scripts/effets_zone/sol_brise.gd")
const SOLS := [
	preload("res://scripts/effets_dragons/terre.gdshader"),
	preload("res://scripts/effets_dragons/mottes.gdshader"),
	preload("res://scripts/effets_dragons/griffe.gdshader"),
	preload("res://scripts/effets_dragons/bord_devant.gdshader"),
	preload("res://scripts/effets_dragons/fentes.gdshader"),
]
const Couloir := preload("res://scripts/effets_dragons/couloir.gd")
const SILLON := preload("res://scripts/effets_dragons/sillon.gdshader")
const IMAGES := 12
const DISTANCE := 30.0
const SOUS_LE_JOUEUR := 8.0


func _init() -> void:
	top_level = true
	add_to_group("prechauffage_dragons")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_preparer()


func _preparer() -> void:
	await get_tree().process_frame
	_echantillons()
	for i in IMAGES:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			global_transform = Transform3D(Basis.IDENTITY, camera.global_position - camera.global_basis.z * DISTANCE + Vector3.DOWN * SOUS_LE_JOUEUR)
		await get_tree().process_frame
	for lampe in find_children("*", "OmniLight3D", true, false):
		lampe.free()
	visible = false


func _echantillons() -> void:
	var lampe := OmniLight3D.new()
	lampe.omni_range = 4.0
	lampe.position = Vector3.UP
	add_child(lampe)
	var grains := PackedFloat32Array()
	Nuees.grain(grains, Vector3.ZERO, Vector3.ZERO, -1.0, Nuees.TOUJOURS, 0.2)
	var formes := {
		Nuees.FEU: Nuees.carre(), Nuees.FLAMMES: Nuees.carre(), Nuees.FUMEE: Nuees.carre(), Nuees.VAPEUR: Nuees.carre(), Nuees.ETINCELLES: Nuees.carre(),
		Nuees.PIERRES: Nuees.caillou(1), Nuees.PIQUES: Roche.pic(3, 2),
	}
	for shader: Shader in formes:
		Nuees.nuee(self, shader, formes[shader], grains, {"temps": 0.5})
	var rayon := Rayon.new()
	add_child(rayon)
	rayon.allumer({"bouche_m": 0.1, "bout_m": 0.2}, {"teinter": 1.0, "feu": "ffffff", "coeur": "ffffff"})
	rayon.tendre(Vector3.ZERO, Vector3(0.3, 0, 0), 0.5)
	var tuile := PackedFloat32Array([0, 0.2, 0, 0.2, 0, 0, 0, 0, 0, 0, 0.2, 0.2, 0, 0, 0, 0])
	Nuees.nuee(self, SILLON, QuadMesh.new(), tuile, {"part": 0.5, "terre": Nuees.TERRE, "herbe": Nuees.TERRE})
	Nuees.nuee(self, Couloir.DESSIN, Couloir.un_eclat(), tuile, {"part": 1.0})
	var pieces := SolBrise.decouper([PackedVector3Array([Vector3.ZERO, Vector3(0.3, 0, 0), Vector3(0.3, 0, 0.3)])], 1.0)
	for shader: Shader in SOLS:
		var maille := MeshInstance3D.new()
		maille.mesh = SolBrise.maillage(SolBrise.blocs(pieces, 0.1, Color.WHITE))
		maille.material_override = Nuees.matiere(shader, {"part": 0.5, "terre": Nuees.TERRE, "herbe": Nuees.TERRE})
		add_child(maille)
