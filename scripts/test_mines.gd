extends SceneTree
## =============================================================================
## test_mines.gd — La carte des mines s'ouvre et se joue
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mines.gd
## Le socle commun aux quatre agents : la carte est à part, le héros marche du tombeau à la
## galerie du nord, une manche arrive par les trois galeries, casse la herse et abîme le tombeau.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")

var _echecs := 0


func _init() -> void:
	await process_frame
	var fiche: Dictionary = Cartes.CARTES.get("mines", {})
	_verifier(fiche.get("sauvegarde") == "user://sauvegarde_mines.json", "dans le menu, avec sa sauvegarde à elle")
	_verifier(fiche.get("reglages") == "essai+jeanzantest+mondes/mines", "elle part des réglages de Jeanzantest")
	change_scene_to_file(fiche["scene"])
	await process_frame
	await _secondes(2.0)
	_le_lieu()
	_la_liste_des_essais()
	await _la_marche()
	await _une_manche()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame


func _le_lieu() -> void:
	print("\n-- Le lieu --")
	var reglages := Assaut.reglages()
	var herse: Node3D = current_scene.get_node("Vagues/Herse")
	_verifier(herse.dehors(Vector3(0, 0, -5)) and not herse.dehors(Vector3(0, 0, 5)), "la herse regarde le nord")
	_verifier(Assaut.dans_la_cour(Lieu.place("nain")) and herse.dans_la_cour(Lieu.place("depart")), "le nain et le héros sont dans le tombeau")
	_verifier(current_scene.get_node("Pnjs/Nain").global_position.distance_to(Lieu.place("nain")) < 0.1, "le nain est à sa place")
	var murs := 0
	for nom: String in reglages["routes"]:
		var points: Array = reglages["routes"][nom]["points"]
		for i in points.size() - 1:
			var de := Vector2(points[i][0], points[i][1])
			var a := Vector2(points[i + 1][0], points[i + 1][1])
			for pas in 20:
				for cote: float in [-4.5, 0.0, 4.5]:
					var ici := de.lerp(a, pas / 20.0) + (a - de).normalized().orthogonal() * cote
					murs += int(Monde.hauteur("mines", ici.x, ici.y) > 0.01)
	_verifier(murs == 0, "les trois galeries sont libres sur toute la largeur de la foule")
	for sorte: String in reglages["sortes"].values():
		var base: String = reglages["speciaux"].get(sorte, {}).get("base", sorte)
		_verifier(Catalogue.obtenir_pnj(base).get("famille", "") == "gobelin_des_mines", "%s a sa fiche" % sorte)


func _la_liste_des_essais() -> void:
	print("\n-- F2 --")
	var panneau := current_scene.get_node_or_null("PanneauEssais")
	_verifier(panneau != null, "la liste des essais est sur la carte")
	if panneau == null:
		return
	var avant: bool = panneau.est_ouvert()
	panneau.basculer()
	_verifier(panneau.est_ouvert() != avant, "F2 la montre et la cache, sans minicarte")
	panneau.basculer()
	_verifier(not current_scene.get_node("Minimap/ZoneMinimap/Cadre").is_visible_in_tree(), "la minicarte d'un autre pays reste cachée")
	_verifier(panneau.get_index() > current_scene.demon.get_index(), "elle arrive après le démon, donc /demon a son bouton")


func _la_marche() -> void:
	print("\n-- Le héros marche --")
	var heros: CharacterBody3D = current_scene.get_node("Player")
	_verifier(heros.is_on_floor() and heros.global_position.distance_to(Lieu.place("depart")) < 1.0, "il naît debout près du tombeau")
	_verifier(current_scene.get_node("Manches").get_child_count() == 3, "trois gobelins grattent derrière la porte")
	for gobelin in current_scene.get_node("Manches").get_children():
		gobelin.free()
	heros.global_position = Vector3(0, 0.1, 15)
	var plus_bas := 0.0
	Input.action_press("avancer")
	for i in 40:
		await _secondes(0.5)
		plus_bas = minf(plus_bas, heros.global_position.y)
		if heros.global_position.z < -75.0:
			break
	Input.action_release("avancer")
	_verifier(heros.global_position.z < -75.0 and plus_bas > -0.1, "par la porte et la salle jusqu'à la galerie du nord, sans tomber (%s)" % heros.global_position)


func _une_manche() -> void:
	print("\n-- Une manche --")
	var vagues: Node3D = current_scene.get_node("Vagues")
	var joueur := root.get_node("Joueur")
	current_scene.get_node("Player").global_position = Lieu.place("coffre") + Vector3(-3, 0.1, 0)
	while not vagues._navigation.est_prete():
		await _secondes(0.1)
	vagues.commande(PackedStringArray(["3"]))
	await _secondes(1.0)
	_verifier(vagues._total == 52, "la troisième a ses 52 ennemis")
	var haut := 0.0
	for i in 90:
		await _secondes(1.0)
		joueur.personnage.definir_pv(joueur.personnage.obtenir_pv_max())
		for ennemi: Node3D in vagues.ennemis_vivants():
			haut = maxf(haut, absf(ennemi.global_position.y))
		if vagues.dedans() > 20:
			break
	_verifier(vagues.get_node("Herse").reste <= 0.0, "ils cassent la herse")
	_verifier(vagues.dedans() > 20 and joueur.assaut.vie < 1.0, "%d dedans, le tombeau est à %.0f %%" % [vagues.dedans(), joueur.assaut.vie * 100.0])
	_verifier(haut < 3.0, "aucun n'est monté sur la roche ni tombé (%.1f m au plus)" % haut)
