extends SceneTree
## =============================================================================
## recopier_gestes.gd — Donne les gestes de KayKit à un corps qui n'en a pas
## =============================================================================
##     godot --headless --path . -s outils/recopier_gestes.gd -- scripts/bdd/data/lieux_vivants/corps_duelliste.json
## À relancer après un changement de « gestes » ou de « bras_serres_deg » dans ce fichier.
## Le modèle doit avoir les os de KayKit (mêmes noms) ; ses proportions sont libres. Chaque
## geste est recopié une fois pour toutes dans « gestes_prets » : en jeu, il n'y a qu'un
## squelette à animer. Dit aussi à quelle part du geste la main droite va le plus vite :
## c'est là que l'arme frappe (« impact »).

const KAYKIT := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_%s.glb"
const PAR_SECONDE := 30.0
const MAIN := "hand.r"

var _fiche := {}


func _init() -> void:
	_faire.call_deferred()


func _faire() -> void:
	_fiche = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var modele: Node3D = (load(_fiche["modele"]) as PackedScene).instantiate()
	root.add_child(modele)
	var corps: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	var chemin := str(modele.get_path_to(corps))
	var gestes := AnimationLibrary.new()
	for nom: String in _fiche["gestes"]:
		var fiche: Dictionary = _fiche["gestes"][nom]
		var ou: PackedStringArray = fiche["clip"].split("/")
		gestes.add_animation(nom, _recopier(KAYKIT % ou[0], ou[1], corps, chemin, fiche.get("boucle", false), nom))
	var erreur := ResourceSaver.save(gestes, _fiche["gestes_prets"], ResourceSaver.FLAG_COMPRESS)
	print("gestes : ", gestes.get_animation_list(), " -> ", error_string(erreur))
	quit(0 if erreur == OK else 1)


func _recopier(fichier: String, clip: String, corps: Skeleton3D, chemin: String, boucle: bool, nom: String) -> Animation:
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
	var depart := Vector3.ZERO  # certains clips commencent un pas à côté : le corps resterait décalé du coup
	for os in _du_haut_en_bas(corps):
		if pilote.find_bone(corps.get_bone_name(os)) >= 0 and corps.get_bone_name(os) != "root":
			pistes[os] = copie.add_track(Animation.TYPE_ROTATION_3D)
			copie.track_set_path(pistes[os], "%s:%s" % [chemin, corps.get_bone_name(os)])
	var place := copie.add_track(Animation.TYPE_POSITION_3D)
	copie.track_set_path(place, "%s:hips" % chemin)

	var main := corps.find_bone(MAIN)
	var bout_avant := Vector3.ZERO
	var plus_vite := [0.0, 0.0]
	var plus_haut := [-INF, 0.0]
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
				if image == 0:
					depart = ecart * Vector3(1, 0, 1)
				ecart -= depart
				var ici := parent.affine_inverse() * (corps.get_bone_global_rest(os).origin + ecart * echelle)
				corps.set_bone_pose_position(os, ici)
				copie.position_track_insert_key(place, temps, ici)
			tour = _serrer_le_bras(corps, os, tour)
			var angle := (parent.basis.orthonormalized().inverse() * tour * corps.get_bone_global_rest(os).basis.orthonormalized()).get_rotation_quaternion()
			corps.set_bone_pose_rotation(os, angle)
			copie.rotation_track_insert_key(pistes[os], temps, angle)
		# La pointe d'une épée d'un mètre, tenue devant lui au repos.
		var bout := corps.get_bone_global_pose(main) * (corps.get_bone_global_rest(main).affine_inverse()
			* (corps.get_bone_global_rest(main).origin + Vector3(0.0, 0.0, 1.0)))
		if image > 0 and bout.distance_to(bout_avant) > plus_vite[0]:
			plus_vite = [bout.distance_to(bout_avant), temps]
		if bout.y > plus_haut[0]:
			plus_haut = [bout.y, temps]
		bout_avant = bout
	print("%-12s %-34s %.2f s ; au plus vite à %.2f (%.0f m/s), au plus haut à %.2f" % [nom, clip, copie.length,
		plus_vite[1] / copie.length, plus_vite[0] * PAR_SECONDE, plus_haut[1] / copie.length])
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
