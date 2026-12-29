extends MultiMeshInstance3D
## =============================================================================
## lien.gd — La foudre qui relie deux points qui bougent : « un dash, maintenant »
## =============================================================================
## Trois arcs du décor (monde/arc.gdshader) se relaient : ils se tordent, et il y en a
## toujours un d'allumé. Posé entre deux morceaux contraires assez proches pour se percuter.

const Arcs := preload("res://scripts/boss_final/foudre/monde/arcs.gd")
const RELAIS := 3
const LARGEUR := 0.3    # halo compris, en mètres
const RYTHME := 1.2     # allumages par seconde, pour chaque arc
const FORCE := 2.2
const TROP_COURT := 0.6  # plus près, les deux se touchent : plus rien à relier


func _init() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var reglages: Dictionary = ReglagesBossFinal.lire("monde_foudre")["arcs"]
	var matiere := ShaderMaterial.new()
	matiere.shader = Arcs.ARC
	matiere.set_shader_parameter("coeur", Color(str(reglages["coeur"])))
	matiere.set_shader_parameter("halo", Color(str(reglages["halo"])))
	material_override = matiere
	multimesh = Arcs.lot(Arcs.forme_d_arc(), RELAIS, true)
	for i in RELAIS:  # décalés d'un tiers de tour
		multimesh.set_instance_custom_data(i, Color(i / (10.0 * RELAIS), LARGEUR, RYTHME, FORCE))


func tendre(de: Vector3, a: Vector3) -> void:
	var aller := a - de
	visible = aller.length() > TROP_COURT
	if not visible:
		return
	for i in RELAIS:
		var courbe := (Vector3.UP * 0.45).rotated(aller.normalized(), TAU * i / RELAIS)
		multimesh.set_instance_transform(i, Transform3D(Basis(aller, courbe, aller.cross(courbe)), de))
	custom_aabb = AABB(de, Vector3.ZERO).expand(a).grow(2.0)


func lacher() -> void:
	visible = false
