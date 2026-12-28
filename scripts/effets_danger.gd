extends RefCounted
## =============================================================================
## effets_danger.gd — Zones de danger au sol, poussière et flammes
## =============================================================================
## Commun à toutes les créatures : "boss" désigne le nœud (Node3D) d'où part
## l'effet. La mort en un coup, elle, est CombatJoueur.tuer().
## Les zones suivent le relief (un Decal de Godot ferait ce travail, mais le
## rendu gl_compatibility ne les affiche pas). Tout se retire seul ou avec
## l'attaque ; rien ne touche au jeu.

const HAUTEUR_AU_SOL := 0.15
const RECHERCHE_SOL := 3.0
const POUSSIERE := Color(0.52, 0.38, 0.22, 0.85)
## De la pierre : elle laisse voir ce qui est derrière.
const POUSSIERE_CLAIRE := Color(0.8, 0.74, 0.64, 0.4)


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
