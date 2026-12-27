extends Node
## =============================================================================
## salve_meteores.gd — Des boules de feu crachées en l'air qui retombent
## =============================================================================
## Enfant du boss. Réglages : data/boss_meteores.json ; système
## "meteores_boss". Une attaque sur "une_sur" est remplacée par la salve :
##  1. le boss s'arrête, lève la gueule et crache "nombre" boules de feu ;
##  2. autant de zones rouges apparaissent, une toutes les "intervalle" secondes :
##     là où le joueur va être, et "au_hasard" d'entre elles à "dispersion" mètres
##     au plus ;
##  3. chacune explose "annonce" secondes après être apparue.
## Avec un dragon volant, la salve part juste après un mur de feu, à "repos_s"
## d'écart au moins ; sans mur depuis "sans_mur_s", c'est une attaque sur "une_sur".
## Pendant la chute, le boss marche mais n'attaque pas. Seul le joueur est
## touché : on meurt si on est dans une zone à l'instant de son impact.

const Effets := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Dragonnet := preload("res://scripts/dragonnet.gd")
const CHEMIN := "res://scripts/bdd/data/boss_meteores.json"
const BOULE := "res://scenes/effets/feu.tscn"
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const RECHERCHE_SOL := 7.0
const HAUTEUR_MORTELLE := 4.0  # au-dessus ou au-dessous du sol de la zone
const CHUTE := 1.0             # durée visible de la chute, comprise dans l'annonce
const MONTEE := 0.8
const INCLINAISON := 0.35      # radians : la gueule vers le ciel

enum Etape { RIEN, CRACHAT, ANNONCE }

var etape := Etape.RIEN
var temps := 0.0               ## depuis le début de l'étape
var zones: Array[Vector3] = [] ## centres, dans l'ordre des impacts
var instants: Array[float] = [] ## l'heure de chaque impact, dans l'étape
var tirage := RandomNumberGenerator.new()

var _boss                      # boss.gd (non typé : préchargement croisé)
var _reglages: Dictionary
var _attaques := 0
var _craches := 0
var _impacts := 0
var _posees := 0       # zones essayées : certaines n'ont pas de place
var _dernier_mur := 0.0     # heure (du dragon volant) du dernier mur allumé
var _mur_allume := false    # un mur vient de s'allumer : la salve est due
var _depuis_salve := INF
var _depuis_mur := INF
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
	if not Catalogue.systeme_actif("meteores_boss") or _depuis_salve < float(_reglages["repos_s"]):
		return false
	if not _mur_allume:
		if _depuis_mur < float(_reglages["sans_mur_s"]):
			return false
		_attaques += 1
		if _attaques < int(_reglages["une_sur"]):
			return false
	if not lancer():
		return false
	_attaques = 0
	return true


# Le mur du dragon volant est entièrement allumé.
func _guetter_le_mur(delta: float) -> void:
	_depuis_salve += delta
	_depuis_mur += delta
	var feu := get_tree().get_first_node_in_group("dragon_attaques")
	if feu == null:
		return
	for arc in feu.arcs:
		if arc.libre() or arc.entier > feu._horloge or arc.entier <= _dernier_mur:
			continue
		_dernier_mur = arc.entier
		_depuis_mur = 0.0
		if _depuis_salve >= float(_reglages["repos_s"]):
			_mur_allume = true
			# Juste après : il n'attend pas la fin de sa pause.
			if _boss.phase == _boss.Phase.PAUSE:
				_boss.temps = 0.0
	if _depuis_mur > float(_reglages["perimee_s"]):
		_mur_allume = false


## Faux si le joueur est mort, étourdi, dans l'eau, sur l'escalier ou les îles.
func lancer() -> bool:
	var joueur := _joueur()
	if joueur == null or Etourdissement.est_etourdi(joueur) or not _sec(joueur.global_position, joueur):
		return false
	_boss._annuler_attaque()  # qui appelle aussi annuler()
	_mur_allume = false
	_depuis_salve = 0.0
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
	instants.clear()
	_posees = 0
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
	_guetter_le_mur(delta)
	if etape == Etape.RIEN:
		return
	if _boss.etat != _boss.Etat.ATTAQUE:
		annuler()
		return
	temps += delta
	if etape == Etape.CRACHAT:
		_cracher()
	else:
		_poser_les_zones()
		_faire_tomber()


func _cracher() -> void:
	var nombre := int(_reglages["nombre"])
	while _craches < nombre and temps >= _craches * float(_reglages["crachat"]):
		_craches += 1
		var boule := _boule(_boss._gueule(), 5.0)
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
	etape = Etape.ANNONCE
	temps = 0.0


func _poser_les_zones() -> void:
	var intervalle := float(_reglages["intervalle"])
	while _posees < int(_reglages["nombre"]) and temps >= _posees * intervalle:
		_posees += 1
		var centre: Variant = _choisir_un_centre(_posees <= int(_reglages["nombre"]) - int(_reglages["au_hasard"]))
		if centre == null:
			continue
		zones.append(centre)
		instants.append(temps + float(_reglages["annonce"]))
		_dessiner(centre)


# Sur la route du joueur si [param vise], sinon près de lui. Une zone qui, avec
# les autres et le mur de feu, l'enfermerait n'est pas posée. null : aucune place.
func _choisir_un_centre(vise: bool) -> Variant:
	var joueur := _joueur()
	if joueur == null or not _sec(joueur.global_position, joueur):
		return null
	var encore: Array[Vector3] = zones.slice(_impacts)
	var route: Vector3 = _boss._viser(float(_reglages["annonce"])) - joueur.global_position
	for essai in 24:
		var point := joueur.global_position
		if not vise:
			point += Vector3.FORWARD.rotated(Vector3.UP, tirage.randf() * TAU) \
					* tirage.randf_range(float(_reglages["rayon"]), float(_reglages["dispersion"]))
		elif essai < 5:  # un mur ou l'eau sur sa route : un peu moins loin
			point += route * (1.0 - essai * 0.25)
		else:
			vise = false
			continue
		if not _zone_seche(point, joueur) or _pres_d_un_centre(encore, point, float(_reglages["rayon"]) * 0.5):
			continue
		point.y = _sol(point, joueur)["position"].y
		var toutes: Array[Vector3] = encore.duplicate()
		toutes.append(point)
		if issue(joueur.global_position, toutes):
			return point
	return null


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
	while _chutes < zones.size() and temps >= instants[_chutes] - CHUTE:
		var haut := zones[_chutes] + Vector3(9.0, 28.0, 0.0)
		var meteore := _boule(haut, 7.0)
		_meteores.append(meteore)
		meteore.create_tween().tween_property(meteore, "global_position", zones[_chutes], CHUTE)
		_chutes += 1
	while _impacts < zones.size() and temps >= instants[_impacts]:
		var i := _impacts
		_impacts += 1
		if _exploser(i):
			return  # la mort du joueur a tout retiré
	if _impacts >= zones.size() and _posees >= int(_reglages["nombre"]):
		annuler()
		if _boss.phase == _boss.Phase.PAUSE:
			_boss.temps = _boss._duree_de_pause()


# Vrai si l'impact a tué le joueur.
func _exploser(i: int) -> bool:
	var centre := zones[i]
	var rayon := float(_reglages["rayon"])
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
	var joueur := _joueur()
	var touche := joueur != null and dans_la_zone(i, joueur.global_position)
	_boss._noter_attaque("météorite", touche)
	if touche and _boss._tuer_le_joueur():
		return true
	_lacher_un_dragonnet(i, centre)
	return false


# Les dernières météorites de la salve en laissent un, s'il n'y en a pas trop.
func _lacher_un_dragonnet(i: int, centre: Vector3) -> void:
	var fiche: Dictionary = _reglages.get("dragonnets", {})
	if fiche.is_empty() or i < zones.size() - int(fiche["par_salve"]):
		return
	var vivants := get_tree().get_nodes_in_group("dragonnets").filter(func(d: Node) -> bool: return d.est_vivant())
	if vivants.size() < int(fiche["vivants_max"]):
		Dragonnet.faire_surgir(_boss, centre, fiche)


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
