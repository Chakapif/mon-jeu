extends Node3D
## =============================================================================
## mur_cassable.gd — Un pan de mur qui se fissure, puis se perce
## =============================================================================
##     MurCassable.rendre_cassable(pan, Catalogue.reglages_murs())
##     var mur := MurCassable.de(corps_touche)
##     if mur != null: mur.encaisser(1, point, direction)
## Posé sur un pan droit du château (StaticBody3D de chateau.tscn : une courtine et
## un contrefort au milieu). Chaque moitié du pan compte ses coups. L'entaille
## grandit à chacun ; au dernier, elle descend jusqu'au sol : on passe, les tirs
## aussi, et les ennemis en tiennent compte (navigation_ennemis.gd, relier()).
## Le contrefort et les pans voisins restent debout, aucune position ne change.
##
## Rien n'est enregistré : au prochain chargement de la carte, le mur est entier.
## reparer() le refait tout de suite.
##
## Tout ce qui frappe un mur peut s'en servir : une charge, une météorite...

## Il a pris un coup et tient encore [param reste] coups de ce côté.
signal fissure(reste: int)
signal perce

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const GROUPE := "murs_cassables"
const NOM := "Cassable"
const AU_DESSUS := 3.0      # m de vide taillés plus haut que la courtine
const FISSURE := Color(0.03, 0.035, 0.04)

var reglages: Dictionary
var pan: StaticBody3D

var _coups := {-1: 0, 1: 0}  # par moitié : gauche et droite du contrefort
var _maille: MeshInstance3D
var _entier: Mesh
var _courtine: CollisionShape3D
var _refaits: Array[Node] = []  # collisions, tranches, fissures et gravats posés
var _liens: Array[String] = []
var _trous: Array[Vector2] = []


## Rend [param corps] cassable. null si ce n'est pas un pan droit.
static func rendre_cassable(corps: StaticBody3D, fiche: Dictionary) -> Node:
	var mailles := corps.find_children("*", "MeshInstance3D", true, false)
	var courtine := corps.get_node_or_null("Collision") as CollisionShape3D
	if mailles.size() != 1 or courtine == null or not courtine.shape is BoxShape3D:
		push_warning("mur_cassable.gd : %s n'est pas un pan droit" % corps.name)
		return null
	var mur: Node3D = (load("res://scripts/mur_cassable.gd") as GDScript).new()
	mur.name = NOM
	mur.reglages = fiche
	mur.pan = corps
	mur._maille = mailles[0]
	mur._entier = mailles[0].mesh
	mur._courtine = courtine
	corps.add_child(mur)
	mur.add_to_group(GROUPE)
	return mur


## Le mur cassable que porte ce corps, ou null.
static func de(corps: Node) -> Node:
	return corps.get_node_or_null(NOM) if corps != null else null


## Le mur encore debout entre [param depuis] et [param vers], à [param portee] mètres
## au plus : {"mur", "point"}, vide s'il n'y en a pas ou si autre chose est devant.
static func en_travers(qui: Node3D, depuis: Vector3, vers: Vector3, portee: float, hauteur := 2.0) -> Dictionary:
	var depart := depuis + Vector3.UP * hauteur
	var direction := vers - depuis
	direction.y = 0.0
	var requete := PhysicsRayQueryParameters3D.create(depart,
		depart + direction.limit_length(portee), Calques.DECOR)
	for joueur in qui.get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [joueur.get_rid()]
	var touche := qui.get_world_3d().direct_space_state.intersect_ray(requete)
	var mur := de(touche.get("collider"))
	return {"mur": mur, "point": touche["position"]} if mur != null and not mur.est_perce() else {}


func est_perce() -> bool:
	return _coups.values().any(func(n: int) -> bool: return n >= int(reglages["coups"]))


## Les coups déjà pris par la moitié la plus proche de [param point].
func coups_du_cote(point: Vector3) -> int:
	return _coups[_cote(point)]


func _cote(point: Vector3) -> int:
	return 1 if pan.to_local(point).x >= 0.0 else -1


## [param force] coups d'un choc reçu en [param point], venant de [param direction].
## Renvoie vrai si le mur vient de se percer.
func encaisser(force: int, point: Vector3, direction: Vector3) -> bool:
	var cote := _cote(point)
	var maximum := int(reglages["coups"])
	if force <= 0 or _coups[cote] >= maximum:
		return false
	_coups[cote] = mini(_coups[cote] + force, maximum)
	_refaire()
	var ouvert: bool = _coups[cote] >= maximum
	_eclats(cote, direction, ouvert)
	get_node("/root/Debug").noter("combat", "%s : %s" % [pan.name,
		"percé" if ouvert else "fissuré, encore %d coup(s)" % (maximum - _coups[cote])])
	if ouvert:
		perce.emit()
	else:
		fissure.emit(maximum - _coups[cote])
	return ouvert


## Le mur redevient entier, tout de suite.
func reparer() -> void:
	_coups = {-1: 0, 1: 0}
	_refaire()


# --- Ce qu'on voit et ce qui arrête -------------------------------------------------

func _refaire() -> void:
	for piece in _refaits:
		piece.get_parent().remove_child(piece)  # son nom est repris tout de suite
		piece.queue_free()
	_refaits.clear()
	var volumes: Array[Array] = []
	var trous: Array[Vector2] = []  # largeurs ouvertes au sol, de gauche à droite
	var vers := _maille.global_transform.affine_inverse() * pan.global_transform
	for cote: int in [-1, 1]:
		if _coups[cote] == 0:
			continue
		var part: float = float(_coups[cote]) / int(reglages["coups"])
		var profil := _profil(cote, part)
		volumes.append_array(_volumes(profil, vers))
		_poser(_tranche(profil))
		if part < 1.0:
			_poser(_fissures(cote, part))
		else:
			var centre: float = cote * float(reglages["centre_m"])
			var demi: float = float(reglages["largeur_m"]) / 2.0
			trous.append(Vector2(centre - demi, centre + demi))
			_poser(_gravats(cote))
	_maille.mesh = Decoupe.retirer(_entier, volumes) if not volumes.is_empty() else _entier
	if not volumes.is_empty():
		for s in _entier.get_surface_count():
			_maille.set_surface_override_material(s, _entier.surface_get_material(s))
	_ouvrir_les_collisions(trous)
	_trous = trous
	ouvrir_les_chemins()


func _poser(piece: Node3D) -> void:
	add_child(piece)
	_refaits.append(piece)


## Le bord de l'entaille, de gauche à droite : x le long du pan, y en hauteur.
## [param part] : 1 quand elle atteint le sol.
func _profil(cote: int, part: float) -> PackedVector2Array:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, cote])
	var haut := _taille().y
	var centre: float = cote * float(reglages["centre_m"])
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var bord := demi * (0.35 + 0.65 * part) if part < 1.0 else demi + 0.7
	var fond := haut * (1.0 - 0.75 * part) if part < 1.0 else -0.5
	var points := PackedVector2Array([Vector2(centre - bord, haut)])
	if part >= 1.0:
		# Jusqu'au sol sur toute la largeur du passage, les côtés en dents.
		for hauteur: float in [0.62, 0.3, -0.1]:
			points.append(Vector2(centre - demi - 0.7 * maxf(hauteur, 0.0) + hasard.randf_range(-0.12, 0.0), haut * hauteur))
		for hauteur: float in [-0.1, 0.34, 0.7]:
			points.append(Vector2(centre + demi + 0.7 * maxf(hauteur, 0.0) + hasard.randf_range(0.0, 0.12), haut * hauteur))
	else:
		var pas := 6
		for i in range(1, pas):
			var t := float(i) / pas * 2.0 - 1.0
			var y := lerpf(fond, haut, absf(t)) + hasard.randf_range(-0.35, 0.35)
			points.append(Vector2(centre + t * bord + hasard.randf_range(-0.12, 0.12), clampf(y, 0.6, haut - 0.1)))
	points.append(Vector2(centre + bord, haut))
	return points


func _taille() -> Vector3:
	return (_courtine.shape as BoxShape3D).size


func _volumes(profil: PackedVector2Array, vers: Transform3D) -> Array[Array]:
	var volumes: Array[Array] = []
	var haut := _taille().y + AU_DESSUS
	var epaisseur := _taille().z / 2.0 + 0.4
	for i in profil.size() - 1:
		var a := profil[i]
		var b := profil[i + 1]
		volumes.append(Decoupe.prisme(PackedVector3Array([Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0),
			Vector3(b.x, haut, 0), Vector3(a.x, haut, 0)]), Vector3.BACK, -epaisseur, epaisseur, vers))
	return volumes


# Le modèle est creux : la pierre se voit dans l'épaisseur de l'entaille.
func _tranche(profil: PackedVector2Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := _taille().z / 2.0
	for i in profil.size() - 1:
		var a := profil[i]
		var b := profil[i + 1]
		var normale := Vector3(a.y - b.y, b.x - a.x, 0).normalized()
		for p: Vector3 in [Vector3(a.x, a.y, z), Vector3(a.x, a.y, -z), Vector3(b.x, b.y, -z),
				Vector3(a.x, a.y, z), Vector3(b.x, b.y, -z), Vector3(b.x, b.y, z)]:
			st.set_normal(normale)
			st.add_vertex(p)
	var piece := MeshInstance3D.new()
	piece.name = "Tranche"
	piece.mesh = st.commit()
	piece.material_override = _pierre(0.12)
	return piece


# La pierre du mur, image comprise, plus claire de [param de_plus] : une cassure
# fraîche. Une teinte peut dépasser 1 (ambiance_matieres.gd) : on la multiplie.
func _pierre(de_plus: float) -> BaseMaterial3D:
	var modele := _entier.surface_get_material(0) as BaseMaterial3D
	var matiere: BaseMaterial3D = modele.duplicate() if modele != null else StandardMaterial3D.new()
	var teinte := matiere.albedo_color * (1.0 + de_plus)
	matiere.albedo_color = Color(teinte, 1.0)
	return matiere


# Des traits sombres qui partent de l'entaille, sur les deux faces.
func _fissures(cote: int, part: float) -> MeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, cote, "fissures"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre: float = cote * float(reglages["centre_m"])
	var haut := _taille().y
	var depart := Vector2(centre, haut * (1.0 - 0.75 * part))
	for face: float in [1.0, -1.0]:
		var z := face * (_taille().z / 2.0 + 0.02)
		for i in 7:
			var angle := lerpf(-PI * 0.95, -PI * 0.05, i / 6.0) + hasard.randf_range(-0.15, 0.15)
			var ici := depart
			var large := 0.11
			for k in 5:
				var suite := ici + Vector2(cos(angle), sin(angle)) * hasard.randf_range(0.35, 0.8) * (0.6 + part)
				suite.y = maxf(suite.y, 0.05)
				suite.x = clampf(suite.x, centre - 3.5, centre + 3.5)
				var travers := (suite - ici).orthogonal().normalized() * large / 2.0
				var fin := large * 0.7
				for p: Vector2 in [ici - travers, ici + travers, suite + travers * 0.7,
						ici - travers, suite + travers * 0.7, suite - travers * 0.7]:
					st.set_normal(Vector3(0, 0, face))
					st.add_vertex(Vector3(p.x, p.y, z))
				ici = suite
				large = fin
				angle += hasard.randf_range(-0.7, 0.7)
	var piece := MeshInstance3D.new()
	piece.name = "Fissures"
	piece.mesh = st.commit()
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = FISSURE
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = matiere
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


# Bas dans le passage, plus gros de chaque côté : rien n'y arrête les pieds.
func _gravats(cote: int) -> MultiMeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, cote, "gravats"])
	var centre: float = cote * float(reglages["centre_m"])
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	var bloc := BoxMesh.new()
	bloc.size = Vector3(1.0, 0.7, 0.8)
	tas.mesh = bloc
	tas.instance_count = 46
	for i in tas.instance_count:
		var x := hasard.randf_range(-1.0, 1.0)
		var au_bord := absf(x) > 0.72
		var taille := hasard.randf_range(0.5, 1.0) if au_bord else hasard.randf_range(0.15, 0.32)
		var ou := Vector3(centre + x * (demi + 0.2), taille * 0.2, hasard.randf_range(-2.6, 2.6))
		tas.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(hasard.randf_range(-0.4, 0.4),
			hasard.randf() * TAU, hasard.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * taille), ou))
	var piece := MultiMeshInstance3D.new()
	piece.name = "Gravats"
	piece.multimesh = tas
	piece.material_override = _pierre(0.06)
	return piece


# Des pierres qui sautent dans le sens du coup, et de la poussière.
func _eclats(cote: int, direction: Vector3, ouvert: bool) -> void:
	var ou := Vector3(cote * float(reglages["centre_m"]), _taille().y * (0.45 if ouvert else 0.6), 0)
	var pierres := CPUParticles3D.new()
	var bloc := BoxMesh.new()
	bloc.size = Vector3(0.45, 0.32, 0.38)
	var pierre := _pierre(0.06)
	pierre.uv1_world_triplanar = false  # l'image tourne avec la pierre qui vole
	bloc.material = pierre
	pierres.mesh = bloc
	pierres.amount = 46 if ouvert else 16
	pierres.lifetime = 1.6
	pierres.one_shot = true
	pierres.explosiveness = 0.95
	pierres.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pierres.emission_box_extents = Vector3(float(reglages["largeur_m"]) * (0.45 if ouvert else 0.2), _taille().y * 0.35, 0.6)
	pierres.direction = pan.global_basis.inverse() * direction.normalized() + Vector3.UP * 0.7
	pierres.spread = 35.0
	pierres.gravity = Vector3.DOWN * 16.0
	pierres.initial_velocity_min = 3.0
	pierres.initial_velocity_max = 9.0
	pierres.angular_velocity_min = -300.0
	pierres.angular_velocity_max = 300.0
	pierres.scale_amount_min = 0.4
	pierres.scale_amount_max = 1.5
	pierres.position = ou
	add_child(pierres)
	pierres.finished.connect(pierres.queue_free)
	pierres.emitting = true
	var centre := pan.to_global(ou) - global_position
	var debut := PackedVector3Array()
	var fin := PackedVector3Array()
	for i in 12:
		debut.append(centre + Vector3.DOWN * randf() * ou.y)
		fin.append(debut[i] + Vector3(randf_range(-1, 1), randf_range(-0.2, 0.5), randf_range(-1, 1)) * (3.5 if ouvert else 1.8))
	Effets.poussiere(self, debut, fin, 2.0 if ouvert else 1.2, Effets.POUSSIERE_CLAIRE)


# La courtine devient autant de blocs qu'il en reste.
func _ouvrir_les_collisions(trous: Array[Vector2]) -> void:
	_courtine.disabled = not trous.is_empty()
	if trous.is_empty():
		return
	var taille := _taille()
	var debut := -taille.x / 2.0
	for trou: Vector2 in trous + [Vector2(taille.x / 2.0, taille.x / 2.0)]:
		var bloc := BoxShape3D.new()
		bloc.size = Vector3(trou.x - debut, taille.y, taille.z)
		var forme := CollisionShape3D.new()
		forme.shape = bloc
		forme.position = Vector3((debut + trou.x) / 2.0, taille.y / 2.0, 0)
		pan.add_child(forme)
		_refaits.append(forme)
		debut = trou.y


## Pour les ennemis ordinaires et pour les gros. Une carte des chemins qui vient de
## naître l'appelle aussi (navigation_ennemis.gd).
func ouvrir_les_chemins() -> void:
	var navigations := get_tree().get_nodes_in_group(Navigation.GROUPE)
	for navigation: Node in navigations:
		for cle in _liens:
			navigation.delier(cle)
	_liens.clear()
	var bord := Vector3(0, 0, _taille().z / 2.0)
	for trou: Vector2 in _trous:
		for part: float in [0.3, 0.5, 0.7]:
			var x := Vector3(lerpf(trou.x, trou.y, part), 0, 0)
			var cle := "%s %.1f" % [pan.get_path(), x.x]
			_liens.append(cle)
			for navigation: Node in navigations:
				navigation.relier(cle, pan.to_global(x - bord), pan.to_global(x + bord))
