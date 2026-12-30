extends SceneTree
## =============================================================================
## test_corps_d_avance.gd — Les squelettes assemblés d'avance sont ceux d'avant
## =============================================================================
##   godot --headless --path . -s res://scripts/test_corps_d_avance.gd
## Rouge si un modèle a changé : relancer outils/reunir_les_corps.gd.

const CorpsReuni := preload("res://scripts/corps_reuni.gd")
const Squelettes := preload("res://outils/corps_des_squelettes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


# Tout ce que la carte graphique reçoit : chaque tableau, et les versions simples de loin.
func _pareils(a: ArrayMesh, b: ArrayMesh) -> String:
	if a.get_surface_count() != b.get_surface_count():
		return "%d surfaces au lieu de %d" % [a.get_surface_count(), b.get_surface_count()]
	for s in a.get_surface_count():
		if a.surface_get_format(s) != b.surface_get_format(s) or a.surface_get_primitive_type(s) != b.surface_get_primitive_type(s):
			return "surface %d : autre format" % s
		if a.surface_get_material(s) != b.surface_get_material(s):
			return "surface %d : autre matière" % s
		var la := RenderingServer.mesh_get_surface(a.get_rid(), s)
		var lb := RenderingServer.mesh_get_surface(b.get_rid(), s)
		if la.get("lods", []) != lb.get("lods", []):
			return "surface %d : autres versions simples" % s
		if a.surface_get_arrays(s) != b.surface_get_arrays(s):
			return "surface %d : autres points" % s
	return "" if a.get_aabb().is_equal_approx(b.get_aabb()) else "autre taille"


func _lancer() -> void:
	var vus := {}
	for morceaux: Array in await Squelettes.groupes(self):
		var ou := CorpsReuni.chemin(morceaux)
		if vus.has(ou):
			continue
		vus[ou] = true
		var nom := ou.get_file()
		var refait := CorpsReuni.assembler(morceaux)
		if refait == null:
			_verifier(not ResourceLoader.exists(ou), "%s : ne se réunit pas, et n'a pas de fichier" % nom)
			continue
		var lu := CorpsReuni._lire(morceaux)
		_verifier(lu != null, "%s : le fichier d'avance existe et correspond" % nom)
		if lu == null:
			continue
		var ecart := _pareils(lu, refait)
		_verifier(ecart == "", "%s : le même corps que refait à l'instant %s" % [nom, ecart])
		_verifier(lu.get_meta(CorpsReuni.LIENS) == CorpsReuni.liens(morceaux), "%s : les mêmes os" % nom)
	_verifier(vus.size() >= 5, "%d corps différents dans le jeu" % vus.size())
	print("\n=== CORPS D'AVANCE : %s ===" % ("OK" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
