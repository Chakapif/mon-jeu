extends SceneTree
## =============================================================================
## test_jeanzantest_herite.gd — Ce que Jeanzantest reprend de la carte d'essai ne change pas tout seul
## =============================================================================
##   godot --headless --path . -s res://scripts/test_jeanzantest_herite.gd
##   ... -- --accepter    réécrit la liste déclarée (bdd/jeanzantest_herite.json)
##
## Jeanzantest lit data/, puis data/essai/, puis data/jeanzantest/ (cartes.gd). Une valeur écrite pour
## la carte d'essai change donc aussi la sienne, sans que personne l'ait voulu. Chaque valeur reprise
## est comparée à la liste déclarée. Rouge : écrire la valeur d'avant dans data/jeanzantest/, réserver
## le système (systemes_reserves.json), ou déclarer, si c'est voulu pour elle aussi.

const Cartes := preload("res://scripts/cartes.gd")
const LISTE := "res://scripts/bdd/jeanzantest_herite.json"
const DONNEES := "res://scripts/bdd/data/"
const COURT := 80  # au-delà, la liste garde une empreinte


func _initialize() -> void:
	_lancer.call_deferred()


func _lu(chemin: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else null


func _ecrite(valeur: Variant) -> String:
	var texte := JSON.stringify(valeur, "", true)
	return texte if texte.length() <= COURT else "empreinte " + texte.sha256_text().left(16)


func _valeur(couche: String, fichier: String, cle: String) -> Variant:
	var lu: Variant = _lu(DONNEES + couche + "/" + fichier)
	if lu is Dictionary:
		return lu.get(cle)
	var valeur: Variant = null
	for ligne: Variant in lu:
		if ligne is Dictionary and ligne.has("id") and cle.begins_with(str(ligne["id"]) + "."):
			valeur = ligne.get(cle.trim_prefix(str(ligne["id"]) + "."), valeur)
	return valeur


## Tout ce qui vient des couches d'avant la sienne, et que son dossier ne remplace pas.
func _reprises() -> Dictionary:
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	Catalogue.lister_systemes()  # charge les données, réserves comprises
	var couches := Array(Catalogue._couches())
	var sienne: String = couches.pop_back()
	var siennes := Catalogue._lister_une_couche(sienne)
	var ses_systemes: Dictionary = _lu(DONNEES + sienne + "/systemes.json")
	var reprises := {}
	for couche: String in couches:
		for difference: Dictionary in Catalogue._lister_une_couche(couche):
			if difference not in siennes:
				reprises["%s:%s" % [difference["fichier"], difference["cle"]]] = \
					_ecrite(_valeur(couche, difference["fichier"], difference["cle"]))
		for nom: String in _lu(DONNEES + couche + "/systemes.json"):
			if not nom.begins_with("_") and not ses_systemes.has(nom) and Catalogue.systeme_actif(nom):
				reprises["systemes.json:" + nom] = "true"
	return reprises


func _lancer() -> void:
	var reprises := _reprises()
	if "--accepter" in OS.get_cmdline_user_args():
		var f := FileAccess.open(LISTE, FileAccess.WRITE)
		f.store_string(JSON.stringify(reprises, "\t", true) + "\n")
		f.close()
		print("liste déclarée : %d valeurs" % reprises.size())
		quit(0)
		return
	var lue: Variant = _lu(LISTE)
	var declarees: Dictionary = lue if lue is Dictionary else {}
	var echecs := 0
	var a_declarer := PackedStringArray()
	for cle: String in reprises:
		if reprises[cle] != declarees.get(cle, ""):
			echecs += 1
			print("[ECHEC] %s : %s, déclarée : %s" % [cle, reprises[cle], declarees.get(cle, "jamais")])
			a_declarer.append("\t%s: %s," % [JSON.stringify(cle), JSON.stringify(reprises[cle])])
	for cle: String in declarees:
		if not reprises.has(cle):
			echecs += 1
			print("[ECHEC] %s n'est plus reprise de la carte d'essai (elle valait %s) : retire sa ligne de la liste" % [cle, declarees[cle]])
	if not a_declarer.is_empty():
		print("Pas voulu pour Jeanzantest : écris sa valeur d'avant dans data/jeanzantest/. Voulu : mets ces lignes dans %s :\n%s" % [
			LISTE.trim_prefix("res://"), "\n".join(a_declarer)])
	print("[OK] " if echecs == 0 else "[ECHEC] ", "%d valeurs reprises de la carte d'essai, %d pas comme déclarée(s)" % [reprises.size(), echecs])
	quit(1 if echecs > 0 or reprises.is_empty() else 0)
