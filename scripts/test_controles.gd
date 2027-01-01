extends SceneTree
## =============================================================================
## test_controles.gd — Repousser, étourdir, ralentir, interrompre ; le gros coup
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_controles.gd
##
## Sur une plateforme en l'air, avec les vraies touches ; puis des centaines de
## projections sur la vraie carte : personne ne finit hors du sol praticable.
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là.

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const SOL := Vector3(0.0, 300.0, 0.0)
const DECOR := 1
const ARBRES := 4
const AVANT := Vector3(0.0, 0.0, 1.0)

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _donnees: Node
var _poses: Array = []
var _sans_chemin := SansChemin.new()


## Sur la plateforme, la carte des chemins est celle du sol, 300 m plus bas.
class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()

	func point_praticable(point: Vector3) -> Vector3:
		return point


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Contrôles et gros coup annoncé ===")
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _carte_de_jeu], ["repousser", _repousser], ["repetition", _repetition],
			["petit", _petit_recul], ["appels", _appels], ["choc", _chocs], ["etourdir", _etourdir], ["ralentir", _ralentir], ["resiste", _resistances],
			["sorts", _sorts], ["coup", _coup_simple], ["annonce", _gros_coup], ["suite", _suite_de_coups], ["seigneur", _seigneur], ["parade", _parades],
			["heros", _heros], ["signes", _signes], ["mort", _mort], ["traces", _traces], ["sol", _vrai_sol],
			["hache", _sol_a_la_hache]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		var carte := "jeu" if partie[0] == "jeu" else "essai"
		if _scene == null or _scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await _ouvrir(carte)
		await partie[1].call()
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Ses sorts de base sans point : ici, on juge les coups. Les essais de l'arbre répondent non.
func _sait_deja() -> bool:
	return true


func _ouvrir(carte: String) -> void:
	_poses.clear()  # ils partent avec la carte d'avant
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	Catalogue.forcer_systeme("attaque_1_zone", false)  # on compte les coups d'un seul ennemi
	await _images(5)
	# Les morts des champs de bataille dorment sous terre : ici, on pousse des ennemis debout.
	for champ in _scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.scene_file_path.ends_with("champ_des_morts.tscn")):
		champ.free()
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = root.get_node("Joueur")
	if carte == "essai" and _sait_deja():
		BancTalents.savoir(_donnees)
	_boite(SOL + Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))


func _boite(ou: Vector3, taille: Vector3, calque := DECOR) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


## [param actif] : faux, il reste planté là et n'attaque pas.
func _poser(ecart: Vector3, id := "squelette_guerrier", actif := false,
		scene := "res://scenes/ennemi.tscn") -> Node3D:
	var e: Node3D = load(scene).instantiate()
	e.id_pnj = id
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _sans_chemin
	e.pv_max = 1000000
	e.personnage.definir_pv_max(1000000)
	e.personnage.definir_pv(1000000)
	if not actif:
		e.vitesse = 0.001
		e.portee_attaque = 0.0
		var conduite: Node = e.get("_vif")
		if conduite != null:  # ni bond ni esquive, comme dans banc_combat.gd
			conduite._attente_bond = INF
			conduite._attente_esquive = INF
	_poses.append(e)
	return e


## Le joueur au départ de la plateforme, en pleine forme, sans aucun ennemi.
func _vider() -> void:
	for e in _poses:
		if is_instance_valid(e):
			e.free()
	_poses.clear()
	call_group("projectiles_ennemis", "queue_free")
	var personnage: Personnage = _donnees.personnage
	personnage.definir_pv_max(1000)
	personnage.restaurer_tout()
	_combat.interrompre()
	_combat._recharges.clear()
	var etat := _joueur.get_node_or_null(Etourdissement.NOM)
	if etat != null:
		etat.free()
		_joueur.reprendre_animation()
	_joueur.global_position = SOL + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	await _images(5)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.pressed = appuye
		Input.parse_input_event(touche)
		Input.flush_buffered_events()
		await process_frame


func _equiper(arme: String) -> void:
	_donnees.inventaire.ajouter(arme)
	_donnees.equiper("arme", arme)
	await _images(3)


func _choisir(ennemi: Node3D) -> void:
	_joueur.get_node("Ciblage").choisir(ennemi)
	var automatique := _combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.engagee = false


# --- Carte de jeu ------------------------------------------------------------

func _carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	await _vider()
	var vise := _poser(Vector3(0.0, 0.0, 2.0))
	var hache := _poser(Vector3(8.0, 0.0, 0.0), "squelette_hache")
	await _images(5)
	_verifier(ControlesEnnemi.de(vise) == null, "aucun contrôle")
	_verifier(hache.get_node_or_null("CoupAnnonce") == null, "le porteur de hache n'annonce rien")
	var avant := vise.global_position
	_combat.lancer("coup_puissant")
	await _secondes(0.5)
	_verifier(vise.personnage.obtenir_pv() == 1000000, "coup puissant : pas encore touché à 0,5 s")
	await _secondes(0.7)
	_verifier(vise.personnage.obtenir_pv() < 1000000 and _a_plat(avant, vise.global_position) < 0.1,
		"touché après 0,8 s, et il n'a pas bougé")


# --- Repousser ---------------------------------------------------------------

func _repousser() -> void:
	print("-- Repousser --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 10.0))
	await _images(5)
	var depart := e.global_position
	var c := ControlesEnnemi.de(e)
	_verifier(c != null and ControlesEnnemi.de(e) == c, "un seul composant par ennemi")
	_verifier(c.repousser(AVANT, 5.0), "accepté")
	var plus_haut := 0.0
	for i in 21:
		await physics_frame
		plus_haut = maxf(plus_haut, e.global_position.y - depart.y)
	var parcouru := e.global_position.z - depart.z
	_verifier(absf(parcouru - 5.0) < 0.15, "5 m en 0,35 s (%.2f m)" % parcouru)
	_verifier(plus_haut > 0.3 and plus_haut < 0.8, "il s'envole un peu (%.2f m)" % plus_haut)
	await _images(10)
	_verifier(e.is_on_floor() and absf(e.global_position.y - depart.y) < 0.05 and not c.tient(),
		"il est retombé et libre")
	_verifier(absf(e.global_position.z - depart.z - 5.0) < 0.2, "il ne glisse pas plus loin")

	await _vider()
	e = _poser(Vector3(0.0, 0.0, 6.0), "squelette_guerrier", true)
	await _secondes(0.3)
	depart = e.global_position
	ControlesEnnemi.de(e).repousser(AVANT, 5.0)
	await _secondes(0.35)
	_verifier(e.global_position.z - depart.z > 4.7, "en pleine course vers le joueur : repoussé quand même")
	await _secondes(2.5)
	_verifier(_a_plat(e.global_position, _joueur.global_position) < 2.5, "puis il revient se battre")


func _repetition() -> void:
	print("-- Le même contrôle, plusieurs fois --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 5.0))
	await _images(5)
	var c := ControlesEnnemi.de(e)
	var distances: Array = []
	for i in 3:
		var depart := e.global_position
		var pris: bool = c.repousser(AVANT, 5.0)
		await _secondes(1.0)
		distances.append(snappedf(_a_plat(e.global_position, depart), 0.1) if pris else -1.0)
	_verifier(absf(distances[0] - 5.0) < 0.2 and absf(distances[1] - 2.5) < 0.2 and distances[2] == -1.0,
		"entier, moitié, puis refusé (%s)" % [distances])
	_verifier(c.etourdir(1.0), "un autre contrôle, lui, passe")
	await _secondes(2.5)
	_verifier(not c.repousser(AVANT, 5.0), "4,5 s après le dernier : toujours refusé")
	await _secondes(1.6)
	var ici := e.global_position
	_verifier(c.repousser(AVANT, 5.0), "6 s après le dernier : accepté")
	await _secondes(0.5)
	_verifier(absf(_a_plat(e.global_position, ici) - 5.0) < 0.2, "et de nouveau entier (%.1f m)" % _a_plat(e.global_position, ici))


## Un petit recul (2 m au plus) n'est pas un contrôle : jamais refusé, il ne
## compte pas, et n'arrête ni l'ennemi ni son coup.
func _petit_recul() -> void:
	print("-- Le petit recul --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 5.0))
	await _images(5)
	var c := ControlesEnnemi.de(e)
	var distances: Array = []
	var refus := 0
	for i in 5:
		var depart := e.global_position
		e.repousser(AVANT, 1.5)
		await _images(3)
		refus += _textes("Résiste")
		await _secondes(0.65)
		distances.append(snappedf(_a_plat(e.global_position, depart), 0.1))
	_verifier(distances.all(func(d: float) -> bool: return absf(d - 1.5) < 0.15),
		"cinq de suite, tous entiers (%s)" % [distances])
	_verifier(refus == 0, "jamais « Résiste »")
	var ici := e.global_position
	_verifier(c.repousser(AVANT, 5.0), "ensuite un vrai contrôle prend")
	await _secondes(0.5)
	_verifier(absf(_a_plat(e.global_position, ici) - 5.0) < 0.2, "et en entier")

	await _vider()
	e = _poser(Vector3(0.0, 0.0, 2.0))
	await _images(5)
	e._impact_dans = 0.3
	e.repousser(AVANT, 1.5)
	await _images(3)
	_verifier(e._impact_dans > 0.0 and not ControlesEnnemi.de(e).tient(), "son coup parti continue")

	for cas in [[1.5, false], [2.0, true]]:
		await _vider()
		var devant := _poser(Vector3(0.0, 0.0, 5.0))
		var derriere := _poser(Vector3(0.0, 0.0, 7.0))
		await _images(5)
		devant.repousser(AVANT, cas[0])
		await _secondes(0.5)
		_verifier(ControlesEnnemi.de(devant).etourdi() == cas[1] and ControlesEnnemi.de(derriere).etourdi() == cas[1],
			"%.1f m contre un autre : %s" % [cas[0], "choc" if cas[1] else "pas de choc"])


## Les appels d'ennemi.gd, ceux de la carte Jeanzantest (#276).
func _appels() -> void:
	print("-- ennemi.repousser(), ennemi.etourdir() --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 5.0))
	await _images(5)
	var depart := e.global_position
	e.repousser(AVANT, 3.5)
	e.etourdir(1.0)
	await _secondes(0.5)
	_verifier(absf(_a_plat(e.global_position, depart) - 3.5) < 0.2 and ControlesEnnemi.de(e).etourdi(),
		"repoussé puis étourdi, d'un même coup")
	await _secondes(1.0)
	_verifier(not ControlesEnnemi.de(e).etourdi(), "libre une seconde après l'arrivée")
	e.repousser(AVANT, 0.0)
	e.etourdir(0.0)
	await _images(3)
	_verifier(not ControlesEnnemi.de(e).tient() and ControlesEnnemi.de(e).etourdir(1.0), "zéro : rien, et cela ne compte pas")


# --- Chocs -------------------------------------------------------------------

func _chocs() -> void:
	print("-- Projeté contre quelque chose --")
	await _vider()
	var devant := _poser(Vector3(0.0, 0.0, 5.0))
	var derriere := _poser(Vector3(0.3, 0.0, 8.0))
	await _images(5)
	ControlesEnnemi.de(devant).repousser(AVANT, 5.0)
	await _secondes(0.5)
	var a := ControlesEnnemi.de(devant)
	var b := ControlesEnnemi.de(derriere)
	_verifier(a.etourdi() and b.etourdi(), "contre un autre ennemi : les deux étourdis")
	_verifier(devant.global_position.z < derriere.global_position.z, "le premier s'arrête au choc (%.1f m)" % (
		devant.global_position.z - SOL.z))
	var recul := derriere.global_position.z - SOL.z - 8.0
	_verifier(recul > 0.6 and recul < 1.3, "le second recule un peu (%.1f m)" % recul)
	await _secondes(1.0)
	_verifier(a.etourdi() and b.etourdi(), "toujours, 1 s plus tard")
	await _secondes(0.9)
	_verifier(not a.etourdi() and not b.etourdi(), "libres après 1,5 s d'étourdissement")

	await _vider()
	devant = _poser(Vector3(0.0, 0.0, 5.0))
	var gauche := _poser(Vector3(-0.8, 0.0, 7.0))
	var droite := _poser(Vector3(0.8, 0.0, 7.0))
	await _images(5)
	ControlesEnnemi.de(devant).repousser(AVANT, 5.0)
	await _secondes(0.6)
	_verifier([devant, gauche, droite].all(func(x) -> bool: return ControlesEnnemi.de(x).etourdi()),
		"dans un groupe serré : les trois")

	await _vider()
	devant = _poser(Vector3(0.0, 0.0, 5.0))
	var de_cote := _poser(Vector3(1.4, 0.0, 9.0))
	await _images(5)
	ControlesEnnemi.de(devant).repousser(AVANT, 5.0)
	await _secondes(0.6)
	_verifier(ControlesEnnemi.de(de_cote).etourdi(), "un ennemi à 19° de l'axe : la trajectoire va vers lui")

	await _vider()
	devant = _poser(Vector3(0.0, 0.0, 5.0))
	var voisin := _poser(Vector3(0.0, 0.0, 4.2))
	var loin := _poser(Vector3(4.0, 0.0, 7.0))
	await _images(5)
	ControlesEnnemi.de(devant).repousser(AVANT, 5.0)
	await _secondes(0.6)
	_verifier(not ControlesEnnemi.de(devant).etourdi() and not ControlesEnnemi.de(voisin).etourdi()
		and not ControlesEnnemi.de(loin).etourdi(), "ceux de derrière et de côté ne comptent pas")

	for cas in [["un mur", DECOR, Vector3(6.0, 4.0, 0.6)], ["un arbre", ARBRES, Vector3(0.5, 4.0, 0.5)],
			["un rocher bas", DECOR, Vector3(2.0, 1.2, 2.0)]]:
		await _vider()
		var e := _poser(Vector3(0.0, 0.0, 5.0))
		var taille: Vector3 = cas[2]
		var obstacle := _boite(SOL + Vector3(0.0, taille.y / 2.0, 8.0 + taille.z / 2.0), taille, cas[1])
		await _images(5)
		ControlesEnnemi.de(e).repousser(AVANT, 5.0)
		await _secondes(0.5)
		_verifier(ControlesEnnemi.de(e).etourdi() and e.global_position.z < SOL.z + 8.0,
			"contre %s : étourdi devant (%.1f m)" % [cas[0], e.global_position.z - SOL.z])
		obstacle.free()

	await _vider()
	devant = _poser(Vector3(0.0, 0.0, 5.0))
	derriere = _poser(Vector3(0.0, 0.0, 7.0))
	await _images(5)
	ControlesEnnemi.de(devant).repousser(AVANT, 5.0, false)
	await _secondes(0.5)
	_verifier(devant.global_position.z > SOL.z + 9.7 and not ControlesEnnemi.de(devant).etourdi()
		and not ControlesEnnemi.de(derriere).etourdi(), "sans choc (l'aimant) : il passe, personne n'est étourdi")


# --- Étourdir, ralentir ------------------------------------------------------

func _etourdir() -> void:
	print("-- Étourdir --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 1.4), "squelette_guerrier", true)
	while e._impact_dans < 0.0:
		await physics_frame
	var pv: int = _combat.stats.pv_courants
	var ici := e.global_position
	var c := ControlesEnnemi.de(e)
	_verifier(c.etourdir(1.5) and c.etourdi(), "étourdi en plein coup")
	await _secondes(1.4)
	_verifier(c.etourdi() and _combat.stats.pv_courants >= pv and _a_plat(e.global_position, ici) < 0.05,
		"1,4 s : son coup n'est pas parti, il n'a pas bougé")
	await _secondes(0.2)
	_verifier(not c.etourdi(), "libre après 1,5 s")
	await _secondes(2.0)
	_verifier(_combat.stats.pv_courants < pv, "puis il se bat de nouveau")

	await _vider()
	e = _poser(Vector3(0.0, 0.0, 40.0), "squelette_guerrier", true)
	await _images(5)
	_verifier(e.etat == e.Etat.REPOS, "un ennemi au repos, trop loin pour voir le joueur")
	ControlesEnnemi.de(e).etourdir(0.5)
	await _secondes(0.7)
	_verifier(e.etat == e.Etat.POURSUITE, "étourdi, il se réveille en colère")


func _ralentir() -> void:
	print("-- Ralentir, immobiliser --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 14.0), "squelette_guerrier", true)
	await _secondes(0.4)
	var c := ControlesEnnemi.de(e)
	var normale: float = e.vitesse
	var ici := e.global_position
	_verifier(c.ralentir(0.5, 1.0), "accepté")
	await _secondes(0.5)
	var allure := _a_plat(e.global_position, ici) / 0.5
	_verifier(absf(allure - normale * 0.5) < 0.4, "moitié moins vite (%.1f m/s au lieu de %.1f)" % [allure, normale])
	await _secondes(0.6)
	_verifier(is_equal_approx(e.vitesse, normale), "sa vitesse revient après 1 s")
	_verifier(c.ralentir(0.5, 2.0), "une deuxième fois")
	await _secondes(1.1)
	_verifier(is_equal_approx(e.vitesse, normale), "deux fois moins longtemps")
	_verifier(not c.ralentir(0.5, 2.0), "la troisième, non")

	await _vider()
	e = _poser(Vector3(0.0, 0.0, 14.0), "squelette_guerrier", true)
	await _secondes(0.3)
	c = ControlesEnnemi.de(e)
	_verifier(not c.immobiliser(1.0, true), "suite d'un ralentissement qui n'a pas eu lieu : refusée")
	c.ralentir(0.5, 0.5)
	await _secondes(0.55)
	_verifier(c.immobiliser(1.0, true), "ralenti puis immobilisé : la suite est acceptée")
	ici = e.global_position
	await _secondes(0.9)
	_verifier(_a_plat(e.global_position, ici) < 0.1 and not c.etourdi(), "il ne marche plus, sans être étourdi")
	await _secondes(0.6)
	_verifier(_a_plat(e.global_position, ici) > 1.0, "puis il repart, au bout d'une seconde entière")
	_verifier(c.ralentir(0.5, 2.0), "la suite n'a pas compté comme une répétition")

	await _vider()
	e = _poser(Vector3(0.0, 0.0, 1.4), "squelette_guerrier", true)
	await _images(5)
	ControlesEnnemi.de(e).immobiliser(3.0)
	var pv: int = _combat.stats.pv_courants
	await _secondes(2.0)
	_verifier(_combat.stats.pv_courants < pv, "immobilisé au contact, il frappe quand même")


func _resistances() -> void:
	print("-- Boss, gardiens, mannequin --")
	await _vider()
	var cethiel := _poser(Vector3(0.0, 0.0, 12.0), "dragon_boss", false, "res://scenes/boss.tscn")
	await _images(5)
	var c := ControlesEnnemi.de(cethiel)
	var ici := cethiel.global_position
	_verifier(c != null and c.resiste(), "Cethiel résiste")
	_verifier(not c.repousser(AVANT, 5.0) and not c.etourdir(1.0) and not c.ralentir(0.5, 1.0)
		and not c.immobiliser(1.0) and not c.interrompre(), "tout est refusé")
	await _secondes(0.5)
	_verifier(_a_plat(cethiel.global_position, ici) < 0.3, "il ne bouge pas")
	_verifier(_textes("Résiste") == 1, "« Résiste » s'affiche une fois, pas cinq (%d)" % _textes("Résiste"))

	await _vider()
	var projete := _poser(Vector3(0.0, 0.0, 5.0))
	cethiel = _poser(Vector3(0.0, 0.0, 9.0), "dragon_boss", false, "res://scenes/boss.tscn")
	await _images(5)
	ControlesEnnemi.de(projete).repousser(AVANT, 5.0)
	await _secondes(0.5)
	_verifier(ControlesEnnemi.de(projete).etourdi() and not ControlesEnnemi.de(cethiel).etourdi()
		and _textes("Résiste") == 0, "projeté contre un boss : lui seul est étourdi")

	var gardien: Node = load("res://scripts/gardien.gd").new()
	_verifier(not gardien.repoussable(), "un gardien d'île résiste aussi")
	gardien.free()
	await _vider()
	var mannequin := _poser(Vector3(0.0, 0.0, 2.0), "mannequin", false, "res://scenes/mannequin.tscn")
	mannequin.vitesse = 0.0
	await _images(5)
	_verifier(ControlesEnnemi.de(mannequin) == null, "le mannequin n'a pas de contrôles")
	_verifier(ControlesEnnemi.de(_joueur) == null and ControlesEnnemi.de(null) == null, "ni ce qui n'est pas un ennemi")


# --- Les sorts du héros ------------------------------------------------------

func _sorts() -> void:
	print("-- Les sorts, avec les vraies touches --")
	await _vider()
	await _equiper("epee")
	var e := _poser(Vector3(0.0, 0.0, 2.0))
	await _images(5)
	_choisir(e)
	var depart := e.global_position
	await _touche(KEY_1)
	var images := 0
	while e.personnage.obtenir_pv() == 1000000 and images < 120:
		await physics_frame
		images += 1
	_verifier(images / 60.0 < 0.36, "coup puissant : il touche en %.2f s" % (images / 60.0))
	await _secondes(0.45)
	_verifier(absf(e.global_position.z - depart.z - 5.0) < 0.3, "et repousse de 5 m (%.1f)" % (e.global_position.z - depart.z))
	var ecrits: Array = _scene.get_node("ChiffresDegats")._actifs.filter(func(c) -> bool: return c.cible == e)
	_verifier(ecrits.size() == 1 and ecrits[0].total == 1000000 - e.personnage.obtenir_pv() and _chiffres() == 0,
		"les dégâts s'affichent, une seule fois")

	for arme in ["arc", "arbalete"]:
		await _vider()
		await _equiper(arme)
		e = _poser(Vector3(0.0, 0.0, 12.0))
		await _images(5)
		_choisir(e)
		depart = e.global_position
		await _touche(KEY_1)
		await _secondes(1.2)
		_verifier(e.personnage.obtenir_pv() < 1000000 and absf(e.global_position.z - depart.z - 2.0) < 0.3,
			"tir puissant (%s) : repousse de 2 m (%.1f)" % [arme, e.global_position.z - depart.z])

	await _vider()
	e = _poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	_choisir(e)
	_combat.lancer("foudre")
	await _secondes(2.1)
	_verifier(e.personnage.obtenir_pv() < 1000000 and ControlesEnnemi.de(e).etourdi(), "foudre : étourdi")
	await _secondes(1.2)
	_verifier(ControlesEnnemi.de(e).etourdi(), "encore 1,3 s après")
	await _secondes(0.4)
	_verifier(not ControlesEnnemi.de(e).etourdi(), "libre après 1,5 s")
	await _equiper("epee")

	Catalogue.forcer_systeme("attaque_1_zone", true)
	await _vider()
	e = _poser(Vector3(0.0, 0.0, 2.0))
	var voisin := _poser(Vector3(3.0, 0.0, 2.0))
	await _images(5)
	_choisir(e)
	depart = e.global_position
	var a_cote := voisin.global_position
	await _touche(KEY_1)
	await _secondes(0.9)
	_verifier(absf(e.global_position.z - depart.z - 5.0) < 0.3 and _a_plat(a_cote, voisin.global_position) < 0.1
		and voisin.personnage.obtenir_pv() == e.personnage.obtenir_pv() and e.personnage.obtenir_pv() < 1000000,
		"touche 1 en zone (test) : le voisin est blessé autant, seule la cible recule")
	Catalogue.forcer_systeme("attaque_1_zone", false)


func _coup_simple() -> void:
	print("-- Un coup simple n'arrête pas un coup, un coup puissant si --")
	for cas in [["coup simple", false], ["coup puissant", true]]:
		await _vider()
		await _equiper("epee")
		var e := _poser(Vector3(0.0, 0.0, 1.4), "squelette_guerrier", true)
		while e._impact_dans < 0.0:
			await physics_frame
		var pv: int = _combat.stats.pv_courants
		if cas[1]:
			_choisir(e)
			await _touche(KEY_1)
		else:
			e.subir_degats(30)
		await _secondes(0.8)
		_verifier((_combat.stats.pv_courants >= pv) == cas[1], "%s : le coup de l'ennemi %s" % [cas[0],
			"est arrêté" if cas[1] else "part quand même"])


# --- Le gros coup du porteur de hache ----------------------------------------

## Attend que le porteur de hache lève son arme. Renvoie son coup annoncé.
func _attendre_l_annonce(hache: Node3D) -> Node:
	var coup := hache.get_node_or_null("CoupAnnonce")
	for i in 300:
		if coup != null and coup.annonce > 0.0:
			break
		await physics_frame
	return coup


func _gros_coup() -> void:
	print("-- Le gros coup du porteur de hache --")
	await _vider()
	var hache := _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
	var coup := await _attendre_l_annonce(hache)
	if coup == null:
		_verifier(false, "le porteur de hache annonce un gros coup")
		return
	_verifier(coup.annonce > 0.85, "annoncé 0,9 s à l'avance")
	await _images(2)
	var zones := get_nodes_in_group("annonce_sol")
	_verifier(zones.size() == 1, "un cercle au sol")
	var couleur := _couleur(zones[0]) if not zones.is_empty() else Color.BLACK
	_verifier(couleur.r > 0.6 and couleur.g > 0.45 and couleur.b < couleur.g - 0.2, "jaune ou or : on peut le parer (%s)" % couleur)
	var pv: int = _combat.stats.pv_courants
	var ici := hache.global_position
	await _secondes(0.8)
	_verifier(_combat.stats.pv_courants >= pv and _a_plat(hache.global_position, ici) < 0.05, "pendant l'annonce : rien, et il ne bouge pas")
	await _secondes(0.2)
	var perdus: int = pv - _combat.stats.pv_courants
	var sans_armure := 1000.0 * RegleDegats.avant_armure(hache.donnees["geste_annonce"]["degats_part"], hache.rarete_de_reference())
	_verifier(perdus > sans_armure * 0.62 and perdus <= roundi(sans_armure),
		"resté dedans : un gros coup (%d de vie sur 1000, %d au plus)" % [perdus, roundi(sans_armure)])
	_verifier(Etourdissement.est_etourdi(_joueur), "et étourdi")
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "le cercle a disparu")
	# Jaune non paré : un coup doré, étourdi 1,5 s (coup_dore.gd), plus les 0,8 s d'un coup ordinaire.
	await _secondes(0.85)
	_verifier(Etourdissement.est_etourdi(_joueur), "coup doré non paré : encore étourdi après 0,8 s")
	await _secondes(0.75)
	_verifier(not Etourdissement.est_etourdi(_joueur), "libre après 1,5 s")

	await _vider()
	hache = _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
	coup = await _attendre_l_annonce(hache)
	pv = _combat.stats.pv_courants
	await _secondes(0.45)  # le temps de réagir
	Input.action_press("reculer")
	await _secondes(0.5)
	Input.action_release("reculer")
	_verifier(coup.annonce <= 0.0 and _combat.stats.pv_courants >= pv and not Etourdissement.est_etourdi(_joueur),
		"reculer 0,45 s après l'annonce suffit pour l'éviter (à %.1f m)" % _a_plat(_joueur.global_position, hache.global_position))

	for cas in [["repoussé", func(c: Node) -> void: c.repousser(AVANT, 5.0)],
			["étourdi", func(c: Node) -> void: c.etourdir(1.0)],
			["interrompu", func(c: Node) -> void: c.interrompre()]]:
		await _vider()
		hache = _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
		coup = await _attendre_l_annonce(hache)
		pv = _combat.stats.pv_courants
		await _secondes(0.4)
		cas[1].call(ControlesEnnemi.de(hache))
		await _images(2)
		_verifier(coup.annonce <= 0.0 and get_nodes_in_group("annonce_sol").is_empty()
			and _textes("Interrompu") == 1, "%s pendant qu'il lève : « Interrompu », le cercle disparaît" % cas[0])
		await _secondes(0.55)
		_verifier(_combat.stats.pv_courants >= pv, "    le gros coup ne part pas")

	await _vider()
	hache = _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
	coup = await _attendre_l_annonce(hache)
	hache.subir_degats(30)
	await _images(2)
	_verifier(coup.annonce > 0.0, "un coup simple ne l'arrête pas")

	await _vider()
	var haches: Array = [-1.2, 0.0, 1.2].map(func(x: float) -> Node3D:
		return _poser(Vector3(x, 0.0, 2.5), "squelette_hache", true))
	var ensemble := 0
	for i in 120:
		await physics_frame
		ensemble = maxi(ensemble, haches.filter(func(h) -> bool: return h.get_node("CoupAnnonce").annonce > 0.0).size())
	_verifier(ensemble == 2, "trois porteurs de hache : jamais plus de deux gros coups à la fois (%d)" % ensemble)


# Un disque de couleur, ou le liseré du système « effets_heros ».
func _couleur(zone: Node3D) -> Color:
	var matiere: Material = zone.material_override
	return matiere.get_shader_parameter("couleur") if matiere is ShaderMaterial else matiere.albedo_color


# Un chef : deux coups qui se parent, un large qui s'évite, puis il souffle.
func _suite_de_coups() -> void:
	print("-- Une suite de gros coups --")
	await _vider()
	var chef := _poser(Vector3(0.0, 0.0, 2.0), "squelette_hache", true)
	chef.inebranlable = true
	chef.donnees = chef.donnees.duplicate(true)
	chef.donnees["geste_annonce"].merge({"degats_part": 0.001, "etourdi_s": 0.0, "repos_s": 0.0, "recharge_s": 0.0}, true)
	# Un squelette ordinaire tient le rôle : sans ses habitudes, qu'un chef n'a pas. Son repos dépend
	# de l'issue du coup, et il enchaîne parfois un second coup, au hasard (conduite_vive.gd).
	chef.donnees["geste_annonce"].erase("repos_selon")
	if chef._vif != null:
		chef.coup_donne.disconnect(chef._vif._apres_un_coup)
		chef._vif._attente_bond = INF
		chef._vif._attente_esquive = INF
	var coup: Node = chef.get_node("CoupAnnonce")
	coup._suite = [{"annonce_s": 0.5, "puis_s": 0.2}, {"annonce_s": 0.4, "puis_s": 0.2},
		{"annonce_s": 0.9, "rayon_m": 4.0, "parable": false, "repos_s": 1.5}]
	var instants := []
	coup.commence.connect(func() -> void: instants.append([Engine.get_physics_frames() / 60.0, coup.fiche["parable"], coup.fiche["rayon_m"]]))
	await _secondes(1.6)
	_verifier(ControlesEnnemi.de(chef).resiste(), "un chef ne se laisse ni repousser ni étourdir")
	await _secondes(5.0)
	_verifier(instants.size() >= 5 and instants.slice(0, 5).map(func(i: Array) -> bool: return i[1]) == [true, true, false, true, true],
		"deux à parer, un à éviter, et il recommence : %s" % [instants])
	if instants.size() < 4:
		return
	_verifier(instants[2][2] == 4.0 and instants[0][2] == chef.donnees["geste_annonce"]["rayon_m"], "chacun à sa taille")
	var ecarts := range(3).map(func(i: int) -> float: return instants[i + 1][0] - instants[i][0])
	_verifier(ecarts[0] < 1.0 and ecarts[1] < 1.0 and ecarts[2] > 2.3, "serrés, puis il souffle : %s s" % [ecarts])


# Le seigneur draugr, avec sa vraie fiche : trois coups, trois gestes, et le prix d'une erreur.
func _seigneur() -> void:
	print("-- Les trois coups du seigneur draugr --")
	await _vider()
	var chef := _poser(Vector3(0.0, 0.0, 2.0), "seigneur_draugr", true)
	var coup: Node = chef.get_node("CoupAnnonce")
	var vus := []
	coup.commence.connect(func() -> void: vus.append([coup.fiche["nom"], str(chef.lecteur.current_animation).get_file(),
		coup.fiche["parable"], coup.fiche["degats_part"]]))
	for i in 12:
		await _secondes(0.5)
		_combat.stats.pv_courants = _combat.stats.pv_max  # il encaisse tout : ici, on regarde les gestes
		if vus.size() >= 3:
			break
	_verifier(vus.size() >= 3 and vus.slice(0, 3).map(func(v: Array) -> String: return v[1])
		== ["2H_Melee_Attack_Slice", "2H_Melee_Attack_Chop", "2H_Melee_Attack_Spin"], "chaque coup a son geste : %s" % [vus])
	if vus.size() < 3:
		return
	_verifier(vus.slice(0, 3).map(func(v: Array) -> bool: return v[2]) == [true, true, false], "deux se parent, le troisième s'évite")
	_verifier(vus[0][3] <= 0.15 and vus[1][3] <= 0.15 and vus[2][3] <= 0.25, "15 %% de la vie au plus pour les deux premiers, 25 %% pour le grand")


func _parades() -> void:
	print("-- Le bouclier contre le gros coup --")
	for parable in [true, false]:
		await _vider()
		var hache := _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
		var coup := hache.get_node_or_null("CoupAnnonce")
		if coup == null:
			_verifier(false, "le porteur de hache annonce un gros coup")
			return
		coup.fiche = coup.fiche.merged({"parable": parable}, true)
		await _attendre_l_annonce(hache)
		await _images(2)
		var couleur := _couleur(get_nodes_in_group("annonce_sol")[0])
		var pv: int = _combat.stats.pv_courants
		await _touche(KEY_2)
		_verifier(_combat.bouclier_leve(), "bouclier levé")
		await _secondes(1.0)
		if parable:
			_verifier(couleur.g > 0.45 and _combat.stats.pv_courants >= pv and not Etourdissement.est_etourdi(_joueur),
				"jaune ou or : le bouclier arrête tout")
			_verifier(is_equal_approx(hache.fragilite, 1.5), "et parer rapporte : il reste ouvert, chaque coup compte %.1f fois" % hache.fragilite)
			await _secondes(1.0)
			_verifier(is_equal_approx(hache.fragilite, 1.5), "encore ouvert une seconde plus tard")
			# Touché : il enchaîne. Esquivé : une seconde d'arrêt, sans être plus fragile.
			for cas: Array in [["touché", 0.0], ["esquivé", 1.0]]:
				await _vider()
				hache = _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
				coup = hache.get_node("CoupAnnonce")
				await _attendre_l_annonce(hache)
				if cas[0] == "esquivé":
					_joueur.global_position += Vector3(0.0, 0.0, -7.0)
				for i in 120:
					await physics_frame
					if coup.annonce <= 0.0:
						break
				_verifier(hache.fragilite == 1.0 and absf(coup._repos - cas[1]) < 0.1, "%s : arrêté %.1f s, pas plus fragile" % [cas[0], coup._repos])
		else:
			_verifier(couleur.g < 0.4 and couleur.r > 0.6 and _combat.stats.pv_courants < pv, "rouge ou braise : le bouclier n'y peut rien")


func _heros() -> void:
	print("-- Le héros étourdi par un ennemi ordinaire --")
	await _vider()
	_verifier(Etourdissement.sonner(_joueur, 3.0), "accepté")
	var etat := _joueur.get_node(Etourdissement.NOM)
	_verifier(etat.restant <= 0.8, "même demandé pour 3 s : 0,8 s au plus")
	await _images(3)
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	_verifier(lecteur.current_animation != "etourdi/Death_A" and lecteur.current_animation.begins_with("etourdi/"),
		"il vacille sans tomber (%s)" % lecteur.current_animation)
	await _secondes(1.0)
	_verifier(not Etourdissement.est_etourdi(_joueur), "libre")
	_verifier(not Etourdissement.sonner(_joueur, 0.8), "aussitôt après : refusé")
	await _secondes(5.0)
	_verifier(not Etourdissement.sonner(_joueur, 0.8), "5 s après : refusé")
	await _secondes(1.0)
	_verifier(Etourdissement.sonner(_joueur, 0.8), "6 s après : de nouveau possible")
	await _secondes(1.0)
	Etourdissement.appliquer(_joueur, 3.0)
	await _images(3)
	_verifier(lecteur.current_animation == "etourdi/Death_A", "un étourdissement long (Cethiel) le fait toujours tomber")


# --- Ce qu'on voit -----------------------------------------------------------

func _textes(mots: String) -> int:
	return get_nodes_in_group("textes_de_combat").filter(func(t) -> bool: return t.text == mots).size()


func _chiffres() -> int:
	return get_nodes_in_group("textes_de_combat").filter(func(t) -> bool: return t.text.is_valid_int()).size()


func _signes() -> void:
	print("-- Les signes --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 5.0))
	await _images(5)
	var c := ControlesEnnemi.de(e)
	c.etourdir(0.5)
	await _images(3)
	_verifier(SigneEtourdi.de(e) != null and e.find_child("Etoiles", true, false) == null, "étourdi : il titube, sans étoiles")
	await _secondes(0.6)
	_verifier(SigneEtourdi.de(e) == null and absf(e.modele_racine.rotation.z) < 0.01, "à la fin : il se tient droit")
	c.repousser(AVANT, 5.0)
	await _images(6)
	_verifier(absf(e.modele_racine.rotation.x) > 0.15, "repoussé : le corps penche")
	await _secondes(0.6)
	_verifier(absf(e.modele_racine.rotation.x) < 0.01, "puis se redresse")
	c.ralentir(0.5, 0.5)
	await _images(3)
	var givre := e.find_child("Givre", true, false) as Node3D
	_verifier(givre != null and givre.visible, "ralenti : du givre")
	var givrees := func() -> int: return e.modele_racine.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.material_overlay is ShaderMaterial).size()
	_verifier(givrees.call() > 0 and not givre is MeshInstance3D, "sur son corps (%d pièces), pas un disque au sol" % givrees.call())
	var brume := e.get_node_or_null("BrumeFroide") as MultiMeshInstance3D
	_verifier(brume != null and brume.visible, "    une brume froide à ses pieds, pour le voir de loin")
	# D'après son réglage : sans écran, Godot ne rend pas la place des volutes d'un MultiMesh.
	var large: float = load("res://scripts/givre_du_ralenti.gd").reglages()["brume"]["taille_m"] * 1.2
	_verifier(brume != null and brume.multimesh.instance_count <= 10 and large < 0.8, "    peu de volutes, et petites (%.2f m au plus) : légère à dessiner" % large)
	await _secondes(0.6)
	_verifier(givre != null and not givre.visible, "qui disparaît")
	await _secondes(1.0)
	_verifier(givrees.call() == 0 and brume != null and not brume.visible, "le corps a repris ses matières, la brume est partie")
	c.ralentir(0.5, 0.5)
	await _images(3)
	_verifier(givre.visible and givrees.call() > 0 and brume.visible, "ralenti une deuxième fois : le givre et la brume reviennent")
	await _secondes(2.0)
	Catalogue.forcer_systeme("effets_heros", false)  # comme sur la carte de jeu et Jeanzantest
	var signes: Node = load("res://scripts/signes_controles.gd").new()
	var ancien: Node = signes._creer_givre()
	Catalogue.forcer_systeme("effets_heros", true)
	_verifier(ancien is MeshInstance3D, "sans « effets_heros » : l'ancien signe, inchangé")
	ancien.free()
	signes.free()
	await _secondes(1.5)
	_verifier(get_nodes_in_group("textes_de_combat").is_empty(), "aucun texte ne reste")


# Ce que la partie garde de ces essais : outils/lire_partie.py les cherche.
func _traces() -> void:
	print("-- Le journal de partie --")
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	journal.verbosite = "minimal"
	root.add_child(journal)
	var modules: Dictionary = root.get_node("Debug")._modules
	modules["log"] = journal
	var combat: Node = load("res://scripts/debug_combat.gd").new()
	root.add_child(combat)
	modules["combat"] = combat

	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 5.0))
	_poser(Vector3(0.0, 0.0, 9.0))
	var seul := _poser(Vector3(8.0, 0.0, 5.0))
	await _images(5)
	ControlesEnnemi.de(e).repousser(AVANT, 5.0)
	await _secondes(0.6)
	var c := ControlesEnnemi.de(seul)
	c.repousser(AVANT, 2.0)
	c.ralentir(0.5, 1.0)
	for i in 3:
		c.etourdir(1.0)
	for suite in ["touché", "paré", "esquivé", "arrêté"]:
		await _vider()
		var hache := _poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
		if await _attendre_l_annonce(hache) == null:
			break
		match suite:
			"paré": _combat.lancer("blocage")
			"esquivé": _joueur.global_position -= AVANT * 10.0
			"arrêté": ControlesEnnemi.de(hache).repousser(AVANT, 5.0)
		await _secondes(1.0)

	var combat_ecrit: String = combat.chemin
	var lignes := FileAccess.get_file_as_string(journal._chemin_fichier)
	for voulue in ["contrôle : squelette_guerrier#\\d+ repoussé de 5.0 m, en ", "projeté contre squelette_guerrier#\\d+",
			"reculé de 2.0 m", "ralenti 1.0 s", "étourdi 1.0 s", "résiste", "gros coup de squelette_hache#\\d+ : annoncé",
			" : touché", " : paré", " : esquivé", "arrêté dans son gros coup"]:
		_verifier(RegEx.create_from_string("\\[combat\\] .*" + voulue).search(lignes) != null, "au journal : « %s »" % voulue)
	modules.erase("combat")
	combat.free()  # son fichier se ferme
	var coups: Array = []
	for texte in FileAccess.get_file_as_string(combat_ecrit).split("\n", false):
		var ligne: Dictionary = JSON.parse_string(texte)
		if ligne.get("avec", "") == "gros coup" and ligne["de"].begins_with("squelette_hache#"):
			coups.append(ligne)
	_verifier(coups.any(func(l: Dictionary) -> bool: return l["pris"] > 0)
		and coups.any(func(l: Dictionary) -> bool: return l.get("evite", "") == "bouclier"),
		"au journal de combat : « gros coup », pris et arrêté au bouclier")
	modules.erase("log")
	DirAccess.remove_absolute(combat_ecrit)
	DirAccess.remove_absolute(journal._chemin_fichier)
	journal.free()


func _mort() -> void:
	print("-- Mort pendant un contrôle --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 5.0))
	await _images(5)
	var c := ControlesEnnemi.de(e)
	c.etourdir(5.0)
	c.ralentir(0.5, 5.0)
	await _images(5)
	e.subir_degats(10000000)
	await _images(5)
	_verifier(not c.etourdi() and not c.tient(), "tué, il n'est plus étourdi")
	_verifier(SigneEtourdi.de(e) == null, "plus rien sur le corps")
	_verifier(not c.repousser(AVANT, 5.0) and not c.etourdir(1.0), "un mort ne se contrôle plus")
	var hache := _poser(Vector3(0.0, 0.0, 1.5), "squelette_hache", true)
	if await _attendre_l_annonce(hache) != null:
		hache.subir_degats(10000000)
		await _images(5)
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "tué pendant son annonce : le cercle disparaît")
	hache = _poser(Vector3(0.0, 0.0, 1.5), "squelette_hache", true)
	if await _attendre_l_annonce(hache) != null:
		hache.oublier_joueur()
		await _images(3)
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "le héros meurt pendant l'annonce : il renonce")


# --- La vraie carte ----------------------------------------------------------

## Des projections depuis les postes des ennemis, puis depuis le bord des murs,
## des rochers et des ravins (les sommets de la carte des chemins).
func _vrai_sol() -> void:
	print("-- Sur la vraie carte, il retombe toujours sur un sol praticable --")
	var navigation := await _vraie_navigation()
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes().map(func(p): return p["position"])
	var bords := _bords(navigation)
	await _projeter_depuis("postes", postes + postes, navigation)
	await _projeter_depuis("bords", bords.slice(0, 480), navigation)
	await _dans_le_vide(bords, navigation)


## Le plus long recul du héros : le coup puissant à la hache.
func _sol_a_la_hache() -> void:
	var metres: float = Catalogue.capacite_selon_arme("coup_puissant", "hache")["recul"]
	print("-- Sur la vraie carte, poussé de %.1f m par la hache --" % metres)
	var navigation := await _vraie_navigation()
	await _projeter_depuis("bords", _bords(navigation).slice(0, 240), navigation, metres)


func _vraie_navigation() -> Node:
	await _vider()
	var temoin := _poser(Vector3.ZERO)
	var navigation: Node = load("res://scripts/navigation_ennemis.gd").pour(temoin)
	while not navigation.est_prete():
		await process_frame
	return navigation


func _bords(navigation: Node) -> Array:
	seed(27)
	var bords := Array(navigation._maillage.get_vertices())
	bords.shuffle()
	return bords


## Poussé dans le vide : il continue en bas si le héros y est. Le héros resté en
## haut, sans chemin pour y remonter, il y est reposé.
func _dans_le_vide(points: Array, navigation: Node) -> void:
	var rebord := _un_rebord(points, navigation)
	_verifier(not rebord.is_empty(), "un rebord sans chemin entre le haut et le bas %s" % [rebord])
	if rebord.is_empty():
		return
	for en_bas in [true, false]:
		await _vider()
		var e := _poser(Vector3.ZERO)
		e._navigation = navigation
		e.deplacer_poste(rebord["haut"] + Vector3.UP * 0.1)
		_joueur.global_position = Vector3.UP * 0.2 + (rebord["bas"] if en_bas else rebord["derriere"])
		await _images(60)
		var depart: Vector3 = e.global_position
		var pose: bool = e.is_on_floor()
		ControlesEnnemi.de(e).repousser(rebord["vers"], 5.0)
		var plus_bas := depart.y
		for i in 60 * 8:  # la chute, étourdi s'il a heurté le mur, puis 3 s à chercher un chemin
			await physics_frame
			plus_bas = minf(plus_bas, e.global_position.y)
		var tombe: float = depart.y - plus_bas
		var reste: float = depart.y - e.global_position.y
		_verifier(pose and tombe > 4.0 and (reste > 4.0 if en_bas else absf(reste) < 0.5),
			"tombé de %.0f m : %s (fini %.1f m plus bas)" % [tombe,
			"il se bat en bas, avec le héros" if en_bas else "le héros est resté en haut, il y est reposé", reste])


## {haut, bas, derriere, vers} : un vrai sol, un vide de plus de 5 m à côté.
func _un_rebord(points: Array, navigation: Node) -> Dictionary:
	for point: Vector3 in points:
		if point.y < 5.0 or point.y > 25.0:
			continue
		var haut := _sol_sous(point, 3.0)
		if haut == Vector3.INF or not _connu(haut, navigation) or not _tient_debout(haut):
			continue
		for i in 8:
			var vers := AVANT.rotated(Vector3.UP, i * TAU / 8.0)
			var bas := _sol_sous(haut + vers * 5.0, 30.0)
			var derriere := _sol_sous(haut - vers, 1.0)
			# Tout son corps doit passer, pas seulement un rayon : une porte de tour le retiendrait.
			var libre := [0.5, 1.0, 1.5, 2.0, 3.0, 4.0].all(func(m: float) -> bool: return _corps_libre(haut + vers * m))
			if bas != Vector3.INF and derriere != Vector3.INF and bas.y < haut.y - 5.0 and _connu(bas, navigation) \
					and not navigation.mene_a(bas, haut) and libre:
				return {"haut": haut, "bas": bas, "derriere": derriere, "vers": vers}
	return {}


# Un ennemi y tient debout, sans rien toucher. La carte des chemins a aussi des sommets
# à la cime des arbres, d'où il glisse, et dans les créneaux, qui le repoussent.
func _tient_debout(sol: Vector3) -> bool:
	return _corps_libre(sol) \
		and range(4).all(func(i: int) -> bool:
			var a_cote := _sol_sous(sol + AVANT.rotated(Vector3.UP, i * TAU / 4.0 + TAU / 8.0) * 0.4, 0.3)
			return a_cote != Vector3.INF and absf(a_cote.y - sol.y) < 0.1)


func _corps_libre(sol: Vector3) -> bool:
	var corps := PhysicsShapeQueryParameters3D.new()
	corps.shape = CapsuleShape3D.new()
	corps.shape.radius = 0.5
	corps.shape.height = 1.8
	corps.transform.origin = sol + Vector3.UP * 1.0
	corps.collision_mask = Calques.OBSTACLES
	return _scene.get_world_3d().direct_space_state.intersect_shape(corps, 1).is_empty()


func _sol_sous(point: Vector3, profondeur: float) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN * profondeur, Calques.OBSTACLES)
	return _scene.get_world_3d().direct_space_state.intersect_ray(rayon).get("position", Vector3.INF)


func _connu(point: Vector3, navigation: Node) -> bool:
	var proche: Vector3 = navigation.point_praticable(point)
	return _a_plat(proche, point) < 1.0 and absf(proche.y - point.y) < 1.5


func _projeter_depuis(nom: String, points: Array, navigation: Node, metres := 5.0) -> void:
	var essais := 0
	var ont_vole := 0
	var chocs := 0
	var revenus := 0
	var ecartes := 0  # posés là où la carte des chemins ne passe pas (toit d'une tour)
	var perdus: Array = []
	for debut in range(0, points.size(), 40):
		await _vider()
		var lot := {}  # ennemi -> son point de départ, sûr
		for point: Vector3 in points.slice(debut, debut + 40):
			var e := _poser(Vector3.ZERO)
			e._navigation = navigation
			e.vitesse = 7.0
			e.deplacer_poste(point + Vector3.UP * 0.3)
			lot[e] = Vector3.ZERO
		# Un sommet de la carte des chemins peut dépasser du bord : il tombe d'abord.
		await _images(30)
		for i in 180:
			if lot.keys().all(func(x) -> bool: return x.is_on_floor()):
				break
			await physics_frame
		for e in lot.keys():
			if not _connu(e.global_position, navigation):
				ecartes += 1
				lot.erase(e)
		for e in lot:
			ControlesEnnemi.de(e).repousser(AVANT.rotated(Vector3.UP, randf() * TAU), metres)
			lot[e] = ControlesEnnemi.de(e)._dernier_sur
		var au_loin := {}
		for i in 480:
			await physics_frame
			for e in lot.keys():
				var c := ControlesEnnemi.de(e)
				if _a_plat(e.global_position, lot[e]) > 1.5:
					au_loin[e] = true
				if c._retour > 0.0 and not e.has_meta("revenu"):
					e.set_meta("revenu", true)
					revenus += 1
				if c.etourdi() and not e.has_meta("choc"):
					e.set_meta("choc", true)
					chocs += 1
				if c.tient():
					continue
				essais += 1
				var ici: Vector3 = e.global_position
				var proche: Vector3 = navigation.point_praticable(ici)
				var chemin: PackedVector3Array = navigation.chemin(ici, lot[e])
				var retour: float = chemin[-1].distance_to(lot[e]) if not chemin.is_empty() else INF
				if _a_plat(proche, ici) > 1.05 or absf(proche.y - ici.y) > 1.6 or retour > 1.55:
					perdus.append([lot[e].snapped(Vector3.ONE * 0.1), ici.snapped(Vector3.ONE * 0.1),
						snappedf(_a_plat(proche, ici), 0.1), snappedf(retour, 0.1)])
				lot.erase(e)
			if lot.is_empty():
				break
		ont_vole += au_loin.size()
		essais += lot.size()
		for e in lot:
			perdus.append(["jamais libre", lot[e], e.global_position])
	_verifier(essais + ecartes == points.size() and ecartes < essais * 0.05 and ont_vole > essais * 0.6,
		"%s : %d projections (%d départs écartés), %d de plus de 1,5 m, %d chocs, %d ont dû regagner le sol praticable" % [
		nom, essais, ecartes, ont_vole, chocs, revenus])
	_verifier(perdus.is_empty(), "    tous sur un sol praticable, d'où un chemin les ramène (%d perdus) %s" % [
		perdus.size(), perdus.slice(0, 6)])
