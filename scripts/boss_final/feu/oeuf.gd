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
const COQUILLE := preload("res://scripts/boss_final/feu/coquille.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const REFLET := preload("res://scripts/boss_final/feu/reflet_de_braise.gdshader")

var vrai := true
var derive := 0.0
var direction := Vector2.RIGHT
var cible: Cible

var _coquille: ShaderMaterial
var _braise := 1.0  # chaque coup l'avive
var _flammes: Dictionary
var _tourniquet: Node3D
var _feux: Array[ShaderMaterial] = []
var _age := 0.0


func preparer(fiche: Dictionary, couleur: Color, est_vrai: bool, vitesse: float) -> void:
	vrai = est_vrai
	derive = vitesse
	var rayon := float(fiche["rayon_m"])
	_coquille = ShaderMaterial.new()
	_coquille.shader = COQUILLE
	_coquille.set_shader_parameter("bruit", BRUIT)
	_coquille.set_shader_parameter("couleur", couleur)
	_coquille.set_shader_parameter("rayon", rayon)
	var forme := SphereMesh.new()
	forme.radius = rayon
	forme.height = rayon * 2.7
	forme.material = _coquille
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.position.y = rayon * 1.2
	add_child(visuel)
	if vrai:
		var tache := PlaneMesh.new()  # la même lueur qui bat que sous le vrai Phénix
		tache.size = Vector2.ONE * rayon * 3.8
		var lueur := ShaderMaterial.new()
		lueur.shader = REFLET
		tache.material = lueur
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
	_braise += 1.0
	_coquille.set_shader_parameter("force", _braise)
	if not vrai:
		cible.touchable = false
		faux_frappe.emit()
