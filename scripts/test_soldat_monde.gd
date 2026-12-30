extends SceneTree
## =============================================================================
## test_soldat_monde.gd — Le monde hostile au Soldat du futur : paliers et palier 1
## =============================================================================
##   godot --headless --path . -s res://scripts/test_soldat_monde.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CARNET := "user://test_soldat_monde.cfg"

var _echecs := 0
var _nb := 0
var _carte: Node
var _joueur: CharacterBody3D
var _facons: Node
var _soldat: Node
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _dit(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return morceau in l)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_facons = _carte.get_node("FaconsDeJouer")
	_soldat = _facons.get_node("SoldatDuFutur")
	await _physique(10)
	var monde: Node = _soldat.monde
	var texte := str(Commandes.executer("/hostile 3"))
	await _physique(3)
	_verifier(monde.palier == 0, "le héros normal : le monde le laisse (%s)" % texte)
	_facons.prendre("soldat")
	await _physique(5)
	_verifier(monde.palier == 0, "le Soldat arrive : palier 0")
	monde._temps = 59.5
	await _physique(40)
	_verifier(monde.palier == 1 and _dit("[monde_hostile] palier 1 (avant 0)"), "une minute au même endroit : palier 1, le journal le dit")
	var vent: CPUParticles3D = monde.get_node_or_null("Vent")
	_verifier(vent != null and vent.emitting and _dit("[monde_hostile] palier 1, tentative : le vent se lève"), "palier 1 : le vent se lève, le journal le dit")
	_joueur.global_position += Vector3(3.0, 0.0, 0.0)
	await _physique(2)
	_verifier(vent != null and vent.global_position.distance_to(_joueur.global_position) < 0.5, "le vent le suit")
	var oiseaux: Node3D = monde.get_node_or_null("OiseauxQuiPartent")
	var depart := oiseaux.global_position if oiseaux != null else Vector3.ZERO
	await _physique(300)
	_verifier(oiseaux != null and is_instance_valid(oiseaux) and oiseaux.global_position.distance_to(depart) > 5.0
		and _dit("oiseaux s'envolent et quittent les lieux"), "palier 1 : les oiseaux s'en vont, le journal le dit (%.0f m)" % (oiseaux.global_position.distance_to(depart) if is_instance_valid(oiseaux) else -1.0))
	# Palier 1 : un ennemi qui attend à 30 m se tourne vers lui.
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = _joueur.global_position + _joueur.devant() * 30.0
	_carte.add_child(ennemi)
	await _physique(3)
	var attendait: bool = ennemi.etat == ennemi.Etat.REPOS
	monde._avant_tentative = 0.0
	await _physique(3)
	_verifier(attendait and ennemi.etat != ennemi.Etat.REPOS and _dit("se tournent vers lui"),
		"palier 1 : l'ennemi qui attendait à 30 m se tourne vers lui")
	ennemi.queue_free()
	# Une autre zone : un palier de moins.
	monde._temps = 200.0
	await _physique(3)
	_verifier(monde.palier == 2, "trois minutes : palier 2")
	_joueur.global_position += Vector3(0.0, 2.0, 50.0)
	await _physique(3)
	_verifier(monde.palier == 1 and _dit("[monde_hostile] palier 1 (avant 2) : changement de zone"), "changer de zone : palier 1")
	texte = str(Commandes.executer("/hostile 3"))
	await _physique(3)
	_verifier(monde.palier == 3, "/hostile 3 : palier 3 (%s)" % texte)
	# Reposé : tout revient à zéro, après le malus.
	_soldat.basculer()
	await _physique(120)
	_verifier(monde.palier == 0 and _dit("[monde_hostile] palier 0 (avant 3) : le fusil est reposé"), "fusil reposé : palier 0")
	_verifier(monde.get("_vent") == null and _dit("[monde_hostile] le vent retombe"), "et le vent retombe")
	_facons.rendre()
	await _physique(3)
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
