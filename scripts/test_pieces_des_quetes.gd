extends SceneTree
## =============================================================================
## test_pieces_des_quetes.gd — Chaque quête finie met sa pièce dans le sac, une fois
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pieces_des_quetes.gd
## Les dix-huit quêtes de l'histoire : la pièce écrite dans la fiche (« donne »), à sa
## rareté et au niveau du héros ; une seule fois, même relue ; sac plein, elle attend.
## Une partie d'avant (scripts/parties_d_essai/), qui a fini des quêtes sans rien
## recevoir, ouverte deux fois sur la carte d'essai : ses pièces une fois, et une ligne
## à l'écran qui dit pourquoi.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const Butin := preload("res://scripts/butin.gd")

const PARTIE := "res://scripts/parties_d_essai/main_779f12996_debutant.json"
const COPIE := "user://test_pieces_des_quetes.json"
## Les quêtes finies de la partie d'avant.
const FINIES := 11

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== La pièce de chaque quête ===")
	Catalogue.choisir_reglages("essai")
	Recit.oublier()
	_tester_les_dix_huit()
	_tester_le_sac_plein()
	_tester_une_partie_sans_morceau()
	await _tester_la_partie_d_avant()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Ce que donne la fiche : une liste de dictionnaires (vide s'il n'y a rien), sans l'or.
func _dons(fiche: Dictionary) -> Array:
	var dons: Variant = fiche.get("donne", {})
	return (dons if dons is Array else [dons]).filter(func(d: Variant) -> bool:
		return d is Dictionary and not d.is_empty() and not d.has("pieces"))


# L'or que donne la fiche (« pieces »), droit dans la bourse.
func _or(fiche: Dictionary) -> int:
	var dons: Variant = fiche.get("donne", {})
	return (dons if dons is Array else [dons]).reduce(func(total: int, d: Dictionary) -> int: return total + int(d.get("pieces", 0)), 0)


func _finir(d: Deroulement, joueur, fiche: Dictionary) -> void:
	var etat: EtatQuete = joueur.quetes.enregistrer_quete(d.id_etat(fiche), fiche["etapes"].size())
	etat.commencer()
	while not etat.est_terminee():
		etat.avancer_etape()
	d._finir_quete(fiche, etat)


func _tester_les_dix_huit() -> void:
	print("\n-- Les dix-huit quêtes --")
	var fiches: Array = Recit.quetes()
	_verifier(fiches.size() == 19, "dix-neuf fiches : %d" % fiches.size())
	var sans_piece: Array[int] = []
	for fiche: Dictionary in fiches:
		var numero := int(fiche["numero"])
		var joueur = Joueur.new()
		var niveau := int(fiche.get("niveau", 1))
		joueur.personnage.gagner_niveaux(niveau - joueur.personnage.obtenir_niveau())
		var d := Deroulement.new(joueur)
		var notes: Array[String] = []
		d.note.connect(notes.append)
		var dons := _dons(fiche).filter(func(don: Dictionary) -> bool: return d.verifie(don.get("si", {})))
		var or_donne := _or(fiche)
		var bourse: int = joueur.inventaire.pieces
		_finir(d, joueur, fiche)
		_verifier(joueur.inventaire.pieces == bourse + or_donne, "quête %d : %d pièces dans la bourse" % [numero, or_donne])
		var sac: Dictionary = joueur.inventaire.vers_dictionnaire()
		if dons.is_empty():
			sans_piece.append(numero)
			_verifier(sac.is_empty(), "quête %d : rien d'écrit, rien dans le sac" % numero)
			joueur.free()
			continue
		_verifier(sac.size() == dons.size(), "quête %d : %d pièce(s) dans le sac : %s" % [numero, dons.size(), sac.keys()])
		for don: Dictionary in dons:
			var trouvee := ""
			for cle: String in sac:
				var lu := Butin.objet_possede(cle)
				var place := str(Catalogue.obtenir_objet(lu["id"]).get("emplacement", ""))
				if lu["rarete"] == don["rarete"] and (place == don.get("emplacement", "") or lu["id"] == don.get("objet", "")):
					trouvee = cle
			_verifier(trouvee != "", "quête %d : %s %s" % [numero, don.get("emplacement", don.get("objet", "")), don["rarete"]])
			if trouvee != "" and don.has("emplacement"):
				var lu := Butin.objet_possede(trouvee)
				_verifier(int(lu.get("niveau", 1)) == joueur.personnage.obtenir_niveau(),
					"quête %d : %s au niveau du héros (%d)" % [numero, trouvee, joueur.personnage.obtenir_niveau()])
		_verifier(notes.any(func(n: String) -> bool: return n.begins_with("pièce donnée : ")), "quête %d : au journal" % numero)
		_verifier(not notes.any(func(n: String) -> bool: return n.begins_with("pièce à fabriquer")), "quête %d : plus de « pièce à fabriquer »" % numero)
		# Une seule fois : finie de nouveau, puis la partie quittée et relancée.
		_finir(d, joueur, fiche)
		PiecesDesQuetes.rattraper(joueur, d)
		_verifier(joueur.inventaire.vers_dictionnaire() == sac and joueur.inventaire.pieces == bourse + or_donne, "quête %d : pas deux fois" % numero)
		var relu = Joueur.new()
		relu.quetes.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.quetes.vers_dictionnaire())))
		relu.inventaire.charger_dictionnaire(sac)
		PiecesDesQuetes.lire(relu, JSON.parse_string(JSON.stringify(PiecesDesQuetes.ecrire(joueur))))
		PiecesDesQuetes.rattraper(relu, Deroulement.new(relu))
		_verifier(relu.inventaire.vers_dictionnaire() == sac and relu.inventaire.pieces == 0, "quête %d : relancée, pas deux fois" % numero)
		relu.free()
		joueur.free()
	print("Pour mémoire, sans pièce écrite dans leur fiche : quêtes %s" % [sans_piece])


func _tester_le_sac_plein() -> void:
	print("\n-- Sac plein : la pièce attend --")
	var fiche := Recit.par_numero(5)
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	var notes: Array[String] = []
	d.note.connect(notes.append)
	var ecran := _faux_ecran()
	var cases: int = joueur.inventaire.nombre_de_cases()
	# Un sac qui ne prend plus rien : une pièce différente dans chaque case.
	var ids: Array = Catalogue.lister_equipements().map(func(o: Dictionary) -> String: return str(o["id"]))
	var sortes: Array[String] = []
	for i in cases:
		sortes.append(Butin.cle(ids[i % ids.size()], Butin.RARETE_COMMUNE, 2 + i))
	for cle: String in sortes:
		joueur.inventaire.ajouter(cle)
	var plein: Dictionary = joueur.inventaire.vers_dictionnaire()
	var don: Dictionary = _dons(fiche)[0]
	_verifier(not joueur.inventaire.peut_recevoir(PiecesDesQuetes.fabriquer(joueur, don)), "témoin : le sac est plein (%d cases)" % cases)
	_finir(d, joueur, fiche)
	_verifier(joueur.inventaire.vers_dictionnaire() == plein, "rien n'entre, rien ne sort")
	_verifier(notes.any(func(n: String) -> bool: return n.begins_with("sac plein, pièce due : ")), "au journal : %s" % [notes.filter(func(n: String) -> bool: return n.contains("pièce"))])
	_verifier(ecran.lignes.any(func(l: String) -> bool: return l.begins_with("Sac plein : ") and l.contains(str(fiche["titre"]))), "à l'écran : %s" % [ecran.lignes])
	_verifier(PiecesDesQuetes.recues(joueur).is_empty(), "elle reste due")
	joueur.inventaire.retirer(sortes[0])
	var cle := PiecesDesQuetes.fabriquer(joueur, don)  # avant de la recevoir : ensuite il l'a déjà, la suivante serait une autre
	PiecesDesQuetes.rattraper(joueur, d)
	_verifier(joueur.inventaire.compter(cle) == 1, "une place faite, la carte rouverte : %s dans le sac" % cle)
	PiecesDesQuetes.rattraper(joueur, d)
	_verifier(joueur.inventaire.compter(cle) == 1, "rouverte encore : une seule")
	ecran.free()
	joueur.free()


func _tester_une_partie_sans_morceau() -> void:
	print("\n-- Une partie d'avant : les quêtes finies sans pièce --")
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	var notes: Array[String] = []
	d.note.connect(notes.append)
	var attendues := 0
	for fiche: Dictionary in Recit.quetes():
		if int(fiche["numero"]) > FINIES:
			continue
		var etat: EtatQuete = joueur.quetes.enregistrer_quete(d.id_etat(fiche), fiche["etapes"].size())
		etat.commencer()
		while not etat.est_terminee():
			etat.avancer_etape()
		etat.donner_recompense()  # rendue par le jeu d'avant, sans pièce
		attendues += _dons(fiche).size()
	PiecesDesQuetes.lire(joueur, null)
	PiecesDesQuetes.rattraper(joueur, d, d._noter)
	var total := 0
	for cle: String in joueur.inventaire.vers_dictionnaire():
		total += joueur.inventaire.compter(cle)
	_verifier(total == attendues, "%d pièces rattrapées sur %d" % [total, attendues])
	_verifier(notes.filter(func(n: String) -> bool: return n.contains("finie avant")).size() == attendues, "chacune au journal, avec pourquoi")
	PiecesDesQuetes.rattraper(joueur, d, d._noter)
	var encore := 0
	for cle: String in joueur.inventaire.vers_dictionnaire():
		encore += joueur.inventaire.compter(cle)
	_verifier(encore == total, "rattrapées une fois")
	PiecesDesQuetes.lire(joueur, ["abîmé", 3, null])
	_verifier(PiecesDesQuetes.recues(joueur).is_empty(), "un morceau abîmé : rien de reçu, rien ne casse")
	joueur.free()


# La vraie carte d'essai, ouverte deux fois avec une copie de la vieille partie où les
# onze premières quêtes sont finies.
func _tester_la_partie_d_avant() -> void:
	print("\n-- Une partie d'avant, rouverte deux fois --")
	var avant: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARTIE))
	var quetes: Dictionary = {}
	var attendues: Array[Dictionary] = []
	for fiche: Dictionary in Recit.quetes():
		if int(fiche["numero"]) > FINIES:
			continue
		quetes["histoire_" + str(fiche["id"])] = {"id": "histoire_" + str(fiche["id"]), "nombre_etapes": fiche["etapes"].size(),
			"etape_actuelle": fiche["etapes"].size(), "statut": EtatQuete.Statut.TERMINEE, "recompense_donnee": true}
		attendues.append_array(_dons(fiche))
	avant["partie"]["joueur"]["quetes"] = quetes
	_verifier(not str(avant).contains(PiecesDesQuetes.MORCEAU), "témoin : la partie d'avant ne connaît pas les pièces des quêtes")
	var ecrit := FileAccess.open(COPIE, FileAccess.WRITE)
	ecrit.store_string(JSON.stringify(avant))
	ecrit.close()
	var auto: Node = root.get_node("Sauvegarde")
	auto.chemin = COPIE
	var debug: Node = root.get_node("Debug")
	var lignes: Array[String] = []
	debug.ligne_notee.connect(func(texte: String) -> void: lignes.append(texte))
	var apres_la_premiere := {}
	for fois in 2:
		lignes.clear()
		auto.demarrer()
		var scene: Node = load("res://scenes/essai.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		for ennemi in get_nodes_in_group("ennemis"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		for i in 60:
			await physics_frame
		var joueur: Node = root.get_node("Joueur")
		var sac: Dictionary = joueur.inventaire.vers_dictionnaire()
		var dites := lignes.filter(func(l: String) -> bool: return l.contains("finie avant"))
		var ecran: Node = root.find_child("ButinJoueur", true, false)
		var a_l_ecran := false
		if ecran != null:
			for ligne in ecran.find_children("*", "Label", true, false):
				a_l_ecran = a_l_ecran or (ligne as Label).text.contains("finie avant")
		if fois == 0:
			_verifier(dites.size() == attendues.size(), "1re ouverture : %d pièces données, chacune au journal (%d)" % [attendues.size(), dites.size()])
			_verifier(a_l_ecran, "1re ouverture : à l'écran, la raison")
			for don: Dictionary in attendues:
				var vu := sac.keys().any(func(cle: String) -> bool:
					var lu := Butin.objet_possede(cle)
					return (lu["rarete"] == don["rarete"]
						and str(Catalogue.obtenir_objet(lu["id"]).get("emplacement", "")) == str(don.get("emplacement", ""))))
				_verifier(vu, "dans le sac : %s %s" % [don.get("emplacement", ""), don["rarete"]])
			apres_la_premiere = sac
		else:
			_verifier(dites.is_empty(), "2e ouverture : rien de redonné %s" % [dites])
			_verifier(not a_l_ecran, "2e ouverture : rien à l'écran")
			_verifier(sac == apres_la_premiere, "2e ouverture : le même sac")
		scene.free()  # quitter la carte écrit la partie
		await process_frame
		var relue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COPIE))
		_verifier(str(relue).contains(PiecesDesQuetes.MORCEAU), "passage %d : la partie écrite les connaît" % (fois + 1))
	# Une carte jamais jouée, ouverte juste après : aucun fichier, donc un héros qui n'a rien reçu.
	_verifier(not PiecesDesQuetes.recues(root.get_node("Joueur")).is_empty(), "témoin : le héros d'avant a reçu ses pièces")
	auto.chemin = "user://test_pieces_des_quetes_neuve.json"
	auto.demarrer()
	_verifier(PiecesDesQuetes.recues(root.get_node("Joueur")).is_empty(), "sans fichier de partie : le héros neuf n'hérite pas de la liste d'avant")
	auto.actif = false
	auto._automatique = false
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(COPIE.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)


# Un écran de messages pour les tests : il garde ce qu'on lui dit.
class FauxEcran extends Node:
	var lignes: Array[String] = []

	func message(texte: String, _couleur := Color.WHITE) -> void:
		lignes.append(texte)


func _faux_ecran() -> FauxEcran:
	var ecran := FauxEcran.new()
	ecran.name = "ButinJoueur"
	root.add_child(ecran)
	return ecran
