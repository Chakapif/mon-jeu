extends SceneTree
## =============================================================================
## test_boss_zones.gd — On n'est touché que dans la zone annoncée
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_zones.gd
##
## Souffle : une grille autour de la zone, un mur, les flammes, la sortie à la
## course. Charge : huit places autour du corps, la longueur, le pas par image.
## La carte d'essai, mais sur une plate-forme en l'air.

const HAUT := Vector3(0.0, 100.0, 0.0)

var _echecs := 0
var _scene: Node
var _boss: CharacterBody3D
var _joueur: CharacterBody3D
var _etape := "chargement de la carte"
var _fini_avant := 0  # ms : au-delà, le test est figé


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + 240000
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Zones du boss ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	_scene = load("res://scenes/essai.tscn").instantiate()
	# Ni évènement, ni squelettes, ni autre dragon : seul le boss.
	for nom: String in ["EvenementManche", "DragonVolant", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	# La charge tue le joueur : la carte reste, on y regarde la suite.
	Catalogue.forcer_systeme("coups_plafonnes", false)  # la règle d'origine ; plafonnés : test_dragons_un_coup.gd
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	# On mesure ici les dessins d'avant ; les nouveaux ont leur test : test_effets_dragons.gd.
	Catalogue.forcer_systeme("effets_dragons", false)
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	_boss = get_first_node_in_group("boss")
	if _joueur == null or _boss == null:
		_verifier(false, "joueur et boss présents sur la carte d'essai")
		quit(1)
		return
	_joueur.set_physics_process(false)
	_boite(HAUT + Vector3(0.0, -1.0, 0.0), Vector3(160.0, 2.0, 160.0))

	_etape = "coup de pied"
	_coup_de_pied()
	_etape = "souffle"
	await _souffle()
	_etape = "charges"
	await _charges()
	_etape = "carte de jeu"
	_carte_de_jeu()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé à l'étape : " + _etape)
		quit(1)


func _remettre(place: Vector3) -> void:
	_boss.oublier_joueur()
	_boss.circuit = PackedVector3Array()
	_boss.etat = _boss.Etat.REPOS
	root.get_node("Joueur").personnage.restaurer_tout()
	_boss.global_position = HAUT + Vector3.UP * 0.1
	_boss.velocity = Vector3.ZERO
	_boss.poste = _boss.global_position
	_boss.reset_physics_interpolation()
	_joueur.global_position = HAUT + place + Vector3.UP * 0.05
	_boss.traque = true  # au-delà de 40 m, sinon il abandonne
	await _images(4)
	_boss.subir_degats(1)
	_boss._tourner_vers(Vector3.BACK)


# La zone dessinée et la zone qui étourdit : le tour du corps, 2 m de plus.
func _coup_de_pied() -> void:
	var rayon: float = _boss.reglages["pied"]["rayon"]
	_boss.global_position = HAUT + Vector3.UP * 0.1
	_boss.preparer_coup_de_pied()
	# De -4 à 2,5 m d’axe, plus l’épaisseur et "rayon" à chaque bout.
	var taille: Vector3 = _boss._zone.mesh.get_aabb().size
	var long := maxf(taille.x, taille.z)
	_verifier(absf(long - (6.5 + 2.0 * (2.5 + rayon))) < 0.3, "coup de pied : zone de %.1f m de long" % long)
	var devant: Vector3 = _boss.avant()
	_verifier(_boss.dans_le_coup_de_pied(_boss.global_position + devant * (5.0 + rayon - 0.2))
		and not _boss.dans_le_coup_de_pied(_boss.global_position + devant * (5.0 + rayon + 0.2)),
		"coup de pied : on n'est touché que dans la zone")
	_boss._annuler_attaque()


# La forme, sans la mort : la même fonction que celle qui tue.
func _souffle() -> void:
	var s: Dictionary = _boss.reglages["souffle"]
	var portee: float = s["portee"]
	var demi := deg_to_rad(s["demi_angle"])
	await _remettre(Vector3(0.0, 0.0, 60.0))
	var dehors_touches := 0
	var dedans := 0
	var pire := 0.0  # le plus long chemin pour sortir
	for i in range(-28, 29):
		for k in range(-28, 29):
			var p := Vector3(i, 0.0, k)
			if not _boss.dans_le_souffle(_boss.global_position + p):
				continue
			dedans += 1
			if p.length() > portee or absf(Vector3.BACK.signed_angle_to(p, Vector3.UP)) > demi:
				dehors_touches += 1
			# Pas sur son corps : le joueur n'y tient pas.
			if _boss.distance_bord(_boss.global_position + p) >= 0.4:
				pire = maxf(pire, _sortie(p))
	_verifier(dedans > 300 and dehors_touches == 0, "souffle : %d points touchés, %d hors de la zone" % [dedans, dehors_touches])
	_verifier(not _boss.dans_le_souffle(_boss.global_position + Vector3(0.0, 3.0, 10.0)), "les pieds en l'air : indemne")
	var marge := float(s["annonce"]) - pire / 10.0
	_verifier(marge > 0.5, "non étourdi, sortie au pire à %.1f m : marge la plus faible %.2f s" % [pire, marge])

	# Zone, mort et flammes finissent au même endroit.
	_boss._entrer(_boss.Phase.RECUL, 0.05)
	_boss._zone = _boss.Effets.cone(_boss, _boss.avant(), portee, s["demi_angle"], Color.RED)
	await _images(6)
	var zone: MeshInstance3D = _boss._zone
	var feu: CPUParticles3D = _boss.find_child("Souffle", false, false)
	_verifier(is_instance_valid(zone) and zone.is_inside_tree() and _boss.phase == _boss.Phase.SOUFFLE, "la zone reste pendant le souffle")
	var bout_zone := 0.0
	var boite := zone.mesh.get_aabb()
	bout_zone = boite.end.z - _boss.global_position.z
	var bout_feu: float = feu.global_position.z - _boss.global_position.z \
		+ feu.initial_velocity_max * feu.lifetime * Vector2(feu.direction.x, feu.direction.z).length()
	_verifier(bout_feu <= bout_zone + 0.1 and bout_feu >= bout_zone - 2.0,
		"flammes jusqu'à %.1f m, zone jusqu'à %.1f m" % [bout_feu, bout_zone])
	_verifier(absf(bout_zone - portee) < 0.3 and portee == 22.0, "zone rouge de %.1f m" % bout_zone)
	var marge_j: float = s["marge_joueur"]
	_verifier(_boss.dans_le_souffle(_boss.global_position + Vector3(0.0, 0.0, portee - marge_j - 0.1))
		and not _boss.dans_le_souffle(_boss.global_position + Vector3(0.0, 0.0, portee - marge_j + 0.1)),
		"la mort s'arrête à %.1f m" % (portee - marge_j))
	await _images(70)
	_verifier(not is_instance_valid(zone), "puis la zone disparaît")

	await _remettre(Vector3(0.0, 0.0, 60.0))
	var mur := _boite(HAUT + Vector3(0.0, 2.0, 12.0), Vector3(6.0, 4.0, 0.6))
	await _images(2)
	_verifier(_boss.dans_le_souffle(_boss.global_position + Vector3(0.0, 0.0, 9.0))
		and not _boss.dans_le_souffle(_boss.global_position + Vector3(0.0, 0.0, 16.0)), "un mur arrête la zone mortelle")
	mur.free()


# Combien de mètres à plat pour sortir de la zone, dans la meilleure direction.
func _sortie(p: Vector3) -> float:
	for pas in range(1, 100):
		for k in 24:
			var q := p + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 24.0) * pas * 0.5
			if not _boss.dans_le_souffle(_boss.global_position + q) and _boss.distance_bord(_boss.global_position + q) >= 0.4:
				return pas * 0.5
	return 50.0


func _charges() -> void:
	var c: Dictionary = _boss.reglages["charge"]
	# Huit places autour du corps (il regarde vers +Z), au contact puis à 1 m.
	for ecart: float in [0.45, 1.0]:
		var bord: float = 2.5 + ecart
		var places := [Vector3(0, 0, 2.5 + bord), Vector3(bord, 0, 2.5), Vector3(bord, 0, -1.0),
			Vector3(bord, 0, -4.0), Vector3(0, 0, -4.0 - bord), Vector3(-bord, 0, -4.0),
			Vector3(-bord, 0, -1.0), Vector3(-bord, 0, 2.5)]
		var morts: Array[int] = []
		for k in places.size():
			await _remettre(places[k])
			_boss.preparer_charge()
			# La direction est figée : devant lui, comme le couloir.
			_boss._tourner_vers(Vector3.BACK)
			_boss._longueur = 12.0
			_boss._charger()
			_etape = "charge à %.2f m, place %d" % [ecart, k]
			await _images(90)
			if _boss.est_neutre():
				morts.append(k)
		var devant_seul: Array[int] = [0]
		_verifier(morts == devant_seul, "charge à %.2f m du corps : morts aux places %s (0 : devant)" % [ecart, morts])

	for ips: int in [60, 10]:
		Engine.physics_ticks_per_second = ips
		var pas_max := 0.0
		for distance: float in [5.0, 15.0, 30.0, 45.0]:
			await _remettre(Vector3(0.0, 0.0, distance))
			_boss.preparer_charge()
			# Trop près, le joueur a été écarté du corps : sa vraie distance.
			var ecart := Vector2(_joueur.global_position.x - _boss.global_position.x,
				_joueur.global_position.z - _boss.global_position.z).length()
			var voulue := maxf(c["distance_min"], ecart + float(c["depassement"]))
			var couloir: float = _boss._zone.mesh.get_aabb().end.z - _boss.global_position.z - 5.0
			_joueur.global_position = HAUT + Vector3(20.0, 0.05, distance)
			var depart: Vector3 = _boss.global_position
			var avant := depart
			var zone_tenue := true
			_etape = "charge à %d images/s, joueur à %d m" % [ips, int(distance)]
			for i in ips * 8:
				await physics_frame
				pas_max = maxf(pas_max, Vector2(_boss.global_position.x - avant.x, _boss.global_position.z - avant.z).length())
				avant = _boss.global_position
				if _boss.phase == _boss.Phase.CHARGE and not is_instance_valid(_boss._zone):
					zone_tenue = false
				if _boss.phase == _boss.Phase.ESSOUFFLE:
					break
			_verifier(_boss.phase == _boss.Phase.ESSOUFFLE, "la charge part et finit en moins de 8 s")
			var faite := Vector2(avant.x - depart.x, avant.z - depart.z).length()
			_verifier(absf(faite - voulue) < 0.6 and absf(couloir - voulue) < 0.3 and zone_tenue,
				"%d images/s, joueur à %d m : course %.1f m, couloir %.1f m, attendu %.1f" % [
				ips, int(distance), faite, couloir, voulue])
		_verifier(pas_max <= 20.0 / ips + 0.05, "%d images/s : au plus %.2f m entre deux images" % [ips, pas_max])
	Engine.physics_ticks_per_second = 60


# Les nouvelles valeurs sont celles de la carte d'essai seule.
func _carte_de_jeu() -> void:
	var catalogue: GDScript = load("res://scripts/bdd/catalogue.gd")
	catalogue.choisir_reglages("")
	var boss: Dictionary = catalogue.obtenir_pnj("dragon_boss")["boss"]
	_verifier(boss["souffle"]["portee"] == 14.0 and boss["charge"]["distance"] == 30.0
		and not boss["charge"].has("depassement"), "carte de jeu : souffle de %.0f m et charge de %.0f m, comme avant" % [
		boss["souffle"]["portee"], boss["charge"]["distance"]])
	var commun: Dictionary = boss.duplicate(true)
	catalogue.choisir_reglages("essai")
	var essai: Dictionary = catalogue.obtenir_pnj("dragon_boss")["boss"]
	_verifier(essai["souffle"]["portee"] == 22.0, "carte d'essai : 22 m")
	# Le bloc est recopié : une clé ajoutée au commun doit l'être aussi.
	var oubliees := _cles_absentes(commun, essai, "boss")
	_verifier(oubliees.is_empty(), "carte d'essai : clés du bloc commun oubliées %s" % [oubliees])


func _cles_absentes(commun: Dictionary, essai: Dictionary, chemin: String) -> Array[String]:
	var absentes: Array[String] = []
	for cle: String in commun:
		if not essai.has(cle):
			absentes.append(chemin + "." + cle)
		elif commun[cle] is Dictionary and essai[cle] is Dictionary:
			absentes.append_array(_cles_absentes(commun[cle], essai[cle], chemin + "." + cle))
	return absentes


func _boite(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	_scene.add_child(corps)
	corps.global_position = centre
	return corps


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
