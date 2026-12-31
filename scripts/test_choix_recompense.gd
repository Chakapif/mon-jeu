extends SceneTree
## =============================================================================
## test_choix_recompense.gd — Le choix de Maëlle, et une seule fenêtre à la fois
## =============================================================================
##   godot --headless --path . -s res://scripts/test_choix_recompense.gd
## Carte d'essai, en 1280 x 720.

const Butin := preload("res://scripts/butin.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const TestThemes := preload("res://scripts/test_themes_interface.gd")
const QUETE := "quete_squelettes"
const NIVEAU := 60
const ANNEAU := "anneau_esprit:legendaire:60:force"
const CASQUE := "casque:legendaire:60:force"

var _nb := 0
var _echecs := 0
var _scene: Node
var _donnees: Node
var _dialogue: CanvasLayer
var _maelle: Node3D
var _gaspard: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n := 3) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	# L'ancienne quête de Maëlle (quete_squelettes) : l'histoire la fait taire sur la carte d'essai
	# (« taire_ses_quetes »). Elle sert encore sans l'histoire : on la joue l'histoire éteinte.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("histoire", false)
	root.get_node("Joueur").relire_donnees()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	_donnees = root.get_node("Joueur")
	_dialogue = _scene.get_node("Dialogue")
	_maelle = _scene.get_node("Pnjs/Maelle")
	_gaspard = _scene.get_node("Pnjs/Gaspard")
	# Tout le monde au même endroit : aucune fenêtre ne se ferme parce qu'on est loin.
	for nom in [_maelle, _gaspard]:
		nom.process_mode = Node.PROCESS_MODE_DISABLED
	var ici: Vector3 = _scene.get_node("Player").global_position
	_maelle.global_position = ici + Vector3(1.5, 0.0, 0.0)
	_gaspard.global_position = ici + Vector3(-1.5, 0.0, 0.0)
	_scene.get_node("Essais/CoffrePersonnel").global_position = ici + Vector3(0.0, 0.0, 1.5)
	_scene.get_node("Player").process_mode = Node.PROCESS_MODE_DISABLED
	await _tester_choix()
	await _tester_fenetres()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Le choix -----------------------------------------------------------------

func _tester_choix() -> void:
	print("\n-- Le choix --")
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0
	journal.verbosite = "minimal"
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	var equipement: Equipement = _donnees.personnage.equipement
	_donnees.personnage.definir_niveau(NIVEAU)
	equipement.equiper_objet("casque", "casque:rare:40")
	equipement.equiper_objet("anneau_2", "anneau_vie:commun:60")
	_donnees.quetes.accepter(QUETE)
	for i in 10:
		_donnees.quetes.noter_mort("squelette")
	_dialogue._ouvrir(_maelle)
	_dialogue.bouton_rendre.pressed.emit()
	await _images()
	var tous: Array = _dialogue.choix.boutons
	var boutons := tous.filter(func(b: Button) -> bool: return b.get_meta("cle") != Butin.MONNAIE)
	var par_sorte := {}
	for bouton: Button in boutons:
		var objet := Catalogue.obtenir_objet(bouton.get_meta("cle"))
		par_sorte.get_or_add(objet["emplacement"], []).append(objet)
	var manquants: Array = Catalogue.lister_emplacements().filter(func(e: Dictionary) -> bool:
		return not par_sorte.has(e["accepte"])).map(func(e: Dictionary) -> String: return e["id"])
	_verifier(Catalogue.lister_emplacements().size() == 16 and manquants.is_empty(),
		"chacun des 16 emplacements a son objet : manque %s" % [manquants])
	var armes: int = 9 if Catalogue.systeme_actif("armes_a_deux_mains") else 6
	_verifier(par_sorte["arme"].size() == armes and par_sorte["bouclier"].size() == 2, "%d armes et deux boucliers au choix" % armes)
	_verifier(boutons.all(func(b: Button) -> bool:
		return b.get_meta("cle").contains(":legendaire:%d:" % NIVEAU)), "tout est légendaire, au niveau du joueur")

	var ecran := root.get_visible_rect()
	var panneau: Rect2 = _dialogue.panneau.get_global_rect()
	print("        fenêtre : ", panneau, ", choix : ", _dialogue.choix.size, " pour ", _dialogue.choix.get_child(0).get_combined_minimum_size())
	_verifier(ecran.encloses(panneau), "la fenêtre tient en 1280 x 720")
	_verifier(tous.all(func(b: Button) -> bool: return _dialogue.choix.get_global_rect().encloses(b.get_global_rect())),
		"les %d objets et l'argent se voient sans faire défiler" % boutons.size())
	_verifier(tous.all(func(b: Button) -> bool: return _place_du_texte(b) >= 0.0),
		"aucun texte coupé (la plus juste : %d pixels de reste)" % tous.map(_place_du_texte).min())
	_verifier(TestThemes.couleur_de(_dialogue.panneau.get_theme_stylebox("panel")).a > 0.99, "le fond cache ce qu'il y a derrière")
	var fautes := boutons.filter(func(b: Button) -> bool:
		var o := Catalogue.obtenir_objet(b.get_meta("cle"))
		return b.text.contains("Dégâts") != (o["degats"] > 0) or b.text.contains("Armure") != (o["armure"] > 0) \
			or b.text.contains("PV maximum") != (o["pv_max"] > 0) or b.text.contains("Mana maximum") != (o["mana_max"] > 0))
	_verifier(fautes.is_empty(), "chaque objet dit ce qu'il apporte, et rien d'autre")
	_verifier(boutons.all(_dit_tout), "sa principale caractéristique est sur la ligne, tout le reste et le niveau dans l'info-bulle : %s"
		% boutons[0].tooltip_text.replace("\n", " / "))
	var portes := {}
	for entete in _dialogue.choix.find_children("*", "HBoxContainer", true, false):
		if entete.has_meta("sorte"):
			portes[entete.get_meta("sorte")] = entete.get_child(1).get_children().map(func(l: Label) -> String: return l.text)
	_verifier(portes["casque"] == ["porté : Casque, niveau 40, Armure %d" % Butin.force("casque:rare:40")],
		"ce qu'il porte est écrit : %s" % [portes["casque"]])
	_verifier(portes["anneau"].size() == 2 and portes["anneau"][0] == "rien de porté" and portes["anneau"][1].contains("Anneau de vie"),
		"deux anneaux, deux lignes : %s" % [portes["anneau"]])
	for i in [0, 8, 16]:
		print("        ", boutons[i].text)

	_verifier(_dialogue.bouton_prendre.disabled, "« Prendre » attend un choix")
	var bague: Button = boutons.filter(func(b: Button) -> bool: return b.get_meta("cle").begins_with("anneau_esprit"))[0]
	await _cliquer(bague)
	_verifier(_dialogue.choix.choisi() == ANNEAU and not _dialogue.bouton_prendre.disabled, "clic : l'anneau est choisi")
	_verifier(TestThemes.couleur_de(bague.get_theme_stylebox("pressed")).v > TestThemes.couleur_de(_dialogue.panneau.get_theme_stylebox("panel")).v + 0.1,
		"ce qui est choisi ressort sur le fond")
	await _cliquer(_dialogue.bouton_prendre)
	_verifier(_donnees.inventaire.compter(ANNEAU) == 1, "il est dans le sac")
	var ecrit: Array = Array(FileAccess.get_file_as_string(journal._chemin_fichier).split("\n")).filter(
		func(l: String) -> bool: return l.contains("[butin] reçu : anneau_esprit"))
	_verifier(ecrit.size() == 1 and RegEx.create_from_string("#\\d+").sub(ecrit[0], "").ends_with(  # sans son numéro
		"[butin] reçu : " + ANNEAU + " (Anneau d'esprit) ×1, récompense de pnj_villageoise"),
		"une ligne au journal : %s" % [ecrit])
	_verifier(_dialogue.panneau.size.x < 700.0 and _dialogue.panneau.theme_type_variation == &"Fenetre",
		"la fenêtre reprend sa taille et son fond pour la suite")
	_dialogue.fermer()
	await _tester_le_plus_long()
	await _tester_argent(journal)
	root.get_node("Debug")._modules.erase("log")
	var fichier: String = journal._chemin_fichier
	journal.free()
	DirAccess.remove_absolute(fichier)


func _dit_tout(bouton: Button) -> bool:
	var cle: String = bouton.get_meta("cle")
	var effets: Array = _dialogue.choix._donnees.effets_de(cle)
	var arme: bool = Catalogue.obtenir_objet(cle).get("emplacement", "") == "arme"
	return (effets.size() == 5 or arme and effets.size() > 5) and effets.slice(0, 2).all(func(e: String) -> bool: return bouton.text.contains(e)) \
		and effets.all(func(e: String) -> bool: return bouton.tooltip_text.contains(e)) \
		and bouton.tooltip_text.contains("niveau %d" % NIVEAU)


# Avec un bâton, tout donne de l'intelligence : le mot le plus long.
func _tester_le_plus_long() -> void:
	print("\n-- Le même choix, un bâton en main --")
	var equipement: Equipement = _donnees.personnage.equipement
	var arme := equipement.obtenir("arme")
	equipement.equiper_objet("arme", "baton:legendaire:60:intelligence")
	_donnees.quetes.accepter(QUETE)
	for i in 10:
		_donnees.quetes.noter_mort("squelette")
	_dialogue._ouvrir(_maelle)
	_dialogue.bouton_rendre.pressed.emit()
	await _images()
	var tous: Array = _dialogue.choix.boutons
	var longs := tous.filter(func(b: Button) -> bool: return b.text.contains("Intelligence +"))
	var juste: Button = tous.reduce(func(a: Button, b: Button) -> Button: return b if _place_du_texte(b) < _place_du_texte(a) else a)
	_verifier(longs.size() > 10 and _place_du_texte(juste) >= 0.0,
		"aucun texte coupé (la plus juste : « %s », %d pixels de reste)" % [juste.text, _place_du_texte(juste)])
	# Pas la place : le bijou garde sa mana sur la ligne, et l'intelligence dans l'info-bulle.
	var portes := tous.filter(func(b: Button) -> bool:
		return Catalogue.obtenir_objet(b.get_meta("cle")).get("emplacement", "") not in ["", "arme"])
	_verifier(portes.size() > 10 and portes.all(func(b: Button) -> bool:
		return b.tooltip_text.contains("Intelligence +") and (b in longs or b.text.contains("Mana maximum +"))),
		"une ligne trop longue s'arrête à un effet entier, l'info-bulle dit le reste")
	_verifier(root.get_visible_rect().encloses(_dialogue.panneau.get_global_rect()), "la fenêtre tient encore en 1280 x 720")
	_dialogue.fermer()
	if arme == "":
		equipement.retirer_objet("arme")
	else:
		equipement.equiper_objet("arme", arme)


func _tester_argent(journal: Node) -> void:
	print("\n-- L'argent, sac plein --")
	var lignes := func() -> Array:
		return Array(FileAccess.get_file_as_string(journal._chemin_fichier).split("\n")).filter(
			func(l: String) -> bool: return l.contains("[butin] reçu") or l.contains("[butin] refusé"))
	var sac: Inventaire = _donnees.inventaire
	sac.charger_dictionnaire({"dague": int(Catalogue.reglages_butin()["cases_sac"])})
	var prix: Array = _donnees.quetes.objets_au_choix(QUETE).map(Marchand.prix_rachat)
	var part := float(Catalogue.obtenir_quete(QUETE)["recompense"]["choix"]["argent"])
	var somme: int = _donnees.quetes.argent_au_choix(QUETE)
	_verifier(somme > 0 and somme == roundi(prix.max() * part), "la somme : %s, ce que Gaspard paierait la plus chère, fois %s"
		% [Butin.texte_monnaie(somme), part])
	_donnees.quetes.accepter(QUETE)
	for i in 10:
		_donnees.quetes.noter_mort("squelette")
	_dialogue._ouvrir(_maelle)
	_dialogue.bouton_rendre.pressed.emit()
	await _images()
	var avant: int = lignes.call().size()
	var phrase: String = _dialogue.texte.text
	var bouton := func(cle: String) -> Button:
		return _dialogue.choix.boutons.filter(func(b: Button) -> bool: return b.get_meta("cle") == cle)[0]
	await _cliquer(bouton.call(CASQUE))
	await _cliquer(_dialogue.bouton_prendre)
	_verifier(_dialogue.texte.text == "Sac plein : vends un objet ou prends l'argent." and not sac.possede(CASQUE)
		and _donnees.quetes.situation(QUETE) == "a_rendre", "une pièce : « %s »" % _dialogue.texte.text)
	_verifier(lignes.call().slice(avant).map(func(l: String) -> String: return l.get_slice("[INFO] ", 1)) ==
		["[butin] refusé, sac plein : " + CASQUE + " (Casque) ×1, récompense de pnj_villageoise"],
		"au journal : %s" % [lignes.call().slice(avant)])
	_dialogue.fermer()
	_dialogue._ouvrir(_maelle)
	_dialogue.bouton_rendre.pressed.emit()
	await _images()
	_verifier(_dialogue.choix.is_visible_in_tree() and _dialogue.texte.text == phrase, "fermé puis rouvert : la récompense attend")
	await _cliquer(bouton.call(CASQUE))
	await _cliquer(bouton.call(Butin.MONNAIE))
	_verifier(_dialogue.texte.text == phrase and bouton.call(Butin.MONNAIE).text.begins_with(Butin.texte_monnaie(somme)),
		"l'argent choisi : « %s »" % bouton.call(Butin.MONNAIE).text)
	var pieces := sac.pieces
	avant = lignes.call().size()
	await _cliquer(_dialogue.bouton_prendre)
	_verifier(sac.pieces == pieces + somme and _donnees.quetes.situation(QUETE) != "a_rendre"
		and sac.vers_dictionnaire().keys() == ["dague"], "sac plein, l'argent est pris : +%d" % (sac.pieces - pieces))
	_verifier(lignes.call().slice(avant).map(func(l: String) -> String: return l.get_slice("[INFO] ", 1)) ==
		["[butin] reçu : %s, à la place d'un objet, récompense de pnj_villageoise" % Butin.texte_monnaie(somme)],
		"une ligne au journal : %s" % [lignes.call().slice(avant)])
	_dialogue.fermer()


# Pixels qui restent dans le bouton une fois l'icône et le texte posés.
func _place_du_texte(bouton: Button) -> float:
	var texte := bouton.get_theme_font("font").get_string_size(bouton.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		bouton.get_theme_font_size("font_size")).x
	return bouton.size.x - texte - bouton.get_theme_stylebox("normal").get_minimum_size().x \
		- bouton.get_theme_constant("h_separation") - bouton.get_theme_constant("icon_max_width")


func _cliquer(bouton: Button) -> void:
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = bouton.get_global_rect().get_center()
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await _images()


# --- Une seule fenêtre --------------------------------------------------------

func _tester_fenetres() -> void:
	print("\n-- Une seule fenêtre --")
	var hud: CanvasLayer = _scene.get_node("Hud")
	var boutique: CanvasLayer = _scene.get_node("Boutique")
	var coffre: CanvasLayer = _scene.get_node("Essais/CoffrePersonnel").fenetre
	var carte: CanvasLayer = _scene.get_node("Carte")
	var fenetres := {
		"profil": [hud.panneau_profil, hud.bouton_profil.pressed.emit],
		"sac": [hud.panneau_sac, hud.bouton_sac.pressed.emit],
		"journal": [hud.panneau_journal, hud.bouton_journal.pressed.emit],
		"carte": [carte.panneau, hud.bouton_carte.pressed.emit],
		"Maëlle": [_dialogue.panneau, _dialogue._ouvrir.bind(_maelle)],
		"Gaspard": [boutique.panneau, _dialogue._ouvrir.bind(_gaspard)],
		"coffre": [coffre.panneau, coffre.ouvrir],
	}
	for premiere in fenetres:
		var fautes := []
		for seconde in fenetres:
			if seconde == premiere:
				continue
			for nom in [premiere, seconde]:
				fenetres[nom][1].call()
				await process_frame
			var visibles: Array = fenetres.keys().filter(func(nom: String) -> bool: return fenetres[nom][0].is_visible_in_tree())
			if visibles != [seconde]:
				fautes.append("%s : %s" % [seconde, visibles])
			_dialogue.fermer()
			boutique.fermer()
			carte.fermer()
			coffre.fermer()
			hud._fermer_tous_les_panneaux()
		_verifier(fautes.is_empty(), "%s, puis une autre : la seconde seule reste %s" % [premiere, fautes])
	# F1 et F2 couvrent le même endroit que la conversation.
	for nom in ["PanneauF1", "PanneauEssais"]:
		var panneau: Node = _scene.get_node("Essais/" + nom)
		panneau.basculer()
		_dialogue._ouvrir(_maelle)
		await process_frame
		_verifier(_dialogue.est_ouvert() and not panneau.est_ouvert(), "%s ouvert : parler le ferme" % nom)
		_dialogue.fermer()
	# De vrais boutons : un fond et un bord, sur cette carte seulement. Le menu d'Échap grandit
	# avec ses options (qualité de l'image, rendu) : au moins les seize d'avant.
	var boutons: Array = [coffre.bouton_fermer]
	boutons.append_array(_dialogue.get_node("Panneau/Marge/Contenu/Boutons").get_children())
	boutons.append_array(_scene.get_node("MenuPause/Fond").find_children("*", "Button", true, false))
	var sans_bord: Array = boutons.filter(func(b: Button) -> bool:
		var style := b.get_theme_stylebox("normal")
		return style is StyleBoxFlat and style.border_width_top == 0)
	_verifier(boutons.size() >= 16 and sans_bord.is_empty(), "Maëlle, coffre et menu : %d boutons %s, sans bord : %s" % [boutons.size(), boutons.map(func(b: Button) -> String: return b.text), sans_bord])
	var ordinaire := Button.new()
	Catalogue.forcer_systeme(BoutonCadre.SYSTEME, false)
	BoutonCadre.habiller([ordinaire])
	Catalogue.forcer_systeme(BoutonCadre.SYSTEME, true)
	_verifier(ordinaire.theme_type_variation == &"", "système éteint, comme sur la carte de jeu : l'aspect ne change pas")
	ordinaire.free()
