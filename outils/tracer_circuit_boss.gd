extends "res://outils/placer_ennemis.gd"
## =============================================================================
## tracer_circuit_boss.gd — Calcule la ronde du dragon autour du lac
## =============================================================================
##   godot --headless --path . --script res://outils/tracer_circuit_boss.gd
##
## Reprend la carte mesurée par placer_ennemis.gd (eau, pentes, décors), élargit
## chaque obstacle de la demi-largeur du dragon, puis relie avec AStarGrid2D
## (intégré à Godot) des étapes placées autour du lac. La rivière empêche de
## boucler : la ronde fait le tour d'une rive de la rivière à l'autre, et le
## dragon revient sur ses pas. Résultat : scenes/essais/boss_dragon.tscn, la
## scène qui le pose (position de départ et circuit, rien d'autre).

const SCENE := "res://scenes/essais/boss_dragon.tscn"
const LAC := Vector2(100.0, -105.0)
const DEGAGEMENT := 3.0  # m, ajoutés à MARGE_DECOR
## Le futur escalier des îles volantes (branche chantier-iles-volantes).
const ESCALIER := Rect2(52.0, -111.0, 46.0, 14.0)
## Étapes, en degrés autour du lac (0 = est, 90 = sud) : de la rive est de la
## rivière à sa rive nord, en passant par le sud, l'ouest et le nord.
const ETAPES := [-20, 15, 50, 90, 130, 160, 180, 200, 235, 270, 290]
const RAYON_ETAPE := 42.0
const ECART_POINTS := 3


func _lancer() -> void:
	_r = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	_pas = 1.0
	_n = int(2.0 * DEMI_COTE / _pas)
	_cases.resize(_n * _n)
	_hauteurs.resize(_n * _n)
	_scene = load("res://scenes/main.tscn").instantiate()
	var bulle := _scene.get_node_or_null("BulleEnnemis")
	if bulle != null:
		bulle.free()
	root.add_child(_scene)
	for i in 5:
		await physics_frame
	for nom in ["Ennemis", "Pnjs", "Boss"]:
		if _scene.has_node(nom):
			_scene.get_node(nom).free()
	await physics_frame
	_mesurer_terrain()
	_retirer_eau()
	_retirer_decors()

	var grille := AStarGrid2D.new()
	grille.region = Rect2i(0, 0, _n, _n)
	grille.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grille.update()
	var rayon := int(ceil(DEGAGEMENT / _pas))
	for i in _cases.size():
		var c := _centre(i)
		if ESCALIER.has_point(c) or CHATEAU.grow(5.0).has_point(c):
			grille.set_point_solid(Vector2i(i % _n, i / _n))
		if _cases[i] == UTILE:
			continue
		for dz in range(-rayon, rayon + 1):
			for dx in range(-rayon, rayon + 1):
				var v := Vector2i(i % _n + dx, i / _n + dz)
				if Vector2(dx, dz).length() <= rayon and grille.region.has_point(v):
					grille.set_point_solid(v)

	var etapes: Array[Vector2i] = []
	for angle in ETAPES:
		var direction := Vector2.from_angle(deg_to_rad(angle))
		# La case libre la plus proche du rayon voulu, dans cette direction.
		for ecart in 60:
			var rayon_essai := RAYON_ETAPE + (ecart + 1) / 2 * (1 if ecart % 2 else -1)
			var case := _case_de(LAC + direction * rayon_essai)
			var v := Vector2i(case % _n, case / _n)
			if not grille.is_point_solid(v):
				etapes.append(v)
				break
	var chemin: Array[Vector2i] = []
	for k in etapes.size() - 1:
		var troncon := grille.get_id_path(etapes[k], etapes[k + 1])
		if troncon.is_empty():
			push_error("tracer_circuit_boss.gd : pas de passage entre %s et %s" % [
				_centre(etapes[k].y * _n + etapes[k].x), _centre(etapes[k + 1].y * _n + etapes[k + 1].x)])
			quit(1)
			return
		chemin.append_array(troncon.slice(0 if k == 0 else 1))

	var points := PackedVector3Array()
	var longueur := 0.0
	var precedent := Vector2.INF
	for k in chemin.size():
		if k % ECART_POINTS != 0 and k != chemin.size() - 1:
			continue
		var p := _centre(chemin[k].y * _n + chemin[k].x)
		if precedent != Vector2.INF:
			longueur += precedent.distance_to(p)
		precedent = p
		points.append(Vector3(p.x, snappedf(_sol(p), 0.01), p.y))
	_ecrire(points)
	print("Circuit : %d étapes, %d points, %.0f m" % [etapes.size(), points.size(), longueur])
	quit()


func _ecrire(points: PackedVector3Array) -> void:
	var nombres := PackedStringArray()
	for p in points:
		nombres.append("%.2f, %.2f, %.2f" % [p.x, p.y, p.z])
	var vers := points[1] - points[0]
	var base := Basis(Vector3.UP, atan2(vers.x, vers.z))
	var f := FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string("""[gd_scene format=3]

; Écrit par outils/tracer_circuit_boss.gd. Le placement du dragon, rien d'autre :
; l'ajouter à une carte le pose, l'enlever le retire.

[ext_resource type="PackedScene" path="res://scenes/boss.tscn" id="1_boss"]

[node name="EssaiBoss" type="Node3D"]

[node name="BossDragon" parent="." instance=ExtResource("1_boss")]
transform = Transform3D(%f, 0, %f, 0, 1, 0, %f, 0, %f, %f, %f, %f)
circuit = PackedVector3Array(%s)
""" % [base.x.x, base.z.x, base.x.z, base.z.z, points[0].x, points[0].y + 0.1, points[0].z,
		", ".join(nombres)])
	f.close()
