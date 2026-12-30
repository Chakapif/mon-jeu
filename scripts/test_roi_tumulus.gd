extends SceneTree
## =============================================================================
## test_roi_tumulus.gd — Le roi endormi ne se combat pas, la couronne ne se rend pas par erreur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_roi_tumulus.gd
##   … -- --seulement=endormi,rendre,rassis
## Sur la vraie carte d'essai, avec les vrais clics et la vraie touche F. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const Roi := preload("res://scripts/lieux/tumulus/roi.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const PARTIES := ["endormi", "rendre", "rassis", "journal"]

var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage
var _lieu: Node3D
var _porteur: Node
var _debug: Node
var _journal: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var parties: Array = PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seulement="):
			parties = Array(argument.get_slice("=", 1).split(","))
	root.get_node("Sauvegarde").actif = false
	_perso = root.get_node("Joueur").personnage
	_ouvrir_le_journal()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	_lieu = Lieu.trouver(self, "tumulus")
	_verifier(_lieu != null, "carte d'essai : le tumulus existe")
	if _lieu != null:
		await _attendre(func() -> bool: return _lieu._pret, 5.0)
		_porteur = Porteur.de(_joueur)
		for partie: String in parties:
			print("-- ", partie, " --")
			await call("_tester_" + partie)
	_fermer_le_journal()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------------

func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false


func _poser(x: float, z: float) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = _lieu.to_global(Vector3(x, 0.1, z))
	_joueur.reset_physics_interpolation()


# Devant le trône, tourné vers lui, la caméra derrière.
func _face_au_roi(x := 0.0, z := -4.4) -> void:
	_poser(x, z)
	var vers: Vector3 = _lieu.roi.global_position - _joueur.global_position
	_joueur.tourner(angle_difference(_joueur.cap, atan2(vers.x, vers.z)))
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	await _images(10)


func _neuf() -> void:
	_perso.restaurer_tout()
	if _porteur.porte() != null:
		_porteur.perdre()
	_joueur.get_node("Ciblage").perdre()
	Lieu.commande(PackedStringArray(["tumulus", "dort"]), self)
	await _images(20)


# Un vrai clic droit bref, à ce point de l'écran.
func _clic_droit(point: Vector2) -> void:
	for presse: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.position = point
		clic.global_position = point
		clic.pressed = presse
		Input.parse_input_event(clic)
		await _images(2)
	await _images(4)


func _touche_f(presse: bool) -> void:
	var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
	touche.pressed = presse
	Input.parse_input_event(touche)


func _ecran(ou: Vector3) -> Vector2:
	return get_root().get_camera_3d().unproject_position(ou)


func _buste_du_roi() -> Vector3:
	return _lieu.roi.global_position + Vector3.UP * 1.1


func _lignes() -> String:
	return FileAccess.get_file_as_string(_journal._chemin_fichier)


# --- 1. Endormi, il ne se cible pas et ne se blesse pas -------------------------------------------

func _tester_endormi() -> void:
	await _neuf()
	await _face_au_roi()
	var roi: CharacterBody3D = _lieu.roi
	var ciblage: Node = _joueur.get_node("Ciblage")
	_verifier(_lieu.etape == "dort" and _lieu.cerveau.temps == Roi.Temps.ASSIS and roi.epargne != "",
		"il dort, épargné : « %s »" % roi.epargne)
	_verifier(not roi.get_node("BarreVie").visible, "aucune barre rouge")
	ciblage.attaquer(roi)
	_verifier(ciblage.cible_actuelle() == null, "on ne peut pas le prendre pour cible")
	var point := _ecran(_buste_du_roi())
	_verifier(ciblage.ennemi_sous(point) == null, "le curseur sur lui ne vise pas d'ennemi")
	_verifier(current_scene.get_node("Dialogue").personnage_sous(point) == null, "ni de personnage")
	var sous := ToucheFouiller.sous(_joueur, point)
	_verifier(sous == _lieu.couronne.zone, "le clic sur lui va à sa couronne : %s" % (sous.get_path() if sous != null else "rien"))
	var pv: int = roi.personnage.obtenir_pv()
	roi.subir_degats(500)
	CoupDonne.porter(roi, 900)
	_verifier(roi.personnage.obtenir_pv() == pv, "aucun coup ne le blesse : %d puis %d" % [pv, roi.personnage.obtenir_pv()])
	await _clic_droit(point)
	_verifier(_porteur.porte() == _lieu.couronne, "le clic droit sur lui prend la couronne")
	_verifier(ciblage.cible_actuelle() == null, "et ne l'a pas pris pour cible")
	_verifier(_lieu.engage and _lieu.etape == "eveille", "le combat commence")
	_verifier(await _attendre(func() -> bool: return roi.epargne == "", 3.0), "levé, il redevient un ennemi")
	await _attendre(func() -> bool: return _lieu.cerveau.temps == Roi.Temps.CHERCHE, 4.0)
	_verifier(roi.get_node("BarreVie").visible, "debout, sa barre se voit")
	ciblage.choisir(roi)
	_verifier(ciblage.cible_actuelle() == roi, "debout, il se cible")
	# Par F, sans clic : le même roi endormi.
	await _neuf()
	await _face_au_roi()
	_touche_f(true)
	await _images(3)
	_touche_f(false)
	await _images(3)
	_verifier(_porteur.porte() == _lieu.couronne and _joueur.get_node("Ciblage").cible_actuelle() == null, "F la prend aussi")


# --- 2. Elle ne se rend pas par erreur -------------------------------------------------------

func _tester_rendre() -> void:
	await _neuf()
	await _face_au_roi()
	var point := _ecran(_lieu.couronne.global_position)
	await _clic_droit(point)
	_verifier(_porteur.porte() == _lieu.couronne, "un clic droit la prend")
	await _images(50)
	await _clic_droit(point)
	_verifier(_porteur.porte() == _lieu.couronne and _lieu.engage, "un second clic au même endroit ne la rend pas")
	_touche_f(true)
	await _images(90)
	_touche_f(false)
	await _images(3)
	_verifier(_porteur.porte() == _lieu.couronne and _lieu.engage, "F gardé dans les dix premières secondes : refusé")
	# Loin de lui jusqu'à dix secondes de combat.
	_poser(0.0, 5.0)
	await _attendre(func() -> bool:
		_perso.restaurer_tout()
		return _lieu.duree >= float(_lieu.fiche["rendre"]["pas_avant_s"]) + 0.5, 15.0)
	await _attendre(func() -> bool:
		_perso.restaurer_tout()
		return _lieu.cerveau.temps == Roi.Temps.CHERCHE, 5.0)
	# Figé le temps du geste : un coup qui tombe ferait lâcher la couronne, ce n'est pas l'essai.
	_lieu.roi.set_physics_process(false)
	_poser(1.0, -5.6)
	await _images(2)
	_touche_f(true)
	await _images(6)
	_touche_f(false)
	await _images(3)
	_verifier(_porteur.porte() == _lieu.couronne and _lieu.engage, "F appuyé bref : pas rendue")
	_perso.restaurer_tout()
	_touche_f(true)
	await _images(roundi(float(_lieu.fiche["rendre"]["garder_f_s"]) * 60.0) + 15)
	_touche_f(false)
	_verifier(_porteur.porte() == null and not _lieu.couronne.prenable, "F gardé près de lui : rendue")
	_lieu.roi.set_physics_process(true)
	_verifier(await _attendre(func() -> bool: return not _lieu.engage, 8.0), "il se rassoit et tout s'arrête")


# --- 3. Rassis juste après son réveil, il est sur son siège -----------------------------------------

func _tete_du_roi() -> float:
	var os: Skeleton3D = _lieu.roi.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	return _lieu.to_local(os.global_transform * os.get_bone_global_pose(os.find_bone("head")).origin).y


func _sur_son_siege(quoi: String, tete_assis: float) -> void:
	var cerveau: Node = _lieu.cerveau
	var plus_bas: float = _lieu.fiche["roi"]["assis_plus_bas_m"]
	_verifier(cerveau.temps == Roi.Temps.ASSIS and _lieu.roi.global_position.distance_to(cerveau._trone.origin) < 0.05,
		"%s : il est assis à sa place" % quoi)
	_verifier(absf(_lieu.roi.modele_racine.position.y + plus_bas) < 0.02,
		"%s : son corps est sur l'assise, à %.2f m" % [quoi, _lieu.roi.modele_racine.position.y])
	_verifier(absf(_tete_du_roi() - tete_assis) < 0.15, "%s : tête à %.2f m, comme endormi (%.2f m)" % [quoi, _tete_du_roi(), tete_assis])
	_verifier(_lieu.roi.epargne != "" and not _lieu.roi.get_node("BarreVie").visible, "%s : épargné, sans barre" % quoi)


func _tester_rassis() -> void:
	await _neuf()
	await _face_au_roi()
	var tete_assis := _tete_du_roi()
	_lieu.couronne.zone.clic_droit()
	_verifier(await _attendre(func() -> bool: return _lieu.cerveau.temps == Roi.Temps.SE_LEVE, 3.0), "il se lève")
	await _images(6)
	_lieu.cerveau.rentrer()  # ce que fait une couronne rendue
	await _images(90)
	_sur_son_siege("rassis en se levant", tete_assis)
	_verifier(not _lieu.engage, "le combat est fini")
	var image := OS.get_environment("IMAGE_ROI")
	if image != "":
		_porteur.perdre()
		await _face_au_roi(0.6, -3.6)
		await _images(30)
		get_root().get_texture().get_image().save_jpg(image, 0.9)
		print("  image : ", image)
	# /lieu tumulus dort, juste après son réveil.
	await _neuf()
	_lieu.couronne.zone.clic_droit()
	await _attendre(func() -> bool: return _lieu.cerveau.temps == Roi.Temps.SE_LEVE, 3.0)
	await _images(6)
	Lieu.commande(PackedStringArray(["tumulus", "dort"]), self)
	await _images(60)
	_sur_son_siege("/lieu tumulus dort", tete_assis)
	_verifier(_lieu.couronne.libre() and _lieu.couronne.prenable, "la couronne est sur ses genoux, à prendre")
	# Le bouton de la quête 9 : la même commande.
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/histoire/09_le_roi_sans_couronne.json"))
	var commande: String = fiche.get("a_tester", {}).get("commande", "")
	_verifier(commande == "/lieu tumulus dort", "le bouton de la quête 9 joue « %s »" % commande)
	_lieu.couronne.zone.clic_droit()
	await _attendre(func() -> bool: return _lieu.cerveau.temps == Roi.Temps.SE_LEVE, 3.0)
	await _images(6)
	var Commandes: GDScript = load("res://scripts/commandes_terminal.gd")
	print("  ", Commandes.executer(commande))
	_porteur.perdre()
	await _images(60)
	_sur_son_siege("bouton de la quête 9", tete_assis)


# --- Journal ----------------------------------------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_journal() -> void:
	var texte := _lignes()
	for quoi: String in ["épargné : endormi sur son trône", "clic droit refusé : endormi", "coup de 500 refusé : endormi",
			"ciblage refusé : endormi", "couronne prise", "couronne pas rendue : trop tôt", "couronne pas rendue : F lâché",
			"couronne rendue après", "de nouveau à combattre", "roi du tumulus : se lève", "roi du tumulus : assis sur son trône"]:
		_verifier(quoi in texte, "le journal dit : %s" % quoi)


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
