extends Node3D
## =========================================================================
## projectile.gd — Projectile en ligne droite (poignard lancé...)
## =========================================================================
## Créé par combat_joueur.gd (joueur) ou ennemi.gd (tireur), qui remplit les
## variables ci-dessous avec les données de l'attaque. Il s'arrête au premier
## obstacle, blesse celui-ci (ennemi ou joueur), et disparaît au bout de sa
## portée.

## Tir du joueur : décor (couche 1) et ennemis (couche 2).
const MASQUE := 3
## Tir d'un ennemi : décor et joueur (couche 1). Il traverse les ennemis.
const MASQUE_ENNEMI := 1
const Explosion := preload("res://scripts/explosion.gd")

var direction := Vector3.FORWARD
var vitesse := 0.0
var portee := 0.0
var degats := 0
var chemin_modele := ""
var masque := MASQUE
var tireur := RID()  # ne se touche pas lui-même
var chemin_effet := ""  # scène d'effet qui suit le projectile (feu...)
# Rayon nul : pas d'explosion. Le groupe dit quel camp elle blesse.
var rayon_explosion := 0.0
var degats_explosion := 0
var groupe_explosion := "ennemis"

var parcouru := 0.0


func _ready() -> void:
	look_at(global_position + direction,
		Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT)
	if chemin_modele != "":
		var modele := (load(chemin_modele) as PackedScene).instantiate() as Node3D
		modele.rotation.x = -PI / 2.0  # lame du modèle vers +Y -> vers l'avant
		add_child(modele)
	if chemin_effet != "" and ResourceLoader.exists(chemin_effet):
		add_child((load(chemin_effet) as PackedScene).instantiate())
	elif rayon_explosion > 0.0:
		_ajouter_boule()


func _physics_process(delta: float) -> void:
	var pas := minf(vitesse * delta, portee - parcouru)
	var arrivee := global_position + direction * pas
	var requete := PhysicsRayQueryParameters3D.create(
		global_position, arrivee, masque, [tireur])
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	if not touche.is_empty():
		Explosion.blesser(touche.collider, degats)
		if rayon_explosion > 0.0:
			# Un peu en retrait de la surface : le mur touché doit abriter
			# ce qui est derrière lui.
			Explosion.declencher(get_parent(), touche.position + touche.normal * 0.1,
				rayon_explosion, degats_explosion, groupe_explosion, touche.collider,
				chemin_effet)
		queue_free()
		return
	global_position = arrivee
	parcouru += pas
	if parcouru >= portee:
		queue_free()


# Sans scène d'effet : une boule orange et sa traînée de particules.
func _ajouter_boule() -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(1.0, 0.45, 0.05)
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.material = matiere
	var coeur := MeshInstance3D.new()
	coeur.mesh = sphere
	add_child(coeur)
	var eclat := BoxMesh.new()
	eclat.size = Vector3.ONE * 0.12
	eclat.material = matiere
	var trainee := CPUParticles3D.new()
	trainee.mesh = eclat
	trainee.amount = 24
	trainee.lifetime = 0.3
	trainee.local_coords = false
	trainee.spread = 180.0
	trainee.initial_velocity_min = 0.3
	trainee.initial_velocity_max = 0.8
	trainee.scale_amount_min = 0.3
	add_child(trainee)
