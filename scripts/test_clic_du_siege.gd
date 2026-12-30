extends SceneTree
## =============================================================================
## test_clic_du_siege.gd — Tout ce qui se clique au grand siège, par le vrai clic droit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_clic_du_siege.gd [-- essai]
## Sur la vraie carte du grand siège : à chaque moment (l'attente, les échelles, le bélier, l'aube),
## chaque zone qui a quelque chose à offrir (le brasero du signal, les étais, les pierres, le
## chaudron, la barricade, l'échelle avec un squelette dessus, l'huile, la herse, le feu d'un poste,
## la porte, le coffre) est cliquée depuis trois places où un joueur se tiendrait : appui et
## relâchement du bouton droit, à l'écran, par Dialogue. Le clic doit la servir, jamais « Trop
## loin ». Puis ce qui ne se fait plus dit sa vraie raison.
## « -- essai » : sur la carte d'essai, chaque zone des quêtes qui offre quelque chose, depuis trois
## places : le clic lui revient (sans la cliquer : cela changerait la partie). Code 1 si échec.

const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Cartes := preload("res://scripts/cartes.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const PLACES := 3

var _echecs := 0
var _lignes: Array[String] = []
var _heros: CharacterBody3D
var _oeil: Camera3D
var _nuit: Node3D


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Nuit.sans_perte = true
	if "essai" in OS.get_cmdline_user_args():
		await _carte_d_essai()
	else:
		await _grand_siege()
	print("CLIC DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages("")
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 60 * 90:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _images(120)
	_heros = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	_oeil = Camera3D.new()
	_oeil.fov = 70.0
	current_scene.add_child(_oeil)
	_oeil.make_current()


# --- Le grand siège ---------------------------------------------------------------------

func _grand_siege() -> void:
	await _ouvrir("grand_siege")
	_nuit = current_scene.nuit
	_verifier(_nuit != null and _nuit.attente(), "la carte du siège est ouverte, la nuit attend")
	print("-- Pendant l'attente --")
	var vus := await _cliquer_tout()
	for voulu in ["allumer le feu du signal", "étayer la porte", "monter des pierres", "remplir le chaudron", "dresser la barricade"]:
		_verifier(vus.any(func(t: String) -> bool: return voulu in t), "essayé : %s" % voulu)

	print("-- Aux échelles --")
	_nuit._passer(_nuit.Acte.ECHELLES)
	_nuit.heure = 91.0
	_nuit._attente_echelle = 1000.0
	_nuit.preparatifs.faits.append("huile")  # rempli pendant l'attente : on peut verser
	var milieu: Node3D = _nuit.postes[1]
	milieu.dresser(3)
	var est: Node3D = _nuit.postes[2]
	est.est_pris = true  # son feu éteint, personne autour : on peut le rallumer
	for i in 60 * 30:
		await physics_frame
		if milieu.echelle == milieu.Echelle.POSEE and milieu._grimpeurs.any(func(g: Dictionary) -> bool: return g["part"] > 0.55 and g["part"] < 0.8):
			break
	_verifier(milieu.echelle == milieu.Echelle.POSEE and milieu.grimpent() >= 1, "l'échelle du milieu est posée, un squelette y monte")
	_verifier(milieu.renversable(), "un squelette qui monte ne la garde pas : elle se renverse encore")
	vus = await _cliquer_tout()
	for voulu in ["renverser l'échelle", "verser l'huile", "lâcher la herse", "rallumer le feu"]:
		_verifier(vus.any(func(t: String) -> bool: return voulu in t), "essayé : %s" % voulu)
	var cible: Node3D = _ciblage().cible_actuelle()
	_verifier(cible == null or not cible in milieu._grimpeurs.map(func(g: Dictionary) -> Variant: return g["ennemi"]),
		"cliquer l'échelle ne prend pas pour cible le squelette qui y monte (cible : %s)" % (cible.name if cible != null else "aucune"))
	await _refus_du_chaudron_et_du_signal()

	print("-- Au bélier --")
	_nuit.aller_au_moment(PackedStringArray(["belier"]))
	for i in 60 * 30:
		await physics_frame
		if _nuit.belier_la():
			break
	vus = await _cliquer_tout()
	_verifier(vus.any(func(t: String) -> bool: return "remettre un étai" in t), "essayé : remettre un étai")

	print("-- À l'aube --")
	_nuit.recommencer()
	await _images(10)
	_nuit._voir_l_aube()
	await _images(60 * (int(_nuit.reglages["recompense"]["apres_s"]) + 2))
	_verifier(_nuit.coffre != null, "le coffre de l'aube est là")
	if _nuit.coffre != null:
		await _cliquer(_nuit.coffre, "le coffre de l'aube", func() -> void:
			if _nuit.coffre.fenetre != null and _nuit.coffre.fenetre.est_ouverte():
				_nuit.coffre.fenetre.fermer())


func _ciblage() -> Node:
	return _heros.get_node("Ciblage")


# Chaque zone de la nuit qui offre quelque chose maintenant, depuis trois places. Rend leurs textes.
func _cliquer_tout() -> Array[String]:
	var textes: Array[String] = []
	var zones := _nuit.find_children("ZoneACliquer", "Area3D", true, false).filter(func(z: Node) -> bool: return z.offre())
	for zone: Area3D in zones:
		if not is_instance_valid(zone) or not zone.offre():
			continue
		var texte: String = zone.texte.call()
		textes.append(texte)
		await _cliquer(zone, texte, func() -> void: _nuit.effort.couper("essai suivant"))
	return textes


# Trois places à portée, le vrai clic droit depuis chacune : il doit servir l'objet.
func _cliquer(objet: Node3D, nom: String, apres: Callable) -> void:
	var places := _places(objet)
	_verifier(places.size() >= PLACES, "%s : %d places où se tenir trouvées autour" % [nom, places.size()])
	for ici: Vector3 in places:
		_poser(ici)
		await _images(2)
		var vise := _visee(objet)
		_viser(ici, vise)
		await _images(1)
		var point := _oeil.unproject_position(vise)
		var avant := _lignes.size()
		var sous := ToucheFouiller.sous(current_scene, point)
		await _clic_droit(point)
		var dit := _lignes.slice(avant).filter(func(l: String) -> bool: return "[clic_droit]" in l)
		var servi := dit.any(func(l: String) -> bool: return l.ends_with(": utilisé") or ": utilisé" in l)
		_verifier(servi, "%s, de %s à %.1f m : %s" % [nom, Vector3(ici).snappedf(0.1), _distance(objet),
			dit[-1].strip_edges() if not dit.is_empty() else "aucune ligne de clic (sous le curseur : %s)" % sous])
		apres.call()
		await _images(2)


func _distance(objet: Node3D) -> float:
	return objet.distance(_heros) if objet.has_method("distance") else _heros.global_position.distance_to(objet.global_position)


func _clic_droit(point: Vector2) -> void:
	var dialogue: Node = current_scene.get_node("Dialogue")
	for appuye: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = point
		dialogue._unhandled_input(clic)
	await _images(2)


func _poser(ici: Vector3) -> void:
	_heros.global_position = ici
	_heros.velocity = Vector3.ZERO


# Où viser : le milieu de sa boîte, ou le squelette qui monte à l'échelle (le cas de #1106).
func _visee(objet: Node3D) -> Vector3:
	var poste := objet.get_parent().get_parent() if objet.get_parent() != null else null
	if poste != null and poste.get("_grimpeurs") != null:
		for g: Dictionary in poste._grimpeurs:
			if is_instance_valid(g["ennemi"]) and g["part"] > 0.5 and g["part"] < 1.0:
				return g["ennemi"].global_position + Vector3.UP * 1.2
	var taille: Vector3 = objet.get("taille") if objet.get("taille") != null else Vector3.ONE
	return objet.to_global(Vector3(0.0, taille.y / 2.0, 0.0))


# L'œil derrière la tête du héros, tourné vers l'objet, comme la caméra du jeu.
func _viser(ici: Vector3, vise: Vector3) -> void:
	var tete := ici + Vector3.UP * 1.6
	var sens := Vector3(vise.x - tete.x, 0.0, vise.z - tete.z).normalized()
	_oeil.global_position = tete - sens * 1.6 + Vector3.UP * 0.5
	_oeil.look_at(vise)
	_oeil.make_current()


# Autour de l'objet, des places où l'on tient debout, libres, à portée, d'où on le voit.
func _places(objet: Node3D) -> Array[Vector3]:
	var vise := _visee(objet)
	var taille: Vector3 = objet.get("taille") if objet.get("taille") != null else Vector3.ONE
	var portee: float = objet.get("portee") if objet.get("portee") != null else 2.5
	var rayon := maxf(taille.x, taille.z) * 0.5 * objet.global_basis.get_scale().x + minf(0.9, portee * 0.4)
	var espace := current_scene.get_world_3d().direct_space_state
	var trouvees: Array[Vector3] = []
	for k in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0 + 0.2)
		var haut := Vector3(vise.x, objet.global_position.y + 2.5, vise.z) + sens * rayon
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 6.0, Calques.OBSTACLES))
		if sol.is_empty() or sol["normal"].y < 0.7:
			continue
		var ici: Vector3 = sol["position"] + Vector3.UP * 0.05
		if absf(ici.y - objet.global_position.y) > 2.0:
			continue
		_poser(ici)
		if _heros.test_move(_heros.global_transform, Vector3.ZERO, null, 0.001, false):
			continue
		if _distance(objet) > portee - 0.2:
			continue
		var vue := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 1.6, vise, Calques.OBSTACLES)
		var mur := espace.intersect_ray(vue)
		if not mur.is_empty() and (mur["position"] as Vector3).distance_to(vise) > maxf(taille.x, taille.z) * 0.6 + 0.4:
			continue
		trouvees.append(ici)
		if trouvees.size() == PLACES:
			break
	return trouvees


# Ce qui ne se fait plus dit pourquoi, pas « Trop loin ».
func _refus_du_chaudron_et_du_signal() -> void:
	print("-- Ce qui ne se fait plus --")
	var prep: Node3D = _nuit.preparatifs
	prep.faits.erase("huile")
	for cas: Array in [["huile", "le chaudron"], ["signal", "le brasero du signal"]]:
		var zone: Area3D = null
		for z: Node in prep.find_children("ZoneACliquer", "Area3D", true, false):
			if z.raison() != "" and (z.global_position.distance_to(_place_de(prep, cas[0])) < 1.0):
				zone = z
		_verifier(zone != null, "%s a une raison de refuser : %s" % [cas[1], zone.raison() if zone != null else "aucune"])
		if zone == null:
			continue
		var places := _places(zone)
		if places.is_empty():
			continue
		_poser(places[0])
		var vise := _visee(zone)
		_viser(places[0], vise)
		await _images(2)
		var point := _oeil.unproject_position(vise)
		var sous := ToucheFouiller.sous(current_scene, point)
		var avant := _lignes.size()
		await _clic_droit(point)
		var dit := _lignes.slice(avant).filter(func(l: String) -> bool: return "[clic_droit]" in l)
		_verifier(sous != null and sous.pourquoi_pas().begins_with("trop tard") and not dit.is_empty() and "trop tard" in dit[-1],
			"%s après l'attente : « %s »" % [cas[1], dit[-1].strip_edges() if not dit.is_empty() else "rien"])


func _place_de(prep: Node3D, nom: String) -> Vector3:
	var p: Array = prep._regles[nom]["ou"]
	return Vector3(p[0], p[1], p[2])


# --- La carte d'essai -------------------------------------------------------------------

func _carte_d_essai() -> void:
	await _ouvrir("essai")
	var zones := current_scene.find_children("ZoneACliquer", "Area3D", true, false).filter(func(z: Node) -> bool: return z.offre())
	print("-- Carte d'essai : %d zones offrent quelque chose --" % zones.size())
	var butin: Node = ToucheFouiller.butin_joueur(current_scene)
	for zone: Area3D in zones:
		var places := _places(zone)
		var nom := "%s (%s)" % [zone.texte.call(), zone.get_parent().name]
		if places.is_empty():
			print("   %s : aucune place autour, pas essayé" % nom)
			continue
		for ici: Vector3 in places:
			_poser(ici)
			await _images(2)
			var vise := _visee(zone)
			_viser(ici, vise)
			await _images(1)
			var point := _oeil.unproject_position(vise)
			var sous := ToucheFouiller.sous(current_scene, point)
			_verifier(sous == zone and zone.a_portee() and butin.premier_sous(point) == butin.Vise.OBJET,
				"%s, de %s à %.1f m : le clic lui revient (%s)" % [nom, Vector3(ici).snappedf(0.1), zone.distance(_heros),
				"à portée" if zone.a_portee() else zone.pourquoi_pas()])
