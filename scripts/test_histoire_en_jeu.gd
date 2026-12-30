extends SceneTree
## =============================================================================
## test_histoire_en_jeu.gd — Le nœud de l'histoire : phrases, décor qui dure, relance
## =============================================================================
##   godot --headless --path . -s res://scripts/test_histoire_en_jeu.gd
## Une carte d'essai réduite à un nœud : /root/Histoire y vit comme en jeu.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Recit := preload("res://scripts/histoire/recit.gd")

const DOSSIER := "user://test_histoire_en_jeu"
const SCRIPT_DECOR := "user://test_histoire_en_jeu/decor.gd"
const SCRIPT_ETAPE := "user://test_histoire_en_jeu/etape.gd"
const HORLOGE := "user://test_histoire_en_jeu/horloge.gd"

var _nb := 0
var _echecs := 0
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== L'histoire en jeu ===")
	Catalogue.choisir_reglages("essai")
	_ecrire_les_fichiers()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _notes.append(t))
	var carte := await _ouvrir_une_carte()
	var histoire: Node = root.get_node_or_null("Histoire")
	_verifier(histoire != null, "l'histoire est là, sous /root")
	if histoire == null:
		quit(1)
		return
	histoire.deroulement.dossier = DOSSIER
	Recit.oublier()
	await _tester_les_phrases(histoire)
	await _tester_le_decor_et_la_relance(histoire, carte)
	await _tester_le_secours(histoire)
	_tester_la_vague(histoire)
	_tester_le_bouton(histoire)
	Recit.oublier()
	Catalogue.choisir_reglages("")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


func _ecrire_les_fichiers() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_ecrire(SCRIPT_DECOR, "extends Node3D\nvar pose := 0\nfunc poser(_d, _decor) -> void:\n\tpose += 1\n")
	_ecrire(SCRIPT_ETAPE, "extends Node\nfunc commencer(_d, _etape) -> void:\n\tpass\n")
	var fiche := {"titre": "Le portail", "lieu": "ici", "niveau": 1, "passe": "Il est resté.",
		"decor": [{"script": SCRIPT_DECOR, "lieu": [3.0, 0.0, 4.0]}],
		"etapes": [
			{"id": "parler", "type": "parler", "qui": "pnj_villageoise", "journal": "Elle attend.",
				"phrases": [{"qui": "maelle", "texte": "Viens.", "voix": ""}]},
			{"id": "garder", "type": "script", "script": SCRIPT_ETAPE, "journal": "Tiens le portail."}]}
	_ecrire(DOSSIER.path_join("01_portail.json"), JSON.stringify(fiche))
	var sans_jeu := {"titre": "La cale", "lieu": "le navire", "niveau": 1, "passe": "Fait.", "etapes": [
		{"id": "cale", "type": "attendre", "trace": "\\[histoire\\] passage : cale ouverte", "journal": "Ouvre la cale."},
		{"id": "enfant", "type": "choisir", "journal": "L'enfant attend.", "options": [
			{"id": "emmene", "trace": "\\[histoire\\] passage : enfant emmené", "exemple": "[histoire] passage : enfant emmené"},
			{"id": "laisse", "trace": "\\[histoire\\] passage : enfant laissé", "exemple": "[histoire] passage : enfant laissé"}]}]}
	_ecrire(DOSSIER.path_join("02_cale.json"), JSON.stringify(sans_jeu))
	var porte := {"titre": "La porte", "lieu": "le château", "niveau": 1, "passe": "Tenue.",
		"a_tester": {"remettre": ["/lieu orages orage"]}, "etapes": [
		{"id": "vague", "type": "tenir", "provoque": "vague_seule", "trace": "\\[vagues\\] vague \\d+ finie",
			"journal": "Tiens la porte.", "exemple": "[vagues] vague 2 finie en 40 s : 9 ennemis"}]}
	_ecrire(DOSSIER.path_join("03_porte.json"), JSON.stringify(porte))
	_ecrire(HORLOGE, "extends Node\nvar appels := 0\nvar memoire := {\"temps_s\": 0.0, \"evenements\": {\"vagues\": {\"quand_s\": 0.0}}}\nfunc appeler(_id: String) -> String:\n\tappels += 1\n\treturn \"\"\nfunc dans(_id: String) -> float:\n\treturn 60.0\n")


func _ouvrir_une_carte() -> Node3D:
	var carte := Node3D.new()
	carte.name = "CarteDEssai"
	root.add_child(carte)
	current_scene = carte
	Histoire.demarrer(carte)
	await process_frame
	await process_frame
	return carte


func _tester_les_phrases(histoire: Node) -> void:
	print("\n-- Plusieurs phrases d'un coup --")
	for i in 400:  # celles du début de la première quête passent d'abord
		histoire._avancer_les_phrases(0.05)
	_notes.clear()
	histoire._montrer_phrase("maelle", "Lève-toi.", "")
	histoire._montrer_phrase("roland", "Je grave ton nom.", "")
	histoire._montrer_phrase("", "La pluie ne s'arrête pas.", "")
	_verifier(histoire.phrases_en_attente() == 2 and "Lève-toi." in histoire._sous_titre.text,
		"la première s'affiche, les deux autres attendent")
	var vues: Array[String] = [histoire._sous_titre.text]
	for i in 400:
		histoire._avancer_les_phrases(0.05)
		if histoire._sous_titre.visible and histoire._sous_titre.text != vues.back():
			vues.append(histoire._sous_titre.text)
	_verifier(vues.size() == 3 and "Roland" in vues[1] and vues[2] == "La pluie ne s'arrête pas.",
		"elles passent l'une après l'autre, sans s'écraser %s" % [vues])
	var a_l_ecran := _notes.filter(func(t: String) -> bool: return t.begins_with("[histoire] à l'écran")).size()
	_verifier(a_l_ecran == 3, "chacune au journal quand elle s'affiche (%d)" % a_l_ecran)


func _tester_le_decor_et_la_relance(histoire: Node, carte: Node3D) -> void:
	print("\n-- Décor qui dure, relance de l'étape « script » --")
	var joueur: Node = root.get_node("Joueur")
	joueur.reinitialiser()
	_notes.clear()
	histoire.carte_ouverte()
	histoire.replique("pnj_villageoise")
	_verifier(histoire.deroulement.etape_en_cours().get("id") == "garder" and _lancements() == 1,
		"l'étape « script » commence : son script est lancé")
	_verifier(carte.find_children("Decor_*", "", false, false).is_empty(), "pas de décor avant la fin de la quête")
	# La carte se rouvre (rechargement) : le script est relancé.
	var neuve := await _remplacer_la_carte(carte)
	histoire.carte_ouverte()
	_verifier(_lancements() == 2, "la carte rouverte : le script de l'étape est relancé")
	histoire.deroulement.finir_etape("garder")
	await process_frame
	var decors := neuve.find_children("Decor_*", "", false, false)
	_verifier(decors.size() == 1 and (decors[0] as Node3D).global_position.is_equal_approx(Vector3(3, 0, 4)) and decors[0].pose == 1,
		"la quête finie : son décor est posé, à sa place")
	var encore := await _remplacer_la_carte(neuve)
	histoire.carte_ouverte()
	_verifier(encore.find_children("Decor_*", "", false, false).size() == 1, "une autre carte ouverte : le décor est reposé")
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[histoire] décor posé")), "au journal")
	joueur.reinitialiser()


func _lancements() -> int:
	return _notes.filter(func(t: String) -> bool: return t.begins_with("[histoire] script d'étape lancé : " + SCRIPT_ETAPE)).size()


func _remplacer_la_carte(ancienne: Node) -> Node3D:
	ancienne.free()
	var carte := Node3D.new()
	carte.name = "CarteDEssai"
	root.add_child(carte)
	current_scene = carte
	await process_frame
	return carte


# Le bouton « À tester » d'une quête : la phrase à l'écran, et au journal ce qui change.
func _tester_le_bouton(histoire: Node) -> void:
	print("\n-- Le bouton d'une quête --")
	var joueur: Node = root.get_node("Joueur")
	joueur.reinitialiser()
	for i in 400:
		histoire._avancer_les_phrases(0.05)
	_notes.clear()
	var reponse: Dictionary = histoire._commande({"numero": 1})
	for i in 400:
		histoire._avancer_les_phrases(0.05)
	_verifier(reponse.get("ok", false), "la commande répond : %s" % reponse.get("texte", ""))
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[histoire] à l'écran : Ta partie")),
		"à l'écran : sa partie est copiée (ou ne l'a pas pu)")
	var lignes := _notes.filter(func(t: String) -> bool: return t.begins_with("[histoire] /histoire 1 : niveau 1 → "))
	_verifier(lignes.size() == 1 and "quêtes " in lignes[0] and "mémoire du monde" in lignes[0] and "copie : " in lignes[0],
		"au journal, une ligne : avant et après, et la copie (%s)" % [lignes])
	_notes.clear()
	histoire._commande({"numero": 3})
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[histoire] bouton : /lieu orages orage, remis à neuf")),
		"un bouton remet son boss à neuf (« remettre » de la fiche), au journal")
	joueur.reinitialiser()


# Une étape que rien du jeu ne termine : un repère devant le héros ; y marcher la fait.
func _tester_le_secours(histoire: Node) -> void:
	print("\n-- Le secours d'une étape sans jeu --")
	var heros := Node3D.new()
	heros.add_to_group("joueur")
	current_scene.add_child(heros)
	_notes.clear()
	histoire.deroulement.preparer(2)
	histoire._rafraichir()
	_verifier(histoire.deroulement.etape_en_cours().get("id") == "cale" and histoire.reperes_de_secours().size() == 1,
		"l'étape « cale » attend une ligne que rien n'écrit : un repère est posé")
	var repere: Node3D = histoire.reperes_de_secours()[0]["noeud"]
	_verifier(repere.global_position.distance_to(heros.global_position) > 3.0, "à quelques pas, pas sur le héros")
	heros.global_position = repere.global_position
	histoire._verifier_le_secours(heros)
	await process_frame
	_verifier(histoire.deroulement.etape_en_cours().get("id") == "enfant" and histoire.reperes_de_secours().size() == 2,
		"le héros y arrive : l'étape est faite ; le choix a un repère par option")
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[histoire] étape de secours : 02_cale/cale")),
		"au journal : « étape de secours »")
	var laisse: Dictionary = histoire.reperes_de_secours().filter(func(r: Dictionary) -> bool: return r["option"] == "laisse")[0]
	heros.global_position = (laisse["noeud"] as Node3D).global_position
	histoire._verifier_le_secours(heros)
	await process_frame
	_verifier(root.get_node("Joueur").histoire.faits.get("choix:enfant") == "laisse" and root.get_node("Joueur").histoire.sait("fait:02_cale")
		and histoire.reperes_de_secours().is_empty(), "le repère choisi fait le choix ; la quête est finie, plus de repère")
	heros.free()


# L'histoire provoque ce qu'elle attend : la vague est appelée, rappelée si rien ne vient.
func _tester_la_vague(histoire: Node) -> void:
	print("\n-- La quête appelle sa vague --")
	var horloge: Node = load(HORLOGE).new()
	horloge.add_to_group("horloge_du_monde")
	current_scene.add_child(horloge)
	_notes.clear()
	histoire.deroulement.avancer()
	histoire._provoquer(0.5)
	_verifier(histoire.deroulement.etape_en_cours().get("id") == "vague" and horloge.appels == 0,
		"l'étape commence, le héros loin du château : pas encore")
	histoire._provoquer(60.0)
	_verifier(horloge.appels == 1, "une minute sans venir au château : la vraie vague est appelée (%d)" % horloge.appels)
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("[histoire] vague appelée (60 s sans venir au château) : 11 ennemis")),
		"au journal, avec son nombre : %s" % [_notes.filter(func(t: String) -> bool: return "vague appelée" in t)])
	_verifier(float(horloge.memoire["evenements"]["vagues"]["quand_s"]) == 8.0, "là dans 8 s, comme le dit la fiche")
	histoire._provoquer(100.0)
	_verifier(horloge.appels == 2 and _notes.any(func(t: String) -> bool: return "rien n'est venu" in t),
		"rien n'est venu : elle est rappelée, et c'est au journal")
	root.get_node("Debug").noter("vagues", "vague 2 venue seule : 9 ennemis")
	histoire._provoquer(100.0)
	_verifier(horloge.appels == 2, "venue : on ne la rappelle plus")
	root.get_node("Debug").noter("vagues", "elle s'en va : ses coups sont donnés")
	histoire._provoquer(100.0)
	_verifier(horloge.appels == 3, "repartie sans être repoussée : elle est rappelée")
	root.get_node("Debug").noter("vagues", "vague 2 venue seule : 9 ennemis")
	root.get_node("Debug").noter("vagues", "vague 2 finie en 80 s : 9 ennemis")
	_verifier(histoire.deroulement.quete_en_cours().is_empty(), "repoussée : la quête est finie")
	horloge.free()
