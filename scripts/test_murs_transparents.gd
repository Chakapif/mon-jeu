extends SceneTree
## =============================================================================
## test_murs_transparents.gd — Les murs des Ruines ne cachent plus le Griffon
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_murs_transparents.gd
##
## Moins hauts, chacun son maillage, et celui qui passe entre la caméra et le Griffon
## pâlit, puis redevient plein. Leurs collisions suivent leur hauteur ; l'abri contre
## la rafale est vérifié par test_boss_final_air.gd.

const PLATEFORME := "res://scenes/boss_final/air/plateforme.tscn"
const HAUT := Vector3(0.0, 600.0, 0.0)
const PLUS_HAUT_M := 6.4      # le plus haut pan, avant
const PLUS_BAS_M := 3.2       # le plus bas

var _echecs := 0
var _journal: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _note(texte: String) -> bool:
	return _journal.any(func(l: String) -> bool: return texte in l)


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "boss air" in ligne:
			_journal.append(ligne))
	var monde := Node3D.new()
	root.add_child(monde)
	var camera := Camera3D.new()
	monde.add_child(camera)
	camera.current = true
	var arene: Node3D = load(PLATEFORME).instantiate()
	arene.position = HAUT
	monde.add_child(arene)
	await _images(5)
	var ruines: Node3D = arene.ilots["ruines"]
	var murs: Array = ruines.murs
	var part: float = ruines.hauteur_murs
	print("\n-- Moins hauts --")
	_verifier(murs.size() == 7 and murs.all(func(m: MeshInstance3D) -> bool: return m.mesh.get_surface_count() > 0),
		"sept pans, chacun son maillage (%d)" % murs.size())
	var hauts: Array = murs.map(func(m: MeshInstance3D) -> float: return m.get_aabb().end.y * m.global_basis.get_scale().y)
	var larges: Array = murs.map(func(m: MeshInstance3D) -> float: return maxf(m.get_aabb().size.x, m.get_aabb().size.z))
	_verifier(larges.max() < 8.0, "chaque pan a sa propre boîte, pas celle de tous (%.1f m au plus)" % larges.max())
	_verifier(part < 1.0 and hauts.max() <= (PLUS_HAUT_M + 1.1) * part + 0.2,
		"le plus haut fait %.1f m (%.0f %% de sa hauteur)" % [hauts.max(), 100.0 * part])
	var boites: Array = ruines.get_node("Socle").get_children().filter(func(f: CollisionShape3D) -> bool: return f.shape is BoxShape3D)
	var hauteurs: Array = boites.map(func(f: CollisionShape3D) -> float: return f.shape.size.y)
	_verifier(boites.size() == 7 and hauteurs.max() <= PLUS_HAUT_M * part + 0.01 and hauteurs.min() >= 1.8,
		"leurs collisions suivent : de %.1f à %.1f m, plus hautes que le héros" % [hauteurs.min(), hauteurs.max()])
	_verifier(absf(hauteurs.min() - PLUS_BAS_M * part) < 0.01, "le plus bas garde %.1f m" % hauteurs.min())
	_verifier(_note("murs des Ruines à 60 %"), "le journal dit leur hauteur")

	print("\n-- Transparents devant le Griffon --")
	var griffon: Node3D = arene.griffon
	var mur: MeshInstance3D = murs[0]
	var centre: Vector3 = mur.global_transform * mur.get_aabb().get_center()
	var vers: Vector3 = griffon.global_position + Vector3.UP * arene.reglages["arene"]["murs_transparents"]["hauteur_visee_m"]
	camera.global_position = centre + (centre - vers).normalized() * 6.0
	camera.look_at(vers)
	await _images(40)
	var autres: Array = murs.filter(func(m: MeshInstance3D) -> bool: return m != mur and not arene.get_node("MursTransparents").cache(m))
	_verifier(autres.size() >= 4, "la plupart des autres ne le cachent pas (%d sur 6)" % autres.size())
	_verifier(mur.transparency > 0.6, "le pan devant lui pâlit : %.2f" % mur.transparency)
	_verifier(murs.filter(func(m: MeshInstance3D) -> bool: return m.transparency < 0.01).size() >= 4,
		"loin de la ligne de vue, ils restent pleins %s" % [murs.map(func(m: MeshInstance3D) -> String:
			return "%s %.2f%s" % [m.name, m.transparency, " (cache)" if arene.get_node("MursTransparents").cache(m) else ""])])
	_verifier(_note("%s transparent : il cache le boss" % mur.name), "le journal le dit")
	# Vu de l'autre côté, plus rien ne le cache.
	camera.global_position = vers + (vers - centre).normalized() * 8.0 + Vector3.UP * 3.0
	camera.look_at(vers)
	await _images(40)
	_verifier(mur.transparency == 0.0, "vu d'ailleurs, il redevient plein : %.2f" % mur.transparency)
	_verifier(_note("%s de nouveau plein" % mur.name), "le journal le dit aussi")
	_verifier(ruines.get_node("Socle").get_children().all(func(f: CollisionShape3D) -> bool: return not f.disabled),
		"transparent ou non, ses collisions restent : un abri reste un abri")
	arene.free()
	monde.free()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
