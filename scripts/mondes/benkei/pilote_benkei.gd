extends RefCounted
## =============================================================================
## pilote_benkei.gd — Un joueur appliqué contre Benkei, pour les tests
## =============================================================================
##   var pilote := Pilote.new(heros, benkei)
##   pilote.jouer(delta)         à chaque image physique
## Vraies touches, vraies capacités, un temps de réaction humain. Il sort de la braise, entre
## contre lui sous le cercle, saute la vague, pare l'or, et arrache un sabre quand Benkei
## est sans défense.

const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter"]
const MARCHE := 1.4          # m du bord de son corps, pour frapper
const BORD := 1.9            # m : les rambardes

var reaction := 0.28
## La part des attaques où il se trompe.
var rate := 0.0
var hasard := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _benkei: Node3D
var _temps := 0.0
var _vue := -1.0             # quand la zone en cours est apparue
var _zone: Array = []
var _se_trompe := false


func _init(heros: CharacterBody3D, benkei: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_benkei = benkei
	benkei.attaque_commence.connect(_sur_attaque)


## À appeler quand on n'en a plus besoin.
func finir() -> void:
	tout_relacher()
	_benkei.attaque_commence.disconnect(_sur_attaque)


func _sur_attaque(_nom: String) -> void:
	_se_trompe = hasard.randf() < rate


static func tout_relacher(sauf_le_saut := false) -> void:
	for touche: String in TOUCHES:
		if InputMap.has_action(touche) and not (sauf_le_saut and touche == "sauter"):
			Input.action_release(touche)


## Comme un joueur : la touche de saut s'appuie une fois et reste tenue jusqu'au décollage.
## Relâchée et rappuyée à chaque image, le saut ne partirait qu'une fois la touche lâchée.
static func sauter(heros: CharacterBody3D) -> void:
	if heros.is_on_floor() and not Input.is_action_pressed("sauter"):
		Input.action_press("sauter")


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher(_heros.is_on_floor() and _vague_pres())
	if not _benkei.est_vivant() or _benkei.etat == _benkei.Etat.STATUE:
		return
	if _benkei._forme != _zone:  # chaque coup d'une série se lit à part
		_zone = _benkei._forme.duplicate()
		_vue = _temps
	if not _se_trompe and (_sauter_la_vague() or _repondre()):
		return
	_se_battre()


# --- Répondre -----------------------------------------------------------------------

func _sauter_la_vague() -> bool:
	var pres := _vague_pres()
	if pres:
		sauter(_heros)
	return pres


func _vague_pres() -> bool:
	if not is_instance_valid(_benkei._vague) or _benkei._vague.is_queued_for_deletion() or not _benkei._vague.en_route():
		return false
	var ici := _ici()
	return _benkei._vague.fronts().any(func(x: float) -> bool: return absf(x - ici.x) < 2.0 and absf(x - ici.x) > 0.2)


func _repondre() -> bool:
	if _benkei.attaque == "or":
		return _parer()
	if not _benkei.etat in [_benkei.Etat.ANNONCE, _benkei.Etat.RUEE] and not _benkei.attaque == "hache" or _benkei.attaque == "" \
			or _temps - _vue < reaction:
		return false
	var ici := _ici()
	if not _menace(ici):
		return _benkei.attaque != "cercle"  # hors de la zone, il attend que le coup passe
	_filer(_sortie(ici))
	return true


func _parer() -> bool:
	var fiche: Dictionary = _benkei.reglages["attaques"]["or"]
	var reste: float = float(fiche["annonce_s"]) + float(fiche["elan_s"]) - _benkei._temps if _benkei.etat == _benkei.Etat.ANNONCE else 0.05
	_faire_face(_benkei.ici())
	if reste > 0.45:
		return false
	if _combat.recharge_restante("blocage") == 0.0:
		_combat.lancer("blocage")
	elif not _combat.bouclier_leve() and reste < 0.26 and _combat.recharge_restante("dash") == 0.0:
		_faire_face(ici_apres(_ici() - _benkei.ici()))
		_combat.lancer("dash")
	return true


func ici_apres(sens: Vector2) -> Vector2:
	return _ici() + sens.normalized() * 6.0


func _menace(point: Vector2) -> bool:
	return _marge(point) < 0.35


# À combien du bord de la zone, dehors ; négatif dedans.
func _marge(point: Vector2) -> float:
	var marge := INF
	for boucle: PackedVector2Array in _benkei._forme:
		if Geometry2D.is_point_in_polygon(point, boucle):
			return -1.0
		for i in boucle.size():
			marge = minf(marge, Geometry2D.get_closest_point_to_segment(point, boucle[i], boucle[(i + 1) % boucle.size()]).distance_to(point))
	return marge


# Le point sûr le plus proche, sur les planches.
func _sortie(ici: Vector2) -> Vector2:
	var choisie := Vector2.INF
	for x in range(-24, 25):
		for z in range(-4, 5):
			var point := Vector2(ici.x + x * 0.25, z * BORD / 4.0)
			if absf(point.x) < 14.5 and _marge(point) > 0.45 and point.distance_to(ici) < choisie.distance_to(ici):
				choisie = point
	return choisie if choisie != Vector2.INF else ici


func _filer(vers: Vector2) -> void:
	_faire_face(vers)
	Input.action_press("avancer")
	if vers.distance_to(_ici()) > 2.4 and _combat.recharge_restante("dash") == 0.0:
		_combat.lancer("dash")


# --- Se placer et frapper -------------------------------------------------------------

func _se_battre() -> void:
	if _benkei.vulnerable() or _benkei.volee.tenue:
		_arracher_un_sabre()
	if _heros.get_node("Ciblage").cible_actuelle() != _benkei.cible and _benkei.cible.touchable:
		_heros.get_node("Ciblage").attaquer(_benkei.cible)
	if _benkei.cible.distance_bord(_heros.global_position) > MARCHE:
		_faire_face(_benkei.ici())
		Input.action_press("avancer")
	else:
		_faire_face(_benkei.ici())
	if _combat.incante():
		return
	for attaque: String in ["coup_puissant", "lancer_poignards"]:
		_combat.lancer(attaque)


func _arracher_un_sabre() -> void:
	var lame: Node3D = _benkei._monde.lame_du_heros
	if not lame.tenue:
		lame.arracher()


# --- Outils -------------------------------------------------------------------------

func _ici() -> Vector2:
	return _benkei._plan(_heros)


func _faire_face(point: Vector2) -> void:
	var vers := point - _ici()
	if vers.length() > 0.05:
		_heros.cap = atan2(vers.x, vers.y)
		_heros.camera_rig.rotation.y = _heros.cap + PI
