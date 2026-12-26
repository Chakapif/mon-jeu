extends SceneTree
## Outil "source de verite" -- extraction.
##
## Lit un maillage de terrain deja genere (res://scenes/terrain_mesh.res par
## defaut) et ecrit sa grille complete de hauteurs + couleurs par sommet dans
## un fichier texte versionne, lisible et diffable (voir outils/README_terrain.md).
##
## Ce script ne modifie JAMAIS le fichier qu'il lit : lecture seule.
## C'est aussi l'outil a relancer pour "reinjecter" un terrain sculpte a la
## main dans l'editeur (cf. section "Recuperer un travail fait a la main" du
## README) : il suffit de pointer --mesh vers le .res a jour.
##
## Usage :
##   Godot --headless --path . --script res://outils/extraire_terrain.gd -- \
##       --mesh=res://scenes/terrain_mesh.res --sortie=outils/terrain_source.csv
## (les deux arguments sont optionnels, ce sont leurs valeurs par defaut ci-dessus)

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
	var chemin_mesh := _get_arg(args, "--mesh", "res://scenes/terrain_mesh.res")
	var chemin_sortie := _get_arg(args, "--sortie", "res://outils/terrain_source.csv")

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
		var p := verts[i]
		var c := cols[i]
		var ix := i % N
		var iz := int(i / N)
		f.store_line("%d,%d,%s,%s,%s,%s,%s,%s,%s" % [
			ix, iz,
			String.num(p.x, 12), String.num(p.z, 12), String.num(p.y, 12),
			String.num(c.r, 12), String.num(c.g, 12), String.num(c.b, 12), String.num(c.a, 12),
		])
	f.close()
	print("extraction terminee : ", verts.size(), " sommets -> ", chemin_sortie)
	quit()
