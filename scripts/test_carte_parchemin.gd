extends SceneTree
## =============================================================================
## test_carte_parchemin.gd — La carte à l'encre suit le vrai monde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_carte_parchemin.gd
## Sans écran, rien ne se dessine : on vérifie ce que la carte relève dans le monde,
## quand elle sert, et que la carte de jeu et Jeanzantest gardent l'image d'origine.

const Cartes := preload("res://scripts/cartes.gd")
const Arbres := preload("res://scripts/arbres.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const CarteParchemin := preload("res://scripts/carte_parchemin.gd")
const TestThemes := preload("res://scripts/test_themes_interface.gd")
const REGLAGES := "user://test_carte_parchemin.cfg"
const LAC := Vector2(100.0, -105.0)
const FAUX_MUR := "extends Node3D\nvar pieces := {}\nvar reglages := {}\n"
const COUT_MAX_US := 8000  # le même que test_minimap.gd

var _echecs := 0
var _notees: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La carte en parchemin ===")
	ThemeInterface.chemin_reglages = REGLAGES
	DirAccess.remove_absolute(REGLAGES)
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _notees.append(ligne))
	for carte: String in TestThemes.sans_le_style():
		await _tester_l_image_d_origine(carte)
	_notees.clear()
	await _ouvrir("essai")
	_verifier(_notees.any(func(l: String) -> bool: return l.contains("[carte] parchemin dessiné : ")), "au journal : le parchemin dessiné")
	var carte: Node = current_scene.get_node("CarteParchemin")
	_tester_l_eau(carte)
	_tester_les_arbres(carte)
	_tester_le_chateau(carte)
	_tester_la_muraille(carte)
	await _tester_les_reperes()
	await _tester_le_style()
	await _ouvrir("jeu")
	_verifier(not CarteParchemin.voulue(), "carte de jeu après la carte d'essai : l'image d'origine")
	DirAccess.remove_absolute(REGLAGES)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_l_image_d_origine(ou: String) -> void:
	print("\n-- %s : rien ne change --" % ou)
	await _ouvrir(ou)
	_verifier(not CarteParchemin.voulue() and not current_scene.has_node("CarteParchemin"), "pas de parchemin")
	var contenu: Node = current_scene.get_node("Carte/Panneau/Marge/Contenu")
	_verifier(contenu.get_node("Legende").visible and contenu.get_child_count() == 3, "la légende d'origine, et rien de plus")


func _tester_l_eau(carte: Node) -> void:
	print("\n-- L'eau --")
	var releve: Dictionary = carte.relever()
	var dans := func(ou: Vector2) -> bool:
		return releve["eau"].any(func(morceau: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(ou, morceau))
	_verifier(dans.call(LAC), "le lac est à sa place")
	var chateau: Vector2 = current_scene.get_node("Carte").vue.position_chateau
	_verifier(not dans.call(chateau), "le château est au sec")
	_verifier(releve["rives"].size() == CarteParchemin.reglages()["eau"].size() and releve["rives"][0][0].size() > 40,
		"la rive et ses courbes : %s" % [releve["rives"].map(func(r: Array) -> int: return r[0].size() / 2)])


func _tester_les_arbres(carte: Node) -> void:
	print("\n-- Les arbres --")
	var avant: Dictionary = carte.relever()
	var debout := current_scene.find_children("Tree*", "StaticBody3D", true, false).filter(
		func(a: Node) -> bool: return not a.has_node("Collision") or Arbres.est_debout(a))
	_verifier(avant["decor"] > 60 and avant["decor"] < debout.size(), "%d dessins pour %d arbres : éclaircis" % [avant["decor"], debout.size()])
	var pieds := {}
	for arbre: Node3D in current_scene.find_children("*", "StaticBody3D", true, false):
		pieds[Vector2(arbre.global_position.x, arbre.global_position.z).snappedf(0.01)] = arbre
	var rangs: Array = CarteParchemin.reglages()["decor"][0]["dessins"].map(func(r: float) -> int: return int(r))
	var sapins: Array = avant["poses"].filter(func(p: Array) -> bool: return p[2] in rangs)
	_verifier(sapins.all(func(p: Array) -> bool: return pieds.has(p[0].snappedf(0.01))), "chaque sapin est au pied d'un vrai arbre")
	var coupe: StaticBody3D = pieds[sapins[0][0].snappedf(0.01)]
	if coupe.has_node("Collision"):
		coupe.get_node("Collision").disabled = true
		var apres: Dictionary = carte.relever()
		_verifier(not apres["poses"].any(func(p: Array) -> bool: return p[2] in rangs and p[0].distance_to(sapins[0][0]) < 0.01),
			"un arbre coupé n'est plus sur la carte")
		coupe.get_node("Collision").disabled = false


func _tester_le_chateau(carte: Node) -> void:
	print("\n-- Le château --")
	var releve: Dictionary = carte.relever()
	var a_part: Dictionary = CarteParchemin.reglages()["batiments"]["a_part"]
	for nom: String in a_part:
		var corps: Node3D = current_scene.get_node("Chateau/" + nom)
		var rang := int(a_part[nom][0])
		var poses: Array = releve["poses"].filter(func(p: Array) -> bool: return p[2] == rang)
		_verifier(poses.any(func(p: Array) -> bool: return absf(p[0].x - corps.global_position.x) < 0.1), "%s a son dessin" % nom)
	_verifier(releve["murs"].size() >= 8 and releve["murs"].all(func(m: PackedVector2Array) -> bool: return m.size() > 2 and m[0] != m[-1]),
		"%d murs, chacun un contour" % releve["murs"].size())
	var monde := Rect2(-250.0, -250.0, 500.0, 500.0)
	_verifier(releve["poses"].all(func(p: Array) -> bool: return monde.has_point(p[0])), "aucun dessin hors de la carte")
	var ordre: Array = releve["poses"].map(func(p: Array) -> float: return p[0].y)
	var trie := ordre.duplicate()
	trie.sort()
	_verifier(ordre == trie, "du fond vers l'avant")


# La muraille du bord n'est pas encore sur cette branche : une fausse, du même genre.
func _tester_la_muraille(carte: Node) -> void:
	print("\n-- La muraille et ses chemins --")
	var essais: Node = current_scene.get_node("Essais")
	if essais.has_node("Muraille"):
		_verifier(not carte.relever()["chemins"].is_empty(), "les chemins de la vraie muraille")
		return
	var avant: Dictionary = carte.relever()
	var script := GDScript.new()
	script.source_code = FAUX_MUR
	script.reload()
	var mur := Node3D.new()
	mur.name = "Muraille"
	mur.set_script(script)
	mur.pieces = {"muraille_pan_a": [Transform3D(Basis(), Vector3(0, 0, -203)), Transform3D(Basis(), Vector3(10, 0, -203))],
		"muraille_tour": [Transform3D(Basis(), Vector3(20, 0, -203))]}
	mur.reglages = {"relief": {"chemins": [{"points": [[0, 0], [30, -40], [60, -80]]}]}}
	essais.add_child(mur)
	var apres: Dictionary = carte.relever()
	_verifier(apres["murs"].size() == avant["murs"].size() + 2 and apres["tours"] == avant["tours"] + 1
		and apres["chemins"].size() == avant["chemins"].size() + 1
		and apres["chemins"].any(func(c: PackedVector2Array) -> bool: return c.size() == 3 and c[1] == Vector2(30, -40)), "deux pans, une tour, un chemin de plus")
	mur.free()
	_verifier(carte.relever()["murs"].size() == avant["murs"].size(), "sans elle, rien de plus")


func _tester_les_reperes() -> void:
	print("\n-- Les repères --")
	var grande: Node = current_scene.get_node("Carte")
	grande.ouvrir()
	await _images(20)
	var genres := {}
	for repere: Dictionary in grande.vue.reperes():
		genres[repere["genre"]] = true
	_verifier(["depart", "chateau", "lac", "joueur", "ennemi"].all(func(g: String) -> bool: return genres.has(g)), "les genres : %s" % [genres.keys()])
	var mini: Control = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	_verifier(grande.vue.cout_dessin_us < COUT_MAX_US and mini.cout_dessin_us < COUT_MAX_US,
		"dessin : %d us (grande), %d us (minicarte)" % [grande.vue.cout_dessin_us, mini.cout_dessin_us])
	var papier := _luminance(CarteParchemin.couleur("papier"))
	var encre := _luminance(CarteParchemin.couleur("encre"))
	_verifier((papier + 0.05) / (encre + 0.05) >= 4.5, "les noms se lisent sur le papier")
	grande.fermer()


func _tester_le_style() -> void:
	print("\n-- D'un style à l'autre --")
	var habillage: Node = current_scene.get_node("ThemeInterface")
	var contenu: Node = current_scene.get_node("Carte/Panneau/Marge/Contenu")
	var encre: Control = contenu.get_child(-1)
	_verifier(encre.visible and not contenu.get_node("Legende").visible, "fer : la légende à l'encre")
	habillage.choisir("bois")
	await _images(3)
	_verifier(not CarteParchemin.voulue() and not encre.visible and contenu.get_node("Legende").visible, "bois : l'image et la légende d'origine")
	habillage.choisir("fer")
	await _images(3)
	_verifier(CarteParchemin.voulue() and encre.visible and not contenu.get_node("Legende").visible, "retour au fer : le parchemin revient")


# --- Outils ------------------------------------------------------------------------

func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if i > 5 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] \
				and current_scene.is_node_ready():
			break
	await _images(5)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
