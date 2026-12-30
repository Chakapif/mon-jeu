extends SceneTree
## =============================================================================
## cuire_chemins.gd — La carte des chemins d'un monde, calculée d'avance
## =============================================================================
##   godot --headless --path . -s res://outils/mondes/cuire_chemins.gd -- nord
## Pour un pays collé à la carte d'essai (scripts/monde/pays_voisin.gd) : la calculer en jouant
## laisserait ses ennemis sans chemin pendant plusieurs secondes. À relancer dès que relief.json,
## lieux.json ou decor.json de ce monde changent. Écrit assets/mondes/<nom>/chemins_ennemis.res.

const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const DecorMonde := preload("res://scripts/monde/decor_monde.gd")
const PoserLieux := preload("res://scripts/monde/poser_lieux.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const COTE_MAX := 24.0  # m, comme navigation_ennemis.gd sur la carte d'essai


func _initialize() -> void:
	_cuire.call_deferred()


func _cuire() -> void:
	Catalogue.choisir_reglages("essai")
	for nom in OS.get_cmdline_user_args():
		var racine := Node3D.new()
		root.add_child(racine)
		TerrainMonde.construire(racine, nom)
		DecorMonde.semer(racine, nom)
		PoserLieux.poser(racine, nom)
		await physics_frame
		var maillage := Navigation.maillage_ordinaire()
		maillage.edge_max_length = COTE_MAX
		var geometrie := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(maillage, geometrie, racine)
		NavigationServer3D.bake_from_source_geometry_data(maillage, geometrie)
		var chemin := "res://assets/mondes/%s/chemins_ennemis.res" % nom
		var erreur := ResourceSaver.save(maillage, chemin, ResourceSaver.FLAG_COMPRESS)
		print("%s : %d polygones, %d sommets, %d Ko, erreur %d" % [chemin, maillage.get_polygon_count(),
			maillage.get_vertices().size(), FileAccess.get_file_as_bytes(chemin).size() / 1024.0, erreur])
		racine.free()
	quit()
