extends SubViewport
## =============================================================================
## bords_dalle.gd — Où est le bord du sol : une image de la dalle, vue de dessus
## =============================================================================
## Chaque point vaut sa distance au vide le plus proche : 0 au bord d'un trou, 1 à
## « portee » mètres ou plus. La matière de la dalle s'en sert pour allumer le tour des trous,
## qui doivent se voir d'un coup d'œil. La carte graphique la refait seulement quand le
## sol change. Sans elle, il faudrait chercher les bords des polygones à la main.

const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const POINTS := 512
const PAS := 16           # jusqu'où chercher le vide, en points ; pareil dans le shader
const MARGE_M := 1.0      # du vide tout autour, pour que le tour de la dalle en soit un

## Le côté de l'image, en mètres ; son milieu est celui de la dalle.
var etendue := 52.0
## La distance que vaut 1, en mètres.
var portee := 1.6

var _dalle: Node3D
var _sol := Node2D.new()
var _vu := []             # ce que montre l'image : [effacements, cases cachées]


func _init(dalle: Node3D) -> void:
	_dalle = dalle
	var demi := 0.0
	for case: Vector2i in dalle.cases():
		for morceau: PackedVector3Array in dalle.morceaux_de(case):
			for point in morceau:
				demi = maxf(demi, maxf(absf(point.x), absf(point.z)))
	etendue = 2.0 * (demi + MARGE_M)
	portee = etendue / POINTS * PAS
	size = Vector2i(POINTS, POINTS)
	disable_3d = true
	render_target_update_mode = UPDATE_DISABLED
	var fond := ColorRect.new()
	fond.color = Color.BLACK
	fond.size = size
	add_child(fond)
	_sol.draw.connect(_dessiner)
	add_child(_sol)
	# D'abord en travers, puis en long : la distance exacte, en 50 lectures par point.
	for en_long: bool in [false, true]:
		var copie := BackBufferCopy.new()
		copie.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		add_child(copie)
		var mesure := ColorRect.new()
		mesure.size = size
		mesure.material = ShaderMaterial.new()
		mesure.material.shader = preload("res://scripts/boss_final/decor/bords_dalle.gdshader")
		mesure.material.set_shader_parameter("en_long", en_long)
		add_child(mesure)


func _process(_delta: float) -> void:
	var vu := [_dalle.changements, _dalle.cases().size() - _dalle.nombre_de_cases_montrees()]
	if vu != _vu:
		_vu = vu
		_sol.queue_redraw()
		render_target_update_mode = UPDATE_ONCE


func _dessiner() -> void:
	var points := PackedVector2Array()
	var triangles := PackedInt32Array()
	if _dalle is DalleEnMorceaux:  # il les a déjà
		points = Transform2D(0.0, Vector2.ONE * POINTS / etendue, 0.0, Vector2.ONE * POINTS / 2.0) * _dalle.triangles_debout()
		triangles = PackedInt32Array(range(points.size()))
		RenderingServer.canvas_item_add_triangle_array(_sol.get_canvas_item(), triangles, points, PackedColorArray([Color.WHITE]))
		return
	for case: Vector2i in _dalle.cases():
		if not _dalle.montree(case):
			continue
		for morceau: PackedVector3Array in _dalle.morceaux_de(case):
			var premier := points.size()
			for i in morceau.size():
				points.append((Vector2(morceau[i].x, morceau[i].z) / etendue + Vector2(0.5, 0.5)) * POINTS)
				if i >= 2:
					triangles.append_array([premier, premier + i - 1, premier + i])
	if not triangles.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_sol.get_canvas_item(), triangles, points, PackedColorArray([Color.WHITE]))
