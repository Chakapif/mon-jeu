extends SceneTree
## =============================================================================
## test_garlon.gd — Garlon : ses traces, ses coups, et un duel mené par un pilote
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_garlon.gd
## Après « -- », une ou plusieurs parties : ailleurs, entree, attaques, cheval, sapin, essai, combat.
## « cheval » joue sa charge et sa lance, débranchées tant que le cheval n'est pas prêt.
## Sans rien : tout, avec trois duels sans faute puis cinq où un geste sur cinq est raté.
## « -- combat 5 0.2 » : cinq duels, un geste raté sur cinq. « trace » : le détail.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Garlon := preload("res://scripts/mondes/garlon/garlon.gd")
const Pilote := preload("res://scripts/mondes/garlon/pilote_garlon.gd")
const SANS_PARADE := ["charge", "ruee", "fauche"]

var _echecs := 0
var _heros: CharacterBody3D
var _lieu: Node3D
var _garlon: Garlon
var _lignes: Array[String] = []
var _sauvegardait := false
var _annonce := 0.0          # depuis quand l'annonce est là


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Garlon ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var recus := OS.get_cmdline_user_args()
	var parties := ["ailleurs", "entree", "attaques", "cheval", "sapin", "essai", "combat"]
	var veut := func(partie: String) -> bool:
		return partie in recus or not parties.any(func(p: String) -> bool: return p in recus)
	if veut.call("ailleurs"):
		await _rien_ailleurs()
	await _aller_a_la_clairiere()
	for partie: Array in [["entree", _entree], ["attaques", _attaques], ["cheval", _cheval], ["sapin", _sapin], ["essai", _essai]]:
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


# --- La carte de jeu et Jeanzantest ---------------------------------------------------

# À faire avant la carte d'essai : la liste des commandes survit au changement de carte.
func _rien_ailleurs() -> void:
	print("-- Les cartes du game designer")
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		# Jeanzantest hérite de la carte d'essai : la commande y est connue, mais éteinte.
		var reponse := Commandes.executer("/garlon")
		_verifier("inconnue" in reponse or "éteint" in reponse, "%s : /garlon est refusé (%s)" % [carte, reponse])
		await _pas(90)
		_verifier(current_scene.get_node_or_null(PassageMonde.NOM) == null, "%s : aucun passage, le héros n'a pas bougé de carte" % carte)


# --- Y aller, en revenir -------------------------------------------------------------

func _aller_a_la_clairiere() -> void:
	await _ouvrir("essai")
	var passage := PassageMonde.de(_heros)
	_sauvegardait = root.get_node("Sauvegarde").actif
	Commandes.executer("/garlon")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 30.0)
	_lieu = passage.monde
	_garlon = _lieu.combat if _lieu != null else null
	_verifier(_garlon != null, "/garlon mène à la clairière, et il y est")
	if _garlon == null:
		quit(1)


func _repartir() -> void:
	print("-- Le retour")
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde")
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0), "/monde ramène sur la carte")
	_verifier(root.get_node("Sauvegarde").actif == _sauvegardait, "la sauvegarde reprend comme avant")
	_verifier(root.get_node("Joueur").personnage.plancher_pv == 0, "le héros peut de nouveau mourir")


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _placer(ou: Vector2) -> void:
	_heros.global_position = _lieu.to_global(_lieu.sol(ou) + Vector3.UP * 0.1)
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()


# --- La première apparition ------------------------------------------------------------

func _entree() -> void:
	print("-- La première apparition")
	_verifier(_garlon.etat == Garlon.Etat.ENTREE and not _garlon.corps.vu, "il arrive, et on ne le voit pas")
	_verifier(not _lieu.retour_permis(), "le portail de retour est fermé")
	_verifier(await _attendre(func() -> bool: return _garlon.corps.vu, 8.0), "un sapin le couvre de neige : on le voit")
	_verifier(_lieu.traces.visibles() > 20, "ses pas ont marqué la neige (%d empreintes)" % _lieu.traces.visibles())
	_verifier(await _attendre(func() -> bool: return _garlon.etat == Garlon.Etat.RONDE and not _garlon.corps.vu, 4.0), "puis il disparaît, et le duel commence")
	_verifier(_garlon.cible.hors_d_atteinte(), "de loin, invisible, il ne se vise pas")
	_verifier(_lignes.any(func(l: String) -> bool: return "[garlon]" in l and "commence" in l), "le journal de partie le raconte")


# --- Les attaques, une à une ----------------------------------------------------------

# D'abord le héros ne bouge pas : il doit être touché. Puis il répond comme il faut.
func _attaques() -> void:
	print("-- Les attaques")
	await _eprouver([["fauche", 1], ["pique", 1], ["ruee", 1]])
	await _courir_tout_droit("ruee", 1)


func _cheval() -> void:
	print("-- À cheval (débranché dans le duel)")
	await _eprouver([["charge", 0], ["lance", 0]])
	await _courir_tout_droit("charge", 0)


func _eprouver(attaques: Array) -> void:
	for cas: Array in attaques:
		var nom: String = cas[0]
		var part := float(_garlon.reglages["attaques"][nom]["part"])
		_preparer(nom, cas[1])
		var perdu := await _subir(nom, func() -> void: pass)
		_verifier(perdu > 0.4 * part and perdu < 1.05 * part, "%s sans réagir : %.0f %% de la vie" % [nom, perdu * 100.0])
		for reponse: String in ["dash"] if nom in SANS_PARADE else ["parade", "dash"]:
			_preparer(nom, cas[1])
			await _pas(130)  # le dash et le bouclier sont rechargés
			_preparer(nom, cas[1])
			perdu = await _subir(nom, _repondre.bind(reponse, nom))
			_verifier(perdu < 0.03, "%s : %s sauve (%.0f %% perdus)" % [nom, reponse, perdu * 100.0])
			if reponse == "parade":
				_verifier(_garlon.vulnerable() and _garlon.corps.vu, "et il se découvre")


# Courir tout droit ne suffit pas : il vise là où l'on court.
func _courir_tout_droit(nom: String, phase: int) -> void:
	_preparer(nom, phase)
	var couru := await _subir(nom, func() -> void:
		_heros.cap = 0.5 * PI
		_heros.camera_rig.rotation.y = _heros.cap + PI
		Input.action_press("avancer"))
	_verifier(couru > 0.05, "courir tout droit ne sauve pas de la %s (%.0f %% perdus)" % [nom, couru * 100.0])


# Une réaction humaine : 0,28 s après l'annonce.
func _repondre(reponse: String, nom: String) -> void:
	if _garlon._effet == null:
		_annonce = 0.0
		return
	_annonce += 1.0 / 60.0
	var ecart := _garlon._plan(_heros) - _garlon.ici()
	var reste := ecart.length() / maxf(_garlon._vitesse, 1.0) if nom == "lance" else float(_garlon.reglages["attaques"][nom].get("annonce_s", 0.0)) - _garlon._temps
	if reponse == "parade":
		_regarder(-ecart)
		if reste < 0.5:
			_heros.get_node("CombatJoueur").lancer("blocage")
	elif nom in SANS_PARADE and _annonce > 0.28 or nom in ["lance", "pique"] and reste < (0.24 if nom == "lance" else 0.12):
		if _heros.get_node("CombatJoueur").recharge_restante("dash") == 0.0:
			_regarder(ecart if nom == "fauche" else ecart.orthogonal())
			_heros.get_node("CombatJoueur").lancer("dash")


func _regarder(sens: Vector2) -> void:
	_heros.cap = atan2(sens.x, sens.y)
	_heros.camera_rig.rotation.y = _heros.cap + PI


# Garlon prêt à lancer [param nom] sur le héros, loin de tout sapin.
func _preparer(nom: String, phase: int) -> void:
	Pilote.tout_relacher()
	_garlon.recommencer()
	_personnage().restaurer_tout()
	_placer(Vector2(-4.0, -4.0))
	_regarder(Vector2.UP)
	_garlon.phase = phase
	_garlon.etat = Garlon.Etat.REPRISE  # il attend l'ordre du test
	_garlon._duree = 1000.0
	_garlon._temps = 0.0
	_garlon.corps.posture = "pied" if phase > 0 else "monte"
	_garlon._ici = Vector2(-4.0, {"charge": 14.0, "lance": 14.0, "ruee": 8.0}.get(nom, 0.6))
	_garlon._cap = -PI / 2.0


# Lance l'attaque, joue [param geste] à chaque image, rend la part de vie perdue.
func _subir(nom: String, geste: Callable) -> float:
	var finie := [false]
	_annonce = 0.0
	_garlon.attaque_finie.connect(func(_n: String, _t: bool, _p: bool) -> void: finie[0] = true, CONNECT_ONE_SHOT)
	var avant := _part_de_vie()
	_lignes.clear()
	if nom in ["charge", "lance", "ruee"]:
		_garlon._lancer(nom)
		_garlon._passer(Garlon.Etat.CHARGE)
	else:
		_garlon._s_arreter(nom, _heros)
	_verifier(_garlon.attaque == nom, "%s commence" % nom)
	for i in 240:
		if finie[0]:
			break
		geste.call()
		await physics_frame
		Pilote.tout_relacher()
	_verifier(finie[0], "%s se termine" % nom)
	return avant - _part_de_vie()


func _part_de_vie() -> float:
	return float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()


# --- Le sapin ---------------------------------------------------------------------------

func _sapin() -> void:
	print("-- Le sapin")
	_garlon.recommencer()
	_personnage().restaurer_tout()
	var sapin: Node3D = _lieu.sapins[0]
	_placer(sapin.centre + Vector2(1.3, 1.2))
	_garlon._ici = sapin.centre + Vector2(1.0, -12.0)
	_garlon._cap = PI / 2.0
	_garlon._lancer("ruee")
	_garlon._passer(Garlon.Etat.CHARGE)
	_verifier(await _attendre(func() -> bool: return _garlon.vulnerable(), 3.0), "attiré le long d'un sapin, il est enseveli")
	_verifier(not sapin.charge, "le sapin a lâché sa neige")
	_verifier(not _garlon.cible.hors_d_atteinte() and _garlon.cible.facteur == 1.0, "on peut le viser, et les coups comptent en entier")
	var effets: Array = _garlon.barre.ligne_effets().en_cours()
	var sapin_s := float(_garlon.reglages["ouvertures"]["sapin_s"])
	_verifier(effets.size() == 1 and effets[0]["nom"] == "À découvert" and absf(float(effets[0]["reste"]) - sapin_s) < 0.2
		and _lignes.any(func(l: String) -> bool: return "[effet]" in l and "À découvert, %.1f s" % sapin_s in l),
		"sous sa barre et au journal : « À découvert », pour le temps de l'ouverture %s" % [effets])
	_placer(Vector2(20.0, 15.0))
	_verifier(await _attendre(func() -> bool: return not _garlon.corps.vu, 9.0), "la neige glisse, il disparaît de nouveau")
	_verifier(_garlon.barre.ligne_effets().en_cours().is_empty(), "et plus rien sous sa barre")
	_verifier(_heros.get_node("Ciblage").cible_actuelle() == null, "et plus personne ne l'a en cible")


# --- L'essai ----------------------------------------------------------------------------

func _essai() -> void:
	print("-- Rien n'est perdu")
	_garlon.recommencer()
	_verifier(_garlon.essai.en_essai and not root.get_node("Sauvegarde").actif, "le duel est un essai : rien ne se sauvegarde")
	_garlon.cible.personnage.definir_pv(roundi(_garlon.cible.personnage.obtenir_pv_max() * 0.8))
	_personnage().modifier_pv(-_personnage().obtenir_pv())
	await _pas(5)
	_verifier(_heros.get_node("CombatJoueur").est_vivant() and _part_de_vie() == 1.0, "à bout de vie, le héros ne meurt pas : il est remis sur pied")
	_verifier(_garlon.cible.personnage.obtenir_pv() == _garlon.cible.personnage.obtenir_pv_max(), "et le duel recommence")
	_verifier(_garlon.en_cours() and _lieu.retour_permis(), "tombé une fois, il n'est plus retenu : le portail du retour est rouvert")
	_verifier(_lignes.any(func(l: String) -> bool: return "le portail du retour se rouvre" in l), "au journal : le portail se rouvre")
	_lieu.chutes = 0


# --- Le duel --------------------------------------------------------------------------

func _combats(combien: int, rate: float) -> void:
	print("-- Le duel : %d, %d %% de gestes ratés" % [combien, roundi(rate * 100.0)])
	var gagnes := 0
	var pire_coup := 0.0  # la plus grosse perte de vie en une image
	for k in combien:
		_personnage().restaurer_tout()
		_placer(Vector2(0.0, 20.0))
		_garlon.recommencer()
		_garlon.tirage.seed = k + 1
		_lignes.clear()
		var pilote := Pilote.new(_heros, _garlon)
		pilote.rate = rate
		pilote.hasard.seed = 100 + k
		var temps := 0.0
		var duree := [0.0]  # la même, lue par sur_phase
		var plus_bas := 1.0
		var avant := 1.0
		var phases := []
		var prises := {}
		var reprises := 0
		var vu_s := 0.0
		var sur_phase := func(n: int) -> void: phases.append("phase %d à %d s" % [n + 1, roundi(duree[0])])
		var sur_coup := func(nom: String, touche: bool, _p: bool) -> void:
			if touche:
				prises[nom] = int(prises.get(nom, 0)) + 1
		_garlon.change_de_phase.connect(sur_phase)
		_garlon.attaque_finie.connect(sur_coup)
		while _garlon.est_vivant() and temps < 420.0:
			pilote.jouer(1.0 / 60.0)
			await physics_frame
			temps += 1.0 / 60.0
			duree[0] = temps
			vu_s += 1.0 / 60.0 if _garlon.corps.vu else 0.0
			plus_bas = minf(plus_bas, _part_de_vie())
			pire_coup = maxf(pire_coup, avant - _part_de_vie())
			avant = _part_de_vie()
			var tombes := _lignes.filter(func(l: String) -> bool: return "duel recommence" in l).size()
			if tombes > reprises:
				reprises = tombes
				break
			if "trace" in OS.get_cmdline_user_args() and fmod(temps, 0.5) < 1.0 / 60.0:
				print("    %.1f s %s %s Garlon %s héros %s à %.1f m, vie %d %%, lui %d %%, vu %s" % [temps, Garlon.Etat.keys()[_garlon.etat], _garlon.attaque,
					_garlon.ici().round(), _garlon._plan(_heros).round(), _garlon.ici().distance_to(_garlon._plan(_heros)), roundi(_part_de_vie() * 100.0), roundi(_garlon._part_de_vie() * 100.0), _garlon.corps.vu])
		Pilote.tout_relacher()
		_garlon.change_de_phase.disconnect(sur_phase)
		_garlon.attaque_finie.disconnect(sur_coup)
		var gagne := not _garlon.est_vivant()
		gagnes += 1 if gagne else 0
		print("  duel %d : %s en %d s, vie au plus bas %d %%, vu %d %% du temps ; %s ; il a pris %s ; %s" % [k + 1,
			"gagné" if gagne else "perdu", roundi(temps), roundi(plus_bas * 100.0), roundi(100.0 * vu_s / maxf(temps, 0.1)),
			", ".join(phases), prises, _garlon.compte])
		if gagne:
			_verifier(_lieu.retour_permis(), "vaincu, il laisse le retour s'ouvrir")
	print("  %d duel(s) gagné(s) sur %d" % [gagnes, combien])
	_verifier(pire_coup < 0.3, "aucune mort en un coup : au pire %.0f %% de la vie d'un coup" % (pire_coup * 100.0))
	if rate == 0.0:
		_verifier(gagnes == combien, "le pilote appliqué gagne %d fois sur %d" % [gagnes, combien])
