extends SceneTree
## =============================================================================
## test_boss_final_eau.gd — La plateforme du Kraken (boss final) et son fantôme
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_eau.gd

const SCENE := "res://scenes/boss_final/eau/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/eau/fantome.tscn"
const JOUEUR := "res://scenes/player.tscn"
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Pilote := preload("res://scripts/boss_final/eau/pilote_kraken.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Bonus := preload("res://scripts/boss_final/ossature/bonus_elements.gd")
const LIEU := Vector3(0.0, 600.0, 0.0)
const GRAINES := [11, 12, 13, 14, 15]

var _monde: Node3D
var _joueur: CharacterBody3D
var _p: PlateformeElement
var _echecs := 0
var _punitions: Array = []   # [esprit, erreur, majeure]
var _vaincu := 0
var _autels: Array = []
var _journal: Array = []     # lignes « boss eau » de la plateforme ouverte


# À la place du journal des sorts, le temps de voir ce qu'on lui dit.
class Ecoute extends Node:
	var vues: Array = []

	func annoncer(_id: String, avec: String, dans_s: float) -> void:
		vues.append("%s en %.1f s" % [avec, dans_s])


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
		if "boss eau" in ligne:
			_journal.append(ligne))
	await _images(30)
	var seules: Array = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--partie="):
			seules = Array(argument.get_slice("=", 1).split(","))
	for partie: Callable in _parties():
		if seules.is_empty() or partie.get_method().trim_prefix("_") in seules:
			await partie.call()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _parties() -> Array:
	return [_modele, _tentacule, _arrivee, _oursins, _rythme, _sorts, _carrefours, _bascules, _aspiration, _obstacles, _tirages,
		_erreurs, _coups, _silence, _encre, _tourbillon, _fin, _combats, _rend_tout, _quitter_en_route, _fantome]


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, secondes: float) -> float:
	var images := 0
	while not condition.call() and images < secondes * 60.0:
		await physics_frame
		images += 1
	return images / 60.0


## [param calme] : ni coup, ni courant qui change, ni obstacle ; toujours le même sens.
func _ouvrir(calme := true, phase := 0) -> void:
	_fermer()
	_joueur.get_node("StatsVitales").soigner(100000)
	OutilsJoueur.relever(_joueur)
	_p = load(SCENE).instantiate()
	_p.position = LIEU
	if calme:
		_p.miroir = 0
	_monde.add_child(_p)
	if calme:
		_p.fiche = _p.fiche.duplicate(true)
		_p.obstacles.fiche = _p.fiche["obstacles"]
		_p.obstacles.fiche["par_tour"] = 0
		for reglage in _p.fiche["phases"]:
			reglage["rouge_toutes_les_s"] = 0.0
			reglage["jaune_toutes_les_s"] = 0.0
			reglage["bascule_toutes_les_s"] = 0.0
		_p.fiche["traine_s"] = 10000.0
	_punitions = []
	_journal = []
	_vaincu = 0
	_autels = []
	_p.miniboss_vaincu.connect(func() -> void: _vaincu += 1)
	_p.autel_touche.connect(func(e: String) -> void: _autels.append(e))
	_joueur.global_position = _p.arrivee().origin
	_p.phase = phase
	_p.demarrer([_joueur], ["air"])
	_p.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		print("    (punition %s/%s, courant %d)" % [esprit, erreur, _c().branche])
		_punitions.append([esprit, erreur, majeure]))
	await _jusqu_a(func() -> bool: return _p.conduit(_c()), 3.0)


func _fermer() -> void:
	for action in ["pas_gauche", "pas_droite", "avancer"]:
		Input.action_release(action)
	if is_instance_valid(_p):
		_p.arreter()
		_p.free()


func _note(texte: String) -> bool:
	return _journal.any(func(ligne: String) -> bool: return texte in ligne)


func _geste(id: String) -> bool:
	_joueur.get_node("CombatJoueur")._recharges.clear()
	return _joueur.get_node("CombatJoueur").lancer(id)


# Mètres entre le joueur et cet oursin.
func _loin(rang: int) -> float:
	return (_joueur.global_position + Vector3.UP * 0.9).distance_to(_p.oursins.liste[rang].noeud.global_position)


func _c() -> Node3D:
	return _p.conduites.get_child(0)


func _pv() -> int:
	return _p.kraken.cible.personnage.obtenir_pv()


func _part() -> float:
	return float(_pv()) / _p.kraken.cible.personnage.obtenir_pv_max()


func _but() -> int:
	for i in _p.reseau.branches.size():
		if _p.reseau.branches[i].sorte == "but":
			return i
	return -1


# Un oursin, déjà au bout du chemin, entre dans la gueule ouverte.
func _donner_un_oursin() -> void:
	_p.kraken.ouvrir_gueule(true)
	_p._sur_oursin_arrive(0)


## Chaque morceau a les animations que kraken.gd lui demande, et la bonne taille.
func _modele() -> void:
	print("\n-- Le modèle --")
	await _ouvrir()
	var kraken = _p.kraken
	var manque := []
	for clip in ["Flying_Idle", "HitReact", "Headbutt", "Blessure", "Death"]:
		if not Array(kraken._lecteur.get_animation_list()).any(func(nom: String) -> bool: return clip in nom):
			manque.append(clip)
	_verifier(manque.is_empty(), "toutes ses animations sont là %s" % [manque])
	_verifier(kraken._tentacules.size() == 8, "huit tentacules")
	var haut := 0.0
	for maille: MeshInstance3D in kraken._poulpe.find_children("Corps", "MeshInstance3D", true, false):
		haut = maxf(haut, maille.mesh.get_aabb().size.y * maille.global_basis.get_scale().y)
	_verifier(absf(haut - float(_p.kraken.fiche["hauteur_m"])) < 2.0, "sa tête fait %.1f m de haut" % haut)
	_p.set_physics_process(false)  # sinon, c'est elle qui ouvre et ferme la gueule
	kraken.ouvrir_gueule(false)
	await _images(60)
	var fermee: Vector3 = kraken._bouche.scale
	kraken.ouvrir_gueule(true)
	await _images(60)
	_verifier(kraken._bouche.scale.y > 5.0 * fermee.y, "la gueule s'ouvre grand (%.2f → %.2f)" % [fermee.y, kraken._bouche.scale.y])
	_verifier(kraken._poulpe._bec.ouvert > 0.9 and not kraken._poulpe._bec.os.has(-1), "son bec aussi")
	# Ses bras partent de sa peau, sous ses yeux, et chacun de son côté.
	var loin: Array = kraken._tentacules.map(func(t: Node3D) -> float: return t.accroche().distance_to(kraken.global_position))
	_verifier(loin.max() < float(kraken.fiche["rayon_m"]) and loin.min() > 2.0, "ses bras tiennent au corps %s" % [loin.map(func(m: float) -> float: return snappedf(m, 0.1))])
	kraken.cible.touchable = true
	kraken.assomme = true
	kraken.cible.blesse.emit(10)
	_verifier("Blessure" in kraken._lecteur.current_animation, "blessé, il se contracte")
	# Système éteint, l'ancien modèle revient, avec les mêmes huit bras.
	Catalogue._systemes["vieux_poulpe"] = false
	await _ouvrir()
	_verifier(_p.kraken._poulpe == null and _p.kraken._tentacules.size() == 8, "système éteint : l'ancien Kraken, huit bras aussi")
	Catalogue._systemes["vieux_poulpe"] = true


# Le fichier commun, ossature/tentacule.gd : si la gravité se retourne, elle se dresse de
# l'autre côté, et arrive au même point, au même instant.
func _tentacule() -> void:
	print("\n-- Ses tentacules, à l'endroit et à l'envers --")
	await _ouvrir()
	_p.set_physics_process(false)
	var point: Vector3 = _p.reseau.to_global(_p.reseau.noeuds[1]["position"])
	for haut: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.RIGHT]:
		_p.kraken.haut = haut
		_p.kraken.rotation.z = Vector3.UP.angle_to(haut) * (-1.0 if haut == Vector3.RIGHT else 1.0)
		for forme: String in ["ecraser", "balayer", "enlacer"]:
			var bras: Node3D = _p.kraken.attaquer(point, 2.0, forme, {"rayon_m": 6.0, "serre_m": 1.8})
			if bras == null:
				_verifier(false, "%s, haut %s : aucune tentacule n'atteint le point" % [forme, haut])
				continue
			await _images(72)
			var dresse: float = (bras.bout() - point).dot(haut)
			var de_cote: float = (bras.bout() - point - haut * dresse).length()
			var t := 1.2 + await _jusqu_a(func() -> bool: return bras.restant() <= 0.0, 3.0)
			var ecart: float = bras.distance(point)
			# Celle qui balaie n'est pas levée au-dessus du point : elle s'arme sur le côté, à
			# plus d'une demi-largeur (7 m), et un peu au-dessus. C'est ce recul qui prévient.
			var armee: bool = {"ecraser": dresse > 5.0, "balayer": dresse > 2.0 and de_cote > 7.0, "enlacer": true}[forme]
			_verifier(absf(t - 2.0) < 0.05 and ecart < (2.0 if forme == "enlacer" else 0.6) and armee,
				"%s, haut %s : dressée à %.0f m, écartée de %.0f m, sur le point en %.2f s (à %.1f m)" % [forme, haut, dresse, de_cote, t, ecart])
			await _jusqu_a(func() -> bool: return bras.libre(), 4.0)


func _arrivee() -> void:
	print("\n-- Arrivée --")
	await _ouvrir()
	var seuil := ExamenDegats.seuil_pour(_p, 8.0)
	_verifier(absf(_p.kraken.cible.personnage.obtenir_pv_max() * 0.1 / 3.0 - seuil) <= 1.0,
		"chaque silence vaut un examen (%d dégâts sur %d de vie)" % [seuil, _pv()])
	_verifier(_c().branche == int(_p.fiche["depart"]["branche"]) and _c().elan.length() > 20.0,
		"le joueur part dans un courant")
	_p.kraken.cible.subir_degats(100)
	_verifier(_part() == 1.0, "intouchable tant qu'on conduit")
	_verifier(_p.oursins.presents() == 2, "deux oursins attendent, il en faut trois")


# L'angle des deux oursins autour du Kraken.
func _ecart_des_oursins() -> float:
	var a: Vector3 = _p.oursins.liste[0].noeud.position
	var b: Vector3 = _p.oursins.liste[1].noeud.position
	return absf(rad_to_deg(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))))


# Le joueur, porté, à [param derriere] mètres derrière cet oursin.
func _suivre(rang: int, derriere: float) -> void:
	var o = _p.oursins.liste[rang]
	_c().placer(o.branche, o.distance - derriere)
	_p._suivis[_c()]["porte"] = -1.0


# Le courant de la gueule part d'un autre carrefour que celui devant cet oursin.
func _gueule_ailleurs(rang: int) -> void:
	var reseau = _p.reseau
	var carrefour: int = reseau.branches[_p.oursins.liste[rang].branche].vers
	for i in reseau.bascules.size():
		if reseau.branches[reseau.bascules[i][0]].de != carrefour:
			reseau._ouvrir(i)
			return


# Il frappe cet oursin comme une attaque de ce nom, sans la lancer.
func _toucher(rang: int, sort: String) -> void:
	_p.oursins.elans[rang].cible.frappe.emit(sort)


func _oursins() -> void:
	print("\n-- Les oursins --")
	for phase in 3:
		await _ouvrir(true, phase)
		_verifier(absf(_ecart_des_oursins() - 180.0) <= 10.0, "phase %d : un de chaque côté (%.0f°)" % [phase + 1, _ecart_des_oursins()])
	await _ouvrir()
	var place: Vector3 = _p.oursins.liste[0].noeud.position
	_suivre(0, 10.0)
	_geste("dash")
	await _images(60)
	_verifier(_p.oursins.attend(0) and _p.oursins.liste[0].noeud.position == place, "foncer dedans ne le fait pas bouger")
	_suivre(0, 20.0)
	_toucher(0, "auto_attaque")
	_verifier(_p.oursins.attend(0), "le coup automatique non plus")
	# Le courant de la gueule passe de l'autre côté : l'oursin file sur l'anneau, où on a la place de
	# le doubler. Sinon on le rejoint juste au carrefour, et la gueule l'aspire avant.
	_gueule_ailleurs(0)
	var ecrites := []
	_p.a_dire.connect(func(phrase: String) -> void: ecrites.append(phrase))
	_toucher(0, "tir_puissant")
	await _images(1)
	_verifier(not _p.oursins.attend(0) and _note("oursin lancé"), "un coup le lance, et le journal le dit")
	var t := await _jusqu_a(func() -> bool: return _note("oursin dépassé"), 12.0)
	_verifier(ecrites.size() == 1 and "frappe" in ecrites[0], "et l'écran dit quoi faire : %s" % [ecrites])
	_verifier(_note("oursin dépassé") and _punitions.is_empty(), "sans second coup, on le dépasse (%.1f s) : rien d'autre à payer" % t)
	t = await _jusqu_a(func() -> bool: return _p.oursins.attend(0), 8.0)
	_verifier(absf(t - 1.5) < 0.1 and _p.oursins.liste[0].noeud.position.distance_to(place) < 0.1,
		"il revient à sa place en %.1f s" % t)
	# Le coup automatique le soutient, mais ne suffit jamais seul.
	var tient := []
	for auto: bool in [false, true]:
		await _ouvrir()
		_gueule_ailleurs(0)
		_suivre(0, 6.0)
		_toucher(0, "coup_rapide")
		var depuis := [0.75]  # le premier coup automatique tombe un quart de seconde après, puis un par seconde
		tient.append(await _jusqu_a(func() -> bool:
			depuis[0] += 1.0 / 60.0
			if auto and depuis[0] >= 1.0:
				depuis[0] = 0.0
				_p.oursins.soutenir(0, _c(), 1.0)
			return _note("oursin dépassé"), 20.0))
	_verifier(tient[1] > tient[0] + 0.3 and tient[1] < 15.0, "soutenu au coup automatique, il tient %.1f s au lieu de %.1f" % [tient[1], tient[0]])
	# Frappé alors qu'on le double, il repasse devant.
	await _ouvrir()
	_gueule_ailleurs(0)
	_suivre(0, 6.0)
	_toucher(0, "coup_rapide")
	await _jusqu_a(func() -> bool: return _p.oursins.ecart(0, _c()) < -1.5, 10.0)
	# Comme en jeu : quand le coup touche, sa recharge vient de partir.
	_joueur.get_node("CombatJoueur")._recharges["coup_puissant"] = float(Catalogue.obtenir_capacite("coup_puissant")["delai_recharge"])
	_toucher(0, "coup_puissant")
	await _images(40)
	_verifier(not _note("oursin dépassé") and _p.oursins.ecart(0, _c()) > 0.0, "frappé en le doublant, il repasse devant (%.1f m)" % _p.oursins.ecart(0, _c()))
	# Parer, dasher : ce temps-là ne lui compte pas.
	for geste: String in ["blocage", "dash"]:
		await _ouvrir()
		_suivre(0, 6.0)
		_joueur.get_node("CombatJoueur")._recharges.clear()
		_toucher(0, "coup_rapide")
		await _images(20)
		var avant: float = _p.oursins.ecart(0, _c())
		_geste(geste)
		await _jusqu_a(func() -> bool: return not _p.oursins.peut_attaquer(_c()), 1.0)
		await _jusqu_a(func() -> bool: return _p.oursins.peut_attaquer(_c()), 4.0)
		var apres: float = _p.oursins.ecart(0, _c())
		_verifier(absf(avant - apres) < 2.0 and not _note("dépassé"),
			"%s : il garde son avance (%.1f m, puis %.1f m)" % ["bouclier" if geste == "blocage" else "dash", avant, apres])
	# Dans le noir, on ne le vise que de près.
	await _ouvrir()
	_p.oursins.montrer_pres_de([_p.oursins.liste[0].noeud.position], 25.0)
	_verifier(_p.oursins.elans[0].cible.touchable and not _p.oursins.elans[1].cible.touchable, "celui qu'on ne voit pas ne se vise pas")


# À chaque attaque sa recharge : le joueur parfait frappe dès qu'elle est prête, et ne
# dépasse jamais un oursin jusqu'à la gueule.
func _rythme() -> void:
	print("\n-- Le rythme des coups --")
	var equipement: Equipement = root.get_node("Joueur").personnage.equipement
	for cas: Array in [["epee", "coup_rapide", 0], ["epee", "coup_puissant", 2], ["arc", "coup_rapide", 2], ["arc", "coup_puissant", 0],
			["epee", "boule_de_feu", 2], ["epee", "foudre", 2]]:
		equipement.equiper_objet("arme", cas[0])
		await _ouvrir(true, cas[2])
		_p._reprise = true
		_p.voulus = 3
		var pilote := Pilote.new(_joueur, _p)
		pilote.reaction = 0.0
		pilote.attaques = [cas[1]]
		var t := await _jusqu_a(func() -> bool:
			_joueur.get_node("StatsVitales").restaurer_mana(10000)
			pilote.jouer(1.0 / 60.0)
			return _p.avales >= 3, 90.0)
		Pilote.tout_relacher()
		_verifier(_p.avales >= 3 and _combien("oursin dépassé") == 0, "%s, %s, phase %d : trois oursins avalés en %.0f s et %d coups, %d dépassé" % [
			cas[0], cas[1], cas[2] + 1, t, pilote.coups, _combien("oursin dépassé")])
	equipement.equiper_objet("arme", "epee")


# Dans l'entonnoir il faut tourner pour ne pas finir dans la gueule : tant qu'un courant
# l'emporte, ça ne coupe pas un sort. À la nage, comme à pied.
func _sorts() -> void:
	print("\n-- Les sorts dans le courant --")
	var combat := _joueur.get_node("CombatJoueur")
	for cas: Array in [["dans le courant", true], ["dans le courant, réglage éteint", false], ["à la nage", true]]:
		await _ouvrir(true, 2)
		_c().placer(int(_p.oursins.places[0][0]), 1.0)
		_c().reglages["sort_en_tournant"] = cas[1]
		if cas[0] == "à la nage":
			_c().courants_en_marche = false
		_joueur.get_node("StatsVitales").restaurer_mana(10000)
		await _images(2)
		_joueur.get_node("Ciblage").choisir(_p.oursins.elans[0].cible)
		_verifier(_geste("boule_de_feu") and combat.incante(), "%s : le sort commence" % cas[0])
		for touche: String in ["pas_gauche", "pas_droite"]:
			Input.action_press(touche)
			await _images(15)
			Input.action_release(touche)
		var tient: bool = cas[1] and cas[0] != "à la nage"
		_verifier(combat.incante() == tient, "%s : tourner %s" % [cas[0], "ne le coupe pas" if tient else "le coupe"])
		combat.interrompre()
	# Parer ou dasher suspend le sort ; il reprend là où il en était. Réglage éteint, il est coupé.
	for geste: String in ["blocage", "dash"]:
		for suspend: bool in [true, false]:
			await _ouvrir(true, 2)
			_c().placer(int(_p.oursins.places[0][0]), 1.0)
			_c().reglages["sort_suspendu_par_un_geste"] = suspend
			combat._recharges.clear()
			_joueur.get_node("StatsVitales").restaurer_mana(10000)
			await _images(2)
			var cible: Node3D = _p.oursins.elans[0].cible
			_joueur.get_node("Ciblage").choisir(cible)
			_geste("foudre")
			await _images(30)
			var avant: float = combat._incante
			_verifier(_geste(geste) and not combat.incante(), "%s : le geste passe avant le sort" % geste)
			var t := await _jusqu_a(func() -> bool: return combat.incante(), 3.0)
			_verifier(combat.incante() == suspend, "%s : le sort %s" % [geste, "reprend après %.1f s" % t if suspend else "est coupé, réglage éteint"])
			if suspend:
				_verifier(combat._incante >= avant and combat._incante < avant + 0.2 and combat.cible_du_sort() == cible,
					"%s : là où il en était (%.1f s), sur la même cible" % [geste, avant])
				# Loin derrière, il touche quand même : la portée se juge au début.
				_c().placer(int(_p.oursins.places[1][0]), 40.0)
				await _jusqu_a(func() -> bool: return not combat.incante(), 3.0)
				await _images(2)
				_verifier(not _p.oursins.attend(0), "%s : le sort repris touche son oursin, à %.0f m" % [
					geste, _joueur.global_position.distance_to(cible.global_position)])
			combat.interrompre()
	_p.arreter()
	_verifier(not combat.porte and not combat.incante_en_tournant and not combat.reprend_son_sort,
		"le combat fini, tout redevient normal")


# Où mène chaque courant, et ce que coûte le mauvais.
func _carrefours() -> void:
	print("\n-- Les carrefours --")
	for phase in [0, 2]:
		await _ouvrir(true, phase)
		for n in _p.reseau.sorties.size():
			if _p.reseau.sorties[n].size() < 2:
				continue
			var ou := []
			for i: int in _p.reseau.sorties[n]:
				ou.append("%d %s%s (%.1f s)" % [i, "fort" if _p.reseau.branches[i].force == 1.0 else "faible",
					", vers la gueule" if _p.reseau.au_fond(i) else "", _p.reseau.longueur(i) / _p.oursins.vitesse_courant])
			print("  MESURE phase %d, carrefour %d : %s" % [phase + 1, n, ", ".join(ou)])
			_verifier(_p.reseau.sorties[n].any(func(i: int) -> bool: return _p.reseau.branches[i].sorte != "but"),
				"phase %d, carrefour %d : au moins un bon choix" % [phase + 1, n])
	# Au carrefour 0, ne rien toucher : le plus fort l'emporte, jusqu'à un oursin.
	await _ouvrir()
	_c().placer(3, 40.0)
	var pres := [INF]
	await _jusqu_a(func() -> bool:
		pres[0] = minf(pres[0], _loin(0))
		return pres[0] < 8.0, 4.0)
	_verifier(_c().branche == 0 and pres[0] < 8.0, "sans rien toucher, le plus fort l'emporte (à %.0f m d'un oursin)" % pres[0])
	# Au carrefour 1 : ne rien choisir, c'est la gueule. Le dash en sort.
	await _ouvrir()
	_p.oursins.retirer(0)
	_c().placer(0, 40.0)
	var debut: int = _p.avales
	var pv := float(_joueur.get_node("StatsVitales").pv_courants)
	var t := await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["eau", "avale", true]] and debut == 0, "le mauvais mène à la gueule (%.1f s)" % t)
	pv = (pv - _joueur.get_node("StatsVitales").pv_courants) / _joueur.get_node("StatsVitales").pv_max
	t = await _jusqu_a(func() -> bool: return _p.conduit(_c()), 8.0)
	_verifier(absf(pv - 0.25) < 0.02 and absf(t - 5.0) < 0.3, "il coûte %.0f %% de vie et %.1f s" % [100.0 * pv, t])
	await _ouvrir()
	_p.oursins.retirer(0)
	_c().placer(0, 40.0)
	await _jusqu_a(func() -> bool: return _c().branche == 4 and _c().distance > 15.0, 4.0)
	_verifier(_geste("dash"), "le dash part")
	await _images(75)
	_verifier(_punitions.is_empty() and _c().branche == 1 and _note("échappé à la gueule, au dash"),
		"pris dans le mauvais courant, le dash en sort (courant %d)" % _c().branche)


# La touche qui fait passer du courant [param de] au courant [param vers].
func _cote(de: int, vers: int) -> String:
	var t: Vector3 = _p.reseau.tangente(de, _p.reseau.longueur(de))
	var u: Vector3 = _p.reseau.point(vers, 18.0) - _p.reseau.point(vers, 0.0)
	return "pas_gauche" if t.cross(u).y > 0.0 else "pas_droite"


# Deux tentacules frappent, les courants changent ; jamais autrement, jamais sans issue.
func _bascules() -> void:
	print("\n-- Les courants changent --")
	await _ouvrir()
	_c().placer(3, 40.0)
	var avant: Array = _p.reseau.branches.map(func(b: Object) -> float: return b.force)
	await _images(60 * 2)
	_verifier(_p.reseau.branches.map(func(b: Object) -> float: return b.force) == avant, "sans coup, rien ne change")
	var points := [0, 1].map(func(n: int) -> Vector3: return _p.reseau.to_global(_p.reseau.point_de_bascule(n)))
	_verifier(_p.coups.basculer(points), "deux tentacules se lèvent")
	var bras: Array = _p.coups.en_cours.map(func(c: Object) -> Node3D: return c.bras)
	var t := await _jusqu_a(func() -> bool: return _p.reseau.ouverte == 1, 4.0)
	_verifier(absf(t - 2.5) < 0.1 and _note("les courants changent"), "le courant de la gueule passe de l'autre côté à l'impact (%.2f s)" % t)
	for n in 2:
		var pres: float = [0, 1].map(func(i: int) -> float: return points[i].distance_to(bras[n].bout())).min()
		_verifier(pres < 1.5, "la tentacule %d est bien sur un carrefour (%.1f m)" % [n + 1, pres])
	# Retardé pendant l'annonce, le joueur est juste devant un carrefour quand elles frappent.
	var carrefour: int = _p.reseau.branches[_p.reseau.bascules[0][0]].de
	var devant: int = range(_p.reseau.branches.size()).filter(func(i: int) -> bool: return _p.reseau.branches[i].vers == carrefour)[0]
	var ouvert: int = _p.reseau.ouverte
	_c().placer(devant, _p.reseau.longueur(devant) - 20.0)
	_p._sur_bascule()
	_verifier(_p.reseau.ouverte == ouvert, "trop près du carrefour à l'impact : les courants ne changent pas")
	_c().placer(_p.reseau.bascules[0][0], 1.0)
	_p._sur_bascule()
	_verifier(_p.reseau.ouverte != ouvert, "le carrefour juste passé : ils changent")
	# Au hasard, longtemps : un seul carrefour ouvert, un chemin pour chaque oursin.
	var changes := 0
	var mauvais := []
	for tirage in 6:
		await _ouvrir(false, 0 if tirage % 2 == 0 else 2)
		_p._reprise = true
		_p.voulus = 1000
		seed(50 + tirage)
		var pilote := Pilote.new(_joueur, _p)
		var ouverte: int = _p.reseau.ouverte
		var duree := 0.0
		while duree < 45.0:
			_joueur.get_node("StatsVitales").soigner(100000)
			pilote.jouer(1.0 / 60.0)
			await physics_frame
			duree += 1.0 / 60.0
			if _p.reseau.ouverte == ouverte:
				continue
			ouverte = _p.reseau.ouverte
			changes += 1
			var fortes: int = _p.reseau.bascules.filter(func(paire: Array) -> bool: return _p.reseau.branches[paire[0]].force == 1.0).size()
			if fortes != 1:
				mauvais.append("%d carrefours ouverts" % fortes)
			for o in _p.oursins.liste:
				if o.branche >= 0 and _p.reseau.metres_vers_la_gueule(o.branche, o.distance, ouverte) == INF:
					mauvais.append("oursin sans chemin")
			for i: int in _p.reseau.bascules.map(func(paire: Array) -> int: return paire[0]):
				if _c().branche >= 0 and _p.reseau.branches[_c().branche].vers == _p.reseau.branches[i].de \
						and _p.reseau.longueur(_c().branche) - _c().distance < 1.8 * _p.oursins.vitesse_courant * _p.reseau.facteur(_c().branche):
					mauvais.append("trop tard pour choisir")
		Pilote.tout_relacher()
	_verifier(changes >= 12 and mauvais.is_empty(), "%d changements : toujours un seul carrefour ouvert, et le temps de choisir %s" % [changes, mauvais])
	await _ouvrir(false, 1)
	await _images(60 * 25)
	_verifier(not _note("changent"), "dans l'encre, aucun coup : le circuit qu'on a vu reste le bon")


func _aspiration() -> void:
	print("\n-- L'aspiration --")
	# Le joueur qui ne fait rien, au bord de l'entonnoir.
	await _ouvrir(true, 2)
	for rang in 2:
		_p.oursins.retirer(rang)
	var suivis := [_c().branche]
	_c().courant_pris.connect(func(i: int) -> void: suivis.append(i))
	var t := await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 30.0)
	_verifier(_punitions == [["eau", "avale", true]] and absf(t - 10.0) <= 1.0,
		"entonnoir, sans rien faire : avalé en %.1f s (courants %s)" % [t, suivis])
	_verifier(_c().tire > 0.0, "et l'on se voit tiré (%.0f %%)" % (100.0 * _c().tire))
	# Le même, qui dashe au dernier étage.
	await _ouvrir(true, 2)
	for rang in 2:
		_p.oursins.retirer(rang)
	await _jusqu_a(func() -> bool: return _p.reseau.branches[_c().branche].sorte == "but", 15.0)
	await _images(40)
	var bas := _joueur.global_position.y
	_verifier(_geste("dash"), "le dash part")
	await _images(75)
	_verifier(_punitions.is_empty() and _p.conduit(_c()) and _joueur.global_position.y > bas,
		"au dash, on s'en sort (+%.0f m)" % (_joueur.global_position.y - bas))
	# Il tire plus fort après chaque oursin, et sur celui qui ralentit ou incante.
	await _ouvrir(true, 2)
	await _images(60)
	var vite: float = _p.force_d_aspiration(_c())
	_c().elan *= 0.2
	var lent: float = _p.force_d_aspiration(_c())
	_c().placer(0, 10.0)
	_p.avales = 2
	var apres: float = _p.force_d_aspiration(_c())
	_verifier(vite > 0.0 and lent > 1.5 * vite and apres > 1.4 * vite,
		"il tire à %.1f m/s, %.1f si l'on ralentit, %.1f après deux oursins" % [vite, lent, apres])
	# Première phase : gueule fermée, rien ; ouverte, celui qui traîne est aspiré.
	await _ouvrir()
	await _images(1)
	_verifier(_p.force_d_aspiration(_c()) == 0.0, "gueule fermée, il n'aspire pas")
	await _jusqu_a(func() -> bool: return _p.kraken.yeux_allumes, 12.0)
	t = await _jusqu_a(func() -> bool: return _p.kraken.gueule_ouverte, 12.0)
	_verifier(absf(t - 2.5) < 0.1, "ses yeux s'allument 2,5 s avant (%.2f s)" % t)
	_joueur.global_position = LIEU + Vector3(36.0, 12.0, 0.0)
	_c().branche = -1
	_c().elan = Vector3.ZERO
	await _images(60)
	var loin := _joueur.global_position.distance_to(_p.kraken.global_position)
	await _images(60)
	var gagne := loin - _joueur.global_position.distance_to(_p.kraken.global_position)
	_verifier(gagne > 4.0 and _p.kraken.gueule_ouverte, "gueule ouverte, hors des courants : tiré de %.0f m en une seconde" % gagne)
	_verifier(_geste("dash"), "le dash part")
	await _images(75)
	_verifier(_punitions.is_empty() and _c().branche >= 0, "le dash ramène dans un courant")


func _obstacles() -> void:
	print("\n-- Les obstacles --")
	# L'allure pleine dépend du courant : celui-ci (9) est un courant mince, il porte moins vite.
	var pleine := func() -> float: return float(_c().reglages["vitesse_courant"]) * _p.reseau.facteur(maxi(_c().branche, 0)) - 1.0
	for sorte: String in ["jaune", "rouge"]:
		for bien in [true, false]:
			await _ouvrir()
			_c().placer(9, 20.0)
			_p.obstacles.poser(_c(), sorte, 9, 60.0)
			var pv: int = _joueur.get_node("StatsVitales").pv_courants
			var reste: float = 12.0 if sorte == "jaune" else 9.0
			await _jusqu_a(func() -> bool: return _c().distance > 60.0 - reste, 4.0)
			if bien:
				_geste("blocage" if sorte == "jaune" else "dash")
			await _jusqu_a(func() -> bool: return _p.obstacles.liste.is_empty(), 3.0)
			var allure: float = _c().elan.length()
			var perdu: float = float(pv - _joueur.get_node("StatsVitales").pv_courants) / _joueur.get_node("StatsVitales").pv_max
			if bien:
				_verifier(allure > pleine.call() and perdu <= 0.0 and _note("obstacle jaune paré" if sorte == "jaune" else "obstacle rouge traversé"),
					"%s, le bon geste : il éclate, on garde son allure (%.0f m/s)" % [sorte, allure])
				continue
			# 15 %, le prix d'une erreur mineure contre les boss.
			_verifier(allure < 13.0 and absf(perdu - 0.15) < 0.03 and _note("obstacle %s heurté" % sorte),
				"%s, sans rien faire : %.0f m/s et %.0f %% de vie en moins" % [sorte, allure, 100.0 * perdu])
			await _images(100)
			_verifier(_c().branche >= 0 and _c().elan.length() > pleine.call(),
				"et l'on repart (%.0f m/s, courant %d)" % [_c().elan.length(), _c().branche])
	await _ouvrir()
	_c().placer(9, 20.0)
	_p.obstacles.poser(_c(), "jaune", 9, 60.0)
	await _jusqu_a(func() -> bool: return _c().distance > 51.0, 4.0)
	_geste("dash")
	await _jusqu_a(func() -> bool: return _p.obstacles.liste.is_empty(), 3.0)
	_verifier(_note("obstacle jaune heurté"), "chacun son geste : un dash ne passe pas un jaune")
	# Une arme à deux mains le pare aussi, contre une petite part des 15 %.
	var heros: Personnage = root.get_node("Joueur").personnage
	var arme: String = heros.equipement.obtenir("arme")
	var bouclier: String = heros.equipement.retirer_objet("bouclier")
	heros.equipement.equiper_objet("arme", "epee_deux_mains")
	await _ouvrir()
	_c().placer(9, 20.0)
	_p.obstacles.poser(_c(), "jaune", 9, 60.0)
	await _jusqu_a(func() -> bool: return _c().distance > 48.0, 4.0)
	var avant: int = _joueur.get_node("StatsVitales").pv_courants
	_verifier(_geste("blocage"), "l'épée à deux mains se met en garde")
	await _jusqu_a(func() -> bool: return _p.obstacles.liste.is_empty(), 3.0)
	var paye := float(avant - _joueur.get_node("StatsVitales").pv_courants) / heros.pv_max_sans_equipement()
	_verifier(_note("obstacle jaune paré") and paye > 0.0 and paye < 0.03, "elle pare un jaune, pour %.1f %% de vie" % (100.0 * paye))
	heros.equipement.equiper_objet("arme", arme)
	if bouclier != "":
		heros.equipement.equiper_objet("bouclier", bouclier)


# Le hasard reste juste. Un joueur parfait, à l'allure des courants, prend n'importe
# quelle route : à chaque obstacle, son geste doit être prêt.
func _tirages() -> void:
	print("\n-- Cent tirages --")
	const PAS := 1.0 / 20.0
	var gestes := {"rouge": "dash", "jaune": "blocage"}
	var nombre := 0
	var impossibles := []
	var vus_tard := 0
	var meme_place := 0
	var trop := 0
	var en_route := 0
	var sur_la_route := 0
	var jaunes := INF
	var trop_vite := 0
	for tirage in 6:
		await _ouvrir(false, tirage % 3)
		_p.set_physics_process(false)
		_p.coups.tout_effacer()
		_p.obstacles.tout_effacer()
		_p.hasard.seed = 100 + tirage
		var des := RandomNumberGenerator.new()
		des.seed = tirage
		var c := _c()
		var combat := _joueur.get_node("CombatJoueur")
		combat.set_physics_process(false)
		combat.set_process(false)
		combat._recharges = {"dash": 0.0, "blocage": 0.0}
		var delais := {}
		for geste: String in ["dash", "blocage"]:
			delais[geste] = _p.obstacles.recharge_s(_joueur, geste) - float(_p.fiche["obstacles"]["marge_s"])
		var t := 0.0
		var passes := []
		var avant := [-1, 0.0]
		var dernier_jaune := -INF
		var connu: Object = null
		while t < 130.0:
			t += PAS
			var allure: float = float(c.reglages["vitesse_courant"]) * _p.reseau.facteur(c.branche)
			c.distance += allure * PAS
			if c.distance >= _p.reseau.longueur(c.branche):
				c.distance -= _p.reseau.longueur(c.branche)
				var suite: Array = _p.reseau.suivantes(c.branche).filter(func(i: int) -> bool:
					return not _p.reseau.au_fond(i))
				c.branche = suite[des.randi() % suite.size()]
			_joueur.global_position = _p.reseau.to_global(_p.reseau.point(c.branche, c.distance)) - Vector3.UP * 0.9
			for geste: String in gestes.values():
				combat._recharges[geste] = maxf(combat._recharges[geste] - PAS, 0.0)
			# Arrivé sur l'obstacle, il fait le geste.
			for obstacle in _p.obstacles.liste:
				if obstacle.branche == c.branche and c.distance + allure * PAS >= obstacle.distance - 1.5:
					var geste: String = gestes[obstacle.sorte]
					if combat._recharges[geste] > 0.0:
						impossibles.append("%s, phase %d" % [obstacle.sorte, _p.phase + 1])
					combat._recharges[geste] = delais[geste]
					if obstacle.sorte == "jaune":
						jaunes = minf(jaunes, t - dernier_jaune)
						dernier_jaune = t
					_p.obstacles._retirer(obstacle, false)
					if passes.filter(func(quand: float) -> bool: return t - quand < 9.0).size() >= 3:
						trop += 1
					passes.append(t)
					break
			_p.obstacles.avancer(PAS, [c])
			var ici: Object = null if _p.obstacles.liste.is_empty() else _p.obstacles.liste[0]
			if ici != null and ici != connu:
				nombre += 1
				if _p.reseau.branches[c.branche].force == 1.0:
					en_route += 1
					sur_la_route += int(_p.reseau.branches[ici.branche].force == 1.0)
				if ici.branche == avant[0] and absf(ici.distance - avant[1]) < 20.0:
					meme_place += 1
				avant = [ici.branche, ici.distance]
				var dans := INF
				for route: Array in _p.obstacles.routes(c, 6.0):
					for etape: Array in route:
						if etape[0] == ici.branche:
							dans = minf(dans, etape[1] + _p.obstacles.duree(c, ici.branche, ici.distance))
				if dans < 2.4:
					vus_tard += 1
			connu = ici
		combat.set_physics_process(true)
		combat.set_process(true)
		combat._recharges.clear()
	_verifier(nombre >= 100, "%d obstacles tirés au hasard, dans les trois phases" % nombre)
	_verifier(impossibles.is_empty(), "le geste est toujours prêt : aucun obstacle impossible %s" % [impossibles])
	_verifier(jaunes >= 5.0, "jamais deux jaunes à moins de 5 s (%.1f s)" % jaunes)
	_verifier(vus_tard == 0, "chacun se voit au moins 2,4 s avant (%d trop tard)" % vus_tard)
	_verifier(meme_place == 0, "jamais deux fois de suite au même endroit (%d)" % meme_place)
	_verifier(trop == 0, "jamais plus de trois à passer par tour (%d)" % trop)
	# Compté quand il est lui-même dans un courant fort : ici il choisit ses routes au hasard,
	# et d'un long courant mince on n'atteint aucun courant fort à temps.
	_verifier(en_route >= 40 and sur_la_route * 2 >= en_route,
		"le plus souvent dans les courants forts (%d sur %d)" % [sur_la_route, en_route])


func _erreurs() -> void:
	print("\n-- Les erreurs --")
	await _ouvrir()
	var stats := _joueur.get_node("StatsVitales")
	var pv: int = stats.pv_courants
	_c().placer(_but(), 2.0)
	await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 6.0)
	_verifier(_punitions == [["eau", "avale", true]], "entrer dans la gueule : avalé, recraché, au prix fort %s" % [_punitions])
	_verifier(absf(float(pv - stats.pv_courants) / stats.pv_max - 0.25) < 0.02, "25 % de vie")
	var t := await _jusqu_a(func() -> bool: return _p.conduit(_c()), 8.0)
	_verifier(absf(t - 5.0) < 0.3 and _c().branche == int(_p.fiche["depart"]["branche"]), "ramené au départ en 5 s (%.1f s)" % t)


func _coups() -> void:
	print("\n-- Les coups --")
	await _ouvrir()
	var nombre: int = _p.find_children("*", "Skeleton3D", true, false).size()
	_verifier(_p.coups.balayer(_c()), "une de ses tentacules part")
	_verifier(_p.find_children("*", "Skeleton3D", true, false).size() == nombre
		and _p.coups.en_cours[0].bras in _p.kraken._tentacules, "c'est une des siennes : rien n'apparaît")
	var bras: Node3D = _p.coups.en_cours[0].bras
	await _images(100)
	# Vue du joueur, pas de son attache : chaque corps attache ses bras à sa hauteur.
	var leve: float = bras.bout().y - _joueur.global_position.y
	_verifier(leve > 4.0, "elle se lève : son bout est %.1f m au-dessus du joueur" % leve)
	var t := 100.0 / 60.0 + await _jusqu_a(func() -> bool: return not _punitions.is_empty(), 5.0)
	var peau: float = bras.distance(_joueur.global_position + Vector3.UP * 0.9)
	_verifier(_punitions == [["air", "tentacule", false]] and absf(t - 2.5) < 0.2 and peau < 1.5,
		"rouge, sans rien changer : touché après %.2f s, petite erreur ; sa peau est à %.1f m" % [t, peau])
	_verifier(_p.conduit(_c()), "et on reste dans la boule")
	await _ouvrir()
	_c().placer(3, 20.0)
	_p.coups.balayer(_c())
	await _images(30)
	Input.action_press(_cote(3, 6))
	await _images(60 * 3)
	Input.action_release(_cote(3, 6))
	_verifier(_punitions.is_empty(), "rouge : changer de route l'évite")
	await _ouvrir()
	_p.coups.balayer(_c())
	await _jusqu_a(func() -> bool: return _p.coups.en_cours[0].restant < 0.3, 5.0)
	_geste("dash")
	await _images(60)
	_verifier(_punitions.is_empty(), "rouge : dasher au travers aussi")
	await _ouvrir()
	_p.coups.etreindre(_c())
	bras = _p.coups.en_cours[0].bras
	await _jusqu_a(func() -> bool: return bras.restant() < 0.1, 5.0)
	_verifier(bras.distance(_joueur.global_position + Vector3.UP * 0.9) < 2.5,
		"jaune : elle s'enroule autour du joueur (à %.1f m)" % bras.distance(_joueur.global_position + Vector3.UP * 0.9))
	await _images(60)
	_verifier(_punitions == [["air", "etreinte", false]], "jaune, sans bouclier : attrapé")
	await _ouvrir()
	_p.coups.etreindre(_c())
	await _jusqu_a(func() -> bool: return _p.coups.en_cours[0].restant < 0.4, 5.0)
	_verifier(_geste("blocage"), "le bouclier se lève")
	await _images(40)
	_verifier(_punitions.is_empty(), "jaune : le bouclier l'arrête")
	# Le journal de combat apprend chaque attaque, sous le nom que lui donne la punition.
	await _ouvrir()
	var debug := root.get_node("Debug")
	var avant: Node = debug.module("sorts")
	var ecoute := Ecoute.new()
	debug._modules["sorts"] = ecoute
	_p.coups.balayer(_c())
	_p.coups.etreindre(_c())
	debug._modules["sorts"] = avant
	_verifier(ecoute.vues == ["air/tentacule en 3.0 s", "air/etreinte en 3.0 s"], "au journal : %s" % [ecoute.vues])
	ecoute.free()
	# Hors de portée, pas de coup. Ça ne dure jamais longtemps.
	for phase in [0, 2]:
		await _ouvrir(true, phase)
		var tranquille := []
		for i in _p.reseau.branches.size():
			var loin := 0.0
			for m in range(0, int(_p.reseau.longueur(i)), 2):
				if _p.kraken.tentacule_pour(_p.reseau.to_global(_p.reseau.point(i, m))) == null:
					loin += 2.0 / (_p.oursins.vitesse_courant * _p.reseau.facteur(i))
			if loin > 0.0:
				tranquille.append([i, snappedf(loin, 0.1)])
		print("  MESURE phase %d, courants hors de portée [courant, secondes] : %s" % [phase + 1, tranquille])
		_verifier(tranquille.all(func(e: Array) -> bool: return e[1] < 3.0), "phase %d : aucun endroit à l'abri plus de 3 s" % (phase + 1))
	# Le vrai rythme, joueur passif, dans la première et la dernière phase.
	for phase in [0, 2]:
		await _ouvrir(false, phase)
		_p.punitions.commencee.connect(func(_j, _e, _r, _m) -> void: _joueur.get_node("StatsVitales").soigner(100000))
		var jaunes: Array = []
		var rouges := 0
		var connus := []
		for i in 60 * 40:
			await physics_frame
			for coup in _p.coups.en_cours:
				if not coup in connus:
					connus.append(coup)
					if coup.sorte == "etreinte":
						jaunes.append(i / 60.0)
					else:
						rouges += 1
		var ecart := INF
		for n in range(1, jaunes.size()):
			ecart = minf(ecart, jaunes[n] - jaunes[n - 1])
		print("  MESURE phase %d, 40 s passif : %d rouges, %d jaunes, %d punitions %s" % [
			phase, rouges, jaunes.size(), _punitions.size(), _punitions])
		_verifier(rouges >= 2 and jaunes.size() >= 1 and ecart >= 5.0, "jamais deux jaunes à moins de 5 s (%.1f s)" % ecart)


func _silence() -> void:
	print("\n-- Le silence --")
	await _ouvrir()
	_c().placer(1, 30.0)  # là où l'on est quand on vient de pousser le troisième
	for n in 3:
		_donner_un_oursin()
	_verifier(_p.etat == _p.Etat.SILENCE and absf(_part() - 0.7) < 0.001, "trois oursins : silence, 70 % de vie")
	_verifier(_p.kraken.cible.touchable, "on peut le frapper")
	_verifier(_p._barre.visible, "sa barre de vie se voit")
	_joueur.get_node("Ciblage").choisir(_p.kraken.cible)
	await _images(2)
	_verifier(not _p._barre.visible, "et s'efface quand le cadre de cible la montre déjà")
	_joueur.get_node("Ciblage").choisir(null)
	Input.action_press("avancer")
	_joueur.cap = atan2(-_joueur.global_position.x, -_joueur.global_position.z)
	var t := await _jusqu_a(func() -> bool:
		return _p.kraken.cible.distance_bord(_joueur.global_position) < 2.5, 8.0)
	Input.action_release("avancer")
	print("  MESURE : %.1f s de nage jusqu'à lui" % t)
	_verifier(t < 5.0, "on a le temps d'y aller")
	var avant := _pv()
	_p.kraken.cible.subir_degats(10)
	_verifier(_pv() == avant - 10, "les coups portent")
	t = await _jusqu_a(func() -> bool: return _p.etat != _p.Etat.SILENCE, 12.0)
	_verifier(_p.phase == 0 and _p.voulus == 1 and _pv() == avant - 10,
		"raté : même phase, un seul oursin à donner, rien n'est rendu")
	_donner_un_oursin()
	await _images(60)  # le temps d'être reposé dans un courant
	_verifier(_p.etat == _p.Etat.SILENCE and _pv() == avant - 10, "il rouvre le silence sans enlever de vie")
	_p.kraken.cible.subir_degats(1000000)
	await _images(2)
	_verifier(_p.phase == 1 and absf(_part() - 2.0 / 3.0) < 0.001, "réussi : phase suivante, à 67 %")
	_verifier(not _p.kraken.cible.touchable, "de nouveau intouchable")
	await _ouvrir()
	_p._punir_et_sortir(_c(), "avale")
	for n in 3:
		_donner_un_oursin()
	_verifier(_p.etat == _p.Etat.CONDUITE, "il ne se tait pas pendant qu'on tombe")
	await _jusqu_a(func() -> bool: return _p.etat == _p.Etat.SILENCE, 8.0)
	_verifier(_p.etat == _p.Etat.SILENCE and _p.conduit(_c()), "mais dès qu'on est revenu")


# Le circuit : [départ, arrivée, sorte, force, longueur] pour chaque courant.
func _circuit() -> Array:
	return _p.reseau.branches.map(func(b: Object) -> Array: return [b.de, b.vers, b.sorte, b.force, b.normale.get_baked_length()])


func _encre() -> void:
	print("\n-- L'encre --")
	await _ouvrir(true, 0)
	var clair := _circuit()
	var reseau: Node3D = _p.reseau
	for n in 3:
		_donner_un_oursin()
	_p.kraken.cible.subir_degats(1000000)
	await _jusqu_a(func() -> bool: return _p.phase == 1 and _p.conduit(_c()), 5.0)
	_verifier(_p.reseau == reseau and _circuit() == clair, "le même circuit que dans la première phase, les mêmes courants vers la gueule")
	await _images(60 * 3)
	_verifier(_p.encre.noir < 0.1, "on voit encore clair pour retenir")
	await _jusqu_a(func() -> bool: return _p.encre.noir >= 1.0, 6.0)
	_verifier(_p.encre.noir >= 1.0, "puis le noir")
	await _images(60 * 12)
	_verifier(_circuit() == clair, "dans le noir, rien ne bouge")
	_verifier(_p.oursins.attend(0) and _p.oursins.attend(1), "et les oursins attendent à leur place : on sait où ils sont")
	_verifier(_p.encre._lueurs.size() > 3, "le joueur laisse une traînée de plancton")
	var loin := func() -> bool:
		for autre in _p.oursins.liste:
			if autre.branche >= 0 and autre.noeud.visible and autre.noeud.position.distance_to(
					_p.reseau.to_local(_joueur.global_position)) > 26.0:
				return false
		return true
	_verifier(loin.call(), "un oursin ne se voit qu'à 25 m")
	_p.encre.eclairer(1.0)
	await _images(5)
	_verifier(_p.encre.noir == 0.0, "la foudre éclaire tout")
	await _jusqu_a(func() -> bool: return _p.encre.noir >= 1.0, 4.0)
	_verifier(_p.encre.noir >= 1.0, "puis le noir revient")
	# D'un combat à l'autre, le circuit tourne dans un sens ou dans l'autre.
	_verifier(_p._dans_l_autre_sens(_p._dans_l_autre_sens(_p.fiche["plan"]))["branches"] == _p.fiche["plan"]["branches"],
		"le circuit en miroir a les mêmes courants")


func _tourbillon() -> void:
	print("\n-- Le tourbillon --")
	await _ouvrir(true, 2)
	await _images(60)
	var avant := _part()
	_suivre(0, 8.0)
	_toucher(0, "coup_rapide")
	await _images(30)
	_verifier(_p.conduit(_c()), "un coup trop court pour l'envoyer jusqu'à la gueule : on le suit")
	_suivre(0, 4.0)
	_joueur.get_node("CombatJoueur")._recharges["foudre"] = 3.0
	var bas: float = _joueur.global_position.y
	_toucher(0, "foudre")
	await _images(80)
	_verifier(_joueur.global_position.y > bas + 5.0, "le coup qui l'envoie dans la gueule fait remonter (+%.0f m)" % (_joueur.global_position.y - bas))
	await _jusqu_a(func() -> bool: return _p.avales == 1, 5.0)
	_verifier(_p.avales == 1 and absf(avant - _part() - 0.1) < 0.001, "il descend la spirale jusqu'à la gueule : 10 % de vie")
	_verifier(_c().reglages["vitesse_courant"] > 27.5, "les courants accélèrent")


func _fin() -> void:
	print("\n-- La fin --")
	await _ouvrir(true, 2)
	_p.kraken.perdre(0.667)
	for n in 3:
		_donner_un_oursin()
	_verifier(_p.etat == _p.Etat.SILENCE and _pv() > 0, "le dernier silence : c'est le joueur qui l'achève")
	_p.kraken.cible.subir_degats(1000000)
	await _images(5)
	_verifier(_vaincu == 1 and is_instance_valid(_p.autel), "vaincu : l'autel se découvre")
	_joueur.global_position = _p.autel.global_position + Vector3(20.0, 0.0, 0.0)
	await _images(60)
	_verifier(not _p.autel.toucher(_joueur) and _autels.is_empty(), "l'autel ne se touche pas de loin")
	_joueur.global_position = _p.autel.global_position + Vector3(1.5, 0.0, 0.0)
	_c().elan = Vector3.ZERO
	await _images(20)
	_verifier(_joueur.global_position.distance_to(_p.autel.global_position) < 3.0,
		"son corps ne repousse plus loin de l'autel (%.1f m)" % _joueur.global_position.distance_to(_p.autel.global_position))
	_p.autel.toucher(_joueur)
	await _images(10)
	_verifier(_autels == ["eau"], "touché : l'eau est acquise")


# Niveau 60, équipement complet violet. Rend l'arme en main. Une ancienne partie en charge
# un autre (test_ancienne_partie_eau.gd).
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


# Un joueur appliqué, à l'arc, tout en violet, joue avec les touches du début à l'autel.
func _combats() -> void:
	print("\n-- Des combats entiers, au pilote --")
	var joueur := root.get_node("Joueur")
	var arc := _equiper_le_heros(joueur)
	var personnage: Personnage = joueur.personnage
	var bonus := Bonus.new()
	_monde.add_child(bonus)
	bonus.suivre([_joueur])
	bonus.donner("air")
	var force := personnage.bonus_de_degats()
	var durees := []
	for graine: int in GRAINES:
		seed(graine)
		personnage.restaurer_tout()
		_joueur.get_node("CombatJoueur")._recharges.clear()
		await _ouvrir(false)
		_p.hasard.seed = graine
		var silences := [0]
		_p.silence_ouvert.connect(func() -> void: silences[0] += 1)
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
		_verifier(_autels == ["eau"], "combat %d : gagné en %.0f s, %d silences, %d oursins avalés, %d dépassés, erreurs %s" % [
			graine, duree, silences[0], _combien("oursin avalé"), _combien("oursin dépassé"),
			_punitions.map(func(e: Array) -> String: return e[1])])
	var moyenne: float = durees.reduce(func(a: float, b: float) -> float: return a + b) / durees.size()
	print("  MESURE : %.0f s en moyenne, de %.0f à %.0f s" % [moyenne, durees.min(), durees.max()])
	# Deux minutes visées : une mesure, pas une limite. Le pilote qui ne bute plus sur les
	# oursins prend son temps dans le courant ; seule la limite des 3 minutes compte.
	print("  MESURE : %+.0f s par rapport aux deux minutes visées" % (moyenne - 120.0))
	_verifier(durees.max() <= 180.0, "toujours moins de 3 minutes, le temps d'un passage")
	bonus.free()
	personnage.equipement.equiper_objet("arme", "epee")


func _combien(texte: String) -> int:
	return _journal.filter(func(ligne: String) -> bool: return texte in ligne).size()


# Au millième près : le bras de la caméra est rendu par soustraction.
func _pareil(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] is float and absf(a[i] - b[i]) > 0.001 or not a[i] is float and a[i] != b[i]:
			return false
	return true


func _rend_tout() -> void:
	print("\n-- Tout est rendu --")
	_fermer()
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _images(60)
	var rig := _joueur.get_node("CameraPivot")
	var camera: Camera3D = rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	var lire := func() -> Array: return [rig.vitesse_pivot_clavier, rig.vitesse_retour, camera.fov,
		camera.environment, _joueur.is_physics_processing(), rig.get_node("PitchPivot").position.y,
		rig.recul_ajoute, rig.get_node("PitchPivot/SpringArm3D").spring_length]
	var avant: Array = lire.call()
	await _ouvrir(false)
	await _images(60 * 3)
	_p.renvoyer()
	_verifier(_pareil(lire.call(), avant), "renvoyer() rend la marche et la caméra %s" % [[avant, lire.call()]])
	await _ouvrir(false)
	await _images(60 * 3)
	rig._zoomer(-1.0)
	_p.renvoyer()
	_verifier(absf(rig.get_node("PitchPivot/SpringArm3D").spring_length - (avant[-1] - 1.0)) < 0.001,
		"un cran de molette en conduisant reste un cran après")
	rig._zoomer(1.0)
	await _ouvrir(false, 1)
	await _images(60 * 3)
	_p.free()  # supprimée d'un coup
	await _images(2)
	_verifier(_pareil(lire.call(), avant), "la plateforme supprimée aussi")
	await _ouvrir(false)
	var stats := _joueur.get_node("StatsVitales")
	stats.blesser(ceili(stats.pv_max * 0.85))
	_p._punir_et_sortir(_c(), "avale")
	await _images(3)
	_verifier(not _joueur.get_node("CombatJoueur").est_vivant(), "15 % de vie, une erreur à 25 % : l'eau ne sauve pas")
	_verifier(_joueur.is_physics_processing() and _p._suivis.is_empty(), "mort : le joueur est rendu au jeu")
	_fermer()
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _jusqu_a(func() -> bool: return _joueur.get_node("CombatJoueur").est_vivant(), 20.0)


# Dans le vrai combat, on part pendant la conduite. « physics_frame » vient juste
# avant que la plateforme avance : c'est là que le jeu s'arrêtait net.
func _quitter_en_route() -> void:
	print("\n-- Partir en pleine conduite --")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var boss := CombatFinal.new()
	_monde.add_child(boss)
	await _images(5)
	boss.entrer()
	await _images(5)
	for vers in ["phase", "eau", "feu"]:
		await _conduire_dans(boss)
		await physics_frame
		var avant: PlateformeElement = boss.plateforme
		if vers == "phase":
			boss.aller_a_la_phase(3)
		else:
			boss.aller_a_la_plateforme(vers)
		var arretee: bool = not avant.en_cours and avant._suivis.is_empty()
		await _images(5)
		_verifier(arretee and not is_instance_valid(avant), "vers « %s » : le Kraken s'arrête tout de suite" % vers)
		if vers == "phase":
			_verifier(_joueur.is_physics_processing(), "revenu sur la dalle : on marche")
		elif vers == "eau":
			_verifier(not _joueur.is_physics_processing(), "revenu au Kraken : on conduit encore")
	await _conduire_dans(boss)
	await physics_frame
	_joueur.get_node("CombatJoueur").tuer(true)
	_verifier(boss.plateforme._suivis.is_empty(), "mort en conduisant : le joueur est rendu au jeu")
	await _jusqu_a(func() -> bool: return not boss.en_cours(), 20.0)
	await _jusqu_a(func() -> bool: return _joueur.get_node("CombatJoueur").est_vivant(), 20.0)
	_verifier(not boss.en_cours() and _joueur.is_physics_processing(), "le combat est fini, il marche")
	boss.entrer()
	await _conduire_dans(boss)
	await physics_frame
	boss.free()  # la carte se ferme : retour au menu, ou partie rechargée
	await _images(5)
	_verifier(_joueur.is_physics_processing(), "la carte se ferme en pleine conduite : rien ne casse")
	Catalogue.forcer_systeme("boss_final", false)


func _conduire_dans(boss: Node) -> void:
	root.get_node("Joueur").personnage.restaurer_tout()
	boss.aller_a_la_plateforme("eau")
	_p = boss.plateforme
	await _jusqu_a(func() -> bool: return _p.conduit(_c()), 5.0)
	await _images(60)


func _fantome() -> void:
	print("\n-- Le fantôme --")
	_joueur.get_node("StatsVitales").soigner(100000)
	_joueur.global_position = Vector3(0.0, 0.1, 0.0)
	await _images(30)
	var fantome: Fantome = load(FANTOME).instantiate()
	fantome.position = Vector3(0.0, 0.0, 20.0)
	_monde.add_child(fantome)
	var punitions := Punitions.pour(fantome)
	punitions.acquis = ["air", "eau"]
	var recues: Array = []
	punitions.commencee.connect(func(_j, esprit, erreur, majeure) -> void: recues.append([esprit, erreur, majeure]))
	fantome.attaquer(_joueur)
	var t := await _jusqu_a(func() -> bool: return not recues.is_empty(), 5.0)
	_verifier(recues == [["eau", "fantome_kraken", false]] and absf(t - 2.5) < 0.1,
		"la tentacule tombe 2,5 s après le cri (%.2f s) %s" % [t, recues])
	await _jusqu_a(func() -> bool: return not fantome.en_attaque(), 3.0)
	_verifier(not fantome.visible, "puis il disparaît")
	punitions.tout_lever()
	recues.clear()
	fantome.attaquer(_joueur)
	await _images(114)  # 1,9 s : la bande est fixée
	_joueur.global_position += Vector3(4.0, 0.0, 0.0)
	await _images(90)
	_verifier(recues.is_empty(), "un pas de côté l'évite")
	fantome.free()
