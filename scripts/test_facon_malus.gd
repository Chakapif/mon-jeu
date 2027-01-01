extends SceneTree
## =============================================================================
## test_facon_malus.gd — « Vous n'avez rien à faire là ! », un malus
## =============================================================================
## Là tant que l'arme est en main, encore 1,5 s après l'avoir reposée, puis parti. À gauche de
## la minimap, sans la couvrir ni le compteur d'images. Le nombre vient des réglages, et le
## journal dit l'arrivée, le départ et chaque coup aggravé.
##   godot --headless --path . -s res://scripts/test_facon_malus.gd

const Cartes := preload("res://scripts/cartes.gd")
const CARNET := "user://test_facon_malus.cfg"

var _echecs := 0
var _nb := 0
var _carte: Node
var _joueur: CharacterBody3D
var _combat: Node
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


func _dit(debut: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.begins_with(debut))


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	root.size = Vector2i(1280, 720)
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_facons = _carte.get_node("FaconsDeJouer")
	_soldat = _facons.get_node("SoldatDuFutur")
	await _physique(10)
	var malus: Control = _soldat.malus
	_verifier(malus != null and not malus.visible, "le héros normal : aucun malus")
	_facons.prendre("soldat")
	await _physique(5)
	_verifier(malus.visible and _soldat.malus_actif(), "le Soldat : le malus est là")
	var case: Control = malus.get_node("Case")
	var survol: String = case.tooltip_text
	_verifier("Vous n'avez rien à faire là !" in survol and "Le monde lui-même vous traite comme une anomalie !" in survol
		and "Dégâts subis : + 75 %" in survol, "au survol : %s" % survol.replace("\n", " / "))
	_verifier("Météorites : 75 % plus souvent, 75 % plus près" in survol, "et la ligne des météorites")
	var meteorites = load("res://scripts/meteorites.gd")
	_verifier(is_equal_approx(meteorites.plus_souvent, 1.75) and is_equal_approx(meteorites.plus_pres, 1.75), "les météorites : 1,75 fois plus souvent, 1,75 fois plus près")
	var chute: Node = get_first_node_in_group("meteorites")
	if chute != null:
		var trop_loin := 0
		for i in 20:
			var point: Variant = chute.point_pres_de(_joueur)
			if point != null and Vector2(point.x - _joueur.global_position.x, point.z - _joueur.global_position.z).length() > 22.0 / 1.75 + 0.5:
				trop_loin += 1
		_verifier(trop_loin == 0, "elles tombent à moins de %.1f m de lui (%d trop loin sur 20)" % [22.0 / 1.75, trop_loin])
	_verifier(malus._reste.text == "", "permanent : aucun temps écrit")
	_verifier(malus._grand.visible and malus._grand.text == "Vous n'avez rien à faire là !", "son nom passe en grand")
	_verifier(_dit("[soldat] malus arrivé"), "le journal dit son arrivée")
	var zone := get_first_node_in_group("zone_minimap") as Control
	if zone != null:
		var cadre := case.get_global_rect()
		_verifier(cadre.end.x <= zone.get_global_rect().position.x and cadre.position.y >= 0.0 and not cadre.intersects(zone.get_global_rect()),
			"en haut à droite, à gauche de la minimap : %s, minimap %s" % [cadre, zone.get_global_rect()])
		var fps := get_first_node_in_group("affiche_fps") as Control
		if fps != null and fps.visible:
			_verifier(not cadre.intersects(fps.get_global_rect()), "il ne couvre pas le compteur d'images")
	# Un coup reçu : aggravé, et le journal le dit.
	var p: Personnage = root.get_node("Joueur").personnage
	p.restaurer_tout()
	p.modifier_pv(-1)
	_combat.intouchable = false
	_combat.recevoir_degats(20)
	if not _dit("[soldat] malus : coup aggravé"):
		print("        recevoir_degats n'est pas allé jusqu'au soldat (intouchable %s) : le coup passe par limiter()" % _combat.intouchable)
		_soldat.limiter(35)
	_verifier(_dit("[soldat] malus : coup aggravé"), "le journal dit le coup aggravé")
	# Reposé : encore 1,5 s, compte à rebours, puis parti.
	_soldat.basculer()
	await _physique(6)
	_verifier(malus.visible and malus._reste.text.ends_with(" s"), "fusil reposé : encore là, %s" % malus._reste.text)
	await _physique(100)
	_verifier(not malus.visible and not _soldat.malus_actif(), "après 1,5 s : parti")
	_verifier(_dit("[soldat] malus parti"), "le journal dit son départ")
	_verifier(meteorites.plus_souvent == 1.0 and meteorites.plus_pres == 1.0, "et les météorites redeviennent comme avant")
	_soldat.basculer()
	await _physique(5)
	_verifier(malus.visible, "repris : il revient")
	_lignes.clear()
	await _physique(200)
	_verifier(not malus._grand.visible, "le nom en grand s'est effacé")
	_facons.rendre()
	await _physique(5)
	_verifier(not malus.visible, "le héros rendu : plus de malus")
	# Une mort : parti tout de suite.
	_facons.prendre("soldat")
	await _physique(5)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	p.immortel = false
	_combat.tuer(true, "essai")
	await _physique(3)
	_verifier(not malus.visible, "une mort : plus de malus")
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
