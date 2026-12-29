extends "res://scripts/ennemi.gd"
## =============================================================================
## infernal.gd — La créature de roche en feu qui sort du cratère d'une météorite
## =============================================================================
## Un ennemi de la table (pnjs.json, « infernal »), dont ce script ne change que :
##  - sa venue : sortir() le fait monter du sol ; jusque-là, il ne fait rien et ne
##    craint rien ;
##  - son coup : lent, annoncé par une zone rouge devant lui, exactement de la taille
##    de ce qui touche. Il ne se retourne plus une fois le coup lancé : se glisser
##    derrière lui suffit, mais là, il chauffe ;
##  - sa chaleur : rester collé à lui brûle un peu ;
##  - rien ne l'interrompt ;
##  - il se penche sous une arche plus basse que lui (corps_penche.gd). Fermée, il en frappe
##    la porte sans entrer dessous.
## Réglages : clé « infernal » de sa fiche. infernal_vue.gd montre.

signal sorti                      ## il est debout, le combat commence
signal coup_annonce(zone: Dictionary)  ## {centre, rayon, duree}
signal coup_fini(porte: bool)     ## faux : annulé avant de toucher
signal brule(cible: Node3D)       ## une seconde de trop collé à lui

const Bousculade := preload("res://scripts/bousculade.gd")
const CorpsPenche := preload("res://scripts/corps_penche.gd")
const HAUTEUR_TOUCHEE := 3.0
const CLIP_SORTIE := "Surgit"
const FACE := 0.35  # radians : il ne frappe que ce qu'il a devant lui

var infernal: Dictionary       # ses réglages
var zone := {}                 ## le coup annoncé, {} s'il n'y en a pas

var _sort := 0.0               # secondes avant la fin de sa sortie
var _colle := {}               # joueur -> secondes passées trop près
var _arche: Node3D             # la porte du château trop basse pour lui, juste devant
var _penche: CorpsPenche


func _ready() -> void:
	super()
	infernal = donnees["infernal"]
	rayon_corps = float(infernal["corps_m"])
	ecart_heros = 0.0  # il ne recule devant personne
	_penche = CorpsPenche.new()
	_penche.name = "Penche"
	_penche.os = infernal["se_penche"]["os"]
	for squelette in modele_racine.find_children("*", "Skeleton3D", true, false).slice(0, 1):
		squelette.add_child(_penche)


func _clips_en_plus() -> Array:
	return [CLIP_SORTIE]


## Le fait sortir de terre, là où il est.
func sortir() -> void:
	_sort = float(infernal["sortie_s"])
	collision.disabled = true
	_jouer(CLIP_SORTIE, true)
	lecteur.speed_scale = lecteur.current_animation_length / _sort
	_trouver_le_joueur()
	if _joueur != null:
		var vers := _joueur.global_position - global_position
		modele_racine.global_rotation.y = atan2(vers.x, vers.z) + decalage_orientation
	_noter("sort de terre en %s" % get_node("/root/Debug").lieu(global_position))


func est_sorti() -> bool:
	return _sort <= 0.0


func _physics_process(delta: float) -> void:
	if _sort > 0.0:
		_sort -= delta
		if _sort <= 0.0:
			collision.disabled = false
			lecteur.speed_scale = 1.0
			_changer_etat(Etat.POURSUITE)
			sorti.emit()
		return
	_passer_sous_les_arches(delta)
	super(delta)
	_chauffer(delta)


# --- Sous une arche basse -----------------------------------------------------------

func _passer_sous_les_arches(delta: float) -> void:
	var fiche: Dictionary = infernal["se_penche"]
	var debout := float(donnees["taille_m"])
	_arche = null
	for porte: Node in get_tree().get_nodes_in_group(Navigation.OUVERTURES):
		if porte.has_method("hauteur_ici") and porte.hauteur_ici(global_position, float(fiche["devant_m"])) < debout:
			_arche = porte
	var dessous: bool = _arche != null and _arche.laisse_passer()
	if not dessous and _penche.part <= 0.0:
		return
	if dessous and _penche.part <= 0.0:
		_noter("se penche pour passer %s, en %s" % [_arche.name, get_node("/root/Debug").lieu(global_position)])
	_penche.part = move_toward(_penche.part, 1.0 if dessous else 0.0, delta / float(fiche["duree_s"]))
	var devant := _devant()
	_penche.avant = Vector3(devant.x, 0.0, devant.y)
	var forme := collision.shape as CapsuleShape3D
	forme.height = lerpf(debout, float(fiche["hauteur_m"]), _penche.part)
	collision.position.y = forme.height / 2.0


# Trop grand pour entrer sous l'arche fermée : il frappe la porte de devant.
func _forcer_la_porte(delta: float) -> bool:
	if super(delta):
		return true
	if _arche == null or _arche.laisse_passer():
		return false
	var vers := _arche.global_position - global_position
	return fait_face(vers) and _pousser(_arche, delta)


# --- Son coup --------------------------------------------------------------------

func _attaquer(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	if not zone.is_empty():
		_impact_dans -= delta
		if _impact_dans <= 0.0:
			_frapper()
	elif lecteur.is_playing() and lecteur.current_animation.ends_with(anim_attaque):
		pass  # les poings au sol : le moment de le frapper
	elif not a_portee:
		_changer_etat(Etat.POURSUITE)
	else:
		_regarder(vers_joueur)
		if _peut_frapper(vers_joueur):
			_annoncer_le_coup()
		elif not lecteur.is_playing():
			_jouer(anim_repos)


# Le seul endroit où il décide de frapper. Son coup annoncé passe avant les coups simples.
func _peut_frapper(vers_joueur: Vector3) -> bool:
	var devant := Vector2(vers_joueur.x, vers_joueur.z)
	return _recharge <= 0.0 and absf(_devant().angle_to(devant)) < FACE and _son_tour(true)


func _annoncer_le_coup() -> void:
	_recharge = cadence_attaque
	_impact_dans = delai_impact
	var devant := _devant()
	zone = {
		"centre": global_position + Vector3(devant.x, 0.0, devant.y) * float(infernal["devant_m"]),
		"rayon": float(infernal["rayon_m"]),
		"duree": delai_impact,
	}
	_jouer(anim_attaque, true)
	coup_annonce.emit(zone)


func _frapper() -> void:
	var touches := 0
	for cible: Node3D in get_tree().get_nodes_in_group("joueur"):
		if dans_la_zone(cible.global_position):
			touches += 1
			_blesser(cible, float(infernal["part_de_vie"]), "ses poings")
			Bousculade.bousculer(cible, cible.global_position - global_position, float(infernal["recul_m"]))
	_noter("frappe le sol, %d touché(s)" % touches)
	zone = {}
	_impact_dans = -1.0
	coup_donne.emit()
	coup_fini.emit(true)


# --- Le même coup, contre un mur ou un coffre (mission.gd) ----------------------------

## Il lève les poings : la zone se dessine, qui est dedans sera touché.
func lever_le_coup() -> void:
	_annoncer_le_coup()


func abattre_le_coup() -> void:
	_frapper()


## Ce qu'il visait n'est plus là.
func laisser_le_coup() -> void:
	if not zone.is_empty():
		zone = {}
		coup_fini.emit(false)


func fait_face(direction: Vector3) -> bool:
	return absf(_devant().angle_to(Vector2(direction.x, direction.z))) < FACE


# Entre deux coups il attend, les poings baissés.
func _montrer_ses_coups() -> void:
	if zone.is_empty() and not _frappe_encore():
		_jouer(anim_repos)


# Les poings au sol, il finit son geste avant de repartir.
func _avancer(delta: float, cible: Vector3) -> void:
	if etat == Etat.MARCHE and not _force_la_porte:
		if _frappe_encore():
			velocity.x = 0.0
			velocity.z = 0.0
			return
		_jouer(anim_poursuite)
	super(delta, cible)


func _frappe_encore() -> bool:
	return lecteur.is_playing() and lecteur.current_animation.ends_with(anim_attaque)


func dans_la_zone(point: Vector3) -> bool:
	return not zone.is_empty() and Bulle.distance_a_plat(zone["centre"], point) <= zone["rayon"] \
			and absf(point.y - zone["centre"].y) < HAUTEUR_TOUCHEE


# --- Sa chaleur --------------------------------------------------------------------

# Le premier instant est gratuit : passer près de lui ou lui donner un coup ne brûle pas.
func _chauffer(delta: float) -> void:
	if etat == Etat.MORT:
		return
	for cible: Node3D in get_tree().get_nodes_in_group("joueur"):
		if not trop_pres(cible.global_position):
			_colle.erase(cible)
			continue
		_colle[cible] = float(_colle.get(cible, 0.0)) + delta
		if _colle[cible] >= float(infernal["chaleur_delai_s"]) + 1.0:
			_colle[cible] -= 1.0
			_blesser(cible, float(infernal["chaleur_part_par_s"]), "sa chaleur")
			brule.emit(cible)


func trop_pres(point: Vector3) -> bool:
	return distance_bord(point) < float(infernal["chaleur_m"]) and absf(point.y - global_position.y) < HAUTEUR_TOUCHEE


# --- Ce qui le distingue des autres ennemis -------------------------------------------

# Zone rouge et chaleur : le bouclier n'y peut rien, il faut s'écarter.
func _blesser(cible: Node3D, part: float, avec: String) -> void:
	var combat := cible.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant():
		return
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	get_node("/root/Debug").annoncer_attaque(self, avec)
	combat.recevoir_degats(roundi(maximum * force * RegleDegats.avant_armure(part, rarete_de_reference())), true)


## Trop lourd : ni repoussé, ni étourdi, ni arrêté (controles_ennemi.gd).
func repoussable() -> bool:
	return false


## Rien ne l'interrompt.
func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0 or not est_sorti():
		return
	personnage.modifier_pv(-montant)
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	if not personnage.est_vivant():
		_mourir()
	elif etat == Etat.REPOS:
		_changer_etat(Etat.POURSUITE)


func _changer_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat != etat and not zone.is_empty():
		zone = {}
		coup_fini.emit(false)
	super(nouvel_etat)


# Lourd : il se tourne lentement, on peut le contourner.
func _regarder(direction: Vector3) -> void:
	var voulu := atan2(direction.x, direction.z) + decalage_orientation
	modele_racine.global_rotation.y = rotate_toward(modele_racine.global_rotation.y, voulu,
			deg_to_rad(float(infernal["rotation_degres_s"])) * get_physics_process_delta_time())


# Pendant son coup, il ne bouge pas : la zone rouge doit rester juste.
func _s_ecarter(vers_joueur: Vector3) -> void:
	if zone.is_empty():
		super(vers_joueur)


func _devant() -> Vector2:
	var angle := modele_racine.global_rotation.y - decalage_orientation
	return Vector2(sin(angle), cos(angle))


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("infernal", message)
