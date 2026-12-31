extends Node3D
## =============================================================================
## cour_de_garm.gd — La ville antique de Garm sous la neige : sa grande plateforme, six fûts,
## un anneau
## =============================================================================
## La plateforme fait 92 m sur 76 (ville_antique.gd) ; l'anneau est au milieu, les six fûts de
## colonne où sa chaîne s'enroule autour, à « futs.rayon_m » de lui (garm.json). Le combat est
## celui de combat_de_garm.gd. « glisse » : de la glace partout, pour les tests (sol_glissant.gd).
##     recommencer()     Garm neuf, les six fûts debout
##     retenir()         le combat commence, le portail de retour s'éteint, jusqu'à liberer()

const CombatDeGarm := preload("res://scripts/mondes/garm/combat_de_garm.gd")
const VilleAntique := preload("res://scripts/mondes/garm/ville_antique.gd")
const Fut := preload("res://scripts/mondes/garm/fut_de_garm.gd")
const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const REGLAGES := "res://scripts/bdd/data/garm.json"
const NOMBRE := 6

var combat: CombatDeGarm
var nom_du_but := "Garm"
var glisse := 1.0
var ville: Node3D

var _retient := false
var _regles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))


func _ready() -> void:
	add_to_group(SolGlissant.GROUPE)
	ville = VilleAntique.new()
	ville.name = "Ville"
	add_child(ville)
	_eclairer()
	_faire_neiger()
	_poser_les_reperes()
	_forger_l_anneau()
	recommencer()
	get_node("/root/Debug").noter("garm", "sa ville : plateforme %d m sur %d, anneau au milieu, %d fûts à %.0f m (aucun sur %.0f° côté arrivée), cour de %.0f m, chaîne de %.0f m, garrot %.1f m" % [
		roundi(VilleAntique.DEMI.x * 2.0), roundi(VilleAntique.DEMI.y * 2.0), NOMBRE, float(_regles["futs"]["rayon_m"]), float(_regles["futs"]["trou_deg"]),
		float(_regles["cour_m"]), float(_regles["chaine_m"]), float(_regles["garrot_m"])])


func recommencer() -> void:
	if combat != null:
		combat.sortir(null)
		combat.free()
	liberer()
	var pierres := []
	for i in NOMBRE:
		var repere := get_node("Pierre%d" % (i + 1))
		for tombee in repere.get_children():
			tombee.free()
		var fut := Fut.new()
		fut.rayon_m = float(_regles["pierre_m"])
		fut.haut_m = float(_regles["futs"]["haut_m"][i % _regles["futs"]["haut_m"].size()])
		fut.modele = i
		fut.neige = ville.neige
		repere.add_child(fut)
		pierres.append(fut)
	combat = CombatDeGarm.new()
	add_child(combat)
	combat.installer(self, $Anneau, $Boss, pierres)


func glisse_a(_point: Vector3) -> float:
	return glisse


func sortir(heros: Node3D) -> void:
	combat.sortir(heros)


## Le combat commence : on ne repart plus.
func retenir() -> void:
	_retient = true


func liberer() -> void:
	_retient = false


func retour_permis() -> bool:
	return not _retient


# Les six fûts, en cercle autour de l'anneau, aucun entre l'arrivée et lui.
func _poser_les_reperes() -> void:
	var rayon := float(_regles["futs"]["rayon_m"])
	var trou := deg_to_rad(float(_regles["futs"]["trou_deg"]))  # l'arrivée est vers +Z
	for i in NOMBRE:
		var repere := Marker3D.new()
		repere.name = "Pierre%d" % (i + 1)
		var angle := PI / 2.0 + trou / 2.0 + i * (TAU - trou) / (NOMBRE - 1)
		repere.position = Vector3(cos(angle), 0.0, sin(angle)) * rayon
		add_child(repere)


# Un soleil bas et froid, et le ciel qui éclaire le reste.
func _eclairer() -> void:
	var soleil := DirectionalLight3D.new()
	soleil.name = "Soleil"
	soleil.light_color = Color(1.0, 0.86, 0.7)
	soleil.light_energy = 1.25
	soleil.shadow_enabled = true
	soleil.directional_shadow_max_distance = 190.0
	soleil.shadow_blur = 1.4
	add_child(soleil)
	soleil.look_at_from_position(Vector3(-62, 24, 30), Vector3.ZERO)
	var ciel := DirectionalLight3D.new()
	ciel.name = "Ciel"
	ciel.light_color = Color(0.62, 0.74, 1.0)
	ciel.light_energy = 0.8
	ciel.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(ciel)
	ciel.look_at_from_position(Vector3(50, 34, -60), Vector3.ZERO)


# La neige qui tombe sur la plateforme.
func _faire_neiger() -> void:
	var flocons := GPUParticles3D.new()
	flocons.name = "Neige"
	flocons.amount = 3000
	flocons.lifetime = 9.0
	flocons.preprocess = 9.0
	flocons.visibility_aabb = AABB(Vector3(-70, -45, -60), Vector3(140, 60, 120))
	flocons.position = Vector3(0, 40, 0)
	flocons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var chute := ParticleProcessMaterial.new()
	chute.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	chute.emission_box_extents = Vector3(70, 2, 60)
	chute.direction = Vector3(0.2, -1, 0.1)
	chute.spread = 12.0
	chute.initial_velocity_min = 3.0
	chute.initial_velocity_max = 5.0
	chute.gravity = Vector3(0, -0.6, 0)
	chute.turbulence_enabled = true
	chute.turbulence_noise_strength = 0.6
	flocons.process_material = chute
	var carre := QuadMesh.new()
	carre.size = Vector2(0.13, 0.13)
	var blanc := StandardMaterial3D.new()
	blanc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blanc.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	blanc.albedo_color = Color(0.95, 0.97, 1, 0.75)
	blanc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1, 0.5)
	rond.gradient = Gradient.new()
	rond.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	blanc.albedo_texture = rond
	carre.material = blanc
	flocons.draw_pass_1 = carre
	add_child(flocons)


# L'anneau scellé dans la dalle, d'où sort la chaîne, cerclé de fer.
func _forger_l_anneau() -> void:
	var taille := float(_regles["anneau_m"])
	var cercle := MeshInstance3D.new()
	var tour := TorusMesh.new()
	tour.inner_radius = 0.5 * taille
	tour.outer_radius = 0.68 * taille
	tour.material = Matieres.metal("fer")
	cercle.mesh = tour
	cercle.position.y = 0.08
	$Anneau.add_child(cercle)
	var trou := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 0.56 * taille
	disque.bottom_radius = 0.56 * taille
	disque.height = 0.02
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color.BLACK
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disque.material = noir
	trou.mesh = disque
	trou.position.y = 0.06
	$Anneau.add_child(trou)


## Le repère de la quête (ecran_histoire.gd) : ici, c'est Garm, pas les ruines qu'on a quittées.
func but_de_l_histoire() -> Variant:
	if combat == null or not is_instance_valid(combat.garm):
		return null
	return combat.garm.global_position
