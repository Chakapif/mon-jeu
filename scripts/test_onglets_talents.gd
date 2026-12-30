extends SceneTree
## =============================================================================
## test_onglets_talents.gd — La fenêtre des talents : un onglet par branche
## =============================================================================
##   godot --headless --path . -s res://scripts/test_onglets_talents.gd
## Les clics sont de vrais évènements. `-- --images=dossier` : seulement des photos.

const Cartes := preload("res://scripts/cartes.gd")
const BancTalents := preload("res://scripts/banc_talents.gd")
const TAILLES := [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1017), Vector2i(2560, 1080)]
const NEUVES := ["Rôdeur", "Revenant", "Veilleur", "Chaman", "Fossoyeur", "Druide", "Sentinelle", "Duelliste"]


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
	_joueur.personnage.gagner_niveaux(59)
	await _tester_les_onglets(journal)
	await _tester_mon_heros()
	await _tester_le_maitre()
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
	_verifier(_titres() == ["Mon héros", "Arc", "Épée", "Magie", "Sicaire", "Tisseombre", "Pour tous"], "onglets : %s" % [_titres()])
	var sans_icone: Array = range(1, _panneau._onglets.tab_count).filter(func(i: int) -> bool: return _panneau._onglets.get_tab_icon(i) == null)
	_verifier(sans_icone.is_empty(), "chaque classe a son icône (sans : %s)" % [sans_icone])
	var textes: Array = _panneau.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text) \
		+ range(_panneau._onglets.tab_count).map(func(i: int) -> String: return _panneau._onglets.get_tab_title(i))
	_verifier(not textes.any(func(t: String) -> bool: return "soldat" in t.to_lower()), "rien dans la fenêtre ne nomme le Soldat")
	_verifier(_panneau.onglet() == "elfe", "la première fois : %s" % _panneau.onglet())
	journal.lignes.clear()
	await _cliquer_l_onglet(3)
	_verifier(_panneau.onglet() == "mage" and BancTalents.case(_panneau, "foudre").is_visible_in_tree(), "un clic ouvre Magie")
	_verifier(journal.lignes == ["onglet : Magie"], "au journal : %s" % [journal.lignes])
	_verifier(_panneau._cases.filter(func(c: Control) -> bool: return c.is_visible_in_tree()).size() == _talents.talents("mage").size(),
		"et on ne voit que ses talents")
	await _clic(BancTalents.case(_panneau, "foudre").get_global_rect().get_center())
	_verifier(_talents.rang("foudre") == 1 and _titres()[3] == "Magie (1)" and _titres()[0] == "Mon héros (1)",
		"un point mis : %s" % [_titres()])
	_verifier(root.size.x < 1280 or not _panneau._onglets.get_offset_buttons_visible(),
		"à %s, les sept onglets tiennent sans défiler" % [root.size])
	_verifier(_panneau._points.is_visible_in_tree() and _panneau._points.text == "19 points à placer",
		"les points restants se lisent : « %s »" % _panneau._points.text)
	_verifier(journal.lignes.any(func(l: String) -> bool: return l.begins_with("point mis : ")), "au journal, le point mis : %s" % [journal.lignes])
	_panneau.montrer("tous")
	await _images()
	_verifier(_panneau._points.is_visible_in_tree(), "les points restants se lisent aussi dans Pour tous")
	_panneau.montrer("elfe")
	_talents.mettre("tir_puissant")  # une façon de tirer demande d'abord le tir puissant
	await _images()
	journal.lignes.clear()
	await _clic(BancTalents.case(_panneau, "perforante").get_global_rect().get_center())
	_verifier(_talents.rang("perforante") == 1 and journal.lignes.any(func(l: String) -> bool: return l.begins_with("choix pris : ")),
		"au journal, le choix pris : %s" % [journal.lignes])
	await _images(30)  # pas un double clic
	await _clic(BancTalents.case(_panneau, "perforante").get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("perforante") == 0 and journal.lignes.any(func(l: String) -> bool: return l.begins_with("point repris : ")),
		"au journal, le point repris : %s" % [journal.lignes])
	_talents.reprendre("tir_puissant")
	_hud._fermer_tous_les_panneaux()
	_panneau.montrer("elfe")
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
	_verifier(_panneau.onglet() == "elfe", "une branche disparue : l'onglet du début")


func _tester_mon_heros() -> void:
	print("-- Mon héros --")
	Catalogue.forcer_systeme("maitre_d_armes", false)
	_talents.vider()
	await _cliquer_l_onglet(0)
	_verifier(_panneau.onglet() == "heros" and _panneau._heros.has_node("Vide"), "rien de pris : il le dit")
	for id: String in ["roulade", "souplesse", "charge", "fonceur", "foudre", "econome"]:
		_talents.mettre(id)
	await _images()
	var pris: Array = _panneau._prises.map(func(c: Control) -> String: return c._donnees["id"])
	_verifier(pris == ["roulade", "souplesse", "charge", "fonceur", "foudre", "econome"], "tout ce qu'il a pris, par branche : %s" % [pris])
	var titres: Array = _panneau._heros.find_children("Titre_*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_verifier(titres == ["Arc — 2 points mis", "Épée — 2 points mis", "Magie — 1 point mis", "Pour tous — 1 point mis"], "%s" % [titres])
	var page: Rect2 = _panneau._heros.get_parent_control().get_global_rect()
	var econome: Control = _panneau.find_child("Pris_econome", true, false)
	_verifier(page.grow(1.0).encloses(econome.get_global_rect()), "tout se voit sans faire défiler, Économe compris")
	var listes: Array = root.find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and n.get_script().resource_path == "res://scripts/panneau_essais.gd")
	_verifier(not listes.is_empty() and listes.all(func(n: CanvasLayer) -> bool: return not n.visible), "la liste d'essais (F2) se cache sous la fenêtre")
	_hud._fermer_tous_les_panneaux()
	_verifier(listes.all(func(n: CanvasLayer) -> bool: return n.visible), "et revient quand elle se ferme")
	await _ouvrir()
	await _cliquer_l_onglet(0)
	BancTalents.ranger(_panneau)
	var fonceur: Control = _panneau.find_child("Pris_fonceur", true, false)
	await _clic(fonceur.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("fonceur") == 0 and _panneau.find_child("Pris_fonceur", true, false) == null, "rendu, il quitte la liste")
	print("-- Une option à la place de l'autre --")
	_panneau.montrer("elfe")
	await _images()
	await _clic(BancTalents.case(_panneau, "tir_en_roulant").get_global_rect().get_center())
	_verifier(_talents.rang("tir_en_roulant") == 1 and _talents.rang("souplesse") == 0, "un clic sur l'autre option la prend à la place")
	_verifier("à la place de « Tir en roulant »" in _panneau.find_child("Talent_souplesse", true, false)._get_tooltip(Vector2.ZERO), "sa bulle le dit")
	_joueur_en_combat(true)
	await _clic(BancTalents.case(_panneau, "souplesse").get_global_rect().get_center())
	_verifier(_talents.rang("souplesse") == 0 and "combat" in _panneau._message.text, "en plein combat : « %s »" % _panneau._message.text)
	_joueur_en_combat(false)
	Catalogue.forcer_systeme("maitre_d_armes", true)


func _joueur_en_combat(oui: bool) -> void:
	var regeneration := current_scene.get_node("Player/Regeneration")
	if oui:
		regeneration.signaler_combat()
	else:
		regeneration.avancer_temps(30.0)


func _tester_le_maitre() -> void:
	print("-- Chez le maître d'armes --")
	_hud._fermer_tous_les_panneaux()
	var roland: Node3D = get_nodes_in_group("pnj_amicaux").filter(func(n: Node) -> bool: return n.get("id_pnj") == "pnj_maitre_d_armes")[0]
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.global_position = roland.global_position + Vector3(0.0, 0.2, 1.5)
	_hud.ouvrir_talents_chez(roland)
	await _images()
	_verifier(_panneau.visible and "Roland" in _panneau._titre.text, "la fenêtre porte son nom : « %s »" % _panneau._titre.text)
	var pris: int = _talents.points_mis()
	await _clic(_panneau._boutons_d_arbre[1].get_global_rect().get_center())
	_verifier(_talents.utilise == 1 and _talents.points_mis() == 0, "l'arbre 2 est vide")
	await _clic(_panneau._boutons_d_arbre[0].get_global_rect().get_center())
	_verifier(_talents.utilise == 0 and _talents.points_mis() == pris, "l'arbre 1 revient entier (%d) : arbre %d, %d mis, %s %s" % [pris,
		_talents.utilise, _talents.points_mis(), _talents.arbres, _talents.arbres[0].map(func(id: String) -> String: return id + " " + _talents.refus(id))])
	corps.global_position += Vector3(0.0, 0.0, 9.0)
	await _images(4)
	_verifier(not _panneau.visible, "il s'éloigne : elle se ferme")


# Ouvrir, fermer, changer d'onglet, mettre et reprendre un point : rien ne s'accumule.
func _tester_les_restes() -> void:
	print("-- Rien ne reste --")
	Catalogue.forcer_systeme("maitre_d_armes", false)
	_talents.vider()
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


# Huit branches de plus : on les atteint toutes, et la fenêtre ne grandit pas.
func _tester_beaucoup_de_branches() -> void:
	print("-- Huit branches de plus --")
	var arbre: Dictionary = Catalogue.arbre_talents()
	var avant: Array = arbre["branches"].duplicate()
	for nom: String in NEUVES:
		arbre["branches"].append({"id": nom.to_lower(), "nom": nom})
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)
	_verifier(_hud.panneau_talents.find_child("Branche_druide", true, false).find_child("Vide", true, false) != null, "une branche sans talent le dit")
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
				if enfant.is_visible_in_tree() and not _qui_defile(enfant) and not _panneau._heros.is_ancestor_of(enfant) and enfant != _panneau._heros \
						and not fenetre.grow(-6.0).encloses(enfant.get_global_rect()):
					fautes.append("%s dépasse %s" % [enfant.name, enfant.get_global_rect()])
		_verifier(barre.tab_count == 15 and fautes.is_empty(), "%s : quinze onglets, tous atteints, rien ne dépasse %s" % [taille, fautes.slice(0, 4)])
	root.size = taille_d_avant
	arbre["branches"] = avant
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)


# Dans une page plus haute que la fenêtre : la page le coupe, elle se défile.
func _qui_defile(controle: Control) -> bool:
	return controle.get_parent_control() != null and (controle.get_parent_control() is ScrollContainer or _qui_defile(controle.get_parent_control()))


# Une branche, « Mon héros », puis quatorze onglets.
func _photographier() -> void:
	for ecran in get_nodes_in_group("prechauffage"):  # il rallume le dessin et couvre l'écran
		ecran.free()
	RenderingServer.render_loop_enabled = false
	_joueur.personnage.gagner_niveaux(59)
	for id: String in ["roulade", "souplesse", "charge", "fonceur", "foudre", "econome"]:
		_talents.mettre(id)
	await _ouvrir()
	for id: String in ["elfe", "guerrier", "mage", "sicaire", "tous"]:
		_panneau.montrer(id)
		await _photo("1_" + id)
	_panneau.montrer("heros")
	await _photo("2_mon_heros")
	_verifier(not _panneau._onglets.get_offset_buttons_visible(), "à %s, les sept onglets tiennent sans défiler" % [root.size])
	for nom: String in NEUVES:
		Catalogue.arbre_talents()["branches"].append({"id": nom.to_lower(), "nom": nom})
	_hud._fermer_tous_les_panneaux()
	_hud._ajouter_les_talents(_talents)
	await _ouvrir()
	_panneau.montrer("druide")
	await _photo("3_quatorze_onglets")


func _photo(nom: String) -> void:
	await _images(4)
	var histoire := root.get_node_or_null("Histoire")  # la fenêtre seule : ni titre de quête ni phrase par-dessus
	if histoire != null:
		for ecran: CanvasLayer in histoire.find_children("*", "CanvasLayer", true, false):
			ecran.visible = false
	RenderingServer.render_loop_enabled = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_dossier, nom])
	print("PHOTO %s" % nom)
	RenderingServer.render_loop_enabled = false
