extends SceneTree
## Outil "source de verite" -- extraction.
##
## Lit un maillage de terrain deja genere (res://scenes/terrain_mesh.res par
## defaut) et ecrit sa grille complete de hauteurs + couleurs par sommet dans
## un fichier texte versionne, lisible et diffable (voir outils/README_terrain.md).
##
## Ce script ne modifie JAMAIS le maillage qu'il lit.
## C'est aussi l'outil a relancer pour "reinjecter" un terrain sculpte a la
## main dans l'editeur (cf. section "Recuperer un travail fait a la main" du
## README). Le maillage contient deja le lac, la riviere... : recopie tel quel,
## ils seraient appliques deux fois. Quand la source existe, on repart donc
## d'elle et on n'y reporte que les sommets retouches a la main, puis on met a
## jour la somme de controle pour que generer_terrain.gd accepte la suite.
##
## Code de sortie 1 si une partie de la retouche ne peut pas etre reprise (elle
## touche une zone declaree dans les modifications) : la somme de controle
## n'est alors pas mise a jour, et generer_terrain.gd refuse d'ecraser.
##
## Usage :
##   Godot --headless --path . --script res://outils/extraire_terrain.gd -- \
##       --mesh=res://scenes/terrain_mesh.res --sortie=outils/terrain_source.csv
## (tous les arguments sont optionnels ; voir aussi --modifications, --checksum
## et --collision, avec les memes valeurs par defaut que generer_terrain.gd)

const TerrainLib = preload("res://outils/terrain_lib.gd")
const TerrainModifs = preload("res://outils/terrain_modifs.gd")

const MESH_DEFAUT := "res://scenes/terrain_mesh.res"
const SOURCE_DEFAUT := "res://outils/terrain_source.csv"
const TOLERANCE_HAUTEUR := 0.001  # m
const TOLERANCE_COULEUR := 0.006  # le maillage stocke les couleurs sur 8 bits

const HALF := 250.0
const STEP := 2.5
const N := 201

func _get_arg(args: PackedStringArray, cle: String, defaut: String) -> String:
	for a in args:
		if a.begins_with(cle + "="):
			return a.substr(cle.length() + 1)
	return defaut

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var chemin_mesh := _get_arg(args, "--mesh", MESH_DEFAUT)
	var chemin_sortie := _get_arg(args, "--sortie", SOURCE_DEFAUT)

	if not ResourceLoader.exists(chemin_mesh):
		push_error("Introuvable : " + chemin_mesh)
		quit(1)
		return
	var mesh: ArrayMesh = load(chemin_mesh)
	if mesh == null or mesh.get_surface_count() == 0:
		push_error("Maillage illisible ou vide : " + chemin_mesh)
		quit(1)
		return

	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if verts.size() != N * N:
		push_error("Grille inattendue : %d sommets (attendu %d = %dx%d)" % [verts.size(), N * N, N, N])
		quit(1)
		return
	if cols.size() != verts.size():
		push_error("Le maillage n'a pas de couleurs par sommet (ARRAY_COLOR absent ou taille incoherente)")
		quit(1)
		return

	# Verification de la convention d'indexation : i = iz*N + ix, x = -HALF + ix*STEP, z = -HALF + iz*STEP.
	# (c'est la convention de _vpos() dans _tmp_terrain_A_gen.gd / _tmp_terrain_B_gen.gd)
	var indices_test: Array[int] = [0, 1, N, N * N - 1, N * N - 2]
	for test_i in indices_test:
		var ix := test_i % N
		var iz := int(test_i / N)
		var attendu_x := -HALF + float(ix) * STEP
		var attendu_z := -HALF + float(iz) * STEP
		if absf(verts[test_i].x - attendu_x) > 0.001 or absf(verts[test_i].z - attendu_z) > 0.001:
			push_error("Convention de grille inattendue au sommet %d : pos=%s attendu x=%f z=%f" % [test_i, verts[test_i], attendu_x, attendu_z])
			quit(1)
			return

	var hauteurs := PackedFloat32Array()
	hauteurs.resize(N * N)
	for i in range(N * N):
		hauteurs[i] = verts[i].y

	# Sans source existante (premiere extraction), le maillage est la source.
	var reprise := {"h": hauteurs, "couleurs": cols, "perdus": 0}
	var existe := FileAccess.file_exists(chemin_sortie)
	var checksum := {}
	var chemin_checksum := _get_arg(args, "--checksum", "res://outils/terrain_checksum.json")
	if existe:
		if FileAccess.file_exists(chemin_checksum):
			var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin_checksum))
			if lu is Dictionary:
				checksum = lu
		var chemin_mods := _get_arg(args, "--modifications", "res://outils/terrain_modifications.json")
		# Modifications changees depuis la derniere generation : le maillage ne
		# leur correspond plus, on prendrait l'ecart pour une retouche a la main.
		if checksum.has("modifications_sha256") and checksum["modifications_sha256"] != TerrainLib.empreinte(chemin_mods):
			push_error(chemin_mods + " a change depuis la derniere generation. Rien n'est ecrit. Mets de cote ce changement (copie du fichier, puis git restore), relance l'extraction, puis remets-le.")
			quit(1)
			return
		var data = JSON.parse_string(FileAccess.get_file_as_string(chemin_mods))
		var src := TerrainLib.charger_source(chemin_sortie)
		if not src.ok or not (data is Dictionary):
			push_error("source ou modifications illisibles : " + str(src.get("erreur", chemin_mods)))
			quit(1)
			return
		reprise = _reprendre(src, data, hauteurs, cols)

	var f := FileAccess.open(chemin_sortie, FileAccess.WRITE)
	if f == null:
		push_error("Impossible d'ecrire " + chemin_sortie)
		quit(1)
		return
	f.store_line("# Source de verite du terrain -- genere par outils/extraire_terrain.gd")
	f.store_line("# NE PAS EDITER A LA MAIN ligne par ligne : ce fichier est regenere par l'outil d'extraction.")
	f.store_line("# grille 201x201 sommets (200x200 cellules, 80000 triangles), pas 2.5 m, centre (0,0), demi-cote 250 m")
	f.store_line("# convention : index i = iz*201 + ix ; x = -250 + ix*2.5 ; z = -250 + iz*2.5")
	f.store_line("# colonnes : ix,iz,x,z,y,r,g,b,a -- couleurs en espace lineaire, telles que stockees dans le maillage (12 decimales = round-trip exact pour un float32)")
	f.store_line("ix,iz,x,z,y,r,g,b,a")
	for i in range(verts.size()):
		var p := Vector3(verts[i].x, reprise["h"][i], verts[i].z)
		var c: Color = reprise["couleurs"][i]
		var ix := i % N
		var iz := int(i / N)
		f.store_line("%d,%d,%s,%s,%s,%s,%s,%s,%s" % [
			ix, iz,
			String.num(p.x, 12), String.num(p.z, 12), String.num(p.y, 12),
			String.num(c.r, 12), String.num(c.g, 12), String.num(c.b, 12), String.num(c.a, 12),
		])
	f.close()
	print("extraction terminee : ", verts.size(), " sommets -> ", chemin_sortie)

	if reprise["perdus"] > 0:
		printerr("ATTENTION : ", reprise["perdus"], " sommet(s) retouche(s) dans une zone des modifications (lac, riviere, zone plate, bosse) ne sont PAS repris. Le reste l'est. La somme de controle n'est pas mise a jour : generer_terrain.gd refusera d'ecraser. Refais cette partie dans terrain_modifications.json, ou abandonne-la avec generer_terrain.gd --force.")
		quit(1)
		return

	if existe and not checksum.is_empty() and chemin_mesh == MESH_DEFAUT and chemin_sortie == SOURCE_DEFAUT:
		var chemin_collision := _get_arg(args, "--collision", "res://scenes/terrain_collision.res")
		# Collision retouchee a part : la generation l'ecraserait avec le sol visible.
		if TerrainLib.empreinte(chemin_collision) != checksum.get("collision_sha256") \
				and TerrainLib.ecart_collision_maillage(load(chemin_collision), mesh) > TOLERANCE_HAUTEUR:
			printerr("ATTENTION : ", chemin_collision, " a ete retouche a part du sol visible, ce qui ne peut pas etre repris. La somme de controle n'est pas mise a jour : generer_terrain.gd --force la reecrirait d'apres le sol visible.")
			quit(1)
			return
		_accepter(checksum, chemin_checksum, chemin_mesh, chemin_collision, chemin_sortie)
	quit()

## Reporte sur la source les sommets qui different de ce qu'elle produit deja.
## Renvoie la nouvelle base et le nombre de sommets que sa regeneration ne
## redonnerait pas.
func _reprendre(src: Dictionary, data: Dictionary, hauteurs: PackedFloat32Array, cols: PackedColorArray) -> Dictionary:
	var avant := TerrainModifs.appliquer(src.hauteurs, src.couleurs, data)
	var h: PackedFloat32Array = src.hauteurs.duplicate()
	var couleurs: PackedColorArray = src.couleurs.duplicate()
	var retouches := 0
	for i in range(N * N):
		if avant["touche"][i] == 0 and absf(hauteurs[i] - avant["h"][i]) > TOLERANCE_HAUTEUR:
			h[i] = hauteurs[i]
			retouches += 1
		if avant["a_recalculer"][i] == 0 and _ecart_couleur(cols[i], src.couleurs[i]) > TOLERANCE_COULEUR:
			couleurs[i] = cols[i]
	var apres := TerrainModifs.appliquer(h, couleurs, data)
	var perdus := 0
	for i in range(N * N):
		if absf(hauteurs[i] - apres["h"][i]) > TOLERANCE_HAUTEUR:
			perdus += 1
	print("sommets retouches a la main repris dans la source : ", retouches)
	return {"h": h, "couleurs": couleurs, "perdus": perdus}

func _ecart_couleur(a: Color, b: Color) -> float:
	return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), maxf(absf(a.b - b.b), absf(a.a - b.a)))

## La retouche est dans la source : generer_terrain.gd peut reecrire les .res.
func _accepter(checksum: Dictionary, chemin_checksum: String, chemin_mesh: String, chemin_collision: String, chemin_source: String) -> void:
	checksum["source_sha256"] = TerrainLib.empreinte(chemin_source)
	checksum["mesh_sha256"] = TerrainLib.empreinte(chemin_mesh)
	checksum["collision_sha256"] = TerrainLib.empreinte(chemin_collision)
	var f := FileAccess.open(chemin_checksum, FileAccess.WRITE)
	f.store_string(JSON.stringify(checksum, "  "))
	f.close()
	print("somme de controle mise a jour : ", chemin_checksum)
