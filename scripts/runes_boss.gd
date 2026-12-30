extends Node3D
## =============================================================================
## runes_boss.gd — Des runes qui punissent les tirs de loin
## =============================================================================
## Des éclats de roche, une rune creusée dans chacun, tournent autour d'un boss. Chaque flèche ou carreau qui le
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
const BRAISE := Color(1.0, 0.42, 0.12, 0.85)
const LUEUR := Color(1.0, 0.3, 0.08)
const ROCHE := "res://assets/matieres/roche.webp"
const MATIERE := preload("res://scripts/rune_gravee.gdshader")
const EN_L_AIR := 4.0  # m au-dessus du sol : le joueur vole
const ANNONCE_A_PARER := "res://scenes/effets_zone/annonce.tscn"
const RETENUE := 0.2     # s : toutes allumées mais retenues, elles réessaient
## Les traits de chaque signe : [x, y, x, y], de -1 à 1, quatre au plus. Des signes inventés
## pour ce jeu : jamais une vraie rune nordique, plusieurs ont servi d'emblèmes aux nazis.
const TRAITS := [
	[[-0.5, 0.65, 0.5, 0.65], [-0.5, 0.0, 0.15, 0.0], [-0.5, -0.65, -0.15, -0.65]],  # trois marches
	[[-0.5, 0.75, 0.0, -0.1], [0.5, 0.75, 0.0, -0.1], [-0.35, -0.65, 0.35, -0.65]],  # la coupe
	[[0.4, 0.75, -0.35, 0.4], [-0.35, 0.4, -0.35, -0.4], [-0.35, -0.4, 0.4, -0.75], [0.2, 0.25, 0.2, -0.25]],  # le croissant
	[[-0.5, 0.75, 0.5, 0.75], [0.0, 0.35, 0.0, -0.35], [-0.5, -0.75, 0.5, -0.75]],  # le pilier
	[[-0.5, -0.7, -0.5, 0.1], [0.0, -0.3, 0.0, 0.8], [0.5, -0.7, 0.5, 0.1]],  # les trois flammes
]

## Une rune s'allume ou s'éteint.
signal change(allumees: int)
## La salve est tombée.
signal salve_jugee(touche: bool)
## Parée au dernier moment tout près de Cethiel : la salve repart sur elle.
signal salve_renvoyee

var allumees := 0
## Une rune s'allume seule toutes les tant de secondes, et rester près n'éteint rien ; 0 :
## seuls les tirs de loin les allument (duel_dragons/moments_dragons.gd).
var seules_s := 0.0

var _porteur: Node3D
var _en_combat: Callable
var _reglages: Dictionary      # au sol
var _reglages_en_vol: Dictionary
var _course: CourseJoueur
var _runes: Array[Node3D] = []
var _gravures: Array[ShaderMaterial] = []
var _halos: Array[MeshInstance3D] = []
var _braises: Array[CPUParticles3D] = []
var _tour := 0.0
var _montrees := 0.0           # secondes d'affichage après un tir
var _extinction := 0.0
var _salve_dans := -1.0        # avant l'impact ; négatif : aucune salve
var _retenue := 0.0
var _avant_la_suivante := 0.0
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
		_retenue = 0.0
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
		_dire_de_parer(joueur)
		if _salve_dans <= 0.0:
			_frapper(joueur)
		return
	if allumees >= _runes.size():
		_retenue += delta
		if _retenue >= RETENUE:
			_retenue = 0.0
			_annoncer(joueur)
			if _salve_dans >= 0.0:
				return
	if seules_s > 0.0 and allumees < _runes.size():
		_avant_la_suivante += delta
		if _avant_la_suivante >= seules_s:
			_avant_la_suivante = 0.0
			allumees += 1
			_peindre()
			_son("rune_allumee", lerpf(_reglages["ton_premiere"], _reglages["ton_derniere"], float(allumees - 1) / maxf(_runes.size() - 1, 1.0)), 0.0)
			change.emit(allumees)
	if seules_s > 0.0 or allumees == 0 or distance(joueur) > reglage("distance_m"):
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
	var annonce := float(_reglages["annonce_s"])
	var ici := joueur.global_position
	_but_en_l_air = _touche_le_decor(ici + Vector3.UP, ici + Vector3.DOWN * EN_L_AIR).is_empty()
	var avance := _course.avance(annonce, float(_reglages["avance_max_m"]), not _but_en_l_air)
	var mur := _touche_le_decor(ici + Vector3.UP, ici + Vector3.UP + avance)
	_but = ici + avance if mur.is_empty() else mur["position"] - avance.normalized() * 0.5 + Vector3.DOWN
	if not _but_en_l_air:
		var sol := _touche_le_decor(_but + Vector3.UP * 3.0, _but + Vector3.DOWN * 8.0)
		if not sol.is_empty():
			_but = sol["position"]
	# À deux dragons, elles attendent si elles fermaient la sortie d'une attaque déjà annoncée.
	var duel := get_tree().get_first_node_in_group("duel_dragons")
	if duel != null and duel.mene_cethiel() and not duel.laisse_une_issue(dans_la_zone, annonce):
		return
	_salve_dans = annonce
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


# --- La parade -------------------------------------------------------------------

## Assez près de Cethiel pour les lui renvoyer (« renvoi_m »), dans le combat à deux ?
func se_renvoie(joueur: Node3D) -> bool:
	var duel := get_tree().get_first_node_in_group("duel_dragons")
	return duel != null and duel.mene_cethiel() and _porteur == duel.cethiel and Catalogue.systeme_actif("runes_a_parer") \
			and distance(joueur) <= float(_reglages["renvoi_m"])


# Bouclier levé dans la zone, et depuis pas plus longtemps qu'une esquive de justesse
# (coups_d_adresse.json). Levé plus tôt, il protège comme partout, sans rien renvoyer.
func _est_paree(joueur: CharacterBody3D) -> bool:
	var combat: Node = joueur.get_node("CombatJoueur")
	if not se_renvoie(joueur) or not dans_la_zone(joueur.global_position) or not combat.bouclier_leve():
		return false
	var leve_depuis: float = float(combat._blocage["duree_blocage"]) - combat._bouclier
	return leve_depuis <= float(Catalogue.reglages_adresse()["coup_evite"]["fenetre_s"])


# L'annonce avance ; à la fin, s'il est assez près d'elle, son bord devient l'or qui se pare.
func _dire_de_parer(joueur: CharacterBody3D) -> void:
	if not is_instance_valid(_zone) or not _zone.has_method("reveler"):
		return
	_zone.suivre(1.0 - _salve_dans / float(_reglages["annonce_s"]))
	var doree := _salve_dans <= float(_reglages["or_s"]) and se_renvoie(joueur)
	if doree != (_zone.geste == "parer"):
		_zone.reveler("parer" if doree else "esquiver")


func _renvoyer(joueur: CharacterBody3D) -> void:
	joueur.get_node("CombatJoueur").bloque_le_coup()  # les étincelles et le son de toute parade
	EffetsSorts.explosion(joueur.get_parent(), _porteur.global_position + Vector3.UP * 2.0, float(_reglages["rayon_m"]), FEU)
	get_node("/root/Debug").noter("combat", "salve de runes parée et renvoyée sur %s" % _porteur.personnage.obtenir_nom())
	get_tree().get_first_node_in_group("duel_dragons").recevoir_ses_runes()
	salve_renvoyee.emit()


func _frapper(joueur: CharacterBody3D) -> void:
	_salve_dans = -1.0
	var paree := _est_paree(joueur)
	if is_instance_valid(_zone) and _zone.has_method("frapper"):
		_zone.frapper()  # la terre saute, puis la zone s'efface seule
		_zone = null
	_retirer_la_zone()
	var rayon := float(_reglages["rayon_m"])
	EffetsSorts.explosion(joueur.get_parent(), _but + Vector3.UP * 0.5, rayon, FEU)
	_son("rune_impact", 1.0, 0.0, _but)
	allumees = 0
	_peindre()
	change.emit(0)
	if paree:
		_renvoyer(joueur)
		return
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
	var duel := get_tree().get_first_node_in_group("duel_dragons")
	if duel != null and duel.mene_cethiel() and not _but_en_l_air and _porteur == duel.cethiel and Catalogue.systeme_actif("runes_a_parer"):
		var effet: Node3D = (load(ANNONCE_A_PARER) as PackedScene).instantiate()
		effet.boss = "pierre"
		effet.geste = "esquiver"
		effet.relief = effet.relief_du_monde(self)
		_porteur.get_parent().add_child(effet)
		var rond: Array = effet.rond(float(_reglages["rayon_m"]))
		effet.annoncer(Transform3D(Basis(), _but), rond[0], rond[1], _porteur.global_position)
		_zone = effet
		return
	if duel != null and not _but_en_l_air and is_instance_valid(duel.cethiel):
		var tour := PackedVector3Array()
		for i in 28:
			tour.append(_but + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 28.0) * float(_reglages["rayon_m"]))
		_zone = duel.annoncer("meteore", tour, float(_reglages["annonce_s"]))
		return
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
		var allumee := i < allumees
		# Allumée, elle grossit : de 20 m et en plein jour, la couleur ne suffit pas.
		_runes[i].scale = Vector3.ONE * float(_reglages["taille_m"]) * (1.4 if allumee else 1.0)
		var bat := 0.5 + 0.5 * sin(_tour * 12.0)
		_gravures[i].set_shader_parameter("chaud", (1.6 + 1.2 * bat if alerte else 1.4) if allumee else 0.0)


func _peindre() -> void:
	for i in _runes.size():
		_halos[i].visible = i < allumees
		_braises[i].emitting = i < allumees


# Un éclat de roche haut de 1 m avant la mise à l'échelle, le signe creusé sur ses deux
# faces. Allumé : la braise au fond, une lueur et des étincelles qui montent.
func _fabriquer(i: int) -> void:
	var rune := Node3D.new()
	add_child(rune)
	var traits := PackedVector4Array()
	for trait_: Array in TRAITS[i % TRAITS.size()]:
		traits.append(Vector4(trait_[0], trait_[1], trait_[2], trait_[3]) * 0.36)
	var gravure := ShaderMaterial.new()
	gravure.shader = MATIERE
	gravure.set_shader_parameter("nombre", traits.size())
	while traits.size() < 4:
		traits.append(Vector4.ZERO)
	gravure.set_shader_parameter("traits", traits)
	gravure.set_shader_parameter("roche", load(ROCHE))
	var corps := MeshInstance3D.new()
	corps.mesh = _eclat(i)
	corps.material_override = gravure
	corps.rotation = Vector3(0.12 * sin(i * 2.4), 0.0, 0.16 * cos(i * 1.7))
	rune.add_child(corps)

	var halo := MeshInstance3D.new()
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 2.4
	halo.mesh = carre
	var lueur := _lumineux(Color(LUEUR, 0.6))
	lueur.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lueur.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	lueur.albedo_texture = _rond_flou()
	halo.material_override = lueur
	halo.visible = false
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rune.add_child(halo)

	var etincelle := QuadMesh.new()
	etincelle.size = Vector2(0.05, 0.05)
	var feu := _lumineux(Color(1.0, 0.54, 0.235, 0.95))
	feu.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	feu.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	etincelle.material = feu
	var braises := CPUParticles3D.new()
	braises.mesh = etincelle
	braises.amount = 14
	braises.lifetime = 0.9
	braises.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	braises.emission_box_extents = Vector3(0.25, 0.35, 0.1)
	braises.direction = Vector3.UP
	braises.spread = 25.0
	braises.gravity = Vector3.UP * 1.5
	braises.initial_velocity_min = 0.4
	braises.initial_velocity_max = 1.2
	braises.emitting = false
	braises.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rune.add_child(braises)
	_runes.append(rune)
	_gravures.append(gravure)
	_halos.append(halo)
	_braises.append(braises)


# Une pierre plate brisée, à facettes : un contour irrégulier, plus étroit devant et
# derrière. Le milieu des deux faces reste assez plat pour un signe.
static func _eclat(graine: int) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine * 6151 + 5
	var cotes := hasard.randi_range(8, 10)
	var tourne := hasard.randf() * TAU
	var anneaux := []
	for etage: Vector2 in [Vector2(0.13, 0.8), Vector2(0.0, 1.0), Vector2(-0.13, 0.78)]:
		var anneau := []
		for i in cotes:
			var angle := tourne + TAU * (i + hasard.randf_range(-0.2, 0.2)) / cotes
			var loin := etage.y * hasard.randf_range(0.86, 1.12)
			anneau.append(Vector3(cos(angle) * 0.38 * loin, sin(angle) * 0.54 * loin,
					etage.x + hasard.randf_range(-0.02, 0.02)))
		anneaux.append(anneau)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)  # des facettes nettes
	for i in cotes:
		var j := (i + 1) % cotes
		var points := [Vector3(0.0, 0.0, 0.15), anneaux[0][j], anneaux[0][i],
				Vector3(0.0, 0.0, -0.15), anneaux[2][i], anneaux[2][j]]
		for e in 2:
			points.append_array([anneaux[e][i], anneaux[e][j], anneaux[e + 1][i],
					anneaux[e][j], anneaux[e + 1][j], anneaux[e + 1][i]])
		for point: Vector3 in points:
			outil.add_vertex(point)
	outil.generate_normals()
	return outil.commit()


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
