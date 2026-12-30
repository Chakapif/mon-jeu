extends "res://scripts/boss_final/foudre/cible.gd"
## =============================================================================
## elementaire.gd — Le corps de l'Élémentaire de foudre, entier ou en morceau
## =============================================================================
## Un chevalier de pierre sans tête (« Stone Knight » de MZAK3D, CC-BY 4.0) : la foudre
## sort de son col, court sur l'armure et prend la couleur de sa charge. Il flotte, bondit
## en éclair, et reste intouchable sauf à terre. Un morceau porte le signe de sa charge.
## Ce qu'il fait est décidé par les phases, pas ici : geste() montre un coup, sans rien
## changer à sa durée ni à sa zone.
## Réglages : « elementaire » dans foudre.json. Le modèle vient de outils/foudre/chevalier.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const ENERGIE := preload("res://scripts/boss_final/foudre/energie.gdshader")
const BRINS := preload("res://scripts/boss_final/foudre/brins.gdshader")
const Punitions := preload("res://scripts/boss_final/commun/punitions.gd")
## Ses gestes. Au repos : les deux mains sur l'épée plantée ; en morceau, il se tient en
## garde ou court, selon la façon dont la phase le déplace.
const REPOS := "attente"
const GARDE := "garde"
const COURSE := "course"
const COUP := "coupe"      # son épée retombe, la boule part
const APPEL := "appel"     # il appelle un éclair du ciel
const PLONGEON := "plongeon"
const A_TERRE := "a_terre"
const EN_BOUCLE := [REPOS, GARDE, COURSE, A_TERRE]
## Il court quand il avance vers ce qu'il regarde plus vite que cela.
const ALLURE_DE_COURSE := 2.0

## Formes.RIEN pour le corps entier, sinon la charge du morceau.
var charge := Formes.RIEN
var taille := 4.5
var a_terre := false

var _r: Dictionary
var _animations: AnimationPlayer
var _matiere: ShaderMaterial  # le contour d'un morceau
var _lame: ShaderMaterial     # la foudre qui court sur l'épée
var _lueurs: Array[Material] = []  # le col, les brins, les cassures : la même énergie
var _forces: Array[float] = []     # leur lumière, plein d'énergie
var _coup_a := 0.0      # à quel instant du geste en cours le coup part ; 0 : aucun
var _avant := Vector3.INF
var _allure := 0.0     # vers ce qu'il regarde, en m/s
var _lampe: OmniLight3D
var _temps := 0.0
var _regard := Vector3.INF
var _echelle := 1.0


func _init(la_charge := Formes.RIEN, pv := 0) -> void:
	_r = Formes.reglages()["elementaire"]
	super(_r["nom"], pv if pv > 0 else int(_r["pv"]))
	charge = la_charge
	taille = float(_r["taille_m"] if charge == Formes.RIEN else _r["taille_morceau_m"])
	rayon_corps = float(_r["rayon_corps_m"]) * taille / float(_r["taille_m"])
	hauteur_visee = taille


func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = rayon_corps
	capsule.height = maxf(taille, rayon_corps * 2.0)
	var forme := CollisionShape3D.new()
	forme.name = "Forme"
	forme.shape = capsule
	forme.position.y = taille / 2.0
	add_child(forme)
	apparence = Node3D.new()
	add_child(apparence)
	_poser_le_modele()
	_lampe = OmniLight3D.new()
	_lampe.omni_range = taille * 4.0
	_lampe.light_energy = 2.0
	_lampe.position.y = taille * 0.6
	add_child(_lampe)
	coup_dans_le_vide.connect(func() -> void:
		EffetsSorts.etincelle(self, global_position + Vector3.UP * taille * 0.5))
	if charge != Formes.RIEN:
		teinter(Formes.teinte(charge), Formes.teinte(charge))
		for contour: ShaderMaterial in [_matiere, _lame]:
			contour.set_shader_parameter("contour", float(_r["contour_morceau"]))
		var signe := Formes.symbole(charge, 0.6, true)
		signe.position.y = taille + 1.3
		add_child(signe)
	else:  # entier : les deux charges à la fois
		teinter(Formes.teinte(Formes.UN), Formes.teinte(Formes.ZERO))
	jouer(REPOS)


func teinter(teinte: Color, seconde: Color) -> void:
	for matiere: Material in [_matiere, _lame] + _lueurs:
		if matiere is ShaderMaterial:
			matiere.set_shader_parameter("teinte", Vector3(teinte.r, teinte.g, teinte.b))
			matiere.set_shader_parameter("seconde", Vector3(seconde.r, seconde.g, seconde.b))
		else:
			matiere.emission = teinte.lerp(seconde, 0.5).lerp(Color.WHITE, 0.45)
	_lampe.light_color = teinte.lerp(seconde, 0.5)


## De 1 (plein d'énergie) à 0 (vidé dans le sol).
func _eclairer(part: float) -> void:
	_matiere.set_shader_parameter("energie", part)
	_lame.set_shader_parameter("energie", part)
	for i in _lueurs.size():
		if _lueurs[i] is ShaderMaterial:
			_lueurs[i].set_shader_parameter("energie", part)
		else:
			_lueurs[i].emission_energy_multiplier = _forces[i] * part


## Caché : ni vu, ni visé, ni touché.
func montrer(voulu: bool) -> void:
	visible = voulu
	(get_node("Forme") as CollisionShape3D).set_deferred("disabled", not voulu)
	if voulu:
		remove_from_group(Coulisses.GROUPE)
	else:
		add_to_group(Coulisses.GROUPE)


## Saute en éclair jusqu'à [param point] (ses pieds).
func bondir(point: Vector3) -> void:
	var milieu := Vector3.UP * taille * 0.5
	Formes.eclair(self, global_position + milieu, point + milieu)
	Formes.son(self, "eclair", point)
	placer(point)


func placer(point: Vector3) -> void:
	global_position = point
	reset_physics_interpolation()


## Vidé dans le sol : c'est le moment de le frapper.
func tomber(point: Vector3) -> void:
	placer(point)
	a_terre = true
	touchable = true
	_eclairer(0.25)
	jouer(A_TERRE)


func se_relever() -> void:
	a_terre = false
	touchable = false
	_eclairer(1.0)
	jouer(REPOS)


## Rapetisse jusqu'à une étincelle (part de 1 à 0).
func rapetisser(part: float) -> void:
	apparence.scale = Vector3.ONE * maxf(part, 0.02)
	_lampe.light_energy = lerpf(0.6, 2.0, part)


func regarder(point: Vector3) -> void:
	_regard = point


func jouer(nom: String) -> void:
	_coup_a = 0.0
	if _animations == null or not _animations.has_animation(nom):
		return
	_animations.speed_scale = 1.0
	_animations.play(nom, 0.2)


## Montre un coup qui part dans [param impact_s] secondes : l'élan prend tout ce temps, et
## le geste finit à sa vraie vitesse. L'attaque elle-même est ailleurs.
func geste(nom: String, impact_s: float) -> void:
	if a_terre or _animations == null or not _animations.has_animation(nom):
		return
	jouer(nom)
	_animations.seek(0.0)
	_coup_a = float(_r["coup_a_s"][nom])
	_animations.speed_scale = _coup_a / maxf(impact_s, 0.05)


# Le coup est parti : la suite à sa vraie vitesse, puis il reprend sa pose.
func _suivre_le_geste() -> void:
	if _coup_a > 0.0 and _animations.current_animation_position >= _coup_a:
		_coup_a = 0.0
		_animations.speed_scale = 1.0


func _reprendre_sa_pose() -> void:
	var pose := REPOS
	if a_terre:
		pose = A_TERRE
	elif charge != Formes.RIEN:
		pose = COURSE if _allure > ALLURE_DE_COURSE else GARDE
	if _animations.current_animation != pose:
		jouer(pose)


func _process(delta: float) -> void:
	_temps += delta
	apparence.position.y = 0.0 if a_terre else (sin(_temps * 2.2) * 0.5 + 0.5) * float(_r["flotte_m"])
	_mesurer_l_allure(delta)
	if _animations != null:
		_suivre_le_geste()
		if _animations.current_animation in EN_BOUCLE or not _animations.is_playing():
			_reprendre_sa_pose()
	if a_terre or not _regard.is_finite():
		return
	var vers := _regard - global_position
	if Vector2(vers.x, vers.z).length() > 0.2:
		apparence.rotation.y = lerp_angle(apparence.rotation.y, atan2(vers.x, vers.z), minf(delta * 8.0, 1.0))


# Les phases le déplacent d'elles-mêmes : on lit son allure, sans rien leur demander.
func _mesurer_l_allure(delta: float) -> void:
	var devant := Vector3.BACK.rotated(Vector3.UP, apparence.rotation.y)
	var pas := (global_position - _avant).dot(devant) / maxf(delta, 0.001) if _avant.is_finite() else 0.0
	_avant = global_position
	_allure = lerpf(_allure, clampf(pas, -20.0, 20.0), minf(delta * 6.0, 1.0))


func _poser_le_modele() -> void:
	_matiere = ShaderMaterial.new()
	_matiere.shader = ENERGIE
	_lame = _matiere.duplicate()
	_lame.set_shader_parameter("filets", 1.0)
	var chemin := str(_r["modele"])
	var scene := load(chemin) as PackedScene if ResourceLoader.exists(chemin) else null
	if scene == null:
		push_warning("elementaire.gd : modèle absent : %s" % chemin)
		var boule := SphereMesh.new()
		boule.radius = rayon_corps
		boule.height = taille
		var simple := Formes.maille(boule, _matiere)
		simple.position.y = taille / 2.0
		apparence.add_child(simple)
		return
	var modele := scene.instantiate() as Node3D
	apparence.add_child(modele)
	_mettre_a_la_taille(modele)
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			maille.set_surface_override_material(i, _habiller(maille.mesh.surface_get_material(i)))
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	if lecteurs.is_empty():
		return
	_animations = lecteurs[0]
	for nom: String in _animations.get_animation_list():
		_animations.get_animation(nom).loop_mode = Animation.LOOP_LINEAR if nom in EN_BOUCLE else Animation.LOOP_NONE
	if charge == Formes.RIEN:
		Punitions.noter("foudre : corps %s, %d gestes" % [chemin.get_file(), _animations.get_animation_list().size()])


# Une copie de chaque matière : deux morceaux n'ont pas la même couleur.
func _habiller(d_origine: Material) -> Material:
	var nom := d_origine.resource_name
	if nom.begins_with("eclair") or nom.begins_with("coeur"):
		var brins := ShaderMaterial.new()
		brins.shader = BRINS
		brins.set_shader_parameter("plein", 1.0 if nom.begins_with("coeur") else 0.0)
		_retenir(brins, 1.0)
		return brins
	var matiere := d_origine.duplicate() as StandardMaterial3D
	# Tout près de la caméra, il s'efface en pointillé, comme la foudre qui le couvre.
	matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	matiere.distance_fade_min_distance = 2.0
	matiere.distance_fade_max_distance = 4.0
	if matiere.emission_enabled:  # les cassures
		matiere.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_retenir(matiere, matiere.emission_energy_multiplier)
	elif nom.contains("sword"):
		matiere.next_pass = _lame
	elif charge != Formes.RIEN:
		matiere.next_pass = _matiere
	return matiere


func _retenir(matiere: Material, force: float) -> void:
	_lueurs.append(matiere)
	_forces.append(force)


# « modele_m » est la hauteur du modèle, foudre du col comprise ; absente, on la mesure.
func _mettre_a_la_taille(modele: Node3D) -> void:
	if _r.has("modele_m"):
		_echelle = taille / float(_r["modele_m"])
		modele.scale = Vector3.ONE * _echelle
		return
	var boite := AABB()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var ici: AABB = modele.global_transform.affine_inverse() * maille.global_transform * maille.get_aabb()
		boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
	if boite.size.y > 0.0001:
		_echelle = taille / boite.size.y
		modele.scale = Vector3.ONE * _echelle
		modele.position.y = -boite.position.y * _echelle
