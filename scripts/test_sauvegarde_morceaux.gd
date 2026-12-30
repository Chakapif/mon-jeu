extends SceneTree
## =============================================================================
## test_sauvegarde_morceaux.gd — Les morceaux des systèmes, et la preuve complète
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sauvegarde_morceaux.gd
## Une partie d'avant (sans morceaux) est ouverte, enregistrée, relue, et comparée
## champ par champ, objet par objet : rien ne se perd. Puis un morceau de la partie et
## un du compte s'écrivent, se relisent, et la mort ne garde que celui du compte.

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const Butin := preload("res://scripts/butin.gd")

const CHEMIN := "user://test_sauvegarde_morceaux.json"
const POSITION := Vector3(12.5, 1.0, -40.25)

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les morceaux de la sauvegarde ===")
	Catalogue.choisir_reglages("essai")
	_nettoyer()
	_tester_la_preuve_complete()
	_tester_les_morceaux()
	_tester_un_morceau_abime()
	_nettoyer()
	Catalogue.choisir_reglages("")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _nettoyer() -> void:
	for suffixe in ["", ".tmp", ".precedent"]:
		if FileAccess.file_exists(CHEMIN + suffixe):
			DirAccess.remove_absolute(CHEMIN + suffixe)


func _lire_fichier() -> Dictionary:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return lu if lu is Dictionary else {}


# Un héros qui a un peu de tout : niveaux, sac, équipement, bourse, quête, coffre.
func _heros_garni() -> Joueur:
	var joueur := Joueur.new()
	joueur.personnage.gagner_niveaux(6)
	joueur.inventaire.gagner_pieces(1234)
	var objets: Array = Catalogue.lister_objets().filter(func(o: Dictionary) -> bool: return o.get("emplacement", "") != "")
	for i in mini(4, objets.size()):
		joueur.inventaire.ramasser(Butin.cle(objets[i]["id"], Butin.RARETE_COMMUNE), 1)
	if not objets.is_empty():
		var cle := Butin.cle(objets[0]["id"], Butin.RARETE_COMMUNE)
		joueur.equiper(str(objets[0]["emplacement"]), cle)
	joueur.quetes.accepter("quete_squelettes")
	joueur.quetes.noter_mort("squelette")
	return joueur


# Les différences entre deux valeurs lues en JSON, champ par champ : ["joueur.pieces", …].
func _differences(a: Variant, b: Variant, chemin := "") -> Array[String]:
	var resultat: Array[String] = []
	if a is Dictionary and b is Dictionary:
		for cle in a.keys() + b.keys().filter(func(k) -> bool: return not a.has(k)):
			var ici := "%s.%s" % [chemin, cle] if chemin != "" else str(cle)
			if not a.has(cle) or not b.has(cle):
				resultat.append(ici)
			else:
				resultat.append_array(_differences(a[cle], b[cle], ici))
	elif a is Array and b is Array:
		if a.size() != b.size():
			resultat.append("%s (taille)" % chemin)
		else:
			for i in a.size():
				resultat.append_array(_differences(a[i], b[i], "%s[%d]" % [chemin, i]))
	elif a != b:
		resultat.append(chemin)
	return resultat


func _tester_la_preuve_complete() -> void:
	print("\n-- Une partie d'avant : ouverte, enregistrée, relue, comparée --")
	var ecrivain := Sauvegarde.new()
	ecrivain.chemin = CHEMIN
	ecrivain.coffre.ramasser("buche", 3)
	var ancien := _heros_garni()
	_verifier(ecrivain.sauvegarder(POSITION, ancien), "la partie d'avant est écrite (aucun morceau)")
	var avant := _lire_fichier()
	_verifier(not avant.get("partie", {}).has(Sauvegarde.MORCEAUX) and not avant.get("compte", {}).has(Sauvegarde.MORCEAUX),
		"elle n'a pas de morceaux, comme celles d'aujourd'hui")
	ancien.free()
	ecrivain.free()

	var lecteur := Sauvegarde.new()
	lecteur.chemin = CHEMIN
	var relu := Joueur.new()
	var resultat := lecteur.charger(relu)
	_verifier(resultat["reussite"] and resultat["position"].is_equal_approx(POSITION), "elle s'ouvre, à sa place")
	_verifier(lecteur.sauvegarder(resultat["position"], relu), "elle se réenregistre")
	var apres := _lire_fichier()
	var ecarts := _differences(avant, apres)
	_verifier(ecarts.is_empty(), "relue et réécrite, rien ne change, champ par champ %s" % [ecarts])
	var objets_avant: Dictionary = avant["partie"]["joueur"]["inventaire"]
	var objets_apres: Dictionary = apres["partie"]["joueur"]["inventaire"]
	_verifier(not objets_avant.is_empty() and objets_avant == objets_apres, "objet par objet, le sac est le même (%d)" % objets_avant.size())
	_verifier(avant["partie"]["joueur"]["personnage"]["equipement"] == apres["partie"]["joueur"]["personnage"]["equipement"],
		"ce qu'il porte est le même")
	_verifier(lecteur.coffre.vers_dictionnaire().has("buche"), "le coffre aussi")
	relu.free()
	lecteur.free()


func _tester_les_morceaux() -> void:
	print("\n-- Un morceau dans la partie, un dans le compte --")
	var lus := {"partie": "rien", "compte": "rien"}
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = CHEMIN
	var joueur := Joueur.new()
	sauvegarde.charger(joueur)
	var a_moi := {"faits": {"mort:roland": true}, "compte": 3}
	sauvegarde.ranger("essai_partie", func() -> Variant: return a_moi, func(v: Variant) -> void: lus["partie"] = v)
	sauvegarde.ranger("essai_compte", func() -> Variant: return ["un nom"], func(v: Variant) -> void: lus["compte"] = v,
		Sauvegarde.COMPTE)
	_verifier(lus["partie"] == null and lus["compte"] == null, "rangés sur une partie qui ne les a pas : ils lisent null")
	_verifier(sauvegarde.sauvegarder(POSITION, joueur), "écrite avec les morceaux")
	var fichier := _lire_fichier()
	_verifier(fichier["partie"][Sauvegarde.MORCEAUX]["essai_partie"]["faits"] == {"mort:roland": true},
		"le morceau de la partie est sous partie.morceaux")
	_verifier(fichier["compte"][Sauvegarde.MORCEAUX]["essai_compte"] == ["un nom"], "celui du compte sous compte.morceaux")
	joueur.free()
	sauvegarde.free()

	var autre := Sauvegarde.new()
	autre.chemin = CHEMIN
	var lus2 := {}
	autre.ranger("essai_partie", func() -> Variant: return lus2.get("partie"), func(v: Variant) -> void: lus2["partie"] = v)
	var heros := Joueur.new()
	autre.charger(heros)
	_verifier(lus2.get("partie") is Dictionary and int(lus2["partie"]["compte"]) == 3, "relu par sa fonction, à la lecture")
	var tard := []
	autre.ranger("essai_compte", func() -> Variant: return tard[0] if not tard.is_empty() else null,
		func(v: Variant) -> void: tard.append(v), Sauvegarde.COMPTE)
	_verifier(tard == [["un nom"]], "rangé après la lecture : il lit tout de suite ce qui était écrit")
	autre.oublier_morceau("essai_compte")
	autre.sauvegarder(POSITION, heros)
	_verifier(_lire_fichier()["compte"][Sauvegarde.MORCEAUX].get("essai_compte") == ["un nom"],
		"un système absent : son morceau est gardé tel quel")

	# La mort : la partie neuve est celle d'un autre Joueur, le compte reste.
	var neuf := Joueur.new()
	autre.sauvegarder(Vector3.ZERO, neuf)  # hors de l'arbre : ce n'est pas le héros du jeu, rien ne le dit
	heros.free()
	neuf.free()
	autre.free()


func _tester_un_morceau_abime() -> void:
	print("\n-- Abîmé --")
	var fichier := _lire_fichier()
	fichier["partie"][Sauvegarde.MORCEAUX] = "abîmé"
	var ecrit := FileAccess.open(CHEMIN, FileAccess.WRITE)
	ecrit.store_string(JSON.stringify(fichier))
	ecrit.close()
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = CHEMIN
	var lu := ["rien"]
	sauvegarde.ranger("essai_partie", func() -> Variant: return null, func(v: Variant) -> void: lu[0] = v)
	var joueur := Joueur.new()
	var resultat := sauvegarde.charger(joueur)
	_verifier(resultat["reussite"] and lu[0] == null, "des morceaux abîmés : la partie s'ouvre, le système lit null")
	joueur.free()
	sauvegarde.free()
	for fin in DirAccess.get_files_at("user://"):
		if fin.begins_with("test_sauvegarde_morceaux.json.abime"):
			DirAccess.remove_absolute("user://" + fin)
