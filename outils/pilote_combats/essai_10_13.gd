extends SceneTree
## =============================================================================
## essai_10_13.gd — Essai ciblé d'un pilote de combat des quêtes 10 à 13
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_combats/essai_10_13.gd -- quete=13 [acc=4]
##     [journal=res://essai_pilote_q13.txt] [commit=abc1234]
##   … -- charger : seulement compiler les scripts du dossier et créer les modules (dix secondes)
## Il trouve des pannes ; il ne prouve jamais que la quête marche.
##
## CE QUI EST FABRIQUÉ, et pourquoi (dit aussi en tête de la sortie) :
##   - une partie neuve dans son propre fichier (user://essai_pilote_combats.json) ;
##   - l'arbalète commune de niveau 1 en main (la façon « arbalète d'abord » ; choix provisoire :
##     la partie neuve donne la dague rouillée, l'arbalète vient d'un marchand ou d'un coffre) ;
##   - les pièces des quêtes d'avant, une par quête (« donne » des fiches), fabriquées par le jeu
##     (pieces_des_quetes.gd) au niveau de début de leur quête, jamais plus haut, et mises :
##     c'est ce qu'un joueur a, sans hasard ; les armes suivent l'arbalète tenue ;
##   - aucun point de talent dépensé, aucune potion, aucun objet trouvé en route (moins fort
##     qu'un vrai joueur : un combat perdu ici n'est pas encore une panne).
## LES COMMANDES, et pourquoi :
##   - /histoire N : les quêtes d'avant faites, la mémoire du monde, le niveau de la fiche ;
##   - /histoire_passer pour les étapes « parler » et « aller » d'avant le combat : le pilote
##     de l'alpha les sait, ce n'est pas ce qu'on essaie ici.
## OÙ IL S'ARRÊTE : l'étape de combat finie, le héros mort (la partie est perdue pour un joueur),
## ou le temps du module passé. Puis une ligne « TABLEAU | … ».
## Le journal (journal=) a chaque geste du pilote et chaque ligne du jeu (Debug.ligne_notee),
## avec l'heure de jeu et la place du héros. Une erreur de script arrête l'essai, en rouge.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Butin := preload("res://scripts/butin.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const PARTIE := "user://essai_pilote_combats.json"
## Les étapes de combat de chaque quête (le reste est passé par /histoire_passer).
## Par quête : son identifiant, son module, et l'étape où l'essai s'arrête gagné ("" : la quête
## finie). Les étapes que le module ne sait pas (sait(cle) faux) passent par /histoire_passer.
const ESSAIS := {
	10: {"quete": "10_les_dix_vagues", "module": "res://outils/pilote_combats/10_les_dix_vagues.gd", "fin": "10_les_dix_vagues/noms"},
	11: {"quete": "11_la_nuit_du_grand_siege", "module": "res://outils/pilote_combats/11_la_nuit_du_grand_siege.gd", "fin": ""},
	12: {"quete": "12_le_visiteur", "module": "res://outils/pilote_combats/12_le_visiteur.gd", "fin": ""},
	13: {"quete": "13_la_dame_du_lac", "module": "res://outils/pilote_combats/13_la_dame_du_lac.gd", "fin": ""},
}
const ESSAI_MAX_S := 4000.0

var _acc := 4
var _quete := 13
var _chemin_journal := ""
var _journal: FileAccess
var _oreille := Oreille.new()
var _temps := 0.0           # secondes de jeu (le module y ajoute les siennes)
var _heros: CharacterBody3D
var _erreurs := 0
var _commit := ""
var _charger_seulement := false


class Oreille extends Logger:
	var _verrou := Mutex.new()
	var _vues: Array[String] = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_editeur: bool, genre: int, _piles: Array[ScriptBacktrace]) -> void:
		if genre == ERROR_TYPE_WARNING:
			return
		_verrou.lock()
		_vues.append("%s (%s:%d)" % [raison if raison != "" else code, fichier, ligne])
		_verrou.unlock()

	func prendre() -> Array[String]:
		_verrou.lock()
		var vues := _vues
		_vues = []
		_verrou.unlock()
		return vues


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("quete="):
			_quete = int(mot.substr(6))
		elif mot.begins_with("acc="):
			_acc = maxi(1, int(mot.substr(4)))
		elif mot == "charger":
			_charger_seulement = true
		elif mot.begins_with("commit="):
			_commit = mot.substr(7)
		elif mot.begins_with("journal="):
			_chemin_journal = mot.substr(8)
	if _chemin_journal == "":
		_chemin_journal = "res://essai_pilote_q%02d.txt" % _quete
	_journal = FileAccess.open(_chemin_journal, FileAccess.WRITE)
	OS.add_logger(_oreille)
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _ecrire("jeu", texte))
	if _charger_seulement:
		_charger()
		return
	if not ESSAIS.has(_quete):
		_finir("PILOTE", "aucun module pour la quête %d (connues : %s)" % [_quete, ESSAIS.keys()])
		return
	var essai: Dictionary = ESSAIS[_quete]
	_dire("=== Essai ciblé, quête %d : %s, joué par %s ===" % [_quete, essai["quete"], essai["module"]])
	_dire("FABRIQUÉ : partie neuve à part (%s) ; arbalète commune niveau 1 en main ; pièces des quêtes 1 à %d au niveau de début de chacune, mises ; aucun talent, aucune potion" % [PARTIE, _quete - 1])
	_dire("COMMANDES : /histoire %d (quêtes d'avant, mémoire, niveau de la fiche) ; /histoire_passer pour chaque étape que le module ne joue pas (parler, aller, choisir : celles du pilote de l'alpha)" % _quete)
	_dire("ARRÊT : %s, héros mort, une étape que le module laisse telle quelle, ou %d s de jeu" % [
		"l'étape " + essai["fin"] if essai["fin"] != "" else "la quête finie", roundi(ESSAI_MAX_S)])
	Engine.physics_ticks_per_second = 60 * _acc
	Engine.max_physics_steps_per_frame = 8 * _acc
	Engine.time_scale = _acc
	var sauvegarde := root.get_node("Sauvegarde")
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(PARTIE + suffixe):
			DirAccess.remove_absolute(PARTIE + suffixe)
	sauvegarde.chemin_carnet = "user://essai_pilote_combats_manches.cfg"
	sauvegarde._automatique = true
	sauvegarde._autre_chemin = PARTIE
	sauvegarde.chemin = PARTIE
	if ResourceLoader.exists("res://scripts/horloge_du_monde.gd"):
		load("res://scripts/horloge_du_monde.gd").imposee = 1  # elle tourne, comme pour un joueur
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 3000:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player") and i > 10:
			break
	await _attendre(1.0)
	_heros = current_scene.get_node("Player")
	var histoire := root.get_node_or_null("Histoire")
	if histoire == null or histoire.get("deroulement") == null:
		_finir("JEU", "pas de système histoire sur la carte d'essai")
		return
	_fabriquer(histoire.deroulement)
	_dire("commande : %s" % Commandes.executer("/histoire %d" % _quete))
	await _attendre(2.0)
	var personnage: Personnage = root.get_node("Joueur").personnage
	_dire("départ : niveau %d, vie %d, équipement : %s" % [personnage.obtenir_niveau(),
		_heros.get_node("StatsVitales").pv_max, _equipement()])
	var module = load(essai["module"]).new()
	module.noter = func(texte: String) -> void: _ecrire("pilote", texte)
	_surveiller()
	var der = histoire.deroulement
	var debut := _temps
	var passees := 0
	var jouees := 0
	var etat := ""
	var mort := false
	while _temps - debut < ESSAI_MAX_S:
		var cle: String = der.cle_de_l_etape()
		if not cle.begins_with(essai["quete"] + "/") or cle == essai["fin"]:
			etat = "gagné (étape %s)" % (cle if cle != "" else "aucune")
			break
		if not module.sait(cle):
			passees += 1
			if passees > 20:
				etat = "bloqué : plus de 20 étapes passées, en cours %s" % cle
				break
			_dire("étape %s : pas au module, /histoire_passer → %s" % [cle, Commandes.executer("/histoire_passer")])
			await _attendre(1.5)
			continue
		jouees += 1
		var dit: String = await module.jouer(self, cle, der.etape_en_cours())
		if _erreurs > 0:
			return
		var bilan: Dictionary = module.get("bilan") if module.get("bilan") is Dictionary else {}
		_dire("module, étape %s : %s" % [cle, dit])
		_dire("bilan : %s" % JSON.stringify(bilan))
		if bilan.get("mort", false) or not _heros_vivant():
			mort = true
			etat = "perdu : héros mort à l'étape %s" % cle
			break
		if der.cle_de_l_etape() == cle:
			etat = "bloqué à l'étape %s : %s" % [cle, dit.left(160)]
			break
	if etat == "":
		etat = "bloqué : %d s de jeu passés, étape %s" % [roundi(ESSAI_MAX_S), der.cle_de_l_etape()]
	_dire("%d étapes jouées par le module, %d passées par commande" % [jouees, passees])
	_tableau(etat, _temps - debut, 1 if mort else 0)
	await _attendre(2.0)
	_dire("après : étape en cours %s" % der.cle_de_l_etape())
	_finir("", "")


func _heros_vivant() -> bool:
	var heros := get_first_node_in_group("joueur")
	return heros != null and heros.is_inside_tree() and heros.get_node("CombatJoueur").est_vivant()


## « charger » : chaque script du dossier se compile et chaque module se crée, rien d'autre.
func _charger() -> void:
	var fautes := 0
	var dossier := "res://outils/pilote_combats/"
	for nom: String in DirAccess.get_files_at(dossier):
		if not nom.ends_with(".gd") or nom == "essai_10_13.gd":
			continue
		var script: Script = load(dossier + nom)
		var ok := script != null and script.can_instantiate()
		if ok and nom.begins_with("1") or nom.begins_with("0"):
			var module = script.new()
			ok = module.has_method("sait") and module.has_method("jouer")
		_dire("%s %s" % ["[OK]   " if ok else "[ECHEC]", nom])
		fautes += 0 if ok else 1
	for v in _oreille.prendre():
		_dire("[ECHEC] " + v)
		fautes += 1
	_dire("charger : %d faute(s)" % fautes)
	_erreurs = fautes
	_finir("", "")


## Ce qu'un joueur a en arrivant à cette quête, fabriqué par le jeu lui-même.
func _fabriquer(der) -> void:
	var joueur := root.get_node("Joueur")
	var personnage: Personnage = joueur.personnage
	var arbalete := Butin.cle("arbalete", "commun", 1)
	joueur.inventaire.ajouter(arbalete, 1)
	_dire("fabriqué : arbalète %s, mise : %s" % [arbalete, joueur.equiper("arme", arbalete)])
	for numero in range(1, _quete):
		var fiche := Recit.par_numero(numero, der.dossier)
		if fiche.is_empty():
			continue
		var niveau := int(fiche.get("niveau", 1))
		if personnage.obtenir_niveau() < niveau:
			personnage.gagner_niveaux(niveau - personnage.obtenir_niveau())
		var dons: Variant = fiche.get("donne", {})
		var liste: Array = dons if dons is Array else [dons]
		for rang in liste.size():
			var don: Variant = liste[rang]
			if not don is Dictionary or don.is_empty() or don.has("si"):
				continue  # une pièce sous condition : pas sûre, pas donnée
			var avant: Dictionary = joueur.inventaire.vers_dictionnaire().duplicate()
			var donnee := PiecesDesQuetes.donner(joueur, fiche, rang, don)
			var nouvelle := ""
			for cle: String in joueur.inventaire.vers_dictionnaire():
				if int(joueur.inventaire.vers_dictionnaire()[cle]) > int(avant.get(cle, 0)):
					nouvelle = cle
			var mise := false
			if nouvelle != "":
				mise = joueur.equiper(str(don.get("emplacement", Catalogue.obtenir_objet(Butin.objet_possede(nouvelle)["id"]).get("emplacement", ""))), nouvelle)
			_dire("fabriqué : quête %d, niveau %d, %s %s → %s%s" % [numero, niveau, don.get("emplacement", don.get("objet", "")),
				don.get("rarete", ""), nouvelle if donnee else "PAS donnée", ", mise" if mise else ", pas mise"])
	personnage.restaurer_tout()


## Toutes les secondes : une erreur de script arrête l'essai ; une ligne de vie au journal.
func _surveiller() -> void:
	while true:
		await _attendre_reel(1.0)
		if _verifier_les_erreurs():
			return


func _verifier_les_erreurs() -> bool:
	var vues := _oreille.prendre()
	if vues.is_empty():
		return false
	for v in vues:
		_ecrire("erreur", v)
	_erreurs += vues.size()
	_finir("JEU ou PILOTE", "SCRIPT ERROR : %s" % vues[0])
	return true


func _tableau(etat: String, secondes: float, morts: int) -> void:
	var version := _commit if _commit != "" else "?"
	_dire("TABLEAU | %d | arbalète | essai ciblé : %s | %s | %d s de jeu | %d morts" % [_quete, etat, version, roundi(secondes), morts])


func _finir(genre: String, pourquoi: String) -> void:
	if genre != "":
		_dire("ARRÊT | quête %d | %s | %s" % [_quete, genre, pourquoi])
		if pourquoi.begins_with("SCRIPT ERROR"):
			_dire("ECHEC : " + pourquoi)
		_tableau("bloqué : " + pourquoi.left(120), _temps, 0)
	_dire("=== fini ===")
	if _journal != null:
		_journal.flush()
	(func() -> void: quit(1 if _erreurs > 0 else 0)).call_deferred()


func _equipement() -> String:
	var portes: Dictionary = root.get_node("Joueur").personnage.equipement.portes()
	var mots: PackedStringArray = []
	for place: String in portes:
		mots.append("%s %s" % [place, portes[place]])
	return ", ".join(mots)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60):
		await physics_frame
	_temps += secondes


func _attendre_reel(secondes: float) -> void:
	for i in ceili(secondes * 60):
		await physics_frame


func _dire(texte: String) -> void:
	print(texte)
	_ecrire("essai", texte)


func _ecrire(qui: String, texte: String) -> void:
	if _journal == null:
		return
	var ou := ""
	if is_instance_valid(_heros) and _heros.is_inside_tree():
		var p := _heros.global_position
		ou = " (%.0f, %.0f, %.0f)" % [p.x, p.y, p.z]
	_journal.store_line("[%d:%02d%s] %s : %s" % [int(_temps) / 60, int(_temps) % 60, ou, qui, texte])
	_journal.flush()
