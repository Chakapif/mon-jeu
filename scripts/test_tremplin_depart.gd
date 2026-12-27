extends SceneTree
## =============================================================================
## test_tremplin_depart.gd — Le tremplin du départ (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_tremplin_depart.gd
## Il monte à 36 m, trois fois plus haut que les autres. De là, on ne doit pas
## pouvoir se poser sur une île volante. Connu et signalé (#123) : on peut se poser
## sur l'escalier, derrière la barrière de Cethiel.

const CARTE := "res://scenes/essai.tscn"
const HAUTEUR := 36.0

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _vol: Node
var _iles: Node3D
var _tremplin: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	# Quatre fois plus vite, avec les mêmes pas de 1/60 s qu'en jeu.
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	_scene = load(CARTE).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_joueur = _scene.get_node("Player")
	_vol = _joueur.get_node("VolPlane")
	_tremplin = _scene.get_node("Essais/Tremplin")
	_iles = _scene.get_node("Essais/IlesVolantes")
	for nom in ["Ennemis", "BulleEnnemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 30:
		await physics_frame
	await _monter()
	await _viser_les_iles()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _poser() -> void:
	_vol.arreter()
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = _tremplin.global_position + Vector3(0.0, 0.2, 6.0)
	for i in 5:
		await physics_frame
	_joueur.global_position = _tremplin.global_position + Vector3.UP * 0.2
	for i in 30:
		await physics_frame
		if _vol.actif():
			return


func _monter() -> void:
	print("-- Hauteur --")
	await _poser()
	var depart := _joueur.global_position.y
	var images := 0
	while _vol.etat == _vol.Etat.MONTEE and images < 600:
		await physics_frame
		images += 1
	var monte := _joueur.global_position.y - depart
	_verifier(absf(monte - HAUTEUR) < 1.5, "le saut monte à %.1f m" % monte)
	_verifier(absf(images / 60.0 - 2.0) < 0.2, "en %.2f s" % (images / 60.0))
	_vol.arreter()


## Comme l'évènement de la manche 10 : les îles sont là, l'escalier est barré.
func _viser_les_iles() -> void:
	print("-- Vers les îles volantes --")
	_iles.faire_surgir()
	while not _iles.presentes:
		await physics_frame
	var sommet := _iles.get_children().filter(func(n: Node) -> bool: return "reglages_propres" in n)
	_verifier(sommet.size() == 1 and sommet[0].reglages_propres.is_empty()
		and _vol._communs["hauteur_saut"] == 12.0, "le tremplin du sommet garde ses 12 m")
	var evenement := _scene.find_child("EvenementManche", true, false)
	evenement.set_process(false)
	evenement._presenter("iles", true)
	evenement._fermer_le_chemin()
	for i in 10:
		await physics_frame
	var posees: Array = []
	for i in _iles.positions.size():
		await _planer_vers(_iles.to_global(_iles.centre(i)))
		if _joueur.global_position.y > _iles.positions[i].z - 1.0:
			posees.append(i + 1)
	_verifier(posees.is_empty(), "aucune des %d îles n'est à portée de vol %s" % [_iles.positions.size(), posees])
	var escalier: Array = _iles.trajets[0]
	var plus_haut := 0.0
	for hauteur in [2.0, 5.0, 8.0, 11.0]:
		var part: float = (hauteur - escalier[0].y) / (escalier[2].y - escalier[0].y)
		await _planer_vers(_iles.to_global(escalier[0].lerp(escalier[2], part)))
		if _iles.porte(_joueur.global_position):
			plus_haut = maxf(plus_haut, _joueur.global_position.y)
	# De la dernière place atteinte, on finit à pied.
	await _planer_vers(_iles.to_global(escalier[0].lerp(escalier[2], 0.4)))
	var haut: Vector3 = _iles.to_global(escalier[3])
	Input.action_press("avancer")
	for i in 600:
		var vers := haut - _joueur.global_position
		_joueur.cap = atan2(vers.x, vers.z)
		if Vector2(vers.x, vers.z).length() < 1.0:
			break
		await physics_frame
	Input.action_release("avancer")
	print("  [CONNU] posé sur l'escalier, derrière la barrière, jusqu'à %.1f m ; à pied, arrivé à %.1f m (première île : %.0f m)" % [
		plus_haut, _joueur.global_position.y, haut.y])


# Le meilleur vol possible : tout droit vers le but, « avancer » tenu dès la montée.
func _planer_vers(but: Vector3) -> void:
	await _poser()
	Input.action_press("avancer")
	var images := 0
	while _vol.actif() and images < 1500:
		var vers := but - _joueur.global_position
		_joueur.cap = atan2(vers.x, vers.z)
		if Vector2(vers.x, vers.z).length() < 1.0:
			break
		await physics_frame
		images += 1
	Input.action_release("avancer")
	_vol.arreter()
	for i in 240:
		await physics_frame
		if _joueur.is_on_floor():
			break
