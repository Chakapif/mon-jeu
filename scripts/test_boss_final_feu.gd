extends SceneTree
## =============================================================================
## test_boss_final_feu.gd — La plateforme du Phénix (boss final) et son fantôme
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_feu.gd

const SCENE := "res://scenes/boss_final/feu/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/feu/fantome.tscn"
const JOUEUR := "res://scenes/player.tscn"
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Pilote := preload("res://scripts/boss_final/feu/pilote_phenix.gd")
const Butin := preload("res://scripts/butin.gd")
const LIEU := Vector3(0.0, 600.0, 0.0)

var _monde: Node3D
var _joueur: CharacterBody3D
var _p: PlateformeElement
var _echecs := 0
var _punitions: Array = []   # [esprit, erreur, majeure]
var _vaincu := 0
var _autels: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	_monde.add_child(sol)
	_joueur = load(JOUEUR).instantiate()
	_joueur.position = Vector3(0.0, 1.0, 0.0)
	_monde.add_child(_joueur)
	await _images(30)
	await _piege()
	await _examens()
	await _attaques()
	await _lave()
	await _vies()
	await _rythme()
	await _combats()
	await _rend_tout()
	await _fantome()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> float:
	var images := 0
	while not condition.call() and images < secondes * 60.0:
		await physics_frame
		images += 1
	return images / 60.0


## [param calme] : aucune attaque. [param vie] : 0, 1 ou 2.
func _ouvrir(calme := true, vie := 0) -> void:
	_fermer()
	_joueur.get_node("StatsVitales").soigner(100000)
	OutilsJoueur.relever(_joueur)
	_p = load(SCENE).instantiate()
	_p.position = LIEU
	_monde.add_child(_p)
	if calme:
		_p.fiche = _p.fiche.duplicate(true)
		for reglage in _p.fiche["vies"]:
			reglage["attaque_toutes_les_s"] = 100000.0
	_punitions = []
	_vaincu = 0
	_autels = []
	_p.miniboss_vaincu.connect(func() -> void: _vaincu += 1)
	_p.autel_touche.connect(func(e: String) -> void: _autels.append(e))
	_joueur.global_position = _p.arrivee().origin
	_joueur.velocity = Vector3.ZERO
	_p.vie = vie
	_p.demarrer([_joueur], ["air", "eau"])
	if calme:
		_p._attaque_dans = 100000.0
	_p.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		print("    (punition %s/%s en %s, t = %.2f)" % [esprit, erreur, _joueur.global_position - LIEU, _p.lac.temps])
		_punitions.append([esprit, erreur, majeure]))
	await _images(10)


func _fermer() -> void:
	if is_instance_valid(_p):
		_p.arreter()
		_p.free()


func _pv() -> int:
	return _p.cible.personnage.obtenir_pv()


func _boss() -> Node3D:
	return _p.oiseaux[0].corps


# Un carré de lave durcie autour de ce point, comme si le joueur l'avait fait.
func _boucler(ici: Vector2, demi := 4.0) -> void:
	_p.lac.fermer(_joueur, PackedVector2Array([ici + Vector2(-demi, -demi), ici + Vector2(demi, -demi),
		ici + Vector2(demi, demi), ici + Vector2(-demi, demi)]))


func _a_plat(noeud: Node3D) -> Vector2:
	return Vector2(noeud.position.x, noeud.position.z)


func _poser(x: float, z: float) -> void:
	_joueur.global_position = LIEU + Vector3(x, 0.05, z)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_p.lac.remettre(_joueur)


func _piege() -> void:
	print("\n-- La boucle qui le piège --")
	await _ouvrir()
	_verifier(_p.etat == _p.Etat.VOL and _p.oiseaux.size() == 1, "vie 1 : un oiseau, en vol")
	var avant := _pv()
	_p.cible.subir_degats(100)
	_verifier(avant - _pv() == 25, "en vol, les coups portent peu (%d sur 100)" % (avant - _pv()))
	_boucler(_a_plat(_boss()) + Vector2(12.0, 0.0))
	await _images(2)
	_verifier(_p.etat == _p.Etat.VOL, "une boucle à côté ne le prend pas")
	_boucler(_a_plat(_boss()))
	await _images(2)
	_verifier(_p.etat == _p.Etat.PIEGE and _boss().position.y < 1.0, "une boucle autour de lui le cloue au sol")
	avant = _pv()
	_p.cible.subir_degats(100)
	_verifier(avant - _pv() == 100, "au sol, les coups portent en entier")
	# Il entre dans une île qui vient de durcir.
	await _ouvrir()
	_p.oiseaux[0].but = Vector2(0.0, 0.0)
	_boss().position = Vector3(6.0, 4.0, 0.0)
	_p.oiseaux[0].corps.position = Vector3(6.0, 4.0, 0.0)
	_boucler(Vector2.ZERO, 3.0)
	_boss().position = Vector3(1.0, 4.0, 0.0)
	await _images(2)
	_verifier(_p.etat == _p.Etat.PIEGE, "traverser une île toute fraîche le piège aussi")
	# Sous la lave : la lueur seule.
	await _ouvrir(true, 1)
	await _images(5)
	_verifier(_boss().sous_la_lave and not _p.cible.touchable, "vie 2 : sous la lave, on ne peut pas le frapper")
	_boucler(_a_plat(_boss()))
	await _images(2)
	_verifier(_p.etat == _p.Etat.PIEGE and _p.cible.touchable, "la boucle au-dessus de sa lueur le coince")
	# Les mirages.
	await _ouvrir(true, 2)
	_verifier(_p.oiseaux.size() == 3 and _p.oiseaux.filter(
		func(o) -> bool: return o.corps.a_un_reflet).size() == 1, "vie 3 : trois oiseaux, un seul reflet")
	_p.oiseaux[0].corps.position = Vector3(-15.0, 4.0, 0.0)
	_p.oiseaux[1].corps.position = Vector3(10.0, 4.0, 0.0)
	_p.oiseaux[2].corps.position = Vector3(0.0, 4.0, -15.0)
	_boucler(Vector2(10.0, 0.0))
	await _images(2)
	_verifier(_punitions == [["eau", "mirage", false]] and _p.oiseaux.size() == 2 and _p.etat == _p.Etat.VOL,
		"une boucle sur un mirage : il éclate, petite erreur %s" % [_punitions])
	_boucler(Vector2(-15.0, 0.0))
	await _images(2)
	_verifier(_p.etat == _p.Etat.PIEGE and _p.oiseaux.size() == 1, "sur le vrai : piégé, les mirages s'effacent")


func _examens() -> void:
	print("\n-- Les deux examens --")
	await _ouvrir()
	var seuil := ExamenDegats.seuil_pour(_p, 8.0)
	_verifier(absf(_pv() - seuil) <= 1.0, "une vie vaut un examen (%d)" % _pv())
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(10)
	var avant := _pv()
	var t := await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.PIEGE, 10.0)
	_verifier(absf(t - 8.0) < 0.2 and _p.etat == _p.Etat.VOL and _pv() == avant,
		"raté : il s'envole après %.1f s, les coups restent" % t)
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(1000000)
	await _images(2)
	_verifier(_p.etat == _p.Etat.OEUF and _p.oeufs.size() == 1, "à zéro : un œuf")
	t = await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.OEUF, 10.0)
	_verifier(absf(t - 8.0) < 0.2 and _p.vie == 0 and absf(float(_pv()) / seuil - 0.34) < 0.02,
		"pas brisé en 8 s : il renaît avec un tiers de sa vie")
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(1000000)
	await _images(2)
	var oeuf = _p.oeufs[0]
	oeuf.cible.subir_degats(500)
	oeuf.cible.subir_degats(1)
	_verifier(_p.etat == _p.Etat.OEUF, "deux coups ne suffisent pas, même très forts")
	oeuf.cible.subir_degats(1)
	await _images(2)
	_verifier(_p.vie == 1 and _p.etat == _p.Etat.VOL and _pv() == _p.cible.personnage.obtenir_pv_max(),
		"au troisième il se brise : vie suivante, barre pleine (vie %d, état %d, %d sur %d)" % [
			_p.vie + 1, _p.etat, _pv(), _p.cible.personnage.obtenir_pv_max()])
	_verifier(_p.lac.dalles.size() == 2, "il reste moins de dalles")
	# Vie 2 : l'œuf dérive, une boucle l'arrête.
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(1000000)
	await _images(2)
	oeuf = _p.oeufs[0]
	var ici: Vector2 = oeuf.a_plat()
	await _images(60)
	_verifier(oeuf.a_plat().distance_to(ici) > 2.0, "l'œuf dérive (%.1f m en 1 s)" % oeuf.a_plat().distance_to(ici))
	_boucler(oeuf.a_plat())
	ici = oeuf.a_plat()
	await _images(60)
	_verifier(oeuf.a_plat().distance_to(ici) < 0.1, "une boucle autour l'arrête")


# Lance une attaque et rend les punitions reçues.
func _subir(sorte: String, pendant: float, agir := Callable()) -> Array:
	_p.punitions.tout_lever()
	_punitions.clear()
	_joueur.get_node("StatsVitales").soigner(100000)
	_poser(0.0, 21.0)
	_p.attaques.lancer(sorte, _joueur, _boss() if sorte in ["traversee", "aile"] else null)
	if agir.is_valid():
		await agir.call()
	await _images(int(pendant * 60.0))
	return _punitions.duplicate()


func _attaques() -> void:
	print("\n-- Les attaques --")
	await _ouvrir()
	var recues := await _subir("traversee", 4.0)
	_verifier(recues.size() > 0 and recues[0] == ["eau", "traversee", false], "traversée, sans bouger : touché %s" % [recues])
	_verifier(_p.attaques.murs.size() == 1, "elle laisse un mur de feu")
	await _images(60 * 5)
	_verifier(_p.attaques.murs.is_empty(), "qui s'éteint après 5 s")
	var cote := func() -> void:
		await _images(120)  # 2 s : la bande est fixée
		var a = _p.attaques.en_cours[0]
		var loin: Vector2 = a.centre + a.direction.orthogonal() * 4.0
		_poser(loin.x, loin.y)
	_verifier((await _subir("traversee", 2.0, cote)).is_empty(), "un écart de 4 m l'évite")
	await _images(60 * 5)
	recues = await _subir("aile", 3.0)
	_verifier(recues == [["air", "aile", false]], "coup d'aile sans bouclier : petite erreur du vent %s" % [recues])
	await _ouvrir()
	_p.attaques.lancer("aile", _joueur, _boss())
	await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 4.0)
	await _images(20)
	_verifier(_joueur.global_position.y - LIEU.y > 2.0, "projeté en l'air (%.1f m)" % (_joueur.global_position.y - LIEU.y))
	await _images(60 * 3)
	_verifier(_punitions.size() == 1, "et il retombe sur une pierre, sans autre punition")
	var parer := func() -> void:
		await _images(110)
		_joueur.get_node("CombatJoueur")._recharges.clear()
		_joueur.get_node("CombatJoueur").lancer("blocage")
	recues = await _subir("aile", 1.5, parer)
	_verifier(recues.is_empty(), "le bouclier l'arrête %s" % [recues])
	recues = await _subir("plumes", 3.0)
	_verifier(recues == [["feu", "plumes", true]], "plumes, sans bouger : en feu, grosse erreur %s" % [recues])
	var pv: int = _joueur.get_node("StatsVitales").pv_courants
	await _images(60 * 5)
	var stats := _joueur.get_node("StatsVitales")
	print("  MESURE : %d %% de vie brûlés après 3 s, %d %% après 8 s" % [
		100 - 100 * pv / stats.pv_max, 100 - 100 * stats.pv_courants / stats.pv_max])
	_verifier(absf(1.0 - float(stats.pv_courants) / stats.pv_max - 0.25) < 0.03, "25 % brûlés en 5 s")
	recues = await _subir("geyser", 3.0)
	_verifier(recues == [["eau", "geyser", false]], "geyser, sans bouger : petite erreur de l'eau %s" % [recues])
	recues = await _subir("vague", 8.0)
	print("  MESURE : la vague sur un joueur immobile : %s" % [recues])
	_verifier(recues.is_empty() or recues[0] == ["feu", "vague", true], "la vague brûle, sauf dans son passage")
	# Son passage laisse toujours passer.
	var passe := func() -> void:
		var a = _p.attaques.en_cours[0]
		var place: Vector2 = a.direction.orthogonal() * a.passage
		for i in 60 * 7:
			_joueur.global_position = LIEU + Vector3(place.x, 0.05, place.y)
			await physics_frame
	_p.lac.changer_dalles([[0, 0, 30]])
	_verifier((await _subir("vague", 0.1, passe)).is_empty(), "dans le passage, rien")


func _lave() -> void:
	print("\n-- Tomber dans la lave --")
	await _ouvrir()
	_poser(3.0, 0.0)
	var t := await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["feu", "lave", true]], "rester sur une pierre qui fond : grosse erreur (%.1f s)" % t)
	var haut := 0.0
	for i in 60:
		await physics_frame
		haut = maxf(haut, _joueur.global_position.y - LIEU.y)
	_verifier(haut > 4.0, "recraché très haut (%.1f m)" % haut)
	await _jusqu_a(func() -> bool: return _joueur.is_on_floor(), 6.0)
	await _images(5)
	_verifier(_p.lac.pierre_sous(_p.lac.a_plat(_joueur)) != null, "il retombe sur une pierre neuve")
	_verifier(_joueur.global_position.y - LIEU.y > -0.5, "et y tient debout")


func _vies() -> void:
	print("\n-- Les trois vies --")
	await _ouvrir()
	for vie in 3:
		_verifier(_p.vie == vie and _p.etat == _p.Etat.VOL, "vie %d (état %d)" % [vie + 1, _p.etat])
		_p.oiseaux[0].corps.position = Vector3(-15.0, 4.0, 0.0)
		for n in range(1, _p.oiseaux.size()):
			_p.oiseaux[n].corps.position = Vector3(12.0, 4.0, 10.0 * n - 15.0)
		_boucler(Vector2(-15.0, 0.0))
		_p.cible.subir_degats(1000000)
		await _images(2)
		if vie == 2:
			_verifier(_p.oeufs.size() == 3 and _p.oeufs.filter(func(o) -> bool: return o.vrai).size() == 1,
				"trois œufs, un seul vrai")
			for oeuf in _p.oeufs.duplicate():
				if not oeuf.vrai:
					oeuf.cible.subir_degats(1)
					break
			await _images(2)
			_verifier(_p.oeufs.size() == 2 and _p.etat == _p.Etat.OEUF, "un faux éclate au premier coup")
		for oeuf in _p.oeufs.duplicate():
			if oeuf.vrai:
				for n in 3:
					oeuf.cible.subir_degats(10)
		await _images(3)
	_verifier(_vaincu == 1 and _p.etat == _p.Etat.VAINCU and is_instance_valid(_p.autel),
		"trois vies : vaincu, l'autel se découvre")
	_poser(10.0, 0.0)
	await _images(60 * 4)
	_verifier(_punitions.is_empty() and _autels.is_empty(), "la lave a refroidi : on y tient debout")
	_joueur.global_position = _p.autel.global_position + Vector3(1.5, 0.1, 0.0)
	_verifier(_p.autel.toucher(_joueur), "l'autel répond")
	await _images(10)
	_verifier(_autels == ["feu"], "touché : le feu est acquis")


func _rythme() -> void:
	print("\n-- Le rythme --")
	for vie in 3:
		await _ouvrir(false, vie)
		var sortes := {}
		var jaunes: Array = []
		var connues := []
		for i in 60 * 40:
			await physics_frame
			_joueur.get_node("StatsVitales").soigner(100000)
			for a in _p.attaques.en_cours:
				if not a in connues:
					connues.append(a)
					sortes[a.sorte] = sortes.get(a.sorte, 0) + 1
					if a.sorte == "aile":
						jaunes.append(i / 60.0)
		var ecart := INF
		for n in range(1, jaunes.size()):
			ecart = minf(ecart, jaunes[n] - jaunes[n - 1])
		print("  MESURE vie %d, 40 s passif : attaques %s, %d punitions" % [vie + 1, sortes, _punitions.size()])
		_verifier(connues.size() >= 4 and ecart >= 5.0, "vie %d : elle attaque, jamais deux jaunes à moins de 5 s" % (vie + 1))


# Un joueur appliqué, à l'arc, joue avec les touches du début à l'autel.
func _combats() -> void:
	print("\n-- Des combats entiers, au pilote --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.gagner_niveaux(60 - personnage.obtenir_niveau())  # le portail n'ouvre qu'au niveau 60
	var arc := Butin.cle("arc", ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), personnage.obtenir_niveau())
	personnage.equipement.equiper_objet("arme", arc)
	var force := personnage.bonus_de_degats()
	var durees := []
	for graine in [11, 12, 13]:
		seed(graine)
		personnage.restaurer_tout()
		_joueur.get_node("CombatJoueur")._recharges.clear()
		await _ouvrir(false)
		_p.hasard.seed = graine
		var pieges := [0]
		_p.phenix_piege.connect(func() -> void: pieges[0] += 1)
		# La mort relève le héros et peut lui prendre ses affaires : une victoire ne compte que sans elle.
		var au_plus_bas := [1.0]
		var suivre := func(pv: int, pv_max: int) -> void: au_plus_bas[0] = minf(au_plus_bas[0], float(pv) / pv_max)
		personnage.pv_change.connect(suivre)
		var pilote := Pilote.new(_joueur, _p)
		var duree := await _jusqu_a(func() -> bool:
			pilote.jouer(1.0 / 60.0)
			return not _autels.is_empty() or not _joueur.get_node("CombatJoueur").est_vivant(), 300.0)
		Pilote.tout_relacher()
		personnage.pv_change.disconnect(suivre)
		durees.append(duree)
		_verifier(au_plus_bas[0] > 0.0 and personnage.equipement.obtenir("arme") == arc
			and personnage.bonus_de_degats() == force,
			"combat %d : jamais mort, même arme, mêmes dégâts (vie au plus bas : %d %%)" % [graine, 100 * au_plus_bas[0]])
		_verifier(_autels == ["feu"], "combat %d : gagné en %.0f s, piégé %d fois, vie %d %%, erreurs %s" % [graine, duree,
			pieges[0], 100 * personnage.obtenir_pv() / personnage.obtenir_pv_max(),
			_punitions.map(func(e: Array) -> String: return e[1])])
	print("  MESURE : %.0f s en moyenne" % (durees.reduce(func(a: float, b: float) -> float: return a + b) / durees.size()))
	_verifier(durees.max() <= 180.0, "toujours moins de 3 minutes, le temps d'un passage")
	personnage.equipement.equiper_objet("arme", "epee")


func _rend_tout() -> void:
	print("\n-- Tout est rendu --")
	_fermer()
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _images(60)
	var rig := _joueur.get_node("CameraPivot")
	var lire := func() -> Array: return [rig.zoom_max, rig.get_node("PitchPivot").rotation.x,
		rig.get_node("PitchPivot/SpringArm3D").spring_length, _joueur.get_collision_exceptions().size()]
	var avant: Array = lire.call()
	await _ouvrir(false)
	await _images(60 * 3)
	_p.renvoyer()
	_verifier(lire.call() == avant, "renvoyer() rend la caméra et le sol")
	_p.free()
	await _ouvrir(false)
	await _images(60)
	_p.free()
	await _images(2)
	_verifier(lire.call() == avant, "la plateforme supprimée d'un coup aussi")


func _fantome() -> void:
	print("\n-- Le fantôme --")
	_joueur.get_node("StatsVitales").soigner(100000)
	_joueur.global_position = Vector3(0.0, 0.1, 0.0)
	await _images(60)
	var fantome: Fantome = load(FANTOME).instantiate()
	fantome.position = Vector3(0.0, 0.0, 20.0)
	_monde.add_child(fantome)
	var punitions := Punitions.pour(fantome)
	punitions.acquis = ["air", "eau", "feu"]
	var recues: Array = []
	punitions.commencee.connect(func(_j, esprit, erreur, majeure) -> void: recues.append([esprit, erreur, majeure]))
	fantome.attaquer(_joueur)
	var t := await _jusqu_a(func() -> bool: return not recues.is_empty(), 5.0)
	_verifier(recues == [["eau", "fantome_phenix", false]] and absf(t - 2.5) < 0.1,
		"le coup d'aile arrive 2,5 s après le cri (%.2f s) %s" % [t, recues])
	await _images(15)
	_verifier(_joueur.global_position.y > 1.0, "il projette en l'air")
	await _jusqu_a(func() -> bool: return not fantome.en_attaque(), 3.0)
	_verifier(not fantome.visible, "puis il disparaît")
	await _images(90)
	punitions.tout_lever()
	recues.clear()
	fantome.attaquer(_joueur)
	await _images(110)
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_joueur.get_node("CombatJoueur").lancer("blocage")
	await _images(90)
	_verifier(recues.is_empty(), "le bouclier l'arrête")
	fantome.free()
