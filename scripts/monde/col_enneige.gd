extends Node3D
## =============================================================================
## col_enneige.gd — Le col enneigé des terres du Nord : la neige au sol
## =============================================================================
## La scène (scenes/mondes/col_enneige.tscn) est écrite par outils/mondes/col_enneige.py : les
## roches couvertes de neige et la neige au vent. Ce script pose la neige au sol, une nappe qui suit
## le relief de la carte, pleine au milieu et qui s'efface vers ses bords ; on marche sur le relief,
## pas sur elle. Journal de partie : « [paysage] col enneigé posé … », une fois.

## Posé par poser_lieux.gd : le monde dont on lit le relief.
var monde := "nord"
@export var neige: Material
## La nappe : pleine jusqu'à plein_m du milieu, effacée à bord_m.
@export var plein_m := 30.0
@export var bord_m := 48.0
@export var pas_m := 1.5
## Au-dessus du relief, pour ne pas clignoter avec lui.
@export var dessus_m := 0.06

const Monde := preload("res://scripts/monde/monde.gd")


func _ready() -> void:
	var nappe := MeshInstance3D.new()
	nappe.name = "NeigeAuSol"
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nappe.mesh = _nappe()
	nappe.material_override = neige
	add_child(nappe)
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("paysage", "col enneigé posé en (%.0f ; %.0f), %d roches" % [
			global_position.x, global_position.z, find_children("Roche*", "", false, false).size()])


func _nappe() -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.frequency = 0.05
	var n := int(ceil(bord_m / pas_m))
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cote := 2 * n + 1
	for j in cote:
		for i in cote:
			var local := Vector3((i - n) * pas_m, 0.0, (j - n) * pas_m)
			var p := global_transform * local
			local.y = Monde.hauteur(monde, p.x, p.z) + dessus_m - global_position.y
			var d := Vector2(local.x, local.z).length() + bruit.get_noise_2d(p.x, p.z) * 8.0
			outil.set_color(Color(1, 1, 1, clampf((bord_m - d) / (bord_m - plein_m), 0.0, 1.0)))
			outil.add_vertex(local)
	for j in cote - 1:
		for i in cote - 1:
			var a := j * cote + i
			outil.add_index(a)
			outil.add_index(a + 1)
			outil.add_index(a + cote)
			outil.add_index(a + 1)
			outil.add_index(a + cote + 1)
			outil.add_index(a + cote)
	outil.generate_normals()
	return outil.commit()
