extends "res://outils/photos_objets.gd"
## =============================================================================
## photos_metiers.gd — Les images des matières des métiers, rendues sur des modèles du jeu
## =============================================================================
##   godot --path . -s res://outils/plus_de_cartoon/photos_metiers.gd
## Comme photos_objets.gd, mais ces objets n'ont pas de modèle à eux : le crâne scanné du
## château du Nord, les os du squelette (tas_d_os.glb), et ces mêmes os noircis au feu.
## Puis `godot --headless --import`.

## objet : [modèle, teinte qui multiplie ses couleurs]
const SUJETS := {
	"crane_intact": ["res://assets/chateau_nord/objets/crane.glb", Color(1, 1, 1)],
	"moelle_noire": ["res://assets/metiers/tas_d_os.glb", Color(1, 1, 1)],
	"os_calcine": ["res://assets/metiers/tas_d_os.glb", Color(0.2, 0.17, 0.15)],
}


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_installer()
	for id: String in SUJETS:
		_garder(await _photographier(id, SUJETS[id][0]), id)
		print("photo faite : ", id)
	quit()


# Avant la pose : la teinte, pour l'os passé au feu.
func _tourner(id: String, modele: Node3D) -> void:
	var teinte: Color = SUJETS[id][1]
	if teinte != Color(1, 1, 1):
		for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			for s in maille.mesh.get_surface_count():
				var matiere := maille.get_active_material(s) as BaseMaterial3D
				if matiere != null:
					matiere = matiere.duplicate()
					matiere.albedo_color *= teinte
					matiere.roughness = 1.0
					maille.set_surface_override_material(s, matiere)
	super(id, modele)
