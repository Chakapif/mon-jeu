extends Node
## =============================================================================
## dragon_ile.gd — Le dragon vert se pose sur la dernière île
## =============================================================================
## Système « dragon_sur_l_ile » (Jeanzantest), créé par dragon_combat.gd. Cethiel vaincu
## (« attendu », donné par evenement_manche.gd), il se pose au milieu de l'île dès que le
## héros y arrive, face à lui, et n'en repart plus : plus de combat en vol, plus de piqué
## ni de mur de feu. On ne le blesse que posé, et depuis l'île. Ce qu'il fait alors :
## dragon_ile_attaques.gd.
## Réglages : data/dragon_ile.json.

enum Etat { EN_VOL, ARRIVE, POSE }

const AttaquesAuSol := preload("res://scripts/dragon_ile_attaques.gd")
const CHEMIN := "res://scripts/bdd/data/dragon_ile.json"
const DESSOUS := 1.0   # m sous le sol de l'île : on en est tombé
const AU_BORD := 1.5   # m à l'intérieur du bord : on n'est plus sur le pont

var reglages: Dictionary
var etat := Etat.EN_VOL
## Ce qu'il fait une fois posé.
var coups: AttaquesAuSol
## Vrai quand Cethiel est vaincu : le dragon peut se poser.
var attendu := false

var _dragon: Path3D
var _attaques: Node
var _joueur: CharacterBody3D
var _temps := 0.0
var _campe := false
var _camera_loin := false
var _depart := Transform3D.IDENTITY
var _arrivee := Transform3D.IDENTITY


func _init(dragon: Path3D, attaques: Node) -> void:
	name = "Ile"
	_dragon = dragon
	_attaques = attaques
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	coups = AttaquesAuSol.new(self, dragon)
	add_child(coups)


## Appelé à chaque image par dragon_combat.gd, tant que le dragon vit.
func avancer(joueur: CharacterBody3D, delta: float) -> void:
	_joueur = joueur
	ecarter_la_camera(etat != Etat.EN_VOL and sur_l_ile(_joueur.global_position))
	match etat:
		Etat.EN_VOL:
			if attendu and _joueur.is_on_floor() and sur_l_ile(_joueur.global_position, AU_BORD):
				_quitter_le_ciel()
		Etat.ARRIVE:
			_descendre(delta)
		Etat.POSE:
			coups.avancer(joueur, delta)


func pose() -> bool:
	return etat == Etat.POSE


## Le héros peut le blesser : pas depuis le pont, ni une fois tombé.
func se_frappe() -> bool:
	return pose() and sur_l_ile(_joueur.global_position)


## Au-dessus de l'île, à toute hauteur : un bond compte.
func sur_l_ile(point: Vector3, marge := 0.0) -> bool:
	var iles := _iles()
	if iles == null:
		return false
	var ecart := point - sol()
	return ecart.y > -DESSOUS and Vector2(ecart.x, ecart.z).length() <= rayon() - marge


## Du milieu de l'île à son bord.
func rayon() -> float:
	var iles := _iles()
	return iles.positions[-1].w if iles != null else 0.0


## Le milieu de l'île, au niveau de l'herbe.
func sol() -> Vector3:
	var iles := _iles()
	return iles.to_global(iles.centre(iles.positions.size() - 1)) if iles != null else Vector3.ZERO


## Où il regarde, à plat.
func cap() -> float:
	var avant: Vector3 = _dragon.corps().global_basis.z
	return atan2(avant.x, avant.z)


## Posé, il pivote sur place.
func tourner(angle: float) -> void:
	_dragon.imposer(_pose_au_sol(cap() + angle), 1.0)


## Il est trop grand pour la vue habituelle : elle recule tant qu'on se bat sur l'île.
func ecarter_la_camera(oui: bool) -> void:
	if oui == _camera_loin or not is_instance_valid(_joueur):
		return
	_camera_loin = oui
	var fiche: Dictionary = reglages["camera"]
	_joueur.camera_rig.s_ecarter(fiche["longueur_m"] if oui else 0.0, fiche["regard_deg"] if oui else 0.0, fiche["duree_s"])


# Le combat est remplacé par un neuf, ou la carte se ferme.
func _exit_tree() -> void:
	ecarter_la_camera(false)


func _iles() -> Node3D:
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	return iles if iles != null and iles.presentes and iles.is_visible_in_tree() else null


# D'où qu'il soit, même en plein piqué : son feu s'éteint et il vient, sans à-coup.
func _quitter_le_ciel() -> void:
	_depart = _dragon.corps().global_transform.orthonormalized()
	_attaques.suspendre()
	if _attaques.phase != _attaques.Phase.REPOS:
		_attaques._finir()
	var vers := (_joueur.global_position - sol()) * Vector3(1, 0, 1)
	_arrivee = _pose_au_sol(atan2(vers.x, vers.z))
	_temps = 0.0
	_campe = false
	etat = Etat.ARRIVE
	_dragon.battre()
	_dragon.imposer(_depart, 1.0)


func _pose_au_sol(vers: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, vers), sol() + Vector3.UP * _dragon.hauteur_posee())


# Il plonge vers l'île, puis descend tout droit.
func _descendre(delta: float) -> void:
	_temps += delta
	var part := minf(_temps / float(reglages["arrivee_s"]), 1.0)
	var doux := smoothstep(0.0, 1.0, part)
	var au_dessus := _arrivee.origin + Vector3.UP * float(reglages["descente_m"])
	var ou := _depart.origin.bezier_interpolate(_depart.origin + _depart.basis.z * 10.0, au_dessus, _arrivee.origin, doux)
	_dragon.imposer(Transform3D(_depart.basis.slerp(_arrivee.basis, smoothstep(0.0, 0.8, part)), ou), 1.0)
	# Les ailes se replient avant qu'il touche l'herbe : grandes ouvertes, elles y entrent.
	if part >= 0.75 and not _campe:
		_campe = true
		_dragon.se_camper()
	if part < 1.0:
		return
	etat = Etat.POSE
	_attaques._jouer_son("dragon_impact", sol())
