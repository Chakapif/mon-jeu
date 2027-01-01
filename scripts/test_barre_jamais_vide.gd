extends SceneTree
## =============================================================================
## test_barre_jamais_vide.gd — La barre du héros ne se vide jamais, quoi qu'on fasse
## =============================================================================
##   godot --headless --path . -s res://scripts/test_barre_jamais_vide.gd
## Carte d'essai. Héros, Tisseombre (/facon : rien de prêté), fusil (une barre prêtée), dans
## les deux sens, avec à chaque étape la partie écrite puis relue dans un fichier. /barre
## refusée pendant un prêt, la mort, une partie déjà abîmée (barre vide, son plus ancien
## rangement plein) qui se répare à l'ouverture, une case vidée exprès qui reste vide.

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Rangement := preload("res://scripts/rangement_sorts.gd")
const CHEMIN := "user://test_barre_jamais_vide.json"
const CARNET := "user://test_barre_jamais_vide_carnet.json"
## La barre d'avant, dans la partie abîmée.
const D_AVANT := ["coup_puissant", "fleche_explosive", "tir_en_eventail", "dash", "blocage", "pluie_fleches_elfe"]

var _echecs := 0
var _donnees: Node
var _sorts: CarnetSorts
var _facons: Node
var _carte: Node
var _lignes: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== La barre ne se vide jamais ===")
	var auto: Node = root.get_node("Sauvegarde")
	auto.actif = false
	auto.chemin_carnet = CARNET
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_carte = current_scene
	_donnees = root.get_node("Joueur")
	_sorts = _donnees.personnage.sorts
	_facons = _carte.get_node_or_null("FaconsDeJouer")
	_verifier(_facons != null, "la carte d'essai a ses façons de jouer")
	BancTalents.savoir(_donnees)  # une barre pleine, à garder
	_donnees.personnage.gagner_niveaux(59)
	_carte.get_node("Player/Regeneration").avancer_temps(30.0)
	await _images()
	var heros := _barre()
	_verifier(not "" in heros or heros.filter(func(s: String) -> bool: return s != "").size() >= 4, "le héros a sa barre : %s" % [heros])
	await _relire("héros")
	_verifier(_barre() == heros, "relue : la même %s" % [_barre()])
	if _facons != null:
		await _tisseombre_puis_fusil(heros)
	await _barre_refusee_pendant_un_pret()
	await _la_mort()
	await _partie_abimee()
	await _case_videe_expres()
	_ranger()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Les passages ---------------------------------------------------------------

func _tisseombre_puis_fusil(heros: Array) -> void:
	print("-- Héros -> Tisseombre -> fusil -> Tisseombre -> héros --")
	var tisse: Node = _facons.get_node_or_null("Tisseombre")
	if tisse != null:
		_lignes.clear()
		_verifier(_facons.prendre("tisseombre") == "", "/facon tisseombre")
		await _images()
		_verifier(_garde(heros), "Tisseombre : ses sorts restent à leur case dans sa vraie barre %s" % [_sorts.barre_a_lui()])
		var t: RefCounted = _donnees.talents
		for talent: Dictionary in t.talents("tisseombre"):
			if t.refus(talent["id"]) == "":
				t.mettre(talent["id"])
		await _images()
		_verifier(_garde(heros), "des points dans l'onglet Tisseombre : sa vraie barre gardée %s" % [_sorts.barre_a_lui()])
		await _relire("Tisseombre")
		_verifier(_garde(heros) and not _sorts.est_pretee(), "relue en Tisseombre : en héros, sa barre gardée %s" % [_barre()])
		_facons.prendre("tisseombre")
		await _images()
	var avec_tisse := _sorts.barre_a_lui()
	_lignes.clear()
	_verifier(_facons.prendre("soldat") == "", "le fusil, pris directement")
	await _images(10)
	_verifier(_sorts.barre_a_lui() == avec_tisse, "fusil en main : la vraie barre ne bouge pas %s" % [_sorts.barre_a_lui()])
	_verifier(_lignes.any(func(l: String) -> bool: return "barre prêtée" in l), "au journal, le prêt et ses cases")
	var ecrite: Dictionary = _donnees.vers_dictionnaire()
	_verifier(ecrite["personnage"]["sorts"]["barre"] == avec_tisse, "la partie écrite garde la vraie barre, pas la prêtée")
	if tisse != null:
		_verifier(_facons.prendre("tisseombre") == "", "du fusil au Tisseombre")
		await _images(10)
		_verifier(_sorts.barre_a_lui() == avec_tisse, "sa vraie barre ne bouge pas %s" % [_sorts.barre_a_lui()])
		_verifier(_facons.prendre("soldat") == "", "et de nouveau le fusil")
		await _images(10)
	await _relire("fusil")
	_verifier(_sorts.barre_a_lui() == avec_tisse, "relue avec le fusil : sa vraie barre %s" % [_sorts.barre_a_lui()])
	_facons.rendre("essai")
	await _images(10)
	_verifier(_sorts.barre_a_lui() == avec_tisse, "revenu au héros : sa barre %s" % [_sorts.barre_a_lui()])
	_verifier(_lignes.any(func(l: String) -> bool: return "barre rendue" in l), "au journal, le rendu et ses cases")
	await _relire("héros, après")
	_verifier(_sorts.barre_a_lui() == avec_tisse, "relue : la même %s" % [_sorts.barre_a_lui()])


func _barre_refusee_pendant_un_pret() -> void:
	print("-- /barre pendant un prêt --")
	var vraie := _sorts.barre_a_lui()
	_sorts.preter(["", "", "", "", "", ""])
	var dit: Dictionary = Rangement.meilleurs(_donnees)
	_verifier(not dit.get("ok", true) or _sorts.barre_a_lui() == vraie, "/barre meilleurs ne range pas la vraie sur la prêtée : %s" % [dit])
	_sorts.ranger(["", "", "", "", "", ""])
	_verifier(_sorts.barre_a_lui() == vraie, "ranger pendant un prêt ne la vide pas %s" % [_sorts.barre_a_lui()])
	_sorts.rendre()
	await _images()


func _la_mort() -> void:
	print("-- La mort, sans perdre la partie --")
	BancTalents.savoir(_donnees)
	var vraie := _barre()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_donnees.personnage.immortel = false
	var combat: Node = _carte.get_node("Player/CombatJoueur")
	if _facons != null:
		_facons.prendre("soldat")
		await _images(10)
	combat.tuer(true, "essai")
	await _images(10)
	BancTalents.savoir(_donnees)  # la carte a pu se rouvrir, ses données avec elle
	_verifier(_sorts.barre_a_lui() == vraie, "mort, fusil en main : sa barre reste %s" % [_sorts.barre_a_lui()])
	await _relire("mort")
	_verifier(_sorts.barre_a_lui() == vraie, "et relue %s" % [_sorts.barre_a_lui()])


# --- Les parties abîmées --------------------------------------------------------

# Comme une partie d'une version d'avant, abîmée par un prêt : six cases vides, tous ses sorts
# « sortis » de la barre, pas de copie, son plus ancien rangement plein ; le soin appris, dix
# points dans l'onglet Tisseombre, niveau 60.
func _partie_abimee() -> void:
	print("-- Une partie déjà abîmée --")
	BancTalents.savoir(_donnees)
	_donnees.reinitialiser()
	_donnees.personnage.gagner_niveaux(59)
	_carte.get_node("Player/Regeneration").avancer_temps(30.0)  # la mort d'avant : il se croit au combat
	var t: RefCounted = _donnees.talents
	t.mettre("soin")
	var mis := 0
	for talent: Dictionary in t.talents("tisseombre"):
		if mis < 10 and t.refus(talent["id"]) == "" and t.mettre(talent["id"]):
			mis += 1
	_verifier(mis == 10, "dix points dans l'onglet Tisseombre (%d)" % mis)
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	var sorts: Dictionary = partie["personnage"]["sorts"]
	var connus: Array = sorts["connus"]
	sorts["barre"] = ["", "", "", "", "", ""]
	sorts["hors_barre"] = connus.duplicate()
	sorts.erase("bonne_barre")
	partie["rangements"] = [{"barre": D_AVANT, "dehors": [], "talents": []}]
	_lignes.clear()
	_donnees.charger_dictionnaire(partie)
	await _images()
	var barre := _barre()
	_verifier(not "" in barre, "ouverte : plus une case vide %s" % [barre])
	_verifier(D_AVANT.all(func(s: String) -> bool: return s == "" or not s in connus or barre.find(s) == D_AVANT.find(s)),
		"les sorts d'avant qu'il sait encore reprennent leur case, dans le même ordre %s" % [barre])
	_verifier("soin" in barre and barre.any(func(s: String) -> bool: return s in ["trait_du_vide", "malediction", "dernier_mot", "forme_du_vide", "dispersion"]),
		"puis les autres, appris : %s" % [barre])
	_verifier(_lignes.any(func(l: String) -> bool: return "barre remise" in l), "au journal, la barre remise")
	var annonce: Node = _carte.get_node("Hud").annonce_talents
	annonce.rafraichir()
	_verifier(annonce.visible and "barre de sorts est remise" in annonce.texte.text, "une phrase à l'écran : « %s »" % annonce.texte.text)
	await _relire("réparée")
	_verifier(_barre() == barre and not _lignes.any(func(l: String) -> bool: return l.count("barre remise") > 1),
		"relue : rien à refaire %s" % [_barre()])


func _case_videe_expres() -> void:
	print("-- Une case vidée exprès --")
	var sorti: String = _barre()[1]
	_sorts.ecarter_de_la_barre(1)
	_verifier(_barre()[1] == "", "la case 2 vidée par le joueur")
	_lignes.clear()
	await _relire("case vidée")
	_verifier(not sorti in _barre() and not _lignes.any(func(l: String) -> bool: return "barre remise" in l and sorti in l),
		"relue : %s ne revient pas de lui-même %s" % [sorti, _barre()])
	# Une partie d'avant la copie, avec un vieux rangement où ce sort avait sa case.
	var avant := _barre()
	var pleine := avant.duplicate()
	pleine[1] = sorti
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	partie["personnage"]["sorts"].erase("bonne_barre")
	partie["rangements"] = [{"barre": pleine, "dehors": [], "talents": []}]
	_donnees.charger_dictionnaire(partie)
	await _images()
	_verifier(_barre() == avant, "une partie d'avant, saine : la case vidée exprès reste vide %s" % [_barre()])


# --- Outils ---------------------------------------------------------------------

func _barre() -> Array:
	return _sorts.obtenir_barre()


# Chaque sort de [param heros] encore appris est à sa case.
func _garde(heros: Array) -> bool:
	var vraie := _sorts.barre_a_lui()
	for i in heros.size():
		if heros[i] != "" and _sorts.a_appris(heros[i]) and vraie[i] != heros[i]:
			return false
	return true


# Écrite dans un fichier, le jeu fermé, puis rouverte.
func _relire(etape: String) -> void:
	var auto: Node = root.get_node("Sauvegarde")
	var ancien: String = auto.chemin
	auto.chemin = CHEMIN
	var ecrit: bool = auto.sauvegarder(_carte.get_node("Player").global_position, _donnees)
	var relu: bool = auto.charger(_donnees).get("reussite", false)
	auto.chemin = ancien
	await _images(5)
	_verifier(ecrit and relu, "%s : écrite et relue" % etape)


func _ranger() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file()) or fichier.begins_with(CARNET.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


func _images(n := 3) -> void:
	for i in n:
		await process_frame
