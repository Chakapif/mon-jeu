extends Node3D
## =============================================================================
## oursins.gd — Les oursins qui roulent dans les courants
## =============================================================================
## Ils suivent les branches du réseau, moins vite que le joueur : on les rattrape.
## Leur rentrer dedans au dash les envoie loin devant, comme une auto-tamponneuse.
## Au carrefour, un oursin poussé prend la branche la plus droite devant lui :
## heurté par la droite, il part donc à gauche. Une branche « but » ne se prend
## que poussé.
##
## Un oursin sorti de la boule, ou retiré, peut revenir : faire_revenir().

## Un oursin vient d'arriver au bout d'une branche « but ».
signal au_but(oursin: int)
signal pousse(oursin: int)


class Oursin:
	var branche := -1        # -1 : absent
	var distance := 0.0
	var vitesse := 0.0
	var elan_restant := 0.0  # secondes pendant lesquelles il est poussé
	var ecart := 0.0         # angle du coup par rapport au courant
	var retour := -1.0       # secondes avant de revenir (-1 : ne revient pas)
	var heurt := 0.0
	var vol := 0.0           # secondes de vol restantes, hors des courants
	var vol_s := 1.0
	var de := Vector3.ZERO
	var vers := Vector3.ZERO
	var noeud: Node3D


var reseau: Node3D
var reglages: Dictionary
var liste: Array[Oursin] = []
var hasard := RandomNumberGenerator.new()
## Les branches où ils reviennent ; vide : n'importe laquelle.
var retours: Array = []


func preparer(courants: Node3D, valeurs: Dictionary) -> void:
	reseau = courants
	reglages = valeurs
	hasard.randomize()


func ajouter(branche: int, distance: float) -> int:
	var o := Oursin.new()
	o.noeud = _modele()
	add_child(o.noeud)
	liste.append(o)
	poser(liste.size() - 1, branche, distance)
	return liste.size() - 1


func poser(rang: int, branche: int, distance: float) -> void:
	var o := liste[rang]
	o.branche = branche
	o.distance = distance
	o.vitesse = float(reglages["vitesse"])
	o.elan_restant = 0.0
	o.retour = -1.0
	o.vol = 0.0
	o.noeud.visible = true
	o.noeud.position = reseau.point(branche, distance)
	o.noeud.reset_physics_interpolation()


func retirer(rang: int) -> void:
	liste[rang].vol = 0.0
	liste[rang].branche = -1
	liste[rang].noeud.visible = false


## L'oursin revient après [param delai] secondes, au début d'une branche libre.
func faire_revenir(rang: int, delai: float) -> void:
	retirer(rang)
	liste[rang].retour = delai


## Il quitte les courants et file droit vers [param point], où il arrive.
func lancer_vers(rang: int, point: Vector3, duree: float) -> void:
	var o := liste[rang]
	o.branche = -1
	o.retour = -1.0
	o.vol = duree
	o.vol_s = duree
	o.de = o.noeud.position
	o.vers = point


## Ne montre que ceux à moins de [param distance] mètres d'un de ces points.
func montrer_pres_de(points: Array, distance: float) -> void:
	for o in liste:
		o.noeud.visible = (o.branche >= 0 or o.vol > 0.0) and points.any(
			func(p: Vector3) -> bool: return p.distance_to(o.noeud.position) <= distance)


func presents() -> int:
	return liste.filter(func(o: Oursin) -> bool: return o.branche >= 0).size()


## Le joueur conduit par [param conduite] touche-t-il un oursin ? Au dash, il
## l'envoie ; sinon ils se cognent et le joueur perd de la vitesse.
func heurter(conduite: Node3D) -> void:
	var centre: Vector3 = reseau.to_local(conduite.joueur.global_position + Vector3.UP * 0.9)
	for rang in liste.size():
		var o := liste[rang]
		if o.branche < 0 or o.heurt > 0.0 \
				or centre.distance_to(o.noeud.position) > float(reglages["contact_m"]):
			continue
		if conduite.fonce():
			pousser(rang, conduite.coup())
		else:
			o.heurt = 0.5
			o.vitesse = maxf(o.vitesse, conduite.elan.length() * 0.9)
			conduite.elan *= 0.45


func pousser(rang: int, direction: Vector3) -> void:
	var o := liste[rang]
	var t: Vector3 = reseau.tangente(o.branche, o.distance)
	o.ecart = angle_difference(atan2(t.x, t.z), atan2(direction.x, direction.z))
	o.vitesse = float(reglages["vitesse_pousse"])
	o.elan_restant = float(reglages["duree_pousse_s"])
	o.heurt = 0.5
	pousse.emit(rang)


func avancer(delta: float) -> void:
	for rang in liste.size():
		var o := liste[rang]
		if o.vol > 0.0:
			o.vol -= delta
			o.noeud.position = o.de.lerp(o.vers, 1.0 - maxf(o.vol, 0.0) / o.vol_s)
			if o.vol <= 0.0:
				retirer(rang)
				au_but.emit(rang)
			continue
		if o.branche < 0:
			if o.retour >= 0.0:
				o.retour -= delta
				if o.retour < 0.0:
					_revenir(rang)
			continue
		o.heurt = maxf(o.heurt - delta, 0.0)
		o.elan_restant = maxf(o.elan_restant - delta, 0.0)
		if o.elan_restant <= 0.0:
			o.vitesse = move_toward(o.vitesse, float(reglages["vitesse"]),
				float(reglages["ralentissement"]) * delta)
		o.distance += o.vitesse * delta
		while o.branche >= 0 and o.distance >= reseau.longueur(o.branche):
			_passer_le_carrefour(rang)
		if o.branche < 0:
			continue
		o.noeud.position = reseau.point(o.branche, o.distance)
		o.noeud.rotate_x(o.vitesse * delta * 0.4)


func _passer_le_carrefour(rang: int) -> void:
	var o := liste[rang]
	var b = reseau.branches[o.branche]
	if b.est_deviee:  # parti dehors avec le courant
		faire_revenir(rang, float(reglages["retour_s"]))
		return
	if b.sorte == "but":
		retirer(rang)
		au_but.emit(rang)
		return
	o.distance -= reseau.longueur(o.branche)
	var choix: Array = reseau.suivantes(o.branche)
	o.branche = _la_plus_droite(choix, o.ecart) if o.elan_restant > 0.0 else _au_hasard(choix)
	o.ecart = 0.0


# La branche qui part le plus dans la direction du coup.
func _la_plus_droite(choix: Array, ecart: float) -> int:
	var meilleure: int = choix[0]
	var note := -INF
	for i in choix:
		var depart: Vector3 = reseau.tangente(i, 0.0).rotated(Vector3.UP, ecart)
		var vers: Vector3 = reseau.point(i, 18.0) - reseau.point(i, 0.0)
		var ici := depart.dot(vers.normalized())
		if ici > note:
			note = ici
			meilleure = i
	return meilleure


# Sans y être poussé, un oursin ne va ni au but ni dans un courant qui sort.
func _au_hasard(choix: Array) -> int:
	var total := 0.0
	var permis := choix.filter(func(i: int) -> bool:
		return reseau.branches[i].sorte != "but" and not reseau.branches[i].est_deviee)
	if permis.is_empty():
		return choix[0]
	for i in permis:
		total += reseau.branches[i].poids
	var tirage := hasard.randf() * total
	for i in permis:
		tirage -= reseau.branches[i].poids
		if tirage <= 0.0:
			return i
	return permis[-1]


func _revenir(rang: int) -> void:
	var libres := range(reseau.branches.size()).filter(func(i: int) -> bool:
		var b = reseau.branches[i]
		return b.sorte != "but" and not b.est_deviee and b.occupee <= 0.0 \
			and (retours.is_empty() or i in retours))
	if libres.is_empty():
		liste[rang].retour = 0.5
		return
	poser(rang, libres[hasard.randi() % libres.size()], 1.0)


# Une boule noire hérissée : un seul maillage pour toutes les pointes.
func _modele() -> Node3D:
	var racine := Node3D.new()
	var rayon := float(reglages["rayon_m"])
	var boule := SphereMesh.new()
	boule.radius = rayon * 0.62
	boule.height = boule.radius * 2.0
	boule.radial_segments = 16
	boule.rings = 8
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.05, 0.05, 0.09)
	noir.roughness = 0.5
	boule.material = noir
	var corps := MeshInstance3D.new()
	corps.mesh = boule
	racine.add_child(corps)
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = rayon * 0.13
	pointe.height = rayon * 0.6
	pointe.radial_segments = 5
	pointe.rings = 0
	var clair := StandardMaterial3D.new()
	clair.albedo_color = Color(0.85, 0.95, 1.0)
	clair.emission_enabled = true
	clair.emission = Color(0.5, 0.75, 0.9)
	clair.disable_fog = true  # dans l'encre, on voit ses pointes de près
	pointe.material = clair
	var pointes := MultiMesh.new()
	pointes.transform_format = MultiMesh.TRANSFORM_3D
	pointes.mesh = pointe
	pointes.instance_count = 26
	for n in pointes.instance_count:  # spirale de Fibonacci : réparties partout
		var y := 1.0 - 2.0 * (n + 0.5) / pointes.instance_count
		var tour := n * 2.39996
		var sens := Vector3(cos(tour) * sqrt(1.0 - y * y), y, sin(tour) * sqrt(1.0 - y * y))
		pointes.set_instance_transform(n, Transform3D(
			Basis(Quaternion(Vector3.UP, sens)), sens * rayon * 0.85))
	var herisse := MultiMeshInstance3D.new()
	herisse.multimesh = pointes
	racine.add_child(herisse)
	return racine
