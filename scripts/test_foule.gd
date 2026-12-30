extends SceneTree
## =============================================================================
## test_foule.gd — La foule qui presse : agrippé, renversé, féroce, et les sorties
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_foule.gd
## Dans la vraie mine, avec les vrais ennemis d'une manche. Sauf à la fin, ils sont figés et
## posés un par un autour du héros : ce qui est compté est exact, sans hasard.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Danger := preload("res://scripts/danger_des_vagues.gd")
const Butin := preload("res://scripts/butin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Tourbillon := preload("res://scripts/tourbillon.gd")
const SYSTEME := "foule_qui_presse"
const SCRIPT := "res://scripts/foule_qui_presse.gd"
const PLACE := Vector3(0.0, 0.1, -25.0)
const AU_LOIN := Vector3(0.0, 0.1, -100.0)
const COLLE := 1.3
const STYLES := ["guerrier", "elfe", "mage"]
const IMAGE := 1.0 / 60.0
## Le niveau d'un héros moyen, vague par vague (test_danger.gd).
const NIVEAUX := [2, 4, 5, 6, 7, 8, 10, 11, 12]

var _echecs := 0
var _temps := 0.0
var _vus: Array = []  # [secondes, nom du signal, ce qu'il dit]
var _joueur: Node
var _heros: CharacterBody3D
var _combat: Node
var _vagues: Node3D
var _foule: Node


func _init() -> void:
	await process_frame
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["mines"]["reglages"])
	_les_reglages()
	if ResourceLoader.exists(SCRIPT):
		_la_force_des_coups()
		_le_trou_dans_le_cercle()
	Catalogue.choisir_reglages(Cartes.CARTES["mines"]["reglages"])
	Catalogue.forcer_systeme(SYSTEME, false)
	await _ouvrir_la_mine()
	await _systeme_eteint()
	Catalogue.forcer_systeme(SYSTEME, true)
	await _ouvrir_la_mine()
	_foule = _vagues.get("_foule")
	_verifier(_foule != null, "système allumé : la foule presse")
	var chute := _heros.get_node_or_null("Etourdissement")
	_verifier(chute != null and not chute.se_voit() and not Etourdissement.est_etourdi(_heros), "les gestes de la chute sont chargés d'avance, sans rien montrer")
	if _foule != null:
		for signal_: Dictionary in _foule.get_script().get_script_signal_list():
			_foule.connect(signal_["name"], _noter.bind(signal_["name"]))
		await _agrippe()
		await _qui_compte()
		await _les_neuf_melanges()
		await _sans_sortie()
		await _encercle()
		await _le_cercle_ouvert()
		await _au_sol()
		await _proteges()
		await _le_bond()
		await _le_tourbillon()
		await _les_trolls()
		await _feroces()
		await _ils_frappent_tous()
		await _pour_de_vrai()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


# --- La mine, le héros et la foule ---------------------------------------------------

func _ouvrir_la_mine() -> void:
	change_scene_to_file(Cartes.CARTES["mines"]["scene"])
	for i in 90:
		await physics_frame
	_joueur = root.get_node("Joueur")
	_heros = current_scene.get_node("Player")
	_combat = _heros.get_node("CombatJoueur")
	_vagues = current_scene.get_node("Vagues")
	while not _vagues._navigation.est_prete():
		await physics_frame
		OS.delay_msec(5)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	Assaut.reglages()["plaisirs"]["coup_de_foule"]["actif"] = false  # son ralenti compte en temps réel
	_joueur.ameliorations.charger_dictionnaire({"paliers_choisis": 30})
	_joueur.personnage.immortel = true
	_joueur.personnage.definir_niveau(1)
	await _porter("guerrier", "guerrier")
	_vagues.retenir_fin(&"test")
	# La manche 5 a de tout : trolls, archers, pressés. Tous là d'un coup, et figés.
	_vagues.commande(PackedStringArray(["5"]))
	_heros.global_position = PLACE
	for i in 5:
		await physics_frame
	for paquet in _vagues._paquets:
		paquet["parti"] = true
	while _vagues.restants() > _vagues.ennemis_vivants().size():
		await physics_frame
	for ennemi in _vagues.ennemis_vivants():
		ennemi.set_physics_process(false)
		ennemi.coup_subi = func(_lui: Node3D, _montant: int) -> int: return 0
		ennemi.set_meta("course", ennemi.marche.course)
		ennemi.set_meta("cadence", ennemi.cadence_attaque)
	_vagues.numero = 1
	await _rien_autour()


# L'arme d'un style, la tenue d'un autre.
func _porter(arme: String, tenue: String) -> void:
	for noeud in current_scene.get_children():
		if noeud.name == "CommandesStyles":
			noeud.style(PackedStringArray([arme]))
	var torse: String = Butin.creer_objet(_joueur, Styles.reglages()["tenues"].find_key(tenue))
	if not _joueur.inventaire.possede(torse) and _joueur.personnage.equipement.obtenir("torse") != torse:
		_joueur.inventaire.ajouter(torse)
	_joueur.equiper("torse", torse)
	for i in 2:  # la barre de sorts suit à l'image d'après
		await physics_frame


func _secondes(duree: float) -> void:
	for i in roundi(duree / IMAGE):
		await physics_frame
		_temps += IMAGE


# Le héros entier, tous ses sorts prêts, personne près de lui.
func _rien_autour() -> void:
	for ennemi: Node3D in _vagues.ennemis_vivants():
		ennemi.set_physics_process(false)
		ennemi._impact_dans = -1.0
		ennemi._poussee_restante = 0.0
		if ennemi.coup_leve != null:
			ennemi.coup_leve.baisser()
		ennemi._changer_etat(ennemi.Etat.REPOS)
		ennemi.global_position = AU_LOIN
	await physics_frame  # le sort qui vient de partir a fini de l'emporter
	for reste in current_scene.get_children().filter(func(noeud: Node) -> bool: return noeud is Tourbillon):
		reste.free()
	_combat.interrompre()
	_combat.pouvoirs.tout_arreter()
	Etourdissement.lever(_heros)
	_combat.rendre_tous_les_sorts()
	_combat._charges = 4
	_joueur.personnage.restaurer_tout()
	_heros.global_position = PLACE
	_heros.velocity = Vector3.ZERO
	if _foule != null:
		_foule.oublier()
	for i in 12:
		await physics_frame
	if _foule != null:
		_foule.oublier()
	_vus.clear()


func _de_la_sorte(id: String, combien: int) -> Array:
	return _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.get_meta("sorte") == id).slice(0, combien)


# En rond autour du héros, sur [param tour] radians à partir de [param depuis].
func _poser(ennemis: Array, rayon: float, tour := TAU, depuis := 0.0) -> Array:
	for i in ennemis.size():
		var pas := tour / (ennemis.size() if tour == TAU else maxi(ennemis.size() - 1, 1))
		ennemis[i].global_position = _heros.global_position * Vector3(1, 0, 1) + Vector3(0.0, PLACE.y, 0.0) \
			+ Vector3(rayon, 0.0, 0.0).rotated(Vector3.UP, depuis + i * pas)
		ennemis[i]._changer_etat(ennemis[i].Etat.POURSUITE)
	return ennemis


func _entourer(combien: int, rayon := COLLE, tour := TAU, depuis := 0.0) -> Array:
	return _poser(_de_la_sorte("gobelin_des_mines", combien), rayon, tour, depuis)


func _noter(...recus: Array) -> void:
	_vus.append([_temps, recus.pop_back(), recus])


func _quand(nom: String) -> float:
	for vu: Array in _vus:
		if vu[1] == nom:
			return vu[0]
	return -1.0


func _vu(nom: String) -> bool:
	return _quand(nom) >= 0.0


func _noms() -> Array:
	return _vus.map(func(vu: Array) -> String: return vu[1])


# --- Les nombres ---------------------------------------------------------------------

func _les_reglages() -> void:
	print("\n-- Les réglages --")
	_verifier(Catalogue.lister_systemes().has(SYSTEME) and Catalogue.systeme_actif(SYSTEME), "la mine l'allume")
	_verifier(Catalogue.lister_erreurs().is_empty(), "les données se lisent sans erreur %s" % [Catalogue.lister_erreurs()])
	for carte in ["jeu", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		Catalogue.forcer_systeme(SYSTEME, true)
		Catalogue.forcer_systeme("reveil_blanc", true)
		_verifier(not Catalogue.lister_systemes().has(SYSTEME) and not Catalogue.systeme_actif(SYSTEME) \
			and not Catalogue.systeme_actif("reveil_blanc"), "carte « %s » : éteint, même forcé" % carte)
	var parts := range(1, 13).map(Assaut.part_de_recompense)
	_verifier(parts == [0.16, 0.18, 0.22, 0.22, 0.24, 0.24, 0.26, 0.26, 0.26, 0.26, 0.26, 0.26], "Jeanzantest : la récompense ne change pas %s" % [parts])
	_verifier(Styles.niveau_du_sort("coup_brutal") == 2 and Styles.niveau_du_sort("charge") == 4, "ni le niveau de ses sorts")


# La vie d'un héros moyen de cette vague : celle de son niveau, et ses cartes.
func _vie(numero: int) -> float:
	var i := mini(numero, 9) - 1
	return (1000.0 + 100.0 * (NIVEAUX[i] - 1)) * float(Danger.reglages()["force_du_heros"][i])


func _la_force_des_coups() -> void:
	print("\n-- Ce que la foule retire en tout --")
	Catalogue.choisir_reglages(Cartes.CARTES["mines"]["reglages"])
	var moins := []
	var plats := []
	for numero in range(1, 41):
		var avant := Danger.coup(numero, NIVEAUX[mini(numero, 9) - 1], 40)
		var vie := roundi(_vie(numero))
		for rythme in [1.0, 1.25]:
			var dernier := 0.0
			for combien in range(1, 41):
				var ensemble: float = Danger.coup_de_foule(avant, numero, combien, rythme, vie) * combien * rythme
				if ensemble < avant * mini(combien, Danger.attaquants(numero)) * 0.9999:
					moins.append([numero, combien])
				if ensemble <= dernier and combien <= 24 and numero <= 25:
					plats.append([numero, combien, rythme])
				dernier = ensemble
	_verifier(moins.is_empty(), "jamais moins fort que l'ancienne règle, vagues 1 à 40 %s" % [moins.slice(0, 5)])
	_verifier(plats.is_empty(), "chaque ennemi de plus se sent, jusqu'à 24, vagues 1 à 25 %s" % [plats.slice(0, 5)])
	var trois := 100.0 * Danger.coup_de_foule(Danger.coup(1, 2, 40), 1, 3, 1.0, roundi(_vie(1))) / _vie(1)
	_verifier(trois > 9.0 and trois < 11.0, "manche 1, à trois, un coup prend %.1f %% de la vie" % trois)


func _le_trou_dans_le_cercle() -> void:
	print("\n-- Le trou dans le cercle --")
	var foule: GDScript = load(SCRIPT)
	var trou := func(degres: Array) -> float:
		var angles: Array[float] = []
		angles.assign(degres.map(func(d: float) -> float: return deg_to_rad(d)))
		return snappedf(rad_to_deg(foule.plus_grand_trou(angles)), 0.1)
	_verifier(trou.call([]) == 360.0 and trou.call([12.0]) == 360.0, "personne ou un seul : tout le tour")
	_verifier(trou.call([170.0, 0.0, 90.0, -90.0]) == 100.0, "le plus grand des quatre")
	_verifier(trou.call([0.0, 60.0, 120.0, 180.0]) == 180.0, "dos à un mur : la moitié du tour")


# --- Système éteint ------------------------------------------------------------------

func _systeme_eteint() -> void:
	print("\n-- Système éteint : comme avant --")
	_verifier(_vagues.get("_foule") == null and not _vagues.has_node("FouleQuiPresse"), "rien n'est créé")
	var gobelins := _entourer(14)
	await _secondes(3.0)
	_verifier(not Etourdissement.est_etourdi(_heros) and _combat.facteur_vitesse() == 1.0, "14 gobelins collés 3 s : ni agrippé ni renversé")
	var acceptes := gobelins.filter(func(e: Node3D) -> bool:
		_vagues._avant_le_suivant = 0.0
		return _vagues._prendre_une_place(e))
	_verifier(acceptes.size() == 8, "%d frappent à la fois" % acceptes.size())
	var heros: Personnage = _joueur.personnage
	_verifier(_vagues._coup_final(gobelins[0]) == Danger.coup_recu(gobelins[0].get_meta("coup"), heros.reduction_armure(), heros.obtenir_pv_max(), false),
		"et leurs coups font aussi mal qu'avant")
	_verifier(gobelins.all(func(e: Node3D) -> bool: return e.marche.course == e.get_meta("course")), "ils ne courent pas plus vite")


# --- Règle 2 : agrippé ---------------------------------------------------------------

func _agrippe() -> void:
	print("\n-- Trois collés l'agrippent --")
	await _rien_autour()
	_entourer(2)
	await _secondes(1.5)
	_verifier(_vus.is_empty() and _combat.facteur_vitesse() == 1.0, "à deux, rien %s" % [_noms()])
	var depart := _temps
	var gobelins := _entourer(3)
	await _secondes(0.35)
	_verifier(_vu("bientot_agrippe") and not _foule.est_agrippe(), "à trois, on le voit venir avant")
	await _secondes(0.25)
	_verifier(_foule.est_agrippe() and absf(_quand("agrippe") - depart - 0.4) <= 0.12, "agrippé après %.2f s" % (_quand("agrippe") - depart))
	_verifier(is_equal_approx(_combat.facteur_vitesse(), 0.5), "deux fois plus lent")
	gobelins[0].global_position = AU_LOIN
	gobelins[1]._impact_dans = 0.3
	gobelins[1]._recharge = 1.2
	await _secondes(0.2)
	_verifier(_foule.est_agrippe(), "un seul s'écarte : il le tient encore un instant")
	await _secondes(0.25)
	_verifier(not _foule.est_agrippe() and _vu("libere") and _combat.facteur_vitesse() == 1.0, "puis il est libre")
	_verifier(gobelins.slice(1).all(func(e: Node3D) -> bool: return absf(e._poussee.length() * e.DUREE_POUSSEE - 2.0) < 0.01), "ceux qui collaient reculent de 2 m")
	_verifier(gobelins[1]._impact_dans < 0.0 and gobelins[1]._recharge == 0.0, "son coup est perdu, pas son tour : il revient frapper aussitôt")
	_vus.clear()
	depart = _temps
	_entourer(3)
	await _secondes(1.3)
	_verifier(not _vu("agrippe"), "plus rien ne l'agrippe tout de suite")
	await _secondes(1.0)
	_verifier(_vu("agrippe"), "puis cela recommence, après %.1f s" % (_quand("agrippe") - depart))
	await _rien_autour()
	gobelins = _entourer(3)
	await _secondes(0.6)
	for gobelin in gobelins:
		gobelin._impact_dans = 0.3
	_verifier(_foule.est_agrippe() and _combat.lancer_case(1) and not _foule.est_agrippe(), "un sort le libère")
	_verifier(gobelins.all(func(e: Node3D) -> bool: return is_equal_approx(e._impact_dans, 0.3) and e._poussee_restante <= 0.0),
		"mais n'écarte personne : leurs coups déjà partis arrivent, à lui de sortir")
	await _rien_autour()
	_verifier(not _foule.est_agrippe() and _combat.facteur_vitesse() == 1.0, "oublié : il retrouve ses jambes")
	_entourer(3)
	await _secondes(0.2)
	_de_la_sorte("gobelin_des_mines", 1)[0].global_position = AU_LOIN
	await _secondes(0.8)
	_verifier(_noms() == ["bientot_agrippe", "agrippement_evite"], "échappé à temps : on le sait aussi %s" % [_noms()])


func _qui_compte() -> void:
	print("\n-- Qui compte --")
	var gobelins := _de_la_sorte("gobelin_des_mines", 10)
	for cas in [["MARCHE", "dix qui tapent sur le tombeau"], ["TOUCHE", "dix sonnés"]]:
		await _rien_autour()
		_poser(gobelins, COLLE)
		for gobelin in gobelins:
			gobelin.etat = gobelin.Etat[cas[0]]
		await _secondes(2.5)
		_verifier(_vus.is_empty(), "%s : rien %s" % [cas[1], _noms()])
	await _rien_autour()
	_poser(_de_la_sorte("gobelin_archer", 7), COLLE)
	_entourer(2)
	await _secondes(2.5)
	_verifier(not _vu("bientot_agrippe") and not _vu("alerte") and _vu("feroce"), "les archers : seulement dans le nombre qui rend féroce %s" % [_noms()])
	await _rien_autour()
	_poser(_de_la_sorte("troll", 1) + _de_la_sorte("grand_troll", 1), COLLE)
	_entourer(2)
	await _secondes(1.0)
	_verifier(_vus.is_empty(), "ni le troll ni le grand troll %s" % [_noms()])
	await _rien_autour()
	for gobelin: Node3D in _poser(gobelins, COLLE):
		gobelin.global_position.y -= 2.1
	await _secondes(2.5)
	_verifier(_vus.is_empty(), "dix, deux mètres plus bas : rien %s" % [_noms()])


# --- Les sorties ---------------------------------------------------------------------

func _les_neuf_melanges() -> void:
	print("\n-- Les sorties, les neuf mélanges --")
	for arme in STYLES:
		for tenue in STYLES:
			_joueur.personnage.definir_niveau(1)
			await _porter(arme, tenue)
			var barre: Array = _joueur.personnage.sorts.obtenir_barre()
			var appris: int = barre.filter(func(id: String) -> bool: return id != "").size()
			_joueur.personnage.definir_niveau(10)
			var rates := []
			for case in range(6):
				await _rien_autour()
				_combat.pouvoirs.remplir_la_jauge()
				_entourer(3)
				await _secondes(0.6)
				var tenu: bool = _foule.est_agrippe()
				var parti: bool = _combat.lancer_case(case)
				if not tenu or not parti or _foule.est_agrippe() != (case == 0) \
						or case > 0 and (_vus[-1][1] != "libere" or _vus[-1][2] != [true]):
					rates.append([case + 1, barre[case], tenu, parti, _foule.est_agrippe()])
			_verifier(appris == 5 and rates.is_empty(), "arme %s, tenue %s : cinq sorts au niveau 1, les touches 2 à 6 libèrent, pas la 1 %s" % [arme, tenue, rates])
	_joueur.personnage.definir_niveau(1)


func _sans_sortie() -> void:
	print("\n-- Aucune sortie apprise --")
	await _porter("guerrier", "guerrier")
	await _rien_autour()
	_joueur.desequiper("torse")
	for i in 2:
		await physics_frame
	_entourer(12)
	await _secondes(4.0)
	_verifier(not _vu("bientot_agrippe") and not _vu("alerte") and not Etourdissement.est_etourdi(_heros), "sans tenue : ni agrippé ni renversé %s" % [_noms()])
	await _porter("guerrier", "guerrier")


# --- Règle 3 : encerclé, renversé ----------------------------------------------------

func _encercle() -> void:
	print("\n-- Encerclé, ils le renversent --")
	for cas in [[1, 1.2], [5, 1.0]]:
		await _rien_autour()
		_vagues.numero = cas[0]
		var depart := _temps
		_entourer(8, 2.1)
		await _secondes(cas[1] + 0.8 + 0.3)
		var alerte := _quand("alerte")
		var chute := _quand("renverse")
		_verifier(absf(alerte - depart - cas[1]) <= 0.15, "manche %d : prévenu après %.2f s" % [cas[0], alerte - depart])
		_verifier(absf(chute - alerte - 0.8) <= 0.04, "à terre %.2f s plus tard" % (chute - alerte))
		_verifier(_foule.a_terre() and Etourdissement.est_etourdi(_heros), "il est au sol")
	_vagues.numero = 1
	var dits: Array = _vus.filter(func(vu: Array) -> bool: return vu[1] == "renverse")[0][2]
	_verifier(dits == [8, 1.8], "renversé par 8, pour 1,8 s %s" % [dits])
	var texte: Label = _heros.get_node("Etourdissement")._texte
	_verifier(texte.text.begins_with("Renversé"), "« %s »" % texte.text)
	_verifier(not _foule.laisse_lever_une_masse(), "aucun troll ne lève sa masse sur lui")
	Etourdissement.lever(_heros)
	Etourdissement.appliquer(_heros, 1.0)
	_verifier(texte.text.begins_with("Étourdi"), "un autre coup : « %s »" % texte.text)


func _le_cercle_ouvert() -> void:
	print("\n-- Le cercle ouvert --")
	for cas in [["un mur au nord", PI, 0.0], ["un mur à l'est", PI, PI / 2.0], ["un quart de tour libre", TAU * 0.74, 0.3]]:
		await _rien_autour()
		_entourer(12, 2.1, cas[1], cas[2])
		await _secondes(4.0)
		_verifier(not _vu("alerte") and not Etourdissement.est_etourdi(_heros), "%s : jamais renversé" % cas[0])
	await _rien_autour()
	_entourer(5, 2.1)
	await _secondes(3.0)
	_verifier(not _vu("alerte"), "à cinq non plus")
	await _rien_autour()
	var gobelins := _entourer(8, 2.1)
	await _secondes(1.7)
	_verifier(_foule.en_alerte(), "à huit, l'alerte commence")
	gobelins[0].global_position = AU_LOIN
	gobelins[1].global_position = AU_LOIN
	await _secondes(0.15)
	_verifier(not _foule.en_alerte() and _noms()[-1] == "alerte_finie", "une ouverture, et elle s'arrête %s" % [_noms()])
	await _secondes(1.0)
	_verifier(not Etourdissement.est_etourdi(_heros), "il reste debout")
	await _rien_autour()
	_entourer(8, 2.1)
	await _secondes(1.7)
	_combat.lancer_case(1)
	_verifier(not _foule.en_alerte() and _noms()[-1] == "alerte_finie", "un sort des touches 2 à 6 l'arrête aussi")
	await _rien_autour()
	_entourer(8, 2.1)
	await _secondes(1.75)
	_heros.s_elancer(_heros.force_saut)
	await _secondes(0.4)
	_verifier(not _heros.is_on_floor() and not _foule.a_terre(), "en l'air, il ne tombe pas")
	await _secondes(0.7)
	_verifier(_foule.a_terre(), "un simple saut ne le sauve pas")


func _au_sol() -> void:
	print("\n-- À terre, puis debout --")
	await _rien_autour()
	var gobelins := _entourer(8, 2.1)
	await _secondes(2.3)
	for gobelin in gobelins:
		gobelin._impact_dans = 0.3
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(30)
	_combat.recevoir_degats(1000, false, "un gobelin")
	_verifier(_foule.a_terre() and _joueur.personnage.obtenir_pv() <= 0, "à terre, on peut mourir")
	_joueur.personnage.immortel = true
	await _secondes(0.1)
	_verifier(not _foule.a_terre() and not _foule.est_feroce(), "mort, plus rien ne presse")
	await _ouvrir_encore()
	gobelins = _entourer(8, 2.1)
	await _secondes(2.3)
	for gobelin in gobelins:
		gobelin._impact_dans = 0.3
	var chute := _quand("renverse")
	await _secondes(1.8)
	var debout := _quand("releve")
	_verifier(absf(debout - chute - 1.8) <= 0.04 and not Etourdissement.est_etourdi(_heros), "relevé après %.2f s" % (debout - chute))
	_verifier(gobelins.all(func(e: Node3D) -> bool: return e._impact_dans < 0.0 and absf(e._poussee.length() * e.DUREE_POUSSEE - 2.5) < 0.01),
		"la foule recule de 2,5 m, ses coups partis sont annulés")
	_verifier(gobelins.all(func(e: Node3D) -> bool: return e.marche.en_poursuite() and e.marche._rancune > 5.0),
		"elle lui en veut encore : dans le tombeau, un têtu ne voit qu'à 2,5 m et l'oublierait")
	var libre := -1.0
	while _temps < debout + 2.0 and libre < 0.0:
		_vagues._avant_le_suivant = 0.0
		if _vagues._prendre_une_place(gobelins[0]):
			libre = _temps - debout
		await _secondes(IMAGE)
	_verifier(absf(libre - 1.0) <= 0.05, "personne ne frappe pendant %.2f s" % libre)
	_verifier(not _vu("agrippe"), "ni n'agrippe")
	while _temps < debout + 9.0 and _noms().count("renverse") < 2:
		await _secondes(IMAGE)
	var encore: float = _vus.filter(func(vu: Array) -> bool: return vu[1] == "renverse")[-1][0] - debout
	_verifier(encore >= 6.0 and encore < 7.5, "renversé à nouveau après %.1f s, pas avant 6" % encore)
	await _rien_autour()
	_entourer(8, 2.1)
	await _secondes(2.3)
	_verifier(_foule.a_terre() and not _combat.lancer_case(2), "à terre, la touche 3 ne part pas")
	_verifier(_combat.lancer_case(4) and not _foule.a_terre() and not Etourdissement.est_etourdi(_heros) and "releve" in _noms(), "la touche 5 le relève")


# Après une mort : la même carte, la même foule, un héros vivant.
func _ouvrir_encore() -> void:
	await _ouvrir_la_mine()
	_foule = _vagues._foule
	for signal_: Dictionary in _foule.get_script().get_script_signal_list():
		_foule.connect(signal_["name"], _noter.bind(signal_["name"]))
	await _rien_autour()


# --- Ce qui le protège ---------------------------------------------------------------

func _proteges() -> void:
	print("\n-- Ce qui protège --")
	for cas in [["guerrier", 4, 1.9, "le bouclier"], ["elfe", 4, 2.9, "l'esquive"], ["mage", 4, 2.9, "la bulle"],
			["guerrier", 5, 4.0, "le Géant"], ["elfe", 5, 4.0, "la pluie de flèches"], ["mage", 5, 4.0, "la pluie de météores"]]:
		_joueur.personnage.definir_niveau(10)
		await _porter(cas[0], cas[0])
		await _rien_autour()
		_combat.pouvoirs.remplir_la_jauge()
		_entourer(12)
		await _secondes(0.3)
		var parti: bool = _combat.lancer_case(cas[1])
		_vus.clear()
		_entourer(12)
		var fin := _temps + float(cas[2])
		while _temps < fin:
			await _secondes(0.1)
			_entourer(12)
		_verifier(parti and not _vu("bientot_agrippe") and not _vu("alerte"), "%s : aucun compteur ne monte %s" % [cas[3], _noms()])
	_joueur.personnage.definir_niveau(1)
	await _porter("guerrier", "guerrier")
	await _rien_autour()
	_combat.lancer_case(4)
	_entourer(3)
	while _combat.bouclier_leve():
		await _secondes(IMAGE)
	var baisse := _temps
	await _secondes(1.2)
	_verifier(_quand("bientot_agrippe") - baisse >= 0.45, "bouclier baissé : un répit de %.2f s" % (_quand("bientot_agrippe") - baisse))
	await _rien_autour()
	Etourdissement.appliquer(_heros, 3.0)
	_entourer(12)
	await _secondes(2.8)
	_verifier(not _vu("bientot_agrippe") and not _vu("alerte"), "déjà étourdi par autre chose : rien ne s'ajoute")


func _le_bond() -> void:
	print("\n-- Sauter dedans --")
	await _porter("elfe", "elfe")
	await _rien_autour()
	_entourer(10, 2.1)
	await _secondes(0.6)
	_verifier(_combat.lancer_case(2), "le bond part")
	_vus.clear()
	_entourer(10, 2.1)
	await _secondes(0.3)
	_vus.clear()
	var haut := 0.0
	while not _heros.is_on_floor():
		await _secondes(IMAGE)
		haut = maxf(haut, _heros.global_position.y)
	_entourer(10)
	var arrivee := _temps
	_verifier(haut > 5.0 and not _vu("bientot_agrippe") and not _vu("alerte"), "à %.0f m au-dessus d'eux : rien %s" % [haut, _noms()])
	await _secondes(2.0)
	_verifier(_quand("bientot_agrippe") - arrivee >= 0.95, "au sol : %.2f s avant qu'ils l'attrapent" % (_quand("bientot_agrippe") - arrivee))
	for cas in [["elfe", 3, "le coup de dague"], ["guerrier", 2, "la charge"], ["mage", 2, "la téléportation"]]:
		await _porter(cas[0], cas[0])
		await _rien_autour()
		_combat.lancer_case(cas[1])
		while _combat.pouvoirs.en_elan():
			await _secondes(IMAGE)
		arrivee = _temps
		_entourer(8)
		await _secondes(3.2)
		_verifier(_quand("alerte") - arrivee >= 2.1 and _quand("bientot_agrippe") - arrivee >= 0.95,
			"après %s : %.1f s avant d'être agrippé, %.1f s avant l'alerte" % [cas[2], _quand("bientot_agrippe") - arrivee, _quand("alerte") - arrivee])


func _le_tourbillon() -> void:
	print("\n-- Le Tourbillon calme la foule --")
	await _porter("mage", "mage")
	await _rien_autour()
	var gobelins := _entourer(10, 2.6)
	for gobelin in gobelins:
		gobelin.set_physics_process(true)
	_verifier(_combat.lancer_case(3), "il part")
	await _secondes(0.1)
	_vus.clear()
	var sonnes := 0.0
	while gobelins.any(func(e: Node3D) -> bool: return e.etat == e.Etat.TOUCHE) and sonnes < 6.0:
		await _secondes(IMAGE)
		sonnes += IMAGE
	_verifier(sonnes > 2.5 and not _vu("bientot_agrippe") and not _vu("alerte"), "dix sonnés %.1f s, collés à lui : ni agrippé ni renversé %s" % [sonnes, _noms()])


# --- Les trolls ----------------------------------------------------------------------

func _les_trolls() -> void:
	print("\n-- Les trolls --")
	await _porter("guerrier", "guerrier")
	await _rien_autour()
	var troll: Node3D = _de_la_sorte("troll", 1)[0]
	var gobelins := _entourer(9, 1.5)
	await _secondes(0.6)
	_verifier(_foule.est_agrippe(), "agrippé")
	troll.global_position = _heros.global_position + Vector3(2.5, 0.0, 0.0)
	_verifier(_vagues._prendre_une_place(troll), "le troll peut lever sa masse")
	troll.coup_leve.lever(_heros.global_position - troll.global_position)
	await _secondes(0.15)
	_verifier(not _foule.est_agrippe(), "elle est levée au-dessus de lui : la foule le lâche")
	_vus.clear()
	_entourer(9, 1.5)
	await _secondes(3.0)
	_verifier(not _vu("agrippe") and not _vu("alerte"), "et ne le reprend pas %s" % [_noms()])
	for reste in [[0.9, true], [0.75, false], [0.3, false], [0.12, false], [0.05, true]]:
		troll.coup_leve._reste = reste[0]
		_vagues._avant_le_suivant = 0.0
		var arrive: float = gobelins[0].delai_impact - reste[0]
		_verifier(_vagues._prendre_une_place(gobelins[0]) == reste[1], "un coup %.2f s %s la masse : %s" % [absf(arrive), "avant" if arrive < 0.0 else "après", "oui" if reste[1] else "non"])
	troll.coup_leve.baisser()
	await _secondes(2.0)
	_verifier(_vu("alerte"), "baissée : le cercle reprend")
	var grand: Node3D = _de_la_sorte("grand_troll", 1)[0]
	await _secondes(0.6)
	_verifier(_foule.a_terre() and not _vagues._prendre_une_place(troll), "à terre, le troll attend")
	grand.global_position = _heros.global_position + Vector3(0.0, 0.0, -9.0)
	grand.charger(Vector3.BACK, 9.0)
	_verifier(grand.charge == grand.Charge.AUCUNE, "le grand troll aussi : pas de charge sur un héros à terre")
	while _foule.a_terre():
		await _secondes(IMAGE)
	grand.charger(Vector3.BACK, 9.0)
	_verifier(grand.charge == grand.Charge.ANNONCE, "debout, il peut la lancer")
	grand._annuler_la_charge()
	await _rien_autour()
	_entourer(9, 1.5)
	troll.global_position = _heros.global_position + Vector3(20.0, 0.0, 0.0)
	troll.coup_leve.lever(Vector3.RIGHT)
	troll.coup_leve._reste = 0.5
	_vagues._avant_le_suivant = 0.0
	_verifier(_vagues._prendre_une_place(gobelins[0]), "une masse levée à 20 m de lui ne fait taire personne")
	troll.coup_leve.baisser()
	await _rien_autour()
	_entourer(9, 1.5)
	while not _foule.en_alerte() or _foule._chute_dans > 0.03:
		await _secondes(IMAGE)
	troll.global_position = _heros.global_position + Vector3(2.5, 0.0, 0.0)
	troll.coup_leve.lever(Vector3.LEFT)
	_foule._compte_dans = 0.1
	await _secondes(0.15)
	_verifier(not _foule.a_terre(), "une masse levée au tout dernier moment : il reste debout pour en sortir")
	await _rien_autour()
	_entourer(9, 1.5)
	await _secondes(0.6)
	grand.charge = grand.Charge.ANNONCE
	await _secondes(0.15)
	_verifier(not _foule.est_agrippe(), "le grand troll annonce sa charge : lâché")
	grand.charge = grand.Charge.COURSE
	_vus.clear()
	_entourer(9, 1.5)
	await _secondes(2.5)
	_verifier(not _vu("agrippe") and not _vu("alerte"), "il court : ni agrippé ni renversé %s" % [_noms()])
	grand.charge = grand.Charge.AUCUNE


# --- Règle 4 : féroces ---------------------------------------------------------------

func _feroces() -> void:
	print("\n-- Nombreux, ils deviennent féroces --")
	await _rien_autour()
	var gobelins := _entourer(7, 3.6)
	await _secondes(0.3)
	_verifier(not _foule.est_feroce(), "à sept, non")
	gobelins = _entourer(8, 3.6)
	await _secondes(0.3)
	var enrage := func(e: Node3D) -> bool: return is_equal_approx(e.marche.course, e.get_meta("course") * 1.3) and e.vitesse == e.marche.course \
		and is_equal_approx(e.cadence_attaque, e.get_meta("cadence") / 1.25)
	_verifier(_foule.est_feroce() and _vu("feroce") and gobelins.all(enrage), "à huit, ils courent à %.1f m/s et frappent toutes les %.2f s" % [gobelins[0].marche.course, gobelins[0].cadence_attaque])
	_verifier(is_equal_approx(_foule.rythme(), 1.25) and _foule.espacement() < Danger.CADENCE / 8.0 * 0.9, "leurs coups sont plus serrés")
	var venus := _de_la_sorte("gobelin_des_mines", 9)
	venus[8].global_position = _heros.global_position + Vector3(12.0, 0.0, 0.0)
	venus[8]._changer_etat(venus[8].Etat.POURSUITE)
	var presse: Node3D = _de_la_sorte("gobelin_rapide", 1)[0]
	presse.global_position = venus[8].global_position
	presse._changer_etat(presse.Etat.POURSUITE)
	await _secondes(0.15)
	_verifier(enrage.call(venus[8]), "un nouveau venu aussi, même encore loin")
	_verifier(presse.marche.course == maxf(presse.get_meta("course"), 11.0), "jamais plus de 11 m/s (%.1f)" % presse.marche.course)
	for gobelin in gobelins.slice(5):
		gobelin.global_position = AU_LOIN
	await _secondes(0.3)
	_verifier(_foule.est_feroce(), "à cinq, ils le restent")
	gobelins[0].global_position = AU_LOIN
	await _secondes(0.3)
	var rendu := func(e: Node3D) -> bool: return e.marche.course == e.get_meta("course") and e.cadence_attaque == e.get_meta("cadence")
	_verifier(not _foule.est_feroce() and _vu("calme") and (venus + [presse]).all(rendu) and gobelins[1].vitesse == gobelins[1].marche.course, "à quatre, ils se calment, tout est rendu")
	_entourer(12, 3.6)
	await _secondes(0.3)
	_verifier(_foule.est_feroce(), "ils reviennent")
	_foule.oublier()
	_verifier(_vagues.ennemis_vivants().all(rendu), "le héros tombé ou la manche finie : tout est rendu aussi")


# --- Règle 1 : ils frappent tous -------------------------------------------------------

func _ils_frappent_tous() -> void:
	print("\n-- Ils frappent tous --")
	await _rien_autour()
	var gobelins := _entourer(20)
	await _secondes(0.3)
	var acceptes := gobelins.filter(func(e: Node3D) -> bool:
		_vagues._avant_le_suivant = 0.0
		return _vagues._prendre_une_place(e))
	_verifier(acceptes.size() == 20, "les %d frappent, plus de limite" % acceptes.size())
	_verifier(not _vagues._prendre_une_place(gobelins[0]) and is_equal_approx(_vagues._avant_le_suivant, _foule.espacement()), "jamais deux au même instant, %.3f s entre deux" % _foule.espacement())
	var heros: Personnage = _joueur.personnage
	var ancien := func(e: Node3D) -> int: return Danger.coup_recu(e.get_meta("coup"), heros.reduction_armure(), heros.obtenir_pv_max(), e.get_meta("special"))
	var attendu := Danger.coup_recu(Danger.coup_de_foule(gobelins[0].get_meta("coup"), 1, 20, _foule.rythme(), heros.obtenir_pv_max()),
		heros.reduction_armure(), heros.obtenir_pv_max(), false)
	Assaut.reglages()["foule_qui_presse"]["renverse"]["vie_gardee"] = 0.1
	heros.definir_pv(50)
	_foule._au_sol = true
	var garde: bool = not _foule.laisse_frapper()
	heros.definir_pv(500)
	garde = garde and _foule.laisse_frapper()
	_foule._au_sol = false
	Assaut.reglages()["foule_qui_presse"]["renverse"]["vie_gardee"] = 0.0
	_verifier(garde, "le réglage vie_gardee, s'il sert un jour : à terre et presque mort, plus personne ne frappe")
	_verifier(_foule.au_contact() == 20 and _vagues._coup_final(gobelins[0]) == attendu, "chacun retire %d, à vingt (%d avant, à huit)" % [attendu, ancien.call(gobelins[0])])
	for sorte in ["gobelin_archer", "troll", "grand_troll"]:
		var autre: Node3D = _de_la_sorte(sorte, 1)[0]
		_verifier(_vagues._coup_final(autre) == ancien.call(autre), "%s : son coup ne change pas" % sorte)
	var intrus: Node3D = gobelins[19]
	_vagues._vivants.erase(intrus)
	_verifier(_vagues._coup_final(intrus) == ancien.call(intrus), "un ennemi qui n'est pas de la manche non plus")
	_vagues._vivants.append(intrus)


# --- Pour de vrai ----------------------------------------------------------------------

# Dix gobelins libres, un héros immobile et sans armure, avec ses cinq sorts : « rester au
# milieu tue en 2 ou 3 secondes », et 0,6 s de plus avant le premier coup.
func _pour_de_vrai() -> void:
	print("\n-- Pour de vrai : dix gobelins, sans bouger, sans armure --")
	var barre: Array = _joueur.personnage.sorts.obtenir_barre()
	for emplacement in ["torse", "casque", "bouclier"]:
		_joueur.desequiper(emplacement)
	await _secondes(0.1)
	_joueur.personnage.sorts.remplacer(barre)
	await _rien_autour()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_joueur.personnage.immortel = false
	var gobelins := _entourer(10, 2.4)
	for gobelin in gobelins:
		gobelin.set_meta("coup", Danger.coup(1, 1, gobelin.donnees["degats"]))
		gobelin.set_physics_process(true)
	var depart := _temps
	while _joueur.personnage.est_vivant() and _temps < depart + 30.0:
		await _secondes(IMAGE)
	var duree := _temps - depart
	_verifier(_vu("agrippe") and _vu("alerte") and _vu("renverse"), "agrippé, prévenu, renversé %s" % [_noms()])
	_verifier(duree >= 2.0 and duree <= 3.6, "mort en %.1f s" % duree)
	await _secondes(0.2)
	_verifier(_combat.facteur_vitesse() == 1.0 and not _foule.est_feroce(), "et la foule se calme")
