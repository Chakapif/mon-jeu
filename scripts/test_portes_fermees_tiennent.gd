extends SceneTree
## =============================================================================
## test_portes_fermees_tiennent.gd — Une porte fermée du château : personne ne passe au travers
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_portes_fermees_tiennent.gd
## Carte d'essai. Pour chaque porte du château (chateau_cassable.json, « portes ») : les trois
## fermées, le héros collé derrière celle-ci, vingt squelettes d'une vague qui naissent comme en
## jeu (vagues.gd : dehors, devant la porte la plus proche du héros) et viennent le chercher.
## Tant que la porte tient (ni enfoncée, ni ouverte), personne n'est dans la cour ; puis le
## héros marche droit sur elle, et ne passe pas non plus. Leur force et la sienne ne changent
## pas. Chaque fautif est écrit avec sa naissance et ses dernières places. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Naissance := preload("res://scripts/naissance_ennemis.gd")
const NOMBRE := 20
const SORTE := "squelette_guerrier"
const DUREE_S := 20.0
const DERRIERE_M := 1.2   # le héros, derrière le bois de la porte
const MARGE_M := 0.45     # au-delà du bois, côté cour : un corps est passé
const HEROS_S := 3.0

var _echecs := 0
var _vagues: Node3D
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _lancer() -> void:
	print("=== Les portes fermées du château tiennent ===")
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 1200:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
			break
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(current_scene) != null and Navigation.pour(current_scene).est_prete():
			break
	_heros = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.invulnerable = true
	# Rien d'autre ne bouge : ni l'horloge du monde, ni les ennemis déjà sur la carte.
	for noeud: Node in current_scene.find_children("*", "", true, false):
		var script: Script = noeud.get_script()
		if script != null and script.resource_path.ends_with("horloge_du_monde.gd"):
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
		if script != null and script.resource_path.ends_with("vagues.gd"):
			_vagues = noeud
	for ennemi: Node in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	if _vagues != null:  # seul ce test les fait naître ; eux bougent, ce sont ses enfants
		_vagues.set_physics_process(false)
		_vagues.set_process(false)
	await physics_frame
	var chateau := get_first_node_in_group("chateau_cassable")
	_verifier(chateau != null and chateau.portes.size() == 3 and _vagues != null, "le château, ses trois portes et les vagues sont là")
	if chateau == null or _vagues == null:
		quit(1)
		return
	for nom: String in chateau.portes:
		await _une_porte(chateau, nom)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _fermer_tout(chateau: Node) -> void:
	for porte: Node3D in chateau.portes.values():
		if porte.est_perce():
			porte.reparer()
		if porte.ouverte:
			porte.basculer()
	for i in 60:
		await physics_frame


## Côté cour, au-delà du bois : [code]> 0[/code] de tant de mètres.
static func _dedans(porte: Node3D, ou: Vector3) -> float:
	return -porte.to_local(ou).z - float(porte.reglages["recul_m"])


func _une_porte(chateau: Node, nom: String) -> void:
	var porte: Node3D = chateau.portes[nom]
	var titre := "%s (%s)" % [porte.reglages["nom"], nom]
	_heros.set_physics_process(false)
	_heros.velocity = Vector3.ZERO
	_heros.global_position = porte.to_global(Vector3(0.0, 0.1, -float(porte.reglages["recul_m"]) - DERRIERE_M))
	await _fermer_tout(chateau)
	_verifier(not porte.ouverte, "%s : fermée, le héros à %.1f m derrière, en %s" % [titre, DERRIERE_M, _heros.global_position.snappedf(0.1)])
	# Comme une vague en jeu : chacun naît où vagues.gd le pose.
	_vagues.numero = 1
	var avant: int = _vagues._vivants.size()
	for i in NOMBRE:
		_vagues._a_creer.append(SORTE)
		_vagues._rapides.append(false)
	for i in 60 * 20:
		if _vagues._a_creer.is_empty():
			break
		_vagues._creer_le_suivant()
		await physics_frame
	var troupe: Array = _vagues._vivants.slice(avant).filter(func(e: Variant) -> bool: return is_instance_valid(e))
	var naissances := {}
	var dedans_a_la_naissance := []
	for ennemi: Node3D in troupe:
		naissances[ennemi] = ennemi.global_position
		if _dedans(porte, ennemi.global_position) > -MARGE_M and Naissance.dans_l_enceinte(ennemi.global_position):
			dedans_a_la_naissance.append(ennemi.global_position.snappedf(0.1))
	_verifier(troupe.size() == NOMBRE, "%s : %d squelettes nés sur %d" % [titre, troupe.size(), NOMBRE])
	_verifier(dedans_a_la_naissance.is_empty(), "%s : aucun ne naît du côté de la cour %s" % [titre, dedans_a_la_naissance])
	# Tant qu'elle tient, personne ne passe.
	var traces := {}
	var passes := {}
	var plus_loin := -INF
	var tenue := 0.0
	var temps := 0.0
	while temps < DUREE_S:
		await physics_frame
		temps += 1.0 / 60.0
		if porte.ouverte or porte.est_perce():
			break
		tenue = temps
		for ennemi: Node3D in troupe:
			if not is_instance_valid(ennemi) or not ennemi.est_vivant():
				continue
			var trace: Array = traces.get_or_add(ennemi, [])
			trace.append(ennemi.global_position.snappedf(0.01))
			if trace.size() > 8:
				trace.pop_front()
			var loin := _dedans(porte, ennemi.global_position)
			plus_loin = maxf(plus_loin, loin)
			if loin > MARGE_M and Naissance.dans_l_enceinte(ennemi.global_position) and not passes.has(ennemi):
				passes[ennemi] = "%s à %.1f s, né en %s, dernières places %s" % [ennemi.name, temps,
					naissances[ennemi].snappedf(0.1), trace]
	for ligne: String in passes.values():
		print("   passé : ", ligne)
	_verifier(passes.is_empty(), "%s : tenue %.1f s, personne dans la cour (le plus avancé à %.2f m du bois, %d passés)" % [
		titre, tenue, plus_loin, passes.size()])
	for ennemi: Node3D in troupe:
		if is_instance_valid(ennemi):
			ennemi.queue_free()
	await physics_frame
	# Le héros marche droit sur la porte fermée.
	await _fermer_tout(chateau)
	_heros.global_position = porte.to_global(Vector3(0.0, 0.1, -float(porte.reglages["recul_m"]) - DERRIERE_M))
	var vers := porte.global_basis.z.normalized() * float(_heros.get("vitesse") if _heros.get("vitesse") != null else 5.0)
	var heros_loin := -INF
	for i in roundi(HEROS_S * 60.0):
		_heros.velocity = Vector3(vers.x, _heros.velocity.y - 9.8 / 60.0, vers.z)
		_heros.move_and_slide()
		await physics_frame
		heros_loin = maxf(heros_loin, -_dedans(porte, _heros.global_position))
	_verifier(heros_loin < 0.0, "%s : le héros pousse %.0f s sur la porte et reste dedans (au plus %.2f m au-delà du bois)" % [
		titre, HEROS_S, heros_loin])
	_heros.set_physics_process(true)
	root.get_node("Debug").noter("test", "porte %s : %d passés, tenue %.1f s, héros au plus %.2f m au-delà du bois" % [
		nom, passes.size(), tenue, heros_loin])
