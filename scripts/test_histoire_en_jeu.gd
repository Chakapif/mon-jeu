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
	joueur.reinitialiser()
