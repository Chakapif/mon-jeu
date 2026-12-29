extends SceneTree
## =============================================================================
## test_petites_fenetres.gd — /fenetre : ajouter, enlever, déplacer, rouvrir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_petites_fenetres.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Petites := preload("res://scripts/petites_fenetres.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const FICHIER := "user://test_petites_fenetres.json"
const ECRANS := [Vector2i(1920, 1017), Vector2i(1280, 720), Vector2i(2560, 1440)]

var _echecs := 0
var _finies := 0  # parties allées au bout : une erreur de script en arrête une sans rien dire


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_petites_fenetres"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(carte := "essai") -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)


func _petites() -> Node:
	return get_first_node_in_group("petites_fenetres")


func _panneau(contenu: String) -> Control:
	for f: Dictionary in _petites().fenetres:
		if f["contenu"] == contenu:
			return _petites()._panneaux[f["id"]]
	return null


func _texte(contenu: String) -> String:
	var panneau := _panneau(contenu)
	return panneau.get_child(0).text if panneau != null else "(pas de fenêtre)"


func _dire(ligne: String) -> String:
	var dit := Commandes.executer(ligne)
	print("        %s -> %s" % [ligne, dit.get_slice("\n", 0)])
	return dit


func _lancer() -> void:
	_nettoyer()
	Petites.fichier = FICHIER
	await _ouvrir()
	await _chaque_contenu()
	await _comprendre()
	_rien_d_execute()
	await _les_chiffres()
	await _trois_ecrans()
	await _a_la_souris()
	await _rouvrir()
	await _fichier_abime()
	await _le_cout()
	await _ailleurs()
	_nettoyer()
	_verifier(_finies == 10, "les dix parties sont allées au bout (%d)" % _finies)
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _chaque_contenu() -> void:
	print("\n-- Chaque contenu --")
	_verifier(_petites().fenetres.is_empty() and _petites()._minuterie.is_stopped(), "rien au départ, et rien ne tourne")
	for contenu: String in _petites().reglages["contenus"]:
		_dire("/fenetre ajouter %s %s" % [contenu, "un essai" if contenu == "note" else "droite"])
		await _images(2)
		_verifier(_texte(contenu).strip_edges() not in ["", "(pas de fenêtre)"], "%s : « %s »" % [contenu, _texte(contenu).replace("\n", " | ")])
		_dire("/fenetre enlever " + contenu)
		_verifier(_panneau(contenu) == null, "%s : enlevée" % contenu)
	_verifier(_petites()._minuterie.is_stopped() and not root.get_node("Joueur").coup_donne.is_connected(_petites()._contenus._sur_coup),
		"plus rien à l'écran : plus rien ne tourne")
	_finies += 1


func _comprendre() -> void:
	print("\n-- Fautes de frappe et autres mots --")
	for cas: Array in [["/fenetre ajoutter degat sou la minimape", "degats", "minimap"], ["/fenetre mettre le temps des sorts à droite", "sorts", "droite"],
			["/fenetre chronomètre en bas à gauche", "chrono", "bas_gauche"], ["/fenetre affiche enemis au-dessus de la minimap", "ennemis", "minimap"]]:
		_dire(cas[0])
		var derniere: Dictionary = _petites().fenetres.back() if not _petites().fenetres.is_empty() else {}
		_verifier(derniere.get("contenu") == cas[1] and derniere.get("place") == cas[2], "compris : %s, %s" % [derniere.get("contenu"), derniere.get("place")])
	_dire("/fenetre deplacer dps haut gauche")
	_verifier(_petites().fenetres[0]["place"] == "haut_gauche", "déplacée")
	_dire("/fenetre ajouter degats droite")
	_verifier(_petites()._celles("degats").size() == 1 and _petites().fenetres[0]["place"] == "droite", "déjà là : elle change de place, sans doublon")
	var avant: int = _petites().fenetres.size()
	for ligne: String in ["/fenetre ajouter degats lune", "/fenetre ajouter bidule", "/fenetre enlever position", "/fenetre deplacer 99 droite", "/fenetre ajouter note"]:
		var recus := {"faire": ligne.get_slice(" ", 1), "suite": " ".join(ligne.split(" ").slice(2))}
		_verifier(Commandes.refus_de("fenetre", recus) == "", "la porte connaît l'action")
		var reponse: Dictionary = await Commandes.appeler("fenetre", recus)
		_verifier(not reponse["ok"] and _petites().fenetres.size() == avant, "%s : refusé, %s" % [ligne, reponse["texte"].get_slice("\n", 0)])
	_verifier(not Commandes.change_la_partie("fenetre"), "la porte ne copie pas la partie pour ça")
	_verifier(Aide.se_lit("/fenetre") and "/fenetre ajouter heure" in _dire("/fenetre"), "/fenetre seul : la liste, chat ouvert")
	_dire("/fenetre enlever tout")
	_verifier(_petites().fenetres.is_empty(), "tout est enlevé")
	# Le compteur d'images, s'il est sur cette carte (affiche_fps.gd).
	var compteur := get_first_node_in_group("affiche_fps")
	_dire("/fenetre ajouter fps au-dessus de la minimap")
	if compteur != null:
		_verifier(compteur.visible and _petites().fenetres.is_empty(), "les images par seconde : le compteur de la minimap, sans copie")
		_dire("/fenetre deplacer fps droite")
		_verifier(not compteur.visible and _panneau("images") != null, "ailleurs : une fenêtre, et le compteur s'éteint")
		_dire("/fenetre deplacer fps minimap")
		_verifier(compteur.visible and _petites().fenetres.is_empty(), "retour au-dessus de la minimap")
	else:
		_verifier(_petites().fenetres[0]["place"] == "minimap", "pas de compteur ici : sous la minimap")
	_dire("/fenetre enlever tout")
	_finies += 1


func _rien_d_execute() -> void:
	print("\n-- Une note n'est que du texte --")
	for note: String in ["[b]gras[/b] [img]res://icon.svg[/img]", "{vie} %d %s $Player get_tree().quit()", "rendez-vous à 20:30, a = b", "<b>x</b> /kill"]:
		_dire("/fenetre ajouter note " + note)
		_verifier(_texte("note") == note and _panneau("note").get_child(0) is Label, "écrite telle quelle : %s" % _texte("note"))
		_dire("/fenetre enlever note")
	_dire("/fenetre ajouter note droite : acheter des potions")
	_verifier(_texte("note") == "acheter des potions" and _petites().fenetres[0]["place"] == "droite", "la place devant « : »")
	_dire("/fenetre ajouter note " + "é".repeat(400))
	_verifier(_petites().fenetres.size() == 2 and _petites().fenetres[-1]["texte"] == "é".repeat(120), "trop longue : coupée")
	var hauteur: float = _petites()._panneaux[_petites().fenetres[-1]["id"]].get_combined_minimum_size().y
	_verifier(hauteur < 200.0, "elle tient en quelques lignes : %d px" % hauteur)
	_dire("/fenetre ajouter note trois")
	_dire("/fenetre ajouter note quatre")
	_verifier(_petites()._celles("note").size() == 3, "trois notes au plus")
	_dire("/fenetre enlever tout")
	for nom: String in ["personnage", "OS.get_name()", "../Joueur:vague", "res://scripts/joueur.gd"]:
		_dire("/fenetre ajouter " + nom)
	_verifier(_petites().fenetres.is_empty(), "un nom hors de la liste ne montre rien")
	_finies += 1


func _les_chiffres() -> void:
	print("\n-- Les chiffres --")
	var joueur := root.get_node("Joueur")
	var heros := get_first_node_in_group("joueur") as Node3D
	for contenu: String in ["degats", "cible", "ennemis", "chrono"]:
		_dire("/fenetre ajouter " + contenu)
	var avant := _texte("ennemis")
	var ennemi: Node3D = get_first_node_in_group("panneau_f1").appeler("squelette_guerrier")
	await _images(5)
	get_first_node_in_group("ciblage").choisir(ennemi)
	joueur.coup_donne.emit(ennemi, "coup", 300, 300, "", false)
	heros.get_node("Regeneration").signaler_combat()
	await _images(40)
	_verifier(_texte("degats") != "Dégâts : 0 /s", _texte("degats"))
	_verifier(ennemi.personnage.obtenir_nom() in _texte("cible") and " m" in _texte("cible"), _texte("cible").replace("\n", " | "))
	_verifier(_texte("ennemis") != avant, "%s, puis %s" % [avant, _texte("ennemis")])
	_verifier(_texte("chrono").begins_with("Combat :"), _texte("chrono"))
	ennemi.queue_free()
	await _images(400)
	_verifier(_texte("degats") == "Dégâts : 0 /s", "six secondes plus tard : %s" % _texte("degats"))
	_dire("/fenetre enlever tout")
	_finies += 1


# Les fenêtres sur ce qu'elles ne doivent pas couvrir, ou l'une sur l'autre.
func _genes() -> Array:
	var genes := []
	var ecran := root.get_visible_rect()
	var hud := current_scene.get_node("Hud")
	var autres := {"sorts": hud.barre_sorts, "objets": hud._barre_objets, "boutons": hud.barre_actions,
		"minimap": current_scene.get_node("Minimap/ZoneMinimap"), "vie": hud.get_node("Racine/ZoneVitales"),
		"chat": get_first_node_in_group("terminal")._cadre}
	var vues := {}
	for f: Dictionary in _petites().fenetres:
		var panneau: Control = _petites()._panneaux[f["id"]]
		if not panneau.visible:
			genes.append("%s cachée" % f["contenu"])
			continue
		var ici := panneau.get_global_rect()
		if not ecran.encloses(ici):
			genes.append("%s sort de l'écran %s" % [f["contenu"], ici])
		for nom: String in autres:
			if autres[nom].is_visible_in_tree() and ici.intersects(autres[nom].get_global_rect()):
				genes.append("%s sur %s" % [f["contenu"], nom])
		for nom: String in vues:
			if ici.intersects(vues[nom]):
				genes.append("%s sur %s" % [f["contenu"], nom])
		vues["%s n° %d" % [f["contenu"], f["id"]]] = ici
	return genes


# Celles qui vont sous la minimap et n'ont pas la largeur de son cadre (quatre pixels de plus dans
# le style sobre), et celles dont le texte ne tient pas.
func _largeurs() -> Array:
	var genes := []
	var cadre: float = current_scene.get_node("Minimap/ZoneMinimap/Cadre").size.x
	for f: Dictionary in _petites().fenetres:
		var panneau: Control = _petites()._panneaux[f["id"]]
		var etiquette: Label = panneau.get_child(0)
		if _petites().reglages["contenus"][f["contenu"]]["place"] == "minimap" and absf(panneau.size.x - cadre) > 4.0:
			genes.append("%s : %d au lieu de %d" % [f["contenu"], panneau.size.x, cadre])
		var texte: float = etiquette.get_theme_font("font").get_multiline_string_size(etiquette.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			etiquette.get_theme_font_size("font_size")).x
		if f["contenu"] != "note" and texte > etiquette.size.x:
			genes.append("%s coupé : %d dans %d" % [f["contenu"], texte, etiquette.size.x])
	return genes


func _trois_ecrans() -> void:
	print("\n-- Trois écrans, chaque style --")
	for ligne: String in ["degats", "sorts bas gauche", "cible", "ennemis droite", "heure", "chrono bas droite", "note gauche : potions, puis le boss", "position haut gauche"]:
		_dire("/fenetre ajouter " + ligne)
	_verifier(_petites().fenetres.size() == 8, "huit fenêtres")
	_verifier("maximum" in _dire("/fenetre ajouter note une de trop"), "pas neuf")
	var chat := get_first_node_in_group("terminal")
	var habillage := current_scene.get_node("ThemeInterface")
	for style: Dictionary in habillage.themes:
		habillage.choisir(style["id"])
		await _images(3)
		_verifier(_largeurs().is_empty(), "%s : sous la minimap, la largeur de son cadre, et aucun texte coupé %s" % [style["nom"], _largeurs()])
		for taille: Vector2i in ECRANS:
			root.size = taille
			await _images(6)
			var genes := _genes()
			chat.ouvrir()
			await _images(6)
			genes.append_array(_genes())
			chat.fermer()
			await _images(2)
			_verifier(genes.is_empty(), "%s, %s : rien ne se couvre %s" % [style["nom"], taille, genes])
	habillage.choisir("fer")
	_finies += 1


func _souris(quoi: InputEventMouse, ou: Vector2) -> void:
	quoi.position = ou
	quoi.global_position = ou
	root.push_input(quoi, true)


func _bouton(ou: Vector2, enfonce: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = enfonce
	clic.button_mask = MOUSE_BUTTON_MASK_LEFT if enfonce else 0
	_souris(clic, ou)


func _tirer(de: Vector2, vers: Vector2) -> void:
	_bouton(de, true)
	for i in 10:
		var geste := InputEventMouseMotion.new()
		geste.button_mask = MOUSE_BUTTON_MASK_LEFT
		geste.relative = (vers - de) / 10.0
		_souris(geste, de.lerp(vers, (i + 1) / 10.0))
	_bouton(vers, false)


func _a_la_souris() -> void:
	print("\n-- À la souris --")
	_dire("/fenetre enlever tout")
	root.size = Vector2i(1280, 720)
	_dire("/fenetre ajouter degats droite")
	await _images(6)
	var panneau := _panneau("degats")
	var avant := panneau.position
	var milieu := panneau.get_global_rect().get_center()
	_verifier(panneau.mouse_filter == Control.MOUSE_FILTER_IGNORE and panneau.get_child(0).mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"en jeu, elle laisse passer les clics")
	_tirer(milieu, milieu + Vector2(-300, 60))
	await _images(4)
	_verifier(panneau.position == avant, "en jeu, la souris ne la bouge pas")
	var chat := get_first_node_in_group("terminal")
	chat.ouvrir()
	await _images(4)
	_tirer(milieu, milieu + Vector2(-300, 60))
	await _images(4)
	_verifier(panneau.position.distance_to(avant + Vector2(-300, 60)) < 2.0 and _petites().fenetres[0]["place"] == "souris",
		"chat ouvert, elle suit la souris : de %s à %s" % [avant, panneau.position])
	# Lâchée sur la minimap : elle se met à côté.
	var ici := panneau.get_global_rect().get_center()
	_tirer(ici, current_scene.get_node("Minimap/ZoneMinimap").get_global_rect().get_center())
	await _images(4)
	_verifier(_genes().is_empty(), "lâchée sur la minimap : à côté, en %s %s" % [panneau.position, _genes()])
	ici = panneau.get_global_rect().get_center()
	_tirer(ici, Vector2(1100, 560))
	chat.fermer()
	await _images(4)
	_verifier(panneau.mouse_filter == Control.MOUSE_FILTER_IGNORE, "chat fermé, les clics passent de nouveau")
	_finies += 1


func _rouvrir() -> void:
	print("\n-- La fois d'après --")
	var place := _panneau("degats").position
	_dire("/fenetre ajouter note retrouver le loup")
	await _ouvrir()
	_verifier(_petites().fenetres.size() == 2 and _panneau("degats").position == place, "elle est là où on l'a mise : %s" % _panneau("degats").position)
	_verifier(_texte("note") == "retrouver le loup", "la note aussi")
	root.size = Vector2i(1920, 1017)
	await _images(6)
	var ecran := root.get_visible_rect().size
	_verifier(_panneau("degats").position == place + ecran - Vector2(1280, 720), "fenêtre du jeu agrandie : à la même distance du coin")
	root.size = Vector2i(1280, 720)
	var vie := root.get_node("Sauvegarde").get("compte") as Dictionary
	_verifier(not str(vie).contains("retrouver le loup"), "rien dans la sauvegarde")
	_finies += 1


func _fichier_abime() -> void:
	print("\n-- Fichier abîmé ou absent --")
	for texte: String in ["{pas du json", "[]", '{"fenetres": 3}', "x".repeat(30000)]:
		await _avec_le_fichier(texte)
		_verifier(_petites() != null and _petites().fenetres.is_empty(), "« %s » : le jeu s'ouvre, sans fenêtre" % texte.left(20))
	_verifier(Array(DirAccess.get_files_at("user://")).any(func(f: String) -> bool: return f.begins_with("test_petites_fenetres.json.abime-")), "l'abîmé est mis de côté")
	await _avec_le_fichier(JSON.stringify({"fenetres": [12, {"contenu": "OS", "place": "droite"}, {"contenu": "heure", "place": "res://x"},
		{"contenu": "cible", "place": "souris", "coin": [1], "x": 3, "y": "la"}, {"contenu": "degats", "place": "souris", "coin": [1, 1], "x": 1e300, "y": 0},
		{"contenu": "note", "place": "droite", "texte": 4}, {"contenu": "position", "place": "souris", "coin": [0, 0], "x": 9000, "y": -9000}, {"contenu": "heure", "place": "droite"}]}))
	_verifier(_petites().fenetres.map(func(f: Dictionary) -> String: return f["contenu"]) == ["position", "heure"] and _genes().is_empty(),
		"les lignes fausses sont laissées de côté : %s" % [_petites().fenetres])
	DirAccess.remove_absolute(FICHIER)
	await _ouvrir()
	_verifier(_petites().fenetres.is_empty(), "fichier absent : rien, et le jeu s'ouvre")
	_finies += 1


func _avec_le_fichier(texte: String) -> void:
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	fichier.store_string(texte)
	fichier.close()
	await _ouvrir()


func _le_cout() -> void:
	print("\n-- Le coût --")
	for contenu: String in _petites().reglages["contenus"]:
		_dire("/fenetre ajouter %s %s" % [contenu, "x" if contenu == "note" else ""])
	await _images(10)
	_verifier(_petites()._minuterie.wait_time >= 0.5 and not _petites().is_processing() and not _petites().is_physics_processing(), "deux mises à jour par seconde, rien à chaque image")
	var temps := []
	for i in 50:
		var debut := Time.get_ticks_usec()
		_petites()._ecrire_les_textes()
		temps.append(Time.get_ticks_usec() - debut)
	temps.sort()
	print("MESURE toutes les fenêtres, une mise à jour : %d µs au milieu, %d au pire" % [temps[25], temps[-1]])
	var debut_place := Time.get_ticks_usec()
	_petites()._placer()
	print("MESURE un placement de %d fenêtres : %d µs" % [_petites().fenetres.size(), Time.get_ticks_usec() - debut_place])
	_verifier(temps[25] < 1000, "moins d'une milliseconde")
	_dire("/fenetre enlever tout")
	_finies += 1


func _ailleurs() -> void:
	print("\n-- Ailleurs --")
	for carte: String in ["jeanzantest", "jeu"]:
		await _ouvrir(carte)
		_verifier(_petites() == null, "%s : pas de petites fenêtres" % carte)
	_finies += 1
