extends SceneTree
## =============================================================================
## test_morts_visibles.gd — Chaque monstre bouge, et sa mort se voit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_morts_visibles.gd
##
## Qu'un clip existe ne prouve rien : copié sur un autre squelette, il peut être
## vide. On regarde donc les os bouger pour de vrai, sur les deux cartes, et le
## corps rester visible jusqu'à la fin de la mort (ou voler en morceaux).
## Le dragon vert n'a pas de clip de mort : sa chute est dans test_dragon_combat.gd.

const Cartes := preload("res://scripts/cartes.gd")
const EffetsOs := preload("res://scripts/effets_os.gd")
const REGLAGES_GARDIENS := "res://scripts/bdd/data/gardiens_iles.json"
## Terrain plat et dégagé : le passage entre le départ et la porte.
const ICI := Vector3(24.0, 0.05, -4.0)
## En dessous, un geste ne se voit pas : 1 vaut un os tourné d'un degré, ou
## déplacé d'un centième de la taille du monstre.
const BOUGE := 3.0
const MORT_MIN_S := 0.7   # plus court, on ne voit pas la chute

var _echecs := 0
var _scene: Node
var _gardiens: Dictionary  # data/gardiens_iles.json


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les monstres bougent, et leur mort se voit ===")
	_gardiens = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES_GARDIENS))
	for carte in ["jeu", "essai"]:
		await _ouvrir(carte)
		var monstres := Catalogue.filtrer_pnjs(func(p) -> bool:
			return not p["essai"] and (p["famille"] in ["squelette", "gardien"] or p["rang"] == "boss"))
		_verifier(monstres.size() >= 12, "%s : %d monstres au catalogue" % [carte, monstres.size()])
		for p: Dictionary in monstres:
			var id: String = p["id"]
			var monstre := await _poser(id, p)
			if p["rang"] != "boss":  # ses gestes : test_boss_modele.gd
				await _gestes(carte, monstre)
			await _mort(carte, monstre)
			monstre.free()
			await _images(2)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _images(5)  # laisser finir les _ready() qui attendent
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon",
			"Ennemis", "BulleEnnemis", "GestesLointains"]:  # le dernier arrête les gestes hors de l'image
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	root.get_node("Joueur").personnage.invulnerable = true
	await _images(20)


func _poser(id: String, p: Dictionary) -> Node3D:
	var chemin := "res://scenes/boss.tscn" if p["rang"] == "boss" else "res://scenes/ennemi.tscn"
	var monstre: Node3D = load(chemin).instantiate()
	if p["famille"] == "gardien":
		monstre.set_script(load("res://scripts/gardien.gd"))
		monstre.reglage = _gardiens["monstres"][id]
		monstre.gains = _gardiens["butin"]
		monstre.centre_ile = ICI
	monstre.id_pnj = id
	monstre.position = ICI
	_scene.add_child(monstre)
	monstre.reapparition = 0.0
	await _images(20)
	return monstre


## Marche, attaque, coup reçu : chaque geste, joué seul, fait bouger des os.
## L'attente est seulement écrite : celle du géant est presque immobile.
func _gestes(carte: String, monstre: Node3D) -> void:
	monstre.set_physics_process(false)
	monstre.lecteur.active = true
	var gestes := {"attente": monstre.anim_repos, "marche": monstre.anim_poursuite,
		"attaque": monstre.anim_attaque, "touché": monstre.anim_touche}
	var figes := []
	var angles := []
	for geste: String in gestes:
		monstre._jouer(gestes[geste], true)
		var angle := await _os_qui_bougent(monstre, monstre.lecteur.current_animation_length)
		angles.append("%s %.1f" % [geste, angle])
		if geste != "attente" and angle < BOUGE:
			figes.append(geste)
	_verifier(figes.is_empty(), "%s, %s : %s%s" % [carte, monstre.id_pnj, ", ".join(angles),
		"" if figes.is_empty() else " — FIGÉ : %s" % [figes]])


func _mort(carte: String, monstre: Node3D) -> void:
	var titre := "%s, %s" % [carte, monstre.id_pnj]
	var eclate: bool = monstre._vole_en_eclats()
	monstre.set_physics_process(true)
	if "actif" in monstre:
		monstre.actif = true
	var debout := _tete(monstre)
	var pieds := monstre.global_position.y
	monstre.subir_degats(10000000)
	_verifier(not monstre.est_vivant(), "%s : tué" % titre)
	if eclate:
		var os := EffetsOs.pour(monstre)
		var au_depart: int = os.morceaux_en_vol()
		await _images(60)
		_verifier(au_depart >= 4 and os.morceaux_en_vol() >= 4,
			"%s : vole en morceaux (%d, encore %d après 1 s)" % [titre, au_depart, os.morceaux_en_vol()])
		return
	var lecteur: AnimationPlayer = monstre.lecteur
	var duree := lecteur.current_animation_length / maxf(absf(lecteur.get_playing_speed()), 0.01)
	_verifier(duree >= MORT_MIN_S, "%s : la mort dure %.2f s (%s)" % [titre, duree, lecteur.current_animation])
	var visible := true
	var angle := 0.0
	var debut := _poses(monstre)
	for i in ceili(duree * 60.0) + 5:
		await process_frame
		visible = visible and is_instance_valid(monstre) and monstre.is_inside_tree() \
			and monstre.modele_racine.is_visible_in_tree()
		if not visible:
			break
		angle = maxf(angle, _ecart(debut, _poses(monstre)))
	_verifier(visible, "%s : le corps reste visible jusqu'à la fin" % titre)
	if not visible:
		return
	var reste := (_tete(monstre) - pieds) / maxf(debout - pieds, 0.01)
	_verifier(angle > 20.0 and reste < 0.75, "%s : il s'écroule (mouvement %.0f, tête à %.0f %% de sa hauteur)" % [
		titre, angle, reste * 100.0])
	# Plus rien ne brûle au-dessus d'un corps couché.
	await _images(60)
	var flammes := monstre.find_children("*", "CPUParticles3D", true, false).filter(
		func(f) -> bool: return f.emitting and f.is_visible_in_tree())
	_verifier(flammes.is_empty(), "%s : aucune flamme ne reste (%d)" % [titre, flammes.size()])


func _squelette(monstre: Node3D) -> Skeleton3D:
	return monstre.modele_racine.find_children("*", "Skeleton3D", true, false)[0]


func _poses(monstre: Node3D) -> Array:
	var squelette := _squelette(monstre)
	return range(squelette.get_bone_count()).map(func(i): return squelette.get_bone_global_pose(i))


## Le plus grand mouvement d'un os entre deux poses (voir BOUGE).
func _ecart(avant: Array, apres: Array) -> float:
	var hauteurs := avant.map(func(t): return t.origin.length())
	var taille: float = maxf(hauteurs.max(), 0.0001)
	var pire := 0.0
	for i in avant.size():
		var a: Quaternion = avant[i].basis.get_rotation_quaternion()
		pire = maxf(pire, rad_to_deg(a.angle_to(apres[i].basis.get_rotation_quaternion())))
		pire = maxf(pire, avant[i].origin.distance_to(apres[i].origin) / taille * 100.0)
	return pire


func _os_qui_bougent(monstre: Node3D, duree: float) -> float:
	await _images(2)
	var debut := _poses(monstre)
	var pire := 0.0
	for i in maxi(int(duree * 60.0) - 4, 1):
		await process_frame
		pire = maxf(pire, _ecart(debut, _poses(monstre)))
	return pire


## Altitude du haut de la tête (Cethiel : la mâchoire, il n'a pas d'os « head »).
func _tete(monstre: Node3D) -> float:
	var squelette := _squelette(monstre)
	var haut := -INF
	for i in squelette.get_bone_count():
		var nom := squelette.get_bone_name(i).to_lower()
		if nom.begins_with("head") or nom == "jaw_upper":
			haut = maxf(haut, (squelette.global_transform * squelette.get_bone_global_pose(i)).origin.y)
	return haut


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
