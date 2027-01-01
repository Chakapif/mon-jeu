extends "res://scripts/test_boss_victoires.gd"
## =============================================================================
## test_butin_des_boss.gd — Un boss vaincu laisse son butin, et un joueur peut le prendre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_butin_des_boss.gd
##   ... -- seulement=garm,orages     quelques parties (voir BUTINS)
## Butin sans hasard (gains_fixes.gd) : ce qu'un boss devait laisser et ne laisse pas est perdu
## pour toute la partie. Chaque ennemi qui a sa ligne dans butin.json, tué là où le joueur le
## rencontre : l'invite « fouiller » se lit, puis la vraie touche F, ou le vrai clic droit sur le
## signe, met l'objet dans le sac. Jamais un ramassage appelé par le code.
## Fabriqué : l'étape est amenée par /histoire, un seul coup énorme suffit, et le héros est posé
## près du corps. « morts » relit aussi le code : une mort redéfinie ne peut plus oublier le butin.
## Le grand siège et son seigneur draugr : test_butin_du_seigneur.gd. Code 1 si échec.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const SCRIPT_ENNEMI := "res://scripts/ennemi.gd"
const BUTINS := ["morts", "garm", "orages", "roi", "dragons", "sac_plein"]
## Ceux qui n'ont leur place que dans leur combat : une partie à eux, plus bas ou dans un autre essai.
const A_PART := ["garm", "gardien_orages", "dragon_boss", "vorndrak", "gobelin_voleur"]
## Ils redéfinissent leur mort sans rien laisser, et c'est voulu : aucun butin dans butin.json.
const SANS_BUTIN: Array[String] = []

var _lignes: Array[String] = []


func _lancer() -> void:
	print("=== Le butin des boss, pris comme un joueur ===")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _carte_prete()
	_verifier(GainsFixes.actif(), "butin sans hasard, comme chez les joueurs")
	var choix := BUTINS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	for partie: String in choix:
		print("\n-- %s --" % partie)
		await call("_butin_" + partie)
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	quit(1 if _echecs > 0 or _nb == 0 else 0)


# --- Prendre, comme un joueur ---------------------------------------------------------------

func _joueur() -> Node:
	return root.get_node("Joueur")


## Le corps porte ce que dit butin.json, l'invite se lit, et [param facon] (« F » ou « clic ») le prend.
func _prendre(corps: Node3D, source: String, facon: String) -> void:
	var qui := "%s, %s" % [source.get_slice(":", 1), facon]
	var attendus := GainsFixes.contenu(_joueur(), source)
	_verifier(not attendus.is_empty(), "%s : butin.json lui donne %s" % [qui, GainsFixes.decrire(attendus)])
	if not is_instance_valid(corps) or corps.butin.is_empty():
		_verifier(false, "%s : son corps porte son butin (il ne porte rien)" % qui)
		return
	_verifier(corps.butin.get("gain", "") == source + "#0", "%s : son corps porte son butin (%s)" % [qui, GainsFixes.decrire([corps.butin])])
	if not await _s_approcher(corps):
		_verifier(false, "%s : on peut se tenir à portée de son corps" % qui)
		return
	var signe := corps.get_node_or_null("SigneButin") as Node3D
	var invite := corps.get_node_or_null("SigneButin/Invite") as Label3D
	_verifier(signe != null and signe.is_visible_in_tree() and invite != null and invite.visible and "ouiller" in invite.text,
		"%s : l'invite se lit (« %s »)" % [qui, invite.text if invite != null else "aucune"])
	var sac: Inventaire = _joueur().inventaire
	var objet: String = corps.butin["cle"]  # au niveau du héros quand le boss est tombé
	var avant := sac.compter(objet)
	if facon == "F":
		await _touche_f()
	else:
		await _clic_droit_sur(signe)
	await _secondes(0.3)
	_verifier(sac.compter(objet) == avant + 1, "%s : %s est dans le sac" % [qui, objet])
	_verifier(GainsFixes.deja(_joueur(), source), "%s : tout est ramassé, une fois pour toutes" % qui)


# Debout sur le sol, à portée du corps mais pas dessus. Faux si aucune place ne va.
func _s_approcher(corps: Node3D) -> bool:
	var espace := corps.get_world_3d().direct_space_state
	for loin: float in [1.5, 2.5, 4.0, 6.0, 8.0, 11.0, 14.0]:
		for i in 12:
			var ici := corps.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0) * loin
			var bord: float = corps.distance_bord(ici)
			if bord < 0.8 or bord > 4.0:
				continue
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				ici + Vector3.UP * 2.0, ici + Vector3.DOWN * 3.0, 1, [_heros().get_rid()]))
			if touche.is_empty() or touche["normal"].y < 0.75:
				continue
			_placer(touche["position"] + Vector3.UP * 0.15)
			var rig: Node3D = _heros().camera_rig
			var vers := corps.global_position - ici
			rig.tourner(angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)
			await _secondes(0.7)
			if _fouille().a_portee(corps) and _heros().is_on_floor():
				return true
	return false


func _fouille() -> Node:
	return current_scene.find_child("ButinJoueur", true, false)


func _touche_f() -> void:
	for appuyee: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F
		touche.pressed = appuyee
		Input.parse_input_event(touche)
		await process_frame
		await process_frame


func _clic_droit_sur(signe: Node3D) -> void:
	var camera := root.get_viewport().get_camera_3d()
	var point := camera.unproject_position(signe.global_position)
	_verifier(not camera.is_position_behind(signe.global_position) and root.get_visible_rect().has_point(point),
		"le signe est à l'écran (%s)" % point.round())
	for appuye: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = point
		clic.global_position = point
		root.push_input(clic, true)
		await process_frame


func _oublier_les_gains() -> void:
	_joueur().gains_fixes.clear()


func _bourses_de(qui: String, depuis: int) -> int:
	return _lignes.slice(depuis).filter(func(l: String) -> bool: return "] reçu :" in l and qui in l).size()


# --- Chaque mort pose le butin --------------------------------------------------------------

func _butin_morts() -> void:
	_aucune_mort_n_oublie()
	_oublier_les_gains()
	var ici := _heros().global_position
	for source: String in GainsFixes.reglages()["sources"]:
		var id := source.get_slice(":", 1)
		if not source.begins_with("ennemi:") or id in A_PART:
			continue
		var ennemi := Apparition.creer(id)
		ennemi.set_meta("poste_bulle", true)
		ennemi.position = current_scene.to_local(ici + Vector3(4.0, 0.3, 0.0))
		current_scene.add_child(ennemi)
		await _secondes(0.2)
		_par_une_chute(ennemi)
		await _secondes(0.1)
		_verifier(not ennemi.est_vivant() and ennemi.butin.get("gain", "") == source + "#0",
			"%s, tué : son corps porte son butin (%s)" % [id, GainsFixes.decrire([] if ennemi.butin.is_empty() else [ennemi.butin])])
		ennemi.queue_free()
		await _secondes(0.1)


# Un script qui étend ennemi.gd et redéfinit _mourir() passe par la mort commune (« super() »), ou
# pose lui-même le butin. Sinon le corps reste vide, sans une erreur.
func _aucune_mort_n_oublie() -> void:
	var vus := 0
	var fautifs: Array[String] = []
	for chemin in _scripts("res://scripts"):
		if chemin.get_file().begins_with("test_") or chemin == SCRIPT_ENNEMI:
			continue
		var corps := _fonction(FileAccess.get_file_as_string(chemin), "_mourir")
		if corps == "" or not _est_un_ennemi(chemin):
			continue
		vus += 1
		if not ("super()" in corps or "_laisser_butin" in corps) and chemin not in SANS_BUTIN:
			fautifs.append(chemin)
	_verifier(vus >= 10, "%d morts redéfinies relues" % vus)
	_verifier(fautifs.is_empty(), "aucune mort redéfinie n'oublie le butin (%s)" % ", ".join(fautifs))


func _scripts(dossier: String) -> Array[String]:
	var trouves: Array[String] = []
	for nom in DirAccess.get_files_at(dossier):
		if nom.ends_with(".gd"):
			trouves.append(dossier.path_join(nom))
	for nom in DirAccess.get_directories_at(dossier):
		trouves.append_array(_scripts(dossier.path_join(nom)))
	return trouves


func _fonction(texte: String, nom: String) -> String:
	var debut := texte.find("\nfunc %s(" % nom)
	if debut < 0:
		return ""
	var lignes := PackedStringArray()
	for ligne in texte.substr(debut + 1).split("\n").slice(1):
		if ligne != "" and not ligne.begins_with("\t"):
			break
		lignes.append(ligne.get_slice("#", 0))
	return "\n".join(lignes)


func _est_un_ennemi(chemin: String) -> bool:
	for i in 10:
		if chemin == SCRIPT_ENNEMI:
			return true
		var tete := FileAccess.get_file_as_string(chemin).get_slice("\nfunc ", 0)
		if not "extends \"" in tete:
			return false
		chemin = tete.get_slice("extends \"", 1).get_slice("\"", 0)
	return false


# --- Chacun chez lui ------------------------------------------------------------------------

func _butin_garm() -> void:
	for facon: String in ["F", "clic"]:
		_oublier_les_gains()
		await _a_l_etape("8", "garm")
		await _par_la_porte("cour_de_garm")
		var garm := await _tuer_garm()
		await _prendre(garm, "ennemi:garm", facon)
		await _rentrer()


func _tuer_garm() -> Node3D:
	var garm: Node3D = _passage().monde.combat.garm
	var depuis := _lignes.size()
	_placer(garm.global_position + garm.avant() * 10.0 + Vector3.UP * 0.2)
	await _jusqu_a(func() -> bool: return garm.en_combat() and garm.fait_quoi != garm.Garm.SE_LEVE, 12.0)
	await _au_contact(garm)
	await _secondes(1.0)
	_verifier(not garm.est_vivant(), "Garm est mort")
	_verifier(_bourses_de("garm#", depuis) == 1, "sa bourse est reçue une seule fois")
	return garm


func _butin_orages() -> void:
	for facon: String in ["F", "clic"]:
		_oublier_les_gains()
		await _a_l_etape("7", "gardien")
		await _prendre(await _tuer_le_gardien(), "ennemi:gardien_orages", facon)


func _tuer_le_gardien() -> Node3D:
	var lieu := Lieu.trouver(self, "orages")
	if lieu.etape == "calme":
		lieu.passer_a("orage")
	_placer_au_sol(lieu.global_position + Vector3(0.0, 0.0, 6.0))
	var depuis := _lignes.size()
	_verifier(await _jusqu_a(func() -> bool: return lieu.etape == "combat", 10.0), "le combat commence")
	var gardien: Node3D = lieu.gardien
	await _jusqu_a(func() -> bool: return gardien.fait_quoi == gardien.Gardien.MARCHE, 8.0)
	await _au_contact(gardien)
	await _secondes(1.0)
	_verifier(not gardien.est_vivant(), "le gardien des orages est mort")
	_verifier(_bourses_de("gardien_orages#", depuis) == 1, "sa bourse est reçue une seule fois")
	return gardien


func _butin_roi() -> void:
	for facon: String in ["F", "clic"]:
		_oublier_les_gains()
		await _a_l_etape("9", "roi")
		var lieu := Lieu.trouver(self, "tumulus")
		await _jusqu_a(func() -> bool: return lieu._pret and lieu.etape == "dort", 10.0)
		_placer(lieu.to_global(Vector3(0.0, 0.1, -5.3)))
		await _secondes(0.5)
		_heros().get_node("CombatJoueur").intouchable = false  # sinon ses mains ne prennent rien
		_verifier(lieu.prendre_la_couronne(), "la couronne prise")
		await _jusqu_a(func() -> bool: return lieu.etape == "eveille" and lieu.cerveau.temps == lieu.cerveau.Temps.CHERCHE, 20.0)
		var roi: CharacterBody3D = lieu.roi
		# Il tombe une première fois, puis se relève (roi.gd).
		for i in 60:
			if not is_instance_valid(roi) or not roi.est_vivant():
				break
			if not lieu.cerveau.temps in [lieu.cerveau.Temps.TOMBE, lieu.cerveau.Temps.SE_LEVE, lieu.cerveau.Temps.APPELLE]:
				await _au_contact(roi)
			await _secondes(0.5)
		_verifier(is_instance_valid(roi) and not roi.est_vivant(), "le roi est mort")
		await _prendre(roi, "ennemi:roi_du_tumulus", facon)
		await _fermer_et_rouvrir()


# Cethiel, puis Vorndrak : elle ne laisse rien tant que le Sorcier peut la relever.
func _butin_dragons() -> void:
	_oublier_les_gains()
	Horloge.imposee = 1
	await _a_l_etape("13", "cethiel")
	var horloge := get_first_node_in_group("horloge_du_monde")
	_placer_au_sol(Vector3(67.0, 0.0, -104.0))
	_verifier(await _jusqu_a(func() -> bool: return horloge.etat("dragons") != Horloge.ATTENTE, 20.0), "la scène appelle les dragons")
	horloge.avancer(maxf(float(horloge.dans("dragons")), 0.0) + 0.5)
	var evenement := get_first_node_in_group("evenement_manche")
	_verifier(await _jusqu_a(func() -> bool: return int(evenement.memoire.etat.get("etape", 0)) == 2 and not evenement._en_cours, 120.0), "Cethiel est là")
	var cethiel: Node3D = evenement._corps_du_boss()
	for i in 120:
		if not cethiel.est_vivant():
			break
		await _au_contact(cethiel)
		await _secondes(0.5)
	_verifier(not cethiel.est_vivant(), "Cethiel est morte")
	await _secondes(3.0)
	var volant: Node = get_first_node_in_group("dragon_combat")
	for i in 120:
		if volant.cible == null or not volant.cible.est_vivant():
			break
		volant.cible.touchable = true
		volant.cible.plancher = 0
		CoupDonne.porter(volant.cible, ENORME, false)
		await _secondes(0.5)
	_verifier(await _jusqu_a(func() -> bool: return volant.situation == volant.Situation.CADAVRE, 30.0), "Vorndrak s'est écrasé")
	await _prendre(volant.cible, "ennemi:vorndrak", "F")
	await _prendre(cethiel, "ennemi:dragon_boss", "clic")
	Horloge.imposee = 0


# Sac plein : l'objet reste sur le corps, le joueur le lit, fait une place et le prend.
func _butin_sac_plein() -> void:
	_oublier_les_gains()
	await _a_l_etape("8", "garm")
	await _par_la_porte("cour_de_garm")
	var garm := await _tuer_garm()
	var sac: Inventaire = _joueur().inventaire
	var pleines: int = sac.nombre_de_cases() - sac.places_prises()
	sac.ajouter("dague", pleines)
	if garm.butin.is_empty() or not await _s_approcher(garm):
		_verifier(false, "sac plein : le corps de Garm se fouille")
	else:
		await _touche_f()
		await _secondes(0.3)
		_verifier(not garm.butin.is_empty() and garm.has_node("SigneButin"), "sac plein : l'objet reste sur le corps, avec son signe")
	sac.retirer("dague", pleines)
	await _prendre(garm, "ennemi:garm", "F")
	await _rentrer()
