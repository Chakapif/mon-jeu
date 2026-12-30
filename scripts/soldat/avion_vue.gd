extends Node3D
## =============================================================================
## avion_vue.gd — L'avion qu'on suit de derrière, ce qui en part, ce qui revient
## =============================================================================
## Enfant de la caméra du soldat. L'écran de visée est dans interface_soldat.gd. Le modèle
## (« modele » de soldat_du_futur.json) est lu en tâche de fond (lecture_de_fond.gd) : tant qu'il
## ne l'est pas, l'avion est fait de formes simples. Le train et la tuyère jouent les animations
## du modèle, chacun sur son AnimationPlayer ; les gouvernes suivent les commandes du pilote,
## tournées autour de l'axe que leur donne l'animation de démonstration. Obus, bombe et tirs
## reçus sont des formes faites d'avance : un tir n'en crée aucune.

const OBUS := 14
const TIRS := 6
const TIR_S := 0.4
const ECLAT_S := 0.45
## D'où sortent les obus et la bombe, sur l'avion : sous le nez.
const BOUT_DU_CANON := Vector3(0.0, -0.45, -7.2)
const METAL := Color(0.40, 0.42, 0.41)
const LectureDeFond := preload("res://scripts/lecture_de_fond.gd")

var _avion: Node
var _a_bord := false
var _eclat: ColorRect
var _reste_eclat := 0.0
var _obus: Array = []    # {"noeud", "de", "a", "duree", "age", "bombe"}
var _tirs: Array = []
var _bombe: MeshInstance3D
var _appareil: Node3D
var _formes: Array[Node3D] = []   # l'avion de formes simples, caché quand le modèle est là
var _lecture: Node
var _modele: Node3D
var _id := ""                     # l'avion montré
var _train: AnimationPlayer
var _tuyere: AnimationPlayer
var _gouvernes: Array = []        # {"noeud", "repos", "axe", "max", "genre", "fin"}
var _commande := Vector3.ZERO     # x tangage, y roulis, z lacet, de -1 à 1, lissés
var _voulue := Vector3.ZERO
var _frein := 0.0
var _verriere := 0.0              # 1 : ouverte, au sol ; elle se ferme à la montée
var _roues := 0.0                 # du centre de l'avion au bas des roues, train sorti


func _init(avion: Node) -> void:
	name = "BordDeLAvion"
	_avion = avion


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in OBUS:
		_obus.append({"noeud": _libre(_capsule(0.07, 5.0), _lueur(Color(1.0, 0.72, 0.36))), "duree": 0.0, "age": 1.0, "bombe": false})
	for i in TIRS:
		_tirs.append({"noeud": _libre(_capsule(0.09, 1.6), _lueur(Color(1.0, 0.36, 0.2))), "duree": 0.0, "age": 1.0, "bombe": false})
	_bombe = _libre(_capsule(0.34, 2.1), _matiere_du_monde(Color(0.13, 0.14, 0.11)))
	_appareil = _construire_l_appareil()
	_lire(_avion.fiche["modele"]["actuel"])
	var calque := CanvasLayer.new()
	calque.layer = 80
	_eclat = ColorRect.new()
	_eclat.set_anchors_preset(Control.PRESET_FULL_RECT)
	_eclat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eclat.color = Color(1, 1, 1, 0)
	calque.add_child(_eclat)
	add_child(calque)
	_eclat.visible = false
	set_process(false)
	_avion.embarque.connect(_sur_bord.bind(true))
	_avion.debarque.connect(_sur_bord.bind(false))


# L'éclat dans lequel il disparaît du sol, et revient.
func _sur_bord(oui: bool) -> void:
	_a_bord = oui
	_reste_eclat = ECLAT_S
	_eclat.visible = true
	set_process(true)
	_appareil.visible = oui
	if oui:
		monter_le_modele()
	if not oui:
		for vol: Dictionary in _obus + _tirs:
			vol["age"] = vol["duree"] + 1.0
			vol["noeud"].visible = false
		_bombe.visible = false


## Là où il vole, couché comme il l'est : chaque image, par avion.gd. [param commande] : x le
## tangage voulu, y le roulis, z le lacet, de -1 à 1 ; [param frein] : les aérofreins, de 0 à 1.
func placer_l_appareil(ou: Transform3D, commande := Vector3.ZERO, frein := 0.0) -> void:
	_appareil.global_transform = ou
	_voulue = commande.clamp(-Vector3.ONE, Vector3.ONE)
	_frein = clampf(frein, 0.0, 1.0)


# --- Le modèle -----------------------------------------------------------------------------

func _reglage(id: String) -> Dictionary:
	return _avion.fiche["modele"]["avions"][id]


func _lire(id: String) -> void:
	_id = id
	var chemins: Array[String] = [str(_reglage(id)["scene"])]
	_lecture = LectureDeFond.pour(self, "avion_" + id, chemins)


## Vrai quand le modèle est lu, ou déjà monté.
func modele_pret() -> bool:
	return _modele != null or (_lecture != null and _lecture.finie())


## Vrai si l'avion montré sait décoller à la verticale.
func vertical() -> bool:
	return _modele != null and _tuyere != null and bool(_reglage(_id).get("vertical", false))


## Du centre de l'avion au bas de ses roues, train sorti ; 0 sans modèle.
func hauteur_des_roues() -> float:
	return _roues


## L'avion montré, son nom.
func nom() -> String:
	return str(_reglage(_id).get("nom", _id)) if _modele != null else "formes simples"


## Un autre avion de la liste : lu en tâche de fond, montré au prochain vol.
func choisir(id: String) -> void:
	if id == _id or not _avion.fiche["modele"]["avions"].has(id):
		return
	if _modele != null:
		_modele.queue_free()
		_modele = null
	_train = null
	_tuyere = null
	_gouvernes.clear()
	if _lecture != null:
		_lecture.queue_free()
	_lire(id)


## Le modèle, s'il est lu et pas encore monté. Rien ne se lit ici : sinon, les formes simples.
func monter_le_modele() -> void:
	if _modele != null or not modele_pret():
		if _modele == null:
			_avion._soldat._noter("avion : le modèle %s n'est pas encore lu, formes simples" % _id)
		return
	var reglage := _reglage(_id)
	var scene := load(str(reglage["scene"])) as PackedScene
	if scene == null:
		_avion._soldat._noter("avion : modèle %s illisible, formes simples" % _id)
		return
	_modele = scene.instantiate()
	_modele.name = "Modele"
	_modele.rotation_degrees.y = float(reglage.get("tourner_deg", 0.0))
	_modele.scale = Vector3.ONE * float(reglage.get("echelle", 1.0))
	_modele.position.y = float(reglage.get("decalage_y", 0.0))
	_appareil.add_child(_modele)
	for forme: Node3D in _formes:
		forme.visible = false
	var joueurs := _modele.find_children("*", "AnimationPlayer", true, false)
	if not joueurs.is_empty():
		_train = joueurs[0]
		_tuyere = _train.duplicate()  # le train et la tuyère bougent ensemble : deux lecteurs
		_tuyere.name = "Tuyere"
		_train.add_sibling(_tuyere)
		_trouver_les_gouvernes(reglage)
	en_vol()
	_train_sorti(true)
	_roues = maxf(-_plus_bas(), 0.0)
	en_vol()
	_avion._soldat._noter("avion : modèle %s monté, %d gouvernes, roues à %.1f m" % [_id, _gouvernes.size(), _roues])


# Le plus bas du modèle, dans le repère de l'avion.
func _plus_bas() -> float:
	var bas := INF
	var dans := _appareil.global_transform.affine_inverse()
	for forme: VisualInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		var boite: AABB = (dans * forme.global_transform) * forme.get_aabb()
		bas = minf(bas, boite.position.y)
	return 0.0 if bas == INF else bas


func _animation(cle: String) -> String:
	var nom_voulu := str(_reglage(_id).get(cle, ""))
	if _train == null or nom_voulu == "":
		return ""
	for nom_lu: String in _train.get_animation_list():
		if nom_lu == nom_voulu or nom_lu.ends_with("/" + nom_voulu) or nom_lu.begins_with(nom_voulu):
			return nom_lu
	return ""


func _poser(lecteur: AnimationPlayer, cle: String, a_la_fin: bool) -> void:
	var nom_lu := _animation(cle)
	if lecteur == null or nom_lu == "":
		return
	lecteur.play(nom_lu)
	lecteur.seek(lecteur.current_animation_length if a_la_fin else 0.0, true)
	lecteur.pause()


func _train_sorti(oui: bool) -> void:
	_poser(_train, "train", not oui)  # l'animation du train le rentre


## Posé, prêt à monter à la verticale : train sorti, tuyère vers le bas.
func decoller() -> void:
	_verriere = 1.0
	_train_sorti(true)
	_poser(_tuyere, "tuyere", true)


## Le train rentre.
func rentrer_le_train() -> void:
	var nom_lu := _animation("train")
	if nom_lu != "":
		_train.play(nom_lu)


## La tuyère revient à l'horizontale : il vole.
func passer_en_vol() -> void:
	var nom_lu := _animation("tuyere")
	if nom_lu != "":
		_tuyere.play_backwards(nom_lu)


## Train rentré, tuyère à l'horizontale, tout de suite.
func en_vol() -> void:
	_train_sorti(false)
	_poser(_tuyere, "tuyere", false)


## Vrai quand le train est rentré ou rentre.
func train_rentre() -> bool:
	return _train != null and _train.current_animation_position > 0.01


# Chaque gouverne tourne autour de l'axe que l'animation « essai » lui donne, jusqu'à son plus
# grand angle. Le signe est fixé dans le repère du modèle (nez vers +z, gauche vers +x) : positif,
# le bord de fuite monte (ailerons, canards) ou part à droite (dérives).
func _trouver_les_gouvernes(reglage: Dictionary) -> void:
	var essai := _animation("essai")
	if essai == "":
		return
	var anim := _train.get_animation(essai)
	var racine := _train.get_node(_train.root_node)
	var plus_grand := deg_to_rad(float(_avion.fiche["modele"]["gouverne_max_deg"]))
	for genre: String in reglage["gouvernes"]:
		for nom_lu: String in reglage["gouvernes"][genre]:
			var noeud := _modele.find_child(nom_lu, true, false) as Node3D
			if noeud == null:
				continue
			var repos := noeud.quaternion
			var loin := repos
			for piste in anim.get_track_count():
				if anim.track_get_type(piste) != Animation.TYPE_ROTATION_3D or racine.get_node_or_null(anim.track_get_path(piste)) != noeud:
					continue
				for k in anim.track_get_key_count(piste):
					var q: Quaternion = anim.track_get_key_value(piste, k)
					if repos.angle_to(q) > repos.angle_to(loin):
						loin = q
			var ecart := repos.inverse() * loin
			if ecart.get_angle() < 0.01:
				continue
			var axe := ecart.get_axis().normalized()
			var dans_le_modele := (_modele.global_basis.inverse() * (noeud.get_parent() as Node3D).global_basis).orthonormalized() * (Basis(repos) * axe)
			if genre in ["aerofreins", "verriere"]:
				pass  # ceux-là s'ouvrent vers leur plus grand angle, sans signe à choisir
			elif (genre == "derives" and dans_le_modele.y < 0.0) or (genre != "derives" and dans_le_modele.x < 0.0):
				axe = -axe
			_gouvernes.append({"noeud": noeud, "repos": repos, "axe": axe, "fin": loin, "genre": genre,
				"max": minf(ecart.get_angle(), plus_grand)})


func _bouger_les_gouvernes(delta: float) -> void:
	_commande = _commande.lerp(_voulue, minf(8.0 * delta, 1.0))
	if _train != null and _train.is_playing() or _a_bord and not _avion.decolle():
		_verriere = move_toward(_verriere, 0.0, delta / 1.5)
	var p := _commande.x
	var r := _commande.y
	for g: Dictionary in _gouvernes:
		var noeud: Node3D = g["noeud"]
		if g["genre"] in ["aerofreins", "verriere"]:
			var ferme: Quaternion = g["repos"]
			noeud.quaternion = ferme.slerp(g["fin"], _frein if g["genre"] == "aerofreins" else _verriere)
			continue
		var part := 0.0
		match g["genre"]:
			"elevons_g":
				part = p + r
			"elevons_d":
				part = p - r
			"ailerons_g":
				part = r
			"ailerons_d":
				part = -r
			"stabilos_g":
				part = p + 0.5 * r
			"stabilos_d":
				part = p - 0.5 * r
			"canards":
				part = -p
			"derives":
				part = -_commande.z
		var repos: Quaternion = g["repos"]
		var axe: Vector3 = g["axe"]
		noeud.quaternion = repos * Quaternion(axe, clampf(part, -1.0, 1.0) * float(g["max"]))


## [param montee] : la vitesse verticale de l'avion, que la bombe garde.
func envoyer(de: Vector3, a: Vector3, duree: float, bombe: bool, montee: float) -> void:
	_lancer(_obus, de, a, duree, bombe, true, montee)


## Un tir ennemi monte vers l'avion.
func riposte(de: Vector3, a: Vector3) -> void:
	_lancer(_tirs, de, a, TIR_S, false, false, 0.0)


func _lancer(paquet: Array, de: Vector3, a: Vector3, duree: float, bombe: bool, du_bord: bool, montee: float) -> void:
	for libre: Dictionary in paquet:
		if libre["age"] >= libre["duree"]:
			libre.merge({"de": de, "a": a, "duree": duree, "age": 0.0, "bombe": bombe, "du_bord": du_bord, "montee": montee}, true)
			return


func _process(delta: float) -> void:
	_reste_eclat = maxf(_reste_eclat - delta, 0.0)
	_eclat.color.a = pow(_reste_eclat / ECLAT_S, 1.5) * 0.9
	_eclat.visible = _reste_eclat > 0.0
	for vol: Dictionary in _obus + _tirs:
		_faire_voler(vol, delta)
	if _a_bord and _modele != null:
		_bouger_les_gouvernes(delta)
	if not _a_bord and _reste_eclat == 0.0:
		set_process(false)


func _faire_voler(vol: Dictionary, delta: float) -> void:
	if vol["age"] >= vol["duree"]:
		return
	vol["age"] += delta
	var noeud: MeshInstance3D = _bombe if vol["bombe"] else vol["noeud"]
	noeud.visible = vol["age"] < vol["duree"]
	var part: float = clampf(vol["age"] / vol["duree"], 0.0, 1.0)
	var de: Vector3 = vol["de"]
	var a: Vector3 = vol["a"]
	var ici := de.lerp(a, part)
	if vol["du_bord"]:  # l'avion avance : l'obus part toujours de sous son nez
		ici += (_appareil.global_transform * BOUT_DU_CANON - de) * (1.0 - part)
	if vol["bombe"]:  # elle garde la vitesse de l'avion, puis tombe de plus en plus vite
		var elan: float = vol["montee"] * vol["duree"]
		ici.y = de.y + elan * part + (a.y - de.y - elan) * part * part
	var vers := (a - ici).normalized()
	var base := Basis()
	if vers.length() > 0.5 and vers.dot(Vector3.UP) > -0.999:
		base = Basis(Quaternion(Vector3.UP, vers))
	noeud.global_transform = Transform3D(base, ici)


# --- Les formes ----------------------------------------------------------------------------

# Un avion d'attaque bimoteur, nez vers -Z, une quinzaine de mètres : fuselage, verrière, ailes,
# deux réacteurs sur le dos, double dérive. Provisoire, sans marque ni insigne.
func _construire_l_appareil() -> Node3D:
	var appareil := Node3D.new()
	appareil.name = "Appareil"
	appareil.top_level = true
	appareil.visible = false
	add_child(appareil)
	var metal := _matiere_du_monde(METAL)
	metal.metallic = 0.55
	metal.roughness = 0.62
	var sombre := _matiere_du_monde(METAL * 0.55)
	sombre.metallic = 0.4
	var verre := _matiere_du_monde(Color(0.08, 0.1, 0.12))
	verre.metallic = 0.8
	verre.roughness = 0.12
	var a_plat := Vector3(90, 0, 0)
	for piece: Array in [
			[_capsule(0.8, 14.0), metal, Vector3.ZERO, a_plat, Vector3.ONE],
			[_cone(0.05, 0.8, 2.6), sombre, Vector3(0, 0, -8.0), Vector3(-90, 0, 0), Vector3.ONE],
			[_sphere(), verre, Vector3(0, 0.62, -3.6), Vector3.ZERO, Vector3(0.62, 0.55, 1.7)],
			[_boite(Vector3(6.2, 0.2, 2.6)), metal, Vector3(-3.4, -0.15, 0.6), Vector3(0, -12, 2), Vector3.ONE],
			[_boite(Vector3(6.2, 0.2, 2.6)), metal, Vector3(3.4, -0.15, 0.6), Vector3(0, 12, -2), Vector3.ONE],
			[_boite(Vector3(5.2, 0.14, 1.5)), metal, Vector3(0, 0.25, 6.0), Vector3.ZERO, Vector3.ONE],
			[_boite(Vector3(0.14, 2.1, 1.7)), metal, Vector3(-1.4, 1.2, 6.1), Vector3(0, 0, 8), Vector3.ONE],
			[_boite(Vector3(0.14, 2.1, 1.7)), metal, Vector3(1.4, 1.2, 6.1), Vector3(0, 0, -8), Vector3.ONE],
			[_cone(0.5, 0.6, 3.4), sombre, Vector3(-1.05, 0.95, 3.0), a_plat, Vector3.ONE],
			[_cone(0.5, 0.6, 3.4), sombre, Vector3(1.05, 0.95, 3.0), a_plat, Vector3.ONE],
			[_cone(0.42, 0.42, 0.1), _lueur(Color(1.0, 0.55, 0.22)), Vector3(-1.05, 0.95, 4.72), a_plat, Vector3.ONE],
			[_cone(0.42, 0.42, 0.1), _lueur(Color(1.0, 0.55, 0.22)), Vector3(1.05, 0.95, 4.72), a_plat, Vector3.ONE]]:
		var forme := MeshInstance3D.new()
		forme.mesh = piece[0]
		forme.material_override = piece[1]
		forme.position = piece[2]
		forme.rotation_degrees = piece[3]
		forme.scale = piece[4]
		appareil.add_child(forme)
		_formes.append(forme)
	return appareil


static func _boite(taille: Vector3) -> Mesh:
	var maille := BoxMesh.new()
	maille.size = taille
	return maille


static func _cone(haut: float, bas: float, longueur: float) -> Mesh:
	var maille := CylinderMesh.new()
	maille.top_radius = haut
	maille.bottom_radius = bas
	maille.height = longueur
	maille.radial_segments = 16
	maille.rings = 1
	return maille


static func _sphere() -> Mesh:
	var maille := SphereMesh.new()
	maille.radius = 1.0
	maille.height = 2.0
	maille.radial_segments = 16
	maille.rings = 8
	return maille


func _matiere_du_monde(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = 0.7
	return matiere


func _lueur(couleur: Color) -> StandardMaterial3D:
	var matiere := _matiere_du_monde(couleur)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return matiere


# Dans le monde, pas à bord.
func _libre(maille: Mesh, matiere: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = maille
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.top_level = true
	noeud.visible = false
	add_child(noeud)
	return noeud


static func _capsule(rayon: float, longueur: float) -> Mesh:
	var maille := CapsuleMesh.new()
	maille.radius = rayon
	maille.height = longueur
	maille.radial_segments = 8
	maille.rings = 2
	return maille
