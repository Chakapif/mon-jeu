extends "res://scripts/ennemi.gd"
## =========================================================================
## ennemi_annonce.gd — Un squelette qui annonce ses coups (#90)
## =========================================================================
## Remplace ennemi.gd quand le système "combat_action" est actif. Repos,
## poursuite, abandon, butin et réapparition viennent d'ennemi.gd ; ici, il n'y a
## que la façon de se battre et de se montrer.
##
## Mêlée : il court à sa place autour du joueur (melee_ennemis.gd), annonce son
## coup, puis frappe là où il regardait :
##   orange   il vise encore
##   rouge    il ne peut plus changer de direction : c'est le moment d'esquiver
## Un tireur garde ses tirs droits, annoncés de la même façon.
##
## Seul un coup fort l'interrompt. Pas de barre de vie : les yeux rouges et un
## liseré disent qu'il te poursuit, et il perd des os à mesure qu'il s'abîme.

enum Coup { AUCUN, PREPARE, DECOUVERT }

## Clip d'attaque -> [bras levé à partir de, jusqu'à, impact], secondes du clip.
const GESTES := {
	"1H_Melee_Attack_Chop": [0.40, 0.50, 0.60],
	"1H_Melee_Attack_Slice_Diagonal": [0.20, 0.32, 0.42],
	"2H_Melee_Attack_Chop": [0.45, 0.66, 0.85],
}
const DUREE_COUP := 0.13        # fin de la préparation : l'arme s'abat
const DISTANCE_PLACE := 6.0     # plus près, il rejoint sa place autour du joueur
const DUREE_INTERRUPTION := 0.35
const ECLAIR := 0.09
const FREIN_POUSSEE := 18.0
## Part de vie en dessous de laquelle il perd chapeau et cape, puis un bras.
const ABIME := 0.71
const TRES_ABIME := 0.42
const COULEUR_VISE := Color(1.0, 0.55, 0.05)
const COULEUR_FRAPPE := Color(1.0, 0.08, 0.02)
const COULEUR_SONNE := Color(1.0, 0.9, 0.2)
const LISERE := Color(1.0, 0.12, 0.05, 0.75)

static var _matiere_yeux: StandardMaterial3D

## Sa place autour du joueur, donnée par melee_ennemis.gd.
var place_angle := 0.0
var place_rayon := 1.6

var _coup: Coup = Coup.AUCUN
var _temps := 0.0          # depuis le début de cette phase du coup
var _repos := 0.0
var _poussee := Vector3.ZERO
var _fige := 0.0
var _allure := 1.0
var _angle := 0.0          # où il regarde (radians, dans le monde)
var _en_marche := true
var _eclair := 0.0
var _sonne := false
var _cadence_tir := 1.0    # le geste d'un tireur, ralenti sur sa préparation
var _teinte: ShaderMaterial
var _pieces: Array[Node] = []
var _yeux: Array[Node] = []
var _effets: Node
var _melee: Node


func _ready() -> void:
	$BarreVie.free()
	super()
	_effets = get_tree().get_first_node_in_group("effets_combat")
	_melee = get_tree().get_first_node_in_group("melee_ennemis")
	collision_mask = 1  # ils se repoussent entre eux sans se bloquer (_ajuster_vitesse)
	if attaque.is_empty():
		portee_attaque = Catalogue.reglage("coup_distance")
	else:
		_cadence_tir = delai_impact / Catalogue.reglage("coup_preparation")
		delai_impact = Catalogue.reglage("coup_preparation")
	_angle = global_rotation.y
	_pieces = modele_racine.find_children("*", "MeshInstance3D", true, false)
	_yeux = modele_racine.find_children("*Eyes*", "MeshInstance3D", true, false)
	_teinte = _effets.creer_teinte()
	personnage.pv_change.connect(_montrer_les_degats)


## Vrai tant qu'il en veut au joueur.
func poursuit() -> bool:
	return etat in [Etat.POURSUITE, Etat.ATTAQUE, Etat.TOUCHE]


## Vrai pendant l'annonce de son coup ou de son tir : le moment du contre.
func prepare_un_coup() -> bool:
	return est_vivant() and (_coup == Coup.PREPARE or (not attaque.is_empty() and _impact_dans >= 0.0))


# De 0 (il commence) à 1 (il frappe).
func _avancement() -> float:
	var duree := Catalogue.reglage("coup_preparation")
	return _temps / duree if _coup == Coup.PREPARE else 1.0 - _impact_dans / duree


## Vrai quand sa direction est choisie : il est au rouge.
func va_frapper() -> bool:
	return prepare_un_coup() and _avancement() >= Catalogue.reglage("coup_suivi")


# --- À chaque image ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_eclair = maxf(_eclair - delta, 0.0)
	if _fige > 0.0:
		_fige -= delta
		lecteur.speed_scale = 0.0
		_colorer()
		return
	lecteur.speed_scale = _allure
	_temps += delta
	_repos -= delta
	super(delta)
	if not est_vivant():
		return
	# Le corps tourne en douceur, et se redresse après un choc.
	modele_racine.rotation.y = lerp_angle(modele_racine.rotation.y,
		_angle + decalage_orientation - global_rotation.y, minf(14.0 * delta, 1.0))
	modele_racine.rotation.x = lerpf(modele_racine.rotation.x, 0.0, minf(10.0 * delta, 1.0))
	_colorer()


func _regarder(direction: Vector3) -> void:
	_angle = atan2(direction.x, direction.z)


func _jouer(nom: String, depuis_le_debut := false) -> void:
	super(nom, depuis_le_debut)
	_allure = lecteur.speed_scale
	if nom == anim_attaque and not attaque.is_empty():
		_regler_l_allure(_cadence_tir)


func _regler_l_allure(allure: float) -> void:
	_allure = allure
	lecteur.speed_scale = allure


func _ajuster_vitesse(delta: float) -> void:
	velocity += _poussee
	_poussee = _poussee.move_toward(Vector3.ZERO, FREIN_POUSSEE * delta)
	if not poursuit():
		return
	# Ils se poussent doucement au lieu de se superposer.
	for autre in _melee.engages:
		if autre == self or not is_instance_valid(autre):
			continue
		var ecart: Vector3 = global_position - autre.global_position
		ecart.y = 0.0
		if ecart.length() < 1.0:
			if ecart.length() < 0.01:
				ecart = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
			velocity += ecart.normalized() * (1.0 - ecart.length()) * 6.0


func _changer_etat(nouvel_etat: Etat) -> void:
	var avant := etat
	super(nouvel_etat)
	if etat == avant:
		return
	_coup = Coup.AUCUN
	_sonne = false
	if avant == Etat.REPOS and etat == Etat.POURSUITE:
		_effets.texte(global_position + Vector3.UP * 2.6, "!", Color(1.0, 0.3, 0.1), 150, 0.8)
	for yeux: MeshInstance3D in _yeux:
		yeux.material_override = _rouge_des_yeux() if poursuit() else null


static func _rouge_des_yeux() -> StandardMaterial3D:
	if _matiere_yeux == null:
		_matiere_yeux = StandardMaterial3D.new()
		_matiere_yeux.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_matiere_yeux.albedo_color = Color(1.0, 0.05, 0.02)
		# Un peu plus gros : ils se voient de loin.
		_matiere_yeux.grow = true
		_matiere_yeux.grow_amount = 0.015
	return _matiere_yeux


# --- Se placer ----------------------------------------------------------------------

func _avancer(delta: float, cible: Vector3) -> void:
	if etat == Etat.POURSUITE and attaque.is_empty() \
			and _vers_joueur().length() < DISTANCE_PLACE and _voit_joueur():
		_rejoindre_sa_place(delta)
		return
	_jouer(anim_poursuite)
	super(delta, cible)


# En tournant autour du joueur, sans lui passer au travers.
func _rejoindre_sa_place(delta: float) -> void:
	var vers := _vers_joueur()
	_regarder(vers)
	var ici := atan2(-vers.x, -vers.z)
	var ecart := angle_difference(ici, place_angle)
	var rayon := place_rayon
	if absf(ecart) > 0.6:
		ecart = clampf(ecart, -0.6, 0.6)
		rayon = maxf(rayon, 2.2)
	var but := _joueur.global_position + Vector3(sin(ici + ecart), 0.0, cos(ici + ecart)) * rayon
	var trajet := Vector3(but.x - global_position.x, 0.0, but.z - global_position.z)
	# Une fois en place, il ne bouge plus pour un petit écart, sauf s'il ne peut pas
	# frapper de là.
	_en_marche = trajet.length() > (0.2 if _en_marche or vers.length() > portee_attaque else 0.6)
	if not _en_marche:
		_jouer(anim_repos)
		return
	var direction := trajet.normalized()
	if _detour_restant > 0.0:
		_detour_restant -= delta
		direction = _detour
	velocity.x = direction.x * vitesse
	velocity.z = direction.z * vitesse
	_jouer(anim_poursuite)


func _vers_joueur() -> Vector3:
	var vers := _joueur.global_position - global_position
	return Vector3(vers.x, 0.0, vers.z)


# --- Frapper ------------------------------------------------------------------------

func _attaquer(delta: float, _vers: Vector3, a_portee: bool) -> void:
	match _coup:
		Coup.PREPARE:
			_preparer()
		Coup.DECOUVERT:
			if _temps >= Catalogue.reglage("coup_decouvert"):
				_coup = Coup.AUCUN
				_repos = randf_range(Catalogue.reglage("coup_repos_min"), Catalogue.reglage("coup_repos_max"))
		Coup.AUCUN:
			if a_portee and _repos <= 0.0 and _melee.peut_attaquer():
				_commencer_un_coup()
			elif _vers_joueur().length() <= portee_attaque + 0.5:
				_rejoindre_sa_place(delta)
			else:
				_changer_etat(Etat.POURSUITE)


func _commencer_un_coup() -> void:
	_melee.noter_attaque()
	_coup = Coup.PREPARE
	_temps = 0.0
	_jouer(anim_attaque, true)
	_regler_l_allure(_geste()[0] / (_attente() * 0.6))


func _geste() -> Array:
	return GESTES.get(anim_attaque, GESTES["1H_Melee_Attack_Chop"])


func _attente() -> float:
	return Catalogue.reglage("coup_preparation") - DUREE_COUP


# Le bras se lève, reste en l'air, puis s'abat pendant DUREE_COUP.
func _preparer() -> void:
	var geste := _geste()
	var attente := _attente()
	if _avancement() < Catalogue.reglage("coup_suivi"):
		_regarder(_vers_joueur())
		if _vers_joueur().length() > 1.4:
			_foncer(Catalogue.reglage("coup_marche"))
	if _temps >= Catalogue.reglage("coup_preparation"):
		_coup = Coup.DECOUVERT
		_temps = 0.0
		_regler_l_allure(1.0)
		_frapper()
	elif _temps >= attente:
		_regler_l_allure((geste[2] - geste[1]) / DUREE_COUP)
		if _vers_joueur().length() > 1.2:
			_foncer(Catalogue.reglage("coup_elan") / DUREE_COUP)
	elif _temps >= attente * 0.6:
		_regler_l_allure((geste[1] - geste[0]) / (attente * 0.4))


func _devant() -> Vector3:
	return Vector3(sin(_angle), 0.0, cos(_angle))


func _foncer(allure: float) -> void:
	velocity.x = _devant().x * allure
	velocity.z = _devant().z * allure


func _frapper() -> void:
	coup_donne.emit()
	var portee := Catalogue.reglage("coup_portee")
	var arc := Catalogue.reglage("coup_angle")
	_effets.balayage(global_position, _angle, arc, portee, Color(1.0, 0.25, 0.1, 0.4), 0.14)
	var vers := _vers_joueur()
	if vers.length() > portee or rad_to_deg(_devant().angle_to(vers)) > arc / 2.0:
		return
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat == null:
		return
	if _joueur.global_position.y - global_position.y >= Catalogue.reglage("saut_hauteur_sure"):
		combat.coup_evite()  # le coup passe sous ses pieds
	else:
		combat.recevoir_degats(degats, -vers, self)


# --- Encaisser ------------------------------------------------------------------------

## Appelé par les projectiles : il encaisse sans s'arrêter.
func subir_degats(montant: int) -> void:
	encaisser(montant, -_vers_joueur().normalized() * 2.0 if _joueur != null else Vector3.ZERO)


## [param interrompt] : seul un coup fort arrête son geste. [param etourdi] :
## durée de l'étourdissement, en secondes.
func encaisser(montant: int, poussee: Vector3, interrompt := false, etourdi := 0.0) -> void:
	if etat == Etat.MORT or montant <= 0:
		return
	_eclair = ECLAIR
	_poussee = poussee  # lue quand il perd des os et par _mourir()
	_effets.eclats(global_position + Vector3.UP * 1.1, poussee.normalized(), 5, global_position.y)
	personnage.modifier_pv(-montant)
	if not personnage.est_vivant():
		_mourir()
		return
	modele_racine.rotation.x = -0.22
	if etat == Etat.RETOUR:
		_poussee = Vector3.ZERO
		return  # il encaisse sans répondre, comme dans ennemi.gd
	if interrompt:
		_etourdir(etourdi)
		return
	_fige = _effets.ARRET_ARME
	if prepare_un_coup():
		_poussee = Vector3.ZERO  # il tient bon : son coup reste lisible
	if etat == Etat.REPOS:
		_changer_etat(Etat.POURSUITE)


func _etourdir(duree: float) -> void:
	_changer_etat(Etat.TOUCHE)
	_reaction = maxf(duree, DUREE_INTERRUPTION)
	_repos = maxf(_repos, _reaction + 0.3)
	_jouer(anim_touche, true)
	_sonne = duree > 0.0
	if _sonne:
		_regler_l_allure(0.5)
		_effets.texte(global_position + Vector3.UP * 2.4, "Sonné", COULEUR_SONNE, 48)


# Le corps vole en éclats ; il reste un tas d'os à fouiller.
func _mourir() -> void:
	super()
	_effets.exploser(self, _poussee)
	modele_racine.visible = false
	add_child(_effets.tas_d_os(self))


# --- Se montrer -------------------------------------------------------------------------

func _colorer() -> void:
	var teinte := Color(0, 0, 0, 0)
	if _eclair > 0.0:
		teinte = Color(1.0, 1.0, 1.0, 0.9)
	elif va_frapper():
		teinte = Color(COULEUR_FRAPPE, 0.65 + 0.2 * sin(_avancement() * 40.0))
	elif prepare_un_coup():
		teinte = Color(COULEUR_VISE, 0.25 + 0.3 * _avancement())
	elif _sonne and etat == Etat.TOUCHE:
		teinte = Color(COULEUR_SONNE, 0.25 + 0.15 * sin(_reaction * 14.0))
	_effets.teinter(_teinte, _pieces, teinte, LISERE if poursuit() else Color(0, 0, 0, 0))


# Il perd chapeau et cape, puis un bras et ce qu'il tenait. Soigné, il les retrouve.
func _montrer_les_degats(pv: int, maximum: int) -> void:
	if pv <= 0:
		return
	var part := float(pv) / maximum
	for piece: MeshInstance3D in _pieces:
		var perdue := (part <= ABIME and _est_un_chapeau(piece)) \
			or (part <= TRES_ABIME and _est_a_gauche(piece))
		if perdue and piece.visible and poursuit() and not _effets.est_un_tissu(piece):
			_effets.projeter(piece, _poussee, global_position.y)
		piece.visible = not perdue


func _est_un_chapeau(piece: Node) -> bool:
	return "Helmet" in piece.name or "Hood" in piece.name or "Hat" in piece.name \
		or _effets.est_un_tissu(piece)


func _est_a_gauche(piece: Node) -> bool:
	if "ArmLeft" in piece.name or "Jaw" in piece.name:
		return true
	var parent := piece.get_parent()
	while parent != modele_racine and not parent is BoneAttachment3D:
		parent = parent.get_parent()
	return parent is BoneAttachment3D and parent.bone_name == "handslot.l"
