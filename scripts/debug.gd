extends Node
## =========================================================================
## debug.gd — Autoload "Debug" : bootstrap des outils de mise au point
## =========================================================================
## CONTRAT (voir scripts/README_debug.md pour le détail complet) :
##
## - SANS l'argument --debug sur la ligne de commande utilisateur, ce nœud
##   est totalement inerte : _ready() retourne immédiatement, aucun enfant
##   n'est instancié, aucun fichier n'est ouvert, aucun traitement par
##   frame n'est enregistré. Le jeu normal (lancé sans argument) est
##   rigoureusement inchangé.
## - AVEC --debug, il instancie dans l'ordre les modules disponibles :
##     1. scripts/debug_log.gd   (journalisation — toujours en premier,
##        pour que les modules suivants puissent s'en servir), puis
##        scripts/debug_ennemis.gd (qui apparaît, qui meurt) et
##        scripts/debug_deplacements.gd (où ils vont, où ils se coincent),
##        scripts/debug_combat.gd (chaque coup, chaque point de vie),
##        scripts/debug_sorts.gd (chaque sort : lancé, prêt, refusé),
##        scripts/debug_boss.gd (chaque combat de boss, du début à la fin) et
##        scripts/debug_evenements.gd (ce qui change : pause, réglages, quêtes...)
##     2. scripts/bench.gd       (seulement si --bench est aussi présent)
##     3. scripts/debug_agent.gd (seulement si --agent-port=... ou
##        --scenario=... est présent)
##   Chargement tolérant : ResourceLoader.exists() est vérifié avant tout
##   load(). Un module absent est simplement signalé (stdout + journal si
##   disponible) puis ignoré — le bootstrap ne plante jamais, qu'il y ait
##   0, 1, 2 ou 3 modules présents.
##
## Arguments reconnus (OS.get_cmdline_user_args : après "-- " en lancement
## depuis l'éditeur, ou en arguments directs d'un export / binaire headless) :
##   --debug                 active ce bootstrap (sinon : rien ne se passe)
##   --terminal              terminal de test en jeu (terminal_test.gd) sur toutes
##                            les cartes ; sans lui, seules les cartes au
##                            système "terminal" l'ont (voir regler_terminal).
##                            Ouvre aussi la porte de l'assistant (porte_mcp.gd)
##                            sur les cartes au système "actions_essai", et sur
##                            Jeanzantest avec --porte-d-essai (actions_essai.gd)
##   --dossier-de-test       fait comme la version des testeurs : le chat pour écrire, et en se
##                            fermant le jeu prépare l'archive à envoyer (dossier_de_test.gd)
##   --bench                 instancie scripts/bench.gd
##   --agent-port=NNNN       instancie scripts/debug_agent.gd (le module lit
##                            lui-même ce port ; défaut 7777 s'il est absent)
##   --scenario=<chemin>     instancie scripts/debug_agent.gd (le module lit
##                            lui-même ce chemin de fichier de commandes)
##
## Chaque module lit ses propres arguments via OS.get_cmdline_user_args() ;
## debug.gd ne fait que décider QUI instancier et QUAND, jamais comment les
## arguments sont interprétés par un module donné.
##
## Les modules se trouvent entre eux via Debug.module("log"),
## Debug.module("bench"), Debug.module("agent") (renvoie null si absent).

## Émis une fois par ligne « [categorie] message » du fichier de partie, sans le bruit
## (touches, contacts, images par seconde). noter() l'émet même sans --debug.
signal ligne_notee(texte: String)

const DossierDeTest := preload("res://scripts/dossier_de_test.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const CHEMIN_LOG := "res://scripts/debug_log.gd"
const CHEMIN_HISTORIQUE := "res://scripts/debug_historique.gd"
const CHEMIN_COMBAT := "res://scripts/debug_combat.gd"
const CHEMIN_SORTS := "res://scripts/debug_sorts.gd"
const CHEMIN_BOSS := "res://scripts/debug_boss.gd"
const CHEMIN_EVENEMENTS := "res://scripts/debug_evenements.gd"
const CHEMIN_ENNEMIS := "res://scripts/debug_ennemis.gd"
const CHEMIN_DEPLACEMENTS := "res://scripts/debug_deplacements.gd"
const CHEMIN_BENCH := "res://scripts/bench.gd"
const CHEMIN_AGENT := "res://scripts/debug_agent.gd"
const CHEMIN_TERMINAL := "res://scripts/terminal_test.gd"
const CHEMIN_PORTE := "res://scripts/porte_mcp.gd"

var _actif := false
var _terminal: Node
var _porte: Node
var _modules: Dictionary = {}
var _dernier_numero := 0
var _dernieres := {}  # sujet -> image de sa dernière ligne (une_par_seconde)
var _coup := ""
var _lancer := {}
var _image_du_coup := -1


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	regler_terminal(false)  # indépendant de --debug
	_poser_le_dossier_de_test.call_deferred()  # une fois le journal ouvert
	# Un testeur renvoie son journal (decouverte_avis.gd) : il s'écrit alors sans --debug.
	# Jusqu'à la bêta, il s'écrit d'office (project.godot, mon_jeu/journal_d_office) ; --sans-journal
	# le coupe. Sans écran, un test choisit lui-même.
	var d_office: bool = ProjectSettings.get_setting("mon_jeu/journal_d_office", false) \
		and not arguments.has("--sans-journal") and DisplayServer.get_name() != "headless"
	if not (d_office or arguments.has("--debug") or arguments.has("--decouverte") or OS.has_feature("testeur")):
		# Inerte par défaut, sauf « qui apparaît, qui meurt » : rien ne s'écrit, mais l'histoire
		# compte les morts à cette ligne (deroulement.gd, par le signal ligne_notee).
		_charger_module(CHEMIN_ENNEMIS, "ennemis", "DebugEnnemis", "ennemis (debug_ennemis.gd)")
		return

	_actif = true
	print("[Debug] journal de partie allumé (--debug, ou d'office).")

	# 1) Journalisation d'abord, pour que les autres modules puissent l'utiliser.
	_charger_module(CHEMIN_LOG, "log", "DebugLog", "journalisation (debug_log.gd)")
	_charger_module(CHEMIN_HISTORIQUE, "historique", "DebugHistorique", "fiches des ennemis (debug_historique.gd)")
	_charger_module(CHEMIN_COMBAT, "combat", "DebugCombat", "journal de combat (debug_combat.gd)")
	_charger_module(CHEMIN_SORTS, "sorts", "DebugSorts", "sorts (debug_sorts.gd)")
	_charger_module(CHEMIN_BOSS, "boss", "DebugBoss", "combats de boss (debug_boss.gd)")
	_charger_module(CHEMIN_EVENEMENTS, "evenements", "DebugEvenements",
		"ce qui change (debug_evenements.gd)")
	_charger_module(CHEMIN_ENNEMIS, "ennemis", "DebugEnnemis", "ennemis (debug_ennemis.gd)")
	_charger_module(CHEMIN_DEPLACEMENTS, "deplacements", "DebugDeplacements",
		"déplacements (debug_deplacements.gd)")

	# 2) Banc d'essai, uniquement si demandé.
	if arguments.has("--bench"):
		_charger_module(CHEMIN_BENCH, "bench", "DebugBench", "banc d'essai (bench.gd)")

	# 3) Pilotage externe, uniquement si demandé.
	if _contient_option_prefixe(arguments, "--agent-port=") \
			or _contient_option_prefixe(arguments, "--scenario="):
		_charger_module(CHEMIN_AGENT, "agent", "DebugAgent", "pilotage externe (debug_agent.gd)")


## Appelé par main.gd à l'ouverture d'une carte ([param voulu] est son système
## "terminal") et à sa sortie. --terminal le garde partout. Posé à la racine : voir
## terminal_test.gd. [param carte] : celle qui s'ouvre. Chez les testeurs, elle a toujours le
## chat (sauf « cartes_sans_chat » de dossier_de_test.json), pour écrire seulement, sans aucune commande.
func regler_terminal(voulu: bool, carte := "") -> void:
	voulu = voulu or (OS.get_cmdline_user_args().has("--terminal") and VersionJoueurs.option_permise("--terminal"))
	var pour_ecrire := not voulu and DossierDeTest.chat_pour_ecrire(carte)
	if pour_ecrire:
		voulu = true
	pour_ecrire = pour_ecrire or not MaitreDuJeu.oui()
	if voulu and is_instance_valid(_terminal):
		_terminal.sans_commandes = pour_ecrire
	elif voulu:
		_terminal = load(CHEMIN_TERMINAL).new()
		_terminal.sans_commandes = pour_ecrire
		get_tree().root.add_child.call_deferred(_terminal)
	elif not voulu and is_instance_valid(_terminal):
		_terminal.queue_free()
		_terminal = null


func _poser_le_dossier_de_test() -> void:
	var pourquoi := DossierDeTest.pourquoi_pas(get_tree())
	if pourquoi == "":
		add_child(DossierDeTest.new())
	elif DossierDeTest.version_des_testeurs():
		noter("dossier de test", "pas d'archive à la fermeture : %s" % pourquoi)


## La porte de l'assistant (porte_mcp.gd), aux mêmes moments. [param voulu] est le
## ActionsEssai.actif() ; il faut en plus --terminal, et un jeu lancé
## depuis ses sources : une version publiée ne l'ouvre jamais.
func regler_porte(voulu: bool) -> void:
	voulu = porte_permise(voulu, OS.get_cmdline_user_args(), OS.has_feature("template"))
	if voulu and not is_instance_valid(_porte):
		_porte = load(CHEMIN_PORTE).new()
		get_tree().root.add_child.call_deferred(_porte)
	elif not voulu and is_instance_valid(_porte):
		_porte.queue_free()
		_porte = null


static func porte_permise(systeme: bool, options: PackedStringArray, publiee: bool) -> bool:
	return systeme and options.has("--terminal") and not publiee


## Accès aux modules chargés, pour le reste du jeu comme pour les modules
## entre eux. nom attendu : "log", "bench" ou "agent". Renvoie null si le
## module n'a pas été demandé ou n'a pas pu être chargé.
func module(nom: String) -> Node:
	return _modules.get(nom)


## True uniquement si --debug était présent au lancement.
func est_actif() -> bool:
	return _actif


# --- Fichier de partie -------------------------------------------------------

## Écrit une ligne [INFO] dans le fichier de partie (partie_*.log). Sans --debug,
## rien ne s'écrit ; le signal ligne_notee part quand même.
##     get_node("/root/Debug").noter("vagues", "vague 3 finie")
func noter(categorie: String, message: String) -> void:
	if module("log") != null:
		module("log").info(categorie, message)  # il émet aussi
	else:
		ligne_notee.emit("[%s] %s" % [categorie, message])


## Pour ce qui dure (rester dans le feu sans mourir) : vrai une fois par seconde de
## jeu au plus pour un même [param sujet], faux entre deux.
##     if get_node("/root/Debug").une_par_seconde("flammes"): ...
func une_par_seconde(sujet: String) -> bool:
	var image := Engine.get_physics_frames()
	if image - int(_dernieres.get(sujet, -Engine.physics_ticks_per_second)) < Engine.physics_ticks_per_second:
		return false
	_dernieres[sujet] = image
	return true


## Un objet qui entre, sort ou change de place. [param cle] : voir butin.gd.
##     get_node("/root/Debug").noter_objet("jeté", cle, quantite)
##     -> [INFO] [butin] jeté : epee:rare#104 (Épée) ×1
## À appeler une fois le mouvement fait. Même sans --debug, il donne ou suit le
## numéro de l'objet (exemplaires.gd) ; sans lui, rien ne s'écrit.
func noter_objet(quoi: String, cle: String, quantite := 1, suite := "", categorie := "butin") -> void:
	var numeros: Array = get_node("/root/Exemplaires").noter(quoi, cle, suite)
	var lequel := cle + "".join(numeros.map(func(n: int) -> String: return "#%d" % n))
	noter(categorie, "%s : %s (%s) ×%d%s" % [quoi, lequel, Catalogue.obtenir_objet(cle).get("nom", "?"),
		quantite, "" if suite == "" else ", " + suite])


## Ce que le joueur possède, en nombre d'objets : écrit avant et après une mort.
func possessions() -> String:
	var compter := func(inventaire: Inventaire) -> int:
		return inventaire.cases().reduce(func(n: int, pile: Dictionary) -> int:
			return n + int(pile.get("quantite", 0)), 0)
	return "sac %d objets, coffre personnel %d objets" % [compter.call(get_node("/root/Joueur").inventaire),
		compter.call(get_node("/root/Sauvegarde").coffre)]


## Lequel exactement : "squelette_guerrier#37", "coffre#4". L'identifiant de la
## table, puis un numéro qui ne sert qu'une fois par lancement du jeu : il suffit
## pour suivre un ennemi dans tout le fichier. Un ennemi qui réapparaît en a un
## nouveau. Un PNJ amical est seul de sa sorte : "pnj_marchand".
func id_de(noeud) -> String:
	if not is_instance_valid(noeud):
		return "aucun"
	if noeud.is_in_group("pnj_amicaux"):
		return noeud.id_pnj
	if not noeud.has_meta("id_partie"):
		_dernier_numero += 1
		var fiche = noeud.get("donnees")
		var sorte: String = fiche.get("id", "") if fiche is Dictionary else ""
		if noeud.is_in_group("coffres"):
			sorte = "coffre" if noeud.sorte == "" else "coffre_" + noeud.sorte
		noeud.set_meta("id_partie", "%s#%d" % [sorte if sorte != "" else str(noeud.name), _dernier_numero])
	return noeud.get_meta("id_partie")


## Le même, avec sa position : "coffre#4 en (12.4, 0.0, -31.0)".
func id_et_lieu(noeud: Node3D) -> String:
	return "%s en %s" % [id_de(noeud), lieu(noeud.global_position)]


## Une position à une décimale.
func lieu(point: Vector3) -> String:
	var p := point.snappedf(0.1) + Vector3.ZERO  # jamais « -0.0 »
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


## À appeler juste avant de blesser : ce qui frappe, pour dire ce qui a tué. [param lancer] :
## le compte que se partagent les coups d'une même touche allumée (quatre_coups.gd).
func annoncer_coup(nom: String, lancer := {}) -> void:
	_coup = nom
	_lancer = lancer
	_image_du_coup = Engine.get_physics_frames()


## Le coup porté en ce moment, "?" s'il n'y en a pas.
func coup_en_cours() -> String:
	return _coup if _image_du_coup == Engine.get_physics_frames() else "?"


## Celui du coup porté en ce moment, {} pour un coup ordinaire.
func lancer_en_cours() -> Dictionary:
	return _lancer if _image_du_coup == Engine.get_physics_frames() else {}


## À appeler juste avant qu'un ennemi blesse le joueur. [param qui] : le nœud, ou
## son identifiant. Sans cet appel, le coup est noté « origine inconnue ». Dans
## l'histoire de l'ennemi, l'attaque est « manqué », puis « touché » si le joueur
## perd de la vie dans la même image.
func annoncer_attaque(qui, nom: String) -> void:
	for journal in ["combat", "historique"]:
		if module(journal) != null:
			module(journal).annoncer_attaque(qui, nom)


## À appeler juste avant de changer la vie autrement que par un coup : potion...
func annoncer_soin(personnage: Personnage, par: String) -> void:
	if module("combat") != null:
		module("combat").annoncer_soin(personnage, par)


## Le joueur va encaisser [param brut], avant armure et bouclier (combat_joueur.gd).
func noter_coup_recu(brut: int) -> void:
	if module("combat") != null:
		module("combat").noter_coup_recu(brut)


## Le bouclier du joueur a arrêté le coup annoncé.
func noter_parade() -> void:
	for journal in ["combat", "historique"]:
		if module(journal) != null:
			module(journal).noter_parade()


## Un sort demandé ne part pas. [param reste] : secondes de recharge restantes.
func noter_refus(sort: String, pourquoi: String, reste := 0.0) -> void:
	if module("sorts") != null:
		module("sorts").noter_refus(sort, pourquoi, reste)


## L'incantation en cours s'arrête.
func noter_coupure(pourquoi: String) -> void:
	if module("sorts") != null:
		module("sorts").noter_coupure(pourquoi)


## Un effet qui dure commence ou finit : ralenti, renforcé... [param qui] : le nœud,
## ou "joueur". L'étourdissement et le bouclier du joueur sont déjà suivis.
func noter_effet(qui, nom: String, actif: bool) -> void:
	if module("sorts") != null:
		module("sorts").noter_effet(qui, nom, actif)


## L'attaque d'un boss atteint le joueur sans le blesser. Une blessure se note seule.
func noter_touche(qui: Node, attaque: String) -> void:
	if module("sorts") != null:
		module("sorts").toucher(id_de(qui), attaque)


## Une attaque annoncée part, et tombera dans [param dans_s] secondes au plus : elle
## s'écrit « lancée », puis « touchée » si le joueur est atteint d'ici là (par le même
## [param qui] et le même nom qu'annoncer_attaque), sinon « évitée ». Plusieurs à la
## fois : oui. Les boss de boss.gd et les gardiens n'en ont pas besoin.
##     get_node("/root/Debug").noter_attaque(self, "serres", 3.0)
func noter_attaque(qui: Node, nom: String, dans_s: float) -> void:
	if module("sorts") != null:
		module("sorts").annoncer(id_de(qui), nom, dans_s)


## Un acteur tenu en coulisses (coulisses.gd) entre en scène.
func noter_entree(acteur: Node, origine: String) -> void:
	if module("ennemis") != null:
		module("ennemis").entrer(acteur, origine)


## Une étape de plus dans l'histoire d'un ennemi (debug_historique.gd), avec l'heure
## et sa position. [param qui] : le nœud, ou son identifiant.
##     get_node("/root/Debug").raconter(ennemi, "étourdi", {"duree": 1.5})
func raconter(qui, quoi: String, plus := {}) -> void:
	if module("historique") != null:
		module("historique").raconter(qui, quoi, plus)


# --- Chargement tolérant d'un module ---------------------------------------

func _charger_module(chemin: String, cle: String, nom_noeud: String, etiquette: String) -> void:
	if not ResourceLoader.exists(chemin):
		_signaler("[Debug] module absent : %s — ignoré." % etiquette, true)
		return

	var script: Script = load(chemin)
	if script == null:
		_signaler("[Debug] module illisible : %s — ignoré." % etiquette, true)
		return

	var instance: Object = script.new()
	if not (instance is Node):
		_signaler(
			"[Debug] module invalide (n'étend pas Node) : %s — ignoré." % etiquette, true
		)
		return

	var noeud := instance as Node
	noeud.name = nom_noeud
	add_child(noeud)
	_modules[cle] = noeud
	_signaler("[Debug] module chargé : %s." % etiquette, false)


## Affiche toujours sur stdout, et relaie en plus vers le module "log"
## s'il est déjà disponible (utile pour les modules chargés après lui).
func _signaler(message: String, est_une_alerte: bool) -> void:
	print(message)
	var log := module("log")
	if log == null:
		return
	if est_une_alerte and log.has_method("attention"):
		log.attention("debug", message)
	elif log.has_method("info"):
		log.info("debug", message)


func _contient_option_prefixe(arguments: PackedStringArray, prefixe: String) -> bool:
	for argument in arguments:
		if String(argument).begins_with(prefixe):
			return true
	return false
