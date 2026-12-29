extends RefCounted
## =============================================================================
## nage.gd — Dans l'eau profonde, le héros nage : il avance moins vite
## =============================================================================
## Système « nage » (data/systemes.json), réservé à la carte d'essai. Créé et consulté
## par player.gd. Réglages, dans reglages.json : « nage_part_vitesse », la part de son
## allure gardée dans l'eau (course, marche et recul), et « nage_profondeur_m », la
## profondeur sous la surface à partir de laquelle il nage. Moins profond, il a pied.
##
## Un dash, un bond ou un vol gardent leur vitesse ; les ennemis aussi.

const SYSTEME := "nage"
## La surface se cherche au-dessus des pieds, jusqu'à cette hauteur (m).
const FOND_MAX := 30.0

## Vrai tant qu'il nage.
var nage := false

var _maillage: Mesh
var _surface: TriangleMesh  # le dessin de l'eau
var _depuis := 0            # ms, à l'entrée dans l'eau


## Part de son allure que garde [param joueur] là où il est.
func facteur(joueur: CharacterBody3D) -> float:
	var profondeur := _profondeur(joueur)
	var avant := nage
	if profondeur >= Catalogue.reglage("nage_profondeur_m"):
		nage = true
	elif profondeur <= 0.0 or joueur.is_on_floor():
		nage = false  # sorti, ou il a pied ; un saut du fond ne suffit pas
	var part := Catalogue.reglage("nage_part_vitesse") if nage else 1.0
	if nage != avant:
		_noter(joueur, profondeur, part)
	return part


# Mètres d'eau au-dessus des pieds ; 0 hors de l'eau. Le dessin de l'eau, et pas
# seulement son niveau : une cave plus basse que le lac est au sec.
func _profondeur(joueur: CharacterBody3D) -> float:
	var eau := joueur.get_node_or_null("../Terrain/Eau") as MeshInstance3D
	if eau == null or eau.mesh == null:
		return 0.0
	if eau.mesh != _maillage:
		_maillage = eau.mesh
		_surface = _maillage.generate_triangle_mesh()
	var pieds := eau.to_local(joueur.global_position)
	if _surface == null or pieds.y >= _maillage.get_aabb().end.y:
		return 0.0
	var touche := _surface.intersect_ray(pieds, Vector3.UP)
	if touche.is_empty():
		return 0.0
	var hauteur: float = touche["position"].y - pieds.y
	return hauteur if hauteur <= FOND_MAX else 0.0


func _noter(joueur: CharacterBody3D, profondeur: float, part: float) -> void:
	var debug := joueur.get_node("/root/Debug")
	if nage:
		_depuis = Time.get_ticks_msec()
		debug.noter("nage", "nage en %s, %.1f m d'eau : %d %% de sa vitesse, %.1f m/s" % [
			debug.lieu(joueur.global_position), profondeur, roundi(part * 100.0), joueur.vitesse * part])
	else:
		debug.noter("nage", "a pied en %s, après %.1f s" % [
			debug.lieu(joueur.global_position), (Time.get_ticks_msec() - _depuis) / 1000.0])
