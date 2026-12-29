extends "res://scripts/test_heros_visible.gd"
## =============================================================================
## test_heros_gestes.gd — Le héros réaliste fait tous les gestes (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_heros_gestes.gd
## Les contrôles de test_heros_visible.gd, sur le corps « realiste » de heros.json :
## tous les clips, toutes les armes, le bouclier rangé, les outils, le vol et la mort.
## Sa cape et les autres cartes : test_heros_realiste.gd.


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	OS.add_logger(_erreurs)
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	var fiches := HerosVisible._lire_fiches()
	_cle = fiches["realiste"]
	_morceaux = 2  # le corps et la cape
	_vide_au_dos = 0.11  # la cape passe entre les deux : ses os ont 5 cm de rayon, il lui en faut 10
	await _ouvrir("essai")
	_verifier(Catalogue.systeme_actif("heros_realiste") and _est_note("corps visible : %s" % fiches[_cle]["nom"]),
		"journal : le corps montré est « %s »" % fiches[_cle]["nom"])
	_tester_le_corps()
	_tester_ce_qui_ne_change_pas()
	await _tester_les_clips()
	await _tester_les_armes()
	await _tester_casque_et_cape()
	await _tester_le_bouclier_range()
	await _tester_la_hache_du_bucheron()
	await _tester_un_long_travail()
	await _tester_un_ajout_au_pilote()
	await _tester_le_vol()
	await _tester_la_mort()
	_verifier(_erreurs.nb == 0, "aucune erreur de Godot dans heros_visible.gd (%d) %s" % [_erreurs.nb, _erreurs.premiere])
	OS.remove_logger(_erreurs)
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
