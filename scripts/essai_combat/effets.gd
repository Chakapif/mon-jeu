extends Node3D
## Tout ce qui se voit et se sent : éclats d'os, morceaux, secousses,
## micro-arrêt, traînée de l'épée, bord rouge. Tout est court et plafonné.

const MAX_ECLATS := 120
const MAX_MORCEAUX := 70
const MAX_TRAINEES := 16
const GRAVITE := 16.0

var reglages: RefCounted
var camera: Camera3D
var bord: ColorRect
## Intensité du bord rouge, de 0 à 1.
var rouge := 0.0
## Temps restant du clignotement de la barre de souffle.
var refus := 0.0

var _secousse := 0.0
var _temps := 0.0
var _arret := false
var _eclats: MultiMesh
var _os := []          # {"p", "v", "axe", "angle", "tour", "vie", "sol", "taille"}
var _suivant := 0
var _morceaux := []    # {"n", "v", "axe", "tour", "vie", "sol"}
var _trainees := []    # {"noeud", "matiere", "fondu"}
var _prochaine_trainee := 0
var _formes := {}      # Vector2(arc, rayon) -> Mesh
var _gardes: Array[Resource] = []


func _ready() -> void:
	_creer_trainees()
	_eclats = MultiMesh.new()
	_eclats.transform_format = MultiMesh.TRANSFORM_3D
	var os := CapsuleMesh.new()
	os.radius = 0.035
	os.height = 0.2
	os.radial_segments = 6
	os.rings = 2
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.93, 0.89, 0.78)
	os.material = matiere
	_eclats.mesh = os
	_eclats.instance_count = MAX_ECLATS
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = _eclats
	noeud.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	add_child(noeud)
	for i in MAX_ECLATS:
		_os.append({"vie": 0.0})
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func nettoyer() -> void:
	for os in _os:
		os["vie"] = minf(os["vie"], 0.01)
	for morceau in _morceaux:
		morceau["n"].queue_free()
	_morceaux.clear()
	rouge = 0.0
	_secousse = 0.0


func _process(delta: float) -> void:
	_temps += delta
	rouge = maxf(rouge - delta * 1.8, 0.0)
	refus = maxf(refus - delta, 0.0)
	_secousse = maxf(_secousse - delta * maxf(_secousse, 0.03) * 7.0, 0.0)
	if camera != null:
		camera.h_offset = _secousse * sin(_temps * 71.0)
		camera.v_offset = _secousse * sin(_temps * 93.0 + 1.0)
	if bord != null:
		(bord.material as ShaderMaterial).set_shader_parameter("force", rouge)
	for i in MAX_ECLATS:
		_avancer_eclat(i, delta)
	for i in range(_morceaux.size() - 1, -1, -1):
		_avancer_morceau(i, delta)


# --- Os et morceaux ---------------------------------------------------------

func eclats(position_depart: Vector3, elan: Vector3, nombre: int, sol: float, force := 1.0) -> void:
	for i in nombre:
		_os[_suivant] = {
			"p": position_depart + _hasard() * 0.2,
			"v": (elan * randf_range(1.5, 4.0) + _hasard() * 2.0 + Vector3.UP * randf_range(1.5, 4.0)) * force,
			"axe": (_hasard() + Vector3.UP * 0.01).normalized(), "angle": randf() * TAU,
			"tour": randf_range(-20.0, 20.0), "vie": randf_range(0.6, 1.0), "sol": sol + 0.04,
			"taille": randf_range(0.6, 1.4),
		}
		_suivant = (_suivant + 1) % MAX_ECLATS


func _avancer_eclat(i: int, delta: float) -> void:
	var os: Dictionary = _os[i]
	if os["vie"] <= 0.0:
		return
	os["vie"] -= delta
	if os["vie"] <= 0.0:
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		return
	os["v"].y -= GRAVITE * delta
	os["p"] += os["v"] * delta
	if os["p"].y < os["sol"]:
		os["p"].y = os["sol"]
		os["v"] = Vector3(os["v"].x * 0.6, -os["v"].y * 0.4, os["v"].z * 0.6)
		os["tour"] *= 0.6
	os["angle"] += os["tour"] * delta
	var taille: float = os["taille"] * minf(os["vie"] / 0.2, 1.0)
	_eclats.set_instance_transform(i, Transform3D(
		Basis(os["axe"], os["angle"]).scaled(Vector3.ONE * maxf(taille, 0.01)), os["p"]))


## Le squelette vole en morceaux : tête, bras, jambes, arme et bouclier.
func exploser(ennemi: Node3D, poussee: Vector3) -> void:
	var elan := poussee.normalized()
	var force := clampf(poussee.length() / 5.0, 0.7, 1.7)
	var sol := ennemi.global_position.y
	eclats(ennemi.global_position + Vector3.UP, elan, 12, sol, 1.3)
	for piece: MeshInstance3D in ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null or "Eyes" in piece.name or "Cloak" in piece.name:
			continue
		if _morceaux.size() >= MAX_MORCEAUX:
			_morceaux.pop_front()["n"].queue_free()
		var centre := piece.get_aabb().get_center()
		var pivot := Node3D.new()
		var copie := MeshInstance3D.new()
		copie.mesh = piece.mesh
		copie.position = -centre
		pivot.add_child(copie)
		add_child(pivot)
		pivot.global_transform = Transform3D(piece.global_basis, piece.global_transform * centre)
		var hauteur := randf_range(2.5, 5.0)
		if "Head" in piece.name or "Helmet" in piece.name:
			hauteur = randf_range(6.0, 8.0)  # la tête vole plus haut
		_morceaux.append({
			"n": pivot, "sol": sol + 0.15, "vie": randf_range(1.6, 2.2),
			"v": elan * randf_range(1.5, 4.5) * force + _hasard() * 1.8 + Vector3.UP * hauteur * minf(force, 1.3),
			"axe": (_hasard() + Vector3.RIGHT * 0.01).normalized(), "tour": randf_range(-14.0, 14.0),
		})


func _avancer_morceau(i: int, delta: float) -> void:
	var morceau: Dictionary = _morceaux[i]
	var noeud: Node3D = morceau["n"]
	morceau["vie"] -= delta
	if morceau["vie"] <= 0.0:
		noeud.queue_free()
		_morceaux.remove_at(i)
		return
	morceau["v"].y -= GRAVITE * delta
	noeud.global_position += morceau["v"] * delta
	if noeud.global_position.y < morceau["sol"]:
		noeud.global_position.y = morceau["sol"]
		morceau["v"] = Vector3(morceau["v"].x * 0.6, -morceau["v"].y * 0.4, morceau["v"].z * 0.6)
		morceau["tour"] *= 0.5
	noeud.rotate(morceau["axe"], morceau["tour"] * delta)
	if morceau["vie"] < 0.3:
		noeud.scale = Vector3.ONE * maxf(morceau["vie"] / 0.3, 0.02)


func poussiere(pied: Vector3) -> void:
	balayage(pied + Vector3.DOWN * 0.95, 0.0, 360.0, 0.9, Color(0.9, 0.85, 0.7, 0.35), 0.25)


# --- Traînée de l'épée, anneau -------------------------------------------------

## Croissant à hauteur de taille, qui s'efface. [param arc] en degrés, 360 = anneau.
func balayage(centre: Vector3, angle: float, arc: float, rayon: float, couleur: Color, duree: float) -> void:
	var trainee: Dictionary = _trainees[_prochaine_trainee]
	_prochaine_trainee = (_prochaine_trainee + 1) % MAX_TRAINEES
	if trainee["fondu"] != null:
		trainee["fondu"].kill()
	var trace: MeshInstance3D = trainee["noeud"]
	var matiere: StandardMaterial3D = trainee["matiere"]
	trace.mesh = _forme(arc, rayon)
	matiere.albedo_color = couleur
	trace.global_position = centre + Vector3.UP
	trace.rotation.y = angle
	trace.scale = Vector3.ONE * 0.6
	trace.visible = true
	var fondu := trace.create_tween().set_parallel()
	trainee["fondu"] = fondu
	fondu.tween_property(trace, "scale", Vector3.ONE * 1.05, duree).set_ease(Tween.EASE_OUT) \
		.set_trans(Tween.TRANS_CUBIC)
	fondu.tween_property(matiere, "albedo_color:a", 0.0, duree).set_ease(Tween.EASE_IN)
	fondu.chain().tween_callback(trace.hide)


## Les traînées sont créées une fois pour toutes, puis resservies : créer leur
## matière à chaque coup oblige la carte graphique à la préparer à nouveau.
func _creer_trainees() -> void:
	for i in MAX_TRAINEES:
		var matiere := StandardMaterial3D.new()
		matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
		matiere.vertex_color_use_as_albedo = true
		var trace := MeshInstance3D.new()
		trace.material_override = matiere
		trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trace.visible = false
		add_child(trace)
		_trainees.append({"noeud": trace, "matiere": matiere, "fondu": null})


func _forme(arc: float, rayon: float) -> Mesh:
	var cle := Vector2(arc, rayon)
	if _formes.has(cle):
		return _formes[cle]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var pas := int(arc / 10.0)
	for i in pas + 1:
		var a := deg_to_rad(-arc / 2.0 + arc * i / pas)
		var sens := Vector3(sin(a), 0.0, cos(a))
		# Mince aux deux bouts, large au milieu.
		var epaisseur := rayon * (0.45 if arc >= 360.0 else 0.6 * sin(PI * i / pas))
		outil.set_color(Color(1, 1, 1, 1))
		outil.add_vertex(sens * rayon)
		outil.set_color(Color(1, 1, 1, 0))
		outil.add_vertex(sens * (rayon - epaisseur))
	_formes[cle] = outil.commit()
	return _formes[cle]


# --- Préparation au chargement --------------------------------------------------

## Garde en mémoire les modèles de [param chemins] et affiche une fois, minuscule
## devant la caméra, tout ce qui servira en combat : le disque et la carte
## graphique font leur travail ici, plus au milieu d'une vague.
func prechauffer(chemins: Array, ou: Vector3) -> void:
	var essai := Node3D.new()
	add_child(essai)
	essai.global_position = ou
	essai.scale = Vector3.ONE * 0.001
	var voile := creer_voile()
	voile.albedo_color = Color(1, 1, 1, 0.02)
	for chemin in chemins:
		var modele := load(chemin) as PackedScene
		_gardes.append(modele)
		var exemplaire := modele.instantiate()
		essai.add_child(exemplaire)
		for piece: MeshInstance3D in exemplaire.find_children("*", "MeshInstance3D", true, false):
			var morceau := MeshInstance3D.new()  # sans squelette, comme à l'explosion
			morceau.mesh = piece.mesh
			essai.add_child(morceau)
			piece.material_overlay = voile
	for mots in [["CONTRE !", 130], ["Esquivé", 48], ["Sonné", 48], ["À bout de souffle", 44]]:
		essai.add_child(_etiquette(mots[0], Color.WHITE, mots[1]))
	var trainee: MeshInstance3D = _trainees[0]["noeud"]
	trainee.mesh = _forme(120.0, 2.4)
	trainee.global_position = ou
	trainee.scale = essai.scale
	trainee.visible = true
	for i in 10:
		await get_tree().process_frame
	essai.queue_free()
	if _trainees[0]["fondu"] == null:
		trainee.visible = false


# --- Impacts ------------------------------------------------------------------

func coup_puissant(centre: Vector3, rayon: float, touches: int, contre: bool) -> void:
	if contre:
		balayage(centre, 0.0, 360.0, rayon * 1.5, Color(1.0, 0.85, 0.2, 1.0), 0.45)
		balayage(centre + Vector3.UP * 0.6, 0.0, 360.0, rayon, Color(1.0, 1.0, 0.8, 1.0), 0.3)
		texte(centre + Vector3.UP * 2.6, "CONTRE !", Color(1.0, 0.85, 0.2), 130, 0.9)
		_secouer(reglages.secousse_contre)
		_arreter_le_temps(reglages.arret_contre)
		return
	balayage(centre, 0.0, 360.0, rayon, Color(1.0, 0.75, 0.35, 0.7), 0.28)
	if touches > 0:
		_secouer(reglages.secousse_puissant)
		_arreter_le_temps(reglages.arret_puissant)


func joueur_touche() -> void:
	rouge = 1.0
	_secouer(reglages.secousse_blessure)


func refuser_esquive() -> void:
	if refus <= 0.0:
		texte(get_tree().get_first_node_in_group("joueur").global_position + Vector3.UP * 2.2,
			"À bout de souffle", Color(0.75, 0.8, 0.9), 44)
	refus = 0.4


func _secouer(force: float) -> void:
	_secousse = maxf(_secousse, force)


func _arreter_le_temps(duree: float) -> void:
	if _arret or duree <= 0.0:
		return
	_arret = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duree, true, false, true).timeout
	Engine.time_scale = 1.0
	_arret = false


func texte(ou: Vector3, mots: String, couleur: Color, taille: int, duree := 0.6) -> void:
	var etiquette := _etiquette(mots, couleur, taille)
	add_child(etiquette)
	etiquette.global_position = ou
	var fondu := etiquette.create_tween().set_parallel()
	fondu.tween_property(etiquette, "global_position", ou + Vector3.UP * 0.7, duree) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fondu.tween_property(etiquette, "modulate:a", 0.0, duree * 0.4).set_delay(duree * 0.6)
	fondu.tween_property(etiquette, "outline_modulate:a", 0.0, duree * 0.4).set_delay(duree * 0.6)
	fondu.chain().tween_callback(etiquette.queue_free)


func _etiquette(mots: String, couleur: Color, taille: int) -> Label3D:
	var etiquette := Label3D.new()
	etiquette.text = mots
	etiquette.modulate = couleur
	etiquette.font_size = taille
	etiquette.outline_size = taille / 4
	etiquette.pixel_size = 0.006
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.no_depth_test = true
	return etiquette


# --- Voile de couleur sur un personnage ------------------------------------------

func creer_voile() -> StandardMaterial3D:
	var voile := StandardMaterial3D.new()
	voile.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	voile.albedo_color = Color(0, 0, 0, 0)
	return voile


func regler_voile(voile: StandardMaterial3D, pieces: Array[Node], couleur: Color) -> void:
	var visible_avant := voile.albedo_color.a > 0.01
	voile.albedo_color = couleur
	if visible_avant != (couleur.a > 0.01):
		for piece: MeshInstance3D in pieces:
			piece.material_overlay = voile if couleur.a > 0.01 else null


func _hasard() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1))
