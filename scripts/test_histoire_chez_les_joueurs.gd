extends SceneTree
## =============================================================================
## test_histoire_chez_les_joueurs.gd — L'histoire trouve ses gens dans la version des joueurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_chez_les_joueurs.gd
## La carte d'essai ouverte comme chez un joueur (livraison/joueurs.gd, forcé). Chaque personnage à qui
## une étape envoie parler est sur la carte, et chaque système qu'une étape demande est allumé. Puis
## Aldric : sa fenêtre montre les modèles du jeu, rien de notre galerie de choix, et Vorndrak vient.
## Et l'inverse : rien de nos coulisses n'y est (systèmes, panneaux, touches F1 et F2, terminal, mots à
## l'écran). Code 1 si échec.

const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Cartes := preload("res://scripts/cartes.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")
const COULISSES := "(?i)galerie|candidat|à choisir|avant, après|peau \\d|je prends|à tester|essais|\\bF1\\b|\\bF2\\b|terminal|immortel|licence|carte d.essai|logs/"

var _nb := 0
var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	if not ok:
		_echecs += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _pnj(id: String) -> Node3D:
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == id:
			return pnj
	return null


func _lancer() -> void:
	VersionJoueurs.force = 1
	Cartes.CARTES = VersionJoueurs.cartes(Cartes.CARTES)  # lu au lancement, avant que cet essai force la version
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.is_node_ready(), 60.0)
	for i in 120:
		await physics_frame
	_les_gens()
	await _nos_coulisses()
	await _aldric()
	VersionJoueurs.force = -1
	_verifier(_nb >= 12, "tout a été vérifié : %d" % _nb)
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _les_gens() -> void:
	print("\n-- Ceux à qui l'histoire envoie parler --")
	var vus := {}
	for fiche: Dictionary in Recit.quetes():
		for etape: Dictionary in fiche["etapes"]:
			for quoi: Dictionary in [etape] + etape.get("options", []):
				var id := Recit.pnj_de(str(quoi.get("qui", ""))) if quoi.has("qui") else ""
				if id != "" and not vus.has(id):
					vus[id] = true
					_verifier(_pnj(id) != null, "quête %s, « %s » : %s est sur la carte" % [Recit.dite_de(fiche), etape["id"], quoi["qui"]])
			var regle: Variant = etape.get("en_chemin")  # une liste, pour ceux qu'on croise en route
			var demande: Dictionary = regle.get("demande", {}) if regle is Dictionary else {}
			for genre: String in demande:
				var nom := str(demande[genre])
				var la: bool = Catalogue.systeme_actif(nom) if genre == "systeme" else LieuVivant.trouver(self, nom) != null if genre == "lieu_vivant" \
					else get_first_node_in_group(nom) != null
				_verifier(la, "quête %s, « %s » : %s « %s » y est, l'étape ne se ferme pas sans un mot" % [Recit.dite_de(fiche), etape["id"], genre, nom])


# L'autre sens : ce qui n'a rien à faire chez un joueur n'y est pas, même en appuyant sur nos touches.
func _nos_coulisses() -> void:
	print("\n-- Rien de nos coulisses --")
	var d := VersionJoueurs.donnees()
	var allumes: Array = d["systemes_eteints"].filter(func(s: String) -> bool: return Catalogue.systeme_actif(s))
	_verifier(allumes.is_empty(), "nos systèmes sont tous éteints %s" % [allumes])
	var restent: Array = d["noeuds_retires"].filter(func(n: String) -> bool: return current_scene.has_node(n))
	_verifier(restent.is_empty(), "ni F1 ni la liste des essais sur la carte %s" % [restent])
	_verifier(not MaitreDuJeu.oui(), "un joueur n'est pas maître du jeu")
	_verifier(not VersionJoueurs.option_permise("--terminal"), "le terminal ne s'ouvre pas, même demandé au lancement")
	_mots("l'écran de jeu", root)
	for touche: Key in [KEY_F1, KEY_F2, KEY_F3, KEY_F9, KEY_ENTER, KEY_KP_ENTER]:
		for appuyee: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = touche
			e.keycode = touche
			e.pressed = appuyee
			Input.parse_input_event(e)
			for i in 4:
				await process_frame
		_mots("après la touche %s" % OS.get_keycode_string(touche), root)
	for nom: String in ["terminal", "panneau_f1", "liste_a_tester"]:
		_verifier(get_nodes_in_group(nom).is_empty(), "aucun nœud « %s »" % nom)


func _aldric() -> void:
	print("\n-- La fenêtre d'Aldric --")
	var aldric := _pnj("pnj_montreur")
	if aldric == null:
		_verifier(false, "Aldric n'est pas là : ni la quête 7 ni la 13 ne se finissent")
		return
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.global_position = aldric.global_position + Vector3(1.5, 0.3, 0.0)
	await physics_frame
	var histoire: Node = root.get_node("Histoire")
	for numero: int in [7, 13]:
		histoire.deroulement.preparer(numero)
		for garde in 6:
			if histoire.deroulement.etape_en_cours().get("id", "") == "aldric":
				break
			histoire.deroulement.finir_etape()
		_verifier(histoire.attend("pnj_montreur"), "quête %d : l'histoire attend qu'on lui parle" % numero)
		current_scene.get_node("Dialogue")._ouvrir(aldric)
		await physics_frame
		_verifier(histoire.deroulement.etape_en_cours().get("id", "") != "aldric", "quête %d : on lui parle, l'étape est faite (« %s »)" % [numero, histoire.deroulement.cle_de_l_etape()])
		current_scene.get_node("Dialogue").fermer()
	var arene: Node = current_scene.get_node("Galerie")
	for cas: Array in [[1, ["jeu-loup"]], [7, ["jeu-elephant", "jeu-loup"]], [13, ["jeu-cethiel", "jeu-elephant", "jeu-loup", "jeu-vorndrak"]]]:
		histoire.deroulement.preparer(cas[0])
		arene.fenetre.ouvrir(aldric)
		await process_frame
		var montres: Array = arene.exposition.sujets.map(func(s: Dictionary) -> String: return s["id"])
		montres.sort()
		_verifier(montres == cas[1], "à la quête %d, il montre ce que l'histoire a fait voir, et rien d'autre %s" % [cas[0], montres])
		if cas[0] != 13:
			arene.fenetre.fermer()
	_verifier(arene.fenetre.est_ouverte() and not arene.fenetre.onglets().is_empty(), "elle s'ouvre, %d onglets" % arene.fenetre.onglets().size())
	_mots("sa fenêtre", arene.fenetre)
	_verifier(not _lignes.any(func(l: String) -> bool: return "la galerie ne répond pas" in l), "notre galerie n'est pas appelée")
	arene.fenetre.choisir("jeu-vorndrak")
	_verifier(await _jusqu_a(func() -> bool: return _lignes.any(func(l: String) -> bool: return "sujet jeu-vorndrak" in l), 60.0), "Vorndrak vient")
	arene.exposition.regarder(0)
	await process_frame
	_mots("le panneau de Vorndrak", arene.exposition._panneau)
	arene.exposition.faire_le_geste("vol", false)
	_verifier(arene.exposition.attaques().is_empty(), "aucune commande d'essai proposée")
	_verifier(arene.exposition.liaison.get("appels") == 0, "aucun appel au réseau, même local (%s)" % arene.exposition.liaison.get("appels"))
	_verifier(_lignes.any(func(l: String) -> bool: return "[galerie] geste jeu-vorndrak" in l), "un geste se demande, et le journal l'écrit")


# Aucun mot de nos coulisses dans ce qui se voit.
func _mots(ou: String, racine: Node) -> void:
	var cherche := RegEx.create_from_string(COULISSES)
	var trouves: Array[String] = []
	for n: Node in racine.find_children("*", "Control", true, false):
		if not (n as Control).is_visible_in_tree():
			continue
		var texte := ""
		if n is RichTextLabel:
			texte = n.get_parsed_text()
		elif n is LineEdit:
			texte = n.placeholder_text
		elif n is Label or n is Button:
			texte = n.text
		if cherche.search(texte) != null:
			trouves.append(texte.left(70))
	_verifier(trouves.is_empty(), "%s : aucun mot de nos coulisses %s" % [ou, trouves])
