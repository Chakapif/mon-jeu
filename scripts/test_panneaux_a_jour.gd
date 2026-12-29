extends SceneTree
## =============================================================================
## test_panneaux_a_jour.gd — Panneaux et barre suivent les données (issue 75)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_panneaux_a_jour.gd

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
	_verifier(_hud.etiquette_identite_profil.text.contains("Niveau 7"),
		"profil ouvert, niveau : « %s »" % _hud.etiquette_identite_profil.text)
	p.equipement.equiper_objet("arme", objet.id)
	await _images()
	_verifier(_equipement().contains(objet.nom),
		"profil ouvert, équipement : %s" % _equipement())

	# Le sac et le journal sont raccordés par le jeu : ils doivent le rester.
	_hud.bouton_sac.pressed.emit()
	joueur.inventaire.ajouter(objet.id, 3)
	await _images()
	_verifier(_cases_remplies() > 0, "sac ouvert, objets ajoutés : %d case(s)" % _cases_remplies())
	joueur.inventaire.retirer(objet.id, 3)
	await _images()
	_verifier(_cases_remplies() == 0, "sac ouvert, objets retirés : vide")

	_hud.bouton_journal.pressed.emit()
	var quete: Dictionary = Catalogue.lister_quetes()[0]
	joueur.quetes.accepter(quete["id"])
	await _images()
	_verifier(_textes(_hud.liste_quetes).contains(quete["titre"]),
		"journal ouvert, quête acceptée : %s" % _textes(_hud.liste_quetes))
	joueur.quetes.noter_mort(quete["objectif"]["cible"])
	await _images()
	_verifier(_textes(_hud.liste_quetes).contains(": 1 /"),
		"journal ouvert, quête avancée : %s" % _textes(_hud.liste_quetes))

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


# Les cases vides du sac n'ont pas d'info-bulle.
func _cases_remplies() -> int:
	return _hud.grille_objets.get_children().filter(func(c): return c.tooltip_text != "").size()


# Chaque ligne du profil : une icône puis son texte.
func _equipement() -> String:
	return " | ".join(_hud.liste_equipement_profil.get_children().map(
		func(e): return e.get_child(1).text))


func _textes(conteneur: Node) -> String:
	return " | ".join(conteneur.get_children().map(func(e): return e.text))


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
