extends SceneTree
## =============================================================================
## test_rejouer_par_le_bouton.gd — « Y aller » remet toujours le boss debout
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rejouer_par_le_bouton.gd
## Sur la carte d'essai, chaque bouton du panneau « À tester » (la liste vient des données :
## un bouton ajouté est testé d'office) qui mène dans un lieu vivant est pressé, le lieu déjà
## gagné dans la partie. Puis : il est revenu à sa première étape, son boss est là, vivant,
## à pleine vie ; le héros s'approche et le lieu s'engage ; la partie a gardé sa victoire,
## et l'histoire n'a rien entendu.

const Cartes := preload("res://scripts/cartes.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")

var _echecs := 0
var _nb := 0
var _corps: CharacterBody3D
var _journal: Array[String] = []
var _histoire: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, images := 600) -> bool:
	for i in images:
		if condition.call():
			return true
		await physics_frame
	return false


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _journal.append(texte))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	seed(5)
	var scene: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	_corps = current_scene.get_node("Player")
	_corps.get_node("StatsVitales").invincible = true
	await _pas(120)
	_ecouter_l_histoire()
	var panneaux := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("essayer") and "liste" in n)
	_verifier(panneaux.size() == 1, "le panneau « À tester » est sur la carte")
	if panneaux.is_empty():
		_finir()
		return
	var panneau: Node = panneaux[0]
	panneau.liste.relire()
	var lieux := get_nodes_in_group(LieuVivant.GROUPE)
	_verifier(not lieux.is_empty(), "des lieux vivants sur la carte : %s" % ", ".join(lieux.map(func(l: Node) -> String: return l.id)))
	var vus := {}
	for ligne: Dictionary in panneau.liste.lignes:
		if ligne.get("sans_bouton", false) or (ligne["lieu"].is_empty() and not ligne["commande"].begins_with("/lieu ")):
			continue
		var lieu: Node = await _lieu_de(panneau, ligne, lieux)
		if lieu == null:
			continue
		vus[lieu.id] = true
		await _rejouer(panneau, ligne, lieu)
	_verifier(vus.has("orages"), "le cercle des orages a son bouton (%s)" % ", ".join(vus.keys()))
	_finir()


func _finir() -> void:
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# Ce que l'histoire entend : rien d'un combat rejoué ne doit y arriver.
func _ecouter_l_histoire() -> void:
	var ecoute := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and n.get_script().resource_path.ends_with("ecoute_du_jeu.gd"))
	if ecoute.is_empty():
		print("[ABSENT] pas d'histoire sur cette carte")
		return
	var faux := FauxDeroulement.new()
	faux.entendu = _histoire
	ecoute[0].deroulement = faux


class FauxDeroulement:
	var entendu: Array[String]
	func sur_evenement(nom: String, sujet: String) -> void:
		entendu.append("%s:%s" % [nom, sujet])


# Où mène ce bouton : on le presse une fois, et on regarde où est le héros.
func _lieu_de(panneau: Node, ligne: Dictionary, lieux: Array) -> Node:
	_corps.global_position = Vector3(0, 30, 0)
	panneau.essayer(ligne)
	await _pas(5)
	for lieu: Node in lieux:
		if is_instance_valid(lieu) and lieu.y_est(_corps.global_position):
			return lieu
	return null


# L'étape d'après la victoire : ni la première, ni une qu'on reprend ailleurs.
func _etape_gagnee(lieu: Node) -> String:
	var gagnees: Array = lieu.fiche["etapes"].keys().filter(func(e: String) -> bool:
		return e != lieu.fiche["depart"] and not lieu.fiche["etapes"][e].has("reprise"))
	return gagnees.back() if not gagnees.is_empty() else ""


func _ennemis_de(lieu: Node) -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return lieu.is_ancestor_of(e) and "personnage" in e and e.has_method("est_vivant"))


func _rejouer(panneau: Node, ligne: Dictionary, lieu: Node) -> void:
	print("\n-- %s → %s --" % [ligne["id"], lieu.id])
	var depart: String = lieu.fiche["depart"]
	var gagnee := _etape_gagnee(lieu)
	var sauvegarde := root.get_node("Sauvegarde")
	if gagnee != "":
		# Battu dans la partie : ses ennemis tombent, il passe à l'étape d'après.
		for ennemi: Node in _ennemis_de(lieu):
			ennemi.subir_degats(ennemi.personnage.obtenir_pv() + 1)
		await _pas(10)
		lieu.remove_meta(LieuVivant.REJOUE)
		lieu.passer_a(gagnee)
		await _pas(30)
	var garde: Dictionary = sauvegarde.lieux.get(lieu.id, {}).duplicate(true)
	_journal.clear()
	_histoire.clear()
	_corps.global_position = Vector3(0, 30, 0)
	panneau.essayer(ligne)
	await _pas(30)
	_verifier(lieu.etape == depart or ligne["commande"].split(" ", false).size() > 2,
		"%s : revenu à « %s » (étape « %s »)" % [lieu.id, depart, lieu.etape])
	var ennemis := _ennemis_de(lieu)
	for ennemi: Node in ennemis:
		_verifier(ennemi.est_vivant() and ennemi.personnage.obtenir_pv() == ennemi.personnage.obtenir_pv_max(),
			"%s : %s vivant, à pleine vie (%d / %d)" % [lieu.id, ennemi.name, ennemi.personnage.obtenir_pv(), ennemi.personnage.obtenir_pv_max()])
	if lieu.id == "orages":
		_verifier(ennemis.size() == 1 and is_instance_valid(lieu.gardien) and lieu.gardien in ennemis, "orages : le gardien est là")
	_verifier(_journal.any(func(t: String) -> bool: return "boss remis debout" in t and ligne["id"] in t),
		"%s : au journal, le bouton et le boss remis debout" % lieu.id)
	# Le combat commence : le héros entre au milieu.
	var milieu: Vector3 = lieu.global_position
	_corps.global_position = milieu + Vector3(3, 2, 0)
	_corps.velocity = Vector3.ZERO
	var engage := await _jusqu_a(func() -> bool: return lieu.engage, 900)
	var comment := "en entrant"
	if not engage:
		# Son déclencheur est un geste du joueur (la couronne du tumulus) : rien ne l'empêche.
		comment = "à son déclencheur, rien ne l'en empêche (%s)" % lieu.pas_calme()
		engage = lieu.s_engager()
	_verifier(engage, "%s : le combat commence, %s" % [lieu.id, comment])
	# La partie garde ce qu'elle avait : la victoire, et l'histoire ne sait rien.
	for ennemi: Node in _ennemis_de(lieu):
		if ennemi.est_vivant():
			ennemi.subir_degats(ennemi.personnage.obtenir_pv() + 1)
	await _pas(60)
	_verifier(sauvegarde.lieux.get(lieu.id, {}) == garde,
		"%s : la partie garde son étape (%s)" % [lieu.id, sauvegarde.lieux.get(lieu.id, {}).get("etape", "—")])
	_verifier(_histoire.is_empty(), "%s : l'histoire n'entend rien du combat rejoué (%s)" % [lieu.id, ", ".join(_histoire)])
	_corps.global_position = Vector3(0, 30, 0)
	await _pas(10)
