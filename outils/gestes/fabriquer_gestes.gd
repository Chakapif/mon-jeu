extends SceneTree
## =============================================================================
## fabriquer_gestes.gd — Fabrique les gestes réalistes des humanoïdes
## =============================================================================
##     godot --headless --path . -s outils/gestes/fabriquer_gestes.gd [-- --mesures fichier.json]
## À relancer après un changement de recettes.json. Lit les prises de banque/
## (crédits : assets/CREDITS.md), les recopie sur le squelette commun « Rig_Medium », et
## range le tout dans une seule bibliothèque, lue par scripts/animations_kaykit.gd.
## Le calcul est celui du reciblage de Godot, écrit ici : RetargetModifier3D recopie une
## pose par image affichée, il en faudrait dix mille. En jeu, c'est bien lui qui habille
## le héros (heros_visible.gd).
##
## Un geste garde le NOM, la DURÉE et l'INSTANT DU COUP de celui qu'il remplace : rien
## d'autre dans le jeu n'a à le savoir. « reperes » dit quel instant de la prise tombe à
## quel instant du geste. Une course, elle, est étirée jusqu'à ce que le pied posé aille
## à la vitesse déclarée dans « allures » (animations.json) : il ne glisse donc pas.

const RECETTES := "res://outils/gestes/recettes.json"
const PRISES := "res://banque/"
const PILOTE := "res://assets/kaykit/adventurers/Characters/gltf/Knight.glb"
const GestesRealistes := preload("res://scripts/gestes_realistes.gd")
const PAR_SECONDE := 60.0
const JAMBES := ["hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
## Un pied est posé tant qu'il est à moins de cette hauteur de son point le plus bas (m).
const PIED_POSE := 0.03

var _recettes: Dictionary
var _os: Dictionary          # famille de prises -> {os de la prise: os du jeu}
var _sources := {}           # chemin -> {squelette, animation}
var _pilote: Skeleton3D
var _visible: Skeleton3D     # le corps que l'on voit : c'est sur lui qu'on mesure les pieds
var _echelle_visible := 1.0
var _mesures := {}


func _initialize() -> void:
	_faire.call_deferred()


func _faire() -> void:
	_recettes = JSON.parse_string(FileAccess.get_file_as_string(RECETTES))
	_os = _recettes["os"]
	var allures: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://scripts/bdd/data/animations.json"))["allures"]
	var corps: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://scripts/bdd/data/heros.json"))["rodeur"]
	_echelle_visible = corps["echelle"]
	_pilote = _squelette_de(PILOTE)
	_visible = _squelette_de(corps["modele"])
	# Hors de l'arbre, un Skeleton3D garde ses places de repos quoi qu'on lui demande.
	root.add_child(_pilote)
	root.add_child(_visible)
	var gestes := AnimationLibrary.new()
	for nom: String in _recettes["gestes"]:
		var recette: Dictionary = _recettes["gestes"][nom]
		gestes.add_animation(nom, _fabriquer(nom, recette, float(allures.get(nom.trim_prefix("Mort_"), 0.0))))
	# Pour un autre corps (gestes_realistes.gd) : le repos de ce squelette, et la longueur de
	# jambe (m) pour laquelle les courses sont réglées.
	var repos := {}
	for i in _pilote.get_bone_count():
		repos[_pilote.get_bone_name(i)] = _pilote.get_bone_global_rest(i)
	gestes.set_meta("repos", repos)
	gestes.set_meta("jambe", GestesRealistes.jambe(_visible) * _echelle_visible)
	var sortie: String = _recettes["sortie"]
	DirAccess.make_dir_recursive_absolute(sortie.get_base_dir())
	var erreur := ResourceSaver.save(gestes, sortie, ResourceSaver.FLAG_COMPRESS)
	print("%d gestes -> %s : %s" % [gestes.get_animation_list().size(), sortie, error_string(erreur)])
	var options := OS.get_cmdline_user_args()
	if options.size() == 2 and options[0] == "--mesures":
		DirAccess.make_dir_recursive_absolute(options[1].get_base_dir())
		FileAccess.open(options[1], FileAccess.WRITE).store_string(JSON.stringify(_mesures))
	quit(0 if erreur == OK else 1)


func _squelette_de(modele: String) -> Skeleton3D:
	var scene := (load(modele) as PackedScene).instantiate()
	var squelette: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	_detacher(squelette)
	scene.free()
	return squelette


static func _detacher(squelette: Skeleton3D) -> void:
	squelette.owner = null
	squelette.get_parent().remove_child(squelette)
	for enfant in squelette.get_children():
		enfant.free()


# --- Les prises ----------------------------------------------------------------

# Une prise : son squelette, os renommés comme dans le jeu, et une seule animation.
func _prise(fichier: String) -> Dictionary:
	if _sources.has(fichier):
		return _sources[fichier]
	var prise := _lire_bvh(fichier) if fichier.ends_with(".bvh") else _lire_glb(fichier)
	_sources[fichier] = prise
	return prise


func _lire_glb(fichier: String) -> Dictionary:
	var famille := fichier.get_slice("/", 0)
	var scene := _ouvrir_glb(fichier)
	var lecteur: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var animation := lecteur.get_animation(lecteur.get_animation_list()[0]).duplicate(true) as Animation
	scene.free()
	# Le repos (bras en croix) vient du modèle : celui d'un clip est sa première image.
	var modele := _ouvrir_glb(String(_recettes["modeles"][famille]))
	var squelette: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	_detacher(squelette)
	modele.free()
	root.add_child(squelette)
	return {"squelette": squelette, "animation": animation, "noms": _renommer(squelette, _os[famille])}


static func _ouvrir_glb(fichier: String) -> Node:
	var document := GLTFDocument.new()
	var etat := GLTFState.new()
	document.append_from_file(ProjectSettings.globalize_path(PRISES + fichier), etat)
	return document.generate_scene(etat, PAR_SECONDE)


# Renvoie {ancien nom: numéro de l'os}, pour lire les pistes de l'animation.
static func _renommer(squelette: Skeleton3D, os: Dictionary) -> Dictionary:
	var noms := {}
	for i in squelette.get_bone_count():
		noms[squelette.get_bone_name(i)] = i
	for ancien: String in os:
		squelette.set_bone_name(squelette.find_bone(ancien), os[ancien])
	return noms


# Une capture au format BVH. Son repos n'a pas de sens anatomique : on le remplace par la
# pose « debout » d'une autre prise du même acteur, bras relevés en croix.
func _lire_bvh(fichier: String) -> Dictionary:
	var famille := fichier.get_slice("/", 0)
	var debout := _dechiffrer_bvh(String(_recettes["debout"][fichier.get_file()]))
	var prise := _dechiffrer_bvh(fichier)
	var squelette: Skeleton3D = prise["squelette"]
	var noms := _renommer(squelette, _os[famille])
	var calme: Skeleton3D = debout["squelette"]
	_poser(calme, debout["animation"], debout["noms"], 0.0)
	var face := Basis(Vector3.UP, -_cap(calme, debout["noms"], _os[famille]))
	var repos := {}
	for i in calme.get_bone_count():
		var place := calme.get_bone_global_pose(i)
		repos[i] = Transform3D(face * place.basis.orthonormalized(), face * place.origin)
	for cote: String in ["l", "r"]:
		var suite := []
		for ancien: String in _os[famille]:
			if _os[famille][ancien] in ["upperarm." + cote, "lowerarm." + cote, "hand." + cote]:
				suite.append(debout["noms"][ancien])
		for rang in suite.size():
			var os: int = suite[rang]
			var bout: int = suite[mini(rang + 1, suite.size() - 1)]
			var debut: int = suite[mini(rang, suite.size() - 2)]
			var sens: Vector3 = (repos[bout].origin - repos[debut].origin).normalized()
			repos[os].basis = Basis(Quaternion(sens, Vector3.RIGHT if cote == "l" else Vector3.LEFT)) * repos[os].basis
	for i in squelette.get_bone_count():
		var parent := squelette.get_bone_parent(i)
		var ici: Transform3D = repos[i]
		if parent >= 0:
			var socle: Transform3D = repos[parent]
			ici = Transform3D(socle.basis.inverse() * ici.basis, squelette.get_bone_rest(i).origin)
		else:
			ici.origin = Vector3(0.0, ici.origin.y, 0.0)
		squelette.set_bone_rest(i, ici)
	prise["noms"] = noms
	_tourner_la_prise(prise, famille)
	return prise


# L'acteur traversait la salle en biais : la prise entière est tournée face à +Z.
func _tourner_la_prise(prise: Dictionary, famille: String) -> void:
	var squelette: Skeleton3D = prise["squelette"]
	var animation: Animation = prise["animation"]
	var face := Vector2.ZERO
	var images := roundi(animation.length * PAR_SECONDE)
	for image in images + 1:
		_poser(squelette, animation, prise["noms"], image / PAR_SECONDE)
		face += Vector2.from_angle(_cap(squelette, prise["noms"], _os[famille]))
	var tour := Quaternion(Vector3.UP, -face.angle())
	var racine := NodePath("S:" + String(prise["noms"].find_key(0)))
	for genre: int in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
		var piste := animation.find_track(racine, genre)
		for cle in animation.track_get_key_count(piste):
			animation.track_set_key_value(piste, cle, tour * animation.track_get_key_value(piste, cle))


# Vers où regarde le bassin (radians, 0 : vers +Z), d'après les deux hanches.
static func _cap(squelette: Skeleton3D, noms: Dictionary, os: Dictionary) -> float:
	var hanches := {}
	for ancien: String in os:
		hanches[os[ancien]] = noms[ancien]
	var travers := squelette.get_bone_global_pose(hanches["upperleg.l"]).origin \
		- squelette.get_bone_global_pose(hanches["upperleg.r"]).origin
	return atan2(-travers.z, travers.x)


func _dechiffrer_bvh(fichier: String) -> Dictionary:
	var lignes := FileAccess.get_file_as_string(PRISES + fichier).replace("\t", " ").split("\n")
	var taille: float = _recettes["metres_bvh"]
	var squelette := Skeleton3D.new()
	var animation := Animation.new()
	var noms := {}
	var canaux := []   # [os, liste des canaux]
	var pile := []
	var dernier := -1
	var rang := 0
	while not lignes[rang].begins_with("MOTION"):
		var mots := lignes[rang].strip_edges().split(" ", false)
		rang += 1
		if mots.is_empty():
			continue
		match mots[0]:
			"ROOT", "JOINT":
				dernier = squelette.add_bone(mots[1])
				noms[mots[1]] = dernier
				if not pile.is_empty():
					squelette.set_bone_parent(dernier, pile[-1])
			"End":
				dernier = -1
			"{":
				pile.append(dernier)
			"}":
				pile.pop_back()
			"OFFSET":
				if pile[-1] >= 0:
					squelette.set_bone_rest(pile[-1], Transform3D(Basis.IDENTITY,
						Vector3(float(mots[1]), float(mots[2]), float(mots[3])) * taille))
			"CHANNELS":
				canaux.append([pile[-1], mots.slice(2)])
	var images := int(lignes[rang + 1].get_slice(":", 1))
	var pas := float(lignes[rang + 2].get_slice(":", 1))
	animation.length = (images - 1) * pas
	var pistes := {}
	for canal: Array in canaux:
		var os := squelette.get_bone_name(canal[0])
		pistes[canal[0]] = [animation.add_track(Animation.TYPE_POSITION_3D), animation.add_track(Animation.TYPE_ROTATION_3D)]
		for piste: int in pistes[canal[0]]:
			animation.track_set_path(piste, NodePath("S:" + os))
	for image in images:
		var valeurs := lignes[rang + 3 + image].strip_edges().split_floats(" ", false)
		var ici := 0
		for canal: Array in canaux:
			var place := squelette.get_bone_rest(canal[0]).origin
			var tour := Basis.IDENTITY
			for nom: String in canal[1]:
				var axe := "XYZ".find(nom[0])
				if nom.ends_with("position"):
					place[axe] = valeurs[ici] * taille
				else:
					tour = tour * Basis([Vector3.RIGHT, Vector3.UP, Vector3.BACK][axe], deg_to_rad(valeurs[ici]))
				ici += 1
			animation.position_track_insert_key(pistes[canal[0]][0], image * pas, place)
			animation.rotation_track_insert_key(pistes[canal[0]][1], image * pas, tour.get_rotation_quaternion())
	root.add_child(squelette)
	return {"squelette": squelette, "animation": animation, "noms": noms}


# Met le squelette dans la pose de l'instant [param t] de l'animation.
static func _poser(squelette: Skeleton3D, animation: Animation, noms: Dictionary, t: float) -> void:
	squelette.reset_bone_poses()
	for piste in animation.get_track_count():
		var os: int = noms.get(String(animation.track_get_path(piste).get_concatenated_subnames()), -1)
		if os < 0:
			continue
		match animation.track_get_type(piste):
			Animation.TYPE_ROTATION_3D:
				squelette.set_bone_pose_rotation(os, animation.rotation_track_interpolate(piste, t))
			Animation.TYPE_POSITION_3D:
				squelette.set_bone_pose_position(os, animation.position_track_interpolate(piste, t))


# --- D'une prise à une suite de poses --------------------------------------------

# Une pose : {"tours": {os du pilote: angle}, "bassin": place, "bas": point le plus bas}.
# Les places sont en mètres, sur le corps que l'on voit.
func _poses(prise: Dictionary, instants: PackedFloat64Array) -> Array:
	var source: Skeleton3D = prise["squelette"]
	var communs := GestesRealistes.du_haut_en_bas(_pilote).filter(func(i: int) -> bool:
		return _pilote.get_bone_parent(i) >= 0 and source.find_bone(_pilote.get_bone_name(i)) >= 0)
	_pilote.reset_bone_poses()

	var bassin := source.find_bone("hips")
	var repos := source.get_bone_global_rest(bassin).origin
	var taille := GestesRealistes.jambe(_visible) * _echelle_visible / GestesRealistes.jambe(source)
	var appuis := []
	for os: String in _recettes["appuis"]:
		var i := source.find_bone(os)
		appuis.append([i, minf(source.get_bone_global_rest(i).origin.y, float(_recettes["appuis"][os]))])
	var poses := []
	for t in instants:
		_poser(source, prise["animation"], prise["noms"], t)
		# Le même tour que l'os de la prise depuis son repos, dans l'espace du squelette :
		# les deux repos ont les bras en croix.
		var tours := {}
		for i: int in communs:
			var os := _pilote.get_bone_name(i)
			var modele := source.find_bone(os)
			var voulu := GestesRealistes.angle(source.get_bone_global_pose(modele)) \
				* GestesRealistes.angle(source.get_bone_global_rest(modele)).inverse() \
				* GestesRealistes.angle(_pilote.get_bone_global_rest(i))
			var socle := GestesRealistes.angle(_pilote.get_bone_global_pose(_pilote.get_bone_parent(i)))
			tours[os] = (socle.inverse() * voulu).normalized()
			_pilote.set_bone_pose_rotation(i, tours[os])
		var bas := INF
		for appui: Array in appuis:
			bas = minf(bas, source.get_bone_global_pose(appui[0]).origin.y - float(appui[1]))
		var place := source.get_bone_global_pose(bassin).origin
		poses.append({"tours": tours, "bassin": Vector3(place.x - repos.x, place.y, place.z - repos.z) * taille,
			"bas": bas * taille})
	return poses


static func _melanger(a: Dictionary, b: Dictionary, part: float) -> Dictionary:
	var tours := {}
	for os: String in a["tours"]:
		tours[os] = (a["tours"][os] as Quaternion).slerp(b["tours"].get(os, a["tours"][os]), part)
	return {"tours": tours, "bassin": (a["bassin"] as Vector3).lerp(b["bassin"], part),
		"bas": lerpf(a["bas"], b["bas"], part)}


# --- Un geste --------------------------------------------------------------------

func _fabriquer(nom: String, recette: Dictionary, allure: float) -> Animation:
	var poses: Array = _course(nom, recette, allure) if recette.has("cycle") else _geste(recette)
	var boucle: bool = recette.get("boucle", false)
	if recette.get("a_l_envers", false):
		poses.reverse()
	if recette.has("mele"):
		_meler(poses, recette["mele"])
	if recette.has("leve_la_tete"):
		var tour := Quaternion(Vector3.LEFT, deg_to_rad(float(recette["leve_la_tete"])))
		for pose: Dictionary in poses:
			pose["tours"]["head"] = tour * (pose["tours"]["head"] as Quaternion)
	_corriger(poses, recette)
	_retenir_sur_place(poses, recette)
	for pose: Dictionary in poses:
		if recette.get("au_sol", false):
			pose["bas"] = 0.0
	var animation := _ecrire(poses, boucle)
	if recette.has("cycle"):
		animation.set_meta("course", true)
	if recette.has("rouler"):
		var piste := animation.find_track(NodePath("Skeleton3D:handslot.r"), Animation.TYPE_ROTATION_3D)
		animation.track_set_key_value(piste, 0, animation.track_get_key_value(piste, 0)
			* Quaternion(Vector3.UP, deg_to_rad(float(recette["rouler"]))))
	if recette.has("arme_comme"):
		_tenir_comme(animation, recette["arme_comme"]["os"], recette["arme_comme"]["geste"])
	_mesurer(nom, animation, allure)
	return animation


# Les prises d'un geste se suivent et se fondent l'une dans l'autre là où leurs repères
# se recouvrent.
func _geste(recette: Dictionary) -> Array:
	var nombre := roundi(float(recette["duree"]) * PAR_SECONDE) + 1
	var poses := []
	for morceau: Dictionary in recette["prises"]:
		var reperes: Array = morceau["reperes"]
		var debut: float = reperes[0][0]
		var fin: float = reperes[-1][0]
		var instants := PackedFloat64Array()
		var rangs := []
		for i in nombre:
			var t := minf(i / PAR_SECONDE, float(recette["duree"]))
			if t >= debut - 0.0001 and t <= fin + 0.0001:
				instants.append(_deformer(reperes, t))
				rangs.append(i)
		var suite: Array = _poses(_prise(morceau["prise"]), instants)
		var recouvre := poses.size() - int(rangs[0])
		for k in rangs.size():
			if rangs[k] < poses.size():
				poses[rangs[k]] = _melanger(poses[rangs[k]], suite[k], smoothstep(0.0, 1.0, (k + 1.0) / (recouvre + 1.0)))
			else:
				poses.append(suite[k])
	assert(poses.size() == nombre)
	if recette.get("boucle", false) and recette.has("raccord"):
		_raccorder(poses, roundi(float(recette["raccord"]) * PAR_SECONDE))
	return poses


# Une seconde prise, étalée sur tout le geste et mêlée à la première : le dos voûté d'un
# mort sur les jambes d'un coureur (« haut »), ou un corps entier entre deux postures.
func _meler(poses: Array, mele: Dictionary) -> void:
	var cycle: Array = mele["cycle"]
	var instants := PackedFloat64Array()
	for i in poses.size():
		instants.append(lerpf(cycle[0], cycle[1], i / (poses.size() - 1.0)))
	var autres := _poses(_prise(mele["prise"]), instants)
	for i in poses.size():
		var pose := _melanger(poses[i], autres[i], float(mele["part"]))
		if mele.get("haut", false):
			pose["bassin"] = poses[i]["bassin"]
			pose["bas"] = poses[i]["bas"]
			for os: String in JAMBES:
				pose["tours"][os] = poses[i]["tours"][os]
		poses[i] = pose


# Ce que la prise fait bien, mais pas pour un héros qui court ou qui tient une hache :
# « jambes » : voir _changer_de_jambes ;
# « tourne » : le corps entier, si l'acteur se tenait un peu de biais (degrés, vers sa gauche) ;
# « buste » : tout ce qui est au-dessus du bassin, [instant du geste, degrés] ; « penche » : pareil, en avant ;
# « baisse_les_bras » : les deux bras ensemble, donc l'arme qu'ils tiennent (degrés) ;
# « dos », « allonge » : voir _arrondir_le_dos et _tendre_le_bras ;
# « poignet » : l'arme bascule vers l'avant, [instant du geste, degrés].
func _corriger(poses: Array, recette: Dictionary) -> void:
	if recette.has("jambes"):
		_changer_de_jambes(poses, recette)
	for i in poses.size():
		var pose: Dictionary = poses[i]
		if recette.has("tourne"):
			var tour := Quaternion(Vector3.UP, deg_to_rad(float(recette["tourne"])))
			_tourner_l_os(pose, "hips", tour)
			pose["bassin"] = tour * (pose["bassin"] as Vector3)
		if recette.has("buste"):
			_tourner_l_os(pose, "spine", Quaternion(Vector3.UP, deg_to_rad(_au_repere(recette["buste"], i))))
		if recette.has("penche"):
			_tourner_l_os(pose, "spine", Quaternion(Vector3.RIGHT, deg_to_rad(_au_repere(recette["penche"], i))))
		if recette.has("baisse_les_bras"):
			for os in ["upperarm.l", "upperarm.r"]:
				_tourner_l_os(pose, os, Quaternion(Vector3.RIGHT, deg_to_rad(float(recette["baisse_les_bras"]))))
		if recette.has("dos"):
			_arrondir_le_dos(pose, float(recette["dos"]))
		if recette.has("allonge"):
			var allonge: Dictionary = recette["allonge"]
			var vers: Array = allonge["vers"]
			_tendre_le_bras(pose, Vector3(vers[0], vers[1], vers[2]).normalized(), _au_repere(allonge["reperes"], i))
		if recette.has("poignet"):
			_tourner_l_os(pose, "hand.r", Quaternion(Vector3.RIGHT, deg_to_rad(_au_repere(recette["poignet"], i))))


# Le bassin et les jambes d'autres prises : les appuis d'une fente sous un buste qui regarde
# l'ennemi. Tout ce qui est au-dessus du bassin garde son orientation.
func _changer_de_jambes(poses: Array, recette: Dictionary) -> void:
	var autres := _geste((recette["jambes"] as Dictionary).merged({"duree": recette["duree"]}))
	for i in poses.size():
		var pose: Dictionary = poses[i]
		var avant := _socle(pose, "spine")
		pose["bassin"] = autres[i]["bassin"]
		pose["bas"] = autres[i]["bas"]
		for os: String in JAMBES:
			pose["tours"][os] = autres[i]["tours"][os]
		pose["tours"]["spine"] = (_socle(pose, "spine").inverse() * avant * (pose["tours"]["spine"] as Quaternion)).normalized()


# La valeur de [param reperes] à l'image [param i] ; avant le premier et après le dernier, elle ne bouge plus.
static func _au_repere(reperes: Array, i: int) -> float:
	return _deformer(reperes, clampf(i / PAR_SECONDE, reperes[0][0], reperes[-1][0]))


# Dans certaines prises tout le dos plie à la poitrine. La taille en prend [param part] ;
# la poitrine, la tête et les bras gardent leur orientation.
func _arrondir_le_dos(pose: Dictionary, part: float) -> void:
	var bassin := _tour_depuis_le_repos(pose, "hips")
	var tour := bassin.slerp(_tour_depuis_le_repos(pose, "chest"), part) * _tour_depuis_le_repos(pose, "spine").inverse()
	_tourner_l_os(pose, "spine", tour)
	_tourner_l_os(pose, "chest", tour.inverse())


# Le bras droit se tend [param vers] une direction, de [param part] : 0 ne change rien, 1 le tend tout à fait.
# La main garde son orientation, donc la lame et son tranchant aussi.
func _tendre_le_bras(pose: Dictionary, vers: Vector3, part: float) -> void:
	var deja := Quaternion.IDENTITY  # ce que l'os d'avant lui a déjà fait faire
	for segment: Array in [["upperarm.r", "lowerarm.r"], ["lowerarm.r", "hand.r"]]:
		var repos := _pilote.get_bone_global_rest(_pilote.find_bone(segment[0])).origin
		var bout := _pilote.get_bone_global_rest(_pilote.find_bone(segment[1])).origin
		var sens := deja.inverse() * (_tour_depuis_le_repos(pose, segment[0]) * (bout - repos).normalized())
		var tour := Quaternion.IDENTITY.slerp(Quaternion(sens.normalized(), vers), part)
		_tourner_l_os(pose, segment[0], tour * deja.inverse())
		deja = tour
	_tourner_l_os(pose, "hand.r", deja.inverse())


# L'orientation d'un os vue du personnage, comptée depuis sa pose de repos.
func _tour_depuis_le_repos(pose: Dictionary, os: String) -> Quaternion:
	return _socle(pose, os) * (pose["tours"][os] as Quaternion) \
		* _pilote.get_bone_global_rest(_pilote.find_bone(os)).basis.get_rotation_quaternion().inverse()


# Tourne un os, et tout ce qu'il porte, de [param tour] vu du personnage.
func _tourner_l_os(pose: Dictionary, os: String, tour: Quaternion) -> void:
	var socle := _socle(pose, os)
	pose["tours"][os] = (socle.inverse() * tour * socle * (pose["tours"][os] as Quaternion)).normalized()


# L'orientation, vue du personnage, de ce qui porte un os.
func _socle(pose: Dictionary, os: String) -> Quaternion:
	var tours: Dictionary = pose["tours"]
	var socle := Quaternion.IDENTITY
	var i := _pilote.get_bone_parent(_pilote.find_bone(os))
	while i >= 0:
		socle = (tours.get(_pilote.get_bone_name(i), _pilote.get_bone_rest(i).basis.get_rotation_quaternion()) as Quaternion) * socle
		i = _pilote.get_bone_parent(i)
	return socle


# La fin rejoint le début sur [param images] images, pour une boucle sans saut.
static func _raccorder(poses: Array, images: int) -> void:
	for k in images:
		var i := poses.size() - images + k
		poses[i] = _melanger(poses[i], poses[0], smoothstep(0.0, 1.0, (k + 1.0) / images))


# D'un repère à l'autre, sans à-coup (courbe monotone de Fritsch et Carlson).
static func _deformer(reperes: Array, t: float) -> float:
	var n := reperes.size()
	var i := 0
	while i < n - 2 and t > float(reperes[i + 1][0]):
		i += 1
	var pentes := []
	for k in n - 1:
		pentes.append((float(reperes[k + 1][1]) - float(reperes[k][1])) / (float(reperes[k + 1][0]) - float(reperes[k][0])))
	var tangente := func(k: int) -> float:
		if k == 0:
			return pentes[0]
		if k == n - 1:
			return pentes[-1]
		var a: float = pentes[k - 1]
		var b: float = pentes[k]
		return 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)
	var h := float(reperes[i + 1][0]) - float(reperes[i][0])
	return _hermite(reperes[i][1], reperes[i + 1][1], tangente.call(i) * h, tangente.call(i + 1) * h,
		clampf((t - float(reperes[i][0])) / h, 0.0, 1.0))


static func _hermite(a: float, b: float, ta: float, tb: float, u: float) -> float:
	return a * (2 * u * u * u - 3 * u * u + 1) + ta * (u * u * u - 2 * u * u + u) \
		+ b * (3 * u * u - 2 * u * u * u) + tb * (u * u * u - u * u)


# Une foulée complète de la prise, étirée pour que le pied posé recule à [param allure].
# « envol » raccourcit le temps en l'air : les longues jambes du héros y perdraient sa
# cadence. Le pied posé, lui, garde la bonne vitesse.
func _course(nom: String, recette: Dictionary, allure: float) -> Array:
	var cycle: Array = recette["cycle"]
	var debut := float(cycle[0])
	var periode := float(cycle[1]) - debut
	var fins := 4   # images de prise par image de geste, pour bien suivre l'étirement
	var nombre := roundi(periode * PAR_SECONDE * fins)
	var instants := PackedFloat64Array()
	for i in nombre + 1:
		instants.append(debut + periode * i / nombre)
	var prise := _prise(recette["prise"])
	var poses: Array = _poses(prise, instants)
	_avancer_droit(poses)
	var raccord := roundi(float(recette.get("raccord", 0.0)) * PAR_SECONDE * fins)
	if raccord > 0:
		_raccorder(poses, raccord)
	var mesure := _pieds(poses, PAR_SECONDE * fins)
	var etirement: float = mesure["vitesse"] / allure
	var envol := float(recette.get("envol", 1.0))
	var temps := PackedFloat64Array([0.0])
	var large := maxi(roundi(nombre / 24.0), 1)
	for i in nombre:
		var pose := 0.0
		for k in range(-large, large + 1):
			pose += 1.0 if mesure["poses"][posmod(i + k, nombre)] else 0.0
		temps.append(temps[-1] + periode / nombre * etirement * lerpf(1.0 / envol, 1.0, pose / (2.0 * large + 1.0)))
	var images := roundi(temps[-1] * PAR_SECONDE)
	var suite := []
	var ici := 0
	for i in images + 1:
		var t := temps[-1] * i / images
		while ici < nombre - 1 and temps[ici + 1] < t:
			ici += 1
		suite.append(_melanger(poses[ici], poses[ici + 1],
			clampf((t - temps[ici]) / maxf(temps[ici + 1] - temps[ici], 0.000001), 0.0, 1.0)))
	print("  %s : pied à %.2f m/s dans la prise, temps x %.2f" % [nom, mesure["vitesse"], etirement])
	return suite


# Le jeu déplace le personnage : on retire le trajet de la prise, à vitesse constante.
static func _avancer_droit(poses: Array) -> void:
	var trajet: Vector3 = poses[-1]["bassin"] - poses[0]["bassin"]
	for i in poses.size():
		poses[i]["bassin"] -= Vector3(trajet.x, 0.0, trajet.z) * i / (poses.size() - 1)


# Le corps ne doit pas sauter d'un pas quand le geste commence. Un geste joué une fois part
# donc de la place du personnage (ou y finit : se relever) ; une boucle se balance autour.
# Une prise qui avance (« fixe ») est retenue image par image.
static func _retenir_sur_place(poses: Array, recette: Dictionary) -> void:
	var place: Vector3 = poses[-1 if recette.get("finit_en_place", false) else 0]["bassin"]
	if recette.get("boucle", false):
		place = Vector3.ZERO
		for pose: Dictionary in poses:
			place += pose["bassin"] / poses.size()
	for pose: Dictionary in poses:
		var retrait: Vector3 = pose["bassin"] if recette.get("fixe", false) else place
		pose["bassin"] -= Vector3(retrait.x, 0.0, retrait.z)


# L'arme pointe comme dans le geste KayKit [param geste], quelle que soit la main.
func _tenir_comme(animation: Animation, os: String, geste: String) -> void:
	var modele: Animation
	for fichier: String in AnimationsKayKit.FICHIERS_ANIMATIONS:
		var scene := (load(fichier) as PackedScene).instantiate()
		var lecteur: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		if modele == null and lecteur.has_animation(geste):
			modele = lecteur.get_animation(geste).duplicate(true)
		scene.free()
	var noms := {}
	for i in _pilote.get_bone_count():
		noms[_pilote.get_bone_name(i)] = i
	var prise: int = noms[os]
	var piste := animation.find_track(NodePath("Skeleton3D:" + os), Animation.TYPE_ROTATION_3D)
	var angles := []
	for image in roundi(animation.length * PAR_SECONDE) + 1:
		var t := image / PAR_SECONDE
		_poser(_pilote, modele, noms, fposmod(t, modele.length) if t > modele.length + 0.001 else minf(t, modele.length))
		var voulu := _pilote.get_bone_global_pose(prise).basis.orthonormalized()
		_poser(_pilote, animation, noms, t)
		var main := _pilote.get_bone_global_pose(_pilote.get_bone_parent(prise)).basis.orthonormalized()
		angles.append((main.inverse() * voulu).get_rotation_quaternion())
	for image in angles.size():
		animation.rotation_track_insert_key(piste, image / PAR_SECONDE, angles[image])


# --- Les pieds, sur le corps que l'on voit ------------------------------------------

func _placer_le_visible(pose: Dictionary) -> void:
	_visible.reset_bone_poses()
	for os: String in pose["tours"]:
		var i := _visible.find_bone(os)
		var ici := _pilote.get_bone_rest(_pilote.find_bone(os)).basis.get_rotation_quaternion().inverse() * (pose["tours"][os] as Quaternion)
		_visible.set_bone_pose_rotation(i, _visible.get_bone_rest(i).basis.get_rotation_quaternion()
			* _dans_l_autre_repere(os, ici))


# Le même tour, vu du repos de l'os du corps visible.
func _dans_l_autre_repere(os: String, tour: Quaternion) -> Quaternion:
	var pilote := _pilote.get_bone_global_rest(_pilote.find_bone(os)).basis.get_rotation_quaternion()
	var visible := _visible.get_bone_global_rest(_visible.find_bone(os)).basis.get_rotation_quaternion()
	var passage := visible.inverse() * pilote
	return passage * tour * passage.inverse()


# Quand un pied est-il posé, et à quelle vitesse recule-t-il (m/s) ?
func _pieds(poses: Array, par_seconde: float) -> Dictionary:
	var places := {"toes.l": [], "toes.r": []}
	for pose: Dictionary in poses:
		_placer_le_visible(pose)
		var bassin := _visible.get_bone_global_pose(_visible.find_bone("hips")).origin
		for os: String in places:
			var pied := _visible.get_bone_global_pose(_visible.find_bone(os)).origin - bassin
			places[os].append(pied * _echelle_visible + pose["bassin"])
	var pose_au_sol := []
	pose_au_sol.resize(poses.size())
	pose_au_sol.fill(false)
	var reculs := []
	for os: String in places:
		var bas := INF
		for i in poses.size():
			bas = minf(bas, places[os][i].y)
		for i in poses.size() - 1:
			if places[os][i].y < bas + PIED_POSE and places[os][i + 1].y < bas + PIED_POSE:
				pose_au_sol[i] = true
				var ecart: Vector3 = places[os][i + 1] - places[os][i]
				reculs.append(Vector2(ecart.x, ecart.z).length() * par_seconde)
	reculs.sort()
	return {"poses": pose_au_sol, "vitesse": reculs[reculs.size() / 2] if not reculs.is_empty() else 0.0,
		"places": places}


# --- L'écriture --------------------------------------------------------------------

func _ecrire(poses: Array, boucle: bool) -> Animation:
	var animation := Animation.new()
	animation.length = (poses.size() - 1) / PAR_SECONDE
	animation.loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
	var appuis: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://scripts/bdd/data/heros.json"))["chevalier"]["appuis"]
	var bassin := _pilote.find_bone("hips")
	var socle := _pilote.get_bone_global_rest(_pilote.get_bone_parent(bassin)).affine_inverse()
	for i in _pilote.get_bone_count():
		var os := _pilote.get_bone_name(i)
		var place := animation.add_track(Animation.TYPE_POSITION_3D)
		var tour := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(place, NodePath("Skeleton3D:" + os))
		animation.track_set_path(tour, NodePath("Skeleton3D:" + os))
		# Un os que la prise ne connaît pas reste au repos, et l'écrit : sinon il garderait
		# la pose du geste d'avant.
		if os != "hips":
			animation.position_track_insert_key(place, 0.0, _pilote.get_bone_rest(i).origin)
		if not poses[0]["tours"].has(os):
			animation.rotation_track_insert_key(tour, 0.0, _pilote.get_bone_rest(i).basis.get_rotation_quaternion())
			continue
		for image in poses.size():
			animation.rotation_track_insert_key(tour, image / PAR_SECONDE, poses[image]["tours"][os])
	# Le bassin : à la hauteur qui met le point le plus bas du pilote là où il est dans la prise.
	var piste := animation.find_track(NodePath("Skeleton3D:hips"), Animation.TYPE_POSITION_3D)
	for image in poses.size():
		_pilote.reset_bone_poses()
		for os: String in poses[image]["tours"]:
			_pilote.set_bone_pose_rotation(_pilote.find_bone(os), poses[image]["tours"][os])
		var bas := INF
		for os: String in appuis:
			bas = minf(bas, _pilote.get_bone_global_pose(_pilote.find_bone(os)).origin.y - float(appuis[os]))
		var ici := _pilote.get_bone_global_pose(bassin).origin
		var voulu: Vector3 = poses[image]["bassin"]
		animation.position_track_insert_key(piste, image / PAR_SECONDE,
			socle * Vector3(voulu.x, ici.y - bas + maxf(poses[image]["bas"], 0.0), voulu.z))
	animation.optimize(0.002, 0.002, 4)
	# La hauteur du pied le plus bas à chaque image : 0 quand il est posé.
	animation.set_meta("bas", PackedFloat32Array(poses.map(func(p: Dictionary) -> float: return maxf(p["bas"], 0.0))))
	return animation


# Pour vérifier de ses yeux et par le calcul (option --mesures).
func _mesurer(nom: String, animation: Animation, allure: float) -> void:
	var places := {}
	for os in _visible.get_bone_count():
		places[_visible.get_bone_name(os)] = []
	var images := roundi(animation.length * PAR_SECONDE)
	for image in images + 1:
		var pose := {"tours": {}}
		for piste in animation.get_track_count():
			var os := String(animation.track_get_path(piste).get_concatenated_subnames())
			if animation.track_get_type(piste) == Animation.TYPE_ROTATION_3D and _visible.find_bone(os) >= 0 \
					and not os.begins_with("handslot"):
				pose["tours"][os] = animation.rotation_track_interpolate(piste, image / PAR_SECONDE)
		_placer_le_visible(pose)
		for os in _visible.get_bone_count():
			var t := _visible.get_bone_global_pose(os)
			places[_visible.get_bone_name(os)].append([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
				t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
	_mesures[nom] = {"duree": animation.length, "allure": allure, "os": places}
	print("  %s : %.2f s, %d pistes" % [nom, animation.length, animation.get_track_count()])
