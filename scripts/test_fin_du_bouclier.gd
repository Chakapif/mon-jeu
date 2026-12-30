extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_fin_du_bouclier.gd — Le bouclier levé prévient pendant sa dernière seconde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fin_du_bouclier.gd
## Demande de la personne : « on voit pas quand se finit lever de bouclier », comme la
## bulle du magicien. La base (la carte, le héros en plaine) vient de test_pouvoirs.gd.

const Pouvoirs := preload("res://scripts/pouvoirs.gd")
## Nom, arme, main gauche, ce qui doit s'éclairer dans sa main.
const GARDES := [["le lever de bouclier", "epee", "ecu", "Equipement_bouclier"],
	["l'écu passé du dos à la main", "arbalete", "ecu", "BouclierDeGarde"],
	["la parade, sans bouclier", "hache", "", "Equipement_arme"]]


func _lancer() -> void:
	await _ouvrir()
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_donnees.personnage.definir_niveau(10)
	await _temps(0.1)
	for garde: Array in GARDES:
		await _elle_previent(garde)
	await _coupee_net()
	await _un_autre_eclat()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _se_mettre_en_garde(arme: String, gauche: String) -> bool:
	await _porter("torse", "cuirasse")
	await _porter("arme", arme)
	if gauche == "":
		_donnees.desequiper("bouclier")
	else:
		await _porter("bouclier", gauche)
	await _preparer()
	return _combat.lancer_case(4) and _combat.bouclier_leve()


func _mailles(sous := "") -> Array:
	var racine: Node = _joueur.get_node("Knight")
	if sous != "":
		racine = racine.find_child(sous, true, false)
	return [] if racine == null else racine.find_children("*", "MeshInstance3D", true, false)


func _eclairee(maille: MeshInstance3D) -> bool:
	return maille.material_overlay != null and maille.material_overlay == _pouvoirs.get("_reflet_de_garde")


# Tout son corps et ce que tient cette main ; faux dès qu'une seule pièce manque.
func _tout_brille(dans_la_main: String) -> bool:
	return not _mailles(dans_la_main).is_empty() and _mailles().all(_eclairee)


func _elle_previent(garde: Array) -> void:
	print("\n-- %s --" % garde[0])
	_verifier(await _se_mettre_en_garde(garde[1], garde[2]), "la garde est levée")
	var trop_tot := 0
	var changements := 0
	var fautes := []
	var avant := false
	for i in 600:
		await physics_frame
		await process_frame
		if not _combat.bouclier_leve():
			break
		var reste: float = _combat._bouclier
		var brille := _tout_brille(garde[3])
		if reste >= Pouvoirs.DERNIERS_INSTANTS_S:
			trop_tot += int(_mailles().any(_eclairee))
			continue
		changements += int(brille != avant)
		avant = brille
		# Le rythme de la bulle : elle pâlit quand le bouclier s'éclaire.
		if brille != (fmod(reste, Pouvoirs.CLIGNOTEMENT_S) < Pouvoirs.CLIGNOTEMENT_S / 2.0):
			fautes.append(snappedf(reste, 0.01))
	_verifier(trop_tot == 0, "rien avant la dernière seconde (%d images)" % trop_tot)
	_verifier(changements >= 6 and fautes.is_empty(), "il clignote pendant la dernière, au rythme de la bulle (%d changements, fautes %s)" % [changements, fautes.slice(0, 5)])
	_verifier(not _mailles().any(_eclairee), "la garde finie, plus rien ne brille")


# Jusqu'à une image où il brille.
func _attendre_l_eclat() -> bool:
	for i in 600:
		await physics_frame
		await process_frame
		if _mailles().any(_eclairee):
			return true
	return false


func _coupee_net() -> void:
	print("\n-- La cuirasse ôtée pendant la dernière seconde --")
	await _se_mettre_en_garde("epee", "ecu")
	var vu := await _attendre_l_eclat()
	_donnees.desequiper("torse")
	await physics_frame
	await process_frame
	_verifier(vu and not _combat.bouclier_leve() and not _mailles().any(_eclairee), "la garde tombe, l'éclat aussi (vu : %s)" % vu)


func _un_autre_eclat() -> void:
	print("\n-- Le doré du coup encaissé garde sa place --")
	await _se_mettre_en_garde("epee", "ecu")
	var dorure: Material = _pouvoirs.encaisse._dorure
	_pouvoirs.encaisse._dorer(dorure)
	for i in 600:
		if not _combat.bouclier_leve():
			break
		await physics_frame
	await process_frame
	_verifier(_mailles().all(func(m: MeshInstance3D) -> bool: return m.material_overlay == dorure), "ni caché, ni effacé")
	_pouvoirs.encaisse._dorer(null)
