extends Node3D
## =============================================================================
## armure_brisee.gd — L'armure du Sorcier vole en morceaux ; dessous, il n'est que du vide
## =============================================================================
## Rien que l'image. Créée par corps_sorcier.gd (briser_l_armure) ; à sa mort :
##     arracher("foudre")   l'esprit de la foudre sort, et emporte sa part de l'armure
##     avaler(0.5)          la sphère noire a déjà pris la moitié de ce qui reste
## Sa pose est figée, puis découpée dans un fil à part : aucun à-coup. Ensuite la carte
## graphique fait tout bouger (plaques.gdshaderinc). Réglages : « mort » de corps_sorcier.json.

const PLAQUES := preload("res://scripts/boss_final/sorcier/corps_plaques.gdshader")
const PAS_ENCORE := -1.0
const DEDANS_M := 0.012  # le vide, sous l'armure, à la taille du modèle

var _corps: Skeleton3D
var _reglages: Dictionary
var _siennes: Array[ShaderMaterial] = []      # les matières du corps et de son contour
var _mailles: Array[MeshInstance3D] = []      # ce qui casse
var _plaques: Array[ShaderMaterial] = []
var _teintes := {}                            # matière -> sa couleur d'avant
var _depuis := PackedFloat32Array()
# Sans écran (les tests), Godot ne sait pas figer une pose : tout se découpe dans celle de repos.
var _au_repos := DisplayServer.get_name() == "headless"
var _coeur := Vector3.ZERO                    # dans le repère du corps
var _coupees: Array = []
var _tache := -1
var _couleur: Tween


## [param siennes] : toutes les matières qui doivent suivre la sphère.
func preparer(corps: Skeleton3D, fiche: Dictionary, siennes: Array) -> void:
	_corps = corps
	_reglages = fiche["mort"]
	_siennes.assign(siennes)
	_depuis.resize(esprits().size())
	_depuis.fill(PAS_ENCORE)
	_coeur = _pose("chest")
	var a_couper := []
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		var combien := int(_reglages["morceaux"].get(maille.name, 0))
		if combien == 0:
			continue
		_mailles.append(maille)
		var figee: Mesh = maille.mesh if _au_repos else maille.bake_mesh_from_current_skeleton_pose()
		a_couper.append([figee.surface_get_arrays(0), combien])
	_tache = WorkerThreadPool.add_task(_decouper.bind(a_couper, _regions(), _coeur), true, "armure du Sorcier")


## Les esprits, dans l'ordre où ils sortent de lui.
func esprits() -> Array:
	return _reglages["regions"].keys()


## Cet esprit sort : sa part de l'armure s'envole, les fissures prennent sa couleur.
func arracher(esprit: String, couleur: Color) -> void:
	_montrer()
	_depuis[esprits().find(esprit)] = 0.0
	if _couleur != null:
		_couleur.kill()
	_couleur = create_tween()
	_couleur.tween_method(_teindre.bind(couleur), 1.0, 0.0, float(_reglages["couleur_s"]))


## [param part] : 0, la sphère s'ouvre ; 1, il ne reste rien.
func avaler(part: float) -> void:
	for matiere: ShaderMaterial in _siennes + _plaques:
		matiere.set_shader_parameter("avale", part)


## Le vent lui arrache sa cape : de 0 à 1.
func effilocher_la_cape(part: float) -> void:
	for maille: MeshInstance3D in _corps.find_children("cape", "MeshInstance3D", true, false):
		var matiere := maille.get_surface_override_material(0) as ShaderMaterial
		matiere.set_shader_parameter("bas", lerpf(float(_reglages["cape"][0]), float(_reglages["cape"][1]), part))
		if matiere.next_pass != null:
			matiere.next_pass.set_shader_parameter("bas", 9.0)
		maille.visible = part < 1.0


## Le milieu de sa poitrine, dans le monde.
func coeur() -> Vector3:
	return _corps.global_transform * _coeur


## D'où sort cet esprit, dans le monde : le milieu de sa part de l'armure.
func lieu(esprit: String) -> Vector3:
	var somme := Vector3.ZERO
	var os: Array = _reglages["regions"][esprit]
	for nom: String in os:
		somme += _pose(nom)
	return _corps.global_transform * (somme / os.size())


func _exit_tree() -> void:
	_attendre()


func _process(delta: float) -> void:
	for i in _depuis.size():
		if _depuis[i] >= 0.0:
			_depuis[i] += delta
	for matiere in _plaques:
		matiere.set_shader_parameter("depuis", _depuis)


func _teindre(part: float, couleur: Color) -> void:
	for matiere: ShaderMaterial in _teintes:
		matiere.set_shader_parameter("vif", (_teintes[matiere] as Color).lerp(couleur, part))


func _attendre() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1


# Les morceaux prennent la place de l'armure ; elle devient ce qu'il y avait dessous : du vide.
func _montrer() -> void:
	if not _plaques.is_empty():
		return
	_attendre()
	var flottants := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	for i in _mailles.size():
		var forme := ArrayMesh.new()
		forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _coupees[i], [], {},
			flottants << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | flottants << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		var dessous := _mailles[i].get_surface_override_material(0) as ShaderMaterial
		var matiere := dessous.duplicate() as ShaderMaterial
		matiere.shader = PLAQUES
		matiere.next_pass = null
		matiere.set_shader_parameter("vol_m", _reglages["vol_m"])
		var plaques := MeshInstance3D.new()
		plaques.mesh = forme
		plaques.material_override = matiere
		plaques.custom_aabb = AABB(_coeur, Vector3.ZERO).grow(4.0)
		add_child(plaques)
		_plaques.append(matiere)
		if _mailles[i].name == _reglages["dessous"]:
			dessous.set_shader_parameter("vide", 1.0)
			dessous.set_shader_parameter("retrait", DEDANS_M)
		else:
			_mailles[i].visible = false
	_coupees.clear()
	for nom: String in _reglages["caches"]:
		(_corps.find_child(nom, true, false) as MeshInstance3D).visible = false
	for matiere: ShaderMaterial in _siennes + _plaques:
		matiere.set_shader_parameter("foyer", _coeur)
		_teintes[matiere] = matiere.get_shader_parameter("vif")


func _pose(os: String) -> Vector3:
	return _place_de_l_os(_corps.find_bone(os))


func _place_de_l_os(os: int) -> Vector3:
	return (_corps.get_bone_global_rest(os) if _au_repos else _corps.get_bone_global_pose(os)).origin


# Pour chaque esprit, les os de sa part : [début, fin].
func _regions() -> Array:
	var regions := []
	for esprit: String in esprits():
		var os_siens := []
		for nom: String in _reglages["regions"][esprit]:
			var os := _corps.find_bone(nom)
			var suite := _corps.get_bone_children(os)
			var debut := _place_de_l_os(os)
			os_siens.append([debut, _place_de_l_os(suite[0]) if not suite.is_empty() else debut])
		regions.append(os_siens)
	return regions


# --- Le découpage, dans un fil : rien ici ne touche à la scène ---------------------------

func _decouper(a_couper: Array, regions: Array, milieu: Vector3) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	for piece: Array in a_couper:
		_coupees.append(casser(piece[0], piece[1], regions, milieu, hasard))


## Une maille en [param combien] morceaux aux bords irréguliers : chaque triangle va au germe
## le plus proche. Chaque morceau appartient à l'esprit dont les os sont les plus près.
static func casser(maille: Array, combien: int, regions: Array, milieu: Vector3, hasard: RandomNumberGenerator) -> Array:
	var points: PackedVector3Array = maille[Mesh.ARRAY_VERTEX]
	var rangs: PackedInt32Array = maille[Mesh.ARRAY_INDEX]
	@warning_ignore("integer_division")
	var triangles := rangs.size() / 3
	var germes := _germes(points, rangs, combien, hasard)
	var a_qui := PackedInt32Array()
	var sommes := PackedVector3Array()
	var combien_de := PackedInt32Array()
	sommes.resize(combien)
	combien_de.resize(combien)
	for t in triangles:
		var centre := (points[rangs[t * 3]] + points[rangs[t * 3 + 1]] + points[rangs[t * 3 + 2]]) / 3.0
		var lui := 0
		var mieux := INF
		for g in combien:
			var ecart := centre.distance_squared_to(germes[g])
			if ecart < mieux:
				mieux = ecart
				lui = g
		a_qui.append(lui)
		sommes[lui] += centre
		combien_de[lui] += 1
	var milieux := PackedFloat32Array()
	var departs := PackedFloat32Array()
	for g in combien:
		var centre := sommes[g] / maxi(combien_de[g], 1)
		var vers := (centre - milieu).normalized() + Vector3(hasard.randf_range(-1, 1), hasard.randf_range(-0.4, 1), hasard.randf_range(-1, 1)) * 0.45
		milieux.append_array([centre.x, centre.y, centre.z, hasard.randf()])
		vers = vers.normalized()
		departs.append_array([vers.x, vers.y, vers.z, _le_plus_pres(centre, regions)])
	return _recoller(maille, a_qui, milieux, departs)


# Des points de la maille, loin les uns des autres.
static func _germes(points: PackedVector3Array, rangs: PackedInt32Array, combien: int, hasard: RandomNumberGenerator) -> PackedVector3Array:
	var germes := PackedVector3Array()
	for i in combien:
		var choisi := Vector3.ZERO
		var loin := -1.0
		for essai in 6:
			var ici := points[rangs[hasard.randi() % rangs.size()]]
			var ecart := INF
			for germe in germes:
				ecart = minf(ecart, ici.distance_squared_to(germe))
			if ecart > loin:
				loin = ecart
				choisi = ici
		germes.append(choisi)
	return germes


static func _le_plus_pres(point: Vector3, regions: Array) -> float:
	var mieux := INF
	var lui := 0
	for i in regions.size():
		for os: Array in regions[i]:
			var ecart := point.distance_to(Geometry3D.get_closest_point_to_segment(point, os[0], os[1]))
			if ecart < mieux:
				mieux = ecart
				lui = i
	return lui


# La même maille, où deux morceaux ne partagent plus aucun sommet.
static func _recoller(maille: Array, a_qui: PackedInt32Array, milieux: PackedFloat32Array, departs: PackedFloat32Array) -> Array:
	var rangs: PackedInt32Array = maille[Mesh.ARRAY_INDEX]
	var gardes := PackedInt32Array()       # nouveau sommet -> l'ancien
	var nouveaux := PackedInt32Array()
	var connus := {}
	var un := PackedFloat32Array()
	var deux := PackedFloat32Array()
	for i in rangs.size():
		@warning_ignore("integer_division")
		var lui := a_qui[i / 3]
		var cle := Vector2i(rangs[i], lui)
		if not connus.has(cle):
			connus[cle] = gardes.size()
			gardes.append(rangs[i])
			un.append_array(milieux.slice(lui * 4, lui * 4 + 4))
			deux.append_array(departs.slice(lui * 4, lui * 4 + 4))
		nouveaux.append(connus[cle])
	var rendu := []
	rendu.resize(Mesh.ARRAY_MAX)
	for quoi in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if maille[quoi] == null:
			continue
		var pris: Variant = maille[quoi].duplicate()
		pris.resize(gardes.size())
		for i in gardes.size():
			pris[i] = maille[quoi][gardes[i]]
		rendu[quoi] = pris
	if maille[Mesh.ARRAY_TANGENT] != null:
		var tangentes := PackedFloat32Array()
		for ancien in gardes:
			tangentes.append_array(maille[Mesh.ARRAY_TANGENT].slice(ancien * 4, ancien * 4 + 4))
		rendu[Mesh.ARRAY_TANGENT] = tangentes
	rendu[Mesh.ARRAY_CUSTOM0] = un
	rendu[Mesh.ARRAY_CUSTOM1] = deux
	rendu[Mesh.ARRAY_INDEX] = nouveaux
	return rendu
