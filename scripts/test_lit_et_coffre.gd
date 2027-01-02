extends "res://scripts/test_maison_attaquee.gd"
## =============================================================================
## test_lit_et_coffre.gd — Un lit d'où l'on repart, un coffre qu'il faut défendre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lit_et_coffre.gd
## Carte d'essai, « maison_attaquee » et « lit_et_coffre » allumés. La maison de
## test_maison_attaquee.gd, avec un lit au nord-est et un coffre au nord-ouest.

const OBJET := "pierre"

var _auto: Node


func _lancer() -> void:
	await process_frame
	_tester_les_regles()
	_auto = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	_auto.chemin = CHEMIN
	_auto.demarrer()
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(Catalogue.systeme_actif("lit_et_coffre") and Catalogue.systeme_actif("maison_attaquee"), "allumé sur la carte d'essai")
	Catalogue.forcer_systeme("lit_et_coffre", false)
	Catalogue.forcer_systeme("meubles_maison", false)
	await _ouvrir_scene("res://scenes/essai.tscn")
	_verifier(_scene.get_node("Construction")._pieces.size() == 4, "éteint : quatre pièces, ni lit ni coffre")
	_scene.free()
	_auto.demarrer()
	Catalogue.forcer_systeme("lit_et_coffre", true)
	await _ouvrir_scene("res://scenes/essai.tscn")
	_prendre_la_carte()
	await _images(30)  # en s'ouvrant, la carte pose le héros au départ : après seulement, l'essai le place
	if not await _verifier_le_terrain():
		quit(1)
		return
	_porte = Plan.bord(_coin + Vector2i(0, 1), Vector2i.DOWN)
	_batir()
	await _tester_les_meubles()
	_tester_le_meme_contenu()
	await _tester_qui_va_au_coffre()
	await _tester_le_coffre_detruit()
	await _tester_dormir_chez_soi()
	await _tester_la_mort_et_le_lit()
	_auto.actif = false
	_scene.free()
	await _tester_ailleurs()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _prendre_la_carte() -> void:
	_reperer()
	_attaque = _maison.attaque
	root.get_node("Joueur").personnage.invulnerable = true


# --- Les règles, sans la carte ----------------------------------------------------------

func _tester_les_regles() -> void:
	print("\n-- Un lit, un coffre --")
	var a := Vector2i.ZERO
	var b := Vector2i(1, 0)
	var plan := _plan_de([a, b])
	_verifier(plan.refus("lit", Plan.meuble(Vector2i(5, 5))).contains("sol en dessous"), "un lit sans sol : non")
	_verifier(plan.refus("lit", Plan.meuble(a)) == "", "sur un sol : oui")
	plan.pieces[Plan.meuble(a)] = {"piece": "lit", "tour": 1}
	_verifier(plan.refus("lit", Plan.meuble(b)).contains("déjà un lit") and plan.refus("coffre", Plan.meuble(b)) == "",
		"un seul lit, mais un coffre à côté")
	_verifier(plan.refus("coffre", Plan.meuble(a)) != "", "pas deux meubles sur la même case")
	_verifier(plan.refus_de_reprendre(Plan.sol(a)) == "Reprends d'abord le lit", "le sol ne s'enlève pas sous le lit")
	var relu := Plan.new()
	_verifier(relu.lire(plan.vers_liste()) == 0 and relu.pieces == plan.pieces, "relu tel quel depuis la sauvegarde")


# --- Sur la carte ---------------------------------------------------------------------------

func _tester_les_meubles() -> void:
	print("\n-- Poser les meubles --")
	_joueur.global_position = _au_sol(_centre() + Vector3(0.0, 0.0, Plan.CASE + 3.0))
	await _images(3)
	_sac.ajouter("buche", 8)
	_sac.ajouter("pierre", 2)
	await _touche(KEY_H)
	await _touche(KEY_5)
	_verifier(_chantier.piece == "lit", "la touche 5 choisit le lit")
	await _touche(KEY_6)
	_verifier(_chantier.piece == "coffre", "la touche 6 choisit le coffre")
	_verifier(_chantier.poser("lit", Plan.meuble(_coin + Vector2i(1, 0))) and _chantier.poser("coffre", Plan.meuble(_coin)),
		"un lit et un coffre posés")
	var tissus: Array = _maison._corps[Plan.meuble(_coin + Vector2i(1, 0))].find_children("Couverture", "MeshInstance3D", true, false)
	_verifier(tissus.size() == 1 and range(tissus[0].mesh.get_surface_count()).all(func(i: int) -> bool:
		return tissus[0].get_surface_override_material(i).albedo_texture != null), "une couverture de laine sur le lit")
	_verifier(_sac.compter("buche") == 0 and _sac.compter("pierre") == 0, "payés : 8 bûches et 2 pierres")
	await _touche(KEY_H)
	await _images(5)
	var coffre: Node3D = _maison._corps[Plan.meuble(_coin)]
	_verifier(absf(coffre.global_position.y - float(_maison.plan.niveau(Plan.sol(_coin)))) < 0.05, "le coffre est posé sur le plancher")
	_verifier_la_place("coffre", _coin)
	coffre._bouger_le_couvercle(true)
	await _secondes(0.6)
	_verifier(coffre._couvercle.rotation_degrees.x < -50.0, "il s'ouvre (%.0f degrés)" % coffre._couvercle.rotation_degrees.x)
	_verifier_la_place("coffre ouvert", _coin)
	coffre._bouger_le_couvercle(false)
	_verifier_la_place("lit", _coin + Vector2i(1, 0))
	var nav := await _chemins_refaits()
	_joueur.global_position = _dedans() + Vector3(0.0, 0.0, Plan.CASE)
	_verifier(nav.mene_a(_au_sud(), _joueur.global_position), "les ennemis trouvent encore leur chemin dedans")


# Dans la maison, côté porte : le coffre est au nord-ouest, le lit au nord-est.
func _dedans() -> Vector3:
	return Plan.centre(Plan.sol(_coin + Vector2i(1, 1))) + Vector3.UP * (_maison.plan.niveau(Plan.sol(_coin)) + 0.1)


# Un seul contenu pour les deux coffres : rien ne se perd, rien ne se dédouble.
func _tester_le_meme_contenu() -> void:
	print("\n-- Le coffre du château et celui de la maison --")
	_auto.coffre.vider()
	_auto.coffre.ajouter(OBJET, 5)
	var ici: Node = _maison._corps[Plan.meuble(_coin)]
	var la_bas: Node = _scene.get_node("Essais/CoffrePersonnel")
	_verifier(ici.scene_file_path == la_bas.scene_file_path and _auto.coffre.compter(OBJET) == 5, "le même coffre, cinq pierres dedans")
	_verifier(_auto.coffre.retirer(OBJET, 2) and _auto.coffre.compter(OBJET) == 3, "deux de prises : il en reste trois, aux deux endroits")
	_verifier(JSON.stringify(_auto.coffre.cases()).contains(OBJET), "ce que la sauvegarde écrit les contient")
	_auto.coffre.vider()


func _tester_qui_va_au_coffre() -> void:
	print("\n-- Qui s'en prend au coffre --")
	_joueur.global_position = _dedans()
	var pres: Vector3 = Plan.centre(Plan.sol(_coin + Vector2i(0, 1))) + Vector3.UP * (_maison.plan.niveau(Plan.sol(_coin)) + 0.1)
	var un := await _squelette(pres)
	await _secondes(1.0)
	_verifier(un.marche == null, "seul, il reste sur le héros")
	var abandon: float = un.distance_abandon
	var deux := await _squelette(pres + Vector3(0.8, 0.0, 0.0))
	await _secondes(1.0)
	var envoyes := [un, deux].filter(func(e: Node3D) -> bool: return e.marche != null)
	_verifier(envoyes.size() == 1, "à deux, un seul va au coffre")
	var cible: Node3D = _attaque._garde.cible
	var temps := 0.0
	while cible.pv == cible.pv_max and temps < 10.0:
		await _images(3)
		temps += 0.05
	_verifier(temps < 10.0, "il le frappe (%.1f s)" % temps)
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("[maison] le coffre est attaqué")), "le journal le dit")
	_verifier(not _chantier.reprendre(Plan.meuble(_coin)) and _maison.plan.pieces.has(Plan.meuble(_coin)),
		"attaqué, il ne se reprend pas dans le sac")
	envoyes[0].subir_degats(1)
	await _images(5)
	_verifier(envoyes[0].marche != null and envoyes[0].marche.en_poursuite(), "un coup du héros le détourne du coffre")
	_joueur.global_position = _au_sol(_centre() + Vector3(30.0, 0.0, 0.0))
	await _secondes(1.0)
	_verifier(envoyes[0].marche == null and envoyes[0].distance_abandon == abandon, "le héros parti, il laisse le coffre et redevient un ennemi ordinaire")
	un.free()
	deux.free()
	await _secondes(float(_attaque.reglages["coffre"]["se_refait_s"]) + 0.5)
	_verifier(cible.pv == cible.pv_max, "laissé tranquille, il se répare seul")


func _tester_le_coffre_detruit() -> void:
	print("\n-- Le coffre détruit --")
	_auto.coffre.ajouter(OBJET, 3)
	var maison: Array = _auto.compte["maison"]
	_verifier(_auto.coffre.compter(OBJET) == 3 and maison.any(func(p: Dictionary) -> bool: return p["piece"] == "coffre"), "trois pierres dedans")
	_attaque._garde.cible.recevoir(100000, null)
	await _images(5)
	_verifier(not _maison.plan.pieces.has(Plan.meuble(_coin)) and _maison.plan.place_du_meuble("lit") != null, "il n'est plus là, le lit si")
	_verifier(_auto.coffre.compter(OBJET) == 3, "ce qu'il contenait est gardé")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("le coffre est détruit, 1 case")), "le journal le dit")
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_verifier(not JSON.stringify(ecrit).contains("\"piece\":\"coffre\""), "c'est écrit tout de suite : couper le jeu n'y change rien")


func _tester_dormir_chez_soi() -> void:
	print("\n-- Dormir dans sa maison --")
	var lit: Node3D = _maison._corps[Plan.meuble(_coin + Vector2i(1, 0))]
	var perso: Personnage = root.get_node("Joueur").personnage
	_joueur.global_position = lit.lever() + Vector3.UP * 0.1
	perso.definir_pv(maxi(perso.obtenir_pv_max() / 10, 1))
	perso.definir_mana(0)
	await _images(20)
	lit._sans_danger = 100.0  # l'attente au calme : test_lit_de_repos.gd
	_joueur.get_node("Regeneration")._temps_calme = 100.0
	_verifier(lit.a_portee() and lit.refus() == "" and lit.clic_droit(), "le clic est pris (%s)" % lit.refus())
	await _images(5)
	_verifier(lit.etat == Maison.Lit.Etat.REPOS, "il s'allonge")
	await _secondes(8.5)
	_verifier(perso.obtenir_pv() == perso.obtenir_pv_max() and perso.obtenir_mana() == perso.obtenir_mana_max(), "vie et mana pleines")
	_verifier(lit.etat == Maison.Lit.Etat.LIBRE and _joueur.is_physics_processing(), "il se relève tout seul")
	var loin := 0.0
	for touche: String in ["avancer", "reculer", "pas_gauche", "pas_droite"]:  # un mur peut fermer un côté
		var ici := _joueur.global_position
		Input.action_press(touche)
		await _images(20)
		Input.action_release(touche)
		loin = maxf(loin, _joueur.global_position.distance_to(ici))
		await _images(10)
	_verifier(loin > 0.8 and _joueur.is_on_floor(), "et repart en marchant (%.1f m)" % loin)


func _tester_la_mort_et_le_lit() -> void:
	print("\n-- Après la mort --")
	var lit: Node3D = _maison._corps[Plan.meuble(_coin + Vector2i(1, 0))]
	var retour: Node = _joueur.get_node("RetourAuSpawn")
	_verifier(_auto.position_valide(_joueur, lit.lever()), "il y a la place de se lever")
	_verifier(retour._point_de_depart().is_equal_approx(_auto.ou_se_relever(_scene.get_node("SpawnPoint").global_position))
		and not retour._point_de_depart().is_equal_approx(lit.lever()), "la règle du jeu : une mort ramène au château, même avec un lit")
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)  # la règle d'avant, où l'on repart du lit
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	_verifier(retour._point_de_depart().is_equal_approx(lit.lever()), "on repart du lit")
	_verifier(Maison.Lit.pour_repartir(_joueur).is_equal_approx(lit.lever()), "sans y avoir dormi : c'est le lit de sa maison")
	var lever: Vector3 = lit.lever()
	_verifier(_auto.perdre_la_partie(retour._point_de_depart()), "la partie est perdue")
	_scene.free()
	_auto.demarrer()
	await _ouvrir_scene("res://scenes/essai.tscn")
	_prendre_la_carte()
	await _images(10)
	_verifier(_joueur.global_position.distance_to(lever) < 1.0, "la partie suivante commence à côté du lit")
	_se_placer()
	await _images(3)
	_verifier(_chantier.reprendre(Plan.meuble(_coin + Vector2i(1, 0))), "le lit repris")
	retour = _joueur.get_node("RetourAuSpawn")
	_verifier(retour._point_de_depart().is_equal_approx(_scene.get_node("SpawnPoint").global_position), "sans lit, on repart du départ")


func _tester_ailleurs() -> void:
	print("\n-- Les autres cartes --")
	Catalogue.revenir_aux_differences()
	for carte: String in Cartes.CARTES:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier_le_systeme("lit_et_coffre", carte)
	await process_frame
