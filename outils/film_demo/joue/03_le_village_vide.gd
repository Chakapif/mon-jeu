extends "res://outils/film_demo/joue/commun_film.gd"
## Quête 3, Le village vide : la trappe, l'enfant qui sort. Coupé, puis sur la route ce qui a griffé les portes
## sort derrière eux : il revient se battre entre eux et l'enfant. Le film s'arrête là, l'enfant sauf.

const ROUTE := 40.0            # m du milieu du village : l'enfant y dépasse la limite, et ils sortent
const VERS := Vector3(77.0, 0.0, -13.0)     # la forteresse
const TRAPPE_S := 2.0          # avant qu'elle s'ouvre
const ENFANT_S := 2.5          # après : l'enfant se lève
const AVANT_S := 1.5
const SUIVRE_S := 2.5
const SUIT := 2                # village_vide.gd, Etat.SUIT

var _village: Node3D
var _venus_i := -1
var _plus_rien_a := -1.0
var _rate_a := 0.0


func presse(etape: Dictionary) -> bool:
	return str(etape["id"]) == "plancher"


func debut(p, etape: Dictionary) -> bool:
	if not presse(etape):
		return false
	_village = noeud_au_script(p, "acte1a/village_vide.gd")
	if _village == null or _village.trappe == null:
		p._noter("film : pas de village")
		return false
	await reculer_la_vue(p)
	var trappe: Vector3 = _village.trappe.global_position
	await p._aller_au_point(trappe + (p._joueur.global_position - trappe).normalized() * 9.0, 1.5)
	cadreur.tourner("trappe")
	var depuis: float = p._temps
	while _village.etat == 0 and p._temps - depuis < 12.0:     # CACHE
		regarder(p, trappe)
		aller_dans(p, trappe - p._joueur.global_position)
		await p.physics_frame
	var ouverte := Engine.get_process_frames()
	lacher(p)
	while _village.etat != SUIT and p._temps - depuis < 20.0:
		await p.physics_frame
	await attendre(p, ENFANT_S)
	cadreur.garder(ouverte - int(TRAPPE_S * 60.0), ouverte + int((2.5 + ENFANT_S) * 60.0), "trappe")
	cadreur.couper()
	var milieu: Vector3 = _village.global_position
	var la := milieu + ((VERS - milieu) * Vector3(1, 0, 1)).normalized() * (ROUTE - 8.0)
	await p._aller_au_point(la, 2.0)
	arene(milieu + (la - milieu).normalized() * (ROUTE + 2.0), 14.0, milieu)
	cadreur.tourner("embuscade")
	_rate_a = p._temps + 30.0
	p._noter("film : sur la route, l'enfant à %.0f m" % distance(p, _village.enfant))
	return true


func image(p, _etape: Dictionary) -> bool:
	if not heros_vivant(p):
		return false
	var venus: bool = _village.acte.memoire().sait("fait:embuscade_village")
	if not venus:
		_aller_en_place(p)
		return p._temps < _rate_a
	if _venus_i < 0:
		_venus_i = Engine.get_process_frames()
		p._noter("film : ils sortent, %d ennemis" % ennemis(p, 40.0).size())
	if ennemis(p, 40.0).is_empty():
		if _plus_rien_a < 0.0:
			_plus_rien_a = p._temps
		_attendre_en_place(p)
		return p._temps - _plus_rien_a < SUIVRE_S
	_plus_rien_a = -1.0
	return se_battre(p)


## Jusqu'au bout de la route, la forteresse devant lui : l'enfant suit, et passe la limite.
func _aller_en_place(p) -> void:
	var vers: Vector3 = _centre - p._joueur.global_position
	vers.y = 0.0
	regarder(p, VERS)
	aller_dans(p, vers if vers.length() > 1.5 else Vector3.ZERO)


func fin(p, _etape: Dictionary) -> void:
	lacher(p)
	p._noter("film : embuscade %s ; %s" % ["finie" if _venus_i > 0 else "PAS VENUE", JSON.stringify(_faits)])
	if _venus_i < 0 or not heros_vivant(p):
		return
	cadreur.garder(_venus_i - int(AVANT_S * 60.0), Engine.get_process_frames(), "embuscade")
	await cadreur.finir()
