extends Node3D
## =============================================================================
## sapin_charge.gd — Un sapin qui plie sous la neige, et la lâche d'un coup
## =============================================================================
## tomber() : il tremble, sa neige s'écroule et fait un tas au pied. Il se recharge ensuite
## tout seul, il neige : recharge_s secondes. « charge » dit s'il peut encore servir, et cela
## se voit : ses branches sont blanches et basses, ou vertes et relevées.

const Poudre := preload("res://scripts/mondes/garlon/poudre.gd")
const NUANCIER := preload("res://scripts/mondes/garlon/sapin_neige.gdshader")
const ARBRE := "res://assets/nature/sapin_fin.glb"
const LEGER := "res://assets/nature/sapin_fin_leger.glb"   # vu de plus loin, et pour l'ombre
const LOIN := "res://assets/nature/sapin_fin_loin.glb"     # deux panneaux croisés
const IMAGE := "res://assets/nature/arbres.webp"
const NU := 0.12          # ce qui reste de neige après la chute

var charge := true
var centre := Vector2.ZERO   # dans le repère de la clairière
var recharge_s := 40.0
var matiere: ShaderMaterial

static var _feuillage: StandardMaterial3D

var _tas: MeshInstance3D
var _pluie: CPUParticles3D
var _chute: Tween


func preparer(taille: float, tronc_m: float, la_matiere: ShaderMaterial, matiere_du_tas: Material) -> void:
	matiere = la_matiere
	centre = Vector2(position.x, position.z)
	for morceau: Array in [[ARBRE, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF], [LEGER, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY]]:
		var image := MeshInstance3D.new()
		image.mesh = maille(morceau[0])
		image.scale = Vector3.ONE * taille
		image.cast_shadow = morceau[1]
		image.material_override = matiere if morceau[0] == ARBRE else _d_ombre()
		add_child(image)
	var corps := StaticBody3D.new()
	var porte := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = tronc_m
	cylindre.height = 8.0
	porte.shape = cylindre
	porte.position.y = 3.5
	corps.add_child(porte)
	add_child(corps)
	_tas = MeshInstance3D.new()
	_tas.mesh = _bosse()
	_tas.material_override = matiere_du_tas
	_tas.visible = false
	add_child(_tas)
	_pluie = Poudre.jet(90, 1.25, 0.75, 1.6)
	_pluie.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_pluie.emission_box_extents = Vector3(1.5, 2.6, 1.5) * taille / 1.9
	_pluie.position.y = 5.2 * taille / 1.9
	_pluie.direction = Vector3.DOWN
	_pluie.spread = 25.0
	_pluie.gravity = Vector3(0.0, -13.0, 0.0)
	_pluie.explosiveness = 0.72
	_pluie.one_shot = true
	add_child(_pluie)


## [param vers] : du côté où passe celui qu'elle ensevelit.
func tomber(vers: Vector2) -> void:
	if not charge:
		return
	charge = false
	_pluie.restart()
	_pluie.emitting = true
	_tas.visible = true
	_tas.position = Vector3(vers.x, 0.0, vers.y).limit_length(1.0) * 1.1
	_tas.scale = Vector3(0.6, 0.02, 0.6)
	var chute := create_tween()
	_chute = chute
	chute.tween_method(_secouer, 0.16, 0.0, 0.9)
	chute.parallel().tween_method(_porter, 1.0, NU, 0.45).set_delay(0.08)
	chute.parallel().tween_property(_tas, "scale", Vector3(1.0, 1.0, 1.0), 0.5).set_delay(0.35).set_ease(Tween.EASE_OUT)
	chute.tween_interval(0.5)
	chute.tween_method(_porter, NU, 1.0, maxf(recharge_s - 1.4, 0.1))
	chute.parallel().tween_property(_tas, "scale", Vector3(1.15, 0.05, 1.15), maxf(recharge_s - 1.4, 0.1))
	chute.tween_callback(recharger)


func recharger() -> void:
	if _chute != null:
		_chute.kill()
	charge = true
	_tas.visible = false
	_secouer(0.0)
	_porter(1.0)


# Six arbres seulement, sous un soleil rasant : leur ombre a droit à ses vraies branches. La
# silhouette pleine de la lande (sapin_fin_ombre) y dessinait de grandes planches.
static func _d_ombre() -> StandardMaterial3D:
	if _feuillage == null:
		_feuillage = StandardMaterial3D.new()
		_feuillage.albedo_texture = load(IMAGE)
		_feuillage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_feuillage.alpha_scissor_threshold = 0.35
		_feuillage.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _feuillage


func _porter(part: float) -> void:
	matiere.set_shader_parameter("charge", part)


func _secouer(force: float) -> void:
	matiere.set_shader_parameter("secoue", force)


static func maille(chemin: String) -> Mesh:
	var racine := (load(chemin) as PackedScene).instantiate()
	var trouvee := (racine.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	racine.free()
	return trouvee


# Un tas de neige : une bosse irrégulière, large de 3,4 m et haute de 0,6 m.
static func _bosse() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bruit := FastNoiseLite.new()
	bruit.frequency = 0.8
	var n := 16
	for z in n + 1:
		for x in n + 1:
			var ici := Vector2(x, z) / n * 3.4 - Vector2.ONE * 1.7
			var part := clampf(1.0 - ici.length() / (1.45 + bruit.get_noise_2dv(ici) * 0.5), 0.0, 1.0)
			outil.add_vertex(Vector3(ici.x, smoothstep(0.0, 1.0, part) * (0.6 + bruit.get_noise_2dv(ici * 2.5) * 0.35) - 0.04, ici.y))
	for z in n:
		for x in n:
			var a := z * (n + 1) + x
			for point: int in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				outil.add_index(point)
	outil.generate_normals()
	return outil.commit()
