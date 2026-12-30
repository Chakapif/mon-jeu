extends SceneTree
## =============================================================================
## test_histoire_acte3.gd — L'acte 3 de l'histoire : quêtes 12 à 15, joué de bout en bout
## =============================================================================
##   godot --headless --path . -s res://scripts/test_histoire_acte3.gd
## deroulement.gd reçoit les évènements à la main ; les scènes (visiteur.gd, appel_du_lac.gd)
## sont posées pour de vrai dans l'arbre, avec un héros de test, et jouent leurs secondes.
## Tout ce qui se passe doit être au journal.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Visiteur := preload("res://scripts/histoire/acte3/visiteur.gd")
const AppelDuLac := preload("res://scripts/histoire/acte3/appel_du_lac.gd")
const SceneActe3 := preload("res://scripts/histoire/acte3/scene_acte3.gd")

const MIENNES := [12, 13, 14, 15]
const MOTS_INTERDITS := ["prêt ?", "attention", "danger", "tu vas mourir", "mourras", "bravo", "!", "soldat du futur"]
const IMAGES_MAX := 3000

var _nb_tests := 0
var _nb_echecs := 0
var _lignes: Array[String] = []   # le journal de partie (Debug.ligne_notee)
var _dites: Array[String] = []    # les sous-titres (deroulement.dit)
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'histoire, acte 3 ===")
	Catalogue.choisir_reglages("essai")
	Recit.oublier()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	_poser_le_heros()
	_tester_les_fiches()
	await _tester_le_visiteur("reste")
	await _tester_le_visiteur("dos")
	_tester_le_rechargement()
	await _tester_l_acte()
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _poser_le_heros() -> void:
	var monde := Node3D.new()
	monde.name = "MondeDeTest"
	root.add_child(monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(600.0, 1.0, 600.0)
	forme.shape = boite
	sol.add_child(forme)
	sol.position = Vector3(0.0, -0.5, 0.0)
	monde.add_child(sol)
	_heros = CharacterBody3D.new()
	_heros.name = "HerosDeTest"
	_heros.add_to_group("joueur")
	monde.add_child(_heros)
	_heros.global_position = Vector3(66.5, 0.0, -8.0)


func _nouveau(joueur) -> Deroulement:
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return {}
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	d.dit.connect(func(_qui: String, texte: String, _voix: String) -> void: _dites.append(texte))
	root.get_node("Debug").ligne_notee.connect(d.sur_trace)
	return d


func _oublier(d: Deroulement) -> void:
	if root.get_node("Debug").ligne_notee.is_connected(d.sur_trace):
		root.get_node("Debug").ligne_notee.disconnect(d.sur_trace)


func _au_journal(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return morceau in l)


# La scène d'une étape « script », posée comme le fait histoire.gd.
func _poser_scene(modele: GDScript, d: Deroulement, rapide := {}) -> Node:
	var scene: Node = modele.new()
	root.add_child(scene)
	scene.commencer(d, d.etape_en_cours())
	for cle: String in rapide:
		scene.reglages[cle] = rapide[cle]
	return scene


func _attendre(scene: Node, fin: Callable) -> bool:
	for i in IMAGES_MAX:
		if fin.call():
			return true
		await process_frame
	return fin.call()


func _tester_les_fiches() -> void:
	print("\n-- Les fiches 12 à 15 --")
	var fautes := Recit.fautes().filter(func(f: String) -> bool:
		return MIENNES.any(func(n: int) -> bool: return f.begins_with(str(Recit.par_numero(n)["id"]))))
	_verifier(fautes.is_empty(), "aucune faute %s" % [fautes])
	var textes: Array[String] = []
	for n: int in MIENNES:
		var fiche := Recit.par_numero(n)
		_verifier(not fiche.is_empty() and int(fiche["acte"]) == 3, "quête %d : %s, acte 3" % [n, fiche.get("titre", "?")])
		textes.append(str(fiche["passe"]))
		for e: Dictionary in fiche["etapes"]:
			textes.append(str(e["journal"]))
			_verifier(e["type"] != "script" or e.has("trace"), "quête %d / %s : une scène sautée au rechargement ne bloque pas" % [n, e["id"]])
	var scenes := FileAccess.get_file_as_string(SceneActe3.SCENES)
	textes.append(scenes)
	var bavards := textes.filter(func(t: String) -> bool:
		return MOTS_INTERDITS.any(func(m: String) -> bool: return m in t.to_lower()))
	_verifier(bavards.is_empty(), "rien n'annonce, rien ne met en garde, pas de Soldat du futur")
	_verifier(not "\"choisir\"" in "".join(MIENNES.map(func(n: int) -> String:
		return JSON.stringify(Recit.par_numero(n)))), "aucun menu de choix")


func _tester_le_visiteur(comment: String) -> void:
	print("\n-- 12, le visiteur : on refuse en %s --" % ("restant là" if comment == "reste" else "tournant le dos"))
	_lignes.clear()
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(12)
	_verifier(d.quete_en_cours().get("numero", 0) == 12 and joueur.personnage.obtenir_niveau() == 36, "au début de la 12, niveau 36")
	_heros.global_position = Vector3(20.0, 0.0, 20.0)
	d.sur_position(_heros.global_position, "essai")
	_verifier(d.etape_en_cours().get("id", "") == "cour", "loin de la cour : on y va encore")
	_heros.global_position = Vector3(66.5, 0.0, -8.0)
	d.sur_position(_heros.global_position, "essai")
	_verifier(d.etape_en_cours().get("id", "") == "visiteur", "dans la cour : le vieil homme attend")
	var scene: Node = _poser_scene(Visiteur, d, {"parle_au_plus_tard_s": 0.1, "entre_phrases_s": 0.05,
		"attend_s": 0.4, "geste_s": 0.1, "apres_portails_s": 0.1, "disparait_s": 0.1})
	_verifier(scene.morvan != null and scene.morvan.is_inside_tree(), "Morvan est là")
	var echelle: float = scene.morvan.scale.x * float(scene.morvan.get("taille")) if scene.morvan.get("taille") != null else 0.0
	_verifier(absf(echelle - 2.1) < 0.2, "un vieil homme, pas un géant (%.1f m)" % echelle)
	if comment == "dos":
		await _attendre(scene, func() -> bool: return scene.temps == Visiteur.Temps.ATTEND)
		_heros.global_position += Vector3(0.0, 0.0, 40.0)
	var fini := await _attendre(scene, func() -> bool: return d.situation(Recit.par_numero(12)) == "finie")
	_verifier(fini, "la quête 12 finit d'elle-même")
	_verifier(joueur.histoire.valeur("choix:visiteur") == comment, "le refus est retenu : %s" % joueur.histoire.valeur("choix:visiteur"))
	_verifier(joueur.histoire.sait("fait:portails_morvan") and joueur.histoire.sait("choix:refus_morvan"), "la mémoire du monde le sait")
	_verifier(scene.portails.size() == 3 and scene.portails.all(func(p: Dictionary) -> bool: return p["noeud"].is_inside_tree()),
		"trois portails dans la cour")
	_verifier(d.quete_en_cours().get("numero", 0) == 13, "la 13 suit")
	var phrases_dites := _lignes.filter(func(l: String) -> bool: return l.begins_with("[histoire] dit : morvan"))
	_verifier(phrases_dites.size() >= 4, "Morvan parle, et c'est au journal (%d phrases)" % phrases_dites.size())
	for morceau: String in ["scène visiteur : commence", "Morvan paraît", "Morvan parle", "choix visiteur : %s" % comment,
			"portail de Morvan : benkei", "portail de Morvan : garlon", "portail de Morvan : talos", "Morvan s'efface",
			"passage : portails", "scène visiteur : finie", "quête 12 finie", "quête 13 commencée"]:
		_verifier(_au_journal(morceau), "au journal : %s" % morceau)
	# Un portail sans monde derrière : on y entre, rien ne se passe, c'est au journal.
	var sombre: Dictionary = {}
	for p: Dictionary in scene.portails:
		if not p["ouvert"]:
			sombre = p
	if not sombre.is_empty():
		_heros.global_position = sombre["noeud"].global_position + Vector3.UP * 0.5
		await process_frame
		await process_frame
		_verifier(_au_journal("portail de %s : sombre" % sombre["fiche"]["id"]), "un portail sans monde reste sombre, et c'est au journal")
	else:
		_verifier(true, "les trois mondes sont là")
	_oublier(d)
	scene.queue_free()
	joueur.free()
	await process_frame


func _tester_le_rechargement() -> void:
	print("\n-- Rechargé au milieu d'une scène --")
	for numero: int in [12, 13]:
		var joueur = Joueur.new()
		var d := _nouveau(joueur)
		d.preparer(numero)
		for i in 4:
			if d.etape_en_cours().get("type", "") == "script":
				break
			var e := d.etape_en_cours()
			if e["type"] == "aller":
				d.sur_position(Vector3(e["lieu"][0], e["lieu"][1], e["lieu"][2]), "essai")
			else:
				d.replique(Recit.pnj_de(str(e["qui"])))
		var avant: String = d.etape_en_cours().get("id", "")
		d.sur_trace("[carte] ouverte : essai")
		_verifier(avant != "" and d.etape_en_cours().get("id", "") != avant,
			"quête %d : la scène « %s » est sautée, l'histoire continue" % [numero, avant])
		_oublier(d)
		joueur.free()


func _tester_l_acte() -> void:
	print("\n-- 13 à 15, de bout en bout --")
	_lignes.clear()
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(13)
	_verifier(d.quete_en_cours().get("numero", 0) == 13, "au début de la 13")
	var isaure := d.replique("pnj_marchande_armes")
	_verifier("tombes des géants" in isaure, "Isaure parle des tombes, à côté de l'histoire : « %s »" % isaure)
	var pierre := d.replique("pnj_enchanteresse")
	_verifier("le ciel se fermera" in pierre, "Mélusine lit la pierre : « %s »" % pierre)
	var aldric := d.replique("pnj_montreur")
	_verifier("jamais attaqué personne" in aldric, "Aldric en travers : « %s »" % aldric)
	_verifier(d.etape_en_cours().get("id", "") == "lac", "puis le lac")
	_heros.global_position = Vector3(300.0, 0.0, 300.0)
	var lac: Node = _poser_scene(AppelDuLac, d, {"reessai_s": 0.05})
	for i in 10:
		await process_frame
	_verifier(d.etape_en_cours().get("id", "") == "lac", "loin du lac, rien n'est appelé")
	_heros.global_position = Vector3(90.0, 0.0, -90.0)
	var arrive := await _attendre(lac, func() -> bool: return d.etape_en_cours().get("id", "") == "cethiel")
	_verifier(arrive, "au bord du lac : l'étape est faite, Cethiel attend")
	_verifier(_au_journal("passage : lac") and (_au_journal("lac : pas d'horloge") or _au_journal("dragons sont appelés")
		or _au_journal("déjà en chemin")), "l'appel des dragons est au journal")
	d.sur_trace("[ennemi] mort : squelette#3 (0, 0, 0), par dague")
	_verifier(d.etape_en_cours().get("id", "") == "cethiel", "un autre mort ne compte pas")
	d.sur_trace("[ennemi] mort : dragon_boss#41 (100, 0, -105), par dague")
	_verifier(d.quete_en_cours().get("numero", 0) == 14 and joueur.histoire.est_mort("cethiel"), "Cethiel morte : la 14 commence")
	_verifier(_dites.any(func(t: String) -> bool: return "eau du lac devient noire" in t), "l'eau devient noire")
	d.sur_trace("[combat] mort du dragon volant en (80, 30, -90)")
	_verifier(d.etape_en_cours().get("id", "") == "ciel", "Vorndrak tombe : le ciel s'ouvre")
	var relue := d.replique("pnj_enchanteresse")
	_verifier("mauvais sens" in relue and "Venez vite" in relue, "Mélusine relit la pierre : « %s »" % relue.replace("\n", " / "))
	_verifier(joueur.histoire.est_mort("melusine") and joueur.histoire.est_mort("vorndrak"), "Mélusine ne revient pas")
	_verifier(d.replique("pnj_enchanteresse") == "" and not d.attend("pnj_enchanteresse"), "sa place reste vide")
	_verifier(d.quete_en_cours().get("numero", 0) == 15, "la 15 commence")
	var thibault := d.replique("pnj_marchand_armures")
	_verifier(thibault != "", "Thibault parle encore : « %s »" % thibault)
	var maelle := d.replique("pnj_villageoise")
	_verifier("dix-neuf ans" in maelle and "pas revenue seule" in maelle, "Maëlle : « %s »" % maelle.replace("\n", " / "))
	_verifier(d.situation(Recit.par_numero(15)) == "finie" and d.quete_en_cours().get("numero", 0) == 16, "la 15 finie, la 16 suit")
	for morceau: String in ["quête 13 commencée", "étape pierre", "étape aldric", "étape lac", "étape cethiel", "quête 13 finie",
			"quête 14 commencée", "étape vorndrak", "étape ciel", "quête 14 finie", "quête 15 commencée", "étape route",
			"quête 15 finie", "dit : melusine", "dit : aldric", "dit : maelle", "place vide", "scène lac : finie"]:
		if morceau == "place vide":
			continue  # histoire.gd la note en jeu, pas ici
		_verifier(_au_journal(morceau), "au journal : %s" % morceau)
	var journal := d.lignes_du_journal()
	var passes := journal.filter(func(l: Dictionary) -> bool: return l["etat"] == "terminée")
	_verifier(passes.size() == 15, "le journal garde le passé jusqu'à la 15 (%d)" % passes.size())
	_oublier(d)
	lac.queue_free()
	joueur.free()
	await process_frame
