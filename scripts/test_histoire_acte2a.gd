extends SceneTree
## =============================================================================
## test_histoire_acte2a.gd — Les quêtes 7 à 9 de l'histoire, jouées sur la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_acte2a.gd
## Il ouvre la vraie carte d'essai, fait commencer chaque quête par son bouton
## (/histoire N), parle aux personnages, marche jusqu'aux lieux, et lit le journal
## de partie pendant qu'il joue : chaque étape, chaque phrase dite, chaque passage.
## Les combats eux-mêmes (gardien des orages, Garm, roi du tumulus) ont leurs tests :
## ici, leur fin est écrite au journal comme ils l'écrivent.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const ACCELERE := 6.0

var _nb := 0
var _echecs := 0
var _journal: Array[String] = []
var _histoire: Node
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _lancer() -> void:
	print("=== Histoire, quêtes 7 à 9, sur la carte d'essai ===")
	Recit.oublier()
	var fautes := Recit.fautes()
	_verifier(fautes.is_empty(), "les fiches se lisent sans faute %s" % [fautes])
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _attendre(1.0)
	_histoire = root.get_node_or_null("Histoire")
	_verifier(_histoire != null, "l'histoire est là, sur la carte d'essai")
	if _histoire == null:
		_finir()
		return
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	Engine.time_scale = ACCELERE
	await _quete_7()
	await _quete_8()
	await _quete_9_prise()
	await _quete_9_rendue()
	Engine.time_scale = 1.0
	_finir()


func _finir() -> void:
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------

func _attendre(secondes: float) -> void:
	await create_timer(secondes, true, false, true).timeout


func _jusqu_a(condition: Callable, secondes_de_jeu: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes_de_jeu * 1000.0 / ACCELERE) + 20000
	var images := 0
	while not condition.call():
		await physics_frame
		images += 1
		if images > secondes_de_jeu * 60.0 + 600 or Time.get_ticks_msec() > fin + int(secondes_de_jeu * 1000.0):
			return false
	return true


func _a_vu(motif: String) -> bool:
	var regex := RegEx.create_from_string(motif)
	return _journal.any(func(t: String) -> bool: return regex.search(t) != null)


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _poser_le_heros(x: float, z: float) -> void:
	if not is_instance_valid(_heros):
		_heros = get_first_node_in_group("joueur") as CharacterBody3D
		_verifier(false, "le héros est mort pendant l'essai, la carte a été rouverte")
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 60.0, z))
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, Vector3(x, (0.0 if y == null else float(y)) + 0.3, z)))


func _parler(id_pnj: String) -> String:
	return _histoire.replique(id_pnj)


func _commencer(numero: int) -> void:
	_journal.clear()
	var fiche: Dictionary = _histoire.deroulement.preparer(numero)
	_verifier(int(_histoire.deroulement.quete_en_cours().get("numero", 0)) == numero, "quête %d : commencée par son bouton (%s)" % [numero, fiche.get("titre", "?")])
	_verifier(_a_vu("\\[histoire\\] quête %d commencée" % numero), "quête %d : au journal, commencée" % numero)


# --- 7. Le cercle des orages --------------------------------------------------------------

func _quete_7() -> void:
	print("\n-- 7. Le cercle des orages --")
	_commencer(7)
	_verifier(_etape() == "nuage", "on part vers le nuage")
	var dit := _parler("pnj_montreur")
	_verifier(dit.contains("nuage") and _a_vu("\\[histoire\\] dit : aldric : "), "Aldric parle du nuage, au journal : %s" % dit.replace("\n", " / "))
	var orages := LieuVivant.trouver(self, "orages")
	_verifier(orages != null, "le cercle des orages est sur la carte")
	if orages == null:
		return
	await _attendre(0.3)
	var croises := current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("EnChemin"))
	_verifier(croises.size() == 3 and _journal.filter(func(t: String) -> bool: return t.contains("en chemin vers orages")).size() == 3, "trois morts prient le nuage, chacun au journal")
	for mort: Node in croises:
		mort.queue_free()  # leur combat est celui de tous les squelettes
	_poser_le_heros(orages.global_position.x, orages.global_position.z + 40.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "nuage", 10.0), "sous le nuage, l'étape est faite")
	_verifier(_a_vu("\\[histoire\\] passage : arrivée : orages") and _a_vu("dit :  : La pluie tombe droit"), "au journal : l'arrivée et ce qu'on voit")
	if _etape() == "gardien":
		root.get_node("Debug").noter("lieu", "orages : gagné en 1 s (essai)")
		orages.passer_a("calme")  # ce que fait le lieu après sa victoire : plus de gardien
	_verifier(_etape() == "voix", "le gardien tombé, la voix (%s)" % _etape())
	_poser_le_heros(orages.global_position.x + 3.0, orages.global_position.z)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("Nous sommes cinq"), 40.0), "la voix dit : « Nous sommes cinq. »")
	_poser_le_heros(orages.global_position.x + 60.0, orages.global_position.z)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la voix de l'orage se tait"), 5.0), "loin du cercle, elle se tait (au journal)")
	await _attendre(3.0)
	_poser_le_heros(orages.global_position.x + 3.0, orages.global_position.z)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("\\[histoire\\] quête 7 finie"), 60.0), "revenu, elle finit : quête 7 finie")
	_verifier(_a_vu("éclair muet dans le nuage") and _a_vu("passage : voix dans l'orage"), "au journal : les éclairs et la voix")
	_verifier(root.get_node("Joueur").histoire.sait("vu:cinq"), "le monde se souvient : vu:cinq")


# --- 8. Le chien de la porte --------------------------------------------------------------

func _quete_8() -> void:
	print("\n-- 8. Le chien de la porte --")
	_commencer(8)
	_verifier(_etape() == "ruines" and _a_vu("dit :  : À l'ouest, derrière le camp"), "on part vers l'ouest, au journal")
	var dit := _parler("pnj_enchanteresse")
	_verifier(dit.contains("neige"), "Mélusine parle de la porte sous la neige")
	await _jusqu_a(func() -> bool: return current_scene.get_node_or_null("RuinesSousLaNeige") != null, 3.0)
	var ruines := current_scene.get_node_or_null("RuinesSousLaNeige") as Node3D
	_verifier(ruines != null and _a_vu("ruines sous la neige posées"), "les ruines sont posées sur la carte (au journal)")
	if ruines == null:
		return
	_verifier(ruines.find_children("*", "Decal", true, false).size() == 1 and ruines.find_children("*", "CPUParticles3D", true, false).size() == 1, "la neige : au sol et qui tombe")
	var grattent := current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("GratteLaPorte"))
	_verifier(grattent.size() == 3 and _journal.filter(func(t: String) -> bool: return t.contains("gratte la porte")).size() == 3, "trois morts grattent la porte, chacun au journal")
	for mort: Node in grattent:
		mort.queue_free()  # leur combat est celui de tous les squelettes : ici, on regarde la suite
	_poser_le_heros(ruines.global_position.x, ruines.global_position.z + 18.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "garm", 5.0), "aux ruines, Garm attend")
	await _attendre(0.5)
	var arches := ruines.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_signal("traverse"))
	_verifier(arches.size() == 1 and _a_vu("l'arche des ruines est ouverte"), "une arche s'ouvre devant la porte")
	if arches.is_empty():
		return
	var arche: Node3D = arches[0]
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, arche.global_position + Vector3.UP * 0.3))
	var passage := PassageMonde.de(_heros)
	_verifier(await _jusqu_a(func() -> bool: return passage.nom == "cour_de_garm" and not passage._en_route, 10.0), "l'arche mène à la cour de Garm")
	root.get_node("Debug").noter("garm", "gagné en 1 s (essai)")
	await _attendre(0.2)
	_verifier(_etape() == "ombres" and _a_vu("l'arche des ruines s'éteint"), "Garm mort : l'arche s'éteint, la porte attend")
	passage.revenir(_heros)
	_verifier(await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0), "retour sur la carte, devant les ruines")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la nuit tombe sur les ruines"), 5.0), "la nuit tombe (au journal)")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la porte des ruines s'entrouvre"), 15.0), "la porte s'entrouvre")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("ombres vont passer"), 5.0), "les ombres vont passer")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("l'ombre s'arrête devant le héros"), 90.0), "une seule s'arrête et montre la main gauche")
	_verifier(_a_vu("dit :  : Elle lève la main") or await _jusqu_a(func() -> bool: return _a_vu("dit :  : Elle lève la main"), 8.0), "au journal : « Elle lève la main, et montre ta main gauche. »")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("passage : ombres"), 80.0), "la porte se referme, le jour revient (passage : ombres)")
	_verifier(_a_vu("la porte des ruines se referme") and _a_vu("le jour revient"), "au journal : la porte refermée, le jour")
	dit = _parler("pnj_marchande_armes")
	_verifier(dit.contains("main gauche") and _a_vu("\\[histoire\\] quête 8 finie"), "Isaure parle de la main gauche : quête 8 finie")
	_verifier(root.get_node("Joueur").histoire.sait("vu:soeur_isaure_ombre"), "le monde se souvient : vu:soeur_isaure_ombre")


# --- 9. Le roi sans couronne ---------------------------------------------------------------

func _jusqu_au_roi() -> Node3D:
	_commencer(9)
	_verifier(_a_vu("dit : thibault : Qui porte la couronne") and _etape() == "tumulus", "Thibault y croit, au journal ; on part vers le tumulus")
	var dit := _parler("pnj_marchand_armures")
	_verifier(dit.contains("couronne"), "il le redit : %s" % dit.get_slice("\n", 0))
	var tumulus := LieuVivant.trouver(self, "tumulus")
	_verifier(tumulus != null, "le tumulus est sur la carte")
	if tumulus == null:
		return null
	_poser_le_heros(tumulus.global_position.x + 30.0, tumulus.global_position.z)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "roi", 10.0), "devant le tumulus, le roi attend")
	root.get_node("Debug").noter("lieu", "tumulus : étape « eveille »")
	await _attendre(0.5)
	_verifier(_a_vu("dit : roi : Non. Pas elle."), "le roi se lève : « Non. Pas elle. »")
	root.get_node("Debug").noter("combat", "roi du tumulus : temps 2")
	await _attendre(0.5)
	_verifier(_a_vu("dit : roi : Laisse-la-moi. Je t'en prie."), "il supplie : « Laisse-la-moi. Je t'en prie. »")
	return tumulus


func _sortir_et_lever(tumulus: Node3D) -> void:
	_poser_le_heros(tumulus.global_position.x + 30.0, tumulus.global_position.z + 10.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("l'armée du tumulus se réveille"), 5.0), "dehors, l'armée se réveille")
	_verifier(await _jusqu_a(func() -> bool: return _journal.filter(func(t: String) -> bool: return t.contains("sort de terre")).size() == 7, 30.0), "sept morts sortent de terre, chacun au journal")
	var leves := current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("LeveDuTumulus"))
	_verifier(leves.size() == 7 and leves.all(func(e: Node) -> bool: return e.has_method("est_vivant") and e.est_vivant()), "ils sont debout sur la carte (%d)" % leves.size())
	_poser_le_heros(tumulus.global_position.x + 120.0, tumulus.global_position.z + 10.0)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "retour", 5.0) and _a_vu("passage : armée réveillée, le héros a fui"), "loin, il a fui : rentrer à la forteresse")
	for e: Node in leves:
		e.queue_free()
	_poser_le_heros(66.5, -8.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("\\[histoire\\] quête 9 finie"), 5.0), "à la forteresse : quête 9 finie")
	_verifier(root.get_node("Joueur").histoire.sait("fait:armee_reveillee"), "le monde se souvient : fait:armee_reveillee")


func _quete_9_prise() -> void:
	print("\n-- 9. Le roi sans couronne : la couronne prise --")
	var tumulus := await _jusqu_au_roi()
	if tumulus == null:
		return
	root.get_node("Debug").noter("lieu", "tumulus : gagné en 1 s (essai)")
	_verifier(_etape() == "armee" and _a_vu("choix couronne : prise") and _a_vu("dit : roi : Ils vont se lever"), "couronne prise, au journal ; « Ils vont se lever. Tous. »")
	await _sortir_et_lever(tumulus)
	_verifier(not root.get_node("Joueur").histoire.est_mort("thibault"), "Thibault est vivant")


func _quete_9_rendue() -> void:
	print("\n-- 9. Le roi sans couronne : la couronne rendue --")
	var tumulus := await _jusqu_au_roi()
	if tumulus == null:
		return
	var cerveau: Variant = tumulus.get("cerveau")
	if cerveau is Object and (cerveau as Object).has_signal("rassis"):
		(cerveau as Object).emit_signal("rassis")
	else:
		root.get_node("Debug").noter("histoire", "passage : couronne rendue")
	await _attendre(0.2)
	_verifier(_etape() == "armee" and _a_vu("choix couronne : rendue"), "la couronne reposée sur ses genoux : choix rendue, au journal")
	_poser_le_heros(tumulus.global_position.x + 30.0, tumulus.global_position.z + 10.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("dit : thibault : Si tu ne la prends pas"), 10.0), "Thibault descend la prendre lui-même")
	_verifier(root.get_node("Joueur").histoire.est_mort("thibault") and _a_vu("mort:thibault"), "Thibault est mort, au journal")
	await _attendre(1.0)
	var thibault := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return str(n.get("id_pnj")) == "pnj_marchand_armures")
	_verifier(thibault.is_empty() or thibault.all(func(n: Node) -> bool: return not (n as Node3D).visible), "sa place au marché est vide")
	await _sortir_et_lever(tumulus)
