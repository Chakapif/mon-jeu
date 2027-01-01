extends SceneTree
## Tests headless de la mort qui fait tout perdre : partie neuve, carte rechargée,
## et "compte" (sauvegarde.gd) intact, même si le jeu est fermé en pleine mort.
##   godot --headless --path . --script res://scripts/test_mort_tout_perdu.gd

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const MurDesNoms := preload("res://scripts/histoire/histoire_du_compte.gd")
## Où commence une partie neuve sur la carte d'essai (data/marche_vers_le_nord.json, « Player »).
const DEPART := Vector3(-20.0, 1.0, 184.0)
## Un contenu quelconque pour le compte : textes, nombres, listes.
const COMPTE := {"objets": {"epee:rare:1:force": 1.0, "potion_vie": 12.0}, "succes": ["premier_boss"]}

var _nb := 0
var _echecs := 0
var _auto: Node
var _joueur: Node
var _neuves := {}  # une partie neuve de la carte, outils donnés à l'ouverture compris


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


# Attend la scène (rechargée ou nouvelle) et fige les ennemis.
func _attendre_scene() -> void:
	await _attendre_la_scene()
	if current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
		# La carte d'essai ramène au château (test_mort_au_chateau.gd). Ici, la règle qui reste celle de
		# Jeanzantest, essayée sur la carte d'essai comme avant.
		Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)


func _attendre_la_scene() -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _enrichir() -> void:
	_joueur.personnage.ajouter_experience(100000)
	if _joueur.inventaire.compter("epee:rare:1:force") == 0:
		_joueur.inventaire.ajouter("epee:rare:1:force")
	_joueur.inventaire.ajouter("epee")
	_joueur.equiper("arme", "epee")
	_joueur.inventaire.ajouter("potion_vie", 3)
	_joueur.inventaire.gagner_pieces(1234 - _joueur.inventaire.pieces)
	_joueur.poser_dans_barre(0, "potion_vie")
	_joueur.quetes.enregistrer_quete("test_quete").fois_rendue = 9
	_joueur.marchand.stock = {"epee": 1}
	_joueur.marchand.rachats = [{"cle": "epee:rare:1:force", "quantite": 1, "prix": 5}]
	_joueur.vague = 4


func _riche() -> bool:
	return _joueur.personnage.obtenir_niveau() > 1 and _joueur.inventaire.pieces == 1234 \
		and _joueur.inventaire.compter("epee:rare:1:force") == 1


## Un joueur neuf avant l'ouverture d'une carte, d'après le jeu lui-même.
func _donnees_neuves() -> Dictionary:
	var neuf := Joueur.new()
	var donnees := neuf.vers_dictionnaire()
	neuf.free()
	return donnees


# Comparés en texte : relu d'un fichier, tout nombre est à virgule.
func _pareil(a, b) -> bool:
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))


# Le compte, sans les fantômes que laisse chaque mort (test_ton_fantome.gd), ni le mur des noms où
# l'histoire grave chaque héros tombé (« histoire », histoire_du_compte.gd) : voulu, ils survivent à la mort.
func _compte(lu) -> Variant:
	if lu is Dictionary:
		lu = lu.duplicate()
		lu.erase("fantomes")
		lu.erase("histoire")
	return lu


func _joueur_sans_l_histoire(donnees: Variant) -> Variant:
	if not donnees is Dictionary:
		return donnees
	var copie: Dictionary = donnees.duplicate()
	if copie.has("quetes"):
		copie["quetes"] = _sans_l_histoire("quetes", copie["quetes"])
	var histoire: Dictionary = copie.get("histoire", {})
	if histoire.get("faits", {}).is_empty() and histoire.get("compteurs", {}).is_empty():
		copie.erase("histoire")  # la quête 1 a retenu son état de départ (refaire_la_quete.gd), sans un seul fait
	return copie


# Les quêtes de l'histoire : sur un héros neuf, elle commence d'elle-même la quête 1, tôt ou tard
# après l'ouverture. Le neuf se juge sans elles.
func _sans_l_histoire(cle: String, valeur: Variant) -> Variant:
	if cle != "quetes" or not valeur is Dictionary:
		return valeur
	var reste := {}
	for id: String in valeur:
		if not id.begins_with("histoire_"):
			reste[id] = valeur[id]
	return reste


func _neuf() -> bool:
	var ecarts := []
	var donnees: Dictionary = _joueur.vers_dictionnaire()
	for cle in _neuves:
		if not _pareil(_sans_l_histoire(cle, donnees[cle]), _sans_l_histoire(cle, _neuves[cle])):
			ecarts.append("%s : %s au lieu de %s" % [cle, donnees[cle], _neuves[cle]])
	if not ecarts.is_empty():
		print("        pas neuf : ", ecarts)
	return ecarts.is_empty() and _joueur.personnage.est_vivant()


# La carte donne des outils à l'ouverture (la hache) : ils font partie du neuf.
func _retenir_le_neuf() -> void:
	_neuves = _donnees_neuves()
	_neuves["inventaire"] = _joueur.inventaire.vers_dictionnaire()
	if _joueur.cadeaux != null:
		_neuves["cadeaux"] = _joueur.cadeaux.duplicate()  # notés : ils ne reviennent pas


func _lire(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu if lu is Dictionary else {}


# Le fichier : une partie neuve au départ, et le compte tel quel, secours compris.
func _fichier_neuf(chemin: String, depart := DEPART) -> bool:
	for fichier in [chemin, chemin + ".precedent"]:
		var lu := _lire(fichier)
		var joueur = lu.get("partie", {}).get("joueur")
		# Carte déjà rechargée : elle a pu écrire à son tour, outils compris.
		if not _pareil(_compte(lu.get("compte")), COMPTE) \
				or not (_pareil(_joueur_sans_l_histoire(joueur), _joueur_sans_l_histoire(_donnees_neuves()))
					or _pareil(_joueur_sans_l_histoire(joueur), _joueur_sans_l_histoire(_neuves))):
			print("        %s : %s" % [fichier, str(lu).left(300)])
			return false
		var p: Dictionary = lu["partie"]["position"]
		# Du point de départ, il descend au sol dès que la carte est rechargée.
		if Vector3(p["x"], p["y"], p["z"]).distance_to(depart) > 1.5:
			print("        position : ", p)
			return false
	return true


func _retour() -> Node:
	return current_scene.get_node("Player/RetourAuSpawn")


func _mourir() -> void:
	_joueur.personnage.definir_pv(0)
	await _images(5)


# Avec la scène de la mort : jusqu'au retour de l'image, carte rechargée.
func _mourir_et_revenir() -> void:
	await _mourir()
	for i in 100000:
		if get_first_node_in_group("ecran_mort") == null and current_scene != null \
				and current_scene.is_node_ready() and not _retour().en_cours():
			break
		await process_frame
	await _images(5)


func _jusqu_au_noir() -> void:
	while _retour()._voile == null or _retour()._voile.color.a < 1.0:
		await process_frame


func _ecran() -> Node:
	return current_scene.get_node_or_null("Player/RetourAuSpawn/EcranFin")


func _recommencer() -> void:
	(_ecran().find_child("Recommencer", true, false) as Button).pressed.emit()
	await _attendre_scene()


func _nettoyer(chemin: String) -> void:
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(chemin + suffixe):
			DirAccess.remove_absolute(chemin + suffixe)


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_manches.cfg"
	var essai := "user://test_essai.json"
	var jeu := "user://test_essai_jeu.json"
	_nettoyer(essai)
	_nettoyer(jeu)
	if FileAccess.file_exists(_auto.chemin_carnet):
		DirAccess.remove_absolute(_auto.chemin_carnet)
	# Comme en jeu : ouvrir une carte lit et écrit sa partie, dans ce fichier.
	_auto._automatique = true
	_auto._autre_chemin = essai

	print("\n-- Carte d'essai : une mort, une partie neuve --")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_scene()
	await _images(5)
	_verifier(_auto.tout_perdu() and _auto.actif, "la règle « tout perdu » est allumée")
	print("        première ouverture : %d PV sur %d" % [_joueur.personnage.obtenir_pv(), _joueur.personnage.obtenir_pv_max()])
	_retenir_le_neuf()
	_enrichir()
	_auto.compte = COMPTE.duplicate(true)
	Catalogue.forcer_systeme("ciblage_tab", false)  # un choix fait dans F1
	current_scene.get_node("Essais/PanneauF1").sans_attente(true)
	_auto.demander_sauvegarde()
	await _images(3)
	_verifier(_riche() and _pareil(_lire(essai).get("compte"), COMPTE), "partie riche et compte écrits")
	var ancienne: Node = current_scene
	var victime: Node = get_nodes_in_group("ennemis").filter(func(n: Node) -> bool: return n.scene_file_path != "")[0]
	var ou: String = str(current_scene.get_path_to(victime))
	victime.queue_free()
	current_scene.get_node("Player").global_position = Vector3(40, 1, 5)
	await _mourir_et_revenir()
	_verifier(not is_instance_valid(ancienne) and current_scene.has_node(ou), "la carte est neuve, l'ennemi retiré est revenu")
	_verifier(_neuf(), "joueur neuf : niveau, équipement, sac, or, barre, quêtes, réputation, marchand, vague")
	_verifier(current_scene.get_node("Player").global_position.distance_to(DEPART) < 1.5, "au point de départ")
	_verifier(_ecran() == null and not paused and _auto.manche() == 2, "aucun bouton à presser, manche 2")
	_verifier(_pareil(_compte(_auto.compte), COMPTE) and _fichier_neuf(essai), "le compte n'a pas bougé, ni en jeu ni dans le fichier")
	var tombes: int = MurDesNoms.heros_tombes(_auto.compte)
	_verifier(not Catalogue.systeme_actif("histoire") or tombes == 1,
		"seul ajout au compte, voulu : le héros tombé est gravé sur le mur des noms (%d)" % tombes)
	_verifier(not Catalogue.systeme_actif("ciblage_tab")
		and current_scene.get_node("Player/CombatJoueur").sans_recharge, "les réglages de F1 tiennent")

	print("\n-- Jeu fermé pendant la mort --")
	for moment in ["la chute", "le noir", "le noir, carte rechargée"]:
		_enrichir()
		_auto.demander_sauvegarde()
		await _images(3)
		_verifier(_auto.actif and _riche(), "partie en cours écrite")
		await _mourir()
		if moment != "la chute":
			await _jusqu_au_noir()
		if moment == "le noir, carte rechargée":
			var avant: Node = current_scene
			while is_instance_valid(avant) or current_scene == null or not current_scene.is_node_ready():
				await process_frame
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		_verifier(_fichier_neuf(essai), "fermé pendant %s : partie neuve, compte intact" % moment)
		await _images(3)  # une carte à peine ouverte finit de se poser
		change_scene_to_file(Cartes.ACCUEIL)
		await _images(20)
		_verifier(get_first_node_in_group("ecran_mort") == null, "l'écran noir ne reste pas")
		change_scene_to_file(Cartes.CARTES["essai"]["scene"])
		await _attendre_scene()
		await _images(5)
		_verifier(_neuf() and _pareil(_compte(_auto.compte), COMPTE), "rouvert : joueur neuf, compte intact")
		_verifier(not current_scene.get_node("Player/CombatJoueur").sans_recharge, "carte quittée : les aides de F1 aussi")

	print("\n-- Partie neuve impossible à écrire --")
	_enrichir()
	_auto.demander_sauvegarde()
	await _images(3)
	var garde := FileAccess.get_file_as_string(essai)
	_auto.chemin = "user://dossier_absent/partie.json"
	var perdue: bool = _auto.perdre_la_partie(Vector3.UP)
	_auto.chemin = essai
	_verifier(not perdue and _auto.actif and FileAccess.get_file_as_string(essai) == garde, "rien n'est perdu à moitié")

	print("\n-- Interrupteur éteint dans F1 --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	ancienne = current_scene
	await _mourir_et_revenir()
	_verifier(is_instance_valid(ancienne) and _riche(), "la carte et la partie restent")

	print("\n-- Carte de jeu : un seul réglage, sans la scène de la mort --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _attendre_scene()
	await _images(5)
	_verifier(not _auto.tout_perdu() and _auto.compte.is_empty(), "livré éteint, le compte de l'essai n'y est pas")
	_retenir_le_neuf()
	_enrichir()
	await _mourir()
	_verifier(_riche() and _joueur.personnage.est_vivant() and _ecran() == null, "mort : retour au départ, rien de perdu")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	_auto.compte = COMPTE.duplicate(true)
	_auto.demander_sauvegarde()
	await _images(3)
	await _mourir()
	_verifier(_ecran() != null and paused and _fichier_neuf(jeu, Vector3(0, 1, 0)), "allumé : écran de fin, partie neuve écrite")
	_verifier(_ecran().bilan()[3] != "" and _joueur.inventaire.pieces == 1234, "l'écran montre encore l'ancienne partie")
	await _recommencer()
	_verifier(_neuf() and not paused and _auto.manche() == 2, "Recommencer : joueur neuf, manche 2")
	_verifier(_pareil(_compte(_auto.compte), COMPTE), "compte intact")

	print("\n-- « Quitter » pendant la mort --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_scene()
	await _images(5)
	_enrichir()
	_auto.demander_sauvegarde()
	await _images(3)
	_verifier(_riche() and int(_lire(essai)["partie"]["joueur"]["pieces"]) == 1234, "partie en cours écrite")
	await _mourir()
	# Le jeu s'arrête vraiment à la fin de cette image : plus rien n'attend après.
	current_scene.get_node("MenuPause")._quitter()
	var carte := current_scene
	root.remove_child(carte)
	carte.free()
	_verifier(_fichier_neuf(essai), "partie neuve, compte intact")

	print("\n-- La vraie partie de la carte d'essai --")
	_auto.chemin = Cartes.CARTES["essai"]["sauvegarde"]
	_verifier(_auto._partie_reelle_interdite() and not _auto.sauvegarder(Vector3.ZERO, _joueur),
		"sans fenêtre, elle n'est pas écrite")
	_auto.actif = false
	_nettoyer(essai)
	_nettoyer(jeu)

	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
