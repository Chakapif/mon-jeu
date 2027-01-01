extends Node3D
## =============================================================================
## tourbillon.gd — Le tourbillon : il attire la foule et la serre
## =============================================================================
## Créé par pouvoirs.gd, ou par rocher_de_feu.gd avec la carte qui aspire la foule, qui
## remplissent [member capacite]. Il reste où il s'est ouvert :
## on tasse les squelettes, on sort, on lance la boule de feu dans le tas.
## Un squelette pris est sonné jusqu'à la fin et un peu après, le temps de sortir.
## Ceux que rien n'ébranle (Cethiel, dragons, gardiens) ne sentent rien.

const Calques := preload("res://scripts/calques.gd")
const Ennemi := preload("res://scripts/ennemi.gd")
const COULEUR := Color(0.75, 0.5, 1.0)
const HAUTEUR_VUE := Vector3(0.0, 1.0, 0.0)
const DENIVELE_M := 4.0
const BRAS := 5
const TOURS_PAR_S := 1.1

var capacite: Dictionary
var couleur := COULEUR
var _reste := 0.0
var _pris: Array[Node3D] = []
var _vue: MeshInstance3D


func _ready() -> void:
	name = "Tourbillon"
	_reste = float(capacite["duree"])
	_vue = MeshInstance3D.new()
	_vue.mesh = _spirale(float(capacite["rayon"]), couleur)
	_vue.position.y = 0.15
	_vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_vue)


func _physics_process(delta: float) -> void:
	_vue.rotate_y(-TAU * TOURS_PAR_S * delta)
	_reste -= delta
	if _reste <= 0.0:
		queue_free()
		return
	_prendre()
	for ennemi in _pris:
		if is_instance_valid(ennemi) and ennemi.est_vivant():
			_attirer(ennemi)


# Ceux qui entrent en route sont pris aussi, une seule fois : chaque étourdissement
# pose des étoiles.
func _prendre() -> void:
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if ennemi in _pris or not ennemi.has_method("repoussable") or not ennemi.repoussable() or not ennemi.est_vivant():
			continue
		var ecart: Vector3 = ennemi.global_position - global_position
		if Vector2(ecart.x, ecart.z).length() > float(capacite["rayon"]) or absf(ecart.y) > DENIVELE_M or not _en_vue(ennemi):
			continue
		_pris.append(ennemi)
		ennemi.etourdir(_reste + float(capacite["etourdit_apres_s"]))


func _attirer(ennemi: Node3D) -> void:
	var vers := global_position - ennemi.global_position
	vers.y = 0.0
	var reste := vers.length() - float(capacite["rayon_tas"])
	if reste > 0.0:
		# Un recul dure DUREE_POUSSEE : pas plus loin que le bord du tas, sinon il traverse.
		ennemi.repousser(vers, minf(float(capacite["aspiration_m_s"]) * Ennemi.DUREE_POUSSEE, reste + 0.2))


func _en_vue(ennemi: Node3D) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(global_position + HAUTEUR_VUE, ennemi.global_position + HAUTEUR_VUE, Calques.DECOR)
	var joueur := get_tree().get_first_node_in_group("joueur") as CollisionObject3D
	if joueur != null:
		rayon.exclude = [joueur.get_rid()]  # il est sur le calque du décor
	return get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


# Des bras qui s'enroulent vers le centre, posés au sol, plus vifs au milieu.
static func _spirale(rayon: float, teinte: Color) -> ArrayMesh:
	var dessin := SurfaceTool.new()
	dessin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bras in BRAS:
		var avant: Array = []
		for i in 25:
			var part := i / 24.0
			var angle := bras * TAU / BRAS + part * TAU * 0.6
			var sens := Vector3.FORWARD.rotated(Vector3.UP, angle)
			var loin := lerpf(rayon, 0.4, part)
			var bord := [sens * (loin + 0.35 * (1.0 - part * 0.6)), sens * (loin - 0.35 * (1.0 - part * 0.6)), Color(teinte, 0.15 + 0.7 * part)]
			if not avant.is_empty():
				for coin in [[avant, 0], [bord, 0], [bord, 1], [avant, 0], [bord, 1], [avant, 1]]:
					dessin.set_color(coin[0][2])
					dessin.add_vertex(coin[0][coin[1]])
			avant = bord
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	dessin.set_material(matiere)
	return dessin.commit()
