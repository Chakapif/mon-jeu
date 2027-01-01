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
## Une étape prise sur le chemin (« en_chemin ») ne se ferme que faite, ou impossible, sans un mot au
## joueur. Quelqu'un dit pourquoi y aller, et l'objectif ne dit qu'une chose à faire. La partie 2 joue chacune, les neuves aussi : le héros va partout, parle, prend les portes, attend vingt
## minutes, rouvre sa partie, perd ses affaires : elle attend toujours, et se fait encore.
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
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")

const QUETES := 19
## Ce qui laissait une étape sans la faire, avant le 31/12 : plus aucune fiche ne l'écrit.
const ANCIENNES_ISSUES := ["depasse", "porte", "loin_m", "parle", "laisse_apres_s", "dit_laisse", "nuit_dans_s", "laisser"]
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
	await _les_etapes_sur_le_chemin()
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
				faute = _se_ferme_sans_etre_faite(etape)
			# Un vrai choix (« choisir ») se dit en entier : payer, ou refuser.
			if faute == "" and etape["type"] != "choisir" and (" ou " in str(etape["journal"]) or " ou " in str(etape.get("ou", ""))):
				faute = "l'objectif dit deux choses : « %s » (%s)" % [etape["journal"], etape.get("ou", "")]
			if faute == "" and RegEx.create_from_string("\\([A-Z]\\)").search(str(etape["journal"])) != null:
				faute = "une touche écrite en dur : « %s » ; écrire {son_action}" % etape["journal"]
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
		return ""  # _se_ferme_sans_etre_faite()
	if str(etape["type"]) in ["parler", "porter", "quete"]:
		return ""
	if str(etape["type"]) == "aller" and not etape.has("trace") and (etape.has("lieu") or etape.has("carte")):
		return ""
	if etape.has("cible") or etape.has("quand") and not str(etape["quand"]).begins_with("carte_ouverte"):
		return ""
	return "" if fini_par != "" else "« fini_par » ne dit pas ce qui la finit"


# "" si une étape prise sur le chemin ne se ferme que faite, et garde toujours une issue.
func _se_ferme_sans_etre_faite(etape: Dictionary) -> String:
	if not etape.get("en_chemin") is Dictionary:
		return ""
	var regle: Dictionary = etape["en_chemin"]
	for cle: String in ANCIENNES_ISSUES:
		if regle.has(cle) or etape.has(cle):
			return "« %s » la fermerait sans qu'elle soit faite" % cle
	if not etape.has("trace") and not etape.has("cible") and not etape.has("fini_par"):
		return "ni « trace », ni « cible », ni « fini_par » : rien ne la finit"
	if not regle.get("dit", []).any(func(p: Dictionary) -> bool: return str(p["qui"]) != ""):
		return "personne ne dit pourquoi y aller"
	for cle: String in regle.get("besoin", {}):
		if Catalogue.obtenir_objet(cle).is_empty():
			return "« besoin » : objet inconnu, %s" % cle
	for cle: String in regle.get("demande", {}):
		if not cle in ["systeme", "lieu_vivant", "groupe"]:
			return "« demande » : « %s » inconnu" % cle
	return ""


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
		if "acte4" in str(etape["script"]) or "oeuf_et_dragon" in str(etape["script"]):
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
	_verifier(_etape(d) == "dragon", "entré au combat avant d'avoir monté son dragon : l'étape attend (%s)" % d.cle_de_l_etape())
	_noter("dragon allié", "monté en (12.0, 0.0, 5.0)")
	await _au_bout(d, "monté après le combat gagné")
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
	print("\n-- quête 14 : abattu avant son étape --")
	var joueur = Joueur.new()
	var d := _derouler(joueur)
	d.signaux = true
	d.preparer(14)
	_verifier(_etape(d) == "longue_vue", "l'étape d'avant (%s)" % _etape(d))
	d.sur_evenement("dragon_tue", "vorndrak")
	_verifier(_etape(d) == "longue_vue", "abattu avant la longue-vue : elle attend (%s)" % _etape(d))
	d.sur_trace("[longue_vue] visée ouverte en (62.0, 1.6, -100.0)")
	_verifier(_etape(d) == "livre", "puis il compte, rien n'est à refaire (%s)" % _etape(d))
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
	d.finir_etape("livre")
	var elle := _figurant("var id_pnj := \"pnj_enchanteresse\"\n", "pnj_amicaux", Vector3(70.0, 0.0, -14.4))
	_heros.global_position = Vector3(71.5, 0.0, -13.0)
	var depart := MelusinePart.new()
	_scene.add_child(depart)
	depart.commencer(d, d.etape_en_cours())
	_muette(depart, {"entre_phrases_s": 0.05, "pose_s": 0.05, "marche_s": 0.1})
	_verifier(await _jusqu_a(func() -> bool: return _numero(d) == 15), "quête 14, « ciel » : muette, elle finit (%s)" % d.cle_de_l_etape())
	elle.queue_free()

	d.preparer(12)
	d.finir_etape("pierres")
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


# --- Les étapes prises sur le chemin : faites, ou elles attendent -----------------------------------

func _etape_jouee(d: Deroulement, sans_demande := true) -> Node:
	var etape := d.etape_en_cours().duplicate(true)
	if sans_demande:
		etape["en_chemin"].erase("demande")  # rien de la vraie carte n'est ici
	var noeud: Node = (load(str(etape["script"])) as GDScript).new()
	_scene.add_child(noeud)
	_lances.append(noeud)
	noeud.commencer(d, etape)
	return noeud


func _amener(d: Deroulement, quete: String, voulue: String) -> void:
	d.preparer(quete)
	for garde in 30:
		if _etape(d) == voulue:
			return
		if d.etape_en_cours().get("type", "") == "choisir":
			d.choisir(str(d.etape_en_cours()["options"][0]["id"]))
		else:
			d.finir_etape(_etape(d))
	_verifier(false, "quête %s : l'étape « %s » existe" % [quete, voulue])


func _veiller(noeud: Node, secondes: float) -> void:
	for i in roundi(secondes / 0.5):
		if is_instance_valid(noeud):
			noeud._vivre(0.5)


func _aller(x: float, z: float) -> void:
	_heros.global_position = Vector3(x, 0.0, z)


# Un héros à qui tout reste à faire : ni loup, ni dragon, ni maison, des points à placer, le sac vide.
func _depouiller(joueur: Node) -> void:
	joueur.compagnon = {}
	joueur.dragon = {}
	root.get_node("Sauvegarde").compte.erase("maison")
	joueur.inventaire.charger_dictionnaire({})
	joueur.inventaire.pieces = 0


# Tout ce qui fermait une étape avant : la route, les portes, les gens, le temps.
func _tout_sauf_la_faire(d: Deroulement, fiche: Dictionary, noeud: Node) -> void:
	for autre: Dictionary in fiche["etapes"]:
		var lieu: Variant = autre.get("lieu")
		if lieu is Array:
			_aller(lieu[0], lieu[2])
			_veiller(noeud, 15.0)
	_aller(500.0, 500.0)
	_veiller(noeud, 1200.0)
	for monde: String in ["pont_des_sabres", "labyrinthe", "clairiere"]:
		PassageMonde.de(_heros).parti.emit(_heros, monde)
	for qui: String in ["pnj_villageoise", "pnj_marchand", "pnj_marchande_armes", "pnj_marchand_armures", "pnj_maitre_d_armes",
			"pnj_enchanteresse", "pnj_montreur"]:
		d.replique(qui)


func _les_etapes_sur_le_chemin() -> void:
	print("\n-- les étapes prises sur le chemin : faites, ou elles attendent --")
	root.get_node("Sauvegarde").carte = "essai"
	var joueur := root.get_node("Joueur")
	joueur.personnage.gagner_niveaux(5)
	var jouees := 0
	for fiche: Dictionary in Recit.quetes():
		for modele: Dictionary in Recit.etapes_jouees(fiche):
			if not modele.get("en_chemin") is Dictionary:
				continue
			jouees += 1
			var id := str(modele["id"])
			var la := "quête %s, « %s »" % [Recit.dite_de(fiche), id]
			var numero := "%d%s" % [fiche["numero"], fiche["suite"]]
			var d := _derouler(joueur)
			d.signaux = true
			_depouiller(joueur)
			_amener(d, numero, id)
			_depouiller(joueur)
			if str(modele["en_chemin"].get("deja", "")) == "talents" and joueur.talents.points_restants() <= 0:
				_verifier(false, "%s : il faut un point à placer pour cet essai" % la)
			_tout_sauf_la_faire(d, fiche, _etape_jouee(d))
			_verifier(_etape(d) == id, "%s : ni la route, ni les portes, ni les gens, ni vingt minutes ne la ferment (%s)" % [la, d.cle_de_l_etape()])
			# Fermée et rouverte au milieu.
			var ecrite := JSON.stringify(joueur.vers_dictionnaire())
			await _ranger(d)
			joueur.charger_dictionnaire(JSON.parse_string(ecrite))
			d = _derouler(joueur)
			d.signaux = true
			_verifier(_etape(d) == id, "%s : rouverte, la même (%s)" % [la, d.cle_de_l_etape()])
			# Ce qu'elle consomme, perdu : rendu sur place, une seule fois de suite.
			var besoin: Dictionary = modele["en_chemin"].get("besoin", {})
			var noeud := _etape_jouee(d)
			if not besoin.is_empty():
				_depouiller(joueur)
				_aller(modele["lieu"][0], modele["lieu"][2])
				_veiller(noeud, 2.0)
				_verifier(besoin.keys().all(func(c: String) -> bool: return joueur.inventaire.compter(c) == int(besoin[c])),
					"%s : tout perdu, c'est rendu sur place %s" % [la, besoin])
				_depouiller(joueur)
				_veiller(noeud, 10.0)
				_verifier(besoin.keys().all(func(c: String) -> bool: return joueur.inventaire.compter(c) == 0), "%s : pas une source sans fin" % la)
			# Faite, même en retard : la vraie ligne, ou le vrai signal.
			if modele.has("cible"):
				d.sur_evenement("ennemi_mort", str(modele["cible"]))
			elif modele.has("trace"):
				d.sur_trace(str(modele["exemple"]))
			else:
				d.finir_etape(id)  # son script : test_histoire_acte3
			_verifier(d.cle_de_l_etape() != "%s/%s" % [fiche["id"], id] and not joueur.histoire.sait("passe:%s/%s" % [fiche["id"], id]),
				"%s : faite en retard, elle compte (%s)" % [la, d.cle_de_l_etape()])
			await _ranger(d)
			# Ce qu'elle demande n'existe pas sur la carte : elle se ferme, et le dit.
			if modele["en_chemin"].has("demande"):
				d = _derouler(joueur)
				_depouiller(joueur)
				_amener(d, numero, id)
				_depouiller(joueur)
				var dites: Array[String] = []
				d.dit.connect(func(_qui: String, texte: String, _voix: String) -> void: dites.append(texte))
				noeud = _etape_jouee(d, false)
				var demande: Dictionary = modele["en_chemin"]["demande"]
				if demande.has("systeme"):
					Catalogue.forcer_systeme(str(demande["systeme"]), false)
				_veiller(noeud, 20.0)
				_verifier(_etape(d) == id, "%s : la carte se pose, elle attend" % la)
				dites.clear()
				_veiller(noeud, 20.0)
				if demande.has("systeme"):
					Catalogue.forcer_systeme(str(demande["systeme"]), true)
				var siennes: Array = (modele["en_chemin"].get("dit", []) + modele.get("phrases_fin", [])).map(func(p: Dictionary) -> String: return str(p["texte"]))
				_verifier(_etape(d) != id and str(joueur.histoire.valeur("passe:%s/%s" % [fiche["id"], id], "")) == "impossible"
					and dites.all(func(t: String) -> bool: return not t in siennes), "%s : impossible ici, elle se ferme sans un mot sur elle %s" % [la, dites])
				await _ranger(d)
	_verifier(jouees >= 20, "%d étapes jouées" % jouees)
	# Vraiment déjà faites : elles passent.
	var d := _derouler(joueur)
	for cas: Array in [["1", "loup", func() -> void: joueur.compagnon = {"nom": "loup", "couche": false}],
			["15", "oeuf", func() -> void: joueur.dragon = {"etape": "petit"}],
			["12", "maison", func() -> void: root.get_node("Sauvegarde").compte["maison"] = [{"piece": "sol", "place": [0, 0, 0]}, {"piece": "lit", "place": [0, 0, 1]}]]]:
		_depouiller(joueur)
		_amener(d, cas[0], cas[1])
		(cas[2] as Callable).call()
		_veiller(_etape_jouee(d), 1.0)
		_verifier(_etape(d) != cas[1] and str(joueur.histoire.valeur("passe:%s/%s" % [Recit.trouver(cas[0])["id"], cas[1]], "")) == "déjà",
			"quête %s, « %s » : vraiment déjà faite, elle passe" % [cas[0], cas[1]])
	_depouiller(joueur)
	await _ranger(d)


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
