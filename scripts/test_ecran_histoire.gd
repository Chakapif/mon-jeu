extends SceneTree
## =============================================================================
## test_ecran_histoire.gd — Ce que le joueur voit de l'histoire (ecran_histoire.gd)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_ecran_histoire.gd
## Une carte d'essai réduite : une zone de minimap, sa vue, et /root/Histoire.
## Le titre au début de la quête, l'objectif sous la minimap, le repère sur la
## minimap, « Nouvel objectif », « Quête terminée », la page « à venir », et le
## journal de chacun.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")

const DOSSIER := "user://test_ecran_histoire"

var _nb := 0
var _echecs := 0
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== L'histoire à l'écran ===")
	Catalogue.choisir_reglages("essai")
	_ecrire_les_fiches()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _notes.append(t))
	root.get_node("Joueur").reinitialiser()
	var carte := await _ouvrir_une_carte()
	var histoire: Node = root.get_node_or_null("Histoire")
	var ecran: Node = EcranHistoire.ici(carte)
	_verifier(histoire != null and ecran != null, "l'écran de l'histoire est là, sous /root/Histoire")
	if ecran == null:
		quit(1)
		return
	histoire.deroulement.dossier = DOSSIER
	Recit.oublier()
	root.get_node("Joueur").reinitialiser()
	await process_frame
	ecran._annonces.clear()
	ecran._annonce_suivante()
	_notes.clear()
	histoire.carte_ouverte()
	await process_frame
	await process_frame
	_tester_le_titre_et_l_objectif(ecran, carte)
	await _tester_le_repere(ecran, carte)
	await _tester_une_autre_carte(histoire, ecran, carte)
	_tester_la_direction(ecran, carte)
	await _tester_l_etape_et_la_fin(histoire, ecran)
	await _tester_la_page(ecran, carte)
	_tester_la_place(ecran, carte)
	_tester_les_phrases(histoire, ecran, carte)
	root.get_node("Joueur").reinitialiser()
	Recit.oublier()
	Catalogue.choisir_reglages("")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _note(debut: String) -> bool:
	return _notes.any(func(t: String) -> bool: return t.begins_with(debut))


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


func _ecrire_les_fiches() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	for ancien in DirAccess.get_files_at(DOSSIER):
		DirAccess.remove_absolute(DOSSIER.path_join(ancien))
	_ecrire(DOSSIER.path_join("pnj.gd"), "extends Node3D\nvar id_pnj := \"\"\nfunc _ready() -> void:\n\tadd_to_group(\"pnj_amicaux\")\n")
	var une := {"titre": "La route", "lieu": "la route", "niveau": 1, "passe": "La route est faite.",
		"phrases": [{"qui": "", "texte": "La pluie tombe sur la route.", "voix": ""}],
		"etapes": [
			{"id": "aller", "type": "aller", "lieu": [80.0, 0.0, 60.0], "rayon_m": 5, "journal": "Va au château et repousse la vague."},
			{"id": "tenir", "type": "tenir", "trace": "passage : tenu", "exemple": "passage : tenu", "journal": "Tiens la porte.",
				"ou": "la porte du château", "lieu": [0.0, 0.0, -80.0]}]}
	var deux := {"titre": "Le village vide", "lieu": "le village", "niveau": 1, "passe": "Vide.",
		"phrases": [{"qui": "", "texte": "Les tables sont mises.", "voix": ""},
			{"qui": "", "texte": "Les portes ont été griffées de l'intérieur.", "voix": ""}],
		"etapes": [{"id": "maelle", "type": "parler", "qui": "maelle", "journal": "Parle à Maëlle."},
			{"id": "village", "type": "tenir", "trace": "passage : village", "exemple": "passage : village",
			"journal": "Va au village.", "phrases": [{"qui": "", "texte": "Quelque chose respire sous le plancher.", "voix": ""},
				{"qui": "", "texte": "Une quatrième phrase, de trop.", "voix": ""}]}]}
	_ecrire(DOSSIER.path_join("01_la_route.json"), JSON.stringify(une))
	_ecrire(DOSSIER.path_join("personnages.json"), JSON.stringify({"maelle": {"pnj": "pnj_test", "nom": "Maëlle"}}))
	_ecrire(DOSSIER.path_join("02_le_village_vide.json"), JSON.stringify(deux))


# Comme main.tscn : un calque Minimap, sa ZoneMinimap (groupe zone_minimap), la vue, le nom.
func _ouvrir_une_carte() -> Node3D:
	var carte := Node3D.new()
	carte.name = "CarteDEssai"
	var calque := CanvasLayer.new()
	calque.name = "Minimap"
	carte.add_child(calque)
	var zone := VBoxContainer.new()
	zone.name = "ZoneMinimap"
	zone.add_to_group("zone_minimap")
	zone.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	zone.offset_left = -16.0
	zone.offset_right = -16.0
	zone.offset_top = 16.0
	zone.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	calque.add_child(zone)
	var cadre := PanelContainer.new()
	cadre.name = "Cadre"
	zone.add_child(cadre)
	var vue: Control = (load("res://scripts/minimap.gd") as GDScript).new()
	vue.name = "Vue"
	cadre.add_child(vue)
	var nom := Label.new()
	nom.name = "NomCarte"
	nom.text = "Carte d'essai"
	zone.add_child(nom)
	var bouton := Button.new()
	bouton.name = "BoutonEssais"
	zone.add_child(bouton)
	var heros := Node3D.new()
	heros.name = "Heros"
	heros.add_to_group("joueur")
	carte.add_child(heros)
	root.add_child(carte)
	current_scene = carte
	vue.configurer(heros, Vector2.ZERO, Vector2(100, 100))
	Histoire.demarrer(carte)
	await process_frame
	await process_frame
	return carte


func _tester_le_titre_et_l_objectif(ecran: Node, carte: Node3D) -> void:
	print("\n-- Le titre de la quête, puis l'objectif sous la minimap --")
	_verifier(ecran.annonce_montree() == "Quête 1 · La route", "le titre en grand : « %s »" % ecran.annonce_montree())
	_verifier(ecran._petit.text == "Va au château et repousse la vague.", "l'objectif dessous : « %s »" % ecran._petit.text)
	_verifier(ecran.objectif_ecrit() == "Quête 1 · La route — Va au château et repousse la vague.",
		"l'objectif écrit sous la minimap : « %s »" % ecran.objectif_ecrit())
	var zone := carte.get_node("Minimap/ZoneMinimap")
	var place: Node = zone.get_node_or_null("ObjectifHistoire")
	_verifier(place != null and place.get_index() == zone.get_node("NomCarte").get_index() + 1
		and place.get_index() < zone.get_node("BoutonEssais").get_index(),
		"sa place : sous la minimap et son nom, au-dessus des boutons")
	_verifier(_note("[histoire] à l'écran, titre : Quête 1 · La route"), "le titre au journal")
	_verifier(ecran._centre.scale.is_equal_approx(Vector2.ONE), "il reste en grand avant de filer (%s)" % ecran._centre.scale)
	_verifier(_note("[histoire] objectif écrit : Quête 1 · La route"), "l'objectif au journal")


func _tester_le_repere(ecran: Node, carte: Node3D) -> void:
	print("\n-- Le repère du but --")
	ecran._poser_le_but()
	var buts: Array = get_nodes_in_group(EcranHistoire.GROUPE_BUT)
	_verifier(buts.size() == 1 and (buts[0] as Node3D).global_position.is_equal_approx(Vector3(80, 0, 60)),
		"un but, au lieu de l'étape")
	var vue: Control = carte.get_node("Minimap/ZoneMinimap/Cadre/Vue")
	vue.size = Vector2(180, 180)
	var reperes: Array = vue.reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "but")
	_verifier(reperes.size() == 1, "la minimap le montre (%d)" % reperes.size())
	if not reperes.is_empty():
		var ecran_p: Vector2 = reperes[0]["ecran"]
		_verifier(ecran_p.x >= 165.0 and ecran_p.y >= 165.0, "plus loin que la minimap : au bord, dans sa direction (%s)" % ecran_p)
	var grande: Control = (load("res://scripts/vue_carte.gd") as GDScript).new()
	carte.get_node("Minimap").add_child(grande)
	grande.configurer(carte.get_node("Heros"), Vector2.ZERO, Vector2(100, 100))
	grande.size = Vector2(500, 500)
	_verifier(grande.reperes().any(func(r: Dictionary) -> bool: return r["genre"] == "but"), "la grande carte aussi")
	grande.queue_redraw()
	await process_frame
	grande.free()
	_verifier(_note("[histoire] repère montré : 01_la_route/aller"), "le repère au journal")
	_verifier(ecran.endroit() == "la route · à 100 m, au sud-est", "l'endroit sous l'objectif : « %s »" % ecran.endroit())
	var journal: Array[Dictionary] = ecran.lignes_du_journal()
	_verifier(not journal.is_empty() and journal[0]["titre"] == "Histoire · Quête 1 · La route" and journal[0]["objectif"] == "→ Va au château et repousse la vague."
		and journal[0]["consigne"] == "Où : la route · à 100 m, au sud-est" and journal[0]["description"] == "",
		"le journal (J) : l'histoire d'abord, l'étape et l'endroit %s" % [journal.slice(0, 1)])


# Au grand siège (une visite), l'étape de la carte d'essai ne s'y montre pas : ni objectif ni
# repère. Une étape « sur_la_carte » : grand_siege, si.
func _tester_une_autre_carte(histoire: Node, ecran: Node, carte: Node3D) -> void:
	print("\n-- Une étape d'une autre carte --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var avant := [sauvegarde.carte, sauvegarde.visite.duplicate(true)]
	sauvegarde.carte = "grand_siege"
	sauvegarde.visite = {"de": "essai", "vers": "grand_siege"}
	_notes.clear()
	ecran._rafraichir_objectif()
	await process_frame
	var vue: Control = carte.get_node("Minimap/ZoneMinimap/Cadre/Vue")
	_verifier(not ecran.etape_ici() and ecran.objectif_ecrit() == "", "au grand siège, l'objectif de la carte d'essai ne s'écrit pas")
	_verifier(get_nodes_in_group(EcranHistoire.GROUPE_BUT).is_empty()
		and not vue.reperes().any(func(r: Dictionary) -> bool: return r["genre"] == "but"), "ni son repère, ni sur la minimap")
	_verifier(_note("[histoire] objectif et repère cachés : l'étape 01_la_route/aller se joue sur"), "au journal, pourquoi")
	var etape: Dictionary = histoire.deroulement.etape_en_cours()  # la fiche lue : comme la quête 11
	etape["sur_la_carte"] = "grand_siege"
	ecran._rafraichir_objectif()
	_verifier(ecran.etape_ici() and ecran.objectif_ecrit() != "" and get_nodes_in_group(EcranHistoire.GROUPE_BUT).is_empty()
		and ecran.endroit() == "Ici.", "une étape du grand siège s'y montre, sans le repère de la carte d'essai (« %s »)" % ecran.endroit())
	etape.erase("sur_la_carte")
	sauvegarde.carte = avant[0]
	sauvegarde.visite = avant[1]
	ecran._rafraichir_objectif()
	_verifier(ecran.objectif_ecrit() != "" and get_nodes_in_group(EcranHistoire.GROUPE_BUT).size() == 1, "de retour : tout revient")


# La distance et la direction, comptées depuis le héros, suivent ses pas.
func _tester_la_direction(ecran: Node, carte: Node3D) -> void:
	print("\n-- La direction et la distance, toujours à jour --")
	var heros: Node3D = carte.get_node("Heros")
	var vues: Array[String] = []
	for place: Vector3 in [Vector3(80, 0, 160), Vector3(180, 0, 60), Vector3(-20, 0, 60), Vector3(80, 0, -40), Vector3(10, 0, 130)]:
		heros.global_position = place
		ecran._process(1.0)
		vues.append(ecran._objectif_ou.text)
	heros.global_position = Vector3.ZERO
	ecran._process(1.0)
	_verifier(vues == ["la route · à 100 m, au nord", "la route · à 100 m, à l'ouest", "la route · à 100 m, à l'est",
		"la route · à 100 m, au sud", "la route · à 100 m, au nord-est"], "chaque pas du héros la remet à jour %s" % [vues])
	_verifier(ecran._objectif_ou.text == "la route · à 100 m, au sud-est", "revenu : %s" % ecran._objectif_ou.text)


func _tester_l_etape_et_la_fin(histoire: Node, ecran: Node) -> void:
	print("\n-- Une étape qui change, une quête finie, la suivante --")
	ecran._annonces.clear()
	ecran._annonce_suivante()
	_notes.clear()
	histoire.deroulement.sur_position(Vector3(80, 0, 60))
	await process_frame
	_verifier(ecran.annonce_montree() == "Nouvel objectif" and ecran._petit.text == "Tiens la porte.",
		"« Nouvel objectif » : %s — %s" % [ecran.annonce_montree(), ecran._petit.text])
	_verifier(ecran.objectif_ecrit().ends_with("Tiens la porte."), "l'objectif suit : %s" % ecran.objectif_ecrit())
	var journal: Array[Dictionary] = ecran.lignes_du_journal()
	_verifier(journal[0]["description"] == "✓ Va au château et repousse la vague." and journal[0]["objectif"] == "→ Tiens la porte.",
		"le journal (J) : l'étape faite, cochée %s" % [journal.slice(0, 1)])
	var buts: Array = get_nodes_in_group(EcranHistoire.GROUPE_BUT)
	_verifier(buts.size() == 1 and (buts[0] as Node3D).global_position.is_equal_approx(Vector3(0, 0, -80)),
		"une étape « tenir » avec son « lieu » : le repère y est")
	_verifier(ecran.endroit() == "la porte du château · à 80 m, au nord", "son « ou » sous l'objectif : « %s »" % ecran.endroit())
	var tenir: Dictionary = histoire.deroulement.etape_en_cours()
	tenir["journal"] = "Tiens la porte du château."
	_verifier(ecran.endroit() == "à 80 m, au nord",
		"la consigne dit déjà l'endroit : le repère n'écrit que la distance et le côté (« %s »)" % ecran.endroit())
	tenir["journal"] = "Tiens la porte."
	ecran._annonces.clear()
	ecran._annonce_suivante()
	histoire.deroulement.sur_trace("passage : tenu")
	await process_frame
	var vues: Array = [ecran.annonce_montree()] + ecran._annonces.map(func(a: Dictionary) -> String: return a["gros"])
	_verifier(vues.size() >= 2 and vues[0] == "Quête terminée" and vues[1] == "Quête 2 · Le village vide",
		"« Quête terminée », puis le titre de la suivante %s" % [vues])
	_verifier(ecran.objectif_ecrit() == "Quête 2 · Le village vide — Parle à Maëlle.", "l'objectif de la suivante")
	_tester_les_signes(histoire, ecran)


func _tester_les_signes(histoire: Node, ecran: Node) -> void:
	print("\n-- Les signes de quête --")
	var maelle := Node3D.new()
	maelle.set_script(load(DOSSIER.path_join("pnj.gd")))
	maelle.set("id_pnj", "pnj_test")
	current_scene.add_child(maelle)
	maelle.global_position = Vector3(-90, 0, 0)
	ecran._actualiser_les_signes()
	ecran._poser_le_but()
	_verifier(ecran.signe_de_quete("pnj_test") == "a_donner", "la quête commence par elle : « ! »")
	_verifier(ecran.signe_de_quete("pnj_autre") == "", "personne d'autre")
	_verifier(_note("[histoire] signe posé : « ! » sur pnj_test, pour l'étape 02_le_village_vide/maelle"), "le signe au journal, pour qui et pourquoi")
	var buts: Array = get_nodes_in_group(EcranHistoire.GROUPE_BUT)
	_verifier(buts.size() == 1 and buts[0].get_meta("signe", "") == "!" and (buts[0] as Node3D).global_position.is_equal_approx(Vector3(-90, 0, 0)),
		"le but est sur elle, avec son « ! »")
	var vue: Control = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Vue")
	var sur_la_carte: Array = vue.reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "but")
	_verifier(sur_la_carte.size() == 1 and sur_la_carte[0]["symbole"] == "!" and sur_la_carte[0]["vers"].x < -0.9,
		"sur la minimap : « ! » collé au bord, une flèche vers l'ouest %s" % [sur_la_carte])
	histoire.replique("pnj_test")
	ecran._actualiser_les_signes()
	_verifier(ecran.signe_de_quete("pnj_test") == "" and _note("[histoire] signe retiré : pnj_test"), "on lui a parlé : le signe s'en va, au journal")
	maelle.free()


func _tester_la_page(ecran: Node, carte: Node3D) -> void:
	print("\n-- La page « à venir » --")
	_notes.clear()
	var fermee := [""]
	var appele := [false]
	ecran.page_fermee.connect(func(id: String) -> void: fermee[0] = id, CONNECT_ONE_SHOT)
	_verifier(EcranHistoire.page_a_venir(carte, 2, func() -> void: appele[0] = true), "page_a_venir répond")
	_verifier(ecran.page_ouverte() and paused, "elle est ouverte, le jeu attend derrière")
	var textes: Array = ecran._page.get_child(0).get_child(0).get_children().map(func(l: Label) -> String: return l.text)
	_verifier(textes.size() == 6 and textes[0] == "Quête 2 · Le village vide" and textes[1] == "Les tables sont mises."
		and textes[3] == "Quelque chose respire sous le plancher." and textes[4] == "à venir",
		"le titre, trois phrases de la fiche, « à venir » : %s" % [textes])
	_verifier(_note("[histoire] page à venir montrée : quête 2, Le village vide"), "la page au journal")
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	ecran._input(clic)
	_verifier(ecran.page_ouverte(), "un clic trop tôt ne la ferme pas")
	ecran._page_ouverte_depuis -= 2.0
	ecran._input(clic)
	_verifier(not ecran.page_ouverte() and not paused, "un clic la ferme, le jeu reprend")
	_verifier(fermee[0] == "02_le_village_vide" and appele[0], "page_fermee et la suite sont appelées")
	# Deux d'un coup (deux quêtes « à venir » de suite) : l'une après l'autre.
	ecran.montrer_page_a_venir(1)
	ecran.montrer_page_a_venir(2)
	_verifier(ecran._page_id == "01_la_route" and ecran._pages_en_attente.size() == 1 and _note("[histoire] page à venir en attente : quête 2"),
		"deux pages : la seconde attend")
	ecran.fermer_la_page()
	_verifier(ecran.page_ouverte() and ecran._page_id == "02_le_village_vide", "la première fermée, la seconde s'ouvre")
	ecran.fermer_la_page()
	_verifier(not ecran.page_ouverte() and not paused, "toutes fermées, le jeu reprend")
	_verifier(_note("[histoire] page à venir fermée : 02_le_village_vide") and _note("[histoire] bouton cliqué : page à venir"),
		"la fermeture et le clic au journal")
	await process_frame


# 1280x720 : l'objectif est sous la minimap, dans l'écran, à droite.
func _tester_la_place(ecran: Node, carte: Node3D) -> void:
	print("\n-- La place de l'objectif --")
	var zone: Control = carte.get_node("Minimap/ZoneMinimap")
	var cadre: Control = zone.get_node("Cadre")
	var objectif: Control = zone.get_node("ObjectifHistoire")
	var ecran_r := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_verifier(objectif.get_global_rect().position.y >= cadre.get_global_rect().end.y, "sous la minimap, sans la couvrir")
	_verifier(ecran_r.encloses(objectif.get_global_rect()) or ecran_r.size.x < 300.0, "dans l'écran : %s dans %s" % [objectif.get_global_rect(), ecran_r])


# Les phrases importantes (ecran.json : Maëlle, le registre) attendent la fin du combat ; un clic passe.
func _tester_les_phrases(histoire: Node, ecran: Node, carte: Node3D) -> void:
	print("\n-- Une phrase à la fois ; les importantes après le combat --")
	_ecrire(DOSSIER.path_join("regeneration.gd"), "extends Node\nvar combat := false\nfunc en_combat() -> bool:\n\treturn combat\n")
	var regeneration := Node.new()
	regeneration.set_script(load(DOSSIER.path_join("regeneration.gd")))
	regeneration.name = "Regeneration"
	carte.get_node("Heros").add_child(regeneration)
	for i in 4000:  # celles d'avant s'en vont
		if histoire.phrases_en_attente() == 0 and not histoire._sous_titre.visible and histoire._ecart <= 0.0:
			break
		histoire._avancer_les_phrases(0.05)
	_notes.clear()
	regeneration.set("combat", true)
	_verifier(ecran.est_importante("maelle", "Lève-toi.") and ecran.est_importante("", "Le prêtre tenait un Registre.")
		and not ecran.est_importante("roland", "Lève ta garde."), "Maëlle et le registre sont importants, pas Roland")
	histoire._montrer_phrase("roland", "Lève ta garde.", "")
	histoire._montrer_phrase("maelle", "Tu as lu le registre.", "")
	_verifier(histoire._sous_titre.visible and "Lève ta garde." in histoire._sous_titre.text, "en combat, une phrase ordinaire s'affiche")
	histoire.passer_la_phrase()
	_verifier(not histoire._sous_titre.visible and _note("[histoire] bouton cliqué : phrase passée"), "un clic la passe, au journal")
	for i in 100:
		histoire._avancer_les_phrases(0.05)
	_verifier(not histoire._sous_titre.visible and histoire.phrases_en_attente() == 1,
		"celle de Maëlle attend la fin du combat")
	_verifier(_note("[histoire] phrase importante en attente de la fin du combat : maelle"), "au journal, une fois")
	regeneration.set("combat", false)
	histoire._avancer_les_phrases(0.05)
	_verifier(histoire._sous_titre.visible and "Tu as lu le registre." in histoire._sous_titre.text and _note("[histoire] combat fini"),
		"le combat fini, elle s'affiche")
	for i in 400:
		histoire._avancer_les_phrases(0.05)
	regeneration.free()
