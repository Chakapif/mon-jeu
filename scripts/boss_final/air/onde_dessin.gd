extends Node3D
## =============================================================================
## onde_dessin.gd — Ce qu'on voit de la rafale : le vent, les abris, l'onde, les débris
## =============================================================================
## Rien ici ne décide : onde.gd dit où est le front et où sont les murs.
##   le vent     dès l'annonce, la poussière file sur tout le sol, coupée net aux abris
##   les abris   le calme derrière chaque mur : la poussière y est immobile, au sol et en l'air
##   les murs    ils vibrent sous le vent, et encaissent quand l'onde les frappe
##   l'onde      de longues traînées de poussière transparentes, couchées dans le sens du vent
##               (traines_du_front.gdshader), un rouleau bas au ras du sol (onde.gdshader) et
##               des bouffées qui roulent (poussiere_du_front.gdshader) : jamais une paroi
##   les débris  pierres et paille emportées juste derrière le front

const Nuancier := preload("res://scripts/boss_final/air/onde.gdshader")
const VENT := preload("res://scripts/boss_final/air/vent_au_sol.gdshader")
const TRAITS := preload("res://scripts/boss_final/air/traits_de_vent.gdshader")
const CALME := preload("res://scripts/boss_final/air/calme.gdshader")
const BOUFFEES := preload("res://scripts/boss_final/air/poussiere_du_front.gdshader")
const FILEES := preload("res://scripts/boss_final/air/traines_du_front.gdshader")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const HAUTEUR := 6.0
const FILETS := 260       # traits de vent dans l'air
const GRAINS := 26        # poussières qui retombent, par abri
const CONTRE := 3         # secteurs où la poussière s'épaissit contre un abri
const AU_SOL := 0.09
const DEBRIS := 150
const NUEES := 170        # bouffées le long du front
const TRAINES := 240      # traînées emportées par le front
const TREMBLE_M := 0.012  # un mur sous le vent
const ENCAISSE_M := 0.07  # et quand l'onde le frappe
const TEINTES := [Color(0.42, 0.36, 0.25), Color(0.30, 0.30, 0.32), Color(0.34, 0.27, 0.2)]
## Coupe de la vague, de la traîne au pied : [recul en mètres, hauteur].
const PROFIL := [[-8.0, 0.02], [-5.0, 0.22], [-2.8, 0.55], [-1.3, 0.88], [-0.5, 1.0], [0.1, 0.94],
	[0.25, 0.7], [0.05, 0.35], [0.0, 0.0], [0.03, 0.0], [1.3, 0.0]]

var onde: Node3D  # onde.gd

var _vague: MeshInstance3D
var _abris: MeshInstance3D
var _vent: MeshInstance3D
var _traits: MultiMeshInstance3D
var _grains: MultiMeshInstance3D
var _debris: MultiMeshInstance3D
var _nuees: MultiMeshInstance3D
var _filees: MultiMeshInstance3D
var _semis: Array[Dictionary] = []
var _matiere := ShaderMaterial.new()
var _airs: Array[ShaderMaterial] = []  # le vent, ses traits, la poussière posée, celle qui retombe
var _fondu: Tween
var _murs: Node3D       # leur maillage seulement : ce qui arrête le vent et le héros ne bouge pas
var _souffle := 0.0     # force du vent, de 0 à 1
var _au_mur := INF      # distance du premier mur
var _front := -1.0  # négatif : pas d'onde


func _ready() -> void:
	_matiere.shader = Nuancier
	_matiere.render_priority = 1
	_matiere.set_shader_parameter("hauteur", HAUTEUR)
	_matiere.set_shader_parameter("bruit", BRUIT)
	_vague = _maille()
	_vague.material_override = _matiere
	for nuancier: Shader in [VENT, TRAITS, CALME, CALME]:
		var air := ShaderMaterial.new()
		air.shader = nuancier
		air.set_shader_parameter("bruit", BRUIT)
		_airs.append(air)
	_airs[3].set_shader_parameter("grains", true)
	_vent = _maille()
	_vent.material_override = _airs[0]
	_abris = _maille()
	_abris.material_override = _airs[2]
	var ruban := PlaneMesh.new()  # à plat, long de 1 : UV.x va du bout à la tête
	ruban.subdivide_width = 14
	_traits = _nouveau_semis(ruban, _airs[1])
	_grains = _nouveau_semis(QuadMesh.new(), _airs[3])
	var nuee := ShaderMaterial.new()
	nuee.shader = BOUFFEES
	nuee.render_priority = 2
	nuee.set_shader_parameter("planche", FUMEE)
	nuee.set_shader_parameter("hauteur", HAUTEUR)
	_nuees = _nouveau_semis(QuadMesh.new(), nuee)
	var filee := ShaderMaterial.new()
	filee.shader = FILEES
	filee.render_priority = 2
	filee.set_shader_parameter("bruit", BRUIT)
	filee.set_shader_parameter("hauteur", HAUTEUR)
	_filees = _nouveau_semis(ruban, filee)
	_semer_les_debris()
	cacher()


func montrer_les_abris(ruines: Node3D) -> void:
	_abris.mesh = _dessiner_les_abris(ruines)
	_vent.mesh = _dessiner_le_vent()
	_vague.mesh = _dessiner_la_vague()
	_airs[0].set_shader_parameter("ilots", _ou_sont_les_ilots(ruines.get_parent()))
	_airs[1].set_shader_parameter("portee", onde.portee)
	_semer_les_traits()
	_semer_les_nuees()
	for noeud: Node3D in [_abris, _vent, _traits, _grains]:
		noeud.visible = true
	_murs = ruines.get_node_or_null("Murs")
	if _murs != null:
		_murs.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_au_mur = Array(onde.arrets).min()
	_fondre(1.0, 0.25)


func partir() -> void:
	_front = 0.0
	_matiere.set_shader_parameter("vitesse", onde.vitesse)
	for semis: MultiMeshInstance3D in [_nuees, _filees]:
		semis.material_override.set_shader_parameter("vitesse", onde.vitesse)
		semis.visible = true
	_vague.visible = true
	_debris.visible = true


## Le front est passé partout : la traîne finit sa course, puis plus rien.
func finir() -> void:
	_fondre(0.0, 0.8)


func cacher() -> void:
	_front = -1.0
	_vague.visible = false
	_nuees.visible = false
	_filees.visible = false
	_debris.visible = false
	for noeud: Node3D in [_abris, _vent, _traits, _grains]:
		noeud.visible = false
	if _fondu != null:
		_fondu.kill()
	_souffle = 0.0
	_trembler()


func _process(delta: float) -> void:
	_trembler()
	if _front < 0.0:
		return
	# Au-delà de sa portée, elle continue seule, le temps de disparaître.
	_front = onde.rayon if onde.en_route else _front + onde.vitesse * delta
	if _front > onde.portee + 14.0:
		cacher()
		return
	_matiere.set_shader_parameter("front", _front)
	for semis: MultiMeshInstance3D in [_nuees, _filees]:
		semis.material_override.set_shader_parameter("front", _front)
	_emporter_les_debris()


func _fondre(but: float, duree: float) -> void:
	if _fondu != null:
		_fondu.kill()
	_fondu = create_tween()
	_fondu.tween_method(func(force: float) -> void:
		_souffle = force
		for air in _airs:
			air.set_shader_parameter("force", force), 1.0 - but, but, duree)


func _trembler() -> void:
	if not is_instance_valid(_murs):
		return
	var force := _souffle * TREMBLE_M
	if _front > _au_mur:
		force += ENCAISSE_M * exp(-(_front - _au_mur) / float(onde.vitesse) * 5.0)
	var t := Time.get_ticks_msec() * 0.001
	_murs.position = Vector3(sin(t * 71.0), 0.0, sin(t * 59.0 + 1.0)) * force


func _maille() -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(noeud)
	return noeud


# Un anneau de secteurs indépendants : chacun s'arrête contre son mur.
func _dessiner_la_vague() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in onde.SECTEURS:
		for k in PROFIL.size() - 1:
			for coin: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var ou: Array = PROFIL[k + coin[1]]
				var angle: float = TAU * (i + coin[0]) / onde.SECTEURS
				st.set_uv(Vector2(ou[0], float(k + coin[1]) / (PROFIL.size() - 1)))
				st.set_uv2(Vector2(onde.arrets[i], angle))
				st.add_vertex(Vector3(cos(angle), ou[1], sin(angle)))
	var maille := st.commit()
	var bord: float = onde.portee + 16.0
	maille.custom_aabb = AABB(Vector3(-bord, -1.0, -bord), Vector3(bord * 2.0, HAUTEUR * 3.0, bord * 2.0))
	return maille


# Tout le sol que le vent balaie : chaque secteur s'arrête contre son mur.
func _dessiner_le_vent() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in onde.SECTEURS:
		var loin: float = minf(onde.arrets[i] - 0.3, onde.portee)
		var bords := _contre_un_abri(i)
		for coin: Array in [[0, 3.0], [1, 3.0], [1, loin], [0, 3.0], [1, loin], [0, loin]]:
			st.set_uv(bords[coin[0]])
			st.add_vertex(onde.direction(i - 0.5 + coin[0]) * coin[1] + Vector3.UP * AU_SOL)
	return st.commit()


# Les deux côtés de ce secteur : 1 contre un abri, puis de moins en moins ; et où il commence.
func _contre_un_abri(secteur: int) -> Array:
	var ici: float = onde.arrets[secteur]
	if ici < onde.LOIN:
		return [Vector2(1.0, ici - 1.0), Vector2(1.0, ici - 1.0)]  # au pied du mur, elle s'entasse
	var forces := [0.0, 0.0]
	var ou: float = onde.LOIN
	for cote in 2:
		for n in range(1, CONTRE + 1):
			var arret: float = onde.arrets[posmod(secteur + n * (cote * 2 - 1), onde.SECTEURS)]
			if arret < onde.LOIN:
				forces[cote] = maxf(forces[cote], 1.0 - float(n - 1) / CONTRE)
				forces[1 - cote] = maxf(forces[1 - cote], 1.0 - float(n) / CONTRE)
				ou = minf(ou, arret)
				break
	return [Vector2(forces[0], ou), Vector2(forces[1], ou)]


func _ou_sont_les_ilots(manege: Node) -> PackedVector3Array:
	var ronds := PackedVector3Array()
	for ilot in manege.get_children().filter(func(n: Node) -> bool: return "usage" in n and "present" in n):
		var la := to_local(ilot.global_position)
		ronds.append(Vector3(la.x, la.z, ilot.rayon if ilot.present else 0.0))
	ronds.resize(3)
	return ronds


# Derrière chaque mur, jusqu'au bord de l'îlot. Des poussières y retombent.
func _dessiner_les_abris(ruines: Node3D) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre: Vector3 = to_local(ruines.global_position) * Vector3(1, 0, 1)
	var limite: float = ruines.rayon - 0.3
	var vide := true
	var places := []
	for i: int in onde.SECTEURS:
		var arret: float = onde.arrets[i]
		var vers: Vector3 = onde.direction(i)
		var loin := vers.dot(centre)
		var sortie := loin + sqrt(maxf(limite * limite - (centre.length_squared() - loin * loin), 0.0))
		if arret >= onde.LOIN or sortie <= arret + 1.0:
			continue
		vide = false
		var gauche: Vector3 = onde.direction(i - 0.5)
		var droite: Vector3 = onde.direction(i + 0.5)
		for coin: Vector3 in [gauche * arret, droite * arret, droite * sortie, gauche * arret, droite * sortie, gauche * sortie]:
			st.add_vertex(coin + Vector3.UP * AU_SOL)
		places.append([vers, arret + 0.6, sortie])
	var semis := _grains.multimesh
	semis.instance_count = 0 if vide else GRAINS * maxi(onde.abris().size(), 1)
	for n in semis.instance_count:
		var ou: Array = places.pick_random()
		semis.set_instance_transform(n, Transform3D(Basis.IDENTITY, ou[0] * randf_range(ou[1], ou[2])))
		semis.set_instance_custom_data(n, Color(randf(), randf(), randf(), randf()))
	return null if vide else st.commit()


func _semer_les_traits() -> void:
	var semis := _traits.multimesh
	semis.instance_count = FILETS
	for n in FILETS:
		var secteur := randi() % int(onde.SECTEURS)
		semis.set_instance_transform(n, Transform3D.IDENTITY)
		semis.set_instance_custom_data(n, Color(TAU * (secteur + randf()) / onde.SECTEURS, onde.arrets[secteur], randf(), randf()))
	_traits.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(onde.portee + 4.0)


func _semer_les_nuees() -> void:
	for quoi: Array in [[_nuees, NUEES], [_filees, TRAINES]]:
		var noeud: MultiMeshInstance3D = quoi[0]
		noeud.material_override.set_shader_parameter("portee", onde.portee)
		noeud.multimesh.instance_count = quoi[1]
		for n: int in quoi[1]:
			var angle := TAU * (n + randf()) / int(quoi[1])
			var secteur := int(angle / TAU * onde.SECTEURS) % int(onde.SECTEURS)
			noeud.multimesh.set_instance_transform(n, Transform3D.IDENTITY)
			noeud.multimesh.set_instance_custom_data(n, Color(angle, onde.arrets[secteur], randf(), randf()))
		noeud.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(onde.portee + 16.0)


func _nouveau_semis(forme: Mesh, matiere: Material) -> MultiMeshInstance3D:
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = MultiMesh.new()
	noeud.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	noeud.multimesh.use_custom_data = true
	noeud.multimesh.mesh = forme
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.extra_cull_margin = 4.0
	# Resemés à chaque rafale : interpolés, ils glisseraient de l'ancienne place à la nouvelle.
	noeud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(noeud)
	return noeud


# --- Les débris -----------------------------------------------------------------

func _semer_les_debris() -> void:
	var alea := RandomNumberGenerator.new()
	alea.seed = 3
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.roughness = 1.0
	_debris = MultiMeshInstance3D.new()
	_debris.multimesh = MultiMesh.new()
	_debris.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_debris.multimesh.use_colors = true
	_debris.multimesh.mesh = Roche.bloc(1)
	_debris.material_override = matiere
	_debris.multimesh.instance_count = DEBRIS
	_debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Placés à chaque image, pas à chaque pas de la physique.
	_debris.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_debris)
	for i in DEBRIS:
		_debris.multimesh.set_instance_color(i, TEINTES[i % TEINTES.size()])
		_semis.append({"rang": alea.randi_range(0, 179), "recul": alea.randf_range(-3.0, 0.8),
			"haut": alea.randf_range(0.3, 4.5), "tour": alea.randf_range(3.0, 9.0),
			"taille": Vector3(alea.randf_range(0.15, 0.5), alea.randf_range(0.08, 0.3), alea.randf_range(0.2, 0.6))})


func _emporter_les_debris() -> void:
	for i in DEBRIS:
		var brin: Dictionary = _semis[i]
		var arret: float = onde.arrets[brin["rang"]]
		var age := maxf(_front - arret, 0.0) / float(onde.vitesse)
		var place: Vector3 = onde.direction(brin["rang"]) * maxf(minf(_front, arret - 0.5) + brin["recul"], 0.0)
		# Contre un mur, ils retombent.
		place.y = maxf(brin["haut"] - 9.0 * age * age, 0.15)
		var base := Basis(Vector3(1.0, 0.6, 0.3).normalized(), brin["tour"] * (_front / float(onde.vitesse) - age))
		_debris.multimesh.set_instance_transform(i, Transform3D(base.scaled(brin["taille"]), place))
