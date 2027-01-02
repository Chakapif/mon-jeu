extends SceneTree
## =============================================================================
## test_conseil_des_cinq.gd — Quête 16 : Maëlle dit qu'il faut savoir parer et esquiver
## =============================================================================
##   godot --headless --path . -s res://scripts/test_conseil_des_cinq.gd
## Sans carte, sur le moteur de l'histoire : la phrase passe une fois au début de la quête, avant
## le portail noir ; une partie déjà à la 16, écrite avant elle, l'entend à l'ouverture de la carte.

const Joueur := preload("res://scripts/joueur.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const QUETE := "16_les_cinq_prisonniers"
const FAIT := "vu:conseil_des_cinq"

var _echecs := 0
var _dites: Array = []
var _notes: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _conseils() -> Array:
	return _dites.filter(func(t: String) -> bool: return "parer et esquiver" in t)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var joueur: Node = Joueur.new()
	root.add_child(joueur)
	var d = Deroulement.new(joueur)
	d.dit.connect(func(qui: String, texte: String, _voix: String) -> void: _dites.append(qui + " : " + texte))
	d.note.connect(func(texte: String) -> void: _notes.append(texte))
	d.preparer(16)
	_verifier(str(d.quete_en_cours().get("id", "")) == QUETE and str(d.etape_en_cours()["id"]) == "dragon", "au début de la 16, avant le portail")
	_verifier(_conseils().size() == 1 and _conseils()[0].begins_with("maelle"), "Maëlle le dit : %s" % [_conseils()])
	_verifier(_notes.any(func(t: String) -> bool: return t.begins_with("dit : maelle : Pour les cinq")), "et c'est au journal")
	d.relancer()
	d.relancer()
	_verifier(_conseils().size() == 1, "la carte rouverte deux fois : pas redit")
	# Une partie à la 16, écrite avant cette phrase.
	for etape: String in ["dragon", "portail"]:
		joueur.histoire.faits.erase(FAIT)
		_dites.clear()
		d.relancer()
		_verifier(str(d.etape_en_cours()["id"]) == etape and _conseils().size() == 1, "partie rouverte à « %s » : dit une fois %s" % [etape, _dites])
		d.relancer()
		_verifier(_conseils().size() == 1, "puis plus")
		if etape == "dragon":
			d.finir_etape("dragon")
	var avec: Array = Recit.quetes().filter(func(q: Dictionary) -> bool: return q.get("phrases", []).any(func(p: Dictionary) -> bool: return p.has("retient")))
	_verifier(avec.map(func(q: Dictionary) -> String: return q["id"]) == [QUETE], "seule la 16 a une phrase retenue : rien ne se redit ailleurs")
	joueur.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
