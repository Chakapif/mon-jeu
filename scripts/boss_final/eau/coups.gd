extends Node3D
## =============================================================================
## coups.gd — Les coups du Kraken, donnés par ses propres tentacules
## =============================================================================
## L'annonce, c'est le geste : la tentacule se lève, on voit d'où vient le coup. La zone
## qui l'accompagne montre l'endroit exact.
## BALAYAGE (rouge) : elle traverse la route du joueur, là où il sera dans 2,5 s s'il ne
## change rien. Changer de courant, ou dasher à travers.
## ÉTREINTE (jaune) : elle s'enroule autour du joueur et se resserre. Lever le bouclier
## au moment où elle se ferme.
## CRISPATION (rouge) : pendant les silences, une tentacule molle s'abat là où se tient
## le joueur. Un pas de côté suffit.
## BASCULE : deux tentacules frappent les deux carrefours ; l'eau y change de route.
## Aucune tentacule libre à portée : pas de coup. Ce script dit qui est touché ;
## plateforme_eau.gd décide du prix.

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
	if coup.sorte == "bascule":
		return racine  # rien à esquiver : le geste suffit
	var jaune := coup.sorte == "etreinte"
	var teinte := Color(fiche["couleur_jaune"] if jaune else fiche["couleur_rouge"])
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = Color(teinte, 0.85 if jaune else 0.22)
	matiere.disable_fog = true
	if not jaune:  # de tout près, le rouge s'efface : traversé au dash, il ne remplit pas l'écran
		matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		matiere.distance_fade_min_distance = 5.0
		matiere.distance_fade_max_distance = 16.0
	var forme: PrimitiveMesh
	if jaune:
		var tore := TorusMesh.new()
		tore.inner_radius = 0.92
		tore.outer_radius = 1.08
		forme = tore
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 24
		sphere.rings = 12
		forme = sphere
	forme.material = matiere
	var zone := MeshInstance3D.new()
	zone.name = "Zone"
	zone.mesh = forme
	zone.scale = Vector3.ONE * coup.rayon
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(zone)
	return racine


func _montrer(coup: Coup) -> void:
	if coup.sorte == "bascule":
		return
	var part := clampf(1.0 - coup.restant / coup.duree, 0.0, 1.0)
	var zone: MeshInstance3D = coup.visuel.get_node("Zone")
	if coup.sorte == "etreinte":
		coup.visuel.global_position = coup.conduite.joueur.global_position + Vector3.UP * 0.9
		zone.scale = Vector3.ONE * lerpf(coup.rayon * 1.6, 1.8, part)
		zone.rotation = Vector3(part * 3.0, part * 5.0, 0.0)
		return
	# Le rouge se remplit jusqu'au coup.
	((zone.mesh as PrimitiveMesh).material as StandardMaterial3D).albedo_color.a = lerpf(0.1, 0.55, part)
