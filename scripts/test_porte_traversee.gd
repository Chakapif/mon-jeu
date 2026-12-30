extends SceneTree
## =============================================================================
## test_porte_traversee.gd — Personne ne traverse les portes de guerre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_porte_traversee.gd
## Dans la vraie carte d'essai, avec le vrai héros, un vrai ennemi et de vrais tirs. Fermée : tout
## s'arrête sur elle. Ouverte : le passage est libre, sauf sur les battants. test_porte_de_guerre.gd
## regarde la porte seule, avec des formes.

const Cartes := preload("res://scripts/cartes.gd")
const Projectile := preload("res://scripts/projectile.gd")
const ENNEMI := "squelette_guerrier"
const PRES := 8.0       # m : d'où l'on part
const COURSE_S := 2.2   # s : à 10 m/s, deux fois le chemin
const EPAISSEUR := 0.6  # m : un tir s'arrête au plus tard là, derrière la face des battants

var _echecs := 0
var _heros: CharacterBody3D
var _fond := INF  # le plus loin où le dernier est allé, à tout instant : négatif, il a traversé


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Personne ne traverse les portes ===")
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "gobelin_voleur", "terminal", "pays_du_nord"]:
		if Catalogue.systeme_actif(systeme):
			Catalogue.forcer_systeme(systeme, false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Player") and current_scene.is_node_ready():
			break
	_heros = current_scene.get_node("Player")
	_heros.get_node("StatsVitales").invincible = true
	await _images(30)
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
		poste.set_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	await _images(5)
	var portes := get_nodes_in_group("portes_de_guerre")
	_verifier(not portes.is_empty(), "%d porte(s) dans la muraille" % portes.size())
	for porte: Node3D in portes:
		await _tester_fermee(porte)
	for porte: Node3D in portes.filter(func(p: Node) -> bool: return p.fiche.has("mene_a")):
		await _tester_ouverte(porte)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


# --- Les trois qui essaient de passer ---------------------------------------------------

# Le héros court tout droit, touches enfoncées. Rend l'endroit où il finit, vu de la porte.
func _courir(porte: Node3D, de: Vector3, vers: Vector3, comment := "marche") -> Vector3:
	var depart := porte.to_global(de)
	var sens := (porte.to_global(vers) - depart).normalized()
	_heros.velocity = Vector3.ZERO
	_heros.global_position = depart + Vector3.UP * 0.4
	_heros.reset_physics_interpolation()
	var cap := atan2(-sens.x, -sens.z)
	_heros.get_node("CameraPivot").rotation.y = cap
	_heros.cap = cap + PI
	await _images(20)
	_fond = INF
	Input.action_press("avancer")
	for i in int(COURSE_S * Engine.physics_ticks_per_second):
		if comment == "dash" and i % 30 == 15:
			_heros.get_node("CombatJoueur").lancer("dash")
		elif comment == "saut" and i % 25 == 5:
			Input.action_press("sauter")
		await physics_frame
		Input.action_release("sauter")
		_fond = minf(_fond, porte.to_local(_heros.global_position).z)
	Input.action_release("avancer")
	var fin := porte.to_local(_heros.global_position)
	await _images(30)
	return fin


# Lancé en vol plané droit sur la porte, à cette hauteur (vol_plane.gd, comme au canon).
func _planer(porte: Node3D, x: float, haut: float) -> bool:
	var vol: Node = _heros.get_node("VolPlane")
	_heros.velocity = Vector3.ZERO
	_heros.global_position = porte.to_global(Vector3(x, haut, 14.0))
	_heros.reset_physics_interpolation()
	var sens := -porte.global_basis.z
	_heros.get_node("CameraPivot").rotation.y = atan2(-sens.x, -sens.z)
	await _images(2)
	vol.tirer(sens * 16.0 + Vector3.UP * 2.0)
	var a_plane: bool = vol.actif()
	_fond = INF
	for i in int(2.5 * Engine.physics_ticks_per_second):
		await physics_frame
		_fond = minf(_fond, porte.to_local(_heros.global_position).z)
	if vol.actif():
		vol.arreter()
	await _images(10)
	return a_plane


# Un ennemi poussé à la vitesse de sa course, avec sa vraie forme et ses vrais calques.
func _pousser_un_ennemi(porte: Node3D, de: Vector3, vers: Vector3) -> Vector3:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = ENNEMI
	current_scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	ennemi.global_position = porte.to_global(de) + Vector3.UP * 0.4
	var sens := (porte.to_global(vers) - porte.to_global(de)).normalized()
	await _images(2)
	for i in int(COURSE_S * Engine.physics_ticks_per_second):
		ennemi.velocity = sens * 7.0 + Vector3.DOWN * 4.0
		ennemi.move_and_slide()
		await physics_frame
	var fin := porte.to_local(ennemi.global_position)
	ennemi.queue_free()
	return fin


# Un tir du jeu. Rend où il s'arrête, vu de la porte ; INF s'il n'a rien touché.
func _tirer(porte: Node3D, de: Vector3, vers: Vector3, masque: int) -> Vector3:
	var tir := Projectile.new()
	tir.direction = (porte.to_global(vers) - porte.to_global(de)).normalized()
	tir.vitesse = 40.0
	tir.portee = 24.0
	tir.masque = masque
	tir.tireur = _heros.get_rid()
	var touche := [Vector3.INF]
	tir.arrive.connect(func(point: Vector3) -> void: touche[0] = porte.to_local(point))
	current_scene.add_child(tir)
	tir.global_position = porte.to_global(de)
	await _images(50)
	if is_instance_valid(tir):
		tir.queue_free()
	return touche[0]


# --- Fermée -----------------------------------------------------------------------------

func _tester_fermee(porte: Node3D) -> void:
	print("\n-- %s, fermée --" % porte.fiche["nom"])
	porte.mettre(false)
	await _images(2)
	# La porte du nord sur toute sa largeur ; les deux autres sont la même, un passage suffit.
	var places := range(-4, 5).map(func(n: int) -> float: return n * 0.95) if porte.fiche.has("mene_a") else [0.0, 2.9]
	for comment: String in ["marche", "saut", "dash"]:
		var pire := INF
		for x: float in places:
			await _courir(porte, Vector3(x, 0.0, PRES), Vector3(x, 0.0, -PRES), comment)
			pire = minf(pire, _fond)
		_verifier(pire > 0.0 and pire < PRES - 2.0, "le héros, %s : arrêté partout, en %d places (au plus près : %.1f m)" % [comment, places.size(), pire])
	var vols := 0
	var au_fond := INF
	for haut: float in [2.0, 5.0, 9.0, 13.0, 18.0]:
		for x: float in ([0.0, -3.0, 3.0] if porte.fiche.has("mene_a") else [0.0]):
			vols += int(await _planer(porte, x, haut))
			au_fond = minf(au_fond, _fond)
	_verifier(vols > 0 and au_fond > 0.0 and au_fond < 10.0, "ni en planant : %d vols, de 2 à 18 m de haut (au plus près : %.1f m)" % [vols, au_fond])
	for x: float in [0.0, 2.0, -3.8]:
		var fin := await _pousser_un_ennemi(porte, Vector3(x, 0.0, PRES), Vector3(x, 0.0, -PRES))
		_verifier(fin.z > 0.0 and fin.y > -1.0, "un ennemi s'arrête, parti de %.1f m du milieu (à %.1f m d'elle)" % [x, fin.z])
	_heros.global_position = porte.to_global(Vector3(20.0, 0.5, 25.0))
	for masque: int in [Projectile.MASQUE_JOUEUR, Projectile.MASQUE_ENNEMI]:
		for x: float in [0.0, 1.0, -3.0]:
			for haut: float in [1.2, 5.5]:
				for cote: float in [1.0, -1.0]:
					var ici := await _tirer(porte, Vector3(x, haut, PRES * cote), Vector3(x, haut, -PRES * cote), masque)
					var bon := ici != Vector3.INF and ici.z * cote > -(EPAISSEUR + 0.45)
					if not bon:
						_verifier(false, "un tir passe à %.1f m du milieu, %.1f m de haut, côté %.0f : %s" % [x, haut, cote, ici])
	_verifier(true, "24 tirs essayés, du héros et des ennemis, des deux côtés")


# --- Ouverte ----------------------------------------------------------------------------

func _tester_ouverte(porte: Node3D) -> void:
	print("\n-- %s, ouverte --" % porte.fiche["nom"])
	# Le pays d'en face n'est pas là : un sol d'essai, au niveau du seuil.
	var sol := StaticBody3D.new()
	var dalle := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(40.0, 1.0, 22.0)
	dalle.shape = boite
	sol.add_child(dalle)
	current_scene.add_child(sol)
	sol.global_transform = porte.global_transform.translated_local(Vector3(0.0, -0.4, -13.0))
	porte.mettre(true)
	await _images(5)
	for x: float in [0.0, 1.8, -1.8]:
		var fin := await _courir(porte, Vector3(x, 0.0, PRES), Vector3(x, 0.0, -PRES))
		_verifier(fin.z < -5.0, "le héros passe, parti de %.1f m du milieu (à %.1f m derrière)" % [x, -fin.z])
	var retour := await _courir(porte, Vector3(0.0, 0.0, -PRES), Vector3(0.0, 0.0, PRES))
	_verifier(retour.z > 5.0, "il revient")
	var ennemi := await _pousser_un_ennemi(porte, Vector3(0.0, 0.0, PRES), Vector3(0.0, 0.0, -PRES))
	_verifier(ennemi.z < -5.0, "un ennemi passe aussi (à %.1f m derrière)" % -ennemi.z)
	_heros.global_position = porte.to_global(Vector3(20.0, 0.5, 25.0))
	var libre := await _tirer(porte, Vector3(0.0, 1.5, PRES), Vector3(0.0, 1.5, -PRES), Projectile.MASQUE_JOUEUR)
	_verifier(libre == Vector3.INF or libre.z < -PRES, "un tir passe au milieu")
	for cote: float in [1.0, -1.0]:
		# Le battant est en biais : on glisse le long de lui jusqu'au gond. Ce qui compte, c'est
		# de rester du côté du passage (dans son repère, z > 0 ; porte_de_guerre.gd, _angle()).
		var battant: Node3D = porte._battants.filter(func(b: Node3D) -> bool: return signf(b.position.x) == cote)[0]
		var contre := await _courir(porte, Vector3(0.0, 0.0, -2.6), Vector3(cote * 9.0, 0.0, -2.6))
		var dedans := battant.to_local(porte.to_global(contre)).z
		_verifier(dedans > 0.0, "mais pas à travers le battant : le héros s'arrête à %.1f m du milieu, %.2f m devant lui" % [contre.x * cote, dedans])
		var pousse := await _pousser_un_ennemi(porte, Vector3(0.0, 0.0, -2.6), Vector3(cote * 9.0, 0.0, -2.6))
		dedans = battant.to_local(porte.to_global(pousse)).z
		_verifier(dedans > 0.0, "l'ennemi non plus, %.1f m, %.2f m devant lui" % [pousse.x * cote, dedans])
		_heros.global_position = porte.to_global(Vector3(20.0, 0.5, 25.0))
		var tir := await _tirer(porte, Vector3(0.0, 1.5, -2.6), Vector3(cote * 9.0, 1.5, -2.6), Projectile.MASQUE_ENNEMI)
		_verifier(tir != Vector3.INF and tir.x * cote < 3.8, "un tir s'arrête sur le battant (%s)" % tir)
	sol.queue_free()
	porte.mettre(false)
	await _images(5)
