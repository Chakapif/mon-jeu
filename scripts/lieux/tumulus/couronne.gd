extends Node3D
## =============================================================================
## couronne.gd — L'image de la couronne : un cercle de fer, ses pointes, sa pierre froide
## =============================================================================
## Faute de vraie couronne parmi les modèles réalistes : des formes simples de Godot dans
## un métal sombre, le temps d'en trouver une. Sa lampe bleue la fait suivre des yeux.

const RAYON := 0.17
const POINTES := 8

var lampe := OmniLight3D.new()

var _pierre := StandardMaterial3D.new()
var _force := 1.0


func _init(fiche_lampe: Dictionary) -> void:
	name = "Image"
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color("6b5b3a")
	fer.metallic = 0.85
	fer.roughness = 0.42
	for haut: float in [0.02, 0.1]:
		var cercle := TorusMesh.new()
		cercle.inner_radius = RAYON - 0.018
		cercle.outer_radius = RAYON + 0.012
		cercle.rings = 28
		cercle.ring_segments = 6
		_ajouter(cercle, fer, Transform3D(Basis.IDENTITY, Vector3.UP * haut))
	_pierre.albedo_color = Color("9fd0ff")
	_pierre.emission_enabled = true
	_pierre.emission = Color(fiche_lampe["couleur"])
	for i in POINTES:
		var tour := Basis(Vector3.UP, TAU * i / POINTES)
		var pointe := PrismMesh.new()
		pointe.size = Vector3(0.075, 0.17 if i % 2 == 0 else 0.11, 0.016)
		_ajouter(pointe, fer, Transform3D(tour, tour * Vector3(0.0, 0.1 + pointe.size.y / 2.0, RAYON)))
	var gemme := SphereMesh.new()
	gemme.radius = 0.028
	gemme.height = 0.07
	gemme.radial_segments = 8
	gemme.rings = 4
	_ajouter(gemme, _pierre, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, RAYON + 0.015)))
	lampe.light_color = Color(fiche_lampe["couleur"])
	lampe.omni_range = fiche_lampe["portee_m"]
	lampe.set_meta("energie", float(fiche_lampe["energie"]))
	lampe.position.y = 0.35
	add_child(lampe)
	briller(1.0)


func _ajouter(forme: Mesh, matiere: Material, place: Transform3D) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = forme
	piece.material_override = matiere
	piece.transform = place
	add_child(piece)


## 0 : éteinte ; 1 : comme d'habitude ; plus : elle flamboie.
func briller(force: float, duree := 0.0) -> void:
	if duree > 0.0:
		create_tween().tween_method(briller.bind(0.0), _force, force, duree)
		return
	_force = force
	lampe.visible = force > 0.01
	lampe.light_energy = lampe.get_meta("energie") * force
	_pierre.emission_energy_multiplier = 1.6 * force
