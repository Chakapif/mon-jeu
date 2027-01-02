extends "res://outils/pilote_alpha.gd"
## essai_mort_a_table.gd — Il meurt pendant un repas d'avant combat (vivres_10_13.gd, avant_le_combat) : le
## repas s'arrête-t-il, et le jeu relève-t-il le héros comme après toute autre mort ? La vie basse et le
## coup mortel viennent de l'essai (déclarés). ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.
## Rouge en 056151 : la boucle tournait sans fin sur le héros d'avant, une erreur de script par image.

const MainsDeTable := preload("res://outils/pilote_combats/mains_10_13.gd")
const VivresDeTable := preload("res://outils/pilote_combats/vivres_10_13.gd")


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | mort à table | vie basse et coup mortel posés par l'essai | NE PROUVE PAS UNE QUÊTE")
	var ancien: Node = _joueur
	var stats: Node = _joueur.get_node("StatsVitales")
	var mains := MainsDeTable.new(self, _joueur)
	var vivres := VivresDeTable.new(mains, self, _joueur)
	vivres.noter = Callable(self, "_noter")
	await vivres.avant_le_combat([0.0])  # il s'équipe d'abord
	for i in 60:
		await mains.image_suivante()  # la touche du sac se relâche : sinon, le sac ne se rouvre pas
	stats.pv_courants = int(stats.pv_max * 0.2)
	var suivi := {"fini": false}
	var manger := func() -> void:
		await vivres.avant_le_combat([0.0])
		suivi["fini"] = true
	manger.call()
	var depuis := _temps
	while vivres._etat != "repas" and _temps - depuis < 20.0:
		await _attendre(0.1)
	var a_table: bool = vivres._etat == "repas"
	await _attendre(1.0)
	print("TABLE | %s, provisions %s, vie %d / %d" % ["il mange" if a_table else "PAS À TABLE", vivres.reserves(), stats.pv_courants, stats.pv_max])
	_joueur.get_node("CombatJoueur").recevoir_degats(100000, true)
	for i in 20000:
		await process_frame
		if not is_instance_valid(ancien):
			break
	var parti := not is_instance_valid(ancien)
	await _attendre_la_carte()
	await _attendre(15.0)
	var releve: bool = is_instance_valid(_joueur) and _joueur.is_inside_tree() and _joueur.get_node("CombatJoueur").est_vivant()
	print("TABLE | carte rechargée : %s ; relevé : %s, en %s, vie %d ; étape %s" % [parti, releve, _arrondi(_joueur.global_position),
		_joueur.get_node("StatsVitales").pv_courants, root.get_node("Histoire").deroulement.cle_de_l_etape()])
	var vert: bool = a_table and parti and releve and suivi["fini"]
	print("TABLE | %s | le repas %s" % ["VERT" if vert else "ROUGE", "s'est arrêté" if suivi["fini"] else "TOURNE ENCORE, 15 s après le réveil"])
	quit(0 if vert else 1)
	await create_timer(5.0).timeout
