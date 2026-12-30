extends SpringBoneSimulator3D
## =============================================================================
## cape_heros.gd — La cape du héros bouge seule, sans traverser son corps
## =============================================================================
## Les os à ressort de Godot font tout : le vent de la course, la retombée, l'arrêt.
## Ce script ne fait que les régler depuis la fiche du corps (heros.json, « cape ») :
## - des capsules sur le tronc et les jambes, que la cape ne peut pas traverser ;
## - ce qu'on range dans le dos (bouclier, arc) la retient contre lui : de gros
##   rouleaux derrière l'objet. Fins, elle les sauterait : à 10 m/s, elle avance de
##   17 cm par image.
## Longueurs en mètres, dans le modèle avant « echelle ».

const OS_DU_DOS := "chest"
## Au-delà, ce n'est plus un déplacement mais une téléportation : la cape repart de zéro.
const SAUT := 5.0
## Pareil quand il pivote de plus que cela en une image (degrés) : à la fin du vol plané,
## il se redresse d'un coup, et la cape restée à plat lui passerait à travers.
const PIVOT := 30.0
## La fin d'un élan : au-dessus de cette allure (m/s), le héros ralentit d'un coup et se
## redresse. La cape, qui avançait de 30 cm par image, passerait à travers lui : le temps
## de quelques images, elle perd sa vitesse et devient raide, collée à la pose du dos.
const ALLURE_ELAN := 14.0
const IMAGES_RAIDES := 9
const RAIDEUR_FIN_D_ELAN := 15.0

var _pilote: Skeleton3D
var _fiche: Dictionary
var _retenues: Array[SpringBoneCollisionCapsule3D] = []
var _a_refaire := false
var _avant := Vector3.INF
var _tour_avant := Quaternion.IDENTITY
var _allure := 0.0
var _raides := 0


## Règle la cape de [param corps]. [param pilote] : le chevalier, qui porte les objets.
## Sans « cape » dans [param fiche], ne fait rien et renvoie null.
static func poser(corps: Skeleton3D, pilote: Skeleton3D, fiche: Dictionary) -> SpringBoneSimulator3D:
	if not fiche.has("cape"):
		return null
	var cape: SpringBoneSimulator3D = load("res://scripts/cape_heros.gd").new()
	cape.name = "Cape"
	corps.add_child(cape)
	cape._regler(corps, pilote, fiche)
	return cape


func _regler(corps: Skeleton3D, pilote: Skeleton3D, fiche: Dictionary) -> void:
	_pilote = pilote
	_fiche = fiche
	var cape: Dictionary = fiche["cape"]
	var os: Array = cape["os"]
	setting_count = int(cape["chaines"])
	for i in setting_count:
		set_root_bone_name(i, os[0] % (i + 1))
		set_end_bone_name(i, os[1] % (i + 1))
		set_radius(i, cape["rayon"])
		set_gravity(i, cape["poids"])
		set_enable_all_child_collisions(i, true)
	_assouplir(cape["raideur"], cape["freinage"])
	for membre: Dictionary in cape["corps"]:
		var place := corps.get_bone_global_rest(corps.find_bone(membre["de"]))
		var cote := Vector3(membre.get("cote", 0.0), 0.0, membre.get("avant", 0.0))
		var bout := corps.get_bone_global_rest(corps.find_bone(membre["a"])).origin
		_capsule(membre["de"], place.affine_inverse() * (place.origin + cote),
			place.affine_inverse() * (bout + cote), membre["rayon"])
	pilote.child_entered_tree.connect(_sur_un_objet)
	pilote.child_exiting_tree.connect(_sur_un_objet)
	tree_entered.connect(_bientot)
	_bientot()


func _physics_process(delta: float) -> void:
	var tour := global_basis.get_rotation_quaternion()
	var pas := 0.0 if _avant == Vector3.INF else global_position.distance_to(_avant)
	if pas > SAUT or rad_to_deg(tour.angle_to(_tour_avant)) > PIVOT:
		reset()
	if pas > SAUT:
		pas = 0.0
	_avant = global_position
	_tour_avant = tour
	var allure := pas / delta
	if _allure > ALLURE_ELAN and allure < ALLURE_ELAN:
		_raides = IMAGES_RAIDES
		_assouplir(RAIDEUR_FIN_D_ELAN, 1.0)
	elif _raides > 0:
		_raides -= 1
		if _raides == 0:
			_assouplir(_fiche["cape"]["raideur"], _fiche["cape"]["freinage"])
	_allure = allure


# [param freinage] à 1 : la cape ne garde rien de sa vitesse.
func _assouplir(raideur: float, freinage: float) -> void:
	for i in setting_count:
		set_stiffness(i, raideur)
		set_drag(i, freinage)


# Une capsule de [param debut] à [param fin], dans le repère de [param os].
func _capsule(os: String, debut: Vector3, fin: Vector3, rayon: float) -> SpringBoneCollisionCapsule3D:
	var capsule := SpringBoneCollisionCapsule3D.new()
	add_child(capsule)
	capsule.bone_name = os
	capsule.radius = rayon
	capsule.height = debut.distance_to(fin) + rayon * 2.0
	# Hors de l'arbre (le héros d'une carte qui s'ouvre), Godot refuse de la placer sur l'os :
	# elle se place en y entrant.
	if capsule.is_inside_tree():
		_placer(capsule, debut, fin)
	else:
		capsule.tree_entered.connect(_placer.bind(capsule, debut, fin), CONNECT_ONE_SHOT)
	return capsule


func _placer(capsule: SpringBoneCollisionCapsule3D, debut: Vector3, fin: Vector3) -> void:
	capsule.position_offset = (debut + fin) / 2.0
	capsule.rotation_offset = Quaternion(Vector3.UP, debut.direction_to(fin))


# --- Ce qui est rangé dans le dos ----------------------------------------------

func _sur_un_objet(enfant: Node) -> void:
	if not enfant is BoneAttachment3D:
		return
	if not enfant.visibility_changed.is_connected(_bientot):
		enfant.visibility_changed.connect(_bientot)
	_bientot()


# L'objet arrive dans son attache juste après elle : on attend la fin de l'image.
func _bientot() -> void:
	if not _a_refaire:
		_a_refaire = true
		_retenir_ce_qui_est_au_dos.call_deferred()


func _retenir_ce_qui_est_au_dos() -> void:
	_a_refaire = false
	# Carte quittée : le héros sort de l'arbre, ses objets aussi. Rien à poser sur des os
	# qui ne sont plus là ; à son retour dans l'arbre, tout est refait (_regler()).
	if not is_inside_tree() or not is_instance_valid(_pilote) or not _pilote.is_inside_tree():
		return
	for retenue in _retenues:
		retenue.free()
	_retenues.clear()
	for enfant in _pilote.get_children():
		if enfant is BoneAttachment3D and enfant.bone_name == OS_DU_DOS and enfant.visible \
				and not enfant.is_queued_for_deletion():
			for objet in enfant.get_children():
				if objet is Node3D:
					_retenir(objet, String(enfant.name).contains("bouclier"))


func _retenir(objet: Node3D, bouclier: bool) -> void:
	var boite := _boite(objet)
	if boite.size == Vector3.ZERO:
		return
	var reglages: Dictionary = _fiche["cape"]["dos"]
	var taille: float = _fiche["echelle_objets"] / _fiche["echelle"]  # du buste du chevalier au modèle
	var corps := get_skeleton()
	var vers_l_os := corps.get_bone_global_rest(corps.find_bone(OS_DU_DOS)).basis.orthonormalized().inverse() \
		* _pilote.get_bone_global_rest(_pilote.find_bone(OS_DU_DOS)).basis.orthonormalized()
	var mince := boite.size.min_axis_index()
	var long := boite.size.max_axis_index()
	# Un bouclier, même long comme un écu, se couvre de trois rouleaux debout ; une arme,
	# longue et étroite, d'un seul le long d'elle.
	var large := bouclier or boite.size[3 - long - mince] > boite.size[long] * 0.55
	if large:
		long = (mince + 1) % 3 if absf(objet.basis[(mince + 1) % 3].normalized().y) > 0.7 else (mince + 2) % 3
	var travers := 3 - long - mince
	var rayon: float = reglages["rayon"]
	# Sa face contre le dos : celle qui regarde devant.
	var devant := signf(objet.basis[mince].z)
	var milieu := boite.get_center()
	milieu[mince] = (boite.end[mince] if devant > 0.0 else boite.position[mince]) \
		- devant * (rayon + float(reglages["epaisseur"])) / taille
	var moitie := Vector3.ZERO
	moitie[long] = boite.size[long] / 2.0 * signf(objet.basis[long].y)
	var sous := Vector3.ZERO
	if large:
		sous[long] = float(reglages["sous_le_bord"]) / taille * signf(objet.basis[long].y)
	else:
		moitie *= 0.6
	for rang: int in ([-1, 0, 1] if large else [0]):
		var ecart := Vector3.ZERO
		ecart[travers] = rang * boite.size[travers] * 0.36
		_retenues.append(_capsule(OS_DU_DOS,
			vers_l_os * (objet.transform * (milieu + ecart - moitie - sous)) * taille,
			vers_l_os * (objet.transform * (milieu + ecart + moitie)) * taille, rayon))


# La boîte de [param objet], dans son repère.
static func _boite(objet: Node3D) -> AABB:
	var boite := AABB()
	for maille: MeshInstance3D in objet.find_children("*", "MeshInstance3D", true, false) \
			+ ([objet] if objet is MeshInstance3D else []):
		var place := Transform3D.IDENTITY
		var noeud: Node3D = maille
		while noeud != objet:
			place = noeud.transform * place
			noeud = noeud.get_parent()
		var bords := place * maille.get_aabb()
		boite = bords if boite.size == Vector3.ZERO else boite.merge(bords)
	return boite
