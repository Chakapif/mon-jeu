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

	_verifier("500 objets charges", Catalogue.lister_objets().size() == 500)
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
	_verifier("obtenir_icone_par_nom() retrouve l'icone d'un objet",
		Catalogue.obtenir_icone_par_nom(objet.nom) == objet.icone)
	_verifier("obtenir_icone_par_nom() sur nom inconnu renvoie une chaine vide",
		Catalogue.obtenir_icone_par_nom("objet inexistant") == "")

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

	# recharger() doit redonner un catalogue identique (pas de fuite d'état).
	Catalogue.recharger()
	_verifier("recharger() conserve 500 objets", Catalogue.lister_objets().size() == 500)

	print("--- %d / %d tests passes ---" % [_nb_ok, _nb_total])
	if _nb_ok == _nb_total:
		print("TOUT EST VERT")
		quit(0)
	else:
		printerr("ECHEC : %d test(s) en echec" % (_nb_total - _nb_ok))
		quit(1)


func _icone_se_charge(chemin: String) -> bool:
	return ResourceLoader.exists(chemin) and load(chemin) is Texture2D


func _verifier(intitule: String, condition: bool) -> void:
	_nb_total += 1
	if condition:
		_nb_ok += 1
		print("  [OK] %s" % intitule)
	else:
		printerr("  [ECHEC] %s" % intitule)
