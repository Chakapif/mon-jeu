extends "res://scripts/test_donjon_ouvert.gd"
## Les quatre tours du dôme (carte d'essai) : un vrai joueur entre par la porte
## orange, monte l'escalier, fait le tour du cristal, redescend. Le dôme ne change
## pas. Les outils (trajet, caméra) sont ceux du test du donjon.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tour_du_dome.gd
## Code de sortie 1 si un test échoue.

const Dome := preload("res://scripts/dome_magique.gd")
const Suivi := preload("res://outils/suivi_chemins.gd")
const COTES := ["Nord", "Est", "Sud", "Ouest"]
const SOL_TOUR := 1.2
const SOMMET := 33.6

var _dome: Node3D
var _escalier: Node3D


func _lancer() -> void:
	print("\n-- Carte de jeu : inchangée --")
	await _ouvrir("jeu")
	_verifier(not Catalogue.systeme_actif("tours_du_dome") and get_nodes_in_group("dome_magique").is_empty(), "ni dôme, ni tours")

	print("\n-- Carte d'essai, système éteint --")
	# Ici, ils restent dehors. Quand ils entrent : test_ennemis_dans_les_tours.gd.
	Catalogue.choisir_reglages("essai")  # oublie ce qui était forcé
	Catalogue.forcer_systeme("ennemis_dans_les_tours", false)
	Catalogue.forcer_systeme("tours_du_dome", false)
	await _ouvrir("essai")
	var avant := _releve()
	_verifier(_donjon.get_node_or_null("TourDuDome") == null and _donjon.get_node("Cristal").scale.x > 100.0, "tour pleine, grand cristal, comme avant")

	print("\n-- Carte d'essai --")
	Catalogue.forcer_systeme("tours_du_dome", true)
	await _ouvrir("essai")
	_verifier(current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"], "carte d'essai chargée")
	_calmer()
	var apres := _releve()
	_verifier(avant == apres, "dôme, pans, rayons et sommet des cristaux : rien n'a bougé %s" % ["" if avant == apres else [avant, apres]])
	await _tester_les_quatre()
	_choisir("Sud")
	_ouvrir_le_journal()
	await _tester_porte(_donjon.get_node("TourDuDome/PorteBattante"), 3.0)
	_poser(_monde(0, 1.0, 16))  # dehors : on ne compte que ce qui suit
	for i in 60:
		await physics_frame
	var deja := _lignes("tour").size()
	await _tester_montee()
	var ecrites := _lignes("tour").slice(deja)
	_verifier(ecrites.size() >= 2 and ecrites[0].contains("[tour] entré : tour sud du dôme") and ecrites[1].contains("[tour] arrivé en haut : tour sud du dôme, "),
		"le fichier de partie note l'entrée, puis l'arrivée en haut %s" % [ecrites.slice(0, 2)])
	await _tester_saut()
	_tester_abri()
	_tester_reprise([["salle", _au(200, 4.0, SOL_TOUR + 0.02)], ["escalier", _sur_marche(700, 4.1)], ["sommet", _au(30, 4.1, SOMMET + 0.02)]])
	await _tester_chemins_vers([_au(200, 4.0, SOL_TOUR), _au(30, 4.1, SOMMET)])
	await _tester_perron()
	await _tester_ennemi_dehors([["dans la salle", _au(200, 4.0, SOL_TOUR + 0.1)], ["dans l'escalier", _sur_marche(700, 4.1)], ["au sommet", _au(30, 4.1, SOMMET + 0.1)]],
		Vector3(0, 1.5, 17), Vector3(0, 1.5, 28))
	_tester_coups_de_l_abri([["devant le perron", _monde(0, 0.1, 12.5), true], ["sur le palier", _monde(0, SOL_TOUR, 8.4), true],
		["dans l'embrasure", _monde(0, SOL_TOUR, 7.6), false], ["dans la salle", _monde(0, SOL_TOUR, 3.8), false],
		["au sommet", _au(30, 4.1, SOMMET), false]])
	await _tester_places(9, 0.65, [38.0, 29.5, 24.0, 15.5, 7.0, 3.0])
	_mesurer_le_cout()
	_finir()


func _ouvrir(carte: String, batiment := "Donjon") -> void:
	await super(carte, batiment)
	if carte == "essai":
		_dome = get_first_node_in_group("dome_magique")
		_choisir("Sud")


func _choisir(nom: String) -> void:
	_donjon = _dome.get_node("Tour" + nom)
	_escalier = _donjon.get_node_or_null("TourDuDome/Salle/Escalier")


# Ce qui ne doit pas bouger d'un centimètre.
func _releve() -> Dictionary:
	var lu := {}
	for nom: String in COTES:
		var tour := _dome.get_node("Tour" + nom)
		var cristal: MeshInstance3D = tour.get_node("Cristal")
		lu[nom] = [tour.global_transform, _dome.get_node("Pan" + nom).mesh.get_faces().size(), _dome.get_node("Pan" + nom).get_aabb(),
			tour.get_node("Rayon").global_transform, snappedf((cristal.global_transform * cristal.get_aabb()).end.y, 0.01)]
	lu["limite"] = _dome.get_node("LimiteDuJoueur").get_child(0).shape.get_faces().size()
	return lu


# Un point de la tour (repère du monde). Angle 0 : la porte.
func _au(angle: float, rayon: float, haut: float) -> Vector3:
	var a := deg_to_rad(angle)
	return _monde(sin(a) * rayon, haut, cos(a) * rayon)


func _plan(angle: float, rayon: float) -> Vector2:
	return Vector2(sin(deg_to_rad(angle)), cos(deg_to_rad(angle))) * rayon


func _sur_marche(angle: float, rayon: float) -> Vector3:
	return _escalier.global_transform * _escalier.point(angle, rayon)


func _dedans(ici: Vector3) -> bool:
	return Vector2(ici.x, ici.z).length() < 5.6 and ici.y > 0.8 and ici.y < 31.5


# Une image très lente fait tourner la vue d'un coup, avant que le bras ne la
# raccourcisse : ce n'est pas un trou dans le mur.
func _derriere_un_mur(_tete: Vector3, vue: Vector3) -> bool:
	return root.get_process_delta_time() < 0.034 and vue.y < 33.0 and Vector2(vue.x, vue.z).length() > 5.75 and not (absf(vue.x) < 1.76 and vue.z > 0.0)


## Le sol de la salle sort bien de terre, la porte s'ouvre, on entre à pied.
func _tester_les_quatre() -> void:
	print("\n-- Les quatre tours --")
	for nom: String in COTES:
		_choisir(nom)
		var ouvert: Node3D = _donjon.get_node_or_null("TourDuDome")
		if ouvert == null or not ouvert.ouvert:
			_verifier(false, "%s : ouverte" % nom)
			continue
		var porte: Node3D = ouvert.get_node("PorteBattante")
		var modele: MeshInstance3D = _donjon.get_node("Mesh/Modele")
		var battant: MeshInstance3D = porte.find_children("*", "MeshInstance3D", true, false)[0]
		# La tour du Nord a sa porte à part : ce n'est pas une face détachée du modèle.
		var du_nord := Catalogue.systeme_actif("tours_du_nord")
		_verifier((battant.mesh == porte.battant if du_nord else battant.mesh.surface_get_material(0) == modele.get_surface_override_material(0))
			and battant.mesh.get_aabb().size.y * battant.scale.y > 7.0 and porte.global_basis.z.dot((-_donjon.global_position * Vector3(1, 0, 1)).normalized()) > 0.99,
			"%s : la porte est le battant (%s), tournée vers la carte" % [nom, (battant.mesh.get_aabb().size * battant.scale).snappedf(0.01)])
		var espace := _joueur.get_world_3d().direct_space_state
		var murs := [_monde(0, 5.0, 6.7), _monde(1.0, 3.0, 6.7), _monde(-1.0, 3.0, 6.7)].map(func(de: Vector3) -> bool:
			return [Vector3(3, 0, 0), Vector3(-3, 0, 0)].any(func(vers: Vector3) -> bool:
				return espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, de + _donjon.global_basis * vers, 1)).is_empty()))
		_verifier(murs == [false, false, false], "%s : le couloir de la porte a ses deux murs" % nom)
		var plus_haut := -INF
		var plus_bas := INF
		for angle in range(150, 410, 10):
			for rayon: float in [0.5, 1.5, 2.5, 3.5, 4.5, 5.3]:
				var ou := _au(angle, rayon, 0.0)
				var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 2.6, ou + Vector3.DOWN * 2.0, 5, [_joueur.get_rid()]))
				var y: float = touche["position"].y - _donjon.global_position.y if not touche.is_empty() else -INF
				plus_haut = maxf(plus_haut, y)
				plus_bas = minf(plus_bas, y)
		_verifier(absf(plus_haut - SOL_TOUR) < 0.05 and absf(plus_bas - SOL_TOUR) < 0.05,
			"%s : le sol de la salle est plat, la terre ne dépasse pas (%.2f à %.2f m)" % [nom, plus_bas, plus_haut])
		if not porte.ouverte:
			porte.basculer()
			for i in 60:
				await physics_frame
		_poser(_monde(0, 3.0, 15.0))
		for i in 40:
			await physics_frame
		var pied := _local().y
		var lu := await _suivre([Vector2(0, 11), Vector2(0, 8), Vector2(0, 4.2)])
		_verifier(lu["arrive"] and absf(_local().y - SOL_TOUR) < 0.1 and lu["blocage"] < 5,
			"%s : on entre à pied, du sol (%.1f m) à la salle (%.2f m), arrêt le plus long %d image(s)" % [nom, pied, _local().y, lu["blocage"]])


func _tester_montee() -> void:
	print("\n-- Monter et redescendre --")
	var montee: Array = [Vector2(0, 14), Vector2(0, 8), Vector2(0, 5.4), _plan(20, 4.3)]
	for angle in range(10, int(_escalier.angle_total) + 1, 12):
		montee.append(_plan(_escalier.angle_depart + angle, 4.1))
	montee.append(_plan(_escalier.angle_depart + _escalier.angle_total + 12.0, 4.1))
	for souris: bool in [false, true]:
		_poser(_monde(0, 1.0, 16))
		_joueur.cap = _donjon.global_rotation.y + PI
		_joueur.get_node("CameraPivot").rotation.y = _joueur.cap + PI
		var lu := await _suivre(montee, souris)
		_verifier(lu["arrive"] and absf(_local().y - SOMMET) < 0.1, "%s : du sol au sommet en %.1f s, hauteur %.2f m, arrêt le plus long %d image(s)" % [
			"à la souris" if souris else "au clavier", lu["images"] / 60.0, _local().y, lu["blocage"]])
		_noter_camera("en montant", lu)
	# Le tour complet du cristal : large d'abord, puis entre le trou et les créneaux.
	var tour: Array = []
	for angle in range(330, 560, 15):
		tour.append(_plan(angle, 4.1))
	for angle in range(565, 700, 10):
		tour.append(_plan(angle, 5.15))
	var lu := await _suivre(tour)
	_verifier(lu["arrive"] and absf(_local().y - SOMMET) < 0.1, "on fait le tour du cristal en %.1f s" % (lu["images"] / 60.0))
	_poser(_au(90, 5.0, SOMMET + 0.05))
	_joueur.cap = _donjon.global_rotation.y + deg_to_rad(270.0)
	Input.action_press("avancer")
	for i in 60:
		await physics_frame
	Input.action_release("avancer")
	_verifier(_local().x > 0.8 and _local().x < 3.5, "le cristal arrête le héros (à %.1f m de son axe)" % _local().x)
	_poser(_au(332, 4.1, SOMMET + 0.05))
	var retour := montee.duplicate()
	retour.reverse()
	lu = await _suivre(retour)
	_verifier(lu["arrive"] and _local().y < 1.0, "du sommet au sol en %.1f s" % (lu["images"] / 60.0))
	_verifier(lu["en_l_air"] <= 10, "il garde les pieds sur les marches (%d image(s) en l'air sur %d)" % [lu["en_l_air"], lu["images"]])
	_noter_camera("en descendant", lu)


## Se jeter d'en haut. Mesuré : le système de vol n'ouvre la voile qu'après un
## tremplin ou un canon.
# Invulnérable, comme dans tout ce test : sans la voile, une chute de 34 m tue. Ce
# qu'elle coûterait est calculé avec la règle de la carte.
func _tester_saut() -> void:
	print("\n-- Se jeter du sommet --")
	var personnage: Object = root.get_node("Joueur").personnage
	var pire := 0.0
	var sortis := 0
	var vole := false
	var loin := 0.0
	for angle in range(30, 390, 60):  # le creux entre deux créneaux, au milieu des côtés
		_poser(_au(angle, 4.9, SOMMET + 0.05))
		_joueur.cap = _donjon.global_rotation.y + deg_to_rad(angle)
		await physics_frame
		var haut := _joueur.global_position.y
		Input.action_press("avancer")
		for i in 240:
			if i == 1:
				Input.action_press("sauter")
			await physics_frame
			haut = maxf(haut, _joueur.global_position.y)
			vole = vole or _joueur.get_node("VolPlane").actif()
			if i > 60 and _joueur.is_on_floor():
				break
		Input.action_release("sauter")
		Input.action_release("avancer")
		pire = maxf(pire, haut - _joueur.global_position.y)
		if _local().y < 6.0:
			sortis += 1
			loin = maxf(loin, Vector2(_local().x, _local().z).length())
		else:
			print("ARRÊTÉ saut à %d° : %.2f m de haut, à %.2f m de l'axe" % [angle, _local().y, Vector2(_local().x, _local().z).length()])
	_verifier(sortis == 6, "un saut passe par-dessus les six creux des créneaux (%d sur 6), il tombe à %.0f m du centre au plus" % [sortis, loin])
	var pv_max: int = personnage.obtenir_pv_max()
	print("MESURE voile ouverte en sautant du sommet : %s ; sans elle, une chute de %.0f m coûterait %d points de vie sur %d" % [
		"oui" if vole else "non", pire, load("res://scripts/degats_de_chute.gd").degats(pire, pv_max), pv_max])


func _tester_abri() -> void:
	var ouvert: Node3D = _donjon.get_node("TourDuDome")
	var dans := [_au(200, 4.0, 1.3), _sur_marche(700, 5.0), _au(30, 4.0, 33.7), _monde(0, 1.3, 7.5)]
	var hors := [_monde(0, 1.3, 9.0), _au(90, 9.0, 1.0), _au(0, 12.0, 20.0)]
	_verifier(dans.all(ouvert.porte) and not hors.any(ouvert.porte), "à l'abri dedans et en haut, pas devant la porte")


## Un squelette rejoint le joueur, sans se coincer : qu'il passe devant la tour au ras
## du mur, d'un côté du perron à l'autre, ou qu'il attende sur le palier.
func _tester_perron() -> void:
	print("\n-- Le perron --")
	while not current_scene.get_node("NavigationEnnemis").est_prete():
		await physics_frame
	# Un squelette ordinaire, qui frappe au contact : ceux de la carte peuvent tirer de loin.
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	current_scene.add_child(e)
	var trajets := {  # [le squelette, le joueur]
		"d'un côté à l'autre": [[Vector3(-7, 1.5, 8.6), Vector3(7, 1.5, 8.6)], [Vector3(7, 1.5, 8.6), Vector3(-7, 1.5, 8.6)]],
		"joueur sur le palier": [[Vector3(-7, 1.5, 9.5), Vector3(0, 1.5, 8.4)], [Vector3(7, 1.5, 9.5), Vector3(0, 1.5, 8.4)],
			[Vector3(0, 1.5, 25), Vector3(2.2, 1.5, 8.4)]],
	}
	for nom: String in COTES:
		_choisir(nom)
		for quoi: String in trajets:
			var arrives := 0
			var coinces := 0
			var durees: Array[float] = []
			for trajet: Array in trajets[quoi]:
				_poser(_donjon.to_global(trajet[1]))
				e.global_position = _donjon.to_global(trajet[0])
				e.velocity = Vector3.ZERO
				e.poste = e.global_position
				e._changer_etat(e.Etat.POURSUITE)
				var suivi := Suivi.new(e, _joueur)
				while not suivi.arrive and suivi.temps < 10.0:
					await physics_frame
					suivi.image()
				arrives += int(suivi.arrive)
				coinces += suivi.blocages.size()
				durees.append(snappedf(suivi.temps, 0.1))
			var voulus: int = trajets[quoi].size()
			_verifier(arrives == voulus and coinces == 0 and durees.min() > 0.5, "%s, %s : le squelette le rejoint (%d fois sur %d, %d fois coincé, en %s s)" % [nom, quoi, arrives, voulus, coinces, durees])
	_choisir("Sud")
	e.free()


func _mesurer_le_cout() -> void:
	print("\n-- Coût --")
	var ouvert: Node3D = _donjon.get_node("TourDuDome")
	var dessins := 0
	var triangles := 0
	var loin := 0.0
	for piece: GeometryInstance3D in ouvert.get_node("Salle").find_children("*", "GeometryInstance3D", true, false):
		dessins += 1
		loin = maxf(loin, piece.visibility_range_end if piece.visibility_range_end > 0.0 else INF)
		if piece is MultiMeshInstance3D:
			triangles += piece.multimesh.instance_count * piece.multimesh.mesh.get_faces().size() / 3
		elif piece is MeshInstance3D:
			triangles += piece.mesh.get_faces().size() / 3
	_verifier(loin <= 45.0, "l'intérieur (%d objets, %d triangles) n'est dessiné qu'à moins de %.0f m : une seule tour à la fois" % [dessins, triangles, loin])
	var durees := {}
	for actif: bool in [false, true]:
		Catalogue.forcer_systeme("tours_du_dome", actif)
		var dome := Dome.new()
		dome.reglages = _dome.reglages
		dome.sol = _dome.sol
		var debut := Time.get_ticks_msec()
		current_scene.add_child(dome)
		durees[actif] = Time.get_ticks_msec() - debut
		dome.free()
	# Pas de limite : cette durée dépend de l'ordinateur et de ce qu'il fait d'autre.
	print("MESURE chargement de la carte : %d ms de plus pour les quatre (%d puis %d)" % [
		durees[true] - durees[false], durees[false], durees[true]])
