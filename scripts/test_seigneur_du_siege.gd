extends SceneTree
## =============================================================================
## test_seigneur_du_siege.gd — Le seigneur draugr entre plus tôt et tient deux à trois minutes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_seigneur_du_siege.gd
## Un héros qui frappe fort (8 % de sa vie par seconde : seul, il tomberait en 13 s) et abat sa
## garde dix secondes après qu'elle s'est levée. Les phases, la garde, la colère, le journal, et /kill
## qui passe outre. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CommandeKill := preload("res://scripts/commande_kill.gd")

var _echecs := 0
var _nuit: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _compter(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l).size()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	banc.heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	await _les_phases()
	await _kill()
	print("SEIGNEUR DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _venu() -> CharacterBody3D:
	_nuit.feux_pour_essayer = {"feux": 0}  # aucune charge : le chef reste au héros
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	_nuit.heros().global_position = Vector3(30, 9.1, 0.8)
	for i in 60 * 30:
		await _images(1)
		_nuit.suite.cible_salle.pv = _nuit.suite.cible_salle.pv_max  # la porte tient
		if is_instance_valid(_nuit.suite.seigneur):
			break
	return _nuit.suite.seigneur


func _les_phases() -> void:
	print("-- Ses phases --")
	_lignes.clear()
	var lui := await _venu()
	_verifier(lui != null, "il entre")
	if lui == null:
		return
	var avant: float = _nuit.suite.aube_s() - _nuit.heure
	_verifier(absf(avant - float(_nuit.reglages["suite"]["seigneur"]["avant_l_aube_s"])) < 2.0 and avant > 200.0,
		"il entre %.0f s avant l'aube (110 avant)" % avant)
	lui.distance_detection = 0.0  # il reste là : on compte le temps, pas la course
	var phases: Node = _nuit.suite.phases_du_seigneur
	var debut: float = _nuit.heure
	var coup := maxi(roundi(lui.pv_max * 0.04), 1)  # toutes les demi-secondes
	var garde_levee := -1.0
	var sans_effet := true
	var plancher_tenu := true
	var colere := false
	var cadence: float = lui.cadence_attaque
	while is_instance_valid(lui) and lui.est_vivant() and _nuit.heure - debut < 400.0:
		await _images(30)
		_nuit.suite.cible_salle.pv = _nuit.suite.cible_salle.pv_max
		_nuit.suite._entree_dans = 100000.0  # personne d'autre n'entre : sa garde a toute la place
		var vie: int = lui.personnage.obtenir_pv()
		lui.subir_degats(coup)
		if phases.garde():
			if garde_levee < 0.0:
				garde_levee = _nuit.heure
			sans_effet = sans_effet and lui.personnage.obtenir_pv() == vie
			if _nuit.heure - garde_levee > 10.0:
				for g: CharacterBody3D in phases.gardes.duplicate():
					CommandeKill.achever(g)
		if phases.phase == 0 and _nuit.heure - debut < 30.0:
			plancher_tenu = plancher_tenu and float(lui.personnage.obtenir_pv()) / lui.pv_max >= 0.659
		if phases.phase == 2 and not colere:
			colere = true
			_verifier(lui.cadence_attaque < cadence, "la colère : il frappe plus vite (%.2f s au lieu de %.2f)" % [lui.cadence_attaque, cadence])
	var duree: float = _nuit.heure - debut
	_verifier(not (is_instance_valid(lui) and lui.est_vivant()), "il finit par tomber")
	_verifier(duree >= 120.0 and duree <= 180.0, "il tient %d min %02d s, deux à trois minutes (24 s avant)" % [int(duree) / 60, int(duree) % 60])
	_verifier(plancher_tenu, "frapper plus fort ne raccourcit pas la première phase")
	_verifier(garde_levee >= 0.0 and sans_effet, "sa garde levée, aucun coup ne le touche")
	_verifier(colere, "la troisième phase vient")
	for morceau in ["phase 1 sur 3", "phase 2 sur 3", "phase 3 sur 3", "appelle sa garde", "garde du seigneur des morts est abattue", "ne porte pas", "ne cède pas encore", "le seigneur des morts est tombé"]:
		_verifier(_compter(morceau) > 0, "au journal : « %s »" % morceau)


func _kill() -> void:
	print("-- /kill --")
	var lui := await _venu()
	if lui == null:
		_verifier(false, "il entre")
		return
	CommandeKill.achever(lui)
	await _images(5)
	_verifier(not lui.est_vivant(), "/kill l'abat d'un coup, phases ou non")
