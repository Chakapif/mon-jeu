extends Node3D
## =============================================================================
## runes_boss.gd — Des runes qui punissent les tirs de loin
## =============================================================================
## Des runes éteintes tournent autour d'un boss. Chaque flèche ou carreau qui le
## touche de loin en allume une ; la dernière allumée, elles partent en salve là
## où le joueur va être (bord de braise au sol), puis s'éteignent. S'approcher les éteint
## une à une. Ni l'épée ni les sorts n'en allument. Aucun texte : des runes très
## visibles et un son qui monte, plus fort quand il n'en manque qu'une.
##
## Réglages : data/runes_boss.json (« commun », puis une entrée par boss, et ce
## qui change quand il vole). Système « runes_boss ».
##
##   Runes.poser(porteur, "dragon_boss", en_combat)

const Effets := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const CourseJoueur := preload("res://scripts/course_joueur.gd")
const Calques := preload("res://scripts/calques.gd")
const CHEMIN := "res://scripts/bdd/data/runes_boss.json"
const FEU := "res://scenes/effets/feu.tscn"
const GROUPE := "runes_boss"
const PIERRE := Color(0.1, 0.1, 0.13)
const ETEINTE := Color(0.3, 0.32, 0.4)
const ALLUMEE := Color(1.0, 0.5, 0.08)
const ALERTE := Color(1.0, 0.08, 0.04)
const BRAISE := Color(1.0, 0.42, 0.12, 0.85)
const EN_L_AIR := 4.0  # m au-dessus du sol : le joueur vole
## Les traits de chaque rune : [x, y, x, y], de -1 à 1.
const TRAITS := [
	[[-0.3, -0.8, -0.3, 0.8], [-0.3, 0.8, 0.4, 0.45], [-0.3, 0.2, 0.4, -0.1]],
	[[0.0, -0.8, 0.0, 0.8], [0.0, 0.8, -0.45, 0.3], [0.0, 0.8, 0.45, 0.3]],
	[[-0.35, -0.8, -0.35, 0.8], [0.35, -0.8, 0.35, 0.8], [-0.35, 0.35, 0.35, -0.35]],
	[[-0.4, 0.7, 0.4, -0.7], [0.4, 0.7, -0.4, -0.7]],
	[[-0.3, -0.8, -0.3, 0.8], [-0.3, 0.8, 0.35, 0.4], [0.35, 0.4, -0.3, 0.0], [-0.3, 0.0, 0.35, -0.8]],
]

## Une rune s'allume ou s'éteint.
signal change(allumees: int)
## La salve est tombée.
signal salve_jugee(touche: bool)

var allumees := 0

var _porteur: Node3D
var _en_combat: Callable
var _reglages: Dictionary      # au sol
var _reglages_en_vol: Dictionary
var _course: CourseJoueur
var _runes: Array[Node3D] = []
var _glyphes: Array[StandardMaterial3D] = []
var _halos: Array[MeshInstance3D] = []
var _tour := 0.0
var _montrees := 0.0           # secondes d'affichage après un tir
var _extinction := 0.0
var _salve_dans := -1.0        # avant l'impact ; négatif : aucune salve
var _but := Vector3.ZERO
var _but_en_l_air := false
var _zone: Node3D
var _departs: Array[Vector3] = []


## Pose les runes sur [param porteur], le nœud que les tirs touchent. [param cle] :
## son entrée dans les données. [param en_combat] : quand elles se montrent.
static func poser(porteur: Node3D, cle: String, en_combat: Callable) -> Node3D:
	if not Catalogue.systeme_actif("runes_boss"):
		return null
	var runes: Node3D = (load("res://scripts/runes_boss.gd") as GDScript).new()
	var tout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	runes._reglages = tout["commun"].merged(tout.get(cle, {}), true)
	runes._reglages_en_vol = runes._reglages.merged(runes._reglages.get("en_vol", {}), true)
	runes._porteur = porteur
	runes._en_combat = en_combat
	runes.name = "Runes"
	porteur.add_child(runes)
	return runes


func _ready() -> void:
	top_level = true
	visible = false
	add_to_group(GROUPE)
	_course = CourseJoueur.new(float(_reglages["lissage_s"]))
	for i in int(_reglages["nombre"]):
		_fabriquer(i)


func reglage(nom: String) -> float:
	return float((_reglages_en_vol if _vole() else _reglages)[nom])


## Appelé par projectile.gd pour tout tir du joueur qui touche.
func sur_tir(touche: Node, sort: String) -> void:
	var joueur := _joueur()
	if touche != _porteur or joueur == null or not _porteur.est_vivant() \
			or not sort in _reglages["tirs"]:
		return
	_montrees = float(_reglages["montrees_s"])
	if _salve_dans >= 0.0 or distance(joueur) <= reglage("distance_m"):
		return
	allumees += 1
	_extinction = float(_reglages["extinction_s"])
	_peindre()
	var part := float(allumees - 1) / maxf(_runes.size() - 1, 1.0)
	_son("rune_allumee", lerpf(_reglages["ton_premiere"], _reglages["ton_derniere"], part),
			float(_reglages["alerte_db"]) if allumees >= _runes.size() - 1 else 0.0)
	change.emit(allumees)
	if allumees >= _runes.size():
		_annoncer(joueur)


## Du joueur au bord du corps ; en vol, la hauteur compte.
func distance(joueur: Node3D) -> float:
	return _porteur.distance_reelle(joueur.global_position) if _vole() \
			else _porteur.distance_bord(joueur.global_position)


func salve_en_cours() -> bool:
	return _salve_dans >= 0.0


func _physics_process(delta: float) -> void:
	var joueur := _joueur()
	_montrees = maxf(_montrees - delta, 0.0)
	visible = joueur != null and _porteur.est_vivant() and (_montrees > 0.0 or _en_combat.call())
	if not visible:
		_oublier()
		return
	global_position = _porteur.global_position
	_course.suivre(joueur.global_position, delta)
	_tourner(delta)
	if _salve_dans >= 0.0:
		_salve_dans = maxf(_salve_dans - delta, 0.0)
		_lancer_les_runes()
		if _salve_dans <= 0.0:
			_frapper(joueur)
		return
	if allumees == 0 or distance(joueur) > reglage("distance_m"):
		_extinction = float(_reglages["extinction_s"])
		return
	_extinction -= delta
	if _extinction <= 0.0:
		_extinction = float(_reglages["extinction_s"])
		allumees -= 1
		_peindre()
		_son("rune_eteinte", 1.0, 0.0)
		change.emit(allumees)


func _vole() -> bool:
	return _porteur.has_method("suivi_en_vol") and _porteur.suivi_en_vol()


# Le joueur vivant, ou null.
func _joueur() -> CharacterBody3D:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null:
		return null
	var combat := joueur.get_node_or_null("CombatJoueur")
	return joueur if combat == null or combat.est_vivant() else null


func _oublier() -> void:
	if allumees == 0 and _salve_dans < 0.0:
		return
	_salve_dans = -1.0
	_retirer_la_zone()
	allumees = 0
	_peindre()
	change.emit(0)


# --- La salve -------------------------------------------------------------------

# Là où il sera s'il continue ; un mur sur sa route l'aurait arrêté.
func _annoncer(joueur: CharacterBody3D) -> void:
	_salve_dans = float(_reglages["annonce_s"])
	var ici := joueur.global_position
	_but_en_l_air = _touche_le_decor(ici + Vector3.UP, ici + Vector3.DOWN * EN_L_AIR).is_empty()
	var avance := _course.avance(_salve_dans, float(_reglages["avance_max_m"]), not _but_en_l_air)
	var mur := _touche_le_decor(ici + Vector3.UP, ici + Vector3.UP + avance)
	_but = ici + avance if mur.is_empty() else mur["position"] - avance.normalized() * 0.5 + Vector3.DOWN
	if not _but_en_l_air:
		var sol := _touche_le_decor(_but + Vector3.UP * 3.0, _but + Vector3.DOWN * 8.0)
		if not sol.is_empty():
			_but = sol["position"]
	_departs.clear()
	for rune in _runes:
		_departs.append(rune.global_position)
	_dessiner()
	_son("rune_salve", 1.0, 0.0)


# Elles partent à la fin de l'annonce, et arrivent ensemble.
func _lancer_les_runes() -> void:
	var vol := float(_reglages["vol_s"])
	if _salve_dans > vol:
		return
	var part := 1.0 - _salve_dans / vol
	for i in _runes.size():
		_runes[i].global_position = _departs[i].lerp(_but + Vector3.UP * 0.5, part * part)


func _frapper(joueur: CharacterBody3D) -> void:
	_salve_dans = -1.0
	_retirer_la_zone()
	var rayon := float(_reglages["rayon_m"])
	EffetsSorts.explosion(joueur.get_parent(), _but + Vector3.UP * 0.5, rayon, FEU)
	_son("rune_impact", 1.0, 0.0, _but)
	allumees = 0
	_peindre()
	change.emit(0)
	# Contre les deux dragons, l'autre aussi peut être dessous (duel_dragons/coups_dragons.gd).
	var duel := get_tree().get_first_node_in_group("duel_dragons")
	var touche := false
	if duel != null:
		touche = duel.coups.frapper("cethiel" if _porteur.is_in_group("boss") else "vorndrak", "runes", dans_la_zone)
	elif dans_la_zone(joueur.global_position):
		touche = true
		joueur.get_node("CombatJoueur").recevoir_part_de_vie(float(_reglages["degats_part"]),
				"runes de %s" % _porteur.personnage.obtenir_nom())
	get_node("/root/Debug").noter("combat", "salve de runes de %s : joueur %s" % [_porteur.personnage.obtenir_nom(),
			"touché" if touche else "manqué"])
	salve_jugee.emit(touche)


## Un peu plus petit que le dessin : la marge est pour le joueur.
func dans_la_zone(point: Vector3) -> bool:
	var ecart := point - _but
	if _but_en_l_air:
		return ecart.length() <= float(_reglages["rayon_m"]) - float(_reglages["marge_joueur_m"])
	return Vector2(ecart.x, ecart.z).length() <= float(_reglages["rayon_m"]) - float(_reglages["marge_joueur_m"]) \
			and absf(ecart.y) < EN_L_AIR


func _dessiner() -> void:
	_zone = Node3D.new()
	_zone.name = "ZoneRunes"
	_zone.top_level = true
	add_child(_zone)
	_zone.global_position = _but
	var rayon := float(_reglages["rayon_m"])
	if not _but_en_l_air:
		var bord := PackedVector3Array()
		for i in 28:
			bord.append(_but + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 28.0) * rayon)
		Effets.lisere(_zone, bord, 0.3, BRAISE)
		var lueur := OmniLight3D.new()
		lueur.light_color = BRAISE
		lueur.light_energy = 3.0
		lueur.omni_range = rayon * 1.6
		lueur.position.y = 1.0
		_zone.add_child(lueur)
		return
	var boule := SphereMesh.new()
	boule.radius = rayon
	boule.height = rayon * 2.0
	boule.material = _lumineux(Color(BRAISE, 0.3))
	var maille := MeshInstance3D.new()
	maille.mesh = boule
	_zone.add_child(maille)


func _retirer_la_zone() -> void:
	if is_instance_valid(_zone):
		_zone.queue_free()
	_zone = null


func _touche_le_decor(de: Vector3, a: Vector3) -> Dictionary:
	if de.is_equal_approx(a):
		return {}
	return get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(de, a, Calques.DECOR))


func _son(evenement: String, ton: float, plus_db: float, ou := Vector3.INF) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons == null:
		return
	var lecteur: Node = sons.jouer(evenement, ou if ou.is_finite() else global_position)
	if lecteur != null:
		lecteur.pitch_scale *= ton
		lecteur.volume_db += plus_db


# --- Ce qu'on voit --------------------------------------------------------------

func _tourner(delta: float) -> void:
	var alerte := allumees >= _runes.size() - 1
	_tour += delta * deg_to_rad(float(_reglages["rotation_degres_s"])) * (3.0 if alerte else 1.0)
	for i in _runes.size():
		var angle := _tour + i * TAU / _runes.size()
		_runes[i].position = Vector3(sin(angle), 0.0, cos(angle)) * reglage("orbite_m") \
				+ Vector3.UP * (reglage("hauteur_m") + sin(_tour * 2.0 + i) * 0.25)
		_runes[i].rotation.y = angle
		var battement := 1.0 + (0.15 * sin(_tour * 12.0) if alerte and i < allumees else 0.0)
		_runes[i].scale = Vector3.ONE * float(_reglages["taille_m"]) * battement \
				* (1.25 if i < allumees else 1.0)


func _peindre() -> void:
	var vive := ALERTE if allumees >= _runes.size() - 1 else ALLUMEE
	for i in _runes.size():
		var ici := vive if i < allumees else ETEINTE
		_glyphes[i].albedo_color = ici
		_halos[i].visible = i < allumees
		(_halos[i].material_override as StandardMaterial3D).albedo_color = Color(vive, 0.8)


# Une dalle de pierre, haute de 1 m avant la mise à l'échelle, le signe gravé
# des deux côtés, et un halo quand elle s'allume.
func _fabriquer(i: int) -> void:
	var rune := Node3D.new()
	add_child(rune)
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = PIERRE
	pierre.roughness = 0.9
	var dalle := BoxMesh.new()
	dalle.size = Vector3(0.7, 1.0, 0.14)
	dalle.material = pierre
	var corps := MeshInstance3D.new()
	corps.mesh = dalle
	rune.add_child(corps)

	var glyphe := _lumineux(ETEINTE)
	var trace := SurfaceTool.new()
	for trait_: Array in TRAITS[i % TRAITS.size()]:
		var a := Vector3(trait_[0], trait_[1], 0.0) * 0.42
		var b := Vector3(trait_[2], trait_[3], 0.0) * 0.42
		var barre := BoxMesh.new()
		barre.size = Vector3(0.08, a.distance_to(b) + 0.06, 0.2)
		trace.append_from(barre, 0, Transform3D(
				Basis(Vector3.BACK, Vector3.UP.signed_angle_to(b - a, Vector3.BACK)), (a + b) / 2.0))
	var signe := MeshInstance3D.new()
	signe.mesh = trace.commit()
	signe.material_override = glyphe
	rune.add_child(signe)

	var halo := MeshInstance3D.new()
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 2.6
	halo.mesh = carre
	var lueur := _lumineux(ALLUMEE)
	lueur.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lueur.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	lueur.albedo_texture = _rond_flou()
	halo.material_override = lueur
	halo.visible = false
	rune.add_child(halo)
	for maille: MeshInstance3D in [corps, signe, halo]:
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_runes.append(rune)
	_glyphes.append(glyphe)
	_halos.append(halo)


func _lumineux(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	if couleur.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return matiere


func _rond_flou() -> GradientTexture2D:
	var degrade := Gradient.new()
	degrade.set_color(0, Color(1.0, 1.0, 1.0, 0.7))
	degrade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var rond := GradientTexture2D.new()
	rond.gradient = degrade
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.width = 64
	rond.height = 64
	return rond
