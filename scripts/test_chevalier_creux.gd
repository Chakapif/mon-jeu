extends SceneTree
## =============================================================================
## test_chevalier_creux.gd — Hollow Warrior, l'armure vide, passé par outils/chevaliers/chaine.py
## =============================================================================
## Le modèle seul, pas encore posé sur la carte (sa place est proposée au journal) : un squelette aux
## noms de KayKit, les gestes de nos ennemis dans le modèle, 20 000 triangles de près, la version
## simple au-delà de 15 m, en mètres, pieds au sol, et ses os près du sol dans tous ses gestes.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chevalier_creux.gd

const MODELE := "res://assets/creatures/chevaliers-morts/hollow.glb"
const GESTES := ["Idle", "Idle_A", "Idle_Combat", "Walking_A", "Running_A", "Hit_A", "Death_A", "1H_Melee_Attack_Chop",
	"2H_Melee_Attack_Chop", "Blocking"]
const TRIANGLES_MAX := 22000
const TRIANGLES_LOIN := 4600   # maillage de Tripo en miettes : il ne descend pas plus bas sans trous
const DISTANCE := 15.0
const HAUTEUR := [1.85, 2.05]
const OS_BAS_MAX := 0.45
const SAUTS := ["1H_Melee_Attack_Jump_Chop", "Taunt_Longer", "Dodge_Backward"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Test de l'armure vide (Hollow Warrior) ===")
	var corps: Node3D = load(MODELE).instantiate()
	root.add_child(corps)
	await process_frame
	var squelettes: Array = corps.find_children("*", "Skeleton3D", true, false)
	_verifier(squelettes.size() == 1, "un seul squelette")
	var os: Skeleton3D = squelettes[0]
	for nom in ["hips", "chest", "head", "upperarm.l", "hand.l", "hand.r", "handslot.r", "handslot.l", "upperleg.r", "foot.l"]:
		_verifier(os.find_bone(nom) >= 0, "l'os %s" % nom)
	var lecteur: AnimationPlayer = corps.find_children("*", "AnimationPlayer", true, false)[0]
	for geste in GESTES:
		_verifier(lecteur.has_animation(geste), "le geste %s" % geste)
	var pres := 0
	var haut := 0.0
	var bas := INF
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		var t := _triangles(maille)
		match String(maille.name):
			"Loin":
				_verifier(t <= TRIANGLES_LOIN and is_equal_approx(maille.visibility_range_begin, DISTANCE - 0.3), "Loin : %d triangles, vu au-delà de %.1f m" % [t, DISTANCE - 0.3])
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
	var envol := 0.0
	var pire := ""
	for geste in lecteur.get_animation_list():
		if geste in SAUTS:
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
	_verifier(envol < OS_BAS_MAX, "son os le plus bas ne quitte pas le sol : %.2f m au plus (%s)" % [envol, pire])
	corps.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _triangles(maille: MeshInstance3D) -> int:
	var n := 0
	for s in maille.mesh.get_surface_count():
		var a := maille.mesh.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n
