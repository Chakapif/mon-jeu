extends "res://scripts/test_fichier_de_partie.gd"
## =============================================================================
## test_traces_essais.gd — Chaque fiche d'essai : son geste laisse la trace qu'elle
## fait chercher
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_traces_essais.gd
## Une fiche sans « trace » doit être dans SANS_TRACE, sinon le test échoue. Une fiche
## nouvelle dont la trace n'a pas encore son geste ici donne un avertissement : chaque
## PR n'a pas à toucher ce test.

const Emergence := preload("res://scripts/emergence.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const PassageLibre := preload("res://scripts/passage_libre.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const FichesEssais := "res://scripts/bdd/data/fiches_essais"
## Rien à faire, seulement à regarder ou à sentir : aucun évènement ne le prouve.
const SANS_TRACE := ["a_d_tournent", "animations_vivantes", "armes_heros", "barre_au_centre", "boutons_cadres", "cascades", "cethiel_resculpte", "chemins_des_iles", "curseur", "deplacements_fins", "dome_magique", "effets_prepares", "elephant_chemin_commun", "ennemis_debout",
	"etoiles_rondes", "foule_legere", "gestes_boss", "gestes_lointains", "heros_realiste", "heros_rodeur", "mana", "obstacles_visibles", "ombres_legeres", "orage_electrique", "particules_hors_de_vue",
	"porte_chateau", "reflets_du_ciel", "signes_realistes", "squelette_perche", "statue_cavalier", "vitesses"]

var _traces := {}      # fiche -> RegEx
var _prouvees := {}
var _recues: Array[String] = []
var _module: Node
var _moi: CharacterBody3D
var _combat: Node
var _vol: Node3D


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_sac = _joueur.inventaire
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	for nom: String in ["log", "combat", "ennemis"]:
		var module: Node = _journal if nom == "log" else load("res://scripts/debug_%s.gd" % nom).new()
		root.add_child(module)
		_debug._modules[nom] = module
	_module = _debug._modules["combat"]
	_debug.ligne_notee.connect(func(ligne: String) -> void: _recues.append(ligne))
	_lire_les_fiches()
	_joueur.reinitialiser()
	await _ouvrir("essai")
	await _preparer()
	_tester_rien_tout_seul()
	await _tester_canon()
	await _tester_tremplins()
	await _tester_tours()
	_tester_fenetres()
	await _tester_marche()
	await _tester_longue_vue()
	await _tester_vagues()
	await _tester_objets()
	await _tester_metiers()
	await _tester_combat()
	await _tester_chute()
	_tester_quetes_et_terminal()
	await _tester_mort_du_joueur()
	await _tester_reglages()
	var sans_geste := _traces.keys().filter(func(id: String) -> bool: return not _prouvees.has(id))
	for id: String in sans_geste:
		print("[AVERTISSEMENT] %s : trace jamais essayée, son geste manque dans ce test" % id)
	print("%d traces sur %d essayées par un geste" % [_traces.size() - sans_geste.size(), _traces.size()])
	var fichiers := [_journal._chemin_fichier, _module.chemin]
	for nom: String in ["ennemis", "combat", "log"]:
		_debug._modules[nom].free()
		_debug._modules.erase(nom)
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _lire_les_fiches() -> void:
	var sans: Array = []
	for fichier in DirAccess.get_files_at(FichesEssais):
		var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FichesEssais.path_join(fichier)))
		if fiche.has("trace"):
			_traces[fiche["id"]] = RegEx.create_from_string(fiche["trace"])
			if not _traces[fiche["id"]].is_valid():
				_verifier(false, "%s : trace illisible, %s" % [fiche["id"], fiche["trace"]])
		else:
			sans.append(fiche["id"])
	sans.sort()
	_verifier(sans == SANS_TRACE, "les fiches sans trace sont connues : %s" % [sans])


func _preparer() -> void:
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste, après une mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	current_scene.get_node("Essais/EvenementManche").process_mode = Node.PROCESS_MODE_DISABLED
	_moi = current_scene.get_node("Player")
	_combat = _moi.get_node("CombatJoueur")
	_vol = _moi.get_node("VolPlane")
	_combat.sans_recharge = true
	_joueur.personnage.invulnerable = true
	await _images(30)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre_que(condition: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return false


func _lignes(debut: String) -> Array:
	_module._ecrire()
	return _recues.filter(func(ligne: String) -> bool: return ligne.begins_with(debut))


# Ce qui s'est écrit depuis _recues.clear() contient la trace de ces fiches.
func _prouver(ids: Array) -> void:
	_module._ecrire()
	for id: String in ids:
		var rang := _recues.find_custom(func(ligne: String) -> bool: return _traces[id].search(ligne) != null)
		_verifier(rang >= 0, "%s : %s" % [id, _recues[rang] if rang >= 0 else "rien dans %s" % [_recues]])
		_prouvees[id] = true


# La liste à l'écran se coche avec ces lignes : ouvrir la carte n'est pas essayer.
func _tester_rien_tout_seul() -> void:
	print("\n-- Sans rien faire --")
	var lignes: Array = _recues.duplicate()
	for pnj: Dictionary in Catalogue.lister_pnjs():
		lignes.append("[ennemi] apparu : %s#1, vie 10, arme aucune, en Forêt (1, 2, 3), poste" % pnj["id"])
		lignes.append("[ennemi] coincé : %s#1 en Forêt (1, 2, 3)" % pnj["id"])
	for id: String in _traces:
		var seules: Array = lignes.filter(func(ligne: String) -> bool: return _traces[id].search(ligne) != null)
		if not seules.is_empty():
			_verifier(false, "%s se coche tout seul : %s" % [id, seules[0]])
	_verifier(lignes.size() > 20, "aucune fiche ne se coche à l'ouverture (%d lignes)" % lignes.size())


func _tester_canon() -> void:
	print("\n-- Canon --")
	var canon: Node3D = current_scene.get_node("Essais/Canon")
	canon._joueur = _moi
	_poser(canon._place_libre())
	await _images(5)
	_recues.clear()
	canon.entrer()
	await _images(3)
	canon.sortir()
	_verifier(_lignes("[canon] entré en ").size() == 1 and _lignes("[canon] ")[-1] == "[canon] sorti sans tirer, par le joueur",
		"entré, ressorti : %s" % [_lignes("[canon]")])
	await _images(5)
	canon.entrer()
	for i in 8:
		canon.lacet = i * PI / 4.0
		canon.angle = 45.0
		canon._orienter()
		await _images(3)
		if canon.permis:
			break
	_recues.clear()
	canon.permis = false
	canon.tirer()
	_verifier(_lignes("[canon] tir refusé, cap ").size() == 1, "refusé : %s" % [_lignes("[canon]")])
	canon.permis = true
	canon.tirer()
	_verifier(_lignes("[canon] tiré, cap ").size() == 1 and ", angle 45°, force %d m/s, arrivée prévue à " % roundi(
		float(canon.reglages["puissance"])) in _lignes("[canon] tiré")[0], "tiré : %s" % [_lignes("[canon] tiré")])
	await _attendre_que(func() -> bool: return not _lignes("[vol] posé en ").is_empty(), 60.0)
	var vol := _lignes("[vol] ").filter(func(l: String) -> bool: return not "touches rappelées" in l)
	_verifier(vol.size() == 5 and _lignes("[vol] posé")[0].ends_with(" : canon"),
		"un vol, cinq lignes : %s" % [vol])
	_prouver(["canon"])


# Chacun dit lequel il est, et jusqu'où il a porté le joueur.
func _tester_tremplins() -> void:
	print("\n-- Tremplins --")
	for tremplin: Area3D in get_nodes_in_group("tremplin") + [current_scene.find_child("DonjonOuvert", true, false).get_node("Haut/Tremplin")]:
		_verifier(tremplin.nom != "", "%s a un nom : %s" % [tremplin.get_path(), tremplin.nom])
	await _sauter(current_scene.get_node("Essais/Tremplin"), 36.0)
	_prouver(["vol_plane", "vent"])
	await _sauter(current_scene.find_child("DonjonOuvert", true, false).get_node("Haut/Tremplin"),
		Catalogue.reglage("tremplin_donjon_hauteur_m"))
	# Elles attendent sous l'eau que le combat du dragon les fasse monter.
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	for noeud: Node in current_scene.find_children("*", "Node", true, false):
		if noeud.get_script() == Emergence and noeud._cible() == iles:
			noeud.poser()
	_verifier(iles.can_process() and iles.visible, "les îles sont en place")
	if iles.has_node("Gardiens"):
		iles.get_node("Gardiens").free()
	await _images(5)
	var tremplin: Area3D = iles.find_children("*", "Area3D", true, false).filter(
		func(zone: Node) -> bool: return zone.is_in_group("tremplin"))[0]
	tremplin.eteint = true
	_recues.clear()
	tremplin._sur_entree(_moi)
	_verifier(_lignes("[tremplin] éteint, il ne lance pas : îles volantes").size() == 1 and not _vol.actif(),
		"éteint : %s" % [_recues])
	_prouver(["iles_volantes"])
	tremplin.eteint = false
	await _sauter(tremplin, float(_vol._communs["hauteur_saut"]))
	_prouver(["iles_volantes"])

	# Piquer : avancer, le regard vers le bas.
	_recues.clear()
	_poser(current_scene.get_node("SpawnPoint").global_position + Vector3.UP * 60.0)
	_vol.decoller({}, false, "essai")
	_vol._derniere_position = _moi.global_position
	_vol._planer()
	var regard: Node3D = _moi.camera_rig.pitch_pivot
	var avant := regard.rotation.x
	regard.rotation.x = deg_to_rad(-60.0)
	Input.action_press("avancer")
	await _images(90)
	Input.action_release("avancer")
	regard.rotation.x = avant
	_vol.arreter("fin du test")
	_prouver(["pique"])
	await _images(120)


func _sauter(tremplin: Area3D, hauteur: float) -> void:
	_recues.clear()
	_poser(tremplin.global_position + Vector3.UP * 0.1)
	Input.action_press("avancer")  # sinon il retombe dans l'anneau
	_verifier(await _attendre_que(func() -> bool: return _vol.etat == _vol.Etat.PLANE, 10.0), "%s : il lance" % tremplin.nom)
	var sommet := _lignes("[vol] monté à ")
	_verifier(sommet.size() == 1 and sommet[0].ends_with(" : tremplin, " + tremplin.nom)
		and absf(sommet[0].get_slice(" à ", 1).to_float() - hauteur) < 1.5, "à %.0f m : %s" % [hauteur, sommet])
	await _fermer_la_voile()
	Input.action_release("avancer")
	_verifier(_lignes("[vol] fin du vol en ").size() == 1 and " : voile fermée par le joueur, " in _lignes("[vol] fin")[0],
		"voile fermée : %s" % [_lignes("[vol] fin")])
	_verifier(await _attendre_que(func() -> bool: return _lignes("[vol] posé en ").size() == 1, 20.0),
		"où il se pose : %s" % [_lignes("[vol] posé")])


# Deux appuis brefs avec « vol_combat_vif », un seul sans.
func _fermer_la_voile() -> void:
	if _vol._vif != null:
		_vol._vif._appuis = 0
		_vol._vif._calme = 1.0  # il n'y a pas touché depuis un moment
	for i in 2 if _vol._vif != null else 1:
		Input.action_press("sauter")
		await _images(2)
		Input.action_release("sauter")
		await _images(4)
	for i in 30:
		if not _vol.actif():
			break
		await _images(1)


# Les pieds au sol dans la salle, puis en haut, puis dehors.
func _tester_tours() -> void:
	print("\n-- Donjon et tour de guet --")
	var chateau: Node3D = current_scene.get_node("Chateau")
	var escalier: Node3D = chateau.get_node("Tour_Guet/TourOuverte/Salle/Escalier")
	var axe := escalier.position
	for cas: Array in [["donjon", chateau.get_node("Donjon"), Vector3(0, 1.1, 4.6), Vector3(-1.0, 13.4, 4.85)],
			["tour de guet", chateau.get_node("Tour_Guet"), axe + Vector3(-2.0, 0.1, 0.0),
				axe + Vector3(-1.73, escalier.hauteur + 0.1, 1.0)]]:
		_recues.clear()
		for ou: Vector3 in [cas[2], cas[3]]:
			_poser(cas[1].global_transform * ou)
			await _images(40)
		_poser(current_scene.get_node("SpawnPoint").global_position)
		await _images(60)
		var lignes := _lignes("[tour] ")
		_verifier(lignes.size() == 3 and lignes[0] == "[tour] entré : " + cas[0]
			and lignes[1].begins_with("[tour] arrivé en haut : %s, " % cas[0]) and lignes[1].ends_with(" s après l'entrée")
			and lignes[2] == "[tour] sorti : " + cas[0], "%s : %s" % [cas[0], lignes])
		_prouver(["donjon_ouvert" if cas[0] == "donjon" else "tour_ouverte"])
	_recues.clear()
	var entre := _faire_venir("squelette_bretteur", "")
	entre.global_position = chateau.get_node("Donjon").global_transform * Vector3(0, 1.1, 0)
	await _images(40)
	_prouver(["ennemis_dans_les_tours"])
	entre.free()


func _tester_fenetres() -> void:
	print("\n-- Fenêtres --")
	var hud: Node = current_scene.get_node("Hud")
	var dialogue: Node = current_scene.get_node("Dialogue")
	for nom: String in ["profil", "sac", "journal"]:
		_recues.clear()
		hud._basculer_panneau(hud.get("panneau_" + nom))
		_verifier(_lignes("[fenetre]") == ["[fenetre] ouverte : " + nom], "%s : %s" % [nom, _lignes("[fenetre]")])
	_recues.clear()
	hud._basculer_panneau(hud.panneau_journal)
	_verifier(_lignes("[fenetre]").is_empty(), "refermé par le joueur : rien")
	current_scene.get_node("Carte").basculer()
	_verifier(_lignes("[fenetre]") == ["[fenetre] ouverte : carte"], "carte : %s" % [_lignes("[fenetre]")])
	current_scene.get_node("Carte").basculer()
	for pnj: Node3D in get_nodes_in_group("pnj_amicaux"):
		var fiche := Catalogue.obtenir_pnj(pnj.id_pnj)
		var genre := "marchand" if fiche.get("marchand", false) else "conversation"
		if fiche["enchanteur"]:
			genre = "enchantements"
		if fiche["montreur"]:
			genre = "montreur"
		var ouverte: String = "talents" if fiche["maitre_d_armes"] else "%s, %s" % [genre, fiche["nom"]]
		if fiche["chauffeur"]:
			ouverte = "le train"
		hud._basculer_panneau(hud.panneau_profil)
		_recues.clear()
		dialogue._ouvrir(pnj)
		var attendues := ["[fenetre] ouverte : " + ouverte, "[fenetre] fermée par une autre : profil"]
		_verifier(_lignes("[fenetre]").size() == 2 and attendues.all(func(l: String) -> bool: return l in _recues),
			"%s par-dessus le profil : %s" % [fiche["nom"], _lignes("[fenetre]")])
		_prouver(["une_seule_fenetre"] + (["marchand_16", "boutique_a_onglets"] if genre == "marchand" else [])
			+ (["maitre_d_armes"] if fiche["maitre_d_armes"] else []))
		dialogue.fermer()
		current_scene.get_node("Boutique").fermer()
	_recues.clear()
	var arme: String = _joueur.personnage.equipement.obtenir("arme")
	_joueur.personnage.equipement.equiper_objet("arme", "epee:commun:3")
	_sac.ajouter("epee:commun:2")
	_sac.gagner_pieces(1000000)
	var refus: String = Enchantements.enchanter(_joueur, "arme", "givre", "epee:commun:2")
	_verifier(refus == "", "une épée enchantée %s" % refus)
	_prouver(["enchantements"])
	_joueur.personnage.equipement.equiper_objet("arme", arme)
	_recues.clear()
	var coffre: Node = current_scene.get_node("Essais/CoffrePersonnel").fenetre
	coffre.ouvrir()
	coffre.fermer()
	_verifier(_lignes("[fenetre]") == ["[fenetre] ouverte : coffre personnel"], "coffre : %s" % [_lignes("[fenetre]")])


# Un vrai clic droit sur Isaure : il prouve les trois marchands, pas les textes.
func _tester_marche() -> void:
	print("\n-- Marché --")
	var isaure := _pnj("pnj_marchande_armes")
	_poser(isaure.global_position + Vector3(0.0, 0.05, 2.6))
	await _images(10)
	var camera := root.get_camera_3d()
	var ancien := camera.global_transform
	var visage := isaure.global_position + Vector3.UP * 1.6
	camera.look_at_from_position(visage + Vector3(0.0, 0.4, 2.2), visage)
	_recues.clear()
	for appuye: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = camera.unproject_position(visage)
		current_scene.get_node("Dialogue")._unhandled_input(clic)
	camera.global_transform = ancien
	_prouver(["trois_marchands"])
	_verifier(_recues.all(func(l: String) -> bool: return _traces["textes_clic_droit"].search(l) == null),
		"un marchand ne coche pas « textes_clic_droit »")
	current_scene.get_node("Boutique").fermer()


func _tester_longue_vue() -> void:
	print("\n-- Longue-vue --")
	_poser(current_scene.get_node("SpawnPoint").global_position)
	await _images(60)
	_sac.ajouter("longue_vue")
	_joueur.equiper("arme", "longue_vue")
	_joueur.tenir_la_longue_vue(true)
	await _images(3)
	_recues.clear()
	var vue: CanvasLayer = current_scene.get_node("LongueVue")
	vue.ouvrir()
	var terminal := get_first_node_in_group("terminal")
	terminal.remove_from_group("terminal")  # sinon la saisie s'ouvre
	vue._capturer()
	terminal.add_to_group("terminal")
	vue.fermer()
	var vol: Node = _moi.get_node("VolMJ")
	vol.allumer()
	await _images(5)
	vol.eteindre()
	await _attendre_que(func() -> bool: return not vol.actif(), 20.0)
	var lignes := _lignes("[longue_vue] ")
	_verifier(lignes.size() == 5 and lignes[1].begins_with("[longue_vue] remarque impossible sur ")
		and lignes[2] == "[longue_vue] visée fermée : le jeu reprend"
		and lignes[3].begins_with("[longue_vue] envol en ") and lignes[4].begins_with("[longue_vue] posé en "),
		"visée, remarque, retour au jeu, envol, posé : %s" % [lignes])
	_prouver(["longue_vue"])
	_joueur.desequiper("longue_vue")


# Les lignes de la vague [param numero], sans celle qui dit de quoi une vague solide est
# faite : celle-là est vérifiée ici, une seule, et le compte y est.
func _lignes_de_la_vague(numero: int, nombre: int) -> Array:
	var naissance := RegEx.create_from_string("^\\[vagues\\] vague \\d+ : \\w+ naît en ")
	var lignes := _lignes("[vagues] ").filter(func(ligne: String) -> bool: return naissance.search(ligne) == null)
	if not Catalogue.systeme_actif("vagues_solides"):
		return lignes
	var debut := "[vagues] vague %d solide : " % numero
	var solides := lignes.filter(func(ligne: String) -> bool: return ligne.begins_with(debut))
	var total := 0
	var connus := true
	for ligne: String in solides:
		for sorte: String in ligne.trim_prefix(debut).split(", "):
			total += int(sorte.get_slice(" ", 0))
			connus = connus and not Catalogue.obtenir_pnj(sorte.get_slice(" ", 1)).is_empty()
	_verifier(solides.size() == 1 and total == nombre and connus, "vague solide, ses %d ennemis nommés : %s" % [nombre, solides])
	return lignes.filter(func(ligne: String) -> bool: return not ligne.begins_with(debut))


# Abandonnée au milieu, puis gagnée.
func _tester_vagues() -> void:
	print("\n-- Vagues --")
	var vagues: Node = current_scene.get_node("Vagues")
	_recues.clear()
	vagues.commande(PackedStringArray(["2"]))
	_verifier(await _attendre_que(func() -> bool: return vagues.ennemis_vivants().size() >= 2, 30.0), "des squelettes arrivent")
	var nombre: int = vagues._nombre
	await _images(60)
	vagues.commande(PackedStringArray(["stop"]))
	var lignes := _lignes_de_la_vague(2, nombre)
	_verifier(lignes.size() == 3 and lignes[0] == "[vagues] vague 2 lancée : %d ennemis" % nombre
		and RegEx.create_from_string("^\\[vagues\\] vague 2 : \\+\\d+ % d'expérience et de butin$").search(lignes[1]) != null
		and RegEx.create_from_string("^\\[vagues\\] vague 2 abandonnée après \\d+ s : reste %d ennemis sur %d$" % [
			nombre, nombre]).search(lignes[2]) != null, "lancée, ce qu'elle rapporte en plus, puis abandonnée : %s" % [lignes])
	_prouver(["vagues", "recompenses_des_vagues"] + (["vagues_solides"] if Catalogue.systeme_actif("vagues_solides") else []))
	_recues.clear()
	vagues.lancer(1)
	await _attendre_que(func() -> bool:
		for ennemi: Node in vagues.ennemis_vivants():
			ennemi.subir_degats(1000000)
		return not _lignes("[vagues] vague 1 finie").is_empty(), 60.0)
	vagues.arreter()
	lignes = _lignes_de_la_vague(1, vagues._nombre)
	_verifier(lignes.size() == 2 and RegEx.create_from_string("^\\[vagues\\] vague 1 finie en \\d+ s : \\d+ ennemis$").search(
		lignes[1]) != null, "gagnée, puis arrêtée avant la suivante : %s" % [lignes])


func _tester_objets() -> void:
	print("\n-- Objets --")
	var fouille: Node = current_scene.get_node("ButinJoueur")
	_poser(current_scene.get_node("SpawnPoint").global_position)
	await _images(30)
	_vider()
	_recues.clear()
	var corps := _faire_venir("squelette_bretteur", "")
	corps.subir_degats(1000000)
	corps.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	corps.autres_butins = []  # ni son argent, ni ses os : une fouille prend tout
	fouille.fouiller(corps)
	# Le hasard et « plus utile » peuvent changer l'objet : on équipe celui qu'il a reçu.
	var ramasse := _lignes("[butin] ramassé : ")
	_verifier(ramasse.size() == 1, "un corps, un objet : %s" % [ramasse])
	fouille.utiliser(ramasse[0].trim_prefix("[butin] ramassé : ").get_slice(" ", 0).get_slice("#", 0))  # sans son numéro
	_prouver(["butin_a_niveau", "caracteristiques", "equipement_16", "eclats_os", "vie_en_secondes"])
	_recues.clear()
	for sorte in ["", "tour"]:
		var coffre: Node3D = load("res://scripts/coffre.gd").new()
		coffre.sorte = sorte
		current_scene.add_child(coffre)
		coffre.global_position = _moi.global_position
		coffre.butin = {"id": "hache", "rarete": "rare", "quantite": 1}
		fouille.fouiller(coffre)
		coffre.free()
	_prouver(["coffres_des_tours"])
	_sac.ajouter("potion_vie", 3)
	var hud: Node = current_scene.get_node("Hud")
	hud.grille_objets.poser(hud.grille_objets.prise(_rang(_sac, "potion_vie"), "potion_vie"), 9)
	hud._barre_objets._poser("potion_vie", 0)
	await _images(3)  # la case se remplit à l'image suivante
	_joueur.personnage.definir_pv(1)
	hud._barre_objets.utiliser(0)
	current_scene.get_node("Bucheron")._donner(1)
	_prouver(["coffres", "ranger_sac", "barre_objets", "potions", "bois"])
	for id: String in ["potion_vitesse", "potion_force"]:
		_sac.ajouter(id)
		current_scene.get_node("ButinJoueur").utiliser(id)
	_prouver(["potions_en_plus", "une_potion_a_la_fois"])
	_joueur.personnage.effets.vider()
	_recues.clear()
	var personnel: Node = current_scene.get_node("Essais/CoffrePersonnel").fenetre
	personnel.ouvrir()
	personnel._envoyer(_rang(_sac, "buche"), _sac, root.get_node("Sauvegarde").coffre)
	personnel.fermer()
	var dore: Node3D = current_scene.get_node("Essais/CoffrePersonnel")
	_poser(dore.global_position + dore.global_basis.z * 2.5)
	await _images(10)
	var camera := root.get_camera_3d()
	var ancien := camera.global_transform
	camera.look_at_from_position(dore.global_position + dore.global_basis.z * 4.0 + Vector3.UP * 2.0, dore.global_position + Vector3.UP * 0.4)
	fouille._ouvrir_sous(camera.unproject_position(dore.global_position + Vector3.UP * 0.4))
	camera.global_transform = ancien
	_verifier(_lignes("[clic_droit] ").size() == 1, "clic droit sur le coffre doré : %s" % [_lignes("[clic_droit]")])
	personnel.fermer()
	_poser(current_scene.get_node("SpawnPoint").global_position)
	await _images(30)
	var boutique: Node = current_scene.get_node("Boutique")
	boutique.ouvrir(_pnj("pnj_marchand"))
	_sac.ajouter("casque")
	boutique._vendre("casque")
	boutique._reprendre("casque", 0)
	boutique._vendre_tout()
	boutique.fermer()
	var sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	await _attendre_que(func() -> bool: return sol.jeter(_rang(_sac, "potion_vie"), "potion_vie"), 5.0)
	_prouver(["coffre_personnel", "textes_clic_droit", "rachat_marchand", "tout_vendre", "objets_au_sol"])


# Un gros rocher miné avec une pioche en cuivre, puis un sol de maison.
func _tester_metiers() -> void:
	print("\n-- Pioche et maison --")
	_vider()
	_sac.ajouter("pioche:cuivre")
	var mineur: Node = current_scene.get_node("Mineur")
	var rocher: StaticBody3D = current_scene.get_node("Essais/Rochers").get_child(0)
	_poser(rocher.global_position + Vector3(Arbres.rayon_tronc(rocher) + 1.0, 0.3, 0.0))
	await _images(60)
	_recues.clear()
	_verifier(mineur.couper(rocher), "il mine %s" % rocher.name)
	await _attendre_que(func() -> bool: return not mineur.coupe_en_cours(), 30.0)
	_prouver(["pierre", "outils_qualite"])
	var equarrisseur: Node = current_scene.get_node("Equarrisseur")
	var corps := _faire_venir("dragonnet", "")  # seule une bête se dépèce
	corps.global_position = _moi.global_position + Vector3(0.0, 0.0, 1.5)
	await _images(2)
	CoupDonne.porter(corps, 10000000)
	corps.butin = {}
	_recues.clear()
	_verifier(equarrisseur.depecer(corps), "il dépèce %s" % corps.name)
	await _attendre_que(func() -> bool: return not equarrisseur.au_travail(), 15.0)
	if equarrisseur._choix != null:
		equarrisseur._garder(equarrisseur._options[0])
	_prouver(["metiers"])
	var chantier: Node = current_scene.get_node("Construction")
	var ou := _case_a_batir(chantier)
	_poser(Plan.centre(ou) + Vector3(Plan.CASE * 1.5, chantier._mesurer(ou)["y"] + 0.3, 0.0))
	await _images(30)
	_sac.ajouter("buche", 2)
	_recues.clear()
	var raison: String = chantier.refus("sol", ou)
	_verifier(chantier.poser("sol", ou), "un sol posé en %s %s" % [ou, raison])
	_prouver(["construction"])
	chantier.reprendre(ou)
	_poser(current_scene.get_node("SpawnPoint").global_position)
	await _images(30)


func _case_a_batir(chantier: Node) -> Vector3i:
	for x in range(3, 40):
		for z in range(-x, x + 1):
			var ou := Plan.sol(Vector2i(x, z))
			if chantier._refus_du_lieu(ou) == "" and chantier._mesurer(ou)["refus"] == "" \
					and chantier._refus_des_presents("sol", ou) == "":
				return ou
	return Vector3i.ZERO


func _tester_chute() -> void:
	print("\n-- Chute --")
	_joueur.personnage.invulnerable = false
	_joueur.personnage.restaurer_tout()
	_poser(current_scene.get_node("SpawnPoint").global_position + Vector3.UP * 12.0)
	_recues.clear()
	await _attendre_que(func() -> bool: return not _lignes("[chute] ").is_empty(), 10.0)
	_prouver(["degats_de_chute"])
	# Puis à travers le sol.
	_joueur.personnage.restaurer_tout()
	_recues.clear()
	_poser(current_scene.get_node("SpawnPoint").global_position * Vector3(1.0, 0.0, 1.0)
		+ Vector3.UP * (Catalogue.reglage("hors_carte_y") - 1.0))
	await _attendre_que(func() -> bool: return not _lignes("[chute] hors").is_empty(), 5.0)
	_prouver(["hors_carte"])
	await _images(30)


func _tester_combat() -> void:
	print("\n-- Combat --")
	var ciblage: Node = _moi.get_node("Ciblage")
	var cible := _faire_venir("squelette_hache", "")
	cible.global_position = _moi.global_position + Vector3(0.0, 0.0, 2.0)
	var voisin := _faire_venir("squelette_hache", "")
	voisin.global_position = cible.global_position + Vector3(2.0, 0.0, 0.0)
	await _images(3)
	_recues.clear()
	cible._joueur = _moi
	cible.subir_degats(1)
	_prouver(["entraide"])
	_recues.clear()
	ciblage._sur_clic_gauche(cible, Vector2.ZERO)
	_prouver(["clic_gauche"])
	_recues.clear()
	ciblage.changer_de_cible()
	_prouver(["ciblage_tab"])
	ciblage.choisir(cible)
	for cas: Array in [["", "coup_rapide", ["impact", "portee_sorts"]], ["arc", "coup_rapide", ["armes_a_distance"]]]:
		if cas[0] == "":
			_joueur.desequiper("arme")
		else:
			_sac.ajouter(cas[0])
			_joueur.equiper("arme", cas[0])
		_moi.cap = 0.0
		cible.personnage.restaurer_tout()
		_joueur.personnage.restaurer_tout()
		await _attendre_que(func() -> bool: return not _combat.en_action(), 3.0)
		_recues.clear()
		_verifier(_combat.lancer(cas[1]), "%s part, arme « %s »" % [cas[1], cas[0]])
		await _attendre_que(func() -> bool: return not _lignes("[combat] sort ").is_empty(), 3.0)
		_prouver(cas[2])
	_joueur.desequiper("arme")
	_recues.clear()
	cible.personnage.restaurer_tout()
	_combat._en_cours = Catalogue.obtenir_capacite("coup_rapide").merged({"attaque_1_zone": 5.0})
	_combat._frapper(cible)
	_combat._en_cours = {}
	PassageLibre.traverse(cible, cible, false)
	_prouver(["attaque_1_zone", "traverser_personnages"])
	var automatique: Node = _moi.find_children("*", "Node", true, false).filter(
		func(n: Node) -> bool: return n.get_script() == load("res://scripts/coup_automatique.gd"))[0]
	_recues.clear()
	cible.personnage.restaurer_tout()
	automatique._cible = cible
	automatique._porter()
	_prouver(["auto_attaque"])
	for cas: Array in [["hache", "rythme_des_armes"], ["lance", "armes_a_deux_mains"]]:
		_recues.clear()
		_joueur.personnage.equipement.equiper_objet("arme", cas[0])
		automatique._cible = cible
		automatique._porter()
		_prouver([cas[1]])
	_joueur.personnage.equipement.equiper_objet("arme", "epee")
	_recues.clear()
	automatique._cible = cible
	automatique._porter()
	await _attendre_que(func() -> bool: return not _lignes("[chiffres] ").is_empty(), 15.0)
	_prouver(["chiffres_degats"])
	cible.free()
	voisin.free()

	var boss: Node3D = get_first_node_in_group("boss")
	var dragon: Node3D = get_first_node_in_group("dragon_combat").cible
	var gardien := _faire_venir("gardien_ogre", "")
	var mannequin: Node3D = get_nodes_in_group("ennemis").filter(
		func(e: Node) -> bool: return e.get("id_pnj") == "mannequin")[0]
	await _images(3)
	for cas: Array in [[boss, ["boss_dragon", "vie_selon_niveau"]], [gardien, ["gardiens_iles"]], [mannequin, ["coin_essai"]],
			[dragon, ["cible_libre", "dragon_toujours_ciblable", "dragon_volant"]]]:
		_recues.clear()
		_combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
		_combat._frapper(cas[0])
		_combat._en_cours = {}
		_prouver(cas[1])
	gardien.free()
	_recues.clear()
	var salve: Node = boss._salve
	var ancre := Node3D.new()
	salve.add_child(ancre)
	salve._ancres = [ancre]
	salve._meteores = [null]
	salve.zones.assign([_moi.global_position + Vector3(200.0, 0.0, 0.0)])
	salve._exploser(0)
	_prouver(["meteores_boss"])

	# Un vrai tir d'arbalétrier, puis un coup paré.
	_joueur.personnage.invulnerable = false
	_joueur.personnage.restaurer_tout()
	var tireur := _faire_venir("squelette_arbaletrier", "")
	tireur.global_position = _moi.global_position + Vector3(0.0, 0.0, 7.0)
	tireur.poste = tireur.global_position
	tireur.process_mode = Node.PROCESS_MODE_INHERIT
	_recues.clear()
	await _attendre_que(func() -> bool: return _lignes("[DEGATS] ").any(
		func(l: String) -> bool: return " -> joueur : tir " in l), 20.0)
	_prouver(["tireurs"])
	tireur.process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre_que(func() -> bool: return not _lignes("[degats_recus] ").is_empty(), 10.0)
	_prouver(["degats_recus"])
	_joueur.personnage.restaurer_tout()
	await _attendre_que(func() -> bool: return not _combat.en_action(), 3.0)
	_recues.clear()
	_verifier(_combat._lever_le_bouclier(Catalogue.obtenir_capacite("blocage")), "bouclier levé")
	_debug.annoncer_attaque(tireur, "coup")
	_combat.recevoir_degats(5)
	_prouver(["bouclier"])
	tireur.free()

	# Un squelette à la hache lève son arme, l'abat, puis il est repoussé.
	_joueur.personnage.restaurer_tout()
	var brute := _faire_venir("squelette_hache", "")
	brute.global_position = _moi.global_position + Vector3(0.0, 0.0, 1.8)
	brute.poste = brute.global_position
	brute.process_mode = Node.PROCESS_MODE_INHERIT
	_recues.clear()
	await _attendre_que(func() -> bool: return _recues.any(
		func(l: String) -> bool: return _traces["gros_coup"].search(l) != null), 20.0)
	_prouver(["gros_coup"])
	brute.process_mode = Node.PROCESS_MODE_DISABLED
	brute.personnage.restaurer_tout()
	_recues.clear()
	_combat._en_cours = Catalogue.obtenir_capacite("coup_puissant")
	_combat._frapper(brute)
	_combat._en_cours = {}
	_prouver(["controles"])
	brute.free()


func _tester_quetes_et_terminal() -> void:
	print("\n-- Quêtes, sorts rangés, terminal --")
	_recues.clear()
	_joueur.personnage.gagner_niveaux(1)
	var hud: Node = current_scene.get_node("Hud")
	hud._sur_sort_pose(_joueur.personnage.sorts.obtenir_barre()[0], hud.emplacements_sorts[2])
	var dialogue: Node = current_scene.get_node("Dialogue")
	_joueur.quetes.donneurs_muets.clear()  # l'histoire fait taire les anciennes quêtes de Maëlle : on en prend une quand même
	dialogue._ouvrir(_pnj("pnj_villageoise"))
	var id: String = dialogue._quete
	dialogue.bouton_accepter.pressed.emit()
	var objectif: Dictionary = Catalogue.obtenir_quete(id)["objectif"]
	for i in int(objectif["quantite"]):
		_joueur.quetes.noter_mort(objectif["cible"])
	var au_choix: Array = _joueur.quetes.objets_au_choix(id)
	dialogue._rendre("" if au_choix.is_empty() else au_choix[0])
	dialogue.fermer()
	_verifier(is_instance_valid(_debug._terminal), "le terminal est là")
	_debug._terminal.envoyer("/degats_tableau")
	_prouver(["mille_pv", "deplacer_sorts", "suivi_quetes", "recompense_maelle", "regle_degats", "terminal"])


func _tester_mort_du_joueur() -> void:
	print("\n-- Mort --")
	_joueur.personnage.invulnerable = false
	_recues.clear()
	_joueur.personnage.definir_pv(0)
	await _attendre_que(func() -> bool: return _lignes("[combat] retour après la mort").size() == 1, 30.0)
	_prouver(["mort_animee", "tout_perdu"])


# En dernier : chaque changement recharge la carte. Le boss final n'est là qu'allumé.
func _tester_reglages() -> void:
	print("\n-- Réglages F1 --")
	for id: String in ["ciel_spatial", "lumiere_spatiale", "matieres_sobres"]:
		_recues.clear()
		current_scene.get_node("Essais/PanneauF1").regler_systeme(id, false)
		_verifier(_lignes("[reglage] Système « %s » éteint" % id).size() == 1, "éteint : %s" % [_lignes("[reglage]")])
		_prouver([id])
		var ancienne := current_scene
		await process_frame
		await _attendre_que(_autre_carte.bind(ancienne), 60.0)
		await _images(10)
	var sans_boss := current_scene
	current_scene.get_node("Essais/PanneauF1").regler_systeme("boss_final", true)
	await process_frame
	await _attendre_que(_autre_carte.bind(sans_boss), 60.0)
	await _images(30)
	_recues.clear()
	for combat: Node in current_scene.get_children().filter(func(n: Node) -> bool: return n.has_method("aller_a_la_phase")):
		combat.aller_a_la_phase(1)
	await _images(60)
	_prouver(["boss_final"])


func _autre_carte(ancienne) -> bool:
	return current_scene != null and not is_same(current_scene, ancienne) and current_scene.is_node_ready()


func _poser(ou: Vector3) -> void:
	if _vol.actif():
		_vol.arreter()
	_moi.global_position = ou
	_moi.velocity = Vector3.ZERO
	_moi.reset_physics_interpolation()
