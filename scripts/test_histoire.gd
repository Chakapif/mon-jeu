extends SceneTree
## =============================================================================
## test_histoire.gd — L'histoire : les dix-huit quêtes, la mémoire, la sauvegarde, la mort
## =============================================================================
##   godot --headless --path . -s res://scripts/test_histoire.gd
## Sans scène : deroulement.gd reçoit les évènements à la main.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const Memoire := preload("res://scripts/histoire/memoire_du_monde.gd")
const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")

const MOTS_INTERDITS := ["prêt ?", "attention", "danger", "tu vas mourir", "mourras", "bravo", "!"]

var _nb_tests := 0
var _nb_echecs := 0
var _compte := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'histoire ===")
	Catalogue.choisir_reglages("essai")
	_tester_les_fiches()
	_tester_la_memoire()
	_tester_le_parcours()
	_tester_sans_commande()
	_tester_sans_debug()
	_tester_maelle_et_la_vague()
	_tester_les_boutons()
	_tester_ou_aller()
	_tester_aucun_cote_ecrit()
	_tester_la_mort()
	_tester_une_ancienne_partie()
	_tester_a_tester()
	_tester_les_cartes()
	_tester_la_relance()
	_tester_le_don_sous_condition()
	_tester_le_vieux_roi()
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _nouveau(joueur) -> Deroulement:
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return _compte
	d.tout_jouer = true  # l'ossature entière ; _tester_sans_commande() suit les pages « à venir »
	d.signaux = true  # comme en jeu : les morts et les lieux gagnés viennent des vrais signaux
	return d


func _tester_les_fiches() -> void:
	print("\n-- Les fiches --")
	Recit.oublier()
	var fiches := Recit.quetes()
	_verifier(fiches.size() == 19, "dix-neuf quêtes : dix-huit numéros, et la 10 bis (%d)" % fiches.size())
	var ordre: Array = fiches.map(func(f: Dictionary) -> String: return Recit.dite_de(f))
	_verifier(ordre.slice(9, 12) == ["10", "10 bis", "11"] and Recit.precedente(fiches[11]).get("id", "") == fiches[10]["id"],
		"la 10 bis se joue entre la 10 et la 11 : %s" % [ordre])
	for dite: String in ["10b", "10 bis"]:
		_verifier(Recit.trouver(dite).get("id", "") == "10b_les_sept_feux" and Recit.par_numero(10)["id"] == "10_les_dix_vagues", "« %s » la nomme, « 10 » reste les vagues du château" % dite)
	_verifier(range(1, 19).all(func(n: int) -> bool: return not Recit.par_numero(n).is_empty()), "numérotées de 1 à 18")
	var fautes := Recit.fautes()
	_verifier(fautes.is_empty(), "aucune faute dans les fiches %s" % [fautes])
	var textes: Array[String] = []
	for fiche: Dictionary in fiches:
		textes.append(str(fiche["passe"]))
		for etape: Dictionary in fiche["etapes"]:
			textes.append(str(etape["journal"]))
	var bavards := textes.filter(func(t: String) -> bool:
		return MOTS_INTERDITS.any(func(m: String) -> bool: return m in t.to_lower()))
	_verifier(bavards.is_empty(), "le journal n'annonce rien, ne met pas en garde %s" % [bavards])
	var soldat := false
	for fichier in DirAccess.get_files_at(Recit.DOSSIER):
		soldat = soldat or "soldat du futur" in FileAccess.get_file_as_string(Recit.DOSSIER.path_join(fichier)).to_lower()
	_verifier(not soldat, "le Soldat du futur n'apparaît nulle part")
	for n in [1, 2, 7, 11, 13, 14, 16, 17]:
		var fiche := Recit.par_numero(n)
		var branchee := false
		for e: Dictionary in fiche["etapes"]:
			var par_trace: bool = e.has("trace") and not str(e["trace"]).begins_with("\\[histoire\\]")
			branchee = branchee or e["type"] == "quete" or e.has("cible") or e.has("carte") or par_trace
		_verifier(branchee, "quête %d : branchée sur son combat" % n)


func _tester_la_memoire() -> void:
	print("\n-- La mémoire du monde --")
	var m := Memoire.new()
	m.noter("mort:roland")
	_verifier(not m.noter("mort:roland", false) and m.est_mort("roland"), "un mort ne revient pas")
	m.ressusciter("roland")
	_verifier(not m.est_mort("roland"), "sauf si l'histoire le dit")
	m.noter("choix:enfant", "emmene")
	_verifier(m.verifie({"choix:enfant": "emmene", "non:mort:roland": true, "sauve:enfant": false}), "conditions : égal, contraire, pas su")
	_verifier(not m.verifie({"choix:enfant": "laisse"}), "une autre valeur ne convient pas")
	var relue := Memoire.new()
	relue.charger_dictionnaire(JSON.parse_string(JSON.stringify(m.vers_dictionnaire())))
	_verifier(relue.faits == m.faits, "relue telle quelle")
	relue.charger_dictionnaire({"faits": "abîmé", "compteurs": {"x": "y"}})
	_verifier(relue.faits.is_empty() and relue.compteurs.is_empty(), "abîmée : oubliée, sans planter")


# Fait l'étape en cours comme le ferait le joueur.
# Ce qui finit [param quoi] dans le jeu : son vrai signal (ecoute_du_jeu.gd), sinon la ligne que
# le jeu écrit (son « exemple »), le temps que tout passe aux signaux.
func _signal_ou_ligne(d: Deroulement, quoi: Dictionary, i := 0) -> void:
	if quoi.has("quand"):
		var quand: Variant = quoi["quand"]
		var mots := str(quand[0] if quand is Array else quand).split(":", true, 1)
		d.sur_evenement(mots[0], mots[1] if mots.size() > 1 else "")
	elif quoi.has("cible"):
		d.sur_evenement("ennemi_mort", str(quoi["cible"][i % quoi["cible"].size()] if quoi["cible"] is Array else quoi["cible"]))
	else:
		if quoi.get("provoque", "") == "vague_seule":
			d.sur_trace("[vagues] vague 3 venue seule : 12 ennemis")
		d.sur_trace(str(quoi["exemple"]))


func _faire(d: Deroulement, etape: Dictionary) -> String:
	var joueur = d.joueur
	match etape["type"]:
		"aller":
			if etape.has("carte"):
				d.sur_position(Vector3.ZERO, str(etape["carte"]))
			elif etape.get("lieu") is Array:
				var l: Array = etape["lieu"]
				d.sur_position(Vector3(l[0], l[1], l[2]), "essai")
			else:
				_signal_ou_ligne(d, etape)
		"parler", "porter":
			if etape["type"] == "porter":
				joueur.inventaire.ramasser(str(etape["objet"]))
			return d.replique(Recit.pnj_de(str(etape["qui"])))
		"battre", "tenir", "attendre":
			for i in int(etape.get("quantite", 1)):
				_signal_ou_ligne(d, etape, i)
		"quete":
			joueur.quetes.passer(str(etape["quete"]))
			d.sur_quete_rendue(str(etape["quete"]))
		"choisir":
			var option: Dictionary = etape["options"][0]
			if option.has("exemple") or option.has("quand") or option.has("cible"):
				_signal_ou_ligne(d, option)
			else:
				d.choisir(str(option["id"]))
		"script":
			d.finir_etape(str(etape["id"]))
	return ""


# Les anciennes quêtes de Maëlle, déjà rendues : elles se taisent, et la quête 1 se joue quand même.
# La vague de la quête 2 ne compte que venue sur le château.
func _tester_maelle_et_la_vague() -> void:
	print("\n-- Maëlle ne parle que de l'histoire ; la vague venue sur le château --")
	var joueur = Joueur.new()
	for vieille: String in ["quete_premiers_os", "quete_squelettes", "quete_vagues"]:
		joueur.quetes.passer(vieille)
	var d := _nouveau(joueur)
	d.tout_jouer = false
	var notes: Array[String] = []
	d.note.connect(notes.append)
	d.faire_taire()
	d.avancer()
	_verifier(joueur.quetes.quete_du_donneur("pnj_villageoise") == "" and not joueur.quetes.donneur_attend("pnj_villageoise"),
		"Maëlle ne donne plus ses anciennes quêtes")
	d.replique("pnj_villageoise")
	d.finir_etape("souffle")  # sur la route : en_chemin.gd, essayé par test_histoire_quete1
	d.finir_etape("loup")
	_verifier(d.quete_en_cours().get("numero", 0) == 1 and d.etape_en_cours().get("id", "") == "os",
		"anciennes quêtes déjà rendues : la quête 1 continue, rien ne se finit seul")
	_verifier(d.replique("pnj_villageoise") == str(d.etape_en_cours()["journal"]), "lui reparler : elle redit où aller")
	d.sur_trace("[ennemi] mort : squelette_hache#1 (0, 0, 0), par dague")
	_verifier(d.compte_de_l_etape() == 0, "la ligne du journal ne compte plus : sans --debug, elle n'est pas écrite")
	d.sur_evenement("ennemi_mort", "squelette_hache")
	d.sur_evenement("ennemi_mort", "squelette_guerrier")
	d.sur_evenement("ennemi_mort", "loup")
	_verifier(d.etape_en_cours().get("id", "") == "os" and d.compte_de_l_etape() == 2, "deux squelettes couchés (et un loup) : pas encore")
	d.sur_evenement("ennemi_mort", "squelette_bretteur")
	d.appeler()
	_verifier(d.etape_en_cours().get("id", "") == "retour" and joueur.quetes.donneur_attend("pnj_villageoise"),
		"le troisième : Maëlle vient vers le héros (« %s »)" % d.etape_en_cours().get("journal", ""))
	d.replique("pnj_villageoise")
	d.appeler()
	_verifier(d.quete_en_cours().get("numero", 0) == 2 and d.etape_en_cours().get("id", "") == "route"
		and not joueur.quetes.donneur_attend("pnj_villageoise"),
		"elle a parlé, elle rentre : la quête 2 commence, « %s »" % d.etape_en_cours().get("journal", ""))
	for etape: String in ["route", "bombes", "point", "portes"]:
		d.finir_etape(etape)
	var vague: Dictionary = d.etape_en_cours()  # porte.gd appelle celle de la quête 2 : « provoque » s'essaie ici à la main
	vague["provoque"] = "vague_seule"
	d.sur_trace("[vagues] vague 1 finie en 30 s : 3 ennemis")
	_verifier(d.etape_en_cours().get("id", "") == "vague", "une vague d'essai qui finit ne compte pas")
	_verifier(notes.any(func(n: String) -> bool: return "pas venue sur le château" in n), "et le journal dit pourquoi")
	d.sur_trace("[vagues] vague 2 venue seule : 9 ennemis")
	_verifier(d.vague_venue() == 2, "la vague 2 vient sur le château")
	d.sur_trace("[vagues] vague 2 finie en 80 s : 9 ennemis")
	_verifier(d.etape_en_cours().get("id", "") == "os_des_morts", "repoussée : l'étape est faite, les morts sont devant la porte")
	vague.erase("provoque")
	joueur.free()


# Chaque étape dit où aller : son « lieu » [x, y, z] pour le repère de l'écran, et « ou »,
# l'endroit en clair, par un repère qu'on voit (« à la grande porte de la forteresse »).
# Aucun côté écrit : le seul côté affiché est celui que l'écran calcule depuis le héros.
func _tester_ou_aller() -> void:
	print("\n-- Chaque étape dit où aller --")
	var sans: Array[String] = []
	for fiche: Dictionary in Recit.quetes():
		for etape: Dictionary in Recit.etapes_jouees(fiche):
			# « vient » : le personnage vient au héros, le repère le suit, il n'a pas de lieu.
			var lieu_ou_vient: bool = etape.get("lieu") is Array and etape["lieu"].size() == 3 or etape.get("vient", false)
			if not lieu_ou_vient or str(etape.get("ou", "")) == "":
				sans.append("%d/%s" % [fiche["numero"], etape["id"]])
	_verifier(sans.is_empty(), "chaque étape des dix-huit a son lieu et son endroit : %s" % [sans])
	var attendues := ["à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest", "au nord", "au nord-est"]
	_verifier(EcranHistoire.DIRECTIONS == attendues,
		"l'écran compte le côté depuis le héros : angle 0 = +x = est, +90° = +z = sud (le nord est -z)")


## Un côté écrit n'est vrai que d'un endroit : « à l'est » depuis le départ devient faux
## au nord de la forteresse. Les phrases, objectifs, « ou », le journal, quetes.json, les
## paroles, la note « À tester », les fiches d'essai et les textes des scripts de l'histoire
## n'en ont aucun : un repère qu'on voit à la place. Les noms propres restent (« Le Nord
## s'endort »), le verbe « est » aussi : « est » seul n'est vu qu'avec « l' », un trait
## d'union (« nord-est ») ou une majuscule au milieu d'une phrase (« la tour Est »).
const NOMS_AVEC_UN_COTE := ["Le Nord s'endort", "le Nord dort", "Forteresse du Nord", "erres du Nord"]
const CLES_SANS_TEXTE := ["id", "trace", "exemple", "quand", "qui", "voix", "commande", "cle", "choix", "script", "scene",
	"modele", "noeud", "systeme", "f1", "etat", "fichier"]
const COTES_ECRITS := "(?i)\\b(nord|sud|ouest)\\b|\\bl['’]est\\b|\\b(nord|sud)-est\\b|(?-i:[^.!?«\\s]\\s+Est\\b)"


func _tester_aucun_cote_ecrit() -> void:
	print("\n-- Aucun côté écrit --")
	var cotes := RegEx.create_from_string(COTES_ECRITS)
	var textes: Array[Array] = []  # [d'où, texte]
	var data := "res://scripts/bdd/data/"
	var fichiers: Array[String] = [data + "essai/quetes.json", data + "a_tester.json"]
	for dossier: String in [Recit.DOSSIER, Recit.DOSSIER.path_join("acte1b"), Recit.DOSSIER.path_join("acte3")]:
		for nom: String in DirAccess.get_files_at(dossier):
			if nom.ends_with(".json"):
				fichiers.append(dossier.path_join(nom))
	fichiers.append_array(_fiches_d_essai(data + "fiches_essais"))
	for chemin: String in fichiers:
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		if chemin.ends_with("a_tester.json"):
			lu = [lu["listes"]["essai"], lu["listes"]["grand_siege"]]
		_relever_les_textes(lu, chemin.trim_prefix(data), textes)
	for chemin: String in _scripts_de_l_histoire("res://scripts/histoire"):
		var n := 0
		for ligne: String in FileAccess.get_file_as_string(chemin).split("\n"):
			n += 1
			var code := ligne.strip_edges()
			if code.begins_with("#") or code.begins_with("const DIRECTIONS"):
				continue  # const DIRECTIONS : le côté que l'écran calcule depuis le héros
			for morceau: RegExMatch in RegEx.create_from_string("\"([^\"\\\\]|\\\\.)*\"").search_all(code):
				textes.append(["%s:%d" % [chemin.get_file(), n], morceau.get_string()])
	var fautes: Array[String] = []
	for t: Array in textes:
		var vu := _cote_ecrit(str(t[1]), cotes)
		if vu != "":
			fautes.append("%s « %s » : « %s »" % [t[0], vu, str(t[1]).left(90)])
	print("        %d textes lus, %d avec un côté écrit" % [textes.size(), fautes.size()])
	for faute: String in fautes:
		print("        " + faute)
	_verifier(textes.size() > 500 and fautes.is_empty(), "aucun côté écrit dans les textes de l'histoire, la note « À tester » ni les fiches d'essai (%d lus) : %s" % [textes.size(), fautes])
	# Le garde lui-même : il voit un côté, et laisse le verbe et les noms propres.
	var garde := ["Va à la forteresse, à l'est.", "au nord-ouest", "Sa porte ouest d'abord.", "vers le Sud", "la colline du sud-est", "la tour Est"].all(
		func(x: String) -> bool: return _cote_ecrit(x, cotes) != "")
	var laisse := ["La forteresse est au bout du chemin.", "Est-ce loin ?", "C'est loin. Est-ce vrai ?", "« Est-ce là ? »",
		"Quête 18 : Le Nord s'endort, le lac", "La Forteresse du Nord"].all(
		func(x: String) -> bool: return _cote_ecrit(x, cotes) == "")
	_verifier(garde and laisse, "le garde voit « à l'est », « au nord-ouest », « porte ouest », et laisse le verbe « est » et « Le Nord s'endort »")


func _fiches_d_essai(dossier: String) -> Array[String]:
	var liste: Array[String] = []
	for nom: String in DirAccess.get_files_at(dossier):
		if nom.ends_with(".json"):
			liste.append(dossier.path_join(nom))
	for sous: String in DirAccess.get_directories_at(dossier):
		if sous != "jeanzantest":  # la carte du game designer : ses textes sont à lui
			liste.append_array(_fiches_d_essai(dossier.path_join(sous)))
	return liste


## Le côté écrit dans le texte, "" s'il n'y en a pas (les noms propres ôtés d'abord).
func _cote_ecrit(texte: String, cotes: RegEx) -> String:
	for nom: String in NOMS_AVEC_UN_COTE:
		texte = texte.replace(nom, "")
	var vu := cotes.search(texte)
	return vu.get_string() if vu != null else ""


func _relever_les_textes(x: Variant, ou: String, textes: Array[Array]) -> void:
	if x is Dictionary:
		for cle: String in x:
			if not cle.begins_with("_") and not cle in CLES_SANS_TEXTE:
				_relever_les_textes(x[cle], ou, textes)
	elif x is Array:
		for y: Variant in x:
			_relever_les_textes(y, ou, textes)
	elif x is String:
		textes.append([ou, x])


func _scripts_de_l_histoire(dossier: String) -> Array[String]:
	var liste: Array[String] = []
	for nom: String in DirAccess.get_files_at(dossier):
		if nom.ends_with(".gd"):
			liste.append(dossier.path_join(nom))
	for sous: String in DirAccess.get_directories_at(dossier):
		liste.append_array(_scripts_de_l_histoire(dossier.path_join(sous)))
	return liste


# Chacun des dix-huit boutons emmène le héros quelque part, ou ouvre la page « à venir ».
func _tester_les_boutons() -> void:
	print("\n-- Les dix-huit boutons --")
	var lieux := {}
	for lieu: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/emmene_moi.json"))["lieux"]:
		lieux[str(lieu["id"])] = true
		for nom: String in lieu.get("noms", []):
			lieux[nom] = true
	var commandes := JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/chat_lisible.json"))["commandes"] as Dictionary
	var nulle_part: Array[String] = []
	var pages: Array[String] = []
	for fiche: Dictionary in Recit.quetes():
		var essai: Dictionary = fiche.get("a_tester", {})
		var commande := str(essai.get("commande", ""))
		var mot := commande.trim_prefix("/").get_slice(" ", 0)
		# Ce qui remet son boss à neuf : une commande du jeu, « /lieu <lieu vivant> <étape> » s'il y en a une.
		for remise: String in essai.get("remettre", []):
			var mots := remise.trim_prefix("/").split(" ", false)
			var connue := commandes.has(mots[0])
			if connue and mots[0] == "lieu":
				var reglages: Variant = JSON.parse_string(FileAccess.get_file_as_string(
					"res://scripts/bdd/data/lieux_vivants/%s.json" % mots[1])) if mots.size() == 3 else null
				connue = reglages is Dictionary and reglages.get("etapes", {}).has(mots[2])
			if not connue:
				nulle_part.append("%d (remettre %s : ne remet rien à neuf)" % [fiche["numero"], remise])
		if fiche.get("a_venir", false):
			pages.append(str(fiche["numero"]))
		elif essai.get("lieu") is Array:
			pass
		elif commande.begins_with("/lieu "):
			if not lieux.has(commande.trim_prefix("/lieu ").get_slice(" ", 0)):
				nulle_part.append("%d (%s : ce lieu n'existe pas)" % [fiche["numero"], commande])
		elif commande == "" or not commandes.has(mot):
			if fiche["numero"] in [8, 9] and commande == "":
				print("        quête %d : son lieu vient de #1358 (histoire-acte2a)" % fiche["numero"])
			else:
				nulle_part.append("%d (%s)" % [fiche["numero"], commande if commande != "" else "aucune commande"])
	_verifier(nulle_part.is_empty(), "chaque bouton emmène le héros, ou ouvre sa page (%s) ; nulle part : %s" % [
		", ".join(pages), nulle_part])


# Les modules que debug.gd ne charge qu'avec --debug : ce qu'ils écrivent, un joueur ne l'a pas.
func _modules_de_debug() -> Array[String]:
	var source := FileAccess.get_file_as_string("res://scripts/debug.gd")
	var chemins := {}
	for trouve in RegEx.create_from_string("const (CHEMIN_\\w+) := \"(res://[^\"]+)\"").search_all(source):
		chemins[trouve.get_string(1)] = trouve.get_string(2)
	var charges: Array[String] = []
	for trouve in RegEx.create_from_string("_charger_module\\((CHEMIN_\\w+)").search_all(source):
		charges.append(str(chemins.get(trouve.get_string(1), "")))
	return charges


# Les catégories du journal qu'un script du jeu écrit vraiment, sans --debug : noter("vagues", …).
func _ecrites_par_le_jeu() -> Dictionary:
	var trouvees := {}
	var de_debug := _modules_de_debug()
	var lecteur := RegEx.create_from_string("noter\\(\\s*\"([^\"]+)\"\\s*(?:,\\s*(\"([^\"]*)\"|[^\\s\"])?)?")
	var textes := RegEx.create_from_string("\"([^\"\n]+)\"")
	var dossiers: Array[String] = ["res://scripts"]
	while not dossiers.is_empty():
		var dossier: String = dossiers.pop_back()
		for sous in DirAccess.get_directories_at(dossier):
			dossiers.append(dossier.path_join(sous))
		for fichier in DirAccess.get_files_at(dossier):
			if fichier.ends_with(".gd") and not fichier.begins_with("test_") and not dossier.path_join(fichier) in de_debug:
				for trouve in lecteur.search_all(FileAccess.get_file_as_string(dossier.path_join(fichier))):
					trouvees[trouve.get_string(1)] = true
					# Et son premier mot : « vagues|vague » ; « lieu|* » quand le message est composé ailleurs.
					var message := trouve.get_string(3)
					var mot := "*" if trouve.get_string(2).begins_with("\"") == false or message.begins_with("%") \
						else message.get_slice(" ", 0).get_slice(":", 0)
					trouvees[trouve.get_string(1) + "|" + mot] = true
				if "/histoire_" in dossier:  # ce que les lieux d'un acte notent en « [histoire] passage : … »
					for trouve in textes.search_all(FileAccess.get_file_as_string(dossier.path_join(fichier))):
						trouvees["passage : " + trouve.get_string(1)] = true
				elif "/histoire/" in dossier:  # un script d'acte l'écrit en entier : « passage : l'aube »
					for trouve in textes.search_all(FileAccess.get_file_as_string(dossier.path_join(fichier))):
						if trouve.get_string(1).begins_with("passage : "):
							trouvees[trouve.get_string(1)] = true
	return trouvees


# Ce que le jeu fait de lui-même pour finir [param quoi] (une étape ou une option), sans
# commande : "" si rien ne le peut.
func _ce_qui_finit(d: Deroulement, quoi: Dictionary, ecrites: Dictionary) -> String:
	if quoi.has("qui"):
		var pnj := Recit.pnj_de(str(quoi["qui"]))
		return "parler à %s" % pnj if pnj != "" and not Catalogue.obtenir_pnj(pnj).is_empty() \
			and not d.memoire().est_mort(str(quoi["qui"])) else ""
	if quoi.has("quand"):
		return "le signal %s" % [quoi["quand"]]
	if quoi.has("cible"):
		return "" if d.sans_emetteur(quoi) else "abattre %s" % [quoi["cible"]]
	if quoi.has("trace"):
		for une in str(quoi["trace"]).split("|"):
			if ecrites.has(une.trim_prefix("\\[histoire\\] ")):
				return "un lieu de l'acte note « %s »" % une
		# Écrite avec des nombres (« passage : vague %d sur %d tenue ») : la ligne remplie doit convenir.
		var motif := RegEx.create_from_string(str(quoi["trace"]))
		for ligne: String in ecrites:
			if ligne.begins_with("passage : ") and ligne.contains("%d") \
					and motif.search("[histoire] " + ligne.replace("%d", "1").replace("%s", "x")) != null:
				return "un lieu de l'acte note « %s »" % ligne
		var categorie := str(quoi["trace"]).trim_prefix("\\[").get_slice("\\]", 0)
		return "la ligne « %s »" % quoi["exemple"] if not d.sans_emetteur(quoi) and ecrites.has(categorie) else ""
	return ""


# Les dix-huit à la suite, chaque étape finie seulement par ce que le jeu fait sans commande :
# parler à un PNJ qui existe, une quête rendue, une carte ouverte, une ligne qu'un script du jeu
# écrit, une cible qui existe, ou le repère de secours. Rouge pour toute étape que rien ne finit.
func _tester_sans_commande() -> void:
	print("\n-- Les dix-huit, sans aucune commande --")
	var ecrites := _ecrites_par_le_jeu()
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.tout_jouer = false
	var secours: Array[String] = []
	var pages: Array[String] = []
	var bloquees: Array[String] = []
	var ouvertes: Array = []
	d.quete_a_venir.connect(func(f: Dictionary) -> void: ouvertes.append(Recit.dite_de(f)))
	d.avancer()
	for voulue: Dictionary in Recit.quetes():
		var numero := Recit.dite_de(voulue)
		if voulue.get("a_venir", false):
			if not joueur.histoire.sait("fait:" + str(voulue["id"])) or not numero in ouvertes:
				bloquees.append("la page de la quête %s n'est pas passée" % numero)
				break
			pages.append(numero)
			continue
		var fiche := d.quete_en_cours()
		if fiche.get("id", "") != voulue["id"]:
			bloquees.append("quête %s ne commence pas" % numero)
			break
		for n in Recit.etapes_jouees(fiche).size():
			var etape := d.etape_en_cours()
			var la := "%s/%s" % [numero, etape["id"]]
			var comment := ""
			if not d.secours(etape).is_empty():
				comment = "secours"
				secours.append(la)
				d.secours_atteint(str(d.secours(etape)[0]["option"]))
			else:
				match str(etape["type"]):
					"quete":
						if not Catalogue.obtenir_quete(str(etape["quete"])).is_empty():
							comment = "quête rendue"
							joueur.quetes.passer(str(etape["quete"]))
							d.sur_quete_rendue(str(etape["quete"]))
					"script":
						if ResourceLoader.exists(str(etape["script"])):
							comment = "son script"
							d.finir_etape(str(etape["id"]))
					"aller":
						if etape.has("carte") and Cartes.CARTES.has(str(etape["carte"])):
							comment = "carte ouverte"
							d.sur_position(Vector3.ZERO, str(etape["carte"]))
						elif etape.get("lieu") is Array:
							comment = "lieu atteint"
							_faire(d, etape)
						else:
							comment = _ce_qui_finit(d, etape, ecrites)
							if comment != "":
								_signal_ou_ligne(d, etape)
					"choisir":
						var option: Dictionary = etape["options"][0]
						comment = _ce_qui_finit(d, option, ecrites)
						if comment != "" and option.has("qui"):
							d.replique(Recit.pnj_de(str(option["qui"])))
						elif comment != "":
							_signal_ou_ligne(d, option)
					_:
						comment = _ce_qui_finit(d, etape, ecrites)
						if comment != "":
							_faire(d, etape)
			if comment == "" or d.etape_en_cours() == etape and d.quete_en_cours().get("id", "") == voulue["id"]:
				bloquees.append("%s (%s)" % [la, "rien ne la finit" if comment == "" else comment + " ne la finit pas"])
				break
		if not bloquees.is_empty():
			break
	_verifier(bloquees.is_empty() and d.quete_en_cours().is_empty(),
		"les dix-huit se jouent sans commande ; bloquée : %s" % [bloquees])
	_verifier(secours.is_empty(), "aucune étape ne se passe en marchant sur une colonne de lumière %s" % [secours])
	print("        pages « à venir » (%d) : %s" % [pages.size(), ", ".join(pages)])
	_verifier(pages.is_empty(), "les dix-huit quêtes se jouent, plus aucune page « à venir » %s" % [pages])
	joueur.free()


# Le garde : une étape qui attend encore une ligne du journal (ni « quand » ni « cible ») doit
# l'attendre d'un code chargé sans option. Ce que seuls les modules de --debug écrivent
# (debug_ennemis.gd : « [ennemi] mort », debug_combat.gd…) bloquerait un joueur.
func _tester_sans_debug() -> void:
	print("\n-- Aucune étape n'attend une ligne de --debug --")
	var ecrites := _ecrites_par_le_jeu()
	var de_debug: Array[String] = []
	var encore: Array[String] = []
	for fiche: Dictionary in Recit.quetes():
		for etape: Dictionary in fiche["etapes"]:
			for quoi: Dictionary in [etape] + etape.get("options", []):
				if not quoi.has("trace") or quoi.has("quand") or quoi.has("cible") or quoi.has("qui"):  # « qui » : lui parler suffit
					continue
				var la := "%d/%s" % [fiche["numero"], etape["id"]]
				encore.append(la)
				var ecrite := false
				for une in str(quoi["trace"]).split("|"):
					une = une.trim_prefix("^")
					var categorie := une.trim_prefix("\\[").get_slice("\\]", 0)
					var mot := une.get_slice("\\] ", 1).get_slice(" ", 0).get_slice(":", 0)
					var par_mot := mot == "" or not RegEx.create_from_string("^[\\wàâçéèêëîïôûùüÿœ']+$").search(mot) \
						or ecrites.has(categorie + "|*") or ecrites.has(categorie + "|" + mot)
					ecrite = ecrite or ecrites.has(categorie) and par_mot or ecrites.has(une.trim_prefix("\\[histoire\\] "))
				if not ecrite:
					de_debug.append("%s (%s)" % [la, quoi["trace"]])
	_verifier(de_debug.is_empty(), "chaque ligne encore attendue est écrite sans --debug ; sinon : %s" % [de_debug])
	print("        encore au journal, le temps de passer aux signaux (%d) : %s" % [encore.size(), ", ".join(encore)])


# Sauvé puis relu, comme le fait sauvegarde.gd (JSON, nombres en flottants).
func _recharger(joueur):
	var relu := Joueur.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	joueur.free()
	return relu


func _tester_le_parcours() -> void:
	print("\n-- Les dix-huit, d'un bout à l'autre --")
	_compte = {}
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	var notes: Array[String] = []
	d.note.connect(notes.append)
	d.avancer()
	_verifier(d.quete_en_cours().get("numero", 0) == 1, "la première quête commence seule")
	_verifier(d.reprises("pnj_marchande_armes").is_empty(), "Gaspard vivant : Isaure ne fait que son métier")
	var pas_bloque := true
	for voulue: Dictionary in Recit.quetes():
		var numero := Recit.dite_de(voulue)
		var fiche := d.quete_en_cours()
		if fiche.get("id", "") != voulue["id"]:
			_verifier(false, "quête %s en cours (%s)" % [numero, fiche.get("id", "aucune")])
			pas_bloque = false
			break
		var milieu := int(fiche["etapes"].size() / 2.0)
		for n in Recit.etapes_jouees(fiche).size():
			if n == milieu:  # au milieu : sauver, recharger
				var avant := [d.numero_etape(), d.lignes_du_journal()]
				joueur = _recharger(joueur)
				d = _nouveau(joueur)
				d.note.connect(notes.append)
				d.avancer()
				var apres := [d.numero_etape(), d.lignes_du_journal()]
				if avant != apres:
					_verifier(false, "quête %s : rechargée au milieu, la même étape %s / %s" % [numero, avant, apres])
					pas_bloque = false
			var etape := d.etape_en_cours()
			var dite := _faire(d, etape)
			if numero == "1" and n == 0:
				_verifier("Lève-toi. Celui d'avant est resté couché." in dite, "Maëlle : « %s »" % dite)
			if d.quete_en_cours().get("id", "") == voulue["id"] and d.etape_en_cours() == etape:
				_verifier(false, "quête %s : l'étape « %s » ne finit pas" % [numero, etape["id"]])
				pas_bloque = false
				break
		if not pas_bloque:
			break
		_verifier(d.situation(fiche) == "finie" and joueur.histoire.sait("fait:" + fiche["id"]),
			"quête %s finie : %s" % [numero, fiche["titre"]])
	_verifier(pas_bloque and d.quete_en_cours().is_empty(), "l'histoire va jusqu'au bout")
	var commencees := notes.filter(func(n: String) -> bool: return " commencée : " in n).size()
	var finies := notes.filter(func(n: String) -> bool: return " finie : " in n).size()
	var etapes := notes.filter(func(n: String) -> bool: return n.begins_with("étape ")).size()
	var dites := notes.filter(func(n: String) -> bool: return n.begins_with("dit : ")).size()
	var choix := notes.filter(func(n: String) -> bool: return n.begins_with("choix ")).size()
	var pieces := notes.filter(func(n: String) -> bool: return n.begins_with("pièce ")).size()
	var nb_etapes := 0
	var nb_choix := 0
	for fiche: Dictionary in Recit.quetes():
		nb_etapes += Recit.etapes_jouees(fiche).size()
		nb_choix += fiche["etapes"].filter(func(e: Dictionary) -> bool: return e["type"] == "choisir").size()
	_verifier(commencees == 19 and finies == 19 and etapes == nb_etapes and dites > 10 and choix == nb_choix and pieces >= 5,
		"tout est au journal : %d commencées, %d finies, %d étapes sur %d, %d phrases, %d choix sur %d, %d pièces" % [
			commencees, finies, etapes, nb_etapes, dites, choix, nb_choix, pieces])
	var memoire = joueur.histoire
	_verifier(memoire.est_mort("roland") and memoire.est_mort("gaspard") and memoire.est_mort("maelle"),
		"Roland, Gaspard et Maëlle sont morts")
	_verifier(d.replique("pnj_maitre_d_armes") == "" and not d.attend("pnj_maitre_d_armes"), "un mort ne parle plus")
	_verifier(",".join(d.reprises("pnj_marchande_armes")) == "gaspard" and ",".join(d.reprises("pnj_marchand_armures")) == "roland",
		"Isaure reprend le métier de Gaspard, Thibault celui de Roland")
	_verifier(d.reprises("pnj_maitre_d_armes").is_empty(), "un mort ne reprend rien")
	_verifier(memoire.sait("choix:enfant") and memoire.sait("choix:dernier_nom"), "les choix sont retenus")
	_verifier(Compte.sait(_compte, "fin_vue") and not memoire.faits.has("compte:fin_vue"),
		"« compte:fin_vue » va au compte : il survit au héros")
	var e := _nouveau(Joueur.new())
	_verifier(e.verifie({"compte:fin_vue": true}) and not e.verifie({"non:compte:fin_vue": true}),
		"un héros neuf le lit dans ses conditions")
	e.joueur.free()
	var essai_compte := {}
	_compte = essai_compte
	var f := _nouveau(Joueur.new())
	f.preparer(18)
	_verifier(essai_compte.is_empty(), "un essai n'écrit rien au compte")
	f.joueur.free()
	_compte = {}
	_verifier(Recit.a_l_ouverture() is Array, "a_l_ouverture.json se lit")
	var journal := d.lignes_du_journal()
	_verifier(journal.size() == 19 and journal.all(func(l: Dictionary) -> bool: return l["etat"] == "terminée"),
		"le journal garde le passé des dix-neuf")
	joueur.free()


func _tester_la_mort() -> void:
	print("\n-- Mourir au milieu --")
	_compte = {}
	var joueur = Joueur.new()
	joueur.personnage.definir_nom("Le Veilleur")
	var d := _nouveau(joueur)
	d.preparer(5)
	d.finir_etape(str(d.etape_en_cours()["id"]))
	_verifier(d.quete_en_cours()["numero"] == 5 and d.numero_etape() == 1, "au milieu de la quête 5")
	Compte.retenir(_compte, joueur, 1)
	joueur.free()
	_verifier(Compte.mur(_compte).size() == 1 and Compte.mur(_compte)[0]["quete"] == 5, "son nom est gravé sur le mur, dans le compte")
	var neuf = Joueur.new()  # la partie neuve de sauvegarde.gd
	neuf = _recharger(neuf)
	var e := _nouveau(neuf)
	e.avancer()
	_verifier(neuf.histoire.faits.get("fait:01_trois_tas_d_os") == null and e.quete_en_cours()["numero"] == 1,
		"le héros suivant repart de la première quête, sans la mémoire de l'autre")
	var dite := e.replique("pnj_villageoise")
	_verifier("Le Veilleur est resté couché" in dite, "Maëlle dit le nom du précédent : « %s »" % dite)
	var compte_relu: Dictionary = JSON.parse_string(JSON.stringify(_compte))
	_verifier(Compte.precedent(compte_relu) == "Le Veilleur", "le mur se relit")
	neuf.free()


func _tester_une_ancienne_partie() -> void:
	print("\n-- Une partie d'aujourd'hui --")
	_compte = {}
	var ancien := Joueur.new()
	ancien.quetes.passer("quete_squelettes")
	ancien.personnage.gagner_niveaux(4)
	var donnees: Dictionary = JSON.parse_string(JSON.stringify(ancien.vers_dictionnaire()))
	_verifier(not donnees.has("histoire"), "sans histoire, rien n'est écrit en plus")
	var avant := JSON.stringify(donnees, "", true)
	ancien.free()
	var joueur = Joueur.new()
	joueur.charger_dictionnaire(donnees.duplicate(true))
	_verifier(JSON.stringify(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())), "", true) == avant,
		"elle s'ouvre et se réécrit sans rien perdre")
	var d := _nouveau(joueur)
	d.avancer()
	d.replique("pnj_villageoise")
	_verifier(d.quete_en_cours()["numero"] == 1 and d.etape_en_cours().get("id", "") == "souffle",
		"la vieille quête de Maëlle déjà rendue ne compte pas : la quête 1 se joue")
	_verifier(joueur.quetes.situation("quete_squelettes") == "terminee" and joueur.personnage.obtenir_niveau() == 5,
		"ses quêtes et son niveau sont intacts")
	joueur.free()


func _tester_a_tester() -> void:
	print("\n-- À tester --")
	var lignes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/a_tester.json"))["listes"]["essai"]["lignes"]
	for voulue: Dictionary in Recit.quetes():
		var numero := "%d%s" % [voulue["numero"], voulue["suite"]]  # « 10b » : ce que tape son bouton
		var joueur = Joueur.new()
		var d := _nouveau(joueur)
		var fiche := d.preparer(numero)
		var ok: bool = d.quete_en_cours().get("id", "") == voulue["id"] \
			and d.etape_en_cours().get("id", "") == Recit.etapes_jouees(voulue)[0].get("id", "") \
			and joueur.personnage.obtenir_niveau() == int(fiche.get("niveau", 1))
		for avant: Dictionary in Recit.quetes():
			ok = ok and joueur.histoire.sait("fait:" + avant["id"]) == (avant["rang"] < voulue["rang"])
		var ligne: Array = lignes.filter(func(l: Dictionary) -> bool: return l.get("commande", "") == "/histoire %s" % numero)
		if fiche.get("a_venir", false):
			_verifier(ok and ligne.is_empty(), "quête %s : à venir, pas de bouton dans la liste" % numero)
			joueur.free()
			continue
		_verifier(ok and ligne.size() == 1, "quête %s : son bouton mène à son début, niveau %d, mémoire d'avant" % [numero, fiche.get("niveau", 1)])
		joueur.free()
	var fort = Joueur.new()
	var essai := _nouveau(fort)
	fort.personnage.gagner_niveaux(59)
	essai.preparer(1)
	_verifier(fort.personnage.obtenir_niveau() == 60, "un héros plus haut que la quête garde son niveau")
	fort.free()


func _tester_les_cartes() -> void:
	print("\n-- Où elle vit --")
	for reglages: String in ["essai", "essai+mondes/grand_siege"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(Catalogue.systeme_actif("histoire"), "allumée : %s" % reglages)
	for reglages: String in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(not Catalogue.systeme_actif("histoire"), "éteinte : %s" % (reglages if reglages != "" else "carte de jeu"))
	Catalogue.choisir_reglages("essai")


func _tester_le_don_sous_condition() -> void:
	print("\n-- Un « donne » avec un « si » --")
	var dossier := "user://test_histoire_donne"
	DirAccess.make_dir_recursive_absolute(dossier)
	var pieces: Array = Catalogue.lister_equipements().slice(0, 2).map(func(o: Dictionary) -> String: return str(o["id"]))
	var fiche := {"titre": "La lame", "lieu": "ici", "niveau": 1, "passe": "Fait.",
		"etapes": [{"id": "anneau", "type": "script", "script": "res://scripts/histoire/recit.gd", "journal": "L'anneau."}],
		"donne": [{"objet": pieces[0], "rarete": "rare", "si": {"fait:anneau_rapporte": true}}, {"objet": pieces[1], "rarete": Butin.RARETE_COMMUNE}]}
	var ecrit := FileAccess.open(dossier.path_join("01_lame.json"), FileAccess.WRITE)
	ecrit.store_string(JSON.stringify(fiche))
	ecrit.close()
	Recit.oublier()
	_verifier(Recit.fautes(dossier).is_empty(), "la fiche est bonne : %s" % [Recit.fautes(dossier)])
	for rapporte: bool in [false, true]:
		var joueur = Joueur.new()
		if rapporte:
			joueur.histoire.noter("fait:anneau_rapporte")
		var d := _nouveau(joueur)
		d.dossier = dossier
		var notes: Array[String] = []
		d.note.connect(notes.append)
		d.avancer()
		d.finir_etape("anneau")
		var lame: bool = joueur.inventaire.compter(Butin.cle(pieces[0], "rare")) > 0
		var autre: bool = joueur.inventaire.compter(Butin.cle(pieces[1], Butin.RARETE_COMMUNE)) > 0
		_verifier(lame == rapporte and autre, "anneau %s : la lame %s, l'autre pièce donnée" % [
			"rapporté" if rapporte else "pas rapporté", "donnée" if lame else "gardée"])
		_verifier(rapporte or notes.any(func(n: String) -> bool: return n.begins_with("pièce non donnée")), "au journal")
		joueur.free()
	DirAccess.remove_absolute(dossier.path_join("01_lame.json"))
	Recit.oublier()


func _tester_la_relance() -> void:
	print("\n-- Une étape « script » à l'ouverture d'une carte --")
	var dossier := "user://test_histoire_relance"
	DirAccess.make_dir_recursive_absolute(dossier)
	var fiche := {"titre": "Essai", "lieu": "ici", "niveau": 1, "passe": "Fait.", "etapes": [
		{"id": "a_lui", "type": "script", "script": "res://scripts/histoire/recit.gd", "journal": "Un script."}]}
	var ecrit := FileAccess.open(dossier.path_join("01_essai.json"), FileAccess.WRITE)
	ecrit.store_string(JSON.stringify(fiche))
	ecrit.close()
	Recit.oublier()
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.dossier = dossier
	var demandes: Array = []
	d.script_demande.connect(func(etape: Dictionary) -> void: demandes.append(etape["id"]))
	d.avancer()
	_verifier(demandes == ["a_lui"] and Recit.fautes(dossier).is_empty(), "le script est demandé quand l'étape commence")
	joueur = _recharger(joueur)
	d = _nouveau(joueur)
	d.dossier = dossier
	d.script_demande.connect(func(etape: Dictionary) -> void: demandes.append(etape["id"]))
	d.avancer()
	d.relancer()
	_verifier(demandes == ["a_lui", "a_lui"] and d.cle_de_l_etape() == "01_essai/a_lui",
		"rechargée : la carte qui s'ouvre le redemande")
	var dites: Array = []
	d.dit.connect(func(qui: String, texte: String, _voix: String) -> void: dites.append([qui, texte]))
	d.dire("Pas encore.", "maelle")
	d.dire([{"qui": "roland", "texte": "Lève ta garde.", "voix": ""}, {"qui": "", "texte": "Rien.", "voix": "", "si": {"mort:roland": true}}])
	_verifier(dites == [["maelle", "Pas encore."], ["roland", "Lève ta garde."]], "un script dit ses phrases : %s" % [dites])
	d.finir_etape("a_lui")
	d.relancer()
	_verifier(demandes.size() == 2 and d.quete_en_cours().is_empty(), "l'étape finie, il n'est plus demandé")
	joueur.free()
	DirAccess.remove_absolute(dossier.path_join("01_essai.json"))
	Recit.oublier()


## Le vieux roi, Aldebrand (clé « osric ») : un seul nom, écrit une fois (personnages.json). Il parle
## à la quête 9, pas avant ; lui parler donne toujours une réponse. À partir de la 11, il ne parle plus de Roland.
func _tester_le_vieux_roi() -> void:
	print("\n-- Le vieux roi --")
	var osric: Dictionary = Recit.personnages().get("osric", {})
	_verifier(str(osric.get("nom", "")) == "Aldebrand", "son nom, dans une seule donnée : %s" % osric.get("nom", "?"))
	var dit := {}  # numéro -> ce qu'il dit, ou ce qu'on dit de lui
	for fiche: Dictionary in Recit.quetes():
		var a_dire: Array = fiche.get("phrases", []).duplicate()
		for etape: Dictionary in fiche["etapes"]:
			a_dire.append_array(etape.get("phrases", []) + etape.get("phrases_fin", []))
			for liste: Variant in etape.get("reglages", {}).values():
				if liste is Array:
					a_dire.append_array(liste.filter(func(x: Variant) -> bool: return x is Dictionary and x.has("texte")))
		for phrase: Dictionary in a_dire:
			var texte := str(phrase["texte"])
			if phrase.get("qui", "") == "osric" or "le roi" in texte.to_lower() and not "sans couronne" in texte:
				dit.get_or_add(int(fiche["numero"]), []).append("%s : %s" % [phrase.get("qui", ""), texte])
	print("        %s" % [dit])
	var parle_avant := false
	for numero: int in dit:
		if numero < 9:
			parle_avant = parle_avant or (dit[numero] as Array).any(func(l: String) -> bool: return l.begins_with("osric :"))
	_verifier([2, 9, 10, 11, 12, 18].all(func(n: int) -> bool: return dit.has(n)) and not parle_avant,
		"on parle de lui aux quêtes 2, 9, 10, 11, 12 et 18 ; dans une scène, lui ne dit rien avant la 9")
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	var assis := ""
	for n: int in [1, 5, 8, 10]:
		d.preparer(n)
		assis = d.replique("osric")
		_verifier(assis == "Roland tient ces murs mieux que moi. Va, il t'attend.", "quête %d, il répond : « %s »" % [n, assis])
	d.preparer(11)
	var pendant := d.replique("osric")
	_verifier(pendant != "" and not "Roland" in pendant, "quête 11, il ne parle plus de Roland : « %s »" % pendant)
	d.preparer(12)
	var debout := d.replique("osric")
	_verifier(debout != assis and debout != "", "après la 11 : « %s »" % debout)
	# Le cavalier de la quête 10 : son signe dans une seule donnée, dit une fois, au départ.
	var cavalier: Dictionary = Recit.personnages().get("cavalier", {})
	var ou_dit: Array[String] = []
	for fiche: Dictionary in Recit.quetes():
		if "{signe_du_cavalier}" in JSON.stringify(fiche):
			ou_dit.append(str(fiche["numero"]))
	var phrase := d._remplir("Roland fait partir un cavalier, {signe_du_cavalier}.")
	_verifier(str(cavalier.get("signe", "")) != "" and ou_dit == ["10"] and str(cavalier.get("signe_dit", "")) in phrase
		and not "{" in phrase, "le cavalier : son signe « %s » écrit une fois, dit au départ seulement (quête %s)" % [cavalier.get("signe", ""), ou_dit])
	joueur.free()
