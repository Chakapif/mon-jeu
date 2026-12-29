extends Node3D
## =============================================================================
## coups.gd — Les coups du Kraken, donnés par ses propres tentacules
## =============================================================================
## L'annonce, c'est le geste : la tentacule se lève, on voit d'où vient le coup, et elle
## s'allume par en dessous. L'eau se creuse et bouillonne à l'endroit exact.
## BALAYAGE (rouge) : elle traverse la route du joueur, là où il sera dans 2,5 s s'il ne
## change rien. Changer de courant, ou dasher à travers.
## ÉTREINTE (jaune) : elle s'enroule autour du joueur et se resserre. Lever le bouclier
## au moment où elle se ferme.
## CRISPATION (rouge) : pendant les silences, une tentacule molle s'abat là où se tient
## le joueur. Un pas de côté suffit.
## BASCULE : deux tentacules frappent les deux carrefours ; l'eau y change de route.
## Aucune tentacule libre à portée : pas de coup. Ce script dit qui est touché ;
## plateforme_eau.gd décide du prix.

# L'eau se creuse et bouillonne là où elle va frapper. Un mince liseré dit quoi faire :
# braise, l'eau se hérisse, on dashe ; vieil or, elle se referme en boule lisse, on pare.
const REMOUS := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;
uniform vec4 couleur : source_color = vec4(1.0);
uniform float part = 0.0;    // 0 au début de l'annonce, 1 au moment du coup
uniform float agite = 1.0;   // 1 : elle bout ; 0 : elle tourne, lisse
varying vec3 ici;
void vertex() {
	ici = VERTEX;
	vec3 v = VERTEX * 6.0;
	VERTEX += NORMAL * agite * (0.06 + 0.2 * part)
		* sin(v.x + TIME * 7.0) * sin(v.y - TIME * 8.0) * sin(v.z + TIME * 6.0);
}
void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float lisere = smoothstep(0.2, 0.07, face);
	float filet = smoothstep(0.6, 1.0, sin(atan(ici.z, ici.x) * 3.0 + ici.y * 7.0 - TIME * 7.0));
	float ecume = filet * (0.2 + 0.5 * part);
	ALBEDO = mix(mix(vec3(0.0, 0.02, 0.05), vec3(0.75, 0.95, 1.0), ecume), couleur.rgb, lisere);
	ALPHA = max(max(0.45 * part, ecume), lisere * (0.55 + 0.45 * part));
	// De tout près, elle s'efface : traversée au dash, elle ne remplit pas l'écran.
	ALPHA *= mix(1.0, smoothstep(5.0, 16.0, length(VERTEX)), agite);
}"

## Le nom de ses attaques au journal de combat. Une bascule n'en est pas une.
const NOMS := {"balayage": "air/tentacule", "crispation": "air/tentacule", "etreinte": "air/etreinte"}

signal touche(joueur: Node3D, coup: String)
signal pare(joueur: Node3D)
## Les deux tentacules viennent de frapper les carrefours.
signal bascule


class Coup:
	var sorte: String      # "balayage", "etreinte", "crispation" ou "bascule"
	var conduite: Node3D
	var restant := 0.0
	var duree := 1.0
	var rayon := 1.0
	var visuel: Node3D
	var bras: Node3D       # la tentacule qui frappe (ossature/tentacule.gd)
	var touches: Array = []


var fiche: Dictionary
var kraken: Node3D
var en_cours: Array[Coup] = []

var _depuis_jaune := INF
static var _dessin: Shader  # le même pour tous les remous


func preparer(valeurs: Dictionary, le_kraken: Node3D) -> void:
	fiche = valeurs
	kraken = le_kraken


## Vrai si un coup jaune est permis : jamais deux à moins de 5 s l'un de l'autre.
func jaune_permis() -> bool:
	return _depuis_jaune >= float(fiche["entre_deux_jaunes_s"])


## Les coups renvoient faux si aucune tentacule n'atteint ce point.
func balayer(conduite: Node3D) -> bool:
	var annonce := float(fiche["annonce_s"])
	var ici: Array = _devant(conduite, annonce)
	var reseau: Node3D = conduite.reseau
	return _lancer("balayage", conduite, float(fiche["rayon_rouge_m"]), reseau.to_global(ici[2]), "balayer",
		{"vers": reseau.global_basis * reseau.tangente(ici[0], ici[1]) if ici[0] >= 0 else Vector3.UP,
		"largeur_m": float(fiche["rayon_rouge_m"])})


func crisper(conduite: Node3D, rayon: float) -> bool:
	return _lancer("crispation", conduite, rayon, _centre(conduite), "ecraser", {})


## À n'appeler que si jaune_permis().
func etreindre(conduite: Node3D) -> bool:
	if not _lancer("etreinte", conduite, 4.0, _centre.bind(conduite), "enlacer",
			{"rayon_m": float(fiche["enlace_m"][0]), "serre_m": float(fiche["enlace_m"][1])}):
		return false
	_depuis_jaune = 0.0
	return true


## Deux tentacules, un même instant : [param points] dans le monde.
func basculer(points: Array) -> bool:
	if not points.all(func(p: Vector3) -> bool: return kraken.tentacule_pour(p) != null):
		return false
	for point: Vector3 in points:
		_lancer("bascule", null, float(fiche["rayon_bascule_m"]), point, "ecraser", {})
	return true


## Vrai si deux tentacules sont levées au-dessus des carrefours.
func bascule_en_cours() -> bool:
	return en_cours.any(func(coup: Coup) -> bool: return coup.sorte == "bascule")


func _centre(conduite: Node3D) -> Vector3:
	return conduite.joueur.global_position + Vector3.UP * 0.9


## Là où sera ce joueur dans [param secondes] s'il ne touche à rien (repère du
## réseau).
static func point_devant(conduite: Node3D, secondes: float) -> Vector3:
	return _devant(conduite, secondes)[2]


# [courant, mètres, point] ; courant -1 hors du circuit. Aux carrefours, le plus fort ;
# mais pas celui de la gueule : il sait bien qu'on n'ira pas.
static func _devant(conduite: Node3D, secondes: float) -> Array:
	var reseau: Node3D = conduite.reseau
	if conduite.branche < 0:
		return [-1, 0.0, reseau.to_local(conduite.joueur.global_position + Vector3.UP * 0.9)]
	var branche: int = conduite.branche
	var loin: float = conduite.distance
	var reste := secondes
	while true:
		var allure: float = float(conduite.reglages["vitesse_courant"]) * reseau.facteur(branche)
		var fin: float = (reseau.longueur(branche) - loin) / allure
		var suite: Array = reseau.suivantes(branche).filter(func(i: int) -> bool: return not reseau.au_fond(i))
		if reste <= fin or suite.is_empty():
			loin = minf(loin + reste * allure, reseau.longueur(branche))
			break
		reste -= fin
		loin = 0.0
		branche = suite.reduce(func(a: int, b: int) -> int:
			return b if reseau.branches[b].force > reseau.branches[a].force else a)
	return [branche, loin, reseau.point(branche, loin)]


func tout_effacer() -> void:
	for coup in en_cours:
		coup.visuel.queue_free()
		coup.bras.renoncer()
	en_cours.clear()


func avancer(delta: float) -> void:
	_depuis_jaune += delta
	for coup in en_cours.duplicate():
		if coup.sorte != "bascule" and (not is_instance_valid(coup.conduite)
				or not is_instance_valid(coup.conduite.joueur)):
			_finir(coup)
			coup.bras.renoncer()
			continue
		if coup.restant > 0.1 and coup.bras.restant() <= 0.0:
			_finir(coup)  # sa tentacule a lâché : le joueur est parti trop loin
			continue
		coup.restant -= delta
		_montrer(coup)
		# Le balayage blesse tant que la tentacule fend l'eau, et là où elle passe.
		if coup.sorte == "balayage":
			if coup.bras.fend():
				_balayer(coup)
			elif coup.restant < 0.0:
				_finir(coup)
		elif coup.restant <= 0.0:
			_frapper(coup)
			_finir(coup)


func _finir(coup: Coup) -> void:
	en_cours.erase(coup)
	coup.visuel.queue_free()


# [param point] : un Vector3 du monde, ou un Callable qui suit sa cible.
func _lancer(sorte: String, conduite: Node3D, rayon: float, point: Variant, forme: String,
		options: Dictionary) -> bool:
	var teinte := {"balayage": "couleur_rouge", "crispation": "couleur_rouge", "etreinte": "couleur_jaune"}
	if teinte.has(sorte):
		options["couleur"] = fiche[teinte[sorte]]
	var bras: Node3D = kraken.attaquer(point, float(fiche["annonce_s"]), forme, options)
	if bras == null:
		return false
	var coup := Coup.new()
	coup.sorte = sorte
	coup.conduite = conduite
	coup.duree = float(fiche["annonce_s"])
	coup.restant = coup.duree
	coup.rayon = rayon
	coup.bras = bras
	coup.visuel = _dessiner(coup)
	add_child(coup.visuel)
	coup.visuel.global_position = point.call() if point is Callable else point
	coup.visuel.reset_physics_interpolation()
	en_cours.append(coup)
	if NOMS.has(sorte):  # au journal, sous le nom que lui donnera la punition
		get_node("/root/Debug").noter_attaque(kraken, NOMS[sorte], coup.duree + 0.5)
	return true


func _frapper(coup: Coup) -> void:
	match coup.sorte:
		"bascule":
			if not en_cours.any(func(autre: Coup) -> bool: return autre != coup and autre.sorte == "bascule"):
				bascule.emit()  # la seconde des deux
		"etreinte":
			var joueur: Node3D = coup.conduite.joueur
			if joueur.get_node("CombatJoueur").bloque_le_coup():
				pare.emit(joueur)
			elif coup.bras.atteint(_centre(coup.conduite)):  # trop loin, elle n'a rien serré
				touche.emit(joueur, coup.sorte)
		"crispation":
			for autre in _conduites(coup):
				if _centre(autre).distance_to(coup.visuel.global_position) <= coup.rayon:
					touche.emit(autre.joueur, coup.sorte)


# Un coup rouge prend tous ceux qu'il touche, pas seulement celui qu'il vise ; une fois
# chacun.
func _balayer(coup: Coup) -> void:
	for autre in _conduites(coup):
		if autre in coup.touches or coup.bras.distance(_centre(autre)) > float(fiche["corps_m"]):
			continue
		coup.touches.append(autre)
		if not autre.fonce():
			touche.emit(autre.joueur, coup.sorte)


func _conduites(coup: Coup) -> Array:
	return coup.conduite.get_parent().get_children().filter(func(c: Node) -> bool:
		return c.has_method("fonce") and is_instance_valid(c.joueur))


# --- Ce qu'on voit ------------------------------------------------------------

func _dessiner(coup: Coup) -> Node3D:
	var racine := Node3D.new()
	var pare_la := coup.sorte == "etreinte"
	if _dessin == null:
		_dessin = Shader.new()
		_dessin.code = REMOUS
	var matiere := ShaderMaterial.new()
	matiere.shader = _dessin
	matiere.set_shader_parameter("agite", 0.0 if pare_la else 1.0)
	# Un carrefour qui bascule : rien à esquiver, le liseré reste couleur d'eau.
	matiere.set_shader_parameter("couleur", Color(fiche["couleur_jaune"] if pare_la
		else fiche["couleur_bascule"] if coup.sorte == "bascule" else fiche["couleur_rouge"]))
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = 40
	boule.rings = 20
	boule.material = matiere
	var remous := MeshInstance3D.new()
	remous.name = "Remous"
	remous.mesh = boule
	remous.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(remous)
	racine.add_child(_bulles(coup.rayon, pare_la))
	return racine


# Les bulles : elles jaillissent de l'eau qui bout, ou tournent autour du joueur.
func _bulles(rayon: float, tournent: bool) -> CPUParticles3D:
	var ronde := SphereMesh.new()
	ronde.radius = 0.2
	ronde.height = 0.4
	ronde.radial_segments = 6
	ronde.rings = 3
	var blanc := StandardMaterial3D.new()
	blanc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blanc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blanc.albedo_color = Color(0.85, 1.0, 1.0, 0.7)
	blanc.disable_fog = true
	ronde.material = blanc
	var bulles := CPUParticles3D.new()
	bulles.name = "Bulles"
	bulles.mesh = ronde
	bulles.amount = 70
	bulles.lifetime = 0.8
	bulles.local_coords = tournent
	bulles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE if tournent else CPUParticles3D.EMISSION_SHAPE_SPHERE
	bulles.emission_sphere_radius = rayon * (1.0 if tournent else 0.7)
	bulles.spread = 180.0
	bulles.initial_velocity_max = 0.0 if tournent else 7.0
	bulles.gravity = Vector3.ZERO if tournent else Vector3.UP * 14.0
	bulles.radial_accel_min = -8.0 if tournent else 0.0
	bulles.radial_accel_max = bulles.radial_accel_min
	bulles.tangential_accel_min = 14.0 if tournent else 0.0
	bulles.tangential_accel_max = bulles.tangential_accel_min
	bulles.scale_amount_min = 0.5
	bulles.scale_amount_max = 1.8
	bulles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bulles


func _montrer(coup: Coup) -> void:
	var part := clampf(1.0 - coup.restant / coup.duree, 0.0, 1.0)
	var remous: MeshInstance3D = coup.visuel.get_node("Remous")
	((remous.mesh as SphereMesh).material as ShaderMaterial).set_shader_parameter("part", part)
	if coup.sorte == "etreinte":
		coup.visuel.global_position = coup.conduite.joueur.global_position + Vector3.UP * 0.9
		remous.scale = Vector3.ONE * lerpf(coup.rayon * 1.6, 1.8, part)
	else:
		remous.scale = Vector3.ONE * coup.rayon * lerpf(0.5, 1.0, part)
	coup.visuel.get_node("Bulles").speed_scale = lerpf(0.6, 2.0, part)
