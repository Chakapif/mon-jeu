extends SceneTree
## =============================================================================
## test_poseur_village.gd — Quête 3 : les vrais modèles sur les tables et les portes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_poseur_village.gd
## Sur la carte d'essai, la quête 3 en cours : chaque table a sa table de bois, une assiette
## et une écuelle par couvert, un tabouret par couvert, un pain un couvert sur deux, la miche
## et le bougeoir ; chaque porte a sa vieille porte et ses griffures. Plus aucune boîte ni
## aucun cylindre de Godot sur les tables et les portes (l'ancien décor). Le journal dit les
## modèles posés, et qu'aucun ne manque. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")

var _echecs := 0
var _lignes: Array[String] = []
var _village: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	var acte := Acte.ici(carte)
	_verifier(acte != null and root.get_node_or_null("Histoire") != null, "l'histoire et l'acte 1 sont sur la carte d'essai")
	if acte == null:
		_finir()
		return
	root.get_node("Histoire").deroulement.preparer(3)
	var village: Node3D = acte.village
	_village = village
	for i in 600:
		if village._pret:
			break
		await physics_frame
	await _secondes(1.0)
	_verifier(village._pret, "le village vide est prêt")
	var reglages: Dictionary = village.reglages
	_verifier(village.tables.size() == reglages["tables"].size() and village.portes.size() == reglages["portes"].size(),
		"%d tables, %d portes" % [village.tables.size(), village.portes.size()])
	for nom: String in reglages["modeles"]:
		_verifier(ResourceLoader.exists(reglages["modeles"][nom]), "le modèle « %s » est là (%s)" % [nom, reglages["modeles"][nom]])
	for i in village.tables.size():
		var table: Node3D = village.tables[i]
		var fiche: Dictionary = reglages["tables"][i]
		var couverts := int(fiche["couverts"])
		var noms := _noms(table)
		_verifier(noms.get("Table", 0) == 1, "%s : la table de bois (%s)" % [table.name, noms])
		_verifier(noms.get("Assiette", 0) == couverts and noms.get("Gobelet", 0) == couverts and noms.get("Tabouret", 0) == couverts,
			"%s : %d assiettes, écuelles et tabourets" % [table.name, couverts])
		_verifier(noms.get("Pain", 0) == ceili(couverts / 2.0) and noms.get("Miche", 0) == 1 and noms.get("Bougeoir", 0) == 1,
			"%s : les pains, la miche, le bougeoir" % table.name)
		var meuble: Node3D = table.get_node("Table")
		var cadre: AABB = village.boite_du_modele(meuble)
		var large := cadre.size * meuble.scale
		_verifier(absf(large.x - float(fiche["longueur_m"])) < 0.05 and absf(cadre.end.y * meuble.scale.y - float(reglages["table_haut_m"])) < 0.02,
			"%s : %.2f m de long (voulu %.2f), le dessus à %.2f m" % [table.name, large.x, float(fiche["longueur_m"]), cadre.end.y * meuble.scale.y])
		_verifier(_formes_simples(table) == 0, "%s : plus aucune boîte ni cylindre (%d)" % [table.name, _formes_simples(table)])
		_verifier(_textures(table), "%s : les modèles ont leurs images" % table.name)
	for porte: Node3D in village.portes:
		var noms := _noms(porte)
		_verifier(noms.get("Porte", 0) == 1 and porte.find_children("*", "Decal", true, false).size() == 1,
			"%s : la vieille porte et ses griffures (%s)" % [porte.name, noms])
		_verifier(_formes_simples(porte) == 0, "%s : plus aucune planche en boîte (%d)" % [porte.name, _formes_simples(porte)])
		var cadre: AABB = village.boite_du_modele(porte.get_node("Battant").get_child(0))
		_verifier(absf(cadre.size.y - 1.9) < 0.05, "%s : 1,9 m de haut (%.2f)" % [porte.name, cadre.size.y])
	var posee := _lignes.filter(func(l: String) -> bool: return "modèles posés (poseur)" in l)
	_verifier(posee.size() == 1, "au journal : %s" % (posee[0] if posee.size() > 0 else "rien"))
	var manque := _lignes.filter(func(l: String) -> bool: return "village vide : le modèle" in l and "manque" in l)
	_verifier(manque.is_empty(), "aucun modèle ne manque (%s)" % ", ".join(manque))
	_finir()


# Les modèles posés sous ce nœud, comptés par le fichier dont ils sortent.
func _noms(sous: Node) -> Dictionary:
	var par_fichier := {}
	var modeles: Dictionary = _village.reglages["modeles"]
	for nom: String in modeles:
		par_fichier[modeles[nom]] = nom.capitalize()
	var compte := {}
	for n: Node in sous.find_children("*", "Node3D", true, false):
		if par_fichier.has(n.scene_file_path):
			var nom: String = par_fichier[n.scene_file_path]
			compte[nom] = int(compte.get(nom, 0)) + 1
	return compte


func _formes_simples(sous: Node) -> int:
	var n := 0
	for maille: MeshInstance3D in sous.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh is BoxMesh or maille.mesh is CylinderMesh:
			n += 1
	return n


func _textures(sous: Node) -> bool:
	var mailles := sous.find_children("*", "MeshInstance3D", true, false)
	if mailles.is_empty():
		return false
	for maille: MeshInstance3D in mailles:
		var matiere := maille.get_active_material(0)
		if not (matiere is BaseMaterial3D and (matiere as BaseMaterial3D).albedo_texture != null):
			return false
	return true


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
