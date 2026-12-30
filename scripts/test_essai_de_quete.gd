extends SceneTree
## =============================================================================
## test_essai_de_quete.gd — Un essai de quête ne change jamais la vraie partie
## =============================================================================
##   godot --headless --path . -s res://scripts/test_essai_de_quete.gd
## Un héros de niveau 60 équipé, un coffre plein, une partie écrite. Les dix-huit
## boutons à la suite, puis un par un ; on meurt dans l'un, on quitte le jeu dans un
## autre. Le fichier, le héros, le coffre et le compte restent identiques, octet par octet.

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const Butin := preload("res://scripts/butin.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const EssaiDeQuete := preload("res://scripts/histoire/essai_de_quete.gd")
const Recit := preload("res://scripts/histoire/recit.gd")

const CHEMIN := "user://test_essai_de_quete.json"
const PLACE := Vector3(40.0, 2.0, -12.0)

var _nb := 0
var _echecs := 0
var _sauvegarde: Sauvegarde
var _joueur: Joueur
var _octets := PackedByteArray()
var _heros := {}
var _heros_relu := {}  # ce qu'un lancement du jeu lit dans le fichier d'avant l'essai
var _coffre: Array = []
var _compte := {}
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Un essai de quête ne change pas la vraie partie ===")
	Catalogue.choisir_reglages("essai")
	_nettoyer()
	_preparer_le_vrai_heros()
	_tester_les_dix_huit_a_la_suite()
	_tester_un_par_un()
	_tester_le_journal()
	_tester_le_jeu_normal()
	_joueur.free()
	_sauvegarde.free()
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


func _preparer_le_vrai_heros() -> void:
	print("\n-- Le vrai héros --")
	_sauvegarde = Sauvegarde.new()
	_sauvegarde.chemin = CHEMIN
	_joueur = Joueur.new()
	_joueur.personnage.gagner_niveaux(59)
	_joueur.inventaire.gagner_pieces(98765)
	var places := {}
	for objet: Dictionary in Catalogue.lister_equipements():
		var place := str(objet.get("emplacement", ""))
		if place == "" or places.has(place) or _joueur.est_une_longue_vue(objet["id"]):
			continue
		var cle := Butin.cle(objet["id"], "legendaire")
		if _joueur.inventaire.ramasser(cle) and _joueur.equiper(place, cle):
			places[place] = true
	var pleines := 0
	for objet: Dictionary in Catalogue.lister_objets():
		if _sauvegarde.coffre.ramasser(Butin.cle(objet["id"], Butin.RARETE_COMMUNE)):
			pleines += 1
	_joueur.histoire.noter("fait:01_trois_tas_d_os")
	_joueur.histoire.noter("mort:roland")
	_verifier(_joueur.personnage.obtenir_niveau() == 60 and places.size() >= 5, "niveau 60, %d pièces portées" % places.size())
	_verifier(pleines > 10, "le coffre est plein : %d objets" % pleines)
	_verifier(_sauvegarde.sauvegarder(PLACE, _joueur), "sa partie est écrite")
	_octets = FileAccess.get_file_as_bytes(CHEMIN)
	_heros = _joueur.vers_dictionnaire().duplicate(true)
	_coffre = _sauvegarde.coffre.cases().duplicate(true)
	_compte = _sauvegarde.compte.duplicate(true)
	var lecteur := Sauvegarde.new()
	lecteur.chemin = CHEMIN
	var relu := Joueur.new()
	lecteur.charger(relu)
	_heros_relu = relu.vers_dictionnaire().duplicate(true)
	relu.free()
	lecteur.free()


func _intact(quand: String) -> void:
	var fichier := FileAccess.get_file_as_bytes(CHEMIN)
	_verifier(fichier == _octets, "%s : le fichier est le même, octet par octet (%d)" % [quand, fichier.size()])
	_verifier(_joueur.vers_dictionnaire() == _heros, "%s : le héros est le même" % quand)
	_verifier(_sauvegarde.coffre.cases() == _coffre and _sauvegarde.compte == _compte, "%s : le coffre et le compte aussi" % quand)


# Ce que fait un joueur pendant l'essai : il ramasse, il range au coffre, la partie demande à s'écrire.
func _jouer_un_peu() -> void:
	_joueur.inventaire.ramasser("buche", 3)
	_joueur.inventaire.gagner_pieces(5)
	_sauvegarde.coffre.ramasser("buche", 1)
	_sauvegarde.compte["histoire"] = {"mur": [{"nom": "essai", "quoi": "heros"}]}
	_sauvegarde.demander_sauvegarde()
	_sauvegarde._sauvegarder_partie()


func _tester_les_dix_huit_a_la_suite() -> void:
	print("\n-- Les dix-huit boutons, à la suite --")
	var essai := EssaiDeQuete.new(_sauvegarde, _joueur)
	essai.note.connect(_notes.append)
	var d := Deroulement.new(_joueur)
	var bons := 0
	for numero in range(1, 19):
		var fiche := essai.entrer(numero, d)
		if _joueur.personnage.obtenir_niveau() == int(fiche["niveau"]) and d.quete_en_cours().get("numero", 0) == numero \
				and _joueur.histoire.est_mort("roland") == (numero > 11):
			bons += 1
		_jouer_un_peu()
		_verifier(FileAccess.get_file_as_bytes(CHEMIN) == _octets, "quête %d : rien n'est écrit pendant l'essai" % numero)
	_verifier(bons == 18, "chaque bouton donne un héros d'essai du niveau de sa quête, avec la mémoire d'avant (%d / 18)" % bons)
	_verifier(essai.sortir("demandé"), "on sort de l'essai")
	_intact("après les dix-huit")
	_verifier(not essai.sortir("deux fois"), "sortir deux fois ne fait rien")


func _tester_un_par_un() -> void:
	print("\n-- Un par un : mourir dans l'un, quitter dans un autre --")
	var essai := EssaiDeQuete.new(_sauvegarde, _joueur)
	essai.note.connect(_notes.append)
	var d := Deroulement.new(_joueur)
	for numero in range(1, 19):
		essai.entrer(numero, d)
		_jouer_un_peu()
		if numero == 5:
			_joueur.personnage.definir_pv(0)  # histoire.gd rend le héros après la mort
			essai.sortir("mort")
			_intact("mort pendant l'essai de la quête 5")
			continue
		if numero == 9:
			_sauvegarde.conclure()  # on quitte le jeu en plein essai
			var relance := Sauvegarde.new()
			relance.chemin = CHEMIN
			var relu := Joueur.new()
			var lu := relance.charger(relu)
			_verifier(lu["reussite"] and relu.vers_dictionnaire() == _heros_relu and relance.coffre.cases() == _coffre,
				"quitté pendant l'essai de la quête 9 : au lancement suivant, c'est le vrai héros")
			relu.free()
			relance.free()
		essai.sortir("demandé")
	_intact("après les dix-huit, un par un")
	_verifier(_sauvegarde.sauvegarder(PLACE, _joueur) and FileAccess.get_file_as_bytes(CHEMIN) == _octets,
		"réécrite après les essais, la partie est la même, octet par octet")


func _tester_le_journal() -> void:
	print("\n-- Au journal --")
	var entrees := _notes.filter(func(n: String) -> bool: return n.begins_with("essai : entrée")).size()
	var sorties := _notes.filter(func(n: String) -> bool: return n.begins_with("essai : sortie")).size()
	_verifier(entrees == 36 and sorties == 19, "une ligne à chaque entrée (%d) et à chaque sortie (%d)" % [entrees, sorties])


# Une vraie partie de niveau 60 s'ouvre, l'histoire allumée : la carte s'ouvre trois fois
# (avancer et relancer, comme histoire.gd). Rien ne se perd : ni niveau, ni quête, ni personnage.
func _tester_le_jeu_normal() -> void:
	print("\n-- Le jeu normal, l'histoire allumée --")
	_joueur.quetes.accepter("quete_squelettes")
	var avant := _joueur.vers_dictionnaire().duplicate(true)
	var morts := _joueur.histoire.faits.keys().filter(func(c: String) -> bool: return c.begins_with("mort:"))
	var d := Deroulement.new(_joueur)
	for i in 3:
		d.avancer()
		d.relancer()
	var apres := _joueur.vers_dictionnaire().duplicate(true)
	_verifier(_joueur.personnage.obtenir_niveau() == 60, "toujours niveau 60")
	var quetes_avant: Dictionary = avant["quetes"]
	var quetes_apres: Dictionary = apres["quetes"]
	var perdues := 0
	for cle: Variant in quetes_avant:
		if not quetes_apres.has(cle) or (cle is String and not str(cle).begins_with("histoire_") and quetes_apres[cle] != quetes_avant[cle]):
			perdues += 1
	_verifier(perdues == 0 and _joueur.quetes.situation("quete_squelettes") == "en_cours", "aucune quête perdue ni changée (%d)" % perdues)
	var morts_apres := _joueur.histoire.faits.keys().filter(func(c: String) -> bool: return c.begins_with("mort:"))
	_verifier(morts_apres == morts, "personne de plus n'est mort : %s" % [morts_apres])
	for cle in ["quetes", "histoire", "temps_de_jeu"]:
		avant.erase(cle)
		apres.erase(cle)
	_verifier(apres == avant, "le héros, son sac et son équipement sont les mêmes")
	_verifier(FileAccess.get_file_as_bytes(CHEMIN) == _octets, "et la partie n'a pas été réécrite")
