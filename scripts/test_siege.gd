extends "res://scripts/test_mur_cassable.gd"
## =============================================================================
## test_siege.gd — Le siège du château : la cloche, les vagues, gagner, perdre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege.gd
## Carte d'essai, systèmes « chateau_cassable » et « siege » forcés. Les ennemis sont
## arrêtés dès leur arrivée sauf dans la vague jouée pour de vrai. Code 1 si échec.

const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const Joueur := preload("res://scripts/joueur.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const FICHE_SIEGE := "res://scripts/bdd/data/fiches_essais/siege.json"
const ABRI := Vector3(90, 0.2, 22)

var _siege: Node3D
var _sauvegarde: Node
var _lignes: Array[String] = []


func _tout_tester() -> void:
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	_personnage = root.get_node("Joueur").personnage
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_verifier(not Catalogue.systeme_actif("siege"), "éteint tant que l'utilisateur ne l'a pas vu")
	Catalogue.forcer_systeme("chateau_cassable", true)
	await _ouvrir_l_essai()
	_verifier(_siege == null and _cloche().zone == null, "éteint : la cloche ne se clique pas")
	Catalogue.forcer_systeme("siege", true)
	await _ouvrir_l_essai()
	_tester_les_donnees()
	await _tester_la_cloche()
	await _tester_les_dix_vagues()
	await _tester_la_recompense()
	_tester_la_recompense_du_jeu()
	await _tester_une_vraie_vague()
	await _tester_le_coffre_detruit()
	await _tester_le_heros_tombe()
	await _tester_quitter()
	await _tester_l_avis_du_menu()
	_tester_la_trace_du_siege()


func _ouvrir_l_essai() -> void:
	await _ouvrir("essai")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_siege = get_first_node_in_group("siege")
	await _attendre(Navigation.pour(_joueur).est_prete, 120.0)
	_mettre_a_l_abri()


func _mettre_a_l_abri() -> void:
	_personnage.restaurer_tout()
	_joueur.global_position = ABRI
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


func _cloche() -> Node3D:
	return get_first_node_in_group("chateau_cassable").cloche


# Tout va vite, et personne ne bouge en arrivant.
func _presser(immobiles := true) -> void:
	_siege.reglages = _siege.reglages.merged({"alerte_s": 0.2, "annonce_s": 0.1, "pause_s": 0.2}, true)
	if immobiles and not _siege.child_entered_tree.is_connected(_figer):
		_siege.child_entered_tree.connect(_figer)
	elif not immobiles and _siege.child_entered_tree.is_connected(_figer):
		_siege.child_entered_tree.disconnect(_figer)


func _figer(noeud: Node) -> void:
	if noeud.is_in_group("ennemis"):
		noeud.process_mode = Node.PROCESS_MODE_DISABLED


func _tester_les_donnees() -> void:
	print("-- Les dix vagues --")
	var vagues: Array = _siege.reglages["vagues"]
	_verifier(vagues.size() == 10, "dix vagues")
	var ids := {}
	var faux := []
	for i in vagues.size():
		if i > 0 and int(vagues[i]["debout_max"]) < int(vagues[i - 1]["debout_max"]):
			faux.append("vague %d" % (i + 1))
		for groupe: Dictionary in vagues[i]["groupes"]:
			for id: String in groupe.get("ennemis", {groupe.get("tombe", ""): 1}):
				ids[id] = true
			if groupe.has("par") and not _siege.reglages["entrees"].has(groupe["par"]):
				faux.append(groupe["par"])
	for id: String in ids:
		if _siege._fiche(id).is_empty() and id != "infernal":  # il arrive avec la PR #384
			faux.append(id)
	_verifier(faux.is_empty(), "de plus en plus de monde, des ennemis et des portes qui existent (%s)" % [faux])
	_verifier(int(vagues[-1]["debout_max"]) == 12 and vagues[-1].get("chef", false), "douze debout au plus, un chef à la fin")


func _tester_la_cloche() -> void:
	print("-- La cloche --")
	_remplir_le_coffre()
	await _images(120)
	_verifier(not _siege.en_cours(), "rien ne commence tout seul")
	_verifier(not _cloche().zone.a_portee(), "de loin, elle ne se clique pas")
	_joueur.global_position = _cloche().global_position + Vector3(0, 0.2, 2.0)
	await _images(5)
	_verifier(_cloche().zone.a_portee() and _cloche().zone.invite() == "Clic droit : sonner la cloche, pour lancer le siège", _cloche().zone.invite())
	_verifier(_cloche().zone.clic_droit() and not _siege.en_cours(), "un clic prévient seulement")
	await _images(5)
	_verifier(_cloche().zone.invite().contains("encore une fois"), _cloche().zone.invite())
	await _images(roundi(float(_siege.reglages["confirmer_s"]) * 60.0) + 30)
	_verifier(not _siege.en_cours() and _cloche().zone.invite().contains("sonner la cloche"), "sans second clic, il oublie")
	_cloche().zone.clic_droit()
	_cloche().zone.clic_droit()
	_verifier(_siege.en_cours() and _siege.etat == _siege.Etat.ALERTE, "deux clics : l'alerte")
	_verifier(absf(_siege._attente - 60.0) < 0.5, "une minute avant la première vague")
	_verifier(_cloche().sonne() and not _cloche().zone.a_portee(), "la cloche sonne, et ne se clique plus")
	_verifier(_siege.empechement() != "", "« %s »" % _siege.empechement())
	_verifier(get_first_node_in_group("chateau_cassable").portes.values().all(func(p: Node) -> bool: return not p.ouverte), "les trois portes se ferment")
	_verifier(_siege._barre.visible and _siege._barre.valeur() == int(_siege.reglages["vie_du_coffre"]), "la vie du coffre s'affiche")
	_verifier(_siege.commande(["stop"]) != "" and not _siege.en_cours()
		and _sauvegarde.coffre.compter("pierre") == 7 and CibleDeMission.de(_siege._coffre()) == null, "/siege stop : rien n'est perdu")
	_mettre_a_l_abri()


# Chaque vague : le bon nombre d'ennemis, par les bonnes portes, jamais trop à la fois.
func _tester_les_dix_vagues() -> void:
	print("-- Les dix vagues, ennemis battus dès leur arrivée --")
	_presser()
	var faux := []
	for i in 10:
		await _une_vague(i, faux)
	_verifier(faux.is_empty(), "dix vagues : nombre, places et annonces (%s)" % [faux])


func _une_vague(i: int, faux: Array) -> void:
	var vague: Dictionary = _siege.reglages["vagues"][i]
	var voulu := 0
	for groupe: Dictionary in vague["groupes"]:
		for id: String in groupe.get("ennemis", {}):
			voulu += int(groupe["ennemis"][id])
	_siege.commencer(i + 1)
	var vus := {}
	var marques := {}
	var trop := 0
	var fin := [false]
	_siege.fini.connect(func(_g: bool) -> void: fin[0] = true, CONNECT_ONE_SHOT)
	for image in 60 * 40:
		await physics_frame
		for marque: Vector2 in _siege.marques():
			marques[marque] = true
		if fin[0] or _siege.numero > i + 1:
			break
		trop = maxi(trop, _siege.ennemis_vivants().size())
		for ennemi: Node3D in _siege.ennemis_vivants():
			if vus.has(ennemi):
				continue
			vus[ennemi] = true
			if Navigation.pour(_siege).au_plus_pres(ennemi.global_position).distance_to(ennemi.global_position) > 1.0:
				faux.append("vague %d : %s hors du sol" % [i + 1, ennemi.id_pnj])
		if trop >= int(vague["debout_max"]) or image % 30 == 29:
			for ennemi: Node in _siege.ennemis_vivants():
				ennemi.subir_degats(100000)
	var sans_infernal := 0
	for groupe: Dictionary in vague["groupes"]:
		if groupe.has("tombe") and not _siege._fiche(groupe["tombe"]).is_empty():
			sans_infernal += 1
	if vus.size() != voulu + sans_infernal:
		faux.append("vague %d : %d ennemis au lieu de %d" % [i + 1, vus.size(), voulu + sans_infernal])
	if trop > int(vague["debout_max"]):
		faux.append("vague %d : %d debout" % [i + 1, trop])
	var portes := {}
	for groupe: Dictionary in vague["groupes"]:
		if groupe.has("par"):
			portes[groupe["par"]] = true
	if marques.size() != portes.size():
		faux.append("vague %d : %d portes annoncées au lieu de %d" % [i + 1, marques.size(), portes.size()])
	if i == 9 and not fin[0] or i < 9 and _siege.etat != _siege.Etat.PAUSE:
		faux.append("vague %d : état %s après" % [i + 1, _siege.etat])
	_siege.commande(["stop"])
	await _images(3)


func _tester_la_recompense() -> void:
	print("-- La récompense, après la dixième vague --")
	var coffre: StaticBody3D = _siege.get_node_or_null("Recompense")
	_verifier(coffre != null and coffre.etat == coffre.Etat.OUVRABLE, "un coffre attend dans la cour")
	if coffre == null:
		return
	var place := coffre.global_position
	_verifier(place.distance_to(_cloche().global_position) < 5.0
		and Navigation.pour(_joueur).au_plus_pres(place).distance_to(place) < 2.0, "près de la cloche, sur du libre")
	var propose: Array[String] = coffre.objets()
	_verifier(propose.size() == 3 and propose.all(func(cle: String) -> bool: return cle.contains(":epique")),
		"trois équipements épiques : %s" % [propose])
	_verifier(_sauvegarde._lire_chateau(JSON.parse_string(JSON.stringify(_sauvegarde.chateau)), []).get("recompense", -1) == coffre.graine,
		"pas encore ouvert, il est dans la partie")
	_siege._poser_la_recompense()
	_verifier(_siege.find_children("Recompense*", "", false, false).size() == 1, "un seul coffre à la fois")
	coffre._donner(propose[0])
	_verifier(not _sauvegarde.chateau.has("recompense") and not coffre.a_portee()
		and root.get_node("Joueur").inventaire.compter(propose[0]) == 1, "un objet pris, le coffre est vide pour de bon")


# La décision du game designer, dans les données communes : très rarement un légendaire.
func _tester_la_recompense_du_jeu() -> void:
	var commune: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalogue.CHEMIN_SIEGE))["recompense"]
	var coffre: StaticBody3D = load("res://scripts/coffre_de_camp.gd").new()
	coffre.reglages = commune
	root.add_child(coffre)
	var avec := 0
	var faux := []
	for graine in 600:
		coffre.graine = graine
		coffre._objets.clear()
		var propose: Array[String] = coffre.objets()
		var rares := propose.filter(func(cle: String) -> bool: return cle.contains(":legendaire")).size()
		var epiques := propose.filter(func(cle: String) -> bool: return cle.contains(":epique")).size()
		avec += int(rares > 0)
		if propose.size() != 3 or rares + epiques != 3:
			faux.append(propose.duplicate())
	coffre.free()
	_verifier(faux.is_empty(), "carte de jeu : trois équipements, épiques ou légendaires %s" % [faux.slice(0, 3)])
	_verifier(avec >= 4 and avec <= 40, "très rarement un légendaire : %d coffres sur 600" % avec)


func _tester_une_vraie_vague() -> void:
	print("-- Une vague, pour de vrai --")
	_presser(false)
	_mettre_a_l_abri()
	_siege.commencer(1)
	var pv := int(_siege.reglages["vie_du_coffre"])
	var touche := await _attendre(func() -> bool: return _siege._cible.pv < pv, 60.0)
	_verifier(touche >= 0.0, "ils passent la grande porte et frappent le coffre après %.0f s" % touche)
	_verifier(_siege._barre.valeur() == _siege._cible.pv, "la barre suit")
	_verifier(_siege.ennemis_vivants().size() == 5, "cinq debout")
	_siege.commande(["stop"])
	await _images(3)
	_verifier(get_nodes_in_group("ennemis").all(func(e: Node) -> bool: return e.get_meta("origine", "") != "siège, vague 1"), "arrêté : ils disparaissent")


func _remplir_le_coffre() -> void:
	_sauvegarde.coffre.vider()
	_sauvegarde.coffre.ajouter("pierre", 7)


func _tester_le_coffre_detruit() -> void:
	print("-- Le coffre détruit --")
	_presser()
	_remplir_le_coffre()
	_siege.commencer(1)
	await _attendre(func() -> bool: return _siege.ennemis_vivants().size() == 5, 10.0)
	var un: Node3D = _siege.ennemis_vivants()[0]
	var fins := []
	_siege.fini.connect(func(g: bool) -> void: fins.append(g), CONNECT_ONE_SHOT)
	_siege._cible.recevoir(100000, un)
	_verifier(fins == [false] and not _siege.en_cours(), "perdu, dit une fois")
	_verifier(_sauvegarde.coffre.compter("pierre") == 0, "ce que contenait le coffre est perdu")
	_verifier(_siege.empechement().contains("reste"), "« %s »" % _siege.empechement())
	un.process_mode = Node.PROCESS_MODE_INHERIT
	un.global_position = ABRI + Vector3(8, 0.1, 0)
	await _images(20)
	_verifier(un.etat in [un.Etat.POURSUITE, un.Etat.ATTAQUE], "ceux qui restent s'en prennent au héros")
	_siege._vivants.filter(func(e: Node) -> bool: e.queue_free(); return false)
	await _images(3)
	_verifier(_siege.empechement() == "", "eux partis, on peut recommencer")
	_verifier(not _sauvegarde.chateau.has("siege"), "rien ne reste écrit")


func _tester_le_heros_tombe() -> void:
	print("-- Le héros tombe --")
	_presser()
	_remplir_le_coffre()
	_siege.commencer(1)
	await _images(5)
	_joueur.get_node("CombatJoueur").tuer(true, "essai")
	_verifier(await _attendre(func() -> bool: return not _siege.en_cours(), 10.0) >= 0.0, "le siège est perdu")
	_verifier(_sauvegarde.coffre.compter("pierre") == 7, "mais le coffre, debout, garde tout")
	await _attendre(func() -> bool: return _personnage.est_vivant(), 15.0)
	_mettre_a_l_abri()


func _tester_quitter() -> void:
	print("-- Quitter en plein siège --")
	_presser()
	_remplir_le_coffre()
	_siege.commencer(4)
	_verifier(_sauvegarde.chateau.get("siege") == 4, "la partie dit : siège en cours, vague 4")
	var auto := Sauvegarde.new()
	auto.chemin = "user://test_siege.json"
	var joueur := Joueur.new()
	auto.chateau = _sauvegarde.chateau.duplicate(true)
	auto.sauvegarder(Vector3.ZERO, joueur)
	auto.chateau = {}
	_verifier(auto.charger(joueur)["reussite"] and auto.chateau.get("siege") == 4, "écrit et relu")
	DirAccess.remove_absolute(auto.chemin)
	auto.free()
	joueur.free()
	await _ouvrir_l_essai()
	_verifier(not _siege.en_cours() and not _sauvegarde.chateau.has("siege"), "au retour, il est perdu, une seule fois")
	_verifier(_sauvegarde.coffre.compter("pierre") == 7, "mais le coffre personnel garde tout")
	_verifier(_siege._titre.text.contains("Tu as quitté le siège"), "l'écran le dit : « %s »" % _siege._titre.text.replace("\n", ". "))


func _tester_l_avis_du_menu() -> void:
	print("-- Le menu Échap prévient --")
	_presser()
	var menu: Node = current_scene.get_node("MenuPause")
	_verifier(not menu._prevenir(), "sans siège, on part d'un clic")
	_siege.commencer(1)
	menu.ouvrir()
	_verifier(menu._prevenir() and menu._avis.visible, "pendant un siège, le premier clic prévient")
	_verifier(not menu._prevenir(), "le second part")
	menu.fermer()
	_verifier(not menu._avis.visible and menu._prevenir(), "menu refermé : il prévient de nouveau")
	menu.fermer()
	_siege.commande(["stop"])


func _tester_la_trace_du_siege() -> void:
	print("-- La trace --")
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHE_SIEGE))
	var motif := RegEx.create_from_string(fiche["trace"])
	var lignes := _lignes.filter(func(l: String) -> bool: return l.contains("siège : "))
	var sans := lignes.filter(func(l: String) -> bool: return motif.search(l) == null and not l.contains("coincé"))
	for quoi: String in ["commence", "ils arrivent par la porte de gauche", "battue", "gagné", "(coffre)", "(mort)", "(quitter)"]:
		_verifier(lignes.any(func(l: String) -> bool: return l.contains(quoi)), "le journal dit « %s »" % quoi)
	_verifier(sans.is_empty(), "et la fiche les reconnaît (%s)" % [sans.slice(0, 2)])
