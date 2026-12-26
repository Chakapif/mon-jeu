extends SceneTree
## =============================================================================
## test_panneaux_a_jour.gd — Panneaux et barre suivent les données (issue 75)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_panneaux_a_jour.gd

var _echecs := 0
var _hud: CanvasLayer


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des panneaux à jour ===")
	var joueur: Node = root.get_node("Joueur")
	var p: Personnage = joueur.personnage
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images()
	_hud = scene.get_node("Hud")
	var objet: Dictionary = Catalogue.lister_objets()[0]

	_hud.bouton_profil.pressed.emit()
	p.definir_pv(p.obtenir_pv_max() - 60)
	p.definir_mana(p.obtenir_mana_max() - 10)
	await _images()
	var stats: String = _hud.etiquette_stats_profil.text
	_verifier(stats.contains("PV : %d /" % p.obtenir_pv()) and stats.contains("Mana : %d /" % p.obtenir_mana()),
		"profil ouvert, PV et mana : « %s »" % stats)
	p.definir_niveau(7)
	await _images()
	_verifier(_hud.etiquette_identite_profil.text.ends_with("Niveau 7"),
		"profil ouvert, niveau : « %s »" % _hud.etiquette_identite_profil.text)
	p.equipement.equiper_objet("arme", objet.id)
	await _images()
	_verifier(_textes(_hud.liste_equipement_profil).contains(objet.nom),
		"profil ouvert, équipement : %s" % _textes(_hud.liste_equipement_profil))

	_hud.bouton_sac.pressed.emit()
	joueur.inventaire.ajouter(objet.id, 3)
	await _images()
	_verifier(_hud.grille_objets.get_child_count() == 1,
		"sac ouvert, 3 objets ajoutés : %d case" % _hud.grille_objets.get_child_count())
	joueur.inventaire.retirer(objet.id, 3)
	await _images()
	_verifier(_hud.grille_objets.get_child_count() == 0, "sac ouvert, objets retirés : vide")

	_hud.bouton_journal.pressed.emit()
	var quete: EtatQuete = joueur.quetes.enregistrer_quete("essai")
	await _images()
	_verifier(_textes(_hud.liste_quetes).contains("essai"),
		"journal ouvert, nouvelle quête : %s" % _textes(_hud.liste_quetes))
	quete.commencer()
	await _images()
	_verifier(_textes(_hud.liste_quetes).contains("en cours"),
		"journal ouvert, quête commencée : %s" % _textes(_hud.liste_quetes))
	quete.avancer_etape()
	await _images()
	_verifier(_textes(_hud.liste_quetes).contains("terminée"),
		"journal ouvert, quête finie : %s" % _textes(_hud.liste_quetes))

	# Une barre chargée dans un autre ordre : la case dit ce que sa touche lance.
	var donnees: Dictionary = p.sorts.vers_dictionnaire()
	donnees["barre"] = ["dash", "coup_rapide", "lancer_poignards", "coup_puissant"]
	p.sorts.charger_dictionnaire(donnees)
	await _images()
	var noms: Array = _hud.emplacements_sorts.map(func(c): return c.sort_actuel.get("nom", ""))
	var attendus: Array = donnees["barre"].map(func(id): return Catalogue.obtenir_capacite(id)["nom"])
	# Les cases au-delà de cette liste sont vides.
	while attendus.size() < noms.size():
		attendus.append("")
	_verifier(noms == attendus, "barre rechargée : %s" % [noms])
	p.sorts.retirer_de_la_barre(0)
	await _images()
	_verifier(_hud.emplacements_sorts[0].sort_actuel.is_empty(), "case retirée : vide")

	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images() -> void:
	for i in 3:
		await process_frame


func _textes(conteneur: Node) -> String:
	return " | ".join(conteneur.get_children().map(func(e): return e.text))


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
