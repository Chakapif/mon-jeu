extends "res://scripts/test_maison_attaquee.gd"
## =============================================================================
## test_meubles_maison.gd — L'armoire contre un mur, le lustre sous un toit, le brasero allumé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meubles_maison.gd
## Carte d'essai. La maison de test_maison_attaquee.gd : 4 sols, 7 murs, une porte au sud, 4 toits.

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
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(Catalogue.systeme_actif("meubles_maison"), "allumé sur la carte d'essai")
	await _ouvrir_scene("res://scenes/essai.tscn")
	_reperer()
	if not await _verifier_le_terrain():
		quit(1)
		return
	_attaque = _maison.attaque
	_porte = Plan.bord(_coin + Vector2i(0, 1), Vector2i.DOWN)
	_batir()
	await _tester_la_pose()
	await _tester_reprendre()
	await _tester_un_mur_casse()
	await _tester_relire()
	_auto.actif = false
	_scene.free()
	for carte: String in Cartes.CARTES:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(Catalogue.systeme_actif("meubles_maison") == (carte == "essai"), "%s : %s" % [carte, "allumé" if carte == "essai" else "éteint"])
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_les_regles() -> void:
	print("\n-- Les règles --")
	var a := Vector2i.ZERO
	var plan := _plan_de([a], [[a, Vector2i.LEFT]], [])
	_verifier(plan.refus("lustre", Plan.meuble(a, "lustre")) == "Il faut un toit au-dessus", "un lustre sans toit : non")
	_verifier(plan.refus("armoire", Plan.meuble(a)) == "" and plan.dos_au_mur(a, 0) == 1, "l'armoire se met dos au seul mur")
	_verifier(_plan_de([a], [], []).refus("armoire", Plan.meuble(a)) == "Il faut un mur derrière", "sans mur : non")
	plan.pieces[Plan.toit(a)] = {"piece": "toit", "tour": 0}
	plan.pieces[Plan.meuble(a)] = {"piece": "armoire", "tour": 1}
	plan.pieces[Plan.meuble(a, "lustre")] = {"piece": "lustre", "tour": 0}
	_verifier(plan.refus_de_reprendre(Plan.toit(a)) == "Reprends d'abord le lustre", "le toit ne s'enlève pas au-dessus du lustre")
	_verifier(plan.refus_de_reprendre(Plan.bord(a, Vector2i.LEFT)) != "", "ni le mur derrière l'armoire")
	var relu := Plan.new()
	_verifier(relu.lire(plan.vers_liste()) == 0 and relu.pieces == plan.pieces, "relu tel quel depuis la sauvegarde")
	_verifier(plan.casser(Plan.bord(a, Vector2i.LEFT)).size() == 4 and plan.pieces.size() == 1, "le mur cassé emporte le toit, le lustre et l'armoire")


func _tester_la_pose() -> void:
	print("\n-- Poser --")
	_se_placer()
	await _images(3)
	_sac.ajouter("buche", 7)
	_sac.ajouter("pierre", 7)
	_chantier.tour = 0
	var ou := Plan.meuble(_coin)
	_verifier(_chantier.poser("armoire", ou) and _chantier.poser("brasero", Plan.meuble(_coin + Vector2i(1, 1)))
		and _chantier.poser("lustre", Plan.meuble(_coin + Vector2i(1, 1), "lustre")), "les trois sont posés, le lustre au-dessus du brasero")
	_verifier(_sac.compter("buche") == 0 and _sac.compter("pierre") == 0, "payés : 7 bûches et 7 pierres")
	await _images(5)
	var armoire: Node3D = _maison._corps[ou]
	var tour: int = _maison.plan.pieces[ou]["tour"]
	_verifier(_maison.plan.pieces[Plan.bord(_coin, Plan.DOS[tour])]["piece"] == "mur", "l'armoire a un mur dans le dos (tour %d)" % tour)
	_verifier(absf(armoire.global_position.y - float(_maison.plan.niveau(Plan.sol(_coin)))) < 0.05, "elle est sur le plancher")
	_verifier_la_place("armoire", _coin)
	var brasero: Node3D = _maison._corps[Plan.meuble(_coin + Vector2i(1, 1))]
	_verifier(brasero.get_node("Lueur").visible and brasero.get_node("Flamme1/Langues").emitting, "le brasero brûle et éclaire")
	var lustre: Node3D = _maison._corps[Plan.meuble(_coin + Vector2i(1, 1), "lustre")]
	var bas: float = lustre.global_position.y - float(_maison.plan.niveau(Plan.sol(_coin)))
	_verifier(bas > 2.3, "le lustre pend au-dessus des têtes (%.2f m)" % bas)
	var haut: float = lustre.get_node("Tige").global_position.y + lustre.get_node("Tige").scale.y / 2.0 - _maison.plan.niveau(Plan.sol(_coin))
	_verifier(haut >= Maison.HAUT_TOIT - 0.25 and haut < Maison.HAUT_TOIT + 2.5, "sa tige va jusqu'au toit (%.2f m)" % haut)
	var nav := await _chemins_refaits()
	_joueur.global_position = _dedans() + Vector3(0.0, 0.0, Plan.CASE)
	_verifier(nav.mene_a(_au_sud(), _joueur.global_position), "les ennemis trouvent encore leur chemin dedans")
	_se_placer()
	await _images(3)
	_chantier.reglages["meubles_max"]["brasero"] = 1
	_sac.ajouter("buche", 1)
	_sac.ajouter("pierre", 3)
	_verifier(_chantier.refus("brasero", Plan.meuble(_coin + Vector2i(0, 1))) == "Maximum atteint : 1", "pas plus que le maximum")
	_sac.retirer("buche", 1)
	_sac.retirer("pierre", 3)


func _tester_reprendre() -> void:
	print("\n-- Reprendre --")
	var ou := Plan.meuble(_coin + Vector2i(1, 1), "lustre")
	_verifier(_maison.place_de(_maison._corps[ou]) == ou, "un clic sur le lustre le désigne, pas le brasero dessous")
	_verifier(not _chantier.reprendre(Plan.toit(_coin + Vector2i(1, 1))), "le toit reste tant que le lustre y pend")
	_verifier(_chantier.reprendre(ou) and _sac.compter("pierre") == 4, "le lustre repris, 4 pierres rendues")
	_verifier(_chantier.poser("lustre", ou), "et reposé")
	await _images(3)


func _tester_un_mur_casse() -> void:
	print("\n-- Le mur derrière l'armoire tombe --")
	_joueur.global_position = _dedans()
	await _images(3)
	var tour: int = _maison.plan.pieces[Plan.meuble(_coin)]["tour"]
	_verifier(_attaque.encaisser(Plan.bord(_coin, Plan.DOS[tour]), 1, Vector3.RIGHT), "une charge l'abat")
	await _images(5)
	_verifier(not _maison.plan.pieces.has(Plan.meuble(_coin)) and not _maison._corps.has(Plan.meuble(_coin)), "l'armoire tombe avec lui")
	_verifier(_maison.plan.pieces.has(Plan.meuble(_coin + Vector2i(1, 1), "lustre")), "le lustre, lui, tient encore")


func _tester_relire() -> void:
	print("\n-- Rechargé --")
	var avant: Dictionary = _maison.plan.pieces.duplicate(true)
	_scene.free()
	_auto.demarrer()
	await _ouvrir_scene("res://scenes/essai.tscn")
	_reperer()
	_verifier(_maison.plan.pieces == avant and _maison._corps.has(Plan.meuble(_coin + Vector2i(1, 1), "lustre")), "le brasero et le lustre sont là")
