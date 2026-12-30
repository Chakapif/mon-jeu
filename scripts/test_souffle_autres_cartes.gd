extends SceneTree
## =============================================================================
## test_souffle_autres_cartes.gd — Hors de la carte d'essai, le souffle de Cethiel
## est celui d'avant « souffle_gueule »
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_souffle_autres_cartes.gd
## Jeanzantest et la carte de jeu ne changent pas sans l'accord du game designer. Les
## valeurs de AVANT ont été relevées sur la version c6da837dd, avec ce même fichier
## (« -- --releve » écrit chaque image du souffle : deux versions se comparent avec diff).

const Cartes := preload("res://scripts/cartes.gd")
const SYSTEME := "souffle_gueule"
## Départ du feu par rapport au boss (devant, haut, côté), en mètres, puis sa direction.
const AVANT := {
	"jeanzantest": [Vector3(-1.737, 9.402, -0.210), Vector3(0.908, -0.418, 0.010)],
	"jeu": [Vector3(-1.737, 9.402, -0.210), Vector3(0.824, -0.566, 0.014)],
}
const ECART := 0.02

var _echecs := 0
var _releve := false
var _boss: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_releve = "--releve" in OS.get_cmdline_user_args()
	for nom: String in ["jeanzantest", "jeu"]:
		print("\n-- %s --" % Cartes.CARTES[nom]["nom"])
		await _ouvrir(nom)
		await _un_souffle(nom)
		current_scene.free()
		await process_frame
	if not _releve:
		Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
		_verifier(Catalogue.systeme_actif(SYSTEME), "allumé sur la carte d'essai")
	print("\nÉCHECS : %d" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _ouvrir(nom: String) -> void:
	seed(7)
	Catalogue.choisir_reglages(Cartes.CARTES[nom]["reglages"])
	var carte: Node3D = load(Cartes.CARTES[nom]["scene"]).instantiate()
	# Sans l'évènement de la manche 10, qui garde Cethiel endormie en coulisses.
	for enfant in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := carte.find_child(enfant, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(carte)
	current_scene = carte
	await _images(3)
	if get_first_node_in_group("boss") == null:  # la carte de jeu n'a pas Cethiel : posée ici, avec ses réglages
		carte.add_child(load("res://scenes/essais/boss_dragon.tscn").instantiate())
	await _images(20)
	_boss = get_first_node_in_group("boss")


func _un_souffle(nom: String) -> void:
	if not _releve:
		_verifier(not Catalogue.systeme_actif(SYSTEME), "« %s » éteint" % SYSTEME)
		Catalogue.forcer_systeme(SYSTEME, true)
		_verifier(not Catalogue.systeme_actif(SYSTEME), "et il le reste, même forcé")
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.get_node("CombatJoueur").intouchable = true
	heros.global_position = _boss.global_position + _boss.avant() * 12.0 + Vector3.UP
	_boss.traquer()
	await _images(5)
	_boss._joueur = heros
	_boss._frapper_le_sol()  # suivi du souffle, quand il est seul
	var geste_avant_le_feu := ""
	var depart := Vector3.INF
	var sens := Vector3.ZERO
	var bouge := 0.0
	var images := 0
	for i in 60 * 8:
		await physics_frame
		await process_frame
		if _boss.phase == _boss.Phase.RECUL:
			geste_avant_le_feu = _boss._geste_courant
			_ecrire(nom, i, null)
			continue
		if _boss.phase != _boss.Phase.SOUFFLE:
			break
		var feux := _boss.find_children("Souffle*", "CPUParticles3D", false, false)
		if feux.is_empty():
			continue
		var feu: CPUParticles3D = feux[0]
		images += 1
		if depart == Vector3.INF:
			depart = _vu_du_boss(feu.global_position - _boss.global_position)
			sens = _vu_du_boss(feu.direction)
		bouge = maxf(bouge, depart.distance_to(_vu_du_boss(feu.global_position - _boss.global_position)))
		_ecrire(nom, i, feu)
	print("       départ %s, sens %s, %d images" % [depart, sens, images])
	_verifier(images > 20, "elle souffle : %d images" % images)
	_verifier(geste_avant_le_feu == "recul_tete", "la tête reste en arrière jusqu'au feu (%s)" % geste_avant_le_feu)
	_verifier(bouge < 0.001, "le feu ne suit pas la tête")
	if not _releve:
		_verifier(depart.distance_to(AVANT[nom][0]) < ECART, "le feu part au même endroit : à %.3f m" % depart.distance_to(AVANT[nom][0]))
		_verifier(sens.distance_to(AVANT[nom][1]) < ECART, "il va dans le même sens")


# Devant, haut, côté : ne dépend pas de l'endroit où elle est tournée.
func _vu_du_boss(v: Vector3) -> Vector3:
	var devant: Vector3 = _boss.avant()
	return Vector3(v.dot(devant), v.y, v.dot(devant.cross(Vector3.UP)))


func _ecrire(nom: String, image: int, feu: CPUParticles3D) -> void:
	if _releve:
		print("RELEVE %s %d %s %.3f %s %s" % [nom, image, _boss._geste_courant, _boss.lecteur.current_animation_position,
			_vu_du_boss(_boss._gueule() - _boss.global_position).snappedf(0.001),
			"" if feu == null else "%s %s %.2f" % [_vu_du_boss(feu.global_position - _boss.global_position).snappedf(0.001),
				_vu_du_boss(feu.direction).snappedf(0.001), feu.initial_velocity_max]])
