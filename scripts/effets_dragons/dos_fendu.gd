extends Node
## Les fissures de braise dans le dos de Cethiel, une par moment passé (moments_dragons.gd) : on lit
## où en est le combat. Chacune est tenue par un os du dos : le dessin (dos_fendu.gdshader) est une
## passe de plus sur sa peau, posée dans le repère de cet os. Un peu de fumée en sort.
## Places et tailles : « fissures » de effets_dragons.json. Voir EffetsDragons.dos_fendu().

const DESSIN := preload("res://scripts/effets_dragons/dos_fendu.gdshader")
const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const PLACES := 4
const OUVRE_S := 1.2      # le temps de s'ouvrir, au changement de moment
const FUMEE_S := 2.6

var matiere: ShaderMaterial
var ouvertes := Vector4.ZERO
var _voulues := 0
var _montre := true
var _temps := 0.0
var _squelette: Skeleton3D
var _mailles: Array[MeshInstance3D] = []
var _os := PackedInt32Array()
var _places: Array[Transform3D] = []      # de chaque fissure, dans le repère de son os
var _peaux := {}                          # maillage -> ses matières d'avant ; vide tant que rien n'est ouvert
var _fumees: Array[MultiMeshInstance3D] = []


func _init() -> void:
	name = "DosFendu"
	process_priority = 100  # après les gestes


## Faux si ce corps n'a pas ces os : l'appelant garde alors son dessin.
func preparer(corps: Node3D, devant: Vector3, fiche: Dictionary, du_dragon: Dictionary) -> bool:
	for squelette: Skeleton3D in corps.find_children("*", "Skeleton3D", true, false):
		if squelette.find_bone(fiche["places"][0]["os"]) >= 0:
			_squelette = squelette
			break
	if _squelette == null:
		return false
	var agrandi := _squelette.global_basis.get_scale().x
	var vers_devant := (_squelette.global_basis.inverse() * devant).normalized()
	for place: Dictionary in fiche["places"]:
		var os := _squelette.find_bone(place["os"])
		if os < 0:
			return false
		var repos := _squelette.get_bone_global_rest(os)
		var dehors := (repos.basis * _vecteur(place["dehors"])).normalized()
		# Couchée le long du corps, un peu en biais.
		var le_long := (vers_devant - dehors * vers_devant.dot(dehors)).normalized().rotated(dehors, deg_to_rad(place["biais_deg"]))
		var ou := repos * _vecteur(place["point"]) - dehors * float(fiche["au_dessus_m"]) / agrandi
		_os.append(os)
		_places.append(repos.affine_inverse() * Transform3D(Basis(le_long.cross(dehors), le_long, dehors), ou))
	matiere = Nuees.matiere(DESSIN, {"long_m": fiche["long_m"], "large_m": fiche["large_m"],
		"braise": Color(du_dragon["braise"]), "vive": Color(du_dragon["sol"]["vive"])})
	for peau: MeshInstance3D in _squelette.find_children("*", "MeshInstance3D", true, false):
		if peau.skin != null:
			_mailles.append(peau)
	for i in PLACES:
		_fumees.append(_fumer(du_dragon, float(fiche["long_m"]), int(fiche["fumees"])))
	return not _mailles.is_empty()


## Ouvre les [param combien] premières, de la queue vers la tête ; les autres se referment d'un coup.
func fendre(combien: int) -> void:
	_voulues = combien
	if combien > 0 and _peaux.is_empty():
		_habiller()
	for i in PLACES:
		if i >= combien:
			ouvertes[i] = 0.0


# Une passe de plus sur chaque surface. Pas « material_overlay » : la roche ouverte, le givre et les
# coups s'en servent.
func _habiller() -> void:
	for peau in _mailles:
		var avant := []
		for i in peau.mesh.get_surface_count():
			avant.append(peau.get_surface_override_material(i))
			var dessous := peau.get_active_material(i)
			if dessous != null and dessous.next_pass == null:
				dessous = dessous.duplicate()
				dessous.next_pass = matiere
				peau.set_surface_override_material(i, dessous)
		_peaux[peau] = avant


func montrer(oui: bool) -> void:
	_montre = oui


func _process(delta: float) -> void:
	if not is_instance_valid(_squelette):
		queue_free()
		return
	if _peaux.is_empty():
		return
	_temps += delta
	for i in mini(_voulues, PLACES):
		ouvertes[i] = move_toward(ouvertes[i], 1.0, delta / OUVRE_S)
	_suivre()


# Où est chaque fissure en ce moment, dans le repère du squelette : c'est celui des sommets de la peau.
func _suivre() -> void:
	var agrandi := _squelette.global_basis.get_scale().x
	var x := PackedVector4Array()
	var y := PackedVector4Array()
	var z := PackedVector4Array()
	for i in PLACES:
		var ici := _squelette.get_bone_global_pose(_os[i]) * _places[i]
		ici.basis = ici.basis.orthonormalized()
		var vers := ici.affine_inverse()
		for k in 3:
			var ligne := Vector4(vers.basis.x[k], vers.basis.y[k], vers.basis.z[k], vers.origin[k]) * agrandi
			if k == 0: x.append(ligne)
			elif k == 1: y.append(ligne)
			else: z.append(ligne)
		var fumee := _fumees[i]
		fumee.visible = _montre and ouvertes[i] > 0.5
		if fumee.visible:
			fumee.global_position = _squelette.global_transform * ici.origin
			fumee.material_override.set_shader_parameter("temps", _temps)
	matiere.set_shader_parameter("vers_x", x)
	matiere.set_shader_parameter("vers_y", y)
	matiere.set_shader_parameter("vers_z", z)
	matiere.set_shader_parameter("ouvertes", ouvertes if _montre else Vector4.ZERO)


func _exit_tree() -> void:
	for peau: Variant in _peaux:
		if is_instance_valid(peau):
			for i in _peaux[peau].size():
				peau.set_surface_override_material(i, _peaux[peau][i])
	_peaux.clear()


# Quelques bouffées minces ; la nuée ne supporte aucune rotation, elle ne fait que suivre.
func _fumer(du_dragon: Dictionary, long_m: float, combien: int) -> MultiMeshInstance3D:
	var grains := PackedFloat32Array()
	for i in combien:
		Nuees.grain(grains, Vector3(randf_range(-0.3, 0.3), 0.05, randf_range(-0.3, 0.3)) * long_m, Vector3(randf_range(-0.15, 0.15), randf_range(0.5, 0.9), randf_range(-0.15, 0.15)),
			-1000.0 - FUMEE_S * (i + randf()) / combien, FUMEE_S * randf_range(0.8, 1.0), randf_range(0.35, 0.6), Vector3(0, 0.3, randf_range(-0.5, 0.5)), randf(), 1.1)
	var porte := Node3D.new()
	add_child(porte)
	var nuage := Nuees.nuee(porte, Nuees.FUMEE, Nuees.carre(), grains, {"teinte": Color(du_dragon["fumee"]), "lueur": Color(du_dragon["braise"]), "braise": 0.6, "boucle_s": FUMEE_S, "opacite": 0.35})
	nuage.top_level = true
	nuage.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 5, 4))
	nuage.visible = false
	return nuage


static func _vecteur(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])
