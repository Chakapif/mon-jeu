extends RefCounted
## =============================================================================
## annonces_ver.gd — Ce qui prévient chez le Ver : le sable, la chair, sa peau
## =============================================================================
## Rien n'est peint à plat. Au sol, la matière commune (effets_zone/effet_zone.gd) : le
## sable se creuse et monte en colonnes, la chair se fend sur l'acide. Sur un corps qui va
## frapper, un liseré de lumière. Les couleurs de « esquiver » et de « parer » viennent
## d'effets_zone.json, les mêmes chez tous les boss.

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const LISERE := preload("res://scripts/boss_final/terre/lisere_du_corps.gdshader")
## Une annonce courte se lit dès la première image : elle commence déjà bien entamée.
const DEPART_COURT := 0.35


## Un rond au sol, dans le monde. À faire avancer (suivre), puis frapper() ou annuler().
## [param relief] : Callable(point du monde) -> hauteur du sol, s'il n'est pas plat.
## [param trace] : combien de secondes le sol reste creusé après le coup.
static func rond(chez: Node3D, centre: Vector3, rayon: float, geste := "esquiver", matiere := "ver", relief := Callable(), trace := 0.0) -> Node3D:
	return zone(chez, Transform3D(Basis.IDENTITY, centre), EffetZone.rond(rayon), geste, matiere, relief, trace)


## [param sol] : [zones, morceaux], comme dans effet_zone.gd, dans le repère donné.
static func zone(chez: Node3D, repere: Transform3D, sol: Array, geste := "esquiver", matiere := "ver", relief := Callable(), trace := 0.0) -> Node3D:
	var effet := ANNONCE.instantiate()
	effet.boss = matiere
	effet.geste = geste
	effet.relief = relief
	effet.trace_s = trace
	if matiere != "ver":
		effet.teinte_du_sol = Color("5a2a22")
	chez.add_child(effet)
	effet.annoncer(repere, sol[0], sol[1], repere.origin)
	effet.reset_physics_interpolation()
	return effet


## Où en est une annonce courte, pour suivre().
static func court(part: float) -> float:
	return lerpf(DEPART_COURT, 1.0, clampf(part, 0.0, 1.0))


## Le bord du corps s'allume à mesure qu'il va frapper : régler « force », de 0 à 1.
static func lisere(corps: Node3D, geste: String) -> ShaderMaterial:
	var habit := ShaderMaterial.new()
	habit.shader = LISERE
	teinter(habit, geste)
	habit.set_shader_parameter("force", 0.0)
	for morceau: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		morceau.material_overlay = habit
	return habit


## Les deux couleurs de ce geste, pour un shader qui a « lisere » et « lisere_vif ».
static func teinter(habit: ShaderMaterial, geste: String) -> void:
	habit.set_shader_parameter("lisere", EffetZone.couleur_du_geste(geste))
	habit.set_shader_parameter("lisere_vif", EffetZone.couleur_du_geste(geste, "vif"))
	habit.set_shader_parameter("bruit", EffetZone.BRUIT)
