extends Node
## =============================================================================
## mise_a_terre.gd — Projeté en l'air, à terre, puis relevé
## =============================================================================
## Une suite de controles_ennemi.gd, qui le crée à la première projection :
##     controles.projeter(direction, metres, force)   # force : 1 au centre, 0 au bord
## Selon le corps touché :
## - un ennemi ordinaire s'envole, retombe, reste au sol, puis se relève. Pendant ce
##   temps il ne frappe pas, et prend les coups comme debout ;
## - un grand (éléphant, infernal, gardien, brute) chancelle sur place ;
## - un boss a un petit recul du corps, et continue ce qu'il faisait.
## Tout juste relevé, il ne retombe pas : il est repoussé debout, comme avant.
##
## Réglages : data/controles.json, « a_terre ». Système « mise_a_terre », carte
## d'essai. Code maison : Godot fournit le déplacement (move_and_slide), pas ces états.
## Aucun rayon, aucune recherche : une projection coûte ce que coûte un pas. La collision
## de l'ennemi n'est jamais changée.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const SYSTEME := "mise_a_terre"
## Le relevé des modèles KayKit ; sans lui, la chute est jouée à l'envers.
const CHUTE := "Death_A"
const RELEVE := "Lie_StandUp"
## Secondes avant de chercher le sol : au départ, il y est encore.
const DECOLLAGE := 0.1

enum Etape { RIEN, EN_L_AIR, AU_SOL, SE_RELEVE }

var etape := Etape.RIEN

var _controles: Node
var _ennemi: CharacterBody3D
var _regles: Dictionary
var _elan := Vector3.ZERO     # à plat, m/s
var _depuis := 0.0            # secondes dans cette étape
var _duree := 0.0             # de cette étape
var _parti_de := 0.0          # hauteur de départ
var _mur_touche := false
var _repit := 0.0             # tout juste relevé : il ne retombe pas
var _chancelle := 0.0
var _retenu := false          # un grand dont on a arrêté les pas
var _corps: Node3D            # ce qui penche : le modèle, sous modele_racine
var _pose := Transform3D.IDENTITY
var _recul: Tween             # celui d'un boss


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Le geste à charger avec ceux d'un ennemi.
static func clips() -> Array:
	return [RELEVE] if actif() else []


## Les points de vie que prend un choc de [param base] points, réglés comme ceux d'un sort.
static func degats(heros: Personnage, base: float) -> int:
	return heros.degats_de(roundi(base), heros.bonus_de_degats())


func _ready() -> void:
	name = "MiseATerre"
	_controles = get_parent()
	_ennemi = _controles.get_parent()
	_regles = Catalogue.reglages_controles()["a_terre"]
	if _ennemi.modele_racine.get_child_count() > 0:
		_corps = _ennemi.modele_racine.get_child(0) as Node3D
	set_physics_process(false)


## Vrai tant qu'il est en l'air, au sol, ou en train de se relever.
func occupe() -> bool:
	return etape != Etape.RIEN


func en_repit() -> bool:
	return _repit > 0.0


## Trop lourd pour s'envoler. Un corps agrandi a une plus grande capsule (ennemi.gd).
func est_grand() -> bool:
	var forme := _ennemi.collision.shape as CapsuleShape3D
	return not _ennemi.repoussable() or forme != null and forme.height >= float(_regles["grand_des_m"])


# --- Un ennemi ordinaire -------------------------------------------------------

## [param force] : 1 au centre du choc, 0 au bord. La hauteur et la distance en dépendent.
func projeter(direction: Vector3, metres: float, force: float) -> void:
	var hauteur := lerpf(_regles["hauteur_m"][0], _regles["hauteur_m"][1], force)
	_ennemi.velocity.y = sqrt(2.0 * _ennemi.gravite * hauteur)
	var en_l_air: float = 2.0 * _ennemi.velocity.y / _ennemi.gravite
	_elan = direction * metres * lerpf(_regles["part_au_bord"], 1.0, force) / en_l_air
	_parti_de = _ennemi.global_position.y
	_mur_touche = false
	_passer(Etape.EN_L_AIR, en_l_air)
	# Soulevé de face, il tombe sur le dos, les pieds vers le choc.
	_ennemi._regarder(-direction)
	_jouer_la_chute(en_l_air)


## Appelé par controles_ennemi.gd à chaque image. Vrai : il est tenu.
func tenir(delta: float) -> bool:
	if etape == Etape.RIEN:
		return false
	_depuis += delta
	if etape == Etape.EN_L_AIR:
		_voler(delta)
		return true
	# Au sol comme au relevé, il suit ce qui le porte, et tombe si le sol se dérobe.
	_ennemi.velocity = Vector3(0.0,
		0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta, 0.0)
	_ennemi.move_and_slide()
	if _depuis < _duree:
		return true
	if etape == Etape.AU_SOL:
		_passer(Etape.SE_RELEVE, _regles["releve_s"])
		_jouer_le_releve()
	else:
		_debout()
	return true


func _voler(delta: float) -> void:
	_ennemi.velocity = Vector3(_elan.x, _ennemi.velocity.y - _ennemi.gravite * delta, _elan.z)
	_ennemi.move_and_slide()
	if not _mur_touche:
		var mur: Node = _controles._obstacle_de_face()
		if mur != null:
			_heurter(mur)
			if not occupe():
				return  # il en est mort
	if _depuis > DECOLLAGE and _ennemi.is_on_floor():
		_atterrir()
	elif _depuis > float(_regles["air_max_s"]):
		# Rien sous lui : perdu dans le vide, il meurt là où il se tenait, butin compris.
		_controles._reposer()
		_controles._noter("perdu dans le vide")
		get_node("/root/Debug").annoncer_coup("chute")
		_ennemi.subir_degats(_ennemi.personnage.obtenir_pv())


func _heurter(mur: Node) -> void:
	_mur_touche = true
	_elan = Vector3.ZERO
	_controles.choc.emit(mur)
	_blesser(degats(get_node("/root/Joueur").personnage, _regles["mur_degats"]), "mur")


func _atterrir() -> void:
	var tombe := _parti_de - _ennemi.global_position.y
	_passer(Etape.AU_SOL, randf_range(_regles["couche_s"][0], _regles["couche_s"][1]))
	_controles.atterri.emit()
	var trop := tombe - float(_regles["chute_sans_danger_m"])
	if trop <= 0.0:
		return
	# Tombé d'une île ou d'un rempart, il continue en bas : on ne l'y remonte pas.
	_controles._dernier_sur = _ennemi._navigation.point_praticable(_ennemi.global_position) \
		if _ennemi._navigation.est_prete() else _ennemi.global_position
	_controles._noter("tombé de %.1f m" % tombe)
	# Sinon degats_de_chute.gd compte déjà cette chute.
	if Catalogue.reglage("chute_ennemis") <= 0.0:
		_blesser(roundi(trop * float(_regles["chute_pv_part_par_m"]) * _ennemi.personnage.obtenir_pv_max()), "chute")


func _debout() -> void:
	_passer(Etape.RIEN, 0.0)
	_repit = _regles["repit_s"]
	set_physics_process(true)
	_controles._sol_a_verifier = true  # à l'image suivante : sait-il revenir d'ici ?
	_ennemi._jouer(_ennemi.anim_poursuite if _ennemi.etat == _ennemi.Etat.RETOUR else _ennemi.anim_repos)
	_controles._noter("relevé")


func _passer(nouvelle: Etape, duree: float) -> void:
	etape = nouvelle
	_depuis = 0.0
	_duree = duree


func _blesser(combien: int, cause: String) -> void:
	get_node("/root/Debug").annoncer_coup(cause)
	CoupDonne.porter(_ennemi, combien, false)


# --- Ses gestes ----------------------------------------------------------------

func _clip(nom: String) -> String:
	var complet: String = _ennemi.bibliotheque_animations + "/" + nom
	return complet if nom != "" and _ennemi.lecteur.has_animation(complet) else ""


# Il touche le sol un peu avant la fin du geste, et finit de s'étaler.
func _jouer_la_chute(en_l_air: float) -> void:
	var clip := _clip(_ennemi.anim_mort)
	if clip == "":
		return
	var lecteur: AnimationPlayer = _ennemi.lecteur
	lecteur.speed_scale = 1.0
	lecteur.stop(true)
	lecteur.play(clip, 0.1, lecteur.get_animation(clip).length / (en_l_air + 0.15))


func _jouer_le_releve() -> void:
	var lecteur: AnimationPlayer = _ennemi.lecteur
	lecteur.speed_scale = 1.0
	var clip := _clip(RELEVE) if _ennemi.anim_mort == CHUTE else ""
	if clip != "":
		lecteur.play(clip, 0.15, lecteur.get_animation(clip).length / _duree)
		return
	clip = _clip(_ennemi.anim_mort)
	if clip != "":
		lecteur.play(clip, 0.0, -lecteur.get_animation(clip).length / _duree, true)


# --- Les grands et les boss ------------------------------------------------------

## Un grand penche d'un côté puis de l'autre. S'il ne préparait pas un coup, il s'arrête :
## retarder un coup déjà annoncé le ferait tomber à côté de son annonce.
func chanceler() -> void:
	if _chancelle > 0.0 or _corps == null:
		return
	_chancelle = _regles["chancelle_s"]
	_pose = _corps.transform
	_retenu = _ennemi.is_physics_processing() and _ennemi.etat != _ennemi.Etat.ATTAQUE
	if _retenu:
		_ennemi.set_physics_process(false)
	set_physics_process(true)
	_controles._noter("chancelle" if _retenu else "chancelle sans lâcher son coup")


## Un boss : son corps part un peu en arrière et revient. Rien d'autre ne change.
func tressaillir(direction: Vector3) -> void:
	if _corps == null or _recul != null and _recul.is_running():
		return
	_pose = _corps.transform
	var ecart: Vector3 = _ennemi.modele_racine.global_basis.inverse() * (direction * float(_regles["boss_recul_m"]))
	_recul = create_tween()
	_recul.tween_property(_corps, "position", _pose.origin + ecart, 0.08).set_ease(Tween.EASE_OUT)
	_recul.tween_property(_corps, "position", _pose.origin, 0.3)
	_controles._noter("encaisse le choc sans s'arrêter")


func _physics_process(delta: float) -> void:
	_repit = maxf(_repit - delta, 0.0)
	if _chancelle > 0.0:
		_chancelle = maxf(_chancelle - delta, 0.0)
		var part := _chancelle / float(_regles["chancelle_s"])
		_corps.transform = _pose.rotated_local(Vector3.BACK, sin(part * TAU * 1.5) * 0.16 * part)
		if _chancelle <= 0.0:
			_corps.transform = _pose
			if _retenu:
				_ennemi.set_physics_process(true)
	if _repit <= 0.0 and _chancelle <= 0.0:
		set_physics_process(false)


## À sa mort : tout est rendu dans l'image même, son geste de mort décide de la suite.
func arreter() -> void:
	_passer(Etape.RIEN, 0.0)
	_repit = 0.0
	if _recul != null and _recul.is_running():
		_recul.kill()
		_corps.transform = _pose
	if _chancelle > 0.0:
		_corps.transform = _pose
	_chancelle = 0.0
	set_physics_process(false)
