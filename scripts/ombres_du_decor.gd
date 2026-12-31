extends RefCounted
## =============================================================================
## ombres_du_decor.gd — Le décor qui ne projette plus d'ombre au soleil
## =============================================================================
## Choix « réduites » des ombres du soleil (ambiance.json, « ombres_au_loin »), carte
## d'essai seulement : la muraille, les arbres au loin, les écrits, l'herbe et tout ce
## qui est plus petit que « petits_m » ne jettent plus d'ombre. Les personnages gardent
## la leur : le héros, les ennemis, les boss (tout ce qui est sous un CharacterBody3D),
## et ce qui est dans le groupe « garde_son_ombre ». Ce qui arrive plus tard (la muraille,
## le phare, une vague) suit la même règle. Le choix d'avant rend à chacun son ombre.
## Valeurs : « sans_ombre » d'un choix dans ambiance.json.

const GARDE := &"garde_son_ombre"
const META := &"ombre_d_avant"

var _carte: Node
var _regle := {}
var _decors: Array[NodePath] = []
var _coupees := 0


## [param regle] vide : chacun retrouve son ombre.
func regler(carte: Node, regle: Dictionary) -> int:
	_carte = carte
	_regle = regle
	_decors.clear()
	for d: String in regle.get("decors", []):
		_decors.append(NodePath(d))
	_coupees = 0
	var arbre := carte.get_tree()
	if regle.is_empty():
		if arbre.node_added.is_connected(_arrive):
			arbre.node_added.disconnect(_arrive)
		for g: GeometryInstance3D in carte.find_children("*", "GeometryInstance3D", true, false):
			if g.has_meta(META):
				g.cast_shadow = g.get_meta(META)
				g.remove_meta(META)
		return 0
	for g: GeometryInstance3D in carte.find_children("*", "GeometryInstance3D", true, false):
		_voir(g)
	if not arbre.node_added.is_connected(_arrive):
		arbre.node_added.connect(_arrive)
	return _coupees


func oublier() -> void:
	if _carte != null and is_instance_valid(_carte) and _carte.get_tree() != null \
			and _carte.get_tree().node_added.is_connected(_arrive):
		_carte.get_tree().node_added.disconnect(_arrive)


func _arrive(n: Node) -> void:
	if n is GeometryInstance3D and _carte != null and is_instance_valid(_carte) and _carte.is_ancestor_of(n):
		_voir.call_deferred(n)  # son maillage est souvent donné juste après


# Sans type : ce qui arrive et repart dans la même image (un effet) est déjà effacé ici.
func _voir(g: Variant) -> void:
	if not is_instance_valid(g) or g.has_meta(META) or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return
	if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return  # une ombre voulue, sans image
	if not _sans_ombre(g):
		return
	g.set_meta(META, g.cast_shadow)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coupees += 1


func _sans_ombre(g: GeometryInstance3D) -> bool:
	var n: Node = g
	while n != null and n != _carte:
		if n is CharacterBody3D or n.is_in_group(GARDE):
			return false
		n = n.get_parent()
	if g is Label3D or g is Sprite3D:
		return _regle.get("ecrits", true)
	for d: NodePath in _decors:
		var racine := _carte.get_node_or_null(d)
		if racine != null and (racine == g or racine.is_ancestor_of(g)):
			return true
	return _taille(g) < float(_regle.get("petits_m", 0.0))


# Le plus grand côté de ce qui est dessiné (pour un paquet : d'une seule de ses pièces).
func _taille(g: GeometryInstance3D) -> float:
	var boite := AABB()
	if g is MultiMeshInstance3D:
		var m := (g as MultiMeshInstance3D).multimesh
		if m == null or m.mesh == null:
			return INF
		boite = m.mesh.get_aabb()
	elif g is MeshInstance3D:
		if (g as MeshInstance3D).mesh == null:
			return INF
		boite = (g as MeshInstance3D).mesh.get_aabb()
	else:
		return INF
	var echelle := g.global_basis.get_scale() if g.is_inside_tree() else Vector3.ONE
	var cote := boite.size * echelle.abs()
	return maxf(cote.x, maxf(cote.y, cote.z))
