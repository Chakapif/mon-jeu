extends SceneTree
## =============================================================================
## test_dragon_combat.gd — Vie, mort et butin du dragon volant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_combat.gd
##
## Le vol de combat est simulé par un faux nœud du groupe "vol_plane".

const PAS := 1.0 / 30.0

var _nb_tests := 0
var _nb_echecs := 0
var _monde: Node3D
var _dragon: Path3D
var _attaques: Node
var _combat: Node
var _joueur: CharacterBody3D
var _vol: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du combat contre le dragon volant ===")
	root.get_node("Sauvegarde").chemin = "user://test_dragon_combat.json"
	_monde = load("res://scenes/main.tscn").instantiate()
	root.add_child(_monde)
	_dragon = load("res://scenes/essais/dragon_volant.tscn").instantiate()
	_monde.add_child(_dragon)
	_joueur = _monde.get_node("Player")
	for i in 3:
		await process_frame
	_attaques = _dragon.get_node("Attaques")
	_combat = _dragon.get_node("Combat")
	var source := GDScript.new()
	source.source_code = "extends Node\nvar combat := false\nfunc en_vol_de_combat() -> bool:\n\treturn combat\n"
	source.reload()
	_vol = source.new()
	_vol.add_to_group("vol_plane")
	for n in get_nodes_in_group("vol_plane"):
		n.remove_from_group("vol_plane")
	_monde.add_child(_vol)
	_attaques.set_physics_process(false)
	_combat.set_physics_process(false)
	_dragon.set_process(false)
	_joueur.set_physics_process(false)
	# Sur le sol réel : sous le relief, le dragon se poserait au-dessus du joueur.
	_joueur.global_position = _attaques._sol(Vector3(10.0, 40.0, -60.0))
	_attaques.attente = 100000.0
	root.get_node("Joueur").personnage.invulnerable = true
	await _au_sol_et_en_vol()
	root.get_node("Joueur").personnage.invulnerable = false
	_attaques_en_vol()
	await _vie_gardee()
	await _mort_et_retour()
	await _paliers()
	print("=== %d vérifications, %d échec(s) ===" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


func _pas(duree: float) -> void:
	for i in int(round(duree / PAS)):
		_dragon._process(PAS)
		_attaques._physics_process(PAS)
		_combat._physics_process(PAS)
		for boule in get_nodes_in_group("boules_dragon"):
			if not boule.is_queued_for_deletion():
				boule._physics_process(PAS)


func _pv() -> int:
	return _combat.cible.personnage.obtenir_pv()


func _ecart() -> float:
	return _combat.cible.global_position.distance_to(_joueur.global_position)


func _au_sol_et_en_vol() -> void:
	_pas(1.0)
	var pv := _pv()
	var messages := [0]
	_combat.cible.coup_dans_le_vide.connect(func() -> void: messages[0] += 1)
	_combat.cible.subir_degats(100)
	_verifier(_pv() == pv and messages[0] == 1, "là-haut : intouchable, et un message le dit")
	_verifier(_ecart() > 30.0 and not _combat._barre.visible, "il tourne loin, pas de barre")

	_attaques.lancer_pique()
	_pas(5.5)
	_combat.cible.subir_degats(10)
	_verifier(_pv() == pv - 10, "touchable pendant le plongeon")
	_pas(0.8)
	_joueur.global_position = _attaques.zone_centre + Vector3(8, 0, 0)
	_verifier(_attaques.est_au_sol() and _ecart() < 14.0,
			"posé : à portée de sorts (%.1f m)" % _ecart())
	_combat.cible.subir_degats(50)
	_verifier(_pv() == pv - 60 and _combat._barre.visible, "touchable au sol, barre affichée")
	var armes: Node = _joueur.get_node("CombatJoueur")
	_joueur.global_position = _attaques.zone_centre + Vector3(4.5, 0, 0)
	_verifier(armes._a_portee(_combat.cible, 2.4), "posé : à portée d'épée")
	_pas(5.0)
	_combat.cible.subir_degats(100)
	_verifier(_pv() == pv - 60, "remonté : de nouveau intouchable")

	_joueur.global_position = Vector3(10.0, 25.0, -60.0)
	_vol.combat = true
	_attaques.attente = 0.0
	_pas(2.0)
	var loin := 0.0
	var pres := INF
	var vitesse := 0.0
	var avant: Vector3 = _combat.cible.global_position
	for i in 240:
		_pas(PAS)
		loin = maxf(loin, _ecart())
		pres = minf(pres, _ecart())
		vitesse = maxf(vitesse, _combat.cible.global_position.distance_to(avant) / PAS)
		avant = _combat.cible.global_position
	# Jusqu'à 7,3 m : il recule la tête de 2 m pour préparer sa morsure.
	_verifier(loin <= 7.3 and pres >= 3.5, "en vol : il reste au contact (%.1f à %.1f m)" % [pres, loin])
	_verifier(vitesse <= 8.0, "à une vitesse qu'on rattrape (%.1f m/s)" % vitesse)
	_verifier(_attaques.genre == "", "il n'attaque pas pendant le vol")
	_combat.cible.subir_degats(200)  # au premier vol, sa vie s'arrête à 4/6
	_verifier(_pv() == pv - 260, "les coups en vol portent")
	_mesurer("joueur immobile", Vector3.ZERO)
	_mesurer("joueur qui s'éloigne", Vector3(0.0, 0.0, 10.0))
	_mesurer("joueur qui passe de côté", Vector3(10.0, 0.0, 0.0))
	_mesurer("descente", Vector3(6.0, -2.0, -8.0))
	_vol.combat = false
	# Le faux vol du test ne retient pas les piqués, lancés pendant les mesures.
	_attaques.annuler()
	_attaques.attente = 100000.0
	_pas(3.5)
	_verifier(_combat._poids == 0.0 and absf(_dragon.corps().position.length()) < 0.01,
			"après le saut, il reprend son cercle")


# Dix secondes de duel : écart, angle entre sa tête et le joueur, temps à portée
# d'épée et de sorts, et jamais de saut ni de demi-tour brusque.
func _mesurer(quoi: String, vitesse: Vector3) -> void:
	var images := 300
	var armes: Node = _joueur.get_node("CombatJoueur")
	var mini_d := INF
	var maxi_d := 0.0
	var angle_max := 0.0
	var tour_max := 0.0
	var pas_max := 0.0
	var epee := 0
	var sorts := 0
	var calme := 0  # images où il ne prépare pas un coup (tête ramenée)
	var avant: Transform3D = _dragon.corps().global_transform
	var depart := _joueur.global_position
	for i in images:
		_joueur.global_position += vitesse * PAS
		_pas(PAS)
		var corps: Transform3D = _dragon.corps().global_transform
		var distance := _ecart()
		var vers := _joueur.global_position - corps.origin
		var face := corps.basis.z
		mini_d = minf(mini_d, distance)
		maxi_d = maxf(maxi_d, distance)
		angle_max = maxf(angle_max,
				absf(rad_to_deg(Vector2(face.x, face.z).angle_to(Vector2(vers.x, vers.z)))))
		tour_max = maxf(tour_max, rad_to_deg(avant.basis.z.angle_to(face)) / PAS)
		pas_max = maxf(pas_max, corps.origin.distance_to(avant.origin) / PAS)
		avant = corps
		if _combat._geste == "" and _combat._recul <= 0.0:
			calme += 1
			epee += 1 if armes._a_portee(_combat.cible, 2.4) else 0
		sorts += 1 if distance - _combat.cible.rayon_corps <= 20.0 else 0
	print("  mesure, %s : de %.1f à %.1f m, angle au plus %.0f°, virage %.0f°/s, %.1f m/s ; "
			% [quoi, mini_d, maxi_d, angle_max, tour_max, pas_max]
			+ "à portée d'épée %d %% hors préparation, de sorts %d %%" % [100 * epee / maxi(calme, 1), 100 * sorts / images])
	if vitesse == Vector3.ZERO:
		_verifier(calme > 0 and epee >= calme * 0.9,
				"%s : à portée d'épée hors préparation (%d %% de %d images)" % [quoi, 100 * epee / maxi(calme, 1), calme])
	_verifier(angle_max <= 60.0, "%s : il fait face (%.0f°)" % [quoi, angle_max])
	_verifier(tour_max <= 200.0, "%s : pas de demi-tour net (%.0f°/s)" % [quoi, tour_max])
	_joueur.global_position = depart
	_pas(3.0)


func _attaques_en_vol() -> void:
	var personnage = root.get_node("Joueur").personnage
	for essai in [["au contact, immobile", "morsure", false], ["au contact, pas de côté", "morsure", true],
			["au loin, immobile", "crachat", false], ["au loin, pas de côté", "crachat", true]]:
		var fiche: Dictionary = _combat.reglages["vol"]
		var gardees := [fiche["distance_m"], fiche["distance_min_m"]]
		if essai[1] == "crachat":
			fiche["distance_m"] = 16.0
			fiche["distance_min_m"] = 15.5
		_joueur.global_position = Vector3(10.0, 25.0, -60.0)
		_attaques.attente = 100000.0
		_vol.combat = true
		_pas(2.2)
		var lances: Array = []
		var coups: Array = []
		var noter := func(genre: String) -> void: lances.append(genre)
		var toucher := func(genre: String, degats: int) -> void: coups.append([genre, degats])
		_combat.geste_commence.connect(noter)
		_combat.coup_porte.connect(toucher)
		var reste := 0.0
		var cote := Vector3.ZERO
		var vus := 0
		for i in 300:
			personnage.restaurer_tout()
			if essai[2] and lances.size() > vus:
				vus = lances.size()
				reste = 0.6
				var face: Vector3 = _dragon.corps().global_basis.z
				cote = Vector3(face.z, 0.0, -face.x).normalized() * (1.0 if vus % 2 == 0 else -1.0)
			if reste > 0.0:
				reste -= PAS
				_joueur.global_position += cote * 10.0 * PAS
			_pas(PAS)
		_pas(1.5)
		var quoi: String = essai[0]
		_verifier(lances.size() >= 3 and lances.all(func(g): return g == essai[1]),
				"%s : %d attaques en 10 s (%s)" % [quoi, lances.size(), essai[1]])
		if essai[2]:
			_verifier(coups.is_empty(), "%s : jamais touché (%d)" % [quoi, coups.size()])
		else:
			var part := float(load("res://scripts/auto_attaque.gd").part())
			_verifier(coups.size() >= lances.size() - 1 and not coups.is_empty()
					and coups[0][1] == roundi(personnage.obtenir_pv_max() * part),
					"%s : %d touchés sur %d, %d PV par coup" % [quoi, coups.size(), lances.size(),
					0 if coups.is_empty() else coups[0][1]])
		_combat.geste_commence.disconnect(noter)
		_combat.coup_porte.disconnect(toucher)
		_vol.combat = false
		_pas(3.5)
		_verifier(get_nodes_in_group("boules_dragon").all(func(b): return b.is_queued_for_deletion()),
				"%s : plus de boule après le vol" % quoi)
		fiche["distance_m"] = gardees[0]
		fiche["distance_min_m"] = gardees[1]
	personnage.restaurer_tout()


func _vie_gardee() -> void:
	var pv := _pv()
	_joueur.get_node("CombatJoueur").tuer()
	await process_frame
	_pas(1.0)
	_verifier(_pv() == pv, "sa vie reste entamée après la mort du joueur")
	_joueur.global_position = Vector3(10.0, 1.0, -60.0)
	_vol.combat = true
	_pas(1.0)
	_vol.combat = false
	_verifier(_pv() == pv, "et d'un saut à l'autre")
	_combat._sans_coup = 299.5
	_pas(1.0)
	_verifier(_pv() == _combat.cible.personnage.obtenir_pv_max(), "soigné après 5 min sans coup")


func _mort_et_retour() -> void:
	var joueur_autoload: Node = root.get_node("Joueur")
	var niveau: int = joueur_autoload.personnage.obtenir_niveau()
	var pieces: int = joueur_autoload.inventaire.pieces
	_joueur.global_position = Vector3(100.0, 30.0, -105.0)  # au-dessus du lac
	var tues := [0]
	_combat.dragon_tue.connect(func() -> void: tues[0] += 1)
	_vol.combat = true
	_combat._vols = 2  # au troisième vol, plus de palier
	_pas(3.0)
	_combat.cible.subir_degats(100000)
	_vol.combat = false
	_verifier(tues[0] == 1, "le signal dragon_tue est émis")
	_verifier(not _combat.cible.est_vivant() and _combat.situation == _combat.Situation.CHUTE,
			"mort : il tombe")
	_pas(2.0)
	_verifier(_combat.situation == _combat.Situation.CHUTE, "la chute se voit")
	_pas(2.5)
	var sol: Vector3 = _combat.cible.global_position
	_verifier(_combat.situation == _combat.Situation.CADAVRE, "écrasé au sol")
	_verifier(not _attaques._passe_par_le_lac(sol, sol) and sol.y > -1.0,
			"pas au fond du lac %v" % sol)
	_verifier(not _combat.cible.butin.is_empty(), "butin sur le corps : %s" % [_combat.cible.butin])
	_verifier(joueur_autoload.personnage.obtenir_niveau() == niveau + 3, "3 niveaux donnés")
	_verifier(joueur_autoload.inventaire.pieces > pieces, "argent versé")
	_joueur.global_position = sol + Vector3(3.5, 0, 0)
	var butin: Node = _monde.find_child("ButinJoueur", true, false)
	_verifier(butin.fouiller(_combat.cible) and _combat.cible.butin.is_empty(), "le corps se fouille")
	_attaques.attente = 0.0
	_pas(3.0)
	_verifier(_attaques.genre == "", "mort, il n'attaque plus")
	_combat._temps = 179.9
	_pas(0.5)
	_verifier(not _dragon.visible and _combat.cible == null, "le corps disparaît")
	_combat._temps = 899.9
	_pas(0.5)
	await process_frame
	_verifier(_dragon.visible and _combat.cible.est_vivant()
			and _pv() == _combat.cible.personnage.obtenir_pv_max(), "revenu 15 min après, neuf")
	_verifier(not _attaques.suspendu, "ses attaques reprennent")
	_verifier(get_nodes_in_group("dragons_volants").size() == 1, "un seul dragon à viser")
	_verifier(joueur_autoload.personnage.obtenir_niveau() == niveau + 3, "pas de niveaux en double")


# Au sol, sa vie ne passe pas un tiers ; en vol, rien ne la retient.
func _paliers() -> void:
	_joueur.get_node("StatsVitales").soigner(100000)
	_joueur.global_position = Vector3(10.0, 1.0, -60.0)
	# [au sol avant le vol, en vol] : trois vols, jamais un de moins.
	for attendu: Array in [[750, 600], [450, 300], [150, 0]]:
		_pique_au_sol()
		_combat.cible.subir_degats(100000)
		_verifier(_pv() == attendu[0], "au sol, sa vie s'arrête à %d (%d)" % [attendu[0], _pv()])
		_pas(6.0)
		_vol.combat = true
		_pas(2.0)
		_combat.cible.subir_degats(100000)
		_combat._physics_process(PAS)
		_verifier(_pv() == attendu[1], "en vol, elle s'arrête à %d (%d)" % [attendu[1], _pv()])
		if attendu[1] > 0:
			_pas(5.0)
			_verifier(_ecart() < 7.0 and _combat._palier_note,
					"au palier, il reste au contact (%.1f m) et le journal le sait" % _ecart())
			_vol.combat = false
			_pas(3.0)
	_vol.combat = false
	_verifier(not _combat.cible.est_vivant(), "il meurt au troisième vol")


func _pique_au_sol() -> void:
	_attaques.annuler()
	_pas(3.0)
	_attaques.attente = 100000.0
	_attaques.lancer_pique()
	_pas(5.5)


func _verifier(condition: bool, libelle: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("%s %s" % ["OK   " if condition else "ÉCHEC", libelle])
