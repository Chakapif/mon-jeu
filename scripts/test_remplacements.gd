extends SceneTree
## =============================================================================
## test_remplacements.gd — Les anciens modèles remplacés, et leurs remplaçants
## =============================================================================
##   godot --headless --path . -s res://scripts/test_remplacements.gd
## Chaque remplaçant de data/remplacements.json existe, se charge, n'a guère plus de triangles
## que l'ancien (jamais le double), garde sa place et à peu près sa taille ; l'ancien fichier est toujours là.
## Le remplacement s'écrit au journal, et la lande dessine bien les remplaçants. Sur la carte d'essai
## seulement : la carte de jeu et Jeanzantest gardent les anciens.

const Remplacements := preload("res://scripts/remplacements.gd")
const Nature := preload("res://scripts/nature.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()
	# Un script qui plante laisse le test en l'air : il finit alors en rouge, sans attendre.
	create_timer(240.0).timeout.connect(func() -> void:
		print("\n  [ECHEC] pas fini en 240 s : un script a planté plus haut\nECHEC")
		quit(1))


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _maille(chemin: String) -> Dictionary:
	var paquet := load(chemin) as PackedScene
	if paquet == null:
		return {}
	var scene := paquet.instantiate()
	var boite := AABB()
	var triangles := 0
	var premier := true
	for d: MeshInstance3D in ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
			func(n: Node) -> bool: return n is MeshInstance3D):
		var repere := Transform3D.IDENTITY  # jusqu'à la racine : un ancien modèle peut être tourné et agrandi dedans
		var n: Node = d
		while n != scene:
			repere = (n as Node3D).transform * repere if n is Node3D else repere
			n = n.get_parent()
		var ici := repere * d.get_aabb()
		boite = ici if premier else boite.merge(ici)
		premier = false
		for s in d.mesh.get_surface_count():
			var indices: PackedInt32Array = d.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			@warning_ignore("integer_division")
			triangles += indices.size() / 3
	scene.free()
	return {"boite": boite, "triangles": triangles}


func _lancer() -> void:
	var lignes: Array[String] = []
	var debug: Node = root.get_node("Debug")
	debug.ligne_notee.connect(func(l: String) -> void: lignes.append(l))
	# La carte de jeu et Jeanzantest gardent les anciens : seule la carte d'essai remplace.
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Remplacements.allume() and Remplacements.chemin("res://assets/nature/bloc_b.glb") == "res://assets/nature/bloc_b.glb",
			"%s : rien n'est remplacé" % carte)
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(Remplacements.allume(), "essai : les remplacements sont allumés")
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Remplacements.DONNEES))
	for famille: String in donnees["familles"]:
		var modeles: Dictionary = donnees["familles"][famille]["modeles"]
		for ancien: String in modeles:
			var nouveau: String = modeles[ancien]
			_verifier(ResourceLoader.exists(ancien), "%s : l'ancien fichier reste" % ancien.get_file())
			_verifier(ResourceLoader.exists(nouveau), "%s : son remplaçant existe (%s)" % [ancien.get_file(), nouveau])
			if not ResourceLoader.exists(nouveau) or not ResourceLoader.exists(ancien):
				continue
			_verifier(Remplacements.chemin(ancien) == nouveau, "%s : chemin() donne le remplaçant" % ancien.get_file())
			if donnees["familles"][famille].get("deja_dans_le_jeu", false):
				continue  # validé ailleurs, à sa taille
			var a := _maille(ancien)
			var n := _maille(nouveau)
			_verifier(not a.is_empty() and not n.is_empty(), "%s : l'ancien et le remplaçant se chargent" % ancien.get_file())
			if a.is_empty() or n.is_empty():
				continue
			print("    %s : %d -> %d triangles, boîte %s -> %s" % [ancien.get_file(), a["triangles"], n["triangles"],
				a["boite"].size, n["boite"].size])
			# Un petit objet a droit à un peu plus que son ancien modèle, jamais au double ni à plus de 2 000.
			_verifier(n["triangles"] <= mini(a["triangles"] * 2, maxi(a["triangles"], 2000)) + 2,
				"%s : guère plus de triangles que l'ancien" % ancien.get_file())
			var ca: Vector3 = a["boite"].get_center()
			var cn: Vector3 = n["boite"].get_center()
			_verifier(Vector2(ca.x - cn.x, ca.z - cn.z).length() < 0.15 * a["boite"].size.length(),
				"%s : même place au sol" % ancien.get_file())
			var sa: Vector3 = a["boite"].size
			var sn: Vector3 = n["boite"].size
			_verifier(sn.x / sa.x > 0.8 and sn.x / sa.x < 1.3 and sn.z / sa.z > 0.8 and sn.z / sa.z < 1.3,
				"%s : même largeur à 20-30 %% près" % ancien.get_file())
			_verifier(a["boite"].end.y - n["boite"].end.y < 0.4 * sa.y, "%s : pas beaucoup plus bas" % ancien.get_file())
	for famille: Dictionary in donnees["familles"].values():
		for script: String in famille.get("scripts", []):
			var texte := FileAccess.get_file_as_string(script)
			for ancien: String in famille["modeles"]:
				_verifier(texte.contains('"%s"' % ancien) and texte.contains("Remplacements.chemin("),
					"%s : charge %s par Remplacements.chemin()" % [script.get_file(), ancien.get_file()])
		if famille.has("objets_realistes"):
			var ou: Array = famille["objets_realistes"]
			var pose: Variant = ObjetsRealistes.fiche()[ou[0]][ou[1]]
			for ancien: String in famille["modeles"]:
				_verifier((pose if pose is String else pose["modele"]) == famille["modeles"][ancien],
					"%s (%s) : les objets réalistes posent %s" % [ou[1], ou[0], famille["modeles"][ancien].get_file()])
		if famille.has("etals"):
			# La carte garde l'ancien ; les objets réalistes posent le nouveau à chaque place.
			var etals: Dictionary = ObjetsRealistes.fiche()["etals"]
			var posee := (load(famille["etals"]) as PackedScene).instantiate()
			for enfant: Node in posee.find_children("*", "", true, false):
				if famille["modeles"].has(enfant.scene_file_path):
					var place := str(posee.get_path_to(enfant))
					_verifier(etals.get(place, {}).get("modele", "") == famille["modeles"][enfant.scene_file_path],
						"%s, %s : les objets réalistes y posent %s" % [famille["etals"].get_file(), place,
							famille["modeles"][enfant.scene_file_path].get_file()])
			posee.free()
	_verifier(lignes.any(func(l: String) -> bool: return l.contains("decor") and l.contains("remplacé : ")),
		"chaque remplacement s'écrit au journal (%d lignes)" % lignes.filter(func(l: String) -> bool: return l.contains("remplacé : ")).size())
	Remplacements.coupe = true
	_verifier(Remplacements.chemin("res://assets/nature/bloc_b.glb") == "res://assets/nature/bloc_b.glb",
		"coupé, rien n'est remplacé")
	Remplacements.coupe = false
	# La lande : la matière qui va avec l'image du remplaçant.
	var nature := Nature.new()
	for m: String in nature.reglages["matiere_remplacee"]:
		var maille := nature.maillage(m)
		var matiere := maille.surface_get_material(0) as ShaderMaterial
		var image: Texture2D = matiere.get_shader_parameter("image")
		var nouveau := Remplacements.chemin(nature.reglages["dossier"] + m + ".glb")
		_verifier(image != null and image.resource_path.get_base_dir() == nouveau.get_base_dir(),
			"lande, %s : l'image de son remplaçant (%s)" % [m, image.resource_path if image != null else "aucune"])
	nature.free()
	print("\n%s : %d échec(s)" % ["ECHEC" if _echecs else "OK", _echecs])
	quit(1 if _echecs else 0)
