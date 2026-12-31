extends SceneTree
## =============================================================================
## test_aides_boss.gd — Au premier échec, une phrase courte dit quoi faire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_aides_boss.gd
##
## aide.gd : une fois par combat et par mécanisme, à l'écran et au journal. Puis chez le
## Kraken : la tentacule, l'étreinte, les obstacles, l'oursin dépassé ou laissé de côté.

const SCENE := "res://scenes/boss_final/eau/plateforme.tscn"
const JOUEUR := "res://scenes/player.tscn"
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Aide := preload("res://scripts/boss_final/commun/aide.gd")
const LIEU := Vector3(0.0, 600.0, 0.0)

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


func _combien(texte: String) -> int:
	return _journal.filter(func(l: String) -> bool: return texte in l).size()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_monde = Node3D.new()
	root.add_child(_monde)
	_joueur = load(JOUEUR).instantiate()
	_joueur.position = Vector3(0.0, 1.0, 0.0)
	_monde.add_child(_joueur)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	await _images(30)
	await _une_fois()
	await _kraken()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _une_fois() -> void:
	print("\n-- Une fois par combat et par mécanisme --")
	var combat := Node.new()
	_monde.add_child(combat)
	var ecran := Ecran.new()
	ecran.name = "ButinJoueur"
	_monde.add_child(ecran)  # à côté du héros, comme dans main.tscn
	_verifier(Aide.dire(combat, _joueur, "foudre/mur"), "la première fois, elle est dite")
	_verifier(ecran.lignes == ["Attire-le sur le mur."], "à l'écran : %s" % [ecran.lignes])
	_verifier(not Aide.dire(combat, _joueur, "foudre/mur"), "la deuxième fois, non")
	_verifier(_combien("montrée (foudre/mur)") == 1 and _combien("déjà dite dans ce combat (foudre/mur)") == 1
		and _combien("sans écran") == 0,
		"le journal dit les deux : montrée, puis déjà dite")
	_verifier(Aide.dire(combat, _joueur, "eau/tentacule"), "un autre mécanisme a sa propre phrase")
	_verifier(not Aide.dire(combat, _joueur, "rien/du_tout"), "un mécanisme sans phrase ne dit rien")
	var autre := Node.new()
	_monde.add_child(autre)
	_verifier(Aide.dire(autre, _joueur, "foudre/mur"), "un nouveau combat la redit")
	var phrases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Aide.PHRASES))
	var longues: Array = phrases.keys().filter(func(k: String) -> bool: return k != "_" and str(phrases[k]).length() > 70)
	_verifier(longues.is_empty(), "toutes courtes (70 lettres au plus) %s" % [longues])
	combat.free()
	autre.free()


# À la place de butin_joueur.gd : ses messages, sans le reste.
class Ecran extends Node:
	var lignes: Array = []

	func message(texte: String, _couleur := Color.WHITE) -> void:
		lignes.append(texte)


# Ni coup, ni courant qui change, ni obstacle, ni gueule qui s'ouvre.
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


func _kraken() -> void:
	print("\n-- Chez le Kraken --")
	await _ouvrir()
	# Passé à côté d'un oursin qui attend, sans le frapper. (Son corps ne doit pas le
	# retenir : chantier-combat-lisible le rend traversable.)
	for e in _p.oursins.elans:
		_joueur.add_collision_exception_with(e.cible)
	var place: Array = _p.oursins.places[0]
	_c().placer(int(place[0]), maxf(float(place[1]) - 8.0, 0.5))
	await _images(60)
	_verifier(_combien("passé sans être frappé") >= 1, "passé à côté d'un oursin sans le frapper : le journal le dit")
	_verifier(_combien("montrée (eau/oursin)") == 1, "et la phrase des oursins est montrée")
	_p.oursins.depasse.emit(0, _c())
	_verifier(_combien("montrée (eau/oursin)") == 1, "un oursin dépassé ensuite : pas deux fois")
	await _images(130)  # la bulle refaite, plus rien ne le protège
	_p._sur_touche(_joueur, "balayage")
	_verifier(_combien("montrée (eau/tentacule)") == 1 and Aide.phrase("eau/tentacule").contains("braise"),
		"touché par la tentacule : « %s »" % Aide.phrase("eau/tentacule"))
	_p._sur_obstacle(_joueur, "jaune")
	_verifier(_combien("montrée (eau/obstacle_jaune)") == 1 and Aide.phrase("eau/obstacle_jaune").contains("doré"),
		"un obstacle jaune heurté : « %s »" % Aide.phrase("eau/obstacle_jaune"))
	_p._sur_obstacle(_joueur, "jaune")
	_verifier(_combien("montrée (eau/obstacle_jaune)") == 1, "le deuxième, rien de plus")
	_p.arreter()
