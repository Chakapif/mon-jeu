extends SceneTree
## Entouré, le héros sort en marchant : lui et les personnages se traversent sur la
## carte d'essai (passage_libre.gd). Tout ce qui touche un corps le touche encore.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_traverser_ennemis.gd
## « -- avant » : système éteint, pour voir le héros coincé. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const Butin := preload("res://scripts/butin.gd")
const SYSTEME := "traverser_personnages"
const DALLE := Vector3(0, 300, 0)  # dans le ciel : rien d'autre ne gêne
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const CORPS_A_CORPS := ["squelette_guerrier", "squelette_hache", "squelette_bretteur",
	"squelette_hache_bouclier"]

## La carte des chemins ne connaît pas la dalle : tout droit.
class SansChemin extends Node:
	func chemin(_de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array()
	func est_prete() -> bool:
		return false

var _joueur: CharacterBody3D
var _personnage: Personnage
var _ennemis: Array[CharacterBody3D] = []
var _sans_chemin := SansChemin.new()
var _debug: Node
var _journal: Node
var _seul := 0.0  # mètres parcourus sans personne autour
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	_ouvrir_le_journal()
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	_verifier(not Catalogue.systeme_actif(SYSTEME), "système éteint")
	var sorti := await _sortir_du_cercle(0.0)
	_verifier(sorti < 1.0, "dix squelettes serrés retiennent toujours le héros : %.1f m en 1 s" % sorti)

	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	# Un gros coup étourdit le héros et fige son porteur : c'est à test_controles.gd.
	Catalogue.forcer_systeme("controles", false)
	if "avant" in OS.get_cmdline_user_args():
		Catalogue.forcer_systeme(SYSTEME, false)
	print("-- Carte d'essai --")
	await _ouvrir("essai")
	await _tester_la_sortie()
	await _tester_les_dix_autour()
	await _tester_la_chute_sur_une_tete()
	await _tester_les_coups()
	await _tester_les_autres_personnages()
	_tester_le_journal()
	_fermer_le_journal()
	await _tester_une_carte_qui_herite()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Jeanzantest reprend tous les réglages de la carte d'essai, mais son auteur veut
# qu'un groupe y piège le héros (#146).
func _tester_une_carte_qui_herite() -> void:
	print("-- Une carte qui hérite de la carte d'essai --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_verifier(not Catalogue.systeme_actif(SYSTEME), "système éteint, sans rien écrire dans ses réglages")
	var sorti := await _sortir_du_cercle(0.0)
	_verifier(sorti < 1.0, "un groupe y retient toujours le héros : %.1f m en 1 s" % sorti)
	CarteHeritiere.ranger()


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 60:
		await physics_frame
	_joueur = current_scene.get_node("Player")
	_joueur.collision_mask &= ~Calques.DOME
	_personnage.invulnerable = true
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200, 1, 200)
	sol.add_child(forme)
	sol.position = DALLE + Vector3.DOWN * 0.5
	current_scene.add_child(sol)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _tenir(touches: Array) -> void:
	for touche in TOUCHES:
		if touche in touches:
			Input.action_press(touche)
		else:
			Input.action_release(touche)


func _poser(cap := 0.0, ou := Vector3.ZERO) -> void:
	_tenir([])
	_joueur.global_position = DALLE + ou + Vector3.UP * 0.02
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = cap
	_joueur.get_node("Knight").rotation.y = cap
	_joueur.get_node("CameraPivot").rotation.y = cap + PI
	_joueur.reset_physics_interpolation()


func _faire_venir(id: String, ou: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = DALLE + ou + Vector3.UP * 0.02
	ennemi.poste = ennemi.global_position
	ennemi._navigation = _sans_chemin
	_ennemis.append(ennemi)
	return ennemi


func _renvoyer() -> void:
	for ennemi in _ennemis:
		ennemi.free()
	_ennemis.clear()
	for tir in get_nodes_in_group("projectiles_ennemis") + get_nodes_in_group("projectiles_joueur"):
		tir.free()


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Sortir -------------------------------------------------------------------

## Dix squelettes épaule contre épaule autour du héros immobile. Il marche une
## seconde tout droit : mètres parcourus.
func _sortir_du_cercle(cap: float, nombre := 10, dash := false) -> float:
	_poser(cap)
	for i in nombre:
		_faire_venir(CORPS_A_CORPS[i % 4], Vector3(0, 0, 0.9).rotated(Vector3.UP, i * TAU / nombre))
	await _images(40)
	var depart := _joueur.global_position
	if dash:
		await _images(200)  # sa recharge est finie
		_personnage.restaurer_tout()
		depart = _joueur.global_position
		_joueur.get_node("CombatJoueur").lancer("dash")
		await _images(24)
	else:
		_tenir(["avancer"])
		await _images(60)
	_tenir([])
	var parcouru := _a_plat(depart, _joueur.global_position)
	_renvoyer()
	await _images(2)
	return parcouru


func _tester_la_sortie() -> void:
	_seul = await _sortir_du_cercle(0.0, 0)
	for direction: Array in [["devant", 0.0], ["à droite", -PI / 2.0], ["derrière", PI], ["entre deux", 0.31]]:
		var sorti := await _sortir_du_cercle(direction[1])
		_verifier(sorti > _seul * 0.95, "dix squelettes serrés, il part %s : %.1f m en 1 s (%.1f m tout seul)" % [
			direction[0], sorti, _seul])
	var libre := await _sortir_du_cercle(0.0, 0, true)
	var esquive := await _sortir_du_cercle(0.0, 10, true)
	_verifier(esquive > libre * 0.95, "le dash passe aussi : %.1f m (%.1f m tout seul)" % [esquive, libre])


# --- Dix squelettes autour de lui ----------------------------------------------

## Dix squelettes qui arrivent du même côté : comment ils se placent, combien
## frappent, si l'on voit leurs gestes. [param dans_un_corps] : une fois entouré,
## le héros entre dans l'un d'eux et s'y arrête. [param graine] : celle du hasard.
func _observer(dans_un_corps: bool, graine: int) -> Dictionary:
	_poser()
	seed(graine)
	for i in 10:
		var angle := -0.6 + 1.2 * i / 9.0
		_faire_venir(CORPS_A_CORPS[i % 4], Vector3(0, 0, 8.0 + (i % 3) * 1.5).rotated(Vector3.UP, angle))
	await _images(240)
	var entree := INF
	var degage := 0
	if dans_un_corps:
		_tenir(["avancer"])
		for i in 30:
			var but := _ennemis[0].global_position  # il tourne peut-être autour du héros
			_joueur.cap = atan2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z)
			_joueur.get_node("CameraPivot").rotation.y = _joueur.cap + PI
			await _images(1)
			entree = minf(entree, _le_plus_proche())
			if _a_plat(but, _joueur.global_position) < 0.2:
				break
		_tenir([])
		while _le_plus_proche() < 0.7 and degage < 120:
			await _images(1)
			degage += 1
	var vu := {"entree": entree, "degage": degage / 60.0, "pres": INF, "voisins": INF, "regard": 0.0, "demi_tour": 0.0, "au_combat": INF,
		"coups": 0, "part": 0.0, "ensemble": 0, "sans_geste": 0, "frappeurs": {}, "trou": 0.0}
	var dates: Array[int] = []
	var maintenant := [0]
	for ennemi in _ennemis:
		ennemi.coup_donne.connect(func() -> void:
			dates.append(maintenant[0])
			vu["part"] += 100.0 * ennemi._degats_du_coup() / _personnage.obtenir_pv_max()
			vu["frappeurs"][ennemi] = true
			if not ennemi.lecteur.current_animation.ends_with(ennemi.anim_attaque):
				vu["sans_geste"] += 1)
	var avant := {}
	for image in 600:
		maintenant[0] = image
		await _images(1)
		var angles: Array[float] = []
		var au_combat := 0
		for ennemi in _ennemis:
			var vers := _joueur.global_position - ennemi.global_position
			vu["pres"] = minf(vu["pres"], Vector2(vers.x, vers.z).length())
			au_combat += int(ennemi.etat == ennemi.Etat.ATTAQUE)
			var cap: float = ennemi.modele_racine.global_rotation.y - ennemi.decalage_orientation
			vu["regard"] = maxf(vu["regard"], absf(rad_to_deg(angle_difference(cap, atan2(vers.x, vers.z)))))
			vu["demi_tour"] = maxf(vu["demi_tour"], absf(rad_to_deg(angle_difference(cap, avant.get(ennemi, cap)))))
			avant[ennemi] = cap
			angles.append(atan2(vers.x, vers.z))
			for autre in _ennemis:
				if autre != ennemi:
					vu["voisins"] = minf(vu["voisins"], _a_plat(ennemi.global_position, autre.global_position))
		vu["au_combat"] = minf(vu["au_combat"], au_combat)
		angles.sort()
		if image == 599:
			for i in angles.size():
				vu["trou"] = maxf(vu["trou"], rad_to_deg(fposmod(angles[(i + 1) % angles.size()] - angles[i], TAU)))
	vu["coups"] = dates.size()
	for i in dates.size():  # coups qui tombent en un quart de seconde
		vu["ensemble"] = maxi(vu["ensemble"], dates.filter(func(d: int) -> bool:
			return d >= dates[i] and d < dates[i] + 15).size())
	_renvoyer()
	await _images(2)
	return vu


func _le_plus_proche() -> float:
	return _ennemis.map(func(e: Node3D) -> float:
		return _a_plat(e.global_position, _joueur.global_position)).min()


func _tester_les_dix_autour() -> void:
	# Avec la graine 4, un squelette bondit et retombe à côté du héros, sans pivoter d'un coup.
	for essai: Array in [[false, 12], [true, 12], [true, 4]]:
		var dans_un_corps: bool = essai[0]
		var vu := await _observer(dans_un_corps, essai[1])
		var ou := "héros arrêté dans l'un d'eux, hasard %d" % essai[1] if dans_un_corps else "héros immobile"
		if dans_un_corps:
			_verifier(vu["entree"] < 0.4 and vu["degage"] <= 0.5,
				"entré dans un squelette (%.2f m), il le revoit devant lui en %.2f s" % [vu["entree"], vu["degage"]])
		print("       %s : le plus proche à %.2f m, deux voisins à %.2f m, plus grand trou %.0f°" % [
			ou, vu["pres"], vu["voisins"], vu["trou"]])
		print("       %s : %d sur 10 frappent, au moins %d en même temps au combat ; %.1f coups par seconde, jusqu'à %d en un quart de seconde ; %.0f %% de la vie par seconde, sans armure" % [
			ou, vu["frappeurs"].size(), vu["au_combat"], vu["coups"] / 10.0, vu["ensemble"], vu["part"] / 10.0])
		_verifier(vu["frappeurs"].size() == 10, "%s : les dix squelettes le touchent" % ou)
		_verifier(vu["pres"] > 0.7, "%s : aucun ne se tient dans lui (%.2f m)" % [ou, vu["pres"]])
		_verifier(vu["regard"] < 10.0 and vu["demi_tour"] < 20.0,
			"%s : tous lui font face (écart %.0f°, plus grand saut %.0f° par image)" % [ou, vu["regard"], vu["demi_tour"]])
		_verifier(vu["sans_geste"] == 0, "%s : chaque coup montre son geste (%d sans)" % [ou, vu["sans_geste"]])


# --- Tomber sur une tête ------------------------------------------------------

func _tester_la_chute_sur_une_tete() -> void:
	for decalage in [0.0, 0.25]:
		_poser(0.0, Vector3(decalage, 4.0, 0.0))
		var ennemi := _faire_venir("squelette_guerrier", Vector3.ZERO)
		ennemi.set_physics_process(false)
		await _images(90)
		var haut := _joueur.global_position.y - DALLE.y
		_verifier(haut < 0.1 and _joueur.is_on_floor(),
			"tombé à %.2f m du centre d'un squelette, il finit par terre (%.2f m)" % [decalage, haut])
		_renvoyer()
		await _images(2)


# --- Toucher et être touché ----------------------------------------------------

## Un squelette immobile, dans le héros ou devant lui, reçoit ses coups.
func _tester_les_coups() -> void:
	var combat: Node = _joueur.get_node("CombatJoueur")
	_personnage.gagner_niveaux(5)
	for essai: Array in [["epee", "coup_rapide"], ["arc", "coup_rapide"], ["epee", "boule_de_feu"],
			["epee", "foudre"], ["epee", "lancer_poignards"]]:
		_personnage.equipement.equiper_objet("arme", Butin.cle(essai[0], "commun", 1))
		for devant in [0.0, 0.3, 1.8]:
			_poser()
			var ennemi := _faire_venir("squelette_hache", Vector3(0, 0, devant))
			ennemi.set_physics_process(false)
			await _images(240)  # les recharges sont finies
			_personnage.restaurer_tout()
			var vie: int = ennemi.personnage.obtenir_pv()
			var parti: bool = combat.lancer(essai[1])
			for i in 180:  # l'incantation comprise
				await _images(1)
				if ennemi.personnage.obtenir_pv() < vie:
					break
			_verifier(parti and ennemi.personnage.obtenir_pv() < vie, "%s (%s) touche un squelette à %.1f m" % [
				essai[1], essai[0], devant])
			_renvoyer()
			await _images(2)
	# Le carreau d'un arbalétrier sur qui le héros se tient.
	_personnage.invulnerable = false
	for ecart in [0.1, 0.3, 4.0]:
		_poser()
		var tireur := _faire_venir("squelette_arbaletrier", Vector3(0, 0, ecart))
		tireur.set_physics_process(false)
		tireur._joueur = _joueur
		await _images(3)
		_personnage.restaurer_tout()
		tireur._tirer()
		await _images(40)
		_verifier(_personnage.obtenir_pv() < _personnage.obtenir_pv_max(),
			"le carreau d'un arbalétrier à %.1f m touche le héros" % ecart)
		_renvoyer()
	_personnage.invulnerable = true


# --- Marchands, Maëlle, gardiens, mannequins ------------------------------------

func _bloque(corps: PhysicsBody3D) -> bool:
	return not _joueur in corps.get_collision_exceptions() \
		or not corps in _joueur.get_collision_exceptions()


func _tester_les_autres_personnages() -> void:
	var amis := get_nodes_in_group("pnj_amicaux")
	var fermes := amis.filter(_bloque).map(func(n: Node) -> String: return n.id_pnj)
	_verifier(not amis.is_empty() and fermes.is_empty(), "%d personnages amicaux se traversent ; fermés : %s" % [
		amis.size(), fermes])
	var autres := get_nodes_in_group("ennemis").filter(func(n: Node) -> bool: return n is CharacterBody3D)
	fermes = autres.filter(_bloque).map(func(n: Node) -> String: return str(n.name))
	_verifier(not autres.is_empty() and fermes.is_empty(), "%d ennemis de la carte aussi, mannequins compris ; fermés : %s" % [
		autres.size(), fermes])
	for ami in amis:
		for suite in ami.get_children():
			if suite.has_method("_changer") and "etat" in suite:
				suite._changer(suite.Etat.REJOINT)
				suite._changer(suite.Etat.A_SA_PLACE)
				_verifier(not _bloque(ami), "%s, partie puis revenue à sa place, se traverse encore" % ami.id_pnj)
	var gardien := load("res://scenes/ennemi.tscn").instantiate() as CharacterBody3D
	gardien.set_script(load("res://scripts/gardien.gd"))
	gardien.id_pnj = "gardien_ogre"
	gardien.reglage = JSON.parse_string(FileAccess.get_file_as_string(
		"res://scripts/bdd/data/gardiens_iles.json"))["monstres"]["gardien_ogre"]
	current_scene.add_child(gardien)
	await _images(3)
	_verifier(not _bloque(gardien), "un gardien des îles aussi")
	gardien.free()
	# Disparus, le héros les oublie : leurs corps restaient dans sa liste, avec une erreur chacun.
	var avant := _joueur.get_collision_exceptions().size()
	for i in 5:
		_faire_venir("squelette_guerrier", Vector3(3.0 + i, 0, 0))
	await _images(3)
	var pendant := _joueur.get_collision_exceptions().size()
	_renvoyer()
	await _images(2)
	_verifier(pendant == avant + 5 and _joueur.get_collision_exceptions().size() == avant,
		"cinq ennemis de plus, puis disparus : %d, %d, %d corps que le héros traverse" % [
			avant, pendant, _joueur.get_collision_exceptions().size()])


# --- Fichier de partie ---------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_le_journal() -> void:
	var lignes := Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)) \
		.filter(func(l: String) -> bool: return "[passage]" in l)
	var forme := RegEx.create_from_string("\\[INFO\\] \\[passage\\] le héros traverse squelette_\\w+#\\d+ en \\(.+\\)$")
	_verifier(not lignes.is_empty() and lignes.all(func(l: String) -> bool: return forme.search(l) != null),
		"le fichier de partie garde les traversées : %d lignes, la première : %s" % [
			lignes.size(), "" if lignes.is_empty() else lignes[0]])


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
