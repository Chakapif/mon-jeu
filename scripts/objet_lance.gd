extends Node3D
## =============================================================================
## objet_lance.gd — Un objet lancé en cloche, de la main jusqu'à son arrivée
## =============================================================================
## Il suit point par point le chemin de calculer(), le même que l'aperçu montre :
## il tombe donc exactement où le rond l'annonçait. Il passe au-dessus des
## personnages et s'arrête au premier mur, arbre ou sol. Les sons sont branchés
## par sons_jeu.gd (signal « arrive » et nom « son »), comme pour les projectiles.

const Explosion := preload("res://scripts/explosion.gd")
const PAS := 1.0 / 30.0      # secondes entre deux points du chemin
const DUREE_MAX := 3.0       # au-dessus du vide, il éclate en l'air
const RETRAIT := 0.3         # devant la surface touchée, pour ne pas éclater dedans
const TOURS_PAR_SECONDE := 2.0

signal arrive(point: Vector3)

var chemin := PackedVector3Array()
var son := ""
var chemin_modele := ""
var couleur := Color.WHITE
var _temps := 0.0


## Le chemin en cloche de [param depart] à [param but] ; le dernier point est
## l'arrivée. [param arret] : il éclate au but même en l'air (une cible), au lieu
## de tomber jusqu'au sol.
static func calculer(monde: Node3D, depart: Vector3, but: Vector3, reglages: Dictionary,
		arret := false) -> PackedVector3Array:
	var ecart := but - depart
	var gravite: float = reglages["gravite"]
	var duree := maxf(Vector2(ecart.x, ecart.z).length() / float(reglages["vitesse"]), reglages["duree_min_s"])
	var elan := ecart / duree + Vector3.UP * gravite * duree / 2.0
	var points := PackedVector3Array([depart])
	for i in range(1, ceili(DUREE_MAX / PAS)):
		var t := i * PAS
		if arret:
			t = minf(t, duree)
		var point := depart + elan * t + Vector3.DOWN * gravite * t * t / 2.0
		# Un peu plus loin que le point : posé pile sur le sol, le rayon suivant partirait
		# de sa surface et ne la verrait pas.
		var mur := Explosion.obstacle(monde, points[-1], point + (point - points[-1]) * 0.1)
		if not mur.is_empty():
			points.append(mur.position + mur.normal * RETRAIT)
			break
		points.append(point)
		if arret and t >= duree:
			break
	return points


func _ready() -> void:
	add_to_group("objets_lances")
	if chemin_modele != "" and ResourceLoader.exists(chemin_modele):
		var modele := (load(chemin_modele) as PackedScene).instantiate() as Node3D
		add_child(modele)
		_teinter(modele)
	global_position = chemin[0]
	reset_physics_interpolation()


# Le même modèle sert à plusieurs objets : un voile de couleur les distingue.
func _teinter(modele: Node3D) -> void:
	var voile := StandardMaterial3D.new()
	voile.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	voile.albedo_color = Color(couleur, 0.5)
	for maillage: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maillage.material_overlay = voile


func _physics_process(delta: float) -> void:
	_temps += delta
	var rang := floori(_temps / PAS)
	if rang >= chemin.size() - 1:
		global_position = chemin[-1]
		arrive.emit(chemin[-1])
		queue_free()
		return
	global_position = chemin[rang].lerp(chemin[rang + 1], _temps / PAS - rang)
	rotate_x(TAU * TOURS_PAR_SECONDE * delta)
