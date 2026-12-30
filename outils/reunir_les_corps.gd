extends SceneTree
## =============================================================================
## reunir_les_corps.gd — Écrit d'avance les corps réunis des squelettes
## =============================================================================
##   godot --headless --path . -s res://outils/reunir_les_corps.gd
## Pour scripts/corps_reuni.gd : un fichier par corps dans assets/corps_reunis/, sans ses matières,
## que le modèle garde. À relancer quand un modèle de squelette change ; test_corps_d_avance.gd
## est rouge tant que ce n'est pas fait.

const CorpsReuni := preload("res://scripts/corps_reuni.gd")
const Squelettes := preload("res://outils/corps_des_squelettes.gd")


func _initialize() -> void:
	_ecrire.call_deferred()


func _ecrire() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CorpsReuni.DOSSIER))
	var attendus := {}
	for morceaux: Array in await Squelettes.groupes(self):
		var ou := CorpsReuni.chemin(morceaux)
		if attendus.has(ou):
			continue
		var corps := CorpsReuni.assembler(morceaux)
		if corps == null:
			continue
		attendus[ou] = true
		for i in corps.get_surface_count():
			corps.surface_set_material(i, null)
		corps.set_meta(CorpsReuni.TAILLES, CorpsReuni.tailles(morceaux))
		corps.set_meta(CorpsReuni.LIENS, CorpsReuni.liens(morceaux))
		var erreur := ResourceSaver.save(corps, ou, ResourceSaver.FLAG_COMPRESS)
		print("%s : %d surfaces, %d Ko%s" % [ou.get_file(), corps.get_surface_count(),
			FileAccess.get_file_as_bytes(ou).size() / 1024, "" if erreur == OK else ", ERREUR %d" % erreur])
	for fichier in DirAccess.get_files_at(CorpsReuni.DOSSIER):
		if fichier.ends_with(".res") and not attendus.has(CorpsReuni.DOSSIER + fichier):
			print("%s ne sert plus, à effacer" % fichier)
	print("%d corps écrits" % attendus.size())
	quit()
