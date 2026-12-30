extends SceneTree
## =============================================================================
## test_coup_donne.gd — Tout coup du héros passe par un seul signal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coup_donne.gd

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Mission := preload("res://scripts/mission.gd")
const Explosion := preload("res://scripts/explosion.gd")
## Les seuls à avoir le droit d'appeler subir_degats() : le coup lui-même, et ce qui
## ne vient pas d'un coup du héros (/kill, la fin du Sorcier, son orbe qu'on lui renvoie et
## notre ombre qui le frappe, la fin du Phénix une fois son œuf brisé, la troisième chute
## hors de la carte, et la chute d'un ennemi, qui écrit sa propre ligne au journal :
## test_chute_des_ennemis.gd).
const PERMIS := ["coup_donne.gd", "commande_kill.gd", "mort_du_sorcier.gd", "vide.gd", "ton_ombre.gd",
	"plateforme_feu.gd", "hors_carte.gd", "degats_de_chute.gd",
	"mise_a_terre.gd",  # celle-ci : un ennemi soufflé hors de la carte
	"mission.gd"]  # Mission.blesser(), un autre que le héros : _tester_un_autre_que_le_heros()

var _echecs := 0
var _recus: Array = []


## Une cible sans fiche de personnage (un nœud à casser, par exemple).
class Caisse:
	extends Node3D
	func subir_degats(_montant: int) -> void:
		pass


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Joueur").coup_donne.connect(func(cible: Node3D, sort: String, voulu: int, pris: int, evite: String, _critique: bool) -> void:
		_recus.append([cible, sort, voulu, pris, evite]))
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_tester_les_mesures()
	_tester_un_autre_que_le_heros()
	_tester_le_dragon()
	await _tester_les_sorts()
	_tester_le_code()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _un_squelette() -> Node3D:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and str(e.get("id_pnj")).begins_with("squelette_"))[0]


func _dernier() -> Array:
	return _recus.back().slice(1) if not _recus.is_empty() else []


func _tester_les_mesures() -> void:
	print("-- Ce que dit le signal --")
	var cible := _un_squelette()
	var debug := root.get_node("Debug")
	cible.personnage.definir_pv_max(100)
	cible.personnage.definir_pv(100)
	debug.annoncer_coup("foudre")
	CoupDonne.porter(cible, 30)
	_verifier(_dernier() == ["foudre", 30, 30, ""], "coup normal : %s" % [_dernier()])
	CoupDonne.porter(cible, 0)
	_verifier(_recus.size() == 1, "coup de 0 : rien")
	CoupDonne.porter(cible, 500)
	_verifier(_dernier() == ["foudre", 500, 70, ""] and not cible.est_vivant(),
		"coup qui tue : la force, et la vie qui restait : %s" % [_dernier()])
	CoupDonne.porter(cible, 40)
	_verifier(_dernier() == ["foudre", 40, 0, "déjà mort"], "sur un corps : %s" % [_dernier()])
	var mannequin: Node3D = get_nodes_in_group("ennemis").filter(
		func(e: Node) -> bool: return e.get("ne_perd_jamais_de_vie") == true)[0]
	Explosion.blesser(mannequin, 25)
	_verifier(_dernier() == ["foudre", 25, 0, "mannequin"], "mannequin : %s" % [_dernier()])
	var caisse := Caisse.new()
	current_scene.add_child(caisse)
	CoupDonne.porter(caisse, 12)
	_verifier(_dernier() == ["foudre", 12, 12, ""], "sans fiche de personnage : %s" % [_dernier()])
	caisse.free()
	var avant := _recus.size()
	Explosion.blesser(get_first_node_in_group("joueur"), 10)
	_verifier(_recus.size() == avant, "un coup reçu par le héros n'est pas un coup donné")


## Un allié, une échelle qui tombe : le coup porte et s'écrit, sans passer pour un coup du héros.
func _tester_un_autre_que_le_heros() -> void:
	print("-- Le coup d'un autre --")
	var cible := _un_squelette()
	cible.personnage.definir_pv_max(100)
	cible.personnage.definir_pv(100)
	var lignes: Array[String] = []
	var ecoute := func(ligne: String) -> void: lignes.append(ligne)
	var debug := root.get_node("Debug")
	debug.ligne_notee.connect(ecoute)
	var avant := _recus.size()
	Mission.blesser(cible, 30, "échelle", "chute avec elle")
	debug.ligne_notee.disconnect(ecoute)
	_verifier(cible.personnage.obtenir_pv() == 70 and _recus.size() == avant,
		"exactement 30 de vie en moins, rien au compte du héros")
	_verifier(lignes.any(func(l: String) -> bool: return "échelle blesse %s : chute avec elle, 30 de vie" % debug.id_de(cible) in l),
		"le journal dit qui et avec quoi : %s" % [lignes])


func _tester_le_dragon() -> void:
	print("-- Dragon volant : hors d'atteinte, palier --")
	var dragon: Node3D = preload("res://scripts/dragon_cible.gd").new(
		{"famille": "dragon", "points_de_vie": 100})
	current_scene.add_child(dragon)
	CoupDonne.porter(dragon, 20)
	_verifier(_dernier().slice(1) == [20, 0, "hors d'atteinte"], "en l'air : %s" % [_dernier()])
	dragon.touchable = true
	dragon.plancher = 90
	CoupDonne.porter(dragon, 20)
	_verifier(_dernier().slice(1) == [20, 10, ""], "arrêté au palier : %s" % [_dernier()])
	CoupDonne.porter(dragon, 20)
	_verifier(_dernier().slice(1) == [20, 0, "palier"], "au palier : %s" % [_dernier()])
	dragon.free()


## Les vraies attaques, lancées comme en jeu.
func _tester_les_sorts() -> void:
	print("-- Chaque attaque du héros --")
	var joueur: CharacterBody3D = get_first_node_in_group("joueur")
	var combat: Node = joueur.get_node("CombatJoueur")
	combat.sans_recharge = true
	joueur.set_physics_process(false)
	joueur.global_position = Vector3(-60.0, 1.0, 40.0)
	var cible := _un_squelette()
	cible.global_position = joueur.global_position + joueur.devant() * 1.6
	cible.personnage.definir_pv_max(100000)
	await physics_frame
	joueur.get_node("Ciblage").choisir(cible)
	for id: String in ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]:
		while combat.en_action():
			await physics_frame
		cible.personnage.definir_pv(100000)
		_recus.clear()
		var parti: bool = combat.lancer(id)
		for i in 240:
			await physics_frame
			if _recus.any(func(c: Array) -> bool: return c[1] == id):
				break
		# Le coup automatique frappe la même cible entre-temps : il compte aussi.
		var a_lui := _recus.filter(func(c: Array) -> bool: return c[0] == cible)
		var total := 0
		for coup: Array in a_lui:
			total += coup[3]
		_verifier(parti and a_lui.any(func(c: Array) -> bool: return c[1] == id and c[3] > 0)
			and total == 100000 - cible.personnage.obtenir_pv(),
			"%s : %s, et c'est bien la vie perdue" % [id, a_lui.map(func(c: Array) -> Array: return c.slice(1))])


## Un appel direct à subir_degats() donnerait un coup que ni les chiffres ni le
## journal ne verraient : passer par CoupDonne.porter() ou Explosion.blesser().
func _tester_le_code() -> void:
	print("-- Aucun coup en cachette --")
	var fautes: Array = []
	for fichier in _scripts("res://scripts"):
		if fichier.get_file().begins_with("test_") or fichier.get_file() in PERMIS:
			continue
		var numero := 0
		for ligne in FileAccess.get_file_as_string(fichier).split("\n"):
			numero += 1
			if ligne.contains(".subir_degats(") and not ligne.strip_edges().begins_with("#"):
				fautes.append("%s:%d" % [fichier.get_file(), numero])
	_verifier(fautes.is_empty(), "personne d'autre n'appelle subir_degats() : %s" % [fautes])


func _scripts(dossier: String) -> Array:
	var trouves := Array(DirAccess.get_files_at(dossier)).filter(
		func(f: String) -> bool: return f.ends_with(".gd")).map(func(f: String) -> String: return dossier + "/" + f)
	for sous in DirAccess.get_directories_at(dossier):
		trouves += _scripts(dossier + "/" + sous)
	return trouves
