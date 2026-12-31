extends SceneTree
## =============================================================================
## compter_matieres.gd — Les matières de la carte d'essai, rangées par shader à préparer
## =============================================================================
##   godot --headless --path . -s res://outils/compter_matieres.gd [-- essai]
## Sans carte graphique, rien ne se compile ici : on compte ce que le rendu Compatibility devra
## préparer à la première partie. Une matière standard (BaseMaterial3D) prend le shader de ses
## réglages qui changent le code (options, modes, textures présentes ou non) ; ses couleurs et ses
## nombres n'y changent rien. Deux matières aux mêmes réglages partagent un shader. Une matière
## maison (ShaderMaterial) a celui de son fichier. Le dessin en foule (MultiMesh) et les particules
## en demandent une version de plus. Écrit « MATIERES … » : le total, les shaders les plus
## employés, ceux qui ne diffèrent que d'un réglage (à réunir), et les shaders maison.

const Cartes := preload("res://scripts/cartes.gd")
const DUREE_MS := 15000
## Ce qui ne change pas le code du shader : des nombres, pas des choix.
const SANS_EFFET := ["render_priority", "resource_local_to_scene"]

var _cles := {}       # clé -> {nombre, ou: {fichier: n}, foule: bool, ombre: bool, sorte}
var _vues := {}       # matière déjà comptée -> clé


func _initialize() -> void:
	_compter.call_deferred()


func _compter() -> void:
	var carte := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "essai"
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < DUREE_MS:
		await process_frame
	for noeud: Node in current_scene.find_children("*", "GeometryInstance3D", true, false):
		_noeud(noeud as GeometryInstance3D)
	_ecrire(carte)
	quit()


func _noeud(g: GeometryInstance3D) -> void:
	var foule := g is MultiMeshInstance3D or g is GPUParticles3D or g is CPUParticles3D
	var ombre := g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ou := _fichier(g)
	var matieres: Array[Material] = []
	matieres.append(g.material_override)
	matieres.append(g.material_overlay)
	var maillage: Mesh = null
	if g is MeshInstance3D:
		maillage = (g as MeshInstance3D).mesh
		for i in (g as MeshInstance3D).get_surface_override_material_count():
			matieres.append((g as MeshInstance3D).get_surface_override_material(i))
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		maillage = (g as MultiMeshInstance3D).multimesh.mesh
	elif g is GPUParticles3D:
		for i in (g as GPUParticles3D).draw_passes:
			var passe := (g as GPUParticles3D).get_draw_pass_mesh(i)
			if passe != null:
				for s in passe.get_surface_count():
					matieres.append(passe.surface_get_material(s))
	elif g is CPUParticles3D:
		maillage = (g as CPUParticles3D).mesh
	if maillage != null and g.material_override == null:
		for s in maillage.get_surface_count():
			matieres.append(maillage.surface_get_material(s))
	for m in matieres:
		while m != null:
			_matiere(m, ou, foule, ombre)
			m = m.next_pass


func _matiere(m: Material, ou: String, foule: bool, ombre: bool) -> void:
	var cle: String = _vues.get(m, "")
	if cle == "":
		cle = cle_de(m)
		_vues[m] = cle
	var fiche: Dictionary = _cles.get_or_add(cle, {"nombre": 0, "ou": {}, "foule": false, "ombre": false,
		"sorte": m.get_class(), "matieres": {}})
	fiche["nombre"] += 1
	fiche["ou"][ou] = int(fiche["ou"].get(ou, 0)) + 1
	fiche["foule"] = fiche["foule"] or foule
	fiche["ombre"] = fiche["ombre"] or ombre
	fiche["matieres"][m] = true


## Ce qui fait le code du shader de [param m].
static func cle_de(m: Material) -> String:
	if m is ShaderMaterial:
		var s := (m as ShaderMaterial).shader
		return "maison " + (s.resource_path if s != null and s.resource_path != "" else
			("sans shader" if s == null else "code " + s.code.md5_text().left(8)))
	if not m is BaseMaterial3D:
		return m.get_class()
	var morceaux := PackedStringArray()
	for p: Dictionary in m.get_property_list():
		if not (p["usage"] & PROPERTY_USAGE_STORAGE) or String(p["name"]) in SANS_EFFET \
				or String(p["name"]).begins_with("metadata/"):
			continue
		var valeur = m.get(p["name"])
		if p["type"] == TYPE_BOOL or p["type"] == TYPE_INT:
			morceaux.append("%s=%s" % [p["name"], valeur])
		elif p["type"] == TYPE_OBJECT and String(p["hint_string"]).contains("Texture"):
			morceaux.append("%s=%s" % [p["name"], "oui" if valeur != null else "non"])
	return "standard " + m.get_class() + "|" + "|".join(morceaux)


# Le fichier d'où vient ce morceau : la scène ou le modèle qui le porte.
static func _fichier(n: Node) -> String:
	while n != null:
		if n.scene_file_path != "":
			return n.scene_file_path
		n = n.get_parent()
	return "?"


func _ecrire(carte: String) -> void:
	var cles: Array = _cles.keys()
	cles.sort_custom(func(a: String, b: String) -> bool: return _cles[a]["nombre"] > _cles[b]["nombre"])
	var standard := cles.filter(func(c: String) -> bool: return c.begins_with("standard "))
	var maison := cles.filter(func(c: String) -> bool: return c.begins_with("maison "))
	var matieres := 0
	for c: String in cles:
		matieres += (_cles[c]["matieres"] as Dictionary).size()
	print("MATIERES %s : %d matières différentes, %d shaders à préparer (%d standard, %d maison, %d autres), %d en foule ou particules (une version de plus), %d qui portent une ombre (une passe d'ombre de plus)" % [
		carte, matieres, cles.size(), standard.size(), maison.size(), cles.size() - standard.size() - maison.size(),
		cles.filter(func(c: String) -> bool: return _cles[c]["foule"]).size(),
		cles.filter(func(c: String) -> bool: return _cles[c]["ombre"]).size()])
	print("MATIERES les plus employés :")
	for c: String in cles.slice(0, 25):
		print("MATIERES   %4d fois, %3d matières, %s%s : %s ; dans %s" % [_cles[c]["nombre"], (_cles[c]["matieres"] as Dictionary).size(),
			"foule " if _cles[c]["foule"] else "", "ombre" if _cles[c]["ombre"] else "", _court(c), _lieux(c)])
	print("MATIERES shaders maison :")
	for c: String in maison:
		print("MATIERES   %s : %d fois ; dans %s" % [c.substr(7), _cles[c]["nombre"], _lieux(c)])
	# Deux shaders standard qui ne diffèrent que d'un réglage : à réunir, un seul à préparer.
	var voisins := 0
	var lignes := PackedStringArray()
	for i in standard.size():
		var a: PackedStringArray = standard[i].substr(9).split("|")
		for j in range(i + 1, standard.size()):
			var b: PackedStringArray = standard[j].substr(9).split("|")
			if a.size() != b.size():
				continue
			var ecarts := PackedStringArray()
			for k in a.size():
				if a[k] != b[k]:
					ecarts.append("%s / %s" % [a[k], b[k]])
			if ecarts.size() == 1:
				voisins += 1
				if lignes.size() < 40:
					lignes.append("MATIERES   %s (%d et %d fois ; %s | %s)" % [ecarts[0], _cles[standard[i]]["nombre"],
						_cles[standard[j]]["nombre"], _lieux(standard[i]), _lieux(standard[j])])
	print("MATIERES %d paires de shaders standard qui ne diffèrent que d'un réglage :" % voisins)
	for l in lignes:
		print(l)


# Les réglages qui ne sont pas ceux d'une matière neuve : ce qui distingue ce shader.
func _court(cle: String) -> String:
	if not cle.begins_with("standard "):
		return cle
	var neuve := cle_de(StandardMaterial3D.new()).substr(9).split("|")
	var siens := cle.substr(9).split("|")
	var ecarts := PackedStringArray()
	for k in siens.size():
		if k >= neuve.size() or siens[k] != neuve[k]:
			ecarts.append(siens[k])
	return "standard " + (", ".join(ecarts) if not ecarts.is_empty() else "neuve")


func _lieux(cle: String) -> String:
	var ou: Dictionary = _cles[cle]["ou"]
	var fichiers: Array = ou.keys()
	fichiers.sort_custom(func(a: String, b: String) -> bool: return ou[a] > ou[b])
	return ", ".join(fichiers.slice(0, 3).map(func(f: String) -> String: return f.get_file())) + (" …" if fichiers.size() > 3 else "")
