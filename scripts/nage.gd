extends RefCounted
## =============================================================================
## nage.gd — Dans l'eau profonde, le héros et les ennemis avancent moins vite
## =============================================================================
## Système « nage » (data/systemes.json), réservé à la carte d'essai. Créé et consulté
## par player.gd et ennemi.gd, un par corps. Réglages, dans reglages.json : « nage_part_vitesse », la part de son
## allure gardée dans l'eau (course, marche et recul), et « nage_profondeur_m », la
## profondeur sous la surface à partir de laquelle il nage. Moins profond, il a pied.
##
## Les ennemis à pied : nage.json, avec ceux que l'eau ne ralentit pas (les boss).
##
## Un dash, un bond, un recul ou un vol gardent leur vitesse.

const SYSTEME := "nage"
const CHEMIN_ENNEMIS := "res://scripts/bdd/data/nage.json"
## La surface se cherche au-dessus des pieds, jusqu'à cette hauteur (m).
const FOND_MAX := 30.0

## Vrai tant qu'il nage.
var nage := false

static var _ennemis := {}  # nage.json

var _part := 1.0            # de l'allure, gardée dans l'eau
var _eau: MeshInstance3D
var _maillage: Mesh
var _surface: TriangleMesh  # le dessin de l'eau
var _depuis := 0            # ms, à l'entrée dans l'eau

static var _eau_de_la_carte: MeshInstance3D
static var _au_sec_des := INF  # hauteur du monde où l'on est sûrement au sec


## Celle du héros, ou null si le système est éteint.
static func du_heros() -> RefCounted:
	return _creer(Catalogue.reglage("nage_part_vitesse")) if Catalogue.systeme_actif(SYSTEME) else null


## Celle d'un ennemi, d'après sa fiche ; null si l'eau ne le ralentit pas.
static func d_un_ennemi(fiche: Dictionary) -> RefCounted:
	if not Catalogue.systeme_actif(SYSTEME):
		return null
	if _ennemis.is_empty():
		_ennemis = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_ENNEMIS))
	var exceptions: Dictionary = _ennemis["ennemis_pas_ralentis"]
	if fiche.get("famille", "") in exceptions["familles"] or fiche.get("id", "") in exceptions["fiches"]:
		return null
	return _creer(_ennemis["ennemis_part_vitesse"])


static func _creer(part: float) -> RefCounted:
	var nage_du_corps := new()
	nage_du_corps._part = part
	return nage_du_corps


## Part de son allure que garde [param corps] là où il est.
func facteur(corps: CharacterBody3D) -> float:
	# Presque toujours, il est plus haut que le lac : rien à chercher.
	if not nage and is_instance_valid(_eau_de_la_carte) and corps.global_position.y >= _au_sec_des:
		return 1.0
	var profondeur := _profondeur(corps)
	var avant := nage
	if profondeur >= Catalogue.reglage("nage_profondeur_m"):
		nage = true
	elif profondeur <= 0.0 or corps.is_on_floor():
		nage = false  # sorti, ou il a pied ; un saut du fond ne suffit pas
	if nage != avant:
		_noter(corps, profondeur)
	return _part if nage else 1.0


# Mètres d'eau au-dessus des pieds ; 0 hors de l'eau. Le dessin de l'eau, et pas
# seulement son niveau : une cave plus basse que le lac est au sec.
func _profondeur(corps: CharacterBody3D) -> float:
	if not is_instance_valid(_eau):
		# La carte est le parent du héros ; un ennemi est rangé plus bas.
		var heros := corps.get_tree().get_first_node_in_group("joueur")
		_eau = heros.get_node_or_null("../Terrain/Eau") as MeshInstance3D if heros != null else null
		_eau_de_la_carte = null
	if _eau == null or _eau.mesh == null:
		return 0.0
	if _eau_de_la_carte != _eau:
		_eau_de_la_carte = _eau
		_au_sec_des = (_eau.global_transform * _eau.mesh.get_aabb()).end.y
	var pieds := _eau.to_local(corps.global_position)
	if pieds.y >= _eau.mesh.get_aabb().end.y:
		return 0.0  # au sec, comme presque toujours : on s'arrête là
	if _eau.mesh != _maillage:
		_maillage = _eau.mesh
		_surface = _maillage.generate_triangle_mesh()  # Godot le garde : un seul pour tous
	if _surface == null:
		return 0.0
	var touche := _surface.intersect_ray(pieds, Vector3.UP)
	if touche.is_empty():
		return 0.0
	var hauteur: float = touche["position"].y - pieds.y
	return hauteur if hauteur <= FOND_MAX else 0.0


func _noter(corps: CharacterBody3D, profondeur: float) -> void:
	var debug := corps.get_node("/root/Debug")
	var qui: String = "" if corps.is_in_group("joueur") else debug.id_de(corps) + " "
	if nage:
		_depuis = Time.get_ticks_msec()
		debug.noter("nage", "%snage en %s, %.1f m d'eau : %d %% de sa vitesse, %.1f m/s" % [
			qui, debug.lieu(corps.global_position), profondeur, roundi(_part * 100.0), corps.vitesse * _part])
	else:
		debug.noter("nage", "%sa pied en %s, après %.1f s" % [
			qui, debug.lieu(corps.global_position), (Time.get_ticks_msec() - _depuis) / 1000.0])
