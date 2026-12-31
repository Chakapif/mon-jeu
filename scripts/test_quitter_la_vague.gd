extends SceneTree
## =============================================================================
## test_quitter_la_vague.gd — Quitter ne sauve pas, et ne punit pas (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quitter_la_vague.gd
## La partie passe par le vrai fichier : la carte est quittée, le Joueur remis à neuf,
## puis la carte rouverte.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const ELEPHANT := "elephant_guerre"
const CHEMIN := "user://test_quitter_la_vague.json"
const LOIN := Vector3(0.0, 1.0, 200.0)

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(s: float, increvable := true) -> void:
	for i in ceili(s * 60.0):
		if increvable and _joueur.personnage.est_vivant():
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		var choix := current_scene.get_node_or_null("EcranChoix")
		if choix != null and choix.est_ouvert():
			choix._ouvert_depuis = 10.0
			choix.choisir(0)
		await physics_frame


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _ouvrir() -> void:
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	# Les squelettes de la carte tueraient le héros blessé pendant les mesures.
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("marche") == null and "id_pnj" in ennemi and ennemi.id_pnj.begins_with("squelette"):
			ennemi.queue_free()
	for i in 1200:
		await physics_frame
		if _vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel


func _quitter_et_revenir() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.conclure()
	await _aller("res://scenes/accueil.tscn")
	sauvegarde.fermer_carte()  # le Joueur redevient neuf
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	sauvegarde.chemin = CHEMIN
	sauvegarde.demarrer()
	await _ouvrir()


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()
	_joueur.quetes.passer("quete_premiers_os")
	await _en_pleine_vague(5, 1)
	await _en_pleine_vague(14, 1)
	await _en_pleine_vague(34, 3)
	await _entre_deux_vagues()
	await _foule_abimee()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tuer(ennemi: Node) -> void:
	ennemi.coup_subi = Callable()
	ennemi.subir_degats(ennemi.personnage.obtenir_pv())


func _photo() -> Array:
	var foule: Array = _vagues.ennemis_vivants().map(func(e: Node) -> Array:
		return [e.get_meta("sorte"), e.global_position.x, e.global_position.z, float(e.personnage.obtenir_pv()) / e.pv_max])
	foule.sort_custom(func(a: Array, b: Array) -> bool: return a[1] + a[2] * 1000.0 < b[1] + b[2] * 1000.0)
	return foule


func _en_pleine_vague(numero: int, fois: int) -> void:
	print("\n-- Quitter à la vague %d, %d fois --" % [numero, fois])
	_vagues.arreter()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.prochaine = numero
	_joueur.quetes.abandonner("quete_vagues")
	_joueur.quetes.accepter("quete_vagues")
	_corps.global_position = LOIN
	await _secondes(8.0)
	var total: int = _vagues._total
	var tues := 0
	for e in _vagues.ennemis_vivants().slice(0, 3):
		_tuer(e)
		tues += 1
	var blesse: Node = _vagues.ennemis_vivants()[0]
	blesse.personnage.definir_pv(roundi(blesse.pv_max * 0.4))
	var dedans: Node = _vagues.ennemis_vivants()[1]
	dedans.global_position = Vector3(75.0, 0.2, 8.0)
	_joueur.assaut.vie = 0.6
	await _secondes(0.6)
	for tour in fois:
		_joueur.personnage.definir_pv(300)
		var avant := _photo()
		var vie: float = _joueur.assaut.vie
		var ou := _corps.global_position
		await _quitter_et_revenir()
		await _secondes(1.2, false)
		var apres := _photo()
		var pareils := avant.size() == apres.size()
		var ecart := 0.0
		# Les mêmes sortes, les mêmes blessures, et chacun a son semblable là où il était.
		var fiche := func(e: Array) -> String: return "%s %.1f" % [e[0], e[3]]
		var fiches := [avant.map(fiche), apres.map(fiche)]
		fiches[0].sort()
		fiches[1].sort()
		pareils = pareils and fiches[0] == fiches[1]
		for lui in avant:
			ecart = maxf(ecart, apres.filter(func(a: Array) -> bool: return a[0] == lui[0]).map(func(a: Array) -> float:
				return Vector2(a[1] - lui[1], a[2] - lui[2]).length()).reduce(func(m: float, d: float) -> float: return minf(m, d), INF))
		_verifier(_vagues.numero == numero and pareils and ecart < 2.0,
			"%d ennemis avant, %d après, mêmes blessures, à %.1f m près" % [avant.size(), apres.size(), ecart])
		_verifier(absf(_joueur.assaut.vie - vie) < 0.02 and _vagues._total == total and _vagues._abattus == tues,
			"château à %.2f, %d abattus sur %d" % [_joueur.assaut.vie, _vagues._abattus, _vagues._total])
		_verifier(_corps.global_position.distance_to(ou) < 2.0 and _joueur.personnage.obtenir_pv() <= 400, "héros à sa place, à %d points de vie" % _joueur.personnage.obtenir_pv())
		_verifier("Ils t'ont attendu." in _vagues._sous_titre.text and _photo() == apres, "ils attendent qu'il se repère")
		_joueur.assaut.vie = 0.6
		await _secondes(3.5)
		_verifier(_photo() != apres, "puis ils repartent")
	var fin := 0.0
	var archers := 0  # l'éléphant mort, ses deux archers descendent se battre : la vague les compte en plus
	while _vagues.en_cours() and fin < 120.0:
		_joueur.assaut.vie = 0.6
		for e in _vagues.ennemis_vivants():
			_tuer(e)
			tues += 1
			archers += 2 if e.get_meta("sorte") == ELEPHANT else 0
		await _secondes(0.25)
		fin += 0.25
	_verifier(not _vagues.en_cours() and tues == total + archers and _joueur.assaut.prochaine == numero + 1,
		"vague finie : %d tués en tout sur %d, et %d archers descendus" % [tues, total, archers])
	_verifier(_joueur.assaut.foule.is_empty(), "plus rien à reprendre")


func _entre_deux_vagues() -> void:
	print("\n-- Entre deux vagues --")
	_vagues.arreter()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.prochaine = 4
	_joueur.assaut.vie = 0.5
	await _quitter_et_revenir()
	await _secondes(4.0)
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 4 and is_equal_approx(_joueur.assaut.vie, 0.5), "rien ne part, la 4 attend, château à moitié")


func _foule_abimee() -> void:
	print("\n-- Une foule illisible --")
	var bonne := {"vague": 4, "groupes": 9, "temps_s": 9.0, "partis": [0, 1, 2], "vivants": [["squelette_guerrier", 0, 1.0, 2.0, 0.5]]}
	_joueur.assaut.prochaine = 4
	_verifier(_vagues._foule_lisible(bonne) == bonne, "acceptée : %s" % [bonne])
	# Sans « groupes » : écrite quand une vague n'avait que quelques gros paquets.
	for faute in [{"vivants": "tous"}, {"partis": [9]}, {"vivants": [["dragon", 0, 1.0, 2.0, 0.5]]}, {"vague": 3}, {"groupes": 3}, {"groupes": null}]:
		var cas: Dictionary = bonne.merged(faute, true)
		_joueur.quetes.abandonner("quete_vagues")
		_joueur.assaut.prochaine = 4
		_verifier(_vagues._foule_lisible(cas).is_empty(), "refusée : %s" % [cas])
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(1.0)
	_joueur.assaut.vie = 0.3
	_vagues.set_physics_process(false)
	_joueur.assaut.foule = {"vague": 4, "vivants": 12}
	await _quitter_et_revenir()
	await _secondes(5.0)
	_verifier(_vagues.numero == 4 and _vagues._total == 62 and _vagues.ennemis_vivants().size() == 20 and absf(_joueur.assaut.vie - 0.3) < 0.01,
		"la vague reprend depuis son début, le château garde ses dégâts")
	_vagues.commande(PackedStringArray(["stop"]))
