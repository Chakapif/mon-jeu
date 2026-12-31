extends Node3D
## =============================================================================
## tornade.gd — Une tornade du duel contre Vorndrak : du sol jusqu'au-dessus de lui
## =============================================================================
## Posée et menée par tornades.gd. Elle naît du sol (le vent se lève d'abord, « annonce »),
## vit, dérive lentement, puis s'éteint. Qui entre dans sa colonne en planant est aspiré en
## tournant autour de son axe, vite, jusqu'en haut ; une touche de course tenue l'en écarte,
## et passé le bord il repart en planant, avec un petit bond. Un héros à pied n'est pas
## aspiré : blessé, il est projeté loin de l'axe (pour redécoller : souffle_chaud.gd).
## Même famille que les courants d'air du Griffon (boss_final/air/courant_air.gd) : le
## joueur emporté n'a plus sa physique (player.gd arrêté), le reste du héros marche
## (sorts, tir, bouclier). Ici pas de trajet fixé : c'est lui qui choisit quand sortir.
## Réglages : bdd/data/tornades.json.

signal nee
signal eteinte(pourquoi: String)
signal entree(joueur: Node3D)
## [param montee] : mètres gagnés dedans.
signal sortie(joueur: Node3D, montee: float)
## Venu à pied : blessé de [param part] de sa vie, jeté à [param loin] mètres.
signal jete(joueur: Node3D, part: float, loin: float)

enum Etat { ANNONCE, VIVE, ETEINTE }

const Vent := preload("res://scripts/boss_final/air/courant_air.gd")
const CLIP := "vol/Jump_Idle"   # chargé par vol_plane.gd

var reglages: Dictionary
var etat := Etat.ETEINTE
## Ceux qu'elle peut prendre.
var joueurs: Array = []
## Où elle va, à plat ; tornades.gd la fait dériver.
var vers := Vector3.ZERO
## Hauteur du sol sous un point (tornades.gd) : (Vector3) -> float.
var sol: Callable
## Secondes depuis le début de son état.
var temps := 0.0
## Combien de temps elle vivra (tornades.gd la tire au sort).
var vie_s := 60.0

var _portes := {}     # joueur -> [angle, écart à l'axe, hauteur d'entrée]
var _lache := {}      # joueur -> secondes avant de pouvoir le reprendre
var _jetes := {}      # joueur -> [départ, arrivée, part du vol faite]
var _colonne: Node3D
var _poussiere: CPUParticles3D
var _debris: CPUParticles3D
var _pied: CPUParticles3D
var _bord: CPUParticles3D
var _repere: MeshInstance3D
var _eclair: OmniLight3D
var _lueurs: Array[MeshInstance3D] = []   # l'éclair vu dans la colonne
var _avant_l_eclair := 3.0
var _eclair_reste := 0.0
var _hasard := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	_hasard.randomize()
	_colonne = Node3D.new()
	_colonne.name = "Colonne"
	add_child(_colonne)
	_poussiere = _particules(int(reglages["poussiere"]), 6.0, 0.35, Color(reglages["couleur"]))
	_colonne.add_child(_poussiere)
	_debris = _particules(int(reglages["debris"]), 0.6, 1.0, Color(reglages["pied_couleur"]).darkened(0.35), true)
	_colonne.add_child(_debris)
	# Le bord, plus clair : la lune l'accroche, elle se découpe sur le ciel de nuit.
	_bord = _particules(int(reglages["bord"]), 7.0, 0.3, Color(reglages["bord_couleur"]), false, 1.0)
	_colonne.add_child(_bord)
	_pied = _particules_du_pied()
	add_child(_pied)
	_repere = _cercle_au_sol()
	add_child(_repere)
	for k in 3:
		var lueur := MeshInstance3D.new()
		lueur.mesh = _tache(float(reglages["eclair_m"]) * (1.0 - 0.25 * k) * 2.0, true)
		lueur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lueur.visible = false
		_colonne.add_child(lueur)
		_lueurs.append(lueur)
	_eclair = OmniLight3D.new()
	_eclair.light_color = Color(0.72, 0.78, 1.0)
	_eclair.omni_range = 30.0
	_eclair.light_energy = 0.0
	_eclair.shadow_enabled = false
	add_child(_eclair)
	_montrer()


## Le pied de la colonne, sur le sol.
func pied() -> Vector3:
	return global_position


## Le haut de la colonne.
func sommet() -> float:
	return global_position.y + float(reglages["hauteur_m"])


func vive() -> bool:
	return etat == Etat.VIVE


func porte(joueur: Node3D) -> bool:
	return _portes.has(joueur)


func portes() -> Array:
	return _portes.keys()


## Vrai si [param point] est dans la colonne.
func dedans(point: Vector3, marge := 0.0) -> bool:
	var ecart := point - global_position
	return Vector2(ecart.x, ecart.z).length() <= float(reglages["rayon_m"]) + marge \
		and ecart.y >= -1.5 and point.y <= sommet()


## Le vent se lève au sol, là où elle va naître.
func annoncer(ou: Vector3) -> void:
	global_position = ou
	etat = Etat.ANNONCE
	temps = 0.0
	_montrer()


## Un éclair tout de suite (photos).
func eclairer() -> void:
	_avant_l_eclair = 0.0


func eteindre(pourquoi: String) -> void:
	if etat == Etat.ETEINTE:
		return
	tout_lacher()
	etat = Etat.ETEINTE
	temps = 0.0
	_montrer()
	eteinte.emit(pourquoi)


func _physics_process(delta: float) -> void:
	temps += delta
	if etat == Etat.ANNONCE and temps >= float(reglages["annonce_s"]):
		etat = Etat.VIVE
		temps = 0.0
		_montrer()
		nee.emit()
	if etat == Etat.VIVE:
		var plat := global_position + vers * delta
		var y: float = sol.call(plat) if sol.is_valid() else global_position.y
		global_position = Vector3(plat.x, y, plat.z)
	for joueur: Node3D in _lache.keys():
		_lache[joueur] -= delta
		if _lache[joueur] <= 0.0:
			_lache.erase(joueur)
	if etat == Etat.VIVE:
		for joueur: Node3D in joueurs:
			if is_instance_valid(joueur) and not porte(joueur) and not _lache.has(joueur) \
					and not _jetes.has(joueur) and dedans(joueur.global_position) and _libre(joueur):
				if planant(joueur):
					_emporter(joueur)
				else:
					_jeter(joueur)
	for joueur: Node3D in _portes.keys():
		_porter(joueur, delta)
	for joueur: Node3D in _jetes.keys():
		_voler_jete(joueur, delta)


func _process(delta: float) -> void:
	_colonne.rotate_y(TAU * float(reglages["tours_par_s"]) * delta)
	# Le cercle au sol respire : ici, on est pris.
	var cercle := _repere.material_override as StandardMaterial3D
	cercle.albedo_color.a = (0.35 if etat == Etat.ANNONCE else 0.55) + 0.2 * sin(temps * 3.0)
	if etat != Etat.VIVE:
		_eclair.light_energy = 0.0
		for lueur in _lueurs:
			lueur.visible = false
		return
	_avant_l_eclair -= delta
	if _avant_l_eclair <= 0.0:
		var entre: Array = reglages["eclair_s"]
		_avant_l_eclair = _hasard.randf_range(float(entre[0]), float(entre[1]))
		_eclair_reste = 0.25
		_eclair.position = Vector3(0.0, _hasard.randf_range(20.0, float(reglages["hauteur_vue_m"]) * 0.7), 0.0)
		# Une lueur, et deux plus petites au-dessus et au-dessous : un éclair qui court dedans.
		for k in _lueurs.size():
			_lueurs[k].position = _eclair.position + Vector3(_hasard.randf_range(-1.5, 1.5),
				(k - 1) * float(reglages["eclair_m"]) * 0.9, _hasard.randf_range(-1.5, 1.5))
	_eclair_reste = maxf(_eclair_reste - delta, 0.0)
	# Sourd : deux battements, jamais un flash plein.
	var force := absf(sin(_eclair_reste * 25.0)) if _eclair_reste > 0.0 else 0.0
	_eclair.light_energy = 2.5 * force
	for lueur in _lueurs:
		lueur.visible = force > 0.05
		var matiere := (lueur.mesh as PrimitiveMesh).material as StandardMaterial3D
		matiere.albedo_color.a = force


# Mort, ou déjà emporté par autre chose (un courant, une scène) : non.
func _libre(joueur: Node3D) -> bool:
	var combat := joueur.get_node_or_null("CombatJoueur")
	return joueur.is_physics_processing() and (combat == null or combat.est_vivant())


## Vrai s'il plane (ou vole) : elle le prend. À pied, elle le jette.
static func planant(joueur: Node3D) -> bool:
	var vol := joueur.get_node_or_null("VolPlane")
	return vol != null and vol.actif()


# À pied : une part de sa vie, et il est jeté loin de l'axe, en arc, sans rien pouvoir y faire.
func _jeter(joueur: Node3D) -> void:
	var ecart := (joueur.global_position - global_position) * Vector3(1, 0, 1)
	if ecart.length() < 0.2:
		ecart = Vector3(sin(_hasard.randf() * TAU), 0.0, cos(_hasard.randf() * TAU))
	var loin := float(reglages["jet_m"])
	var plat := joueur.global_position + ecart.normalized() * loin
	var y: float = sol.call(plat) if sol.is_valid() else joueur.global_position.y
	var arrivee := Vector3(plat.x, y, plat.z)
	# Jamais dans un mur ni un rocher : la place la plus proche où l'on tient debout.
	var voisine: Vector3 = get_node("/root/Sauvegarde").place_voisine(joueur, arrivee) if joueur is CharacterBody3D else Vector3.INF
	if voisine.is_finite():
		arrivee = voisine
	_jetes[joueur] = [joueur.global_position, arrivee, 0.0]
	joueur.set_physics_process(false)
	joueur.velocity = Vector3.ZERO
	var lecteur := joueur.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null and lecteur.has_animation(CLIP):
		lecteur.play(CLIP, 0.1)
	var part := float(reglages["blesse_part"])
	var combat := joueur.get_node_or_null("CombatJoueur")
	if combat != null:
		combat.recevoir_part_de_vie(part, "tornade")
	jete.emit(joueur, part, loin)


# Une image de son vol forcé : un arc jusqu'au sol, loin d'elle.
func _voler_jete(joueur: Node3D, delta: float) -> void:
	if not is_instance_valid(joueur):
		_jetes.erase(joueur)
		return
	var jet: Array = _jetes[joueur]
	jet[2] = minf(jet[2] + delta / maxf(float(reglages["jet_s"]), 0.1), 1.0)
	var t: float = jet[2]
	joueur.global_position = (jet[0] as Vector3).lerp(jet[1], t) + Vector3.UP * 4.0 * float(reglages["jet_haut_m"]) * t * (1.0 - t)
	var combat := joueur.get_node_or_null("CombatJoueur")
	if t >= 1.0 or combat != null and not combat.est_vivant():
		_jetes.erase(joueur)
		_lache[joueur] = float(reglages["reprend_apres_s"])
		joueur.velocity = Vector3.ZERO
		joueur.set_physics_process(true)
		if joueur.has_method("reprendre_animation"):
			joueur.reprendre_animation()


func jete_en_cours(joueur: Node3D) -> bool:
	return _jetes.has(joueur)


func _emporter(joueur: Node3D) -> void:
	var ecart := joueur.global_position - global_position
	_portes[joueur] = [atan2(ecart.x, ecart.z), minf(Vector2(ecart.x, ecart.z).length(), float(reglages["rayon_porte_m"])),
		joueur.global_position.y, 0.0]
	joueur.get_node("VolPlane").arreter("pris par une tornade")
	joueur.set_physics_process(false)
	joueur.velocity = Vector3.ZERO
	var lecteur := joueur.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null and lecteur.has_animation(CLIP):
		lecteur.play(CLIP, 0.1)
	entree.emit(joueur)


# Une image dedans : il monte en tournant ; une touche de course l'écarte de l'axe.
func _porter(joueur: Node3D, delta: float) -> void:
	if not is_instance_valid(joueur):
		_portes.erase(joueur)
		return
	var combat := joueur.get_node_or_null("CombatJoueur")
	if combat != null and not combat.est_vivant():
		lacher(joueur, false)
		return
	var porte_: Array = _portes[joueur]
	porte_[3] += delta
	porte_[0] += TAU * float(reglages["tours_par_s"]) * delta
	var ici: Vector3 = global_position + Vector3(sin(porte_[0]), 0.0, cos(porte_[0])) * porte_[1]
	var direction: Vector3 = joueur.direction_demandee() if joueur.has_method("direction_demandee") else Vector3.ZERO
	direction.y = 0.0
	# Pris, il est d'abord aspiré : la touche de course qu'il tenait en entrant ne le ressort pas.
	if direction.length() > 0.1 and porte_[3] >= float(reglages["prise_s"]):
		# Il se dirige : l'axe recule devant lui, à « sortie_m_s ».
		var pousse := direction.normalized() * float(reglages["sortie_m_s"]) * delta
		var plat := Vector3(ici.x - global_position.x, 0.0, ici.z - global_position.z) + pousse
		porte_[0] = atan2(plat.x, plat.z)
		porte_[1] = plat.length()
		ici = global_position + plat
	var y := minf(joueur.global_position.y + float(reglages["aspire_m_s"]) * delta, sommet())
	joueur.global_position = Vector3(ici.x, y, ici.z)
	if direction.length() > 0.1 and "cap" in joueur:
		joueur.cap = atan2(direction.x, direction.z)
	if porte_[1] > float(reglages["rayon_m"]) or y >= sommet() - 0.01:
		lacher(joueur, true)


## Le rend à lui-même. [param elance] : il repart en planant, avec un petit bond.
func lacher(joueur: Node3D, elance: bool) -> void:
	if not _portes.has(joueur):
		return
	var montee: float = joueur.global_position.y - float(_portes[joueur][2])
	_portes.erase(joueur)
	_lache[joueur] = float(reglages["reprend_apres_s"])
	joueur.velocity = Vector3.ZERO
	joueur.set_physics_process(true)
	if joueur.has_method("reprendre_animation"):
		joueur.reprendre_animation()
	var vol := joueur.get_node_or_null("VolPlane")
	if elance and vol != null:  # un petit bond, puis le planeur de ce combat (vol_plane.gd)
		vol.decoller(reglages["planeur"].merged(reglages["elan"], true), true, "tornade")
	sortie.emit(joueur, montee)


func tout_lacher() -> void:
	for joueur in _portes.keys():
		if is_instance_valid(joueur):
			lacher(joueur, true)
	_portes.clear()
	for joueur in _jetes.keys():
		if is_instance_valid(joueur):
			joueur.set_physics_process(true)
	_jetes.clear()


func _exit_tree() -> void:
	tout_lacher()


# --- Ce qu'on voit -------------------------------------------------------------------

func _montrer() -> void:
	if _poussiere == null:
		return
	_poussiere.emitting = etat == Etat.VIVE
	_debris.emitting = etat == Etat.VIVE
	_bord.emitting = etat == Etat.VIVE
	_pied.emitting = etat != Etat.ETEINTE
	_repere.visible = etat != Etat.ETEINTE


# Une colonne de poussière sombre qui monte : des taches douces, tournées vers la caméra.
# La colonne tourne (rotate_y), et ses particules avec elle (coordonnées locales).
func _particules(nombre: int, taille: float, alpha: float, couleur: Color, durs := false, au_bord := 0.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var hauteur := float(reglages["hauteur_vue_m"])
	var montee := float(reglages["aspire_m_s"]) * 0.8
	p.amount = maxi(nombre, 1)
	p.lifetime = hauteur / montee
	p.preprocess = p.lifetime
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_height = 2.0
	p.emission_ring_radius = float(reglages["rayon_m"]) * (0.8 + 0.25 * au_bord)
	p.emission_ring_inner_radius = float(reglages["rayon_m"]) * (0.3 + 0.55 * au_bord)
	p.direction = Vector3.UP
	p.spread = 4.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = montee * 0.8
	p.initial_velocity_max = montee * 1.2
	p.scale_amount_min = taille * 0.6
	p.scale_amount_max = taille * 1.4
	# Elle s'élargit vers le haut, comme une vraie colonne qui se défait.
	var largeur := Curve.new()
	largeur.add_point(Vector2(0.0, 0.6))
	largeur.add_point(Vector2(1.0, 1.8))
	p.scale_amount_curve = largeur
	var fondu := Gradient.new()
	fondu.set_color(0, Color(couleur, 0.0))
	fondu.set_color(1, Color(couleur, 0.0))
	fondu.add_point(0.1, Color(couleur, alpha))
	fondu.add_point(0.85, Color(couleur, alpha * 0.8))
	p.color_ramp = fondu
	p.mesh = _morceau() if durs else _tache(taille)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if durs:
		p.angular_velocity_min = -360.0
		p.angular_velocity_max = 360.0
	return p


# Au sol, avant et pendant : la poussière qui tourne au ras du sol.
func _particules_du_pied() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_height = 0.5
	p.emission_ring_radius = float(reglages["rayon_m"]) * 1.6
	p.emission_ring_inner_radius = float(reglages["rayon_m"]) * 0.6
	p.direction = Vector3.UP
	p.spread = 35.0
	p.gravity = Vector3(0.0, -1.0, 0.0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.tangential_accel_min = 6.0
	p.tangential_accel_max = 10.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	var couleur := Color(reglages["pied_couleur"])
	var fondu := Gradient.new()
	fondu.set_color(0, Color(couleur, 0.0))
	fondu.set_color(1, Color(couleur, 0.0))
	fondu.add_point(0.3, Color(couleur, 0.55))
	p.color_ramp = fondu
	p.mesh = _tache(3.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# Un cercle clair sur le sol, au bord de la colonne : passé dedans, on est pris.
func _cercle_au_sol() -> MeshInstance3D:
	var anneau := TorusMesh.new()
	var rayon := float(reglages["rayon_m"])
	anneau.inner_radius = rayon - 0.35
	anneau.outer_radius = rayon
	anneau.rings = 32
	anneau.ring_segments = 6
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(Color(reglages["pied_couleur"]).lightened(0.2), 0.55)
	var cercle := MeshInstance3D.new()
	cercle.mesh = anneau
	cercle.material_override = matiere
	cercle.scale = Vector3(1.0, 0.15, 1.0)
	cercle.position = Vector3.UP * 0.1
	cercle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return cercle


# Une tache de poussière : un carré tourné vers la caméra, au bord flou. [param lumiere] :
# une lueur d'éclair, qui s'ajoute à ce qui est derrière.
func _tache(taille: float, lumiere := false) -> QuadMesh:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * taille * 0.5
	var matiere := StandardMaterial3D.new()
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if lumiere else BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if lumiere:
		matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		matiere.albedo_color = Color(Color(reglages["eclair_couleur"]), 0.0)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.vertex_color_use_as_albedo = not lumiere
	matiere.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var doux := GradientTexture2D.new()
	doux.fill = GradientTexture2D.FILL_RADIAL
	doux.fill_from = Vector2(0.5, 0.5)
	doux.fill_to = Vector2(1.0, 0.5)
	var bord := Gradient.new()
	bord.set_color(0, Color(1, 1, 1, 1))
	bord.set_color(1, Color(1, 1, 1, 0))
	doux.gradient = bord
	matiere.albedo_texture = doux
	carre.material = matiere
	return carre


# Un débris : une petite pierre anguleuse.
func _morceau() -> BoxMesh:
	var pierre := BoxMesh.new()
	pierre.size = Vector3(0.5, 0.3, 0.4)
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # visibles la nuit aussi
	pierre.material = matiere
	return pierre
