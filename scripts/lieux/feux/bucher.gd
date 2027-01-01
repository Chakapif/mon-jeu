extends Node3D
## =============================================================================
## bucher.gd — Un bûcher d'alarme au sommet d'une colline : du bois, un feu, sa fumée
## =============================================================================
## Une torche allumée posée contre lui assez longtemps, et il prend. Sa fumée se voit de
## toute la carte : c'est elle qui dit où en est la chaîne (feux.gd).

const Flamme := preload("res://scripts/lieux/flamme.gd")
const PLANCHE := preload("res://scripts/beaux_sorts/planche.gdshader")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const COLONNE := preload("res://scripts/lieux/feux/colonne.gdshader")
const TRONC := "res://assets/nature/tronc_fin.glb"
const Calques := preload("res://scripts/calques.gd")
const HAUT := 1.5       # m : le dessus du tas
const LONG := 3.04      # m : le tronc du modèle
## Au-delà, le tas n'est plus que de simples rondins, sans ombre : 260 triangles, pas 3 400.
const DETAIL_M := 45.0
const FLAMME := 3.4     # la taille du grand feu
const COLONNE_M := Vector2(20.0, 60.0)
## La petite fumée ne sert que de près ; au-delà, la colonne la remplace.
const FUMEE_M := 34.0

var allume := false
## De 0 à 1 : où en est le bois qu'on allume.
var prise := 0.0
## Ceux qui tiennent ce sommet. Un mort finit par disparaître : à lire avec is_instance_valid().
var gardes := []
## Secondes depuis qu'il a pris.
var depuis := 0.0
## À poser avant de l'ajouter à la scène : un brasero, plus bas, sans fumée ni colonne.
var petit := false

var _flamme: Node3D
var _amorce: Node3D     # la petite flamme du bois qui prend
var _invite: Label3D    # quoi faire, la torche en main
var _fumee := CPUParticles3D.new()
var _colonne := MeshInstance3D.new()
var _force := 0.0      # celle de la colonne
var _change: Tween
static var _bois: StandardMaterial3D
static var _gris: ShaderMaterial


func _ready() -> void:
	_empiler()
	if petit:
		scale = Vector3.ONE * 0.45
	_flamme = Flamme.poser(self, Vector3.UP * HAUT * 0.75, FLAMME, 17.0)
	_flamme.energie = 2.6
	_amorce = Flamme.poser(self, Vector3(0.55, 0.35, 0.0), 0.7, 5.0)
	_monter_la_fumee()
	_dresser_la_colonne()
	eteindre(0.0)
	_amorce.eteindre(0.0)


func allumer(duree := 1.2) -> void:
	allume = true
	inviter("")
	prise = 0.0
	_flamme.allumer(duree)
	_amorce.eteindre(0.6)
	_fumee.emitting = not petit
	_vers(1.0, duree * 2.0)


func eteindre(duree := 0.8) -> void:
	allume = false
	prise = 0.0
	_flamme.eteindre(duree)
	_fumee.emitting = false
	_vers(0.0, duree * 2.0)


## Une ligne au-dessus du bois ; "" : rien. Aucune touche dedans : il suffit d'approcher la torche.
func inviter(texte: String) -> void:
	if _invite == null:
		if texte == "":
			return
		_invite = Label3D.new()
		_invite.name = "Invite"
		_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_invite.pixel_size = 0.001  # la même taille à l'écran de loin comme de près (enclume.gd)
		_invite.fixed_size = true
		_invite.no_depth_test = true
		_invite.font_size = 32
		_invite.outline_size = 8
		_invite.position.y = HAUT + 0.5
		add_child(_invite)
	_invite.text = texte
	_invite.visible = texte != ""


## Le bois prend tant que la torche est contre lui, et refroidit sinon, à cette part de la
## même allure. Vrai : il est pris.
func chauffer(delta: float, duree: float, dessus: bool, refroidit: float) -> bool:
	prise = clampf(prise + (delta / duree if dessus else -delta / duree * refroidit), 0.0, 1.0)
	if (prise > 0.05) != _amorce.allumee:
		if prise > 0.05:
			_amorce.allumer(0.3)
		else:
			_amorce.eteindre(0.3)
	_amorce.scale = Vector3.ONE * lerpf(0.7, 2.2, prise)  # on voit où il en est
	return prise >= 1.0


# --- L'image ---------------------------------------------------------------------------------

# Trois perches en faisceau, un tas de bois croisé dessous. Un seul modèle, un seul dessin.
func _empiler() -> void:
	var places: Array[Transform3D] = []
	for i in 3:
		var tour := Basis(Vector3.UP, TAU * i / 3.0 + 0.4)
		places.append(_tronc(tour * Vector3(1.15, 0.0, 0.0), tour * Vector3(-0.22, 3.5, 0.12), 0.75))
	for etage in 5:
		for cote: float in [-1.0, 1.0]:
			var tour := Basis(Vector3.UP, (PI / 2.0 if etage % 2 == 0 else 0.0) + 0.12 * etage * cote)
			var large := 0.42 - etage * 0.05
			var y := 0.12 + etage * 0.26
			places.append(_tronc(tour * Vector3(-0.85 + etage * 0.06, y, cote * large), tour * Vector3(0.85 - etage * 0.06, y, cote * large), 1.0))
	var source: Node = (load(TRONC) as PackedScene).instantiate()
	var tronc := (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	source.free()
	_semer("Tas", tronc, places).visibility_range_end = DETAIL_M
	var rondin := CylinderMesh.new()
	rondin.height = LONG
	rondin.top_radius = tronc.get_aabb().size.y * 0.42
	rondin.bottom_radius = tronc.get_aabb().size.y * 0.5
	rondin.radial_segments = 5
	rondin.rings = 0
	var couche := Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3.ZERO)  # debout chez Godot
	var loin := _semer("TasDeLoin", rondin, places.map(func(p: Transform3D) -> Transform3D: return p * couche))
	loin.visibility_range_begin = DETAIL_M
	loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Comme un arbre : on s'y heurte, et ce n'est pas du sol.
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.ARBRES
	corps.collision_mask = 0
	var forme := CollisionShape3D.new()
	var rond := CylinderShape3D.new()
	rond.radius = 0.95
	rond.height = HAUT
	forme.shape = rond
	forme.position.y = HAUT / 2.0
	corps.add_child(forme)
	add_child(corps)


func _semer(nom: String, maillage: Mesh, places: Array) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.mesh = maillage
	semis.instance_count = places.size()
	for i in places.size():
		semis.set_instance_transform(i, places[i])
	var tas := MultiMeshInstance3D.new()
	tas.name = nom
	tas.multimesh = semis
	tas.material_override = bois()
	add_child(tas)
	return tas


# Le tronc du modèle est couché le long de X : d'un point à un autre.
static func _tronc(de: Vector3, a: Vector3, gros: float) -> Transform3D:
	var axe := (a - de).normalized()
	var haut := Vector3.UP if absf(axe.y) < 0.9 else Vector3.FORWARD
	var travers := axe.cross(haut).normalized()
	return Transform3D(Basis(axe * de.distance_to(a) / LONG, travers.cross(axe) * gros, travers * gros), (de + a) / 2.0)


static func bois() -> StandardMaterial3D:
	if _bois == null:
		_bois = StandardMaterial3D.new()
		_bois.albedo_texture = load("res://assets/nature/tronc.webp")
		_bois.normal_enabled = true
		_bois.normal_texture = load("res://assets/nature/tronc_relief.webp")
		_bois.roughness = 1.0
		_bois.metallic_specular = 0.2
	return _bois


func _monter_la_fumee() -> void:
	if _gris == null:
		_gris = ShaderMaterial.new()
		_gris.shader = PLANCHE
		_gris.set_shader_parameter("planche", FUMEE)
		_gris.set_shader_parameter("cases", Vector2(8, 8))
		_gris.set_shader_parameter("recolore", 1.0)
		_gris.set_shader_parameter("sombre", Color(0.1, 0.1, 0.11))
		_gris.set_shader_parameter("milieu", Color(0.27, 0.27, 0.28))
		_gris.set_shader_parameter("clair", Color(0.5, 0.49, 0.48))
	_fumee.mesh = QuadMesh.new()
	_fumee.material_override = _gris
	_fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fumee.amount = 10
	_fumee.lifetime = 3.6
	_fumee.visibility_range_end = FUMEE_M
	_fumee.position.y = HAUT + 1.6
	_fumee.direction = Vector3.UP
	_fumee.spread = 6.0
	_fumee.initial_velocity_min = 3.0
	_fumee.initial_velocity_max = 3.8
	_fumee.gravity = Vector3(0.16, 0.0, 0.07)  # le vent
	_fumee.angle_max = 360.0
	_fumee.anim_speed_min = 1.0
	_fumee.anim_speed_max = 1.0
	_fumee.scale_amount_min = 1.8
	_fumee.scale_amount_max = 2.6
	var courbe := Curve.new()
	courbe.max_value = 1.6
	for point: Vector2 in [Vector2(0.0, 0.22), Vector2(0.4, 0.8), Vector2(1.0, 1.6)]:
		courbe.add_point(point)
	_fumee.scale_amount_curve = courbe
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.08, 0.6, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	_fumee.color_ramp = fondu
	_fumee.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(9, 18, 9))
	add_child(_fumee)


# Une bande, un dessin : elle passe au-dessus des arbres et se voit de toute la carte.
func _dresser_la_colonne() -> void:
	var bande := QuadMesh.new()
	bande.subdivide_depth = 8  # le vent la courbe
	_colonne.mesh = bande
	var matiere := ShaderMaterial.new()
	matiere.shader = COLONNE
	matiere.set_shader_parameter("large", COLONNE_M.x)
	matiere.set_shader_parameter("haut", COLONNE_M.y)
	matiere.set_shader_parameter("graine", randf() * 40.0)
	_colonne.material_override = matiere
	_colonne.position.y = HAUT
	_colonne.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_colonne.custom_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, COLONNE_M.y + 4.0, 40))
	add_child(_colonne)


func _montrer_la_colonne(force: float) -> void:
	if petit:
		force = 0.0
	_force = force
	_colonne.visible = force > 0.01
	(_colonne.material_override as ShaderMaterial).set_shader_parameter("force", force)


func _vers(force: float, duree: float) -> void:
	if _change != null:
		_change.kill()
	if duree <= 0.0:
		_montrer_la_colonne(force)
		return
	_change = create_tween()
	_change.tween_method(_montrer_la_colonne, _force, force, duree)
