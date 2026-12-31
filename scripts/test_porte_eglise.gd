extends SceneTree
## =============================================================================
## test_porte_eglise.gd — On passe la porte de l'église noire, en biais, sans jamais s'y coincer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_porte_eglise.gd
## De 10 en 10 degrés, des deux côtés de l'axe, en entrant et en sortant ; à pied, en courant à
## 11,6 m/s, en sautant ; le loup derrière s'il est là. Le héros garde sa vraie forme, on lui
## donne sa vitesse à chaque image. Coincé : il demande à bouger et ne bouge pas d'un millimètre
## pendant 2 s. Jusqu'à 30 degrés, il doit passer ; plus en biais, il peut glisser le long d'un
## mur et s'en aller, jamais rester planté.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Nef := preload("res://scripts/lieux/eglise/nef.gd")
const ALLURES := {"à pied": 5.0, "en courant": 11.6, "en sautant": 5.0}
const ANGLES := [-80, -70, -60, -50, -40, -30, -20, -10, 0, 10, 20, 30, 40, 50, 60, 70, 80]
const DOIT_PASSER_DEG := 30
const COINCE_S := 2.0
const DUREE_S := 6.0

var _joueur: CharacterBody3D
var _lieu: Node3D
var _loup: Node3D
var _echecs := 0
var _gravite := 9.8


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	for nom in ["meteorites", "vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 60:
		await physics_frame
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	_gravite = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_lieu = Lieu.trouver(self, "eglise_noire")
	_verifier(_lieu != null, "l'église est sur la carte d'essai")
	if _lieu == null:
		quit(1)
		return
	for i in 600:
		if _lieu._pret:
			break
		await physics_frame
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_loup = get_first_node_in_group("loup") as Node3D
	print("        loup derrière : %s" % ("oui" if _loup != null else "aucun sur la carte"))
	_formes()
	_joueur.set_physics_process(false)
	await _les_deux_places()
	for allure: String in ALLURES:
		for entre: bool in [true, false]:
			var passes := 0
			var rates: Array[String] = []
			for angle: int in ANGLES:
				var dit: String = await _passer(entre, angle, allure)
				if dit == "passé":
					passes += 1
				elif dit.begins_with("COINCÉ") or absi(angle) <= DOIT_PASSER_DEG:
					rates.append("%d° %s" % [angle, dit])
			_verifier(rates.is_empty(), "%s, %s : passé %d fois sur %d, jamais coincé %s" % [
				"en entrant" if entre else "en sortant", allure, passes, ANGLES.size(), rates])
	_joueur.set_physics_process(true)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Ce que dit la salle de son passage : plus de 1,6 m de large, une seule hauteur de sol.
func _formes() -> void:
	var f: Dictionary = _lieu.fiche["nef"]
	_verifier(Nef.largeur_du_passage(f) >= 1.6, "le passage qu'on touche fait %.2f m de large" % Nef.largeur_du_passage(f))
	var hauteurs: Array[String] = []
	var espace := _lieu.get_world_3d().direct_space_state
	var x: float = f["porte"]["x"]
	var z := float(f["largeur_m"]) / 2.0 - 0.8
	var plus_haut := -INF
	var plus_bas := INF
	while z < _lieu._bord_du_perron() - 0.05:
		for dx: float in [-0.6, 0.0, 0.6]:
			var haut: Vector3 = _lieu.to_global(Vector3(x + dx, 1.5, z))
			var rayon := PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 3.0)
			rayon.exclude = [_joueur.get_rid()]
			var choc := espace.intersect_ray(rayon)
			if not choc.is_empty():
				var y: float = _lieu.to_local(choc["position"]).y
				plus_haut = maxf(plus_haut, y)
				plus_bas = minf(plus_bas, y)
				if absf(y) > 0.01:
					hauteurs.append("%.2f m sous (%.1f ; %.1f) : %s" % [y, x + dx, z, choc["collider"].name])
		z += 0.1
	_verifier(hauteurs.is_empty(), "un seul sol de la salle au perron, sans marche (de %.3f à %.3f m) %s" % [plus_bas, plus_haut, hauteurs])
	# Ce qui se voit au seuil : la marche de bois tient à la porte, plus de bout de socle au pied.
	_verifier(_lieu.has_node("Seuil") and _lieu.has_node("Perron"), "la marche de bois se voit, du porche au perron")
	var pied := 0
	for maille: MeshInstance3D in _lieu.get_node("Coque").find_children("*", "MeshInstance3D", true, false):
		for s in maille.mesh.get_surface_count():
			var tableaux := maille.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
			var vers := _lieu.global_transform.affine_inverse() * maille.global_transform
			for i in range(0, indices.size(), 3):
				var a: Vector3 = vers * points[indices[i]]
				var b: Vector3 = vers * points[indices[i + 1]]
				var c: Vector3 = vers * points[indices[i + 2]]
				if a.y < 0.0 and b.y < 0.0 and c.y < 0.0 and absf((b - a).cross(c - a).normalized().y) > 0.7:
					pied += 1
	_verifier(pied == 0, "plus aucun bout de sol de la coque sous le plancher (%d)" % pied)
	# La pluie : dedans et sous le porche, à l'abri ; dehors, non.
	var dedans: bool = _lieu.abrite(_lieu.to_global(Vector3(0.0, 0.5, 0.0)))
	var porche: bool = _lieu.abrite(_lieu.to_global(Vector3(x, 0.5, float(f["largeur_m"]) / 2.0 + 1.5)))
	var dehors: bool = _lieu.abrite(_lieu.to_global(Vector3(x, 0.5, _lieu._bord_du_perron() + 2.0)))
	_verifier(dedans and porche and not dehors, "à l'abri de la pluie dans la nef et le porche, pas dehors")


# Les deux places de la partie où il est resté figé (la carte d'essai, monde) : posé là, il
# doit pouvoir partir dans chacune des huit directions.
func _les_deux_places() -> void:
	for place: Vector3 in [Vector3(54.317, 4.835, -162.552), Vector3(53.866, 4.851, -163.015)]:
		var figees: Array[String] = []
		for i in 8:
			var a := TAU * i / 8.0
			var sens: Vector3 = _lieu.global_transform.basis * Vector3(sin(a), 0.0, cos(a))  # 0 : vers le dehors
			_joueur.velocity = Vector3.ZERO
			_joueur.global_position = place + Vector3.UP * 0.05
			_joueur.reset_physics_interpolation()
			await physics_frame
			for n in 60:
				var vy := _joueur.velocity.y - _gravite / 60.0
				if _joueur.is_on_floor():
					vy = -0.5
				_joueur.velocity = Vector3(sens.x * 5.0, vy, sens.z * 5.0)
				_joueur.move_and_slide()
				await physics_frame
			var fait := Vector2(_joueur.global_position.x - place.x, _joueur.global_position.z - place.z).length()
			# Droit dans un mur, il s'arrête contre ; mais il bouge toujours un peu, et franchement
			# vers le dehors ou vers la salle.
			if fait < (0.5 if i % 4 == 0 else 0.1):
				figees.append("%d° : %.2f m" % [i * 45, fait])
		_verifier(figees.is_empty(), "posé en %s, il part dans les huit directions %s" % [place, figees])


# En arrière, à gauche, à droite de [param vers] : bouge-t-il d'au moins 10 cm ?
func _repart(vers: Vector3) -> bool:
	for tour: float in [PI, PI / 2.0, -PI / 2.0]:
		var de := _joueur.global_position
		var sens := vers.rotated(Vector3.UP, tour).normalized() * 3.0
		for n in 24:
			_joueur.velocity = Vector3(sens.x, -0.5, sens.z)
			_joueur.move_and_slide()
			await physics_frame
		if Vector2(_joueur.global_position.x - de.x, _joueur.global_position.z - de.z).length() >= 0.1:
			return true
	return false


# Un passage : le héros part sur l'axe de la porte, et demande à aller [param angle] degrés de
# biais. Renvoie « passé », « parti le long d'un mur », « pas arrivé » ou « COINCÉ … ».
func _passer(entre: bool, angle: int, allure: String) -> String:
	var f: Dictionary = _lieu.fiche["nef"]
	var x: float = f["porte"]["x"]
	var mur := float(f["largeur_m"]) / 2.0 + Nef.EPAIS / 2.0
	var depart := Vector3(x, 0.3, _lieu._bord_du_perron() + 0.4) if entre else Vector3(x, 0.3, mur - 1.2)
	var a := deg_to_rad(angle)
	var sens := Vector3(sin(a), 0.0, -cos(a) if entre else cos(a))
	var vers: Vector3 = _lieu.global_transform.basis * sens * float(ALLURES[allure])
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = _lieu.to_global(depart)
	_joueur.reset_physics_interpolation()
	if _loup != null:
		_loup.global_position = _lieu.to_global(depart - sens * 1.2)
		_loup.reset_physics_interpolation()
	await physics_frame
	var immobile := 0.0
	var avant := _joueur.global_position
	var temps := 0.0
	var touches: Array[String] = []
	while temps < DUREE_S:
		var dt := 1.0 / 60.0
		var vy := _joueur.velocity.y - _gravite * dt
		if _joueur.is_on_floor():
			vy = 4.5 if allure == "en sautant" else -0.5
		_joueur.velocity = Vector3(vers.x, vy, vers.z)
		_joueur.move_and_slide()
		touches.clear()
		for i in _joueur.get_slide_collision_count():
			var choc := _joueur.get_slide_collision(i)
			touches.append("%s (%.1f ; %.1f ; %.1f)" % [(choc.get_collider() as Node).name if choc.get_collider() is Node else "?",
				choc.get_normal().x, choc.get_normal().y, choc.get_normal().z])
		await physics_frame
		temps += dt
		var ici: Vector3 = _lieu.to_local(_joueur.global_position)
		if entre and ici.z < mur - 0.6 or not entre and ici.z > _lieu._bord_du_perron() + 0.3:
			return "passé"
		if absf(ici.x - x) > 2.5:
			return "parti le long d'un mur"
		if _joueur.global_position.distance_to(avant) < 0.001:
			immobile += dt
			if immobile >= COINCE_S:
				var ou := "en (%.2f ; %.2f ; %.2f) du lieu, contre %s" % [ici.x, ici.y, ici.z, ", ".join(touches)]
				# Arrivé pile de face sur un coin, il s'arrête net (Godot ne glisse pas sous 15°) :
				# ce n'est pas un piège s'il repart en arrière ou de côté.
				return "arrêté net de face, il repart, " + ou if await _repart(vers) else "COINCÉ " + ou
		else:
			immobile = 0.0
			avant = _joueur.global_position
	return "pas arrivé, en %s" % str(_lieu.to_local(_joueur.global_position).snapped(Vector3.ONE * 0.01))
