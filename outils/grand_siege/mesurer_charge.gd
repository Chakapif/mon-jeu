extends SceneTree
## =============================================================================
## mesurer_charge.gd — Ce que coûte une image à chaque moment de la dernière charge
## =============================================================================
##   godot --path . --resolution 1280x720 --disable-vsync -s res://outils/grand_siege/mesurer_charge.gd
## Sur le banc du siège, avec l'image : le temps d'une image (médiane et pire sur 40), les scripts, la
## physique, les dessins et les triangles, avant la charge puis à chaque moment. À la traversée, la même
## image avec et sans la foule bousculée : c'est le prix du dessin des sillons. Sans carte graphique
## (serveur), seuls les scripts, la physique, les dessins et les triangles se comparent au jeu.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const DerniereCharge := preload("res://scripts/grand_siege/derniere_charge.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

var _nuit: Node3D
var _d: Node3D


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	root.add_child(banc)
	_nuit = banc.nuit
	_d = DerniereCharge.new()
	_nuit.add_child(_d)
	while not Navigation.pour(_nuit).est_prete():
		await process_frame
	root.get_node("Joueur").personnage.immortel = true
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	await _secondes(6.0)
	await _mesurer("avant : la porte, sans la charge")
	_nuit.aller_au_moment(PackedStringArray(["derniere_charge"]))
	await _phase(_d.Phase.RASSEMBLEMENT)
	await _secondes(6.0)
	_nuit.heros().global_position = _d.cheval.global_position + Vector3(1.0, 0.1, 0.0)
	await _mesurer("se ranger")
	await _phase(_d.Phase.TRAVERSE)
	await _secondes(7.0)
	paused = true
	await _mesurer("traverser (%d sillons)" % _nuit.armee.sillons())
	_nuit.armee._regler("sillons", 0)
	await _mesurer("la même image, foule debout")
	_nuit.armee._donner_les_sillons()
	paused = false
	await _phase(_d.Phase.ENCERCLES)
	await _secondes(10.0)
	await _mesurer("encerclés")
	await _phase(_d.Phase.COR)
	await _secondes(13.0)
	await _mesurer("toute la ligne sur la crête")
	quit(0)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _phase(voulue: int) -> void:
	for i in 60 * 120:
		if _d.phase >= voulue:
			return
		await physics_frame


func _mesurer(quoi: String) -> void:
	for i in 3:
		await process_frame
	var temps: Array[float] = []
	var scripts := 0.0
	var physique := 0.0
	var avant := Time.get_ticks_usec()
	for i in 40:
		await process_frame
		var la := Time.get_ticks_usec()
		temps.append((la - avant) / 1000.0)
		avant = la
		scripts += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 / 40.0
		physique += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0 / 40.0
	temps.sort()
	print("MESURE %-34s image %7.1f ms (pire %7.1f) | scripts %6.2f | physique %6.2f | dessins %4d | triangles %7d | %d ennemis" % [quoi, temps[20], temps[-1],
		scripts, physique, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), _nuit.vivants().size()])
