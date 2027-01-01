extends "res://scripts/test_dragons_a_leur_quete.gd"
## =============================================================================
## test_dragons_de_l_histoire.gd — Les deux dragons tués par l'histoire : chute, corps, aucun retour
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragons_de_l_histoire.gd
##   … -- seulement=chute          une partie (voir PARTIES)
## signes      au lac, l'histoire les fait venir en quinze secondes au plus, et l'objectif le dit ;
##             à deux, Vorndrak attend la scène, y entre à son repère, puis vole et attaque ;
## vague       une vague libre ne les retarde pas : annoncée, elle est reportée ; en route ou devant le
##             héros, elle finit de son côté. La fin de l'un ne finit pas l'autre ;
## seuls       Vorndrak ne meurt pas avant Cethiel ; chacun seul, le duel se lit sans erreur ;
## chute       le héros se pose pendant que Vorndrak tombe : il finit sa chute, son corps se voit et
##             se fouille, puis il ne revient pas ; pareil quand ils sont tués par la fonction de /kill ;
## cethiel     morte, elle ne revient pas seule, même avant la fin de la quête 13 ; la 13
##             recommencée, elle revient ; l'histoire finie, comme avant ;
## vorndrak    la 14 recommencée, Cethiel reste morte et lui seul revient, se bat, et le portail
##             noir s'ouvre ensuite ;
## suite       les deux morts : le héros meurt, la partie rouverte (Cethiel revenue au lac dans une
##             partie d'avant) : aucun dragon, la victoire, les îles et le portail restent.
## Fabriqué : les coups mortels passent par Kill.achever() ; « se poser » est le signal du vol plané ;
## la règle qui recommence une quête est jouée à la main (ses faits effacés). Code 1 si échec.

const Kill := preload("res://scripts/commande_kill.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const PARTIES := ["signes", "vague", "seuls", "chute", "cethiel", "vorndrak", "suite"]
const ENFIN := "fait:15_celle_qui_attendait"
const A_DECOUVERT := Vector3(67.0, 1.5, -119.0)  # près du lac, hors de l'escalier des îles


func _lancer() -> void:
	var choix: Array = PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	_dragons_a_leur_heure = false
	for partie: String in choix:
		print("\n-- %s --" % partie)
		await call("_partie_" + partie)
	_verifier(_nb >= choix.size() * 4, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------

func _jusqu_a(quand: Callable, max_s: float) -> bool:
	for i in ceili(max_s * 4.0):
		if quand.call():
			return true
		await _secondes(0.25)
	return quand.call()


func _combat() -> Node:
	return _evenement()._acteur("dragon_volant").get_node("Combat")


func _cethiel() -> Node3D:
	return _evenement()._corps_du_boss()


func _etape_du_cycle() -> int:
	return int(_evenement().memoire.etat.get("etape", 0))


## Cethiel, telle que le héros la voit. Pas « en mouvement » : les outils de l'essai figent, à
## l'ouverture de la carte, les ennemis qui y sont déjà, et elle en est.
func _cethiel_debout() -> bool:
	return get_nodes_in_group("ennemis").any(func(e: Node) -> bool:
		return str(e.get("id_pnj")) == "dragon_boss" and e.est_vivant() and e.is_visible_in_tree())


func _vorndrak_vole() -> bool:
	var dragon: Node3D = _evenement()._acteur("dragon_volant")
	var combat := _combat()
	return dragon.is_visible_in_tree() and dragon.can_process() and combat.situation == combat.Situation.VIVANT


# Au lac, l'histoire les appelle ; leurs signes passent, puis la scène de l'arrivée se joue.
func _les_voila(etape: int) -> void:
	_evenement().allure = 0.05
	_evenement()._mise.allure = 0.05
	_verifier(await _au_lac(40.0), "au lac, l'histoire les appelle")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	_placer(LAC)
	var prets: bool = await _jusqu_a(func() -> bool: return _etape_du_cycle() >= etape and not _evenement()._en_cours, 90.0)
	_verifier(prets, "ils sont là (étape %d)" % _etape_du_cycle())
	await _secondes(1.0)


func _tuer_cethiel() -> void:
	Kill.achever(_cethiel())
	await _secondes(1.0)


func _tuer_vorndrak() -> void:
	Kill.achever(_combat().cible)
	await physics_frame


func _se_poser() -> void:
	_corps.get_node("VolPlane").atterrissage.emit(_corps.global_position)


func _le_heros_meurt() -> void:
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(0)
	_verifier(not _joueur.personnage.est_vivant(), "le héros est bien mort")
	for i in 60 * 15:
		await physics_frame
	_joueur.personnage.immortel = true
	_joueur.personnage.restaurer_tout()
	await _secondes(1.0)


## Ce que fait la règle de la mort : la quête reprend à sa première étape, ses faits effacés.
func _quete_recommencee(numero: int, etape: String, effaces: Array, gardes: Array) -> void:
	_histoire().preparer(numero)
	for fait: String in effaces:
		_joueur.histoire.faits.erase(fait)
	for fait: String in gardes:
		_joueur.histoire.noter(fait)
	for i in 12:
		if _histoire().etape_en_cours().get("id", "") == etape:
			break
		_histoire().finir_etape(str(_histoire().etape_en_cours().get("id", "")))
	_verifier(_histoire().etape_en_cours().get("id", "") == etape, "la quête %d recommencée, à « %s »" % [numero, etape])


# Son temps de retour est passé, son corps fouillé : reapparition.gd n'attend plus rien d'autre.
func _son_heure_est_passee() -> int:
	var n := 0
	for noeud: Node in root.find_children("*", "Node", true, false):
		var script := noeud.get_script() as Script
		if script != null and script.resource_path == "res://scripts/reapparition.gd" and str(noeud._reglages.get("id_pnj", "")) == "dragon_boss":
			noeud._attente_cadavre = 0.0
			noeud._attente_retour = 0.0
			n += 1
	return n


func _portail_noir() -> bool:
	await _secondes(2.5)
	var fin := get_first_node_in_group("boss_final")
	return fin != null and is_instance_valid(fin.portail)


# --- Les parties ------------------------------------------------------------------

func _partie_signes() -> void:
	await _neuve(13, "cethiel")
	var fiche := str(_histoire().etape_en_cours()["journal"])
	_verifier(await _au_lac(40.0), "au lac, l'histoire les appelle")
	_verifier(_horloge.dans("dragons") <= 15.0, "là dans %.0f s" % _horloge.dans("dragons"))
	await _secondes(0.5)
	_verifier("Ils t'ont senti" in str(_histoire().etape_en_cours()["journal"]), "l'objectif le dit : « %s »" % _histoire().etape_en_cours()["journal"])
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	await _secondes(1.0)
	# À deux, le héros au lac, Vorndrak n'entre plus dès l'arrivée : il attend la scène, et y entre à son
	# repère (duel_dragons.json, « arrivee » ; evenement_manche.gd, « Arriver à deux »).
	var arrivee: Dictionary = _evenement()._arrivee_a_deux()
	var repere := float(arrivee.get("vorndrak_a_s", -100.0))
	_verifier(not arrivee.is_empty() and _evenement()._retenu == "dragon_volant" and not _vorndrak_vole(),
		"à deux, le héros au lac : Vorndrak attend la scène pour entrer")
	_placer(LAC)
	_verifier(await _jusqu_a(func() -> bool: return _etape_du_cycle() == 1 and _evenement().scene_en_cours(), 20.0), "la scène de l'arrivée se joue")
	await _secondes(0.5)
	_verifier("elle va sortir" in str(_histoire().etape_en_cours()["journal"]), "l'objectif le dit : « %s »" % _histoire().etape_en_cours()["journal"])
	var volant: Node3D = _evenement()._acteur("dragon_volant")
	var attaques: Node = volant.get_node("Attaques")
	var annoncees: Array[String] = []
	attaques.attaque_annoncee.connect(func(genre: String) -> void: annoncees.append(genre))
	var entre: bool = await _jusqu_a(func() -> bool: return _evenement()._retenu == "", repere + 4.0)
	var entre_a: float = _evenement()._entre_a
	_verifier(entre and _evenement().scene_en_cours() and absf(entre_a - repere) < 0.5,
		"il entre pendant la scène, à son repère : %.1f s après son début (réglé : %.1f s)" % [entre_a, repere])
	_verifier(_vorndrak_vole(), "Vorndrak est dans le ciel, visible")
	_verifier(await _jusqu_a(func() -> bool: return _etape_du_cycle() >= 2 and not _evenement().scene_en_cours(), 90.0), "la scène finit")
	# Les outils de l'essai ont figé Cethiel à l'ouverture de la carte, et le combat à deux ne dirige rien
	# sans elle : elle est rendue au jeu pour la fin de cette partie, le temps de voir Vorndrak attaquer.
	_cethiel().process_mode = Node.PROCESS_MODE_INHERIT
	var du_duel: Array[String] = []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "[duel]" in ligne:
			du_duel.append(ligne))
	await _secondes(0.5)
	_verifier(str(_histoire().etape_en_cours()["journal"]) == fiche, "il redevient : « %s »" % _histoire().etape_en_cours()["journal"])
	_verifier(_cethiel_debout() and _cethiel().can_process(), "Cethiel est là")
	# La scène finie, il est toujours là, il vole, et il attaque.
	var avant: Vector3 = volant.corps().global_position
	await _secondes(3.0)
	var vole: float = volant.corps().global_position.distance_to(avant)
	_verifier(_vorndrak_vole() and vole > 1.0, "la scène finie, Vorndrak est toujours là, et il vole : %.1f m en trois secondes" % vole)
	_verifier(attaques.can_process() and not attaques.suspendu, "ses attaques ne sont ni arrêtées ni suspendues")
	# En LAC, le héros est juste sous l'escalier des îles : le mur de Vorndrak s'y trace sur les marches, où le
	# feu est interdit (dragon_attaques.gd, _sur_la_montee), et aucun ne se pose. Il en sort, quinze mètres plus
	# loin, à découvert. La carte des chemins, qui porte le tracé, se calcule à part : l'essai la laisse finir.
	_placer(A_DECOUVERT)
	await _secondes(0.5)
	var sol: Vector3 = attaques._sol(_corps.global_position)
	_verifier(attaques._iles_sous(attaques._sol(sol + Vector3.UP * 3.0)) == null and not attaques.en_zone_sure(sol),
		"le héros est à découvert : ni sous l'escalier des îles, ni en lieu sûr")
	var chemins: Node = load("res://scripts/navigation_ennemis.gd").pour(attaques)
	var limite := Time.get_ticks_msec() + 180000
	while not chemins.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	_verifier(chemins.est_prete(), "la carte des chemins est prête")
	du_duel.clear()
	annoncees.clear()
	var a_attaque: bool = await _jusqu_a(func() -> bool: return not annoncees.is_empty(), 60.0)
	var duel: Node = get_first_node_in_group(&"duel_dragons")
	_verifier(duel.mene(), "les deux dragons se battent ensemble")
	_verifier(a_attaque, "il attaque : %s" % [annoncees] if a_attaque else "il attaque : rien d'annoncé en une minute ; but « %s », phase %d ; le duel a écrit : %s" % [
		attaques.etape_courante(), attaques.phase, du_duel.slice(-8)])
	var encore := Horloge.de(current_scene)
	_verifier(float(encore.reglages["evenements"]["dragons"]["signes_s"]) >= 60.0, "venus d'eux-mêmes, ils préviennent toujours longtemps")


func _partie_vague() -> void:
	for cas: Array in [[13, "cethiel", "annoncée"], [13, "cethiel", "en route, sans le héros"],
			[13, "cethiel", "là, devant le héros"], [14, "vorndrak", "là, devant le héros"]]:
		print("   quête %d, une vague %s" % [cas[0], cas[2]])
		await _neuve(cas[0], cas[1])
		if cas[0] == 14:
			_joueur.histoire.noter("mort:cethiel")
		_evenement().allure = 0.05
		_evenement()._mise.allure = 0.05
		var fiche := str(_histoire().etape_en_cours()["journal"])
		await _une_vague(cas[2])
		var ils := _ennemis_de_vague()
		_placer(LAC)
		Horloge.imposee = 1
		var attendu := 0.0
		while _horloge.etat("dragons") == Horloge.ATTENTE and attendu < 240.0:
			await _secondes(0.5)
			attendu += 0.5
		Horloge.imposee = -1
		_verifier(attendu <= 12.0 and _horloge.dans("dragons") <= 15.0, "les dragons s'annoncent après %.0f s, là dans %.0f s" % [attendu, _horloge.dans("dragons")])
		if cas[2] == "annoncée":
			_verifier(_horloge.etat("vagues") == Horloge.ATTENTE and _horloge.dans("vagues") > 60.0, "elle est reportée : dans %.0f s" % _horloge.dans("vagues"))
			_verifier(_ennemis_de_vague() == 0 and _seule._signes == null and _seule._eclaireurs.is_empty(), "ni signes, ni éclaireurs (%d)" % _ennemis_de_vague())
		else:
			_verifier(_horloge.etat("vagues") == Horloge.LA and _ennemis_de_vague() == ils, "elle est toujours là (%d sur %d en scène)" % [_ennemis_de_vague(), ils])
		await _secondes(1.0)
		_verifier("Ils t'ont senti" in str(_histoire().etape_en_cours()["journal"]), "l'objectif le dit")
		_placer(LOIN)
		_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 60.0)
		_verifier(await _jusqu_a(func() -> bool: return str(_histoire().etape_en_cours()["journal"]) == fiche, 6.0), "le héros parti pendant l'annonce, l'objectif redevient : « %s »" % _histoire().etape_en_cours()["journal"])
		if cas[2] != "annoncée" and cas[0] == 13:
			await _la_vague_finit(cas[2])
		_placer(LAC)
		_verifier(await _jusqu_a(func() -> bool: return _etape_du_cycle() >= 2 and not _evenement()._en_cours, 60.0), "les dragons sont prêts au combat")
		if cas[0] == 13:
			await _tuer_cethiel()
		await _tuer_vorndrak()
		_verifier(await _jusqu_a(func() -> bool: return _evenement().victoire() and _horloge.etat("dragons") == Horloge.ATTENTE, 15.0), "les deux tombés, la victoire est là")
		if cas[0] == 14:
			_verifier(_horloge.etat("vagues") == Horloge.LA, "la vague, elle, n'est pas finie pour autant")
			await _la_vague_finit(cas[2])
			_verifier(_evenement().victoire() and _joueur.histoire.sait("mort:vorndrak"), "sa fin n'efface pas la victoire")
		_placer(LOIN)
		_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 2000.0)
		_verifier(_horloge.etat("vagues") == Horloge.SIGNES, "l'horloge tourne toujours : la suivante s'annonce")


# Les dragons là ou non, elle va au bout : battue devant le héros, ou repartie sans lui.
func _la_vague_finit(comment: String) -> void:
	var dragons: String = _horloge.etat("dragons")
	if comment.begins_with("là"):
		_placer(DEVANT)
		_avancer_jusqu_a(func() -> bool: return _seule.presente, 5.0)
		await _tuer_la_vague()
		await _secondes(1.0)
	else:
		var coups := int(_seule._garde["coups"])
		_avancer_jusqu_a(func() -> bool: return int(_seule._garde["coups"]) > coups, 60.0)
		_verifier(int(_seule._garde["coups"]) > coups, "elle frappe le château, comme seule (%d coups)" % _seule._garde["coups"])
		_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, 400.0)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE and not _vagues.en_cours(), "la vague est finie")
	_verifier(_horloge.etat("dragons") == dragons, "les dragons, non (« %s »)" % _horloge.etat("dragons"))


# Annoncée ; en route vers le château, le héros au loin ; ou devant lui, ses ennemis en scène.
func _une_vague(comment: String) -> void:
	_placer(DEVANT if comment.begins_with("là") else LOIN)
	Horloge.imposee = 1
	var refus: String = _horloge.appeler("vagues")
	Horloge.imposee = -1
	_seule._garde["intention"] = "porte"
	if _seule._garde["fiches"].is_empty():
		_seule._garde["fiches"] = _vagues.composer(maxi(_seule.numero(), 1))
	if comment != "annoncée":
		_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 200.0)
		_avancer_jusqu_a(func() -> bool: return false, 2.0)
		await _secondes(2.0)
	_verifier(refus == "" and _horloge.en_cours() == "vagues" and (comment == "annoncée" or (_ennemis_de_vague() > 0) == comment.begins_with("là")),
		"la vague est %s (%d ennemis en scène)" % [comment, _ennemis_de_vague()])


func _ennemis_de_vague() -> int:
	return _vagues.ennemis_vivants().filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant()).size()


func _partie_seuls() -> void:
	await _neuve(13, "cethiel")
	await _les_voila(2)
	var duel := get_first_node_in_group("duel_dragons")
	var combat := _combat()
	for i in 5:
		combat.cible.subir_degats(100000000)
		await _secondes(0.3)
	_verifier(combat.situation == combat.Situation.VIVANT and combat.cible.personnage.obtenir_pv() >= 1, "Cethiel debout, Vorndrak ne meurt pas (%d de vie)" % combat.cible.personnage.obtenir_pv())
	_verifier(duel._menaces() is Array, "à deux, ce qui menace se lit")
	await _tuer_cethiel()
	_cethiel().free()
	await _secondes(3.0)
	_verifier(duel._menaces() is Array and duel.menaces_a_venir() is Array, "Cethiel tombée, son corps parti : ce qui menace se lit encore")
	_verifier(duel.corps("cethiel") == null, "et elle n'est plus là")
	await _neuve(13, "cethiel")
	await _les_voila(2)
	duel = get_first_node_in_group("duel_dragons")
	combat = _combat()
	_evenement().tuer_par_commande(combat.cible)
	await _secondes(6.0)
	combat._fin_du_corps = 0.0
	await _secondes(3.0)
	_verifier(combat.cible == null and duel._menaces() is Array and duel.menaces_a_venir() is Array, "Vorndrak tombé, son corps parti : ce qui menace se lit encore")
	_verifier(_cethiel().est_vivant(), "et Cethiel se bat seule")


func _partie_chute() -> void:
	for cas: String in ["le héros se pose pendant la chute", "tués par la fonction de /kill"]:
		print("   ", cas)
		await _neuve(13, "cethiel")
		await _les_voila(2)
		if cas.begins_with("tués"):
			_evenement().tuer_par_commande(_cethiel())
			await _secondes(1.0)
			_evenement().tuer_par_commande(_combat().cible)
			await physics_frame
		else:
			await _tuer_cethiel()
			await _tuer_vorndrak()
			await _secondes(1.0)
			_se_poser()
		var dragon: Node3D = _evenement()._acteur("dragon_volant")
		var combat := _combat()
		_verifier(await _jusqu_a(func() -> bool: return _evenement().victoire(), 3.0), "la victoire est là avant qu'il touche terre")
		_verifier(combat.situation == combat.Situation.CHUTE and dragon.is_visible_in_tree() and dragon.can_process(), "il tombe encore, et se voit")
		await _secondes(6.0)
		_verifier(combat.situation == combat.Situation.CADAVRE and dragon.is_visible_in_tree(), "il s'écrase, son corps se voit")
		var bas: float = dragon.corps().global_position.distance_to(combat._sol_chute)
		_verifier(bas < 8.0, "par terre, à %.1f m de l'endroit de sa chute" % bas)
		var cle := str(combat.cible.butin.get(GainsFixes.GAIN, "")) if is_instance_valid(combat.cible) else ""
		_verifier(cle.begins_with("ennemi:vorndrak"), "son butin attend (%s)" % cle)
		if cle == "":
			continue
		_verifier(not _cethiel().butin.is_empty() and _cethiel().is_visible_in_tree(), "celui de Cethiel aussi, sur son corps")
		GainsFixes.pris(_joueur, combat.cible.butin)
		combat.cible.butin = {}
		combat.cible.butin_pris.emit()
		combat._temps = 5000.0
		await _secondes(2.0)
		_verifier(combat.situation == combat.Situation.DISPARU and not dragon.visible, "fouillé, il part, et ne revient pas de lui-même")


func _partie_cethiel() -> void:
	await _neuve(13, "cethiel")
	await _les_voila(2)
	await _tuer_cethiel()
	_verifier(_joueur.histoire.sait("mort:cethiel"), "l'histoire la sait morte")
	_joueur.histoire.faits.erase("mort:cethiel")  # comme avant la fin de la quête
	_placer(LOIN)
	_verifier(_son_heure_est_passee() == 1, "son retour était prévu")
	await _secondes(3.0)
	_verifier(not _cethiel_debout(), "pas encore notée morte, elle ne revient pas pour autant")

	print("   la quête 13 recommencée")
	await _quete_recommencee(13, "cethiel", ["mort:cethiel", "fait:lac_noir", "fait:13_la_dame_du_lac"], [])
	_placer(LAC)
	_verifier(await _jusqu_a(func() -> bool: return _cethiel_debout(), 120.0), "elle revient avec sa quête")
	_verifier(await _jusqu_a(func() -> bool: return _etape_du_cycle() >= 2 and not _evenement()._en_cours, 90.0), "le combat est prêt")
	await _tuer_cethiel()
	_verifier(_joueur.histoire.sait("mort:cethiel"), "tuée de nouveau, la quête 13 finit")

	print("   l'histoire finie")
	_placer(LOIN)
	_son_heure_est_passee()
	await _secondes(1.0)
	_verifier(not _cethiel_debout(), "tant qu'elle dure, non")
	_joueur.histoire.noter(FIN)
	_verifier(await _jusqu_a(func() -> bool: return _cethiel_debout(), 12.0), "finie, elle revient comme avant")


func _partie_vorndrak() -> void:
	await _neuve(14, "vorndrak")
	_joueur.histoire.noter("mort:cethiel")
	await _les_voila(2)
	_verifier(_vorndrak_vole() and not _cethiel_debout(), "Cethiel morte à la 13 : Vorndrak seul est là")

	print("   le héros meurt pendant le combat")
	await _le_heros_meurt()
	_placer(LAC)
	_verifier(await _jusqu_a(func() -> bool: return _vorndrak_vole() and _etape_du_cycle() == 2, 60.0), "Vorndrak est encore là")
	_verifier(not _cethiel_debout(), "Cethiel reste morte")

	print("   Vorndrak tué, le héros meurt à l'étape « livre », la quête 14 recommence")
	await _tuer_vorndrak()
	await _secondes(1.0)
	_se_poser()
	await _secondes(7.0)
	_verifier(_histoire().etape_en_cours().get("id", "") == "livre", "l'histoire est à « livre »")
	_verifier(_evenement().victoire() and _horloge.etat("dragons") == Horloge.ATTENTE, "la venue est finie")
	_placer(LOIN)
	_joueur.histoire.faits.erase("mort:vorndrak")
	await _le_heros_meurt()
	await _quete_recommencee(14, "vorndrak", ["mort:vorndrak", "fait:14_vorndrak"], ["mort:cethiel"])
	_verifier(not _vorndrak_vole(), "il n'est pas là avant qu'on l'appelle")
	await _rien_pendant_l_annonce()
	await _les_voila(2)
	_verifier(_vorndrak_vole() and not _cethiel_debout(), "au lac, lui seul revient")
	await _tuer_vorndrak()
	_verifier(await _jusqu_a(func() -> bool: return _joueur.histoire.sait("mort:vorndrak"), 3.0), "il se bat et meurt : l'étape finit")
	await _secondes(1.0)
	_se_poser()
	await _secondes(6.0)
	_verifier(_evenement().victoire(), "la victoire est là")
	_joueur.histoire.noter(ENFIN)
	_verifier(await _portail_noir(), "à la quête 16, le portail noir s'ouvre")

	# La règle de la mort écrit la partie, puis recharge la carte : la victoire d'avant y est encore.
	print("   la même chose, la carte rechargée")
	_joueur.histoire.faits.erase(ENFIN)
	await _quete_recommencee(14, "vorndrak", ["mort:vorndrak", "fait:14_vorndrak", ENFIN], ["mort:cethiel"])
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)
	_verifier(_joueur.histoire.sait("mort:cethiel") and not _joueur.histoire.sait("mort:vorndrak"), "rouverte à la quête 14 recommencée")
	_verifier(not _vorndrak_vole() and not _cethiel_debout(), "personne avant l'appel")
	await _rien_pendant_l_annonce()  # la venue d'avant, gagnée, est encore écrite dans la partie
	await _les_voila(2)
	_verifier(_vorndrak_vole() and not _cethiel_debout(), "au lac, lui seul revient, malgré la victoire gardée")


func _rien_pendant_l_annonce() -> void:
	_verifier(await _au_lac(40.0), "au lac, il s'annonce")
	await _secondes(14.0)
	_verifier(_horloge.etat("dragons") == Horloge.SIGNES and not _vorndrak_vole()
		and not _evenement().journal.any(func(l: String) -> bool: return "la quête recommence" in l), "pendant l'annonce il ne paraît pas, et sa venue ne repart pas")


func _partie_suite() -> void:
	await _neuve(13, "cethiel")
	await _les_voila(2)
	await _tuer_cethiel()
	await _tuer_vorndrak()
	await _secondes(8.0)
	_histoire().preparer(16)
	_joueur.histoire.appliquer({"mort:cethiel": true, "mort:vorndrak": true, ENFIN: true})
	_verifier(_evenement().victoire() and await _portail_noir(), "à la quête 16 (« %s »), le portail noir est ouvert" % _histoire().etape_en_cours().get("id", ""))

	print("   le héros meurt")
	await _le_heros_meurt()
	_placer(LAC)
	await _secondes(4.0)
	_verifier(not _vorndrak_vole() and not _cethiel_debout(), "aucun des deux ne revient")
	_verifier(_evenement().victoire() and await _portail_noir(), "la victoire, les îles et le portail noir restent")

	print("   une partie d'avant, Cethiel revenue au lac, gardée puis rouverte")
	if not _cethiel_debout():
		_evenement()._acteur("boss").free()  # reapparition.gd en posait une neuve, à la place du corps parti
		var revenue: Node3D = load(_evenement()._poses["boss"][0]).instantiate()
		revenue.name = "BossDragon"
		revenue.transform = _evenement()._poses["boss"][1]
		current_scene.get_node("Essais").add_child(revenue)
		await _secondes(1.0)
	_verifier(_cethiel_debout(), "elle est au lac")
	await _quitter()
	await _rouvrir()
	await _secondes(3.0)
	_placer(LAC)
	await _secondes(3.0)
	_verifier(not _vorndrak_vole() and not _cethiel_debout(), "rouverte : aucun des deux")
	_verifier(_evenement().victoire() and await _portail_noir(), "la victoire et le portail noir sont là")
