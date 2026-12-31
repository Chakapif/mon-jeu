extends "res://scripts/test_longue_vue_a_sa_place.gd"
## =============================================================================
## test_longue_vue_pour_tous.gd — Chaque joueur a la longue-vue simple dès le départ
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_pour_tous.gd
## Dans la version des joueurs (repère « joueurs », forcé ici) : une seule, dans le sac, jamais
## la divine. Chez nous, le maître du jeu garde la divine et n'a pas l'autre.
## Sur les autres cartes, dans la découverte et à la quête 14 : test_longue_vue_pour_tous_cartes.gd.

const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const COMMUNE := "longue_vue_commune"

var _lignes: Array[String] = []


func _lancer() -> void:
	_preparer("user://test_longue_vue_pour_tous.cfg")
	_joueurs(true)
	await _tester_un_heros_neuf()
	await _tester_rangee_au_coffre()
	await _tester_apres_une_mort()
	await _tester_partie_commencee()
	await _tester_version_precedente()
	await _tester_sans_place()
	await _tester_ni_vendue_ni_jetee()
	await _tester_perdue_quand_meme()
	await _tester_v_en_trouve_toujours_une()
	await _tester_pas_de_divine()
	_joueurs(false)
	await _tester_un_mj()
	_finir()


func _preparer(carnet: String) -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = carnet
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	root.get_node("Debug").ligne_notee.connect(_lignes.append)


func _finir() -> void:
	VersionJoueurs.force = -1
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## La version des joueurs, ou la nôtre : les systèmes se relisent.
func _joueurs(oui: bool) -> void:
	VersionJoueurs.force = 1 if oui else 0
	Catalogue.recharger()


## Combien il y en a partout : sac, portés, coffre, sol.
func _en_tout(cle: String) -> int:
	return _joueur.inventaire.compter(cle) + _perso().equipement.vers_dictionnaire().values().count(cle) \
		+ _auto.coffre.compter(cle) + _auto.au_sol.filter(func(f: Dictionary) -> bool: return f["cle"] == cle).size()


## Une seule, là où elle doit être, et aucune divine.
func _une_seule(ou: String, texte: String) -> void:
	var la := "au sac" if _joueur.inventaire.compter(COMMUNE) == 1 else "à sa place" if _porte(VUE) == COMMUNE \
		else "au coffre" if _auto.coffre.compter(COMMUNE) == 1 else "nulle part"
	_verifier(_en_tout(COMMUNE) == 1 and _en_tout(VUE) == 0 and la == ou,
		"%s : une seule, %s (vu : %d, %s ; divine : %d)" % [texte, ou, _en_tout(COMMUNE), la, _en_tout(VUE)])


func _au_journal(debut: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.begins_with("[longue_vue] " + debut))


func _a_l_ecran(debut: String) -> bool:
	return _scene.get_node("ButinJoueur")._messages.get_children().any(
		func(l: Label) -> bool: return l.text.begins_with(debut))


func _rouvrir(partie := {}, carte := "essai") -> void:
	_lignes.clear()
	if not partie.is_empty():  # un autre héros : il n'a pas celle du précédent en main
		_joueur.tenir_la_longue_vue(false)
		_joueur._longue_vue_retenue = {}
	await super(partie, carte)


# --- La version des joueurs -----------------------------------------------------

func _tester_un_heros_neuf() -> void:
	print("\n-- Un héros neuf --")
	await _rouvrir({"version": 5, "compte": {}})
	_une_seule("au sac", "partie neuve")
	_verifier(_au_journal("au départ : donnée, " + COMMUNE), "le journal le dit")
	_verifier(_dans_le_sac() == UN_DE_CHAQUE, "les autres cadeaux de départ sont là aussi")
	for fois in 2:
		await _rouvrir()
		_une_seule("au sac", "enregistrée, fermée et rouverte, fois %d" % (fois + 1))
	_verifier(_au_journal("au départ : déjà là, au sac"), "le journal dit qu'elle est déjà là")
	await _touche_v(true)
	await _touche_v(false)
	_verifier(_joueur.longue_vue_en_main and not _scene.get_node("Player/VolMJ").permis, "V la prend en main ; elle ne fait pas voler")
	_une_seule("à sa place", "en main")
	await _rouvrir()
	_une_seule("à sa place", "en main, puis rouverte")
	_joueur.tenir_la_longue_vue(false)
	await _rouvrir()
	_une_seule("à sa place", "rangée à sa place, puis rouverte")


func _tester_rangee_au_coffre() -> void:
	print("\n-- Rangée au coffre par le joueur --")
	_joueur.desequiper(VUE)
	_joueur.inventaire.retirer(COMMUNE)
	_auto.coffre.ajouter(COMMUNE)
	for fois in 2:
		await _rouvrir()
		_une_seule("au coffre", "rouverte, fois %d" % (fois + 1))
	_verifier(_au_journal("au départ : déjà là, au coffre"), "le journal dit où")


func _tester_apres_une_mort() -> void:
	print("\n-- Après une mort --")
	var au_coffre := [{"cle": COMMUNE, "quantite": 1}]
	var neuf: Node = Joueur.new()
	var partie_neuve := {"position": {"x": 0.0, "y": 1.0, "z": 0.0}, "joueur": neuf.vers_dictionnaire()}
	neuf.free()
	for cas: Array in [["coffre vide", []], ["la sienne au coffre", au_coffre]]:
		await _rouvrir({"version": 5, "compte": {"coffre": cas[1]}, "partie": partie_neuve.duplicate(true)})
		_une_seule("au sac", "héros recommencé, %s" % cas[0])
		await _rouvrir()
		_une_seule("au sac", "héros recommencé, %s, rouverte" % cas[0])
	# Une vraie mort, sur la carte, la sauvegarde automatique allumée comme en jeu.
	_auto._automatique = true
	_auto._autre_chemin = CHEMIN
	await _touche_v(true)
	await _touche_v(false)
	var avant := _scene
	_perso().immortel = false
	_perso().repit = false
	_perso().protege = false
	_perso().modifier_pv(-10000000)
	_verifier(not _perso().est_vivant(), "un coup mortel")
	for i in 2400:
		await physics_frame
		if current_scene != avant and current_scene != null and current_scene.is_node_ready() and _perso().est_vivant() \
				and not current_scene.get_node("Player/RetourAuSpawn").en_cours():
			break
	await _attendre_la_carte(false)
	_verifier(_scene != avant and _perso().est_vivant(), "la carte s'est rouverte, il est vivant")
	_une_seule("au sac", "le héros suivant")
	_auto._automatique = false


func _tester_partie_commencee() -> void:
	print("\n-- Une partie déjà commencée --")
	await _rouvrir(_partie({"epee:rare": 1}))
	_une_seule("au sac", "elle n'en avait pas")
	await _rouvrir()
	_une_seule("au sac", "rouverte")
	await _rouvrir(_partie({COMMUNE: 1}))
	_une_seule("au sac", "achetée à Gaspard avant : rien de plus")
	var au_coffre := _partie({})
	au_coffre["compte"]["coffre"] = [{"cle": COMMUNE, "quantite": 1}]
	await _rouvrir(au_coffre)
	_une_seule("au coffre", "achetée, rangée au coffre : rien de plus")
	var au_sol := _partie({})
	au_sol["partie"]["au_sol"] = [_fiche_au_sol(COMMUNE, 0)]
	await _rouvrir(au_sol)
	_une_seule("au sac", "achetée, jetée au sol avec une version d'avant : elle est revenue")
	_verifier(_auto.au_sol.is_empty() and _scene.get_node("Essais/ObjetsAuSol")._objets().is_empty(), "et le sol n'en a plus")
	await _rouvrir(_ancienne({}, {}))
	_une_seule("au sac", "une très ancienne partie, sans note des cadeaux")


## Les versions d'essai donnaient la divine à tout le monde.
func _tester_version_precedente() -> void:
	print("\n-- Une partie de la version précédente, avec la divine --")
	var a_sa_place := _partie({VUE: 1, "epee:rare": 1})
	a_sa_place["partie"]["joueur"]["longue_vue_a_sa_place"] = VUE
	a_sa_place["partie"]["joueur"]["barre_objets"] = ["", "", VUE, "", "", ""]
	var au_coffre := _partie({})
	au_coffre["compte"]["coffre"] = [{"cle": VUE, "quantite": 1}]
	var au_sol := _partie({})
	au_sol["partie"]["au_sol"] = [_fiche_au_sol(VUE, 0)]
	for cas: Array in [["au sac", _partie({VUE: 1})], ["à sa place et dans la barre", a_sa_place], ["au coffre", au_coffre],
			["au sol", au_sol], ["dans l'ancienne main", _partie({}, {"arme": VUE})], ["avec la simple", _partie({VUE: 1, COMMUNE: 1})]]:
		await _rouvrir(cas[1])
		_une_seule("au sac", "la divine %s" % cas[0])
		_verifier(_au_journal("divine refusée") and not VUE in _joueur.barre_objets, "elle est refusée, le journal le dit")
		await _rouvrir()
		_une_seule("au sac", "la divine %s, rouverte" % cas[0])
		_verifier(not _au_journal("divine refusée"), "il n'y a plus rien à refuser")


func _tester_sans_place() -> void:
	print("\n-- Sac plein --")
	await _rouvrir(_partie({"epee:rare": _places()}))
	_une_seule("à sa place", "aucune case libre")
	_verifier(_joueur.inventaire.compter(_ici("epee:rare")) == _places(), "rien n'est sorti du sac")
	_verifier(_a_l_ecran("Sac plein : ta longue-vue est à sa place"), "un message le dit")
	_verifier(_au_journal("au départ : donnée, %s, sac plein" % COMMUNE), "le journal aussi")
	await _rouvrir()
	_une_seule("à sa place", "rouverte")
	await _rouvrir(_partie({"epee:rare": _places() - 1}))
	_une_seule("au sac", "une seule case libre : elle la prend")


func _tester_ni_vendue_ni_jetee() -> void:
	print("\n-- Ni vendue, ni jetée, ni achetée en double --")
	await _rouvrir({"version": 5, "compte": {}})
	for i in 40:  # le héros touche terre
		await physics_frame
	var sac: Inventaire = _joueur.inventaire
	var marchand: Marchand = _joueur.marchand
	_verifier(marchand.vendre(COMMUNE, sac) != "", "Gaspard la refuse")
	sac.ajouter("epee:rare")
	_verifier(Marchand.a_vendre(sac).all(func(v: Dictionary) -> bool: return v["cle"] != COMMUNE), "« Tout vendre » la laisse")
	_verifier(not _scene.get_node("Essais/ObjetsAuSol").jeter(_rang(COMMUNE), COMMUNE), "elle ne se jette pas")
	_une_seule("au sac", "après tout ça")
	marchand.renouveler_si_besoin(_joueur.quetes, RandomNumberGenerator.new(), 20)
	_verifier(marchand.stock.get(COMMUNE, 0) == 1, "Gaspard en a toujours une à vendre")
	sac.pieces = 100000
	var boutique: Node = _scene.get_node("Boutique")
	for ou: String in ["au sac", "à sa place", "au coffre"]:
		boutique._pnj = _scene.get_node("Player")
		boutique._acheter(COMMUNE)
		_une_seule(ou, "en racheter une est refusé")
		if ou == "au sac":
			_joueur.equiper(VUE, COMMUNE)
		elif ou == "à sa place":
			_joueur.desequiper(VUE)
			sac.retirer(COMMUNE)
			_auto.coffre.ajouter(COMMUNE)
	_verifier(sac.pieces == 100000, "et rien n'est payé")
	_auto.coffre.retirer(COMMUNE)
	boutique._acheter(COMMUNE)
	_une_seule("au sac", "sans longue-vue, elle s'achète")
	boutique._pnj = null
	sac.ajouter(COMMUNE)
	_verifier(marchand.vendre(COMMUNE, sac) == "" and marchand.vendre(COMMUNE, sac) != "", "deux achetées avant : une se revend, pas la dernière")


func _tester_perdue_quand_meme() -> void:
	print("\n-- Perdue quand même --")
	_joueur.inventaire.retirer(COMMUNE)
	_verifier(_en_tout(COMMUNE) == 0, "elle n'est plus nulle part")
	await _rouvrir()
	_une_seule("au sac", "elle revient à l'ouverture")
	_joueur.perdre_l_equipement()
	_une_seule("au sac", "équipement perdu : elle reste")
	_joueur.reinitialiser()
	await _rouvrir()
	_une_seule("au sac", "remis à zéro : le héros suivant en a une")


## Une étape de l'histoire la demande : V doit toujours en prendre une.
func _tester_v_en_trouve_toujours_une() -> void:
	print("\n-- V en prend toujours une --")
	for cas: String in ["au coffre", "nulle part", "au coffre, sac plein", "nulle part, sac plein"]:
		_joueur.tenir_la_longue_vue(false)
		_joueur.desequiper(VUE)
		_joueur.inventaire.vider()
		_auto.coffre.vider()
		if "coffre" in cas:
			_auto.coffre.ajouter(COMMUNE)
		if "plein" in cas:
			_joueur.inventaire.ajouter("epee:rare", _places())
		_lignes.clear()
		await _touche_v(true)
		await _touche_v(false)
		_une_seule("à sa place", "elle était %s" % cas)
		_verifier(_joueur.longue_vue_en_main and _au_journal("rappelée, " + COMMUNE), "%s : en main, le journal le dit" % cas)
	_verifier(_joueur.inventaire.compter("epee:rare") == _places(), "le sac plein n'a rien perdu")
	_joueur.inventaire.vider()
	await _rouvrir()
	_une_seule("à sa place", "rouverte")


func _tester_pas_de_divine() -> void:
	print("\n-- Un joueur n'a pas la divine --")
	_verifier(get_first_node_in_group("terminal") == null and not Catalogue.systeme_actif("terminal"), "aucune commande pour se la donner")
	_verifier(not _joueur.marchand.stock.has(VUE), "aucun marchand ne la vend")
	_joueur.tenir_la_longue_vue(false)
	_joueur.inventaire.ajouter(VUE)
	_verifier(_joueur.refus_d_equiper(VUE) != "" and not _joueur.equiper(VUE, VUE) and _porte(VUE) != VUE, "mise de force dans son sac, elle ne s'équipe pas")
	_verifier(not _joueur.prendre_la_longue_vue(VUE) and not _joueur.longue_vue_en_main, "elle ne se prend pas en main")
	await _touche_v(true)
	await _touche_v(false)
	_verifier(_joueur.longue_vue_en_main and _porte(VUE) == COMMUNE and not _scene.get_node("Player/VolMJ").permis, "V prend la simple, sans le vol")
	await _rouvrir()
	_une_seule("à sa place", "rouverte, la divine est partie")


# --- Chez nous --------------------------------------------------------------------

func _tester_un_mj() -> void:
	print("\n-- Le maître du jeu --")
	await _rouvrir({"version": 5, "compte": {}})
	_verifier(_en_tout(VUE) == 1 and _joueur.inventaire.compter(VUE) == 1 and _en_tout(COMMUNE) == 0, "partie neuve : la divine, pas l'autre")
	_verifier(_au_journal("au départ : donnée, " + VUE), "le journal le dit")
	await _rouvrir()
	_verifier(_en_tout(VUE) == 1 and _en_tout(COMMUNE) == 0, "rouverte : pareil")
	await _rouvrir(_partie({VUE: 1}))
	_verifier(_en_tout(VUE) == 1 and _en_tout(COMMUNE) == 0 and not _au_journal("divine refusée"), "sa partie d'avant : la divine reste, rien d'autre n'arrive")
	_verifier(_joueur.equiper(VUE, VUE) and _joueur.tenir_la_longue_vue(true) and _scene.get_node("Player/VolMJ").permis, "elle le fait voler")
	_joueur.reinitialiser()
	await _rouvrir()
	_verifier(_en_tout(VUE) == 1 and _en_tout(COMMUNE) == 0, "héros recommencé : la divine, pas l'autre")
