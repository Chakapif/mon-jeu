extends Node3D
## =============================================================================
## charge_d_orage.gd — L'éclair gardé : sur une lance foudroyée, puis sur le héros
## =============================================================================
## Ce qui se voit et s'entend, de l'autre bout du cercle : une lumière bleu-blanc qui tremble,
## de vrais arcs qui courent sur le fer et sautent au sol, un grésillement qui guide à l'oreille.
## Sur une lance, de la pointe au pied ; sur le héros, plus doux, à hauteur de poitrine, pour
## qu'il voie encore devant lui. Le son s'en va avec elle ; en pause, il se tait.
## Le cercle (cercle_des_orages.gd) la crée, décide de ce que font les coups et la décharge.
## Rien ne se sauvegarde : une partie rechargée n'en garde rien.

const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const BLANC_BLEU := Color(0.78, 0.88, 1.0)

## Ce qu'elle suit : la lance, ou le héros.
var suivi: Node3D
var haut_m := 2.8
var sur_le_heros := false
## Sur le héros : encore tant de secondes.
var reste := 0.0

var _lampe: OmniLight3D
var _arc_dans := 0.0
## Sur une lance : son fer brille bleu-blanc, par-dessus sa matière (rendue en partant).
var _lueur: StandardMaterial3D
var _fers: Array[MeshInstance3D] = []


static func creer(sur: Node3D, haut: float, heros: bool) -> Node3D:
	var charge: Node3D = (load("res://scripts/lieux/orages/charge_d_orage.gd") as GDScript).new()
	charge.suivi = sur
	charge.haut_m = haut
	charge.sur_le_heros = heros
	charge.name = "EclairDuHeros" if heros else "EclairDeLance"
	return charge


func _ready() -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_lampe = OmniLight3D.new()
	_lampe.light_color = BLANC_BLEU
	_lampe.omni_range = 4.0 if sur_le_heros else 20.0
	_lampe.omni_attenuation = 1.4 if sur_le_heros else 0.9
	_lampe.shadow_enabled = false
	add_child(_lampe)
	if not sur_le_heros:
		_lueur = StandardMaterial3D.new()
		_lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lueur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_lueur.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_lueur.albedo_color = BLANC_BLEU
		for fer: MeshInstance3D in suivi.find_children("*", "MeshInstance3D", true, false):
			if fer.material_overlay == null:
				fer.material_overlay = _lueur
				_fers.append(fer)
	var bourdon: Node = get_node("/root/Sons").attacher("orage_bourdon", self)
	if bourdon != null:
		bourdon.process_mode = Node.PROCESS_MODE_PAUSABLE
	_suivre()


func _process(delta: float) -> void:
	if not is_instance_valid(suivi):
		return
	_suivre()
	reste -= delta
	_lampe.light_energy = 2.0 * randf_range(0.6, 1.3) if sur_le_heros else 9.0 * randf_range(0.75, 1.25)
	if _lueur != null:
		_lueur.albedo_color.a = randf_range(0.55, 1.0)
	_arc_dans -= delta
	if _arc_dans > 0.0:
		return
	_arc_dans = randf_range(0.04, 0.1) if sur_le_heros else randf_range(0.03, 0.09)
	if sur_le_heros:
		# Du corps vers le dehors, assez longs pour se voir de dos, sans cacher ce qu'il a devant.
		var de := global_position + Vector3(randf_range(-0.35, 0.35), randf_range(-0.7, 0.5), randf_range(-0.35, 0.35))
		var vers := Vector3(randf_range(-1, 1), randf_range(-1, 0.8), randf_range(-1, 1)).normalized()
		FoudreDuCiel.arc(get_parent(), de, de + vers * randf_range(0.5, 1.1), BLANC_BLEU, 0.07)
		return
	# Sur le fer, de la pointe vers le pied, et parfois de la pointe à l'herbe.
	var pointe := global_position
	var pied := suivi.global_position
	var la := pointe.lerp(pied, randf())
	var loin := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.8), randf_range(-1, 1)).normalized() * randf_range(0.6, 1.8)
	FoudreDuCiel.arc(get_parent(), la, la + loin, BLANC_BLEU, 0.1)
	if randf() < 0.3:
		var herbe := pied + Vector3(randf_range(-2.5, 2.5), 0.05, randf_range(-2.5, 2.5))
		FoudreDuCiel.arc(get_parent(), pointe, pointe.lerp(herbe, 0.5) + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4)), BLANC_BLEU, 0.12)
		FoudreDuCiel.arc(get_parent(), pointe.lerp(herbe, 0.5), herbe, BLANC_BLEU, 0.1)


func _exit_tree() -> void:
	for fer in _fers:
		if is_instance_valid(fer) and fer.material_overlay == _lueur:
			fer.material_overlay = null
	_fers.clear()


func _suivre() -> void:
	global_position = suivi.global_position + Vector3.UP * haut_m
