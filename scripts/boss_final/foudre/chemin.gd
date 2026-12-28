extends Node3D
## =============================================================================
## chemin.gd — Les sept plateformes rondes autour du sanctuaire
## =============================================================================
## Elles sont sur un cercle. La longueur de chaque passage (foudre.json) décide de
## l'écart entre deux plateformes, et la dernière est à la bonne distance du sanctuaire :
## changer une longueur suffit, tout se replace.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const EPAISSEUR := 1.2

## [porte, passage] par plateforme, dans l'ordre du combat.
var etapes: Array = []
## Le repère de chaque plateforme : -Z vers la suivante, l'origine sur le sol.
var reperes: Array[Transform3D] = []

var _r: Dictionary = Formes.reglages()["chemin"]
var _rayon := float(_r["rayon_m"])


func _init() -> void:
	etapes = _r["etapes"]
	_placer()


func _ready() -> void:
	for repere in reperes:
		_poser_une_plateforme(repere)


static func longueur(passage: String) -> float:
	var r: Dictionary = Formes.reglages()[passage]
	if r.has("longueur_m"):
		return float(r["longueur_m"])
	return int(r["rangees"]) * float(r.get("dalle_m", r.get("case_m"))) + 2.0 * float(r.get("seuil_m", 0.0))


func rayon() -> float:
	return _rayon


## Le milieu de la plateforme [param rang], dans le monde.
func centre(rang: int) -> Vector3:
	return global_transform * reperes[rang].origin


## Ramène un point sur la plateforme, à [param marge] mètres du bord.
func ramener(rang: int, point: Vector3, marge := 0.0) -> Vector3:
	var milieu := centre(rang)
	var ecart := Vector3(point.x - milieu.x, 0.0, point.z - milieu.z).limit_length(_rayon - marge)
	return milieu + ecart


# La dernière plateforme est au sud du sanctuaire (+Z), les autres se suivent en tournant.
func _placer() -> void:
	var demi := float(Formes.reglages()["arene"]["cases_par_cote"]) * float(Formes.reglages()["arene"]["case_m"]) / 2.0
	var grand := demi + longueur(etapes[-1][1]) + _rayon
	var angles: Array[float] = [0.0]
	for i in range(etapes.size() - 2, -1, -1):
		var corde := longueur(etapes[i][1]) + 2.0 * _rayon
		angles.push_front(angles[0] + 2.0 * asin(minf(corde / (2.0 * grand), 1.0)))
	var places := angles.map(func(angle: float) -> Vector3:
		return Vector3(sin(angle), 0.0, cos(angle)) * grand)
	for i in places.size():
		var vers: Vector3 = (places[i + 1] if i + 1 < places.size() else Vector3.ZERO) - places[i]
		reperes.append(Transform3D(Basis.looking_at(vers), places[i]))


func _poser_une_plateforme(repere: Transform3D) -> void:
	var forme := CylinderShape3D.new()
	forme.radius = _rayon
	forme.height = EPAISSEUR
	var corps := Formes.corps(forme)
	corps.transform = repere.translated_local(Vector3.DOWN * EPAISSEUR / 2.0)
	corps.add_child(Formes.cylindre(_rayon, _rayon * 0.9, EPAISSEUR, Formes.metal(0.15), 48))
	add_child(corps)
	var haut := EPAISSEUR / 2.0
	var bord := Formes.anneau(_rayon - 0.05, 0.16, Formes.lumineuse(Formes.couleur("case")))
	bord.position.y = haut
	corps.add_child(bord)
	var rond := Formes.anneau(_rayon * 0.62, 0.05, Formes.lumineuse(Color(Formes.couleur("case"), 0.3)))
	rond.position.y = haut
	corps.add_child(rond)
	# La pointe de roche métallique qui pend dessous.
	var pointe := Formes.cylindre(_rayon * 0.9, 0.4, _rayon * 0.9, Formes.metal(0.08), 9)
	pointe.position.y = -haut - _rayon * 0.45
	corps.add_child(pointe)
	var lampe := OmniLight3D.new()
	lampe.light_color = Formes.couleur("case")
	lampe.omni_range = _rayon * 2.0
	lampe.position.y = 7.0
	corps.add_child(lampe)
