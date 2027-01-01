extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_victoire_des_dragons_gardee.gd — Les dragons vaincus, le portail noir reste ouvert
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_victoire_des_dragons_gardee.gd
## Les dragons vaincus à leur heure ouvrent le portail noir. Revenus à leur heure suivante, avant
## que le héros l'ait passé, ils l'effaçaient de la partie : rouverte, le portail restait fermé.
## 0. la partie fermée après la victoire, puis rouverte : l'escalier des îles se monte à pied ;
## 1. ils reviennent, dans la même séance ; 2. la partie écrite à ce moment-là, puis rouverte ;
## 3. le héros meurt : la victoire est oubliée. Mêmes outils que test_horloge_du_monde.gd.
## Fabriqué : ils meurent par la fonction de /kill. Code 1 si échec.

const VERIFICATIONS := 15  # moins : le test s'est arrêté en route


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	print("\n-- Les dragons vaincus à leur heure --")
	await _rouvrir()
	_joueur.histoire.noter("fait:15_celle_qui_attendait")  # avant, l'histoire le garde fermé : test_relecture_en_jeu.gd
	await _les_faire_venir()
	await _les_vaincre()
	_verifier(_evenement().victoire(), "les deux dragons morts : la victoire est écrite")
	_verifier(await _portail_ouvert(), "le portail noir s'ouvre")
	_verifier(_horloge.etat("dragons") == Horloge.ATTENTE, "l'horloge attend leur prochaine venue")

	print("\n-- 0. La partie fermée après la victoire, puis rouverte --")
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)
	_verifier(_evenement().victoire() and await _portail_ouvert(), "le portail noir est ouvert")
	_verifier(get_nodes_in_group("barriere_des_iles").all(func(b: Node) -> bool: return b.is_queued_for_deletion() or not b.fermee), "rien ne ferme l'escalier des îles")
	var haut := await _monter_l_escalier()
	_verifier(haut > 10.0, "le héros le monte à pied : %.1f m" % haut)

	print("\n-- 1. Ils reviennent, dans la même séance --")
	_placer(LOIN)
	await _les_faire_venir()
	_verifier(_evenement().victoire() and await _portail_ouvert(), "le portail noir reste ouvert")

	print("\n-- 2. La partie écrite à ce moment-là, puis rouverte --")
	await _quitter()
	await _rouvrir()
	await _secondes(2.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA, "rouverte, ils sont toujours là")
	_verifier(_evenement().victoire(), "la première victoire est gardée")
	_verifier(await _portail_ouvert(), "le portail noir est ouvert")

	print("\n-- 3. Le héros meurt --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte ne se recharge pas : on regarde l'évènement
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(0)  # modifier_pv : un répit le protège parfois après l'ouverture
	_verifier(not _joueur.personnage.est_vivant(), "le héros est bien mort")
	for i in 60 * 15:
		await physics_frame
	_verifier(not _evenement().victoire(), "mort, la victoire est oubliée")
	_verifier(_nb >= VERIFICATIONS - 1, "tout a été vérifié : %d sur %d" % [_nb + 1, VERIFICATIONS])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# Du bord du lac, tout droit, aux touches. Renvoie sa hauteur.
func _monter_l_escalier() -> float:
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	var bas: Vector3 = iles.to_global(iles.trajets[0][0])
	var haut: Vector3 = iles.to_global(iles.trajets[0][2])
	var vers := ((haut - bas) * Vector3(1, 0, 1)).normalized()
	_placer(Vector3(bas.x, 0.6, bas.z) - vers * 6.0)
	await _secondes(0.5)
	_corps.tourner(angle_difference(_corps.cap, atan2(vers.x, vers.z)))
	Input.action_press("avancer")
	await _secondes(5.0)
	Input.action_release("avancer")
	return _corps.global_position.y


func _evenement() -> Node:
	return get_first_node_in_group("evenement_manche")


func _les_faire_venir() -> void:
	_horloge.memoire["evenements"]["dragons"]["quand_s"] = float(_horloge.memoire["temps_s"]) + 200.0
	_horloge.memoire["repit_s"] = 0.0
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 1000.0)
	await _secondes(1.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA and _evenement().est_la_manche(), "ils sont là, venue n° %d" % _horloge.rang("dragons"))


# La scène de l'arrivée se joue au bord du lac ; ensuite, les deux meurent.
func _les_vaincre() -> void:
	var evenement := _evenement()
	_placer(Vector3(67.0, 1.5, -104.0))
	for i in 180:
		if int(evenement.memoire.etat.get("etape", 0)) >= 2 and not evenement._en_cours:
			break
		await _secondes(0.5)
	for i in 20:
		var restent: Array = evenement.dragons_du_combat()
		if evenement.memoire.etat.get("cycle_fini", false):
			break
		if not restent.is_empty():
			evenement.tuer_par_commande(restent[0])
		await _secondes(0.5)
	for i in 40:
		if _horloge.etat("dragons") == Horloge.ATTENTE:
			break
		await _secondes(0.5)


# Le portail se regarde deux fois par seconde (combat_final.gd).
func _portail_ouvert() -> bool:
	await _secondes(2.0)
	var fin := get_first_node_in_group("boss_final")
	return fin != null and is_instance_valid(fin.portail)
