extends "res://scripts/mondes/arene_vide.gd"
## =============================================================================
## cour_de_garm.gd — La cour d'essai de Garm : l'arène, six pierres levées, un anneau
## =============================================================================
## Pour l'essayer et le régler vite. Sa vraie cour sera à Gnipa ; le combat est le même
## (combat_de_garm.gd). « glisse » : de la glace partout, pour les tests (sol_glissant.gd).
##     recommencer()     Garm neuf, les six pierres debout

const CombatDeGarm := preload("res://scripts/mondes/garm/combat_de_garm.gd")
const PierreLevee := preload("res://scripts/lieux/pierre_levee.gd")
const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const NOMBRE := 6

var combat: CombatDeGarm
var glisse := 1.0


func _ready() -> void:
	super()
	add_to_group(SolGlissant.GROUPE)
	_forger_l_anneau()
	recommencer()


func recommencer() -> void:
	if combat != null:
		combat.sortir(null)
		combat.free()
	liberer()
	var pierres := []
	for i in NOMBRE:
		var repere := get_node("Pierre%d" % (i + 1))
		for tombee in repere.get_children():
			tombee.free()
		var pierre := PierreLevee.new()
		repere.add_child(pierre)
		pierres.append(pierre)
	combat = CombatDeGarm.new()
	add_child(combat)
	combat.installer(self, $Anneau, $Boss, pierres)


func glisse_a(_point: Vector3) -> float:
	return glisse


func sortir(heros: Node3D) -> void:
	combat.sortir(heros)


# Le puits d'où sort la chaîne, cerclé de fer.
func _forger_l_anneau() -> void:
	var cercle := MeshInstance3D.new()
	var tour := TorusMesh.new()
	tour.inner_radius = 0.5
	tour.outer_radius = 0.68
	tour.material = Matieres.metal("fer")
	cercle.mesh = tour
	cercle.position.y = 0.08
	$Anneau.add_child(cercle)
	var trou := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 0.56
	disque.bottom_radius = 0.56
	disque.height = 0.02
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color.BLACK
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disque.material = noir
	trou.mesh = disque
	trou.position.y = 0.06
	$Anneau.add_child(trou)
