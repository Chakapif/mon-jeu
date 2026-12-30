extends SceneTree
## =============================================================================
## test_attaque_1_zone.gd — L'attaque de la touche 1 en zone (outil de test)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_attaque_1_zone.gd
## Trois squelettes groupés et un quatrième à 8 m de la cible, à l'épée et à l'arc.

const Regle := preload("res://scripts/regle_degats.gd")
const PLAINE := Vector3(30, 0, -20)
const SYSTEME := "attaque_1_zone"
const PV := 100000
const TRACE := "attaque 1 en zone (test) : "

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _groupe: Array = []  # la cible, ses deux voisins, puis celui qui est loin
var _journal: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal

	print("-- Carte de jeu --")
	await _charger("", "res://scenes/main.tscn")
	_verifier(not Catalogue.systeme_actif(SYSTEME) and Regle.zone_touche_1() == 0.0, "l'outil est éteint")
	_verifier(_traces().is_empty(), "rien au journal")
	_verifier(_scene.find_child("Systeme_" + SYSTEME, true, false) == null, "pas de case dans F1")

	print("-- Carte d'essai --")
	await _charger("essai", "res://scenes/essai.tscn")
	_verifier(_traces() == ["allumée, 5.0 m"], "allumé, et écrit au journal en début de partie %s" % [_traces()])
	# F1 est rangé en onglets (#1033) : une case n'existe qu'une fois son onglet ouvert.
	var panneau := get_first_node_in_group("panneau_f1")
	panneau.basculer()
	panneau._onglets.choisir("combat")
	await _images(5)
	var coche := _scene.find_child("Systeme_" + SYSTEME, true, false) as CheckBox
	_verifier(coche != null and coche.button_pressed and coche.text == "Attaque 1 en zone (test)", "sa case est dans F1, cochée")
	panneau.basculer()
	_la_regle()
	for arme in ["epee", "arc"]:
		await _un_coup(arme, true)
		Catalogue.forcer_systeme(SYSTEME, false)
		await _un_coup(arme, false)
		Catalogue.forcer_systeme(SYSTEME, true)
		await _coup_mortel(arme)
		await _l_arme_seule(arme)
	await _un_sort("foudre")
	await _un_sort("boule_de_feu")
	await _ailleurs_que_la_touche_1()

	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.clear()
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- La règle des dégâts -------------------------------------------------------

func _la_regle() -> void:
	var boule := Catalogue.obtenir_capacite("boule_de_feu")
	_verifier(Regle.touche_1(boule) == boule, "la boule de feu garde sa zone, aussi grande")
	var petite := boule.merged({"rayon_explosion": 3.0}, true)
	_verifier(Regle.touche_1(petite)["rayon_explosion"] == 5.0 and not Regle.touche_1(petite).has(SYSTEME),
		"une explosion de 3 m passe à 5 m, sans compter deux fois")
	var bouclier := Catalogue.obtenir_capacite("blocage")
	_verifier(Regle.touche_1(bouclier) == bouclier, "le bouclier ne change pas")


# --- En jeu --------------------------------------------------------------------

# La touche 1 : trois touchés avec l'outil, la cible seule sans lui.
func _un_coup(arme: String, zone: bool) -> void:
	await _preparer(arme)
	var avant := _traces().size()
	_verifier(_combat.lancer_case(0), "%s : la touche 1 part" % arme)
	var effets := 0
	for i in 90:
		await physics_frame
		# La boule d'avant, ou les éclats qui la remplacent avec « beaux_sorts ».
		effets = maxi(effets, _scene.find_children("Explosion*", "Node3D", true, false).size()
			+ _scene.find_children("Effet_eclatement*", "Node3D", true, false).size())
	var pertes := _pertes()
	var coup := _coup(arme)
	_verifier(pertes == ([coup, coup, coup, 0] if zone else [coup, 0, 0, 0]), "%s, outil %s : pertes %s (un coup : %d)" % [
		arme, "allumé" if zone else "éteint", pertes, coup])
	_verifier(effets == (1 if zone else 0), "%s : %d effet de zone" % [arme, effets])
	var lignes := _traces().slice(avant)
	_verifier(lignes.size() == (1 if zone else 0) and (not zone or lignes[0].begins_with("5.0 m autour de squelette_guerrier#")
		and lignes[0].ends_with(", 2 en plus")), "%s : au journal %s" % [arme, lignes])


# La cible meurt du coup : ses voisins le prennent quand même. Le niveau gagné
# change la vie de tous : la perte se compte par rapport à celui qui est épargné.
# La mise à mort ne touche que sa proie (test_coups_d_adresse.gd) : ici elle se recharge,
# et c'est le coup ordinaire qui tue.
func _coup_mortel(arme: String) -> void:
	await _preparer(arme)
	for id: String in ["mise_a_mort", "mise_a_mort_pied"]:
		_combat._recharges[id] = 60.0
	_groupe[0].personnage.definir_pv(1)
	var coup := _coup(arme)
	_combat.lancer_case(0)
	await _images(90)
	var pertes := _pertes()
	var voisins := [pertes[1] - pertes[3], pertes[2] - pertes[3]]
	_verifier(not _groupe[0].est_vivant() and voisins == [coup, coup], "%s, coup mortel : voisins %s (un coup : %d)" % [
		arme, voisins, coup])


# L'attaque automatique ne frappe que la cible.
func _l_arme_seule(arme: String) -> void:
	await _preparer(arme)
	_joueur.get_node("Ciblage").attaquer(_groupe[0])
	_combat.get_node("CoupAutomatique")._attente = 0.0
	await _images(200)
	var pertes := _pertes()
	_verifier(pertes[0] > 0 and pertes.slice(1) == [0, 0, 0], "%s, l'arme frappe seule : pertes %s" % [arme, pertes])


# Un sort rangé dans la case 1 : chacun n'est blessé qu'une fois.
func _un_sort(id: String) -> void:
	await _preparer("epee")
	var sorts = root.get_node("Joueur").personnage.sorts
	var avant: String = sorts.obtenir_barre()[0]
	sorts.deplacer_dans_barre(0, id)
	_verifier(sorts.obtenir_barre()[0] == id and _combat.lancer_case(0), "%s dans la case 1 : il part" % id)
	await _images(240)
	sorts.deplacer_dans_barre(0, avant)
	var coup: int = root.get_node("Joueur").personnage.degats_de(Catalogue.obtenir_capacite(id)["degats"], _combat.bonus_degats)
	_verifier(_pertes() == [coup, coup, coup, 0], "%s : pertes %s (un coup : %d)" % [id, _pertes(), coup])


# Le même coup lancé d'une autre case reste un coup simple.
func _ailleurs_que_la_touche_1() -> void:
	await _preparer("epee")
	var place: int = root.get_node("Joueur").personnage.sorts.obtenir_barre().find("lancer_poignards")
	_verifier(place > 0 and _combat.lancer_case(place), "poignards, dans leur case")
	await _images(90)
	var pertes := _pertes()
	_verifier(pertes[0] > 0 and pertes.slice(1) == [0, 0, 0], "une autre touche ne touche que la cible : %s" % [pertes])


# --- Outils --------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	print("  [OK] " if ok else "  [ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


# Ce que l'outil a écrit au journal, sans le début commun.
func _traces() -> Array:
	return Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)).filter(
		func(l: String) -> bool: return TRACE in l).map(func(l: String) -> String: return l.get_slice(TRACE, 1))


# Ce que la touche 1 retire à un ennemi, au niveau du moment.
func _coup(arme: String) -> int:
	var fiche := Catalogue.obtenir_capacite("tir_puissant" if arme == "arc" else "coup_puissant")
	return root.get_node("Joueur").personnage.degats_de(fiche["degats"], _combat.bonus_degats)


func _pertes() -> Array:
	return _groupe.map(func(e: Node) -> int: return PV - e.personnage.obtenir_pv())


func _charger(reglages: String, chemin: String) -> void:
	if _scene != null:
		_scene.free()
	Catalogue.choisir_reglages(reglages)
	if reglages != "":
		# L'arbre de talents a sa propre barre de départ (test_arbre_talents.gd) : ici, tous les sorts.
		Catalogue.forcer_systeme("arbre_talents", false)
	root.get_node("Joueur").reinitialiser()  # la barre de sorts de cette carte
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	await _images(20)


# Le héros et son arme, la cible à 2 m devant, un voisin de chaque côté, le
# quatrième à 8 m derrière elle. Les recharges sont finies.
func _preparer(arme: String) -> void:
	for e in _groupe:
		e.free()
	_groupe.clear()
	_combat.interrompre()
	_combat._recharges.clear()
	call_group("projectiles_joueur", "queue_free")
	var joueur := root.get_node("Joueur")
	joueur.inventaire.ajouter(arme, 1)
	joueur.equiper("arme", arme)
	joueur.personnage.restaurer_tout()
	_joueur.get_node("Ciblage").choisir(null)
	_combat.get_node("CoupAutomatique").engagee = false
	_joueur.global_position = _sol(PLAINE) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _images(20)
	var devant: Vector3 = _joueur.devant()
	var cote := devant.cross(Vector3.UP).normalized()
	var cible: Vector3 = _joueur.global_position + devant * 2.0
	for lieu in [cible, cible + cote * 3.0, cible - cote * 4.0, cible + devant * 8.0]:
		var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = "squelette_guerrier"
		e.set_meta("poste_bulle", true)
		_scene.add_child(e)
		e.set_physics_process(false)
		e.global_position = _sol(lieu)
		e.personnage.definir_pv_max(PV)
		e.personnage.definir_pv(PV)
		_groupe.append(e)
	await _images(3)
	_joueur.get_node("Ciblage").choisir(_groupe[0])
	# Un coup de touche 1 engage l'attaque automatique : elle attend son tour.
	_combat.get_node("CoupAutomatique")._attente = 30.0


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(lieu.x, 60, lieu.z), Vector3(lieu.x, -30, lieu.z), 1)
	rayon.exclude = [_joueur.get_rid()]
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position
