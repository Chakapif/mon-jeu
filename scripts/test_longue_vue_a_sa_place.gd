extends "res://scripts/test_cadeaux_de_depart.gd"
## =============================================================================
## test_longue_vue_a_sa_place.gd — Son emplacement, sa touche, et les parties d'avant
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_a_sa_place.gd
## Chaque relecture ferme le jeu et le rouvre : tout repasse par le fichier.
## Le vol, la visée et le zoom : test_longue_vue.gd.

const Immortel := preload("res://scripts/immortel.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const VUE := "longue_vue"
const RECUS := ["arbalete", "arc", HACHE, PIOCHE, VUE, "cuirasse", "cape_elfe", "robe_magicien"]


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_place.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	await _tester_partie_neuve()
	await _tester_la_touche()
	await _tester_lacher()
	await _tester_changer_de_carte()
	await _tester_mortel()
	await _tester_partie_d_avant()
	await _tester_version_d_avant()
	await _tester_les_autres_cartes()
	Immortel.voulu = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _perso() -> Personnage:
	return _joueur.personnage


func _porte(emplacement: String) -> String:
	return _perso().equipement.obtenir(emplacement)


func _combien() -> int:
	return _joueur.inventaire.compter(VUE) + int(_porte(VUE) == VUE) + int(_porte("arme") == VUE)


func _signe() -> String:
	var signe: Label = _scene.get_node("Hud/Racine/ZoneVitales").get_node_or_null("SigneImmortel")
	return signe.text if signe != null and not signe.is_queued_for_deletion() else ""


func _touche_v(appuyee: bool) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_V
	touche.keycode = KEY_V
	touche.pressed = appuyee
	Input.parse_input_event(touche)
	await _images()
	await _images()


func _partie(sac: Dictionary, equipement := {}) -> Dictionary:
	var lue := _ancienne(sac, equipement)
	lue["partie"]["joueur"]["cadeaux"] = RECUS.duplicate()
	return lue


func _tester_partie_neuve() -> void:
	print("\n-- Une partie neuve --")
	await _rouvrir({"version": 5, "compte": {}})
	_verifier(_joueur.inventaire.compter(VUE) == 1 and _porte(VUE) == "", "elle est dans le sac, pas à sa place")

	_joueur.inventaire.ajouter("epee")
	_joueur.equiper("arme", "epee")
	var arme := _porte("arme")
	_hud.objet_utilise.emit(VUE)
	await _images()
	_verifier(_porte(VUE) == VUE and _porte("arme") == arme and _joueur.longue_vue_en_main, "clic droit dans le sac : à sa place et en main, l'arme ne bouge pas (%s)" % arme)
	_joueur.tenir_la_longue_vue(false)
	_hud.bouton_profil.pressed.emit()
	await _images()
	var ligne: Node = _hud.panneau_equipement.find_child(VUE, true, false)
	_verifier(ligne != null and ligne.get_child(0).texture != null
		and "V :" in ligne.get_child(0).tooltip_text, "le profil la montre, sa bulle dit sa touche")
	_verifier(_hud.panneau_profil.get_global_rect().encloses(_hud.panneau_equipement.get_global_rect()), "tout tient dans le profil")
	_hud._fermer_tous_les_panneaux()


func _tester_la_touche() -> void:
	print("\n-- La touche --")
	var combat: Node = _scene.get_node("Player/CombatJoueur")
	await _touche_v(true)
	await _touche_v(false)
	_verifier(_joueur.longue_vue_en_main and combat.longue_vue_en_main and _porte("arme") != "", "V : en main, relâchée ou non, l'arme reste équipée")
	await _touche_v(true)
	await _touche_v(false)
	_verifier(not _joueur.longue_vue_en_main and not combat.longue_vue_en_main, "V de nouveau : l'arme revient")
	_joueur.desequiper(VUE)
	await _touche_v(true)
	await _touche_v(false)
	_verifier(_porte(VUE) == VUE and _joueur.longue_vue_en_main, "au fond du sac : V la met à sa place et en main")
	_joueur.desequiper(VUE)
	_hud.objet_utilise.emit(VUE)  # sa case de la barre d'objets
	await _images()
	_verifier(_porte(VUE) == VUE and _joueur.longue_vue_en_main, "sa case de la barre, elle au sac : en main du premier appui")
	_hud.objet_utilise.emit(VUE)
	await _images()
	_verifier(_porte(VUE) == VUE and not _joueur.longue_vue_en_main, "la case de nouveau : rangée, toujours à sa place")
	_hud.objet_retire.emit(VUE)  # un clic sur elle dans le profil
	_verifier(_porte(VUE) == VUE and _joueur.longue_vue_en_main, "un clic dans le profil : en main, elle ne retourne pas au sac")
	_hud.objet_retire.emit(VUE)
	_verifier(_porte(VUE) == VUE and not _joueur.longue_vue_en_main, "un autre la range")
	# Dans le chat ouvert, aucune action n'a plus de touche.
	var dite: String = load("res://scripts/longue_vue.gd").touche()
	var terminal := get_first_node_in_group("terminal")
	terminal.ouvrir()
	_verifier(InputMap.action_get_events(VUE).is_empty() and load("res://scripts/longue_vue.gd").touche() == dite, "chat ouvert : la touche affichée est la même (%s)" % dite)
	terminal._prendre_la_longue_vue([])
	terminal.fermer()
	await _images()
	_verifier(_joueur.longue_vue_en_main, "/longue_vue, tapé dans le chat, la prend en main")
	_joueur.tenir_la_longue_vue(false)


# La carte qui s'ouvre protège le héros cinq secondes (retour_sur.gd), longue-vue ou pas.
func _lever_la_protection() -> void:
	RetourSur.de(_scene).lever("test : le combat commence")
	await _images()
	_verifier(not _perso().repit and not _perso().protege and not _perso().invulnerable, "la protection de l'arrivée est levée")


## Le même coup à chaque fois. Renvoie la vie perdue.
func _frapper() -> int:
	_perso().restaurer_tout()
	var avant := _perso().obtenir_pv()
	_scene.get_node("Player/CombatJoueur").recevoir_degats(50, true)
	var pris := avant - _perso().obtenir_pv()
	await _images()
	return pris


func _tester_lacher() -> void:
	print("\n-- Lâcher --")
	await _lever_la_protection()
	_joueur.tenir_la_longue_vue(true)
	_perso().modifier_pv(-5)
	await _images()
	_verifier(_joueur.longue_vue_en_main and _porte(VUE) == VUE, "un coup reçu : la divine reste en main")
	_perso().modifier_pv(3)
	_verifier(_joueur.longue_vue_en_main, "un soin ne la fait pas lâcher")
	var gestes: RefCounted = load("res://scripts/gestes_longue_vue.gd").new(self, _verifier)
	_scene.get_node("Player/CombatJoueur").lancer("coup_puissant")
	await _images()
	_verifier(not _joueur.longue_vue_en_main and gestes.il_est_dit("Tu attaques"), "une attaque la range, et le chat le dit")
	_joueur.tenir_la_longue_vue(true)
	_joueur.desequiper(VUE)
	await _images()
	_verifier(not _joueur.longue_vue_en_main and _joueur.inventaire.possede(VUE), "enlevée : elle n'est plus en main")
	_joueur.equiper(VUE, VUE)


## Le grand siège a sa propre partie, donc son sac et sa barre : au retour, la longue-vue y était
## au fond du sac, et rien ne marchait plus. Allumée, elle le reste, dans les deux sens.
func _tester_changer_de_carte() -> void:
	print("\n-- D'une carte à l'autre --")
	for carte: String in ["grand_siege", "essai"]:
		_joueur.poser_dans_barre(4, VUE)
		_joueur.prendre_la_longue_vue()
		await _rouvrir(_partie({VUE: 1, "epee:rare:20": 1}), carte)
		await _images()
		_verifier(_combien() == 1 and _porte(VUE) == VUE and _joueur.longue_vue_en_main and _joueur.barre_objets[4] == VUE,
			"%s, partie où elle était au sac : en main, et dans sa case" % Cartes.CARTES[carte]["nom"])
	await _lever_la_protection()
	var vol: Node = _scene.get_node("Player/VolMJ")
	for i in 240:
		if _scene.get_node("Player").is_on_floor():
			break
		await physics_frame
	await _espace(true)
	for i in 90:
		if vol.actif():
			break
		await physics_frame
	_verifier(vol.actif(), "de retour, Espace maintenu : il s'envole")
	await _espace(false)
	vol.eteindre()
	_joueur.tenir_la_longue_vue(false)
	await _rouvrir(_partie({VUE: 1}), "essai")
	_verifier(not _joueur.longue_vue_en_main and _porte(VUE) == "", "rangée avant de partir : elle le reste")
	_joueur.equiper(VUE, VUE)
	await _lever_la_protection()


func _espace(appuyee: bool) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_SPACE
	touche.keycode = KEY_SPACE
	touche.pressed = appuyee
	Input.parse_input_event(touche)
	await _images()


## À sa place ou en main, elle ne protège de rien. /immortel marche seul, comme sans elle.
func _tester_mortel() -> void:
	print("\n-- Elle ne protège pas --")
	_joueur.desequiper(VUE)
	await _images()
	var sans := await _frapper()
	_verifier(_porte(VUE) == "" and sans > 0, "témoin sans longue-vue : le coup prend %d points de vie" % sans)
	_joueur.equiper(VUE, VUE)
	for en_main: bool in [false, true]:
		_joueur.tenir_la_longue_vue(en_main)
		await _images()
		_verifier(_porte(VUE) == VUE and _joueur.longue_vue_en_main == en_main and not _perso().immortel and _signe() == "", "témoin : %s, aucun signe" % ("en main" if en_main else "à sa place"))
		var pris := await _frapper()
		_verifier(pris == sans, "%s : le même coup prend %d points de vie" % ["en main" if en_main else "à sa place", pris])
	_perso().modifier_pv(-100000)
	_verifier(_perso().obtenir_pv() == 0, "un coup mortel le tue, longue-vue à sa place")
	await _rouvrir(_partie({VUE: 1, "epee:rare:20": 1}))
	_joueur.equiper(VUE, VUE)
	await _lever_la_protection()
	Immortel.executer(self)
	await _images()
	_verifier(_perso().immortel and _signe() == "Immortel", "/immortel l'allume : « %s »" % _signe())
	_joueur.desequiper(VUE)
	_joueur.equiper(VUE, VUE)
	await _images()
	_verifier(_perso().immortel, "enlever et remettre la longue-vue n'y change rien")
	_perso().modifier_pv(-100000)
	_verifier(_perso().obtenir_pv() == 1, "un coup mortel : la vie s'arrête à 1")
	Immortel.executer(self)
	await _images()
	_verifier(not _perso().immortel and _signe() == "", "/immortel l'éteint, longue-vue à sa place")
	_perso().restaurer_tout()


## Elle tenait la place de l'arme, et l'arme attendait dans un sac plein.
func _tester_partie_d_avant() -> void:
	print("\n-- Une partie d'avant --")
	var places := int(Catalogue.reglages_butin()["cases_sac"])
	var avant := _partie({"epee:rare:20": 1, "dague": places - 1}, {"arme": VUE})
	avant["partie"]["joueur"]["personnage"]["arme_rangee"] = "epee:rare:20"
	await _rouvrir(avant)
	_verifier(_joueur.inventaire.compter("dague") == places - 1 and not _joueur.inventaire.possede(_ici("epee:rare:20")) and _porte("arme") == _ici("epee:rare:20") and _porte(VUE) == VUE,
		"sac plein : l'arme d'avant est en main, elle est à sa place, rien d'autre n'a bougé (%s)" % _voir(_joueur.inventaire))
	await create_timer(1.6).timeout
	var dit := func() -> Array: return get_first_node_in_group("terminal").find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return "sa place à elle" in l.text)
	_verifier(dit.call().size() == 1, "un message le dit")
	await _rouvrir()
	await create_timer(1.6).timeout
	_verifier(_combien() == 1 and _porte("arme") == _ici("epee:rare:20") and dit.call().is_empty(), "rouverte : pareil, sans message")
	avant = _partie({"dague": 2}, {"arme": VUE})
	avant["partie"]["joueur"]["personnage"]["arme_rangee"] = "epee:rare:20"  # vendue depuis
	await _rouvrir(avant)
	_verifier(_porte("arme") == "" and _porte(VUE) == VUE and _joueur.inventaire.compter("dague") == 2, "l'arme d'avant n'est plus là : mains vides, rien d'inventé")


## Une version sans cet emplacement ignore ce qu'elle ne connaît pas : la longue-vue doit
## être écrite là où elle la lira, dans le sac.
func _tester_version_d_avant() -> void:
	print("\n-- Relue par une version d'avant --")
	await _rouvrir(_partie({VUE: 1, "epee:rare:20": 1}))
	_joueur.equiper("arme", _ici("epee:rare:20"))
	_joueur.equiper(VUE, VUE)
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var ecrite := _lire()
	var lu: Dictionary = ecrite["partie"]["joueur"]
	_verifier(lu["inventaire"].get(VUE) == 1.0 and not lu["personnage"]["equipement"].has(VUE) and lu["personnage"]["equipement"]["arme"] == _ici("epee:rare:20"),
		"le fichier la garde dans le sac, l'épée à l'arme : cette version la trouve")
	lu.erase("longue_vue_a_sa_place")  # ce qu'elle réécrit
	await _rouvrir(ecrite)
	_verifier(_combien() == 1 and _joueur.inventaire.possede(VUE) and _porte("arme") == _ici("epee:rare:20"), "revenue ici : une seule, dans le sac")
	lu["personnage"]["equipement"]["arme"] = VUE
	lu["personnage"]["arme_rangee"] = "epee:rare:20"
	lu["inventaire"] = {"epee:rare:20": 1.0}
	await _rouvrir(ecrite)
	_verifier(_combien() == 1 and _porte(VUE) == VUE and _porte("arme") == _ici("epee:rare:20"), "tenue là-bas à la place de l'arme : chacune retrouve la sienne")


func _tester_les_autres_cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- %s : rien ne change --" % Cartes.CARTES[carte]["nom"])
		var partie := _partie({VUE: 1, "epee:rare": 1})
		partie["partie"]["joueur"]["longue_vue_a_sa_place"] = true
		await _rouvrir(partie, carte)
		_verifier(Catalogue.lister_emplacements_a_part().is_empty() and _joueur.inventaire.compter(VUE) == 1 and not _joueur.equiper(VUE, VUE),
			"pas d'emplacement, elle reste dans le sac")
