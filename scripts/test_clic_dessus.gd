extends "res://scripts/test_maelle_rejoint.gd"
## =============================================================================
## test_clic_dessus.gd — Le clic droit va d'abord à ce qui est sous le curseur
## =============================================================================
##   godot --headless --path . -s res://scripts/test_clic_dessus.gd
## Rejoue dix clics droits d'une vraie partie sur Maëlle, collée au héros moins de
## 5 s après un combat, avec un corps à fouiller au loin. Puis les autres personnages, les
## coffres, l'arbre, l'ennemi et les corps ; et les autres cartes, où rien ne change.
## Outils : test_maelle_rejoint.gd.

const Apparition := preload("res://scripts/apparition.gd")
const Dialogue := preload("res://scripts/dialogue.gd")
const DEPECE := &"depece"  # equarrisseur.gd : un corps vidé se dépèce, une fois
const ICI := Vector3(-19.646, 0.0, 8.865)
const ELLE := Vector3(-19.3, 0.0, 9.0)
## Secondes entre le dernier tir du héros et chacun de ses dix clics.
const CLICS := [1.063, 2.296, 2.996, 3.945, 4.145, 4.295, 4.445, 4.645, 4.861, 5.05]

var _butin: Node
var _corps: Node3D
## Un corps vidé part huit secondes après (corps_au_sol.gd) : chaque fouille en use un.
var _reserve: Array[Node3D] = []


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	_donnees = root.get_node("Joueur")
	# Maëlle suit le héros par son ancienne quête (quete_squelettes), que l'histoire fait taire
	# sur la carte d'essai : comme test_maelle_rejoint.gd, on la joue l'histoire éteinte.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("histoire", false)
	# Les champs des morts (champ_des_morts.gd) couchent sous terre les squelettes de la carte
	# d'essai, hors de portée du clic : le squelette posé derrière elle doit être debout.
	Catalogue.forcer_systeme("lieu_champs_des_morts", false)
	_donnees.relire_donnees()
	_debut = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	await _ouvrir("res://scenes/essai.tscn")
	_butin = _scene.get_node("ButinJoueur")
	await _preparer()
	await _dix_clics()
	await _tous_les_cotes()
	await _en_marche()
	await _ennemi_derriere_elle()
	await _bouton_tenu()
	await _les_autres_personnages()
	await _les_coffres()
	await _curseur_apres_la_fouille()
	await _corps_et_arbre()
	await _corps_proche_ou_non()
	await _ailleurs("res://scenes/jeanzantest.tscn", "jeanzantest")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _preparer() -> void:
	await _chemins_prets()
	await _poser(ICI)
	_quete_faite()
	await _jusqu_a(func() -> bool: return _loin() < 3.0, 12.0)
	_corps = _scene.get_node("Ennemis/SqueletteGauche2")
	_corps.process_mode = Node.PROCESS_MODE_INHERIT
	_corps.subir_degats(100000)
	_corps.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 20:
		_reserve.append(_un_corps_de_plus())


# Tué comme les autres, au loin et sans rien sur lui, sans rien rapporter au héros.
func _un_corps_de_plus() -> Node3D:
	var ennemi := Apparition.creer("squelette_guerrier")
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _joueur.global_position + Vector3(60.0, 0.0, 60.0)
	_scene.get_node("Ennemis").add_child(ennemi)
	ennemi.experience_donnee = 0
	ennemi.niveaux_donnes = 0
	ennemi.subir_degats(100000)
	ennemi.butin = {}
	ennemi.autres_butins = []
	return ennemi


func _coller(ou: Vector3) -> void:
	await _poser(ICI)
	_maelle.global_position = _joueur.global_position + (ou - ICI)
	_maelle.reset_physics_interpolation()


func _textes() -> Array:
	return _butin._messages.get_children().map(func(l: Label) -> String: return l.text)


func _dix_clics() -> void:
	print("-- Dix clics sur Maëlle, à 40 cm, juste après un combat --")
	await _coller(ELLE)
	_tourner_vers(_maelle.global_position)
	await _attendre(0.5)
	var combat: Node = _joueur.get_node("Regeneration")
	combat.signaler_combat()
	# À 11 m derrière elle, un peu de côté : visible, trop loin pour être fouillé.
	var vers := (_maelle.global_position - _joueur.global_position).normalized()
	_poser_le_corps(_joueur.global_position + vers.rotated(Vector3.UP, 0.12) * 11.0)
	var temoin := _camera.unproject_position(_maelle.global_position + Vector3.UP * 1.2)
	print("     un corps trop loin, à %d pixels du curseur" % _butin._ecart_a_l_ecran(_corps, temoin))
	var images := 0
	for i in CLICS.size():
		while images < roundi(CLICS[i] * 60.0):
			await physics_frame
			images += 1
		_dialogue.fermer()
		var avant := Engine.get_physics_frames()
		var calque: int = _maelle.get_node("ZoneClic").collision_layer
		var calme: float = combat._temps_calme
		var ou := _camera.unproject_position(_maelle.global_position + Vector3.UP * 1.2)
		await _clic(ou, MOUSE_BUTTON_RIGHT)
		images += Engine.get_physics_frames() - avant
		_verifier(_dialogue.est_ouvert() and not "Trop loin pour fouiller" in _textes(),
			"clic %d, %.2f s après le tir, zone de clic %d : dialogue %s, messages %s" % [
			i + 1, calme, calque, _dialogue.est_ouvert(), _textes()])
	_dialogue.fermer()


func _tous_les_cotes() -> void:
	print("-- De face, de dos, de près, sans combat --")
	await _attendre(5.5)
	var manques := []
	var essais := 0
	for distance: float in [0.0, 0.1, 0.4, 1.0, 2.5]:
		for angle in range(0, 360, 45):
			for zoom: float in [2.0, 5.0, 8.0]:
				await _coller(ICI + Vector3(0.0, 0.0, distance).rotated(Vector3.UP, deg_to_rad(angle)))
				_pivot.rotation.y = 0.0
				_pivot.spring_arm.spring_length = zoom
				await _attendre(0.1)
				await process_frame
				for haut: float in [0.4, 1.2, 1.8]:
					var ici := _maelle.global_position + Vector3.UP * haut
					# À côté de la caméra ou derrière elle : hors de l'écran, rien à cliquer.
					if not _camera.is_position_in_frustum(ici):
						continue
					essais += 1
					var ou := _camera.unproject_position(ici)
					if _dialogue.personnage_sous(ou) != _maelle:
						manques.append([distance, angle, zoom, haut])
	_verifier(manques.is_empty(), "%d visées, %d manquées [distance, angle, zoom, hauteur] : %s" % [essais, manques.size(), manques])


func _en_marche() -> void:
	print("-- Pendant qu'elle court --")
	await _poser(ICI + Vector3(0.0, 0.0, 25.0))
	var essais := 0
	var pris := 0
	var caches := {}
	for i in 600:
		_tourner_vers(_maelle.global_position)
		await process_frame
		if _maelle.velocity.length() > 5.0 and not _camera.is_position_behind(_maelle.global_position):
			essais += 1
			if _dialogue.personnage_sous(_camera.unproject_position(_maelle.global_position + Vector3.UP * 1.2)) == _maelle:
				pris += 1
			else:
				var devant := _ce_qui_cache(_maelle.global_position + Vector3.UP * 1.2)
				caches[devant] = caches.get(devant, 0) + 1
		elif essais > 0:
			break
	print("     %d images de course, reconnue sur %d, cachée par %s" % [essais, pris, caches])
	_verifier(essais > 10 and not "" in caches and not "ZoneClic" in caches,
		"visible, elle se clique toujours ; sinon un tronc ou un rocher est devant elle")


# Le nom du décor entre la caméra et ce point, "" s'il n'y a rien.
func _ce_qui_cache(ou: Vector3) -> String:
	var rayon := PhysicsRayQueryParameters3D.create(_camera.global_position, ou,
		Dialogue.Calques.OBSTACLES | Dialogue.Calques.CLIC_PNJ, [_joueur.get_rid()])
	rayon.collide_with_areas = true
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	return "" if touche.is_empty() else str(touche.collider.name)


func _ennemi_derriere_elle() -> void:
	print("-- En combat, un ennemi juste derrière elle --")
	await _coller(ICI + Vector3(0.0, 0.0, -1.5))
	_tourner_vers(_maelle.global_position)
	await _attendre(0.3)
	var ennemi: Node3D = _scene.get_node("Ennemis/SqueletteGauche1")
	var place := ennemi.global_position
	# Le test met les ennemis en pause, ce qui les retire aussi des rayons de la souris.
	ennemi.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var ou := _camera.unproject_position(_maelle.global_position + Vector3.UP * 1.0)
	var rayon := _camera.project_ray_normal(ou)
	var a_plat := Vector3(rayon.x, 0.0, rayon.z).normalized()
	ennemi.global_position = _maelle.global_position + a_plat * 1.0
	for combat in [true, false]:
		if combat:
			_joueur.get_node("Regeneration").signaler_combat()
		else:
			await _attendre(5.5)
		await _attendre(0.1)
		var vu: Node3D = _dialogue.personnage_sous(ou)
		_verifier(vu == (ennemi if combat else _maelle), "%s : le clic est pour %s%s" % [
			"en combat" if combat else "au calme", vu.name if vu != null else &"personne",
			"" if vu == (ennemi if combat else _maelle) else _pourquoi_elle(ennemi)])
	ennemi.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
	ennemi.global_position = place


# Ce qui décide du clic sur elle en combat (dialogue.gd, accompagnement.gd), pour un échec.
func _pourquoi_elle(ennemi: Node3D) -> String:
	var suivi := _maelle.get_node_or_null("Accompagnement")
	return " (laisse viser derrière : %s, état : %s, à %.1f m du héros, ennemi épargné : « %s », calque de l'ennemi : %d, vivant : %s, groupes : %s, marques : %s, en combat : %s)" % [
		_maelle.get("laisse_viser_derriere"), suivi.get("etat") if suivi != null else "?",
		_maelle.global_position.distance_to(_joueur.global_position), ennemi.get("epargne"),
		ennemi.collision_layer, ennemi.est_vivant(), ennemi.get_groups(), ennemi.get_meta_list(),
		_joueur.get_node("Regeneration").en_combat()]


func _bouton_tenu() -> void:
	print("-- Bouton droit tenu --")
	await _coller(ELLE)
	_tourner_vers(_maelle.global_position)
	await _attendre(0.3)
	_effacer_textes()
	var ou := _camera.unproject_position(_maelle.global_position + Vector3.UP * 1.2)
	await _clic(ou, MOUSE_BUTTON_RIGHT, 0.6)
	_verifier(not _dialogue.est_ouvert() and _textes().is_empty(), "tenu 0,6 s : ni dialogue ni message %s" % [_textes()])


func _les_autres_personnages() -> void:
	print("-- Marchands, maître d'armes, Mélusine --")
	var cliques := []
	_dialogue.personnage_clique.connect(func(qui: Node3D) -> void: cliques.append(qui))
	for pnj: Node3D in get_nodes_in_group("pnj_amicaux"):
		if pnj == _maelle:
			continue
		var devant: Vector3 = pnj.modele_racine.global_basis.z
		for cote: float in [1.0, -1.0]:
			await _poser_a(pnj.global_position + devant * 0.4 * cote)
			_tourner_vers(pnj.global_position)
			_poser_le_corps(pnj.global_position - devant * 1.0 * cote)
			await _attendre(0.4)
			_effacer_textes()
			cliques.clear()
			_joueur.get_node("Regeneration").signaler_combat()
			await _clic(_camera.unproject_position(pnj.global_position + Vector3.UP * 1.2), MOUSE_BUTTON_RIGHT)
			_verifier(cliques == [pnj] and _textes().is_empty() and not _corps.butin.is_empty(),
				"%s, %s : premier clic pour lui, le corps à côté n'est pas fouillé %s" % [
				pnj.donnees["nom"], "de face" if cote > 0.0 else "de dos", _textes()])
			for i in 2:
				await _touche(KEY_ESCAPE)
				if not paused:
					break
			_verifier(not paused, "fenêtre fermée")
			_dialogue.fermer()
		# Le corps tombé à côté de lui se fouille aussi, en cliquant dessus.
		await _poser_a(pnj.global_position + devant * 2.5)
		_tourner_vers(pnj.global_position)
		# Du côté où rien ne le cache : un mannequin de Roland, d'un côté, est devant lui à l'écran,
		# et le clic est alors pour le mannequin, comme pour le joueur.
		for cote: float in [1.0, -1.0]:
			_poser_le_corps(pnj.global_position + pnj.modele_racine.global_basis.x.normalized() * 1.5 * cote + devant * 0.5)
			if _butin._ciblage == null or _butin._ciblage.ennemi_sous(
					_camera.unproject_position(_corps.global_position + Vector3.UP * 0.4)) == null:
				break
		await _attendre(0.4)
		_effacer_textes()
		cliques.clear()
		await _clic(_camera.unproject_position(_corps.global_position + Vector3.UP * 0.4), MOUSE_BUTTON_RIGHT)
		var ou_corps := _camera.unproject_position(_corps.global_position + Vector3.UP * 0.4)
		var ennemi: Node = _butin._ciblage.ennemi_sous(ou_corps) if _butin._ciblage != null else null
		_verifier(cliques.is_empty() and _corps.butin.is_empty(), "%s : clic sur le corps à côté, il est fouillé %s (sous le curseur : %s, ennemi : %s, %s)" % [
			pnj.donnees["nom"], _textes(), _butin.Vise.keys()[_butin.sous_le_curseur(ou_corps)], ennemi.name if ennemi != null else "aucun", cliques])


func _les_coffres() -> void:
	print("-- Coffres --")
	var coffre: Node3D = get_nodes_in_group("coffres")[0]
	coffre.butin = {"id": "piece", "rarete": "commun", "quantite": 7}
	var perso: Node3D = _scene.get_node("Essais/CoffrePersonnel")
	for cible: Node3D in [perso, coffre]:
		await _poser_a(cible.to_global(Vector3(0.0, 0.1, 1.6)))
		_tourner_vers(cible.global_position)
		_poser_le_corps(cible.to_global(Vector3(1.0, 0.0, 0.6)))
		await _attendre(0.4)
		_effacer_textes()
		var ou := _camera.unproject_position(cible.global_position + Vector3.UP * 0.4)
		_verifier(_butin._ecart_a_l_ecran(_corps, ou) < 250.0, "témoin : un corps à %d pixels" % _butin._ecart_a_l_ecran(_corps, ou))
		await _clic(ou, MOUSE_BUTTON_RIGHT)
		var ouvert: bool = cible.fenetre.est_ouverte() if cible == perso else cible.butin.is_empty()
		_verifier(ouvert and not _corps.butin.is_empty(), "%s : il s'ouvre, le corps à côté attend" % cible.name)
		perso.fenetre.fermer()


# Le curseur se relit dans l'image même du clic qui vient de vider le coffre ou le corps.
func _curseur_apres_la_fouille() -> void:
	print("-- Le curseur, juste après la fouille --")
	var curseur: Node = _scene.get_node("Curseur")
	var coffre: Node3D = get_nodes_in_group("coffres")[0]
	for un_coffre: bool in [true, false]:
		await _poser_a(coffre.to_global(Vector3(0.0, 0.1, 1.6)))
		_tourner_vers(coffre.global_position)
		# Un seul des deux à la fois : rien d'autre à fouiller sous ce point.
		coffre.butin = {"id": "piece", "rarete": "commun", "quantite": 7} if un_coffre else {}
		_poser_le_corps(coffre.to_global(Vector3(0.0, 0.0, 0.3)))
		# Vidé, un squelette se dépèce encore (métiers) : la main resterait pour cela. Ici, déjà fait.
		_corps.set_meta(DEPECE, true)
		if un_coffre:
			_corps.butin = {}
		var cible: Node3D = coffre if un_coffre else _corps
		await _attendre(0.4)
		var ou := _camera.unproject_position(cible.global_position + Vector3.UP * 0.4)
		_verifier(curseur.forme_pour(ou) == "fouille", "%s plein : la main ouverte (%s)" % [cible.name, curseur.forme_pour(ou)])
		for enfonce in [true, false]:
			var clic := InputEventMouseButton.new()
			clic.button_index = MOUSE_BUTTON_RIGHT
			clic.position = ou
			clic.pressed = enfonce
			root.push_input(clic, true)
		_verifier(cible.butin.is_empty() and _butin.premier_sous(ou) == _butin.Vise.CORPS, "témoin : %s vidé, et ce clic reste à lui" % cible.name)
		_verifier(_butin.corps_sous(ou) == null and str(curseur.forme_pour(ou)) == "normal", "même image : le curseur redevient normal (%s, %s)" % [
			curseur.forme_pour(ou), _butin.Vise.keys()[_butin.sous_le_curseur(ou)]])
		await _attendre(0.2)
		_corps.remove_meta(DEPECE)


func _corps_et_arbre() -> void:
	print("-- Un arbre et un corps --")
	var arbre: Node3D = _scene.get_node("DecorsForest/Tree_01")
	_pivot.spring_arm.spring_length = 4.0
	await _poser_a(arbre.global_position + Vector3(1.6, 0.0, 0.0))
	await _attendre(5.5)
	# En forêt, d'un côté ou de l'autre, un tronc voisin peut cacher celui-ci.
	var devant := ""
	for angle in range(0, 360, 45):
		await _poser_a(arbre.global_position + Vector3(1.6, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(angle)))
		_tourner_vers(arbre.global_position)
		await _attendre(0.5)
		devant = _ce_qui_cache(arbre.global_position + Vector3.UP * 1.2)
		print("     à %d degrés, sous le curseur : %s" % [angle, devant])
		if devant == String(arbre.name):
			break
	_verifier(devant == String(arbre.name), "témoin : le tronc est visible")
	var ou := _camera.unproject_position(arbre.global_position + Vector3.UP * 1.2)
	var vers := arbre.global_position - _joueur.global_position
	vers.y = 0.0
	_poser_le_corps(arbre.global_position + vers.normalized() * 1.5)
	await _attendre(0.1)
	_verifier(_butin.premier_sous(ou) == _butin.Vise.ARBRE, "corps derrière le tronc visé : l'arbre (%d)" % _butin.premier_sous(ou))
	_poser_le_corps(_joueur.global_position + vers * 0.4)
	await _attendre(0.1)
	ou = _camera.unproject_position(_corps.global_position + Vector3.UP * 0.5)
	_verifier(_butin.premier_sous(ou) == _butin.Vise.CORPS, "corps visé devant le tronc : le corps (%d)" % _butin.premier_sous(ou))


func _corps_proche_ou_non() -> void:
	print("-- Un corps seul --")
	await _poser(CHAMP)
	_pivot.rotation.y = 0.0
	await _attendre(5.5)
	_poser_le_corps(_joueur.global_position + Vector3(0.0, 0.0, -2.5))
	await _attendre(0.2)
	var sous: Node3D = _dialogue.personnage_sous(
		_camera.unproject_position(_corps.global_position + Vector3.UP * 0.4) + Vector2(100.0, 0.0))
	print("     Maëlle à %.1f m du héros ; à 100 pixels du corps : %s" % [_loin(), sous.name if sous != null else &"personne"])
	# Elle suit le héros et peut se tenir sous le curseur : ici, elle reste au loin.
	_suite.process_mode = Node.PROCESS_MODE_DISABLED
	_maelle.global_position += Vector3(0.0, 0.0, 40.0)
	for cas: Array in [[2.5, 100.0, true], [2.5, 200.0, false], [2.5, 0.0, true]]:
		_poser_le_corps(_joueur.global_position + Vector3(0.0, 0.0, -cas[0]))
		await _attendre(0.2)
		_effacer_textes()
		await _clic(_camera.unproject_position(_corps.global_position + Vector3.UP * 0.4) + Vector2(cas[1], 0.0), MOUSE_BUTTON_RIGHT)
		_verifier(_corps.butin.is_empty() == cas[2], "à portée, clic à %d pixels : %s" % [cas[1], "fouillé" if cas[2] else "rien"])
	_poser_le_corps(_joueur.global_position + Vector3(0.0, 0.0, -12.0))
	await _attendre(0.2)
	for pixels: float in [100.0, 0.0, 0.0, 0.0]:
		if pixels > 0.0:
			_effacer_textes()
		await _clic(_camera.unproject_position(_corps.global_position + Vector3.UP * 0.4) + Vector2(pixels, 0.0), MOUSE_BUTTON_RIGHT)
		if pixels > 0.0:
			_verifier(not "Trop loin pour fouiller" in _textes(), "trop loin, clic à %d pixels : rien n'est dit %s" % [pixels, _textes()])
			_effacer_textes()
	var vise: int = _butin.sous_le_curseur(_camera.unproject_position(_corps.global_position + Vector3.UP * 0.4))
	_verifier(_textes() == ["Trop loin pour fouiller (× 3)"], "visé trois fois : une seule ligne %s (%s)" % [_textes(), _butin.Vise.keys()[vise]])


# Jeanzantest garde l'ancien ordre : la fouille large, les messages et Maëlle restent comme avant.
func _ailleurs(chemin: String, reglages: String) -> void:
	print("-- %s --" % chemin.get_file())
	_reserve.clear()  # ils partent avec la carte
	_donnees.charger_dictionnaire(_debut)
	Catalogue.choisir_reglages(reglages)
	await _ouvrir(chemin)
	_butin = _scene.get_node("ButinJoueur")
	await _attendre(1.0)
	_verifier(not Catalogue.systeme_actif("clic_ce_qui_est_vise"), "le système y est éteint")
	_corps = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.est_vivant())[0]
	_corps.subir_degats(10000000)
	_corps.process_mode = Node.PROCESS_MODE_DISABLED
	_pivot.rotation.y = 0.0
	_poser_le_corps(_joueur.global_position + Vector3(0.0, 0.0, -2.5))
	await _attendre(0.2)
	var ou := _camera.unproject_position(_corps.global_position + Vector3.UP * 0.4)
	_verifier(_butin.corps_sous(ou + Vector2(200.0, 0.0)) == _corps, "un clic à 200 pixels trouve toujours le corps")
	_effacer_textes()
	for i in 2:
		_butin.message("Essai")
	_verifier(_textes() == ["Essai", "Essai"], "les messages s'ajoutent comme avant %s" % [_textes()])


func _poser_a(ou: Vector3) -> void:
	_joueur.global_position = ou + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _attendre(0.1)


func _poser_le_corps(ou: Vector3) -> void:
	if not _reserve.is_empty() and (not is_instance_valid(_corps) or _corps.butin.is_empty()):
		if is_instance_valid(_corps):
			_corps.set_meta(DEPECE, true)  # vidé, il se dépècerait encore (equarrisseur.gd) : il ne prend plus le clic
		_corps = _reserve.pop_back()  # le précédent, vidé, s'en va
	_corps.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	_corps.autres_butins = []
	_corps.global_position = Vector3(ou.x, _joueur.global_position.y, ou.z)
	_corps.reset_physics_interpolation()


func _effacer_textes() -> void:
	for ligne in _butin._messages.get_children():
		ligne.free()


# [param tenu] : secondes entre l'appui et le relâchement.
func _clic(ou: Vector2, bouton: MouseButton, tenu := 0.0) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)
	await process_frame
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.pressed = enfonce
		root.push_input(clic, true)
		if enfonce and tenu > 0.0:
			await create_timer(tenu).timeout
		await process_frame
	await process_frame
