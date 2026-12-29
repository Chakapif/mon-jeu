extends RefCounted
## =============================================================================
## geste_coupe.gd — Le geste de l'équarrisseur : trancher à la jointure
## =============================================================================
## Une lame va et vient le long de l'os. trancher() quand elle passe sur la jointure :
## en plein centre, la coupe est parfaite. Puis la jointure change de place et la lame
## accélère. Ni affichage ni touche ici : panneau_coupe.gd dessine, equarrisseur.gd
## transmet le clic. Réglages : data/metiers.json, « coupe ».

const MARGE := 0.16  # la jointure n'est jamais tout au bout de l'os

signal tranche(note: String)

var lame := 0.0      # place de la lame, de 0 à 1
var jointure := 0.5
var demi_bonne := 0.1
var demi_parfaite := 0.03
var coupes := 2
var notes: Array[String] = []

var _reglages: Dictionary
var _tirage: RandomNumberGenerator
var _chemin := 0.0   # longueurs d'os parcourues depuis la dernière coupe
var _pause := 0.0


func _init(reglages: Dictionary, nombre: int, ouverture: float, tirage: RandomNumberGenerator) -> void:
	_reglages = reglages
	_tirage = tirage
	coupes = nombre
	demi_bonne = float(reglages["demi_bonne"]) * ouverture
	demi_parfaite = float(reglages["demi_parfaite"]) * ouverture
	_placer()


func fini() -> bool:
	return notes.size() >= coupes and _pause <= 0.0


## Juste après une coupe : la lame est arrêtée là où elle a tranché.
func en_pause() -> bool:
	return _pause > 0.0


func avancer(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0 and notes.size() < coupes:
			_placer()
		return
	if notes.size() >= coupes:
		return
	_chemin += delta * pow(float(_reglages["acceleration"]), notes.size()) / float(_reglages["aller_s"])
	lame = pingpong(_chemin, 1.0)
	if _chemin >= float(_reglages["passages_max"]):
		_noter("ratee")


## Renvoie "parfaite", "bonne" ou "ratee" ; "" si ce n'est pas le moment.
func trancher() -> String:
	if _pause > 0.0 or notes.size() >= coupes:
		return ""
	var ecart := absf(lame - jointure)
	_noter("parfaite" if ecart <= demi_parfaite else "bonne" if ecart <= demi_bonne else "ratee")
	return notes[-1]


func _noter(note: String) -> void:
	notes.append(note)
	_pause = float(_reglages["pause_s"])
	tranche.emit(note)


# Jamais là où la lame repart : elle y passerait avant qu'on ait vu la jointure.
func _placer() -> void:
	_chemin = 0.0
	lame = 0.0
	jointure = _tirage.randf_range(maxf(MARGE, demi_bonne) + 0.14, 1.0 - MARGE)
