extends Node3D
## =============================================================================
## onde_dessin.gd — Ce qu'on voit de la rafale : les abris, l'onde, les débris
## =============================================================================
## Rien ici ne décide : onde.gd dit où est le front et où sont les murs.
##   les abris   le calme derrière chaque mur, en vert au sol, dès l'annonce
##   l'onde      une vague sombre à crête blanche (onde.gdshader)
##   les débris  pierres et paille emportées juste derrière le front

const Nuancier := preload("res://scripts/boss_final/air/onde.gdshader")
const HAUTEUR := 6.0
const CALME := Color(0.1, 0.85, 0.45)
const DEBRIS := 60
const TEINTES := [Color(0.72, 0.5, 0.18), Color(0.36, 0.36, 0.42), Color(0.5, 0.34, 0.2)]
## Coupe de la vague, de la traîne au pied : [recul en mètres, hauteur].
const PROFIL := [[-8.0, 0.02], [-5.0, 0.22], [-2.8, 0.55], [-1.3, 0.88], [-0.5, 1.0], [0.1, 0.94],
	[0.25, 0.7], [0.05, 0.35], [0.0, 0.0], [0.03, 0.0], [1.3, 0.0]]

var onde: Node3D  # onde.gd

var _vague: MeshInstance3D
var _abris: MeshInstance3D
var _debris: MultiMeshInstance3D
var _semis: Array[Dictionary] = []
var _matiere := ShaderMaterial.new()
var _calme := StandardMaterial3D.new()
var _fondu: Tween
var _front := -1.0  # négatif : pas d'onde


func _ready() -> void:
	_matiere.shader = Nuancier
	_matiere.render_priority = 1
	_matiere.set_shader_parameter("hauteur", HAUTEUR)
	_vague = _maille()
	_vague.material_override = _matiere
	_calme.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_calme.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_calme.cull_mode = BaseMaterial3D.CULL_DISABLED
	_calme.vertex_color_use_as_albedo = true
	_abris = _maille()
	_abris.material_override = _calme
	_semer_les_debris()
	cacher()


func montrer_les_abris(ruines: Node3D) -> void:
	_abris.mesh = _dessiner_les_abris(ruines)
	_vague.mesh = _dessiner_la_vague()
	_abris.visible = true
	_fondre(1.0, 0.4)


func partir() -> void:
	_front = 0.0
	_matiere.set_shader_parameter("vitesse", onde.vitesse)
	_vague.visible = true
	_debris.visible = true


## Le front est passé partout : la traîne finit sa course, puis plus rien.
func finir() -> void:
	_fondre(0.0, 0.8)


func cacher() -> void:
	_front = -1.0
	_vague.visible = false
	_debris.visible = false
	_abris.visible = false


func _process(delta: float) -> void:
	if _front < 0.0:
		return
	# Au-delà de sa portée, elle continue seule, le temps de disparaître.
	_front = onde.rayon if onde.en_route else _front + onde.vitesse * delta
	if _front > onde.portee + 14.0:
		cacher()
		return
	_matiere.set_shader_parameter("front", _front)
	_emporter_les_debris()


func _fondre(but: float, duree: float) -> void:
	if _fondu != null:
		_fondu.kill()
	_fondu = create_tween()
	_fondu.tween_property(_calme, "albedo_color:a", but, duree).from(1.0 - but)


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


# Derrière chaque mur, jusqu'au bord de l'îlot, avec un trait vif de chaque côté.
func _dessiner_les_abris(ruines: Node3D) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre: Vector3 = to_local(ruines.global_position) * Vector3(1, 0, 1)
	var limite: float = ruines.rayon - 0.3
	var vide := true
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
		_bande(st, gauche, droite, arret + 0.8, sortie, 0.45)
		if onde.arrets[posmod(i - 1, onde.SECTEURS)] >= onde.LOIN:
			_bande(st, gauche, gauche.lerp(droite, 0.25), arret + 0.8, sortie, 1.0)
		if onde.arrets[(i + 1) % onde.SECTEURS] >= onde.LOIN:
			_bande(st, gauche.lerp(droite, 0.75), droite, arret + 0.8, sortie, 1.0)
	return null if vide else st.commit()


func _bande(st: SurfaceTool, gauche: Vector3, droite: Vector3, pres: float, loin: float, force: float) -> void:
	var haut := Vector3.UP * (0.1 if force < 1.0 else 0.12)
	st.set_color(Color(CALME, force))
	for sommet: Vector3 in [gauche * pres, droite * pres, droite * loin, gauche * pres, droite * loin, gauche * loin]:
		st.add_vertex(sommet + haut)


# --- Les débris -----------------------------------------------------------------

func _semer_les_debris() -> void:
	var alea := RandomNumberGenerator.new()
	alea.seed = 3
	var forme := BoxMesh.new()
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	forme.material = matiere
	_debris = MultiMeshInstance3D.new()
	_debris.multimesh = MultiMesh.new()
	_debris.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_debris.multimesh.use_colors = true
	_debris.multimesh.mesh = forme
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
