extends SceneTree
## Coups de griffe de Cethiel sur la carte d'essai.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_griffes.gd

const Etourdissement := preload("res://scripts/etourdissement.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")

var _echecs := 0
var _nb := 0
var _boss: Node3D
var _joueur: CharacterBody3D
var _coups: Array = []


func _init() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	_nb += 1
	if not vrai:
		_echecs += 1
	print(("OK    " if vrai else "ECHEC ") + quoi)


func _devant(metres: float, degres := 0.0) -> Vector3:
	# À [metres] du bord du corps, dans la direction donnée depuis son centre.
	var sens: Vector3 = _boss.avant().rotated(Vector3.UP, deg_to_rad(degres))
	var d := 1.0
	while _boss.distance_bord(_boss.global_position + sens * d) < metres:
		d += 0.1
	return _boss.global_position + sens * d


## Nombre de coups en [secondes], le joueur tenu à [point], le boss figé. Sa vie
## repart pleine : sinon les griffes et un arbalétrier le tuent avant la fin.
func _compter(point: Vector3, phase: String, secondes: float) -> int:
	root.get_node("Joueur").personnage.restaurer_tout()
	_boss.phase = _boss.Phase[phase]
	_boss.get_node("Griffes")._attente = 0.0
	_coups.clear()
	for i in roundi(secondes * 60.0):
		_joueur.global_position = point
		await physics_frame
	return _coups.size()


func _tout() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var monde: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	current_scene = monde
	for i in 30:
		await physics_frame
	monde.find_child("EvenementManche", true, false)._rendre("boss")
	for i in 10:
		await physics_frame
	_boss = get_first_node_in_group("boss")
	_joueur = get_first_node_in_group("joueur")
	_joueur.set_physics_process(false)
	_boss.set_physics_process(false)
	var personnage = root.get_node("Joueur").personnage
	var griffes: Node = _boss.get_node("Griffes")
	griffes.a_griffe.connect(func(d): _coups.append(d))

	_verifier(await _compter(_devant(1.0), "PAUSE", 4.0) == 0, "calme : il ne griffe pas")
	_boss.etat = _boss.Etat.ATTAQUE
	personnage.definir_pv(personnage.obtenir_pv_max())
	var pv: int = personnage.obtenir_pv()
	var devant := await _compter(_devant(2.0), "PAUSE", 6.1)
	var attendu := maxi(roundi(personnage.obtenir_pv_max() * RegleDegats.avant_armure(0.02, "rare")), 1)
	_verifier(devant == 4, "devant : un coup toutes les 2 s (%d en 6,1 s)" % devant)
	_verifier(_coups.all(func(d): return d == attendu), "2 %% de la vie maximale sous une armure rare, %d sans armure" % attendu)
	_verifier(personnage.obtenir_pv() < pv, "la vie baisse")
	_verifier(not Etourdissement.est_etourdi(_joueur), "sans étourdir")
	_verifier(await _compter(_devant(3.8, 40.0), "PAUSE", 4.0) > 0, "devant à 40 degrés, 3,8 m : touché")
	_verifier(await _compter(_devant(2.0, 90.0), "PAUSE", 4.0) == 0, "sur le côté : rien")
	_verifier(await _compter(_devant(2.0, 180.0), "PAUSE", 4.0) == 0, "derrière : rien")
	_verifier(await _compter(_devant(4.5), "PAUSE", 4.0) == 0, "à 4,5 m du corps : rien")
	for phase in ["PIED", "RECUL", "SOUFFLE", "BALANCE", "CHARGE", "RELEVE"]:
		_verifier(await _compter(_devant(2.0), phase, 3.0) == 0, "pendant %s : rien" % phase)
	_verifier(await _compter(_devant(2.0), "ESSOUFFLE", 1.0) == 1, "essoufflé : il griffe")

	for degres in [0.0, 180.0]:
		Etourdissement.appliquer(_joueur, 3.0)
		var n := await _compter(_devant(1.0, degres), "RECUL", 3.0)
		_verifier(n >= 1, "étourdi (%d degrés) : griffé %d fois en 3 s" % [degres, n])
		await _compter(_devant(8.0), "PAUSE", 1.0)

	# L'enchaînement réel : le souffle part à la même heure.
	personnage.invulnerable = true
	_boss.set_physics_process(true)
	_joueur.global_position = _devant(1.0)
	_boss.traque = true
	_boss.preparer_coup_de_pied()
	var images := 0
	while _boss.phase != _boss.Phase.SOUFFLE and images < 900:
		_joueur.global_position = _devant(1.0)
		await physics_frame
		images += 1
	var prevu: float = _boss.reglages["pied"]["annonce"] + _boss.reglages["souffle"]["annonce"]
	_verifier(absf(images / 60.0 - prevu) < 0.15, "le souffle n'est pas retardé (%.2f s pour %.2f)" % [images / 60.0, prevu])

	# Deux minutes au contact, toutes attaques comprises ; le joueur passe
	# derrière lui pour éviter le souffle et la charge.
	_coups.clear()
	for i in 7200:
		personnage.invulnerable = true
		var evite: bool = _boss.phase in [_boss.Phase.SOUFFLE, _boss.Phase.BALANCE, _boss.Phase.CHARGE]
		_joueur.global_position = _devant(1.0, 180.0 if evite else 0.0)
		await physics_frame
	var total := _coups.size() * 2
	_verifier(_coups.size() >= 5 and _coups.size() <= 60,
			"2 min au contact : %d coups, %d %% de la vie maximale" % [_coups.size(), total])
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)
