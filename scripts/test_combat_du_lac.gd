extends SceneTree
## =============================================================================
## test_combat_du_lac.gd — La vague 10 de Luthien : Cethiel et le dragon vert
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_combat_du_lac.gd
## Les vrais acteurs, dans Jeanzantest : Cethiel une fois, puis le dragon vert posé au
## sommet. Le détail de ce second combat : test_dragon_ile.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _ev: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		_joueur.personnage.invulnerable = true
		var choix := current_scene.get_node("EcranChoix")
		if choix.est_ouvert():
			choix._ouvert_depuis = 10.0
			choix.choisir(0)
		await physics_frame


func _attendre(condition: Callable, images := 3000) -> bool:
	for i in images:
		if condition.call():
			return true
		await _images(1)
	return false


func _suite() -> String:
	return _vagues.suivis()[0]["suite"] if not _vagues.suivis().is_empty() else ""


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste entre les deux combats
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_ev = current_scene.get_node("Essais/EvenementManche")
	_ev.allure = 0.05
	_ev._mise.allure = 0.05
	await _images(60)
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.personnage.definir_niveau(14)
	await _images(200)
	_la_vie_ne_depend_que_du_niveau()
	await _le_combat(1)
	await _la_suite()
	await _le_combat(2, 30)
	_les_autres_cartes()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _la_vie_ne_depend_que_du_niveau() -> void:
	print("\n-- La vie du final --")
	_verifier(VieSelonNiveau.vie_du_final(_corps, "cethiel") == 170200 and VieSelonNiveau.vie_du_final(_corps, "dragon_ile") == 138000,
		"niveau 14 : Cethiel 170 200, dragon vert 138 000")
	for style in ["guerrier legendaire", "elfe epique", "mage commun"]:
		current_scene.get_node("CommandesStyles").style(PackedStringArray(style.split(" ")))
		_verifier(VieSelonNiveau.vie_du_final(_corps, "cethiel") == 170200, "la même en %s" % style)
	_joueur.assaut.essai = false
	Catalogue.reglages_vagues()["vie_par_vague"] = 0.5
	_verifier(VieSelonNiveau.vie_du_final(_corps, "cethiel") == 170200, "une hausse de vague ne s'y ajoute pas")
	Catalogue.reglages_vagues()["vie_par_vague"] = 0.0
	_verifier(VieSelonNiveau.part_relevee(1) == 0.6 and VieSelonNiveau.part_relevee(2) == 0.4 and VieSelonNiveau.part_relevee(7) == 0.4, "relevé à 60, puis 40 %")


func _au_bord_du_lac() -> bool:
	var centre := Vector2(100, -105)
	for degres in [0, 20, -20, 40, -40, 60, -60, 80, -80, 110, -110]:
		var p: Vector2 = centre + (Vector2.ZERO - centre).normalized().rotated(deg_to_rad(degres)) * 65.0
		var sol := _corps.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 8.0, p.y), Vector3(p.x, -12.0, p.y)))
		if sol.is_empty():
			continue
		_corps.global_position = sol["position"] + Vector3.UP * 0.2
		var vers := Vector3(100.0 - _corps.global_position.x, 0.0, -105.0 - _corps.global_position.z).normalized()
		_corps.camera_rig.tourner(angle_difference(_corps.camera_rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)
		await _images(12)
		if _ev._mise.place(_corps.global_position, centre, 25.0) != null:
			return true
	return false


func _le_combat(fois: int, numero := 10) -> void:
	print("\n-- Le combat du lac, vague %d --" % numero)
	_joueur.assaut.prochaine = numero
	_joueur.quetes.accepter("quete_vagues")
	await _images(20)
	_verifier(_vagues.numero == numero and _ev.est_la_manche() and _vagues.ennemis_vivants().is_empty() and not _vagues._barre.visible,
		"vague %d : aucune foule, l'évènement du lac commence" % numero)
	_verifier(_suite() == "Va au lac, au nord du château", _suite())
	_verifier(await _au_bord_du_lac(), "au bord du lac")
	_verifier(await _attendre(func() -> bool: return int(_ev.memoire.etat.get("etape", 0)) == 2 and not _ev._en_cours), "le sorcier est passé")
	var combat: Node = _vagues._dragon_vert(_ev)
	await _images(30)
	var pleine: int = VieSelonNiveau.vie_du_final(_corps, "cethiel")
	var attendue := roundi(_joueur.personnage.degats_au_niveau(74000) * (3.5 if numero == 30 else 1.0))
	_verifier(absi(pleine - attendue) <= 3 and is_equal_approx(_ev._corps_du_boss().force, 1.3 if numero == 30 else 1.0),
		"Cethiel : %d points de vie, frappe %.1f fois" % [pleine, _ev._corps_du_boss().force])
	_verifier(combat.cible.personnage.obtenir_pv_max() == VieSelonNiveau.vie_du_final(_corps, "dragon_ile"), "dragon vert : %d points de vie" % combat.cible.personnage.obtenir_pv_max())
	var boss: Node3D = _ev._corps_du_boss()
	await _attendre(func() -> bool: return boss.est_vivant() and boss.phase != boss.Phase.RELEVE, 600)
	_verifier(boss.pv_max == pleine and boss.personnage.obtenir_pv() == pleine, "Cethiel : %d points de vie" % boss.pv_max)
	_verifier(_suite() == "Bats Cethiel", _suite())
	for i in 40:
		boss.subir_degats(pleine)
		await _images(6)
		if not boss.est_vivant():
			break
	_verifier(await _attendre(func() -> bool: return _ev.memoire.etat.get("phase") == "montee"), "il tombe")
	_verifier(_suite() == "Monte au sommet des îles : le dragon vert s'y posera", _suite())
	_verifier(not boss.butin.is_empty() and boss.is_visible_in_tree(), "son butin se prend tout de suite %s" % boss.butin)
	var iles: Node3D = _ev._acteur("iles")
	await _attendre(func() -> bool: return iles.presentes)
	var sommet: Vector3 = iles.to_global(iles.centre(iles.positions.size() - 1))
	_corps.global_position = sommet + Vector3(12.0, 0.2, 0.0)
	_verifier(await _attendre(func() -> bool: return combat.cible.touchable, 400), "le dragon vert se pose au sommet")
	_verifier(_suite() == "Frappe le dragon vert, au sommet des îles", _suite())
	await _images(300)
	_verifier(not boss.est_vivant() and int(_ev.memoire.etat.get("releves", 0)) == 0, "Cethiel ne se relève pas")
	var dragon: Node3D = combat.cible
	dragon.subir_degats(dragon.personnage.obtenir_pv_max())
	_verifier(await _attendre(func() -> bool: return not _vagues.en_cours()), "le dragon vert mort, la vague %d est repoussée" % numero)
	_verifier(_joueur.assaut.cethiel_battu == fois and int(root.get_node("Sauvegarde").compte["cethiel_battu"]["total"]) == fois
		and int(root.get_node("Sauvegarde").compte["cethiel_battu"]["premiere"]["niveau"]) >= 14, "la victoire laisse sa trace (%d)" % fois)
	_verifier("Cethiel" in _vagues._sous_titre.text, "un message court : « %s »" % _vagues._sous_titre.text)
	await _images(240)
	_verifier(_vagues._ecran == null and _vagues._bilan.is_empty() and not paused, "aucun écran de fin")
	_verifier(_joueur.assaut.prochaine == numero + 1 and not _joueur.assaut.gagnee and _joueur.personnage.obtenir_niveau() >= 14,
		"la partie continue : vague %d, niveau %d" % [_joueur.assaut.prochaine, _joueur.personnage.obtenir_niveau()])
	_verifier(not _ev._acteur("boss").visible and get_nodes_in_group("ennemis").any(func(e: Node) -> bool: return e.get_parent().name.begins_with("CorpsBoss")),
		"le lac est calme, le corps de Cethiel attend d'être fouillé")
	_verifier(is_instance_valid(dragon) and not dragon.butin.is_empty() and dragon.global_position.distance_to(sommet) < 3.0 and iles.is_visible_in_tree(),
		"le corps du dragon vert aussi, resté sur son île avec sa récompense (%s)" % (dragon.global_position - sommet))
	_verifier(_joueur.quetes.situation("quete_vagues") == "a_rendre", "Luthien attend : « %s »" % _vagues.phrase_pour("a_rendre"))


func _la_suite() -> void:
	print("\n-- Après Cethiel --")
	_joueur.quetes.rendre("quete_vagues", _joueur.personnage, _joueur.inventaire)
	await _images(60)
	_joueur.quetes.accepter("quete_vagues")
	_verifier(await _attendre(func() -> bool: return _vagues._total > 0 and not _vagues.ennemis_vivants().is_empty(), 600)
		and _vagues.numero == 11 and _vagues._total == 159 and not _ev.est_la_manche(), "vague 11 : %d squelettes, plus de Cethiel" % _vagues._total)
	_verifier(_joueur.personnage.obtenir_niveau() >= 14 and _vagues._barre.visible, "le héros garde son niveau, le château sa barre")
	_vagues.commande(PackedStringArray(["30"]))
	await _images(60)
	_verifier(_vagues.numero == 30 and _ev.est_la_manche() and _vagues.ennemis_vivants().is_empty(), "vague 30 : Cethiel revient")
	_joueur.assaut.prochaine = 30
	var dite: String = _vagues.phrase_pour("a_donner")
	_verifier("Cethiel" in dite and not "ardien" in dite, "Luthien annonce celui qui vient : « %s »" % dite)
	_vagues.commande(PackedStringArray(["stop"]))
	await _images(30)
	_joueur.assaut.essai = false


func _les_autres_cartes() -> void:
	print("\n-- Les autres cartes --")
	Catalogue.forcer_systeme("assauts", false)
	_verifier(VieSelonNiveau.vie_du_final(_corps, "cethiel") == 0 and VieSelonNiveau.vie_du_final(_corps, "dragon_ile") == 0, "système éteint : le calcul d'avant")
	Catalogue.forcer_systeme("assauts", true)
