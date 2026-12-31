extends RefCounted
## =============================================================================
## matieres_pierre.gd — La vraie roche du jeu sur les décors taillés par nos outils
## =============================================================================
##     Matieres.habiller(modele)    chaque morceau prend la matière de son nom

const TEXTURES := "res://assets/matieres/%s.webp"
## matière du modèle -> [texture, répétitions par mètre, teinte, rugosité]
const MATIERES := {
	"pierre": ["roche", 0.45, "a79f92", 0.95], "pave": ["roche", 0.6, "8e877c", 0.9],
	"mur": ["mur", 0.4, "7d766b", 1.0], "terre": ["terre", 0.35, "8a7f70", 1.0],
}


## Les textures du jeu sur les pierres d'un modèle taillé par outils/taille_de_pierre.py.
static func habiller(de: Node) -> void:
	var faites := {}  # une seule matière pour tous les morceaux du même nom
	for maille: MeshInstance3D in de.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var nom := maille.mesh.surface_get_material(i).resource_name
			if not faites.has(nom):
				faites[nom] = pierre(nom) if MATIERES.has(nom) else metal(nom)
			maille.set_surface_override_material(i, faites[nom])


## Les couleurs du modèle (mousse, eau, usure) multiplient la texture, posée sans coutures.
static func pierre(nom: String) -> StandardMaterial3D:
	var fiche: Array = MATIERES[nom]
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.vertex_color_is_srgb = true
	matiere.albedo_color = Color(fiche[2])
	matiere.albedo_texture = load(TEXTURES % fiche[0])
	matiere.normal_enabled = true
	matiere.normal_texture = load(TEXTURES % (fiche[0] + "_relief"))
	matiere.normal_scale = 1.1
	matiere.roughness = fiche[3]
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE * float(fiche[1])
	return matiere


## Le fer forgé (martelé, sans reflet de miroir) ou le charbon.
static func metal(nom: String) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_color = Color("3b3532") if nom == "fer" else Color("1c1715")
	matiere.metallic = 0.7 if nom == "fer" else 0.0
	matiere.roughness = 0.75
	if nom == "fer":
		matiere.normal_enabled = true
		matiere.normal_texture = load(TEXTURES % "roche_relief")
		matiere.normal_scale = 0.8
		matiere.uv1_triplanar = true
		matiere.uv1_scale = Vector3.ONE * 1.6
	return matiere
