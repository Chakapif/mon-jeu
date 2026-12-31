extends SceneTree
## =============================================================================
## test_histoire_signaux.gd — L'histoire finit ses étapes par les vrais signaux du jeu
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_signaux.gd
## Sur la vraie carte d'essai, sans debug_ennemis.gd (ôté par le test) : la
## ligne « [ennemi] mort » n'est jamais écrite. De vrais squelettes tués finissent la quête 1 ;
## le cercle des orages gagné finit le gardien de la quête 7. Aucune ligne postée à la main.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")

var _echecs := 0
var _lignes: Array[String] = []
var _histoire: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	# debug.gd charge ce module même sans --debug : ici on l'ôte, l'histoire doit s'en passer.
	var debug := root.get_node("Debug")
	if debug.module("ennemis") != null:
		debug.module("ennemis").free()
		debug._modules.erase("ennemis")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_histoire = root.get_node_or_null("Histoire")
	_verifier(_histoire != null and _histoire.get_node_or_null("EcouteDuJeu") != null and _histoire.deroulement.signaux,
		"l'histoire écoute les vrais signaux du jeu")
	_verifier(root.get_node("Debug").module("ennemis") == null, "debug_ennemis.gd n'est pas là")
	if _histoire == null:
		_finir()
		return
	get_first_node_in_group("joueur").get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	await _trois_tas_d_os()
	await _le_cercle_des_orages()
	await _la_vague_de_la_porte()
	_finir()


func _finir() -> void:
	Horloge.imposee = 0
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _etape() -> String:
	return _histoire.deroulement.cle_de_l_etape()


func _trois_tas_d_os() -> void:
	print("\n-- Quête 1 : trois vrais squelettes --")
	_histoire._commande({"numero": 1})
	await _secondes(0.5)
	_histoire.deroulement.replique("pnj_villageoise")  # lui parler, comme le joueur
	_histoire.deroulement.finir_etape("souffle")
	_histoire.deroulement.finir_etape("loup")  # sur la route : essayé par test_histoire_quete1
	_verifier(_etape() == "01_trois_tas_d_os/os", "à l'étape des os (%s)" % _etape())
	var cible: Array = _histoire.deroulement.etape_en_cours().get("cible", [])
	var visees := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) in cible and e.est_vivant())
	_verifier(visees.size() >= 3, "des squelettes sur la carte (%d)" % visees.size())
	_lignes.clear()
	for i in mini(3, visees.size()):
		visees[i].subir_degats(visees[i].personnage.obtenir_pv())  # comme /kill : une vraie mort
		await _secondes(0.3)
		if i == 1:
			_verifier(_etape() == "01_trois_tas_d_os/os" and _histoire.deroulement.compte_de_l_etape() == 2,
				"deux couchés : pas encore (%d)" % _histoire.deroulement.compte_de_l_etape())
	_verifier(_etape() == "01_trois_tas_d_os/retour" and root.get_node("Joueur").quetes.donneurs_appeles.has("pnj_villageoise"),
		"le troisième couché : Maëlle vient vers le héros (%s)" % _etape())
	_histoire.deroulement.replique("pnj_villageoise")  # arrivée, elle lui parle
	_verifier(_etape().begins_with("02_"), "elle a parlé : la quête 2 commence (%s)" % _etape())
	_verifier(not _lignes.any(func(t: String) -> bool: return t.begins_with("[ennemi] mort")),
		"sans la ligne « [ennemi] mort » (personne ne l'écrit sans --debug)")
	_verifier(_lignes.filter(func(t: String) -> bool: return t.begins_with("[histoire] signal ennemi_mort")).size() == 3,
		"au journal : trois signaux ennemi_mort")


func _le_cercle_des_orages() -> void:
	print("\n-- Quête 7 : le cercle gagné --")
	var cercle := LieuVivant.trouver(self, "orages")
	_verifier(cercle != null, "le cercle des orages est sur la carte")
	if cercle == null:
		return
	_histoire._commande({"numero": 7})
	await _secondes(0.5)
	while _etape() != "07_le_cercle_des_orages/gardien" and _etape().begins_with("07_"):
		_histoire.deroulement.finir_etape(str(_histoire.deroulement.etape_en_cours()["id"]))  # Aldric, le nuage
		await _secondes(0.2)
	_verifier(_etape() == "07_le_cercle_des_orages/gardien", "au gardien (%s)" % _etape())
	_lignes.clear()
	cercle.se_degager(LieuVivant.QUITTE)
	await _secondes(0.2)
	_verifier(cercle.s_engager(), "le héros s'engage dans le cercle")
	cercle.se_degager(LieuVivant.GAGNE)  # ce que fait le cercle quand le gardien tombe
	await _secondes(0.3)
	_verifier(_etape() != "07_le_cercle_des_orages/gardien", "le cercle gagné : le gardien est fait (%s)" % _etape())
	_verifier(_lignes.any(func(t: String) -> bool: return t.begins_with("[histoire] signal lieu_gagne orages")),
		"au journal : le signal lieu_gagne orages")


# La vraie vague de la quête 2 : appelée par l'histoire, venue sur le château, ses ennemis couchés
# un à un ; « vague finie » vient du jeu, rien n'est posté à la main.
func _la_vague_de_la_porte() -> void:
	print("\n-- Quête 2 : une vraie vague --")
	var d = _histoire.deroulement
	_histoire._commande({"numero": 2})
	await _secondes(0.5)
	while d.quete_en_cours().get("numero", 0) == 2 and str(d.etape_en_cours().get("type", "")) != "tenir":
		d.finir_etape(str(d.etape_en_cours()["id"]))  # la route, les portes
	_verifier(d.cle_de_l_etape() == "02_la_porte/vague", "à la vague (%s)" % d.cle_de_l_etape())
	var heros := get_first_node_in_group("joueur") as Node3D
	heros.global_position = Vector3(62.0, 1.0, -10.0)  # à la grande porte
	# Ceux d'avant restent ; chaque ennemi qui arrive ensuite est de la vague, couché comme par /kill.
	var avant := {}
	for e: Node in get_nodes_in_group("ennemis"):
		avant[e.get_instance_id()] = true
	var venus := {}
	_lignes.clear()
	var temps := 0.0
	while d.cle_de_l_etape() == "02_la_porte/vague" and temps < 240.0:
		await _secondes(0.5)
		temps += 0.5
		for e: Node in get_nodes_in_group("ennemis"):
			if not avant.has(e.get_instance_id()) and e.has_method("est_vivant") and e.est_vivant():
				venus[e.get_instance_id()] = true
				e.subir_degats(e.personnage.obtenir_pv())
	var venue := _lignes.filter(func(t: String) -> bool: return t.begins_with("[vagues] vague") and ("lancée" in t or "venue seule" in t))
	_verifier(not venue.is_empty() and venus.size() >= 3, "la vague est venue (%s), %d ennemis couchés" % [venue, venus.size()])
	_verifier(d.cle_de_l_etape() != "02_la_porte/vague", "repoussée : l'étape est faite en %.0f s (%s)" % [temps, d.cle_de_l_etape()])
