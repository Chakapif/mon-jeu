extends "res://scripts/boss_final/eau/oursins.gd"
## =============================================================================
## oursins_en_orbite.gd — Les oursins du Kraken, toujours face à face
## =============================================================================
## Une seule règle : un oursin ne quitte jamais les courants.
##   - Il suit un trajet qui se referme, toujours le même, réglé comme une horloge :
##     le voir une fois suffit pour savoir où il sera, même dans le noir.
##   - Ils se partagent ce trajet à parts égales : deux oursins, un de chaque côté.
##   - Poussé au dash, il file le long du courant, de plus en plus vite, par le plus
##     court chemin vers la gueule.
##   - Avalé ou perdu, il revient à sa place, en face de l'autre.
## Le heurter sans dash ne le déplace pas : c'est le joueur qui rebondit.

## Un joueur vient de le heurter sans dash.
signal cogne(oursin: int, conduite: Node3D)

const GRANDIT_S := 0.5
const EN_COURSE := INF     # « elan_restant » d'un oursin poussé : jusqu'à la gueule

var etapes: Array = []     # [[courant, secondes], ...], dans l'ordre du trajet
## Secondes écoulées sur le trajet du premier oursin.
var horloge := 0.0
## 1 : l'allure des réglages ; plus, quand les courants accélèrent.
var allure := 1.0


## Les met en route sur [param trajet], à l'heure [param depart_s].
func tourner(trajet: Array, depart_s: float) -> void:
	etapes = trajet
	horloge = depart_s
	while liste.size() < int(reglages["nombre"]):
		var o := Oursin.new()
		o.noeud = _modele()
		add_child(o.noeud)
		liste.append(o)
	for rang in liste.size():
		_remettre(rang)


func tour_s() -> float:
	return etapes.reduce(func(total: float, etape: Array) -> float: return total + float(etape[1]), 0.0)


## Où sera cet oursin dans [param dans] secondes s'il n'est pas poussé :
## [courant, mètres].
func place(rang: int, dans := 0.0) -> Array:
	var quand := fposmod(horloge + dans * allure + tour_s() * rang / liste.size(), tour_s())
	for etape: Array in etapes:
		if quand < float(etape[1]):
			return [int(etape[0]), reseau.longueur(int(etape[0])) * quand / float(etape[1])]
		quand -= float(etape[1])
	return [int(etapes[0][0]), 0.0]


## Vrai s'il suit son trajet : ni poussé, ni parti.
func en_place(rang: int) -> bool:
	return liste[rang].branche >= 0 and liste[rang].elan_restant <= 0.0


## Vrai si l'un d'eux file vers la gueule.
func en_course() -> bool:
	return liste.any(func(o: Oursin) -> bool: return o.elan_restant > 0.0 and o.branche >= 0)


## Mètres du bord de ce courant jusqu'à la gueule.
func trajet_vers_la_gueule(branche: int, distance: float) -> float:
	return reseau.chemin_vers_le_but(branche).reduce(func(total: float, i: int) -> float:
		return total + reseau.longueur(i), -distance)


func pousser(rang: int, _direction: Vector3) -> void:
	var o := liste[rang]
	if o.elan_restant > 0.0:
		return
	o.elan_restant = EN_COURSE
	o.vitesse = float(reglages["pousse"]["depart"])
	o.heurt = 0.5
	_eclabousser(o.noeud.position, 40)
	pousse.emit(rang)


func _cogner(rang: int, conduite: Node3D) -> void:
	if liste[rang].elan_restant > 0.0:
		return  # il file déjà devant : on ne se cogne pas à celui qu'on vient de pousser
	liste[rang].heurt = 1.0
	_eclabousser(liste[rang].noeud.position, 16)
	cogne.emit(rang, conduite)


func avancer(delta: float) -> void:
	horloge = fposmod(horloge + delta * allure, tour_s())
	for rang in liste.size():
		var o := liste[rang]
		o.heurt = maxf(o.heurt - delta, 0.0)
		if o.branche < 0:
			if o.retour >= 0.0:
				o.retour -= delta
				if o.retour < 0.0:
					_remettre(rang)
			continue
		if o.elan_restant > 0.0:
			_filer(rang, delta)
			continue
		var ici := place(rang)
		o.vitesse = maxf((float(ici[1]) - o.distance) / delta, 0.0) if ici[0] == o.branche else o.vitesse
		o.branche = ici[0]
		o.distance = ici[1]
		_placer(o, delta)


func _filer(rang: int, delta: float) -> void:
	var o := liste[rang]
	var pousse: Dictionary = reglages["pousse"]
	o.vitesse = move_toward(o.vitesse, float(pousse["maximum"]), float(pousse["acceleration"]) * delta)
	o.distance += o.vitesse * delta
	while o.distance >= reseau.longueur(o.branche):
		if reseau.branches[o.branche].sorte == "but":
			faire_revenir(rang, float(reglages["retour_s"]))
			au_but.emit(rang)
			return
		o.distance -= reseau.longueur(o.branche)
		o.branche = reseau.chemin_vers_le_but(o.branche)[1]
	_placer(o, delta)


func _placer(o: Oursin, delta: float) -> void:
	o.noeud.position = reseau.point(o.branche, o.distance)
	o.noeud.rotate_x(o.vitesse * delta * 0.4)


# À sa place sur le trajet, il grandit en un instant : on le voit revenir.
func _remettre(rang: int) -> void:
	var o := liste[rang]
	var ici := place(rang)
	o.branche = ici[0]
	o.distance = ici[1]
	o.elan_restant = 0.0
	o.retour = -1.0
	o.vitesse = 0.0
	o.noeud.visible = true
	o.noeud.scale = Vector3.ONE * 0.1
	o.noeud.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS) \
		.tween_property(o.noeud, "scale", Vector3.ONE, GRANDIT_S)
	_placer(o, 0.0)
	o.noeud.reset_physics_interpolation()


# Le choc se voit : une gerbe de bulles.
func _eclabousser(ici: Vector3, bulles: int) -> void:
	var goutte := SphereMesh.new()
	goutte.radius = 0.22
	goutte.height = 0.44
	goutte.radial_segments = 6
	goutte.rings = 3
	var blanc := StandardMaterial3D.new()
	blanc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blanc.disable_fog = true
	blanc.albedo_color = Color(0.85, 1.0, 1.0)
	goutte.material = blanc
	var gerbe := CPUParticles3D.new()
	gerbe.mesh = goutte
	gerbe.amount = bulles
	gerbe.one_shot = true
	gerbe.explosiveness = 1.0
	gerbe.lifetime = 0.6
	gerbe.spread = 180.0
	gerbe.initial_velocity_min = 8.0
	gerbe.initial_velocity_max = 20.0
	gerbe.damping_min = 20.0
	gerbe.damping_max = 30.0
	gerbe.gravity = Vector3.ZERO
	gerbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gerbe.position = ici
	add_child(gerbe)
	gerbe.finished.connect(gerbe.queue_free)
	gerbe.emitting = true
