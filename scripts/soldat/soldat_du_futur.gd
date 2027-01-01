extends Node
## =============================================================================
## soldat_du_futur.gd — Un fusil, des grenades, la vue à la première personne
## =============================================================================
## Une façon de jouer (facons_de_jouer.gd), système « soldat_du_futur », carte d'essai.
## Réglages : data/soldat_du_futur.json. Le fusil est un objet (FUSIL, sa clé « objets »), à la place
## de l'arme : le prendre (/facon soldat) le donne s'il ne l'a pas et l'équipe, l'arme d'avant au
## sac ; une autre arme équipée le range au sac ; l'équiper depuis le sac fait revenir le Soldat.
## Rendu, le fusil retourne au sac et l'arme d'avant revient. La partie le garde, comme tout objet.
## Le fusil de précision (PRECISION) est un second objet : la molette passe de l'un à l'autre s'il
## a les deux. Là où la mort fait tout perdre, tous sont perdus : ni sac, ni arme, ni coffre du compte. L'épave
## (epave.gd) montre de nouveau chacun, à reprendre, dès que le héros ne l'a plus (possede()).
##
## Ici, ce qui décide ; l'arme à l'écran est dans fusil_vue.gd, le viseur et la barre dans
## interface_soldat.gd, qui suivent les signaux. La caméra est à lui : celle du jeu reste
## à sa place, il n'y a rien à y remettre. La souris passe par camera_rig.gd (vue_libre),
## comme avec la longue-vue.
##
## Le fusil se baisse seul, et la barre du héros revient, tant que _empeche() a une raison :
## vol, longue-vue, scène, plateformes du boss final. Il se relève ensuite.
##
## Touches, fusil en main : clic gauche tirer, clic droit viser, R recharger, G ou 2 la
## grenade (tenir : voir l'arc), 1 la roulade, C s'accroupir, Maj courir, F parler et
## fouiller, T reposer ou reprendre le fusil, 3 l'avion (ses touches sont dans avion.gd),
## P le profil (C, sa touche d'habitude, sert à s'accroupir). Une fenêtre ouverte rend le
## pointeur ; équiper une autre arme range le fusil au sac.

signal leve
signal baisse
## Une balle est partie. [param touche] : l'ennemi touché ou null.
signal tire(arrivee: Vector3, normale: Vector3, touche: Node3D, tete: bool)
signal recharge_commencee(duree: float)
signal recharge_finie
## « chargeur_retire », « chargeur_mis » ou « culasse ».
signal temps_de_recharge(lequel: String)
signal or_eclate(point: Vector3)
## La molette : il change d'arme (« carabine » ou « precision »), avec le geste.
signal arme_changee(nom: String)

const SYSTEME := "soldat_du_futur"
const ID := "soldat"
## L'action qui libère le pointeur en vue du fusil (InputMap), posée par ce script si elle manque.
const POINTEUR := "liberer_pointeur"
const CHEMIN := "res://scripts/bdd/data/soldat_du_futur.json"
const ROULADE := "roulade_soldat"
## Fusil en main, ces actions ne lancent rien : ni sort, ni talents.
const AVALEES: Array[StringName] = [&"sort_1", &"sort_2", &"sort_3", &"sort_4", &"sort_5", &"sort_6",
	&"sort_7", &"sort_8", &"sort_9", &"talents"]
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
## Ces boutons sont à la vue (tir, visée, zoom, arme suivante) : jamais à une action réglable.
const BOUTONS_DE_LA_VUE: Array[MouseButton] = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
const SORT_FUSIL := "tir_fusil"
const SORT_GRENADE := "grenade_soldat"
const Bulle := preload("res://scripts/bulle_monde.gd")
## L'objet fusil : une surprise, ni marchand ni butin (étiquette « a_part », catalogue.gd).
const FUSIL := "fusil_du_futur"
## Le fusil de précision, un autre objet, à part lui aussi.
const PRECISION := "fusil_de_precision"
## Tous les fusils du Soldat, dans l'ordre de la molette : la mort les fait perdre.
const FUSILS := [FUSIL, PRECISION]
## L'arme que tient le héros, selon l'objet équipé.
const ARME_DE := {FUSIL: "carabine", PRECISION: "precision"}
const Calques := preload("res://scripts/calques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const ObjetLance := preload("res://scripts/objet_lance.gd")
const ApercuLancer := preload("res://scripts/apercu_lancer.gd")
const Projectile := preload("res://scripts/projectile.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")
const FusilVue := preload("res://scripts/soldat/fusil_vue.gd")
const Meteorites := preload("res://scripts/meteorites.gd")
const Avion := preload("res://scripts/soldat/avion.gd")
const Interface := preload("res://scripts/soldat/interface_soldat.gd")
const Malus := preload("res://scripts/soldat/malus_soldat.gd")
const MondeHostile := preload("res://scripts/soldat/monde_hostile.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CorpsVise := preload("res://scripts/soldat/corps_vise.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
## Un rayon traverse au plus tant de capsules d'ennemis avant le décor.
const CAPSULES_MAX := 24
const LIRE_UN_CORPS_S := 0.1
## Le viseur dit ce qui est au bout jusqu'à cette distance ; au-delà, c'est le ciel.
const VISEUR_LOIN_M := 1000.0
## Une vraie explosion, celle de la boule de feu et des bombes du jeu (beaux_sorts.gd).
const FEU := "res://scenes/effets/feu.tscn"
const COMBAT_FINAL := &"punitions_boss_final"
## Calque d'affichage du corps du héros : sa caméra ne le dessine pas, son ombre reste.
const CORPS := 1 << 17

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var voulu := false     ## la façon est prise
var en_main := false   ## le fusil est levé en ce moment
var repose := false    ## T : il l'a reposé
var balles := 0
var grenades := 0
var recharge := 0.0    ## secondes avant la fin de la recharge
var part_visee := 0.0  ## 0 à la hanche, 1 à l'œil
var ecart := 0.0       ## degrés de plus, après une rafale
var au_viseur := INF   ## mètres jusqu'à ce qui est au milieu de la vue ; INF : le ciel
var arme := "carabine" ## celle qu'il a en main
## Le fusil que prendre() équipe quand aucun n'est en main : le dernier ramassé.
var fusil_voulu: String = FUSIL
var _ramasse := ""  # le fusil que l'épave donne, le temps de ramasser()
var _zoom := {}         # arme : grossissement de sa lunette en ce moment
var _zoom_voulu := {}   # arme : celui que la molette a choisi ; il y glisse
var _deux_dit := false  # la phrase des deux fusils, une fois
## Le pointeur libre (POINTEUR, Alt gauche) : tenu, ou laissé libre par un appui bref.
var _pointeur_tenu := false
var _pointeur_garde := false
var _pointeur_depuis := 0.0
var _pointeur_chiffre := false  # un chiffre pendant la touche tenue (Alt + 1 à 6) : rien n'est gardé
## Les réglages de l'arme en main : « fusil », ou « fusil » et « precision » réunis.
var fiche_arme: Dictionary = reglages["fusil"]
var _balles_de := {}        # ce qui reste dans le chargeur de l'arme posée
var _avant_changement := 0.0
var _a_la_lunette := false  # pour écrire au journal quand l'œil y entre et en sort
var _trop_loin := false     # pour écrire au journal quand le viseur passe la portée
var _portees_d_avant := {}  # dessin (numéro) -> [dessin, début, fin] : la lunette les a grossies
var accroupi := false
var vue: Camera3D
var fusil: Node3D
var avion: Node             ## son coup ultime (avion.gd)
var corps_vise: CorpsVise   ## le corps que ses balles touchent (corps_vise.gd)

var _facons: Node
var _carte: Node
var _joueur: CharacterBody3D
var _combat: Node
var _rig: Node3D
var _hud: CanvasLayer
var _champ_vise := 50.0     # degrés, pour le grossissement de la lunette
var _interface: Control
var _apercu: Node3D
var _camera_du_jeu: Camera3D
var _avant := {}            # ce que lever le fusil change, à remettre
var _corps := {}            # maillage du héros -> son calque
var _gachette := false
var _nouvel_appui := false
var _vise := false
var _grenade_tenue := false
var _avant_balle := 0.0
var _depuis_balle := INF
var _temps_joues := 0
var _choc := 0.0            # le coup de la balle sur la vue, de 1 à 0
var _avant_grenade := 0.0
var _recul := Vector2.ZERO  # degrés : côté, haut
var _hauteur := 0.0
var _fenetre_active := true
var _horloge := 0.0
var _plein_jusqu_a := -1.0  # il était à pleine vie : le coup laisse un reste
var _plancher := 0
var _sursauts := {}         # ennemi (numéro) -> heure de son dernier sursaut
var _chargeur := {}         # pour le journal : une ligne par chargeur
var _avant_replique := 0.0
var _encore_fragile := 0.0  # secondes, après avoir reposé le fusil
var malus: Control          ## « Vous n'avez rien à faire là ! » (malus_soldat.gd)
var monde: Node             ## le monde qui essaie de l'éliminer (monde_hostile.gd)
var _malus_la := false      # pour écrire au journal son arrivée et son départ
var _arme_vue := ""          # l'arme équipée à la dernière vérification
var _arme_d_avant := ""      # celle qu'il tenait avant le fusil : elle revient quand il est rendu
var _range_par := ""         # ce qui a rangé le fusil au sac
var _donnees: Node           # /root/Joueur, gardé : il sert encore quand la carte se ferme
var _s_equipe := false       # c'est lui qui change l'équipement : rien à suivre
var _reprise_demandee := false
var _liste_vue := false      # la liste « À tester » était ouverte à l'image d'avant
var _liste_prise := false    # ouverte fusil en main : le pointeur est à elle
var _baisse_par := ""        # la dernière raison de le baisser, pour dire ce qui le relève
var _malus_annonce := false # son nom passe en grand une fois, quand on devient le Soldat
var _avant_corps := 0.0     # avant de lire d'avance un corps de plus
var _secondes := -1         # celles de l'avion, déjà écrites


func _init() -> void:
	name = "SoldatDuFutur"


func _ready() -> void:
	_donnees = get_node("/root/Joueur")
	corps_vise = CorpsVise.new(reglages["fusil"])
	# Grossir quatre fois, c'est voir une image quatre fois plus étroite.
	_calculer_la_lunette()
	_facons = get_parent()
	_carte = _facons.get_parent()
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_rig = _joueur.camera_rig
	_hud = _carte.get_node("Hud")
	vue = Camera3D.new()
	vue.name = "VueDuSoldat"
	vue.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vue.near = 0.05
	vue.cull_mask &= ~CORPS
	add_child(vue)
	fusil = FusilVue.new(self)
	vue.add_child(fusil)
	avion = Avion.new(self)
	add_child(avion)
	avion.embarque.connect(_sur_l_avion.bind(true))
	avion.debarque.connect(_sur_l_avion.bind(false))
	_apercu = ApercuLancer.new()
	add_child(_apercu)
	_interface = Interface.new(self, _hud)
	var racine: Control = _hud.get_node("Racine")
	racine.add_child(_interface)
	racine.move_child(_interface, _hud.barre_sorts.get_index())  # sous les fenêtres
	malus = Malus.new(self)
	racine.add_child(malus)
	racine.move_child(malus, _hud.barre_sorts.get_index())
	monde = MondeHostile.new(self)
	add_child(monde)
	Commandes.ajouter("hostile", "aller droit à un palier du monde hostile (Soldat du futur)", _commande_du_monde)
	var evite := CoupEvite.de(_joueur)
	if evite != null:
		evite.evite.connect(_sur_esquive_parfaite.unbind(3))
	_facons.ajouter(ID, ["soldat du futur", "fusil"], prendre, rendre, possede_un_fusil)  # caché sans fusil
	_poser_l_action_du_pointeur()
	_activer(false)
	_equipement().change.connect(_sur_l_equipement)
	_donnees.personnage.pv_change.connect(_sur_la_vie)
	_donnees.inventaire.change.connect(_sur_le_sac)
	_arme_vue = _equipement().a_lui("arme")
	if fusil_equipe():  # une partie, une carte : le fusil était équipé, le Soldat revient
		_demander_la_reprise("fusil équipé à l'arrivée")


func _exit_tree() -> void:
	_rendre(false)  # la carte se ferme : l'équipement reste tel quel, pour la suivante
	if _equipement().change.is_connected(_sur_l_equipement):
		_equipement().change.disconnect(_sur_l_equipement)
	if _donnees.personnage.pv_change.is_connected(_sur_la_vie):
		_donnees.personnage.pv_change.disconnect(_sur_la_vie)
	if _donnees.inventaire.change.is_connected(_sur_le_sac):
		_donnees.inventaire.change.disconnect(_sur_le_sac)
	_voir_loin(false)
	Commandes.oublier("hostile")
	Meteorites.plus_souvent = 1.0
	Meteorites.plus_pres = 1.0


func _commande_du_monde(mots: PackedStringArray) -> String:
	return monde.aller_au_palier(int(mots[0]) if not mots.is_empty() else 3)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_fenetre_active = true
	elif quoi == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_fenetre_active = false
		_pointeur_tenu = false  # Alt+Tab : la touche lâchée ailleurs ne revient pas
		_tout_relacher()
	elif quoi == NOTIFICATION_PAUSED:
		_tout_relacher()


func _activer(oui: bool) -> void:
	set_process(oui)
	set_physics_process(oui)
	set_process_input(oui)
	set_process_shortcut_input(oui)
	set_process_unhandled_input(oui)


# --- Prendre, lever, baisser, rendre ---------------------------------------------------

## Appelée par facons_de_jouer.gd. "" : c'est fait.
func prendre() -> String:
	if not _combat.est_vivant():
		return "Pas maintenant"
	voulu = true
	repose = false
	_prendre_l_arme("carabine")
	_balles_de = {}
	balles = int(fiche_arme["balles"])
	grenades = int(reglages["grenade"]["nombre"])
	recharge = 0.0
	_avant_grenade = 0.0
	_avant_replique = 3.0
	_chargeur = {}
	_malus_annonce = false
	_reprise_demandee = false
	var refus := _mettre_le_fusil()
	if refus != "":
		voulu = false
		return refus
	_prendre_l_arme(ARME_DE[fusil_en_main()])
	balles = int(fiche_arme["balles"])
	_range_par = ""
	_baisse_par = "pris"
	_dire_les_deux_fusils()
	_activer(true)
	_suivre_la_situation()
	return ""


## Le héros d'avant revient tel quel : le fusil au sac, son arme en main. Peut être appelée
## deux fois. Une partie chargée garde l'équipement qu'elle dit.
func rendre() -> void:
	var pourquoi: String = _facons.pourquoi_rendue if _facons != null else ""
	var garder: bool = pourquoi in ["partie chargée", "carte quittée"]
	# Mort : le fusil se perd tel qu'il était, en main compris, avant d'être rangé.
	if pourquoi == "mort" and is_inside_tree() and possede_un_fusil():
		_perdre_les_fusils("mort")
	_rendre(not garder and is_inside_tree())
	if is_inside_tree() and fusil_equipe():
		_demander_la_reprise("partie chargée, le fusil équipé")


func _rendre(ranger: bool) -> void:
	var etait_pris := voulu
	voulu = false
	_encore_fragile = 0.0
	if avion != null:
		avion.couper("rendu")
	_baisser("rendu")
	if _combat != null and _combat.facon == self:
		_combat.facon = null
	_activer(false)
	_suivre_le_malus()  # rendu, plus rien ne tourne : il part tout de suite
	if ranger and etait_pris:
		_ranger_le_fusil()


func _equipement() -> Equipement:
	return _donnees.personnage.equipement


## Un fusil du Soldat est à la place de l'arme, à lui (pas prêté).
func fusil_equipe() -> bool:
	return fusil_en_main() != ""


## L'objet fusil équipé, "" si aucun.
func fusil_en_main() -> String:
	var cle: String = _equipement().a_lui("arme")
	return cle if cle in FUSILS else ""


## Vrai si ce fusil est au sac.
func au_sac(cle: String) -> bool:
	return _donnees.inventaire.possede(cle, 1)


## Ramasser un fusil (l'épave) : il est donné et équipé ; le Soldat commence s'il ne l'était pas.
func ramasser(cle: String) -> String:
	fusil_voulu = cle
	_ramasse = cle
	var refus: String
	if voulu and _facons != null and _facons.en_cours == ID:
		refus = _mettre_le_fusil()
	else:
		refus = _facons.prendre(ID) if _facons != null else "Pas maintenant"
	_ramasse = ""
	return refus


## Vrai si le héros a un fusil du Soldat : en main, au sac ou dans le coffre du compte.
func possede_un_fusil() -> bool:
	for cle: String in FUSILS:
		if possede(cle):
			return true
	return false


## Vrai si le héros a ce fusil : en main, au sac ou dans le coffre du compte.
func possede(cle: String) -> bool:
	var coffre: Inventaire = _coffre_du_compte()
	return _equipement().a_lui("arme") == cle or au_sac(cle) or coffre != null and coffre.possede(cle, 1)


func _coffre_du_compte() -> Inventaire:
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	return sauvegarde.coffre if sauvegarde != null else null


# La mort fait perdre les fusils, partout : il faudra retourner à l'épave. Avant façons_de_jouer.gd,
# qui rend le Soldat juste après (il est son enfant : branché plus tôt).
func _sur_la_vie(pv: int, _pv_max: int) -> void:
	if pv <= 0 and possede_un_fusil():
		_perdre_les_fusils("mort")


func _perdre_les_fusils(pourquoi: String) -> void:
	if get_node("/root/Sauvegarde").quete_refaite():
		return  # le héros garde tous ses objets à la mort (histoire/refaire_la_quete.gd)
	var perdus: Array[String] = []
	var lesquels: Array[String] = []
	var coffre: Inventaire = _coffre_du_compte()
	_s_equipe = true
	for cle: String in FUSILS:
		if possede(cle):
			lesquels.append(cle)
		if _equipement().a_lui("arme") == cle:
			_equipement().retirer_objet("arme")
			_ajouter_une_fois(perdus, "en main")
			if _arme_d_avant != "" and _donnees.inventaire.possede(_arme_d_avant, 1):
				_donnees.equiper("arme", _arme_d_avant)
		var au_sac: int = _donnees.inventaire.compter(cle)
		if au_sac > 0:
			_donnees.inventaire.retirer(cle, au_sac)
			_ajouter_une_fois(perdus, "au sac")
		if coffre != null and coffre.possede(cle, 1):
			coffre.retirer(cle, coffre.compter(cle))
			_ajouter_une_fois(perdus, "au coffre")
	_s_equipe = false
	_arme_vue = _equipement().a_lui("arme")
	_noter("fusil perdu (%s) : %s (%s) ; l'épave l'attend" % [pourquoi, ", ".join(perdus), ", ".join(lesquels)])


func _ajouter_une_fois(liste: Array[String], quoi: String) -> void:
	if not quoi in liste:
		liste.append(quoi)


func _nom_de(cle: String) -> String:
	return str(Catalogue.obtenir_objet(cle).get("nom", cle)) if cle != "" else "les mains vides"


# Prendre le Soldat : le fusil dans le sac s'il n'y est pas, puis à la place de l'arme. Sac plein :
# rien ne change, un message le dit. "" : il est équipé.
# Un fusil déjà en main reste. Sinon le dernier voulu s'il est au sac, un autre au sac, ou le voulu,
# donné. Ramassé (l'épave) : celui-là, donné s'il le faut, change de place avec celui en main.
# Une autre arme garde sa place au sac pour le retour.
func _mettre_le_fusil() -> String:
	if _ramasse == "" and fusil_equipe():
		return ""
	var cle := _ramasse if _ramasse != "" else fusil_voulu
	if _ramasse == "" and not au_sac(cle):
		for autre: String in FUSILS:
			if au_sac(autre):
				cle = autre
				break
	if fusil_en_main() == cle:
		return ""
	var donnees := get_node("/root/Joueur")
	var sac: Inventaire = donnees.inventaire
	if not sac.possede(cle, 1):
		if sac.place_pour(cle) <= 0:
			_noter("fusil : sac plein, rien n'est donné ni perdu")
			return "Sac plein : fais une place pour le fusil"
		sac.ajouter(cle, 1)
		_noter("fusil donné, dans le sac : " + cle)
	var avant: String = _equipement().a_lui("arme")
	if not avant in FUSILS:
		_arme_d_avant = avant
	_s_equipe = true
	var fait: bool = donnees.equiper("arme", cle)
	_s_equipe = false
	_arme_vue = _equipement().a_lui("arme")
	if not fait:
		_noter("fusil : il ne s'équipe pas ici")
		return "Le fusil ne s'équipe pas ici"
	_noter("fusil équipé, à la place de : %s (au sac) ; %s" % [_nom_de(avant), cle])
	if voulu and avant in FUSILS:
		_passer_a(ARME_DE[cle])
	_dire_les_deux_fusils()
	return ""


# Rendu : le fusil au sac, et l'arme d'avant revient si elle y est encore.
func _ranger_le_fusil() -> void:
	if not fusil_equipe():
		return
	var donnees := get_node("/root/Joueur")
	_s_equipe = true
	if _arme_d_avant != "" and donnees.inventaire.possede(_arme_d_avant, 1):
		donnees.equiper("arme", _arme_d_avant)
	else:
		donnees.desequiper("arme")
	_s_equipe = false
	_arme_vue = _equipement().a_lui("arme")
	_noter("fusil rangé au sac, le Soldat rendu ; en main : %s" % _nom_de(_arme_vue))


func _demander_la_reprise(raison: String) -> void:
	if _reprise_demandee or _facons == null:
		return
	_reprise_demandee = true
	_noter("le Soldat revient : " + raison)
	_reprendre.call_deferred()


func _reprendre() -> void:
	_reprise_demandee = false
	if is_inside_tree() and fusil_equipe() and not voulu and _combat.est_vivant():
		_facons.prendre(ID)


# Le sac, un coffre : une autre arme range le fusil au sac ; le fusil équipé le fait revenir.
func _sur_l_equipement() -> void:
	if _s_equipe:
		return
	var arme := _equipement().a_lui("arme")
	if arme == _arme_vue:
		return
	var avant := _arme_vue
	_arme_vue = arme
	if arme in FUSILS:
		if not avant in FUSILS:
			_arme_d_avant = avant  # au sac à sa place : elle reviendra quand il sera rendu
		if voulu:
			_noter("fusil repris : équipé depuis le sac (%s)" % arme)
			if ARME_DE[arme] != self.arme:
				_passer_a(ARME_DE[arme])
		else:
			_demander_la_reprise("fusil équipé depuis le sac")
	elif avant in FUSILS and voulu:
		_range_par = "%s équipée" % _nom_de(arme) if arme != "" else "retiré"
		_noter("fusil rangé au sac : " + _range_par)


## Pourquoi le fusil ne peut pas être levé ici, "" s'il le peut.
func _empeche() -> String:
	if avion.en_vol:
		return ""
	if not fusil_equipe():
		return "rangé : " + _range_par
	if repose:
		return "reposé"
	if _combat.longue_vue_en_main or VolMJ.en_vol(_joueur):
		return "longue-vue"
	if _joueur.get_node("RetourAuSpawn").en_cours():
		return "mort"
	if _joueur.get_node("VolPlane").actif():
		return "vol"
	if not _joueur.is_physics_processing():
		return "scène"
	if get_tree().get_node_count_in_group(COMBAT_FINAL) > 0:
		return "boss final"
	var active := get_viewport().get_camera_3d()
	return "" if active == vue or active == _rig.get_node("PitchPivot/SpringArm3D/Camera3D") else "scène"


func _suivre_la_situation() -> void:
	var raison := _empeche()
	if en_main and raison != "":
		_baisser(raison)
	elif voulu and not en_main and raison == "":
		_lever()
	# Une scène finie rend la caméra d'avant elle : si c'était la nôtre, le jeu reprend la sienne.
	elif not en_main and vue.current and is_instance_valid(_camera_du_jeu):
		_camera_du_jeu.make_current()


func _lever() -> void:
	en_main = true
	_liste_vue = _liste_ouverte()
	_liste_prise = false
	_combat.interrompre()
	if _combat.sorts_talents != null:
		_combat.sorts_talents.tout_arreter()  # ni bulle ni course en cours
	_combat.facon = self
	var sorts: CarnetSorts = get_node("/root/Joueur").personnage.sorts
	var cases := sorts.barre_a_lui()
	cases.fill("")
	sorts.preter(cases)
	_hud.barre_sorts.visible = false
	_montrer_les_talents(false)
	_avant = {"bas": _rig.pitch_min_deg, "haut": _rig.pitch_max_deg, "sensibilite": _rig.sensibilite}
	_rig.pitch_min_deg = reglages["vue"]["regard_bas"]
	_rig.pitch_max_deg = reglages["vue"]["regard_haut"]
	_camera_du_jeu = _rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	vue.far = _camera_du_jeu.far
	vue.environment = _camera_du_jeu.environment
	vue.attributes = _camera_du_jeu.attributes
	_cacher_le_corps()
	_hauteur = reglages["vue"]["hauteur_debout_m"]
	_recul = Vector2.ZERO
	part_visee = 0.0
	_placer_la_vue()
	vue.make_current()
	_montrer_le_chargeur()
	_son("soldat_fusil_leve")
	var touches := get_node_or_null("/root/Touches")
	if touches != null:
		touches.voir("arme")  # ses touches se montrent désormais dans Options, Touches
	_noter("fusil levé (%s) en %s ; portée %.0f m, lunette ×%.0f ; %s de côté, %s tournent" % [
		"pris" if _baisse_par == "pris" else "après : " + _baisse_par, get_node("/root/Debug").lieu(_joueur.global_position), portee_du_tir(), grossit(),
		NomsDeTouches.des_actions(["pivoter_gauche", "pivoter_droite"]), NomsDeTouches.des_actions(["pas_gauche", "pas_droite"])])
	_voir_loin(true)
	leve.emit()


func _baisser(raison: String) -> void:
	if not en_main:
		return
	en_main = false
	_pointeur_tenu = false
	_pointeur_garde = false
	_tout_relacher()
	accroupi = false
	corps_vise.oublier()
	_ecrire_le_chargeur()
	# Reposer le fusil juste avant un coup ne l'évite pas : il reste fragile un moment.
	_encore_fragile = reglages["fragile"]["apres_l_avoir_repose_s"] if raison.begins_with("reposé") or raison.begins_with("rangé") else 0.0
	_baisse_par = raison
	if _encore_fragile == 0.0 and _combat.facon == self:
		_combat.facon = null
	get_node("/root/Joueur").personnage.sorts.rendre()
	if is_instance_valid(_hud):
		_hud.barre_sorts.visible = true
		_montrer_les_talents(true)
		_hud.rendre_la_mana()
	_joueur.part_d_allure = 0.0
	_rendre_le_corps()
	_rig.vue_libre = false
	_rig.a_d_de_cote = false
	_rig.pitch_min_deg = _avant["bas"]
	_rig.pitch_max_deg = _avant["haut"]
	_rig.sensibilite = _avant["sensibilite"]
	_rig.tourner(0.0, 0.0, false)  # ramène le regard dans ses bornes
	if vue.is_inside_tree() and vue.current and is_instance_valid(_camera_du_jeu):
		_camera_du_jeu.make_current()
	_noter("fusil baissé : " + raison)
	_voir_loin(false)
	_grossir_les_ennemis(1.0)
	_a_la_lunette = false
	baisse.emit()


func _tout_relacher() -> void:
	_gachette = false
	_nouvel_appui = false
	_vise = false
	_grenade_tenue = false
	if avion != null:
		avion.relacher()
	if _apercu != null:
		_apercu.cacher()


# Il n'a aucun talent : ni bouton, ni fenêtre, ni message. Ceux du héros l'attendent.
func _montrer_les_talents(oui: bool) -> void:
	if _hud.bouton_talents != null:
		_hud.bouton_talents.visible = oui
	if not oui and _hud.panneau_talents != null and _hud.panneau_ouvert == _hud.panneau_talents:
		_hud._fermer_tous_les_panneaux()


# Le corps passe sur un calque que seule sa caméra ignore : son ombre reste au sol, et toute
# autre caméra le voit comme avant.
func _cacher_le_corps() -> void:
	for maille: GeometryInstance3D in _joueur.knight.find_children("*", "GeometryInstance3D", true, false):
		if not _corps.has(maille):
			_corps[maille] = maille.layers
			maille.layers = CORPS


func _rendre_le_corps() -> void:
	for maille: Variant in _corps:
		if is_instance_valid(maille):
			maille.layers = _corps[maille]
	_corps.clear()


# --- Ce que CombatJoueur demande (« facon ») -------------------------------------------

## Aucun sort, aucun coup automatique : seulement la roulade.
func interdit(capacite: Dictionary) -> bool:
	return en_main and capacite.get("id", "") != ROULADE


func toucher(_index: int) -> bool:
	return en_main  # les touches 1 à 6 sont à lui


func part_recue() -> float:
	return reglages["fragile"]["part_recue"]


## Vrai tant que le malus agit : fusil en main, et encore un moment après l'avoir reposé.
func malus_actif() -> bool:
	return en_main or _encore_fragile > 0.0 and _combat.facon == self


# Le malus suit la fragilité : il arrive avec le fusil, reste 1,5 s après, sans jamais se dissiper.
func _suivre_le_malus() -> void:
	var la := malus_actif()
	if malus != null:
		malus.montrer(la, INF if en_main else maxf(_encore_fragile, 0.0))
	if la == _malus_la:
		return
	_malus_la = la
	var meteorites: Dictionary = reglages["meteorites"]
	Meteorites.plus_souvent = float(meteorites["plus_souvent"]) if la else 1.0
	Meteorites.plus_pres = float(meteorites["plus_pres"]) if la else 1.0
	if malus == null:
		return
	var lignes: Array[String] = malus.lignes()
	_noter("malus %s : %s" % ["arrivé" if la else "parti", " ; ".join(lignes)])
	if la and not _malus_annonce:
		_malus_annonce = true
		malus.annoncer()


## Depuis la pleine vie, aucun coup ne tue, ni ceux qui arrivent avec lui.
func limiter(perte: int) -> int:
	if malus_actif():
		_noter("malus : coup aggravé, %d au lieu d'environ %d (×%.2f)" % [perte, roundi(perte / part_recue()), part_recue()])
	var pv: int = _combat.stats.pv_courants
	var maximum: int = _combat.stats.pv_max
	var fragile: Dictionary = reglages["fragile"]
	if pv >= maximum:
		_plein_jusqu_a = _horloge + float(fragile["repit_s"])
		_plancher = ceili(maximum * float(fragile["reste_au_pire"]))
	if _horloge > _plein_jusqu_a:
		return perte
	var permise := mini(perte, maxi(pv - _plancher, 0))
	if permise < perte:
		_noter("coup retenu : %d au lieu de %d, il restait la pleine vie" % [permise, perte])
	return permise


# --- À chaque image --------------------------------------------------------------------

func _process(delta: float) -> void:
	_suivre_la_situation()
	if not en_main:
		return
	_suivre_la_liste()
	var a_la_vue := _souris_a_la_vue()
	if a_la_vue != _rig.vue_libre:
		_noter("pointeur %s" % ("repris par la vue" if a_la_vue else "rendu : " + _ce_qui_le_prend()))
	_rig.vue_libre = a_la_vue
	if not _rig.vue_libre:
		_tout_relacher()
	_taire_les_invites.call_deferred()
	# À pied : A et D font les pas de côté, Q et E tournent. À bord, A et D sont à l'avion.
	_rig.a_d_de_cote = not avion.en_vol
	if avion.en_vol:
		avion.mener(delta)
		_montrer_l_avion()
		return
	var fiche: Dictionary = reglages["vue"]
	part_visee = move_toward(part_visee, float(_vise and recharge <= 0.0), delta / float(fiche["passage_s"]))
	_hauteur = move_toward(_hauteur, fiche["hauteur_accroupi_m" if accroupi else "hauteur_debout_m"], 5.0 * delta)
	_recul = _recul.move_toward(Vector2.ZERO, float(reglages["recul_deg"]["revient_par_s"]) * maxf(_recul.length(), 0.2) * delta)
	_choc = maxf(_choc - delta * 11.0, 0.0)
	_glisser_le_zoom(delta)
	_rig.sensibilite = float(_avant["sensibilite"]) * vue.fov / float(fiche["champ"])
	_placer_la_vue()
	if _grenade_tenue:
		_apercu.montrer(_chemin_de_la_grenade(), reglages["grenade"]["rayon_m"])


func _placer_la_vue() -> void:
	var fiche: Dictionary = reglages["vue"]
	var champ := lerpf(fiche["champ"], _champ_vise, smoothstep(0.0, 1.0, part_visee))
	vue.fov = champ * (1.0 + float(fiche["choc_champ"]) * _choc / float(fiche["champ"]))
	var tangage: float = _rig.pitch_pivot.rotation.x + deg_to_rad(_recul.y)
	vue.global_transform = Transform3D(
		Basis.from_euler(Vector3(clampf(tangage, -1.55, 1.55), _rig.rotation.y + deg_to_rad(_recul.x), 0.0)),
		_joueur.get_global_transform_interpolated().origin + Vector3.UP * _hauteur)
	vue.global_position += vue.global_basis.z * float(fiche["choc_recul_m"]) * _choc


# La souris est au regard : ni pause, ni fenêtre, et le jeu est au premier plan. La liste
# « À tester » reste ouverte en jeu : ouverte fusil en main (F2), elle prend le pointeur pour
# qu'on la coche ; déjà là quand il le lève, elle le lui laisse (choix provisoire).
func _souris_a_la_vue() -> bool:
	var menu := _carte.get_node_or_null("MenuPause")
	return en_main and _fenetre_active and not get_tree().paused and (menu == null or not menu.fenetre_ouverte()) \
		and not _liste_prise and not pointeur_libre()


## Vrai tant que la touche POINTEUR le laisse libre : la vue ne tourne pas, le fusil ne tire pas.
func pointeur_libre() -> bool:
	return _pointeur_tenu or _pointeur_garde


func _poser_l_action_du_pointeur() -> void:
	if InputMap.has_action(POINTEUR):
		return
	InputMap.add_action(POINTEUR)
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_ALT
	touche.location = KEY_LOCATION_LEFT
	InputMap.action_add_event(POINTEUR, touche)


# Tenue : libre jusqu'à ce qu'on la lâche. Brève : libre jusqu'au prochain appui ou au prochain
# clic dans la vue (_unhandled_input), qui ne tire pas. Un chiffre pendant qu'elle est tenue (Alt + 1 à 6, les
# objets) reprend le pointeur et ne garde rien. Vrai : l'événement est à elle.
func _suivre_la_touche_du_pointeur(evenement: InputEvent) -> bool:
	if evenement is InputEventKey and evenement.is_action(POINTEUR) and not evenement.is_echo():
		if evenement.pressed:
			if _pointeur_garde:
				_pointeur_garde = false
				_noter("pointeur : repris (deuxième appui)")
				return false
			_pointeur_tenu = true
			_pointeur_chiffre = false
			_pointeur_depuis = _horloge
		elif _pointeur_tenu:
			_pointeur_tenu = false
			if not _pointeur_chiffre and _horloge - _pointeur_depuis <= float(reglages["pointeur"]["bref_s"]):
				_pointeur_garde = true
				_noter("pointeur : laissé libre (appui bref)")
		return false
	if evenement is InputEventKey and evenement.pressed and _pointeur_tenu \
			and evenement.physical_keycode >= KEY_1 and evenement.physical_keycode <= KEY_6:
		_pointeur_tenu = false
		_pointeur_chiffre = true
		return false
	return false


# Laissé libre, un clic que l'interface n'a pas pris est dans la vue : il reprend le pointeur
# et ne tire pas.
func _unhandled_input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton and evenement.pressed and _pointeur_garde and not _pointeur_tenu and en_main:
		_pointeur_garde = false
		_noter("pointeur : repris (clic dans la vue, sans tirer)")
		get_viewport().set_input_as_handled()


# En vue du fusil, le clic droit vise : l'invite « Clic droit : dépecer » d'un corps se tait.
func _taire_les_invites() -> void:
	if not en_main:
		return
	for corps: Node in get_tree().get_nodes_in_group("ennemis"):
		for signe: String in ["SigneButin", "SigneDepecage"]:
			var invite := corps.get_node_or_null(signe + "/Invite") as Label3D
			if invite != null and invite.visible and invite.text.begins_with("Clic droit"):
				invite.visible = false


func _suivre_la_liste() -> void:
	var ouverte := _liste_ouverte()
	if ouverte and not _liste_vue:
		_liste_prise = true
	elif not ouverte:
		_liste_prise = false
	_liste_vue = ouverte


# Pour le journal : ce qui a pris le pointeur.
func _ce_qui_le_prend() -> String:
	if not _fenetre_active:
		return "le jeu n'est plus au premier plan"
	if get_tree().paused:
		return "pause"
	if _liste_prise:
		return "liste « À tester »"
	if is_instance_valid(_hud) and _hud.panneau_ouvert != null:
		return _hud._nom_du_panneau(_hud.panneau_ouvert)
	var carte := _carte.get_node_or_null("Carte")
	if carte != null and carte.est_ouverte():
		return "carte"
	return "une fenêtre"


func _liste_ouverte() -> bool:
	for chemin: String in ["Essais/PanneauEssais", "PanneauEssais"]:
		var liste := _carte.get_node_or_null(chemin)
		if liste != null and liste.est_ouvert():
			return true
	return false


func _physics_process(delta: float) -> void:
	_horloge += delta
	_avant_balle = maxf(_avant_balle - delta, -delta)
	_depuis_balle += delta
	if _depuis_balle > float(reglages["ecart_deg"]["retombe_apres_s"]):
		ecart = maxf(ecart - float(reglages["ecart_deg"]["retombe_par_s"]) * delta, 0.0)
	_faire_revenir_les_grenades(delta)
	if _encore_fragile > 0.0:
		_encore_fragile -= delta
		if _encore_fragile <= 0.0 and not en_main and _combat.facon == self:
			_combat.facon = null
	_suivre_le_malus()
	# Rangé au sac, ses 1,5 s passées : le Soldat est rendu. Le fusil équipé le fera revenir.
	if voulu and not fusil_equipe() and _encore_fragile <= 0.0 and not avion.en_vol:
		_facons.rendre("fusil rangé au sac")
		return
	if not en_main or avion.en_vol:
		return
	_avant_corps -= delta
	if _avant_corps <= 0.0:
		_avant_corps = LIRE_UN_CORPS_S
		corps_vise.preparer(get_tree().get_nodes_in_group("ennemis"), vue.global_position, portee_du_tir())
	if recharge > 0.0:
		recharge -= delta
		_jouer_les_temps()
		if recharge <= 0.0:
			_remplir()
	_avant_changement = maxf(_avant_changement - delta, 0.0)
	# Coup par coup : une balle par appui, et le verrou entre deux.
	if _gachette and peut_tirer() and _avant_balle <= 0.0 and (_nouvel_appui or not fiche_arme.get("coup_par_coup", false)):
		_tirer()
	_mesurer_le_viseur()
	_choisir_l_allure()
	_faire_parler(delta)


# Fusil en main, les ennemis existent et s'éveillent plus loin (bulle_monde.gd) : on n'en voit
# aucun apparaître, lunette comprise. Pour lui seul : baissé, tout revient.
func _voir_loin(oui: bool) -> void:
	var fiche: Dictionary = reglages["loin"]
	var avant := Bulle.entree_ennemis()
	Bulle.ennemis_de_plus = float(fiche["ennemis_de_plus_m"]) if oui else 0.0
	Bulle.actif_de_plus = float(fiche["actif_de_plus_m"]) if oui else 0.0
	if not is_equal_approx(avant, Bulle.entree_ennemis()):
		_noter("ennemis chargés jusqu'à %.0f m, éveillés jusqu'à %.0f m ; %d éveillés en ce moment" % [
			Bulle.entree_ennemis(), Bulle.rayon_actif(), ennemis_eveilles()])


# Dans la lunette, un ennemi lointain se voit de près : il garde son détail jusqu'à autant
# de fois plus loin (visibility_range de Godot), comme le ferait la longue-vue.
func _grossir_les_ennemis(fois: float) -> void:
	if fois <= 1.0:
		for avant: Array in _portees_d_avant.values():
			if is_instance_valid(avant[0]):
				avant[0].visibility_range_begin = avant[1]
				avant[0].visibility_range_end = avant[2]
		_portees_d_avant.clear()
		return
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		for dessin: GeometryInstance3D in ennemi.find_children("*", "GeometryInstance3D", true, false):
			var cle := dessin.get_instance_id()
			if _portees_d_avant.has(cle) or dessin.visibility_range_begin == 0.0 and dessin.visibility_range_end == 0.0:
				continue
			_portees_d_avant[cle] = [dessin, dessin.visibility_range_begin, dessin.visibility_range_end]
			dessin.visibility_range_begin *= fois
			dessin.visibility_range_end *= fois


## Combien d'ennemis calculent et bougent en ce moment : pour mesurer ce que coûte de voir loin.
func ennemis_eveilles() -> int:
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		var lecteur = e.get("lecteur")
		return lecteur is AnimationMixer and lecteur.active).size()


## Au-delà, une balle ne fait rien.
func portee_du_tir() -> float:
	return fiche_arme["portee_m"]


# Un rayon par image, au milieu de la vue : le viseur dit si c'est trop loin.
func _mesurer_le_viseur() -> void:
	var depart := vue.global_position
	var rayon := PhysicsRayQueryParameters3D.create(depart, depart - vue.global_basis.z * VISEUR_LOIN_M,
		Calques.OBSTACLES | Calques.PERSONNAGES, [_joueur.get_rid()])
	var coup := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	au_viseur = INF if coup.is_empty() else depart.distance_to(coup["position"])
	var loin := au_viseur > portee_du_tir()
	if loin != _trop_loin:
		_trop_loin = loin
		_noter("viseur : %s" % (("trop loin, %.0f m" % au_viseur if au_viseur < INF else "le ciel") if loin else "à portée, %.0f m" % au_viseur))
	if _a_la_lunette and Engine.get_physics_frames() % 12 == 0:
		_grossir_les_ennemis(grossit())  # ceux qui viennent d'arriver
	if dans_la_lunette() != _a_la_lunette:
		_a_la_lunette = not _a_la_lunette
		_grossir_les_ennemis(grossit() if _a_la_lunette else 1.0)
		_noter("lunette : l'œil y entre, ×%.0f" % grossit() if _a_la_lunette else "lunette : l'œil en sort")


func _choisir_l_allure() -> void:
	var allures: Dictionary = reglages["allure"]
	var court := Input.is_action_pressed("marcher") and not _gachette and not accroupi and part_visee == 0.0
	_joueur.part_d_allure = float(allures["accroupi" if accroupi else "course" if court else "marche"]) \
		* lerpf(1.0, allures["vise"], part_visee)


func court() -> bool:
	return _joueur.part_d_allure > 1.0 and _joueur.en_deplacement


# --- Le fusil --------------------------------------------------------------------------

func peut_tirer() -> bool:
	return en_main and recharge <= 0.0 and _combat.est_vivant() and not _combat.en_dash() \
		and not Etourdissement.est_etourdi(_joueur)


## [param oui] : la gâchette est pressée, ou relâchée.
func presser_la_gachette(oui: bool) -> void:
	if oui and not _gachette:
		_nouvel_appui = true
		if balles == 0 and recharge <= 0.0:
			_son("soldat_vide")
			recharger()
	_gachette = oui


func viser(oui: bool) -> void:
	_vise = oui


func recharger() -> bool:
	if not en_main or recharge > 0.0 or balles >= int(fiche_arme["balles"]):
		return false
	recharge = fiche_arme["recharge_s"]
	_temps_joues = 0
	_ecrire_le_chargeur()
	_montrer_le_chargeur()
	recharge_commencee.emit(recharge)
	return true


## Où en est la recharge, de 0 à 1.
func part_de_recharge() -> float:
	return 1.0 - recharge / float(fiche_arme["recharge_s"]) if recharge > 0.0 else 0.0


# Le chargeur sort, le neuf entre, la culasse claque : l'arme bouge et sonne aux mêmes instants.
func _jouer_les_temps() -> void:
	var temps: Array = reglages["temps_de_recharge"]["ordre"]
	while _temps_joues < temps.size() and part_de_recharge() >= float(reglages["temps_de_recharge"][temps[_temps_joues]]):
		_son("soldat_" + temps[_temps_joues])
		temps_de_recharge.emit(temps[_temps_joues])
		_temps_joues += 1


func _remplir() -> void:
	recharge = 0.0
	balles = int(fiche_arme["balles"])
	_montrer_le_chargeur()
	recharge_finie.emit()


## Combien la lunette de l'arme en main grossit : son réglage, puis ce que la molette a choisi.
func grossit() -> float:
	return float(_zoom.get(arme, fiche_arme.get("lunette_grossit", reglages["vue"]["lunette_grossit"])))


## Clic droit tenu, la molette règle la lunette, entre les bornes de l'arme (lunette_de) ; chaque
## arme garde le sien. Le grossissement y glisse en lunette_glisse_s.
func zoomer(crans: int) -> void:
	var bornes: Array = fiche_arme.get("lunette_de", [grossit(), grossit()])
	var avant: float = float(_zoom_voulu.get(arme, grossit()))
	var voulu := clampf(avant * pow(float(reglages["vue"]["lunette_cran"]), crans), float(bornes[0]), float(bornes[1]))
	_zoom_voulu[arme] = voulu
	if not is_equal_approx(voulu, avant):
		_noter("lunette : ×%.1f (%s)" % [voulu, arme])


func _glisser_le_zoom(delta: float) -> void:
	if not _zoom_voulu.has(arme):
		return
	var voulu: float = _zoom_voulu[arme]
	var ici := grossit()
	if is_equal_approx(ici, voulu):
		return
	# Presque tout le chemin en lunette_glisse_s, puis il s'y pose.
	var suivant := ici * pow(voulu / ici, clampf(3.0 * delta / float(reglages["vue"]["lunette_glisse_s"]), 0.0, 1.0))
	if absf(suivant / voulu - 1.0) < 0.01:
		suivant = voulu
	_zoom[arme] = suivant
	_calculer_la_lunette()
	if suivant == voulu and _a_la_lunette:
		_grossir_les_ennemis(1.0)
		_grossir_les_ennemis(grossit())


func _sur_le_sac() -> void:
	if voulu:
		_dire_les_deux_fusils()


# La première fois qu'il a les deux fusils, une phrase dit la touche.
func _dire_les_deux_fusils() -> void:
	if _deux_dit or not FUSILS.all(func(cle: String) -> bool: return _equipement().a_lui("arme") == cle or au_sac(cle)):
		return
	_deux_dit = true
	_dire(reglages["deux_fusils"])
	_noter("deux fusils : la phrase de la molette dite")


# Grossir quatre fois, c'est voir une image quatre fois plus étroite.
func _calculer_la_lunette() -> void:
	_champ_vise = rad_to_deg(2.0 * atan(tan(deg_to_rad(reglages["vue"]["champ"]) / 2.0) / grossit()))


func _prendre_l_arme(nom: String) -> void:
	arme = nom
	fiche_arme = reglages["fusil"] if nom == "carabine" else reglages["fusil"].merged(reglages[nom], true)
	_calculer_la_lunette()


## La molette : l'autre arme, chacune garde son chargeur. Pas à bord, ni pendant le geste.
## Une recharge commencée est perdue.
## Il faut avoir l'autre fusil au sac : il prend la place de celui en main, qui va au sac.
func changer_d_arme() -> bool:
	if not en_main or avion.en_vol or _avant_changement > 0.0:
		return false
	var tenu := fusil_en_main()
	var autre: String = FUSILS[(FUSILS.find(tenu) + 1) % FUSILS.size()]
	if not au_sac(autre):
		_noter("molette : un seul fusil (%s), l'autre n'est pas au sac" % tenu)
		return false
	_s_equipe = true
	var fait: bool = _donnees.equiper("arme", autre)
	_s_equipe = false
	_arme_vue = _equipement().a_lui("arme")
	if not fait:
		return false
	_passer_a(ARME_DE[autre])
	return true


# L'arme en main change : chacune garde son chargeur, le geste empêche de tirer un instant.
func _passer_a(nom: String) -> void:
	_ecrire_le_chargeur()
	_balles_de[arme] = balles
	_prendre_l_arme(nom)
	balles = int(_balles_de.get(arme, fiche_arme["balles"]))
	recharge = 0.0
	_temps_joues = 0
	_avant_changement = reglages["fusil"]["changement_s"]
	_avant_balle = maxf(_avant_balle, _avant_changement)
	ecart = 0.0
	_montrer_le_chargeur()
	_son("soldat_fusil_leve")
	_noter("arme : %s, %d / %d balles, portée %.0f m, lunette ×%.0f" % [arme, balles, int(fiche_arme["balles"]), portee_du_tir(), grossit()])
	arme_changee.emit(arme)


## Vrai quand l'œil est dans la lunette : l'arme ne se voit plus, l'image est grossie.
func dans_la_lunette() -> bool:
	return part_visee > 0.8 and en_main and not avion.en_vol


## L'arme ne se dessine pas : l'œil est dans la lunette, ou l'image y est déjà bien grossie
## (elle cacherait ce qui est visé), à chaque image, quoi qu'il arrive à l'arme.
func arme_cachee() -> bool:
	if not en_main or avion.en_vol:
		return false
	return dans_la_lunette() or vue != null and vue.fov < float(reglages["vue"]["champ"]) * 0.8


## Écart d'une balle tirée maintenant, en degrés.
func ecart_total() -> float:
	var fiche: Dictionary = reglages["ecart_deg"]
	var base := lerpf(fiche["hanche"], fiche["vise"], part_visee)
	if _joueur.en_deplacement:
		base += float(fiche["en_marchant"]) * (1.0 - part_visee * 0.8)
	return (base + ecart) * (float(fiche["accroupi_part"]) if accroupi else 1.0)


func _tirer() -> void:
	var fiche: Dictionary = fiche_arme
	var net := _nouvel_appui and _depuis_balle >= float(fiche["net_apres_s"])
	_nouvel_appui = false
	_avant_balle += float(fiche["entre_balles_s"])
	_depuis_balle = 0.0
	balles -= 1
	_compter("tirees")
	_compter("lunette", int(dans_la_lunette()))
	_compter("trop_loin", int(au_viseur > portee_du_tir()))
	var ouverture := deg_to_rad(ecart_total()) * sqrt(randf())
	var tour := randf() * TAU
	var direction := (vue.global_basis * Vector3(sin(ouverture) * cos(tour), sin(ouverture) * sin(tour), -cos(ouverture))).normalized()
	_envoyer(vue.global_position, direction, net)
	var ecarts: Dictionary = reglages["ecart_deg"]
	ecart = minf(ecart + lerpf(ecarts["par_balle"], ecarts["par_balle_vise"], part_visee), ecarts["maximum"])
	var recul: Dictionary = reglages["recul_deg"]
	_recul += Vector2(randf_range(-1.0, 1.0) * float(recul["cote"]), float(recul["haut"])) * lerpf(1.0, recul["vise_part"], part_visee) \
		* float(fiche.get("recul_fois", 1.0))
	_choc = 1.0
	_son("soldat_tir")
	var regeneration := _joueur.get_node_or_null("Regeneration")
	if regeneration != null:
		regeneration.signaler_combat()
	_montrer_le_chargeur()
	if balles == 0:
		recharger()


# La balle arrive tout de suite : le décor l'arrête, et elle touche le corps que l'on voit.
func _envoyer(depart: Vector3, direction: Vector3, net: bool) -> void:
	var coup := _suivre_la_balle(depart, direction)
	var ennemi: Node3D = coup["ennemi"]
	if ennemi != null:
		_blesser(ennemi, coup["position"], coup["tete"], net)
	elif coup["normal"] != Vector3.ZERO:
		_son("soldat_impact_decor", coup["position"])
	tire.emit(coup["position"], coup["normal"], ennemi, coup["tete"])


# {"position", "normal", "ennemi" (ou null), "tete"}. La capsule d'un ennemi dont le modèle est
# connu n'arrête rien : une balle qui passe à côté de ce qu'on voit continue.
func _suivre_la_balle(depart: Vector3, direction: Vector3) -> Dictionary:
	var portee := portee_du_tir()
	var rayon := PhysicsRayQueryParameters3D.create(depart, depart + direction * portee,
		Calques.OBSTACLES | Calques.PERSONNAGES, [_joueur.get_rid()])
	var espace := _joueur.get_world_3d().direct_space_state
	var fin := {"position": rayon.to, "normal": Vector3.ZERO, "ennemi": null, "tete": false}
	for i in CAPSULES_MAX:
		var coup := espace.intersect_ray(rayon)
		if coup.is_empty():
			break
		var qui := _ennemi_de(coup["collider"])
		if qui != null and corps_vise.connait(qui):
			rayon.exclude += [coup["rid"]]
			continue
		fin = {"position": coup["position"], "normal": coup["normal"], "ennemi": qui,
			"tete": qui != null and _est_la_tete(qui, coup["position"])}
		portee = depart.distance_to(coup["position"])
		break
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if _ennemi_de(ennemi) != ennemi:
			continue
		var entree := corps_vise.toucher(ennemi, depart, direction, portee)
		if not entree.is_empty():
			portee = depart.distance_to(entree["position"])
			fin = {"position": entree["position"], "normal": -direction, "ennemi": ennemi, "tete": entree["tete"]}
	return fin


func _ennemi_de(corps: Node) -> Node3D:
	while corps != null and not (corps.is_in_group("ennemis") and corps.has_method("subir_degats")):
		corps = corps.get_parent()
	if corps == null or not corps.est_vivant() or Coulisses.y_est(corps):
		return null
	return corps as Node3D


# Sans modèle connu, le haut de sa capsule.
func _est_la_tete(ennemi: Node3D, point: Vector3) -> bool:
	var collision := ennemi.get("collision") as Node3D
	return collision != null and point.y - ennemi.global_position.y \
		>= collision.position.y * 2.0 * float(reglages["fusil"]["tete_part_du_corps"])


func _blesser(ennemi: Node3D, point: Vector3, tete: bool, net: bool) -> void:
	var fiche: Dictionary = fiche_arme
	if net:
		_tirer_sur_l_or(ennemi)
	if ennemi.has_method("provoquer"):
		ennemi.provoquer(fiche["acharnement_s"])
	# Tirer de loin se paye : il le poursuit plus loin que d'habitude.
	if "abandon_au_moins" in ennemi:
		ennemi.abandon_au_moins = maxf(ennemi.abandon_au_moins, reglages["loin"]["poursuite_m"])
	var numero := ennemi.get_instance_id()
	var debout: bool = _horloge - float(_sursauts.get(numero, -INF)) < float(fiche["sursaut_s"])
	if not debout:
		_sursauts[numero] = _horloge
	if "encaisse_debout" in ennemi:
		ennemi.encaisse_debout = debout
	get_node("/root/Debug").annoncer_coup(SORT_FUSIL)
	var metres := vue.global_position.distance_to(point)
	var donnes := CoupDonne.porter(ennemi, degats_d_une_balle(ennemi, tete, metres))
	if "encaisse_debout" in ennemi:
		ennemi.encaisse_debout = false
	# Il encaisse et recule d'un pas, un boss ne bouge pas.
	var recul: float = fiche.get("recul_ennemi_m", 0.0)
	if recul > 0.0 and not est_un_boss(ennemi) and ennemi.has_method("est_vivant") and ennemi.est_vivant():
		var pousse := Controles.de(ennemi)
		var sens := Vector3(point.x - vue.global_position.x, 0.0, point.z - vue.global_position.z).normalized()
		if pousse != null and sens != Vector3.ZERO:
			pousse.repousser(sens, recul, false)
	_combat.coup_porte.emit(ennemi, donnes)
	_montrer_l_impact(ennemi, point, tete)
	_compter("touchees")
	_compter("tete", int(tete))
	_compter("degats", donnes)
	_son("soldat_tete" if tete else "soldat_impact_corps", point)


# Un éclat au point touché, plus gros à la tête, et le corps qui accuse le coup.
func _montrer_l_impact(ennemi: Node3D, point: Vector3, tete: bool) -> void:
	var sens := (point - vue.global_position).normalized()
	if EffetsHeros.actifs():
		EffetsHeros.impact(_carte, ennemi, point, sens, tete)
	var impact: Node = _joueur.get_node_or_null("Impact/ImpactDynamique")
	if impact != null and ennemi.est_vivant():
		impact.fremir(ennemi, sens)


## Ce que fait une balle de l'arme en main. Un ennemi ordinaire : la vie d'un squelette de base au
## niveau du héros, partagée en balles_par_squelette (marge comprise) ; un boss, la part de
## l'attaque d'avant (part_de_l_attaque), pour que rien ne casse. La tête multiplie ; au-delà de
## sans_perte_m, la balle perd jusqu'à au_bout à la portée.
func degats_d_une_balle(ennemi: Node, tete: bool, metres: float) -> int:
	var fiche: Dictionary = fiche_arme
	var force: float
	if est_un_boss(ennemi) or not fiche.has("balles_par_squelette"):
		force = attaque() * float(fiche["part_de_l_attaque"]) * (float(fiche.get("tete_boss", fiche["tete"])) if tete else 1.0)
	else:
		force = vie_d_un_squelette() / float(fiche["balles_par_squelette"]) * float(fiche.get("marge", 1.0)) \
			* (float(fiche["tete"]) if tete else 1.0)
	return maxi(roundi(force * part_a_distance(metres)), 1)


## 1 jusqu'à sans_perte_m, puis jusqu'à au_bout à la portée.
func part_a_distance(metres: float) -> float:
	var sans_perte: float = fiche_arme.get("sans_perte_m", portee_du_tir())
	if metres <= sans_perte:
		return 1.0
	var bout: float = fiche_arme.get("au_bout", 1.0)
	return lerpf(1.0, bout, clampf((metres - sans_perte) / maxf(portee_du_tir() - sans_perte, 0.01), 0.0, 1.0))


## La vie d'un squelette de base (degats.reference) au niveau du héros, comme ennemi.gd la fixe :
## sa fiche et le style, puis, s'il tient un temps (tient_s), la règle des dégâts.
func vie_d_un_squelette() -> float:
	var id: String = reglages["degats"]["reference"]
	var fiche := Catalogue.obtenir_pnj(id)
	var famille := str(fiche.get("famille", ""))
	var hausse: Vector2 = Styles.force_des_ennemis(_donnees, famille)
	var vie := float(roundi(float(fiche.get("points_de_vie", 100)) * hausse.x))
	var tient: float = float(fiche.get("tient_s", 0.0)) if RegleDegats.vie_active() else 0.0
	if tient > 0.0:
		var heros: Personnage = _donnees.personnage
		var rarete: String = RegleDegats.rarete_de_reference(id, famille)
		vie = RegleDegats.vie(tient, heros.obtenir_niveau(), rarete) if rarete != "" \
			else RegleDegats.vie_sans_reference(tient, heros.facteur_de_degats())
	return float(roundi(vie))


## Les boss gardent l'ancienne force : groupes « boss », « boss_final », ou une vie réglée
## pour tenir au moins degats.boss_des_tient_s secondes.
func est_un_boss(ennemi: Node) -> bool:
	if ennemi.is_in_group("boss") or ennemi.is_in_group("boss_final"):
		return true
	var donnees: Variant = ennemi.get("donnees")
	return donnees is Dictionary and float((donnees as Dictionary).get("tient_s", 0.0)) >= float(reglages["degats"]["boss_des_tient_s"])


## Un coup automatique à distance de ce héros : son niveau, son arme, ses potions, sans ses
## talents. La même force quelle que soit l'arme qu'il a posée pour le fusil.
func attaque() -> int:
	var donnees := get_node("/root/Joueur")
	if donnees.attaque_fixee > 0:
		return donnees.attaque_fixee
	var heros: Personnage = donnees.personnage
	return heros.degats_portes(int(Catalogue.reglage("auto_attaque_degats_distance")),
		heros.bonus_de_degats(), heros.caracteristique_de({}))


# Un tir au bon moment, pas une rafale : le coup doré éclate avant de s'abattre.
# Ce n'est pas un coup doré qui blesse ici : celui de l'ennemi étourdit dans coup_annonce.gd (CoupDore).
func _tirer_sur_l_or(ennemi: Node3D) -> void:
	var coup := ennemi.get_node_or_null(CoupAnnonce.NOM)
	if coup == null or not coup.detourner(reglages["tir_sur_l_or"]["fenetre_s"]):
		return
	get_node("/root/Debug").noter_parade()
	_noter("tir sur l'or : le gros coup de %s éclate" % get_node("/root/Debug").id_de(ennemi))
	var point: Vector3 = ennemi.global_position + Vector3.UP * 1.4
	if EffetsHeros.actifs():
		EffetsHeros.jouer(_carte, "parade", point, _joueur.global_position - ennemi.global_position, ennemi.global_position.y)
	_son("soldat_or", point)
	or_eclate.emit(point)


func _sur_esquive_parfaite() -> void:
	if en_main:
		_noter("roulade parfaite : chargeur plein")
		_remplir()


# --- La grenade --------------------------------------------------------------------------

func _faire_revenir_les_grenades(delta: float) -> void:
	if grenades >= int(reglages["grenade"]["nombre"]):
		_avant_grenade = 0.0
		return
	if _avant_grenade <= 0.0:
		_avant_grenade = reglages["grenade"]["une_toutes_les_s"]
	_avant_grenade -= delta
	if _avant_grenade <= 0.0:
		grenades += 1


## /ulti (commandes_sorts.gd), la façon prise : l'avion, les grenades et le chargeur tout
## de suite prêts. Rend ce qui attendait, rien si la façon n'est pas prise.
func rendre_les_attentes() -> Array[String]:
	var remis: Array[String] = []
	if not voulu:
		return remis
	if avion != null and avion.attente > 0.0:
		avion.attente = 0.0
		remis.append("avion")
	if grenades < int(reglages["grenade"]["nombre"]) or _avant_grenade > 0.0:
		grenades = int(reglages["grenade"]["nombre"])
		_avant_grenade = 0.0
		remis.append("grenades")
	if balles < int(reglages["fusil"]["balles"]) or recharge > 0.0:
		_remplir()
		remis.append("chargeur")
	if not remis.is_empty():
		_noter("/ulti : %s prêt(s) tout de suite" % ", ".join(remis))
	return remis


## Part de l'attente de la prochaine, de 1 à 0 ; 0 si elles y sont toutes.
func attente_de_grenade() -> float:
	return maxf(_avant_grenade, 0.0) / float(reglages["grenade"]["une_toutes_les_s"])


## La goupille : l'arc se montre tant qu'elle est tenue.
func tenir_la_grenade() -> void:
	if grenades <= 0:
		_dire("Prochaine grenade dans %d s" % ceili(_avant_grenade))
	elif peut_lancer():
		_grenade_tenue = true
		_son("soldat_goupille")


## Vrai tant qu'il la tient, goupille retirée.
func grenade_en_main() -> bool:
	return _grenade_tenue


func peut_lancer() -> bool:
	return en_main and _combat.est_vivant() and not Etourdissement.est_etourdi(_joueur)


func lancer_la_grenade() -> void:
	if not _grenade_tenue:
		return
	_grenade_tenue = false
	_apercu.cacher()
	if not peut_lancer() or grenades <= 0:
		return
	grenades -= 1
	var grenade := ObjetLance.new()
	grenade.chemin = _chemin_de_la_grenade()
	grenade.add_child(FusilVue.grenade())
	grenade.arrive.connect(_eclater)
	_carte.add_child(grenade)
	_noter("grenade lancée, il en reste %d" % grenades)


func _chemin_de_la_grenade() -> PackedVector3Array:
	var fiche: Dictionary = reglages["grenade"]
	var depart := vue.global_transform * Vector3(-0.15, -0.1, -0.4)
	var vers := -vue.global_basis.z
	var but := vue.global_position + vers * float(fiche["portee_m"])
	var rayon := PhysicsRayQueryParameters3D.create(vue.global_position, but, Calques.OBSTACLES | Calques.PERSONNAGES, [_joueur.get_rid()])
	var vise := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	if not vise.is_empty():
		but = vise["position"]
	# Sur un ennemi, elle éclate contre lui ; sinon, au premier mur ou au sol.
	return ObjetLance.calculer(_carte, depart, but, fiche, not vise.is_empty() and _ennemi_de(vise["collider"]) != null)


func _eclater(point: Vector3) -> void:
	var fiche: Dictionary = reglages["grenade"]
	get_node("/root/Debug").annoncer_coup(SORT_GRENADE)
	var blesses := Explosion.declencher(_carte, point, fiche["rayon_m"],
		roundi(attaque() * float(fiche["part_de_l_attaque"])), "ennemis", null, FEU)
	for blesse: Array in blesses:
		_combat.coup_porte.emit(blesse[0], blesse[2])
		if is_instance_valid(blesse[0]) and blesse[0].est_vivant():
			Controles.appliquer(blesse[0], fiche["effet"], blesse[0].global_position - point)
	Projectile.journaliser(get_tree(), SORT_GRENADE, null, blesses.map(func(b: Array) -> Array: return [b[0], b[2], b[1]]))
	_son("soldat_grenade_explosion", point)


# --- Les touches ---------------------------------------------------------------------------

# Avant l'interface, la caméra, le ciblage et la fouille : le curseur caché est au milieu de
# l'écran, un cadre y avalerait le clic. Un relâchement passe toujours : une fenêtre qui
# s'ouvre l'attend peut-être aussi.
func _input(evenement: InputEvent) -> void:
	if en_main and _suivre_la_touche_du_pointeur(evenement):
		get_viewport().set_input_as_handled()
		return
	if avion.en_vol:
		if evenement is InputEventMouseButton and avion.evenement(evenement, _souris_a_la_vue()):
			get_viewport().set_input_as_handled()
		return
	if evenement is InputEventMouseButton and evenement.button_index not in BOUTONS_DE_LA_VUE \
			and (evenement.is_action_released("arme_lancer") or _touche_d_arme(evenement)):
		if not evenement.pressed:
			lancer_la_grenade()  # un bouton de souris donné à l'arme (Options, Touches)
	elif evenement is InputEventMouseButton:
		if evenement.pressed and not _souris_a_la_vue():
			return
		if evenement.button_index == MOUSE_BUTTON_LEFT:
			presser_la_gachette(evenement.pressed)
		elif evenement.button_index == MOUSE_BUTTON_RIGHT:
			viser(evenement.pressed)
		elif evenement.pressed and evenement.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if _vise or dans_la_lunette():
				zoomer(1 if evenement.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			else:
				changer_d_arme()
		if evenement.pressed:
			get_viewport().set_input_as_handled()
	elif evenement is InputEventKey and evenement.is_action_released("arme_lancer"):
		lancer_la_grenade()
	elif evenement is InputEventKey and evenement.is_action_pressed("fouiller") and not evenement.alt_pressed and not evenement.ctrl_pressed:
		# Ici, avant tout le monde : la touche parle à l'habitant, ou bien fouille, jamais les deux.
		var ecrit := get_viewport().gui_get_focus_owner()
		if _souris_a_la_vue() and not (ecrit is LineEdit or ecrit is TextEdit) and _parler():
			get_viewport().set_input_as_handled()


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement is InputEventKey:
		_touche_d_arme(evenement)


# Les actions de l'arme (project.godot, Options, Touches) : une touche ou un bouton de souris.
# Vrai : c'était pour lui.
func _touche_d_arme(evenement: InputEvent) -> bool:
	var touche := evenement as InputEventKey
	# Alt + chiffre reste à la barre d'objets.
	if not evenement.is_pressed() or evenement.is_echo() or (touche != null and (touche.alt_pressed or touche.ctrl_pressed)):
		return false
	if avion.en_vol:
		if avion.evenement(evenement, _souris_a_la_vue()):
			get_viewport().set_input_as_handled()
			return true
		return false
	if evenement.is_action_pressed("arme_ranger"):
		basculer()
	elif evenement.is_action_pressed("arme_profil") and is_instance_valid(_hud):
		_hud.bouton_profil.pressed.emit()  # C s'accroupit : le profil passe à P
	elif not _souris_a_la_vue():
		return false
	elif evenement.is_action_pressed("arme_recharger"):
		recharger()
	elif evenement.is_action_pressed("arme_lancer"):
		tenir_la_grenade()
	elif evenement.is_action_pressed("arme_rouler"):
		_combat.lancer(ROULADE)
	elif evenement.is_action_pressed("arme_appel"):
		avion.appeler()
	elif evenement.is_action_pressed("arme_accroupir"):
		accroupi = not accroupi
		_son("soldat_accroupi")
	elif AVALEES.any(evenement.is_action_pressed):
		pass  # aucun sort, aucun talent
	else:
		return false
	get_viewport().set_input_as_handled()
	return true


## Repose le fusil, ou le reprend. Rangé au sac, c'est de là qu'il revient.
func basculer() -> void:
	if not fusil_equipe():
		_dire("Le fusil est dans le sac : équipe-le pour le reprendre")
		return
	repose = not repose
	_suivre_la_situation()
	if repose:
		_son("soldat_fusil_baisse")
		_dire("%s : reprendre le fusil" % NomsDeTouches.des_actions(["arme_ranger"]))


# Le clic droit vise : fusil en main, c'est F qui parle, à l'habitant qu'il regarde. Sans habitant,
# elle reste à ce qui y répond déjà : fouiller, ouvrir, ramasser.
func _parler() -> bool:
	var dialogue := _carte.get_node_or_null("Dialogue")
	if dialogue == null:
		return false
	var devant: Node3D = dialogue.personnage_sous(get_viewport().get_visible_rect().get_center())
	if devant == null or not devant.is_in_group("pnj_amicaux") or not dialogue._a_portee(devant):
		return false
	dialogue._ouvrir(devant)
	return true


# --- Le reste ------------------------------------------------------------------------------

func _faire_parler(delta: float) -> void:
	_avant_replique -= delta
	if _avant_replique > 0.0:
		return
	_avant_replique = 1.0
	var fiche: Dictionary = reglages["repliques"]
	var dialogue := _carte.get_node_or_null("Dialogue")
	if dialogue == null:
		return
	for habitant: Node3D in get_tree().get_nodes_in_group("pnj_amicaux"):
		if habitant.global_position.distance_to(_joueur.global_position) <= float(fiche["distance_m"]):
			_dire("%s : « %s »" % [dialogue._donnees(habitant).get("nom", "Un habitant"), fiche["textes"].pick_random()])
			_avant_replique = fiche["entre_s"]
			return


# À bord, l'arme et la grenade tenue disparaissent ; la barre dit le temps qui reste.
func _sur_l_avion(oui: bool) -> void:
	_tout_relacher()
	part_visee = 0.0
	_recul = Vector2.ZERO
	accroupi = false
	fusil.visible = en_main and not oui
	_secondes = -1
	if not oui and en_main:
		_montrer_le_chargeur()


func _montrer_l_avion() -> void:
	var secondes := ceili(avion.reste)
	if secondes != _secondes:
		_secondes = secondes
		_hud.montrer_ressource(maxf(avion.vie, 0.0), avion.fiche["riposte"]["vie"], "Avion : %d s" % secondes,
			Color(str(reglages["couleur_du_chargeur"])))


func _montrer_le_chargeur() -> void:
	var plein: int = int(fiche_arme["balles"])
	_hud.montrer_ressource(balles, plein, "Recharge…" if recharge > 0.0 else "%d / %d" % [balles, plein],
		Color(str(reglages["couleur_du_chargeur"])))


func _dire(texte: String) -> void:
	var butin := _carte.get_node_or_null("ButinJoueur")
	if butin != null:
		butin.message(texte)


# Rien tant que l'évènement n'est pas dans sons.json (« sons » de soldat_du_futur.json).
func _son(evenement: String, ou: Variant = null) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null and sons.evenements.has(evenement):
		sons.jouer(evenement, ou if ou != null else _joueur.global_position)


func _compter(quoi: String, combien := 1) -> void:
	_chargeur[quoi] = int(_chargeur.get(quoi, 0)) + combien


# Au journal, une ligne par chargeur, jamais une par balle.
func _ecrire_le_chargeur() -> void:
	if _chargeur.is_empty():
		return
	_noter("chargeur : %d tirées, %d touchées, %d à la tête, %d dégâts, %d à la lunette, %d trop loin" % [_chargeur.get("tirees", 0),
		_chargeur.get("touchees", 0), _chargeur.get("tete", 0), _chargeur.get("degats", 0), _chargeur.get("lunette", 0),
		_chargeur.get("trop_loin", 0)])
	_chargeur = {}
	_sursauts = {}


func _noter(message: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("soldat", message)
