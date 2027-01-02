extends Node
## =============================================================================
## ultimes.gd — Géant, Pluie de flèches et Pluie de météores (#239)
## =============================================================================
## Enfant de pouvoirs.gd, qui gère la jauge et décide du moment. Un seul coup
## ultime à la fois ; arreter() remet tout en place, à n'importe quel instant.
##
## Le cône de l'elfe est toujours devant le héros : on le promène en se tournant. Le
## cercle du magicien se place avec la caméra seule (#2007) : regarder ses pieds l'amène
## sur lui, relever la caméra l'éloigne. Rouges comme demandé, mais bordés d'or, pour ne
## pas les confondre avec les zones de danger du dragon.
##
## La carte d'essai en hérite (ultimes_talents.gd), avec ses propres règles.

const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Calques := preload("res://scripts/calques.gd")
const ROUGE := Color(0.9, 0.0, 0.0, 0.68)
const OR := Color(1.0, 0.82, 0.25, 0.9)
const HAUTEUR_CHUTE := 20.0
const DUREE_CHUTE := 0.55
## Épouser le relief coûte cher : la zone suit le héros à chaque image, mais n'est
## redessinée qu'à ce rythme (secondes), et seulement s'il bouge.
const REDESSIN_S := 0.05
## Ce qui arrête la pluie de météores : plus haut que cela au-dessus des pieds du héros,
## et plus large qu'un tronc (mètres). Ni un muret, ni une pente.
const HAUTEUR_MUR := 3.0
const DEMI_TRONC := 0.9
## Entre le mur et le centre du cercle, puis entre le mur et le dessin.
const RECUL_CENTRE := 0.5
const RECUL_DESSIN := 0.1
const TRANCHES := 60
## Ce que le Géant ajoute à la caméra (mètres).
const RECUL_CAMERA := 3.0
const HAUSSE_CAMERA := 1.2

var _couleur_zone := ROUGE
var _couleur_bord := OR
var _capacite := {}
var _restant := 0.0
var _salve := 0.0          # temps avant la prochaine flèche ou le prochain météore
var _rang := 0             # tour des ennemis visés
var _zone: Array = []      # maillages du cône ou du cercle
var _dessin := {}          # là où elle a été dessinée : point, héros, angle ; vide en vol
var _depuis_dessin := 0.0
var _ancre: Node3D         # centre de la zone dessinée
var _ecart := Vector3.ZERO # du héros au centre du cercle de météores, à plat
var _place := Vector2.ZERO # au plus près et au plus loin où le joueur l'a mis, pour le journal
var _aura: Node3D
var _voile: CanvasLayer    # le ciel rouge
var _croissance: Tween
var _camera_ecartee := Vector2.ZERO  # recul et hausse que la caméra doit au Géant

var _pouvoirs: Node
var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node


func _ready() -> void:
	_pouvoirs = get_parent()
	_combat = _pouvoirs.get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")


## "geant", "pluie_fleches", "pluie_meteores", ou "".
func en_cours() -> String:
	return _capacite.get("effet", "")


## Secondes restantes, et durée totale.
func temps() -> Vector2:
	return Vector2(_restant, float(_capacite.get("duree", 0.0)))


func facteur_degats() -> float:
	return float(_capacite["facteur_degats"]) if en_cours() == "geant" else 1.0


func facteur_recus() -> float:
	return float(_capacite["facteur_recus"]) if en_cours() == "geant" else 1.0


## Un géant frappe plus loin, à peu près de ce que ses bras ont grandi.
func portee() -> float:
	return 1.0 + (float(_capacite["taille"]) - 1.0) * 0.7 if en_cours() == "geant" else 1.0


func commencer(capacite: Dictionary) -> void:
	arreter()
	_capacite = capacite.duplicate()
	match en_cours():
		"geant":
			_capacite["duree"] = _valeur("duree_geant", capacite["duree"])
			_grandir(float(capacite["taille"]))
			_allumer_l_aura(Color(1.0, 0.75, 0.25), 2.4)
		"pluie_fleches":
			_capacite["duree"] = _valeur("duree_pluie_fleches", capacite["duree"])
			_capacite["portee"] = _valeur("portee_pluie_fleches", capacite["portee"])
			_allumer_l_aura(Color(1.0, 0.15, 0.1), 1.6)
		"pluie_meteores":
			_capacite["nombre"] = roundi(_valeur("nombre_meteores", capacite["nombre"]))
			if _place_a_la_camera():
				_ecart = ecart_vise()
				_place = Vector2.ONE * _ecart.length()
			_rougir_le_ciel()
			_allumer_l_aura(Color(1.0, 0.4, 0.1), 1.6)
	_restant = float(_capacite["duree"])
	_salve = 0.0
	_rang = 0


func arreter() -> void:
	if _capacite.is_empty():
		return
	var effet := en_cours()
	if _place_a_la_camera():
		get_node("/root/Debug").noter("combat", "pluie de météores : cercle de %.0f à %.0f m du héros" % [_place.x, _place.y])
	_capacite = {}
	_restant = 0.0
	_combat.regard_tenu = Vector3.ZERO
	_effacer_la_zone()
	if effet == "geant":
		_grandir(1.0)
	if is_instance_valid(_aura):
		_aura.queue_free()
	_aura = null
	if is_instance_valid(_voile):
		_voile.queue_free()
	_voile = null


func _physics_process(delta: float) -> void:
	if _capacite.is_empty():
		return
	_restant -= delta
	if _restant <= 0.0 or not _combat.est_vivant():
		arreter()
		return
	match en_cours():
		"pluie_fleches":
			_tirer_comme_un_fou(delta)
		"pluie_meteores":
			_faire_pleuvoir(delta)


# Le dessin suit l'image affichée, plus fluide que la physique.
func _process(delta: float) -> void:
	_depuis_dessin += delta
	if en_cours() == "pluie_fleches":
		_dessiner_le_cone()
	elif en_cours() == "pluie_meteores":
		if _place_a_la_camera():
			_ecart = glisser(_ecart, ecart_vise(), delta)
			_place = Vector2(minf(_place.x, _ecart.length()), maxf(_place.y, _ecart.length()))
		_dessiner_le_cercle()


# --- Géant --------------------------------------------------------------------

func _grandir(taille: float) -> void:
	var chevalier := _joueur.get_node("Knight") as Node3D
	if _croissance != null:
		_croissance.kill()
	_croissance = chevalier.create_tween().set_parallel()
	_croissance.tween_property(chevalier, "scale", Vector3.ONE * taille, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _joueur.has_node("CameraPivot"):
		_croissance.tween_method(_ecarter_la_camera, _camera_ecartee,
			Vector2(RECUL_CAMERA, HAUSSE_CAMERA) if taille > 1.0 else Vector2.ZERO, 0.35)


# Seul l'écart depuis l'image d'avant est ajouté : le vol et la molette règlent le
# même bras au même moment, et une croissance interrompue ne doit que ce qu'elle a pris.
func _ecarter_la_camera(ecart: Vector2) -> void:
	var camera := _joueur.get_node("CameraPivot") as Node3D
	camera.spring_arm.spring_length += ecart.x - _camera_ecartee.x
	camera.recul_ajoute += ecart.x - _camera_ecartee.x
	camera.position.y += ecart.y - _camera_ecartee.y
	_camera_ecartee = ecart


# --- Pluie de flèches ----------------------------------------------------------

func _tirer_comme_un_fou(delta: float) -> void:
	# Étourdi, ou emporté là où l'on n'attaque pas : le temps passe, rien ne part.
	if Etourdissement.est_etourdi(_joueur) or _combat._vol_interdit(_capacite):
		_combat.regard_tenu = Vector3.ZERO
		return
	var direction: Vector3 = _pouvoirs.direction_de_coup()
	_combat.regard_tenu = direction
	_salve -= delta
	if _salve <= 0.0:
		_une_fleche(direction)


func _une_fleche(direction: Vector3) -> void:
	var vises: Array = _dans_le_cone(direction)
	# Une flèche par ennemi visé et par salve : plus la foule est dense, plus ça tire.
	var nombre := clampi(vises.size(), 3, int(_capacite["nombre"]))
	var salve: float = _valeur("cadence_arc", 1.0) * float(_capacite["salve_s"]) / float(_capacite["facteur_cadence"])
	_salve += salve / nombre
	var cible: Node3D = null if vises.is_empty() else vises[_rang % vises.size()]
	_rang += 1
	_decocher(direction, cible)
	_geste_de_tir()


func _geste_de_tir() -> void:
	if _rang % 2 == 1 and not _combat.bouclier_leve():  # en garde, elles partent sans le geste
		var arme: Dictionary = Catalogue.obtenir_objet(_donnees.personnage.equipement.obtenir("arme"))
		_combat._jouer(arme.get("tenue", {}).get("tir", _capacite["animation"]), 0.3)


func _dans_le_cone(direction: Vector3) -> Array:
	var vises: Array = _pouvoirs.ennemis_devant(direction, _capacite["portee"], _capacite["demi_angle"], 8.0)
	vises = vises.filter(func(e: Node3D) -> bool: return _combat._en_vue(e))
	vises.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _combat._distance(a) < _combat._distance(b))
	return vises.slice(0, int(_capacite["nombre"]))


func _decocher(direction: Vector3, cible: Node3D) -> void:
	if cible == null:
		var ecart := deg_to_rad(float(_capacite["demi_angle"]))
		direction = direction.rotated(Vector3.UP, randf_range(-ecart, ecart))
	_pouvoirs.tirer_une_fleche(_capacite, direction, cible)


func _dessiner_le_cone() -> void:
	var direction: Vector3 = _pouvoirs.direction_de_coup()
	_poser_l_ancre(_point_affiche())
	if _zone_suit(atan2(direction.x, direction.z)):
		return
	var portee_cone := float(_capacite["portee"])
	var demi_angle := float(_capacite["demi_angle"])
	_effacer_la_zone()
	_garder(EffetsDanger.cone(_ancre, direction, portee_cone, demi_angle, _couleur_zone))
	var bord := PackedVector3Array([_ancre.global_position])
	for i in 9:
		bord.append(_ancre.global_position + direction.rotated(Vector3.UP,
			deg_to_rad(lerpf(-demi_angle, demi_angle, i / 8.0))) * portee_cone)
	_garder(EffetsDanger.lisere(_ancre, bord, 0.12, _couleur_bord))
	_noter_le_dessin(atan2(direction.x, direction.z))


# Vrai si la zone déjà dessinée suffit : elle glisse et tourne avec le héros.
func _zone_suit(angle: float) -> bool:
	if _zone.is_empty() or _dessin.is_empty():
		return false
	var glisse: Vector3 = _ancre.global_position - _dessin["point"]
	glisse.y = 0.0  # il saute, elle reste au sol
	var tour := angle_difference(_dessin["angle"], angle)
	# Un mur retient le cercle : le héros peut bouger sans lui, et voir autre chose.
	var pas: Vector3 = _point_affiche() - _dessin["heros"]
	pas.y = 0.0
	if (glisse.length() > 0.02 or pas.length() > 0.02 or absf(tour) > 0.005) and _depuis_dessin >= REDESSIN_S:
		return false
	var pivot := Vector3(_dessin["point"].x, 0.0, _dessin["point"].z)
	var rotation := Basis(Vector3.UP, tour)
	for maillage: Node3D in _zone:
		maillage.global_transform = Transform3D(rotation, pivot + glisse - rotation * pivot)
	return true


func _noter_le_dessin(angle: float) -> void:
	_dessin = {"point": _ancre.global_position, "heros": _point_affiche(), "angle": angle}
	_depuis_dessin = 0.0


# --- Pluie de météores -----------------------------------------------------------

func _faire_pleuvoir(delta: float) -> void:
	_salve -= delta
	if _salve > 0.0:
		return
	_salve += float(_capacite["duree"]) / int(_capacite["nombre"])
	_rang += 1
	var centre := centre_du_cercle(_joueur.global_position)
	var rayon := float(_capacite["rayon"])
	var point := _au_hasard(centre, rayon)
	# En vol de combat, le cercle est à la hauteur du héros, pas au sol.
	if not _combat._en_vol_de_combat():
		point = EffetsDanger._au_sol(_joueur, point, 8.0)
	# Deux sur trois cherchent quelqu'un dans le cercle.
	if _rang % 3 != 0:
		var dedans: Array = _pouvoirs.ennemis_atteignables().filter(func(e: Node3D) -> bool:
			return Explosion.distance_au_corps(centre + Vector3.UP, e) <= rayon and not _cache_par_un_mur(e))
		if not dedans.is_empty():
			point = dedans.pick_random().global_position
	_lacher(point)


# Vrai pour la fiche de Jeanzantest. Celle de l'arbre de talents n'a pas ces réglages, et
# place son cercle elle-même (ultimes_talents.gd).
func _place_a_la_camera() -> bool:
	return _capacite.has("regard_pieds_deg")


## Où le joueur veut le cercle, depuis le héros : du côté où regarde la caméra, de 0 m quand
## elle regarde ses pieds à « distance » quand elle se relève. C'est l'inclinaison du regard
## qui donne les mètres, pas le point du sol au milieu de l'écran : celui-ci ne vient jamais
## sous le héros, et file de 10 à 20 m en moins de 4 degrés. Dos à un mur, la caméra se
## baisse toute seule (camera_rig.gd) : seul compte ce que le joueur a choisi.
## En vol de combat, pencher la caméra en avançant fait plonger : la distance y reste fixe.
func ecart_vise() -> Vector3:
	if _combat._en_vol_de_combat():
		return _pouvoirs.direction_de_coup() * float(_capacite["distance_en_vol"])
	var regard: float = _joueur.camera_rig.pitch_pivot.rotation.x + _joueur.camera_rig.levee()
	var part := inverse_lerp(float(_capacite["regard_pieds_deg"]), float(_capacite["regard_loin_deg"]), rad_to_deg(regard))
	return _pouvoirs.direction_de_coup() * float(_capacite["distance"]) * clampf(part, 0.0, 1.0)


## [param ecart] s'approche de [param but] sans à-coup, pareil quel que soit le nombre
## d'images par seconde, et jamais plus vite que « cercle_m_s ».
func glisser(ecart: Vector3, but: Vector3, delta: float) -> Vector3:
	var pas := ecart.distance_to(but) * (1.0 - exp(-delta / float(_capacite["cercle_glisse_s"])))
	return ecart.move_toward(but, minf(pas, float(_capacite["cercle_m_s"]) * delta))


## Un mur plus proche que le cercle l'arrête à son pied, sauf si « murs_arretent » est faux.
func centre_du_cercle(depuis: Vector3) -> Vector3:
	var distance := _ecart.length()
	var direction := _ecart.normalized()
	return depuis + direction * clampf(_mur_vers(depuis, direction, distance + RECUL_CENTRE) - RECUL_CENTRE, 0.0, distance)


# Un point du cercle, du côté du héros s'il y a un mur.
func _au_hasard(centre: Vector3, rayon: float) -> Vector3:
	for essai in 20:
		var hasard := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * rayon
		var point := centre + Vector3(hasard.x, 0.0, hasard.y)
		var vers := _a_plat(point - _joueur.global_position)
		if _mur_vers(_joueur.global_position, vers.normalized(), vers.length()) == INF:
			return point
	return centre


func _cache_par_un_mur(ennemi: Node3D) -> bool:
	var vers := _a_plat(ennemi.global_position - _joueur.global_position)
	return _mur_vers(_joueur.global_position, vers.normalized(), _combat._distance(ennemi)) < INF


static func _a_plat(vecteur: Vector3) -> Vector3:
	return Vector3(vecteur.x, 0.0, vecteur.z)


# À combien de mètres un mur barre le passage, INF s'il n'y en a aucun avant
# [param distance]. En vol de combat, ou avec « murs_arretent » à faux, rien n'arrête les
# météores : ils tombent du ciel.
func _mur_vers(depuis: Vector3, direction: Vector3, distance: float) -> float:
	if _combat._en_vol_de_combat() or not _capacite.get("murs_arretent", true):
		return INF
	var haut := depuis + Vector3.UP * HAUTEUR_MUR
	var fait := 0.0
	while fait < distance:
		var touche := _toucher_le_decor(haut + direction * fait, haut + direction * distance)
		if touche.is_empty():
			return INF
		fait = haut.distance_to(touche.position)
		var face: Vector3 = touche.normal
		var cote := face.cross(Vector3.UP).normalized() * DEMI_TRONC
		var large := absf(face.y) < 0.5 and (_continue(touche, cote) or _continue(touche, -cote))
		if large and _continue(touche, Vector3.UP):
			return fait
		if large or face.y >= 0.5:  # une marche ou une pente : le regard monte avec le sol
			var bord: Vector3 = touche.position + direction * 0.1
			var dessus := _toucher_le_decor(bord + Vector3.UP * HAUTEUR_MUR, bord + Vector3.DOWN * 0.1)
			if not dessus.is_empty():
				haut.y = dessus.position.y + HAUTEUR_MUR
		fait += 0.05
	return INF


# La surface touchée est-elle encore là, un peu plus loin sur le côté ou plus haut ?
func _continue(touche: Dictionary, ecart: Vector3) -> bool:
	var point: Vector3 = touche.position + ecart
	return not _toucher_le_decor(point + touche.normal * 0.3, point - touche.normal * 0.6).is_empty()


func _toucher_le_decor(depuis: Vector3, vers: Vector3) -> Dictionary:
	return _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(depuis, vers, Calques.DECOR, [_joueur.get_rid()]))


# [param but] : où il tombe, au sol ou en l'air (le dragon en vol).
func _lacher(but: Vector3) -> void:
	var monde := _joueur.get_parent() as Node3D
	var meteore := Node3D.new()
	meteore.name = "Meteore"
	meteore.add_to_group("projectiles_joueur")
	var effet: String = _capacite["effet_visuel"]
	var boule := MeshInstance3D.new()
	var roche := SphereMesh.new()
	roche.radius = 0.7
	roche.height = 1.4
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.25, 0.1, 0.06)
	matiere.emission_enabled = true
	matiere.emission = Color(1.0, 0.35, 0.05)
	matiere.emission_energy_multiplier = 0.7
	roche.material = matiere
	boule.mesh = roche
	meteore.add_child(boule)
	var feu := (load(effet) as PackedScene).instantiate() as Node3D
	feu.scale = Vector3.ONE * 1.3
	feu.position = Vector3(0.0, 0.7, 0.0)  # la traîne, au-dessus de la roche
	meteore.add_child(feu)
	meteore.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	meteore.position = but + Vector3(randf_range(-4.0, 4.0), HAUTEUR_CHUTE, randf_range(-4.0, 4.0))
	monde.add_child(meteore)
	var rayon := _valeur("rayon_magie", _capacite["rayon_explosion"])
	var force: int = _pouvoirs.degats(int(_capacite["degats"]), _capacite)
	var contre := Styles.contre(_donnees)
	var sort: String = _capacite["id"]
	var chute := meteore.create_tween()
	chute.tween_property(meteore, "position", but, DUREE_CHUTE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_callback(func() -> void:
		meteore.get_node("/root/Debug").annoncer_coup(sort)
		# Avant les blessures : leurs bruits prendraient toute la place (« sons_par_image »).
		var sons := meteore.get_node_or_null("/root/Sons")
		if sons != null:
			sons.jouer("boule_de_feu_impact", but)
		Explosion.declencher(monde, but + Vector3.UP * 0.8, rayon, force, "ennemis", null, effet, contre)
		meteore.queue_free())


func _dessiner_le_cercle() -> void:
	var rayon := float(_capacite["rayon"])
	_poser_l_ancre(centre_du_cercle(_point_affiche()))
	if not _combat._en_vol_de_combat() and _zone_suit(0.0):
		return
	_effacer_la_zone()
	if _combat._en_vol_de_combat():
		# En l'air, aucun sol à épouser : à plat, là où les météores éclatent.
		var disque := CylinderMesh.new()
		disque.top_radius = rayon
		disque.bottom_radius = rayon
		disque.height = 0.02
		_poser_a_plat(disque, _couleur_zone)
		var anneau := TorusMesh.new()
		anneau.inner_radius = rayon - 0.1
		anneau.outer_radius = rayon + 0.1
		_poser_a_plat(anneau, _couleur_bord)
		return
	var bord := PackedVector3Array()
	if not _capacite.get("murs_arretent", true):
		_dessiner_sous_les_murs(rayon)
		_noter_le_dessin(0.0)
		return
	var lignes := _cercle_coupe(_ancre.global_position, rayon)
	if lignes.is_empty():
		_garder(EffetsDanger.disque(_ancre, rayon, _couleur_zone, 8.0))
		for i in 32:
			bord.append(_ancre.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 32.0) * rayon)
	else:
		for ligne in lignes:
			bord.append(ligne[-1])
		for i in range(lignes.size() - 1, -1, -1):
			bord.append(lignes[i][0])
		_garder(EffetsDanger._maillage(_ancre, lignes, _couleur_zone, 8.0))
	_garder(EffetsDanger.lisere(_ancre, bord, 0.18, _couleur_bord, 8.0))
	_noter_le_dessin(0.0)


# Le cercle entier, des deux côtés d'un mur. Il passe dessous : sinon il y grimperait en pointes.
func _dessiner_sous_les_murs(rayon: float) -> void:
	var centre := _ancre.global_position
	var lignes: Array[PackedVector3Array] = []
	var bord := PackedVector3Array()
	for i in TRANCHES + 1:
		var rayon_i := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / TRANCHES) * rayon
		var ligne := PackedVector3Array()
		for k in 5:
			ligne.append(_au_pied(centre + rayon_i * k / 4.0))
		lignes.append(ligne)
		if i < TRANCHES:
			bord.append(ligne[-1])
	_garder(EffetsDanger._maillage(_ancre, lignes, _couleur_zone, HAUTEUR_MUR))
	_garder(EffetsDanger.lisere(_ancre, bord, 0.18, _couleur_bord, HAUTEUR_MUR))


# Le sol à cet endroit. Sous un mur ou un rocher, celui qui les porte ; sur une colline, son flanc.
func _au_pied(point: Vector3) -> Vector3:
	var dessus := EffetsDanger._au_sol(_joueur, point, 8.0)
	if dessus.y - point.y < HAUTEUR_MUR:
		return dessus
	var dessous := _toucher_le_decor(point + Vector3.UP * HAUTEUR_MUR, point + Vector3.DOWN * 7.0)
	return dessus if dessous.is_empty() else dessous.position


# Ce que le héros voit du cercle, en lignes qui partent de lui et que les murs
# raccourcissent. Vide si aucun mur ne le coupe.
func _cercle_coupe(centre: Vector3, rayon: float) -> Array[PackedVector3Array]:
	var heros := _point_affiche()
	var vers := _a_plat(centre - heros)
	var dedans := vers.length() < rayon
	var ouverture := PI if dedans else asin(rayon / vers.length())
	var axe := vers.normalized() if vers.length() > 0.01 else Vector3.FORWARD
	var lignes: Array[PackedVector3Array] = []
	var coupe := false
	for i in TRANCHES + 1:
		var direction := axe.rotated(Vector3.UP, lerpf(-ouverture, ouverture, float(i) / TRANCHES))
		var milieu := vers.dot(direction)
		var corde := sqrt(maxf(rayon * rayon - vers.length_squared() + milieu * milieu, 0.0))
		var debut := 0.0 if dedans else milieu - corde
		var fin := milieu + corde
		var mur := _mur_vers(heros, direction, fin)
		if mur < INF:
			coupe = true
			fin = maxf(mur - RECUL_DESSIN, debut)
		var ligne := PackedVector3Array()
		var pas := maxi(ceili((fin - debut) / 2.0), 1)
		for k in pas + 1:
			ligne.append(heros + direction * lerpf(debut, fin, float(k) / pas))
		lignes.append(ligne)
	if not coupe:
		lignes.clear()
	return lignes


func _rougir_le_ciel() -> void:
	_voile = CanvasLayer.new()
	_voile.name = "CielRouge"
	_voile.layer = 0  # sur le monde, sous l'interface
	var teinte := ColorRect.new()
	teinte.color = Color(0.9, 0.12, 0.02, 0.0)
	teinte.set_anchors_preset(Control.PRESET_FULL_RECT)
	teinte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.add_child(teinte)
	add_child(_voile)
	teinte.create_tween().tween_property(teinte, "color:a", 0.16, 0.4)


# --- Zones et lueurs ------------------------------------------------------------

func _point_affiche() -> Vector3:
	return _joueur.get_global_transform_interpolated().origin


func _poser_l_ancre(point: Vector3) -> void:
	if not is_instance_valid(_ancre):
		_ancre = Node3D.new()
		_ancre.name = "AncreUltime"
		_ancre.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_joueur.get_parent().add_child(_ancre)
	_ancre.global_position = point


func _poser_a_plat(forme: Mesh, couleur: Color) -> void:
	var maillage := MeshInstance3D.new()
	maillage.mesh = forme
	maillage.material_override = EffetsDanger._matiere(couleur)
	maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ancre.add_child(maillage)
	_garder(maillage)


func _garder(maillage: Node3D) -> void:
	# Pas une menace : rien ne doit croire que cette zone vise le joueur.
	if maillage.is_in_group("annonce_sol"):
		maillage.remove_from_group("annonce_sol")
	maillage.name = "ZoneUltime"
	_zone.append(maillage)


func _effacer_la_zone() -> void:
	for maillage in _zone:
		if is_instance_valid(maillage):
			maillage.free()
	_zone = []
	_dessin = {}


func _allumer_l_aura(couleur: Color, rayon: float) -> void:
	_aura = Node3D.new()
	_aura.name = "AuraUltime"
	var lumiere := OmniLight3D.new()
	lumiere.light_color = couleur
	lumiere.light_energy = 3.0
	lumiere.omni_range = 7.0
	lumiere.position = Vector3(0.0, 1.6, 0.0)
	_aura.add_child(lumiere)
	var eclat := BoxMesh.new()
	eclat.size = Vector3.ONE * 0.1
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	eclat.material = matiere
	var braises := CPUParticles3D.new()
	braises.mesh = eclat
	braises.amount = 40
	braises.lifetime = 0.8
	braises.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	braises.emission_sphere_radius = rayon * 0.5
	braises.direction = Vector3.UP
	braises.spread = 15.0
	braises.gravity = Vector3(0.0, 2.0, 0.0)
	braises.initial_velocity_min = 1.0
	braises.initial_velocity_max = 3.0
	braises.scale_amount_min = 0.4
	braises.position = Vector3(0.0, 0.6, 0.0)
	_aura.add_child(braises)
	_joueur.add_child(_aura)


func _exit_tree() -> void:
	if is_instance_valid(_ancre):
		_ancre.queue_free()


func _valeur(nom: String, base: float) -> float:
	return Styles.valeur(_donnees, nom, base)
