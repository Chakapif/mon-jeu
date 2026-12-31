extends SceneTree
## =============================================================================
## test_nature_formes.gd — Au départ et sur le grand chemin, chaque chose a plusieurs formes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_nature_formes.gd
## Sur la carte d'essai (nature.gd, « formes » de nature.json) : dans la zone du départ et du
## grand chemin, les pins, les menhirs, les blocs et les cailloux ont chacun au moins trois
## formes, les feuillus en sont ; chaque version allégée garde l'image de sa forme ; deux arbres ou rochers voisins (à moins de « voisins_m ») n'ont jamais la même ;
## chaque tronc et chaque rocher qui bloque est sous son dessin ; le journal dit les formes
## posées. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Arbres := preload("res://scripts/arbres.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 60:
		await physics_frame
	var nature: Node3D = carte.get_node_or_null("Essais/Nature")
	_verifier(nature != null and not nature.groupes.is_empty(), "la nature de la carte d'essai est là")
	if nature == null or nature.groupes.is_empty():
		_finir()
		return
	var r: Dictionary = nature.reglages["formes"]
	var listes: Dictionary = r["listes"]
	var pres := float(r["voisins_m"])
	# Toutes les choses posées : [forme, lieu, dans la zone].
	var posees: Array = []
	for modele: String in nature.groupes:
		for lieu: Vector2 in nature.groupes[modele].lieux:
			posees.append([modele, lieu, nature._dans_les_zones(r, Vector3(lieu.x, 0, lieu.y))])
	for famille: Array in [["pin_vieux", "pin_fin", "sapin_fin"], ["menhir_a", "menhir_b", "menhir_c"],
			["bloc_a", "bloc_b", "bloc_c"], ["caillou_a", "caillou_b", "caillou_c"]]:
		var vues := {}
		for p: Array in posees:
			if p[2] and p[0] in famille:
				vues[p[0]] = int(vues.get(p[0], 0)) + 1
		_verifier(vues.size() >= 3 or vues.values().reduce(func(a: int, b: int) -> int: return a + b, 0) < 3,
			"dans la zone, %s : %s" % [famille[0], vues])
	var feuillus := posees.filter(func(p: Array) -> bool: return p[2] and p[0] in ["ile_a", "ile_b", "ile_c", "jeune_a"])
	_verifier(feuillus.size() > 0, "dans la zone, %d feuillus parmi les arbres" % feuillus.size())
	var mal := []
	for modele: String in nature.groupes:
		var de: Dictionary = nature.reglages["matiere_de"]
		if de.has(modele) and nature._nom_de_matiere(modele + "_leger") != de[modele]:
			mal.append(modele)
	_verifier(mal.is_empty(), "chaque version allégée a la matière de sa forme (%s)" % [mal])
	# Les voisins, dans la zone : jamais deux pareils parmi ce qui a trois formes ou plus.
	var a_trois := {}
	for base: String in listes:
		if listes[base].size() >= 3:
			for f: String in listes[base]:
				a_trois[f] = true
	var dedans := posees.filter(func(p: Array) -> bool: return p[2] and a_trois.has(p[0]))
	var pareils := 0
	var exemple := ""
	for i in dedans.size():
		for j in range(i + 1, dedans.size()):
			if dedans[i][0] == dedans[j][0] and (dedans[i][1] as Vector2).distance_to(dedans[j][1]) < pres:
				pareils += 1
				exemple = "%s en %s et %s" % [dedans[i][0], dedans[i][1], dedans[j][1]]
	_verifier(pareils == 0, "%d choses dans la zone, aucune paire de voisines pareilles à moins de %.0f m (%d : %s)" % [dedans.size(), pres, pareils, exemple])
	# Les corps qui bloquent : chacun sous son dessin, à sa place.
	var decales := 0
	var corps := 0
	for modele: String in nature.groupes:
		var g = nature.groupes[modele]
		for rang: int in g.corps:
			corps += 1
			var bloc: StaticBody3D = g.corps[rang]
			if Vector2(bloc.global_position.x, bloc.global_position.z).distance_to(g.lieux[rang]) > 0.05:
				decales += 1
	_verifier(corps > 0 and decales == 0, "%d troncs et rochers sous leur dessin (%d décalés)" % [corps, decales])
	var ligne := _lignes.filter(func(l: String) -> bool: return "formes du décor" in l)
	_verifier(ligne.size() == 1, "au journal : %s" % (ligne[0] if ligne.size() > 0 else "rien"))
	_finir()


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
