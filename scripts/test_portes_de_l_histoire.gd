extends "res://scripts/test_lieux_relies.gd"
## =============================================================================
## test_portes_de_l_histoire.gd — Une porte allumée à la fois dans la cour, et le repère dessus
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_portes_de_l_histoire.gd
## La vraie carte d'essai. Les portes ne suivent que la quête et l'étape en cours : la 14 commencée,
## celles de la 12 s'éteignent ; la porte du Livre s'allume à son étape, et le repère va sur la porte
## posée, où qu'elle le soit ; l'histoire finie, toutes reviennent. Partie rouverte et quête
## recommencée (ce que fait la mort) comprises. La 14 commence au pied de l'escalier des îles.
## Fabriqué : les étapes passées à la main, le héros posé, les morts de la tombe donnés d'un coup.

const Recit := preload("res://scripts/histoire/recit.gd")
const COUR := Vector2(66.5, -8.0)
const AU_LAC := Vector2(40.0, -100.0)
const DE_LA_12 := ["benkei", "garlon", "talos"]
const LIVRE := ["naneferkaptah"]


func _lancer() -> void:
	print("=== Les portes de l'histoire ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("meteorites", false)
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	_oublier()
	await _ouvrir()
	await _une_par_etape()
	await _prise_avant_son_etape()
	await _la_12_puis_la_14()
	await _deux_places()
	await _de_loin()
	await _la_tombe()
	await _melusine_passe_la_grande_porte()
	await _quetes_recommencees()
	await _au_milieu_de_la_longue_vue()
	await _sans_la_10_bis()
	await _l_histoire_finie()
	root.get_node("Sauvegarde").actif = false
	_oublier()
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 or _nb == 0 else 0)


# --- Ce qu'on voit ---------------------------------------------------------------

func _allumees() -> Array:
	var ids: Array = _portes().portails.map(func(p: Dictionary) -> String: return str(p["fiche"]["id"])) if _portes() != null else []
	ids.sort()
	return ids


func _il_y_a(voulues: Array, quand: String) -> void:
	var ok := await _jusqu_a(func() -> bool: return _allumees() == voulues, 12.0)
	_verifier(ok, "%s : allumées %s (%s)" % [quand, voulues, _allumees()])


func _but() -> Variant:
	var buts := get_nodes_in_group("but_histoire").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	return (buts[0] as Node3D).global_position if buts.size() == 1 else null


func _le_repere_est_sur_la_porte(quand: String) -> void:
	await _secondes(0.7)
	var porte := _porte_du_livre()
	var but: Variant = _but()
	var ou := porte.global_position if porte != null else Vector3.INF
	_verifier(porte != null and but is Vector3 and but.distance_to(ou) < 0.5, "%s : le repère est sur la porte (%s, porte en %s)" % [quand, but, ou])
	_verifier(_au_journal("repère montré : 14_vorndrak/livre, un lieu, x %.0f z %.0f" % [ou.x, ou.z]), "%s : et c'est au journal" % quand)


func _recommencer() -> void:
	var fiche: Dictionary = _d().quete_en_cours()
	root.get_node("Joueur").quetes.obtenir_quete(_d().id_etat(fiche)).etape_actuelle = 0
	_d().change.emit()


# --- L'essai -----------------------------------------------------------------------

func _une_par_etape() -> void:
	print("\n-- La 12 : la porte de l'étape, et elle seule --")
	await _aller("12", "forge")
	_poser(COUR.x, COUR.y)
	for cas: Array in [["forge", ["benkei"]], ["sabres", ["benkei"]], ["breche", []], ["labyrinthe", ["talos"]], ["clairiere", ["garlon"]], ["maison", []]]:
		_verifier(_etape() == cas[0], "étape « %s » (« %s »)" % [cas[0], _etape()])
		await _il_y_a(cas[1], "à l'étape « %s »" % cas[0])
		if not cas[1].is_empty() and cas[0] != "forge":
			await _secondes(0.7)
			var porte: Node3D = _portes().portails[0]["noeud"]
			_verifier(_but() is Vector3 and (_but() as Vector3).distance_to(porte.global_position) < 0.5, "et le repère est dessus")
		_d().finir_etape(cas[0])


# Une partie d'avant, quand les trois s'ouvraient ensemble : deux duels gagnés avant leur étape.
func _prise_avant_son_etape() -> void:
	print("\n-- Une porte déjà prise avant son étape --")
	await _aller("12", "sabres")
	for monde: String in ["labyrinthe", "clairiere"]:
		root.get_node("Joueur").histoire.noter("fait:vaincu_" + monde)
	_poser(COUR.x, COUR.y)
	await _rouvrir()
	_poser(COUR.x, COUR.y)
	_verifier(_etape() == "sabres", "elle s'ouvre à son étape (« %s »)" % _etape())
	await _il_y_a(["benkei"], "partie rouverte")
	_d().finir_etape("sabres")
	_d().finir_etape("breche")
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "maison", 10.0), "les deux duels déjà gagnés comptent : l'histoire continue (« %s »)" % _etape())
	_d().finir_etape("maison")
	_d().finir_etape("nuit")
	_verifier(_d().cle_de_l_etape().begins_with("13_"), "et la quête se finit (« %s »)" % _d().cle_de_l_etape())


func _la_12_puis_la_14() -> void:
	print("\n-- La 12, puis la 14 --")
	await _aller("12", "clairiere")
	_poser(COUR.x, COUR.y)
	await _jusqu_a(func() -> bool: return "garlon" in _allumees(), 20.0)
	_verifier("garlon" in _allumees() and not "naneferkaptah" in _allumees(), "à la 12 : sa porte est là, pas celle du Livre (%s)" % [_allumees()])
	var places: Array = _portes().portails.map(func(p: Dictionary) -> Vector3: return p["noeud"].global_position)
	await _aller("14", "vorndrak")
	await _il_y_a([], "la 14 commencée")
	await _secondes(2.0)
	for place: Vector3 in places:
		_heros().global_position = place + Vector3(3.0, 0.3, 3.0)
		await _secondes(0.3)
		_heros().global_position = place + Vector3.UP * 0.3
		await _secondes(0.5)
	_verifier(PassageMonde.de(_heros()).nom == "" and not PassageMonde.de(_heros())._en_route, "on passe où elles étaient : rien ne s'ouvre")


# La place dépend du sol libre : près du mur ouest, ou dehors devant la porte.
func _deux_places() -> void:
	for cas: Array in [[Vector2(56.0, 1.0), Vector2(51.0, 1.0)], [Vector2(67.0, -16.4), Vector2(66.5, -8.0)]]:
		print("\n-- La porte du Livre vers %s --" % cas[0])
		await _aller("14", "vorndrak")
		_poser(COUR.x, COUR.y)
		await _jusqu_a(func() -> bool: return _portes() != null and _porte_du_livre() == null, 20.0)
		for fiche: Dictionary in _portes().reglages["portails"]:
			if fiche["id"] == "naneferkaptah":
				fiche["place"] = [cas[0].x, cas[0].y]
		_portes()._depuis = Vector3(cas[1].x, _heros().global_position.y, cas[1].y)
		_poser(AU_LAC.x, AU_LAC.y)
		await _secondes(0.5)
		_lignes.clear()
		_d().finir_etape("vorndrak")
		var debut := _nb_images()
		await _jusqu_a(func() -> bool: return _porte_du_livre() != null, 10.0)
		var apres := (_nb_images() - debut) / 60.0
		_verifier(_porte_du_livre() != null and apres <= 1.5, "elle s'ouvre avec son étape : %.1f s après" % apres)
		await _il_y_a(LIVRE, "à son étape")
		var ou := _porte_du_livre().global_position if _porte_du_livre() != null else Vector3.INF
		_verifier(Vector2(ou.x, ou.z).distance_to(cas[0]) < 4.5, "posée près de la place voulue (%s)" % ou.snappedf(0.1))
		await _le_repere_est_sur_la_porte("dès qu'elle est posée")


func _nb_images() -> int:
	return Engine.get_physics_frames()


# La partie rouverte loin de la cour : la porte n'attend pas qu'il s'en approche.
func _de_loin() -> void:
	print("\n-- Partie rouverte, loin de la cour --")
	_lignes.clear()
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "la partie s'écrit")
	root.get_node("Sauvegarde").demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _secondes(0.2)
	await _jusqu_a(func() -> bool: return current_scene != null and _heros() != null, 20.0)
	_poser(LOIN.x, LOIN.y)  # avant que rien ne se pose
	await _secondes(3.0)
	_verifier(_d().cle_de_l_etape() == "14_vorndrak/livre", "la même étape (« %s »)" % _d().cle_de_l_etape())
	_verifier(Vector2(_heros().global_position.x, _heros().global_position.z).distance_to(COUR) > 40.0, "il est loin de la cour (%s)" % _heros().global_position.round())
	_verifier(await _jusqu_a(func() -> bool: return _porte_du_livre() != null, 60.0), "sa porte est déjà posée")
	await _il_y_a(LIVRE, "rouverte")
	await _le_repere_est_sur_la_porte("de loin")
	var dedans: bool = _porte_du_livre() != null and _portes().entre_les_murs(_porte_du_livre().global_position)
	_verifier(dedans, "elle est dans la cour")


func _la_tombe() -> void:
	print("\n-- La tombe du Livre --")
	_poser(COUR.x, COUR.y)
	_verifier(await _entrer(), "la porte mène à la tombe")
	await _secondes(1.0)
	_lignes.clear()
	var salle: Node = PassageMonde.de(_heros()).monde
	for mort: CharacterBody3D in salle.ennemis:
		var bas: Array = salle._donnees["rayon"]["bas"]
		for i in 120:
			mort.global_position = salle.to_global(Vector3(bas[0], 0.1, bas[1]))
			await physics_frame
			if mort.epargne == "":
				break
		_tuer(mort)
	await _secondes(1.0)
	_verifier(_au_journal("dit :  : Il n'y a plus de livre ici. Quelqu'un est passé avant toi."), "les quatre morts tombés, on sait que c'est fini")
	_verifier(_objectif() == "Le Livre n'y est plus. Reviens dans la cour.", "l'objectif : « %s »" % _objectif())
	var portail: Node3D = PassageMonde.de(_heros()).portail
	_verifier(_but() is Vector3 and (_but() as Vector3).distance_to(portail.global_position) < 0.5 and not portail.verrouille, "le repère est sur le portail du retour (%s)" % [_but()])
	await _rentrer()
	_verifier(_etape() == "ciel", "revenu : Mélusine (« %s »)" % _etape())
	_verifier(not _lignes.any(func(l: String) -> bool: return "repère montré : 14_vorndrak/" in l and "x -75 z -203" in l), "en rentrant, le repère ne part pas de l'autre côté de la montagne")
	await _il_y_a([], "après la tombe")


func _melusine_passe_la_grande_porte() -> void:
	print("\n-- Mélusine s'en va par la grande porte, fermée --")
	await _aller("14", "ciel")
	_poser(66.0, -12.0)
	await _secondes(1.0)
	var elle: Node3D = get_nodes_in_group("pnj_amicaux").filter(func(n: Node) -> bool: return str(n.get("id_pnj")) == "pnj_enchanteresse")[0]
	var portes := get_nodes_in_group("portes_du_chateau").filter(func(p: Node) -> bool: return p.sur_le_trajet(elle.global_position, Vector3(44.0, 0.0, -10.6)) != null)
	_verifier(portes.size() == 1, "une porte du château est sur son chemin (%d)" % portes.size())
	if portes.is_empty():
		return
	var porte: Node3D = portes[0]
	if porte.ouverte:
		porte.basculer()
	await _secondes(2.0)
	_verifier(not porte.ouverte, "elle est fermée (%s)" % porte.global_position.snappedf(0.1))
	var au_passage := [INF, false, false]  # au plus près, ouverte, encore en mouvement
	var d_elle: Array[RID] = [_heros().get_rid()]
	for corps: Node in [elle] + elle.find_children("*", "CollisionObject3D", true, false):
		if corps is CollisionObject3D:
			d_elle.append(corps.get_rid())
	var ecart := [0.0, Vector3.ZERO]  # au plus loin du sol, et où
	_verifier(await _jusqu_a(func() -> bool:
		var loin := Vector2(elle.global_position.x - porte.global_position.x, elle.global_position.z - porte.global_position.z).length()
		var rayon := PhysicsRayQueryParameters3D.create(elle.global_position + Vector3.UP * 2.0, elle.global_position + Vector3.DOWN * 5.0, 1, d_elle)
		var sol := elle.get_world_3d().direct_space_state.intersect_ray(rayon)
		if elle.visible and not sol.is_empty() and absf(elle.global_position.y - sol["position"].y) > ecart[0]:
			ecart[0] = absf(elle.global_position.y - sol["position"].y)
			ecart[1] = elle.global_position
		if loin < au_passage[0]:
			au_passage[0] = loin
			au_passage[1] = porte.ouverte
			au_passage[2] = porte._mouvement != null and porte._mouvement.is_running()
		return _au_journal("Mélusine ne se voit plus"), 90.0), "elle parle, pose son livre et s'en va")
	_verifier(ecart[0] < 0.25, "ses pieds sont au sol tout du long : %.2f m au pire, en %s" % [ecart[0], ecart[1].snappedf(0.1)])
	_verifier(au_passage[0] < 0.5 and au_passage[1] and not au_passage[2], "au seuil, la porte est grande ouverte (%s)" % [au_passage])
	_verifier(not porte.ouverte and _au_journal("la porte se referme derrière Mélusine"), "elle s'est refermée derrière elle")
	_verifier(await _jusqu_a(func() -> bool: return _d().cle_de_l_etape().begins_with("15_"), 20.0), "la 14 finit (« %s »)" % _d().cle_de_l_etape())


func _quetes_recommencees() -> void:
	print("\n-- Une quête recommencée --")
	await _aller("14", "livre")
	_poser(COUR.x, COUR.y)
	await _il_y_a(LIVRE, "à la 14, étape du Livre")
	_recommencer()
	_verifier(_etape() == "vorndrak", "la 14 recommencée : sa première étape (« %s »)" % _etape())
	await _il_y_a([], "la 14 recommencée")
	_d().finir_etape("vorndrak")
	await _il_y_a(LIVRE, "puis son étape revient")
	await _aller("12", "clairiere")
	await _jusqu_a(func() -> bool: return "garlon" in _allumees(), 20.0)
	_recommencer()
	_verifier(_etape() == "pierres", "la 12 recommencée : sa première étape (« %s »)" % _etape())
	await _il_y_a([], "la 12 recommencée, comme à son début")
	_d().finir_etape("pierres")
	_poser(40.0, 60.0)
	_d().finir_etape("cour")
	await _secondes(2.0)
	_verifier(_allumees() == [], "Morvan pas encore venu : rien n'est allumé (%s)" % [_allumees()])
	_poser(COUR.x, COUR.y)
	_verifier(await _jusqu_a(func() -> bool: return _allumees() == DE_LA_12, 90.0), "il revient et ouvre ses trois portes (%s)" % [_allumees()])


# Une partie d'avant, gardée au milieu de l'étape retirée.
func _au_milieu_de_la_longue_vue() -> void:
	print("\n-- Gardée à la longue-vue, étape retirée --")
	for abattu: bool in [false, true]:
		await _aller("14", "")
		root.get_node("Joueur").quetes.obtenir_quete(_d().id_etat(_d().quete_en_cours())).etape_actuelle = 0
		if abattu:
			root.get_node("Joueur").histoire.noter("avance:14_vorndrak/vorndrak")
		_poser(LOIN.x, LOIN.y)
		_lignes.clear()
		await _rouvrir()
		await _secondes(1.0)
		var voulue := "14_vorndrak/livre" if abattu else "14_vorndrak/vorndrak"
		_verifier(_d().cle_de_l_etape() == voulue, "%s : à « %s » (« %s »)" % ["Vorndrak déjà abattu" if abattu else "Vorndrak vivant", voulue, _d().cle_de_l_etape()])
		if abattu:
			continue
		_verifier(_objectif() == "Rejoins-le : au bord du lac, l'escalier monte d'île en île. Tout en haut, le souffle te porte.", "l'objectif dit où et comment : « %s »" % _objectif())
		var iles: Node3D = get_first_node_in_group("iles_volantes")
		var bas: Vector3 = iles._calculer_trajets()[0][0]
		var haut: Vector3 = iles._calculer_trajets()[0][2]
		var marche := iles.to_global(bas.lerp(haut, -bas.y / (haut.y - bas.y)))  # là où elle sort du sol
		print("    escalier de %s à %s, îles en %s, pied %s" % [bas, haut, iles.global_position,
			get_nodes_in_group("pied_escalier_iles").map(func(n: Node3D) -> Vector3: return n.global_position)])
		_verifier(_but() is Vector3 and Vector2(_but().x - marche.x, _but().z - marche.z).length() < 2.0, "le repère est sur la première marche (%s, marche en %s)" % [_but(), marche.snappedf(0.1)])


# Une partie d'avant la 10 bis, ajoutée depuis : pour elle, cette quête reste à venir.
func _oublier_la_10_bis() -> void:
	var fiche := Recit.trouver("10b")
	root.get_node("Joueur").quetes.enregistrer_quete(_d().id_etat(fiche), fiche["etapes"].size())
	_verifier(_d().situation(fiche) == "a_venir", "une partie qui n'a jamais eu la 10 bis")


func _sans_la_10_bis() -> void:
	print("\n-- Une partie sans la 10 bis --")
	for cas: Array in [["12", "clairiere", "garlon"], ["14", "livre", "naneferkaptah"]]:
		await _aller(cas[0], cas[1])
		_oublier_la_10_bis()
		_poser(COUR.x, COUR.y)
		await _rouvrir()
		_poser(COUR.x, COUR.y)
		_verifier(_etape() == cas[1] and _d().situation(Recit.trouver("10b")) == "a_venir", "rouverte à « %s », toujours sans elle (« %s »)" % [cas[1], _etape()])
		_verifier(await _jusqu_a(func() -> bool: return cas[2] in _allumees(), 20.0), "sa porte est allumée (%s)" % [_allumees()])


func _l_histoire_finie() -> void:
	print("\n-- De la 15 à la fin, puis l'histoire finie --")
	var quetes = root.get_node("Joueur").quetes
	for fiche: Dictionary in Recit.quetes(_d().dossier):
		var etat: EtatQuete = quetes.enregistrer_quete(_d().id_etat(fiche), fiche["etapes"].size())
		if etat.est_terminee():
			continue
		etat.commencer()
		while not etat.est_terminee():
			if int(fiche["numero"]) >= 15 and not fiche["etapes"][etat.etape_actuelle].get("retiree", false):
				_poser(COUR.x, COUR.y)
				_d().change.emit()
				await _secondes(1.5)  # à chaque étape, sans ses scènes : aucune porte sur son chemin
				_verifier(_d().quete_en_cours().get("id", "") == fiche["id"] and _allumees() == [], "%s : rien d'allumé (%s)" % [_d().cle_de_l_etape(), _allumees()])
			etat.avancer_etape()
		etat.donner_recompense()
	root.get_node("Joueur").histoire.noter("vu:depart_de_morvan")
	_verifier(_d().quete_en_cours().is_empty(), "plus aucune quête")
	_poser(COUR.x, COUR.y)
	_d().change.emit()
	var toutes := DE_LA_12 + LIVRE
	toutes.sort()
	await _il_y_a(toutes, "l'histoire finie")
	_oublier_la_10_bis()
	_d().change.emit()
	await _secondes(1.5)
	await _il_y_a(toutes, "finie sans la 10 bis")
	quetes.obtenir_quete(_d().id_etat(Recit.trouver("10b"))).commencer()
	while not quetes.obtenir_quete(_d().id_etat(Recit.trouver("10b"))).est_terminee():
		quetes.obtenir_quete(_d().id_etat(Recit.trouver("10b"))).avancer_etape()
	await _rouvrir()
	_poser(COUR.x, COUR.y)
	await _il_y_a(toutes, "l'histoire finie, partie rouverte")
	_verifier(await _entrer(), "et on y entre encore")
