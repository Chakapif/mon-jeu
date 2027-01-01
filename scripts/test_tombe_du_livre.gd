extends SceneTree
## =============================================================================
## test_tombe_du_livre.gd — La tombe du Livre : on y entre par la porte de Morvan, on en revient
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tombe_du_livre.gd
## Sur la vraie carte d'essai. Le ciel ouvert (mort:vorndrak), les portes de Morvan (quête 12)
## s'ouvrent dans la cour ; le héros entre dans celle de Naneferkaptah. Dans la tombe : il arrive
## au sol, face au rayon ; les colonnes, les morts dans le noir ; la règle (un mort ne se blesse
## que dans la lumière) ; puis le portail du retour le ramène dans la cour, au sol. Les hauteurs
## sont mesurées et écrites (le sol de la carte change souvent). Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const PortailsDeMorvan := preload("res://scripts/histoire/acte3/portails_de_morvan.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const MONDE := "tombe_du_livre"
const COUR := Vector2(90.0, 6.0)  # le milieu du château (test_portails_de_morvan.gd)

var _joueur: CharacterBody3D
var _lignes: Array[String] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== La tombe du Livre ===")
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _images(60)
	_joueur = get_first_node_in_group("joueur") as CharacterBody3D
	root.get_node("Joueur").personnage.invulnerable = true
	var fiche: Dictionary = PassageMonde.mondes().get(MONDE, {})
	_verifier(not fiche.is_empty() and ResourceLoader.exists(str(fiche.get("scene", ""))), "mondes.json : la tombe et sa scène")
	if fiche.is_empty():
		_finir()
		return
	_mesurer_sous_la_tombe(fiche["place"])
	var porte := await _la_porte_de_morvan()
	if porte != null:
		await _entrer(porte)
		if PassageMonde.de(_joueur).nom == MONDE:
			await _visiter()
			await _revenir()
	_finir()


func _finir() -> void:
	root.get_node("Joueur").personnage.invulnerable = false
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _a_vu(morceau: String) -> bool:
	return _lignes.any(func(t: String) -> bool: return t.contains(morceau))


# Le sol de la carte : le relief, ou ce qui est bâti dessus (la cour du château est un dallage).
func _sol(x: float, z: float) -> Variant:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 300.0, z))
	if y != null:
		return y
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(x, 300.0, z), Vector3(x, -50.0, z))
	if is_instance_valid(_joueur):
		rayon.exclude = [_joueur.get_rid()]
	var touche: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(rayon)
	return null if touche.is_empty() else float(touche["position"].y)


# Le sol de la carte là où la tombe est posée : rien ne doit la traverser.
func _mesurer_sous_la_tombe(place: Array) -> void:
	var touches := []
	for dx: float in [-20.0, 0.0, 20.0]:
		for dz: float in [-40.0, -12.0, 16.0]:
			var y: Variant = _sol(float(place[0]) + dx, float(place[2]) + dz)
			if y != null and float(y) > float(place[1]) - 2.0:
				touches.append("(%.0f, %.0f) à %.1f m" % [float(place[0]) + dx, float(place[2]) + dz, float(y)])
	print("   sol de la carte sous la tombe : ", touches if not touches.is_empty() else "rien")
	_verifier(touches.is_empty(), "aucun sol de la carte ne monte dans la tombe, posée à %s %s" % [place, touches])


# Les dalles de la cour, cherchées de quinze mètres : sous ce qui flotte très haut au-dessus d'elle.
func _dalles(x: float, z: float) -> Variant:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(x, 15.0, z), Vector3(x, -5.0, z), 1, [_joueur.get_rid()])
	var touche := root.get_world_3d().direct_space_state.intersect_ray(rayon)
	return touche["position"].y if not touche.is_empty() else null


func _la_porte_de_morvan() -> Node3D:
	root.get_node("Histoire")._commande({"numero": "14", "etape": "livre"})  # elle ne s'allume qu'à son étape
	await _images(5)
	var y: Variant = _dalles(COUR.x, COUR.y)
	_verifier(y != null and absf(float(y)) < 3.0, "le sol de la cour est sous ses pieds (%s)" % y)
	print("   sol de la cour en %s : %s m" % [COUR, y])
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, Vector3(COUR.x, (0.0 if y == null else float(y)) + 0.3, COUR.y)))
	await _images(20)
	var ici := _joueur.global_position
	var portes: Node3D = PortailsDeMorvan.poser(root, root.get_node("Histoire").deroulement, ici + Vector3.FORWARD * 9.0, Vector3.FORWARD)
	await _images(5)
	var la: Dictionary = {}
	for p: Dictionary in portes.portails:
		if str(p["fiche"]["id"]) == "naneferkaptah":
			la = p
	_verifier(not la.is_empty(), "le ciel ouvert, la porte de Naneferkaptah est dans la cour")
	if la.is_empty():
		return null
	_verifier(la["ouvert"], "elle est ouverte vers la tombe du Livre")
	_verifier(_a_vu("portail de Morvan : naneferkaptah") and _a_vu("ouvert vers « tombe_du_livre »"), "au journal : ouverte vers « tombe_du_livre »")
	var porte: Node3D = la["noeud"]
	print("   la porte en %s, %.1f m plus haut que le héros" % [porte.global_position.snappedf(0.1), porte.global_position.y - ici.y])
	return porte


func _entrer(porte: Node3D) -> void:
	_joueur.global_position = porte.global_position + Vector3.UP * 0.5
	_joueur.velocity = Vector3.ZERO
	var passage := PassageMonde.de(_joueur)
	_verifier(await _attendre(func() -> bool: return passage.nom == MONDE and not passage._en_route, 8.0),
		"entré dans la porte, le héros est dans la tombe (« %s »)" % passage.nom)
	_verifier(_a_vu("entrée dans le portail de naneferkaptah : vers « tombe_du_livre »"), "au journal : l'entrée")


func _visiter() -> void:
	var tombe: Node3D = PassageMonde.de(_joueur).monde
	await _images(30)
	var pieds := tombe.to_local(_joueur.global_position)
	print("   le héros arrive en %s (repère de la tombe), au sol : %s" % [pieds.snappedf(0.01), _joueur.is_on_floor()])
	_verifier(_joueur.is_on_floor() and absf(pieds.y) < 0.4, "il arrive debout sur le sable, à %.2f m" % pieds.y)
	var vers_le_rayon: Vector3 = tombe._bas - pieds
	var devant := Vector3.FORWARD  # l'arrivée regarde le fond de la salle, vers -z
	_verifier(Vector2(vers_le_rayon.x, vers_le_rayon.z).length() < 20.0 and vers_le_rayon.dot(devant) > 0.0,
		"face au rayon, à %.0f m devant lui" % Vector2(vers_le_rayon.x, vers_le_rayon.z).length())
	_verifier(tombe.colonnes.size() >= 12, "une forêt de colonnes (%d)" % tombe.colonnes.size())
	_verifier(tombe.lumiere != null and tombe.lumiere.shadow_enabled, "un seul rayon de soleil, qui fait de l'ombre")
	_verifier(tombe.ennemis.size() == 4, "quatre morts (%d)" % tombe.ennemis.size())
	_verifier(tombe.ennemis.all(func(e: Variant) -> bool: return is_instance_valid(e) and e.epargne == tombe.OMBRE),
		"dans le noir, ils n'ont pas de corps : épargnés")
	# La règle, sur le premier : dans l'ombre rien ne le blesse, dans le rayon il prend corps.
	var mort: CharacterBody3D = tombe.ennemis[0]
	mort.set_physics_process(false)
	mort.global_position = tombe.to_global(Vector3(-2.75, 0.1, 8.0))
	await _images(5)
	var pv: int = mort.personnage.obtenir_pv()
	mort.subir_degats(40)
	_verifier(mort.personnage.obtenir_pv() == pv and tombe.dans_la_lumiere(mort.global_position + Vector3.UP) == false,
		"dans le noir, un coup le traverse (%d puis %d)" % [pv, mort.personnage.obtenir_pv()])
	mort.global_position = tombe.to_global(tombe._bas + Vector3.UP * 0.1)
	_verifier(await _attendre(func() -> bool: return mort.epargne == "", 1.0), "dans le rayon, il prend corps")
	mort.subir_degats(40)
	_verifier(mort.personnage.obtenir_pv() < pv, "et il se blesse (%d puis %d)" % [pv, mort.personnage.obtenir_pv()])
	mort.global_position = tombe.to_global(Vector3(-2.75, 0.1, -12.0))
	_verifier(await _attendre(func() -> bool: return mort.epargne == tombe.OMBRE, 1.0), "sorti du rayon, il le perd")
	mort.set_physics_process(true)
	for morceau: String in ["salle bâtie", "épargné : dans le noir", "la règle se montre", "de nouveau à combattre", "arrivé dans « tombe_du_livre »"]:
		_verifier(_a_vu(morceau), "au journal : %s" % morceau)


func _revenir() -> void:
	var passage := PassageMonde.de(_joueur)
	var retour: Node3D = passage.portail
	_verifier(retour != null and not retour.verrouille, "le portail du retour est ouvert")
	if retour == null:
		return
	_joueur.global_position = retour.global_position + Vector3.UP * 0.5
	_joueur.velocity = Vector3.ZERO
	_verifier(await _attendre(func() -> bool: return passage.nom == "" and not passage._en_route, 8.0), "par le portail du retour, il revient")
	await _images(30)
	var ici := _joueur.global_position
	var y: Variant = _dalles(ici.x, ici.z)
	print("   revenu en %s, sol de la carte à %s m, au sol : %s" % [ici.snappedf(0.1), y, _joueur.is_on_floor()])
	_verifier(y != null and absf(ici.y - float(y)) < 0.6 and _joueur.is_on_floor(), "revenu dans la cour, debout au sol")
	_verifier(_a_vu("revenu de « tombe_du_livre »"), "au journal : revenu de la tombe")
