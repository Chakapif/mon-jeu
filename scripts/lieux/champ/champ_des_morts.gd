extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## champ_des_morts.gd — Un vieux champ de bataille : les morts dorment sous terre et se relèvent
## =============================================================================
## Ni tente, ni feu, ni caisse : des armes plantées, des boucliers tombés, des os, des tombes
## ouvertes (« modeles », « pieces » et « tombes » de la fiche, decor_de_lieu.gd). Les ennemis
## qui ont leur poste dans le champ (« rayon_m ») y sont couchés sous terre : on ne les vise
## pas, ils ne bougent pas. Le héros à moins de leur distance de vue plus « avance_m », ou un
## coup reçu, et ils se relèvent du sol en « sortie_s » (le geste des gardes du tumulus) ;
## debout, ils sont des ennemis comme avant. Leur nombre, leur place et leur combat ne
## changent pas. Recréés par la bulle des ennemis, ils sont recouchés.
##
## Le grand champ pose les petits : « autres », une fiche chacun dans data/lieux_vivants/.
## Au journal : le champ posé, chaque mort couché, chaque mort qui se relève, où et pourquoi.

const DecorDeLieu := preload("res://scripts/lieux/decor/decor_de_lieu.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Tertre := preload("res://scripts/lieux/tertre.gd")
const SCENE := "res://scenes/lieux/champ_des_morts.tscn"
const TOMBES := &"tombes_ouvertes"
const COUCHE := &"champ_des_morts"   # méta : le champ où il est couché ("" : hors des champs)

var decor: DecorDeLieu
## Ceux qui sont sous terre ou en train d'en sortir : ennemi -> {"pv", "calque", "sort"}.
var couches := {}

var _cherche_dans := 0.0
const ROUILLE := Color(0.62, 0.42, 0.30)  # ce qui reste de leur couleur
static var _rouillees := {}  # matière -> la même, rouillée


func _preparer() -> void:
	decor = DecorDeLieu.new()
	add_child(decor)
	decor.poser(fiche)
	_user_les_armes()
	for tombe: Array in fiche.get("tombes", []):
		var terre := Tertre.new({"rayon": tombe[2], "plat": tombe[2] * 0.3, "haut": tombe[3]})
		terre.name = "TombeOuverte"
		terre.add_to_group(TOMBES)
		decor.add_child(terre)
		terre.position = Vector3(tombe[0], decor.sol_ici(tombe[0], tombe[1]), tombe[1])
	noter("posé en %s : %d pièces, %d tombes ouvertes, ni tente ni feu ni caisse" % [
		get_node("/root/Debug").lieu(global_position), decor.pieces.size(), fiche.get("tombes", []).size()])
	for autre: String in fiche.get("autres", []):
		var petit: Node3D = (load(SCENE) as PackedScene).instantiate()
		petit.id = autre
		petit.name = autre.to_pascal_case()
		get_parent().add_child.call_deferred(petit)


func _vivre(delta: float) -> void:
	_cherche_dans -= delta
	if _cherche_dans <= 0.0:
		_cherche_dans = float(fiche["cherche_toutes_les_s"])
		_coucher_les_nouveaux()
	for mort in couches.keys():  # sans type : un mort libéré par la bulle y reste un instant
		if not is_instance_valid(mort):
			couches.erase(mort)
			continue
		var c: Dictionary = couches[mort]
		if c["sort"]:
			continue
		var pourquoi := _pourquoi_se_lever(mort, c)
		if pourquoi != "":
			_relever(mort, pourquoi)


# --- Sous terre ------------------------------------------------------------------------

## Un squelette dont le poste est en [param point] dort sous terre dans un des champs posés.
static func y_dort(arbre: SceneTree, point: Vector3, id_pnj: String) -> bool:
	if not id_pnj.begins_with("squelette"):
		return false
	for lieu: Node3D in arbre.get_nodes_in_group(GROUPE):
		if lieu.get("couches") != null and Vector2(point.x - lieu.global_position.x,
				point.z - lieu.global_position.z).length() <= float(lieu.fiche["rayon_m"]):
			return true
	return false


func _coucher_les_nouveaux() -> void:
	var rayon := float(fiche["rayon_m"])
	for mort: Node in get_tree().get_nodes_in_group("ennemis"):
		if mort.has_meta(COUCHE) or not mort is CharacterBody3D or not mort.has_method("est_vivant"):
			continue
		# Son poste, pas l'endroit où il est : une vague qui traverse le champ ne s'y couche pas.
		if mort.get("poste") == null or mort.get("marche") != null:
			continue  # une cible sans poste (dragon), ou de passage
		var ici: Vector3 = mort.get("poste")
		if Vector2(ici.x - global_position.x, ici.z - global_position.z).length() > rayon:
			continue  # un autre champ peut le prendre
		mort.set_meta(COUCHE, id)
		if mort.est_vivant() and not str(mort.get("id_pnj")).begins_with("squelette"):
			noter("%s (%s) reste debout en %s : ce n'est pas un squelette" % [mort.name, mort.get("id_pnj"), get_node("/root/Debug").lieu(ici)])
		elif mort.est_vivant():
			_coucher(mort as CharacterBody3D)


func _coucher(mort: CharacterBody3D) -> void:
	couches[mort] = {"pv": mort.personnage.obtenir_pv(), "calque": mort.collision_layer, "sort": false}
	mort.add_to_group(Coulisses.GROUPE)
	mort.set_physics_process(false)
	mort.velocity = Vector3.ZERO
	mort.collision_layer = 0
	mort.modele_racine.position.y = -float(fiche["sous_terre_m"])
	mort.mort.connect(_sur_la_mort.bind(mort), CONNECT_ONE_SHOT)
	noter("%s (%s) couché sous terre en %s, se relèvera le héros à %.0f m" % [mort.name, mort.id_pnj,
		get_node("/root/Debug").lieu(mort.global_position), _reveil_m(mort)])


func _reveil_m(mort: Node) -> float:
	return float(mort.get("distance_detection")) + float(fiche["avance_m"])


## "" tant qu'il dort.
func _pourquoi_se_lever(mort: Node, c: Dictionary) -> String:
	if mort.personnage.obtenir_pv() < int(c["pv"]):
		return "frappé sous terre (%d → %d PV)" % [c["pv"], mort.personnage.obtenir_pv()]
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var ecart := Vector2(joueur.global_position.x - mort.global_position.x, joueur.global_position.z - mort.global_position.z).length()
		if ecart <= _reveil_m(mort):
			return "le héros à %.1f m" % ecart
	return ""


func _relever(mort: CharacterBody3D, pourquoi: String) -> void:
	couches[mort]["sort"] = true
	var duree := float(fiche["sortie_s"])
	noter("%s (%s) se relève du sol en %s : %s ; debout dans %.1f s" % [mort.name, mort.id_pnj,
		get_node("/root/Debug").lieu(mort.global_position), pourquoi, duree])
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(str(fiche.get("son", "porte_ouvre")), mort.global_position)
	var sortie := mort.create_tween()
	sortie.tween_property(mort.modele_racine, "position:y", 0.0, duree).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	sortie.tween_callback(_debout.bind(mort))


func _debout(mort: CharacterBody3D) -> void:
	if not couches.has(mort) or not mort.est_vivant():
		return
	_rendre(mort)
	mort.set_physics_process(true)
	noter("%s (%s) debout en %s : il peut être visé" % [mort.name, mort.id_pnj, get_node("/root/Debug").lieu(mort.global_position)])


## Tué sous terre (un coup qui ne vise pas, une commande) : son corps tombe au-dessus du sol.
func _sur_la_mort(mort: CharacterBody3D) -> void:
	if not couches.has(mort):
		return
	var sortait: bool = couches[mort]["sort"]
	_rendre(mort)
	noter("%s (%s) mort %s, en %s : il ne s'est pas relevé" % [mort.name, mort.id_pnj,
		"en sortant du sol" if sortait else "sous terre", get_node("/root/Debug").lieu(mort.global_position)])


func _rendre(mort: CharacterBody3D) -> void:
	mort.collision_layer = couches[mort]["calque"]
	mort.modele_racine.position.y = 0.0
	mort.remove_from_group(Coulisses.GROUPE)
	couches.erase(mort)


# --- Les armes ------------------------------------------------------------------------

## Toutes : de petites choses, vues jusqu'à « vu_m », sans ombre, avec moins de détails dès qu'on
## s'éloigne (« details » : 1, comme les autres modèles). Celles de « usees » : la rouille et la
## terre teintent leurs matières, sans rien dessiner de plus.
func _user_les_armes() -> void:
	var usees: Array = fiche.get("usees", [])
	for i in decor.pieces.size():  # dans l'ordre de la fiche : les noms en double sont changés
		var piece: Node3D = decor.pieces[i]
		for maille: GeometryInstance3D in piece.find_children("*", "GeometryInstance3D", true, false):
			maille.visibility_range_end = float(fiche["vu_m"])
			maille.lod_bias = float(fiche["details"])
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if str(fiche["pieces"][i]["modele"]) in usees:
			for maille: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
				for j in maille.mesh.get_surface_count():
					var matiere := maille.get_active_material(j) as BaseMaterial3D
					if matiere != null:
						maille.set_surface_override_material(j, rouillee(matiere))


## [param matiere], rouillée et terreuse ; une seule copie pour toutes les armes pareilles.
static func rouillee(matiere: BaseMaterial3D) -> BaseMaterial3D:
	if not _rouillees.has(matiere):
		var usee := matiere.duplicate() as BaseMaterial3D
		usee.albedo_color = matiere.albedo_color * ROUILLE
		usee.metallic *= 0.3
		usee.roughness_texture = null
		usee.roughness = 1.0
		_rouillees[matiere] = usee
	return _rouillees[matiere]
