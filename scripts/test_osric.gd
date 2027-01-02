extends SceneTree
## =============================================================================
## test_osric.gd — Osric, le vieux roi, assis sur son trône dans la grande salle
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_osric.gd
## Sur la carte d'essai : un seul Osric, dans la grande salle de la Forteresse du Nord ; son
## modèle (assets/osric/osric.glb) avec ses os ; le geste « assis » joué : les cuisses à plat,
## les tibias droits, le bassin à 10 cm au-dessus de l'assise (fois sa taille) ; il regarde vers la porte
## (+z de la salle). Son corps, point par point, à sa taille : les semelles sur le marchepied, rien dans
## les accoudoirs, et plus haut que le héros debout au même sol. Le journal dit qu'il est posé. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _lignes: Array[String] = []
var _os_de := PackedInt32Array()  # de chaque point, l'os qui le tient le plus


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
	for i in 120:
		await physics_frame
	var tous := get_nodes_in_group(&"osric")
	_verifier(tous.size() == 1, "un seul Osric sur la carte d'essai (%d)" % tous.size())
	if tous.is_empty():
		_finir()
		return
	var osric = tous[0]
	_verifier(osric.get_parent().name == "Habillage" and osric.get_parent().scene_file_path == "res://scenes/chateau_nord/grande_salle.tscn",
		"dans la grande salle : %s" % osric.get_path())
	_verifier(osric.modele != null and osric.modele.scene_file_path == "res://assets/osric/osric.glb", "son modèle, osric.glb")
	var squelette := osric.find_children("*", "Skeleton3D", true, false)
	_verifier(squelette.size() == 1, "ses os")
	_verifier(osric.lecteur != null and osric.lecteur.current_animation == "assis", "le geste « assis » joué (%s)" % (osric.lecteur.current_animation if osric.lecteur else "aucun"))
	var taille: float = osric.modele.scale.x if osric.modele else 1.0
	_verifier(is_equal_approx(taille, float(osric.reglages.get("taille", 1.0))), "à la taille de ses réglages (%.2f)" % taille)
	if squelette.size() == 1:
		_son_corps(osric, squelette[0])
		var s: Skeleton3D = squelette[0]
		var os := func(nom: String) -> Vector3: return s.global_transform * s.get_bone_global_pose(s.find_bone(nom)).origin
		for c in [".l", ".r"]:
			var hanche: Vector3 = os.call("upperleg" + c)
			var genou: Vector3 = os.call("lowerleg" + c)
			var cheville: Vector3 = os.call("foot" + c)
			var cuisse := genou - hanche
			var tibia := cheville - genou
			_verifier(absf(cuisse.normalized().y) < 0.25, "cuisse%s à plat (%.2f)" % [c, cuisse.normalized().y])
			_verifier(tibia.normalized().y < -0.9, "tibia%s droit (%.2f)" % [c, tibia.normalized().y])
			_verifier(osric.global_basis.z.dot(cuisse) > 0.25, "genou%s vers la porte" % c)
			_verifier(absf(osric.to_local(hanche).y - 0.10 * taille) < 0.03, "hanche%s à %.2f m au-dessus de l'assise" % [c, osric.to_local(hanche).y])
		var tete: Vector3 = os.call("head")
		_verifier(osric.to_local(tete).y > 0.6, "assis droit, la tête à %.2f m au-dessus de l'assise" % osric.to_local(tete).y)
	var pose := _lignes.filter(func(l: String) -> bool: return l.begins_with("[osric] posé"))
	_verifier(pose.size() == 1, "au journal : %s" % (pose[0] if pose.size() > 0 else "rien"))
	_finir()


# Chaque point de son corps, là où ses os le mettent, contre les formes du trône (repère de la salle).
func _son_corps(osric: Node3D, s: Skeleton3D) -> void:
	var salle := osric.get_parent() as Node3D
	var trone := salle.get_node("Trone") as StaticBody3D
	var boite := func(nom: String) -> AABB:
		var forme := trone.get_node(nom) as CollisionShape3D
		var mesure: Vector3 = (forme.shape as BoxShape3D).size
		return AABB(forme.position - mesure / 2.0, mesure)
	var marchepied: AABB = boite.call("FormeMarchepied")
	var siege: AABB = boite.call("FormeSiege")
	var estrade: float = (boite.call("FormeMarche3") as AABB).end.y
	var accoudoir := 0.34  # leur largeur (outils/chateau_nord/trone_de_pierre.py)
	var semelle := INF
	var haut := -INF
	var bas := INF
	var dedans := 0
	var large := 0.0
	var qui := {}  # les os de ce qui traverse, et jusqu'où
	var points := _points(s, salle)
	for i in points.size():
		var p := points[i]
		haut = maxf(haut, p.y)
		if absf(p.x) > 0.12 and p.z > marchepied.position.z and p.z < marchepied.end.z:
			semelle = minf(semelle, p.y)
		if p.z > siege.position.z and p.z < siege.end.z and p.y < siege.end.y:
			large = maxf(large, absf(p.x))
			if absf(p.x) > siege.size.x / 2.0 - accoudoir and absf(p.x) < siege.size.x / 2.0:
				dedans += 1
				_retenir(qui, "accoudoir " + s.get_bone_name(_os_de[i]), p)
		if p.y < estrade - 0.04 and p.z > siege.position.z + 0.6:  # plus loin, c'est sa cape, sous lui, dans la pierre : on ne la voit pas
			_retenir(qui, "estrade " + s.get_bone_name(_os_de[i]), p)
			bas = minf(bas, p.y)
	print("  ce qui touche la pierre : ", qui)
	_verifier(absf(semelle - marchepied.end.y) < 0.04, "ses semelles sur le marchepied : %.3f m, la pierre à %.3f" % [semelle, marchepied.end.y])
	_verifier(bas > estrade - 0.04, "rien de lui ne s'enfonce dans l'estrade devant le siège (%s)" % ("rien" if bas == INF else "%.3f m, elle à %.3f" % [bas, estrade]))
	_verifier(dedans == 0, "rien de lui dans les accoudoirs (%d points ; il fait %.2f m de large entre eux)" % [dedans, large * 2.0])
	_verifier(haut - estrade > 1.80, "assis, il dépasse le héros debout à côté : %.2f m au-dessus de l'estrade" % (haut - estrade))


func _retenir(qui: Dictionary, quoi: String, p: Vector3) -> void:
	var boite: AABB = qui[quoi][1].expand(p) if qui.has(quoi) else AABB(p, Vector3.ZERO)
	qui[quoi] = [qui[quoi][0] + 1 if qui.has(quoi) else 1, boite]


func _points(s: Skeleton3D, salle: Node3D) -> PackedVector3Array:
	var ici := PackedVector3Array()
	_os_de.clear()
	for maille: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var peau := maille.skin
		var poses: Array[Transform3D] = []
		for i in peau.get_bind_count():
			var os := peau.get_bind_bone(i)
			if os < 0:
				os = s.find_bone(peau.get_bind_name(i))
			poses.append(salle.global_transform.affine_inverse() * s.global_transform * s.get_bone_global_pose(os) * peau.get_bind_pose(i))
		for n in maille.mesh.get_surface_count():
			var tableaux := maille.mesh.surface_get_arrays(n)
			var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
			var os_de: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
			var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
			var par := os_de.size() / points.size()
			for i in points.size():
				var p := Vector3.ZERO
				for k in par:
					if poids[i * par + k] > 0.0:
						p += poses[os_de[i * par + k]] * points[i] * poids[i * par + k]
				ici.append(p)
				var tenu := 0
				for k in par:
					tenu = k if poids[i * par + k] > poids[i * par + tenu] else tenu
				var os := peau.get_bind_bone(os_de[i * par + tenu])
				_os_de.append(os if os >= 0 else s.find_bone(peau.get_bind_name(os_de[i * par + tenu])))
	return ici


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
