extends RefCounted
## =============================================================================
## naissance_ennemis.gd — Où un ennemi peut naître : ni dans les murs, ni sous les yeux
## =============================================================================
## L'enceinte du château : vagues.json, « enceinte » (la carte d'essai la remplit ; vide,
## tout est permis). Le héros dedans, une vague part de dehors, devant la porte la plus
## proche (chateau_frappe.gd), et la vise, comme une vague venue seule (vague_seule.gd).
## Exceptions voulues, qui ne passent pas par ici : ceux qui sortent de terre avec leur
## animation (nécromancien, météorites) et les boss dans leur arène.

const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
## Du mur, en m : là où l'on part quand aucune porte n'est debout.
const DEHORS_M := 6.0


## Le rectangle de l'enceinte, à plat (x, z) ; vide sans enceinte sur cette carte.
static func enceinte() -> Rect2:
	var bords: Array = Catalogue.reglages_vagues().get("enceinte", [])
	if bords.size() != 4:
		return Rect2()
	return Rect2(bords[0], bords[1], float(bords[2]) - float(bords[0]), float(bords[3]) - float(bords[1]))


static func dans_l_enceinte(point: Vector3) -> bool:
	var rectangle := enceinte()
	return rectangle.has_area() and rectangle.has_point(Vector2(point.x, point.z))


## "" s'il peut naître en [param point] ; sinon pourquoi pas.
static func refus(vue: Viewport, point: Vector3) -> String:
	if dans_l_enceinte(point):
		return "dans l'enceinte"
	var camera := vue.get_camera_3d() if vue != null else null
	if camera != null and camera.is_position_in_frustum(point + Vector3.UP):
		return "sous les yeux du joueur"
	return ""


## Le héros est dans l'enceinte : {"depart", "but", "regarde", "porte"}, d'où la vague part
## (dehors, devant la porte), où elle va et ce qu'elle frappe. {} s'il est dehors.
static func vers_la_porte(arbre: SceneTree, heros: Vector3) -> Dictionary:
	if not dans_l_enceinte(heros):
		return {}
	var cible := ChateauFrappe.cible(arbre, heros)
	if not cible.is_empty():
		var depart: Vector3 = cible["devant"]
		return {"depart": depart, "but": depart, "regarde": cible["point"], "porte": cible["nom"]}
	# Plus rien debout : devant le mur le plus proche du héros, dehors.
	var r := enceinte()
	var x := heros.x - r.position.x
	var z := heros.z - r.position.y
	var ecarts := {Vector3(r.position.x - DEHORS_M, heros.y, heros.z): x,
		Vector3(r.end.x + DEHORS_M, heros.y, heros.z): r.size.x - x,
		Vector3(heros.x, heros.y, r.position.y - DEHORS_M): z,
		Vector3(heros.x, heros.y, r.end.y + DEHORS_M): r.size.y - z}
	var depart: Vector3 = ecarts.keys().reduce(func(a: Vector3, b: Vector3) -> Vector3: return a if ecarts[a] <= ecarts[b] else b)
	return {"depart": depart, "but": heros, "regarde": heros, "porte": "le mur le plus proche"}
