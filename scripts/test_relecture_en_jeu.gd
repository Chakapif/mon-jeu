extends "res://scripts/test_victoire_des_dragons_gardee.gd"
## =============================================================================
## test_relecture_en_jeu.gd — L'objectif et le repère mènent au bon endroit, sur la vraie carte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_relecture_en_jeu.gd
## Quêtes 14 à 16 : les dragons vaincus, le portail noir ne s'ouvre qu'au début de la 16, la partie
## fermée et rouverte à chaque fois. Quête 12, nuit : le repère suit la maison, où qu'elle soit.
## « là où tu es » ne se dit plus de loin. Quête 18 : une minute sans un mot, puis l'objectif dit quoi
## faire, pareil dans la partie rouverte ; un seul mur des noms, celui de la cour : le repère y mène, il
## grave, et il reste seul une fois la partie rouverte. Code 1 si échec.
## Fabriqué : les dragons meurent par la fonction de /kill, les étapes sont finies par l'histoire.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const UnToit := preload("res://scripts/histoire/acte3/un_toit.gd")
const AU_MOINS := 26


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _le_portail_noir()
	await _la_nuit()
	await _le_silence()
	await _le_mur()
	_verifier(_nb >= AU_MOINS, "tout a été vérifié : %d sur %d au moins" % [_nb, AU_MOINS])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _d():
	return Histoire.ici(current_scene).deroulement


func _ecran() -> Node:
	return root.get_node("Histoire/EcranHistoire")


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _quete() -> int:
	return int(_d().quete_en_cours().get("numero", 0))


func _neuve(quete: int, etape: String) -> void:
	Horloge.imposee = -1
	if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
		await _quitter()
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(CHEMIN + ".precedent")
	root.get_node("Joueur").reinitialiser()
	await _rouvrir()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_d().preparer(quete)
	for i in 30:
		if _etape() == etape:
			break
		_d().finir_etape(_etape())
	_verifier(_etape() == etape, "quête %d, l'étape « %s » (%s)" % [quete, etape, _etape()])
	await _secondes(1.0)


func _jusqu_a_la_quete(numero: int) -> void:
	for i in 40:
		if _quete() == numero:
			break
		_d().finir_etape(_etape())
	_verifier(_quete() == numero, "la quête %d (%d)" % [numero, _quete()])


func _refermer_et_rouvrir() -> void:
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)


func _le_portail_noir() -> void:
	print("\n-- Quêtes 14 à 16 : le portail noir --")
	await _neuve(14, "vorndrak")
	Horloge.imposee = 1
	await _les_faire_venir()
	await _les_vaincre()
	Horloge.imposee = -1
	_verifier(_evenement().victoire(), "les deux dragons vaincus")
	_verifier(_quete() == 14 and not await _portail_ouvert(), "à la %d (%s) : pas de portail noir" % [_quete(), _etape()])
	await _refermer_et_rouvrir()
	_verifier(_evenement().victoire() and not await _portail_ouvert(), "rouverte à la %d : toujours pas" % _quete())
	_jusqu_a_la_quete(15)
	await _refermer_et_rouvrir()
	_verifier(_quete() == 15 and _evenement().victoire() and not await _portail_ouvert(), "à la %d, rouverte : toujours pas" % _quete())
	_jusqu_a_la_quete(16)
	_verifier(await _portail_ouvert(), "la 16 commence : il s'ouvre")
	await _refermer_et_rouvrir()
	_verifier(_quete() == 16 and await _portail_ouvert(), "à la %d, rouverte : il est là" % _quete())


func _la_nuit() -> void:
	print("\n-- Quête 12, nuit : la vraie maison --")
	await _neuve(12, "nuit")
	var compte: Dictionary = root.get_node("Sauvegarde").compte
	var avant: Variant = compte.get(UnToit.MAISON, [])
	compte[UnToit.MAISON] = []
	await _secondes(1.0)
	_verifier(_ecran().ou_aller() is Vector3, "sans maison : le repère de la fiche (%s)" % _ecran().ou_aller())
	var loin := Vector3(-60.0, 0.0, 60.0)
	var case := Plan.sol(Plan.case_de(loin))
	compte[UnToit.MAISON] = [{"piece": "sol", "place": [case.x, case.y, case.z]}]
	await _secondes(1.0)
	var ou: Variant = _ecran().ou_aller()
	_verifier(ou is Vector3 and Vector2(ou.x - loin.x, ou.z - loin.z).length() < 6.0, "une maison ailleurs : le repère est sur elle (%s)" % ou)
	compte[UnToit.MAISON] = avant


func _objectif() -> String:
	return str(_d().etape_en_cours()["journal"])


# Le héros reste au lac, sans rien faire. Le vide met cinq minutes : une seule passe ici.
func _le_silence() -> void:
	print("\n-- Quête 18, geste : une minute de silence --")
	await _neuve(18, "geste")
	for fois in 2:
		var quand := "" if fois == 0 else "rouverte, "
		_placer(Vector3(63.0, 1.5, -100.0))
		await _secondes(1.0)
		if fois == 0:
			_verifier("là où tu es" in _ecran().endroit(), "sur place : « %s »" % _ecran().endroit())
		await _secondes(50.0)
		_verifier(_etape() == "geste" and _objectif() == "Le ciel descend.", "%sà 50 s : « %s »" % [quand, _objectif()])
		await _secondes(14.0)
		_verifier("attend ton coup" in _objectif(), "%saprès une minute : « %s »" % [quand, _objectif()])
		if fois == 0:
			_placer(Vector3(100.0, 1.5, -20.0))
			await _secondes(1.0)
			_verifier(not "là où tu es" in _ecran().endroit() and " m, " in _ecran().endroit(), "à 80 m : « %s »" % _ecran().endroit())
			await _refermer_et_rouvrir()


func _murs() -> Array:
	return current_scene.find_children("MurDesNoms*", "Node3D", true, false)


func _le_mur() -> void:
	print("\n-- Quête 18 : le mur des noms --")
	await _neuve(18, "dernier_nom")
	await _secondes(2.0)
	_verifier(_murs().size() == 1, "un seul mur %s" % [_murs().map(func(m: Node3D) -> Vector3: return m.global_position.snappedf(0.1))])
	var mur: Node3D = _murs()[0]
	var but: Variant = _ecran().ou_aller()
	_verifier(mur.has_method("rafraichir") and but is Vector3 and Vector2(but.x - mur.global_position.x, but.z - mur.global_position.z).length() < 2.0,
		"celui de la cour, et le repère est dessus (%s)" % but)
	var avant: int = root.get_node("Sauvegarde").compte.get("mur", []).size()
	_placer(mur.to_global(Vector3(0.0, 1.0, 2.0)))
	for i in 80:
		if _joueur.histoire.sait("fait:fin_eteinte"):
			break
		await _secondes(0.5)
	var nom: String = _joueur.personnage.obtenir_nom()
	_verifier(_joueur.histoire.sait("fait:fin_eteinte") and _d().quete_en_cours().is_empty(), "devant lui : le nom se grave, l'histoire est finie")
	_verifier(nom.to_upper() in mur.textes(), "« %s » est sur le mur (%d noms au compte avant)" % [nom, avant])
	await _refermer_et_rouvrir()
	_verifier(_murs().size() == 1 and nom.to_upper() in _murs()[0].textes(), "rouverte : un seul mur, avec ce nom")
