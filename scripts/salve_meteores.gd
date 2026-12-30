extends Node
## =============================================================================
## salve_meteores.gd — Des boules de feu crachées en l'air qui retombent
## =============================================================================
## Enfant du boss. Réglages : data/boss_meteores.json ; système
## "meteores_boss". Une attaque sur "une_sur" est remplacée par la salve :
##  1. le boss s'arrête, lève la gueule et crache "nombre" boules de feu ;
##  2. autant de zones rouges apparaissent : une sous le joueur, les autres à
##     "dispersion" mètres au plus ;
##  3. "annonce" secondes plus tard, les météorites explosent une à une.
## Pendant la chute, le boss marche mais n'attaque pas. Seul le joueur est
## touché : on meurt si on est dans une zone à l'instant de son impact.

const Effets := preload("res://scripts/effets_danger.gd")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CoupsPlafonnes := preload("res://scripts/coups_plafonnes.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const CHEMIN := "res://scripts/bdd/data/boss_meteores.json"
const BOULE := "res://scenes/effets/feu.tscn"
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const RECHERCHE_SOL := 7.0
const HAUTEUR_MORTELLE := 4.0  # au-dessus ou au-dessous du sol de la zone
const CHUTE := 1.0             # durée visible de la chute, comprise dans l'annonce
const MONTEE := 0.8
const INCLINAISON := 0.35      # radians : la gueule vers le ciel

## Une boule vient de toucher le sol : son rang dans la salve, et où (le cratère s'ouvre là).
signal tombee(rang: int, centre: Vector3)

enum Etape { RIEN, CRACHAT, ANNONCE }

var etape := Etape.RIEN
var temps := 0.0               ## depuis le début de l'étape
var zones: Array[Vector3] = [] ## centres, dans l'ordre des impacts
var tirage := RandomNumberGenerator.new()

var _boss                      # boss.gd (non typé : préchargement croisé)
var _reglages: Dictionary
var _attaques := 0
var _craches := 0
var _impacts := 0
var _chutes := 0
var _ancres := []      # une par zone ; libérée à son impact
var _boules := []      # les boules de feu qui montent
var _meteores := []    # ce qui retombe, dans l'ordre des zones
var _base_modele := Basis()
var _incline := false


func _ready() -> void:
	name = "SalveMeteores"
	_boss = get_parent()
	_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	tirage.randomize()


func en_cours() -> bool:
	return etape != Etape.RIEN


## Appelé quand le boss choisit une attaque. Vrai : il n'en lance pas d'autre,
## soit qu'une salve est en cours, soit qu'elle vient de partir.
func prendre_la_place() -> bool:
	if en_cours():
		_boss.temps = 0.2
		return true
	if not Catalogue.systeme_actif("meteores_boss"):
		return false
	_attaques += 1
	if _attaques < int(_reglages["une_sur"]) or not lancer():
		return false
	_attaques = 0
	return true


## Faux si le joueur est mort, étourdi, dans l'eau, sur l'escalier ou les îles.
func lancer() -> bool:
	var joueur := _joueur()
	if joueur == null or Etourdissement.est_etourdi(joueur) or not _sec(joueur.global_position, joueur):
		return false
	_boss._annuler_attaque()  # qui appelle aussi annuler()
	var duree := float(_reglages["crachat"]) * int(_reglages["nombre"])
	_boss._entrer(_boss.Phase.METEORES, duree)
	_boss._tourner_vers(joueur.global_position - _boss.global_position)
	_boss._geste("recul_tete", float(_reglages["crachat"]))
	_lever_la_gueule()
	etape = Etape.CRACHAT
	temps = 0.0
	return true


## Retire zones et météorites (fin, mort du boss ou du joueur, retour au calme).
func annuler() -> void:
	for liste: Array in [_ancres, _boules, _meteores]:
		for noeud in liste:
			if is_instance_valid(noeud):
				noeud.queue_free()
		liste.clear()
	zones.clear()
	_baisser_la_gueule()
	etape = Etape.RIEN
	_craches = 0
	_impacts = 0
	_chutes = 0


## Vrai si ce point meurt à l'impact de la zone "i". Un peu plus petit que le
## dessin : la marge est pour le joueur.
func dans_la_zone(i: int, point: Vector3) -> bool:
	var ecart := point - zones[i]
	return Vector2(ecart.x, ecart.z).length() <= float(_reglages["rayon"]) - float(_reglages["marge_joueur"]) \
			and absf(ecart.y) < HAUTEUR_MORTELLE


func _physics_process(delta: float) -> void:
	if etape == Etape.RIEN:
		return
	if _boss.etat != _boss.Etat.ATTAQUE:
		annuler()
		return
	temps += delta
	if etape == Etape.CRACHAT:
		_cracher()
	else:
		_faire_tomber()


func _cracher() -> void:
	var nombre := int(_reglages["nombre"])
	while _craches < nombre and temps >= _craches * float(_reglages["crachat"]):
		_craches += 1
		var boule := EffetsDragons.rocher(self, _boss._gueule()) if EffetsDragons.actif() else _boule(_boss._gueule(), 5.0)
		_boules.append(boule)
		var montee := boule.create_tween()
		montee.tween_property(boule, "global_position",
				boule.global_position + Vector3(0.0, 30.0, 0.0) + _boss.avant() * 6.0, MONTEE)
		montee.tween_callback(boule.queue_free)
		_son("son_crachat", _boss.global_position + Vector3.UP * 4.0)
	if temps < nombre * float(_reglages["crachat"]):
		return
	_baisser_la_gueule()
	# Le boss repart en chasse, sans attaquer.
	_boss._entrer(_boss.Phase.PAUSE, 0.2)
	if not _poser_les_zones():
		annuler()
		return
	etape = Etape.ANNONCE
	temps = 0.0


func _poser_les_zones() -> bool:
	var joueur := _joueur()
	if joueur == null or not _sec(joueur.global_position, joueur):
		return false
	# Des zones qui enfermeraient le joueur (avec un mur de feu) sont retirées au sort.
	for essai in 20:
		var centres := _tirer_les_centres(joueur)
		if centres.size() < int(_reglages["nombre"]) or not issue(joueur.global_position, centres):
			continue
		zones = centres
		for centre in zones:
			_dessiner(centre)
		return true
	return false


func _tirer_les_centres(joueur: Node3D) -> Array[Vector3]:
	var rayon := float(_reglages["rayon"])
	var sous_lui := joueur.global_position
	sous_lui.y = _sol(sous_lui, joueur)["position"].y
	var centres: Array[Vector3] = [sous_lui]
	for essai in 200:
		if centres.size() >= int(_reglages["nombre"]):
			break
		# Au moins un rayon entre deux centres : jamais l'une cachée sous l'autre.
		var loin := tirage.randf_range(rayon, float(_reglages["dispersion"]))
		var point := sous_lui + Vector3.FORWARD.rotated(Vector3.UP, tirage.randf() * TAU) * loin
		if not _zone_seche(point, joueur) or _pres_d_un_centre(centres, point, rayon - 0.01):
			continue
		point.y = _sol(point, joueur)["position"].y
		centres.append(point)
	return centres


## Une direction au moins mène hors de toutes les zones en courant droit, sans
## traverser un mur, l'eau ni le feu du dragon (allumé ou annoncé).
func issue(depart: Vector3, centres: Array[Vector3]) -> bool:
	var joueur := _joueur()
	var feu := get_tree().get_first_node_in_group("dragon_attaques")
	for i in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var avant := depart
		for k in range(1, 41):
			var point := depart + sens * (k * 0.5)
			var sol := _sol(point, joueur)
			if sol.is_empty() or not _sec(point, joueur) or not Explosion.voit(_boss.get_parent(),
					avant + Explosion.HAUTEUR_CORPS, Vector3(point.x, sol["position"].y, point.z) + Explosion.HAUTEUR_CORPS):
				break
			point.y = sol["position"].y
			if _dans_le_feu(feu, point):
				break
			avant = point
			if not _pres_d_un_centre(centres, point, float(_reglages["rayon"]) + 0.5):
				return true
	return false


func _pres_d_un_centre(centres: Array[Vector3], point: Vector3, distance: float) -> bool:
	for c in centres:
		if Vector2(c.x - point.x, c.z - point.z).length() <= distance:
			return true
	return false


func _dans_le_feu(feu: Node, point: Vector3) -> bool:
	if feu != null:
		for arc in feu.arcs:
			if arc.menace(point, feu._horloge, 0.4):
				return true
	return false


func _sol(point: Vector3, joueur: CharacterBody3D) -> Dictionary:
	return _boss.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 3.0, point + Vector3.DOWN * 10.0, 1, [joueur.get_rid()]))


# Sur la terre ferme : ni l'eau, ni l'escalier, ni les ponts ou les îles.
func _sec(point: Vector3, joueur: CharacterBody3D) -> bool:
	var sol := _sol(point, joueur)
	if sol.is_empty() or sol["position"].y < float(_boss.reglages["niveau_eau"]):
		return false
	var noeud: Node = sol["collider"]
	while noeud != null:
		if noeud.is_in_group("iles_volantes"):
			return false
		noeud = noeud.get_parent()
	return true


# Toute la zone au sec, et à la hauteur du joueur (ni toit ni ravin).
func _zone_seche(centre: Vector3, joueur: CharacterBody3D) -> bool:
	var sol := _sol(centre, joueur)
	if sol.is_empty() or absf(sol["position"].y - joueur.global_position.y) > 2.5 or not _sec(centre, joueur):
		return false
	for i in 8:
		var bord := centre + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * float(_reglages["rayon"])
		if not _sec(bord, joueur):
			return false
	return true


func _dessiner(centre: Vector3) -> void:
	var zone := EffetsDragons.annoncer(_boss, "meteore", "cethiel", EffetsDragons.tour_rond(centre, float(_reglages["rayon"])),
			centre, float(_reglages["annonce"]) + _ancres.size() * float(_reglages["intervalle"]))
	if zone != null:
		_ancres.append(zone)
		return
	var ancre := Node3D.new()
	ancre.name = "ZoneMeteore"
	ancre.top_level = true
	add_child(ancre, true)
	ancre.global_position = centre
	var rayon := float(_reglages["rayon"])
	Effets.disque(ancre, rayon, ROUGE, RECHERCHE_SOL)
	var bord := PackedVector3Array()
	for i in 28:
		bord.append(centre + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 28.0) * rayon)
	Effets.lisere(ancre, bord, 0.6, ROUGE, RECHERCHE_SOL)
	_ancres.append(ancre)


func _faire_tomber() -> void:
	var annonce := float(_reglages["annonce"])
	var intervalle := float(_reglages["intervalle"])
	while _chutes < zones.size() and temps >= annonce - CHUTE + _chutes * intervalle:
		if _ancres[_chutes].has_method("tomber"):
			_ancres[_chutes].tomber(CHUTE)
			_meteores.append(null)
			_chutes += 1
			continue
		var haut := zones[_chutes] + Vector3(9.0, 28.0, 0.0)
		var meteore := _boule(haut, 7.0)
		_meteores.append(meteore)
		meteore.create_tween().tween_property(meteore, "global_position", zones[_chutes], CHUTE)
		_chutes += 1
	while _impacts < zones.size() and temps >= annonce + _impacts * intervalle:
		var i := _impacts
		_impacts += 1
		if _exploser(i):
			return  # la mort du joueur a tout retiré
	if _impacts >= zones.size():
		annuler()
		if _boss.phase == _boss.Phase.PAUSE:
			_boss.temps = float(_boss.reglages["pause_enerve" if _boss.enerve else "pause"])


# Vrai si l'impact a tué le joueur.
func _exploser(i: int) -> bool:
	var centre := zones[i]
	var rayon := float(_reglages["rayon"])
	if _ancres[i].has_method("frapper"):
		_ancres[i].frapper()
		_ancres[i] = null  # son cratère s'efface tout seul
	else:
		_ancres[i].queue_free()
		if is_instance_valid(_meteores[i]):
			_meteores[i].queue_free()
		EffetsSorts.explosion(_boss.get_parent(), centre + Vector3.UP * 0.5, rayon, BOULE)
		var ancre := Node3D.new()
		ancre.top_level = true
		add_child(ancre)
		ancre.global_position = centre
		Effets.poussiere_ronde(ancre, 0.5, rayon, 2.0)
		get_tree().create_timer(1.5, false, true).timeout.connect(ancre.queue_free)
	_son("son_impact", centre)
	tombee.emit(i, centre)
	var joueur := _joueur()
	if _boss.duel != null:
		var brule: bool = _boss.duel.coups.frapper("cethiel", "météorite", func(p: Vector3) -> bool: return dans_la_zone(i, p))
		_boss._noter_attaque("météorite", brule)
		return _joueur() == null
	var touche := joueur != null and dans_la_zone(i, joueur.global_position) \
			and not Styles.saute_par_dessus(joueur)
	_boss._noter_attaque("météorite", touche)
	CoupEvite.juger(get_tree(), func(point: Vector3) -> bool: return dans_la_zone(i, point), _boss, "météorite")
	var porte: bool = touche and _boss._tuer_le_joueur("météorite")
	return porte and (not CoupsPlafonnes.actif() or _joueur() == null)


func _boule(depart: Vector3, taille: float) -> Node3D:
	var boule := (load(BOULE) as PackedScene).instantiate() as Node3D
	boule.top_level = true
	add_child(boule)
	boule.global_position = depart
	boule.scale = Vector3.ONE * taille
	return boule


func _lever_la_gueule() -> void:
	var modele: Node3D = _boss.modele_racine
	_base_modele = modele.global_basis
	_incline = true
	var axe: Vector3 = _boss.avant().cross(Vector3.UP).normalized()
	modele.create_tween().tween_method(_incliner.bind(axe), 0.0, INCLINAISON, 0.4)


func _incliner(angle: float, axe: Vector3) -> void:
	if _incline:
		_boss.modele_racine.global_basis = Basis(axe, angle) * _base_modele


func _baisser_la_gueule() -> void:
	if _incline:
		_incline = false
		_boss.modele_racine.global_basis = _base_modele


# Le joueur vivant, ou null.
func _joueur() -> CharacterBody3D:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null:
		return null
	var combat := joueur.get_node_or_null("CombatJoueur")
	return joueur if combat == null or combat.est_vivant() else null


func _son(cle: String, place: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(_reglages[cle], place)
