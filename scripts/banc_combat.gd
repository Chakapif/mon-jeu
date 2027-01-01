extends Node
## =============================================================================
## banc_combat.gd — Pour les tests et les mesures : une plateforme vide en l'air
## =============================================================================
## Le vrai héros, ses vraies touches et de vrais ennemis, loin de tout le reste.
##     var banc := BancCombat.new()
##     root.add_child(banc)
##     await banc.ouvrir("essai")
##     var squelette := banc.poser(Vector3(0, 0, 2))
## Sert à test_combats_dynamiques.gd, à test_effets_heros.gd et à outils/mesurer_combats.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SOL := Vector3(0.0, 300.0, 0.0)
const INCREVABLE := 1000000

var scene: Node
var joueur: CharacterBody3D
var combat: Node
var auto: Node        ## CoupAutomatique, null là où il n'existe pas
var ciblage: Node
var donnees: Node     ## l'autoload Joueur
var ennemis: Array = []
var temps := 0.0      ## secondes de jeu

var _sans_chemin := SansChemin.new()


## Ici, la carte des chemins serait celle du sol, 300 m plus bas.
class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


## Pour un test écrit pour un coup par seconde et l'ancien impact : à appeler avant d'ouvrir
## la carte d'essai, qui lit ces systèmes une seule fois.
static func rythme_d_avant(racine: Node) -> void:
	Catalogue.choisir_reglages("essai")
	for systeme: String in ["combats_dynamiques", "effets_heros", "ennemis_agressifs", "esquive_parfaite", "mise_a_mort"]:
		Catalogue.forcer_systeme(systeme, false)
	var joueur_commun := racine.get_node("Joueur")
	joueur_commun.relire_donnees()  # la carte ne le fera plus : ses réglages sont déjà là
	joueur_commun.talents.perdus = []


func _exit_tree() -> void:
	_sans_chemin.free()


func _physics_process(delta: float) -> void:
	temps += delta


## Sur une carte qui n'a pas ce que le banc attend (le grand siège), l'essai s'arrête en le disant.
func ouvrir(carte: String) -> void:
	ennemis.clear()  # ils partent avec la carte d'avant
	joueur = null  # le héros aussi : s'en servir encore fermait Godot net (signal 11)
	combat = null
	auto = null
	ciblage = null
	var chemin: String = Cartes.CARTES[carte]["scene"]
	get_tree().change_scene_to_file(chemin)
	await get_tree().process_frame
	while get_tree().current_scene == null or get_tree().current_scene.scene_file_path != chemin:
		await get_tree().process_frame
	scene = get_tree().current_scene
	Catalogue.forcer_systeme("attaque_1_zone", false)  # on compte les coups d'un seul ennemi
	Catalogue.forcer_systeme("caracteristiques", false)  # ni critique ni hâte au hasard des objets
	await images(5)
	for nom: String in ["BulleEnnemis", "Player/CombatJoueur", "Player/Ciblage"]:
		if scene.get_node_or_null(nom) == null:
			await _arreter("la carte « %s » n'a pas « %s » : le banc ne sait pas s'y installer" % [carte, nom])
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	joueur = scene.get_node("Player")
	combat = joueur.get_node("CombatJoueur")
	auto = combat.get_node_or_null("CoupAutomatique")
	ciblage = joueur.get_node("Ciblage")
	donnees = get_node("/root/Joueur")
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(200.0, 1.0, 200.0)
	forme.shape = boite
	corps.add_child(forme)
	corps.position = SOL + Vector3(0.0, -0.5, 0.0)
	scene.add_child(corps)


## [param actif] : faux, il reste planté là et n'attaque pas.
func poser(ecart: Vector3, id := "squelette_guerrier", actif := false, increvable := true) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = SOL + ecart + Vector3.UP * 0.02
	scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _sans_chemin
	if increvable:
		e.pv_max = INCREVABLE
		e.personnage.definir_pv_max(INCREVABLE)
		e.personnage.definir_pv(INCREVABLE)
	if not actif:
		e.vitesse = 0.001
		e.portee_attaque = 0.0
		var conduite: Node = e.get("_vif")
		if conduite != null:  # planté là : ni bond ni esquive (conduite_vive.gd)
			conduite._attente_bond = INF
			conduite._attente_esquive = INF
	ennemis.append(e)
	return e


## Le héros au milieu, en pleine forme, sans ennemi ni recharge, [param arme] en main.
func vider(arme := "epee") -> void:
	if not is_instance_valid(joueur) or not is_instance_valid(combat):
		await _arreter("plus de héros : la carte a changé sans passer par ouvrir()")
	Input.action_release("avancer")
	if auto != null:
		auto.engagee = false
	for e in ennemis:
		if is_instance_valid(e):
			e.free()
	ennemis.clear()
	get_tree().call_group("projectiles_ennemis", "queue_free")
	donnees.personnage.restaurer_tout()
	combat.interrompre()
	combat._recharges.clear()
	var etat := joueur.get_node_or_null(Etourdissement.NOM)
	if etat != null:
		etat.free()
		joueur.reprendre_animation()
	if donnees.personnage.equipement.obtenir("arme").get_slice(":", 0) != arme:
		donnees.inventaire.ajouter(arme)
		donnees.equiper("arme", arme)
	joueur.global_position = SOL + Vector3.UP * 0.05
	joueur.velocity = Vector3.ZERO
	joueur.cap = 0.0
	await images(30)


# Code 1, et rien après : la suite de l'essai se servirait d'un héros parti avec sa carte.
func _arreter(pourquoi: String) -> void:
	printerr("ÉCHEC du banc de combat : %s." % pourquoi)
	get_tree().quit(1)
	while true:
		await get_tree().process_frame


func choisir(ennemi: Node3D, attaquer := false) -> void:
	ciblage.choisir(ennemi)
	if auto != null:
		auto.engagee = attaquer


## Comme une touche du clavier : par la case de la barre.
func appuyer(id: String) -> bool:
	var case: int = combat._barre().find(id)
	if case < 0:
		push_error("banc_combat.gd : « %s » n'est pas dans la barre" % id)
	return combat.lancer_case(case)


func loin(e: Node3D) -> float:
	return Vector2(e.global_position.x - joueur.global_position.x, e.global_position.z - joueur.global_position.z).length()


func images(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secondes(s: float) -> void:
	await images(roundi(s * 60.0))
