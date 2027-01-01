extends SceneTree
## =============================================================================
## test_nourriture.gd — Manger remonte la vie ; un coup ou un pas l'arrête ; le sac le garde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_nourriture.gd
## Carte d'essai, comme en jeu : la partie s'écrit dans un fichier à part, la carte se
## quitte et se rouvre. Un pilote mange depuis la barre d'objets : une portion entière,
## une interrompue par un coup, une par un mouvement ; puis les refus, une portion posée
## ramassée, et ce qui reste après avoir quitté et relancé.

const Cartes := preload("res://scripts/cartes.gd")
const Repas := preload("res://scripts/nourriture/repas.gd")
const Provisions := preload("res://scripts/nourriture/provisions.gd")
const PARTIE := "user://test_nourriture.json"
const ENNEMI := "res://scenes/ennemi.tscn"
const PLACE := Vector2(40.0, 140.0)

var _nb := 0
var _echecs := 0
var _auto: Node
var _joueur: Node
var _perso: Personnage
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * Engine.physics_ticks_per_second))


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _repas() -> Node:
	return get_first_node_in_group(Repas.GROUPE)


func _journal(texte: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.contains("[repas] ") and l.contains(texte))


func _derniere(texte: String) -> String:
	var lues := _lignes.filter(func(l: String) -> bool: return l.contains("[repas] ") and l.contains(texte))
	return lues.back() if not lues.is_empty() else "(aucune)"


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_nourriture"):
			DirAccess.remove_absolute("user://" + fichier)


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 5:
			break
	await _images(60)


func _ouvrir() -> void:
	await _aller(Cartes.ACCUEIL)
	await _aller(Cartes.CARTES["essai"]["scene"])
	var bulle := current_scene.get_node_or_null("BulleEnnemis")
	if bulle != null:
		bulle.process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	await _images(3)
	_perso = _joueur.personnage


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_nourriture_manches.cfg"
	_auto._autre_chemin = PARTIE
	_auto._automatique = true
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	_tester_les_cartes()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	await _ouvrir()
	_verifier(_repas() != null, "le repas est là, sur la carte d'essai")
	if _repas() == null:
		_finir()
		return
	_perso.definir_niveau(20)
	_perso.restaurer_tout()
	_tester_les_objets()
	_joueur.inventaire.ajouter("pain", 6)
	_joueur.poser_dans_barre(0, "pain")
	await _aller_au_calme()
	await _tester_refus()
	await _tester_un_repas_entier()
	await _tester_un_coup()
	await _tester_un_pas()
	await _tester_un_ennemi()
	await _tester_une_portion_posee()
	await _tester_le_loup()
	await _tester_quitter_et_relancer()
	_finir()


func _finir() -> void:
	_auto.actif = false
	_nettoyer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_les_cartes() -> void:
	print("\n-- Où c'est allumé --")
	for carte: String in Cartes.CARTES:
		var reglages: String = Cartes.CARTES[carte]["reglages"]
		Catalogue.choisir_reglages(reglages)
		# Le grand siège est un combat : pas de repas (mondes/grand_siege/systemes.json).
		# Réservé à la carte d'essai et à ses mondes ; jeanzantest garde ses propres systèmes.
		var allume := reglages == "essai" or reglages.begins_with("essai+mondes/") and not reglages.ends_with("grand_siege")
		_verifier(Catalogue.systeme_actif(Repas.SYSTEME) == allume, "%s : %s" % [carte, "allumé" if allume else "éteint"])


func _tester_les_objets() -> void:
	print("\n-- Les cinq portions --")
	for cle: String in ["pain", "viande_sechee", "fromage", "poisson_fume", "ragout"]:
		var objet := Catalogue.obtenir_objet(cle)
		_verifier(Repas.est_de_la_nourriture(cle) and int(objet["pile_max"]) > 1 and ResourceLoader.exists(objet["icone"])
			and ResourceLoader.exists(objet["modele"]), "%s : de la nourriture, en pile, icône et modèle" % objet.get("nom", cle))
	var vendus: Array = Catalogue.reglages_marchand()["stock"].filter(func(l: Dictionary) -> bool:
		return Repas.est_de_la_nourriture(str(l.get("objet", ""))))
	_verifier(vendus.size() == 5 and vendus.all(func(l: Dictionary) -> bool: return l["toujours"] and l["quantite"][0] == l["quantite"][1]),
		"le marchand en vend toujours, en nombre fixe (%d sortes)" % vendus.size())


# Sur un sol plat, loin de tout, et plus en combat.
func _aller_au_calme() -> void:
	var touche := _heros().get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(PLACE.x, 200.0, PLACE.y), Vector3(PLACE.x, -30.0, PLACE.y), 1))
	_heros().global_position = touche.get("position", Vector3(PLACE.x, 2.0, PLACE.y)) + Vector3.UP * 0.1
	_heros().velocity = Vector3.ZERO
	await _images(30)


func _affamer() -> void:
	_perso.definir_pv(maxi(_perso.obtenir_pv_max() / 20, 1))
	_perso.definir_mana(0)
	current_scene.get_node("Player/Regeneration")._temps_calme = 100.0
	await _images(3)


func _utiliser_la_barre() -> void:
	var barre := root.find_child("BarreObjets", true, false)
	barre.utiliser(0)
	await _images(3)


func _tester_refus() -> void:
	print("\n-- Refusé en combat, et vie pleine --")
	_perso.restaurer_tout()
	await _utiliser_la_barre()
	_verifier(_repas().etat == Repas.Etat.LIBRE and _journal("refusé : pain, ta vie et ta mana sont déjà pleines"), "vie et mana pleines : refusé, le journal le dit")
	print("\n-- Vie pleine, mana vide : on mange pour la mana --")
	_perso.definir_mana(0)
	current_scene.get_node("Player/Regeneration")._temps_calme = 100.0
	await _utiliser_la_barre()
	_verifier(_repas().etat == Repas.Etat.ASSIS, "il s'assoit pour manger")
	await _secondes(2.2)
	var mana := float(_perso.obtenir_mana()) / _perso.obtenir_mana_max()
	_verifier(mana >= 0.1 and _perso.obtenir_pv() == _perso.obtenir_pv_max(), "la mana remonte (%.2f), la vie reste pleine" % mana)
	Input.action_press("avancer")
	await _images(4)
	Input.action_release("avancer")
	await _images(30)
	_verifier(_repas().etat == Repas.Etat.LIBRE and _journal("arrêté par un mouvement : pain, vie %d → %d" % [_perso.obtenir_pv_max(), _perso.obtenir_pv_max()]), "un pas l'arrête, le journal dit vie et mana (%s)" % _derniere("arrêté"))
	await _aller_au_calme()
	_perso.definir_pv(_perso.obtenir_pv_max() / 2)
	_perso.modifier_pv(-5)  # un coup : la régénération compte un combat
	await _images(3)
	var avant: int = _joueur.inventaire.compter("pain")
	await _utiliser_la_barre()
	_verifier(_repas().etat == Repas.Etat.LIBRE and _heros().is_physics_processing(), "juste après un coup : il reste debout")
	_verifier(_journal("refusé : pain, impossible de manger pendant un combat"), "le journal dit pourquoi (%s)" % _derniere("refusé"))
	_verifier(_joueur.inventaire.compter("pain") == avant, "refusé : la portion reste dans le sac")
	_verifier(_message_affiche("pendant un combat"), "l'écran le dit")


func _message_affiche(texte: String) -> bool:
	var butin := current_scene.get_node("ButinJoueur")
	return butin._messages.get_children().any(func(l: Node) -> bool: return l is Label and l.text.contains(texte))


func _tester_un_repas_entier() -> void:
	print("\n-- Un repas entier, depuis la barre d'objets --")
	await _affamer()
	var pv := _perso.obtenir_pv()
	var avant: int = _joueur.inventaire.compter("pain")
	var ici := _heros().global_position
	_verifier(_perso.obtenir_mana() <= _perso.obtenir_mana_max() / 100, "la mana est presque vide au début (%d)" % _perso.obtenir_mana())
	await _utiliser_la_barre()
	var repas := _repas()
	_verifier(repas.etat == Repas.Etat.ASSIS and not _heros().is_physics_processing(), "il s'assoit")
	_verifier(_joueur.inventaire.compter("pain") == avant - 1, "la portion est prise du sac (%d → %d)" % [avant, _joueur.inventaire.compter("pain")])
	var lecteur: AnimationPlayer = _heros().get_node("AnimationPlayer")
	_verifier(lecteur.current_animation == "repas/Sit_Floor_Down", "avec un vrai geste (%s)" % lecteur.current_animation)
	await _images(10)
	_verifier(not _heros().get_node("ArbreAnimation").active, "rien ne cache ce geste")
	var main := _heros().knight.find_child("PortionEnMain", true, false) as Node3D
	_verifier(main != null and main.get_child_count() == 1, "la portion est dans sa main")
	_verifier(repas._bras != null and repas._bras.is_class("TwoBoneIK3D"), "Godot plie son bras (TwoBoneIK3D)")
	_verifier(repas._barre.visible, "la réglette se montre")
	var ecran := repas.get_viewport().get_visible_rect().size
	var milieu: Vector2 = repas._barre.get_global_rect().get_center()
	_verifier(milieu.y > ecran.y * 0.7, "jamais au milieu de l'écran : en bas (%d sur %d px)" % [milieu.y, ecran.y])
	# Une bouchée : la main va à la bouche, puis redescend.
	var squelette: Skeleton3D = _heros().knight.find_children("*", "Skeleton3D", true, false)[0]
	# La pose finale, celle que l'on voit, ne se lit qu'une fois les SkeletonModifier3D passés.
	var ecarts: Array[float] = []
	var vers_la_cible: Array[float] = []
	var lire := func() -> void:
		ecarts.append(_ecart_main_bouche(squelette))
		if is_instance_valid(repas._cible) and repas._bras.influence > 0.9:
			vers_la_cible.append((squelette.global_transform * squelette.get_bone_global_pose(squelette.find_bone("hand.r")).origin).distance_to(repas._cible.global_position))
	squelette.skeleton_updated.connect(lire)
	var plus_forte := 0.0
	for i in roundi(6.0 * Engine.physics_ticks_per_second):
		await physics_frame
		plus_forte = maxf(plus_forte, repas._bras.influence if is_instance_valid(repas._bras) else 0.0)
	squelette.skeleton_updated.disconnect(lire)
	var loin: float = ecarts.max() if not ecarts.is_empty() else 0.0
	var pres: float = ecarts.min() if not ecarts.is_empty() else 0.0
	print("BOUCHEE main-bouche de %.2f à %.2f m, force %.2f ; main-cible au plus fort : %s m" % [loin, pres, plus_forte,
		str(vers_la_cible.min()) if not vers_la_cible.is_empty() else "?"])
	_verifier(plus_forte > 0.9 and loin - pres > 0.15, "il porte la main à la bouche (de %.2f à %.2f m)" % [loin, pres])
	_verifier(lecteur.current_animation == "repas/Sit_Floor_Idle", "il reste assis (%s)" % lecteur.current_animation)
	var part := float(_perso.obtenir_pv() - pv) / _perso.obtenir_pv_max()
	var par_s := float(repas.reglages["part_par_s"])
	_verifier(par_s == 0.1 and float(repas.reglages["duree_s"]) == 10.0, "dix secondes, 10 % par seconde")
	_verifier(part > 5.4 * par_s and part < 7.4 * par_s, "après 6 secondes, %d %% par seconde (%.2f)" % [roundi(par_s * 100.0), part])
	var mana := float(_perso.obtenir_mana()) / _perso.obtenir_mana_max()
	_verifier(mana > 5.4 * par_s, "la mana remonte aussi, au moins %d %% par seconde (%.2f)" % [roundi(par_s * 100.0), mana])
	await _secondes(4.8)
	_verifier(_perso.obtenir_pv() == _perso.obtenir_pv_max() and _perso.obtenir_mana() == _perso.obtenir_mana_max(),
		"après 10 secondes, vie et mana pleines (%d sur %d, %d sur %d)" % [_perso.obtenir_pv(), _perso.obtenir_pv_max(),
		_perso.obtenir_mana(), _perso.obtenir_mana_max()])
	_verifier(repas.etat != Repas.Etat.ASSIS and not repas._barre.visible, "le repas est fini, la réglette partie")
	_verifier(_journal("fini, rassasié : pain, vie %d → %d sur %d, mana " % [pv, _perso.obtenir_pv_max(), _perso.obtenir_pv_max()]) and _journal("→ %d sur %d en " % [_perso.obtenir_mana_max(), _perso.obtenir_mana_max()]), "le journal le raconte, vie et mana (%s)" % _derniere("fini"))
	_verifier(_journal("commence : pain, vie %d sur %d, mana " % [pv, _perso.obtenir_pv_max()]) and _journal("portion(s) restante(s)"), "début, vie et portions restantes au journal")
	await _secondes(3.0)
	_verifier(repas.etat == Repas.Etat.LIBRE and _heros().is_physics_processing(), "il se relève tout seul")
	_verifier(_heros().global_position.distance_to(ici) < 0.3, "là où il était")
	await _images(30)
	_verifier(_heros().get_node("ArbreAnimation").active, "ses gestes ordinaires reviennent")
	_verifier(main == null or not is_instance_valid(main), "la portion a quitté sa main")


func _ecart_main_bouche(squelette: Skeleton3D) -> float:
	var main := squelette.global_transform * squelette.get_bone_global_pose(squelette.find_bone("hand.r")).origin
	var tete := squelette.global_transform * squelette.get_bone_global_pose(squelette.find_bone("head")).origin
	return main.distance_to(tete)


func _tester_un_coup() -> void:
	print("\n-- Un coup l'arrête --")
	await _affamer()
	var pv := _perso.obtenir_pv()
	var avant: int = _joueur.inventaire.compter("pain")
	await _utiliser_la_barre()
	await _secondes(3.2)
	var gagne := _perso.obtenir_pv() - pv
	_perso.modifier_pv(-3)
	await _images(3)
	_verifier(_repas().etat == Repas.Etat.LIBRE and _heros().is_physics_processing(), "un coup : debout aussitôt")
	_verifier(gagne > 0 and _perso.obtenir_pv() == pv + gagne - 3, "la vie déjà rendue reste (+%d)" % gagne)
	await _secondes(2.0)
	_verifier(_perso.obtenir_pv() <= pv + gagne - 3 + 1, "et rien de plus ne vient")
	_verifier(_joueur.inventaire.compter("pain") == avant - 1, "la portion est perdue")
	_verifier(_journal("arrêté par un coup : pain"), "le journal le dit (%s)" % _derniere("arrêté"))
	_verifier(_message_affiche("interrompu par un coup"), "l'écran dit pourquoi")


func _tester_un_pas() -> void:
	print("\n-- Un mouvement l'arrête --")
	await _affamer()
	var avant: int = _joueur.inventaire.compter("pain")
	await _utiliser_la_barre()
	await _secondes(2.0)
	Input.action_press("avancer")
	await _images(4)
	Input.action_release("avancer")
	await _images(3)
	_verifier(_repas().etat == Repas.Etat.LIBRE and _journal("arrêté par un mouvement : pain"), "une touche de déplacement : debout aussitôt (%s)" % _derniere("arrêté"))
	_verifier(_joueur.inventaire.compter("pain") == avant - 1, "la portion est perdue")
	_verifier(_message_affiche("interrompu par un mouvement"), "l'écran dit pourquoi")
	await _images(30)
	_verifier(_heros().get_node("ArbreAnimation").active, "ses gestes ordinaires reviennent")


func _tester_un_ennemi() -> void:
	print("\n-- Un ennemi tout près --")
	await _affamer()
	var squelette: Node3D = load(ENNEMI).instantiate()
	squelette.id_pnj = "squelette_guerrier"
	squelette.position = _heros().global_position + Vector3(6.0, 0.3, 0.0)
	current_scene.add_child(squelette)
	squelette.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(20)
	await _utiliser_la_barre()
	_verifier(_repas().etat == Repas.Etat.LIBRE and _journal("refusé : pain, un ennemi est trop près"), "à 6 m : refusé")
	squelette.free()
	await _images(3)


func _tester_une_portion_posee() -> void:
	print("\n-- Une portion posée à sa place --")
	var portions := get_nodes_in_group(&"clic_droit").filter(func(n: Node) -> bool: return n.name == "Portion_pain_du_reveil")
	_verifier(portions.size() == 1, "le pain du réveil attend à sa place")
	_verifier(_journal("portion posée : pain ×2 (pain_du_reveil)"), "le journal dit où elle est posée")
	if portions.is_empty():
		return
	var portion: Node3D = portions[0]
	_heros().global_position = portion.global_position + Vector3(1.0, 0.2, 0.0)
	await _images(10)
	var avant: int = _joueur.inventaire.compter("pain")
	_verifier(portion.a_portee() and portion.clic_droit(), "le clic est pris")
	await _images(3)
	_verifier(_joueur.inventaire.compter("pain") == avant + 2, "deux pains de plus dans le sac (%d → %d)" % [avant, _joueur.inventaire.compter("pain")])
	_verifier(not is_instance_valid(portion) or portion.is_queued_for_deletion(), "elle n'est plus par terre")
	_verifier("pain_du_reveil" in Provisions.deja_prises(_auto), "la partie s'en souvient")
	_verifier(_journal("portion ramassée : pain ×2 (pain_du_reveil)"), "le journal le dit")


func _loup() -> CharacterBody3D:
	var carte := get_first_node_in_group("loup_de_la_carte")
	return carte.loup if carte != null and is_instance_valid(carte.loup) else null


func _tester_le_loup() -> void:
	print("\n-- Le loup sauvé se nourrit --")
	var carte := get_first_node_in_group("loup_de_la_carte")
	for i in 1200:  # il attend la carte des chemins
		if carte == null or carte.loup != null:
			break
		await physics_frame
	_verifier(carte != null, "le loup de la carte est là")
	if carte == null:
		return
	await _aller_au_calme()
	carte._commande(PackedStringArray())
	await _images(30)
	var loup := _loup()
	_verifier(loup != null and loup.debout() and not loup.affame() and loup.facteur_morsure() == 1.0,
		"sauvé, il n'a pas faim : morsure ordinaire")
	if loup == null:
		return
	loup.faim_dans_s = 0.001
	await _images(5)
	_verifier(loup.facteur_morsure() == 1.0 and loup.find_child("SigneFaim", false, false) == null,
		"sans être nourri, longtemps après : comme avant, morsure ordinaire, aucun signe")
	loup.vie = 0.4
	var pains: int = _joueur.inventaire.compter("pain")
	loup.global_position = _heros().global_position + Vector3(1.5, 0.0, 0.0)
	await _images(3)
	_verifier(loup.a_portee() and loup._invite.visible and "nourrir le loup" in loup._invite.text, "l'invite dit qu'on peut le nourrir (« %s »)" % loup._invite.text)
	# F ouvre une porte à côté : le loup ne mange pas en même temps.
	var porte := GDScript.new()
	porte.source_code = "extends Node3D\nfunc a_portee() -> bool:\n\treturn true\n"
	porte.reload()
	var voisine := Node3D.new()
	voisine.set_script(porte)
	voisine.add_to_group(&"clic_droit")
	root.add_child(voisine)
	var touche := InputEventAction.new()
	touche.action = "fouiller"
	touche.pressed = true
	loup._shortcut_input(touche)
	_verifier(_joueur.inventaire.compter("pain") == pains and loup.vie == 0.4, "F près d'une porte : le loup ne mange pas")
	voisine.free()
	_verifier(loup.clic_droit(), "un clic sur le loup est pris")
	await _images(3)
	_verifier(_joueur.inventaire.compter("pain") == pains - 1, "il mange une portion du sac (%d → %d)" % [pains, _joueur.inventaire.compter("pain")])
	_verifier(loup.vie == 1.0 and loup.facteur_morsure() == 1.5 and loup.nourri_s > 590.0,
		"sa vie revient au plein, il mord plus fort (×%.1f) pendant 10 minutes" % loup.facteur_morsure())
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("[loup] nourri avec pain : vie 40 % → 100 %")), "le journal le raconte")
	_verifier(not loup.a_portee() and not loup.clic_droit(), "nourri, il ne prend plus le clic")
	await _images(20)


func _tester_quitter_et_relancer() -> void:
	print("\n-- Quitter, puis relancer --")
	_joueur.inventaire.ajouter("ragout", 3)
	var pains: int = _joueur.inventaire.compter("pain")
	var ragouts: int = _joueur.inventaire.compter("ragout")
	await _aller(Cartes.ACCUEIL)
	_verifier(FileAccess.file_exists(_auto.chemin_de("essai")), "la partie est écrite en quittant")
	await _ouvrir()
	_verifier(_joueur.inventaire.compter("pain") == pains and _joueur.inventaire.compter("ragout") == ragouts,
		"relue : %d pains et %d ragoûts, comme avant (%d et %d)" % [_joueur.inventaire.compter("pain"),
		_joueur.inventaire.compter("ragout"), pains, ragouts])
	_verifier(_joueur.barre_objets[0] == "pain", "le pain est toujours dans la barre d'objets")
	_verifier(float(_joueur.compagnon.get("nourri_s", 0.0)) > 500.0, "le loup est toujours nourri (%s s)" % str(_joueur.compagnon.get("nourri_s")))
	await _images(60)
	var revenu := get_nodes_in_group(&"clic_droit").any(func(n: Node) -> bool: return n.name == "Portion_pain_du_reveil")
	_verifier(not revenu and get_nodes_in_group(&"clic_droit").any(func(n: Node) -> bool: return n.name == "Portion_viande_de_l_oree"),
		"le pain ramassé ne revient pas, les autres portions attendent")
	_perso.definir_niveau(20)
	await _aller_au_calme()
	await _affamer()
	await _utiliser_la_barre()
	_verifier(_repas().etat == Repas.Etat.ASSIS, "après la relecture, on mange encore")
	await _secondes(1.0)
	Input.action_press("avancer")
	await _images(4)
	Input.action_release("avancer")
	await _images(3)
