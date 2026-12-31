extends SceneTree
## =============================================================================
## test_boss_final_feu.gd — La plateforme du Phénix (boss final) et son fantôme
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_feu.gd
## Une partie seulement, après « -- » : --partie=gestes (ou piege, combats...).

const SCENE := "res://scenes/boss_final/feu/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/feu/fantome.tscn"
const JOUEUR := "res://scenes/player.tscn"
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Pilote := preload("res://scripts/boss_final/feu/pilote_phenix.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Bonus := preload("res://scripts/boss_final/ossature/bonus_elements.gd")
const LIEU := Vector3(0.0, 600.0, 0.0)
const GRAINES := [11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30]

var _monde: Node3D
var _joueur: CharacterBody3D
var _p: PlateformeElement
var _echecs := 0
var _base := 1   # la graine de l'essai en cours, et ses images depuis
var _image := 0
var _punitions: Array = []   # [esprit, erreur, majeure]
var _vaincu := 0
var _autels: Array = []
var _journal: Array = []     # ce que le combat écrit au journal de partie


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
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "boss feu" in ligne:
			_journal.append(ligne))
	await _images(30)
	var seule := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--partie="):
			seule = argument.get_slice("=", 1)
	for partie: Callable in _parties():
		if seule == "" or partie.get_method() == "_" + seule:
			await partie.call()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _parties() -> Array:
	return [_piege, _examens, _attaques, _ligne_au_bord, _lignes_au_pilote, _encercler_au_pilote, _signe_de_la_vague, _gestes, _parade, _il_recommence, _murs, _oiseaux, _a_terre, _oeuf_defendu,
		_lave, _vies, _rythme, _combats, _rend_tout, _fantome]


# Le tirage commun repart d'une graine à chaque image : un effet chargé un peu plus tôt ou plus
# tard ne change plus l'essai, qui se rejoue à l'identique.
func _image_suivante() -> void:
	_image += 1
	seed(_base * 100000 + _image)
	await physics_frame


func _images(n: int) -> void:
	for i in n:
		await _image_suivante()


func _jusqu_a(condition: Callable, secondes: float) -> float:
	var images := 0
	while not condition.call() and images < secondes * 60.0:
		await _image_suivante()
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
	_p.hasard.seed = _base  # avant qu'il choisisse sa première place
	if calme:
		_p.fiche = _p.fiche.duplicate(true)
		_p.fiche["phenix"]["repit_s"] = 100000.0
		_p.fiche["piege"]["premiere_aile_s"] = 100000.0
	_punitions = []
	_journal = []
	_vaincu = 0
	_autels = []
	_p.miniboss_vaincu.connect(func() -> void: _vaincu += 1)
	_p.autel_touche.connect(func(e: String) -> void: _autels.append(e))
	_joueur.global_position = _p.arrivee().origin
	_joueur.velocity = Vector3.ZERO
	_p.vie = vie
	_p.demarrer([_joueur], ["air", "eau"])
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


# Comme si son coup d'aile venait d'être paré : il vole bas, le temps du test.
func _sonner() -> void:
	_p._pare = true
	_p._bas = 100000.0


func _note(texte: String) -> bool:
	return _journal.any(func(ligne: String) -> bool: return texte in ligne)


# Un héros qui ne rate rien : aucune erreur ne lui coûte.
func _proteger() -> void:
	_p.punitions._etats[_joueur] = {"reste": 0.0, "protection": 100000.0}


# Un carré de lave durcie autour de ce point, comme si le joueur l'avait fait.
func _boucler(ici: Vector2, demi := 4.0) -> void:
	_p.lac.fermer(_joueur, PackedVector2Array([ici + Vector2(-demi, -demi), ici + Vector2(demi, -demi),
		ici + Vector2(demi, demi), ici + Vector2(-demi, demi)]))


func _a_plat(noeud: Node3D) -> Vector2:
	return Vector2(noeud.position.x, noeud.position.z)


# Où est l'oiseau, vu du joueur.
func _vu_du_joueur() -> Vector2:
	var ici: Vector3 = _p.to_local(_joueur.global_position)
	return _a_plat(_boss()) - Vector2(ici.x, ici.z)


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
	_verifier(avant - _pv() == 10, "en vol, les coups portent peu (%d sur 100)" % (avant - _pv()))
	_verifier(_boss().position.y > 6.0, "il vole haut (%.1f m)" % _boss().position.y)
	var phrases := []
	_p.a_dire.connect(func(phrase: String) -> void: phrases.append(phrase))
	_boucler(_a_plat(_boss()))
	await _images(2)
	_verifier(_p.etat == _p.Etat.VOL and _note("il vole trop haut"), "tant qu'il n'est pas paré, une boucle sous lui ne prend rien")
	_verifier(phrases.size() == 1 and "pare" in phrases[0], "et l'écran dit quoi faire (%s)" % [phrases])
	_sonner()
	_p.lac.iles.clear()
	_boucler(_a_plat(_boss()) + Vector2(12.0, 0.0))
	await _images(2)
	_verifier(_p.etat == _p.Etat.VOL, "une boucle à côté ne le prend pas")
	_boucler(_a_plat(_boss()))
	await _images(2)
	_verifier(_p.etat == _p.Etat.PIEGE and _boss().position.y < 1.0, "paré, une boucle autour de lui le cloue au sol")
	avant = _pv()
	_p.cible.subir_degats(100)
	_verifier(avant - _pv() == 100, "au sol, les coups portent en entier")
	# Il entre dans une île qui vient de durcir.
	await _ouvrir()
	_sonner()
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
	_sonner()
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
	_sonner()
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
	_sonner()
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(10)
	var avant := _pv()
	var t := await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.PIEGE, 10.0)
	_verifier(absf(t - 8.0) < 0.2 and _p.etat == _p.Etat.VOL and _pv() == avant,
		"raté : il s'envole après %.1f s, les coups restent" % t)
	_sonner()
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(1000000)
	await _images(2)
	_verifier(_p.etat == _p.Etat.OEUF and _p.oeufs.size() == 1, "à zéro : un œuf")
	t = await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.OEUF, 10.0)
	_verifier(absf(t - 8.0) < 0.2 and _p.vie == 0 and absf(float(_pv()) / seuil - 0.34) < 0.02,
		"pas brisé en 8 s : il renaît avec un tiers de sa vie")
	_sonner()
	_boucler(_a_plat(_boss()))
	_p.cible.subir_degats(1000000)
	await _images(2)
	var oeuf = _p.oeufs[0]
	oeuf.cible.subir_degats(500)
	for i in 3:
		oeuf.cible.subir_degats(1)
	_verifier(_p.etat == _p.Etat.OEUF, "quatre coups ne suffisent pas, même très forts")
	oeuf.cible.subir_degats(1)
	await _images(2)
	_verifier(_p.vie == 1 and _p.etat == _p.Etat.VOL and _pv() == _p.cible.personnage.obtenir_pv_max(),
		"au cinquième il se brise : vie suivante, barre pleine (vie %d, état %d, %d sur %d)" % [
			_p.vie + 1, _p.etat, _pv(), _p.cible.personnage.obtenir_pv_max()])
	_verifier(_p.lac.dalles.size() == 2, "il reste moins de dalles")
	# Vie 2 : l'œuf dérive, une boucle l'arrête.
	_sonner()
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
	_p.attaques.tout_effacer()  # ce qui restait de la précédente
	_p.punitions.tout_lever()
	_p._brulures.clear()
	OutilsJoueur.relever(_joueur)
	_punitions.clear()
	_joueur.get_node("StatsVitales").soigner(100000)
	_poser(0.0, 21.0)
	_p.attaques.lancer(sorte, _joueur, null if sorte in ["plumes", "vague"] else _boss())
	if agir.is_valid():
		await agir.call()
	await _images(int(pendant * 60.0))
	return _punitions.duplicate()


func _attaques() -> void:
	print("\n-- Les attaques --")
	await _ouvrir()
	var recues := await _subir("traversee", 6.0)
	_verifier(recues.size() > 0 and recues[0] == ["eau", "traversee", false], "traversée, sans bouger : touché %s" % [recues])
	_verifier(_p.attaques.murs.size() == 1, "elle laisse un mur de feu")
	var brule := float(_p.reglage()["mur_s"])
	await _images(roundi(60.0 * brule))
	_verifier(_p.attaques.murs.is_empty(), "qui s'éteint après %d s" % brule)
	var cote := func() -> void:
		var a = _p.attaques.en_cours[0]
		await _images(roundi((a.annonce - a.verrou + 0.2) * 60.0))  # la bande est fixée
		var loin: Vector2 = a.centre + a.direction.orthogonal() * (float(_p.fiche["attaques"]["traversee"]["largeur_m"]) / 2.0 + 1.0)
		_poser(loin.x, loin.y)
	_verifier((await _subir("traversee", 2.0, cote)).is_empty(), "sorti de la bande, rien")
	await _images(60 * 5)
	recues = await _subir("aile", 3.0)
	_verifier(recues == [["air", "aile", false]], "coup d'aile sans bouclier : petite erreur du vent %s" % [recues])
	await _ouvrir()
	_p.attaques.lancer("aile", _joueur, _boss())
	var aile = _p.attaques.en_cours[0]
	var avant: Vector2 = _vu_du_joueur()
	await _images(roundi((aile.restant - aile.verrou) * 60.0) - 2)
	var apres: Vector2 = _vu_du_joueur()
	_verifier(absf(avant.angle_to(apres)) > 0.6 and apres.length() < 17.0,
		"avant de frapper, il tourne autour du joueur (%.0f degrés, à %.0f m)" % [
			rad_to_deg(absf(avant.angle_to(apres))), apres.length()])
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
	recues = await _subir("vague", 8.0)
	print("  MESURE : la vague sur un joueur immobile : %s" % [recues])
	_verifier(recues.is_empty() or recues[0] == ["feu", "vague", true], "la vague brûle, sauf dans son passage")
	# Son passage laisse toujours passer.
	var passe := func() -> void:
		var a = _p.attaques.en_cours[0]
		var place: Vector2 = a.direction.orthogonal() * a.passage
		for i in 60 * 7:
			_joueur.global_position = LIEU + Vector3(place.x, 0.05, place.y)
			await _image_suivante()
	_p.lac.changer_dalles([[0, 0, 30]])
	_verifier((await _subir("vague", 0.1, passe)).is_empty(), "dans le passage, rien")


# Un héros court, à pied et à sa vitesse, pour emmener la ligne de feu au bord avant qu'elle
# parte. Il revient dès qu'elle se fige. Trois lignes de suite, depuis le milieu puis là où il est.
func _ligne_au_bord() -> void:
	print("\n-- La ligne de feu, emmenée au bord --")
	const AU_BORD_M := 18.0  # sur 30 : il reste au moins les quatre cinquièmes du lac d'un seul tenant
	for essai in 4:
		_base = 40 + essai
		await _ouvrir()
		_poser(0.0, 0.0)
		for n in 3:
			_punitions.clear()
			_p.attaques.lancer("traversee", _joueur, _boss())
			var a = _p.attaques.en_cours[0]
			var cote: Vector2 = a.direction.orthogonal()
			if _p.lac.a_plat(_joueur).dot(cote) < 0.0:
				cote = -cote
			while a in _p.attaques.en_cours:
				var ici: Vector2 = _p.lac.a_plat(_joueur)
				var fixee: bool = a.restant <= a.verrou
				var va: bool = fixee and absf(ici.dot(cote) - a.centre.dot(cote)) < 7.5 or not fixee and ici.dot(cote) < 22.0
				var vers := -cote if fixee else cote
				_joueur.cap = atan2(vers.x, vers.y)
				if va:
					Input.action_press("avancer")
				else:
					Input.action_release("avancer")
				await _image_suivante()
			Input.action_release("avancer")
			var loin: float = absf(a.centre.dot(a.direction.orthogonal()))
			_verifier(loin >= AU_BORD_M and not _punitions.any(func(e: Array) -> bool: return e[1] == "traversee"),
				"essai %d, ligne %d : à %.0f m du milieu, et elle ne l'a pas touché" % [essai + 1, n + 1, loin])
			await _images(5)
	_verifier(_note("ligne de feu à"), "le journal dit où elle est tombée")


# Deux joueurs : l'un réagit en 0,35 s et court droit, l'autre une demi-seconde plus tard,
# en zigzag. [nom, réaction, zigzag]
const PROFILS := [["normal", 0.35, 0.0], ["moyen", 0.85, 0.6]]


# Le pilote, à sa vitesse, emmène la ligne de feu au bord, puis en sort d'un dash. Il part
# près du milieu, là où il tourne en tirant.
func _lignes_au_pilote() -> void:
	print("\n-- Les lignes de feu, au pilote --")
	for profil: Array in PROFILS:
		var au_bord := 0
		var touche := 0
		var distances := []
		for n in 5:
			_base = 60 + n
			await _ouvrir()
			var depart := Vector2.from_angle(TAU * n / 5.0 + 0.4) * 6.0
			_poser(depart.x, depart.y)
			var pilote := Pilote.new(_joueur, _p)
			pilote.reaction = profil[1]
			pilote.zigzag = profil[2]
			_punitions.clear()
			_p.attaques.lancer("traversee", _joueur, _boss())
			var a = _p.attaques.en_cours[0]
			while a in _p.attaques.en_cours:
				pilote.jouer(1.0 / 60.0)
				await _image_suivante()
			Pilote.tout_relacher()
			var du_bord: float = _p.rayon() - absf(a.centre.dot(a.direction.orthogonal()))
			distances.append(snappedf(du_bord, 0.1))
			au_bord += int(du_bord <= float(_p.fiche["attaques"]["traversee"]["au_bord_m"]))
			touche += int(_punitions.any(func(e: Array) -> bool: return e[1] == "traversee"))
		print("  MESURE %s : %d lignes sur 5 au bord, touché %d fois, à %s m du bord" % [profil[0], au_bord, touche, distances])
		if profil[0] == "normal":
			_verifier(au_bord >= 4 and touche == 0, "un joueur à sa vitesse en amène au moins quatre sur cinq au bord, sans être touché (%d, %d)" % [au_bord, touche])
	_verifier(_note("du bord"), "le journal dit à combien du bord elle est tombée")


# Paré, il vole bas : le pilote le rattrape et l'encercle avant qu'il reparte.
func _encercler_au_pilote() -> void:
	print("\n-- L'encercler, au pilote --")
	for profil: Array in PROFILS:
		var pris := 0
		var temps := []
		for n in 5:
			_base = 70 + n
			await _ouvrir()
			var lui: Vector2 = _p.lac.a_plat(_boss())
			var depart := lui + Vector2.from_angle(TAU * n / 5.0) * 8.0
			depart = depart.limit_length(_p.rayon() - 3.0)
			_poser(depart.x, depart.y)
			var pilote := Pilote.new(_joueur, _p)
			pilote.reaction = profil[1]
			pilote.zigzag = profil[2]
			var ecrites := []
			_p.a_dire.connect(func(phrase: String) -> void: ecrites.append(phrase))
			_p._sur_parade(_joueur, lui)
			_p._suite.clear()
			_p._attaque_dans = 0.0
			var debut: float = _p.lac.temps
			var bas := [false]
			var suivi := []
			await _jusqu_a(func() -> bool:
				pilote.jouer(1.0 / 60.0)
				if Engine.get_physics_frames() % 15 == 0:
					var o: Node3D = _p.oiseaux[0].corps
					suivi.append("%.1f:%s d%.1f c%.1f %s v%.1f" % [_p.lac.temps - debut, o.Pose.keys()[o.pose],
						_p.lac.a_plat(_joueur).distance_to(_p.lac.a_plat(_boss())), _p.lac.a_plat(_joueur).length(),
						("T" if pilote._tour else "-") + ("S" if _p.lac.est_solide(_p.lac.a_plat(_joueur)) else ""), pilote._allure.length()])
				bas[0] = bas[0] or _p._bas > 0.0
				return _p.etat == _p.Etat.PIEGE or bas[0] and _p._bas <= 0.0, 12.0)
			Pilote.tout_relacher()
			if _p.etat == _p.Etat.PIEGE:
				pris += 1
				temps.append(snappedf(_p.lac.temps - debut, 0.1))
			else:
				print("    raté %d : %d tours, %.1f s, à %.1f m de lui, %s" % [n, pilote.tours, _p.lac.temps - debut,
					_p.lac.a_plat(_joueur).distance_to(_p.lac.a_plat(_boss())),
					_journal.filter(func(l: String) -> bool: return "boucle" in l or "encercl" in l or "mur" in l)])
				print("      ", " | ".join(suivi))
			if n == 0 and profil[0] == "normal":
				_verifier(ecrites.any(func(e: String) -> bool: return "Encercle" in e), "l'écran dit de l'encercler (%s)" % [ecrites])
		print("  MESURE %s : encerclé %d fois sur 5, en %s s" % [profil[0], pris, temps])
		if profil[0] == "normal":
			_verifier(pris >= 4, "un joueur à sa vitesse le rattrape et l'encercle au moins quatre fois sur cinq (%d)" % pris)


# Des ronds de braise partent de l'oiseau, et sont passés sous le joueur avant la vague.
func _signe_de_la_vague() -> void:
	print("\n-- Le signe de la vague basse --")
	await _ouvrir()
	_p.attaques.lancer("vague_rase", _joueur, _boss())
	var a = _p.attaques.en_cours[0]
	await _jusqu_a(func() -> bool: return a.active, 4.0)
	var loin: float = _p.lac.a_plat(_joueur).distance_to(a.centre)
	_verifier(a.habit.get_shader_parameter("jusqu_a_m") > loin, "avant la vague, les ronds ont passé le joueur (%.0f m, lui à %.0f m)" % [
		a.habit.get_shader_parameter("jusqu_a_m"), loin])
	await _images(10)
	_verifier(absf(a.habit.get_shader_parameter("front_m") - a.avance) < 0.5, "puis la braise court avec elle")


# Attend que cette attaque (la première en cours) en soit là, puis rend la main.
func _attendre_l_attaque(condition: Callable) -> void:
	await _jusqu_a(func() -> bool: return not _p.attaques.en_cours.is_empty() and condition.call(_p.attaques.en_cours[0]), 8.0)


# Saute juste avant que ça passe sous ses pieds, avec la vraie touche.
func _sauter_a_temps() -> void:
	await _attendre_l_attaque(func(a) -> bool: return _p.attaques.arrive_dans(a, _joueur) < 0.25)
	Input.action_press("sauter")
	await _images(3)
	Input.action_release("sauter")


# Dashe vers [param cap], dès que le rouge s'est fixé.
func _dasher_a_temps(cap: Callable) -> void:
	await _attendre_l_attaque(func(a) -> bool: return a.restant < 0.4)
	_joueur.cap = cap.call(_p.attaques.en_cours[0])
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_verifier(_joueur.get_node("CombatJoueur").lancer("dash"), "    (le dash part)")


# Une attaque nouvelle à la fois : le bon geste l'évite, sans geste elle touche.
func _gestes() -> void:
	print("\n-- Un geste pour chaque attaque --")
	await _ouvrir()
	_p.lac.changer_dalles([[0, 0, 30]])
	# Au ras du sol : sauter.
	var recues := await _subir("vague_rase", 4.0)
	_verifier(recues == [["feu", "vague_rase", true]], "vague rase, sans sauter : en feu %s" % [recues])
	_journal.clear()
	recues = await _subir("vague_rase", 2.0, _sauter_a_temps)
	_verifier(recues.is_empty() and _note("vague rase sautée"), "un saut l'évite, et le journal le note %s" % [recues])
	var au_dash := func() -> void:
		await _attendre_l_attaque(func(a) -> bool: return _p.attaques.arrive_dans(a, _joueur) < 0.1)
		_joueur.get_node("CombatJoueur")._recharges.clear()
		_joueur.get_node("CombatJoueur").lancer("dash")
	recues = await _subir("vague_rase", 2.0, au_dash)
	_verifier(recues.size() == 1, "un dash ne passe pas à travers le ras du sol %s" % [recues])
	# Il jaillit : dasher, puis sauter la vague de sa chute.
	recues = await _subir("jaillit", 2.6)
	_verifier(recues == [["eau", "geyser", false]], "il jaillit, sans bouger : petite erreur de l'eau %s" % [recues])
	_journal.clear()
	recues = await _subir("jaillit", 2.0, func() -> void:
		await _dasher_a_temps(func(_a) -> float: return 0.5)
		await _attendre_l_attaque(func(a) -> bool: return a.sorte == "vague_rase")
		await _sauter_a_temps())
	_verifier(recues.is_empty() and _note("jaillissement esquivé") and _note("vague rase sautée"),
		"un dash puis un saut : rien %s" % [recues])
	recues = await _subir("jaillit", 3.0, func() -> void: await _dasher_a_temps(func(_a) -> float: return 0.5))
	_verifier(recues == [["feu", "vague_rase", true]], "un dash sans saut : la vague de sa chute brûle %s" % [recues])
	# La traversée, au dash cette fois.
	recues = await _subir("traversee", 1.5, func() -> void:
		await _dasher_a_temps(func(a) -> float: return atan2(a.direction.orthogonal().x, a.direction.orthogonal().y)))
	_verifier(recues.is_empty(), "un dash hors de la bande évite la traversée %s" % [recues])
	_verifier(_p.attaques.murs.size() == 1, "elle a laissé son mur de feu")


# Pas enfermé, il ne reprend pas au même point : il refait d'abord le début de son ouverture.
func _il_recommence() -> void:
	print("\n-- Pas enfermé : il refait le début de son ouverture --")
	var reprend := int(ReglagesBossFinal.lire("feu")["phenix"]["reprend"])
	for vie in 2:
		await _ouvrir(false, vie)
		_p.lac.changer_dalles([[0, 0, 30]])
		_proteger()
		var vues := []
		_p.attaques.commencee.connect(func(quoi: String) -> void: vues.append(quoi))
		await _jusqu_a(func() -> bool: return vues.count("aile") == 2, 90.0)
		var ouverture: Array = _p.fiche["vies"][vie]["ouverture"]
		var suite: Array = _p.fiche["vies"][vie]["enchainement"]
		_verifier(vues == ouverture + suite + ouverture.slice(0, reprend) + suite,
			"vie %d, coup d'aile non paré : %s" % [vie + 1, vues])


# Paré, il vole bas : c'est là, et seulement là, qu'une boucle le prend.
func _parade() -> void:
	print("\n-- Trois attaques de suite, puis la parade --")
	for vie in 2:
		await _ouvrir(false, vie)
		_p.lac.changer_dalles([[0, 0, 30]])
		_proteger()
		var vues := []
		_p.attaques.commencee.connect(func(quoi: String) -> void: vues.append(quoi))
		await _jusqu_a(func() -> bool: return vues.has("aile"), 60.0)
		_verifier(vues.slice(-3) == Array(_p.fiche["vies"][vie]["enchainement"]), "vie %d : %s" % [vie + 1, vues])
		_verifier(_p._bas <= 0.0 and _boss().position.y > 1.0, "avant la parade, il ne vole pas bas")
		await _jusqu_a(func() -> bool: return _p.attaques.en_cours[0].restant < 0.5, 5.0)
		_joueur.get_node("CombatJoueur")._recharges.clear()
		_joueur.get_node("CombatJoueur").lancer("blocage")
		await _jusqu_a(func() -> bool: return _p._bas > 0.0, 3.0)
		_verifier(_p._bas > float(_p.fiche["phenix"]["desequilibre_s"]) - 1.0 and _note("il perd l'équilibre"), "vie %d : paré, il perd l'équilibre pendant %.0f s" % [vie + 1, _p._bas])
		await _images(60)
		_verifier(_boss().position.y < 2.0 and _p.attaques.en_cours.is_empty(), "il vole bas (%.1f m) et n'attaque plus" % _boss().position.y)
		await _jusqu_a(func() -> bool: return _p._bas <= 0.0, 6.0)
		_verifier(_p.etat == _p.Etat.VOL and _note("personne ne l'a enfermé"), "pas enfermé : il reprend son vol, et le journal le note")
		await _images(60)
		_boucler(_a_plat(_boss()))
		await _images(2)
		_verifier(_p.etat == _p.Etat.VOL, "et une boucle ne le prend plus")
	# On choisit où il tombe : paré, il repart d'où il venait.
	for cote: float in [-1.0, 1.0]:
		await _ouvrir()
		_p.lac.changer_dalles([[0, 0, 30]])
		_poser(6.0 * cote, 0.0)
		_p.oiseaux[0].corps.position = Vector3(6.0 * cote, 7.5, 12.0 * cote)
		_p.attaques.lancer("aile", _joueur, _boss())
		await _jusqu_a(func() -> bool: return _p.attaques.en_cours[0].restant < 0.5, 5.0)
		var attendu: Vector2 = Vector2(6.0 * cote, 0.0) \
			+ _vu_du_joueur().normalized() * float(_p.fiche["phenix"]["recul_pare_m"])
		_joueur.get_node("CombatJoueur")._recharges.clear()
		_joueur.get_node("CombatJoueur").lancer("blocage")
		await _jusqu_a(func() -> bool: return _p._pare, 2.0)
		await _images(60)
		_verifier(_a_plat(_boss()).distance_to(attendu) < 2.0,
			"paré, il repart d'où il venait : il tombe en %s" % _a_plat(_boss()).round())
	# Pas paré : il ne s'arrête pas de voler, et recommence.
	await _ouvrir(false)
	_p.lac.changer_dalles([[0, 0, 30]])
	_p._suite = ["aile"]
	await _jusqu_a(func() -> bool: return _punitions.has(["air", "aile", false]), 8.0)
	await _images(60 * 3)
	_verifier(_p._bas <= 0.0 and not _p._pare, "coup d'aile pas paré : il ne descend pas")


# La vie blanche : les faux en rouge, le vrai en jaune, dans un ordre tiré au sort.
func _oiseaux() -> void:
	print("\n-- Les trois oiseaux blancs --")
	await _ouvrir(true, 2)
	var ordres := {}
	for n in 40:
		var suite: Array = _p._enchainement()
		ordres[suite] = true
		if n == 0:
			_verifier(suite.size() == 4 and suite.count("vrai") == 1 and suite.count("faux") == 2, "quatre attaques : %s" % [suite])
	_verifier(ordres.size() == 3, "le vrai passe en premier, au milieu ou en dernier (%d ordres)" % ordres.size())
	_p.lac.changer_dalles([[0, 0, 30]])
	var faux: Node3D = _p.oiseaux[1].corps
	_poser(0.0, 10.0)
	_p.attaques.lancer("faux", _joueur, faux)
	_verifier(not faux.a_un_reflet and _boss().a_un_reflet, "le reflet dit d'avance lequel est le vrai")
	await _images(60 * 4)
	_verifier(_punitions == [["eau", "mirage", false]] and _p.attaques.murs.is_empty(), "un faux, sans bouger : petite erreur, et pas de mur de feu %s" % [_punitions])
	_p.punitions.tout_lever()
	OutilsJoueur.relever(_joueur)
	_punitions.clear()
	_journal.clear()
	_p.attaques.lancer("faux", _joueur, faux)
	await _dasher_a_temps(func(a) -> float: return atan2(a.direction.orthogonal().x, a.direction.orthogonal().y))
	await _images(90)
	_verifier(_punitions.is_empty() and _note("faux oiseau esquivé"), "un dash l'évite %s" % [_punitions])
	# Le vrai paré au milieu du tour : les faux finissent, puis il reste bas.
	await _ouvrir(false, 2)
	_p.lac.changer_dalles([[0, 0, 30]])
	_p._suite = ["vrai", "faux"]
	_p._ouverture = false
	await _jusqu_a(func() -> bool: return not _p.attaques.en_cours.is_empty() and _p.attaques.en_cours[0].sorte == "aile" \
		and _p.attaques.en_cours[0].restant < 0.5, 8.0)
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_joueur.get_node("CombatJoueur").lancer("blocage")
	await _jusqu_a(func() -> bool: return _p._pare, 2.0)
	await _images(10)
	_verifier(_p._pare and _p._bas <= 0.0 and _p.attaques.en_cours[0].sorte == "faux", "vrai paré en premier : le faux qui reste fonce quand même")
	_boucler(_a_plat(_boss()))
	await _images(2)
	_verifier(_p.etat == _p.Etat.PIEGE, "mais le vrai est déjà bas : une boucle le prend")
	# Jamais deux jaunes trop près : un faux passe devant.
	await _ouvrir(true, 2)
	_p._jaune_a = _p.lac.temps - 3.0
	_p._suite = ["vrai", "faux"]
	_p._attaquer()
	_verifier(_p.attaques.en_cours[0].sorte == "faux" and _p._suite == ["vrai"], "3 s après un jaune, un rouge passe devant")


# Cloué au sol, il fait tourner une aile en feu : la sauter, sans arrêter de frapper.
func _a_terre() -> void:
	print("\n-- Il se défend à terre --")
	await _ouvrir()
	_p.fiche["piege"]["premiere_aile_s"] = 0.5
	_p.fiche["vies"][0]["aile_toutes_les_s"] = 2.5
	_p.lac.changer_dalles([[0, 0, 30]])
	_sonner()
	_boucler(_a_plat(_boss()))
	await _images(2)
	var lui := _a_plat(_boss())
	_poser(lui.x + 3.0, lui.y)
	var tours := [0]
	_p.attaques.commencee.connect(func(_quoi: String) -> void: tours[0] += 1)
	await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 4.0)
	_verifier(_punitions == [["eau", "aile_rase", false]], "l'aile en feu, sans sauter : petite erreur %s" % [_punitions])
	await _ouvrir()
	_p.fiche["piege"]["premiere_aile_s"] = 0.5
	_p.fiche["vies"][0]["aile_toutes_les_s"] = 2.5
	_p.lac.changer_dalles([[0, 0, 30]])
	_sonner()
	_boucler(_a_plat(_boss()))
	await _images(2)
	lui = _a_plat(_boss())
	_poser(lui.x + 3.0, lui.y)
	tours[0] = 0
	_p.attaques.commencee.connect(func(_quoi: String) -> void: tours[0] += 1)
	while _p.etat == _p.Etat.PIEGE:
		if not _p.attaques.en_cours.is_empty() and _p.attaques.arrive_dans(_p.attaques.en_cours[0], _joueur) < 0.25:
			Input.action_press("sauter")
		else:
			Input.action_release("sauter")
		await _image_suivante()
	Input.action_release("sauter")
	_verifier(_punitions.is_empty() and tours[0] == 3 and _note("aile en feu sautée"),
		"trois tours en 8 s, tous sautés : rien %s" % [_punitions])


# Mètres jusqu'à la place la plus proche où faire une boucle, avec un mur au plus à
# passer (un dash) ; INF s'il n'y en a pas. [param murs] : [[a, b], ...].
func _place(ici: Vector2, murs: Array) -> float:
	var pres := INF
	for x in range(-24, 25, 2):
		for y in range(-24, 25, 2):
			var p := Vector2(x, y)
			if p.distance_to(ici) >= pres or p.length() > 24.5:
				continue
			var a_passer := 0
			var libre := true
			for mur: Array in murs:
				libre = libre and Geometry2D.get_closest_point_to_segment(p, mur[0], mur[1]).distance_to(p) > 4.6
				a_passer += 1 if Geometry2D.segment_intersects_segment(ici, p, mur[0], mur[1]) != null else 0
			if libre and a_passer <= 1:
				pres = p.distance_to(ici)
	return pres


# L'oiseau orange découpe le lac : trois murs de feu, dans trois directions. La bande
# suit le joueur jusqu'au dernier moment : c'est lui qui la place, puis qui choisit de
# quel côté en sortir. Bien placé, il lui reste toujours de quoi faire une boucle.
func _murs() -> void:
	print("\n-- Les murs de feu --")
	var des := RandomNumberGenerator.new()
	des.seed = 3
	var pire := 0.0
	var angle := 90.0
	for essai in 30:
		await _ouvrir()
		var ici := Vector2.from_angle(des.randf() * TAU) * 24.0 * sqrt(des.randf())
		var murs: Array = []
		var reste := INF
		for n in 3:
			_poser(ici.x, ici.y)
			_p.oiseaux[0].corps.position = Vector3(des.randf_range(-15.0, 15.0), 7.5, des.randf_range(-15.0, 15.0))
			_p.attaques.lancer("traversee", _joueur, _boss())
			var a = _p.attaques.en_cours[0]
			var dehors: Vector2 = a.direction.orthogonal() * (float(_p.fiche["attaques"]["traversee"]["largeur_m"]) / 2.0 + 1.0)
			# Huit mètres de course avant que la bande se fixe, puis un dash d'un côté.
			reste = INF
			var choisi := []
			for k in 9:
				var la := ici + (Vector2.from_angle(k * PI / 4.0) * 8.0 if k < 8 else Vector2.ZERO)
				for sortie: Vector2 in [la + dehors, la - dehors]:
					if la.length() > 24.0 or sortie.length() > 25.0:
						continue
					var mur := [la - a.direction * 60.0, la + a.direction * 60.0]
					var loin := _place(sortie, murs + [mur])
					if loin < reste:
						reste = loin
						choisi = [sortie, mur]
			a.visuel.queue_free()
			_p.attaques.en_cours.clear()
			if choisi.is_empty():
				break
			ici = choisi[0]
			murs.append(choisi[1])
			_p.attaques._bruler(choisi[1][0], choisi[1][1])
		for n in murs.size():
			for autre in n:
				var u: Vector2 = (murs[n][1] - murs[n][0]).normalized()
				angle = minf(angle, rad_to_deg(asin(clampf(absf(u.cross((murs[autre][1] - murs[autre][0]).normalized())), 0.0, 1.0))))
		pire = maxf(pire, reste)
	_verifier(angle >= 55.0, "trois murs, trois directions (%.0f° au moins entre deux)" % angle)
	_verifier(pire <= 8.0, "trente essais : bien placé, il reste toujours de quoi faire une boucle, à %.0f m au plus" % pire)
	# Pour de vrai, dans le combat.
	await _ouvrir(false)
	_p.lac.changer_dalles([[0, 0, 30]])
	_proteger()
	var t := await _jusqu_a(func() -> bool: return _p.attaques.murs.size() == 3, 30.0)
	_verifier(_p.attaques.murs.size() == 3, "l'oiseau orange en laisse trois (%.0f s)" % t)
	await _jusqu_a(func() -> bool: return _p.attaques.en_cours.any(func(a: Object) -> bool: return a.sorte == "aile"), 10.0)
	_verifier(_p.attaques.murs.size() == 3, "et ils brûlent encore quand vient le coup d'aile")


# L'œuf : rester entre les deux lignes de flammes, ou les traverser au dash.
func _oeuf_defendu() -> void:
	print("\n-- L'œuf défendu --")
	await _ouvrir()
	_p.lac.changer_dalles([[0, 0, 30]])
	var pondre := func() -> Node3D:
		_p.punitions.tout_lever()
		_punitions.clear()
		_joueur.get_node("StatsVitales").soigner(100000)
		if _p.etat != _p.Etat.OEUF:
			_sonner()
			_boucler(_a_plat(_boss()))
			_p.cible.subir_degats(1000000)
			await _images(2)
		_p._restant = 100.0
		return _p.oeufs[0]
	var oeuf: Node3D = await pondre.call()
	var a_cote := func(angle: float) -> void:  # à 5 m, à cet angle devant une aiguille
		var bout: Vector2 = oeuf.aiguille().rotated(-angle) * 5.0
		_poser(oeuf.position.x + bout.x, oeuf.position.z + bout.y)
	a_cote.call(0.0)
	await _images(20)
	_verifier(_punitions.is_empty(), "les flammes poussent d'abord sans brûler")
	await _images(60)
	a_cote.call(0.5)
	await _images(45)
	_verifier(_punitions == [["feu", "flammes", true]], "rattrapé par les flammes, sans bouger : en feu %s" % [_punitions])
	await _images(60 * 6)
	await pondre.call()
	_p.attaques._dashs.clear()
	_journal.clear()
	a_cote.call(0.45)
	# Il se tourne face aux flammes, et dashe au travers.
	var bout: Vector2 = oeuf.aiguille()
	_joueur.cap = atan2(-bout.orthogonal().x, -bout.orthogonal().y)
	if Vector2(sin(_joueur.cap), cos(_joueur.cap)).dot(bout.rotated(-0.45) - bout) > 0.0:
		_joueur.cap += PI
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_joueur.get_node("CombatJoueur").lancer("dash")
	await _images(40)
	_verifier(_punitions.is_empty() and _note("traversées au dash"), "un dash les traverse %s" % [_punitions])
	# Entre les deux, en tournant avec elles.
	await pondre.call()
	for i in 60 * 4:
		a_cote.call(PI / 2.0)
		await _image_suivante()
	_verifier(_punitions.is_empty(), "entre les deux, rien ne brûle")


func _lave() -> void:
	print("\n-- Tomber dans la lave --")
	await _ouvrir()
	_poser(3.0, 0.0)
	var t := await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["feu", "lave", true]], "rester sur une pierre qui fond : grosse erreur (%.1f s)" % t)
	var haut := 0.0
	for i in 60:
		await _image_suivante()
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
		_sonner()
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
				for n in 5:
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


# Une seule chose à la fois, et jamais deux jaunes à moins de 5 s.
func _rythme() -> void:
	print("\n-- Le rythme --")
	for vie in 3:
		await _ouvrir(false, vie)
		_p.lac.changer_dalles([[0, 0, 30]])
		_proteger()  # mais il ne pare pas
		var sortes := {}
		var jaunes: Array = []
		var connues := []
		var ensemble := 0
		var vide := 0.0
		var vide_max := 0.0
		for i in 60 * 40:
			await _image_suivante()
			ensemble = maxi(ensemble, _p.attaques.en_cours.size())
			vide = vide + 1.0 / 60.0 if _p.attaques.en_cours.is_empty() else 0.0
			vide_max = maxf(vide_max, vide)
			for a in _p.attaques.en_cours:
				if not a in connues:
					connues.append(a)
					sortes[a.sorte] = sortes.get(a.sorte, 0) + 1
					if a.sorte == "aile":
						jaunes.append(i / 60.0)
		var ecart := INF
		for n in range(1, jaunes.size()):
			ecart = minf(ecart, jaunes[n] - jaunes[n - 1])
		print("  MESURE vie %d, 40 s sans parer : %s, une toutes les %.1f s, jaunes à %.1f s au moins" % [
			vie + 1, sortes, 40.0 / connues.size(), ecart])
		_verifier(ensemble == 1, "vie %d : une seule attaque à la fois" % (vie + 1))
		_verifier(vide_max <= 2.5, "vie %d : jamais plus de 2,5 s sans rien (%.1f)" % [vie + 1, vide_max])
		_verifier(connues.size() >= 12 and ecart >= 5.0, "vie %d : jamais deux jaunes à moins de 5 s" % (vie + 1))


# Niveau 60, équipement complet violet. Rend l'arme en main. Une ancienne partie en charge
# un autre (test_ancienne_partie_feu.gd).
func _equiper_le_heros(joueur: Node) -> String:
	joueur.personnage.gagner_niveaux(60 - joueur.personnage.obtenir_niveau())  # le héros que ce combat attend
	var rarete := ReglagesBossFinal.rarete(ReglagesBossFinal.SORCIER)
	# Comme en jeu : un objet épique a toujours une tendance, ici celle de l'arc.
	var tendance := Caracteristiques.de_l_arme("arc")
	var arc := Butin.cle("arc", rarete, 60, tendance)
	for id: String in ["arc", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
			"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme",
			"grimoire", "bouclier_rond"]:
		joueur.inventaire.ajouter(Butin.cle(id, rarete, 60, tendance), 1)
		joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), Butin.cle(id, rarete, 60, tendance))
	return arc


# Un joueur appliqué, à l'arc, joue avec les touches du début à l'autel. Comme dans le
# combat final : équipement complet violet, et les cadeaux de l'air et de l'eau.
func _combats() -> void:
	print("\n-- Des combats entiers, au pilote --")
	var joueur := root.get_node("Joueur")
	var arc := _equiper_le_heros(joueur)
	var personnage: Personnage = joueur.personnage
	var bonus := Bonus.new()
	_monde.add_child(bonus)
	bonus.suivre([_joueur])
	bonus.donner("air")
	bonus.donner("eau")
	var force := personnage.bonus_de_degats()
	var durees := []
	for graine: int in GRAINES:
		_base = graine
		_image = 0
		personnage.restaurer_tout()
		_joueur.get_node("CombatJoueur")._recharges.clear()
		await _ouvrir(false)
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
	var moyenne: float = durees.reduce(func(a: float, b: float) -> float: return a + b) / durees.size()
	print("  MESURE : %.0f s en moyenne, de %.0f à %.0f" % [moyenne, durees.min(), durees.max()])
	# Mesuré le 30/12 sur cent combats de main : 127 s en moyenne, à 20 s près d'un combat à
	# l'autre. Le but reste deux minutes ; 135 laisse sa place au hasard de vingt combats.
	_verifier(moyenne >= 110.0 and moyenne <= 135.0, "deux minutes environ, de 110 à 135 s")
	# Au-delà de 3 minutes, le passage est perdu. Mesuré : deux combats sur cent, quand le pilote
	# rate plusieurs boucles de suite autour de l'oiseau. C'est mérité ; plus souvent, non.
	var longs := durees.filter(func(d: float) -> bool: return d > 180.0)
	_verifier(longs.size() * 20 <= durees.size(), "au plus un combat sur vingt au-dessus de 3 minutes, le temps d'un passage %s" % [longs])
	bonus.free()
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
