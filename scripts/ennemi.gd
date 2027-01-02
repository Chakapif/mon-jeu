extends "res://scripts/pnj.gd"
## =========================================================================
## ennemi.gd — PNJ hostile de corps à corps (étape 2.5)
## =========================================================================
## Le modèle, les animations et le Personnage viennent de pnj.gd ; ici, il n'y a
## que le comportement de combat. Ses réglages sont lus dans le catalogue
## (scripts/bdd/data/pnjs.json) d'après "id_pnj".
##
## Machine à états, un seul état à la fois :
##
##   REPOS      immobile, attend que le joueur approche
##      | joueur à moins de "distance_detection"
##      v
##   POURSUITE  court vers le joueur <---------------.
##      | joueur à moins de "portee_attaque"         | joueur hors de portée
##      v                                            |
##   ATTAQUE    frappe toutes les "cadence_attaque" -'
##
##   TOUCHE     courte réaction quand il est frappé, puis POURSUITE
##   RETOUR     à plus de "distance_abandon" de son poste, ou joueur mort : il
##              rentre. Il ignore le joueur tant qu'il n'est pas à moins de 5 m
##              de son poste ; arrivé là, il retrouve tous ses PV (provisoire)
##   MORT       à 0 point de vie : tombe, ne bloque plus ; s'il réapparaît, le
##              corps disparaît et un nouveau revient (voir reapparition.gd)
##
## Un tireur (clé "attaque" dans pnjs.json) lance un projectile depuis
## "portee_attaque", s'il voit le joueur, et recule sous "distance_min".
##
## Blessé, il appelle ses voisins (réglage "alerte_rayon_m") : ceux qui étaient
## au repos prennent le joueur pour cible, même hors de leur vue. Eux n'appellent
## personne tant qu'ils ne sont pas blessés à leur tour.
##
## Loin du joueur (bulle_monde.gd), un ennemi tranquille ne calcule plus rien.
##
## Pour contourner murs et arbres, l'ennemi suit le
## chemin donné par navigation_ennemis.gd. Sans chemin, il va tout droit ; et
## s'il bute quand même sur un obstacle, il le longe un instant.

## Émis une fois, à la mort.
signal mort
## Émis quand le corps vient d'être fouillé.
signal butin_pris

## Émis quand un coup s'abat ou qu'un tir part, qu'il touche ou non.
signal coup_donne
## Lu par debug_historique.gd.
signal etat_change(ancien: Etat, nouveau: Etat)

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT, RETOUR, MARCHE }

const EffetsOs := preload("res://scripts/effets_os.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Reapparition := preload("res://scripts/reapparition.gd")
const RouteEnnemi := preload("res://scripts/route_ennemi.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const AbriDuHeros := preload("res://scripts/abri_du_heros.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Butin := preload("res://scripts/butin.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Tenues := preload("res://scripts/tenues.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const Nage := preload("res://scripts/nage.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const SigneAlerte := preload("res://scripts/signe_alerte.gd")
const Calques := preload("res://scripts/calques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const MiseATerre := preload("res://scripts/mise_a_terre.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const ChargeParable := preload("res://scripts/charge_parable.gd")
const CrisDuChef := preload("res://scripts/cris_du_chef.gd")
const ConduiteVive := preload("res://scripts/conduite_vive.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const MurEntre := preload("res://scripts/mur_entre.gd")
const Voisinage := preload("res://scripts/voisinage.gd")
const CorpsReuni := preload("res://scripts/corps_reuni.gd")
const FouleLegere := preload("res://scripts/foule_legere.gd")
const Metiers := preload("res://scripts/metiers.gd")
const Cibles := preload("res://scripts/cibles_des_ennemis.gd")
## Hauteur, au-dessus des pieds, d'où part un tir et qu'il vise.
const HAUTEUR_TIR := Vector3(0.0, 1.0, 0.0)
const HAUTEUR_TETE := Vector3(0.0, 1.7, 0.0)
const RECALCUL_CHEMIN := 0.25  # secondes entre deux recherches de chemin
const DANSES := ["Cheer", "Taunt_Longer"]
## Au repos, le héros plus loin que sa vue de tant de mètres : il n'a rien à décider. Il ne
## refait ses calculs qu'un pas de physique sur VEILLE, chacun à son tour.
const MARGE_DE_VEILLE := 10.0
const VEILLE := 10
const RECALCUL_EN_MARCHE := 2.0  # en foule, le but ne bouge pas
## En rentrant, coincé tout ce temps hors de vue du héros (dans une tour, derrière une
## porte), il est remis à son poste. Il a bougé quand il s'est éloigné d'autant de mètres.
const RETOUR_BLOQUE_S := 10.0
const RETOUR_BLOQUE_M := 2.0
## Système "ennemis_debout" : debout sur place, pas de physique entre deux regards au sol
## sous ses pieds, au plus tant de pas.
const PAS_SANS_BOUGER := 5
const RAYON_REPRISE := 5.0     # à cette distance du poste, il repère à nouveau
# Ennemis entre eux : pas de collision, mais ils s'écartent (mètres).
const ECART_VOISINS := 1.0
const DEVANT_LUI := 0.6  # cosinus : ce qu'un coup balaie, environ 50 degrés de chaque côté
const DUREE_POUSSEE := 0.2  # secondes pour parcourir la distance d'un recul

# Même règle que le joueur (player.gd) : course et recul sont à leur cadence
# normale à ces vitesses (m/s), accélèrent au-delà, sans dépasser CADENCE_MAX.
const ALLURE_COURSE := 3.5
const ALLURE_RECUL := 2.1
const CADENCE_MAX := 2.0
const CHEMIN_ANIMATIONS := "res://scripts/bdd/data/animations.json"
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

static var _reglages_animation := {}

# Recopiés du catalogue au démarrage (voir pnjs.json).
var pv_max: int
var renfort_vie := 1.0          # hausse d'une vague : voir renforcer()
var degats: int                 # PV retirés au joueur par coup (voir _degats_du_coup)
var _degats_a_l_arrivee: int    # avant toute hausse de vague
## Multiplie les dégâts comptés en part de la vie du joueur (boss, gardiens).
var force := 1.0
var part_du_coup := 1.0        # moins de 1 : une vague, où ils frappent à plusieurs
var part_du_gros_coup := 1.0   # la même chose pour un coup annoncé (coup_annonce.gd)
## Par combien il encaisse en ce moment : plus de 1 après un gros coup manqué.
var fragilite := 1.0
## Ce qu'on a changé en jouant (valeurs_en_direct.gd) : 1, comme d'habitude.
var essai := {"vie": 1.0, "vitesse": 1.0, "degats": 1.0}
var _pv_avant_essai := 0
## Chacun son tour (tours_de_frappe.gd), partagé avec d'autres ; null : il frappe
## dès qu'il peut.
var tours: RefCounted = null
var gain_en_plus := 0.0        # part d'expérience et de butin en plus (vagues.gd)
var cadence_attaque: float      # secondes entre deux coups
var delai_impact: float         # secondes avant que le coup parti touche
var portee_attaque: float       # mètres, de centre à centre
var distance_detection: float   # mètres
var distance_abandon: float     # mètres depuis son poste (0 = n'abandonne jamais)
## Touché par le Soldat du futur : il poursuit jusqu'à tant de mètres de son poste, si c'est plus
## que distance_abandon ; oublié quand il abandonne (soldat_du_futur.gd).
var abandon_au_moins := 0.0
var vitesse: float              # m/s (plus lent que le joueur : on peut fuir)
var duree_reaction: float       # immobilisation quand il est touché
var niveaux_donnes: int         # niveaux gagnés par le joueur quand il meurt
var _avis_perche := false       # le joueur est hors d'atteinte, vu pour la dernière fois
var experience_donnee: int      # expérience gagnée par le joueur quand il meurt
var reapparition: float         # secondes avant le retour (0 = jamais)
var duree_cadavre: float        # secondes avant que le corps disparaisse
## Vrai : sa prochaine mort est « en sursis », sans butin, expérience, quête ni
## retour. Celui qui l'a demandé appelle achever() pour la rendre définitive
## (boss.gd sait aussi se relever()).
var retenir_mort := false
## Sa mort ne donne ni niveau ni expérience : l'histoire l'a posé déjà mort (os_des_morts.gd), ou un
## essai a retiré le boss du chemin (/dragons vol, /dragons montee : rien du tout, boss.gd).
var sans_recompense := false
var _en_sursis := false
var attaque: Dictionary         # tir : voir pnjs.json ; vide au corps à corps
var distance_min: float         # un tireur recule quand le joueur est plus près
var gravite: float = 18.0
var anim_recul := ""            # tireurs seulement
var _recul_a_l_envers := false
## Rayon du corps au-delà de la taille d'un humain (boss) : portées des sorts
## et zones se comptent depuis son bord.
var rayon_corps := 0.0
## L'objet que porte le corps ({id, rarete, quantite}), {} s'il n'y a rien.
var butin := {}
var autres_butins: Array = []  # trouvés après le premier, dans la même fouille
var fouille := false    ## son corps a été vidé par le joueur
## Ce qui peut le tenir à la place de son comportement : contrôles subis
## (controles_ennemi.gd), gros coup (coup_annonce.gd). Vide le plus souvent.
var gestes: Array[Node] = []
## Commun à tous les ennemis ; les tests en fixent la graine.
static var tirage := RandomNumberGenerator.new()

## Mètres au-dessus de lui à partir desquels il renonce (0 = jamais).
var hauteur_abandon := 0.0
var degagement_escalier := 0.0  # 0 : l'escalier des îles se monte
var ecart_heros := 0.0          # plus près du héros, il fait un pas en arrière (m)
var _traverse := false          # le héros est dans son corps

## La vitesse voulue à cette image, avant les chocs ; nulle s'il s'arrête exprès.
## Lue par debug_deplacements.gd.
var vitesse_voulue := Vector3.ZERO
var etat: Etat = Etat.REPOS:
	set(nouveau):
		var ancien := etat
		etat = nouveau
		if nouveau != ancien:
			etat_change.emit(ancien, nouveau)
var _vif: Node  # conduite_vive.gd (système « ennemis_agressifs »), ou null
var _abandon := false  # RETOUR parce qu'il s'est trop éloigné de son poste
var _patiente := false # à sa place, il attend debout (route_ennemi.gd)
var _renonce := false  # RETOUR parce que le joueur était inaccessible
var poste: Vector3       # là où il a été posé (position dans le monde)
var _acharne := 0.0      # secondes sans abandon, après un tir reçu
var _perdu_de_vue := 0.0 # secondes sans savoir où est le joueur (fumigène)

## Les accroches des vagues du château (vagues_chateau.gd), vides pour tout le monde.
## Sa route vers la porte (marche_foule.gd) : il la suit au lieu de rentrer à un poste.
var marche: RefCounted = null
var peut_frapper := Callable()  # (ennemi) -> bool, juste avant de lancer un coup
var coup_final := Callable()    # (ennemi) -> int, ce que son coup annonce au héros
var coup_subi := Callable()     # (ennemi, montant) -> int, ce qu'un coup lui retire
## Part de l'expérience et des chances de butin de sa fiche. À poser avant add_child().
var part_de_recompense := 1.0
## Les chances de couleur de son butin, {} : celles de raretes.json.
var raretes_du_butin := {}
## Rien ne le repousse ni ne l'étourdit : la Charge s'arrête sur lui.
var inebranlable := false
## Le coup levé de la Brute (coup_de_brute.gd), ou le tir visé d'un tireur (tir_de_vague.gd).
var coup_leve: Node = null
## Un tireur mêlé à la foule avance jusqu'à cette distance du héros (m) ; 0 : il garde
## ses distances.
var approche := 0.0
## Pas à combattre en ce moment (endormi, en scène, en dialogue, étape pas atteinte) : la
## raison, "" sinon. Ni ciblé, ni blessé, sans barre rouge. Le lieu l'allume et l'éteint
## (epargner()) ; chaque clic ou coup refusé pour cela s'écrit au journal (refuser()).
var epargne := ""
const EPARGNES := &"ennemis_epargnes"

static var _dernier_tour := 0
var _tour_de_veille := 0   # à quel pas sur VEILLE il refait ses calculs

var _danse := ""  # le geste qu'il fait autour du héros tombé, "" : aucun

var _joueur: Node3D  # la cible : le héros, ou l'allié qui l'attire (attire_par)
## L'allié qui l'attire en ce moment (allie_vise.gd) ; null : il s'en prend au héros.
var attire_par: Node = null
var _depart: Transform3D  # posture du départ, reprise à la réapparition
var _recharge := 0.0      # temps restant avant de pouvoir refrapper
var _debout_ici := Vector3.INF  # où il était après son dernier pas, s'il ne marchait pas
var _dernier_pas := 0     # numéro du pas de physique où il l'a fait
var _debout_leger := false
var _foule: FouleLegere  # système "foule_legere" ; null : il décide à chaque pas
var _impact_dans := -1.0  # temps restant avant que le coup parti touche (-1 = aucun)
var _reaction := 0.0
var _poussee := Vector3.ZERO    # vitesse du recul en cours
var _poussee_restante := 0.0
var _etoiles_sonne: Label3D           # au-dessus d'un ennemi sonné
var _bloque := 0.0           # depuis combien de temps il n'avance plus
var _detour := Vector3.ZERO  # direction suivie pour contourner un obstacle
var _detour_restant := 0.0
var _nage: Nage              # null : l'eau ne le ralentit pas
var _part_dans_l_eau := 1.0  # de sa vitesse, là où il est
var _force_la_porte := false
var _heros_a_l_interieur := false  # dans un bâtiment où il va le chercher
var _retour_ici := Vector3.INF    # là où il est peut-être coincé en rentrant
var _retour_bloque := 0.0         # et depuis combien de temps
var _navigation: Node
var _chemin := PackedVector3Array()
var _point := 0                 # prochain point du chemin à atteindre
var _chemin_perime_dans := 0.0
var route: RouteEnnemi  # système "chemins_ennemis" ; null : sa conduite d'origine

@onready var collision: CollisionShape3D = $Collision


func _init() -> void:
	bibliotheque_animations = "ennemi"
	_dernier_tour = (_dernier_tour + 1) % VEILLE
	_tour_de_veille = _dernier_tour


func _ready() -> void:
	add_to_group("ennemis")
	super()
	hauteur_abandon = Catalogue.reglage("hauteur_abandon")
	degagement_escalier = Catalogue.reglage("degagement_escalier")
	if PassageLibre.ouvert():
		ecart_heros = Catalogue.reglage("ecart_heros_m")
	# Entre ennemis, pas de collision (voir _s_ecarter) ; les murs, si ; le joueur,
	# selon la carte (passage_libre.gd).
	for autre: Node in get_tree().get_nodes_in_group("ennemis"):
		if autre != self and autre is PhysicsBody3D:
			add_collision_exception_with(autre)
			(autre as PhysicsBody3D).add_collision_exception_with(self)
	if donnees["attitude"] == "amical":
		push_warning("ennemi.gd : '%s' est amical dans le catalogue" % id_pnj)
	pv_max = donnees["points_de_vie"]
	degats = donnees["degats"]
	_suivre_le_niveau_du_heros()
	_degats_a_l_arrivee = degats
	cadence_attaque = donnees["cadence_attaque"]
	delai_impact = donnees["delai_impact"]
	portee_attaque = donnees["portee_attaque"]
	distance_detection = donnees["distance_detection"]
	vitesse = donnees["vitesse"]
	duree_reaction = donnees["duree_reaction"]
	distance_abandon = donnees["distance_abandon"]
	niveaux_donnes = donnees["niveaux_donnes"]
	experience_donnee = roundi(donnees["experience_donnee"] * part_de_recompense)
	reapparition = donnees["reapparition"]
	duree_cadavre = donnees["duree_cadavre"]
	attaque = donnees["attaque"]
	distance_min = donnees["distance_min"]
	_depart = transform
	poste = global_position
	if _tient() > 0.0:
		accorder_sa_vie()
		get_node("/root/Joueur").personnage.niveau_change.connect(accorder_sa_vie.unbind(1))
	_navigation = Navigation.pour(self)
	if donnees["taille_m"] > 0.0:
		_prendre_du_volume(donnees["taille_m"])
	_nage = Nage.d_un_ennemi(donnees)
	CoupAnnonce.poser(self)
	ChargeParable.poser(self)
	CrisDuChef.poser(self)
	_vif = ConduiteVive.poser(self)
	_choisir_la_course()
	_debout_leger = Catalogue.systeme_actif("ennemis_debout")
	_foule = FouleLegere.pour(self)
	if Catalogue.systeme_actif("chemins_ennemis"):
		route = RouteEnnemi.new(self)
	if _vole_en_eclats():
		EffetsOs.preparer.call_deferred(self)


# Fixé à l'apparition (styles.json, « ennemis ») : sans les styles, rien ne change.
func _suivre_le_niveau_du_heros() -> void:
	var joueur := get_node_or_null("/root/Joueur")
	if joueur == null:
		return
	var hausse := Styles.force_des_ennemis(joueur, donnees["famille"])
	if hausse == Vector2.ONE:
		return
	pv_max = roundi(pv_max * hausse.x)
	degats = roundi(degats * hausse.y)
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(pv_max)


# Un grand corps : modèle, collision, portées (rayon_corps) et barre de vie suivent.
func _prendre_du_volume(taille: float) -> void:
	var forme := CapsuleShape3D.new()
	forme.radius = 0.7
	forme.height = taille
	collision.shape = forme
	collision.position.y = taille / 2.0
	rayon_corps = 0.4
	_mettre_a_la_taille(taille)
	var barre := get_node_or_null("BarreVie") as Node3D
	if barre != null:
		barre.position.y = taille + 0.4


## Sa vie suit le niveau du héros : il tient « tient_s » secondes (pnjs.json) à
## tout niveau (regle_degats.gd). Blessé, il garde la même part de vie. Sans cette
## clé, sa vie est celle de sa fiche.
func accorder_sa_vie() -> void:
	if not personnage.est_vivant():
		return  # sa mort fait monter le héros : ne pas l'annoncer deux fois
	if not is_inside_tree():
		return  # la carte se ferme : le héros retrouve son niveau après (essai_mj.gd)
	var vie := float(donnees["points_de_vie"])
	if _tient() > 0.0:
		var heros: Personnage = get_node("/root/Joueur").personnage
		var rarete := rarete_de_reference()
		var tient := _tient()
		if VieSuitLesSorts.est_un_boss(id_pnj):  # la vie des boss suit la force des sorts (éteinte par défaut)
			tient = VieSuitLesSorts.avant(id_pnj + ".tient_s", tient) * VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur"))
		vie = RegleDegats.vie(tient, heros.obtenir_niveau(), rarete) if rarete != "" \
				else RegleDegats.vie_sans_reference(tient, heros.facteur_de_degats())
	pv_max = roundi(vie * renfort_vie)
	get_node("/root/Debug").annoncer_soin(personnage, "niveau du joueur")
	personnage.etirer_pv_max(pv_max)


## L'équipement pour lequel il est réglé (regle_degats.json), "" s'il n'y en a pas.
func rarete_de_reference() -> String:
	return RegleDegats.rarete_de_reference(id_pnj, donnees["famille"])


func _tient() -> float:
	return donnees["tient_s"] if RegleDegats.vie_active() else 0.0


# La course la mieux accordée à la vitesse réelle de ce squelette.
func _choisir_la_course() -> void:
	var variete := _variete()
	if not variete.is_empty():
		anim_poursuite = AnimationChevalier.le_mieux_accorde(
			variete["poursuite"], reglages_animation()["allures"], vitesse)


static func reglages_animation() -> Dictionary:
	if _reglages_animation.is_empty():
		var donnees_lues = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_ANIMATIONS))
		if typeof(donnees_lues) == TYPE_DICTIONARY:
			_reglages_animation = donnees_lues
	return _reglages_animation


# Les squelettes seulement : ces clips n'ont aucun sens sur un autre corps.
func _variete() -> Dictionary:
	if donnees.get("famille", "") != "squelette" \
			or not Catalogue.systeme_actif("animations_vivantes"):
		return {}
	var reglages: Dictionary = reglages_animation().get("squelettes", {})
	return reglages if reglages.get("actif", false) else {}


# Sculpté avec ses armes, il garde les gestes où ses deux mains les tiennent : ils sont réglés sur elles.
# Un mage garde aussi son attente, le bâton droit devant lui.
func _garde_son_geste(nom: String) -> bool:
	if not donnees.get("armes_dans_le_modele", false):
		return false
	var reglages: Dictionary = reglages_animation()["gestes_realistes"]
	if nom.begins_with("Idle") and id_pnj in reglages["attente_du_modele"]:
		return true
	return reglages["gestes_du_modele"].any(func(debut: String) -> bool: return nom.begins_with(debut))


func _maniere_de_bouger() -> String:
	return reglages_animation()["gestes_realistes"]["styles"].get(donnees.get("famille", ""), "")


# La même image pour moins cher : une vague en montre des dizaines à la fois.
func _installer_modele() -> void:
	super()
	if donnees.get("famille", "") == "squelette":
		CorpsReuni.reunir(modele_racine)
		CorpsReuni.alleger_les_gestes(lecteur.get_animation_library(bibliotheque_animations), modele_racine)


# Les clips changent, pas les règles : dégâts, cadence et portée viennent du catalogue.
func _varier_les_animations() -> void:
	anim_recul = donnees["animations"].get("recul", "")
	var variete := _variete()
	if variete.is_empty():
		return
	# Un repos choisi exprès pour lui (sa hache tenue à deux mains) reste le sien.
	if anim_repos == "Idle":
		anim_repos = (variete["repos"] as Array).pick_random()
	if anim_recul != "":
		anim_recul = variete["recul_a_l_envers"]
		_recul_a_l_envers = true


func _clips_en_plus() -> Array:
	var toujours: Array = DANSES if donnees.get("famille", "") == "squelette" and Catalogue.systeme_actif("assauts") else []
	toujours = toujours + CoupAnnonce.clips(donnees.get("geste_annonce", {})) + ChargeParable.clips(donnees.get("charge", {}))
	var variete := _variete()
	if variete.is_empty():
		return toujours + MiseATerre.clips()
	var clips: Array = variete["poursuite"] + variete["morts"] + variete["touches"] + toujours + ConduiteVive.clips() \
		+ MiseATerre.clips()
	if anim_recul != "":
		clips.append(anim_recul)
	return clips


func _boucles_en_plus() -> Array:
	var variete := _variete()
	if variete.is_empty():
		return []
	return variete["repos"] + variete["poursuite"] + ConduiteVive.boucles() + [anim_recul]  # le recul boucle


## Change le poste : il y revient après une poursuite et y réapparaît.
func deplacer_poste(position_monde: Vector3) -> void:
	global_position = position_monde
	reset_physics_interpolation()
	_depart = transform
	poste = global_position


## Course et recul suivent la vitesse ; les autres gestes gardent leur durée.
func _jouer(nom: String, depuis_le_debut := false) -> void:
	var complet := bibliotheque_animations + "/" + nom
	if not lecteur.has_animation(complet):
		return
	var variete := _variete()
	var recule := nom == anim_recul and nom != "" and nom != anim_poursuite
	# Sans « animations_vivantes », le geste se joue comme pour tout PNJ.
	if variete.is_empty():
		super(nom, depuis_le_debut)
		_regler_la_cadence(nom, recule, variete)
		return
	var fondu := float(variete.get("fondu", -1.0))
	var nouveau := lecteur.current_animation != complet
	if depuis_le_debut:
		lecteur.stop(true)  # la pose reste : le fondu part d'elle
	# Appelé à chaque image : relancer le clip en cours empilerait un fondu de
	# plus à chaque fois, tous calculés.
	if nouveau or depuis_le_debut or not lecteur.is_playing():
		# Le recul est la course jouée à l'envers.
		if recule and _recul_a_l_envers:
			lecteur.play(complet, fondu, -1.0, true)
		else:
			lecteur.play(complet, fondu)
	# Des squelettes au repos qui respirent ensemble font automates.
	if nouveau and nom == anim_repos and is_inside_tree():
		lecteur.seek(randf() * lecteur.current_animation_length)
	_regler_la_cadence(nom, recule, variete)


func _regler_la_cadence(nom: String, recule: bool, variete: Dictionary) -> void:
	var cadence := 1.0
	if donnees["attitude"] == "hostile":
		var allures: Dictionary = reglages_animation().get("allures", {}) if not variete.is_empty() else {}
		if nom == anim_poursuite:
			cadence = vitesse / float(allures.get(nom, ALLURE_COURSE))
		elif recule:
			cadence = vitesse * 0.6 / float(allures.get(nom, ALLURE_RECUL))
	# Agrandi, il fait de plus grands pas : ses pieds glisseraient à la même cadence.
	var clip := bibliotheque_animations + "/" + nom
	if lecteur.has_animation(clip) and lecteur.get_animation(clip).has_meta("course"):
		cadence /= modele_racine.scale.y
	# vitesse vaut 0 avant la fin de _ready : seul le repos est joué alors.
	lecteur.speed_scale = minf(cadence, CADENCE_MAX) if cadence > 0.0 else 1.0


func _physics_process(delta: float) -> void:
	if _foule != null:
		var delta_du_pas := delta
		delta = _foule.temps(delta)
		if delta < 0.0:
			if etat == Etat.ATTAQUE and is_instance_valid(_joueur):
				_regarder(_joueur.global_position - global_position)
			if not _foule.glisser(delta_du_pas):
				_faire_son_pas()  # entre deux décisions, sur sa lancée
			return
	_recharge = maxf(_recharge - delta, 0.0)
	_acharne = maxf(_acharne - delta, 0.0)
	vitesse_voulue = Vector3.ZERO
	for geste in gestes:
		if geste.tenir(delta):
			if _foule != null:
				_foule.tenu()
			return

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravite * delta
	velocity.x = 0.0
	velocity.z = 0.0

	_trouver_le_joueur()

	# La distance seule décide, jamais ce que voit la caméra.
	var endormi := etat == Etat.REPOS and _perdu_de_vue <= 0.0 and is_on_floor() and _joueur != null \
		and Bulle.distance_a_plat(global_position, _joueur.global_position) > Bulle.rayon_actif()
	lecteur.active = not endormi
	if endormi or _tranquille() and Engine.get_physics_frames() % VEILLE != _tour_de_veille:
		return
	if coup_leve != null and coup_leve.leve():
		coup_leve.avancer(delta)
		move_and_slide()
		return

	var du_poste := Vector2(poste.x - global_position.x, poste.z - global_position.z).length()
	if _perdu_de_vue > 0.0:
		_chercher_dans_la_fumee(delta, du_poste)
		return
	var vue := Styles.vue_des_ennemis()
	if _acharne <= 0.0 and distance_abandon > 0.0 and du_poste > maxf(distance_abandon * vue, abandon_au_moins):
		_abandon = true
		abandon_au_moins = 0.0
		_changer_etat(Etat.RETOUR)

	if _danse != "":
		_danser()
	elif _en_marche(delta):
		pass
	elif _joueur == null or not _joueur_vivant() or _hors_d_atteinte(delta):
		if etat != Etat.REPOS:
			_changer_etat(Etat.RETOUR)
			_noter_s_il_renonce(route != null and route.renonce())
		if etat == Etat.RETOUR:
			_rentrer(delta, du_poste)
	elif etat == Etat.RETOUR:
		var ecart := _joueur.global_position - global_position
		if (du_poste <= RAYON_REPRISE or _renonce and not _abandon) \
				and Vector2(ecart.x, ecart.z).length() <= distance_detection * vue \
				and donnees["attitude"] == "hostile":
			if du_poste <= RAYON_REPRISE:
				_soigner()
			_changer_etat(Etat.POURSUITE)
		else:
			_rentrer(delta, du_poste)
	else:
		var vers_joueur := _joueur.global_position - global_position
		var distance := Vector2(vers_joueur.x, vers_joueur.z).length()
		var a_portee := distance <= portee_attaque and absf(vers_joueur.y) < 2.0
		if not attaque.is_empty():
			# Un tireur a aussi besoin de voir sa cible.
			a_portee = distance <= portee_attaque and etat != Etat.REPOS and _voit_joueur()
		elif a_portee and etat != Etat.REPOS:
			a_portee = not MurEntre.arrete(self, _joueur)

		match etat:
			Etat.REPOS:
				# Un neutre ne se bat que si on le blesse.
				if distance <= distance_detection * vue and donnees["attitude"] == "hostile":
					_changer_etat(Etat.POURSUITE)
			Etat.POURSUITE:
				if a_portee:
					_changer_etat(Etat.ATTAQUE)
				else:
					# Entre des murs, il va droit sur lui : le devancer mènerait dehors.
					_avancer(delta, route.but(_joueur) if route != null and not _heros_a_l_interieur
						else _joueur.global_position)
			Etat.ATTAQUE:
				if attaque.is_empty():
					_attaquer(delta, vers_joueur, a_portee)
				else:
					_tirer_et_garder_ses_distances(delta, vers_joueur, a_portee)
				if _vif != null:
					_vif.tourner(delta, vers_joueur)
			Etat.TOUCHE:
				_reaction -= delta
				if _reaction <= 0.0:
					_changer_etat(Etat.POURSUITE)

	if (etat == Etat.POURSUITE or etat == Etat.ATTAQUE) and _joueur != null:
		_s_ecarter(_joueur.global_position - global_position)
	if ecart_heros > 0.0 and _joueur != null:
		_traverse = not is_instance_valid(attire_par) and PassageLibre.traverse(self, _joueur, _traverse)
	_ralentir_dans_l_eau()
	if etat == Etat.POURSUITE or etat == Etat.RETOUR or etat == Etat.MARCHE:
		vitesse_voulue = velocity
	if _poussee_restante > 0.0:
		_poussee_restante -= delta
		velocity.x = _poussee.x
		velocity.z = _poussee.z
	_faire_son_pas()
	if etat == Etat.MARCHE:
		_contourner(delta, _prochain_point(marche.but()))
	elif etat == Etat.POURSUITE:
		_contourner(delta, _joueur.global_position if marche == null else _prochain_point(_joueur.global_position))
	elif etat == Etat.RETOUR and _sortie_de_l_escalier() == Vector3.ZERO:
		_contourner(delta, poste)


# À pied seulement : une chute garde sa vitesse, et le recul d'un coup vient après.
func _ralentir_dans_l_eau() -> void:
	if _nage == null:
		return
	_part_dans_l_eau = _nage.facteur(self)
	velocity.x *= _part_dans_l_eau
	velocity.z *= _part_dans_l_eau


## Vrai s'il attend à sa place, le héros encore loin de sa vue : rien ne peut changer tant
## qu'on ne le blesse pas, qu'on ne l'appelle pas ou que le héros n'approche pas. Vérifié à
## chaque pas : il repère le héros au même instant qu'avant.
func _tranquille() -> bool:
	return etat == Etat.REPOS and _perdu_de_vue <= 0.0 and _poussee_restante <= 0.0 and _danse == "" \
		and marche == null and coup_leve == null and is_on_floor() and _joueur != null \
		and Bulle.distance_a_plat(global_position, _joueur.global_position) > distance_detection + MARGE_DE_VEILLE


# Il attend sur place. Le joueur parti, il rentre au lieu de rester planté là.
func _chercher_dans_la_fumee(delta: float, du_poste: float) -> void:
	_perdu_de_vue -= delta
	move_and_slide()
	if _perdu_de_vue > 0.0 or du_poste <= RAYON_REPRISE:
		return
	if donnees["attitude"] != "hostile" or _joueur == null \
			or Bulle.distance_a_plat(global_position, _joueur.global_position) > distance_detection:
		_changer_etat(Etat.RETOUR)


# Debout au même endroit, il n'y a ni mur ni pente à chercher : le résultat est connu. Le sol
# est regardé de temps en temps, au cas où il partirait. Déplacé ou poussé : tout de suite.
func _faire_son_pas() -> void:
	var debout := velocity == Vector3.ZERO and get_platform_velocity() == Vector3.ZERO
	var pas := Engine.get_physics_frames()
	if _debout_leger and debout and is_on_floor() and global_position == _debout_ici \
			and pas - _dernier_pas <= PAS_SANS_BOUGER:
		return
	_dernier_pas = pas
	var couche := _suivre_la_pente()
	move_and_slide()
	if couche:
		# Lancé vers le haut, Godot ne recolle pas au sol en haut de la pente, et garde la montée en vitesse.
		if not is_on_floor():
			apply_floor_snap()
		velocity.y = 0.0
	_debout_ici = global_position if debout else Vector3.INF


# Au sol, une vitesse à plat heurte la pente, glisse et recommence : trois essais par pas, dix fois le prix.
# En montée, on la couche d'abord sur le sol : même vitesse qu'après ces glissades, un seul essai. En descente,
# Godot colle déjà au sol sans rien heurter. Une vitesse déjà montante ou descendante (en l'air, poussé) reste
# comme elle est. Rend true si la vitesse a été couchée.
func _suivre_la_pente() -> bool:
	if velocity.y != 0.0 or not is_on_floor():
		return false
	var sol := get_floor_normal()
	if sol.y > 0.9999 or velocity.dot(sol) >= 0.0:
		return false
	velocity = velocity.slide(sol)
	return true


## Le héros est tombé : il s'arrête et danse, tourné vers lui (vagues_chateau.gd).
func feter() -> void:
	if etat == Etat.MORT:
		return
	_danse = DANSES.pick_random()
	_changer_etat(Etat.REPOS)
	_jouer(_danse, true)
	lecteur.seek(randf() * lecteur.current_animation_length)  # chacun à son rythme


func danse() -> bool:
	return _danse != ""


func _danser() -> void:
	if _joueur != null:
		_regarder(_joueur.global_position - global_position)
	if not lecteur.is_playing() or not lecteur.current_animation.ends_with(_danse):
		_jouer(_danse, true)


# Vrai s'il suit sa route à cette image. Le héros hors d'atteinte ou mort ne l'arrête pas.
func _en_marche(delta: float) -> bool:
	if marche == null:
		return false
	if is_instance_valid(attire_par):  # sa route attend qu'il revienne au héros
		if etat == Etat.MARCHE or etat == Etat.REPOS:
			_changer_etat(Etat.POURSUITE)
		if "coince" in marche:
			marche["coince"] = 0.0  # il n'est pas coincé, il est ailleurs
		return false
	var perdu := _joueur == null or not _joueur_vivant() or _hors_d_atteinte()
	if not marche.doit_marcher(null if perdu else _joueur, delta):
		if etat == Etat.MARCHE or etat == Etat.REPOS:
			_changer_etat(Etat.POURSUITE)
		return false
	if etat == Etat.TOUCHE:
		_reaction -= delta
		if _reaction > 0.0:
			return true
	_changer_etat(Etat.MARCHE)
	vitesse = marche.allure() * essai["vitesse"]
	if marche.arrive():
		if marche.chasseur:
			_jouer(anim_repos)  # il attend le héros, le château ne l'intéresse pas
			return true
		_regarder(marche.regard())
		if not lecteur.is_playing() or not lecteur.current_animation.ends_with(anim_attaque):
			_jouer(anim_attaque, true)  # arrivé, il casse tout
		return true
	_avancer(delta, marche.but())
	velocity += marche.ecart
	return true


# Le prochain point de son chemin. En longeant un mur vers le but final, il s'éloignerait
# de l'ouverture au lieu d'y aller.
func _prochain_point(cible: Vector3) -> Vector3:
	return _chemin[_point] if _point < _chemin.size() else cible


func _trouver_le_joueur() -> void:
	if _joueur == null or not is_instance_valid(_joueur):
		attire_par = null
		_joueur = Cibles.le_heros(self)


# --- Attiré par un allié (allie_vise.gd) -------------------------------------------------

## Pourquoi il ne se laisse pas attirer maintenant, "" s'il le peut (cibles_des_ennemis.gd).
func refus_d_etre_attire() -> String:
	if epargne != "":
		return epargne
	if est_neutre():
		return "il est tranquille"
	if distance_detection <= 0.0 or has_method("est_sorti") and not call("est_sorti"):
		return "il ne guette personne"
	if _perdu_de_vue > 0.0:
		return "il est dans la fumée"
	if _abandon or _danse != "" or marche != null and "repart" in marche and marche["repart"]:
		return "il s'en va"
	return ""


## Vrai le temps d'un coup, d'un bond ou d'un sort : il ne change pas de cible au milieu.
func coup_en_cours() -> bool:
	return _impact_dans >= 0.0 or coup_leve != null and coup_leve.leve() \
		or gestes.any(func(geste: Node) -> bool: return geste.tient())


## Vrai tant qu'il s'occupe encore de l'allié qui l'attire ; faux s'il a renoncé.
func tient_sa_cible() -> bool:
	return etat == Etat.POURSUITE or etat == Etat.ATTAQUE or etat == Etat.TOUCHE


func prendre_pour_cible(allie: Node) -> void:
	attire_par = allie
	_changer_de_but(allie.corps)
	if marche != null:
		marche.frappe()  # ensuite, il s'en prend au héros un moment avant de reprendre sa route
	_se_lancer()


## [param annuler] : sa cible vient de disparaître, le coup levé contre elle ne part pas.
func revenir_au_heros(annuler := false) -> void:
	attire_par = null
	if not is_inside_tree():
		_joueur = null
		return
	_changer_de_but(Cibles.le_heros(self))
	if annuler:
		_laisser_le_coup()
	if etat == Etat.RETOUR and not _abandon:
		_changer_etat(Etat.POURSUITE)


func _changer_de_but(nouvelle: Node3D) -> void:
	_joueur = nouvelle
	_avis_perche = false
	_chemin_perime_dans = 0.0
	if route != null:
		route.changer_de_but()


func _se_lancer() -> void:
	if etat == Etat.REPOS or etat == Etat.RETOUR or etat == Etat.MARCHE:
		_changer_etat(Etat.POURSUITE)


# Un bond ou une course déjà partis finissent où ils allaient ; ce qui vise encore s'arrête.
func _laisser_le_coup() -> void:
	for geste in gestes:
		if geste.has_method("perdre_sa_cible"):
			geste.perdre_sa_cible()
	if etat == Etat.ATTAQUE:
		_changer_etat(Etat.POURSUITE)


## Joueur perché (sur une île volante) : plus haut que loin, aucun chemin n'y
## mène. Sans cela, le squelette courrait sur place en dessous. Activé par le
## réglage "hauteur_abandon" de la carte.
# Un héros qui bondit au-dessus de la foule n'est pas perché, il va retomber : pendant
# ce temps, l'ennemi garde l'avis qu'il avait.
func _hors_d_atteinte(delta := 0.0) -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat == null or not combat.has_method("en_bond") or not combat.en_bond():
		_avis_perche = _est_perche(delta)
	return _avis_perche


func _est_perche(delta: float) -> bool:
	# Sur l'escalier ou les îles : il n'y monte pas, il rentre.
	if degagement_escalier > 0.0 and AbriDuHeros.sur_les_iles(_joueur):
		return true
	# Dans un bâtiment ouvert ou sur son toit : il n'y entre que si on l'y laisse entrer, ou
	# si ce bâtiment se casse.
	_heros_a_l_interieur = false
	for batiment in AbriDuHeros.batiments(_joueur):
		if not (batiment.has_method("laisse_entrer") and batiment.laisse_entrer(self)) and not _peut_y_entrer(batiment):
			return true
		_heros_a_l_interieur = true
	if route != null and (etat == Etat.POURSUITE or route.renonce()):
		# Un tireur se passe de route, tant qu'il voit sa cible.
		return route.inaccessible(delta, _joueur) and (attaque.is_empty() or not _voit_joueur())
	if _heros_a_l_interieur:
		return false  # si haut qu'il soit, un escalier y mène
	var ecart := _joueur.global_position - global_position
	return hauteur_abandon > 0.0 and ecart.y > hauteur_abandon and ecart.y > Vector2(ecart.x, ecart.z).length()


# Une maison qui se casse (maison_attaquee.gd) n'arrête pas un ennemi. Un boss, si.
func _peut_y_entrer(batiment: Node) -> bool:
	return batiment.has_method("se_force") and batiment.se_force(_joueur.global_position) and not is_in_group("boss")


func _noter_s_il_renonce(renonce: bool) -> void:
	if renonce and not _renonce:
		var debug := get_node("/root/Debug")
		debug.noter("ennemi", "renonce, joueur inaccessible : %s" % debug.id_et_lieu(self))
	_renonce = renonce


func _avancer(delta: float, cible: Vector3) -> void:
	var direction := route.direction(delta, cible) if route != null else _vers_prochain_point(delta, cible)
	if _detour_restant > 0.0:
		_detour_restant -= delta
		direction = _detour
	velocity.x = direction.x * vitesse
	velocity.z = direction.z * vitesse
	if route != null and (direction == Vector3.ZERO) != _patiente:
		_patiente = not _patiente
		_jouer(anim_repos if _patiente else anim_poursuite)
	_regarder(cible - global_position if _patiente else direction)


## Les ennemis se traversent : ceux de derrière atteignent toujours le joueur.
## Pour ne pas s'empiler, chacun glisse à côté de ses voisins, autour du joueur,
## sans s'en éloigner.
func _s_ecarter(vers_joueur: Vector3) -> void:
	var poussee := Voisinage.poussee(self, ECART_VOISINS)
	var travers := Vector3(-vers_joueur.z, 0.0, vers_joueur.x).normalized()
	var glisse := travers * clampf(poussee.dot(travers), -1.0, 1.0) * vitesse * 0.4
	velocity.x += glisse.x
	velocity.z += glisse.z
	_reculer_du_heros(vers_joueur)


## Le héros entre dans les corps : l'ennemi se remet devant lui, sans le pousser,
## pour qu'on voie toujours ses gestes.
func _reculer_du_heros(vers_joueur: Vector3) -> void:
	var a_plat := Vector3(vers_joueur.x, 0.0, vers_joueur.z)
	var distance := a_plat.length()
	if distance >= ecart_heros or absf(vers_joueur.y) > 2.0:
		return
	# Exactement au même endroit : il recule droit derrière lui.
	var recul := -a_plat / distance if distance > 0.05 \
		else -modele_racine.global_basis.z.normalized()
	velocity.x += recul.x * vitesse * 0.4
	velocity.z += recul.z * vitesse * 0.4


func _rentrer(delta: float, du_poste: float) -> void:
	if du_poste <= RAYON_REPRISE:
		_soigner()
	var sortie := _sortie_de_l_escalier()
	if sortie != Vector3.ZERO:
		velocity.x = sortie.x * vitesse
		velocity.z = sortie.z * vitesse
		_regarder(sortie)
		return
	if du_poste > 0.5:
		if route == null or not _remis_au_poste(delta):
			_avancer(delta, poste)
		return
	_changer_etat(Etat.REPOS)
	_regarder(_depart.basis.z)


func _remis_au_poste(delta: float) -> bool:
	if global_position.distance_to(_retour_ici) > RETOUR_BLOQUE_M:
		_retour_ici = global_position
		_retour_bloque = 0.0
	_retour_bloque += delta
	if _retour_bloque < RETOUR_BLOQUE_S or (_joueur != null and _voit_joueur()):
		return false
	var debug := get_node("/root/Debug")
	debug.noter("ennemi", "coincé en rentrant, remis à son poste : %s" % debug.id_et_lieu(self))
	global_position = poste
	reset_physics_interpolation()
	return true


func _soigner() -> void:
	if personnage.obtenir_pv() < pv_max:
		get_node("/root/Debug").annoncer_soin(personnage, "retour au calme")
		personnage.definir_pv(pv_max)


# La carte des chemins ne connaît pas l'escalier : en rentrant, il en sort dans
# son axe. Vector3.ZERO ailleurs. Avec "chemins_ennemis", elle connaît les
# premières marches : le repousser d'à côté le ferait aller et venir sans fin.
func _sortie_de_l_escalier() -> Vector3:
	if degagement_escalier <= 0.0:
		return Vector3.ZERO
	var iles := get_tree().get_first_node_in_group("iles_volantes")
	return iles.redescente(global_position, route != null) if iles != null else Vector3.ZERO


## Direction à suivre : le prochain point du chemin, sinon tout droit.
func _vers_prochain_point(delta: float, cible: Vector3) -> Vector3:
	_chemin_perime_dans -= delta
	if _chemin_perime_dans <= 0.0:
		# Un peu de hasard : les ennemis ne cherchent pas tous à la même image.
		_chemin_perime_dans = (RECALCUL_CHEMIN if etat != Etat.MARCHE else RECALCUL_EN_MARCHE) + randf() * 0.1
		_chemin = _navigation.chemin(global_position, cible)
		# Le premier point est sa propre position, projetée sur la carte : en
		# pente elle tombe derrière lui, et il ferait demi-tour à chaque calcul.
		_point = 1
	while _point < _chemin.size():
		var ecart := _chemin[_point] - global_position
		ecart.y = 0.0
		if ecart.length() > 0.3:
			return ecart.normalized()
		_point += 1
	var tout_droit := cible - global_position
	return Vector3(tout_droit.x, 0.0, tout_droit.z).normalized()


## Si un obstacle le freine, repart un court instant le long de celui-ci.
func _contourner(delta: float, cible: Vector3) -> void:
	var reelle := get_real_velocity()
	if Vector2(reelle.x, reelle.z).length() > vitesse * _part_dans_l_eau * 0.5:
		_bloque = 0.0
		if _force_la_porte:
			_force_la_porte = false
			_jouer(anim_poursuite)
		return
	if _forcer_la_porte(delta):
		return
	_bloque += delta
	if _bloque < 0.2:
		return
	# Une collision peut avoir plusieurs contacts, et le premier est souvent le
	# sol : on les regarde tous.
	var normales: Array[Vector3] = []
	for i in get_slide_collision_count():
		var choc := get_slide_collision(i)
		for c in choc.get_collision_count():
			normales.append(choc.get_normal(c))
	for normale in normales:
		if absf(normale.y) > 0.7:
			continue  # c'est le sol
		var longer := Vector3(-normale.z, 0.0, normale.x).normalized()
		# Vers le prochain tournant : vers le but, il s'éloignerait de la porte.
		var vers := (route.prochain_point(cible) if route != null else cible) - global_position
		if longer.dot(vers) < 0.0:
			longer = -longer
		_detour = longer
		_detour_restant = 0.5
		_bloque = 0.0
		return


## Une porte fermée l'arrête : il frappe dessus jusqu'à ce qu'elle cède.
func _forcer_la_porte(delta: float) -> bool:
	for i in get_slide_collision_count():
		var porte := get_slide_collision(i).get_collider()
		if porte != null and porte.has_method("forcer") and porte.forcer(delta, self):
			_bloque = 0.0
			_detour_restant = 0.0
			if not _force_la_porte or not lecteur.is_playing():
				_jouer(anim_attaque, true)
			_force_la_porte = true
			return true
	return false


func _attaquer(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	_regarder(vers_joueur)
	if _impact_dans >= 0.0:
		# Un coup est parti : on attend le moment de l'impact.
		_impact_dans -= delta
		if _impact_dans < 0.0:
			coup_donne.emit()
		if _impact_dans < 0.0 and a_portee:
			var combat := _joueur.get_node_or_null("CombatJoueur")
			if combat != null:
				combat.recevoir_degats(_degats_du_coup(), false, personnage.obtenir_nom())
				combat.frappe_par.emit(self)
		if _impact_dans < 0.0 and is_instance_valid(attire_par):
			_blesser_qui_passe()
	elif not a_portee:
		_changer_etat(Etat.POURSUITE)
	elif _recharge <= 0.0 and (not peut_frapper.is_valid() or peut_frapper.call(self)) and _son_tour():
		_recharge = cadence_attaque
		if coup_leve != null:
			coup_leve.lever(vers_joueur)
			return
		_impact_dans = delai_impact
		_jouer(anim_attaque, true)
	elif not lecteur.is_playing():
		_jouer(anim_repos)


# Il frappait un allié : un héros devant lui, à sa portée, prend le coup aussi.
func _blesser_qui_passe() -> void:
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var vers := heros.global_position - global_position
		var a_plat := Vector3(vers.x, 0.0, vers.z)
		var combat := heros.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or a_plat.length() > portee_attaque or absf(vers.y) >= 2.0 \
				or a_plat.length() > 0.6 and a_plat.normalized().dot((_joueur.global_position - global_position).slide(Vector3.UP).normalized()) < DEVANT_LUI \
				or MurEntre.arrete(self, heros):
			continue
		combat.recevoir_degats(_degats_du_coup(), false, personnage.obtenir_nom())
		combat.frappe_par.emit(self)


func _tirer_et_garder_ses_distances(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	_regarder(vers_joueur)
	if _impact_dans >= 0.0:
		_impact_dans -= delta
		if _impact_dans < 0.0 and _voit_joueur():
			coup_donne.emit()
			_tirer()
	elif not a_portee:
		# Trop loin, ou un mur gêne : il cesse de tirer et se replace.
		_changer_etat(Etat.POURSUITE)
	elif _recharge <= 0.0 and (not peut_frapper.is_valid() or peut_frapper.call(self)) and _son_tour():
		_recharge = cadence_attaque
		if coup_leve != null:
			coup_leve.lever(vers_joueur)
			return
		_impact_dans = delai_impact
		_jouer(anim_attaque, true)
	elif approche > 0.0:
		_se_meler_a_la_foule(delta, vers_joueur)
	elif _recharge < cadence_attaque - delai_impact - 0.4 \
			and Vector2(vers_joueur.x, vers_joueur.z).length() < distance_min:
		# Recule entre deux tirs, moins vite que le joueur : on le rattrape.
		var recul := -Vector3(vers_joueur.x, 0.0, vers_joueur.z).normalized()
		velocity.x = recul.x * vitesse * 0.6
		velocity.z = recul.z * vitesse * 0.6
		_jouer(anim_recul)
	elif not lecteur.is_playing() or lecteur.current_animation.ends_with(anim_recul):
		_jouer(anim_repos)


func _son_tour(gros_coup := false, parable := false) -> bool:
	return tours == null or tours.demander(self, gros_coup, parable)


# Arrivé, il ne repart que si le héros s'éloigne d'un mètre de plus : pas de sur-place.
func _se_meler_a_la_foule(delta: float, vers_joueur: Vector3) -> void:
	var court := lecteur.is_playing() and lecteur.current_animation.ends_with(anim_poursuite)
	if Vector2(vers_joueur.x, vers_joueur.z).length() > approche + (0.0 if court else 1.0):
		_avancer(delta, _joueur.global_position)
		_jouer(anim_poursuite)
	elif court or not lecteur.is_playing():
		_jouer(anim_repos)


func _degats_du_coup() -> int:
	if coup_final.is_valid():
		return roundi(coup_final.call(self) * essai["degats"])
	var heros: Personnage = get_node("/root/Joueur").personnage
	var vie := heros.pv_max_sans_equipement()
	return roundi(vie * part_du_coup
		* RegleDegats.avant_armure(float(heros.degats_subis(degats)) / vie, rarete_de_reference()))


func _voit_joueur() -> bool:
	return _verrait_joueur(global_position)


## De [param ici], le verrait-il ?
func _verrait_joueur(ici: Vector3) -> bool:
	var requete := PhysicsRayQueryParameters3D.create(ici + HAUTEUR_TIR,
		Cibles.point_vise(_joueur), Projectile.MASQUE_ENNEMI)
	if is_instance_valid(attire_par):  # le héros au milieu n'est pas un mur : il prendra la flèche
		requete.exclude = Cibles.corps_a_ignorer(self)
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return touche.is_empty() or touche.collider == _joueur


## Vise là où se trouve le joueur à cet instant : en bougeant, il esquive. Ou suit la
## [param direction] visée plus tôt. [param arrete_par_les_siens] : un squelette sur le
## chemin l'arrête, sans être blessé ; sinon il les traverse.
func _tirer(direction := Vector3.ZERO, arrete_par_les_siens := false) -> void:
	var depart := global_position + HAUTEUR_TIR
	var projectile := Projectile.new()
	projectile.direction = direction if direction != Vector3.ZERO \
		else (Cibles.point_vise(_joueur) - depart).normalized()
	if is_instance_valid(attire_par):
		projectile.allie_vise = attire_par
	projectile.vitesse = attaque["vitesse_projectile"]
	projectile.portee = attaque["portee"]
	projectile.degats = _degats_du_coup()
	projectile.son = id_pnj
	projectile.cause = personnage.obtenir_nom()
	projectile.chemin_modele = attaque.get("modele", "")
	projectile.chemin_effet = attaque.get("effet_visuel", "")
	projectile.masque = Projectile.MASQUE_JOUEUR if arrete_par_les_siens else Projectile.MASQUE_ENNEMI
	projectile.camp = "ennemis" if arrete_par_les_siens else ""
	projectile.tireur = get_rid()
	projectile.id_tireur = get_node("/root/Debug").id_de(self)
	projectile.add_to_group("projectiles_ennemis")
	var monde := get_tree().current_scene if get_tree().current_scene != null else owner
	if monde == null:
		monde = get_tree().root
	projectile.position = depart
	monde.add_child(projectile)


## Ce qu'on peut lui changer en jouant.
func valeurs_d_essai() -> Array:
	return essai.keys()


## « vie », « vitesse » ou « degats », multiplié par [param facteur] ; 1 : comme avant.
## Blessé, il garde la même part de vie.
func regler_l_essai(quoi: String, facteur: float) -> void:
	var part: float = facteur / essai[quoi]
	if quoi == "vie" and essai["vie"] == 1.0:
		_pv_avant_essai = pv_max
	essai[quoi] = facteur
	match quoi:
		"vie":
			renfort_vie *= part
			if _tient() > 0.0:
				accorder_sa_vie()
				return
			pv_max = maxi(roundi(_pv_avant_essai * facteur), 1)
			get_node("/root/Debug").annoncer_soin(personnage, "valeur changée")
			personnage.etirer_pv_max(pv_max)
		"vitesse":
			var controles := Controles.de(self)
			if controles != null:
				controles._rendre_sa_vitesse()  # ralenti : sinon il le resterait
			vitesse *= part
			_choisir_la_course()
		"degats":
			force *= part
			degats = roundi(_degats_a_l_arrivee * force)


## Multiplie la vie et les dégâts qu'il a à son arrivée, coups et tirs. Sa barre
## repart pleine.
func renforcer(vie: float, force_voulue: float) -> void:
	force = force_voulue * essai["degats"]
	degats = roundi(_degats_a_l_arrivee * force)
	renfort_vie = vie * essai["vie"]  # gardé quand le héros change de niveau (accorder_sa_vie)
	pv_max = roundi(pv_max * vie)
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(pv_max)


## Ce qu'un coup de [param montant] lui retire vraiment. À demander avant
## subir_degats() (coup_donne.gd, porter()).
func degats_encaisses(montant: int, en_zone: bool) -> int:
	return roundi(montant * fragilite * (1.0 - donnees["resiste_zone"] if en_zone else 1.0))


## Vrai s'il est tranquille : il n'a ni vu ni senti le héros (« Guetteur », talents_arc.gd).
func n_a_rien_vu() -> bool:
	return etat in [Etat.REPOS, Etat.MARCHE] and _perdu_de_vue <= 0.0


## Vrai le temps d'un coup qui blesse sans l'ébranler : une balle dans une rafale. Sans cela,
## dix balles par seconde le figeraient.
var encaisse_debout := false


## [param raison] : pourquoi on ne doit pas le combattre maintenant ; "" : il redevient un ennemi.
func epargner(raison: String) -> void:
	if raison == epargne:
		return
	epargne = raison
	if raison == "":
		remove_from_group(EPARGNES)
	else:
		add_to_group(EPARGNES)
	var barre := get_node_or_null("BarreVie") as Node3D
	if barre != null:
		barre.visible = raison == "" and est_vivant() and not has_meta(&"barre_en_haut")  # barre_boss.gd
	if raison != "" and is_inside_tree():
		for ciblage in get_tree().get_nodes_in_group("ciblage"):
			if ciblage.cible_actuelle() == self:
				ciblage.perdre()
	_noter_epargne("épargné : %s" % raison if raison != "" else "de nouveau à combattre")


## Vrai s'il est épargné : [param quoi] (un clic, un coup) lui est refusé, et c'est écrit.
func refuser(quoi: String) -> bool:
	if epargne == "":
		return false
	_noter_epargne("%s refusé : %s" % [quoi, epargne])
	return true


func _noter_epargne(quoi: String) -> void:
	if not is_inside_tree():
		return
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("combat", "%s : %s" % [debug.id_et_lieu(self), quoi])


## Appelé par l'attaque du joueur.
func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0:
		return
	if refuser("coup de %d" % montant):
		return
	_perdu_de_vue = 0.0
	if coup_subi.is_valid():
		montant = coup_subi.call(self, montant)
	if marche != null:
		marche.frappe()
	personnage.modifier_pv(-montant)
	# Différé : après la réaction ou la mort, que l'arrêt sur image doit figer.
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	# Rentrant parce qu'il a abandonné, il encaisse sans répondre ni appeler
	# (provisoire) ; rentrant pour une autre raison (joueur mort), un tir le
	# ramène au combat.
	var renonce := etat == Etat.RETOUR and _abandon
	if not renonce:
		_appeler_les_voisins()
	if not personnage.est_vivant():
		_mourir()
		return
	if renonce or encaisse_debout or Controles.encaisse_sans_broncher(self) or coup_leve != null and coup_leve.tient_bon():
		return
	# Frappé pendant qu'il est sonné : il le reste au moins aussi longtemps.
	var deja := _reaction if etat == Etat.TOUCHE else 0.0
	_changer_etat(Etat.TOUCHE)
	_reaction = maxf(duree_reaction, deja)
	_jouer(_au_hasard("touches", anim_touche), true)


## Faux pour ce que rien n'ébranle : boss, gardiens, mannequins.
func repoussable() -> bool:
	return not inebranlable


## Recule de [param distance] mètres dans [param direction] ; un mur l'arrête.
func repousser(direction: Vector3, distance: float) -> void:
	var controles := Controles.de(self)
	if controles != null:
		controles.repousser(direction, distance)
		return
	if not Styles.actif() or etat == Etat.MORT or not repoussable() or distance <= 0.0:
		return
	if coup_leve != null and not coup_leve.tient_bon():
		coup_leve.baisser()
	_poussee = Vector3(direction.x, 0.0, direction.z).normalized() * distance / DUREE_POUSSEE
	_poussee_restante = DUREE_POUSSEE


## Sonné [param duree] secondes : il ne bouge plus et ne blesse plus.
func etourdir(duree: float) -> void:
	var controles := Controles.de(self)
	if controles != null:
		controles.etourdir(duree)
		return
	if not Styles.actif() or etat == Etat.MORT or not repoussable() or duree <= 0.0:
		return
	var deja := _reaction if etat == Etat.TOUCHE else 0.0
	_changer_etat(Etat.TOUCHE)
	_reaction = maxf(duree, deja)
	if is_instance_valid(_etoiles_sonne):
		_etoiles_sonne.queue_free()
	_etoiles_sonne = Label3D.new()
	_etoiles_sonne.name = "Etoiles"
	_etoiles_sonne.text = "★ ★ ★"
	_etoiles_sonne.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_etoiles_sonne.modulate = Color(1.0, 0.85, 0.3)
	_etoiles_sonne.outline_size = 10
	_etoiles_sonne.font_size = 48
	_etoiles_sonne.pixel_size = 0.008
	_etoiles_sonne.position = Vector3(0.0, 2.5, 0.0)
	add_child(_etoiles_sonne)
	get_tree().create_timer(_reaction, false, true).timeout.connect(_etoiles_sonne.queue_free)


## Appelé par un tir venu de loin, juste avant les dégâts : même en train de
## rentrer, il se retourne et poursuit au lieu de se laisser tuer.
func provoquer(duree: float) -> void:
	if etat == Etat.MORT:
		return
	_acharne = duree
	if etat == Etat.RETOUR:
		_changer_etat(Etat.POURSUITE)


# Un seul rang : les voisins alertés n'appellent personne.
func _appeler_les_voisins() -> void:
	var rayon := Catalogue.reglage("alerte_rayon_m")
	if rayon <= 0.0 or donnees["attitude"] != "hostile":
		return
	_trouver_le_joueur()
	if _joueur == null or not _joueur_vivant() or _hors_d_atteinte():
		return
	var debug := get_node("/root/Debug")
	var venus := PackedStringArray()
	for voisin: Node3D in get_tree().get_nodes_in_group("ennemis"):
		# Déjà au combat, il ne viendra pas : inutile de chercher s'il entend. Trente ennemis
		# serrés blessés d'un coup, c'était neuf cents rayons dans la même image.
		if voisin != self and voisin.has_method("rejoindre") \
				and (not voisin.has_method("peut_rejoindre") or voisin.peut_rejoindre()) \
				and global_position.distance_to(voisin.global_position) <= rayon \
				and _se_fait_entendre(voisin.global_position) and voisin.rejoindre(_acharne):
			venus.append("%s à %.1f m" % [debug.id_de(voisin), global_position.distance_to(voisin.global_position)])
	if not venus.is_empty():
		debug.noter("ennemi", "entraide : %s appelle, viennent %s" % [debug.id_et_lieu(self), ", ".join(venus)])


## Ni à travers un mur, ni entre une île et le sol. Les arbres n'arrêtent rien.
func _se_fait_entendre(point: Vector3) -> bool:
	if absf(point.y - global_position.y) > Catalogue.reglage("alerte_hauteur_m"):
		return false
	var requete := PhysicsRayQueryParameters3D.create(global_position + HAUTEUR_TETE,
		point + HAUTEUR_TETE, Calques.DECOR)
	if _joueur is CollisionObject3D:
		requete.exclude = [_joueur.get_rid()]  # il est sur le calque du décor
	return get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


## Un voisin blessé l'appelle : il poursuit le joueur, au moins [param duree]
## secondes. Occupé, neutre ou incapable de repérer (gardien, mannequin) : non.
## Vrai s'il vient.
func rejoindre(duree: float) -> bool:
	if not peut_rejoindre():
		return false
	_acharne = maxf(_acharne, duree)
	_changer_etat(Etat.POURSUITE)
	SigneAlerte.poser(self)
	return true


func peut_rejoindre() -> bool:
	return etat == Etat.REPOS and donnees["attitude"] == "hostile" and distance_detection > 0.0 \
		and _perdu_de_vue <= 0.0


## Bombe fumigène : pendant [param secondes], il ne sait plus où est le joueur et
## lâche ce qu'il faisait. Un coup reçu le réveille.
func perdre_de_vue(secondes: float) -> void:
	if etat == Etat.MORT:
		return
	_perdu_de_vue = maxf(_perdu_de_vue, secondes)
	_acharne = 0.0
	# Son bond est un geste : changer d'état ne l'arrête pas. Il finirait sur le héros, et la
	# fumée ne compterait pas ce temps-là.
	if _vif != null:
		_vif.annuler()
	_changer_etat(Etat.REPOS)


## Appelé à la mort du joueur : retour au poste.
func oublier_joueur() -> void:
	_acharne = 0.0
	if marche != null:
		marche.oublier()
	elif etat != Etat.MORT and etat != Etat.REPOS:
		_changer_etat(Etat.RETOUR)


func est_vivant() -> bool:
	return etat != Etat.MORT


## Distance à plat d'un point au bord du corps (négative : dedans).
func distance_bord(point: Vector3) -> float:
	return Bulle.distance_a_plat(global_position, point) - rayon_corps


## Vrai tant qu'une créature neutre n'a pas été dérangée.
func est_neutre() -> bool:
	return donnees["attitude"] == "neutre" and (etat == Etat.REPOS or etat == Etat.RETOUR)


func _mourir() -> void:
	_changer_etat(Etat.MORT)
	_jouer(_au_hasard("morts", anim_mort), true)
	velocity = Vector3.ZERO
	# Plus de physique, plus de collision : le corps reste là sans bloquer.
	set_physics_process(false)
	collision.set_deferred("disabled", true)
	var sursis := retenir_mort
	_en_sursis = sursis
	if not sursis:
		_laisser_butin()
		get_tree().call_group("corps_au_sol", "suivre", self)  # carte d'essai : il attend la fouille
		if _vole_en_eclats():
			# Le corps disparaît ; le point de fouille, lui, reste là.
			EffetsOs.faire_voler(self)
	mort.emit()
	if not sursis:
		_prevoir_retour()


## Système « eclats_os » (data/systemes.json) : les squelettes seulement.
func _vole_en_eclats() -> bool:
	return donnees.get("famille", "") == "squelette" and Catalogue.systeme_actif("eclats_os")


## La mort en sursis devient la mort finale : butin, expérience, quêtes, retour.
## Renvoie false s'il n'y avait pas de mort en sursis.
func achever() -> bool:
	if not _en_sursis:
		return false
	_en_sursis = false
	retenir_mort = false
	_laisser_butin()
	get_tree().call_group("corps_au_sol", "suivre", self)  # carte d'essai : il attend la fouille
	# progression_joueur.gd compte la mort en voyant ce signal à 0 PV.
	personnage.pv_change.emit(0, pv_max)
	_prevoir_retour()
	return true


func _prevoir_retour() -> void:
	# Un poste de la bulle (bulle_ennemis.gd) gère lui-même le retour.
	if reapparition > 0.0 and not has_meta("poste_bulle"):
		Reapparition.prevoir(self, _depart)


# Avant mort.emit() : la durée du corps est lue par ceux qui le retirent.
func _laisser_butin() -> void:
	if _laisser_butin_fixe(float(Catalogue.reglages_butin()["duree_cadavre_butin"]), 0.9):
		return
	var joueur := get_node_or_null("/root/Joueur")
	var objets: Array = []
	if joueur != null and not _tenue_deja_par_terre():
		objets.append(Tenues.d_un_ennemi(joueur, tirage, experience_donnee, part_de_recompense))
	if (objets.is_empty() or objets[0].is_empty()) and (part_de_recompense >= 1.0 or tirage.randf() < part_de_recompense):
		var raretes := Butin.avec_de_la_chance(raretes_du_butin)
		for i in int(donnees["tirages_butin"]):
			objets.append(Butin.butin_de(donnees, tirage, raretes.duplicate()))  # tirer() remplit ce qu'il reçoit
			if gain_en_plus > 0.0 and not objets[-1].is_empty() and tirage.randf() < gain_en_plus:
				objets.append(Butin.butin_de(donnees, tirage, raretes.duplicate()))
	objets = objets.filter(func(objet: Dictionary) -> bool: return not objet.is_empty())
	if objets.is_empty():
		return
	butin = objets.pop_front()
	autres_butins = objets
	var reglages := Catalogue.reglages_butin()
	duree_cadavre = float(reglages["duree_cadavre_butin"])
	_marquer_butin(0.9)


## Butin sans hasard (gains_fixes.gd) : ce qu'il laisse est écrit dans butin.json, sans
## tirage. Vrai si c'est le cas (même s'il ne laisse rien) : le tirage n'a pas lieu.
func _laisser_butin_fixe(duree: float, hauteur: float) -> bool:
	var joueur := get_node_or_null("/root/Joueur")
	if joueur == null or not GainsFixes.actif():
		return false
	var objets := GainsFixes.d_un_ennemi(joueur, donnees)
	var debug := get_node("/root/Debug")
	debug.noter("butin", "%s laisse, sans hasard : %s" % [debug.id_et_lieu(self), GainsFixes.decrire(objets)])
	if objets.is_empty():
		return true
	butin = objets.pop_front()
	autres_butins = objets
	duree_cadavre = duree
	_marquer_butin(hauteur)
	return true


# Une tenue qui attend sur un corps suffit : la première est garantie, pas dix.
func _tenue_deja_par_terre() -> bool:
	return get_tree().get_nodes_in_group("ennemis").any(func(e: Node) -> bool:
		return e != self and e.get("butin") is Dictionary and e.butin.has("avec"))


# Le signe au-dessus d'un corps qui porte quelque chose (boss.gd choisit sa hauteur).
func _marquer_butin(hauteur: float) -> void:
	SigneButin.poser(self, butin["rarete"], ToucheFouiller.invite("fouiller"), hauteur)


## Le signe grossit et dit quoi faire quand le joueur est à portée.
func signaler_butin(a_portee: bool) -> void:
	SigneButin.montrer_portee(self, a_portee)


## Prend l'objet montré. Vide, le corps disparaît ensuite sans tarder.
func prendre_butin() -> void:
	if butin.is_empty():
		return
	SigneButin.retirer(self)
	butin = {}
	if not autres_butins.is_empty():
		butin = autres_butins.pop_front()
		_marquer_butin(0.9)
		return
	duree_cadavre = Metiers.corps_fouille_s()
	fouille = true
	butin_pris.emit()


func _changer_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat != Etat.RETOUR:
		_abandon = false
		_renonce = false
	if nouvel_etat == etat:
		return
	etat = nouvel_etat
	_impact_dans = -1.0  # changer d'état annule le coup en cours
	if coup_leve != null:
		coup_leve.baisser()
	_chemin_perime_dans = 0.0
	if marche != null and etat != Etat.MORT:
		vitesse = marche.allure() if etat == Etat.MARCHE else marche.course
	match etat:
		Etat.REPOS, Etat.ATTAQUE:
			_jouer(anim_repos)  # en attaque : le coup remplace le repos
		Etat.POURSUITE, Etat.RETOUR, Etat.MARCHE:
			_patiente = false
			_retour_ici = Vector3.INF
			_jouer(anim_poursuite)


func _au_hasard(liste: String, defaut: String) -> String:
	var clips: Array = _variete().get(liste, [])
	return clips.pick_random() if not clips.is_empty() else defaut


func _joueur_vivant() -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if is_instance_valid(attire_par) and combat != null:
		return combat.est_vivant()
	return combat == null or combat.est_vivant() and not get_node("/root/Joueur").personnage.repit


func _regarder(direction: Vector3) -> void:
	modele_racine.global_rotation.y = atan2(direction.x, direction.z) + decalage_orientation
