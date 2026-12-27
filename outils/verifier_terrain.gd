extends SceneTree
## Outil "source de verite" -- verification.
##
## Recalcule le terrain a partir de la source de verite + des modifications
## (sans RIEN ecrire sur le disque) et le compare a un maillage de reference
## (par defaut, celui actuellement dans scenes/). Sert a repondre a la
## question "est-ce que je perdrais quelque chose en relancant la generation ?"
## AVANT de relancer outils/generer_terrain.gd pour de vrai.
##
## Rend aussi un verdict independant sur la pente (zone jouable < 45 deg).
##
## Usage :
##   Godot --headless --path . --script res://outils/verifier_terrain.gd -- \
##       --source=res://outils/terrain_source.csv \
##       --modifications=res://outils/terrain_modifications.json \
##       --reference-mesh=res://scenes/terrain_mesh.res \
##       --reference-collision=res://scenes/terrain_collision.res \
##       [--tolerance=0.001]
##
## Code de sortie 0 si tout correspond (dans la tolerance) et si la pente est
## sous le seuil ; 1 sinon.

const TerrainLib = preload("res://outils/terrain_lib.gd")
const TerrainModifs = preload("res://outils/terrain_modifs.gd")

func _get_arg(args: PackedStringArray, cle: String, defaut: String) -> String:
	for a in args:
		if a.begins_with(cle + "="):
			return a.substr(cle.length() + 1)
	return defaut

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var chemin_source := _get_arg(args, "--source", "res://outils/terrain_source.csv")
	var chemin_mods := _get_arg(args, "--modifications", "res://outils/terrain_modifications.json")
	var chemin_ref_mesh := _get_arg(args, "--reference-mesh", "res://scenes/terrain_mesh.res")
	var chemin_ref_collision := _get_arg(args, "--reference-collision", "res://scenes/terrain_collision.res")
	var tolerance := float(_get_arg(args, "--tolerance", "0.001"))

	var echec := false

	var src := TerrainLib.charger_source(chemin_source)
	if not src.ok:
		push_error("source illisible : " + str(src.erreur))
		quit(1)
		return

	var f := FileAccess.open(chemin_mods, FileAccess.READ)
	if f == null:
		push_error("modifications illisibles : " + chemin_mods)
		quit(1)
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if data == null or not (data is Dictionary):
		push_error("JSON de modifications invalide : " + chemin_mods)
		quit(1)
		return

	var r := TerrainModifs.appliquer(src.hauteurs, src.couleurs, data)
	var h: PackedFloat32Array = r["h"]
	var couleurs: PackedColorArray = r["couleurs"]
	var normales: PackedVector3Array = r["normales"]
	var touche: PackedByteArray = r["touche"]
	print("sommets dont la hauteur serait modifiee par les donnees declarees : ", r["n_touches"], " / ", h.size())

	# --- verdict pente (independant de toute reference) ---
	var pd := TerrainLib.pente_max_grille_detail(h)
	print("pente maximale (zone jouable) = ", pd["max_deg"], " deg (seuil ", TerrainLib.MAX_SLOPE_DEG, ") a x=", pd["x"], " z=", pd["z"])
	if float(pd["max_deg"]) >= TerrainLib.MAX_SLOPE_DEG:
		printerr("VERDICT PENTE : ECHEC -- un pan du terrain deviendrait infranchissable.")
		echec = true
	else:
		print("VERDICT PENTE : OK")

	# --- comparaison avec le maillage de reference (ce qui est reellement sur le disque) ---
	if ResourceLoader.exists(chemin_ref_mesh):
		var mesh := TerrainLib.make_terrain_mesh(h, couleurs, normales)
		var ref_mesh: ArrayMesh = load(chemin_ref_mesh)
		var ref_arrays := ref_mesh.surface_get_arrays(0)
		var ref_verts: PackedVector3Array = ref_arrays[Mesh.ARRAY_VERTEX]
		var new_arrays := mesh.surface_get_arrays(0)
		var new_verts: PackedVector3Array = new_arrays[Mesh.ARRAY_VERTEX]
		if ref_verts.size() != new_verts.size():
			printerr("VERDICT MAILLAGE : ECHEC -- nombre de sommets different (", ref_verts.size(), " vs ", new_verts.size(), ")")
			echec = true
		else:
			# La comparaison qui compte pour "rien n'a ete perdu" ne porte QUE sur les
			# sommets que les modifications declarees ne touchent pas : un ecart la
			# signifie que le fichier de reference a diverge de la source (edition
			# manuelle non reintegree, ou autre script) -- PAS que la nouvelle
			# modification a fait son travail (ca, c'est attendu et voulu).
			var max_pos_err_hors_zone := 0.0
			var n_diff_hors_zone := 0
			var max_pos_err_zone := 0.0
			for i in range(ref_verts.size()):
				var dp := (ref_verts[i] - new_verts[i]).length()
				if touche[i] == 1:
					max_pos_err_zone = maxf(max_pos_err_zone, dp)
				else:
					max_pos_err_hors_zone = maxf(max_pos_err_hors_zone, dp)
					if dp > tolerance:
						n_diff_hors_zone += 1
			print("hors des zones modifiees : ecart position max vs reference = ", max_pos_err_hors_zone, " m (tolerance ", tolerance, " m) -- sommets au-dela de la tolerance = ", n_diff_hors_zone)
			print("dans les zones modifiees (", r["n_touches"], " sommets) : ecart position max vs reference = ", max_pos_err_zone, " m (un ecart ici est NORMAL si c'est une modification nouvelle/jamais encore ecrite)")
			if n_diff_hors_zone > 0:
				printerr("VERDICT MAILLAGE : ECHEC -- hors de toute zone modifiee, ", n_diff_hors_zone, " sommet(s) different(s) du fichier de reference. Le disque a diverge de la source (edition manuelle ? autre script ?) : relance outils/extraire_terrain.gd avant toute regeneration, sous peine d'ecraser ce travail.")
				echec = true
			else:
				print("VERDICT MAILLAGE : OK -- rien n'est perdu hors des zones modifiees.")

		if ResourceLoader.exists(chemin_ref_collision):
			var collision := TerrainLib.make_collision(h)
			var ref_shape: ConcavePolygonShape3D = load(chemin_ref_collision)
			var ref_faces := ref_shape.get_faces()
			var new_faces := collision.get_faces()
			var max_face_err := 0.0
			if ref_faces.size() == new_faces.size():
				for i in range(ref_faces.size()):
					max_face_err = maxf(max_face_err, (ref_faces[i] - new_faces[i]).length())
				print("ecart collision max vs reference = ", max_face_err, " m")
				# Le sol solide doit etre le sol visible, partout : comparer les
				# deux fichiers du disque vaut aussi dans les zones modifiees.
				var decalage := TerrainLib.ecart_collision_maillage(ref_shape, ref_mesh)
				print("ecart max collision / sol visible = ", decalage, " m (tolerance ", tolerance, " m)")
				if decalage > tolerance:
					printerr("VERDICT COLLISION : ECHEC -- la collision est decalee du sol visible de ", decalage, " m.")
					echec = true
			else:
				printerr("VERDICT COLLISION : ECHEC -- nombre de faces different")
				echec = true
	else:
		print("(pas de maillage de reference a ", chemin_ref_mesh, " -- comparaison sautee, verification pente seule)")

	if echec:
		printerr("=== VERIFICATION : ECHEC -- NE PAS regenerer en l'etat, voir les messages ci-dessus ===")
		quit(1)
	else:
		print("=== VERIFICATION : OK ===")
		quit(0)
