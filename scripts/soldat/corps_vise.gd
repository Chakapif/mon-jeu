extends RefCounted
## =============================================================================
## corps_vise.gd — Le corps que l'on voit, pour les balles du Soldat du futur
## =============================================================================
## Un ennemi n'a qu'une capsule, la même pour presque tous (scenes/ennemi.tscn, 1,7 m) : elle
## l'empêche de traverser les murs, elle ne dit pas où est sa tête. Ici, le modèle affiché : une
## boîte par os, tirée des points de la peau que cet os porte, et suivie dans ses gestes ; une
## maille sans squelette compte triangle par triangle. Les armes et les boucliers ne comptent pas.
##
## Seules les balles du soldat passent par ici. Les autres façons de jouer gardent la capsule.

## Points de peau lus par surface, au plus : assez pour une boîte juste, sans à-coup.
const POINTS_MAX := 3000
## Les pièces d'un ennemi sont recherchées de nouveau après ce temps : un modèle peut changer.
const GARDE_S := 2.0
## Avant de connaître un corps, on le croit aussi large : les autres ne coûtent rien à une balle.
const LARGE_INCONNU_M := 12.0
const TETE := ["head", "skull", "tete", "tête", "crane", "jaw", "hair", "eye"]
## Une arme peinte dans la peau du modèle a son os à elle.
const ARMES := ["weapon", "sword", "shield", "hammer", "axe", "crossbow", "staff"]

static var _peaux := {}     # [maille, peau] -> {os : AABB}, le même pour tous ceux de ce modèle

var _part_de_tete := 0.82   # sans os de tête : au-dessus de cette part de sa hauteur
var _marge_de_tete := 0.25
var _corps := {}            # ennemi (numéro) -> {"heure", "pieces", "a_une_tete", "large"}


func _init(fiche: Dictionary) -> void:
	_part_de_tete = fiche["tete_part_du_corps"]
	_marge_de_tete = fiche["tete_marge_m"]


func oublier() -> void:
	_corps.clear()


## Lit d'avance un corps encore inconnu parmi [param ennemis], un seul par appel : la première
## balle n'a rien à attendre.
func preparer(ennemis: Array[Node], ici: Vector3, portee: float) -> void:
	for ennemi: Node in ennemis:
		if ennemi is Node3D and not _corps.has(ennemi.get_instance_id()) and ennemi.global_position.distance_to(ici) < portee:
			_corps_de(ennemi)
			return


## Vrai : on sait quel corps il montre. Sinon, sa capsule reste la règle.
func connait(ennemi: Node3D) -> bool:
	return not _pieces(ennemi).is_empty()


## Où la balle entre dans le corps visible : {"position", "tete"}, ou {} si elle passe à côté.
func toucher(ennemi: Node3D, depart: Vector3, sens: Vector3, portee: float) -> Dictionary:
	var vers := ennemi.global_position - depart
	var large: float = _corps.get(ennemi.get_instance_id(), {}).get("large", LARGE_INCONNU_M)
	if (vers - sens * maxf(vers.dot(sens), 0.0)).length() > large:
		return {}
	var corps := _corps_de(ennemi)
	var proche := INF
	var proche_tete := INF
	for piece: Dictionary in corps["pieces"]:
		var loin := _distance(piece, depart, sens)
		if loin > portee:
			continue
		proche = minf(proche, loin)
		if piece["tete"]:
			proche_tete = minf(proche_tete, loin)
	if proche == INF:
		return {}
	# Un col ou une épaule juste devant ne vole pas le coup à la tête.
	if proche_tete <= proche + _marge_de_tete:
		return {"position": depart + sens * proche_tete, "tete": true}
	var point := depart + sens * proche
	var tete := false
	if not corps["a_une_tete"]:
		var bornes := hauteurs(ennemi)
		tete = point.y >= lerpf(bornes.x, bornes.y, _part_de_tete)
	return {"position": point, "tete": tete}


## Le plus bas et le plus haut de ce qu'on voit de lui, en ce moment.
func hauteurs(ennemi: Node3D) -> Vector2:
	var bornes := Vector2(INF, -INF)
	for piece: Dictionary in _pieces(ennemi):
		var boite: AABB = _place(piece) * piece["boite"]
		bornes = Vector2(minf(bornes.x, boite.position.y), maxf(bornes.y, boite.end.y))
	return bornes


## Le milieu de sa tête, ou null sans os de tête.
func tete(ennemi: Node3D) -> Variant:
	var boite := AABB()
	for piece: Dictionary in _pieces(ennemi):
		if piece["tete"]:
			var ici: AABB = _place(piece) * piece["boite"]
			boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
	return null if boite.size == Vector3.ZERO else boite.get_center()


func _pieces(ennemi: Node3D) -> Array:
	return _corps_de(ennemi)["pieces"]


func _corps_de(ennemi: Node3D) -> Dictionary:
	var numero := ennemi.get_instance_id()
	var maintenant := Time.get_ticks_msec() / 1000.0
	var corps: Dictionary = _corps.get(numero, {})
	if corps.is_empty() or maintenant - float(corps["heure"]) > GARDE_S \
			or not corps["pieces"].all(func(p: Dictionary) -> bool: return is_instance_valid(p["noeud"])):
		var pieces := _chercher(ennemi)
		corps = {"heure": maintenant, "pieces": pieces, "a_une_tete": pieces.any(func(p: Dictionary) -> bool: return p["tete"]),
			"large": _largeur(pieces, ennemi.global_position)}
		_corps[numero] = corps
	return corps


# Du pied de l'ennemi au point le plus loin de ce qu'on voit, et de quoi faire un geste.
func _largeur(pieces: Array, pied: Vector3) -> float:
	var large := 0.0
	for piece: Dictionary in pieces:
		var boite: AABB = _place(piece) * piece["boite"]
		large = maxf(large, maxf(boite.position.distance_to(pied), boite.end.distance_to(pied)))
	return large * 1.5 + 0.5


# {"noeud", "os" (-1 : la maille elle-même), "boite", "triangles", "tete"} pour chaque pièce.
func _chercher(ennemi: Node3D) -> Array:
	var racine := ennemi.get("modele_racine") as Node3D
	if racine == null:
		return []
	var os := {}  # [squelette, os] -> pièce
	var pieces: Array = []
	for maille: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh == null or not maille.is_visible_in_tree() or _est_un_effet(maille):
			continue
		var squelette := maille.get_node_or_null(maille.skeleton) as Skeleton3D if not maille.skeleton.is_empty() else null
		if squelette == null or not _a_des_os(maille.mesh):
			var porte := _attache(maille, racine)
			if porte == null or _est_nomme(porte.get_parent() as Skeleton3D, porte.bone_idx, TETE):
				pieces.append({"noeud": maille, "os": -1, "boite": maille.get_aabb(),
					"triangles": maille.mesh.generate_triangle_mesh(), "tete": porte != null})
			continue
		var boites := _peau(maille, squelette)
		for rang: int in boites:
			if _est_nomme(squelette, rang, ARMES):
				continue
			var cle := [squelette, rang]
			if os.has(cle):
				os[cle]["boite"] = os[cle]["boite"].merge(boites[rang])
			else:
				os[cle] = {"noeud": squelette, "os": rang, "boite": boites[rang], "triangles": null, "tete": _est_nomme(squelette, rang, TETE)}
	pieces.append_array(os.values())
	return pieces


# Ce qu'un os tient (arme, bouclier, casque) : l'attache, ou null.
func _attache(noeud: Node, racine: Node) -> BoneAttachment3D:
	while noeud != null and noeud != racine:
		if noeud is BoneAttachment3D:
			return noeud
		noeud = noeud.get_parent()
	return null


# Cet os, ou l'un de ceux qui le portent.
func _est_nomme(squelette: Skeleton3D, os: int, mots: Array) -> bool:
	while squelette != null and os >= 0:
		var nom := squelette.get_bone_name(os).to_lower()
		if mots.any(func(mot: String) -> bool: return nom.contains(mot)):
			return true
		os = squelette.get_bone_parent(os)
	return false


# Une lueur, une ombre peinte, une image plate : on la voit, mais ce n'est pas lui.
func _est_un_effet(maille: MeshInstance3D) -> bool:
	if maille.mesh is PlaneMesh:  # QuadMesh en est un aussi
		return true
	var matiere := maille.get_active_material(0) as BaseMaterial3D if maille.mesh.get_surface_count() > 0 else null
	return matiere != null and matiere.blend_mode != BaseMaterial3D.BLEND_MODE_MIX


func _a_des_os(maille: Mesh) -> bool:
	return maille is ArrayMesh and maille.get_surface_count() > 0 and maille.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES != 0


# Pour chaque os, la boîte des points de peau qu'il porte, dans son repère à lui.
func _peau(maille: MeshInstance3D, squelette: Skeleton3D) -> Dictionary:
	var peau := maille.skin
	var cle := [maille.mesh, peau]
	if _peaux.has(cle):
		return _peaux[cle]
	var boites := {}
	for surface in maille.mesh.get_surface_count():
		var listes: Array = maille.mesh.surface_get_arrays(surface)
		if listes[Mesh.ARRAY_BONES] == null or listes[Mesh.ARRAY_WEIGHTS] == null:
			continue
		var points: PackedVector3Array = listes[Mesh.ARRAY_VERTEX]
		var liens: PackedInt32Array = listes[Mesh.ARRAY_BONES]
		var poids: PackedFloat32Array = listes[Mesh.ARRAY_WEIGHTS]
		if points.is_empty():
			continue
		var par_point := liens.size() / points.size()
		for i in range(0, points.size(), maxi(points.size() / POINTS_MAX, 1)):
			var fort := i * par_point
			for j in range(fort + 1, (i + 1) * par_point):
				if poids[j] > poids[fort]:
					fort = j
			var lien := liens[fort]
			var os := lien
			var point := points[i]
			if peau != null:
				os = peau.get_bind_bone(lien)
				if peau.get_bind_name(lien) != &"":
					os = squelette.find_bone(peau.get_bind_name(lien))
				point = peau.get_bind_pose(lien) * point
			elif os < squelette.get_bone_count():
				point = squelette.get_bone_global_rest(os).affine_inverse() * point
			if os >= 0:
				boites[os] = (boites[os] as AABB).expand(point) if boites.has(os) else AABB(point, Vector3.ZERO)
	_peaux[cle] = boites
	return boites


func _place(piece: Dictionary) -> Transform3D:
	var noeud: Node3D = piece["noeud"]
	return noeud.global_transform if piece["os"] < 0 else noeud.global_transform * (noeud as Skeleton3D).get_bone_global_pose(piece["os"])


# À quelle distance la balle entre dans cette pièce, INF si elle passe à côté.
func _distance(piece: Dictionary, depart: Vector3, sens: Vector3) -> float:
	var vers := _place(piece).affine_inverse()
	var de := vers * depart
	var axe := vers.basis * sens
	var point: Variant = piece["boite"].intersects_ray(de, axe)
	if point != null and piece["triangles"] != null:
		var coup: Dictionary = piece["triangles"].intersect_ray(de, axe.normalized())
		point = coup.get("position")
	return INF if point == null else maxf((point - de).dot(axe) / axe.length_squared(), 0.0)
