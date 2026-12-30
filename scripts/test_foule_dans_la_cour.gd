extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_foule_dans_la_cour.gd — Combien ils sont dans la cour
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_foule_dans_la_cour.gd

var _compte: Node


func _lancer() -> void:
	await _ouvrir_la_carte()
	_compte = _vagues.get_node_or_null("FouleDansLaCour")
	_verifier(_compte != null, "la barre du château sait compter")
	if _compte != null:
		await _le_message()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Des ennemis immobiles dans la cour, hors de portée de tout.
func _entrer(ennemis: Array) -> void:
	for i in ennemis.size():
		ennemis[i].global_position = Vector3(75.0, 0.5, -10.0 + i)
		ennemis[i].set_physics_process(false)
	await _secondes(0.5)


func _dit() -> String:
	return _compte.texte.text if _compte.texte.is_visible_in_tree() else ""


func _le_message() -> void:
	print("\n-- Le message --")
	_joueur.assaut.nouvelle_partie()
	_poser(LOIN)
	_verifier(_dit() == "", "sans vague : rien")
	await _lancer_la(1)
	await _secondes(4.0)
	var foule: Array = _vagues.ennemis_vivants()
	_verifier(_vagues._barre.visible and _dit() == "", "personne dans la cour : la barre, sans message")
	var haut: float = _vagues._barre.cadre.size.y
	await _entrer(foule.slice(0, 1))
	_verifier(_dit() == "Un squelette dans la cour !", "« %s »" % _dit())
	await _entrer(foule.slice(0, 12))
	_verifier(_dit() == "12 squelettes dans la cour !", "« %s »" % _dit())
	_verifier(_vagues._barre.cadre.size.y == haut, "la barre ne change pas de taille")
	var nom: Label = _vagues._barre._nom
	var police := nom.get_theme_font("font")
	var libre: float = (nom.size.x - police.get_string_size(nom.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x) / 2.0
	var large := police.get_string_size("112 squelettes dans la cour !", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_verifier(large < libre, "même à 112, il ne touche pas « Château » (%d px sur %d)" % [large, libre])
	foule.slice(0, 12).map(_tuer)
	await _secondes(0.5)
	_verifier(_dit() == "", "tous abattus : plus de message")
	_vagues.commande(PackedStringArray(["stop"]))
	await _lancer_la(20)
	for i in 100:
		await _secondes(0.1)
		_joueur.assaut.vie = 1.0
		_vagues._depuis += 1.0
		if _vagues._paquets.all(func(p: Dictionary) -> bool: return p["parti"] and p["a_creer"].is_empty()):
			break
	var gardiens: Array = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.donnees["famille"] == "gardien")
	var garde: Array = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.donnees["famille"] == "squelette")
	await _entrer(gardiens)
	_verifier(_dit() == "2 gardiens dans la cour !", "« %s », même s'ils pèsent %d" % [_dit(), _vagues.dedans()])
	await _entrer(gardiens + garde.slice(0, 3))
	_verifier(_dit() == "5 ennemis dans la cour !", "mêlés : « %s »" % _dit())
	_vagues.commande(PackedStringArray(["stop"]))
	await _secondes(0.5)
	_verifier(_dit() == "", "la vague arrêtée : rien")
