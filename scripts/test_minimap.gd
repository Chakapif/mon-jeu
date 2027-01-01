extends SceneTree
## =============================================================================
## test_minimap.gd — Minimap, grande carte, et fraîcheur de l'image du monde
## =============================================================================
##   godot --headless --path . -s res://scripts/test_minimap.gd

const CarteLib := preload("res://outils/carte_lib.gd")
const FAUX_PNJ := "extends Node3D\nvar etat := \"\"\nfunc etat_quete() -> String:\n\treturn etat\n"
const FAUX_POSTES := "extends Node\nvar postes: Array = []\nfunc obtenir_postes() -> Array:\n\treturn postes\n"

var _nb_tests := 0
var _nb_echecs := 0
var _main: Node
var _joueur: CharacterBody3D
var _mini: Control
var _carte: CanvasLayer
var _grande: Control


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de la minimap et de la carte ===")
	_tester_fraicheur()
	root.size = Vector2i(1280, 720)
	_main = load("res://scenes/main.tscn").instantiate()
	var hud := _main.get_node("Hud")
	if not hud.has_signal("carte_demandee"):
		hud.add_user_signal("carte_demandee")  # ce que fera le bouton du HUD
	root.add_child(_main)
	_joueur = _main.get_node("Player")
	_mini = _main.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	_carte = _main.get_node("Carte")
	_grande = _carte.vue
	await _images(20)
	await _tester_positions()
	await _tester_mort()
	await _tester_pnj()
	_tester_postes()
	await _tester_epreuve()
	await _tester_clics()
	await _tester_carte()
	await _mesurer_cout()
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _reperes(vue: Control, genre: String) -> Array:
	return vue.reperes().filter(func(r): return r.genre == genre)


## Le repère de ce genre placé à cette position du monde, ou {}.
func _repere_en(vue: Control, genre: String, monde: Vector2) -> Dictionary:
	for r in _reperes(vue, genre):
		if r.monde.distance_to(monde) < 0.05:
			return r
	return {}


func _noeud_scripte(code: String, noeud: Node, groupe: String) -> Node:
	var script := GDScript.new()
	script.source_code = code
	script.reload()
	noeud.set_script(script)
	noeud.add_to_group(groupe)
	_main.add_child(noeud)
	return noeud


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


func _tester_fraicheur() -> void:
	var perimes := CarteLib.perimes()
	_verifier(perimes.is_empty(), "carte à jour (sinon : relancer outils/generer_carte.gd) %s" % perimes)
	# Le contrôle doit échouer si le terrain change, puis repasser au vert.
	var copie := "user://test_modifications.json"
	var checksum := "user://test_carte_checksum.json"
	var texte := FileAccess.get_file_as_string("res://outils/terrain_modifications.json")
	_ecrire(copie, texte)
	_ecrire(checksum, JSON.stringify(CarteLib.sommes_actuelles([copie])))
	_verifier(CarteLib.perimes(checksum, [copie]).is_empty(), "copie du terrain : à jour")
	_ecrire(copie, texte.replace("\"fond_y\": -3.0", "\"fond_y\": -4.0"))
	_verifier(CarteLib.perimes(checksum, [copie]) == PackedStringArray([copie]), "terrain modifié : carte périmée")
	_ecrire(copie, texte.replace("\n", "\r\n"))
	_verifier(CarteLib.perimes(checksum, [copie]).is_empty(), "terrain rétabli (fins de ligne Windows) : à jour")
	DirAccess.remove_absolute(copie)
	DirAccess.remove_absolute(checksum)


func _un_ennemi() -> Node3D:
	for n in get_nodes_in_group("ennemis"):
		if n.has_method("est_vivant") and n.est_vivant():
			return n
	var nouveau: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	_main.add_child(nouveau)
	return nouveau


func _tester_positions() -> void:
	var j: Vector2 = _mini.au_sol(_joueur)
	var moi: Dictionary = _reperes(_mini, "joueur")[0]
	print("     joueur : réel %s, affiché %s px sur %s" % [j, moi.ecran, _mini.size])
	_verifier(_mini.size.is_equal_approx(Vector2(180, 180)), "minimap de 180 px")
	_verifier(moi.ecran.distance_to(_mini.size / 2.0) < 0.5, "joueur au centre de la minimap")

	var knight: Node3D = _joueur.get_node("Knight")
	knight.rotation.y = PI / 2.0
	_verifier(_mini.direction_joueur().distance_to(Vector2.RIGHT) < 0.01, "flèche vers l'est quand le chevalier regarde +x")
	knight.rotation.y = PI
	_verifier(_mini.direction_joueur().distance_to(Vector2.UP) < 0.01, "flèche vers le nord quand le chevalier regarde -z")
	# Comme planeur.gd en plein piqué : le corps plonge au-delà de la verticale, et penche.
	var ordre := knight.rotation_order
	knight.rotation_order = EULER_ORDER_YZX
	for penche: float in [80.0, 130.0]:
		knight.rotation = Vector3(deg_to_rad(penche), PI, deg_to_rad(25.0))
		_verifier(_mini.direction_joueur().distance_to(Vector2.UP) < 0.01, "toujours vers le nord, le corps penché de %.0f°" % penche)
	knight.rotation_order = ordre
	knight.rotation = Vector3(0.0, PI, 0.0)

	var ennemi := _un_ennemi()
	ennemi.global_position = _joueur.global_position + Vector3(20, 0, -10)
	var e: Vector2 = _mini.au_sol(ennemi)
	var r := _repere_en(_mini, "ennemi", e)
	var attendu := (e - j + Vector2(50, 50)) * 1.8
	print("     ennemi : réel %s, affiché %s px, attendu %s" % [e, r.get("ecran"), attendu])
	_verifier(not r.is_empty() and r.ecran.distance_to(attendu) < 0.5, "ennemi à sa place sur la minimap")

	_carte.ouvrir()
	await _images(3)
	var c := _repere_en(_grande, "chateau", Vector2(90, 0))
	var attendu_c: Vector2 = Vector2(340, 250) / 500.0 * _grande.size
	print("     château : réel (90, 0), affiché %s px sur %s, attendu %s" % [c.get("ecran"), _grande.size, attendu_c])
	_verifier(not c.is_empty() and c.ecran.distance_to(attendu_c) < 0.5, "château à sa place sur la carte")
	_verifier(not _repere_en(_grande, "depart", Vector2.ZERO).is_empty(), "départ en (0, 0)")
	var lac: Array = JSON.parse_string(FileAccess.get_file_as_string(
		"res://outils/terrain_modifications.json")).modifications[0].centre
	_verifier(not _repere_en(_grande, "lac", Vector2(lac[0], lac[1])).is_empty(), "lac nommé à son centre réel")

	ennemi.global_position = _joueur.global_position + Vector3(51, 0, 0)
	_verifier(_repere_en(_mini, "ennemi", _mini.au_sol(ennemi)).is_empty(), "ennemi à 51 m : hors minimap")
	_verifier(not _repere_en(_grande, "ennemi", _mini.au_sol(ennemi)).is_empty(), "... mais sur la grande carte")
	_carte.fermer()


func _tester_mort() -> void:
	var ennemi := _un_ennemi()
	ennemi.global_position = _joueur.global_position + Vector3(10, 0, 10)
	var p: Vector2 = _mini.au_sol(ennemi)
	_verifier(not _repere_en(_mini, "ennemi", p).is_empty(), "ennemi vivant : point rouge")
	ennemi.subir_degats(100000)
	await _images(2)
	_verifier(_repere_en(_mini, "ennemi", p).is_empty() and _repere_en(_grande, "ennemi", p).is_empty(),
		"ennemi mort : point retiré des deux cartes")


func _tester_pnj() -> void:
	for n in get_nodes_in_group("pnj_amicaux"):
		n.remove_from_group("pnj_amicaux")
	_verifier(_reperes(_mini, "pnj").is_empty(), "aucun PNJ : rien ne casse")
	var pnj: Node3D = _noeud_scripte(FAUX_PNJ, Node3D.new(), "pnj_amicaux")
	pnj.global_position = _joueur.global_position + Vector3(-8, 0, 4)
	var sans_methode := Node3D.new()
	sans_methode.add_to_group("pnj_amicaux")
	_main.add_child(sans_methode)
	sans_methode.global_position = _joueur.global_position + Vector3(5, 0, 5)
	for cas in [["a_donner", "!"], ["a_rendre", "?"], ["", ""]]:
		pnj.etat = cas[0]
		var r := _repere_en(_mini, "pnj", _mini.au_sol(pnj))
		_verifier(not r.is_empty() and r.symbole == cas[1], "PNJ « %s » : repère « %s »" % cas)
	_verifier(not _repere_en(_mini, "pnj", _mini.au_sol(sans_methode)).is_empty(), "PNJ sans etat_quete() : point seul")
	await _images(8)
	pnj.queue_free()
	sans_methode.queue_free()
	await _images(2)


func _tester_postes() -> void:
	for n in get_nodes_in_group("postes_ennemis"):
		n.remove_from_group("postes_ennemis")
	var gestionnaire := _noeud_scripte(FAUX_POSTES, Node.new(), "postes_ennemis")
	gestionnaire.postes = [
		{"position": Vector3(-200, 0, -200), "vivant": true, "charge": false},
		{"position": Vector3(-180, 0, -200), "vivant": false, "charge": false},
		{"position": Vector3(-160, 0, -200), "vivant": true, "charge": true},
	]
	_verifier(not _repere_en(_grande, "ennemi", Vector2(-200, -200)).is_empty(), "poste lointain vivant : en rouge sur la carte")
	_verifier(_repere_en(_grande, "ennemi", Vector2(-180, -200)).is_empty(), "poste mort : rien")
	_verifier(_repere_en(_grande, "ennemi", Vector2(-160, -200)).is_empty(), "poste chargé : pas de doublon avec le groupe")
	gestionnaire.free()


func _tester_epreuve() -> void:
	var balise := Node3D.new()
	balise.add_to_group("epreuves_ouvertes")
	_main.add_child(balise)
	balise.global_position = _joueur.global_position + Vector3(170, 0, -20)
	var au_bord := _reperes(_mini, "epreuve")
	_verifier(au_bord.size() == 1 and au_bord[0].ecran.x > _mini.size.x - 15.0 and au_bord[0].ecran.x < _mini.size.x
		and au_bord[0].ecran.y > 0.0 and au_bord[0].ecran.y < _mini.size.y, "coin ouvert à 170 m à l'est : un repère au bord droit de la minimap")
	_verifier(not _repere_en(_grande, "epreuve", _mini.au_sol(balise)).is_empty(), "... et à sa place sur la grande carte")
	_verifier(_reperes(_grande, "epreuve")[0].get("nom") == "Gardien", "il s'appelle « Gardien »")
	balise.set_meta("nom_sur_la_carte", "Trois objets à prendre")
	_verifier(_reperes(_grande, "epreuve")[0].get("nom") == "Trois objets à prendre", "sauf si ce qui est là dit son propre nom")
	var bord: float = _grande.size.x
	_verifier(_grande.milieu_du_nom(bord - 60.0, 170.0) + 85.0 < bord and _grande.milieu_du_nom(60.0, 170.0) > 85.0 and _grande.milieu_du_nom(bord / 2.0, 170.0) == bord / 2.0,
		"près du bord, un nom long se décale pour rester entier")
	_carte.ouvrir()
	await _images(8)
	_carte.fermer()
	balise.free()
	_verifier(_reperes(_mini, "epreuve").is_empty() and _reperes(_grande, "epreuve").is_empty(), "coin fermé : plus de repère")


func _bouton_gauche(position: Vector2, presse: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = presse
	clic.position = position
	clic.global_position = position
	root.push_input(clic, true)


## Vrai si le clic à cet endroit atteint le monde, donc tient la caméra.
func _tient_la_camera(position: Vector2) -> bool:
	_bouton_gauche(position, true)
	var tenue: bool = _joueur.get_node("CameraPivot").en_rotation()
	_bouton_gauche(position, false)
	await _images(2)
	return tenue


func _tester_clics() -> void:
	_verifier(await _tient_la_camera(Vector2(640, 300)), "témoin : un clic dans le monde tient la caméra")
	_verifier(not await _tient_la_camera(_mini.get_global_rect().get_center()),
		"un clic sur la minimap ne traverse pas vers le monde")


func _touche(code: Key) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = code
	touche.keycode = code
	touche.pressed = true
	root.push_input(touche, true)


func _tester_carte() -> void:
	var journal: Panel = _main.get_node("Hud/Racine/PanneauJournal")
	_verifier(not _carte.est_ouverte(), "carte fermée au départ")
	_main.get_node("Hud").emit_signal("carte_demandee")
	_verifier(_carte.est_ouverte(), "signal carte_demandee : la carte s'ouvre")
	await _images(3)
	_verifier(not await _tient_la_camera(_grande.get_global_rect().get_center()),
		"un clic sur la carte ne traverse pas vers le monde")
	_touche(KEY_ESCAPE)
	_verifier(not _carte.est_ouverte(), "Échap ferme la carte")
	_touche(KEY_J)
	_carte.basculer()
	_verifier(_carte.est_ouverte() and not journal.visible, "ouvrir la carte ferme le journal")
	_touche(KEY_J)
	_verifier(journal.visible and not _carte.est_ouverte(), "ouvrir le journal ferme la carte")
	_touche(KEY_ESCAPE)


## Coût processeur d'un rafraîchissement avec 100 ennemis, tous visibles.
func _mesurer_cout() -> void:
	for i in 100:
		var faux := Node3D.new()
		_main.add_child(faux)
		faux.add_to_group("ennemis")  # après : sans personnage, pas d'expérience à suivre
		faux.global_position = _joueur.global_position + Vector3(i % 10 * 8 - 36, 0, i / 10 * 8 - 36)
	_verifier(_reperes(_mini, "ennemi").size() >= 100, "100 ennemis affichés sur la minimap")
	_carte.ouvrir()
	await _images(3)
	for vue in [_mini, _grande]:
		var total := 0
		var mesures := 0
		for i in 20:
			vue.cout_dessin_us = 0
			vue.queue_redraw()
			await process_frame
			await process_frame
			if vue.cout_dessin_us > 0:
				total += vue.cout_dessin_us
				mesures += 1
		var moyenne := total / maxf(mesures, 1)
		print("     %s : %.2f ms par rafraîchissement, %d par seconde, soit %.3f ms par image à 60 i/s" % [
			"minimap" if vue == _mini else "grande carte", moyenne / 1000.0, vue.images_par_seconde,
			moyenne / 1000.0 * vue.images_par_seconde / 60.0])
		_verifier(mesures > 0 and moyenne < 8000, "dessin mesuré, sous 8 ms")
	_carte.fermer()
