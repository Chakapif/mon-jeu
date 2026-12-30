extends "res://scripts/effets_zone/effet_zone.gd"
## orbe.gd — L'orbe du vide et son chemin : poussière et gravats filent vers lui, et le sol
## tient. Le chemin suit le joueur, puis se fixe ; l'attaque dit où est l'orbe.
##     effet.viser(depart, sens, longueur, largeur)   à chaque image, tant qu'il suit
##     effet.fixer()                                  il ne suit plus
##     effet.placer(point, rayon)                     à chaque image, jusqu'à ce qu'elle éclate
##     effet.suivre(part), puis effet.frapper()       quand l'orbe part

const LENTILLE := preload("res://scripts/effets_zone/lentille.gdshader")

var _orbe: MeshInstance3D
var _lentille: MeshInstance3D
var _filets: MultiMeshInstance3D


## [param dessus] : le haut de la dalle, retournée ou non.
func viser(depart: Vector3, sens: Vector3, longueur: float, largeur: float, dessus := Vector3.UP) -> void:
	var repere := Transform3D(Basis.looking_at(sens, dessus, true), depart)
	if _nappe == null:
		var chemin := bande(Vector3.ZERO, Vector3.BACK, largeur, float(_lire(style)["longueur_max_m"]))
		annoncer(repere, chemin[0], chemin[1], depart)
	global_transform = repere
	var bords: PackedVector4Array = _mesures["bords"]
	for i in int(_mesures["nombre"]):
		if bords[i].y > 0.99:
			bords[i].z = longueur
	_mesures["bords"] = bords
	_mesures["bout_m"] = longueur
	_regler_les_bords()


func fixer() -> void:
	_mesures["fixe"] = 1.0
	_regler_les_bords()


## [param point] : dans le monde. [param rayon] nul : elle a disparu.
func placer(point: Vector3, rayon: float) -> void:
	var ici := global_transform.affine_inverse() * point
	for noeud in [_orbe, _lentille]:
		noeud.position = ici
		noeud.visible = rayon > 0.01
		noeud.material_override.set_shader_parameter("taille", rayon)
	_lentille.material_override.set_shader_parameter("hauteur_m", ici.y)
	_filets.position = ici * Vector3(1, 0, 1)
	_filets.material_override.set_shader_parameter("hauteur", ici.y)


func _preparer() -> void:
	_lentille = carre(LENTILLE)
	_lentille.material_override.render_priority = -1
	_orbe = carre(POINT_NOIR)
	_orbe.material_override.render_priority = 1
	_filets = aspirer(carre_nu(), POUSSIERE_ASPIREE, int(fiche["filets"]), float(fiche["filets_m"]))


func _suivre(part: float) -> void:
	for noeud: GeometryInstance3D in [_orbe, _lentille]:
		noeud.material_override.set_shader_parameter("force", part)
	_filets.material_override.set_shader_parameter("part", part)


func _frapper() -> void:
	_filets.visible = false


func _sol_pret() -> void:
	_regler_les_bords()


func _regler_les_bords() -> void:
	for noeud in _annonce:
		_donner_les_bords(noeud.material_override)
