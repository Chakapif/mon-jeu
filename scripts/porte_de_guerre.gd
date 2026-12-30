extends Node3D
## =============================================================================
## porte_de_guerre.gd — Une grande porte de la muraille : deux battants, une herse, une barre
## =============================================================================
## Posée par muraille.gd à chaque ouverture de bdd/data/muraille.json qui a une « scene ».
## Le milieu du seuil est à l'origine, la carte vers +Z ; les battants s'ouvrent vers le dehors.
##
## « mene_a » : le groupe du pays qui est derrière (monde/pays_voisin.gd). La porte s'ouvre
## seule quand le héros approche, une fois ce pays posé ; elle se referme quand il est loin.
## Sans pays derrière, elle reste fermée et barrée, et une phrase le dit.
## Cadre, battants et herse arrêtent tout le monde : héros, ennemis, éléphants, tirs, caméra.
##
## Le modèle vient de outils/nature/porte_de_guerre.py : les morceaux « …_loin » sont ses
## versions simples, vues de loin, et les seules à faire de l'ombre.

const MODELE := preload("res://assets/portes/porte_de_guerre.glb")
const BOIS := preload("res://assets/portes/bois.tres")
## Sa ferronnerie, battue barre par barre (outils/ferronnerie/forger.py) : elle prend, de près, la place de
## celle du modèle. De loin, les boîtes du modèle suffisent.
const FORGEE := preload("res://assets/portes/porte_de_guerre_fer.glb")
const FER := preload("res://assets/matieres/fer_forge.tres")
const FER_AU_LOIN := preload("res://assets/matieres/fer_forge_uni.tres")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Brasero := preload("res://scenes/chateau_nord/brasero.tscn")
const Torche := preload("res://scenes/chateau_nord/torche.tscn")
const Calques := preload("res://scripts/calques.gd")
const GROUPE := &"portes_de_guerre"
const LOIN := "_loin"
const ENSEMBLE := 0.5     # m : les deux versions se voient ensemble juste avant la limite, jamais aucune
const TOUTES_LES := 0.2   # s entre deux regards
## Ce qui bloque dans le cadre : milieu, puis taille (m). Montants, piliers, et tout ce qui est au-dessus de l'arc.
const CADRE := [
	[Vector3(-6.35, 7.05, -0.15), Vector3(4.9, 15.3, 4.1)], [Vector3(6.35, 7.05, -0.15), Vector3(4.9, 15.3, 4.1)],
	[Vector3(-7.0, 3.9, 2.4), Vector3(1.9, 9.0, 1.8)], [Vector3(7.0, 3.9, 2.4), Vector3(1.9, 9.0, 1.8)],
	[Vector3(0.0, 12.1, -0.15), Vector3(7.8, 5.2, 4.1)],
]
## Son seuil, sous les battants : le terrain de la carte peut s'arrêter là, et le héros tomberait dessous.
const SEUIL := [Vector3(0.0, -0.5, -1.2), Vector3(9.0, 1.0, 6.4)]
## Deux feux devant elle, au pied des tours, et deux derrière si l'on y va : place, et taille par rapport à ceux de la cour.
const FEUX := [Vector3(-6.8, 0.05, 6.3), Vector3(6.8, 0.05, 6.3)]
const FEUX_DEHORS := [Vector3(-6.8, 0.0, -6.3), Vector3(6.8, 0.0, -6.3)]
const TAILLE_DES_FEUX := 1.7
## Deux torches en haut, sur le parapet ; sans lueur : elles se voient, elles n'éclairent pas.
const TORCHES := [Vector3(-4.0, 13.6, 2.85), Vector3(4.0, 13.6, 2.85)]
const TAILLE_DES_TORCHES := 1.5
## Une doublure derrière les planches : le jour ne passe pas entre elles. Milieu, vu du gond, et taille (m).
const DOUBLURE := [Vector3(1.94, 3.95, 0.0), Vector3(3.8, 7.75, 0.05)]
const NOIR := Color(0.035, 0.028, 0.022)
const HERSE := [Vector3(0.0, 2.2, 0.0), Vector3(7.8, 4.4, 0.4)]

## Sa ligne dans « ouvertures » : nom, mene_a, phrase.
var fiche := {}
## « portes » de muraille.json : distances, durées, angle.
var reglages := {}
## La pierre de la muraille.
var pierre: Material

var ouverte := false

var _battants: Array[Node3D] = []
var _herse: Node3D
var _barre: Node3D
var _repos := {}      # morceau -> sa place, fermée
var _mouvement: Tween
var _feux_dehors: Array[Node3D] = []  # cachés tant qu'il n'y a pas de sol sous eux
var _attente := 0.0
var _dit := false


func _ready() -> void:
	add_to_group(GROUPE)
	var modele := MODELE.instantiate()
	add_child(modele)
	_habiller(modele)
	var cadre := _corps(modele.find_child("cadre", true, false), StaticBody3D.new())
	for bloc: Array in CADRE:
		_bloquer(cadre, bloc[0], bloc[1])
	_bloquer(cadre, SEUIL[0], SEUIL[1])
	for nom: String in ["battant_gauche", "battant_droit"]:
		var battant := _corps(modele.find_child(nom, true, false), AnimatableBody3D.new())
		var sens := -signf(battant.position.x)  # du gond vers le milieu
		_bloquer(battant, Vector3(sens * 2.0, 4.8, 0.0), Vector3(4.0, 9.5, 0.4))  # ils se recouvrent : un tir ne passe pas entre eux
		battant.add_child(_doublure(sens))
		_battants.append(battant)
	_herse = _corps(modele.find_child("herse", true, false), AnimatableBody3D.new())
	_bloquer(_herse, HERSE[0], HERSE[1])
	_barre = modele.find_child("barre", true, false)
	for morceau: Node3D in [_herse, _barre]:
		_repos[morceau] = morceau.position
	for place: Vector3 in FEUX:
		_allumer(place)
	for place: Vector3 in TORCHES:
		var torche := Torche.instantiate()
		torche.transform = Transform3D(Basis.from_scale(Vector3.ONE * TAILLE_DES_TORCHES), place)
		add_child(torche)
	if fiche.has("mene_a"):
		for place: Vector3 in FEUX_DEHORS:
			var feu := _allumer(place)
			feu.visible = false
			feu.process_mode = Node.PROCESS_MODE_DISABLED
			_feux_dehors.append(feu)


# --- Le modèle --------------------------------------------------------------------

func _habiller(modele: Node) -> void:
	var limite := float(reglages["detail_m"])
	var forgee := FORGEE.instantiate()
	for vue: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		match String(vue.name).trim_suffix(LOIN).rsplit("_", true, 1)[-1]:
			"pierre": vue.material_override = pierre
			"bois": vue.material_override = BOIS
			"acier":
				var forge := forgee.find_child(vue.name, true, false) as MeshInstance3D
				if forge != null:
					vue.mesh = forge.mesh
				vue.material_override = FER if forge != null else FER_AU_LOIN
		if not String(vue.name).ends_with(LOIN):
			vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vue.visibility_range_end = limite
			continue
		var ombre := vue.duplicate() as MeshInstance3D
		ombre.name = String(vue.name).trim_suffix(LOIN) + "_ombre"
		ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		ombre.visibility_range_end = limite
		vue.add_sibling(ombre)
		vue.visibility_range_begin = limite - ENSEMBLE
	forgee.free()


func _doublure(sens: float) -> MeshInstance3D:
	var planche := BoxMesh.new()
	planche.size = DOUBLURE[1]
	var noir := StandardMaterial3D.new()
	noir.albedo_color = NOIR
	noir.roughness = 1.0
	planche.material = noir
	var vue := MeshInstance3D.new()
	vue.name = "Doublure"
	vue.mesh = planche
	vue.position = Vector3(DOUBLURE[0].x * sens, DOUBLURE[0].y, DOUBLURE[0].z)
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return vue


# Un brasero de la cour, plus grand, et sa lueur sur la pierre. Le corps garde sa taille : Godot
# n'aime pas qu'on étire ce qui bloque.
func _allumer(place: Vector3) -> Node3D:
	var feu := Brasero.instantiate() as StaticBody3D
	feu.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
	feu.position = place
	for enfant: Node3D in feu.get_children():
		if enfant is CollisionShape3D:
			var forme := (enfant.shape as CylinderShape3D).duplicate() as CylinderShape3D
			forme.height *= TAILLE_DES_FEUX
			forme.radius *= TAILLE_DES_FEUX
			enfant.shape = forme
			enfant.position *= TAILLE_DES_FEUX
		else:
			enfant.transform = Transform3D(Basis.from_scale(Vector3.ONE * TAILLE_DES_FEUX), Vector3.ZERO) * enfant.transform
	var lueur := OmniLight3D.new()
	lueur.name = "Lueur"
	lueur.position = Vector3(0.0, 3.4, 0.0)
	lueur.light_color = Color(1.0, 0.6, 0.28)
	lueur.light_energy = float(reglages["feu"]["force"])
	lueur.omni_range = float(reglages["feu"]["portee_m"])
	lueur.shadow_enabled = false
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = float(reglages["feu"]["vu_m"])
	lueur.distance_fade_length = 20.0
	feu.add_child(lueur)
	add_child(feu)
	return feu


# Le pays d'en face est là : ses feux se posent sur son sol, avant que les battants s'écartent.
func _allumer_dehors() -> void:
	for feu: Node3D in _feux_dehors.duplicate():
		var ici := Vector3(feu.global_position.x, global_position.y, feu.global_position.z)
		var touche := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 7.0, ici + Vector3.DOWN * 5.0, Calques.DECOR))
		if touche.is_empty():
			continue
		feu.global_position = touche["position"]
		feu.visible = true
		feu.process_mode = Node.PROCESS_MODE_INHERIT
		_feux_dehors.erase(feu)


# Le morceau du modèle, porté par un corps qui bloque, à la même place.
func _corps(morceau: Node3D, corps: StaticBody3D) -> StaticBody3D:
	corps.name = String(morceau.name).to_pascal_case()
	corps.transform = morceau.transform
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	if corps is AnimatableBody3D:
		corps.sync_to_physics = false  # c'est le mouvement qui suit la physique, plus bas
	add_child(corps)
	morceau.reparent(corps)
	return corps


func _bloquer(corps: StaticBody3D, milieu: Vector3, taille: Vector3) -> void:
	var boite := BoxShape3D.new()
	boite.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = boite
	forme.position = milieu
	corps.add_child(forme)


# --- S'ouvrir, se fermer --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = TOUTES_LES
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur != null:
		regarder(joueur)


## Ce qu'elle fait pour un héros à cette place.
func regarder(joueur: Node3D) -> void:
	var loin := Vector2(joueur.global_position.x, joueur.global_position.z).distance_to(Vector2(global_position.x, global_position.z))
	if ouverte:
		if loin > float(reglages["ferme_m"]) and not _quelqu_un_au_seuil():
			basculer(false)
	elif loin < float(reglages["ouvre_m"]) and peut_s_ouvrir():
		basculer(true)
	elif loin < float(reglages["phrase_m"]):
		_dire_pourquoi()
	elif loin > float(reglages["ouvre_m"]):
		_dit = false


## Vrai si le pays d'en face est là, avec son sol.
func peut_s_ouvrir() -> bool:
	var pays: Node = null
	if fiche.has("mene_a"):
		pays = get_tree().get_first_node_in_group(StringName(fiche["mene_a"]))
	return pays != null and pays.est_la()


func en_mouvement() -> bool:
	return _mouvement != null and _mouvement.is_running()


func basculer(vers_ouverte: bool) -> void:
	if ouverte == vers_ouverte or en_mouvement():
		return
	ouverte = vers_ouverte
	if ouverte:
		_allumer_dehors()
	var debug := get_node("/root/Debug")
	debug.noter("porte", "%s : %s" % [fiche["nom"], "s'ouvre" if ouverte else "se ferme"])
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("porte_ouvre" if ouverte else "porte_ferme", global_position)
	# La barre glisse dans le mur et la herse monte, puis les battants ; l'inverse pour fermer.
	var d: Dictionary = reglages["duree_s"]
	var battants := float(d["battants"])
	var herse := float(d["herse"])
	var avant_battants := herse * 0.6 if ouverte else 0.0
	var avant_herse := 0.0 if ouverte else battants * 0.8
	_mouvement = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE)
	_mouvement.tween_property(_herse, "position", _place_de_la_herse(), herse).set_delay(avant_herse)
	_mouvement.tween_property(_barre, "position", _place_de_la_barre(), herse * 0.6).set_delay(avant_herse)
	for battant in _battants:
		_mouvement.tween_property(battant, "rotation:y", _angle(battant), battants).set_delay(avant_battants)
	_mouvement.chain().tween_callback(func() -> void:
		debug.noter("porte", "%s : %s" % [fiche["nom"], "ouverte" if ouverte else "fermée"]))


## Comme si c'était déjà fait : sans bruit ni mouvement.
func mettre(vers_ouverte: bool) -> void:
	if _mouvement != null:
		_mouvement.kill()
	ouverte = vers_ouverte
	if ouverte:
		_allumer_dehors()
	_herse.position = _place_de_la_herse()
	_barre.position = _place_de_la_barre()
	for battant in _battants:
		battant.rotation.y = _angle(battant)


func _place_de_la_herse() -> Vector3:
	return _repos[_herse] + Vector3.UP * (float(reglages["herse_m"]) if ouverte else 0.0)


# Dans son logement, derrière les montants : on ne la voit plus.
func _place_de_la_barre() -> Vector3:
	return _repos[_barre] + Vector3.RIGHT * (float(reglages["barre_m"]) if ouverte else 0.0)


func _angle(battant: Node3D) -> float:
	return -signf(battant.position.x) * deg_to_rad(float(reglages["angle_deg"])) if ouverte else 0.0


# Personne ne se fait prendre dans les battants : héros, ennemis ou habitants.
func _quelqu_un_au_seuil() -> bool:
	var boite := BoxShape3D.new()
	boite.size = Vector3(9.0, 8.0, 12.0)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform = global_transform.translated_local(Vector3(0.0, 4.2, -2.0))
	demande.collision_mask = Calques.PERSONNAGES
	return not get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty()


func _dire_pourquoi() -> void:
	if _dit or en_mouvement() or not fiche.has("phrase"):
		return
	_dit = true
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(fiche["phrase"])
	get_node("/root/Debug").noter("porte", "%s : fermée, le héros est devant" % fiche["nom"])
