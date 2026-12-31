extends Node3D
## =============================================================================
## troupeau.gd — Des bêtes qui paissent, fuient le héros et cèdent la place aux combats
## =============================================================================
## Le grand vide du lac est gardé pour les dragons. Entre deux combats, une harde en fait
## lentement le tour. Un boss qui s'éveille à moins de « combat_m », ou un appel à
## partir() (groupe « troupeaux »), et elle galope au loin puis disparaît ; elle revient
## « retour_s » secondes après le dernier coup. Rien de solide : personne n'y est gêné.
##
## Posé par lieux.json, au milieu du tour ; chaque valeur ci-dessous s'y règle.

const Monde := preload("res://scripts/monde/monde.gd")
const GROUPE := &"troupeaux"
const PAS_REGARD := 0.4  # s entre deux coups d'œil au héros et aux boss
const TOUR := 6.0        # rad/s : la vitesse à laquelle une bête se tourne

enum Etat { PAIT, PART, ABSENT }

@export var modele: PackedScene  # aucune bête pour l'instant : le cerf est parti, en attente d'un modèle choisi
@export var nombre := 14
@export var echelle := 0.45
## Le tour qu'elle fait autour du lieu : au plus près, au plus loin (m).
@export var tour_m := Vector2(58.0, 98.0)
@export var dispersion_m := 17.0
@export var peur_m := 26.0
@export var combat_m := 170.0
@export var retour_s := 40.0
@export var marche_m_s := 1.3
@export var galop_m_s := 11.5
## Au-delà, on ne la dessine plus (m).
@export var visible_m := 330.0
@export var teinte := Color(0.62, 0.56, 0.52)

var monde := ""  # donné par poser_lieux.gd
var etat := Etat.PAIT
var _betes: Array[Dictionary] = []  # {noeud, anime, but, attente, fuit}
var _angle := 0.0
var _attente := 0.0
var _absence := 0.0
var _hasard := RandomNumberGenerator.new()
var _loin := false


func _ready() -> void:
	add_to_group(GROUPE)
	_hasard.seed = 7
	_angle = _hasard.randf() * TAU
	var matieres := {}
	for i in nombre:
		var noeud := modele.instantiate() as Node3D
		noeud.scale = Vector3.ONE * echelle * _hasard.randf_range(0.85, 1.1)
		add_child(noeud)
		_ternir(noeud, matieres)
		var anime := noeud.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for geste: String in ["Idle", "Idle_2", "Eating", "Walk", "Gallop"]:
			anime.get_animation(geste).loop_mode = Animation.LOOP_LINEAR
		_betes.append({"noeud": noeud, "anime": anime, "but": Vector2.ZERO, "attente": _hasard.randf() * 6.0, "fuit": false})
	_rassembler()


## Elle s'en va : un combat commence.
func partir(pourquoi := "un combat") -> void:
	_absence = retour_s
	if etat != Etat.PAIT:
		return
	etat = Etat.PART
	_noter("la harde s'en va : " + pourquoi)
	for bete in _betes:
		bete["fuit"] = true


func est_la() -> bool:
	return etat == Etat.PAIT


func betes() -> Array:
	return _betes.map(func(b: Dictionary) -> Node3D: return b["noeud"])


func _process(delta: float) -> void:
	_attente -= delta
	if _attente <= 0.0:
		_attente = PAS_REGARD
		_regarder(PAS_REGARD)
	if etat == Etat.ABSENT or (_loin and etat == Etat.PAIT):
		return
	_angle += marche_m_s * 0.5 / tour_m.y * delta
	var restent := 0
	for bete in _betes:
		_bouger(bete, delta)
		if etat == Etat.PART and (bete["noeud"] as Node3D).visible:
			restent += 1
	if etat == Etat.PART and restent == 0:
		etat = Etat.ABSENT


func _regarder(ecoule: float) -> void:
	for boss in get_tree().get_nodes_in_group("boss"):
		if boss is Node3D and boss.has_method("en_combat") and boss.en_combat() \
				and boss.global_position.distance_to(global_position) < combat_m:
			partir()
	if etat != Etat.PAIT:
		_absence -= ecoule
		if etat == Etat.ABSENT and _absence <= 0.0 and not _vu_de_pres():
			etat = Etat.PAIT
			_rassembler()
			_noter("la harde revient")
		return
	var camera := get_viewport().get_camera_3d()
	_loin = camera != null and camera.global_position.distance_to(global_position) > visible_m + tour_m.y
	visible = not _loin
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or _loin:
		return
	var danger := _ici(heros.global_position)
	for bete in _betes:
		var ecart := _place(bete) - danger
		if ecart.length() < peur_m:
			if not bete["fuit"]:
				# Toute la harde repart plus loin sur le tour, du côté opposé au héros.
				_angle += signf(danger.angle_to(_place(bete))) * 0.5
			bete["fuit"] = true
			bete["but"] = _au_sec(_place(bete) + ecart.normalized() * peur_m * 1.4)


# Le retour se fait hors de vue : personne ne voit une bête apparaître.
func _vu_de_pres() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and heros.global_position.distance_to(global_position + _centre_3d()) < 90.0


func _bouger(bete: Dictionary, delta: float) -> void:
	var noeud: Node3D = bete["noeud"]
	var ici := _place(bete)
	if etat == Etat.PART:
		# Droit dehors, chacune à sa façon, jusqu'à se perdre au loin.
		bete["but"] = ici + ici.normalized().rotated(sin(noeud.get_index() * 1.7) * 0.35) * 20.0
		if ici.length() > tour_m.y + 75.0:
			noeud.visible = false
			return
	var reste: Vector2 = bete["but"] - ici
	if reste.length() < 0.6 or bete["attente"] > 0.0 and not bete["fuit"]:
		bete["fuit"] = false
		bete["attente"] -= delta
		if bete["attente"] <= 0.0:
			bete["attente"] = _hasard.randf_range(4.0, 13.0)
			bete["but"] = _au_sec(_centre() + Vector2.from_angle(_hasard.randf() * TAU) * dispersion_m * sqrt(_hasard.randf()))
			_jouer(bete, ["Eating", "Eating", "Idle", "Idle_2"][_hasard.randi() % 4])
			if reste.length() >= 0.6:
				bete["attente"] = 0.0
		return
	var allure := galop_m_s if bete["fuit"] else marche_m_s
	_jouer(bete, "Gallop" if bete["fuit"] else "Walk")
	var pas := reste.normalized() * minf(allure * delta, reste.length())
	_poser(bete, ici + pas)
	noeud.rotation.y = rotate_toward(noeud.rotation.y, atan2(reste.x, reste.y), TOUR * delta)


func _jouer(bete: Dictionary, geste: String) -> void:
	var anime: AnimationPlayer = bete["anime"]
	if anime.current_animation != geste:
		anime.play(geste, 0.25)
		anime.seek(_hasard.randf() * anime.current_animation_length)


func _rassembler() -> void:
	for bete in _betes:
		(bete["noeud"] as Node3D).visible = true
		bete["fuit"] = false
		bete["attente"] = _hasard.randf_range(1.0, 9.0)
		var place := _au_sec(_centre() + Vector2.from_angle(_hasard.randf() * TAU) * dispersion_m * sqrt(_hasard.randf()))
		bete["but"] = place
		_poser(bete, place)
		(bete["noeud"] as Node3D).rotation.y = _hasard.randf() * TAU
		_jouer(bete, "Eating")


func _centre() -> Vector2:
	return Vector2.from_angle(_angle) * (tour_m.x + tour_m.y) / 2.0


func _centre_3d() -> Vector3:
	return Vector3(_centre().x, 0.0, _centre().y)


# Une place sur le tour, hors de l'eau : on cherche vers l'extérieur.
func _au_sec(p: Vector2) -> Vector2:
	p = p.normalized() * clampf(p.length(), tour_m.x, tour_m.y)
	for essai in 12:
		if _sol(p) > _niveau_eau() + 0.15:
			return p
		p = p.rotated(0.07)
	return p


func _sol(p: Vector2) -> float:
	var lieu := (get_parent() as Node3D).position  # sa place dans le monde, même si ce monde est décalé
	return Monde.hauteur(monde, p.x + lieu.x, p.y + lieu.z)


func _niveau_eau() -> float:
	return float(Monde.reglages(monde)["terrain"].get("niveau_eau", -99.0))


func _place(bete: Dictionary) -> Vector2:
	var p: Vector3 = (bete["noeud"] as Node3D).position
	return Vector2(p.x, p.z)


func _poser(bete: Dictionary, p: Vector2) -> void:
	(bete["noeud"] as Node3D).position = Vector3(p.x, _sol(p) - global_position.y, p.y)


func _ici(point: Vector3) -> Vector2:
	return Vector2(point.x - global_position.x, point.z - global_position.z)


# Les couleurs d'origine sont vives : une bête d'hiver est terne et mate.
func _ternir(noeud: Node3D, matieres: Dictionary) -> void:
	for dessin: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		dessin.visibility_range_end = visible_m
		for i in dessin.mesh.get_surface_count():
			var avant := dessin.get_active_material(i) as BaseMaterial3D
			if avant == null:
				continue
			if not matieres.has(avant):
				var apres := avant.duplicate() as BaseMaterial3D
				var gris := avant.albedo_color.get_luminance()
				apres.albedo_color = avant.albedo_color.lerp(Color(gris, gris, gris), 0.45) * teinte
				apres.roughness = 1.0
				apres.metallic = 0.0
				matieres[avant] = apres
			dessin.set_surface_override_material(i, matieres[avant])


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("troupeau", texte)
