extends RefCounted
## =============================================================================
## apparition_gardien.gd — Où s'ouvre le portail d'un gardien des îles
## =============================================================================
## Carte d'essai (« apparition » de gardiens_realistes.json). Loin de l'arrivée des
## ponts et de l'escalier, sans arbre ni rocher autour du portail, ni entre lui et le
## milieu de l'île : le gardien ne barre pas le passage et ne sort pas dans un tronc.

const Realistes := preload("res://scripts/gardiens_realistes.gd")
const Calques := preload("res://scripts/calques.gd")
const ANGLES := 24
const PARTS := [0.8, 0.65, 0.5]  # du rayon de l'île
const DROIT_AU_JOUEUR := 2.0  # ce que vaut un chemin libre jusqu'au joueur, en mètres
const EPAULES := 1.0  # demi-largeur à laisser au gardien qui sort (m)


## La place du portail sur l'île [param i], au niveau du sol. Vector3.INF : aucune,
## ou une carte qui garde l'ancienne règle (à l'opposé du joueur).
static func chercher(iles: Node3D, i: int, joueur: Vector3) -> Vector3:
	var reglages := Realistes.apparition()
	if reglages.is_empty():
		return Vector3.INF
	var centre: Vector3 = iles.to_global(iles.centre(i))
	var rayon: float = iles.positions[i].w
	var bouts := passages(iles, i)
	var mieux := Vector3.INF
	var note := -INF
	for part: float in PARTS:
		for a in ANGLES:
			var loin := Vector3.BACK.rotated(Vector3.UP, a * TAU / ANGLES)
			var place := centre + loin * minf(rayon * part, rayon - 2.0)
			var au_pont := INF
			for bout: Vector3 in bouts:
				au_pont = minf(au_pont, a_plat(place, bout))
			var au_joueur := a_plat(place, joueur)
			if au_joueur < float(reglages["du_joueur_m"]):
				continue
			var ici := minf(au_pont, float(reglages["du_pont_m"])) + 0.2 * minf(au_joueur, 10.0) + part
			if ici + DROIT_AU_JOUEUR <= note or not degage(iles, centre, place, float(reglages["largeur_m"])):
				continue
			if degage(iles, Vector3(joueur.x, centre.y, joueur.z), place, 0.0):
				ici += DROIT_AU_JOUEUR
			if ici > note:
				note = ici
				mieux = place
	return mieux


## Où les ponts et l'escalier touchent cette île.
static func passages(iles: Node3D, i: int) -> Array[Vector3]:
	var bouts: Array[Vector3] = []
	var centre: Vector3 = iles.centre(i)
	for trajet: Array in iles.trajets:
		for bout: Vector3 in [trajet[1], trajet[2]]:
			if absf(bout.y - centre.y) < 1.0 and a_plat(bout, centre) < float(iles.positions[i].w) + 0.5:
				bouts.append(iles.to_global(bout))
	return bouts


## Vrai si rien ne touche le portail, large de [param largeur], ni le chemin du
## gardien tout droit jusqu'à [param but].
static func degage(iles: Node3D, but: Vector3, place: Vector3, largeur: float) -> bool:
	var vers := but - place
	var cote := vers.normalized().cross(Vector3.UP)
	var points: Array[Vector3] = []
	for k in int(vers.length()) + 1:
		points.append(place + vers.normalized() * k)
	for part: float in [-0.5, -0.25, 0.25, 0.5]:
		points.append(place + cote * largeur * part)
	var boule := SphereShape3D.new()
	boule.radius = EPAULES
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boule
	demande.collision_mask = Calques.OBSTACLES
	for point in points:
		demande.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * (EPAULES + 0.2))
		for touche in iles.get_world_3d().direct_space_state.intersect_shape(demande, 8):
			if not touche["collider"] is CharacterBody3D:
				return false
	return true


static func a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
