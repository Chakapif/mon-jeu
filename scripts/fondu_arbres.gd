extends Node
## =============================================================================
## fondu_arbres.gd — Un arbre ne bouche jamais la vue
## =============================================================================
## La caméra traverse les arbres (issue #3). Ce qui, d'un arbre, est plus près
## d'elle que le joueur s'efface : on voit à travers un arbre qui contient la
## caméra ou qui passe devant le chevalier. C'est le « fondu selon la distance »
## des matériaux de Godot (en trame de points) ; ce script ne fait que régler sa
## distance sur la longueur du bras de la caméra. Aucun arbre n'est déplacé.
##
## Arbres reconnus : les maillages sous un corps du calque « arbres », et les
## paquets MultiMesh « Arbres_* ». Leurs matériaux sont propres aux arbres :
## buissons et rochers ne s'effacent pas. Les arbres de nature.gd ont leur propre
## shader, avec les deux mêmes distances.
##
## Ce qui bouge ou se pose en cours de partie (les arènes du combat final) s'ajoute avec
## effacer_aussi(). Un corps creux, que la caméra traverse, s'efface en plus d'un seul
## tenant avec effacer_en_entier() : sinon on en voit les anneaux, de l'intérieur.

const Calques := preload("res://scripts/calques.gd")
## L'effacement s'arrête à cette distance devant le joueur (m)...
const MARGE := 0.3
## ...et se fait progressivement sur cette longueur (m).
const LARGEUR := 1.0
## Effacé en entier, un corps l'est jusqu'à cette distance de la caméra (m).
const TOUT := 90.0

var materiaux: Array[Material] = []

static var _copies := {}  # [matière d'origine, opacité] -> sa copie, qui s'efface
static var _entiers := {}  # copie -> à quel point elle s'efface en entier, de 0 à 1
static var _a_regler := false

var _longueur := -1.0
var _reglees := 0  # combien de copies l'étaient déjà

@onready var _bras: SpringArm3D = $"../CameraPivot/PitchPivot/SpringArm3D"


func _ready() -> void:
	# Différé : le joueur est prêt avant que le reste de la scène le soit.
	_chercher.call_deferred()


func _process(_delta: float) -> void:
	var longueur := _bras.get_hit_length()
	if absf(longueur - _longueur) > 0.05 or _copies.size() != _reglees or _a_regler:
		_longueur = longueur
		_regler()


## [param decor] ne bouchera plus la vue, lui non plus. Ses matières sont remplacées par
## une copie : les autres objets qui s'en servent ne changent pas. [param opacite] : ce qu'il
## en reste devant le héros. Un danger devient transparent, il ne disparaît jamais. Une matière
## à shader suit aussi, si son shader a l'uniform « distance_fade_reste » et s'en sert.
static func effacer_aussi(decor: Node3D, opacite := 0.0) -> void:
	var maillages := decor.find_children("*", "MeshInstance3D", true, false)
	if decor is MeshInstance3D:
		maillages.append(decor)
	for maillage: MeshInstance3D in maillages:
		for surface in maillage.mesh.get_surface_count():
			var origine := maillage.get_active_material(surface)
			if not _sait_s_effacer(origine) or origine in _copies.values():
				continue
			var cle := [origine, opacite]
			if not _copies.has(cle):
				_copies[cle] = _copier(origine, opacite)
			if maillage.material_override != null:
				maillage.material_override = _copies[cle]
			else:
				maillage.set_surface_override_material(surface, _copies[cle])


## Tout [param decor] s'efface, même ce qui est derrière le héros : [param part], de 0 (comme
## les autres) à 1 (plus rien). Après effacer_aussi().
static func effacer_en_entier(decor: Node3D, part: float) -> void:
	var copies := _copies.values()
	for maillage: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		for surface in maillage.mesh.get_surface_count():
			var copie := maillage.get_active_material(surface)
			if copie in copies:
				_entiers[copie] = part
	_a_regler = true


# Ce qui reste est une seconde couche, de la même couleur : là où la première est entière,
# elle ne se voit pas.
static func _copier(origine: Material, opacite: float) -> Material:
	var copie: Material = origine.duplicate()
	if copie is ShaderMaterial:
		copie.set_shader_parameter("distance_fade_reste", opacite)
		return copie
	if opacite > 0.0:
		var reste: BaseMaterial3D = origine.duplicate()
		reste.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		reste.albedo_color.a = opacite
		reste.set_meta("opacite", opacite)
		copie.next_pass = reste
	return copie


static func _sait_s_effacer(matiere: Material) -> bool:
	if matiere is ShaderMaterial:
		return matiere.shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u["name"] == "distance_fade_reste")
	return matiere is BaseMaterial3D


func _chercher() -> void:
	var scene := get_parent().get_parent()
	for maillage: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh != null and _est_un_arbre(maillage):  # le sillon d'un rocher à pousser est vide au départ
			_retenir(maillage.mesh)
	for paquet: MultiMeshInstance3D in scene.find_children("Arbres_*", "MultiMeshInstance3D", true, false):
		_retenir(paquet.multimesh.mesh)
	_regler()


func _est_un_arbre(noeud: Node) -> bool:
	while noeud != null:
		var corps := noeud as CollisionObject3D
		if corps != null:
			return corps.collision_layer & Calques.ARBRES != 0
		noeud = noeud.get_parent()
	return false


func _retenir(maillage: Mesh) -> void:
	for surface in maillage.get_surface_count():
		var materiau := maillage.surface_get_material(surface)
		if (materiau is BaseMaterial3D or materiau is ShaderMaterial) and not materiau in materiaux:
			materiaux.append(materiau)


func _regler() -> void:
	# Distance maximale au-dessus de la minimale : c'est le PROCHE qui s'efface.
	var fin := maxf(_longueur - MARGE, 0.2)
	_reglees = _copies.size()
	_a_regler = false
	for materiau: Material in materiaux + _copies.values():
		if materiau is BaseMaterial3D:
			materiau.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		var part: float = _entiers.get(materiau, 0.0)
		poser_bornes(materiau, Vector2(lerpf(maxf(fin - LARGEUR, 0.1), TOUT * 0.7, part * part), lerpf(fin, TOUT, part)))
		if _entiers.has(materiau) and materiau.next_pass != null and materiau.next_pass.has_meta("opacite"):
			materiau.next_pass.albedo_color.a = float(materiau.next_pass.get_meta("opacite")) * (1.0 - part)


## Invisible avant la première distance (m), entier après la seconde.
static func bornes(materiau: Material) -> Vector2:
	if materiau is ShaderMaterial:
		return Vector2(materiau.get_shader_parameter("distance_fade_min_distance"),
			materiau.get_shader_parameter("distance_fade_max_distance"))
	return Vector2(materiau.distance_fade_min_distance, materiau.distance_fade_max_distance)


static func poser_bornes(materiau: Material, b: Vector2) -> void:
	if materiau is ShaderMaterial:
		materiau.set_shader_parameter("distance_fade_min_distance", b.x)
		materiau.set_shader_parameter("distance_fade_max_distance", b.y)
	else:
		materiau.distance_fade_min_distance = b.x
		materiau.distance_fade_max_distance = b.y
