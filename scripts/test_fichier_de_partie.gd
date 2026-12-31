extends SceneTree
## =============================================================================
## test_fichier_de_partie.gd — Chaque évènement du joueur : une ligne, une seule
## =============================================================================
##   godot --headless --path . -s res://scripts/test_fichier_de_partie.gd
## Le vrai module de journal écrit un vrai fichier, relu après chaque geste.
## Le hasard du jeu est fixé : même résultat à chaque lancement. Pour en essayer un
## autre, ajouter « -- --graine=7 » à la fin de la commande.

const Cartes := preload("res://scripts/cartes.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Butin := preload("res://scripts/butin.gd")
## Du reste du journal (combat, images...), seules ces lignes sont comparées.
const SUIVIES := ["[butin] ", "[marchand] ", "[quete] ", "[vagues] ",
	"[ennemi] ", "[progression] niveau", "[combat] mort du joueur"]

var _nb := 0
var _echecs := 0
var _journal: Node
var _debug: Node
var _lues := 0  # lignes du fichier déjà comparées
var _numero_d_objet := RegEx.create_from_string("(#\\d+)+(?= \\()")
var _joueur: Node
var _sac: Inventaire
var _epee := ""
var _hache := ""
var _graine := 1


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--graine="):
			_graine = int(argument.get_slice("=", 1))
	_joueur = root.get_node("Joueur")
	_sac = _joueur.inventaire
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug = root.get_node("Debug")
	_debug._modules["log"] = _journal
	var ennemis: Node = load("res://scripts/debug_ennemis.gd").new()
	root.add_child(ennemis)
	_debug._modules["ennemis"] = ennemis
	for carte in ["jeu", "essai"]:
		print("\n-- Carte : %s --" % carte)
		_joueur.reinitialiser()
		await _ouvrir(carte)
		_tester_depart(carte)
		_tester_fouille()
		await _tester_suivi()
		await _tester_reapparition()
		_tester_equipement()
		_tester_marchand(carte)
		_tester_quetes(carte)
		_tester_pertes()
		if carte == "essai":
			await _tester_jet()
			_tester_coffre_personnel()
			await _tester_bois()
			await _tester_vagues()
			_tester_panneau_f1()
		await _tester_boss()
		await _tester_mort()
	var fichier: String = _journal._chemin_fichier
	_debug._modules.clear()
	ennemis.free()
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


# Les lignes suivies écrites depuis le dernier appel, sans préfixe ni heure, ni le
# numéro des objets (« epee:rare#104 (Épée) », voir test_exemplaires.gd). Sans
# l'entraide : test_journal_combat.gd la vérifie.
func _nouvelles() -> Array:
	var toutes := FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)
	var suivies: Array = []
	for ligne in toutes.slice(_lues):
		var texte := ligne.get_slice("[INFO] ", 1) if "[INFO] " in ligne else ""
		if SUIVIES.any(func(debut: String) -> bool: return texte.begins_with(debut)) \
				and not texte.begins_with("[ennemi] entraide") \
				and not texte.begins_with("[butin] disparu sans être pris") \
				and not "sans hasard" in texte \
				and not texte.begins_with("[butin] signes de butin cachés") \
				and not texte.begins_with("[butin] coffre personnel : ") \
				and not texte.ends_with(", gardien du loup"):  # l'un a son test (le butin sans hasard : test_gains_fixes.gd), les autres arrivent quand ils veulent ; les onglets du coffre : test du coffre
			suivies.append(_numero_d_objet.sub(texte, "", true))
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
	seed(_graine)
	_tirage_de_la_fouille().seed = _graine


func _tirage_de_la_fouille() -> RandomNumberGenerator:
	return current_scene.get_node("ButinJoueur")._tirage


# L'objet que la prochaine fouille donnera pour celui-ci. Les mêmes fonctions que
# butin_joueur.gd, avec une copie de son tirage : avec un autre, le même objet rare
# deviendrait légendaire ici et pas là (une fois sur dix, voir butin.json).
func _prevoir(id: String, rarete: String) -> String:
	var copie := RandomNumberGenerator.new()
	copie.seed = _tirage_de_la_fouille().seed
	copie.state = _tirage_de_la_fouille().state
	var trouve := Butin.trouvaille(_joueur, {"id": id, "rarete": rarete, "quantite": 1}, copie)
	return Butin.creer_objet(_joueur, trouve["id"], trouve["rarete"], copie)


# La fin de la ligne d'un objet trouvé : sa tendance, et si elle suit l'arme en main. Rien
# là où les objets n'en ont pas.
func _tendance(cle: String) -> String:
	var tendance: String = Catalogue.obtenir_objet(cle).get("tendance", "")
	if tendance == "":
		return ""
	return ", tendance : %s (%s)" % [tendance, "arme en main" if tendance == Butin.tendance_utile(_joueur, cle) else "au hasard"]


func _tester_depart(carte: String) -> void:
	var vues := _nouvelles()
	# Sans les gardiens du loup : ils arrivent quand ils veulent, _nouvelles() les écarte aussi.
	var la: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return not Coulisses.y_est(e) and e.get_meta("origine", "") != "gardien du loup")
	_verifier(not la.is_empty() and la.all(func(e: Node) -> bool: return vues.filter(
		func(l: String) -> bool: return l.begins_with("[ennemi] apparu : %s, " % _debug.id_de(e))).size() == 1),
		"chaque ennemi de la carte est annoncé une fois (%d)" % la.size())
	vues = vues.filter(func(l: String) -> bool: return not l.begins_with("[ennemi]"))
	_verifier(vues == (["[butin] reçu : longue_vue (Longue-vue divine) ×1, donné au départ"] if carte == "jeu" else [
		"[butin] reçu : arbalete (Arbalète) ×1, donné au départ",
		"[butin] reçu : arc (Arc) ×1, donné au départ",
		"[butin] reçu : hache_bucheron (Hache de bûcheron) ×1, donné au départ",
		"[butin] reçu : pioche (Pioche) ×1, donné au départ",
		"[butin] reçu : longue_vue (Longue-vue divine) ×1, donné au départ",
		"[butin] reçu : cuirasse (Cuirasse) ×1, donné au départ",
		"[butin] reçu : cape_elfe (Cape d'elfe) ×1, donné au départ",
		"[butin] reçu : robe_magicien (Robe de magicien) ×1, donné au départ",
	]), "partie neuve, ce qui est donné au départ : %s" % [vues])


func _tester_fouille() -> void:
	# Un outil trouvé en plus ajouterait parfois une ligne : test_outils_qualite.gd le vérifie.
	for chance in ["chance_sur_un_corps", "chance_dans_un_coffre"]:
		Catalogue.reglages_outils()[chance] = 0.0
	var fouille: Node = current_scene.get_node("ButinJoueur")
	var moi: Node3D = current_scene.get_node("Player")
	var corps: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.donnees.get("famille", "") == "squelette")[0]
	# Le corps suit le joueur : sa position se lit au moment de la fouille.
	var ou := func() -> String: return "%s en %s" % [_debug.id_de(corps), _debug.lieu(corps.global_position)]
	var tombe: String = ou.call()
	var niveau: int = _joueur.personnage.obtenir_niveau()
	corps.subir_degats(1000000)
	var montees: Array = range(niveau + 1, _joueur.personnage.obtenir_niveau() + 1).map(
		func(n: int) -> String: return "[progression] niveau %d atteint" % n)
	_attendre(["[ennemi] mort : %s, par ?" % tombe] + montees, "ennemi tué : sa mort, et une ligne par niveau gagné (%d)" % montees.size())

	var prendre := func(id: String, rarete: String, quantite: int) -> bool:
		corps.global_position = moi.global_position + Vector3(1.0, 0.0, 0.0)
		corps.butin = {"id": id, "rarete": rarete, "quantite": quantite}
		corps.autres_butins = []  # sans hasard, le corps porte aussi ses pièces : un objet à la fois ici
		return fouille.fouiller(corps)
	# Sur la carte d'essai, un objet trouvé porte aussi son niveau.
	_epee = _prevoir("epee", "rare")
	prendre.call("epee", "rare", 1)
	_attendre(["[butin] ramassé : %s (Épée) ×1, sur %s%s" % [_epee, ou.call(), _tendance(_epee)]], "arme ramassée : " + _epee)
	prendre.call("potion_vie", "commun", 2)
	_attendre(["[butin] ramassé : potion_vie (%s) ×2, sur %s" % [_nom("potion_vie"), ou.call()]], "potions ramassées")
	prendre.call("piece", "commun", 125)
	_attendre(["[butin] ramassé : 1 argent 25 cuivre, sur %s" % ou.call()], "pièces ramassées")
	prendre.call("lingot_or", "commun", 300)
	_attendre(["[butin] ramassé : 3 argent (lingot d'or), sur %s" % ou.call()], "lingot ramassé")

	var place := int(Catalogue.reglages_butin()["cases_sac"]) - _sac.places_prises()
	_sac.ajouter("dague", place)
	var casque := _prevoir("casque", "commun")
	var pris: bool = prendre.call("casque", "commun", 1)
	_attendre(["[butin] sac plein (%d cases) : %s reste, sur %s" % [_sac.nombre_de_cases(), casque, ou.call()]],
		"sac plein : rien n'est noté comme ramassé, le sac plein l'est")
	_verifier(not pris and not _sac.possede("casque"), "sac plein : l'objet est bien refusé")
	_sac.retirer("dague", place)

	var coffre: Node3D = load("res://scripts/coffre.gd").new()
	current_scene.add_child(coffre)
	coffre.global_position = moi.global_position
	coffre.butin = {"id": "hache", "rarete": "legendaire", "quantite": 1}
	_hache = _prevoir("hache", "legendaire")
	fouille.fouiller(coffre)
	_attendre(["[butin] ramassé : %s (Hache) ×1, dans %s en %s%s"
		% [_hache, _debug.id_de(coffre), _debug.lieu(coffre.global_position), _tendance(_hache)]], "coffre ouvert")
	_verifier(RegEx.create_from_string("^coffre#\\d+$").search(_debug.id_de(coffre)) != null, _debug.id_de(coffre))
	coffre.free()


# Un squelette, du premier coup jusqu'au butin, retrouvé par son seul numéro.
func _tester_suivi() -> void:
	var ennemi := _faire_venir("squelette_guerrier", "vague 7")
	var autre := _faire_venir("squelette_guerrier", "")
	await process_frame
	await process_frame
	_verifier(_debug.id_de(ennemi) != _debug.id_de(autre),
		"deux de même sorte, deux numéros : %s, %s" % [_debug.id_de(ennemi), _debug.id_de(autre)])
	var combat: Node = current_scene.get_node("Player/CombatJoueur")
	combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
	combat._frapper(ennemi)
	ennemi.personnage.definir_pv(1)
	combat._frapper(ennemi)
	combat._en_cours = {}
	ennemi.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	var prevu := _prevoir("epee", "rare")
	current_scene.get_node("ButinJoueur").fouiller(ennemi)
	var id: String = _debug.id_de(ennemi)
	var ici: String = _debug.lieu(ennemi.global_position)
	var numero := RegEx.create_from_string("#%s\\b" % id.get_slice("#", 1))
	var lignes: Array = []
	for ligne in FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false):
		ligne = _numero_d_objet.sub(ligne, "", true)
		if numero.search(ligne) != null and not "sans hasard" in ligne:  # le butin sans hasard : test_gains_fixes.gd
			lignes.append(ligne.get_slice("[INFO] ", 1))
	var attendus := ["[ennemi] apparu : %s, vie %d, arme Skeleton_Blade + Skeleton_Shield_Large_A%s, en %s, vague 7"
			% [id, ennemi.pv_max, ", corps squelette-bouclier" if Catalogue.systeme_actif("squelettes_realistes") else "", ici], "[ennemi] entraide : %s en %s appelle, viennent %s" % [id, ici, _debug.id_de(autre)],
		"[combat] sort coup_rapide : cible %s ; touchés : %s " % [id, id],
		"[ennemi] mort : %s en %s, par coup_rapide" % [id, ici], "[combat] sort coup_rapide : cible %s" % id,
		"[butin] ramassé : "]
	if Catalogue.reglage("alerte_rayon_m") <= 0.0:
		attendus.remove_at(1)
	_verifier(lignes.size() == attendus.size() and lignes.all(func(l: String) -> bool: return id in l),
		"suivi de %s : %d lignes" % [id, lignes.size()])
	for i in attendus.size():
		_verifier(i < lignes.size() and lignes[i].begins_with(attendus[i]), attendus[i])
	print("        ", "\n        ".join(lignes))
	# L'épée tirée, ou une pièce plus utile à sa place (Butin.trouvaille).
	_verifier(lignes.back() == "[butin] ramassé : %s (%s) ×1, sur %s en %s%s" % [prevu, _nom(prevu), id, ici, _tendance(prevu)]
		and _sac.retirer(prevu), "%s ramassé sur lui" % prevu)

	_nouvelles()
	autre.retenir_mort = true
	autre.personnage.definir_pv(1)
	combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
	combat._frapper(autre)
	combat._en_cours = {}
	_attendre([], "mort en sursis : rien, il peut être relevé")
	await physics_frame
	await physics_frame
	autre.achever()
	var fin := _nouvelles().filter(func(l: String) -> bool: return l.begins_with("[ennemi]"))
	_verifier(fin == ["[ennemi] mort : %s, par coup_rapide" % _debug.id_et_lieu(autre)],
		"mort devenue définitive : %s" % [fin])
	ennemi.queue_free()
	autre.queue_free()
	_nouvelles()


func _faire_venir(id: String, origine: String) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.set_meta("poste_bulle", true)
	if origine != "":
		ennemi.set_meta("origine", origine)
	current_scene.add_child(ennemi)
	ennemi.global_position = current_scene.get_node("Player").global_position + Vector3(1.0, 0.0, 0.0)
	return ennemi


# Sorti de la bulle et revenu : le même. Mort et réapparu : un nouveau numéro.
func _tester_reapparition() -> void:
	var bulle := get_first_node_in_group("postes_ennemis")
	bulle.set_physics_process(false)
	# Pas dans un champ des morts : ceux-là dorment sous terre, annoncés seulement en se relevant.
	var champs := get_nodes_in_group("lieux_vivants").filter(func(l: Node) -> bool: return l.has_method("_coucher_les_nouveaux"))
	var libres: Array = bulle._postes.filter(func(p) -> bool: return p.vivant and p.noeud == null and not champs.any(
		func(c: Node3D) -> bool: return Vector2(c.global_position.x - p.transforme.origin.x, c.global_position.z - p.transforme.origin.z).length() < float(c.fiche["rayon_m"]) + 1.0))
	var poste = libres[0]
	bulle._creer(poste)
	await process_frame
	await process_frame
	var premier: String = _debug.id_de(poste.noeud)
	var vues := _nouvelles()
	_verifier(vues.size() == 1 and vues[0].begins_with("[ennemi] apparu : %s, vie " % premier)
		and vues[0].ends_with(", poste %s" % poste.nom), "apparu : %s" % [vues])
	bulle._retirer(poste)
	bulle._creer(poste)
	await process_frame
	await process_frame
	_attendre([], "sorti de la bulle puis revenu : rien de neuf")
	_verifier(_debug.id_de(poste.noeud) == premier, "c'est toujours %s" % premier)
	poste.noeud.subir_degats(1000000)
	poste.noeud.free()
	poste.retour_dans = 0.0
	bulle._attendre_le_retour(poste, 0.0, poste.transforme.origin + Vector3(1000.0, 0.0, 0.0))
	bulle._creer(poste)
	await process_frame
	await process_frame
	var second: String = _debug.id_de(poste.noeud)
	_verifier(second != premier and second.get_slice("#", 0) == premier.get_slice("#", 0),
		"réapparu : %s devient %s" % [premier, second])
	_verifier(_nouvelles().filter(func(l: String) -> bool: return second in l).size() == 1,
		"et il est annoncé une fois")
	bulle._retirer(poste)
	bulle.set_physics_process(true)


func _tester_equipement() -> void:
	var fouille: Node = current_scene.get_node("ButinJoueur")
	var epee := "%s (Épée) ×1" % _epee
	var hache := "%s (Hache) ×1" % _hache
	fouille.utiliser(_epee)
	_attendre(["[butin] équipé : " + epee], "arme équipée")
	fouille.utiliser(_hache)
	_attendre(["[butin] retiré : " + epee, "[butin] équipé : " + hache], "arme remplacée")
	_joueur.equiper("arme", _hache)
	_attendre([], "déjà équipée : rien")
	_joueur.desequiper("arme")
	_attendre(["[butin] retiré : " + hache], "arme retirée")
	_joueur.personnage.restaurer_tout()
	fouille.utiliser("potion_vie")
	_attendre([], "potion refusée, vie pleine : rien")
	_joueur.personnage.definir_pv(1)
	fouille.utiliser("potion_vie")
	_attendre(["[butin] bu : potion_vie (%s) ×1" % _nom("potion_vie")], "potion bue")


func _tester_marchand(carte: String) -> void:
	var boutique: Node = current_scene.get_node("Boutique")
	boutique.ouvrir(_pnj("pnj_marchand"))
	_joueur.marchand.stock = {"casque": 1}
	_sac.pieces = 0
	boutique._acheter("casque")
	_attendre([], "achat refusé, bourse vide : rien")
	_sac.gagner_pieces(100000)
	boutique._acheter("casque")
	_attendre(["[marchand] acheté : casque (Casque) ×1, chez pnj_marchand, pour %s"
		% _prix(Marchand.prix_achat("casque"))], "objet acheté")
	boutique._vendre("casque")
	var recu := _prix(Marchand.prix_rachat("casque"))
	_attendre(["[marchand] vendu : casque (Casque) ×1, chez pnj_marchand, pour %s" % recu], "objet vendu")
	if carte == "essai":
		boutique._reprendre("casque", 0)
		_attendre(["[marchand] racheté : casque (Casque) ×1, chez pnj_marchand, pour %s" % recu], "objet racheté")
	boutique.fermer()


func _tester_quetes(carte: String) -> void:
	var quetes: GestionnaireQuetes = _joueur.quetes
	var dialogue: Node = current_scene.get_node("Dialogue")
	quetes.donneurs_muets.clear()  # sur la carte d'essai, l'histoire fait taire ses anciennes quêtes : on en prend une quand même
	dialogue._ouvrir(_pnj("pnj_villageoise"))
	var id: String = dialogue._quete
	var definition := Catalogue.obtenir_quete(id)
	dialogue.bouton_accepter.pressed.emit()
	_attendre(["[quete] prise : %s" % definition["titre"]], "quête prise")
	dialogue.bouton_accepter.pressed.emit()
	_attendre([], "quête déjà prise : rien")
	for i in int(definition["objectif"]["quantite"]):
		quetes.noter_mort(definition["objectif"]["cible"])
	var au_choix := quetes.objets_au_choix(id)
	_verifier(au_choix.is_empty() == (carte == "jeu"), "récompense au choix sur la carte d'essai seulement")
	var choisi := "" if au_choix.is_empty() else au_choix[0]
	dialogue._rendre(choisi)
	var rendues := _nouvelles().filter(func(l: String) -> bool: return not l.begins_with("[progression]"))
	var attendues := ["[quete] rendue : %s (fois : 1)" % definition["titre"]]
	if not au_choix.is_empty():
		attendues.append("[butin] reçu : %s (%s) ×1, récompense de pnj_villageoise" % [choisi, _nom(choisi)])
	_verifier(rendues == attendues, "quête rendue : %s" % [rendues])
	dialogue.fermer()


func _tester_pertes() -> void:
	_vider()
	_sac.ajouter("epee:rare")
	_joueur.equiper("arme", "epee:rare")
	_sac.ajouter("potion_vie", 3)
	_sac.ajouter("casque")
	_nouvelles()
	_joueur.perdre_l_equipement()
	_attendre(["[butin] perdu : epee:rare (Épée) ×1", "[butin] perdu : casque (Casque) ×1"],
		"équipement perdu : porté et dans le sac, pas les potions")
	_sac.ajouter("ecu")
	_joueur.equiper("bouclier", "ecu")
	_sac.gagner_pieces(42)
	_nouvelles()
	root.get_node("Sauvegarde").manche_commencee.emit(2)
	_attendre(["[butin] perdu : ecu (%s) ×1" % _nom("ecu"),
		"[butin] perdu : potion_vie (%s) ×3" % _nom("potion_vie"), "[butin] perdu : 42 cuivre"],
		"partie perdue : tout ce qu'il avait")
	_vider()


func _tester_jet() -> void:
	# Maëlle a parlé (_tester_quetes) : sa fiole arrive dans le sac dans la demi-seconde.
	for i in 60:
		await physics_frame
	_vider()
	var sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	var moi: Node3D = current_scene.get_node("Player")
	_sac.ajouter("potion_vie", 3)
	_nouvelles()
	for i in 120:  # il attend un sol sûr sous le héros
		await physics_frame
		if sol.jeter(_rang(_sac, "potion_vie"), "potion_vie"):
			break
	var p: Array = root.get_node("Sauvegarde").au_sol[0]["position"]
	_attendre(["[butin] jeté : potion_vie (%s) ×3, en %s" % [_nom("potion_vie"), _debug.lieu(Vector3(p[0], p[1], p[2]))]],
		"objet jeté : la pile, et où")
	while not sol._objets()[0].pret:
		await physics_frame
	var ou: String = _debug.lieu(sol._objets()[0].global_position)
	moi.global_position = sol._objets()[0].global_position
	_nouvelles()  # des ennemis ont pu apparaître pendant l'attente
	_verifier(sol.fouiller(sol._objets()[0]), "repris")
	_attendre(["[butin] ramassé : potion_vie (%s) ×3, au sol en %s" % [_nom("potion_vie"), ou]], "objet repris au sol")
	_vider()


func _tester_coffre_personnel() -> void:
	var fenetre: Node = current_scene.get_node("Essais/CoffrePersonnel").fenetre
	var coffre: Inventaire = root.get_node("Sauvegarde").coffre
	_sac.ajouter("epee:rare")
	_sac.ajouter("potion_vie", 5)
	fenetre.ouvrir()
	_nouvelles()
	fenetre._envoyer(_rang(_sac, "epee:rare"), _sac, coffre)
	_attendre(["[butin] rangé : epee:rare (Épée) ×1, dans le coffre personnel"], "clic droit : rangé au coffre")
	fenetre.grille_coffre.poser(fenetre.grille_sac.prise(_rang(_sac, "potion_vie"), "potion_vie"), 7)
	_attendre(["[butin] rangé : potion_vie (%s) ×5, dans le coffre personnel" % _nom("potion_vie")], "glissé : rangé au coffre")
	fenetre.grille_coffre.poser(fenetre.grille_coffre.prise(7, "potion_vie"), 9)
	_attendre([], "changé de case dans le coffre : rien")
	fenetre._envoyer(9, coffre, _sac)
	_attendre(["[butin] repris : potion_vie (%s) ×5, dans le coffre personnel" % _nom("potion_vie")], "repris du coffre")
	fenetre.fermer()
	coffre.vider()
	_attendre([], "coffre fermé : rien")
	_vider()


func _tester_bois() -> void:
	var bucheron: Node = current_scene.get_node("Bucheron")
	bucheron._donner(3)
	_attendre(["[butin] coupé : buche (Bûche) ×3"], "bois coupé")
	current_scene.get_node("Mineur")._donner(4)
	_attendre(["[butin] miné : pierre (Pierre) ×4"], "rocher miné")
	var place := int(Catalogue.reglages_butin()["cases_sac"])
	_vider()
	_sac.ajouter("dague", place)
	bucheron._donner(2)
	_attendre([], "sac plein : le bois attend, rien n'est noté")
	_sac.retirer("dague", place)
	for i in 5:
		await physics_frame
	_attendre(["[butin] coupé : buche (Bûche) ×2"], "place libérée : le bois est noté")


func _tester_vagues() -> void:
	var vagues: Node = current_scene.get_node("Vagues")
	vagues.numero = 1
	vagues._suite_dans = -1.0
	for i in 5:
		await physics_frame
	_attendre(["[vagues] vague 1 finie en 0 s : 0 ennemis"], "vague finie")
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
		var id: String = _debug.id_de(boss)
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
		vues = vues.filter(func(l: String) -> bool: return not "] apparu : " in l)
		_verifier(vues.size() == 2 and vues[0].begins_with("[ennemi] mort : %s en (" % id)
			and vues[1].begins_with("[butin] reçu : ") and ", de %s en (" % id in vues[1],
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
	_verifier(morts.size() == 1 and morts[0].begins_with("[combat] mort du joueur, sac ")
		and " objets, coffre personnel " in morts[0], "mort du joueur : %s" % [morts])


func _vider() -> void:
	for cle in _sac.vers_dictionnaire():
		_sac.retirer(cle, _sac.compter(cle))
	_sac.pieces = 0


# La case où il est : le sac garde ses places vides.
func _rang(inventaire: Inventaire, cle: String) -> int:
	return inventaire.cases().find_custom(func(c: Dictionary) -> bool: return c.get("cle") == cle)


func _pnj(id: String) -> Node3D:
	return get_nodes_in_group("pnj_amicaux").filter(
		func(p: Node) -> bool: return p.id_pnj == id)[0]


func _nom(cle: String) -> String:
	return Catalogue.obtenir_objet(cle)["nom"]


func _prix(montant: int) -> String:
	return load("res://scripts/butin.gd").texte_monnaie(montant)
