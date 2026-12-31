extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_visiteur_par_l_accueil.gd — Quête 12 : la scène du visiteur se rejoue, d'où qu'on revienne
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_visiteur_par_l_accueil.gd
## Pendant la scène, le joueur repasse par l'accueil sans fermer le jeu, puis rouvre sa partie : l'étape
## n'est pas faite, la scène recommence et va au bout. Interrompue à trois moments : il paraît, il parle,
## les portails s'ouvrent. Et aucune étape de l'histoire ne prend l'ouverture d'une carte pour sa fin.
## Fabriqué : la 12 est amenée par /histoire. Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Visiteur := preload("res://scripts/histoire/acte3/visiteur.gd")
const DANS_LA_COUR := Vector3(66.5, 0.5, -8.0)


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_les_fiches()
	for moment: Array in [[Visiteur.Temps.PARAIT, "il paraît"], [Visiteur.Temps.PARLE, "il parle"], [Visiteur.Temps.PORTAILS, "les portails s'ouvrent"]]:
		print("\n-- Interrompue quand %s --" % moment[1])
		await _au_visiteur()
		_verifier(await _jusqu_au_temps(moment[0]), "la scène en est là : %s" % moment[1])
		await _quitter()
		await _secondes_a_l_accueil()
		await _rouvrir()
		await _secondes(2.0)
		_verifier(_etape() == "visiteur", "revenu de l'accueil : l'étape n'est pas faite (« %s »)" % _etape())
		_placer(DANS_LA_COUR)
		_verifier(await _jusqu_au_temps(Visiteur.Temps.PARLE), "la scène recommence, il parle de nouveau")
		var attendu := 0.0
		while _etape() == "visiteur" and attendu < 150.0:
			await _secondes(1.0)
			attendu += 1.0
		_verifier(_etape() == "forge", "elle va au bout en %.0f s : l'étape suivante (« %s »)" % [attendu, _etape()])
		var portes := root.find_children("PortailsDeMorvan*", "", true, false)
		_verifier(portes.size() == 1, "ses portes sont dans la cour, une seule fois (%d)" % portes.size())
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _les_fiches() -> void:
	Catalogue.choisir_reglages("essai")
	var fautes: Array[String] = []
	for fiche: Dictionary in Recit.quetes():
		for etape: Dictionary in Recit.etapes_jouees(fiche):
			var trace := str(etape.get("trace", ""))
			if "carte_ouverte" in str(etape.get("quand", "")) or trace != "" and RegEx.create_from_string(trace).search("[carte] ouverte : essai") != null:
				fautes.append("%s/%s" % [fiche["id"], etape["id"]])
	_verifier(fautes.is_empty(), "aucune étape ne finit parce qu'une carte s'ouvre %s" % [fautes])


func _d():
	return Histoire.ici(current_scene).deroulement


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _au_visiteur() -> void:
	if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
		await _quitter()
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(CHEMIN + ".precedent")
	root.get_node("Joueur").reinitialiser()
	await _rouvrir()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_d().preparer(12)
	for i in 10:
		if _etape() == "visiteur":
			break
		_d().finir_etape(_etape())
	_verifier(_etape() == "visiteur", "à l'étape du visiteur (« %s »)" % _etape())
	_placer(DANS_LA_COUR)


func _scene() -> Node:
	for noeud: Node in root.find_children("Acte3_Visiteur*", "", true, false):
		if noeud.get_script() == Visiteur and not noeud.is_queued_for_deletion():
			return noeud
	return null


func _jusqu_au_temps(voulu: int) -> bool:
	for i in 60 * 90:
		var scene := _scene()
		if scene != null and scene.morvan != null and scene.temps == voulu:
			return true
		await physics_frame
	return false


# Le jeu n'est pas fermé : l'accueil, comme par le menu.
func _secondes_a_l_accueil() -> void:
	for i in 90:
		await process_frame
