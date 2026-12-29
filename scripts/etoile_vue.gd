extends Node3D
## =============================================================================
## etoile_vue.gd — Ce qui fait d'une météorite une étoile, vue de loin
## =============================================================================
## Enfant de la chute (meteorite.gd), dont le rocher, le choc et le cratère restent les
## siens. En plus : un éclat et une longue traînée d'argent pendant la chute, puis une fine
## colonne de lumière froide au-dessus du cratère, qui dit où aller. Elle baisse quand le
## héros est tout près, et s'éteint avec le cratère. Trois carrés et une lampe sans ombre ;
## affichage seulement.

const LUMIERE := preload("res://scripts/etoile.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const TRAINEE_M := 190.0
const COLONNE_M := 120.0
const PRES_M := 14.0     # du cratère : la colonne n'éblouit plus
const LOIN_M := 45.0     # et de là, elle a toute sa force
const FROIDE := Color(0.62, 0.8, 1.0)

var chute: Node3D  ## la météorite ; à donner avant add_child()

var _rocher: Node3D
var _eclat: MeshInstance3D
var _trainee: MeshInstance3D
var _colonne: MeshInstance3D
var _lampe := OmniLight3D.new()
var _choc := false
var _depuis := 0.0  # secondes depuis le choc
var _presence := 1.0
var _sens := Vector3.UP


func _ready() -> void:
	top_level = true
	_eclat = _carre({"rond": true, "largeur": 9.0, "taille_min": 0.07, "force": 1.6})
	_trainee = _carre({"largeur": 5.0, "taille_min": 0.018, "force": 1.1})
	_colonne = _carre({"largeur": 3.2, "taille_min": 0.012, "force": 0.0, "tete": chute.global_position,
		"queue": chute.global_position + Vector3.UP * COLONNE_M})
	_colonne.visible = false
	_lampe.light_color = FROIDE
	_lampe.light_energy = 0.0
	_lampe.omni_range = 11.0
	_lampe.position = chute.global_position + Vector3.UP * 1.6
	add_child(_lampe)
	chute.tombee.connect(_sur_choc.unbind(1))
	_suivre_le_rocher()


func _process(delta: float) -> void:
	if not _choc:
		_suivre_le_rocher()
		return
	_depuis += delta
	var reste: float = float(chute.reglages["cratere_s"]) - chute.temps
	_presence = clampf(reste / 6.0, 0.0, 1.0) * clampf(_depuis / 1.5, 0.0, 1.0)
	# La traînée reste un instant dans le ciel.
	var trace := clampf(1.0 - _depuis / 2.2, 0.0, 1.0)
	_trainee.visible = trace > 0.0
	_eclat.visible = trace > 0.6
	_regler(_trainee, "force", 1.1 * trace * trace)
	_regler(_eclat, "force", 4.0 * maxf(trace - 0.6, 0.0))
	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(chute.global_position) if camera != null else LOIN_M
	var souffle := 0.85 + 0.15 * sin(_depuis * 1.7)
	_colonne.visible = true
	_regler(_colonne, "force", 0.75 * _presence * souffle * lerpf(0.12, 1.0, smoothstep(PRES_M, LOIN_M, distance)))
	_lampe.light_energy = 2.2 * _presence * souffle


func _suivre_le_rocher() -> void:
	if _rocher == null:
		_rocher = chute.find_child("Rocher", true, false)
		if _rocher == null:
			return
	var ici := _rocher.global_position
	var vers := ici - chute.global_position
	if vers.length() > 1.0:
		_sens = vers.normalized()
	for lumiere: MeshInstance3D in [_eclat, _trainee]:
		_regler(lumiere, "tete", ici)
	_regler(_trainee, "queue", ici + _sens * TRAINEE_M)


func _sur_choc() -> void:
	_choc = true


func _carre(reglages: Dictionary) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	var forme := QuadMesh.new()
	forme.size = Vector2.ONE
	forme.subdivide_depth = 0 if reglages.get("rond", false) else 24  # une longue bande en perspective
	noeud.mesh = forme
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)  # son shader la place
	var matiere := ShaderMaterial.new()
	matiere.shader = LUMIERE
	matiere.set_shader_parameter("bruit", BRUIT)
	matiere.set_shader_parameter("couleur", FROIDE)
	for nom: String in reglages:
		matiere.set_shader_parameter(nom, reglages[nom])
	noeud.material_override = matiere
	add_child(noeud)
	return noeud


static func _regler(noeud: MeshInstance3D, nom: String, valeur: Variant) -> void:
	(noeud.material_override as ShaderMaterial).set_shader_parameter(nom, valeur)
