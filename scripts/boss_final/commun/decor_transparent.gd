extends Node
## =============================================================================
## decor_transparent.gd — Un décor entre la caméra et le boss devient transparent
## =============================================================================
## On lui donne des morceaux de décor (GeometryInstance3D) et le boss. À chaque image,
## ceux que coupe la ligne de la caméra au boss pâlissent (propriété « transparency »
## de Godot : rien à changer dans leurs matières), les autres redeviennent pleins. Ni
## leurs formes ni leurs collisions ne changent : un abri reste un abri.
## Chaque changement est dit au journal (catégorie « boss <élément> »).
##   var voile := DecorTransparent.new()
##   voile.suivre(griffon, [mur1, mur2], "air")   ; add_child(voile)

## Ce qu'on garde du morceau quand il cache le boss : 1 - « transparence ».
var transparence := 0.7
## Parts de transparence par seconde : il pâlit en un sixième de seconde.
var vitesse := 6.0
## Mètres autour de la ligne de vue : une aile qui dépasse compte aussi.
var marge_m := 1.5
## Déjà pâle, il ne redevient plein qu'avec ces mètres de plus : au bord, il ne clignote pas.
var retenue_m := 0.75
## Mètres au-dessus de l'origine du boss : le milieu de son corps.
var hauteur_visee := 0.0

var _boss: Node3D
var _decors: Array[GeometryInstance3D] = []
var _caches := {}         # morceau -> vrai s'il cache le boss en ce moment
var _element := ""


func suivre(boss: Node3D, decors: Array, element: String) -> void:
	_boss = boss
	_element = element
	_decors.clear()
	for d in decors:
		_decors.append(d)
		_caches[d] = false


## Vrai si ce morceau cache le boss en ce moment (pour les tests).
func cache(decor: GeometryInstance3D) -> bool:
	return _caches.get(decor, false)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(_boss) or not _boss.is_inside_tree():
		return
	var de := camera.global_position
	var vers := _boss.global_position + Vector3.UP * hauteur_visee
	for d in _decors:
		if not is_instance_valid(d) or not d.is_inside_tree():
			continue
		var coupe := d.visible and _coupe(d, de, vers, marge_m + (retenue_m if _caches[d] else 0.0))
		if coupe != _caches[d]:
			_caches[d] = coupe
			get_node("/root/Debug").noter("boss " + _element, "%s %s le boss, à %s (caméra %s, boss %s)" % [
				d.name, "transparent : il cache" if coupe else "de nouveau plein : il ne cache plus",
				d.global_position.snappedf(0.1), de.snappedf(0.1), vers.snappedf(0.1)])
		d.transparency = move_toward(d.transparency, transparence if coupe else 0.0, vitesse * delta)


# Dans le repère du morceau : sa boîte, grossie de la marge, coupe-t-elle le segment ?
func _coupe(d: GeometryInstance3D, de: Vector3, vers: Vector3, ecart_m: float) -> bool:
	var inverse := d.global_transform.affine_inverse()
	var echelle := d.global_basis.get_scale()
	var marge := ecart_m / maxf(minf(echelle.x, minf(echelle.y, echelle.z)), 0.01)
	return d.get_aabb().grow(marge).intersects_segment(inverse * de, inverse * vers) != null
