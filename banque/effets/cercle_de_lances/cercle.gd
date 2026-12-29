extends Node3D
## =============================================================================
## cercle.gd — Le cercle de lances basses qui se referme : on le saute
## =============================================================================
## Il suit le joueur, donc rien n'est posé au sol d'avance. Purement visuel : l'attaque
## donne sa hauteur et son épaisseur, et un trait vif montre par-dessus quoi passer.
##
##     effet.annoncer(rayon, hauteur, epaisseur)
##     effet.suivre(centre, rayon)   # à chaque image
##     effet.annuler()               # au coup, ou s'il est coupé

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const LANCE := preload("res://scripts/effets_zone/lance_basse.gdshader")
const VOILE := preload("res://scripts/effets_zone/cercle.gdshader")
const PARUTION_S := 0.3

var _matieres: Array[ShaderMaterial] = []
var _age := 0.0
static var _voile: ArrayMesh


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	top_level = true


func annoncer(rayon: float, hauteur: float, epaisseur: float) -> void:
	var fiche := EffetZone._lire("cercle")
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = Roche.pic(5, 1)
	semis.instance_count = int(fiche["nombre"])
	for i in semis.instance_count:
		semis.set_instance_transform(i, Transform3D.IDENTITY)
		semis.set_instance_custom_data(i, Color((i + randf_range(-0.35, 0.35)) / semis.instance_count,
			randf_range(-1.0, 1.0), randf(), fposmod(i * 0.618034, 1.0)))
	var foret := MultiMeshInstance3D.new()
	foret.multimesh = semis
	var voile := MeshInstance3D.new()
	voile.mesh = _bandes()
	for noeud: GeometryInstance3D in [foret, voile]:
		var matiere := ShaderMaterial.new()
		matiere.shader = LANCE if noeud == foret else VOILE
		for nom in ["couleur", "clair", "magie", "roche"]:
			matiere.set_shader_parameter(nom, Color(fiche[nom]))
		matiere.set_shader_parameter("bruit", EffetZone.BRUIT)
		matiere.set_shader_parameter("rayon_max", rayon)
		matiere.set_shader_parameter("hauteur", hauteur)
		matiere.set_shader_parameter("epaisseur", epaisseur)
		noeud.material_override = matiere
		noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		noeud.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(rayon + 1.0)
		add_child(noeud)
		_matieres.append(matiere)
	suivre(global_position, rayon)


func suivre(centre: Vector3, rayon: float) -> void:
	global_position = centre
	for matiere in _matieres:
		matiere.set_shader_parameter("rayon", rayon)
		matiere.set_shader_parameter("force", clampf(_age / PARUTION_S, 0.0, 1.0))


func annuler() -> void:
	queue_free()


func _process(delta: float) -> void:
	_age += delta


# Deux rubans fermés : l'un debout, l'autre à plat. Le shader les met à la bonne taille.
static func _bandes() -> ArrayMesh:
	if _voile != null:
		return _voile
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for au_sol in [0.0, 1.0]:
		for i in 96:
			for coin: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
				outil.set_uv(Vector2((i + coin.x) / 96.0, coin.y))
				outil.set_uv2(Vector2(au_sol, 0.0))
				outil.add_vertex(Vector3.ZERO)
	_voile = outil.commit()
	return _voile
