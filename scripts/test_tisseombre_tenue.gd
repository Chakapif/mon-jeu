extends SceneTree
## =============================================================================
## test_tisseombre_tenue.gd — Rien de prêté : le Tisseombre joue avec l'équipement du joueur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tisseombre_tenue.gd

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const PARTIE := "user://essai_tenue_%d.json"
## Ce qu'il porte avant : un arc, une vraie armure, un bouclier, un anneau.
const SIENS := {"arme": "arc:rare:20", "torse": "cuirasse:epique:30", "casque": "casque", "anneau_1": "anneau_vie:rare:10"}

var _echecs := 0
var _banc := BancCombat.new()
var _donnees: Node
var _p: Personnage
var _t: Node
var _facons: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== La tenue du Tisseombre ===")
	root.add_child(_banc)
	_donnees = root.get_node("Joueur")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte ne se recharge pas au milieu
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_donnees.relire_donnees()
	await _banc.ouvrir("essai")
	_facons = _banc.scene.get_node("FaconsDeJouer")
	_t = _facons.get_node("Tisseombre")
	await _preter()
	await _tirer()
	await _enlever()
	await _mourir()
	await _tout_perdre()
	await _enregistrer()
	await _fermer()
	await _la_sienne()
	await _quitter()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils ------------------------------------------------------------------------

## Le héros avec ses objets à lui, au complet. [param prendre] : puis le Tisseombre.
func _nouveau(prendre := true, siens := SIENS) -> Node3D:
	_facons.rendre()
	await _banc.vider("arc")
	_p = _donnees.personnage
	_p.immortel = false
	_p.repit = false
	for place: String in Equipement.emplacements():
		_p.equipement.retirer_objet(place)
	for place: String in siens:
		if Catalogue.obtenir_objet(siens[place]).is_empty():
			push_error("test_tisseombre_tenue.gd : objet inconnu " + siens[place])
		_p.equipement.equiper_objet(place, siens[place])
	_p.restaurer_tout()
	var ennemi: Node3D = _banc.poser(Vector3(0.0, 0.0, 8.0))
	_banc.choisir(ennemi)
	await _banc.images(3)
	if prendre:
		var refus: String = _facons.prendre("tisseombre")
		if refus != "":
			_verifier(false, "il se prend : " + refus)
		await _banc.images(3)
	return ennemi


func _vus() -> Array:
	return ["arme", "torse", "casque", "bouclier"].map(func(place: String) -> String:
		return _p.equipement.obtenir(place).get_slice(":", 0))


## Vrai s'il porte exactement [param siens], sans rien de prêté.
func _comme_avant(siens := SIENS) -> bool:
	return not _p.equipement.est_pretee() and _p.equipement.vers_dictionnaire() == siens \
		and siens.keys().all(func(place: String) -> bool: return _p.equipement.obtenir(place) == siens[place])


func _sac() -> Dictionary:
	return _donnees.inventaire.vers_dictionnaire().duplicate()


# --- Les parties ----------------------------------------------------------------------

func _preter() -> void:
	print("\n-- Prendre, puis revenir : ses objets à lui --")
	await _nouveau(false)
	var sac := _sac()
	var points: Dictionary = _donnees.talents.vers_dictionnaire().duplicate(true)
	_facons.prendre("tisseombre")
	await _banc.images(3)
	_verifier(_comme_avant() and _sac() == sac, "rien de prêté, rien d'enlevé : %s" % [_p.equipement.vers_dictionnaire()])
	_verifier(_donnees.tire(), "son arc à lui tire")
	_facons.rendre()
	await _banc.images(3)
	_verifier(_comme_avant() and _sac() == sac, "rendu : toujours les siens")
	_verifier(_donnees.talents.vers_dictionnaire() == points, "ses talents n'ont pas bougé")


func _tirer() -> void:
	print("\n-- L'attaque automatique --")
	var loin: Node3D = await _nouveau()
	_banc.choisir(loin, true)
	var fleches := 0
	for i in 180:
		await physics_frame
		fleches = maxi(fleches, get_nodes_in_group("projectiles_joueur").size())
	_verifier(fleches > 0, "de loin, son arc tire comme d'habitude (%d flèches en vol au plus)" % fleches)


func _enlever() -> void:
	print("\n-- Changer d'arme en Tisseombre --")
	await _nouveau()
	_donnees.inventaire.ajouter("epee", 1)
	_verifier(_donnees.refus_d_equiper("epee") == "" and _donnees.equiper("arme", "epee"), "une épée du sac s'équipe, comme sans lui")
	_verifier(_p.equipement.obtenir("arme").get_slice(":", 0) == "epee" and not _p.equipement.est_pretee(), "elle est dans sa main, à lui")
	_facons.rendre()
	_donnees.inventaire.retirer(SIENS["arme"], 1)


func _mourir() -> void:
	print("\n-- Mourir --")
	await _nouveau()
	var sac := _sac()
	_banc.combat.tuer(true, "essai")
	await _banc.images(5)
	_verifier(_facons.en_cours == "" and _comme_avant() and _sac() == sac, "mort : il retrouve les siens, le sac n'a pas bougé")
	while _banc.joueur.get_node("RetourAuSpawn").en_cours():
		await physics_frame
	await _banc.secondes(1.0)
	_verifier(_comme_avant(), "et revenu à la vie aussi")


# La règle de la carte d'essai : la mort prend l'équipement. Celle du Tisseombre n'en fait pas
# plus, et ce qu'il prêtait n'est jamais donné.
func _tout_perdre() -> void:
	print("\n-- La mort qui prend tout --")
	await _nouveau()
	_donnees.perdre_l_equipement()
	_facons.rendre()
	var tout: Array = _p.equipement.vers_dictionnaire().values() + _sac().keys()
	_verifier(not tout.any(func(cle: String) -> bool: return cle.get_slice(":", 0) in ["robe_magicien", "chapeau_magicien", "livre_magicien"]),
		"rien de prêté ne reste au joueur : %s" % [_p.equipement.vers_dictionnaire()])


func _enregistrer() -> void:
	print("\n-- Enregistrer et relire --")
	await _nouveau()
	var sac := _sac()
	_relire()
	await _banc.images(5)
	_p = _donnees.personnage
	_verifier(_facons.en_cours == "" and _comme_avant() and _sac() == sac, "une partie enregistrée en Tisseombre se rouvre avec les siens : %s" % [_p.equipement.vers_dictionnaire()])


# Écrit une vraie partie, à côté de celle du jeu, puis la relit.
func _relire() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = PARTIE % OS.get_process_id()
	_verifier(sauvegarde.sauvegarder(_banc.joueur.global_position, _donnees), "la partie s'écrit")
	var lu: Dictionary = sauvegarde.charger(_donnees)
	_verifier(lu["reussite"], "et se relit")
	DirAccess.remove_absolute(sauvegarde.chemin)
	sauvegarde.chemin = chemin


func _fermer() -> void:
	print("\n-- Fermer le jeu --")
	await _nouveau()
	var sac := _sac()
	root.get_node("Sauvegarde").bientot_fermee.emit()  # ce que fait la croix de la fenêtre
	_relire()
	await _banc.images(5)
	_p = _donnees.personnage
	_verifier(_comme_avant() and _sac() == sac, "le jeu fermé puis rouvert : les siens, et le même sac")


func _la_sienne() -> void:
	print("\n-- Un bâton déjà à lui --")
	var siens := {"arme": "baton:legendaire:60:intelligence", "torse": "robe_magicien:legendaire:60:agilite"}
	await _nouveau(true, siens)
	_verifier(_comme_avant(siens), "il garde son bâton et sa robe, avec leurs enchantements")
	_facons.rendre()
	_verifier(_comme_avant(siens), "et les garde ensuite")


# En dernier : la carte d'essai n'existe plus ensuite.
func _quitter() -> void:
	print("\n-- Changer de carte --")
	await _nouveau()
	await _banc.ouvrir("jeu")
	_p = _donnees.personnage
	_verifier(not _p.equipement.est_pretee() and _p.equipement.a_lui("arme") == SIENS["arme"], "les siens l'attendent sur l'autre carte : %s" % [_p.equipement.vers_dictionnaire()])
