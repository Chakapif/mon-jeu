extends SceneTree
## =============================================================================
## test_etapes_qui_attendent.gd — Aucune étape de l'histoire n'attend pour toujours
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_etapes_qui_attendent.gd
## La règle : une phrase, un son ou une scène qui n'est pas joué, coupé ou couvert par un autre ne
## bloque jamais l'histoire. Deux parties :
##   1. toutes les étapes de toutes les fiches, les neuves aussi. Une étape finit par le héros
##      (parler, arriver), par un signal du jeu (« quand », « cible »), ou passe d'elle-même
##      (« en_chemin »). Toute autre dit dans sa fiche, « fini_par », ce qui la finit : « héros : … »,
##      « fait : … », « temps : … » (minuté par le jeu, jamais par un son). Une ligne de parole n'en est
##      pas un, sauf « voulu : <raison> », écrit dans la fiche ;
##   2. les vrais scripts, la phrase coupée ou le fait arrivé trop tôt : l'étape passe quand même,
##      et une partie enregistrée bloquée, puis rouverte, repart.
## Une étape facultative (« en_chemin ») se laisse en continuant sa route (son lieu, sa porte, celui à qui
## parler) : attendre sur place ne peut pas être sa seule issue, rien ne le dit au joueur.
## Code 1 si échec.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Messe := preload("res://scripts/histoire_acte1b/messe.gd")
const Cale := preload("res://scripts/histoire_acte1b/cale.gd")
const Acte1b := preload("res://scripts/histoire_acte1b/acte1b.gd")
const VoixDansLOrage := preload("res://scripts/histoire/acte2a/voix_dans_l_orage.gd")
const Visiteur := preload("res://scripts/histoire/acte3/visiteur.gd")
const MelusinePart := preload("res://scripts/histoire/acte3/melusine_part.gd")
const DerriereLaPorte := preload("res://scripts/histoire/acte3/derriere_la_porte.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")

const QUETES := 19
const FINS := ["héros : ", "fait : ", "temps : ", "voulu : "]
## Ce qu'écrit une voix ou un sous-titre : couvert par un autre, il ne vient pas.
const PAROLES := ["voix prévue", "voix :", "dit : ", "à l'écran : "]
## Un script qui écoute une parole : la partie 2 doit le jouer sans elle.
const ECOUTE_UNE_PAROLE := ["voix prévue", ".phrase_dite", ".parle()"]
const JOUES_SANS_PAROLE := ["res://scripts/histoire/acte4/nuit_des_esprits.gd"]
## Les scripts du combat final, raccourcis.
const RAPIDE := {"duree_s": 0.3, "fondu_s": 0.02, "apres_s": 0.05, "rien_s": 0.1, "a_genoux_s": 0.05, "patience_s": 0.2}
const TOUS := "air, eau, feu, terre, foudre"

var _echecs := 0
var _scene: Node3D
var _heros: CharacterBody3D
var _lances: Array[Node] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Aucune étape n'attend pour toujours ===")
	Catalogue.choisir_reglages("essai")
	Recit.oublier()
	root.get_node("Sauvegarde").actif = false
	_lire_toutes_les_etapes()
	_poser_la_scene()
	await _la_messe()
	await _la_cale()
	await _le_combat_final()
	await _les_dragons()
	await _sans_une_phrase()
	await _les_facultatives()
	await _parties_rouvertes()
	Catalogue.choisir_reglages("")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- 1. Les fiches -------------------------------------------------------------------------

func _lire_toutes_les_etapes() -> void:
	print("\n-- toutes les étapes --")
	var quetes := Recit.quetes()
	_verifier(quetes.size() >= QUETES, "%d quêtes lues" % quetes.size())
	var lues := 0
	for fiche: Dictionary in quetes:
		var fautes: Array[String] = []
		for etape: Dictionary in Recit.etapes_jouees(fiche):
			lues += 1
			var faute := _peut_attendre_toujours(etape)
			if faute == "":
				faute = _seulement_en_attendant(fiche, etape)
			if faute != "":
				fautes.append("%s (%s)" % [etape.get("id", "?"), faute])
		_verifier(fautes.is_empty(), "quête %s : aucune étape n'attend pour toujours%s" % [Recit.dite_de(fiche),
			"" if fautes.is_empty() else " : " + ", ".join(fautes)])
	print("    %d étapes lues" % lues)


# "" si l'étape finit toujours, sinon pourquoi elle peut attendre.
func _peut_attendre_toujours(etape: Dictionary) -> String:
	var fini_par := str(etape.get("fini_par", ""))
	if fini_par != "" and not FINS.any(func(f: String) -> bool: return fini_par.begins_with(f) and fini_par.length() > f.length() + 5):
		return "« fini_par » commence par %s, puis dit quoi" % [FINS]
	if not fini_par.begins_with("voulu : "):
		for quoi: Dictionary in [etape] + etape.get("options", []):
			var ligne := "%s %s" % [quoi.get("trace", ""), quoi.get("exemple", "")]
			if PAROLES.any(func(p: String) -> bool: return p in ligne):
				return "elle attend une parole : %s" % quoi.get("exemple", "")
		var script := str(etape.get("script", ""))
		if script != "" and not script in JOUES_SANS_PAROLE:
			var code := FileAccess.get_file_as_string(script)
			if ECOUTE_UNE_PAROLE.any(func(p: String) -> bool: return p in code):
				return "son script écoute une parole, et rien ne le joue sans elle ici"
	if etape.get("d_avance", false) is String and Recit.quete(str(etape["d_avance"])).is_empty():
		return "« d_avance » nomme une quête inconnue"
	if etape.get("en_chemin") is Dictionary:
		var issues := ["laisse_apres_s", "depasse"].any(func(c: String) -> bool: return etape["en_chemin"].has(c)) or etape.has("nuit_dans_s")
		return "" if issues else "prise sur le chemin, rien ne la laisse"
	if str(etape["type"]) in ["parler", "porter", "quete"]:
		return ""
	if str(etape["type"]) == "aller" and not etape.has("trace") and (etape.has("lieu") or etape.has("carte")):
		return ""
	if etape.has("cible") or etape.has("quand") and not str(etape["quand"]).begins_with("carte_ouverte"):
		return ""
	return "" if fini_par != "" else "« fini_par » ne dit pas ce qui la finit"


# "" si une étape facultative se laisse autrement qu'en attendant sur place.
func _seulement_en_attendant(fiche: Dictionary, etape: Dictionary) -> String:
	if not etape.get("en_chemin") is Dictionary:
		return ""
	var regle: Dictionary = etape["en_chemin"]
	var suite := {}  # la première étape qui n'est pas facultative, après elle
	for autre: Dictionary in fiche["etapes"].slice(fiche["etapes"].find(etape) + 1):
		if not autre.get("en_chemin") is Dictionary:
			suite = autre
			break
	if regle.has("porte") and str(regle["porte"]) != str(suite.get("monde", "")):
		return "« porte » n'est pas celle de la suite (%s)" % suite.get("monde", "aucune")
	if regle.has("loin_m") and (float(regle["loin_m"]) <= float(regle.get("pres_m", 25.0)) or not etape.has("lieu")):
		return "« loin_m » se compte depuis « lieu », plus loin que « pres_m »"
	if regle.has("parle") and regle.get("parle_dit", []).is_empty():
		return "« parle » sans « parle_dit »"
	if ["depasse", "porte", "loin_m", "parle"].any(func(c: String) -> bool: return regle.has(c)) or suite.get("type", "") == "parler":
		return ""
	return "facultative, elle ne se laisse qu'en attendant sur place"


# --- Outils --------------------------------------------------------------------------------

func _poser_la_scene() -> void:
	_scene = Node3D.new()
	_scene.name = "Scene"
	root.add_child(_scene)
	current_scene = _scene
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(1200.0, 1.0, 1200.0)
	forme.shape = boite
	sol.add_child(forme)
	sol.position.y = -0.5
	_scene.add_child(sol)
	_heros = CharacterBody3D.new()
	_heros.name = "Heros"
	_heros.add_to_group("joueur")
	_scene.add_child(_heros)


# Un déroulement comme en jeu : le journal, et le nœud de chaque étape « script » du combat final.
func _derouler(joueur) -> Deroulement:
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return {}
	d.note.connect(func(message: String) -> void: _noter("histoire", message))
	root.get_node("Debug").ligne_notee.connect(d.sur_trace)
	d.script_demande.connect(func(etape: Dictionary) -> void:
		if "acte4" in str(etape["script"]):
			_lancer_le_script(etape, d))
	return d


func _lancer_le_script(etape: Dictionary, d: Deroulement) -> void:
	var noeud: Node = (load(str(etape["script"])) as GDScript).new()
	var copie := etape.duplicate(true)
	copie["reglages"] = copie.get("reglages", {}).merged(RAPIDE, true)
	_scene.add_child(noeud)
	_lances.append(noeud)
	noeud.commencer(d, copie)


func _ranger(d: Deroulement) -> void:
	root.get_node("Debug").ligne_notee.disconnect(d.sur_trace)
	for noeud: Variant in _lances:
		if is_instance_valid(noeud):
			noeud.queue_free()
	_lances.clear()
	await _images(3)  # une scène qui commençait met encore en pause
	paused = false


func _noter(categorie: String, message: String) -> void:
	root.get_node("Debug").noter(categorie, message)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _jusqu_a(quoi: Callable, secondes := 5.0) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await process_frame
	return quoi.call()


func _etape(d: Deroulement) -> String:
	return d.cle_de_l_etape().get_slice("/", 1)


func _numero(d: Deroulement) -> int:
	return int(d.quete_en_cours().get("numero", 0))


# La partie écrite, relue comme au lancement du jeu : un autre héros, avec ce qu'elle garde.
func _rouvrir(joueur) -> Object:
	var ecrite := JSON.stringify(joueur.vers_dictionnaire())
	var autre = Joueur.new()
	autre.charger_dictionnaire(JSON.parse_string(ecrite))
	return autre


# --- 2. Quêtes 5 et 6 : une ligne dite trop tôt ----------------------------------------------

func _la_messe() -> void:
	print("\n-- quête 6 : l'ennemi abattu de loin, avant d'arriver --")
	var joueur := root.get_node("Joueur")
	var d := _derouler(joueur)
	d.tout_jouer = true
	d.preparer(6)
	_heros.global_position = Vector3(0.0, 0.0, 550.0)
	var messe := Messe.new(Acte1b.lire())
	_scene.add_child(messe)
	messe.suivre("eglise", _heros)
	messe._sur_mort_du_pretre()
	_verifier(_etape(d) == "eglise", "abattu de loin : il reste à y aller (%s)" % _etape(d))
	d.finir_etape("eglise")
	messe.suivre(_etape(d), _heros)
	_verifier(_etape(d) == "registre", "arrivé : l'étape « messe » est faite (%s)" % _etape(d))
	messe.queue_free()
	await _ranger(d)


func _la_cale() -> void:
	print("\n-- quête 5 : déjà à bord, tout arrive avant son étape --")
	var d := _derouler(root.get_node("Joueur"))
	d.preparer(5)
	var modele := GDScript.new()
	modele.source_code = "extends Node\nvar pont = null\nvar trappe = null\nvar equipage = null\nvar a_bord := true\nvar dessous := 0\nvar reglages := {}\nfunc retenir(_q: String, _o: bool, _a := false) -> void:\n\tpass\n"
	modele.reload()
	var navire: Node = modele.new()
	navire.add_to_group(&"navire_fantome")
	_scene.add_child(navire)
	var cale := Cale.new(Acte1b.lire(), null)
	_scene.add_child(cale)
	cale._soeur_levee = true
	cale._soeur_a_terre = true
	for voulue: String in ["cloche", "cale", "soeur"]:
		_verifier(_etape(d) == voulue, "l'étape « %s » (%s)" % [voulue, _etape(d)])
		cale.suivre(_etape(d), _heros, 0.5)
	_verifier(_etape(d) == "retour", "le fait compte à chaque étape, même sans sa ligne (%s)" % _etape(d))
	cale.queue_free()
	navire.queue_free()
	await _ranger(d)


# --- Quêtes 16 et 17 : le combat final, toutes les voix coupées --------------------------------

# Les lignes que combat_final.gd écrit toujours, sans une seule voix.
func _lignes_du_combat() -> Array[String]:
	var lignes: Array[String] = ["étape DUEL, posés : "]
	var poses: PackedStringArray = []
	for element: String in ReglagesBossFinal.ELEMENTS:
		for etape in ["BARRIERE", "PLATEFORME", "RETOUR"]:
			lignes.append("étape %s, posés : %s" % [etape, ", ".join(poses)])
		poses.append(element)
		if poses.size() < ReglagesBossFinal.ELEMENTS.size():
			lignes.append("étape A_TERRE, posés : %s" % ", ".join(poses))
			lignes.append("étape DUEL, posés : %s" % ", ".join(poses))
	lignes.append_array(["étape DERNIER_DUEL, posés : " + TOUS, "étape FIN, posés : " + TOUS, "étape DEHORS, posés : " + TOUS])
	return lignes


# Une ligne après l'autre. Pendant une scène, le jeu est en pause : le combat attend.
func _combattre(lignes: Array) -> void:
	for ligne: String in lignes:
		_noter("boss final", ligne)
		await _images(4)
		await _jusqu_a(func() -> bool: return not paused)
		await _images(8)


func _au_bout(d: Deroulement, quoi: String) -> void:
	var ok := await _jusqu_a(func() -> bool: return _numero(d) == 18)
	_verifier(ok, "%s : l'histoire va jusqu'à la quête 18 (%s)" % [quoi, d.cle_de_l_etape()])


func _le_combat_final() -> void:
	print("\n-- quêtes 16 et 17 : le combat final sans une voix --")
	var joueur = Joueur.new()
	var d := _derouler(joueur)
	d.preparer(16)
	d.finir_etape("dragon")
	await _combattre(_lignes_du_combat())
	await _au_bout(d, "toutes les voix coupées")
	await _ranger(d)
	joueur.free()

	joueur = Joueur.new()
	d = _derouler(joueur)
	d.preparer(16)
	await _combattre(_lignes_du_combat())
	await _au_bout(d, "entré au combat pendant l'étape facultative")
	await _ranger(d)
	joueur.free()

	joueur = Joueur.new()
	d = _derouler(joueur)
	d.preparer(16)
	d.finir_etape("dragon")
	d.finir_etape("portail")
	await _combattre(_lignes_du_combat().slice(-2))
	await _au_bout(d, "l'histoire en retard, le combat déjà fini")
	await _ranger(d)
	joueur.free()

	# Un combat d'essai (/phase, les boutons de la liste) : ses éléments sont posés d'avance, rien n'y est gagné.
	joueur = Joueur.new()
	d = _derouler(joueur)
	d.preparer(16)
	var faits: int = joueur.histoire.faits.size()
	await _combattre(_lignes_du_combat().map(func(l: String) -> String: return l + " (essai)"))
	_verifier(d.cle_de_l_etape() == "16_les_cinq_prisonniers/dragon" and joueur.histoire.faits.size() == faits,
		"un combat d'essai entier : l'histoire n'a pas bougé (%s, %d faits de plus)" % [d.cle_de_l_etape(), joueur.histoire.faits.size() - faits])
	d.finir_etape("dragon")
	d.finir_etape("portail")
	await _combattre(_lignes_du_combat().map(func(l: String) -> String: return l + " (essai)"))
	_verifier(d.cle_de_l_etape() == "16_les_cinq_prisonniers/nuit_air", "ni pendant les nuits (%s)" % d.cle_de_l_etape())
	await _ranger(d)
	joueur.free()

	# Un fait ne compte que pour l'étape qui l'attend, pendant la quête que sa fiche nomme.
	joueur = Joueur.new()
	d = _derouler(joueur)
	d.preparer(15)
	_noter("boss final", "étape FIN, posés : " + TOUS)
	_verifier(joueur.histoire.faits.keys().all(func(c: String) -> bool: return not c.begins_with("avance:")),
		"le combat fini pendant la quête 15 : rien n'est retenu pour la 17")
	await _ranger(d)
	joueur.free()


func _les_dragons() -> void:
	print("\n-- quête 14 : abattu pendant l'étape facultative --")
	var joueur = Joueur.new()
	var d := _derouler(joueur)
	d.signaux = true
	d.preparer(14)
	_verifier(_etape(d) == "longue_vue", "l'étape facultative (%s)" % _etape(d))
	d.sur_evenement("dragon_tue", "vorndrak")
	_verifier(_etape(d) == "ciel", "il compte, rien n'est à refaire (%s)" % _etape(d))
	await _ranger(d)
	joueur.free()


# --- Les scènes minutées : toutes leurs phrases retirées --------------------------------------

func _figurant(source: String, groupe: String, ou: Vector3) -> Node3D:
	var modele := GDScript.new()
	modele.source_code = "extends Node3D\n" + source
	modele.reload()
	var noeud: Node3D = modele.new()
	noeud.add_to_group(groupe)
	_scene.add_child(noeud)
	noeud.global_position = ou
	return noeud


func _muette(scene: Node, rapide: Dictionary) -> void:
	for cle: String in scene.reglages.keys():
		if scene.reglages[cle] is Array and not scene.reglages[cle].is_empty() and scene.reglages[cle][0] is Dictionary \
				and scene.reglages[cle][0].has("texte"):
			scene.reglages[cle] = []
	scene.reglages.merge(rapide, true)


func _sans_une_phrase() -> void:
	print("\n-- les scènes minutées, toutes leurs phrases retirées --")
	root.get_node("Sauvegarde").carte = "essai"
	var joueur = Joueur.new()
	var d := _derouler(joueur)
	d.preparer(7)
	for id: String in ["aldric", "elephant", "nuage", "gardien"]:
		d.finir_etape(id)
	_verifier(_etape(d) == "voix", "quête 7, « voix » (%s)" % _etape(d))
	var lieu := _figurant("var id := \"orages\"\nvar etape := \"calme\"\n", "lieux_vivants", Vector3(-108.0, 0.0, 75.0))
	_heros.global_position = lieu.global_position
	var voix := VoixDansLOrage.new()
	_scene.add_child(voix)
	var etape := d.etape_en_cours().duplicate(true)
	etape["suite"] = []
	etape["fin_apres_s"] = 0.1
	voix.commencer(d, etape)
	_verifier(await _jusqu_a(func() -> bool: return _numero(d) == 8), "quête 7, « voix » : muette, elle finit (%s)" % d.cle_de_l_etape())
	voix.queue_free()
	lieu.queue_free()

	d.preparer(14)
	d.finir_etape("longue_vue")
	d.finir_etape("vorndrak")
	var elle := _figurant("var id_pnj := \"pnj_enchanteresse\"\n", "pnj_amicaux", Vector3(70.0, 0.0, -14.4))
	_heros.global_position = Vector3(71.5, 0.0, -13.0)
	var depart := MelusinePart.new()
	_scene.add_child(depart)
	depart.commencer(d, d.etape_en_cours())
	_muette(depart, {"entre_phrases_s": 0.05, "pose_s": 0.05, "marche_s": 0.1})
	_verifier(await _jusqu_a(func() -> bool: return _numero(d) == 15), "quête 14, « ciel » : muette, elle finit (%s)" % d.cle_de_l_etape())
	elle.queue_free()

	d.preparer(12)
	d.finir_etape("cour")
	_heros.global_position = Vector3(66.5, 0.0, -8.0)
	var scene := Visiteur.new()
	_scene.add_child(scene)
	scene.commencer(d, d.etape_en_cours())
	_muette(scene, {"parle_au_plus_tard_s": 0.1, "entre_phrases_s": 0.05, "attend_s": 0.1, "geste_s": 0.1,
		"apres_portails_s": 0.1, "disparait_s": 0.1})
	_verifier(await _jusqu_a(func() -> bool: return _etape(d) == "forge", 20.0), "quête 12, « visiteur » : muette, elle finit (%s)" % d.cle_de_l_etape())
	for portes: Node in _scene.find_children("PortailsDeMorvan*", "", true, false):
		portes.queue_free()
	await _ranger(d)
	joueur.free()


# --- Les étapes facultatives : laissées en continuant sa route -----------------------------------

func _facultative(d: Deroulement) -> Node:
	var noeud: Node = (load(str(d.etape_en_cours()["script"])) as GDScript).new()
	_scene.add_child(noeud)
	_lances.append(noeud)
	noeud.commencer(d, d.etape_en_cours())
	return noeud


func _amener(d: Deroulement, quete: Variant, voulue: String) -> void:
	d.preparer(quete)
	for garde in 30:
		if _etape(d) == voulue:
			return
		d.finir_etape(_etape(d))
	_verifier(false, "quête %s : l'étape « %s » existe" % [quete, voulue])


func _veiller(noeud: Node, secondes: float) -> void:
	for i in roundi(secondes / 0.5):
		if is_instance_valid(noeud):
			noeud._vivre(0.5)


func _aller(x: float, z: float) -> void:
	_heros.global_position = Vector3(x, 0.0, z)


func _les_facultatives() -> void:
	print("\n-- les étapes facultatives : laissées en continuant sa route --")
	root.get_node("Sauvegarde").carte = "essai"
	root.get_node("Sauvegarde").compte.erase("maison")
	var joueur = Joueur.new()
	var d := _derouler(joueur)
	var passage := PassageMonde.de(_heros)

	# Quête 12 : la porte de la suite, et elle seule. Chercher de quoi faire ne laisse rien.
	for cas: Array in [["forge", "pont_des_sabres", "sabres"], ["breche", "labyrinthe", "labyrinthe"]]:
		_amener(d, 12, cas[0])
		var noeud := _facultative(d)
		for ou: Array in [[87.0, 23.0], [66.5, -8.0], [62.0, -10.0], [-60.0, -40.0], [300.0, 300.0], [87.0, 23.0]]:
			_aller(ou[0], ou[1])
			_veiller(noeud, 20.0)
		_verifier(_etape(d) == cas[0], "« %s » : parti au loin et revenu, par la cour et la grande porte, elle attend (%s)" % [cas[0], _etape(d)])
		passage.parti.emit(_heros, "gnipa")
		_verifier(_etape(d) == cas[0], "« %s » : une autre porte ne la laisse pas" % cas[0])
		passage.nom = cas[1]
		if "essai" in passage:
			passage.set("essai", true)
			passage.parti.emit(_heros, cas[1])
			_verifier(_etape(d) == cas[0], "« %s » : la même, par une commande, ne la laisse pas" % cas[0])
			passage.set("essai", false)
		passage.parti.emit(_heros, cas[1])
		_verifier(_etape(d) == cas[2], "« %s » : la porte de la suite la laisse (%s)" % [cas[0], _etape(d)])
		_verifier(str(joueur.histoire.valeur("passe:12_le_visiteur/" + cas[0])) == "laissé", "« %s » : la partie s'en souvient" % cas[0])
		passage.nom = ""
	# Déjà derrière la porte quand son étape commence : l'arrivée compte.
	_amener(d, 12, "sabres")
	passage.nom = "pont_des_sabres"
	var dedans := DerriereLaPorte.new()
	_scene.add_child(dedans)
	_lances.append(dedans)
	var a_voir: Dictionary = d.etape_en_cours().duplicate()
	a_voir.erase("vaincu")  # une porte où voir suffit
	dedans.commencer(d, a_voir)
	_verifier(joueur.histoire.sait("vu:monde_pont_des_sabres"), "déjà derrière la porte quand l'étape commence : vu")
	passage.nom = ""

	_amener(d, 12, "maison")
	var toit := _facultative(d)
	for ou: Array in [[42.0, 98.0], [-60.0, -40.0], [70.0, -12.0], [42.0, 98.0]]:
		_aller(ou[0], ou[1])
		_veiller(toit, 60.0)
	_verifier(_etape(d) == "maison", "« maison » : parti chercher du bois et de la pierre, puis au marché, elle attend (%s)" % _etape(d))
	_verifier(d.attend("pnj_enchanteresse"), "« maison » : la personne de la suite a quelque chose à dire")
	_verifier(d.replique("pnj_enchanteresse") != "" and _etape(d) == "nuit", "« maison » : lui parler la laisse, la nuit vient (%s)" % _etape(d))

	# La suite est quelqu'un : lui parler laisse tout ce qui est facultatif avant, et commence la suite.
	for cas: Array in [[2, "os_des_morts", "pnj_maitre_d_armes", "mur"], [8, "geant", "pnj_enchanteresse", "melusine"], [15, "tour", "pnj_villageoise", "route"],
			[15, "oeuf", "pnj_villageoise", "route"]]:
		_amener(d, cas[0], cas[1])
		_verifier(d.attend(cas[2]), "quête %d, « %s » : la suite, c'est lui parler" % [cas[0], cas[1]])
		var cle := "%s/%s" % [d.quete_en_cours()["id"], cas[3]]
		var dite := d.replique(cas[2])
		_verifier(dite != "" and d.cle_de_l_etape() != cle and str(joueur.histoire.valeur("passe:%s/%s" % [cle.get_slice("/", 0), cas[1]], "")) == "laissé",
			"quête %d, « %s » : laissée, et « %s » est faite (%s)" % [cas[0], cas[1], cas[3], d.cle_de_l_etape()])

	# La suite est sur place : partir laisse.
	for cas: Array in [[2, "point", "portes"], [8, "gnipa", "ombres"], [14, "longue_vue", "vorndrak"]]:
		_amener(d, cas[0], cas[1])
		if cas[1] == "point":
			var talents = root.get_node("Joueur").talents
			if talents == null or talents.points_restants() <= 0:
				root.get_node("Joueur").personnage.gagner_niveaux(3)
		var noeud := _facultative(d)
		_veiller(noeud, 1.0)
		var lieu: Array = d.etape_en_cours().get("lieu", [0, 0, 0])
		_aller(lieu[0] + 500.0, lieu[2])
		_veiller(noeud, 5.0)
		_verifier(_etape(d) == cas[1], "quête %d, « %s » : pas encore venu, elle attend (%s)" % [cas[0], cas[1], _etape(d)])
		_aller(lieu[0], lieu[2])
		_veiller(noeud, 2.0)
		_verifier(_etape(d) == cas[1], "quête %d, « %s » : sur place, elle attend" % [cas[0], cas[1]])
		_aller(lieu[0] + 500.0, lieu[2])
		_veiller(noeud, 1.0)
		_verifier(_etape(d) == cas[2], "quête %d, « %s » : reparti, elle est laissée (%s)" % [cas[0], cas[1], _etape(d)])
	await _ranger(d)
	joueur.free()


# --- Une partie enregistrée bloquée, puis rouverte -----------------------------------------------

func _parties_rouvertes() -> void:
	print("\n-- enregistrée bloquée, puis rouverte --")
	# Quête 6, une partie d'avant la réparation : l'ennemi est mort, sa ligne est perdue.
	var vrai := root.get_node("Joueur")
	var d := _derouler(vrai)
	d.tout_jouer = true
	d.preparer(6)
	d.finir_etape("eglise")
	vrai.histoire.noter("mort:pretre")
	var ecrite := JSON.stringify(vrai.vers_dictionnaire())
	await _ranger(d)
	vrai.charger_dictionnaire(JSON.parse_string(ecrite))
	d = _derouler(vrai)
	_verifier(_etape(d) == "messe", "quête 6, rouverte à l'étape bloquée (%s)" % _etape(d))
	var messe := Messe.new(Acte1b.lire())
	_scene.add_child(messe)
	_heros.global_position = Vector3(0.0, 0.0, 550.0)
	messe.suivre("messe", _heros)
	_verifier(_etape(d) == "registre", "quête 6 : elle repart (%s)" % _etape(d))
	messe.queue_free()
	await _ranger(d)

	# Quête 16, une partie d'avant #1835 : l'étape de l'esprit battu sans sa phrase ; le combat, lui,
	# ne s'enregistre pas, il recommence.
	var joueur = Joueur.new()
	d = _derouler(joueur)
	d.preparer(16)
	for id: String in ["dragon", "portail", "nuit_air", "nuit_eau"]:
		d.finir_etape(id)
	await _ranger(d)
	var rouvert = _rouvrir(joueur)
	joueur.free()
	d = _derouler(rouvert)
	_verifier(_etape(d) == "nuit_feu", "quête 16, rouverte à l'étape bloquée (%s)" % _etape(d))
	d.relancer()
	await _combattre(_lignes_du_combat())
	await _au_bout(d, "quête 16, le combat refait")
	await _ranger(d)
	rouvert.free()

	# Quête 16 en retard, le combat gagné, la partie fermée avant que l'histoire ne rattrape.
	joueur = Joueur.new()
	d = _derouler(joueur)
	d.preparer(16)
	for id: String in ["dragon", "portail"]:
		d.finir_etape(id)
	_noter("boss final", "étape FIN, posés : " + TOUS)
	await _ranger(d)
	rouvert = _rouvrir(joueur)
	joueur.free()
	d = _derouler(rouvert)
	_verifier(_etape(d) == "nuit_air", "quête 16, fermée juste après la victoire (%s)" % _etape(d))
	d.relancer()
	await _au_bout(d, "quête 16, rien à refaire")
	await _ranger(d)
	rouvert.free()
