extends SceneTree
## =============================================================================
## test_liste_a_tester.gd — La liste à cocher : fichier, évènements, clics, place
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_liste_a_tester.gd

const Liste := preload("res://scripts/liste_a_tester.gd")
const Cartes := preload("res://scripts/cartes.gd")
const FORMAT := "^\\[essai\\] (coché|décoché) : (\\w+), (par le journal|au clic|par l'assistant)(?:, fiche (\\w+))?, à (\\d\\d:\\d\\d:\\d\\d)$"
const PIECES := '{"id": "pieces", "texte": "Reçois une pièce d\'or", "trace": "\\\\[butin\\\\] reçu : .*panneau F1"}\n'
const CIEL := '{"id": "ciel", "texte": "Regarde le ciel : est-il trop sombre ?"}\n'
const TOUR := '{"fiche": "tour_ouverte"}\n'

var _echecs := 0
var _essai: Node
var _panneau: Node
var _notees: Array[String] = []  # les lignes [essai] du journal
var _sonde: Sonde


## Ce que l'interface a laissé au jeu.
class Sonde extends Node:
	var clics := 0
	func _unhandled_input(evenement: InputEvent) -> void:
		if evenement is InputEventMouseButton and evenement.pressed:
			clics += 1


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre := 4) -> void:
	for i in nombre:
		await process_frame


# La liste se relit chaque seconde : attendre qu'elle l'ait fait.
func _attendre(condition: Callable) -> bool:
	var fin := Time.get_ticks_msec() + 8000
	while not condition.call() and Time.get_ticks_msec() < fin:
		await process_frame
	await _images()
	return condition.call()


func _ouvrir(carte: String) -> Node:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	if current_scene != null:
		current_scene.free()
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	await _images(10)
	return current_scene


func _ouvrir_l_essai() -> void:
	_essai = await _ouvrir("essai")
	for nom in ["Ennemis", "BulleEnnemis"]:
		_essai.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_panneau = _essai.get_node("Essais/PanneauEssais")


func _ecrire(chemin: String, contenu: String) -> void:
	DirAccess.make_dir_recursive_absolute(Liste.DOSSIER)
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	fichier.store_string(contenu)
	fichier.close()


func _ajouter(contenu: String) -> void:
	var fichier := FileAccess.open(Liste.FICHIER, FileAccess.READ_WRITE)
	fichier.seek_end()
	fichier.store_string(contenu)
	fichier.close()


func _etat(id: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(Liste.ETAT))
	for ligne in lu["lignes"]:
		if ligne["id"] == id:
			return ligne
	return {}


func _rangees() -> Array:
	return _panneau._contenu.get_children().map(func(r: Node) -> String: return r.name)


func _case(id: String) -> CheckBox:
	return _panneau._contenu.get_node(id + "/Case")


func _texte(id: String) -> Label:
	return _panneau._contenu.get_node(id + "/Texte")


func _cliquer(ou: Control) -> void:
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = ou.get_global_rect().get_center()
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await _images()


func _touche(code: Key) -> void:
	for enfonce in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.keycode = code
		touche.pressed = enfonce
		root.push_input(touche)
	await _images()


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	Liste.par_le_fichier = true
	Liste.livree = ""  # elle a son test : test_a_tester_livree.gd
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void:
		if texte.begins_with("[essai]"):
			_notees.append(texte))
	await _ouvrir_l_essai()
	_sonde = Sonde.new()
	root.add_child(_sonde)
	await _essayer_le_fichier()
	await _essayer_l_evenement()
	await _essayer_les_clics()
	await _essayer_le_redemarrage()
	await _essayer_les_fichiers_abimes()
	await _essayer_coche_dans_le_fichier()
	await _essayer_une_fiche()
	await _essayer_la_porte()
	await _essayer_les_touches()
	await _essayer_la_place()
	await _essayer_les_fiches()
	await _essayer_les_systemes_eteints()
	await _essayer_la_carte_de_jeu()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _essayer_le_fichier() -> void:
	print("\n-- Le fichier --")
	var bouton: Button = _essai.get_node("Minimap/ZoneMinimap/BoutonEssais")
	_verifier(not _panneau.est_ouvert() and not bouton.visible, "rien à tester : ni liste, ni bouton")
	await _touche(KEY_F2)
	_verifier(not _panneau.est_ouvert(), "F2 n'ouvre pas une liste vide")
	_ecrire(Liste.FICHIER, PIECES + CIEL)
	_verifier(await _attendre(func() -> bool: return _rangees() == ["pieces", "ciel"]),
		"écrit pendant la partie : la liste apparaît %s" % [_rangees()])
	_verifier(_panneau.est_ouvert() and bouton.visible and _panneau._titre.text == "À tester  0/2",
		"elle est montrée d'office : « %s »" % _panneau._titre.text)
	_ajouter(TOUR)
	_verifier(await _attendre(func() -> bool: return _rangees() == ["pieces", "ciel", "tour_ouverte"]),
		"une ligne ajoutée apparaît")
	_verifier(_texte("tour_ouverte").text == _panneau.liste._fiches["tour_ouverte"]["nom"]
		and _panneau._contenu.has_node("tour_ouverte/Aller") and not _panneau._contenu.has_node("ciel/Aller"),
		"la fiche donne le nom et « Y aller »")
	paused = true
	_ajouter('{"texte": "Pendant la pause"}\n')
	_verifier(await _attendre(func() -> bool: return "pendant_la_pause" in _rangees()),
		"même quand le chat met le jeu en pause ; sans « id », il vient du texte")
	paused = false


func _essayer_l_evenement() -> void:
	print("\n-- L'évènement --")
	_verifier(not _case("pieces").button_pressed, "pas encore cochée")
	_essai.find_child("PanneauF1", true, false).pieces()
	await _images()
	_verifier(_case("pieces").button_pressed and not _case("ciel").button_pressed,
		"l'évènement du jeu coche sa ligne, et elle seule")
	_verifier(_texte("pieces").get_theme_color("font_color") != Color.WHITE and _panneau._titre.text.ends_with("1/4"),
		"elle est grisée, « %s »" % _panneau._titre.text)
	var etat := _etat("pieces")
	_verifier(etat["coche"] and etat["facon"] == "par le journal" and "panneau F1" in etat["preuve"],
		"écrit dans a_tester_etat.json : %s" % [etat])
	var lu := RegEx.create_from_string(FORMAT).search(_notees.back() if not _notees.is_empty() else "")
	_verifier(_notees.size() == 1 and lu != null and lu.get_string(2) == "pieces", "une ligne au journal %s" % [_notees])
	_essai.find_child("PanneauF1", true, false).pieces()
	await _images()
	_verifier(_notees.size() == 1, "refaire l'essai ne note rien de plus")


func _essayer_les_clics() -> void:
	print("\n-- Les clics --")
	await _cliquer(_case("ciel"))
	_verifier(_case("ciel").button_pressed and _etat("ciel")["facon"] == "au clic", "un clic coche")
	_verifier(_notees.back().contains("coché : ciel, au clic"), "noté : %s" % _notees.back())
	await _cliquer(_case("tour_ouverte"))
	_verifier(_notees.back().contains(", fiche tour_ouverte, à "), "avec sa fiche : %s" % _notees.back())
	await _cliquer(_case("ciel"))
	_verifier(not _case("ciel").button_pressed and not _etat("ciel")["coche"], "un second clic décoche")
	_verifier(_notees.back().contains("décoché : ciel, au clic"), "noté : %s" % _notees.back())
	_verifier(_notees.all(func(n: String) -> bool: return RegEx.create_from_string(FORMAT).search(n) != null),
		"toutes les lignes [essai] ont le format convenu")
	_verifier(_sonde.clics == 0, "un clic sur une case ne va pas au jeu")
	await _cliquer(_texte("ciel"))
	_verifier(_sonde.clics == 1 and not _case("ciel").button_pressed, "un clic sur le texte va au jeu, sans cocher")
	await _cliquer(_panneau._titre)
	_verifier(_sonde.clics == 2, "un clic sur le titre aussi")
	await _cliquer(_case("pieces"))
	_essai.find_child("PanneauF1", true, false).pieces()
	await _images()
	_verifier(not _case("pieces").button_pressed, "décochée à la main, l'évènement ne la recoche pas")
	await _cliquer(_case("pieces"))
	var joueur: Node3D = _essai.get_node("Player")
	var lieu: Array = _panneau.liste._fiches["tour_ouverte"]["lieu"]
	await _cliquer(_panneau._contenu.get_node("tour_ouverte/Aller"))
	_verifier(joueur.global_position.distance_to(Vector3(lieu[0], lieu[1], lieu[2])) < 2.0 and _panneau.est_ouvert(),
		"« Y aller » déplace le joueur, la liste reste")


func _essayer_le_redemarrage() -> void:
	print("\n-- Après un redémarrage --")
	await _ouvrir_l_essai()
	_verifier(_rangees() == ["pieces", "ciel", "tour_ouverte", "pendant_la_pause"], "la liste revient")
	_verifier(_case("pieces").button_pressed and _case("tour_ouverte").button_pressed
		and not _case("ciel").button_pressed, "avec ses cases")
	_verifier(_etat("pieces")["facon"] == "au clic", "et leur façon")


func _essayer_les_fichiers_abimes() -> void:
	print("\n-- Fichiers abîmés --")
	_ecrire(Liste.FICHIER, PIECES + '{"id": "coupe", "tex\n[1, 2]\n\n{"id": "vide"}\n'
		+ '{"id": "faux", "texte": "Trace fausse", "trace": "(("}\n{"fiche": "nulle_part"}\n' + PIECES + CIEL)
	_verifier(await _attendre(func() -> bool: return _rangees() == ["pieces", "faux", "ciel"]),
		"les lignes lisibles restent %s" % [_rangees()])
	var erreurs: Array = JSON.parse_string(FileAccess.get_file_as_string(Liste.ETAT))["erreurs"]
	_verifier(erreurs.size() == 6, "les autres sont dites dans l'état : %s" % [erreurs])
	_verifier(_case("pieces").button_pressed, "les cases cochées le restent")
	var octets := FileAccess.open(Liste.FICHIER, FileAccess.WRITE)
	octets.store_buffer(PackedByteArray([0xff, 0xfe, 0x00, 0x7b, 0x0a, 0x80]))
	octets.close()
	_verifier(await _attendre(func() -> bool: return not _panneau.est_ouvert()), "illisible en entier : la liste disparaît")
	_ecrire(Liste.FICHIER, PIECES + CIEL)
	_verifier(await _attendre(func() -> bool: return _rangees() == ["pieces", "ciel"])
		and _case("pieces").button_pressed, "réparé : elle revient, avec ses cases")
	for abime in ['{"lignes": [{"id": "pieces", "co', '[]', '{"lignes": 3, "gardes": [1]}',
			'{"lignes": [4, {"id": "pieces", "coche": "oui"}], "gardes": {"ciel": 5}}']:
		_ecrire(Liste.ETAT, abime)
		await _ouvrir_l_essai()
		_verifier(_rangees() == ["pieces", "ciel"] and not _case("pieces").button_pressed
			and _etat("pieces").get("coche") == false, "état abîmé (%s) : rien n'est coché, il est récrit" % abime.left(24))


func _essayer_coche_dans_le_fichier() -> void:
	print("\n-- « coche » dans le fichier --")
	_ecrire(Liste.FICHIER, PIECES + CIEL.replace("}", ', "coche": true}'))
	_verifier(await _attendre(func() -> bool: return _case("ciel").button_pressed), "le coordinateur coche par le fichier")
	_verifier(_notees.back().contains("coché : ciel, par l'assistant"), "noté : %s" % _notees.back())
	await _cliquer(_case("ciel"))
	_ajouter(TOUR)
	await _attendre(func() -> bool: return _rangees().size() == 3)
	_verifier(not _case("ciel").button_pressed, "décochée ensuite au clic, elle le reste à la lecture suivante")
	await _ouvrir_l_essai()
	_verifier(not _case("ciel").button_pressed, "et au lancement suivant")
	_ecrire(Liste.FICHIER, PIECES)
	_verifier(await _attendre(func() -> bool: return _rangees() == ["pieces"]), "une ligne retirée du fichier disparaît")


# Une ligne qui ne donne que sa fiche : la trace vient d'elle.
func _essayer_une_fiche() -> void:
	print("\n-- La trace d'une fiche --")
	_ecrire(Liste.FICHIER, PIECES + '{"fiche": "mille_pv"}\n{"fiche": "vagues"}\n')
	await _attendre(func() -> bool: return _rangees().size() == 3)
	_verifier(not _case("mille_pv").button_pressed, "pas encore cochée")
	_essai.find_child("PanneauF1", true, false).niveaux(1)
	await _images()
	_verifier(_case("mille_pv").button_pressed and not _case("vagues").button_pressed,
		"l'évènement du jeu coche la fiche, et elle seule")
	_verifier(_notees.back().contains("coché : mille_pv, par le journal, fiche mille_pv, à "), "noté : %s" % _notees.back())
	_ecrire(Liste.FICHIER, PIECES)
	await _attendre(func() -> bool: return _rangees() == ["pieces"])


func _essayer_la_porte() -> void:
	print("\n-- Les fonctions de la porte --")
	var liste: Node = get_first_node_in_group("liste_a_tester")
	var r: Dictionary = liste.ajouter({"id": "dague", "texte": "Frappe avec la dague", "fiche": "", "trace": ""})
	await _images()
	_verifier(r["ok"] and _rangees() == ["pieces", "dague"], "ajouter")
	r = liste.ajouter({"id": "dague", "texte": "Frappe deux fois avec la dague"})
	await _images()
	_verifier(r["ok"] and _rangees() == ["pieces", "dague"] and _texte("dague").text.contains("deux fois"),
		"le même identifiant change la ligne")
	_verifier(not liste.ajouter({"id": "rien"})["ok"] and not liste.ajouter({"fiche": "nulle_part"})["ok"],
		"une ligne sans texte est refusée")
	r = liste.cocher("dague", true)
	await _images()
	_verifier(r["ok"] and _case("dague").button_pressed, "cocher")
	r = liste.cocher("dague", false)
	await _images()
	_verifier(r["ok"] and not _case("dague").button_pressed and not liste.cocher("inconnue", true)["ok"], "décocher")
	var bourse: Inventaire = root.get_node("Joueur").inventaire
	r = liste.ajouter({"id": "dague", "texte": "Frappe deux fois avec la dague", "commande": "/heros pieces=4321", "lieu": "86 0.5 3"})
	await _images()
	await _cliquer(_panneau._contenu.get_node("dague/Aller"))
	var ici: Vector3 = _essai.get_node("Player").global_position
	_verifier(r["ok"] and bourse.pieces == 4321 and Vector2(ici.x, ici.z).distance_to(Vector2(86, 3)) < 3.0, "le bouton déplace, puis lance la commande")
	for faux in [{"texte": "a", "commande": "OS.execute()"}, {"texte": "a", "commande": "/nimporte_quoi"}, {"texte": "a", "lieu": "ici"}]:
		_verifier(not liste.ajouter(faux)["ok"], "refusé : %s" % [faux])
	r = liste.lire()
	_verifier(r["ok"] and r["donnees"]["lignes"].size() == 2 and r["donnees"]["lignes"][1]["id"] == "dague",
		"lire : %s" % r["texte"])
	_ajouter(CIEL)  # le coordinateur a écrit, le jeu n'a pas encore relu
	r = liste.retirer("dague")
	await _images()
	_verifier(r["ok"] and _rangees() == ["pieces", "ciel"], "retirer, sans perdre ce que le fichier vient de recevoir")
	_verifier(not liste.retirer("dague")["ok"], "retirer deux fois est refusé")
	r = liste.remplacer([{"texte": "Un"}, {"id": "deux", "texte": "Deux", "coche": true}])
	await _images()
	_verifier(r["ok"] and _rangees() == ["un", "deux"] and _case("deux").button_pressed, "tout remplacer")
	_verifier(not liste.remplacer([{"texte": "Bon"}, 3])["ok"] and liste.lignes.size() == 2,
		"une ligne fausse : rien n'est remplacé")
	_verifier(FileAccess.get_file_as_string(Liste.FICHIER).count("\n") == 2, "le fichier suit")
	r = liste.remplacer([])
	await _images()
	_verifier(r["ok"] and not _panneau.est_ouvert(), "vide, la liste disparaît")


func _essayer_les_touches() -> void:
	print("\n-- F2 et Échap --")
	get_first_node_in_group("liste_a_tester").remplacer([{"id": "un", "texte": "Un"}])
	await _images()
	var menu: Node = _essai.get_node("MenuPause")
	_verifier(_panneau.est_ouvert(), "une ligne de plus : la liste revient")
	await _touche(KEY_F2)
	_verifier(not _panneau.est_ouvert(), "F2 la cache")
	await _ouvrir_l_essai()
	_verifier(not _panneau.est_ouvert(), "elle reste cachée quand la carte se recharge")
	menu = _essai.get_node("MenuPause")
	await _cliquer(_essai.get_node("Minimap/ZoneMinimap/BoutonEssais"))
	_verifier(_panneau.est_ouvert(), "le bouton sous la minimap la montre")
	await _touche(KEY_ESCAPE)
	_verifier(_panneau.est_ouvert() and menu.est_ouvert(), "Échap ouvre le menu : la liste n'est pas une fenêtre")
	menu.fermer()
	var zone: Control = _essai.get_node("Minimap/ZoneMinimap")
	zone.visible = false
	await _touche(KEY_F2)
	_verifier(not _panneau.est_ouvert(), "la minimap cachée (combat final) la cache, et F2 n'y change rien")
	zone.visible = true
	_verifier(_panneau.est_ouvert(), "elle revient avec la minimap")


# À droite, sous la minimap : elle ne recouvre rien de ce qui reste à l'écran.
func _essayer_la_place() -> void:
	print("\n-- La place --")
	var hud: Node = _essai.get_node("Hud")
	var cible: CanvasLayer = _essai.get_node("Player/Ciblage")._cadre
	cible.montrer("Squelette à la hache et au bouclier", 50, 100)
	var barre: CanvasLayer = _essai.find_children("BarreBoss", "CanvasLayer", true, false)[0]
	barre.visible = true
	var cadre: Control = _panneau._cadre
	var liste: Node = get_first_node_in_group("liste_a_tester")
	for nombre in [1, 6, 30]:
		var lignes := []
		for i in nombre:
			lignes.append({"id": "l%d" % i, "texte": "Essai n° %d : une phrase un peu longue, sur deux lignes" % i})
		lignes[0]["fiche"] = "tour_ouverte"
		liste.remplacer(lignes)
		for taille in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(2560, 1080)]:
			root.size = taille
			for vue: Panel in [null, hud.panneau_sac, hud.panneau_profil, hud.panneau_journal]:
				if vue != null:
					hud._basculer_panneau(vue)
				await _images(6)
				var genes: Array = []
				for c: Control in _essai.find_children("*", "Control", true, false):
					if not c.is_visible_in_tree() or cadre.is_ancestor_of(c) or c == cadre \
							or not (c is PanelContainer or c is Panel or c is BaseButton
								or c is ProgressBar or (c is Label and c.text != "")):
						continue
					if c.get_global_rect().intersects(cadre.get_global_rect()):
						genes.append(_essai.get_path_to(c))
				_verifier(genes.is_empty() and root.get_visible_rect().encloses(cadre.get_global_rect()),
					"%d lignes, %d × %d%s : %s %s" % [nombre, taille.x, taille.y, "" if vue == null else ", " + vue.name,
					cadre.get_global_rect(), genes])
			hud._fermer_tous_les_panneaux()
	_verifier(_panneau.layer < hud.layer and _panneau.layer < _essai.get_node("Boutique").layer,
		"les fenêtres passent devant elle")
	root.size = Vector2i(1280, 720)
	await _images(6)
	var defilement: ScrollContainer = _panneau._defilement
	_verifier(defilement.get_v_scroll_bar().visible, "30 lignes : elle défile")
	var avant := _sonde.clics
	await _cliquer(_texte("l1"))
	_verifier(_sonde.clics == avant + 1, "même alors, un clic sur le texte va au jeu")
	barre.visible = false
	cible.cacher()


func _essayer_les_fiches() -> void:
	print("\n-- Sans --terminal : les fiches --")
	Liste.par_le_fichier = false
	await _ouvrir_l_essai()
	var fichier := FileAccess.get_file_as_string(Liste.FICHIER)
	var jouables: Array = _panneau.liste._fiches.values().filter(
		func(f: Dictionary) -> bool: return f["etat"] == "jouable" and not f.get("surprise", false) and (str(f["systeme"]) == "" or Catalogue.systeme_actif(f["systeme"]))).map(func(f: Dictionary) -> String: return f["id"])
	_verifier(not _panneau.est_ouvert(), "la liste attend F2")
	await _touche(KEY_F2)
	_verifier(_panneau.est_ouvert() and _rangees() == jouables and jouables.size() > 20,
		"F2 l'ouvre avec les %d fiches jouables" % jouables.size())
	_verifier(_panneau.liste.fiche_de(_panneau.liste.lignes[0])["comment"] in _case(jouables[0]).tooltip_text,
		"la case dit comment faire l'essai")
	var trop_hautes := []
	for id in jouables:
		var aide: Label = _case(id)._make_custom_tooltip(_case(id).tooltip_text)
		var prevue := aide.custom_minimum_size.y
		root.add_child(aide)
		await process_frame
		if prevue > 600.0 or absf(aide.get_line_count() * aide.get_line_height() - prevue) > 2.0:
			trop_hautes.append("%s (%d prévus, %d lignes)" % [id, prevue, aide.get_line_count()])
		aide.free()
	_verifier(trop_hautes.is_empty(), "chaque explication tient dans l'écran %s" % [trop_hautes])
	# En combat, une case qui se coche seule ne doit pas refaire toute la liste.
	var avant: Array = _panneau._contenu.get_children()
	await _cliquer(_case(jouables[0]))
	_verifier(_case(jouables[0]).button_pressed, "elle se coche aussi")
	var apres: Array = _panneau._contenu.get_children()
	_verifier(_rangees() == jouables and avant.slice(1) == apres.slice(1) and avant[0] != apres[0],
		"une case cochée refait sa rangée, pas les %d autres" % (jouables.size() - 1))
	var liste: Node = get_first_node_in_group("liste_a_tester")
	_verifier(not liste.ajouter({"texte": "Non"})["ok"] and not liste.remplacer([])["ok"]
		and not liste.retirer(jouables[0])["ok"] and FileAccess.get_file_as_string(Liste.FICHIER) == fichier,
		"le fichier du coordinateur n'est pas touché")
	await _touche(KEY_ESCAPE)
	_verifier(not _panneau.est_ouvert() and not _essai.get_node("MenuPause").est_ouvert(), "Échap la ferme, sans le menu")


# Une fiche dont le système est éteint sur la carte ouverte ne se montre pas.
func _essayer_les_systemes_eteints() -> void:
	print("\n-- Sans --terminal : les systèmes éteints --")
	var liste: Node = _panneau.liste
	var avant := _rangees()
	_verifier(liste._fiches.values().all(func(f: Dictionary) -> bool:
		return f["etat"] != "jouable" or f.get("surprise", false) or f["id"] in avant or f["id"] in ["ton_fantome", "tout_perdu"]), "carte d'essai : aucune autre fiche jouable ne manque")
	_verifier(not "ton_fantome" in avant and not "tout_perdu" in avant and "quete_refaite" in avant, "les deux fiches de l'ancienne mort n'y sont plus, la nouvelle y est")
	if not liste.est_cochee("tour_ouverte"):
		liste.cliquer("tour_ouverte")

	# F1, pour comparer : la fiche reste.
	Catalogue.forcer_systeme("tour_ouverte", false)
	liste.relire()
	await _images()
	_verifier(_rangees() == avant, "un système éteint avec F1 garde sa fiche")
	Catalogue.forcer_systeme("tour_ouverte", true)

	# Comme sur une carte où ce système est éteint.
	liste._allumes.erase("tour_ouverte")
	Catalogue.forcer_systeme("tour_ouverte", false)
	liste.relire()
	await _images()
	_verifier(_rangees() == avant.filter(func(id: String) -> bool: return id != "tour_ouverte"),
		"éteint sur la carte : sa fiche, et elle seule, disparaît")
	Catalogue.forcer_systeme("tour_ouverte", true)
	liste.relire()
	await _images()
	_verifier(_rangees() == avant and liste.est_cochee("tour_ouverte"), "allumé avec F1 : elle revient, encore cochée")
	Catalogue.revenir_aux_differences()

	# Une ligne écrite par le coordinateur se montre toujours.
	liste._allumes.erase("tour_ouverte")
	Catalogue.forcer_systeme("tour_ouverte", false)
	Liste.par_le_fichier = true
	_ecrire(Liste.FICHIER, TOUR)
	liste.relire()
	await _images()
	_verifier(_rangees() == ["tour_ouverte"], "avec --terminal, une fiche demandée se montre toujours")
	Liste.par_le_fichier = false
	Catalogue.revenir_aux_differences()


func _essayer_la_carte_de_jeu() -> void:
	print("\n-- Carte de jeu --")
	Liste.par_le_fichier = true
	_ecrire(Liste.FICHIER, PIECES)
	var etat := FileAccess.get_file_as_string(Liste.ETAT)
	var jeu := await _ouvrir("jeu")
	root.get_node("Debug").noter("butin", "reçu : 1 pièce d'or, panneau F1")
	await create_timer(1.5).timeout
	await _touche(KEY_F2)
	_verifier(get_first_node_in_group("liste_a_tester") == null
		and not jeu.has_node("Minimap/ZoneMinimap/BoutonEssais"), "ni liste, ni bouton, même avec --terminal")
	_verifier(FileAccess.get_file_as_string(Liste.ETAT) == etat, "et rien n'est coché")
