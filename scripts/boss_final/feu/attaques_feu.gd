extends Node3D
## =============================================================================
## attaques_feu.gd — Les attaques du Phénix, chacune annoncée 2,5 s avant
## =============================================================================
## ROUGE, il faut en sortir :
##   traversee : une bande sur la lave, puis il la traverse et laisse un mur de feu ;
##   plumes    : un cercle de plumes autour du joueur, qui explosent ;
##   geyser    : la lave bout sous le joueur, puis jaillit ;
##   vague     : un mur de lave balaie le lac, avec un seul passage.
## JAUNE, il faut parer :
##   aile      : un anneau se resserre sur le joueur, puis l'oiseau frappe.
## Ce script dit qui est touché, et par quoi ; plateforme_feu.gd décide du prix.
## Tout est dans le repère du lac (x, z).

signal touche(joueur: Node3D, quoi: String)
signal pare(joueur: Node3D)

const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const HAUTEUR_TOUCHEE := 3.0  # un saut n'évite rien


class Attaque:
	var sorte: String
	var joueur: Node3D
	var oiseau: Node3D
	var restant := 0.0
	var fixee := false
	var centre := Vector2.ZERO
	var direction := Vector2.RIGHT
	var rayon := 1.0
	var passage := 0.0        # vague : où est le trou, le long du mur
	var avance := 0.0         # vague, traversée : mètres parcourus
	var active := false       # l'annonce est finie, l'attaque passe
	var depart := Vector3.ZERO
	var visuel: Node3D
	var matiere: StandardMaterial3D


class Mur:
	var a: Vector2
	var b: Vector2
	var reste: float
	var visuel: Node3D


var fiche: Dictionary
var rayon_lac := 30.0
var en_cours: Array[Attaque] = []
var murs: Array[Mur] = []
## () -> les joueurs qu'on a le droit de toucher.
var touchables: Callable


func preparer(valeurs: Dictionary, rayon: float) -> void:
	fiche = valeurs
	rayon_lac = rayon


## [param rayon] : pour un geyser, à la place de celui des réglages.
func lancer(sorte: String, joueur: Node3D, oiseau: Node3D, rayon := 0.0) -> void:
	var a := Attaque.new()
	a.sorte = sorte
	a.joueur = joueur
	a.oiseau = oiseau
	a.restant = float(fiche["annonce_s"])
	a.centre = _a_plat(joueur)
	a.rayon = rayon if rayon > 0.0 else float(fiche[sorte].get("rayon_m", 4.0))
	if oiseau != null:
		var vers := a.centre - Vector2(oiseau.position.x, oiseau.position.z)
		a.direction = vers.normalized() if vers.length() > 1.0 else Vector2.RIGHT.rotated(randf() * TAU)
	if sorte == "vague":
		a.direction = Vector2.RIGHT.rotated(randf() * TAU)
		a.passage = randf_range(-0.5, 0.5) * rayon_lac
	_dessiner(a)
	en_cours.append(a)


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
	return en_cours.any(func(a: Attaque) -> bool:
		return a.oiseau == oiseau and a.sorte in ["traversee", "aile"])


func _a_plat(noeud: Node3D) -> Vector2:
	var p := to_local(noeud.global_position)
	return Vector2(p.x, p.z)


# Assez bas pour être touché.
func _bas(joueur: Node3D) -> bool:
	return to_local(joueur.global_position).y < HAUTEUR_TOUCHEE


func avancer(delta: float) -> void:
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
			if _bas(joueur) and Geometry2D.get_closest_point_to_segment(ici, mur.a, mur.b) \
					.distance_to(ici) <= float(fiche["mur"]["epaisseur_m"]) / 2.0:
				touche.emit(joueur, "mur")


# Suit le joueur, puis se fixe « verrou_s » avant le coup. Le jaune ne lâche pas.
func _annoncer(a: Attaque) -> void:
	var verrou := float(fiche["verrou_s"])
	if a.sorte in ["traversee", "geyser"] and a.restant > verrou:
		a.centre = _a_plat(a.joueur)
	var part := clampf(1.0 - a.restant / float(fiche["annonce_s"]), 0.0, 1.0)
	match a.sorte:
		"aile":
			a.visuel.global_position = a.joueur.global_position + Vector3.UP * 0.9
			a.visuel.scale = Vector3.ONE * lerpf(6.0, 1.6, part)
			a.visuel.rotation = Vector3(part * 3.0, part * 5.0, 0.0)
			if a.restant <= verrou:
				if not a.fixee:
					a.fixee = true
					a.depart = a.oiseau.position
					a.oiseau.pose = Phenix.Pose.FLECHE
				_voler(a.oiseau, a.depart.lerp(to_local(a.joueur.global_position) + Vector3.UP,
					clampf(1.0 - a.restant / verrou, 0.0, 1.0)))
			return
		"traversee":
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
			# Il recule au bord du lac, dans l'axe de la bande.
			var recul := a.centre - a.direction * (rayon_lac + 6.0 + a.centre.dot(a.direction))
			_voler(a.oiseau, a.oiseau.position.lerp(Vector3(recul.x, 2.5, recul.y), 0.06))
			a.oiseau.se_tourner(Vector3(a.direction.x, 0.0, a.direction.y))
		"geyser":
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
	if a.matiere != null:
		a.matiere.albedo_color.a = lerpf(0.15, 0.5, part) + (0.25 if a.restant <= verrou else 0.0)


func _partir(a: Attaque) -> void:
	match a.sorte:
		"aile":
			if a.joueur in touchables.call():
				if a.joueur.get_node("CombatJoueur").bloque_le_coup():
					pare.emit(a.joueur)
				else:
					touche.emit(a.joueur, "aile")
			_relever(a.oiseau)
			_finir(a)
		"plumes", "geyser":
			for joueur in touchables.call():
				if _bas(joueur) and _dans_les_disques(a, _a_plat(joueur)):
					touche.emit(joueur, a.sorte)
			_eclater(a)
			_finir(a)
		"traversee":
			a.active = true
			a.avance = 0.0
			a.depart = a.oiseau.position
			a.oiseau.pose = Phenix.Pose.FLECHE
		"vague":
			a.active = true
			a.avance = 0.0


func _poursuivre(a: Attaque, delta: float) -> void:
	var reglage: Dictionary = fiche[a.sorte]
	a.avance += float(reglage["vitesse"]) * delta
	if a.sorte == "traversee":
		var long := (rayon_lac + 6.0) * 2.0
		var part := minf(a.avance / long, 1.0)
		var debut := a.centre - a.direction * (a.centre.dot(a.direction) + rayon_lac + 6.0)
		var ici := debut + a.direction * long * part
		_voler(a.oiseau, Vector3(ici.x, 1.6, ici.y))
		for joueur in touchables.call():
			var p := _a_plat(joueur) - ici
			if _bas(joueur) and absf(p.dot(a.direction)) < 3.0 \
					and absf(p.cross(a.direction)) <= float(reglage["largeur_m"]) / 2.0:
				touche.emit(joueur, "traversee")
		if part >= 1.0:
			_bruler(debut + a.direction * 6.0, ici - a.direction * 6.0)
			_relever(a.oiseau)
			_finir(a)
		return
	# La vague : une ligne qui avance d'un bord à l'autre, percée d'un trou.
	var place := a.avance - rayon_lac - 2.0
	a.visuel.position = Vector3(a.direction.x, 0.0, a.direction.y) * place
	for joueur in touchables.call():
		var ici := _a_plat(joueur)
		if _bas(joueur) and absf(ici.dot(a.direction) - place) <= float(reglage["epaisseur_m"]) / 2.0 \
				and absf(ici.dot(a.direction.orthogonal()) - a.passage) > float(reglage["passage_m"]) / 2.0:
			touche.emit(joueur, "vague")
	if place > rayon_lac:
		_finir(a)


func _voler(oiseau: Node3D, vers: Vector3) -> void:
	oiseau.se_tourner(vers - oiseau.position)
	oiseau.position = vers


func _relever(oiseau: Node3D) -> void:
	oiseau.pose = Phenix.Pose.PLANE


func _finir(a: Attaque) -> void:
	a.visuel.queue_free()
	en_cours.erase(a)


func _dans_les_disques(a: Attaque, ici: Vector2) -> bool:
	if a.sorte == "geyser":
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
		"traversee":
			var bande := BoxMesh.new()
			bande.size = Vector3(float(fiche["traversee"]["largeur_m"]), 0.05, rayon_lac * 2.6)
			_maille(a.visuel, bande, a.matiere, Vector3.UP * 0.12)
			a.visuel.rotation.y = atan2(a.direction.x, a.direction.y)
			a.visuel.position = Vector3(a.centre.x, 0.0, a.centre.y)
		"geyser":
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
	a.visuel.reset_physics_interpolation()


func _disque(a: Attaque, p: Vector2) -> void:
	var rond := CylinderMesh.new()
	rond.top_radius = a.rayon
	rond.bottom_radius = a.rayon
	rond.height = 0.05
	_maille(a.visuel, rond, a.matiere, Vector3(p.x, 0.12, p.y))


func _maille(parent: Node3D, forme: Mesh, matiere: Material, place: Vector3, tour := 0.0) -> void:
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.material_override = matiere
	visuel.position = place
	visuel.rotation.y = tour
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visuel)


# Une colonne de lave qui monte et s'efface.
func _eclater(a: Attaque) -> void:
	var places: Array = [a.centre] if a.sorte == "geyser" else _plumes(a)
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
	mur.reste = float(fiche["mur"]["duree_s"])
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
