extends SceneTree
## =============================================================================
## test_coups_a_travers.gd — Aucun ennemi ne touche à travers une porte, un mur, une herse
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coups_a_travers.gd
## Sur le banc du grand siège. Le héros est enfermé entre quatre murs, chaque sorte d'ennemi est
## collée dehors : aucun coup. Les murs retirés, le même ennemi le touche. Puis les vraies
## portes : la brute du bélier derrière la grande porte, des soldats derrière la herse.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Calques := preload("res://scripts/calques.gd")
const Mission := preload("res://scripts/mission.gd")
const ICI := Vector3(-22.0, 0.1, 26.0)
const SORTES := ["squelette_guerrier", "squelette_bretteur", "squelette_hache", "squelette_hache_bouclier",
	"squelette_chevalier", "squelette_golem", "seigneur_draugr", "infernal"]

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _coups := 0


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	_heros.get_node("StatsVitales").blesse.connect(func(_pris: int) -> void: _coups += 1)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.set_physics_process(false)  # l'heure est arrêtée
	for sorte: String in SORTES:
		await _enfermer(sorte)
	await _derriere_la_porte()
	await _derriere_la_herse()
	Catalogue.choisir_reglages("")
	_verifier(not Catalogue.systeme_actif("murs_arretent_les_coups"), "la carte de jeu garde sa règle")
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(not Catalogue.systeme_actif("murs_arretent_les_coups"), "Jeanzantest aussi")
	print("COUPS À TRAVERS : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _creer(sorte: String, ou: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _nuit.creer(sorte, ou, "essai")
	ennemi.tours = null  # rien ne le retient de frapper
	ennemi.pv_max = 1000000
	ennemi.personnage.definir_pv_max(1000000)
	ennemi.personnage.definir_pv(1000000)
	return ennemi


func _enfermer(sorte: String) -> void:
	_heros.global_position = ICI
	var murs := StaticBody3D.new()
	murs.collision_layer = Calques.DECOR
	for cote: Array in [[Vector3(0, 0, 0.9), Vector3(2.1, 5, 0.3)], [Vector3(0, 0, -0.9), Vector3(2.1, 5, 0.3)],
			[Vector3(0.9, 0, 0), Vector3(0.3, 5, 2.1)], [Vector3(-0.9, 0, 0), Vector3(0.3, 5, 2.1)]]:
		var forme := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = cote[1]
		forme.shape = boite
		forme.position = cote[0] + Vector3.UP * 2.5
		murs.add_child(forme)
	murs.position = ICI
	_nuit.add_child(murs)
	var ennemi := _creer(sorte, ICI + Vector3(0, 0, 1.75))
	_coups = 0
	await _secondes(12.0)
	_verifier(_coups == 0, "%s : %d coup(s) à travers un mur en 12 s" % [ennemi.personnage.obtenir_nom(), _coups])
	murs.free()
	ennemi.global_position = ICI + Vector3(0, 0, 1.75)
	_coups = 0
	await _secondes(12.0)
	_verifier(_coups > 0, "le mur retiré, il touche (%d coups en 12 s)" % _coups)
	ennemi.free()
	await _secondes(0.2)


func _derriere_la_porte() -> void:
	_heros.global_position = Vector3(12.4, 0.1, -3.7)  # collé à la porte, comme pour poser un étai
	_nuit.belier.venir()
	_nuit.belier._arriver()
	_nuit.belier.set_physics_process(false)  # la porte tient
	var brute: CharacterBody3D = _nuit.belier.brute
	brute.tours = null
	var depart := brute.global_position
	brute.global_position = Vector3(12.4, 0.1, -7.0)
	_coups = 0
	await _secondes(20.0)
	_verifier(_coups == 0, "la brute du bélier : %d coup(s) à travers la grande porte en 20 s" % _coups)
	_verifier(brute.global_position.distance_to(depart) < 8.0 and brute.global_position.z < -4.0, "elle reste dehors, à %.1f m de son poste" % brute.global_position.distance_to(depart))
	brute.global_position = Vector3(12.4, 0.1, -7.0)
	Catalogue.forcer_systeme("murs_arretent_les_coups", false)
	_coups = 0
	await _secondes(20.0)
	# La porte la tient maintenant à distance du bois (porte.gd, « devant_m ») : même sans le
	# système, son coup n'atteint plus le héros collé derrière.
	_verifier(_coups == 0 and brute.global_position.z < -5.5, "le système éteint, la porte épaisse la tient encore à distance (%d coup(s), z %.1f)" % [_coups, brute.global_position.z])
	Catalogue.forcer_systeme("murs_arretent_les_coups", true)
	brute.queue_free()
	await _secondes(0.2)


func _derriere_la_herse() -> void:
	var suite: Node3D = _nuit.suite
	if suite.has_method("_bouger_la_herse"):
		suite._bouger_la_herse(true)
	else:
		suite.herse.lacher()
	await _secondes(1.0)
	_heros.global_position = Vector3(-12.0, 0.1, 46.8)
	var eux: Array[CharacterBody3D] = []
	for sorte: String in ["squelette_golem", "squelette_hache", "squelette_guerrier"]:
		eux.append(_creer(sorte, Vector3(-13.2 + eux.size() * 1.2, 0.1, 43.2)))
	_coups = 0
	await _secondes(15.0)
	_verifier(_coups == 0, "trois ennemis à la herse baissée : %d coup(s) au travers en 15 s" % _coups)
	# Qui vient la frapper s'arrête à sa portée devant la boîte : là, elle le retient (« butee_m »),
	# le héros derrière ne le détourne pas. Depuis que la herse est épaissie (#1570), ils
	# s'arrêtaient juste au-delà : plus personne n'était retenu.
	var seuil: Vector3 = suite.herse.cible.global_position
	for ennemi in eux.slice(1):  # le golem est la brute : elle, elle la soulève
		var arret: float = suite.herse.cible.rayon + float(ennemi.portee_attaque) + Mission.MARGE
		_verifier(suite.herse._bute(seuil - Vector3(0, 0, arret)), "%s s'arrête à %.1f m pour la frapper : elle le retient" % [ennemi.name, arret])
	for ennemi in eux:
		ennemi.queue_free()
