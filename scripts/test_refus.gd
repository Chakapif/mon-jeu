extends "res://scripts/test_sac_et_coffre.gd"
## =============================================================================
## test_refus.gd — Un clic droit ou F qui ne fait rien dit pourquoi (refus.gd)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_refus.gd
## Pour chaque sorte d'objet, un clic impossible donne une ligne près du héros et une
## au journal ; jamais deux lignes à la fois, une seconde et demie. Un sort sans mana le dit.

const Refus := preload("res://scripts/refus.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const AReparer := preload("res://scripts/a_reparer.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")

var _journal := Journal.new()
var _heros: CharacterBody3D
var _butin: Node


## Le fichier de partie, sans fichier : les lignes « refus ».
class Journal extends Node:
	var lignes: Array[String] = []

	func info(categorie: String, message: String) -> void:
		if categorie == "refus":
			lignes.append(message)


## Un objet du clic droit qui refuse, comme l'enclume quand le forgeron travaille.
class Occupe extends Node3D:
	func _ready() -> void:
		add_to_group(ToucheFouiller.GROUPE)

	func a_portee() -> bool:
		return true

	func clic_droit() -> bool:
		return false

	func raison_du_refus() -> String:
		return "le forgeron est au travail : attends qu'il ait fini"


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_manches.cfg"
	_nettoyer()
	root.size = Vector2i(1280, 720)
	await _ouvrir(Cartes.CARTES["essai"])
	_heros = _scene.get_node("Player")
	_butin = _scene.get_node("ButinJoueur")
	root.get_node("Debug")._modules["log"] = _journal

	await _tester_zones()
	await _tester_reparer()
	await _tester_objet_qui_refuse()
	await _tester_touche_f()
	await _tester_une_seule_ligne()
	await _tester_sort_sans_mana()

	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _pres_du_heros(objet: Node3D, ecart := 1.0) -> void:
	_scene.add_child(objet)
	objet.global_position = _heros.global_position + Vector3(ecart, 0.0, 0.0)


func _effacer() -> void:
	_journal.lignes.clear()
	var ligne := _heros.get_node_or_null(Refus.NOM) as Label3D
	if ligne != null:
		ligne.hide()


## Après un clic : une ligne à l'écran qui commence par [param attendu], et une seule
## au journal, qui nomme l'objet [param nom] et la raison.
func _une_ligne(attendu: String, nom: String, quoi: String) -> void:
	var ecran := Refus.texte(_scene)
	_verifier(ecran.begins_with(attendu), "%s : à l'écran « %s » (attendu « %s… »)" % [quoi, ecran, attendu])
	_verifier(_journal.lignes.size() == 1 and _journal.lignes[0].contains(nom)
		and _journal.lignes[0].contains(attendu.left(1).to_lower() + attendu.substr(1)),
		"%s : une ligne au journal, avec l'objet et la raison %s" % [quoi, _journal.lignes])


func _zone(texte: String, refus: String) -> Area3D:
	var cloche := Node3D.new()
	cloche.name = "Cloche"
	_pres_du_heros(cloche)
	var zone = ZoneACliquer.poser(cloche, Vector3(1.0, 2.0, 1.0), 3.0,
		func() -> String: return texte, func() -> bool: return false)
	if refus != "":
		zone.refus = func() -> String: return refus
	return zone


# --- Essais -------------------------------------------------------------------

func _tester_zones() -> void:
	print("\n-- Zones à cliquer --")
	var tard := _zone("", "trop tard : l'assaut a commencé")
	await _images()
	_effacer()
	_butin.cliquer_sur(tard)
	_une_ligne("Trop tard : l'assaut a commencé", "ZoneACliquer", "zone avec sa raison")

	var muette := _zone("sonner la cloche", "")
	await _images()
	_effacer()
	_butin.cliquer_sur(muette)
	_une_ligne("Rien ne se passe ici pour l'instant", "ZoneACliquer", "zone sans raison")

	_effacer()
	muette.get_parent().global_position = _heros.global_position + Vector3(9.0, 0.0, 0.0)
	await _images()
	_butin.cliquer_sur(muette)
	_une_ligne("Trop loin", "ZoneACliquer", "zone trop loin")
	_verifier(_journal.lignes.size() == 1 and _journal.lignes[0].contains("trop loin, à 9.0 m"),
		"trop loin : la distance est au journal %s" % [_journal.lignes])
	tard.get_parent().queue_free()
	muette.get_parent().queue_free()
	await _images()


func _tester_reparer() -> void:
	print("\n-- Réparer sans matériaux --")
	_joueur.inventaire.vider()
	var mur := Node3D.new()
	_pres_du_heros(mur, 0.0)
	var place := AReparer.poser(mur, Vector3(2.0, 1.0, 0.0), Vector3(2.0, 2.0, 2.0), {"nom": "le mur",
		"objet": BOIS, "son": "coup_de_pioche", "combien": func() -> int: return 3, "reparer": func() -> void: pass})
	await _images()
	_effacer()
	_heros.get_node("Regeneration").avancer_temps(60.0)  # hors combat : le prix compte
	var suite: String = _butin.cliquer_sur(place)
	_une_ligne("Il te faut 3 bûches, tu en as 0", "le mur", "réparer")
	_verifier(suite.begins_with("refusé, il te faut 3"), "le clic est noté refusé, avec la raison : « %s »" % suite)
	mur.queue_free()
	await _images()


func _tester_objet_qui_refuse() -> void:
	print("\n-- Un objet occupé (enclume, canon, coffre vide...) --")
	var enclume := Occupe.new()
	enclume.name = "Enclume"
	_pres_du_heros(enclume)
	await _images()
	_effacer()
	_butin.cliquer_sur(enclume)
	_une_ligne("Le forgeron est au travail", "Enclume", "objet occupé")
	enclume.queue_free()
	await _images()


func _tester_touche_f() -> void:
	print("\n-- Touche F --")
	var tard := _zone("", "trop tard : l'assaut a commencé")
	await _images()
	_effacer()
	_butin.fouiller_autour()
	_une_ligne("Trop tard : l'assaut a commencé", "ZoneACliquer", "F sur la zone qui refuse")
	tard.get_parent().queue_free()
	await _images()
	_effacer()
	_butin.fouiller_autour()
	_verifier(Refus.texte(_scene) == "" and _journal.lignes.is_empty(), "F sans rien autour : rien n'est dit")


func _tester_une_seule_ligne() -> void:
	print("\n-- Une ligne à la fois --")
	_effacer()
	Refus.dire(_butin, "un", "première raison")
	Refus.dire(_butin, "deux", "seconde raison")
	var lignes := _heros.find_children(Refus.NOM, "Label3D", false, false)
	_verifier(lignes.size() == 1 and Refus.texte(_scene) == "Seconde raison",
		"la seconde remplace la première : %d ligne, « %s »" % [lignes.size(), Refus.texte(_scene)])
	var duree := float(Catalogue.reglage("refus_duree_s"))
	await create_timer(duree - 0.3).timeout
	_verifier(Refus.texte(_scene) == "Seconde raison", "elle reste encore à %.1f s" % (duree - 0.3))
	await create_timer(0.5).timeout
	_verifier(Refus.texte(_scene) == "", "elle s'efface après %.1f s" % duree)


func _tester_sort_sans_mana() -> void:
	print("\n-- Un sort sans mana --")
	var etiquette: Label = _heros.get_node("Ciblage")._cadre.etiquette_message
	etiquette.visible = false
	_heros.get_node("CombatJoueur")._refuser({"id": "boule_de_feu"}, "mana")
	_verifier(etiquette.visible and etiquette.text == "Pas assez de mana", "une ligne : « %s »" % etiquette.text)
	_heros.get_node("CombatJoueur")._refuser({"id": "boule_de_feu"}, "mana")
	_verifier(etiquette.text == "Pas assez de mana", "deux refus de suite : la même ligne, pas deux")
