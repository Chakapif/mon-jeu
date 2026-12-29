extends StaticBody3D
## =============================================================================
## lit_de_maison.gd — Le lit de la maison : après une mort, on repart d'à côté
## =============================================================================
## Posé par maison.gd (système « lit_et_coffre »). retour_au_spawn.gd le cherche par son
## groupe. Le lit est contre un mur : on se lève du côté libre.

const Calques := preload("res://scripts/calques.gd")
const GROUPE := &"lit_de_maison"
const MODELE := "res://assets/maison/lit.glb"
## Une couverture de laine à plis, posée sur le matelas (outils/maison/literie.py).
const COUVERTURE := "res://assets/maison/couverture.glb"
const LAINES := "res://assets/objets/matieres/"
## Un grand lit, resserré : il tient contre un mur en laissant la place de se lever.
const ECHELLE := Vector3(0.78, 0.9, 0.97)
const TAILLE := Vector3(1.17, 0.62, 1.98)
## Du milieu de la case au milieu du lit, et à l'endroit où l'on se lève.
const PLACE := Vector3(-0.42, 0.0, 0.0)
const COTE_LIBRE := Vector3(0.6, 0.05, 0.0)


func _ready() -> void:
	add_to_group(GROUPE)
	for chemin: String in [MODELE, COUVERTURE]:
		var modele: Node3D = load(chemin).instantiate()
		modele.scale = ECHELLE
		modele.position = PLACE
		add_child(modele)
		if chemin == COUVERTURE:
			_tisser(modele.find_children("*", "MeshInstance3D", true, false)[0])
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = TAILLE
	forme.position = PLACE + Vector3.UP * TAILLE.y / 2.0
	add_child(forme)


# Le modèle ne porte que le nom de ses laines : ce sont celles des objets du jeu.
static func _tisser(couverture: MeshInstance3D) -> void:
	for i in couverture.mesh.get_surface_count():
		var laine := StandardMaterial3D.new()
		var image := LAINES + couverture.mesh.surface_get_material(i).resource_name
		laine.albedo_texture = load(image + "_c.jpg")
		laine.normal_enabled = true
		laine.normal_texture = load(image + "_n.jpg")
		laine.vertex_color_use_as_albedo = true  # l'ombre au creux des plis
		laine.roughness = 0.96
		laine.metallic_specular = 0.2
		couverture.set_surface_override_material(i, laine)


func lever() -> Vector3:
	return to_global(COTE_LIBRE)
