extends Node
## =============================================================================
## signes_tisseombre.gd — Ce qu'on voit du Tisseombre : le corps, la fumée, les fils
## =============================================================================
## Posé par tisseombre.gd, dont il suit les signaux ; rien ici ne touche au jeu.
## Une seule règle le distingue d'une attaque ennemie : rien au sol, jamais une zone,
## jamais de lumière. Tout est sur lui, sur sa cible, ou un fil entre les deux.
## Coût tenu : FILS rubans au plus (un dessin chacun), FUMEES petites bouffées collées au
## corps, et un passage de plus sur son corps pendant la forme.
## Dispersion : il se fond dans une brume noire et violette. Une bouffée qui s'ouvre à
## l'entrée et à la sortie, une brume épaisse tout le temps, et son corps presque mangé.
## Deux teintes : le noir se lit de jour, le violet pâle de nuit.
## Le Trait du Vide et la Malédiction ont d'autres dessins à choisir (effets_vide.gd,
## data/effets_vide.json) : tant que la version choisie est « aujourdhui », rien ne change ici.
## Déferlante, seule exception à « jamais une zone » : une vague de fumée noire et violette
## qui roule depuis la cible jusqu'au bord de son rayon et monte haut, pour se lire de loin.

const Tisseombre := preload("res://scripts/tisseombre.gd")
const FilOmbre := preload("res://scripts/fil_ombre.gd")
const Robe := preload("res://scripts/robe_tisseombre.gd")
const EffetsVide := preload("res://scripts/effets_vide.gd")
const CORPS := preload("res://scripts/corps_ombre.gdshader")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const FILS := 6
const FUMEES := 14            # dans la forme ; autant de plus pendant L'Abandon
const FUMEES_MAUDIT := 5      # sur chaque ennemi rongé
const TAILLE_FUMEE := 0.65    # m
## La force du corps mangé : à l'entrée, puis au bout de MANGE_S secondes.
const MANGE := Vector2(0.35, 0.8)
const MANGE_S := 40.0
## La puissance en plus où ses veines luisent nettement (0,8 : +80 %).
const VEINES_NETTES := 0.8
const BRUME := 30             # par teinte, pendant Dispersion
const BOUFFEE := 40           # à l'entrée et à la sortie
const TAILLE_BRUME := 1.1     # m
const MANGE_DISPERSE := 0.95  # son corps, dispersé
const VAGUE := 70             # bouffées par teinte, à chaque Déferlante
const TAILLE_VAGUE := 2.2     # m

var _regles: Node
var _joueur: CharacterBody3D
var _couleurs: Dictionary
var _corps := ShaderMaterial.new()
var _douce := ShaderMaterial.new()
var _habilles: Array = []     # [morceau du corps, ce qu'il portait par-dessus]
var _fumees: Array[CPUParticles3D] = []
var _rongeurs: Array = []     # [fumée, l'ennemi maudit]
var _fils: Array = []
var _robe: RefCounted         # null si le héros n'a pas de cape
var _brume: Array[CPUParticles3D] = []  # noire puis violette, pendant Dispersion
var effets: EffetsVide         # les dessins à choisir du trait et de la malédiction


func _init() -> void:
	name = "Signes"


func _ready() -> void:
	_regles = get_parent()
	_joueur = _regles._joueur
	_couleurs = Tisseombre.reglages()["couleurs"]
	_corps.shader = CORPS
	_corps.set_shader_parameter("coeur", Color(str(_couleurs["coeur"])))
	_corps.set_shader_parameter("bord", Color(str(_couleurs["bord"])))
	_corps.set_shader_parameter("veine_pale", Color(str(_couleurs["veine"])))
	_douce.shader = DOUCE
	_douce.set_shader_parameter("image", FUMEE)
	_robe = Robe.poser(_joueur, Tisseombre.reglages()["robe"], Color(str(_couleurs["coeur"])))
	for i in 2:
		_fumees.append(_fumee(_joueur, FUMEES))
	for teinte: String in ["coeur", "veine"]:
		_brume.append(_nuee(BRUME, teinte, false))
	effets = EffetsVide.new()
	add_child(effets)
	_regles.etat_change.connect(_sur_etat)
	_regles.dispersion.connect(_sur_dispersion)
	_regles.maudit.connect(_sur_maudit)
	_regles.deferle.connect(_sur_deferlante)
	_regles.empile.connect(_sur_empile)
	_regles.frappe_du_dernier_mot.connect(func(cible: Node3D) -> void: _tendre(cible, 0.6, 0.55))


func _exit_tree() -> void:
	_deshabiller()
	if _robe != null:
		_robe.retirer()
	for reste in _fumees + _brume + _rongeurs.map(func(r: Array): return r[0]) + _fils:
		if is_instance_valid(reste):
			reste.queue_free()


func _sur_etat(etat: int) -> void:
	var en_forme: bool = _regles.en_forme()
	_fumees[0].emitting = en_forme
	_fumees[1].emitting = etat == Tisseombre.Etat.ABANDON
	if not en_forme and not _regles.disperse():
		_deshabiller()
		if _robe != null:
			_robe.avancer(0.0)
	elif _habilles.is_empty():
		_habiller()


func _process(_delta: float) -> void:
	var part := clampf(_regles.temps_compte() / MANGE_S, 0.0, 1.0)
	if _regles.disperse():
		_corps.set_shader_parameter("force", MANGE_DISPERSE)
	elif _regles.en_forme():
		_corps.set_shader_parameter("force", lerpf(MANGE.x, MANGE.y, part))
	if _regles.en_forme():
		_corps.set_shader_parameter("veines", clampf((_regles.puissance() - 1.0) / VEINES_NETTES, 0.0, 1.0))
		if _robe != null:
			_robe.avancer(part)
	for r: Array in _rongeurs.duplicate():
		if not is_instance_valid(r[0]) or not is_instance_valid(r[1]) or not _regles.est_maudit(r[1]):
			_rongeurs.erase(r)
			if is_instance_valid(r[0]):
				r[0].queue_free()


# Le corps que l'on voit : le chevalier caché dessous n'a plus aucune couche.
func _habiller() -> void:
	for piece: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		# La robe se défait toute seule : un voile par-dessus boucherait ses déchirures.
		if piece.layers != 0 and piece.get_parent() is Skeleton3D and not (_robe != null and _robe.porte(piece)):
			_habilles.append([piece, piece.material_overlay])
			piece.material_overlay = _corps


func _deshabiller() -> void:
	for h: Array in _habilles:
		if is_instance_valid(h[0]):
			h[0].material_overlay = h[1]
	_habilles.clear()


func _fumee(sur: Node3D, nombre: int) -> CPUParticles3D:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * TAILLE_FUMEE
	carre.material = _douce
	var fumee := CPUParticles3D.new()
	fumee.emitting = false
	fumee.mesh = carre
	fumee.amount = nombre
	fumee.lifetime = 1.1
	fumee.local_coords = false
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fumee.emission_box_extents = Vector3(0.36, 0.8, 0.28)
	fumee.position = Vector3(0.0, 0.95, 0.0)
	fumee.direction = Vector3.UP
	fumee.spread = 40.0
	fumee.gravity = Vector3(0.0, 0.5, 0.0)
	fumee.initial_velocity_min = 0.1
	fumee.initial_velocity_max = 0.5
	fumee.angle_max = 360.0
	fumee.scale_amount_min = 0.5
	fumee.color = Color(Color(str(_couleurs["fumee"])), 0.55)
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fondu.add_point(0.25, Color.WHITE)
	fumee.color_ramp = fondu
	sur.add_child(fumee)
	return fumee


# --- Dispersion -----------------------------------------------------------------------

func _sur_dispersion(oui: bool) -> void:
	for teinte: String in ["coeur", "veine"]:
		var bouffee := _nuee(BOUFFEE, teinte, true)
		bouffee.finished.connect(bouffee.queue_free)
		bouffee.emitting = true
	for brume: CPUParticles3D in _brume:
		brume.emitting = oui
	if oui and _habilles.is_empty():
		_habiller()
	elif not oui and not _regles.en_forme():
		_deshabiller()


# Une brume autour de lui, plus large que la fumée de la forme. [param jaillit] : une seule
# bouffée qui s'ouvre vite, sinon une brume qui roule sur lui tant qu'elle émet.
func _nuee(nombre: int, teinte: String, jaillit: bool) -> CPUParticles3D:
	var brume := _fumee(_joueur, nombre)
	brume.mesh.size = Vector2.ONE * TAILLE_BRUME
	brume.color = Color(Color(str(_couleurs[teinte])), 0.8 if teinte == "coeur" else 0.45)
	brume.emission_box_extents = Vector3(0.55, 0.9, 0.55)
	brume.scale_amount_max = 1.6
	brume.lifetime = 0.9 if jaillit else 1.4
	if jaillit:
		brume.one_shot = true
		brume.explosiveness = 0.85
		brume.direction = Vector3.ZERO
		brume.spread = 180.0
		brume.initial_velocity_min = 1.6
		brume.initial_velocity_max = 3.2
		brume.damping_min = 3.0
		brume.damping_max = 4.0
	else:
		brume.gravity = Vector3(0.0, 0.25, 0.0)
		brume.tangential_accel_min = 0.6
		brume.tangential_accel_max = 1.4
	return brume


# Une fois : elle naît en anneau serré autour de la cible, file vers le bord du rayon en
# ralentissant, roule sur elle-même et s'élève. Rien de plat : des bouffées en volume.
func _sur_deferlante(ou: Vector3, rayon: float) -> void:
	for teinte: String in ["coeur", "veine"]:
		var vague := _fumee(_joueur.get_parent(), VAGUE)
		vague.top_level = true
		vague.global_position = ou + Vector3.UP * 0.6
		vague.mesh.size = Vector2.ONE * TAILLE_VAGUE
		vague.color = Color(Color(str(_couleurs[teinte])), 0.85 if teinte == "coeur" else 0.5)
		vague.one_shot = true
		vague.explosiveness = 0.9
		vague.lifetime = 1.6
		vague.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		vague.emission_ring_axis = Vector3.UP
		vague.emission_ring_radius = 0.8
		vague.emission_ring_inner_radius = 0.3
		vague.emission_ring_height = 0.8
		vague.direction = Vector3(1.0, 0.25, 0.0)
		vague.spread = 180.0
		vague.flatness = 0.7
		# Freinée, elle s'arrête vers le bord du rayon.
		vague.initial_velocity_min = rayon * 1.3
		vague.initial_velocity_max = rayon * 1.7
		vague.damping_min = rayon * 1.0
		vague.damping_max = rayon * 1.2
		vague.gravity = Vector3(0.0, 1.2 if teinte == "coeur" else 1.8, 0.0)
		vague.scale_amount_min = 0.7
		vague.scale_amount_max = 1.8
		vague.angular_velocity_min = -60.0
		vague.angular_velocity_max = 60.0
		vague.finished.connect(vague.queue_free)
		vague.emitting = true


# Plus de charges, plus de fumée sur lui : elles se lisent de loin.
func _sur_empile(cible: Node3D, charges: int) -> void:
	for r: Array in _rongeurs:
		if is_instance_valid(r[0]) and r[1] == cible:
			r[0].amount = FUMEES_MAUDIT * charges
			r[0].scale_amount_min = 0.5 + 0.25 * (charges - 1)


func _sur_maudit(cible: Node3D) -> void:
	if effets.neuve(Tisseombre.MALEDICTION):
		if effets.garde_le_fil():
			_tendre(cible, 0.5, 0.32)
		effets.maudire(cible)
		return
	_tendre(cible, 0.5, 0.32)
	var fumee := _fumee(cible, FUMEES_MAUDIT)
	fumee.emitting = true
	_rongeurs.append([fumee, cible])


func _tendre(cible: Node3D, duree: float, largeur: float) -> void:
	_fils = _fils.filter(func(f) -> bool: return is_instance_valid(f))
	if _fils.size() >= FILS:
		_fils.pop_front().queue_free()
	var fil := FilOmbre.tendre(_joueur, cible, duree, largeur, _couleurs)
	_joueur.get_parent().add_child(fil)
	_fils.append(fil)
