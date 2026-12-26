extends SceneTree
## Outil "source de verite" -- generation.
##
## Lit la source de verite (outils/terrain_source.csv) + les modifications
## declarees en donnees (outils/terrain_modifications.json), applique les
## modifications (via outils/terrain_modifs.gd), verifie les garde-fous
## (pente max 45 deg dans la zone jouable, non-ecrasement), et ecrit les .res
## + la scene du terrain.
##
## NE PART JAMAIS DE ZERO : toute la grille non touchee par une modification
## recopie exactement la source de verite.
## IDEMPOTENT : deux executions avec les memes fichiers d'entree produisent
## des fichiers de sortie identiques.
##
## Usage :
##   Godot --headless --path . --script res://outils/generer_terrain.gd -- \
##       --source=res://outils/terrain_source.csv \
##       --modifications=res://outils/terrain_modifications.json \
##       --sortie=res://scenes \
##       --checksum=res://outils/terrain_checksum.json \
##       [--force]
## (tous les arguments sont optionnels, valeurs par defaut ci-dessus)

const TerrainLib = preload("res://outils/terrain_lib.gd")
const TerrainModifs = preload("res://outils/terrain_modifs.gd")

func _get_arg(args: PackedStringArray, cle: String, defaut: String) -> String:
	for a in args:
		if a.begins_with(cle + "="):
			return a.substr(cle.length() + 1)
	return defaut

func _has_flag(args: PackedStringArray, cle: String) -> bool:
	return args.has(cle)

func _echec(msg: String) -> void:
	push_error(msg)
	printerr("ECHEC : ", msg)
	quit(1)

func _couleur(arr, defaut: Color) -> Color:
	if arr == null:
		return defaut
	if arr.size() >= 4:
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
	return Color(float(arr[0]), float(arr[1]), float(arr[2]))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var chemin_source := _get_arg(args, "--source", "res://outils/terrain_source.csv")
	var chemin_mods := _get_arg(args, "--modifications", "res://outils/terrain_modifications.json")
	var dossier_sortie := _get_arg(args, "--sortie", "res://scenes")
	var chemin_checksum := _get_arg(args, "--checksum", "res://outils/terrain_checksum.json")
	var forcer := _has_flag(args, "--force")

	# 1) source de verite
	var src := TerrainLib.charger_source(chemin_source)
	if not src.ok:
		_echec("source de verite illisible : " + str(src.erreur))
		return
	var h_base: PackedFloat32Array = src.hauteurs
	var col_base: PackedColorArray = src.couleurs
	print("source de verite chargee : ", h_base.size(), " sommets (", chemin_source, ")")

	# 2) modifications declarees en donnees
	var f := FileAccess.open(chemin_mods, FileAccess.READ)
	if f == null:
		_echec("fichier de modifications illisible : " + chemin_mods)
		return
	var texte := f.get_as_text()
	f.close()
	var data = JSON.parse_string(texte)
	if data == null or not (data is Dictionary):
		_echec("JSON de modifications invalide : " + chemin_mods)
		return
	var mods: Array = data.get("modifications", [])
	print("modifications chargees : ", mods.size(), " entree(s) (", chemin_mods, ")")

	# 3) garde-fou anti-ecrasement : si des .res existent deja et ne correspondent
	#    plus a la derniere somme de controle connue, quelqu'un (editeur, ancien
	#    script) les a modifies hors pipeline -> on refuse d'ecraser.
	var chemin_mesh := dossier_sortie + "/terrain_mesh.res"
	var chemin_collision := dossier_sortie + "/terrain_collision.res"
	var chemin_eau_res := dossier_sortie + "/terrain_eau.res"
	var chemin_scene := dossier_sortie + "/terrain.tscn"

	var checksum_existant: Dictionary = {}
	if FileAccess.file_exists(chemin_checksum):
		var cf := FileAccess.open(chemin_checksum, FileAccess.READ)
		var cdata = JSON.parse_string(cf.get_as_text())
		cf.close()
		if cdata is Dictionary:
			checksum_existant = cdata

	if not forcer and checksum_existant.size() > 0:
		for cle_fichier in [["mesh_sha256", chemin_mesh], ["collision_sha256", chemin_collision]]:
			var cle: String = cle_fichier[0]
			var chemin: String = cle_fichier[1]
			if checksum_existant.has(cle) and FileAccess.file_exists(chemin):
				var actuel := TerrainLib.empreinte(chemin)
				if actuel != checksum_existant[cle]:
					_echec("GARDE-FOU : " + chemin + " a change depuis la derniere generation connue (attendu " + str(checksum_existant[cle]) + ", trouve " + actuel + "). La source et les .res ont diverge : quelqu'un a modifie ce fichier hors du pipeline (edition manuelle dans l'editeur, ou un autre script). Relance d'abord outils/extraire_terrain.gd pour reintegrer ce travail dans la source, ou utilise --force si tu veux vraiment l'ecraser.")
					return

	# 4) application des modifications (fonction pure, outils/terrain_modifs.gd) --
	#    jamais depuis zero : on part de h_base.
	var r := TerrainModifs.appliquer(h_base, col_base, data)
	var h: PackedFloat32Array = r["h"]
	var couleurs: PackedColorArray = r["couleurs"]
	var normales: PackedVector3Array = r["normales"]
	var niveau_eau: float = r["niveau_eau"]
	for inc in r["inconnues"]:
		print("AVERTISSEMENT : type de modification inconnu ignore : ", inc)
	print("sommets dont la hauteur a change : ", r["n_touches"], " / ", h.size())
	print("sommets dont la couleur a ete recalculee (zone + halo 1 cellule) : ", r["n_recalcules"])

	# 5) garde-fou pente : jamais >= 45 deg dans la zone jouable (seuil de
	#    franchissement du joueur), INCONDITIONNEL (meme avec --force).
	var pente_detail := TerrainLib.pente_max_grille_detail(h)
	var pente_max: float = pente_detail["max_deg"]
	print("pente maximale (zone jouable, interieure aux murs +/-245 m) apres modifications : ", pente_max, " deg (seuil ", TerrainLib.MAX_SLOPE_DEG, ") a x=", pente_detail["x"], " z=", pente_detail["z"])
	if pente_max >= TerrainLib.MAX_SLOPE_DEG:
		_echec("GARDE-FOU : pente maximale " + str(pente_max) + " deg >= " + str(TerrainLib.MAX_SLOPE_DEG) + " deg dans la zone jouable apres modifications. Des pans de terrain deviendraient infranchissables. Reduis la profondeur/la pente des modifications dans " + chemin_mods + ". Ce garde-fou ne peut pas etre contourne avec --force.")
		return

	# 6) ressources
	var mesh := TerrainLib.make_terrain_mesh(h, couleurs, normales)
	var collision := TerrainLib.make_collision(h)
	var eau_mesh: ArrayMesh = null
	if r["a_de_leau"]:
		eau_mesh = TerrainLib.make_water_mesh(h, niveau_eau)

	var err := ResourceSaver.save(mesh, chemin_mesh)
	if err != OK:
		_echec("echec d'ecriture de " + chemin_mesh + " (code " + str(err) + ")")
		return
	err = ResourceSaver.save(collision, chemin_collision)
	if err != OK:
		_echec("echec d'ecriture de " + chemin_collision + " (code " + str(err) + ")")
		return
	if eau_mesh != null:
		err = ResourceSaver.save(eau_mesh, chemin_eau_res)
		if err != OK:
			_echec("echec d'ecriture de " + chemin_eau_res + " (code " + str(err) + ")")
			return

	_ecrire_scene(chemin_scene, chemin_mesh, chemin_collision, (chemin_eau_res if eau_mesh != null else ""), r["eau_cfg"])

	# 7) somme de controle pour la prochaine execution
	var checksum := {
		"genere_le": Time.get_datetime_string_from_system(true),
		"source_sha256": TerrainLib.empreinte(chemin_source),
		"modifications_sha256": TerrainLib.empreinte(chemin_mods),
		"mesh_sha256": TerrainLib.empreinte(chemin_mesh),
		"collision_sha256": TerrainLib.empreinte(chemin_collision),
	}
	if eau_mesh != null:
		checksum["eau_sha256"] = TerrainLib.empreinte(chemin_eau_res)
	var cf2 := FileAccess.open(chemin_checksum, FileAccess.WRITE)
	cf2.store_string(JSON.stringify(checksum, "  "))
	cf2.close()

	print("=== GENERATION TERMINEE ===")
	print("mesh=", chemin_mesh, " collision=", chemin_collision, (" eau=" + chemin_eau_res if eau_mesh != null else " (pas d'eau)"), " scene=", chemin_scene)
	quit()

func _ecrire_scene(chemin_scene: String, chemin_mesh: String, chemin_collision: String, chemin_eau_res: String, eau_cfg: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Terrain"
	var body := StaticBody3D.new()
	body.name = "Sol"
	root.add_child(body)
	body.owner = root
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = load(chemin_mesh)
	body.add_child(mi)
	mi.owner = root
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = load(chemin_collision)
	body.add_child(col)
	col.owner = root

	if chemin_eau_res != "":
		var eau := MeshInstance3D.new()
		eau.name = "Eau"
		eau.mesh = load(chemin_eau_res)
		var mat := ShaderMaterial.new()
		mat.resource_name = "Materiau_Eau"
		var chemin_shader: String = eau_cfg.get("shader", "res://scripts/eau.gdshader")
		if ResourceLoader.exists(chemin_shader):
			mat.shader = load(chemin_shader)
		else:
			push_error("shader d'eau introuvable : " + chemin_shader)
		var params: Dictionary = eau_cfg.get("parametres_shader", {})
		for cle in params:
			var val = params[cle]
			if val is Array:
				mat.set_shader_parameter(cle, _couleur(val, Color.WHITE))
			else:
				mat.set_shader_parameter(cle, val)
		eau.material_override = mat
		eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(eau)
		eau.owner = root

	var walls := StaticBody3D.new()
	walls.name = "MursInvisibles"
	root.add_child(walls)
	walls.owner = root
	var wall_h := TerrainLib.WALL_TOP - TerrainLib.WALL_BOTTOM
	var wall_y := (TerrainLib.WALL_TOP + TerrainLib.WALL_BOTTOM) * 0.5
	var wall_defs := [
		["Mur_Nord", Vector3(0.0, wall_y, -TerrainLib.WALL_POS), Vector3(500.0, wall_h, 2.0)],
		["Mur_Sud", Vector3(0.0, wall_y, TerrainLib.WALL_POS), Vector3(500.0, wall_h, 2.0)],
		["Mur_Ouest", Vector3(-TerrainLib.WALL_POS, wall_y, 0.0), Vector3(2.0, wall_h, 500.0)],
		["Mur_Est", Vector3(TerrainLib.WALL_POS, wall_y, 0.0), Vector3(2.0, wall_h, 500.0)],
	]
	for wd in wall_defs:
		var cs := CollisionShape3D.new()
		cs.name = wd[0]
		var bs := BoxShape3D.new()
		bs.size = wd[2]
		cs.shape = bs
		cs.position = wd[1]
		walls.add_child(cs)
		cs.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, chemin_scene)
	root.free()
