extends SceneTree
## =============================================================================
## test_onglets_talents.gd — La fenêtre des talents : un onglet par branche
## =============================================================================
##   godot --headless --path . -s res://scripts/test_onglets_talents.gd
## Les clics sont de vrais évènements. `-- --images=dossier` : seulement des photos.

const Cartes := preload("res://scripts/cartes.gd")
const BancTalents := preload("res://scripts/banc_talents.gd")
const TAILLES := [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1017), Vector2i(2560, 1080)]
const NEUVES := ["Rôdeur", "Revenant", "Veilleur", "Chaman", "Fossoyeur", "Druide", "Sentinelle", "Duelliste", "Arpenteur"]


## Tient la place du module de journal (debug_log.gd) et garde ses lignes.
class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "talents":
			lignes.append(message)


var _echecs := 0
var _hud: CanvasLayer
var _joueur: Node
var _talents: RefCounted
var _panneau: Control
var _dossier := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n := 3) -> void:
	for i in n:
		await process_frame


func _lancer() -> void:
	print("=== Les onglets des talents ===")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			_dossier = argument.trim_prefix("--images=")
			DirAccess.make_dir_recursive_absolute(_dossier)
	_joueur = root.get_node("Joueur")
	_talents = _joueur.talents
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	_hud = scene.get_node("Hud")
	_joueur.reinitialiser()
	_talents.relire_les_arbres({})
	root.get_node("Sauvegarde").compte.erase("onglet_talents")
	if _dossier != "":  # la fenêtre seule, dessinée pour les photos seulement
		root.disable_3d = true
		RenderingServer.render_loop_enabled = false
	await _images(5)
	if _dossier != "":
		await _photographier()
		quit()
		return
	var journal := FauxJournal.new()
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	_joueur.personnage.gagner_niveaux(39)
	await _tester_les_onglets(journal)
	await _tester_mon_heros()
	await _tester_les_restes()
	await _tester_beaucoup_de_branches()
	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	_panneau = _hud.panneau_talents
	if not _panneau.visible:
		_hud._basculer_panneau(_panneau)
	await _images()


func _titres() -> Array:
	return range(_panneau._onglets.tab_count).map(func(i: int) -> String: return _panneau._onglets.get_tab_title(i))


func _clic(ou: Vector2, bouton := MOUSE_BUTTON_LEFT) -> void:
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.pressed = enfonce
		clic.position = root.get_final_transform() * ou
		clic.global_position = clic.position
		root.push_input(clic)
		await _images(1)
	await _images()


func _cliquer_l_onglet(numero: int) -> void:
	var barre: TabBar = _panneau._onglets
	await _clic(barre.get_global_position() + barre.get_tab_rect(numero).get_center())


# --- Changer d'onglet -----------------------------------------------------------

func _tester_les_onglets(journal: FauxJournal) -> void:
	print("-- Un onglet par branche --")
	await _ouvrir()
	_verifier(_titres() == ["Mon héros", "Pour tous", "Chevalier", "Elfe", "Magicien", "Sicaire"], "onglets : %s" % [_titres()])
	_verifier(_panneau.onglet() == "tous", "la première fois : %s" % _panneau.onglet())
	journal.lignes.clear()
	await _cliquer_l_onglet(4)
	_verifier(_panneau.onglet() == "mage" and BancTalents.case(_panneau, "foudre").is_visible_in_tree(), "un clic ouvre Magicien")
	_verifier(journal.lignes == ["onglet : Magicien"], "au journal : %s" % [journal.lignes])
	_verifier(_panneau._cases.filter(func(c: Control) -> bool: return c.is_visible_in_tree()).size() == _talents.talents("mage").size(),
		"et on ne voit que ses talents")
	await _clic(BancTalents.case(_panneau, "foudre").get_global_rect().get_center())
	_verifier(_talents.rang("foudre") == 1 and _titres()[4] == "Magicien (1)" and _titres()[0] == "Mon héros (1)",
		"un point mis : %s" % [_titres()])
	_verifier(_panneau._points.is_visible_in_tree() and _panneau._points.text == "39 points à placer",
		"les points restants se lisent : « %s »" % _panneau._points.text)
	_hud._fermer_tous_les_panneaux()
	_panneau.montrer("tous")
	await _ouvrir()
	_verifier(_panneau.onglet() == "mage", "rouverte : le même onglet")
	# La mort et la partie suivante : le compte reste, la fenêtre est neuve.
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)
	await _ouvrir()
	_verifier(_panneau.onglet() == "mage" and root.get_node("Sauvegarde")._compte_a_ecrire()["onglet_talents"] == "mage",
		"carte rouverte : encore le même, il est dans la partie")
	root.get_node("Sauvegarde").compte["onglet_talents"] = "disparue"
	_hud._fermer_tous_les_panneaux()
	await _ouvrir()
	_verifier(_panneau.onglet() == "tous", "une branche disparue : l'onglet du début")


func _tester_mon_heros() -> void:
	print("-- Mon héros --")
	# Sans maître d'armes, un point se reprend partout : ouverte « chez lui » sans qu'il soit
	# là, la fenêtre se fermerait.
	Catalogue.forcer_systeme("maitre_d_armes", false)
	_talents.vider()
	await _cliquer_l_onglet(0)
	_verifier(_panneau.onglet() == "heros" and _panneau._heros.has_node("Vide"), "rien de pris : il le dit")
	for id: String in ["vigueur", "vigueur", "charge", "lame_lourde", "roulade", "foudre", "feu_ardent"]:
		_talents.mettre(id)
	await _images()
	var pris: Array = _panneau._prises.map(func(c: Control) -> String: return c._donnees["id"])
	_verifier(pris == ["vigueur", "charge", "lame_lourde", "roulade", "foudre", "feu_ardent"], "tout ce qu'il a pris, par branche : %s" % [pris])
	var titres: Array = _panneau._heros.get_children().filter(func(n: Node) -> bool: return n is Label).map(func(l: Label) -> String: return l.text)
	_verifier(titres == ["Pour tous — 2 points mis", "Chevalier — 2 points mis", "Elfe — 1 point mis", "Magicien — 2 points mis"], "%s" % [titres])
	BancTalents.ranger(_panneau)
	var vigueur: Control = _panneau.find_child("Pris_vigueur", true, false)
	await _clic(vigueur.get_global_rect().get_center())
	_verifier(_talents.rang("vigueur") == 3 and _panneau.onglet() == "heros", "un clic y met un point aussi")
	var roulade: Control = _panneau.find_child("Pris_roulade", true, false)
	await _clic(roulade.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("roulade") == 0 and _panneau.find_child("Pris_roulade", true, false) == null
		and _panneau._heros.get_node_or_null("Titre_elfe") == null, "repris, il quitte la liste")
	Catalogue.forcer_systeme("maitre_d_armes", true)


# Ouvrir, fermer, changer d'onglet, mettre et reprendre un point : rien ne s'accumule.
func _tester_les_restes() -> void:
	print("-- Rien ne reste --")
	Catalogue.forcer_systeme("maitre_d_armes", false)
	await _ouvrir()
	await _images(10)
	var avant := _panneau.find_children("*", "", true, false).size()
	var orphelins := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in 40:
		_hud._fermer_tous_les_panneaux()
		_hud._basculer_panneau(_panneau)
		for id: String in _panneau._pages:
			_panneau.montrer(id)
		_verifier_sans_bruit(_talents.mettre("roulade") and _talents.reprendre("roulade"), "point mis puis repris")
		await _images(1)
	await _images(10)
	var apres := _panneau.find_children("*", "", true, false).size()
	var perdus := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_verifier(apres == avant and perdus <= orphelins, "quarante fois : %d nœuds puis %d, orphelins %d puis %d" % [avant, apres, orphelins, perdus])
	Catalogue.forcer_systeme("maitre_d_armes", true)


func _verifier_sans_bruit(ok: bool, texte: String) -> void:
	if not ok:
		_verifier(false, texte)


# Neuf branches de plus : on les atteint toutes, et la fenêtre ne grandit pas.
func _tester_beaucoup_de_branches() -> void:
	print("-- Neuf branches de plus --")
	var arbre: Dictionary = Catalogue.arbre_talents()
	var avant: Array = arbre["branches"].duplicate()
	for nom: String in NEUVES:
		arbre["branches"].append({"id": nom.to_lower(), "nom": nom})
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)
	var taille_d_avant := root.size
	for taille: Vector2i in TAILLES:
		root.size = taille
		await _ouvrir()
		var fenetre: Rect2 = _panneau.get_global_rect()
		var barre: TabBar = _panneau._onglets
		var fautes: Array = []
		for i in barre.tab_count:
			_panneau.montrer(_panneau._pages[i])
			await _images()
			var place := Rect2(barre.global_position + barre.get_tab_rect(i).position, barre.get_tab_rect(i).size)
			if barre.current_tab != i or not barre.get_global_rect().grow(1.0).encloses(place):
				fautes.append("%s hors de la barre %s" % [barre.get_tab_title(i), place])
			for enfant: Control in _panneau.find_children("*", "Control", true, false):
				if enfant.is_visible_in_tree() and not _panneau._heros.is_ancestor_of(enfant) and enfant != _panneau._heros \
						and not fenetre.grow(-6.0).encloses(enfant.get_global_rect()):
					fautes.append("%s dépasse %s" % [enfant.name, enfant.get_global_rect()])
		_verifier(barre.tab_count == 15 and fautes.is_empty(), "%s : quinze onglets, tous atteints, rien ne dépasse %s" % [taille, fautes.slice(0, 4)])
	root.size = taille_d_avant
	arbre["branches"] = avant
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)


# Une branche, « Mon héros », puis quinze onglets.
func _photographier() -> void:
	for ecran in get_nodes_in_group("prechauffage"):  # il rallume le dessin et couvre l'écran
		ecran.free()
	RenderingServer.render_loop_enabled = false
	_joueur.personnage.gagner_niveaux(39)
	for id: String in ["vigueur", "vigueur", "charge", "lame_lourde", "roulade", "foudre", "feu_ardent"]:
		_talents.mettre(id)
	await _ouvrir()
	_panneau.montrer("mage")
	await _photo("1_branche")
	_panneau.montrer("heros")
	await _photo("2_mon_heros")
	for nom: String in NEUVES:
		Catalogue.arbre_talents()["branches"].append({"id": nom.to_lower(), "nom": nom})
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)
	await _ouvrir()
	_panneau.montrer("druide")
	await _photo("3_quinze_onglets")


func _photo(nom: String) -> void:
	await _images(4)
	RenderingServer.render_loop_enabled = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_dossier, nom])
	print("PHOTO %s" % nom)
	RenderingServer.render_loop_enabled = false
