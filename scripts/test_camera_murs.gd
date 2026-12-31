extends SceneTree
## =============================================================================
## test_camera_murs.gd — Le sol et les murs porteurs ne s'effacent jamais devant la caméra (#1739)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camera_murs.gd [-- --seulement=siege,cour,muraille]
## Lieux : le grand siège, sur le chemin de ronde à (8.3, 9.0, 0.7) ; la cour du château et la
## grande muraille, sur la carte d'essai. La caméra fait le tour du héros (fondu_arbres.gd
## allumé) : rien de ce qui le porte (le corps sous ses pieds, et ce qu'il dessine) ni d'un mur
## porteur (les pièces du Verrou, celles du château, la muraille) ne s'efface. Une caisse posée
## entre la caméra et lui s'efface toujours. La caméra reste jouable : sa tête se voit, rien de
## ce qui reste dessiné n'est entre elle et la caméra. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Banc := preload("res://scripts/grand_siege/banc.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const LIEUX := ["siege", "cour", "muraille"]
const CAPS := [0.0, 0.8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6]
const PENTES := [-20.0, 10.0, -50.0]
## Les pièces du Verrou qui portent ou ferment (data/mondes/grand_siege/forteresse.json) ; les
## râteliers, charrettes et tas de pierres n'en sont pas.
const PIECES_PORTEUSES := ["mur_", "porte", "tour_du_bout", "second_mur", "salle", "escalier"]

var _joueur: CharacterBody3D
var _rig: Node3D
var _fondu: Node
var _camera: Camera3D
var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _lancer() -> void:
	var lieux: Array = LIEUX
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seulement="):
			lieux = Array(argument.get_slice("=", 1).split(","))
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void:
		if "[camera]" in texte:
			_lignes.append(texte))
	if "siege" in lieux:
		await _siege()
	if "cour" in lieux or "muraille" in lieux:
		Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
		Catalogue.forcer_systeme("meteorites", false)
		change_scene_to_file(Cartes.CARTES["essai"]["scene"])
		await _images(60)
		_prendre_le_heros(current_scene.get_node("Player"))
		root.get_node("Joueur").personnage.immortel = true
		for groupe in ["postes_ennemis", "vagues"]:
			for noeud in get_nodes_in_group(groupe):
				noeud.set_physics_process(false)
		if "cour" in lieux:
			await _cour()
		if "muraille" in lieux:
			await _muraille()
	var reste := _lignes.filter(func(l: String) -> bool: return "reste :" in l)
	print("        au journal [camera] : %d lignes « reste : … », la première : %s" % [
		reste.size(), reste[0] if not reste.is_empty() else "aucune"])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _prendre_le_heros(heros: CharacterBody3D) -> void:
	_joueur = heros
	_rig = _joueur.camera_rig
	_fondu = _joueur.get_node("FonduArbres")
	_camera = _rig.get_node("PitchPivot/SpringArm3D/Camera3D")


# --- Les lieux --------------------------------------------------------------------------

func _siege() -> void:
	print("-- le grand siège, sur le chemin de ronde --")
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	current_scene = banc
	_prendre_le_heros(banc.heros)
	await _images(90)
	banc.nuit.set_physics_process(false)
	_joueur.get_node("CombatJoueur").intouchable = true
	_verifier(Catalogue.reglage("decor_efface_s") > 0.0, "au grand siège, l'effacement du décor est allumé (%.2f s)" % Catalogue.reglage("decor_efface_s"))
	var forteresse: Node3D = banc.find_child("Forteresse", true, false)
	_verifier(forteresse != null, "le Verrou est posé")
	if forteresse == null:
		banc.free()
		return
	var porteur := func(m: Node) -> String:
		for piece: Node in forteresse.get_children():
			if (piece == m or piece.is_ancestor_of(m)) and PIECES_PORTEUSES.any(func(p: String) -> bool: return String(piece.name).begins_with(p)):
				return "mur porteur du Verrou (%s)" % piece.name
		return ""
	await _essayer("grand siège", {"chemin de ronde (8.3, 9.0, 0.7)": Vector3(8.3, 9.0, 0.7)}, porteur)
	banc.free()
	await _images(5)


func _cour() -> void:
	print("-- la cour du château --")
	var chateau: Node3D = current_scene.get_node_or_null("Chateau")
	_verifier(chateau != null, "le château est sur la carte d'essai")
	if chateau == null:
		return
	var porteur := func(m: Node) -> String:
		for piece: Node in chateau.get_children():
			if piece is StaticBody3D and (piece == m or piece.is_ancestor_of(m)):
				return "mur porteur du château (%s)" % piece.name
		return ""
	await _essayer("cour du château", {"au milieu": _au_sol(Vector3(90, 0, 0)), "près du mur ouest": _au_sol(Vector3(64, 0, 0)),
		"près du mur nord": _au_sol(Vector3(90, 0, -26))}, porteur)


func _muraille() -> void:
	print("-- la grande muraille --")
	var muraille: Node3D = current_scene.get_node_or_null("Essais/Muraille")
	_verifier(muraille != null and muraille.get_child_count() > 0, "la muraille est dressée sur la carte d'essai")
	if muraille == null:
		return
	var ligne := float(muraille.reglages["ligne"])
	# Ses pierres, ses arches et ses portes ; un brasero ou une torche posés là n'en sont pas.
	var porteur := func(m: Node) -> String:
		if not muraille.is_ancestor_of(m):
			return ""
		var n := m
		while n != muraille:
			if "brasero" in String(n.name).to_lower() or "torche" in String(n.name).to_lower():
				return ""
			n = n.get_parent()
		return "la grande muraille (%s)" % m.name
	var places := {"au pied d'un pan, côté nord": _au_sol(Vector3(25, 0, -ligne + 7.0)),
		"au pied d'une tour, côté sud": _au_sol(Vector3(-50, 0, ligne - 7.0))}
	# La grande porte et son arche : des dessins à eux, qui s'effaçaient.
	var porte: Node3D = muraille.get_node_or_null("PorteDuNord")
	_verifier(porte != null, "la Porte du Nord est dans la muraille")
	if porte != null:
		places["devant la Porte du Nord, de côté"] = _au_sol(porte.global_position + porte.global_basis.z * 6.0 + porte.global_basis.x * 4.0, 3.0)
		places["devant la Porte du Nord, au milieu"] = _au_sol(porte.global_position + porte.global_basis.z * 5.0, 3.0)
	await _essayer("grande muraille", places, porteur)


# --- La mesure -------------------------------------------------------------------------

## Le tour de la caméra à chaque place : ce qui s'efface, et pourquoi il ne le devrait pas.
func _essayer(nom: String, places: Dictionary, porteur: Callable) -> void:
	for place: String in places:
		var ou: Vector3 = places[place]
		_joueur.velocity = Vector3.ZERO
		_joueur.global_position = ou
		_joueur.reset_physics_interpolation()
		await _images(60)
		var pieds := _joueur.global_position
		_verifier(pieds.distance_to(ou) < 1.5, "%s, %s : le héros tient là, en %s" % [nom, place, _v(pieds)])
		var dessous := _sous_les_pieds()
		var fautifs := {}   # nom -> pourquoi
		var autres := {}    # ce qui s'efface et peut s'effacer
		var caches := []    # les angles où ce qui reste dessiné cache sa tête
		for pente: float in PENTES:
			for cap: float in CAPS:
				_rig.rotation.y = cap
				_rig.pitch_pivot.rotation.x = deg_to_rad(pente)
				await _images(24)  # le bras se pose, l'effacement se fait
				for m: Variant in _fondu.genants:
					if not is_instance_valid(m):
						continue
					var pourquoi := _porte_le_heros(m, dessous)
					if pourquoi == "":
						pourquoi = porteur.call(m)
					if pourquoi != "":
						fautifs[String(m.name)] = pourquoi
					else:
						autres[String(m.name)] = true
				var qui := _ce_qui_cache_la_tete(porteur, dessous)
				if qui != "":
					caches.append("%d° / %d° : %s" % [roundi(rad_to_deg(cap)), roundi(pente), qui])
		_verifier(fautifs.is_empty(), "%s, %s : rien de ce qui le porte ni d'un mur porteur ne s'efface%s ; s'effacent : %s" % [
			nom, place, "" if fautifs.is_empty() else " — EFFACÉS : %s" % [fautifs], autres.keys().slice(0, 8)])
		_verifier(caches.is_empty(), "%s, %s : sa tête se voit à tous les angles (la caméra s'approche)%s" % [
			nom, place, "" if caches.is_empty() else " — cachée %d fois : %s" % [caches.size(), caches.slice(0, 4)]])
		await _caisse(nom, place)


## Une caisse posée entre la caméra et lui, à mi-chemin : elle s'efface.
func _caisse(nom: String, place: String) -> void:
	_rig.rotation.y = 0.0
	_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	await _images(24)
	var caisse := MeshInstance3D.new()
	caisse.name = "CaisseDEssai"
	var forme := BoxMesh.new()
	forme.size = Vector3.ONE * 0.6
	caisse.mesh = forme
	caisse.material_override = StandardMaterial3D.new()
	current_scene.add_child(caisse)
	caisse.global_position = _camera.global_position.lerp(_joueur.global_position + Vector3.UP * 1.0, 0.5)
	await _images(30)
	_verifier(_fondu.genants.has(caisse), "%s, %s : une caisse entre la caméra et lui s'efface toujours" % [nom, place])
	caisse.queue_free()
	await _images(2)


## Le corps sous ses pieds, et l'endroit où il le touche.
func _sous_les_pieds() -> Dictionary:
	var pieds := _joueur.global_position
	var rayon := PhysicsRayQueryParameters3D.create(pieds + Vector3.UP * 0.3, pieds + Vector3.DOWN * 1.5,
		Calques.DECOR | Calques.CRENEAUX, [_joueur.get_rid()])
	return _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)


## « Ce qui le porte » : dessiné par le corps sous ses pieds, ou un dessin sans corps à lui
## dont la boîte contient l'endroit où il pose le pied.
func _porte_le_heros(m: Node, dessous: Dictionary) -> String:
	if dessous.is_empty():
		return ""
	var corps: Node = dessous["collider"]
	if corps.is_ancestor_of(m) or m.is_ancestor_of(corps):
		return "le porte (%s)" % corps.name
	if m is GeometryInstance3D and _corps_de(m) == null:
		var boite: AABB = (m as GeometryInstance3D).global_transform * _boite(m)
		if boite.grow(0.15).has_point(dessous["position"]):
			return "le porte (sous ses pieds)"
	return ""


func _corps_de(m: Node) -> Node:
	var n := m.get_parent()
	while n != null and not n is Viewport:
		if n is CollisionObject3D:
			return n
		n = n.get_parent()
	for enfant in m.get_children():
		if enfant is CollisionObject3D:
			return enfant
	return null


func _boite(m: GeometryInstance3D) -> AABB:
	if m is MeshInstance3D:
		return (m as MeshInstance3D).get_aabb()
	return _fondu._boite_de(m)


## Le rayon de la caméra à sa tête touche-t-il un mur porteur ou ce qui le porte (qui restent
## dessinés) ? Ce qui s'efface ne compte pas.
func _ce_qui_cache_la_tete(porteur: Callable, dessous: Dictionary) -> String:
	var tete := _joueur.global_position + Vector3.UP * 1.5
	var exclus: Array[RID] = [_joueur.get_rid()]
	var espace := _joueur.get_world_3d().direct_space_state
	for coup in 6:
		var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(_camera.global_position, tete, Calques.DECOR, exclus))
		if touche.is_empty():
			return ""
		var corps: Node = touche["collider"]
		var pourquoi: String = porteur.call(corps)
		if pourquoi == "" and not dessous.is_empty() and corps == dessous["collider"]:
			pourquoi = "ce qui le porte (%s)" % corps.name
		if pourquoi != "":
			return "%s à %.1f m de la caméra" % [pourquoi, _camera.global_position.distance_to(touche["position"])]
		exclus.append(touche["rid"])
	return ""


## Posé sur ce qu'il y a sous [param ou] (le terrain, un plancher), 0,1 m au-dessus ; cherché depuis [param haut] m.
func _au_sol(ou: Vector3, haut := 40.0) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * haut, ou + Vector3.DOWN * 30.0, Calques.DECOR, [_joueur.get_rid()])
	return _joueur.get_world_3d().direct_space_state.intersect_ray(rayon).get("position", ou) + Vector3.UP * 0.1


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
