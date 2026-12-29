extends RefCounted
## =============================================================================
## effets_danger.gd — Zones de danger au sol, poussière et flammes
## =============================================================================
## Commun à toutes les créatures : "boss" désigne le nœud (Node3D) d'où part
## l'effet. La mort en un coup, elle, est CombatJoueur.tuer().
## Les zones suivent le relief (un Decal de Godot ferait ce travail, mais le
## rendu gl_compatibility ne les affiche pas). Tout se retire seul ou avec
## l'attaque ; rien ne touche au jeu.

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const HAUTEUR_AU_SOL := 0.15
const RECHERCHE_SOL := 3.0
const POUSSIERE := Color(0.52, 0.38, 0.22, 0.85)
## De la pierre : elle laisse voir ce qui est derrière.
const POUSSIERE_CLAIRE := Color(0.8, 0.74, 0.64, 0.4)
const DUREE_VRAIE := 1.6  # s : la vraie poussière met plus longtemps à se défaire
const ETALE_S := 0.5       # s : pour s'étaler jusqu'au bord
const QUARTS := 4
const BOUFFEES_PAR_QUART := 4


## Cercle plein au sol, centré sur le nœud.
static func disque(boss: Node3D, rayon: float, couleur: Color,
		recherche := RECHERCHE_SOL) -> Node3D:
	return _secteur(boss, Vector3.FORWARD, rayon, 180.0, couleur, false, recherche)


## Anneau de poussière rond, d'un rayon à l'autre.
static func poussiere_ronde(boss: Node3D, depuis: float, jusqu: float,
		taille := 1.0) -> Node3D:
	var debut := PackedVector3Array()
	var fin := PackedVector3Array()
	for i in 28:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 28.0)
		debut.append(direction * depuis)
		fin.append(direction * jusqu)
	return poussiere(boss, debut, fin, taille)


## Surface pleine dont "points" (par rapport au boss) font le tour.
static func contour(boss: Node3D, points: PackedVector3Array, couleur: Color) -> Node3D:
	var lignes: Array[PackedVector3Array] = []
	for i in points.size() + 1:
		var bord := boss.global_position + points[i % points.size()]
		var ligne := PackedVector3Array()
		for k in 4:
			ligne.append(boss.global_position.lerp(bord, k / 3.0))
		lignes.append(ligne)
	return _maillage(boss, lignes, couleur)


static func cone(boss: Node3D, devant: Vector3, portee: float, demi_angle: float, couleur: Color) -> Node3D:
	return _secteur(boss, devant, portee, demi_angle, couleur, true)


static func couloir(boss: Node3D, devant: Vector3, longueur: float, demi_largeur: float,
		couleur: Color, recherche := RECHERCHE_SOL, depuis := 0.0) -> Node3D:
	var cote := devant.cross(Vector3.UP).normalized() * demi_largeur
	var lignes: Array[PackedVector3Array] = []
	for i in int(ceil((longueur - depuis) / 2.0)) + 1:
		var milieu := boss.global_position + devant * minf(depuis + i * 2.0, longueur)
		lignes.append(PackedVector3Array([milieu - cote, milieu, milieu + cote]))
	return _maillage(boss, lignes, couleur, recherche)


static func _secteur(boss: Node3D, devant: Vector3, rayon: float, demi_angle: float,
		couleur: Color, arrete_par_les_murs: bool, recherche := RECHERCHE_SOL) -> Node3D:
	var centre := boss.global_position
	var tranches := maxi(int(demi_angle / 6.0) * 2, 8)
	var lignes: Array[PackedVector3Array] = []
	for i in tranches + 1:
		var angle := deg_to_rad(lerpf(-demi_angle, demi_angle, float(i) / tranches))
		var direction := devant.rotated(Vector3.UP, angle)
		var longueur := rayon
		if arrete_par_les_murs:
			var haut := centre + Vector3.UP * 2.0
			var mur := _rayon(boss, haut, haut + direction * rayon)
			if not mur.is_empty():
				longueur = Vector2(mur.position.x - centre.x, mur.position.z - centre.z).length()
		var ligne := PackedVector3Array()
		var pas := maxi(int(ceil(longueur / 2.0)), 1)
		for k in pas + 1:
			ligne.append(centre + direction * longueur * k / pas)
		lignes.append(ligne)
	return _maillage(boss, lignes, couleur, recherche)


static func _rayon(boss: Node3D, depuis: Vector3, vers: Vector3) -> Dictionary:
	var exclus: Array[RID] = []
	for joueur in boss.get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	return boss.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(depuis, vers, 1, exclus))


## "recherche" : écart de relief toléré au-dessus de "point".
static func _au_sol(boss: Node3D, point: Vector3, recherche := RECHERCHE_SOL) -> Vector3:
	var touche := _rayon(boss, point + Vector3.UP * recherche,
			point + Vector3.DOWN * (recherche + 7.0))
	var y: float = touche.position.y if not touche.is_empty() else point.y
	return Vector3(point.x, y + HAUTEUR_AU_SOL, point.z)


# Relie des lignes de points voisines par des triangles.
static func _maillage(boss: Node3D, lignes: Array[PackedVector3Array], couleur: Color,
		recherche := RECHERCHE_SOL) -> Node3D:
	for ligne in lignes:
		for i in ligne.size():
			ligne[i] = _au_sol(boss, ligne[i], recherche)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in lignes.size() - 1:
		var a := lignes[i]
		var b := lignes[i + 1]
		for k in maxi(a.size(), b.size()) - 1:
			var a0 := a[mini(k, a.size() - 1)]
			var a1 := a[mini(k + 1, a.size() - 1)]
			var b0 := b[mini(k, b.size() - 1)]
			var b1 := b[mini(k + 1, b.size() - 1)]
			for sommet in [a0, a1, b1, a0, b1, b0]:
				outil.add_vertex(sommet)
	var matiere := _matiere(couleur)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	var zone := MeshInstance3D.new()
	zone.name = "ZoneBoss"
	zone.add_to_group("annonce_sol")
	zone.mesh = outil.commit()
	zone.material_override = matiere
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.top_level = true
	boss.add_child(zone)
	zone.global_transform = Transform3D.IDENTITY
	return zone


## Un anneau de poussière brune qui jaillit et s'étend jusqu'à la limite exacte
## de l'étourdissement.
static func poussiere(boss: Node3D, depuis: PackedVector3Array, jusqu: PackedVector3Array,
		taille := 1.0, couleur := POUSSIERE) -> Node3D:
	if Catalogue.systeme_actif("vraie_poussiere"):
		return _vraie_poussiere(boss, depuis, jusqu, taille, couleur == POUSSIERE_CLAIRE)
	var nuage := Node3D.new()
	nuage.name = "Poussiere"
	nuage.top_level = true
	boss.add_child(nuage)
	nuage.global_position = boss.global_position
	var matiere := _matiere(couleur)
	var bouffee := SphereMesh.new()
	bouffee.radius = 0.35 * taille
	bouffee.height = 0.7 * taille
	bouffee.radial_segments = 8
	bouffee.rings = 4
	var trajet := nuage.create_tween().set_parallel()
	for i in depuis.size():
		var grain := MeshInstance3D.new()
		grain.mesh = bouffee
		grain.material_override = matiere
		grain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grain.position = depuis[i] + Vector3.UP * 0.2
		grain.set_meta("arrivee", jusqu[i] + Vector3.UP * (0.6 + 0.4 * (i % 2)))
		nuage.add_child(grain)
		trajet.tween_property(grain, "position", grain.get_meta("arrivee"), 0.35).set_ease(Tween.EASE_OUT)
		trajet.tween_property(grain, "scale", Vector3.ONE * 2.0, 0.9)
	trajet.tween_property(matiere, "albedo_color:a", 0.0, 0.9).set_delay(0.3)
	trajet.chain().tween_callback(nuage.queue_free)
	return nuage


# Système « vraie_poussiere » : les mêmes départs et les mêmes arrivées, en bouffées de
# fumée éclairées comme le décor. Une seule teinte de terre, ou de pierre : la poussière
# n'annonce rien. Peu de bouffées, plates et au ras du sol, parce que de grands carrés
# transparents coûtent cher à dessiner. Un nuage par quart de tour : au hasard sur tout le
# tour, si peu de bouffées laisseraient des trous.
static func _vraie_poussiere(boss: Node3D, depuis: PackedVector3Array, jusqu: PackedVector3Array,
		taille: float, de_pierre: bool) -> Node3D:
	var couronne := Node3D.new()
	couronne.name = "Poussiere"
	couronne.top_level = true
	boss.add_child(couronne)
	couronne.global_position = boss.global_position + Vector3.UP * (0.1 + 0.25 * taille)
	var quarts := mini(QUARTS, depuis.size())
	for k in quarts:
		var debut := k * depuis.size() / quarts
		var fin := (k + 1) * depuis.size() / quarts
		var nuage := _part_de_couronne(depuis.slice(debut, fin), jusqu.slice(debut, fin), taille,
			Poussiere.PIERRE if de_pierre else Poussiere.TERRE)
		couronne.add_child(nuage)
		nuage.emitting = true
	couronne.create_tween().tween_callback(couronne.queue_free).set_delay(DUREE_VRAIE * 1.5)
	return couronne


static func _part_de_couronne(depuis: PackedVector3Array, jusqu: PackedVector3Array, taille: float,
		couleur: Color) -> CPUParticles3D:
	var vers := PackedVector3Array()
	var loin := 0.0
	for i in depuis.size():
		var trajet := (jusqu[i] - depuis[i]) * Vector3(1.0, 0.0, 1.0)
		vers.append(trajet.normalized() if trajet.length() > 0.01 else Vector3.UP)
		loin = maxf(loin, trajet.length())
	var nuage := Poussiere.preparer(Vector3.ONE, mini(BOUFFEES_PAR_QUART, depuis.size()), taille, Vector3.ZERO, DUREE_VRAIE, couleur)
	(nuage.mesh as QuadMesh).size = Vector2(1.0, 0.55)
	nuage.angle_max = 0.0  # plates : elles ne tournent pas
	nuage.angular_velocity_min = 0.0
	nuage.angular_velocity_max = 0.0
	nuage.explosiveness = 1.0  # toutes ensemble : une couronne qui s'élargit
	nuage.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	nuage.emission_points = depuis
	nuage.emission_normals = vers
	nuage.direction = Vector3.BACK  # +Z suit la direction de chaque point
	nuage.spread = 4.0
	# Freinée jusqu'à l'arrêt : elle s'étale vite jusqu'à l'arrivée, pas au-delà.
	var elan := 2.0 * loin / ETALE_S
	nuage.initial_velocity_min = elan * 0.85
	nuage.initial_velocity_max = elan
	nuage.damping_min = elan / ETALE_S
	nuage.damping_max = elan / ETALE_S
	nuage.gravity = Vector3.ZERO
	return nuage


static func flammes(boss: Node3D, gueule: Vector3, devant: Vector3, portee: float,
		demi_angle: float, duree: float, bout := 0.0) -> CPUParticles3D:
	var matiere := _matiere(Color(1.0, 0.45, 0.05, 0.85))
	var eclat := SphereMesh.new()
	eclat.radius = 0.5
	eclat.height = 1.0
	eclat.radial_segments = 8
	eclat.rings = 4
	eclat.material = matiere
	var feu := CPUParticles3D.new()
	feu.name = "Souffle"
	feu.top_level = true
	feu.mesh = eclat
	feu.amount = 90
	feu.lifetime = 0.45
	feu.local_coords = false
	# Penché vers le sol, aux trois quarts de la portée : là où se tient le joueur.
	feu.direction = (boss.global_position + devant * portee * 0.75 + Vector3.UP - gueule).normalized()
	feu.spread = demi_angle * 0.8
	feu.flatness = 0.7
	feu.gravity = Vector3.ZERO
	# "bout" : distance à plat, comptée du boss, où les flammes doivent finir ; la
	# vitesse tient compte de la gueule en avant et du jet penché vers le sol.
	var course := portee
	if bout > 0.0:
		var avance := Vector2(gueule.x - boss.global_position.x, gueule.z - boss.global_position.z).length()
		course = (bout - avance) / maxf(Vector2(feu.direction.x, feu.direction.z).length(), 0.1)
	feu.initial_velocity_min = course / feu.lifetime * 0.7
	feu.initial_velocity_max = course / feu.lifetime
	feu.scale_amount_min = 0.5
	feu.scale_amount_max = 1.8
	boss.add_child(feu)
	feu.global_position = gueule
	var arret := feu.create_tween()
	arret.tween_interval(duree)
	arret.tween_callback(func() -> void: feu.emitting = false)
	arret.tween_interval(feu.lifetime)
	arret.tween_callback(feu.queue_free)
	return feu


## Le Baiser de dragon du magicien : de longues langues de feu au coeur clair, quand
## Cethiel crache des boules. La forme exacte s'allume au sol, coupée par les murs, puis
## s'efface en une demi-seconde. [param largeur] : ce qu'il touche au moins de chaque
## côté, juste devant lui.
static func baiser_de_dragon(heros: Node3D, devant: Vector3, portee: float, demi_angle: float, largeur: float, couleur: Color) -> void:
	var ancre := Node3D.new()
	ancre.name = "BaiserDeDragon"
	heros.get_parent().add_child(ancre)
	ancre.global_position = heros.global_position
	var clair := couleur.lerp(Color(1.0, 1.0, 0.7), 0.6)
	var au_sol: Array[Node3D] = [cone(ancre, devant, portee, demi_angle, Color(couleur.lerp(clair, 0.4), 0.45)),
		couloir(ancre, devant, largeur / tan(deg_to_rad(demi_angle)), largeur, Color(couleur.lerp(clair, 0.4), 0.3))]
	var fondu := ancre.create_tween().set_parallel()
	for zone in au_sol:
		zone.remove_from_group("annonce_sol")  # pas une menace pour le héros
		fondu.tween_property((zone as MeshInstance3D).material_override, "albedo_color:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
	fondu.chain().tween_interval(0.3)
	fondu.chain().tween_callback(ancre.queue_free)
	var feu := CPUParticles3D.new()
	feu.name = "Langues"
	feu.mesh = _langue_de_feu()
	feu.amount = 110
	feu.lifetime = 0.35
	feu.local_coords = false
	feu.particle_flag_align_y = true  # chaque langue s'étire dans le sens où elle file
	feu.direction = (devant * portee + Vector3.DOWN * 0.4).normalized()
	feu.spread = demi_angle
	feu.flatness = 0.8
	feu.gravity = Vector3.UP * 3.0
	feu.initial_velocity_min = portee / feu.lifetime * 0.55
	feu.initial_velocity_max = portee / feu.lifetime * 0.95
	var taille := Curve.new()
	taille.max_value = 2.0
	taille.add_point(Vector2(0.0, 0.5))
	taille.add_point(Vector2(1.0, 1.7))
	feu.scale_amount_curve = taille
	feu.scale_amount_min = 0.7
	feu.scale_amount_max = 1.2
	var teintes := Gradient.new()
	teintes.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
	teintes.colors = PackedColorArray([Color(clair, 0.9), couleur, Color(couleur.darkened(0.25), 0.8), Color(couleur.darkened(0.6), 0.0)])
	feu.color_ramp = teintes
	feu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ancre.add_child(feu)
	feu.global_position = heros.global_position + Vector3.UP * 1.3 + devant * 0.7
	ancre.get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
		if is_instance_valid(feu):
			feu.emitting = false)


# Deux images de flamme croisées, la pointe vers l'avant : on la voit de partout.
static func _langue_de_feu() -> ArrayMesh:
	var dessin := SurfaceTool.new()
	dessin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cote: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for coin in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			dessin.set_uv(Vector2(0.5 + 0.11 * coin[0], 0.75 - 0.54 * coin[1]))
			dessin.add_vertex(cote * 0.45 * coin[0] + Vector3.UP * (2.6 * coin[1] - 1.3))
	var matiere := _matiere(Color.WHITE)
	matiere.albedo_texture = load("res://assets/effets/particules/flame_05.png")
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD  # le fond noir de l'image disparaît
	matiere.vertex_color_use_as_albedo = true
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	dessin.set_material(matiere)
	return dessin.commit()


static func _matiere(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = couleur
	return matiere


## Liseré vertical au bord d'une zone : il la garde visible dans l'herbe.
## "points" : le contour fermé, en coordonnées du monde.
static func lisere(boss: Node3D, points: PackedVector3Array, hauteur: float,
		couleur: Color, recherche := RECHERCHE_SOL) -> Node3D:
	var bas := PackedVector3Array()
	for i in points.size() + 1:
		bas.append(_au_sol(boss, points[i % points.size()], recherche))
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var haut := Vector3.UP * hauteur
	for i in points.size():
		for sommet in [bas[i], bas[i + 1], bas[i + 1] + haut,
				bas[i], bas[i + 1] + haut, bas[i] + haut]:
			outil.add_vertex(sommet)
	var matiere := _matiere(couleur)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bord := MeshInstance3D.new()
	bord.name = "Lisere"
	bord.add_to_group("annonce_sol")
	bord.mesh = outil.commit()
	bord.material_override = matiere
	bord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bord.top_level = true
	boss.add_child(bord)
	bord.global_transform = Transform3D.IDENTITY
	return bord
