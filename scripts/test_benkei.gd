extends SceneTree
## =============================================================================
## test_benkei.gd — Benkei : ses coups, ses armes qui cassent, l'arme du héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_benkei.gd
## Après « -- », une ou plusieurs parties : ailleurs, reveil, attaques, choix, arme, essai, combat.
## Sans rien : tout, avec trois combats sans faute puis cinq où un geste sur cinq est raté.
## « -- combat 5 0.2 » : cinq combats, un geste raté sur cinq. « trace » : le détail.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Benkei := preload("res://scripts/mondes/benkei/benkei.gd")
const Pilote := preload("res://scripts/mondes/benkei/pilote_benkei.gd")
## Attaque -> le moment seul où elle se joue.
const OU := {"cercle": "lance", "trois_coups": "sabre", "masse": "masse", "hache": "hache", "taille": "hache", "saisie": "mains_nues", "pietine": "mains_nues"}

var _echecs := 0
var _heros: CharacterBody3D
var _pont: Node3D
var _benkei: Benkei
var _lignes: Array[String] = []
var _sauvegardait := false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Benkei ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var recus := OS.get_cmdline_user_args()
	var parties := ["ailleurs", "reveil", "attaques", "choix", "arme", "essai", "combat"]
	var veut := func(partie: String) -> bool:
		return partie in recus or not parties.any(func(p: String) -> bool: return p in recus)
	if veut.call("ailleurs"):
		await _rien_ailleurs()
	await _aller_au_pont()
	if _benkei == null:
		quit(1)
		return
	for partie: Array in [["reveil", _reveil], ["attaques", _attaques], ["choix", _choix], ["arme", _arme], ["essai", _essai]]:
		if veut.call(partie[0]):
			await partie[1].call()
	if veut.call("combat"):
		var nombres := Array(recus).filter(func(a: String) -> bool: return a.is_valid_float())
		if nombres.is_empty():
			await _combats(3, 0.0)
			await _combats(5, 0.2)
		else:
			await _combats(int(nombres[0]), float(nombres[1]) if nombres.size() > 1 else 0.0)
	await _repartir()
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	await _pas(10)
	_heros = current_scene.get_node("Player")


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _part_de_vie() -> float:
	return float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()


func _au_journal(cherche: String) -> bool:
	return _lignes.any(func(ligne: String) -> bool: return cherche in ligne)


func _placer(x: float, z: float) -> void:
	_heros.global_position = _pont.to_global(Vector3(x, _pont.tablier(x) + 0.1, z))
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()


# --- La carte de jeu et Jeanzantest ---------------------------------------------------

# À faire avant la carte d'essai : la liste des commandes survit au changement de carte.
func _rien_ailleurs() -> void:
	print("-- Les cartes du game designer")
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		var reponse := Commandes.executer("/benkei")
		_verifier(not "En route" in reponse, "%s : /benkei est refusé (%s)" % [carte, reponse])
		await _pas(90)
		var passage := current_scene.get_node_or_null(PassageMonde.NOM)
		_verifier(passage == null or not passage.ailleurs(), "%s : le héros n'a pas bougé de carte" % carte)
		_verifier(Benkei.a_l_arrivee == "", "%s : rien n'est retenu pour plus tard" % carte)


# --- Y aller, en revenir -------------------------------------------------------------

func _aller_au_pont() -> void:
	await _ouvrir("essai")
	var passage := PassageMonde.de(_heros)
	_sauvegardait = root.get_node("Sauvegarde").actif
	Commandes.executer("/monde pont_des_sabres")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 30.0)
	_pont = passage.monde
	_benkei = _pont.combat if _pont != null else null
	_verifier(_benkei != null, "Benkei attend sur le pont")


func _revenir_au_pont() -> void:
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde pont_des_sabres")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 30.0)
	_pont = passage.monde
	_benkei = _pont.combat


func _repartir() -> void:
	print("-- Le retour")
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde")
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0), "/monde ramène sur la carte")
	_verifier(root.get_node("Sauvegarde").actif == _sauvegardait, "la sauvegarde reprend comme avant")
	_verifier(_personnage().plancher_pv == 0, "le héros peut de nouveau mourir")


# --- Le réveil -------------------------------------------------------------------------

func _reveil() -> void:
	print("-- Le réveil")
	_verifier(_benkei.etat == Benkei.Etat.STATUE and _pont.retour_permis(), "c'est une statue, et l'on peut repartir")
	_verifier(_benkei.cible.hors_d_atteinte(), "elle ne se vise pas")
	_placer(-10.0, 0.0)
	_verifier(await _attendre(func() -> bool: return _benkei.etat == Benkei.Etat.REVEIL, 2.0), "le héros monte sur le pont : elle se retourne")
	_verifier(not _pont.retour_permis(), "le portail de retour est fermé")
	_verifier(_benkei.essai.en_essai and not root.get_node("Sauvegarde").actif, "le combat est un essai : rien ne se sauvegarde")
	_verifier(await _attendre(func() -> bool: return _benkei._semees, 4.0) and _benkei.armes.plantees.size() == 7, "il jette ses sept armes")
	await _pas(100)
	var hors_du_pont := _benkei.armes.plantees.keys().filter(func(nom: String) -> bool:
		var ou: Vector2 = _benkei.armes.ou(nom)
		return not _pont.sur_le_pont(ou.x, ou.y))
	_verifier(hors_du_pont.is_empty(), "elles sont toutes sur les planches")
	_verifier(await _attendre(func() -> bool: return _benkei.attaque == "cercle", 6.0), "son premier coup est le grand cercle")
	_verifier(await _attendre(func() -> bool: return _benkei.attaque == "", 3.0) and int(_benkei.compte.get("sabres fauchés", 0)) > 0,
		"il fauche les sabres du pont (%d)" % int(_benkei.compte.get("sabres fauchés", 0)))
	_verifier(not _benkei.armes.plantees.values().any(func(a: Dictionary) -> bool: return a["famille"] == "lance"), "et ses trois autres lances avec")
	_verifier(_au_journal("[benkei] la statue se réveille") and _au_journal("jette ses sept armes"), "le journal de partie le raconte")
	# Un bout du pont est fermé, et la rivière rend le héros.
	_placer(-15.0, 0.0)
	for i in 40:
		_heros.move_and_collide(Vector3(-0.1, 0.0, 0.0))
		await physics_frame
	_verifier(_pont.to_local(_heros.global_position).x > -16.4, "les lances ferment le bout du pont")
	_heros.global_position = _pont.to_global(Vector3(0.0, 0.2, 8.0))
	_verifier(await _attendre(func() -> bool: return _pont.sur_le_pont(_pont.to_local(_heros.global_position).x, _pont.to_local(_heros.global_position).z), 2.0),
		"tombé dans la rivière, il est remis sur les planches")


# --- Les attaques, une à une ----------------------------------------------------------

# D'abord le héros ne bouge pas : il doit être touché. Puis il répond comme il faut.
func _attaques() -> void:
	print("-- Les attaques")
	for nom: String in OU:
		var fiche: Dictionary = _benkei.reglages["attaques"][nom]
		var part := float(fiche["part"])
		var perdu := await _subir(nom, false)
		_verifier(perdu > 0.3 * part and perdu <= part + 0.01, "%s sans réagir : %.0f %% de la vie, jamais plus de %.0f" % [nom, perdu * 100.0, part * 100.0])
		perdu = await _subir(nom, true)
		_verifier(perdu < 0.02, "%s : il y a une sortie (%.0f %% perdus)" % [nom, perdu * 100.0])
	for reponse: String in ["rien", "parade", "ecart"]:
		await _preparer("lance", 2.5)
		_benkei._lancer_l_or(_heros)
		_personnage().restaurer_tout()
		var usure: float = _benkei.usure
		var fini := [false, false]
		_benkei.attaque_finie.connect(func(_n: String, _t: bool, paree: bool) -> void:
			fini[0] = true
			fini[1] = paree, CONNECT_ONE_SHOT)
		for i in 160:
			if fini[0]:
				break
			var reste := 1.21 - _benkei._temps if _benkei.etat == Benkei.Etat.ANNONCE else 0.0
			if reponse == "parade" and reste < 0.45:
				_heros.get_node("CombatJoueur").lancer("blocage")
			elif reponse == "ecart" and reste < 0.12 and _heros.get_node("CombatJoueur").recharge_restante("dash") == 0.0:
				_heros.cap = -PI / 2.0
				_heros.get_node("CombatJoueur").lancer("dash")
			await physics_frame
		var perdu := 1.0 - _part_de_vie()
		if reponse == "rien":
			_verifier(perdu > 0.04 and perdu <= 0.16, "coup doré sans réagir : %.0f %% de la vie" % (perdu * 100.0))
		else:
			_verifier(perdu < 0.02, "coup doré, %s : rien de perdu (%.0f %%)" % [reponse, perdu * 100.0])
		if reponse == "parade":
			_verifier(fini[1] and _benkei.vulnerable(), "paré, il est ouvert")
			_verifier(is_equal_approx(_benkei.usure - usure, float(_benkei.reglages["usure"]["pare"])), "et son arme s'use deux fois plus")
	await _la_vague()


func _la_vague() -> void:
	for saute: bool in [false, true]:
		await _preparer("masse", 6.0)
		_benkei._lancer("masse", _heros)
		_personnage().restaurer_tout()
		var passee := [false]
		await _attendre(func() -> bool: return is_instance_valid(_benkei._vague), 3.0)
		_benkei._vague.finie.connect(func() -> void: passee[0] = true)
		for i in 180:
			if passee[0]:
				break
			var ici: float = _pont.to_local(_heros.global_position).x
			if saute and _benkei._vague.en_route() and _heros.is_on_floor() and _benkei._vague.fronts().any(func(x: float) -> bool: return absf(x - ici) < 1.6):
				Pilote.sauter(_heros)
			await physics_frame
			if "trace" in OS.get_cmdline_user_args():
				print("    vague %s héros x %.2f haut %.2f, au sol %s, vitesse %.1f, vie %d %%" % [_benkei._vague.fronts() if is_instance_valid(_benkei._vague) else [], ici, _pont.to_local(_heros.global_position).y - _pont.tablier(ici), _heros.is_on_floor(), _heros.velocity.y, roundi(_part_de_vie() * 100.0)])
			Pilote.tout_relacher(_heros.is_on_floor())
		Pilote.tout_relacher()
		var perdu := 1.0 - _part_de_vie()
		_verifier(perdu < 0.02 if saute else perdu > 0.04 and perdu <= 0.16, "la vague de planches, %s : %.0f %%" % ["sautée" if saute else "prise", perdu * 100.0])


# Benkei à [param loin] mètres du héros, l'arme de [param seul] en main, sans rien lancer.
func _preparer(seul: String, loin: float) -> void:
	Pilote.tout_relacher()
	_benkei.commencer(seul)
	await _pas(2)
	_personnage().restaurer_tout()
	_placer(-4.0, 0.0)
	_heros.cap = PI / 2.0
	_benkei._ici = Vector2(-4.0 + loin, 0.0)
	_benkei._duree = INF
	_benkei._passer(Benkei.Etat.REPRISE)
	await _pas(130)  # le dash et le bouclier sont rechargés


# Lance l'attaque, rend la part de vie perdue. [param reagir] : le pilote répond.
func _subir(nom: String, reagir: bool) -> float:
	await _preparer(OU[nom], {"cercle": 2.7, "hache": 6.0, "saisie": 4.0}.get(nom, 2.4))
	var pilote: Pilote = Pilote.new(_heros, _benkei) if reagir else null
	var finie := [false]
	_benkei.attaque_finie.connect(func(_n: String, _t: bool, _p: bool) -> void: finie[0] = true, CONNECT_ONE_SHOT)
	_lignes.clear()
	_benkei._lancer(nom, _heros)
	var pire := 0.0
	for i in 420:
		if finie[0]:
			break
		if reagir:
			pilote.jouer(1.0 / 60.0)
		await physics_frame
		pire = maxf(pire, 1.0 - _part_de_vie())
	if reagir:
		pilote.finir()
	_verifier(finie[0], "%s se termine" % nom)
	_benkei._duree = INF
	return pire


# --- L'arme casse : on choisit la suivante -------------------------------------------------

func _choix() -> void:
	print("-- L'arme suivante")
	for cas: Array in [[-8.0, "masse"], [8.8, "hache"]]:
		await _casser_la_lance_en(cas[0])
		_verifier(await _attendre(func() -> bool: return _benkei.moment == 1 and _benkei.etat == Benkei.Etat.ECART, 8.0) and _benkei.famille == cas[1],
			"sa lance casse à x = %.0f : il prend la plus proche, %s" % [cas[0], _benkei.famille])
	# Au milieu de sabres plantés, loin de ses armes, il en prend un.
	await _casser_la_lance_en(3.0)
	_benkei.armes.vider()
	_verifier(await _attendre(func() -> bool: return _benkei.moment == 1 and _benkei.etat == Benkei.Etat.ECART, 8.0) and _benkei.famille == "sabre",
		"rien d'autre à portée : un sabre du pont")
	_verifier(_au_journal("son arme casse : lance") and _au_journal("il va prendre la plus proche"), "le journal de partie le dit")
	# Les trois armes suivantes ne sont jamais la même.
	var prises := ["lance", _benkei.famille]
	_benkei.usure = 100.0
	_benkei._cassee()
	await _attendre(func() -> bool: return _benkei.moment == 2 and _benkei.etat == Benkei.Etat.ECART or _benkei.moment == 3, 8.0)
	_verifier(_benkei.moment == 3 or not _benkei.famille in prises, "une famille cassée ne revient pas (%s)" % _benkei.famille)
	_benkei.commencer("sans_defense")
	await _pas(3)
	_verifier(_benkei.vulnerable() and _benkei.cible.facteur == 1.0, "plus rien à prendre : sans défense, les coups comptent en entier")
	var debut := _benkei._temps
	await _pas(400)
	_verifier(_benkei.vulnerable() and _benkei._temps > debut, "au bout de six secondes et demie, il l'est encore")


func _casser_la_lance_en(x: float) -> void:
	_benkei.commencer("")
	_benkei._semees = true
	_benkei.armes.semer(_benkei.corps, Vector3.ZERO, Vector2(100, 0), 0.0, 0.0)
	_benkei._entrer_dans(0)
	_placer(x - 3.0, 0.0)
	_benkei._ici = Vector2(x, 0.0)
	_benkei.usure = 100.0
	_verifier(_benkei._cassee(), "usée jusqu'au bout, elle casse")
	await _pas(1)


# --- L'arme du héros -----------------------------------------------------------------------

# Rien ne quitte l'équipement : quoi qu'il arrive, l'arme revient, et la partie la garde.
func _arme() -> void:
	print("-- L'arme du héros est toujours rendue")
	var joueur := root.get_node("Joueur")
	# L'épée est à lui avant le combat : ce qu'on reçoit pendant un essai ne se garde pas.
	await _repartir()
	joueur.inventaire.ajouter("epee", 1)
	joueur.equiper("arme", "epee")
	await _pas(5)
	await _revenir_au_pont()
	var portee: Dictionary = joueur.vers_dictionnaire().duplicate(true)
	_verifier(_arme_visible(), "le héros a une épée en main")
	for fin: String in ["parade", "sabre", "temps", "victoire", "defaite"]:
		await _se_la_faire_arracher()
		match fin:
			"parade":
				_benkei._lancer_l_or(_heros)
				for i in 160:
					if not _benkei.volee.tenue:
						break
					if _benkei._temps > 0.8:
						_heros.get_node("CombatJoueur").lancer("blocage")
					await physics_frame
			"sabre":
				_benkei.cible.lame_recue.emit()
			"temps":
				_benkei._volee_depuis = 1000.0
				_benkei._souffler()
				await _pas(3)
			"victoire":
				_benkei.cible.plancher = 0
				_benkei.cible.subir_degats(100000000)
			"defaite":
				_personnage().modifier_pv(-_personnage().obtenir_pv())
				await _pas(4)
		await _pas(2)
		_verifier(not _benkei.volee.tenue and _arme_visible(), "%s : elle est revenue dans sa main" % fin)
	_verifier(_au_journal("il arrache l'arme du héros") and _au_journal("le héros reprend son arme"), "le journal de partie le dit")
	# Pendant qu'il la tient : l'équipement, et ce qui s'enregistrerait, n'ont pas changé.
	await _se_la_faire_arracher()
	_verifier(joueur.vers_dictionnaire()["personnage"]["equipement"] == portee["personnage"]["equipement"], "dans sa main, elle est toujours dans l'équipement du héros")
	# La fuite.
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde")
	await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0)
	await _pas(5)
	_verifier(_arme_visible() and joueur.vers_dictionnaire()["personnage"]["equipement"] == portee["personnage"]["equipement"], "parti en pleine bataille, il a toujours son épée")
	# La carte se ferme, comme quand on quitte le jeu.
	Commandes.executer("/benkei mains_nues")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 30.0)
	_pont = passage.monde
	_benkei = _pont.combat
	await _pas(5)
	_verifier(_benkei.famille == "mains", "/benkei mains_nues mène droit à ce moment")
	await _se_la_faire_arracher()
	await _ouvrir("essai")
	_verifier(joueur.vers_dictionnaire()["personnage"]["equipement"] == portee["personnage"]["equipement"] and _arme_visible(), "carte fermée pendant qu'il la tient : l'épée est là")
	await _aller_au_pont()


func _se_la_faire_arracher() -> void:
	await _preparer("mains_nues", 4.0)
	_benkei._lancer("saisie", _heros)
	await _attendre(func() -> bool: return _benkei.volee.tenue, 3.0)
	_verifier(_benkei.volee.tenue and not _arme_visible() and _benkei.famille == "volee", "sa saisie attrape le héros : il lui arrache son arme")
	_benkei._clore()
	_benkei._duree = INF
	_benkei._passer(Benkei.Etat.REPRISE)
	await _pas(130)
	_personnage().restaurer_tout()


func _arme_visible() -> bool:
	var squelette: Node = _heros.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	var arme := squelette.get_node_or_null("Equipement_arme") as Node3D
	return arme != null and arme.visible


# --- L'essai ----------------------------------------------------------------------------

func _essai() -> void:
	print("-- Rien n'est perdu")
	_benkei.commencer("")
	await _pas(5)
	_benkei.cible.personnage.definir_pv(roundi(_benkei.cible.personnage.obtenir_pv_max() * 0.9))
	_personnage().modifier_pv(-_personnage().obtenir_pv())
	await _pas(5)
	_verifier(_heros.get_node("CombatJoueur").est_vivant() and _part_de_vie() == 1.0, "à bout de vie, le héros ne meurt pas : il est remis sur pied")
	_verifier(_benkei.cible.personnage.obtenir_pv() == _benkei.cible.personnage.obtenir_pv_max(), "et le combat recommence")
	_verifier(_pont.retour_permis() and _au_journal("le portail du retour se rouvre"), "tombé une fois, il n'est plus retenu : le portail du retour est rouvert, et c'est au journal")
	_verifier([-1, 1].all(func(bout: int) -> bool:
		return _pont.get_node("Pont/Barriere%d/Corps" % bout).collision_layer == 0), "les lances des deux bouts du pont sont baissées")
	var dehors: Vector3 = _pont.get_node("Arrivee").global_position
	_heros.global_position = dehors + Vector3.UP * 0.1
	_heros.velocity = Vector3.ZERO
	await _pas(30)
	_verifier(_heros.global_position.distance_to(dehors) < 1.5, "il quitte le pont, rien ne l'y ramène")
	_pont.chutes = 0
	# Le sabre arraché au pont, trois fois plus fort contre lui aussi.
	await _preparer("sans_defense", 2.0)
	_benkei._entrer_dans(3)
	await _pas(2)
	var lame: Node3D = _pont.lame_du_heros
	var coups := []
	for tenu: bool in [false, true]:
		lame.tenue = tenu
		lame._image = -1
		var avant: int = _benkei.cible.personnage.obtenir_pv()
		root.get_node("Debug").annoncer_coup("coup_rapide")
		_benkei.cible.subir_degats(10)
		coups.append(avant - _benkei.cible.personnage.obtenir_pv())
		await _pas(3)
	_verifier(coups == [10, 30], "un sabre du pont le blesse trois fois plus %s" % [coups])
	_verifier(not lame.tenue, "puis la lame casse")


# --- Le combat entier -----------------------------------------------------------------------

func _combats(combien: int, rate: float) -> void:
	print("-- Le combat : %d, %d %% de gestes ratés" % [combien, roundi(rate * 100.0)])
	var gagnes := 0
	var pire_coup := 0.0  # la plus grosse perte de vie en une image
	for k in combien:
		_personnage().restaurer_tout()
		_benkei.commencer("")
		_benkei.tirage.seed = k + 1
		_lignes.clear()
		var pilote := Pilote.new(_heros, _benkei)
		pilote.rate = rate
		pilote.hasard.seed = 100 + k
		var temps := [0.0]
		var plus_bas := 1.0
		var avant := 1.0
		var moments := []
		var armes := []
		var prises := {}
		var perdu := false
		var sur_moment := func(rang: int, arme: String) -> void:
			moments.append("%s à %d s (%d %%)" % [arme if arme != "" else "sans défense", roundi(temps[0]), roundi(_benkei._part_de_vie() * 100.0)])
			if rang < 3:
				armes.append(arme)
		var sur_coup := func(nom: String, touche: bool, _p: bool) -> void:
			if touche:
				prises[nom] = int(prises.get(nom, 0)) + 1
		_benkei.change_de_moment.connect(sur_moment)
		_benkei.attaque_finie.connect(sur_coup)
		while _benkei.est_vivant() and temps[0] < 420.0:
			pilote.jouer(1.0 / 60.0)
			await physics_frame
			temps[0] += 1.0 / 60.0
			plus_bas = minf(plus_bas, _part_de_vie())
			pire_coup = maxf(pire_coup, avant - _part_de_vie())
			avant = _part_de_vie()
			if _au_journal("le combat recommence (Benkei"):
				perdu = true
				break
			if "trace" in OS.get_cmdline_user_args() and fmod(temps[0], 0.5) < 1.0 / 60.0:
				print("    %.1f s %s %s %s lui %s héros %s, vie %d %%, lui %d %%, usure %.1f" % [temps[0], Benkei.Etat.keys()[_benkei.etat], _benkei.attaque, _benkei.famille,
					_benkei.ici().snapped(Vector2.ONE * 0.1), _benkei._plan(_heros).snapped(Vector2.ONE * 0.1), roundi(_part_de_vie() * 100.0), roundi(_benkei._part_de_vie() * 100.0), _benkei.usure])
		pilote.finir()
		_benkei.change_de_moment.disconnect(sur_moment)
		_benkei.attaque_finie.disconnect(sur_coup)
		var gagne := not _benkei.est_vivant()
		gagnes += 1 if gagne else 0
		print("  combat %d : %s en %d s, vie au plus bas %d %% ; %s ; il a pris %s ; %s" % [k + 1,
			"gagné" if gagne else "perdu" if perdu else "trop long", roundi(temps[0]), roundi(plus_bas * 100.0), ", ".join(moments), prises, _benkei.compte])
		_verifier(armes.size() == armes.reduce(func(vues: Array, a: String) -> Array: return vues if a in vues else vues + [a], []).size(),
			"aucune arme ne sert deux fois (%s)" % ", ".join(armes))
		if gagne:
			_verifier(_pont.retour_permis() and _benkei.corps.geste == "debout", "vaincu, il reste debout et le retour s'ouvre")
	print("  %d combat(s) gagné(s) sur %d" % [gagnes, combien])
	_verifier(pire_coup < 0.27, "aucune mort en un coup : au pire %.0f %% de la vie d'un coup" % (pire_coup * 100.0))
	if rate == 0.0:
		_verifier(gagnes == combien, "le pilote appliqué gagne %d fois sur %d" % [gagnes, combien])
