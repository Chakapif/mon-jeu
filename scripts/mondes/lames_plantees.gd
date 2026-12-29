extends Node3D
## =============================================================================
## lames_plantees.gd — Des centaines de sabres plantés, chacun peut s'arracher
## =============================================================================
##     var i := lames.la_plus_proche(point, 2.0)   # -1 : aucun à portée
##     lames.arracher(i)                            # il n'est plus planté
## Un nœud par sabre serait trop lourd : ils sont dessinés par paquets (MultiMesh), un
## paquet par sorte et par carré de PAVE mètres, pour que Godot en cache et en allège une
## partie. Les places sont tirées au hasard, toujours le même : « semis » de monde.json.
## Aucun n'arrête personne.

const PAVE := 14.0      # m
const PORTEE_VUE := 70.0  # m ; ceux du pont se voient de partout
const CASE := 2.0       # m, pour chercher vite
const SABRES := ["sabre_a", "sabre_a", "sabre_a", "sabre_b", "sabre_b", "sabre_c"]
const NAGINATA := "naginata"

## Un par sabre : {ou, sorte, paquet, rang, pose, plante}.
var lames: Array[Dictionary] = []

var _cases := {}        # Vector2i -> rangs dans lames
var _monde: Node3D


func planter(monde: Node3D, semis: Dictionary) -> void:
	_monde = monde
	var hasard := RandomNumberGenerator.new()
	hasard.seed = semis["graine"]
	for i in int(semis["pont"]):
		var x := hasard.randf_range(-16.4, 16.5)
		var z := hasard.randf_range(-2.1, 2.1)
		_poser(hasard, semis, x, z, absf(z) > float(semis["allee_m"]), 16.0, 1.1, 1.35)
	for i in int(semis["plaine"]):
		var x := hasard.randf_range(18.5, 74.0) * (1.0 if hasard.randf() < 0.5 else -1.0)
		var z := hasard.randf_range(-44.0, 44.0)
		_poser(hasard, semis, x, z, absf(z) > 2.4 or absf(x) > 24.0, 20.0, 0.95, 1.25)
	for i in int(semis["riviere"]):
		var x := hasard.randf_range(-15.0, 15.0)
		var z := hasard.randf_range(3.5, 26.0) * (1.0 if hasard.randf() < 0.5 else -1.0)
		_poser(hasard, semis, x, z, true, 14.0, 1.6, 1.9)
	_dessiner()


# Le hasard est toujours tiré en entier : une place refusée ne décale pas les suivantes.
func _poser(hasard: RandomNumberGenerator, semis: Dictionary, x: float, z: float, permis: bool, penche: float, petit: float, grand: float) -> void:
	var sorte: String = SABRES[hasard.randi() % SABRES.size()]
	if hasard.randf() < float(semis["naginata_part"]):
		sorte = NAGINATA
	var angles := Vector3(hasard.randf_range(-penche, penche), hasard.randf() * 360.0, hasard.randf_range(-penche, penche)) * PI / 180.0
	var taille := hasard.randf_range(petit, grand)
	for libre: Array in semis["libres"]:
		permis = permis and Vector2(x - float(libre[0]), z - float(libre[1])).length() > float(libre[2])
	if not permis:
		return
	var ou := Vector3(x, _monde.hauteur(x, z) - 0.07, z)
	var rang := lames.size()
	lames.append({"ou": ou, "sorte": sorte, "pose": Transform3D(Basis.from_euler(angles).scaled(Vector3.ONE * taille), ou), "plante": true})
	if sorte != NAGINATA:
		(_cases.get_or_add(_case(ou), []) as Array).append(rang)


func _case(ou: Vector3) -> Vector2i:
	return Vector2i(floori(ou.x / CASE), floori(ou.z / CASE))


func _dessiner() -> void:
	var paquets := {}  # [sorte, carré, sur le pont] -> rangs
	for rang in lames.size():
		var ou: Vector3 = lames[rang]["ou"]
		var cle := [lames[rang]["sorte"], floori(ou.x / PAVE), floori(ou.z / PAVE), _monde.sur_le_pont(ou.x, ou.z)]
		(paquets.get_or_add(cle, []) as Array).append(rang)
	var mailles := {}
	for cle: Array in paquets:
		if not mailles.has(cle[0]):
			mailles[cle[0]] = _monde.piece_legere(cle[0])
		var paquet := MultiMesh.new()
		paquet.transform_format = MultiMesh.TRANSFORM_3D
		paquet.mesh = mailles[cle[0]]
		paquet.instance_count = paquets[cle].size()
		for i: int in paquets[cle].size():
			var lame: Dictionary = lames[paquets[cle][i]]
			paquet.set_instance_transform(i, lame["pose"])
			lame["paquet"] = paquet
			lame["rang"] = i
		var vue := MultiMeshInstance3D.new()
		vue.name = "%s_%d_%d_%s" % cle
		vue.multimesh = paquet
		vue.material_override = _monde.matiere("acier")
		if not cle[3]:  # dans la plaine : pas d'ombre, elle coûte autant que le sabre
			vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vue.visibility_range_end = PORTEE_VUE
		add_child(vue)


## Le sabre encore planté le plus proche de [param point] (dans le monde du jeu), à plat, à
## moins de [param rayon] mètres et à la même hauteur ; -1 s'il n'y en a pas.
func la_plus_proche(point: Vector3, rayon: float) -> int:
	var ici := to_local(point)
	var milieu := _case(ici)
	var large := ceili(rayon / CASE)
	var choisi := -1
	var pres := rayon
	for cx in range(milieu.x - large, milieu.x + large + 1):
		for cz in range(milieu.y - large, milieu.y + large + 1):
			for rang: int in _cases.get(Vector2i(cx, cz), []):
				var ou: Vector3 = lames[rang]["ou"]
				var loin := Vector2(ou.x - ici.x, ou.z - ici.z).length()
				if lames[rang]["plante"] and loin < pres and absf(ou.y - ici.y) < 1.5:
					choisi = rang
					pres = loin
	return choisi


func plantee(rang: int) -> bool:
	return rang >= 0 and lames[rang]["plante"]


func place(rang: int) -> Vector3:
	return to_global(lames[rang]["ou"])


func combien() -> int:
	return lames.filter(func(lame: Dictionary) -> bool: return lame["plante"] and lame["sorte"] != NAGINATA).size()


## Enlève ce sabre du sol. Faux s'il n'y est plus.
func arracher(rang: int) -> bool:
	if not plantee(rang):
		return false
	var lame := lames[rang]
	lame["plante"] = false
	(lame["paquet"] as MultiMesh).set_instance_transform(lame["rang"], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), lame["ou"]))
	return true


## Un grand coup balaie le pont : tout ce qui y est planté là où [param dedans] (un point à plat
## de ce monde -> vrai ou faux) vole en éclats. Renvoie combien sont partis.
func faucher(dedans: Callable) -> int:
	var partis := 0
	for rang in lames.size():
		var ou: Vector3 = lames[rang]["ou"]
		if lames[rang]["plante"] and _monde.sur_le_pont(ou.x, ou.z) and dedans.call(Vector2(ou.x, ou.z)):
			arracher(rang)
			partis += 1
			if partis % 5 == 1 and partis < 20:  # quelques gerbes suffisent
				eclater(to_global(ou + Vector3.UP * 0.6))
	return partis


## Tous de nouveau en place : le combat recommence.
func replanter() -> void:
	for lame in lames:
		if not lame["plante"]:
			lame["plante"] = true
			(lame["paquet"] as MultiMesh).set_instance_transform(lame["rang"], lame["pose"])


# --- Dans une main ----------------------------------------------------------------

## Ce sabre, tenu par la poignée : à poser sous l'os d'une main (« handslot »).
func en_main(rang: int, taille := 1.2) -> MeshInstance3D:
	var sorte: String = lames[rang]["sorte"]
	var vue := MeshInstance3D.new()
	vue.name = "SabreArrache"
	vue.mesh = _monde.piece(sorte)
	vue.material_override = _monde.matiere("acier")
	# La pointe est à l'origine du modèle : on le retourne, le poing sur la tresse.
	var poignee: float = vue.mesh.get_aabb().end.y - 0.13
	vue.transform = Transform3D(Basis(Vector3.RIGHT, PI).scaled(Vector3.ONE * taille), Vector3.UP * poignee * taille)
	return vue


## La lame vole en éclats à [param ou] (dans le monde du jeu).
func eclater(ou: Vector3) -> void:
	var eclats := CPUParticles3D.new()
	eclats.name = "Eclats"
	var morceau := BoxMesh.new()
	morceau.size = Vector3(0.028, 0.11, 0.006)
	var acier := StandardMaterial3D.new()
	acier.albedo_color = Color(0.62, 0.68, 0.78)
	acier.metallic = 0.7
	acier.roughness = 0.25
	morceau.material = acier
	eclats.mesh = morceau
	eclats.amount = 16
	eclats.lifetime = 0.9
	eclats.one_shot = true
	eclats.explosiveness = 1.0
	eclats.direction = Vector3.UP
	eclats.spread = 75.0
	eclats.initial_velocity_min = 2.0
	eclats.initial_velocity_max = 5.0
	eclats.gravity = Vector3.DOWN * 12.0
	eclats.particle_flag_rotate_y = true
	eclats.angular_velocity_min = -700.0
	eclats.angular_velocity_max = 700.0
	add_child(eclats)
	eclats.global_position = ou
	eclats.emitting = true
	eclats.finished.connect(eclats.queue_free)


func son(evenement: String, ou: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, ou)
