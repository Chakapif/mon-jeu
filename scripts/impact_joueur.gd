extends Node
## =============================================================================
## impact_joueur.gd — Sensation d'impact (affichage seulement)
## =============================================================================
## Nœud "Impact" de player.tscn : arrêt très bref au moment du coup, secousse de
## caméra, traînée de la lame, éclats, recul visuel de l'ennemi, poussière des
## pas et du dash, corps penché dans les virages.
##
## Rien ici ne touche au jeu : ni dégâts, ni portée, ni cadence, ni physique.
## Système "impact" (data/systemes.json). Réglages dans
## scripts/bdd/data/animations.json ("impact") : 0 = pas d'effet. ennemi.gd
## prévient des coups reçus par le groupe "impact".
##
## Seul un coup au corps à corps lancé au clavier fige, secoue et frappe fort :
## le coup automatique, chaque seconde, et les sorts restent discrets. Le système
## « combats_dynamiques » (impact_dynamique.gd) change cela, sauf contre un boss.

const CHEMIN_REGLAGES := "res://scripts/bdd/data/animations.json"
const Effets := preload("res://scripts/effets_sorts.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const ImpactDynamique := preload("res://scripts/impact_dynamique.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")

var reglages := {}

var _joueur: CharacterBody3D
var _chevalier: Node3D
var _squelette: Skeleton3D
var _combat: Node
var _main := -1
var _poussiere: CPUParticles3D
var _ruban: MeshInstance3D
var _points: Array = []       # [base, pointe, instant] de la lame
var _trainee_de := 0.0        # secondes avant que la traînée commence
var _trainee_reste := 0.0
var _temps := 0.0
var _cap_avant := 0.0
var _coup := ""              # capacité de mêlée dont l'effet se produit
var _image_coup := -10
var _lame: Node3D            # ruban de lame du système « effets_heros »
var _dynamique: Node         # impact_dynamique.gd, si son système est allumé


func _ready() -> void:
	if not Catalogue.systeme_actif("impact"):
		set_process(false)
		return
	add_to_group("impact")
	var donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	if typeof(donnees) != TYPE_DICTIONARY:
		set_process(false)
		return
	reglages = donnees.get("impact", {})
	_joueur = get_parent() as CharacterBody3D
	if CombatsDynamiques.actifs():
		_dynamique = ImpactDynamique.new()
		_dynamique.name = "ImpactDynamique"
		add_child(_dynamique)
	_brancher.call_deferred()


func _brancher() -> void:
	_chevalier = _joueur.get_node("Knight")
	_combat = _joueur.get_node("CombatJoueur")
	_combat.capacite_lancee.connect(_sur_capacite)
	_combat.capacite_appliquee.connect(_sur_effet)
	var squelettes := _chevalier.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_squelette = squelettes[0]
		_main = _squelette.find_bone("handslot.r")
	_cap_avant = _chevalier.rotation.y
	if _valeur("poussiere", "nombre") > 0.0:
		_poussiere = _creer_poussiere()
	if EffetsHeros.actifs():
		_brancher_les_beaux_effets()
	elif _valeur("trainee", "duree_s") > 0.0 and _main >= 0:
		_ruban = _creer_ruban()


# Système « effets_heros » : la lame, l'esquive et le point touché. Les tirs et la parade
# s'en chargent eux-mêmes (projectile.gd, combat_joueur.gd). Par le signal des coups
# donnés, un boss touché le montre aussi, sans rien de plus de son côté.
func _brancher_les_beaux_effets() -> void:
	if _main >= 0:
		_lame = EffetsHeros.trainee_de_lame(_joueur, _la_lame)
		_combat.geste_joue.connect(_sur_geste)
	get_node("/root/Joueur").coup_donne.connect(_sur_coup_donne)
	var camera := _joueur.get_viewport().get_camera_3d()
	if camera != null:
		var lieu := camera.global_position - camera.global_basis.z * 30.0
		lieu.y = minf(lieu.y, _joueur.global_position.y - 8.0)
		EffetsHeros.prechauffer(_joueur.get_parent(), lieu)


# Le coup simple, lui, n'est pas une capacité lancée.
func _sur_geste(_clip: String, _duree: float) -> void:
	var auto := _combat.get_node_or_null("CoupAutomatique")
	if auto != null and auto._impact > 0.0 and CombatsDynamiques.en_melee(self, "auto_attaque"):
		_trainee_de = maxf(auto._impact - 0.15, 0.0)
		_trainee_reste = 0.27


# Où est la lame, [garde, pointe] ; [] hors d'un coup.
func _la_lame() -> Array:
	if _trainee_de > 0.0 or _trainee_reste <= 0.0:
		return []
	var prise := _squelette.global_transform * HerosVisible.pose(_squelette, "handslot.r")
	return [prise * Vector3(0.0, 0.2, 0.0), prise * Vector3(0.0, reglages["trainee"]["longueur_m"], 0.0)]


func _sur_coup_donne(cible: Node3D, sort: String, _voulu: int, _pris: int, evite: String, _critique: bool) -> void:
	if evite in [CoupDonne.DEJA_MORT, CoupDonne.HORS_D_ATTEINTE] or not CombatsDynamiques.en_melee(self, sort):
		return
	var vers := (cible.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	var sens := vers.normalized() if vers.length() > 0.1 else Vector3(_joueur.devant())
	# Sur le bord du corps, à la hauteur où passe la lame.
	var loin := clampf(vers.length() - maxf(_combat._epaisseur(cible), 0.3), 0.4, 2.2)
	var point := _joueur.global_position + sens * loin + Vector3.UP * 1.15
	EffetsHeros.impact(_joueur.get_parent(), cible, point, sens, sort in CombatsDynamiques.reglages()["forts"], sort)


func _valeur(effet: String, cle: String) -> float:
	return float(reglages.get(effet, {}).get(cle, 0.0))


func _sur_effet(capacite: Dictionary) -> void:
	_coup = capacite.get("id", "")
	_image_coup = Engine.get_physics_frames()
	if capacite.get("effet", "") in CombatsDynamiques.ESQUIVES and EffetsHeros.actifs():
		var dash: bool = capacite["effet"] == "dash"
		var vol := _joueur.get_node_or_null("VolPlane") if dash else null
		var onde: float = vol.reglages["vif"]["onde_dash_m"] if vol != null and vol.attaques_permises() else 0.0
		EffetsHeros.dash(_joueur.get_parent(), _joueur, _combat.direction_du_dash() if dash else _joueur.devant(), capacite["duree"], onde)


# Une zone ou une bande de feu annoncée au sol : on ne secoue pas l'écran.
func _attaque_annoncee() -> bool:
	for zone in get_tree().get_nodes_in_group("annonce_sol"):
		if zone.is_visible_in_tree():
			return true
	return get_tree().get_nodes_in_group("dragon_attaques").any(
		func(d): return d.annonce_au_sol())


func _sur_capacite(capacite: Dictionary) -> void:
	# Une lame ne laisse une trace que sur les coups au corps à corps.
	if capacite.get("id", "") in reglages.get("coups", []):
		var delai := float(capacite.get("delai_impact", 0.0))
		_trainee_de = maxf(delai - 0.2, 0.0)
		_trainee_reste = 0.3


## Appelé par un ennemi qui vient de perdre des points de vie.
func sur_coup(ennemi: Node3D) -> void:
	if _joueur == null or _combat == null:
		return
	if _dynamique != null and _dynamique.montrer(ennemi):
		return
	var vers := ennemi.global_position - _joueur.global_position
	vers.y = 0.0
	var direction := vers.normalized()
	var fort: bool = _coup in reglages.get("coups", []) \
		and Engine.get_physics_frames() - _image_coup <= 1 and vers.length() < 6.0
	eclater(ennemi, direction, fort)
	var recul := _valeur("recul_visuel", "m" if fort else "m_discret")
	if recul > 0.0:
		_reculer(ennemi, direction * recul)
	if not fort:
		return
	if _valeur("arret", "ms") > 0.0:
		_arreter(ennemi)
	if _valeur("secousse", "force_m") > 0.0 and _coup in reglages["secousse"]["coups_puissants"] \
			and not _attaque_annoncee():
		_secouer(_valeur("secousse", "force_m"))


## Les éclats au point touché. [param direction] va du héros vers l'ennemi.
func eclater(ennemi: Node3D, direction: Vector3, fort: bool) -> void:
	if EffetsHeros.actifs():
		return  # déjà montré, au point touché
	var etincelles := int(_valeur("eclat", "nombre" if fort else "nombre_discret"))
	if etincelles > 0:
		_eclat(ennemi.global_position + Vector3(0.0, 1.0, 0.0) - direction * 0.3, etincelles)


# Les deux images se figent un instant ; le jeu, lui, continue.
func _arreter(ennemi: Node) -> void:
	var duree := float(reglages["arret"]["ms"]) / 1000.0
	var arbre := _joueur.get_node_or_null("ArbreAnimation")
	if arbre != null and arbre.active:
		arbre.gel = duree
	var lecteur: AnimationPlayer = ennemi.get("lecteur")
	if lecteur == null or lecteur.speed_scale == 0.0:
		return
	var vitesse := lecteur.speed_scale
	lecteur.speed_scale = 0.0
	await get_tree().create_timer(duree).timeout
	if is_instance_valid(lecteur) and lecteur.speed_scale == 0.0:
		lecteur.speed_scale = vitesse


# Le modèle seul recule puis revient : le corps (collision) ne bouge pas.
func _reculer(ennemi: Node3D, deplacement: Vector3) -> void:
	var modele := ennemi.get_node_or_null("Modele") as Node3D
	if modele == null or modele.has_meta("recule"):
		return
	modele.set_meta("recule", true)
	var repos := modele.position
	var recul := ennemi.global_basis.inverse() * deplacement
	var geste := modele.create_tween()
	geste.tween_property(modele, "position", repos + recul, 0.05)
	geste.tween_property(modele, "position", repos, 0.15)
	geste.tween_callback(modele.remove_meta.bind("recule"))


## Un choc du décor, que ce héros ressent. Rien si la secousse est coupée.
func secouer(force: float) -> void:
	if _joueur != null and _valeur("secousse", "force_m") > 0.0:
		_secouer(force)


func _secouer(force: float) -> void:
	force *= SecousseCamera.force_choisie
	var camera := _joueur.get_viewport().get_camera_3d()
	if camera == null or force <= 0.0:
		return
	var secousse := camera.create_tween()
	for i in 4:
		var reste := force * (1.0 - i / 4.0) * (1.0 if i % 2 == 0 else -1.0)
		secousse.tween_property(camera, "h_offset", reste * 0.5, 0.03)
		secousse.parallel().tween_property(camera, "v_offset", -reste, 0.03)
	secousse.tween_property(camera, "h_offset", 0.0, 0.03)
	secousse.parallel().tween_property(camera, "v_offset", 0.0, 0.03)


func _eclat(point: Vector3, nombre: int) -> void:
	var monde := _joueur.get_parent() as Node3D
	if monde == null:
		return
	var racine: Node3D = Effets._racine(monde, "Eclat", 0.4)
	var particules := _particules(Color(1.0, 0.9, 0.55), 0.07, nombre, 0.2)
	particules.one_shot = true
	particules.explosiveness = 1.0
	particules.spread = 180.0
	particules.initial_velocity_min = 2.0
	particules.initial_velocity_max = 5.0
	racine.add_child(particules)
	particules.global_position = point
	particules.emitting = true


func _particules(couleur: Color, taille: float, nombre: int, duree: float) -> CPUParticles3D:
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE * taille
	boite.material = Effets._matiere(couleur)
	var particules := CPUParticles3D.new()
	particules.mesh = boite
	particules.amount = nombre
	particules.lifetime = duree
	particules.emitting = false
	particules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particules


func _creer_poussiere() -> CPUParticles3D:
	var particules := _particules(Color(0.62, 0.55, 0.42, 0.6), 0.14, int(_valeur("poussiere", "nombre")), 0.45)
	particules.local_coords = false  # la poussière reste où elle est née
	particules.position.y = 0.08
	particules.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particules.emission_sphere_radius = 0.2
	particules.direction = Vector3.UP
	particules.spread = 60.0
	particules.gravity = Vector3(0.0, -1.0, 0.0)
	particules.initial_velocity_min = 0.3
	particules.initial_velocity_max = 0.9
	if EffetsHeros.actifs():
		EffetsHeros.adoucir(particules)
	_joueur.add_child(particules)
	return particules


# Godot n'a pas de traînée d'épée, et celles des particules ne marchent pas
# avec le rendu "Compatibility" : un ruban refait à chaque image.
func _creer_ruban() -> MeshInstance3D:
	var matiere: StandardMaterial3D = Effets._matiere(Color.WHITE)
	matiere.vertex_color_use_as_albedo = true
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ruban := MeshInstance3D.new()
	ruban.mesh = ImmediateMesh.new()
	ruban.material_override = matiere
	ruban.top_level = true  # les points sont donnés dans le monde
	ruban.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_joueur.add_child(ruban)
	ruban.global_transform = Transform3D.IDENTITY
	return ruban


func _process(delta: float) -> void:
	if _chevalier == null:
		return
	_temps += delta
	var vol := _joueur.get_node_or_null("VolPlane")
	var en_vol: bool = vol != null and vol.actif()
	var allure := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	if _poussiere != null:
		_poussiere.emitting = not en_vol and _joueur.is_on_floor() \
			and allure >= float(reglages["poussiere"]["vitesse_min"])
	if _valeur("inclinaison", "degres_max") > 0.0 and not en_vol:
		_pencher(delta, allure)
	if _ruban != null:
		_tracer(delta)
	elif _lame != null:
		if _trainee_de > 0.0:
			_trainee_de -= delta
		else:
			_trainee_reste -= delta


func _pencher(delta: float, allure: float) -> void:
	var fiche: Dictionary = reglages["inclinaison"]
	var virage := angle_difference(_cap_avant, _chevalier.rotation.y) / maxf(delta, 0.001)
	_cap_avant = _chevalier.rotation.y
	var maximum := deg_to_rad(float(fiche["degres_max"]))
	var cible := clampf(virage * float(fiche["par_radian_seconde"]), -maximum, maximum)
	if allure < 1.0 or not _joueur.is_on_floor():
		cible = 0.0
	_chevalier.rotation.z = lerpf(_chevalier.rotation.z, cible, minf(10.0 * delta, 1.0))


func _tracer(delta: float) -> void:
	if _trainee_de > 0.0:
		_trainee_de -= delta
	elif _trainee_reste > 0.0:
		_trainee_reste -= delta
		var prise := _squelette.global_transform * HerosVisible.pose(_squelette, "handslot.r")
		var lame: float = reglages["trainee"]["longueur_m"]
		_points.append([prise * Vector3(0.0, 0.2, 0.0), prise * Vector3(0.0, lame, 0.0), _temps])
	var duree: float = reglages["trainee"]["duree_s"]
	while not _points.is_empty() and _temps - _points[0][2] > duree:
		_points.pop_front()
	var maillage := _ruban.mesh as ImmediateMesh
	maillage.clear_surfaces()
	if _points.size() < 2:
		return
	maillage.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for point in _points:
		var force := 0.6 * clampf(1.0 - (_temps - point[2]) / duree, 0.0, 1.0)
		for bout in 2:
			maillage.surface_set_color(Color(0.9, 0.95, 1.0, force * (0.4 if bout == 0 else 1.0)))
			maillage.surface_add_vertex(point[bout])
	maillage.surface_end()
