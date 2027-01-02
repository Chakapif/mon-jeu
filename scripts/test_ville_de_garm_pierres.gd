extends SceneTree
## =============================================================================
## test_ville_de_garm_pierres.gd — Les pierres antiques de la ville de Garm, prêtes à poser
## =============================================================================
##   godot --headless --path . -s res://scripts/test_ville_de_garm_pierres.gd
## Chaque modèle : à l'échelle de la ville, posé au sol, allégé, ses formes simples changées
## en corps par Godot, sa version de loin plus légère. Code 1 si échec.

const DOSSIER := "res://assets/lieux/ville_de_garm/"
## nom -> [hauteur min, hauteur max (m), triangles au plus, formes, un passage libre à cette hauteur (m) ou 0]
const PIERRES := {
	"arche_sombre": [24.0, 28.0, 25000, 3, 15.0],
}

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	for nom: String in PIERRES:
		await _une(nom, PIERRES[nom])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _une(nom: String, attendu: Array) -> void:
	var chemin := DOSSIER + nom + ".glb"
	_verifier(ResourceLoader.exists(chemin), "%s existe" % chemin)
	if not ResourceLoader.exists(chemin):
		return
	var modele: Node3D = (load(chemin) as PackedScene).instantiate()
	root.add_child(modele)
	var boite := _boite(modele)
	_verifier(boite.size.y >= attendu[0] and boite.size.y <= attendu[1], "%s : %.1f m de haut" % [nom, boite.size.y])
	_verifier(absf(boite.position.y) < 0.05, "%s : posé au sol (bas à %.2f m)" % [nom, boite.position.y])
	var pres := _triangles(modele)
	_verifier(pres > 0 and pres <= attendu[2], "%s : %d triangles" % [nom, pres])
	var corps := modele.find_children("*", "StaticBody3D", true, false)
	var formes := modele.find_children("*", "CollisionShape3D", true, false)
	_verifier(formes.size() == attendu[3] and not corps.is_empty(), "%s : %d formes simples" % [nom, formes.size()])
	_verifier(formes.all(func(f: CollisionShape3D) -> bool: return f.shape is ConvexPolygonShape3D or f.shape is BoxShape3D or f.shape is ConcavePolygonShape3D),
		"%s : ses formes sont des corps de Godot" % nom)
	_verifier(modele.find_children("*-colonly", "MeshInstance3D", true, false).is_empty(), "%s : aucune forme ne se dessine" % nom)
	if attendu[4] > 0.0:
		await physics_frame
		await physics_frame
		var espace := modele.get_world_3d().direct_space_state
		var rayon := PhysicsRayQueryParameters3D.create(boite.get_center() + Vector3(0, attendu[4] - boite.get_center().y, -40), boite.get_center() + Vector3(0, attendu[4] - boite.get_center().y, 40))
		var rayon_x := PhysicsRayQueryParameters3D.create(boite.get_center() + Vector3(-40, attendu[4] - boite.get_center().y, 0), boite.get_center() + Vector3(40, attendu[4] - boite.get_center().y, 0))
		var libres := [espace.intersect_ray(rayon).is_empty(), espace.intersect_ray(rayon_x).is_empty()]
		_verifier(libres.has(true) and libres.has(false), "%s : on passe dessous à %.0f m, pas au travers des piles" % [nom, attendu[4]])
		var dessus := PhysicsRayQueryParameters3D.create(boite.get_center() + Vector3(0, 60, 0), boite.get_center() - Vector3(0, 60, 0))
		_verifier(not espace.intersect_ray(dessus).is_empty(), "%s : le haut arrête ce qui tombe" % nom)
	modele.queue_free()
	var loin_chemin := DOSSIER + nom + "_loin.glb"
	_verifier(ResourceLoader.exists(loin_chemin), "%s existe" % loin_chemin)
	if ResourceLoader.exists(loin_chemin):
		var loin: Node3D = (load(loin_chemin) as PackedScene).instantiate()
		var tri_loin := _triangles(loin)
		_verifier(tri_loin > 0 and tri_loin * 2 < pres, "%s de loin : %d triangles" % [nom, tri_loin])
		_verifier(loin.find_children("*", "CollisionShape3D", true, false).is_empty(), "%s de loin : sans forme" % nom)
		loin.free()


func _boite(modele: Node3D) -> AABB:
	var boite := AABB()
	var premier := true
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var ici := maille.global_transform * maille.mesh.get_aabb()
		boite = ici if premier else boite.merge(ici)
		premier = false
	return boite


func _triangles(modele: Node) -> int:
	var total := 0
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		total += maille.mesh.get_faces().size() / 3
	return total
