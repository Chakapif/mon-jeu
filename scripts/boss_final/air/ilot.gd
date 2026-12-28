extends "res://scripts/iles_volantes.gd"
## =============================================================================
## ilot.gd — Un îlot du Griffon : le Roc, les Ruines ou le Nid
## =============================================================================
## La roche, l'herbe et leur maillage viennent d'iles_volantes.gd ; ici, un seul
## îlot, qui peut tourner avec les autres (AnimatableBody3D : le joueur posé
## dessus est emporté), se fissurer, tomber et revenir.
## Son centre est à l'origine du nœud, son sol à y = 0.

## Un piqué vient de le marquer ([param nombre] fissures).
signal fissure(nombre: int)
## Il va tomber dans « tremble_s ».
signal condamne
signal tombe
signal revenu

const GRIS := Color(0.58, 0.58, 0.63)
const GRIS_SOMBRE := Color(0.36, 0.36, 0.42)
const PIERRE_CLAIRE := Color(0.78, 0.74, 0.65)
const PAILLE := Color(0.72, 0.5, 0.18)
const PLUME := Color(1.0, 0.8, 0.25)
const PROFONDEUR_CHUTE := 60.0

## « roc », « ruines » ou « nid ».
var usage := ""
var rayon := 10.0
var fissures := 0
## Faux tant qu'il est tombé.
var present := true

var _fiche: Dictionary
var _socle: AnimatableBody3D
var _tremble := -1.0   # secondes avant de tomber
var _absent := -1.0    # secondes avant de revenir
var _traits: MeshInstance3D
var _chute: Tween


## [param teinte] multiplie toutes ses couleurs.
func installer(nom: String, le_rayon: float, fiche_fissures: Dictionary, teinte := Color.WHITE) -> void:
	usage = nom
	name = nom.capitalize()
	rayon = le_rayon
	_fiche = fiche_fissures
	_matiere.albedo_color = teinte


# Rien de l'archipel : ni groupe, ni carte des chemins, ni gardiens, ni arbres.
func _ready() -> void:
	_matiere.vertex_color_use_as_albedo = true
	_matiere.roughness = 0.9
	positions = [Vector4(0.0, 0.0, 0.0, rayon)]
	_construire_ile(0)
	get_node("Obstacle1").free()  # pour le dragon volant de la carte, pas ici
	for corps in _corps:
		corps.free()
	_corps.clear()
	_socle = AnimatableBody3D.new()
	_socle.name = "Socle"
	_socle.sync_to_physics = false  # c'est l'arène qui le fait tourner
	add_child(_socle)
	_solide(_dalle(), Vector3.ZERO)
	match usage:
		"roc":
			_habiller_le_roc()
		"ruines":
			_habiller_les_ruines()
		"nid":
			_habiller_le_nid()
	_traits = MeshInstance3D.new()
	_traits.name = "Fissures"
	add_child(_traits)


## Vrai s'il est là pour de bon : on peut y aller.
func solide() -> bool:
	return present and _tremble < 0.0


## Distance à plat d'un point du monde au centre.
func distance_au_centre(point: Vector3) -> float:
	var p := to_local(point)
	return Vector2(p.x, p.z).length()


## Vrai si ce point est au-dessus de l'îlot, à hauteur d'homme ou d'un saut.
func contient(point: Vector3) -> bool:
	var y := to_local(point).y
	return present and distance_au_centre(point) <= rayon and y > -1.5 and y < 6.0


## Le point du sol le plus proche de [param point], à « bord » mètres du vide.
func sol_sous(point: Vector3, bord_garde := 0.0) -> Vector3:
	var p := to_local(point) * Vector3(1, 0, 1)
	return to_global(p.limit_length(rayon - bord_garde))


## Un piqué. Le Roc ne le sent pas.
func fissurer(point: Vector3) -> void:
	if usage == "roc" or not solide():
		return
	fissures += 1
	_dessiner_les_fissures(to_local(point))
	fissure.emit(fissures)
	if fissures >= int(_fiche["max"]):
		_tremble = float(_fiche["tremble_s"])
		condamne.emit()


## Le remet entier tout de suite (fin du combat).
func reparer() -> void:
	_tremble = -1.0
	_absent = -1.0
	_revenir()


func _physics_process(delta: float) -> void:
	if _tremble >= 0.0:
		_tremble -= delta
		# Seul le dessin tremble : le sol, lui, reste sûr jusqu'au bout.
		get_node("Ile1").position = Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08))
		if _tremble < 0.0:
			_tomber()
	elif _absent >= 0.0:
		_absent -= delta
		if _absent < 0.0:
			_revenir()


func _tomber() -> void:
	present = false
	_tremble = -1.0
	_absent = float(_fiche["absent_s"])
	_collisions(false)
	_chute = create_tween()
	_chute.tween_property(self, "position:y", -PROFONDEUR_CHUTE, 1.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_chute.tween_callback(hide)
	tombe.emit()


func _revenir() -> void:
	if present and fissures == 0:
		return
	var etait_tombe := not present
	if _chute != null:
		_chute.kill()
	present = true
	fissures = 0
	_traits.mesh = null
	get_node("Ile1").position = Vector3.ZERO
	visible = true
	position.y = 0.0
	reset_physics_interpolation()
	_collisions(true)
	if etait_tombe:
		revenu.emit()


func _collisions(actives: bool) -> void:
	for forme: CollisionShape3D in _socle.get_children():
		forme.set_deferred("disabled", not actives)


# --- Fabrication ----------------------------------------------------------------

func _solide(forme: Shape3D, place: Vector3, angle := 0.0) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = place
	collision.rotation.y = angle
	_socle.add_child(collision)


# Le sol : une dalle au contour exact de l'herbe, pleine, pour porter en tournant.
func _dalle() -> ConvexPolygonShape3D:
	var points := PackedVector3Array()
	for k in COTES:
		var angle := TAU * k / COTES
		for y: float in [0.0, -1.5]:
			points.append(Vector3(cos(angle) * rayon, y, sin(angle) * rayon))
	var forme := ConvexPolygonShape3D.new()
	forme.points = points
	return forme


func _nouveau_dessin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


# Un disque à plat, juste au-dessus de l'herbe.
func _disque(st: SurfaceTool, r: float, y: float, couleur: Color) -> void:
	for k in COTES:
		var a := TAU * k / COTES
		var b := TAU * (k + 1) / COTES
		_triangle(st, Vector3(0, y, 0), Vector3(cos(a) * r, y, sin(a) * r),
			Vector3(cos(b) * r, y, sin(b) * r), Vector3.UP, couleur)


# Une dalle de pierre nue et des blocs dressés au bord : gris de loin.
func _habiller_le_roc() -> void:
	var st := _nouveau_dessin()
	_disque(st, rayon - 0.4, 0.03, GRIS)
	_disque(st, rayon - 3.0, 0.05, GRIS.lightened(0.15))
	_maillage("Dalle", st)
	# Des blocs qui dépassent sur le côté, à ras du sol : ils n'arrêtent personne.
	var blocs := _nouveau_dessin()
	for k in 16:
		var angle := TAU * (k + 0.5) / 16.0
		var taille := Vector3(2.2 + 0.6 * (k % 3), 1.6 + 0.9 * (k % 2), 1.8)
		_boite(blocs, Transform3D(Basis(Vector3.UP, -angle + 0.3 * (k % 4)),
			Vector3(cos(angle), 0.0, sin(angle)) * rayon + Vector3.UP * (0.12 - taille.y * 0.5)), taille,
			GRIS_SOMBRE if k % 2 else GRIS)
	_maillage("Blocs", blocs)


# De hauts pans de mur face au centre de l'arène (d'où souffle le vent). Entre
# eux, un passage pour chaque courant (à 15 et 45 degrés de part et d'autre) : on
# s'abrite, et on peut encore tirer. L'arrière est ouvert : pas de détour quand il
# faut partir vite.
func _habiller_les_ruines() -> void:
	var dallage := _nouveau_dessin()
	_disque(dallage, rayon - 3.5, 0.03, PIERRE_CLAIRE.darkened(0.1))
	_maillage("Dallage", dallage)
	var murs := _nouveau_dessin()
	var vers_le_centre := atan2(-position.z, -position.x)
	# [angle depuis le centre de l'arène, largeur, hauteur]
	for mur: Array in [[0.0, 1.9, 6.4], [30.0, 1.9, 5.4], [-30.0, 1.9, 5.8], [75.0, 3.8, 4.8],
			[-75.0, 3.8, 5.2], [118.0, 3.0, 3.2], [-118.0, 3.0, 3.8]]:
		var angle := vers_le_centre + deg_to_rad(mur[0])
		var place := Vector3(cos(angle), 0.0, sin(angle)) * (rayon - 3.2)
		var base := Basis(Vector3.UP, -angle + PI / 2.0)
		var taille := Vector3(mur[1], mur[2], 0.8)
		_boite(murs, Transform3D(base, place + Vector3.UP * mur[2] * 0.5), taille, PIERRE_CLAIRE)
		# Le haut est cassé : deux créneaux de hauteurs différentes.
		_boite(murs, Transform3D(base, place + base.x * mur[1] * 0.3 + Vector3.UP * (mur[2] + 0.4)),
			Vector3(mur[1] * 0.35, 0.8, 0.8), PIERRE_CLAIRE.darkened(0.12))
		_boite(murs, Transform3D(base, place + Vector3.UP * 0.25), Vector3(mur[1] + 0.5, 0.5, 1.2),
			PIERRE_CLAIRE.darkened(0.25))
		var forme := BoxShape3D.new()
		forme.size = taille
		_solide(forme, place + Vector3.UP * mur[2] * 0.5, base.get_euler().y)
	_maillage("Murs", murs)


# Un anneau de paille, et des plumes dorées qui montent : on le voit de partout.
# Au milieu, le pilier de l'autel (autel_air.gd).
func _habiller_le_nid() -> void:
	var pilier := CylinderShape3D.new()
	pilier.radius = 0.6
	pilier.height = 2.4
	_solide(pilier, Vector3.UP * 1.2)
	var st := _nouveau_dessin()
	# Un fond brun : une zone jaune, à parer, doit s'y voir du premier coup d'œil.
	_disque(st, rayon - 2.0, 0.03, PAILLE.darkened(0.47))
	for tour in 3:
		for k in 26:
			var angle := TAU * (k + 0.4 * tour) / 26.0
			_boite(st, Transform3D(Basis(Vector3.UP, -angle + 1.2 + 0.25 * tour),
				Vector3(cos(angle), 0.0, sin(angle)) * (rayon - 1.6 + 0.2 * tour) + Vector3.UP * 0.12 * tour),
				Vector3(2.4, 0.16, 0.22), PAILLE.darkened(0.1 * tour))
	for k in 14:
		var angle := TAU * k / 14.0 + 0.2
		_boite(st, Transform3D(Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, 0.7),
			Vector3(cos(angle), 0.0, sin(angle)) * (rayon - 1.3) + Vector3.UP * 0.7),
			Vector3(1.5, 0.06, 0.4), PLUME)
	_maillage("Paille", st)
	var plume := PrismMesh.new()
	plume.size = Vector3(0.18, 0.7, 0.04)
	var or_pur := StandardMaterial3D.new()
	or_pur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	or_pur.albedo_color = PLUME
	plume.material = or_pur
	var plumes := CPUParticles3D.new()
	plumes.name = "Plumes"
	plumes.mesh = plume
	plumes.amount = 36
	plumes.lifetime = 5.0
	plumes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	plumes.emission_ring_axis = Vector3.UP
	plumes.emission_ring_radius = rayon - 1.0
	plumes.emission_ring_inner_radius = 2.0
	plumes.emission_ring_height = 0.5
	plumes.direction = Vector3.UP
	plumes.spread = 20.0
	plumes.gravity = Vector3(0.0, 0.25, 0.0)
	plumes.initial_velocity_min = 0.8
	plumes.initial_velocity_max = 1.8
	plumes.angular_velocity_min = -120.0
	plumes.angular_velocity_max = 120.0
	add_child(plumes)


# Des éclairs sombres qui partent du point frappé.
func _dessiner_les_fissures(point: Vector3) -> void:
	var st := _nouveau_dessin()
	var alea := RandomNumberGenerator.new()
	alea.seed = 7
	for coup in fissures:
		var centre_coup := point * Vector3(1, 0, 1) if coup == fissures - 1 else Vector3(-point.x, 0.0, point.z) * 0.6
		for branche in 7:
			var ici := centre_coup + Vector3.UP * 0.07
			var angle := TAU * branche / 7.0 + coup
			for pas in 5:
				angle += alea.randf_range(-0.5, 0.5)
				var la := ici + Vector3(cos(angle), 0.0, sin(angle)) * alea.randf_range(1.0, 1.9)
				if Vector2(la.x, la.z).length() > rayon - 0.2:
					break
				var cote := (la - ici).cross(Vector3.UP).normalized() * (0.22 - pas * 0.03)
				_triangle(st, ici - cote, ici + cote, la, Vector3.UP, Color(0.06, 0.04, 0.08))
				ici = la
	_traits.mesh = st.commit()
	_traits.material_override = _matiere
