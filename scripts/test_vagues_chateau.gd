extends SceneTree
## =============================================================================
## test_vagues_chateau.gd — Les vagues de Luthien, jouées dans Jeanzantest
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vagues_chateau.gd
## Le vrai dialogue, la vraie quête, la vraie récompense. Les ennemis tombent par
## subir_degats(), comme sous une arme.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const LOIN := Vector3(0.0, 1.0, 200.0)
const TOTAUX := [36, 43, 52]

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _luthien: Node3D
var _dialogue: Node
var _choix: Node
var _increvable := true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		if _increvable and _joueur.personnage.est_vivant():
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		if _choix != null and _choix.est_ouvert():  # une carte de niveau : le jeu est en pause
			_choix._ouvert_depuis = 10.0
			_choix.choisir(0)
		await physics_frame


func _poser(ou: Vector3) -> void:
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _ouvrir_la_carte(carte := "jeanzantest") -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _suivre_la_carte(carte)


# Celle qui s'ouvre, ou que la mort vient de recharger.
func _suivre_la_carte(carte := "jeanzantest") -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_luthien = current_scene.get_node("Pnjs/Maelle")
	_dialogue = current_scene.get_node("Dialogue")
	_choix = current_scene.get_node_or_null("EcranChoix")
	for i in 1200:
		await physics_frame
		if carte != "jeanzantest" or _vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	await _secondes(0.5)


func _lancer() -> void:
	await _ouvrir_la_carte()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _luthien_dans_la_cour()
	await _sa_premiere_phrase()
	await _la_vue_de_cote()
	for numero in [1, 2, 3]:
		await _une_vague(numero)
	await _les_paquets()
	await _un_coup_sans_limite()
	await _le_butin()
	await _le_chateau()
	await _luthien_atteinte()
	await _commandes()
	await _mourir_dans_la_foule()
	await _le_chateau_tombe()
	await _gagner()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _parler() -> void:
	_poser(_luthien.global_position + Vector3(-2.0, 0.5, 0.0))
	await _secondes(0.2)
	_dialogue._ouvrir(_luthien)
	await process_frame


# Rend la quête, puis prend la récompense [param numero] : 0 l'or, 2 le bisou.
func _rendre(numero: int) -> void:
	_dialogue.bouton_rendre.pressed.emit()
	await process_frame
	await process_frame


func _choisir(numero: int) -> void:
	for i in 70:
		await process_frame
	_choix.choisir(numero)
	await process_frame


func _tuer(ennemi: Node) -> void:
	if ennemi.est_vivant():
		ennemi.coup_subi = Callable()
		ennemi.subir_degats(ennemi.personnage.obtenir_pv())


func _vider_la_vague(limite := 90.0) -> int:
	var tues := 0
	var secondes := 0.0
	while _vagues.en_cours() and secondes < limite:
		for ennemi in _vagues.ennemis_vivants():
			_tuer(ennemi)
			tues += 1
		await _secondes(0.25)
		secondes += 0.25
	return tues


func _suivi() -> String:
	return str(current_scene.get_node("SuiviQuetes").panneau.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


func _luthien_dans_la_cour() -> void:
	print("\n-- Luthien --")
	_verifier(_vagues.get_script().resource_path.ends_with("vagues_chateau.gd"), "les vagues du château, à la place des autres")
	_verifier(Vector2(_luthien.global_position.x - 92.0, _luthien.global_position.z + 4.0).length() < 1.0, "elle est dans la cour %s" % _luthien.global_position.round())
	_verifier(_luthien.donnees["nom"] == "Luthien" and "luthien" in _luthien.chemin_modele, "c'est Luthien, avec son allure")
	_joueur.assaut.reveil = Assaut.FAIT  # le choix de l'équipement est dans test_reveil.gd
	current_scene.get_node("Reveil").reposer()
	_verifier("Va voir Luthien, dans la cour du château" in _suivi(), "le suivi dit d'aller la voir")


func _sa_premiere_phrase() -> void:
	print("\n-- Sa première phrase --")
	await _parler()
	_verifier(_dialogue.est_ouvert() and _dialogue.nom.text == "Luthien" and "rente-six" in _dialogue.texte.text and "de partout" in _dialogue.texte.text
		and _dialogue.bouton_accepter.text == "Qu'ils viennent" and _dialogue.bouton_refuser.text == "Plus tard",
		"elle propose tout de suite la vague 1 : « %s »" % _dialogue.texte.text)
	_verifier(not _vagues.en_cours(), "aucune vague ne part avant sa réponse")


func _la_vue_de_cote() -> void:
	print("\n-- La vue pendant le dialogue --")
	_dialogue.fermer()
	await _secondes(1.0)
	var vue: Node3D = _corps.camera_rig
	var avant := vue.rotation.y
	await _parler()
	await _secondes(1.0)
	_verifier(absf(rad_to_deg(angle_difference(avant, vue.rotation.y))) > 25.0, "elle glisse de côté (%.0f degrés)" % rad_to_deg(angle_difference(avant, vue.rotation.y)))
	_dialogue.fermer()
	await _secondes(1.0)
	_verifier(absf(angle_difference(avant, vue.rotation.y)) < 0.02, "puis revient où elle était")
	await _parler()
	await _secondes(1.0)
	vue.tourner(0.5, 0.0, false)
	var a_lui := vue.rotation.y
	_dialogue.fermer()
	await _secondes(1.0)
	_verifier(absf(angle_difference(a_lui, vue.rotation.y)) < 0.02, "tournée par le joueur, elle reste où il l'a mise")
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	_dialogue._interlocuteur = gaspard
	_dialogue.panneau.visible = true
	await _secondes(0.1)
	_verifier(absf(angle_difference(a_lui, vue.rotation.y)) < 0.02, "rien ne bouge pour un autre personnage")
	_dialogue.fermer()
	await _parler()


func _une_vague(numero: int) -> void:
	print("\n-- Vague %d --" % numero)
	if numero > 1:
		_dialogue.bouton_accepter.pressed.emit()
		await process_frame
		_verifier(not _vagues.en_cours(), "un double clic sur « Rendre » ne la lance pas")
		OS.delay_msec(850)
	_dialogue.bouton_accepter.pressed.emit()
	await _secondes(0.2)
	_verifier(_vagues.numero == numero and _vagues._titre.text == "VAGUE %d" % numero and "Ils arrivent de partout" in _vagues._sous_titre.text,
		"acceptée : « VAGUE %d, %s »" % [numero, _vagues._sous_titre.text])
	_verifier(_vagues.restants() == TOTAUX[numero - 1] and "Squelettes abattus 0/%d" % TOTAUX[numero - 1] in _suivi(),
		"%d ennemis annoncés, et le suivi les compte" % TOTAUX[numero - 1])
	_dialogue._afficher()
	_verifier(_dialogue.texte.text != "" and not _dialogue.bouton_accepter.visible, "pendant la vague : « %s »" % _dialogue.texte.text)
	_dialogue.fermer()
	_poser(LOIN)
	await _secondes(2.0)
	_verifier(_vagues.ennemis_vivants().is_empty(), "rien pendant les trois premières secondes")
	await _secondes(1.6)
	var premier: int = _vagues.ennemis_vivants().size()
	_verifier(premier == _vagues._paquets.slice(0, 3).reduce(func(somme: int, p: Dictionary) -> int: return somme + p["taille"], 0),
		"les trois premiers groupes partent entiers, ensemble (%d)" % premier)
	var vie_attendue := roundi(roundi(75 * 1.4 * (1.0 + 0.248 * (_joueur.personnage.obtenir_niveau() - 1))) * Assaut.vie_de(numero))
	var guerrier: Node = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj == "squelette_guerrier")[0]
	_verifier(absi(guerrier.pv_max - vie_attendue) <= 2, "un guerrier a %d points de vie" % guerrier.pv_max)
	var experience: int = _joueur.personnage.obtenir_experience() if _joueur.personnage.has_method("obtenir_experience") else 0
	var tues: int = _joueur.assaut.tues
	var vie: float = _joueur.assaut.vie
	await _vider_la_vague()
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == numero + 1 and _vagues._titre.text == "VAGUE %d REPOUSSÉE" % numero,
		"repoussée, la suivante sera la %d" % _joueur.assaut.prochaine)
	_verifier(_joueur.assaut.tues - tues >= TOTAUX[numero - 1] and _joueur.assaut.vie == vie, "%d tués de plus, château intact" % (_joueur.assaut.tues - tues))
	_verifier("Va voir Luthien" in _suivi(), "le suivi renvoie à Luthien")
	_verifier(("La Rivière, au nord-est" in _suivi() and "La vague 2 part dans" in _suivi()) == (numero == 1), "un coin s'ouvre après la vague 1, pas après les autres")
	await _secondes(4.0)
	_verifier(not _vagues.en_cours(), "la suivante ne part pas toute seule")
	await _parler()
	_verifier(_dialogue.bouton_rendre.visible and not _dialogue.bouton_accepter.visible, "« %s »" % _dialogue.texte.text)
	var bourse: int = _joueur.inventaire.pieces
	var bisous: int = _joueur.bisous
	await _rendre(0)
	await _choisir(0 if numero < 3 else 2)
	_verifier(_joueur.inventaire.pieces > bourse if numero < 3 else _joueur.bisous == bisous + 1, "une arme et la récompense choisie")
	_verifier(_dialogue.bouton_accepter.visible and _vagues.numero == 0, "elle propose la %d : « %s »" % [numero + 1, _dialogue.texte.text])


func _lancer_la(numero: int) -> void:
	_vagues.commande(PackedStringArray([str(numero)]))
	await _secondes(0.2)


func _les_paquets() -> void:
	print("\n-- Les paquets, vagues 5 et 9 --")
	_dialogue.fermer()
	for cas in [[5, 75], [9, 155]]:
		_poser(LOIN)
		await _lancer_la(cas[0])
		var vus := {}
		var vivants_max := 0
		var coupe := false
		var archers := 0  # l'éléphant mort, ses deux archers descendent se battre : la vague les compte en plus
		for i in 300:
			_joueur.assaut.vie = 1.0
			await _secondes(0.25)
			for e in _vagues.ennemis_vivants():
				vus[e.get_instance_id()] = true
			vivants_max = maxi(vivants_max, _vagues.ennemis_vivants().size())
			for paquet in _vagues._paquets:
				coupe = coupe or not paquet["parti"] and paquet["a_creer"].size() < paquet["taille"]
			if i % 40 == 39 and _vagues.ennemis_vivants().size() > 45:  # on en tue pour laisser venir les derniers
				for e in _vagues.ennemis_vivants().slice(0, 36):
					_tuer(e)
					archers += 2 if e.get_meta("sorte") == "elephant_guerre" else 0
			if vus.size() == cas[1] + archers:
				break
		_verifier(vus.size() == cas[1] + archers and _vagues._total == vus.size() and vivants_max > 45 and vivants_max <= 72 and not coupe, "vague %d : %d en tout, dont %d archers descendus, %d vivants au plus, aucun paquet coupé" % [
			cas[0], vus.size(), archers, vivants_max])
		_vagues.commande(PackedStringArray(["stop"]))
		await _secondes(0.2)
		_verifier(_vagues.ennemis_vivants().is_empty() and _joueur.quetes.situation("quete_vagues") == "a_donner", "/vague stop : plus personne, elle la repropose")


func _un_coup_sans_limite() -> void:
	print("\n-- Un gros coup enlève tout ce qu'il vaut --")
	_poser(LOIN)
	await _lancer_la(6)
	await _secondes(4.0)
	var ordinaires: Array = _vagues.ennemis_vivants().filter(func(e: Node) -> bool:
		return not e.get_meta("special") and str(e.get_meta("sorte")) != "elephant_guerre")
	for ennemi in ordinaires.slice(0, 5):
		ennemi.subir_degats(ennemi.personnage.obtenir_pv())
	_verifier(ordinaires.size() >= 5 and ordinaires.slice(0, 5).all(func(e: Node) -> bool: return not e.est_vivant()), "vague 6, un coup de toute sa vie : chacun des cinq tombe")
	_vagues.commande(PackedStringArray(["stop"]))
	await _secondes(0.2)
	var prochaine: int = _vagues._assaut.prochaine
	_vagues._assaut.prochaine = 4
	var dite: String = _vagues.phrase_pour("a_donner")
	_vagues._assaut.prochaine = prochaine
	_verifier(dite.length() > 20 and not "ensorcel" in dite, "avant la vague 4, Luthien ne parle plus d'os ensorcelés : « %s »" % dite)


func _le_butin() -> void:
	print("\n-- Le butin --")
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 5
	var pnj := Catalogue.obtenir_pnj("squelette_guerrier")
	const Butin := preload("res://scripts/butin.gd")
	for cas in [[0, 2.0, 0.0], [5, 8.5, 2.5], [9, 15.0, 5.0]]:
		var parts: Dictionary = Assaut.raretes_du_butin(cas[0]) if cas[0] > 0 else {}
		var comptes := {}
		var objets := 0
		for i in 20000:
			var tire := Butin.butin_de(pnj, tirage, parts.duplicate())
			if str(Catalogue.obtenir_objet(str(tire.get("id", ""))).get("emplacement", "")) != "":
				objets += 1
				comptes[tire["rarete"]] = int(comptes.get(tire["rarete"], 0)) + 1
		var violet: float = 100.0 * comptes.get("epique", 0) / objets
		var orange: float = 100.0 * comptes.get("legendaire", 0) / objets
		_verifier(absf(violet - cas[1]) <= 1.0 and absf(orange - cas[2]) <= 1.0,
			"%s : %.1f %% de violet, %.1f %% d'orange" % ["squelette de la carte" if cas[0] == 0 else "vague %d" % cas[0], violet, orange])
	_poser(LOIN)
	await _lancer_la(5)
	await _secondes(4.0)
	var un: Node = _vagues.ennemis_vivants()[0]
	_verifier(is_equal_approx(un.raretes_du_butin["epique"], 8.5) and is_equal_approx(un.part_de_recompense, 0.24)
		and un.experience_donnee == roundi(un.donnees["experience_donnee"] * 0.24), "ceux de la vague 5 portent leurs chances, et un quart de l'expérience")
	# Les archers encore dans la nacelle ne marchent pas, mais ils sont venus avec la vague.
	var du_monde: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("marche") == null and "raretes_du_butin" in e and not str(e.get_meta("origine", "")).begins_with("vague"))
	_verifier(not du_monde.is_empty() and du_monde.all(func(e: Node) -> bool: return e.raretes_du_butin.is_empty() and e.part_de_recompense == 1.0), "pas ceux de la carte")
	_vagues.commande(PackedStringArray(["stop"]))


func _le_chateau() -> void:
	print("\n-- La vie du château --")
	_joueur.assaut.nouvelle_partie()
	_poser(LOIN)
	await _lancer_la(1)
	await _secondes(4.0)
	_verifier(_vagues._barre.visible and _vagues._barre.valeur() == 1000, "sa barre est là, pleine")
	var foule: Array = _vagues.ennemis_vivants().slice(0, 6)
	for e in _vagues.ennemis_vivants().slice(6):
		_tuer(e)
	for i in 6:
		foule[i].global_position = Vector3(75.0, 0.5, 5.0 + i)
		foule[i].set_physics_process(false)
	await _secondes(10.0)
	_verifier(absf(_joueur.assaut.vie - 0.907) < 0.012, "6 dedans pendant 10 s : %.3f" % _joueur.assaut.vie)
	_verifier(_vagues._barre.valeur() < 925, "et la barre le montre (%d)" % _vagues._barre.valeur())
	foule.map(_tuer)
	_joueur.assaut.vie = 0.58
	await _vider_la_vague()
	_verifier(is_equal_approx(_joueur.assaut.vie, 0.73) and "73 %" in _vagues._sous_titre.text, "vague finie à 58 %% : « %s »" % _vagues._sous_titre.text)
	var debut: int = _vagues._barre.valeur()
	await _secondes(2.5)
	_verifier(debut < 650 and _vagues._barre.visible and _vagues._barre.valeur() == 730, "sa barre reste et remonte de %d à %d" % [debut, _vagues._barre.valeur()])
	await _secondes(4.0)
	_verifier(is_equal_approx(_joueur.assaut.vie, 0.73) and not _vagues._barre.visible, "puis elle s'en va, et il ne se répare plus")


func _luthien_atteinte() -> void:
	print("\n-- Ils foncent vers Luthien --")
	_joueur.quetes.abandonner("quete_vagues")
	_poser(LOIN)
	await _lancer_la(2)
	_joueur.assaut.vie = 1.0
	var entree := -1.0
	var atteinte := -1.0
	for i in 400:
		await _secondes(0.25)
		_joueur.assaut.vie = 1.0
		if entree < 0.0 and _vagues.dedans() > 0:
			entree = i * 0.25
		if _joueur.assaut.atteinte:
			atteinte = i * 0.25
			break
	_verifier(atteinte > 0.0 and atteinte - entree > 4.0 and atteinte - entree < 10.0, "atteinte %.1f s après l'entrée du premier" % (atteinte - entree))
	_verifier(not _luthien.visible and not _luthien.is_in_group("pnj_amicaux"), "elle se cache, on ne peut plus lui parler")
	await _vider_la_vague()
	_verifier(_luthien.visible and _luthien.is_in_group("pnj_amicaux"), "elle revient à la fin")
	await _parler()
	var cases := str(_joueur.inventaire.vers_dictionnaire())
	var dite: String = _dialogue.texte.text
	await _rendre(0)
	_verifier(not _choix.est_ouvert() and str(_joueur.inventaire.vers_dictionnaire()) == cases and not _joueur.assaut.atteinte,
		"« %s » : ni arme ni choix" % dite)
	_verifier(_dialogue.bouton_accepter.visible and _joueur.assaut.prochaine == 3, "mais la partie continue avec la 3")
	_dialogue.fermer()


func _commandes() -> void:
	print("\n-- Les commandes --")
	var avant: int = _joueur.assaut.prochaine
	_verifier(_vagues.commande(PackedStringArray(["1000"])) == "De 1 à 999" and _vagues.commande(PackedStringArray(["abc"])) == "De 1 à 999"
		and _joueur.assaut.prochaine == avant and not _vagues.en_cours(), "/vague 1000 et /vague abc : « De 1 à 999 », rien ne change")
	_verifier(_joueur.assaut.essai, "une commande marque la partie comme un essai")
	await _lancer_la(1)
	await _secondes(4.0)
	_verifier("18 squelettes" in _vagues.commande(PackedStringArray(["porte"])) and _vagues.ennemis_vivants()[0].global_position.x > 46.0, "/vague porte : la foule est devant la porte")
	_verifier(_vagues._commande_chateau(PackedStringArray(["10"])) == "Château à 10 %" and is_equal_approx(_joueur.assaut.vie, 0.1), "/chateau 10")
	_vagues.commande(PackedStringArray(["stop"]))
	var record_avant := str(root.get_node("Sauvegarde").compte)
	for genre in ["foule", "seul", "dragon", "mur", "gardien", "mini_boss", "chute", "chateau", "record", "victoire"]:
		_vagues._commande_fin(PackedStringArray([genre]))
		await process_frame
		var ecrit: String = _vagues._ecran.texte() if _vagues._ecran != null else ""
		await _fermer_l_ecran()
		_verifier(ecrit.length() > 60 and _vagues._ecran == null and not paused and _joueur.personnage.est_vivant(), "/fin %s : %s" % [genre, ecrit.get_slice("\n", 1)])
	_verifier(str(root.get_node("Sauvegarde").compte) == record_avant, "rien n'est gardé de ces exemples")
	_joueur.quetes.abandonner("quete_vagues")
	await _lancer_la(3)
	_verifier(_joueur.quetes.situation("quete_vagues") == "en_cours" and _vagues.numero == 3, "/vague 3 sans avoir parlé à Luthien : elle part quand même")


# Une partie sans aucune commande d'essai, à la vague voulue, prête à être acceptée.
func _partie_neuve(vague: int) -> void:
	_vagues.arreter()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.prochaine = vague
	_joueur.quetes.abandonner("quete_vagues")
	_dialogue.fermer()
	await _secondes(0.2)


func _attendre_l_ecran(limite: float) -> float:
	var secondes := 0.0
	while _vagues._ecran == null and secondes < limite:
		await physics_frame
		secondes += 1.0 / 60.0
	return secondes


func _fermer_l_ecran() -> void:
	for i in 70:
		await process_frame
	_vagues._ecran.find_child("Action", true, false).pressed.emit()
	await process_frame


func _attendre_le_retour() -> void:
	for i in 900:
		await physics_frame
		if _joueur.personnage.est_vivant() and not _corps.get_node("RetourAuSpawn").en_cours():
			return


func _record() -> Dictionary:
	return root.get_node("Sauvegarde").compte.get("record_vagues", {})


func _mourir_dans_la_foule() -> void:
	print("\n-- Mourir dans la foule --")
	root.get_node("Sauvegarde").compte.erase("record_vagues")
	await _partie_neuve(2)
	_joueur.personnage.definir_niveau(12)
	await _secondes(0.5)
	_joueur.inventaire.gagner_pieces(5000)
	root.get_node("Sauvegarde").coffre.ajouter("epee:rare")
	var reputation: int = _joueur.quetes.total_rendues()
	_joueur.quetes.accepter("quete_vagues")
	_poser(Vector3(0.0, 1.0, 0.0))
	await _secondes(4.0)
	var foule: Array = _vagues.ennemis_vivants()
	for i in foule.size():
		foule[i].global_position = _corps.global_position + Vector3(1.2, 0.0, 0.0).rotated(Vector3.UP, TAU * i / foule.size())
		foule[i].marche.frappe()
	_joueur.assaut.tues = 31
	_joueur.assaut.temps_s = 200.0
	var bourse: int = _joueur.inventaire.pieces
	_increvable = false
	_joueur.personnage.definir_pv(3)
	for i in 600:
		await physics_frame
		if not _joueur.personnage.est_vivant():
			break
	_verifier(not _joueur.personnage.est_vivant(), "la foule l'a tué")
	var attente := await _attendre_l_ecran(5.0)
	_verifier(attente > 1.0 and attente < 1.6, "l'écran s'ouvre %.1f s après" % attente)
	var danseurs := foule.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant() and e.danse() and e.lecteur.current_animation.get_file() in e.DANSES + [""])
	_verifier(danseurs.size() == foule.size(), "les %d squelettes dansent autour de lui, sur %d %s" % [danseurs.size(), foule.size(),
		foule.map(func(e: Variant) -> Array: return [e.id_pnj, e.danse(), e.lecteur.current_animation, e.etat] if is_instance_valid(e) else [])])
	var places := danseurs.map(func(e: Node3D) -> Vector3: return e.global_position)
	var texte: String = _vagues._ecran.texte()
	_verifier("VAGUE 2" in texte and "Tué par : une foule de" in texte and "Ennemis tués : 31" in texte and "3 min 2" in texte
		and "Nouveau record !" in texte, texte.replace("\n", " | "))
	await _secondes(20.0)
	_verifier(_vagues._ecran != null and not _joueur.personnage.est_vivant() and _joueur.assaut.vie == 1.0, "20 s sans rien toucher : tout attend")
	_verifier(range(danseurs.size()).all(func(i: int) -> bool: return danseurs[i].global_position.distance_to(places[i]) < 1.0), "et ils dansent sur place")
	await _fermer_l_ecran()
	await _attendre_le_retour()
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.assaut.prochaine == 1 and _joueur.assaut.vie == 1.0
		and not _vagues.en_cours() and _vagues.ennemis_vivants().is_empty(), "niveau 1, vague 1, château plein, plus un squelette de vague")
	_verifier(_joueur.inventaire.pieces == bourse and root.get_node("Sauvegarde").coffre.possede("epee:rare")
		and _joueur.quetes.total_rendues() == reputation, "sans « tout perdu » : or, coffre et réputation gardés (test_partie_neuve.gd pour la vraie règle)")
	_verifier(_joueur.quetes.situation("quete_vagues") == "a_donner" and "Choisis ton équipement" in _suivi(), "elle propose de nouveau la vague 1, après le choix de l'équipement")
	_verifier(int(_record()["vague"]) == 2 and int(_record()["tues"]) == 31, "record gardé : vague 2")
	await _secondes(1.0)
	var du_monde: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("id_pnj") == "squelette_guerrier" and e.est_vivant() and e.marche == null)
	_verifier(not du_monde.is_empty() and du_monde.all(func(e: Node) -> bool: return e.pv_max == 105 and e.degats == 75),
		"les squelettes de la carte ont repris leur force du niveau 1 (%d vus)" % du_monde.size())
	_increvable = true
	# Une moins bonne partie ne change pas le record, une partie d'essai non plus.
	for cas in [[1, false, "moins bien"], [9, true, "essai"]]:
		await _partie_neuve(cas[0])
		_joueur.assaut.essai = cas[1]
		_joueur.quetes.accepter("quete_vagues")
		await _secondes(0.5)
		_joueur.personnage.definir_pv(0)
		await _attendre_l_ecran(5.0)
		_verifier(("Partie d'essai" in _vagues._ecran.texte()) == cas[1] and not "Nouveau record" in _vagues._ecran.texte(), "partie suivante (%s)" % cas[2])
		await _fermer_l_ecran()
		await _attendre_le_retour()
		_verifier(int(_record()["vague"]) == 2, "le record ne bouge pas")


func _le_chateau_tombe() -> void:
	print("\n-- Le château tombe --")
	await _partie_neuve(1)
	_joueur.quetes.accepter("quete_vagues")
	_poser(LOIN)
	await _secondes(4.0)
	for e in _vagues.ennemis_vivants():
		e.global_position = Vector3(75.0, 0.5, 5.0)
	_joueur.assaut.vie = 0.02
	await _attendre_l_ecran(8.0)
	_verifier(_vagues._ecran != null and "Le château est tombé" in _vagues._ecran.texte(), "le héros tombe avec lui, un seul écran")
	await _fermer_l_ecran()
	await _attendre_le_retour()
	_verifier(_joueur.assaut.vie == 1.0 and _joueur.assaut.prochaine == 1, "et tout recommence")


func _gagner() -> void:
	print("\n-- Gagner --")
	Assaut.reglages()["derniere_vague"] = 1
	await _partie_neuve(1)
	_joueur.personnage.definir_niveau(5)
	await _secondes(0.5)
	_joueur.quetes.accepter("quete_vagues")
	_poser(LOIN)
	await _vider_la_vague()
	_verifier(_joueur.assaut.gagnee, "dernière vague repoussée")
	await _attendre_l_ecran(5.0)
	_verifier(_vagues._ecran != null and "VICTOIRE" in _vagues._ecran.texte() and paused, "l'écran de victoire, le jeu en pause")
	_verifier(_record()["victoire"] == false and int(_record()["vague"]) == 2, "une victoire à la 1 ne bat pas la vague 2")
	await _fermer_l_ecran()
	_verifier(not paused and _joueur.personnage.obtenir_niveau() >= 5, "« Continuer » : rien n'est perdu")
	await _parler()
	await _rendre(0)
	await _choisir(0)
	_verifier(_dialogue.bouton_accepter.visible, "« %s »" % _dialogue.texte.text)
	OS.delay_msec(850)
	_dialogue.bouton_accepter.pressed.emit()
	await _secondes(1.0)
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.assaut.prochaine == 1 and not _joueur.assaut.gagnee
		and not _vagues.en_cours() and _joueur.quetes.situation("quete_vagues") == "a_donner", "acceptée : une nouvelle partie, sans mourir")
	Assaut.reglages()["derniere_vague"] = 0
