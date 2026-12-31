extends SceneTree
## =============================================================================
## test_types_et_effaces.gd — Un objet peut-être effacé n'entre jamais dans un type
## =============================================================================
##   godot --headless --path . -s res://scripts/test_types_et_effaces.gd
## Un ennemi mort dont le corps est parti reste dans les tableaux qui le suivaient. Passé à un
## paramètre typé (« func(e: Node) »), il fait échouer l'appel avant même is_instance_valid(e) :
## l'erreur revient à chaque image et ce qui suit n'a plus lieu (quête 9, « Sors du tumulus »).
## Ce test lit tous les scripts et refuse le motif :
##   une fonction courte au paramètre typé d'un objet qui vérifie is_instance_valid() de ce
##   paramètre (s'il le vérifie, c'est qu'il peut être effacé : alors « Variant »).
## Il montre aussi le bon geste : un « Variant » voit l'objet effacé, sans erreur.
## Code 1 si échec.

const DOSSIERS := ["res://scripts", "res://outils"]
## Ce qui n'est pas un objet : un paramètre de ce type ne reçoit jamais un objet effacé.
const SANS_OBJET := ["Variant", "Dictionary", "String", "StringName", "int", "float", "bool", "Array",
	"Vector2", "Vector3", "Vector2i", "Vector3i", "Vector4", "Color", "Transform2D", "Transform3D", "Basis",
	"Callable", "Signal", "NodePath", "Rect2", "Rect2i", "Quaternion", "AABB", "Plane", "Projection", "RID"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Un objet peut-être effacé n'entre jamais dans un type ===")
	_ce_que_fait_godot()
	var fautes: Array[String] = []
	var lus := 0
	for dossier: String in DOSSIERS:
		for chemin: String in _scripts(dossier):
			lus += 1
			fautes.append_array(_fautes_de(chemin))
	_verifier(lus > 100, "%d scripts lus" % lus)
	for faute: String in fautes:
		print("        ", faute)
	_verifier(fautes.is_empty(), "aucune fonction courte au paramètre typé ne vérifie is_instance_valid() de ce paramètre (%d)" % fautes.size())
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Ce que le test refuse, montré : le paramètre « Variant » voit l'objet parti, le typé échoue.
func _ce_que_fait_godot() -> void:
	var noeud := Node.new()
	var suivis: Array = [noeud]
	noeud.free()
	_verifier(suivis.all(func(e: Variant) -> bool: return not is_instance_valid(e)), "un « Variant » voit l'objet effacé")
	var vu := false
	for e: Variant in suivis:
		vu = not is_instance_valid(e)
	_verifier(vu, "une boucle « Variant » aussi")


func _scripts(dossier: String) -> Array[String]:
	var trouves: Array[String] = []
	var dir := DirAccess.open(dossier)
	if dir == null:
		return trouves
	for sous: String in dir.get_directories():
		if not sous.begins_with("."):
			trouves.append_array(_scripts(dossier.path_join(sous)))
	for fichier: String in dir.get_files():
		if fichier.ends_with(".gd"):
			trouves.append(dossier.path_join(fichier))
	return trouves


## Les lignes fautives de ce script : « chemin:ligne : func(nom: Type) … is_instance_valid(nom) ».
func _fautes_de(chemin: String) -> Array[String]:
	var fautes: Array[String] = []
	var courte := RegEx.create_from_string("func\\s*\\(\\s*(\\w+)\\s*:\\s*([\\w.]+)")
	var lignes := FileAccess.get_file_as_string(chemin).split("\n")
	for i in lignes.size():
		var ligne := lignes[i]
		if ligne.strip_edges().begins_with("#"):
			continue
		for trouve: RegExMatch in courte.search_all(ligne):
			var nom := trouve.get_string(1)
			var type := trouve.get_string(2)
			if type in SANS_OBJET or type.begins_with("Packed") or type.begins_with("Array["):
				continue
			var verifie := RegEx.create_from_string("is_instance_valid\\(\\s*%s\\s*\\)" % nom)
			if verifie.search(ligne, trouve.get_end()) != null:
				fautes.append("%s:%d : func(%s: %s), puis is_instance_valid(%s) : « Variant »" % [chemin, i + 1, nom, type, nom])
	return fautes
