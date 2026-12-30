extends SceneTree
## =============================================================================
## test_arene_comparer.gd — L'avant/après de l'arène : deux modèles, le même geste, le héros
## entre eux, et la réponse qui part à la galerie, même en retard
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arene_comparer.gd
## Les sujets sont écrits pour le test dans user://, et la fausse galerie de test_galerie.gd
## écoute sur un autre port : ni la vraie liste ni les vrais choix ne sont touchés.

const Arene := preload("res://scripts/galerie/arene.gd")
const Liaison := preload("res://scripts/galerie/liaison.gd")
const Comparer := preload("res://scripts/galerie/comparer.gd")
const ModeleBrut := preload("res://scripts/galerie/modele_brut.gd")
const TestGalerie := preload("res://scripts/test_galerie.gd")
const PORT := 18739
const PAS := 1.0 / 60.0
const DEPART := Vector3(12.0, 0.1, -7.0)
const VIEILLE := "res://assets/kaykit/adventurers/Assets/gltf/sword_1handed.gltf"
const MAELLE := "res://assets/habitants/maelle.glb"
const SUJETS := "user://test_comparer.json"
const HEROS_M := 1.7

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _arene: Node3D
var _expo: Node3D
var _faux = TestGalerie.FausseGalerie.new()
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== L'avant/après de l'arène ===")
	root.size = Vector2i(1280, 720)  # sans fenêtre, les panneaux seraient hors de l'écran
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	Liaison.port = PORT
	Liaison.en_attente = "user://test_comparer_en_attente.json"
	Comparer.memoire = "user://test_comparer_reponses.json"
	for vieux: String in [Liaison.en_attente, Comparer.memoire]:
		DirAccess.remove_absolute(vieux)
	_ecrire_les_sujets()
	Comparer.chemin = SUJETS
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	process_frame.connect(_faux.servir)
	_poser_le_monde()
	await _attendre(0.3)
	_arene.aller_ou_revenir()
	await _attendre(0.5)
	await _la_liste_eteinte()
	await _l_epee_en_main()
	await _repondre()
	await _le_geant()
	_le_journal()
	process_frame.disconnect(_faux.servir)
	_faux.arreter()
	_monde.free()
	for vieux: String in [Liaison.en_attente, Comparer.memoire, SUJETS]:
		DirAccess.remove_absolute(vieux)
	Comparer.chemin = "res://scripts/bdd/data/comparer.json"
	await _les_vrais_sujets()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _ecrire_les_sujets() -> void:
	var donnees: Dictionary = Comparer.donnees().duplicate(true)  # le porteur et les écarts du jeu
	donnees["sujets"] = [
		{"id": "essai-epee", "titre": "Épée", "groupe": "Armes", "question": "Laquelle ?",
			"avant": {"nom": "La vieille", "glb": VIEILLE, "comme": "epee", "tenu": true},
			"apres": {"nom": "La neuve", "objet": "epee", "tenu": true}},
		{"id": "essai-geant", "titre": "Géante", "groupe": "Habitants", "question": "Laquelle ?",
			"avant": {"montrer": "maelle"},
			"apres": {"nom": "Maëlle, dix fois", "glb": ProjectSettings.globalize_path(MAELLE), "echelle": 10.0}},
		{"id": "essai-absent", "titre": "Rien", "question": "?",
			"avant": {"glb": "res://nulle/part.glb"}, "apres": {"scene": "res://nulle/part.tscn"}},
	]
	FileAccess.open(SUJETS, FileAccess.WRITE).store_string(JSON.stringify(donnees))


func _poser_le_monde() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(600.0, 2.0, 600.0)
	sol.add_child(forme)
	sol.position.y = -1.0
	_monde.add_child(sol)
	var soleil := DirectionalLight3D.new()
	soleil.name = "Sun"
	_monde.add_child(soleil)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_heros.global_position = DEPART
	_arene = Arene.new()
	_monde.add_child(_arene)
	_expo = _arene.exposition


# --- Outils -------------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


# En vrai temps : le réseau et les fils à part ne suivent pas l'horloge du jeu.
func _jusqu_a(condition: Callable, limite_s := 30.0) -> bool:
	var fin := Time.get_ticks_msec() + int(limite_s * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await process_frame
	return condition.call()


func _partie(nom: String) -> void:
	print("--- [%.0f s] %s" % [Time.get_ticks_msec() / 1000.0, nom])


func _pose(id: String) -> bool:
	return _expo.rang >= 0 and _expo.sujets[_expo.rang]["id"] == id and _expo.examine >= 0


func _ids(titre: String) -> Array:
	for rubrique: Array in _arene.fenetre.rubriques():
		if rubrique[0] == titre:
			return rubrique[1].map(func(s: Dictionary) -> String: return s["id"])
	return []


func _rouvrir() -> void:
	_arene.fenetre.fermer()
	_heros.global_position = _arene.montreur.global_transform * Vector3(0.0, 0.1, 2.0)
	_arene.fenetre.ouvrir(_arene.montreur)
	await _jusqu_a(func() -> bool: return not _expo.sujets.is_empty())
	await _attendre(0.5)  # que la galerie ait répondu, ou pas


# Laisser le panneau se ranger, survoler, puis cliquer.
func _cliquer(bouton: Button) -> void:
	await _attendre(0.2)
	var ou := bouton.get_global_rect().get_center()
	var arrive := InputEventMouseMotion.new()
	arrive.position = ou
	arrive.global_position = ou
	root.push_input(arrive, true)
	await _attendre(0.05)
	for enfonce: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = enfonce
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic, true)
	await _attendre(0.1)


func _tenu(etal: Node3D) -> Node3D:
	var mains := etal.find_children("Tenu", "BoneAttachment3D", true, false)
	return mains[0].get_child(0) if mains.size() == 1 and mains[0].get_child_count() == 1 else null


# Le pied et le haut de chacun, et le héros, dans l'image.
func _tout_se_voit(avec_le_heros := true) -> bool:
	var camera: Camera3D = _expo._camera
	var points: Array[Vector3] = []
	if avec_le_heros:
		points.append_array([_heros.global_position, _heros.global_position + Vector3.UP * HEROS_M])
	for etal: Node3D in _expo.etals:
		for x: float in [-0.5, 0.5]:
			points.append(etal.to_global(Vector3(x * etal.largeur * 0.8, 0.05, 0.0)))
			points.append(etal.to_global(Vector3(x * etal.largeur * 0.8, etal.taille * 0.95, 0.0)))
	return camera.current and points.all(func(p: Vector3) -> bool:
		return camera.is_position_in_frustum(p) and Rect2(Vector2.ZERO, Vector2(root.size)).has_point(camera.unproject_position(p)))


func _entre_les_deux() -> bool:
	var ici: Vector3 = _expo.to_local(_heros.global_position)
	var etals: Array = _expo.etals
	return ici.x > etals[0].position.x + etals[0].largeur / 2.0 and ici.x < etals[1].position.x - etals[1].largeur / 2.0 \
		and absf(ici.z - etals[0].position.z) < 0.5


# --- Les parties --------------------------------------------------------------------------

func _la_liste_eteinte() -> void:
	_partie("la galerie éteinte")
	await _rouvrir()
	var fenetre: Node = _arene.fenetre
	_verifier(_expo.manque != "", "éteinte : une phrase le dit")
	_verifier(_ids(fenetre.AVANT_APRES) == ["essai-epee", "essai-geant"], "les avant/après sont là quand même, sauf celui qui n'a rien à montrer : %s" % [_ids(fenetre.AVANT_APRES)])


func _l_epee_en_main() -> void:
	_partie("l'épée en main")
	_arene.fenetre.choisir("essai-epee")
	_verifier(await _jusqu_a(_pose.bind("essai-epee")), "les deux arrivent")
	if not _pose("essai-epee"):
		return
	var etals: Array = _expo.etals
	_verifier(etals.size() == 2 and etals[0].position.x < etals[1].position.x and is_equal_approx(etals[0].position.z, etals[1].position.z),
		"côte à côte, sur la même ligne : l'ancienne à gauche, la neuve à droite")
	var vieille := _tenu(etals[0])
	var neuve := _tenu(etals[1])
	_verifier(vieille != null and vieille.scene_file_path == VIEILLE, "le porteur de gauche tient l'ancienne")
	_verifier(neuve != null and neuve.scene_file_path == str(Catalogue.obtenir_objet("epee")["modele"]), "celui de droite tient celle de la carte d'essai : %s" % [neuve.scene_file_path if neuve != null else "rien"])
	var siennes: Array = Catalogue.obtenir_pnj(str(Comparer.donnees()["porteur"]["pnj"])).get("equipement", []).map(
		func(objet: Dictionary) -> String: return objet["modele"])
	_verifier(etals.all(func(e: Node3D) -> bool: return e.find_children("*", "Node3D", true, false).all(
		func(n: Node3D) -> bool: return not n.scene_file_path in siennes)), "le porteur a laissé ses propres armes")
	_verifier(etals.all(func(e: Node3D) -> bool: return e.lecteur != null and e.taille > 0.8 and e.taille < 4.0), "deux porteurs à leur taille, avec leurs gestes")
	etals[1].clic_droit()
	_verifier(_expo._panneau.visible and _expo._panneau._du_choix.all(func(c: Control) -> bool: return not c.visible),
		"galerie éteinte : on regarde, sans bouton pour choisir")
	var frappes: Array = etals[1].gestes().filter(func(g: String) -> bool: return g.get_file() == "1H_Melee_Attack_Chop")
	var geste: String = frappes[0] if not frappes.is_empty() else etals[1].gestes()[-1]
	_expo.faire_le_geste(geste, true)
	await _attendre(0.2)
	_verifier(etals[0].lecteur.current_animation == geste and etals[1].lecteur.current_animation == geste, "le même geste des deux côtés : %s" % geste)
	_expo.voir("cote")
	await _attendre(0.2)
	_verifier(_entre_les_deux(), "le héros entre les deux")
	_verifier(_tout_se_voit(), "les deux, et le héros, entiers dans l'image")
	_expo.voir("heros")


func _repondre() -> void:
	_partie("répondre")
	_verifier(_faux.demarrer(PORT), "la fausse galerie écoute")
	await _rouvrir()
	_verifier(_expo.manque == "" and _ids(_arene.fenetre.AVANT_APRES).has("essai-epee"), "la galerie répond")
	_arene.fenetre.fermer()
	_verifier(_pose("essai-epee"), "l'épée est toujours là")
	if not _pose("essai-epee"):
		return
	_expo.etals[1].clic_droit()
	var prendre: Button = _expo._panneau._choix[0]
	_verifier(prendre.is_visible_in_tree() and not prendre.disabled, "les boutons pour choisir sont revenus")
	await _cliquer(prendre)
	_verifier(await _jusqu_a(func() -> bool: return _faux.recus.size() == 1, 10.0), "un clic sur « Je prends » part à la galerie")
	if _faux.recus.is_empty():
		return
	var recu: Dictionary = _faux.recus[0]
	_verifier(recu["sujet"] == "essai-epee" and recu["candidat"] == "2" and recu["reponse"] == "prends", "le bon sujet, le bon candidat : %s" % [recu])
	_verifier(recu.get("vu", {}).get("version") == Comparer.VERSION and recu["vu"].get("noms") == {"1": "La vieille", "2": "La neuve"}
		and str(recu.get("envoi", "")).length() >= 8, "avec ce qu'on avait sous les yeux, et un numéro d'envoi")
	await _jusqu_a(func() -> bool: return _expo.etals[1].candidat["reponse"] == "prends", 5.0)
	_verifier(_expo.etals[1].candidat["reponse"] == "prends" and _ids(_arene.fenetre.CHOISIS).has("essai-epee"), "il est répondu : il passe dans « Déjà choisis »")
	_verifier(not FileAccess.get_file_as_string(Comparer.chemin).contains("prends"), "rien n'est écrit dans les sujets")
	# Elle s'éteint entre deux clics : la réponse attend, puis repart.
	_faux.arreter()
	_expo.examiner(0)
	await _expo.repondre("peut-etre")
	_verifier(Liaison.attente().size() == 1 and _expo._panneau._etat.text == _expo.GARDE, "éteinte : la réponse est gardée, et c'est dit")
	_verifier(_faux.demarrer(PORT), "elle se rallume")
	await _expo.relire()
	_verifier(Liaison.attente().is_empty() and _faux.recus.size() == 2 and _faux.recus[1]["reponse"] == "peut-etre"
		and _faux.recus[1]["envoi"] != recu["envoi"], "elle est repartie toute seule, une fois")
	_verifier(_expo.etals[0].candidat["reponse"] == "peut-etre", "et elle se voit")
	await _expo.relire()
	_verifier(_faux.recus.size() == 2, "une réponse arrivée ne repart pas")


func _le_geant() -> void:
	_partie("une géante, dix fois le héros")
	var avant: Array = _expo.etals.map(func(e: Node3D) -> WeakRef: return weakref(e.pivot.get_child(0)))
	_expo.voir("entier")
	_expo.montrer_sujet("essai-geant")
	_verifier(await _jusqu_a(_pose.bind("essai-geant"), 60.0), "les deux arrivent")
	if not _pose("essai-geant"):
		return
	await _attendre(0.2)
	_verifier(avant.all(func(w: WeakRef) -> bool: return w.get_ref() == null) and _expo.etals.size() == 2, "deux modèles seulement : les précédents sont effacés")
	var geante: Node3D = _expo.etals[1]
	_verifier(geante.rempli() and geante.taille > 10.0 * 1.2 and geante.taille < 40.0, "la géante, à sa taille : %.1f m" % geante.taille)
	var rayon: float = _expo.reglages["arene"]["rayon_m"]
	_verifier(_expo.etals.all(func(e: Node3D) -> bool: return Vector2(absf(e.position.x) + e.largeur / 2.0, absf(e.position.z) + e.largeur / 2.0).length() < rayon),
		"les deux tiennent dans l'arène")
	_verifier(_tout_se_voit(false), "et dans l'image, entières")
	_expo.voir("cote")
	await _attendre(0.2)
	_verifier(_entre_les_deux() and _tout_se_voit(), "le héros entre les deux, tout se voit")
	_expo.voir("heros")
	var siennes := _plus_grande_image(geante)
	var vraies := _plus_grande_image(ModeleBrut.charger(FileAccess.get_file_as_bytes(MAELLE), 0), true)
	_verifier(siennes > 0 and siennes == vraies, "ses images gardent leur finesse : %d px (le fichier : %d px)" % [siennes, vraies])


func _le_journal() -> void:
	_partie("le journal")
	for attendu: String in ["[galerie] sujet essai-epee", "[galerie] avant/après essai-epee, n° 1", "tenu en main",
			"[galerie] geste essai-epee", "[galerie] vue : cote", "[galerie] choix essai-epee", "[galerie] réponse gardée dans",
			"[galerie] réponse gardée, renvoyée : essai-epee, peut-etre", "[galerie] sujet essai-geant"]:
		_verifier(_journal.any(func(ligne: String) -> bool: return ligne.contains(attendu)), "au journal : %s" % attendu)


func _plus_grande_image(ou: Node, liberer := false) -> int:
	var plus := 0
	if ou == null:
		return 0
	for maille: MeshInstance3D in ou.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.mesh.surface_get_material(i) as BaseMaterial3D
			if matiere != null and matiere.albedo_texture != null:
				plus = maxi(plus, maxi(matiere.albedo_texture.get_width(), matiere.albedo_texture.get_height()))
	if liberer:
		ou.free()
	return plus


# Le vrai fichier : chaque sujet se lit, chaque côté existe.
func _les_vrais_sujets() -> void:
	_partie("data/comparer.json")
	var lignes: Array = Comparer.donnees()["sujets"]
	# La liste peut être vide, quand tout est choisi : la rubrique ne se montre pas (fenetre_montreur.gd).
	_verifier(Comparer.sujets().size() == lignes.size(), "chaque sujet est montré (%d)" % lignes.size())
	for ligne: Dictionary in lignes:
		_verifier(Comparer.existe(ligne["avant"]) and Comparer.existe(ligne["apres"]), "%s : les deux côtés existent" % ligne["id"])
		_verifier(RegEx.create_from_string("^[a-z0-9][a-z0-9-]{0,60}$").search(ligne["id"]) != null, "%s : un nom que la galerie accepte" % ligne["id"])
	var monde := Node3D.new()
	root.add_child(monde)
	for ligne: Dictionary in lignes:
		for cote: String in Comparer.COTES:
			var chemin := Comparer.fichier(ligne[cote])
			var charge: Node3D = (load(chemin) as PackedScene).instantiate() if chemin != "" and ResourceLoader.exists(chemin) else null
			var fait := Comparer.poser(monde, ligne[cote], charge)
			_verifier(not fait.is_empty() and (not ligne[cote].get("tenu", false) or fait.has("tenu")), "%s, %s : posé%s" % [ligne["id"], cote, ", tenu en main" if fait.has("tenu") else ""])
	monde.free()
