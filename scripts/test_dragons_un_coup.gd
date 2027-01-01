extends SceneTree
## =============================================================================
## test_dragons_un_coup.gd — Aucun coup des deux dragons ne tue un héros en pleine vie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragons_un_coup.gd
## Les vraies attaques de Cethiel et de Vorndrak, sur la carte d'essai, contre un héros
## immobile et en pleine vie. D'abord sans le système « coups_plafonnes » : le défaut est
## là, elles tuent. Puis avec : 25 % de la vie au plus, 15 % pour les petites, une seule
## fois par souffle et par charge. Les autres cartes ne changent pas.
## Affiche le tableau des points de vie perdus, avant et après.

const Butin := preload("res://scripts/butin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const PIECES := ["epee", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
	"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme"]
## Un boss est réglé pour un équipement rare du niveau du héros (regle_degats.json).
const HEROS := [["rare", 20], ["rare", 60], ["", 20]]
## Ce que chaque attaque prend, plafonnée.
const PRIX := { "souffle": 0.25, "charge": 0.25, "météorite": 0.15,
	"piqué": 0.25, "mur de feu": 0.15, "flammes du piqué": 0.15 }

var _nb := 0
var _echecs := 0
var _scene: Node
var _heros: CharacterBody3D
var _stats: Node
var _boss: Node3D
var _attaques: Node
var _coups: Array[int] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _lancer() -> void:
	print("=== Aucun coup de dragon ne tue d'un coup ===")
	for couches: String in ["", "essai+jeanzantest", "essai"]:
		Catalogue.choisir_reglages(couches)
		_verifier(Catalogue.systeme_actif("coups_plafonnes") == (couches == "essai"),
			"réglages « %s » : coups %s" % [couches, "plafonnés" if couches == "essai" else "d'origine"])
	var tableau: Array[String] = []
	for plafonne: bool in [false, true]:
		for heros: Array in HEROS:
			await _ouvrir(plafonne, heros[0], heros[1])
			var qui := "niveau %d, %s" % [heros[1], "équipement rare" if heros[0] != "" else "sans équipement"]
			for attaque: String in PRIX:
				var perdu := await _subir(attaque)
				var vie: int = _stats.pv_max
				var part := float(perdu) / vie
				tableau.append("%s | %s | %s | %d sur %d | %.0f %%" % ["après" if plafonne else "avant", qui, attaque,
					perdu, vie, part * 100.0])
				if plafonne:
					_verifier(perdu > 0 and absf(part - float(PRIX[attaque])) < 0.01,
						"%s, %s : %d points de vie sur %d, %.0f %%, il est debout" % [qui, attaque, perdu, vie, part * 100.0])
				elif heros[0] == "":  # la cuirasse du chevalier peut en arrêter la moitié
					_verifier(perdu == vie, "sans le plafond, le défaut est là : %s tue d'un coup (%d sur %d)" % [
						attaque, perdu, vie])
	await _rester_dans_le_feu()
	print("--- points de vie perdus par un seul coup")
	for ligne in tableau:
		print("     ", ligne)
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


## Rester 4 s dans le mur de feu : un coup en entrant, puis un toutes les 1,5 s.
func _rester_dans_le_feu() -> void:
	await _relever_le_heros()
	_personnage().restaurer_tout()
	_attaques._passages.clear()
	_coups.clear()
	for i in 240:
		_attaques._horloge += 1.0 / 60.0
		_attaques._tuer(true, "mur de feu")
	_verifier(_coups.size() == 3 and _stats.pv_courants > 0, "4 s dans le mur de feu : %d coups, il reste %d points de vie sur %d" % [
		_coups.size(), _stats.pv_courants, _stats.pv_max])


func _ouvrir(plafonne: bool, rarete: String, niveau: int) -> void:
	if is_instance_valid(_scene):
		_scene.free()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("coups_plafonnes", plafonne)
	Catalogue.forcer_systeme("duel_dragons", false)  # à deux, les mêmes prix : test_duel_dragons.gd
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var joueur := root.get_node("Joueur")
	joueur.reinitialiser()
	_personnage().gagner_niveaux(niveau - 1)
	if rarete != "":
		for id: String in PIECES:
			var objet: String = Butin.cle(id, rarete, niveau)
			joueur.inventaire.ajouter(objet, 1)
			joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet)
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	var evenement := _scene.find_child("EvenementManche", true, false)
	evenement.reprise_imposee = true
	evenement._rendre("boss")
	evenement._rendre("dragon_volant")
	for nom in ["Ennemis", "BulleEnnemis"]:
		_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	await _images(10)
	_heros = get_first_node_in_group("joueur")
	_stats = _heros.get_node("StatsVitales")
	_stats.blesse.connect(func(pris: int) -> void: _coups.append(pris))
	_boss = get_first_node_in_group("boss")
	_attaques = get_first_node_in_group("dragon_attaques")
	# Ils n'attaquent que quand le test le demande.
	_attaques.set_physics_process(false)
	_boss.set_physics_process(false)
	_boss.get_node("Griffes").process_mode = Node.PROCESS_MODE_DISABLED
	_boss.traque = true
	_boss.etat = _boss.Etat.ATTAQUE


## L'attaque tombe sur le héros en pleine vie. Réponse : le plus gros coup reçu.
func _subir(attaque: String) -> int:
	await _relever_le_heros()
	await _placer(9.0)
	_personnage().restaurer_tout()
	Etourdissement.lever(_heros)
	_attaques._passages.clear()
	_boss._joueur = _heros
	_boss.etat = _boss.Etat.ATTAQUE
	_boss._tourner_vers(_heros.global_position - _boss.global_position)
	_coups.clear()
	match attaque:
		"souffle":
			_boss._cracher()
			for i in 60:
				if _boss.phase != _boss.Phase.SOUFFLE:
					break
				_boss._combattre(1.0 / 60.0, 9.0)
				await physics_frame
		"charge":
			_boss.preparer_charge()
			_boss._charger()
			for i in 120:
				if _boss.phase != _boss.Phase.CHARGE:
					break
				_boss._combattre(1.0 / 60.0, 9.0)
				await physics_frame
		"météorite":
			var salve = _boss._salve
			salve.annuler()
			salve.zones.assign([_heros.global_position])
			salve._ancres = [Node3D.new()]
			salve.add_child(salve._ancres[0])
			salve._meteores = [null]
			salve._exploser(0)
			salve.annuler()
		"piqué":
			_attaques.zone_centre = _heros.global_position
			_attaques._impact()
		"mur de feu":
			_attaques._tuer(true, attaque)
		"flammes du piqué":
			_attaques._tuer(false, attaque)
	if Catalogue.systeme_actif("coups_plafonnes"):
		_verifier(_stats.pv_courants > 0 and _coups.size() == 1, "%s : vivant, touché %d fois" % [attaque, _coups.size()])
	return 0 if _coups.is_empty() else _coups.max()


# Mort au coup d'avant : on attend qu'il soit revenu.
func _relever_le_heros() -> void:
	var retour: Node = _heros.get_node("RetourAuSpawn")
	for i in 3600:
		if _personnage().est_vivant() and not retour.en_cours():
			break
		await physics_frame
	await _images(6)


func _placer(metres: float) -> void:
	for i in 16:
		var point: Vector3 = _attaques._sol(_boss.global_position
			+ Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * metres + Vector3.UP * 3.0)
		if point.y > 0.0 and absf(point.y - _boss.global_position.y) < 1.5:
			_heros.global_position = point + Vector3.UP * 0.1
			break
	_heros.velocity = Vector3.ZERO
	await _images(3)
