extends Node
## =============================================================================
## conduite_vive.gd — Un squelette qui n'attend pas son tour
## =============================================================================
## Quatre habitudes en plus de sa conduite d'origine :
##   le bond       de loin, il s'accroupit, un cercle se dessine, il saute dedans
##   le tour       entre deux coups, il tourne autour du héros au lieu de rester planté
##   l'enchaînement  un coup sur deux est suivi d'un second, puis il souffle plus longtemps
##   l'esquive     de temps en temps, il recule d'un pas devant un coup simple
## Un tireur fait un pas de côté entre deux tirs.
##
## Tout coup se voit venir : la terre se fend là où il retombe, le bouclier l'arrête, et le
## second coup se lève aussi haut que le premier. Un gros coup, lui, ne s'esquive pas.
##
## Un « geste » d'ennemi.gd, comme coup_annonce.gd, dont il partage le groupe et la
## limite : jamais plus de deux cercles à la fois. Système « ennemis_agressifs »,
## réglages : « ennemis » de data/combats_dynamiques.json.

signal commence
## [param abattu] : faux s'il a été arrêté.
signal fini(abattu: bool)
## Attendu par signes_coup_annonce.gd avec l'infernal (#451). Un bond manqué ne l'ouvre pas : jamais émis.
@warning_ignore("unused_signal")
signal ouvert(duree: float)

const NOM := "ConduiteVive"
const SYSTEME := "ennemis_agressifs"
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Signes := preload("res://scripts/signes_coup_annonce.gd")
const Reglages := preload("res://scripts/combats_dynamiques.gd")
const CLIP_BOND := "1H_Melee_Attack_Jump_Chop"
const CLIPS_COTE := {-1: "Running_Strafe_Left", 1: "Running_Strafe_Right"}
const HAUTEUR_TOUCHEE := 2.0

var fiche: Dictionary       ## ce que lit signes_coup_annonce.gd : rayon, durée, couleur
var annonce := 0.0          ## secondes avant qu'il retombe
var centre := Vector3.ZERO  ## où il retombe

var _ennemi: CharacterBody3D
var _regles: Dictionary
var _attente_bond := 0.0
var _attente_esquive := 0.0
var _repos := 0.0
var _depart := Vector3.ZERO
var _arrivee := Vector3.ZERO
var _recul := 0.0           # secondes d'esquive restantes
var _sens_recul := Vector3.ZERO
var _cote := 1              # le sens dans lequel il tourne
var _tourne := false
var _enchaine := false      # le prochain coup est le second
var _pas := 0.0             # tireur : secondes de pas de côté restantes
var _attente_pas := 0.0


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Appelé par ennemi.gd. Renvoie null si ce personnage garde sa conduite d'origine.
static func poser(ennemi: Node) -> Node:
	if not actif() or ennemi.donnees.get("famille", "") != "squelette":
		return null
	var conduite: Node = (load("res://scripts/conduite_vive.gd") as GDScript).new()
	conduite.name = NOM
	ennemi.add_child(conduite)
	return conduite


## Les gestes à charger avec les siens.
static func clips() -> Array:
	return [CLIP_BOND, Reglages.reglages()["ennemis"]["esquive"]["clip"]] + CLIPS_COTE.values() if actif() else []


static func boucles() -> Array:
	return CLIPS_COTE.values() if actif() else []


func _ready() -> void:
	_ennemi = get_parent()
	_regles = Reglages.reglages()["ennemis"]
	fiche = _regles["bond"]
	_attente_bond = randf() * float(fiche["recharge_s"])
	_attente_esquive = randf() * float(_regles["esquive"]["recharge_s"])
	_attente_pas = randf() * float(_regles["pas_de_cote"]["recharge_s"])
	_ennemi.gestes.append(self)
	_ennemi.mort.connect(annuler)
	_ennemi.coup_donne.connect(_apres_un_coup)
	add_child(Signes.new())
	_guetter.call_deferred()


# Il voit partir les coups simples de chaque joueur.
func _guetter() -> void:
	for joueur: Node in get_tree().get_nodes_in_group("joueur"):
		var auto := joueur.get_node_or_null("CombatJoueur/CoupAutomatique")
		if auto != null:
			joueur.get_node("CombatJoueur").geste_joue.connect(_sur_geste.bind(auto, joueur))


# --- Ce que lit ennemi.gd --------------------------------------------------------

## Au début de chaque image. Vrai : l'ennemi ne décide de rien cette fois.
func tenir(delta: float) -> bool:
	_attente_bond = maxf(_attente_bond - delta, 0.0)
	_attente_esquive = maxf(_attente_esquive - delta, 0.0)
	_attente_pas = maxf(_attente_pas - delta, 0.0)
	if annonce > 0.0:
		_sauter(delta)
		return true
	if _repos > 0.0:
		_repos = maxf(_repos - delta, 0.0)
		_glisser(Vector3.ZERO, delta)
		return true
	if _recul > 0.0:
		_recul = maxf(_recul - delta, 0.0)
		var fiche_esquive: Dictionary = _regles["esquive"]
		_glisser(_sens_recul * float(fiche_esquive["recul_m"]) / float(fiche_esquive["duree_s"]), delta)
		return true
	if _peut_bondir():
		_annoncer()
		return true
	return false


## Une blessure ne l'arrête pas en plein bond ; un contrôle, si.
func tient() -> bool:
	return annonce > 0.0


func annuler() -> bool:
	_repos = 0.0
	_recul = 0.0
	_enchaine = false
	if annonce <= 0.0:
		return false
	annonce = 0.0
	_attente_bond = fiche["recharge_s"]
	remove_from_group(CoupAnnonce.GROUPE)
	fini.emit(false)
	return true


## Vrai si [param point] est dans le cercle dessiné.
func touche(point: Vector3) -> bool:
	var ecart := point - centre
	return Vector2(ecart.x, ecart.z).length() <= fiche["rayon_m"] and absf(ecart.y) <= HAUTEUR_TOUCHEE


# --- Le bond ----------------------------------------------------------------------

func _peut_bondir() -> bool:
	if _attente_bond > 0.0 or not _ennemi.attaque.is_empty() or _ennemi.etat != _ennemi.Etat.POURSUITE \
			or not _ennemi.is_on_floor() or not is_instance_valid(_ennemi._joueur) or not _ennemi._joueur_vivant():
		return false
	var ecart: Vector3 = _ennemi._joueur.global_position - _ennemi.global_position
	var loin := Vector2(ecart.x, ecart.z).length()
	return loin >= fiche["de_m"] and loin <= fiche["a_m"] and absf(ecart.y) < 1.0 \
		and get_tree().get_node_count_in_group(CoupAnnonce.GROUPE) < int(Catalogue.reglages_controles()["annonces"]["a_la_fois"]) \
		and _ennemi._voit_joueur()


func _annoncer() -> void:
	var but: Vector3 = _ennemi._joueur.global_position
	var vers := (but - _ennemi.global_position) * Vector3(1.0, 0.0, 1.0)
	centre = Vector3(but.x, _ennemi.global_position.y, but.z)
	_depart = _ennemi.global_position
	# Il retombe juste devant le milieu du cercle : son arme, elle, l'atteint.
	_arrivee = centre - vers.normalized() * float(fiche["devant_m"])
	annonce = fiche["annonce_s"]
	add_to_group(CoupAnnonce.GROUPE)
	_ennemi._regarder(vers)
	_noter("bond", "annoncé")
	commence.emit()
	_ennemi._jouer(CLIP_BOND, true)
	_ennemi.lecteur.speed_scale = float(fiche["clip_frappe_s"]) / annonce


# Accroupi d'abord, puis en l'air : un mur l'arrête, et il retombe là.
func _sauter(delta: float) -> void:
	annonce = maxf(annonce - delta, 0.0)
	var vol: float = fiche["vol_s"]
	if annonce > vol:
		_glisser(Vector3.ZERO, delta)
		return
	var avance := 1.0 - annonce / vol
	var avant := 1.0 - minf(annonce + delta, vol) / vol
	var trajet := (_arrivee - _depart) * Vector3(1.0, 0.0, 1.0)
	_ennemi.velocity = trajet * (avance - avant) / delta
	_ennemi.velocity.y = 4.0 * float(fiche["hauteur_m"]) * (avance * (1.0 - avance) - avant * (1.0 - avant)) / delta
	_ennemi.move_and_slide()
	if annonce <= 0.0:
		_retomber()


func _retomber() -> void:
	remove_from_group(CoupAnnonce.GROUPE)
	_attente_bond = float(fiche["recharge_s"]) * randf_range(0.8, 1.3)
	_repos = fiche["repos_s"]
	_ennemi._recharge = maxf(_ennemi._recharge, float(fiche["repos_s"]))
	var suites := PackedStringArray()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var combat := joueur.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not touche(joueur.global_position) \
				or _ennemi.global_position.distance_to(_arrivee) > 1.5:  # un mur l'a arrêté
			continue
		suites.append("paré" if combat.bouclier_leve() else "touché")
		get_node("/root/Debug").annoncer_attaque(_ennemi, "bond")
		combat.recevoir_degats(_ennemi._degats_du_coup())
	_noter("bond", "esquivé" if suites.is_empty() else ", ".join(suites))
	if _ennemi.global_position.distance_to(_arrivee) <= 1.5:  # sinon un mur l'a arrêté, personne n'a rien évité
		CoupEvite.juger(get_tree(), touche, _ennemi, "bond")
	fini.emit(true)


# --- Entre deux coups ---------------------------------------------------------------

## Appelé par ennemi.gd après sa propre conduite, quand il est au contact.
func tourner(delta: float, vers_joueur: Vector3) -> void:
	if not _ennemi.attaque.is_empty():
		_faire_un_pas_de_cote(delta, vers_joueur)
		return
	var regle: Dictionary = _regles["tour"]
	# Le geste du coup d'avant est fini, le suivant n'est pas parti.
	var libre: bool = _ennemi._impact_dans < 0.0 and _ennemi._recharge > 0.05 and not _enchaine \
		and _ennemi._recharge < _ennemi.cadence_attaque - _ennemi.delai_impact - float(regle["apres_coup_s"]) \
		and _ennemi.etat == _ennemi.Etat.ATTAQUE
	if not libre:
		_cesser()
		return
	var a_plat := Vector3(vers_joueur.x, 0.0, vers_joueur.z)
	var loin := maxf(a_plat.length(), 0.1)
	var travers := a_plat.cross(Vector3.UP) / loin
	if _trop_derriere(-a_plat / loin, travers):
		_cote = -_cote
	var allure: float = _ennemi.vitesse * float(regle["part_vitesse"])
	# Il garde sa distance : ni collé, ni hors de portée.
	var radial := clampf((loin - _ennemi.portee_attaque * float(regle["part_portee"])) * 3.0, -1.0, 1.0)
	_ennemi.velocity.x += travers.x * _cote * allure + a_plat.x / loin * radial * allure * 0.6
	_ennemi.velocity.z += travers.z * _cote * allure + a_plat.z / loin * radial * allure * 0.6
	_marcher_de_cote(allure)


# Celui que le héros regarde reste devant lui ; les autres passent sur ses flancs, sans
# jamais finir dans son dos.
func _trop_derriere(du_heros: Vector3, travers: Vector3) -> bool:
	var joueur: Node3D = _ennemi._joueur
	var devant: Vector3 = joueur.devant()
	var ciblage := joueur.get_node_or_null("Ciblage")
	var vise: bool = ciblage != null and ciblage.cible_actuelle() == _ennemi
	var limite := deg_to_rad(float(_regles["tour"]["angle_vise_degres" if vise else "angle_degres"]))
	if devant.angle_to(du_heros) < limite:
		return false
	# S'il revient déjà vers l'avant, on le laisse faire.
	return (travers * _cote).dot(devant) <= 0.0


func _marcher_de_cote(allure: float) -> void:
	var clip: String = CLIPS_COTE[_cote]
	_tourne = true
	_ennemi._jouer(clip)
	var allures: Dictionary = _ennemi.reglages_animation().get("allures", {})
	_ennemi.lecteur.speed_scale = clampf(allure / float(allures.get(clip, 4.4)), 0.45, 1.6)


func _cesser() -> void:
	if not _tourne:
		return
	_tourne = false
	if _ennemi._impact_dans < 0.0 and _ennemi.etat == _ennemi.Etat.ATTAQUE:
		_ennemi._jouer(_ennemi.anim_repos)


# Un coup vient d'être porté : un second le suit parfois, puis il souffle.
func _apres_un_coup() -> void:
	_cote = -1 if randf() < 0.5 else 1
	if not _ennemi.attaque.is_empty():
		return
	var regle: Dictionary = _regles["enchainement"]
	if _enchaine:
		_enchaine = false
		_ennemi._recharge = _ennemi.cadence_attaque + float(regle["repos_en_plus_s"])
	elif randf() < float(regle["chance"]) and _ennemi.etat == _ennemi.Etat.ATTAQUE:
		_enchaine = true
		_ennemi._recharge = regle["entre_deux_s"]
		_noter("second coup", "à venir")


# --- L'esquive -----------------------------------------------------------------------

func _sur_geste(_clip: String, _duree: float, auto: Node, joueur: Node3D) -> void:
	var regle: Dictionary = _regles["esquive"]
	if auto._impact < 0.0 or auto._cible != _ennemi or not auto._tir().is_empty() or _attente_esquive > 0.0 \
			or annonce > 0.0 or _repos > 0.0 or _ennemi._impact_dans >= 0.0 or _enchaine \
			or not _ennemi.etat in [_ennemi.Etat.ATTAQUE, _ennemi.Etat.POURSUITE] \
			or _ennemi.gestes.any(func(g: Node) -> bool: return g.tient()):
		return
	_attente_esquive = regle["recharge_s"]
	if randf() >= float(regle["chance"]):
		return
	_sens_recul = ((_ennemi.global_position - joueur.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	_recul = regle["duree_s"]
	_ennemi._jouer(regle["clip"], true)
	_noter("esquive", "recule de %.1f m" % float(regle["recul_m"]))


# --- Les tireurs --------------------------------------------------------------------

func _faire_un_pas_de_cote(delta: float, vers_joueur: Vector3) -> void:
	if _ennemi.etat != _ennemi.Etat.ATTAQUE or _ennemi._impact_dans >= 0.0:
		_pas = 0.0
		_tourne = false
		return
	var regle: Dictionary = _regles["pas_de_cote"]
	if _pas <= 0.0:
		_cesser()
		if _attente_pas > 0.0 or _ennemi._recharge < regle["duree_s"]:
			return
		_attente_pas = float(regle["recharge_s"]) * randf_range(0.8, 1.2)
		_pas = regle["duree_s"]
		_cote = -_cote
	_pas -= delta
	var travers := (vers_joueur * Vector3(1.0, 0.0, 1.0)).normalized().cross(Vector3.UP)
	var allure: float = _ennemi.vitesse * float(regle["part_vitesse"])
	_ennemi.velocity.x = travers.x * _cote * allure
	_ennemi.velocity.z = travers.z * _cote * allure
	_marcher_de_cote(allure)


# --- Outils ---------------------------------------------------------------------------

func _glisser(vitesse: Vector3, delta: float) -> void:
	_ennemi.velocity = Vector3(vitesse.x,
		0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta, vitesse.z)
	_ennemi.move_and_slide()


# Dans le fichier de partie : [combat] bond de Guerrier : annoncé, puis touché, paré, esquivé.
func _noter(quoi: String, suite: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("combat", "%s de %s : %s" % [quoi, debug.id_de(_ennemi), suite])
