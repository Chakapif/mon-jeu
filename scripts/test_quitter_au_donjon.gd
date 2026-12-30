extends "res://scripts/test_siege_du_donjon.gd"
## =============================================================================
## test_quitter_au_donjon.gd — Partie quittée pendant que la foule frappe le donjon
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quitter_au_donjon.gd
## Rouverte, la foule est toujours au pied du mur : pas en haut, sur le rebord du donjon.

const CHEMIN := "user://test_quitter_au_donjon.json"
const SANS_LES_HAUTEURS := 5  # ce qui était écrit pour un ennemi avant le 30/12/2026
const AU_SOL_M := 3.0
const POSE_M := 0.3  # la carte des chemins passe à 1,5 m du sol, ici : ils ne flottent pas


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir_au_calme()
	var foule: Array = await _dans_la_cour(1)
	_joueur.assaut.atteinte = true
	await _tenir(16.0)
	_verifier(foule.size() == 36 and _au_mur(foule).size() >= 34, "avant de quitter : %d sur %d au mur" % [_au_mur(foule).size(), foule.size()])
	await _rouvrir("comme elle est écrite", false)
	await _rouvrir("écrite sans les hauteurs, comme avant", true)
	await _sur_le_rebord()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Les squelettes de la carte n'ont rien à voir avec la vague.
func _ouvrir_au_calme() -> void:
	await _ouvrir_la_carte()
	_siege = _vagues.get_node("SiegeDuDonjon")
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("marche") == null and "id_pnj" in ennemi and ennemi.id_pnj.begins_with("squelette"):
			ennemi.queue_free()


# Le plus haut de la foule, au-dessus de la cour.
func _hauteur(foule: Array) -> float:
	return foule.reduce(func(haut: float, e: Node3D) -> float: return maxf(haut, e.global_position.y), -INF)


func _rouvrir(comment: String, ancienne: bool) -> void:
	print("\n-- Quitter, puis rouvrir la partie %s --" % comment)
	_joueur.assaut.vie = 1.0
	var sauvegarde := root.get_node("Sauvegarde")
	if ancienne:
		_vagues.set_physics_process(false)  # il réécrirait la foule
		_joueur.assaut.foule["vivants"] = _joueur.assaut.foule["vivants"].map(func(v: Array) -> Array: return v.slice(0, SANS_LES_HAUTEURS))
	var avant: Array = _vagues.ennemis_vivants().map(func(e: Node3D) -> Vector3: return e.global_position)
	sauvegarde.conclure()
	change_scene_to_file("res://scenes/accueil.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/accueil.tscn":
			break
	sauvegarde.fermer_carte()  # le Joueur redevient neuf
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	sauvegarde.chemin = CHEMIN
	sauvegarde.demarrer()
	await _ouvrir_au_calme()
	await _tenir(1.5)
	var foule: Array = _vagues.ennemis_vivants()
	var ecart: float = avant.map(func(ou: Vector3) -> float:
		return foule.map(func(e: Node3D) -> float: return e.global_position.distance_to(ou)).min()).max()
	_verifier(foule.size() == 36 and _hauteur(foule) < POSE_M and ecart < 0.6,
		"%d ennemis remis où ils étaient, à %.2f m près, le plus haut à %.2f m du sol" % [foule.size(), ecart, _hauteur(foule)])
	await _tenir(14.0)
	_verifier(_au_mur(foule).size() >= 34 and _hauteur(foule) < AU_SOL_M,
		"%d de nouveau au mur, le plus haut à %.1f m" % [_au_mur(foule).size(), _hauteur(foule)])


# Un étage au-dessus de sa place, il ne se croit pas arrivé : le secours des coincés le redescend.
func _sur_le_rebord() -> void:
	print("\n-- Un squelette sur le rebord, juste au-dessus de sa place --")
	var lui: Node3D = _au_mur(_vagues.ennemis_vivants())[0]
	var place: Vector3 = lui.marche.points[-1]
	lui.global_position = _vagues._au_sol(place) + Vector3.UP * 0.05
	lui.reset_physics_interpolation()
	var haut := lui.global_position.y
	await _tenir(0.25)
	_verifier(haut > 10.0 and not lui.marche.arrive(), "à %.1f m du sol, il n'est pas arrivé" % haut)
	await _tenir(20.0)
	_verifier(lui.global_position.y < AU_SOL_M and lui.marche.arrive(), "20 s plus tard, il est à %.1f m du sol, au mur" % lui.global_position.y)
