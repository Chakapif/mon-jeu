extends RefCounted
## =========================================================================
## effets_sorts.gd — Ce qu'on voit d'un éclair et d'une explosion
## =========================================================================
## Purement visuel et très bref : aucun dégât ici (voir explosion.gd).
## Système « beaux_sorts » actif (carte d'essai) : tout passe par
## scripts/beaux_sorts/beaux_sorts.gd, et rien d'ici ne se dessine.

const DUREE_ECLAIR := 0.25
const DUREE_EXPLOSION := 0.35
const SEGMENTS_ECLAIR := 7
const COULEUR_ECLAIR := Color(0.55, 0.8, 1.0)
const COULEUR_EXPLOSION := Color(1.0, 0.5, 0.1, 0.7)


## La foudre qui tue : elle tombe du ciel sur [param cible], posée en [param ici].
static func foudre_du_ciel(monde: Node3D, ici: Vector3, cible: Node3D) -> void:
	var beaux := beaux_sorts(monde)
	if beaux != null:
		beaux.foudroyer(monde, ici, cible)
	else:
		eclair(monde, ici + Vector3.UP * 25.0, ici)


## Éclair en zigzag de [param depart] à [param arrivee], avec l'effet de la
## capacité ([param chemin_effet]) au point d'impact. [param cible] : qui est touché.
## Sans [param chemin_effet], c'est un éclair d'orage : ciel, portail, sorcier, boss.
## [param camp] : ses couleurs avec « beaux_sorts », « joueur » (bleu) ou « ennemi » (violet).
static func eclair(monde: Node3D, depart: Vector3, arrivee: Vector3, chemin_effet := "",
		cible: Node3D = null, camp := "joueur") -> void:
	var beaux := beaux_sorts(monde)
	if beaux != null:  # l'ancien dessin ne revient jamais là où il est remplacé
		beaux.eclair(monde, depart, arrivee, chemin_effet, cible, camp)
		return
	var racine := _racine(monde, "Eclair", DUREE_ECLAIR)
	var matiere := _matiere(COULEUR_ECLAIR)
	var avant := depart
	for i in range(1, SEGMENTS_ECLAIR + 1):
		var point := depart.lerp(arrivee, float(i) / SEGMENTS_ECLAIR)
		if i < SEGMENTS_ECLAIR:
			point += Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		var segment := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = Vector3(0.09, 0.09, avant.distance_to(point))
		boite.material = matiere
		segment.mesh = boite
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		racine.add_child(segment)
		segment.look_at_from_position((avant + point) / 2.0, point,
			Vector3.UP if absf((point - avant).normalized().y) < 0.99 else Vector3.RIGHT)
		avant = point
	_eclats(racine, arrivee, COULEUR_ECLAIR)
	_poser_effet(racine, arrivee, chemin_effet, 1.5)


## Boule qui enfle jusqu'au rayon des dégâts, puis disparaît. [param camp] :
## "joueur" ou "ennemi", celui qui l'a lancée.
static func explosion(monde: Node3D, centre: Vector3, rayon: float, chemin_effet := "",
		camp := "joueur") -> void:
	var beaux := beaux_sorts(monde)
	if beaux != null:
		beaux.explosion(monde, centre, rayon, chemin_effet, camp)
		return
	var racine := _racine(monde, "Explosion", DUREE_EXPLOSION)
	var matiere := _matiere(COULEUR_EXPLOSION)
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 2.0
	sphere.material = matiere
	var boule := MeshInstance3D.new()
	boule.mesh = sphere
	boule.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(boule)
	boule.global_position = centre
	boule.scale = Vector3.ONE * 0.2
	var animation := racine.create_tween().set_parallel()
	animation.tween_property(boule, "scale", Vector3.ONE, DUREE_EXPLOSION)
	animation.tween_property(matiere, "albedo_color:a", 0.0, DUREE_EXPLOSION)
	_eclats(racine, centre, Color(COULEUR_EXPLOSION, 1.0))
	_poser_effet(racine, centre, chemin_effet, rayon)  # à la taille de la zone


## Les effets réalistes de cette carte, ou null (système « beaux_sorts » coupé).
static func beaux_sorts(monde: Node) -> Node:
	return monde.get_tree().get_first_node_in_group("beaux_sorts")


## Une gerbe d'étincelles. [param genre], avec « beaux_sorts » : « foudre », un arc qui
## claque, ou « metal », un coup arrêté par un bouclier.
static func etincelle(monde: Node3D, point: Vector3, genre := "foudre") -> void:
	var beaux := beaux_sorts(monde)
	if beaux != null:
		beaux.etincelle(monde, point, genre)
		return
	_eclats(_racine(monde, "Etincelle", 0.35), point, Color(1.0, 0.85, 0.4))


# Nœud posé à l'origine du monde, qui s'efface tout seul.
static func _racine(monde: Node3D, nom: String, duree: float) -> Node3D:
	var racine := Node3D.new()
	racine.name = nom
	racine.add_to_group("effets_sorts")
	monde.add_child(racine, true)
	monde.get_tree().create_timer(duree, false, true).timeout.connect(racine.queue_free)
	return racine


static func _eclats(racine: Node3D, point: Vector3, couleur: Color) -> void:
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE * 0.14
	boite.material = _matiere(couleur)
	var particules := CPUParticles3D.new()
	particules.mesh = boite
	particules.one_shot = true
	particules.explosiveness = 1.0
	particules.amount = 30
	particules.lifetime = 0.3
	particules.spread = 180.0
	particules.initial_velocity_min = 3.0
	particules.initial_velocity_max = 7.0
	particules.scale_amount_min = 0.3
	racine.add_child(particules)
	particules.global_position = point
	particules.emitting = true


static func _matiere(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = couleur
	return matiere


static func _poser_effet(racine: Node3D, point: Vector3, chemin: String, taille: float) -> void:
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	var effet := (load(chemin) as PackedScene).instantiate() as Node3D
	racine.add_child(effet)
	effet.global_position = point
	effet.scale = Vector3.ONE * taille
