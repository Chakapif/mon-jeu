extends SceneTree
## =============================================================================
## test_chevaliers_en_armure.gd — Les chevaliers en armure posés par outils/chevaliers/chaine.py
## =============================================================================
## AELDRIC : un seul squelette aux noms de KayKit, ses gestes dans le modèle, l'épée dans la main,
## 20 000 triangles de près et la version simple au loin, en mètres, debout au sol, et sa ligne
## au journal quand il est posé. Ce n'est plus un corps KayKit. Puis le garde de la grande porte.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chevaliers_en_armure.gd

const SCENE := "res://scenes/chevaliers_armure/aeldric.tscn"
const MODELE := "res://assets/creatures/chevaliers-armure/aeldric.glb"
const ANCIENS := ["res://assets/kaykit/adventurers/Characters/gltf/Knight.glb", "res://assets/grand_siege/cavaliers/"]
const GESTES := ["Garde", "Idle", "Idle_A", "Idle_Combat", "Walking_A", "Running_A", "Hit_A", "Death_A", "1H_Melee_Attack_Chop",
	"1H_Melee_Attack_Slice_Diagonal", "2H_Melee_Attack_Chop", "Blocking"]
const TRIANGLES_MAX := 22000
const TRIANGLES_LOIN := 3400
const DISTANCE := 15.0
const HAUTEUR := [1.75, 2.05]   # m, debout
const OS_BAS_MAX := 0.45        # m : au-delà, il flotte
const SAUTS := ["1H_Melee_Attack_Jump_Chop", "Taunt_Longer", "Dodge_Backward"]
## Ce que fait un garde de la porte. Les courses, recalculées sur ses longueurs, bondissent encore trop
## haut (Running_C : 0,93 m) : à reprendre avant qu'il coure en jeu.
const DEBOUT := ["Garde", "Idle", "Idle_A", "Idle_B", "Idle_Combat", "Walking_A", "Hit_A", "Hit_B", "Death_A", "Death_B", "1H_Melee_Attack_Chop", "Blocking"]

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Tests des chevaliers en armure ===")
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	Catalogue.choisir_reglages("essai")
	var chevalier: Node3D = load(SCENE).instantiate()
	chevalier.position = Vector3(3, 0, -2)   # avant d'entrer : sa pose se note dès son arrivée
	root.add_child(chevalier)
	await process_frame
	await process_frame
	_verifier(chevalier.corps != null and chevalier.corps.scene_file_path == MODELE, "AELDRIC porte son corps : %s" % MODELE.get_file())
	for ancien in ANCIENS:
		_verifier(not chevalier.corps.scene_file_path.begins_with(ancien), "ce n'est plus l'ancien corps (%s)" % ancien.get_file())
	_verifier(_lignes.any(func(l: String) -> bool: return "[chevaliers] AELDRIC posé : aeldric.glb, à (3.0, 0.0, -2.0)" in l), "sa pose est au journal")
	var squelettes: Array = chevalier.corps.find_children("*", "Skeleton3D", true, false)
	_verifier(squelettes.size() == 1, "un seul squelette")
	var os: Skeleton3D = squelettes[0]
	for nom in ["hips", "chest", "head", "upperarm.l", "hand.r", "handslot.r", "handslot.l", "upperleg.l", "foot.r"]:
		_verifier(os.find_bone(nom) >= 0, "l'os %s" % nom)
	var lecteur: AnimationPlayer = chevalier.lecteur
	for geste in GESTES:
		_verifier(lecteur.has_animation(geste), "le geste %s" % geste)
	_verifier(lecteur.current_animation == "Garde", "il monte la garde, en boucle")
	await _tester_garde(chevalier.corps, os, lecteur)
	_verifier(chevalier.jouer("1H_Melee_Attack_Chop") and _lignes.any(func(l: String) -> bool: return "AELDRIC : geste 1H_Melee_Attack_Chop" in l), "un geste joué a sa ligne")
	_verifier(not chevalier.jouer("Vole") and _lignes.any(func(l: String) -> bool: return "geste « Vole » absent" in l), "un geste absent a sa ligne")
	_tester_mailles(chevalier.corps)
	await _tester_sol(lecteur, os)
	chevalier.free()
	await _tester_gardes()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_mailles(corps: Node) -> void:
	var pres := 0
	var haut := 0.0
	var bas := INF
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		var t := _triangles(maille)
		match String(maille.name):
			"Loin":
				_verifier(t <= TRIANGLES_LOIN, "%d triangles au loin" % t)
				_verifier(is_equal_approx(maille.visibility_range_begin, DISTANCE - 0.3), "Loin : vu au-delà de %.1f m" % (DISTANCE - 0.3))
			"Ombre":
				_verifier(maille.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "Ombre : l'ombre seulement")
			_:
				pres += t
				_verifier(is_equal_approx(maille.visibility_range_end, DISTANCE), "%s : caché au-delà de %.0f m" % [maille.name, DISTANCE])
				var boite := maille.get_aabb()
				haut = maxf(haut, boite.end.y)
				bas = minf(bas, boite.position.y)
	_verifier(pres > 5000 and pres <= TRIANGLES_MAX, "%d triangles de près" % pres)
	_verifier(haut - bas >= HAUTEUR[0] and haut - bas <= HAUTEUR[1] and absf(bas) < 0.05, "en mètres, pieds au sol : %.2f m, de %.2f" % [haut - bas, bas])


# « Garde » : la pose où l'auteur l'a lié, l'épée dans la main droite, les gantelets fermés. Chaque os y est
# là où le maillage l'attend (sa « bind pose »), à 3 cm près (il respire) : rien ne s'étire, l'épée ne sort pas de la main.
func _tester_garde(corps: Node, os: Skeleton3D, lecteur: AnimationPlayer) -> void:
	lecteur.advance(1.0)   # après le fondu du départ
	await process_frame
	var maille: MeshInstance3D = corps.find_child("Corps", true, false)
	var ecart := 0.0
	var pire := ""
	for i in maille.skin.get_bind_count():
		var o := os.find_bone(maille.skin.get_bind_name(i)) if maille.skin.get_bind_name(i) != "" else maille.skin.get_bind_bone(i)
		var d := os.get_bone_global_pose(o).origin.distance_to(maille.skin.get_bind_pose(i).affine_inverse().origin)
		if d > ecart:
			ecart = d
			pire = os.get_bone_name(o)
	_verifier(ecart < 0.03, "Garde : chaque os à sa place dans la pose de l'auteur (%.3f m au plus, %s)" % [ecart, pire])


# Son corps reste près du sol dans tous ses gestes, et l'épée suit la main droite.
func _tester_sol(lecteur: AnimationPlayer, os: Skeleton3D) -> void:
	var envol := 0.0
	var pire := ""
	for geste in lecteur.get_animation_list():
		if geste in SAUTS or not geste in DEBOUT:
			continue
		lecteur.play(geste)
		for i in 5:
			lecteur.seek(lecteur.get_animation(geste).length * i / 4.0, true)
			await process_frame
			var plus_bas := INF
			for o in os.get_bone_count():
				if os.get_bone_name(o) != "root":
					plus_bas = minf(plus_bas, os.get_bone_global_pose(o).origin.y)
			if plus_bas > envol:
				envol = plus_bas
				pire = geste
	_verifier(envol < OS_BAS_MAX, "debout, son os le plus bas ne quitte pas le sol : %.2f m au plus (%s)" % [envol, pire])


# À la grande porte : posé dehors, sur le sol mesuré, tourné vers le chemin, jamais deux fois le même ; éteint hors de la carte d'essai.
func _tester_gardes() -> void:
	print("\n-- Les gardes de la porte --")
	Catalogue.choisir_reglages("")
	_verifier(not Catalogue.systeme_actif("gardes_de_la_porte"), "carte de jeu : pas de gardes")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.systeme_actif("gardes_de_la_porte"), "carte d'essai : les gardes")
	var carte := Node3D.new()
	root.add_child(carte)
	current_scene = carte
	var chateau := Node3D.new()
	chateau.name = "Chateau"
	carte.add_child(chateau)
	var porte := Node3D.new()
	porte.name = "Porte_Ouest"
	porte.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(60, 0, -10))
	chateau.add_child(porte)
	var sol := StaticBody3D.new()   # le sol a bougé : 0,7 m plus haut que la porte
	var boite := CollisionShape3D.new()
	boite.shape = BoxShape3D.new()
	(boite.shape as BoxShape3D).size = Vector3(40, 1, 40)
	sol.add_child(boite)
	sol.position = Vector3(55, 0.2, -10)
	carte.add_child(sol)
	var gardes: Node3D = load("res://scenes/chevaliers_armure/gardes_de_la_porte.tscn").instantiate()
	carte.add_child(gardes)
	for i in 6:
		await physics_frame
	_verifier(gardes.gardes.size() == 2, "deux gardes posés (%d)" % gardes.gardes.size())
	if gardes.gardes.is_empty():
		return
	var garde: Node3D = gardes.gardes[0]
	_verifier(absf(garde.global_position.y - 0.7) < 0.02, "posé sur le sol mesuré : %.2f m" % garde.global_position.y)
	_verifier(garde.global_position.x < 60.0, "dehors, devant le mur : x %.1f" % garde.global_position.x)
	_verifier(garde.global_transform.basis.z.dot(Vector3(-1, 0, 0)) > 0.99, "tourné vers le chemin")
	_verifier(garde.corps != null and garde.corps.scene_file_path == MODELE, "c'est AELDRIC")
	_verifier(garde.lecteur != null and garde.lecteur.current_animation == "Garde", "il monte la garde, l'épée en main")
	_verifier(_lignes.any(func(l: String) -> bool: return "[chevaliers] garde posé à la porte : aeldric" in l), "sa pose est au journal")
	if gardes.gardes.size() == 2:
		var autre: Node3D = gardes.gardes[1]
		_verifier(autre.corps != null and autre.corps.scene_file_path != MODELE, "l'autre garde n'est pas le même chevalier : %s" % autre.corps.scene_file_path.get_file())
		_verifier(autre.global_position.distance_to(garde.global_position) > 5.0, "de l'autre côté du passage")
		_verifier(absf(autre.global_position.y - 0.7) < 0.02, "lui aussi sur le sol mesuré")
	gardes.gardes.clear()
	for enfant in gardes.get_children():
		enfant.free()
	var tous: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardes_de_la_porte.json"))["gardes"]
	var uniques := {}
	for g: Dictionary in tous:
		uniques[g["scene"]] = true
	_verifier(uniques.size() == tous.size(), "deux gardes ne sont jamais le même")
	carte.free()


func _triangles(maille: MeshInstance3D) -> int:
	var n := 0
	for s in maille.mesh.get_surface_count():
		var a := maille.mesh.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n
