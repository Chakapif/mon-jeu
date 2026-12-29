extends SceneTree
## =============================================================================
## gestes_roi_dechu.gd — Prépare les gestes et le bruit du corps du Sorcier
## =============================================================================
##     godot --headless --path . -s outils/gestes_roi_dechu.gd
## À relancer après un changement de « gestes » ou « bras_serres_deg » dans
## corps_sorcier.json. Chaque geste de KayKit est recopié une fois pour toutes sur le
## squelette du roi déchu (les os ont les mêmes noms, seuls les angles comptent) : pendant
## le combat, il n'y a donc qu'un squelette à animer, pas deux.

const KAYKIT := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_%s.glb"
const PAR_SECONDE := 30.0

var _fiche: Dictionary = ReglagesBossFinal.lire("corps_sorcier")


func _init() -> void:
	_faire.call_deferred()


func _faire() -> void:
	var modele: Node3D = (load(_fiche["modele"]) as PackedScene).instantiate()
	root.add_child(modele)
	var corps: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	var chemin := str(modele.get_path_to(corps))
	var gestes := AnimationLibrary.new()
	for nom: String in _fiche["gestes"]:
		var ou: PackedStringArray = _fiche["gestes"][nom]["clip"].split("/")
		gestes.add_animation(nom, _recopier(KAYKIT % ou[0], ou[1], corps, chemin, _fiche["gestes"][nom].get("boucle", false)))
	var erreur := ResourceSaver.save(gestes, _fiche["gestes_prets"], ResourceSaver.FLAG_COMPRESS)
	print("gestes : ", gestes.get_animation_list(), " -> ", error_string(erreur))
	print("bruit : ", error_string(_dessiner_le_bruit().save_png(_fiche["bruit"])))
	quit(0 if erreur == OK else 1)


func _recopier(fichier: String, clip: String, corps: Skeleton3D, chemin: String, boucle: bool) -> Animation:
	var source: Node3D = (load(fichier) as PackedScene).instantiate()
	root.add_child(source)
	var pilote: Skeleton3D = source.find_children("*", "Skeleton3D", true, false)[0]
	var lecteur: AnimationPlayer = source.find_children("*", "AnimationPlayer", true, false)[0]
	lecteur.play(clip)
	var copie := Animation.new()
	copie.length = lecteur.get_animation(clip).length
	copie.loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
	var bassin := corps.find_bone("hips")
	var echelle := corps.get_bone_global_rest(bassin).origin.y / pilote.get_bone_global_rest(pilote.find_bone("hips")).origin.y
	var pistes := {}
	for os in _du_haut_en_bas(corps):
		if pilote.find_bone(corps.get_bone_name(os)) >= 0 and corps.get_bone_name(os) != "root":
			pistes[os] = copie.add_track(Animation.TYPE_ROTATION_3D)
			copie.track_set_path(pistes[os], "%s:%s" % [chemin, corps.get_bone_name(os)])
	var place := copie.add_track(Animation.TYPE_POSITION_3D)
	copie.track_set_path(place, "%s:hips" % chemin)

	var images := ceili(copie.length * PAR_SECONDE)
	for image in images + 1:
		var temps := minf(image / PAR_SECONDE, copie.length)
		lecteur.seek(minf(temps, copie.length - 0.0001), true)
		corps.reset_bone_poses()
		for os: int in pistes:
			var de := pilote.find_bone(corps.get_bone_name(os))
			var tour := pilote.get_bone_global_pose(de).basis.orthonormalized() * pilote.get_bone_global_rest(de).basis.orthonormalized().inverse()
			var parent := corps.get_bone_global_pose(corps.get_bone_parent(os))
			if os == bassin:
				var ecart := pilote.get_bone_global_pose(de).origin - pilote.get_bone_global_rest(de).origin
				var ici := parent.affine_inverse() * (corps.get_bone_global_rest(os).origin + ecart * echelle)
				corps.set_bone_pose_position(os, ici)
				copie.position_track_insert_key(place, temps, ici)
			tour = _serrer_le_bras(corps, os, tour)
			var angle := (parent.basis.orthonormalized().inverse() * tour * corps.get_bone_global_rest(os).basis.orthonormalized()).get_rotation_quaternion()
			corps.set_bone_pose_rotation(os, angle)
			copie.rotation_track_insert_key(pistes[os], temps, angle)
	source.free()
	corps.reset_bone_poses()
	copie.optimize()
	return copie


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
