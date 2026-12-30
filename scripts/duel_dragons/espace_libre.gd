extends RefCounted
## =============================================================================
## espace_libre.gd — Le terrain libre autour du joueur, direction par direction
## =============================================================================
## Combien de mètres on peut courir tout droit avant un feu, l'eau, un mur, un
## arbre ou une pente trop raide. Les deux dragons lisent la même mesure : Vorndrak
## pour fermer, Cethiel pour choisir son attaque.
##
##   var espace := Espace.new(reglages)                    # « espace » de duel_dragons.json
##   espace.suivre(joueur, feux, heure)                    # à chaque image : peu cher,
##                                                         # « par_image » directions à la fois
##   espace.part()                    0 : plus de place, 1 : tout est libre
##   espace.longueur_vers(direction)  mètres libres de ce côté
##
## Des rayons du moteur physique de Godot, comme le reste du jeu : la carte des
## chemins ne connaît pas les feux et répond moins vite.

const Calques := preload("res://scripts/calques.gd")
const CHEMIN := "res://scripts/bdd/data/duel_dragons.json"
const HAUTEUR_CORPS := 1.0   # m : à cette hauteur, un obstacle arrête le joueur
const MARCHABLE := 0.7       # composante verticale : au-dessus, c'est du sol
const DEPASSE := 3.0         # m au-dessus du sol d'où l'on cherche le sol suivant

## Mètres libres sans compter le feu, puis en le comptant.
var decor := PackedFloat32Array()
var libre := PackedFloat32Array()
var portee: float
var directions: int
## Vrai quand toutes les directions ont été mesurées au moins une fois.
var pret := false

var _pas: float
var _par_image: int
var _niveau_eau: float
var _pente: float
var _prochaine := 0


func _init(reglages: Dictionary, niveau_eau: float) -> void:
	directions = int(reglages["directions"])
	portee = reglages["portee_m"]
	_pas = reglages["pas_m"]
	_par_image = int(reglages["par_image"])
	_pente = tan(deg_to_rad(float(reglages["pente_max_deg"])))
	_niveau_eau = niveau_eau
	decor.resize(directions)
	libre.resize(directions)
	decor.fill(portee)
	libre.fill(portee)


## Jusqu'où Cethiel descend dans l'eau : [param niveau_eau] partout, un peu plus bas là
## où les deux dragons se battent ensemble, pour passer les gués (« gue »).
static func fond_praticable(niveau_eau: float) -> float:
	if not Catalogue.systeme_actif("duel_dragons"):
		return niveau_eau
	return niveau_eau - float(JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["gue"]["profondeur_m"])


func suivre(joueur: CollisionObject3D, feux: Array, heure: float) -> void:
	for i in _par_image:
		_mesurer(_prochaine, joueur, feux, heure)
		_prochaine = (_prochaine + 1) % directions
		if _prochaine == 0:
			pret = true


## Toutes les directions d'un coup (au début du combat, dans les tests).
func mesurer_tout(joueur: CollisionObject3D, feux: Array, heure: float) -> void:
	for i in directions:
		_mesurer(i, joueur, feux, heure)
	pret = true


## Le décor et les feux vus d'un autre endroit : [param ou] le joueur sera bientôt.
func mesurer_en(ou: Vector3, joueur: CollisionObject3D, feux: Array, heure: float) -> void:
	for i in directions:
		decor[i] = _jusqu_au_decor(joueur, sens(i), ou)
	relire_les_feux(ou, feux, heure)
	pret = true


## Les feux seulement, sans mesurer de nouveau le décor : pour juger avant de fermer.
func relire_les_feux(ou: Vector3, feux: Array, heure: float) -> void:
	for i in directions:
		libre[i] = minf(decor[i], jusqu_au_feu(ou, sens(i), feux, heure))


func sens(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, i * TAU / directions)


func indice(direction: Vector3) -> int:
	return posmod(roundi(Vector3.FORWARD.signed_angle_to(_a_plat(direction), Vector3.UP) / TAU * directions), directions)


func longueur_vers(direction: Vector3) -> float:
	return libre[indice(direction)]


## Surface libre, en part de ce qu'on aurait en terrain nu.
func part() -> float:
	return _surface(libre) / (portee * portee * directions)


## Ce que le feu a pris du terrain praticable (0 à 1). Avec [param ferme] : ce qu'il en
## prendrait avec un mur de plus de ce côté, à [param rayon] mètres.
func part_brulee(ferme := Vector3.ZERO, demi_angle := 0.0, rayon := 0.0) -> float:
	var apres := libre.duplicate()
	if ferme != Vector3.ZERO:
		for i in directions:
			if rad_to_deg(sens(i).angle_to(_a_plat(ferme))) <= demi_angle:
				apres[i] = minf(apres[i], rayon)
	return 1.0 - _surface(apres) / maxf(_surface(decor), 0.001)


## Les côtés ouverts, du plus grand au plus petit, sur [param demi_angle] degrés de part
## et d'autre. Rien à moins de [param garde_deg] degrés de [param garde] : ce côté-là
## reste ouvert. Vide si tout est déjà fermé.
func ouvertures(demi_angle: float, garde: Vector3, garde_deg: float, minimum: float) -> Array[Vector3]:
	var voisins := int(demi_angle / (360.0 / directions))
	var totaux := {}
	for i in directions:
		if libre[i] < minimum or rad_to_deg(sens(i).angle_to(_a_plat(garde))) < garde_deg:
			continue
		var total := 0.0
		for k in range(-voisins, voisins + 1):
			total += libre[posmod(i + k, directions)]
		totaux[sens(i)] = total
	var cotes: Array[Vector3] = []
	cotes.assign(totaux.keys())
	cotes.sort_custom(func(a: Vector3, b: Vector3) -> bool: return totaux[a] > totaux[b])
	return cotes


## Combien de directions mènent à plus de [param longueur] mètres, hors du secteur
## de [param demi_angle] degrés autour de [param ferme] (Vector3.ZERO : aucun).
func sorties(longueur: float, ferme := Vector3.ZERO, demi_angle := 0.0) -> int:
	var nombre := 0
	for i in directions:
		if libre[i] >= longueur \
				and (ferme == Vector3.ZERO or rad_to_deg(sens(i).angle_to(_a_plat(ferme))) > demi_angle):
			nombre += 1
	return nombre


func _surface(longueurs: PackedFloat32Array) -> float:
	var total := 0.0
	for longueur in longueurs:
		total += longueur * longueur
	return total


func _mesurer(i: int, joueur: CollisionObject3D, feux: Array, heure: float) -> void:
	decor[i] = _jusqu_au_decor(joueur, sens(i))
	libre[i] = minf(decor[i], jusqu_au_feu(joueur.global_position, sens(i), feux, heure))


func _jusqu_au_decor(joueur: CollisionObject3D, vers: Vector3, depuis := Vector3.INF) -> float:
	var espace := joueur.get_world_3d().direct_space_state
	var exclus: Array[RID] = [joueur.get_rid()]
	var sol := depuis if depuis.is_finite() else joueur.global_position
	# D'où il est vraiment : en plein saut, le sol sous lui.
	var sous_lui := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			sol + Vector3.UP * 0.5, sol + Vector3.DOWN * 12.0, Calques.DECOR, exclus))
	if not sous_lui.is_empty():
		sol = sous_lui["position"]
	# Tombé dans l'eau profonde, il y marche : elle ne l'arrête qu'une fois qu'il en est sorti.
	var dans_l_eau := sol.y < _niveau_eau
	var loin := 0.0
	while loin < portee - 0.01:
		var pas := minf(_pas, portee - loin)
		var haut := sol + Vector3.UP * HAUTEUR_CORPS
		var choc := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				haut, haut + vers * pas, Calques.OBSTACLES, exclus))
		# Une côte qu'on peut gravir n'est pas un mur.
		if not choc.is_empty() and choc["normal"].y < MARCHABLE:
			return loin + haut.distance_to(choc["position"])
		var devant := sol + vers * pas
		var dessous := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				devant + Vector3.UP * DEPASSE, devant + Vector3.DOWN * DEPASSE * 2.0, Calques.DECOR, exclus))
		if dessous.is_empty() or absf(dessous["position"].y - sol.y) > pas * _pente:
			return loin
		if dessous["position"].y >= _niveau_eau:
			dans_l_eau = false
		elif not dans_l_eau:
			return loin
		sol = dessous["position"]
		loin += pas
	return portee


## Mètres avant la bande de feu la plus proche, allumée ou annoncée au sol.
func jusqu_au_feu(depart: Vector3, vers: Vector3, feux: Array, heure: float) -> float:
	var a := Vector2(depart.x, depart.z)
	var b := a + Vector2(vers.x, vers.z).normalized() * portee
	var plus_pres := portee
	for feu in feux:
		if feu.libre() or heure >= feu.fin:
			continue
		var points: PackedVector3Array = feu.points
		for k in range(1, points.size()):
			if feu._coupures.has(k):
				continue
			var croise = Geometry2D.segment_intersects_segment(a, b,
					Vector2(points[k - 1].x, points[k - 1].z), Vector2(points[k].x, points[k].z))
			if croise != null:
				plus_pres = minf(plus_pres, maxf(a.distance_to(croise) - feu.demis[k], 0.0))
	return plus_pres


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
