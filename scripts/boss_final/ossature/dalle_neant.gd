extends StaticBody3D
## =============================================================================
## dalle_neant.gd — La dalle noire du Néant, qui se peuple d'éléments
## =============================================================================
## Un disque de 50 m dans le noir, coupé en cinq secteurs. poser(element) allume le
## sien (couleur, lumière, éclats qui flottent au bord), retirer(element) l'éteint.
## Le ciel noir et la nuit qui cache la carte en font partie. Le dessus de la dalle
## est à l'origine du nœud.

const Calques := preload("res://scripts/calques.gd")
const VIOLET := Color(0.45, 0.15, 0.9)

var _secteurs := {}  # élément -> nœud
var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")


func _ready() -> void:
	collision_layer = Calques.DECOR
	collision_mask = 0
	var rayon := float(_reglages["dalle"]["diametre"]) / 2.0
	var epaisseur := float(_reglages["dalle"]["epaisseur"])
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = rayon
	forme.shape.height = epaisseur
	forme.position.y = -epaisseur / 2.0
	add_child(forme)
	var disque := CylinderMesh.new()
	disque.top_radius = rayon
	disque.bottom_radius = rayon * 0.8
	disque.height = epaisseur
	disque.radial_segments = 48
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.09, 0.08, 0.12)
	pierre.roughness = 0.6
	disque.material = pierre
	_maille(self, disque, Vector3(0.0, -epaisseur / 2.0, 0.0))
	# Le bord se voit toujours : c'est là qu'on tombe.
	var lisere := TorusMesh.new()
	lisere.inner_radius = rayon - 0.25
	lisere.outer_radius = rayon
	lisere.rings = 48
	lisere.material = _lueur(VIOLET, 1.0)
	_maille(self, lisere, Vector3.ZERO)
	_poser_la_nuit()


## Le ciel du Néant, à donner à la caméra d'un joueur (Camera3D.environment).
func ciel() -> Environment:
	var noir := Environment.new()
	noir.background_mode = Environment.BG_COLOR
	noir.background_color = Color(0.01, 0.0, 0.02)
	noir.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	noir.ambient_light_color = Color(0.62, 0.55, 0.8)
	noir.ambient_light_energy = 0.8
	return noir


func poser(element: String) -> void:
	if _secteurs.has(element):
		return
	var rang := ReglagesBossFinal.ELEMENTS.find(element)
	var couleur := Color(_reglages["couleurs"][element])
	var secteur := Node3D.new()
	secteur.name = "Secteur_" + element
	add_child(secteur)
	_secteurs[element] = secteur
	_maille(secteur, _part(rang, couleur), Vector3(0.0, 0.03, 0.0))
	var milieu := _direction(rang + 0.5) * float(_reglages["dalle"]["secteur_rayon"])
	var lampe := OmniLight3D.new()
	lampe.light_color = couleur
	lampe.light_energy = 3.0
	lampe.omni_range = 22.0
	secteur.add_child(lampe)
	lampe.position = milieu + Vector3.UP * 4.0
	var eclat := BoxMesh.new()
	eclat.size = Vector3.ONE * 0.5
	eclat.material = _lueur(couleur, 0.9)
	var eclats := CPUParticles3D.new()
	eclats.mesh = eclat
	eclats.amount = 24
	eclats.lifetime = 4.0
	eclats.preprocess = 4.0
	eclats.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	eclats.emission_sphere_radius = 5.0
	eclats.direction = Vector3.UP
	eclats.gravity = Vector3.ZERO
	eclats.initial_velocity_min = 0.6
	eclats.initial_velocity_max = 1.8
	eclats.scale_amount_min = 0.3
	secteur.add_child(eclats)
	eclats.position = milieu
	secteur.scale = Vector3(0.05, 1.0, 0.05)
	secteur.create_tween().tween_property(secteur, "scale", Vector3.ONE, 1.5).set_trans(Tween.TRANS_CUBIC)


func retirer(element: String) -> void:
	if not _secteurs.has(element):
		return
	var secteur: Node3D = _secteurs[element]
	_secteurs.erase(element)
	secteur.name = "SecteurPerdu"
	var fondu := secteur.create_tween()
	fondu.tween_property(secteur, "scale", Vector3(0.05, 1.0, 0.05), 0.8).set_trans(Tween.TRANS_CUBIC)
	fondu.tween_callback(secteur.queue_free)


func poses() -> Array:
	return _secteurs.keys()


## Le milieu du secteur d'un élément, sur la dalle, dans le monde.
func lieu(element: String, part_du_rayon := 0.75) -> Vector3:
	var rayon := float(_reglages["dalle"]["diametre"]) / 2.0
	return to_global(_direction(ReglagesBossFinal.ELEMENTS.find(element) + 0.5) * rayon * part_du_rayon)


## Où l'on arrive : entre deux secteurs, tourné vers le milieu.
func arrivee() -> Transform3D:
	var point := to_global(_direction(0.0) * float(_reglages["dalle"]["diametre"]) * 0.36)
	return Transform3D(Basis.looking_at(global_position - point), point + Vector3.UP * 0.1)


## Où remettre un joueur tombé : au bord, du côté où il est passé.
func rattrapage(depuis: Vector3) -> Transform3D:
	var vers := (depuis - global_position) * Vector3(1, 0, 1)
	vers = vers.normalized() if vers.length() > 0.1 else Vector3.BACK
	var point := global_position + vers * (float(_reglages["dalle"]["diametre"]) / 2.0
		- float(_reglages["dalle"]["retour_du_bord"]))
	return Transform3D(Basis.looking_at(-vers), point + Vector3.UP * 0.1)


## Vrai pour qui est passé sous la dalle.
func tombe(point: Vector3) -> bool:
	return point.y < global_position.y - float(_reglages["dalle"]["chute"])


func _direction(rang: float) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, rang * TAU / ReglagesBossFinal.ELEMENTS.size())


# Le secteur peint au sol : un cinquième d'anneau.
func _part(rang: int, couleur: Color) -> ArrayMesh:
	var rayon := float(_reglages["dalle"]["diametre"]) / 2.0
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tranches := 12
	for i in tranches:
		var a := _direction(rang + 0.03 + 0.94 * i / tranches)
		var b := _direction(rang + 0.03 + 0.94 * (i + 1) / tranches)
		for sommet: Vector3 in [a * rayon * 0.55, b * rayon * 0.97, a * rayon * 0.97,
				a * rayon * 0.55, b * rayon * 0.55, b * rayon * 0.97]:
			outil.add_vertex(sommet)
	var matiere := _lueur(couleur, 0.35)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	outil.set_material(matiere)
	return outil.commit()


# Une grande sphère noire vue du dedans : la carte, 900 m plus bas, disparaît.
func _poser_la_nuit() -> void:
	var boule := SphereMesh.new()
	boule.radius = float(_reglages["lieu"]["nuit_rayon"])
	boule.height = boule.radius * 2.0
	boule.flip_faces = true
	var noir := StandardMaterial3D.new()
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	noir.albedo_color = Color(0.01, 0.0, 0.02)
	boule.material = noir
	_maille(self, boule, Vector3.ZERO)
	var poussiere := BoxMesh.new()
	poussiere.size = Vector3.ONE * 0.25
	poussiere.material = _lueur(VIOLET, 0.8)
	var particules := CPUParticles3D.new()
	particules.mesh = poussiere
	particules.amount = 80
	particules.lifetime = 12.0
	particules.preprocess = 12.0
	particules.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particules.emission_sphere_radius = 70.0
	particules.gravity = Vector3.ZERO
	particules.initial_velocity_max = 1.0
	add_child(particules)


static func _lueur(couleur: Color, alpha: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(couleur, alpha)
	if alpha < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return matiere


static func _maille(parent: Node, forme: Mesh, place: Vector3) -> MeshInstance3D:
	var maille := MeshInstance3D.new()
	maille.mesh = forme
	maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(maille)
	maille.position = place
	return maille
