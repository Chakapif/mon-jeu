extends SceneTree
## Charge chaque personnage des mines et contrôle ses gestes, os par os. Sans fenêtre :
## godot --headless --path . -s res://outils/mines_personnages/verifier.gd [-- nom ...]
## Écrit aussi ce que pèse une foule de 72 : triangles, os, matières.

const DOSSIER := "res://assets/mines/personnages/"
const FOULE := 72
const PAS := 0.1         # s, entre deux poses regardées
const BOUGE_M := 0.02    # un geste où aucun os ne bouge plus que ça est un geste vide
const SOL_M := 0.03      # les pieds : ni plus bas, ni plus haut, au moins une fois par geste
const SOL_PART := 0.015  # et pour un géant, cette part de sa taille
## Ce que le jeu cherche dans chacun.
const ATTENDUS := {
	"gobelin": ["Idle", "Walk", "Run", "Attack", "Attack2", "HitRecieve", "Death", "Jump", "SeRelever"],
	"gobelin_chamane": ["Idle", "Walk", "Run", "Attack", "HitRecieve", "Death", "Jump", "SeRelever"],
	"gobelin_archer": ["Idle", "Walk", "Run", "Attack", "HitRecieve", "Death", "Jump"],
	"troll_a_la_masse": ["Idle", "Walk", "Run", "Attack", "Attack_balaye", "HitRecieve", "Death"],
	"vieux_troll": ["Idle", "Walk", "Run", "Attack", "HitRecieve", "Death", "charge", "sonne"],
	"demon_des_profondeurs": ["Repos", "Marche", "Ecrase", "Touche", "Mort", "Surgit", "Rage", "Menace", "SautAvant", "SautArriere", "GrandSaut",
		"GrandSautArriere", "EsquiveGauche", "DemiTour"],
	"roi_nain": ["Idle", "Walk", "Attack", "Parler", "Death"],
}
const OS_ATTENDUS := {
	"gobelin": ["Head_end", "Arme"], "gobelin_chamane": ["Head_end", "Arme"], "gobelin_archer": ["Head_end", "Arme"],
	"troll_a_la_masse": ["Head_end", "Head", "Body"], "vieux_troll": ["Head_end", "Head", "Body"], "roi_nain": ["Head_end"],
	"demon_des_profondeurs": ["Head_end", "Epee", "Fouet", "Aile_G", "Aile_D"],
}

var _ratees := 0


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	var voulus := OS.get_cmdline_user_args()
	for nom: String in ATTENDUS:
		if (voulus.is_empty() or nom in voulus) and _bon(ResourceLoader.exists(DOSSIER + nom + ".glb"), "%s existe" % nom):
			_personnage(nom)
	print("%s : %d ratée(s)" % ["REUSSI" if _ratees == 0 else "ECHEC", _ratees])
	quit(1 if _ratees > 0 else 0)


func _bon(bon: bool, quoi: String) -> bool:
	if not bon:
		_ratees += 1
		print("  [ECHEC] ", quoi)
	return bon


func _personnage(nom: String) -> void:
	var modele: Node3D = load(DOSSIER + nom + ".glb").instantiate()
	root.add_child(modele)
	var os: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var triangles := 0
	var matieres := 0
	var mailles: Array = modele.find_children("*", "MeshInstance3D", true, false)
	for maille: MeshInstance3D in mailles:
		for s in maille.mesh.get_surface_count():
			triangles += maille.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
			matieres += 1
			var matiere := maille.mesh.surface_get_material(s) as BaseMaterial3D
			_bon(matiere != null and (matiere.albedo_texture != null or matiere.albedo_color != Color.WHITE), "%s : la matière %d a son image ou sa couleur" % [nom, s])
	print("%s : %d triangles, %d os, %d matière(s), crâne à %.2f m | foule de %d : %d triangles, %d os, %d appels de dessin sans les ombres" % [nom, triangles,
		os.get_bone_count(), matieres, os.get_bone_global_rest(os.find_bone("Head_end")).origin.y, FOULE, triangles * FOULE, os.get_bone_count() * FOULE, matieres * FOULE])
	for attendu: String in OS_ATTENDUS[nom]:
		_bon(os.find_bone(attendu) >= 0, "%s a l'os %s" % [nom, attendu])
	for geste: String in ATTENDUS[nom]:
		_bon(lecteur.has_animation(geste), "%s sait faire %s" % [nom, geste])
	for geste in lecteur.get_animation_list():
		_geste(nom, lecteur, os, mailles[0], geste)
	modele.queue_free()


func _geste(nom: String, lecteur: AnimationPlayer, os: Skeleton3D, maille: MeshInstance3D, geste: String) -> void:
	var animation := lecteur.get_animation(geste)
	# Chaque piste mène à un os du modèle, et ses rotations sont de vraies rotations.
	for piste in animation.get_track_count():
		var chemin := animation.track_get_path(piste)
		_bon(os.find_bone(chemin.get_concatenated_subnames()) >= 0, "%s, %s : la piste %s mène à un os" % [nom, geste, chemin])
	var mini := []
	var maxi := []
	var bas := []
	var points := _points(maille)
	var pas := maxi(int(ceil(animation.length / PAS)), 2)
	lecteur.play(geste)
	for i in pas + 1:
		lecteur.seek(minf(animation.length * i / pas, animation.length - 0.0001), true)
		var poses := []
		for k in os.get_bone_count():
			var ou := os.get_bone_global_pose(k)
			_bon(ou.is_finite() and absf(ou.basis.determinant() - 1.0) < 0.05, "%s, %s : l'os %s n'est pas étiré" % [nom, geste, os.get_bone_name(k)])
			poses.append(ou.origin)
		if mini.is_empty():
			mini = poses.duplicate()
			maxi = poses.duplicate()
		for k in poses.size():
			mini[k] = mini[k].min(poses[k])
			maxi[k] = maxi[k].max(poses[k])
		bas.append(_plus_bas(maille, os, points))
	var bougent := 0
	var plus := 0.0
	for k in mini.size():
		var course: float = (maxi[k] - mini[k]).length()
		plus = maxf(plus, course)
		if course > BOUGE_M:
			bougent += 1
	_bon(plus > BOUGE_M, "%s, %s : rien ne bouge" % [nom, geste])
	var taille := os.get_bone_global_rest(os.find_bone("Head_end")).origin.y
	_bon(absf(bas.min()) < maxf(SOL_M, taille * SOL_PART) or geste == "Surgit", "%s, %s : le plus bas est à %.3f m" % [nom, geste, bas.min()])
	print("  %-14s %.2f s%s, %d os sur %d bougent, jusqu'à %.2f m, plus bas point de %.3f à %.3f m" % [geste, animation.length,
		" en boucle" if animation.loop_mode == Animation.LOOP_LINEAR else "", bougent, mini.size(), plus, bas.min(), bas.max()])


# --- La peau, posée à la main : le point le plus bas, sans ce qu'il tient -------------------------

func _points(maille: MeshInstance3D) -> Array:
	var tableaux := maille.mesh.surface_get_arrays(0)
	var liens: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
	var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
	var places: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var par := liens.size() / places.size()
	var sortie := []
	for i in places.size():
		var siens := []
		for k in par:
			if poids[i * par + k] > 0.0:
				var lien := liens[i * par + k]
				if String(maille.skin.get_bind_name(lien)) in ["Arme", "Bouclier"]:
					siens.clear()
					break
				siens.append([lien, poids[i * par + k]])
		if not siens.is_empty():
			sortie.append([places[i], siens])
	return sortie


func _plus_bas(maille: MeshInstance3D, os: Skeleton3D, points: Array) -> float:
	var matrices := []
	for lien in maille.skin.get_bind_count():
		matrices.append(os.get_bone_global_pose(os.find_bone(maille.skin.get_bind_name(lien))) * maille.skin.get_bind_pose(lien))
	var bas := INF
	for point: Array in points:
		var y := 0.0
		for lien: Array in point[1]:
			y += (matrices[lien[0]] * point[0]).y * lien[1]
		bas = minf(bas, y)
	return bas
