extends SceneTree
## =============================================================================
## test_talos.gd — Talos, le géant de bronze du parvis : un combat mené par un pilote
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talos.gd
## À vitesse réelle, comme un joueur. Après « -- » : ailleurs, eveil, attaques, combat, battu.
## « -- combat 3 0.2 » : trois combats, un geste raté sur cinq. « trace » : le détail.
## Sans rien : tout, avec un combat sans faute.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Talos := preload("res://scripts/mondes/talos/talos.gd")
const Pilote := preload("res://scripts/mondes/talos/pilote_talos.gd")

var _echecs := 0
var _heros: CharacterBody3D
var _lieu: Node3D
var _talos: Talos
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Talos ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var recus := OS.get_cmdline_user_args()
	var parties := ["ailleurs", "eveil", "attaques", "combat", "battu"]
	var veut := func(partie: String) -> bool:
		return partie in recus or not parties.any(func(p: String) -> bool: return p in recus)
	await _ouvrir_l_essai()
	if veut.call("ailleurs"):
		_rien_ailleurs()
	await _aller_au_labyrinthe()
	if veut.call("eveil"):
		await _eveil()
	if veut.call("attaques"):
		await _attaques()
	if veut.call("combat"):
		var nombres := Array(recus).filter(func(a: String) -> bool: return a.is_valid_float())
		await _combats(int(nombres[0]) if not nombres.is_empty() else 1, float(nombres[1]) if nombres.size() > 1 else 0.0)
	if veut.call("battu"):
		await _battu()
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


func _ouvrir_l_essai() -> void:
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	await _pas(10)
	_heros = current_scene.get_node("Player")


# La règle de vitesse : rien de Talos sur la carte d'essai tant qu'on n'est pas dans son monde.
func _rien_ailleurs() -> void:
	print("-- La carte d'essai")
	var chez_nous := root.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and str(n.get_script().resource_path).begins_with("res://scripts/mondes/talos/"))
	_verifier(chez_nous.is_empty(), "rien de Talos n'est posé hors de son monde (%d nœuds)" % chez_nous.size())


func _aller_au_labyrinthe() -> void:
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde labyrinthe")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 40.0)
	_lieu = passage.monde
	_talos = _lieu.combat if _lieu != null else null
	_verifier(_talos != null, "/monde labyrinthe mène au labyrinthe, et Talos y est")
	if _talos == null:
		quit(1)


func _repartir() -> void:
	print("-- Le retour")
	Pilote.tout_relacher()
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde")
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 15.0), "/monde ramène sur la carte")
	_verifier(root.get_node("Joueur").personnage.plancher_pv == 0, "le héros peut de nouveau mourir")


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _placer(ou: Vector2) -> void:
	_heros.global_position = _lieu.to_global(Vector3(ou.x, _lieu.hauteur(ou.x, ou.y) + 0.1, ou.y))
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()


func _part_de_vie() -> float:
	return float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()


func _journal(texte: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return texte in l)


# --- Les deux colonnes ---------------------------------------------------------------

func _eveil() -> void:
	print("-- L'éveil")
	_verifier(_talos.etat == Talos.Etat.ATTEND and _lieu.retour_permis(), "il attend, immobile ; le portail du retour est ouvert")
	_verifier(_talos.corps.complet(), "sa forme provisoire est faite des pièces du labyrinthe")
	_placer(Vector2(0.0, -66.0))
	_verifier(await _attendre(func() -> bool: return _talos.etat == Talos.Etat.MARCHE, 8.0), "le héros sur le parvis : il s'éveille")
	_verifier(not _lieu.retour_permis(), "le portail du retour s'éteint pendant le combat")
	var grand: float = _talos.corps.hauteur_totale() - _lieu.to_global(Vector3(0.0, _lieu.hauteur(0.0, -94.0), 0.0)).y
	_verifier(grand > 9.5 and grand < 13.0, "il est grand : %.1f m (environ 11)" % grand)
	_verifier(_journal("[talos] les deux colonnes étaient ses jambes"), "au journal : son éveil")
	_talos._jeter_un_rocher()
	var bloc: StandardMaterial3D = _talos._rocher.material_override
	_verifier(bloc != null and bloc.albedo_texture != null, "le bloc qu'il arrache est de la pierre du labyrinthe, pas tout blanc")
	_talos._jeter_le_rocher()


# --- Chaque attaque a sa réponse ------------------------------------------------------

# Chacune, seule : le héros qui reste là est touché ; celui qui fait le bon geste ne l'est pas.
func _attaques() -> void:
	print("-- Chaque attaque a sa réponse")
	for nom: String in ["ecrasement", "balayage", "rocher", "brulant", "main"]:
		var issues := []
		for repond: bool in [false, true]:
			_personnage().restaurer_tout()
			_talos.recommencer()
			await _pas(3)
			var ou: Vector2 = _talos.ici() + Vector2.from_angle(_talos._cap) * (17.0 if nom == "rocher" else 3.5)
			_placer(ou)
			await _pas(3)
			_talos._avant_coup = 99.0
			var fini := [null]
			var sur_fin := func(n: String, touche: bool, paree: bool) -> void:
				if n == nom:
					fini[0] = [touche, paree]
			_talos.attaque_finie.connect(sur_fin)
			var pilote := Pilote.new(_heros, _talos)
			pilote.frappe = false
			_talos._lancer(nom)
			await _attendre(func() -> bool:
				if repond:
					pilote.jouer(1.0 / 60.0)
				return fini[0] != null, 15.0)
			Pilote.tout_relacher()
			_talos.attaque_finie.disconnect(sur_fin)
			issues.append(fini[0])
		var reste_la: Variant = issues[0]
		var repond_bien: Variant = issues[1]
		_verifier(reste_la != null and reste_la[0] and repond_bien != null and not repond_bien[0],
			"%s : qui reste là est touché, qui répond ne l'est pas (%s, puis %s)" % [nom, reste_la, repond_bien])
	_personnage().restaurer_tout()


# --- Le combat --------------------------------------------------------------------

func _combats(combien: int, rate: float) -> void:
	print("-- Le combat : %d, %d %% de gestes ratés" % [combien, roundi(rate * 100.0)])
	var gagnes := 0
	var pire_coup := 0.0
	for k in combien:
		_personnage().restaurer_tout()
		_placer(Vector2(0.0, -78.0))
		_talos.recommencer()
		_talos.tirage.seed = k + 1
		_lignes.clear()
		var pilote := Pilote.new(_heros, _talos)
		pilote.rate = rate
		pilote.hasard.seed = 100 + k
		var temps := 0.0
		var plus_bas := 1.0
		var avant := 1.0
		var phases := []
		var prises := {}
		var duree := [0.0]  # la même, lue par sur_phase
		var sur_phase := func(n: int) -> void: phases.append("phase %d à %d s" % [n + 1, roundi(duree[0])])
		var sur_coup := func(nom: String, touche: bool, _p: bool) -> void:
			if touche:
				prises[nom] = int(prises.get(nom, 0)) + 1
		_talos.change_de_phase.connect(sur_phase)
		_talos.attaque_finie.connect(sur_coup)
		var reprises := 0
		while _talos.est_vivant() and temps < 360.0:
			pilote.jouer(1.0 / 60.0)
			await physics_frame
			temps += 1.0 / 60.0
			duree[0] = temps
			plus_bas = minf(plus_bas, _part_de_vie())
			pire_coup = maxf(pire_coup, avant - _part_de_vie())
			avant = _part_de_vie()
			if _lignes.filter(func(l: String) -> bool: return "le combat recommence" in l).size() > reprises:
				reprises += 1
				break
			if "trace" in OS.get_cmdline_user_args() and fmod(temps, 0.5) < 1.0 / 60.0:
				print("    %.1f s %s %s Talos %s héros %s, vie %d %%, lui %d %%, talon %d" % [temps, Talos.Etat.keys()[_talos.etat], _talos.attaque,
					_talos.ici().round(), _plan_heros().round(), roundi(_part_de_vie() * 100.0), roundi(_talos._part_de_vie() * 100.0), _talos.talon_ouvert])
		Pilote.tout_relacher()
		_talos.change_de_phase.disconnect(sur_phase)
		_talos.attaque_finie.disconnect(sur_coup)
		var gagne := not _talos.est_vivant()
		gagnes += 1 if gagne else 0
		print("  combat %d : %s en %d s, vie au plus bas %d %% ; %s ; il a touché %s ; %s" % [k + 1,
			"gagné" if gagne else "perdu", roundi(temps), roundi(plus_bas * 100.0), ", ".join(phases), prises, _talos.compte])
		if gagne:
			_verifier(temps > 80.0 and temps < 200.0, "rien d'adouci : le pilote le bat en %d s (deux minutes environ)" % roundi(temps))
			_verifier(_lieu.retour_permis(), "vaincu, il laisse le retour s'ouvrir")
			_verifier(_journal("[histoire] passage : talos"), "l'étape qui s'allumera plus tard est notée, éteinte (aucune quête ne l'attend)")
			_verifier(_journal("talon découvert") and _journal("le clou sort d'un cran") and _journal("[talos] vaincu"),
				"au journal : le talon, le clou, sa mort")
			_verifier(_journal("[effet]") and _journal("À découvert, %.1f s" % float(_talos.reglages["talon"]["genou_s"])),
				"tombé sur un genou : « À découvert » sous sa barre, le temps qu'il y reste")
	print("  %d combat(s) gagné(s) sur %d" % [gagnes, combien])
	_verifier(pire_coup < 0.3, "aucune mort d'un coup : au pire %.0f %% de la vie d'un coup" % (pire_coup * 100.0))
	_verifier(_talos.plus_courte_ouverture_s >= 2.4, "le talon reste découvert assez longtemps, à l'épée comme à l'arc : %.1f s au moins" % _talos.plus_courte_ouverture_s)
	if rate == 0.0:
		_verifier(gagnes == combien, "le pilote appliqué gagne %d fois sur %d" % [gagnes, combien])


func _plan_heros() -> Vector2:
	var p := _lieu.to_local(_heros.global_position)
	return Vector2(p.x, p.z)


# --- Battu : rien n'est perdu -----------------------------------------------------------

func _battu() -> void:
	print("-- Le héros battu")
	_personnage().restaurer_tout()
	var sac := JSON.stringify(root.get_node("Joueur").inventaire.vers_dictionnaire()) if root.get_node("Joueur").inventaire.has_method("vers_dictionnaire") else ""
	var or_avant: int = root.get_node("Joueur").personnage.get("or") if root.get_node("Joueur").personnage.get("or") != null else 0
	_placer(Vector2(0.0, -80.0))
	_talos.recommencer()
	_lignes.clear()
	var pilote := Pilote.new(_heros, _talos)
	pilote.frappe = false
	pilote.reaction = 99.0  # il ne répond à rien
	var repris := await _attendre(func() -> bool:
		pilote.jouer(1.0 / 60.0)
		return _journal("le combat recommence"), 150.0)
	Pilote.tout_relacher()
	_verifier(repris, "le héros à bout : le combat recommence")
	await _pas(5)
	_verifier(_personnage().obtenir_pv() == _personnage().obtenir_pv_max(), "il retrouve toute sa vie")
	_verifier(_talos._part_de_vie() == 1.0 and _talos.est_vivant(), "Talos aussi, à neuf")
	if sac != "":
		_verifier(JSON.stringify(root.get_node("Joueur").inventaire.vers_dictionnaire()) == sac, "rien ne manque au sac")
	var or_apres: int = root.get_node("Joueur").personnage.get("or") if root.get_node("Joueur").personnage.get("or") != null else 0
	_verifier(or_apres == or_avant, "ni à sa bourse")
	await _tomber_sortir_revenir()


# Tombé une fois, le héros n'est pas retenu : il part à pied par le portail, sans commande, et
# revient ; là, tout est comme à la première fois.
func _tomber_sortir_revenir() -> void:
	print("-- Tomber, sortir, revenir")
	_verifier(_talos.en_cours() and _lieu.chutes == 1 and _lieu.retour_permis(), "tombé une fois : le combat continue, le portail du retour est rouvert")
	_verifier(_journal("le portail du retour se rouvre"), "au journal : le portail se rouvre")
	await _pas(40)  # le portail relit la permission de temps en temps
	var passage := PassageMonde.de(_heros)
	_verifier(not passage.portail.verrouille, "et il se voit ouvert")
	var ici: Vector3 = passage.portail.global_position
	_heros.global_position = ici + Vector3(0.0, 0.1, 4.0)
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	await _pas(2)
	for i in 60 * 6:
		if passage._en_route or not passage.ailleurs():
			break
		_heros.global_position = _heros.global_position.move_toward(ici + Vector3.UP * 0.1, 0.12)
		await physics_frame
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 15.0), "il sort par le portail, sans commande, Talos encore debout")
	_verifier(_personnage().plancher_pv == 0 and _personnage().est_vivant(), "dehors, il est vivant et peut de nouveau mourir")
	await _aller_au_labyrinthe()
	_verifier(_talos.etat == Talos.Etat.ATTEND and _talos._part_de_vie() == 1.0 and _lieu.chutes == 0 and _lieu.retour_permis(),
		"revenu : Talos attend, entier, et le portail est ouvert tant qu'on ne le réveille pas")
	_placer(Vector2(0.0, -66.0))
	_verifier(await _attendre(func() -> bool: return _talos.etat == Talos.Etat.MARCHE, 8.0) and not _lieu.retour_permis(), "le combat reprend, le portail se referme")
