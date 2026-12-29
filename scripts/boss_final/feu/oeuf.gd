extends Node3D
## =============================================================================
## oeuf.gd — L'œuf du Phénix, posé sur la lave : trois coups le brisent
## =============================================================================
## Peu importe l'arme : chaque coup compte pour un. « vrai » : seul le vrai a un
## reflet. Il peut dériver ; une boucle fermée autour de lui l'arrête.
##
## Deux lignes de flammes tournent autour de lui comme les aiguilles d'une montre : on
## reste entre les deux, ou on les traverse au dash. Elles poussent d'abord, sans brûler.

signal brise
## Un coup sur un faux : il éclate.
signal faux_frappe

const Cible := preload("res://scripts/boss_final/feu/cible_feu.gd")
const Flammes := preload("res://scripts/boss_final/feu/flammes.gd")

var vrai := true
var derive := 0.0
var direction := Vector2.RIGHT
var cible: Cible

var _coquille: StandardMaterial3D
var _flammes: Dictionary
var _tourniquet: Node3D
var _feux: Array[ShaderMaterial] = []
var _age := 0.0
static var _veines: NoiseTexture2D  # les mêmes pour tous les œufs


func preparer(fiche: Dictionary, couleur: Color, est_vrai: bool, vitesse: float) -> void:
	vrai = est_vrai
	derive = vitesse
	var rayon := float(fiche["rayon_m"])
	_coquille = StandardMaterial3D.new()
	# Une coquille sombre, parcourue de veines de braise : chaque coup les ravive.
	_coquille.albedo_color = couleur.darkened(0.7)
	_coquille.emission_enabled = true
	_coquille.emission = couleur
	_coquille.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_coquille.emission_texture = _les_veines()
	_coquille.emission_energy_multiplier = 1.4
	var forme := SphereMesh.new()
	forme.radius = rayon
	forme.height = rayon * 2.7
	forme.material = _coquille
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.position.y = rayon * 1.2
	add_child(visuel)
	if vrai:
		var tache := CylinderMesh.new()
		tache.top_radius = rayon * 1.5
		tache.bottom_radius = rayon * 1.5
		tache.height = 0.02
		var clair := StandardMaterial3D.new()
		clair.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		clair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		clair.albedo_color = Color(1.0, 0.95, 0.75, 0.6)
		tache.material = clair
		var reflet := MeshInstance3D.new()
		reflet.mesh = tache
		reflet.position = Vector3(0.0, 0.05, rayon * 1.6)
		reflet.scale.z = 1.6
		add_child(reflet)
	_flammes = fiche["flammes"]
	_tourniquet = Node3D.new()
	_tourniquet.rotation.y = randf() * TAU
	add_child(_tourniquet)
	for cote in 2:
		var ligne := Node3D.new()
		ligne.rotation.y = cote * PI
		_tourniquet.add_child(ligne)
		_feux.append(Flammes.ligne(ligne, float(_flammes["de_m"]), float(_flammes["a_m"]),
			float(_flammes["hauteur_m"]), float(_flammes["epaisseur_m"]), Color(_flammes["couleur"])).matiere)
		_feux[cote].set_shader_parameter("force", 0.0)
	cible = Cible.new({"nom": "Œuf", "niveau": 1, "points_de_vie": int(fiche["coups"]), "rayon_corps": rayon})
	cible.par_coup = true
	cible.touchable = true
	add_child(cible)
	cible.global_position = global_position
	cible.blesse.connect(_sur_coup)
	cible.mort.connect(func() -> void: brise.emit())


static func _les_veines() -> NoiseTexture2D:
	if _veines == null:
		var bruit := FastNoiseLite.new()
		bruit.noise_type = FastNoiseLite.TYPE_CELLULAR
		bruit.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		bruit.frequency = 0.025
		var teinte := Gradient.new()  # clair au bord des cellules, éteint au milieu
		teinte.set_color(0, Color.WHITE)
		teinte.set_offset(1, 0.3)
		teinte.set_color(1, Color(0.06, 0.06, 0.06))
		_veines = NoiseTexture2D.new()
		_veines.width = 256
		_veines.height = 128
		_veines.seamless = true
		_veines.noise = bruit
		_veines.color_ramp = teinte
	return _veines


func a_plat() -> Vector2:
	return Vector2(position.x, position.z)


## [param rayon] : jusqu'où il peut dériver.
func avancer(delta: float, rayon: float) -> void:
	if derive > 0.0:
		var ici := a_plat() + direction * derive * delta
		if ici.length() > rayon:
			direction = -ici.normalized().rotated(randf_range(-0.8, 0.8))
			ici = ici.limit_length(rayon)
		position = Vector3(ici.x, sin(Time.get_ticks_msec() * 0.003) * 0.15, ici.y)
	cible.global_position = global_position
	_age += delta
	_tourniquet.rotation.y += float(_flammes["rad_par_s"]) * delta
	for feu in _feux:
		feu.set_shader_parameter("force", clampf(_age / float(_flammes["pousse_s"]), 0.1, 1.0))


## Ce point (x, z du lac) est-il dans une des deux lignes de flammes ?
func brule(ici: Vector2) -> bool:
	if _age < float(_flammes["pousse_s"]):
		return false
	var p := ici - a_plat()
	var bout := aiguille()
	return absf(p.dot(bout)) >= float(_flammes["de_m"]) and absf(p.dot(bout)) <= float(_flammes["a_m"]) \
		and absf(p.cross(bout)) <= float(_flammes["epaisseur_m"]) / 2.0


## La direction d'une des deux lignes ; l'autre est à l'opposé.
func aiguille() -> Vector2:
	return Vector2(sin(_tourniquet.rotation.y), cos(_tourniquet.rotation.y))


func _sur_coup(_degats: int) -> void:
	_coquille.emission_energy_multiplier += 1.2
	if not vrai:
		cible.touchable = false
		faux_frappe.emit()
