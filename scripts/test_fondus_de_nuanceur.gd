extends SceneTree
## =============================================================================
## test_fondus_de_nuanceur.gd — Un réglage de nuanceur s'anime seulement s'il est déjà posé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fondus_de_nuanceur.gd
## Sinon Godot écrit une erreur et l'effet ne se voit jamais, sans que rien d'autre échoue :
## la bulle de l'autel du vent disparaissait d'un coup au lieu de s'effacer.

const AutelAir := preload("res://scripts/boss_final/air/autel_air.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_lire_les_scripts("res://scripts")
	await _la_bulle()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Partout où un script anime « shader_parameter/x », il doit aussi nommer "x" ailleurs :
# c'est là qu'il le pose.
func _lire_les_scripts(dossier: String) -> void:
	var anime := RegEx.create_from_string("tween_property\\([^\\n]*\"shader_parameter/(\\w+)\"")
	for sous in DirAccess.get_directories_at(dossier):
		_lire_les_scripts(dossier.path_join(sous))
	for nom in DirAccess.get_files_at(dossier):
		if not nom.ends_with(".gd") or nom.begins_with("test_"):
			continue
		var texte := FileAccess.get_file_as_string(dossier.path_join(nom))
		for trouve in anime.search_all(texte):
			_verifier(("\"%s\"" % trouve.get_string(1)) in texte, "%s pose « %s » avant de l'animer" % [nom, trouve.get_string(1)])


func _la_bulle() -> void:
	var autel := AutelAir.new()
	var porteur := Node3D.new()
	root.add_child(porteur)
	autel._gonfler_la_bulle(porteur)
	var bulle: MeshInstance3D = porteur.get_child(0)
	var peau: ShaderMaterial = bulle.mesh.surface_get_material(0)
	await create_timer(1.0).timeout
	_verifier(bulle.scale.x > 0.9 and peau.get_shader_parameter("presence") == 1.0, "la bulle a grossi, bien visible")
	await create_timer(1.3).timeout
	var presence: float = peau.get_shader_parameter("presence")
	_verifier(presence > 0.0 and presence < 1.0, "puis elle s'efface peu à peu (%.2f)" % presence)
	await create_timer(0.6).timeout
	_verifier(porteur.get_child_count() == 0, "et disparaît")
	porteur.free()
	autel.free()
