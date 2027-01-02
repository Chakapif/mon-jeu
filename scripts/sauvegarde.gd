extends Node
## =============================================================================
## sauvegarde.gd — Lecture et écriture de la sauvegarde (user://sauvegarde.json)
## =============================================================================
## Sérialise la position du joueur et TOUT son Joueur (joueur.gd, qui
## contient lui-même son Personnage, son inventaire et ses quêtes). Ne
## connaît rien du nœud Player ni de la scène 3D : juste une position
## (Vector3) et un Joueur.
##
## Gère proprement :
##   - l'absence de sauvegarde (premier lancement) ;
##   - un fichier corrompu ou illisible (jamais de plantage) ;
##   - un numéro de version, pour refuser (ou migrer un jour) une
##     sauvegarde d'un ancien format ;
##   - une écriture sûre (fichier temporaire relu puis renommé) : coupure ou
##     disque plein laissent l'ancienne sauvegarde intacte ;
##   - un fichier refusé ou en partie abîmé, dont une copie "*.abime-*" est
##     toujours gardée.
##
## Le fichier sépare deux choses :
##   "partie" : la partie en cours (position, personnage, sac, quêtes, dégâts du
##              château) ;
##   "compte" : ce qui reste d'une partie à l'autre, même quand la mort fait tout
##              perdre : le coffre personnel, les arbres de talents, les fantômes
##              (registre_fantomes.gd). Le reste est recopié tel quel à chaque écriture.
##              Avec "coffre_perdu_a_la_mort", seul COMPTE_GARDE reste.
## Un système qui a quelque chose à garder n'écrit rien ici : il range son morceau
## avec ranger() (voir « Les morceaux des systèmes », plus bas).
## Sac et coffre s'écrivent ensemble : un objet passé de l'un à l'autre n'est
## jamais enregistré deux fois, ni perdu.
##
## Enregistré en autoload sous le nom "Sauvegarde" (voir project.godot).
##
## Chaque carte a son fichier (scripts/cartes.gd) : on ne passe jamais de
## butin ni de niveaux de l'une à l'autre.
##
## SAUVEGARDE AUTOMATIQUE : la partie est relue à l'ouverture d'une carte, avant
## que ses nœuds soient prêts, puis écrite chaque minute, à la mort, à chaque niveau, en quittant, et à
## chaque appel de demander_sauvegarde() (butin, achats, quêtes) :
##     get_node("/root/Sauvegarde").demander_sauvegarde()
## Rien n'est écrit tant que main.gd n'a pas appelé suivre().
##
## Arguments (après "--") :
##   --nouvelle-partie     ni lecture ni écriture : la sauvegarde reste intacte
##   --sauvegarde=CHEMIN   autre fichier (seul moyen d'activer en --headless) :
##                         celui de la carte d'essai ; la carte de jeu y ajoute "_jeu"
##   --decouverte          toutes les parties à part, dans user://decouverte
## En --headless ou avec --scenario=, la sauvegarde automatique est coupée.

const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const Fantomes := preload("res://scripts/registre_fantomes.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const Etalement := preload("res://scripts/etalement.gd")
## Au plus, en images de physique, l'attente des lieux qui se posent après le héros.
const LIEUX_A_POSER_MAX := 3600
const FormesGardees := preload("res://scripts/formes_gardees.gd")
const HistoireDuCompte := preload("res://scripts/histoire/histoire_du_compte.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")
const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")
const SurPlace := preload("res://scripts/histoire/relever_sur_place.gd")

const VOISINE_M := 6.0  # une place enregistrée dans le décor se remplace par une autre, à cette distance au plus
const CHEMIN_SAUVEGARDE := "user://sauvegarde.json"

## Version du format de sauvegarde. À incrémenter dès que la structure du
## fichier change, pour pouvoir détecter (et migrer, un jour) les anciennes
## sauvegardes au lieu de les lire à l'aveugle.
##   1 : format d'origine
##   2 : ajout de la classe du personnage et du type des capacités
##   3 : ajout de l'expérience
##   4 : les capacités ne sont plus que des identifiants ; le sac et
##       l'équipement contiennent des identifiants d'objets, plus des noms
##   5 : "position" et "joueur" passent dans "partie" ; ajout de "compte"
##   6 : les objets de qualité ont une tendance ("epee:rare:25:force"). Écrite
##       seulement avec les caractéristiques : ailleurs, c'est encore la 5
const VERSION_SAUVEGARDE := 5
const VERSION_TENDANCES := 6
## Les versions 1 à 4 se lisent encore : les champs absents prennent une valeur
## sûre (voir Personnage.charger_dictionnaire) et le reste est converti par
## _convertir ci-dessous.
const VERSION_MINIMALE := 1

## Fichier lu et écrit. Les tests le changent AVANT tout accès, pour ne jamais
## toucher à la partie du joueur.
var chemin: String = CHEMIN_SAUVEGARDE

const INTERVALLE_AUTO := 60.0  # secondes
const COMPTE_GARDE := ["record_vagues"]

## Types attendus dans la section "joueur" (JSON : tout nombre est un float).
const FORME_JOUEUR := {
	"personnage": {
		"nom": TYPE_STRING, "classe": TYPE_STRING,
		"niveau": TYPE_FLOAT, "experience": TYPE_FLOAT,
		"points_de_vie": TYPE_FLOAT, "points_de_vie_max": TYPE_FLOAT,
		"mana": TYPE_FLOAT, "mana_max": TYPE_FLOAT,
		"equipement": {"*": TYPE_STRING},
		"sorts": {"connus": [], "barre": [], "hors_barre": []},
	},
	"inventaire": {"*": TYPE_FLOAT},
	"pieces": TYPE_FLOAT,
	"vague": TYPE_FLOAT,
	"barre_objets": [],
	"talents": {"version": TYPE_FLOAT, "rangs": {"*": TYPE_FLOAT}, "barres": {"*": []}, "perdus": [], "places": {"*": TYPE_FLOAT}},
	"cadeaux": [],
	"proteges": [],
	"attentes": {"*": TYPE_FLOAT},
	"combat": {"recharges": {"*": TYPE_FLOAT}, "jauge": TYPE_FLOAT, "boule": TYPE_FLOAT, "coups": TYPE_FLOAT},
	"marchand": {"cycle": TYPE_FLOAT, "stock": {"*": TYPE_FLOAT}},
	"larcin": {"cle": TYPE_STRING, "quantite": TYPE_FLOAT, "pieces": TYPE_FLOAT},
	"ameliorations": {"acquises": {"*": TYPE_FLOAT}, "paliers_choisis": TYPE_FLOAT, "offerts": TYPE_FLOAT,
		"prises": [], "en_attente": [], "usees": {"*": TYPE_FLOAT}},
	"style": {"depart_donne": TYPE_BOOL, "tenue_trouvee": TYPE_BOOL, "bisous": TYPE_FLOAT,
		"recompenses_dues": TYPE_FLOAT, "barre": TYPE_BOOL, "sorts_vus": []},
	"quetes": {"*": {
		"id": TYPE_STRING, "nombre_etapes": TYPE_FLOAT, "etape_actuelle": TYPE_FLOAT,
		"statut": TYPE_FLOAT, "recompense_donnee": TYPE_BOOL, "fois_rendue": TYPE_FLOAT,
		"attend_reponse": TYPE_BOOL,
	}},
}
const SUFFIXE_SECOURS := ".precedent"
const SUFFIXE_COPIE := ".avant-assistant-"  # puis l'heure ; voir copier_la_partie()
const COPIES_GARDEES := 10
const SUFFIXE_AUTO := ".copie-"  # puis l'heure et la raison ; voir garder_une_copie()
const COPIES_AUTO := 5
const SAUVEGARDE_MAX_MS := 100

## Vrai si la partie se lit et s'écrit toute seule.
var actif := false
# Le fichier lu est abîmé et sa copie a raté : rien ne l'écrase tant qu'elle manque.
var _original_a_copier := false

## Émis quand la partie en cours vient d'être écrite (exemplaires.gd s'écrit avec elle).
signal partie_ecrite

## Émis quand une partie finit et que tout va être perdu, avant toute écriture : ce qui
## doit en rester se note encore dans compte.
signal partie_finie

## Émis à la mort qui fait tout perdre, la partie neuve déjà écrite. Le Joueur garde
## encore ses valeurs.
signal partie_perdue

## Émis avant de quitter ou de recharger la carte : un essai en cours rend au
## joueur son état d'avant (gestes_boss.gd).
signal bientot_fermee

## Émis quand une nouvelle manche commence, après une partie perdue.
signal manche_commencee(numero: int)

## Émis à la mort qui fait tout perdre, avant d'écrire la partie neuve : un morceau
## du compte peut encore retenir ce héros (son nom sur un mur…). [param joueur] : intact.
signal heros_tombe(joueur: Node)

## La carte ouverte (clé de cartes.gd), "" sur l'accueil.
var carte := ""
## Numéros de manche, un par carte. Rien sans fenêtre, sauf si un test le dit : le
## carnet du joueur n'est ni lu ni écrit (#269).
var chemin_carnet := "" if DisplayServer.get_name() == "headless" else "user://manches.cfg"

## Le coffre personnel (scenes/coffre_personnel.tscn) : gardé d'une partie à
## l'autre, même quand la mort efface tout le reste.
var coffre := Inventaire.new("coffre_personnel_cases")
## Les objets jetés (objets_au_sol.gd) : {"cle", "quantite", "position": [x, y, z]}.
## Ils font partie de la partie, comme le sac, et s'écrivent avec lui.
var au_sol: Array = []
## Les dégâts du château (chateau_cassable.gd), dans la partie eux aussi :
## {"murs": {nom du pan: [coups à gauche, à droite]}, "portes": {nom: {"coups", "ouverte"}}}.
var chateau := {}
## Où en est chaque lieu vivant (lieux/lieu_vivant.gd) : id -> {"etape", "memoire"}. Dans
## la partie, donc perdu avec elle.
var lieux: Dictionary = {}
## Les coffres vidés (coffre.gd) : chemin du coffre -> secondes avant qu'il se remplisse. Dans
## la partie, donc perdu avec elle.
var coffres: Dictionary = {}
## Ce qui reste d'autre entre deux parties : la mort n'y touche jamais. Le
## modifier, puis demander_sauvegarde(). Rien ne l'utilise encore.
var compte: Dictionary = {}
## Vrai de _recharger() à la réouverture de la même carte.
var rechargement := false
## Vrai pendant le combat final (combat_final.gd) et l'assaut du grand siège (nuit.gd) : la
## partie s'écrit avec une marque. Relue au lancement, même après une coupure, elle compte comme une mort.
var quitter_tue := false
## La partie d'après une mort qui fait refaire la quête (revenir_au_chateau()), jusqu'à recommencer() :
## {"joueur", "lieux", "chateau", "position", "actif"}. Vide le reste du temps.
var _a_relever := {}
## Vrai si la partie relue portait la marque : la mort est payée, il reste à le dire.
var mort_en_quittant := false
## Vrai dès que le joueur ferme la carte ou le jeu lui-même. Sans cela, un arrêt brutal (panne,
## coupure, plantage) pendant le combat final ne coûte rien : ce n'est pas lui qui a fui.
var _part_expres := false
## Les objets dont la relecture a refait la clé : l'ancienne -> la nouvelle. Leur fiche
## les suit (exemplaires.gd).
var cles_refaites := {}

var _automatique := false  # vrai : ouvrir une carte lit et écrit sa partie
var _autre_chemin := ""    # --sauvegarde=
var _corps: CharacterBody3D
var _position_relue = null  # Vector3 à rendre au joueur, ou null
var _batiment_deplace := false  # suivre_le_batiment() : ses murs n'existent qu'à l'image suivante
var _ou_il_volait := Vector3.INF  # carte rechargée en plein vol : là où il était
var _demandee := false
var _suspendue := false
var _minuterie: Timer


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	var scenario := false
	for argument in arguments:
		if argument.begins_with("--sauvegarde="):
			_autre_chemin = argument.substr("--sauvegarde=".length())
		scenario = scenario or argument.begins_with("--scenario=")
	if _autre_chemin == "" and PartieDecouverte.demandee():
		DirAccess.make_dir_recursive_absolute(PartieDecouverte.dossier)
		_autre_chemin = PartieDecouverte.chemin("libre.json")
		if chemin_carnet != "":
			chemin_carnet = PartieDecouverte.chemin("manches.cfg")
	if _autre_chemin != "":
		chemin = _autre_chemin

	_minuterie = Timer.new()
	_minuterie.wait_time = INTERVALLE_AUTO
	_minuterie.timeout.connect(demander_sauvegarde)
	add_child(_minuterie)

	_automatique = not arguments.has("--nouvelle-partie") \
		and (_autre_chemin != "" or (DisplayServer.get_name() != "headless" and not scenario))


## Fichier de la partie d'une carte (clé de cartes.gd).
func chemin_de(carte: String) -> String:
	if PartieDecouverte.en_cours:
		return PartieDecouverte.chemin("partie%s.json" % Cartes.CARTES[carte]["suffixe"])  # jamais celle du joueur
	if _autre_chemin == "":
		return Cartes.CARTES[carte]["sauvegarde"]
	var suffixe: String = Cartes.CARTES[carte]["suffixe"]
	return "%s%s.%s" % [_autre_chemin.get_basename(), suffixe, _autre_chemin.get_extension()]


## Appelé par main.gd quand la scène d'une carte entre dans l'arbre. Sans
## sauvegarde automatique (tests, --headless), ne fait rien.
func ouvrir_carte(nom: String) -> void:
	carte = nom
	if not en_visite():
		visite = {}
	rechargement = false
	get_node("/root/Debug").noter("carte", "ouverte : %s" % nom)
	if not _automatique:
		return
	chemin = chemin_de(visite.get("de", nom))
	demarrer()
	if en_visite():
		_position_relue = null  # sa place est sur l'autre carte
		visite["garde"] = {"au_sol": au_sol, "chateau": chateau, "lieux": lieux, "coffres": coffres}
		_vider_la_carte()


# --- Le même héros sur une autre carte ----------------------------------------
# Le vrai siège : le héros quitte sa carte pour une autre, et sa partie le suit. Tout s'écrit
# dans le même fichier : ce qu'il gagne, et sa mort. Sa carte l'attend telle quelle (objets au
# sol, château, lieux, coffres), et il y revient là où il l'a quittée. Ce qu'il jette là-bas y reste.

## {"de", "vers" : les cartes ; "position", "depart" : où il était, où l'on commence ;
## "garde" : ce qui attend sur sa carte}. Vide : il est chez lui.
var visite := {}


func en_visite() -> bool:
	return visite.get("vers", "") == carte and carte != ""


## Faux, sans rien faire : en pleine mort, ou pendant un combat qu'on ne quitte pas.
func partir_en_visite(vers: String) -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null or quitter_tue or en_visite() or heros.get_node("RetourAuSpawn").en_cours():
		return false
	var ici := _ou_reprendre() if actif else heros.global_position
	var point := heros.get_parent().get_node_or_null("SpawnPoint") as Node3D
	conclure()
	visite = {"de": carte, "vers": vers, "position": ici, "depart": point.global_position if point != null else ici, "garde": {}}
	get_node("/root/Debug").noter("carte", "il part de %s pour %s, avec sa partie" % [carte, vers])
	get_tree().paused = false
	Cartes.aller(get_tree(), Cartes.CARTES[vers]["scene"])
	return true


# Ce que la carte garde : pendant une visite, celui de sa carte à lui.
func _de_sa_carte(quoi: String) -> Variant:
	return visite["garde"][quoi] if visite.get("garde", {}).has(quoi) else get(quoi)


## --- Tout perdre à la mort -------------------------------------------------
## Système "tout_perdu_a_la_mort" de data/systemes.json : partie neuve, carte
## rechargée. Seul "compte" reste, et avec "coffre_perdu_a_la_mort", seulement ce que
## nomme COMPTE_GARDE.

func tout_perdu() -> bool:
	return Catalogue.systeme_actif("tout_perdu_a_la_mort")


## Numéro de la manche en cours : 1 au départ, un de plus après chaque partie
## perdue. Une valeur par carte.
func manche() -> int:
	return int(_carnet().get_value("manches", visite.get("de", carte), 1))


## À la mort : remplace la partie écrite par une partie neuve, au point
## [param depart], si le réglage le demande, et le dit. Fermer le jeu ensuite n'y
## change rien. Rien n'est plus écrit jusqu'à recommencer(). Le Joueur en mémoire
## garde ses valeurs : l'écran de fin les montre. [param lieu] : là où il est tombé,
## son fantôme y attendra. Tombé dans un autre monde, il attendra là d'où il y est parti.
func perdre_la_partie(depart: Vector3, lieu := Vector3.INF) -> bool:
	if not tout_perdu() or _mort_gratuite():
		return false
	if en_visite():
		depart = visite["depart"]
		lieu = visite["position"]
	garder_une_copie("mort")
	partie_finie.emit()  # avant de copier le compte : un record s'y écrit
	var coffre_perdu := Catalogue.systeme_actif("coffre_perdu_a_la_mort")
	var compte_d_avant := _compte_a_ecrire()
	var au_coffre := coffre.vers_dictionnaire()
	if coffre_perdu:
		_vider_le_compte()
	var voyage := _voyage()
	Fantomes.retenir(compte, get_node("/root/Joueur"), lieu if voyage == null else voyage.place_de_depart(),
		"" if voyage == null else voyage.nom)  # s'écrit avec la partie neuve
	HistoireDuCompte.retenir(compte, get_node("/root/Joueur"), manche())  # le mur des noms
	heros_tombe.emit(get_node("/root/Joueur"))
	if actif:
		quitter_tue = false  # il est déjà mort : la partie neuve ne paie pas
		var jetes := au_sol
		var degats := chateau
		var visites := lieux
		var vides := coffres
		var garde: Dictionary = visite.get("garde", {})
		_vider_la_carte()
		if en_visite():
			visite["garde"] = {}
		var neuf := Joueur.new()
		# Le coffre reste : ce qu'il contient reste aussi protégé de la vente.
		neuf.inventaire.proteges = get_node("/root/Joueur").inventaire.proteges.filter(
			func(cle: String) -> bool: return coffre.possede(cle))
		# Ce qui attend sur le corps d'un voleur tué n'était plus sur le héros : il l'aura.
		var larcin: RefCounted = get_node("/root/Joueur").larcin
		if larcin.corps != 0:
			neuf.larcin.charger_dictionnaire(larcin.vers_dictionnaire())
		var ecrite := sauvegarder(depart, neuf)  # le compte part avec, coffre compris
		neuf.free()
		if not ecrite:
			au_sol = jetes
			chateau = degats
			lieux = visites
			coffres = vides
			if en_visite():
				visite["garde"] = garde
			_lire_compte(compte_d_avant)
			push_warning("sauvegarde.gd : partie neuve non écrite, rien n'est perdu")
			return false
		_remplacer_le_secours()
		actif = false
		_minuterie.stop()
	if coffre_perdu:
		for cle: String in au_coffre:
			get_node("/root/Debug").noter_objet("perdu", cle, au_coffre[cle], "dans le coffre personnel")
	partie_perdue.emit()
	return true


func _mort_gratuite() -> bool:
	var abri := RetourSur.de(self)
	if get_tree().get_first_node_in_group("mort_gratuite") == null and (abri == null or not abri.mort_gratuite()):
		return false
	get_node("/root/Debug").noter("sécurité", "mort pendant un essai ou juste après : rien n'est perdu")
	return true


## --- Refaire la quête après une mort ----------------------------------------
## Système "quete_refaite_a_la_mort" (histoire/refaire_la_quete.gd, data/mort.json) : le même héros, au
## château, la quête en cours à sa première étape. « tout_perdu_a_la_mort » passe avant lui.

func quete_refaite() -> bool:
	return not tout_perdu() and Refaire.actif()


## Ce qu'une quête retient du monde quand elle commence (deroulement.gd). Des copies en sont faites.
func monde_de_la_partie() -> Dictionary:
	return {"lieux": _de_sa_carte("lieux"), "chateau": _de_sa_carte("chateau")}


## À la mort : écrit tout de suite la partie telle qu'elle sera au réveil. Fermer le jeu ensuite n'y
## change rien, et rien n'est plus écrit jusqu'à recommencer(). Le Joueur en mémoire ne change pas : la
## carte tourne encore. [param depart] : où il se relève sur une carte sans château.
func revenir_au_chateau(depart: Vector3) -> bool:
	if not quete_refaite() or _mort_gratuite():
		return false
	garder_une_copie("mort")
	var joueur: Joueur = get_node("/root/Joueur")
	var apres := _refaire_la_quete(joueur, "mort")
	apres["position"] = ou_se_relever(depart)
	apres["actif"] = actif
	quitter_tue = false  # il est déjà mort : il ne paie pas deux fois
	var tout := _tout_a_ecrire(apres["position"], joueur, {"joueur": apres["joueur"], "lieux": apres["lieux"], "chateau": apres["chateau"]})
	apres["photo"] = JSON.parse_string(JSON.stringify(tout))  # comme relue du fichier, et rien ne la change ensuite
	# Relue pendant le jeu : à 0, sa vie annoncerait une seconde mort à tous ceux qui l'écoutent.
	var lui: Dictionary = apres["photo"]["partie"]["joueur"]["personnage"]
	lui["points_de_vie"] = lui["points_de_vie_max"]
	if actif:
		if not _ecrire(tout):
			push_warning("sauvegarde.gd : la partie d'après la mort n'est pas écrite")
		actif = false
		_minuterie.stop()
	_a_relever = apres
	return true


## Au château de sa carte (data/mort.json), sinon à [param depart].
func ou_se_relever(depart: Vector3) -> Vector3:
	var place: Variant = RetourAuSpawn.regles()["chateau"].get(visite.get("de", carte))
	if place is Array:
		return Vector3(place[0], place[1], place[2])
	return visite["depart"] if en_visite() else depart


# Pour une partie qu'on relit : null, c'est le point de départ de la carte.
func _au_chateau_sinon_au_depart() -> Variant:
	var place := ou_se_relever(Vector3.INF) if quete_refaite() else Vector3.INF
	return place if place.is_finite() else null


# {"joueur", "lieux", "chateau"} : la partie, la quête en cours remise au début. Une ligne au journal.
func _refaire_la_quete(joueur: Joueur, pourquoi: String) -> Dictionary:
	var donnees := joueur.vers_dictionnaire()
	var apres := Refaire.refaire(donnees, _de_sa_carte("lieux"), _de_sa_carte("chateau"))
	var fiche: Dictionary = apres["fiche"]
	get_node("/root/Debug").noter("combat", "%s : retour au château, %s" % [pourquoi, "aucune quête en cours" if fiche.is_empty()
		else "quête %s à refaire du début (%d)" % [Refaire.Recit.dite_de(fiche), apres["fois"]]])
	return {"joueur": donnees, "lieux": apres["lieux"], "chateau": apres["chateau"]}


# La carte se recharge, et il y est relevé : par le fichier s'il se relit, sinon tout de suite en mémoire.
func _relever() -> void:
	var apres := _a_relever
	_a_relever = {}
	_corps = null
	if _automatique and apres["actif"]:
		_recharger(true, true)
		return
	_prendre_la_partie(get_node("/root/Joueur"), apres)
	actif = apres["actif"]
	_position_relue = apres["position"]
	_recharger(false, true)


## Comme recommencer(), sans recharger la carte (histoire/relever_sur_place.gd). Faux : la carte n'est pas
## remise en place, le secours s'en charge (relever_d_une_traite()).
func relever_sur_place() -> bool:
	if not await SurPlace.relever(get_tree(), _a_relever) or _a_relever.is_empty():
		return false
	reprendre_apres_la_mort()
	return true


## Le secours. Rend ce qui a cassé, même refait d'une traite ; reprendre_apres_la_mort() ensuite.
func relever_d_une_traite() -> Array[String]:
	return SurPlace.refaire_d_une_traite(get_tree(), _a_relever)


## Il est relevé : la partie s'écrit de nouveau toute seule.
func reprendre_apres_la_mort() -> void:
	var apres := _a_relever
	_a_relever = {}
	actif = apres["actif"]
	if actif:
		_minuterie.start()
		demander_sauvegarde()


## La partie telle qu'elle a été écrite au coup mortel, la quête à refaire : ce qu'un don, un ennemi ou un
## coffre a pu changer pendant la chute ne compte pas. Une seule photo, celle du fichier, relue par le même
## code qu'à l'ouverture de la carte : ce qu'on ajoutera un jour à la sauvegarde y sera aussi.
func rendre_le_coup_mortel(apres: Dictionary) -> bool:
	var joueur: Joueur = get_node("/root/Joueur")
	var immortel: bool = joueur.personnage.immortel
	# Une copie : la carte change ce qu'on lui donne, et le secours relit la photo une seconde fois.
	var relue: bool = _relire(apres["photo"].duplicate(true), joueur, _resultat_vide())["reussite"]
	joueur.personnage.immortel = immortel
	joueur.talents.remettre_l_arbre()  # comme demarrer()
	return relue


## La photo ne se relit pas : ce que revenir_au_chateau() a gardé, sans passer par l'écriture.
func rendre_de_memoire(apres: Dictionary) -> void:
	var lui: Dictionary = apres["joueur"]["personnage"]
	lui["points_de_vie"] = lui["points_de_vie_max"]  # à 0, elle annoncerait une seconde mort
	_prendre_la_partie(get_node("/root/Joueur"), apres)


func _prendre_la_partie(joueur: Joueur, apres: Dictionary) -> void:
	joueur.charger_dictionnaire(apres["joueur"])
	get_node("/root/Debug").annoncer_soin(joueur.personnage, "retour après la mort")
	joueur.personnage.restaurer_tout()
	lieux = apres["lieux"]
	chateau = apres["chateau"]


func _vider_le_compte() -> void:
	var garde := {}
	for cle: String in COMPTE_GARDE:
		if compte.has(cle):
			garde[cle] = compte[cle]
	_lire_compte(garde)


# Ce que la partie laisse sur la carte.
func _vider_la_carte() -> void:
	au_sol = []
	chateau = {}
	lieux = {}
	coffres = {}


# Le secours est encore la partie perdue.
func _remplacer_le_secours() -> void:
	if DirAccess.copy_absolute(chemin, chemin + SUFFIXE_SECOURS) != OK:
		DirAccess.remove_absolute(chemin + SUFFIXE_SECOURS)


# La partie relue a été quittée en plein combat final, ou en plein siège : comme à toute mort sur ces
# cartes, la quête est à refaire, d'avant le combat, ou tout est perdu. Le jeu coupé entre-temps, le
# fichier garde sa marque et rien n'y échappe.
func _payer_la_mort(joueur: Joueur, lieu: Vector3) -> void:
	mort_en_quittant = true
	garder_une_copie("mort")
	if quete_refaite():
		_prendre_la_partie(joueur, _refaire_la_quete(joueur, "combat quitté en route"))
		_position_relue = _au_chateau_sinon_au_depart()
		sauvegarder(ou_se_relever(lieu), joueur)
		return
	get_node("/root/Debug").noter("carte", "combat quitté en route : c'est une mort")
	Fantomes.retenir(compte, joueur, lieu)
	HistoireDuCompte.retenir(compte, joueur, manche())  # le mur des noms
	heros_tombe.emit(joueur)
	joueur.noter_tout_perdu()
	joueur.reinitialiser()
	_vider_la_carte()
	_noter_au_carnet("manches", manche() + 1)
	if _ecrire({"version": VERSION_SAUVEGARDE, "compte": _compte_a_ecrire()}):
		_remplacer_le_secours()


## Une nouvelle manche : joueur neuf, carte rechargée. Ou, la quête à refaire, le même héros au château.
func recommencer() -> void:
	if not _a_relever.is_empty():
		_relever()
		return
	var suivante := manche() + 1
	_noter_au_carnet("manches", suivante)
	_corps = null
	manche_commencee.emit(suivante)
	_recharger(true, true)


## Recharge la carte pour appliquer un choix, la partie gardée. Renvoie false,
## sans rien faire, si elle n'a pas pu être écrite, ou en plein combat
## final : la carte rechargée en ferait sortir sans rien perdre.
func recharger_carte() -> bool:
	if quitter_tue:
		get_node("/root/Debug").noter("boss final", "carte pas rechargée : le combat est réel")
		return false
	bientot_fermee.emit()
	var relue := false
	if actif:
		relue = _sauvegarder_partie()
		if not relue:
			return false
	_ou_il_volait = _corps.global_position if is_instance_valid(_corps) and _vol_en_cours() != null else Vector3.INF
	_corps = null
	# Sans sauvegarde automatique, rien ne serait relu : le Joueur reste tel quel.
	_recharger(relue and _automatique)
	return true


func _recharger(joueur_neuf := true, chez_lui := false) -> void:
	if joueur_neuf:
		get_node("/root/Joueur").reinitialiser()
		_vider_la_carte()
	get_tree().paused = false
	if get_tree().current_scene != null:
		rechargement = true
		if chez_lui and en_visite():
			Cartes.aller(get_tree(), Cartes.CARTES[visite["de"]]["scene"])
		else:
			FormesGardees.garder(get_tree().current_scene)
			Cartes.aller(get_tree(), get_tree().current_scene.scene_file_path)


# Ni test ni vérification ne touche à la partie du joueur.
func _partie_reelle_interdite() -> bool:
	var reelle: bool = Cartes.CARTES.values().any(func(c): return chemin == c["sauvegarde"])
	return reelle and DisplayServer.get_name() == "headless"


func _carnet() -> ConfigFile:
	var fichier := ConfigFile.new()
	if chemin_carnet != "":
		fichier.load(chemin_carnet)  # absent : vide
	return fichier


func _noter_au_carnet(section: String, valeur) -> bool:
	if chemin_carnet == "":
		return false
	var fichier := _carnet()
	fichier.set_value(section, visite.get("de", carte), valeur)
	if fichier.save(chemin_carnet) != OK:
		push_warning("sauvegarde.gd : %s non écrit" % chemin_carnet)
		return false
	return true


## Appelé en quittant une carte, sa partie déjà écrite : rien n'en reste en
## mémoire, ni ici ni dans le Joueur.
func fermer_carte() -> void:
	carte = ""
	_a_relever = {}  # mort, puis parti au menu : c'est déjà écrit, et ça ne regarde pas la carte suivante
	FormesGardees.lacher()
	visite = {}
	actif = false
	_demandee = false
	_position_relue = null
	_corps = null
	_minuterie.stop()
	_lire_compte({})
	_vider_la_carte()
	get_node("/root/Joueur").reinitialiser()


## Active la sauvegarde automatique et relit la partie. Un fichier abîmé est
## mis de côté (jamais écrasé) et une nouvelle partie commence.
func demarrer() -> void:
	actif = true
	quitter_tue = false
	_part_expres = false
	mort_en_quittant = false
	_position_relue = null
	_lire_compte({})
	_lire_morceaux(PARTIE, null)  # sans fichier à lire, rien ne reste du héros d'avant
	_vider_la_carte()
	var joueur: Joueur = get_node("/root/Joueur")
	var resultat := charger(joueur)
	joueur.talents.remettre_l_arbre()  # sans partie relue, ses points attendent encore
	if resultat["reussite"]:
		# Mort enregistrée : retour au départ, ou au château, où revenir_au_chateau() l'a écrit.
		_position_relue = null if resultat["mort"] and not quete_refaite() or resultat["quitter_tue"] or resultat["coupure"] else resultat["position"]
		if resultat["quitter_tue"]:
			_payer_la_mort(joueur, resultat["position"])
		elif resultat["coupure"]:
			_position_relue = _au_chateau_sinon_au_depart()
			get_node("/root/Debug").noter("carte", "le jeu s'est arrêté net pendant le combat : rien n'est perdu, retour %s" % (
				"au départ" if _position_relue == null else "au château, la quête où elle en était"))
	elif resultat["existe"] and FileAccess.file_exists(chemin):
		actif = false  # ne surtout pas écraser ce qu'on n'a pas pu déplacer
		push_warning("sauvegarde.gd : sauvegarde illisible et impossible à déplacer, rien ne sera écrit")


## Appelé par main.gd : [param corps] est le nœud Player de la partie.
func suivre(corps: CharacterBody3D) -> void:
	if not actif:
		if _position_relue != null:  # relevé au château, sans partie écrite (un essai)
			corps.global_position = _position_relue
			corps.reset_physics_interpolation()
			_position_relue = null
		return
	var abri := RetourSur.de(self)
	if abri != null:
		abri.proteger("carte ouverte")
	if _position_relue != null:
		get_tree().call_group("pays_voisins", "etre_pret", _position_relue)  # enregistrée là-bas
		# Une image physique : le décor doit exister pour juger la position.
		await get_tree().physics_frame
		if _batiment_deplace:
			_batiment_deplace = false
			await get_tree().physics_frame
		if not is_instance_valid(corps):
			return
		if position_valide(corps, _position_relue):
			corps.global_position = _position_relue
			corps.reset_physics_interpolation()  # pas de glissade depuis le départ
		else:
			var voisine := place_voisine(corps, _position_relue)
			if voisine.is_finite():
				corps.global_position = voisine
				corps.reset_physics_interpolation()
				get_node("/root/Debug").noter("sauvegarde", "place enregistrée %s dans le décor : reposé à %.1f m, en %s" % [
					_position_relue, voisine.distance_to(_position_relue), voisine.snappedf(0.01)])
			else:
				push_warning("sauvegarde.gd : position enregistrée invalide %s, rien où tenir debout autour, retour au départ" % _position_relue)
		if abri != null:
			_verifier_la_place.call_deferred(corps, abri, corps.global_position, _position_relue)
		_position_relue = null
	_corps = corps
	corps.tree_exiting.connect(_quitter_partie, CONNECT_ONE_SHOT)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if not personnage.niveau_monte.is_connected(_sur_niveau_monte):
		personnage.niveau_monte.connect(_sur_niveau_monte)
		personnage.pv_change.connect(_sur_pv_change)
	var quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes
	# Signal ajouté avec la première quête (#69).
	if quetes.has_signal("quete_rendue") and not quetes.is_connected("quete_rendue", _sur_quete_rendue):
		quetes.connect("quete_rendue", _sur_quete_rendue)
	_minuterie.start()


## Un bâtiment du joueur a changé de place à l'ouverture (construction.gd) : le héros et
## les objets au sol enregistrés dedans ([param dedans] : Vector3 -> bool) le suivent.
func suivre_le_batiment(dedans: Callable, ecart: Vector3) -> void:
	_batiment_deplace = _position_relue != null
	if _position_relue != null and dedans.call(_position_relue):
		_position_relue += ecart
	for fiche: Dictionary in au_sol:
		var p := Vector3(fiche["position"][0], fiche["position"][1], fiche["position"][2])
		if dedans.call(p):
			p += ecart
			fiche["position"] = [p.x, p.y, p.z]


# Les ennemis de la carte n'arrivent que quelques images après elle (elephants_guerre.gd).
# Protégé en attendant, le héros est déplacé s'il y en a trop près.
# [param place] : là où il vient d'être posé ; une maison qui se monte autour de lui l'en écarte.
# [param relue] : la place écrite. Elle peut être sur un lieu qui se pose après lui (le haut du phare) : on attend
# que tous soient là (etalement.gd), et si on y tient debout, c'est là qu'il va.
func _verifier_la_place(corps: CharacterBody3D, abri: Node, place: Vector3, relue: Vector3) -> void:
	var voulue := _ou_il_volait
	_ou_il_volait = Vector3.INF
	for i in 5:
		await get_tree().physics_frame
	var attendu := 0
	while Etalement.en_attente() > 0 and attendu < LIEUX_A_POSER_MAX:
		attendu += 1
		await get_tree().physics_frame
	if attendu > 0:
		for i in 2:  # la collision du dernier posé
			await get_tree().physics_frame
	if is_instance_valid(corps) and corps.is_inside_tree() and is_instance_valid(abri):
		if voulue.is_finite():
			place = voulue
		elif abri.pourquoi_pas_sur(corps, relue) == "":
			place = relue
		abri.mettre_a_l_abri(corps, place)


## Vrai s'il y a du sol sous [param position] et que le décor n'y enferme pas.
func position_valide(corps: CharacterBody3D, position: Vector3) -> bool:
	if not position.is_finite() or position.length() > 10000.0:
		return false
	var espace := corps.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(
		position + Vector3.UP * 0.5, position + Vector3.DOWN * 30.0, corps.collision_mask, [corps.get_rid()]
	)
	if espace.intersect_ray(rayon).is_empty():
		return false
	var forme := CapsuleShape3D.new()
	forme.radius = 0.25
	forme.height = 1.2
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = forme
	requete.transform = Transform3D(Basis.IDENTITY, position + Vector3.UP * 0.95)
	requete.collision_mask = corps.collision_mask
	requete.exclude = [corps.get_rid()]
	for touche in espace.intersect_shape(requete):
		if touche["collider"] is StaticBody3D:
			return false
	return true


## La place la plus proche de [param voulue] où l'on tient debout, à VOISINE_M au plus ;
## Vector3.INF s'il n'y en a pas. Du même côté des murs d'abord, à défaut n'importe laquelle.
func place_voisine(corps: CharacterBody3D, voulue: Vector3) -> Vector3:
	if not voulue.is_finite() or voulue.length() > 10000.0:
		return Vector3.INF
	var espace := corps.get_world_3d().direct_space_state
	var derriere := Vector3.INF
	var rayon := 0.0
	while rayon <= VOISINE_M:
		var tours := 1 if rayon == 0.0 else 16
		for i in tours:
			var ici := voulue + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / tours) * rayon
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				ici + Vector3.UP * 1.5, ici + Vector3.DOWN * 2.0, corps.collision_mask, [corps.get_rid()]))
			if sol.is_empty() or not sol["collider"] is StaticBody3D or sol["normal"].y < 0.7:
				continue
			ici.y = sol["position"].y + 0.05
			if not position_valide(corps, ici):
				continue
			# Un mur entre les deux ? Celui où il était pris, tout contre lui, ne compte pas.
			var mur := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				ici + Vector3.UP, voulue + Vector3.UP, corps.collision_mask, [corps.get_rid()]))
			if mur.is_empty() or mur["position"].distance_to(voulue + Vector3.UP) < 1.0:
				return ici
			if not derriere.is_finite():
				derriere = ici
		rayon += 0.5
	return derriere


## Écrit la partie à la fin de l'image en cours : plusieurs demandes dans la
## même image ne donnent qu'une écriture. Sans effet hors partie.
func demander_sauvegarde() -> void:
	if _demandee or not actif:
		return
	_demandee = true
	_sauvegarder_partie.call_deferred()


## Un essai commence (gestes_boss.gd) : la partie est écrite telle qu'elle est,
## puis plus rien ne s'écrit jusqu'à reprendre(). Le fichier ne contient donc ni
## position en l'air, ni perte, même si le jeu s'arrête net.
func suspendre() -> void:
	_sauvegarder_partie()
	_suspendue = true


func reprendre() -> void:
	_suspendue = false


## Tout de suite, et dit si c'est fait : avant de quitter la carte pour une autre
## (voyage.gd).
func ecrire_maintenant() -> bool:
	return _sauvegarder_partie()


func _sauvegarder_partie() -> bool:
	_demandee = false
	if _suspendue:
		return false
	if actif and is_instance_valid(_corps) and _corps.is_inside_tree():
		# En pleine scène de mort, rien à écrire : ce sera au noir.
		var retour := _corps.get_node_or_null("RetourAuSpawn")
		if retour != null and retour.en_cours() and not get_node("/root/Joueur").personnage.est_vivant():
			return false
		if sauvegarder(_ou_reprendre(), get_node("/root/Joueur")):
			partie_ecrite.emit()
			return true
	return false


## Écrit la partie, puis en garde une copie à côté : à appeler avant qu'un outil
## extérieur la modifie (porte_mcp.gd). Renvoie son chemin, "" si c'est impossible.
func copier_la_partie() -> String:
	if not _sauvegarder_partie():
		return ""
	var copie := "%s%s%d" % [chemin, SUFFIXE_COPIE, int(Time.get_unix_time_from_system())]
	if DirAccess.copy_absolute(chemin, copie) != OK:
		return ""
	_oter_les_vieilles_copies(SUFFIXE_COPIE, COPIES_GARDEES)
	return copie


## Met de côté la partie telle qu'elle est écrite, avant un essai ou une mort. La vraie
## sauvegarde est seulement lue : une copie ratée ne l'abîme pas, et n'arrête rien.
## Pour revenir en arrière, jeu fermé : remettre la copie à la place du fichier.
func garder_une_copie(raison: String) -> String:
	if not actif or not RetourSur.actif() or _partie_reelle_interdite() or not FileAccess.file_exists(chemin):
		return ""
	var copie := "%s%d-%s" % [chemin + SUFFIXE_AUTO, int(Time.get_unix_time_from_system() * 1000.0), raison]
	var provisoire := chemin + ".copie_en_cours"
	if DirAccess.copy_absolute(chemin, provisoire) != OK \
			or FileAccess.get_md5(provisoire) != FileAccess.get_md5(chemin) \
			or DirAccess.rename_absolute(provisoire, copie) != OK:
		DirAccess.remove_absolute(provisoire)
		push_warning("sauvegarde.gd : copie avant « %s » impossible, la partie n'a pas bougé" % raison)
		return ""
	_oter_les_vieilles_copies(SUFFIXE_AUTO, COPIES_AUTO)
	get_node("/root/Debug").noter("sécurité", "partie copiée avant : %s (%s)" % [raison, copie.get_file()])
	return copie


func _oter_les_vieilles_copies(suffixe: String, gardees: int) -> void:
	var debut := chemin.get_file() + suffixe
	var copies := Array(DirAccess.get_files_at(chemin.get_base_dir())).filter(
		func(nom: String) -> bool: return nom.begins_with(debut))
	copies.sort()
	for ancienne in copies.slice(0, maxi(copies.size() - gardees, 0)):
		DirAccess.remove_absolute(chemin.get_base_dir().path_join(ancienne))


# Dans un autre monde, on reprendra là d'où on est parti, et en vol, au départ du vol :
# ni hors de la carte, ni en plein ciel. Dans le train, au quai (gare.gd).
func _ou_reprendre() -> Vector3:
	if _corps.has_meta(&"position_a_ecrire"):
		return _corps.get_meta(&"position_a_ecrire")
	if not visite.is_empty():
		return visite["position"]
	var voyage := _voyage()
	if voyage != null:
		return voyage.place_de_depart()
	var vol := _vol_en_cours()
	return _corps.global_position if vol == null else vol.point_de_depart


# Le passage qui l'a emmené dans un autre monde, tant qu'il y est ; null sur la carte.
func _voyage() -> Node:
	var passage := _corps.get_parent().get_node_or_null("PassageMonde") if is_instance_valid(_corps) else null
	return passage if passage != null and passage.ailleurs() else null


func _vol_en_cours() -> Node:
	for nom in ["VolPlane", "VolMJ"]:
		var vol := _corps.get_node_or_null(nom)
		if vol != null and vol.actif():
			return vol
	return null


func _quitter_partie() -> void:
	_sauvegarder_partie()
	_corps = null
	_minuterie.stop()


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST:
		conclure()


## À appeler avant de quitter la carte ou le jeu : partir en pleine chute ne fait
## pas échapper à ce que coûte la mort, puis la partie s'écrit. Dans
## _quitter_partie() il est trop tard : les enfants du joueur, dont RetourAuSpawn,
## sont déjà sortis de l'arbre.
func conclure() -> void:
	_part_expres = true
	bientot_fermee.emit()
	if is_instance_valid(_corps) and _corps.is_inside_tree():
		var retour := _corps.get_node_or_null("RetourAuSpawn")
		if retour != null and retour.en_cours():
			retour.terminer_maintenant()
			quitter_tue = false  # déjà mort : il ne paie pas deux fois
	if is_inside_tree():
		get_tree().call_group("essai_mj", "rendre_avant_de_partir")
	_sauvegarder_partie()


func _sur_quete_rendue(_id_quete: String, _nombre: int) -> void:
	demander_sauvegarde()


func _sur_niveau_monte(_niveau: int) -> void:
	demander_sauvegarde()


# Deux fois différé : retour_au_spawn.gd doit d'abord avoir replacé le joueur,
# même si une autre sauvegarde était déjà demandée dans la même image.
func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		RetourAuSpawn.quand_sombre(self, _sauvegarder_apres_retour, true)


func _sauvegarder_apres_retour() -> void:
	_sauvegarder_partie.call_deferred()


## Écrit la partie et le compte. [param autre] : ce qui prend la place dans la partie (« joueur »,
## « lieux », « chateau »), pour écrire celle d'après la mort sans toucher au jeu en marche.
func sauvegarder(position: Vector3, joueur: Joueur, autre := {}) -> bool:
	return _ecrire(_tout_a_ecrire(position, joueur, autre))


func _tout_a_ecrire(position: Vector3, joueur: Joueur, autre := {}) -> Dictionary:
	var partie := {
		"position": {"x": position.x, "y": position.y, "z": position.z},
		"joueur": joueur.vers_dictionnaire(),
	}
	if quitter_tue:
		partie["quitter_tue"] = true
		if _part_expres:
			partie["quitte_expres"] = true
	if joueur.inventaire.se_range():
		partie["places_sac"] = joueur.inventaire.cases()
	for quoi: String in ["au_sol", "chateau", "lieux", "coffres"]:
		var garde: Variant = _de_sa_carte(quoi)
		if not garde.is_empty():
			partie[quoi] = garde
	# Un autre Joueur que celui du jeu : la partie neuve d'un héros mort, sans rien à lui.
	var neuf := is_inside_tree() and joueur != get_node_or_null("/root/Joueur")
	var morceaux := _morceaux_a_ecrire(PARTIE, neuf)
	if not morceaux.is_empty():
		partie[MORCEAUX] = morceaux
	partie.merge(autre, true)
	var version := VERSION_TENDANCES if Caracteristiques.actif() else VERSION_SAUVEGARDE
	return {"version": version, "compte": _compte_a_ecrire(), "partie": partie}


func _compte_a_ecrire() -> Dictionary:
	var tout := compte.duplicate()
	var morceaux := _morceaux_a_ecrire(COMPTE)
	if not morceaux.is_empty():
		tout[MORCEAUX] = morceaux
	var cases := coffre.cases()
	if not cases.is_empty():
		tout["coffre"] = cases
	if is_inside_tree():  # hors du jeu (test, outil), les arbres lus repartent tels quels
		tout["talents"] = get_node("/root/Joueur").talents.arbres_a_ecrire()
		if tout["talents"].is_empty():
			tout.erase("talents")
	return tout


## Vrai si cette partie, marquée « quitter_tue », a été fermée par le joueur.
static func quitte_expres(partie: Dictionary) -> bool:
	return partie.get("quitte_expres") is bool and partie["quitte_expres"]


# Renvoie false s'il est abîmé (ce qui reste lisible est gardé).
func _lire_compte(lu) -> bool:
	compte = lu.duplicate() if lu is Dictionary else {}
	var cases = compte.get("coffre", [])
	compte.erase("coffre")
	var morceaux_lisibles := _lire_morceaux(COMPTE, compte.get(MORCEAUX))
	compte.erase(MORCEAUX)
	var arbres = compte.get("talents", {})
	if is_inside_tree():
		get_node("/root/Joueur").talents.relire_les_arbres(arbres if arbres is Dictionary else {})
	return coffre.charger_cases(cases if cases is Array else []) \
		and lu is Dictionary and cases is Array and arbres is Dictionary and morceaux_lisibles


## Écrit d'abord dans un fichier temporaire, puis le renomme en fichier final :
## si le jeu s'arrête pendant l'écriture, l'ancienne sauvegarde reste intacte
## (jamais de fichier à moitié écrit).
func _ecrire(donnees: Dictionary) -> bool:
	# Garde-fou : ni test ni vérification n'écrit dans la partie du joueur.
	if _partie_reelle_interdite():
		push_warning("sauvegarde.gd : --headless, la partie du joueur n'est pas écrite")
		return false
	if _original_a_copier and FileAccess.file_exists(chemin) and _copier_l_original() == "":
		push_error("sauvegarde.gd : rien n'est écrit, le fichier d'origine abîmé n'a pas pu être copié")
		return false
	var debut := Time.get_ticks_msec()
	var chemin_temporaire := chemin + ".tmp"
	var fichier := FileAccess.open(chemin_temporaire, FileAccess.WRITE)
	if fichier == null:
		push_error(
			"sauvegarde.gd : impossible de créer %s (erreur %d)"
			% [chemin_temporaire, FileAccess.get_open_error()]
		)
		return false

	var texte := JSON.stringify(donnees, "\t")
	fichier.store_string(texte)
	fichier.flush()
	var erreur_ecriture := fichier.get_error()
	fichier.close()
	# Disque plein : Godot ne le signale pas toujours, on relit ce qui est écrit.
	if erreur_ecriture != OK or FileAccess.get_file_as_string(chemin_temporaire) != texte:
		DirAccess.remove_absolute(chemin_temporaire)
		push_error("sauvegarde.gd : écriture incomplète, l'ancienne sauvegarde est gardée")
		return false

	# La sauvegarde précédente reste à côté, en secours.
	if FileAccess.file_exists(chemin) and DirAccess.copy_absolute(chemin, chemin + SUFFIXE_SECOURS) != OK:
		push_warning("sauvegarde.gd : copie de secours impossible")

	var erreur := DirAccess.rename_absolute(chemin_temporaire, chemin)
	if erreur != OK:
		push_error("sauvegarde.gd : impossible de finaliser la sauvegarde (erreur %d)" % erreur)
		return false

	var duree := Time.get_ticks_msec() - debut
	if duree > SAUVEGARDE_MAX_MS:  # seuil de scripts/bdd/ECHELLE.md
		push_warning("sauvegarde.gd : écriture en %d ms (seuil %d ms)" % [duree, SAUVEGARDE_MAX_MS])
	return true


## Relit la sauvegarde et applique son contenu à [param joueur].
## Renvoie un dictionnaire :
##   - "existe"   : un fichier de sauvegarde a été trouvé sur le disque
##   - "reussite" : la lecture a réussi et joueur a été mis à jour
##   - "raison"   : "" si reussite, sinon une courte explication (ex.
##     "aucune_sauvegarde", "aucune_partie" (perdue, seul le compte reste),
##     "json_invalide", "version_incompatible"...)
##   - "position" : Vector3 du joueur (Vector3.ZERO si pas de réussite,
##     Vector3.INF si elle est abîmée)
##   - "mort"     : la partie avait été enregistrée à 0 PV
##   - "quitter_tue" : elle a été quittée en plein combat final
##   - "coupure"  : le jeu s'y est arrêté net ; rien n'est perdu, on repart du point de départ
## Un fichier refusé est mis de côté. Ne plante JAMAIS, quel que soit son état.
func charger(joueur: Joueur) -> Dictionary:
	var resultat := _resultat_vide()

	_original_a_copier = false
	cles_refaites.clear()
	if not FileAccess.file_exists(chemin):
		resultat["raison"] = "aucune_sauvegarde"
		return resultat

	resultat["existe"] = true

	var fichier := FileAccess.open(chemin, FileAccess.READ)
	if fichier == null:
		return _refuser(resultat, "fichier_illisible")

	var texte := fichier.get_as_text()
	fichier.close()

	var analyseur := JSON.new()  # sans erreur moteur sur un fichier abîmé
	var contenu = analyseur.data if analyseur.parse(texte) == OK else null
	if typeof(contenu) != TYPE_DICTIONARY:
		return _refuser(resultat, "json_invalide")
	return _relire(contenu, joueur, resultat)


static func _resultat_vide() -> Dictionary:
	return {
		"existe": false,
		"reussite": false,
		"raison": "",
		"position": Vector3.ZERO,
		"mort": false,
		"quitter_tue": false,
		"coupure": false,
	}


# [param contenu] : la partie et le compte, tels que le fichier les donne.
func _relire(contenu: Dictionary, joueur: Joueur, resultat: Dictionary) -> Dictionary:
	# Ce que cette carte n'a plus s'en va d'abord.
	var retires: Array = Catalogue.reglages_butin().get("retires", [])
	if not retires.is_empty():
		contenu = _sans_les_retires(contenu, retires)
	contenu = _sans_la_divine(contenu)
	# Aucun objet ne dépasse le niveau maximum, et chacun a sa tendance.
	var tendance := _tendance_de_l_arme(contenu) if Caracteristiques.actif() else ""
	var donnees: Dictionary = _refaire_les_cles(contenu, func(cle: String) -> String:
		var refaite := Butin.cle_permise(cle)
		if tendance != "":
			refaite = Butin.avec_tendance(refaite, tendance)
		if refaite != cle:
			cles_refaites[cle] = refaite
		return refaite)

	var version_brute = donnees.get("version")
	var version := int(version_brute) if typeof(version_brute) == TYPE_FLOAT else -1
	if version < VERSION_MINIMALE or version > VERSION_TENDANCES:
		return _refuser(resultat, "version_incompatible")

	var partie = donnees.get("partie") if version >= 5 else donnees
	var abimes: Array = []
	_borner_les_quantites(partie, donnees.get("compte"), abimes)
	# Avant la partie : le coffre se relit même si elle est perdue ou abîmée.
	if not _lire_compte(donnees.get("compte", {})):
		abimes.append("compte")
	if version >= 5 and donnees.has("compte") and not donnees.has("partie"):
		resultat["existe"] = false
		resultat["raison"] = "aucune_partie"
		_lire_morceaux(PARTIE, null)  # un héros neuf
		_garder_une_copie(abimes)
		return resultat

	if typeof(partie) != TYPE_DICTIONARY or typeof(partie.get("joueur")) != TYPE_DICTIONARY:
		return _refuser(resultat, "structure_invalide")

	var position_brute = partie.get("position", {})
	if typeof(position_brute) != TYPE_DICTIONARY:
		position_brute = {"x": null}
	var position := Vector3.ZERO
	for axe in 3:
		var valeur = position_brute.get(["x", "y", "z"][axe], 0.0)
		if typeof(valeur) == TYPE_FLOAT:
			position[axe] = valeur
		else:
			abimes.append("position")
			position = Vector3.INF
			break
	resultat["position"] = position

	var lu: Dictionary = _filtrer(partie["joueur"], FORME_JOUEUR, "joueur", abimes)
	joueur.charger_dictionnaire(_convertir(lu, version))
	if not _lire_morceaux(PARTIE, partie.get(MORCEAUX)):
		abimes.append(MORCEAUX)
	_retirer_objets_inconnus(joueur)
	if typeof(partie.get("places_sac")) == TYPE_ARRAY:  # absent d'une ancienne sauvegarde
		joueur.inventaire.ranger_comme(partie["places_sac"])
	au_sol = _lire_au_sol(partie.get("au_sol", []), abimes)
	if not MaitreDuJeu.oui() and Catalogue.systeme_actif("longue_vue"):
		# Jetée avec une version d'avant : butin_joueur.gd lui en remet une dans le sac.
		au_sol = au_sol.filter(func(fiche: Dictionary) -> bool: return fiche["cle"] != Joueur.LONGUE_VUE_COMMUNE)
	chateau = _lire_chateau(partie.get("chateau", {}), abimes)
	lieux = _lire_lieux(partie.get("lieux", {}), abimes)
	coffres = _lire_coffres(partie.get("coffres", {}), abimes)
	_garder_une_copie(abimes)

	if not joueur.personnage.est_vivant():
		get_node("/root/Debug").annoncer_soin(joueur.personnage, "retour après la mort")
		joueur.personnage.restaurer_tout()
		resultat["mort"] = true

	var en_combat: bool = partie.get("quitter_tue") is bool and partie["quitter_tue"]
	resultat["quitter_tue"] = en_combat and quitte_expres(partie)
	resultat["coupure"] = en_combat and not resultat["quitter_tue"]
	resultat["reussite"] = true
	return resultat


# Le sac, le coffre et le sol, corrigés sur place avant d'être lus. La bourse n'a pas
# de borne : elle ne prend pas de case.
func _borner_les_quantites(partie, lu_compte, abimes: Array) -> void:
	var joueur = partie.get("joueur") if partie is Dictionary else null
	var sac = joueur.get("inventaire") if joueur is Dictionary else null
	for cle in sac if sac is Dictionary else {}:
		_borner(sac, cle, cle, "sac", abimes)
	for lieu: Array in [[lu_compte, "coffre", "coffre"], [partie, "au_sol", "au sol"]]:
		var piles = lieu[0].get(lieu[1]) if lieu[0] is Dictionary else null
		for pile in piles if piles is Array else []:
			if pile is Dictionary:
				_borner(pile, "quantite", pile.get("cle"), lieu[2], abimes)


func _borner(contenu: Dictionary, champ, cle, lieu: String, abimes: Array) -> void:
	if not contenu.get(champ) is float or contenu[champ] <= Inventaire.QUANTITE_MAX:
		return
	# minf : au-delà, un nombre peut avoir 300 chiffres.
	var dit := "%s ×%d (%s), ramené à %d" % [cle, minf(contenu[champ], 1e18), lieu, Inventaire.QUANTITE_MAX]
	contenu[champ] = float(Inventaire.QUANTITE_MAX)
	abimes.append(dit)
	_journal("quantité absurde : " + dit)


# Les tests en créent qui ne sont pas dans l'arbre.
# --- Les morceaux des systèmes ------------------------------------------------
# Un système range son morceau lui-même, sans toucher à ce fichier :
#     Sauvegarde.ranger("histoire", ecrire, lire)                       avec la partie : perdu à la mort
#     Sauvegarde.ranger("mur_des_noms", ecrire, lire, Sauvegarde.COMPTE)  avec le coffre : gardé
#   ecrire() -> Variant : ce qui s'écrit en JSON (Dictionary, Array, String, nombre, bool) ; null : rien.
#   lire(valeur) : à chaque partie relue, et tout de suite si elle l'est déjà. [param valeur] :
#     ce qu'ecrire() a rendu, relu en JSON (les entiers deviennent des flottants), ou null
#     (absent, abîmé, héros neuf). Elle vérifie tout : un fichier abîmé ne doit rien casser.
# Écrit sous « morceaux », dans la partie ou dans le compte. Le morceau d'un système absent de
# cette version (ou pas encore rangé) est gardé tel quel. Mode d'emploi : scripts/README_donnees.md.

const PARTIE := "partie"
const COMPTE := "compte"
const MORCEAUX := "morceaux"

var _morceaux := {}                              # nom -> {"ecrire", "lire", "ou"}
var _morceaux_lus := {PARTIE: {}, COMPTE: {}}    # ce qui a été lu, par nom


## [param ou] : PARTIE (perdu avec le héros) ou COMPTE (gardé d'un héros à l'autre).
func ranger(nom: String, ecrire: Callable, lire: Callable, ou := PARTIE) -> void:
	if nom == "" or not ou in [PARTIE, COMPTE]:
		push_warning("sauvegarde.gd : morceau refusé : « %s » (%s)" % [nom, ou])
		return
	_morceaux[nom] = {"ecrire": ecrire, "lire": lire, "ou": ou}
	_journal("morceau rangé : %s, avec %s" % [nom, "la partie" if ou == PARTIE else "le compte"])
	lire.call(_morceaux_lus[ou].get(nom))


## Le système s'en va : ce qu'il avait écrit reste dans le fichier, tel quel.
func oublier_morceau(nom: String) -> void:
	_morceaux.erase(nom)


func a_un_morceau(nom: String) -> bool:
	return _morceaux.has(nom)


# [param neuf] : la partie d'un héros neuf, où ne passe aucun morceau de la partie.
func _morceaux_a_ecrire(ou: String, neuf := false) -> Dictionary:
	if neuf and ou == PARTIE:
		return {}
	var tout: Dictionary = _morceaux_lus[ou].duplicate(true)
	for nom: String in _morceaux:
		var morceau: Dictionary = _morceaux[nom]
		if morceau["ou"] != ou or not morceau["ecrire"].is_valid():
			continue
		var valeur: Variant = morceau["ecrire"].call()
		if valeur == null:
			tout.erase(nom)
		else:
			tout[nom] = valeur
	_morceaux_lus[ou] = tout.duplicate(true)  # relu tel qu'écrit, même par un système rangé plus tard
	return tout


# Faux si ce qui est lu n'est pas un dictionnaire (absent : vrai). Chaque système rangé lit le sien.
func _lire_morceaux(ou: String, lus: Variant) -> bool:
	var propres: Dictionary = lus.duplicate(true) if lus is Dictionary else {}
	_morceaux_lus[ou] = propres
	for nom: String in _morceaux:
		var morceau: Dictionary = _morceaux[nom]
		if morceau["ou"] == ou and morceau["lire"].is_valid():
			morceau["lire"].call(propres.get(nom))
	if lus != null and not lus is Dictionary:
		_journal("morceaux abîmés (%s) : oubliés" % ou)
		return false
	return true


func _journal(message: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("sauvegarde", message)


# Un objet abîmé est ignoré et noté dans [param abimes].
func _lire_au_sol(lu, abimes: Array) -> Array:
	var bons: Array = (lu if lu is Array else []).filter(_est_au_sol)
	if not lu is Array or bons.size() < lu.size():
		abimes.append("au_sol")
	return bons.map(func(fiche: Dictionary) -> Dictionary:
		return {"cle": fiche["cle"], "quantite": int(fiche["quantite"]), "position": fiche["position"]})


# Un lieu abîmé repart de zéro.
func _lire_lieux(lus, abimes: Array) -> Dictionary:
	var bons := {}
	for id in (lus if lus is Dictionary else {}):
		if lus[id] is Dictionary and lus[id].get("etape") is String and lus[id].get("memoire") is Dictionary:
			bons[id] = lus[id]
	if not lus is Dictionary or bons.size() < lus.size():
		abimes.append("lieux")
	return bons


# Un coffre illisible est plein.
func _lire_coffres(lus, abimes: Array) -> Dictionary:
	var bons := {}
	for cle in (lus if lus is Dictionary else {}):
		if lus[cle] is float and lus[cle] > 0.0 and lus[cle] < 86400.0:
			bons[cle] = lus[cle]
	if not lus is Dictionary or bons.size() < lus.size():
		abimes.append("coffres")
	return bons


func _est_au_sol(fiche) -> bool:
	if not fiche is Dictionary or not fiche.get("cle") is String or fiche["cle"] == "" \
			or not fiche.get("quantite") is float or fiche["quantite"] < 1.0 or fiche["quantite"] > 1 << 30 \
			or not fiche.get("position") is Array or fiche["position"].size() != 3:
		return false
	return fiche["position"].all(func(v) -> bool: return v is float and absf(v) < 10000.0)


# Un pan ou une porte illisible est comme neuf, et noté dans [param abimes].
func _lire_chateau(lu, abimes: Array) -> Dictionary:
	if lu is Dictionary and lu.is_empty():
		return {}
	var murs = lu.get("murs") if lu is Dictionary else null
	var portes = lu.get("portes") if lu is Dictionary else null
	var bon := {"murs": {}, "portes": {}}
	for nom in murs if murs is Dictionary else {}:
		var coups = murs[nom]
		if coups is Array and coups.size() == 2 and coups.all(_est_un_nombre_de_coups):
			bon["murs"][nom] = [int(coups[0]), int(coups[1])]
	preload("res://scripts/murs_dans_la_partie.gd").lire_les_morceaux(murs, bon["murs"])
	for nom in portes if portes is Dictionary else {}:
		var porte = portes[nom]
		if porte is Dictionary and _est_un_nombre_de_coups(porte.get("coups")) and porte.get("ouverte") is bool:
			bon["portes"][nom] = {"coups": int(porte["coups"]), "ouverte": porte["ouverte"]}
	if not murs is Dictionary or bon["murs"].size() < murs.size() \
			or not portes is Dictionary or bon["portes"].size() < portes.size():
		abimes.append("chateau")
	return bon


func _est_un_nombre_de_coups(valeur) -> bool:
	return valeur is float and valeur >= 0.0 and valeur < 1000.0


# Des valeurs abîmées ont été ignorées : le fichier d'origine est gardé.
func _garder_une_copie(abimes: Array) -> void:
	if abimes.is_empty():
		return
	var copie := _copier_l_original()
	var suite := "fichier d'origine copié dans %s" % copie if copie != "" \
		else "fichier d'origine pas encore copié, rien ne l'écrasera avant"
	push_warning("sauvegarde.gd : valeurs abîmées ignorées ou bornées (%s), %s" % [", ".join(abimes), suite])
	_journal("valeurs abîmées : %d, %s" % [abimes.size(), suite])


# Renvoie le nom de la copie, "" si elle n'est pas pareille.
func _copier_l_original() -> String:
	var copie := _nom_de_cote()
	_original_a_copier = DirAccess.copy_absolute(chemin, copie) != OK \
		or FileAccess.get_sha256(copie) != FileAccess.get_sha256(chemin)
	if not _original_a_copier:
		return copie
	if FileAccess.file_exists(copie):
		DirAccess.remove_absolute(copie)
	return ""


## Met le fichier refusé de côté, pour que la prochaine écriture ne l'écrase pas.
func _refuser(resultat: Dictionary, raison: String) -> Dictionary:
	resultat["raison"] = raison
	var mis_de_cote := _nom_de_cote()
	if DirAccess.rename_absolute(chemin, mis_de_cote) == OK:
		# Le secours aussi : les prochaines écritures le remplaceraient.
		if FileAccess.file_exists(chemin + SUFFIXE_SECOURS):
			DirAccess.copy_absolute(chemin + SUFFIXE_SECOURS, mis_de_cote + SUFFIXE_SECOURS)
		push_warning("sauvegarde.gd : sauvegarde refusée (%s), mise de côté dans %s" % [raison, mis_de_cote])
	else:
		_original_a_copier = true
	return resultat


func _nom_de_cote() -> String:
	var base := "%s.abime-%d" % [chemin, int(Time.get_unix_time_from_system())]
	var nom := base
	var n := 1
	while FileAccess.file_exists(nom):
		n += 1
		nom = "%s-%d" % [base, n]
	return nom


## Copie de [param valeur] réduite à ce qui a le type attendu par [param forme] :
## les lecteurs (int(), String()...) s'arrêtent net sur un autre type. Ce qui est
## écarté est noté dans [param abimes] et prendra la valeur d'une partie neuve.
func _filtrer(valeur, forme, chemin_champ: String, abimes: Array):
	if typeof(forme) == TYPE_DICTIONARY:
		if typeof(valeur) != TYPE_DICTIONARY:
			abimes.append(chemin_champ)
			return null
		var propre := {}
		for cle in valeur:
			var attendu = forme.get(cle, forme.get("*"))
			if attendu == null:
				propre[cle] = valeur[cle]  # champ d'un autre système : gardé
				continue
			var lu = _filtrer(valeur[cle], attendu, "%s.%s" % [chemin_champ, cle], abimes)
			if lu != null:
				propre[cle] = lu
		return propre
	if typeof(forme) == TYPE_ARRAY:  # liste de textes, les cases gardent leur place
		if typeof(valeur) == TYPE_DICTIONARY:  # capacités d'avant la version 4
			return valeur
		if typeof(valeur) != TYPE_ARRAY:
			abimes.append(chemin_champ)
			return null
		var liste: Array = []
		for element in valeur:
			if typeof(element) != TYPE_STRING:
				abimes.append(chemin_champ)
			liste.append(element if typeof(element) == TYPE_STRING else "")
		return liste
	if typeof(valeur) != forme:
		abimes.append(chemin_champ)
		return null
	return valeur


# Celle que prennent les objets trouvés avant les caractéristiques : elle va avec
# l'arme en main, ou avec celle qu'un outil remplace.
func _tendance_de_l_arme(donnees: Dictionary) -> String:
	var lu = donnees.get("partie", donnees)
	for champ in ["joueur", "personnage"]:
		lu = lu.get(champ) if lu is Dictionary else null
	if not lu is Dictionary:
		return Caracteristiques.FORCE
	var portes = lu.get("equipement")
	var tenue := str(portes.get("arme", "")) if portes is Dictionary else ""
	if Catalogue.obtenir_objet(tenue).get("type", "") == "outil":
		tenue = str(lu.get("arme_rangee", ""))
	return Caracteristiques.de_l_arme(tenue)


## Copie de [param valeur] où [param refaire] a refait chaque texte, donc chaque
## objet, où qu'il soit rangé : sac, portés, coffre, rachats, barre, sol. Deux objets
## qui deviennent le même s'additionnent : rien ne se perd.
func _refaire_les_cles(valeur, refaire: Callable):
	if valeur is String:
		return refaire.call(valeur)
	if valeur is Array:
		return valeur.map(_refaire_les_cles.bind(refaire))
	if not valeur is Dictionary:
		return valeur
	var copie := {}
	for cle in valeur:
		var voulue = _refaire_les_cles(cle, refaire)
		var lu = _refaire_les_cles(valeur[cle], refaire)
		if copie.get(voulue) is float and lu is float:
			lu += copie[voulue]
		copie[voulue] = lu
	return copie


# La longue-vue divine est au maître du jeu. Une partie de joueur qui en a une (les versions
# d'avant la donnaient à tous) la perd en s'ouvrant : butin_joueur.gd donne l'autre à la place.
func _sans_la_divine(contenu: Dictionary) -> Dictionary:
	if MaitreDuJeu.oui() or not Catalogue.systeme_actif("longue_vue"):
		return contenu
	var sans: Dictionary = _sans_les_retires(contenu, [Joueur.LONGUE_VUE])
	for places: Array in [["partie", "joueur", "inventaire"], ["partie", "joueur", "personnage", "equipement"],
			["compte", "coffre"], ["partie", "au_sol"]]:
		if _au_bout(contenu, places) != _au_bout(sans, places):
			get_node("/root/Debug").noter("longue_vue", "divine refusée, réservée aux maîtres du jeu : elle était dans %s" % places[-1])
	return sans


func _au_bout(contenu: Variant, chemin_dedans: Array) -> Variant:
	for cle: String in chemin_dedans:
		contenu = contenu.get(cle) if contenu is Dictionary else null
	return contenu


## Copie de [param valeur] sans les objets que cette carte n'a plus ("retires",
## butin.json), où qu'ils soient rangés. Une case de la barre ou du coffre reste, vide.
func _sans_les_retires(valeur, retires: Array):
	var retire := func(cle) -> bool: return cle is String and cle.get_slice(":", 0) in retires
	if valeur is String:
		return "" if retire.call(valeur) else valeur
	if valeur is Array:
		return valeur.map(_sans_les_retires.bind(retires))
	if not valeur is Dictionary:
		return valeur
	if retire.call(valeur.get("cle")):
		return {}
	var copie := {}
	for cle in valeur:
		if retire.call(cle):
			continue
		copie[cle] = _sans_les_retires(valeur[cle], retires)
		if cle == "au_sol" and copie[cle] is Array:  # une fiche vide y passerait pour abîmée
			copie[cle] = copie[cle].filter(func(fiche) -> bool: return not fiche is Dictionary or not fiche.is_empty())
	return copie


## Un objet retiré du catalogue ne reste ni dans le sac ni sur le joueur.
func _retirer_objets_inconnus(joueur: Joueur) -> void:
	# Une faute dans objets.json ne doit pas coûter les objets du joueur.
	if Catalogue.table_abimee("objets"):
		return
	var sac := joueur.inventaire.vers_dictionnaire()
	for id_objet in sac:
		if Catalogue.obtenir_objet(id_objet).is_empty():
			push_warning("sauvegarde.gd : objet inconnu '%s' (quantité %d), ignoré" % [id_objet, sac[id_objet]])
			joueur.inventaire.retirer(id_objet, sac[id_objet])
	var equipement := joueur.personnage.equipement
	for emplacement in equipement.vers_dictionnaire():
		if Catalogue.obtenir_objet(equipement.a_lui(emplacement)).is_empty():
			push_warning("sauvegarde.gd : objet inconnu '%s' équipé, ignoré" % equipement.a_lui(emplacement))
			equipement.retirer_objet(emplacement)


## Met la section joueur d'une ancienne sauvegarde au format actuel.
func _convertir(joueur: Dictionary, version: int) -> Dictionary:
	# Avant la 3 : pas d'expérience. Le niveau est gardé, l'expérience part de 0.
	if version < 3 and typeof(joueur.get("personnage")) == TYPE_DICTIONARY:
		joueur["personnage"]["experience"] = 0
	if version < 4:
		_convertir_capacites(joueur)
		_convertir_objets(joueur)
	return joueur


## Avant la 4 : "connus" recopiait toutes les données de chaque capacité. On n'en
## garde que les identifiants (les clés).
func _convertir_capacites(joueur: Dictionary) -> void:
	var personnage = joueur.get("personnage")
	if typeof(personnage) != TYPE_DICTIONARY:
		return
	var sorts = personnage.get("sorts")
	if typeof(sorts) == TYPE_DICTIONARY and typeof(sorts.get("connus")) == TYPE_DICTIONARY:
		sorts["connus"] = sorts["connus"].keys()


## Avant la 4 : le sac et l'équipement contenaient des noms d'objets. Un nom
## introuvable ne peut pas être gardé : il est retiré et écrit dans les journaux.
func _convertir_objets(joueur: Dictionary) -> void:
	var inventaire = joueur.get("inventaire")
	if typeof(inventaire) == TYPE_DICTIONARY:
		var converti := {}
		for nom in inventaire:
			var id_objet := _id_objet(nom)
			if id_objet == "":
				push_warning("sauvegarde.gd : objet introuvable '%s' (quantité %d), retiré du sac" % [nom, int(inventaire[nom])])
				continue
			converti[id_objet] = int(converti.get(id_objet, 0)) + int(inventaire[nom])
		joueur["inventaire"] = converti

	var personnage = joueur.get("personnage")
	if typeof(personnage) != TYPE_DICTIONARY or typeof(personnage.get("equipement")) != TYPE_DICTIONARY:
		return
	var equipement: Dictionary = personnage["equipement"]
	for emplacement in equipement.keys():
		var nom := String(equipement[emplacement])
		var id_objet := _id_objet(nom)
		if id_objet == "":
			push_warning("sauvegarde.gd : objet introuvable '%s', retiré de l'emplacement '%s'" % [nom, emplacement])
			equipement.erase(emplacement)
		else:
			equipement[emplacement] = id_objet


## Identifiant correspondant à [param nom] (déjà un identifiant, ou le nom d'un
## objet : le premier du catalogue s'ils sont plusieurs à le porter), sinon "".
func _id_objet(nom: String) -> String:
	if not Catalogue.obtenir_objet(nom).is_empty():
		return nom
	var trouves := Catalogue.filtrer_objets(func(objet): return objet["nom"] == nom)
	return "" if trouves.is_empty() else trouves[0]["id"]
