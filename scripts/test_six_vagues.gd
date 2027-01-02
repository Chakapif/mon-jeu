extends SceneTree
## =============================================================================
## test_six_vagues.gd — Quête 10 : six vagues au lieu de dix, sans rien perdre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_six_vagues.gd
## Sur la vraie carte d'essai :
## - ce que les quatre vagues en moins laissaient est compté sur leur vraie composition : l'or et les
##   potions sont rendus à la fin de la quête (« pieces » de la fiche), et les niveaux n'ont rien à
##   rendre, six vagues mènent encore tout héros au niveau 60 ;
## - des parties écrites par l'ancien jeu, après sa deuxième vague et pendant chacune de la sixième à la
##   dixième (parties_d_essai/dix_vagues_*), se rouvrent et vont au bout des vagues, jusqu'à Gaspard, sans repère de secours.
## Essai ciblé : les ennemis sont abattus par le code, les pauses raccourcies. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Renforts := preload("res://scripts/renforts_vague.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const QUETE := "10_les_dix_vagues"
const PARTIES := "res://scripts/parties_d_essai/"
## Les dix d'avant : leur numéro de vague, et les nécromanciens en plus.
const AVANT: Array[int] = [4, 5, 6, 7, 8, 9, 9, 11, 12, 13]
const AVANT_EN_PLUS := 3

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _reglages() -> Dictionary:
	return Recit.quete(QUETE)["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == "armee")[0]["reglages"]


func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _secondes(3.0)
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	heros.get_node("CombatJoueur").intouchable = true
	heros.global_position = Vector3(81.0, 0.5, 9.0)


# Qui vient à la vague [param n], comme vagues.gd la compose.
func _qui(n: int) -> Array:
	var reglages := Catalogue.reglages_vagues()
	var solides := Renforts.de_la_vague(n)
	var petits: Array = []
	petits.resize(Renforts.petits(int(reglages["premiere_vague"]) + (n - 1) * int(reglages["par_vague"]), solides))
	petits.fill("squelette_guerrier")
	return petits + solides


# Ce que laissent ces vagues : les ennemis ordinaires (de l'or, une potion toutes les dix victoires)
# et les niveaux, géants du hasard non comptés.
func _gains(numeros: Array, necromanciens: int) -> Dictionary:
	var ids: Array = []
	for n: int in numeros:
		ids.append_array(_qui(n))
	for i in necromanciens:
		ids.append("necromancien")
	var niveaux := 0
	var ordinaires := 0
	for id: String in ids:
		niveaux += int(Catalogue.obtenir_pnj(id)["niveaux_donnes"])
		ordinaires += int(not GainsFixes.connue("ennemi:" + id))
	return {"ennemis": ids.size(), "ordinaires": ordinaires, "niveaux": niveaux}


func _tester_les_gains() -> void:
	print("\n-- Ce que les quatre vagues en moins laissaient --")
	var reglages := _reglages()
	var rangs: Array = range(int(reglages["vagues"])).map(func(i: int) -> int:
		var n := int(reglages["premiere"]) + i
		return int(reglages["remplacees"].get(str(n), n)))
	var en_plus := 0
	for rang: String in reglages["en_plus"]:
		en_plus += reglages["en_plus"][rang].size()
	var avant := _gains(AVANT, AVANT_EN_PLUS)
	var ici := _gains(rangs, en_plus)
	print("   dix vagues : %s\n   six vagues %s : %s" % [avant, rangs, ici])
	_verifier(rangs.size() == 6 and not 10 in rangs, "six vagues, jamais la dixième du château, celle des dragons : %s" % [rangs])
	var vues := {}
	for n: int in rangs:
		vues[str(_qui(n))] = true
	_verifier(vues.size() == 6, "toutes différentes")
	_verifier(rangs[-1] == AVANT[-1], "la dernière garde la force de la dixième d'avant")
	var ordinaire: Dictionary = GainsFixes.reglages()["ennemi_ordinaire"]
	var manque: int = avant["ordinaires"] - ici["ordinaires"]
	var potions := ceili(float(manque) / int(ordinaire["potion_toutes_les"]))
	var perdu := manque * int(ordinaire["pieces"]) + potions * int(Catalogue.obtenir_objet(str(ordinaire["potion"]))["valeur"])
	var rendu := 0
	for don: Dictionary in Recit.quete(QUETE)["donne"]:
		rendu += int(don.get("pieces", 0))
	_verifier(rendu == perdu, "%d ennemis ordinaires et %d potions en moins : %d pièces, %d rendues" % [manque, potions, perdu, rendu])
	_verifier(ici["niveaux"] >= Catalogue.niveau_max() - 1, "six vagues donnent %d niveaux : même un héros neuf finit au niveau %d" % [ici["niveaux"], Catalogue.niveau_max()])


func _finir(nom: String) -> void:
	print("\n-- Une partie de l'ancien jeu : %s --" % nom)
	var joueur := root.get_node("Joueur")
	joueur.charger_dictionnaire(JSON.parse_string(FileAccess.get_file_as_string(PARTIES + nom)))
	PiecesDesQuetes.lire(joueur, [])  # un autre héros : sauvegarde.gd le relit de même
	joueur.personnage.immortel = true
	_lignes.clear()
	await _ouvrir_la_carte()
	var d = root.get_node("Histoire").deroulement
	_verifier(d.cle_de_l_etape().begins_with(QUETE), "rouverte à l'étape %s, %d comptée(s), %s tenues, vague %d en cours" % [
		d.cle_de_l_etape(), d.compte_de_l_etape(), joueur.histoire.valeur("fait:vagues_tenues", 0), joueur.vague])
	var bourse: int = joueur.inventaire.pieces
	for i in 400:
		var ici := str(d.etape_en_cours().get("id", ""))
		if ici == "portions":
			break
		if ici == "mercenaires":
			d.choisir("sans")
		elif ici == "etal":
			d.choisir("laisse")
		var vagues := get_first_node_in_group("vagues")
		if vagues != null and vagues.en_cours():
			for e: Variant in vagues.ennemis_vivants():
				if is_instance_valid(e) and e.est_vivant():
					e.subir_degats(10000000)
		await _secondes(0.5)
	_verifier(str(d.etape_en_cours().get("id", "")) == "portions", "elle va au bout des vagues (« %s »)" % d.etape_en_cours().get("id", ""))
	_verifier(not _lignes.any(func(l: String) -> bool: return l.contains("de secours")), "aucun repère de secours")
	d.finir_etape("portions")
	d.finir_etape("noms")
	_verifier(d.cle_de_l_etape().begins_with("10b_") and joueur.inventaire.pieces - bourse >= 1125, "la quête 10 finit, et l'or est dans la bourse (+%d)" % (joueur.inventaire.pieces - bourse))
	for l: String in _lignes:
		if l.contains("[histoire]") and (l.contains("vague") or l.contains("or donné")):
			print("   journal : ", l.left(150))


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	await _ouvrir_la_carte()
	_tester_les_gains()
	var reglages := _reglages()
	reglages["pause_s"] = 1.0
	reglages["premiere_pause_s"] = 1.0
	reglages["pauses_longues"] = {}
	reglages["entre_deux_phrases_s"] = 0.01
	var parties := Array(DirAccess.get_files_at(PARTIES)).filter(func(f: String) -> bool: return f.begins_with("dix_vagues_") and f.ends_with(".json"))
	_verifier(parties.size() >= 6, "%d parties de l'ancien jeu" % parties.size())
	for nom: String in parties:
		await _finir(nom)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
