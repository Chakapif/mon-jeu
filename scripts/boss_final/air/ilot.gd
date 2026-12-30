extends "res://scripts/iles_volantes.gd"
## =============================================================================
## ilot.gd — Un îlot du Griffon : le Roc, les Ruines ou le Nid
## =============================================================================
## Un seul îlot, qui peut tourner avec les autres (AnimatableBody3D : le joueur posé
## dessus est emporté), se fissurer, tomber et revenir. On le voit par ilots.glb
## (monde_air.gd) ; on le touche par des formes simples, aux mêmes places.
## Son centre est à l'origine du nœud, son sol à y = 0.

## Un piqué vient de le marquer ([param nombre] fissures).
signal fissure(nombre: int)
## Il va tomber dans « tremble_s ».
signal condamne
signal tombe
signal revenu

const Monde := preload("res://scripts/boss_final/air/monde_air.gd")
const BARBES := preload("res://scripts/boss_final/air/plume_air.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const PLUME := Color(0.62, 0.46, 0.2)
const PROFONDEUR_CHUTE := 60.0

## « roc », « ruines » ou « nid ».
var usage := ""
var rayon := 10.0
var fissures := 0
## Faux tant qu'il est tombé.
var present := true
## La part de leur hauteur que gardent les murs des Ruines (« hauteur_murs » dans air.json).
var hauteur_murs := 1.0
## Les Ruines : un maillage par pan de mur, pour qu'un seul pâlisse quand il cache le
## Griffon (decor_transparent.gd).
var murs: Array[MeshInstance3D] = []

var _fiche: Dictionary
var _teinte := Color.WHITE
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
	_teinte = teinte


# Rien de l'archipel : ni groupe, ni carte des chemins, ni gardiens, ni arbres.
func _ready() -> void:
	_matiere.vertex_color_use_as_albedo = true
	_matiere.roughness = 0.9
	_montrer("Ile1", usage.capitalize())
	var flanc := MeshInstance3D.new()
	flanc.name = "Flanc"
	Monde.habiller(flanc, usage.capitalize() + "Flanc")
	flanc.material_override = Monde.matiere_de_flanc(_teinte)
	get_node("Ile1").add_child(flanc)
	_socle = AnimatableBody3D.new()
	_socle.name = "Socle"
	_socle.sync_to_physics = false  # c'est l'arène qui le fait tourner
	add_child(_socle)
	_solide(_dalle(), Vector3.ZERO)
	match usage:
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


# Une forme d'ilots.glb. [param noeud] : le nom qu'elle prend ici.
func _montrer(noeud: String, forme: String, angle := 0.0) -> void:
	var visuel := MeshInstance3D.new()
	visuel.name = noeud
	Monde.habiller(visuel, forme)
	visuel.material_override = Monde.matiere(forme, _teinte)
	visuel.rotation.y = angle
	add_child(visuel)


# De hauts pans de mur face au centre de l'arène (d'où souffle le vent). Entre
# eux, un passage pour chaque courant (à 15 et 45 degrés de part et d'autre) : on
# s'abrite, et on peut encore tirer. L'arrière est ouvert : pas de détour quand il
# faut partir vite.
func _habiller_les_ruines() -> void:
	var vers_le_centre := atan2(-position.z, -position.x)
	# Dans ilots.glb, le centre de l'arène est du côté des x positifs.
	_montrer("Dallage", "Dallage", -vers_le_centre)
	# [angle depuis le centre de l'arène, largeur, hauteur] : les mêmes que dans
	# outils/mondes/ilots.py, qui bâtit les pierres. Tous moins hauts de « hauteur_murs » :
	# ils cachaient le Griffon. Le plus bas garde 1,9 m, au-dessus du héros et du vent.
	var pans := [[0.0, 1.9, 6.4], [30.0, 1.9, 5.4], [-30.0, 1.9, 5.8], [75.0, 3.8, 4.8],
			[-75.0, 3.8, 5.2], [118.0, 3.0, 3.2], [-118.0, 3.0, 3.8]]
	_decouper_les_murs(pans, -vers_le_centre)
	for mur: Array in pans:
		var angle := vers_le_centre + deg_to_rad(mur[0])
		var place := Vector3(cos(angle), 0.0, sin(angle)) * (rayon - 3.2)
		var forme := BoxShape3D.new()
		var haut: float = mur[2] * hauteur_murs
		forme.size = Vector3(mur[1], haut, 0.8)
		_solide(forme, place + Vector3.UP * haut * 0.5, Basis(Vector3.UP, -angle + PI / 2.0).get_euler().y)


# Murs d'ilots.glb n'est qu'un maillage : on le partage, chaque triangle va au pan dont
# l'angle est le plus proche. Mêmes sommets, mêmes matières ; chaque pan n'en garde que
# ses triangles, et sa boîte. Écrasé vers le sol de « hauteur_murs ».
func _decouper_les_murs(pans: Array, tourne: float) -> void:
	var source := Monde.forme("Murs")
	var base := Basis(Vector3.UP, tourne)
	var angles: Array = pans.map(func(mur: Array) -> float: return atan2(-position.z, -position.x) + deg_to_rad(mur[0]))
	var morceaux: Array = []   # par pan : [surface -> PackedInt32Array]
	for i in pans.size():
		morceaux.append([])
	for surface in source.get_surface_count():
		var tableaux := source.surface_get_arrays(surface)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX] if tableaux[Mesh.ARRAY_INDEX] != null \
			else PackedInt32Array()
		if index.is_empty():
			index = PackedInt32Array(range(sommets.size()))
		var par_pan: Array = []
		for i in pans.size():
			par_pan.append(PackedInt32Array())
		for t in range(0, index.size() - 2, 3):
			var milieu := base * ((sommets[index[t]] + sommets[index[t + 1]] + sommets[index[t + 2]]) / 3.0)
			var cap := atan2(milieu.z, milieu.x)
			var proche := 0
			for i in angles.size():
				if absf(angle_difference(cap, angles[i])) < absf(angle_difference(cap, angles[proche])):
					proche = i
			par_pan[proche].append_array([index[t], index[t + 1], index[t + 2]])
		for i in pans.size():
			morceaux[i].append(par_pan[i])
	var matiere := Monde.matiere("Murs", _teinte)
	var ensemble := Node3D.new()
	ensemble.name = "Murs"  # onde_dessin.gd le fait trembler sous le vent
	add_child(ensemble)
	for i in pans.size():
		var maillage := ArrayMesh.new()
		for surface in source.get_surface_count():
			var choisis: PackedInt32Array = morceaux[i][surface]
			if not choisis.is_empty():
				maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
					_garder(source.surface_get_arrays(surface), choisis))
		var visuel := MeshInstance3D.new()
		visuel.name = "Mur%d" % (i + 1)
		Monde.habiller(visuel, "Murs")  # son ombre, son groupe
		visuel.mesh = maillage
		visuel.material_override = matiere
		visuel.rotation.y = tourne
		visuel.scale.y = hauteur_murs
		ensemble.add_child(visuel)
		murs.append(visuel)


# Les seuls sommets de ces triangles, renumérotés : la boîte du pan est la sienne.
static func _garder(tableaux: Array, choisis: PackedInt32Array) -> Array:
	var nouveaux := []
	nouveaux.resize(Mesh.ARRAY_MAX)
	var renumero := {}
	var garde := PackedInt32Array()
	var index := PackedInt32Array()
	for k in choisis:
		if not renumero.has(k):
			renumero[k] = garde.size()
			garde.append(k)
		index.append(renumero[k])
	for sorte: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		var tout = tableaux[sorte]
		if tout == null or tout.is_empty():
			continue
		var pris = tout.duplicate()
		pris.resize(garde.size())
		for j in garde.size():
			pris[j] = tout[garde[j]]
		nouveaux[sorte] = pris
	var tangentes = tableaux[Mesh.ARRAY_TANGENT]
	if tangentes != null and not tangentes.is_empty():
		var prises := PackedFloat32Array()
		prises.resize(garde.size() * 4)
		for j in garde.size():
			for c in 4:
				prises[j * 4 + c] = tangentes[garde[j] * 4 + c]
		nouveaux[Mesh.ARRAY_TANGENT] = prises
	nouveaux[Mesh.ARRAY_INDEX] = index
	return nouveaux


# Une aire de branches, et des plumes dorées qui montent : on le voit de partout.
# Au milieu, le pilier de l'autel (autel_air.gd). La litière reste sombre : une zone
# jaune, à parer, doit s'y voir du premier coup d'œil.
func _habiller_le_nid() -> void:
	var pilier := CylinderShape3D.new()
	pilier.radius = 0.6
	pilier.height = 2.4
	_solide(pilier, Vector3.UP * 1.2)
	_montrer("Paille", "Paille")
	_montrer("PlumesPosees", "PlumesPosees")
	var plumes := CPUParticles3D.new()
	plumes.name = "Plumes"
	plumes.mesh = _une_plume()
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
	plumes.angle_max = 360.0
	plumes.particle_flag_rotate_y = true
	plumes.angular_velocity_min = -120.0
	plumes.angular_velocity_max = 120.0
	plumes.scale_amount_min = 0.5
	plumes.scale_amount_max = 1.2
	add_child(plumes)


# Une plume courbée, creusée de part et d'autre de sa hampe. Ses barbes sont dans plume_air.gdshader.
func _une_plume() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RANGS := 7
	for i in RANGS + 1:
		var t := float(i) / RANGS
		for c in 3:
			st.set_uv(Vector2(c - 1.0, t))
			st.add_vertex(Vector3((c - 1.0) * 0.11, (t - 0.5) * 0.8, 0.12 * sin(t * 2.4) + (0.02 if c == 1 else 0.0)))
			if i > 0 and c > 0:
				var k := i * 3 + c
				for rang: int in [k - 4, k - 3, k - 1, k - 3, k, k - 1]:
					st.add_index(rang)
	st.generate_normals()
	var matiere := ShaderMaterial.new()
	matiere.shader = BARBES
	matiere.set_shader_parameter("bruit", BRUIT)
	matiere.set_shader_parameter("doree", PLUME)
	st.set_material(matiere)
	return st.commit()


# Des éclairs sombres qui partent du point frappé.
func _dessiner_les_fissures(point: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
