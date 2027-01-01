extends SceneTree
## =============================================================================
## test_navire_fantome.gd — Le navire fantôme : il passe, on monte, on libère, on descend
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_navire_fantome.gd
## La mer n'existe pas encore : il passe au-dessus du sol d'aujourd'hui, le reste est vrai.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const CHEMIN := "user://test_navire_fantome.json"
const PONT := Vector3(-2.4, 3.1, 0.6)       # au milieu du navire, à côté de la chaloupe
const TRAPPE := Vector3(-1.9, 5.7, -8.4)    # contre la trappe
const ATTENDUS := 28

var _nb := 0
var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _navire: Node
var _horloge: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		await physics_frame


func _ouvrir(carte: String) -> void:
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _aller(Cartes.CARTES[carte]["scene"])
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_navire = get_first_node_in_group("navire_fantome")
	_horloge = get_first_node_in_group("horloge_du_monde")
	for i in 20:
		await physics_frame


func _quitter() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.conclure()
	await _aller("res://scenes/accueil.tscn")
	sauvegarde.fermer_carte()


func _placer(ou: Vector3) -> void:
	_corps.velocity = Vector3.ZERO
	_corps.global_position = ou
	_corps.reset_physics_interpolation()


func _a_bord(place: Vector3) -> void:
	_placer(_navire.pont.to_global(place))
	await _secondes(0.4)


func _ici() -> Vector3:
	return _navire.pont.to_local(_corps.global_position)


func _faire_venir() -> void:
	Horloge.imposee = 1
	var refus: String = _horloge.appeler("navire")
	_verifier(refus == "", "il s'annonce « %s »" % refus)
	await _secondes(1.0)
	while _horloge.etat("navire") == Horloge.SIGNES:
		_horloge.avancer(0.5)
	await _secondes(0.2)


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	await _les_autres_cartes()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("navire_fantome", true)
	await _ouvrir("essai")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.personnage.immortel = true
	await _il_passe()
	await _on_tient_dessus()
	await _la_rampe()
	await _l_equipage()
	await _la_trappe()
	await _arrete()
	await _capture()
	_verifier(_nb >= ATTENDUS, "tout a été vérifié : %d sur %d au moins" % [_nb, ATTENDUS])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _les_autres_cartes() -> void:
	print("\n-- Jeanzantest et la carte de jeu : rien ne change --")
	for carte: String in ["jeanzantest", "jeu"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("navire_fantome") and _navire == null, "%s : pas de navire" % carte)
		await _quitter()


func _il_passe() -> void:
	print("\n-- La brume, puis lui --")
	var monde: WorldEnvironment = current_scene.find_children("*", "WorldEnvironment", true, false)[0]
	var avant := monde.environment.fog_depth_end
	_placer(_navire.greve())
	await _faire_venir()
	_verifier(_horloge.etat("navire") == Horloge.LA and _navire.pont != null, "il est là après ses signes")
	await _secondes(3.0)
	_verifier(monde.environment.fog_depth_end < avant * 0.6, "on voit moins loin sur la grève (%.0f m au lieu de %.0f)" % [monde.environment.fog_depth_end, avant])
	var de: float = _navire.pont.global_position.z
	await _secondes(2.0)
	var vitesse := float(_navire.reglages["couloir"]["vitesse"])
	_verifier(absf(_navire.pont.global_position.z - de - 2.0 * vitesse) < 0.1 * vitesse, "il avance de %.1f m par seconde (%.2f m en 2 s)" % [vitesse, _navire.pont.global_position.z - de])


func _on_tient_dessus() -> void:
	print("\n-- Tenir sur un pont qui avance --")
	await _a_bord(PONT)
	var de := _ici()
	_verifier(_navire.a_bord and _corps.is_on_floor(), "à bord, les pieds sur le pont (%.2f m de haut)" % de.y)
	await _secondes(2.0)
	_verifier(_ici().distance_to(de) < 0.1, "debout, il reste à sa place (écart %.2f m)" % _ici().distance_to(de))
	de = _ici()
	Input.action_press("sauter")
	await _secondes(0.05)
	Input.action_release("sauter")
	var haut := 0.0
	for i in 90:
		await physics_frame
		haut = maxf(haut, _ici().y - de.y)
	var ecart := Vector2(_ici().x - de.x, _ici().z - de.z).length()
	_verifier(haut > 0.5 and _corps.is_on_floor(), "il saute (%.1f m) et retombe sur le pont" % haut)
	_verifier(ecart < 0.15, "au même endroit (écart %.2f m)" % ecart)


func _la_rampe() -> void:
	print("\n-- Le mât cassé --")
	_placer(_navire.pont.to_global(Vector3(9.5, 1.4, 3.0)))
	await _secondes(0.3)
	_verifier(not _navire.a_bord, "sur la rampe, il n'est pas encore à bord")
	_corps.tourner(angle_difference(_corps.cap, -PI / 2.0))  # vers le navire
	Input.action_press("avancer")
	await _secondes(1.2)
	Input.action_release("avancer")
	await _secondes(0.6)
	_verifier(_navire.a_bord and _corps.is_on_floor(), "en montant tout droit, il arrive sur le pont %s" % _ici())


func _l_equipage() -> void:
	print("\n-- Les morts --")
	await _a_bord(PONT)
	var plus := 0
	for i in 16:
		await _secondes(1.0)
		if not _navire.pont.porte(_corps):
			await _a_bord(PONT)
		plus = maxi(plus, _navire.equipage.debout())
		_ou_ils_sont(i + 1)
	var tous: Array = _navire.equipage.tous()
	_verifier(tous.size() == 2, "un harponneur et un gabier (%d)" % tous.size())
	_verifier(plus <= 3, "jamais plus de trois debout (%d)" % plus)
	_verifier(tous.all(_navire.pont.porte), "ils sont toujours sur le pont")
	for mort: Node in tous:
		mort.subir_degats(10000000)
	await _secondes(1.0)
	_verifier(_navire.equipage.debout() == 0, "ils tombent")
	_verifier(_navire.equipage.tous().all(_navire.pont.porte), "leurs corps restent à bord")
	_verifier(int(_horloge.garde("navire").get("montees", 0)) == 1, "la prochaine troupe sera une autre")


# Celui qui n'est plus à bord : à quelle seconde, et où.
func _ou_ils_sont(seconde: int) -> void:
	for mort: Node3D in _navire.equipage.tous():
		if not _navire.pont.porte(mort):
			print("    à %d s, %s hors du pont en %s, état %d" % [seconde, mort.id_pnj, _navire.pont.to_local(mort.global_position), mort.etat])


func _la_trappe() -> void:
	print("\n-- La trappe clouée --")
	await _a_bord(PONT)
	_verifier(not _navire.trappe.clic_droit(), "de loin, rien ne se passe")
	await _a_bord(TRAPPE)
	var avant: int = _navire.coups
	_verifier(_navire.trappe.clic_droit(), "à côté, il se met à l'œuvre")
	await _secondes(1.7)
	_verifier(_navire.trappe.planches.size() == _navire.pont.nombre_de_planches - 1 and _navire.coups == avant + 1,
		"une planche cède, la cloche sonne aussitôt")
	await _a_bord(PONT)
	await _secondes(2.0)
	_verifier(not _navire.trappe.arrache and _navire.trappe.planches.size() == _navire.pont.nombre_de_planches - 1,
		"parti, il s'arrête ; la planche arrachée le reste")
	await _a_bord(TRAPPE)
	_navire.trappe.clic_droit()
	await _secondes(1.6 * _navire.trappe.planches.size() + 0.3)
	_verifier(_navire.trappe.planches.is_empty(), "les autres cèdent toutes seules")
	for i in 20:
		if int(_horloge.garde("navire").get("sauves", 0)) == 3:
			break
		await _secondes(1.0)
	_verifier(int(_horloge.garde("navire").get("sauves", 0)) == 3 and _navire.dessous == 0,
		"trois captifs sont à terre (%d)" % int(_horloge.garde("navire").get("sauves", 0)))


func _arrete() -> void:
	print("\n-- /stop --")
	_horloge.arreter()
	await _secondes(0.5)
	_verifier(_navire.pont == null and not is_instance_valid(_navire.equipage), "plus de navire ni d'équipage")
	_verifier(_corps.global_position.distance_to(_navire.greve()) < 3.0, "le héros est reposé sur la grève")


func _capture() -> void:
	print("\n-- Rester après le troisième coup --")
	await _faire_venir()
	_navire.temps = _navire.duree_du_trajet() - 1.0
	_navire._prochain = _navire.temps + 0.5
	_navire.coups = 2
	await _a_bord(PONT)
	_joueur.personnage.immortel = false
	var mort := false
	for i in 14 * 60:
		await physics_frame
		mort = mort or not _joueur.personnage.est_vivant()
		if _horloge.etat("navire") == Horloge.ATTENTE:
			break
		if not mort and _joueur.personnage.obtenir_pv() < _joueur.personnage.obtenir_pv_max():
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
	_verifier(mort and _corps.get_node("CombatJoueur").derniere_attaque == "Capturé par le navire fantôme", "il est capturé")
	_verifier(_horloge.etat("navire") == Horloge.ATTENTE, "et le monde passe à la suite")
