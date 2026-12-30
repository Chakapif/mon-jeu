extends SceneTree
## =============================================================================
## gestes_roi_dechu.gd — Prépare les gestes et le bruit du corps du Sorcier
## =============================================================================
##     godot --headless --path . -s outils/gestes_roi_dechu.gd
## À relancer après un changement de « gestes » (« couche_deg » compris) ou « bras_serres_deg » dans
## corps_sorcier.json. Chaque geste de KayKit est recopié une fois pour toutes sur le
## squelette du roi déchu (les os ont les mêmes noms, seuls les angles comptent) : pendant
## le combat, il n'y a donc qu'un squelette à animer, pas deux.

const KAYKIT := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_%s.glb"
const PAR_SECONDE := 30.0

var _fiche: Dictionary = ReglagesBossFinal.lire("corps_sorcier")
var _peau := []   # [[os, place dans cet os, poids], ...] pour chaque point gardé
var _sol := 0.0   # la hauteur de ses semelles, debout


func _init() -> void:
	_faire.call_deferred()


func _faire() -> void:
	var modele: Node3D = (load(_fiche["modele"]) as PackedScene).instantiate()
	root.add_child(modele)
	var corps: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	_relever_la_peau(modele)
	_sol = _plus_bas(corps)
	var chemin := str(modele.get_path_to(corps))
	var gestes := AnimationLibrary.new()
	for nom: String in _fiche["gestes"]:
		var ou: PackedStringArray = _fiche["gestes"][nom]["clip"].split("/")
		# « prises/x » : un geste d'une autre banque, déjà mis sur ce squelette (« prises » du fichier).
		var fichier: String = _fiche["prises"] if ou[0] == "prises" else KAYKIT % ou[0]
		gestes.add_animation(nom, _recopier(fichier, ou[1], corps, chemin, _fiche["gestes"][nom]))
	var erreur := ResourceSaver.save(gestes, _fiche["gestes_prets"], ResourceSaver.FLAG_COMPRESS)
	print("gestes : ", gestes.get_animation_list(), " -> ", error_string(erreur))
	print("bruit : ", error_string(_dessiner_le_bruit().save_png(_fiche["bruit"])))
	quit(0 if erreur == OK else 1)


func _recopier(fichier: String, clip: String, corps: Skeleton3D, chemin: String, fiche: Dictionary) -> Animation:
	var source: Node3D = (load(fichier) as PackedScene).instantiate()
	root.add_child(source)
	var pilote: Skeleton3D = source.find_children("*", "Skeleton3D", true, false)[0]
	var lecteur: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
	lecteur.play(clip)
	var copie := Animation.new()
	copie.length = lecteur.get_animation(clip).length
	copie.loop_mode = Animation.LOOP_LINEAR if fiche.get("boucle", false) else Animation.LOOP_NONE
	var bassin := corps.find_bone("hips")
	var echelle := corps.get_bone_global_rest(bassin).origin.y / pilote.get_bone_global_rest(pilote.find_bone("hips")).origin.y
	var pistes := {}
	for os in _du_haut_en_bas(corps):
		if pilote.find_bone(corps.get_bone_name(os)) >= 0 and corps.get_bone_name(os) != "root":
			pistes[os] = copie.add_track(Animation.TYPE_ROTATION_3D)
			copie.track_set_path(pistes[os], "%s:%s" % [chemin, corps.get_bone_name(os)])
	var place := copie.add_track(Animation.TYPE_POSITION_3D)
	copie.track_set_path(place, "%s:hips" % chemin)

	var couche := float(fiche.get("couche_deg", 0.0))
	var ecarts := Vector2.ZERO
	var images := ceili(copie.length * PAR_SECONDE)
	for image in images + 1:
		var temps := minf(image / PAR_SECONDE, copie.length)
		lecteur.seek(minf(temps, copie.length - 0.0001), true)
		corps.reset_bone_poses()
		var penche := Basis(Vector3.RIGHT, deg_to_rad(couche) * smoothstep(0.55, 0.75, temps / copie.length))
		for os: int in pistes:
			var de := pilote.find_bone(corps.get_bone_name(os))
			var tour := pilote.get_bone_global_pose(de).basis.orthonormalized() * pilote.get_bone_global_rest(de).basis.orthonormalized().inverse()
			var parent := corps.get_bone_global_pose(corps.get_bone_parent(os))
			if os == bassin:
				var ecart := pilote.get_bone_global_pose(de).origin - pilote.get_bone_global_rest(de).origin
				var ici := parent.affine_inverse() * (corps.get_bone_global_rest(os).origin + ecart * echelle)
				corps.set_bone_pose_position(os, ici)
			if not fiche.get("bras_libres", false):
				tour = _serrer_le_bras(corps, os, tour)
			if corps.get_bone_name(os) != "hand.r":  # son épée reste à plat
				tour = penche * tour
			var angle := (parent.basis.orthonormalized().inverse() * tour * corps.get_bone_global_rest(os).basis.orthonormalized()).get_rotation_quaternion()
			corps.set_bone_pose_rotation(os, angle)
			copie.rotation_track_insert_key(pistes[os], temps, angle)
		var bas := _plus_bas(corps) - _sol
		ecarts = Vector2(minf(ecarts.x, bas), maxf(ecarts.y, bas))
		var ou := corps.get_bone_pose_position(bassin)
		if couche > 0.0 and bas > 0.0:
			ou += corps.get_bone_global_pose(corps.get_bone_parent(bassin)).basis.inverse() * Vector3(0.0, -bas, 0.0)
		copie.position_track_insert_key(place, temps, ou)
	print("%s : son point le plus bas, de %.2f à %.2f m%s" % [clip, ecarts.x, ecarts.y, ", reposé au sol" if couche > 0.0 else ""])
	source.free()
	corps.reset_bone_poses()
	copie.optimize()
	return copie


# Quelques centaines de points de son corps, les plus écartés autour de chaque os : assez pour
# savoir où il touche le sol. Ni l'épée ni la cape.
func _relever_la_peau(modele: Node3D) -> void:
	var directions: Array[Vector3] = []
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				directions.append(Vector3(x, y, z))
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.skin == null or maille.mesh.surface_get_material(0).resource_name in ["lame", "cape"]:
			continue
		var tableaux := maille.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var os: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
		var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
		@warning_ignore("integer_division")
		var par_point := os.size() / points.size()
		var loin := {}  # [os, direction] -> [distance, point]
		for i in points.size():
			var premier := i * par_point
			for d in directions.size():
				var cle := os[premier] * 100 + d
				var distance := points[i].dot(directions[d])
				if not loin.has(cle) or distance > loin[cle][0]:
					loin[cle] = [distance, i]
		for cle: int in loin:
			var i: int = loin[cle][1]
			var point := []
			for j in range(i * par_point, (i + 1) * par_point):
				if poids[j] > 0.0:
					point.append([_os_de(maille, os[j]), maille.skin.get_bind_pose(os[j]) * points[i], poids[j]])
			_peau.append(point)


func _os_de(maille: MeshInstance3D, lien: int) -> int:
	var nom := maille.skin.get_bind_name(lien)
	return maille.skin.get_bind_bone(lien) if nom == &"" else (maille.get_node(maille.skeleton) as Skeleton3D).find_bone(nom)


func _plus_bas(corps: Skeleton3D) -> float:
	var bas := INF
	for point: Array in _peau:
		var haut := 0.0
		for part: Array in point:
			haut += (corps.get_bone_global_pose(part[0]) * part[1]).y * part[2]
		bas = minf(bas, haut)
	return bas


# Un bras qui pend est ramené vers le corps ; un bras levé ne change pas.
func _serrer_le_bras(corps: Skeleton3D, os: int, tour: Basis) -> Basis:
	var nom := corps.get_bone_name(os)
	var cote := 1.0 if nom.ends_with(".l") else -1.0
	if not nom.get_basename() in ["upperarm", "lowerarm", "hand"]:
		return tour
	var haut := corps.find_bone("upperarm" + nom.right(2))
	var de: Basis = tour if os == haut else corps.get_meta("bras_" + nom.right(1))
	if os == haut:
		corps.set_meta("bras_" + nom.right(1), tour)
	var pend := clampf(-(de * Vector3(cote, 0.0, 0.0)).y / 0.6, 0.0, 1.0)
	return Basis(Vector3.BACK, -cote * pend * deg_to_rad(float(_fiche["bras_serres_deg"]))) * tour


func _du_haut_en_bas(corps: Skeleton3D) -> Array:
	var tous := Array(corps.get_parentless_bones())
	var rang := 0
	while rang < tous.size():
		tous.append_array(Array(corps.get_bone_children(tous[rang])))
		rang += 1
	return tous


# Rouge : la distance au bord d'une cellule, là où le métal se fend. Vert : des nuages.
func _dessiner_le_bruit() -> Image:
	var cellules := FastNoiseLite.new()
	cellules.noise_type = FastNoiseLite.TYPE_CELLULAR
	cellules.frequency = 0.018
	cellules.seed = 7
	cellules.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cellules.fractal_type = FastNoiseLite.FRACTAL_NONE
	cellules.domain_warp_enabled = true
	cellules.domain_warp_amplitude = 18.0
	var nuages := FastNoiseLite.new()
	nuages.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nuages.frequency = 0.012
	nuages.seed = 7
	nuages.fractal_octaves = 4
	var a := cellules.get_seamless_image(512, 512)
	var b := nuages.get_seamless_image(512, 512)
	var image := Image.create_empty(512, 512, false, Image.FORMAT_RGB8)
	for y in 512:
		for x in 512:
			image.set_pixel(x, y, Color(a.get_pixel(x, y).r, b.get_pixel(x, y).r, 0.0))
	return image
