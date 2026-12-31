extends SceneTree
## Les moments forts de l'histoire ont leur son provisoire, entendu de sa source et jamais
## deux fois le même : porte du château, feu du phare, navire (bois et cloche), gardien des
## orages (éveil, coup), Garm (réveil, pas, élan, griffes), dragon qui se pose, ombre chez Sauron,
## les coups sous la trappe clouée du navire, les lances, le cercle et la griffe du sorcier.
## Puis Garm pour de vrai : il se lève en grondant, et ses pas font trembler la cour.
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path . -s res://scripts/test_sons_histoire.gd

const SONS := ["porte_chateau_ouvre", "porte_chateau_ferme", "phare_feu_prend", "navire_grince", "navire_cloche",
	"gardien_orages_eveil", "gardien_orages_frappe", "garm_reveil", "garm_pas", "dragon_se_pose", "ombre_apparait",
	"garm_elan", "garm_griffe", "navire_trappe_frappe", "sorcier_lances", "sorcier_cercle", "sorcier_griffe"]
const COUR := "res://scenes/mondes/cour_de_garm.tscn"

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK] " if ok else "[ECHEC] ") + texte)
	if not ok:
		_echecs += 1


func _lire(chemin: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(chemin))


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	_la_table()
	_les_fiches()
	await _jouer_ou()
	await _garm()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_table() -> void:
	print("\n-- La table --")
	var provisoires: Dictionary = _lire("res://scripts/bdd/data/sons_provisoires.json")["evenements"]
	for nom: String in SONS:
		var fiche: Dictionary = provisoires.get(nom, {})
		var fichiers: Array = fiche.get("fichiers", [])
		_verifier(fichiers.size() >= 2 and fichiers.all(func(c: String) -> bool: return ResourceLoader.exists(c)),
			"%s : %d variantes, toutes là" % [nom, fichiers.size()])
		_verifier(float(fiche.get("portee", 0.0)) > 0.0, "%s s'entend de sa source, jusqu'à %s m" % [nom, fiche.get("portee")])


func _les_fiches() -> void:
	print("\n-- Les fiches qui les demandent --")
	var navire := _lire("res://scripts/bdd/data/navire_fantome.json")
	_verifier(navire["cloche"]["son"] == "navire_cloche" and navire["grince"]["son"] == "navire_grince", "le navire : sa cloche et son bois")
	var phare: Dictionary = _lire("res://scripts/bdd/data/essai/histoire/acte1b/lieux.json")
	_verifier(JSON.stringify(phare).contains("\"son\":\"phare_feu_prend\""), "le feu du phare qui prend")
	var garm := _lire("res://scripts/bdd/data/garm.json")
	_verifier(garm["sons"]["reveil"] == "garm_reveil" and garm["sons"]["pas"] == "garm_pas" and float(garm["sons"]["pas_m"]) > 1.0,
		"Garm : son réveil et ses pas %s" % [garm["sons"]])
	_verifier(garm["sons"].get("elan") == "garm_elan" and garm["sons"].get("griffe") == "garm_griffe", "Garm : son élan et ses griffes")
	_verifier(navire["trappe"]["son"] == "navire_trappe_frappe", "le navire : les coups sous la trappe")
	var sorcier: Dictionary = _lire("res://scripts/bdd/data/boss_final/sorcier.json")["sons"]
	for cle: String in ["lances", "cercle", "griffe"]:
		_verifier(sorcier[cle] == ["sorcier_" + cle, "coup_puissant"], "le sorcier, « %s » : son son, sinon l'ancien %s" % [cle, sorcier[cle]])


func _jouer_ou() -> void:
	print("\n-- Le son provisoire, sinon l'ancien --")
	var sons := root.get_node("Sons")
	Catalogue.choisir_reglages("essai")
	await process_frame
	await process_frame
	_lignes.clear()
	_verifier(sons.jouer_ou("garm_pas", "", Vector3(1.0, 0.0, 2.0)) != null, "carte d'essai : le son provisoire part")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[sons] son provisoire : garm_pas en (1.0, 0.0, 2.0)")),
		"situé, au journal %s" % [_lignes])
	Catalogue.choisir_reglages("")
	await process_frame
	await process_frame
	_lignes.clear()
	_verifier(sons.jouer_ou("garm_pas", "", Vector3.ZERO) == null and sons.jouer_ou("garm_pas", "", Vector3.ZERO) == null,
		"carte de jeu : rien")
	_verifier(_lignes.filter(func(l: String) -> bool: return l.contains("garm_pas : pas de son ici")).size() == 1,
		"et le journal le dit une fois %s" % [_lignes])
	sons._dernier.clear()
	var lecteur: Node = sons.jouer_ou("porte_chateau_ferme", "porte_ferme", Vector3.ZERO)
	_verifier(lecteur != null and str(lecteur.stream.resource_path).contains("doorClose"), "la grande porte garde l'ancien son là-bas")
	# Le sorcier : la liste de ses données, le premier qui existe ici.
	_verifier(load("res://scripts/boss_final/sorcier/sorcier_neant.gd") != null, "le script du sorcier se lit")
	sons._dernier.clear()
	var ancien: Node = sons.jouer_premier(["sorcier_lances", "coup_puissant"], Vector3.ZERO)
	_verifier(ancien != null and not str(ancien.stream.resource_path).contains("sorcier_lances"), "carte de jeu : ses lances gardent l'ancien coup")
	_verifier(sons.jouer_premier(["", "rien_du_tout"], Vector3.ZERO) == null, "rien d'existant : rien")
	Catalogue.choisir_reglages("essai")
	await process_frame
	await process_frame
	sons._dernier.clear()
	var neuf: Node = sons.jouer_premier(["sorcier_lances", "coup_puissant"], Vector3.ZERO)
	_verifier(neuf != null and str(neuf.stream.resource_path).contains("sorcier_lances"), "carte d'essai : son son à lui")


func _garm() -> void:
	print("\n-- Garm se lève, puis court --")
	root.get_node("Joueur").reinitialiser()
	var monde := Node3D.new()
	root.add_child(monde)
	var heros: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	monde.add_child(heros)
	var cour: Node3D = load(COUR).instantiate()
	monde.add_child(cour)
	var garm: CharacterBody3D = cour.combat.garm
	heros.global_position = Vector3(0.0, 0.2, 16.0)
	for i in 30:
		await physics_frame
	_lignes.clear()
	heros.global_position = Vector3(0.0, 0.2, 5.0)  # assez près : il se réveille
	for i in 360:
		root.get_node("Joueur").personnage.restaurer_tout()
		if i % 60 == 0:  # le héros recule : Garm le suit, en courant
			heros.global_position = garm.global_position + Vector3(0.0, 0.2, 9.0)
		await physics_frame
	var reveil := _lignes.filter(func(l: String) -> bool: return l.begins_with("[sons] son provisoire : garm_reveil en "))
	var pas := _lignes.filter(func(l: String) -> bool: return l.begins_with("[sons] son provisoire : garm_pas en "))
	_verifier(reveil.size() == 1, "il se lève en grondant, une fois %s" % [reveil])
	_verifier(pas.size() >= 2, "ses pas s'entendent : %d en 6 s" % pas.size())
	var fichiers := {}
	var quel := RegEx.create_from_string("garm_pas_\\d\\.ogg")
	for ligne: String in pas:
		var trouve := quel.search(ligne)
		if trouve != null:
			fichiers[trouve.get_string()] = true
	print("  pas joués : ", fichiers.keys())
	# Son élan et ses griffes : leur son à eux, plus le coup brutal emprunté.
	_lignes.clear()
	root.get_node("Sons")._dernier.clear()
	garm._son_du_coup("elan")
	garm._son_du_coup("griffe")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[sons] son provisoire : garm_elan en "))
		and _lignes.any(func(l: String) -> bool: return l.begins_with("[sons] son provisoire : garm_griffe en ")),
		"son élan et ses griffes ont leur son %s" % [_lignes.filter(func(l: String) -> bool: return l.contains("son provisoire"))])
	monde.free()
