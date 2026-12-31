extends SceneTree
## =============================================================================
## test_ciblage.gd — Cible au clic droit ou avec Tab, et sorts guidés
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ciblage.gd
##
## Le joueur et les ennemis sont placés sur une plateforme en plein ciel, pour
## que le relief et les arbres de la carte ne faussent rien. Les clics droits
## sont de vrais évènements. Code de sortie 1 si un test échoue.

const Coulisses := preload("res://scripts/coulisses.gd")
const ALTITUDE := 60.0

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ciblage: Node
var _ennemis: Array = []
var _echecs := 0
var _changees := 0
var _perdues := 0
var _carte := "res://scenes/main.tscn"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du ciblage ===")
	await _tester_clics()
	await _tester_guidage()
	await _tester_obstacles()
	await _tester_refus()
	await _tester_perte()
	await _tester_retrait()
	await _tester_sans_tab()
	# Tab n'est allumé que sur la carte d'essai.
	_carte = "res://scenes/essai.tscn"
	await _tester_tab()
	await _tester_tab_panneaux()
	await _tester_dragon_intouchable()
	_carte = "res://scenes/main.tscn"
	await _charger()  # revenir aux données communes avant de les retoucher
	# Portées de la carte d'essai : les données communes ne changent pas.
	var communes := {}
	for id in ["lancer_poignards", "boule_de_feu", "foudre"]:
		communes[id] = Catalogue.obtenir_capacite(id)["portee"]
		Catalogue.obtenir_capacite(id)["portee"] = 20.0
	await _tester_portee()
	await _tester_reaction_de_loin()
	for id in communes:
		Catalogue.obtenir_capacite(id)["portee"] = communes[id]
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_clics() -> void:
	await _charger()
	var ennemi := _placer(0, Vector3(1.0, 0.0, -7.0))
	await _attendre(0.2)
	var sur_lui := _point(ennemi)
	await _clic_droit(sur_lui + Vector2(30.0, 0.0))
	_verifier(_ciblage.cible_actuelle() == ennemi and _changees == 1,
		"clic droit bref à 30 pixels de l'ennemi : il devient la cible")
	var cadre: CanvasLayer = _ciblage._cadre
	_verifier(_ciblage._anneau.visible and cadre.cadre.visible
		and cadre.nom.text == ennemi.personnage.obtenir_nom()
		and cadre.barre.value == _pv(ennemi),
		"anneau et cadre : « %s », %s" % [cadre.nom.text, cadre.chiffres.text])

	await _clic_droit(sur_lui + Vector2(400.0, 0.0))
	_verifier(_ciblage.cible_actuelle() == null and _perdues == 1 and not _ciblage._anneau.visible
		and not cadre.cadre.visible, "clic droit bref dans le vide : cible perdue")

	await _clic_droit(sur_lui, 0.5)
	_verifier(_ciblage.cible_actuelle() == null, "clic droit maintenu : aucune cible (la caméra tourne)")
	await _clic_droit(sur_lui, 0.0, Vector2(40.0, 0.0))
	_verifier(_ciblage.cible_actuelle() == null, "clic droit avec glissement : aucune cible")

	await _clic_droit(sur_lui)
	var amie: Node3D = _scene.get_node("Pnjs/Maelle")
	amie.set_physics_process(false)
	amie.global_position = _joueur.global_position + Vector3(-1.5, 0.0, -3.0)
	await _attendre(0.2)
	await _clic_droit(_point(amie))
	var dialogue: CanvasLayer = _scene.get_node("Dialogue")
	_verifier(dialogue.est_ouvert() and _ciblage.cible_actuelle() == ennemi,
		"même clic sur une PNJ amicale : dialogue ouvert, la cible reste")
	await _echap()
	_verifier(not dialogue.est_ouvert() and _ciblage.cible_actuelle() == ennemi,
		"Échap ferme d'abord le dialogue")
	await _echap()
	_verifier(_ciblage.cible_actuelle() == null, "Échap sans panneau : cible perdue")


func _tester_guidage() -> void:
	for id in ["lancer_poignards", "boule_de_feu"]:
		var degats: int = Catalogue.obtenir_capacite(id)["degats"]
		for guide in [true, false]:
			await _charger()
			var ennemi := _placer(0, Vector3(0.0, 0.0, -9.0))
			await _attendre(0.1)
			if guide:
				_ciblage.choisir(ennemi)
			var avant := _pv(ennemi)
			_combat.lancer(id)
			await _fuir(ennemi, Vector3(5.0, 0.0, 0.0), 2.0)
			var attendu := avant - degats if guide else avant
			_verifier(_pv(ennemi) == attendu, "%s, ennemi qui file de côté, %s : PV %d -> %d" % [
				id, "désigné" if guide else "sans cible", avant, _pv(ennemi)])

	# Un autre ennemi sur le trajet est traversé.
	await _charger()
	var devant := _placer(0, Vector3(0.0, 0.0, -4.0))
	var vise := _placer(1, Vector3(0.0, 0.0, -9.0))
	await _attendre(0.1)
	_ciblage.choisir(vise)
	var pv := [_pv(devant), _pv(vise)]
	_combat.lancer("lancer_poignards")
	await _attendre(2.0)
	_verifier(_pv(devant) == pv[0] and _pv(vise) < pv[1],
		"le poignard atteint la cible derrière un autre ennemi : %d -> %d, %d -> %d" % [
		pv[0], _pv(devant), pv[1], _pv(vise)])

	await _charger()
	vise = _placer(0, Vector3(0.0, 0.0, -8.0))
	await _attendre(0.1)
	_ciblage.choisir(vise)
	var avant := _pv(vise)
	_combat.lancer("foudre")
	await _fuir(vise, Vector3(6.0, 0.0, 0.0), 1.0)
	_verifier(_pv(vise) == avant - Catalogue.obtenir_capacite("foudre")["degats"],
		"la foudre tombe sur la cible qui bouge : PV %d -> %d" % [avant, _pv(vise)])

	# La mêlée préfère la cible désignée à un ennemi plus proche.
	await _charger()
	var proche := _placer(0, Vector3(0.0, 0.0, -1.0))
	vise = _placer(1, Vector3(1.8, 0.0, 0.0))
	await _attendre(0.1)
	_ciblage.choisir(vise)
	pv = [_pv(proche), _pv(vise)]
	_combat.lancer("coup_rapide")
	await _attendre(1.5)
	_verifier(_pv(proche) == pv[0] and _pv(vise) < pv[1],
		"coup rapide : la cible %d -> %d, l'ennemi plus proche %d -> %d" % [
		pv[1], _pv(vise), pv[0], _pv(proche)])


func _tester_obstacles() -> void:
	for id in ["lancer_poignards", "boule_de_feu"]:
		await _charger()
		var ennemi := _placer(0, Vector3(0.0, 0.0, -10.0))
		await _attendre(0.1)
		_ciblage.choisir(ennemi)
		var avant := _pv(ennemi)
		_combat.lancer(id)
		await _attendre(Catalogue.obtenir_capacite(id)["delai_impact"] + 0.05)
		_bloc(Vector3(6.0, 6.0, 0.3), _joueur.global_position + Vector3(0.0, 2.0, -6.0))
		await _attendre(1.5)
		_verifier(_pv(ennemi) == avant and get_nodes_in_group("projectiles_joueur").is_empty(),
			"%s : un mur surgi entre les deux arrête le tir, PV %d -> %d" % [id, avant, _pv(ennemi)])

	await _charger()
	var mort := _placer(0, Vector3(0.0, 0.0, -10.0))
	await _attendre(0.1)
	_ciblage.choisir(mort)
	_combat.lancer("lancer_poignards")
	await _attendre(0.85)
	var en_vol := get_nodes_in_group("projectiles_joueur").size()
	mort.subir_degats(1000)
	await _attendre(1.5)
	_verifier(en_vol == 1 and get_nodes_in_group("projectiles_joueur").is_empty()
		and _ciblage.cible_actuelle() == null and _perdues == 1,
		"cible morte pendant le vol : le poignard finit sa course, cible perdue")


func _tester_refus() -> void:
	for id in ["lancer_poignards", "boule_de_feu", "foudre"]:
		for essai in ["Trop loin", "Pas de vue"]:
			await _charger()
			var portee: float = Catalogue.obtenir_capacite(id)["portee"]
			var ennemi := _placer(0, Vector3(0.0, 0.0, -portee - 3.0 if essai == "Trop loin" else -8.0))
			if essai == "Pas de vue":
				_bloc(Vector3(1.0, 6.0, 1.0), _joueur.global_position + Vector3(0.0, 2.0, -4.0))
			await _attendre(0.1)
			_ciblage.choisir(ennemi)
			var mana := _personnage().obtenir_mana()
			var parti: bool = _combat.lancer(id)
			var texte: String = _ciblage._cadre.etiquette_message.text
			_verifier(not parti and _personnage().obtenir_mana() == mana and texte == essai
				and _combat.recharge_restante(id) == 0.0,
				"%s : « %s », rien ne part, mana %d" % [id, texte, _personnage().obtenir_mana()])

	await _charger()
	var mana := _personnage().obtenir_mana()
	_verifier(_combat.lancer("lancer_poignards") and _personnage().obtenir_mana() < mana,
		"sans cible, un coup dans le vide coûte sa mana : %d -> %d" % [
		mana, _personnage().obtenir_mana()])


func _tester_perte() -> void:
	await _charger()
	var ennemi := _placer(0, Vector3(0.0, 0.0, -30.0))
	await _attendre(0.1)
	_ciblage.choisir(ennemi)
	await _attendre(0.2)
	var gardee: bool = _ciblage.cible_actuelle() == ennemi
	ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -45.0)
	await _attendre(0.2)
	_verifier(gardee and _ciblage.cible_actuelle() == null and _perdues == 1,
		"gardée à 30 m, perdue à 45 m")


## La bulle retire un ennemi en le libérant (free) : ni erreur, ni cible fantôme.
func _tester_retrait() -> void:
	for id in ["coup_rapide", "lancer_poignards", "boule_de_feu", "foudre"]:
		# Pendant le geste, puis, pour les projectiles, pendant le vol.
		var moments := [0.1]
		if id in ["lancer_poignards", "boule_de_feu"]:
			moments.append(Catalogue.obtenir_capacite(id)["delai_impact"] + 0.1)
		for moment in moments:
			await _charger()
			var vise := _placer(0, Vector3(0.0, 0.0, -1.5 if id == "coup_rapide" else -10.0))
			await _attendre(0.1)
			_ciblage.choisir(vise)
			var parti: bool = _combat.lancer(id)
			await _attendre(moment)
			vise.free()
			await _attendre(2.0)
			_verifier(parti and _ciblage.cible_actuelle() == null and _perdues == 1
				and not _ciblage._anneau.visible and not _ciblage._cadre.cadre.visible
				and get_nodes_in_group("projectiles_joueur").is_empty(),
				"%s, cible retirée après %.1f s : cible perdue, rien ne reste en vol" % [id, moment])
			var autre := _placer(1, Vector3(0.0, 0.0, -1.5))
			await _attendre(3.0)
			_ciblage.choisir(autre)
			_verifier(_ciblage.cible_actuelle() == autre, "on peut ensuite en désigner une autre")

	# Retirée entre l'appui et le relâchement du clic droit.
	await _charger()
	var fantome := _placer(0, Vector3(0.0, 0.0, -7.0))
	await _attendre(0.2)
	var ou := _point(fantome)
	_bouton_droit(ou, true)
	await process_frame
	fantome.free()
	await process_frame
	_bouton_droit(ou, false)
	await process_frame
	_verifier(_ciblage.cible_actuelle() == null and _changees == 0,
		"ennemi retiré pendant le clic : aucune cible")


func _tester_portee() -> void:
	for id in ["lancer_poignards", "boule_de_feu", "foudre"]:
		for distance in [19.0, 20.0, 21.0]:
			await _charger()
			var ennemi := _placer(0, Vector3(0.0, 0.0, -distance))
			await _attendre(0.1)
			_ciblage.choisir(ennemi)
			var avant := _pv(ennemi)
			var parti: bool = _combat.lancer(id)
			await _attendre(3.0)
			var touche: bool = _pv(ennemi) < avant
			_verifier(parti == (distance <= 20.0) and touche == parti,
				"%s à %.0f m : parti %s, touché %s" % [id, distance, parti, touche])
		# Une cible qui s'éloigne à 7 m/s au moment du lancer est rattrapée.
		await _charger()
		var fuyard := _placer(0, Vector3(0.0, 0.0, -19.8))
		await _attendre(0.1)
		_ciblage.choisir(fuyard)
		var avant := _pv(fuyard)
		_combat.lancer(id)
		await _fuir(fuyard, Vector3(0.0, 0.0, -7.0), 5.0)
		_verifier(_pv(fuyard) < avant, "%s : cible à 20 m qui fuit à 7 m/s, touchée" % id)


## Touché de plus loin qu'il ne voit (15 m), un squelette vient au combat.
func _tester_reaction_de_loin() -> void:
	for id_pnj in ["squelette_guerrier", "squelette_arbaletrier", "squelette_mage_feu",
			"squelette_mage_foudre"]:
		for au_retour in [false, true]:
			await _charger()
			_bloc(Vector3(8.0, 1.0, 26.0),
				Vector3(_joueur.global_position.x, ALTITUDE - 0.5, _joueur.global_position.z - 15.0))
			var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
			e.id_pnj = id_pnj
			e.position = _joueur.global_position + Vector3(0.0, 0.0, -19.9)
			_scene.add_child(e)
			await _attendre(0.5)
			var au_repos: bool = e.etat == e.Etat.REPOS
			if au_retour:
				e.etat = e.Etat.RETOUR
			_ciblage.choisir(e)
			_combat.lancer("foudre")
			await _attendre(1.5)
			var distance := e.global_position.distance_to(_joueur.global_position)
			_verifier(au_repos and e.etat in [e.Etat.POURSUITE, e.Etat.ATTAQUE] and distance < 19.0,
				"%s touché à 20 m %s : il accourt (%.1f m, état %d)" % [
				id_pnj, "au retour" if au_retour else "au repos", distance, e.etat])


func _tester_sans_tab() -> void:
	await _charger()
	var ennemi := _placer(0, Vector3(1.0, 0.0, -7.0))
	await _attendre(0.2)
	await _tab()
	_verifier(_ciblage.cible_actuelle() == null and _ciblage._cadre.etiquette_message.text == "",
		"carte de jeu : Tab ne fait rien")
	await _clic_droit(_point(ennemi))
	_verifier(_ciblage.cible_actuelle() == ennemi, "carte de jeu : le clic droit bref cible")
	_carte = "res://scenes/essai.tscn"
	await _charger()
	ennemi = _placer(0, Vector3(1.0, 0.0, -7.0))
	await _attendre(0.2)
	await _clic_droit(_point(ennemi))
	_verifier(_ciblage.cible_actuelle() == ennemi, "carte d'essai : le clic droit bref cible aussi")
	_carte = "res://scenes/main.tscn"


func _tester_tab() -> void:
	await _charger()
	await _tab()
	_verifier(_ciblage.cible_actuelle() == null
		and _ciblage._cadre.etiquette_message.text == "Aucun ennemi en vue",
		"Tab sans ennemi : un message, pas de cible")

	var seul := _placer(0, Vector3(0.0, 0.0, -8.0))
	await _attendre(0.2)
	await _tab()
	var premier: Node3D = _ciblage.cible_actuelle()
	await _tab()
	_verifier(premier == seul and _ciblage.cible_actuelle() == seul and _changees == 1,
		"un seul ennemi : Tab le prend et le garde")

	# Cinq ennemis visibles, placés dans le désordre.
	await _charger()
	var places := [Vector3(0.5, 0.0, -12.0), Vector3(-1.0, 0.0, -4.0), Vector3(2.0, 0.0, -16.0),
		Vector3(-2.0, 0.0, -8.0), Vector3(1.5, 0.0, -10.0)]
	var poses: Array = []
	for i in places.size():
		poses.append(_placer(i, places[i]))
	await _attendre(0.2)
	var attendus := [poses[1], poses[3], poses[4], poses[0], poses[2]]
	var tour: Array = []
	for i in 6:
		await _tab()
		tour.append(_ciblage.cible_actuelle())
	_verifier(tour.slice(0, 5) == attendus, "cinq appuis rapides : du plus proche au plus lointain")
	_verifier(tour[5] == attendus[0], "le sixième recommence au plus proche")
	await _tab(true)
	_verifier(_ciblage.cible_actuelle() == attendus[4], "Maj+Tab revient en arrière")

	# Ils se croisent entre deux appuis rapides : l'ordre ne change pas.
	await _tab()
	poses[2].global_position = _joueur.global_position + Vector3(0.0, 0.0, -2.0)
	await _attendre(0.1)
	await _tab()
	_verifier(_ciblage.cible_actuelle() == attendus[1], "appuis rapides : ordre gardé")
	await _attendre(2.2)
	await _tab()
	_verifier(_ciblage.cible_actuelle() == attendus[2],
		"après 2 s, ordre recalculé : on passe au suivant du nouvel ordre")

	# Ici, personne n'appelle ses voisins (test_entraide.gd) : alertés, ils
	# passeraient tous devant.
	var entraide := Catalogue.reglage("alerte_rayon_m")
	Catalogue._reglages["alerte_rayon_m"] = 0.0
	attendus[2].subir_degats(1000)
	Catalogue._reglages["alerte_rayon_m"] = entraide
	await _attendre(0.2)
	await _tab()
	_verifier(_ciblage.cible_actuelle() == poses[2], "cible morte : Tab repart du plus proche")

	await _attendre(2.2)
	poses[0].etat = poses[0].Etat.POURSUITE
	_ciblage.choisir(null)
	await _tab()
	_verifier(_ciblage.cible_actuelle() == poses[0], "celui qui attaque passe avant les autres")
	poses[0].etat = poses[0].Etat.REPOS

	# Neutre, derrière un mur, hors de l'écran, hors de portée : jamais pris.
	await _charger()
	var neutre := _placer(0, Vector3(0.0, 0.0, -3.0))
	neutre.add_to_group("neutres")
	var cache := _placer(1, Vector3(3.0, 0.0, -8.0))
	_bloc(Vector3(1.0, 6.0, 0.5), _joueur.global_position + Vector3(1.5, 2.0, -4.0))
	_placer(2, Vector3(0.0, 0.0, 12.0))   # dans le dos, derrière la caméra
	_placer(3, Vector3(0.0, 0.0, -_ciblage._portee_tab() - 4.0))  # au-delà de la portée de Tab
	var bon := _placer(4, Vector3(-2.0, 0.0, -10.0))
	var amie: Node3D = _scene.get_node("Pnjs/Maelle")
	amie.set_physics_process(false)
	amie.global_position = _joueur.global_position + Vector3(-0.5, 0.0, -4.0)
	await _attendre(0.2)
	var pris: Array = []
	for i in 4:
		await _tab()
		pris.append(_ciblage.cible_actuelle())
	_verifier(pris == [bon, bon, bon, bon],
		"ni neutre, ni caché, ni hors champ, ni trop loin, ni PNJ : un seul ennemi pris")
	_verifier(cache.est_vivant(), "le squelette caché est bien là")
	await _clic_droit(_point(neutre))
	_verifier(_ciblage.cible_actuelle() == neutre, "le neutre se prend au clic droit")


# Un dragon posé là à la main : ignoré tant qu'il est hors d'atteinte.
func _tester_dragon_intouchable() -> void:
	await _charger()
	var squelette := _placer(0, Vector3(1.0, 0.0, -14.0))
	var dragon: CharacterBody3D = load("res://scripts/dragon_cible.gd").new(
		{"nom": "Dragon", "famille": "dragon", "points_de_vie": 100, "rayon_corps": 1.0})
	_scene.add_child(dragon)
	dragon.global_position = _joueur.global_position + Vector3(-1.0, 0.0, -6.0)
	await _attendre(0.2)
	var capacite := Catalogue.obtenir_capacite("boule_de_feu")
	var pris: Array = []
	for i in 2:
		await _tab()
		pris.append(_ciblage.cible_actuelle())
	_verifier(pris == [squelette, squelette], "dragon intouchable : Tab l'ignore")
	_verifier(_combat._ennemi_le_plus_proche(capacite) == squelette,
		"dragon intouchable : la visée automatique l'ignore")
	dragon.touchable = true
	_ciblage.choisir(null)
	await _attendre(2.2)
	_verifier(_combat._ennemi_le_plus_proche(capacite) == dragon,
		"dragon touchable : la visée automatique le prend")
	# Système « cible_libre » : l'ennemi au sol d'abord, le dragon volant ensuite.
	var ordre: Array = []
	for i in 2:
		await _tab()
		ordre.append(_ciblage.cible_actuelle())
	_verifier(ordre == [squelette, dragon], "dragon touchable : Tab le prend, après l'ennemi au sol")


func _tester_tab_panneaux() -> void:
	await _charger()
	var ennemi := _placer(0, Vector3(0.0, 0.0, -8.0))
	await _attendre(0.2)
	var hud: CanvasLayer = _scene.get_node("Hud")
	for nom in ["PanneauSac", "PanneauProfil", "PanneauJournal"]:
		var panneau: Panel = hud.get_node("Racine/" + nom)
		hud._basculer_panneau(panneau)
		await process_frame
		_ciblage.choisir(null)
		await _tab()
		_verifier(_ciblage.cible_actuelle() == ennemi and panneau.visible
			and root.gui_get_focus_owner() == null,
			"%s ouvert : Tab cible, le panneau ne bouge pas" % nom)
		hud._fermer_tous_les_panneaux()


func _tab(maj := false) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_TAB
		touche.shift_pressed = maj
		touche.pressed = appuye
		root.push_input(touche, true)
		await process_frame


## Scène neuve : le joueur sur la plateforme, les ennemis immobiles et au loin.
func _charger() -> void:
	if _scene != null:
		_scene.free()
	_personnage().restaurer_tout()
	_scene = load(_carte).instantiate()
	root.add_child(_scene)
	# Sans la bulle : les squelettes écartés au loin doivent rester en scène.
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ciblage = _joueur.get_node("Ciblage")
	_changees = 0
	_perdues = 0
	_ciblage.cible_changee.connect(func(_ennemi): _changees += 1)
	_ciblage.cible_perdue.connect(func(): _perdues += 1)
	await _attendre(0.5)
	_bloc(Vector3(4.0, 1.0, 4.0), Vector3(_joueur.global_position.x, ALTITUDE - 0.5,
		_joueur.global_position.z))
	_joueur.global_position.y = ALTITUDE + 0.05
	await _attendre(0.5)
	# La scène n'en pose que quelques-uns : il en faut six pour le tour de Tab.
	# Six squelettes : le boss et le dragon volant de la carte d'essai ne comptent
	# pas (test_boss_voisins.gd vérifie Tab sur le boss).
	for i in 6 - _squelettes().size():
		var renfort: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		renfort.id_pnj = "squelette_guerrier"
		_scene.add_child(renfort)
	_ennemis = _squelettes()
	for i in _ennemis.size():
		_ennemis[i].set_physics_process(false)
		_ennemis[i].global_position = _joueur.global_position + Vector3(80.0 + 3.0 * i, 0.0, 80.0)
	await _attendre(0.1)


func _squelettes() -> Array:
	return get_nodes_in_group("ennemis").filter(func(e):
		# Les mannequins du coin d'essai ne meurent pas, l'éléphant de guerre encaisse
		# plus d'un coup et ses archers le suivent (« monture » : archer_porte.gd) :
		# pas pour ces essais. Ceux qui attendent en coulisses que l'histoire les fasse entrer
		# (coulisses.gd), ceux que leur lieu garde cachés, et ceux qui gardent un lieu
		# (« origine ») : le jeu ne les vise pas, ou ils ont leur propre règle. Ceux des feux d'alarme, du cercle des orages et du tumulus non plus : ils encaissent aussi.
		return not Coulisses.y_est(e) and e.is_visible_in_tree() and not e.has_meta("origine") \
			and not e.is_in_group("boss") and not e.is_in_group("dragons_volants") \
			and not "monture" in e and not e.get("id_pnj") in ["mannequin", "elephant_guerre", "feux_fonceur", "feux_souffleur", "gardien_orages",
			"roi_du_tumulus", "garde_du_tumulus", "garde_du_tumulus_hache"])


## Place l'ennemi [param index] par rapport au joueur (-Z = devant).
func _placer(index: int, ecart: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _ennemis[index]
	ennemi.global_position = _joueur.global_position + ecart
	return ennemi


func _tronc(ecart: Vector3) -> void:
	_bloc(Vector3(0.8, 5.0, 0.8), _joueur.global_position + ecart + Vector3(0.0, 2.0, 0.0))


func _bloc(taille: Vector3, position: Vector3) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	_scene.add_child(corps)
	corps.global_position = position


## L'ennemi s'éloigne à [param vitesse] m/s pendant [param duree] secondes.
func _fuir(ennemi: Node3D, vitesse: Vector3, duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		ennemi.global_position += vitesse / Engine.physics_ticks_per_second
		await physics_frame
	await process_frame


## Point de l'écran sur le buste de la cible.
func _point(cible: Node3D) -> Vector2:
	var camera: Camera3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	return camera.unproject_position(cible.global_position + Vector3(0.0, 1.2, 0.0))


func _clic_droit(ou: Vector2, maintien := 0.0, glissement := Vector2.ZERO) -> void:
	_bouton_droit(ou, true)
	await process_frame
	if glissement != Vector2.ZERO:
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = ou + glissement
		mouvement.relative = glissement
		root.push_input(mouvement, true)
		await process_frame
	# Temps réel : c'est lui que mesure dialogue.gd.
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < maintien * 1000.0:
		await process_frame
	_bouton_droit(ou, false)
	await process_frame
	await process_frame


func _bouton_droit(ou: Vector2, enfonce: bool) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = MOUSE_BUTTON_RIGHT
	evenement.position = ou
	evenement.pressed = enfonce
	root.push_input(evenement, true)


func _echap() -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_ESCAPE
		touche.pressed = appuye
		root.push_input(touche, true)
		await process_frame


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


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
