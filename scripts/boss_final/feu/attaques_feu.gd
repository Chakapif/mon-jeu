extends Node3D
## =============================================================================
## attaques_feu.gd — Les attaques du Phénix, chacune annoncée avant de partir
## =============================================================================
## ROUGE, on dashe (ou on en sort en courant) :
##   traversee  : une bande sur la lave, puis il la traverse et laisse un mur de feu,
##                qui croise ceux qui brûlent déjà ;
##   faux       : la même, par un mirage, sans mur ;
##   plumes     : un cercle de plumes autour du joueur, qui explosent ;
##   jaillit    : sa lueur fonce sous le joueur, il sort de la lave, et sa chute fait
##                partir une vague rase ;
##   vague      : un mur de lave balaie le lac, avec un seul passage.
## JAUNE, on pare :
##   aile       : un anneau se resserre sur le joueur, puis l'oiseau frappe.
## AU RAS DU SOL, on saute :
##   vague_rase : un cercle de flammes basses qui grandit autour de lui ;
##   aile_rase  : cloué au sol, il fait tourner une aile en feu autour de lui.
## Pendant un dash, le rouge passe à travers le joueur : esquive(). Le ras du sol, non.
## Ce script dit qui est touché, et par quoi ; plateforme_feu.gd décide du prix.
## Tout est dans le repère du lac (x, z).

signal commencee(quoi: String)
signal touche(joueur: Node3D, quoi: String)
## Une attaque « au ras du sol » est passée sous ses pieds, ou une rouge l'a manqué.
signal evite(joueur: Node3D, quoi: String)
## [param depuis] : le point du lac d'où l'oiseau est parti.
signal pare(joueur: Node3D, depuis: Vector2)

const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const HAUTEUR_TOUCHEE := 3.0  # un saut n'évite rien
const FONCENT := ["traversee", "faux"]
# Des flammes debout, sur un cylindre ou un panneau. « pied » : UV.y au pied, 0 en haut.
const FLAMMES := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec4 couleur : source_color;
uniform float langues = 40.0;
uniform float force = 1.0;
uniform float pied = 1.0;
void fragment() {
	float haut = clamp(1.0 - UV.y / pied, 0.0, 1.0);
	float u = UV.x * langues;
	float langue = 0.72 + 0.28 * sin(u + TIME * 9.0) * sin(u * 0.37 - TIME * 6.0);
	ALBEDO = mix(vec3(1.0), couleur.rgb, smoothstep(0.0, 0.8, haut));
	ALPHA = smoothstep(langue, langue - 0.35, haut) * force;
}"


class Attaque:
	var sorte: String
	var joueur: Node3D
	var oiseau: Node3D
	var annonce := 1.0
	var restant := 0.0
	var verrou := 0.8         # elle cesse de suivre le joueur, si longtemps avant le coup
	var fixee := false
	var centre := Vector2.ZERO
	var direction := Vector2.RIGHT
	var rayon := 1.0
	var passage := 0.0        # vague : où est le trou, le long du mur
	var avance := 0.0         # vagues, traversée : mètres parcourus ; sinon, secondes
	var active := false       # l'annonce est finie, l'attaque passe
	var passes: Array = []    # au ras du sol : ceux sous qui elle est déjà passée
	var sens := 1.0           # aile rase : dans quel sens elle tourne
	var depart := Vector3.ZERO
	var visuel: Node3D
	var matiere: StandardMaterial3D
	var flammes: ShaderMaterial


class Mur:
	var a: Vector2
	var b: Vector2
	var reste: float
	var visuel: Node3D


var fiche: Dictionary
var rayon_lac := 30.0
var en_cours: Array[Attaque] = []
var murs: Array[Mur] = []
## Secondes que brûle un mur de feu.
var mur_s := 5.0
## () -> les joueurs qu'on a le droit de toucher.
var touchables: Callable
var _dashs := {}  # joueur -> secondes pendant lesquelles le rouge le traverse encore


func preparer(valeurs: Dictionary, rayon: float) -> void:
	fiche = valeurs
	rayon_lac = rayon


## [param annonce] : secondes d'annonce, à la place de celles des réglages.
func lancer(sorte: String, joueur: Node3D, oiseau: Node3D, annonce := 0.0) -> void:
	var reglage: Dictionary = fiche[sorte]
	var a := Attaque.new()
	a.sorte = sorte
	a.joueur = joueur
	a.oiseau = oiseau
	a.annonce = annonce if annonce > 0.0 else float(reglage.get("annonce_s", fiche["annonce_s"]))
	a.restant = a.annonce
	a.verrou = float(reglage.get("verrou_s", fiche["verrou_s"]))
	a.centre = _a_plat(joueur)
	a.rayon = float(reglage.get("rayon_m", 4.0))
	a.sens = 1.0 if randf() < 0.5 else -1.0
	if oiseau != null:
		var vers := a.centre - Vector2(oiseau.position.x, oiseau.position.z)
		a.direction = vers.normalized() if vers.length() > 1.0 else Vector2.RIGHT.rotated(randf() * TAU)
	if sorte == "traversee":
		a.direction = _croiser_les_murs(a.direction)
	if sorte in ["vague_rase", "aile_rase"]:
		a.centre = Vector2(oiseau.position.x, oiseau.position.z)
	if sorte == "vague":
		a.direction = Vector2.RIGHT.rotated(randf() * TAU)
		a.passage = randf_range(-0.5, 0.5) * rayon_lac
	_dessiner(a)
	en_cours.append(a)
	commencee.emit(sorte)


# La direction la plus proche de [param vers] qui coupe tous les murs assez en travers :
# trois murs font ainsi de grandes parts, jamais des bandes étroites.
func _croiser_les_murs(vers: Vector2) -> Vector2:
	if murs.is_empty():
		return vers
	var angle := deg_to_rad(float(fiche["mur"]["croise_deg"]))
	var choisie := vers
	var note := -INF
	for mur in murs:
		for essai: Vector2 in [(mur.b - mur.a).normalized().rotated(angle), (mur.b - mur.a).normalized().rotated(-angle)]:
			var en_travers: float = murs.map(func(autre: Mur) -> float:
				return absf(essai.cross((autre.b - autre.a).normalized()))).min()
			var ici_note := absf(essai.dot(vers)) + (10.0 if en_travers > sin(angle) - 0.1 else 0.0)
			if ici_note > note:
				note = ici_note
				choisie = essai if essai.dot(vers) >= 0.0 else -essai
	return choisie


func tout_effacer() -> void:
	for a in en_cours:
		a.visuel.queue_free()
	en_cours.clear()
	for mur in murs:
		mur.visuel.queue_free()
	murs.clear()


## Projette [param joueur] vers le haut. Posé au sol, player.gd remettrait sa
## vitesse à zéro : on le décolle tout de suite.
static func projeter(joueur: Node3D, vitesse: float) -> void:
	joueur.velocity = Vector3.UP * vitesse
	joueur.move_and_slide()


## Vrai si cet oiseau est occupé par une attaque qui le déplace.
func occupe(oiseau: Node3D) -> bool:
	return en_cours.any(func(a: Attaque) -> bool: return a.oiseau == oiseau)


## Ce joueur vient de partir en dash : le rouge le traverse pendant [param duree] secondes.
func dasher(joueur: Node3D, duree: float) -> void:
	_dashs[joueur] = duree + float(fiche["dash_marge_s"])


func esquive(joueur: Node3D) -> bool:
	return _dashs.get(joueur, 0.0) > 0.0


func _a_plat(noeud: Node3D) -> Vector2:
	var p := to_local(noeud.global_position)
	return Vector2(p.x, p.z)


## Le rouge le touche-t-il ici ? Ni en plein dash, ni très haut (projeté, recraché).
func expose(joueur: Node3D) -> bool:
	return to_local(joueur.global_position).y < HAUTEUR_TOUCHEE and not esquive(joueur)


func avancer(delta: float) -> void:
	for joueur in _dashs.keys():
		_dashs[joueur] -= delta
		if _dashs[joueur] <= 0.0:
			_dashs.erase(joueur)
	for a in en_cours.duplicate():
		if not is_instance_valid(a.joueur) or (a.oiseau != null and not is_instance_valid(a.oiseau)):
			_finir(a)
			continue
		if a.active:
			_poursuivre(a, delta)
			continue
		a.restant -= delta
		_annoncer(a)
		if a.restant <= 0.0:
			_partir(a)
	for mur in murs.duplicate():
		mur.reste -= delta
		if mur.reste <= 0.0:
			mur.visuel.queue_free()
			murs.erase(mur)
			continue
		for joueur in touchables.call():
			var ici := _a_plat(joueur)
			if expose(joueur) and Geometry2D.get_closest_point_to_segment(ici, mur.a, mur.b) \
					.distance_to(ici) <= float(fiche["mur"]["epaisseur_m"]) / 2.0:
				touche.emit(joueur, "mur")


# Suit le joueur, puis se fixe « verrou_s » avant le coup. Le jaune ne lâche pas.
func _annoncer(a: Attaque) -> void:
	if a.restant > a.verrou and (a.sorte in FONCENT or a.sorte == "jaillit"):
		a.centre = _a_plat(a.joueur)
	var part := clampf(1.0 - a.restant / a.annonce, 0.0, 1.0)
	match a.sorte:
		"aile":
			a.visuel.global_position = a.joueur.global_position + Vector3.UP * 0.9
			a.visuel.scale = Vector3.ONE * lerpf(6.0, 1.6, part)
			a.visuel.rotation = Vector3(part * 3.0, part * 5.0, 0.0)
			if a.restant > a.verrou:
				_tourner_autour(a)
			else:
				if not a.fixee:
					a.fixee = true
					a.depart = a.oiseau.position
					a.oiseau.pose = Phenix.Pose.FLECHE
				_voler(a.oiseau, a.depart.lerp(to_local(a.joueur.global_position) + Vector3.UP,
					clampf(1.0 - a.restant / a.verrou, 0.0, 1.0)))
			return
		"traversee", "faux":
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
			# Il recule au bord du lac, dans l'axe de la bande.
			var recul := a.centre - a.direction * (rayon_lac + 6.0 + a.centre.dot(a.direction))
			_voler(a.oiseau, a.oiseau.position.lerp(Vector3(recul.x, 2.5, recul.y), 0.06))
			a.oiseau.se_tourner(Vector3(a.direction.x, 0.0, a.direction.y))
		"jaillit":
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
			# Sa lueur fonce sous le joueur, et y reste jusqu'au bout.
			_voler(a.oiseau, a.oiseau.position.move_toward(Vector3(a.centre.x, 0.0, a.centre.y),
				float(fiche["jaillit"]["vitesse"]) * get_physics_process_delta_time()))
		"vague_rase":
			_s_approcher(a, part)
			return
		"aile_rase":
			# L'aile se tend du côté opposé au joueur, puis prend de l'élan.
			a.visuel.scale = Vector3(1.0, 1.0, maxf(smoothstep(0.0, 0.6, part), 0.05))
			a.flammes.set_shader_parameter("force", lerpf(0.3, 1.0, part))
			a.avance = -0.35 * smoothstep(0.6, 1.0, part)
			_tourner_l_aile(a)
			return
	if a.matiere != null:
		a.matiere.albedo_color.a = lerpf(0.15, 0.5, part) + (0.25 if a.restant <= a.verrou else 0.0)


# Avant le coup d'aile, il tourne autour du joueur : il faut suivre des yeux d'où il
# viendra, c'est là qu'il retombera une fois paré.
func _tourner_autour(a: Attaque) -> void:
	var centre := _a_plat(a.joueur)
	var ici := centre + place_dans(a, get_physics_process_delta_time())
	_voler(a.oiseau, Vector3(ici.x, a.oiseau.position.y, ici.y))


## Où sera l'oiseau, vu du joueur, dans [param dans] secondes de sa ronde.
func place_dans(a: Attaque, dans: float) -> Vector2:
	var reglage: Dictionary = fiche["aile"]
	var ecart := _a_plat(a.oiseau) - _a_plat(a.joueur)
	var pas := float(reglage["ronde_m_s"]) * dans
	var voulu := clampf(ecart.length(), float(reglage["ronde_m"][0]), float(reglage["ronde_m"][1]))
	# Parti de plus loin, il se presse : il est à sa distance quand le coup se verrouille.
	var presse := maxf(float(reglage["ronde_m_s"]), absf(ecart.length() - voulu) / maxf(a.restant - a.verrou, 0.05))
	var loin := move_toward(ecart.length(), voulu, presse * dans)
	return Vector2.from_angle(ecart.angle() + a.sens * pas / maxf(loin, 1.0)) * loin


# Avant la vague rase, il vient planer à quelques mètres du joueur et descend au ras
# de la lave, au milieu d'un cercle de petites flammes.
func _s_approcher(a: Attaque, part: float) -> void:
	if a.restant > a.verrou:
		var joueur := _a_plat(a.joueur)
		var ecart := a.centre - joueur
		var place := joueur + (ecart.normalized() if ecart.length() > 0.5 else Vector2.RIGHT) \
			* float(fiche["vague_rase"]["part_a_m"])
		a.centre = a.centre.move_toward(place.limit_length(rayon_lac - 4.0),
			float(fiche["vague_rase"]["approche"]) * get_physics_process_delta_time())
	_voler(a.oiseau, Vector3(a.centre.x, lerpf(a.oiseau.position.y, 1.2, 0.12 * part), a.centre.y))
	a.oiseau.se_tourner(Vector3(-a.centre.x, 0.0, -a.centre.y) + to_local(a.joueur.global_position))
	_grandir(a, lerpf(3.2, 1.6, part))
	a.flammes.set_shader_parameter("force", lerpf(0.2, 0.9, part))


func _partir(a: Attaque) -> void:
	match a.sorte:
		"aile":
			_relever(a.oiseau)
			_finir(a)
			if a.joueur in touchables.call():
				if a.joueur.get_node("CombatJoueur").bloque_le_coup():
					pare.emit(a.joueur, Vector2(a.depart.x, a.depart.z))
				else:
					touche.emit(a.joueur, "aile")
		"plumes":
			_exploser(a, "plumes")
			_finir(a)
		"jaillit":
			_exploser(a, "geyser")
			a.active = true
			a.avance = 0.0
			a.visuel.visible = false
			a.oiseau.sous_la_lave = false
		"traversee", "faux":
			a.active = true
			a.avance = 0.0
			a.depart = a.oiseau.position
			a.oiseau.pose = Phenix.Pose.FLECHE
		"vague":
			a.active = true
			a.avance = 0.0
		"vague_rase":
			_relever(a.oiseau)
			_partir_en_rond(a)
		"aile_rase":
			a.active = true


# Les disques rouges : qui y est encore ?
func _exploser(a: Attaque, quoi: String) -> void:
	for joueur in touchables.call():
		if expose(joueur) and _dans_les_disques(a, _a_plat(joueur)):
			touche.emit(joueur, quoi)
		else:
			evite.emit(joueur, a.sorte)
	_eclater(a)


func _partir_en_rond(a: Attaque) -> void:
	a.oiseau = null  # elle court toute seule : il peut déjà faire autre chose
	a.active = true
	a.avance = 0.5
	a.flammes.set_shader_parameter("force", 1.0)


func _poursuivre(a: Attaque, delta: float) -> void:
	match a.sorte:
		"traversee", "faux":
			_traverser(a, delta)
		"vague":
			_balayer_le_lac(a, delta)
		"jaillit":
			_retomber(a, delta)
		"vague_rase":
			_courir_en_rond(a, delta)
		"aile_rase":
			_faire_le_tour(a, delta)


func _traverser(a: Attaque, delta: float) -> void:
	var reglage: Dictionary = fiche[a.sorte]
	a.avance += float(reglage["vitesse"]) * delta
	var long := (rayon_lac + 6.0) * 2.0
	var part := minf(a.avance / long, 1.0)
	var debut := a.centre - a.direction * (a.centre.dot(a.direction) + rayon_lac + 6.0)
	var ici := debut + a.direction * long * part
	_voler(a.oiseau, Vector3(ici.x, 1.6, ici.y))
	for joueur in touchables.call():
		var p := _a_plat(joueur) - ici
		if absf(p.dot(a.direction)) >= 3.0 or joueur in a.passes:
			continue
		if absf(p.cross(a.direction)) <= float(reglage["largeur_m"]) / 2.0 and expose(joueur):
			a.passes.append(joueur)
			touche.emit(joueur, "mirage" if a.sorte == "faux" else "traversee")
		elif p.dot(a.direction) < 0.0:
			a.passes.append(joueur)
			evite.emit(joueur, a.sorte)
	if part >= 1.0:
		if a.sorte == "traversee":
			_bruler(debut + a.direction * 6.0, ici - a.direction * 6.0)
		_relever(a.oiseau)
		_finir(a)


# La vague : une ligne qui avance d'un bord à l'autre, percée d'un trou.
func _balayer_le_lac(a: Attaque, delta: float) -> void:
	var reglage: Dictionary = fiche["vague"]
	a.avance += float(reglage["vitesse"]) * delta
	var place := a.avance - rayon_lac - 2.0
	a.visuel.position = Vector3(a.direction.x, 0.0, a.direction.y) * place
	for joueur in touchables.call():
		var ici := _a_plat(joueur)
		if expose(joueur) and absf(ici.dot(a.direction) - place) <= float(reglage["epaisseur_m"]) / 2.0 \
				and absf(ici.dot(a.direction.orthogonal()) - a.passage) > float(reglage["passage_m"]) / 2.0:
			touche.emit(joueur, "vague")
	if place > rayon_lac:
		_finir(a)


# Sorti de la lave, il monte puis retombe : sa chute fait partir la vague ronde.
func _retomber(a: Attaque, delta: float) -> void:
	a.avance += delta
	var part := minf(a.avance / float(fiche["jaillit"]["retombe_s"]), 1.0)
	a.oiseau.position = Vector3(a.centre.x, 4.0 * float(fiche["jaillit"]["saut_m"]) * part * (1.0 - part), a.centre.y)
	if part < 1.0:
		return
	var vague := Attaque.new()
	vague.sorte = "vague_rase"
	vague.joueur = a.joueur
	vague.centre = a.centre
	_dessiner(vague)
	_partir_en_rond(vague)
	a.oiseau.sous_la_lave = true
	_finir(a)
	en_cours.append(vague)


# Le cercle grandit. Chacun n'est jugé qu'une fois, quand il passe sous ses pieds.
func _courir_en_rond(a: Attaque, delta: float) -> void:
	var reglage: Dictionary = fiche["vague_rase"]
	a.avance += float(reglage["vitesse"]) * delta
	_grandir(a, a.avance)
	var restent := false
	for joueur in touchables.call():
		if joueur in a.passes:
			continue
		var loin := _a_plat(joueur).distance_to(a.centre)
		if loin > a.avance:
			restent = true
		elif loin < a.avance - float(reglage["epaisseur_m"]):
			_sautee(a, joueur)
		else:
			restent = true
			_au_ras_du_sol(a, joueur, float(reglage["hauteur_m"]))
	# Passée sous tout le monde, elle ne menace plus : elle s'efface en s'éloignant.
	if not restent or a.avance > rayon_lac * 2.0:
		_s_eteindre(a)


# Une aile en feu fait le tour, au ras du sol : elle va jusqu'au bord de l'île.
func _faire_le_tour(a: Attaque, delta: float) -> void:
	var reglage: Dictionary = fiche["aile_rase"]
	var avant := a.avance
	a.avance += TAU * delta / float(reglage["tour_s"])
	_tourner_l_aile(a)
	for joueur in touchables.call():
		var ici := _a_plat(joueur) - a.centre
		if joueur in a.passes or ici.length() > float(reglage["longueur_m"]):
			continue
		# Où il est, compté comme elle tourne depuis sa place d'avant.
		var la := fposmod(a.sens * (atan2(ici.x, ici.y) - _repos_de_l_aile(a)) - avant + PI, TAU) - PI
		var demie := float(reglage["epaisseur_m"]) / 2.0 / maxf(ici.length(), 1.0)
		if la > a.avance - avant + demie or la < -demie:
			continue
		if not _au_ras_du_sol(a, joueur, float(reglage["hauteur_m"])) and la < a.avance - avant - demie:
			_sautee(a, joueur)
	if a.avance >= TAU:
		_s_eteindre(a)


func _au_ras_du_sol(a: Attaque, joueur: Node3D, hauteur: float) -> bool:
	if to_local(joueur.global_position).y >= hauteur:
		return false
	a.passes.append(joueur)
	touche.emit(joueur, a.sorte)
	return true


func _sautee(a: Attaque, joueur: Node3D) -> void:
	a.passes.append(joueur)
	evite.emit(joueur, a.sorte)


# L'aile part à l'opposé du joueur visé : il a un demi-tour pour la voir venir.
func _repos_de_l_aile(a: Attaque) -> float:
	return atan2(-a.direction.x, -a.direction.y)


func _tourner_l_aile(a: Attaque) -> void:
	a.visuel.rotation.y = _repos_de_l_aile(a) + a.sens * a.avance


## Secondes avant qu'elle soit sous les pieds de ce joueur s'il ne bouge plus ; INF si
## elle est déjà passée, ou si ce n'est pas une attaque au ras du sol.
func arrive_dans(a: Attaque, joueur: Node3D) -> float:
	if joueur in a.passes:
		return INF
	var ici := _a_plat(joueur) - a.centre
	match a.sorte:
		"vague_rase":
			return maxf(a.restant, 0.0) + maxf(ici.length() - a.avance, 0.0) / float(fiche["vague_rase"]["vitesse"])
		"aile_rase":
			if ici.length() > float(fiche["aile_rase"]["longueur_m"]):
				return INF
			var angle := fposmod(a.sens * (atan2(ici.x, ici.y) - _repos_de_l_aile(a)) - a.avance, TAU)
			return maxf(a.restant, 0.0) + angle / TAU * float(fiche["aile_rase"]["tour_s"])
	return INF


func _voler(oiseau: Node3D, vers: Vector3) -> void:
	oiseau.se_tourner(vers - oiseau.position)
	oiseau.position = vers


func _relever(oiseau: Node3D) -> void:
	oiseau.pose = Phenix.Pose.PLANE


func _finir(a: Attaque) -> void:
	a.visuel.queue_free()
	en_cours.erase(a)


# Elle ne blesse plus, mais ses flammes baissent au lieu de disparaître d'un coup.
func _s_eteindre(a: Attaque) -> void:
	en_cours.erase(a)
	var visuel := a.visuel
	var baisse := visuel.create_tween()
	baisse.tween_method(func(force: float) -> void:
		a.flammes.set_shader_parameter("force", force), 1.0, 0.0, 0.3)
	baisse.tween_callback(visuel.queue_free)


func _grandir(a: Attaque, rayon: float) -> void:
	a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
	a.visuel.scale = Vector3(rayon, 1.0, rayon)


func _dans_les_disques(a: Attaque, ici: Vector2) -> bool:
	if a.sorte == "jaillit":
		return ici.distance_to(a.centre) <= a.rayon
	return _plumes(a).any(func(p: Vector2) -> bool: return ici.distance_to(p) <= a.rayon)


func _plumes(a: Attaque) -> Array:
	var places: Array = []
	var nombre := int(fiche["plumes"]["nombre"])
	for i in nombre:
		places.append(a.centre + Vector2.from_angle(TAU * i / nombre) * float(fiche["plumes"]["cercle_m"]))
	return places


# --- Ce qu'on voit ------------------------------------------------------------

func _dessiner(a: Attaque) -> void:
	a.visuel = Node3D.new()
	add_child(a.visuel)
	a.matiere = StandardMaterial3D.new()
	a.matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	a.matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	a.matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	a.matiere.albedo_color = Color(Color(fiche["couleur_rouge"]), 0.2)
	match a.sorte:
		"aile":
			a.matiere.albedo_color = Color(Color(fiche["couleur_jaune"]), 0.9)
			var tore := TorusMesh.new()
			tore.inner_radius = 0.9
			tore.outer_radius = 1.1
			_maille(a.visuel, tore, a.matiere, Vector3.ZERO)
		"traversee", "faux":
			var bande := BoxMesh.new()
			bande.size = Vector3(float(fiche[a.sorte]["largeur_m"]), 0.05, rayon_lac * 2.6)
			_maille(a.visuel, bande, a.matiere, Vector3.UP * 0.12)
			a.visuel.rotation.y = atan2(a.direction.x, a.direction.y)
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
		"jaillit":
			_disque(a, Vector2.ZERO)
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
		"plumes":
			var plume := PrismMesh.new()
			plume.size = Vector3(0.35, 2.2, 0.08)
			var claire := StandardMaterial3D.new()
			claire.albedo_color = Color(1.0, 0.75, 0.3)
			claire.emission_enabled = true
			claire.emission = Color(1.0, 0.55, 0.1)
			for p: Vector2 in _plumes(a):
				_disque(a, p)
				_maille(a.visuel, plume, claire, Vector3(p.x, 1.0, p.y))
		"vague":
			var moitie := rayon_lac + 4.0
			var trou := float(fiche["vague"]["passage_m"]) / 2.0
			var haut := float(fiche["vague"]["hauteur_m"])
			for bord: Array in [[-moitie, a.passage - trou], [a.passage + trou, moitie]]:
				var mur := BoxMesh.new()
				mur.size = Vector3(float(fiche["vague"]["epaisseur_m"]), haut, bord[1] - bord[0])
				var milieu: Vector2 = a.direction.orthogonal() * (bord[0] + bord[1]) / 2.0
				_maille(a.visuel, mur, a.matiere, Vector3(milieu.x, haut / 2.0, milieu.y),
					atan2(a.direction.orthogonal().x, a.direction.orthogonal().y))
			a.visuel.position = Vector3(a.direction.x, 0.0, a.direction.y) * (-rayon_lac - 2.0)
		"vague_rase":
			# Un cylindre d'un mètre de rayon : _grandir() l'étire, les flammes restent basses.
			var rond := CylinderMesh.new()
			rond.top_radius = 1.0
			rond.bottom_radius = 1.0
			rond.height = float(fiche["vague_rase"]["hauteur_m"])
			rond.radial_segments = 64
			rond.cap_top = false
			rond.cap_bottom = false
			a.flammes = flammes(Color(fiche["couleur_rase"]), 120.0, 0.5)
			_maille(a.visuel, rond, a.flammes, Vector3.UP * rond.height / 2.0)
			_grandir(a, 3.2)
		"aile_rase":
			a.flammes = flammes(Color(fiche["couleur_rase"]), 30.0)
			dresser(a.visuel, a.flammes, 0.0, float(fiche["aile_rase"]["longueur_m"]),
				float(fiche["aile_rase"]["hauteur_m"]), float(fiche["aile_rase"]["epaisseur_m"]))
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
			_tourner_l_aile(a)
	a.visuel.reset_physics_interpolation()


## Des flammes de cette couleur. [param pied] : 0.5 pour un cylindre, 1 pour un panneau.
static func flammes(couleur: Color, langues: float, pied := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = FLAMMES
	m.set_shader_parameter("couleur", couleur)
	m.set_shader_parameter("langues", langues)
	m.set_shader_parameter("pied", pied)
	return m


## Une ligne de flammes le long de +Z, de [param de] à [param a] mètres : trois panneaux
## côte à côte lui donnent son épaisseur.
static func dresser(parent: Node3D, matiere: Material, de: float, a: float, hauteur: float, epaisseur: float) -> void:
	for n in 3:
		var panneau := QuadMesh.new()
		panneau.size = Vector2(a - de, hauteur)
		_maille(parent, panneau, matiere,
			Vector3((n - 1) * epaisseur / 2.0, hauteur / 2.0, (de + a) / 2.0), PI / 2.0)


func _disque(a: Attaque, p: Vector2) -> void:
	var rond := CylinderMesh.new()
	rond.top_radius = a.rayon
	rond.bottom_radius = a.rayon
	rond.height = 0.05
	_maille(a.visuel, rond, a.matiere, Vector3(p.x, 0.12, p.y))


static func _maille(parent: Node3D, forme: Mesh, matiere: Material, place: Vector3, tour := 0.0) -> void:
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.material_override = matiere
	visuel.position = place
	visuel.rotation.y = tour
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visuel)


# Une colonne de lave qui monte et s'efface.
func _eclater(a: Attaque) -> void:
	var places: Array = [a.centre] if a.sorte == "jaillit" else _plumes(a)
	for p: Vector2 in places:
		var colonne := CylinderMesh.new()
		colonne.top_radius = a.rayon * 0.35
		colonne.bottom_radius = a.rayon * 0.8
		colonne.height = 9.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.5, 0.1, 0.85)
		var visuel := MeshInstance3D.new()
		visuel.mesh = colonne
		visuel.material_override = m
		visuel.position = Vector3(p.x, 4.5, p.y)
		add_child(visuel)
		var monte := visuel.create_tween()
		monte.tween_property(m, "albedo_color:a", 0.0, 0.5)
		monte.tween_callback(visuel.queue_free)


func _bruler(de: Vector2, vers: Vector2) -> void:
	var mur := Mur.new()
	mur.a = de
	mur.b = vers
	mur.reste = mur_s
	mur.visuel = Node3D.new()
	add_child(mur.visuel)
	var flammes := BoxMesh.new()
	flammes.size = Vector3(float(fiche["mur"]["epaisseur_m"]), float(fiche["mur"]["hauteur_m"]),
		de.distance_to(vers))
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
varying vec3 ici;
void vertex() { ici = VERTEX; }
void fragment() {
	float haut = clamp(ici.y / 2.5 + 0.5, 0.0, 1.0);
	float langue = 0.55 + 0.45 * sin(ici.z * 2.3 + TIME * 6.0) * sin(ici.z * 0.9 - TIME * 4.0);
	ALBEDO = mix(vec3(1.0, 0.75, 0.2), vec3(1.0, 0.15, 0.0), haut);
	ALPHA = smoothstep(langue, langue - 0.4, haut) * 0.8;
}"
	var milieu := (de + vers) / 2.0
	_maille(mur.visuel, flammes, m, Vector3(milieu.x, float(fiche["mur"]["hauteur_m"]) / 2.0, milieu.y),
		atan2(vers.x - de.x, vers.y - de.y))
	murs.append(mur)
