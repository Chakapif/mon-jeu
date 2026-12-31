extends Node3D
## =============================================================================
## souffle_chaud.gd — Un souffle chaud du duel contre Vorndrak : on y redécolle à pied
## =============================================================================
## Posé par tornades.gd, sur la terre ferme autour du lac ; il ne bouge pas et ne blesse
## personne. Qui y marche, à pied, est soulevé (« elan » de tornades.json, sous « souffles »)
## et repart en planant, comme au sortir d'une tornade. Une petite colonne d'air chaud,
## orangée qu'on repère de tout le combat, des braises et une lueur au sol.

## [param joueur] vient d'y redécoller.
signal envol(joueur: Node3D)

## Tout tornades.json ; ses réglages à lui sont sous « souffles ».
var reglages: Dictionary
var joueurs: Array = []

var _repos := {}   # joueur -> secondes avant de pouvoir le relancer
var _lueur: OmniLight3D
var _temps := 0.0


func _ready() -> void:
	top_level = true
	var r: Dictionary = reglages["souffles"]
	var couleur := Color(r["couleur"])
	add_child(_air(int(r["particules"]), float(r["hauteur_vue_m"]), float(r["rayon_m"]), couleur))
	add_child(_braises(couleur))
	add_child(_foyer(float(r["rayon_m"]), couleur))
	_lueur = OmniLight3D.new()
	_lueur.light_color = couleur.lightened(0.2)
	_lueur.omni_range = float(r["rayon_m"]) * 5.0
	_lueur.light_energy = 1.2
	_lueur.shadow_enabled = false
	_lueur.position = Vector3.UP * 1.0
	add_child(_lueur)


## Le centre, au sol.
func pied() -> Vector3:
	return global_position


## Vrai si [param point] est dessus, au sol.
func dessus(point: Vector3) -> bool:
	var ecart := point - global_position
	return Vector2(ecart.x, ecart.z).length() <= float(reglages["souffles"]["rayon_m"]) \
		and ecart.y > -1.5 and ecart.y < 3.0


func _physics_process(delta: float) -> void:
	for joueur: Node3D in _repos.keys():
		_repos[joueur] -= delta
		if _repos[joueur] <= 0.0:
			_repos.erase(joueur)
	for joueur: Node3D in joueurs:
		if is_instance_valid(joueur) and not _repos.has(joueur) and _libre(joueur) and dessus(joueur.global_position):
			_soulever(joueur)


func _process(delta: float) -> void:
	_temps += delta
	# Une braise qui respire, jamais un clignotement.
	_lueur.light_energy = 1.0 + 0.35 * sin(_temps * 2.3) + 0.15 * sin(_temps * 5.1)


# À pied, vivant, et pas déjà emporté par autre chose.
func _libre(joueur: Node3D) -> bool:
	var combat := joueur.get_node_or_null("CombatJoueur")
	var vol := joueur.get_node_or_null("VolPlane")
	return joueur.is_physics_processing() and vol != null and not vol.actif() \
		and (combat == null or combat.est_vivant())


func _soulever(joueur: Node3D) -> void:
	var r: Dictionary = reglages["souffles"]
	_repos[joueur] = float(r["reprend_apres_s"])
	joueur.get_node("VolPlane").decoller(reglages["planeur"].merged(r["elan"], true), true, "souffle chaud")
	envol.emit(joueur)


# --- Ce qu'on voit -------------------------------------------------------------------

# L'air chaud qui monte : des taches orangées, pâles, qui s'élargissent et s'effacent.
func _air(nombre: int, hauteur: float, rayon: float, couleur: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var montee := 9.0
	p.amount = maxi(nombre, 1)
	p.lifetime = hauteur / montee
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = rayon * 0.7
	p.direction = Vector3.UP
	p.spread = 6.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = montee * 0.8
	p.initial_velocity_max = montee * 1.2
	p.scale_amount_min = 1.5
	p.scale_amount_max = 2.5
	var largeur := Curve.new()
	largeur.add_point(Vector2(0.0, 0.7))
	largeur.add_point(Vector2(1.0, 2.6))
	p.scale_amount_curve = largeur
	var fondu := Gradient.new()
	fondu.set_color(0, Color(couleur, 0.0))
	fondu.set_color(1, Color(couleur.darkened(0.3), 0.0))
	fondu.add_point(0.1, Color(couleur, 0.35))
	fondu.add_point(0.6, Color(couleur.darkened(0.2), 0.18))
	p.color_ramp = fondu
	p.mesh = _tache(3.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# Quelques braises qui montent plus vite et s'éteignent.
func _braises(couleur: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 2.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.0
	p.direction = Vector3.UP
	p.spread = 15.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 12.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.25
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1.0, 0.75, 0.4, 1.0))
	fondu.set_color(1, Color(couleur, 0.0))
	p.color_ramp = fondu
	var grain := SphereMesh.new()
	grain.radius = 0.5
	grain.height = 1.0
	grain.radial_segments = 4
	grain.rings = 2
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.vertex_color_use_as_albedo = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grain.material = matiere
	p.mesh = grain
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# Le sol fendu d'où il sort : un disque sombre, rougi au cœur.
func _foyer(rayon: float, couleur: Color) -> MeshInstance3D:
	var disque := CylinderMesh.new()
	disque.top_radius = rayon
	disque.bottom_radius = rayon * 1.1
	disque.height = 0.12
	disque.radial_segments = 10
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.12, 0.1, 0.09)
	matiere.roughness = 1.0
	matiere.emission_enabled = true
	matiere.emission = couleur
	matiere.emission_energy_multiplier = 0.6
	disque.material = matiere
	var foyer := MeshInstance3D.new()
	foyer.mesh = disque
	foyer.position = Vector3.UP * 0.05
	foyer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return foyer


func _tache(taille: float) -> QuadMesh:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * taille * 0.5
	var matiere := StandardMaterial3D.new()
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.vertex_color_use_as_albedo = true
	matiere.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var doux := GradientTexture2D.new()
	doux.fill = GradientTexture2D.FILL_RADIAL
	doux.fill_from = Vector2(0.5, 0.5)
	doux.fill_to = Vector2(1.0, 0.5)
	var bord := Gradient.new()
	bord.set_color(0, Color(1, 1, 1, 1))
	bord.set_color(1, Color(1, 1, 1, 0))
	doux.gradient = bord
	matiere.albedo_texture = doux
	carre.material = matiere
	return carre
