extends Node3D
## =============================================================================
## ennemis_lointains.gd — En avion, les ennemis se voient de très loin
## =============================================================================
## Enfant de avion.gd, réglages « avion.lointain » de soldat_du_futur.json. En vol seulement :
## à pied, rien ne change.
##
## - Un cadre vert et sa distance autour de chaque ennemi vivant, jusqu'à « cadres_m ». Serrés
##   à l'écran, ils n'ont qu'un cadre, avec leur nombre. Tous les cadres sont un seul dessin.
## - Ceux qui ne sont pas dans la scène (bulle_ennemis.gd les garde à leur poste, endormis) se
##   voient jusqu'à « leger_m » en silhouettes figées : celles de l'armée du grand siège
##   (foule_loin_*.glb), sans ombre, sans os ni animation. Il y a un dessin par silhouette pour
##   tous. Ceux qui sont dans la scène gardent leur vrai corps, aux distances d'aujourd'hui. La
##   silhouette reste le temps de son fondu d'arrivée : on ne le voit pas sauter.
## - Ils dorment : rien ne les fait calculer. Un obus ou la bombe qui en touche un le réveille
##   là où il est, avec sa vie (bulle_ennemis.gd, reveiller()), juste avant le coup.

const BulleEnnemis := preload("res://scripts/bulle_ennemis.gd")
const SILHOUETTES := ["res://assets/grand_siege/foule_loin_a.glb", "res://assets/grand_siege/foule_loin_b.glb",
	"res://assets/grand_siege/foule_loin_c.glb"]  # lance, hache, épée et bouclier
const VERT := Color(0.42, 1.0, 0.5, 0.92)
const HAUT_M := 1.8      # la taille d'un squelette, pour son cadre
const BUSTE_M := 1.0     # ce que vise un obus

var reglages: Dictionary
## Ce qui est dessiné, pour les tests : {"centre", "taille", "distance", "nombre"}.
var cadres: Array = []
var silhouettes := 0     ## combien en ce moment
var reveilles := 0       ## pendant ce vol

var _avion: Node
var _postes: Array = []  # vivants, à moins de cadres_m : les dictionnaires de obtenir_postes()
var _avant_relire := 0.0
var _tas: Array[MultiMeshInstance3D] = []
var _ecran: Control
var _apparus := {}       # nom -> ms d'arrivée dans la scène ; 0 : il y était déjà
var _premier := true
var _vus_au_plus := 0


func _init(avion: Node) -> void:
	name = "EnnemisLointains"
	_avion = avion


func _ready() -> void:
	reglages = _avion.fiche["lointain"]
	top_level = true
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	matiere.roughness = 1.0
	for chemin: String in SILHOUETTES:
		var tas := MultiMeshInstance3D.new()
		tas.multimesh = MultiMesh.new()
		tas.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		tas.multimesh.mesh = _maille(chemin)
		tas.material_override = matiere
		tas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tas.visible = false
		add_child(tas)
		_tas.append(tas)
	var calque := CanvasLayer.new()
	add_child(calque)
	_ecran = Control.new()
	_ecran.name = "Cadres"
	_ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ecran.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ecran.visible = false
	_ecran.draw.connect(_dessiner)
	calque.add_child(_ecran)


# Le maillage figé d'une silhouette de l'armée, comme forteresse.gd le lit.
static func _maille(chemin: String) -> Mesh:
	var scene := load(chemin) as PackedScene
	if scene == null:
		return null
	var modele := scene.instantiate()
	var trouvees := modele.find_children("*", "MeshInstance3D", true, false)
	var maille: Mesh = (trouvees[0] as MeshInstance3D).mesh if not trouvees.is_empty() else null
	modele.free()
	return maille


## Le vol commence.
func commencer() -> void:
	_premier = true
	_apparus.clear()
	_avant_relire = 0.0
	_vus_au_plus = 0
	reveilles = 0
	_ecran.visible = true


## Le vol finit : plus rien ne se voit de loin.
func finir() -> void:
	if not _ecran.visible:
		return
	_ecran.visible = false
	for tas in _tas:
		tas.visible = false
	_avion._soldat._noter("avion : ennemis lointains, %d vus au plus à la fois, %d réveillés par un coup" % [_vus_au_plus, reveilles])
	_postes.clear()
	cadres.clear()
	silhouettes = 0


## À chaque image du vol, depuis [param oeil] (la caméra).
func suivre(delta: float, oeil: Vector3) -> void:
	_avant_relire -= delta
	if _avant_relire <= 0.0:
		_avant_relire = float(reglages["relire_s"])
		_relire(oeil)
	_ranger_les_cadres()
	_ecran.queue_redraw()


func _relire(oeil: Vector3) -> void:
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	_postes.clear()
	var par_tas: Array = [[], [], []]
	var maintenant := Time.get_ticks_msec()
	var fondu := roundi(BulleEnnemis.DUREE_FONDU * 1000.0)
	for p: Dictionary in (bulle.obtenir_postes() if bulle != null else []):
		if not p["vivant"]:
			continue
		var loin := oeil.distance_to(p["position"])
		if loin > float(reglages["cadres_m"]):
			continue
		_postes.append(p)
		if p["charge"]:
			var arrive: int = _apparus.get_or_add(p["nom"], 0 if _premier else maintenant)
			if maintenant - arrive >= fondu:
				continue  # son vrai corps se voit
		else:
			_apparus.erase(p["nom"])
		if loin <= float(reglages["leger_m"]):
			par_tas[_silhouette_de(p["id_pnj"])].append(Transform3D(Basis(Vector3.UP, p["tourne"]), p["position"]))
	silhouettes = 0
	for k in _tas.size():
		var multi := _tas[k].multimesh
		if multi.instance_count != par_tas[k].size():
			multi.instance_count = par_tas[k].size()
		for i in par_tas[k].size():
			multi.set_instance_transform(i, par_tas[k][i])
		_tas[k].visible = multi.mesh != null and multi.instance_count > 0
		silhouettes += multi.instance_count
	_vus_au_plus = maxi(_vus_au_plus, _postes.size())
	if _premier:
		_premier = false
		_avion._soldat._noter("avion : ennemis lointains, %d dans les %.0f m (cadres), %d en silhouettes jusqu'à %.0f m" % [
			_postes.size(), float(reglages["cadres_m"]), silhouettes, float(reglages["leger_m"])])


static func _silhouette_de(id_pnj: String) -> int:
	if "hache" in id_pnj:
		return 1
	if "arbaletrier" in id_pnj or "mage" in id_pnj:
		return 0
	return 2


# --- Les cadres ----------------------------------------------------------------------------

# Où sont les cadres à l'écran, les plus proches d'abord : un voisin trop serré rejoint le cadre.
func _ranger_les_cadres() -> void:
	cadres.clear()
	var vue := get_viewport().get_camera_3d()
	if vue == null:
		return
	var oeil := vue.global_position
	var bord := Rect2(Vector2.ZERO, _ecran.size).grow(40.0)
	var points: Array = []  # [à l'écran, distance, hauteur à l'écran]
	for p: Dictionary in _postes:
		var pied: Vector3 = p["position"]
		var milieu := pied + Vector3.UP * HAUT_M * 0.5
		if vue.is_position_behind(milieu):
			continue
		var ecran := vue.unproject_position(milieu)
		if not bord.has_point(ecran):
			continue
		var haut := vue.unproject_position(pied).distance_to(vue.unproject_position(pied + Vector3.UP * HAUT_M))
		points.append([ecran, oeil.distance_to(milieu), maxf(haut, 12.0)])
	points.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	var serre := float(reglages["groupe_px"])
	for point: Array in points:
		var avec: Dictionary = {}
		for cadre: Dictionary in cadres:
			if (cadre["centre"] as Vector2).distance_to(point[0]) <= serre:
				avec = cadre
				break
		if avec.is_empty():
			cadres.append({"centre": point[0], "taille": point[2], "distance": point[1], "nombre": 1})
		else:
			avec["nombre"] += 1


func _dessiner() -> void:
	var police := ThemeDB.fallback_font
	for cadre: Dictionary in cadres:
		var haut: float = cadre["taille"] + (8.0 if cadre["nombre"] > 1 else 4.0)
		var large := maxf(haut * 0.6, 12.0) + (10.0 if cadre["nombre"] > 1 else 0.0)
		var boite := Rect2(cadre["centre"] - Vector2(large, haut) * 0.5, Vector2(large, haut))
		_coins(boite)
		var texte := "%d m" % roundi(cadre["distance"])
		if cadre["nombre"] > 1:
			texte = "%d m  ×%d" % [roundi(cadre["distance"]), cadre["nombre"]]
		var ou := boite.position + Vector2(0.0, haut + 13.0)
		_ecran.draw_string_outline(police, ou, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.7))
		_ecran.draw_string(police, ou, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VERT)


# Un cadre de visée : ses quatre coins seulement.
func _coins(boite: Rect2) -> void:
	var b := minf(boite.size.x, boite.size.y) * 0.3
	for coin: Vector2 in [boite.position, boite.position + Vector2(boite.size.x, 0.0),
			boite.end, boite.position + Vector2(0.0, boite.size.y)]:
		var dx := signf(boite.get_center().x - coin.x) * b
		var dy := signf(boite.get_center().y - coin.y) * b
		_ecran.draw_polyline(PackedVector2Array([coin + Vector2(dx, 0.0), coin, coin + Vector2(0.0, dy)]), VERT, 1.5)


# --- Les coups qui les réveillent ----------------------------------------------------------

## Le premier endormi dont le buste est sur la route de [param depart] à [param fin] : {"point",
## "nom"}, ou {} s'il n'y en a aucun. Un obus qui y passe s'arrête sur lui.
func premier_touche(depart: Vector3, fin: Vector3) -> Dictionary:
	var trouve := {}
	var plus_pres := INF
	for p: Dictionary in _postes:
		if p["charge"]:
			continue
		var buste: Vector3 = p["position"] + Vector3.UP * BUSTE_M
		var sur := Geometry3D.get_closest_point_to_segment(buste, depart, fin)
		var avant := depart.distance_to(sur)
		if sur.distance_to(buste) <= float(reglages["corps_m"]) and avant < plus_pres:
			plus_pres = avant
			trouve = {"point": sur, "nom": p["nom"]}
	return trouve


## Les endormis à moins de [param rayon] mètres du buste de [param point] se réveillent, là où
## ils sont et avec leur vie, avant que [param quoi] ne les blesse. Rend combien.
func reveiller_autour(point: Vector3, rayon: float, quoi: String) -> int:
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if bulle == null or not bulle.has_method("reveiller"):
		return 0
	var nombre := 0
	for p: Dictionary in _postes:
		if p["charge"] or (p["position"] + Vector3.UP * BUSTE_M).distance_to(point) > rayon + float(reglages["corps_m"]):
			continue
		var ennemi: Node3D = bulle.reveiller(p["nom"])
		if ennemi == null:
			continue
		p["charge"] = true
		_apparus[p["nom"]] = 0  # sans fondu : sa silhouette s'en va tout de suite
		_avant_relire = 0.0
		nombre += 1
		reveilles += 1
		_avion._soldat._noter("avion : %s (%s) réveillé par %s à %.0f m, à sa place %s, %d / %d pv" % [p["nom"], p["id_pnj"], quoi,
			point.distance_to(_avion.place()), _avion._debug().lieu(ennemi.global_position), ennemi.personnage.obtenir_pv(), ennemi.pv_max])
	return nombre
