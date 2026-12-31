extends Node
## =============================================================================
## effets_vide.gd — Les nouveaux dessins du Trait du Vide et de la Malédiction
## =============================================================================
## Posé par signes_tisseombre.gd. Rien ici ne touche au jeu : seulement des particules de
## Godot (CPUParticles3D, un dessin par nuée) et une matière, vide_fumee.gdshader, partagée
## par toutes les nuées qui ont la même image et le même liseré.
## Les versions et tous leurs nombres sont dans data/effets_vide.json. « aujourdhui » : rien
## n'est dessiné ici, signes_tisseombre.gd garde ses dessins d'avant.
## Les planches animées de Unity Labs (CC0) déjà dans le jeu sont nommées dans « planches ».
## Pour chaque sort : la préparation dans la main, le vol, l'impact, et ce qui reste sur la
## cible. Au-delà de « lointain_m » de la caméra, ce qui reste sur une cible ne se dessine plus.

const Tisseombre := preload("res://scripts/tisseombre.gd")
const Projectile := preload("res://scripts/projectile.gd")
const MATIERE := preload("res://scripts/vide_fumee.gdshader")
const CORPS := preload("res://scripts/corps_ombre.gdshader")
const CHEMIN := "res://scripts/bdd/data/effets_vide.json"
const IMAGES := "res://assets/effets/particules/%s.png"
const PLANCHES := "res://assets/effets/%s"
const AUJOURDHUI := "aujourdhui"
const HAUTEUR_CIBLE := 1.8
const MAINS := ["handslot.r", "hand.r", "wrist.r"]

static var _donnees := {}
static var _matieres := {}     # image + liseré -> ShaderMaterial, partagées
static var _bruit: NoiseTexture2D

var _regles: Node
var _joueur: CharacterBody3D
var _forcees := {}             # sort -> version, pour les films (outils/film_sorts_vide.gd)
var _preparation: CPUParticles3D
var _en_vol: Array = []        # [nuée, projectile, sa place à l'image d'avant]
var _restes: Array = []        # [nuée, cible] : sur les maudits
var _rongees: Array = []       # [morceau, ce qu'il portait par-dessus, cible]
var _corps: ShaderMaterial
var _squelette: Skeleton3D
var _main := -1


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


func _init() -> void:
	name = "EffetsVide"


func _ready() -> void:
	_regles = get_parent().get_parent()
	_joueur = _regles._joueur
	get_tree().node_added.connect(_sur_noeud)
	for s: Skeleton3D in _joueur.find_children("*", "Skeleton3D", true, false):
		for os: String in MAINS:
			if s.find_bone(os) >= 0:
				_squelette = s
				_main = s.find_bone(os)
				break
		if _squelette != null:
			break


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_sur_noeud):
		get_tree().node_added.disconnect(_sur_noeud)
	for r: Array in _restes:
		if is_instance_valid(r[0]):
			r[0].queue_free()
	for v: Array in _en_vol:
		if is_instance_valid(v[0]):
			v[0].queue_free()
	if is_instance_valid(_preparation):
		_preparation.queue_free()
	_rendre_les_corps(null)


## La version jouée pour [param sort] : celle des données, ou celle qu'un film impose.
func version(sort: String) -> String:
	return _forcees.get(sort, str(donnees()["choisies"].get(sort, AUJOURDHUI)))


func forcer(sort: String, nom: String) -> void:
	_forcees[sort] = nom


func neuve(sort: String) -> bool:
	return version(sort) != AUJOURDHUI and donnees()["versions"].get(sort, {}).has(version(sort))


func _fiche(sort: String) -> Dictionary:
	return donnees()["versions"][sort][version(sort)]


func _process(_delta: float) -> void:
	_suivre_la_preparation()
	for v: Array in _en_vol.duplicate():
		if not is_instance_valid(v[0]):
			_en_vol.erase(v)
		elif is_instance_valid(v[1]) and v[1].is_inside_tree():
			_etirer(v[0], v[2], v[1].global_position)
			v[2] = v[1].global_position
		else:
			_eteindre(v[0])
			_en_vol.erase(v)
	var camera := get_viewport().get_camera_3d()
	var loin := float(donnees()["lointain_m"])
	for r: Array in _restes.duplicate():
		if not is_instance_valid(r[0]) or not is_instance_valid(r[1]) or not _regles.est_maudit(r[1]):
			_restes.erase(r)
			if is_instance_valid(r[0]):
				_eteindre(r[0])
			if is_instance_valid(r[1]):
				_rendre_les_corps(r[1])
		elif camera != null:
			r[0].visible = camera.global_position.distance_to(r[1].global_position) < loin


# --- Le Trait du Vide ------------------------------------------------------------------

# Pendant l'incantation du trait : la fumée se ramasse dans sa main.
func _suivre_la_preparation() -> void:
	var combat: Node = _regles._combat
	var prepare: bool = combat.incante() and combat._incantation.get("id", "") == Tisseombre.TRAIT \
		and neuve(Tisseombre.TRAIT)
	if prepare and not is_instance_valid(_preparation):
		var fiche: Dictionary = _fiche(Tisseombre.TRAIT)
		if fiche.has("preparation"):
			_preparation = nuee(fiche["preparation"], _main_du_heros())
			_noter("trait du Vide « %s » : préparation dans la main" % version(Tisseombre.TRAIT))
	if is_instance_valid(_preparation):
		if prepare:
			_preparation.global_position = _main_du_heros()
		elif _preparation.emitting:
			_eteindre(_preparation)
			_preparation = null


# Un tir du héros entre dans l'arbre, avant son _ready : on prend sa traînée à sa place.
func _sur_noeud(noeud: Node) -> void:
	if not noeud is Projectile or noeud.sort != Tisseombre.TRAIT or not noeud.is_in_group("projectiles_joueur") \
			or not neuve(Tisseombre.TRAIT) or _regles._combat.facon != _regles:
		return
	if not bool(_fiche(Tisseombre.TRAIT).get("trainee", false)):
		noeud.dessinee_ailleurs = true
	noeud.arrive.connect(_trait_arrive.bind(noeud))
	_suivre_le_trait.call_deferred(noeud)


# Hors de l'entrée dans l'arbre : son parent ne prend pas d'enfant pendant ce temps.
func _suivre_le_trait(trait_: Node3D) -> void:
	var fiche: Dictionary = _fiche(Tisseombre.TRAIT)
	if is_instance_valid(trait_) and trait_.is_inside_tree() and fiche.has("vol"):
		_en_vol.append([nuee(fiche["vol"], trait_.global_position), trait_, trait_.global_position])


func _trait_arrive(point: Vector3, trait_: Node3D) -> void:
	var cible: Node3D = trait_.cible if is_instance_valid(trait_.cible) else null
	var fiche: Dictionary = _fiche(Tisseombre.TRAIT)
	for impact: Dictionary in fiche.get("impact", []):
		nuee(impact, point)
	if cible != null and fiche.has("reste"):
		nuee(fiche["reste"], _sur(cible, float(fiche["reste"].get("au_pied", 0.6))))
	_noter("trait du Vide « %s » : impact en %s%s" % [version(Tisseombre.TRAIT), _lieu(point),
		", sur " + str(cible.name) if cible != null else ""])


# --- La Malédiction --------------------------------------------------------------------

## Une cible vient d'être maudite : la fumée part de sa main, l'enveloppe, et reste sur elle.
func maudire(cible: Node3D) -> void:
	var fiche: Dictionary = _fiche(Tisseombre.MALEDICTION)
	var main := _main_du_heros()
	if fiche.has("preparation"):
		nuee(fiche["preparation"], main)
	var arrivee := _sur(cible, 0.55)
	var attente := 0.0
	if fiche.has("vol"):
		var vol := nuee(fiche["vol"], main)
		attente = main.distance_to(arrivee) / float(fiche["vol"].get("vitesse_vol_m_s", 28.0))
		var trajet := create_tween()
		trajet.tween_method(_porter.bind(vol, main, cible), 0.0, 1.0, attente)
		trajet.tween_callback(_eteindre.bind(vol))
	if attente > 0.0:
		await get_tree().create_timer(attente, false).timeout
	if not is_instance_valid(cible) or not cible.is_inside_tree():
		return
	for impact: Dictionary in fiche.get("impact", []):
		nuee(impact, _sur(cible, float(impact.get("au_pied", 0.55))))
	if fiche.has("reste") and _regles.est_maudit(cible):
		for r: Array in _restes:
			if r[1] == cible and is_instance_valid(r[0]):
				return
		var reste := nuee(fiche["reste"], Vector3.ZERO, cible)
		reste.position = Vector3.UP * HAUTEUR_CIBLE * float(fiche["reste"].get("au_pied", 0.0))
		_restes.append([reste, cible])
	if float(fiche.get("corps", 0.0)) > 0.0:
		_ronger_le_corps(cible, float(fiche["corps"]))
	_noter("malédiction « %s » : posée sur %s en %s" % [version(Tisseombre.MALEDICTION), cible.name,
		_lieu(cible.global_position)])


# Le trait fait plus d'un mètre par image : sa nuée s'étire sur tout le chemin fait depuis
# l'image d'avant, sinon elle sèmerait une bouffée par image, en pointillés.
func _etirer(n: CPUParticles3D, avant: Vector3, ici: Vector3) -> void:
	var chemin := ici - avant
	if chemin.length() < 0.05:
		n.global_position = ici
		return
	n.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	n.emission_box_extents = Vector3(0.05, 0.05, chemin.length() * 0.5)
	n.global_transform = Transform3D(Basis.looking_at(chemin, Vector3.UP if absf(chemin.normalized().y) < 0.99 else Vector3.RIGHT),
		avant + chemin * 0.5)


# La nuée du vol, de sa main à la cible, en arc.
func _porter(t: float, vol: CPUParticles3D, depart: Vector3, cible: Node3D) -> void:
	if is_instance_valid(vol) and is_instance_valid(cible):
		var ici := depart.lerp(_sur(cible, 0.55), t) + Vector3.UP * sin(t * PI) * 0.6
		_etirer(vol, vol.get_meta(&"avant", depart), ici)
		vol.set_meta(&"avant", ici)


## Dernier mot vient de frapper [param cible] : une fumée courte, qui ne la cache pas.
func dernier_mot(cible: Node3D) -> void:
	if not is_instance_valid(cible) or not cible.is_inside_tree():
		return
	for impact: Dictionary in _fiche(Tisseombre.DERNIER_MOT).get("impact", []):
		nuee(impact, _sur(cible, float(impact.get("au_pied", 0.6))))
	_noter("dernier mot « %s » : impact sur %s en %s" % [version(Tisseombre.DERNIER_MOT), cible.name,
		_lieu(cible.global_position)])


## Vrai si le fil d'ombre d'avant reste tendu vers la cible maudite.
func garde_le_fil() -> bool:
	return not neuve(Tisseombre.MALEDICTION) or bool(_fiche(Tisseombre.MALEDICTION).get("fil", true))


# Son corps noircit, veiné de violet, tant qu'il est maudit : un passage de plus sur lui.
func _ronger_le_corps(cible: Node3D, force: float) -> void:
	if _corps == null:
		var couleurs: Dictionary = Tisseombre.reglages()["couleurs"]
		_corps = ShaderMaterial.new()
		_corps.shader = CORPS
		_corps.set_shader_parameter("coeur", Color(str(couleurs["coeur"])))
		_corps.set_shader_parameter("bord", Color(str(couleurs["bord"])))
		_corps.set_shader_parameter("veine_pale", Color(str(couleurs["veine"])))
		_corps.set_shader_parameter("force", force)
	for piece: MeshInstance3D in cible.find_children("*", "MeshInstance3D", true, false):
		if piece.visible and piece.get_parent() is Skeleton3D:
			_rongees.append([piece, piece.material_overlay, cible])
			piece.material_overlay = _corps


func _rendre_les_corps(cible) -> void:
	for r: Array in _rongees.duplicate():
		if cible == null or not is_instance_valid(r[2]) or r[2] == cible:
			if is_instance_valid(r[0]):
				r[0].material_overlay = r[1]
			_rongees.erase(r)


# --- Les nuées -------------------------------------------------------------------------

## Une nuée de [param fiche] (« _nuee » des données), en [param ou] dans le monde, ou sous
## [param sur] (elle le suit ; ses grains, eux, restent où ils sont nés).
func nuee(fiche: Dictionary, ou: Vector3, sur: Node3D = null) -> CPUParticles3D:
	var carre := QuadMesh.new()
	carre.material = _matiere(fiche)
	var n := CPUParticles3D.new()
	n.mesh = carre
	n.amount = int(fiche["nombre"])
	n.lifetime = float(fiche["vie_s"])
	n.local_coords = false
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.one_shot = bool(fiche.get("une_fois", false))
	n.explosiveness = float(fiche.get("explosif", 0.0))
	match str(fiche.get("forme", "point")):
		"sphere":
			n.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			n.emission_sphere_radius = float(fiche.get("rayon_m", 0.2))
		"anneau":
			n.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			n.emission_ring_axis = Vector3.UP
			n.emission_ring_radius = float(fiche.get("rayon_m", 0.4))
			n.emission_ring_inner_radius = float(fiche.get("rayon_m", 0.4)) * 0.75
			n.emission_ring_height = 0.05
		_:
			n.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	var d: Array = fiche.get("direction", [0, 0, 1])
	n.direction = Vector3(d[0], d[1], d[2])
	n.spread = float(fiche.get("ouverture", 0.0))
	var g: Array = fiche.get("gravite", [0, 0, 0])
	n.gravity = Vector3(g[0], g[1], g[2])
	var v: Array = fiche.get("vitesse", [0.0, 0.0])
	n.initial_velocity_min = float(v[0])
	n.initial_velocity_max = float(v[1])
	n.damping_min = float(fiche.get("frein", 0.0))
	n.damping_max = float(fiche.get("frein", 0.0))
	n.tangential_accel_min = float(fiche.get("tourne", 0.0))
	n.tangential_accel_max = float(fiche.get("tourne", 0.0))
	n.radial_accel_min = float(fiche.get("aspire", 0.0))
	n.radial_accel_max = float(fiche.get("aspire", 0.0))
	n.angle_max = 360.0
	n.angular_velocity_min = float(fiche.get("rotation", 0.0)) * 0.6
	n.angular_velocity_max = float(fiche.get("rotation", 0.0))
	var t: Array = fiche["taille_m"]
	n.scale_amount_min = float(t[0])
	n.scale_amount_max = float(t[1])
	var grandit: Array = fiche.get("grandit", [1.0, 1.0])
	var courbe := Curve.new()
	courbe.max_value = maxf(float(grandit[0]), float(grandit[1]))
	courbe.add_point(Vector2(0.0, float(grandit[0])))
	courbe.add_point(Vector2(1.0, float(grandit[1])))
	n.scale_amount_curve = courbe
	n.color = Color(Color(str(fiche["couleur"])), float(fiche.get("opacite", 1.0)))
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fondu.add_point(0.08, Color.WHITE)
	fondu.add_point(0.7, Color.WHITE)
	n.color_ramp = fondu
	n.emitting = false
	if sur != null:
		sur.add_child(n)
	else:
		_joueur.get_parent().add_child(n)
		n.global_position = ou
	if n.one_shot:
		n.finished.connect(n.queue_free)
	var retard := float(fiche.get("retard_s", 0.0))
	if retard > 0.0:
		get_tree().create_timer(retard, false).timeout.connect(func() -> void:
			if is_instance_valid(n):
				n.emitting = true)
	else:
		n.emitting = true
	return n


func _matiere(fiche: Dictionary) -> ShaderMaterial:
	var cle := "%s|%s|%s|%s|%s" % [fiche["image"], fiche.get("lisere", ""), fiche.get("force_lisere", 0.9),
		fiche.get("ronge", 0.55), fiche.get("relief", 1.0)]
	if _matieres.has(cle):
		return _matieres[cle]
	if _bruit == null:
		_bruit = NoiseTexture2D.new()
		_bruit.width = 128
		_bruit.height = 128
		_bruit.seamless = true
		var bruit := FastNoiseLite.new()
		bruit.frequency = 0.035
		bruit.fractal_octaves = 4
		_bruit.noise = bruit
	var m := ShaderMaterial.new()
	m.shader = MATIERE
	var planche: Array = donnees().get("planches", {}).get(str(fiche["image"]), [])
	if planche.is_empty():
		m.set_shader_parameter("image", load(IMAGES % fiche["image"]))
	else:
		m.set_shader_parameter("image", load(PLANCHES % planche[0]))
		m.set_shader_parameter("cases", Vector2(planche[1][0], planche[1][1]))
		m.set_shader_parameter("transparence", 1.0)
		m.set_shader_parameter("force_relief", float(fiche.get("relief", 1.0)))
	m.set_shader_parameter("bruit", _bruit)
	if fiche.has("lisere"):
		m.set_shader_parameter("lisere", Color(str(fiche["lisere"])))
	m.set_shader_parameter("force_lisere", float(fiche.get("force_lisere", 0.9)))
	m.set_shader_parameter("ronge", float(fiche.get("ronge", 0.55)))
	_matieres[cle] = m
	return m


# Une nuée qui n'émet plus, puis disparaît quand ses derniers grains sont morts.
func _eteindre(n: CPUParticles3D) -> void:
	if not is_instance_valid(n) or not n.emitting and n.one_shot:
		return
	n.emitting = false
	get_tree().create_timer(n.lifetime + 0.1, false).timeout.connect(func() -> void:
		if is_instance_valid(n):
			n.queue_free())


func _main_du_heros() -> Vector3:
	if is_instance_valid(_squelette):
		return (_squelette.global_transform * HerosVisible.pose(_squelette, _squelette.get_bone_name(_main))).origin
	return _joueur.global_position + Vector3.UP * 1.3 + _joueur.devant() * 0.4


func _sur(cible: Node3D, part: float) -> Vector3:
	return cible.global_position + Vector3.UP * HAUTEUR_CIBLE * part


func _lieu(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


func _noter(texte: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("tisseombre", texte)
