extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## ombre.gd — La magie de l'ombre : elle te copie
## =============================================================================
## Rouges : les LANCES sortent du sol en lignes, devant lui ; la CROIX sort sous toi,
## puis en diagonale là où tu viens d'aller ; le CERCLE, une vague de roche, se referme sur
## toi, à sauter. Jaunes : la GRIFFE te suit et se referme, à parer ; les DEUX GRIFFES, avec
## le même bouclier tenu jusqu'à la seconde. Grand sort, TON OMBRE (ton_ombre.gd) : elle se bat
## comme toi et reste jusqu'à ce que tu la tues ; plusieurs peuvent être là.

const TonOmbre := preload("res://scripts/boss_final/sorcier/ton_ombre.gd")

## Celles qui sont en vie, la plus ancienne d'abord. Une dalle refaite emporte celles
## qu'elle portait sans qu'elles meurent : la liste les oublie d'elle-même.
var ombres: Array[TonOmbre] = []:
	get:
		for i in range(ombres.size() - 1, -1, -1):
			if not is_instance_valid(ombres[i]) or ombres[i].is_queued_for_deletion():
				ombres.remove_at(i)
		return ombres
var _nees := 0

var _lignes: Array = []    # celles des lances : [d'où elle part, son sens, sa longueur]
var _de_travers := false   # la croix est tournée d'un huitième de tour
var _griffes: Array = []   # un effet par coup, le premier devant
var _fins: Array = []      # secondes entre l'annonce et chacun de ces coups
var _vague: Node3D         # celle du cercle (effets_zone/cercle.gd)
var _rayon := 0.0          # celui du cercle, qui se referme
var _touches: Array = []   # ceux que le cercle a déjà touchés
var _centre_fige := Vector3.INF  # là où était le joueur quand il a sauté ; INF : elle le suit


func _init() -> void:
	allure = "ombre"
	allure_des_ilots = "ombre"


func interrompre() -> void:
	super()
	_griffes.clear()


## Le duel commence ou finit : elles partent toutes. Rien d'autre que la mort ne les retire.
func renvoyer_les_ombres() -> void:
	for ombre in ombres:
		ombre.queue_free()
	ombres.clear()


func apres_la_bascule() -> void:
	for ombre in ombres:
		ombre.apres_la_bascule()


# --- Rouge : les lances ---------------------------------------------------------

func _zones_lances(ici: Vector3) -> Array:
	var fiche: Dictionary = reglages["lances"]
	var depart: Vector3 = sorcier.global_position
	var sens := vers(ici)
	_lignes = []
	for i in int(fiche["nombre"]):
		var rang: float = i - (int(fiche["nombre"]) - 1) / 2.0
		_lignes.append([depart, sens.rotated(Vector3.UP, deg_to_rad(float(fiche["ecart_deg"])) * rang), a_sa_taille(fiche, "longueur")])
	return _en_zones(fiche)


func _annoncer_lances() -> void:
	annoncer_la_zone("lances")
	sorcier.jouer("frappe")


func _frapper_lances() -> void:
	_sortir_les_lances(reglages["lances"])


func _en_zones(fiche: Dictionary) -> Array:
	return _lignes.map(func(ligne: Array) -> Array[Plane]:
		return zone_droite(ligne[0], ligne[1], a_sa_taille(fiche, "largeur"), ligne[2]))


# Elles sortent là où le sol se fendait, et il part avec elles.
func _sortir_les_lances(fiche: Dictionary) -> void:
	if plan_annonce() != null:
		sonner("lances", _lignes[0][0])
	frapper_la_zone(fiche)


# --- Rouge : la croix, puis la diagonale ---------------------------------------------

# Sous le joueur, une branche tournée vers le Sorcier ; la seconde fois, de travers.
func _zones_croix(ici: Vector3) -> Array:
	var fiche: Dictionary = reglages["croix"]
	ici.y = sorcier.terrain.hauteur_du_sol(ici)
	var face := -vers(ici)
	var branche := a_sa_taille(fiche, "longueur")
	_lignes = []
	for i in 2:
		var sens := face.rotated(Vector3.UP, PI / 2.0 * i + (PI / 4.0 if _de_travers else 0.0))
		_lignes.append([ici - sens * branche, sens, branche * 2.0])
	return _en_zones(fiche)


func _annoncer_croix() -> void:
	annoncer_la_zone("croix")
	sorcier.jouer("frappe")


func _frapper_croix() -> void:
	_sortir_les_lances(reglages["croix"])
	if sorcier.coup > 0:
		return
	# La diagonale vient là où il est maintenant.
	_de_travers = true
	var possible := OutilsJoueur.vivant(_visee) and annoncer_la_zone("croix")
	_de_travers = false
	if possible:
		sorcier.jouer("frappe")
	else:
		sorcier.finir_l_attaque()


# --- Rouge : le cercle, une vague de roche ------------------------------------------------

# Il reste centré sur le joueur : on ne le fuit pas, on le saute quand il arrive. Dès qu'il
# saute, le centre se fige : passé par-dessus, il est dehors, et elle se referme derrière lui.
func _annoncer_cercle() -> void:
	var fiche: Dictionary = reglages["cercle"]
	_touches.clear()
	_centre_fige = Vector3.INF
	_rayon = float(fiche["rayon"])
	_vague = load(EFFETS % "cercle").instantiate()
	montrer(_vague)
	_vague.garder_visible = sorcier
	_vague.annoncer(_rayon, float(fiche["hauteur"]), float(fiche["epaisseur"]))
	_suivre_cercle(0.0, 0.0)
	sorcier.jouer("grand_sort")


func _suivre_cercle(part: float, _delta: float) -> void:
	if not OutilsJoueur.vivant(_visee):
		return
	var fiche: Dictionary = reglages["cercle"]
	var avant := _rayon
	_rayon = float(fiche["rayon"]) * (1.0 - part)
	if _centre_fige == Vector3.INF and _visee.global_position.y - sorcier.terrain.hauteur_du_sol(_visee.global_position) > float(fiche["saute_des_m"]):
		_centre_fige = au_sol(_visee)
		sorcier.noter("vague figée : il saute, elle est à %.1f m de lui" % _rayon)
	var centre := au_sol(_visee) if _centre_fige == Vector3.INF else _centre_fige
	_vague.suivre(centre, _rayon)
	for joueur in vivants():
		var loin: float = ((joueur.global_position - centre) * Vector3(1, 0, 1)).length()
		var passe: bool = loin <= avant + float(fiche["epaisseur"]) and loin >= _rayon - float(fiche["epaisseur"])
		if passe and not joueur in _touches \
				and joueur.global_position.y - sorcier.terrain.hauteur_du_sol(joueur.global_position) < float(fiche["hauteur"]):
			_touches.append(joueur)
			punir(joueur, fiche["erreur"])


func _frapper_cercle() -> void:
	laisser_finir(_vague)
	if OutilsJoueur.vivant(_visee):
		sonner("cercle", _visee.global_position)
		sorcier.noter("vague reçue" if _visee in _touches else "vague sautée")


# --- Jaunes : la griffe, et les deux griffes de suite ------------------------------------

func _annoncer_griffe() -> void:
	_lever_les_griffes(1)


func _annoncer_deux_griffes() -> void:
	_lever_les_griffes(2)


# On voit d'emblée combien de coups viennent : autant de cercles de griffes, le second
# derrière le premier.
func _lever_les_griffes(nombre: int) -> void:
	var fiche: Dictionary = reglages[sorcier.attaque_en_cours()]
	_griffes.clear()
	_fins.clear()
	for coup in nombre:
		_griffes.append(eclairer_la_visee(float(fiche["rayon"]) + float(fiche.get("rayon_de_plus", 0.0)) * coup, "griffe"))
		_fins.append(float(sorcier._temps_de(sorcier.attaque_en_cours())[coup]) + (_fins[coup - 1] if coup > 0 else 0.0))
	sorcier.jouer("grand_sort")


# Elles sortent du sol autour de lui, le suivent, et se referment l'une après l'autre.
func _suivre_griffe(part: float, _delta: float) -> void:
	if not OutilsJoueur.vivant(_visee):
		return
	var ici := au_sol(_visee)
	var debut: float = _fins[sorcier.coup - 1] if sorcier.coup > 0 else 0.0
	var fait := lerpf(debut, _fins[sorcier.coup], part)
	for rang in range(sorcier.coup, _griffes.size()):
		_griffes[rang].global_position = ici
		_griffes[rang].suivre(fait / _fins[rang])


func _suivre_deux_griffes(part: float, delta: float) -> void:
	_suivre_griffe(part, delta)


func _frapper_griffe() -> void:
	_abattre_une_griffe(reglages["griffe"])


func _frapper_deux_griffes() -> void:
	_abattre_une_griffe(reglages["deux_griffes"])


func _abattre_une_griffe(fiche: Dictionary) -> void:
	laisser_finir(_griffes[sorcier.coup])
	if OutilsJoueur.vivant(_visee):
		sonner("griffe", _visee.global_position)
		if sorcier.distance_bord(_visee.global_position) <= a_sa_taille(fiche, "portee") and not pare(_visee, fiche["erreur"]):
			punir(_visee, fiche["erreur"])


# --- Grand sort : ton ombre --------------------------------------------------------

# Elle se détache derrière le joueur. Trop d'ombres déjà : il choisit autre chose.
func lancer_le_grand() -> bool:
	var joueur := cible()
	var fiche: Dictionary = reglages["ton_ombre"]
	if joueur == null or ombres.size() >= int(fiche["au_plus"]):
		return false
	var derriere: Vector3 = joueur.global_position - joueur.devant() * float(fiche["naissance_m"])
	var place: Vector3 = sorcier.terrain.place_a_portee(derriere, joueur.global_position, true)
	if place == Vector3.INF:
		return false
	_nees += 1
	var ombre := TonOmbre.de(self, joueur, fiche, _nees)
	ombre.position = sorcier.terrain.to_local(place + Vector3.UP * 0.1)
	sorcier.terrain.add_child(ombre)
	sorcier.get_node("/root/Sons").jouer_ou("ombre_apparait", "", place)
	ombres.append(ombre)
	ombre.mort.connect(func() -> void: ombres.erase(ombre))
	sorcier.jouer("sort")
	return true
