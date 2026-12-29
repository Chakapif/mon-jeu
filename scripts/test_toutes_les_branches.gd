extends SceneTree
## =============================================================================
## test_toutes_les_branches.gd — Mélanger les branches de l'arbre de talents
## =============================================================================
##   godot --headless --path . -s res://scripts/test_toutes_les_branches.gd
## Réglage « toutes_les_branches » (talents.json) : tous les talents appris agissent, quelle
## que soit la tenue. Une partie écrite avec l'ancienne règle garde ses points, ses sorts et
## sa barre. La carte de jeu et Jeanzantest ne bougent pas.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const FrappesTalents := preload("res://scripts/frappes_talents.gd")
const CHEMIN := "user://test_toutes_les_branches.json"
const REGLAGE := "toutes_les_branches"
const TENUES := ["cuirasse", "cape_elfe", "robe_magicien"]

var _echecs := 0
var _scene: Node
var _joueur: Node
var _perso: Personnage
var _talents: RefCounted


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Toutes les branches ===")
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	_talents = _joueur.talents
	_verifier(Catalogue.arbre_talents()[REGLAGE], "le réglage est allumé")
	for carte: String in ["jeu", "jeanzantest"]:
		await _tester_une_autre_carte(carte)
	await _ouvrir("essai")
	_tester_une_partie_d_avant()
	_tester_les_tenues()
	_tester_les_armes()
	_tester_la_barre_d_un_autre_arbre()
	_scene.free()
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(_scene)
	_joueur.reinitialiser()
	for i in 5:
		await physics_frame


func _barre() -> Array:
	return _perso.sorts.obtenir_barre()


func _connus(perso: Personnage) -> Array:
	return perso.sorts.obtenir_sorts_connus().map(func(sort: Sort) -> String: return sort.id)


func _porter(tenue: String) -> void:
	if not _joueur.inventaire.possede(tenue):
		_joueur.inventaire.ajouter(tenue)
	_joueur.equiper("torse", tenue)


# --- Les deux autres cartes -----------------------------------------------------

func _tester_une_autre_carte(carte: String) -> void:
	print("-- %s --" % carte)
	await _ouvrir(carte)
	var vues: Array = []
	for reglage: bool in [false, true]:
		Catalogue.arbre_talents()[REGLAGE] = reglage
		_joueur.reinitialiser()
		_perso.gagner_niveaux(29)
		_talents.charger_dictionnaire({"rangs": {"vigueur": 3.0, "lame_lourde": 4.0, "foudre": 1.0}})
		var vue: Array = []
		for tenue: String in TENUES:
			_porter(tenue)
			for i in 3:
				await physics_frame
			vue.append([tenue, _barre(), _connus(_perso), _perso.obtenir_pv_max(), _perso.obtenir_mana_max(),
				Catalogue.lister_capacites().map(func(c: Dictionary) -> Dictionary: return _joueur.capacite(c["id"]))])
		vues.append(vue)
	_verifier(not Catalogue.systeme_actif("arbre_talents"), "l'arbre y est éteint")
	_verifier(vues[0] == vues[1], "mêmes sorts, même barre, même vie, même mana avec chaque tenue : %s" % [
		vues[1].map(func(v: Array) -> Array: return v.slice(0, 2))])
	_joueur.reinitialiser()
	_scene.free()


# --- La carte d'essai -------------------------------------------------------------

# Écrite avec la règle d'avant : des points dans trois branches, dont deux endormies.
func _tester_une_partie_d_avant() -> void:
	print("-- Une partie d'avant --")
	Catalogue.arbre_talents()[REGLAGE] = false
	_joueur.reinitialiser()
	_perso.gagner_niveaux(39)
	for branche: Array in [["robe_magicien", ["foudre", "feu_ardent", "feu_ardent", "esprit_clair"]],
			["cape_elfe", ["roulade", "pointes_affutees"]],
			["cuirasse", ["charge", "lame_lourde", "lame_lourde", "endurci", "vigueur"]]]:
		_porter(branche[0])
		for id: String in branche[1]:
			if not _talents.mettre(id):
				_verifier(false, "%s : %s" % [id, _talents.refus(id)])
	_perso.sorts.deplacer_dans_barre(0, "charge_chevalier")
	var barre := _barre()
	var connus := _connus(_perso)
	var rangs: Dictionary = _talents.vers_dictionnaire()["rangs"]
	var restants: int = _talents.points_restants()
	var mana := _perso.obtenir_mana_max()
	_verifier("foudre" not in connus and "charge_chevalier" in connus, "avant : en cuirasse, la foudre dort")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_verifier(sauvegarde.sauvegarder(Vector3.ZERO, _joueur), "partie écrite")

	Catalogue.arbre_talents()[REGLAGE] = true
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"], "relue avec toutes les branches")
	sauvegarde.chemin = ancien
	_verifier(relu.talents.vers_dictionnaire()["rangs"] == rangs and relu.talents.points_restants() == restants,
		"mêmes points : %s, %d à placer" % [rangs, restants])
	_verifier(connus.all(func(id: String) -> bool: return relu.personnage.sorts.connait(id)), "aucun sort perdu")
	var apres: Array = relu.personnage.sorts.obtenir_barre()
	_verifier(range(barre.size()).all(func(i: int) -> bool: return barre[i] == "" or apres[i] == barre[i]),
		"chaque sort garde sa case : %s, puis %s" % [barre, apres])
	_verifier(["foudre", "roulade", "charge_chevalier"].all(func(id: String) -> bool: return relu.personnage.sorts.connait(id)),
		"et les sorts des trois branches sont là ensemble")
	_verifier(relu.personnage.obtenir_mana_max() > mana, "Esprit clair (magicien) compte en cuirasse : %d -> %d de mana" % [
		mana, relu.personnage.obtenir_mana_max()])
	relu.free()


func _tester_les_tenues() -> void:
	print("-- La tenue ne change plus rien aux talents --")
	_talents.relire_les_arbres({})  # sinon l'arbre enregistré remet ses points tout seul
	_joueur.reinitialiser()
	_perso.gagner_niveaux(39)
	for id: String in ["foudre", "charge", "roulade", "lame_lourde", "vigueur"]:
		_verifier(_talents.mettre(id), "%s s'apprend sans tenue" % id)
	var force := int(_joueur.capacite("coup_puissant")["degats"])
	_verifier(force > int(Catalogue.obtenir_capacite("coup_puissant")["degats"]), "Lame lourde agit sans cuirasse")
	var barre := _barre()
	for tenue: String in TENUES + [""]:
		if tenue == "":
			_joueur.desequiper("torse")
		else:
			_porter(tenue)
		_verifier(_barre() == barre and _joueur.capacite("coup_puissant")["degats"] == force
			and _perso.sorts.connait("foudre") and _perso.sorts.connait("charge_chevalier"),
			"%s : mêmes sorts, même barre" % (tenue if tenue != "" else "sans rien"))


# L'arme, elle, est toujours demandée, et l'info-bulle le dit.
func _tester_les_armes() -> void:
	print("-- L'arme demandée --")
	var sorts: Node = _scene.get_node("Player/CombatJoueur").sorts_talents
	for cas: Array in [["tir_en_eventail", "epee", "distance"], ["coup_brutal_chevalier", "arc", "contact"]]:
		_joueur.inventaire.ajouter(cas[1])
		_joueur.equiper("arme", cas[1])
		var refus: String = sorts.refus(Catalogue.obtenir_capacite(cas[0]))
		_verifier(refus == FrappesTalents.REFUS[cas[2]], "%s avec %s : « %s »" % [cas[0], cas[1], refus])
	var panneau: Control = _scene.get_node("Hud").panneau_talents
	for cas: Array in [["tir_en_eventail", "distance"], ["coup_brutal", "contact"]]:
		var bulle: String = panneau.find_child("Talent_" + cas[0], true, false)._get_tooltip(Vector2.ZERO)
		_verifier(FrappesTalents.REFUS[cas[1]] in bulle and not "porter" in bulle, "info-bulle : %s" % bulle.replace("\n", " / "))


# Une barre rangée sous une tenue, avant : l'arbre la retrouve quand on y revient.
func _tester_la_barre_d_un_autre_arbre() -> void:
	print("-- La barre d'un autre arbre --")
	_joueur.reinitialiser()
	_perso.gagner_niveaux(9)
	var rangee := ["foudre", "dash", "blocage", "coup_puissant", "", "boule_de_feu"]
	_talents.relire_les_arbres({"utilise": 0, "arbres": [[], ["foudre", "vigueur"], []]})
	_talents.charger_dictionnaire({"rangs": {}, "barres": {"2 mage": rangee}})
	_talents.chez_le_maitre = true
	_verifier(_talents.utiliser(1) and _barre() == rangee, "arbre 2 : %s" % [_barre()])
	_talents.chez_le_maitre = false
	_talents.relire_les_arbres({})
	_joueur.reinitialiser()
