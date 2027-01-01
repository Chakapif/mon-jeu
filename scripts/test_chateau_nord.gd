extends SceneTree
## La Forteresse du Nord (carte d'essai) : elle remplace l'ancien château, à la même
## place et sous les mêmes noms ; ses trois portes laissent passer, ses escaliers
## mènent aux murs. Carte de jeu et Jeanzantest inchangées.
##   godot --headless --path . -s res://scripts/test_chateau_nord.gd
## Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ANCIEN := "res://scenes/chateau.tscn"
const NOUVEAU := "res://scenes/chateau_nord.tscn"
## Dehors, puis dedans : (x, z), et la demi-largeur libre attendue (m).
const PORTES := {
	"ouest": [Vector2(54, -10), Vector2(66, -10), 1.4],
	"de gauche": [Vector2(93.7, -36), Vector2(93.7, -24), 1.1],
	"de droite": [Vector2(93.7, 36), Vector2(93.7, 24), 1.1],
}
## Le pied de chaque escalier, son palier, puis le mur (x, z).
const ESCALIERS := {
	"nord-ouest": [Vector2(72.5, -26.2), Vector2(63.6, -26.2), Vector2(63.9, -28.1), Vector2(66.0, -28.2)],
	"sud-ouest": [Vector2(72.5, 26.2), Vector2(63.6, 26.2), Vector2(63.9, 28.1), Vector2(66.0, 28.2)],
	"sud-est": [Vector2(107.5, 26.2), Vector2(116.4, 26.2), Vector2(116.1, 28.1), Vector2(114.0, 28.2)],
}
const HAUT_DU_MUR := 6.2
## Ce qu'on rejoint à pied depuis chaque porte (x, z), et la distance d'arrivée (m).
const LIEUX := {
	"l'armurier": Vector2(84, -15), "la marchande d'armes": Vector2(77, -15), "Gaspard": Vector2(65, -6), "Mélusine": Vector2(70, -12.6),
	"le coffre": Vector2(85, -24), "le puits": Vector2(70, -20), "la forge": Vector2(99.6, 19),
	"l'arène": Vector2(106, -17), "la porte de la grande tour": Vector2(95.5, 0), "la tour de guet": Vector2(70, 22),
}
const PRES := 3.0
const ROI := "pnj_vieux_roi"
const DEVANT_LE_ROI := 3.1  # m : là où s'arrête le héros (052459)
const CENTRE := Vector3(86, 0, -3)

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	for i in 10:
		await physics_frame


func _lancer() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- %s : inchangée --" % Cartes.CARTES[carte]["nom"])
		await _ouvrir(carte)
		_verifier(current_scene.get_node("Chateau").scene_file_path == ANCIEN, "l'ancien château est là")
		_verifier(not Catalogue.systeme_actif("chateau_nord"), "la Forteresse du Nord est éteinte")
		_verifier(not current_scene.has_node("CourChateauNord") and _etals_du_nord().is_empty(),
			"ni sa cour, ni ses étals")

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	var chateau: Node3D = current_scene.get_node("Chateau")
	_verifier(chateau.scene_file_path == NOUVEAU, "la Forteresse du Nord remplace l'ancien château")
	_tester_places(chateau)
	_tester_matieres(chateau)
	_tester_pans(chateau)
	_tester_marche()
	for nom: String in PORTES:
		_tester_porte(nom, PORTES[nom])
	await _tester_chemins()
	for nom: String in ESCALIERS:
		await _tester_escalier(nom, ESCALIERS[nom])
	_tester_interieurs(chateau)
	await _tester_le_journal()
	for allumee: bool in [false, true]:
		await _tester_interrupteur(allumee)
	await _tester_l_elephant()
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# Les systèmes trouvent le château par ses noms, et les brèches par ses mesures.
func _tester_places(chateau: Node3D) -> void:
	var ancien: Node3D = load(ANCIEN).instantiate()
	for corps: Node3D in ancien.get_children():
		var nouveau := chateau.get_node_or_null(String(corps.name)) as Node3D
		var pareil := nouveau != null and nouveau.position.is_equal_approx(corps.position)
		# donjon_ouvert.gd a tourné la grande tour.
		pareil = pareil and (corps.name == "Donjon" or nouveau.basis.is_equal_approx(corps.basis))
		_verifier(pareil, "%s : même place, même sens" % corps.name)
	ancien.free()


func _tester_matieres(chateau: Node3D) -> void:
	var fautes: Array[String] = []
	for corps: Node in chateau.get_children():
		for maille: MeshInstance3D in corps.get_node("Mesh").find_children("*", "MeshInstance3D", true, false):
			for surface in maille.mesh.get_surface_count():
				var matiere := maille.mesh.surface_get_material(surface) as StandardMaterial3D
				if matiere == null or not matiere.resource_path.begins_with("res://assets/chateau_nord/") \
						or matiere.albedo_color != Color.WHITE:
					fautes.append("%s, surface %d" % [corps.name, surface])
				elif surface == 0 and not matiere.resource_path.ends_with("pierre.tres"):
					fautes.append("%s commence par %s" % [corps.name, matiere.resource_path])
	_verifier(fautes.is_empty(), "la pierre d'abord, et aucune matière assombrie %s" % ", ".join(fautes))


# Les étals faits pour la Forteresse.
func _etals_du_nord() -> Array:
	return current_scene.find_children("Etal*", "StaticBody3D", true, false).filter(func(corps: Node) -> bool:
		return corps.get_children().any(func(piece: Node) -> bool: return piece.scene_file_path.begins_with("res://assets/chateau_nord/")))


# Nouvelle allure ici seulement : la scène du marché sert aussi à Jeanzantest.
func _tester_marche() -> void:
	var marche := current_scene.get_node("Essais/Marche")
	var ancien: Node = load(marche.scene_file_path).instantiate()
	var etals := marche.find_children("Etal*", "StaticBody3D", false, false)
	var bien := etals.size() == 3 and _etals_du_nord().size() == 3
	for etal: StaticBody3D in etals:
		var avant := ancien.get_node_or_null(String(etal.name)) as StaticBody3D
		bien = bien and avant != null and avant.position.distance_to(etal.position) < 0.3 \
			and avant.collision_layer == etal.collision_layer
		_tester_ce_qui_arrete(etal)
	_verifier(bien, "les trois étals : nouveaux modèles aux mêmes places, les anciens partis")
	_tester_etal_de_gaspard(marche.get_node("EtalPotions"))
	ancien.free()
	var ailleurs := Array(ResourceLoader.get_dependencies(marche.scene_file_path))
	_verifier(not ailleurs.is_empty() and not str(ailleurs).contains("chateau_nord"), "l'ancien marché reste sur les autres cartes")


# Le devant d'un étal (les fioles, le bas de l'auvent) est vers son +z : il regarde Gaspard. Devant le
# comptoir, on lui parle et on passe à pied.
func _tester_etal_de_gaspard(etal: StaticBody3D) -> void:
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	var vers := (gaspard.global_position - etal.global_position) * Vector3(1, 0, 1)
	_verifier(etal.global_basis.z.normalized().dot(vers.normalized()) > 0.9, "l'étal de potions est tourné vers Gaspard")
	var client := etal.global_position + etal.global_basis.z * 1.4
	_verifier(client.distance_to(gaspard.global_position) < current_scene.get_node("Dialogue").PORTEE,
		"devant le comptoir, Gaspard est à portée de voix")
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = CapsuleShape3D.new()  # la taille du héros
	requete.collision_mask = 1 | 2
	var bute := []
	for pas in 11:
		requete.transform.origin = client + Vector3(pas * 0.5 - 2.0, 1.1, 0.0)
		for touche in etal.get_world_3d().direct_space_state.intersect_shape(requete, 8):
			if touche["collider"] != current_scene.get_node("Player"):
				bute.append(touche["collider"].name)
	_verifier(bute.is_empty(), "on passe à pied entre Gaspard et son comptoir %s" % [bute])


# On ne bute pas dans le vide : le dessin remplit chaque collision, d'un bord à l'autre.
func _tester_ce_qui_arrete(corps: StaticBody3D) -> void:
	var points := PackedVector3Array()
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		var vers := corps.global_transform.affine_inverse() * maille.global_transform
		points.append_array(vers * maille.mesh.get_faces())
	var vides: Array[String] = []
	var formes := corps.find_children("*", "CollisionShape3D", false, false)
	for forme: CollisionShape3D in formes:
		var boite := forme.transform * forme.shape.get_debug_mesh().get_aabb()
		var dedans := AABB()
		for point in points:
			if boite.grow(0.05).has_point(point):
				dedans = dedans.expand(point) if dedans != AABB() else AABB(point, Vector3.ONE * 0.001)
		if dedans.size.x < boite.size.x - 0.3 or dedans.size.z < boite.size.z - 0.3:
			vides.append("%s : dessin %s, collision %s" % [forme.name, dedans.size.snappedf(0.01), boite.size.snappedf(0.01)])
	_verifier(not formes.is_empty() and not points.is_empty() and vides.is_empty(), "%s : ce qui arrête se voit %s" % [corps.name, vides])


# Ce que mur_cassable.gd attend d'un pan.
func _tester_pans(chateau: Node3D) -> void:
	for corps: Node in chateau.get_children():
		if not String(corps.name).begins_with("Mur_"):
			continue
		var forme := (corps.get_node("Collision") as CollisionShape3D).shape as BoxShape3D
		_verifier(forme != null and forme.size.is_equal_approx(Vector3(20, 6.2, 1.9)) and corps.has_meta("profil_m")
			and is_equal_approx(corps.get_meta("image_m"), 3.0), "%s : un pan de 20 m qui peut se casser" % corps.name)


func _tester_porte(nom: String, porte: Array) -> void:
	var sens: Vector2 = (porte[1] - porte[0]).normalized()
	var libre := true
	for ecart: float in [-porte[2], 0.0, porte[2]]:
		for haut: float in [0.6, 2.2]:
			var de: Vector2 = porte[0] + sens.orthogonal() * ecart
			var vers: Vector2 = porte[1] + sens.orthogonal() * ecart
			var requete := PhysicsRayQueryParameters3D.create(Vector3(de.x, haut, de.y), Vector3(vers.x, haut, vers.y), Calques.DECOR)
			var touche := _espace().intersect_ray(requete)
			if not touche.is_empty():
				libre = false
				print("  touche %s en %s" % [touche["collider"].name, touche["position"]])
	_verifier(libre, "porte %s : %.1f m de passage libre" % [nom, porte[2] * 2.0])


func _espace() -> PhysicsDirectSpaceState3D:
	return (current_scene as Node3D).get_world_3d().direct_space_state


# Par la carte des chemins des ennemis : du dehors à la cour, et de la cour aux murs.
func _tester_chemins() -> void:
	var navigation := Navigation.pour(current_scene)
	while not navigation.est_prete():
		await physics_frame
	for nom: String in PORTES:
		var de := Vector3(PORTES[nom][0].x, 0, PORTES[nom][0].y)
		var vers := Vector3(PORTES[nom][1].x, 0, PORTES[nom][1].y)
		_verifier(_longueur(navigation, de, vers) < 16.0, "un ennemi passe par la porte %s (%.0f m)" % [nom, _longueur(navigation, de, vers)])
	for lieu: String in LIEUX:
		var fermees: Array[String] = []
		for nom: String in PORTES:
			var but := Vector3(LIEUX[lieu].x, 0, LIEUX[lieu].y)
			if _longueur(navigation, Vector3(PORTES[nom][1].x, 0, PORTES[nom][1].y), but, PRES) == INF:
				fermees.append(nom)
		_verifier(fermees.is_empty(), "%s se rejoint depuis les trois portes %s" % [lieu, fermees])


# Un corps comme celui du héros monte en marchant, sans sauter.
func _tester_escalier(nom: String, etapes: Array) -> void:
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var corps := CharacterBody3D.new()
	corps.collision_layer = 0
	corps.collision_mask = Calques.DECOR
	corps.floor_max_angle = heros.floor_max_angle
	for forme: Node in heros.get_children():
		if forme is CollisionShape3D:
			corps.add_child(forme.duplicate())
	current_scene.add_child(corps)
	corps.global_position = Vector3(etapes[0].x, 0.3, etapes[0].y)
	var suivante := 1
	var images := 0
	while suivante < etapes.size() and images < 600:
		await physics_frame
		images += 1
		var reste: Vector2 = etapes[suivante] - Vector2(corps.global_position.x, corps.global_position.z)
		if reste.length() < 0.2:
			suivante += 1
			continue
		var pas := reste.normalized() * 5.0
		corps.velocity = Vector3(pas.x, corps.velocity.y - 0.3 if not corps.is_on_floor() else 0.0, pas.y)
		corps.move_and_slide()
	var ici := corps.global_position
	_verifier(suivante == etapes.size() and absf(ici.y - HAUT_DU_MUR) < 0.3, "escalier %s : on monte à pied sur le mur en %.1f s (arrivé en %s)" % [nom, images / 60.0, ici.snappedf(0.1)])
	corps.free()


# Dedans, plus une pièce de l'ancien château, et chaque torche a sa flamme et son mur.
func _tester_interieurs(chateau: Node3D) -> void:
	for chemin: String in ["Donjon/DonjonOuvert", "Tour_Guet/TourOuverte"]:
		var ouvert: Node3D = chateau.get_node(chemin)
		var restes: Array[String] = []
		for piece: Node in ouvert.find_children("*", "Node3D", true, false):
			if piece.owner == ouvert and piece.scene_file_path.begins_with("res://assets/kaykit/") and (piece as Node3D).visible:
				restes.append(String(piece.name))
		_verifier(restes.is_empty() and ouvert.has_node("Salle/Habillage"), "%s : tout l'intérieur est refait %s" % [chemin, restes])
	var fond: MeshInstance3D = chateau.get_node("Tour_Guet/TourOuverte/Salle/Sol/Fond")
	_verifier(fond.material_override is BaseMaterial3D and (fond.material_override as BaseMaterial3D).albedo_texture != null, "tour de guet : le sol est en pierre, pas d'un gris uni")
	var torches := current_scene.find_children("*", "Node3D", true, false).filter(
		func(n: Node) -> bool: return n.scene_file_path == "res://scenes/chateau_nord/torche.tscn")
	var en_l_air: Array[String] = []
	for torche: Node3D in torches:
		# Du pied de la torche vers le mur, un peu plus loin que sa patte.
		var de := torche.global_position - Vector3.UP * 0.5
		var requete := PhysicsRayQueryParameters3D.create(de, de - torche.global_basis.z.normalized() * 0.75, Calques.DECOR)
		if _espace().intersect_ray(requete).is_empty():
			en_l_air.append(String(torche.name))
	_verifier(torches.size() >= 26 and en_l_air.is_empty(), "%d torches, toutes contre un mur %s" % [torches.size(), en_l_air])
	# Le sol est un seul maillage : il ne reçoit que huit lumières à la fois.
	var lumieres := current_scene.get_node("CourChateauNord").find_children("*", "OmniLight3D", true, false)
	_verifier(lumieres.size() == 8, "la cour a %d vraies lumières, le reste des feux n'est que flamme" % lumieres.size())


# Les images par seconde, tant que le héros est dans la cour : jamais une ligne par image.
func _tester_le_journal() -> void:
	print("\n-- La vitesse dans la cour, au journal --")
	var cour: Node = current_scene.get_node("CourChateauNord")
	var heros: Node3D = current_scene.get_node("Player")
	var lignes: Array[String] = []
	var noter := func(ligne: String) -> void:
		if ligne.contains("[cour]"):
			lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	cour.bilan_s = 1.5
	heros.global_position = Vector3(86.0, 0.1, -8.0)
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < 2200:
		await process_frame
	heros.global_position = Vector3(40.0, 0.5, -10.0)
	for i in 10:
		await process_frame
	root.get_node("Debug").ligne_notee.disconnect(noter)
	for ligne in lignes:
		print("  " + ligne)
	_verifier(lignes.size() == 3 and lignes[0].contains("entré : ") and lignes[1].contains("en moyenne") and lignes[1].contains("au plus bas")
		and lignes[2].contains("sorti après"), "une ligne en entrant, une en restant, une en sortant")


# Le vieux roi est assis : ce qui compte, c'est la place devant lui, libre et sur le sol, à portée de voix,
# et le clic qui le trouve de là, des yeux du héros puis par-dessus son épaule.
func _tester_le_roi_assis(roi: Node3D, chateau: Node) -> void:
	var dialogue := current_scene.get_node("Dialogue")
	var devant := roi.global_position + roi.global_basis.z.normalized() * DEVANT_LE_ROI
	_verifier(_bien_pose(devant, chateau, 1.0) and DEVANT_LE_ROI < dialogue.PORTEE, "devant le vieux roi, une place libre à portée de voix (%s)" % devant.snappedf(0.1))
	var avant := root.get_camera_3d()
	for recul: float in [0.0, 3.5]:
		var oeil := Camera3D.new()
		current_scene.add_child(oeil)
		oeil.global_position = devant + Vector3.UP * (1.6 + recul * 0.3) + roi.global_basis.z.normalized() * recul
		oeil.look_at(roi.global_position + Vector3.UP * 1.3)
		oeil.make_current()
		await physics_frame
		var vise: Node3D = dialogue.personnage_sous(oeil.unproject_position(roi.global_position + Vector3.UP * 1.3))
		_verifier(vise == roi, "le clic droit le trouve, %.1f m derrière le héros : %s" % [recul, vise])
		if avant != null:
			avant.make_current()
		oeil.queue_free()


# Le système éteint par sa ligne, ou depuis F1 (qui recharge la carte) : l'autre château
# revient entier, et personne ne se retrouve dans un mur ni dans le vide.
func _tester_interrupteur(allumee: bool) -> void:
	print("\n-- %s --" % ("Rallumée" if allumee else "Éteinte sur la carte d'essai"))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("chateau_nord", allumee)
	await _ouvrir("essai")
	var chateau: Node3D = current_scene.get_node("Chateau")
	_verifier(chateau.scene_file_path == (NOUVEAU if allumee else ANCIEN) and current_scene.has_node("CourChateauNord") == allumee,
		"le bon château, avec sa cour ou sans elle")
	var etals := current_scene.get_node("Essais/Marche").find_children("Etal*", "StaticBody3D", false, false)
	_verifier(etals.size() == 3 and _etals_du_nord().size() == (3 if allumee else 0),
		"les étals ont l'allure de ce château")
	for cas: Array in [["Mur_Nord_1", Vector3(84, 1.5, -20), Vector3(84, 1.5, -36)], ["Mur_Ouest", Vector3(66, 1.5, 14), Vector3(54, 1.5, 14)]]:
		var touche := _espace().intersect_ray(PhysicsRayQueryParameters3D.create(cas[1], cas[2], Calques.DECOR))
		_verifier(not touche.is_empty() and touche["collider"].name == cas[0], "%s arrête un corps" % cas[0])
	var navigation := Navigation.pour(current_scene)
	while not navigation.est_prete():
		await physics_frame
	for lieu: String in ["l'armurier", "la marchande d'armes", "Gaspard", "Mélusine", "le coffre", "la porte de la grande tour", "la tour de guet"]:
		var but := Vector3(LIEUX[lieu].x, 0, LIEUX[lieu].y)
		_verifier(_longueur(navigation, Vector3(54, 0, -10), but, PRES) < 120.0, "du dehors, un chemin va jusqu'à : %s" % lieu)
	var gens := get_nodes_in_group("pnj_amicaux") + get_nodes_in_group("coffres")
	var fautes: Array[String] = []
	for qui: Node3D in gens:
		if qui.get("id_pnj") == ROI:
			await _tester_le_roi_assis(qui, chateau)  # son point est aux pieds du trône, dans la pierre
			continue
		if not _bien_pose(qui.global_position, chateau, 1.0):
			fautes.append("%s en %s" % [qui.name, qui.global_position.snappedf(0.1)])
	_verifier(gens.size() >= 6 and fautes.is_empty(), "%d habitants et coffres, aucun dans un mur ni dans le vide %s" % [gens.size(), fautes])
	# La partie rechargée rend sa place au héros si elle est bonne ; sinon, retour au départ.
	var heros: CharacterBody3D = current_scene.get_node("Player")
	for place: Vector3 in [Vector3(66, 6.25, -28.2), Vector3(98.3, 0.05, -15.8), Vector3(99.6, 0.1, 26.3), Vector3(105, 13.3, 1), Vector3(93.7, 0.05, -30), Vector3(80, 0.05, -5)]:
		var rendue: bool = root.get_node("Sauvegarde").position_valide(heros, place)
		_verifier(not rendue or _bien_pose(place, chateau, 14.0), "héros enregistré en %s : %s" % [place, "gardé, libre et au-dessus d'un sol" if rendue else "renvoyé au départ"])


# Ni pris dans une pierre du château ou de la cour, ni à plus de [param chute] mètres d'un sol.
func _bien_pose(place: Vector3, chateau: Node, chute: float) -> bool:
	var boule := PhysicsShapeQueryParameters3D.new()
	boule.shape = SphereShape3D.new()
	boule.shape.radius = 0.2
	boule.transform.origin = place + Vector3.UP
	boule.collision_mask = Calques.DECOR
	for touche in _espace().intersect_shape(boule):
		var corps: Node = touche["collider"]
		if chateau.is_ancestor_of(corps) or current_scene.has_node("CourChateauNord") and current_scene.get_node("CourChateauNord").is_ancestor_of(corps):
			return false
	var vers_le_bas := PhysicsRayQueryParameters3D.create(place + Vector3.UP, place + Vector3.DOWN * chute, Calques.DECOR)
	return not _espace().intersect_ray(vers_le_bas).is_empty()


# Il n'entre que par les murs qu'il casse : derrière chaque brèche, rien ne doit l'arrêter.
func _tester_l_elephant() -> void:
	print("\n-- Un éléphant, de chaque brèche au milieu de la cour --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("chateau_cassable", true)
	await _ouvrir("essai")
	var navigation: Node = Navigation.pour_un_gros(current_scene, 1.35, 4.6, -0.5)
	while not navigation.est_prete():
		await physics_frame
	var murs: Dictionary = get_first_node_in_group("chateau_cassable").murs
	var arrets: Array[String] = []
	var nombre := 0
	for nom: String in murs:
		for cote: int in [-1, 1]:
			var milieu: Vector3 = murs[nom].milieu(cote)
			if not murs[nom].casse_ici(milieu):
				continue
			nombre += 1
			var dehors: Vector3 = murs[nom].pan.global_basis.z
			dehors *= signf(dehors.dot(milieu - CENTRE))
			var avant := NavigationServer3D.map_get_iteration_id(navigation._carte)
			murs[nom].encaisser(99, milieu, -dehors)
			await _carte_a_jour(navigation, avant)
			var long := _longueur(navigation, milieu + dehors * 6.0, CENTRE)
			if long > 90.0:
				arrets.append("%s %d" % [nom, cote])
			avant = NavigationServer3D.map_get_iteration_id(navigation._carte)
			murs[nom].reparer(cote)  # une seule brèche à la fois : pas de détour par une autre
			await _carte_a_jour(navigation, avant)
	_verifier(nombre == 12 and arrets.is_empty(), "%d brèches, il rejoint la cour par toutes %s" % [nombre, arrets])
	var par_l_arene := _longueur(navigation, Vector3(92.0, 0.0, -16.0), Vector3(104.0, 0.0, -10.5))
	_verifier(par_l_arene < 20.0, "il traverse l'arène, de l'entrée ouest à celle de la grande tour : %.1f m" % par_l_arene)


# Godot refait la carte en tâche de fond (voir test_mur_cassable.gd).
func _carte_a_jour(navigation: Node, avant: int) -> void:
	var tour := avant
	var calme := 0
	for i in 600:
		await process_frame
		var ici := NavigationServer3D.map_get_iteration_id(navigation._carte)
		calme = calme + 1 if ici == tour else 0
		tour = ici
		if tour != avant and calme >= 10:
			return


# INF si la route n'arrive pas.
func _longueur(navigation: Node, de: Vector3, vers: Vector3, pres := 1.5) -> float:
	var chemin: PackedVector3Array = navigation.chemin(de, vers)
	if chemin.is_empty() or chemin[-1].distance_to(vers) > pres:
		print("  la route s'arrête en %s" % (chemin[-1] if not chemin.is_empty() else de))
		return INF
	var long := 0.0
	for i in chemin.size() - 1:
		long += chemin[i].distance_to(chemin[i + 1])
	return long
