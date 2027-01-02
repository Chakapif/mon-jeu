extends SceneTree
## =============================================================================
## test_carte_chateaux.gd — La carte des châteaux : les rangées, parler à quelqu'un, noter, tout garder
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_carte_chateaux.gd
## Avec un faux paquet et un faux classement, fabriqués ici : les vrais ne sont pas dans le dépôt. Le paquet passe par
## le même chemin que le vrai (un .import qui désigne une scène de Godot). On parle, on note à la touche d'un
## clavier QWERTZ, on écrit un commentaire accentué, puis on rouvre. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Classement := preload("res://scripts/carte_chateaux/classement.gd")
const Reponses := preload("res://scripts/carte_chateaux/reponses.gd")
const PRESENTATION := "res://scripts/bdd/data/mondes/chateaux/presentation.json"

var _echecs := 0
var _ici := ""
var _carte: Node3D


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	_echecs += int(not ok)


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	_ici = OS.get_user_data_dir().path_join("test_carte_chateaux_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_ici)
	Classement.dossiers = [_ici]
	Reponses.chemin = _ici.path_join("reponses.jsonl")
	print("--- Sans paquet ni classement ---")
	_verifier(Cartes.CARTES["chateaux"]["menu"] == false, "elle n'est pas dans le menu")
	_verifier(_dehors(), "elle ne part pas chez les joueurs (dehors.txt)")
	await _ouvrir()
	_verifier(_carte.allee == null and _carte.has_node("Manque"), "la carte s'ouvre et dit ce qui manque")
	print("--- Avec trois trônes et un chevalier ---")
	_fabriquer()
	await _ouvrir()
	if _carte.allee == null:
		_verifier(false, "les rangées sont là : " + str(_carte.get_node("Manque").get_child(0).text))
	else:
		await _regarder_les_rangees()
		await _parler()
		await _ecrire()
		await _visiter()
		await _rouvrir()
	_ranger()
	print("=== CARTE DES CHÂTEAUX : %s ===" % ("OK" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _dehors() -> bool:
	var lignes := FileAccess.get_file_as_string("res://outils/livraison/dehors.txt").split("\n")
	return ["scripts/bdd/data/mondes/chateaux", "scripts/carte_chateaux", "scenes/mondes/chateaux.tscn"].all(
		func(l: String) -> bool: return l in lignes)


func _ouvrir() -> void:
	if current_scene != null:
		unload_current_scene()
		await process_frame
	change_scene_to_file(Cartes.CARTES["chateaux"]["scene"])
	for i in 30:
		await process_frame
	_carte = current_scene
	# Le premier modèle et son voisin se chargent en tâche de fond.
	for i in 600:
		if _carte.allee == null or _carte.allee.places[0].prete() and _carte.allee.places[1].prete():
			break
		await process_frame


func _regarder_les_rangees() -> void:
	var places: Array = _carte.allee.places
	_verifier(places.map(func(p: Node3D) -> String: return p.fiche["id"]) == ["t1", "t2", "t4", "c1"], "dans l'ordre du classement ; ni le moins de 7, ni celui sans fichier")
	_verifier(places[0].prete() and places[1].prete(), "le premier et son voisin sont chargés")
	_verifier(not places[2].prete() and not places[3].prete(), "pas les autres")
	_verifier(is_equal_approx(places[0].fiche["taille"].y, 1.9), "il a la hauteur écrite dans les données")
	var boite := AABB()
	for maille: MeshInstance3D in places[0].get_node("Modele").find_children("*", "MeshInstance3D", true, false):
		boite = maille.global_transform * maille.get_aabb()
	_verifier(absf(boite.position.y - places[0].socle) < 0.01 and absf(boite.size.y - 1.9) < 0.01, "il est posé sur son socle, à sa taille (%.2f m)" % boite.size.y)
	var x := places[0].global_position.x as float
	_verifier(places[1].global_position.x - places[0].largeur / 2.0 - places[1].largeur / 2.0 - x > 3.9, "on passe entre deux trônes")
	_verifier(places[3].global_position.z < places[0].global_position.z - 10.0, "les chevaliers sont derrière, sur leur rangée")
	var rayon := PhysicsRayQueryParameters3D.create(boite.get_center() + Vector3(0, 0, 5), boite.get_center(), 1)
	_verifier(not root.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty(), "on ne passe pas au travers")
	_verifier(_carte.allee.quelqu_un(places[3]).corps == "", "le chevalier parle lui-même")


func _parler() -> void:
	var allee: Node3D = _carte.allee
	var joueur: Node3D = _carte.get_node("Player")
	_verifier(joueur.global_position.distance_to(allee.quelqu_un(allee.places[0]).global_position) < 4.0, "on commence devant le premier, à portée de voix")
	_carte.get_node("Dialogue")._ouvrir(allee.quelqu_un(allee.places[1]))
	await process_frame
	# Trop loin du deuxième : la fenêtre se referme seule.
	_carte.visite.aller(1)
	await physics_frame
	_carte.get_node("Dialogue")._ouvrir(allee.quelqu_un(allee.places[1]))
	await process_frame
	var fenetre: CanvasLayer = _carte.fenetre
	_verifier(fenetre.est_ouverte(), "parler ouvre la fenêtre")
	_verifier(fenetre._phrase.text == "Deuxième sur cinq, entre « Un » et « Quatre ». Quelle note lui donnes-tu, de 0 à 9 ?", "il dit sa place et ses voisins : " + fenetre._phrase.text)
	# La touche du 7, rangée du haut d'un clavier suisse : sans majuscule elle écrit « 7 », avec elle « / ».
	_touche(KEY_7, KEY_SLASH, 0)
	await process_frame
	_verifier(fenetre.reponses.note("serie/2") == 7, "la touche du 7 donne 7, par sa place")
	fenetre.noter(8)
	fenetre.comparer(-1)
	fenetre.comparer(1)


func _ecrire() -> void:
	var fenetre: CanvasLayer = _carte.fenetre
	fenetre.commentaire.grab_focus()
	await process_frame
	_verifier(paused, "le jeu attend pendant qu'on écrit")
	for lettre in "très beau, 9 € où ça":
		_touche(KEY_NONE, KEY_NONE, lettre.unicode_at(0))
	await process_frame
	_verifier(fenetre.commentaire.text == "très beau, 9 € où ça", "les accents passent : " + fenetre.commentaire.text)
	_verifier(fenetre.reponses.note("serie/2") == 8, "un chiffre écrit n'est pas une note")
	_touche(KEY_ENTER, KEY_ENTER, 0)
	await process_frame
	_verifier(not paused, "Entrée rend le jeu")
	var lignes := _lignes()
	_verifier(lignes.size() == 5, "cinq réponses, cinq lignes, rien d'effacé (%d)" % lignes.size())
	if lignes.size() == 5:
		_verifier(lignes[0]["note"] == 7 and lignes[1]["note"] == 8 and lignes[1]["identifiant"] == "serie/2" and lignes[1]["rangee"] == "trones", "les deux notes, avec le modèle et sa rangée")
		_verifier(lignes[2].get("mieux_que") == "serie/1" and lignes[3].get("moins_bien_que") == "serie/4" and not lignes[2].has("note"), "mieux que l'un, moins bien que l'autre")
		_verifier(lignes[4]["commentaire"] == "très beau, 9 € où ça", "le commentaire, accents compris")
		_verifier(lignes.map(func(l: Dictionary) -> String: return l["envoi"]).all(func(e: String) -> bool: return e.length() == 32) and lignes[0]["envoi"] != lignes[1]["envoi"], "chaque ligne a son numéro")
		_verifier(RegEx.create_from_string("^\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d[+-]\\d\\d:\\d\\d$").search(lignes[0]["heure"]) != null, "et son heure, avec le fuseau : " + lignes[0]["heure"])
	_touche(KEY_ESCAPE, KEY_ESCAPE, 0)
	await process_frame
	_verifier(not fenetre.est_ouverte(), "Échap la ferme")


func _visiter() -> void:
	var allee: Node3D = _carte.allee
	_carte.visite.aller(1)
	for i in 120:
		await process_frame
	_verifier(allee.regarde == allee.places[2] and allee.places[2].prete(), "« Suivant » mène au troisième, et le charge")
	_verifier(not allee.places[0].prete(), "le premier a rendu sa mémoire")
	_carte.visite.basculer_de_loin()
	await process_frame
	_verifier(_carte.visite.camera.current, "« De loin » change de vue")
	_carte.visite.basculer_de_loin()
	_verifier(not _carte.visite.camera.current, "et la rend")
	_carte.visite.aller(1)
	_carte.visite.aller(1)
	_verifier(allee.regarde == allee.places[0], "au bout, on revient au premier")


func _rouvrir() -> void:
	# Une ligne coupée par un arrêt du jeu ne gêne ni la lecture ni la suivante.
	var fichier := FileAccess.open(Reponses.chemin, FileAccess.READ_WRITE)
	fichier.seek_end()
	fichier.store_string("{\"heure\": \"20")
	fichier.close()
	# Le classement a changé : le deuxième est passé premier.
	_classer(["t2", "t1", "t3", "t4", "t5"])
	await _ouvrir()
	_verifier(_carte.allee.places[0].fiche["id"] == "t2", "à la réouverture, l'ordre est celui du jour")
	_carte.get_node("Dialogue")._ouvrir(_carte.allee.quelqu_un(_carte.allee.places[0]))
	await process_frame
	_verifier(_carte.fenetre._phrase.text == "Premier sur cinq, devant « Un ». Ta dernière note : 8. Tu peux la changer.", "il se souvient : " + _carte.fenetre._phrase.text)
	_verifier(_carte.fenetre.commentaire.text == "très beau, 9 € où ça", "du commentaire aussi")
	_carte.fenetre.noter(9)
	_verifier(_lignes().size() == 6 and _lignes()[5]["note"] == 9, "la ligne coupée n'a rien abîmé")
	_carte.fenetre.fermer()


func _touche(place: Key, sens: Key, lettre: int) -> void:
	for appui: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = place
		touche.keycode = sens
		touche.unicode = lettre if appui else 0
		touche.pressed = appui
		root.push_input(touche)


func _lignes() -> Array:
	var lues := []
	for ligne in FileAccess.get_file_as_string(Reponses.chemin).split("\n", false):
		var analyseur := JSON.new()
		if analyseur.parse(ligne) == OK:
			lues.append(analyseur.data)
	return lues


# --- Le faux paquet, le faux classement ---------------------------------------------------------

func _fabriquer() -> void:
	var presentation: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PRESENTATION))
	presentation["modeles"] = {}
	var paquet := PCKPacker.new()
	paquet.pck_start(_ici.path_join(presentation["paquet"]))
	var tailles := {}
	for id: String in ["t1", "t2", "t3", "t4", "c1"]:
		presentation["modeles"][id] = {"hauteur_m": 1.9}
		tailles[id] = {"bas": [-1, -2, -1], "taille": [2, 4, 2], "triangles": 12, "images_mo": 0.0}
		var racine := Node3D.new()
		var maille := MeshInstance3D.new()
		maille.mesh = BoxMesh.new()
		(maille.mesh as BoxMesh).size = Vector3(2, 4, 2)
		racine.add_child(maille)
		maille.owner = racine
		var scene := PackedScene.new()
		scene.pack(racine)
		var dossier := Classement.RACINE + id + "/"
		_ajouter(paquet, scene, dossier + id + ".scn")
		var corps := ConcavePolygonShape3D.new()
		corps.set_faces(maille.mesh.get_faces())
		_ajouter(paquet, corps, dossier + "corps.res")
		racine.free()
		_ecrire_dans(paquet, dossier + id + ".gltf.import", "[remap]\n\nimporter=\"scene\"\nimporter_version=1\ntype=\"PackedScene\"\npath=\"%s\"\n" % (dossier + id + ".scn"))
	_ecrire_dans(paquet, Classement.RACINE + "modeles.json", JSON.stringify(tailles))
	paquet.flush()
	Classement.reglages = _ici.path_join("presentation.json")
	FileAccess.open(Classement.reglages, FileAccess.WRITE).store_string(JSON.stringify(presentation))
	_classer(["t1", "t2", "t3", "t4", "t5"])


# t3 est sous 7 ; t5 est classé, mais son fichier manque.
func _classer(ordre: Array) -> void:
	var noms := {"t1": "Un", "t2": "Deux", "t3": "Trois", "t4": "Quatre", "t5": "Cinq"}
	var trones := []
	for id: String in ordre:
		trones.append({"id": id, "identifiant": "serie/" + id.right(1), "nom": noms[id], "auteur": "Quelqu'un", "licence": "CC0",
			"place": trones.size() + 1, "note": 9.0, "sept": id != "t3", "pris": false, "fichier": "x" if id != "t5" else null})
	FileAccess.open(_ici.path_join("notes-courantes.json"), FileAccess.WRITE).store_string(JSON.stringify({"heure": "2027-01-02T20:43:00+01:00", "rangees": {
		"trones": {"titre": "Les trônes", "modeles": trones},
		"chevaliers": {"titre": "Les chevaliers", "modeles": [{"id": "c1", "identifiant": "chevaliers/1", "nom": "Sire Essai", "place": 1, "note": 10.0, "sept": true, "pris": true, "fichier": "x"}]}}}))


func _ajouter(paquet: PCKPacker, ressource: Resource, ou: String) -> void:
	var ici := _ici.path_join(ou.trim_prefix(Classement.RACINE).replace("/", "_"))
	ResourceSaver.save(ressource, ici)
	paquet.add_file(ou, ici)


func _ecrire_dans(paquet: PCKPacker, ou: String, texte: String) -> void:
	var ici := _ici.path_join(ou.trim_prefix(Classement.RACINE).replace("/", "_"))
	FileAccess.open(ici, FileAccess.WRITE).store_string(texte)
	paquet.add_file(ou, ici)


func _ranger() -> void:
	if current_scene != null:
		unload_current_scene()
	for fichier in DirAccess.get_files_at(_ici):
		if not fichier.ends_with(".pck"):  # encore ouvert par le moteur
			DirAccess.remove_absolute(_ici.path_join(fichier))
