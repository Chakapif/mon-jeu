extends Node
## =============================================================================
## decor_brise.gd — Le petit décor qu'un géant fait éclater, et qui revient plus tard
## =============================================================================
##     var decor := DecorBrise.de(elephant)
##     decor.casser(corps, forme, vers)
## Système « elephant_demolit » (carte d'essai), appelé par demolisseur.gd. Ne se casse que ce
## qui est nommé dans data/elephant_demolit.json (« objets ») : étals, mannequins de bois,
## charrette, clôture, petits rochers. Un corps qui porte un script est plus qu'un décor
## (coffre, personnage, pièce de la maison, porte) : jamais touché, même s'il en a le nom.
##
## Un nœud par carte. Il garde ce qui est cassé : l'éléphant mort, tout revient quand même.
## « par_morceau » : chaque collision du corps est un morceau à part (les pans d'une clôture).

const Arbres := preload("res://scripts/arbres.gd")
const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Debris := preload("res://scripts/debris.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const DONNEES := "res://scripts/bdd/data/elephant_demolit.json"
const NOM := "DecorBrise"
const MARGE := 0.12  # m autour d'une collision : le bois de ce pan de clôture

static var _reglages := {}

var _brises := {}  # corps, ou collision si « par_morceau » -> voir casser()
var _a_ouvrir := {}  # pour la carte des chemins des autres ennemis
var _ouvre_dans := 0.0


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	return _reglages


## Sa ligne dans « objets », {} s'il ne se casse pas.
static func fiche_de(corps: Object) -> Dictionary:
	if not corps is StaticBody3D or corps.get_script() != null:
		return {}
	for fiche: Dictionary in reglages()["objets"]:
		if String((corps as Node).name).begins_with(fiche["debut"]):
			return fiche
	return {}


static func de(noeud: Node) -> Node:
	var racine: Node = noeud.get_tree().current_scene if noeud.get_tree().current_scene != null else noeud.get_parent()
	var la := racine.get_node_or_null(NOM)
	if la == null:
		la = (load("res://scripts/decor_brise.gd") as GDScript).new()
		la.name = NOM
		racine.add_child(la)
	return la


## La carte des chemins de l'éléphant passe à travers : elle est lue pendant qu'ils sont cachés.
static func cacher_aux_chemins(racine: Node, caches: bool) -> void:
	for corps: StaticBody3D in racine.find_children("*", "StaticBody3D", true, false):
		if fiche_de(corps).is_empty():
			continue
		if caches:
			corps.set_meta("calque_d_avant", corps.collision_layer)
			corps.collision_layer = 0
		elif corps.has_meta("calque_d_avant"):
			corps.collision_layer = corps.get_meta("calque_d_avant")
			corps.remove_meta("calque_d_avant")


## Fait éclater ce corps, ou seulement [param forme] s'il se casse par morceaux. Faux s'il
## ne se casse pas, ou s'il l'est déjà.
func casser(corps: StaticBody3D, forme: CollisionShape3D, vers: Vector3) -> bool:
	var fiche := fiche_de(corps)
	var par_morceau: bool = fiche.get("par_morceau", false)
	var cle: Node3D = forme if par_morceau else corps
	if fiche.is_empty() or _brises.has(cle):
		return false
	var formes: Array = [forme]
	if not par_morceau:
		formes = corps.find_children("*", "CollisionShape3D", true, false).filter(func(f: CollisionShape3D) -> bool: return not f.disabled)
	var zone := AABB()
	for une: CollisionShape3D in formes:
		var boite := une.global_transform * une.shape.get_debug_mesh().get_aabb()
		zone = boite if zone.size == Vector3.ZERO else zone.merge(boite)
		une.set_deferred("disabled", true)
	var brise := {"reste": float(reglages()["revient_s"]), "corps": corps, "formes": formes, "zone": zone, "caches": [], "coupes": {}}
	_brises[cle] = brise
	var morceaux := _detacher_un_pan(forme, brise) if par_morceau else _detacher_tout(corps, brise)
	var scene := get_parent() as Node3D
	Debris.lancer(scene, morceaux, zone, vers, fiche["matiere"], reglages()["debris"])
	Poussiere.souffler(scene, scene.to_local(zone.get_center()), zone.size / 2.0, 12, 1.5, vers.normalized() * 1.5, 2.2,
		Poussiere.PIERRE if fiche["matiere"] == "pierre" else Poussiere.TERRE)
	var sons := get_node_or_null("/root/Sons")
	if sons != null and fiche["matiere"] != "feuilles":
		sons.jouer("rocher_casse" if fiche["matiere"] == "pierre" else "coupe_bois", zone.get_center())
	_a_ouvrir[cle] = {"centre": Vector3(zone.get_center().x, zone.position.y, zone.get_center().z),
		"rayon": Vector2(zone.size.x, zone.size.z).length() / 2.0}
	_ouvre_dans = float(reglages()["chemins_apres_s"])
	get_node("/root/Debug").noter("elephant", "%s brisé, en %s : %s, %d morceau(x), revient dans %.0f s" % [corps.name,
		get_node("/root/Debug").lieu(zone.get_center()), fiche["matiere"], morceaux.size(), brise["reste"]])
	return true


## Cassé, et pas encore revenu.
func est_brise(cle: Node3D) -> bool:
	return _brises.has(cle)


# Les vrais modèles de l'objet : ce sont eux qui volent. Les plus gros d'abord.
func _detacher_tout(corps: StaticBody3D, brise: Dictionary) -> Array:
	var source: Node3D = corps
	if corps.has_meta(Arbres.DESSIN):  # dessiné par nature.gd
		source = Arbres.detacher(corps, get_parent())
		brise["caches"] = source.get_meta("caches")
	var morceaux: Array = []
	for maille: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh != null and maille.is_visible_in_tree():
			morceaux.append(_morceau(maille, maille.mesh))
	if source == corps:
		brise["visible"] = corps.visible
		corps.visible = false
	else:
		source.queue_free()
	morceaux.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["volume"] > b["volume"])
	return morceaux.slice(0, int(reglages()["debris"]["modeles"]))


# Le bois qui est autour de cette collision-là ; le reste de la clôture tient.
func _detacher_un_pan(forme: CollisionShape3D, brise: Dictionary) -> Array:
	var morceaux: Array = []
	for maille: MeshInstance3D in brise["corps"].find_children("*", "MeshInstance3D", true, false):
		if maille.mesh == null:
			continue
		var ici: AABB = maille.global_transform.affine_inverse() * forme.global_transform * forme.shape.get_debug_mesh().get_aabb().grow(MARGE)
		if not ici.intersects(maille.mesh.get_aabb()):
			continue
		var pan := Decoupe.trier(maille.mesh, ici, true)
		if pan.get_surface_count() == 0:
			continue
		var morceau := _morceau(maille, pan)
		morceau["boite"] = _boite_dessinee(pan)
		morceaux.append(morceau)
		brise["coupes"][maille] = ici
		if not maille.has_meta("entier"):
			maille.set_meta("entier", maille.mesh)
		_retailler(maille)
	return morceaux


# Decoupe.trier() garde tous les points du modèle : sa boîte à lui serait celle de toute la clôture.
static func _boite_dessinee(maillage: Mesh) -> AABB:
	var points := maillage.get_faces()
	var boite := AABB(points[0], Vector3.ZERO)
	for point in points:
		boite = boite.expand(point)
	return boite


func _morceau(maille: MeshInstance3D, maillage: Mesh) -> Dictionary:
	var matieres: Array = []
	for s in maillage.get_surface_count():
		if maille.material_override != null:
			matieres.append(maille.material_override)
		else:
			matieres.append(maille.get_surface_override_material(s) if s < maille.get_surface_override_material_count() else null)
	return {"maillage": maillage, "repere": maille.global_transform, "matieres": matieres,
		"volume": (maille.global_transform * maillage.get_aabb()).get_volume()}


# Le modèle entier, moins chaque pan encore cassé.
func _retailler(maille: MeshInstance3D) -> void:
	var maillage: Mesh = maille.get_meta("entier")
	for brise: Dictionary in _brises.values():
		if brise["coupes"].has(maille):
			maillage = Decoupe.trier(maillage, brise["coupes"][maille], false)
	maille.mesh = maillage


func _physics_process(delta: float) -> void:
	if not _a_ouvrir.is_empty():
		_ouvre_dans -= delta
		if _ouvre_dans <= 0.0:
			Navigation.pour(self).ouvrir_ensemble(_a_ouvrir.duplicate())
			_a_ouvrir.clear()
	for cle: Node3D in _brises.keys():
		var brise: Dictionary = _brises[cle]
		brise["reste"] -= delta
		if brise["reste"] > 0.0:
			continue
		if _occupe(brise["zone"]):
			brise["reste"] = 5.0
			get_node("/root/Debug").noter("elephant", "%s attend pour revenir : quelqu'un est dessus, en %s" % [
				brise["corps"].name, get_node("/root/Debug").lieu(brise["zone"].get_center())])
		else:
			_remettre(cle)


# Un marchand à côté de son étal ne compte pas : il y est toujours.
func _occupe(zone: AABB) -> bool:
	return (get_tree().get_nodes_in_group("joueur") + get_tree().get_nodes_in_group("ennemis")).any(func(un: Node3D) -> bool:
		return zone.grow(1.0 + float(un.get("rayon_corps") if "rayon_corps" in un else 0.0)).has_point(un.global_position))


func _remettre(cle: Node3D) -> void:
	var brise: Dictionary = _brises[cle]
	_brises.erase(cle)
	_a_ouvrir.erase(cle)
	for forme: CollisionShape3D in brise["formes"]:
		forme.set_deferred("disabled", false)
	if brise.has("visible"):
		brise["corps"].visible = brise["visible"]
	Arbres.remettre(brise["caches"])
	for maille: MeshInstance3D in brise["coupes"]:
		_retailler(maille)
	Navigation.pour(self).refermer(cle)
	get_node("/root/Debug").noter("elephant", "%s est revenu, en %s" % [brise["corps"].name, get_node("/root/Debug").lieu(brise["zone"].get_center())])


# Les dessins de nature.gd sont partagés : on les rend intacts.
func _exit_tree() -> void:
	for brise: Dictionary in _brises.values():
		Arbres.remettre(brise["caches"])
