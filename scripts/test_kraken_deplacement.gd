extends SceneTree
## =============================================================================
## test_kraken_deplacement.gd — Se déplacer partout chez le Kraken, sans arrêt ni glissade
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_kraken_deplacement.gd
##
## Un pilote se laisse porter, tourne, monte, descend, freine, dashe, lève sa garde et
## nage, sur chaque courant du circuit. À chaque image, il compare l'allure qu'il
## demandait à celle qu'il a eue : chaque arrêt et chaque glissade qu'il n'a pas
## demandés sont imprimés, avec ce que le journal du jeu en dit.

const SCENE := "res://scenes/boss_final/eau/plateforme.tscn"
const JOUEUR := "res://scenes/player.tscn"
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const LIEU := Vector3(0.0, 600.0, 0.0)
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]
## [nom, touches tenues, geste lancé au début, secondes]
const MANOEUVRES := [
	["porté", [], "", 1.5],
	["à gauche", ["pas_gauche"], "", 1.0],
	["à droite", ["pas_droite"], "", 1.0],
	["monte", ["sauter"], "", 0.8],
	["descend", ["descendre"], "", 0.8],
	["freine", ["reculer"], "", 1.2],
	["en garde", [], "blocage", 1.2],
	["dash", [], "dash", 0.8],
	["dash à gauche", ["pas_gauche"], "dash", 0.8],
	["avance", ["avancer"], "", 1.0],
]

var _monde: Node3D
var _joueur: CharacterBody3D
var _p: PlateformeElement
var _echecs := 0
var _journal: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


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
	await _oursins_traverses()
	await _partout()
	await _freiner()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Ni coup, ni courant qui change, ni obstacle, ni gueule qui s'ouvre : rien que la conduite.
func _ouvrir() -> void:
	if is_instance_valid(_p):
		_p.arreter()
		_p.free()
	_joueur.get_node("StatsVitales").soigner(100000)
	OutilsJoueur.relever(_joueur)
	_p = load(SCENE).instantiate()
	_p.position = LIEU
	_p.miroir = 0
	_monde.add_child(_p)
	_p.fiche = _p.fiche.duplicate(true)
	_p.obstacles.fiche = _p.fiche["obstacles"]
	_p.obstacles.fiche["par_tour"] = 0
	for reglage in _p.fiche["phases"]:
		reglage["rouge_toutes_les_s"] = 0.0
		reglage["jaune_toutes_les_s"] = 0.0
		reglage["bascule_toutes_les_s"] = 0.0
	_p.fiche["gueule"]["toutes_les_s"] = 100000.0
	_p.fiche["traine_s"] = 10000.0
	_journal = []
	_joueur.global_position = _p.arrivee().origin
	_p.demarrer([_joueur], ["air"])
	var images := 0
	while not _p.conduit(_c()) and images < 180:
		await physics_frame
		images += 1


func _c() -> Node3D:
	return _p.conduites.get_child(0)


func _note(texte: String) -> int:
	return _journal.filter(func(ligne: String) -> bool: return texte in ligne).size()


func _relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


# Un oursin attend dans le courant : on le traverse, il ne sert plus de mur.
func _oursins_traverses() -> void:
	print("\n-- Les oursins ne retiennent pas --")
	await _ouvrir()
	var place: Array = _p.oursins.places[0]
	var branche := int(place[0])
	_c().placer(branche, maxf(float(place[1]) - 8.0, 0.5))
	var depart: float = _c().distance
	await _images(60)
	var ou: float = _c().distance if _c().branche == branche else INF
	_verifier(_note("empêché par Oursin") == 0, "porté sur l'oursin, rien ne l'arrête (%d heurts)" % _note("empêché par Oursin"))
	_verifier(ou > float(place[1]) + 3.0, "il est passé au travers : %.1f m → %.1f m, l'oursin à %.1f m" % [depart, ou, float(place[1])])
	_verifier(_note("les oursins ne retiennent pas") >= 1, "le journal dit que les oursins se traversent")


# Chaque manœuvre, sur chaque courant du huit : l'allure tenue, et chaque arrêt non demandé.
func _partout() -> void:
	print("\n-- Partout, chaque geste --")
	await _ouvrir()
	var combat := _joueur.get_node("CombatJoueur")
	var vitesse := float(_c().reglages["vitesse_courant"])
	var arrets := 0
	var images := 0
	for branche: int in _p._plan()["tour"]:
		for m: Array in MANOEUVRES:
			_relacher()
			_c().placer(branche, 3.0)
			await _images(2)
			for touche: String in m[1]:
				Input.action_press(touche)
			if m[2] != "":
				combat._recharges.clear()
				combat.lancer(m[2])
			var lent := 0
			for i in int(float(m[3]) * 60.0):
				await physics_frame
				images += 1
				var c := _c()
				if c.branche < 0 or "reculer" in m[1]:
					continue  # sorti du courant, ou il freine : c'est voulu
				var reel := _joueur.get_real_velocity().length()
				if reel < 0.6 * vitesse * _p.reseau.facteur(c.branche):
					lent += 1
			if lent > 3:
				arrets += 1
				print("    arrêt non demandé : courant %d, « %s », %d images lentes, %s" % [branche, m[0], lent, _c().empeche()])
	_relacher()
	_verifier(arrets == 0, "%d images, aucun arrêt non demandé dans un courant (%d)" % [images, arrets])
	_verifier(_note("empêché par Oursin") == 0, "jamais retenu par un oursin")
	var empeches: Array = _journal.filter(func(l: String) -> bool: return "mouvement empêché" in l)
	print("    ce que le journal a noté : %s" % [empeches.map(func(l: String) -> String: return l.get_slice("empêché par ", 1).get_slice(" :", 0))])
	# En garde, il va aussi vite : la garde ne ralentit pas, le courant ne l'emporte pas plus.
	_c().placer(int(_p._plan()["tour"][0]), 3.0)
	await _images(30)
	var libre := _joueur.get_real_velocity().length()
	combat._recharges.clear()
	combat.lancer("blocage")
	await _images(20)
	var en_garde := _joueur.get_real_velocity().length()
	_verifier(combat.bloque_le_coup() and absf(en_garde - libre) < 1.0,
		"en garde, même allure : %.1f m/s, puis %.1f m/s" % [libre, en_garde])


# Reculer dans un courant le freine, et le journal le dit.
func _freiner() -> void:
	print("\n-- Résister au courant --")
	await _ouvrir()
	var branche := int(_p._plan()["tour"][0])
	_c().placer(branche, 3.0)
	await _images(30)
	var libre := _joueur.get_real_velocity().length()
	Input.action_press("reculer")
	await _images(60)
	var freine := _joueur.get_real_velocity().length()
	var dans: int = _c().branche
	Input.action_release("reculer")
	await _images(60)
	var repart := _joueur.get_real_velocity().length()
	var part := float(_c().reglages["frein_part"])
	_verifier(absf(freine - libre * part) < 2.0 and dans >= 0,
		"reculer freine sans sortir : %.1f m/s → %.1f m/s (voulu %.1f), toujours dans un courant" % [libre, freine, libre * part])
	_verifier(repart > libre - 1.5, "lâché, il repart : %.1f m/s" % repart)
	_verifier(_note("freine dans le courant") == 1 and _note("ne freine plus") == 1, "le journal note le frein, et sa fin")
	_p.arreter()
