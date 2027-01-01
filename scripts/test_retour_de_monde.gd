extends SceneTree
## =============================================================================
## test_retour_de_monde.gd — Revenir d'un autre monde : rien ne frappe avant qu'on voie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_retour_de_monde.gd
## Un squelette est posé contre le héros, qui passe dans un autre monde puis revient par la
## fonction du portail. Tant que l'écran est noir, la carte ne bouge pas. L'image revenue, il a
## les secondes sans danger de retour_sur.gd : elles s'affichent, et tombent dès qu'il attaque.
## Fabriqué : le squelette, et la vie du héros qui ne descend pas sous 1. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const MONDE := "gnipa"
const PLAINE := Vector3(30.0, 0.1, -20.0)   # un pré dégagé, hors de toute maison
const VOYAGE_S := 40.0
const FRAPPE_S := 25.0   # le temps qu'il faut au squelette pour toucher, largement

var _echecs := 0
var _scene: Node
var _heros: CharacterBody3D
var _combat: Node
var _passage: Node
var _abri: Node
var _perso: Personnage
var _squelette: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(combien: int) -> void:
	for i in combien:
		await physics_frame


func _secondes(duree: float) -> void:
	await _images(roundi(duree * Engine.physics_ticks_per_second))


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * Engine.physics_ticks_per_second):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _trace(cherche: String, depuis := 0) -> bool:
	return _lignes.slice(depuis).any(func(ligne: String) -> bool: return cherche in ligne)


func _lancer() -> void:
	print("=== Revenir d'un autre monde ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	await _ouvrir()
	await _le_squelette_frappe("posé contre le héros, le squelette le frappe")
	await _retour_dans_le_noir()
	await _la_protection_dure()
	await _le_squelette_frappe("la protection finie, le squelette frappe comme avant")
	await _elle_tombe_s_il_attaque()
	await _elle_tombe_s_il_lance_un_objet()
	_ailleurs_rien_ne_change()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin or not current_scene.is_node_ready():
		await process_frame
	while get_first_node_in_group("prechauffage") != null:
		await process_frame
	await _images(30)
	_scene = current_scene
	_heros = _scene.get_node("Player")
	_combat = _heros.get_node("CombatJoueur")
	_passage = PassageMonde.de(_heros)
	_abri = get_first_node_in_group("retour_sur")
	_perso = root.get_node("Joueur").personnage
	_verifier(_abri != null, "la carte d'essai a son abri (retour_sur.gd)")
	_abri.lever("essai : la carte vient de s'ouvrir")
	_perso.plancher_pv = 1
	_heros.global_position = PLAINE
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()
	await _images(30)
	_squelette = load("res://scenes/ennemi.tscn").instantiate()
	_squelette.id_pnj = "squelette_guerrier"
	# Posé avant d'entrer en scène : c'est son poste, il y revient quand le héros est protégé.
	_squelette.position = _scene.get_node("Ennemis").to_local(_heros.global_position + _heros.devant() * 2.0)
	_scene.get_node("Ennemis").add_child(_squelette)
	await _images(5)


# Le jeu reste dur : hors de la protection, il touche.
func _le_squelette_frappe(texte: String) -> void:
	_perso.restaurer_tout()
	var vie := _perso.obtenir_pv()
	var touche := await _attendre(func() -> bool: return _perso.obtenir_pv() < vie, FRAPPE_S)
	_verifier(touche, "%s (vie %d -> %d)%s" % [texte, vie, _perso.obtenir_pv(), "" if touche else _ou_en_est_le_squelette()])


# Pour un échec : ce qui l'empêche de frapper.
func _ou_en_est_le_squelette() -> String:
	return " — squelette à %.1f m, état %s, vivant : %s, épargné : « %s », en marche : %s ; héros en %s, au sol : %s, protégé : %s, immortel : %s, invulnérable : %s" % [
		_squelette.global_position.distance_to(_heros.global_position), _squelette.etat, _squelette.est_vivant(), _squelette.epargne,
		_squelette.can_process(), _heros.global_position.snappedf(0.1), _heros.is_on_floor(), _perso.repit, _perso.immortel, _perso.invulnerable]


func _partir() -> void:
	_verifier(_passage.partir(_heros, MONDE, true), "le héros part pour « %s »" % MONDE)
	_verifier(await _attendre(func() -> bool: return _passage.ailleurs() and not _passage._en_route, VOYAGE_S), "il y arrive")
	await _secondes(1.0)
	_verifier(not _squelette.can_process(), "pendant la visite, le squelette est arrêté")
	_perso.restaurer_tout()


# Revient, et compte image par image ce qui se passe tant que le voile n'est pas levé.
# Renvoie [images où le squelette bougeait dans le noir, vie perdue dans le noir].
func _revenir() -> Array:
	var vie := _perso.obtenir_pv()
	var actif_dans_le_noir := 0
	_verifier(_passage.revenir(_heros), "il repasse le portail")
	while _passage._en_route:
		await physics_frame
		if not _passage.ailleurs() and _passage._voile.modulate.a > 0.01 and _squelette.can_process():
			actif_dans_le_noir += 1
	return [actif_dans_le_noir, vie - _perso.obtenir_pv()]


func _retour_dans_le_noir() -> void:
	print("-- Le retour, écran noir")
	var depart := _heros.global_position
	await _partir()
	var depuis := _lignes.size()
	var vu: Array = await _revenir()
	_verifier(vu[0] == 0, "tant que l'écran est noir, la carte ne bouge pas (le squelette a bougé %d image(s) dans le noir)" % vu[0])
	_verifier(vu[1] == 0, "aucun point de vie perdu dans le noir (%d perdu(s))" % vu[1])
	_verifier(_squelette.can_process() and _heros.can_process(), "l'image revenue, la carte et le héros repartent")
	_verifier(_heros.global_position.distance_to(depart) < 1.0, "il est reposé d'où il était parti (à %.2f m)" % _heros.global_position.distance_to(depart))
	_verifier(_perso.repit, "il est protégé")
	_verifier(_trace("[sécurité] retour d'un autre monde : 5 s sans dégât", depuis), "au journal : « [sécurité] retour d'un autre monde : 5 s sans dégât »")


func _avis() -> Label:
	return _abri.get("avis") as Label


func _la_protection_dure() -> void:
	print("-- Les secondes sans danger")
	var depuis := _lignes.size()
	var vie := _perso.obtenir_pv()
	var duree := float(_abri._reglages["repit_s"])
	_verifier(_avis() != null and _avis().is_visible_in_tree() and "%d" % ceili(duree) in _avis().text,
		"l'écran le dit : « %s »" % (_avis().text if _avis() != null else "rien"))
	# Le suivi des quêtes descend aussi bas que ses objectifs : la ligne n'est jamais dans
	# sa colonne, quel que soit le nombre de quêtes suivies.
	var suivi := current_scene.get_node_or_null("SuiviQuetes")
	_verifier(suivi != null and _avis() != null
		and _avis().get_global_rect().position.x >= suivi.panneau.get_global_rect().end.x,
		"la ligne est à côté du suivi des quêtes, pas dessus (ligne à x %.0f, suivi jusqu'à x %.0f)" % [
			_avis().get_global_rect().position.x if _avis() != null else -1.0,
			suivi.panneau.get_global_rect().end.x if suivi != null else -1.0])
	await _secondes(duree - 1.0)
	_verifier(_perso.repit and _perso.obtenir_pv() == vie, "%.0f s plus tard, le squelette contre lui ne l'a pas touché" % (duree - 1.0))
	_verifier(_avis() != null and _avis().is_visible_in_tree() and "1" in _avis().text,
		"l'écran compte : « %s »" % (_avis().text if _avis() != null else "rien"))
	_verifier(_heros.is_on_floor(), "il est debout sur le sol")
	await _secondes(1.5)
	_verifier(not _perso.repit, "après %.0f s, la protection est finie" % duree)
	_verifier(_avis() != null and not _avis().is_visible_in_tree(), "l'écran ne le dit plus")
	_verifier(_trace("[sécurité] protection finie", depuis), "au journal : « [sécurité] protection finie »")


func _elle_tombe_s_il_attaque() -> void:
	print("-- Il attaque pendant la protection")
	await _partir()
	await _revenir()
	_verifier(_perso.repit, "revenu, il est protégé")
	var sans: Array = _abri._reglages.get("sans_attaque", [])
	var joueur := root.get_node("Joueur")
	var barre: Array = _combat._barre().filter(func(id: String) -> bool: return id != "")
	var calmes := barre.filter(func(id: String) -> bool: return str(joueur.capacite(id).get("effet", "")) in sans)
	var coups := barre.filter(func(id: String) -> bool: return not str(joueur.capacite(id).get("effet", "")) in sans)
	if not calmes.is_empty() and _combat.lancer(calmes[0]):
		await _images(3)
		_verifier(_perso.repit, "« %s » n'est pas une attaque : il reste protégé" % calmes[0])
		await _attendre(func() -> bool: return not _combat.en_action() and not _combat.bouclier_leve(), 3.0)
	_heros.get_node("Ciblage").choisir(_squelette)  # comme un clic sur lui
	await _images(2)
	_verifier(_perso.repit, "il est encore protégé au moment d'attaquer")
	var depuis := _lignes.size()
	var parti := ""
	for id: String in coups:
		if parti == "" and _combat.lancer(id):
			parti = id
	_verifier(parti != "", "il attaque (« %s », parmi %s)" % [parti, coups])
	await _images(3)
	_verifier(not _perso.repit, "la protection tombe aussitôt")
	_verifier(_avis() != null and not _avis().is_visible_in_tree(), "l'écran ne le dit plus")
	_verifier(_trace("[sécurité] protection levée : il attaque", depuis), "au journal : « [sécurité] protection levée : il attaque »")


# Une bombe blesse sans passer par les sorts du héros : la lancer est attaquer.
func _elle_tombe_s_il_lance_un_objet() -> void:
	print("-- Il lance un objet pendant la protection")
	var lanceur := _scene.get_node_or_null("LancerObjets")
	_verifier(lanceur != null, "la carte d'essai a les objets à lancer")
	if lanceur == null:
		return
	await _partir()
	await _revenir()
	_verifier(_perso.repit, "revenu, il est protégé")
	root.get_node("Joueur").inventaire.ajouter("bombe_feu", 1)
	var depuis := _lignes.size()
	var vie: int = _squelette.personnage.obtenir_pv()
	lanceur._lancer("bombe_feu", PackedVector3Array([_heros.global_position + Vector3.UP * 1.5, _squelette.global_position]))
	await _images(3)
	_verifier(not _perso.repit, "la bombe partie, la protection tombe aussitôt")
	_verifier(_avis() != null and not _avis().is_visible_in_tree(), "l'écran ne le dit plus")
	_verifier(_trace("[sécurité] protection levée : il attaque (objet lancé", depuis), "au journal : « [sécurité] protection levée : il attaque (objet lancé … »")
	await _attendre(func() -> bool: return _squelette.personnage.obtenir_pv() < vie, 5.0)
	_verifier(_squelette.personnage.obtenir_pv() < vie, "et la bombe blesse le squelette (%d -> %d)" % [vie, _squelette.personnage.obtenir_pv()])


# Le retour protégé tient à l'abri (système « retour_sur ») : sans lui, le passage fait comme avant.
func _ailleurs_rien_ne_change() -> void:
	print("-- La carte de jeu et Jeanzantest")
	for carte in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(str(Cartes.CARTES[carte]["reglages"]))
		_verifier(not Catalogue.systeme_actif("retour_sur"), "%s : pas d'abri, le retour d'un monde n'y change pas" % carte)
	Catalogue.choisir_reglages(str(Cartes.CARTES["essai"]["reglages"]))
