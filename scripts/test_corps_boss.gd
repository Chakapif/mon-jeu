extends SceneTree
## =============================================================================
## test_corps_boss.gd — Le corps d'un boss attend d'être fouillé
## =============================================================================
## Carte d'essai, vrais acteurs : Cethiel, le dragon volant et les quatre gardiens
## laissent un butin, et leur corps reste jusqu'à la fouille, même après 200 s et
## « /vague stop ».
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_corps_boss.gd

const Butin := preload("res://scripts/butin.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const Metiers := preload("res://scripts/metiers.gd")
const FICHIER := "user://test_corps_boss.json"
const CENTRE_DU_LAC := Vector3(100.0, 0.0, -105.0)
const NIVEAU_EAU := -0.55

var _echecs := 0
var _carte: Node
var _ev: Node
var _joueur: CharacterBody3D
var _butin: Node
var _donnees: Node
var _immortel := true


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Corps des boss ===")
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	_donnees = root.get_node("Joueur")
	_carte = load("res://scenes/essai.tscn").instantiate()
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	Catalogue.forcer_systeme("corps_au_sol", false)  # sans l'attente de la fouille : test_corps_au_sol.gd
	_ev = _carte.find_child("EvenementManche", true, false)
	_ev.fichier_memoire = FICHIER
	root.add_child(_carte)
	current_scene = _carte
	Catalogue.forcer_systeme("coups_plafonnes", false)  # la règle d'origine ; plafonnés : test_dragons_un_coup.gd
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("geants_vague", false)  # au hasard : voir test_geants_vague.gd
	await _images(60)
	_joueur = get_first_node_in_group("joueur")
	_butin = _carte.find_child("ButinJoueur", true, false)
	var seuls: PackedStringArray = OS.get_cmdline_user_args()
	for partie: String in ["cethiel", "tous", "lac", "victoire", "sac", "mort", "ordinaire"]:
		if not seuls.is_empty() and not partie in seuls:
			continue
		print("--- ", partie)
		await call("_" + partie)
	DirAccess.remove_absolute(FICHIER)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Le cas signalé en jeu : Cethiel tué, on attend, on arrête les vagues.
func _cethiel() -> void:
	await _jusqu_au_combat()
	var boss := await _tuer_cethiel()
	_verifier(boss.butin.is_empty(), "le sorcier peut encore le relever : pas de butin")
	await _secondes(200.0)
	_verifier(_la(boss), "200 s après : son corps est là")
	await _commande("/vague stop")
	await _se_fouille(boss, "Cethiel, après 200 s et /vague stop")
	_verifier(not _acteur("BossDragon").is_visible_in_tree(), "le boss neuf reste en coulisses")


func _tous() -> void:
	await _jusqu_au_combat()
	var corps := {}
	var gardiens: Node3D = _acteur("IlesVolantes").get_node("Gardiens")
	var monstres: Dictionary = gardiens.reglages["monstres"].duplicate()
	var iles: Array = gardiens.barrieres.keys()
	for i in monstres.size():
		var id: String = monstres.keys()[i]
		gardiens.reglages["monstres"] = {id: monstres[id]}
		gardiens.dernier = ""
		if i >= iles.size():
			gardiens.reinitialiser()
		var ile: int = iles[i % iles.size()]
		_joueur.global_position = gardiens._iles.to_global(gardiens._iles.centre(ile)) \
				+ Vector3(0.0, 0.2, float(gardiens._iles.positions[ile].w) * 0.5)
		_verifier(await _attendre(func(): return gardiens.gardien != null and gardiens.gardien.actif), id + " : arrivé")
		if gardiens.gardien == null:
			continue
		var monstre: Node3D = gardiens.gardien
		monstre.subir_degats(100000000)
		corps[id] = monstre
		_verifier(monstre.butin.get("rarete", "") in ["peu_commun", "rare"],
				"%s : un équipement modeste sur le corps (%s)" % [id, monstre.butin])
	gardiens.reglages["monstres"] = monstres
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	var boss := await _tuer_cethiel()
	var combat: Node = get_first_node_in_group("dragon_combat")
	var dragon: Node3D = combat.cible
	_tuer_le_dragon()
	await _secondes(6.0)
	_verifier(not dragon.butin.is_empty(), "dragon volant : un butin sur le corps")
	_verifier(boss.butin.get("rarete", "") in ["rare", "epique"],
			"dragon volant mort, Cethiel ne sera plus relevé : son butin est là (%s)" % [boss.butin])
	corps["Cethiel"] = boss
	corps["dragon volant"] = dragon
	await _secondes(200.0)
	for nom: String in corps:
		_verifier(_la(corps[nom]), "%s : le corps est là 200 s après" % nom)
	await _commande("/vague stop")
	for nom: String in corps:
		await _se_fouille(corps[nom], nom)


## Un corps au milieu du lac revient au bord.
func _lac() -> void:
	await _jusqu_au_combat()
	var boss := await _tuer_cethiel()
	boss.global_position = CENTRE_DU_LAC + Vector3.DOWN * 3.0
	await _commande("/vague stop")
	await _se_fouille(boss, "Cethiel, mort dans le lac")


func _victoire() -> void:
	await _jusqu_au_combat()
	var boss := await _tuer_cethiel()
	_tuer_le_dragon()
	var dragon: Node3D = get_first_node_in_group("dragon_combat").cible
	await _images(60)  # il tombe encore
	_ev._sur_atterrissage()
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 1500), "victoire")
	get_first_node_in_group("vagues").lancer(11)
	await _secondes(6.0)
	await _se_fouille(boss, "Cethiel, vague 11 commencée")
	await _se_fouille(dragon, "dragon volant, vague 11 commencée en pleine chute")
	await _commande("/vague stop")


## Sac plein : l'objet reste sur le corps, et le corps reste là.
func _sac() -> void:
	await _jusqu_au_combat()
	var boss := await _tuer_cethiel()
	await _commande("/vague stop")
	if not _la(boss):
		_verifier(false, "sac plein : le corps est là")
		return
	var sac: Inventaire = _donnees.inventaire
	var pleines := int(Catalogue.reglages_butin()["cases_sac"]) - sac.places_prises()
	sac.ajouter("dague", pleines)
	_approcher(boss)
	await _images(5)
	_verifier(not _butin.fouiller(boss) and not boss.butin.is_empty(), "sac plein : l'objet reste sur le corps")
	await _secondes(30.0)
	_verifier(_la(boss), "sac plein : le corps attend")
	sac.retirer("dague", pleines)
	await _se_fouille(boss, "une fois le sac vidé, Cethiel")


## La mort du joueur oublie l'évènement : aucune récompense.
func _mort() -> void:
	await _jusqu_au_combat()
	var boss := await _tuer_cethiel()
	var pieces: int = _donnees.inventaire.pieces
	_immortel = false
	_donnees.personnage.invulnerable = false
	_donnees.personnage.modifier_pv(-1000000)
	var retour: Node = _joueur.get_node("RetourAuSpawn")
	await _attendre(func(): return not retour.en_cours())
	await _images(60)
	_immortel = true
	_verifier(not _la(boss) and _donnees.inventaire.pieces <= pieces, "mort du joueur : ni corps ni récompense")


## Un squelette de vague : comme avant.
func _ordinaire() -> void:
	await _commande("/vague 1")
	var vagues := get_first_node_in_group("vagues")
	_verifier(await _attendre(func(): return not vagues.ennemis_vivants().is_empty(), 1800), "un squelette arrive")
	var squelette: Node3D = vagues.ennemis_vivants()[0]
	squelette.subir_degats(100000)
	await _images(5)
	_verifier(squelette.butin.is_empty() or is_equal_approx(squelette.duree_cadavre,
			float(Catalogue.reglages_butin()["duree_cadavre_butin"])), "squelette : même durée qu'avant")
	await _commande("/vague stop")
	_verifier(not _la(squelette), "squelette : /vague stop le retire toujours")


# --- Outils -------------------------------------------------------------------

func _jusqu_au_combat() -> void:
	_donnees.gains_fixes.clear()  # un boss ne donne son butin qu'une fois par partie (gains_fixes.gd) : ici, il tombe cinq fois
	await _commande("/vague 10")
	_verifier(await _attendre(func(): return _ev.est_la_manche()), "la vague 10 commence")
	_ev.allure = 0.05
	_ev._mise.allure = 0.05
	var centre := Vector2(CENTRE_DU_LAC.x, CENTRE_DU_LAC.z)
	for degres in [0, 20, -20, 40, -40, 60, -60, 80, -80]:
		var p: Vector2 = centre + (-centre).normalized().rotated(deg_to_rad(degres)) * 65.0
		_joueur.global_position = _sol(Vector3(p.x, 8.0, p.y)) + Vector3.UP * 0.2
		var rig: Node3D = _joueur.camera_rig
		rig.tourner(angle_difference(rig.rotation.y, atan2(p.x - centre.x, p.y - centre.y)), 0.0, true)
		await _images(12)
		if _ev._mise.place(_joueur.global_position, centre, 25.0) != null:
			break
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 2, 4000), "la scène se joue")
	await _images(200)


func _tuer_cethiel() -> Node3D:
	var boss: Node3D = _ev._corps_du_boss()
	boss.subir_degats(100000000)
	_verifier(await _attendre(func(): return _ev.memoire.etat.get("phase") == "montee"), "Cethiel tué")
	return boss


func _tuer_le_dragon() -> void:
	var cible: Node3D = get_first_node_in_group("dragon_combat").cible
	cible.touchable = true
	cible.plancher = 0
	cible.subir_degats(100000000)


# Le corps est au sol, au sec, à portée d'un endroit où l'on va à pied ; il se
# voit, il se fouille, puis il part.
func _se_fouille(corps: Variant, nom: String) -> void:
	await _images(90)
	if not _la(corps):
		_verifier(false, "%s : le corps a disparu, impossible à fouiller" % nom)
		return
	var ici: Vector3 = corps.global_position
	_verifier(ici.y > NIVEAU_EAU and ici.y - _sol(ici + Vector3.UP).y < 2.0, "%s : au sol et au sec %v" % [nom, ici.round()])
	var signe := corps.get_node_or_null("SigneButin") as Node3D
	_verifier(signe != null and signe.is_visible_in_tree(), "%s : le signe du butin se voit" % nom)
	var apparence: Variant = corps.get("apparence")
	var modele: Node3D = apparence if apparence != null else corps
	_verifier(modele.is_visible_in_tree() and modele.global_position.distance_to(ici) < 12.0
			and not modele.find_children("*", "MeshInstance3D", true, false).is_empty(), "%s : son corps se voit" % nom)
	_approcher(corps)
	await _images(5)
	var pris: Dictionary = corps.butin.duplicate()
	# Un mort laisse aussi ses os, et son argent, qui va dans la bourse (equarrisseur.gd, butin.gd).
	var attendu := {}
	var autres: Array = corps.autres_butins if "autres_butins" in corps else []  # le dragon volant n'en a pas
	for reste: Dictionary in [pris] + autres:
		if reste["id"] != Butin.MONNAIE:
			attendu[reste["cle"]] = attendu.get(reste["cle"], 0) + int(reste["quantite"])
	var total: int = attendu.values().reduce(func(a, b): return a + b, 0)
	var deja: int = _donnees.inventaire.compter(pris["cle"])
	var avant: int = _donnees.inventaire.vers_dictionnaire().values().reduce(func(a, b): return a + b, 0)
	var fouille: bool = _butin.fouiller(corps)
	var apres: int = _donnees.inventaire.vers_dictionnaire().values().reduce(func(a, b): return a + b, 0)
	_verifier(fouille and pris["quantite"] == 1 and _donnees.inventaire.compter(pris["cle"]) == deja + 1,
		"%s : fouillé, %s %s dans le sac" % [nom, pris.get("id"), pris.get("rarete")])
	_verifier(apres == avant + total, "%s : tout ce qu'il portait, rien de plus %s" % [nom, attendu])
	_verifier(absf(_joueur.global_position.y - ici.y) < 3.0, "%s : le héros est au même étage que le corps" % nom)
	# Un corps fouillé reste le temps de le dépecer si les métiers sont là (metiers.json).
	await _secondes(Metiers.corps_fouille_s() + 2.0)
	_verifier(not _la(corps) and (apparence == null or not is_instance_valid(apparence)
			or not apparence.is_visible_in_tree()), "%s : il part peu après la fouille" % nom)


# Au plus près du corps, là où mène un chemin à pied depuis le point de départ. Sur une île, où le
# héros s'est battu : à côté du corps, sur le même sol.
func _approcher(corps: Node3D) -> void:
	var depart: Node3D = _carte.get_node("SpawnPoint")
	var route: PackedVector3Array = load("res://scripts/navigation_ennemis.gd").pour(corps).chemin(
			depart.global_position, corps.global_position)
	var place := route[-1]
	if corps.global_position.y - place.y > 3.0:
		for i in 8:
			var ici := _sol(corps.global_position + Vector3(2.0, 2.0, 0.0).rotated(Vector3.UP, i * TAU / 8.0))
			if absf(ici.y - corps.global_position.y) < 1.0:
				place = ici
				break
	_joueur.global_position = place + Vector3.UP * 0.2
	_joueur.velocity = Vector3.ZERO


func _la(corps: Variant) -> bool:
	return is_instance_valid(corps) and not corps.is_queued_for_deletion() and corps.is_inside_tree() \
			and corps.is_visible_in_tree()


func _sol(point: Vector3) -> Vector3:
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 200.0, 1, [_joueur.get_rid()]))
	return touche.get("position", point + Vector3.DOWN * 200.0)


func _acteur(nom: String) -> Node3D:
	return _carte.get_node("Essais/" + nom)


func _commande(texte: String) -> void:
	load("res://scripts/commandes_terminal.gd").executer(texte)
	await _images(30)


func _attendre(condition: Callable, images := 900) -> bool:
	for i in images:
		if condition.call():
			return true
		await _images(1)
	return false


# Le temps du jeu passe huit fois plus vite.
func _secondes(duree: float) -> void:
	Engine.time_scale = 8.0
	await _images(int(duree * 60.0 / 8.0))
	Engine.time_scale = 1.0


func _images(nombre: int) -> void:
	for i in nombre:
		if _immortel:
			_donnees.personnage.invulnerable = true
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print(("  [OK] " if ok else "  [ECHEC] ") + texte)
	if not ok:
		_echecs += 1
