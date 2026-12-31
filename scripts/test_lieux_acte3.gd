extends SceneTree
## =============================================================================
## test_lieux_acte3.gd — Quêtes 12 à 16 : chaque lieu est sur un sol où l'on va à pied, depuis le départ
## =============================================================================
##   godot --headless --path . -s res://scripts/test_lieux_acte3.gd
## La vraie carte d'essai (muraille, buttes), sa carte des chemins prête. Pour chaque « lieu »
## d'étape des fiches 12 à 16, et chaque place des scènes (scenes.json) : la hauteur du sol
## dessous (un rayon de très haut, et la carte des chemins), puis le chemin à pied depuis le
## départ du héros. Tout est imprimé : un lieu sur un toit, sous une butte ou derrière la
## muraille se voit.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const SceneActe3 := preload("res://scripts/histoire/acte3/scene_acte3.gd")
const MIENNES := [12, 13, 14, 15, 16]
const PRES_M := 4.0       # du lieu au sol praticable le plus proche, à plat
const MARCHE_M := 1.5     # entre ce sol et le premier choc du rayon : sinon un toit, un mur

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des lieux de l'acte 3, sur la carte d'essai ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	for i in 10:
		await physics_frame
	var heros: CharacterBody3D = monde.find_child("Player", true, false)
	_verifier(heros != null, "le héros est sur la carte")
	if heros == null:
		_finir()
		return
	var depart := heros.global_position
	print("départ du héros : %s" % depart.snappedf(0.1))
	var chemins: Node = Navigation.pour(heros)
	var limite := Time.get_ticks_msec() + 150000
	while not chemins.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(chemins.est_prete(), "carte des chemins prête")
	if not chemins.est_prete():
		_finir()
		return
	var pieds: Vector3 = chemins.point_praticable(depart)
	for lieu: Array in _lieux():
		_mesurer(monde, chemins, pieds, lieu[0], lieu[1])
	_finir()


## [[nom, Vector3]] : les lieux des étapes, puis les places des scènes.
func _lieux() -> Array:
	var liste := []
	for n: int in MIENNES:
		var fiche := Recit.par_numero(n)
		for e: Dictionary in fiche.get("etapes", []):
			var l: Variant = e.get("lieu")
			if l is Array and l.size() == 3:
				liste.append(["%s/%s (%s)" % [fiche["id"], e["id"], e.get("ou", "")], Vector3(l[0], l[1], l[2])])
	var lac := SceneActe3.lire("lac")
	var place: Array = lac.get("aldric_sur_le_chemin", [])
	if place.size() == 2:
		liste.append(["Aldric sur le chemin du lac", Vector3(place[0], 0.0, place[1])])
	var lutrin: Array = SceneActe3.lire("melusine").get("lutrin", [])
	if lutrin.size() == 2:
		liste.append(["le lutrin de Mélusine", Vector3(lutrin[0], 0.0, lutrin[1])])
	var cour: Array = SceneActe3.lire("visiteur").get("cour", [])
	if cour.size() == 2:
		liste.append(["la cour de Morvan", Vector3(cour[0], 0.0, cour[1])])
	return liste


func _mesurer(monde: Node3D, chemins: Node, pieds: Vector3, nom: String, lieu: Vector3) -> void:
	var espace := monde.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(lieu.x, 120.0, lieu.z), Vector3(lieu.x, -40.0, lieu.z))
	var choc := espace.intersect_ray(rayon)
	var haut := float(choc["position"].y) if not choc.is_empty() else NAN
	var sol: Vector3 = chemins.point_praticable(Vector3(lieu.x, haut if not is_nan(haut) else 0.0, lieu.z))
	var a_plat := Vector2(sol.x - lieu.x, sol.z - lieu.z).length()
	var a_pied: bool = chemins.mene_a(pieds, sol)
	var sur_le_dessus := is_nan(haut) or haut - sol.y <= MARCHE_M or a_plat > 0.5
	_verifier(a_plat <= PRES_M and a_pied,
		"%s : sol à %.1f m de haut (premier choc %s), praticable à %.1f m, à pied depuis le départ : %s%s" % [
		nom, sol.y, "aucun" if is_nan(haut) else "%.1f m" % haut, a_plat, "oui" if a_pied else "NON",
		"" if sur_le_dessus else " ; au-dessus : %s" % choc.get("collider", "?")])


func _finir() -> void:
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)
