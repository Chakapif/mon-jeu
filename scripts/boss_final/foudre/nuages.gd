extends Node3D
## =============================================================================
## nuages.gd — L'orage autour de l'arène : la mer de nuages, ses lambeaux et la pluie
## =============================================================================
## La mer est une vraie surface bosselée : elle passe sous l'arène, cache la carte, et les
## pics en sortent. Le tonnerre de la mort de l'Élémentaire les chasse (souffler).
## monde/monde_foudre.gd leur dit d'où vient la lueur d'un éclair lointain (eclairer).

const MER := preload("res://scripts/boss_final/foudre/monde/mer_de_nuages.gdshader")
const LAMBEAUX := preload("res://scripts/boss_final/foudre/monde/lambeaux.gdshader")
const PLUIE := preload("res://scripts/boss_final/foudre/monde/pluie.gdshader")
const BRUIT := preload("res://assets/boss_final/monde/bruit.webp")
const Ambiance := preload("res://scripts/ambiance.gd")
const AVANT_TOUT := -20  # sous les cercles et les cases, transparents aussi

var _r: Dictionary = ReglagesBossFinal.lire("monde_foudre")
var _mer: ShaderMaterial
var _nappe: MeshInstance3D
var _lambeaux: ShaderMaterial
var _pluie: ShaderMaterial
var _sous_la_pluie: MultiMeshInstance3D


func _ready() -> void:
	_poser_la_mer()
	_poser_les_lambeaux()
	_faire_pleuvoir()


## Un éclair, très loin : [param ou] il est, et sa [param force], de 0 à 1.
func eclairer(ou: Vector3, force: float) -> void:
	_mer.set_shader_parameter("eclair", Vector4(ou.x, ou.y, ou.z, force))
	_lambeaux.set_shader_parameter("eclat", force)
	_pluie.set_shader_parameter("eclat", force)


## Ils s'éloignent et se dissipent en [param duree] secondes : le ciel est dégagé.
func souffler(duree: float) -> void:
	_sous_la_pluie.hide()
	# La mer de nuages reste, plus bas, sous les étoiles : sans elle, on verrait le pied des pics.
	_nappe.reparent(get_parent())
	create_tween().tween_property(_nappe, "position:y", _nappe.position.y - 4.0, duree * 2.0).set_ease(Tween.EASE_OUT)
	var souffle := create_tween()
	souffle.tween_property(self, "scale", Vector3(1.6, 1.0, 1.6), duree).set_ease(Tween.EASE_OUT)
	souffle.parallel().tween_method(func(part: float) -> void:
		_lambeaux.set_shader_parameter("densite", part), 1.0, 0.0, duree)
	souffle.tween_callback(hide)


func _matiere(shader: Shader, rang: int) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = shader
	matiere.render_priority = AVANT_TOUT + rang
	for nom: String in ["sombre", "clair", "horizon", "lueur"]:
		matiere.set_shader_parameter(nom, Color(str(_r["mer"][nom])))
	return matiere


# Des anneaux serrés au milieu, larges au loin.
func _poser_la_mer() -> void:
	var fin := float(_r["mer"]["rayon_m"])
	var tours := 46
	var cotes := 96
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tours + 1:
		var r := fin * pow(float(i) / tours, 1.5)
		for j in cotes + 1:
			var angle := float(j % cotes) / cotes * TAU
			outil.set_normal(Vector3.UP)
			outil.add_vertex(Vector3(sin(angle) * r, 0.0, cos(angle) * r))
	for i in tours:
		for j in cotes:
			var a := i * (cotes + 1) + j
			var b := a + cotes + 1
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				outil.add_index(k)
	_mer = _matiere(MER, 0)
	_mer.set_shader_parameter("bruit", BRUIT)
	_mer.set_shader_parameter("fin_m", fin)
	_mer.set_shader_parameter("vagues_m", float(_r["mer"]["vagues_m"]))
	_mer.set_shader_parameter("profonde", float(_r["mer"]["profonde"]))
	_mer.set_shader_parameter("vers_jour", Ambiance.direction(float(_r["jour"]["azimut_deg"]), float(_r["jour"]["hauteur_deg"])))
	_nappe = MeshInstance3D.new()
	_nappe.name = "Mer"
	_nappe.mesh = outil.commit()
	_nappe.material_override = _mer
	_nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nappe.position.y = float(_r["mer"]["hauteur_m"])
	_nappe.extra_cull_margin = 20.0
	add_child(_nappe)


# Entre les pics, autour du sanctuaire et sous lui.
func _poser_les_lambeaux() -> void:
	var fiche: Dictionary = _r["lambeaux"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 12
	_lambeaux = _matiere(LAMBEAUX, 1)
	_lambeaux.set_shader_parameter("bruit", BRUIT)
	_lambeaux.set_shader_parameter("opacite", float(fiche["opacite"]))
	_lambeaux.set_shader_parameter("teinte", Color(str(fiche["teinte"])))
	var lot := _lot(int(fiche["nombre"]), hasard)
	for i in lot.instance_count:
		var angle := (i + hasard.randf()) / lot.instance_count * TAU
		var loin := lerpf(float(fiche["de_m"]), float(fiche["a_m"]), hasard.randf())
		lot.set_instance_transform(i, Transform3D(Basis.IDENTITY,
			Vector3(sin(angle) * loin, lerpf(float(fiche["bas_m"]), float(fiche["haut_m"]), hasard.randf()), cos(angle) * loin)))
	_poser_le_lot("Lambeaux", lot, _lambeaux)


func _faire_pleuvoir() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 4
	_pluie = _matiere(PLUIE, 2)
	_pluie.set_shader_parameter("opacite", float(_r["pluie"]["opacite"]))
	_sous_la_pluie = _poser_le_lot("Pluie", _lot(int(_r["pluie"]["nombre"]), hasard), _pluie)


func _lot(nombre: int, hasard: RandomNumberGenerator) -> MultiMesh:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE
	var lot := MultiMesh.new()
	lot.transform_format = MultiMesh.TRANSFORM_3D
	lot.use_custom_data = true
	lot.mesh = carre
	lot.instance_count = nombre
	for i in nombre:
		lot.set_instance_transform(i, Transform3D.IDENTITY)
		lot.set_instance_custom_data(i, Color(hasard.randf(), hasard.randf(), hasard.randf(), hasard.randf()))
	return lot


# Leur shader les déplace : la boîte dit où ils peuvent être.
func _poser_le_lot(nom: String, lot: MultiMesh, matiere: Material) -> MultiMeshInstance3D:
	var noeud := MultiMeshInstance3D.new()
	noeud.name = nom
	noeud.multimesh = lot
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-220, -60, -220), Vector3(440, 160, 440))
	add_child(noeud)
	return noeud
