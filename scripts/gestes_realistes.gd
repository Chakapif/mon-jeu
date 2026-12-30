extends RefCounted
## =============================================================================
## gestes_realistes.gd — Un même geste pour tous les corps
## =============================================================================
## Les gestes de assets/gestes/ sont écrits pour le squelette « Rig_Medium ». Un autre
## corps aux mêmes noms d'os (squelette, draugr, habitant) les reçoit ici : ses angles de
## repos à lui, ses pieds au sol, et la foulée étirée selon ses jambes, pour que ses pieds
## ne glissent pas non plus.
##
## Système « gestes_realistes », réservé à la carte d'essai. Éteint, ou sur un corps de
## dessin animé (JAMBE_MIN), pour() ne rend rien : chacun garde les gestes de son modèle.

const PAR_SECONDE := 30.0
## Les os qui peuvent toucher le sol, et leur épaisseur (m, pour une jambe de 0,8 m).
const EPAISSEURS := {"hips": 0.12, "chest": 0.13, "head": 0.1, "lowerleg.l": 0.06, "lowerleg.r": 0.06,
	"hand.l": 0.04, "hand.r": 0.04}
const PIEDS := ["foot.l", "foot.r", "toes.l", "toes.r"]
const OS_VITAUX := ["hips", "chest", "head", "upperarm.l", "upperarm.r", "hand.l", "hand.r",
	"upperleg.l", "lowerleg.l", "foot.l", "toes.l", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
## Sous cette part des jambes du héros, le corps est un jouet (KayKit : 0,35) : une vraie
## foulée y ferait trois pas par pas.
const JAMBE_MIN := 0.6

static var _faits := {}  # corps + geste -> Animation : une vague a cinquante fois le même


## Le geste [param nom] pour [param squelette], ses pistes partant de [param chemin].
## [param style] : une manière de bouger, « Mort_Running_C » avant « Running_C ».
## null : garder le geste du modèle. À dupliquer avant d'y toucher : il est partagé.
static func pour(nom: String, squelette: Skeleton3D, chemin: String, style := "") -> Animation:
	if not Catalogue.systeme_actif("gestes_realistes"):
		return null
	var gestes: AnimationLibrary = load(AnimationsKayKit.GESTES_REALISTES)
	var choisi := style + "_" + nom if style != "" and gestes.has_animation(style + "_" + nom) else nom
	if not gestes.has_animation(choisi) or OS_VITAUX.any(func(os: String) -> bool: return squelette.find_bone(os) < 0):
		return null
	var rapport := jambe(squelette) / float(gestes.get_meta("jambe"))
	if rapport < JAMBE_MIN:
		return null
	var cle := "%s %s %d" % [choisi, chemin, _empreinte(squelette)]
	if not _faits.has(cle):
		_faits[cle] = _adapter(gestes.get_animation(choisi), gestes.get_meta("repos"), rapport, squelette, chemin)
	return _faits[cle]


static func _empreinte(squelette: Skeleton3D) -> int:
	var repos := []
	for os in squelette.get_bone_count():
		repos.append(squelette.get_bone_rest(os))
	return hash(repos)


## De la hanche à la cheville (m).
static func jambe(squelette: Skeleton3D) -> float:
	var places := ["upperleg.l", "lowerleg.l", "foot.l"].map(func(os: String) -> Vector3:
		return squelette.get_bone_global_rest(squelette.find_bone(os)).origin)
	return places[0].distance_to(places[1]) + places[1].distance_to(places[2])


static func _adapter(geste: Animation, repos: Dictionary, rapport: float, squelette: Skeleton3D,
		chemin: String) -> Animation:
	# Une jambe deux fois plus courte fait un pas deux fois plus court : deux fois plus de pas.
	var etirement := rapport if geste.has_meta("course") else 1.0
	var pistes := {}   # os -> sa piste d'angle dans le geste
	for piste in geste.get_track_count():
		var os := String(geste.track_get_path(piste).get_concatenated_subnames())
		if geste.track_get_type(piste) == Animation.TYPE_ROTATION_3D and squelette.find_bone(os) >= 0:
			pistes[os] = piste
	var place_du_bassin := geste.find_track(NodePath("Skeleton3D:hips"), Animation.TYPE_POSITION_3D)
	var bas: PackedFloat32Array = geste.get_meta("bas")
	var bassin := squelette.find_bone("hips")

	var anim := Animation.new()
	anim.length = geste.length * etirement
	anim.loop_mode = geste.loop_mode
	var ecrites := {}
	var repos_ici := {}  # numéro de l'os -> son angle de repos, dans le squelette
	var tous := du_haut_en_bas(squelette)
	for os: int in tous:
		var nom := squelette.get_bone_name(os)
		if not pistes.has(nom):
			continue
		repos_ici[os] = angle(squelette.get_bone_global_rest(os))
		ecrites[os] = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(ecrites[os], NodePath(chemin + ":" + nom))
		# Sinon l'os garderait la place où l'a laissé un ancien geste.
		if nom != "hips":
			var fixe := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(fixe, NodePath(chemin + ":" + nom))
			anim.position_track_insert_key(fixe, 0.0, squelette.get_bone_rest(os).origin)
	var place := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(place, NodePath(chemin + ":hips"))

	var images := maxi(roundi(geste.length * PAR_SECONDE), 1)
	# Les places se calculent ici : hors de l'arbre, un Skeleton3D ne tient pas les siennes à jour.
	var places: Array[Transform3D] = []
	places.resize(squelette.get_bone_count())
	for image in images + 1:
		var t := geste.length * image / images
		for os: int in tous:
			var parent := squelette.get_bone_parent(os)
			var socle := places[parent] if parent >= 0 else Transform3D.IDENTITY
			var ici := squelette.get_bone_rest(os)
			if ecrites.has(os):
				var nom := squelette.get_bone_name(os)
				var tour: Quaternion = _angle_global(geste, pistes, repos, nom, t) * angle(repos[nom]).inverse()
				var voulu := (angle(socle).inverse() * tour * (repos_ici[os] as Quaternion)).normalized()
				anim.rotation_track_insert_key(ecrites[os], t * etirement, voulu)
				ici.basis = Basis(voulu)
			places[os] = socle * ici
		var glisse := geste.position_track_interpolate(place_du_bassin, t)
		var hauteur := bas[mini(roundi(t * 60.0), bas.size() - 1)]
		var but := Vector3(glisse.x * rapport, places[bassin].origin.y - _plus_bas(squelette, places) + hauteur * rapport,
			glisse.z * rapport)
		var racine := squelette.get_bone_parent(bassin)
		anim.position_track_insert_key(place, t * etirement,
			(places[racine].affine_inverse() if racine >= 0 else Transform3D.IDENTITY) * but)
	anim.optimize(0.005, 0.005, 3)
	if geste.has_meta("course"):
		anim.set_meta("course", true)
	return anim


static func angle(place: Transform3D) -> Quaternion:
	return place.basis.orthonormalized().get_rotation_quaternion()


# Les os du geste s'emboîtent comme ceux de Rig_Medium, même si le corps en a sauté un.
static func _angle_global(geste: Animation, pistes: Dictionary, repos: Dictionary, nom: String, t: float) -> Quaternion:
	var parent: String = PARENTS.get(nom, "")
	var ici := geste.rotation_track_interpolate(pistes[nom], t) if pistes.has(nom) \
		else angle(repos[parent] if parent != "" else Transform3D.IDENTITY).inverse() * angle(repos[nom])
	return ici if parent == "" else _angle_global(geste, pistes, repos, parent, t) * ici


const PARENTS := {"hips": "root", "spine": "hips", "chest": "spine", "head": "chest",
	"upperarm.l": "chest", "lowerarm.l": "upperarm.l", "wrist.l": "lowerarm.l", "hand.l": "wrist.l", "handslot.l": "hand.l",
	"upperarm.r": "chest", "lowerarm.r": "upperarm.r", "wrist.r": "lowerarm.r", "hand.r": "wrist.r", "handslot.r": "hand.r",
	"upperleg.l": "hips", "lowerleg.l": "upperleg.l", "foot.l": "lowerleg.l", "toes.l": "foot.l",
	"upperleg.r": "hips", "lowerleg.r": "upperleg.r", "foot.r": "lowerleg.r", "toes.r": "foot.r"}


static func du_haut_en_bas(squelette: Skeleton3D) -> Array:
	var tous := Array(squelette.get_parentless_bones())
	var rang := 0
	while rang < tous.size():
		tous.append_array(Array(squelette.get_bone_children(tous[rang])))
		rang += 1
	return tous


# Le point le plus bas du corps : la semelle, ou le tronc quand il est couché.
static func _plus_bas(squelette: Skeleton3D, places: Array[Transform3D]) -> float:
	var bas := INF
	for os: String in PIEDS:
		var i := squelette.find_bone(os)
		bas = minf(bas, places[i].origin.y - squelette.get_bone_global_rest(i).origin.y)
	var taille := jambe(squelette) / 0.8
	for os: String in EPAISSEURS:
		var i := squelette.find_bone(os)
		if i >= 0:
			bas = minf(bas, places[i].origin.y - float(EPAISSEURS[os]) * taille)
	return bas
