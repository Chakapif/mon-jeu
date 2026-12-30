extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_siege_du_donjon.gd — Dans la cour, la foule frappe les murs du donjon
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_du_donjon.gd
## Une vraie vague, posée dans la cour (siege_du_donjon.gd).

const Calques := preload("res://scripts/calques.gd")
const DONJON := Vector3(105.0, 0.0, 0.0)
const PORTE_DU_DONJON := Vector3(95.0, 0.0, 0.0)  # en haut de son perron
const A_LUTHIEN := 2.0
const SUR_LA_ROUTE := Vector3(40.0, 1.0, -8.0)  # il voit le donjon, la foule ne le voit pas

var _siege: Node


func _lancer() -> void:
	await _ouvrir_la_carte()
	_siege = _vagues.get_node_or_null("SiegeDuDonjon")
	_verifier(_siege != null, "la foule sait assiéger le donjon")
	if _siege != null:
		await _d_abord_luthien()
		await _puis_les_murs()
		await _la_meme_perte()
		await _ils_se_retournent()
		await _les_gros()
		await _soixante_douze()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

# La vague entière, rangée dans la cour juste après la porte.
func _dans_la_cour(numero: int) -> Array:
	_joueur.assaut.nouvelle_partie()
	_poser(LOIN)
	await _lancer_la(numero)
	for i in 300:
		await _secondes(0.1)
		_joueur.assaut.vie = 1.0
		if _vagues._paquets.all(func(p: Dictionary) -> bool: return p["parti"] and p["a_creer"].is_empty()):
			break
		_vagues._depuis += 1.0
	var foule: Array = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return not e.marche.chasseur)
	for i in foule.size():
		foule[i].global_position = Vector3(69.0 + i % 9 * 1.5, 0.3, -20.0 + i / 9 * 2.5)
		foule[i].reset_physics_interpolation()
		foule[i].marche.reprendre_au_plus_pres()
	return foule


func _tenir(s: float) -> void:
	for i in ceili(s * 4.0):
		_joueur.assaut.vie = 1.0
		await _secondes(0.25)


# À combien de mètres est le mur, droit devant lui, à hauteur d'arme. INF : rien.
func _mur_devant(ennemi: Node3D) -> float:
	var de: Vector3 = ennemi.global_position + Vector3.UP * 1.3
	var vers: Vector3 = ennemi.modele_racine.global_rotation.y * Vector3.UP
	var sens := Vector3.BACK.rotated(Vector3.UP, vers.y - ennemi.decalage_orientation)
	var rayon := PhysicsRayQueryParameters3D.create(de, de + sens * 5.0, Calques.DECOR)
	var touche: Dictionary = _corps.get_world_3d().direct_space_state.intersect_ray(rayon)
	return INF if touche.is_empty() else de.distance_to(touche["position"])


func _au_mur(foule: Array) -> Array:
	return foule.filter(func(e: Node3D) -> bool: return e.est_vivant() and e.marche.arrive() and _mur_devant(e) < 1.9)


func _plus_proches(foule: Array) -> float:
	var ecart := INF
	for i in foule.size():
		for j in i:
			ecart = minf(ecart, foule[i].global_position.distance_to(foule[j].global_position))
	return ecart


# --- Ce qui doit arriver ------------------------------------------------------------

func _d_abord_luthien() -> void:
	print("\n-- D'abord Luthien, comme avant --")
	var foule: Array = await _dans_la_cour(1)
	await _secondes(1.0)
	_verifier(not _joueur.assaut.atteinte and foule.all(func(e: Node) -> bool: return e.marche.points[-1].distance_to(_luthien.global_position) < A_LUTHIEN),
		"tant qu'elle n'est pas cachée, ils courent vers elle")
	for i in 60:
		await _tenir(0.25)
		if _joueur.assaut.atteinte:
			break
	_verifier(_joueur.assaut.atteinte and not _luthien.visible, "elle se cache quand ils l'atteignent : la récompense est perdue, comme avant")


func _puis_les_murs() -> void:
	print("\n-- Puis les murs --")
	var foule: Array = _vagues.ennemis_vivants()
	_poser(SUR_LA_ROUTE)
	await _tenir(14.0)
	var au_mur := _au_mur(foule)
	_verifier(foule.size() == 36 and au_mur.size() >= 34, "%d sur %d frappent un mur, à moins de 1,9 m devant eux" % [au_mur.size(), foule.size()])
	_verifier(foule.all(func(e: Node) -> bool: return e.lecteur.current_animation.get_file() in [e.anim_attaque, ""]), "tous donnent des coups")
	_verifier(_plus_proches(foule) > 0.55, "aucun dans un autre (%.2f m au plus près)" % _plus_proches(foule))
	_verifier(foule.all(func(e: Node3D) -> bool: return e.global_position.distance_to(PORTE_DU_DONJON) > 1.5), "la porte du donjon reste libre : on entre et on sort")
	var proche: Array = foule.filter(func(e: Node3D) -> bool: return e.global_position.x < DONJON.x)
	_verifier(proche.size() >= 20, "%d du côté par où ils arrivent" % proche.size())
	var avant: int = _siege.coups
	await _tenir(3.0)
	var coups: int = _siege.coups - avant
	_verifier(coups > 36 and coups < 36 * 9, "%d coups dans les murs en 3 s" % coups)
	_verifier(_siege.eclats.partis > 0 and _siege.eclats.get_child_count() <= 40, "des éclats de pierre partent, toujours des mêmes %d émetteurs" % _siege.eclats.get_child_count())


func _la_meme_perte() -> void:
	print("\n-- Le château tombe aussi vite qu'avant --")
	_joueur.assaut.vie = 1.0
	await _secondes(10.0)
	_verifier(absf(_joueur.assaut.vie - 0.778) < 0.012, "36 dans la cour pendant 10 s : %.3f, donc 45 s en tout" % _joueur.assaut.vie)


func _ils_se_retournent() -> void:
	print("\n-- Le héros les attire --")
	var foule: Array = _vagues.ennemis_vivants()
	_poser(Vector3(88.0, 0.5, 4.0))
	await _tenir(3.0)
	var contre_lui: Array = foule.filter(func(e: Node) -> bool: return e.marche.en_poursuite())
	_verifier(contre_lui.size() >= 26, "à 17 m du donjon, %d sur %d lâchent le mur pour lui" % [contre_lui.size(), foule.size()])
	var pres: Array = contre_lui.filter(func(e: Node3D) -> bool: return e.global_position.distance_to(_corps.global_position) < 6.0)
	_verifier(pres.size() >= 18, "%d sont déjà autour de lui, prêts à être écrasés" % pres.size())
	_verifier(contre_lui.all(func(e: Node) -> bool: return not _siege.a_une_place(e)), "leurs places au mur sont libres")
	_poser(LOIN)
	await _tenir(20.0)
	_verifier(_au_mur(foule).size() >= 34, "il s'éloigne : %d sont revenus au mur" % _au_mur(foule).size())
	_vagues.commande(PackedStringArray(["stop"]))
	await _secondes(0.5)
	_verifier(foule.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not _siege.a_une_place(e)), "la vague finie, plus aucune place prise")


func _les_gros() -> void:
	print("\n-- Une Brute et les gardiens --")
	for numero in [3, 20]:
		var foule: Array = await _dans_la_cour(numero)
		_joueur.assaut.atteinte = true
		var gros: Array = foule.filter(func(e: Node3D) -> bool: return e.rayon_corps > 0.0)
		await _tenir(24.0)
		_verifier(not gros.is_empty() and gros.all(func(e: Node) -> bool: return e.marche.arrive()),
			"vague %d : %s" % [numero, gros.map(func(e: Node3D) -> String: return "%s à %.1f m du mur" % [e.donnees["nom"], _mur_devant(e)])])
		_vagues.commande(PackedStringArray(["stop"]))
		await _secondes(0.5)


func _soixante_douze() -> void:
	print("\n-- Soixante-douze --")
	var foule: Array = await _dans_la_cour(5)
	_joueur.assaut.atteinte = true
	await _tenir(25.0)
	var arrives: int = foule.filter(func(e: Node) -> bool: return e.est_vivant() and e.marche.arrive()).size()
	_verifier(foule.size() > 60 and arrives >= foule.size() - 3, "%d sur %d ont une place, dont %d contre le mur" % [arrives, foule.size(), _au_mur(foule).size()])
