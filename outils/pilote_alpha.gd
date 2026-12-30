extends SceneTree
## =============================================================================
## pilote_alpha.gd — Un joueur automatique joue l'histoire de la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_alpha.gd -- [acc=4] [table=res://alpha_table.md] [journal=res://alpha_journal.txt]
##
## Une partie neuve, dans son propre fichier (user://pilote_alpha.json) : la vraie partie
## n'est jamais touchée. Les étapes de l'histoire, dans l'ordre : outils/pilote_alpha.json.
## Pour chaque quête trouvée : aller au donneur, lui parler, accepter, faire l'objectif,
## revenir, rendre, choisir sa pièce ; puis enregistrer, quitter la carte et la rouvrir, et
## vérifier que rien n'a bougé. Une mort, une fois, après la première quête rendue.
## Une quête absente ou bloquée n'arrête rien : elle est notée, sautée, et on continue.
##
## Ce qui est vrai : les touches (W, 1, Échap), le clic droit sur le PNJ, les clics sur
## les boutons du dialogue et sur la pièce choisie, le chargement de la carte, la
## sauvegarde, la mort.
## Ce qui est triché, et pourquoi :
##   - la caméra est tournée d'un coup vers la cible (pas de souris capturée sans fenêtre) ;
##   - loin de plus de 40 m, le héros est posé à 6 m de sa destination (déplacement direct :
##     le chemin à pied n'est pas ce qu'on vérifie ici) ;
##   - au combat, le héros est posé à côté de l'ennemi et soigné à chaque coup (combat
##     raccourci, pour enchaîner) ;
##   - une quête bloquée est passée par la commande d'essai (/quete, sinon quetes.passer) ;
##   - la mort : un coup de 100 000 reçu par le vrai combat du héros.
## Aucune étape de quête n'est avancée à la main.
##
## Écrit une table (markdown) dans [table], et la montre à la fin. Chaque geste du pilote et
## chaque ligne que le jeu note (Debug.ligne_notee, et le module log avec --debug) vont dans
## [journal], avec l'heure de jeu, l'endroit et les valeurs.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PLAN := "res://outils/pilote_alpha.json"
const PARTIE := "user://pilote_alpha.json"
const LIMITE_QUETE_S := 600.0     # secondes de jeu, avant de la dire bloquée
const LIMITE_VAGUE_S := 900.0     # attente d'une vague venue seule
const LOIN_M := 40.0

var _acc := 4
var _chemin_table := "res://alpha_table.md"
var _chemin_journal := "res://alpha_journal.txt"
var _journal: FileAccess
var _auto: Node
var _joueur_commun: Node
var _scene: Node
var _joueur: CharacterBody3D
var _pivot: Node3D
var _camera: Camera3D
var _dialogue: CanvasLayer
var _oreille := Oreille.new()
var _lignes: Array[Dictionary] = []
var _remarques: PackedStringArray = []
var _temps := 0.0                 # secondes de jeu depuis le début
var _mort_faite := false
var _triches := {}                # ce qui a été triché, et combien de fois
var _morts: Array = []            # pilote_alpha.json, « morts »


## Les erreurs et avertissements du moteur et des scripts, comptés par étape.
class Oreille extends Logger:
	var _verrou := Mutex.new()
	var _vues := {}

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_editeur: bool, genre: int, piles: Array[ScriptBacktrace]) -> void:
		var ou := "%s:%d" % [fichier, ligne]
		for pile in piles:
			if pile.get_frame_count() > 0:
				ou = "%s:%d" % [pile.get_frame_file(0), pile.get_frame_line(0)]
				break
		var texte := "%s %s (%s)" % ["ATTENTION" if genre == ERROR_TYPE_WARNING else "ERREUR",
			raison if raison != "" else code, ou]
		_verrou.lock()
		_vues[texte] = _vues.get(texte, 0) + 1
		_verrou.unlock()

	func prendre() -> Dictionary:
		_verrou.lock()
		var vues := _vues
		_vues = {}
		_verrou.unlock()
		return vues


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("acc="):
			_acc = maxi(1, int(mot.substr(4)))
		elif mot.begins_with("table="):
			_chemin_table = mot.substr(6)
		elif mot.begins_with("journal="):
			_chemin_journal = mot.substr(8)
	_journal = FileAccess.open(_chemin_journal, FileAccess.WRITE)
	OS.add_logger(_oreille)
	root.get_node("Debug").ligne_notee.connect(_sur_ligne_notee)
	print("=== Pilote de l'alpha : partie neuve, carte d'essai, accéléré %d fois ===" % _acc)
	Engine.physics_ticks_per_second = 60 * _acc
	Engine.max_physics_steps_per_frame = 8 * _acc
	Engine.time_scale = _acc
	_auto = root.get_node("Sauvegarde")
	_joueur_commun = root.get_node("Joueur")
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(PARTIE + suffixe):
			DirAccess.remove_absolute(PARTIE + suffixe)
	_auto.chemin_carnet = "user://pilote_alpha_manches.cfg"
	_auto._automatique = true
	_auto._autre_chemin = PARTIE
	_auto.chemin = PARTIE
	await _ouvrir_la_carte()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	_morts = plan.get("morts", [])
	_oreille.prendre()  # le chargement de la carte n'est pas une étape
	for etape: Dictionary in plan["etapes"]:
		_noter("étape %d, %s : début" % [int(etape["numero"]), etape["titre"]])
		await _jouer_etape(etape)
	_ecrire_la_table()
	_noter("fin du tour : table écrite dans %s" % _chemin_table)
	print("=== fini ===")
	quit(0)


# --- Les étapes -----------------------------------------------------------------

func _jouer_etape(etape: Dictionary) -> void:
	var ligne := {"numero": int(etape["numero"]), "titre": etape["titre"], "id": "", "commencee": "", "finie": "",
		"duree": "", "bloque": "", "erreurs": "", "niveau": 0, "equipement": "", "notes": []}
	var debut := _temps
	if etape.get("type", "quete") == "reveil":
		await _reveil(ligne)
	else:
		var id := _trouver(etape)
		ligne["id"] = id
		if id == "":
			if etape.get("vagues", false):
				ligne["notes"].append("pas de quête : une vague venue seule à la place")
				await _vague_seule(ligne)
			else:
				ligne["bloque"] = "absente du catalogue"
		else:
			_verifier_le_donneur(id, int(etape["numero"]), ligne)
			ligne["commencee"] = _heure(_temps)
			await _jouer_quete(id, ligne)
			if ligne["finie"] != "" and not _mort_faite:
				await _mourir(ligne)
				if _joueur_commun.quetes.situation(id) != "terminee" and _joueur_commun.quetes.nombre_rendues(id) == 0:
					ligne["notes"].append("rejouée après la mort")
					await _jouer_quete(id, ligne)
			if ligne["finie"] != "":
				await _quitter_et_revenir(ligne)
	ligne["duree"] = "%d s" % roundi(_temps - debut) if _temps > debut else ""
	ligne["niveau"] = _personnage().obtenir_niveau()
	ligne["equipement"] = _equipement()
	var erreurs := _oreille.prendre()
	ligne["erreurs"] = str(erreurs.size())
	for texte: String in erreurs:
		_remarques.append("%s : %s (× %d)" % [etape["titre"], texte, erreurs[texte]])
	_lignes.append(ligne)
	_noter("étape %s, %s : %s ; %s ; niveau %d ; %s ; erreurs %s ; %s" % [ligne["numero"], ligne["titre"], _etat(ligne),
		ligne["bloque"], ligne["niveau"], ligne["equipement"], ligne["erreurs"], " ; ".join(PackedStringArray(ligne["notes"]))])
	for texte: String in erreurs:
		_noter("erreur : %s (× %d)" % [texte, erreurs[texte]])
	_ecrire_la_table()  # à chaque étape : un arrêt net laisse ce qui est fait


## La première image : où il est, avec quoi, qui l'attend.
func _reveil(ligne: Dictionary) -> void:
	ligne["commencee"] = _heure(_temps)
	var maelle := _pnj("pnj_villageoise")
	ligne["notes"].append("niveau %d, arme « %s »" % [_personnage().obtenir_niveau(), _personnage().equipement.obtenir("arme")])
	if maelle == null:
		ligne["bloque"] = "Maëlle absente"
	else:
		ligne["notes"].append("Maëlle à %d m" % roundi(_distance(maelle)))
	if _joueur_commun.quetes.total_rendues() > 0 or _personnage().obtenir_niveau() > 1:
		ligne["bloque"] = "partie pas neuve"
	ligne["finie"] = _heure(_temps)


func _trouver(etape: Dictionary) -> String:
	for id: String in etape.get("ids", []):
		if not Catalogue.obtenir_quete(id).is_empty():
			return id
	var voulu := _simple(etape["titre"])
	for definition: Dictionary in Catalogue.lister_quetes():
		if str(definition.get("histoire", "")) in [str(etape["numero"]), str(int(etape["numero"]))] or _simple(definition.get("titre", "")) == voulu:
			return definition["id"]
	return ""


## Une quête ne vient pas de quelqu'un que l'histoire a déjà tué.
func _verifier_le_donneur(id: String, numero: int, ligne: Dictionary) -> void:
	var donneur: String = Catalogue.obtenir_quete(id).get("donneur", "")
	for mort: Dictionary in _morts:
		if numero > int(mort["apres"]) and donneur in mort["pnj"]:
			ligne["bloque"] = "donnée par %s, mort(e) après la quête %d" % [donneur, int(mort["apres"])]


func _simple(texte: String) -> String:
	return texte.to_lower().replace("’", "'").strip_edges()


func _jouer_quete(id: String, ligne: Dictionary) -> void:
	var quetes: GestionnaireQuetes = _joueur_commun.quetes
	var definition := Catalogue.obtenir_quete(id)
	var donneur: String = definition["donneur"]
	var debut := _temps
	if quetes.situation(id) == "a_donner":
		var pnj := _pnj(donneur)
		if pnj == null:
			await _sauter(id, ligne, "donneur « %s » absent de la carte" % donneur)
			return
		await _aller_vers(pnj, 2.5)
		await _parler(pnj, ligne)
		if _dialogue.est_ouvert() and _dialogue.bouton_accepter.visible:
			await _cliquer(_dialogue.bouton_accepter)
			_noter("clic « %s » : %s est %s" % [_dialogue.bouton_accepter.text, id, quetes.situation(id)])
		if quetes.situation(id) == "a_donner":
			await _sauter(id, ligne, "acceptation impossible (dialogue : « %s »)" % _dialogue.texte.text.left(60))
			return
		await _fermer_le_dialogue()
	var objectif: Dictionary = definition["objectif"]
	while quetes.situation(id) == "en_cours":
		if _temps - debut > LIMITE_QUETE_S:
			await _sauter(id, ligne, "objectif à %d / %d après %d s" % [quetes.progres(id), objectif["quantite"], roundi(_temps - debut)])
			return
		match objectif["type"]:
			"tuer":
				var cible := await _ennemi(objectif["cible"])
				if cible == null:
					await _sauter(id, ligne, "aucun ennemi « %s » à tuer" % objectif["cible"])
					return
				var nom := String(cible.name)
				var tue := await _tuer(cible)
				_noter("%s %s : %s %d / %d, niveau %d" % [nom, "tué" if tue else "PAS tué", id, quetes.progres(id),
					objectif["quantite"], _personnage().obtenir_niveau()])
			_:
				await _sauter(id, ligne, "objectif « %s » inconnu du pilote" % objectif["type"])
				return
	if quetes.situation(id) == "a_rendre":
		await _rendre(id, ligne)
	if quetes.situation(id) == "terminee" or quetes.nombre_rendues(id) > 0:
		ligne["finie"] = _heure(_temps)


func _rendre(id: String, ligne: Dictionary) -> void:
	var quetes: GestionnaireQuetes = _joueur_commun.quetes
	var rendues := quetes.nombre_rendues(id)
	var pnj := _pnj(Catalogue.obtenir_quete(id)["donneur"])
	if pnj == null:
		await _sauter(id, ligne, "donneur parti avant le retour")
		return
	for essai in 3:
		await _aller_vers(pnj, 2.5)
		await _parler(pnj, ligne)
		if _dialogue.est_ouvert() and _dialogue.bouton_rendre.visible:
			break
	if not (_dialogue.est_ouvert() and _dialogue.bouton_rendre.visible):
		await _sauter(id, ligne, "pas de bouton « Rendre »")
		return
	await _cliquer(_dialogue.bouton_rendre)
	_noter("clic « Rendre » : %s, choix %s" % [id, "ouvert" if _dialogue.choix.visible else "aucun"])
	if _dialogue.choix.visible:
		var pieces: Array = _dialogue.choix.find_children("*", "BaseButton", true, false).filter(
			func(b: BaseButton) -> bool: return b.is_visible_in_tree() and not b.disabled)
		if pieces.is_empty():
			await _sauter(id, ligne, "choix de la pièce sans bouton")
			return
		await _cliquer(pieces[0])
		var choisi: String = _dialogue.choix.choisi()
		await _cliquer(_dialogue.bouton_prendre)
		ligne["notes"].append("pièce choisie : %s (sur %d)" % [choisi, pieces.size()])
		_noter("clic « Prendre » : %s, sur %s" % [choisi, ", ".join(PackedStringArray(_joueur_commun.quetes.objets_au_choix(id)))])
	if quetes.nombre_rendues(id) == rendues:
		await _sauter(id, ligne, "rendue sans effet (dialogue : « %s »)" % _dialogue.texte.text.left(60))
		return
	_noter("rendue : %s (× %d), niveau %d" % [id, quetes.nombre_rendues(id), _personnage().obtenir_niveau()])
	await _fermer_le_dialogue()


## Une quête bloquée : notée, puis passée comme le ferait un testeur.
func _sauter(id: String, ligne: Dictionary, raison: String) -> void:
	ligne["bloque"] = raison
	_noter("bloquée : %s — %s" % [id, raison])
	await _fermer_le_dialogue()
	if Commandes.existe("quete"):
		var dit := Commandes.executer("/quete passer %s" % id)
		_noter("commande d'essai : /quete passer %s -> %s" % [id, dit])
		ligne["notes"].append("sautée par /quete : %s" % dit.left(60))
	else:
		_joueur_commun.quetes.passer(id)
		_noter("quetes.passer(%s) : %s" % [id, _joueur_commun.quetes.situation(id)])
		_tricher("quête passée par quetes.passer (pas de commande /quete)")
		ligne["notes"].append("sautée par quetes.passer")
	if _joueur_commun.quetes.situation(id) != "terminee" and _joueur_commun.quetes.nombre_rendues(id) == 0:
		ligne["notes"].append("même sautée, pas terminée")


## Les vagues d'aujourd'hui : on attend la suivante au château, et on tue ce qui vient.
func _vague_seule(ligne: Dictionary) -> void:
	var vagues := get_first_node_in_group("vagues")
	if vagues == null:
		ligne["bloque"] = "pas de vagues sur la carte"
		return
	var venus: Array = []
	var noter := func(e: Node3D) -> void: venus.append(e)
	vagues.ennemi_venu.connect(noter)
	var porte := _scene.get_node_or_null("SpawnPoint")
	# Loin du château, elle n'est qu'une liste sans un ennemi en scène (vague_seule.gd) : on l'attend là.
	var reglages: Dictionary = Catalogue.reglages_horloge().get("vague", {})
	var centre: Array = reglages.get("centre", [90, 0])
	var attente := _au_sol(Vector3(float(centre[0]) - 20.0, 0.0, float(centre[1])))
	_tricher("déplacement direct (attendre la vague au château)")
	await _teleporter(attente)
	_noter("attend une vague au château, en %s" % attente)
	var debut := _temps
	while venus.is_empty() and _temps - debut < LIMITE_VAGUE_S:
		await _attendre(2.0)
		_personnage().restaurer_tout()
	if venus.is_empty():
		vagues.ennemi_venu.disconnect(noter)
		ligne["bloque"] = "aucune vague venue en %d s" % roundi(LIMITE_VAGUE_S)
		return
	ligne["commencee"] = _heure(_temps)
	ligne["notes"].append("vague venue à %s" % _heure(_temps))
	_noter("vague venue : %d ennemis" % venus.size())
	await _attendre(10.0)  # qu'ils arrivent tous
	var tues := 0
	while _temps - debut < LIMITE_VAGUE_S + LIMITE_QUETE_S:
		var restants := venus.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())
		if restants.is_empty():
			break
		restants.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
		if await _tuer(restants[0]):
			tues += 1
	vagues.ennemi_venu.disconnect(noter)
	var restants := venus.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())
	ligne["notes"].append("%d tués sur %d venus" % [tues, venus.size()])
	if restants.is_empty():
		ligne["finie"] = _heure(_temps)
	else:
		ligne["bloque"] = "%d ennemis de la vague encore debout" % restants.size()
	if porte != null:
		await _teleporter(porte.global_position)


# --- Sauvegarde, mort -------------------------------------------------------------

func _ouvrir_la_carte() -> void:
	_noter("ouvre la carte d'essai (%s)" % PARTIE)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()


func _attendre_la_carte() -> void:
	for i in 3000:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player") and i > 10:
			break
	await _attendre(1.0)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_pivot = _joueur.get_node("CameraPivot")
	_camera = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	_dialogue = _scene.get_node("Dialogue")


## Ce qui doit tenir d'une ouverture à l'autre.
func _photo() -> Dictionary:
	var d: Dictionary = _joueur_commun.vers_dictionnaire()
	return JSON.parse_string(JSON.stringify({"personnage": d["personnage"], "inventaire": d["inventaire"],
		"pieces": d["pieces"], "quetes": d["quetes"]}))


func _quitter_et_revenir(ligne: Dictionary) -> void:
	_auto.demander_sauvegarde()
	await _attendre(0.5)
	var avant := _photo()
	_noter("sauvée ; quitte pour l'accueil")
	change_scene_to_file(Cartes.ACCUEIL)
	for i in 30:
		await process_frame
	await _ouvrir_la_carte()
	var apres := _photo()
	var ecarts: PackedStringArray = []
	for cle: String in avant:
		if avant[cle] != apres[cle]:
			ecarts.append(cle)
	_noter("rechargée : %s" % ("identique" if ecarts.is_empty() else "différente : " + ", ".join(ecarts)))
	if ecarts.is_empty():
		ligne["notes"].append("sauvée, quittée, rechargée : identique")
	else:
		ligne["bloque"] = (ligne["bloque"] + " ; " if ligne["bloque"] != "" else "") + "rechargée différente : " + ", ".join(ecarts)
		print("    avant : %s\n    après : %s" % [str(avant).left(400), str(apres).left(400)])


## La mort, une fois : ce qui en reste.
func _mourir(ligne: Dictionary) -> void:
	_mort_faite = true
	_auto.demander_sauvegarde()
	await _attendre(0.5)
	var niveau := _personnage().obtenir_niveau()
	var rendues: int = _joueur_commun.quetes.total_rendues()
	var compte_avant: Dictionary = _auto.compte.duplicate(true)
	_tricher("la mort : 100 000 dégâts reçus d'un coup")
	_noter("mort voulue : niveau %d, %d quête(s) rendue(s), compte %s" % [niveau, rendues, str(compte_avant.keys())])
	_joueur.get_node("CombatJoueur").recevoir_degats(100000, true)
	var ancienne := _scene
	for i in 20000:
		await process_frame
		if not is_instance_valid(ancienne) or (get_first_node_in_group("ecran_mort") == null
				and current_scene != null and current_scene != ancienne and current_scene.is_node_ready()):
			break
	await _attendre_la_carte()
	var retour := _scene.get_node_or_null("Player/RetourAuSpawn")
	while retour != null and retour.en_cours():
		await _attendre(0.5)
	var fantomes: int = _auto.compte.get("fantomes", []).size() if _auto.compte.get("fantomes") is Array else 0
	var garde := []
	for cle: String in _auto.compte:
		if _auto.compte[cle] != null and str(_auto.compte[cle]) not in ["{}", "[]", ""]:
			garde.append(cle)
	ligne["notes"].append("mort au niveau %d, %d quête(s) rendue(s) → niveau %d, %d rendue(s) ; reste : %s ; fantômes %d" % [
		niveau, rendues, _personnage().obtenir_niveau(), _joueur_commun.quetes.total_rendues(),
		", ".join(garde) if not garde.is_empty() else "rien", fantomes])
	_noter(ligne["notes"][-1])
	if compte_avant.get("coffre") != null and compte_avant.get("coffre") != _auto.compte.get("coffre"):
		ligne["bloque"] = "coffre personnel changé par la mort"


# --- Gestes ---------------------------------------------------------------------

func _personnage() -> Personnage:
	return _joueur_commun.personnage


func _equipement() -> String:
	var portes: Dictionary = _personnage().equipement.portes()
	var mots: PackedStringArray = []
	for place: String in portes:
		mots.append("%s %s" % [place, portes[place]])
	return ", ".join(mots)


func _pnj(id: String) -> Node3D:
	for pnj in get_nodes_in_group("pnj_amicaux"):
		if pnj.get("id_pnj") == id and pnj.is_inside_tree():
			return pnj
	return null


func _ennemi(cible: String) -> Node3D:
	for essai in 60:
		var meilleur: Node3D = null
		for e in get_nodes_in_group("ennemis"):
			if not e.has_method("est_vivant") or not e.est_vivant():
				continue
			var donnees = e.get("donnees")
			var famille: String = donnees.get("famille", "") if donnees is Dictionary else ""
			if cible in [famille, e.get("id_pnj")] and (meilleur == null or _distance(e) < _distance(meilleur)):
				meilleur = e
		if meilleur != null:
			return meilleur
		if essai == 0:
			var depart := _scene.get_node_or_null("SpawnPoint")
			if depart != null:
				await _teleporter(depart.global_position)
		await _attendre(2.0)
	return null


func _touche(code: Key, enfoncee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)


func _appuyer(code: Key) -> void:
	_touche(code, true)
	await process_frame
	_touche(code, false)
	await process_frame
	await process_frame


func _souris(ou: Vector2, bouton := MOUSE_BUTTON_NONE, enfonce := false) -> void:
	if bouton == MOUSE_BUTTON_NONE:
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = ou
		root.push_input(mouvement, true)
		return
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.position = ou
	clic.pressed = enfonce
	root.push_input(clic, true)


func _clic(ou: Vector2, bouton: MouseButton) -> void:
	_souris(ou)
	await process_frame
	await process_frame
	_souris(ou, bouton, true)
	await process_frame
	_souris(ou, bouton, false)
	await process_frame
	await process_frame


func _cliquer(cible: Control) -> void:
	await process_frame
	await _clic(cible.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _viser(cible: Node3D) -> void:
	var vers := cible.global_position - _joueur.global_position
	_pivot.rotation.y = atan2(-vers.x, -vers.z)
	_pivot.aligner_le_heros()
	await _attendre(0.2)


func _parler(pnj: Node3D, ligne: Dictionary) -> void:
	for essai in 3:
		await _viser(pnj)
		await _clic(_camera.unproject_position(pnj.global_position + Vector3(0.0, 1.2, 0.0)), MOUSE_BUTTON_RIGHT)
		if _dialogue.est_ouvert():
			return
		await _aller_vers(pnj, 1.8)
	_tricher("dialogue ouvert sans clic (le clic droit n'a pas pris)")
	_noter("clic droit sans effet sur %s, à %.1f m : dialogue ouvert directement" % [pnj.name, _distance(pnj)])
	ligne["notes"].append("dialogue ouvert sans clic")
	_dialogue._ouvrir(pnj)
	await process_frame


func _fermer_le_dialogue() -> void:
	if _dialogue != null and is_instance_valid(_dialogue) and _dialogue.est_ouvert():
		await _appuyer(KEY_ESCAPE)
		if _dialogue.est_ouvert():
			_dialogue.fermer()


## Avance avec W, tourné vers la cible ; de loin, posé à 6 m d'abord.
func _aller_vers(cible: Node3D, distance: float, limite := 30.0) -> bool:
	if is_instance_valid(cible) and _distance(cible) > LOIN_M:
		var vers := _joueur.global_position - cible.global_position
		_tricher("déplacement direct (plus de %d m)" % roundi(LOIN_M))
		await _teleporter(cible.global_position + Vector3(vers.x, 0.0, vers.z).normalized() * 6.0)
	var ecoule := 0.0
	_touche(KEY_W, true)
	while is_instance_valid(cible) and _distance(cible) > distance and ecoule < limite:
		var vers := cible.global_position - _joueur.global_position
		_pivot.rotation.y = atan2(-vers.x, -vers.z)
		_pivot.aligner_le_heros()
		await physics_frame
		ecoule += 1.0 / 60.0
		_temps += 1.0 / 60.0
	_touche(KEY_W, false)
	await physics_frame
	return is_instance_valid(cible) and _distance(cible) <= distance


## Posé à côté, tourné vers lui, W puis 1, soigné entre deux coups.
func _tuer(cible: Node3D) -> bool:
	_tricher("combat raccourci : posé à côté, soigné à chaque coup")
	for essai in 8:
		if not is_instance_valid(cible) or not cible.est_vivant():
			break
		await _teleporter(cible.global_position + Vector3(0.0, 0.0, 2.5).rotated(Vector3.UP, essai * TAU / 8.0))
		for coup in 12:
			if not is_instance_valid(cible) or not cible.est_vivant():
				break
			await _viser(cible)
			await _aller_vers(cible, 1.4, 2.0)
			_personnage().restaurer_tout()
			await _appuyer(KEY_1)
			await _attendre(0.6)
	return not is_instance_valid(cible) or not cible.est_vivant()


## Une ligne au journal du pilote : heure de jeu, place du héros, ce qui arrive.
func _noter(texte: String) -> void:
	_ecrire("pilote", texte)
	root.get_node("Debug").noter("pilote", texte)


func _sur_ligne_notee(texte: String) -> void:
	if not texte.begins_with("[pilote]"):
		_ecrire("jeu", texte)


func _ecrire(qui: String, texte: String) -> void:
	var ou := ""
	if is_instance_valid(_joueur) and _joueur.is_inside_tree():
		var p := _joueur.global_position
		ou = " (%.0f, %.0f, %.0f)" % [p.x, p.y, p.z]
	var ligne := "[%s%s] %s : %s" % [_heure(_temps), ou, qui, texte]
	if qui == "pilote":
		print(ligne)
	if _journal != null:
		_journal.store_line(ligne)
		_journal.flush()


func _tricher(quoi: String) -> void:
	_triches[quoi] = _triches.get(quoi, 0) + 1


## Le sol sous ce point, ou le point lui-même.
func _au_sol(ou: Vector3) -> Vector3:
	var espace := _joueur.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(ou.x, 200.0, ou.z), Vector3(ou.x, -50.0, ou.z))
	rayon.exclude = [_joueur.get_rid()]
	var touche := espace.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else ou


func _teleporter(ou: Vector3) -> void:
	_joueur.global_position = ou + Vector3(0.0, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	await _attendre(0.3)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60):
		await physics_frame
	_temps += secondes


func _distance(cible: Node3D) -> float:
	var vers := cible.global_position - _joueur.global_position
	return Vector2(vers.x, vers.z).length()


func _heure(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


# --- La table ---------------------------------------------------------------------

func _etat(ligne: Dictionary) -> String:
	if ligne["bloque"] == "absente du catalogue":
		return "absente"
	if ligne["bloque"] != "":
		return "BLOQUÉE"
	return "finie" if ligne["finie"] != "" else "pas finie"


func _ecrire_la_table() -> void:
	var t: PackedStringArray = []
	t.append("# Alpha : un joueur automatique joue l'histoire")
	t.append("")
	t.append("Partie neuve sur la carte d'essai, %s, accéléré %d fois (outils/pilote_alpha.gd). Durées en secondes de jeu." % [
		Time.get_datetime_string_from_system(false, true), _acc])
	t.append("")
	t.append("| N° | Quête | Id | État | Commencée | Finie | Durée | Ce qui a bloqué | Erreurs | Niveau | Équipement | Notes |")
	t.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
	for l: Dictionary in _lignes:
		t.append("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %d | %s | %s |" % [l["numero"], l["titre"], l["id"], _etat(l),
			l["commencee"], l["finie"], l["duree"], l["bloque"], l["erreurs"], l["niveau"], l["equipement"],
			" ; ".join(PackedStringArray(l["notes"]))])
	var finies := _lignes.filter(func(l: Dictionary) -> bool: return _etat(l) == "finie").size()
	var absentes := _lignes.filter(func(l: Dictionary) -> bool: return _etat(l) == "absente").size()
	t.append("")
	t.append("**%d étapes finies, %d bloquées, %d absentes, sur %d.**" % [finies, _lignes.size() - finies - absentes, absentes, _lignes.size()])
	t.append("")
	t.append("## Triches du pilote")
	for quoi: String in _triches:
		t.append("- %s : %d fois" % [quoi, _triches[quoi]])
	t.append("")
	t.append("## Erreurs de script et du moteur")
	if _remarques.is_empty():
		t.append("- aucune")
	for r in _remarques:
		t.append("- " + r.replace("|", "/"))
	var texte := "\n".join(t) + "\n"
	var fichier := FileAccess.open(_chemin_table, FileAccess.WRITE)
	if fichier != null:
		fichier.store_string(texte)
		fichier.close()
	if _lignes.size() > 0 and _lignes.size() == _derniere_taille():
		print(texte)


func _derniere_taille() -> int:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	return plan["etapes"].size()
