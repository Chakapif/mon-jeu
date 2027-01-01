extends SceneTree
## =============================================================================
## test_suivi_des_mondes.gd — L'objectif et le chemin du retour, dans chaque monde de l'histoire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_suivi_des_mondes.gd
## Un autre monde cache la minimap, et l'objectif était écrit dessous. Ici, dans chaque monde où
## l'histoire emmène le héros : l'objectif est à l'écran et dit vrai ; quand il n'y a plus qu'à
## rentrer, il le dit et le portail du retour a son repère, avec sa distance. Revenu, la partie
## rouverte, mort là-bas : tout redevient comme avant. Passé à la main : les étapes, le voyage et la
## victoire (leurs combats et leurs portes ont leurs essais). N'écrit que dans un fichier à lui.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const CHEMIN := "user://test_suivi_des_mondes.json"
const A_TANT := "à \\d+ m, (au|à l)"
const RENTRE := "Repasse le portail, puis va devant la porte des ruines."

var _nb := 0
var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	if not ok:
		_echecs += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _passage() -> Node:
	return PassageMonde.de(_heros())


func _d():
	return root.get_node("Histoire").deroulement


func _ecran() -> Node:
	return root.get_node("Histoire/EcranHistoire")


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


# La phrase de l'étape, telle que la dit le déroulement (sans l'endroit où est le héros).
func _consigne() -> String:
	for ligne: Dictionary in _d().lignes_du_journal():
		if ligne["etat"] == "en cours":
			return ligne["consigne"]
	return ""


func _ouvrir() -> void:
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _secondes(0.5)
	await _prete()


func _carte_ouverte() -> bool:
	return current_scene != null and _heros() != null and root.has_node("Histoire/EcranHistoire") and get_first_node_in_group("prechauffage") == null


func _prete() -> void:
	await _jusqu_a(_carte_ouverte, 60.0)
	await _secondes(2.0)
	root.get_node("Joueur").personnage.immortel = true


func _a_l_etape(numero: String, etape: String) -> void:
	root.get_node("Histoire")._commande({"numero": numero, "etape": etape})
	await _secondes(1.0)
	_verifier(_etape() == etape, "quête %s, étape « %s » (« %s »)" % [numero, etape, _etape()])


func _partir(monde: String) -> void:
	_lignes.clear()
	_verifier(_passage().partir(_heros(), monde), "il part vers %s" % monde)
	await _jusqu_a(func() -> bool: return _passage().nom == monde and not _passage()._en_route, 30.0)
	await _secondes(1.0)


func _rentrer() -> void:
	await _jusqu_a(func() -> bool: return not _passage()._en_route, 10.0)
	_passage().revenir(_heros())
	await _jusqu_a(func() -> bool: return not _passage().ailleurs() and not _passage()._en_route, 20.0)
	await _secondes(1.0)


# --- Ce que le joueur a sous les yeux --------------------------------------------

func _objectif() -> Control:
	return get_first_node_in_group("zone_minimap").get_parent().find_child("ObjectifHistoire", true, false) as Control


func _a_l_ecran() -> bool:
	var objectif := _objectif()
	return objectif != null and objectif.is_visible_in_tree() and objectif.size.y > 20.0 \
		and root.get_visible_rect().encloses(objectif.get_global_rect())


func _ecrit() -> String:
	return _ecran()._objectif_ligne.text if is_instance_valid(_ecran()._objectif_ligne) else ""


func _ou() -> String:
	return _ecran()._objectif_ou.text if is_instance_valid(_ecran()._objectif_ou) else ""


func _but() -> Variant:
	var buts := get_nodes_in_group("but_histoire").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	return (buts[0] as Node3D).global_position if buts.size() == 1 else null


# Les repères dessinés à l'écran même pour rentrer.
func _a_l_image() -> Array:
	var repere := _ecran().get_node_or_null("RepereDuRetour")
	return repere.reperes() if repere != null else []


func _il_dit(texte: String, ou: String) -> void:
	_verifier(_a_l_ecran(), "%s : l'objectif est à l'écran" % ou)
	_verifier(_ecrit() == texte, "%s : il dit « %s » (« %s »)" % [ou, texte, _ecrit()])
	var compteur := get_first_node_in_group("affiche_fps") as Control
	_verifier(_a_l_ecran() and (compteur == null or not compteur.visible or not compteur.get_global_rect().intersects(_objectif().get_global_rect())),
		"%s : sans couvrir le compteur d'images" % ou)


# Le portail du retour, et lui seul, avec sa distance, là où il est vraiment.
func _il_montre_le_portail(ou: String) -> void:
	var portail: Node3D = _passage().portail
	var but: Variant = _but()
	_verifier(but is Vector3 and but.distance_to(portail.global_position) < 0.5, "%s : le repère est sur le portail du retour (%s, portail en %s)" % [ou, but, portail.global_position])
	var loin := Vector2(portail.global_position.x - _heros().global_position.x, portail.global_position.z - _heros().global_position.z).length()
	_verifier(loin < 6.0 or RegEx.create_from_string(A_TANT).search(_ou()) != null, "%s : sa distance est écrite (« %s »)" % [ou, _ou()])
	var vus := _a_l_image()
	_verifier(loin < 6.0 or vus.size() == 1 and absf(vus[0]["metres"] - loin) <= 3.0, "%s : il se voit à l'image, à %.0f m (%s)" % [ou, loin, vus])


func _comme_avant(ou: String) -> void:
	_il_dit(_consigne(), ou)
	var zone := get_first_node_in_group("zone_minimap") as Control
	_verifier(zone.is_visible_in_tree() and _objectif().get_parent() == zone
		and _objectif().get_global_rect().position.y >= (zone.get_node("Cadre") as Control).get_global_rect().end.y,
		"%s : la minimap est là, l'objectif dessous" % ou)
	_verifier(_a_l_image().is_empty(), "%s : plus de repère du retour" % ou)


# --- L'essai ---------------------------------------------------------------------

func _lancer() -> void:
	print("=== L'objectif et le retour, dans chaque monde ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	_effacer()
	await _ouvrir()
	await _le_fjord()
	await _la_cour_de_garm()
	await _les_portes_de_la_12()
	await _la_tombe_du_livre()
	await _une_porte_reprise()
	await _mourir_la_bas()
	root.get_node("Sauvegarde").actif = false
	_effacer()
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _effacer() -> void:
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)


func _le_fjord() -> void:
	print("\n-- Le fjord gelé --")
	await _a_l_etape("8", "gnipa")
	await _partir("gnipa")
	_verifier(_etape() == "ombres", "arrivé, l'étape est faite : il faut rentrer (« %s »)" % _etape())
	_il_dit(RENTRE, "au fjord")
	_il_montre_le_portail("au fjord")
	_verifier(not (get_first_node_in_group("zone_minimap") as Control).is_visible_in_tree(), "pas de minimap de ce monde")
	# L'annonce vient après celles des étapes passées à la main.
	_verifier(await _jusqu_a(func() -> bool: return _lignes.any(func(l: String) -> bool: return "à l'écran, titre : Nouvel objectif" in l and RENTRE in l), 30.0),
		"l'annonce du milieu de l'écran le dit aussi")
	await _secondes(5.0)
	_il_dit(RENTRE, "l'annonce partie")
	_verifier(_a_l_ecran() and _objectif().modulate.a == 1.0, "l'annonce partie : il se lit en plein")
	var vus := _a_l_image()
	_verifier(not vus.is_empty() and vus[0]["dehors"] and vus[0]["place"].y + 40.0 < root.get_visible_rect().size.y - 175.0,
		"le portail dans le dos : la flèche reste au-dessus des sous-titres (%s)" % [vus])
	var portail: Node3D = _passage().portail
	_au_milieu_du_fjord()
	await _secondes(3.0)
	_verifier(_heros().global_position.distance_to(portail.global_position) > 60.0, "à pied sur la glace, loin du portail")
	_il_dit(RENTRE, "loin du portail")
	_il_montre_le_portail("loin du portail")
	_heros().global_position = portail.to_global(Vector3(0.0, 0.3, 4.0))
	await _secondes(1.0)
	_verifier(_passage().nom == "gnipa" and _a_l_image().is_empty(), "devant le portail, le repère s'efface (%s)" % [_a_l_image()])
	await _rentrer()
	_comme_avant("rentré")
	var but: Variant = _but()
	_verifier(but is Vector3 and Vector2(but.x + 152.0, but.z + 6.0).length() < 1.0, "le repère est de nouveau aux ruines (%s)" % [but])

	print("\n-- Quitter et rouvrir sa partie au fjord --")
	_heros().global_position.x += 60.0  # loin des ruines : leur nuit ne commence pas
	await _partir("gnipa")
	_il_dit(RENTRE, "retourné au fjord")
	_verifier(root.get_node("Sauvegarde")._sauvegarder_partie(), "la partie s'écrit là-bas")
	await _ouvrir()
	_verifier(_etape() == "ombres" and not _passage().ailleurs(), "rouverte sur la carte, à la même étape (« %s »)" % _etape())
	_comme_avant("partie rouverte")

	print("\n-- L'étape change pendant qu'il est au fjord --")
	await _partir("gnipa")
	_d().finir_etape("ombres")
	await _secondes(1.0)
	_verifier(_etape() != "ombres" and _consigne() != "", "une autre étape (« %s »)" % _etape())
	_il_dit("Repasse le portail. " + _consigne(), "l'objectif suit")
	_il_montre_le_portail("l'objectif suit")
	await _rentrer()
	_comme_avant("rentré à l'étape suivante")


# Sur la glace, à 80 m du portail, tourné vers lui.
func _au_milieu_du_fjord() -> void:
	var monde: Node3D = _passage().monde
	var ici := monde.to_global(Vector3(0.0, monde.terrain.hauteur(0.0, 42.0) + 0.3, 42.0))
	var la: Vector3 = _passage().portail.global_position
	OutilsJoueur.poser(_heros(), Transform3D(Basis.looking_at(Vector3(la.x - ici.x, 0.0, la.z - ici.z)), ici))


func _la_cour_de_garm() -> void:
	print("\n-- La cour de Garm --")
	await _a_l_etape("8", "garm")
	await _partir("cour_de_garm")
	_il_dit("Étrangle Garm avec sa chaîne.", "chez Garm")
	var garm: Node3D = _passage().monde.combat.garm
	_verifier(_but() is Vector3 and (_but() as Vector3).distance_to(garm.global_position) < 8.0 and _a_l_image().is_empty(),
		"chez Garm : le repère est sur lui, pas sur le portail (%s)" % [_but()])
	for n: Node in root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_signal("vaincu") and n.has_signal("recouche")):
		n.vaincu.emit()
	await _secondes(1.0)
	_verifier(_etape() == "gnipa", "Garm mort, l'étape suivante (« %s »)" % _etape())
	_il_dit("Repasse le portail, puis passe l'arche froide.", "Garm mort")
	_il_montre_le_portail("Garm mort")
	await _rentrer()
	_comme_avant("rentré de chez Garm")


func _les_portes_de_la_12() -> void:
	for cas: Array in [["sabres", "pont_des_sabres", "benkei", "Bats celui qui garde le pont."],
			["labyrinthe", "labyrinthe", "talos", "Bats ce qui garde l'autre côté."],
			["clairiere", "clairiere", "garlon", "Bats le cavalier qui garde la clairière."]]:
		print("\n-- Quête 12 : %s --" % cas[1])
		await _a_l_etape("12", cas[0])
		await _partir(cas[1])
		_il_dit(cas[3], "à l'arrivée")
		_verifier(_a_l_image().is_empty(), "à l'arrivée : le portail ne se montre pas, il reste à se battre")
		_passage().monde.liberer()  # comme le font ces combats, juste avant leur ligne
		root.get_node("Debug").noter(cas[2], "vaincu, pour l'essai")
		await _secondes(1.0)
		_il_dit("C'est fini. Reviens dans la cour.", "gagné")
		_il_montre_le_portail("gagné")
		_verifier(_ou().begins_with("au portail · "), "gagné : par où rentrer (« %s »)" % _ou())
		await _rentrer()
		_verifier(_etape() != cas[0], "rentré, l'étape est faite (« %s »)" % _etape())
		_comme_avant("rentré")


func _la_tombe_du_livre() -> void:
	print("\n-- Quête 14 : la tombe du Livre --")
	await _a_l_etape("14", "livre")
	await _partir("tombe_du_livre")
	_il_dit("Abats ce qui garde le Livre.", "à l'arrivée")
	_verifier(_a_l_image().is_empty(), "à l'arrivée : le portail ne se montre pas")
	root.get_node("Debug").noter("tombe_du_livre", "le groupe « colonnes » est vaincu, pour l'essai")
	await _secondes(1.0)
	_il_dit("Le Livre n'y est plus. Reviens dans la cour.", "gagné")
	_il_montre_le_portail("gagné")
	await _rentrer()
	_comme_avant("rentré")


# Les portes restent ouvertes après leur quête : l'étape en cours est ailleurs.
func _une_porte_reprise() -> void:
	print("\n-- Une porte reprise plus tard --")
	root.get_node("Histoire")._commande({"numero": "13"})
	await _secondes(1.0)
	await _partir("clairiere")
	_verifier(_passage().portail.verrouille, "un combat l'y retient : le portail est éteint")
	_il_dit("Finis le combat, puis repasse le portail.", "retenu")
	_verifier(_but() == null and _a_l_image().is_empty(), "retenu : un portail éteint ne se montre pas")
	_passage().monde.liberer()
	await _secondes(1.0)
	_il_dit("Repasse le portail. " + _consigne(), "le portail rouvert")
	_il_montre_le_portail("le portail rouvert")
	await _rentrer()
	_comme_avant("rentré")


func _releve() -> bool:
	return _carte_ouverte() and not _passage().ailleurs() and root.get_node("Joueur").personnage.obtenir_pv() > 0


# Sans rien perdre, il se relève sur la carte ; tout perdu, la règle de la carte d'essai, elle se rouvre.
func _mourir_la_bas() -> void:
	for tout_perdu: bool in [false, true]:
		print("\n-- Mourir au fjord, %s --" % ("tout est perdu" if tout_perdu else "sans rien perdre"))
		Catalogue.forcer_systeme("tout_perdu_a_la_mort", tout_perdu)
		await _a_l_etape("8", "gnipa")
		await _partir("gnipa")
		_il_dit(RENTRE, "avant de mourir")
		root.get_node("Joueur").personnage.immortel = false
		root.get_node("Joueur").personnage.repit = false  # rien ne le sauve cette fois
		root.get_node("Joueur").personnage.derniere_chance = Callable()
		root.get_node("Joueur").personnage.modifier_pv(-10000000)
		_verifier(root.get_node("Joueur").personnage.obtenir_pv() <= 0, "il meurt")
		_verifier(await _jusqu_a(_releve, 60.0), "il se relève sur la carte")
		await _prete()
		_comme_avant("relevé")
