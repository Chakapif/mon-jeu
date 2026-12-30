class_name Planeur
extends Node3D
## =============================================================================
## planeur.gd — L'aile de toile sous laquelle le héros vole
## =============================================================================
## Enfant du chevalier, créé et rangé par vol_plane.gd, qui garde toutes les
## règles du vol. Ici, seulement ce que l'on voit :
## - il plane : à plat ventre, les deux mains sur la barre, l'arme et le bouclier
##   dans le dos (butin_joueur.gd) ;
## - il se bat en vol : l'aile est fixée dans son dos, les mains sont libres ;
## - près du sol, le corps se relève pour se poser sur ses pieds.
##
## La pose n'est pas un clip d'un pack : elle est calculée depuis quelques angles
## (bdd/data/planeur.json) et va donc au chevalier comme au rôdeur.
## Le modèle est fabriqué par outils/fabriquer_planeur.py ; son point (0, 0, 0)
## est le milieu de la barre.

const SYSTEME := "planeur"
const REGLAGES := "res://scripts/bdd/data/planeur.json"
const MODELE := preload("res://assets/planeur/planeur.glb")
const CLIP := "vol/Planeur"
## Le bas de l'armature et la quille, dans le modèle : voir fabriquer_planeur.py.
const PIED_ARMATURE := Vector3(0.0, 0.45, -0.3)

## Les deux mains prennent la barre (vrai) ou la lâchent (faux).
signal prise_change(mains_prises: bool)

var reglages: Dictionary = lire_reglages()
## De 0 à 1, avec la vitesse : la toile se tend, se resserre et vibre.
var tension := 0.0

var _joueur: CharacterBody3D
var _chevalier: Node3D
var _pilote: Skeleton3D
var _barre: Node3D
var _armature: Node3D
var _aile: Node3D
var _tenue := false  # les deux mains sont sur la barre
var _prise := 0.0    # 0 : fixée au dos ; 1 : tenue


static func lire_reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))


func installer(joueur: CharacterBody3D) -> void:
	name = "Planeur"
	visible = false
	_joueur = joueur
	_chevalier = joueur.get_node("Knight")
	_pilote = _chevalier.find_children("*", "Skeleton3D", true, false)[0]
	# Le virage penche le corps et l'aile sur le côté, même à plat ventre.
	_chevalier.rotation_order = EULER_ORDER_YZX
	var modele := MODELE.instantiate()
	add_child(modele)
	_barre = modele.find_child("Barre", true, false)
	_armature = modele.find_child("Armature", true, false)
	_aile = modele.find_child("Aile", true, false)
	_chevalier.add_child(self)


## Ajoute la pose de vol à [param lecteur], dans la bibliothèque « vol ».
func ajouter_la_pose(lecteur: AnimationPlayer) -> void:
	var chemin := str(lecteur.get_node(lecteur.root_node).get_path_to(_pilote))
	var battement: Dictionary = reglages["battement"]
	var duree: float = battement["secondes"]
	var anim := Animation.new()
	anim.length = duree
	anim.loop_mode = Animation.LOOP_LINEAR
	var pistes := {}
	for os in _pilote.get_bone_count():
		var place := anim.add_track(Animation.TYPE_POSITION_3D)
		var angle := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(place, NodePath("%s:%s" % [chemin, _pilote.get_bone_name(os)]))
		anim.track_set_path(angle, anim.track_get_path(place))
		anim.position_track_insert_key(place, 0.0, _pilote.get_bone_rest(os).origin)
		pistes[os] = angle
	for cle in 5:
		var jambes := sin(TAU * cle / 4.0) * float(battement["degres"])
		for os: int in pistes:
			var parent := _pilote.get_bone_parent(os)
			var repos := _tour(os, jambes) * _pilote.get_bone_global_rest(os).basis.orthonormalized()
			if parent >= 0:
				repos = (_tour(parent, jambes)
					* _pilote.get_bone_global_rest(parent).basis.orthonormalized()).inverse() * repos
			anim.rotation_track_insert_key(pistes[os], duree * cle / 4.0, repos.get_rotation_quaternion())
	lecteur.get_animation_library(CLIP.get_slice("/", 0)).add_animation(CLIP.get_slice("/", 1), anim)


# De combien [param os] a tourné depuis les bras en croix. Un os sans angle suit
# celui qui le porte.
func _tour(os: int, jambes: float) -> Basis:
	while os >= 0:
		var nom := _pilote.get_bone_name(os)
		var angles = reglages["pose"].get(nom.get_basename())
		if angles != null:
			var cote := -1.0 if nom.ends_with(".r") else 1.0
			var plus := jambes * cote if nom.begins_with("lowerleg") else 0.0
			return Basis(Vector3.RIGHT, deg_to_rad(angles[0] + plus)) * Basis(Vector3.UP, deg_to_rad(angles[1] * cote))
		os = _pilote.get_bone_parent(os)
	return Basis.IDENTITY


## Déplie l'aile. [param tenue] : les mains sur la barre, sinon fixée au dos.
func ouvrir(tenue: bool) -> void:
	if not visible:
		_prise = 1.0 if tenue else 0.0
	visible = true
	prendre(tenue)
	_noter("ouvert : %s" % ("deux mains sur la barre, armes dans le dos" if tenue else "fixé au dos, arme en main"))


func ranger() -> void:
	if not visible:
		return
	prendre(false)
	visible = false
	_chevalier.position = Vector3.ZERO
	_noter("replié : arme en main")


## Vrai quand il tient la barre : ni arme ni bouclier dans les mains.
func tenu() -> bool:
	return _tenue


func prendre(tenue: bool) -> void:
	if tenue == _tenue:
		return
	_tenue = tenue
	HerosVisible.serrer(_pilote, tenue)
	prise_change.emit(tenue)


## L'inclinaison du corps, d'après celle que veut le vol (radians).
func inclinaison(voulue: float) -> float:
	if not _tenue:
		return deg_to_rad(reglages["inclinaison_mains_libres"])
	return lerpf(deg_to_rad(reglages["inclinaison_pose"]), voulue, _part_de_hauteur())


# 0 au sol, 1 dès « hauteur_pose » mètres.
func _part_de_hauteur() -> float:
	var haut: float = reglages["hauteur_pose"]
	var ici := _joueur.global_position
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		ici + Vector3.UP * 0.5, ici + Vector3.DOWN * haut, _joueur.collision_mask, [_joueur.get_rid()]))
	return 1.0 if touche.is_empty() else clampf((ici.y - touche["position"].y) / haut, 0.0, 1.0)


## Une image : le corps tourne autour de son milieu, et l'aile suit les mains ou le dos.
func suivre(delta: float) -> void:
	var milieu := Vector3.UP * float(reglages["centre_du_corps"])
	_chevalier.position = milieu - _chevalier.basis * milieu
	_prise = move_toward(_prise, 1.0 if _tenue else 0.0, delta / float(reglages["secondes_prise"]))
	_barre.visible = _tenue
	_armature.visible = not _tenue

	var penche := _chevalier.rotation.x
	var vers := _chevalier.global_transform.affine_inverse() * _pilote.global_transform
	# Tenue, elle suit le corps, sans trop se cabrer quand il se relève.
	var nez := maxf(penche - deg_to_rad(reglages["vol"]["inclinaison_degres"]), -deg_to_rad(reglages["nez_releve_max"]))
	var en_main := Transform3D(Basis(Vector3.RIGHT, nez - penche),
		vers * ((HerosVisible.pose(_pilote, "handslot.l").origin + HerosVisible.pose(_pilote, "handslot.r").origin) * 0.5))
	# Au dos, elle reste presque à plat dans la pose de combat ; en piqué, elle plonge avec
	# le corps.
	var attache: Array = reglages["attache_dos"]
	var tour := Basis(Vector3.RIGHT, -0.7 * minf(penche, deg_to_rad(reglages["inclinaison_mains_libres"])))
	var dos := vers * HerosVisible.pose(_pilote, "chest").origin + Vector3(0.0, attache[0], -attache[1])
	var au_dos := Transform3D(tour, dos - tour * PIED_ARMATURE)
	transform = au_dos.interpolate_with(en_main, _prise)
	var tendue: Dictionary = reglages["tension"]
	var vibre := sin(Time.get_ticks_msec() * 0.06) * float(tendue["vibre"])
	_aile.scale = Vector3(1.0 - (float(tendue["resserre"]) + vibre) * tension, 1.0, 1.0 + float(tendue["allonge"]) * tension)


## Les traits de vent de vol_plane.gd, plus fins : deux rubans croisés, pour se voir de
## partout, qui s'amincissent et s'effacent aux deux bouts, puis au début et à la fin.
func adoucir_le_vent(vent: CPUParticles3D) -> void:
	var fiche: Dictionary = reglages["vent"]
	var bout := Vector3.BACK * float(fiche["longueur"]) / 2.0
	var points := PackedVector3Array()
	var couleurs := PackedColorArray()
	for cote: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		var bord := cote * float(fiche["largeur"]) / 2.0
		for coin: Vector3 in [-bout, bord, -bord, bout, -bord, bord]:
			points.append(coin)
			couleurs.append(Color(1.0, 1.0, 1.0, 0.0 if absf(coin.z) > 0.0 else 1.0))
	var formes := []
	formes.resize(Mesh.ARRAY_MAX)
	formes[Mesh.ARRAY_VERTEX] = points
	formes[Mesh.ARRAY_COLOR] = couleurs
	var trait_air := ArrayMesh.new()
	trait_air.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, formes)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.vertex_color_use_as_albedo = true
	var teinte: Array = fiche["teinte"]
	matiere.albedo_color = Color(teinte[0], teinte[1], teinte[2], fiche["opacite"])
	trait_air.surface_set_material(0, matiere)
	vent.mesh = trait_air
	vent.amount = int(fiche["nombre"])
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fondu.add_point(0.35, Color.WHITE)
	fondu.add_point(0.65, Color.WHITE)
	vent.color_ramp = fondu


func _noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("planeur", message)
