extends Node3D
## La place et les mouvements de l'arrivée du sorcier. Vu par le joueur, de
## gauche à droite : le portail du sorcier, le sorcier de profil devant lui, le
## portail du boss de trois quarts, le boss qui en sort ; le lac et les îles
## derrière. Les durées sont dans les données.

const DISTANCES := [30.0, 32.0, 28.0, 25.0, 23.0]  # la tête du boss tient à l'écran dès 28 m
const ANGLES := [0, 10, -10, 20, -20, 30, -30, 40, -40]
const SORTIE_BOSS := 9.0
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const COUPE := "
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 teinte : source_color = vec4(1.0);
uniform vec3 point;
uniform vec3 normale;
varying vec3 monde;
void vertex() { monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (dot(monde - point, normale) < 0.0) { discard; }
	ALBEDO = texture(image, UV).rgb * teinte.rgb;
}
"

## Multiplie toutes les durées (les tests vont plus vite).
var allure := 1.0


## Une place pour la scène entre le joueur et le lac, ou null s'il n'y en a pas
## de dégagée pour l'instant.
func place(joueur: Vector3, lac: Vector2, rayon_lac: float) -> Variant:
	var vers_lac := Vector3(lac.x - joueur.x, 0.0, lac.y - joueur.z).normalized()
	for distance: float in DISTANCES:
		for degres: int in ANGLES:
			var essai := _essai(joueur, vers_lac.rotated(Vector3.UP, deg_to_rad(degres)), distance)
			if _convient(essai, joueur, lac, rayon_lac):
				return essai
	return null


## La meilleure place autour du joueur quand il n'y en a pas devant le lac :
## dans une autre direction, au pire sur la rive derrière lui. Jamais null.
func place_forcee(joueur: Vector3, lac: Vector2, rayon_lac: float) -> Dictionary:
	var devant_le_lac: Variant = place(joueur, lac, rayon_lac)
	if devant_le_lac != null:
		return devant_le_lac
	var vers_lac := Vector3(lac.x - joueur.x, 0.0, lac.y - joueur.z).normalized()
	for degres: int in [60, -60, 90, -90, 120, -120, 150, -150, 180]:
		for distance: float in DISTANCES:
			var essai := _essai(joueur, vers_lac.rotated(Vector3.UP, deg_to_rad(degres)), distance)
			if _convient(essai, joueur, lac, rayon_lac):
				return essai
	# Dos au lac, c'est la terre ferme : seule la place du boss est encore exigée.
	var dernier := _essai(joueur, -vers_lac, DISTANCES[0])
	if not PlaceDeCombat.libre(self, dernier["boss"]):
		var libre: Variant = PlaceDeCombat.chercher(self, dernier["portail"], dernier["boss"])
		if libre != null:
			dernier["boss"] = libre
	return dernier


func _essai(joueur: Vector3, devant: Vector3, distance: float) -> Dictionary:
	var droite := devant.cross(Vector3.UP)
	var milieu := _au_sol(joueur + devant * distance, joueur.y)
	var porte := _au_sol(milieu - droite * 11.0, joueur.y)
	var sorcier := _au_sol(milieu - droite * 8.0, joueur.y)
	var normale := (droite - devant).normalized()
	var boss := _au_sol(milieu + normale * SORTIE_BOSS, joueur.y)
	return {"porte_sorcier": porte, "sorcier": sorcier, "portail": milieu,
			"boss": boss, "normale": normale, "droite": droite}


func _convient(essai: Dictionary, joueur: Vector3, lac: Vector2, rayon_lac: float) -> bool:
	var boss: Vector3 = essai["boss"]
	if [essai["porte_sorcier"], essai["sorcier"], essai["portail"], boss].any(
			func(p): return absf(p.y - joueur.y) > 2.5 \
			or Vector2(p.x, p.z).distance_to(lac) < rayon_lac + 2.0):
		return false
	# Là où il se battra : libre, et à pied depuis son portail.
	if not PlaceDeCombat.libre(self, boss) or not PlaceDeCombat.accessible(self, essai["portail"], boss):
		return false
	return _a_vue(joueur, [essai["porte_sorcier"] + Vector3.UP * 4.0, essai["sorcier"] + Vector3.UP * 3.0,
			essai["portail"] + Vector3.UP * 5.0, boss + Vector3.UP * 3.0, boss + Vector3.UP * 9.0]) \
			and _libre(boss)


## La place autour du corps du boss, vue d'où se tient le joueur.
func place_du_retour(joueur: Vector3, corps: Vector3) -> Dictionary:
	var devant := (corps - joueur) * Vector3(1, 0, 1)
	devant = devant.normalized() if devant.length() > 0.1 else Vector3.FORWARD
	var droite := devant.cross(Vector3.UP)
	var essai := {}
	for sens: float in [1.0, -1.0]:
		var porte := _au_sol(corps - droite * sens * 13.0, corps.y)
		var sorcier := _au_sol(corps - droite * sens * 10.0, corps.y)
		essai = {"porte_sorcier": porte, "sorcier": sorcier, "boss": corps, "droite": droite * sens}
		if _a_vue(joueur, [porte + Vector3.UP * 4.0, sorcier + Vector3.UP * 3.0]):
			break
	return essai


var _horloge := 0.0


func _process(delta: float) -> void:
	_horloge += delta


## Le début de la scène : les repères se comptent à partir d'ici.
func top_depart() -> void:
	_horloge = 0.0


## Attend le repère [param secondes] de la scène (rien s'il est passé).
func jusqu_a(secondes: float) -> void:
	while _horloge < secondes * allure:
		await get_tree().process_frame
		if not is_inside_tree():
			return  # la carte s'est refermée en pleine scène


func attendre(secondes: float) -> void:
	await get_tree().create_timer(maxf(secondes * allure, 0.01), false).timeout


## Les îles montent du lac l'une après l'autre. Ce sont des copies à regarder :
## l'appelant pose ensuite la vraie, avec ses collisions.
func iles_montent(iles: Node3D, hauteur_finale: float, reglages: Dictionary) -> Array:
	var copies := []
	var duree := float(reglages.get("montee_ile_s", 5.0))
	var intervalle := float(reglages.get("intervalle_ile_s", 1.5))
	var modeles := iles.find_children("Ile*", "MeshInstance3D", false, false)
	var animation: Tween
	for i in modeles.size():
		var modele: MeshInstance3D = modeles[i]
		var copie := MeshInstance3D.new()
		copie.mesh = modele.mesh
		copie.material_override = modele.material_override
		# Ce qui est posé sur l'île (ses cascades) monte avec elle.
		for enfant in modele.get_children():
			copie.add_child(enfant.duplicate())
		add_child(copie)
		var fin := modele.global_transform
		fin.origin.y += hauteur_finale - iles.position.y
		copie.global_transform = fin
		copie.global_position.y -= modele.mesh.get_aabb().end.y + 4.0
		copie.visible = false
		_ruissellement(copie)
		copies.append(copie)
		animation = create_tween()
		animation.tween_interval(maxf(i * intervalle * allure, 0.001))
		animation.tween_callback(copie.show)
		animation.tween_callback(sonner.bind(reglages.get("son_grondement", ""), fin.origin))
		animation.tween_property(copie, "global_position", fin.origin, duree * allure) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if animation != null:
		await animation.finished
	return copies


## Le boss sort lentement de son portail : ce qui est encore derrière est coupé.
func boss_sort(corps: Node3D, scene: Dictionary, joueur: Vector3, reglages: Dictionary) -> void:
	var normale: Vector3 = scene["normale"]
	var fin: Vector3 = scene["boss"]
	var debut: Vector3 = scene["portail"] - normale * SORTIE_BOSS
	debut.y = fin.y
	var avant := _couper(corps, scene["portail"], normale)
	_tourner(corps, normale)
	corps.global_position = debut
	var lecteur: Variant = corps.get("lecteur")
	if lecteur is AnimationPlayer:
		lecteur.process_mode = Node.PROCESS_MODE_ALWAYS
		# Il a pu être mis en sommeil avec le joueur au loin.
		lecteur.active = true
	if corps.has_method("_geste"):
		corps._geste("marche")
	await _marcher(corps, lecteur, debut, fin, reglages)
	_decouper(avant)
	if corps.has_method("_geste"):
		corps._geste("attente")
	var vers: Vector3 = (joueur - fin) * Vector3(1, 0, 1)
	var cap := atan2(normale.x, normale.z)
	var tourne := create_tween()
	tourne.tween_method(func(angle: float): _tourner(corps, Vector3(sin(angle), 0.0, cos(angle))),
			cap, cap + angle_difference(cap, atan2(vers.x, vers.z)),
			maxf(float(reglages.get("tete_s", 1.5)) * allure, 0.01)).set_trans(Tween.TRANS_SINE)
	await tourne.finished
	if lecteur is AnimationPlayer:
		lecteur.process_mode = Node.PROCESS_MODE_INHERIT


# La marche est menée par la distance parcourue : la pose du clip suit le sol,
# les pattes ne glissent pas, et il finit sur un pas entier.
func _marcher(corps: Node3D, lecteur: Variant, debut: Vector3, fin: Vector3,
		reglages: Dictionary) -> void:
	var longueur := Vector2(fin.x - debut.x, fin.z - debut.z).length()
	var clip := ""
	var cycle_s := 0.0
	if lecteur is AnimationPlayer and lecteur.has_animation("marche"):
		clip = "marche"
		cycle_s = lecteur.get_animation(clip).length
		lecteur.play(clip, 0.0, 0.0)
	var pas_m := 1.95
	if cycle_s > 0.0 and corps.has_method("pas_marche"):
		pas_m = corps.pas_marche() * cycle_s / 2.0
	# Un nombre entier de demi-cycles sur le trajet.
	var demi := longueur / maxf(roundf(longueur / pas_m), 1.0)
	var faits := [0]
	var avancer := func(parcouru: float) -> void:
		var ici := debut.lerp(fin, parcouru / maxf(longueur, 0.01))
		# Sur la rive, les pattes restent au sol.
		# (borné : derrière le portail, il peut y avoir le lac).
		if corps.has_method("_hauteur_sol"):
			ici.y = clampf(corps._hauteur_sol(ici), fin.y - 1.0, fin.y + 1.0)
		corps.global_position = ici
		if clip != "":
			lecteur.seek(fposmod(parcouru / demi * cycle_s / 2.0, cycle_s), true)
		if int(parcouru / demi) > faits[0]:
			faits[0] = int(parcouru / demi)
			sonner(reglages.get("son_pas", ""), ici)
			var cote := Vector3(randf_range(-6, 6), 0.0, randf_range(-6, 6))
			EffetsSorts.eclair(self, fin + cote + Vector3.UP * 14.0, fin + cote)
	var duree := float(reglages.get("boss_sort_s", 5.5))
	var marche := create_tween()
	marche.tween_method(avancer, 0.0, longueur, duree * allure) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await marche.finished


## Le cri et la caméra qui tremble un peu.
func rugissement(corps: Node3D, duree: float, reglages: Dictionary) -> void:
	sonner(reglages.get("son_rugissement", ""), corps.global_position)
	if corps.has_method("_geste"):
		corps._geste("rugit")
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var force := float(reglages.get("secousse", 0.12))
	var secousse := create_tween()
	for i in maxi(int(duree / 0.05), 2):
		var reste := 1.0 - i * 0.05 / maxf(duree, 0.05)
		secousse.tween_property(camera, "h_offset", randf_range(-force, force) * reste, 0.05 * allure)
		secousse.parallel().tween_property(camera, "v_offset", randf_range(-force, force) * reste, 0.05 * allure)
	secousse.tween_property(camera, "h_offset", 0.0, 0.05 * allure)
	secousse.parallel().tween_property(camera, "v_offset", 0.0, 0.05 * allure)


func sonner(evenement: String, position_du_son: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null and evenement != "":
		sons.jouer(evenement, position_du_son)


func _tourner(corps: Node3D, direction: Vector3) -> void:
	if corps.has_method("_regarder") and corps.get("modele_racine") != null:
		corps._regarder(direction)


func _couper(corps: Node3D, point: Vector3, normale: Vector3) -> Array:
	var avant := []
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh == null or _est_un_effet(maille, corps):
			continue
		for i in maille.mesh.get_surface_count():
			var origine := maille.get_active_material(i) as BaseMaterial3D
			var matiere := matiere_de_coupe(origine, point, normale)
			avant.append([maille, i, maille.get_surface_override_material(i)])
			maille.set_surface_override_material(i, matiere)
		if maille.material_override != null:
			avant.append([maille, maille.material_override])
			maille.material_override = null
	return avant


# Ses attaques au sol sont accrochées à lui, mais ce n'est pas son corps : elles gardent leur
# dessin, qu'elles règlent à chaque image (effets_dragons/zone_dragon.gd). Ses étiquettes aussi
# (son nom, le signe de son butin, signes.gd : sans dessin, le signe ne peut plus grandir).
static func _est_un_effet(maille: Node, corps: Node3D) -> bool:
	var noeud := maille
	while noeud != null and noeud != corps:
		if noeud is Label3D:
			return true
		# Une fois partie, l'attaque n'est plus une annonce, mais son feu est toujours là.
		if noeud.is_in_group("annonce_sol") or noeud.is_in_group("effets_dragons"):
			return true
		noeud = noeud.get_parent()
	return false


# Le programme est gardé : compilé une fois, au préchauffage.
static var _programme: Shader


static func matiere_de_coupe(origine: BaseMaterial3D, point: Vector3,
		normale: Vector3) -> ShaderMaterial:
	if _programme == null:
		_programme = Shader.new()
		_programme.code = COUPE
	var matiere := ShaderMaterial.new()
	matiere.shader = _programme
	matiere.set_shader_parameter("point", point)
	matiere.set_shader_parameter("normale", normale)
	if origine != null:
		matiere.set_shader_parameter("teinte", origine.albedo_color)
		if origine.albedo_texture != null:
			matiere.set_shader_parameter("image", origine.albedo_texture)
	return matiere


func _decouper(avant: Array) -> void:
	for ancien in avant:
		if not is_instance_valid(ancien[0]):
			continue
		if ancien.size() == 2:
			ancien[0].material_override = ancien[1]
		else:
			ancien[0].set_surface_override_material(ancien[1], ancien[2])


func _ruissellement(copie: MeshInstance3D) -> void:
	var boite := copie.mesh.get_aabb()
	var eau := CPUParticles3D.new()
	var goutte := BoxMesh.new()
	goutte.size = Vector3(0.12, 0.9, 0.12)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(0.7, 0.85, 1.0)
	goutte.material = matiere
	eau.mesh = Signes.goutte() if Signes.actif() else goutte
	eau.amount = 60
	eau.lifetime = 1.6
	eau.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	eau.emission_box_extents = Vector3(boite.size.x * 0.3, 0.5, boite.size.z * 0.3)
	eau.direction = Vector3.DOWN
	eau.spread = 8.0
	eau.gravity = Vector3(0.0, -20.0, 0.0)
	eau.position = boite.get_center() + Vector3.DOWN * boite.size.y * 0.3
	copie.add_child(eau)


func _au_sol(point: Vector3, defaut: float) -> Vector3:
	var touche := _rayon(Vector3(point.x, defaut + 6.0, point.z), Vector3(point.x, defaut - 8.0, point.z))
	point.y = touche["position"].y if not touche.is_empty() else defaut
	return point


## Premier décor touché : les créatures et le joueur ne comptent pas.
func _rayon(de: Vector3, a: Vector3) -> Dictionary:
	var demande := PhysicsRayQueryParameters3D.create(de, a)
	var ignores: Array[RID] = []
	for essai in 12:
		demande.exclude = ignores
		var touche := get_world_3d().direct_space_state.intersect_ray(demande)
		if touche.is_empty() or not touche["collider"] is CharacterBody3D:
			return touche
		ignores.append(touche["rid"])
	return {}


func _a_vue(joueur: Vector3, cibles: Array) -> bool:
	var camera := get_viewport().get_camera_3d()
	var oeil := joueur + Vector3.UP * 3.0
	if camera != null and camera.global_position.distance_to(joueur) < 20.0:
		oeil = camera.global_position
	return cibles.all(func(cible): return _rayon(oeil, cible).is_empty())


## Le volume du boss est libre de tout décor.
func _libre(pied: Vector3) -> bool:
	var boite := BoxShape3D.new()
	boite.size = Vector3(8.0, 8.0, 8.0)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform = Transform3D(Basis.IDENTITY, pied + Vector3.UP * 5.2)
	return get_world_3d().direct_space_state.intersect_shape(demande, 8).all(
			func(t): return t["collider"] is CharacterBody3D)
