extends RefCounted
## =============================================================================
## geste_veine.gd — Le geste du prospecteur : frapper la pointe de la fissure
## =============================================================================
## Une lueur court sur la face de la roche. frapper() quand la souris est dessus : la
## fissure s'allonge jusque-là, puis la lueur repart d'ailleurs, plus vive. Au dernier
## coup, garder le clic fait levier : « tension » monte, et à 1 le filon éclatera.
## lacher() avant, c'est récolter sans risque.
##
## Les places sont en mètres sur la face, à droite et en haut du centre. Ni affichage ni
## touche ici : prospecteur.gd montre et transmet. Réglages : data/metiers.json, « veine ».

signal frappe(note: String)

const NOTES_BONNES := ["parfaite", "bonne"]
const VIRAGE := 5.0    # à quel point la lueur change de cap (radians par seconde)
const ESSAIS := 24     # pour trouver une place libre

var pointe := Vector2.ZERO
var fissure := PackedVector2Array()  # les coups qui ont porté, dans l'ordre
var notes: Array[String] = []
var tension := 0.0
var en_levier := false
var eclate := false
## Une place où la lueur peut aller : prospecteur.gd écarte ce que le héros cache.
var libre := func(_place: Vector2) -> bool: return true

var _reglages: Dictionary
var _tirage: RandomNumberGenerator
var _demi: Vector2
var _cap := 0.0
var _temps := 0.0   # depuis que cette pointe brille
var _pause := 0.0
var _tenu := false


## [param demi] : la moitié de la face, en mètres.
func _init(reglages: Dictionary, demi: Vector2, tirage: RandomNumberGenerator, permis := Callable()) -> void:
	_reglages = reglages
	_demi = demi
	_tirage = tirage
	if permis.is_valid():
		libre = permis
	_deplacer()


func coups() -> int:
	return int(_reglages["coups"])


func fini() -> bool:
	return notes.size() >= coups() and _pause <= 0.0 and not en_levier


## Juste après un coup : la lueur ne bouge plus.
func en_pause() -> bool:
	return _pause > 0.0


## De 1 (elle vient d'apparaître) à 0 (elle s'éteint) : le temps qu'il reste pour frapper.
func eclat() -> float:
	return clampf(1.0 - _temps / float(_reglages["temps_max_s"]), 0.0, 1.0)


func reussis() -> int:
	return notes.filter(func(note: String) -> bool: return note in NOTES_BONNES).size()


## [param ecart] : de la souris à la pointe, en mètres. Renvoie "parfaite", "bonne" ou
## "ratee" ; "" si ce n'est pas le moment.
func frapper(ecart: float) -> String:
	if _pause > 0.0 or notes.size() >= coups():
		return ""
	_tenu = true
	_noter("parfaite" if ecart <= float(_reglages["parfaite_m"])
		else "bonne" if ecart <= float(_reglages["bonne_m"]) else "ratee")
	return notes[-1]


func lacher() -> void:
	_tenu = false
	en_levier = false


func avancer(delta: float) -> void:
	if en_levier:
		tension = minf(tension + delta / float(_reglages["levier_s"]), 1.0)
		if tension >= 1.0:
			en_levier = false
			eclate = true
			_pause = 0.0
		return
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0 and notes.size() < coups():
			_deplacer()
		return
	if notes.size() >= coups():
		return
	_temps += delta
	if _temps >= float(_reglages["temps_max_s"]):
		_tenu = false
		_noter("ratee")
		return
	_courir(delta)


func _noter(note: String) -> void:
	notes.append(note)
	if note in NOTES_BONNES:
		fissure.append(pointe)
	_pause = float(_reglages["pause_s"])
	# Le levier demande une fissure : un dernier coup raté n'en ouvre pas.
	en_levier = _tenu and notes.size() == coups() and note in NOTES_BONNES
	frappe.emit(note)


func _vitesse() -> float:
	return float(_reglages["vitesse_m_s"]) * pow(float(_reglages["acceleration"]), notes.size())


# Elle serpente, et fait demi-tour au bord de la face ou derrière le héros.
func _courir(delta: float) -> void:
	if not _permise(pointe):  # le héros ou la caméra a bougé : il la cache
		_reparaitre()
		return
	_cap += _tirage.randf_range(-1.0, 1.0) * VIRAGE * sqrt(delta) * 0.5
	var suivante := pointe + Vector2.from_angle(_cap) * _vitesse() * delta
	if not _permise(suivante):
		_cap = (-pointe).angle() + _tirage.randf_range(-0.9, 0.9)
		suivante = pointe + Vector2.from_angle(_cap) * _vitesse() * delta
		if not _permise(suivante):
			_cap = _tirage.randf_range(0.0, TAU)
			return
	pointe = suivante


func _permise(place: Vector2) -> bool:
	return (place / _demi).length() <= 1.0 and libre.call(place)


# Cachée, elle ressort au plus près, sans regagner de temps.
func _reparaitre() -> void:
	var mieux := INF
	var place_vue := pointe
	for essai in ESSAIS:
		var place := Vector2.from_angle(_tirage.randf_range(0.0, TAU)) * sqrt(_tirage.randf()) * _demi
		if place.distance_to(pointe) < mieux and _permise(place):
			mieux = place.distance_to(pointe)
			place_vue = place
	pointe = place_vue


# La pointe suivante : ailleurs que la dernière, et à une place qu'on voit.
func _deplacer() -> void:
	_temps = 0.0
	_cap = _tirage.randf_range(0.0, TAU)
	var saut: Array = _reglages["saut_m"]
	for essai in ESSAIS:
		var place := Vector2.from_angle(_tirage.randf_range(0.0, TAU)) * sqrt(_tirage.randf()) * _demi
		var ecart := place.distance_to(pointe)
		if _permise(place) and (essai > ESSAIS / 2 or ecart >= saut[0] and ecart <= saut[1]):
			pointe = place
			return
