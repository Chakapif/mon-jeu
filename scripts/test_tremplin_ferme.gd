extends "res://scripts/test_retour_au_sol.gd"
## =============================================================================
## test_tremplin_ferme.gd — Pas de nouveau vol tant que Cethiel est en vie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tremplin_ferme.gd
## Vraie carte d'essai, vrais vols. Se poser au sommet, sur une autre île, partir
## d'un autre tremplin ou voler par un autre moyen : rien ne fait sauter le combat
## contre Cethiel. Et personne ne reste coincé là-haut.


func _tout() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	await _ouvrir_la_carte()
	_verifier(_carte.get_node("Essais/Tremplin").get("eteint") == false, "avant l'évènement : tremplin du départ allumé")
	await _jusqu_au_combat("départ")
	await _debut_du_combat()
	await _pose_au_sommet()
	await _redescendre()
	await _vol_sans_droit()
	await _mort_de_cethiel_dans_l_anneau()
	await _bord_de_l_ile()
	await _tremplin_du_depart()
	await _escalier_derriere_la_barriere()
	await _partie_reprise()
	await _mort_du_joueur()
	print("%d réussis, %d échecs" % [_reussis, _echecs])
	DirAccess.remove_absolute(FICHIER)
	quit(1 if _echecs > 0 else 0)


## Comme en jeu : une partie quittée ou perdue ne se reprend pas.
func _ouvrir_la_carte() -> void:
	await super()
	_ev.reprise_imposee = false


func _vol() -> Node:
	return _joueur().get_node("VolPlane")


func _iles() -> Node3D:
	return _carte.get_node("Essais/IlesVolantes")


func _images(nombre: int) -> void:
	await _attendre(func(): return false, nombre)


func _phase() -> String:
	return _ev.memoire.etat.get("phase", "combat")


func _poser(lieu: Vector3) -> void:
	_vol().arreter()
	_joueur().velocity = Vector3.ZERO
	_joueur().global_position = lieu
	await _images(5)


func _pres_du_tremplin() -> Vector3:
	return _tremplin().global_position + _tremplin().global_basis.z * 5.0


## Entre à pied dans l'anneau du sommet. Vrai : il a lancé.
func _entrer_dans_l_anneau() -> bool:
	var tremplin := _tremplin()
	await _poser(tremplin.global_position + tremplin.global_basis.z * 3.0 + Vector3.UP * 0.1)
	var vers := -tremplin.global_basis.z
	_joueur().cap = atan2(vers.x, vers.z)
	Input.action_press("avancer")
	var lance := await _attendre(func(): return _vol().actif(), 25)
	Input.action_release("avancer")
	return lance


func _message() -> String:
	var etiquette: Label = _joueur().get_node("Ciblage")._cadre.etiquette_message
	return etiquette.text if etiquette.visible else ""


func _allume(quoi: String, oui: bool) -> void:
	var tremplin := _tremplin()
	var mot := "allumé" if oui else "éteint"
	_verifier(tremplin.get("eteint") == (not oui), "%s : tremplin %s" % [quoi, mot])
	_verifier(tremplin.get_node("Souffle").emitting == oui, "%s : son souffle se voit %s" % [quoi, mot])
	_verifier((tremplin.get_node("Anneau").material_override == null) == oui, "%s : son anneau se voit %s" % [quoi, mot])


## Rien n'a bougé : Cethiel vit, la barrière est fermée, le dragon garde sa vie.
func _rien_de_saute(quoi: String, vie: int, vols: int, releves: int) -> void:
	_verifier(_phase() == "combat" and _ev._corps_du_boss().est_vivant(), quoi + " : toujours le combat contre Cethiel")
	_verifier(_ev._barriere != null and _ev._barriere.fermee, quoi + " : barrière fermée")
	_verifier(_pv_dragon() == vie, "%s : le dragon garde sa vie (%d puis %d)" % [quoi, vie, _pv_dragon()])
	_verifier(_combat_dragon()._vols == vols, "%s : ce vol ne compte pas (%d puis %d)" % [quoi, vols, _combat_dragon()._vols])
	_verifier(int(_ev.memoire.etat.get("releves", 0)) == releves, quoi + " : Cethiel n'est pas relevé une fois de plus")


func _debut_du_combat() -> void:
	await _attendre(func(): return _tremplin() != null, 600)
	await _images(5)
	_allume("début du combat", false)
	_verifier(not await _entrer_dans_l_anneau(), "début du combat : le tremplin ne lance pas")
	await _poser_au_lac(_ev)


## Le cas signalé : posé au sommet après le vol, il reprend le tremplin aussitôt.
func _pose_au_sommet() -> void:
	await _tuer_et_decoller("premier vol")
	_allume("Cethiel vaincu", true)
	await _images(60)
	var vie := _pv_dragon()
	var sommet := _pres_du_tremplin()
	# À la vitesse du jeu : il court dans l'anneau avant que Cethiel soit relevé.
	_ev.allure = 1.0
	_ev._mise.allure = 1.0
	await _poser(sommet + Vector3.UP)
	_verifier(await _attendre(func(): return _ev._en_cours, 120), "posé au sommet : Cethiel va être relevé")
	_verifier(not await _entrer_dans_l_anneau(), "avant qu'il soit relevé, le tremplin ne lance pas")
	_verifier(_ev._en_cours, "(il n'est pas encore relevé)")
	_allume("avant qu'il soit relevé", false)
	_verifier("Cethiel" in _message(), "une phrase dit pourquoi (« %s »)" % _message())
	await _poser(sommet)
	_ev.allure = 0.05
	_ev._mise.allure = 0.05
	_verifier(await _attendre(func(): return _phase() == "combat" and not _ev._en_cours, 1500), "Cethiel est relevé")
	_verifier(not await _entrer_dans_l_anneau(), "Cethiel relevé : le tremplin ne lance pas")
	_allume("Cethiel relevé", false)
	await _poser(sommet)
	_rien_de_saute("posé au sommet", vie, 1, 1)


## Du sommet et de chaque île, ponts refermés, on revient au sol en courant.
func _redescendre() -> void:
	var iles := _iles()
	for i: int in iles.positions.size():
		var centre: Vector3 = iles.to_global(iles.centre(i))
		await _poser(centre + Vector3.UP * 0.3)
		var en_bas := false
		# Un arbre peut barrer un côté : il suffit d'en essayer un autre.
		for cote: int in 4:
			_joueur().cap = cote * PI / 2.0
			Input.action_press("avancer")
			en_bas = await _attendre(func(): return _joueur().is_on_floor() and _joueur().global_position.y < 3.0, 600)
			Input.action_release("avancer")
			if en_bas:
				break
		_verifier(en_bas and _joueur().get_node("CombatJoueur").est_vivant(),
			"île %d : on redescend (posé en %s)" % [i, _joueur().global_position.round()])


## Un autre moyen de voler (un canon, un vol libre) n'ouvre pas l'étape suivante.
func _vol_sans_droit() -> void:
	await _poser_au_lac(_ev)
	await _images(10)
	var vie := _pv_dragon()
	_vol().decoller({}, true)
	_verifier(await _attendre(func(): return _vol().en_vol_de_combat(), 300), "autre moyen de voler : il vole")
	_combat_dragon().cible.subir_degats(100000)
	await _images(5)
	_verifier(_combat_dragon().cible.est_vivant(), "autre moyen de voler : le dragon survit")
	# Au sol comme en l'air, il s'arrête au même palier : celui du sol.
	vie = mini(vie, _pv_dragon())
	_verifier(vie >= roundi(_combat_dragon().cible.personnage.obtenir_pv_max() * 0.5), "autre moyen de voler : sa vie ne passe pas le palier du sol (%d)" % vie)
	_verifier(await _attendre(func(): return not _vol().actif() and _joueur().is_on_floor(), 2400), "autre moyen de voler : au sol")
	await _images(60)
	_rien_de_saute("autre moyen de voler", vie, 1, 1)
	# Cethiel meurt pendant un tel vol : ce vol ne compte toujours pas.
	_vol().decoller({}, true)
	await _attendre(func(): return _vol().en_vol_de_combat(), 300)
	_ev._corps_du_boss().subir_degats(1000000)
	_verifier(await _attendre(func(): return _phase() == "montee", 300), "Cethiel tué pendant ce vol : la barrière s'ouvre")
	await _attendre(func(): return not _vol().actif() and _joueur().is_on_floor(), 2400)
	await _images(60)
	_verifier(_phase() == "montee" and _combat_dragon()._vols == 1 and _pv_dragon() == vie,
		"Cethiel tué pendant ce vol : il reste à prendre le tremplin")
	_allume("Cethiel tué pendant ce vol", true)


## L'anneau s'allume sous les pieds du joueur : il part, sans en ressortir.
func _mort_de_cethiel_dans_l_anneau() -> void:
	_verifier(await _entrer_dans_l_anneau(), "Cethiel vaincu : le tremplin lance")
	await _poser(_pres_du_tremplin() + Vector3.UP)
	await _attendre(func(): return _joueur().is_on_floor(), 600)
	_verifier(await _attendre(func(): return _phase() == "combat" and not _ev._en_cours, 1500), "deuxième retour au combat")
	await _poser(_tremplin().global_position + Vector3.UP * 0.1)
	await _images(200)
	_verifier(not _vol().actif(), "debout dans l'anneau éteint : rien")
	_ev._corps_du_boss().subir_degats(1000000)
	_verifier(await _attendre(func(): return _vol().actif(), 60), "Cethiel meurt : l'anneau s'allume et lance qui est dedans")
	_verifier(_vol()._combat_prevu, "et c'est un vol de combat")


## Le bord d'une île n'est pas la terre : la descente ne s'y arrête pas.
func _bord_de_l_ile() -> void:
	await _attendre(func(): return _vol().etat == _vol().Etat.RETOUR, 1500)
	# L'évènement ramènerait le joueur vers Cethiel : ici, il ne le dirige pas.
	_ev.set_process(false)
	var iles := _iles()
	var sommet: int = iles.positions.size() - 1
	var poses := 0
	for k in 8:
		var centre: Vector3 = iles.to_global(iles.centre(sommet))
		var dehors := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0)
		var bord := _bord(centre, dehors)
		_vol().arreter()
		_vol()._atterrissage_attendu = false
		_joueur().velocity = Vector3.ZERO
		_joueur().global_position = bord + Vector3.UP * 3.0
		_vol().definir_point_de_chute(null)
		_vol().decoller({"hauteur_saut": 0.1, "duree_combat": 0.1}, true)
		_vol()._atterrissage_attendu = false
		await _attendre(func(): return _vol().etat == _vol().Etat.RETOUR, 300)
		_joueur().global_position = bord + Vector3.UP * 3.0
		_vol()._derniere_position = _joueur().global_position
		await _attendre(func(): return not _vol().actif() and _joueur().is_on_floor(), 2400)
		poses += int(_joueur().global_position.y > 40.0)
	_ev.set_process(true)
	_verifier(poses == 0, "bord du sommet : la descente ne s'y pose pas (%d fois sur 8)" % poses)


# Juste après le bord : le vide sous les pieds, l'île sous le côté du corps.
func _bord(centre: Vector3, dehors: Vector3) -> Vector3:
	var espace := _joueur().get_world_3d().direct_space_state
	var loin := 8.0
	while loin < 20.0:
		var haut := centre + dehors * loin + Vector3.UP * 4.0
		if espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 6.0, 1)).is_empty():
			break
		loin += 0.05
	return centre + dehors * loin


## Le tremplin du départ marche toujours, mais ne compte pas, où qu'il mène.
func _tremplin_du_depart() -> void:
	await _attendre(func(): return _joueur().is_on_floor(), 300)
	await _tuer_puis_revenir("avant le tremplin du départ")
	var vie := _pv_dragon()
	var vols: int = _combat_dragon()._vols
	var releves := int(_ev.memoire.etat.get("releves", 0))
	var depart: Node3D = _carte.get_node("Essais/Tremplin")
	depart.reglages_propres = {"hauteur_saut": 36.0}
	for lieu: String in ["au loin", "au sommet"]:
		await _poser(depart.global_position + Vector3(0.0, 0.1, 4.0))
		await _poser(depart.global_position + Vector3.UP * 0.1)
		_verifier(await _attendre(func(): return _vol().actif(), 60), "tremplin du départ, %s : il lance" % lieu)
		await _attendre(func(): return _vol().etat == _vol().Etat.PLANE, 600)
		if lieu == "au sommet":
			await _poser(_pres_du_tremplin() + Vector3.UP)
		await _attendre(func(): return not _vol().actif() and _joueur().is_on_floor(), 2400)
		await _images(60)
		_rien_de_saute("tremplin du départ, posé " + lieu, vie, vols, releves)
	_verifier(not await _entrer_dans_l_anneau(), "tremplin du départ, puis celui du sommet : il ne lance pas")


## Se poser sur l'escalier au-dessus de la barrière fermée ne fait pas monter :
## on est ramené devant elle, sans être blessé ni enfermé.
func _escalier_derriere_la_barriere() -> void:
	var barriere: Node3D = _ev._barriere
	var bas: Vector3 = _iles().to_global(_iles().trajets[0][0])
	var haut: Vector3 = _iles().to_global(_iles().trajets[0][2])
	_verifier(barriere.fermee, "escalier : la barrière est fermée")
	for cas: Array in [["immobile", 0.35, 0.0, false], ["immobile", 0.6, 0.0, false], ["immobile", 0.95, 0.0, false],
			["sur une rampe", 0.5, 2.1, false], ["en courant vers le haut", 0.4, 0.0, true],
			["en courant et en sautant", 0.4, 1.0, true]]:
		var cote: Vector3 = barriere.global_basis.x * cas[2]
		await _poser(bas.lerp(haut, cas[1]) + cote + Vector3.UP * 1.5)
		_joueur().cap = atan2(haut.x - bas.x, haut.z - bas.z)
		if cas[3]:
			Input.action_press("avancer")
		var plus_haut := [0.0]
		var devant := await _attendre(func():
			if "sautant" in cas[0] and _joueur().is_on_floor():
				Input.action_press("sauter")
			else:
				Input.action_release("sauter")
			plus_haut[0] = maxf(plus_haut[0], _joueur().global_position.y)
			return barriere.to_local(_joueur().global_position).z > 0.5, 900)
		Input.action_release("avancer")
		Input.action_release("sauter")
		await _images(60)
		var ici: Vector3 = barriere.to_local(_joueur().global_position)
		_verifier(devant and ici.z > 0.3 and ici.y < 1.0 and absf(ici.x) < 4.0,
			"escalier, posé à %.1f m, %s : ramené devant la barrière (%s ; au plus haut %.1f m)" % [
				bas.lerp(haut, cas[1]).y, cas[0], ici.round(), plus_haut[0]])
	# Le survoler reste permis, et les îles gardent ceux qui y sont.
	var au_ras := bas.lerp(haut, 0.5) + Vector3.UP
	await _poser(au_ras)
	_vol().decoller({})
	await _images(2)
	_joueur().global_position = au_ras
	_ev._physics_process(0.1)
	_verifier(_vol().actif() and _joueur().global_position == au_ras, "en vol, au ras de l'escalier : rien ne le pousse")
	_vol().arreter()
	_ev._physics_process(0.1)
	_verifier(_joueur().global_position != au_ras, "au même endroit, sans voler : il est poussé")
	await _poser(_iles().to_global(_iles().centre(0)) + Vector3.UP * 0.3)
	var avant := _joueur().global_position
	await _images(60)
	_verifier(Vector2(_joueur().global_position.x - avant.x, _joueur().global_position.z - avant.z).length() < 1.0,
		"sur la première île : rien ne le pousse")
	_verifier(not _iles().sur_l_escalier(bas.lerp(haut, 0.6) + Vector3.DOWN * 5.0), "sous l'escalier : rien non plus")


## Tue Cethiel, vole, revient : il est relevé.
func _tuer_puis_revenir(quoi: String) -> void:
	if _phase() == "combat":
		await _tuer_et_decoller(quoi)
	else:
		await _entrer_dans_l_anneau()
		await _attendre(func(): return _vol().en_vol_de_combat(), 300)
	await _attendre(func(): return not _vol().actif() and _joueur().is_on_floor(), 2400)
	_verifier(await _attendre(func(): return _phase() == "combat" and not _ev._en_cours, 1500), quoi + " : retour au combat")


## Partie quittée au moment où il est relevé : elle reprend au combat.
func _partie_reprise() -> void:
	_ev.memoire.etat["phase"] = "montee"
	_ev._reprendre_le_cycle()
	await _images(5)
	_verifier(_phase() == "combat" and _ev._barriere.fermee, "partie reprise, Cethiel debout : barrière fermée")
	_allume("partie reprise, Cethiel debout", false)


## Après une mort, tout recommence ; les tremplins redeviennent ordinaires.
func _mort_du_joueur() -> void:
	await _poser_au_lac(_ev)
	_immortel = false
	var personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = false
	personnage.modifier_pv(-1000000)
	await _fin_de_la_mort()
	personnage.definir_pv(personnage.obtenir_pv_max())
	_verifier(int(_ev.memoire.etat.get("etape", 0)) == 0, "mort du joueur : tout recommence")
	_verifier(_carte.get_node("Essais/Tremplin").get("eteint") == false, "mort du joueur : tremplin du départ allumé")
	await _jusqu_au_combat("après la mort")
	await _attendre(func(): return _tremplin() != null, 600)
	await _images(5)
	_allume("après la mort, nouveau combat", false)
	_verifier(not await _entrer_dans_l_anneau(), "après la mort, nouveau combat : le tremplin ne lance pas")
