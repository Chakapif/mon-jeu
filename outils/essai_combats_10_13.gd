extends SceneTree
## =============================================================================
## essai_combats_10_13.gd — Essai ciblé d'un pilote de combat des quêtes 6 et 10 à 18
## =============================================================================
##   godot --headless --path . -s res://outils/essai_combats_10_13.gd -- quete=13 (ou 10b) [acc=4]
##     [journal=res://essai_pilote_q13.txt] [commit=abc1234]
##   … -- quete=16 phase=3 : la commande /phase 3 en plus, pour essayer un duel et sa plateforme
##   … -- quete=10 reel : LE HÉROS QUE LE PILOTE A VRAIMENT en arrivant là (liste/PILOTES.md) : la
##        partie qu'il a gardée après la quête 4 (044253), son niveau relevé, puis les pièces que le
##        jeu donne aux quêtes suivantes, à ce niveau-là. Sans « reel » : le niveau de la fiche.
##   … -- quete=16 suite : la 16 gagnée, il enchaîne la 17 puis la 18, le même héros, sans rien remettre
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
##   - les points de talent placés par l'écran des talents (N, clic sur la case), comme le pilote
##     de l'alpha (branches « tous » et « elfe » pour l'arbalète) ;
##   - LA BOURSE ET LE SAC : la bourse vide (0 pièce) et, dans le sac, seulement ce que les
##     fiches d'avant donnent (« donne » : pièces d'équipement, et les portions de la quête 10
##     pour les quêtes d'après). Pas plus : ce qu'un joueur ramasse en route n'est pas fabriqué,
##     le pilote le gagne ici en fouillant les corps (F), l'achète chez Gaspard avec ces pièces-là,
##     et porte ce qu'il trouve de mieux. Moins fort qu'un vrai joueur : un combat perdu ici
##     n'est pas une panne.
## LE MODULE est joué comme par le pilote de l'alpha : debut(essai, etape), image() à chaque
## image, fin() ; l'essai a les mains du pilote recopiées (_touche, _appuyer, _souris, _clic,
## _noter, _attendre, _temps, _joueur, _histoire). Une étape que debut() ne prend pas passe
## par /histoire_passer.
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
## finie). Les étapes que le module ne sait pas (debut() rend faux) passent par /histoire_passer.
## Par quête (son identifiant) : l'étape où l'essai s'arrête gagné ("" : la quête finie). Le
## module est res://outils/pilote_combats/<identifiant>.gd, comme pour le pilote de l'alpha.
const ESSAIS := {
	"06_l_eglise_noire": "",
	"08_le_chien_de_la_porte": "08_le_chien_de_la_porte/gnipa",
	"09_le_roi_sans_couronne": "",
	"10_les_dix_vagues": "10_les_dix_vagues/noms",
	"10b_les_sept_feux": "",
	"11_la_nuit_du_grand_siege": "",
	"12_le_visiteur": "",
	"13_la_dame_du_lac": "",
	"14_vorndrak": "",
	"15_celle_qui_attendait": "",
	"16_les_cinq_prisonniers": "",
	"17_morvan": "",
	"18_le_nord_s_endort": "",
}
## Le vrai héros du pilote : sa partie, et le niveau relevé à l'entrée des quêtes (un squelette
## donne un niveau). 49 dans cette partie, gardé jusqu'à la 11 : il ne peut qu'en avoir plus. Après la
## nuit du siège : 60, atteint dans l'essai 044572 en partant pourtant du niveau 30.
const PARTIE_DU_PILOTE := "res://outils/pilote_combats_essai/heros_du_pilote_044795.json"
## La vraie partie d'une chaîne, telle quelle, au début de cette quête : rien n'est fabriqué.
const PARTIES_GARDEES := {"8": "res://outils/pilote_combats_essai/heros_apres_07_045166.json"}
## Passées par commande ici : des marches et des paroles, jouées par le pilote commun.
const PASSEES_ICI := ["08_le_chien_de_la_porte/enchanter", "08_le_chien_de_la_porte/ruines"]
const NIVEAUX_REELS := {"5": 49, "6": 49, "7": 49, "8": 49, "9": 49, "10": 49, "10 bis": 49, "11": 49}
const NIVEAU_REEL_ENSUITE := 60
const ESSAI_MAX_S := 6000.0
const MODULE_MAX_S := 3000.0   # le pilote : 900 ; la nuit du siège, le combat final en demandent plus

var _acc := 4
var _quete := "13"          # comme on la dit : « 10 », « 10b »
var _fiche := {}
var _chemin_journal := ""
var _journal: FileAccess
var _oreille := Oreille.new()
var _temps := 0.0           # secondes de jeu (le module y ajoute les siennes)
var _heros: CharacterBody3D
var _erreurs := 0
var _morts_du_mode_essai := 0  # « /histoire 16 » ouvre le combat en essai : il y relève le héros
var _depuis := ""
var _des := ""
var _garde := ""           # « partie=<fichier> » : la partie d'une chaîne, telle quelle (pilote_combats_essai/)
var _salles_du_livre := false  # quete=14 : la tombe du Livre, trois fois
var _duels_de_garlon := false  # quete=12 : la porte de Garlon, trois fois, à la place de l'étape « maison »
var _oeil := false         # quete=12 : le labyrinthe sans connaître son plan
var _passe := PackedStringArray()
# Les dragons d'avant la 13 (ils n'y viennent plus) comptaient une venue : la suivante a deux fois plus de
# vie. « premiere_venue » : comme une partie de cette version, qui ne les a jamais vus.
var _premiere_venue := false
var _tel_quel := false     # la partie s'ouvre à son étape : aucune commande /histoire
var _arrive := false       # quete=12 : il y arrive par la dernière étape de la 11, là où elle finit
var _poser := ""           # « poser=maison:42,98 » : posé là au début de cette étape
var _dragons := ""         # « dragons=maison » : l'évènement de Vorndrak appelé au début de cette étape
const Portes := preload("res://outils/pilote_combats/12_le_visiteur/portes.gd")
const MainsDesPortes := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Paroles := preload("res://outils/pilote_combats/paroles.gd")
const FIN_DE_LA_11 := "roland"
var _commit := ""
var _charger_seulement := false
var _reel := false         # le héros que le pilote a vraiment, au lieu du niveau de la fiche
var _suite := false        # la quête gagnée, il joue la suivante de la liste, sans /histoire
var _phase := 0            # quêtes 16 et 17 : commencer à ce duel (commande /phase, déclarée)
var _tenues := {}           # touches enfoncées par _touche
var _joueur: CharacterBody3D:
	get: return get_first_node_in_group("joueur") as CharacterBody3D
var _histoire: Node:
	get: return root.get_node_or_null("Histoire")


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


## « joueurs » : la version des joueurs, comme dans outils/pilote_alpha.gd ; dès _init, avant le catalogue.
var _version_joueurs: GDScript = null


func _init() -> void:
	if "joueurs" in OS.get_cmdline_user_args():
		_version_joueurs = load("res://scripts/livraison/joueurs.gd")
		_version_joueurs.force = 1


func _initialize() -> void:
	_lancer.call_deferred()


# Pour essai_dragon_combat_final.gd : vrai, il a tout joué à la place des étapes ; ou à chaque image d'un module.
func _a_la_place() -> bool:
	return false


func _a_chaque_image(_module, _cle: String) -> bool:
	return false


func _lancer() -> void:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("quete="):
			_quete = mot.substr(6)
		elif mot.begins_with("acc="):
			_acc = maxi(1, int(mot.substr(4)))
		elif mot == "suite":
			_suite = true
		elif mot == "reel":
			_reel = true
		elif mot.begins_with("phase="):
			_phase = int(mot.substr(6))
		elif mot.begins_with("depuis="):   # quete=6 : la place d'où il part lire le registre, « x,z »
			_depuis = mot.substr(7)
		elif mot.begins_with("partie="):
			_garde = "res://outils/pilote_combats_essai/" + mot.substr(7)
			_reel = true
		elif mot == "livre":
			_salles_du_livre = true
		elif mot == "garlon":
			_duels_de_garlon = true
		elif mot == "oeil":
			_oeil = true
		elif mot.begins_with("passe="):  # « passe=forge,breche » : ces étapes-là, à la relève, passées par commande
			_passe = mot.substr(6).split(",")
		elif mot == "premiere_venue":
			_premiere_venue = true
		elif mot == "tel_quel":
			_tel_quel = true
		elif mot == "arrive":
			_arrive = true
		elif mot.begins_with("poser="):
			_poser = mot.substr(6)
		elif mot.begins_with("dragons="):
			_dragons = mot.substr(8)
		elif mot.begins_with("des="):   # les étapes d'avant celle-ci passées par commande : « des=labyrinthe »
			_des = mot.substr(4)
		elif mot == "charger":
			_charger_seulement = true
		elif mot.begins_with("commit="):
			_commit = mot.substr(7)
		elif mot.begins_with("journal="):
			_chemin_journal = mot.substr(8)
	if _chemin_journal == "":
		_chemin_journal = "res://essai_pilote_q%s.txt" % _quete
	_journal = FileAccess.open(_chemin_journal, FileAccess.WRITE)
	OS.add_logger(_oreille)
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void:
		_ecrire("jeu", texte)
		if texte.begins_with("[boss final] essai : plus qu'un point de vie") or texte.begins_with("[boss final]") and texte.ends_with(" : le vide tue"):
			_morts_du_mode_essai += 1)
	if _charger_seulement:
		_charger()
		return
	_fiche = Recit.trouver(_quete)
	var id := str(_fiche.get("id", ""))
	if not ESSAIS.has(id):
		_finir("PILOTE", "aucun module pour la quête « %s » (connues : %s)" % [_quete, ESSAIS.keys()])
		return
	var essai := {"quete": id, "module": "res://outils/pilote_combats/%s.gd" % id, "fin": ESSAIS[id]}
	_dire("=== Essai ciblé, quête %s : %s, joué par %s ===" % [_quete, essai["quete"], essai["module"]])
	_dire("FABRIQUÉ : partie neuve à part (%s) ; arbalète commune niveau 1 en main ; pièces des quêtes d'avant (rang plus petit), au niveau de début de chacune, mises ; talents placés par l'écran N ; bourse vide, au sac seulement les dons des fiches d'avant" % PARTIE)
	if _garde != "":
		_dire("HÉROS RÉEL : %s, telle quelle ; les quêtes entre elle et la %s sont sautées par /histoire, rien n'est fabriqué" % [_garde.get_file(), _quete])
	elif _reel:
		_dire("HÉROS RÉEL : la partie gardée par le pilote après la quête 4 (044795, quatre quêtes d'une même chaîne), au lieu de l'arbalète fabriquée ; niveau monté à celui relevé dans ses passages ; pièces des quêtes suivantes fabriquées à ce niveau, mises")
	else:
		_dire("HÉROS AU NIVEAU DE LA FICHE : moins haut que celui du pilote qui arrive en jouant (« reel »)")
	_dire("COMMANDES : /histoire %s (quêtes d'avant, mémoire, niveau de la fiche) ; /histoire_passer pour chaque étape que le module ne joue pas (parler, aller, choisir : celles du pilote de l'alpha)" % _quete)
	_dire("ARRÊT : %s, héros mort, une étape que le module laisse telle quelle, ou %d s de jeu" % [
		"l'étape " + essai["fin"] if essai["fin"] != "" else "la quête finie", roundi(ESSAI_MAX_S)])
	Engine.physics_ticks_per_second = 60 * _acc
	Engine.max_physics_steps_per_frame = 8 * _acc
	Engine.time_scale = _acc
	var sauvegarde := root.get_node("Sauvegarde")
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(PARTIE + suffixe):
			DirAccess.remove_absolute(PARTIE + suffixe)
	if _reel:
		var partie := FileAccess.open(PARTIE, FileAccess.WRITE)
		partie.store_string(FileAccess.get_file_as_string(_garde if _garde != "" else PARTIES_GARDEES.get(_quete, PARTIE_DU_PILOTE)))
		partie.close()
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
	await _placer_les_points()  # avant /histoire : la 16 commence dans le combat, sans une seconde de calme
	var horloge := get_first_node_in_group("horloge_du_monde")
	if _premiere_venue and horloge != null and horloge.memoire["evenements"].has("dragons"):
		_dire("FABRIQUÉ : venues des dragons comptées dans cette partie : %d, remises à 0" % int(horloge.memoire["evenements"]["dragons"]["rang"]))
		horloge.memoire["evenements"]["dragons"]["rang"] = 0
	if _tel_quel:
		_dire("aucune commande : la partie reprend à l'étape %s, en %s" % [histoire.deroulement.cle_de_l_etape(), _heros.global_position.snappedf(1.0)])
	elif _arrive and _quete == "12":
		_dire("commande : %s" % Commandes.executer("/histoire 11 %s" % FIN_DE_LA_11))
		await _attendre(2.0)
		_dire("commande : /histoire_passer → %s ; il est en %s" % [Commandes.executer("/histoire_passer"), _heros.global_position.snappedf(1.0)])
	else:
		_dire("commande : %s" % Commandes.executer("/histoire %s" % _quete))
	if _phase > 0:
		_dire("commande : /phase %d (un essai plus court : les duels d'avant ne sont pas joués) : %s" % [_phase, Commandes.executer("/phase %d" % _phase)])
	if not _quete in ["16", "17"]:  # là, le héros est déjà en plein combat, au-dessus du vide
		await _attendre(2.0)
	await _carte_prete()
	var personnage: Personnage = root.get_node("Joueur").personnage
	_dire("départ : niveau %d, vie %d, équipement : %s" % [personnage.obtenir_niveau(),
		_heros.get_node("StatsVitales").pv_max, _equipement()])
	var inventaire = root.get_node("Joueur").inventaire
	_dire("départ : barre %s ; mana %d" % [personnage.sorts.obtenir_barre(), personnage.obtenir_mana()])
	_dire("départ : bourse %d pièce(s) ; sac : %s" % [int(inventaire.pieces), JSON.stringify(inventaire.vers_dictionnaire())])
	await _placer_les_points()
	var module = load(essai["module"]).new()
	if _oeil:
		module.set("a_l_oeil", true)
	_surveiller()
	if _version_joueurs != null:
		_dire("VERSION des joueurs : %s ; systèmes éteints : %s" % ["oui" if _version_joueurs.actif() and not _version_joueurs.eteints.is_empty() else "NON", ", ".join(_version_joueurs.eteints)])
	if await _a_la_place():
		return
	var der = histoire.deroulement
	var debut := _temps
	var passees := 0
	var jouees := 0
	var etat := ""
	var mort := false
	while _temps - debut < ESSAI_MAX_S:
		var cle: String = der.cle_de_l_etape()
		var suivante := cle.get_slice("/", 0)
		if _suite and suivante != essai["quete"] and ESSAIS.has(suivante):
			_dire("GAGNÉE : %s, en %d s de jeu ; la suite, %s, sans rien remettre" % [essai["quete"], roundi(_temps - debut), suivante])
			essai = {"quete": suivante, "module": "res://outils/pilote_combats/%s.gd" % suivante, "fin": ESSAIS[suivante]}
			_fiche = Recit.trouver(Recit.dite_de(Recit.quetes(der.dossier).filter(func(f: Dictionary) -> bool: return f["id"] == suivante)[0]))
			module = load(essai["module"]).new()
			# « /histoire 13 » ou « 14 » appelle les dragons par la vague 10 d'une série de /vague, qui
			# continue sans fin après eux. En jouant, c'est l'horloge du monde : aucune série.
			var vagues := get_first_node_in_group("vagues")
			if not suivante.get_slice("_", 0) in ["10", "11", "13", "14"] and vagues != null and vagues.en_cours() and not vagues.seule:
				_dire("RÉTABLI : la série de vagues lancée par /histoire, /vague stop → %s" % Commandes.executer("/vague stop"))
		if not cle.begins_with(essai["quete"] + "/") or cle == essai["fin"]:
			etat = "gagné (étape %s)" % (cle if cle != "" else "aucune")
			break
		var etape: Dictionary = der.etape_en_cours()
		if _des != "" and cle.get_slice("/", 1) == _des:
			_des = ""
		elif _des != "":
			_dire("étape %s : pas l'objet de cet essai, /histoire_passer → %s" % [cle, Commandes.executer("/histoire_passer")])
			await _attendre(1.5)
			continue
		if _duels_de_garlon and cle == "12_le_visiteur/maison" or _salles_du_livre and cle == "14_vorndrak/livre":
			etat = await _jouer_garlon("tombe_du_livre" if _salles_du_livre else "clairiere")
			mort = not _heros_vivant()
			break
		await _preparer_l_etape(cle.get_slice("/", 1))
		if cle == "16_les_cinq_prisonniers/dragon" and not "dragon" in _passe and await _monter_puis_descendre():
			jouees += 1
			continue
		var dit := "" if cle in PASSEES_ICI or cle.get_slice("/", 1) in _passe else await _jouer_le_module(module, der, etape, cle)
		if _erreurs > 0:
			return
		var joue_par = module
		if dit == "" and not cle in PASSEES_ICI and int(cle.left(2)) >= 13:  # une parole : aux touches aussi
			joue_par = Paroles.new()
			dit = await _jouer_le_module(joue_par, der, etape, cle)
			if _erreurs > 0:
				return
		if dit == "" and cle.begins_with("16_les_cinq_prisonniers/") and not cle.ends_with("/dragon"):
			etat = "bloqué à l'étape %s : le module ne la prend pas (portail noir fermé, ou combat pas commencé)" % cle
			break  # un combat ne se passe jamais par commande
		if dit == "":
			passees += 1
			if passees > 20:
				etat = "bloqué : plus de 20 étapes passées, en cours %s" % cle
				break
			_dire("étape %s : pas au module, /histoire_passer → %s" % [cle, Commandes.executer("/histoire_passer")])
			await _attendre(1.5)
			await _placer_les_points()
			continue
		jouees += 1
		var bilan: Dictionary = joue_par.get("bilan") if joue_par.get("bilan") is Dictionary else {}
		_dire(dit)
		_dire("bilan : %s" % JSON.stringify(bilan))
		# Une carte se ferme, l'autre s'ouvre : pas de héros pendant un instant, et ce n'est pas une mort (048960).
		for i in 1800:
			if _joueur != null and _joueur.is_inside_tree():
				break
			await process_frame
		if not _heros_vivant() or bilan.get("mort", false) and cle != "11_la_nuit_du_grand_siege/route":
			mort = true
			etat = "perdu : héros mort à l'étape %s" % cle
			break
		if der.cle_de_l_etape() == cle:
			etat = "bloqué à l'étape %s : %s" % [cle, str(bilan.get("echec", "le module l'a rendue")).left(160)]
			break
		# En plein combat final, au-dessus du vide : personne n'ouvre ses talents entre deux étapes.
		if not cle.get_slice("/", 0) in ["16_les_cinq_prisonniers", "17_morvan"]:
			await _placer_les_points()
	if etat == "":
		etat = "bloqué : %d s de jeu passés, étape %s" % [roundi(ESSAI_MAX_S), der.cle_de_l_etape()]
	_dire("%d étapes jouées par le module, %d passées par commande" % [jouees, passees])
	_tableau(etat, _temps - debut, 1 if mort else 0)
	await _attendre(2.0)
	_dire("après : étape en cours %s" % der.cle_de_l_etape())
	if _heros_vivant() and get_first_node_in_group("dragon_allie") != null:
		_dire("APRÈS, son dragon se monte : %s" % ("oui" if await _monter_puis_descendre() else "NON"))
	_finir("", "")


# Sa porte est ouverte dans la cour, mais aucune étape de cette version ne la demande : le module la
# prend comme une étape « derrière la porte », et il en revient.
# La tombe du Livre : /monde l'y mène à chaque tour (déclaré), le combat et le retour sont aux touches.
func _jouer_garlon(monde: String) -> String:
	var gagnes := 0
	for tour in 3:
		await _attendre(2.0)
		var portes = Portes.new(MainsDesPortes.new(self), {"monde": monde, "vaincu": monde})
		if _salles_du_livre:
			_dire("commande : /monde %s → %s" % [monde, Commandes.executer("/monde %s" % monde)])
			await _attendre(1.0)
		var t0 := _temps
		while _heros_vivant() and _temps - t0 < 600.0:
			if not portes.jouer(1.0 / 60.0):
				break
			portes._mains.livrer()
			await physics_frame
			_temps += 1.0 / 60.0
			if _erreurs > 0:
				return "erreur"
			if portes._garlon_tombe and not PassageMonde.de(_joueur).ailleurs():
				gagnes += 1
				break
		portes._mains.lacher_tout()
		_dire("GARLON | %s | duel %d | %s | %d s | vie au plus bas %d %% | %s" % [monde, tour + 1, "gagné, et revenu" if portes._garlon_tombe else "PAS gagné",
			roundi(_temps - t0), portes.vie_au_plus_bas(), portes.echec])
		if not portes._garlon_tombe:
			break
	return "%s : %s %d sur 3" % ["gagné" if gagnes == 3 else "bloqué", monde, gagnes]


## Quête 16, « dragon » : attendre qu'il ait grandi, un clic droit sur lui, puis F et pied à terre.
func _monter_sur_le_dragon() -> bool:
	var dragon: Node3D = get_first_node_in_group("dragon_allie")
	var t0 := _temps
	while _temps - t0 < 240.0 and _heros_vivant() and (dragon == null or not dragon.est_grand()):
		await _attendre(1.0)
		dragon = get_first_node_in_group("dragon_allie")
	if dragon == null:
		_dire("dragon : aucun")
		return false
	for essai in 40:
		await _attendre(0.5)
		if not is_instance_valid(dragon):  # la carte s'est rouverte
			dragon = get_first_node_in_group("dragon_allie")
		if dragon == null or not is_instance_valid(_joueur) or not _joueur.is_inside_tree():
			dragon = null
			continue
		var camera := root.get_camera_3d()
		if dragon.global_position.distance_to(_joueur.global_position) > 30.0:
			var avant: float = dragon.global_position.distance_to(_joueur.global_position)
			await _tourner_vers(_joueur.global_position - _joueur.devant())
			_touche(KEY_W, true)
			await _attendre(0.25)
			_touche(KEY_W, false)
			await _attendre(0.5)
			_dire("dragon : resté à %.0f m ; un pas du héros, et il est à %.0f m" % [avant, dragon.global_position.distance_to(_joueur.global_position)])
		if not dragon.a_portee() or not _joueur.is_on_floor():
			continue
		if camera.is_position_behind(dragon.global_position) or not root.get_visible_rect().has_point(camera.unproject_position(dragon.global_position)):
			await _tourner_vers(dragon.global_position)
			continue
		await _clic(camera.unproject_position(dragon.global_position), MOUSE_BUTTON_RIGHT)
		await _attendre(0.2)
		if dragon.en_selle:
			_dire("dragon : monté au clic droit, en %s, au %de essai" % [_joueur.global_position.snappedf(0.1), essai + 1])
			return true
	if dragon == null:
		return false
	_dire("dragon : PAS monté en 40 essais ; %s, à %.1f m, à portée %s" % [dragon.raison_du_refus(), dragon.global_position.distance_to(_joueur.global_position), dragon.a_portee()])
	return false


func _monter_puis_descendre() -> bool:
	if not await _monter_sur_le_dragon():
		return false
	await _attendre(1.5)
	await _appuyer(KEY_F)
	for i in 100:
		await _attendre(0.1)
		if not _joueur.get_node("VolPlane").actif() and _joueur.is_on_floor():
			break
	_dire("dragon : pied à terre %s, en %s" % [_joueur.is_on_floor(), _joueur.global_position.snappedf(0.1)])
	return _joueur.is_on_floor()


func _tourner_vers(point: Vector3) -> void:
	var mains := MainsDesPortes.new(self)
	for i in 60:
		mains.tourner_vers(point)
		mains.tic(1.0 / 60.0)
		mains.livrer()
		await physics_frame
		if i > 3 and mains.cap_atteint():
			break
	mains.lacher_tout()
	mains.livrer()
	await physics_frame


func _preparer_l_etape(etape: String) -> void:
	if _dragons == etape:
		_dragons = ""
		var horloge := get_first_node_in_group("horloge_du_monde")
		var refus: String = horloge.appeler("dragons") if horloge != null else "pas d'horloge"
		if refus == "":
			horloge.avancer(170.0)
		_dire("FABRIQUÉ : l'évènement des dragons appelé à l'étape %s, ses 180 s d'annonce avancées de 170 : %s" % [etape, refus if refus != "" else "fait"])
	for pose: String in _poser.split(";", false):  # « poser=cour:60,-60;sabres:99,22 »
		if not pose.begins_with(etape + ":"):
			continue
		var place := pose.get_slice(":", 1).split(",")
		_poser = _poser.replace(pose, "")
		_dire("FABRIQUÉ : posé loin au début de l'étape %s : %s" % [etape, Commandes.executer("/teleporter x=%s z=%s" % [place[0], place[1]])])
		await _attendre(0.5)


## Comme _jouer_le_module du pilote de l'alpha (outils/pilote_alpha.gd) : debut, image à chaque
## image tant qu'elle rend vrai, que l'étape dure et que le héros vit, puis fin. Une différence :
## ici _temps avance d'une image à chaque image (le pilote ne l'avance pas dans cette boucle).
func _jouer_le_module(module, der, etape: Dictionary, cle: String) -> String:
	if not bool(await module.debut(self, etape)):
		return ""
	if _depuis != "" and cle == "06_l_eglise_noire/registre":  # après ses derniers combats : la place exacte
		var place := _depuis.split(",")
		_dire("FABRIQUÉ : posé en (%s) avant le registre : %s" % [_depuis, Commandes.executer("/teleporter x=%s z=%s" % [place[0], place[1]])])
		_depuis = ""
		await _attendre(0.5)
		_dire("place : %s" % _joueur.global_position)
	var t0 := _temps
	var images := 0
	while _heros_vivant() and der.cle_de_l_etape() == cle and _temps - t0 < MODULE_MAX_S:
		if _a_chaque_image(module, cle) or not bool(module.image(self, etape)):
			break
		images += 1
		await physics_frame
		_temps += 1.0 / 60.0
		if _erreurs > 0:
			return "erreur"
	await module.fin(self, etape)
	for code: Key in _tenues.keys():
		_touche(code, false)
	return "module, étape %s : %d s, %d images, étape %s" % [cle, roundi(_temps - t0), images,
		"passée" if der.cle_de_l_etape() != cle else "pas passée"]


# --- Les mains du pilote de l'alpha, recopiées (outils/pilote_alpha.gd) ------------------------

func _touche(code: Key, enfoncee: bool) -> void:
	if enfoncee:
		_tenues[code] = true
	else:
		_tenues.erase(code)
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


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _hud() -> Node:
	for n: Node in current_scene.find_children("*", "", true, false):
		if n.get("emplacements_sorts") != null:
			return n
	return null


func _prochain_pas(vers: Vector3) -> Vector3:
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name == "NavigationEnnemis" and nav.has_method("chemin"):
			for point: Vector3 in nav.chemin(_joueur.global_position, vers):
				if Vector2(point.x - _joueur.global_position.x, point.z - _joueur.global_position.z).length() > 1.5:
					return point
	return vers


func _noter(texte: String) -> void:
	_ecrire("pilote", texte)


# --- Les talents : recopié de outils/pilote_alpha.gd (chantier-alpha-pilote-pc, 26143eed6), pour que
# le héros d'essai ait la barre du vrai : Soin et Grand soin d'abord ----------------------------------

var _clics_rates := {}
var _cases_absentes := {}


## Ce qu'un bon joueur à l'arbalète prend d'abord, toutes branches confondues : de quoi se soigner
## (Soin, puis Grand soin ; Soif de sang rend de la vie à chaque mort), de quoi tenir l'ennemi loin
## (Roulade, Clouante), puis des règles qui servent tout le temps. Ensuite, ce qui reste de l'arc.
## Avant, seul l'onglet déjà ouvert était lu : 9 points sur 16 dormaient au niveau 49 (044795).
const TALENTS_D_ABORD := {"arbalete": ["soin", "grand_soin", "roulade", "soif_de_sang", "tir_puissant", "clouante", "duel",
	"carquois_vivant", "souplesse", "econome", "elan", "fleche_explosive", "souffle_explosif"]}


func _talent_a_prendre(talents) -> String:
	for id: String in TALENTS_D_ABORD["arbalete"]:
		if _cases_absentes.has(id) or talents.rang(id) > 0 or talents.talent(id).is_empty() or talents.refus(id) != "" \
				or talents.has_method("pris_a_la_place") and str(talents.pris_a_la_place(id)) != "" \
				or talents.has_method("est_pret") and not talents.est_pret(talents.talent(id)):
			continue
		return id
	var choix := ""
	for t in talents.talents():
		var id := str(t.get("id", ""))
		if not str(t.get("branche", "")) in ["tous", "elfe"] or talents.refus(id) != "" or _cases_absentes.has(id):
			continue
		# panneau_talents.gd, _mettre : un talent déjà pris, cliqué, est REPRIS (le point rendu) ;
		# un choix qui en remplace un autre ne coûte rien et défait le premier. Ni l'un ni l'autre.
		if talents.rang(id) > 0 or (talents.has_method("pris_a_la_place") and str(talents.pris_a_la_place(id)) != "") \
				or (talents.has_method("est_pret") and not talents.est_pret(t)):
			continue
		if choix == "" or t.has("debloque") and not talents.talent(choix).has("debloque"):
			choix = id
	return choix


## Comme un joueur qui voit « point à placer » : N, un clic sur la case, N.
func _placer_les_points() -> void:
	var talents = root.get_node("Joueur").get("talents")
	if talents == null:
		return
	# Un sort appris et sans case ne sert à rien : contre le Griffon, sans Flèche explosive, le chrono
	# finit une fois sur deux (047096 perdu, 047133 gagné à dix-neuf secondes près).
	var barre: Array = root.get_node("Joueur").personnage.sorts.obtenir_barre()
	# Avant le combat final, l'Éventail prend la case de la Roulade, dont les modules 16 et 17 ne se servent
	# pas : les examens du Ver se rataient de peu, à 80 ou 99 %.
	var eventail: bool = talents.rang("tir_en_eventail") > 0 and _histoire.deroulement.cle_de_l_etape().begins_with("15_") and not "tir_en_eventail" in barre
	var sans_case: bool = talents.rang("fleche_explosive") > 0 and not "fleche_explosive" in barre or eventail
	if not sans_case and (talents.points_restants() <= 0 or _talent_a_prendre(talents) == ""):
		return
	await _carte_prete()
	# Personne n'ouvre ses talents avec un ennemi sur lui.
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and e.get("etat") != null and int(e.get("etat")) in [1, 2, 3] and is_instance_valid(_joueur) \
				and _joueur.is_inside_tree() and e.is_inside_tree() \
				and (e as Node3D).global_position.distance_to(_joueur.global_position) < 40.0:
			return
	var hud := _hud_des_talents()
	var panneau: Control = hud.get("panneau_talents") if hud != null else null
	if panneau == null:
		return
	await _appuyer(KEY_N)
	await _attendre(0.3)
	for garde in 40:
		var choix := _talent_a_prendre(talents)
		if choix == "" or talents.points_restants() <= 0:
			break
		await _ouvrir_l_onglet(panneau, str(talents.talent(choix).get("branche", "")))
		var case_: Control = null
		for n: Node in panneau.find_children("*", "Control", true, false):
			var d = n.get("_donnees")
			if d is Dictionary and str(d.get("id", "")) == choix and (n as Control).is_visible_in_tree():
				case_ = n as Control
				break
		if case_ != null:
			await _defiler_jusqu_a(case_)
		if case_ == null:
			_dire("points : la case de « %s » n'est pas à l'écran : un autre" % choix)
			_cases_absentes[choix] = true
			continue
		var avant: int = talents.points_mis()
		await _clic(case_.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		await _attendre(0.2)
		if talents.points_mis() == avant and talents.rang(choix) == 0:
			# Un clic perdu (la page finissait de s'ouvrir) n'est pas un refus : quatre essais avant d'y
			# renoncer (045337, traite 3 : le Soin perdu pour toute l'histoire au premier clic).
			_clics_rates[choix] = int(_clics_rates.get(choix, 0)) + 1
			_dire("points : clic sur « %s » sans effet (%s), %d fois : %s" % [choix, talents.refus(choix), _clics_rates[choix],
				"il réessaie" if int(_clics_rates[choix]) < 4 else "un autre"])
			if int(_clics_rates[choix]) >= 4:
				_cases_absentes[choix] = true
			await _attendre(0.4)
			continue
		_dire("point placé : %s (%d restants)" % [choix, talents.points_restants()])
	await _mettre_dans_la_barre(panneau, "soin", ["boule_de_feu", "tir_en_eventail", "fleche_explosive"])
	await _mettre_dans_la_barre(panneau, "fleche_explosive", ["boule_de_feu", "tir_en_eventail"])
	if eventail:
		await _mettre_dans_la_barre(panneau, "tir_en_eventail", ["roulade"])
	if is_instance_valid(panneau) and panneau.visible:
		await _appuyer(KEY_N)


## Une case plus bas dans une page qui défile : la molette, jusqu'à ce qu'elle soit entière à l'écran.
func _defiler_jusqu_a(case_: Control) -> void:
	var page: Node = case_.get_parent()
	while page != null and not page is ScrollContainer:
		page = page.get_parent()
	if page == null:
		return
	var vue := (page as Control).get_global_rect()
	for i in 40:
		var place := case_.get_global_rect()
		if vue.encloses(place.grow(-2.0)):
			return
		var bas := place.end.y > vue.end.y
		_souris(vue.get_center())
		_souris(vue.get_center(), MOUSE_BUTTON_WHEEL_DOWN if bas else MOUSE_BUTTON_WHEEL_UP, true)
		_souris(vue.get_center(), MOUSE_BUTTON_WHEEL_DOWN if bas else MOUSE_BUTTON_WHEEL_UP, false)
		await process_frame
		await process_frame


## Un clic sur l'onglet de la branche (panneau_talents.gd), si ce n'est pas celui qui est ouvert.
func _ouvrir_l_onglet(panneau: Control, branche: String) -> void:
	var barre = panneau.get("_onglets")
	var pages = panneau.get("_pages")
	if not barre is TabBar or not pages is Array or not branche in pages:
		return
	var i: int = (pages as Array).find(branche)
	if (barre as TabBar).current_tab == i:
		return
	await _clic((barre as TabBar).get_global_transform() * (barre as TabBar).get_tab_rect(i).get_center(), MOUSE_BUTTON_LEFT)
	await _attendre(0.2)


## Un sort appris quand la barre est pleine reste sans case : clic droit sur lui dans la fenêtre des
## talents, puis un clic sur la case de la barre qui sert le moins ([param a_la_place], dans l'ordre).
func _mettre_dans_la_barre(panneau: Control, sort: String, a_la_place: Array) -> void:
	var hud := _hud_des_talents()
	if hud == null or hud.get("emplacements_sorts") == null or not panneau.visible or not panneau.has_method("onglet"):
		return
	var ids: Array = hud.emplacements_sorts.map(func(e) -> String: return str(e.sort_actuel.get("id", "")) if e.sort_actuel is Dictionary else "")
	var libres = panneau.get("_libres")
	if sort in ids or not libres is Node or not sort in (libres as Node).get_meta("ids", []):
		return
	var k := -1
	for moins: String in a_la_place:
		if k < 0:
			k = ids.find(moins)
	var case_: Control = null
	for n: Node in (libres as Node).get_children():
		if n is Control and str(n.get("id_sort")) == sort:
			case_ = n
	if k < 0 or case_ == null:
		_dire("barre : « %s » appris, pas de case à lui donner (barre : %s)" % [sort, ", ".join(PackedStringArray(ids))])
		return
	await _clic(case_.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _attendre(0.2)
	await _clic((hud.emplacements_sorts[k] as Control).get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await _attendre(0.2)
	# L'autre façon que dit la bulle du jeu : survoler le sort, et presser la touche de la case (048166, raté au clic).
	for essai in 3:
		var la: Variant = hud.emplacements_sorts[k].sort_actuel
		if la is Dictionary and str(la.get("id", "")) == sort:
			break
		for n: Node in (libres as Node).get_children():
			if n is Control and str(n.get("id_sort")) == sort and (n as Control).is_visible_in_tree():
				await _defiler_jusqu_a(n)
				_souris((n as Control).get_global_rect().get_center() + Vector2(1.0, 1.0))
				await _attendre(0.2)
				_souris((n as Control).get_global_rect().get_center())
				await _attendre(0.2)
		for e: InputEvent in InputMap.action_get_events("sort_%d" % (k + 1)):
			if e is InputEventKey:
				await _appuyer((e as InputEventKey).physical_keycode)
				break
		await _attendre(0.3)
	var apres: Dictionary = hud.emplacements_sorts[k].sort_actuel if hud.emplacements_sorts[k].sort_actuel is Dictionary else {}
	_dire("barre : « %s » à la place de « %s », case %d : %s" % [sort, ids[k], k + 1, "fait" if str(apres.get("id", "")) == sort else "RATÉ"])


func _hud_des_talents() -> Node:
	for n: Node in current_scene.find_children("*", "", true, false):
		if n.get("grille_objets") != null:
			return n
	return null


## /histoire peut ouvrir une autre carte (la 11 : le grand siège) : on attend qu'elle soit là.
func _carte_prete() -> void:
	for i in 3000:
		if current_scene != null and is_instance_valid(current_scene) and current_scene.is_node_ready() \
				and get_first_node_in_group("joueur") != null:
			break
		await process_frame
	_heros = get_first_node_in_group("joueur") as CharacterBody3D


func _heros_vivant() -> bool:
	var heros := get_first_node_in_group("joueur")
	return heros != null and heros.is_inside_tree() and heros.get_node("CombatJoueur").est_vivant()


## « charger » : chaque script du dossier se compile et chaque module se crée, rien d'autre.
func _charger() -> void:
	var fautes := 0
	var dossier := "res://outils/pilote_combats/"
	for nom: String in DirAccess.get_files_at(dossier):
		if not nom.ends_with(".gd"):
			continue
		var script: Script = load(dossier + nom)
		var ok := script != null and script.can_instantiate()
		if ok and nom.begins_with("1") or nom.begins_with("0"):
			var module = script.new()
			ok = module.has_method("debut") and module.has_method("image") and module.has_method("fin")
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
	if _reel:
		_dire("repris : niveau %d, vie %d, %s ; sac %s" % [personnage.obtenir_niveau(), personnage.obtenir_pv_max(), _equipement(),
			JSON.stringify(joueur.inventaire.vers_dictionnaire())])
	else:
		var arbalete := Butin.cle("arbalete", "commun", 1)
		joueur.inventaire.ajouter(arbalete, 1)
		_dire("fabriqué : arbalète %s, mise : %s" % [arbalete, joueur.equiper("arme", arbalete)])
	if _garde != "":
		personnage.restaurer_tout()
		return
	if _reel and PARTIES_GARDEES.has(_quete):
		_dire("PARTIE GARDÉE d'une chaîne, telle quelle : %s ; rien de fabriqué" % PARTIES_GARDEES[_quete])
		return
	for fiche: Dictionary in Recit.quetes(der.dossier):
		if fiche["rang"] >= _fiche["rang"]:
			continue
		var numero := Recit.dite_de(fiche)
		var niveau := int(fiche.get("niveau", 1))
		if _reel:
			niveau = int(NIVEAUX_REELS.get(numero, NIVEAU_REEL_ENSUITE)) if int(fiche["rang"]) > int(Recit.trouver("4")["rang"]) else 0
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
			_dire("fabriqué : quête %s, niveau %d, %s %s → %s%s" % [numero, niveau, don.get("emplacement", don.get("objet", "")),
				don.get("rarete", ""), nouvelle if donnee else "PAS donnée", ", mise" if mise else ", pas mise"])
	if _reel:
		var ici := int(NIVEAUX_REELS.get(Recit.dite_de(_fiche), NIVEAU_REEL_ENSUITE))
		if personnage.obtenir_niveau() < ici:
			personnage.gagner_niveaux(ici - personnage.obtenir_niveau())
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
	_dire("TABLEAU | %s | arbalète | essai ciblé : %s | %s | %d s de jeu | %d morts" % [str(_fiche.get("id", _quete)), etat, version, roundi(secondes), morts])
	if _morts_du_mode_essai > 0:
		_dire("ATTENTION : %d fois à un point de vie ou dans le vide dans le combat final, que le mode essai a relevé : en vrai, mort" % _morts_du_mode_essai)


func _finir(genre: String, pourquoi: String) -> void:
	if genre != "":
		_dire("ARRÊT | %s | %s | %s" % [str(_fiche.get("id", _quete)), genre, pourquoi])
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
	if not is_instance_valid(_heros) or not _heros.is_inside_tree():
		_heros = get_first_node_in_group("joueur") as CharacterBody3D
	if is_instance_valid(_heros) and _heros.is_inside_tree():
		var p := _heros.global_position
		ou = " (%.0f, %.0f, %.0f)" % [p.x, p.y, p.z]
	_journal.store_line("[%d:%02d%s] %s : %s" % [int(_temps) / 60, int(_temps) % 60, ou, qui, texte])
	_journal.flush()
