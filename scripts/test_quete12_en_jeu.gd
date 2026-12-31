extends SceneTree
## =============================================================================
## test_quete12_en_jeu.gd — Quête 12, sur la vraie carte : ce qui reste debout après Morvan
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quete12_en_jeu.gd
## Morvan parti, ses portes sont là, et aucune ne mène à l'arène vide. Le mur se fend, dix pierres et un
## clic le referment. L'épée reçue passe à l'enclume. La partie est écrite et rouverte : les
## portes sont encore dans la cour. Le pont : revenir sans gagner ne compte pas, gagner compte (le
## duel lui-même : test_benkei). Un toit bâti pièce à pièce, un lit, puis la nuit, ses morts
## abattus. Et ce qu'on laisse ne retient rien. N'écrit que dans un fichier à lui.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const CHEMIN := "user://test_quete12_en_jeu.json"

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


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _d():
	return root.get_node("Histoire").deroulement


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _poser(x: float, z: float) -> void:
	var y := 40.0
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(x, 40.0, z), Vector3(x, -20.0, z))
	rayon.exclude = [_heros().get_rid()]
	var touche := _heros().get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		y = touche["position"].y
	_heros().velocity = Vector3.ZERO
	_heros().global_position = Vector3(x, y + 0.1, z)
	_heros().reset_physics_interpolation()


func _ouvrir() -> void:
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _secondes(3.0)
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	root.get_node("Joueur").personnage.immortel = true


func _portes() -> Node:
	return current_scene.get_node_or_null("PortailsDeMorvan")


# Entre par la porte [param id], comme en marchant : posé dedans.
func _passer_la_porte(id: String, monde: String) -> bool:
	if not await _jusqu_a(func() -> bool: return _portes() != null and _portes().portails.any(func(p: Dictionary) -> bool: return p["fiche"]["id"] == id), 20.0):
		return false
	var porte: Node3D = _portes().portails.filter(func(p: Dictionary) -> bool: return p["fiche"]["id"] == id)[0]["noeud"]
	_heros().global_position = porte.global_position + porte.global_basis.z * 4.0 + Vector3.UP * 0.2
	await _secondes(1.5)
	_heros().global_position = porte.global_position + Vector3.UP * 0.2
	return await _jusqu_a(func() -> bool: return PassageMonde.de(_heros()).nom == monde, 30.0)


func _rentrer() -> void:
	await _secondes(1.5)
	PassageMonde.de(_heros()).revenir(_heros())
	await _jusqu_a(func() -> bool: return not PassageMonde.de(_heros()).ailleurs(), 20.0)
	await _secondes(1.5)


func _lancer() -> void:
	print("=== Quête 12, en jeu ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	await _ouvrir()
	root.get_node("Histoire")._commande({"numero": "12"})
	_poser(66.5, -8.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "forge", 90.0), "Morvan parle, ouvre ses portes, s'en va : l'enclume (« %s »)" % _etape())
	await _verifier_les_places()
	await _l_enclume()
	await _le_pont()
	await _le_mur()
	await _le_labyrinthe()
	await _la_clairiere()
	await _le_toit_et_la_nuit()
	await _ce_qu_on_laisse()
	await _en_continuant_sa_route()
	_parties_d_avant()
	root.get_node("Sauvegarde").actif = false
	DirAccess.remove_absolute(CHEMIN)
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Toutes dans la cour, entre les murs.
func _verifier_les_places() -> void:
	await _jusqu_a(func() -> bool: return _portes() != null and _portes().portails.size() >= 3, 20.0)
	var ou := {}
	for p: Dictionary in _portes().portails:
		ou[p["fiche"]["id"]] = p["noeud"].global_position.round()
	var dehors := ou.keys().filter(func(id: String) -> bool: return ou[id].x < 62.0 or ou[id].x > 118.0 or absf(ou[id].z) > 28.0)
	_verifier(dehors.is_empty(), "les portes sont entre les murs, dehors : %s (%s)" % [dehors, ou])
	_verifier(ou.keys() == ["benkei", "garlon", "talos"], "trois portes, aucune vers l'arène vide (%s)" % [ou.keys()])


func _le_mur() -> void:
	print("\n-- Le mur --")
	_poser(86.0, 26.0)
	await _secondes(1.5)
	var chateau := get_first_node_in_group("chateau_cassable")
	var mur: Node = chateau.murs["Mur_Sud_1"]
	_verifier(mur.coups_a_refaire(1) > 0, "il est fendu (%s)" % [mur.etat()])
	var sac: Inventaire = root.get_node("Joueur").inventaire
	_verifier(sac.compter("pioche") >= 1, "Isaure a donné la pioche")
	sac.ajouter("pierre", 10)
	var places := mur.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("raison_du_refus") and int(n.quoi["combien"].call()) > 0)
	_verifier(not places.is_empty() and places[0].a_portee() and places[0].clic_droit(), "un clic au pied du mur le répare")
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "labyrinthe", 30.0), "refermé : le labyrinthe (« %s »)" % _etape())


func _l_enclume() -> void:
	print("\n-- L'enclume --")
	_poser(87.4, 25.5)
	await _secondes(1.5)
	var joueur := root.get_node("Joueur")
	var epees: Array = joueur.inventaire.vers_dictionnaire().keys().filter(func(c: String) -> bool: return c.begins_with("epee_deux_mains"))
	_verifier(not epees.is_empty(), "l'épée à deux mains est dans le sac")
	if epees.is_empty():
		_d().finir_etape("forge")
		return
	joueur.equiper("arme", epees[0])
	var enclume: Node = current_scene.find_child("EnclumeDuForgeron", true, false)
	_verifier(enclume.forgeron.refus("arme") == "", "de quoi la retremper est là aussi (%s)" % enclume.forgeron.refus("arme"))
	enclume.forgeron.forger("arme", enclume.global_position)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "sabres", 30.0), "forgée : %s (« %s »)" % [joueur.personnage.equipement.obtenir("arme"), _etape()])


func _le_pont() -> void:
	print("\n-- Le pont, partie rouverte --")
	_poser(66.5, -8.0)
	await _secondes(1.0)
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "la partie s'écrit")
	await _ouvrir()
	_verifier(_etape() == "sabres", "rouverte : la même étape (« %s »)" % _etape())
	_poser(66.5, -8.0)
	await _verifier_les_places()
	_verifier(await _passer_la_porte("benkei", "pont_des_sabres"), "les portes sont encore dans la cour, celle du pont s'ouvre")
	await _rentrer()
	_verifier(_etape() == "sabres", "revenu sans gagner : rien n'est compté")
	_verifier(await _passer_la_porte("benkei", "pont_des_sabres"), "la porte est restée ouverte")
	# Comme au vrai réveil de Benkei : son duel est un essai, il rend en partant la partie d'avant.
	_verifier(PassageMonde.de(_heros()).monde.combat.essai.commencer(), "le duel commence, en essai")
	root.get_node("Debug").noter("benkei", "vaincu, mort debout ; pour l'essai")
	_verifier(_etape() == "sabres", "gagné : il reste à revenir")
	await _rentrer()
	_verifier(_etape() == "breche", "revenu : le mur s'est fendu (« %s »)" % _etape())


# Le duel lui-même : test_talos. Ici, la porte, la victoire et le retour.
func _le_labyrinthe() -> void:
	print("\n-- Le labyrinthe --")
	_poser(66.5, -8.0)
	_verifier(await _passer_la_porte("talos", "labyrinthe"), "la porte du labyrinthe s'ouvre dans la cour")
	_verifier(PassageMonde.de(_heros()).monde.combat.essai.commencer(), "le duel commence, en essai")
	root.get_node("Debug").noter("talos", "vaincu, face contre le parvis ; pour l'essai")
	_verifier(_etape() == "labyrinthe", "gagné : il reste à revenir")
	_lignes.clear()
	await _rentrer()
	_verifier(not _lignes.any(func(l: String) -> bool: return "sans avoir gagné" in l), "revenu gagnant, pas « laissé »")
	_verifier(_etape() == "clairiere", "revenu : une porte reste à passer (« %s »)" % _etape())
	_verifier(_lignes.any(func(l: String) -> bool: return "dit : isaure" in l and "dernière porte" in l), "Isaure dit pourquoi")


# Le duel lui-même : test_garlon. Ici, le repère, la porte, la partie rouverte, la victoire et le retour.
func _la_clairiere() -> void:
	print("\n-- La clairière, partie rouverte au milieu --")
	_poser(66.5, -8.0)
	await _secondes(1.0)
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "la partie s'écrit")
	await _ouvrir()
	_verifier(_etape() == "clairiere", "rouverte : la même étape (« %s »)" % _etape())
	_poser(66.5, -8.0)
	await _jusqu_a(func() -> bool: return _portes() != null and _portes().portails.size() >= 3, 20.0)
	await _secondes(1.0)
	var porte: Node3D = _portes().portails.filter(func(p: Dictionary) -> bool: return p["fiche"]["id"] == "garlon")[0]["noeud"]
	var but := get_first_node_in_group("but_histoire") as Node3D
	_verifier(but != null and but.global_position.distance_to(porte.global_position) < 0.5, "le repère est sur sa porte (%s, porte en %s)" % [but.global_position if but != null else null, porte.global_position])
	_verifier(await _passer_la_porte("garlon", "clairiere"), "sa porte s'ouvre")
	await _rentrer()
	_verifier(_etape() == "clairiere", "revenu sans gagner : rien n'est compté, la porte reste ouverte")
	_verifier(await _passer_la_porte("garlon", "clairiere"), "il y retourne")
	PassageMonde.de(_heros()).monde.combat._mourir()
	_verifier(_etape() == "clairiere", "gagné : il reste à revenir")
	await _rentrer()
	_verifier(_etape() == "maison", "revenu : un toit (« %s »)" % _etape())


# Une partie écrite quand la quête 12 avait neuf étapes, avec l'arène (rang 2) et sans la clairière :
# elle retient un rang.
func _parties_d_avant() -> void:
	print("\n-- Des parties d'avant la clairière --")
	var quetes = root.get_node("Joueur").quetes
	for cas: Array in [[0, "cour"], [1, "visiteur"], [2, "forge"], [3, "forge"], [4, "sabres"], [5, "breche"], [6, "labyrinthe"], [7, "maison"], [8, "nuit"]]:
		root.get_node("Histoire")._commande({"numero": "12"})
		var etat: EtatQuete = quetes.enregistrer_quete(_d().id_etat(_d().quete_en_cours()), 9)
		etat.commencer()
		etat.etape_actuelle = cas[0]
		_verifier(_etape() == cas[1], "au rang %d sur 9 : « %s », ni en arrière ni plus loin (« %s »)" % [cas[0], cas[1], _etape()])
		if cas[1] == "labyrinthe":
			_d().finir_etape("labyrinthe")
			_verifier(_etape() == "clairiere", "pas encore passée, la clairière vient (« %s »)" % _etape())
		if cas[1] == "maison":
			var journal: String = str(root.get_node("Histoire/EcranHistoire").lignes_du_journal()[0]["description"])
			_verifier("labyrinthe" in journal and not "clairière" in journal and not "retirée" in journal, "le journal ne coche que ce qu'il a fait (« %s »)" % journal.replace("\n", " / "))
			_d().finir_etape("maison")
			_verifier(_etape() == "nuit", "après le toit, la nuit vient toujours (« %s »)" % _etape())
	_d().finir_etape("nuit")
	_verifier(int(_d().quete_en_cours().get("numero", 0)) == 13, "puis la 13")


func _le_toit_et_la_nuit() -> void:
	print("\n-- Le toit, la nuit --")
	var la: Array = _d().etape_en_cours()["lieu"]
	_poser(la[0], la[2])
	await _secondes(1.5)
	var sac: Inventaire = root.get_node("Joueur").inventaire
	print("   dans le sac : %d bûches, %d pierres" % [sac.compter("buche"), sac.compter("pierre")])
	var chantier: Node = current_scene.find_child("Construction", true, false)
	chantier.tour = 0
	var pose := false
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var case: Vector2i = Plan.case_de(Vector3(la[0] + dx * 3.0, 0.0, la[2] + dz * 3.0))
			if not pose and chantier.refus("sol", Plan.sol(case)) == "":
				_heros().global_position.x = Plan.centre(Plan.sol(case)).x + 4.0
				await physics_frame
				pose = chantier.poser("sol", Plan.sol(case))
				if pose:
					_verifier(_etape() == "maison", "un plancher ne suffit pas")
					_verifier(chantier.poser("lit", Vector3i(case.x, case.y, Plan.MEUBLE)), "le lit se pose dessus")
	_verifier(pose, "on bâtit là où mène le repère")
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "nuit", 10.0), "le lit posé, la nuit vient (« %s »)" % _etape())
	var morts := func() -> Array: return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.name.begins_with("NuitAuToit") and e.est_vivant())
	_verifier(await _jusqu_a(func() -> bool: return morts.call().size() == 5, 40.0), "cinq morts viennent (%d)" % morts.call().size())
	_verifier(_etape() == "nuit", "tant qu'ils sont debout, la nuit dure")
	_verifier(morts.call().all(func(e: Node) -> bool: return e.has_meta("poste_bulle")), "abattus, ils ne reviendront pas")
	for e: Node in morts.call():
		e.coup_subi = Callable()
		e.subir_degats(e.personnage.obtenir_pv())
	_verifier(await _jusqu_a(func() -> bool: return int(_d().quete_en_cours().get("numero", 0)) == 13, 20.0), "abattus : la quête finit, la 13 commence")
	_verifier(_lignes.any(func(l: String) -> bool: return "Le toit tient encore" in l), "la dernière phrase parle du toit")


# Le mur, l'enclume et le toit laissés : chacun se paye, aucun ne retient.
func _ce_qu_on_laisse() -> void:
	print("\n-- Ce qu'on laisse --")
	root.get_node("Sauvegarde").compte.erase("maison")
	root.get_node("Histoire")._commande({"numero": "12"})
	for etape: String in ["cour", "visiteur"]:
		_d().finir_etape(etape)
	_poser(66.5, -8.0)
	for etape: String in ["forge", "sabres", "breche"]:
		_d().finir_etape(etape)
	_verifier(await _passer_la_porte("talos", "labyrinthe"), "le labyrinthe, une autre fois")
	await _rentrer()
	_verifier(_etape() == "clairiere" and _lignes.any(func(l: String) -> bool: return "on marche encore" in l), "revenu sans gagner : laissé, l'histoire continue (« %s »)" % _etape())
	root.get_node("Histoire")._commande({"numero": "12"})
	for etape: String in ["cour", "visiteur"]:
		_d().finir_etape(etape)
	for etape: String in ["forge", "breche", "maison"]:
		for avant: String in {"breche": ["sabres"], "maison": ["labyrinthe", "clairiere"]}.get(etape, []):
			_d().finir_etape(avant)
		var lieu: Array = _d().etape_en_cours()["lieu"]
		_poser(lieu[0], lieu[2])
		var temps := 920.0 if etape == "maison" else 320.0
		_verifier(await _jusqu_a(func() -> bool: return _etape() != etape, temps), "« %s » laissée : l'histoire continue (« %s »)" % [etape, _etape()])


func _reprendre_a(etape: String) -> void:
	root.get_node("Sauvegarde").compte.erase("maison")
	var chantier: Node = current_scene.find_child("Construction", true, false)
	chantier.maison.plan.lire([])  # rien de bâti
	chantier.maison.redessiner()
	root.get_node("Histoire")._commande({"numero": "12"})
	for garde in 12:
		if _etape() == etape:
			break
		_d().finir_etape(_etape())
	await _secondes(1.5)


# Personne n'attend sur place : la porte de la suite laisse l'enclume et le mur, parler à celle de la
# suite laisse le toit. Ce qui est commencé reste, partie rouverte comprise ; le toit se bâtit plus tard.
func _en_continuant_sa_route() -> void:
	print("\n-- En continuant sa route --")
	var joueur := root.get_node("Joueur")
	await _reprendre_a("forge")
	_verifier(await _passer_la_porte("benkei", "pont_des_sabres"), "l'enclume laissée là, la porte du pont")
	_verifier(_etape() == "sabres" and _lignes.any(func(l: String) -> bool: return "Un pont. Des lames" in l), "elle laisse l'enclume, et le pont est dit (« %s »)" % _etape())
	_verifier(PassageMonde.de(_heros()).monde.combat.essai.commencer(), "le duel commence, en essai")
	root.get_node("Debug").noter("benkei", "vaincu, mort debout ; pour l'essai")
	await _rentrer()
	_verifier(_etape() == "breche", "gagné, revenu : le mur (« %s »)" % _etape())

	# Le mur : de la pierre en poche, parti en chercher d'autre, la partie rouverte au loin.
	_poser(86.0, 26.0)
	await _secondes(1.5)
	var mur: Node = get_first_node_in_group("chateau_cassable").murs["Mur_Sud_1"]
	var fendu: int = mur.coups_a_refaire(1)
	if joueur.inventaire.compter("pierre") > 0:
		joueur.inventaire.retirer("pierre", joueur.inventaire.compter("pierre"))
	joueur.inventaire.ajouter("pierre", 4)
	_poser(62.0, -10.0)
	await _secondes(2.0)
	_poser(20.0, 60.0)
	await _secondes(2.0)
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "parti chercher de la pierre, la partie s'écrit")
	await _ouvrir()
	mur = get_first_node_in_group("chateau_cassable").murs["Mur_Sud_1"]
	_verifier(_etape() == "breche" and joueur.inventaire.compter("pierre") == 4 and fendu > 0 and mur.coups_a_refaire(1) == fendu,
		"rouverte : la même étape, ses 4 pierres, le mur comme il l'a laissé (« %s », %d, %d)" % [_etape(), joueur.inventaire.compter("pierre"), mur.coups_a_refaire(1)])
	_poser(66.5, -8.0)
	_verifier(await _passer_la_porte("talos", "labyrinthe"), "le mur laissé là, la porte du labyrinthe")
	_verifier(_etape() == "labyrinthe", "elle laisse le mur (« %s »)" % _etape())
	await _rentrer()
	_verifier(_etape() == "clairiere", "revenu : la dernière porte (« %s »)" % _etape())
	_d().finir_etape("clairiere")
	mur = get_first_node_in_group("chateau_cassable").murs["Mur_Sud_1"]
	joueur.inventaire.ajouter("pierre", 10)
	_poser(86.0, 26.0)
	await _secondes(1.0)
	var places := mur.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("raison_du_refus") and int(n.quoi["combien"].call()) > 0)
	_verifier(not places.is_empty() and places[0].clic_droit() and await _jusqu_a(func() -> bool: return mur.coups_a_refaire(1) == 0, 15.0),
		"laissé, le mur se referme encore")

	# Le toit : un plancher, parti chercher du bois, la partie rouverte ; puis laissé, fini plus tard.
	var la: Array = _d().etape_en_cours()["lieu"]
	_poser(la[0], la[2])
	await _secondes(1.5)
	joueur.inventaire.ajouter("buche", 20)
	joueur.inventaire.ajouter("pierre", 20)
	var place: Variant = await _un_plancher(la)
	_verifier(place != null, "un plancher est posé")
	if place == null:
		return
	_poser(-34.0, 150.0)
	await _secondes(2.0)
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "parti chercher du bois, la partie s'écrit")
	await _ouvrir()
	_verifier(_etape() == "maison" and root.get_node("Sauvegarde").compte["maison"].size() == 1, "rouverte : le plancher est là, le toit attend (« %s »)" % _etape())
	_lignes.clear()
	_verifier(root.get_node("Histoire").replique("pnj_enchanteresse") != "" and _etape() == "nuit", "parler à celle de la suite : le toit est laissé (« %s »)" % _etape())
	_verifier(not _lignes.any(func(l: String) -> bool: return "Tu n'as pas de toit" in l),
		"on ne lui dit pas qu'il n'a rien bâti")
	_poser(la[0], la[2])
	await _secondes(1.0)
	var chantier: Node = current_scene.find_child("Construction", true, false)
	_heros().global_position.x = Plan.centre(Plan.sol(Vector2i(place[0], place[1]))).x + 4.0
	await physics_frame
	_verifier(chantier.poser("lit", Vector3i(place[0], place[1], Plan.MEUBLE)), "pendant la nuit, sans l'étape, le lit se pose")
	var morts := func() -> Array: return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.name.begins_with("NuitAuToit") and e.est_vivant())
	_verifier(await _jusqu_a(func() -> bool: return morts.call().size() == 5, 40.0), "la nuit vient quand même (%d)" % morts.call().size())
	_lignes.clear()
	for e: Node in morts.call():
		e.coup_subi = Callable()
		e.subir_degats(e.personnage.obtenir_pv())
	_verifier(await _jusqu_a(func() -> bool: return int(_d().quete_en_cours().get("numero", 0)) == 13, 20.0), "abattus : la 13 commence")
	_verifier(_lignes.any(func(l: String) -> bool: return "Le toit tient encore" in l), "fini pendant la nuit, le toit compte")

	# Laissé sans rien bâtir, la quête finie : on bâtit encore, au même endroit, sans quête.
	await _reprendre_a("maison")
	root.get_node("Histoire").replique("pnj_enchanteresse")
	_d().finir_etape("nuit")
	_verifier(int(_d().quete_en_cours().get("numero", 0)) == 13, "la quête est finie, sans toit")
	_poser(la[0], la[2])
	await _secondes(1.5)
	joueur.inventaire.ajouter("buche", 20)
	joueur.inventaire.ajouter("pierre", 20)
	place = await _un_plancher(la)
	_verifier(place != null and current_scene.find_child("Construction", true, false).poser("lit", Vector3i(place[0], place[1], Plan.MEUBLE)),
		"plus tard, sans quête : un plancher et un lit, au même endroit")


# Un plancher près du repère : sa case [x, z], null si rien ne se pose.
func _un_plancher(la: Array) -> Variant:
	var chantier: Node = current_scene.find_child("Construction", true, false)
	chantier.tour = 0
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var case: Vector2i = Plan.case_de(Vector3(la[0] + dx * 3.0, 0.0, la[2] + dz * 3.0))
			if chantier.refus("sol", Plan.sol(case)) == "":
				_heros().global_position.x = Plan.centre(Plan.sol(case)).x + 4.0
				await physics_frame
				if chantier.poser("sol", Plan.sol(case)):
					return [case.x, case.y]
	return null
