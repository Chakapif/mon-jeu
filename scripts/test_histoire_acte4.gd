extends SceneTree
## =============================================================================
## test_histoire_acte4.gd — L'histoire, quêtes 16 à 18 : les scènes et leur journal
## =============================================================================
##   godot --headless --path . -s res://scripts/test_histoire_acte4.gd
## Les fiches 16 à 18 de bout en bout, puis chacune de leurs scènes jouée pour de bon
## dans une petite scène (un héros, une Maëlle), durées raccourcies : les cinq
## morceaux de la nuit, Morvan frappé ou laissé, le lac, le vide, le dernier nom.
## Chaque scène doit laisser ses lignes au journal de partie.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const Nuit := preload("res://scripts/histoire/acte4/nuit_des_esprits.gd")
const Morvan := preload("res://scripts/histoire/acte4/morvan_devant.gd")
const Fin := preload("res://scripts/histoire/acte4/le_nord_s_endort.gd")
const Apres := preload("res://scripts/histoire/acte4/apres_la_fin.gd")
const Suivante := preload("res://scripts/histoire/acte4/partie_suivante.gd")
const EtoileApres := preload("res://scripts/histoire/acte4/etoile_apres_la_fin.gd")
const MES_QUETES := ["16_les_cinq_prisonniers", "17_morvan", "18_le_nord_s_endort"]
const MOTS_INTERDITS := ["prêt ?", "attention", "danger", "mourir", "mourras", "bravo", "!"]

var _nb_tests := 0
var _nb_echecs := 0
var _compte := {}
var _lignes: Array[String] = []
var _scene: Node3D
var _heros: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'histoire, acte 4 ===")
	Catalogue.choisir_reglages("essai")
	Recit.oublier()
	root.get_node("/root/Debug").ligne_notee.connect(_lignes.append)
	_scene = Node3D.new()
	_scene.name = "Scene"
	root.add_child(_scene)
	current_scene = _scene
	_heros = Node3D.new()
	_heros.name = "Heros"
	_heros.add_to_group("joueur")
	_scene.add_child(_heros)
	_tester_les_fiches()
	_tester_le_parcours()
	await _tester_la_nuit()
	await _tester_morvan("frappe")
	await _tester_morvan("laisse")
	await _tester_morvan_relance()
	await _tester_la_fin(true)
	await _tester_la_fin(false)
	await _tester_le_vide()
	await _tester_l_etoile_apres_la_fin()
	_tester_le_train_apres_la_fin()
	await _tester_la_partie_suivante()
	await _tester_le_dragon()
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _nouveau(joueur) -> Deroulement:
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return _compte
	d.note.connect(func(message: String) -> void: root.get_node("/root/Debug").noter("histoire", message))
	root.get_node("/root/Debug").ligne_notee.connect(d.sur_trace)
	return d


func _oublier(d: Deroulement) -> void:
	if root.get_node("/root/Debug").ligne_notee.is_connected(d.sur_trace):
		root.get_node("/root/Debug").ligne_notee.disconnect(d.sur_trace)


func _attendre(secondes: float) -> void:
	await create_timer(secondes).timeout


func _note(debut: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.begins_with(debut))


# Comme histoire.gd : le nœud d'une étape « script ».
func _lancer_script(etape: Dictionary, d: Deroulement, reglages := {}) -> Node:
	var fait = (load(str(etape["script"])) as GDScript).new()
	var copie := etape.duplicate(true)
	copie["reglages"] = copie.get("reglages", {}).merged(reglages, true)
	_scene.add_child(fait)
	fait.commencer(d, copie)
	return fait


func _tester_les_fiches() -> void:
	print("\n-- Les fiches 16 à 18 --")
	var fautes := Recit.fautes().filter(func(f: String) -> bool: return MES_QUETES.any(func(q: String) -> bool: return f.begins_with(q)))
	_verifier(fautes.is_empty(), "aucune faute %s" % [fautes])
	for id: String in MES_QUETES:
		var fiche := Recit.quete(id)
		var textes: Array = []
		for etape: Dictionary in fiche["etapes"]:
			for phrase: Dictionary in etape.get("phrases", []) + etape.get("phrases_fin", []):
				textes.append(str(phrase["texte"]).to_lower())
		var propre := textes.all(func(t: String) -> bool: return MOTS_INTERDITS.all(func(m: String) -> bool: return not m in t))
		_verifier(propre, "%s : ni mise en garde ni « ! »" % id)
	var seize := Recit.quete(MES_QUETES[0])
	var esprits: Array = seize["etapes"].filter(func(e: Dictionary) -> bool: return e.has("esprit")).map(
		func(e: Dictionary) -> String: return str(e["esprit"]))
	_verifier(esprits == ReglagesBossFinal.ELEMENTS, "quête 16 : un esprit par étape, dans l'ordre du combat %s" % [esprits])


func _tester_le_parcours() -> void:
	print("\n-- De la quête 16 à la fin --")
	_compte = {}
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.script_demande.connect(func(_e: Dictionary) -> void: pass)  # les scènes sont jouées plus bas
	d.preparer(16)
	_verifier(d.quete_en_cours().get("numero", 0) == 16 and joueur.personnage.obtenir_niveau() == 60, "le bouton de la 16 : niveau 60")
	var demandes: Array = []
	d.script_demande.connect(func(e: Dictionary) -> void: demandes.append(e["id"]))
	_verifier(d.etape_en_cours().get("id", "") == "dragon", "quête 16 : d'abord son dragon, pris sur le chemin")
	d.finir_etape("dragon")  # jouée plus bas (_tester_le_dragon)
	_verifier(d.etape_en_cours().get("id", "") == "portail", "quête 16 : puis le portail noir")
	root.get_node("/root/Debug").noter("boss final", "étape DUEL, posés : ")
	for element: String in ReglagesBossFinal.ELEMENTS:
		_verifier(d.etape_en_cours().get("esprit", "") == element, "quête 16 : on attend l'esprit %s" % element)
		d.finir_etape("nuit_" + element)  # la scène vue (jouée plus bas)
	_verifier(demandes == ["nuit_air", "nuit_eau", "nuit_feu", "nuit_terre", "nuit_foudre"],
		"chaque esprit demande sa scène %s" % [demandes])
	_verifier(joueur.histoire.sait("vu:nuit_foudre") and d.quete_en_cours().get("numero", 0) == 17, "les cinq vaincus : quête 17")
	root.get_node("/root/Debug").noter("boss final", "étape FIN, posés : air, eau, feu, terre, foudre")
	_verifier(d.etape_en_cours().get("id", "") == "devant", "la fin du combat : il se met devant")
	_verifier(_note("[histoire] dit : morvan : Tu ne sais pas"), "Morvan dit sa phrase, au journal")
	demandes.clear()
	d.relancer()
	_verifier(demandes == ["devant"], "une carte rouverte : Morvan est relancé %s" % [demandes])
	d.finir_etape("devant")
	_verifier(joueur.histoire.est_mort("morvan") and d.quete_en_cours().get("numero", 0) == 18, "Morvan mort, rien ne s'arrête : quête 18")
	root.get_node("/root/Debug").noter("histoire", "fin : l'aube s'est levée")
	var dite := d.replique("pnj_villageoise")
	_verifier("tant que c'est encore moi" in dite, "Maëlle : « %s »" % dite)
	root.get_node("/root/Debug").noter("histoire", "passage : dernier geste")
	_verifier(joueur.histoire.est_mort("maelle"), "le dernier geste : elle est morte")
	root.get_node("/root/Debug").noter("histoire", "passage : nom de Maëlle")
	_verifier(joueur.histoire.valeur("choix:dernier_nom") == "maelle" and joueur.histoire.est_mort("maelle")
		and joueur.histoire.sait("fait:fin") and d.quete_en_cours().is_empty(), "le dernier nom : Maëlle, et c'est fini")
	_verifier(_note("[histoire] quête 18 finie") and _note("[histoire] compte : fin_vue"), "la fin est au journal, et dans le compte")
	var decors: Array = Recit.quete("18_le_nord_s_endort")["decor"]
	_verifier(d.verifie(decors[0]["si"]) and not d.verifie(decors[1]["si"]), "la fin reste posée jusqu'au retour de l'image")
	joueur.histoire.noter("fait:fin_eteinte")
	_verifier(not d.verifie(decors[0]["si"]) and d.verifie(decors[1]["si"]), "puis le Nord endormi, pour toujours")
	_oublier(d)
	joueur.free()


func _tester_la_nuit() -> void:
	print("\n-- Les cinq morceaux de la nuit --")
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.script_demande.connect(func(_e: Dictionary) -> void: pass)
	d.preparer(16)
	d.finir_etape("dragon")  # pris sur le chemin : joué dans _tester_le_dragon
	root.get_node("/root/Debug").noter("boss final", "étape DUEL, posés : ")
	for element: String in ReglagesBossFinal.ELEMENTS:
		var etape := d.etape_en_cours()
		var nuit := _lancer_script(etape, d, {"duree_s": 0.8, "fondu_s": 0.05})
		_lignes.clear()
		root.get_node("/root/Debug").noter("boss final", "voix prévue : %s/vaincu_1" % element)
		await _attendre(0.4)
		var image: TextureRect = nuit.find_children("*", "TextureRect", true, false).front() if is_instance_valid(nuit) \
			and not nuit.find_children("*", "TextureRect", true, false).is_empty() else null
		_verifier(image != null and image.texture != null, "%s : la scène est à l'écran" % element)
		await _attendre(1.2)
		_verifier(_note("[histoire] nuit : %s, %s" % [element, Nuit.TITRES[element]]) and _note("[histoire] nuit : %s vue" % element),
			"%s : %s, au journal" % [element, Nuit.TITRES[element]])
		_verifier(not is_instance_valid(nuit), "%s : la scène s'en va" % element)
	_verifier(d.quete_en_cours().get("numero", 0) == 17, "les cinq vues : la quête 16 est finie")
	# L'esprit s'est tu (une autre voix parlait, ou l'autel touché avant sa phrase) : son élément
	# posé suffit, la scène vient quand même.
	d.preparer(16)
	d.finir_etape("dragon")
	root.get_node("/root/Debug").noter("boss final", "étape DUEL, posés : ")
	var muette := _lancer_script(d.etape_en_cours(), d, {"duree_s": 0.8, "fondu_s": 0.05})
	_lignes.clear()
	root.get_node("/root/Debug").noter("boss final", "étape RETOUR, posés : ")
	await _attendre(0.2)
	_verifier(d.etape_en_cours().get("esprit", "") == "air" and not _note("[histoire] nuit : air, "), "l'élément pas encore posé : on attend")
	root.get_node("/root/Debug").noter("boss final", "étape A_TERRE, posés : air")
	await _attendre(1.6)
	_verifier(_note("[histoire] nuit : air vue") and d.etape_en_cours().get("esprit", "") == "eau",
		"l'esprit muet : son élément posé montre la scène, l'étape passe")
	if is_instance_valid(muette):
		muette.queue_free()
	joueur.histoire.charger_dictionnaire({})
	# Une carte rouverte après la mort de l'esprit : la scène est perdue, l'étape finit.
	d.preparer(16)
	d.finir_etape("dragon")
	root.get_node("/root/Debug").noter("boss final", "étape DUEL, posés : ")
	joueur.histoire.noter("fait:esprit_air_vaincu")
	var relance := _lancer_script(d.etape_en_cours(), d)
	await _attendre(0.2)
	_verifier(d.etape_en_cours().get("esprit", "") == "eau" and _note("[histoire] nuit : air, esprit déjà vaincu"),
		"relancée après sa mort, l'étape de l'air finit")
	if is_instance_valid(relance):
		relance.queue_free()
	_oublier(d)
	joueur.free()


func _tester_morvan(comment: String) -> void:
	print("\n-- Morvan : %s --" % comment)
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.script_demande.connect(func(_e: Dictionary) -> void: pass)
	d.preparer(17)
	root.get_node("/root/Debug").noter("boss final", "étape FIN, posés : rien")
	_heros.global_position = Vector3(10, 0, 10)
	_lignes.clear()
	var morvan = _lancer_script(d.etape_en_cours(), d, {"apres_s": 0.05, "rien_s": 0.3, "a_genoux_s": 0.1,
		"patience_s": 0.6 if comment == "laisse" else 60.0})
	await _attendre(0.3)
	var la := _scene.get_node_or_null("MorvanDevant") as Node3D
	_verifier(la != null and la.global_position.distance_to(_heros.global_position) < 3.0, "il est devant le héros")
	_verifier(_scene.get_node_or_null("NeantOuvert") != null, "le Néant reste ouvert au-dessus")
	if comment == "frappe":
		for i in 3:
			var cible = morvan.get("_cible")
			if cible != null and is_instance_valid(cible):
				cible.subir_degats(40)
			await _attendre(0.25)
		_verifier(_note("[histoire] Morvan : frappé") and _note("[histoire] Morvan : se relève"), "frappé, il se relève, au journal")
	else:
		await _attendre(0.6)
	await _attendre(0.6)
	_verifier(joueur.histoire.valeur("choix:morvan") == comment and _note("[histoire] choix morvan : %s" % comment), "choix:morvan = %s, au journal" % comment)
	_verifier(_note("[histoire] passage : rien ne s'arrête") and d.quete_en_cours().get("numero", 0) == 18, "rien ne s'arrête : quête 18")
	_verifier(not is_instance_valid(morvan), "la scène s'en va")
	_oublier(d)
	joueur.free()
	var neant := _scene.get_node_or_null("NeantOuvert")
	if neant != null:
		neant.free()


func _tester_morvan_relance() -> void:
	print("\n-- Morvan : une carte rouverte après sa chute --")
	for ancien in _scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("MorvanDevant")):
		ancien.free()  # celui d'avant, qui s'efface encore
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(17)
	root.get_node("/root/Debug").noter("boss final", "étape FIN, posés : rien")
	joueur.histoire.noter("choix:morvan", "frappe")
	_lignes.clear()
	var morvan = _lancer_script(d.etape_en_cours(), d, {"rien_s": 0.2})
	await _attendre(0.5)
	_verifier(_note("[histoire] Morvan : déjà tombé") and _scene.get_node_or_null("MorvanDevant") == null,
		"il ne revient pas, seul le Néant reste")
	_verifier(d.quete_en_cours().get("numero", 0) == 18, "et rien ne s'arrête : quête 18")
	if is_instance_valid(morvan):
		morvan.queue_free()
	_oublier(d)
	joueur.free()
	var neant := _scene.get_node_or_null("NeantOuvert")
	if neant != null:
		neant.free()


func _faire_maelle() -> Node3D:
	var ancienne := _scene.get_node_or_null("Maelle")
	if ancienne != null:
		ancienne.free()
	var modele := GDScript.new()
	modele.source_code = "extends Node3D\nvar id_pnj := \"pnj_villageoise\"\n"
	modele.reload()
	var maelle: Node3D = modele.new()
	maelle.name = "Maelle"
	_scene.add_child(maelle)
	maelle.add_to_group("pnj_amicaux")
	maelle.global_position = Vector3(1.8, 0, -6)
	return maelle


# Comme sur la carte : sous « Essais », pas à la racine.
func _faire_le_mur_de_la_cour() -> Node3D:
	var essais := Node3D.new()
	essais.name = "Essais"
	_scene.add_child(essais)
	var mur := Node3D.new()
	mur.name = "MurDesNoms"
	mur.add_to_group(&"mur_des_noms")
	essais.add_child(mur)
	mur.global_position = Vector3(81, 0, 9)
	return mur


# Comme histoire.gd : le décor de la fin, posé sur la carte.
func _poser_la_fin(d: Deroulement, reglages: Dictionary):
	var fin = Fin.new()
	_scene.add_child(fin)
	fin.poser(d, Recit.quete("18_le_nord_s_endort")["decor"][0])
	fin._fiche = fin._fiche.duplicate(true)
	fin._fiche["reglages"].merge(reglages, true)
	return fin


func _nettoyer() -> void:
	for nom_noeud in ["EauDuLac", "MurDesNoms", "LueurDeMaelle", "CielQuiDescend", "VideQuiAvance", "NeantOuvert", "Essais"]:
		var reste := _scene.get_node_or_null(nom_noeud)
		if reste != null:
			reste.free()


func _tester_la_fin(avec_la_lueur: bool) -> void:
	print("\n-- Le Nord s'endort (%s) --" % ("son nom à elle" if avec_la_lueur else "le sien"))
	_compte = {}
	var joueur = Joueur.new()
	joueur.personnage.definir_nom("Le Dernier")
	var maelle := _faire_maelle()
	var de_la_cour: Node3D = _faire_le_mur_de_la_cour() if avec_la_lueur else null
	var d := _nouveau(joueur)
	_lignes.clear()
	d.preparer(18)
	_heros.global_position = Vector3(72, 0, -104)  # la fin de Morvan, déjà au lac, à 5 m
	var noeud = _poser_la_fin(d, {"geste_s": 0.1, "retour_s": 0.5, "silence_s": 0.1, "efface_s": 0.3,
		"referme_s": 0.1, "eteint_s": 0.05, "noir_s": 0.1, "aube_s": 1.0})
	await _attendre(0.4)
	_verifier(d.etape_en_cours().get("id", "") == "aube", "déjà au lac à la fin de Morvan : l'aube ne passe pas toute seule")
	var place := Vector3(67, 0, -100)
	_verifier(Vector2(maelle.global_position.x, maelle.global_position.z).distance_to(Vector2(place.x, place.z)) < 0.5,
		"Maëlle est au bord du lac")
	_verifier(_scene.get_node_or_null("EauDuLac") != null and _scene.get_node_or_null("NeantOuvert") != null,
		"l'eau du lac est noire, le Néant ouvert")
	_heros.global_position = place + Vector3(-5, 0, 0)
	d.sur_position(_heros.global_position, "essai")
	await _attendre(1.2)
	_verifier(d.etape_en_cours().get("id", "") == "eau_noire" and _note("[histoire] fin : l'aube s'est levée"),
		"le héros reste au lac, l'aube se lève : on peut lui parler")
	var dite := d.replique("pnj_villageoise")
	_verifier("tant que c'est encore moi" in dite, "Maëlle : « %s »" % dite)
	await _attendre(0.4)
	_verifier(_scene.get_node_or_null("VideQuiAvance") != null and _scene.get_node_or_null("CielQuiDescend") != null,
		"le ciel descend, le vide avance")
	_verifier(_note("[histoire] fin : le ciel descend"), "au journal, sans rien à l'écran")
	var cible = noeud.get("_cible")
	_verifier(cible != null and cible.touchable, "elle peut être frappée")
	var geste: Dictionary = d.etape_en_cours()
	var delai: float = geste["aide"]["apres_s"]
	geste["aide"]["apres_s"] = 0.5
	await _attendre(1.2)
	geste["aide"]["apres_s"] = delai
	_verifier(geste["id"] == "geste" and geste["journal"] == geste["aide"]["journal"], "sans un geste, l'objectif aide (« %s »)" % geste["journal"])
	if cible != null:
		cible.subir_degats(25)
	_verifier(geste["journal"] == "Le ciel descend.", "dès le geste, il ne le demande plus (« %s »)" % geste["journal"])
	await _attendre(0.8)
	_verifier(_note("[histoire] fin : Maëlle frappée") and _note("[histoire] passage : dernier geste"), "un geste, le silence, au journal")
	_verifier(_note("[histoire] dit : maelle : Merci. Les autres n'ont jamais pu."), "ses derniers mots, avant sa mort")
	_verifier(joueur.histoire.est_mort("maelle"), "elle est morte")
	await _attendre(0.4)
	_verifier(not maelle.visible, "sa place est vide")
	_verifier(_note("[histoire] fin : le Néant se referme"), "le Néant se referme, au journal")
	var eau := _scene.get_node_or_null("EauDuLac") as MeshInstance3D
	_verifier(eau != null and (eau.material_override as StandardMaterial3D).albedo_color.b > 0.5, "l'eau redevient claire")
	var lueur := _scene.get_node_or_null("LueurDeMaelle") as Node3D
	var murs := get_nodes_in_group(&"mur_des_noms")
	var mur := murs[0] as Node3D if not murs.is_empty() else null
	_verifier(lueur != null and mur != null, "sa lueur reste, le mur attend")
	_verifier(murs.size() == 1 and _scene.find_children("MurDesNoms*", "Node3D", true, false).size() == 1 and (de_la_cour == null or mur == de_la_cour),
		"un seul mur, celui de la cour quand elle en a un (%d)" % murs.size())
	if avec_la_lueur and lueur != null:
		_heros.global_position = lueur.global_position
		await _attendre(0.4)
		_verifier(_note("[histoire] fin : la lueur de Maëlle suit le héros"), "la lueur le suit")
	if mur != null:
		_heros.global_position = mur.global_position
	await _attendre(1.6)
	var voulu := "maelle" if avec_la_lueur else "le_sien"
	var nom := "Maëlle" if avec_la_lueur else "Le Dernier"
	_verifier(joueur.histoire.valeur("choix:dernier_nom") == voulu and _note("[histoire] fin : dernier nom gravé : %s" % nom),
		"le dernier nom : %s" % nom)
	_verifier(Compte.mur(_compte).any(func(l: Dictionary) -> bool: return l["nom"] == nom and l["quoi"] == "dernier_nom"),
		"gravé dans le compte")
	_verifier(_note("[histoire] fin : l'image s'éteint avant qu'on lise") and d.quete_en_cours().is_empty(), "l'image s'éteint, l'histoire est finie")
	await _attendre(1.0)
	_verifier(_note("[histoire] fin : le jour") and joueur.histoire.sait("fait:fin_eteinte"), "le jour revient, la fin s'en va")
	if is_instance_valid(noeud):
		noeud.queue_free()
	_nettoyer()
	var apres = Apres.new()
	_scene.add_child(apres)
	apres.poser(d, {})
	_verifier(_note("[histoire] après la fin : l'eau est claire") and get_nodes_in_group(&"mur_des_noms").size() == 1,
		"après : l'eau claire et le mur, à chaque carte")
	apres.queue_free()
	_nettoyer()
	_oublier(d)
	joueur.free()


func _tester_le_vide() -> void:
	print("\n-- Personne ne lève son arme --")
	_compte = {}
	var joueur = Joueur.new()
	_faire_maelle()
	var d := _nouveau(joueur)
	_lignes.clear()
	d.preparer(18)
	var noeud = _poser_la_fin(d, {"vide_s": 0.6, "aube_s": 0.2})
	await _attendre(0.4)
	_heros.global_position = Vector3(62, 0, -104)
	d.sur_position(_heros.global_position, "essai")
	await _attendre(0.5)
	d.replique("pnj_villageoise")
	await _attendre(1.2)
	_verifier(_note("[histoire] fin : le vide a tout pris"), "le vide prend tout, au journal")
	_verifier(d.etape_en_cours().get("id", "") == "geste", "elle n'est pas morte : l'histoire n'avance pas")
	noeud.queue_free()
	_nettoyer()
	_oublier(d)
	joueur.free()


# Après la fin, une étoile tombe une fois (etoile_apres_la_fin.gd) : pas tant que le héros se
# bat, puis loin de lui, au journal ; la mémoire le sait, le décor s'en va. La pluie d'étoiles
# est remplacée par une fausse, qui dit seulement ce qu'on lui demande.
func _tester_l_etoile_apres_la_fin() -> void:
	print("\n-- Après la fin : une étoile tombe, une fois --")
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.script_demande.connect(func(_e: Dictionary) -> void: pass)
	d.preparer(18)
	joueur.histoire.noter("fait:fin")
	joueur.histoire.noter("fait:fin_eteinte")
	var decors: Array = Recit.quete("18_le_nord_s_endort")["decor"]
	var decor: Dictionary = decors.filter(func(x: Dictionary) -> bool: return str(x.get("script", "")).ends_with("etoile_apres_la_fin.gd"))[0]
	_verifier(d.verifie(decor["si"]), "l'image revenue : le décor de l'étoile est posé")
	var fausse := Node.new()
	var code := GDScript.new()
	code.source_code = "extends Node\nvar raison := \"un combat\"\nvar tombee = null\n" \
		+ "func en_cours() -> bool:\n\treturn tombee != null\n" \
		+ "func pourquoi_pas(_j) -> String:\n\treturn raison\n" \
		+ "func chercher(autour: Vector3) -> Variant:\n\treturn autour + Vector3(60, 0, 0)\n" \
		+ "func tomber(ou: Vector3) -> Node3D:\n\ttombee = ou\n\treturn null\n"
	code.reload()
	fausse.set_script(code)
	fausse.add_to_group("pluie_d_etoiles")
	_scene.add_child(fausse)
	_lignes.clear()
	var etoile := EtoileApres.new()
	_scene.add_child(etoile)
	etoile.poser(d, decor)
	etoile._attendre_s = 1.0
	await _attendre(2.5)
	_verifier(fausse.tombee == null and _lignes.any(func(l: String) -> bool: return "l'étoile attend (un combat)" in l),
		"le héros se bat : elle attend, au journal")
	fausse.raison = ""
	await _attendre(3.0)
	_verifier(fausse.tombee == _heros.global_position + Vector3(60, 0, 0) and _note("[histoire] après la fin : une étoile tombe en ("),
		"libre : elle tombe loin de lui, au journal")
	_verifier(_note("[histoire] dit :  : Quelque chose tombe encore du ciel."), "une seule phrase, sans annoncer la suite")
	_verifier(joueur.histoire.sait("vu:etoile_apres_la_fin") and not d.verifie(decor["si"]), "la mémoire le sait : le décor s'en va")
	fausse.tombee = null
	await _attendre(2.5)
	_verifier(fausse.tombee == null, "elle ne retombe pas d'ici : l'horloge du monde fait les suivantes")
	etoile.queue_free()
	fausse.queue_free()
	_oublier(d)
	joueur.free()


# Après la fin, la forteresse se vide, mais le chauffeur reste à la gare et Aldric à son arène,
# loin d'elle : la carte de jeu et ses créatures restent atteignables, rien ne se ferme.
func _tester_le_train_apres_la_fin() -> void:
	print("\n-- Après la fin : le train part toujours --")
	var poses: Dictionary = {}
	for id_pnj: String in ["pnj_chauffeur", "pnj_montreur", "pnj_marchande_armes", "pnj_marchand"]:
		var modele := GDScript.new()
		modele.source_code = "extends Node3D\nvar id_pnj := \"%s\"\n" % id_pnj
		modele.reload()
		var pnj: Node3D = modele.new()
		_scene.add_child(pnj)
		pnj.add_to_group("pnj_amicaux")
		poses[id_pnj] = pnj
	var partis := Apres.vider_la_forteresse(_scene, Recit.quete("18_le_nord_s_endort"))
	_verifier(poses["pnj_chauffeur"].visible and poses["pnj_chauffeur"].is_in_group("pnj_amicaux"), "le chauffeur reste à la gare")
	_verifier(poses["pnj_montreur"].visible and poses["pnj_montreur"].is_in_group("pnj_amicaux"), "Aldric reste à son arène")
	_verifier(poses["pnj_marchande_armes"].visible and not poses["pnj_marchand"].visible and partis >= 1,
		"Isaure reste, les autres sont partis (%d)" % partis)
	for pnj: Node3D in poses.values():
		pnj.queue_free()


func _tester_la_partie_suivante() -> void:
	print("\n-- La partie suivante --")
	_compte = {}
	Compte.noter(_compte, "fin_vue")
	var entree: Array = Recit.a_l_ouverture().filter(func(e: Dictionary) -> bool: return str(e["script"]).ends_with("partie_suivante.gd"))
	_verifier(entree.size() == 1, "à chaque ouverture de carte, la partie suivante est regardée")
	if entree.is_empty():
		return
	var ancien = Joueur.new()
	ancien.histoire.noter("fait:18_le_nord_s_endort")
	var d := _nouveau(ancien)
	_verifier(not d.verifie(entree[0]["si"]), "pas pour le héros qui a fini")
	_oublier(d)
	ancien.free()
	var neuf = Joueur.new()
	var e := _nouveau(neuf)
	_verifier(e.verifie(entree[0]["si"]), "pour le héros suivant, d'un compte qui a vu la fin")
	var maelle := _faire_maelle()
	_lignes.clear()
	var enfant = Suivante.new()
	_scene.add_child(enfant)
	enfant.ouvrir(e)
	_verifier(enfant.global_position.distance_to(Vector3(1.8, 0, -6)) < 0.1 and maelle.global_position.distance_to(Vector3(1.8, 0, -6)) > 1.0,
		"l'enfant est assis à sa place, Maëlle un peu plus loin")
	_verifier(_note("[histoire] partie suivante : l'enfant est assis au bord de la route"), "au journal")
	enfant.queue_free()
	maelle.queue_free()
	_oublier(e)
	neuf.free()


# Quête 16, « dragon » (acte3/oeuf_et_dragon.gd) : monté, elle est faite. Sans œuf ni dragon, l'œuf est au
# lac ; il grandit, l'objectif le dit ; au pied de l'escalier sans monter, elle attend.
func _tester_le_dragon() -> void:
	print("\n-- Quête 16 : son dragon --")
	var joueur = root.get_node("/root/Joueur")
	var sauvegarde := root.get_node("/root/Sauvegarde")
	var carte_avant: String = sauvegarde.carte
	sauvegarde.carte = "essai"
	var dragon_avant: Dictionary = joueur.dragon
	var modele := GDScript.new()
	modele.source_code = "extends Node3D\nvar _pret := true\nvar oeuf: Node3D\nvar dragon: Node3D\nvar _prise: Node3D\nfunc laisser(ou: Vector3) -> void:\n\toeuf = Node3D.new()\n\t_prise = oeuf\n\tadd_child(oeuf)\n\toeuf.global_position = ou\nfunc _feu_le_plus_proche() -> Node3D:\n\treturn self\n"
	modele.reload()
	var gardien: Node3D = modele.new()
	gardien.add_to_group("oeuf_de_la_carte")
	_scene.add_child(gardien)
	_lignes.clear()
	joueur.dragon = {}
	var d := _nouveau(joueur)
	d.script_demande.connect(func(_e: Dictionary) -> void: pass)
	d.preparer(16)
	_verifier(d.etape_en_cours().get("id", "") == "dragon", "la quête 16 commence par son dragon")
	var fait: Node = (load(str(d.etape_en_cours()["script"])) as GDScript).new()
	_scene.add_child(fait)
	fait.commencer(d, d.etape_en_cours())
	for cas: Array in [["", "lac"], ["porte", "feu"], ["couve", "éclore"], ["petit", "grandit"], ["grand", "Monte"]]:
		joueur.dragon = {} if cas[0] == "" else {"etape": cas[0]}
		_heros.global_position = Vector3(72.0, 0.0, -104.0)
		await _attendre(1.2)
		_verifier(d.etape_en_cours().get("id", "") == "dragon" and str(cas[1]) in str(d.etape_en_cours()["journal"]),
			"« %s » : elle attend, et l'objectif dit quoi faire (« %s »)" % [cas[0], d.etape_en_cours()["journal"]])
	_verifier(gardien.oeuf != null and _note("[histoire] dit :  : Ton dragon tourne"), "l'œuf est au lac, et l'étape se dit")
	root.get_node("/root/Debug").noter("dragon allié", "monté en (1.0, 2.0, 3.0)")
	await _attendre(0.2)
	_verifier(d.etape_en_cours().get("id", "") == "portail" and not joueur.histoire.sait("passe:16_les_cinq_prisonniers/dragon")
		and _note("[histoire] dit :  : Le sol s'éloigne"), "monté : l'étape est faite, au journal")
	if is_instance_valid(fait):
		fait.queue_free()
	gardien.queue_free()
	_oublier(d)
	joueur.dragon = dragon_avant
	sauvegarde.carte = carte_avant
	_heros.global_position = Vector3.ZERO
