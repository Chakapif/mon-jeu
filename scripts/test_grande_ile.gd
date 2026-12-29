extends SceneTree
## =============================================================================
## test_grande_ile.gd — La dernière île, agrandie sur Jeanzantest seulement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_grande_ile.gd
## 44 m de large (« ile_du_sommet_rayon_m », jeanzantest/reglages.json), la place de se
## battre : ni arbre ni rocher, et le dernier pont se monte toujours sans sauter.

const Cartes := preload("res://scripts/cartes.gd")
const RAYON := 22.0
const RAYON_D_ORIGINE := 14.0

var _echecs := 0
var _joueur: CharacterBody3D
var _iles: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		root.get_node("Joueur").personnage.invulnerable = true
		await physics_frame


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(30)
	_joueur = current_scene.get_node("Player")
	await _poser_les_iles()


# Comme l'évènement du lac, mais sans attendre le sorcier.
func _poser_les_iles() -> void:
	_iles = current_scene.get_node("Essais/IlesVolantes")
	_iles.faire_surgir()
	for i in 600:
		if _iles.presentes:
			break
		await _images(1)
	var evenement: Node = current_scene.get_node("Essais/EvenementManche")
	evenement.set_process(false)
	evenement._presenter("iles", true)
	await _images(5)


func _lancer() -> void:
	print("\n-- La carte d'essai garde sa petite île --")
	await _ouvrir("essai")
	var autres: Array = _iles.positions.slice(0, -1)
	_verifier(is_equal_approx(_iles.positions[-1].w, RAYON_D_ORIGINE) and _au_sommet(["Tree", "Rock"]) > 0,
		"carte d'essai : %.0f m de rayon, avec ses %d arbres et rochers" % [_iles.positions[-1].w, _au_sommet(["Tree", "Rock"])])

	print("\n-- Jeanzantest : la grande île --")
	await _ouvrir("jeanzantest")
	_verifier(is_equal_approx(_iles.positions[-1].w, RAYON), "le sommet fait %.0f m de rayon" % _iles.positions[-1].w)
	_verifier(_iles.positions.slice(0, -1) == autres, "les autres îles ne changent pas")
	_verifier(_au_sommet(["Tree", "Rock"]) == 0 and _au_sommet(["Bush"]) > 0,
		"au sommet : %d arbre ou rocher, %d buissons qu'on traverse" % [_au_sommet(["Tree", "Rock"]), _au_sommet(["Bush"])])
	_controler_le_sol()
	await _monter_le_dernier_pont()

	print("\n-- Après une mort --")
	var pierre: StandardMaterial3D = _iles._matiere
	var image := pierre.albedo_texture
	var teinte := pierre.albedo_color
	var evenement: Node = current_scene.get_node("Essais/EvenementManche")
	evenement._servis["iles"] = true
	evenement._remettre_a_neuf("iles")
	await _poser_les_iles()
	_verifier(is_equal_approx(_iles.positions[-1].w, RAYON) and _iles.positions.slice(0, -1) == autres,
		"les îles refaites ont la même taille (%.0f m)" % _iles.positions[-1].w)
	var refaite: StandardMaterial3D = _iles._matiere
	_verifier(image != null and refaite.albedo_texture == image and refaite.albedo_color == teinte,
		"et la même pierre qu'au chargement (%s)" % (refaite.albedo_texture.resource_path.get_file() if refaite.albedo_texture != null else "aucune"))
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Combien de plantes de ces familles tiennent sur la dernière île.
func _au_sommet(familles: Array) -> int:
	var nombre := 0
	var centre: Vector3 = _iles.centre(_iles.positions.size() - 1)
	for nom: String in _iles.plantations:
		if familles.any(func(famille: String) -> bool: return nom.begins_with(famille)):
			for place: Transform3D in _iles.plantations[nom]:
				nombre += int(place.origin.distance_to(centre) <= _iles.positions[-1].w)
	return nombre


# Plat jusqu'au bord, rien qui dépasse, et loin au-dessus du terrain.
func _controler_le_sol() -> void:
	var centre: Vector3 = _iles.to_global(_iles.centre(_iles.positions.size() - 1))
	var espace := _joueur.get_world_3d().direct_space_state
	var bosses := 0
	var dessous := INF
	for part: float in [0.0, 0.3, 0.6, 0.95]:
		for i in 16:
			var point := centre + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * RAYON * part
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 12.0, point + Vector3.DOWN * 2.0, 1, [_joueur.get_rid()]))
			bosses += int(touche.is_empty() or absf(touche["position"].y - centre.y) > 0.05)
			# Le vrai vide : du terrain jusqu'à la roche, plus mince au bord qu'au milieu.
			var terrain := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.DOWN * 7.5, point + Vector3.DOWN * 90.0, 1, [_joueur.get_rid()]))
			if not terrain.is_empty():
				var roche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(terrain["position"] + Vector3.UP * 0.1, point + Vector3.UP, 1, [_joueur.get_rid()]))
				dessous = minf(dessous, INF if roche.is_empty() else roche["position"].y - terrain["position"].y)
	_verifier(bosses == 0, "le sol est plat et dégagé jusqu'au bord (%d obstacles)" % bosses)
	_verifier(dessous >= 7.0, "elle passe à %.1f m au-dessus du terrain" % dessous)


func _monter_le_dernier_pont() -> void:
	var gardiens := get_first_node_in_group("gardiens_iles")
	if gardiens != null:
		gardiens.free()
	var pont: Array = _iles.trajets[-1]
	var sommet: Vector3 = _iles.to_global(_iles.centre(_iles.positions.size() - 1))
	_joueur.global_position = _iles.to_global(pont[0]) + Vector3.UP * 0.2
	_joueur.velocity = Vector3.ZERO
	await _images(20)
	Input.action_press("avancer")
	var arrive := false
	for i in 900:
		var ecart: Vector3 = (sommet - _joueur.global_position) * Vector3(1, 0, 1)
		if ecart.length() < 1.0:
			arrive = true
			break
		_joueur.cap = atan2(ecart.x, ecart.z)
		await _images(1)
	Input.action_release("avancer")
	var pente: float = rad_to_deg(atan2(pont[2].y - pont[1].y, ((pont[2] - pont[1]) * Vector3(1, 0, 1)).length()))
	_verifier(arrive and absf(_joueur.global_position.y - sommet.y) < 0.5, "le dernier pont (%.1f°) se monte sans sauter, jusqu'au milieu de l'île" % pente)
