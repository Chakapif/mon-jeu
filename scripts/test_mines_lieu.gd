extends SceneTree
## =============================================================================
## test_mines_lieu.gd — Le lieu des mines : passages, hauteurs, vide et torches
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mines_lieu.gd

const Assaut := preload("res://scripts/assaut.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const Salle := preload("res://scripts/mines/lieu_salle.gd")
const Tombeau := preload("res://scripts/mines/lieu_tombeau.gd")
const LARGE_M := 4.5  # la moitié de la largeur de la foule (assauts.json, marche)

var _echecs := 0


func _init() -> void:
	await process_frame
	change_scene_to_file("res://scenes/mondes/mines.tscn")
	await process_frame
	await _secondes(1.0)
	_les_routes()
	_le_chemin_du_demon()
	await _les_chemins()
	await _le_vide()
	await _les_torches()
	await _la_porte()
	await _les_sons()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame


# Le premier sol sous [param ici], cherché de [param haut] mètres, comme les vagues.
func _sol(ici: Vector2, haut: float) -> float:
	var touche := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(ici.x, haut, ici.y), Vector3(ici.x, -60.0, ici.y), 1))
	return touche.position.y if not touche.is_empty() else INF


func _les_routes() -> void:
	print("\n-- Les routes --")
	var reglages := Assaut.reglages()
	for nom: String in reglages["routes"]:
		var points: Array = reglages["routes"][nom]["points"] + reglages["porte"]
		var reste := 108.0  # le départ le plus loin, dernier rang compris
		var fautes := PackedStringArray()
		for i in range(points.size() - 1, 0, -1):
			var de := Vector2(points[i][0], points[i][1])
			var vers := Vector2(points[i - 1][0], points[i - 1][1]) - de
			for pas in ceili(vers.length()):
				for cote: float in [-LARGE_M, 0.0, LARGE_M] if absf(de.y) > 8.5 else [0.0]:
					var ici := de + vers.normalized() * pas + vers.normalized().orthogonal() * cote
					var sol := _sol(ici, 40.0)
					if sol < -0.05 or sol > (2.5 if reste > 0.0 else 11.0) or absf(sol - _sol(ici, sol + 2.2)) > 0.01:
						fautes.append("%s : %.1f" % [ici, sol])
				reste -= 1.0
		_verifier(fautes.is_empty(), "%s : libre, et rien au-dessus %s" % [nom, " ; ".join(fautes.slice(0, 4))])
	var large := 0
	for x in 41:
		large += int(_sol(Vector2(-2.0 + x * 0.1, 0.0), 4.0) < 0.05)
	_verifier(large >= 38, "la porte est ouverte sur toute sa largeur (%d points sur 41)" % large)


# Le démon à venir : 14,1 m de haut à la marche, 9,9 m de large. Ce qui se voit compte, pas
# seulement ce qui bloque.
func _le_chemin_du_demon() -> void:
	print("\n-- Le chemin du démon --")
	var chemin := AABB(Vector3(-5.0, 2.6, -110.0), Vector3(10.0, 12.4, 106.0))
	var genants := PackedStringArray()
	for dessin: MeshInstance3D in current_scene.lieu.find_children("*", "MeshInstance3D", true, false):
		if not dessin.is_visible_in_tree() or not chemin.intersects(dessin.global_transform * dessin.get_aabb()):
			continue
		var faces := dessin.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var triangle := AABB(dessin.global_transform * faces[i], Vector3.ZERO).expand(dessin.global_transform * faces[i + 1]).expand(dessin.global_transform * faces[i + 2])
			if chemin.intersects(triangle):
				genants.append("%s à %s" % [dessin.name, triangle])
				break
	_verifier(genants.is_empty(), "rien au-dessous de 15 m : %s" % " ; ".join(genants.slice(0, 5)))


func _les_chemins() -> void:
	print("\n-- Les chemins des ennemis --")
	var navigation: Node = current_scene.get_node("Vagues")._navigation
	while not navigation.est_prete():
		await _secondes(0.1)
	var but := Lieu.place("nain")
	for nom: String in ["galerie_ouest", "galerie_nord", "galerie_est"]:
		_mene(navigation, Lieu.place(nom), but, "de %s au tombeau" % nom)
	_mene(navigation, Vector3(-90, 1.9, -24), but, "du palier du grand escalier au tombeau")
	_mene(navigation, Vector3(0, 0, -108), but, "par le pont jusqu'au tombeau")
	_mene(navigation, Vector3(80, 0, -48), Vector3(45, 0, -57), "par le boyau jusqu'à la salle")
	for cote: float in [-1.0, 1.0]:
		_mene(navigation, but, Vector3(cote * 17.0, Salle.TRIBUNE_M, -5.0), "à la tribune, côté %d" % cote)
		_mene(navigation, but, Vector3(cote * 26.4, Tombeau.BALCON_M, 6.0), "au balcon, côté %d" % cote)


func _mene(navigation: Node, de: Vector3, a: Vector3, texte: String) -> void:
	var chemin: PackedVector3Array = navigation.chemin(de, a)
	var ecart := chemin[-1].distance_to(a) if not chemin.is_empty() else INF
	_verifier(ecart < 1.5, "%s (%.1f m)" % [texte, ecart])


func _le_vide() -> void:
	print("\n-- Le vide sous le pont --")
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var joueur := root.get_node("Joueur")
	for gobelin in current_scene.get_node("Manches").get_children():
		if gobelin is CharacterBody3D:
			gobelin.free()
	heros.global_position = Vector3(0, 2.2, -90)
	await _secondes(0.5)
	_verifier(heros.is_on_floor() and heros.global_position.y > 1.5, "le pont porte le héros (%.1f m)" % heros.global_position.y)
	var vie: int = joueur.personnage.obtenir_pv()
	for x: float in [12.0, -30.0]:
		heros.global_position = Vector3(x, 0.1, -92)
		await _secondes(3.0)
		_verifier(heros.is_on_floor() and heros.global_position.distance_to(Vector3(0, 0, -92)) < 6.0, "tombé en %d, il est rendu au pont (%s)" % [x, heros.global_position])
	_verifier(joueur.personnage.obtenir_pv() >= vie and heros.get_node("CombatJoueur").est_vivant(), "il n'a rien perdu")
	var gobelin := Apparition.creer("gobelin_des_mines")
	gobelin.position = Vector3(12, 0.1, -92)
	current_scene.add_child(gobelin)
	await _secondes(2.0)
	_verifier(not is_instance_valid(gobelin) or not gobelin.est_vivant(), "un gobelin poussé dedans meurt")
	_verifier(not is_instance_valid(gobelin) or gobelin.global_position.y > -0.5, "son corps reste à portée")


func _les_torches() -> void:
	print("\n-- Les torches --")
	var lieu: Lieu = current_scene.lieu
	var tout := lieu.find_children("*", "OmniLight3D", true, false).filter(func(t: Node) -> bool: return t.has_node("Flamme"))
	_verifier(lieu.torches.size() >= 12 and tout.size() > lieu.torches.size(), "%d s'éteignent, sur %d" % [lieu.torches.size(), tout.size()])
	lieu.eteindre_les_torches(1.0)
	await _secondes(0.7)
	_verifier(not lieu.torches[0].visible and lieu.torches[-1].visible, "une par une, la plus loin d'abord")
	await _secondes(1.0)
	_verifier(lieu.torches.all(func(t: Node3D) -> bool: return not t.visible), "toutes éteintes")
	_verifier(tout.any(func(t: Node3D) -> bool: return t.visible), "celles du tombeau brûlent encore")
	lieu.rallumer_les_torches(0.5)
	await _secondes(1.2)
	_verifier(lieu.torches.all(func(t: OmniLight3D) -> bool: return t.visible and t.light_energy > 3.0), "toutes rallumées")


# Ce qu'on en voit seulement : ses règles sont celles de la herse (test_herse.gd).
func _la_porte() -> void:
	print("\n-- La porte --")
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var porte: Node3D = current_scene.get_node("Vagues/Herse")
	heros.global_position = Lieu.place("depart")
	porte._deja_ouverte = false
	await _secondes(0.5)
	_verifier(porte._ouverte == 0.0, "fermée tant que personne n'approche")
	heros.global_position = Vector3(0, 0.1, 5)
	await _secondes(1.0)
	_verifier(porte._ouverte == 1.0, "elle s'ouvre devant le héros")
	current_scene.get_node("Vagues").commande(PackedStringArray(["1"]))
	await _secondes(1.0)
	_verifier(porte.baissee() and porte._ouverte == 0.0, "elle claque au début d'une manche")
	heros.global_position = Vector3(0, 0.1, 1.5)
	await _secondes(1.0)
	_verifier(porte.baissee() and porte._ouverte > 0.5, "elle s'écarte quand il passe")
	porte.casser()
	await _secondes(1.5)
	var planche: Node3D = porte._battants[0].get_node("PlancheG2")
	_verifier(planche.global_position.y < 0.5 and planche.global_position.z > 0.5, "cassée, ses planches tombent vers le tombeau")
	current_scene.get_node("Vagues").commande(PackedStringArray(["stop"]))


func _les_sons() -> void:
	print("\n-- Les sons --")
	var sons := root.get_node("Sons")
	var absents := PackedStringArray()
	for nom: String in sons.evenements:
		for fichier: String in sons.evenements[nom]["fichiers"]:
			if not (ResourceLoader.exists(fichier) and load(fichier) is AudioStream):
				absents.append(fichier)
	_verifier(absents.is_empty(), "tous les fichiers sont là %s" % " ; ".join(absents))
	_verifier("porte_brisee" in str(sons.evenements["herse_casse"]) and sons.evenements.has("tambour"), "la mine a les siens")
	change_scene_to_file("res://scenes/essai.tscn")
	await _secondes(1.0)
	_verifier(not "mines" in str(sons.evenements), "une autre carte retrouve les communs")
	_verifier(not sons.get_node("Jeu").musique_a_part, "et sa musique")
