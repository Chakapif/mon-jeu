extends Node
## =============================================================================
## couvee.gd — Un moment du combat : Cethiel appelle deux de ses petits
## =============================================================================
## Un gardien et un voleur de runes (dragonnet.gd), une seule fois, dans le moment qui porte
## « couvee » (duel_dragons.json, « moments »). Le gardien vivant, la roche de Cethiel reste
## fermée, quoi qu'on fasse. Le voleur abattu près d'elle, gardien tombé, ses runes éclatent
## sur elle et l'ouvrent : plus il en portait, plus longtemps.
## Système « dragonnets » : éteint, ce moment n'existe pas (moments_dragons.gd).

const Dragonnet := preload("res://scripts/dragonnet.gd")
const SYSTEME := "dragonnets"
const OUVRE := "runes volées"

var duel: Node                # duel_dragons.gd
var _petits: Array[Node3D] = []
var _dans := -1.0             # secondes avant qu'ils arrivent
var _fauches := []            # par la charge en cours


func _ready() -> void:
	name = "Couvee"
	duel.moments.passe.connect(_sur_un_moment)


static func active() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func vivants() -> Array:
	return _petits.filter(func(p: Variant) -> bool: return is_instance_valid(p) and p.est_vivant())


func _de(role: int) -> Node3D:
	for petit: Node3D in vivants():
		if petit.role == role:
			return petit
	return null


## Le gardien vit : rien n'ouvre la roche de sa mère.
func protege() -> bool:
	return _de(Dragonnet.Role.GARDIEN) != null


## Celui que le héros a intérêt à abattre d'abord, ou null.
func a_abattre() -> Node3D:
	var gardien := _de(Dragonnet.Role.GARDIEN)
	return gardien if gardien != null else _de(Dragonnet.Role.VOLEUR)


func _sur_un_moment(_rang: int, _nom: String) -> void:
	_renvoyer()
	if duel.moments.en_cours().get("couvee", false):
		_dans = float(duel.reglages["passage_s"])


func _renvoyer() -> void:
	_dans = -1.0
	var partants := vivants()
	_petits.clear()
	for petit: Node3D in partants:
		petit.partir()
	if not partants.is_empty():
		duel.noter("les petits s'en vont (%d)" % partants.size())


func _physics_process(delta: float) -> void:
	if not is_instance_valid(duel.cethiel) or not duel.cethiel.est_vivant() or not duel.cethiel.en_combat():
		if _dans > 0.0 or not _petits.is_empty():
			_renvoyer()
		return
	if _dans > 0.0:
		_dans -= delta
		if _dans <= 0.0:
			_appeler()
	_faucher()


func _appeler() -> void:
	var mere: Node3D = duel.cethiel
	for role: int in [Dragonnet.Role.GARDIEN, Dragonnet.Role.VOLEUR]:
		var cote: Vector3 = mere.avant().cross(Vector3.UP) * (float(mere.rayon_corps) + 2.0) * (1.0 if role == Dragonnet.Role.GARDIEN else -1.0)
		var ou: Vector3 = duel.attaques._sol(mere.global_position + cote + Vector3.UP * 4.0) + Vector3.UP
		_petits.append(Dragonnet.faire_surgir(duel, role, ou))
	duel.attaques._jouer_son("rugissement", mere.global_position)
	duel.noter("Cethiel appelle deux petits : un gardien et un voleur de runes")


# Attirée sur eux, la charge de leur mère les renverse.
func _faucher() -> void:
	var mere: Node3D = duel.cethiel
	if mere.phase != mere.Phase.CHARGE:
		_fauches.clear()
		return
	for petit: Node3D in vivants():
		if not petit in _fauches and mere.distance_bord(petit.global_position) < 1.0:
			_fauches.append(petit)
			duel.noter("la charge de Cethiel fauche le %s" % petit._nom_du_role())
			petit.fauche()


## Appelé par un petit qui meurt, ses runes encore sur lui.
func tombe(petit: Node3D) -> void:
	if _dans < 0.0 and not petit in _petits:
		return
	duel.noter("le %s tombe" % petit._nom_du_role())
	if petit.role != Dragonnet.Role.VOLEUR or petit.portees == 0 or protege():
		return
	var fiche: Dictionary = duel.reglages["dragonnets"]
	if duel.cethiel.distance_bord(petit.global_position) > float(fiche["eclate_a_m"]):
		duel.noter("ses runes éclatent trop loin d'elle")
		return
	duel.coups.se_blesser("cethiel", float(fiche["blesse_part_par_rune"]) * petit.portees, OUVRE)
	duel.ouvrir_la_roche(float(fiche["ouvre_s_par_rune"]) * petit.portees, OUVRE)


## Les ronds de braise du gardien : [zone, dans combien de secondes].
func menaces() -> Array:
	var gardien := _de(Dragonnet.Role.GARDIEN)
	return [] if gardien == null or not is_instance_valid(gardien._anneau) else [[gardien.dans_la_zone, gardien.dans_combien()]]
