extends SceneTree
## =============================================================================
## relever_empreintes.gd — Le nom que Godot donne, dans sa réserve, à chaque matière de la liste
## =============================================================================
##   godot --path . --resolution 64x64 --audio-driver Dummy --rendering-method gl_compatibility \
##       -s res://outils/fluidite/relever_empreintes.gd -- <sortie.json>
## Avec un écran, même virtuel, et un dossier de données vide (XDG_DATA_HOME neuf). Le nom est l'empreinte du texte de la
## matière : il ne dépend pas de la carte graphique. À relancer après relever_matieres.gd, et à chaque nouveau Godot.
## Relève aussi les matières d'épreuve de la mesure à bouton (scripts/matieres/epreuve.gd), une par une.

const Fiche := preload("res://scripts/matieres/fiche_matiere.gd")
const Preparation := preload("res://scripts/matieres/preparation.gd")
const Epreuve := preload("res://scripts/matieres/epreuve.gd")
const DOSSIER := "user://shader_cache/SceneShaderGLES3"

var _vue := SubViewport.new()
var _vivantes := []  # les matières de Godot se partagent un programme tant que l'une d'elles vit


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie := OS.get_cmdline_user_args()[0]
	_vue.size = Vector2i(16, 16)
	_vue.own_world_3d = true
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vue)
	var camera := Camera3D.new()
	_vue.add_child(camera)
	camera.current = true
	await process_frame
	var liste := Preparation.lire()
	for fiche: Dictionary in liste["fiches"]:
		await _dessiner(Fiche.carre(fiche, false))
	var noms := _la().keys()
	noms.sort()
	print("EMPREINTES %d matières dans la liste, %d noms dans la réserve" % [liste["fiches"].size(), noms.size()])
	var epreuves := []
	for n in Epreuve.COMBIEN:
		var avant := _la()
		await _dessiner(Epreuve.carre(n))
		var neuf := _la().keys().filter(func(nom: String) -> bool: return not avant.has(nom))
		if neuf.size() != 1:
			print("EMPREINTES épreuve %d : %d noms au lieu d'un" % [n, neuf.size()])
			quit(1)
			return
		epreuves.append(neuf[0])
	var f := FileAccess.open(sortie, FileAccess.WRITE)
	f.store_string(JSON.stringify({"_": "Écrit par outils/fluidite/relever_empreintes.gd : ne pas modifier à la main. Le nom de chaque matière de matieres_a_preparer.json dans la réserve de Godot, pour cette version de Godot (scripts/matieres/reserve_allegee.gd).",
		"godot": Engine.get_version_info()["string"], "empreintes": noms, "epreuves": epreuves}, "\t"))
	print("EMPREINTES ÉCRIT : %d et %d d'épreuve, pour %s" % [noms.size(), epreuves.size(), Engine.get_version_info()["string"]])
	quit()


func _dessiner(carre: GeometryInstance3D) -> void:
	if carre == null:
		return
	_vue.add_child(carre)
	carre.position.z = -1.0
	await process_frame
	await process_frame
	_vivantes.append(carre.material_override)
	carre.free()


func _la() -> Dictionary:
	var noms := {}
	for base in DirAccess.get_directories_at(DOSSIER):
		for nom in DirAccess.get_files_at(DOSSIER.path_join(base)):
			noms[nom.get_basename()] = true
	return noms
