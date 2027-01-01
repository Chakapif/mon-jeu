extends SceneTree
## =============================================================================
## test_deux_heures_de_vagues.gd — Deux heures de monde : le château tient-il ?
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_deux_heures_de_vagues.gd
## Le vrai château, la vraie horloge, les vrais coups ; seul le héros est un calcul :
##   absent  il n'est jamais là ;
##   moyen   deux vagues sur trois il est là, et la bat après COUPS_SUBIS coups ; la
##           troisième, il est ailleurs. Puis il répare, avec ce qu'il ramasse.
## Une porte abîmée se redresse seule en jeu, pas ici : le calcul est un peu plus sévère.

const ETOILES := "etoiles"  # une étoile n'attaque pas le château
const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const DUREE_S := 7200.0
const COUPS_SUBIS := 2
const LOIN := Vector3(-90.0, 1.0, -20.0)
# Un rocher ou un arbre : cinq coups, la chute, et le chemin jusqu'au suivant.
const RAMASSER_S := 16.0
const PIERRES := 12.0
const BUCHES := 9.0
const ALLER_S := 30.0  # du château aux rochers, et retour

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	for graine in [1, 2, 3]:
		var absent := await _jouer(graine, false)
		var moyen := await _jouer(graine, true)
		_verifier(absent["vagues"] >= 6, "tirage %d : %d vagues annoncées en deux heures" % [graine, absent["vagues"]])
		_verifier(_part(absent["fin"]) >= 0.5, "absent : château perdu, %s" % _dire(absent["fin"]))
		_verifier(absent["fin"][0] == absent["fin"][1] and absent["fin"][4] == absent["fin"][5] and absent["fin"][2] >= 3,
			"absent : toutes les portes, tout le marché, et des murs")
		_verifier(_part(absent["une_heure"]) < 1.0, "absent une heure : il reste des murs, %s" % _dire(absent["une_heure"]))
		_verifier(_part(moyen["fin"]) <= 0.15 and _part(moyen["pire"]) <= 0.34, "moyen : château debout, %s ; au pire, %s" % [
			_dire(moyen["fin"]), _dire(moyen["pire"])])
		_verifier(moyen["pire_reparation"] < moyen["plus_court"], "réparer prend %.0f s au pire, la suivante vient %.0f s après au plus tôt" % [
			moyen["pire_reparation"], moyen["plus_court"]])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Portes et murs ouverts, étals brûlés, chacun avec son total : une troupe partage ses coups
# entre les trois, on les compte ensemble.
func _bilan() -> Array:
	var etals: Dictionary = get_first_node_in_group("etals_pilles").etals
	return ChateauFrappe.bilan(self) + [etals.values().filter(func(e: Node) -> bool: return e.est_pille()).size(), etals.size()]


# Un château « perdu » : la moitié de tout cela, ou plus.
func _part(bilan: Array) -> float:
	return float(bilan[0] + bilan[2] + bilan[4]) / maxf(bilan[1] + bilan[3] + bilan[5], 1.0)


func _dire(bilan: Array) -> String:
	return "%d portes sur %d, %d moitiés de mur sur %d par terre, %d étals sur %d brûlés (%d %%)" % (bilan + [roundi(_part(bilan) * 100.0)])


func _ouvrir() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").fermer_carte()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	var scene: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(scene)
	await process_frame
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	for i in 10:
		await physics_frame


func _jouer(graine: int, present: bool) -> Dictionary:
	Horloge.imposee = -1
	await _ouvrir()
	var horloge := get_first_node_in_group("horloge_du_monde")
	var seule := current_scene.get_node("Vagues/VagueSeule")
	var chateau := get_first_node_in_group("chateau_cassable")
	current_scene.get_node("Player").global_position = LOIN
	horloge.tirage.seed = graine
	horloge.memoire["evenements"]["vagues"]["quand_s"] = horloge.reglages["evenements"]["vagues"]["premier_s"]
	var releve := {"vagues": 0, "pire": [0, 3, 0, 12, 0, 3], "une_heure": [], "pire_reparation": 0.0, "plus_court": INF, "fini_a": -1.0}
	# Aux signes, et non à l'arrivée : une troupe qui passe au loin finit à l'instant même.
	horloge.signes_commencent.connect(func(id: String, _rang: int) -> void:
		if id == ETOILES:
			return
		releve["vagues"] += int(id == "vagues")
		if releve["fini_a"] > 0.0:
			releve["plus_court"] = minf(releve["plus_court"], horloge.memoire["temps_s"] + horloge.dans(id) - releve["fini_a"]))
	horloge.fini.connect(func(id: String, _rang: int) -> void:
		if id == ETOILES:
			return
		releve["fini_a"] = horloge.memoire["temps_s"]
		if present:
			if _part(_bilan()) > _part(releve["pire"]):
				releve["pire"] = _bilan()
			releve["pire_reparation"] = maxf(releve["pire_reparation"], _reparer(chateau)))
	var pas := 0
	while float(horloge.memoire["temps_s"]) < DUREE_S:
		horloge.avancer(0.5)
		pas += 1
		if pas % 20 == 0:
			await process_frame
		var la: bool = present and horloge.etat("vagues") == Horloge.LA
		if la and horloge.rang("vagues") % 3 != 0 and int(seule._garde["coups"]) >= COUPS_SUBIS:
			seule._garde["fiches"] = []
			horloge.finir("vagues")
		if releve["une_heure"].is_empty() and float(horloge.memoire["temps_s"]) >= 3600.0:
			releve["une_heure"] = _bilan()
	releve["fin"] = _bilan()
	return releve


# Tout remettre debout ; rend le temps qu'il y faut.
func _reparer(chateau: Node) -> float:
	var pierres := 0
	var buches := 0
	for mur: Node in chateau.murs.values():
		pierres += (mur.etat()[0] + mur.etat()[1]) * int(chateau.reglages["mur"]["par_coup"])
		mur.reparer()
	for porte: Node in chateau.portes.values():
		if porte.est_perce():
			buches += int(porte.reglages["reparer"])
		porte.reparer()
	for etal: Node in get_first_node_in_group("etals_pilles").etals.values():
		if etal.est_pille():
			buches += int(etal.reglages["rebatir"])
			etal.rebatir()
	if pierres + buches == 0:
		return 0.0
	return ALLER_S + (ceilf(pierres / PIERRES) + ceilf(buches / BUCHES)) * RAMASSER_S
