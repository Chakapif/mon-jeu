extends SceneTree
## =============================================================================
## pilote_alpha.gd — Un joueur automatique joue l'histoire de la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_alpha.gd -- [acc=4] [vieille] [table=res://alpha_table.md] [journal=res://alpha_journal.txt]
##   vieille : une vieille partie, niveau 60, les anciennes quêtes déjà rendues, au lieu d'une neuve
##   dague : une aide, une dague en main si le sac n'avait aucune arme (sinon il prend les siennes)
##   partie=res://…/apres_06.json : repart d'une partie gardée (alpha_parties/apres_NN.json, une
##     par quête finie) ; jusqu_a=11 : s'arrête une fois la quête 11 finie (un morceau de la chaîne)
##   photos=res://photos quetes=2,3 : la même partie, rien n'y change ; au début et à la fin de
##     chaque étape de ces quêtes, l'écran (qNN-etape[-fait].jpg) et ses textes (sans --headless)
##   passer=5 : pas une preuve de jeu : /histoire 5, puis /histoire_passer étape après étape jusqu'à
##     la fin de la quête 18 (ou jusqu_a=) ; vérifie que rien ne plante et qu'aucune erreur de script
##     ne sort, quête par quête (cartes qui changent, combats lancés, scènes)
##   depart : la première minute d'une partie neuve : où il est, ce qui est écrit et montré,
##     Maëlle rejointe à pied par les chemins (secondes, vie perdue, ennemis croisés) ; avec
##     photos=res://photos (sans --headless), l'écran du départ et celui de l'arrivée
##   milieu=2 : dans la quête 2, au début de sa deuxième étape, sauvée, fermée et rouverte ; la
##     même étape doit attendre, puis il la joue jusqu'au bout
##   sans_aide : un débutant qui se bat seul : il marche à l'ennemi, l'engage d'un clic droit (le
##     coup automatique), appuie sur 1 ; jamais soigné, jamais posé à côté, pas de mort voulue.
##     Mort au combat : la partie est perdue, il le dit (« CHIFFRES ») et s'arrête
##   depuis=N : exploration seulement, commence à la quête N par /histoire N (pas une preuve)
##   planche=res://planche quetes=1,2,7 : à chaque étape de ces quêtes, l'écran entier (etape-NN.jpg)
##     et ses textes (etape-NN.txt) ; ce qu'il fallait faire, à part, dans reponses.txt (à côté de la
##     table). Les autres quêtes sont sautées par /histoire N ; ni mort ni rechargement. Avec une fenêtre :
##     godot --path . --resolution 1280x720 -s res://outils/pilote_alpha.gd -- acc=2 planche=res://planche quetes=1,2,7,8,9
##
## Une partie neuve, dans son propre fichier (user://pilote_alpha.json) : la vraie partie
## n'est jamais touchée.
## Avec le système « histoire » (/root/Histoire, scripts/histoire/) : le pilote suit son fil, étape
## par étape, comme un joueur qui fait bêtement ce qui est écrit : aller au lieu, parler à qui
## est nommé, frapper ce qui est visé, rendre la quête demandée. À chaque étape : son objectif
## est-il écrit à l'écran, un repère posé sur la minimap ? Rouge : une étape où l'on reste
## (rien pendant 60 s, le joueur au bon endroit et ce qui est écrit fait), une quête finie dans
## la seconde où elle commence. Après chaque quête : trois fois parler à Maëlle, qui ne doit
## pas redonner une quête déjà rendue. Une ligne « CHAÎNE : quêtes 1 à N, bloque à … ».
## Sans lui : les étapes de outils/pilote_alpha.json, quête du catalogue par quête du catalogue.
## Pour chaque quête trouvée : aller au donneur, lui parler, accepter, faire l'objectif,
## revenir, rendre, choisir sa pièce ; puis enregistrer, quitter la carte et la rouvrir, et
## vérifier que rien n'a bougé. Une mort, une fois, après la première quête rendue.
## Une quête absente ou bloquée n'arrête rien : elle est notée, sautée, et on continue.
##
## Ce qui est vrai : les touches (W, Espace, 1, F, B, Échap), le clic droit sur le PNJ et dans le
## sac, les clics sur les boutons du dialogue et sur la pièce choisie, le chargement de la carte,
## la sauvegarde, la mort. Les gestes tenus (F), la rampe du phare, la fouille du village vide et
## l'enfant ramené à pied (par les chemins de la carte). Les combats de lieu et de boss : joués
## par les pilotes de leurs tests (orages, tumulus, Garm, grand siège, dragons, combat final et
## chaque plateforme), seulement pendant la quête qui les vise.
## Ce qui est triché, et pourquoi (chaque fois compté dans la table) :
##   - la caméra est tournée d'un coup vers la cible (pas de souris capturée sans fenêtre) ;
##   - loin de plus de 40 m, le héros est posé à 6 m de sa destination (déplacement direct :
##     le chemin à pied n'est pas ce qu'on vérifie ici), sauf en ramenant l'enfant ;
##   - au combat, le héros est posé à côté de l'ennemi et soigné à chaque coup ; dans un combat
##     de lieu, soigné chaque seconde (aidé : la difficulté n'est pas ce qu'on vérifie) ;
##   - la mort : un coup de 100 000 reçu par le vrai combat du héros.
## L'horloge du monde tourne comme pour un joueur (sous un outil, le jeu l'arrête d'office).
## Avec l'histoire, aucune commande d'essai : une étape où il reste s'arrête là (« CHAÎNE »).
## Seuls depuis= et planche= en tapent (/histoire N, /histoire_passer), et le disent.
## Sans l'histoire (le catalogue), une quête bloquée est passée par /quete, sinon quetes.passer.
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
const RIEN_S := 60.0              # rien ne se passe : l'étape est rouge
const ETAPE_MAX_S := 300.0        # au plus, pour une étape qu'on fait encore
const SUR_PLACE_M := 20.0         # plus près : l'étape se passe sur place, pas besoin de dire où
## Dire où : un repère qu'on voit dans le décor.
const REPERES_DU_DECOR := "château|porte|cour|route|chemin|lac|village|phare|église|butte|pierres|tour|forge|mur|gorge|île|ruines|tumulus|navire|côte|plateforme|portail|nuage|colline|forêt|bois|rivière|pont|cimetière|bûcher|feu|falaise|plage|épave|cloche|cale|salle|trône|arche|arène|forteresse|étal|maison|puits|neige|montagne|escalier|donjon|marché|arbre|rocher|grotte|tombe|eau|rive|quai|dôme|cascade"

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
# Secondes de jeu depuis le début, lues sur les images physiques (60 par seconde de jeu, quelle
# que soit l'accélération) : l'horloge ne s'arrête pas quand le pilote attend autre chose.
# Les « _temps += … » d'avant ne font plus rien.
var _temps: float:
	get:
		return (Engine.get_physics_frames() - _images_au_debut) / 60.0
	set(_v):
		pass
var _images_au_debut := 0
var _mort_faite := false
var _triches := {}                # ce qui a été triché, et combien de fois
var _morts: Array = []            # pilote_alpha.json, « morts »
var _vieille := false
var _histoire: Node               # /root/Histoire, null sans le système
var _chaine := ""                 # « CHAÎNE : quêtes 1 à N, bloque à … »
var _ligne_en_cours: Dictionary = {}
var _cle_en_cours := ""
var _quetes_finies: Array[int] = []
var _derniere_mort := ""           # la dernière trace de mort du héros, au journal du jeu
var _mort_en_cours := false        # la mort voulue (_mourir) : la carte se rouvre, c'est prévu
var _fini := false                 # la traversée (ou la chaîne) est finie : il quitte
var _a_terre := false              # traversée : le héros vient de mourir, il se relève (_se_relever)
var _reprendre := false            # traversée : une erreur du pilote, l'étape est reprise
var _erreurs_pilote := 0
var _erreurs_par_etape := {}       # clé d'étape -> {erreur: true}
var _reprises := {}                # clé d'étape -> reprises après une erreur
## Vrai quand ce qu'il fait doit s'arrêter : la fin, ou une mort pas encore relevée.
var _fini_sur_mort: bool:
	get: return _fini or _a_terre or _reprendre
	set(v): _fini = v
var _morts_de_quete := {}          # identifiant de quête -> morts pendant la quête (traversée)
var _debut_de_quete := {}          # identifiant de quête -> heure du premier essai de la quête
var _derniere_mort_a := ""         # la clé d'étape de la dernière mort
var _morts_de_suite := 0           # morts de suite à la même étape, sans qu'elle avance
var _module: Object = null         # outils/pilote_combats/<quête>.gd, s'il existe
var _module_de := ""               # la quête du module chargé
var _derniere_ligne_jeu := ""      # la dernière ligne du journal du jeu (la preuve d'un arrêt)
var _vie_tenue := false
var _annonce_a := -100.0           # l'heure du dernier gros coup annoncé à l'écran
var _ecarts := 0
var _blocages := 0
var _pivot_gauche := false
var _pivot_droite := false
var _combats := 0
var _arme_notee := ""
var _en_deblocage := false
var _chute_a := -100.0
var _dernier_coup := "aucun gros coup au journal"  # ce qui l'a vraiment touché en dernier : la ligne MORT le dit
var _coup_recu_a := -100.0         # l'heure du dernier coup reçu (journal du jeu)
var _traversee := ""               # la façon (epee, arc, tisseombre) ; "" : pas une traversée
var _facon_nom := ""               # la façon jouée, avec ou sans aides (traversee= ou facon=)
var _sauter_calees := false
var _commandes := 0
var _commit := ""
var _facon: Object = null          # outils/pilote_alpha_<façon>.gd, s'il existe
var _morts_traversee := 0
var _debut_quete := 0.0
var _traversee_ecrite := {}        # identifiant de quête -> déjà écrite
var _dossier_images := ""         # où vont les images (planche=, ou photos= : la partie n'y change rien)
var _planche := ""                # dossier des images d'étapes, "" : aucune
var _planche_quetes: Array[int] = []
var _photos := 0
var _images := true               # planche : faux, les textes seulement (sans rendu)
var _dague := false
var _pas_su := {}                 # pilote_alpha.json « pas_su » : ce que le pilote ne sait pas jouer
var _depart := false              # la première minute : voit-il où aller, combien de secondes à pied jusqu'à Maëlle
var _milieu := 0                  # dans cette quête, à sa deuxième étape : sauvée, fermée, rouverte
var _milieu_fait := false
var _sans_aide := false           # un débutant, sans aide : ni soin, ni posé à côté au combat, ni mort voulue
var _pv_min := -1                 # la vie la plus basse vue
var _passer := 0                  # un bloc sauté : /histoire N, puis /histoire_passer jusqu'au bout
var _jusqu_a_dite := ""  # la même, telle que dite : « 10b » est la dix bis, pas la dix
var _jusqu_a := 0                 # un morceau : s'arrêter une fois cette quête finie
var _depuis := 0                  # exploration : commencer à cette quête par /histoire N (pas une preuve)
var _partie_de_depart := ""       # une vraie sauvegarde, copiée dans PARTIE avant d'ouvrir la carte
var _garder_les_parties := false  # la chaîne par relais : une partie enregistrée à chaque moment calme
var _pas_faites: PackedStringArray = []  # les étapes que l'histoire a laissées ou fermées sans qu'elles soient faites
var _reprise_de := ""              # reprise=<essai> : la traversée repart d'une partie gardée par cet essai
var _faites_avant: PackedStringArray = []  # les quêtes déjà finies dans la partie reprise
var _quete_reprise := ""           # la première quête jouée après la reprise
var _origine := ""                # d'où part ce passage, pour la ligne CHAÎNE
var _reponses: PackedStringArray = []


## Les erreurs et avertissements du moteur et des scripts, comptés par étape.
class Oreille extends Logger:
	var _verrou := Mutex.new()
	var _vues := {}
	var erreurs: Array = []  # les erreurs de script pas encore lues (_process)

	func erreurs_de_script() -> Array:
		_verrou.lock()
		var e := erreurs
		erreurs = []
		_verrou.unlock()
		return e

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
		if genre == ERROR_TYPE_SCRIPT and erreurs.size() < 50:
			erreurs.append({"texte": raison if raison != "" else code, "ou": ou, "fonction": fonction})
		_verrou.unlock()

	func prendre() -> Dictionary:
		_verrou.lock()
		var vues := _vues
		_vues = {}
		_verrou.unlock()
		return vues


## joueurs=1 : la version des joueurs (scripts/livraison/joueurs.gd), comme dans test_version_joueurs.gd.
## Dès _init, avant que Godot pose les scripts communs : le catalogue se lit une fois, ensuite.
var _version_joueurs: GDScript = null   # gardé ici, sinon le repère se perd avec le script


func _init() -> void:
	if "joueurs=1" in OS.get_cmdline_user_args():
		_version_joueurs = load("res://scripts/livraison/joueurs.gd")
		_version_joueurs.force = 1


## La preuve que ce départ jouait bien la version des joueurs, lue dans le jeu une fois la carte ouverte.
func _dire_la_version() -> void:
	if _version_joueurs == null:
		_noter("VERSION | la nôtre, avec nos outils (sans joueurs=1)")
		return
	var restes := PackedStringArray()
	for nom: String in _version_joueurs.donnees().get("systemes_eteints", []):
		if Catalogue.systeme_actif(nom):
			restes.append("système " + nom)
	for chemin: String in _version_joueurs.donnees().get("noeuds_retires", []):
		if current_scene.has_node(chemin):
			restes.append("nœud " + chemin)
	var eteints: PackedStringArray = _version_joueurs.eteints
	if not _version_joueurs.actif() or eteints.is_empty() or not restes.is_empty():
		_arreter_tout("PILOTE", "joueurs=1 demandé, mais ce n'est pas la version des joueurs : %s" % [", ".join(restes) if not restes.is_empty() else "repère absent au chargement du catalogue"])
		return
	_noter("VERSION | des joueurs ; systèmes éteints : %s" % ", ".join(eteints))


func _initialize() -> void:
	_lancer.call_deferred()


## Une erreur de script : l'essai finira en rouge (code 1). Celle du pilote (outils/) a tué
## ce qu'il faisait : il s'arrête tout de suite, avec la ligne ARRÊT. Celle du jeu est écrite
## (« ERREUR DU JEU »), une fois chacune, et le passage continue : un lieu qui manque l'arrêtera
## plus loin, s'il en a besoin. Rien noté depuis 960 s : figé, il s'arrête aussi.
var _code_de_sortie := 0
var _erreurs_dites := {}
var _derniere_note_a := 0.0
var _releve_a := -100.0
var _battement_a := 0.0
const FIGE_S := 960.0


var _longue_vue_images := 0
var _longue_vue_voulue := false   # la quête 14 la demande : il ne la range pas de force


## La longue-vue en main par mégarde : au clic droit tenu, sa visée met le jeu en pause et plus rien
## ne bouge. Comme un joueur : il lâche le clic droit, puis la range (V).
func _ranger_la_longue_vue() -> void:
	var joueur := root.get_node_or_null("Joueur")
	if _traversee == "" or _longue_vue_voulue or joueur == null or joueur.get("longue_vue_en_main") != true:
		_longue_vue_images = 0
		return
	_longue_vue_images += 1
	if _longue_vue_images % 60 == 30:
		_souris(Vector2(root.size) / 2.0, MOUSE_BUTTON_RIGHT, false)
	elif _longue_vue_images % 60 == 40:
		_noter("la longue-vue est en main : il la range (V)")
		_envoyer_la_touche(KEY_V, true)
	elif _longue_vue_images % 60 == 42:
		_envoyer_la_touche(KEY_V, false)


func _process(_delta: float) -> bool:
	if _fini:
		return false
	for e: Dictionary in _oreille.erreurs_de_script():
		var ou := str(e["ou"])
		var quoi := "erreur de script : %s (%s, %s)" % [e["texte"], ou, e["fonction"]]
		_code_de_sortie = 1
		if ou.begins_with("res://outils/") and (_a_terre or _temps - _releve_a < 5.0):
			_noter("ROUGE, pendant la mort (ce qu'il faisait a cassé, le passage continue) : " + quoi)
			continue
		if ou.begins_with("res://outils/") and _traversee != "" and (current_scene != _scene or not is_instance_valid(_joueur) or _temps - _carte_prise_a < 3.0):
			# Le héros qu'il tenait est parti avec l'ancienne carte : ce qu'il faisait s'arrête là.
			_noter("la carte change (ce qu'il faisait s'arrête) : " + quoi)
			_lacher_tout()
			_reprendre = true
			continue
		if ou.begins_with("res://outils/") and _traversee != "":
			# Comme un joueur : il recommence l'étape (au plus trois fois) ; plus de deux erreurs
			# différentes sur la même étape, il s'arrête. L'essai finira en rouge.
			_erreurs_pilote += 1
			var vues: Dictionary = _erreurs_par_etape.get(_cle_en_cours, {})
			vues[ou + " " + str(e["texte"])] = true
			_erreurs_par_etape[_cle_en_cours] = vues
			_noter("ERREUR DU PILOTE n° %d | étape %s | %s" % [_erreurs_pilote, _cle_en_cours, quoi])
			_lacher_tout()
			if vues.size() > 2:
				_arreter_tout("PILOTE", "%d erreurs du pilote différentes à l'étape %s, la dernière : %s" % [vues.size(), _cle_en_cours, quoi])
				return false
			_reprendre = true
			continue
		if ou.begins_with("res://outils/"):
			_noter("ROUGE : " + quoi)
			_lacher_tout()
			_arreter_tout("PILOTE", quoi)
			return false
		if not _erreurs_dites.has(ou):
			_erreurs_dites[ou] = true
			_noter("ERREUR DU JEU : " + quoi)
	_ranger_la_longue_vue()
	# Il attend, le jeu aussi, et rien ne s'écrit (la couronne du roi pendant une vague, cinq minutes :
	# 050129, cru figé par le relais). Une ligne toutes les trente secondes, dans la sortie seulement.
	if _traversee != "" and _temps - _battement_a > 30.0:
		_battement_a = _temps
		print("[battement] %d s de jeu, étape %s, héros en %s" % [roundi(_temps), _cle_en_cours, _arrondi(_joueur.global_position) if _heros_la() else "absent"])
	if _traversee != "" and not _a_terre and _heros_la():
		_semer()
		if _curieux != null:
			_curieux.surveiller()
	if _traversee != "" and not _a_terre and _heros_la():
		var pv_la: int = _personnage().obtenir_pv() if _personnage() != null and _personnage().has_method("obtenir_pv") else 0
		if pv_la > _pv_vu:
			_nouveau_a = _temps  # se reposer ou manger n'est pas tourner en rond : tant que la vie monte
		_pv_vu = pv_la
		if _joueur.global_position.distance_to(_ancre) > 5.0 or _cle_en_cours != _cle_ancre:
			_ancre = _joueur.global_position
			_cle_ancre = _cle_en_cours
			_nouveau_a = _temps
		elif _temps - _nouveau_a > 300.0:
			_nouveau_a = _temps
			_tourne_en_rond("étape %s, en %s" % [_cle_en_cours, _arrondi(_joueur.global_position)],
				"5 minutes sans rien de neuf (pas un pas de 5 m, pas un mort, pas une phrase) : il reprend l'étape")
			_reprendre = true
	if _traversee != "" and _temps - _derniere_note_a > FIGE_S:
		_code_de_sortie = 1
		_lacher_tout()
		_arreter_tout("PILOTE", "figé : rien noté depuis %d s (étape %s)" % [roundi(FIGE_S), _cle_en_cours])
	return false


func _arreter_tout(genre: String, quoi: String) -> void:
	if _traversee != "":
		_a_terre = false
		_arreter_la_traversee(genre, quoi)
		return
	_fini = true
	_ecrire_la_table()
	print("=== fini ===")
	(func() -> void: quit(_code_de_sortie)).call_deferred()


func _lancer() -> void:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("acc="):
			_acc = maxi(1, int(mot.substr(4)))
		elif mot.begins_with("table="):
			_chemin_table = mot.substr(6)
		elif mot.begins_with("journal="):
			_chemin_journal = mot.substr(8)
		elif mot == "vieille":
			_vieille = true
		elif mot.begins_with("planche="):
			_planche = mot.substr(8)
			_dossier_images = _planche
		elif mot.begins_with("photos="):
			_dossier_images = mot.substr(7)
		elif mot == "depart":
			_depart = true
		elif mot.begins_with("milieu="):
			_milieu = int(mot.substr(7))
		elif mot == "sans_aide":
			_sans_aide = true
		elif mot.begins_with("traversee="):
			# La traversée honnête : héros mortel, aucune aide ; une aide nécessaire l'arrête.
			_traversee = mot.substr(10)
			_facon_nom = _traversee
			_sans_aide = true
		elif mot.begins_with("essai_combat="):
			# Essai ciblé (C73.2) : /histoire N, puis la quête jouée jusqu'à une étape, N parties.
			_essai_combat = mot.substr(13)
		elif mot.begins_with("parties="):
			_parties = maxi(1, int(mot.substr(8)))
		elif mot == "combat=ancien":
			_combat_ancien = true
		elif mot == "essai_rampe":
			_essai_rampe = true
		elif mot.begins_with("essai="):
			_essai_n = mot.substr(6)
		elif mot == "essai_quai":
			_essai_quai = true
		elif mot == "essai_marche":
			_essai_marche = true
		elif mot == "combat=facon":
			_combat_de_la_facon = true
		elif mot.begins_with("facon="):
			# Avec aides (soigné, longs trajets sautés), dans une façon : trouver les pannes vite.
			_facon_nom = mot.substr(6)
		elif mot == "sauter":
			_sauter_calees = true  # une quête calée : la partie gardée, /histoire N+1, et la suite
		elif mot.begins_with("commit="):
			_commit = mot.substr(7)
		elif mot.begins_with("passer="):
			_passer = int(mot.substr(7))
		elif mot.begins_with("jusqu_a="):
			_jusqu_a_dite = mot.substr(8).to_lower()
			_jusqu_a = int(_jusqu_a_dite.trim_suffix("b"))
		elif mot.begins_with("depuis="):
			_depuis = int(mot.substr(7))
		elif mot.begins_with("partie="):
			_partie_de_depart = mot.substr(7)
		elif mot == "garder=1":
			_garder_les_parties = true
		elif mot.begins_with("reprise="):
			_reprise_de = mot.substr(8)
		elif mot == "dague":
			_dague = true
		elif mot == "sans_image":
			_images = false
		elif mot.begins_with("quetes="):
			for n in mot.substr(7).split(",", false):
				_planche_quetes.append(int(n))
	_journal = FileAccess.open(_chemin_journal, FileAccess.WRITE)
	OS.add_logger(_oreille)
	root.get_node("Debug").ligne_notee.connect(_sur_ligne_notee)
	process_frame.connect(_retenir_l_etape)
	node_added.connect(_sur_noeud_ajoute)
	physics_frame.connect(_garder_des_portails)
	print("=== Pilote de l'alpha : partie neuve, carte d'essai, accéléré %d fois ===" % _acc)
	Engine.physics_ticks_per_second = 60 * _acc
	_images_au_debut = Engine.get_physics_frames()
	# Un pas de physique par image, comme chez un joueur à 60 images/s : la vue et le cap tournent une
	# fois par image (camera_rig.gd). Serveur chargé, le jeu ralentit au lieu de sauter des images
	# (045213, accéléré 4 fois : il dépassait sa direction à chaque image et tournait sans fin).
	Engine.max_physics_steps_per_frame = 1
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
	if _partie_de_depart != "":
		var lu := FileAccess.get_file_as_string(_partie_de_depart)
		var f := FileAccess.open(PARTIE, FileAccess.WRITE)
		f.store_string(lu)
		f.close()
		_origine = "la sauvegarde %s" % _partie_de_depart.get_file()
		_noter("partie de départ : %s (%d octets)" % [_partie_de_depart, lu.length()])
	# Lancée par un outil, l'horloge du monde s'arrête d'office (horloge_du_monde.gd) : ni vague
	# venue seule ni dragons au lac. Pour un joueur, elle tourne : ici aussi.
	if ResourceLoader.exists("res://scripts/horloge_du_monde.gd"):
		var Horloge: GDScript = load("res://scripts/horloge_du_monde.gd")
		Horloge.imposee = 1  # comme test_histoire_acte1b.gd
		_noter("horloge du monde : elle tourne, comme en jeu (imposee = 1)")
	await _ouvrir_la_carte()
	_dire_la_version()
	if _partie_de_depart != "":
		await _attendre(6.0)  # le temps que l'histoire remette chacun à sa place
		_dire_les_services("partie rouverte")
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	_morts = plan.get("morts", [])
	_pas_su = plan.get("pas_su", {})
	await _s_equiper_du_sac()
	if _traversee == "" and _facon_nom != "":
		var chemin_aide := "res://outils/pilote_alpha_%s.gd" % _facon_nom
		if ResourceLoader.exists(chemin_aide):
			_facon = load(chemin_aide).new()
			if _facon.has_method("preparer"):
				await _facon.preparer(self)
		_noter("passage AVEC aides, façon « %s » : %s ; arme « %s »" % [_facon_nom,
			chemin_aide if _facon != null else "la façon de base", _personnage().equipement.obtenir("arme")])
	if _traversee != "":
		if _depuis > 1 or _passer > 0 or _planche != "" or _dague or _vieille:
			_noter("traversée : depuis, passer, planche, dague et vieille sont des aides, ignorées")
			_depuis = 1
			_passer = 0
			_planche = ""
			_dague = false
			_vieille = false
		var chemin_facon := "res://outils/pilote_alpha_%s.gd" % _traversee
		if ResourceLoader.exists(chemin_facon):
			_facon = load(chemin_facon).new()
			_noter("traversée, façon « %s » : %s" % [_traversee, chemin_facon])
			if _facon.has_method("preparer"):
				await _facon.preparer(self)
			if not _arme_permise(str(_personnage().equipement.obtenir("arme"))):
				await _s_equiper_du_sac()  # l'arme de sa façon, sortie du sac comme un joueur
		else:
			_noter("traversée, façon « %s » : pas de fichier %s, la façon de base (le sac, la touche 1, le clic droit)" % [_traversee, chemin_facon])
		_noter("traversée %s : partie neuve, héros mortel, aucune aide, %s, arme « %s »" % [_traversee,
			("depuis " + _origine) if _origine != "" else "depuis le réveil", _personnage().equipement.obtenir("arme")])
	if _dague and _personnage().equipement.obtenir("arme") == "":
		if not _peut_ecrire("une dague donnée"):
			return
		_joueur_commun.inventaire.ajouter("dague")
		_joueur_commun.equiper("arme", "dague")
		_tricher("une dague donnée au départ (la partie neuve n'a pas d'arme)")
		_noter("dague donnée : arme « %s »" % _personnage().equipement.obtenir("arme"))
	if _vieille:
		await _vieillir()
	_oreille.prendre()  # le chargement de la carte n'est pas une étape
	_histoire = root.get_node_or_null("Histoire")
	if _histoire != null and _histoire.get("deroulement") != null:
		_noter("système « histoire » présent : le pilote suit son fil")
		if _depart:
			await _verifier_le_depart()
		await _jouer_etape(plan["etapes"][0])  # le réveil
		if _passer > 0:
			await _passer_de_quete_en_quete()
			_noter(_chaine)
			_ecrire_la_table()
			_noter("fin du tour : table écrite dans %s" % _chemin_table)
			print("=== fini ===")
			quit(_code_de_sortie)
			return
		if _depuis > 1:
			var dit := _commande("/histoire %d" % _depuis)
			_origine = "/histoire %d, exploration, pas une preuve" % _depuis
			_tricher("exploration : départ à la quête %d par /histoire %d" % [_depuis, _depuis])
			_noter("exploration : /histoire %d -> %s" % [_depuis, dit])
			await _attendre(4.0)
		if _essai_combat != "":
			await _essai_de_combat()
			return
		if _essai_rampe:
			await _essai_de_rampe()
			return
		if _essai_marche:
			await _essai_du_marche()
			return
		if _essai_quai:
			await _essai_du_quai()
			return
		await _jouer_l_histoire()
	else:
		_noter("pas de système « histoire » : les quêtes du catalogue, dans l'ordre de %s" % PLAN)
		for etape: Dictionary in plan["etapes"]:
			_noter("étape %d, %s : début" % [int(etape["numero"]), etape["titre"]])
			await _jouer_etape(etape)
		_chaine = _chaine_du_catalogue()
	if _traversee != "":
		var aides := _relire_le_journal()
		if aides != "":
			_noter("TRAVERSÉE REFUSÉE : le journal montre une aide : %s" % aides)
			print("TRAVERSÉE REFUSÉE : %s" % aides)
		else:
			_noter("traversée relue : aucune aide au journal ; étapes pas faites : %s" % (", ".join(_pas_faites) if not _pas_faites.is_empty() else "aucune"))
	if _sans_aide and is_instance_valid(_histoire):
		var Recit = load("res://scripts/histoire/recit.gd")
		var visee: Dictionary = Recit.trouver(_jusqu_a_dite if _jusqu_a > 0 else "2")
		_chaine += " — " + _chiffres(_histoire.deroulement.situation(visee) == "finie")
	_noter(_chaine)
	_ecrire_la_table()
	_noter("fin du tour : table écrite dans %s" % _chemin_table)
	print("=== fini ===")
	quit(_code_de_sortie)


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
				await _reparler_a_maelle(ligne)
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
	var maelle := _pnj(_pnj_du_guide())
	ligne["notes"].append("niveau %d, arme « %s »" % [_personnage().obtenir_niveau(), _personnage().equipement.obtenir("arme")])
	if maelle == null:
		ligne["bloque"] = "Maëlle absente"
	else:
		ligne["notes"].append("Maëlle à %d m" % roundi(_distance(maelle)))
	if _partie_de_depart != "":
		ligne["notes"].append("reprise de %s" % _partie_de_depart.get_file())
	elif _joueur_commun.quetes.total_rendues() > 0 or _personnage().obtenir_niveau() > 1:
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
		var dit := _commande("/quete passer %s" % id)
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
	if _traversee == "":
		_tricher("déplacement direct (attendre la vague au château)")
	await _teleporter(attente)
	_noter("attend une vague au château, en %s" % attente)
	var debut := _temps
	while venus.is_empty() and _temps - debut < LIMITE_VAGUE_S:
		await _attendre(2.0)
		_soigner()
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


# --- L'histoire (système « histoire ») ----------------------------------------------

## Le fil de l'histoire, quête après quête, tant qu'une commence.
func _jouer_l_histoire() -> void:
	var der = _histoire.deroulement
	var Recit = load("res://scripts/histoire/recit.gd")
	var fiches: Array = Recit.quetes()
	var finies: Array[int] = []
	var jamais: Array[int] = []      # quêtes dont une étape n'a pas été essayée
	var bloque_a := ""
	var bout_voulu := false
	der.avancer()
	for garde in fiches.size() + 2 + 2000:  # une mort relevée refait un tour
		if _fini:
			break
		var fiche: Dictionary = der.quete_en_cours()
		if fiche.is_empty() and _planche != "":
			var faites := fiches.filter(func(f: Dictionary) -> bool: return der.situation(f) == "finie").map(
				func(f: Dictionary) -> int: return int(f["numero"]))
			var dernier: int = faites.max() if not faites.is_empty() else 0
			var voulues := _planche_quetes.filter(func(n: int) -> bool: return n > dernier)
			if not voulues.is_empty():
				var dit := _commande("/histoire %d" % voulues[0])
				_noter("planche : rien ne commence après %d, /histoire %d -> %s" % [dernier, voulues[0], dit])
				_tricher("planche : quêtes hors planche sautées par /histoire N")
				await _attendre(4.0)
				if not der.quete_en_cours().is_empty():
					continue
		if fiche.is_empty():
			var reste := fiches.filter(func(f: Dictionary) -> bool: return der.situation(f) == "a_venir")
			if not reste.is_empty():
				var f: Dictionary = reste[0]
				bloque_a = "quête %d (%s) ne commence pas : conditions %s, niveau %d" % [int(f["numero"]), f["titre"],
					JSON.stringify(f.get("conditions", {})), _personnage().obtenir_niveau()]
				_lignes.append(_ligne_vide(int(f["numero"]), f["titre"], "histoire_" + str(f["id"]), bloque_a))
			break
		var numero := int(fiche["numero"])
		if _planche != "" and not numero in _planche_quetes:
			var suivantes := _planche_quetes.filter(func(n: int) -> bool: return n > numero)
			if suivantes.is_empty():
				break
			var dit := _commande("/histoire %d" % suivantes[0])
			_noter("planche : quête %d sautée, /histoire %d -> %s" % [numero, suivantes[0], dit])
			_tricher("planche : quêtes hors planche sautées par /histoire N")
			await _attendre(4.0)
			continue
		var ligne := _ligne_vide(numero, fiche["titre"], "histoire_" + str(fiche["id"]), "")
		_ligne_en_cours = ligne
		_debut_quete = _temps
		var id_q := str(fiche["id"])  # la quête par son identifiant (10 et 10b ont le même nombre)
		if _reprise_de != "" and _quete_reprise == "":
			_quete_reprise = id_q
			for f: Dictionary in fiches:
				if der.situation(f) == "finie":
					_faites_avant.append(str(f["id"]))
			_noter("reprise de la partie gardée par %s (%s) : quêtes déjà faites %s ; il reprend à %s" % [_reprise_de,
				_partie_de_depart.get_file(), ", ".join(_faites_avant), id_q])
		if not _debut_de_quete.has(id_q):
			_debut_de_quete[id_q] = _temps
		if _traversee != "" and id_q.begins_with("15_"):
			_cle_en_cours = der.cle_de_l_etape()
			await _placer_les_points(true)
		if _reprise_de != "" and not _points_au_depart:
			_points_au_depart = true  # une partie reprise juste avant la 14 ou la 16 : la barre se règle maintenant, au calme
			_cle_en_cours = der.cle_de_l_etape()
			await _placer_les_points(true)
		_noter("quête %d, %s : commencée ; étapes %s" % [numero, fiche["titre"],
			", ".join(PackedStringArray(fiche["etapes"].map(func(e: Dictionary) -> String: return "%s (%s)" % [e.get("id", "?"), e["type"]])))])
		var debut := _temps
		ligne["commencee"] = _heure(_temps)
		_cle_en_cours = der.cle_de_l_etape()
		if _curieux == null and "curieux=1" in OS.get_cmdline_user_args():
			_curieux = load("res://outils/pilote_curieux.gd").new(self)
			print("CURIEUX | il visite avant chaque quête (pilote_curieux.json), garde son armure jusqu'à la 8, fouille les boss")
		if _curieux != null and _traversee != "" and not _sans_pause():
			await _curieux.avant(der, id_q)
			if _a_terre and not _fini:
				await _se_relever()
				continue
			debut = _temps
			_debut_quete = _temps
			_cle_en_cours = der.cle_de_l_etape()
		if _traversee != "" and _essai_combat == "" and not _sans_pause():
			await _faire_les_courses()  # avant la suite : à manger et à boire, s'il a des pièces
			await _passer_au_coffre()   # le coffre personnel : reprendre après une mort, mettre en réserve
			await _porter_le_meilleur()
		var vus_ecran := 0
		var vus_carte := 0
		var sans_ou: PackedStringArray = []
		var pas_essayes: PackedStringArray = []
		var rouges: PackedStringArray = []
		var arret := ""
		var etapes := 0
		while der.situation(fiche) == "en_cours" and der.quete_en_cours().get("id") == fiche["id"]:
			if _traversee != "" and not _a_terre and not _fini and (not _heros_la() or current_scene != _scene):
				# Une étape a ouvert une autre carte (quête 11 : la gorge, au bout de la route).
				await _prendre_la_nouvelle_carte()
				der = _histoire.deroulement
				if der.situation(fiche) != "en_cours":
					break
			if _traversee != "" and not _a_terre and not _fini and numero != 11 and _sur_une_autre_carte():
				await _attendre_le_retour_de_la_gorge()
				der = _histoire.deroulement
				if der.situation(fiche) != "en_cours":
					break
			var etape: Dictionary = der.etape_en_cours()
			if _reprendre and not _fini and not _a_terre:
				_reprendre = false  # une erreur du pilote entre deux étapes : celle-ci commence propre
			if etape.is_empty() or _fini_sur_mort:
				break
			etapes += 1
			var cle: String = der.cle_de_l_etape()
			if _traversee != "" and cle != _cle_en_cours:
				_lacher_tout()  # une étape finit, ou la carte a changé : aucune touche ne reste tenue
			_cle_en_cours = cle
			if _essai_combat != "" and cle == _etape_d_arrivee:
				return  # l'essai ciblé : arrivé à l'étape d'après le combat
			await _attendre(0.6)  # que l'écran et la minimap suivent
			if _milieu == numero and etapes == 2 and not _milieu_fait:
				# Enregistrer, fermer, rouvrir au milieu de la quête : la même étape doit attendre.
				_milieu_fait = true
				var compte_avant: int = der.compte_de_l_etape()
				_noter("au milieu de la quête %d, étape %s (compte %d) : sauvée, fermée, rouverte" % [numero, cle, compte_avant])
				await _quitter_et_revenir(ligne)
				_histoire = root.get_node("Histoire")
				der = _histoire.deroulement
				var apres: String = der.cle_de_l_etape()
				var dit_milieu := "rechargée au milieu (étape %s, compte %d) : après, étape %s, compte %d" % [cle, compte_avant, apres, der.compte_de_l_etape()]
				ligne["notes"].append(dit_milieu)
				_noter(dit_milieu)
				if apres != cle or der.compte_de_l_etape() != compte_avant:
					rouges.append("rechargée au milieu : l'étape a changé (%s → %s)" % [cle, apres])
				cle = apres
			var photo := _planche != "" or (_dossier_images != "" and numero in _planche_quetes)
			if photo:
				await _photographier(fiche, etape)
			var ecran := _a_l_ecran(der, etape)
			var carte := _sur_la_minimap(etape)
			var ou := _dit_ou(fiche, etape, etapes == 1)
			if ou != "":
				sans_ou.append("%s (%s)" % [etape.get("id", "?"), ou])
				_noter("ROUGE : étape %s : ne dit pas où aller (%s)" % [cle, ou])
			vus_ecran += 1 if ecran else 0
			vus_carte += 1 if carte else 0
			if (_reprise_de == "relais" or _garder_les_parties) and not numero in [14, 16, 17] and _ennemi_eveille(30.0) == null and not _sur_une_autre_carte() and not _dans_un_monde() \
					and _part_de_vie() > 0.7 and _joueur.is_on_floor():
				await _garder_le_calme()
			_noter("étape %s (%s) : « %s » ; à l'écran %s ; minimap %s" % [cle, etape["type"], etape.get("journal", ""),
				"oui" if ecran else "NON", "oui" if carte else "NON"])
			if _curieux != null and cle in _curieux.SANS_COMBAT and _curieux.veut_mourir(cle):
				await _curieux.se_laisser_tuer(cle)
				continue
			if _curieux != null and not _module_presse(etape, cle):
				await _curieux.flaner(der, etape, cle)
				if _a_terre and not _fini or der.cle_de_l_etape() != cle:
					continue
			var dit := await _faire_l_etape(der, etape, cle, ligne)
			if cle in BOSS_A_FOUILLER and der.cle_de_l_etape() != cle and not _a_terre and not _fini and not _fini_sur_mort and _heros_la():
				await _fouiller_le_boss(cle)
			if await _reprendre_l_etape(cle):
				continue
			if _fini_sur_mort:
				break
			if photo and _planche == "":
				await _photographier(fiche, etape, "fait")
			if der.cle_de_l_etape() == cle and der.situation(fiche) == "en_cours":
				# Une seconde fois, comme un joueur qui recommence ce qu'il a lu.
				_noter("étape %s pas finie (%s) : il recommence une fois" % [cle, dit])
				dit = await _faire_l_etape(der, etape, cle, ligne)
				if await _reprendre_l_etape(cle):
					continue
				if _fini_sur_mort:
					break
			if der.cle_de_l_etape() == cle and der.situation(fiche) == "en_cours":
				var pas_su := _ce_que_le_pilote_ne_sait_pas(etape) if not dit.contains("combat de") else ""
				var raison := "%s (%s) : %s" % [etape.get("id", "?"), etape["type"], pas_su if pas_su != "" else dit]
				if pas_su != "":
					pas_essayes.append(raison)
				if _planche == "":
					# Jamais de commande d'essai : la chaîne s'arrête là.
					arret = "étape %s : %s ; %s" % [cle, pas_su if pas_su != "" else dit, "le PILOTE ne sait pas" if pas_su != "" else "à trancher : jeu ou pilote"]
					rouges.append(raison)
					_noter("ARRÊT : " + arret)
					if _traversee != "":
						_arreter_la_traversee("PANNE" if arret.contains("absent de la carte") or arret.contains("introuvable") else "PILOTE", arret)
					elif _sauter_calees:
						_ligne_traversee(id_q, false, "calée, étape %s : %s ; sautée par /histoire %d" % [cle, arret, numero + 1])
					break
				rouges.append(raison)
				var reponse := _commande("/histoire_passer")
				_noter("planche : étape %s passée par /histoire_passer -> %s" % [cle, reponse])
				_tricher("planche : étape passée par /histoire_passer")
				await _attendre(0.5)
				if der.cle_de_l_etape() == cle and der.situation(fiche) == "en_cours":
					break
		if _a_terre and not _fini:
			await _se_relever()
			if _essai_combat != "":
				return  # l'essai ciblé : la partie est perdue
			continue  # la quête en cours relue : celle-ci, ou une d'avant si la mort l'a défaite
		if _fini:
			break
		ligne["etapes"] = etapes
		ligne["ecran"] = "%d / %d" % [vus_ecran, etapes]
		ligne["minimap"] = "%d / %d" % [vus_carte, etapes]
		ligne["ou"] = "%d / %d" % [etapes - sans_ou.size(), etapes]
		if not sans_ou.is_empty():
			ligne["a_revoir"] = "phrase sans repère : " + ", ".join(sans_ou)
			ligne["notes"].append(ligne["a_revoir"])
		if der.situation(fiche) == "finie":
			ligne["finie"] = _heure(_temps)
			if _temps - debut < 1.0:
				rouges.append("finie dans la seconde où elle commence")
			finies.append(numero)
			_quetes_finies.append(numero)
			_durees_de_quete[id_q] = roundi(_temps - float(_debut_de_quete.get(id_q, debut)))
			_ids_finis.append(id_q)
			_morts_a_la_fin_de[id_q] = _morts_traversee
			_ligne_traversee(id_q, true, "")
			_dire_les_pas_faites(der, fiche)
			if _traversee != "":
				_ligne_tableau(fiche)
			# La 13 finit quand Vorndrak arrive, la 16 et la 17 sont le même combat : rien entre les deux,
			# ni sac, ni talents, ni partie quittée puis rouverte (quitter là compte comme une mort).
			if _traversee == "" or not numero in EN_PLEIN_COMBAT:
				await _prendre_l_epee()
				if _facon == null and _traversee != "":
					await _placer_les_points()
				await _garder_la_partie(numero, id_q)
		else:
			rouges.append("pas finie")
		ligne["bloque"] = " ; ".join(rouges)
		ligne["pas_essaye"] = " ; ".join(pas_essayes)
		if not pas_essayes.is_empty():
			ligne["notes"].append("pas essayé : " + ligne["pas_essaye"])
			jamais.append(numero)
		if arret != "" and bloque_a == "":
			bloque_a = "quête %d (%s), %s" % [numero, fiche["titre"], arret]
		if der.situation(fiche) == "finie" and _traversee != "" and numero in EN_PLEIN_COMBAT:
			_noter("quête %d finie en plein combat : il enchaîne, sans quitter ni enregistrer" % numero)
		elif der.situation(fiche) == "finie" and _planche == "":
			# La mort voulue, une fois, dans une partie neuve seulement : sur l'essai, elle repart de zéro.
			if not _mort_faite and not _sans_aide and _depuis <= 1 and _partie_de_depart == "":
				await _mourir(ligne)
				ligne["notes"].append("après la mort, histoire : %s" % ("quête %d en cours" % int(der.quete_en_cours()["numero"])
					if not der.quete_en_cours().is_empty() else "rien en cours"))
				if der.situation(fiche) != "finie":
					# Tout est perdu à la mort : l'histoire repart au début. On la rejoue.
					ligne["notes"].append("l'histoire repart du début : quête %d rejouée" % numero)
					_noter("après la mort, la quête %d est à refaire : on la rejoue" % numero)
					_finir_la_ligne(ligne, debut)
					continue
			await _reparler_a_maelle(ligne)
			if _traversee == "":
				await _quitter_et_revenir(ligne)  # en traversée, la partie reste d'un seul tenant : rouvrir déplaçait le héros (quêtes 1, 6 et 11)
			der = _histoire.deroulement if is_instance_valid(_histoire) else root.get_node("Histoire").deroulement
		_finir_la_ligne(ligne, debut)
		if arret != "" and _sauter_calees and _traversee == "" and numero < 18:
			# La partie de la quête calée reste (alpha_parties/cale_NN.json) ; la suivante, préparée.
			_auto.demander_sauvegarde()
			await _attendre(0.5)
			if FileAccess.file_exists(PARTIE):
				DirAccess.make_dir_recursive_absolute("res://alpha_parties")
				DirAccess.copy_absolute(PARTIE, "res://alpha_parties/calee_%02d.json" % numero)
			var dit_saut := _commande("/histoire %d" % (numero + 1))
			_tricher("quête calée sautée : /histoire N+1 (partie préparée)")
			_noter("quête %d calée : partie gardée (alpha_parties/calee_%02d.json), /histoire %d -> %s" % [numero, numero, numero + 1, dit_saut])
			await _attendre(4.0)
			der = _histoire.deroulement if is_instance_valid(_histoire) else root.get_node("Histoire").deroulement
			if bloque_a != "" and not bloque_a.contains("sautée"):
				bloque_a += " (sautée)"
			continue
		if arret != "":
			break
		if _jusqu_a > 0 and fiches.any(func(f: Dictionary) -> bool: return "%d%s" % [f["numero"], f["suite"]] == _jusqu_a_dite and der.situation(f) == "finie"):
			_noter("morceau voulu jusqu'à la quête %s : fini, il s'arrête là" % _jusqu_a_dite)
			bout_voulu = true
			break
	var toutes := fiches.size()
	var premiere: int = finies.min() if not finies.is_empty() else _depuis
	var suite: int = finies.max() if not finies.is_empty() else 0
	_chaine = "CHAÎNE : quêtes %d à %d sur %d%s, %s%s" % [premiere if premiere > 0 else 1, suite, toutes,
		(" (depuis %s)" % _origine) if _origine != "" else "",
		("bloque à " + bloque_a) if bloque_a != "" else ("rien ne bloque" if suite == toutes else ("morceau fini, arrêté là (jusqu_a=%s)" % _jusqu_a_dite if bout_voulu else "s'arrête sans blocage")),
		(" ; pas essayé par le pilote : %s" % ", ".join(PackedStringArray(jamais.map(func(n: int) -> String: return str(n))))) if not jamais.is_empty() else ""]


const PILOTES_DE_LIEU := {"orages": "res://scripts/lieux/orages/pilote_orages.gd",
	"tumulus": "res://scripts/lieux/tumulus/pilote_tumulus.gd"}
const PILOTE_GARM := "res://scripts/mondes/garm/pilote_garm.gd"
const LIEU_MAX_S := 600.0
const EN_PLEIN_COMBAT := [13, 16, 17]  # finies sans que le combat s'arrête
## Un pilote de lieu ne sert qu'aux quêtes qui visent ce lieu (le numéro au début de la clé d'étape).
const QUETES_DES_LIEUX := {"orages": ["07"], "tumulus": ["09"]}
const PLATEFORMES := {"air": "res://scripts/boss_final/air/pilote_griffon.gd", "eau": "res://scripts/boss_final/eau/pilote_kraken.gd",
	"feu": "res://scripts/boss_final/feu/pilote_phenix.gd", "foudre": "res://scripts/boss_final/foudre/pilote_foudre.gd",
	"terre": "res://scripts/boss_final/terre/pilote_ver.gd"}


## Le village vide (quête 3, village_vide.gd) : comme un joueur qui fouille, il passe près de
## chaque table, puis de chaque porte griffée, puis va à la trappe ; l'enfant sorti, il le
## ramène à Isaure à pied, en l'attendant quand il traîne.
func _fouiller_le_village(der, cle: String) -> String:
	var village := _noeud_au_script("acte1a/village_vide.gd")
	if village == null or not cle.begins_with("03_"):
		return ""
	var etape := cle.get_slice("/", 1)
	if etape == "plancher" and is_instance_valid(village.enfant) and village.etat != 0:
		return await _ramener_l_enfant(village)  # la trappe est déjà ouverte : l'enfant est dehors
	var choses: Array = []
	match etape:
		"tables":
			choses = village.tables
		"portes":
			choses = village.portes
		"plancher":
			if village.trappe != null:
				choses = [village.trappe]
		_:
			return ""
	var vues := 0
	for chose in choses:
		if der.cle_de_l_etape() != cle or not is_instance_valid(chose):
			break
		await _aller_vers(chose, {"tables": 3.0, "portes": 2.0}.get(etape, 1.2), 20.0)
		vues += 1
		await _attendre(1.0)
	var dit := "fouillé le village : %d %s vue(s)" % [vues, etape]
	_noter(dit)
	if etape == "plancher" and is_instance_valid(village.enfant):
		await _attendre(4.0)  # la trappe s'ouvre, l'enfant sort
		dit += " ; " + await _ramener_l_enfant(village)
	return dit


## Ce qui arrête le héros sur la ligne droite vers « point » : le premier objet touché, à hauteur
## de genou et de poitrine, son nom, son chemin et la place du choc.
func _obstacle_vers(point: Vector3) -> String:
	var espace := _joueur.get_world_3d().direct_space_state
	var dits: PackedStringArray = []
	for haut: float in [0.4, 1.2]:
		var de := _joueur.global_position + Vector3.UP * haut
		var a := Vector3(point.x, de.y, point.z)
		var requete := PhysicsRayQueryParameters3D.create(de, a)
		requete.exclude = [_joueur.get_rid()]
		var choc := espace.intersect_ray(requete)
		if choc.is_empty():
			dits.append("rien à %.1f m de haut" % haut)
		else:
			var qui: Object = choc["collider"]
			var nom := str((qui as Node).get_path()) if qui is Node else str(qui)
			dits.append("à %.1f m de haut, %s en %s, à %.1f m" % [haut, nom, _arrondi(choc["position"]), de.distance_to(choc["position"])])
	return " ; ".join(dits)


var _note_d_avant := ""
var _note_d_avant_a := -1.0
var _meme_note := 0
var _boucle_vue := false


## Visible et pas sous terre (un squelette qui se lève est encore couché sous le sol).
func _visible_et_debout(e_brut) -> bool:
	var e: Node = e_brut if is_instance_valid(e_brut) else null  # effacé : null, jamais une erreur à l'appel
	if not e is Node3D or not is_instance_valid(e) or not (e as Node3D).is_inside_tree():
		return false
	if not (e as Node3D).is_visible_in_tree():
		return false
	return not _heros_la() or (e as Node3D).global_position.y > _joueur.global_position.y - 3.0


## Pourquoi on ne le frappe pas : mort, caché, sous terre, laissé, trop loin.
func _pourquoi_pas_frappe(e_brut) -> String:
	var e: Node3D = e_brut if is_instance_valid(e_brut) else null  # effacé : null, jamais une erreur à l'appel
	if not is_instance_valid(e):
		return "parti"
	if e.has_method("est_vivant") and not e.est_vivant():
		return "déjà mort"
	if not e.is_visible_in_tree():
		return "caché (invisible)"
	if _heros_la() and e.global_position.y < _joueur.global_position.y - 1.5:
		return "sous terre, à %.1f m sous le héros" % (_joueur.global_position.y - e.global_position.y)
	return "état %s, à %.0f m, %s" % [str(e.get("etat")), _distance(e), "vu" if _distance(e) < INF else "hors de vue"]


var _vers_l_entree := false


var _en_defense := false
var _coup_repondu := -1.0


## Un coup reçu il y a moins d'une seconde, quoi qu'il fasse (marcher, se débloquer, contourner) :
## il lâche tout et répond (044698 : planté contre le mur de l'église, tué par deux squelettes).
## Vrai s'il a répondu. Jamais deux fois l'une dans l'autre.
func _repondre_au_coup(cible_brut) -> bool:
	if _en_defense or _abri_en_cours or _fini_sur_mort or not _heros_la() or _temps - _coup_recu_a > 1.0 or _coup_recu_a <= _coup_repondu:
		return false
	_coup_repondu = _coup_recu_a  # une réponse par coup : jamais une boucle sans que le temps passe
	_en_defense = true
	_tenir_seulement([])
	_lacher_les_pivots()
	var qui := _ennemi_a_ses_trousses(8.0)
	if qui == null:
		qui = _ennemi_a_ses_trousses(40.0)
	_noter("coup reçu en marchant : il répond%s" % ((" à %s, à %.0f m" % [qui.name, _distance(qui)]) if qui != null else ", sans voir qui"))
	if qui != null:
		await _combattre(qui)
	else:
		await _se_defendre(cible_brut if is_instance_valid(cible_brut) else null)
	_en_defense = false
	return true


## La vie d'un ennemi (StatsVitales, ou sa vie à lui) ; -1 si elle ne se lit pas.
func _vie_de(e_brut) -> int:
	var e: Node = e_brut if is_instance_valid(e_brut) else null  # effacé : null, jamais une erreur à l'appel
	if not is_instance_valid(e):
		return -1
	var stats: Node = e.get_node_or_null("StatsVitales")
	if stats != null and stats.get("pv_courants") != null:
		return int(stats.pv_courants)
	for nom in ["pv", "vie", "pv_courants"]:
		if e.get(nom) != null:
			return int(e.get(nom))
	return -1


## Le bâtiment ouvert (batiment_ouvert.gd : le donjon…) dont [param point] est dedans, à 1 m près ;
## null s'il est dehors. Lu dans le jeu : ses collisions (la boîte de son StaticBody), sa porte.
func _batiment_de(point: Vector3) -> Node3D:
	for n: Node in get_nodes_in_group("batiments_ouverts"):
		if n is Node3D and is_instance_valid(n) and n.is_inside_tree() and n.has_method("devant") and n.has_method("porte") and n.porte(point):
			return n
	return null


var _bloque_pos := Vector3(INF, INF, INF)
var _bloque_ici := 0


func _sortir_du_coin(cible_brut) -> void:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	var vers := cible.global_position - _joueur.global_position
	vers.y = 0.0
	var gauche := Vector3.UP.cross(vers).normalized()  # à gauche de qui regarde vers la cible
	var etape := _bloque_ici - 3
	var quoi := ["il saute", "recul de 3 m, puis à gauche", "recul de 3 m, puis à droite", "recul de 3 m, puis un détour de 10 m à gauche",
		"recul de 3 m, puis un détour de 10 m à droite"]
	if etape >= quoi.size():
		_noter("bloqué %d fois en %s : il refait son chemin d'ici" % [_bloque_ici, _arrondi(_joueur.global_position)])
		_bloque_ici = 0
		_bloque_pos = Vector3(INF, INF, INF)
		return
	_noter("bloqué %d fois en %s vers %s : %s ; devant : %s" % [_bloque_ici, _arrondi(_joueur.global_position), _arrondi(cible.global_position),
		quoi[etape], _obstacle_vers(cible.global_position)])
	if etape == 0:
		_touche(KEY_W, true)
		_orienter(vers)
		await _appuyer(KEY_SPACE)
		await _attendre(0.8)
		_touche(KEY_W, false)
		return
	var ici := _joueur.global_position
	await _aux_touches_vers(ici - vers.normalized() * 3.0, 3.0)
	var cote: Vector3 = gauche if etape in [1, 3] else -gauche
	var loin := 10.0 if etape >= 3 else 3.5
	var biais := ici - vers.normalized() * 3.0 + cote * loin
	await _aux_touches_vers(biais, 6.0)
	await _aux_touches_vers(biais + vers.normalized() * (loin + 3.0), 6.0)


## Un personnage (un corps qui bouge, pas le décor) entre le héros et [param point], à moins de
## 3 m : le rayon du regard, à hauteur de poitrine.
func _personnage_devant(point: Vector3) -> Node3D:
	if not _heros_la():
		return null
	var espace := _joueur.get_world_3d().direct_space_state
	var de := _joueur.global_position + Vector3.UP * 1.0
	var vers := Vector3(point.x, de.y, point.z) - de
	if vers.length() < 0.1:
		return null
	var requete := PhysicsRayQueryParameters3D.create(de, de + vers.normalized() * minf(3.0, vers.length()))
	requete.exclude = [_joueur.get_rid()]
	var choc := espace.intersect_ray(requete)
	var qui: Object = choc.get("collider")
	return qui as Node3D if qui is CharacterBody3D or qui is RigidBody3D else null


## Le prochain point du chemin à pied vers « vers », d'après la carte des chemins des ennemis
## (navigation_ennemis.gd) ; tout droit si elle n'est pas prête.
## Un mur de la cour refermé (12) : la carte des chemins du jeu passe encore par l'ancien trou si la partie s'est
## ouverte avec lui (051430). S'il le faut, il prend la porte de droite, comme un joueur qui voit le mur.
const PORTE_DE_DROITE := Vector3(93.5, 0.0, 30.0)
var _ancien_trou := Vector3.INF


func _mur_referme(ou: Vector3) -> void:
	_ancien_trou = ou


func _par_la_porte_de_droite(route: PackedVector3Array) -> bool:
	if _ancien_trou == Vector3.INF or _sur_une_autre_carte():
		return false
	for i in route.size() - 1:
		var a := route[i]
		var b := route[i + 1]
		if (a.z - _ancien_trou.z) * (b.z - _ancien_trou.z) <= 0.0 and absf(a.z - b.z) > 0.01 \
				and absf(lerpf(a.x, b.x, (_ancien_trou.z - a.z) / (b.z - a.z)) - _ancien_trou.x) < 3.4:
			return true
	return false


func _prochain_pas(vers: Vector3) -> Vector3:
	var dedans := _sortie_de_la_cour(vers)
	if _portail_entre(dedans):
		var detour := _pas_entre_les_portails(dedans)
		if detour != Vector3.INF:
			_plan_suivi_a = _temps
			return detour
	var recul := _revenir_sur_ses_pas(vers)
	if recul == Vector3.INF:
		vers = _sans_passer_la_crete(vers)
		recul = _retour[0] if not _retour.is_empty() else Vector3.INF
	if recul != Vector3.INF:
		if Vector2(recul.x - _joueur.global_position.x, recul.z - _joueur.global_position.z).length() < 26.0:
			return recul  # de l'un de ses pas au suivant, ou la porte : tout droit
		vers = recul
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name == "NavigationEnnemis" and nav.has_method("chemin"):
			var route: PackedVector3Array = nav.chemin(_joueur.global_position, vers)
			if _par_la_porte_de_droite(route):
				var ici := _joueur.global_position
				var sens := 1.0 if ici.z >= PORTE_DE_DROITE.z else -1.0
				var devant := PORTE_DE_DROITE + Vector3(0.0, ici.y, 3.0 * sens)
				if Vector2(devant.x - ici.x, devant.z - ici.z).length() < 1.8 or absf(ici.x - PORTE_DE_DROITE.x) < 1.2 and absf(ici.z - PORTE_DE_DROITE.z) < 3.2:
					return PORTE_DE_DROITE + Vector3(0.0, ici.y, -3.5 * sens)
				vers = devant
				route = nav.chemin(ici, vers)
			for point in route:
				if Vector2(point.x - _joueur.global_position.x, point.z - _joueur.global_position.z).length() > 1.5:
					return point
	return vers


# --- Contourner la montagne --------------------------------------------------------------------
# Le chemin des ennemis va au plus court, par la crête s'il le faut ; le héros en court, décolle dans
# la descente et tombe de vingt-cinq mètres : toute sa vie d'un coup (045526, traite 2 ; 046070). Un
# joueur voit la montagne et prend la plaine : si le chemin grimpe, on essaie des détours de part et
# d'autre et l'on garde le moins cher, en comptant ce qu'il faut monter.
const MONTER_M := 12.0       # un chemin qui monte moins que ça est suivi tel quel
const PRIX_DU_METRE := 8.0   # un mètre à monter vaut huit mètres de marche
var _relais := Vector3.INF   # par où il passe d'abord
var _relais_pour := Vector3.INF
var _crete_vue_a := -100.0


func _sans_passer_la_crete(vers: Vector3) -> Vector3:
	if _traversee == "" or not _heros_la():
		return vers
	var ici := _joueur.global_position
	if _relais != Vector3.INF:
		if _relais_pour.distance_to(vers) > 25.0 or Vector2(_relais.x - ici.x, _relais.z - ici.z).length() < 15.0:
			_relais = Vector3.INF  # il y est, ou il va ailleurs
			_crete_vue_a = -100.0
		else:
			return _relais
	if Vector2(vers.x - ici.x, vers.z - ici.z).length() < 80.0 or _temps - _crete_vue_a < 8.0:
		return vers
	_crete_vue_a = _temps
	var direct := _prix_du_chemin(ici, vers)
	# La porte d'abord : une partie rouverte au nord y a laissé son premier pas, et refaire les siens menait tout
	# droit au mur invisible de la montagne (059947, quête 12, pris devant la porte ouverte).
	if direct["prix"] == INF and (_par_la_porte_de_guerre(vers) or _chercher_ses_pas(vers)):
		return vers
	if direct["monte"] <= maxf(MONTER_M, vers.y - ici.y + 4.0):
		return vers
	var axe := Vector3(vers.x - ici.x, 0.0, vers.z - ici.z)
	var travers := axe.normalized().rotated(Vector3.UP, PI / 2.0)
	var mieux: Dictionary = direct
	for part: float in [0.3, 0.5, 0.7]:
		for ecart: float in [-60.0, 60.0, -120.0, 120.0, -180.0, 180.0]:
			var ou := _hauteur_de_la_terre(ici + axe * part + travers * ecart)
			if ou == Vector3.INF:
				continue
			var aller := _prix_du_chemin(ici, ou)
			if aller["prix"] >= mieux["prix"]:
				continue
			var suite := _prix_du_chemin(ou, vers)
			if aller["prix"] + suite["prix"] < mieux["prix"]:
				mieux = {"prix": aller["prix"] + suite["prix"], "monte": aller["monte"] + suite["monte"], "par": ou}
	if not mieux.has("par") or mieux["prix"] > direct["prix"] * 0.85:
		return vers
	_relais = mieux["par"]
	_relais_pour = vers
	_noter("le chemin vers %s passe la crête (%d m à monter) : il contourne par %s (%d m à monter)" % [_arrondi(vers), roundi(direct["monte"]),
		_arrondi(_relais), roundi(mieux["monte"])])
	return _relais


# Ce que coûte un chemin à pied : sa longueur, et huit fois ce qu'il monte. Le terrain est lu tous les 6 m.
func _prix_du_chemin(de: Vector3, a: Vector3) -> Dictionary:
	var rien := {"prix": INF, "monte": INF}
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name != "NavigationEnnemis" or not nav.has_method("chemin"):
			continue
		var route: PackedVector3Array = nav.chemin(de, a)
		if route.is_empty() or Vector2(route[-1].x - a.x, route[-1].z - a.z).length() > 12.0:
			return rien
		var long := 0.0
		var monte := 0.0
		var avant := de
		var haut := de.y
		for point in route:
			var pas := maxi(1, ceili(Vector2(point.x - avant.x, point.z - avant.z).length() / 6.0))
			for i in range(1, pas + 1):
				var sol := _hauteur_de_la_terre(avant.lerp(point, float(i) / pas))
				if sol != Vector3.INF:
					monte += maxf(sol.y - haut, 0.0)
					haut = sol.y
			long += Vector2(point.x - avant.x, point.z - avant.z).length()
			avant = point
		return {"prix": long + monte * PRIX_DU_METRE, "monte": monte}
	return rien


# Le terrain sous ce point : ni toit, ni arbre, ni dôme. Vector3.INF s'il n'y en a pas.
func _hauteur_de_la_terre(ou: Vector3) -> Vector3:
	var exclus: Array[RID] = [_joueur.get_rid()]
	for essai in 8:
		var rayon := PhysicsRayQueryParameters3D.create(Vector3(ou.x, 190.0, ou.z), Vector3(ou.x, -50.0, ou.z), 0xFFFFFFFF, exclus)
		var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			return Vector3.INF
		if touche["collider"] is Node and "/Terrain/" in str((touche["collider"] as Node).get_path()):
			return touche["position"]
		exclus.append(touche["rid"])
	return Vector3.INF


## L'enfant du village vide est sorti de sous la trappe : on ne retourne pas au village sans lui.
func _enfant_dehors(cle: String) -> bool:
	if not cle.begins_with("03_"):
		return false
	var village := _noeud_au_script("acte1a/village_vide.gd")
	return village != null and is_instance_valid(village.enfant) and village.etat != 0


func _ramener_l_enfant(village_brut) -> String:
	var village: Node3D = village_brut if is_instance_valid(village_brut) else null  # effacé : null, jamais une erreur à l'appel
	var isaure := _pnj(_pnj_a_qui_le_ramener())
	if isaure == null:
		return "Isaure introuvable"
	var debut := _temps
	var meilleure := INF
	var coince := 0
	while _distance(isaure) > 10.0 and _temps - debut < 600.0:
		var ennemi := _ennemi_proche(10.0)
		if ennemi != null:
			await _tuer(ennemi)
			continue
		if is_instance_valid(village.enfant) and village.enfant.global_position.distance_to(_joueur.global_position) > 12.0:
			# Trop loin, il s'arrête et attend : on revient vers lui, à pied.
			await _aller_vers(village.enfant, 4.0, 3.0, true)
			await _attendre(0.5)
			continue
		# À pied, par les chemins (navigation_ennemis.gd) : par la porte, pas à travers le mur.
		# Coincé (rien gagné en 6 s) : tout droit, puis un pas de côté, à gauche, à droite.
		var d := _distance(isaure)
		if d < meilleure - 0.5:
			meilleure = d
			coince = 0
		else:
			coince += 1
		var facon: String = ["chemin", "droit", "gauche", "droite"][(coince / 4) % 4]
		if coince > 0 and coince % 2 == 0 and await _ouvrir_une_porte_proche():
			coince = 0
			continue
		if coince > 0 and coince % 4 == 0:
			_noter("coincé en %s, Isaure à %.0f m, devant lui : %s ; il essaie « %s »" % [_arrondi(_joueur.global_position), d,
				_obstacle_vers(isaure.global_position), facon])
		# Une porte du château restée fermée devant lui : il l'ouvre, comme avec F.
		for porte: Node in get_nodes_in_group("portes_du_chateau"):
			if porte.a_portee() and not porte.ouverte:
				_noter("ouvre %s, fermée devant lui : %s" % [porte.name, porte.basculer()])
				await _attendre(1.5)
		var pas := Marker3D.new()
		_scene.add_child(pas)
		match facon:
			"chemin":
				pas.global_position = _prochain_pas(isaure.global_position)
			"droit":
				pas.global_position = isaure.global_position
			_:
				var vers := isaure.global_position - _joueur.global_position
				var cote := Vector3(-vers.z, 0.0, vers.x).normalized() * (4.0 if facon == "gauche" else -4.0)
				pas.global_position = _joueur.global_position + cote
		await _aller_vers(pas, 0.8, 1.5, true)
		if is_instance_valid(pas):  # partie avec l'ancienne carte
			pas.queue_free()
	var loin: float = village.enfant.global_position.distance_to(_joueur.global_position) if is_instance_valid(village.enfant) else -1.0
	_noter("ramené l'enfant à pied : Isaure à %.0f m, l'enfant à %.0f m du héros" % [_distance(isaure), loin])
	return "enfant ramené à pied (à %.0f m du héros)" % loin


## Ce qui se monte : la rampe du phare (au pas, W, tourné le long de la rampe, comme
## _monter_la_rampe de test_histoire_acte1b.gd) ; le pont du navire fantôme (posé contre
## la trappe, comme le test : déplacement direct, dit).
func _monter_ce_qui_se_monte(der, cle: String) -> String:
	var phare := _noeud_au_script("histoire_acte1b/phare.gd")
	if phare != null and _distance(phare) < 40.0 and "reglages" in phare and (cle.ends_with("/sommet")
			or cle.ends_with("/allumer") and phare.to_local(_joueur.global_position).y < float(phare.hauteur) - 1.0):
		# La rampe, lue dans le jeu (phare.gd, reglages.rampe : rayon, angle du départ, tours) :
		# son pied, au sol, là où elle part ; jamais un point recopié.
		var rampe: Dictionary = phare.reglages["rampe"]
		var R := float(rampe["rayon_m"])
		var a := deg_to_rad(float(rampe["depart_deg"])) - 0.12
		var pied: Vector3 = phare.to_global(Vector3(cos(a), 0.0, sin(a)) * R)
		var repere := Marker3D.new()
		_scene.add_child(repere)
		var ici0 := phare.to_local(_joueur.global_position)
		var r_tour := float(phare.reglages["tour"]["rayon_m"]) + float(phare.reglages["tour"]["epaisseur_m"])
		if Vector2(ici0.x, ici0.z).length() < r_tour:
			# Entré dans la tour (le repère du but est en son milieu) : ressortir par la porte, vers +x.
			_noter("dans la tour, en %s : il ressort par la porte" % _arrondi(_joueur.global_position))
			repere.global_position = phare.to_global(Vector3(r_tour + 2.5, 0.0, 0.0))
			await _aller_vers(repere, 1.0, 8.0, true)
			ici0 = phare.to_local(_joueur.global_position)
		# Au pied de la rampe par le dehors : en arc autour de la tour, jamais par la porte ouverte.
		var depuis := atan2(ici0.z, ici0.x)
		for i in 7:
			var b := lerp_angle(depuis, a, (i + 1) / 7.0)
			repere.global_position = phare.to_global(Vector3(cos(b), 0.0, sin(b)) * (r_tour + 2.5))
			await _aller_vers(repere, 1.2, 5.0, true)
		repere.global_position = pied
		await _aller_vers(repere, 1.0, 8.0, true)
		for essai in 4:
			# Comme un joueur : il insiste, un saut vers le pied de la rampe (une butte sous la tour).
			if _distance(repere) <= 1.5 or _fini_sur_mort or not _heros_la():
				break
			_touche(KEY_W, true)
			_orienter(repere.global_position - _joueur.global_position)
			await _appuyer(KEY_SPACE)
			await _aller_vers(repere, 1.0, 6.0, true)
		_touche(KEY_W, false)
		if _distance(repere) > 1.5 and _traversee != "":
			_noter("pied de la rampe pas atteint à %.1f m, en %s : il monte d'où il est, en sautant" % [_distance(repere), _arrondi(_joueur.global_position)])
		elif _distance(repere) > 1.5:
			# Une aide, hors traversée seulement, et il le dit.
			_tricher("déplacement direct : posé au pied de la rampe du phare (pas rejoint à pied)")
			await _teleporter(pied)
		if is_instance_valid(repere):  # partie avec l'ancienne carte
			repere.queue_free()
		var plus_haut := -INF
		var sauts := 0
		var haut_avant := -INF
		_touche(KEY_W, true)
		for i in 60 * 60:
			var ici := phare.to_local(_joueur.global_position)
			plus_haut = maxf(plus_haut, ici.y)
			# Le bas de la rampe plus haut que le sol (une butte sous la tour) : il saute pour l'attraper,
			# s'il n'a rien gagné en hauteur depuis une seconde.
			if i % 60 == 59:
				if ici.y < haut_avant + 0.3 and sauts < 6:
					sauts += 1
					_noter("rampe : rien gagné en 1 s (%.1f m, héros en %s) : il saute (%d)" % [ici.y, _arrondi(_joueur.global_position), sauts])
					await _appuyer(KEY_SPACE)
				haut_avant = ici.y
			if ici.y > float(phare.hauteur) - 0.2 or der.cle_de_l_etape() != cle and not _essai_rampe:
				break
			var angle := atan2(ici.z, ici.x)
			var a_plat := Vector2(ici.x, ici.z).length()
			var devant := Vector3(-sin(angle), 0.0, cos(angle)) * 4.0 + Vector3(cos(angle), 0.0, sin(angle)) * (R - a_plat) * 3.0
			var dir: Vector3 = phare.global_transform.basis * devant
			_orienter(dir)
			await physics_frame
			_temps += 1.0 / 60.0
		_noter("rampe du phare : %.1f m sur %.1f, %d saut(s) en chemin" % [plus_haut, float(phare.hauteur), sauts])
		# En haut, sans s'arrêter (W toujours tenu) : tourné vers la dalle, il saute dessus, comme le
		# vrai joueur, de (-119.0, 14.3, -164.7) vers (-120.5, 14.92, -165.8).
		var rayon := float(phare.reglages["tour"]["rayon_m"]) + 0.6
		var milieu := Marker3D.new()
		_scene.add_child(milieu)
		milieu.global_position = phare.to_global(Vector3.UP * float(phare.hauteur))  # le milieu de la dalle du sommet
		var bord := _obstacle_vers(milieu.global_position)
		for saut in 3:
			var la := phare.to_local(_joueur.global_position)
			if Vector2(la.x, la.z).length() < float(phare.reglages["tour"]["rayon_m"]) - 0.3 and la.y > float(phare.hauteur) - 0.3 \
					or phare.has_method("au_sommet") and phare.au_sommet(la):
				break  # en haut, comme le jeu le lit (phare.gd, au_sommet) : le foyer se rejoint ensuite
			if la.y < float(phare.hauteur) - 2.0:
				_noter("tombé de la rampe (%.1f m) : il n'essaie plus de sauter" % la.y)
				break
			# Le palier du haut mène à plat à la dalle : d'abord s'arrêter, se tourner vers le
			# milieu, et marcher ; sauter seulement si la marche n'a rien donné (043719 : un saut
			# pris de biais le jetait par-dessus le bord).
			var marcher := saut == 0 or la.y > float(phare.hauteur) - 0.3  # déjà à hauteur de la dalle : il marche (043765)
			_noter("au bout de la rampe (%.1f m de haut, %.1f m du centre), devant : %s ; %s (%d)" % [la.y,
				Vector2(la.x, la.z).length(), _obstacle_vers(milieu.global_position),
				"il se tourne vers le milieu et marche" if marcher else "il saute sur la dalle", saut + 1])
			_touche(KEY_W, false)
			for f in 60:
				if _orienter(milieu.global_position - _joueur.global_position):
					break
				await physics_frame
				_temps += 1.0 / 60.0
			_lacher_les_pivots()
			_touche(KEY_W, true)
			if not marcher:
				await _appuyer(KEY_SPACE)
			for f in (90 if marcher else 50):
				var vers := milieu.global_position - _joueur.global_position
				_orienter(vers)
				await physics_frame
				_temps += 1.0 / 60.0
			_touche(KEY_W, false)
			_lacher_les_pivots()
			await _attendre(0.3)
		_touche(KEY_W, false)
		_lacher_les_pivots()
		var en_haut: bool = phare.has_method("au_sommet") and phare.au_sommet(phare.to_local(_joueur.global_position))
		if not en_haut:
			await _aller_vers(milieu, 0.8, 3.0, true)
			en_haut = phare.has_method("au_sommet") and phare.au_sommet(phare.to_local(_joueur.global_position))
		if not en_haut and _distance(milieu) > 2.0 and not _sans_aide:
			_tricher("déplacement direct : posé sur la dalle du phare, la rampe montée à pied jusqu'à %.1f m" % plus_haut)
			await _teleporter(milieu.global_position)
		if is_instance_valid(milieu):  # partie avec l'ancienne carte
			milieu.queue_free()
		var ici := phare.to_local(_joueur.global_position)
		var du_centre := Vector2(ici.x, ici.z).length()
		_noter("sur la dalle du phare : %.1f m de haut, %.1f m du centre (il faut moins de %.1f) ; héros en %s ; d'abord devant lui : %s" % [ici.y,
			du_centre, rayon, _joueur.global_position, bord])
		return "rampe montée à pied jusqu'à %.0f m, puis %.1f m du centre de la dalle (héros en %.1f, %.1f, %.1f)" % [plus_haut, du_centre,
			_joueur.global_position.x, _joueur.global_position.y, _joueur.global_position.z]
	var cale := _noeud_au_script("histoire_acte1b/cale.gd")
	if cale != null and cale.has_method("navire") and (cle.ends_with("/cale") or cle.ends_with("/cloche")):
		var navire = cale.navire()
		if navire == null:
			return ""
		var deja = navire.get("pont")
		var a_pied: String = "déjà à bord" if deja != null and deja.porte(_joueur) else await _monter_a_bord(navire)
		var pont = navire.get("pont")
		if pont == null:
			return a_pied
		if not pont.porte(_joueur):
			_tricher("déplacement direct : posé sur le pont du navire fantôme, contre la trappe (pas monté à pied)")
			await _teleporter(pont.to_global(_point_du_navire(navire, "trappe")))
			return a_pied + " ; posé sur le pont du navire ; " + await _arracher_la_trappe(navire)
		return a_pied + " ; " + await _arracher_la_trappe(navire)
	return ""


var _sur_la_rampe := false


## Monté sur son dragon sans le vouloir (F devant un corps, le dragon juste à côté : quête 15, 053264) : à six
## mètres de haut, il n'entre plus nulle part. F encore, et il attend d'être au sol.
func _descendre_du_dragon() -> void:
	if _cle_en_cours.begins_with("16_") or _cle_en_cours.begins_with("17_"):
		return
	var monture := get_first_node_in_group("dragon_allie")
	if monture == null or monture.get("en_selle") != true:
		return
	_noter("monté sur son dragon sans le vouloir, en %s : F, il descend" % _arrondi(_joueur.global_position))
	print("MONTÉ PAR ERREUR | %s | il descend de son dragon" % _cle_en_cours)
	_lacher_tout()
	for essai in 4:
		if _fini_sur_mort or not _heros_la() or not is_instance_valid(monture) or monture.get("en_selle") != true:
			break
		await _appuyer(KEY_F)
		await _attendre(1.5)
	var depuis := _temps
	while _heros_la() and not _joueur.is_on_floor() and _temps - depuis < 15.0:
		await _attendre(0.3)


## En haut du phare, et ce qu'il cherche est en bas : il redescend par la rampe, comme il est monté
## (044795 : il sautait, 16 m de chute, 3563 points de vie, puis cinq minutes de repos). La rampe
## est lue dans phare.gd (reglages.rampe) : son rayon, l'angle du départ, ses tours.
func _descendre_du_phare(vers: Vector3) -> void:
	if _joueur.global_position.y < 5.0 or _cle_en_cours.begins_with("04_"):
		return
	var phare := _noeud_au_script("histoire_acte1b/phare.gd")
	if phare == null or not "reglages" in phare:
		return
	var rampe: Dictionary = phare.reglages["rampe"]
	var R := float(rampe["rayon_m"])
	var la := phare.to_local(_joueur.global_position)
	if Vector2(la.x, la.z).length() > R + 1.5 or la.y < 4.0 or phare.to_local(vers).y > la.y - 3.0:
		return
	_sur_la_rampe = true
	var depuis := _temps
	var pv: int = _personnage().obtenir_pv()
	var haut := la.y
	var fin := deg_to_rad(float(rampe["depart_deg"])) + float(rampe["tours"]) * TAU
	_touche(KEY_SHIFT, true)  # il marche : en courant, la vue ne tourne pas assez vite pour la rampe
	if la.y > float(phare.hauteur) - 0.6:
		# Sur la dalle : autour du foyer, à mi-rayon, jusqu'en face du palier ; le palier ; puis le
		# premier pas de la descente. Tourné d'abord, W ensuite : la rampe a 1,5 m de large.
		var ici := atan2(la.z, la.x)
		var points: Array[Vector3] = []
		if Vector2(la.x, la.z).length() < 3.4:
			for i in 4:
				var b := lerp_angle(ici, fin + 0.3, (i + 1) / 4.0)
				points.append(Vector3(cos(b), 0.0, sin(b)) * 2.4)
		points.append(Vector3(cos(fin + 0.25), 0.0, sin(fin + 0.25)) * (R - 0.2))
		points.append(Vector3(cos(fin - 0.1), 0.0, sin(fin - 0.1)) * R)
		for point in points:
			var t0 := _temps
			while _temps - t0 < 6.0 and not _fini_sur_mort and _heros_la():
				la = phare.to_local(_joueur.global_position)
				var vers_point := Vector3(point.x - la.x, 0.0, point.z - la.z)
				if vers_point.length() < 0.3:
					break
				_avancer_tourne(phare.global_transform.basis * vers_point)
				await physics_frame
	depuis = _temps
	var plus_bas := INF
	var plus_bas_a := _temps
	while _temps - depuis < 90.0 and not _fini_sur_mort and _heros_la():
		la = phare.to_local(_joueur.global_position)
		var a_plat := Vector2(la.x, la.z).length()
		if la.y < 0.8 or a_plat > R + 2.0:
			break
		var angle := atan2(la.z, la.x)
		# Un point de la rampe 1 m plus bas sur l'hélice, un peu au-delà du milieu : contre la tour,
		# le rebord du haut est plus raide.
		var b := angle - 1.0 / R
		_avancer_tourne(phare.global_transform.basis * (Vector3(cos(b), 0.0, sin(b)) * (R + 0.1) - Vector3(la.x, 0.0, la.z)))
		if la.y < plus_bas - 0.1:
			plus_bas = la.y
			plus_bas_a = _temps
		elif _temps - plus_bas_a > 3.0:
			plus_bas_a = _temps
			_noter("rampe, descente : rien perdu en 3 s, à %.2f m, %.2f m du centre, angle %.0f°, cap %.2f, W %s, devant : %s" % [la.y, a_plat,
				rad_to_deg(angle), float(_joueur.get("cap")), str(_voulues.get(KEY_W, false)), _obstacle_vers(phare.to_global(Vector3(cos(b), la.y / R, sin(b)) * R))])
			await _appuyer(KEY_SPACE)
		await physics_frame
	_touche(KEY_SHIFT, false)
	_touche(KEY_W, false)
	_lacher_les_pivots()
	_sur_la_rampe = false
	if not _fini_sur_mort and _heros_la():
		_noter("phare : descendu par la rampe de %.0f m à %.1f m, en %d s, vie %d → %d, héros en %s" % [haut,
			phare.to_local(_joueur.global_position).y, roundi(_temps - depuis), pv, _personnage().obtenir_pv(), _arrondi(_joueur.global_position)])


## En haut d'une tour à colimaçon (celles du dôme, quête 15), et ce qu'il cherche est en bas : il redescend
## comme il est monté (050858 : il poussait contre le mur, à 33 m, puis il est tombé). L'escalier est lu
## dans la scène (escalier_colimacon.gd) ; sur le palier, il fait le tour du trou jusqu'à la dernière marche.
func _descendre_de_la_tour(vers: Vector3) -> void:
	if _joueur.global_position.y < 6.0:
		return
	var tour: Node3D = null
	var escalier: Node3D = null
	for b: Node in get_nodes_in_group("batiments_ouverts"):
		if not b is Node3D or Vector2(b.global_position.x - _joueur.global_position.x, b.global_position.z - _joueur.global_position.z).length() > 9.5:
			continue
		for n: Node in b.find_children("*", "Node3D", true, false):
			if n.get_script() != null and str(n.get_script().resource_path).ends_with("escalier_colimacon.gd"):
				tour = b
				escalier = n
	if escalier == null or not tour.has_method("devant"):
		return
	var la := escalier.to_local(_joueur.global_position)
	if la.y < 4.0 or escalier.to_local(vers).y > la.y - 4.0:
		return
	_sur_la_rampe = true
	var depuis := _temps
	var haut := la.y
	var milieu := (float(escalier.rayon_interieur) + float(escalier.rayon_sortie)) / 2.0
	var total := float(escalier.angle_total)
	var angle := total
	_touche(KEY_SHIFT, true)
	if la.y > float(escalier.hauteur) - 0.8:
		# Autour du trou, entre le garde-corps et le mur, jusqu'au-delà de la dernière marche.
		var bord := float(escalier.rayon_sortie) + 0.75
		var fin := deg_to_rad(total + float(escalier.angle_depart) + 22.0)
		var ici := atan2(la.x, la.z)
		if Vector2(la.x, la.z).length() > milieu + 0.6 or absf(angle_difference(ici, fin)) > 0.5:
			for i in range(1, 9):
				var b := lerp_angle(ici, fin, i / 8.0)
				await _au_pas_vers(escalier.to_global(Vector3(sin(b) * bord, la.y, cos(b) * bord)), 0.5, 4.0)
		await _au_pas_vers(escalier.to_global(escalier.point(total, milieu)), 0.5, 5.0)
	else:
		# Déjà dans l'escalier : la marche où il est, d'après sa hauteur.
		angle = total * clampf(la.y / float(escalier.hauteur), 0.0, 1.0)
	var rates := 0
	while angle > 0.0 and rates < 8 and not _fini_sur_mort and _heros_la():
		var pas := maxf(angle - 18.0, 0.0)
		if await _au_pas_vers(escalier.to_global(escalier.point(pas, milieu)), 0.6, 4.0):
			angle = pas
			rates = 0
			continue
		rates += 1
		await _appuyer(KEY_SPACE)
		await _attendre(0.4)
		if _heros_la():
			angle = clampf(total * escalier.to_local(_joueur.global_position).y / float(escalier.hauteur), 0.0, total)
	_touche(KEY_SHIFT, false)
	if not _fini_sur_mort and _heros_la():
		_noter("tour : descendu de %.0f m à %.1f m par l'escalier, en %d s, héros en %s" % [haut, escalier.to_local(_joueur.global_position).y,
			roundi(_temps - depuis), _arrondi(_joueur.global_position)])
		# Le couloir de l'entrée, puis dehors.
		var dehors: Vector3 = tour.devant()
		var dedans := escalier.global_position.lerp(dehors, 0.5)
		await _au_pas_vers(Vector3(dedans.x, _joueur.global_position.y, dedans.z), 0.6, 6.0)
		await _ouvrir_une_porte_proche()
		await _au_pas_vers(dehors, 1.0, 8.0)
	_touche(KEY_W, false)
	_lacher_les_pivots()
	_sur_la_rampe = false


## Vers ce point, tourné d'abord ; vrai s'il y est, à [param rayon] m à plat et 1,6 m de haut près.
func _au_pas_vers(ou: Vector3, rayon: float, limite: float) -> bool:
	var depuis := _temps
	while _temps - depuis < limite and not _fini_sur_mort and _heros_la():
		var ecart := ou - _joueur.global_position
		if Vector2(ecart.x, ecart.z).length() < rayon and absf(ecart.y) < 1.6:
			_touche(KEY_W, false)
			return true
		_avancer_tourne(Vector3(ecart.x, 0.0, ecart.z))
		await physics_frame
	_touche(KEY_W, false)
	return false


## W seulement une fois tourné vers [param vers] (20 degrés) : un pas sûr, au bord du vide.
func _avancer_tourne(vers: Vector3) -> void:
	_orienter(vers, true)
	var bon := absf(angle_difference(float(_joueur.get("cap")), atan2(vers.x, vers.z))) < 0.35
	if bool(_voulues.get(KEY_W, false)) != bon:
		_touche(KEY_W, bon)


## Le trajet du joueur jusqu'au pont du navire fantôme (le test de la quête 5, dans le repère
## du navire : x vers la côte, z vers la proue) : dans l'eau jusqu'au pied du mât cassé, le
## long du mât, l'escalier côté côte jusqu'au pont arrière, puis la trappe.
## Le chemin du mât cassé, lu dans les réglages du navire (navire_fantome.json, « captifs.chemin » :
## celui des captifs qui descendent de la trappe à la grève, dans le repère du pont) : à l'envers
## pour monter, sans le premier point (dans la cale).
func _route_du_mat(navire) -> Array[Vector3]:
	var L: Array[Vector3] = []
	var chemin: Array = navire.reglages.get("captifs", {}).get("chemin", []) if navire.get("reglages") is Dictionary else []
	for i in range(chemin.size() - 1, 0, -1):
		var p: Array = chemin[i]
		L.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	return L


## Le chemin des captifs : le dernier point sur le pont (avant la chute), et celui où ils tombent.
func _saut_des_captifs(navire) -> Array[Vector3]:
	var chemin: Array = navire.reglages.get("captifs", {}).get("chemin", []) if navire.get("reglages") is Dictionary else []
	for i in range(chemin.size() - 1):
		if float(chemin[i + 1][1]) < float(chemin[i][1]) - 2.0:
			return [Vector3(float(chemin[i][0]), float(chemin[i][1]), float(chemin[i][2])),
				Vector3(float(chemin[i + 1][0]), float(chemin[i + 1][1]), float(chemin[i + 1][2]))]
	return [Vector3.ZERO, Vector3.ZERO]


func _point_du_navire(navire, quoi: String, i := -1) -> Vector3:
	var r: Dictionary = navire.reglages if navire.get("reglages") is Dictionary else {}
	var v: Array = r.get(quoi, {}).get("place", []) if i < 0 else r.get("captifs", {}).get("chemin", [])[i]
	return Vector3(float(v[0]), float(v[1]), float(v[2])) if v.size() == 3 else Vector3.ZERO


## À pied : descendre à la grève au pied du phare (le chemin des ennemis), attendre le navire,
## aller au-devant du pied du mât, puis le trajet, la touche avancer tenue, un saut s'il bute.
## Ce qu'il a fait, en clair ; le héros à bord ou non, c'est à l'appelant de le voir.
func _monter_a_bord(navire) -> String:
	var couloir: Dictionary = navire.reglages["couloir"]
	var debut := _temps
	var attente := _au_sol(Vector3(float(couloir["cote_x"]) + 3.0, 0.0, _joueur.global_position.z + 8.0))
	var marque := Node3D.new()
	current_scene.add_child(marque)
	while Vector2(attente.x - _joueur.global_position.x, attente.z - _joueur.global_position.z).length() > 2.5 \
			and _temps - debut < 60.0 and not _fini_sur_mort and navire.get("pont") == null:
		marque.global_position = _prochain_pas(attente)
		await _aller_vers(marque, 1.0, 2.0, true)
	if is_instance_valid(marque):  # partie avec l'ancienne carte
		marque.queue_free()
	_noter("navire : à la grève en %s, %d s après le début de l'étape%s" % [_arrondi(_joueur.global_position), roundi(_temps - debut),
		", le navire déjà là" if navire.get("pont") != null else ""])
	while navire.get("pont") == null and _temps - debut < 300.0 and not _fini_sur_mort:
		_nouveau_a = _temps  # il attend le navire, comme prévu
		await _attendre(1.0)
	var pont = navire.get("pont")
	if pont == null:
		return "navire pas venu en %d s" % roundi(_temps - debut)
	var arrive := _temps
	var sauts := 0
	var fait := 0
	var route := _route_du_mat(navire)
	if route.is_empty():
		return "le chemin du mât n'est pas dans les réglages du navire (captifs.chemin)"
	for i in route.size():
		var point: Vector3 = route[i]
		var avant: Vector3 = pont.to_local(_joueur.global_position)
		var immobile := 0.0
		var t0 := _temps
		var rate := false
		_touche(KEY_W, true)
		while not _fini_sur_mort and navire.get("pont") != null:
			var but: Vector3 = pont.to_global(point)
			var vers := but - _joueur.global_position
			if Vector2(vers.x, vers.z).length() < 0.8:
				break
			_orienter(vers)
			await physics_frame
			_temps += 1.0 / 60.0
			_tenir_la_vie()
			var ici: Vector3 = pont.to_local(_joueur.global_position)
			immobile = immobile + 1.0 / 60.0 if ici.distance_to(avant) < 0.01 else 0.0
			avant = ici
			if immobile > 0.6 and sauts < 6:
				_noter("navire : bute vers le point %d (%s du navire), héros en %s (%s du navire) ; devant : %s ; il saute" % [i + 1, point,
					_arrondi(_joueur.global_position), ici.snappedf(0.1), _obstacle_vers(but)])
				await _appuyer(KEY_SPACE)
				sauts += 1
				immobile = 0.0
			if _temps - t0 > (60.0 if i == 0 else 12.0):
				_noter("navire : point %d (%s du navire) pas atteint en %d s, héros en %s (%s du navire) ; devant : %s" % [i + 1, point,
					roundi(_temps - t0), _arrondi(_joueur.global_position), ici.snappedf(0.1), _obstacle_vers(but)])
				rate = true
				break
		_touche(KEY_W, false)
		_lacher_les_pivots()
		if rate or _fini_sur_mort or navire.get("pont") == null:
			break
		fait = i + 1
	var a_bord: bool = navire.get("pont") != null and navire.pont.porte(_joueur)
	return "à pied : grève, puis %d point(s) sur %d du trajet par le mât cassé, %d saut(s), %s %d s après l'arrivée du navire" % [
		fait, route.size(), sauts, "à bord" if a_bord else "PAS à bord", roundi(_temps - arrive)]


## La trappe clouée du navire fantôme (navire/trappe_clouee.gd) : frapper d'abord les morts
## à côté (un coup reçu arrête le geste), puis F à portée et rester là, le pont le porte ;
## ouverte, il descend du côté de la côte (en marchant et en sautant par-dessus le bord)
## avant le troisième coup de cloche.
func _arracher_la_trappe(navire) -> String:
	var debut := _temps
	var fait := ""
	while _temps - debut < 80.0:
		var trappe = navire.get("trappe")
		if navire.get("pont") == null:
			return "navire reparti, trappe pas ouverte"
		if trappe == null or not is_instance_valid(trappe) or (trappe.get("planches") as Array).is_empty():
			fait = "trappe ouverte en %d s" % roundi(_temps - debut)
			break
		var ennemi := _ennemi_proche(7.0)
		var pont_ = navire.get("pont")
		if ennemi != null and not bool(trappe.get("arrache")) and pont_ != null and pont_.porte(ennemi):
			# Sur place, sans le poser à côté : le pont bouge, et tombé à l'eau il ne gêne plus.
			_tricher("combat raccourci : soigné à chaque coup")
			await _clic(_camera.unproject_position(ennemi.global_position + Vector3(0.0, 1.0, 0.0)), MOUSE_BUTTON_LEFT)
			for coup in 10:
				if _fini_sur_mort or not is_instance_valid(ennemi) or not ennemi.est_vivant() or not pont_.porte(ennemi):
					break
				await _viser(ennemi)
				_soigner()
				await _appuyer(KEY_1)
				await _attendre(0.6)
		if not trappe.a_portee():
			await _aller_vers(trappe, 1.4, 4.0, true)
		if not bool(trappe.get("arrache")):
			await _viser(trappe)
			await _appuyer(KEY_F)
			_noter("trappe du navire : F à %.1f m (%s), %d planche(s)" % [_distance(trappe),
				"commencé" if bool(trappe.get("arrache")) else "rien", (trappe.get("planches") as Array).size()])
		await _attendre(0.5)
	if fait == "":
		return "trappe pas ouverte en 80 s"
	await _attendre(3.0)  # les captifs sortent et sautent
	var pont = navire.get("pont")
	for essai in 4:
		if pont == null or not is_instance_valid(pont) or not pont.porte(_joueur):
			return fait + " ; descendu du navire à pied (essai %d)" % essai
		var bord := Node3D.new()
		pont.add_child(bord)
		var saut := _saut_des_captifs(navire)
		bord.position = saut[0]  # où sautent les captifs
		await _aller_vers(bord, 0.8, 5.0, true)
		bord.position = saut[1] + (saut[1] - saut[0]).normalized() * 1.5  # au-delà du bord, vers la grève
		bord.position.y = saut[0].y
		_touche(KEY_W, true)
		await _viser(bord)
		await _appuyer(KEY_SPACE)
		for f in 90:
			if _voir_si_mort():
				break
			var vers := bord.global_position - _joueur.global_position
			_orienter(vers)
			await physics_frame
			_temps += 1.0 / 60.0
		_touche(KEY_W, false)
		_lacher_les_pivots()
		if is_instance_valid(bord):  # partie avec l'ancienne carte
			bord.queue_free()
		await _attendre(0.5)
	if pont != null and is_instance_valid(pont) and pont.porte(_joueur):
		_tricher("déplacement direct : reposé sur la grève, le bord du navire ne s'enjambe pas")
		var greve: Vector3 = navire.call("greve")
		await _teleporter(greve)
		return fait + " ; reposé sur la grève (pas descendu à pied)"
	return fait + " ; descendu du navire à pied"


## Le registre est au fond de l'église noire : devant le perron, la porte, puis la salle, à pied
## (la porte se passe droite, dans l'axe : en biais, le héros y bute). Puis les Veillés, par
## le pilote du lieu (vraies touches) ; hors traversée, soigné chaque seconde (aide dite).
func _entrer_dans_l_eglise(vers_brut) -> void:
	var vers: Node3D = vers_brut if is_instance_valid(vers_brut) else null  # effacé : null, jamais une erreur à l'appel
	for eglise: Node in get_nodes_in_group("lieux_vivants"):
		if str(eglise.get("id")) != "eglise_noire" or not eglise.get("fiche") is Dictionary:
			continue
		var la: Vector3 = eglise.to_local(vers.global_position)
		var ici: Vector3 = eglise.to_local(_joueur.global_position)
		var mur := float(eglise.fiche["nef"]["largeur_m"]) / 2.0
		if absf(la.x) > 6.4 or absf(la.z) > mur:
			return
		var x := float(eglise.fiche["nef"]["porte"]["x"])
		var etapes: Array = [mur + 6.0, mur + 2.0, mur - 1.5, 1.0]
		if absf(ici.x) < 6.4 and absf(ici.z) < mur:
			if ici.z < 3.4:
				return
			etapes = [mur - 0.8, 1.0]  # derrière les bancs du fond : par l'allée de la porte
		else:
			var devant: Vector3 = eglise.to_global(Vector3(x, 0.3, mur + 9.0))
			var depuis := _temps
			var marque := Node3D.new()
			current_scene.add_child(marque)
			while Vector2(devant.x - _joueur.global_position.x, devant.z - _joueur.global_position.z).length() > 1.0 \
					and _temps - depuis < 40.0 and not _fini_sur_mort:
				marque.global_position = _prochain_pas(devant)
				await _aller_vers(marque, 0.8, 2.0, true)
			if is_instance_valid(marque):  # partie avec l'ancienne carte
				marque.queue_free()
		for z: float in etapes:
			var pas := Marker3D.new()
			_scene.add_child(pas)
			pas.global_position = eglise.to_global(Vector3(x, 0.3, z))
			await _aller_vers(pas, 0.6, 6.0, true)
			_tenir_la_vie()
			if is_instance_valid(pas):  # partie avec l'ancienne carte
				pas.queue_free()
		var dedans: Vector3 = eglise.to_local(_joueur.global_position)
		_noter("entré dans l'église par la porte, à pied : héros %s, en %s du lieu%s" % [
			"dedans" if absf(dedans.x) < 6.4 and absf(dedans.z) < mur else "PAS dedans", dedans.snappedf(0.1),
			"" if absf(dedans.x) < 6.4 and absf(dedans.z) < mur else " ; devant : " + _obstacle_vers(eglise.to_global(Vector3(x, 1.0, 0.0)))])
		# Les Veillés : ils ne se battent que si l'on sait détourner les yeux ; leur pilote le sait.
		if _traversee != "":
			_arreter_la_traversee("PILOTE", "les Veillés de l'église noire : seul pilote_eglise.gd sait les jouer, et il écrit le cap du héros")
			return
		var Pilote: Script = load("res://scripts/lieux/eglise/pilote_eglise.gd")
		var pilote: Object = Pilote.new(_joueur, eglise)
		var debut := _temps
		var soin := 0.0
		if _traversee == "":
			_tricher("combat de lieu joué par son pilote (soigné chaque seconde)")
		while str(eglise.get("etape")) != "ouverte" and _temps - debut < 300.0 and not _fini_sur_mort:
			pilote.jouer()
			await physics_frame
			soin += 1.0 / 60.0
			if soin >= 1.0:
				soin = 0.0
				_soigner()
		pilote.lacher_tout()
		_noter("église noire : %s après %d s contre les Veillés" % ["ouverte" if str(eglise.get("etape")) == "ouverte" else "PAS ouverte", roundi(_temps - debut)])
		return


## Les gestes tenus à côté (geste_tenu.gd : la porte murée, le feu, une page) : il va à
## portée, frappe d'abord ce qui l'attaque (un coup reçu arrête le geste), appuie sur F et
## reste là tant que le geste se fait. Rien s'il n'y en a pas, permis, à moins de 30 m.
func _faire_les_gestes(der, cle: String) -> String:
	var faits: PackedStringArray = []
	var debut := _temps
	while der.cle_de_l_etape() == cle and _temps - debut < 180.0:
		var geste: Node3D = null
		for n: Node in get_nodes_in_group("clic_droit"):
			var g := n as Node3D
			if g != null and g.is_inside_tree() and "fini" in g and "duree_s" in g and "permis" in g \
					and not g.fini and g.permis and _distance(g) < 30.0 and (geste == null or _distance(g) < _distance(geste)):
				geste = g
		if geste == null:
			break
		var quoi := str(geste.get("quoi"))
		await _entrer_dans_l_eglise(geste)
		await _aller_vers(geste, maxf(float(geste.portee_m) - 0.8, 0.8))
		var avant_le_combat := _joueur.global_position
		for i in 8:
			var ennemi := _ennemi_proche(12.0)
			if ennemi == null or float(ennemi.get("distance_detection") if ennemi.get("distance_detection") != null else 1.0) <= 0.0:
				break  # qui ne voit personne (le gardien contre son mur) n'attaque pas : on le laisse
			await _tuer(ennemi)
		if avant_le_combat.y - _joueur.global_position.y > 3.0:
			# Redescendu en se battant (le phare) : il remonte ; à pied dans la traversée.
			_noter("redescendu en se battant : reposé là-haut, en %s, comme s'il remontait" % _arrondi(avant_le_combat))
			if _traversee == "":
				_tricher("déplacement direct : reposé là où il était avant de se battre")
			await _teleporter(avant_le_combat)
		if not is_instance_valid(geste) or not geste.is_inside_tree():
			continue
		await _aller_vers(geste, maxf(float(geste.portee_m) - 0.8, 0.8))
		await _viser(geste)
		await _appuyer(KEY_F)
		_noter("geste « %s » : F à %.1f m (%s)" % [quoi, _distance(geste), "commencé" if geste.en_cours else "rien"])
		var tenu := _temps
		while is_instance_valid(geste) and geste.en_cours and _temps - tenu < float(geste.duree_s) + 10.0:
			await _attendre(0.25)
		if is_instance_valid(geste) and geste.fini:
			faits.append("geste « %s » fait" % quoi)
		elif _temps - debut > 60.0 and faits.is_empty():
			faits.append("geste « %s » pas fait" % quoi)
			break
	return " ; ".join(faits)


## Le combat qui se joue ici, et son pilote (ceux des tests de chaque lieu et de chaque boss) :
## {"noeud", "nom", "pilote": chemin, "args": "heros_lieu" ou "lieu_heros" ou "garm"} ; {} sinon.
func _combat_ici(cle: String) -> Dictionary:
	var quete := cle.left(2)
	var vise := func(noms: Array) -> bool: return quete in noms
	var cour := _noeud_au_script("mondes/garm/cour_de_garm.gd")
	if cour != null and vise.call(["08"]):
		return {"noeud": cour, "nom": "Garm", "pilote": PILOTE_GARM, "args": "garm"}
	var nuit := _noeud_au_script("grand_siege/nuit.gd")
	if nuit != null and vise.call(["11"]):
		return {"noeud": nuit, "nom": "le grand siège", "pilote": "res://scripts/grand_siege/pilote.gd", "args": "lieu_heros"}
	var final := get_first_node_in_group("boss_final") as Node3D
	if final != null and final.is_inside_tree() and vise.call(["16", "17"]):
		return {"noeud": final, "nom": "Morvan", "pilote": "res://scripts/boss_final/sorcier/pilote.gd", "args": "heros_lieu"}
	var duel := get_first_node_in_group("duel_dragons") as Node3D
	if duel != null and duel.is_inside_tree() and _distance(duel) < 150.0 and vise.call(["13", "14"]):
		return {"noeud": duel, "nom": "les dragons", "pilote": "res://scripts/duel_dragons/pilote_dragons.gd", "args": "heros_lieu"}
	if ResourceLoader.exists("res://scripts/lieux/lieu_vivant.gd"):
		var Lieu = load("res://scripts/lieux/lieu_vivant.gd")
		for nom: String in PILOTES_DE_LIEU:
			if not vise.call(QUETES_DES_LIEUX.get(nom, [])):
				continue
			var lieu: Node3D = Lieu.trouver(self, nom)
			if lieu != null and lieu.is_inside_tree() and _distance(lieu) < 70.0:
				return {"noeud": lieu, "nom": nom, "pilote": PILOTES_DE_LIEU[nom], "args": "heros_lieu"}
	return {}


func _lieu_proche(cle: String) -> Node3D:
	return _combat_ici(cle).get("noeud")


func _noeud_au_script(fin: String) -> Node3D:
	for n: Node in root.find_children("*", "Node3D", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with(fin) and (n as Node3D).is_inside_tree():
			return n
	return null


## Le combat d'un lieu, joué par le pilote de ce lieu (les vraies touches, ce qu'on voit) ; avant,
## une arche ouverte à portée (Garm) est traversée. Le héros est soigné chaque seconde (combat
## raccourci). Renvoie ce qui a été fait, "" si rien ne se joue ici.
func _jouer_le_lieu(der, cle: String) -> String:
	var dit := ""
	if cle.begins_with("11_") and _noeud_au_script("grand_siege/nuit.gd") == null:
		# La route de la gorge change de carte d'elle-même, à l'aller comme après une partie rouverte.
		var d_ici := current_scene
		var depart := _temps
		while _temps - depart < 40.0 and (current_scene == d_ici or current_scene == null):
			await _attendre(0.5)
		if current_scene != d_ici:
			await _attendre_la_carte()
			_noter("une autre carte s'est ouverte : %s" % current_scene.name)
		if der.cle_de_l_etape() != cle:
			return "la route de la gorge"
	if cle.begins_with("09_") and cle.ends_with("/armee"):
		# Le roi est battu, son pilote n'a plus rien à jouer : l'armée se bat une à une, comme ailleurs.
		var debut_armee := _temps
		var abattus := 0
		while der.cle_de_l_etape() == cle and _temps - debut_armee < 300.0 and not _fini_sur_mort:
			var mort_leve := _ennemi_proche(40.0)
			if mort_leve == null:
				await _attendre(1.0)
				continue
			if await _tuer(mort_leve):
				abattus += 1
		_noter("armée du tumulus : %d abattus en %d s, %s" % [abattus, roundi(_temps - debut_armee), "étape faite" if der.cle_de_l_etape() != cle else "étape PAS faite"])
		return "armée combattue, %d abattus" % abattus
	if not is_instance_valid(_scene):
		return ""  # la carte vient de changer
	for n: Node in _scene.find_children("*", "Node3D", true, false):
		if n.has_signal("traverse") and n.has_method("ouvrir") and _distance(n) < 80.0 \
				and not (_traversee != "" and _portails_a_eviter().any(func(p: Array) -> bool: return p[0] == n)):
			_noter("une arche ouverte en %s : il la traverse" % _arrondi((n as Node3D).global_position))
			var avant := current_scene
			await _aller_vers(n, 0.4, 20.0)
			for i in 40:
				await _attendre(0.25)
			if current_scene != avant:
				await _attendre_la_carte()
			dit = "arche traversée"
			break
	if cle.left(2) in ["13", "14"] and get_first_node_in_group("duel_dragons") == null:
		# Les dragons s'annoncent (« là dans 180 s ») : un joueur les attend au bord du lac.
		var attente := _temps
		while get_first_node_in_group("duel_dragons") == null and der.cle_de_l_etape() == cle and _temps - attente < 300.0:
			await _attendre(2.0)
		_noter("dragons au lac : %s après %d s d'attente" % ["là" if get_first_node_in_group("duel_dragons") != null else "PAS venus",
			roundi(_temps - attente)])
	var ici := _combat_ici(cle)
	if ici.is_empty() or der.cle_de_l_etape() != cle or not ResourceLoader.exists(str(ici["pilote"])):
		return dit
	var lieu: Node3D = ici["noeud"]
	var nom := str(ici["nom"])
	if _traversee != "":
		# Les pilotes de lieu des tests écrivent le cap, la position ou les dégâts : pas des touches.
		_arreter_la_traversee("PILOTE", ("combat de lieu « %s » : le module de la quête a rendu la main ; il a dit : « %s »" % [nom, _mot_du_module])
			if _mot_du_module != "" else "combat de lieu « %s » : aucun module ne le joue, et son pilote de test écrit le cap ou la position du héros (%s)" % [nom, ici["pilote"]])
		return dit
	var Pilote: Script = load(str(ici["pilote"]))
	var pilote: Object
	match str(ici["args"]):
		"garm":
			pilote = Pilote.new(_joueur, lieu, lieu.combat.garm)
		"lieu_heros":
			pilote = Pilote.new(lieu, _joueur)
			if "tient" in pilote:
				pilote.tient = 2.0  # aide : chaque ennemi tombe après 2 s (grand_siege/pilote.gd)
				_tricher("grand siège : ennemis abattus en 2 s (tient = 2, le pilote du siège)")
		_:
			pilote = Pilote.new(_joueur, lieu)
	if "plateformes" in pilote and "plateforme" in lieu:
		# Le combat final : chaque vraie plateforme jouée par le pilote de son test.
		var des_plateformes := {}
		for element: String in PLATEFORMES:
			pilote.plateformes[element] = func(delta: float) -> void:
				if not des_plateformes.has(element) or des_plateformes[element][0] != lieu.plateforme:
					des_plateformes[element] = [lieu.plateforme, load(PLATEFORMES[element]).new(_joueur, lieu.plateforme)]
					_noter("combat final : la plateforme %s, jouée par %s" % [element, PLATEFORMES[element].get_file()])
				des_plateformes[element][1].jouer(delta)
	_noter("combat de lieu : %s, joué par son pilote" % nom)
	_tricher("combat de lieu joué par son pilote (soigné chaque seconde)")
	var avec_delta: bool = pilote.get_method_argument_count("jouer") > 0
	var debut := _temps
	var soin := 0.0
	while der.cle_de_l_etape() == cle and _temps - debut < LIEU_MAX_S and is_instance_valid(lieu) and lieu.is_inside_tree():
		if avec_delta:
			pilote.jouer(1.0 / 60.0)
		else:
			pilote.jouer()
		await physics_frame
		_temps += 1.0 / 60.0
		soin += 1.0 / 60.0
		if soin >= 1.0:
			soin = 0.0
			_soigner()
	for m in ["lacher_tout", "relacher"]:
		if pilote.has_method(m):
			pilote.call(m)
	for touche in ["avancer", "reculer", "pas_gauche", "pas_droite", "fouiller"]:
		if InputMap.has_action(touche):
			Input.action_release(touche)
	_noter("combat de lieu %s : %s en %d s" % [nom, "étape faite" if der.cle_de_l_etape() != cle else "étape PAS faite", roundi(_temps - debut)])
	return (dit + " ; " if dit != "" else "") + "combat de %s joué %d s" % [nom, roundi(_temps - debut)]


## Ce que le pilote ne sait pas jouer dans cette étape (pilote_alpha.json « pas_su », un script) ; "" s'il sait.
func _ce_que_le_pilote_ne_sait_pas(etape: Dictionary) -> String:
	var cibles: Array = etape["cible"] if etape.get("cible") is Array else ([etape["cible"]] if etape.has("cible") else [])
	for c in cibles:
		if _pas_su.has(str(c)):
			return str(_pas_su[str(c)])
	if etape["type"] == "script" and _est_en_chemin(etape):
		return ""  # une chose prise sur le chemin : il la fait, ou il passe à la suite
	if etape["type"] == "script":
		var nom := str(etape.get("script", "")).get_file()
		return str(_pas_su.get(nom, "un script d'étape (%s) : le pilote ne sait pas ce qu'il attend" % nom))
	return ""


## Le combat final : une dalle à 900 m au-dessus de la carte. Aucun lieu de la fiche n'y mène à pied.
func _sur_la_dalle() -> bool:
	return _heros_la() and _joueur.global_position.y > 300.0


## Une étape laissée, ou fermée parce qu'impossible, ne passe plus en silence : la quête est finie, mais
## tout n'y a pas été fait (Skydown les demande toutes).
func _dire_les_pas_faites(der, fiche: Dictionary) -> void:
	if _traversee == "":
		return
	var memoire = der.memoire()
	var ici: PackedStringArray = []
	for e: Dictionary in fiche["etapes"]:
		var cle := "%s/%s" % [fiche["id"], e.get("id", "?")]
		var comment := str(memoire.valeur("passe:" + cle, ""))
		if comment != "" and comment != "déjà":
			ici.append("%s (%s)" % [cle, comment])
		if str(e.get("choix", "")) == "etal" and str(memoire.valeur("choix:etal", "")) == "laisse":
			ici.append("%s (laissé brûlé)" % cle)
	if ici.is_empty():
		return
	_pas_faites.append_array(ici)
	print("ÉTAPES PAS FAITES | %s | %s" % [fiche["id"], ", ".join(ici)])
	_noter("ÉTAPES PAS FAITES : %s" % ", ".join(ici))


## La gorge du grand siège (quête 11) : ni le « lieu » de la fiche ni le repère de la minimap n'y
## valent (046908 : deux minutes à pousser un mur, vers (-75, -203)).
func _sur_une_autre_carte() -> bool:
	return _scene != null and is_instance_valid(_scene) and _scene.scene_file_path != str(Cartes.CARTES["essai"]["scene"])


## Les étapes en chemin faites pour de vrai (outils/pilote_choses.gd).
## Ces deux boss ne se combattent qu'une fois, et portent leur butin (butin.json, « sans_hasard »).
const BOSS_A_FOUILLER := {"07_le_cercle_des_orages/gardien": "gardien_orages", "08_le_chien_de_la_porte/garm": "garm",
	"13_la_dame_du_lac/cethiel": "dragon_boss", "14_vorndrak/vorndrak": "vorndrak"}
var _butin_dit: PackedStringArray = []  # ce que le jeu a écrit : « laisse, sans hasard », « tout est pris »


## Comme un joueur : il va au corps, F, jusqu'à ce que tout soit pris. Il dit ce que le jeu en a écrit.
func _fouiller_le_boss(cle: String) -> void:
	await _attendre(3.0)  # le corps tombé, son butin se pose au bout de deux secondes
	if cle.begins_with("1"):
		await _fouiller_le_dragon()
	else:
		await _ramasser_autour(40.0)
	await _attendre(0.5)
	var qui: String = BOSS_A_FOUILLER[cle]
	var dit := Array(_butin_dit).filter(func(l: String) -> bool: return l.contains(qui))
	var laisse := dit.any(func(l: String) -> bool: return l.contains("laisse, sans hasard"))
	var pris := dit.any(func(l: String) -> bool: return l.contains("tout est pris"))
	var bilan := "FOUILLE | %s | %s, %s | %s" % [cle, "butin laissé" if laisse else "AUCUN butin laissé au journal",
		"tout est pris" if pris else "PAS tout pris", " ; ".join(PackedStringArray(dit)) if not dit.is_empty() else "rien d'écrit"]
	print(bilan)
	_noter(bilan)


## Le corps d'un dragon, même si l'autre se bat encore : fouillé, il s'en va, et le combat continue sans lui
## (c'est là que `_menaces()` de duel_dragons.gd lisait un corps parti ; aucun héros ne fouillait Cethiel).
func _fouiller_le_dragon() -> void:
	var corps: Node3D = null
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and (e as Node3D).is_inside_tree() and e.has_method("est_vivant") and not e.est_vivant() and e.get("butin") is Dictionary \
				and not (e.butin as Dictionary).is_empty() and _distance(e) < 90.0 and (corps == null or _distance(e) < _distance(corps)):
			corps = e
	if corps == null:
		_noter("fouille : aucun corps de dragon qui porte quelque chose, à moins de 90 m")
		return
	for essai in 4:
		if not is_instance_valid(corps) or _fini_sur_mort or not _heros_la() or not corps.get("butin") is Dictionary or (corps.butin as Dictionary).is_empty():
			break
		await _aller_vers(corps, 2.5, 20.0, true)
		if is_instance_valid(corps) and _heros_la():
			await _viser(corps)
			await _appuyer(KEY_F)
			await _attendre(0.6)
	_noter("fouille : corps du dragon %s" % ("vidé" if not is_instance_valid(corps) or (corps.butin as Dictionary).is_empty() else "PAS vidé, à %.1f m" % _distance(corps)))


var _curieux = null   # outils/pilote_curieux.gd (curieux=1)


## Un joueur normal garde son armure de départ jusqu'à la quête 8 : vrai si [param cle] est une pièce
## d'armure pour une place déjà prise.
func _garde_son_armure(cle: String) -> bool:
	if _curieux == null or _est_une_arme(cle) or int(_id_de_quete_en_cours().left(2)) >= 8:
		return false
	for place: Variant in Equipement.emplacements_pour(str(Catalogue.obtenir_objet(cle).get("emplacement", ""))):
		if str(_personnage().equipement.obtenir(str(place))) != "":
			return true
	return false


var _choses_en_chemin = null


func _choses():
	if _choses_en_chemin == null:
		if not ResourceLoader.exists("res://outils/pilote_choses.gd"):
			return null  # sans lui, il laisse ces étapes, comme avant
		_choses_en_chemin = load("res://outils/pilote_choses.gd").new(self)
	return _choses_en_chemin


## Le coffre de l'aube (grand_siege/coffre_de_l_aube.gd) : il y va, F, un clic sur une pièce (l'arbalète si
## elle y est, sinon la première), « Prendre ». Comme un joueur : les boutons de la fenêtre.
func _coffre_de_l_aube(der, cle: String) -> String:
	var coffre: Node3D = null
	var depuis := _temps
	while _temps - depuis < 30.0 and der.cle_de_l_etape() == cle and not _fini_sur_mort:
		coffre = root.find_child("CoffreDeLAube", true, false) as Node3D
		if coffre != null:
			break
		await _attendre(1.0)
	if coffre == null or der.cle_de_l_etape() != cle:
		return "coffre de l'aube : aucun ici"
	await _vider_le_coffre_de_l_aube(coffre)
	return "coffre de l'aube, %s" % ("vidé" if der.cle_de_l_etape() != cle else "PAS vidé")


## La 11 finie, le jeu ramène le héros sur sa carte (graver.gd, « rentrer_s »), une fois le coffre vidé ou
## au bout de trois minutes. Il prend sa pièce si le coffre est là, puis il attend.
func _attendre_le_retour_de_la_gorge() -> void:
	var depuis := _temps
	_noter("la quête 11 est finie, il est encore dans la gorge : il attend que le jeu le ramène")
	while _temps - depuis < 240.0 and not _fini_sur_mort and _heros_la() and current_scene == _scene:
		var coffre := root.find_child("CoffreDeLAube", true, false) as Node3D
		if coffre != null and coffre.get("_vide") == false and _temps - depuis < 120.0:
			await _vider_le_coffre_de_l_aube(coffre)
		if _heros_la():
			await _se_defendre(null)
		await _attendre(1.0)
	if not _fini_sur_mort and not _a_terre:
		_noter("ramené au bout de %d s" % roundi(_temps - depuis) if current_scene != _scene or not _heros_la() else "PAS ramené en %d s" % roundi(_temps - depuis))
		await _prendre_la_nouvelle_carte()


## Près du but aussi, par la carte des chemins : sous 15 m, _aller_vers va tout droit. Sur la rampe de la
## cour haute, le coffre est à 9 m, derrière le bord : il redescendait et poussait contre le flanc (048924).
func _longer_les_chemins(cible: Node3D, distance: float, limite: float) -> bool:
	var depuis := _temps
	var marque := Node3D.new()
	current_scene.add_child(marque)
	var dit := false
	while is_instance_valid(cible) and is_instance_valid(marque) and _heros_la() and not _fini_sur_mort and _temps - depuis < limite:
		var ici := _joueur.global_position
		if _distance(cible) <= distance and absf(cible.global_position.y - ici.y) < 2.0:
			break
		var pas := cible.global_position
		for nav: Node in get_nodes_in_group("navigations_ennemis"):
			if nav.name != "NavigationEnnemis" or not nav.has_method("au_plus_pres"):
				continue
			var route: PackedVector3Array = nav.chemin(ici, nav.au_plus_pres(cible.global_position))
			if not dit:
				dit = true
				_noter("vers %s par les chemins : %d points, %s" % [cible.name, route.size(), ", ".join(Array(route).slice(0, 8).map(func(v: Vector3) -> String: return str(_arrondi(v))))])
			for point in route:
				# Un coin se passe au plus près : coupé 1,2 m trop tôt, en haut de la rampe, il butait contre le bord (049948).
				if Vector2(point.x - ici.x, point.z - ici.z).length() > 0.5:
					pas = point
					break
			# Un bout de sol que la carte des chemins ne relie pas au coffre (059897, derrière un repli de la falaise
			# est de la cour haute, entré là en fuyant) : il en ressort par où il est venu, comme un joueur.
			if (route.is_empty() or Vector2(route[-1].x - cible.global_position.x, route[-1].z - cible.global_position.z).length() > 12.0) \
					and (not _retour.is_empty() or _chercher_ses_pas(cible.global_position)):
				var arriere := _revenir_sur_ses_pas(cible.global_position)
				if arriere != Vector3.INF:
					pas = arriere
		marque.global_position = Vector3(pas.x, ici.y, pas.z)
		await _aller_vers(marque, 0.35 if pas != cible.global_position else distance, 1.5, true)
	if is_instance_valid(marque):  # partie avec l'ancienne carte
		marque.queue_free()
	return is_instance_valid(cible) and _heros_la() and _distance(cible) <= distance


func _vider_le_coffre_de_l_aube(coffre: Node3D) -> void:
	await _longer_les_chemins(coffre, 2.0, 90.0)
	for fois in 4:
		if _fini_sur_mort or not _heros_la() or not is_instance_valid(coffre) or coffre.get("_vide") == true:
			break
		if not coffre.fenetre.est_ouverte():
			await _appuyer(KEY_F)
			await _attendre(0.8)
		if not coffre.fenetre.est_ouverte():
			await _longer_les_chemins(coffre, 1.4, 40.0)
			continue
		var cases: Array = coffre.fenetre.liste.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled)
		if not cases.is_empty():
			var laquelle := maxi(0, (coffre.objets as Array).find_custom(func(o: String) -> bool: return o.begins_with("arbalete")))
			await _clic((cases[mini(laquelle, cases.size() - 1)] as Button).get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			await _attendre(0.4)
		var prendre: Button = coffre.fenetre.bouton_prendre
		_noter("coffre de l'aube : %d pièce(s) %s, « Prendre » %s" % [cases.size(), ", ".join(PackedStringArray(coffre.objets)), "grisé" if prendre.disabled else "cliqué"])
		if not prendre.disabled:
			await _clic(prendre.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			await _attendre(1.0)
			# « Ton sac est plein : fais de la place, il t'attend. » (059943) : il jette une pile, comme un joueur.
			if is_instance_valid(coffre) and coffre.get("_vide") == false and not coffre.objets.is_empty() \
					and not _joueur_commun.inventaire.peut_recevoir(str(coffre.objets[0])):
				await _appuyer(KEY_F)
				await _attendre(0.4)
				if not await _jeter_une_pile():
					return


## Le sac plein : il l'ouvre et glisse dehors la pile qui vaut le moins (os, cuir, minerai… puis ce qui n'a pas de rareté).
func _jeter_une_pile() -> bool:
	var hud: Node = null
	for n: Node in current_scene.find_children("*", "", true, false):
		if n.get("grille_objets") != null:
			hud = n
			break
	if hud == null:
		_noter("sac plein : pas d'écran du sac trouvé")
		return false
	await _appuyer(KEY_B)
	await _attendre(0.4)
	var choisie: Control = null
	var note := 9
	for c: Node in hud.grille_objets.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle == "" or cle.begins_with("longue_vue") or not (c as Control).is_visible_in_tree():
			continue
		var n := 0 if cle.begins_with("os_") else 1 if str(Catalogue.obtenir_objet(cle).get("type", "")) in ["materiau", "matiere", "ressource"] else 2 if not ":" in cle else 3
		if n < note:
			note = n
			choisie = c
	var fait := false
	if choisie != null:
		var cle := str(choisie.get("cle"))
		var prises: int = _joueur_commun.inventaire.places_prises()
		var de := choisie.get_global_rect().get_center()
		var ecran := root.get_visible_rect().size
		for part: Vector2 in [Vector2(0.5, 0.3), Vector2(0.3, 0.4), Vector2(0.2, 0.25), Vector2(0.65, 0.2)]:
			var la := ecran * part
			_souris(de)
			await process_frame
			_souris(de, MOUSE_BUTTON_LEFT, true)
			for i in range(1, 9):
				var m := InputEventMouseMotion.new()
				m.position = de.lerp(la, i / 8.0)
				m.relative = (la - de) / 8.0
				m.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(m, true)
				await process_frame
			_souris(la, MOUSE_BUTTON_LEFT, false)
			await _attendre(0.4)
			fait = _joueur_commun.inventaire.places_prises() < prises
			if fait:
				break
		_noter("sac plein : %s glissé dehors, %s" % [cle, "une case de moins" if fait else "toujours plein"])
	await _appuyer(KEY_B)
	await _attendre(0.3)
	return fait


## Où se passe l'étape : son « lieu », son personnage, le donneur de la quête, ou le repère de
## secours de l'histoire ; Vector3.INF si rien ne le dit.
func _but_de_l_etape(etape: Dictionary) -> Vector3:
	var Recit = load("res://scripts/histoire/recit.gd")
	if _sur_une_autre_carte():
		return Vector3.INF  # le « lieu » des fiches est écrit pour la carte d'essai
	if etape.get("lieu") is Array:
		return Vector3(float(etape["lieu"][0]), 0.0, float(etape["lieu"][2]))
	if etape.has("qui") and _pnj(Recit.pnj_de(str(etape["qui"]))) != null:
		return _pnj(Recit.pnj_de(str(etape["qui"]))).global_position
	if str(etape.get("type", "")) == "quete":
		var donneur := _pnj(str(Catalogue.obtenir_quete(str(etape["quete"])).get("donneur", "")))
		return donneur.global_position if donneur != null else Vector3.INF
	var reperes: Array = _histoire.reperes_de_secours() if _histoire.has_method("reperes_de_secours") else []
	if not reperes.is_empty() and is_instance_valid(reperes[0]["noeud"]):
		return reperes[0]["noeud"].global_position
	return Vector3.INF


## "" si l'étape dit où aller, ou se passe sur place ; sinon ce qui manque.
func _dit_ou(fiche: Dictionary, etape: Dictionary, premiere: bool) -> String:
	if etape.get("vient", false) and etape.get("type", "") == "parler":
		return ""  # le personnage vient lui-même vers le héros : rien à chercher
	var but := _but_de_l_etape(etape)
	if but == Vector3.INF and etape["type"] in ["tenir", "attendre"]:
		return ""  # on reste là
	if but != Vector3.INF and Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length() < SUR_PLACE_M:
		return ""
	var textes: PackedStringArray = [str(etape.get("journal", ""))]
	for phrase in etape.get("phrases", []) + (fiche.get("phrases", []) if premiere else []):
		if phrase is Dictionary:
			textes.append(str(phrase.get("texte", "")))
	var tout := " ".join(textes).to_lower()
	var decor := RegEx.create_from_string("(^|[^a-zà-ÿ])(%s)" % REPERES_DU_DECOR).search(tout) != null
	# Le côté ne s'écrit plus dans l'objectif : la minimap et la grande carte le montrent.
	return "" if decor else "pas de repère du décor"


func _ligne_vide(numero: int, titre: String, id: String, bloque: String) -> Dictionary:
	return {"numero": numero, "titre": titre, "id": id, "commencee": "", "finie": "", "duree": "", "bloque": bloque,
		"erreurs": "", "niveau": _personnage().obtenir_niveau(), "equipement": _equipement(), "notes": [], "ecran": "", "minimap": "", "ou": ""}


func _finir_la_ligne(ligne: Dictionary, debut: float) -> void:
	var sans_combat := []
	var combats := _combats_de(str(ligne["id"]).trim_prefix("histoire_"), sans_combat)
	if combats != "":
		_noter("tués, quête %d : %s" % [ligne["numero"], combats])
	if not sans_combat.is_empty() and str(ligne["bloque"]) == "":
		_noter("COMBAT PAS JOUÉ, quête %d : %s" % [ligne["numero"], ", ".join(sans_combat)])
	ligne["duree"] = "%d s" % roundi(_temps - debut)
	ligne["niveau"] = _personnage().obtenir_niveau()
	ligne["equipement"] = _equipement()
	var erreurs := _oreille.prendre()
	ligne["erreurs"] = str(erreurs.size())
	for texte: String in erreurs:
		_remarques.append("%s : %s (× %d)" % [ligne["titre"], texte, erreurs[texte]])
		_noter("erreur : %s (× %d)" % [texte, erreurs[texte]])
	_lignes.append(ligne)
	_noter("quête %d, %s : %s ; %s ; écran %s ; minimap %s ; niveau %d ; %s ; erreurs %s ; %s" % [ligne["numero"], ligne["titre"],
		_etat(ligne), ligne["bloque"], ligne["ecran"], ligne["minimap"], ligne["niveau"], ligne["equipement"], ligne["erreurs"],
		" ; ".join(PackedStringArray(ligne["notes"]))])
	_ecrire_la_table()


## Le repère de l'étape en cours. Le groupe en a parfois un second, le but d'après (en_chemin.gd,
## « montre_aussi » : le phare, pendant qu'on va au canon) : celui-là ne dit pas où aller maintenant.
func _repere_du_but() -> Node3D:
	for n: Node in get_nodes_in_group("but_histoire"):
		if n is Node3D and not n.is_queued_for_deletion() and not String(n.name).begins_with("AussiHistoire"):
			return n as Node3D
	return null


## La première minute (depart) : ce que voit un joueur neuf, puis Maëlle rejointe à pied.
func _verifier_le_depart() -> void:
	var der = _histoire.deroulement
	var depart := _joueur.global_position
	await _attendre(2.0)
	await _image("depart")
	var etape: Dictionary = der.etape_en_cours()
	var maelle := _pnj(_pnj_du_guide())
	var but := _repere_du_but()
	var ecran := _a_l_ecran(der, etape)
	var carte := _sur_la_minimap(etape)
	_noter("DÉPART : héros en %s ; étape %s « %s » ; à l'écran %s ; minimap %s ; repère du but %s ; Maëlle %s" % [_arrondi(depart),
		der.cle_de_l_etape(), etape.get("journal", ""), "oui" if ecran else "NON", "oui" if carte else "NON",
		(_arrondi(but.global_position) + ", " + _cote_et_distance(but.global_position)) if but != null else "AUCUN",
		(_arrondi(maelle.global_position) + ", " + _cote_et_distance(maelle.global_position)) if maelle != null else "ABSENTE"])
	if maelle == null:
		return
	var t0 := _temps
	var pv_depart: int = _personnage().obtenir_pv()
	var pv_min := pv_depart
	var croises := {}
	while _distance(maelle) > 3.0 and _temps - t0 < 300.0:
		for e in get_nodes_in_group("ennemis"):
			if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and _distance(e) < 15.0 and not _mannequin(e):
				croises[str(e.name)] = _arrondi((e as Node3D).global_position)
		pv_min = mini(pv_min, _personnage().obtenir_pv())
		var pas := Marker3D.new()
		_scene.add_child(pas)
		pas.global_position = _prochain_pas(maelle.global_position)
		await _aller_vers(pas, 0.8, 1.5, true)
		if is_instance_valid(pas):  # partie avec l'ancienne carte
			pas.queue_free()
	var secondes := _temps - t0
	await _image("guide")
	_noter("DÉPART : Maëlle %s en %.0f s à pied (de %s à %s, %.0f m à vol d'oiseau) ; vie %d → plus bas %d ; ennemis à moins de 15 m : %s" % [
		"rejointe" if _distance(maelle) <= 3.0 else "PAS rejointe", secondes, _arrondi(depart), _arrondi(_joueur.global_position),
		Vector2(depart.x - maelle.global_position.x, depart.z - maelle.global_position.z).length(), pv_depart, pv_min,
		", ".join(PackedStringArray(croises.keys().map(func(k) -> String: return "%s en %s" % [k, croises[k]]))) if not croises.is_empty() else "aucun"])
	_remarques.append("Départ : %s ; Maëlle %s en %.0f s à pied ; vie la plus basse %d sur %d ; ennemis croisés %d" % [_arrondi(depart),
		"rejointe" if _distance(maelle) <= 3.0 else "PAS rejointe", secondes, pv_min, pv_depart, croises.size()])


## L'écran tel quel (sans --headless, avec photos=) ; rien sinon.
func _image(nom: String) -> void:
	if _dossier_images == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dossier_images))
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image != null and not image.is_empty():
		image.save_jpg(_dossier_images.path_join(nom + ".jpg"), 0.85)
		_noter("image : %s" % _dossier_images.path_join(nom + ".jpg"))


## Le bloc sauté (passer=N) : de quête en quête par les commandes d'essai, sans jouer. Ce qui
## compte : pas de plantage, pas d'erreur de script, chaque quête commence et finit.
func _passer_de_quete_en_quete() -> void:
	var der = _histoire.deroulement
	var Recit = load("res://scripts/histoire/recit.gd")
	var fin := _jusqu_a if _jusqu_a > 0 else 18
	_origine = "/histoire %d puis /histoire_passer, pas une preuve de jeu" % _passer
	_tricher("bloc sauté : /histoire %d puis /histoire_passer à chaque étape" % _passer)
	_noter("bloc sauté : /histoire %d -> %s" % [_passer, _commande("/histoire %d" % _passer)])
	await _attendre(3.0)
	var ligne := {}
	var numero := 0
	var debut := _temps
	var vues: Array[int] = []
	for garde in 600:
		if not is_instance_valid(_histoire):
			_histoire = root.get_node_or_null("Histoire")
		der = _histoire.deroulement
		var fiche: Dictionary = der.quete_en_cours()
		var n := int(fiche.get("numero", 0)) if not fiche.is_empty() else 0
		if n != numero:
			if not ligne.is_empty():
				ligne["finie"] = _heure(_temps)
				_finir_la_ligne(ligne, debut)
			if n == 0 or n > fin:
				break
			numero = n
			vues.append(n)
			debut = _temps
			ligne = _ligne_vide(n, str(fiche.get("titre", "")), "histoire_" + str(fiche.get("id", "")), "")
			ligne["commencee"] = _heure(_temps)
			_noter("bloc sauté : quête %d, %s" % [n, fiche.get("titre", "")])
		var cle: String = der.cle_de_l_etape()
		var dit := _commande("/histoire_passer")
		_noter("bloc sauté : %s -> %s" % [cle, dit])
		var avant := current_scene
		await _attendre(1.5)
		if current_scene != avant:
			await _attendre_la_carte()
			_noter("bloc sauté : la carte a changé (%s)" % (current_scene.scene_file_path if current_scene != null else "aucune"))
			await _attendre(1.0)
	if not ligne.is_empty() and not _lignes.has(ligne):
		ligne["bloque"] = "pas finie après 600 passages"
		_finir_la_ligne(ligne, debut)
	var avec_erreurs := _lignes.filter(func(l: Dictionary) -> bool: return str(l.get("erreurs", "0")) not in ["", "0"])
	_chaine = "CHAÎNE (bloc sauté, pas une preuve de jeu) : quêtes %s passées ; %s ; %s" % [
		", ".join(PackedStringArray(vues.map(func(v: int) -> String: return str(v)))),
		"aucune erreur de script" if avec_erreurs.is_empty() else "erreurs dans %d quête(s)" % avec_erreurs.size(),
		"fini à la quête %d" % fin if der.situation(Recit.par_numero(fin)) == "finie" else "la quête %d n'est pas finie" % fin]


## Ce que ferait un joueur qui suit ce qui est écrit. Renvoie ce qui a été fait, pour la
## table, si l'étape ne finit pas.
func _faire_l_etape(der, etape: Dictionary, cle: String, ligne: Dictionary) -> String:
	var Recit = load("res://scripts/histoire/recit.gd")
	var debut := _temps
	var type: String = etape["type"]
	var fait := ""
	if _traversee != "" and not _module_presse(etape, cle) and not _sans_pause():
		await _s_abriter_des_dragons()
		await _ramasser_les_portions(60.0)
		await _ramasser_autour(60.0, true)  # un coffre en vue : comme un joueur, il l'ouvre
		if not await _manger_s_il_faut():
			await _se_reposer()
	if _traversee != "" and _choses() != null and _choses().sait(cle):
		if await _choses().faire(der, etape, cle):
			return "chose en chemin : faite"
		if _fini_sur_mort or not _heros_la():
			return "chose en chemin : interrompue"
	var par_module := await _jouer_le_module(der, etape, cle)
	if par_module != "":
		_noter(par_module)
		return par_module
	if _traversee != "" and _sur_la_dalle():
		# Aucun module ne la joue, et marcher ici, c'est tomber : il reste où il est, et le dit.
		var ici_depuis := _temps
		while der.cle_de_l_etape() == cle and _temps - ici_depuis < 20.0 and not _fini_sur_mort:
			await _attendre(0.5)
		return "sur la dalle, personne pour jouer cette étape"
	# Un repère de secours (une colonne de lumière devant lui) : un joueur y marche.
	await _attendre(0.6)
	var reperes: Array = _histoire.reperes_de_secours() if _histoire.has_method("reperes_de_secours") else []
	if not reperes.is_empty() and is_instance_valid(reperes[0]["noeud"]):
		var repere: Node3D = reperes[0]["noeud"]
		_noter("repère de secours en %s : il y marche" % repere.global_position)
		_tricher("étape PASSÉE par un repère de secours, pas jouée : %s" % cle)
		await _aller_vers(repere, 0.8)
		type = "secours"
		fait = "marché au repère de secours"
	# Le repère du but (ecran_histoire.gd, groupe « but_histoire ») : là où la minimap envoie.
	var but := _repere_du_but()
	if cle == "11_la_nuit_du_grand_siege/coffre" and _traversee != "":
		return await _coffre_de_l_aube(der, cle)
	if type != "secours" and not _sur_une_autre_carte() and but != null and but.is_inside_tree() and not type in ["parler", "porter"] and not _enfant_dehors(cle) \
			and not cle in ["04_le_phare/sommet", "04_le_phare/allumer"]:  # au milieu de la tour : on monte par la rampe du dehors
		_noter("repère du but en %s, %s : il y va" % [_arrondi(but.global_position), _cote_et_distance(but.global_position)])
		await _aller_au_point(but.global_position, 3.0)
	match type:
		"secours":
			pass
		"aller":
			if etape.get("lieu") is Array:
				var lieu: Array = etape["lieu"]
				await _aller_au_point(Vector3(float(lieu[0]), float(lieu[1]), float(lieu[2])), float(etape.get("rayon_m", 10.0)) * 0.5)
				fait = "allé en %s" % [lieu]
			elif etape.has("carte"):
				fait = "carte « %s » : aucun passage connu du pilote" % etape["carte"]
			else:
				fait = "aucun lieu écrit (trace %s)" % etape.get("trace", "")
		"parler", "porter":
			var qui: String = etape["qui"]
			var pnj := _pnj(Recit.pnj_de(qui))
			if pnj == null:
				return "« %s » (%s) absent de la carte" % [qui, Recit.pnj_de(qui)]
			if type == "porter" and _joueur_commun.inventaire.compter(str(etape.get("objet", ""))) == 0:
				fait = "porter : « %s » pas dans le sac ; " % etape.get("objet", "")
			_il_vient = bool(etape.get("vient", false))
			if not (_il_vient and _traversee != ""):
				await _aller_vers(pnj, 2.5)  # celui qui « vient vers toi » : il l'attend, au calme
			await _parler(pnj, ligne)
			_il_vient = false
			_noter("parlé à %s : « %s »" % [qui, _dialogue.texte.text.left(100) if _dialogue.est_ouvert() else ""])
			await _fermer_le_dialogue()
			fait += "parlé à %s" % qui
		"battre":
			var cibles: Array = etape["cible"] if etape.get("cible") is Array else ([etape["cible"]] if etape.has("cible") else [])
			if _ce_que_le_pilote_ne_sait_pas(etape) != "" and _lieu_proche(cle) == null:
				return "pas essayé"
			if _lieu_proche(cle) != null:
				fait = "combat de lieu"
			elif cibles.is_empty():
				fait = "rien à frapper d'écrit (trace %s)" % etape.get("trace", "")
			else:
				while der.cle_de_l_etape() == cle and _temps - debut < ETAPE_MAX_S and not _fini_sur_mort:
					var cible := _ennemi_proche(40.0, cibles)
					if cible == null:
						cible = await _ennemi_parmi(cibles)
					if cible == null:
						break
					var nom := String(cible.name)
					var t_avant := _temps
					var tue := await _tuer(cible)
					_noter("%s %s : %s %d / %d" % [nom, "tué" if tue else "PAS tué", cle, der.compte_de_l_etape(), int(etape.get("quantite", 1))])
					if not tue and (_temps - t_avant < 0.5 or _boucle_vue):
						# Un combat qui rend la main aussitôt (044201 : SqueletteDroite2, 6,5 millions de fois
						# à 30:13) : il attend une seconde et le laisse, il en cherche un autre.
						_boucle_vue = false
						if is_instance_valid(cible):
							_laisses[cible.get_instance_id()] = true
							_noter("%s laissé : son combat rend la main sans que le temps passe (%s)" % [nom, _pourquoi_pas_frappe(cible)])
						await _attendre(1.0)
				fait = "frappé %s" % [cibles]
		"quete":
			var id: String = etape["quete"]
			var sous := _ligne_vide(ligne["numero"], ligne["titre"], id, "")
			await _jouer_quete(id, sous)
			ligne["notes"].append_array(sous["notes"])
			fait = "quête %s : %s" % [id, sous["bloque"] if sous["bloque"] != "" else "rendue"]
		"choisir":
			var option: Dictionary = etape["options"][0]
			if option.has("qui"):
				var pnj := _pnj(Recit.pnj_de(option["qui"]))
				if pnj != null:
					await _aller_vers(pnj, 2.5)
					await _parler(pnj, ligne)
					await _fermer_le_dialogue()
				fait = "choix « %s » : parlé à %s" % [option["id"], option["qui"]]
			elif option.has("cible"):
				var cible := await _ennemi_parmi(option["cible"] if option["cible"] is Array else [option["cible"]])
				if cible != null:
					await _tuer(cible)
				fait = "choix « %s » : frappé %s" % [option["id"], option["cible"]]
			else:
				fait = "choix « %s » : rien à faire d'écrit (trace %s)" % [option["id"], option.get("trace", "")]
		"tenir", "attendre":
			fait = "attendu (trace %s)" % etape.get("trace", "")
			if str(etape.get("trace", "")).contains("mannequin") and str(etape.get("trace", "")).contains("frapp"):
				fait = await _frapper_un_mannequin(der, cle)
			if str(etape.get("trace", "")).contains("vague"):
				await _vers_le_chateau()
				fait += ", au château"
		"script":
			if etape.get("lieu") is Array:
				var lieu: Array = etape["lieu"]
				await _aller_au_point(Vector3(float(lieu[0]), float(lieu[1]), float(lieu[2])), 3.0)
			fait = "script %s" % etape.get("script", "")
			if _est_en_chemin(etape):
				fait = await _chose_en_chemin(der, etape, cle)
		_:
			fait = "type « %s » inconnu du pilote" % type
	# Un lieu qui se joue (le cercle des orages, le tumulus, la cour de Garm) : son propre pilote.
	var fouille := await _fouiller_le_village(der, cle)
	if fouille != "":
		fait += " ; " + fouille
	var monte := await _monter_ce_qui_se_monte(der, cle)
	if monte != "":
		fait += " ; " + monte
	var geste := await _faire_les_gestes(der, cle)
	if geste != "":
		fait += " ; " + geste
	var joue := await _jouer_le_lieu(der, cle)
	if joue != "":
		fait += " ; " + joue
	# Le joueur a fait ce qui est écrit : il attend, frappe ce qui l'attaque, et rien d'autre.
	var attente := _temps
	var laissee_dite := false
	# Un choix dont l'autre issue est « la vague suivante » (quête 10 : mercenaires, étal) : comme un
	# joueur pressé, il la laisse venir, et la pause entre deux vagues dure une minute et demie.
	var issue_de_vague: bool = type == "choisir" and (etape.get("options", []) as Array).any(func(o: Variant) -> bool: return o is Dictionary and str(o.get("trace", "")).contains("vague"))
	# Les dix vagues (quête 10) : jusqu'à quatre vagues dans une étape, une longue pause entre deux.
	var patience := 2400.0 if cle.begins_with("10_") and type in ["tenir", "script"] else maxf(400.0 if issue_de_vague else RIEN_S, _attente_d_une_chose_laissee(etape))
	if issue_de_vague and der.cle_de_l_etape() == cle:
		_noter("étape %s : il ne le fait pas ; l'autre issue est la vague suivante, il l'attend (au plus %d s)" % [cle, roundi(patience)])
	while der.cle_de_l_etape() == cle and _temps - attente < patience:
		if patience > RIEN_S and _attente_d_une_chose_laissee(etape) > 0.0:
			# Pas faite : l'histoire la laisse quand il est resté là assez longtemps (en_chemin.gd,
			# « laisse_apres_s », à moins de 25 m). Il attend donc près du lieu, et le dit.
			_nouveau_a = _temps
			await _s_abriter_des_dragons()
			var place: Array = etape.get("lieu", [])
			if place.size() >= 3 and Vector2(_joueur.global_position.x - float(place[0]), _joueur.global_position.z - float(place[2])).length() > 15.0:
				await _aller_au_point(Vector3(float(place[0]), float(place[1]), float(place[2])), 5.0)
			if not laissee_dite:
				laissee_dite = true
				_noter("étape %s : pas faite ; il reste près du lieu, l'histoire la laisse au bout de %d s" % [cle, roundi(patience)])
		await _attendre(1.0)
		_soigner()
		if issue_de_vague:
			_nouveau_a = _temps
		if type in ["tenir", "attendre", "battre", "script"] or issue_de_vague:
			var proche := _ennemi_proche(60.0 if patience > RIEN_S else 15.0)
			if proche != null:
				await _tuer(proche)
	if der.cle_de_l_etape() == cle:
		if etape.get("lieu") is Array:
			var l: Array = etape["lieu"]
			fait += " (héros à %d m du lieu, rayon %s ; « joueur » : %s)" % [roundi(Vector2(_joueur.global_position.x - float(l[0]),
				_joueur.global_position.z - float(l[2])).length()), etape.get("rayon_m", 10), _arrondi((get_first_node_in_group("joueur") as Node3D).global_position)]
		return "%s, puis rien pendant %d s" % [fait, roundi(patience)]
	return fait


## Le texte de l'étape, à l'écran sans rien ouvrir : sur une étiquette visible.
func _a_l_ecran(der, etape: Dictionary) -> bool:
	var voulu := str(etape.get("journal", "")).left(25)
	if voulu == "":
		return false
	for l: Node in root.find_children("*", "Label", true, false):
		if l is Label and l.is_visible_in_tree() and (l as Label).text.contains(voulu):
			return true
	for l: Node in root.find_children("*", "Label3D", true, false):
		if l is Label3D and l.is_visible_in_tree() and (l as Label3D).text.contains(voulu):
			return true
	for l: Node in root.find_children("*", "RichTextLabel", true, false):
		if l is RichTextLabel and l.is_visible_in_tree() and (l as RichTextLabel).get_parsed_text().contains(voulu):
			return true
	return false


## Un repère de l'étape sur la minimap : le personnage à qui parler marqué, ou un repère
## qui n'est ni le départ, ni le château, ni un ennemi, ni un personnage sans marque.
func _sur_la_minimap(etape: Dictionary) -> bool:
	var minimap: Node = null
	for n: Node in root.find_children("*", "Control", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with("minimap.gd"):
			minimap = n
			break
	if minimap == null or not minimap.has_method("reperes"):
		return false
	for r: Dictionary in minimap.reperes():
		var genre := str(r.get("genre", ""))
		if not genre in ["depart", "chateau", "lac", "ennemi", "joueur", "pnj", "marchand", "fantome", "boss", "voleur", "terrier", "poste"]:
			return true
		if genre in ["pnj", "marchand"] and str(r.get("symbole", "")) != "" and etape["type"] in ["parler", "porter", "quete", "choisir"]:
			return true
	return false


## L'écran entier tel que le joueur le voit, et la liste de ses textes ; ce qu'il fallait faire va
## à part, dans reponses.txt.
func _photographier(fiche: Dictionary, etape: Dictionary, quand := "") -> void:
	var Recit = load("res://scripts/histoire/recit.gd")
	_photos += 1
	var nom := "etape-%02d" % _photos
	if _planche == "":
		nom = "q%02d-%s%s" % [int(fiche["numero"]), str(etape.get("id", "?")), ("-" + quand) if quand != "" else ""]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dossier_images))
	await _attendre(1.5)  # le temps que la phrase dite s'affiche
	if _images:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image != null and not image.is_empty():
			image.save_jpg(_dossier_images.path_join(nom + ".jpg"), 0.85)
	var textes: PackedStringArray = []
	var vue := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for n: Node in root.find_children("*", "Control", true, false):
		if not _vraiment_visible(n as Control, vue):
			continue
		var texte := ""
		if n is Label:
			texte = (n as Label).text
		elif n is RichTextLabel:
			texte = (n as RichTextLabel).get_parsed_text()
		elif n is Button:
			texte = (n as Button).text
		elif n is LineEdit:
			texte = (n as LineEdit).text
		texte = texte.strip_edges().replace("\n", " / ")
		if texte != "" and not texte in textes:
			textes.append(texte)
	var signes: PackedStringArray = []
	var autour: PackedStringArray = []
	for n: Node in root.find_children("*", "Label3D", true, false):
		var l := n as Label3D
		if not l.is_visible_in_tree() or l.text.strip_edges() == "" or not _camera.is_position_in_frustum(l.global_position) \
				or _distance(l) > 60.0:
			continue
		var porteur := l.get_parent()
		while porteur != null and porteur.get("id_pnj") == null:
			porteur = porteur.get_parent()
		var sur := " au-dessus de %s" % _nom_vu(porteur) if porteur != null else ""
		var ligne := "« %s »%s, %s" % [l.text.strip_edges().replace("\n", " / "), sur, _cote_et_distance(l.global_position)]
		if l.text.strip_edges() in ["!", "?"]:
			signes.append(ligne)
		elif not ligne in textes:
			textes.append(ligne)
	var minimap := _reperes_minimap()
	for e: Node in get_nodes_in_group("pnj_amicaux") + get_nodes_in_group("ennemis"):
		if e is Node3D and e.is_inside_tree() and _distance(e) < 30.0 and not (e.has_method("est_vivant") and not e.est_vivant()):
			autour.append("%s, %s" % [_nom_vu(e), _cote_et_distance(e.global_position)])
	for mot in _decor_autour():
		autour.append(mot)
	var fichier := FileAccess.open(_dossier_images.path_join(nom + ".txt"), FileAccess.WRITE)
	if fichier != null:
		fichier.store_string("Textes à l'écran :\n- %s\n\nSignes au-dessus des têtes :\n- %s\n\nMinimap :\n- %s\n\nAutour, à moins de 30 m :\n- %s\n" % [
			"\n- ".join(textes) if not textes.is_empty() else "(aucun)",
			"\n- ".join(signes) if not signes.is_empty() else "(aucun)",
			"\n- ".join(minimap) if not minimap.is_empty() else "(aucun repère)",
			"\n- ".join(autour) if not autour.is_empty() else "(rien)"])
		fichier.close()
	var but := ""
	match str(etape["type"]):
		"parler", "porter":
			var pnj := _pnj(Recit.pnj_de(str(etape["qui"])))
			but = "parler à %s (clic droit)%s" % [etape["qui"], (", en %s" % _arrondi(pnj.global_position)) if pnj != null else ", absent de la carte"]
		"aller":
			but = "aller en %s" % [etape.get("lieu", etape.get("carte", "?"))]
		"battre":
			but = "abattre %s × %d" % [etape.get("cible", "?"), int(etape.get("quantite", 1))]
		"quete":
			but = "faire la quête %s de %s" % [etape["quete"], Catalogue.obtenir_quete(str(etape["quete"])).get("donneur", "?")]
		_:
			but = "%s" % etape["type"]
	var reperes: Array = _histoire.reperes_de_secours() if _histoire.has_method("reperes_de_secours") else []
	if not reperes.is_empty() and is_instance_valid(reperes[0]["noeud"]):
		but += " ; ou marcher au repère de lumière, en %s" % _arrondi(reperes[0]["noeud"].global_position)
	_reponses.append("%s : quête %d « %s », étape « %s » (%s) : %s. Le héros est en %s. Le journal dit : « %s »." % [nom,
		int(fiche["numero"]), fiche["titre"], etape.get("id", "?"), etape["type"], but, _arrondi(_joueur.global_position),
		etape.get("journal", "")])
	var r := FileAccess.open(_chemin_table.get_base_dir().path_join("reponses.txt"), FileAccess.WRITE)
	if r != null:
		r.store_string("\n".join(_reponses) + "\n")
		r.close()
	_noter("planche : %s pris (%d textes)" % [nom, textes.size()])


## Visible pour de vrai : ni caché, ni transparent, dans l'écran, pas vide.
func _vraiment_visible(c: Control, vue: Rect2) -> bool:
	if not c.is_visible_in_tree() or c.get_global_rect().size.x < 2.0 or not vue.intersects(c.get_global_rect()):
		return false
	var n: Node = c
	while n != null:
		if n is CanvasItem and ((n as CanvasItem).modulate.a < 0.05 or (n as CanvasItem).self_modulate.a < 0.05):
			return false
		if n is CanvasLayer and not (n as CanvasLayer).visible:
			return false
		n = n.get_parent()
	return true


## Nord en haut de la minimap : le nord est -z.
func _cote_et_distance(ou: Vector3) -> String:
	if not _heros_la():
		return ""
	var v := Vector2(ou.x - _joueur.global_position.x, ou.z - _joueur.global_position.z)
	if v.length() < 1.5:
		return "tout près"
	var angle := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)
	var cotes := ["au nord", "au nord-est", "à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest"]
	return "%s, à %d m" % [cotes[roundi(angle / 45.0) % 8], roundi(v.length())]


func _nom_vu(n_brut) -> String:
	var n: Node = n_brut if is_instance_valid(n_brut) else null  # effacé : null, jamais une erreur à l'appel
	if n == null:
		return "?"
	var id := str(n.get("id_pnj"))
	var nom := str(Catalogue.obtenir_pnj(id).get("nom", "")) if id != "" else ""
	if n.is_in_group("ennemis"):
		return "un ennemi (%s)" % nom if nom != "" else "un ennemi"
	return nom if nom != "" else "quelqu'un"


func _reperes_minimap() -> PackedStringArray:
	var dits: PackedStringArray = []
	for n: Node in root.find_children("*", "Control", true, false):
		var script: Script = n.get_script()
		if script == null or not script.resource_path.ends_with("minimap.gd") or not n.has_method("reperes"):
			continue
		for r: Dictionary in n.reperes():
			var genre := str(r.get("genre", ""))
			if genre in ["joueur", "ennemi"] or (genre in ["pnj", "marchand"] and str(r.get("symbole", "")) == ""):
				continue
			var monde: Vector2 = r.get("monde", Vector2.ZERO)
			dits.append("%s%s, %s" % [genre, (" « %s »" % r["symbole"]) if str(r.get("symbole", "")) != "" else "",
				_cote_et_distance(Vector3(monde.x, 0.0, monde.y))])
		break
	return dits


const DECOR := {"porte": "une porte", "cercle": "un cercle de pierres", "pierre": "des pierres", "tour": "une tour",
	"coffre": "un coffre", "bucher": "un bûcher", "feu": "un feu", "mur": "un mur", "tas": "un tas d'os", "statue": "une statue",
	"portail": "un portail", "cloche": "une cloche", "chateau": "le château", "maison": "une maison", "etal": "un étal",
	"tente": "une tente", "puits": "un puits", "pont": "un pont", "escalier": "un escalier", "tombe": "une tombe",
	"chaine": "une chaîne", "lance": "une lance", "phare": "un phare", "navire": "un navire", "eglise": "une église",
	"lumiere": "une lumière", "secours": "une colonne de lumière", "repere": "un repère", "corps": "un corps", "chariot": "un chariot"}


## Ce qu'on voit autour, en mots simples, d'après le nom des choses à moins de 30 m.
func _decor_autour() -> PackedStringArray:
	var vus := {}
	for n: Node in _scene.find_children("*", "Node3D", true, false):
		var corps := n as Node3D
		if corps == null or not corps.is_visible_in_tree() or _distance(corps) > 30.0 or n.is_in_group("ennemis") or n.is_in_group("pnj_amicaux"):
			continue
		var nom := String(n.name).to_lower().replace("é", "e").replace("è", "e").replace("â", "a").replace("û", "u").replace("ê", "e")
		for mot: String in DECOR:
			if nom.contains(mot):
				var dit: String = DECOR[mot]
				if not vus.has(dit) or _distance(corps) < vus[dit][0]:
					vus[dit] = [_distance(corps), corps.global_position]
				break
	var dits: PackedStringArray = []
	for dit: String in vus:
		dits.append("%s, %s" % [dit, _cote_et_distance(vus[dit][1])])
	return dits


func _arrondi(v: Vector3) -> String:
	return "(%d, %d, %d)" % [roundi(v.x), roundi(v.y), roundi(v.z)]


## Trois fois de suite : une quête déjà rendue ne doit jamais revenir.
func _reparler_a_maelle(ligne: Dictionary) -> void:
	if _traversee != "":
		return  # une vérification d'essai, pas l'histoire : la traversée ne retourne pas la voir
	var maelle := _pnj(_pnj_du_guide())
	if maelle == null:
		ligne["notes"].append("Maëlle absente pour reparler")
		return
	var dits: PackedStringArray = []
	for fois in 3:
		maelle = _pnj(_pnj_du_guide())
		if maelle == null or _dialogue == null or not is_instance_valid(_dialogue):
			ligne["notes"].append("Maëlle partie pendant qu'il lui reparlait (fois %d)" % (fois + 1))
			break
		await _aller_vers(maelle, 2.5, 8.0)
		await _parler(maelle, ligne)
		if not is_instance_valid(_dialogue) or not is_instance_valid(maelle):
			ligne["notes"].append("la carte a changé pendant qu'il reparlait à Maëlle (fois %d)" % (fois + 1))
			break
		var quete: String = _dialogue._quete if _dialogue.est_ouvert() else ""
		var texte: String = _dialogue.texte.text if _dialogue.est_ouvert() else ""
		dits.append(texte.left(50))
		if quete != "" and _dialogue.bouton_accepter.visible and _joueur_commun.quetes.nombre_rendues(quete) > 0:
			var rouge := "Maëlle redonne « %s », déjà rendue %d fois (fois %d)" % [quete, _joueur_commun.quetes.nombre_rendues(quete), fois + 1]
			if not str(ligne["bloque"]).contains("Maëlle redonne"):
				ligne["bloque"] = (str(ligne["bloque"]) + " ; " if ligne["bloque"] != "" else "") + rouge
			_noter("ROUGE : " + rouge)
		await _fermer_le_dialogue()
	_noter("Maëlle, trois fois : %s" % " / ".join(dits))


## La sauvegarde après la quête [param numero], pour reprendre de là (partie=…).
## Le fichier de sauvegarde du jeu, tel quel (apres_NN.json, et apres_<quête>.json : 10 et 10b
## ont le même numéro).
func _garder_la_partie(numero: int, id_q := "") -> void:
	_auto.demander_sauvegarde()
	await _attendre(0.5)
	var dossier := _chemin_table.get_base_dir().path_join("alpha_parties")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dossier))
	var lu := FileAccess.get_file_as_string(PARTIE)
	for nom in ["apres_%02d.json" % numero] + (["apres_%s.json" % id_q] if id_q != "" else []):
		var f := FileAccess.open(dossier.path_join(nom), FileAccess.WRITE)
		if f != null:
			f.store_string(lu)
			f.close()
	_noter("partie gardée après la quête %s : %s (%d octets)" % [id_q if id_q != "" else str(numero),
		dossier.path_join("apres_%s.json" % (id_q if id_q != "" else "%02d" % numero)), lu.length()])
	_dire_les_services("fin de %s" % (id_q if id_q != "" else str(numero)))


## Qui vend (et quoi), qui entraîne, qui enchante : ceux qui sont là, et ce que le catalogue dit d'eux.
## À la fin d'une quête, puis en rouvrant la partie : les deux doivent dire la même chose.
func _dire_les_services(quand: String) -> void:
	var rayons: Dictionary = Catalogue.reglages_marchand().get("rayons", {})
	var dits: PackedStringArray = []
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if not pnj is Node3D or not (pnj as Node3D).is_visible_in_tree():
			continue
		var id := str(pnj.get("id_pnj"))
		var fiche: Dictionary = Catalogue.obtenir_pnj(id)
		if fiche.get("marchand", false):
			for rayon: Variant in rayons.get(id, ["sans rayon"]):
				dits.append("%s vend %s" % [id, rayon])
		for metier: String in ["maitre_d_armes", "enchanteur"]:
			if fiche.get(metier, false):
				dits.append("%s est %s" % [id, metier])
		# Celui qui fait aussi le métier d'un mort (un bouton chez lui), et la place d'un mort où son métier s'ouvre.
		for metier: Array in root.get_node("Histoire").reprise(pnj).get("metiers", []):
			if str(metier[2].get("id_pnj")) != id:
				dits.append("%s reprend %s de %s" % [id, metier[1], metier[2].get("id_pnj")])
	for place: Node in get_nodes_in_group(load("res://scripts/touche_fouiller.gd").GROUPE):
		if place.get("fiche") is Dictionary and place.get("fiche").has("ouvre"):
			dits.append("%s ouvre %s" % [place.get("fiche").get("nom", "?"), place.get("fiche")["ouvre"][1]])
	dits.sort()
	var ligne := "SERVICES | %s | %s" % [quand, " ; ".join(dits) if not dits.is_empty() else "PERSONNE"]
	print(ligne)
	_noter(ligne)


## Une vieille partie : niveau 60, les anciennes quêtes rendues, sauvée et rouverte.
func _vieillir() -> void:
	if not _peut_ecrire("niveau 60 donné"):
		return
	_personnage().definir_niveau(60)
	for definition: Dictionary in Catalogue.lister_quetes():
		var id: String = definition["id"]
		_joueur_commun.quetes.passer(id)
		_joueur_commun.quetes.obtenir_quete(id).fois_rendue = 3
	_tricher("vieille partie fabriquée : niveau 60, quêtes du catalogue rendues 3 fois")
	_noter("vieille partie : niveau 60, rendues : %s" % ", ".join(PackedStringArray(Catalogue.lister_quetes().map(
		func(d: Dictionary) -> String: return d["id"]))))
	await _quitter_et_revenir({"notes": [], "bloque": ""})


func _chaine_du_catalogue() -> String:
	var suite := 0
	var bloque := ""
	for l: Dictionary in _lignes:
		if l["numero"] == 0:
			continue
		if _etat(l) == "finie" and bloque == "":
			suite = l["numero"]
		elif bloque == "":
			bloque = "quête %d (%s) : %s" % [l["numero"], l["titre"], l["bloque"] if l["bloque"] != "" else _etat(l)]
	return "CHAÎNE : quêtes 1 à %d sur 18, %s (sans le système « histoire »)" % [suite, ("bloque à " + bloque) if bloque != "" else "rien ne bloque"]


func _aller_au_point(ou: Vector3, rayon: float) -> void:
	if _fini_sur_mort or not _heros_la():
		return
	var balise := Node3D.new()
	_scene.add_child(balise)
	balise.global_position = ou
	await _aller_vers(balise, maxf(rayon, 1.5))
	if is_instance_valid(balise):  # partie avec l'ancienne carte
		balise.queue_free()


func _vers_le_chateau() -> void:
	var reglages: Dictionary = Catalogue.reglages_horloge().get("vague", {})
	var centre: Array = reglages.get("centre", [90, 0])
	if _traversee == "":
		_tricher("déplacement direct (attendre la vague au château)")
	if _traversee != "":
		await _marcher_vers(_au_sol(Vector3(float(centre[0]) - 20.0, 0.0, float(centre[1]))), 45.0)  # un détour : 45 s au plus
		return
	await _teleporter(_au_sol(Vector3(float(centre[0]) - 20.0, 0.0, float(centre[1]))))


## L'étape demande de frapper un mannequin (quête 10, « paille » : la trace « [mannequin] …
## frappé ») : le seul cas où il en vise un. Le plus proche, à portée de tir ; un clic droit sur
## lui (le coup automatique part), un sort ; jusqu'à ce que l'étape passe, 20 s au plus.
func _frapper_un_mannequin(der, cle: String) -> String:
	var paille: Node3D = null
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and (e as Node3D).is_inside_tree() and e.get("ne_perd_jamais_de_vie") == true \
				and (paille == null or _distance(e) < _distance(paille)):
			paille = e
	if paille == null:
		return "frapper un mannequin : aucun sur la carte"
	var portee := TIR_M - 2.0 if _est_a_distance() else 1.8
	if _distance(paille) > portee:
		await _aller_vers(paille, portee, 45.0)
	var depuis := _temps
	var clics := 0
	while is_instance_valid(paille) and der.cle_de_l_etape() == cle and _temps - depuis < 20.0 and not _fini_sur_mort:
		_orienter(paille.global_position - _joueur.global_position)
		if clics == 0 or fmod(_temps - depuis, 4.0) < 0.05:
			await _viser(paille)
			await _clic(_camera.unproject_position(paille.global_position + Vector3(0.0, 1.0, 0.0)), MOUSE_BUTTON_RIGHT)
			clics += 1
			var k := _touche_du_sort()
			if k != KEY_NONE:
				await _appuyer(k)
		await physics_frame
	return "mannequin %s visé et frappé (%d clics, %d s) : étape %s" % [paille.name if is_instance_valid(paille) else "?", clics,
		roundi(_temps - depuis), "passée" if der.cle_de_l_etape() != cle else "pas passée"]


func _ennemi_parmi(ids: Array) -> Node3D:
	for id in ids:
		var e := await _ennemi(str(id))
		if e != null:
			return e
	return null


## Un mannequin d'entraînement (mannequin.gd) : il ne meurt pas et n'attaque pas, on ne le frappe pas.
## Et plus largement ce qu'il ne frappe pas : la cible du dragon volant (dragon_cible.gd, nommée
## « Cible »), hors des quêtes du dragon ; ce qu'il a laissé après dix combats sans le tuer.
func _mannequin(e_brut) -> bool:
	var e: Node = e_brut if is_instance_valid(e_brut) else null  # effacé : null, jamais une erreur à l'appel
	if e == null or not is_instance_valid(e) or _laisses.has(e.get_instance_id()):
		return true
	var script: Script = e.get_script()
	if script == null:
		return false
	# Un vrai ennemi est un ennemi.gd, ou un script qui en hérite. Le reste du groupe
	# « ennemis » (les cibles « Cible » des dragons et des boss de dragon_cible.gd et
	# de ses héritiers) ne se combat que
	# là où le jeu le met en combat : les quêtes 13 et 14 (dragons), 17 et 18 (fin), ou
	# quand sa barre de boss est en haut de l'écran.
	if e.get("ne_perd_jamais_de_vie") == true:
		return true  # le mannequin d'entraînement (mannequin.gd) : il ne perd jamais de vie
	var s: Script = script
	while s != null:
		if s.resource_path.ends_with("/scripts/ennemi.gd"):
			return false
		s = s.get_base_script()
	if e.has_meta(&"barre_en_haut"):
		return false
	for cle in ["13_", "14_", "17_", "18_"]:
		if _cle_en_cours.begins_with(cle):
			return false
	return true


func _ennemi_proche(rayon: float, ids: Array = []) -> Node3D:
	var meilleur: Node3D = null
	if _fini_sur_mort or not _heros_la():
		return null  # la carte se refait (mort) : rien à lire dans un arbre qu'on libère
	for e in get_nodes_in_group("ennemis"):
		if _fini_sur_mort:
			return null
		if not is_instance_valid(e) or not e.is_inside_tree() or e.is_queued_for_deletion() or not _visible_et_debout(e):
			continue
		if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and _distance(e) < rayon and not _mannequin(e) \
				and (ids.is_empty() or str(e.get("id_pnj")) in ids) \
				and (meilleur == null or _distance(e) < _distance(meilleur)):
			meilleur = e
	return meilleur


# --- Sauvegarde, mort -------------------------------------------------------------

func _ouvrir_la_carte() -> void:
	_noter("ouvre la carte d'essai (%s)" % PARTIE)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()


var _carte_prise_a := -100.0


func _prendre_la_nouvelle_carte() -> void:
	_lacher_tout()
	await _attendre_la_carte()
	_histoire = root.get_node_or_null("Histoire")
	_module = null
	_module_de = ""
	_reprendre = false
	_miettes.clear()
	_retour.clear()
	_murs_lus_a = -100.0
	_carte_prise_a = _temps
	_noter("autre carte : %s, héros en %s" % [_scene.scene_file_path.get_file(), _arrondi(_joueur.global_position)])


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
	var remonte: PackedStringArray = []
	for cle: String in avant:
		if avant[cle] is Dictionary and apres[cle] is Dictionary:
			for sous: String in avant[cle]:
				var a = avant[cle][sous]
				var b = apres[cle].get(sous)
				if a == b:
					continue
				# Ce qui se régénère (mana, vie, endurance) peut remonter entre la photo et la carte rouverte.
				if sous in ["mana", "pv", "vie", "endurance"] and (a is float or a is int) and (b is float or b is int) and float(b) >= float(a):
					remonte.append("%s %s → %s" % [sous, a, b])
				else:
					ecarts.append("%s.%s : %s → %s" % [cle, sous, str(a).left(80), str(b).left(80)])
			for sous: String in apres[cle]:
				if not avant[cle].has(sous):
					ecarts.append("%s.%s : (rien) → %s" % [cle, sous, str(apres[cle][sous]).left(80)])
		elif avant[cle] != apres[cle]:
			ecarts.append("%s : %s → %s" % [cle, str(avant[cle]).left(80), str(apres[cle]).left(80)])
	if not remonte.is_empty():
		ligne["notes"].append("rechargée : remonté en se reposant : " + ", ".join(remonte))
	_noter("rechargée : %s%s" % ["identique" if ecarts.is_empty() else "différente : " + " ; ".join(ecarts),
		(" (remonté : %s)" % ", ".join(remonte)) if not remonte.is_empty() else ""])
	var gains := Array(ecarts).filter(func(e: String) -> bool: return e.begins_with("inventaire.") and e.contains(": (rien) → "))
	if not ecarts.is_empty() and gains.size() == ecarts.size():
		# Des objets en plus, rien de perdu : pas un blocage, une chose à revoir.
		ligne["a_revoir"] = (str(ligne.get("a_revoir", "")) + " ; " if str(ligne.get("a_revoir", "")) != "" else "") \
			+ "rouverte avec des objets en plus : " + " ; ".join(ecarts)
		ligne["notes"].append(ligne["a_revoir"])
	elif ecarts.is_empty():
		ligne["notes"].append("sauvée, quittée, rechargée : identique")
	else:
		ligne["bloque"] = (ligne["bloque"] + " ; " if ligne["bloque"] != "" else "") + "rechargée différente : " + " ; ".join(ecarts)
		print("    avant : %s\n    après : %s" % [str(avant).left(400), str(apres).left(400)])


## La mort, une fois : ce qui en reste.
func _mourir(ligne: Dictionary) -> void:
	_mort_faite = true
	_mort_en_cours = true
	_auto.demander_sauvegarde()
	await _attendre(0.5)
	var niveau := _personnage().obtenir_niveau()
	var rendues: int = _joueur_commun.quetes.total_rendues()
	var compte_avant: Dictionary = _auto.compte.duplicate(true)
	_tricher("la mort : 100 000 dégâts reçus d'un coup")
	_noter("mort voulue : niveau %d, %d quête(s) rendue(s), compte %s" % [niveau, rendues, str(compte_avant.keys())])
	if not _peut_ecrire("mort voulue"):
		return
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
	ligne["notes"].append("mort au niveau %d, %d quête(s) rendue(s) → niveau %d, %d rendue(s) ; reste : %s ; fantômes %d ; revenu en %s" % [
		niveau, rendues, _personnage().obtenir_niveau(), _joueur_commun.quetes.total_rendues(),
		", ".join(garde) if not garde.is_empty() else "rien", fantomes, _arrondi(_joueur.global_position)])
	_noter(ligne["notes"][-1])
	_mort_en_cours = false
	_derniere_mort = ""
	if compte_avant.get("coffre") != null and compte_avant.get("coffre") != _auto.compte.get("coffre"):
		ligne["bloque"] = "coffre personnel changé par la mort"
	if _personnage().equipement.obtenir("arme") == "":
		await _s_equiper_du_sac()  # tout perdu : les armes de départ sont de nouveau au fond du sac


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
	for essai in 20:
		var meilleur: Node3D = null
		for e in get_nodes_in_group("ennemis"):
			if not e.has_method("est_vivant") or not e.est_vivant() or _mannequin(e) or not _visible_et_debout(e):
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
	if code in DEPLACEMENTS:
		if code == KEY_W and _avance_retenue:
			if enfoncee:
				return  # il se tourne d'abord ; _orienter la rend
			_avance_retenue = false
		_voulues[code] = enfoncee
		if _garde_du_portail != null:
			return  # il s'écarte d'un portail : la touche est retenue, et rendue dès qu'il est loin
	_envoyer_la_touche(code, enfoncee)


var _appuis := 0   # touches d'action pressées (pas la marche, pas la vue)


func _envoyer_la_touche(code: Key, enfoncee: bool) -> void:
	if enfoncee and not code in DEPLACEMENTS + [KEY_A, KEY_D, KEY_SHIFT]:
		_appuis += 1
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)
	# Godot garde les touches jusqu'à l'image suivante. Chez un joueur, c'est 1/60 s ; ici, sans écran et
	# serveur chargé, jusqu'à huit pas de physique par image : il tournait et avançait trop loin
	# (045201 : 2,5 rad/s, des tours sans fin en haut du phare). Elles passent donc tout de suite.
	Input.flush_buffered_events()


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


## Comme un joueur : B ouvre le sac, clic droit sur chaque objet dont la bulle dit « équiper »
## (les armes de départ sont au fond du sac), B le referme. Une arme en main suffit : il ne
## prend pas une deuxième arme à la place de la première.
func _s_equiper_du_sac() -> void:
	var hud: Node = null
	for n: Node in _scene.find_children("*", "", true, false):
		if n.get("grille_objets") != null:
			hud = n
			break
	if hud == null:
		_noter("sac : pas d'écran du sac trouvé")
		return
	await _appuyer(KEY_B)
	await _attendre(0.3)
	var pris: PackedStringArray = []
	for fois in 12:
		var grille: Control = hud.grille_objets
		var case_: Control = null
		for c: Node in grille.get_children():
			var cle := str(c.get("cle")) if c.get("cle") != null else ""
			if cle == "" or cle in pris or not (c is Control) or not str((c as Control).tooltip_text).contains("équiper"):
				continue
			if _garde_son_armure(cle):
				continue
			if cle.begins_with("longue_vue"):
				continue  # tenue en main, elle prend le clic droit et range l'arme : pas pour se battre
			var tenue := str(_personnage().equipement.obtenir("arme"))
			if _est_une_arme(cle) and (not _arme_permise(cle) or tenue != "" and _arme_permise(tenue)):
				continue  # une arme de sa façon remplace celle d'une autre façon, jamais l'inverse
			case_ = c
			break
		if case_ == null:
			break
		var cle_prise := str(case_.get("cle"))
		pris.append(cle_prise)
		await _clic(case_.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _attendre(0.2)
	await _appuyer(KEY_B)
	if not pris.is_empty():
		_noter("sac : clic droit sur %s ; arme en main « %s »" % [", ".join(pris), _personnage().equipement.obtenir("arme")])


## Une arme qui se tient au contact (pas l'arc, l'arbalète, le bâton ni la baguette).
func _est_de_melee(cle: String) -> bool:
	var id := cle.get_slice(":", 0)
	for mot in ["epee", "dague", "hache", "lance", "masse", "marteau"]:
		if id.begins_with(mot):
			return true
	return false


func _arme_de_melee() -> bool:
	return _est_de_melee(str(_personnage().equipement.obtenir("arme")))


## La façon épée : une arme de mêlée dans le sac et pas en main, il ouvre le sac et la prend.
func _prendre_l_epee() -> void:
	if _facon_nom != "epee" or _arme_de_melee() or _joueur_commun == null:
		return
	await _s_equiper_du_sac()
	if _arme_de_melee():
		_noter("façon épée : arme de mêlée en main, « %s », à la quête %d" % [_personnage().equipement.obtenir("arme"),
			int(_ligne_en_cours.get("numero", 0))])


func _est_une_arme(cle: String) -> bool:
	var id := cle.get_slice(":", 0)
	for mot in ["epee", "dague", "hache", "arc", "arbalete", "baton", "lance", "masse", "marteau", "baguette", "sceptre"]:
		if id.begins_with(mot):
			return true
	return false


func _cliquer(cible: Control) -> void:
	await process_frame
	await _clic(cible.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _viser(cible_brut) -> void:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _voir_si_mort() or not is_instance_valid(cible) or not cible.is_inside_tree():
		return
	# Tourné vers lui avec les touches A et D tenues, comme un joueur (au plus 2 s).
	for f in 120:
		if not is_instance_valid(cible) or _fini_sur_mort:
			break
		if _orienter(cible.global_position - _joueur.global_position):
			break
		await physics_frame
	_lacher_les_pivots()
	await _attendre(0.1)


func _parler(pnj_brut, ligne: Dictionary) -> void:
	var pnj: Node3D = pnj_brut if is_instance_valid(pnj_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _fini_sur_mort or not _heros_la():
		return
	var id_pnj := str(pnj.get("id_pnj")) if is_instance_valid(pnj) else ""
	for essai in 3:
		if _traversee != "" and _etape_changee():
			return  # il a dit ce qu'il avait à dire : l'histoire est déjà plus loin
		if (not is_instance_valid(pnj) or not pnj.is_inside_tree()) and id_pnj != "":
			pnj = _pnj(id_pnj)  # remplacé (il venait vers le héros, la carte rouverte) : le même, retrouvé
		if pnj == null or not is_instance_valid(pnj) or not pnj.is_inside_tree():
			_noter("le personnage à qui parler n'est plus là (carte changée ?)")
			return
		if _traversee != "":
			# Comme un joueur : d'abord ce qui l'attaque, jusqu'au calme (quelques secondes sans coup
			# reçu ni ennemi éveillé tout près : Maëlle attend à dix pas tant qu'il se bat), puis elle
			# qui vient, ou lui qui va jusqu'à elle, tout près.
			var calme_depuis := _temps
			while _temps - calme_depuis < 90.0 and not _fini_sur_mort and not _etape_changee():
				await _se_defendre(null)
				if _temps - _coup_recu_a > 4.0 and _ennemi_eveille(14.0) == null:
					break
				await _attendre(0.5)
			var vient_depuis := _temps
			var d_avant := _distance(pnj) if is_instance_valid(pnj) else INF
			var immobile_s := 0.0
			# Celui qui « vient vers toi » : il l'attend jusqu'à 90 s, au calme (il se bat si on
			# l'attaque) ; sinon 20 s, tant qu'il approche.
			while _temps - vient_depuis < (90.0 if _il_vient else 20.0) and not _fini_sur_mort and not _etape_changee() and _distance(_retrouve(pnj, id_pnj)) > 2.2:
				await _attendre(1.0)
				pnj = _retrouve(pnj, id_pnj)
				if _ennemi_a_ses_trousses(14.0) != null or _temps - _coup_recu_a < 2.0:
					await _se_defendre(null)
				var d := _distance(pnj)
				immobile_s = immobile_s + 1.0 if d > d_avant - 0.3 else 0.0
				if immobile_s >= (25.0 if _il_vient else 1.0):
					break  # il ne vient pas : il y va
				d_avant = d
			if is_instance_valid(pnj) and _temps - vient_depuis >= 1.0:
				_noter("calme après %d s, puis %d s à attendre %s : à %.1f m" % [roundi(vient_depuis - calme_depuis),
					roundi(_temps - vient_depuis), id_pnj, _distance(pnj)])
			var depuis := _temps
			while _temps - depuis < 90.0 and not _fini_sur_mort and not _etape_changee():
				if (not is_instance_valid(pnj) or not pnj.is_inside_tree()) and id_pnj != "":
					pnj = _pnj(id_pnj)
				if pnj == null or not is_instance_valid(pnj) or _distance(pnj) <= 2.2 or _a_portee_de_parler(pnj):
					break  # à portée du « parler à … » (dialogue.gd, _a_portee) : 044174, à 3,4 m d'Isaure, ça suffit
				await _aller_vers(pnj, 1.8, 10.0)
				if is_instance_valid(pnj) and _distance(pnj) > 2.2:
					await _se_defendre(null)
			if pnj == null or not is_instance_valid(pnj) or not pnj.is_inside_tree():
				_noter("le personnage à qui parler n'est plus là (carte changée ?)")
				return
		# Jamais de loin (043592, 043901 : un clic à 9 m tombait sur la boutique de Thibault) :
		# derrière un étal, il va devant l'étal (horloge_du_monde.json, pillage.etals, « devant »).
		var a_portee := _a_portee_de_parler(pnj)
		if not a_portee:
			if essai > 0:
				# 044270 : devant l'étal d'Isaure, 4,6 m, pas à portée ; par derrière les étals, 2,3 m,
				# à portée. Il essaie les huit côtés du personnage, à 2 m, le plus proche d'abord.
				await _faire_le_tour_pour_parler(pnj, id_pnj)
			else:
				await _aller_vers(pnj, 1.5, 15.0)
			pnj = _retrouve(pnj, id_pnj)
			if pnj == null:
				return
			a_portee = _a_portee_de_parler(pnj)
			if not a_portee:
				_noter("%s toujours hors de portée, à %.1f m : pas de clic de loin" % [id_pnj, _distance(pnj)])
				continue
		await _viser(pnj)
		if not is_instance_valid(pnj) or not pnj.is_inside_tree():
			return
		if _traversee != "":
			# Le bouton « parler à … » (bouton_special.gd, parler_quete) se presse avec F : chez un
			# marchand, le clic droit ouvrirait sa boutique, pas la conversation de l'histoire.
			await _appuyer(KEY_F)
			await _attendre(0.4)
			if _dialogue.est_ouvert():
				return
		await _clic(_camera.unproject_position(pnj.global_position + Vector3(0.0, 1.2, 0.0)), MOUSE_BUTTON_RIGHT)
		await _attendre(0.2)
		if _dialogue.est_ouvert():
			return
		if _boutique_ouverte() != null:
			_noter("clic droit sur %s : sa boutique s'ouvre, pas la conversation ; il la ferme" % id_pnj)
			await _appuyer(KEY_ESCAPE)
			await _attendre(0.3)
		if await _refuser_le_train(id_pnj):
			continue
		await _aller_vers(pnj, 1.8)
	if not is_instance_valid(pnj) or not pnj.is_inside_tree():
		return
	if _traversee != "" and _etape_changee():
		_noter("rien à dire à %s : l'histoire a déjà avancé" % id_pnj)  # 045123, traite 2 : arrêtée pour ça
		return
	_tricher("dialogue ouvert sans clic (le clic droit n'a pas pris)")
	if _traversee != "":
		return  # l'aide refusée : la traversée s'est arrêtée là
	_noter("clic droit sans effet sur %s, à %.1f m : dialogue ouvert directement" % [pnj.name, _distance(pnj)])
	ligne["notes"].append("dialogue ouvert sans clic")
	if not _peut_ecrire("dialogue ouvert directement"):
		return
	_dialogue._ouvrir(pnj)
	await process_frame


func _fermer_le_dialogue() -> void:
	if _dialogue != null and is_instance_valid(_dialogue) and _dialogue.est_ouvert():
		await _appuyer(KEY_ESCAPE)
		if _dialogue.est_ouvert():
			_dialogue.fermer()
	await _sortir_de_la_pause()


## Une fenêtre a mis le jeu en pause (le menu, ouvert par un Échap de trop) : Échap encore.
func _sortir_de_la_pause() -> void:
	for essai in 3:
		if not paused:
			return
		var menu := root.find_child("MenuPause", true, false)
		_noter("le jeu est en pause (menu %s) : Échap" % ("ouvert" if menu != null and menu.get("visible") else "fermé, autre fenêtre"))
		await _appuyer(KEY_ESCAPE)
		for i in 10:
			await process_frame
	if paused:
		_tricher("pause levée sans touche : une fenêtre la garde")
		paused = false


## Avance avec W, tourné vers la cible ; de loin, posé à 6 m d'abord.
func _aller_vers(cible_brut, distance: float, limite := 30.0, a_pied := false) -> bool:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _fini_sur_mort or not _heros_la():
		return false
	if _traversee != "":
		# Toujours une image au moins : ceux qui rappellent en boucle (parler à quelqu'un qui vient d'être
		# déplacé, 047172 et 047204, Aldric) tourneraient sinon sans fin dans la même image.
		await physics_frame
		cible = cible_brut if is_instance_valid(cible_brut) else null
		if not _heros_la():
			return false
	if _traversee != "" and _module_joue == "":
		await _descendre_du_dragon()
		cible = cible_brut if is_instance_valid(cible_brut) else null
		if _fini_sur_mort or not _heros_la():
			return false
	if _traversee != "" and not _sur_la_rampe and is_instance_valid(cible):
		await _descendre_du_phare(cible.global_position)
		cible = cible_brut if is_instance_valid(cible_brut) else null
		if is_instance_valid(cible) and not _fini_sur_mort and _heros_la():
			await _descendre_de_la_tour(cible.global_position)
		cible = cible_brut if is_instance_valid(cible_brut) else null
		if _fini_sur_mort or not _heros_la():
			return false
	# Un personnage libéré et remplacé en route (Maëlle qui vient vers lui) : retrouvé par son
	# identifiant à chaque image.
	var id_suivi := str(cible.get("id_pnj")) if is_instance_valid(cible) and cible.get("id_pnj") != null else ""
	if _traversee != "" and not _vers_l_entree and is_instance_valid(cible) and _distance(cible) > 4.0:
		# Ce qu'il cherche est dans un bâtiment (le coffre, dans le donjon) et lui dehors : d'abord
		# devant l'entrée, lue dans le jeu (batiment_ouvert.gd, devant()), puis dedans (044455 :
		# quatre minutes contre le mur ouest du donjon).
		var bat := _batiment_de(cible.global_position)
		if bat != null and _batiment_de(_joueur.global_position) != bat:
			var entree: Vector3 = bat.devant()
			if Vector2(entree.x - _joueur.global_position.x, entree.z - _joueur.global_position.z).length() > 1.5:
				_noter("%s est dans %s : d'abord devant son entrée, %s" % [cible.name, bat.name, _arrondi(entree)])
				_vers_l_entree = true
				var balise := Node3D.new()
				_scene.add_child(balise)
				balise.global_position = entree
				await _aller_vers(balise, 1.2, 45.0)
				if is_instance_valid(balise):  # partie avec l'ancienne carte
					balise.queue_free()
				_vers_l_entree = false
				await _ouvrir_une_porte_proche()
	if _traversee != "" and _module_joue == "" and not _au_retour and is_instance_valid(cible) and _distance(cible) > 400.0:
		await _rentrer_du_monde()
		cible = _retrouve(cible, id_suivi)
	if _traversee != "" and not a_pied and is_instance_valid(cible) and (_distance(cible) > 15.0 or _portail_entre(cible.global_position)):
		# Pas de déplacement direct : à pied, par le chemin des ennemis, puis tout droit.
		if _distance(cible) > 60.0 and _part_de_vie() < _vie_pour_partir() and _ennemi_a_ses_trousses(25.0) == null \
				and _joueur.global_position.distance_to(_dernier_combat_ou) > 30.0:
			_noter("long trajet (%.0f m) avec %d %% de vie : il se repose d'abord" % [_distance(cible), roundi(_part_de_vie() * 100)])
			await _se_reposer()
		var marque := Node3D.new()
		current_scene.add_child(marque)
		var depuis := _temps
		var loin_s := maxf(limite, _distance(cible) / 2.5)
		while is_instance_valid(cible) and _distance(cible) > distance and (_distance(cible) > 15.0 or _portail_entre(cible.global_position)) and _temps - depuis < loin_s and not _fini_sur_mort \
				and (_rentre or not _etape_changee()):
			if await _s_abriter_des_dragons():
				depuis = _temps
				cible = _retrouve(cible, id_suivi)
				if cible == null or not _heros_la():
					break
			await _se_defendre(cible)
			cible = _retrouve(cible, id_suivi)
			if cible == null or not _heros_la():
				break
			if _part_de_vie() < 0.75 and _joueur.global_position.distance_to(_dernier_combat_ou) > 30.0:
				await _se_reposer()  # assez loin du dernier combat : là, il se repose
				if _fini_sur_mort or not _heros_la():
					break
			marque.global_position = _prochain_pas(cible.global_position)
			var avant_pas := _joueur.global_position
			await _aller_vers(marque, 1.0, 2.0, true)
			if _heros_la() and _joueur.global_position.distance_to(avant_pas) < 1.0:
				await _ouvrir_une_porte_proche()
		if is_instance_valid(marque):  # partie avec l'ancienne carte
			marque.queue_free()
		if not _rentre and _etape_changee() and is_instance_valid(cible) and _distance(cible) > 15.0:
			return false  # l'étape a changé en route : il ne finit pas tout droit, à travers la montagne (045526, traite 2)
	elif is_instance_valid(cible) and _distance(cible) > LOIN_M and not a_pied:
		var vers := _joueur.global_position - cible.global_position
		_tricher("déplacement direct (plus de %d m)" % roundi(LOIN_M))
		# Posé plus loin s'il y a du monde là-bas (sans aide, toujours) : pas au milieu d'un camp
		# d'ennemis ; et posé sur le sol, pas dans la butte (l'église est en haut).
		var autour := 0
		for e: Node in get_nodes_in_group("ennemis"):
			if e is Node3D and (e as Node3D).is_inside_tree() and (e as Node3D).global_position.distance_to(cible.global_position) < 25.0:
				autour += 1
		var loin := 30.0 if _sans_aide else (25.0 if autour >= 3 else 6.0)
		await _teleporter(_au_sol(cible.global_position + Vector3(vers.x, 0.0, vers.z).normalized() * loin))
	if _fini_sur_mort or not _heros_la():
		return false
	var ecoule := 0.0
	var bloque_ici := _joueur.global_position
	var bloque_t := _temps
	_touche(KEY_W, true)
	while not _fini_sur_mort and _heros_la() and _retrouve(cible, id_suivi) != null and ecoule < limite:
		cible = _retrouve(cible, id_suivi)
		if _distance(cible) <= distance:
			break
		if _traversee != "" and not cible.is_in_group("ennemis") and await _repondre_au_coup(cible):
			cible = _retrouve(cible, id_suivi)
			if _fini_sur_mort or not _heros_la() or cible == null:
				break
			_touche(KEY_W, true)
		if _sans_aide and not cible.is_in_group("ennemis") and _ennemi_eveille(14.0 if _est_a_distance() else 7.0) != null:
			if _traversee == "":
				break  # un ennemi à portée : il s'arrête pour se battre, au lieu de marcher au milieu
			_touche(KEY_W, false)
			_lacher_les_pivots()
			await _se_defendre(cible)  # la traversée se bat, puis repart
			cible = _retrouve(cible, id_suivi)
			if _fini_sur_mort or not _heros_la() or cible == null:
				break
			_touche(KEY_W, true)
		var vers := cible.global_position - _joueur.global_position
		_orienter(vers)
		if _traversee != "" and not _sur_la_rampe:
			_regarder_la_pente(vers)
		await physics_frame
		if roundi(ecoule * 60.0) % 6 == 0:
			_tenir_la_vie()
		ecoule += 1.0 / 60.0
		if _traversee != "" and _temps - bloque_t > 1.0:
			# Rien gagné en une seconde, touche tenue : comme un joueur, il cherche à passer.
			if _joueur.global_position.distance_to(bloque_ici) < 0.3 and is_instance_valid(cible) and not _en_deblocage:
				_touche(KEY_W, false)
				_lacher_les_pivots()
				_en_deblocage = true
				await _debloquer(cible)
				_en_deblocage = false
				cible = _retrouve(cible, id_suivi)
				if _fini_sur_mort or not _heros_la() or cible == null:
					break
				_touche(KEY_W, true)
			bloque_ici = _joueur.global_position
			bloque_t = _temps
	if _au_pas:
		_au_pas = false
		_envoyer_la_touche(KEY_SHIFT, false)
	_touche(KEY_W, false)
	_lacher_les_pivots()
	await physics_frame
	cible = _retrouve(cible, id_suivi)
	return cible != null and _heros_la() and _distance(cible) <= distance


## [param n] s'il est encore là ; sinon le personnage du même identifiant ; sinon null.
func _retrouve(n_brut, id_pnj: String) -> Node3D:
	var n: Node3D = n_brut if is_instance_valid(n_brut) else null  # effacé : null, jamais une erreur à l'appel
	if n != null and is_instance_valid(n) and n.is_inside_tree():
		return n
	return _pnj(id_pnj) if id_pnj != "" else null


## Mort, il n'est pas là : depuis #1948 la carte ne se recharge plus, et son corps y reste. Tout ce qu'il faisait s'arrête.
func _heros_la() -> bool:
	return not _a_terre and _joueur != null and is_instance_valid(_joueur) and _joueur.is_inside_tree() and not _joueur.is_queued_for_deletion() \
		and _camera != null and is_instance_valid(_camera)


## L'aide de vie (dite au début) : sous la moitié, remise à plein, tout le temps, pas
## seulement entre deux coups ; une volée de huit morts tue sinon en une seconde.
func _tenir_la_vie() -> void:
	if _sans_aide or _joueur == null or not is_instance_valid(_joueur) or _joueur_commun == null:
		return
	var p = _personnage()
	if p.has_method("obtenir_pv_max") and p.obtenir_pv() < p.obtenir_pv_max() * 0.5:
		if not _vie_tenue:
			_vie_tenue = true
			_tricher("vie remise à plein dès qu'elle passe sous la moitié")
		_soigner()


func _soigner() -> void:
	if not _sans_aide and _peut_ecrire("vie et mana remises à plein (restaurer_tout)"):
		_personnage().restaurer_tout()


## Avant tout ce qui écrit dans le jeu (vie, niveau, place, sac, dialogue ouvert) : dans une
## traversée (la traite, la chaîne, l'éclaireur), c'est refusé, et le passage avec, raison dite.
## outils/verifier_traversee.py vérifie que chaque écriture passe par ici.
func _peut_ecrire(quoi: String) -> bool:
	if _traversee == "":
		return true
	_triches[quoi] = int(_triches.get(quoi, 0)) + 1
	_arreter_la_traversee("PILOTE", "écriture dans le jeu refusée : " + quoi)
	return false


## Sans aide : la vie la plus basse ; mort, la partie est perdue : les chiffres, et il s'arrête.
func _veiller_la_vie() -> void:
	if _joueur == null or not is_instance_valid(_joueur) or _joueur_commun == null:
		return
	var pv: int = _personnage().obtenir_pv()
	_pv_min = pv if _pv_min < 0 else mini(_pv_min, pv)
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat != null and not combat.est_vivant():
		if _traversee != "":
			_tomber("mort au combat%s" % ((" (" + _derniere_mort + ")") if _derniere_mort != "" else ""))
			return
		_noter("mort au combat, sans aide")
		_chaine = _chiffres(false)
		_noter(_chaine)
		_ecrire_la_table()
		print("=== fini ===")
		quit(_code_de_sortie)


func _chiffres(gagne: bool) -> String:
	var talents = _joueur_commun.get("talents")
	var points := "points %d gagnés, %d restants" % [talents.points_gagnes(), talents.points_restants()] if talents != null else "points ?"
	return "CHIFFRES : %s ; vie la plus basse %d sur %d ; durée %d s de jeu ; niveau %d ; %s ; arme « %s »" % [
		"GAGNÉ" if gagne else "PERDU", _pv_min, _personnage().obtenir_pv_max() if _personnage().has_method("obtenir_pv_max") else -1,
		roundi(_temps), _personnage().obtenir_niveau(), points, _personnage().equipement.obtenir("arme")]


## Sans aide : marcher à lui, l'engager d'un clic droit (le coup automatique part seul), 1 de
## temps en temps, tourné vers lui ; au plus 90 s.
func _combattre(cible_brut) -> bool:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _fini_sur_mort or not _heros_la():
		return false
	# Mal en point, il ne reprend pas un combat ordinaire : il se met à l'abri et se soigne d'abord
	# (045036, quête 1 : huit fuites de deux secondes, chaque fois reparti à 10 % de vie, mort).
	if _traversee != "" and _module_joue == "" and _part_de_vie() < VIE_POUR_COMBATTRE and not _abri_en_cours:
		await _se_mettre_a_l_abri(cible)
		return false
	_combats += 1
	if _combats <= 3 or _combats % 10 == 0 or _arme_notee != str(_personnage().equipement.obtenir("arme")):
		_arme_notee = str(_personnage().equipement.obtenir("arme"))
		_noter("combat n° %d contre %s : arme tenue « %s »" % [_combats, cible.name if is_instance_valid(cible) else "?", _arme_notee])
	if is_instance_valid(cible):
		_dernier_combat = {"ennemi": "%s%s (%s)" % [str(cible.get("id_pnj")) if cible.get("id_pnj") != null else cible.name,
			(", " + str(cible.get_meta("origine"))) if cible.has_meta("origine") else "", _arrondi(cible.global_position)],
			"vie": "%d %%" % roundi(_part_de_vie() * 100), "eveilles": _nombre_eveilles(15.0), "provisions": _provisions()}
	var id_c := cible.get_instance_id() if is_instance_valid(cible) else 0
	_combats_contre[id_c] = int(_combats_contre.get(id_c, 0)) + 1
	if int(_combats_contre[id_c]) > 10:
		_laisses[id_c] = true
		_tourne_en_rond("combat contre %s" % (cible.name if is_instance_valid(cible) else "?"),
			"dix combats contre lui sans qu'il meure : il le laisse")
		return false
	if _facon != null and _facon.has_method("combattre") and (_traversee == "" or _combat_de_la_facon):
		return await _facon.combattre(self, cible)  # la façon arc ou Tisseombre (essai-a-froid)
	if _traversee != "" and not _combat_ancien:
		await _combat_de_joueur(cible)
	else:
		var debut := _temps
		var portee := 12.0 if _est_a_distance() else 1.6
		while is_instance_valid(cible) and cible.est_vivant() and _temps - debut < 90.0:
			if _distance(cible) > portee:
				await _aller_vers(cible, portee * 0.8, 1.0, true)
				continue
			await _viser(cible)
			if _fini_sur_mort or not _heros_la() or not is_instance_valid(cible) or not cible.is_inside_tree():
				break
			await _clic(_camera.unproject_position(cible.global_position + Vector3(0.0, 1.0, 0.0)), MOUSE_BUTTON_RIGHT)
			var touche_sort := _touche_du_sort()
			if touche_sort != KEY_NONE:
				await _appuyer(touche_sort)
			await _attendre(0.8)
	var mort: bool = not is_instance_valid(cible) or not cible.est_vivant()
	if mort and _traversee != "":
		await _apres_le_combat()
	return mort


## Après un combat gagné : ce que portent les corps, ses points, à manger s'il en a besoin,
## sinon le repos.
func _apres_le_combat() -> void:
	if _heros_la():
		_dernier_combat_ou = _joueur.global_position
	await _ramasser_autour(20.0)
	if _ennemi_eveille(12.0) == null:
		await _placer_les_points()
		await _porter_le_meilleur()
	if await _manger_s_il_faut():
		return
	# Pas de repos là où il s'est battu, sauf s'il est bien bas : les gardiens d'un lieu (le
	# champ des épées) se relèvent 60 s après, s'il est encore à 21 m. Il se repose plus loin.
	if _part_de_vie() < 0.5:
		await _se_reposer()


## Un ennemi vivant, qui voit (pas un mannequin, pas un gardien contre son mur), à moins de « rayon ».
func _ennemi_eveille(rayon: float) -> Node3D:
	var e := _ennemi_proche(rayon)
	if e == null or float(e.get("distance_detection") if e.get("distance_detection") != null else 1.0) <= 0.0:
		return null
	return e


func _est_a_distance() -> bool:
	var arme := str(_personnage().equipement.obtenir("arme")).get_slice(":", 0)
	return arme.begins_with("arc") or arme.begins_with("arbalete")


## Posé à côté, tourné vers lui, W puis 1, soigné entre deux coups.
func _tuer(cible_brut) -> bool:
	if _passif:
		return false
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _fini_sur_mort or not _heros_la():
		return false
	if _traversee != "" and _module_joue == "" and is_instance_valid(cible) and _distance(cible) > TIR_M + 10.0:
		# Loin : par les chemins d'abord. Le combat va tout droit (045337 : 20 s contre le mur de la
		# forteresse, la cible à 67 m).
		await _aller_vers(cible, TIR_M, 20.0 + _distance(cible) / 5.0)
		cible = cible_brut if is_instance_valid(cible_brut) else null
		if cible == null or _fini_sur_mort or not _heros_la():
			return cible == null
		if _distance(cible) > TIR_M + 10.0:
			return false
	if _sans_aide or _facon != null:
		return await _combattre(cible)  # la façon se bat elle-même ; avec aides, la vie tenue
	_tricher("combat raccourci : posé à côté, soigné à chaque coup")
	for essai in 8:
		if not is_instance_valid(cible) or not cible.est_vivant():
			break
		await _teleporter(cible.global_position + Vector3(0.0, 0.0, 2.5).rotated(Vector3.UP, essai * TAU / 8.0))
		await _viser(cible)
		await _clic(_camera.unproject_position(cible.global_position + Vector3(0.0, 1.0, 0.0)), MOUSE_BUTTON_LEFT)  # le cibler
		for coup in 12:
			if not is_instance_valid(cible) or not cible.est_vivant():
				break
			await _viser(cible)
			await _aller_vers(cible, 1.4, 2.0)
			_soigner()
			await _appuyer(KEY_1)
			await _attendre(0.6)
	return not is_instance_valid(cible) or not cible.est_vivant()


## Une ligne au journal du pilote : heure de jeu, place du héros, ce qui arrive.
func _noter(texte: String) -> void:
	if _module_joue != "" and not texte.begins_with("toujours là"):
		_mot_du_module = texte.left(220)
	# Garde générale : la même ligne au même instant, trois fois, c'est une boucle ; dix fois, il
	# s'arrête (ARRÊT), plutôt que de tourner sans fin sans que le temps passe.
	if texte == _note_d_avant and _temps == _note_d_avant_a:
		_meme_note += 1
		if _meme_note == 3:
			_boucle_vue = true
		if _meme_note >= 10:
			if _meme_note == 10:
				_arreter_tout("PILOTE", "la même ligne dix fois sans que le temps passe : « %s »" % texte.left(160))
			return
	else:
		_note_d_avant = texte
		_note_d_avant_a = _temps
		_meme_note = 1
	_derniere_note_a = _temps
	_ecrire("pilote", texte)  # jamais dans le journal du jeu : l'histoire y lit ses traces


## Les morts de chaque étape : « 02_la_porte/vague » -> 11. L'étape est celle du début de l'image :
## la dernière mort la finit parfois avant que sa ligne soit écrite.
var _morts_par_etape := {}
var _etape_vue := ""


func _retenir_l_etape() -> void:
	var histoire := root.get_node_or_null("Histoire")
	if histoire != null and histoire.get("deroulement") != null:
		_etape_vue = histoire.deroulement.cle_de_l_etape()


## Les étapes de combat de cette quête et leurs morts, « os 3, vague 11 » ; celles sans aucun mort,
## alors qu'il en fallait, dans [param sans]. Un duel qui commence (étape DUEL) n'en demande pas.
func _combats_de(id_quete: String, sans: Array) -> String:
	var Recit = load("res://scripts/histoire/recit.gd")
	var dits: PackedStringArray = []
	for etape: Dictionary in Recit.quete(id_quete).get("etapes", []):
		var cle := "%s/%s" % [id_quete, etape.get("id", "")]
		var tues := int(_morts_par_etape.get(cle, 0))
		var combat: bool = str(etape["type"]) in ["battre", "tenir"] or etape.has("cible") \
				or str(etape.get("combat", "")).contains("abattus") \
				or str(etape.get("quand", "")).get_slice(":", 0) in ["garm_vaincu", "dragon_tue", "siege_tenu", "lieu_gagne"]
		if combat and str(etape.get("trace", "")).contains("DUEL"):
			combat = false
		if combat or tues > 0:
			dits.append("%s %d" % [etape.get("id", ""), tues])
		if combat and tues == 0:
			sans.append(str(etape.get("id", "")))
	return ", ".join(dits)


## Le jeu refuse ce que l'étape demande et fait attendre (la couronne du roi pendant une vague, quête 9) :
## la preuve le montre, avec sa durée, au lieu de le passer sous silence.
var _attente_du_jeu := ""
var _attente_du_jeu_a := 0.0


func _voir_si_le_jeu_fait_attendre(texte: String) -> void:
	if texte.contains("couronne : elle ne se prend pas"):
		_attente_du_jeu = texte.get_slice(" : ", 1) + ", " + texte.get_slice("elle ne se prend pas, ", 1)
		_attente_du_jeu_a = _temps
	elif _attente_du_jeu != "" and (texte.contains("couronne : elle se prend") or texte.contains("couronne : pris")):
		var immobile := _temps - maxf(_attente_du_jeu_a, _nouveau_a)
		if immobile > 5.0 and _cle_en_cours == "09_le_roi_sans_couronne/roi":
			_noter.call_deferred("ATTENTE DU JEU | %d s sans pouvoir prendre la couronne (%s) | étape %s" % [roundi(immobile), _attente_du_jeu, _cle_en_cours])
		_attente_du_jeu = ""


func _sur_ligne_notee(texte: String) -> void:
	if not texte.begins_with("[pilote]"):
		if texte.begins_with("[ennemi] mort : ") or texte.begins_with("[histoire] dit") or texte.begins_with("[histoire] étape"):
			_nouveau_a = _temps  # du neuf : un mort, une phrase, une étape
		if texte.begins_with("[ennemi] mort : ") and _etape_vue != "":
			_morts_par_etape[_etape_vue] = int(_morts_par_etape.get(_etape_vue, 0)) + 1
		_ecrire("jeu", texte)
		_derniere_ligne_jeu = texte.left(200)
		_voir_si_le_jeu_fait_attendre(texte)
		if texte.contains("laisse, sans hasard") or texte.contains("tout est pris"):
			_butin_dit.append(texte.left(170))
		if texte.begins_with("[chute]"):
			_chute_a = _temps
		if texte.contains("[degats_recus]") and _temps - _chute_a > 2.0:  # une chute n'est pas un coup
			_coup_recu_a = _temps
			_coups_recus += 1
		if texte.contains(" : annoncé") and texte.begins_with("[combat]"):
			_annonce_a = _temps  # ce que l'écran annonce : un joueur s'écarte, avec son retard
		if texte.contains("joueur touché") or texte.contains("touche le joueur") or texte.contains("capturé") or texte.begins_with("[chute]") \
				or texte.begins_with("[coup doré]"):
			_dernier_coup = "à %s, %s" % [_heure(_temps), texte.left(150)]
		if texte.contains("mort du joueur") or texte.contains("mort : retour au château") or texte.contains("le héros capturé") or texte.contains("[histoire] mort :"):
			_derniere_mort = texte.left(160)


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
	if _traversee != "" and _a_terre:
		_noter("à terre : « %s » laissé là, rien n'est fait" % quoi)  # 056093, m10 : mort en parlant, comptée comme une aide
		return
	_triches[quoi] = _triches.get(quoi, 0) + 1
	if _traversee != "":
		# Une aide qu'il faudrait : la traversée s'arrête là, et le dit.
		_arreter_la_traversee("PILOTE", "il lui faudrait une aide : " + quoi)


## Une porte de bois fermée à portée (porte_battante.gd : celle du château, refermée après la
## vague) : tourné vers elle, F, comme un joueur. Vrai s'il l'a ouverte.
func _ouvrir_une_porte_proche() -> bool:
	if _fini_sur_mort or not _heros_la():
		return false
	for n: Node in get_nodes_in_group("portes_du_chateau") + get_nodes_in_group("clic_droit"):
		if not (n is Node3D) or not n.is_inside_tree() or not (n.get("ouverte") is bool) or n.get("ouverte") or not n.has_method("a_portee"):
			continue
		if not n.a_portee():
			continue
		await _viser(n)
		await _appuyer(KEY_F)
		await _attendre(1.0)
		_noter("porte fermée %s à %.1f m : F, %s" % [n.get_path(), _distance(n), "ouverte" if n.get("ouverte") else "toujours fermée"])
		return bool(n.get("ouverte"))
	return false


## En chemin, ce qui s'est levé et le voit : il se bat, comme un joueur, avant de repartir
## (sans cela il marche en se faisant frapper dans le dos). Pas la cible elle-même.
var _passif := false   # le curieux se laisse tuer : il ne frappe ni ne se défend


func _se_defendre(cible_brut) -> void:
	if _passif:
		return
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _fini_sur_mort or not _heros_la():
		return
	for i in 6:
		# L'étape passée, il ne va plus chercher les combats : seulement ce qui est sur lui.
		# Un poste qui ne l'a pas vu se contourne (044201, mort à la halte contre deux postes) :
		# il se bat contre ce qui le poursuit, ou ce qui est sur lui (5 m), pas contre ce qui veille.
		var e: Node3D = _ennemi_a_ses_trousses(5.0) if _traversee != "" else _ennemi_eveille(5.0)
		if e == null and _traversee != "" and not _etape_changee():
			e = _ennemi_a_ses_trousses(14.0 if _est_a_distance() else 8.0)
		elif e == null and _traversee == "":
			e = _ennemi_eveille(5.0 if _etape_changee() else (14.0 if _est_a_distance() else 8.0))
		if e == null and _temps - _coup_recu_a < 3.0:
			# Frappé sans voir par qui (un tireur de loin) : celui qui l'attaque, à 40 m ; sinon le plus proche.
			e = _ennemi_a_ses_trousses(40.0)
			if e == null:
				e = _ennemi_proche(40.0)
			if e != null and (_tireurs_cherches < 5 or _tireurs_cherches % 20 == 0):
				_noter("touché sans cible : le tireur cherché, %s à %.0f m" % [e.name, _distance(e)])
			_tireurs_cherches += 1
		if e == null or e == cible or _fini_sur_mort:
			return
		if not e.has_method("est_vivant") or not e.est_vivant():
			return
		_noter("en chemin : %s le voit, à %.0f m : il se bat" % [e.name, _distance(e)])
		await _combattre(e)


## Un gros coup ou un bond annoncé : après le temps de réaction d'un joueur (0.25 s), un pas
## en arrière et de côté (S et Q tenus 0.6 s), puis il revient.
func _s_ecarter() -> void:
	if _fini_sur_mort or not _heros_la():
		return
	_annonce_a = -100.0
	await _attendre(0.25)
	_touche(KEY_S, true)
	_touche(KEY_Q, true)
	await _attendre(0.6)
	_touche(KEY_S, false)
	_touche(KEY_Q, false)
	_ecarts += 1
	if _ecarts <= 3 or _ecarts % 10 == 0:
		_noter("annoncé à l'écran : il s'écarte (%d fois)" % _ecarts)


## Comme un joueur entre deux combats : personne ne le voit à 25 m, la vie sous 85 % ; il
## reste là sans frapper (la vie remonte après 5 s hors combat, regeneration.gd) jusqu'à
## presque pleine, 120 s au plus, ou jusqu'à ce qu'un ennemi le voie.
func _se_reposer() -> void:
	if _fini_sur_mort or not _heros_la():
		return
	if _fini_sur_mort or _joueur_commun == null:
		return
	var p = _personnage()
	if not p.has_method("obtenir_pv_max") or p.obtenir_pv() >= p.obtenir_pv_max() * _vie_pour_partir():
		return
	if _temps - _coup_recu_a < 3.0:
		await _attendre(3.0)  # le dernier coup vient de tomber : il souffle, puis regarde
	if _ennemi_a_ses_trousses(25.0) != null or _temps - _coup_recu_a < 2.0:
		return
	# À moitié de vie, rester planté est trop long (5 points par seconde) : il mange (la
	# nourriture rend toute la vie en 20 s hors combat) ; sans rien à manger, il va en acheter.
	if p.obtenir_pv() < p.obtenir_pv_max() * 0.5 and not _aux_courses:
		if await _manger_s_il_faut():
			return
		if _vivres() == 0 and _joueur_commun.inventaire.pieces >= 100 and _marche_a_cote():
			_noter("repos : vie %d sur %d, rien à manger : il va en acheter" % [p.obtenir_pv(), p.obtenir_pv_max()])
			await _faire_les_courses(true)
			if await _manger_s_il_faut():
				return
	var avant: int = p.obtenir_pv()
	var depuis := _temps
	# Seul l'ennemi qui le poursuit ou le frappe le relève, pas celui qui garde son poste à côté.
	var au_plus := 90.0
	while p.obtenir_pv() < p.obtenir_pv_max() * minf(_vie_pour_partir() + 0.05, 0.95) and _temps - depuis < au_plus and not _fini_sur_mort:
		if _ennemi_a_ses_trousses(25.0) != null or _temps - _coup_recu_a < 2.0:
			break
		if not await _se_soigner_d_un_sort(0.75):
			await _attendre(1.0)
	_nouveau_a = _temps  # un repos voulu n'est pas tourner en rond
	_noter("repos : vie %d → %d sur %d, en %d s%s" % [avant, p.obtenir_pv(), p.obtenir_pv_max(), roundi(_temps - depuis),
		" (un ennemi le poursuit)" if _ennemi_a_ses_trousses(25.0) != null else ""])


## Avec Soin et Grand soin dans sa barre (60 % de la vie en deux secondes), il repart à 75 % ; sans, à
## 90 %. Chaque repos d'une minute et demie compte : Vorndrak vient au bout d'une heure de monde.
func _vie_pour_partir() -> float:
	var talents = _joueur_commun.get("talents") if _joueur_commun != null else null
	return 0.75 if talents != null and talents.rang("soin") > 0 and talents.rang("grand_soin") > 0 else 0.9


## Un marchand à moins de 60 m : à moitié de vie, il ne traverse pas la carte pour manger.
func _marche_a_cote() -> bool:
	var m := _marchands()
	return not m.is_empty() and _distance(m[0]) < 60.0


## Bloqué contre quelque chose (une porte fermée, un mur, un étal) : F s'il y a une porte,
## sinon le chemin des ennemis s'il passe ailleurs, sinon un saut et un pas de côté.
func _debloquer(cible_brut) -> void:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _fini_sur_mort or not _heros_la() or not is_instance_valid(cible):
		return
	if _traversee != "" and not _sur_la_rampe and _joueur.global_position.y > 6.0:
		# Dans une tour ou sur son sommet, où il est tombé en route (18, revenu des îles, 051168 : cinq minutes
		# contre le mur) : l'escalier. Le but proche peut être à sa hauteur : on descend vers le sol.
		var haut := _joueur.global_position.y
		await _descendre_de_la_tour(Vector3(cible.global_position.x, minf(cible.global_position.y, 0.5), cible.global_position.z))
		if _fini_sur_mort or not _heros_la() or haut - _joueur.global_position.y > 3.0:
			return
	_blocages += 1
	if _blocages <= 5 or _blocages % 20 == 0:
		_noter("bloqué en %s vers %s (%d fois) ; devant : %s" % [_arrondi(_joueur.global_position), _arrondi(cible.global_position),
			_blocages, _obstacle_vers(cible.global_position)])
	if await _ouvrir_une_porte_proche():
		return
	# Bloqué plusieurs fois au même endroit (Thibault au marché, le bord du quai de la gare) :
	# 3e fois il saute ; puis il recule de 3 m et prend la gauche, puis la droite, puis un détour
	# de 10 m ; ensuite il refait son chemin d'ici. Touches seulement.
	if _bloque_pos.distance_to(_joueur.global_position) < 2.0:
		_bloque_ici += 1
	else:
		_bloque_pos = _joueur.global_position
		_bloque_ici = 1
	if _bloque_ici >= 3:
		await _sortir_du_coin(cible)
		return
	var gene := _personnage_devant(cible.global_position)
	if gene != null:
		# Un personnage arrêté sur la ligne droite (043592 : Thibault, au marché) : la carte des
		# chemins ne le connaît pas. Un pas de côté en avançant, du côté où il n'est pas, puis
		# de l'autre si ça n'a rien donné.
		var vers := cible.global_position - _joueur.global_position
		var a_lui := gene.global_position - _joueur.global_position
		var il_est_a_droite := vers.cross(a_lui).y < 0.0
		var droite := not il_est_a_droite if _blocages % 4 < 2 else il_est_a_droite
		if _blocages <= 5 or _blocages % 20 == 0:
			_noter("%s est sur son chemin, à %.1f m : un pas de côté, à %s" % [gene.name, Vector2(a_lui.x, a_lui.z).length(), "droite" if droite else "gauche"])
		_touche(KEY_W, true)
		_touche(KEY_E if droite else KEY_Q, true)
		await _attendre(1.2)
		_touche(KEY_Q, false)
		_touche(KEY_E, false)
		await _attendre(0.6)
		_touche(KEY_W, false)
		return
	var pas := _prochain_pas(cible.global_position)
	if pas.distance_to(cible.global_position) > 1.0 and Vector2(pas.x - _joueur.global_position.x, pas.z - _joueur.global_position.z).length() > 1.0:
		var marque := Node3D.new()
		current_scene.add_child(marque)
		marque.global_position = pas
		await _aller_vers(marque, 0.8, 2.5, true)
		if is_instance_valid(marque):  # partie avec l'ancienne carte
			marque.queue_free()
		return
	_touche(KEY_Q if _blocages % 2 == 0 else KEY_E, true)
	await _appuyer(KEY_SPACE)
	await _attendre(0.5)
	_touche(KEY_Q, false)
	_touche(KEY_E, false)


## L'étape que le pilote joue n'est plus celle de l'histoire (finie pendant qu'il marchait).
func _etape_changee() -> bool:
	if _cle_en_cours == "" or not is_instance_valid(_histoire) or _histoire.get("deroulement") == null:
		return false
	return _histoire.deroulement.cle_de_l_etape() != _cle_en_cours


## À pied jusqu'à [param ou], par le chemin des ennemis (la traversée : jamais de déplacement direct).
func _marcher_vers(ou: Vector3, limite: float) -> bool:
	if _fini_sur_mort or not _heros_la():
		return false
	var marque := Node3D.new()
	current_scene.add_child(marque)
	marque.global_position = ou
	var depuis := _temps
	var avant := _joueur.global_position
	while _distance(marque) > 1.5 and _temps - depuis < limite and not _fini_sur_mort and not _etape_changee():
		await _se_defendre(null)
		marque.global_position = _prochain_pas(ou)
		await _aller_vers(marque, 1.0, 2.0, true)
		marque.global_position = ou
		if _joueur.global_position.distance_to(avant) < 1.0:
			await _ouvrir_une_porte_proche()
		avant = _joueur.global_position
	var arrive := _distance(marque) <= 1.5
	if is_instance_valid(marque):  # partie avec l'ancienne carte
		marque.queue_free()
	if not arrive:
		_noter("à pied vers %s : pas arrivé en %d s, héros en %s" % [_arrondi(ou), roundi(limite), _arrondi(_joueur.global_position)])
	return arrive


# --- La traversée ----------------------------------------------------------------------

## Une commande du jeu (/histoire N…) : comptée, et la ligne TRAVERSEE dit « avec commandes ».
func _commande(texte: String) -> String:
	_commandes += 1
	return Commandes.executer(texte)


## « TRAVERSEE | commit | façon | sans aide ou avec aide | numéro | réussie ou arrêtée | durée | morts | raison »,
## seule sur sa ligne, au journal et à la sortie.
func _ligne_traversee(id_q: String, reussie: bool, raison: String) -> void:
	if _facon_nom == "" or _traversee_ecrite.has(id_q):
		return
	_traversee_ecrite[id_q] = true
	if _facon_nom == "epee" and reussie and not _arme_de_melee():
		reussie = false
		raison = "verdict épée refusé : passée avec « %s », pas une arme de mêlée" % _personnage().equipement.obtenir("arme")
	if _facon_nom == "arbalete" and reussie and not str(_personnage().equipement.obtenir("arme")).begins_with("arbalete"):
		reussie = false
		raison = "verdict arbalète refusé : passée avec « %s »" % _personnage().equipement.obtenir("arme")
	var aides := 0
	for quoi in _triches:
		aides += int(_triches[quoi])
	var comment := "sans aide" if _commandes == 0 and aides == 0 else "avec commandes (%d commandes, %d aides)" % [_commandes, aides]
	if _reprise_de != "":
		comment += ", reprise de la quête %s (%s)" % [_quete_reprise, _reprise_de]
	if _erreurs_pilote > 0:
		raison = ("%s ; " % raison if raison != "" else "") + "%d erreur(s) du pilote, étapes reprises" % _erreurs_pilote
	raison = ("%s ; " % raison if raison != "" else "") + _consommation(id_q)
	var texte := "TRAVERSEE | %s | %s | %s | %s | %s | %d | %d | %s" % [_commit if _commit != "" else "?", _facon_nom,
		comment, id_q,
		"réussie" if reussie else "arrêtée", roundi(_temps - float(_debut_de_quete.get(id_q, _debut_quete))),
		int(_morts_de_quete.get(id_q, 0)), raison.replace("|", "/").replace("\n", " ")]
	print(texte)
	if _journal != null:
		_journal.store_line(texte)
		_journal.flush()


## Ce qu'il consomme pour tenir, quête par quête : au bout de la ligne TRAVERSEE.
var _consommes := {}   # identifiant de quête -> {quoi: combien}


func _consommer(quoi: String) -> void:
	var id_q := _id_de_quete_en_cours()
	var d: Dictionary = _consommes.get(id_q, {})
	d[quoi] = int(d.get(quoi, 0)) + 1
	_consommes[id_q] = d


func _consommation(id_q: String) -> String:
	var d: Dictionary = _consommes.get(id_q, {})
	return "soins %d, potions de vie %d, potions de mana %d, repas %d" % [int(d.get("soins", 0)), int(d.get("potions de vie", 0)),
		int(d.get("potions de mana", 0)), int(d.get("repas", 0))]


## La traversée s'arrête : la ligne, une image, la table, et il quitte.
func _arreter_la_traversee(genre: String, pourquoi: String) -> void:
	if _fini:
		return
	if _a_terre:
		_noter("à terre, pas un arrêt : %s : %s" % [genre, pourquoi])  # ce qu'il faisait a cassé avec sa mort
		return
	_fini = true
	var id_q := _id_de_quete_en_cours()
	_traversee_ecrite.erase(id_q)  # finie puis arrêtée juste après : l'arrêt s'écrit aussi
	_noter("TRAVERSÉE ARRÊTÉE : quête %s, étape %s : %s : %s" % [id_q, _cle_en_cours, genre, pourquoi])
	_ligne_d_arret(id_q, genre, pourquoi)
	_ligne_traversee(id_q, false, "%s : %s (étape %s)" % [genre, pourquoi, _cle_en_cours])
	if not _ligne_en_cours.is_empty() and not _ligne_en_cours in _lignes:
		_ligne_en_cours["bloque"] = "%s : %s" % [genre, pourquoi]
		_lignes.append(_ligne_en_cours)
	_chaine = "CHAÎNE : traversée %s sans aide, quêtes réussies : %s ; arrêtée à la quête %s (%s), étape %s : %s : %s" % [_traversee,
		", ".join(_ids_finis) if not _ids_finis.is_empty() else "aucune",
		id_q, _ligne_en_cours.get("titre", "?"), _cle_en_cours, genre, pourquoi]
	_noter(_chaine)
	if _images:
		_image.call_deferred("arret-%s" % id_q)
	_ecrire_la_table()
	print("=== fini ===")
	(func() -> void: quit(_code_de_sortie)).call_deferred()


## À la fin : le journal relu ; une aide trouvée, la réussite est refusée.
func _relire_le_journal() -> String:
	if _traversee == "" or _chemin_journal == "":
		return ""
	if _journal != null:
		_journal.flush()
	var vu: PackedStringArray = []
	var chemins := RegEx.create_from_string("res://\\S+")  # « /histoire » dans un nom de fichier n'est pas la commande (045625)
	for brute in FileAccess.get_file_as_string(_chemin_journal).split("\n"):
		if not brute.contains("pilote :"):
			continue
		var ligne := chemins.sub(brute, "", true)
		for mot in ["déplacement direct", "soigné", "vie remise", "dialogue ouvert directement", "/histoire", "planche :", "AIDE", "combat raccourci"]:
			if ligne.contains(mot) and not ligne.contains("TRAVERSÉE") and not ligne.contains("CHAÎNE"):
				vu.append(mot)
	if not _triches.is_empty():
		vu.append_array(PackedStringArray(_triches.keys()))
	return ", ".join(vu)


## Tourner vers [param vers] avec les touches du joueur : A (pivoter_gauche) ou D
## (pivoter_droite) tenue tant que l'écart dépasse 4°, lâchées sinon (camera_rig.gd tourne
## la caméra et le héros ensemble). Vrai quand il est dans l'axe. À appeler à chaque image.
func _orienter(vers: Vector3, au_cap := false) -> bool:
	if _pivot == null or not is_instance_valid(_pivot) or Vector2(vers.x, vers.z).length() < 0.05:
		_lacher_les_pivots()
		return true
	if _traversee != "" and bool(_voulues.get(KEY_W, false)):
		vers = _contourner_les_portails(vers)
	var ecart := angle_difference(_pivot.rotation.y, atan2(-vers.x, -vers.z))
	# En marche, c'est le cap du héros que W suit, pas la vue : elle peut en être décalée, et revient
	# d'elle-même derrière lui (045186 : il tournait sans fin sur le phare, à courir après elle).
	if _traversee != "" and (au_cap or bool(_voulues.get(KEY_W, false))) and _joueur.get("cap") != null:
		ecart = angle_difference(float(_joueur.get("cap")), atan2(vers.x, vers.z))
		if not au_cap:
			_retenir_l_avance(absf(ecart), Vector2(vers.x, vers.z).length())
	var gauche := ecart > 0.07
	var droite := ecart < -0.07
	if gauche != _pivot_gauche:
		_touche(KEY_A, gauche)
		_pivot_gauche = gauche
	if droite != _pivot_droite:
		_touche(KEY_D, droite)
		_pivot_droite = droite
	return not gauche and not droite


# --- Les portails vers un autre monde ---------------------------------------------------------
# On y entre en marchant dedans, sans rien confirmer. Un joueur les voit et les contourne
# (045036 : au niveau 3, revenu vers le départ, le pilote est entré dans celui du Sorcier, en
# (-8, 118), et y est mort). Lus dans le jeu : le lieu vivant « sorcier » (retour_du_sorcier.gd)
# les portes que Morvan laisse dans la cour après la quête 12 (portails_de_morvan.gd : 045168,
# entré dans le labyrinthe en allant au marché ; elles changent de place, relues quatre fois par
# seconde), et tous les passages ouverts (boss_final/ossature/passage.gd et ses héritiers). Le train et le
# navire demandent un geste : ils n'en sont pas.

const DEPLACEMENTS := [KEY_W, KEY_S, KEY_Q, KEY_E]
const PORTAIL_DETOUR_M := 3.5   # sa marge en marchant, au-delà du bord de ce qui l'emporte
const PORTAIL_GARDE_M := 1.7    # plus près, quoi qu'il fasse, il s'en écarte d'abord
const PORTAIL_ROULADE_M := 14.0 # pas de roulade ni de dash à moins
var _portes_de_morvan: Array = []
var _passages: Array = []       # les passages posés sur la carte (node_added)
var _voulues := {}              # touche de déplacement -> voulue tenue
var _garde_du_portail = null    # le portail dont il s'écarte en ce moment
var _portails_lus: Array = []
var _portails_lus_a := -1.0
var _portail_voulu = null       # celui qu'une étape en chemin demande de passer (Gnipa, quête 8)
var _ecarts_portail := 0


func _sur_noeud_ajoute(n: Node) -> void:
	if n is Node3D and n.has_signal(&"traverse") and "verrouille" in n and "ouvert" in n:
		_passages.append(n)
	elif n.has_method(&"ouvrir_ceux_qui_peuvent"):
		_portes_de_morvan.append(n)


## [nœud, demi-largeur de ce qui l'emporte] des portails qu'il ne doit pas traverser maintenant. Celui que l'étape
## demande (son repère est à moins de 10 m, ou un module joue) n'en est pas, sauf celui du
## Sorcier, qu'aucune étape ne demande ; dans un autre monde, le portail du retour non plus.
func _portails_a_eviter() -> Array:
	if absf(_temps - _portails_lus_a) < 0.25:
		return _portails_lus.filter(func(p: Array) -> bool: return is_instance_valid(p[0]) and p[0].is_inside_tree())
	_portails_lus_a = _temps
	_portails_lus = []
	for lieu: Node in get_nodes_in_group(&"lieux_vivants"):
		if lieu.get("_ouvert") == true and lieu.get("portail") is Node3D and lieu.has_method("dans_le_portail") and lieu.portail.is_inside_tree():
			_portails_lus.append([lieu.portail, float(lieu.portail.largeur) * 0.4])
	var ailleurs: Node = current_scene.get_node_or_null("PassageMonde") if current_scene != null else null
	var dans_un_monde: bool = ailleurs != null and str(ailleurs.get("nom")) != ""
	_portes_de_morvan = _portes_de_morvan.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	if _module_joue == "" and not dans_un_monde:
		for n: Node in _portes_de_morvan:
			for porte: Dictionary in n.get("portails"):
				if bool(porte.get("ouvert", false)) and is_instance_valid(porte.get("noeud")) and porte["noeud"].is_inside_tree():
					_portails_lus.append([porte["noeud"], float(porte["noeud"].largeur) * 0.4])
	_passages = _passages.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	if _module_joue != "" or dans_un_monde:
		return _portails_lus
	var but := _repere_du_but()
	if but != null and _histoire != null and is_instance_valid(_histoire) and _est_en_chemin(_histoire.deroulement.etape_en_cours()):
		but = null  # une chose en chemin (l'arche de Gnipa, quête 8) : un joueur pressé la laisse
	for n: Node3D in _passages:
		if n != _portail_voulu and n.is_inside_tree() and n.is_visible_in_tree() and bool(n.ouvert) and not bool(n.verrouille) \
				and (but == null or not but.is_inside_tree() or but.global_position.distance_to(n.global_position) > 10.0):
			_portails_lus.append([n, float(n.largeur) * 0.4])
	return _portails_lus


## Les lieux où quelqu'un attend qu'on le réveille (le roi du tumulus, le gardien des orages, la
## messe), hors de leur quête : [nœud, rayon, vrai]. Un joueur en fait le tour (045121 : revenu du
## navire par le tumulus, F devant un corps, la couronne en main, tué par le roi en 14 s).
const REPAIRES := {"tumulus": "09_", "orages": "07_", "eglise_noire": "06_"}
var _repaires_lus: Array = []
var _repaires_lus_a := -10.0


func _repaires_a_eviter() -> Array:
	if absf(_temps - _repaires_lus_a) < 2.0:
		return _repaires_lus.filter(func(p: Array) -> bool: return is_instance_valid(p[0]) and p[0].is_inside_tree())
	_repaires_lus_a = _temps
	_repaires_lus = []
	if _module_joue != "":
		return _repaires_lus
	for lieu: Node in get_nodes_in_group(&"lieux_vivants"):
		var id := str(lieu.get("id"))
		if REPAIRES.has(id) and not _cle_en_cours.begins_with(REPAIRES[id]) and lieu is Node3D and lieu.is_inside_tree():
			_repaires_lus.append([lieu, float(lieu.fiche.get("rayon_m", 20.0)), true])
	return _repaires_lus


func _dans_un_repaire(ou: Vector3) -> bool:
	return _repaires_a_eviter().any(func(p: Array) -> bool:
		return Vector2(ou.x - p[0].global_position.x, ou.z - p[0].global_position.z).length() < p[1] + 1.0)


## Du portail au héros, à plat.
func _a_plat_de(n: Node3D) -> Vector2:
	return Vector2(_joueur.global_position.x - n.global_position.x, _joueur.global_position.z - n.global_position.z)


var _cotes := {}      # portail ou repaire -> le côté par où il en fait le tour (1 ou -1)
var _cotes_a := {}


## [param vers], ou un détour si la ligne droite passe trop près d'un portail à éviter.
func _contourner_les_portails(vers: Vector3) -> Vector3:
	if not _heros_la() or _temps - _plan_suivi_a < 2.5:
		return vers  # il suit un chemin qui compte déjà les portails comme des murs
	var plat := Vector2(vers.x, vers.z)
	if plat.length() < 0.05:
		return vers
	var sens := plat.normalized()
	var bout := Vector2(_joueur.global_position.x, _joueur.global_position.z) + plat
	var portails := _portails_a_eviter() + _repaires_a_eviter()
	portails.sort_custom(func(a: Array, b: Array) -> bool: return _a_plat_de(a[0]).length() < _a_plat_de(b[0]).length())
	for p: Array in portails:
		if absf(p[0].global_position.y - _joueur.global_position.y) > 12.0:
			continue
		# Ce qu'il cherche est tout près du portail (un étal) : la marge se serre, sans y toucher.
		var du_but := bout.distance_to(Vector2(p[0].global_position.x, p[0].global_position.z))
		var marge: float = clampf(du_but - 0.3, p[1] + PORTAIL_GARDE_M + 0.3, p[1] + PORTAIL_DETOUR_M)
		if du_but < p[1] and p.size() > 2:
			continue  # un repaire où il a affaire
		var du_portail := _a_plat_de(p[0])
		var devant := -du_portail.dot(sens)  # dans combien de mètres il passerait au plus près
		if devant <= 0.0 or devant - marge > maxf(plat.length(), 6.0):
			continue
		var ecart := du_portail + sens * devant  # du portail au point le plus proche de la ligne
		if ecart.length() >= marge:
			continue
		# Du côté où il passe déjà, et le même jusqu'au bout : sinon il hésite entre les deux.
		var travers := Vector2(-sens.y, sens.x)
		var id: int = p[0].get_instance_id()
		var signe := 1.0 if ecart.dot(travers) >= 0.0 else -1.0
		if _temps - float(_cotes_a.get(id, -100.0)) < 6.0:
			signe = float(_cotes.get(id, signe))
		_cotes[id] = signe
		_cotes_a[id] = _temps
		var pas := travers * signe * (marge + 2.0) - du_portail
		if du_portail.length() < marge - 0.5:
			# Déjà dedans : il en sort d'abord, tout droit (045404 : il poussait contre la butte du
			# tumulus, au retour du navire).
			pas = (du_portail.normalized() if du_portail.length() > 0.5 else -sens) * 6.0
		return Vector3(pas.x, vers.y, pas.y)
	return vers


# Dans la cour, quatre portes de Morvan entre les tours : le détour au jugé le poussait contre la tour
# de guet, à 3 m de l'une d'elles, et l'y tenait (045880, cinq minutes en (70, 7)). Là, un vrai chemin :
# une grille d'un mètre (AStarGrid2D), le décor touché par une forme à sa taille, les portails en murs.
const COUR := Rect2(51.0, -39.0, 78.0, 78.0)
var _plan_suivi_a := -100.0
var _grille: AStarGrid2D = null
var _murs_lus_a := -100.0
var _murs: Array[Vector2i] = []


## Un portail à éviter est-il en travers de la ligne droite vers [param vers], tous deux dans la cour ?
func _portail_entre(vers: Vector3) -> bool:
	if _traversee == "" or not _heros_la():
		return false
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var la := Vector2(vers.x, vers.z)
	if not COUR.has_point(ici) or not COUR.has_point(la):
		return false
	for p: Array in _portails_a_eviter():
		var centre := Vector2(p[0].global_position.x, p[0].global_position.z)
		if COUR.has_point(centre) and Geometry2D.get_closest_point_to_segment(centre, ici, la).distance_to(centre) < p[1] + PORTAIL_DETOUR_M \
				and la.distance_to(centre) > p[1] + PORTAIL_GARDE_M:
			return true
	return false


## Il est dans la cour et va dehors (d'Aldric au lac, il la traverse) : là où son chemin en sort, pour
## passer entre les portes de Morvan jusque-là (047057 : fini au pont des sabres). Sinon [param vers].
func _sortie_de_la_cour(vers: Vector3) -> Vector3:
	if _traversee == "" or not _heros_la() or COUR.has_point(Vector2(vers.x, vers.z)) or _portails_a_eviter().is_empty() \
			or not COUR.has_point(Vector2(_joueur.global_position.x, _joueur.global_position.z)):
		return vers
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name != "NavigationEnnemis" or not nav.has_method("chemin"):
			continue
		var avant := _joueur.global_position
		for point: Vector3 in nav.chemin(_joueur.global_position, vers):
			if not COUR.has_point(Vector2(point.x, point.z)):
				var bord := avant
				for i in 40:  # le bord de la cour, sur ce bout de chemin
					var la := avant.lerp(point, i / 40.0)
					if not COUR.has_point(Vector2(la.x, la.z)):
						break
					bord = la
				return bord if Vector2(bord.x - _joueur.global_position.x, bord.z - _joueur.global_position.z).length() > 3.0 else vers
			avant = point
	return vers


# Les cases où il ne tient pas debout. Les passants n'en sont pas : ils bougent.
func _lire_les_murs() -> void:
	_murs_lus_a = _temps
	_murs.clear()
	var espace := _joueur.get_world_3d().direct_space_state
	var forme := CapsuleShape3D.new()
	forme.radius = 0.45
	forme.height = 1.4
	var essai := PhysicsShapeQueryParameters3D.new()
	essai.shape = forme
	for x in range(int(COUR.position.x), int(COUR.end.x)):
		for z in range(int(COUR.position.y), int(COUR.end.y)):
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, _joueur.global_position.y + 1.8, z), Vector3(x, -2.0, z), _joueur.collision_mask, [_joueur.get_rid()]))
			if sol.is_empty() or absf(sol["position"].y - _joueur.global_position.y) > 1.3:
				_murs.append(Vector2i(x, z))
				continue
			essai.transform = Transform3D(Basis(), sol["position"] + Vector3.UP * 1.05)
			essai.collision_mask = _joueur.collision_mask
			for choc: Dictionary in espace.intersect_shape(essai, 6):
				if not choc["collider"] is CharacterBody3D and not choc["collider"] is RigidBody3D:
					_murs.append(Vector2i(x, z))
					break


## Le prochain point d'un chemin de la cour qui passe entre les portails ; INF s'il n'y en a pas.
func _pas_entre_les_portails(vers: Vector3) -> Vector3:
	if _temps - _murs_lus_a > 30.0:
		_lire_les_murs()
	_grille = AStarGrid2D.new()
	_grille.region = Rect2i(COUR)
	_grille.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grille.update()
	for m in _murs:
		_grille.set_point_solid(m)
	for p: Array in _portails_a_eviter():
		var centre := Vector2(p[0].global_position.x, p[0].global_position.z)
		var large := ceili(p[1] + PORTAIL_DETOUR_M)
		for dx in range(-large, large + 1):
			for dz in range(-large, large + 1):
				var c := Vector2i(centre.round()) + Vector2i(dx, dz)
				if _grille.is_in_boundsv(c):
					var loin := Vector2(c).distance_to(centre)
					if loin < p[1] + PORTAIL_GARDE_M + 0.4:
						_grille.set_point_solid(c)
					elif loin < p[1] + PORTAIL_DETOUR_M:
						_grille.set_point_weight_scale(c, 4.0)  # il préfère passer au large
	var ici := _case_libre(_joueur.global_position)
	var la := _case_libre(vers)
	if ici.x < 0 or la.x < 0:
		return Vector3.INF
	var route := _grille.get_id_path(ici, la)
	if route.is_empty():
		return Vector3.INF
	# La case la plus loin qu'il voit en ligne droite, à 8 m au plus ; jamais à moins de 2 m : il s'y
	# croirait déjà et ne bougerait pas (045920, quarante secondes sur place).
	var heros := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var pas := la
	var assez := false
	for c in route:
		var loin := Vector2(c).distance_to(heros)
		if assez and (loin > 8.0 or not _droit_devant(ici, c)):
			break
		pas = c
		assez = assez or loin >= 2.0
	if not assez:
		return Vector3.INF  # il y est presque : tout droit
	return Vector3(pas.x, _joueur.global_position.y, pas.y)


func _case_libre(ou: Vector3) -> Vector2i:
	var centre := Vector2i(roundi(ou.x), roundi(ou.z))
	var mieux := Vector2i(-1, -1)
	var loin := INF
	for dx in range(-5, 6):
		for dz in range(-5, 6):
			var c := centre + Vector2i(dx, dz)
			var d := Vector2(c).distance_to(Vector2(ou.x, ou.z))
			if _grille.is_in_boundsv(c) and not _grille.is_point_solid(c) and d < loin:
				loin = d
				mieux = c
	return mieux


func _droit_devant(de: Vector2i, a: Vector2i) -> bool:
	var pas := maxi(1, ceili(Vector2(de).distance_to(Vector2(a)) * 2.0))
	for i in pas + 1:
		var c := Vector2i(Vector2(de).lerp(Vector2(a), float(i) / pas).round())
		if _grille.is_point_solid(c) or (_grille.get_point_weight_scale(c) > 1.0 and _grille.get_point_weight_scale(de) <= 1.0):
			return false
	return true


## À chaque image : trop près d'un portail, quoi qu'il fasse (combat, fuite, esquive), les
## touches de déplacement sont prises pour s'en écarter, puis rendues comme il les voulait.
func _garder_des_portails() -> void:
	if _traversee == "":
		return
	if not _heros_la() or _fini or _a_terre:
		_garde_du_portail = null
		_avance_retenue = false
		return
	if _avance_retenue and _temps - _retenue_a > 1.6:
		_avance_retenue = false  # plus personne ne l'oriente : W redevient ce qu'il voulait
		if _garde_du_portail == null:
			_envoyer_la_touche(KEY_W, bool(_voulues.get(KEY_W, false)))
	if _garde_du_portail == null:
		for p: Array in _portails_a_eviter():
			if _a_plat_de(p[0]).length() < p[1] + PORTAIL_GARDE_M and absf(p[0].global_position.y - _joueur.global_position.y) < 12.0:
				_garde_du_portail = p[0]
				_ecarts_portail += 1
				if _ecarts_portail <= 5 or _ecarts_portail % 20 == 0:
					_noter("portail à %.1f m, en %s : l'étape ne le demande pas, il s'en écarte (%d fois)" % [_a_plat_de(p[0]).length(),
						_arrondi(p[0].global_position), _ecarts_portail])
				break
		if _garde_du_portail == null:
			return
	var encore := false
	for p: Array in _portails_a_eviter():
		if p[0] == _garde_du_portail and _a_plat_de(p[0]).length() < p[1] + PORTAIL_GARDE_M + 1.5:
			encore = true
	if not encore:
		_garde_du_portail = null
		for k: Key in DEPLACEMENTS:
			_envoyer_la_touche(k, bool(_voulues.get(k, false)))
		return
	var dehors := _a_plat_de(_garde_du_portail).normalized()
	var cap := float(_joueur.get("cap"))
	var avant := dehors.dot(Vector2(sin(cap), cos(cap)))
	var droite := dehors.dot(Vector2(-cos(cap), sin(cap)))
	_envoyer_la_touche(KEY_W, avant > 0.38)
	_envoyer_la_touche(KEY_S, avant < -0.38)
	_envoyer_la_touche(KEY_E, droite > 0.38)
	_envoyer_la_touche(KEY_Q, droite < -0.38)


var _au_retour := false


## Dans un autre monde alors que ce qu'il cherche est sur la carte : comme un joueur, il va au
## portail du retour (passage_monde.gd, « portail ») et rentre.
func _rentrer_du_monde() -> void:
	var passage: Node = current_scene.get_node_or_null("PassageMonde") if current_scene != null else null
	if passage == null or str(passage.get("nom")) == "" or not passage.get("portail") is Node3D:
		return
	_au_retour = true
	var nom := str(passage.nom)
	var depuis := _temps
	_noter("dans « %s » sans que l'étape le demande : il va au portail du retour, à %.0f m" % [nom, _distance(passage.portail)])
	while _temps - depuis < 90.0 and not _fini_sur_mort and _heros_la() and str(passage.nom) != "" and is_instance_valid(passage.portail):
		await _aller_vers(passage.portail, 0.2, 10.0, true)
		await _attendre(0.2)
	await _attendre(1.0)
	_noter("%s « %s », en %d s, héros en %s" % ["rentré de" if str(passage.nom) == "" else "PAS rentré de", nom, roundi(_temps - depuis),
		_arrondi(_joueur.global_position) if _heros_la() else "?"])
	_au_retour = false


func _portail_a_moins_de(rayon: float) -> bool:
	return _heros_la() and _portails_a_eviter().any(func(p: Array) -> bool: return _a_plat_de(p[0]).length() < rayon)


## À 10 m/s, la vue tourne trop lentement (2,5 rad/s) pour un point à moins de 4 m : W tenu, il en
## fait le tour sans jamais l'atteindre (045337 : 50 s autour d'un coffre du château). Un joueur lâche
## W, se tourne, repart. Pas quand il fuit : il tourne en courant.
var _avance_retenue := false
var _retenue_a := 0.0
var _tourner_en_courant := false


func _retenir_l_avance(ecart: float, loin: float) -> void:
	if _garde_du_portail != null:
		return
	if not _avance_retenue and ecart > 0.9 and loin < 9.0 and not _tourner_en_courant:
		_avance_retenue = true
		_retenue_a = _temps
		_envoyer_la_touche(KEY_W, false)
	elif _avance_retenue and (ecart < 0.35 or _tourner_en_courant):
		_avance_retenue = false
		_envoyer_la_touche(KEY_W, true)


func _lacher_les_pivots() -> void:
	if _pivot_gauche:
		_touche(KEY_A, false)
		_pivot_gauche = false
	if _pivot_droite:
		_touche(KEY_D, false)
		_pivot_droite = false


## Le sol sous ce point, ou le point lui-même.
func _au_sol(ou: Vector3) -> Vector3:
	# Le plus bas de ce qu'on touche en descendant : pas le dôme ni un toit (198 m de haut, sinon).
	var espace := _joueur.get_world_3d().direct_space_state
	var haut := 200.0
	var trouve := ou
	for essai in 12:
		var rayon := PhysicsRayQueryParameters3D.create(Vector3(ou.x, haut, ou.z), Vector3(ou.x, -50.0, ou.z))
		rayon.exclude = [_joueur.get_rid()]
		var touche := espace.intersect_ray(rayon)
		if touche.is_empty():
			break
		trouve = touche["position"]
		haut = trouve.y - 0.3
	# Un sol surélevé (l'arène, 1 m) : à la hauteur de ce qu'il rejoint, pas dessous.
	var pres := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 2.5, ou + Vector3.DOWN * 2.5)
	pres.exclude = [_joueur.get_rid()]
	var dessus := espace.intersect_ray(pres)
	if not dessus.is_empty() and dessus["position"].y > trouve.y and dessus["normal"].y > 0.7:
		trouve = dessus["position"]
	return trouve


func _teleporter(ou: Vector3) -> void:
	if _voir_si_mort():
		return
	if _traversee != "":
		await _marcher_vers(ou, 240.0)
		return
	if not _peut_ecrire("héros déplacé directement"):
		return
	_joueur.global_position = ou + Vector3(0.0, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	await _attendre(0.3)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60):
		await physics_frame
		if _a_terre:
			return  # mort : ce qu'il attendait ne compte plus, la boucle de l'histoire le relève
		if _sans_aide and i % 15 == 0:
			_veiller_la_vie()
		if i % 15 == 0:
			_voir_si_mort()
		if i % 6 == 0:
			_tenir_la_vie()
	_temps += secondes


## Le héros mort sans que le pilote l'ait voulu (pris par le navire, tué) : la carte se
## rouvre et la partie repart au début. La chaîne s'arrête là, la mort dite, sans erreur.
func _voir_si_mort() -> bool:
	if _fini_sur_mort:
		return true
	var encore_la: bool = _joueur != null and is_instance_valid(_joueur) and _joueur.is_inside_tree()
	if encore_la and _traversee != "" and not _mort_en_cours and not _a_terre and _derniere_mort != "" and _personnage().obtenir_pv() <= 0:
		encore_la = false  # mort, la carte ne se rouvrira peut-être pas : il se relève au château
	if _mort_en_cours or encore_la:
		return false
	if _derniere_mort == "":
		return false
	if _traversee != "":
		_tomber("mort : " + _derniere_mort)
		return true
	_fini_sur_mort = true
	var numero := int(_ligne_en_cours.get("numero", 0))
	var quoi := "mort du héros à l'étape %s : %s" % [_cle_en_cours, _derniere_mort]
	if not _ligne_en_cours.is_empty() and not _ligne_en_cours in _lignes:
		_ligne_en_cours["bloque"] = quoi
		_ligne_en_cours["duree"] = ""
		_lignes.append(_ligne_en_cours)
	var suite: int = _quetes_finies.max() if not _quetes_finies.is_empty() else 0
	_chaine = "CHAÎNE : quêtes %d à %d sur 18%s, bloque à quête %d (%s), %s ; la carte se rouvre, partie repartie au début ; à trancher : jeu ou pilote" % [
		_quetes_finies.min() if not _quetes_finies.is_empty() else 1, suite, (" (depuis %s)" % _origine) if _origine != "" else "",
		numero, _ligne_en_cours.get("titre", "?"), quoi]
	_noter(_chaine)
	_ecrire_la_table()
	print("=== fini ===")
	quit(_code_de_sortie)
	return true


func _distance(cible_brut) -> float:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if _voir_si_mort() or not is_instance_valid(cible) or not cible.is_inside_tree() or cible.is_queued_for_deletion() or not _heros_la():
		return INF
	var vers := cible.global_position - _joueur.global_position
	return Vector2(vers.x, vers.z).length()


func _heure(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


# --- La table ---------------------------------------------------------------------

func _etat(ligne: Dictionary) -> String:
	if ligne["bloque"] == "absente du catalogue":
		return "absente"
	if ligne["bloque"] == "" and str(ligne.get("pas_essaye", "")) != "":
		return "pas essayé"
	if ligne["bloque"] != "":
		return "BLOQUÉE"
	if ligne["finie"] != "" and str(ligne.get("a_revoir", "")) != "":
		return "finie, phrase à revoir"
	return "finie" if ligne["finie"] != "" else "pas finie"


func _ecrire_la_table() -> void:
	_ecrire_le_tableau()
	var t: PackedStringArray = []
	t.append("# Alpha : un joueur automatique joue l'histoire")
	t.append("")
	t.append("Partie neuve sur la carte d'essai, %s, accéléré %d fois (outils/pilote_alpha.gd). Durées en secondes de jeu." % [
		Time.get_datetime_string_from_system(false, true), _acc])
	t.append("")
	t.append("**%s**" % _chaine)
	t.append("")
	t.append("Partie : %s." % ("vieille (niveau 60, anciennes quêtes rendues)" if _vieille else "neuve"))
	t.append("")
	t.append("| N° | Quête | Id | État | Commencée | Finie | Durée | Ce qui a bloqué | Écran | Minimap | Où | Erreurs | Niveau | Équipement | Notes |")
	t.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for l: Dictionary in _lignes:
		t.append("| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %d | %s | %s |" % [l["numero"], l["titre"], l["id"], _etat(l),
			l["commencee"], l["finie"], l["duree"], str(l["bloque"]).replace("|", "/"), l.get("ecran", ""), l.get("minimap", ""), l.get("ou", ""),
			l["erreurs"], l["niveau"], l["equipement"], " ; ".join(PackedStringArray(l["notes"])).replace("|", "/")])
	var finies := _lignes.filter(func(l: Dictionary) -> bool: return _etat(l).begins_with("finie")).size()
	var absentes := _lignes.filter(func(l: Dictionary) -> bool: return _etat(l) == "absente").size()
	t.append("")
	t.append("**%d quêtes finies, %d bloquées, %d absentes, sur %d.**" % [finies, _lignes.size() - finies - absentes, absentes, _lignes.size()])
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
	if _chaine != "":
		print(texte)


# --- Ce que le héros possède : ses points, ses potions, sa nourriture, sa barre ------------------

## Les branches où la façon met ses points : la façon épée, le tronc commun et le guerrier ;
## jamais celle du Tisseombre. D'abord un talent qui apprend un sort.
func _branches_voulues() -> Array:
	match _facon_nom:
		"epee": return ["tous", "guerrier"]
		"arc", "arbalete": return ["tous", "elfe"]
	return ["tous", "guerrier", "elfe", "mage"]


var _clics_rates := {}
var _cases_absentes := {}  # les talents dont la case n'est pas à l'écran : il en prend un autre


## Ce qu'un bon joueur à l'arbalète prend d'abord, toutes branches confondues : de quoi se soigner
## (Soin, puis Grand soin ; Soif de sang rend de la vie à chaque mort), de quoi tenir l'ennemi loin
## (Roulade, Clouante), puis des règles qui servent tout le temps. Ensuite, ce qui reste de l'arc.
## Avant, seul l'onglet déjà ouvert était lu : 9 points sur 16 dormaient au niveau 49 (044795).
const TALENTS_D_ABORD := {"arbalete": ["soin", "grand_soin", "roulade", "soif_de_sang", "tir_puissant", "clouante", "duel",
	"carquois_vivant", "souplesse", "econome", "elan", "fleche_explosive", "souffle_explosif"]}


func _talent_a_prendre(talents) -> String:
	for id: String in TALENTS_D_ABORD.get(_facon_nom, []):
		if _cases_absentes.has(id) or talents.rang(id) > 0 or talents.talent(id).is_empty() or talents.refus(id) != "" \
				or talents.has_method("pris_a_la_place") and str(talents.pris_a_la_place(id)) != "" \
				or talents.has_method("est_pret") and not talents.est_pret(talents.talent(id)):
			continue
		return id
	var choix := ""
	for t in talents.talents():
		var id := str(t.get("id", ""))
		if not str(t.get("branche", "")) in _branches_voulues() or talents.refus(id) != "" or _cases_absentes.has(id):
			continue
		# panneau_talents.gd, _mettre : un talent déjà pris, cliqué, est REPRIS (le point rendu) ;
		# un choix qui en remplace un autre ne coûte rien et défait le premier. Ni l'un ni l'autre.
		if talents.rang(id) > 0 or (talents.has_method("pris_a_la_place") and str(talents.pris_a_la_place(id)) != "") \
				or (talents.has_method("est_pret") and not talents.est_pret(t)):
			continue
		if choix == "" or t.has("debloque") and not talents.talent(choix).has("debloque"):
			choix = id
	return choix


func _hud() -> Node:
	if not is_instance_valid(_scene):
		return null  # la carte change (la gorge s'ouvre)
	for n: Node in _scene.find_children("*", "", true, false):
		if n.get("grille_objets") != null:
			return n
	return null


## Comme un joueur qui voit « point à placer » : N, un clic sur la case, N.
var _points_au_depart := false


func _placer_les_points(au_depart := false) -> void:
	if _joueur_commun == null or _voir_si_mort() or _traversee != "" and _sans_pause() and not au_depart:
		return
	var talents = _joueur_commun.get("talents")
	if talents == null:
		return
	# Un sort appris sans case ne sert à rien : contre le Griffon, sans Flèche explosive, le chrono finit
	# une fois sur deux (047096 perdu, 047133 gagné à dix-neuf secondes près).
	var sans_case: bool = _traversee != "" and talents.rang("fleche_explosive") > 0 \
			and not "fleche_explosive" in _personnage().sorts.obtenir_barre()
	# Dès la 15, l'Éventail à la place de la Roulade : les examens du Ver (16) se rataient de peu
	# (047758, 047760). Pas avant : la Roulade sert contre Cethiel (13).
	var eventail: bool = _traversee != "" and _cle_en_cours.get_slice("_", 0) in ["15", "16"] and talents.rang("tir_en_eventail") > 0 \
			and not "tir_en_eventail" in _personnage().sorts.obtenir_barre()
	sans_case = sans_case or eventail
	if not sans_case and (talents.points_restants() <= 0 or _talent_a_prendre(talents) == ""):
		return
	if _temps - _coup_recu_a < 6.0 or _ennemi_a_ses_trousses(30.0) != null or _pres_d_un_lieu_engage():
		return  # jamais la fenêtre des talents tant qu'on le touche ou qu'on le poursuit
	var hud := _hud()
	var panneau: Control = hud.get("panneau_talents") if hud != null else null
	if panneau == null:
		return
	await _appuyer(KEY_N)
	await _attendre(0.3)
	for garde in 16:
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
			_noter("points : la case de « %s » n'est pas à l'écran : un autre" % choix)
			_cases_absentes[choix] = true
			continue
		var avant: int = talents.points_mis()
		await _clic(case_.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		await _attendre(0.2)
		if talents.points_mis() == avant and talents.rang(choix) == 0:
			# Un clic perdu (la page finissait de s'ouvrir) n'est pas un refus : quatre essais avant d'y
			# renoncer (045337, traite 3 : le Soin perdu pour toute l'histoire au premier clic).
			_clics_rates[choix] = int(_clics_rates.get(choix, 0)) + 1
			_noter("points : clic sur « %s » sans effet (%s), %d fois : %s" % [choix, talents.refus(choix), _clics_rates[choix],
				"il réessaie" if int(_clics_rates[choix]) < 4 else "un autre"])
			if int(_clics_rates[choix]) >= 4:
				_cases_absentes[choix] = true
			await _attendre(0.4)
			continue
		_noter("point placé : %s (%d restants)" % [choix, talents.points_restants()])
	await _mettre_dans_la_barre(panneau, "soin", ["boule_de_feu", "tir_en_eventail", "fleche_explosive"])
	await _mettre_dans_la_barre(panneau, "fleche_explosive", ["boule_de_feu", "tir_en_eventail"])
	if eventail:
		await _mettre_dans_la_barre(panneau, "tir_en_eventail", ["roulade", "boule_de_feu"])
	if panneau.visible:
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
	var hud := _hud()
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
		_noter("barre : « %s » appris, pas de case à lui donner (barre : %s)" % [sort, ", ".join(PackedStringArray(ids))])
		return
	await _defiler_jusqu_a(case_)  # plus bas dans la liste, le clic tombait à côté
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
				var milieu := (n as Control).get_global_rect().get_center()
				for decale: Vector2 in [Vector2(1.0, 1.0), Vector2.ZERO]:
					_souris(milieu + decale)
					await _attendre(0.2)
		for e: InputEvent in InputMap.action_get_events("sort_%d" % (k + 1)):
			if e is InputEventKey:
				await _appuyer((e as InputEventKey).physical_keycode)
				break
		await _attendre(0.3)
	var apres: Dictionary = hud.emplacements_sorts[k].sort_actuel if hud.emplacements_sorts[k].sort_actuel is Dictionary else {}
	_noter("barre : « %s » à la place de « %s », case %d : %s" % [sort, ids[k], k + 1, "fait" if str(apres.get("id", "")) == sort else "RATÉ"])


## Le sort de soin de sa barre, comme un joueur : immobile le temps de l'incantation. Vrai s'il l'a lancé.
var _soins := 0


func _se_soigner_d_un_sort(sous := 0.6) -> bool:
	if _joueur_commun == null or not _heros_la() or _part_de_vie() >= sous:
		return false
	var k := _touche_d_effet("soin")
	if k == KEY_NONE:
		return false
	var p = _personnage()
	var sort: Dictionary = Catalogue.obtenir_capacite("soin")
	if p.has_method("obtenir_mana") and p.obtenir_mana() < int(sort.get("cout_mana", 0)):
		return false
	_tenir_seulement([])
	_touche(KEY_W, false)
	var avant: int = p.obtenir_pv()
	var depuis := _temps
	await _attendre(0.1)
	await _appuyer(k)
	while _temps - depuis < 3.0 and not _fini_sur_mort and _heros_la() and p.obtenir_pv() < avant + p.obtenir_pv_max() * 0.1:
		if _temps - depuis > 0.4 and float(_joueur.get_node("CombatJoueur").recharge_restante("soin")) <= 0.0 and _temps - depuis > 2.5:
			break
		await _attendre(0.1)
	_soins += 1
	_consommer("soins")
	if _soins <= 5 or _soins % 10 == 0:
		_noter("soin (%d) : vie %d → %d sur %d, en %.1f s" % [_soins, avant, p.obtenir_pv() if _heros_la() else 0, p.obtenir_pv_max(), _temps - depuis])
	return true


## B, clic droit sur la première case du sac qui va (potion de vie, ou à manger), B.
## Rend la clé prise, "" s'il n'a rien.
func _prendre_dans_le_sac(potion: bool) -> String:
	var hud := _hud()
	if hud == null or _voir_si_mort():
		return ""
	var grille: Control = hud.grille_objets
	var trouve: Control = null
	for c: Node in grille.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle == "" or not c is Control:
			continue
		var id := cle.get_slice(":", 0)
		var bulle := str((c as Control).tooltip_text).to_lower()
		if potion and id.ends_with("potion_vie") and bulle.contains("boire") \
				or not potion and (bulle.contains("manger") or id in ["pain", "viande_sechee", "fromage", "poisson_fume", "pomme"]):
			trouve = c
			break
	if trouve == null:
		return ""
	var prise := str(trouve.get("cle"))
	await _appuyer(KEY_B)
	await _attendre(0.25)
	if not is_instance_valid(trouve):
		# Le sac ouvert refait ses cases (045121, partie 9) : la même, retrouvée par sa clé.
		trouve = null
		for c: Node in grille.get_children():
			if c is Control and str(c.get("cle")) == prise:
				trouve = c
		if trouve == null:
			await _appuyer(KEY_B)
			return ""
	await _clic(trouve.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _attendre(0.15)
	await _appuyer(KEY_B)
	return prise


var _potions_bues := 0
var _boire_a := -100.0


## Sous 35 % de vie en plein combat : une potion de vie du sac, s'il en a (une toutes les 10 s).
func _boire_s_il_faut(seuil := 0.35) -> void:
	var p = _personnage()
	if _joueur_commun == null or not p.has_method("obtenir_pv_max") or p.obtenir_pv() > p.obtenir_pv_max() * seuil \
			or _temps - _boire_a < 10.0:
		return
	_boire_a = _temps
	var avant: int = p.obtenir_pv()
	var prise := await _prendre_dans_le_sac(true)
	if prise != "":
		_potions_bues += 1
		_consommer("potions de vie")
		_noter("bu %s : vie %d → %d sur %d (%d potions bues)" % [prise, avant, p.obtenir_pv(), p.obtenir_pv_max(), _potions_bues])


## Hors combat, sous 60 % : manger ce que le sac a, puis rester là le temps du repas.
## Un lieu encore engagé à côté (l'église noire, quête 6 : l'ombre d'un Veillé porte à 18 m, dehors aussi) : ni
## fenêtre, ni repas ; il s'éloigne d'abord (051586, mort devant la porte, sa fenêtre puis son sac ouverts).
func _pres_d_un_lieu_engage() -> bool:
	if _traversee == "" or not _heros_la():
		return false
	return get_nodes_in_group(&"lieux_vivants").any(func(lieu: Node) -> bool:
		return lieu is Node3D and lieu.is_inside_tree() and lieu.get("engage") == true \
			and Vector2(lieu.global_position.x - _joueur.global_position.x, lieu.global_position.z - _joueur.global_position.z).length() \
				< (float(lieu.fiche.get("rayon_m", 20.0)) if lieu.get("fiche") is Dictionary else 20.0) + 25.0)


func _manger_s_il_faut() -> bool:
	var p = _personnage()
	if _joueur_commun == null or not p.has_method("obtenir_pv_max") or p.obtenir_pv() >= p.obtenir_pv_max() * 0.75 \
			or _ennemi_a_ses_trousses(20.0) != null or _temps - _coup_recu_a < 3.0 or _pres_d_un_lieu_engage():
		return false
	var avant: int = p.obtenir_pv()
	var prise := await _prendre_dans_le_sac(false)
	if prise == "":
		return false
	_consommer("repas")
	var depuis := _temps
	while _temps - depuis < 22.0 and not _fini_sur_mort and p.obtenir_pv() < p.obtenir_pv_max() * 0.98 and _ennemi_eveille(12.0) == null \
			and _coup_recu_a < depuis:
		await _attendre(1.0)
	_noter("mangé %s : vie %d → %d sur %d" % [prise, avant, p.obtenir_pv(), p.obtenir_pv_max()])
	return true


## La touche du premier sort prêt de la barre (1 à 4) ; KEY_1 si la barre ne se lit pas.
func _touche_du_sort() -> Key:
	var hud := _hud()
	var combat: Node = _joueur.get_node_or_null("CombatJoueur") if _joueur != null else null
	if hud == null or hud.get("emplacements_sorts") == null or combat == null:
		return KEY_1
	if combat.has_method("en_action") and combat.en_action():
		return KEY_NONE
	var i := 0
	var bouge: bool = DEPLACEMENTS.any(func(t: Key) -> bool: return bool(_voulues.get(t, false)))
	for e in hud.emplacements_sorts:
		if i >= 9:
			break
		var id := str(e.sort_actuel.get("id", "")) if e.sort_actuel is Dictionary else ""
		# Gardés pour les annonces, et le soin pour quand il en a besoin ; une incantation ne part
		# pas en marchant.
		var garde := id != "" and (_effet_du_sort(id, e.sort_actuel) in ["dash", "blocage", "soin"] or bouge and _s_incante(id))
		if id != "" and not garde and (not combat.has_method("recharge_restante") or float(combat.recharge_restante(id)) <= 0.0):
			return (KEY_1 + i) as Key
		i += 1
	return KEY_NONE


# --- Mourir et se relever (traversée) --------------------------------------------------------

const MORTS_DE_SUITE_MAX := 10
var _raisons_de_mort: PackedStringArray = []
var _arret_de_traversee := {}      # {numero, raison} : la quête où la traversée s'est arrêtée


## Le héros est mort : ce qu'il faisait s'arrête (_fini_sur_mort), la mort est comptée ; la
## boucle de l'histoire le relève (_se_relever) et relit la quête en cours.
func _tomber(raison: String) -> void:
	if _a_terre or _fini:
		return
	_a_terre = true
	_lacher_tout()
	_morts_traversee += 1
	var id_q := _id_de_quete_en_cours()
	_morts_de_quete[id_q] = int(_morts_de_quete.get(id_q, 0)) + 1
	_morts_de_suite = _morts_de_suite + 1 if _cle_en_cours == _derniere_mort_a else 1
	_derniere_mort_a = _cle_en_cours
	_raisons_de_mort.append("%s à %d s" % [raison.left(90), roundi(_temps)])
	_noter("MORT n° %d | quête %s, étape %s | %d s dans la quête | %d de suite à cette étape | arme « %s » | %s" % [
		_morts_traversee, id_q, _cle_en_cours, roundi(_temps - float(_debut_de_quete.get(id_q, _debut_quete))),
		_morts_de_suite, str(_personnage().equipement.obtenir("arme")) if _joueur_commun != null else "?", raison])
	var c := _dernier_combat
	raison += " ; dernier gros coup : " + _dernier_coup
	var texte := "MORT | %s | %s, %s | dernier combat : %s | vie au début du combat %s, %s ennemi(s) éveillé(s) à 15 m, %s provision(s) au sac | %s" % [
		_essai_n if _essai_n != "" else _commit, id_q, _cle_en_cours.get_slice("/", 1), c.get("ennemi", "?"),
		c.get("vie", "?"), c.get("eveilles", "?"), c.get("provisions", "?"), raison.replace("|", "/")]
	print(texte)
	if _journal != null:
		_journal.store_line(texte)
		_journal.flush()
	if _images:
		_image.call_deferred("mort-%02d-%s" % [_morts_traversee, id_q])


func _lacher_tout() -> void:
	_touche(KEY_SHIFT, false)
	for k in [KEY_W, KEY_S, KEY_Q, KEY_E]:
		_touche(k, false)
	_lacher_les_pivots()


## Comme un joueur après sa mort : l'écran noir passe (ou il clique « Recommencer »), la
## carte rouverte, il reprend ses armes au sac et ses points. Dix morts de suite à la même
## étape : la traversée s'arrête, avec les chiffres.
func _se_relever() -> void:
	var ancienne := _scene
	var depuis := _temps
	var clique := false
	for i in 60 * 600:
		await process_frame
		var fin := root.find_child("EcranFin", true, false)
		if fin != null and not clique:
			var bouton := fin.find_child("Recommencer", true, false) as Control
			if bouton != null and bouton.is_visible_in_tree():
				await _attendre_sans_veiller(1.0)  # le temps de lire l'écran
				_noter("écran de fin : il clique « Recommencer »")
				await _clic(bouton.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
				clique = true
		if (not is_instance_valid(ancienne) or current_scene != ancienne) and current_scene != null \
				and current_scene.is_node_ready() and current_scene.has_node("Player") and get_first_node_in_group("ecran_mort") == null:
			break
		if current_scene == ancienne and is_instance_valid(_joueur) and _joueur.is_inside_tree() and _temps - depuis > 2.0 \
				and _personnage().obtenir_pv() > 0 and get_first_node_in_group("ecran_mort") == null:
			_noter("relevé sur la même carte, sans la rouvrir")
			break
	await _attendre_la_carte()
	var retour := _scene.get_node_or_null("Player/RetourAuSpawn")
	for i in 240:
		if retour == null or not is_instance_valid(retour) or not retour.has_method("en_cours") or not retour.en_cours():
			break
		await _attendre_sans_veiller(0.5)
	_histoire = root.get_node_or_null("Histoire")
	_releve_a = _temps
	_a_terre = false
	_reprendre = false
	_derniere_mort = ""
	_module = null
	_module_de = ""
	if _personnage().equipement.obtenir("arme") == "":
		await _s_equiper_du_sac()
	if _facon != null and _facon.has_method("preparer"):
		await _facon.preparer(self)
	await _placer_les_points()
	var en_cours: Dictionary = _histoire.deroulement.quete_en_cours() if is_instance_valid(_histoire) else {}
	print("RELEVÉ | %d morts en tout | %s, étape %s" % [_morts_traversee, str(en_cours.get("id", "aucune quête")), _histoire.deroulement.cle_de_l_etape() if not en_cours.is_empty() else "-"])
	_noter("relevé en %d s, en %s : niveau %d, arme « %s », quête en cours %s, étape %s" % [roundi(_temps - depuis),
		_arrondi(_joueur.global_position), _personnage().obtenir_niveau(), _personnage().equipement.obtenir("arme"),
		str(en_cours.get("numero", "aucune")), _histoire.deroulement.cle_de_l_etape() if not en_cours.is_empty() else "-"])
	if _curieux != null:
		await _curieux.au_reveil()
	if _morts_de_suite >= MORTS_DE_SUITE_MAX:
		_arreter_la_traversee("DIFFICULTÉ", "%d morts de suite à l'étape %s, %d morts en tout, %d s de jeu ; les dernières : %s" % [
			_morts_de_suite, _derniere_mort_a, _morts_traversee, roundi(_temps),
			" ; ".join(_raisons_de_mort.slice(maxi(_raisons_de_mort.size() - 3, 0)))])


## Attendre sans relire la vie : pendant qu'il se relève, il n'y a pas de héros à veiller.
func _attendre_sans_veiller(secondes: float) -> void:
	for i in ceili(secondes * 60):
		await physics_frame


## « ARRÊT | quête, étape | JEU ou PILOTE | preuve (ligne du journal, position) | qui répare »
func _ligne_d_arret(id_q: String, genre: String, pourquoi: String) -> void:
	_arret_de_traversee = {"id": id_q, "raison": "%s : %s" % [genre, pourquoi]}
	var jeu := genre == "PANNE"
	var qui := "l'intégrateur 1" if jeu else "alpha-pilote"
	if not jeu and _module != null and (_module_joue != "" or pourquoi.contains("pilote_combats/")):
		qui = "le pilote des combats de %s (%s)" % [_module_de, _module.get_script().resource_path]
	var ou := _arrondi(_joueur.global_position) if is_instance_valid(_joueur) and _joueur.is_inside_tree() else "?"
	var texte := "ARRÊT | quête %s, étape %s | %s | %s ; en %s ; dernière ligne du jeu : %s | %s" % [id_q, _cle_en_cours,
		"JEU" if jeu else "PILOTE", pourquoi.replace("|", "/"), ou, _derniere_ligne_jeu.replace("|", "/"), qui]
	print(texte)
	if _journal != null:
		_journal.store_line(texte)
		_journal.flush()


## « TABLEAU | quête | façon | passée seule, bloquée par quoi, ou pas atteinte | version | temps | morts »,
## une ligne par quête de l'histoire, à la fin du passage.
var _tableau_ecrit := false


func _ecrire_le_tableau() -> void:
	if _tableau_ecrit or _traversee == "":
		return
	_tableau_ecrit = true
	var Recit = load("res://scripts/histoire/recit.gd")
	for fiche: Dictionary in Recit.quetes():
		_ligne_tableau(fiche)
	if _journal != null:
		_journal.flush()


## La ligne TABLEAU d'une quête : à la fin du passage, et dès qu'elle est réussie.
func _ligne_tableau(fiche: Dictionary) -> void:
	var aides := 0
	for quoi in _triches:
		aides += int(_triches[quoi])
	var seule := _commandes == 0 and aides == 0
	var n := str(fiche["id"])
	var etat := "pas atteinte"
	if n in _faites_avant:
		etat = "faite avant la reprise (%s)" % _reprise_de
	elif n in _ids_finis:
		etat = "passée seule" if seule else "passée avec commandes (%d commandes, %d aides)" % [_commandes, aides]
		if _reprise_de != "" and seule:
			etat = "passée seule, reprise de la quête %s (%s)" % [_quete_reprise, _reprise_de]
		# La mort fait tout perdre (le héros repart niveau 1, quête 1) : une quête passée avant
		# une mort ne compte plus ; passée après une mort, ce n'est pas d'une traite.
		var m := int(_morts_a_la_fin_de.get(n, 0))
		if _morts_traversee > m:
			etat += ", puis perdue à la mort n° %d : ne compte plus" % (m + 1)
		elif m > 0:
			etat += ", après %d mort(s) : pas d'une traite" % m
	elif str(_arret_de_traversee.get("id", "")) == n:
		etat = "bloquée par " + str(_arret_de_traversee["raison"]).replace("|", "/").left(220)
	var temps := roundi(_temps - float(_debut_de_quete[n])) if _debut_de_quete.has(n) and not n in _ids_finis \
		else int(_durees_de_quete.get(n, 0))
	var texte := "TABLEAU | %s | %s | %s | %s | %s | %d" % [n, _facon_nom, etat, _commit if _commit != "" else "?",
		("%d s" % temps) if _debut_de_quete.has(n) else "-", int(_morts_de_quete.get(n, 0))]
	print(texte)
	if _journal != null:
		_journal.store_line(texte)
		_journal.flush()


var _durees_de_quete := {}         # identifiant de quête -> durée de la quête réussie, en s
var _ids_finis: PackedStringArray = []  # les quêtes réussies, par identifiant
var _dernier_combat := {}          # au début du dernier combat : l'ennemi, la vie, les éveillés, les provisions
var _essai_n := ""                 # essai=<numéro> : le numéro de l'essai, pour les lignes MORT
var _morts_a_la_fin_de := {}       # identifiant de quête -> morts de la traversée quand elle a fini


## La quête en cours, par son identifiant (« 01_trois_tas_d_os ») : jamais par son numéro.
func _id_de_quete_en_cours() -> String:
	if is_instance_valid(_histoire) and _histoire.get("deroulement") != null and not _histoire.deroulement.quete_en_cours().is_empty():
		return str(_histoire.deroulement.quete_en_cours().get("id", ""))
	return str(_ligne_en_cours.get("id", "")).trim_prefix("histoire_")


# --- Les modules de combats des quêtes (outils/pilote_combats/<quête>.gd) -------------------

const MODULE_MAX_S := 900.0
const MODULE_LOIN_M := 40.0   # plus loin que ça de son lieu, le module y est mené d'abord


func _module_pour(id_quete: String) -> Object:
	if _module_de != id_quete:
		_module_de = id_quete
		_module = null
		var chemin := "res://outils/pilote_combats/%s.gd" % id_quete
		if ResourceLoader.exists(chemin):
			_module = load(chemin).new()
			if _curieux != null and "a_l_oeil" in _module:
				_module.a_l_oeil = true  # le labyrinthe sans lire son plan, comme un joueur
			_noter("module de combats chargé : %s" % chemin)
	return _module


## Là, ni repos, ni courses, ni talents : la 14 commence sous Vorndrak, resté au lac ; la 16 et la 17
## se jouent au-dessus du vide, en plein combat.
func _sans_pause() -> bool:
	return _cle_en_cours.get_slice("_", 0) in ["14", "16", "17"]


## Le module de la quête dit que l'étape n'attend pas (sa fonction « presse ») : ni coffre, ni
## repas, ni repos, ni marche d'approche avant elle (le pont du navire, quête 5).
func _module_presse(etape: Dictionary, cle: String) -> bool:
	var module := _module_pour(cle.get_slice("/", 0))
	return module != null and module.has_method("presse") and bool(module.presse(etape))


## Le module prend l'étape si debut() rend vrai : image() à chaque image tant qu'elle rend
## vrai, que l'étape dure et que le héros vit ; puis fin(). Rend "" si aucun module ne la prend.
var _rendus_aussitot := 0
var _mot_du_module := ""   # la dernière ligne qu'un module a notée : la raison d'un arrêt, s'il rend la main
var _module_joue := ""   # l'étape que le module joue en ce moment ("" : c'est le pilote)


## Quête 12 : jusque devant la bonne porte de Morvan, entre les autres (la grille de la cour). Le module y
## allait depuis la forge et se prenait dans celle de Garlon, à 4 m du chemin (048224, 048909). Partie
## rouverte : le jeu ne repose ses portes qu'une fois le héros à moins de 30 m de la cour ; il y va d'abord.
func _rien_entre(de: Vector3, a: Vector3) -> bool:
	var espace := _joueur.get_world_3d().direct_space_state
	for cote: float in [-0.5, 0.0, 0.5]:
		var travers := (a - de).cross(Vector3.UP).normalized() * cote
		var requete := PhysicsRayQueryParameters3D.create(Vector3(de.x, 0.6, de.z) + travers, Vector3(a.x, 0.6, a.z) + travers)
		requete.exclude = [_joueur.get_rid()]
		if not espace.intersect_ray(requete).is_empty():
			return false
	return true


func _devant_la_porte_de(monde: String, cour: Vector3) -> void:
	var balise := Node3D.new()
	_scene.add_child(balise)
	var devant := Vector3.INF
	for essai in 3:
		for n: Variant in _portes_de_morvan:
			if not is_instance_valid(n):
				continue
			for porte: Dictionary in n.get("portails"):
				if str(porte["fiche"].get("monde", "")) == monde and is_instance_valid(porte["noeud"]) and porte["noeud"].is_inside_tree():
					devant = porte["noeud"].to_global(Vector3(0.0, 0.0, 4.6))
					if _pas_entre_les_portails(devant) == Vector3.INF and _pas_entre_les_portails(porte["noeud"].to_global(Vector3(0.0, 0.0, -4.6))) != Vector3.INF:
						devant = porte["noeud"].to_global(Vector3(0.0, 0.0, -4.6))
					# Une porte peut s'ouvrir contre un étal (054017 : cinq minutes à pousser l'étal des potions) :
					# il se met du côté d'où rien ne la bouche.
					var autre: Vector3 = porte["noeud"].global_position * 2.0 - devant
					autre.y = devant.y
					if not _rien_entre(devant, porte["noeud"].global_position) and _rien_entre(autre, porte["noeud"].global_position):
						_noter("la porte de « %s » est bouchée de ce côté : il fait le tour, %s" % [monde, _arrondi(autre)])
						devant = autre
		if devant != Vector3.INF or cour == Vector3.INF:
			break
		if _joueur.global_position.distance_to(cour) > 12.0:
			_noter("pas encore de porte vers « %s » : il va dans la cour, %s" % [monde, _arrondi(cour)])
			balise.global_position = _au_sol(cour)
			await _aller_vers(balise, 6.0, 60.0)
		await _attendre(2.0)  # elles reviennent en une seconde
		if _fini_sur_mort or not _heros_la() or not is_instance_valid(balise):
			break
	if devant != Vector3.INF and _heros_la() and is_instance_valid(balise):
		var depuis := _temps
		while _temps - depuis < 60.0 and _heros_la() and not _fini_sur_mort and not _dans_un_monde() \
				and Vector2(devant.x - _joueur.global_position.x, devant.z - _joueur.global_position.z).length() > 1.2:
			var pas := _pas_entre_les_portails(devant)
			balise.global_position = pas if pas != Vector3.INF else devant
			await _aller_vers(balise, 0.9, 2.0, true)
			if not is_instance_valid(balise):
				break
		_noter("devant la porte vers « %s », %s, en %d s : héros en %s" % [monde, _arrondi(devant), roundi(_temps - depuis), _arrondi(_joueur.global_position) if _heros_la() else "ailleurs"])
	if is_instance_valid(balise):  # partie avec l'ancienne carte
		balise.queue_free()


func _jouer_le_module(der, etape: Dictionary, cle: String) -> String:
	var module := _module_pour(cle.get_slice("/", 0))
	if module == null or not module.has_method("debut"):
		return ""
	# Un module qui commence loin de son lieu : le pilote commun l'y mène d'abord, par la carte
	# des chemins (_aller_vers), pour tous les modules ; 120 s au plus, puis le module joue.
	var but := _but_de_l_etape(etape)
	# Les modules des quêtes 12, 13, 16 et 17 y vont eux-mêmes, ou y sont déjà (arène, pont, labyrinthe,
	# gorge) : le « lieu » de la fiche est sur une autre carte que le héros.
	# Sauf « cour » (12) : il rentre du nord, et la porte de guerre, c'est le pilote commun qui la connaît.
	# Aucune marche d'approche non plus dans un combat en cours (les dragons de la 13 et de la 14, la
	# dalle de la 16 et de la 17, à 900 m au-dessus de la carte : 047264, six secondes tout droit, et
	# le vide), ni depuis un autre monde (sauf la 8 : le portail du retour, puis l'arche d'à côté).
	var y_va_seul: bool = _sur_la_dalle() or cle.get_slice("_", 0) in ["16", "17"] or _dans_un_monde() and not cle.begins_with("08_") \
			or cle.get_slice("_", 0) in ["13", "14"] and get_first_node_in_group("duel_dragons") != null \
			or cle != "12_le_visiteur/cour" and cle.get_slice("_", 0) in ["12", "13"] and module.has_method("sait") and bool(module.sait(cle))
	if _traversee != "" and not y_va_seul and but != Vector3.INF and _heros_la() and not _fini_sur_mort and not _module_presse(etape, cle) \
			and Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length() > MODULE_LOIN_M:
		var d0 := Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length()
		_noter("module %s, étape %s : son lieu est à %.0f m ; il y va par les chemins" % [cle.get_slice("/", 0), cle, d0])
		var balise := Node3D.new()
		_scene.add_child(balise)
		balise.global_position = _au_sol(but)
		await _aller_vers(balise, 6.0, 120.0)
		if is_instance_valid(balise):
			if is_instance_valid(balise):  # partie avec l'ancienne carte
				balise.queue_free()
		if _fini_sur_mort or der.cle_de_l_etape() != cle:
			return "étape %s : passée en chemin" % cle if not _fini_sur_mort else ""
	if cle.begins_with("05_") and _part_de_vie() < 0.5:
		await _se_soigner_d_un_sort(0.5)  # monté à bord avec 77 de vie sur 6000, mort au premier coup (049229)
		if _fini_sur_mort or der.cle_de_l_etape() != cle:
			return "étape %s : passée en chemin" % cle if not _fini_sur_mort else ""
	if _traversee != "" and cle.begins_with("12_") and etape.has("monde") and not _dans_un_monde():
		await _devant_la_porte_de(str(etape["monde"]), but)
		if _fini_sur_mort or der.cle_de_l_etape() != cle:
			return "étape %s : passée en chemin" % cle if not _fini_sur_mort else ""
	_module_joue = cle
	_mot_du_module = ""
	var pris: bool = bool(await module.debut(self, etape))
	if not pris:
		_module_joue = ""
		return ""
	var t0 := _temps
	var images := 0
	while not _fini_sur_mort and der.cle_de_l_etape() == cle and _temps - t0 < (2700.0 if cle.begins_with("17_") else MODULE_MAX_S):  # à la 17 refaite, tout le combat final
		if module.has_method("peut_attendre") and module.peut_attendre() and _dragons_sur_la_carte():
			# Il n'y a qu'à attendre (le navire) et les dragons viennent : à l'abri, puis il reprend.
			await module.fin(self, etape)
			_module_joue = ""
			await _s_abriter_des_dragons()
			if _fini_sur_mort or der.cle_de_l_etape() != cle:
				break
			_module_joue = cle
			t0 = _temps
			if not bool(await module.debut(self, etape)):
				break
		if cle.begins_with("18_") and _dans_un_monde():
			# En allant au mur des noms, une porte de Morvan de la cour l'a pris (052718) : il rentre, et reprend.
			await module.fin(self, etape)
			print("PORTE PRISE PAR ERREUR | %s | il rentre" % cle)
			await _attendre(1.0)
			await _rentrer_du_monde()
			if _fini_sur_mort or not bool(await module.debut(self, etape)):
				break
			t0 = _temps
		if _curieux != null and _curieux.veut_mourir(cle):
			await module.fin(self, etape)
			await _curieux.se_laisser_tuer(cle)
			break
		if module.has_method("image") and not bool(module.image(self, etape)):
			break
		images += 1
		await physics_frame
		if images % 15 == 0:
			if _sans_aide:
				_veiller_la_vie()
			_voir_si_mort()
	if module.has_method("fin"):
		await module.fin(self, etape)
	_module_joue = ""
	_lacher_tout()
	_veiller_la_vie()  # mort pendant le module (emporté par le navire) : c'est une mort, pas une étape ratée
	_voir_si_mort()
	if images < 3 and not _fini_sur_mort and der.cle_de_l_etape() == cle and _rendus_aussitot < 5:
		# Il rend la main aussitôt : la traite ne s'arrête pas pour ça, il réessaie, et le dit.
		_rendus_aussitot += 1
		_noter("module %s, étape %s : rend la main en %d image(s), sans dire pourquoi ; il réessaie dans 3 s (%d sur 5)" % [_module_de, cle, images, _rendus_aussitot])
		await _attendre(3.0)
		return await _jouer_le_module(der, etape, cle)
	_rendus_aussitot = 0
	return "module %s : %d s, %d images, étape %s" % [_module_de, roundi(_temps - t0), images,
		"passée" if der.cle_de_l_etape() != cle else "pas passée ; il a dit : « %s »" % _mot_du_module]


# --- Ramasser, fuir ---------------------------------------------------------------------------

var _fouilles := {}  # instance -> fois où il a appuyé F devant


## Un ennemi qui le poursuit ou le frappe (état POURSUITE, ATTAQUE ou TOUCHE), à moins de [param rayon].
func _ennemi_a_ses_trousses(rayon: float) -> Node3D:
	if not _heros_la():
		return null
	var proche: Node3D = null
	var d_min := rayon
	for e: Node in get_nodes_in_group("ennemis"):
		if not e is Node3D or not (e as Node3D).is_inside_tree() or not e.has_method("est_vivant") or not e.est_vivant() or _mannequin(e):
			continue
		var etat = e.get("etat")
		if etat == null or not int(etat) in [1, 2, 3]:  # ennemi.gd, Etat : POURSUITE, ATTAQUE, TOUCHE
			continue
		var d := _joueur.global_position.distance_to((e as Node3D).global_position)
		if d < d_min:
			d_min = d
			proche = e
	return proche


## Les portions posées sur la carte (scripts/nourriture/provisions.gd) à moins de [param rayon] : un
## joueur les voit et les ramasse, F devant. Pas celles qu'un ennemi garde (15 m), une fois chacune.
func _ramasser_les_portions(rayon: float) -> void:
	for n: Node in root.find_children("Portion_*", "StaticBody3D", true, false):
		if _fini_sur_mort or not _heros_la() or _ennemi_a_ses_trousses(25.0) != null:
			return
		if not is_instance_valid(n) or not "posee" in n or not (n as Node3D).is_inside_tree() or _fouilles.has(n.get_instance_id()) \
				or _distance(n) > rayon or _plus_proche_vivant((n as Node3D).global_position) < 15.0:
			continue
		_fouilles[n.get_instance_id()] = 1
		var nom := String(n.name)
		var avant := _vivres()
		await _aller_vers(n, 1.5, 15.0)
		if is_instance_valid(n) and n.a_portee():
			await _appuyer(KEY_F)
			await _attendre(0.4)
			if is_instance_valid(n) and _vivres() == avant:
				# F a servi à autre chose de proche (une torche) : un clic droit sur la portion.
				await _viser(n)
				await _clic(_camera.unproject_position((n as Node3D).global_position + Vector3.UP * 0.25), MOUSE_BUTTON_RIGHT)
				await _attendre(0.4)
		_noter("%s : %s, %d à manger dans le sac" % [nom, "ramassée" if _vivres() > avant else "pas ramassée", _vivres()])


## Comme un joueur après un combat : il va aux corps (et aux coffres) qui portent encore
## quelque chose, à moins de [param rayon], et appuie F devant. Personne d'éveillé autour.
func _ramasser_autour(rayon: float, coffres_seuls := false) -> void:
	var d_ici := _joueur.global_position if _heros_la() else Vector3.ZERO
	for garde in 8:
		if _fini_sur_mort or not _heros_la() or _ennemi_eveille(15.0) != null:
			return
		var proche: Node3D = null
		var d_min := rayon
		var groupes := get_nodes_in_group("coffres") if coffres_seuls else get_nodes_in_group("ennemis") + get_nodes_in_group("coffres")
		for e: Node in groupes:
			if not e is Node3D or not (e as Node3D).is_inside_tree() or not e.has_method("est_vivant") or e.est_vivant():
				continue
			var b = e.get("butin")
			if not b is Dictionary or (b as Dictionary).is_empty() or int(_fouilles.get(e.get_instance_id(), 0)) >= 4:
				continue
			if absf((e as Node3D).global_position.y - _joueur.global_position.y) > 3.0 or _dans_un_repaire((e as Node3D).global_position):
				continue
			# Compté d'où il est parti, pas de coffre en coffre : 045337, le troisième l'a mené au fond
			# de la forteresse ; et pas derrière un mur (un long détour à pied).
			if (e as Node3D).global_position.distance_to(d_ici) > rayon or coffres_seuls and not _on_y_va_a_pied((e as Node3D).global_position):
				continue
			var d := _joueur.global_position.distance_to((e as Node3D).global_position)
			if d < d_min:
				d_min = d
				proche = e
		if proche == null:
			return
		var id := proche.get_instance_id()
		_fouilles[id] = int(_fouilles.get(id, 0)) + 1
		if d_min > 1.4:
			await _aller_vers(proche, 1.2, maxf(8.0, d_min / 2.0), true)
		if _fini_sur_mort or not _heros_la():
			return
		var pieces_avant: int = _joueur_commun.inventaire.pieces if _joueur_commun != null else 0
		await _appuyer(KEY_F)
		await _attendre(0.3)
		if not is_instance_valid(proche):  # fouillé, il est parti avec sa carte (059897) : il ne reste rien à lire sur lui
			continue
		if int(_fouilles[id]) == 1 or proche.is_in_group("coffres"):
			_noter("F devant %s, à %.1f m : bourse %d → %d" % [proche.name, _distance(proche), pieces_avant,
				_joueur_commun.inventaire.pieces if _joueur_commun != null else 0])


## Sous 25 % sans potion : comme un joueur, il fuit, dos à l'ennemi, W tenu, au plus 12 s ou
## jusqu'à ce que personne ne le poursuive à 20 m ; puis il se repose. Vrai s'il a fui.
var _fuites := 0


func _fuir_s_il_faut(cible_brut) -> bool:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	var p = _personnage()
	if _fini_sur_mort or not _heros_la() or not p.has_method("obtenir_pv_max") or p.obtenir_pv() > p.obtenir_pv_max() * 0.35:
		return false
	if _temps - _boire_a < 1.0:
		return false  # il vient de boire
	_fuites += 1
	var avant: int = p.obtenir_pv()
	var depuis := _temps
	_tourner_en_courant = true
	_touche(KEY_W, true)
	while _temps - depuis < 12.0 and not _fini_sur_mort and _heros_la():
		var poursuivant := _ennemi_a_ses_trousses(20.0)
		if poursuivant == null and _temps - depuis > 2.0:
			break
		var de := poursuivant if poursuivant != null else cible
		var vers_sur := _sur_ou - _joueur.global_position
		var fuite := _joueur.global_position - de.global_position if de != null and is_instance_valid(de) else Vector3.ZERO
		if _sur_ou.x != INF and Vector2(vers_sur.x, vers_sur.z).length() > 3.0 and Vector2(vers_sur.x, vers_sur.z).length() < 80.0 \
				and _danger_vers(vers_sur, [de]) == null:
			_orienter(vers_sur)  # vers l'endroit déjà nettoyé, s'il n'y dort personne en chemin
		elif fuite != Vector3.ZERO:
			_orienter(_direction_sure(fuite, [de]))
		await physics_frame
		if Engine.get_physics_frames() % 15 == 0:
			_veiller_la_vie()
	_tourner_en_courant = false
	_touche(KEY_W, false)
	_lacher_les_pivots()
	_noter("fuite n° %d : vie %d → %d sur %d, %d s, %s" % [_fuites, avant, p.obtenir_pv() if _heros_la() else 0, p.obtenir_pv_max(),
		roundi(_temps - depuis), "plus personne derrière" if _ennemi_a_ses_trousses(20.0) == null else "encore poursuivi"])
	if _traversee != "" and _module_joue == "":
		await _se_mettre_a_l_abri(cible)
	else:
		await _se_reposer()
	return true


# --- Les dragons ------------------------------------------------------------------------------
# Une heure de monde passée, Vorndrak vient (horloge_du_monde.json, « dragons ») et chasse le héros
# partout sur la carte pendant douze minutes ; ses coups prennent un quart de la vie, même au niveau
# 60 (045121, partie 6 : tué au repos, à 160 m du lac). Il ne frappe ni au village ni dans la cour du
# château (dragon_attaques.json, « zones_sures »). Le ciel noircit trois minutes avant : un joueur
# rentre, attend là en se soignant, et repart. Pas dans les quêtes 13 et après : elles l'affrontent.

const DRAGONS_DANS_S := 75.0  # il part vers la cour quand ils sont là dans moins que ça
var _abri_dragons := false
var _cour_sure := Rect2()


func _dragons_sur_la_carte() -> bool:
	if _traversee == "" or _cle_en_cours.get_slice("_", 0) in ["13", "14", "15", "16", "17", "18"]:
		return false
	var h := get_first_node_in_group(&"horloge_du_monde")
	if h == null or not h.has_method("etat"):
		return false
	var e := str(h.etat("dragons"))
	return e == "la" or e == "signes" and float(h.dans("dragons")) < DRAGONS_DANS_S


func _en_zone_sure(ou: Vector3) -> bool:
	if _cour_sure.size == Vector2.ZERO:
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/dragon_attaques.json"))
		var rectangles: Array = lu.get("zones_sures", {}).get("rectangles", []) if lu is Dictionary else []
		if rectangles.is_empty():
			return false
		var x: Array = rectangles[0]["x"]
		var z: Array = rectangles[0]["z"]
		_cour_sure = Rect2(float(x[0]), float(z[0]), float(x[1]) - float(x[0]), float(z[1]) - float(z[0]))
	return _cour_sure.grow(-3.0).has_point(Vector2(ou.x, ou.z))


## Où attendre : près d'un marchand de la cour, sinon au milieu.
func _place_sure() -> Vector3:
	for m: Node3D in _marchands():
		if _en_zone_sure(m.global_position):
			var vers := Vector3(_cour_sure.get_center().x - m.global_position.x, 0.0, _cour_sure.get_center().y - m.global_position.z)
			return _au_sol(m.global_position + vers.normalized() * 3.0)
	return _au_sol(Vector3(_cour_sure.get_center().x, 0.0, _cour_sure.get_center().y))


# Ses pas, tous les 8 m, sans les boucles. Emporté ailleurs (portail, train), ils ne valent plus
# rien : effacés.
const MIETTE_M := 8.0
const MIETTES_MAX := 400
var _miettes: Array[Vector3] = []
var _miette_vue := Vector3.INF
var _retour: Array[Vector3] = []   # ceux qu'il refait à l'envers, le prochain d'abord
var _retour_pour := Vector3.INF


func _semer() -> void:
	var ici := _joueur.global_position
	if _miette_vue != Vector3.INF and _miette_vue.distance_to(ici) > 30.0:
		_miettes.clear()
		_retour.clear()
	_miette_vue = ici
	if not _retour.is_empty() or not _joueur.is_on_floor() or not _miettes.is_empty() and _miettes[-1].distance_to(ici) < MIETTE_M:
		return
	for i in _miettes.size() - 1:
		if _miettes[i].distance_to(ici) < MIETTE_M * 0.6:
			_miettes.resize(i + 1)
			return
	_miettes.append(ici)
	if _miettes.size() > MIETTES_MAX:
		_miettes.pop_front()


## Là où il va n'est pas atteint par les chemins d'ici (le nord et le château ne tiennent que par un
## passage que la carte des chemins ignore : elle finit en cul-de-sac sur la crête, 046129) : il
## refait ses pas à l'envers, jusqu'au premier d'où l'on y va. Vector3.INF si rien à refaire.
func _revenir_sur_ses_pas(vers: Vector3) -> Vector3:
	if not _retour.is_empty() and _retour_pour.distance_to(vers) > 25.0:
		_retour.clear()  # il va ailleurs
	while not _retour.is_empty() and Vector2(_retour[0].x - _joueur.global_position.x, _retour[0].z - _joueur.global_position.z).length() < 3.0:
		_retour.pop_front()
		if _miettes.size() > 1 and _miettes[-1].distance_to(_joueur.global_position) < MIETTE_M * 1.5:
			_miettes.pop_back()
	return _retour[0] if not _retour.is_empty() else Vector3.INF


func _chercher_ses_pas(vers: Vector3) -> bool:
	var essais := range(_miettes.size() - 1, 0, -3)
	if not _miettes.is_empty():
		essais.append(0)  # le tout premier compte aussi (046131 : le seul bon, sauté)
	for i: int in essais:
		if _mene(_miettes[i], vers):
			_retour.assign(_miettes.slice(i))
			_retour.reverse()
			_retour_pour = vers
			_noter("aucun chemin d'ici vers %s : il revient sur ses pas jusqu'en %s (%d pas)" % [_arrondi(vers), _arrondi(_miettes[i]), _retour.size()])
			return true
	return false


## La porte de guerre : le seul passage entre le nord et la forteresse (la fiche de la 11 y envoie), que la
## carte des chemins ignore. Une partie rouverte au nord n'a pas de pas à refaire (047004, exemplaire 1 :
## tombé de la crête en rentrant du village, au début de la 12).
const PORTE_DE_GUERRE := [Vector3(-76.0, 1.0, -222.0), Vector3(-74.0, 0.0, -199.0)]  # au nord, au sud


func _par_la_porte_de_guerre(vers: Vector3) -> bool:
	if _sur_une_autre_carte() or _dans_un_monde():
		return false
	# Relevé au château, le but au nord : ce pays-là n'est posé qu'à 150 m de la porte, et avant, aucun chemin
	# n'y mène. Il va d'abord à la porte, où le repère du jeu l'envoie (056113 : collé au mur, à 199 m d'elle).
	var pays := get_first_node_in_group(&"pays_voisins")
	if pays != null and not pays.est_la() and pays.chez_lui(vers) and not pays.chez_lui(_joueur.global_position) \
			and _mene(_joueur.global_position, PORTE_DE_GUERRE[1]):
		_retour.assign([PORTE_DE_GUERRE[1]])
		_retour_pour = vers
		_noter("aucun chemin d'ici vers %s, le pays du nord n'est pas posé : d'abord la porte de guerre, %s" % [_arrondi(vers), _arrondi(PORTE_DE_GUERRE[1])])
		return true
	for bouts: Array in [PORTE_DE_GUERRE, [PORTE_DE_GUERRE[1], PORTE_DE_GUERRE[0]]]:
		if _mene(_joueur.global_position, bouts[0]) and _mene(bouts[1], vers):
			_retour.assign(bouts)
			_retour_pour = vers
			_noter("aucun chemin d'ici vers %s : il passe par la porte de guerre, %s puis %s" % [_arrondi(vers), _arrondi(bouts[0]), _arrondi(bouts[1])])
			return true
	return false


func _dans_un_monde() -> bool:
	var ailleurs: Node = current_scene.get_node_or_null("PassageMonde") if current_scene != null else null
	return ailleurs != null and str(ailleurs.get("nom")) != ""


func _mene(de: Vector3, a: Vector3) -> bool:
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name == "NavigationEnnemis" and nav.has_method("chemin"):
			var route: PackedVector3Array = nav.chemin(de, a)
			return not route.is_empty() and Vector2(route[-1].x - a.x, route[-1].z - a.z).length() < 12.0
	return false


# Une forte pente devant : il la descend en marchant (Maj), pour ne pas décoller en haut.
var _au_pas := false


func _regarder_la_pente(vers: Vector3) -> void:
	var devant := Vector3(vers.x, 0.0, vers.z).normalized() * 4.0
	var de := _joueur.global_position + devant + Vector3.UP * 2.0
	var rayon := PhysicsRayQueryParameters3D.create(de, de + Vector3.DOWN * 40.0, _joueur.collision_mask, [_joueur.get_rid()])
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	var raide: bool = not sol.is_empty() and _joueur.global_position.y - (sol["position"] as Vector3).y > 2.8
	if raide != _au_pas:
		_au_pas = raide
		_envoyer_la_touche(KEY_SHIFT, raide)


var _rentre := false   # il rentre se mettre à l'abri : que l'étape change en route n'y fait rien


## Par les chemins ; le nord n'y tient que par ses propres pas (_revenir_sur_ses_pas).
func _rentrer_a_la_cour(balise: Node3D) -> void:
	var depuis := _temps
	_rentre = true
	_crete_vue_a = -100.0
	while _temps - depuis < 300.0 and not _fini_sur_mort and _heros_la() and not _en_zone_sure(_joueur.global_position):
		await _aller_vers(balise, 4.0, 60.0)
	_rentre = false


## Vrai s'il a dû rentrer attendre qu'ils repartent.
func _s_abriter_des_dragons() -> bool:
	if _abri_dragons or _module_joue != "" or _fini_sur_mort or not _heros_la() or not _dragons_sur_la_carte() \
			or _dans_un_monde() or _sur_une_autre_carte():  # les dragons ne le suivent pas là
		return false
	var etape: Dictionary = _histoire.deroulement.etape_en_cours() if is_instance_valid(_histoire) else {}
	var but := _but_de_l_etape(etape) if not etape.is_empty() else Vector3.INF
	if _en_zone_sure(_joueur.global_position) and but != Vector3.INF and _en_zone_sure(but):
		return false  # ce qu'il a à faire est dans la cour : il le fait
	_abri_dragons = true
	var depuis := _temps
	_noter("les dragons arrivent (%s) : il rentre dans la cour du château, à %.0f m" % [
		str(get_first_node_in_group(&"horloge_du_monde").etat("dragons")), _joueur.global_position.distance_to(_place_sure())])
	var balise := Node3D.new()
	_scene.add_child(balise)
	balise.global_position = _place_sure()
	await _rentrer_a_la_cour(balise)
	if is_instance_valid(balise):
		if is_instance_valid(balise):  # partie avec l'ancienne carte
			balise.queue_free()
	await _faire_les_courses(true)
	while _dragons_sur_la_carte() and _temps - depuis < 1200.0 and not _fini_sur_mort and _heros_la():
		_nouveau_a = _temps
		await _se_defendre(null)
		await _se_reposer()
		await _attendre(2.0)
	_abri_dragons = false
	_noter("les dragons sont repartis, après %d s dans la cour ; vie %d %%, il reprend" % [roundi(_temps - depuis), roundi(_part_de_vie() * 100)])
	if (_reprise_de == "relais" or _garder_les_parties) and _heros_la() and not _fini_sur_mort and not _dragons_sur_la_carte():
		await _garder_le_calme()
	return true


## La chaîne par relais : la partie, enregistrée comme le jeu le fait tout seul, une fois les dragons
## repartis. Une reprise n'attend plus treize minutes dans la cour.
var _calme_garde := ""


func _garder_le_calme() -> void:
	_auto.demander_sauvegarde()
	await _attendre(0.5)
	var ou := _chemin_table.get_base_dir().path_join("alpha_parties")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ou))
	var ici: String = _histoire.deroulement.cle_de_l_etape()
	if ici == "" or ici == _calme_garde:
		return
	_calme_garde = ici
	var nom := "calme_%s_%02d.json" % [ici.get_slice("/", 0), int(_histoire.deroulement.numero_etape())]
	var f := FileAccess.open(ou.path_join(nom), FileAccess.WRITE)
	if f != null:
		f.store_string(FileAccess.get_file_as_string(PARTIE))
		f.close()
		_noter("partie gardée au calme : %s, étape %s" % [ou.path_join(nom), _histoire.deroulement.cle_de_l_etape()])


# --- À l'abri --------------------------------------------------------------------------------

const VIE_POUR_COMBATTRE := 0.45  # en dessous, il ne commence pas un combat ordinaire
const VIE_DE_L_ABRI := 0.85       # il quitte l'abri avec cette vie
const ABRI_M := 32.0              # personne de vivant à moins, là où il se repose (un archer tire à 20 m)
const ABRI_MAX_S := 600.0
var _abri_en_cours := false
var _abris := 0


## Comme un joueur qui a eu chaud : il court (il va plus vite qu'eux) jusqu'à un endroit sans
## personne à 32 m, y mange ou s'y repose, et n'en repart qu'avec 85 % de sa vie. Suivi, il change
## d'endroit. Vrai s'il en sort soigné.
func _se_mettre_a_l_abri(de_brut) -> bool:
	if _abri_en_cours or _fini_sur_mort or not _heros_la():
		return false
	_abri_en_cours = true
	_abris += 1
	var depuis := _temps
	var avant := _part_de_vie()
	var courses := 0
	var dit := _temps
	var enferme_a := -100.0
	_tenir_seulement([])
	while _part_de_vie() < VIE_DE_L_ABRI and _temps - depuis < ABRI_MAX_S and not _fini_sur_mort and _heros_la():
		_nouveau_a = _temps  # se soigner n'est pas tourner en rond
		if _dragons_sur_la_carte() and not _en_zone_sure(_joueur.global_position):
			await _courir_vers(_place_sure(), 6.0)
			continue
		if _ennemi_a_ses_trousses(ABRI_M) != null or _temps - _coup_recu_a < 3.0 or _plus_proche_vivant(_joueur.global_position) < ABRI_M * 0.7:
			if _temps - enferme_a < 60.0:
				if _part_de_vie() >= 0.6:
					break  # assez pour reprendre le combat
				if await _tourner_dans_la_cour():
					continue
			var ou := _endroit_sur()
			if ou == Vector3.INF:
				var de: Node3D = _ennemi_a_ses_trousses(40.0)
				if de == null:
					de = de_brut if is_instance_valid(de_brut) else _ennemi_proche(60.0)
				ou = _joueur.global_position + (_direction_sure(_joueur.global_position - de.global_position, [de]) if de != null else Vector3.FORWARD).normalized() * 30.0
			courses += 1
			if courses <= 2 or courses % 10 == 0:
				_noter("abri : %d %% de vie, il court vers %s, à %.0f m (%d)" % [roundi(_part_de_vie() * 100), _arrondi(ou), _joueur.global_position.distance_to(ou), courses])
			var parti := _joueur.global_position
			await _courir_vers(ou, 6.0, true)
			if _heros_la() and _joueur.global_position.distance_to(parti) < 8.0 and _joueur.global_position.distance_to(ou) > 8.0 \
					and COUR.has_point(Vector2(_joueur.global_position.x, _joueur.global_position.z)):
				if _temps - enferme_a > 60.0:
					_noter("abri : on ne sort pas par là (portes fermées), il tourne dans la cour")
				enferme_a = _temps
			continue
		if _temps - dit > 60.0:
			dit = _temps
			_noter("abri : il se repose, %d %% de vie, héros en %s" % [roundi(_part_de_vie() * 100), _arrondi(_joueur.global_position)])
		if not await _se_soigner_d_un_sort(VIE_DE_L_ABRI - 0.1) and not await _manger_s_il_faut():
			await _attendre(1.0)
	_abri_en_cours = false
	if not _fini_sur_mort and _heros_la():
		_noter("abri n° %d : vie %d %% → %d %%, en %d s, %d course(s), héros en %s" % [_abris, roundi(avant * 100), roundi(_part_de_vie() * 100),
			roundi(_temps - depuis), courses, _arrondi(_joueur.global_position)])
	return _part_de_vie() >= VIE_DE_L_ABRI


## Portes fermées, eux dedans avec lui (la nuit de la porte, quête 2) : il court plus vite qu'eux. Il
## va à l'endroit de la cour le plus loin d'eux, s'y soigne s'il en a le temps, sinon tire, et repart
## quand ils arrivent (046198, partie 2 : soixante-dix secondes à pousser un battant, frappé dans le
## dos). Faux si la cour n'a pas d'endroit.
func _tourner_dans_la_cour() -> bool:
	var ou := _au_large_dans_la_cour()
	if ou == Vector3.INF:
		return false
	await _courir_vers(ou, 6.0, true)
	if _fini_sur_mort or not _heros_la():
		return true
	var pres := _au_contact(60.0)
	if pres == null:
		return true
	if _distance(pres) > 11.0 and float(_joueur.get_node("CombatJoueur").recharge_restante("soin")) <= 0.0 and await _se_soigner_d_un_sort(0.9):
		return true
	await _boire_s_il_faut(0.6)
	pres = _au_contact(60.0)
	if pres == null or not _heros_la():
		return true
	await _clic(_camera.unproject_position(pres.global_position + Vector3.UP), MOUSE_BUTTON_RIGHT)
	var depuis := _temps
	var sort_a := _temps
	while _temps - depuis < 4.0 and _heros_la() and is_instance_valid(pres) and pres.is_inside_tree() and pres.est_vivant():
		var devant := _au_contact(6.0)
		if devant != null:
			break
		_orienter(pres.global_position - _joueur.global_position)
		if _temps - sort_a > 0.5 and _distance(pres) < TIR_M + 2.0:
			sort_a = _temps
			var k := _touche_du_sort()
			if k != KEY_NONE:
				await _appuyer(k)
		await physics_frame
	_lacher_les_pivots()
	return true


func _au_large_dans_la_cour() -> Vector3:
	if _temps - _murs_lus_a > 30.0:
		_lire_les_murs()
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var eux: Array[Vector2] = []
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and (e as Node3D).is_inside_tree() and e.has_method("est_vivant") and e.est_vivant() and not _mannequin(e) and _distance(e) < 80.0:
			eux.append(Vector2((e as Node3D).global_position.x, (e as Node3D).global_position.z))
	var places: Array = []
	for x in range(int(COUR.position.x) + 14, int(COUR.end.x) - 4, 5):
		for z in range(int(COUR.position.y) + 5, int(COUR.end.y) - 4, 5):
			var la := Vector2(x, z)
			var loin := la.distance_to(ici)
			if loin < 14.0 or loin > 60.0 or Vector2i(x, z) in _murs:
				continue
			var note := INF
			for lui in eux:
				note = minf(note, la.distance_to(lui))
				if Geometry2D.get_closest_point_to_segment(lui, ici, la).distance_to(lui) < 4.0 and lui.distance_to(ici) > 2.0:
					note -= 12.0  # il passerait dessus
			places.append([note, la])
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for p: Array in places.slice(0, 6):
		var la := Vector3(p[1].x, _joueur.global_position.y, p[1].y)
		if _mene(_joueur.global_position, la):
			return la
	return Vector3.INF


## À quelle distance est l'ennemi vivant le plus proche de [param ou], endormi ou non.
func _plus_proche_vivant(ou: Vector3) -> float:
	var d := INF
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and (e as Node3D).is_inside_tree() and e.has_method("est_vivant") and e.est_vivant() and not _mannequin(e) \
				and float(e.get("distance_detection") if e.get("distance_detection") != null else 1.0) > 0.0:
			d = minf(d, Vector2(ou.x - (e as Node3D).global_position.x, ou.z - (e as Node3D).global_position.z).length())
	return d


## Seize directions, à 30, 45, 60 et 80 m : le premier endroit où personne n'est à 32 m, où l'on va à
## pied, et sans passer près de quelqu'un (le début du trajet) ; Vector3.INF s'il n'y en a pas.
func _endroit_sur() -> Vector3:
	var ici := _joueur.global_position
	var ici_d := _plus_proche_vivant(ici)
	for loin: float in [30.0, 45.0, 60.0, 80.0]:
		var meilleur := Vector3.INF
		var note := 0.0
		for i in 16:
			var sens := Vector3(sin(i * TAU / 16.0), 0.0, cos(i * TAU / 16.0))
			var ou: Vector3 = ici + sens * loin
			var d := _plus_proche_vivant(ou)
			if _dans_un_repaire(ou) or _portails_a_eviter().any(func(p: Array) -> bool: return p[0].global_position.distance_to(ou) < 15.0):
				continue
			if d < ABRI_M or d <= note or _plus_proche_vivant(ici + sens * 12.0) < minf(8.0, ici_d):
				continue
			if not _on_y_va_a_pied(ou):
				continue
			note = d
			meilleur = ou
		if meilleur != Vector3.INF:
			return meilleur
	return Vector3.INF


## La carte des chemins mène à moins de 3 m de [param ou], sans détour de plus du double.
func _on_y_va_a_pied(ou: Vector3) -> bool:
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name == "NavigationEnnemis" and nav.has_method("chemin"):
			var route: PackedVector3Array = nav.chemin(_joueur.global_position, ou)
			if route.is_empty():
				return false
			var bout := route[route.size() - 1]
			var long := 0.0
			for i in range(1, route.size()):
				long += route[i].distance_to(route[i - 1])
			return Vector2(bout.x - ou.x, bout.z - ou.z).length() < 3.0 and long < 2.0 * _joueur.global_position.distance_to(ou)
	return true


## Courir, W tenu, sans s'arrêter pour se battre ; un saut et un pas de côté s'il bute.
## [param limite] secondes au plus.
func _courir_vers(ou: Vector3, limite: float, sans_insister := false) -> void:
	var depuis := _temps
	var bouge := _joueur.global_position
	var bouge_a := _temps
	var butes := 0
	var pas := _prochain_pas(ou)
	var pas_a := _temps
	_touche(KEY_W, true)
	while _temps - depuis < limite and not _fini_sur_mort and _heros_la():
		if Vector2(ou.x - _joueur.global_position.x, ou.z - _joueur.global_position.z).length() < 2.0:
			break
		if _temps - pas_a > 0.3:
			pas = _prochain_pas(ou)
			pas_a = _temps
		_orienter(pas - _joueur.global_position)
		if _joueur.global_position.distance_to(bouge) > 0.5:
			bouge = _joueur.global_position
			bouge_a = _temps
		elif _temps - bouge_a > 0.6:
			butes += 1
			bouge_a = _temps
			if sans_insister and butes >= 3:
				break  # une porte fermée, un mur : ce n'est pas par là
			var cote := KEY_Q if butes % 2 == 0 else KEY_E
			_touche(cote, true)
			await _appuyer(KEY_SPACE)
			await _attendre(0.4)
			_touche(cote, false)
		await physics_frame
		if Engine.get_physics_frames() % 15 == 0:
			_veiller_la_vie()
			_voir_si_mort()
	_touche(KEY_W, false)
	_lacher_les_pivots()


var _dernier_combat_ou := Vector3(INF, INF, INF)

const DANGER_MARGE_M := 8.0   # au-delà de ce qu'il voit (distance_detection) : la marge d'un joueur prudent


## Celui qui dort encore (pas à ses trousses, vivant, qui voit) dont la vue toucherait le héros
## s'il faisait 8 m dans la direction [param dir] ; null s'il n'y en a pas. Lu dans le jeu :
## la place de chacun et sa distance_detection.
func _danger_vers(dir: Vector3, sauf: Array) -> Node3D:
	if not _heros_la():
		return null
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.01:
		return null
	var p := _joueur.global_position + d.normalized() * 8.0
	for e in get_nodes_in_group("ennemis"):
		if not e is Node3D or not is_instance_valid(e) or e in sauf or not e.has_method("est_vivant") or not e.est_vivant() or _mannequin(e):
			continue
		var etat = e.get("etat")
		if etat != null and int(etat) in [1, 2, 3]:
			continue  # déjà sur lui : ce n'est pas un dormeur
		var vue := float(e.get("distance_detection")) if e.get("distance_detection") != null else 15.0
		if vue <= 0.0:
			continue
		var ecart := Vector2(p.x - (e as Node3D).global_position.x, p.z - (e as Node3D).global_position.z).length()
		if ecart < vue + DANGER_MARGE_M:
			return e
	return null


## La direction la plus proche de [param voulue] où ne dort personne (douze essayées) ;
## [param voulue] elle-même si toutes sont dangereuses (il ne reste pas à attendre la mort).
func _direction_sure(voulue: Vector3, sauf: Array) -> Vector3:
	if _danger_vers(voulue, sauf) == null:
		return voulue
	var base := atan2(voulue.x, voulue.z)
	for k in range(1, 7):
		for signe in [1.0, -1.0]:
			var a: float = base + signe * k * TAU / 12.0
			var d := Vector3(sin(a), 0.0, cos(a))
			if _danger_vers(d, sauf) == null:
				return d
	return voulue


var _dormeurs_notes := {}


## Le recul à l'arbalète : S si derrière lui personne ne dort ; sinon S et un pas de côté (Q ou E)
## du côté sûr ; sinon il tient sa place (pas de touche).
func _recul_sur(cible_brut) -> Array:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	if not _heros_la() or not is_instance_valid(cible):
		return [KEY_S]
	var arriere := _joueur.global_position - cible.global_position
	arriere.y = 0.0
	var dormeur := _danger_vers(arriere, [cible])
	if dormeur == null:
		return [KEY_S]
	var droite := arriere.cross(Vector3.UP)  # vu de la cible : à droite du héros qui lui fait face
	if not _dormeurs_notes.has(dormeur.get_instance_id()):
		_dormeurs_notes[dormeur.get_instance_id()] = true
		_noter("recul : %s dort derrière lui, à %.0f m (il voit à %.0f m) : pas par là" % [dormeur.name, _distance(dormeur),
			float(dormeur.get("distance_detection")) if dormeur.get("distance_detection") != null else -1.0])
	# Face à la cible, E est à droite du héros, soit -droite vu d'ici.
	if _danger_vers(arriere.normalized() - droite.normalized(), [cible]) == null:
		return [KEY_S, KEY_E]
	if _danger_vers(arriere.normalized() + droite.normalized(), [cible]) == null:
		return [KEY_S, KEY_Q]
	if _danger_vers(-droite, [cible]) == null:
		return [KEY_E]
	if _danger_vers(droite, [cible]) == null:
		return [KEY_Q]
	return []


func _part_de_vie() -> float:
	var p = _personnage() if _joueur_commun != null else null
	if p == null or not p.has_method("obtenir_pv_max") or p.obtenir_pv_max() <= 0:
		return 1.0
	return float(p.obtenir_pv()) / float(p.obtenir_pv_max())


## Une erreur du pilote pendant l'étape : vrai s'il la reprend (au plus trois fois).
func _reprendre_l_etape(cle: String) -> bool:
	if not _reprendre or _fini or _a_terre:
		return false
	_reprendre = false
	_reprises[cle] = int(_reprises.get(cle, 0)) + 1
	if int(_reprises[cle]) > 3:
		_arreter_la_traversee("PILOTE", "étape %s reprise trois fois après une erreur du pilote, sans passer" % cle)
		return false
	_noter("étape %s reprise après une erreur du pilote (%d sur 3)" % [cle, int(_reprises[cle])])
	await _attendre(1.0)
	return true


# --- Le combat d'un bon joueur (traversée, façon de base) ---------------------------------------

const RECUL_M := 7.0         # à l'arbalète : plus près, il recule en tirant
const TIR_M := 13.0          # à l'arbalète : plus loin, il avance
const TROP_NOMBREUX := 3     # tant d'ennemis éveillés à 12 m : il recule vers un endroit nettoyé
const RETARD_JOUEUR_S := 0.3 # le temps qu'un joueur voie l'annonce et appuie
var _sur_ou := Vector3(INF, INF, INF)  # le dernier endroit où personne ne l'attaquait
var _esquives := 0
var _tenues := {}            # touche -> tenue (ce combat)


## Comme un bon joueur, avec ses touches : engagé d'un clic droit, tourné vers lui (A, D), il
## tire de loin et recule (S) quand on s'approche ; trop nombreux, il recule vers l'endroit nettoyé ;
## un coup annoncé, après son temps de réaction, roulade (le sort d'esquive de sa barre), parade, ou
## un pas de côté ; ses sorts dès qu'ils sont prêts ; il boit sous 40 % et fuit sous 25 %.
func _combat_de_joueur(cible_brut) -> void:
	if _passif:
		return
	if _curieux != null and _curieux.veut_mourir(_cle_en_cours):
		await _curieux.se_laisser_tuer(_cle_en_cours)
		return
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	var debut := _temps
	var a_distance := _est_a_distance()
	var engage: Node3D = null
	var sort_t := 0.0
	var annonce_vue := _annonce_a
	var esquive_a := -1.0
	var cote := KEY_Q
	if _ennemi_eveille(15.0) == null:
		await _placer_les_points()  # avant le combat, pas pendant
	# Rien de porté ni de reçu : 10 s, il se déplace pour la voir (3 m à gauche, puis à droite) ;
	# 20 s, il la laisse et reprend son étape (044455 : Poste022 derrière une maison, au village).
	var vie_cible := _vie_de(cible)
	var coups_avant := _coups_recus
	var calme_depuis := _temps
	var deplace := 0
	var blesse_a := _temps      # la dernière fois que la cible a perdu de la vie
	var vie_blessee := vie_cible
	var place := _joueur.global_position
	var place_a := _temps
	var sorties := 0
	while is_instance_valid(cible) and cible.is_inside_tree() and cible.est_vivant() and _temps - debut < 120.0:
		if _fini_sur_mort or not _heros_la():
			break
		var vie_c := _vie_de(cible)
		if vie_c != vie_blessee:
			vie_blessee = vie_c
			blesse_a = _temps
		if _temps - blesse_a > 4.0:
			# Quatre secondes sans la blesser : on se retourne sur celui qui frappe, ou on la reprend d'un
			# clic (046175, traite 2 : une minute à viser un squelette hors de vue, quatre autres sur lui).
			blesse_a = _temps
			engage = null
			var pres := _au_contact(4.0)
			if pres != null and pres != cible and _distance(pres) < _distance(cible):
				_noter("%s ne perd rien depuis 4 s, %s le frappe à %.1f m : il change de cible" % [cible.name, pres.name, _distance(pres)])
				cible = pres
				vie_cible = _vie_de(cible)
				vie_blessee = vie_cible
				calme_depuis = _temps
				deplace = 0
				continue
		if _joueur.global_position.distance_to(place) > 1.5:
			place = _joueur.global_position
			place_a = _temps
		elif _temps - place_a > 3.0 and sorties < 6 and _au_contact(3.5) != null and _nombre_eveilles(6.0) >= 2:
			place_a = _temps
			sorties += 1
			var large := _vers_le_large()
			if large != Vector3.INF:
				_noter("acculé en %s, %d ennemis à 6 m : il sort du coin vers %s" % [_arrondi(place), _nombre_eveilles(6.0), _arrondi(large)])
				_tenir_seulement([])
				await _aux_touches_vers(large, 2.0)
				engage = null
				continue
		if vie_c != vie_cible or _coups_recus != coups_avant:
			vie_cible = vie_c
			coups_avant = _coups_recus
			calme_depuis = _temps
			deplace = 0
		elif _temps - calme_depuis > 20.0:
			_tenir_seulement([])
			_laisses[cible.get_instance_id()] = true
			_noter("%s : 20 s sans coup porté ni reçu (%s) : il le laisse et reprend son étape" % [cible.name, _pourquoi_pas_frappe(cible)])
			break
		elif _temps - calme_depuis > 10.0 * (deplace + 1) / 2.0 + 5.0 and deplace < 2:
			deplace += 1
			_tenir_seulement([])
			var vers := cible.global_position - _joueur.global_position
			var gauche := Vector3.UP.cross(Vector3(vers.x, 0.0, vers.z)).normalized()
			var ou := _joueur.global_position + (gauche if deplace == 1 else -gauche * 2.0) * 3.0
			_noter("%s : %d s sans coup porté ni reçu : il se déplace pour le voir, à %s" % [cible.name, roundi(_temps - calme_depuis), "gauche" if deplace == 1 else "droite"])
			await _aux_touches_vers(ou, 3.0)
			continue
		var d := _distance(cible)
		var nombre := _nombre_eveilles(12.0)
		# Le coup annoncé : il l'a vu, il réagit après son temps de joueur.
		if _annonce_a > annonce_vue:
			annonce_vue = _annonce_a
			esquive_a = _temps + RETARD_JOUEUR_S
		if esquive_a > 0.0 and _temps >= esquive_a:
			esquive_a = -1.0
			_tenir_seulement([])
			await _esquiver(cible, cote)
			cote = KEY_E if cote == KEY_Q else KEY_Q
			continue
		# Dans une annonce au sol : il en sort d'abord.
		if Engine.get_physics_frames() % 6 == 0:
			var dehors := _sortie_d_annonce()
			if dehors != Vector3.ZERO:
				await _sortir_de_l_annonce(dehors)
				continue
		# La vie : son sort de soin s'il a une seconde devant lui, boire, sinon fuir.
		if _part_de_vie() < 0.6 and (d > 6.0 or _part_de_vie() < 0.4) and _sortie_d_annonce() == Vector3.ZERO \
				and await _se_soigner_d_un_sort(0.6):
			continue
		if _part_de_vie() < 0.4:
			_tenir_seulement([])
			await _boire_s_il_faut(0.5)
		if await _fuir_s_il_faut(cible):
			break
		# Engager la cible (le coup automatique part seul), puis se placer.
		if engage != cible and d < (TIR_M + 4.0 if a_distance else 4.0):
			_tenir_seulement([])
			await _clic(_camera.unproject_position(cible.global_position + Vector3(0.0, 1.0, 0.0)), MOUSE_BUTTON_RIGHT)
			engage = cible
		var voulues: Array = []
		if a_distance:
			if nombre >= TROP_NOMBREUX or d < RECUL_M:
				# Reculer, jamais vers ceux qui dorment encore (043592 : au loup, il reculait vers
				# deux gardes des feux, niveau 9) : S, S et un pas de côté, ou rester là.
				voulues = _recul_sur(cible)
			elif d > TIR_M:
				voulues = [KEY_W]
		elif d > 1.8:
			voulues = [KEY_W]
		_tenir_seulement(voulues)
		_orienter(cible.global_position - _joueur.global_position)
		sort_t += 1.0 / 60.0
		if sort_t >= 0.5 and d < (TIR_M + 2.0 if a_distance else 3.0):
			sort_t = 0.0
			var k := _touche_du_sort()
			if k != KEY_NONE:
				await _appuyer(k)
		await physics_frame
		if Engine.get_physics_frames() % 15 == 0:
			_veiller_la_vie()
			_voir_si_mort()
			if _nombre_eveilles(25.0) == 0 and _heros_la():
				_sur_ou = _joueur.global_position
	_tenir_seulement([])
	_lacher_les_pivots()


## L'ennemi debout le plus proche, à moins de [param rayon] ; null si personne.
func _au_contact(rayon: float) -> Node3D:
	var qui: Node3D = null
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and not _mannequin(e) and _visible_et_debout(e) \
				and _distance(e) < (rayon if qui == null else _distance(qui)):
			qui = e
	return qui


## Acculé : des seize sens, celui où il a le plus de place sans passer sur quelqu'un (12 m au plus) ;
## Vector3.INF s'il n'a pas 5 m.
func _vers_le_large() -> Vector3:
	var de := _joueur.global_position + Vector3.UP * 0.8
	var mieux := Vector3.INF
	var note := 5.0
	for k in 16:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0)
		var rayon := PhysicsRayQueryParameters3D.create(de, de + sens * 12.0, _joueur.collision_mask, [_joueur.get_rid()])
		var choc := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
		var libre: float = 12.0 if choc.is_empty() else de.distance_to(choc["position"]) - 1.0
		for e: Node in get_nodes_in_group("ennemis"):
			if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and _distance(e) < 12.0:
				var vers := (e as Node3D).global_position - _joueur.global_position
				if Vector2(vers.x, vers.z).normalized().dot(Vector2(sens.x, sens.z)) > 0.8:
					libre -= 3.0
		if libre > note:
			note = libre
			mieux = _joueur.global_position + sens * minf(maxf(libre, 5.0), 10.0)
	return mieux


func _tenir_seulement(touches: Array) -> void:
	for k in [KEY_W, KEY_S, KEY_Q, KEY_E]:
		var voulue: bool = k in touches
		if bool(_tenues.get(k, false)) != voulue:
			_touche(k, voulue)
			_tenues[k] = voulue


func _nombre_eveilles(rayon: float) -> int:
	var n := 0
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and not _mannequin(e) \
				and float(e.get("distance_detection") if e.get("distance_detection") != null else 1.0) > 0.0 \
				and _distance(e) < rayon:
			n += 1
	return n


## L'annonce d'un coup : la roulade (ou un autre sort d'esquive de sa barre), sinon la parade,
## sinon un pas en arrière et de côté.
func _esquiver(cible_brut, cote: Key) -> void:
	var cible: Node3D = cible_brut if is_instance_valid(cible_brut) else null  # effacé : null, jamais une erreur à l'appel
	_esquives += 1
	var k := _touche_d_effet("dash")
	var comment := "roulade"
	if k == KEY_NONE:
		k = _touche_d_effet("blocage")
		comment = "parade"
	if k != KEY_NONE:
		await _appuyer(k)
		await _attendre(0.4)
	else:
		comment = "pas de côté"
		_touche(KEY_S, true)
		_touche(cote, true)
		await _attendre(0.6)
		_touche(KEY_S, false)
		_touche(cote, false)
	if _esquives <= 5 or _esquives % 10 == 0:
		_noter("coup annoncé : %s (%d esquives), vie %d %%" % [comment, _esquives, roundi(_part_de_vie() * 100)])


## La touche (1 à 4) d'un sort prêt de la barre dont l'effet est [param effet] ; KEY_NONE sinon.
func _touche_d_effet(effet: String) -> Key:
	if effet == "dash" and _portail_a_moins_de(PORTAIL_ROULADE_M):
		return KEY_NONE  # une roulade l'y jetterait
	var hud := _hud()
	var combat: Node = _joueur.get_node_or_null("CombatJoueur") if _heros_la() else null
	if hud == null or hud.get("emplacements_sorts") == null or combat == null:
		return KEY_NONE
	var i := 0
	for e in hud.emplacements_sorts:
		if i >= 9:
			break
		var sort: Dictionary = e.sort_actuel if e.sort_actuel is Dictionary else {}
		var id := str(sort.get("id", ""))
		if id != "" and _effet_du_sort(id, sort) == effet \
				and (not combat.has_method("recharge_restante") or float(combat.recharge_restante(id)) <= 0.0):
			return (KEY_1 + i) as Key
		i += 1
	return KEY_NONE


func _s_incante(id: String) -> bool:
	var c = Catalogue.obtenir_capacite(id)
	return c is Dictionary and bool(c.get("annulee_en_bougeant", false))


func _effet_du_sort(id: String, sort: Dictionary) -> String:
	if sort.has("effet"):
		return str(sort["effet"])
	var c = Catalogue.obtenir_capacite(id)
	return str(c.get("effet", "")) if c is Dictionary else ""


# --- L'essai ciblé du combat commun (C73.2 : déclaré, ne prouve pas la quête) ---------------------

## essai_combat=<quête>:<étape d'arrivée>, par exemple 4:04_le_phare/allumer : à chaque partie,
## « /histoire <quête> » (une commande, déclarée : le héros du niveau de cette quête, avec ce qu'il
## porte), puis il joue comme en traversée, sans autre aide, jusqu'à l'étape d'arrivée ou la mort.
var _essai_combat := ""
var _parties := 10
var _tireurs_cherches := 0
var _il_vient := false             # l'étape « parler » dit qu'il vient vers le héros
var _coups_recus := 0
var _combat_ancien := false
var _combat_de_la_facon := false  # combat=facon : en traversée, le combat de la façon (essai-a-froid), pas le commun
var _etape_d_arrivee := ""


var _essai_rampe := false
var _essai_marche := false
var _essai_quai := false


## essai_quai : « /histoire 3 » et posé en (106, 1, 52) au bas du quai de la gare (déclarés) ;
## puis le pilote va au chauffeur comme en traversée (touches, souris, son déblocage), et F.
## NE PROUVE PAS LA QUÊTE.
func _essai_du_quai() -> void:
	print("ESSAI CIBLÉ | quai de la gare, quête 3 | « /histoire 3 », posé en (106, 1, 52) (déclaré) ; ensuite le pilote, touches et souris, comme en traversée | NE PROUVE PAS LA QUÊTE")
	_commande("/histoire 3")
	await _attendre_sans_veiller(4.0)
	if not _heros_la():
		await _attendre_la_carte()
	await _teleporter(_au_sol(Vector3(106.0, 1.0, 52.0)))
	await _attendre(1.0)
	_triches.clear()
	_traversee = "essai"  # plus d'aide possible : une aide demandée arrêterait l'essai, et le dirait
	var chauffeur := _pnj("pnj_chauffeur")
	if chauffeur == null:
		print("QUAI | pas de chauffeur sur la carte")
		quit(1)
		return
	var t0 := _temps
	var trajet: PackedStringArray = []
	var suivre := func() -> void:
		while _heros_la() and _temps - t0 < 120.0:
			trajet.append(str(_arrondi(_joueur.global_position)))
			await _attendre_sans_veiller(1.0)
	suivre.call()
	while _temps - t0 < 120.0 and not _a_portee_de_parler(chauffeur) and _heros_la():
		await _aller_vers(chauffeur, 1.8, 10.0)
		chauffeur = _retrouve(chauffeur, "pnj_chauffeur")
	var a_portee := _a_portee_de_parler(chauffeur)
	var parle := false
	if a_portee:
		await _viser(chauffeur)
		await _appuyer(KEY_F)
		await _attendre(0.6)
		parle = _dialogue != null and _dialogue.est_ouvert()
	var texte := "QUAI | %s | %d s | chauffeur à %.1f m, à portée %s, F %s | trajet : %s | aides : %s" % [
		"monté" if a_portee else "PAS MONTÉ", roundi(_temps - t0), _distance(chauffeur), "oui" if a_portee else "non",
		"ouvre la conversation" if parle else "sans conversation", " ".join(trajet.slice(0, 40)),
		", ".join(PackedStringArray(_triches.keys())) if not _triches.is_empty() else "aucune"]
	print(texte)
	_noter(texte)
	quit(0)


## essai_marche : au marché, de (86, 0, -15) vers Isaure en (77, 0, -15), Thibault arrêté entre
## les deux. Posé au départ (déclaré) à chaque essai ; puis W, Q, E et la souris seulement, sans
## la recherche de chemin. NE PROUVE PAS LA QUÊTE.
func _essai_du_marche() -> void:
	print("ESSAI CIBLÉ | marché, quête 3 | « /histoire 3 », posé en (86, 0, -15) à chaque essai (déclaré) ; ensuite W, Q, E, la souris ; pas de recherche de chemin | NE PROUVE PAS LA QUÊTE")
	_commande("/histoire 3")
	await _attendre_sans_veiller(4.0)
	if not _heros_la():
		await _attendre_la_carte()
	var depart := Vector3(86.0, 0.0, -15.0)
	var but := Vector3(77.0, 0.0, -15.0)
	var isaure := _pnj("pnj_marchande_armes")
	var thibault := _pnj("pnj_marchand_armures")
	print("MARCHÉ | Isaure en %s, Thibault en %s" % [_arrondi(isaure.global_position) if isaure != null else "?",
		_arrondi(thibault.global_position) if thibault != null else "?"])
	var essais := {
		"tout droit": [but],
		"à gauche de Thibault": [Vector3(84.0, 0.0, -13.3), but],
		"à droite de Thibault": [Vector3(84.0, 0.0, -16.7), but],
		"recul de 2 m, puis par le devant des étals": [Vector3(88.0, 0.0, -15.0), Vector3(88.0, 0.0, -9.5), Vector3(78.5, 0.0, -9.5), Vector3(77.0, 0.0, -11.5)],
		"par derrière les étals": [Vector3(86.5, 0.0, -16.4), Vector3(80.0, 0.0, -16.2), Vector3(78.5, 0.0, -15.5)],
	}
	var traces := {}
	for nom: String in essais:
		await _teleporter(_au_sol(depart))
		await _attendre(1.0)
		var t0 := _temps
		var dit := ""
		var points: Array = essais[nom]
		_touches_du_marche.clear()
		_trace_du_marche = PackedVector3Array()
		for point: Vector3 in points:
			dit = await _aux_touches_vers(point, 15.0)
			if dit != "":
				break
		traces[nom] = _trace_du_marche
		var touches: PackedStringArray = []
		for k: String in _touches_du_marche:
			touches.append("%s (%s)" % [k, _touches_du_marche[k]])
		var fin: Vector3 = points[-1]
		var d := Vector2(_joueur.global_position.x - fin.x, _joueur.global_position.z - fin.z).length()
		var f_parle := ""
		if isaure != null:
			f_parle = "Isaure à %.1f m, à portée de « parler » : %s" % [_distance(isaure), "oui" if _dialogue != null and _dialogue.has_method("_a_portee") and _dialogue._a_portee(isaure) else "non"]
		var texte := "MARCHÉ | %s | %s | %d s | arrêté à %.1f m du but, en %s | %s | %s | touchés : %s" % [nom, "passé" if dit == "" else "PAS PASSÉ",
			roundi(_temps - t0), d, _arrondi(_joueur.global_position), dit if dit != "" else "rien ne l'arrête", f_parle,
			", ".join(touches) if not touches.is_empty() else "rien"]
		print(texte)
		_noter(texte)
	_vue_de_dessus(Vector3(81.5, 0.0, -13.0), 26.0, 18.0, traces, [isaure, thibault], "res://alpha_images/marche_vue_de_dessus.png")
	quit(0)


var _touches_du_marche := {}   # nœud touché -> « distance m, hauteur m » (la première fois)
var _trace_du_marche := PackedVector3Array()


## Vue de dessus, sans rendu (l'essai tourne sans écran) : le décor qui porte des collisions
## (gris), les personnages (rouge), le trajet de chaque essai (une couleur), le départ (bleu).
func _vue_de_dessus(centre: Vector3, large: float, haut: float, traces: Dictionary, gens: Array, chemin: String) -> void:
	var px := 24.0
	var img := Image.create(int(large * px), int(haut * px), false, Image.FORMAT_RGB8)
	img.fill(Color(0.95, 0.95, 0.92))
	var cadre := Rect2i(Vector2i.ZERO, img.get_size())
	var vers_ecran := func(p: Vector3) -> Vector2i:
		return Vector2i(int((p.x - centre.x + large / 2.0) * px), int((p.z - centre.z + haut / 2.0) * px))
	for n: Node in _scene.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.shape == null or cs.disabled or not cs.is_inside_tree() or cs.get_parent() == _joueur:
			continue
		if Vector2(cs.global_position.x - centre.x, cs.global_position.z - centre.z).length() > large:
			continue
		var boite: AABB = cs.global_transform * cs.shape.get_debug_mesh().get_aabb()
		if boite.position.y > 2.2 or boite.end.y < 0.1:
			continue  # au-dessus de la tête ou sous les pieds : ça ne gêne pas la marche
		var a: Vector2i = vers_ecran.call(boite.position)
		var b: Vector2i = vers_ecran.call(boite.end)
		var r := Rect2i(Vector2i(mini(a.x, b.x), mini(a.y, b.y)), (b - a).abs() + Vector2i.ONE).intersection(cadre)
		if r.has_area():
			img.fill_rect(r, Color(0.85, 0.2, 0.2) if cs.get_parent() is CharacterBody3D else Color(0.55, 0.55, 0.55))
	var couleurs := [Color(0.1, 0.5, 0.1), Color(0.8, 0.5, 0.0), Color(0.5, 0.0, 0.7), Color(0.0, 0.6, 0.7)]
	var noms_c := ["vert", "orange", "violet", "bleu clair"]
	var i := 0
	for nom: String in traces:
		for p: Vector3 in traces[nom]:
			var q: Vector2i = vers_ecran.call(p)
			var r := Rect2i(q - Vector2i(2, 2), Vector2i(4, 4)).intersection(cadre)
			if r.has_area():
				img.fill_rect(r, couleurs[i % couleurs.size()])
		print("VUE | trajet « %s » : %s" % [nom, noms_c[i % 4]])
		i += 1
	for g in gens:
		if g is Node3D and is_instance_valid(g):
			var q: Vector2i = vers_ecran.call((g as Node3D).global_position)
			var r := Rect2i(q - Vector2i(6, 6), Vector2i(12, 12)).intersection(cadre)
			if r.has_area():
				img.fill_rect(r, Color(0.9, 0.0, 0.0))
	var d: Vector2i = vers_ecran.call(Vector3(86.0, 0.0, -15.0))
	var rd := Rect2i(d - Vector2i(5, 5), Vector2i(10, 10)).intersection(cadre)
	if rd.has_area():
		img.fill_rect(rd, Color(0.0, 0.2, 0.9))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(chemin.get_base_dir()))
	img.save_png(chemin)
	print("VUE | vue de dessus : %s, %d px par mètre, nord en haut (z négatif), est à droite (x positif) ; gris le décor entre 0,1 et 2,2 m, rouge les gens, bleu le départ" % [chemin, int(px)])


## Tourné vers [param point], W tenu, rien d'autre : "" arrivé à moins de 0,8 m, sinon ce qui
## l'arrête (le nœud, sa distance, sa hauteur) après 2 s sans avancer, ou au bout de [param limite] s.
func _aux_touches_vers(point: Vector3, limite: float) -> String:
	if not _heros_la():
		return "le héros n'est plus là"
	var t0 := _temps
	var avant := _joueur.global_position
	var immobile := 0.0
	_touche(KEY_W, true)
	while _temps - t0 < limite and _heros_la():
		var vers := point - _joueur.global_position
		if Vector2(vers.x, vers.z).length() < 1.0:
			_touche(KEY_W, false)
			_lacher_les_pivots()
			return ""
		# Trop de biais : il lâche W le temps de se tourner (sinon il tourne en rond autour du
		# point, 044268, le cercle du détour).
		var dans_l_axe := _orienter(vers)
		var ecart := absf(angle_difference(_pivot.rotation.y, atan2(-vers.x, -vers.z))) if _pivot != null else 0.0
		var w_tenu := dans_l_axe or ecart < 0.6
		if _traversee != "" and not _essai_marche and await _repondre_au_coup(null):
			continue
		_touche(KEY_W, w_tenu)
		await physics_frame
		_temps += 1.0 / 60.0
		if not _heros_la():
			break
		if _essai_marche:
			_trace_du_marche.append(_joueur.global_position)
			for k in _joueur.get_slide_collision_count():
				var choc := _joueur.get_slide_collision(k)
				var qui := choc.get_collider()
				if qui is Node and not _touches_du_marche.has(str((qui as Node).name)) and choc.get_position().y - _joueur.global_position.y > 0.05:
					_touches_du_marche[str((qui as Node).name)] = "à %.1f m du but, hauteur %.1f m, en %s" % [
						Vector2(_joueur.global_position.x - point.x, _joueur.global_position.z - point.z).length(),
						choc.get_position().y - _joueur.global_position.y, _arrondi(choc.get_position())]
		immobile = immobile + 1.0 / 60.0 if _joueur.global_position.distance_to(avant) < 0.02 and w_tenu else 0.0
		avant = _joueur.global_position
		if immobile > 2.0:
			break
	_touche(KEY_W, false)
	_lacher_les_pivots()
	if not _heros_la():
		return "le héros n'est plus là"
	return "vers %s : %s" % [_arrondi(point), _obstacle_vers(point)]




## essai_rampe : la rampe du phare se monte-t-elle à pied ? « /histoire 4 » (déclaré), posé à
## côté du pied de la rampe (déclaré), puis W, Espace et la souris seulement. NE PROUVE PAS LA QUÊTE.
func _essai_de_rampe() -> void:
	print("ESSAI CIBLÉ | rampe du phare | « /histoire 4 », puis posé à côté du pied de la rampe (lu dans phare.gd) ; ensuite rien que W, Espace, la souris | NE PROUVE PAS LA QUÊTE")
	var dit := _commande("/histoire 4")
	await _attendre_sans_veiller(4.0)
	if not _heros_la():
		await _attendre_la_carte()
	_histoire = root.get_node_or_null("Histoire")
	var phare := _noeud_au_script("histoire_acte1b/phare.gd")
	if phare == null or not "reglages" in phare:
		print("RAMPE | pas de phare sur la carte (/histoire 4 -> %s)" % dit.left(80))
		quit(1)
		return
	var rampe: Dictionary = phare.reglages["rampe"]
	var a := deg_to_rad(float(rampe["depart_deg"])) - 0.12
	var R := float(rampe["rayon_m"])
	var pres := phare.to_global(Vector3(cos(a), 0.0, sin(a)) * (R + 2.5))
	await _teleporter(_au_sol(pres))
	await _attendre(1.0)
	var ennemis := 0
	for e in get_nodes_in_group("ennemis"):
		if e is Node3D and is_instance_valid(e) and e.has_method("est_vivant") and e.est_vivant() and not _mannequin(e) and _distance(e) < 30.0:
			ennemis += 1
	var t0 := _temps
	_triches.clear()  # la pose du départ est déclarée ; ne comptent que les aides de la montée
	await _monter_ce_qui_se_monte(_histoire.deroulement, "04_le_phare/sommet")
	_lacher_tout()
	var la := phare.to_local(_joueur.global_position) if _heros_la() else Vector3.ZERO
	var poses := _triches.keys().filter(func(q: String) -> bool: return q.contains("déplacement direct"))
	var haut: bool = phare.has_method("au_sommet") and phare.au_sommet(la) and poses.is_empty()
	var texte := "RAMPE | %s | %d s | %.1f m sur %.1f | rampe %s | ennemis à 30 m : %d | aides du pilote en chemin : %s" % [
		"montée à pied" if haut else "PAS MONTÉE", roundi(_temps - t0), la.y, float(phare.hauteur),
		JSON.stringify(rampe), ennemis, ", ".join(PackedStringArray(_triches.keys())) if not _triches.is_empty() else "aucune"]
	print(texte)
	_noter(texte)
	quit(0 if haut else 1)


func _essai_de_combat() -> void:
	var quete := int(_essai_combat.get_slice(":", 0))
	_etape_d_arrivee = _essai_combat.get_slice(":", 1)
	_noter("ESSAI CIBLÉ : « /histoire %d » à chaque partie (commande déclarée : le héros du niveau de la quête %d) ; il joue sans autre aide jusqu'à l'étape %s ou la mort ; %d parties ; combat %s ; NE PROUVE PAS LA QUÊTE" % [
		quete, quete, _etape_d_arrivee, _parties, "ancien" if _combat_ancien else "du bon joueur"])
	var gagnees := 0
	var durees: Array = []
	var vies: Array = []
	for partie in _parties:
		var dit := _commande("/histoire %d" % quete)
		await _attendre_sans_veiller(4.0)
		if not _heros_la():
			await _attendre_la_carte()
		_histoire = root.get_node_or_null("Histoire")
		await _s_equiper_du_sac()
		await _placer_les_points()
		var debut := _temps
		var morts_avant := _morts_traversee
		var coups_avant := _coups_recus
		var esquives_avant := _esquives
		_noter("partie %d : /histoire %d -> %s ; niveau %d, arme « %s », vie %d ; bourse %d, sac : %s (ce que la commande lui donne, rien de plus)" % [
			partie + 1, quete, dit.left(80), _personnage().obtenir_niveau(), _personnage().equipement.obtenir("arme"),
			_personnage().obtenir_pv_max(), _joueur_commun.inventaire.pieces, str(_joueur_commun.inventaire.vers_dictionnaire()).left(300)])
		await _jouer_l_histoire()
		var gagnee: bool = _morts_traversee == morts_avant and is_instance_valid(_histoire) and _histoire.deroulement.cle_de_l_etape() == _etape_d_arrivee
		if _a_terre:
			await _se_relever()
		gagnees += 1 if gagnee else 0
		durees.append(_temps - debut)
		vies.append(_part_de_vie() if gagnee else 0.0)
		var texte := "COMBAT | partie %d sur %d | %s | %d s | vie %d %% | %d morts | %d coups reçus | %d esquives | étape %s" % [
			partie + 1, _parties, "gagnée" if gagnee else "perdue", roundi(_temps - debut), roundi(vies[-1] * 100),
			_morts_traversee - morts_avant, _coups_recus - coups_avant, _esquives - esquives_avant,
			_histoire.deroulement.cle_de_l_etape() if is_instance_valid(_histoire) else "?"]
		print(texte)
		_noter(texte)
		if _fini:
			break
	var somme_d := 0.0
	for x in durees:
		somme_d += x
	var somme_v := 0.0
	for x in vies:
		somme_v += x
	var resume := "COMBAT RÉSUMÉ | %s | combat %s | victoires %d sur %d | %d s en moyenne | vie restante %d %% en moyenne (perdues comptées 0) | %d commandes, toutes « /histoire %d »" % [
		_facon_nom, "ancien" if _combat_ancien else "du bon joueur", gagnees, durees.size(),
		roundi(somme_d / maxf(durees.size(), 1)), roundi(somme_v * 100 / maxf(vies.size(), 1)), _commandes, quete]
	print(resume)
	_noter(resume)
	_fini = true
	print("=== fini ===")
	quit(_code_de_sortie)


## Le PNJ du guide de l'histoire (personnages.json, « guide » : vrai), lu dans les données du jeu.
func _pnj_du_guide() -> String:
	var Recit = load("res://scripts/histoire/recit.gd")
	var personnages: Dictionary = Recit.personnages()
	for qui: String in personnages:
		if personnages[qui] is Dictionary and bool(personnages[qui].get("guide", false)):
			return Recit.pnj_de(qui)
	return ""


## Quête 3 : à qui ramener l'enfant, la première étape « parler » après l'étape en cours, lue dans la fiche.
func _pnj_a_qui_le_ramener() -> String:
	var Recit = load("res://scripts/histoire/recit.gd")
	var id_quete := _cle_en_cours.get_slice("/", 0)
	var apres := false
	for etape: Dictionary in Recit.quete(id_quete).get("etapes", []):
		if "%s/%s" % [id_quete, etape.get("id", "")] == _cle_en_cours:
			apres = true
		if apres and etape.get("type", "") == "parler":
			return Recit.pnj_de(str(etape.get("qui", "")))
	return ""


# --- Une chose prise sur le chemin (scripts/histoire/en_chemin.gd) ------------------------------

## Une chose en chemin qu'il ne fait pas : combien de secondes sur place avant que l'histoire continue
## sans elle (en_chemin.gd ; la maison de la quête 12 : « nuit_dans_s ») ; 0 si rien ne le dit.
func _attente_d_une_chose_laissee(etape: Dictionary) -> float:
	var regle: Dictionary = etape.get("en_chemin", {}) if etape.get("en_chemin") is Dictionary else {}
	var s := float(regle.get("laisse_apres_s", etape.get("nuit_dans_s", 0.0)))
	return s + 20.0 if s > 0.0 else 0.0


func _est_en_chemin(etape: Dictionary) -> bool:
	return str(etape.get("script", "")).ends_with("/en_chemin.gd") or etape.has("en_chemin")


## Ce que dit la phrase, comme un joueur : arrivé au lieu (le repère y menait), il se bat contre
## ce qui le garde, puis F devant (le loup à soigner, ce qui se prend) ; si l'étape ne passe pas,
## il continue sa route, comme un joueur pressé : vers le point « depasse » de la fiche.
func _chose_en_chemin(der, etape: Dictionary, cle: String) -> String:
	var regle: Dictionary = etape.get("en_chemin", {})
	var lieu: Array = etape.get("lieu", [])
	# « Ton sac est plein. Fais une place. » (en_chemin.gd, 060982) : ce que l'étape donne attend des cases.
	var dons: Dictionary = regle.get("donne", {})
	for fois in dons.size():
		if not dons.keys().any(func(c: String) -> bool: return not _joueur_commun.inventaire.peut_recevoir(c, int(dons[c]))):
			break
		if not await _jeter_une_pile():
			break
	if lieu.size() >= 3 and _traversee != "":
		# Où la fiche le dit (son journal le dit au joueur) : il y marche ; ceux qui gardent la
		# place, il les bat ; une bête à terre (loup_de_la_carte.gd), il va à côté (F ensuite).
		var ou := Vector3(float(lieu[0]), 0.0, float(lieu[2]))
		_noter("étape %s : il va où dit la fiche, %s" % [cle, ou])
		# Gardée (le loup : trois morts autour), il ne va pas les chercher : une étape en chemin
		# passe seule, et 043592 y a perdu trois héros neufs. Il ne se bat que s'ils le poursuivent.
		var gardes := 0
		for e in get_nodes_in_group("ennemis"):
			if e is Node3D and is_instance_valid(e) and e.has_method("est_vivant") and e.est_vivant() and not _mannequin(e) \
					and (e as Node3D).global_position.distance_to(ou) < 16.0:
				gardes += 1
		if gardes > 0:
			_noter("étape %s : %d gardien(s) autour : il ne s'y frotte pas, il passe à la suite" % [cle, gardes])
			await _se_defendre(null)
			var d0: Array = regle.get("depasse", [])
			if d0.size() >= 2:
				await _aller_au_point(Vector3(float(d0[0]), 0.0, float(d0[1])), float(d0[2]) * 0.5 if d0.size() > 2 else 10.0)
			return "chose prise sur le chemin : gardée, laissée"
		await _aller_au_point(ou, 3.0)
		for t: Node in get_nodes_in_group("tremplin"):
			if t is Node3D and is_instance_valid(t) and (t as Node3D).global_position.distance_to(ou) < 10.0 \
					and der.cle_de_l_etape() == cle and not _fini_sur_mort:
				_noter("étape %s : le souffle (%s) est là : il marche dedans" % [cle, t.name])
				await _aller_au_point((t as Node3D).global_position, 0.5)
				await _attendre(3.0)
				break
		var bete := _bete_a_terre(ou, 25.0)
		if bete != null and der.cle_de_l_etape() == cle:
			_noter("étape %s : une bête à terre, à %.1f m : il va à côté" % [cle, _distance(bete)])
			await _aller_vers(bete, 1.5, 20.0)
	for fois in 3:
		if der.cle_de_l_etape() != cle or _fini_sur_mort:
			return "chose prise sur le chemin : faite"
		await _se_defendre(null)
		await _appuyer(KEY_F)
		await _attendre(1.5)
	if der.cle_de_l_etape() != cle:
		return "chose prise sur le chemin : faite (F)"
	var d: Array = regle.get("depasse", [])
	if d.size() >= 2:
		_noter("étape %s : pas faite, il passe à la suite, vers %s" % [cle, d])
		await _aller_au_point(Vector3(float(d[0]), 0.0, float(d[1])), float(d[2]) * 0.5 if d.size() > 2 else 10.0)
		return "chose prise sur le chemin : laissée, il est passé à la suite (%s)" % ("passée" if der.cle_de_l_etape() != cle else "pas encore")
	return "chose prise sur le chemin : rien à faire de plus"


## La bête à terre qu'on relève (loup_de_la_carte.gd, son « loup »), à moins de [param rayon]
## m de [param ou] ; null s'il n'y en a pas, ou si elle est déjà debout.
func _bete_a_terre(ou: Vector3, rayon: float) -> Node3D:
	for n: Node in get_nodes_in_group("loup_de_la_carte"):
		var b: Variant = n.get("loup")
		if b is Node3D and is_instance_valid(b) and (b as Node3D).is_inside_tree() \
				and (b as Node3D).global_position.distance_to(ou) < rayon \
				and not (b.has_method("debout") and b.debout()):
			return b
	return null


# --- Les garde-fous : tourner en rond ----------------------------------------------------------

var _combats_contre := {}  # instance -> combats contre lui
var _laisses := {}         # instance -> laissé (dix combats sans qu'il meure)
var _nouveau_a := 0.0      # la dernière fois qu'il s'est passé quelque chose de neuf
var _pv_vu := 0            # la vie au dernier tour : si elle monte, c'est du neuf
var _ancre := Vector3.ZERO
var _cle_ancre := ""
var _tours := 0


## « TOURNE EN ROND | où | pourquoi » : il essaie autre chose ; la troisième fois, il s'arrête.
func _tourne_en_rond(ou: String, pourquoi: String) -> void:
	_tours += 1
	var texte := "TOURNE EN ROND | %s | %s | %d sur 3" % [ou, pourquoi, _tours]
	print(texte)
	if _journal != null:
		_journal.store_line(texte)
		_journal.flush()
	_noter(texte)
	if _tours >= 3 and _traversee != "":
		_arreter_tout("PILOTE", "tourne en rond trois fois, la dernière : %s, %s" % [ou, pourquoi])



# --- Acheter, porter le meilleur, éviter l'annonce au sol ---------------------------------------

const COURSES_LOIN_M := 260.0    # un marchand plus loin : il n'y va pas exprès
const COURSES_TOUS_LES_S := 600.0
const VIVRES_AU_MOINS := 5       # de quoi manger cinq fois, s'il a les pièces
var _courses_a := -1000.0
var _aux_courses := false


## Ce qu'il a pour se soigner dans son sac : portions à manger et potions de vie.
func _provisions() -> int:
	var hud := _hud()
	if hud == null:
		return 0
	var n := 0
	for c: Node in hud.grille_objets.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle != "" and c is Control and _soigne(cle, str((c as Control).tooltip_text)):
			n += maxi(1, int(c.get("quantite")) if c.get("quantite") != null else 1)
	return n


## Ce qui se mange dans le sac (sans les potions).
func _vivres() -> int:
	var hud := _hud()
	if hud == null:
		return 0
	var n := 0
	for c: Node in hud.grille_objets.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle != "" and c is Control and _soigne(cle, str((c as Control).tooltip_text)) and not cle.get_slice(":", 0).ends_with("potion_vie"):
			n += maxi(1, int(c.get("quantite")) if c.get("quantite") != null else 1)
	return n


func _soigne(cle: String, bulle: String) -> bool:
	var b := bulle.to_lower()
	return cle.get_slice(":", 0).ends_with("potion_vie") or b.contains("manger") or b.contains("nourriture")


## Les marchands de la carte (pnjs.json, « marchand » : vrai), du plus proche au plus loin.
func _marchands() -> Array:
	var ids := {}
	var donnees = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/pnjs.json"))
	if donnees is Array:
		for d in donnees:
			if d is Dictionary and bool(d.get("marchand", false)):
				ids[str(d.get("id", ""))] = true
	var L: Array = []
	for p: Node in get_nodes_in_group("pnj_amicaux"):
		if p is Node3D and (p as Node3D).is_inside_tree() and ids.has(str(p.get("id_pnj"))):
			L.append(p)
	L.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	return L


## Comme un joueur avant la suite : peu de provisions et des pièces, un marchand pas trop loin,
## il y marche, ouvre sa boutique d'un clic droit, achète à manger et à boire (et une pièce
## « mieux que ce que vous portez » s'il peut), puis porte le meilleur.
func _faire_les_courses(presse := false) -> void:
	if _fini_sur_mort or not _heros_la() or _joueur_commun == null or _aux_courses \
			or (not presse and _temps - _courses_a < COURSES_TOUS_LES_S):
		return
	var pieces: int = _joueur_commun.inventaire.pieces
	if not _courses_a_faire() or pieces < 120:  # le prix d'un pain
		return
	_aux_courses = true
	await _faire_les_courses_chez_les_marchands()
	_aux_courses = false


## Avant chaque quête : de quoi manger au moins cinq fois, et deux potions de vie.
func _courses_a_faire() -> bool:
	return _vivres() < VIVRES_AU_MOINS or _provisions() - _vivres() < 2


func _faire_les_courses_chez_les_marchands() -> void:
	# Seuls ceux dont le rayon a à manger et à boire (marchand.json, rayons : « tout ») ; pas
	# l'étal des armes ni celui des armures (043592 : il allait chez Isaure et Thibault).
	var rayons: Dictionary = {}
	var marchand_json: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/marchand.json"))
	if marchand_json is Dictionary:
		rayons = marchand_json.get("rayons", {})
	var marchands := _marchands().filter(func(m: Node3D) -> bool:
		var r: Array = rayons.get(str(m.get("id_pnj")), ["tout"])
		return _distance(m) < COURSES_LOIN_M and ("tout" in r or "consommable" in r or "nourriture" in r or "potion" in r))
	if marchands.is_empty():
		return
	_courses_a = _temps
	for m: Node3D in marchands.slice(0, 2):
		if not _courses_a_faire() or _joueur_commun.inventaire.pieces <= 0:
			break
		var id_m := str(m.get("id_pnj"))
		_noter("courses : %d pièces, %d provisions ; il va chez %s, à %.0f m" % [_joueur_commun.inventaire.pieces, _provisions(), id_m, _distance(m)])
		var blocages_avant := _blocages
		await _aller_vers(m, 2.2, 45.0)
		m = _retrouve(m, id_m)
		if m == null or _fini_sur_mort or _distance(m) > 3.5:
			# Une course ratée n'empêche jamais l'étape : il laisse, et passe à la suite.
			_noter("courses : pas arrivé chez %s (%s m, %d blocages) : il laisse les courses" % [id_m,
				"%.0f" % _distance(m) if m != null else "?", _blocages - blocages_avant])
			break
		var boutique := await _ouvrir_la_boutique(m, id_m)
		if boutique == null:
			continue
		var achats: PackedStringArray = []
		for fois in 12:
			var bouton := _article_a_prendre(boutique, achats)
			if bouton == null:
				break
			var avant: int = _joueur_commun.inventaire.pieces
			var cle := str(bouton.get_meta("cle"))
			await _defiler_jusqu_a(bouton)  # le pain est sous les potions : hors de la vue, le clic tombait à côté (045123)
			await _clic(bouton.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			await _attendre(0.3)
			if _joueur_commun.inventaire.pieces >= avant:
				break
			achats.append(cle)
		await _appuyer(KEY_ESCAPE)
		await _attendre(0.3)
		_noter("courses chez %s : acheté %s ; il reste %d pièces, %d provisions" % [id_m,
			", ".join(achats) if not achats.is_empty() else "rien", _joueur_commun.inventaire.pieces, _provisions()])
	await _porter_le_meilleur()


func _a_portee_de_parler(pnj_brut) -> bool:
	var pnj: Node3D = pnj_brut if is_instance_valid(pnj_brut) else null  # effacé : null, jamais une erreur à l'appel
	return is_instance_valid(pnj) and (not _dialogue.has_method("_a_portee") or _dialogue._a_portee(pnj))


## Hors de portée de « parler » : les huit côtés de [param pnj], à 2 m, le plus proche du héros
## d'abord ; il y va (10 s chacun au plus) et s'arrête dès qu'il est à portée.
func _faire_le_tour_pour_parler(pnj_brut, id_pnj: String) -> void:
	var pnj: Node3D = pnj_brut if is_instance_valid(pnj_brut) else null  # effacé : null, jamais une erreur à l'appel
	var cotes: Array = []
	for i in 8:
		cotes.append(pnj.global_position + Vector3(cos(i * TAU / 8.0), 0.0, sin(i * TAU / 8.0)) * 2.0)
	cotes.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_to(_joueur.global_position) < b.distance_to(_joueur.global_position))
	for c: Vector3 in cotes:
		if _fini_sur_mort or not _heros_la() or _a_portee_de_parler(pnj):
			break
		_noter("%s pas à portée, à %.1f m : il en fait le tour, par %s" % [id_pnj, _distance(pnj), _arrondi(c)])
		var balise := Node3D.new()
		_scene.add_child(balise)
		balise.global_position = c
		var depuis := _temps
		while _temps - depuis < 10.0 and not _fini_sur_mort and not _a_portee_de_parler(pnj) and _distance(balise) > 0.8:
			await _aller_vers(balise, 0.8, 2.0)
		if is_instance_valid(balise):  # partie avec l'ancienne carte
			balise.queue_free()
		pnj = _retrouve(pnj, id_pnj)
		if pnj == null:
			return


## Le devant de l'étal de [param id_pnj] (horloge_du_monde.json, pillage.etals), au sol ;
## Vector3.INF s'il n'a pas d'étal.
func _devant_de_l_etal(id_pnj: String) -> Vector3:
	var horloge: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/horloge_du_monde.json"))
	if not horloge is Dictionary:
		return Vector3.INF
	var etals: Dictionary = horloge.get("pillage", {}).get("etals", {})
	for nom: String in etals:
		var e: Dictionary = etals[nom]
		if str(e.get("marchand", "")) == id_pnj and e.get("devant") is Array and (e["devant"] as Array).size() >= 2:
			return _au_sol(Vector3(float(e["devant"][0]), 0.0, float(e["devant"][1])))
	return Vector3.INF


## La fenêtre du départ du train (fenetre_train.gd), ouverte par un clic droit sur le chauffeur :
## Échap, c'est « Rester ici ». Le voyage n'est pas dans l'histoire. Vrai s'il l'a refermée.
func _refuser_le_train(qui: String) -> bool:
	for n: Node in _scene.find_children("*", "CanvasLayer", true, false):
		if n.has_method("est_ouverte") and n.get("panneau") != null and n.est_ouverte():
			_noter("clic droit sur %s : la fenêtre du train s'ouvre ; il reste ici (Échap)" % qui)
			await _appuyer(KEY_ESCAPE)
			await _attendre(0.4)
			return true
	return false


## Comme un joueur : à portée de parler (il fait le tour s'il le faut), un clic droit sur lui,
## au corps puis sur le nom au-dessus de sa tête. S'il parle au lieu d'ouvrir son étal (il
## reprend le métier d'un mort, dialogue.gd _ouvrir_la_reprise), il clique « L'étal » ; si
## l'histoire l'attend, il le dit et laisse. Ce qui a raté est noté, avec ce que le clic touchait.
func _ouvrir_la_boutique(m_brut, id_m: String, cotes := 0) -> Control:
	var m: Node3D = m_brut if is_instance_valid(m_brut) else null  # effacé : null, jamais une erreur à l'appel
	if m == null:
		return null
	if not _a_portee_de_parler(m):
		await _faire_le_tour_pour_parler(m, id_m)
		m = _retrouve(m, id_m)
		if m == null:
			return null
	var histoire := root.get_node_or_null("Histoire")
	var touche := ""
	for hauteur: float in [1.2, 1.7, 2.4]:
		await _viser(m)
		var point := _camera.unproject_position(m.global_position + Vector3(0.0, hauteur, 0.0))
		var sous: Node = _dialogue.personnage_sous(point) if _dialogue != null and _dialogue.has_method("personnage_sous") else null
		touche = sous.name if sous != null else "rien"
		await _clic(point, MOUSE_BUTTON_RIGHT)
		await _attendre(0.6)
		var boutique := _boutique_ouverte()
		if boutique != null:
			return boutique
		if _dialogue != null and _dialogue.est_ouvert():
			var reprise = _dialogue.get("_reprise")
			if reprise is Array and not (reprise as Array).is_empty():
				for i in (reprise as Array).size():
					if str(reprise[i][1]) == "marchand" and i < 2:
						await _cliquer(_dialogue.bouton_accepter if i == 0 else _dialogue.bouton_refuser)
						await _attendre(0.6)
						boutique = _boutique_ouverte()
						if boutique != null:
							_noter("courses : %s reprend des métiers ; il clique « %s »" % [id_m, str(reprise[i][0])])
							return boutique
			var attendu: bool = histoire != null and histoire.has_method("attend") and histoire.attend(id_m)
			_noter("courses : %s parle au lieu d'ouvrir son étal (%s) : il laisse" % [id_m,
				"l'histoire l'attend d'abord" if attendu else "« %s »" % str(_dialogue.texte.text).left(80)])
			await _fermer_le_dialogue()
			return null
	_noter("courses : la boutique de %s ne s'ouvre pas (%.1f m, %s, le clic touchait %s)%s" % [id_m, _distance(m),
		"à portée" if _a_portee_de_parler(m) else "hors de portée", touche, " : il change de côté" if cotes < 3 else ""])
	if cotes < 3 and not _fini_sur_mort and _heros_la():
		# Un poteau, un mur dans le dos : la vue ne le montre pas d'ici. Un joueur fait deux pas.
		var a: float = atan2(_joueur.global_position.z - m.global_position.z, _joueur.global_position.x - m.global_position.x) + TAU / 4.0 * (1.0 if cotes % 2 == 0 else -1.0)
		var balise := Node3D.new()
		_scene.add_child(balise)
		balise.global_position = m.global_position + Vector3(cos(a), 0.0, sin(a)) * 2.4
		await _aller_vers(balise, 0.6, 5.0, true)
		if is_instance_valid(balise):  # partie avec l'ancienne carte
			balise.queue_free()
		return await _ouvrir_la_boutique(_retrouve(m, id_m), id_m, cotes + 1)
	return null


func _boutique_ouverte() -> Control:
	for n: Node in _scene.find_children("*", "", true, false):
		if n.has_method("est_ouvert") and (n.get("liste_stock") != null or n.get("rayon") != null) and n.est_ouvert():
			return n as Control if n is Control else (n.get("panneau") as Control)
	return null


## L'article à acheter : à manger (six au plus) et des potions de vie (quatre) d'abord,
## puis une pièce marquée « mieux » ; jamais trop cher, jamais une arme d'une autre façon.
func _article_a_prendre(boutique: Control, deja: PackedStringArray) -> Button:
	var mieux: Button = null
	var vivre: Button = null
	var fiole: Button = null
	for b: Node in boutique.find_children("*", "Button", true, false):
		var bouton := b as Button
		if bouton == null or not bouton.is_visible_in_tree() or bouton.disabled or not bouton.has_meta("cle") \
				or not bouton.has_meta("prix") or bool(bouton.get_meta("trop_cher", false)):
			continue
		var cle := str(bouton.get_meta("cle"))
		var bulle := str(bouton.tooltip_text)
		if _soigne(cle, bulle + " " + bouton.text):
			var potion := cle.get_slice(":", 0).ends_with("potion_vie")
			if not potion and _vivres() < VIVRES_AU_MOINS + 1 and deja.count(cle) < 8:
				# À manger d'abord, la moins chère : une portion rend toute la vie, une potion non
				# (044734 : toutes ses pièces en potions, rien à manger).
				if vivre == null or int(bouton.get_meta("prix")) < int(vivre.get_meta("prix")):
					vivre = bouton
			elif potion and _provisions() - _vivres() < 4 and fiole == null:
				fiole = bouton
			continue
		if mieux == null and bool(bouton.get_meta("mieux", false)) and not cle in deja and _arme_permise(cle):
			mieux = bouton
	return vivre if vivre != null else fiole if fiole != null else mieux


## Une arme d'une autre famille que la façon (l'arbalète garde l'arbalète) n'est pas pour lui.
func _arme_permise(cle: String) -> bool:
	if not _est_une_arme(cle):
		return true
	match _facon_nom:
		"arbalete": return cle.begins_with("arbalete")
		"arc": return cle.begins_with("arc")
		"epee": return _est_de_melee(cle)
	return true


# --- Le coffre personnel (coffre_personnel.gd) : ce qui reste après la mort -----------------------

const COFFRE_TOUS_LES_S := 600.0
var _coffre_a := -1000.0
var _morts_au_coffre := 0


## Comme un joueur : à pied au coffre de la grande tour, F (ou clic droit), la fenêtre ouverte ;
## un clic droit sur une case l'envoie de l'autre côté (fenetre_coffre.gd). Après une mort il
## y reprend une arme de sa façon, ce qui vaut mieux que ce qu'il porte, et des provisions ; il y
## laisse ce qu'il a en double : une arme, une pièce d'armure, les provisions au-delà de six.
func _passer_au_coffre() -> void:
	if _traversee == "" or _fini_sur_mort or not _heros_la() or _temps - _coffre_a < COFFRE_TOUS_LES_S:
		return
	var coffre := _noeud_au_script("/coffre_personnel.gd")
	var apres_une_mort := _morts_traversee > _morts_au_coffre
	if not apres_une_mort:
		return  # y ranger ses doubles ne sert qu'au héros suivant : une minute perdue par quête
	if coffre == null or _distance(coffre) > 260.0:
		return
	_coffre_a = _temps
	_noter("coffre personnel, à %.0f m%s : il y va" % [_distance(coffre), " (après la mort n° %d)" % _morts_traversee if apres_une_mort else ""])
	await _aller_vers(coffre, 1.6, 45.0)  # renonce après 45 s, comme pour les courses
	if _fini_sur_mort or _distance(coffre) > 2.6:
		_noter("coffre personnel : pas arrivé (%.1f m) : il laisse" % _distance(coffre))
		return
	var fen = coffre.get("fenetre")
	await _viser(coffre)
	await _appuyer(KEY_F)
	await _attendre(0.5)
	if fen == null or not fen.est_ouverte():
		await _clic(_camera.unproject_position(coffre.global_position + Vector3.UP * 0.5), MOUSE_BUTTON_RIGHT)
		await _attendre(0.5)
	fen = coffre.get("fenetre")
	if fen == null or not fen.est_ouverte():
		_noter("coffre personnel : la fenêtre ne s'ouvre pas (F puis clic droit)")
		return
	_morts_au_coffre = _morts_traversee
	var repris: PackedStringArray = []
	var laisses: PackedStringArray = []
	for fois in 16:
		var c: Control = _case_du_coffre(fen.grille_coffre, true, repris)
		if c == null:
			break
		repris.append(str(c.get("cle")))
		await _clic(c.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _attendre(0.3)
	for fois in 8:
		var c: Control = _case_du_coffre(fen.grille_sac, false, laisses)
		if c == null:
			break
		laisses.append(str(c.get("cle")))
		await _clic(c.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await _attendre(0.3)
	await _appuyer(KEY_ESCAPE)
	await _attendre(0.3)
	_noter("coffre personnel : repris %s ; laissé %s ; %d provisions au sac" % [", ".join(repris) if not repris.is_empty() else "rien",
		", ".join(laisses) if not laisses.is_empty() else "rien", _provisions()])


## La case à envoyer : du coffre ([param reprendre]) ce qui sert, du sac ce qui est en double.
func _case_du_coffre(grille: Control, reprendre: bool, deja: PackedStringArray) -> Control:
	if grille == null:
		return null
	var armes_au_sac := 0
	var pieces_au_sac := 0
	if not reprendre:
		for n: Node in grille.get_children():
			var k := str(n.get("cle")) if n.get("cle") != null else ""
			if k == "":
				continue
			if _est_une_arme(k) and _arme_permise(k):
				armes_au_sac += 1
			elif str(Catalogue.obtenir_objet(k.get_slice(":", 0)).get("emplacement", "")) != "":
				pieces_au_sac += 1
	for n: Node in grille.get_children():
		var cle := str(n.get("cle")) if n.get("cle") != null else ""
		if cle == "" or not n is Control or cle in deja or not (n as Control).is_visible_in_tree():
			continue
		var bulle := str((n as Control).tooltip_text)
		var place := str(Catalogue.obtenir_objet(cle.get_slice(":", 0)).get("emplacement", ""))
		if reprendre:
			var tenue := str(_personnage().equipement.obtenir("arme"))
			if _est_une_arme(cle) and _arme_permise(cle) and (not _arme_permise(tenue) or tenue == "" or _vaut_mieux(cle)):
				return n
			if place != "" and not _est_une_arme(cle) and _vaut_mieux(cle):
				return n
			if _soigne(cle, bulle) and _provisions() < 6:
				return n
		else:
			if _est_une_arme(cle) and _arme_permise(cle) and armes_au_sac >= 1 and str(_personnage().equipement.obtenir("arme")) != "":
				return n  # une arme de réserve : le héros suivant la reprendra
			if place != "" and not _est_une_arme(cle) and pieces_au_sac >= 1 and not _vaut_mieux(cle):
				return n
			var q := maxi(1, int(n.get("quantite")) if n.get("quantite") != null else 1)
			if _soigne(cle, bulle) and _provisions() - q >= 6:
				return n  # en réserve, sans descendre sous six au sac
	return null


## Mieux que ce qu'il porte : la même lecture que la boutique (rayon_marchand.gd, _vaut_mieux).
func _vaut_mieux(cle: String) -> bool:
	var Car = load("res://scripts/caracteristiques.gd")
	var J := root.get_node_or_null("Joueur")
	if J != null and Car != null and Car.actif() and J.has_method("comparer"):
		return Car.avis(J.comparer(cle).get("ecarts", {})) == "mieux"
	var B = load("res://scripts/butin.gd")
	var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
	for place in Equipement.emplacements_pour(sorte):
		if B.force(cle) > B.force(str(_personnage().equipement.obtenir(place))):
			return true
	return false


## B, un clic droit sur chaque pièce du sac qui vaut mieux que ce qu'il porte, B.
func _porter_le_meilleur() -> void:
	var hud := _hud()
	if hud == null or _fini_sur_mort or not _heros_la() or _temps - _coup_recu_a < 4.0:
		return
	var a_prendre: Array = []
	for c: Node in hud.grille_objets.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle != "" and c is Control and str((c as Control).tooltip_text).contains("équiper") and _arme_permise(cle) \
				and not cle.begins_with("longue_vue") and not _garde_son_armure(cle) and _vaut_mieux(cle):
			a_prendre.append(cle)
	if a_prendre.is_empty():
		return
	await _appuyer(KEY_B)
	await _attendre(0.3)
	var pris: PackedStringArray = []
	for cle: String in a_prendre:
		for c: Node in hud.grille_objets.get_children():
			if str(c.get("cle")) == cle and c is Control:
				await _clic((c as Control).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
				await _attendre(0.2)
				pris.append(cle)
				break
	await _appuyer(KEY_B)
	_noter("porte le meilleur : %s (niveau %d)" % [", ".join(pris), _personnage().obtenir_niveau()])


## Dans une annonce au sol (groupe « annonce_sol », effets_danger.gd) : le sens pour en sortir, ou ZERO.
func _sortie_d_annonce() -> Vector3:
	if not _heros_la():
		return Vector3.ZERO
	var ici := _joueur.global_position
	for z: Node in get_nodes_in_group("annonce_sol"):
		var m := z as MeshInstance3D
		if m == null or not m.is_inside_tree() or not m.visible or m.mesh == null:
			continue
		var boite := m.global_transform * m.get_aabb()
		if ici.x > boite.position.x and ici.x < boite.end.x and ici.z > boite.position.z and ici.z < boite.end.z:
			var dehors := ici - boite.get_center()
			dehors.y = 0.0
			return dehors.normalized() if dehors.length() > 0.1 else -_joueur.global_transform.basis.z
	return Vector3.ZERO


## Sortir de l'annonce au sol : un pas de côté ou en arrière, selon où est le dehors, 1,5 s au plus.
func _sortir_de_l_annonce(dehors: Vector3) -> void:
	var droite := _pivot.global_transform.basis.x if is_instance_valid(_pivot) else Vector3.RIGHT
	var devant := -_pivot.global_transform.basis.z if is_instance_valid(_pivot) else Vector3.FORWARD
	var touches: Array = [KEY_E if dehors.dot(droite) > 0.0 else KEY_Q]
	touches.append(KEY_W if dehors.dot(devant) > 0.3 else KEY_S)
	_tenir_seulement(touches)
	var depuis := _temps
	while _temps - depuis < 1.5 and _sortie_d_annonce() != Vector3.ZERO and not _fini_sur_mort:
		await physics_frame
	_tenir_seulement([])
	_annonces_evitees += 1
	if _annonces_evitees <= 5 or _annonces_evitees % 10 == 0:
		_noter("annonce au sol : il en sort (%d fois)" % _annonces_evitees)


var _annonces_evitees := 0
