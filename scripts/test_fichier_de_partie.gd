extends SceneTree
## =============================================================================
## test_fichier_de_partie.gd — Chaque évènement du joueur : une ligne, une seule
## =============================================================================
##   godot --headless --path . -s res://scripts/test_fichier_de_partie.gd
## Le vrai module de journal écrit un vrai fichier, relu après chaque geste.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
## Du reste du journal (combat, images...), seules ces lignes sont comparées.
const SUIVIES := ["[butin] ", "[marchand] ", "[quete] ", "[vagues] ",
	"[progression] niveau", "[combat] mort du joueur", "[combat] boss vaincu"]

var _nb := 0
var _echecs := 0
var _journal: Node
var _lues := 0  # lignes du fichier déjà comparées
var _joueur: Node
var _sac: Inventaire
# Les armes trouvées : sur la carte d'essai, elles ont le niveau du joueur.
var _epee := ""
var _hache := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_sac = _joueur.inventaire
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	for carte in ["jeu", "essai"]:
		print("\n-- Carte : %s --" % carte)
		_joueur.reinitialiser()
		await _ouvrir(carte)
		_tester_depart(carte)
		_tester_fouille()
		_tester_equipement()
		_tester_marchand(carte)
		_tester_quetes(carte)
		_tester_pertes()
		if carte == "essai":
			await _tester_bois()
			await _tester_vagues()
			_tester_panneau_f1()
		await _tester_boss()
		await _tester_mort()
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


# Les lignes suivies écrites depuis le dernier appel, sans préfixe ni heure.
func _nouvelles() -> Array:
	var toutes := FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)
	var suivies: Array = []
	for ligne in toutes.slice(_lues):
		var texte := ligne.get_slice("[INFO] ", 1) if "[INFO] " in ligne else ""
		if SUIVIES.any(func(debut: String) -> bool: return texte.begins_with(debut)):
			suivies.append(texte)
	_lues = toutes.size()
	return suivies


func _attendre(attendues: Array, intitule: String) -> void:
	var vues := _nouvelles()
	_verifier(vues == attendues, intitule)
	if vues != attendues:
		print("        attendu : %s\n        écrit   : %s" % [attendues, vues])


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _tester_depart(carte: String) -> void:
	_attendre([] if carte == "jeu" else [
		"[butin] reçu : Arbalète (commun, niveau 1) ×1, donné au départ",
		"[butin] reçu : Arc (commun, niveau 1) ×1, donné au départ",
		"[butin] reçu : Hache de bûcheron (commun) ×1, donné au départ",
	], "partie neuve : ce qui est donné au départ")


func _tester_fouille() -> void:
	var fouille: Node = current_scene.get_node("ButinJoueur")
	var moi: Node3D = current_scene.get_node("Player")
	var corps: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.donnees.get("famille", "") == "squelette")[0]
	var nom: String = corps.personnage.obtenir_nom()
	var niveau: int = _joueur.personnage.obtenir_niveau()
	corps.subir_degats(1000000)
	var montees: Array = range(niveau + 1, _joueur.personnage.obtenir_niveau() + 1).map(
		func(n: int) -> String: return "[progression] niveau %d atteint" % n)
	_attendre(montees, "ennemi tué : une ligne par niveau gagné (%d)" % montees.size())

	var prendre := func(id: String, rarete: String, quantite: int) -> bool:
		corps.global_position = moi.global_position + Vector3(1.0, 0.0, 0.0)
		corps.butin = {"id": id, "rarete": rarete, "quantite": quantite}
		return fouille.fouiller(corps)
	_epee = Butin.creer_objet(_joueur, "epee", "rare")
	prendre.call("epee", "rare", 1)
	_attendre(["[butin] ramassé : %s ×1, sur %s" % [_objet(_epee), nom]], "arme ramassée")
	prendre.call("potion_vie", "commun", 2)
	_attendre(["[butin] ramassé : %s (commun) ×2, sur %s" % [_nom("potion_vie"), nom]], "potions ramassées")
	prendre.call("piece", "commun", 125)
	_attendre(["[butin] ramassé : 1 argent 25 cuivre, sur %s" % nom], "pièces ramassées")
	prendre.call("lingot_or", "commun", 300)
	_attendre(["[butin] ramassé : 3 argent (lingot d'or), sur %s" % nom], "lingot ramassé")

	var place := int(Catalogue.reglages_butin()["cases_sac"]) - _sac.places_prises()
	_sac.ajouter("dague", place)
	var pris: bool = prendre.call("casque", "commun", 1)
	_attendre([], "sac plein : rien n'est noté comme ramassé")
	_verifier(not pris and not _sac.possede("casque"), "sac plein : l'objet est bien refusé")
	_sac.retirer("dague", place)

	var coffre: Node3D = load("res://scripts/coffre.gd").new()
	current_scene.add_child(coffre)
	coffre.global_position = moi.global_position
	coffre.butin = {"id": "hache", "rarete": "legendaire", "quantite": 1}
	_hache = Butin.creer_objet(_joueur, "hache", "legendaire")
	fouille.fouiller(coffre)
	_attendre(["[butin] ramassé : %s ×1, dans un coffre" % _objet(_hache)], "coffre ouvert")
	coffre.free()


func _tester_equipement() -> void:
	var fouille: Node = current_scene.get_node("ButinJoueur")
	fouille.utiliser(_epee)
	_attendre(["[butin] équipé : %s ×1" % _objet(_epee)], "arme équipée")
	fouille.utiliser(_hache)
	_attendre(["[butin] retiré : %s ×1" % _objet(_epee),
		"[butin] équipé : %s ×1" % _objet(_hache)], "arme remplacée")
	_joueur.equiper("arme", _hache)
	_attendre([], "déjà équipée : rien")
	_joueur.desequiper("arme")
	_attendre(["[butin] retiré : %s ×1" % _objet(_hache)], "arme retirée")
	_joueur.personnage.restaurer_tout()
	fouille.utiliser("potion_vie")
	_attendre([], "potion refusée, vie pleine : rien")
	_joueur.personnage.definir_pv(1)
	fouille.utiliser("potion_vie")
	_attendre(["[butin] bu : %s (commun) ×1" % _nom("potion_vie")], "potion bue")


func _tester_marchand(carte: String) -> void:
	var boutique: Node = current_scene.get_node("Boutique")
	boutique.ouvrir(_pnj("pnj_marchand"))
	_joueur.marchand.stock = {"casque": 1}
	_sac.pieces = 0
	boutique._acheter("casque")
	_attendre([], "achat refusé, bourse vide : rien")
	_sac.gagner_pieces(100000)
	boutique._acheter("casque")
	_attendre(["[marchand] acheté : Casque (commun, niveau 1) ×1, pour %s"
		% _prix(Marchand.prix_achat("casque"))], "objet acheté")
	boutique._vendre("casque")
	var recu := _prix(Marchand.prix_rachat("casque"))
	_attendre(["[marchand] vendu : Casque (commun, niveau 1) ×1, pour %s" % recu], "objet vendu")
	if carte == "essai":
		boutique._reprendre("casque", 0)
		_attendre(["[marchand] racheté : Casque (commun, niveau 1) ×1, pour %s" % recu], "objet racheté")
	boutique.fermer()


# Rendue sur la carte de jeu seulement : le code est le même sur les deux.
func _tester_quetes(carte: String) -> void:
	var quetes: GestionnaireQuetes = _joueur.quetes
	var dialogue: Node = current_scene.get_node("Dialogue")
	dialogue._ouvrir(_pnj("pnj_villageoise"))
	var id: String = dialogue._quete
	var definition := Catalogue.obtenir_quete(id)
	dialogue.bouton_accepter.pressed.emit()
	_attendre(["[quete] prise : %s" % definition["titre"]], "quête prise")
	dialogue.bouton_accepter.pressed.emit()
	_attendre([], "quête déjà prise : rien")
	dialogue.fermer()
	if carte != "jeu":
		return
	for i in int(definition["objectif"]["quantite"]):
		quetes.noter_mort(definition["objectif"]["cible"])
	quetes.rendre(id, _joueur.personnage)
	var rendues := _nouvelles().filter(func(l: String) -> bool: return l.begins_with("[quete]"))
	_verifier(rendues == ["[quete] rendue : %s (fois : 1)" % definition["titre"]],
		"quête rendue : %s" % [rendues])


func _tester_pertes() -> void:
	_vider()
	_sac.ajouter("epee:rare")
	_joueur.equiper("arme", "epee:rare")
	_sac.ajouter("potion_vie", 3)
	_sac.ajouter("casque")
	_nouvelles()
	_joueur.perdre_l_equipement()
	_attendre(["[butin] perdu : Épée (rare, niveau 1) ×1", "[butin] perdu : Casque (commun, niveau 1) ×1"],
		"équipement perdu : porté et dans le sac, pas les potions")
	_sac.ajouter("ecu")
	_joueur.equiper("bouclier", "ecu")
	_sac.gagner_pieces(42)
	_nouvelles()
	root.get_node("Sauvegarde").manche_commencee.emit(2)
	_attendre(["[butin] perdu : %s (commun, niveau 1) ×1" % _nom("ecu"),
		"[butin] perdu : %s (commun) ×3" % _nom("potion_vie"), "[butin] perdu : 42 cuivre"],
		"partie perdue : tout ce qu'il avait")
	_vider()


func _tester_bois() -> void:
	var bucheron: Node = current_scene.get_node("Bucheron")
	bucheron._donner(3)
	_attendre(["[butin] coupé : Bûche (commun) ×3"], "bois coupé")
	var place := int(Catalogue.reglages_butin()["cases_sac"])
	_vider()
	_sac.ajouter("dague", place)
	bucheron._donner(2)
	_attendre([], "sac plein : le bois attend, rien n'est noté")
	_sac.retirer("dague", place)
	for i in 5:
		await physics_frame
	_attendre(["[butin] coupé : Bûche (commun) ×2"], "place libérée : le bois est noté")


func _tester_vagues() -> void:
	var vagues: Node = current_scene.get_node("Vagues")
	vagues.numero = 1
	vagues._suite_dans = -1.0
	for i in 5:
		await physics_frame
	_attendre(["[vagues] vague 1 finie"], "vague finie")
	vagues.arreter()


func _tester_panneau_f1() -> void:
	var panneau: Node = current_scene.get_node("Essais/PanneauF1")
	panneau.pieces()
	panneau.objet("rare")
	var vues := _nouvelles()
	_verifier(vues.size() == 2 and vues.all(func(l: String) -> bool:
		return l.begins_with("[butin] reçu : ") and l.ends_with(", panneau F1")),
		"panneau F1 : %s" % [vues])


func _tester_boss() -> void:
	for boss in get_nodes_in_group("boss") + get_nodes_in_group("dragons_volants"):
		var nom: String = boss.personnage.obtenir_nom()
		boss.process_mode = Node.PROCESS_MODE_INHERIT
		if boss.is_in_group("dragons_volants"):
			boss.touchable = true
			boss.plancher = 0
		boss.subir_degats(100000000)
		if boss.is_in_group("dragons_volants"):
			# En coulisses, il ne vit pas tout seul : on déroule sa chute.
			var combat := get_first_node_in_group("dragon_combat")
			while combat.situation == combat.Situation.CHUTE:
				combat._physics_process(0.1)
		for i in 5:
			await physics_frame
		var vues := _nouvelles()
		vues = vues.filter(func(l: String) -> bool: return not l.begins_with("[progression]"))
		_verifier(vues.size() == 2 and vues[0] == "[combat] boss vaincu : %s" % nom
			and vues[1].begins_with("[butin] reçu : ") and vues[1].ends_with(", de %s" % nom),
			"boss vaincu, puis ses pièces : %s" % [vues])


func _tester_mort() -> void:
	_nouvelles()
	_joueur.personnage.definir_pv(0)
	_joueur.personnage.definir_pv(0)
	for i in 100000:
		await process_frame
		if _joueur.personnage.est_vivant():
			break
	for i in 10:
		await process_frame
	var morts := _nouvelles().filter(func(l: String) -> bool: return l.begins_with("[combat]"))
	_verifier(morts == ["[combat] mort du joueur"], "mort du joueur : %s" % [morts])


func _vider() -> void:
	for cle in _sac.vers_dictionnaire():
		_sac.retirer(cle, _sac.compter(cle))
	_sac.pieces = 0


func _pnj(id: String) -> Node3D:
	return get_nodes_in_group("pnj_amicaux").filter(
		func(p: Node) -> bool: return p.id_pnj == id)[0]


func _nom(cle: String) -> String:
	return Catalogue.obtenir_objet(cle)["nom"]


# "Épée (rare, niveau 12)"
func _objet(cle: String) -> String:
	var objet := Catalogue.obtenir_objet(cle)
	return "%s (%s, niveau %d)" % [objet["nom"],
		str(Catalogue.obtenir_rarete(objet["rarete"])["nom"]).to_lower(), objet.get("niveau", 1)]


func _prix(montant: int) -> String:
	return load("res://scripts/butin.gd").texte_monnaie(montant)
