extends SceneTree
## =============================================================================
## test_sorts_joueur.gd — Boule de feu, foudre et barre à 6 cases
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts_joueur.gd
##
## Dans la vraie scène, avec de vraies touches. Code de sortie 1 si un test
## échoue. Les murs et les voisins sont placés par le test.

const Explosion := preload("res://scripts/explosion.gd")
const ANCIENNE_BARRE := ["coup_puissant", "coup_rapide", "dash", "lancer_poignards"]

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemis: Array = []
var _lecteur: AnimationPlayer
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des sorts du joueur ===")
	_tester_donnees()
	await _charger()
	for id in ["boule_de_feu", "foudre"]:
		var clip: String = Catalogue.obtenir_capacite(id)["animation"]
		_verifier(_lecteur.has_animation("combat/" + clip), "clip chargé sur le chevalier : %s" % clip)
	await _tester_barre()
	await _tester_boule_de_feu()
	await _tester_foudre()
	await _tester_murs()
	await _tester_hors_de_portee()
	await _tester_refus_et_recharge()
	await _tester_camps()
	await _tester_classe_a_4_cases()
	await _tester_ancienne_sauvegarde()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_donnees() -> void:
	var barre: Array = _personnage().sorts.obtenir_barre()
	_verifier(barre.size() == 6 and barre[4] == "boule_de_feu" and barre[5] == "foudre",
		"barre du MJ : %s" % [barre])
	_verifier(Personnage.new().sorts.obtenir_barre().size() == 4, "sans classe : 4 cases")
	for touche in [KEY_5, KEY_6]:
		var prise := []
		for action in InputMap.get_actions():
			if action.begins_with("ui_"):
				continue
			for evenement in InputMap.action_get_events(action):
				# Avec Alt, c'est une autre touche (barre d'objets).
				if evenement is InputEventKey and evenement.physical_keycode == touche and not evenement.alt_pressed:
					prise.append(action)
		_verifier(prise.is_empty(), "touche %s libre dans la table d'entrées %s" % [
			OS.get_keycode_string(touche), prise])


## Scène neuve. Les ennemis ne bougent pas ; ils sont tous renvoyés au loin,
## sauf ceux que le test place avec _placer().
func _charger() -> void:
	if _scene != null:
		_scene.free()
	_personnage().restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	# Sans la bulle : les squelettes écartés au loin doivent rester en scène.
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_lecteur = _joueur.get_node("AnimationPlayer")
	await _attendre(1.0)
	_ennemis = get_nodes_in_group("ennemis")
	for i in _ennemis.size():
		_ennemis[i].set_physics_process(false)
		_ennemis[i].global_position = _joueur.global_position + Vector3(80.0 + 3.0 * i, 0.0, 80.0)
	await _attendre(0.1)


## Place l'ennemi [param index] par rapport au joueur (-Z = devant).
func _placer(index: int, x: float, z: float) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _ennemis[index]
	ennemi.global_position = _joueur.global_position + Vector3(x, 0.0, z)
	return ennemi


## Mur de [param largeur] m, à [param z] devant le joueur, décalé de [param x].
func _mur(x: float, z: float, largeur := 6.0) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(largeur, 5.0, 0.2)
	forme.shape = boite
	corps.add_child(forme)
	_scene.add_child(corps)
	corps.global_position = _joueur.global_position + Vector3(x, 2.0, z)


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _case(index: int) -> EmplacementSort:
	return _scene.get_node("Hud").emplacements_sorts[index]


func _pv(ennemi: Node) -> int:
	return ennemi.personnage.obtenir_pv()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Temps de JEU (images physiques), indépendant de la vitesse de la machine.
func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


## Six cases à l'écran, sans recouvrir les boutons ni sortir de la fenêtre.
func _tester_barre() -> void:
	var hud := _scene.get_node("Hud")
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 768)]:
		root.size = taille
		await _attendre(0.2)
		var barre: Control = hud.get_node("Racine/BarreSorts")
		var rect := barre.get_global_rect()
		var ecran: Rect2 = hud.get_node("Racine").get_global_rect()
		var genes := []
		for enfant in hud.get_node("Racine").get_children():
			if enfant != barre and enfant is Control and enfant.visible \
					and enfant.mouse_filter != Control.MOUSE_FILTER_IGNORE \
					or String(enfant.name) == "BarreExperience":
				if enfant != barre and rect.intersects(enfant.get_global_rect()):
					genes.append(String(enfant.name))
		_verifier(hud.emplacements_sorts.size() == 6 and genes.is_empty() and ecran.encloses(rect),
			"fenêtre %s : 6 cases de x=%.0f à %.0f, rien de recouvert %s" % [
			taille, rect.position.x, rect.end.x, genes])
	root.size = Vector2i(1280, 720)
	await _attendre(0.2)
	_verifier(_case(4).etiquette_info.text == "30 mana" and _case(5).etiquette_info.text == "35 mana",
		"cases 5 et 6 : « %s », « %s »" % [_case(4).etiquette_info.text, _case(5).etiquette_info.text])


func _tester_boule_de_feu() -> void:
	await _charger()
	var capacite := Catalogue.obtenir_capacite("boule_de_feu")
	var cible := _placer(0, 0.0, -7.0)
	var voisin := _placer(1, 1.6, -7.0)
	var loin := _placer(2, 5.0, -7.0)
	await _attendre(0.1)
	var mana := _personnage().obtenir_mana()
	var avant := [_pv(cible), _pv(voisin), _pv(loin)]
	await _touche(KEY_5)
	var animation := _lecteur.current_animation
	await _attendre(capacite["delai_impact"] + 0.1)
	var en_vol := get_nodes_in_group("projectiles_joueur").size()
	var intact: bool = _pv(cible) == avant[0]
	await _attendre(7.0 / capacite["vitesse_projectile"] + 0.2)
	_verifier(animation == "combat/" + capacite["animation"] and en_vol == 1 and intact
		and _personnage().obtenir_mana() == mana - capacite["cout_mana"],
		"touche 5 : mana %d -> %d, %d boule en vol (%s)" % [
		mana, _personnage().obtenir_mana(), en_vol, animation])
	_verifier(_pv(cible) == avant[0] - capacite["degats"]
		and _pv(voisin) == avant[1] - capacite["degats_explosion"]
		and _pv(loin) == avant[2],
		"cible %d -> %d, voisin à 1,6 m %d -> %d, ennemi à 5 m %d -> %d" % [
		avant[0], _pv(cible), avant[1], _pv(voisin), avant[2], _pv(loin)])
	var apres := [_pv(cible), _pv(voisin)]
	await _attendre(3.0)
	_verifier([_pv(cible), _pv(voisin)] == apres, "aucun effet durable : PV inchangés 3 s après")


func _tester_foudre() -> void:
	await _charger()
	var capacite := Catalogue.obtenir_capacite("foudre")
	var cible := _placer(0, 1.0, -7.0)
	var voisin := _placer(1, 2.5, -7.5)
	await _attendre(0.1)
	var mana := _personnage().obtenir_mana()
	var avant := [_pv(cible), _pv(voisin)]
	await _touche(KEY_6)
	var animation := _lecteur.current_animation
	var intact: bool = _pv(cible) == avant[0]
	await _attendre(capacite["delai_impact"] + 0.05)
	_verifier(animation == "combat/" + capacite["animation"] and intact
		and get_nodes_in_group("projectiles_joueur").is_empty()
		and _personnage().obtenir_mana() == mana - capacite["cout_mana"]
		and _pv(cible) == avant[0] - capacite["degats"] and _pv(voisin) == avant[1],
		"touche 6 : mana %d -> %d, cible %d -> %d sans projectile, voisin %d -> %d (%s)" % [
		mana, _personnage().obtenir_mana(), avant[0], _pv(cible), avant[1], _pv(voisin), animation])


func _tester_murs() -> void:
	for code in [KEY_5, KEY_6]:
		await _charger()
		var cible := _placer(0, 0.0, -8.0)
		_mur(0.0, -5.0)
		await _attendre(0.1)
		var avant: int = _pv(cible)
		await _touche(code)
		await _attendre(1.8)
		_verifier(_pv(cible) == avant, "touche %s, ennemi derrière un mur : PV %d -> %d" % [
			OS.get_keycode_string(code), avant, _pv(cible)])

	# Le voisin est tout près du point d'impact, mais derrière une cloison.
	await _charger()
	var cible := _placer(0, 0.0, -7.0)
	var voisin := _placer(1, 1.6, -7.0)
	var cloison := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(0.2, 5.0, 3.0)
	forme.shape = boite
	cloison.add_child(forme)
	_scene.add_child(cloison)
	cloison.global_position = _joueur.global_position + Vector3(0.9, 2.0, -7.0)
	await _attendre(0.1)
	var avant := [_pv(cible), _pv(voisin)]
	await _touche(KEY_5)
	await _attendre(1.8)
	_verifier(_pv(cible) < avant[0] and _pv(voisin) == avant[1],
		"une cloison arrête l'explosion : cible %d -> %d, voisin abrité %d -> %d" % [
		avant[0], _pv(cible), avant[1], _pv(voisin)])


func _tester_hors_de_portee() -> void:
	for essai in [[KEY_5, "boule_de_feu"], [KEY_6, "foudre"]]:
		await _charger()
		var portee: float = Catalogue.obtenir_capacite(essai[1])["portee"]
		var cible := _placer(0, 0.0, -portee - 4.0)
		await _attendre(0.1)
		var avant: int = _pv(cible)
		await _touche(essai[0])
		await _attendre(2.2)
		_verifier(_pv(cible) == avant and get_nodes_in_group("projectiles_joueur").is_empty(),
			"%s à %.0f m, portée %.0f m : PV %d -> %d" % [essai[1], portee + 4.0, portee, avant, _pv(cible)])


func _tester_refus_et_recharge() -> void:
	for essai in [[KEY_5, "boule_de_feu"], [KEY_6, "foudre"]]:
		var capacite := Catalogue.obtenir_capacite(essai[1])
		var cout: int = capacite["cout_mana"]
		await _charger()
		var cible := _placer(0, 0.0, -6.0)
		await _attendre(0.1)
		var avant: int = _pv(cible)
		_personnage().definir_mana(cout - 1)
		await _touche(essai[0])
		var animation := _lecteur.current_animation
		await _attendre(1.6)
		_verifier(_personnage().obtenir_mana() == cout - 1 and _pv(cible) == avant
			and not animation.begins_with("combat/") and _combat.recharge_restante(essai[1]) == 0.0,
			"%s refusé à %d de mana, sans recharge" % [essai[1], cout - 1])

		await _charger()
		var delai: float = capacite["delai_recharge"]
		await _touche(essai[0])
		var index: int = essai[0] - KEY_1
		var texte: String = _case(index).etiquette_recharge.text
		await _attendre(delai - 0.15)
		var mana := _personnage().obtenir_mana()
		var trop_tot: bool = _combat.lancer(essai[1])
		var apres_refus := _personnage().obtenir_mana()
		await _attendre(0.25)
		var a_temps: bool = _combat.lancer(essai[1])
		_verifier(texte == "%ds" % ceili(delai) and not trop_tot and apres_refus == mana and a_temps,
			"%s : recharge de %.0f s (case « %s »), refusé avant, accepté après" % [essai[1], delai, texte])


## La même explosion, lancée contre le camp du joueur : les ennemis n'ont rien.
func _tester_camps() -> void:
	await _charger()
	var voisin := _placer(0, 1.0, 0.0)
	await _attendre(0.1)
	var pv_joueur := _personnage().obtenir_pv()
	var pv_voisin: int = _pv(voisin)
	Explosion.declencher(_scene, _joueur.global_position + Vector3(0.5, 1.0, 0.0), 2.5, 12, "joueur")
	_verifier(_personnage().obtenir_pv() == pv_joueur - 12 and _pv(voisin) == pv_voisin,
		"explosion ennemie : joueur %d -> %d, squelette voisin %d -> %d" % [
		pv_joueur, _personnage().obtenir_pv(), pv_voisin, _pv(voisin)])


func _tester_classe_a_4_cases() -> void:
	await _charger()
	var classes: Dictionary = Catalogue._classes
	classes["essai_4"] = {"id": "essai_4", "nom": "Essai", "description": "",
		"points_de_vie": 100, "mana": 100, "capacites": ["coup_rapide", "dash"]}
	var essai := Personnage.depuis_classe("Essai", "essai_4")
	_verifier(essai.sorts.obtenir_barre() == ["coup_rapide", "dash", "", ""],
		"classe sans « emplacements_barre » : %s" % [essai.sorts.obtenir_barre()])
	var joueur := root.get_node("Joueur")
	var mj: Personnage = joueur.personnage
	joueur.personnage = essai
	var hud := _scene.get_node("Hud")
	hud._peupler_barre_sorts()
	await _attendre(0.1)
	var mana := essai.obtenir_mana()
	await _touche(KEY_5)
	await _touche(KEY_6)
	_verifier(hud.emplacements_sorts.size() == 4
		and hud.get_node("Racine/BarreSorts").get_child_count() == 4 and essai.obtenir_mana() == mana,
		"à l'écran : %d cases, les touches 5 et 6 ne font rien" % hud.emplacements_sorts.size())
	joueur.personnage = mj
	hud._peupler_barre_sorts()
	await _attendre(0.1)
	_verifier(hud.emplacements_sorts.size() == 6, "retour au MJ : %d cases" % hud.emplacements_sorts.size())
	classes.erase("essai_4")


## Une partie enregistrée avec 4 cases, dans un ordre choisi par le joueur.
func _tester_ancienne_sauvegarde() -> void:
	var ancien := Personnage.depuis_classe("Ancien", "mj").vers_dictionnaire()
	ancien["sorts"] = {"connus": ANCIENNE_BARRE.duplicate(), "barre": ANCIENNE_BARRE.duplicate()}
	var attendu := ANCIENNE_BARRE + ["boule_de_feu", "foudre"]
	for sans_classe in [false, true]:
		var donnees: Dictionary = ancien.duplicate(true)
		if sans_classe:
			donnees.erase("classe")
		var relu := Personnage.depuis_classe("Relu", "mj")
		relu.charger_dictionnaire(donnees)
		_verifier(relu.sorts.obtenir_barre() == attendu,
			"ancienne partie à 4 cases%s : %s" % [
			" sans classe" if sans_classe else "", relu.sorts.obtenir_barre()])
	# Une barre à 6 cases réorganisée se relit telle quelle.
	var perso := Personnage.depuis_classe("Six", "mj")
	perso.sorts.retirer_de_la_barre(0)
	perso.sorts.retirer_de_la_barre(5)
	perso.sorts.placer_dans_barre(0, "foudre")
	var relu := Personnage.new()
	relu.charger_dictionnaire(perso.vers_dictionnaire())
	_verifier(relu.sorts.obtenir_barre() == perso.sorts.obtenir_barre(),
		"barre à 6 cases relue : %s" % [relu.sorts.obtenir_barre()])
