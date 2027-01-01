extends Node
## =============================================================================
## corps_au_sol.gd — Le corps d'un ennemi attend qu'on l'ait fouillé
## =============================================================================
## Système « corps_au_sol » (data/systemes.json), réservé à la carte d'essai. Réglages :
## data/corps_au_sol.json. ennemi.gd lui confie chaque mort (suivre()) :
##  - il reste jusqu'à ce que son butin soit entièrement ramassé, cinq minutes au plus ;
##    vidé, il part « duree_cadavre_fouille » secondes après, comme avant (butin.json) ;
##  - sans butin, cinq minutes aussi, mais au-delà de « corps_max » corps, les plus anciens
##    sans butin partent d'abord. Un corps qui porte quelque chose ne part jamais pour cela ;
##  - tombé dans le vide ou resté en l'air, il est posé là où l'on peut aller ;
##  - son geste de mort fini, il est figé : ni calcul, ni collision, ni animation ;
##  - son signe de butin ne se montre que si le corps est en vue (rien du décor entre la
##    caméra et lui) ou à moins de « signe_en_vue_m » du héros : pas d'étoiles à travers
##    les murs.
## Les boss et les gardiens ont leur propre attente, sans limite (corps_boss.gd).
##
## Ceux qui retiraient les corps (vagues, bulle, réapparition) demandent garde().

const SigneButin := preload("res://scripts/signe_butin.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const SYSTEME := "corps_au_sol"
const CHEMIN := "res://scripts/bdd/data/corps_au_sol.json"
const GARDE := &"corps_garde"
const PAS := 0.25            # s entre deux tours
const GESTE_MIN := 1.0       # s : le geste de mort et les os qui volent
const GESTE_MAX := 10.0      # s : au-delà, figé même si une animation tourne en rond
const EN_L_AIR := 1.5        # m au-dessus du sol
const TROP_BAS := 30.0       # m : plus bas que cela, il est tombé dans le vide


class Corps:
	var reste: float
	var age := 0.0
	var pose := false
	var fige := false
	var raison := "retiré avec ce qui l'entourait"


var _reglages: Dictionary
var _corps := {}  # nœud -> Corps, le plus ancien d'abord
var _attente := 0.0
var _caches_notes := -1  # signes cachés à la dernière ligne du journal
# Gardé : en quittant la carte, ce nœud s'en va avant les corps et ne trouve plus rien.
var _debug: Node


## Vrai si ce corps est gardé ici : que personne d'autre ne le retire.
static func garde(corps: Node) -> bool:
	return corps.has_meta(GARDE)


func _ready() -> void:
	name = "CorpsAuSol"
	add_to_group("corps_au_sol")
	_debug = get_node("/root/Debug")
	_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Appelé par ennemi.gd à la mort, son butin déjà tiré.
func suivre(ennemi: Node3D) -> void:
	if garde(ennemi) or not is_finite(ennemi.duree_cadavre) or not ennemi.donnees.get("boss", {}).is_empty():
		return
	ennemi.set_meta(GARDE, true)
	ennemi.duree_cadavre = float(_reglages["duree_s"])
	var corps := Corps.new()
	corps.reste = ennemi.duree_cadavre
	_corps[ennemi] = corps
	ennemi.butin_pris.connect(_sur_butin_pris.bind(ennemi))
	ennemi.tree_exiting.connect(_sur_depart.bind(ennemi))


## Combien de corps sont gardés en ce moment.
func combien() -> int:
	return _corps.size()


func _physics_process(delta: float) -> void:
	_attente += delta
	if _attente >= PAS:
		avancer(_attente)
		_attente = 0.0


## [param secondes] de plus pour tous les corps.
func avancer(secondes: float) -> void:
	for noeud: Variant in _corps.keys():
		if not is_instance_valid(noeud) or noeud.is_queued_for_deletion():
			_corps.erase(noeud)
			continue
		var corps: Corps = _corps[noeud]
		corps.age += secondes
		if not corps.pose:
			corps.pose = true
			noeud.name = "Corps_%s" % noeud.name  # son remplaçant prend son nom
			_poser_a_portee(noeud)
			_voir_de_moins_loin(noeud)
		if not corps.fige:
			_figer(noeud, corps)
		_montrer_si_en_vue(noeud)
		if noeud.has_method("garde_l_objet_vole") and noeud.garde_l_objet_vole():
			continue  # l'objet du joueur attend aussi longtemps qu'il faut (voleur.gd)
		corps.reste -= secondes
		if corps.reste <= 0.0:
			_retirer(noeud, "%d s passées" % roundi(corps.age))
	_limiter()
	_noter_les_caches()


func _sur_butin_pris(noeud: Node3D) -> void:
	if _corps.has(noeud):
		_corps[noeud].reste = minf(_corps[noeud].reste, noeud.duree_cadavre)


# Trop de corps : les plus anciens sans butin.
func _limiter() -> void:
	var en_trop := _corps.size() - int(_reglages["corps_max"])
	for noeud: Node3D in _corps.keys():
		if en_trop <= 0:
			return
		if noeud.butin.is_empty():
			_retirer(noeud, "trop de corps")
			en_trop -= 1


func _retirer(noeud: Node3D, raison: String) -> void:
	_corps[noeud].raison = raison
	noeud.remove_from_group("ennemis")
	_sur_depart(noeud)
	noeud.queue_free()


# Retiré ici, ou par autre chose : la carte quittée, par exemple. Une ligne au journal,
# seulement si du butin se perd.
func _sur_depart(noeud: Node3D) -> void:
	if not _corps.has(noeud):
		return
	var corps: Corps = _corps[noeud]
	_corps.erase(noeud)
	if noeud.butin.is_empty():
		return
	var perdus: Array = ([noeud.butin] + noeud.autres_butins).map(func(objet: Dictionary) -> String:
		return "%s %s ×%d" % [objet["id"], objet["rarete"], int(objet.get("quantite", 1))])
	_debug.noter("butin", "disparu sans être pris : %s, sur %s (%s)" % [
		", ".join(perdus), _debug.id_et_lieu(noeud), corps.raison])


# --- Le corps lui-même ---------------------------------------------------------------

# « process_mode » coupé : Godot retire aussi le corps de la physique.
func _figer(noeud: Node3D, corps: Corps) -> void:
	if corps.age < GESTE_MIN or (noeud.lecteur != null and noeud.lecteur.is_playing() and corps.age < GESTE_MAX):
		return
	# Les archers qui descendent encore de l'éléphant.
	for passager in noeud.find_children("*", "CharacterBody3D", true, false):
		if passager.has_method("est_vivant") and passager.est_vivant():
			return
	corps.fige = true
	noeud.process_mode = Node.PROCESS_MODE_DISABLED


# Le signe se voit à travers le décor : cinq minutes de corps en rempliraient l'écran.
func _voir_de_moins_loin(noeud: Node3D) -> void:
	var signe := noeud.get_node_or_null("SigneButin") as GeometryInstance3D
	if signe != null:
		signe.visibility_range_end = float(_reglages["signe_visible_m"])


# Le signe se voit à travers le décor (signe_butin.gd) : il ne se montre donc que si le corps est
# en vue directe de la caméra, ou tout près du héros.
func _montrer_si_en_vue(noeud: Node3D) -> void:
	var signe := noeud.get_node_or_null("SigneButin") as Node3D
	if signe == null:
		return
	signe.visible = not SigneButin.caches() and en_vue(signe.global_position)


## Vrai si [param point] est à moins de « signe_en_vue_m » du héros, ou si rien du décor ne le
## cache à la caméra.
func en_vue(point: Vector3) -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros != null and heros.global_position.distance_to(point) <= float(_reglages["signe_en_vue_m"]):
		return true
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return true
	var sauf: Array[RID] = []
	for corps: Node in get_tree().get_nodes_in_group("joueur"):  # il est sur le calque du décor
		if corps is CollisionObject3D:
			sauf.append(corps.get_rid())
	var rayon := PhysicsRayQueryParameters3D.create(camera.global_position, point, Calques.DECOR, sauf)
	return camera.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


# Une ligne quand le nombre de signes cachés change, une par seconde au plus.
func _noter_les_caches() -> void:
	var avec_signe := 0
	var caches := 0
	for noeud: Node in _corps:
		var signe := noeud.get_node_or_null("SigneButin") as Node3D
		if signe != null:
			avec_signe += 1
			caches += int(not signe.visible)
	if caches != _caches_notes and _debug.une_par_seconde("signes_de_butin_caches"):
		var heros := get_tree().get_first_node_in_group("joueur") as Node3D
		_debug.noter("butin", "signes de butin cachés par le décor : %d sur %d (héros en %s, en vue à %.0f m)" % [
			caches, avec_signe, heros.global_position.round() if heros != null else Vector3.ZERO, float(_reglages["signe_en_vue_m"])])
		_caches_notes = caches


# En l'air, il descend jusqu'au sol. Au-dessus du vide, il va au plus proche endroit où l'on
# marche. Sous l'eau, il reste au fond : le héros y marche aussi.
func _poser_a_portee(noeud: Node3D) -> void:
	if noeud.butin.is_empty():
		return
	var ici := noeud.global_position
	var sol: Variant = _sol(noeud, ici)
	if sol != null and ici.y - sol.y <= EN_L_AIR:
		return
	if sol == null or ici.y - sol.y > TROP_BAS:
		var navigation := Navigation.pour(get_parent())
		var heros := get_tree().get_first_node_in_group("joueur") as Node3D
		var pres := ici
		if navigation.est_prete():
			pres = navigation.point_praticable(ici)
		elif heros != null:
			pres = heros.global_position
		sol = _sol(noeud, pres)
		if sol == null:
			sol = pres
		_debug.noter("butin", "corps au-dessus du vide, ramené en %s : %s" % [sol.round(), _debug.id_et_lieu(noeud)])
	noeud.global_position = sol
	noeud.reset_physics_interpolation()


func _sol(noeud: Node3D, point: Vector3) -> Variant:
	var sauf: Array[RID] = []
	for heros: Node in get_tree().get_nodes_in_group("joueur"):  # il est sur le calque du décor
		if heros is CollisionObject3D:
			sauf.append(heros.get_rid())
	var touche := noeud.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP, point + Vector3.DOWN * 200.0, Calques.DECOR, sauf))
	return null if touche.is_empty() else touche["position"]
