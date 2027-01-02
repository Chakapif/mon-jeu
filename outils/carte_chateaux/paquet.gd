extends SceneTree
## paquet.gd — Ferme les modèles importés par Godot en un .pck que la carte des châteaux ouvre (PCKPacker de Godot).
##   godot --headless --path <petit projet> -s res://paquet.gd -- <fichier.pck> [<identifiant>…]
## Les identifiants cités : ce qui arrête le héros vient de leur version de loin, bien plus simple.
## Copie chaque .import et ce qu'il désigne dans .godot/imported : rien d'autre ne sert au jeu. Chaque modèle est
## rouvert et compté avant de fermer.

const RACINE := "res://carte_chateaux"


func _initialize() -> void:
	var but: String = OS.get_cmdline_user_args()[0]
	var paquet := PCKPacker.new()
	var erreur := paquet.pck_start(but)
	var manques := 0
	var tailles := {}  # nom -> {"bas": [x, y, z], "taille": [x, y, z], "triangles", "images_mo"}, dans l'unité de l'auteur
	for dossier in DirAccess.get_directories_at(RACINE):
		var ici := RACINE.path_join(dossier)
		for nom in DirAccess.get_files_at(ici):
			if not nom.ends_with(".import"):
				continue
			paquet.add_file(ici.path_join(nom), ici.path_join(nom))
			var lu := ConfigFile.new()
			lu.load(ici.path_join(nom))
			var faits: Array = lu.get_value("deps", "dest_files", [])
			manques += int(faits.is_empty())
			for fait: String in faits:
				paquet.add_file(fait, fait)
		var scene := load(ici.path_join(dossier + ".gltf")) as PackedScene
		if scene == null:
			print("ERREUR, ne s'ouvre pas : ", dossier)
			manques += 1
			continue
		var modele := scene.instantiate()
		var octets := 0
		var triangles := 0
		var vues := {}
		var boite := AABB()
		for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			var place := _place(maille, modele)
			var sienne := place * maille.mesh.get_aabb()
			boite = sienne if boite.size == Vector3.ZERO else boite.merge(sienne)
			for i in maille.mesh.get_surface_count():
				triangles += (maille.mesh as ArrayMesh).surface_get_array_index_len(i) / 3
				var matiere := maille.mesh.surface_get_material(i) as BaseMaterial3D
				for sorte in BaseMaterial3D.TEXTURE_MAX if matiere != null else 0:
					var image := matiere.get_texture(sorte)
					if image != null and not vues.has(image):
						vues[image] = true
						octets += image.get_image().get_data_size()
						print("  image %s : %d x %d, format %d" % [image.resource_path.get_file(), image.get_width(), image.get_height(), image.get_image().get_format()])
		print("%s : %d triangles, %.1f Mo d'images sur la carte graphique" % [dossier, triangles, octets / 1e6])
		tailles[dossier] = {"bas": [boite.position.x, boite.position.y, boite.position.z], "taille": [boite.size.x, boite.size.y, boite.size.z],
			"triangles": triangles, "images_mo": snappedf(octets / 1e6, 0.1)}
		if not dossier.ends_with("-loin"):  # ce qui arrête le héros : fait ici, le jeu n'a pas à relire le modèle
			var faces := _faces(modele)
			if dossier in OS.get_cmdline_user_args().slice(1):
				var simple := (load(RACINE.path_join("%s-loin/%s-loin.gltf" % [dossier, dossier])) as PackedScene).instantiate()
				faces = _faces(simple)
				simple.free()
			print("%s : %d triangles pour arrêter le héros" % [dossier, faces.size() / 3])
			var corps := ConcavePolygonShape3D.new()
			corps.set_faces(faces)
			var ou := ici.path_join("corps.res")
			manques += int(ResourceSaver.save(corps, ou, ResourceSaver.FLAG_COMPRESS) != OK)
			paquet.add_file(ou, ou)
		modele.free()
	var liste := RACINE.path_join("modeles.json")
	FileAccess.open(liste, FileAccess.WRITE).store_string(JSON.stringify(tailles, "\t"))
	paquet.add_file(liste, liste)
	if erreur == OK:
		erreur = paquet.flush()
	print("%s : %.1f Mo, %d manque(s), %s" % [but.get_file(), FileAccess.get_size(but) / 1e6, manques, error_string(erreur)])
	quit(0 if erreur == OK and manques == 0 else 1)


static func _faces(modele: Node) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		faces.append_array(_place(maille, modele) * maille.mesh.get_faces())
	return faces


# La place d'une maille dans son modèle : il n'est pas dans l'arbre, global_transform n'y répond pas.
static func _place(maille: Node3D, racine: Node) -> Transform3D:
	var place := maille.transform
	var n := maille.get_parent()
	while n != racine and n is Node3D:
		place = n.transform * place
		n = n.get_parent()
	return (racine.transform * place) if racine is Node3D and maille != racine else place
