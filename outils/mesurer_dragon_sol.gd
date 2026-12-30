extends "res://scripts/test_dragon_machoire.gd"
## =============================================================================
## mesurer_dragon_sol.gd — Le combat du dragon vert posé, en chiffres
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesurer_dragon_sol.gd
##   ... -- rare epique        : les couleurs d'équipement
##   ... -- reaction=1.0       : secondes avant qu'il commence à fuir (0,5)
##   ... -- essais=3           : combats de chaque sorte, chacun avec d'autres cartes
##   ... -- nues, ou classe    : sans carte, ou rien que celles de sa classe
##
## Un robot se bat pour de vrai sur Jeanzantest, au niveau d'une vague 10 : vraies touches,
## vraies recharges, vraie mana, une carte par niveau, dont une sur deux de sa classe. Il ne fuit qu'après son temps de
## réaction et ne frappe pas en fuyant. Touché, il est soigné : on compte ce qu'il aurait
## perdu. N'écrit rien, ne juge rien : les règles sont dans test_dragon_machoire.gd et
## test_dragon_feu.gd.

const TOUCHES := {"guerrier": [5, 1, 0, 3], "elfe": [5, 0, 1], "mage": [5, 1, 0]}
const APPUI := 12       # images entre deux touches
const AU_LARGE := 15.0  # m du milieu du dragon : l'elfe et le magicien
const AU_PLUS_S := 400

var _reaction := 0.5
var _fuite := Vector3.ZERO


func _lancer() -> void:
	var couleurs := []
	var essais := 3
	var cartes := "une sur deux de sa classe"
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("reaction="):
			_reaction = float(mot.get_slice("=", 1))
		elif mot.begins_with("essais="):
			essais = int(mot.get_slice("=", 1))
		elif mot in ["nues", "classe"]:
			cartes = mot
		else:
			couleurs.append(mot)
	if couleurs.is_empty():
		couleurs = ["rare", "epique"]
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.personnage.definir_niveau(NIVEAU)
	await _images(120)
	print("=== Niveau %d, il réagit en %.1f s, %s ===" % [NIVEAU, _reaction, "cartes : " + cartes])
	for couleur: String in couleurs:
		for style: String in TOUCHES:
			for essai in essais:
				await _preparer(style, couleur, cartes, essai)
				await _se_battre(style, couleur)
			await _rester_immobile(style, couleur)
	print("=== fini ===")
	quit()


func _preparer(style: String, couleur: String, cartes: String, graine: int) -> void:
	current_scene.get_node("CommandesStyles").style(PackedStringArray([style, couleur]))
	var ameliorations: Object = _joueur.ameliorations
	current_scene.get_node("CommandesStyles").niveau(PackedStringArray([str(NIVEAU)]))  # une victoire en donne
	ameliorations.reinitialiser()
	ameliorations.oublier_les_choix()
	var prises := []
	if cartes != "nues":
		for niveau in range(2, NIVEAU + 1):
			var trois: Array = ameliorations.tirer(3, mini(niveau, 9), [], graine * 100 + niveau)
			var siennes := trois.filter(func(c: Dictionary) -> bool: return (c.get("style", "") == style) == (cartes == "classe" or niveau % 2 == 0))
			var carte: Dictionary = (siennes if not siennes.is_empty() else trois)[0]
			ameliorations.donner(carte["id"], carte["rarete"])
			prises.append("%s %s" % [carte["id"], carte["rarete"]])
	await _images(30)
	await _le_dragon_est_pose()
	_joueur.personnage.definir_mana(_joueur.personnage.obtenir_mana_max())
	print("  cartes : %s" % ", ".join(prises))


func _se_battre(style: String, couleur: String) -> void:
	var combat: Node = _corps.get_node("CombatJoueur")
	var cible: Node3D = _combat.cible
	var vie := _pv()
	var debut := Engine.get_physics_frames()
	var vu := 0
	var recus := {}
	var reste := 1.0
	var mort_s := -1.0
	var pire := 1.0
	_fuite = Vector3.ZERO
	while is_instance_valid(cible) and cible.est_vivant() and Engine.get_physics_frames() - debut < AU_PLUS_S * 60:
		current_scene.get_node("Player/Ciblage").choisir(cible)
		var vers := cible.global_position - _corps.global_position
		_corps.camera_rig.rotation.y = atan2(vers.x, vers.z) + PI
		vu = vu + 1 if _annonce() else 0
		var menace: bool = _attaque.menace(_corps.global_position)
		if menace and (_attaque.etat == _attaque.Etat.FRAPPE or vu >= _reaction * 60.0):
			_fuir()
		else:
			_fuite = Vector3.ZERO
			if not _marcher(_place(style)) and Engine.get_physics_frames() % APPUI == 0:
				for case: int in TOUCHES[style]:
					if combat.lancer_case(case):
						break
		await _images(1, true)
		for coup: Array in _coups:
			var part: float = float(coup[1]) / _joueur.personnage.obtenir_pv_max()
			recus[coup[0]] = recus.get(coup[0], 0) + 1
			reste -= part
			pire = minf(pire, reste)
			if reste <= 0.001 and mort_s < 0.0:
				mort_s = (Engine.get_physics_frames() - debut) / 60.0
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		_coups.clear()
	Input.action_release("avancer")
	var duree := (Engine.get_physics_frames() - debut) / 60.0
	print("%s %s : %.0f s, %.0f dégâts par seconde sur %d ; coups reçus %s ; %s" % [style, couleur, duree, vie / duree, vie, recus,
		"serait mort à %.0f s" % mort_s if mort_s > 0.0 else "vivant, avec %d %% de sa vie" % roundi(reste * 100.0)])
	await _images(200)


# Où il se bat : le chevalier contre le corps, du côté où il est, les autres au large.
func _place(style: String) -> Vector3:
	var sens := (_corps.global_position - _sommet()) * Vector3(1, 0, 1)
	sens = sens.normalized() if sens.length() > 0.5 else _combat.cible.avant()
	if style != "guerrier":
		return _sommet() + sens * AU_LARGE
	var point := _corps.global_position
	var ecart: float = _combat.cible.distance_bord(point)
	if ecart > 0.6 and ecart < 1.8:
		return point
	point = _sommet()
	while _combat.cible.distance_bord(point) < 1.2:
		point += sens * 0.1
	return point


# Vrai s'il y court : pas à travers du rouge.
func _marcher(but: Vector3) -> bool:
	var vers := (but - _corps.global_position) * Vector3(1, 0, 1)
	var libre := vers.length() > 0.8
	for i in 6:
		libre = libre and not _attaque.menace(_corps.global_position + vers * (i + 1) / 6.0)
	if not libre:
		Input.action_release("avancer")
		return false
	_courir(vers)
	return true


func _fuir() -> void:
	if _fuite == Vector3.ZERO:
		var sortie := _sortie(_attaque.zones, _a_plat(_corps.global_position), _a_plat(_sommet()), _iles.positions[-1].w - BORD)
		_fuite = Vector3(sortie.y, 0.0, sortie.z)
	_courir(_fuite)


func _courir(vers: Vector3) -> void:
	_corps.cap = atan2(vers.x, vers.z)
	Input.action_press("avancer")


# Devant sa gueule sans bouger ni se soigner : combien de coups avant de mourir.
func _rester_immobile(style: String, couleur: String) -> void:
	current_scene.get_node("CommandesStyles").niveau(PackedStringArray([str(NIVEAU)]))
	await _le_dragon_est_pose()
	_combat.ile.coups.prochaine = 0
	await _poser(_devant(10.5))
	var debut := Engine.get_physics_frames()
	var recus := []
	var perdu := 0.0
	while perdu < 0.999 and Engine.get_physics_frames() - debut < 3600:
		await _images(1, true)
		for coup: Array in _coups:
			perdu += float(coup[1]) / _joueur.personnage.obtenir_pv_max()
			recus.append("%s %.1f %%" % [coup[0], 100.0 * coup[1] / _joueur.personnage.obtenir_pv_max()])
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		_coups.clear()
	print("%s %s, immobile : mort en %d coups, %.0f s %s" % [style, couleur, recus.size(), (Engine.get_physics_frames() - debut) / 60.0, recus])
