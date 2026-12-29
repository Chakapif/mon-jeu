extends "res://scripts/effets_zone/annonce.gd"
## =============================================================================
## choc.gd — L'annonce, puis un coup qui a du poids
## =============================================================================
## Au coup, des dalles du vrai sol se dressent, des éclats sautent, la poussière file
## jusqu'au bord, et la trace reste un moment avant de s'effacer. Rien ne dépasse de la zone.
## La « forme » dit d'où vient la force ; ses réglages : « choc », dans effets_zone.json.
##   cratere    un coup vertical : les dalles s'ouvrent autour, de plus en plus hautes
##   onde       un corps qui retombe : une vague court du milieu au bord, puis se couche
##   gerbe      un bloc tombe du ciel pendant l'annonce et se plante au milieu
##   sillons    un balayage : trois arcs labourés d'un côté à l'autre
##   entailles  des serres : trois traits droits, la terre rejetée de chaque côté
## Tout le reste est comme annonce.gd : scenes/effets_zone/choc.tscn au lieu d'annonce.tscn.

const DALLES := preload("res://scripts/effets_zone/dalles_levees.gdshader")
const CHASSEE := preload("res://scripts/effets_zone/poussiere_du_choc.gdshader")
const QUEUE_DE_FEU := preload("res://scripts/effets_zone/queue_de_feu.gdshader")
const ROCHER := preload("res://scripts/effets_zone/rocher_qui_tombe.gdshader")
const ARCS := [0.4, 0.68, 0.93]  # les trois sillons, en part de la portée
const TENDUE := 0.32             # l'écart entre deux entailles, comme l'ombre dans sol.gdshader

@export var forme := "cratere"
## D'où tombe le bloc d'une « gerbe » : un sens, dans le monde. Nul : tiré au sort.
var tombe_de := Vector3.ZERO
## Des « sillons » : 1 pour un balayage de la droite de celui qui frappe vers sa gauche, -1 pour l'inverse.
var sens_du_balayage := 1.0

var milieu := Vector3.ZERO  # d'où part le choc, dans le repère de la zone
var rayon := 1.0            # de là au bord le plus loin

var _pied := Vector3.ZERO  # celui qui balaie, dans le monde
var _r := {}
var _rocher: MeshInstance3D
var _fumee_du_rocher: CPUParticles3D
var _queue: MeshInstance3D  # le feu qu'il laisse derrière lui, s'il brûle
var _depart := Vector3.ZERO


func _init() -> void:
	super()
	style = "choc"


## Le bloc est tombé : il fait partie de la trace.
func duree_apres() -> float:
	return maxf(super(), float(fiche["trace_s"]))


# Un balayage s'annonce comme il frappe : le sol se fend d'un côté, puis de proche en proche.
func _commencer(repere: Transform3D, zones: Array, morceaux: Array, depuis: Vector3) -> void:
	_pied = depuis
	if forme == "sillons":
		var axe := repere * _centre(morceaux) - depuis
		depuis -= Vector3.UP.cross(axe) * sens_du_balayage * 2.5
	super(repere, zones, morceaux, depuis)


func _preparer() -> void:
	var sienne := matiere_de(boss)
	fiche = fiche.merged({"couleur": sienne["lueur"], "magie": sienne["lueur"]}, true)
	_r = fiche["formes"][forme]
	_nappe.material_override.set_shader_parameter("trace_s", fiche["trace_s"])
	milieu = to_local(_pied) * Vector3(1, 0, 1) if forme == "sillons" else _centre([_coins()])
	rayon = 0.1
	for coin in _coins():
		rayon = maxf(rayon, coin.distance_to(milieu))
	if _r.has("rocher_m"):
		_suspendre_le_rocher()


func _suivre(part: float) -> void:
	if _rocher == null:
		return
	# Il n'apparaît qu'une fois l'annonce lue, puis tombe de plus en plus vite.
	var u := clampf((part - 0.3) / 0.7, 0.0, 1.0)
	_rocher.visible = u > 0.0
	_fumee_du_rocher.emitting = u > 0.0 and part < 1.0
	_rocher.position = _depart.lerp(milieu, pow(u, 1.5)) + Vector3.UP * hauteur_ici(milieu)
	if age < 0.0:
		_rocher.rotation = Vector3(u * 5.0, 0.6, u * 3.0)
	if _queue != null:
		_queue.visible = _rocher.visible and age < 0.0
		_queue.position = _rocher.position
		_queue.material_override.set_shader_parameter("longue", float(matiere_de(boss)["queue_m"]) * smoothstep(0.0, 0.35, u))


func _frapper() -> void:
	if pieces.is_empty():
		return
	var teintes := _teintes()
	_dresser_les_dalles(teintes)
	_chasser_la_poussiere(teintes)


func _apres() -> void:
	if _rocher == null:
		return
	var trace := float(fiche["trace_s"])
	_rocher.material_override.set_shader_parameter("chaud", exp(-age * 1.6))
	_rocher.position.y = hauteur_ici(milieu) - _rocher.scale.y * 1.1 * smoothstep(0.6, 0.95, age / trace)
	_rocher.visible = age < trace
	if _queue != null:
		_queue.visible = false


# --- Ce qui se dresse ------------------------------------------------------------------

# Le dessus est le sol lui-même ; la tranche et ce qui luit viennent de la matière.
func _teintes() -> Dictionary:
	var sienne := matiere_de(boss)
	return {"pierre": _couleur_du_sol(), "cassure": Color(sienne.get("cassure", "4a4640")),
		"magie": Color(sienne["lueur"]), "poudre": Color(sienne["poudre"])}


func _dresser_les_dalles(teintes: Dictionary) -> void:
	var habit := matiere(DALLES)
	for nom: String in ["pierre", "cassure", "magie"]:
		habit.set_shader_parameter(nom, teintes[nom])
	for nom: String in ["onde_s", "tient_s", "defait_s"]:
		habit.set_shader_parameter(nom, _r[nom])
	var tas := []
	for i in Roche.FORMES:
		tas.append([])
	for place: Array in _places():
		tas[randi() % Roche.FORMES].append(place)
	for i in Roche.FORMES:
		if not tas[i].is_empty():
			_grains.append(semer_des_formes(Roche.dalle(i), tas[i], habit))


# Un semis serré sur toute la zone ; la forme garde ce qui lui sert et le penche.
func _places() -> Array:
	var cadre := AABB(milieu, Vector3.ZERO)
	for coin in _coins():
		cadre = cadre.expand(coin)
	var pas := float(_r["pas_m"])
	var trouvees := []
	for i in ceili(cadre.size.x / pas) + 1:
		for j in ceili(cadre.size.z / pas) + 1:
			var ici := cadre.position + Vector3(i + randf_range(-0.4, 0.4), 0.0, j + randf_range(-0.4, 0.4)) * pas
			ici.y = 0.0
			var vu := _selon_la_forme(ici)
			# Elle rétrécit près du bord : rien ne dépasse de ce qui blesse.
			var taille := minf(randf_range(_r["dalle_m"][0], _r["dalle_m"][1]) * float(vu.get("gros", 1.0)), jusqu_au_bord(ici) * 1.7)
			if vu.is_empty() or taille < 0.2:
				continue
			var sort := lerpf(_r["leve_m"][0], _r["leve_m"][1], vu["fort"]) * randf_range(0.6, 1.25)
			var angle := lerpf(_r["penche"][0], _r["penche"][1], vu["fort"]) * randf_range(0.7, 1.2)
			var sens: Vector3 = (vu["sens"] as Vector3).rotated(Vector3.UP, randf_range(-0.35, 0.35))
			var pose := Basis(Vector3.UP.cross(sens).normalized(), angle) * Basis(Vector3.UP, randf() * TAU)
			trouvees.append([Transform3D(pose.scaled_local(Vector3(taille, taille * 1.3, taille)), Vector3(ici.x, hauteur_ici(ici) + sort, ici.z)),
				Color(vu["retard"], randf(), sort, taille)])
	return trouvees


# {fort : de 0 à 1, sens : où elle penche, retard : de 0 à 1}, ou rien : pas de dalle là.
func _selon_la_forme(ici: Vector3) -> Dictionary:
	var ecart := ici - milieu
	var loin := ecart.length() / rayon
	var dehors := ecart.normalized() if loin > 0.01 else Vector3.RIGHT
	match forme:
		"cratere":
			if randf() > smoothstep(0.12, 0.5, loin):
				return {}
			return {"fort": loin, "sens": dehors, "retard": loin}
		"onde":
			if loin < 0.15:
				return {}
			return {"fort": 1.0 - 0.6 * loin, "sens": dehors, "retard": loin}
		"gerbe":
			if randf() < loin * 0.75:
				return {}
			return {"fort": 1.0 - loin, "sens": dehors, "retard": loin}
		"sillons":
			var arc := INF
			for part: float in ARCS:
				arc = minf(arc, absf(loin - part) * rayon)
			if arc > 0.36:
				return {}
			var cote := _part_du_balayage(ecart)
			return {"fort": cote, "sens": Vector3.UP.cross(dehors) * sens_du_balayage, "retard": cote, "gros": 1.0 - 0.6 * arc}
	# « entailles » : le même dessin que l'ombre des serres, dans sol.gdshader.
	var courbe := ecart.x + 0.12 * ecart.z * ecart.z / rayon
	var fente := roundf(clampf(courbe / (rayon * TENDUE), -1.0, 1.0)) * rayon * TENDUE
	var a_cote := courbe - fente
	if absf(a_cote) < 0.12 or absf(a_cote) > 0.55 or absf(ecart.z) > rayon * 0.78:
		return {}
	return {"fort": 1.0 - absf(ecart.z) / rayon, "sens": Vector3.RIGHT * signf(a_cote), "retard": 0.5 + 0.5 * ecart.z / rayon}


# Où en est ce point sur le balayage, de 0 à 1.
func _part_du_balayage(ecart: Vector3) -> float:
	var axe := _centre([_coins()]) - milieu
	var angle := Vector2(axe.x, axe.z).angle_to(Vector2(ecart.x, ecart.z))
	var large := 0.01
	for coin in _coins():
		var la := coin - milieu
		if la.length() > rayon * 0.5:
			large = maxf(large, absf(Vector2(axe.x, axe.z).angle_to(Vector2(la.x, la.z))))
	return clampf(0.5 - 0.5 * sens_du_balayage * angle / large, 0.0, 1.0)


# --- Ce qui vole -----------------------------------------------------------------------

func _chasser_la_poussiere(teintes: Dictionary) -> void:
	var habit := matiere(CHASSEE)
	habit.set_shader_parameter("planche", FUMEE)
	habit.set_shader_parameter("poudre", teintes["poudre"])
	habit.set_shader_parameter("magie", teintes["magie"])
	for nom: String in ["taille_m", "haut_m", "opacite", "vie_s"]:
		habit.set_shader_parameter(nom, _r["poussiere"][nom])
	habit.render_priority = 3
	var places := []
	for i in int(_r["poussiere"]["nombre"]):
		var un := _au_hasard()
		var deux := _au_hasard()
		var la := un if un.distance_to(milieu) > deux.distance_to(milieu) else deux
		la.y = hauteur_ici(la)
		places.append([Transform3D(Basis.IDENTITY, la), Color(milieu.x - la.x, milieu.z - la.z, randf(), randf())])
	_grains.append(semer_des_formes(carre_nu(), places, habit))


# --- Le bloc qui tombe -----------------------------------------------------------------

func _suspendre_le_rocher() -> void:
	var teintes := _teintes()
	var habit := matiere(ROCHER)
	habit.set_shader_parameter("cassure", teintes["cassure"])
	habit.set_shader_parameter("magie", teintes["magie"])
	_rocher = image(Roche.bloc(randi() % Roche.FORMES), habit)
	_rocher.scale = Vector3.ONE * float(_r["rocher_m"])
	_rocher.visible = false
	var de := global_basis.inverse() * tombe_de if tombe_de != Vector3.ZERO else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	_depart = milieu + Vector3.UP * float(_r["tombe_m"]) + de.normalized() * float(_r["tombe_m"]) * 0.35
	_rocher.position = _depart
	_fumee_du_rocher = _trainee(teintes["poudre"])
	_rocher.add_child(_fumee_du_rocher)
	var chute := (global_basis * (milieu - _depart)).normalized()
	habit.set_shader_parameter("chute", chute)
	if not matiere_de(boss).has("queue_m"):
		return
	var feu := matiere(QUEUE_DE_FEU)
	feu.set_shader_parameter("vers", -chute)
	feu.set_shader_parameter("large", float(_r["rocher_m"]) * 1.7)
	feu.set_shader_parameter("hasard", randf() * 7.0)
	_queue = image(carre_nu(), feu)
	_queue.name = "QueueDeFeu"
	_queue.visible = false
	_queue.extra_cull_margin = 12.0


func _trainee(poudre: Color) -> CPUParticles3D:
	var habit := StandardMaterial3D.new()
	habit.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	habit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	habit.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	habit.particles_anim_h_frames = 8
	habit.particles_anim_v_frames = 8
	habit.vertex_color_use_as_albedo = true
	habit.albedo_texture = FUMEE
	var carre_de_fumee := carre_nu()
	carre_de_fumee.material = habit
	var fumee := CPUParticles3D.new()
	fumee.mesh = carre_de_fumee
	fumee.amount = 36
	fumee.lifetime = 0.9
	fumee.emitting = false
	fumee.local_coords = false
	fumee.gravity = Vector3.UP * 0.6
	fumee.initial_velocity_max = 0.6
	fumee.spread = 180.0
	fumee.angle_max = 360.0
	fumee.anim_speed_min = 0.8
	fumee.anim_speed_max = 1.0
	fumee.scale_amount_min = float(_r["rocher_m"]) * 0.9
	fumee.scale_amount_max = float(_r["rocher_m"]) * 1.7
	var fondu := Gradient.new()
	fondu.set_color(0, Color(poudre, 0.55))
	fondu.set_color(1, Color(poudre, 0.0))
	fumee.color_ramp = fondu
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return fumee
