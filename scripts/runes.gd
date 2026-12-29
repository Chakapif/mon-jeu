extends Node
## =============================================================================
## runes.gd — Les runes gravées sur les gestes du héros : dash, parade, saut
## =============================================================================
## Créé par metiers.gd. Une rune, c'est un geste et un élément : le givre gèle le sol,
## la foudre frappe le plus proche, la terre repousse. Elle part là où le geste se fait,
## puis se repose. Pure (tracée sans faute), elle porte plus loin ou frappe plus fort.
##
## Gardées dans le « compte » de la sauvegarde, avec la manche où elles ont été gravées :
## le savoir du graveur reste après la mort, pas ses runes.
## Réglages : data/metiers.json, « graveur ».
##
##     const Runes := preload("res://scripts/runes.gd")
##     Runes.lire(self)   # {"dash": {"element": "givre", "pure": true}}

const Metiers := preload("res://scripts/metiers.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const EffetsObjets := preload("res://scripts/effets_objets.gd")
const GesteTrace := preload("res://scripts/geste_trace.gd")
const Calques := preload("res://scripts/calques.gd")
const COMPTE := "runes"
const DASHS := ["dash", "esquive"]     # effets de capacités qui sont un dash
const HAUTEUR := Vector3(0.0, 1.0, 0.0)
const HAUTEUR_MAX := 3.0
const SIGNE_S := 1.1                   # la rune reste au sol, puis s'efface
const EFFETS_MAX := 12                 # effets_objets.gd

signal partie(geste: String, element: String, touches: int)

var _joueur: CharacterBody3D
var _repos := {}       # geste -> secondes
var _en_l_air := 0.0
var _plus_haut := 0.0  # vitesse de montée au départ du saut
var _gels: Array = []  # sols gelés : {"point", "rayon", "reste", "pris"}


func _init() -> void:
	name = "Runes"


func configurer(joueur: CharacterBody3D) -> void:
	_joueur = joueur
	var combat := joueur.get_node_or_null("CombatJoueur")
	if combat == null:
		return
	combat.capacite_appliquee.connect(func(capacite: Dictionary) -> void:
		if capacite.get("effet", "") in DASHS:
			declencher("dash"))
	combat.coup_pare.connect(declencher.bind("parade"))


# --- Ce qui est gravé ---------------------------------------------------------------

## Les runes de cette manche, dans l'ordre où elles ont été gravées.
static func lire(depuis: Node) -> Dictionary:
	var sauvegarde := depuis.get_node("/root/Sauvegarde")
	var lues = sauvegarde.compte.get(COMPTE)
	if not lues is Dictionary or int(lues.get("manche", 0)) != sauvegarde.manche() or not lues.get("gestes") is Dictionary:
		return {}
	var elements: Dictionary = Metiers.reglages("graveur")["elements"]
	var bonnes := {}
	for geste: String in lues["gestes"]:
		var une = lues["gestes"][geste]
		if une is Dictionary and elements.has(une.get("element")) and Metiers.reglages("graveur")["gestes"].has(geste):
			bonnes[geste] = {"element": une["element"], "pure": une.get("pure") == true}
	return bonnes


## Grave une rune. Au-delà de [param places], la plus ancienne s'efface.
static func graver(depuis: Node, geste: String, element: String, pure: bool, places: int) -> void:
	var toutes := lire(depuis)
	toutes.erase(geste)
	while toutes.size() >= places:
		toutes.erase(toutes.keys()[0])
	toutes[geste] = {"element": element, "pure": pure}
	var sauvegarde := depuis.get_node("/root/Sauvegarde")
	sauvegarde.compte[COMPTE] = {"manche": sauvegarde.manche(), "gestes": toutes}
	sauvegarde.demander_sauvegarde()


# --- Quand elle part ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	for geste: String in _repos.keys():
		_repos[geste] -= delta
		if _repos[geste] <= 0.0:
			_repos.erase(geste)
	_suivre_le_saut(delta)
	for gel: Dictionary in _gels:
		gel["reste"] -= delta
		_geler(gel)
	_gels = _gels.filter(func(gel: Dictionary) -> bool: return gel["reste"] > 0.0)


# Un vrai saut : il a pris son élan, et n'est pas juste descendu d'une marche.
func _suivre_le_saut(delta: float) -> void:
	if not _joueur.is_on_floor():
		_en_l_air += delta
		_plus_haut = maxf(_plus_haut, _joueur.velocity.y)
		return
	if _en_l_air >= float(Metiers.reglages("graveur")["saut_min_s"]) and _plus_haut > 1.0:
		declencher("saut")
	_en_l_air = 0.0
	_plus_haut = 0.0


func en_repos(geste: String) -> bool:
	return _repos.has(geste)


## Renvoie faux s'il n'y a pas de rune là, ou si elle se repose.
func declencher(geste: String) -> bool:
	var une: Dictionary = lire(self).get(geste, {})
	if une.is_empty() or en_repos(geste) or not get_node("/root/Joueur").personnage.est_vivant():
		return false
	var fiche: Dictionary = Metiers.reglages("graveur")["elements"][une["element"]]
	_repos[geste] = float(fiche["repos_s"])
	var ici := _joueur.global_position
	var force := float(fiche["pure"]) if une["pure"] else 1.0
	var touches := 0
	match une["element"]:
		"givre":
			touches = _givre(ici, fiche, force)
		"foudre":
			touches = _foudre(ici, fiche, force)
		"terre":
			touches = _terre(ici, fiche, force)
	_montrer_la_rune(ici, une["element"], geste)
	get_node("/root/Debug").noter("metier", "rune partie : %s de %s%s, %d touché(s)" % [
		geste, une["element"], " pure" if une["pure"] else "", touches])
	partie.emit(geste, une["element"], touches)
	return true


# --- Les trois éléments -----------------------------------------------------------------

func _ennemis(point: Vector3, rayon: float) -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.has_method("est_vivant") and e.est_vivant() and absf(e.global_position.y - point.y) < HAUTEUR_MAX \
			and Explosion.distance_au_corps(point + HAUTEUR, e) <= rayon)


func _givre(point: Vector3, fiche: Dictionary, force: float) -> int:
	var rayon := float(fiche["rayon_m"]) * force
	var duree := float(fiche["duree_s"])
	EffetsObjets.montrer(get_parent(), {"effet": "givre", "rayon": rayon, "couleur": fiche["couleur"],
		"ralentir_s": duree, "immobiliser_s": 0.0}, point, EFFETS_MAX)
	get_node("/root/Sons").jouer("glace", point)
	var gel := {"point": point, "rayon": rayon, "reste": duree, "pris": [], "fiche": fiche}
	_gels.append(gel)
	_geler(gel)
	return gel["pris"].size()


# Chaque ennemi n'est pris qu'une fois par plaque, même s'il en sort et y revient.
func _geler(gel: Dictionary) -> void:
	for ennemi: Node3D in _ennemis(gel["point"], gel["rayon"]):
		if ennemi.get_instance_id() in gel["pris"]:
			continue
		gel["pris"].append(ennemi.get_instance_id())
		var controles := Controles.de(ennemi)
		if controles != null:
			controles.ralentir(float(gel["fiche"]["reste_de_vitesse"]), float(gel["fiche"]["ralenti_s"]))


func _foudre(point: Vector3, fiche: Dictionary, force: float) -> int:
	var cible: Node3D = null
	for ennemi: Node3D in _ennemis(point, float(fiche["rayon_m"])):
		if Explosion.voit(_monde(), point + HAUTEUR, ennemi.global_position + HAUTEUR, ennemi) and (cible == null
				or Explosion.distance_au_corps(point + HAUTEUR, ennemi) < Explosion.distance_au_corps(point + HAUTEUR, cible)):
			cible = ennemi
	if cible == null:
		return 0
	var foudre := Catalogue.obtenir_capacite("foudre")
	var heros: Personnage = get_node("/root/Joueur").personnage
	Effets.eclair(_monde(), point + HAUTEUR, cible.global_position + HAUTEUR, str(foudre.get("effet_visuel", "")), cible)
	get_node("/root/Sons").jouer("foudre", point)
	get_node("/root/Debug").annoncer_coup("foudre")  # le même élément : résistances, et dépeçage
	Explosion.blesser(cible, roundi(heros.degats_portes(int(foudre["degats"]), 0, heros.caracteristique_de(foudre))
		* float(fiche["part_de_la_foudre"]) * force))
	return 1


func _terre(point: Vector3, fiche: Dictionary, force: float) -> int:
	var rayon := float(fiche["rayon_m"]) * force
	EffetsObjets.montrer(get_parent(), {"effet": "repousser", "rayon": rayon, "couleur": fiche["couleur"]}, point, EFFETS_MAX)
	get_node("/root/Sons").jouer("choc", point)
	var pris := _ennemis(point, rayon)
	for ennemi: Node3D in pris:
		Controles.appliquer(ennemi, {"recul": float(fiche["recul_m"])}, ennemi.global_position - point)
	return pris.size()


func _monde() -> Node3D:
	return get_parent() as Node3D


# --- La rune au sol -----------------------------------------------------------------------

# Celle que le joueur a tracée, à ses pieds, couchée sur la pente.
func _montrer_la_rune(point: Vector3, element: String, geste: String) -> void:
	var reglages := Metiers.reglages("graveur")
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = Color(str(reglages["elements"][element]["couleur"]))
	var signe := MeshInstance3D.new()
	signe.name = "RuneAuSol"
	signe.mesh = dessin(rune_de(element, geste), 1.1, 0.075)
	signe.material_override = matiere
	signe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(signe)
	var haut := Vector3.UP
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP, point + Vector3.DOWN * 4.0, Calques.DECOR, [_joueur.get_rid()]))
	if not touche.is_empty():
		haut = touche["normal"]
		point = touche["position"]
	var devant := _joueur.get_node("Knight").global_basis.z.slide(haut).normalized() as Vector3
	signe.global_transform = Transform3D(Basis(haut.cross(devant), haut, devant), point + haut * 0.07)
	var fin := signe.create_tween()
	fin.tween_property(matiere, "albedo_color:a", 0.0, SIGNE_S).set_ease(Tween.EASE_IN)
	fin.tween_callback(signe.queue_free)


## Les points d'une rune : ceux de l'élément, puis ceux du geste.
static func rune_de(element: String, geste: String) -> Array:
	var reglages := Metiers.reglages("graveur")
	return reglages["elements"][element]["traits"] + reglages["gestes"][geste]["traits"]


## Une rune à plat, le haut vers l'avant (+Z) : des rubans de [param large] mètres.
static func dessin(rune: Array, rayon: float, large: float) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, rune.size()):
		var a := GesteTrace.place(int(rune[i - 1])) * -rayon
		var b := GesteTrace.place(int(rune[i])) * -rayon
		var bord := (b - a).orthogonal().normalized() * large / 2.0
		var long := (b - a).normalized() * large / 2.0
		for coin: Vector2 in [a - long - bord, b + long - bord, b + long + bord, a - long - bord, b + long + bord, a - long + bord]:
			outil.add_vertex(Vector3(coin.x, 0.0, coin.y))
	return outil.commit()
