extends SceneTree
## =============================================================================
## test_pont_des_sabres.gd — Le pont des mille sabres, ses lames, et rien ailleurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pont_des_sabres.gd
## Avec la vraie carte d'essai et la commande /monde. Après « -- », le nom d'une ou
## plusieurs parties : ailleurs, pont, lame, ennemi, chemins, retour.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const NOM := "pont_des_sabres"

var _echecs := 0
var _scene: Node
var _heros: CharacterBody3D
var _passage: Node
var _pont: Node3D
var _lignes: Array[String] = []  # le journal de partie


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le pont des mille sabres ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var demandees := OS.get_cmdline_user_args()
	var veut := func(partie: String) -> bool: return demandees.is_empty() or partie in demandees
	if veut.call("ailleurs"):
		for carte: String in ["jeu", "jeanzantest"]:
			await _rien_ne_change(carte)
	await _ouvrir("essai")
	if veut.call("ailleurs"):
		_une_ligne_l_eteint()
	await _aller()
	for partie: Array in [["pont", _marcher_sur_le_pont], ["lame", _lame_du_heros], ["ennemi", _lame_de_l_ennemi],
			["chemins", _chemins], ["retour", _retour]]:
		if veut.call(partie[0]):
			await partie[1].call()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	for i in 10:
		await physics_frame
	_heros = _scene.get_node("Player")


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _au_journal(cherche: String) -> bool:
	return _lignes.any(func(ligne: String) -> bool: return cherche in ligne)


func _trace(cherche: String) -> void:
	_verifier(_au_journal(cherche), "au journal : « %s »" % cherche)


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


# --- Les autres cartes --------------------------------------------------------------

func _rien_ne_change(carte: String) -> void:
	print("-- %s" % carte)
	await _ouvrir(carte)
	_verifier(not Catalogue.systeme_actif(NOM), "le système y est éteint")
	_verifier(not PassageMonde.mondes().has(NOM), "ce monde n'y existe pas")
	_verifier(PassageMonde.mondes().has("arene_vide"), "les autres mondes, si, comme avant")
	_verifier(not PassageMonde.de(_heros).partir(_heros, NOM), "aucun portail n'y mène")
	for id: String in Monde.reglages(NOM)["fiches"]:
		_verifier(Catalogue.obtenir_pnj(id).is_empty(), "« %s » n'y est pas connu" % id)
	var panneau := _scene.get_node_or_null("PanneauF1")
	if panneau != null:
		_verifier(panneau.squelettes().all(func(id: String) -> bool: return id.begins_with("squelette_")), "F1 appelle les mêmes squelettes")
	_verifier(get_nodes_in_group("lames_ennemies").is_empty() and _scene.find_child("LameDuHeros", true, false) == null, "aucun sabre à arracher")
	# Un coup y vaut ce qu'il valait : le même squelette encaisse le montant exact.
	var ennemi: Node3D = load("res://scripts/apparition.gd").creer("squelette_guerrier")
	_scene.add_child(ennemi)
	_verifier(ennemi.degats_encaisses(100, false) == 100, "un coup de 100 y reste un coup de 100")
	ennemi.queue_free()


func _une_ligne_l_eteint() -> void:
	print("-- Éteint d'une ligne")
	_verifier(Catalogue.systeme_actif(NOM) and PassageMonde.mondes().has(NOM), "allumé sur la carte d'essai")
	Catalogue.forcer_systeme(NOM, false)
	_verifier(not PassageMonde.mondes().has(NOM), "système éteint : le monde disparaît")
	_verifier("inconnu" in Commandes.executer("/monde " + NOM), "et la commande le refuse")
	Catalogue.forcer_systeme(NOM, true)
	var reserves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/systemes_reserves.json"))
	_verifier(reserves[NOM] == ["essai"], "réservé à la carte d'essai")


# --- Aller --------------------------------------------------------------------------

func _aller() -> void:
	print("-- Aller")
	_passage = PassageMonde.de(_heros)
	_verifier("En route" in Commandes.executer("/monde " + NOM), "/monde %s répond" % NOM)
	_verifier(await _attendre(func() -> bool: return _passage.ailleurs() and not _passage._en_route, 20.0), "le voyage se finit")
	_pont = _passage.monde
	await _pas(60)
	_verifier(_heros.is_on_floor() and _heros.global_position.distance_to(_pont.get_node("Arrivee").global_position) < 1.5,
		"debout à l'arrivée, au sec")
	_verifier(_pont.ennemis.size() == 7, "sept ennemis")
	_verifier(_pont.lames.combien() > 500, "%d sabres à arracher" % _pont.lames.combien())
	_verifier(_pont.combat != null and _pont.combat.est_vivant() and _pont.retour_permis(), "Benkei dort sur le pont : on repart quand on veut")
	_verifier(absf(_pont.combat.position.y - _pont.tablier(3.0)) < 0.01, "la statue est posée sur les planches")
	_pont.combat.process_mode = Node.PROCESS_MODE_DISABLED  # son combat a son test : test_benkei.gd
	var ciel: ShaderMaterial = _heros.camera_rig.spring_arm.get_node("Camera3D").environment.sky.sky_material
	_verifier((ciel.get_shader_parameter("lune_vers") as Vector3).normalized().is_equal_approx(_pont.LUNE_VERS.normalized())
		and _pont.get_node("Lune").global_basis.z.normalized().dot(_pont.LUNE_VERS.normalized()) > 0.999, "la lumière vient de la lune qu'on voit")
	for ennemi in _pont.ennemis:
		_calmer(ennemi)
	_trace("[monde] arrivé dans « %s »" % NOM)


# Il reste où on le met, et ne voit personne.
func _calmer(ennemi: CharacterBody3D) -> void:
	ennemi.distance_detection = 0.0
	ennemi.set_physics_process(false)


func _placer(corps: CharacterBody3D, x: float, z: float) -> void:
	corps.global_position = _pont.to_global(Vector3(x, _pont.hauteur(x, z) + 0.1, z))
	corps.velocity = Vector3.ZERO
	corps.reset_physics_interpolation()


# --- Le pont ------------------------------------------------------------------------

func _marcher_sur_le_pont() -> void:
	print("-- Le pont")
	for x: float in [-16.0, -9.0, 0.0, 9.0, 16.0]:
		_placer(_heros, x, 0.0)
		await _pas(30)
		var ecart: float = _pont.to_local(_heros.global_position).y - _pont.tablier(x)
		_verifier(_heros.is_on_floor() and absf(ecart) < 0.12, "à x = %.0f, il marche sur les planches (écart %.2f m)" % [x, ecart])
	# La rambarde l'arrête ; dessous, la rivière a un fond, et on en ressort à pied.
	_placer(_heros, 0.0, 1.5)
	for i in 60:
		_heros.global_position += Vector3.ZERO
		_heros.move_and_collide(Vector3(0, 0, 0.1))
		await physics_frame
	_verifier(_pont.to_local(_heros.global_position).z < 2.45, "la rambarde l'arrête (z = %.2f)" % _pont.to_local(_heros.global_position).z)
	_verifier(Monde.relief(NOM).pente(15.0, 8.0) < 44.0, "la rive se remonte à pied")


# --- Le sabre du héros --------------------------------------------------------------

# Un guerrier immobile, à côté du héros, avec beaucoup de vie.
func _cible(rang: int, x: float, z: float) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _pont.ennemis[rang]
	_placer(ennemi, x, z)
	ennemi.pv_max = 1000000
	ennemi.personnage.definir_pv_max(1000000)
	ennemi.personnage.definir_pv(1000000)
	return ennemi


# Le héros devant un sabre ; renvoie son rang.
func _devant_un_sabre() -> int:
	var lames: Node3D = _pont.lames
	for rang in lames.lames.size():
		var ou: Vector3 = lames.lames[rang]["ou"]
		if lames.lames[rang]["plante"] and lames.lames[rang]["sorte"] != "naginata" and ou.x < -26.0 and ou.x > -46.0 and absf(ou.z) < 25.0:
			_placer(_heros, ou.x + 0.5, ou.z)
			return rang
	return -1


func _frapper(cible: Node3D, sort: String, montant := 1000) -> int:
	var avant: int = cible.personnage.obtenir_pv()
	root.get_node("Debug").annoncer_coup(sort)
	CoupDonne.porter(cible, montant, false)  # sans coup critique
	return avant - cible.personnage.obtenir_pv()


func _lame_du_heros() -> void:
	print("-- Le sabre du héros")
	var lame: Node3D = _pont.lame_du_heros
	_verifier(_devant_un_sabre() >= 0, "un sabre est planté près de l'arrivée")
	await _pas(30)
	_verifier(lame.a_portee(), "à portée, il peut l'arracher")
	var avant: int = _pont.lames.combien()
	var ici := _heros.global_position
	var a := _cible(0, _pont.to_local(ici).x + 1.5, _pont.to_local(ici).z)
	var b := _cible(1, _pont.to_local(ici).x, _pont.to_local(ici).z + 1.5)
	_verifier(_frapper(a, "coup_rapide") == 1000, "sans sabre, un coup de 1000 retire 1000")
	_verifier(lame.arracher(), "il se penche")
	_verifier(await _attendre(func() -> bool: return lame.tenue, 2.0), "il l'a en main")
	_verifier(_pont.lames.combien() == avant - 1, "il n'est plus planté")
	var squelette: Node = _heros.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_verifier(squelette.get_node_or_null("SabreEnMain") != null, "on le voit dans sa main")
	_verifier(not lame.arracher(), "un seul à la fois")
	await _pas(2)
	_verifier(_frapper(a, "enchantement_brulure") == 1000, "une brûlure ne s'en sert pas")
	await _pas(2)
	_verifier(lame.tenue, "la lame est toujours là")
	var premier := _frapper(a, "coup_rapide")
	var second := _frapper(b, "coup_rapide")
	_verifier(premier == 3000 and second == 3000, "le coup suivant retire trois fois plus, à tous ceux qu'il touche (%d, %d)" % [premier, second])
	await _pas(3)
	_verifier(not lame.tenue and squelette.get_node_or_null("SabreEnMain") == null, "puis la lame casse")
	_verifier(_frapper(a, "coup_rapide") == 1000, "le coup d'après est normal")
	_trace("[%s] le héros arrache un sabre" % NOM)
	_trace("la lame casse")


# --- Le sabre de l'ennemi -----------------------------------------------------------

func _lame_de_l_ennemi() -> void:
	print("-- Le sabre d'un guerrier mort")
	var regles: Dictionary = Monde.reglages(NOM)["lame_ennemie"]
	_verifier(float(regles["part_max"]) <= 0.25, "jamais plus d'un quart de la vie")
	_verifier(float(regles["part_du_coup"]) * float(regles["fois"]) <= RegleDegats.part_annoncee(regles["annonce_s"]) + 0.001,
		"un coup de %.0f %% est annoncé assez longtemps (%.1f s)" % [float(regles["part_du_coup"]) * float(regles["fois"]) * 100.0, regles["annonce_s"]])
	var guerrier: CharacterBody3D = _pont.ennemis[0]
	var lame: Node = guerrier.get_node("CoupAnnonce")
	var savent: Array = _pont.ennemis.filter(func(e: Node) -> bool: return "armee" in e.get_node("CoupAnnonce"))
	_verifier(savent.size() == 5, "les cinq guerriers savent le faire, pas les lanciers")

	# 1. Le héros reste dans le cercle.
	var rang := _devant_un_sabre()
	var ou: Vector3 = _pont.lames.lames[rang]["ou"]
	await _reveiller(guerrier, ou.x - 0.6, ou.z)
	_soigner()
	_verifier(await _attendre(func() -> bool: return lame._arrache > 0.0, 5.0), "un sabre à portée de main : il l'arrache")
	_verifier(await _attendre(func() -> bool: return lame.armee, 3.0), "il l'a dans l'autre main")
	_tenir_le_heros_pres(guerrier)
	_verifier(await _attendre(func() -> bool: return lame.annonce > 0.0, 8.0), "il prévient son coup")
	_heros.global_position = lame.centre
	_verifier(lame.annonce > 1.0, "%.1f s pour réagir" % lame.annonce)
	_soigner()
	var pv := _personnage().obtenir_pv()
	guerrier.degats = 0  # ses petits coups ne se mêlent pas au compte
	while lame.annonce > 0.0:
		_heros.global_position = lame.centre
		await physics_frame
	await _pas(2)
	var part := float(pv - _personnage().obtenir_pv()) / _personnage().obtenir_pv_max()
	_verifier(part > 0.05 and _personnage().est_vivant(), "resté là, le héros perd %.0f %% de sa vie, et vit" % (part * 100.0))
	_verifier(not lame.armee, "la lame casse")
	_verifier(guerrier.fragilite == 1.0 or guerrier.fragilite == 1.5, "touché ou manqué, il est remis ou ouvert")

	# 2. Le héros s'écarte.
	lame._attente = 0.0
	lame._repos = 0.0
	guerrier.fragilite = 1.0
	rang = _devant_un_sabre()
	ou = _pont.lames.lames[rang]["ou"]
	await _reveiller(guerrier, ou.x - 0.6, ou.z)
	_verifier(await _attendre(func() -> bool: return lame.armee, 6.0), "il en arrache un autre")
	_tenir_le_heros_pres(guerrier)
	_verifier(await _attendre(func() -> bool: return lame.annonce > 0.0, 8.0), "il prévient encore")
	var loin: Vector3 = _pont.to_local(lame.centre)
	_placer(_heros, loin.x + 7.0, loin.z)
	_soigner()
	pv = _personnage().obtenir_pv()
	await _attendre(func() -> bool: return lame.annonce <= 0.0, 3.0)
	await _pas(2)
	_verifier(_personnage().obtenir_pv() == pv, "écarté, le héros ne perd rien")
	_verifier(guerrier.fragilite > 1.0, "et le guerrier reste ouvert")

	# 3. Étourdi pendant qu'il l'arrache.
	lame._attente = 0.0
	lame._repos = 0.0
	guerrier.fragilite = 1.0
	rang = _devant_un_sabre()
	ou = _pont.lames.lames[rang]["ou"]
	await _reveiller(guerrier, ou.x - 0.6, ou.z)
	_verifier(await _attendre(func() -> bool: return lame._arrache > 0.0, 6.0), "il recommence")
	var vise: int = lame._visee
	guerrier.etourdir(1.0)
	await _pas(3)
	_verifier(lame._arrache <= 0.0 and not lame.armee and _pont.lames.plantee(vise), "étourdi, il le laisse planté")
	_verifier(get_nodes_in_group("lames_ennemies").is_empty(), "et un autre peut essayer")
	_calmer(guerrier)
	for ligne: String in ["arrache un sabre", "abat son sabre arraché : la lame casse", "empêché d'arracher un sabre"]:
		_trace(ligne)


func _soigner() -> void:
	_personnage().definir_pv(_personnage().obtenir_pv_max())


# Le guerrier voit le héros et l'attaque, depuis cet endroit.
func _reveiller(guerrier: CharacterBody3D, x: float, z: float) -> void:
	_placer(guerrier, x, z)
	guerrier.poste = guerrier.global_position
	guerrier.distance_detection = 30.0
	guerrier.set_physics_process(true)
	await _pas(5)
	guerrier.rejoindre(20.0)


func _tenir_le_heros_pres(guerrier: CharacterBody3D) -> void:
	var ici := _pont.to_local(guerrier.global_position)
	_placer(_heros, ici.x + 1.2, ici.z)


# --- Les chemins --------------------------------------------------------------------

func _chemins() -> void:
	print("-- Les chemins")
	var carte: Node = _pont.navigation
	await _attendre(func() -> bool: return carte.nombre_polygones > 0, 30.0)
	var de := _pont.to_global(Vector3(-30, _pont.hauteur(-30, 0), 0))
	var vers := _pont.to_global(Vector3(30, _pont.hauteur(30, 0), 0))
	var chemin: PackedVector3Array = carte.chemin(de, vers)
	_verifier(chemin.size() > 1 and chemin[-1].distance_to(vers) < 2.5, "d'une rive à l'autre (%d points)" % chemin.size())
	var haut := _pont.to_global(Vector3(0, _pont.tablier(0.0), 0))
	chemin = carte.chemin(de, haut)
	_verifier(chemin.size() > 1 and chemin[-1].distance_to(haut) < 1.5, "jusqu'au milieu du pont")


# --- Rentrer ------------------------------------------------------------------------

func _retour() -> void:
	print("-- Rentrer")
	var lame: Node3D = _pont.lame_du_heros
	_devant_un_sabre()
	await _pas(30)
	lame.arracher()
	await _attendre(func() -> bool: return lame.tenue, 2.0)
	_verifier("Retour" in Commandes.executer("/monde"), "/monde ramène")
	_verifier(await _attendre(func() -> bool: return not _passage.ailleurs() and not _passage._en_route, 10.0), "le retour se finit")
	await _pas(5)
	var squelette: Node = _heros.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_verifier(squelette.get_node_or_null("SabreEnMain") == null, "le sabre reste là-bas")
	var arme := squelette.get_node_or_null("Equipement_arme") as Node3D
	_verifier(arme == null or arme.visible, "son arme est revenue dans sa main")
	_verifier(_scene.get_node("Terrain").visible, "la carte est là")
	_trace("[monde] revenu de « %s »" % NOM)
