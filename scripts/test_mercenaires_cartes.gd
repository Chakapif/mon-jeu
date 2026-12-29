extends SceneTree
## =============================================================================
## test_mercenaires_cartes.gd — Leurs corps, et les cartes où ils ne sont pas
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mercenaires_cartes.gd
## Court. Les corps : taille, poids, gestes, coup réglé sur le geste. Puis les trois vraies
## cartes, chargées comme en jeu : ni recruteur, ni siège sur la carte de jeu et sur
## Jeanzantest. Leur combat est dans test_mercenaires.gd. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const DONNEES := "res://scripts/bdd/data/mercenaires.json"
const TRIANGLES_MAX := 24000        # un combattant ; les magiciennes, une ou deux à la fois, ont droit à plus
const TRIANGLES_MAGICIENNE := 38000
const TAILLE := Vector2(1.85, 2.75)  # m : le héros en fait 2,16 ; l'arc et la hache dépassent un peu
const GESTES := ["Idle", "Running_A", "Death_A"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les mercenaires : leurs corps et les cartes ===")
	root.get_node("Sauvegarde").actif = false
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	for fiche: Dictionary in reglages["membres"] + reglages["en_plus"]:
		_tester_un_corps(fiche)
	_tester_le_recruteur(reglages["recruteur"]["modele"])
	for carte: String in ["jeu", "jeanzantest", "essai"]:
		await _tester_une_carte(carte)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _tester_un_corps(fiche: Dictionary) -> void:
	var nom: String = fiche["nom"]
	_verifier(not fiche["modele"].contains("kaykit"), "%s : %s" % [nom, fiche["modele"].get_file()])
	var modele: Node3D = load(fiche["modele"]).instantiate()
	_verifier(modele.find_children("*", "Skeleton3D", true, false).size() == 1, "%s : un seul squelette" % nom)
	var compte := _mesurer(modele)
	_verifier(compte["triangles"] <= (TRIANGLES_MAX if fiche.has("plante") else TRIANGLES_MAGICIENNE), "%s : %d triangles" % [nom, compte["triangles"]])
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	for geste: String in GESTES + [fiche["attaque"]]:
		_verifier(lecteur.has_animation(geste), "%s : le geste %s" % [nom, geste])
	if lecteur.has_animation(fiche["attaque"]):
		var duree := lecteur.get_animation(fiche["attaque"]).length
		_verifier(float(fiche.get("geste_s", fiche["delai_s"])) <= duree + 0.05, "%s : le coup porte pendant le geste (%.2f s sur %.2f)" % [nom, fiche["delai_s"], duree])
	if fiche.has("plante"):
		_verifier(compte["haut"] > TAILLE.x and compte["haut"] < TAILLE.y, "%s : %.2f m" % [nom, compte["haut"]])
		_verifier(modele.find_children("*_loin", "MeshInstance3D", true, false).size() == 1, "%s : une version simple pour le lointain" % nom)
		var arme: Node3D = load(fiche["plante"]).instantiate()
		_verifier(_mesurer(arme)["haut"] > float(fiche["enfonce_m"]) + 0.2, "%s : son arme se plante (%.2f m au-dessus de la prise)" % [nom, _mesurer(arme)["haut"]])
		arme.free()
	else:
		_verifier(fiche.has("souvenir"), "%s : ses runes restent" % nom)
	modele.free()


# La version simple ne se montre jamais en même temps que le reste : elle ne compte pas.
func _mesurer(modele: Node3D) -> Dictionary:
	var triangles := 0
	var haut := 0.0
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.name.ends_with("_loin"):
			continue
		haut = maxf(haut, maille.get_aabb().end.y)
		for i in maille.mesh.get_surface_count():
			triangles += maille.mesh.surface_get_array_index_len(i) / 3
	return {"triangles": triangles, "haut": haut}


func _tester_le_recruteur(chemin: String) -> void:
	var modele: Node3D = load(chemin).instantiate()
	_verifier(not chemin.contains("kaykit") and modele.find_children("*", "AnimationPlayer", true, false)[0].has_animation("Idle"), "le recruteur : %s, il respire" % chemin.get_file())
	modele.free()


# Jeanzantest est une instance de la scène d'essai : seule la vraie scène, chargée comme en
# jeu, prouve que rien n'y a changé.
func _tester_une_carte(carte: String) -> void:
	print("-- La vraie carte « %s » --" % carte)
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	if carte == "essai":  # éteint tant que l'utilisateur ne l'a pas vu
		_verifier(not Catalogue.systeme_actif("siege"), "éteint par défaut")
		Catalogue.forcer_systeme("chateau_cassable", true)
		Catalogue.forcer_systeme("siege", true)
	else:
		_verifier(not Catalogue.systeme_actif("siege"), "le système est éteint")
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 60:
		await process_frame
	_verifier(current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"], "la carte est ouverte")
	var ici := carte == "essai"
	_verifier(get_nodes_in_group("siege").is_empty() != ici, "un siège : %s" % ("oui" if ici else "aucun"))
	var recruteurs := current_scene.find_children("Recruteur", "", true, false)
	_verifier(recruteurs.is_empty() != ici, "un recruteur : %s" % ("oui" if ici else "aucun"))
	_verifier(get_nodes_in_group("mercenaires").is_empty(), "personne n'est recruté d'avance")
	if ici:
		for lecteur: AnimationPlayer in recruteurs[0].find_children("*", "AnimationPlayer", true, false):
			_verifier(lecteur.is_playing(), "le recruteur respire")
