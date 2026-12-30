extends StaticBody3D
## =============================================================================
## lieu_macon.gd — Bâtir un lieu avec des blocs de pierre et des modèles du dépôt
## =============================================================================
## Chaque partie des mines en a un (lieu_tombeau.gd, lieu_salle.gd, lieu_galeries.gd). Il
## retient les blocs, puis finir() en fait un seul dessin par matière : cent blocs ne coûtent
## pas plus cher qu'un. Ce qui bloque est à part, une forme par bloc.
##
## Un bloc qui passe au-dessus d'une route ne bloque jamais (« solide » à faux) : les vagues
## cherchent le sol par le haut.

const Calques := preload("res://scripts/calques.gd")

var _dessins := {}  # matière -> SurfaceTool
var _cube := BoxMesh.new()


## Une pierre taillée : [param image] et son relief, un carreau tous les [param taille_m] mètres.
static func pierre(image: Texture2D, relief: Texture2D, taille_m: float, teinte: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = image
	matiere.albedo_color = teinte
	matiere.normal_enabled = relief != null
	matiere.normal_texture = relief
	matiere.roughness = 0.95
	matiere.metallic_specular = 0.25
	matiere.uv1_triplanar = true
	matiere.uv1_world_triplanar = true
	matiere.uv1_scale = Vector3.ONE / taille_m
	return matiere


func _init(nom: String) -> void:
	name = nom
	collision_layer = Calques.DECOR
	collision_mask = 0


## [param centre] : son milieu. [param cap] : tourné autour de la verticale, en radians.
func bloc(matiere: Material, centre: Vector3, taille: Vector3, solide := true, cap := 0.0) -> void:
	var ici := Transform3D(Basis(Vector3.UP, cap), centre)
	_dessiner(matiere, _cube, ici * Transform3D(Basis.from_scale(taille), Vector3.ZERO))
	if solide:
		bloquer(ici, taille)


## Le même, dont [param pied] est le milieu de la face du dessous.
func pave(matiere: Material, pied: Vector3, taille: Vector3, solide := true, cap := 0.0) -> void:
	bloc(matiere, pied + Vector3.UP * taille.y / 2.0, taille, solide, cap)


## Un mur de [param a] à [param b] (x, z), le bas à [param bas] mètres du sol.
func mur(matiere: Material, a: Vector2, b: Vector2, epais: float, haut: float, bas := 0.0, solide := true) -> void:
	var milieu := (a + b) / 2.0
	bloc(matiere, Vector3(milieu.x, bas + haut / 2.0, milieu.y), Vector3(a.distance_to(b), haut, epais), solide, -(b - a).angle())


## Un tronc à [param pans] pans, plus étroit en haut si [param rayon_haut] l'est. Ne bloque pas.
func fut(matiere: Material, pied: Vector3, rayon: float, haut: float, pans := 8, rayon_haut := -1.0) -> void:
	var modele := CylinderMesh.new()
	modele.radial_segments = pans
	modele.rings = 1
	modele.bottom_radius = rayon
	modele.top_radius = rayon if rayon_haut < 0.0 else rayon_haut
	modele.height = haut
	_dessiner(matiere, modele, Transform3D(Basis(Vector3.UP, PI / pans), pied + Vector3.UP * haut / 2.0))


func bloquer(ou: Transform3D, taille: Vector3) -> void:
	var forme := BoxShape3D.new()
	forme.size = taille
	_former(forme, ou)


## Un escalier plein qui monte de [param haut] mètres en [param long] mètres vers [param sens].
## On y marche sur une pente lisse, à mi-hauteur des marches.
func escalier(matiere: Material, bas: Vector3, sens: Vector3, long: float, haut: float, large: float, marches: int) -> void:
	var base := Basis(Vector3.UP.cross(sens), Vector3.UP, sens)
	var giron := long / marches
	for i in marches:
		var sommet := haut * (i + 1) / marches
		_dessiner(matiere, _cube, Transform3D(base, bas + sens * giron * (i + 0.5) + Vector3.UP * sommet / 2.0)
			* Transform3D(Basis.from_scale(Vector3(large, sommet, giron)), Vector3.ZERO))
	var pente := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for cote: float in [-large / 2.0, large / 2.0]:
		points.append_array([Vector3(cote, 0.0, 0.0), Vector3(cote, 0.0, long), Vector3(cote, haut, long)])
	pente.points = points
	_former(pente, Transform3D(base, bas))


## Un modèle du dépôt, sans rien qui bloque.
func modele(scene: PackedScene, ou: Vector3, cap := 0.0, grand := 1.0) -> Node3D:
	var noeud: Node3D = scene.instantiate()
	noeud.position = ou
	noeud.rotation.y = cap
	noeud.scale = Vector3.ONE * grand
	add_child(noeud)
	return noeud


## À appeler une fois, quand tout est posé.
func finir() -> void:
	for matiere: Material in _dessins:
		var dessin := MeshInstance3D.new()
		dessin.mesh = _dessins[matiere].commit()
		dessin.material_override = matiere
		dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dessin)
	_dessins.clear()


func _dessiner(matiere: Material, modele_: Mesh, ou: Transform3D) -> void:
	if not _dessins.has(matiere):
		_dessins[matiere] = SurfaceTool.new()
	_dessins[matiere].append_from(modele_, 0, ou)


func _former(forme: Shape3D, ou: Transform3D) -> void:
	var noeud := CollisionShape3D.new()
	noeud.shape = forme
	noeud.transform = ou
	add_child(noeud)
