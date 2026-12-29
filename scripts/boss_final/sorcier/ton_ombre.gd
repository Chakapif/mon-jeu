extends Node3D
## =============================================================================
## ton_ombre.gd — Ton ombre se détache et refait tes gestes 2,5 s plus tard
## =============================================================================
## Elle passe là où le joueur est passé, dans les mêmes poses, et redonne ses coups
## au même endroit, dans la même direction. Elle blesse le joueur, au contact ou par
## ses coups ; mais ses coups touchent aussi le Sorcier : il faut se placer pour
## qu'il soit entre les deux.
##
## Tout est retenu dans le repère des dalles : à la bascule elle reste sur l'autre, la tête
## en bas, et passe à son tour 2,5 s plus tard.

signal finie

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const HAUTEUR := Vector3(0.0, 1.0, 0.0)
const DEVANT := 0.4        # cosinus : un coup d'épée porte devant elle
const MEME_DALLE_M := 4.0  # plus haut ou plus bas, elle est sur l'autre
const CONTOUR := Color(0.72, 0.78, 0.92)

var coups_sur_lui := 0

var _magie: Node3D
var _joueur: CharacterBody3D
var _reglages: Dictionary
var _retard: int           # en images de physique
var _reste: int
var _passe: Array = []     # [transform du chevalier, poses des os], du plus ancien au plus récent
var _coups: Array = []     # {"dans", "capacite", "direction", "degats"}
var _copie: Node3D
var _os: Skeleton3D        # le sien
var _modele: Skeleton3D    # celui du joueur


func _init(magie: Node3D, joueur: CharacterBody3D, reglages: Dictionary) -> void:
	_magie = magie
	_joueur = joueur
	_reglages = reglages
	name = "TonOmbre"
	top_level = true
	process_physics_priority = 20  # après le joueur
	_retard = roundi(float(reglages["retard_s"]) * Engine.physics_ticks_per_second)
	_reste = roundi(float(reglages["duree_s"]) * Engine.physics_ticks_per_second)


func _ready() -> void:
	_copie = _joueur.knight.duplicate(0)
	_copie.visible = false
	var noir := StandardMaterial3D.new()
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	noir.albedo_color = Color.BLACK
	# Un trait clair autour : noire sur noir, on ne la verrait pas.
	var trait_clair := StandardMaterial3D.new()
	trait_clair.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trait_clair.albedo_color = CONTOUR
	trait_clair.cull_mode = BaseMaterial3D.CULL_FRONT
	trait_clair.grow = true
	trait_clair.grow_amount = 0.03
	noir.next_pass = trait_clair
	for maille: MeshInstance3D in _copie.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = noir
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_copie)
	_os = _squelette(_copie)
	_modele = _squelette(_joueur.knight)
	_joueur.get_node("CombatJoueur").capacite_appliquee.connect(_retenir_le_coup)


static func _squelette(corps: Node) -> Skeleton3D:
	var trouves := corps.find_children("*", "Skeleton3D", true, false)
	return trouves[0] if not trouves.is_empty() else null


func est_la() -> bool:
	return _copie.visible


func _physics_process(_delta: float) -> void:
	_reste -= 1
	if _reste <= 0 or not is_instance_valid(_joueur):
		set_physics_process(false)
		finie.emit()
		return
	_retenir_la_pose()
	if _passe.size() > _retard:
		_prendre_la_pose(_passe.pop_front())
	for coup in _coups.duplicate():
		coup["dans"] -= 1
		if coup["dans"] <= 0:
			_coups.erase(coup)
			_refaire(coup)
	if est_la() and not is_queued_for_deletion():
		_toucher_au_contact()


func _retenir_la_pose() -> void:
	var poses: Array[Transform3D] = []
	if _modele != null and _os != null:
		for i in _modele.get_bone_count():
			poses.append(_modele.get_bone_pose(i))
	_passe.append([_monde().global_transform.affine_inverse() * _joueur.knight.global_transform, poses])


func _monde() -> Node3D:
	return _magie.sorcier.terrain.monde


## Vrai si elle est du même côté que [param corps]. La tête en bas, elle est encore sur
## l'autre dalle, même si le joueur vient juste d'en être lâché.
func sur_la_dalle_de(corps: Node3D) -> bool:
	return _copie.global_basis.y.y > 0.5 and absf(_copie.global_position.y - corps.global_position.y) < MEME_DALLE_M


func _prendre_la_pose(image: Array) -> void:
	_copie.visible = true
	_copie.global_transform = _monde().global_transform * image[0]
	for i in image[1].size():
		_os.set_bone_pose(i, image[1][i])


func _retenir_le_coup(capacite: Dictionary) -> void:
	if not capacite.get("effet", "") in ["frappe", "projectile", "eclair"]:
		return
	var vers: Vector3 = _joueur.knight.global_basis.z
	var visee: Node3D = _joueur.get_node("Ciblage").cible_actuelle()
	if visee != null:
		vers = visee.global_position - _joueur.global_position
	_coups.append({"dans": _retard, "capacite": capacite, "direction": _monde().global_basis.inverse() * vers.normalized(),
		"degats": _degats(capacite)})


func _degats(capacite: Dictionary) -> int:
	var du_joueur: int = get_node("/root/Joueur").personnage.degats_au_niveau(int(capacite.get("degats", 0))) \
		+ _joueur.get_node("CombatJoueur").bonus_degats
	return maxi(roundi(du_joueur * float(_reglages["part_sur_lui"])), 1)


# Un coup d'épée touche tout ce qui est devant, à portée. Un tir s'arrête au premier
# corps sur sa route : le joueur derrière le Sorcier est à l'abri.
func _refaire(coup: Dictionary) -> void:
	if not est_la():
		return
	var ici := _copie.global_position
	var vers_la: Vector3 = _monde().global_basis * coup["direction"]
	var portee: float = coup["capacite"].get("portee", 0.0)
	var sorcier: Node3D = _magie.sorcier
	var touches: Array = []
	if coup["capacite"]["effet"] == "frappe":
		if sorcier.distance_bord(ici) <= portee and sur_la_dalle_de(sorcier):
			touches.append(sorcier)
		for joueur in _magie.vivants():
			var vers: Vector3 = (joueur.global_position - ici) * Vector3(1, 0, 1)
			if vers.length() <= portee and vers.normalized().dot(vers_la * Vector3(1, 0, 1)) > DEVANT and sur_la_dalle_de(joueur):
				touches.append(joueur)
	else:
		var depart := ici + HAUTEUR
		var bout: Vector3 = depart + vers_la * portee
		var premier: Node3D = null
		for corps: Node3D in _magie.vivants() + [sorcier]:
			var but: Vector3 = corps.global_position + HAUTEUR
			var proche := Geometry3D.get_closest_point_to_segment(but, depart, bout)
			var rayon: float = float(_reglages["largeur_du_tir"]) / 2.0 + (corps.rayon_corps if corps == sorcier else 0.4)
			if proche.distance_to(but) <= rayon and (premier == null
					or depart.distance_to(corps.global_position) < depart.distance_to(premier.global_position)):
				premier = corps
		if premier != null:
			touches.append(premier)
			bout = premier.global_position + HAUTEUR
		EffetsSorts.eclair(get_parent(), depart, bout)
	for corps in touches:
		if corps == sorcier:
			_toucher_le_sorcier(coup["degats"])
		else:
			_magie.punir(corps, _reglages["erreur"])


func _toucher_le_sorcier(degats: int) -> void:
	coups_sur_lui += 1
	_magie.sorcier.noter("ton ombre le frappe (%d)" % coups_sur_lui)
	_magie.sorcier.subir_degats(degats)
	if coups_sur_lui >= int(_reglages["coups_pour_tomber"]):
		_magie.sorcier.se_coucher()


# Restée la tête en bas sur l'autre dalle, elle est juste au-dessus de celui que la bascule
# vient de lâcher : elle ne le touche pas. Pendant le demi-tour, punitions.gd retient ses coups.
func _toucher_au_contact() -> void:
	for joueur in _magie.vivants():
		if sur_la_dalle_de(joueur) and joueur.global_position.distance_to(_copie.global_position) <= float(_reglages["contact"]):
			_magie.punir(joueur, _reglages["erreur"])
