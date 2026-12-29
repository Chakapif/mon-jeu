extends RefCounted
## =============================================================================
## geste_chauffe.gd — Le geste du forgeron : frapper à la bonne couleur
## =============================================================================
## tenir() : le fer chauffe, du noir au blanc. lacher() : le marteau tombe. Dans
## l'orange vif, le coup est bon ; à blanc, le fer a brûlé. Trois coups, et le fer
## chauffe chaque fois plus vite. Ni affichage ni touche ici : panneau_chauffe.gd
## dessine, forgeron.gd transmet le clic. Réglages : data/metiers.json, « chauffe ».

const NOTES_BONNES := ["parfaite", "bonne"]

signal frappe(note: String)
signal abandonne

var chaleur := 0.0
var tenu := false
var notes: Array[String] = []
var bonne: Array
var parfaite: Array

var _reglages: Dictionary
var _pause := 0.0
var _attente := 0.0


func _init(reglages: Dictionary) -> void:
	_reglages = reglages
	bonne = reglages["bonne"]
	parfaite = reglages["parfaite"]


func coups() -> int:
	return _reglages["vitesses"].size()


func fini() -> bool:
	return notes.size() >= coups() and _pause <= 0.0


func en_pause() -> bool:
	return _pause > 0.0


func reussis() -> int:
	return notes.filter(func(note: String) -> bool: return note in NOTES_BONNES).size()


func tout_parfait() -> bool:
	return notes.size() == coups() and notes.all(func(note: String) -> bool: return note == "parfaite")


func tenir() -> void:
	if _pause <= 0.0 and notes.size() < coups():
		tenu = true
		_attente = 0.0


## Renvoie la note du coup : "parfaite", "bonne", "froide" ou "brulee". "" si rien n'a
## été frappé (un clic trop court ne compte pas).
func lacher() -> String:
	if not tenu:
		return ""
	tenu = false
	if chaleur < float(_reglages["trop_court"]):
		return ""
	var note := "froide"
	if chaleur >= parfaite[0] and chaleur <= parfaite[1]:
		note = "parfaite"
	elif chaleur >= bonne[0] and chaleur <= bonne[1]:
		note = "bonne"
	elif chaleur > bonne[1]:
		note = "brulee"
	_noter(note)
	return note


func avancer(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0 and notes.size() < coups():
			chaleur = 0.0
		return
	if notes.size() >= coups():
		return
	if not tenu:
		chaleur = maxf(chaleur - delta * 0.5, 0.0)
		_attente += delta
		if _attente >= float(_reglages["attente_max_s"]):
			_attente = 0.0
			abandonne.emit()
		return
	chaleur = minf(chaleur + delta * float(_reglages["vitesses"][notes.size()]), 1.0)
	if chaleur >= 1.0:
		tenu = false
		_noter("brulee")


func _noter(note: String) -> void:
	notes.append(note)
	_pause = float(_reglages["pause_s"])
	_attente = 0.0
	frappe.emit(note)
