extends "res://scripts/gardien.gd"
## =============================================================================
## gardien_de_vague.gd — Un gardien des îles descendu attaquer le château
## =============================================================================
## Posé par vagues_chateau.gd aux vagues de boss « gardiens » (assauts.json). Ses attaques
## sont celles des îles (gardiens_iles.json), annoncées plus longtemps. Ce qui change : il
## marche sur sa route (marche_foule.gd), suit la carte des chemins, casse la herse d'un
## seul coup, et abîme le château comme plusieurs squelettes.
##
## Un seul gardien lève son coup à la fois, et le suivant attend « entre_deux_s » : le héros
## a toujours le temps de sortir. Réglages : assauts.json, clé « gardiens ».

const Assaut := preload("res://scripts/assaut.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const CHEMIN := "res://scripts/gardien_de_vague.gd"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/gardiens_iles.json"
const SCENE := "res://scenes/ennemi.tscn"
const DEVANT_LA_HERSE_M := 3.0
const RAYON_SUR_LA_HERSE_M := 3.0
const SORTIE_M := 6.0          # un abri plus loin ne compte pas
const DETOUR_DU_BOND := 1.5    # un chemin à pied plus long que ça : il y a un mur
const ENTRE_DEUX_REGARDS_S := 0.3
const AVANCE_DE_LA_BARRE_M := 3.0

var _souffle := 0.0            # secondes avant qu'un autre gardien puisse lever son coup
var _voie_libre := false       # il voit le héros, et peut l'atteindre
var _regard_dans := 0.0
var _vise_la_herse := false
var _le_sien := {}             # son attaque à lui, pendant qu'il frappe la herse
var _barre: BarreBoss


static func en_est_un(id: String) -> bool:
	return id in Assaut.reglages()["gardiens"]["sortes"]


static func creer(id: String) -> CharacterBody3D:
	var fiche: Dictionary = Assaut.reglages()["gardiens"]
	var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	var gardien: CharacterBody3D = (load(SCENE) as PackedScene).instantiate()
	gardien.set_script(load(CHEMIN))
	gardien.id_pnj = id
	gardien.reglage = iles["monstres"][id]
	gardien.reglage["degats_part"] = float(Styles.reglages()["gardiens_degats_part"][id]) * float(fiche["degats"])
	gardien.reglage["annonce_s"] = float(gardien.reglage["annonce_s"]) * float(fiche["annonce"])
	gardien.gains = iles["butin"]
	gardien.duree_corps = float(iles["duree_cadavre_s"])
	gardien.actif = true
	return gardien


func _ready() -> void:
	super()
	_barre = BarreBoss.new()
	_barre.name = "BarreGardien"
	add_child(_barre)
	personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: _barre.actualiser(pv))
	mort.connect(func() -> void: _barre.visible = false)


## Une fois en marche. Sa vie ne suit que le niveau du héros et la vague, pas celle de la foule.
func preparer(numero: int) -> void:
	var fiche: Dictionary = Assaut.reglages()["gardiens"]
	var hausse := minf(1.0 + float(fiche["vie_par_vague"]) * maxi(numero - 10, 0), float(fiche["vie_max"]))
	pv_max = get_node("/root/Joueur").personnage.degats_au_niveau(roundi(float(fiche["vie"]) * hausse))
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(pv_max)
	marche.pas_a_lui = float(fiche["allure"])
	set_meta("poids", int(fiche["poids_au_chateau"]))
	_barre.definir(personnage.obtenir_nom(), pv_max)


func _physics_process(delta: float) -> void:
	vitesse_voulue = Vector3.ZERO
	if etat == Etat.MORT:
		return
	_trouver_le_joueur()
	_souffle -= delta
	_heurter_la_herse()
	_montrer_la_barre()
	if not zones.is_empty():
		velocity = Vector3.ZERO
		if _joueur == null or not _joueur_vivant():
			_annuler()
		else:
			_preparer_l_impact(delta)
		return
	_attente -= delta
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	var perdu := _joueur == null or not _joueur_vivant() or _hors_d_atteinte(delta)
	var en_route: bool = not is_instance_valid(attire_par) and marche.doit_marcher(null if perdu else _joueur, delta)
	_changer_etat(Etat.MARCHE if en_route else Etat.POURSUITE)
	vitesse = marche.allure() if en_route else marche.course
	if _la_herse_le_separe(en_route):
		_aller_casser_la_herse(delta)
	elif en_route:
		_suivre_sa_route(delta)
	else:
		_combattre(delta)
	if not zones.is_empty():
		return
	vitesse_voulue = Vector3(velocity.x, 0.0, velocity.z)
	_bouger_ou_attendre()
	move_and_slide()
	if vitesse_voulue != Vector3.ZERO:
		_contourner(delta, _prochain_point(marche.but() if en_route else _joueur.global_position))


# --- Marcher ----------------------------------------------------------------------

func _suivre_sa_route(delta: float) -> void:
	if marche.arrive():
		_regarder(marche.regard())
		if not lecteur.is_playing() or not lecteur.current_animation.ends_with(anim_attaque):
			_jouer(anim_attaque, true)  # arrivé, il casse tout
		return
	_avancer(delta, marche.but())


func _bouger_ou_attendre() -> void:
	if vitesse_voulue != Vector3.ZERO:
		_jouer(anim_poursuite)
	elif not lecteur.is_playing() or lecteur.current_animation.ends_with(anim_poursuite):
		_jouer(anim_repos)


# --- La herse ---------------------------------------------------------------------

func _herse() -> Node3D:
	var herse := get_parent().get_node_or_null("Herse") as Node3D
	return herse if herse != null and herse.baissee() and herse.dehors(global_position) else null


# Baissée, elle l'arrête comme les autres.
func _heurter_la_herse() -> void:
	collision_mask = collision_mask | Calques.HERSE if _herse() != null else collision_mask & ~Calques.HERSE


func _la_herse_le_separe(en_route: bool) -> bool:
	var herse := _herse()
	if herse == null:
		return false
	if en_route:
		return herse.distance(global_position) < DEVANT_LA_HERSE_M * 2.0
	return herse.dans_la_cour(_joueur.global_position)


func _aller_casser_la_herse(delta: float) -> void:
	var herse := _herse()
	marche.coince = 0.0
	if herse.distance(global_position) > DEVANT_LA_HERSE_M:
		_avancer(delta, herse.devant(global_position, 1.5))
		return
	var vers: Vector3 = herse.devant(global_position, 0.0) - global_position
	_regarder(vers)
	if _attente > 0.0 or not _a_son_tour():
		return
	# Le même geste pour tous : le yéti ne bondit pas par-dessus.
	_vise_la_herse = true
	_le_sien = reglage
	reglage = reglage.merged({"attaque": "devant"}, true)
	_lever([_zone(herse.devant(global_position, 0.5), RAYON_SUR_LA_HERSE_M)], vers)


# --- Combattre --------------------------------------------------------------------

func _combattre(delta: float) -> void:
	var vers := _joueur.global_position - global_position
	vers.y = 0.0
	var distance := vers.length()
	var portee := float(reglage["portee_m"])
	var voulue := float(reglage.get("distance_m", 0.0))
	_regard_dans -= delta
	if _regard_dans <= 0.0:
		_regard_dans = ENTRE_DEUX_REGARDS_S
		_voie_libre = _voit_joueur() and (reglage["attaque"] != "saut" or _peut_bondir(distance))
	if not _voie_libre or distance > maxf(voulue, portee * 0.7):
		_avancer(delta, route.but(_joueur) if route != null else _joueur.global_position)
	else:
		_regarder(vers)
		if distance < voulue - 1.0:
			velocity -= vers.normalized() * vitesse
	if _attente <= 0.0 and _voie_libre and distance <= portee and is_on_floor():
		attaquer()


## Vrai si le chemin à pied est presque droit : jamais par-dessus un mur.
func _peut_bondir(distance: float) -> bool:
	var chemin: PackedVector3Array = _navigation.chemin(global_position, _joueur.global_position)
	var longueur := 0.0
	for i in range(1, chemin.size()):
		longueur += chemin[i - 1].distance_to(chemin[i])
	return chemin.size() > 1 and longueur <= maxf(distance * DETOUR_DU_BOND, 2.0) \
		and Bulle.distance_a_plat(chemin[-1], _joueur.global_position) < 1.5


# Un seul coup levé à la fois, entre tous les gardiens de la vague.
func _a_son_tour() -> bool:
	for autre in get_parent().ennemis_vivants():
		if autre != self and is_instance_valid(autre) and autre.get_script() == get_script() \
				and (not autre.zones.is_empty() or autre._souffle > 0.0):
			return false
	return true


func attaquer() -> bool:
	return _a_son_tour() and super()


func _lever(nouvelles: Array, devant: Vector3) -> void:
	zones = nouvelles
	for zone: Dictionary in zones:
		_dessiner(zone)
	annonce = float(reglage["annonce_s"])
	_depart_du_bond = global_position
	_regarder(devant)
	_frappe = false
	_jouer(anim_repos)


func _preparer_l_impact(delta: float) -> void:
	super(delta)
	if not zones.is_empty():
		return
	_souffle = float(Assaut.reglages()["gardiens"]["entre_deux_s"])
	if _vise_la_herse:
		var herse := _herse()
		if herse != null:
			herse.casser()
		_reprendre_son_attaque()


func _reprendre_son_attaque() -> void:
	if _vise_la_herse:
		_vise_la_herse = false
		reglage = _le_sien


func _annuler() -> void:
	super()
	_reprendre_son_attaque()


## Il se retourne contre qui le frappe, même de loin.
func subir_degats(montant: int) -> void:
	super(montant)
	if etat != Etat.MORT and montant > 0:
		marche.frappe()


func oublier_joueur() -> void:
	super()
	marche.oublier()


# --- Le sol, à la place de l'île --------------------------------------------------

func sur_l_ile(_point: Vector3) -> bool:
	return true


# Posé sur le vrai sol, là où l'on peut marcher.
func _ramener(point: Vector3) -> Vector3:
	var la: Vector3 = _navigation.au_plus_pres(point)
	if Bulle.distance_a_plat(la, point) < 0.6:  # contre un mur, il ne glisse pas d'un pas
		la = Vector3(point.x, la.y, point.z)
	var requete := PhysicsRayQueryParameters3D.create(la + Vector3.UP * 1.5, la + Vector3.DOWN * 3.0, Calques.DECOR)
	if _joueur is CollisionObject3D:
		requete.exclude = [(_joueur as CollisionObject3D).get_rid()]
	var sol := get_world_3d().direct_space_state.intersect_ray(requete)
	return sol["position"] if not sol.is_empty() else la


func _zone(centre: Vector3, rayon: float, devant := Vector3.BACK, demi_angle := 180.0) -> Dictionary:
	return {"centre": Vector3(centre.x, _ramener(centre).y, centre.z), "rayon": rayon,
		"devant": devant, "demi_angle": demi_angle, "noeud": null}


## Un point hors des zones, où le héros peut aller à pied à temps.
func reste_un_abri(menaces: Array) -> bool:
	var ici := _joueur.global_position
	for metres: float in [2.0, 4.0, SORTIE_M]:
		for i in 12:
			var point := ici + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0) * metres
			var la: Vector3 = _navigation.au_plus_pres(point)
			if Bulle.distance_a_plat(la, point) < 0.5 and absf(la.y - ici.y) < 2.0 and not _dans_une_zone(menaces, la):
				return true
	return false


# --- Sa barre de vie --------------------------------------------------------------

# Seulement celle du plus proche : à trois, elles cacheraient les gardiens eux-mêmes.
func _montrer_la_barre() -> void:
	var loin := _eloignement()
	var pres := loin < float(Assaut.reglages()["gardiens"]["barre_m"])
	for autre in get_parent().ennemis_vivants():
		if autre != self and is_instance_valid(autre) and autre.get_script() == get_script():
			pres = pres and loin <= autre._eloignement()
	if pres != _barre.visible:
		_barre.visible = pres


# Celui qu'elle montre déjà la garde un peu : à égale distance, elle clignoterait.
func _eloignement() -> float:
	if _joueur == null:
		return INF
	return Bulle.distance_a_plat(global_position, _joueur.global_position) - (AVANCE_DE_LA_BARRE_M if _barre.visible else 0.0)
