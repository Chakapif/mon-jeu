extends SceneTree
## =============================================================================
## test_porte_de_guerre.gd — La grande porte de la muraille : fermée, ouverte, jamais traversée
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_porte_de_guerre.gd
## La porte seule, dans une scène vide. Sa place dans le mur : test_muraille.gd.

const Porte := preload("res://scripts/porte_de_guerre.gd")
const PAYS := "un_pays_d_essai"
const TRIANGLES_MAX := 31000
const LOIN_MAX := 6500
## Un héros à pied, et un cavalier : largeur, hauteur, longueur (m).
const A_PIED := Vector3(0.9, 1.9, 0.9)
const A_CHEVAL := Vector3(1.4, 3.2, 2.8)

var _echecs := 0


class Pays extends Node:
	var la := false

	func est_la() -> bool:
		return la


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Tests de la porte de guerre ===")
	var porte := _poser({"nom": "Porte d'essai", "mene_a": PAYS, "phrase": "Barrée."})
	await _physique(3)
	_tester_modele(porte)
	await _tester_blocage(porte)
	_tester_les_feux(porte)
	await _tester_ouverture(porte)
	porte.free()
	await _tester_sans_pays()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _poser(fiche: Dictionary) -> Node3D:
	var porte := Porte.new()
	porte.fiche = fiche
	porte.reglages = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/muraille.json"))["portes"]
	porte.pierre = StandardMaterial3D.new()
	root.add_child(porte)
	return porte


func _physique(images: int) -> void:
	for i in images:
		await physics_frame


func _tester_modele(porte: Node3D) -> void:
	print("\n-- Le modèle --")
	var pres := 0
	var loin := 0
	var sans_matiere := []
	for vue: MeshInstance3D in porte.find_children("*", "MeshInstance3D", true, false):
		if not _est_de_la_porte(vue):
			continue  # la doublure, les braseros et les torches
		var compte := 0
		for surface in vue.mesh.get_surface_count():
			compte += (vue.mesh as ArrayMesh).surface_get_array_index_len(surface) / 3
		if vue.material_override == null and vue.get_active_material(0) == null:
			sans_matiere.append(vue.name)
		if vue.visibility_range_begin > 0.0:
			loin += compte
			_verifier(vue.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%s : son ombre, de loin" % vue.name)
		elif vue.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			pres += compte
	_verifier(pres > 0 and pres <= TRIANGLES_MAX, "%d triangles de près" % pres)
	_verifier(loin > 0 and loin <= LOIN_MAX, "%d triangles de loin" % loin)
	_verifier(sans_matiere.is_empty(), "chaque morceau a sa matière %s" % [sans_matiere])


func _est_de_la_porte(vue: MeshInstance3D) -> bool:
	return ["cadre", "battant", "barre", "herse"].any(func(debut: String) -> bool: return String(vue.name).begins_with(debut))


# Ce qui passe d'un côté à l'autre, au milieu ou de côté.
func _passe(taille: Vector3, x: float, de: float, vers: float, bas := 0.1) -> bool:
	var boite := BoxShape3D.new()
	boite.size = taille
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.collision_mask = 1
	demande.transform.origin = Vector3(x, bas + taille.y / 2.0, de)
	demande.motion = Vector3(0.0, 0.0, vers - de)
	return root.world_3d.direct_space_state.cast_motion(demande)[0] >= 1.0


func _tester_blocage(porte: Node3D) -> void:
	print("\n-- Fermée --")
	await _physique(2)
	_verifier(not porte.ouverte, "fermée au départ")
	var trous := []
	for i in range(-17, 18):
		for bas: float in [0.1, 2.0, 4.0, 6.0, 9.0, 12.0]:
			for sens: float in [1.0, -1.0]:
				if _passe(Vector3(0.3, 0.6, 0.3), i * 0.5, 9.0 * sens, -9.0 * sens, bas):
					trous.append([i * 0.5, bas, sens])
	for sens: float in [1.0, -1.0]:
		for haut: float in [1.0, 3.0, 5.0, 8.0]:
			var rayon := PhysicsRayQueryParameters3D.create(Vector3(0.0, haut, 9.0 * sens), Vector3(0.0, haut, -9.0 * sens), 1)
			if root.world_3d.direct_space_state.intersect_ray(rayon).is_empty():
				trous.append(["entre les battants", haut, sens])
	_verifier(trous.is_empty(), "rien ne passe, ni au milieu, ni de côté, ni au-dessus %s" % [trous.slice(0, 5)])


func _tester_les_feux(porte: Node3D) -> void:
	print("\n-- Ses feux --")
	var lueurs := porte.find_children("*", "OmniLight3D", true, false).filter(func(l: Node3D) -> bool: return l.is_visible_in_tree())
	_verifier(lueurs.size() == 2 and lueurs.all(func(l: OmniLight3D) -> bool: return not l.shadow_enabled), "deux braseros, sans ombre")
	_verifier(not _passe(A_PIED, 6.8, 9.0, 4.4), "on ne traverse pas un brasero")


func _tester_ouverture(porte: Node3D) -> void:
	print("\n-- Le héros approche --")
	var heros := Node3D.new()
	root.add_child(heros)
	heros.global_position = Vector3(0.0, 0.0, 20.0)
	porte.regarder(heros)
	_verifier(not porte.ouverte, "sans pays derrière, elle reste fermée")
	var pays := Pays.new()
	root.add_child(pays)
	pays.add_to_group(PAYS)
	var sol := StaticBody3D.new()  # celui du pays
	var dalle := CollisionShape3D.new()
	dalle.shape = BoxShape3D.new()
	dalle.shape.size = Vector3(40.0, 1.0, 20.0)
	sol.add_child(dalle)
	root.add_child(sol)
	sol.global_position = Vector3(0.0, -0.5, -12.0)
	await _physique(2)
	porte.regarder(heros)
	_verifier(not porte.ouverte, "le pays n'est pas encore posé : fermée")
	pays.la = true
	heros.global_position.z = 80.0
	porte.regarder(heros)
	_verifier(not porte.ouverte, "le héros est loin : fermée")
	heros.global_position.z = 40.0
	porte.regarder(heros)
	_verifier(porte.ouverte and porte.en_mouvement(), "le pays est là, le héros approche : elle s'ouvre")
	await _physique(12)
	_verifier(not _passe(A_PIED, 0.0, 6.0, -8.0), "à peine entrouverte, on ne passe pas encore")
	await _physique(300)
	_verifier(not porte.en_mouvement(), "elle a fini de s'ouvrir")
	var allumes := porte.find_children("*", "OmniLight3D", true, false).filter(func(l: Node3D) -> bool: return l.is_visible_in_tree())
	_verifier(allumes.size() == 4 and allumes.all(func(l: Node3D) -> bool: return absf(l.get_parent().global_position.y) < 0.2), "deux feux de plus derrière elle, posés sur le sol")
	for sens: float in [1.0, -1.0]:
		_verifier(_passe(A_PIED, 0.0, 9.0 * sens, -9.0 * sens) and _passe(A_PIED, 1.9, 9.0 * sens, -9.0 * sens)
			and _passe(A_PIED, -1.9, 9.0 * sens, -9.0 * sens), "on passe à pied, %s" % ("en partant" if sens > 0.0 else "en revenant"))
		_verifier(_passe(A_CHEVAL, 0.0, 9.0 * sens, -9.0 * sens), "et à cheval")
	# Parti devant le cadre : une forme déjà dans un battant ne le verrait pas.
	_verifier(not _passe(A_PIED, 3.4, 9.0, -9.0) and not _passe(A_PIED, -3.4, 9.0, -9.0), "pas à travers les battants ouverts")
	for cote: float in [-1.0, 1.0]:
		var rayon := PhysicsRayQueryParameters3D.create(Vector3(0.0, 3.0, -2.5), Vector3(cote * 6.0, 3.0, -2.5), 1)
		_verifier(not root.world_3d.direct_space_state.intersect_ray(rayon).is_empty(), "un battant ouvert arrête un tir")
	_verifier(not _passe(A_PIED, 6.0, 9.0, -9.0) and not _passe(A_PIED, 0.0, 9.0, -9.0, 8.0), "ni par les montants, ni au-dessus de la herse")

	print("\n-- Il s'éloigne --")
	heros.global_position.z = 70.0
	porte.regarder(heros)
	_verifier(porte.ouverte, "à 70 m, elle attend")
	var quelqu_un := CharacterBody3D.new()
	quelqu_un.collision_layer = 2
	var forme := CollisionShape3D.new()
	forme.shape = CapsuleShape3D.new()
	quelqu_un.add_child(forme)
	root.add_child(quelqu_un)
	quelqu_un.global_position = Vector3(0.0, 1.0, -2.0)
	heros.global_position.z = 100.0
	await _physique(2)
	porte.regarder(heros)
	_verifier(porte.ouverte, "quelqu'un est sur le seuil : elle ne se ferme pas sur lui")
	quelqu_un.free()
	await _physique(2)
	porte.regarder(heros)
	_verifier(not porte.ouverte, "le seuil est libre : elle se ferme")
	await _physique(300)
	await _tester_blocage(porte)
	heros.free()
	pays.free()
	sol.free()


func _tester_sans_pays() -> void:
	print("\n-- Une porte barrée --")
	var porte := _poser({"nom": "Porte barrée", "phrase": "Barrée."})
	var heros := Node3D.new()
	root.add_child(heros)
	heros.global_position = Vector3(0.0, 0.0, 5.0)
	await _physique(2)
	porte.regarder(heros)
	_verifier(not porte.ouverte and porte._dit, "elle ne s'ouvre jamais, et le dit une fois")
	heros.global_position.z = 60.0
	porte.regarder(heros)
	_verifier(not porte._dit, "le héros reparti, elle pourra le redire")
	heros.free()
	porte.free()
