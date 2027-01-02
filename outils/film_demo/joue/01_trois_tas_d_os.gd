extends "res://outils/film_demo/joue/commun_film.gd"
## Quête 1, Trois tas d'os : trois morts gardent une bête à terre ; il les bat, lui donne la fiole, elle se lève.
## Puis, coupé, l'orée du bois : les morts sortent de terre, et la bête se bat avec lui.

const CHAMP := Vector3(-35.0, 0.0, -28.0)
const APPROCHE := Vector3(-16.0, 0.0, -6.0)     # à 29 m : rien ne dort si loin
const COURSE_S := 2.5          # ce qu'on garde de la course avant le premier coup
const SUIVRE_S := 2.0

var _i := 0
var _contact_i := -1
var _bete: Node3D
var _f_a := -100.0


func presse(etape: Dictionary) -> bool:
	return str(etape["id"]) in ["loup", "os"]


func debut(p, etape: Dictionary) -> bool:
	if not presse(etape):
		return false
	_contact_i = -1
	if str(etape["id"]) == "loup":
		_bete = p._bete_a_terre(Vector3(25.0, 0.0, 40.0), 25.0)
		if _bete == null:
			p._noter("film : pas de bête à terre")
			return false
		await reculer_la_vue(p)
		arene(_bete.global_position, 12.0, _bete.global_position)
	else:
		await p._aller_au_point(APPROCHE, 3.0)
		p._lacher_tout()
		arene(CHAMP, 14.0, CHAMP)
	_i = Engine.get_process_frames()
	cadreur.tourner(str(etape["id"]))
	return true


func image(p, etape: Dictionary) -> bool:
	if not heros_vivant(p):
		return false
	var pres := ennemis(p, 16.0)
	if not pres.is_empty():
		if _contact_i < 0 and ennemis(p, 7.0).size() > 0:
			_contact_i = Engine.get_process_frames()
		return se_battre(p)
	if str(etape["id"]) == "os":
		_attendre_en_place(p)
		return true
	# Plus personne debout : à côté de la bête, la fiole.
	if not is_instance_valid(_bete):
		return false
	if distance(p, _bete) > 1.6:
		regarder(p, _bete.global_position)
		aller_dans(p, _bete.global_position - p._joueur.global_position)
	else:
		aller_dans(p, Vector3.ZERO)
		if p._temps - _f_a > 1.2:
			_f_a = p._temps
			p._appuyer(KEY_F)
	return true


func fin(p, etape: Dictionary) -> void:
	lacher(p)
	if not heros_vivant(p):
		return
	await attendre(p, SUIVRE_S)
	var de := maxi(_i, _contact_i - int(COURSE_S * 60.0))
	cadreur.garder(de, Engine.get_process_frames(), str(etape["id"]))
	p._noter("film : %s finie ; %s" % [etape["id"], JSON.stringify(_faits)])
	if str(etape["id"]) == "os":
		await cadreur.finir()
	else:
		cadreur.couper()
