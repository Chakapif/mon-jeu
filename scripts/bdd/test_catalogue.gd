extends SceneTree
## Script de test headless pour le catalogue (scripts/bdd/catalogue.gd).
## Lancer avec :
##   godot --headless --script res://scripts/bdd/test_catalogue.gd
## Doit afficher "TOUT EST VERT" et sortir avec le code 0. Toute régression
## du chargement ou des recherches fait échouer un test et sort avec le code 1.

var _nb_ok := 0
var _nb_total := 0


func _init() -> void:
	print("--- Test du catalogue (scripts/bdd) ---")

	_verifier("données du jeu sans faute %s" % [Catalogue.lister_erreurs()], Catalogue.lister_erreurs().is_empty())
	_tester_fautes()
	_tester_vrais_objets()
	# La suite porte sur le jeu d'essai (500 objets).
	Catalogue.chemin_objets = Catalogue.CHEMIN_OBJETS_ESSAI
	Catalogue.recharger()

	_verifier("objets d'essai charges", Catalogue.lister_objets().size() > 100)
	_verifier("100 sorts charges", Catalogue.lister_sorts().size() == 100)
	_verifier("50 pnjs d'essai charges",
		Catalogue.filtrer_pnjs(func(p): return p.essai).size() == 50)
	_verifier("200 dialogues charges", Catalogue.lister_dialogues().size() == 200)

	var objet := Catalogue.obtenir_objet("obj_0001")
	_verifier("obtenir_objet('obj_0001') trouve une entree", not objet.is_empty())
	_verifier("obtenir_objet('obj_0001') a le bon id", objet.get("id") == "obj_0001")
	_verifier("obtenir_objet('valeur') est bien un int", typeof(objet.get("valeur")) == TYPE_INT)

	var objet_absent := Catalogue.obtenir_objet("obj_9999")
	_verifier("obtenir_objet() sur id inconnu renvoie un dictionnaire vide", objet_absent.is_empty())

	var sort := Catalogue.obtenir_sort("sort_001")
	_verifier("obtenir_sort('sort_001') trouve une entree", not sort.is_empty())

	var pnj := Catalogue.obtenir_pnj("pnj_01")
	_verifier("obtenir_pnj('pnj_01') trouve une entree", not pnj.is_empty())
	_verifier("le gabarit pnj reference un dialogue existant",
		not Catalogue.obtenir_dialogue(pnj.get("dialogue_id", "")).is_empty())

	var squelette := Catalogue.obtenir_pnj("squelette_guerrier")
	_verifier("le squelette guerrier est un PNJ hostile, pas un essai",
		squelette.get("attitude") == "hostile" and squelette.get("famille") == "squelette" and not squelette.get("essai"))
	var vrais := Catalogue.filtrer_pnjs(func(p): return not p.essai)
	_verifier("chaque vrai PNJ a un modele qui existe",
		vrais.all(func(p): return ResourceLoader.exists(p.modele)))

	var armes := Catalogue.filtrer_objets(func(o): return o.type == "arme")
	_verifier("filtrer_objets('arme') ne renvoie que des armes",
		armes.size() > 0 and armes.all(func(o): return o.type == "arme"))

	var sorts_feu := Catalogue.filtrer_sorts(func(s): return s.ecole == "feu")
	_verifier("filtrer_sorts('feu') ne renvoie que des sorts de l'ecole feu",
		sorts_feu.size() > 0 and sorts_feu.all(func(s): return s.ecole == "feu"))

	# Intégrité croisée : chaque butin de chaque gabarit pointe vers un objet existant.
	var butin_valide := true
	for p in Catalogue.lister_pnjs():
		for objet_id in p.butin_table:
			if Catalogue.obtenir_objet(objet_id).is_empty():
				butin_valide = false
	_verifier("toutes les tables de butin pointent vers des objets existants", butin_valide)

	# Icones : un objet peut ne pas en avoir, mais une icone declaree doit exister.
	var icones_ko: Array = []
	for o in Catalogue.lister_objets():
		if o.icone != "" and not _icone_se_charge(o.icone) and not icones_ko.has(o.icone):
			icones_ko.append(o.icone)
	_verifier("chaque icone declaree par un objet se charge %s" % [icones_ko], icones_ko.is_empty())
	var capacites_ko: Array = []
	for c in Catalogue.lister_capacites():
		if c.has("icone") and not _icone_se_charge(c.icone):
			capacites_ko.append(c.icone)
	_verifier("chaque icone declaree par une capacite se charge %s" % [capacites_ko], capacites_ko.is_empty())

	# Interface et capacites n'ont pas de table : on controle le dossier entier.
	# La licence CC BY impose que chaque icone soit creditee.
	var credits := FileAccess.get_file_as_string("res://assets/icones/CREDITS.md")
	var fichiers_ko: Array = []
	for dossier in ["interface", "objets", "capacites"]:
		var fichiers := DirAccess.get_files_at("res://assets/icones/%s" % dossier)
		if fichiers.is_empty():
			fichiers_ko.append(dossier)
		for fichier in fichiers:
			if fichier.ends_with(".svg"):
				var relatif := "%s/%s" % [dossier, fichier]
				if not _icone_se_charge("res://assets/icones/" + relatif) or not credits.contains("`%s`" % relatif):
					fichiers_ko.append(relatif)
	_verifier("chaque icone du dossier se charge et est creditee %s" % [fichiers_ko], fichiers_ko.is_empty())

	_verifier("données d'essai sans faute %s" % [Catalogue.lister_erreurs().slice(0, 5)], Catalogue.lister_erreurs().is_empty())

	# recharger() doit redonner un catalogue identique (pas de fuite d'état).
	Catalogue.recharger()
	_verifier("recharger() conserve les objets d'essai", Catalogue.lister_objets().size() > 100)

	print("--- %d / %d tests passes ---" % [_nb_ok, _nb_total])
	if _nb_ok == _nb_total:
		print("TOUT EST VERT")
		quit(0)
	else:
		printerr("ECHEC : %d test(s) en echec" % (_nb_total - _nb_ok))
		quit(1)


const DOSSIER_FAUTES := "user://test_catalogue_fautes"


# Chaque faute est faite sur une copie des données.
func _tester_fautes() -> void:
	_avec_faute("capacites.json", "\"cout_mana\": 15,", "")
	_verifier("cout_mana effacé : les autres capacités restent, le message cite fichier, entrée et champ",
		Catalogue.lister_capacites().size() >= 3 and Catalogue.obtenir_capacite("dash").is_empty()
		and not Catalogue.obtenir_capacite("coup_rapide").is_empty()
		and _message_cite(["capacites.json", "dash", "cout_mana"]))

	_avec_faute("capacites.json", "\"cout_mana\": 15,", "\"cout_mana\": 15")
	_verifier("virgule oubliée : seule cette capacité manque",
		Catalogue.obtenir_capacite("dash").is_empty() and not Catalogue.obtenir_capacite("lancer_poignards").is_empty()
		and _message_cite(["capacites.json", "dash", "ligne"]))

	_avec_faute("capacites.json", "\"id\": \"dash\"", "\"id\": \"coup_rapide\"")
	_verifier("identifiant en double : signalé, le premier est gardé",
		Catalogue.obtenir_capacite("coup_rapide").nom == "Coup rapide" and _message_cite(["coup_rapide", "double"])
		and _message_cite(["classes.json", "dash", "absent"]))

	_avec_faute("objets.json", "\"valeur\": 400", "\"valeur\": \"quarante\", \"prix\": 1")
	_verifier("mauvais type et champ inconnu : signalés",
		Catalogue.obtenir_objet("epee").is_empty() and Catalogue.table_abimee("objets")
		and _message_cite(["objets.json", "epee", "valeur", "nombre entier"]) and _message_cite(["epee", "prix"]))

	_avec_faute("classes.json", "\"mana\": 1000,", "\"mana\": 1000")
	_verifier("classes.json abîmé : signalé", _message_cite(["classes.json"]))

	_avec_faute("niveaux.json", "\"niveau\": 3, ", "\"niveau\": 3 ")
	var perso := Personnage.new("Essai")
	perso.definir_niveau(4)
	_verifier("virgule oubliée dans niveaux.json : un niveau 4 reste au niveau 4",
		perso.obtenir_niveau() == 4 and _message_cite(["niveaux.json"]))

	Catalogue.dossier = ""
	Catalogue.recharger()


func _avec_faute(fichier: String, avant: String, apres: String) -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER_FAUTES)
	for nom in DirAccess.get_files_at("res://scripts/bdd/data"):
		if nom.ends_with(".json"):
			var texte := FileAccess.get_file_as_string("res://scripts/bdd/data/" + nom)
			if nom == fichier:
				if not texte.contains(avant):
					_verifier("la faute à introduire existe dans %s (%s)" % [fichier, avant], false)
				texte = texte.replace(avant, apres)
			var copie := FileAccess.open(DOSSIER_FAUTES.path_join(nom), FileAccess.WRITE)
			copie.store_string(texte)
			copie.close()
	Catalogue.dossier = DOSSIER_FAUTES
	Catalogue.recharger()


func _message_cite(mots: Array) -> bool:
	return Catalogue.lister_erreurs().any(
		func(message: String) -> bool: return mots.all(func(mot: String) -> bool: return message.contains(mot)))


func _tester_vrais_objets() -> void:
	var objets := Catalogue.lister_objets()
	_verifier("il y a de vrais objets", not objets.is_empty())
	var defauts: Array = []
	# Ceux des systèmes éteints aussi.
	var sortes := Catalogue._emplacements.map(func(e: Dictionary) -> String: return e.accepte)
	for o in objets:
		var complet: bool = _icone_se_charge(o.icone) and (o.valeur > 0 or "a_part" in o.tags) and not Catalogue.obtenir_rarete(o.rarete).is_empty()
		if o.modele != "":
			complet = complet and ResourceLoader.exists(o.modele) and load(o.modele) is PackedScene
		if o.emplacement != "":
			# Une tenue de style agit autrement que par des dégâts ou de l'armure, et un
			# outil tenu (la longue-vue) n'a justement aucun effet.
			var agit: bool = o.degats + o.armure + o.pv_max + o.mana_max > 0 or not Styles.bonus_de(o.id).is_empty()
			complet = complet and sortes.has(o.emplacement) and agit != (o.type == "outil")
		if not complet:
			defauts.append(o.id)
	_verifier("chaque vrai objet a icône, modèle, emplacement, effet et prix %s" % [defauts], defauts.is_empty())
	var chances := 0
	for r in Catalogue.lister_raretes():
		chances += int(r.chance)
	_verifier("les chances des raretés font 100 %", chances == 100)


func _icone_se_charge(chemin: String) -> bool:
	return ResourceLoader.exists(chemin) and load(chemin) is Texture2D


func _verifier(intitule: String, condition: bool) -> void:
	_nb_total += 1
	if condition:
		_nb_ok += 1
		print("  [OK] %s" % intitule)
	else:
		printerr("  [ECHEC] %s" % intitule)
