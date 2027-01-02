extends SceneTree
## =============================================================================
## test_pouvoirs.gd — Les coups, pouvoirs et coups ultimes des trois styles (#239)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pouvoirs.gd
## Dans la vraie carte Jeanzantest, avec de vrais squelettes posés en plaine.

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const ENNEMI := preload("res://scenes/ennemi.tscn")
## Vingt mètres plats et sans arbre tout autour.
const PLAINE := Vector3(-110.0, 0.2, 60.0)

## Compte les erreurs de script : le jeu continue quand il y en a une.
class Oreille extends Logger:
	var erreurs := 0

	func _log_error(_fonction: String, _fichier: String, _ligne: int, _code: String, _raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_SCRIPT:
			erreurs += 1


var _echecs := 0
var _oreille := Oreille.new()
var _donnees: Node
var _joueur: CharacterBody3D
var _combat: Node
var _pouvoirs: Node
var _ennemis: Array = []
var _coups := {}  # ce qui a blessé, d'après le fichier de partie (debug.gd)


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _temps(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _porter(emplacement: String, cle: String) -> void:
	_donnees.inventaire.ajouter(cle)
	_donnees.equiper(emplacement, cle)
	await _temps(0.05)


func _style(tenue: String, arme: String) -> void:
	await _porter("torse", tenue)
	await _porter("arme", arme)


# Le héros en plaine, tourné vers +Z, la caméra derrière lui, sans personne.
func _preparer() -> void:
	for ennemi in _ennemis:
		if is_instance_valid(ennemi):
			ennemi.free()
	_ennemis = []
	for tir in get_nodes_in_group("projectiles_joueur"):  # une flèche explosive attend, plantée
		tir.free()
	_joueur.get_node("Ciblage").choisir(null)
	_combat.interrompre()
	_combat._charges = 0
	_pouvoirs.tout_arreter()
	_combat._recharges.clear()  # après : une touche qui s'éteint reprend son attente
	_joueur.global_position = PLAINE
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_joueur.get_node("CameraPivot").rotation.y = PI
	_donnees.personnage.restaurer_tout()
	await _temps(0.4)


func _poser(ecart: Vector3, pv := 5000, mou := true) -> CharacterBody3D:
	var ennemi: CharacterBody3D = ENNEMI.instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	current_scene.add_child(ennemi)
	ennemi.deplacer_poste(_joueur.global_position + ecart)
	ennemi.pv_max = pv
	ennemi.personnage.definir_pv_max(pv)
	ennemi.personnage.definir_pv(pv)
	ennemi.reapparition = 0.0  # mort, il ne revient pas dans les jambes du contrôle suivant
	if mou:  # il ne bouge pas de lui-même et ne frappe pas
		ennemi.distance_detection = 0.0
		ennemi.vitesse = 0.0
		ennemi.portee_attaque = 0.0
	_ennemis.append(ennemi)
	ennemi.personnage.pv_change.connect(_noter_le_coup.bind([pv]))
	await physics_frame
	return ennemi


func _noter_le_coup(pv: int, _pv_max: int, avant: Array) -> void:
	if pv < avant[0]:
		_coups[root.get_node("Debug").coup_en_cours()] = true
	avant[0] = pv


func _perdu(ennemi: Node) -> int:
	return ennemi.pv_max - ennemi.personnage.obtenir_pv()


# La carte, sans ses squelettes. test_sorts.gd s'en sert aussi.
func _ouvrir() -> void:
	OS.add_logger(_oreille)
	_donnees = root.get_node("Joueur")
	var scene: String = Cartes.CARTES["jeanzantest"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(1.0)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	# Les squelettes de la carte resteraient dans nos jambes.
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("donnees") != null and ennemi.donnees.get("famille", "") == "squelette":
			ennemi.free()
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_pouvoirs = _combat.pouvoirs


func _conclure() -> void:
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _lancer() -> void:
	# Les météores contre un dragon en vol : celui de Jeanzantest se pose, on ne le touche qu'à
	# terre (test_dragon_ile.gd).
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	Catalogue.forcer_systeme("dragon_sur_l_ile", false)
	await _ouvrir()
	await _coups_de_melee()
	await _combat_sans_mana()
	await _attaque_automatique()
	await _charge()
	await _charge_en_jeu()
	await _elan_de_la_charge()
	await _hache()
	await _contre_les_boss()
	await _elfe()
	await _magicien()
	await _jauge()
	await _anneau()
	await _geant()
	await _camera_du_geant()
	await _pluie_de_fleches()
	await _fleches_empechees()
	await _pluie_de_meteores()
	await _gestes()
	await _les_vrais_postes()
	await _contre_le_dragon_en_vol()
	await _tout_s_arrete()
	print("\n-- Le fichier de partie sait ce qui a tué --")
	var tus := ["coup_simple", "coup_brutal", "charge", "lancer_hache", "boule_de_feu", "pluie_fleches", "pluie_meteores"].filter(
		func(id: String) -> bool: return not _coups.has(id))
	_verifier(tus.is_empty(), "chaque coup des styles s'annonce ; muets : %s" % [tus])
	_conclure()


func _coups_de_melee() -> void:
	print("\n-- Coup simple et coup brutal --")
	await _preparer()
	await _style("cuirasse", "epee")
	var devant := await _poser(Vector3(0.0, 0.0, 2.0))
	var a_cote := await _poser(Vector3(1.0, 0.0, 1.8))
	var derriere := await _poser(Vector3(0.0, 0.0, -2.0))
	var avant := devant.global_position
	_combat.lancer("coup_simple")
	await _temps(0.6)
	_verifier(_perdu(devant) == 65 and _perdu(a_cote) == 65 and _perdu(derriere) == 0,
		"il touche tous ceux de devant, pas derrière (%d, %d, %d)" % [_perdu(devant), _perdu(a_cote), _perdu(derriere)])
	_verifier(devant.global_position.distance_to(avant) < 0.05, "une épée blanche ne les repousse pas (%.1f m) ; les autres couleurs sont dans test_quatre_coups.gd" % devant.global_position.distance_to(avant))
	devant.global_position = avant
	a_cote.global_position = _joueur.global_position + Vector3(2.0, 0.0, 3.0)
	var coups := _perdu(devant)
	_verifier(_combat.lancer("coup_brutal"), "le coup brutal part sans rien charger ; allumé, il est dans test_quatre_coups.gd")
	await _temps(0.6)
	_verifier(_perdu(devant) - coups == 240, "énorme frappe (%d)" % (_perdu(devant) - coups))
	_verifier(devant.etat == devant.Etat.TOUCHE and devant._reaction > 0.5, "l'ennemi est sonné")
	_verifier(not _combat.lancer("coup_brutal") and _combat.recharge_restante("coup_brutal") > 5.0, "puis il attend 6 s (%.1f s encore)" % _combat.recharge_restante("coup_brutal"))

	await _preparer()
	var vivant := await _poser(Vector3(0.0, 0.0, 1.2), 5000, false)
	await _temps(1.0)
	vivant.etourdir(1.0)
	var pv: int = _donnees.personnage.obtenir_pv()
	await _temps(0.9)
	_verifier(_donnees.personnage.obtenir_pv() == pv, "sonné, il ne blesse pas")
	await _temps(2.5)
	_verifier(_donnees.personnage.obtenir_pv() < pv, "remis, il recommence")

	print("\n-- Dague, épée, hache --")
	var recharges := {}
	for arme in ["dague", "epee", "hache"]:
		await _preparer()
		await _porter("arme", arme)
		_combat.lancer("coup_simple")
		recharges[arme] = _combat.recharge_restante("coup_simple")
	_verifier(recharges["dague"] < recharges["epee"] and recharges["epee"] < recharges["hache"], "rythmes : %s" % [recharges])


# Les coups simples ne coûtent rien : ils comptent quand même comme un combat.
func _combat_sans_mana() -> void:
	print("\n-- Se battre empêche de se soigner --")
	await _preparer()
	await _style("cuirasse", "epee")
	var cible := await _poser(Vector3(0.0, 0.0, 2.0), 50000)
	var place := cible.global_position
	_donnees.personnage.definir_pv(500)
	for i in 10:
		cible.global_position = place
		_combat.lancer("coup_simple")
		await _temps(0.8)
	_verifier(_perdu(cible) >= 600 and _donnees.personnage.obtenir_pv() == 500,
		"8 secondes de coups simples sans être touché : la vie ne remonte pas (%d)" % _donnees.personnage.obtenir_pv())
	await _temps(6.0)
	_verifier(_donnees.personnage.obtenir_pv() > 500, "le combat fini, elle remonte")


func _attaque_automatique() -> void:
	print("\n-- Rien ne frappe tout seul --")
	for cas in [["epee", 2.0], ["hache", 2.0], ["dague", 2.0], ["baton", 2.0], ["arbalete", 8.0], ["arc", 8.0]]:
		await _preparer()
		await _porter("arme", cas[0])
		var cible := await _poser(Vector3(0.0, 0.0, cas[1]))
		_joueur.get_node("Ciblage").choisir(cible)
		await _temps(3.0)
		_verifier(_perdu(cible) == 0, "%s : %d dégâts sans appuyer" % [cas[0], _perdu(cible)])
	# Cethiel endormi : le choisir ne l'attaque pas, il faut le vouloir (clic droit).
	await _preparer()
	var boss: Node3D = get_first_node_in_group("boss")
	var automatique: Node = _combat.get_node("CoupAutomatique")
	_joueur.get_node("Ciblage").choisir(boss)
	_verifier(boss.est_neutre() and not automatique._voulue(), "choisir Cethiel endormi ne l'attaque pas")
	_joueur.get_node("Ciblage").attaquer(boss)
	_verifier(automatique._voulue(), "le clic droit, si")
	_joueur.get_node("Ciblage").choisir(null)
	# Bug #238 : après la mort de l'ennemi visé, les flèches ne partaient plus.
	var seule := await _poser(Vector3(0.0, 0.0, 8.0))
	var premiere := await _poser(Vector3(1.0, 0.0, 6.0), 100)
	_joueur.get_node("Ciblage").choisir(premiere)
	_combat.lancer_case(0)
	await _temps(1.1)
	premiere.free()
	_ennemis.erase(premiere)
	_joueur.get_node("Ciblage").choisir(seule)
	var avant := _perdu(seule)
	_combat.lancer_case(0)
	await _temps(1.0)
	_verifier(_perdu(seule) > avant, "les flèches repartent quand l'ennemi visé a disparu (#238)")


func _charge() -> void:
	print("\n-- La charge --")
	_donnees.personnage.definir_niveau(1)
	await _preparer()
	await _style("cuirasse", "epee")
	var file: Array = []
	for i in 4:
		file.append(await _poser(Vector3(0.3 * (i % 2), 0.0, 2.0 + 1.5 * i)))
	var depart := _joueur.global_position
	_verifier(_combat.lancer("charge"), "elle part")
	await physics_frame
	_verifier(_pouvoirs.part_recue() < 0.11, "presque invincible pendant")
	await _temps(0.8)
	var parcouru := _joueur.global_position.distance_to(depart)
	_verifier(parcouru > 13.5 and parcouru < 14.5, "14 mètres à travers la foule (%.1f)" % parcouru)
	_verifier(file.all(func(e: Node) -> bool: return _perdu(e) == 90), "elle balaie toute la file %s" % [file.map(_perdu)])
	_verifier(_pouvoirs.part_recue() == 1.0 and not _pouvoirs.en_charge(), "plus rien à l'arrivée")
	_verifier(_combat.recharge_restante("charge") > 6.5, "toutes les 8 secondes")
	# Contre le mur du château : jamais au travers.
	await _preparer()
	_joueur.global_position = Vector3(56.0, 1.0, 5.0)
	_joueur.cap = PI / 2.0
	await _temps(0.4)
	_combat.lancer("charge")
	await _temps(0.8)
	_verifier(_joueur.global_position.x < 60.0, "un mur l'arrête (x = %.1f)" % _joueur.global_position.x)
	# Le dragon ne recule pas : la charge s'écrase dessus.
	var boss: Node3D = get_first_node_in_group("boss")
	_verifier(not boss.repoussable(), "Cethiel ne se repousse pas")


func _a_plat(vers: Vector3) -> float:
	return Vector2(vers.x, vers.z).length()


# Pose le héros et le tourne, sans rien d'autre en cours.
func _placer(ou: Vector3, cap: float) -> void:
	await _preparer()
	_joueur.global_position = ou
	_joueur.cap = cap
	_joueur.get_node("CameraPivot").rotation.y = cap + PI
	await _temps(0.4)


# Mètres parcourus à plat du départ de la charge à sa fin (0 : elle n'est pas partie).
func _mesurer_la_charge() -> float:
	var depart := _joueur.global_position
	if not _combat.lancer("charge"):
		return 0.0
	for i in 120:
		await physics_frame
		if not _pouvoirs.en_charge():
			break
	return _a_plat(_joueur.global_position - depart)


# Au moins 12 m dans tout ce qu'on rencontre vraiment en jouant.
func _charge_en_jeu() -> void:
	print("\n-- La charge avance vraiment --")
	await _style("cuirasse", "dague:legendaire")
	_donnees.personnage.invulnerable = true
	await _placer(PLAINE, 0.0)
	_verifier(await _mesurer_la_charge() > 13.5, "à l'arrêt")
	await _placer(PLAINE, 0.0)
	Input.action_press("avancer")
	await _temps(0.3)
	var metres := await _mesurer_la_charge()
	_verifier(metres > 13.5 and metres < 14.8, "en courant (%.1f m)" % metres)
	var arrivee := _joueur.global_position
	await _temps(0.2)
	_verifier(_a_plat(_joueur.global_position - arrivee) > 1.8, "puis il court encore, sans temps mort")
	Input.action_release("avancer")
	await _placer(PLAINE, 0.0)
	for i in 10:
		await _poser(Vector3(2.5, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 10.0), 50000, false)
	_joueur.get_node("Ciblage").choisir(_ennemis[0])
	await _temps(1.5)
	metres = await _mesurer_la_charge()
	_verifier(metres > 13.5, "entouré de 10 squelettes qui frappent, un ennemi désigné (%.1f m)" % metres)
	await _placer(PLAINE, 0.0)
	await _porter("bouclier", "ecu")
	_combat.lancer("blocage")
	await _temps(0.2)
	_verifier(await _mesurer_la_charge() > 13.5, "bouclier levé")
	_donnees.desequiper("bouclier")
	for cas in [["en montée raide (32°)", Vector3(209.287, 4.12, 204.352), 1.3799, 0.0], ["en montée (26°)", Vector3(79.831, 6.33, -212.848), 2.4198, 0.0],
			["en descente (32°)", Vector3(209.287, 4.12, 204.352), 1.3799, 16.5]]:
		var cap: float = cas[2]
		var ou: Vector3 = cas[1]
		if cas[3] > 0.0:  # du haut vers le bas
			ou += Vector3(sin(cap), 0.0, cos(cap)) * float(cas[3]) + Vector3.UP * 12.0
			cap += PI
		await _placer(ou, cap)
		await _temps(1.0)
		metres = await _mesurer_la_charge()
		_verifier(metres > 13.0 and metres < 15.0, "%s (%.1f m)" % [cas[0], metres])
	for quart in 4:
		await _placer(Vector3(47.0, 0.6, -131.0), quart * PI / 2.0)
		metres = await _mesurer_la_charge()
		_verifier(metres > 13.0, "près du lac, vers %d° (%.1f m)" % [quart * 90, metres])
	# 1 sans arrêt, puis 3 : la charge passe devant le coup en cours.
	var perdus := 0
	for i in 8:
		await _placer(PLAINE, 0.0)
		_combat.lancer("coup_simple")
		await _temps(0.03 * i)
		perdus += 0 if _combat.lancer("charge") else 1
	_verifier(perdus == 0, "elle part même pendant un coup (%d appuis perdus sur 8)" % perdus)
	_donnees.personnage.invulnerable = false


func _champ() -> float:
	return _joueur.get_node("CameraPivot").spring_arm.get_child(0).fov


func _elan_de_la_charge() -> void:
	print("\n-- L'élan de la charge --")
	var chevalier: Node3D = _joueur.get_node("Knight")
	var normal := _champ()
	var arbre := _joueur.get_node("ArbreAnimation")
	await _style("cuirasse", "epee")
	for cas in [["jusqu'au bout", func() -> void: pass],
		["étourdi en route", func() -> void: Etourdissement.appliquer(_joueur, 0.5)],
		["tenue changée en route", func() -> void: await _porter("torse", "cape_elfe")],
		["emporté par un tremplin", func() -> void: _joueur.get_node("VolPlane").decoller()]]:
		await _porter("torse", "cuirasse")
		await _placer(PLAINE, 0.0)
		_combat.lancer("coup_simple")
		await _temps(0.1)
		_combat.lancer("charge")
		await _temps(0.3)
		_verifier(_champ() > normal + 5.0 and chevalier.rotation.x > deg_to_rad(12.0) and not arbre.get("parameters/action/active"),
			"penché en avant, il court, l'image s'ouvre (%.0f° au lieu de %.0f)" % [_champ(), normal])
		await cas[1].call()
		await _temps(1.0)
		_joueur.get_node("VolPlane").arreter()
		await _temps(1.0)
		_verifier(_champ() == normal and is_zero_approx(chevalier.rotation.x), "%s : tout redevient comme avant (%.2f°)" % [cas[0], _champ()])


func _hache() -> void:
	print("\n-- La hache lancée --")
	await _preparer()
	await _style("cuirasse", "hache")
	var file := [await _poser(Vector3(0.0, 0.0, 4.0)), await _poser(Vector3(0.0, 0.0, 9.0))]
	_verifier(_combat.lancer("lancer_hache"), "elle part")
	await _temps(2.5)
	var attendu := roundi(80 * 1.6) * 2
	_verifier(file.all(func(e: Node) -> bool: return _perdu(e) == attendu), "traverse la foule, aller et retour %s" % [file.map(_perdu)])
	_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "elle est revenue")


# +50 % aux dragons et aux gardiens, avec la cuirasse.
func _contre_les_boss() -> void:
	print("\n-- Le chevalier contre les dragons et les gardiens --")
	for cas in [["coup_simple", "epee", 65], ["coup_brutal", "epee", 240], ["charge", "epee", 90], ["lancer_hache", "hache", 256]]:
		await _style("cuirasse", cas[1])
		var pertes := {}
		for famille in ["squelette", "dragon", "gardien"]:
			await _preparer()
			var ennemi := await _poser(Vector3(0.0, 0.0, 2.5), 50000)
			ennemi.donnees = ennemi.donnees.merged({"famille": famille}, true)
			_combat._charges = 4
			_combat.lancer(cas[0])
			await _temps(2.5 if cas[1] == "hache" else 0.9)
			pertes[famille] = _perdu(ennemi)
		_verifier(pertes == {"squelette": cas[2], "dragon": roundi(cas[2] * 1.5), "gardien": roundi(cas[2] * 1.5)}, "%s : %s" % [cas[0], pertes])
	var boss: Node3D = get_first_node_in_group("boss")
	var facteurs := {}
	for cas in [["cuirasse", "epee"], ["cuirasse", "arc"], ["cuirasse", "arbalete"], ["cuirasse", "baton"], ["cape_elfe", "arc"], ["cape_elfe", "epee"],
			["robe_magicien", "baton"], ["robe_magicien", "epee"], ["", "epee"]]:
		if cas[0] == "":
			_donnees.desequiper("torse")
		else:
			await _porter("torse", cas[0])
		await _porter("arme", cas[1])
		facteurs[" ".join(cas)] = Styles.facteur_contre(_donnees, boss)
	_verifier(facteurs.values() == [1.5, 1.5, 1.5, 1.5, 1.1, 1.1, 1.25, 1.25, 1.0], "contre Cethiel, la tenue compte avec toute arme %s" % [facteurs])
	_donnees.equiper("torse", "cuirasse")
	_donnees.desequiper("arme")
	_verifier(not Styles.set_complet(_donnees), "à mains nues, pas de bonus de set")
	await _style("cuirasse", "epee")


func _elfe() -> void:
	print("\n-- L'elfe --")
	await _preparer()
	await _style("cape_elfe", "arc")
	var sol := _joueur.global_position.y
	Input.action_press("sauter")
	await physics_frame
	await physics_frame
	Input.action_release("sauter")
	await _temps(0.35)
	var premier := _joueur.global_position.y - sol
	Input.action_press("sauter")
	await physics_frame
	await physics_frame
	Input.action_release("sauter")
	await _temps(0.35)
	_verifier(_joueur.global_position.y - sol > premier + 0.8, "double saut (%.1f puis %.1f m)" % [premier, _joueur.global_position.y - sol])
	await _temps(1.5)


func _magicien() -> void:
	print("\n-- Le magicien --")
	_donnees.personnage.definir_niveau(8)
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 1})
	await _style("robe_magicien", "baton")
	await _preparer()
	var depart := _joueur.global_position
	_verifier(_combat.lancer("teleportation"), "il se téléporte")
	await _temps(0.1)
	var saut := _joueur.global_position.distance_to(depart)
	_verifier(saut > 13.5 and saut < 16.5, "15 mètres devant lui (%.1f)" % saut)
	await _preparer()
	_joueur.global_position = Vector3(56.0, 1.0, 5.0)
	_joueur.cap = PI / 2.0
	await _temps(0.4)
	_combat.lancer("teleportation")
	await _temps(0.2)
	_verifier(_joueur.global_position.x < 60.0, "un mur l'arrête (x = %.1f)" % _joueur.global_position.x)

	await _preparer()
	_pouvoirs._instantanee_dans = 0.0
	var cible := await _poser(Vector3(0.0, 0.0, 10.0))
	_joueur.get_node("Ciblage").choisir(cible)
	_combat.lancer("boule_de_feu")
	_verifier(not _combat.incante(), "première boule de feu : instantanée")
	await _temps(1.5)
	_verifier(_perdu(cible) > 100, "elle touche (%d)" % _perdu(cible))
	_combat._recharges.clear()
	_combat.lancer("boule_de_feu")
	_verifier(_combat.incante(), "la suivante se prépare")
	_verifier(is_equal_approx(_combat._incantation["incantation_s"], float(Catalogue.obtenir_capacite("boule_de_feu")["incantation_s"]) * 0.85), "15 %% plus vite (%.2f s)" % _combat._incantation["incantation_s"])
	_combat.interrompre()
	await _temps(8.6)
	_verifier(_pouvoirs.instantanee_prete(), "de nouveau instantanée après 10 s")

	await _preparer()
	_verifier(_combat.lancer("bouclier_magique"), "bouclier magique")
	await _temps(0.1)
	var pv: int = _donnees.personnage.obtenir_pv()
	_combat.recevoir_degats(500)
	_combat.tuer()
	_verifier(_donnees.personnage.obtenir_pv() == pv, "il arrête tout, même un coup mortel")
	Etourdissement.appliquer(_joueur, 1.0)
	_verifier(not Etourdissement.est_etourdi(_joueur), "et l'étourdissement de Cethiel")
	await _temps(3.2)
	Etourdissement.appliquer(_joueur, 0.2)
	_verifier(Etourdissement.est_etourdi(_joueur), "bouclier baissé, il l'étourdit")
	await _temps(0.4)
	_combat.recevoir_degats(100)
	_verifier(_donnees.personnage.obtenir_pv() == pv - 100, "3 secondes, pas plus")
	_verifier(_combat.recharge_restante("bouclier_magique") > 25.0, "toutes les 30 secondes")


func _jauge() -> void:
	print("\n-- La jauge --")
	_donnees.personnage.definir_niveau(1)
	_donnees.ameliorations.reinitialiser()
	await _preparer()
	await _style("cuirasse", "epee")
	for i in 4:
		await _poser(Vector3(cos(i) * 5.0, 0.0, sin(i) * 5.0))
	await _temps(1.0)
	_verifier(_pouvoirs.jauge == 0.0, "chevalier, 4 ennemis : elle ne bouge pas")
	await _poser(Vector3(-4.0, 0.0, -3.0))
	await _temps(1.0)
	var a_cinq: float = _pouvoirs.jauge
	_verifier(a_cinq > 0.02, "5 ennemis proches : elle monte seule (%.3f par seconde)" % a_cinq)
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 2.0))
	_combat.lancer("coup_simple")
	await _temps(0.5)
	_verifier(_pouvoirs.jauge > 0.0, "et avec les coups simples")

	await _style("cape_elfe", "arc")
	await _preparer()
	_verifier(_pouvoirs.jauge == 0.0, "changer de tenue vide la jauge")
	var cible := await _poser(Vector3(0.0, 0.0, 6.0))
	cible.subir_degats(2500)
	_verifier(is_equal_approx(_pouvoirs.jauge, 0.025), "elfe : elle monte avec les dégâts (%.3f)" % _pouvoirs.jauge)
	var boss: Node3D = get_first_node_in_group("boss")
	var avant: float = _pouvoirs.jauge
	boss.personnage.modifier_pv(-roundi(boss.personnage.obtenir_pv_max() * 0.1))
	_verifier(_pouvoirs.jauge > avant + 0.25, "le dragon la remplit aussi (%.2f)" % _pouvoirs.jauge)
	boss.personnage.definir_pv(boss.personnage.obtenir_pv_max())
	_verifier(not _combat.lancer("pluie_fleches"), "pas de coup ultime avant qu'elle soit pleine")


# L'anneau elfique : 15 % de temps en moins, 20 % pour l'elfe, dans les trois styles.
func _anneau() -> void:
	print("\n-- L'anneau elfique et la jauge --")
	var jauges := {}
	for anneau in [false, true]:
		for cas in [["cuirasse", "epee"], ["cape_elfe", "arc"], ["robe_magicien", "baton"]]:
			await _style(cas[0], cas[1])
			if anneau:
				await _porter("bouclier", "anneau_elfique")
			await _preparer()
			var cible := await _poser(Vector3(0.0, 0.0, 2.0))
			if cas[0] == "cuirasse":
				_combat.lancer("coup_simple")
				await _temps(0.5)
			else:
				cible.subir_degats(2500)
			jauges[cas[0]] = snappedf(float(jauges[cas[0]]) / _pouvoirs.jauge, 0.001) if anneau else _pouvoirs.jauge
	_verifier(jauges == {"cuirasse": 0.85, "cape_elfe": 0.8, "robe_magicien": 0.85}, "part du temps qu'il faut encore %s" % [jauges])
	_donnees.desequiper("bouclier")


func _geant() -> void:
	print("\n-- Le Géant --")
	await _style("cuirasse", "epee")
	await _preparer()
	_pouvoirs.remplir_la_jauge()
	_verifier(_combat.lancer("geant"), "il se transforme")
	await _temps(0.8)
	_verifier(_joueur.get_node("Knight").scale.x > 1.7, "il est immense")
	var cible := await _poser(Vector3(0.0, 0.0, 2.0))
	_combat.lancer("coup_simple")
	await _temps(0.5)
	_verifier(_perdu(cible) == 195, "dégâts x3 (%d)" % _perdu(cible))
	_verifier(is_equal_approx(_pouvoirs.part_recue(), 0.5), "dégâts reçus divisés par deux")
	_verifier(_pouvoirs.jauge == 0.0, "la jauge ne se remplit pas pendant")
	await _temps(17.0)
	_verifier(_pouvoirs.ultime_en_cours() == "geant", "toujours là après 18 s")
	await _temps(2.5)
	_verifier(_pouvoirs.ultime_en_cours() == "" and is_equal_approx(_joueur.get_node("Knight").scale.x, 1.0), "20 secondes, puis taille normale")


func _molette(bouton: MouseButton) -> void:
	var cran := InputEventMouseButton.new()
	cran.button_index = bouton
	cran.pressed = true
	_joueur.get_node("CameraPivot")._unhandled_input(cran)


# Le zoom choisi par le joueur se retrouve toujours, quoi qu'il arrive au Géant.
func _camera_du_geant() -> void:
	print("\n-- Le zoom de la caméra pendant le Géant --")
	var pivot := _joueur.get_node("CameraPivot")
	var bras: SpringArm3D = pivot.spring_arm
	var vol := _joueur.get_node("VolPlane")
	var hauteur: float = pivot.position.y
	for cas in [
		["arrêté après 0,1 s", 5.0, 5.0, func() -> void: await _temps(0.1)],
		["arrêté deux fois de suite", 5.0, 5.0, func() -> void:
			await _temps(0.1)
			_pouvoirs.tout_arreter()
			await _temps(0.1)
			_pouvoirs.remplir_la_jauge()
			_combat.lancer("geant")
			await _temps(0.2)],
		["emporté par un tremplin pendant qu'il grandit", 5.0, 5.0, func() -> void:
			vol.decoller()
			await _temps(2.0)],
		["arrêté en vol", 5.0, 5.0, func() -> void:
			await _temps(1.0)
			vol.decoller()
			await _temps(0.3)],
		["deux crans de molette pendant qu'il grandit", 5.0, 6.0, func() -> void:
			await _temps(0.1)
			_molette(MOUSE_BUTTON_WHEEL_DOWN)
			_molette(MOUSE_BUTTON_WHEEL_DOWN)
			await _temps(1.0)
			_verifier(is_equal_approx(bras.spring_length, 9.0), "grandi, il voit de plus loin (%.2f)" % bras.spring_length)],
		["un cran de molette au zoom le plus loin", 8.0, 7.5, func() -> void:
			await _temps(1.0)
			_molette(MOUSE_BUTTON_WHEEL_UP)
			_verifier(is_equal_approx(bras.spring_length, 10.5), "la molette rapproche d'un cran, pas de trois mètres (%.2f)" % bras.spring_length)],
		["au plus près, molette encore vers l'avant", 2.0, 2.0, func() -> void:
			await _temps(1.0)
			_molette(MOUSE_BUTTON_WHEEL_UP)],
	]:
		await _style("cuirasse", "epee")
		await _preparer()
		bras.spring_length = cas[1]
		_pouvoirs.remplir_la_jauge()
		_combat._recharges.clear()
		_combat.lancer("geant")
		await cas[3].call()
		_pouvoirs.tout_arreter()
		vol.arreter()
		await _temps(2.5)
		_verifier(is_equal_approx(bras.spring_length, cas[2]) and is_equal_approx(pivot.position.y, hauteur),
			"%s : zoom %.1f, ensuite %.2f (attendu %.1f)" % [cas[0], cas[1], bras.spring_length, cas[2]])
	bras.spring_length = 5.0


func _pluie_de_fleches() -> void:
	print("\n-- La pluie de flèches --")
	await _style("cape_elfe", "arc")
	await _preparer()
	var foule: Array = []
	for i in 6:
		foule.append(await _poser(Vector3(-2.5 + i, 0.0, 9.0 + i % 2), 50000))
	var derriere := await _poser(Vector3(0.0, 0.0, -8.0), 50000)
	_pouvoirs.remplir_la_jauge()
	_verifier(_combat.lancer("pluie_fleches"), "elle part")
	await _temps(1.0)
	_verifier(_pouvoirs.ultimes._zone.size() == 2, "un cône devant lui, bordé d'or")
	_verifier(get_nodes_in_group("annonce_sol").filter(func(n: Node) -> bool: return n.name.begins_with("ZoneUltime")).is_empty(), "il ne passe pas pour une menace")
	await _temps(6.0)
	_verifier(foule.all(func(e: Node) -> bool: return _perdu(e) > 200), "toute la foule est arrosée %s" % [foule.map(_perdu)])
	_verifier(_perdu(derriere) == 0, "personne derrière")
	await _temps(1.5)
	_verifier(_pouvoirs.ultime_en_cours() == "" and _combat.regard_tenu == Vector3.ZERO, "8 secondes, puis c'est fini")
	await _porter("arme", "epee")
	_pouvoirs.remplir_la_jauge()
	_verifier(not _combat.lancer("pluie_fleches"), "sans arc, elle ne part pas")


func _fleches_empechees() -> void:
	print("\n-- Pluie de flèches : étourdi ou emporté, il ne tire plus --")
	await _style("cape_elfe", "arc")
	await _preparer()
	await _poser(Vector3(0.0, 0.0, 9.0), 50000)
	_pouvoirs.remplir_la_jauge()
	_combat.lancer("pluie_fleches")
	await _temps(0.5)
	var ultimes: Node = _pouvoirs.ultimes
	Etourdissement.appliquer(_joueur, 1.5)
	await _temps(0.1)
	var tirees: int = ultimes._rang
	var reste: float = ultimes.temps().x
	await _temps(1.0)
	_verifier(tirees > 0 and ultimes._rang == tirees and _combat.regard_tenu == Vector3.ZERO,
		"étourdi : aucune flèche (%d de plus)" % (ultimes._rang - tirees))
	_verifier(absf(reste - ultimes.temps().x - 1.0) < 0.05, "le temps passe quand même")
	await _temps(1.0)
	_verifier(ultimes._rang > tirees, "remis, il recommence")
	_joueur.get_node("VolPlane").decoller()
	await _temps(0.1)
	tirees = ultimes._rang
	await _temps(0.8)
	_verifier(_joueur.get_node("VolPlane").actif() and ultimes._rang == tirees, "emporté par un tremplin : aucune flèche (%d de plus)" % (ultimes._rang - tirees))
	_joueur.get_node("VolPlane").arreter()
	await _temps(1.5)


func _pluie_de_meteores() -> void:
	print("\n-- La pluie de météores --")
	await _style("robe_magicien", "baton")
	await _preparer()
	var foule: Array = []
	for i in 6:
		foule.append(await _poser(Vector3(-2.5 + i, 0.0, 11.0 + i % 3), 50000))
	var pres := await _poser(Vector3(0.0, 0.0, -3.0), 50000)
	_pouvoirs.remplir_la_jauge()
	var pv: int = _donnees.personnage.obtenir_pv()
	_verifier(_combat.lancer("pluie_meteores"), "elle part")
	await _temps(6.5)
	_verifier(foule.all(func(e: Node) -> bool: return _perdu(e) > 0), "toute la foule est touchée %s" % [foule.map(_perdu)])
	_verifier(_perdu(pres) == 0 and _donnees.personnage.obtenir_pv() == pv, "ni derrière lui, ni lui-même")
	_verifier(_pouvoirs.ultime_en_cours() == "" and not _pouvoirs.ultimes.has_node("CielRouge"), "le ciel redevient normal")


func _gestes() -> void:
	print("\n-- Les gestes --")
	var gestes := {}
	var noter := func(c: Dictionary) -> void: gestes[c["id"]] = c.get("animation", "")
	_combat.capacite_lancee.connect(noter)
	for cas in [["arc", "tir_puissant", "Ranged_Bow_Release"], ["arbalete", "tir_rapide", "2H_Ranged_Shoot"],
			["arbalete", "tir_puissant", "2H_Ranged_Shoot"]]:
		await _style("cape_elfe", cas[0])
		await _preparer()
		_combat.lancer(cas[1])
		_verifier(gestes.get(cas[1], "") == cas[2], "%s, %s : %s" % [cas[0], cas[1], gestes.get(cas[1], "")])
	_combat.capacite_lancee.disconnect(noter)
	var arbre := _joueur.get_node("ArbreAnimation")
	for cas in [["lancer_hache", "hache", false], ["charge", "hache", false], ["dash", "hache", true]]:
		await _style("cuirasse", cas[1])
		await _preparer()
		Input.action_press("avancer")
		await _temps(0.3)
		_combat.lancer(cas[0])
		await _temps(0.1)
		_verifier(arbre._jambes_prises == cas[2], "%s en courant : %s" % [cas[0],
			"tout le corps" if cas[2] else "les jambes continuent de courir"])
		Input.action_release("avancer")
		await _temps(0.6)


# Avec BulleEnnemis allumée, comme en jeu : elle retire les squelettes lointains.
func _les_vrais_postes() -> void:
	print("\n-- Avec les squelettes de la carte --")
	await _style("cuirasse", "hache")
	await _preparer()
	var bulle: Node = current_scene.get_node("BulleEnnemis")
	bulle.process_mode = Node.PROCESS_MODE_INHERIT
	_donnees.personnage.invulnerable = true
	var pres: Vector3 = current_scene.get_node("SpawnPoint").global_position
	var charges := func() -> Array: return bulle._postes.filter(func(p) -> bool: return is_instance_valid(p.noeud))
	for cas in [["lancer_hache", "cuirasse", "hache"], ["pluie_meteores", "robe_magicien", "baton"]]:
		await _style(cas[1], cas[2])
		_combat._recharges.clear()
		_joueur.global_position = pres
		await _temps(2.0)
		var avant: int = charges.call().size()
		_oreille.erreurs = 0
		_pouvoirs.remplir_la_jauge()
		_verifier(_combat.lancer(cas[0]), "%s part, %d squelettes chargés" % [cas[0], avant])
		await _temps(0.5)
		_joueur.global_position = PLAINE
		await _temps(0.5)
		_verifier(avant > 0 and _oreille.erreurs == 0, "les squelettes lointains s'effacent sans erreur (%d)" % _oreille.erreurs)
		_pouvoirs.tout_arreter()
		await _temps(2.5)
	# Un squelette blessé qui revient dans la bulle ne vient pas de prendre un coup.
	await _style("cape_elfe", "arc")
	_joueur.global_position = pres
	await _temps(2.0)
	for poste in charges.call():
		poste.noeud.personnage.definir_pv(1)
	_joueur.global_position = PLAINE
	await _temps(1.0)
	_pouvoirs._vider_la_jauge()
	_joueur.global_position = pres
	await _temps(2.0)
	_verifier(charges.call().any(func(p) -> bool: return p.noeud.personnage.obtenir_pv() == 1) and _pouvoirs.jauge == 0.0,
		"revoir des squelettes blessés ne remplit pas la jauge (%.3f)" % _pouvoirs.jauge)
	bulle.process_mode = Node.PROCESS_MODE_DISABLED
	for poste in charges.call():
		poste.noeud.free()
	_donnees.personnage.invulnerable = false


func _contre_le_dragon_en_vol() -> void:
	print("\n-- Pluie de météores contre le dragon vert, en vol --")
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("dragon_volant", true)
	await _temps(1.0)
	var volant: Node = evenement._acteur("dragon_volant")
	volant.get_node("Attaques").reprendre(100000.0)
	await _style("robe_magicien", "baton")
	await _preparer()
	_donnees.personnage.invulnerable = true
	_joueur.get_node("VolPlane").decoller({}, true)
	await _temps(4.0)
	var cible: CharacterBody3D = volant.get_node("Combat").cible
	cible.plancher = 0
	var pv: int = cible.personnage.obtenir_pv()
	_pouvoirs.remplir_la_jauge()
	_verifier(_joueur.get_node("VolPlane").en_vol_de_combat() and _combat.lancer("pluie_meteores"), "elle part en plein vol")
	await _temps(1.0)
	var hauteurs: Array = _pouvoirs.ultimes._zone.map(func(z: MeshInstance3D) -> float:
		return (z.global_transform * z.get_aabb()).get_center().y - _joueur.global_position.y)
	_verifier(hauteurs.size() == 2 and hauteurs.all(func(h: float) -> bool: return absf(h) < 0.5),
		"le cercle se dessine à sa hauteur, pas au sol %s" % [hauteurs])
	var loin := _a_plat(_pouvoirs.ultimes.centre_du_cercle(_joueur.global_position) - _joueur.global_position)
	_verifier(absf(loin - 12.0) < 0.05, "en vol, il reste à 12 m devant lui (%.2f m)" % loin)
	await _temps(4.6)
	var perdu: int = pv - cible.personnage.obtenir_pv()
	_verifier(perdu > 3 * _pouvoirs.degats(130, Catalogue.obtenir_capacite("pluie_meteores")),
		"les météores touchent le dragon à %.0f m du sol (%d dégâts)" % [_joueur.global_position.y, perdu])
	await _style("cuirasse", "epee")
	cible.touchable = true
	cible.plancher = 0
	pv = cible.personnage.obtenir_pv()
	_pouvoirs._toucher(cible, Catalogue.obtenir_capacite("coup_simple"), 100, Vector3.BACK)
	_verifier(pv - cible.personnage.obtenir_pv() == 150, "le chevalier lui fait aussi +50 %% (%d pour 100)" % (pv - cible.personnage.obtenir_pv()))
	_joueur.get_node("VolPlane").arreter()
	_donnees.personnage.invulnerable = false
	await _temps(3.0)
	volant.process_mode = Node.PROCESS_MODE_DISABLED


func _tout_s_arrete() -> void:
	print("\n-- Changer de tenue ou mourir en plein milieu --")
	await _style("cuirasse", "epee")
	await _preparer()
	_pouvoirs.remplir_la_jauge()
	_combat.lancer("geant")
	await _temps(1.0)
	await _porter("torse", "robe_magicien")
	await _temps(0.6)
	_verifier(_pouvoirs.ultime_en_cours() == "" and is_equal_approx(_joueur.get_node("Knight").scale.x, 1.0), "changer de tenue arrête le Géant")
	await _style("cuirasse", "epee")
	await _preparer()
	_pouvoirs.remplir_la_jauge()
	_combat.lancer("geant")
	await _temps(0.6)
	_combat.lancer("charge")
	await _temps(0.2)
	var ouvert := _champ()
	_donnees.personnage.modifier_pv(-999999)
	await _temps(2.0)
	_passer_l_ecran_de_fin()
	await _temps(4.0)
	_verifier(ouvert > 72.0 and _champ() == 70.0, "mourir en pleine charge remet l'image comme avant (%.1f puis %.2f)" % [ouvert, _champ()])
	_verifier(_donnees.personnage.est_vivant() and is_equal_approx(_joueur.get_node("Knight").scale.x, 1.0)
		and _pouvoirs.jauge == 0.0 and _joueur.collision_mask & 7 == 7, "mourir aussi, et tout redevient normal")


# Sur Jeanzantest, l'écran de fin attend « Recommencer » (vagues_chateau.gd).
func _passer_l_ecran_de_fin() -> void:
	var vagues := current_scene.get_node_or_null("Vagues")
	if vagues != null and vagues.get("_ecran") != null and vagues._ecran.est_ouvert():
		vagues._ecran._fermer()
