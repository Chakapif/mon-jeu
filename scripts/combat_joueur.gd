extends Node
## =========================================================================
## combat_joueur.gd — Capacités du joueur et dégâts reçus
## =========================================================================
## Composant posé sous le nœud Player (scenes/player.tscn).
##
## Tout ce qui distingue une capacité d'une autre vient de capacites.json :
## coût, recharge, geste, effet, délai, portée, dégâts... Ce script ne suppose
## pas qu'une capacité est au corps à corps ni instantanée. Il connaît des
## EFFETS ("frappe", "dash", "projectile", "eclair") ; une capacité de plus avec un effet
## existant ne demande que des données, un nouvel effet demande une branche
## dans _appliquer_effet().
##
## Champs lus :
##   animation      clip joué sur le chevalier
##   effet          "frappe" | "dash" | "projectile" | "eclair" | "blocage"
##   duree_blocage  (blocage) secondes pendant lesquelles tous les dégâts sont
##                  arrêtés ; la recharge commence à la fin
##   visee          "ennemi_proche" (se tourne vers lui) | "devant" | "camera" (là où
##                  elle regarde quand le sort part, ou l'ennemi cliqué : viseur.gd)
##   cible_obligatoire  sans ennemi désigné (et à portée), la capacité ne part
##                  pas : ni geste, ni recharge, ni mana
##   marge_impact   (frappe) un coup lancé à portée touche encore si la cible
##                  s'est éloignée d'au plus cette distance au moment de l'impact
##   hauteur_max    (frappe) dénivelé toléré, 2 m sinon
##   portee_auto    (projectile, eclair) portée sans cible désignée : la visée
##                  automatique ne va pas réveiller un ennemi lointain
##   delai_impact   secondes entre le lancement et l'effet
##   facteur_vitesse  son allure pendant la préparation, avec les styles (1 sinon)
##   incantation_s  temps de préparation avant que la capacité parte (0 par
##                  défaut) : barre à l'écran ; mana et recharge ne sont pris
##                  que si elle part ; cible morte ou trop loin, étourdissement
##                  ou mort : rien ne part
##   annulee_en_bougeant  une touche de déplacement, un saut ou une esquive
##                  annule l'incantation, et l'empêche de commencer
##   duree_action   secondes pendant lesquelles aucune autre capacité ne part
##   portee, degats (frappe, projectile, eclair) ; la portée d'un projectile ou
##                  d'un éclair se mesure en 3D, sans viser ce qu'un décor masque
##   distance, duree (dash)
##   vitesse_projectile, modele (projectile)
##   rayon_explosion, degats_explosion (projectile qui explose, facultatifs)
##   meche_s        (projectile) il se plante et n'explose qu'après (fleche_explosive.gd)
##   touches_max    (avec meche_s ou traverse) l'explosion, ou la flèche qui traverse,
##                  ne blesse pas plus d'ennemis
##   effet_visuel   scène d'effet (projectile, eclair), facultative
##   recul, etourdit_s, interrompt
##                  ce que subit l'ennemi touché, en plus des dégâts : mètres,
##                  secondes, coup arrêté (controles_ennemi.gd)
##   recul_par_couleur  {"rare": 0.8, ...} : à la place de « recul », selon la couleur de
##                  l'arme (pouvoirs.gd)
##   traverse       (projectile) blesse tous ceux à tant de mètres de sa ligne, un
##                  mur l'arrête
##   rapproche, rapproche_s
##                  (projectile) un tir qui touche enlève ces secondes d'attente à ce
##                  sort, une seule fois même s'il traverse dix ennemis
##   acheve         (frappe) tue l'ennemi à bout de vie (mise_a_mort.gd)
##   rythme_fixe    (frappe) le même coup avec toutes les armes, sans balayage
##   guide          (projectile) suit l'ennemi désigné par ciblage.gd
##   brule_part, brule_s, brule_pas_s
##                  (souffle) la part du coup que le feu prend encore, en combien de
##                  secondes et tous les combien (brulure.gd)
##   allumee        les champs qui changent quand sa touche est allumée (quatre_coups.gd)
##   explication_allumee  ce que l'info-bulle dit d'elle dans ce cas
##   si_systeme     {"nom": {...}} : les champs qui changent si ce système est allumé
##   compte         ce que vaut ce coup de la touche 1 s'il touche, 1 sinon (quatre_coups.gd)
##   tant_que_tenue (projectile) la touche gardée enfoncée le relance (tir_tenu.gd)
##
## Les effets des styles (« eventail », « charge », « geant »...) sont dans
## pouvoirs.gd, posé ici quand le système « styles » est allumé. Il adapte aussi
## chaque capacité à l'arme et aux cartes, et change les dégâts faits et reçus.
## Ceux de l'arbre de talents (« charge », « teleportation », « bulle », « soin ») sont
## dans sorts_talents.gd, posé ici quand le système « arbre_talents » l'est.
##
## L'ennemi désigné passe avant la visée automatique. Un sort à distance sur
## une cible trop loin ou masquée ne part pas et ne coûte rien.
##
## Un mur ou un arbre arrête le projectile, son explosion et l'éclair.
##
## Tout ce qui blesse ou tue le joueur passe par recevoir_degats() ou tuer() :
## le bouclier levé s'y vérifie (bloque_le_coup()), et nulle part ailleurs.
##
## - La barre d'action (cases 1 à 4, jusqu'à 6 selon la classe) appelle
##   lancer_case(). Le clic gauche dans le monde n'attaque pas : il tourne la
##   caméra (camera_rig.gd).
## - Une attaque tourne le chevalier vers l'ennemi, jamais le cap du héros.
## - Refus sans rien dépenser : mort, action en cours, recharge, mana.
## - Points de vie et mana passent par le composant StatsVitales du joueur
##   (stats_vitales_joueur.gd). L'interface est branchée par main.gd.

## Temps de recharge restant de la case [param index] (à partir de 0), en secondes.
signal recharge_change(index: int, restant: float)
## La recharge du sort de cette case vient d'avancer d'un coup (avancer_la_recharge).
signal recharge_avancee(index: int)
## Un geste commence sur l'AnimationPlayer ([param duree] : 0 = sa longueur).
signal geste_joue(clip: String, duree: float)
## Une capacité vient de partir.
signal capacite_lancee(capacite: Dictionary)
## Son effet se produit (départ du projectile, éclair, coup).
signal capacite_appliquee(capacite: Dictionary)
## Une capacité est refusée : pas encore prête, trop loin ou hors de vue.
signal capacite_refusee(capacite: Dictionary)
## Une capacité est refusée faute de mana.
signal mana_insuffisant(capacite: Dictionary)
## Un coup du joueur vient de toucher : épée, tir, sort ou attaque automatique.
signal coup_porte(cible: Node3D, degats: int)
## Un ennemi de mêlée vient de le toucher, même si le bouclier ou la bulle a tout arrêté.
signal frappe_par(ennemi: Node3D)
## Le bouclier levé vient d'arrêter un coup. [param id] : la capacité qui l'a levé.
signal coup_pare(id: String)

const Calques := preload("res://scripts/calques.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Projectile := preload("res://scripts/projectile.gd")
const FlecheExplosive := preload("res://scripts/fleche_explosive.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const BarreIncantation := preload("res://scripts/barre_incantation.gd")
const EsquiveParfaite := preload("res://scripts/esquive_parfaite.gd")
const MiseAMort := preload("res://scripts/mise_a_mort.gd")
const ManaDesSorts := preload("res://scripts/mana_des_sorts.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const TouchesRetenues := preload("res://scripts/touches_retenues.gd")
const TirTenu := preload("res://scripts/tir_tenu.gd")
const CoupAutomatique := preload("res://scripts/coup_automatique.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Pouvoirs := preload("res://scripts/pouvoirs.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const SortsTalents := preload("res://scripts/sorts_talents.gd")
## Arbre de talents : plus écartée de la visée (radians), une lame ne suit plus la cible.
const ECART_GUIDE := 0.06
## Ce qui déplace le héros : possible bouclier levé, coupe une incantation, et
## interdit en vol.
const DEPLACEMENTS := ["dash", "charge", "traversee", "teleportation", "bond", "volte", "pique"]
## Avec les styles, ces effets-là partent toujours : ils coupent une préparation, et un
## coup déjà payé porte juste avant eux. Le lever de bouclier a sa propre règle. Une touche
## allumée (quatre_coups.gd) part de la même façon, quel que soit son effet.
const URGENTS := ["charge", "teleportation", "bond", "pique", "esquive", "bulle", "tourbillon", "souffle", "rocher"]
## Avec ce système, bouclier levé ou arme en travers, la touche 1 frappe encore ; une autre
## attaque attend qu'il baisse sa garde.
const COUPS_EN_GARDE := "coups_en_garde"
## La touche 5 : avec « touche_5_etourdi », son sort part même étourdi et relève le héros,
## si c'est un sort de survie (« survie » dans capacites.json).
const CASE_DE_SURVIE := 4
## Hauteur, au-dessus des pieds, d'où part un projectile et qu'il vise.
const HAUTEUR_TIR := Vector3(0.0, 1.0, 0.0)
## Contre un créneau ou un parapet, le héros se penche : il regarde de ses yeux, la tête
## passée au-dessus (choix d'essai, à revoir).
const HAUTEUR_OEIL := 1.6
const PENCHE_M := 0.9
## Dénivelé toléré au corps à corps, sans "hauteur_max" dans les données.
const HAUTEUR_MELEE := 2.0
## Aucun sort n'attend plus longtemps, quoi que dise la partie relue.
const ATTENTE_MAX_S := 60.0

var stats: StatsVitales
## Ajouté aux dégâts de la frappe et du projectile (voir progression_joueur.gd).
var bonus_degats := 0
## Part des dégâts reçus en moins, après l'armure (0,2 : 20 %).
var protection := 0.0
## Part d'incantation en moins (0,2 : 20 % plus courte).
var incantation_en_moins := 0.0
## Vrai : un courant l'emporte (boss_final/eau/conduite.gd). Il monte et descend avec lui :
## ses coups se mesurent dans les trois dimensions, comme en vol.
var porte := false
## Mètres de plus pour ses coups de près, tant que ce courant l'emporte.
var allonge := 0.0
## Agrippé par la foule, il va moins vite (foule_qui_presse.gd).
var allure_dans_la_foule := 1.0
## Vrai : lutter contre ce courant ne coupe pas un sort.
var incante_en_tournant := false
## Vrai : le bouclier et le dash suspendent un sort au lieu de le couper. Il reprend après,
## là où il en était.
var reprend_son_sort := false

var _joueur: CharacterBody3D
var _lecteur: AnimationPlayer
var _recharges := {}       # id de capacité -> secondes restantes
var _occupe := 0.0         # temps restant de l'action en cours
var _en_cours := {}        # capacité dont l'effet n'est pas encore parti
var _case_en_cours := ""   # et la case d'où elle part
var _effet_dans := -1.0    # temps restant avant l'effet (-1 = aucun)
# Ennemi visé par la dernière capacité. Mort, il finit par être libéré : lu ici,
# il vaut alors null, jamais une instance libérée (GDScript la refuse).
var _cible: Node3D:
	get:
		return _cible if is_instance_valid(_cible) else null
var _cible_designee := false  # _cible vient de ciblage.gd
var _cible_retenue := false   # la capacité est partie sur un ennemi, même libéré depuis
var _charges := 0  # tirs qui ont touché, pour une capacité à "charges_requises"
var _appui_garde := ""  # sort urgent qui attend que le coup en cours ait porté
var _apres_la_garde := ""  # sort pressé bouclier levé, qui attend qu'il le baisse
var _dash_restant := 0.0
var _dash_vitesse := Vector3.ZERO
var sans_recharge := false  # panneau d'essai
# Longue-vue de MJ (vol_mj.gd, longue_vue.gd), carte d'essai seulement.
var intouchable := false         # ni coup reçu, ni capacité, ni auto-attaque
var ignore_des_ennemis := false  # ils le croient mort : ils rentrent à leur poste
var longue_vue_en_main := false  # ce n'est pas une arme : ni coup, ni sort
var _incantation := {}     # capacité en préparation
var _incante := 0.0        # secondes de préparation écoulées
var _sort_suspendu := {}   # le sort qu'un geste suspend, tant que ce geste dure
var _barre_incantation: CanvasLayer
var _bouclier := 0.0       # temps de bouclier levé restant
var _blocage := {}         # la capacité qui l'a levé
var parade_payee := false  # combat final : une garde levée ne coûte qu'une fois (punitions.gd)
var _bouclier_montre: BoneAttachment3D  # bouclier simple, s'il n'en porte pas
var _touches: Node         # touches_retenues.gd (système « combats_dynamiques »)
var _tir_tenu: Node        # tir_tenu.gd (système « styles »)
var _esquive_parfaite: Node  # esquive_parfaite.gd, null si le système est éteint
var _mise_a_mort: Node       # mise_a_mort.gd, de même
var _bouclier_au_dos: BoneAttachment3D  # le sien, caché tant qu'il est devant
## Ce qui a porté le dernier coup, "" si ce n'est pas dit (journal de la partie).
var derniere_attaque := ""
## Les pouvoirs des styles, ou null si le système est éteint.
var pouvoirs: Node
## Les sorts de l'arbre de talents, ou null si le système est éteint.
var sorts_talents: Node
## La façon de jouer en cours (facons_de_jouer.gd), ou null. Elle répond à ce qu'elle veut
## parmi : toucher(index) -> bool, interdit(capacite) -> bool, presser(capacite) -> Dictionary,
## refus(capacite) -> String, appliquer(capacite, cible) -> bool, facteur(id) -> float,
## part_recue() -> float, limiter(perte) -> int, insaisissable() -> bool, tout_arreter(),
## incantation_coupee(capacite, cible, pourquoi).
var facon: Node
var _derniere_etincelle := -100
var _regard := Vector3.ZERO      # vers où il frappe, le temps du geste
var _dos_a_la_cible := false     # il fuit celui qu'il vise
## Vers où il reste tourné tant que ce n'est pas nul (pluie de flèches).
var regard_tenu := Vector3.ZERO


func _ready() -> void:
	_joueur = get_parent() as CharacterBody3D
	_joueur.add_to_group("joueur")

	stats = _joueur.get_node("StatsVitales")
	stats.pv_change.connect(_sur_pv_change)
	stats.limite = func(perte: int) -> int: return _demander(&"limiter", [perte], perte)
	_barre_incantation = BarreIncantation.new()
	add_child(_barre_incantation)

	# Différé : le reste de la scène (Knight) doit être prêt.
	_preparer_animation.call_deferred()
	if Catalogue.systeme_actif("auto_attaque_joueur"):
		var automatique := CoupAutomatique.new()
		automatique.name = "CoupAutomatique"
		add_child(automatique)
	if CoupEvite.voulu():
		var evite := CoupEvite.new()
		evite.name = CoupEvite.NOM
		add_child(evite)
	if Styles.actif():
		pouvoirs = Pouvoirs.new()
		pouvoirs.name = "Pouvoirs"
		add_child(pouvoirs)
		_tir_tenu = TirTenu.new()
		_tir_tenu.name = "TirTenu"
		add_child(_tir_tenu)
	elif SortsTalents.actifs():
		sorts_talents = SortsTalents.new()
		sorts_talents.name = "SortsTalents"
		add_child(sorts_talents)
	if RegleDegats.active():
		RegleDegats.declarer_la_commande()
	if CombatsDynamiques.actifs():
		_touches = TouchesRetenues.new()
		_touches.name = "TouchesRetenues"
		add_child(_touches)
	if EsquiveParfaite.active():
		_esquive_parfaite = EsquiveParfaite.new()
		_esquive_parfaite.name = EsquiveParfaite.NOM
		add_child(_esquive_parfaite)
	if MiseAMort.active():
		_mise_a_mort = MiseAMort.new()
		_mise_a_mort.name = MiseAMort.NOM
		add_child(_mise_a_mort)
	if ManaDesSorts.actif():
		var mana := ManaDesSorts.new()
		mana.name = ManaDesSorts.NOM
		add_child(mana)
	if RegleDegats.zone_touche_1() > 0.0:
		get_node("/root/Debug").noter("combat", "attaque 1 en zone (test) : allumée, %.1f m" % RegleDegats.zone_touche_1())


func _preparer_animation() -> void:
	_lecteur = _joueur.get_node_or_null("AnimationPlayer")
	var chevalier := _joueur.get_node_or_null("Knight")
	if _lecteur == null or chevalier == null:
		return
	var clips: Array = []
	for capacite in Catalogue.lister_capacites():
		for fiche: Dictionary in [capacite, capacite.get("allumee", {})]:
			var clip: String = fiche.get("animation", "")
			if clip != "" and not clip in clips:
				clips.append(clip)
	for clip in Catalogue.clips_des_armes():
		if not clip in clips:
			clips.append(clip)
	AnimationsKayKit.charger(_lecteur, chevalier, "combat", clips, [])
	_lecteur.animation_finished.connect(_sur_animation_finie)
	# La garde se tient, le tourbillon tourne : leur clip est en boucle.
	for capacite in Catalogue.lister_capacites():
		var tenu: String = "combat/" + capacite.get("animation", "")
		if (capacite.get("effet", "") == "blocage" or capacite.get("geste_en_boucle", false)) and _lecteur.has_animation(tenu):
			_lecteur.get_animation(tenu).loop_mode = Animation.LOOP_LINEAR


# Ce que répond la façon de jouer en cours, [param sinon] si elle n'a rien à dire.
func _demander(quoi: StringName, arguments: Array, sinon: Variant) -> Variant:
	return facon.callv(quoi, arguments) if facon != null and facon.has_method(quoi) else sinon


## Lance la capacité rangée dans la case [param index] de la barre.
func lancer_case(index: int) -> bool:
	# En selle, c'est la monture qui attaque, quelle que soit la touche.
	var vol := _joueur.get_node_or_null("VolPlane")
	if vol != null and is_instance_valid(vol.monture):
		return vol.monture.attaquer()
	if _demander(&"toucher", [index], false):
		return true
	var barre := _barre()
	if index < 0 or index >= barre.size():
		return false
	var id: String = barre[index] if _mise_a_mort == null else _mise_a_mort.a_la_place_de(barre[index])
	if _tir_tenu != null and Catalogue.obtenir_capacite(id).get("tant_que_tenue", false):
		return _tir_tenu.presser(index, id)
	return lancer(id) if _touches == null else _touches.presser(id)


## Lance la capacité [param id]. Renvoie false, sans rien dépenser, si elle
## est refusée.
func lancer(id: String) -> bool:
	# Avec une arme à distance, la case [param id] tire ; la recharge reste celle
	# de la case : changer d'arme ne la remet pas à zéro.
	var joueur := get_node("/root/Joueur")
	var capacite: Dictionary = joueur.personnage.presser(joueur.capacite(id))
	if capacite.is_empty():
		return false
	if not est_vivant() or _en_mort():
		return _refuser(capacite, "mort")
	if longue_vue_en_main:
		joueur.tenir_la_longue_vue(false, "Tu attaques")  # l'arme est équipée : le coup part tout de suite
	if _vol_interdit(capacite):
		return _refuser(capacite, "longue-vue en main" if longue_vue_en_main \
			else "façon de jouer" if _demander(&"interdit", [capacite], false) else "vol")
	if Etourdissement.est_etourdi(_joueur) and not _part_meme_etourdi(id):
		return _refuser(capacite, "étourdi")
	if sorts_talents != null and sorts_talents.peut_revenir(id):
		if not sorts_talents.revenir():
			return false
		_annuler_incantation("dash", true)
		return true
	var frappes := _frappes()
	if frappes != null and not _est_allumee(id) and frappes.fait_sauter(id):
		return true
	if sorts_talents != null and sorts_talents.frappes.tourne():
		return _refuser(capacite, "tourbillon en cours")
	var retenu: String = sorts_talents.ultimes.retient(capacite) if sorts_talents != null else ""
	if retenu != "":
		_joueur.get_node("Ciblage").message(retenu)
		capacite_refusee.emit(capacite)
		return _refuser(capacite, retenu.to_lower())
	if pouvoirs != null:
		capacite = pouvoirs.adapter(capacite)
	capacite = _demander(&"presser", [capacite], capacite)
	if capacite.get("effet", "") == "blocage":
		return _lever_le_bouclier(capacite)
	var deplace: bool = capacite.get("effet", "") in DEPLACEMENTS
	# Rappuyer sur le sort qu'il prépare ne le recommence pas, sauf si sa touche vient de s'allumer.
	var deja: bool = incante() and _incantation["id"] == capacite["id"] and not capacite.has("fois")
	var urgent: bool = pouvoirs != null and not deja and (capacite.get("effet", "") in URGENTS or capacite.has("fois")) \
		or suit_un_tir_tenu() or _coupe_un_tir_tenu(id, capacite) \
		or sorts_talents != null and sorts_talents.urgent(capacite)
	if bouclier_leve() and not deplace and not permis_en_garde(id):  # on se déplace, on n'attaque pas
		if _coups_en_garde() and recharge_restante(id) <= _bouclier and pouvoirs.refus(capacite) == "":
			_apres_la_garde = id
		return _refuser(capacite, "bouclier levé")
	if urgent and en_action() and recharge_restante(id) == 0.0 and stats.mana_courante < capacite["cout_mana"]:
		mana_insuffisant.emit(capacite)  # la préparation en cours continue
		return _refuser(capacite, "mana")
	if incante() and (deplace or urgent) and recharge_restante(id) == 0.0:
		_annuler_incantation(id if urgent else "dash", true)  # l'esquive passe avant
	elif (CombatsDynamiques.rythme_vif(get_tree()) or met_a_mort()) and capacite.get("effet", "") == "dash" and (_occupe > 0.0 or _effet_dans >= 0.0) \
			and recharge_restante(id) == 0.0 and stats.mana_courante >= capacite["cout_mana"]:
		_couper_l_attaque()
	# La charge du chevalier coupe le coup simple : en martelant 1, un appui sur deux
	# serait perdu. Un autre coup, déjà payé, porte d'abord : le sort part juste après.
	if urgent and recharge_restante(id) == 0.0 and _effet_dans >= 0.0:
		if capacite["effet"] != "charge" or _en_cours.get("id", "") != "coup_simple":
			_appui_garde = id
			return true
		_appui_garde = ""  # un sort attendait la fin de ce coup : la charge prend sa place
	if en_action() and not urgent or recharge_restante(id) > 0.0:
		if recharge_restante(id) > 0.0:
			capacite_refusee.emit(capacite)
			return _refuser(capacite, "recharge", recharge_restante(id))
		return _refuser(capacite, "incantation en cours" if incante() else "geste en cours")
	var empeche: String = pouvoirs.refus(capacite) if pouvoirs != null \
		else sorts_talents.refus(capacite) if sorts_talents != null else ""
	if empeche == "":
		empeche = _demander(&"refus", [capacite], "")
	if empeche != "":
		_joueur.get_node("Ciblage").message(empeche)
		capacite_refusee.emit(capacite)
		return _refuser(capacite, empeche.to_lower())
	var designee := _cible_du_clic()
	if capacite.get("cible_obligatoire", false):
		if designee == null:
			return _refuser(capacite, "pas de cible")
		if not _a_distance(capacite) and not _a_portee(designee, capacite.get("portee", 0.0),
				capacite.get("hauteur_max", HAUTEUR_MELEE)):
			_joueur.get_node("Ciblage").message("Trop loin")
			capacite_refusee.emit(capacite)
			return _refuser(capacite, "trop loin")
	# Retenue un instant (touches_retenues.gd), la touche vise peut-être un autre ennemi.
	if capacite.get("acheve", false) and (_mise_a_mort == null or not _mise_a_mort.a_bout(designee)):
		return _refuser(capacite, "pas à bout")
	if designee != null and _a_distance(capacite) and capacite.get("visee", "") != "camera":
		var refus := _refus_de_visee(designee, capacite)
		if refus != "":
			_joueur.get_node("Ciblage").message(refus)
			capacite_refusee.emit(capacite)
			return _refuser(capacite, refus.to_lower())
	var requises := int(capacite.get("charges_requises", 0))  # 0 : pas de charge
	if _charges < requises:
		_joueur.get_node("Ciblage").message("Pas chargé : %d / %d" % [_charges, requises])
		capacite_refusee.emit(capacite)
		return _refuser(capacite, "pas chargé")
	if _esquive_parfaite != null:
		capacite = _esquive_parfaite.offrir(capacite)
	if capacite.get("incantation_s", 0.0) > 0.0 and not sans_recharge:
		if capacite.get("annulee_en_bougeant", false) and _touche_de_deplacement():
			return _refuser(capacite, "mouvement")
		if not ManaDesSorts.assez(capacite, stats.mana_courante):
			mana_insuffisant.emit(capacite)
			return _refuser(capacite, "mana")
		_viser(capacite, designee)
		if incantation_en_moins > 0.0:
			capacite = capacite.merged({"incantation_s":
				capacite["incantation_s"] * (1.0 - incantation_en_moins)}, true)
		_incantation = capacite
		_incante = 0.0
		_jouer(capacite.get("animation", ""), capacite["incantation_s"])
		_barre_incantation.montrer(0.0)
		return true
	if not _payer(capacite):
		mana_insuffisant.emit(capacite)
		return _refuser(capacite, "mana")
	Etourdissement.lever(_joueur)
	_viser(capacite, designee)
	# En vol, pas de roulade : vol_plane.gd garde sa pose et couche tout le corps.
	if not (capacite.get("effet", "") == "dash" and _en_vol_de_combat()):
		_jouer(capacite.get("animation", ""), 0.0, capacite.get("allure", 1.0))
	_partir(capacite, id)
	return true


# Retire son prix, ou rien et faux s'il manque de la mana.
func _payer(capacite: Dictionary) -> bool:
	return ManaDesSorts.assez(capacite, stats.mana_courante) and stats.consommer_mana(capacite["cout_mana"])


# Qui suit la flèche à mèche et la fait sauter : l'arbre de talents, ou les styles.
func _frappes() -> Node:
	if sorts_talents != null:
		return sorts_talents.frappes
	return pouvoirs.frappes if pouvoirs != null else null


# Une touche allumée tire toujours : la vieille flèche plantée saute seule, à la fin de sa mèche.
func _est_allumee(id: String) -> bool:
	return pouvoirs != null and pouvoirs.quatre_coups != null and pouvoirs.quatre_coups.est_allumee(id)


func _part_meme_etourdi(id: String) -> bool:
	return Catalogue.systeme_actif("touche_5_etourdi") and _barre().find(id) == CASE_DE_SURVIE \
		and Catalogue.obtenir_capacite(id).get("survie", false)


# Le joueur l'a demandé, il ne part pas : le journal de combat dit pourquoi.
func _refuser(capacite: Dictionary, pourquoi: String, reste := 0.0) -> bool:
	get_node("/root/Debug").noter_refus(capacite["id"], pourquoi, reste)
	# Comme la portée ou la cible : une ligne, qui se remplace au lieu de s'empiler. La
	# recharge n'en a pas : sa case le montre déjà.
	if pourquoi == "mana" and _joueur.has_node("Ciblage"):
		_joueur.get_node("Ciblage").message("Pas assez de mana")
	return false


# Le bouclier passe avant tout : il coupe l'attaque ou l'incantation en cours.
func _lever_le_bouclier(capacite: Dictionary) -> bool:
	# Il porte un objet dans cette main (lieux/porteur.gd) : la touche le lance.
	var porteur := _joueur.get_node_or_null("Porteur")
	if porteur != null and porteur.porte() != null:
		return porteur.sur_la_touche_du_bouclier(capacite["id"])
	if bouclier_leve():
		return _refuser(capacite, "bouclier levé")
	if recharge_restante(capacite["id"]) > 0.0:
		capacite_refusee.emit(capacite)
		return _refuser(capacite, "recharge", recharge_restante(capacite["id"]))
	if not _payer(capacite):
		mana_insuffisant.emit(capacite)
		return _refuser(capacite, "mana")
	# La boule de feu de la touche 1 finit de se préparer derrière lui.
	var preparee := _incantation if permis_en_garde(_incantation.get("id", "")) else {}
	if preparee.is_empty():
		_annuler_incantation("bouclier", true)
	_incantation = {}
	Etourdissement.lever(_joueur)
	# Avec les styles, le coup déjà payé (charges, mana) porte quand même, derrière lui.
	var coup_paye := _effet_dans if pouvoirs != null else -1.0
	var suspendu := _sort_suspendu
	var appui := _appui_garde if _coups_en_garde() else ""  # il suivra ce coup, ou la garde
	interrompre()
	_sort_suspendu = suspendu
	_incantation = preparee
	_appui_garde = appui
	_effet_dans = coup_paye
	_blocage = capacite
	parade_payee = false
	_bouclier = capacite["duree_blocage"]
	_montrer_bouclier(capacite)
	_jouer(capacite.get("animation", ""))
	_signaler_case(capacite["id"], _bouclier)
	capacite_lancee.emit(capacite)
	return true


# L'esquive coupe l'attaque en cours, sauf contre un boss (rythme_vif()) ; une mise à mort,
# toujours. Pas encore portée, elle est rendue : mana, recharge et tirs chargés.
func _couper_l_attaque() -> void:
	var portee := _effet_dans < 0.0
	if not portee:
		stats.restaurer_mana(int(_en_cours["cout_mana"]))
		_recharges[_case_en_cours] = 0.0
		_signaler_recharge(_case_en_cours)
		_charges = maxi(_charges, int(_en_cours.get("charges_requises", 0)))
	_effet_dans = -1.0
	_occupe = 0.0
	get_node("/root/Debug").noter("combat", "dash : coupe %s, %s" % [
		_en_cours.get("id", "?"), "déjà porté" if portee else "rendu"])


func bouclier_leve() -> bool:
	return _bouclier > 0.0


## Vrai si un coup qui se pare, arrivant maintenant, est paré : le bouclier levé, ou ce qui
## en tient lieu pour sa façon de jouer (Dispersion du Tisseombre). Paré, l'ennemi s'ouvre.
func pare() -> bool:
	return bouclier_leve() or bool(_demander(&"pare", [], false))


func _coups_en_garde() -> bool:
	return pouvoirs != null and Catalogue.systeme_actif(COUPS_EN_GARDE)


## Vrai si ce sort part même bouclier levé : le coup de la touche 1.
func permis_en_garde(id: String) -> bool:
	return id != "" and _coups_en_garde() and Styles.est_un_coup_de_base(id)


## Le sort que la garde retient, "" : aucun.
func retenu_par_la_garde() -> String:
	return _apres_la_garde


# Une touche allumée n'attend pas la fin du geste : lancer() la fait suivre le coup en cours.
func _lancer_apres_la_garde() -> void:
	if _apres_la_garde == "" or bouclier_leve() or en_action() and not _est_allumee(_apres_la_garde):
		return
	var id := _apres_la_garde
	_apres_la_garde = ""
	if id in _barre():
		lancer(id)


## Vrai quand rien ne l'atteint : la bulle du magicien, l'esquive de l'elfe, Dispersion.
func protege() -> bool:
	return pouvoirs != null and pouvoirs.protege() or sorts_talents != null and sorts_talents.protege() \
		or insaisissable()


## Vrai quand sa façon de jouer le met hors de prise : ni étourdi, ni repoussé (Dispersion).
func insaisissable() -> bool:
	return bool(_demander(&"insaisissable", [], false))


## Vrai quand rien ne le repousse ni ne l'étourdit (« Inébranlable », talents_epee.gd).
func inebranlable() -> bool:
	return sorts_talents != null and sorts_talents.epee.inebranlable()


## Vrai pendant le dash.
func en_dash() -> bool:
	return _dash_restant > 0.0


## Vrai si le bouclier arrête ce coup (étincelle et choc). Le seul contrôle.
func bloque_le_coup() -> bool:
	if not bouclier_leve():
		if sorts_talents != null and sorts_talents.arrete_le_coup():
			return true
		if pouvoirs == null or not pouvoirs.protege():
			return false
		if pouvoirs.en_esquive():  # le coup le traverse : ni choc ni étincelle
			return true
		# Dans le feu, la bulle arrête un coup à chaque image : une étincelle suffit.
		if Engine.get_physics_frames() - _derniere_etincelle < 10:
			return true
		_derniere_etincelle = Engine.get_physics_frames()
	var point := _joueur.global_position + HAUTEUR_TIR + _devant() * 0.5
	if EffetsHeros.actifs():
		EffetsHeros.jouer(_joueur.get_parent(), "parade", point + Vector3.UP * 0.3,  # sur le bouclier
			_devant(), _joueur.global_position.y)
	else:
		Effets.etincelle(_joueur.get_parent(), point)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("blocage", point)
	get_node("/root/Debug").noter_parade()
	if bouclier_leve():
		coup_pare.emit(_blocage.get("id", ""))
	if sorts_talents != null and bouclier_leve():
		sorts_talents.communs.a_pare()
	if sorts_talents != null:
		sorts_talents.sicaire.coup_pare(_blocage if bouclier_leve() else {})
	return true


## Ce qui passe d'un coup que bloque_le_coup() vient d'arrêter : rien derrière un
## bouclier, une part (0,5) quand on pare avec une arme à deux mains.
func part_subie() -> float:
	return _blocage.get("part_subie", 0.0) if bouclier_leve() else 0.0


## Le plus qu'une parade avec l'arme puisse coûter, en points de vie : sinon les gros
## coups des boss, bien annoncés, tueraient en deux minutes un joueur sans faute.
func _plafond_de_parade() -> int:
	return maxi(ceili(stats.pv_max * float(_blocage.get("plafond_subi", 100.0)) / 100.0), 1)


func _tenir_le_bouclier(delta: float) -> void:
	_bouclier = maxf(_bouclier - delta, 0.0)
	if _bouclier <= 0.0:
		_baisser_le_bouclier()
		return
	_signaler_case(_blocage["id"], _bouclier)
	if en_action() and permis_en_garde((_incantation if incante() else _en_cours).get("id", "")):
		return  # son coup d'abord
	# player.gd relance sa marche dès qu'on bouge : la garde reprend la main.
	if _lecteur != null and _lecteur.current_animation != "combat/" + _blocage.get("animation", ""):
		_jouer(_blocage.get("animation", ""))


func _baisser_le_bouclier() -> void:
	_bouclier = 0.0
	if is_instance_valid(_bouclier_montre):
		_bouclier_montre.free()
	if is_instance_valid(_bouclier_au_dos):
		_bouclier_au_dos.show()
	# Avec les styles, la parade et le lever de bouclier n'ont qu'une recharge à eux deux.
	for id: String in ([_blocage["id"]] if pouvoirs == null else Styles.meme_recharge(_blocage["id"])):
		_recharges[id] = 0.0 if sans_recharge else _blocage["delai_recharge"]
		_signaler_recharge(id)
	_joueur.reprendre_animation()


# Sans bouclier équipé (perdu à la mort), un bouclier simple le temps de la garde.
# Avec les styles, celui qu'une arme à deux mains a mis dans le dos passe devant.
# Une parade n'a pas de « modele » : rien à montrer, l'arme suffit.
func _montrer_bouclier(capacite: Dictionary) -> void:
	if not capacite.has("modele"):
		return
	var equipe: String = get_node("/root/Joueur").personnage.equipement.obtenir("bouclier")
	var squelettes := _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return
	var modele: String = capacite["modele"]
	if equipe != "":
		_bouclier_au_dos = squelettes[0].get_node_or_null("Equipement_bouclier") as BoneAttachment3D
		if pouvoirs == null or _bouclier_au_dos == null or _bouclier_au_dos.bone_name != "chest":
			return
		_bouclier_au_dos.hide()
		modele = Catalogue.obtenir_objet(equipe)["modele"]
	_bouclier_montre = BoneAttachment3D.new()
	_bouclier_montre.name = "BouclierDeGarde"
	_bouclier_montre.bone_name = "handslot.l"
	squelettes[0].add_child(_bouclier_montre)
	_bouclier_montre.add_child((load(modele) as PackedScene).instantiate())


func _signaler_case(id: String, restant: float) -> void:
	var index := _barre().find(id)
	if index >= 0:
		recharge_change.emit(index, restant)


# Retient la cible de la capacité et tourne le chevalier vers elle.
func _viser(capacite: Dictionary, designee: Node3D) -> void:
	_regard = Vector3.ZERO
	_cible = null
	_cible_designee = false
	if capacite.get("visee", "devant") == "ennemi_proche":
		_cible_designee = designee != null \
			and (_a_distance(capacite) or _a_portee(designee, capacite.get("portee", 0.0),
				capacite.get("hauteur_max", HAUTEUR_MELEE)))
		_cible = designee if _cible_designee else _ennemi_le_plus_proche(capacite)
		if _cible != null and not _court_dos_a_sa_cible(capacite):
			_tourner_vers(_cible.global_position - _joueur.global_position)
	_cible_retenue = _cible != null


# La capacité part : recharge, puis effet après son délai.
func _partir(capacite: Dictionary, case := "") -> void:
	# Avec une arme à distance, la recharge reste celle de la case.
	var id: String = case if case != "" else capacite["id"]
	capacite = CombatsDynamiques.presser(capacite, get_tree())
	_case_en_cours = id
	if int(capacite.get("charges_requises", 0)) > 0:
		_charges = 0
	_recharges[id] = 0.0 if sans_recharge else capacite["delai_recharge"]
	if pouvoirs != null and pouvoirs.quatre_coups != null:
		pouvoirs.quatre_coups.noter_le_depart(id, capacite)
	_occupe = capacite.get("duree_action", 0.0)
	_en_cours = RegleDegats.touche_1(capacite) if _barre().find(id) == 0 else capacite
	_signaler_recharge(id)
	if pouvoirs != null:
		pouvoirs.noter_le_depart(capacite)
	capacite_lancee.emit(capacite)

	_effet_dans = capacite.get("delai_impact", 0.0)
	if _effet_dans <= 0.0:
		_appliquer_effet()


# Une touche (ou les deux boutons de la souris) demande à bouger ou à sauter.
# La vitesse ne compte pas : en vol de combat on dérive sans rien toucher.
func _touche_de_deplacement() -> bool:
	if incante_en_tournant:
		return false
	return _joueur.direction_demandee() != Vector3.ZERO \
		or Input.is_action_pressed("sauter") or Input.is_action_pressed("descendre")


func _incanter(delta: float) -> void:
	if Etourdissement.est_etourdi(_joueur) or _vol_interdit(_incantation) \
			or _incantation.get("annulee_en_bougeant", false) and _touche_de_deplacement():
		_annuler_incantation("étourdi" if Etourdissement.est_etourdi(_joueur) \
			else "vol" if _vol_interdit(_incantation) else "mouvement")
		return
	_incante += delta
	if _incante < _incantation["incantation_s"]:
		_barre_incantation.montrer(_incante / _incantation["incantation_s"])
		return
	var capacite := _incantation
	# La cible est revérifiée : morte ou trop loin, rien ne part ni ne coûte.
	# Dragon toujours ciblable en vol (carte d'essai) : la portée ne se juge qu'au
	# lancement, il s'éloigne plus vite qu'on n'incante.
	if _cible_retenue:
		if _cible == null or not _cible.est_vivant():
			_annuler_incantation("cible morte")
			return
		if not (_cible.has_method("suivi_en_vol") and _cible.suivi_en_vol()) \
				and _refus_de_visee(_cible, capacite) == "Trop loin":
			_joueur.get_node("Ciblage").message("Trop loin")
			capacite_refusee.emit(capacite)
			_annuler_incantation("trop loin")
			return
	if not _payer(capacite):
		mana_insuffisant.emit(capacite)
		_annuler_incantation("mana")
		return
	_incantation = {}
	_barre_incantation.montrer(-1.0)
	_partir(capacite)


# [param geste] : c'est un geste du joueur (bouclier, dash, esquive), qui peut n'être qu'une pause.
func _annuler_incantation(pourquoi: String, geste := false) -> void:
	if _incantation.is_empty():
		return
	if reprend_son_sort and geste:
		_sort_suspendu = {"capacite": _incantation, "incante": _incante, "cible": _cible,
			"retenue": _cible_retenue, "designee": _cible_designee}
	get_node("/root/Debug").noter_coupure(pourquoi)
	_demander(&"incantation_coupee", [_incantation, _cible, pourquoi], null)
	_incantation = {}
	_barre_incantation.montrer(-1.0)
	_joueur.reprendre_animation()


# Le bouclier est baissé, le dash fini : le sort suspendu continue.
func _reprendre_le_sort() -> void:
	var sort := _sort_suspendu
	_sort_suspendu = {}
	if not reprend_son_sort or sort["retenue"] and not is_instance_valid(sort["cible"]):
		return
	_incantation = sort["capacite"]
	_incante = sort["incante"]
	_cible = sort["cible"]
	_cible_retenue = sort["retenue"]
	_cible_designee = sort["designee"]
	_jouer(_incantation.get("animation", ""), _incantation["incantation_s"] - _incante)
	get_node("/root/Debug").noter("combat", "le sort suspendu reprend : %s, à %.1f s sur %.1f" % [
		_incantation["id"], _incante, _incantation["incantation_s"]])


## Vrai pendant la préparation d'un sort.
func incante() -> bool:
	return not _incantation.is_empty()


## Ce que vise le sort en préparation, même suspendu par un geste ; null sinon.
func cible_du_sort() -> Node3D:
	var cible: Variant = _cible if incante() else _sort_suspendu.get("cible")
	return cible if is_instance_valid(cible) else null


## Secondes avant que le sort en préparation parte ; 0 : il n'en prépare pas.
func reste_a_incanter() -> float:
	return float(_incantation.get("incantation_s", 0.0)) - _incante if incante() else 0.0


## Vrai pendant une préparation que la course n'annule pas (la boule de feu avec les styles).
func prepare_en_bougeant() -> bool:
	return _se_prepare_en_bougeant(_incantation)


func _se_prepare_en_bougeant(capacite: Dictionary) -> bool:
	return capacite.get("incantation_s", 0.0) > 0.0 and not capacite.get("annulee_en_bougeant", false)


# Il court en préparant et sa cible est derrière lui : il regarde où il va, et ne se
# retourne qu'en lançant. Sur le côté, il la vise, avec une marge pour ne pas hésiter.
func _court_dos_a_sa_cible(capacite := _incantation) -> bool:
	if not _se_prepare_en_bougeant(capacite) or not _joueur.en_deplacement or not is_instance_valid(_cible):
		_dos_a_la_cible = false
		return false
	var vers := _cible.global_position - _joueur.global_position
	var devant := Vector3(vers.x, 0.0, vers.z).normalized().dot(_devant())
	_dos_a_la_cible = devant < (0.0 if _dos_a_la_cible else -0.3)
	return _dos_a_la_cible


## Le sort en préparation : la capacité, et "part" de 0 à 1 ({} : aucun).
func incantation() -> Dictionary:
	if _incantation.is_empty():
		return {}
	return _incantation.merged({"part": clampf(_incante / _incantation["incantation_s"], 0.0, 1.0)})


## Vrai pendant le geste d'une attaque qui vise un ennemi : le chevalier le
## regarde, puis player.gd le ramène dans le cap du héros. Entre deux flèches d'un tir tenu
## aussi : il ne se retourne pas à chaque fois.
func vise_un_ennemi() -> bool:
	return regard_tenu != Vector3.ZERO \
		or (_occupe > 0.0 or incante() or _tir_tenu != null and _tir_tenu.en_cours()) and (is_instance_valid(_cible) or _regard != Vector3.ZERO) \
			and not _court_dos_a_sa_cible()


## Le héros regarde [param direction] le temps du geste en cours.
func regarder(direction: Vector3) -> void:
	_regard = direction
	_tourner_vers(direction)


## Secondes avant la fin de l'attaque en cours, pour l'esquive : une incantation et le bouclier
## ne la retiennent jamais.
func reste_de_l_attaque() -> float:
	return 0.0 if incante() else maxf(_occupe, _effet_dans)


## Secondes avant que le geste, l'incantation ou le bouclier en cours finisse, pour lancer
## ensuite [param id] : la garde ne retient pas le coup de la touche 1.
func reste_du_geste(id := "") -> float:
	var reste := maxf(maxf(_occupe, _effet_dans), 0.0 if permis_en_garde(id) else _bouclier)
	if incante():
		var apres := CombatsDynamiques.presser(_incantation, get_tree())
		reste = maxf(reste, _incantation["incantation_s"] - _incante
			+ maxf(apres.get("duree_action", 0.0), apres.get("delai_impact", 0.0)))
	return reste


func recharge_restante(id: String) -> float:
	return _recharges.get(id, 0.0)


## Ce sort attend maintenant [param secondes].
func changer_la_recharge(id: String, secondes: float) -> void:
	_recharges[id] = secondes
	_signaler_recharge(id)


## Les sorts en recharge qu'une potion rend : ni la protection de la touche 5, ni le
## coup ultime.
func sorts_a_rendre() -> Array:
	return _ceux_qui_attendent().filter(func(id: String) -> bool:
		var fiche := Catalogue.obtenir_capacite(id)
		return not fiche.get("survie", false) and not fiche.get("ultime", false))


func rendre_les_sorts() -> void:
	for id: String in sorts_a_rendre():
		_rendre(id)


## Tous, coup ultime et protection compris (commande d'essai). Renvoie ceux qui attendaient.
func rendre_tous_les_sorts() -> Array:
	var rendus := _ceux_qui_attendent()
	for id: String in rendus:
		_rendre(id)
	return rendus


func _ceux_qui_attendent() -> Array:
	return _recharges.keys().filter(func(id: String) -> bool: return _recharges[id] > 0.0 or _de_cote().get(id, 0.0) > 0.0)


func _rendre(id: String) -> void:
	_de_cote().erase(id)
	changer_la_recharge(id, 0.0)


# L'attente des touches allumées, qui reviendra quand elles s'éteindront.
func _de_cote() -> Dictionary:
	return pouvoirs.quatre_coups.de_cote() if pouvoirs != null and pouvoirs.quatre_coups != null else {}


## Ce qui se recharge, ou va le faire à la fin du geste en cours, mettra [param fois]
## autant de temps.
func etirer_les_recharges(fois: float) -> void:
	etirer_chaque_recharge(func(_id: String) -> float: return fois)
	var automatique := get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.etirer_l_attente(fois)


## La même chose, sort par sort : [param fois_de] reçoit son identifiant.
func etirer_chaque_recharge(fois_de: Callable) -> void:
	for id: String in _recharges:
		_recharges[id] *= fois_de.call(id)
		_signaler_recharge(id)
	var de_cote := _de_cote()
	for id: String in de_cote:
		de_cote[id] *= fois_de.call(id)
	for geste: Dictionary in [_blocage, _incantation]:
		if geste.has("delai_recharge"):
			geste["delai_recharge"] *= fois_de.call(geste["id"])


## Les secondes qui restent à chaque sort pas encore prêt. Une garde levée compte pour
## finie : sa recharge ne part qu'après.
func recharges_en_cours() -> Dictionary:
	var restes := _recharges.duplicate()
	restes.merge(_de_cote(), true)
	if bouclier_leve() and not sans_recharge:
		for id: String in Styles.meme_recharge(_blocage["id"]):
			restes[id] = _blocage["delai_recharge"]
	for id: String in _recharges:
		if restes[id] <= 0.0:
			restes.erase(id)
	return restes


## Reprend celles d'une partie quittée. Un fichier abîmé ne bloque aucun sort longtemps.
func reprendre_les_recharges(restes: Dictionary) -> void:
	for id: String in restes:
		if restes[id] > 0.0 and not Catalogue.obtenir_capacite(id).is_empty():
			_recharges[id] = minf(restes[id], ATTENTE_MAX_S)


## Rend un sort inutilisable [param duree] secondes : sa case se vide et le temps y
## défile, comme une recharge (le sceau du boss final).
func geler(id: String, duree: float) -> void:
	_recharges[id] = maxf(recharge_restante(id), duree)
	_signaler_recharge(id)


## Vrai pendant le dash, ou la volte du Sicaire.
func dashe() -> bool:
	return _dash_restant > 0.0 or sorts_talents != null and sorts_talents.sicaire.deplace()


## Le dash s'arrête là, sans toucher au bouclier ni au reste.
func arreter_le_dash() -> void:
	_dash_restant = 0.0
	if sorts_talents != null:
		sorts_talents.sicaire.arreter()


## Annule l'action en cours : effet pas encore parti et dash.
func interrompre() -> void:
	_annuler_incantation("étourdi" if Etourdissement.est_etourdi(_joueur) else "vol")
	_sort_suspendu = {}
	if bouclier_leve():
		_baisser_le_bouclier()
	_effet_dans = -1.0
	_occupe = 0.0
	_dash_restant = 0.0
	_appui_garde = ""
	_apres_la_garde = ""
	if pouvoirs != null:
		pouvoirs.finir_la_charge()
		pouvoirs.pique.arreter()
	if sorts_talents != null:
		sorts_talents.interrompre()


## Vrai pendant le bond de géant ou le piqué : il n'est pas perché, il va retomber.
func en_bond() -> bool:
	return pouvoirs != null and (pouvoirs.en_bond() or pouvoirs.pique.en_cours())


## Vrai pendant la mise à mort : ni pas ni saut, seule une esquive en sort (player.gd).
func met_a_mort() -> bool:
	return _mise_a_mort != null and _mise_a_mort.en_cours()


## Vrai quand il redescend doucement après un bond.
func plane() -> bool:
	return pouvoirs != null and pouvoirs.plane()


## Ce qui multiplie sa vitesse en ce moment (l'esquive, le tourbillon, la foule).
func facteur_vitesse() -> float:
	if sorts_talents != null:
		return sorts_talents.frappes.facteur_vitesse()
	return (pouvoirs.facteur_vitesse() if pouvoirs != null else 1.0) * allure_dans_la_foule


## Mort immédiate, quels que soient le niveau et l'armure. [param imparable] :
## le bouclier et la cuirasse du chevalier (encaisse.gd) n'y peuvent rien.
func tuer(imparable := false, attaque := "") -> void:
	get_node("/root/Debug").noter_coup_recu(stats.pv_courants)
	if _en_mort() or not imparable and pouvoirs != null and pouvoirs.en_charge():
		return
	if not imparable and bloque_le_coup():
		if part_subie() > 0.0:  # paré avec l'arme
			derniere_attaque = attaque
			stats.blesser(mini(ceili(stats.pv_courants * part_subie()), _plafond_de_parade()))
		return
	derniere_attaque = attaque
	if imparable and sorts_talents != null:
		sorts_talents.ceder()
	if not imparable and pouvoirs != null and pouvoirs.encaisse.encaisser():
		return
	stats.blesser(stats.pv_courants, imparable)


## Vrai tant que le geste de la dernière capacité n'est pas fini.
func en_action() -> bool:
	return _occupe > 0.0 or _effet_dans >= 0.0 or incante()


## Vrai pendant le geste d'un tir « tant_que_tenue » : il ne retient aucun autre sort. Dès
## que sa flèche est partie, le suivant peut partir.
func suit_un_tir_tenu() -> bool:
	return en_action() and not incante() and _en_cours.get("tant_que_tenue", false)


# Un tir « tant_que_tenue » qui se prépare (la boule de feu) ne retient pas non plus un autre
# sort : la touche gardée le recommence juste après.
func _coupe_un_tir_tenu(id: String, capacite: Dictionary) -> bool:
	return pouvoirs != null and _incantation.get("tant_que_tenue", false) and _incantation["id"] != id \
		and pouvoirs.refus(capacite) == ""


## Vrai si le héros peut lancer un objet : même en courant ou en incantant.
func mains_libres() -> bool:
	return est_vivant() and not _en_mort() and not bouclier_leve() and not _vol_interdit({}) \
		and not Etourdissement.est_etourdi(_joueur)


## Le geste du lancer, sauf si une attaque ou un sort a déjà le sien.
func geste_de_lancer(direction: Vector3, duree: float) -> void:
	if en_action():
		return
	_tourner_vers(direction)
	_jouer("Throw", duree)


# Vrai pendant la scène de la mort, et dans le vol ou la visée de MJ : plus rien ne
# touche le corps.
func _en_mort() -> bool:
	var retour := _joueur.get_node_or_null("RetourAuSpawn")
	return intouchable or retour != null and retour.en_cours()


# La carte s'ouvre encore (ouverture.gd) : le jeu se fige, le joueur ne peut rien parer.
func _pas_encore_ouvert() -> bool:
	var ouverture := get_tree().get_first_node_in_group(&"ouverture")
	if ouverture != null:
		ouverture.coups += 1
	return ouverture != null


# Pas d'attaque ni de sort pendant la montée et le vol plané ; en vol de combat
# et pendant la descente qui suit, tout marche sauf ce qui le déplace. Le dash, selon
# vol_plane.gd (système « vol_combat_vif »).
func _vol_interdit(capacite: Dictionary) -> bool:
	if longue_vue_en_main or _demander(&"interdit", [capacite], false):
		return true
	if capacite.get("effet", "") == "blocage":
		return false
	var vol := _joueur.get_node_or_null("VolPlane")
	if vol == null or not vol.actif():
		return false
	var effet: String = capacite.get("effet", "")
	return not vol.attaques_permises() \
		or effet in DEPLACEMENTS and not (effet == "dash" and vol.dash_permis())


func _en_vol_de_combat() -> bool:
	var vol := _joueur.get_node_or_null("VolPlane")
	return vol != null and vol.attaques_permises()


## Vers où part un dash : devant lui ; en vol, ou pour une esquive « vers_le_pas », la direction tenue.
func direction_du_dash() -> Vector3:
	var tenue: Vector3 = _joueur.direction_demandee() if _en_vol_de_combat() or _en_cours.get("vers_le_pas", false) else Vector3.ZERO
	return tenue if tenue != Vector3.ZERO else _devant()


## Vrai tant que le geste en cours est celui d'un dash.
func geste_du_dash() -> bool:
	return _occupe > 0.0 and _effet_dans < 0.0 and not incante() \
		and _en_cours.get("effet", "") == "dash"


## Vitesse horizontale que la capacité en cours impose au joueur pendant
## cette image (Vector3.ZERO : aucune). Appelée par player.gd.
func vitesse_imposee(delta: float) -> Vector3:
	if sorts_talents != null and sorts_talents.sicaire.deplace():
		return sorts_talents.sicaire.vitesse(delta)
	if _dash_restant <= 0.0:
		return Vector3.ZERO
	# La dernière image est raccourcie, pour parcourir exactement la distance.
	var part := minf(delta, _dash_restant) / delta
	_dash_restant -= delta
	if _dash_restant < 0.0001:
		_dash_restant = 0.0
	return _dash_vitesse * part


func _physics_process(delta: float) -> void:
	for id in _recharges.keys():
		if _recharges[id] > 0.0:
			var allure: float = pouvoirs.allure_de_recharge(id) if pouvoirs != null else 1.0
			_recharges[id] = maxf(_recharges[id] - delta * allure, 0.0)
			_signaler_recharge(id)
	_occupe = maxf(_occupe - delta, 0.0)
	if bouclier_leve():
		_tenir_le_bouclier(delta)
	_lancer_apres_la_garde()
	if not _sort_suspendu.is_empty() and not bouclier_leve() and not en_action():
		_reprendre_le_sort()
	if vise_un_ennemi():
		if regard_tenu != Vector3.ZERO:
			_tourner_vers(regard_tenu)
		elif is_instance_valid(_cible):
			_tourner_vers(_cible.global_position - _joueur.global_position)
		else:
			_tourner_vers(_regard)
	if incante():
		_incanter(delta)
		return
	if _effet_dans < 0.0:
		return
	_effet_dans -= delta
	if _effet_dans < 0.0:
		_appliquer_effet()
		_lancer_l_appui_garde()


# Plus dans la barre (tenue changée entre-temps), il ne part pas.
func _lancer_l_appui_garde() -> void:
	var id := _appui_garde
	_appui_garde = ""
	if id != "" and id in _barre():
		lancer(id)


func _appliquer_effet() -> void:
	_effet_dans = -1.0
	if not est_vivant():
		return
	capacite_appliquee.emit(_en_cours)
	match _en_cours.get("effet", ""):
		"frappe":
			# _cible était à portée au lancement : seule une vraie fuite l'en tire.
			if is_instance_valid(_cible) and _a_portee(_cible,
					_en_cours["portee"] + _en_cours.get("marge_impact", 0.0),
					_en_cours.get("hauteur_max", HAUTEUR_MELEE)):
				_frapper(_cible)
		"dash":
			var duree: float = _en_cours["duree"]
			_dash_restant = duree
			_dash_vitesse = direction_du_dash() * (float(_en_cours["distance"]) / duree)
		"projectile":
			var fleches := int(_en_cours.get("nombre", 1))
			for i in fleches:
				_tirer(deg_to_rad(float(_en_cours.get("ecart_degres", 0.0))) * (i - (fleches - 1) / 2.0))
			_jouer_son()
		"eclair":
			_foudroyer()
			_jouer_son()
		_:
			if _demander(&"appliquer", [_en_cours, _cible], false):
				return
			var qui := pouvoirs if pouvoirs != null else sorts_talents
			if qui == null or not qui.appliquer(_en_cours):
				push_warning("combat_joueur.gd : effet inconnu pour '%s'" % _en_cours.get("id", "?"))


func _frapper(cible: Node3D) -> void:
	var degats := _degats("degats")
	if sorts_talents != null:
		degats = sorts_talents.sicaire.force(_en_cours, cible, degats)
	var ecart := _joueur.global_position.distance_to(cible.global_position)
	var epee: Node = sorts_talents.epee if sorts_talents != null else null
	if epee != null:
		degats = epee.force(_en_cours.get("id", ""), cible, degats)
	get_node("/root/Debug").annoncer_coup(_en_cours.get("id", ""))
	if _en_cours.get("acheve", false):  # mise_a_mort.gd : il n'y survit pas
		degats = maxi(degats, cible.personnage.obtenir_pv())
	var donnes := CoupDonne.porter(cible, degats)
	if sorts_talents != null:
		sorts_talents.sicaire.apres_le_coup(_en_cours, cible)
	Controles.appliquer(cible, _en_cours, cible.global_position - _joueur.global_position)
	# L'outil de test (touche 1 en zone) remplace le balayage : jamais les deux.
	var autour := Projectile.autour(_joueur.get_parent(), cible, _en_cours[RegleDegats.TOUCHE_1], degats) \
		if _en_cours.has(RegleDegats.TOUCHE_1) else balayer(cible, _en_cours, degats)
	var touches: Array = [[cible, donnes, ecart]] + autour
	for t: Array in touches:
		coup_porte.emit(t[0], t[1])
	Projectile.journaliser(get_tree(), _en_cours.get("id", ""), cible, touches)
	if epee != null:
		epee.apres(_en_cours.get("id", ""), cible, degats)


## L'arme touche aussi les autres ennemis de sa zone (_dans_la_zone()), sans mur entre
## eux et le héros : la part « balayage » du coup donné à [param cible]. Des dégâts
## seulement, et le petit recul du marteau. Renvoie les touchés, pour le journal.
func balayer(cible: Node3D, coup: Dictionary, degats: int) -> Array:
	var part := roundi(degats * float(coup.get("balayage", 0.0)))
	if part <= 0:
		return []
	if coup.get("zone", "devant") == "onde" and EffetsHeros.actifs():  # la terre saute sous la cible
		EffetsHeros.jouer(_joueur.get_parent(), "choc_sol", cible.global_position, Vector3.UP, cible.global_position.y)
	var touches: Array = []
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if ennemi != cible and _attaquable(ennemi) and _en_vue(ennemi) and _dans_la_zone(ennemi, cible, coup):
			touches.append([ennemi, part, _joueur.global_position.distance_to(ennemi.global_position)])
	for touche in touches:
		touche[1] = CoupDonne.porter(touche[0], part)
		if coup.get("recul_voisins", false):
			Controles.appliquer(touche[0], {"recul": minf(coup.get("recul", 0.0), _petit_recul_max())},
				touche[0].global_position - cible.global_position)
	return touches


# Une onde se mesure autour de la cible, une ligne derrière elle, le reste devant soi.
func _dans_la_zone(ennemi: Node3D, cible: Node3D, coup: Dictionary) -> bool:
	var hauteur: float = coup.get("hauteur_max", HAUTEUR_MELEE)
	if coup.get("zone", "devant") == "onde":
		var ecart := ennemi.global_position - cible.global_position
		return absf(ecart.y) < hauteur and Vector2(ecart.x, ecart.z).length() - _epaisseur(ennemi) <= coup["zone_m"]
	if not _a_portee(ennemi, coup["portee"], hauteur):
		return false
	var vers := ennemi.global_position - _joueur.global_position
	var a_plat := Vector2(vers.x, vers.z)
	if coup.get("zone", "devant") != "ligne":
		return a_plat.dot(Vector2(_devant().x, _devant().z)) >= 0.0
	var visee := cible.global_position - _joueur.global_position
	var sens := Vector2(visee.x, visee.z).normalized()
	return a_plat.dot(sens) > 0.0 and absf(a_plat.cross(sens)) - _epaisseur(ennemi) <= coup["zone_m"]


# Au-delà, ce serait un contrôle, compté et arrêtant les coups.
func _petit_recul_max() -> float:
	return float(Catalogue.reglages_controles()["repousser"]["petit_recul_m"])


# [param ecart] : de combien ce tir s'écarte de la visée (radians), pour un éventail.
func _tirer(ecart := 0.0) -> void:
	var depart := _joueur.global_position + HAUTEUR_TIR
	var direction := _devant()
	if _en_vol_de_combat():
		direction = -get_viewport().get_camera_3d().global_basis.z
	var a_la_camera: bool = pouvoirs != null and _en_cours.get("visee", "") == "camera"
	if a_la_camera:
		var visee: Dictionary = pouvoirs.viseur.viser(_en_cours)
		direction = visee["direction"]
		_cible = visee["cible"]
		_cible_designee = _cible != null
		regarder(direction)
	elif is_instance_valid(_cible) and _cible.est_vivant():
		_tourner_vers(_cible.global_position - _joueur.global_position)
		depart = _oeil(_cible.global_position)  # penché par-dessus le créneau, s'il y en a un
		direction = (_cible.global_position + HAUTEUR_TIR - depart).normalized()
	# Éventail « serré » : elles partent côte à côte et se rejoignent sur lui.
	var serre: bool = sorts_talents != null and sorts_talents.arc.serre(_en_cours, _cible)
	if serre:
		depart += Vector3.UP.cross(direction).normalized() * ecart * sorts_talents.arc.COTE
		direction = (_cible.global_position + HAUTEUR_TIR - depart).normalized()
		ecart = 0.0
	var projectile: Projectile = FlecheExplosive.new() if _en_cours.has("meche_s") else Projectile.new()
	projectile.direction = direction.rotated(Vector3.UP, ecart)
	projectile.son = _en_cours.get("son", _en_cours.get("id", ""))
	# Un tir (angle_visee) suit aussi l'ennemi qu'il a visé de lui-même.
	if serre or (_cible_designee or _en_cours.has("angle_visee")) and _en_cours.get("guide", false) and (sorts_talents == null or absf(ecart) < ECART_GUIDE) \
			and is_instance_valid(_cible):
		projectile.cible = _cible
		# Assez long pour rattraper, à la limite de portée, une cible qui fuit.
		projectile.distance_guidee = maxf(_joueur.get_node("Ciblage").reglages["distance_vol_guide"],
			_en_cours["portee"] * 3.0)
	projectile.acharnement = _en_cours.get("acharnement", 0.0)
	if _en_cours.get("charge", false):
		projectile.touche_ennemi.connect(func() -> void: _charges += 1, CONNECT_ONE_SHOT)
	var quatre_coups: Node = pouvoirs.quatre_coups if pouvoirs != null else null
	if quatre_coups != null:  # une boule qui ne blesse que par son explosion compte aussi
		var serie: int = quatre_coups.serie()
		var tir := _en_cours
		projectile.coup_porte.connect(func(_touche: Node3D, _degats: int) -> void: quatre_coups.compter(tir, serie), CONNECT_ONE_SHOT)
	if _en_cours.has("rapproche"):
		projectile.touche_ennemi.connect(avancer_la_recharge.bind(_en_cours["rapproche"], _en_cours["rapproche_s"]), CONNECT_ONE_SHOT)
	if pouvoirs != null:
		projectile.traverse = _en_cours.get("traverse", 0.0)
		projectile.atteignables = pouvoirs.ennemis_atteignables
	projectile.touches_max = _en_cours.get("touches_max", 0)
	projectile.vitesse = _en_cours["vitesse_projectile"]
	projectile.portee = _en_cours["portee"] if _cible_designee else _portee_auto(_en_cours)
	if a_la_camera and not _cible_designee:
		projectile.portee = _en_cours["portee"] + 1.0  # jusqu'au sol, où le rond l'annonce
	elif is_instance_valid(_cible):
		projectile.portee += _epaisseur(_cible)
	projectile.degats = _degats("degats")
	projectile.fiche = _en_cours
	projectile.chemin_modele = _en_cours.get("modele", "")
	projectile.chemin_effet = _en_cours.get("effet_visuel", "")
	projectile.rayon_explosion = _en_cours.get("rayon_explosion", 0.0)
	if projectile.rayon_explosion > 0.0:
		projectile.degats_explosion = _degats("degats_explosion")
	projectile.rayon_autour = _en_cours.get(RegleDegats.TOUCHE_1, 0.0)
	projectile.contre = _contre()
	projectile.tireur = _joueur.get_rid()
	projectile.sort = _en_cours.get("id", "")
	projectile.coup_porte.connect(coup_porte.emit)
	if projectile is FlecheExplosive:
		projectile.meche = _en_cours["meche_s"]
		projectile.recul = _en_cours.get("recul", 0.0)
		projectile.met_a_terre = _en_cours.get("met_a_terre", false) and Controles.MiseATerre.actif()
		if _frappes() != null:
			_frappes().suivre(projectile)
	if sorts_talents != null:
		sorts_talents.arc.armer(projectile, _en_cours)
		sorts_talents.communs.armer(projectile, _en_cours)
		sorts_talents.magie.armer(projectile, _en_cours)
	projectile.add_to_group("projectiles_joueur")
	if pouvoirs != null and pouvoirs.compter_un_tir(_en_cours):
		pouvoirs.dorer(projectile)
	# Position fixée avant l'ajout : le parent est à l'origine de la scène.
	projectile.position = depart
	_joueur.get_parent().add_child(projectile)


# Dégâts immédiats sur l'ennemi visé, s'il est encore à portée et en vue.
# Sinon l'éclair part devant, jusqu'au premier mur.
func _foudroyer() -> void:
	var monde: Node3D = _joueur.get_parent()
	var depart := _joueur.global_position + HAUTEUR_TIR
	var portee: float = _en_cours["portee"]
	var direction := _devant()
	if _en_vol_de_combat():
		direction = -get_viewport().get_camera_3d().global_basis.z
	var arrivee := depart + direction * portee
	var touche: Node3D = null
	# Une cible désignée était à portée au lancer : la foudre la suit, seul un
	# mur l'en protège.
	if is_instance_valid(_cible) and _cible.est_vivant() \
			and (_peut_viser(_cible, _en_cours) or _cible_designee and _en_vue(_cible)):
		touche = _cible
		depart = _oeil(touche.global_position)
		arrivee = touche.global_position + HAUTEUR_TIR
	else:
		var mur := Explosion.obstacle(monde, depart, arrivee)
		if not mur.is_empty():
			arrivee = mur.position
	Effets.eclair(monde, depart, arrivee, _en_cours.get("effet_visuel", ""), touche)
	var touches: Array = []
	if touche != null:
		var degats := Explosion.force_contre(touche, _degats("degats"), _contre())
		if sorts_talents != null:
			degats = sorts_talents.magie.force_de_la_foudre(touche, degats)
		var ecart := _joueur.global_position.distance_to(touche.global_position)
		get_node("/root/Debug").annoncer_coup(_en_cours.get("id", ""))
		touches.append([touche, CoupDonne.porter(touche, degats), ecart])
		Controles.appliquer(touche, _en_cours, touche.global_position - _joueur.global_position)
		touches += Projectile.autour(monde, touche, _en_cours.get(RegleDegats.TOUCHE_1, 0.0), degats)
		if sorts_talents != null:
			sorts_talents.magie.apres_la_foudre.call_deferred(touche, degats)
	for t: Array in touches:
		coup_porte.emit(t[0], t[1])
	Projectile.journaliser(get_tree(), _en_cours.get("id", ""), _cible, touches)


# Ce que son set fait de plus à certains ennemis, en ce moment.
func _contre() -> Dictionary:
	return Styles.contre(get_node("/root/Joueur")) if pouvoirs != null else {}


# Dégâts de la capacité en cours au niveau du héros, arme comprise.
func _degats(champ: String) -> int:
	return roundi(_degats_sans_facon(champ) * float(_demander(&"facteur", [_en_cours.get("id", "")], 1.0)))


func _degats_sans_facon(champ: String) -> int:
	var heros: Personnage = get_node("/root/Joueur").personnage
	if pouvoirs != null:
		return roundi(pouvoirs.degats(int(_en_cours[champ]), _en_cours) * heros.effets.facteur("degats"))
	if _en_cours.get("id", "") == "auto_attaque":  # la flèche du tir automatique
		return CombatsDynamiques.part(get_node("/root/Joueur").attaque_automatique(), _en_cours.get("part_du_coup", 1.0))
	var force := CombatsDynamiques.part(get_node("/root/Joueur").degats_du_sort(int(_en_cours[champ]), _en_cours, bonus_degats),
		_en_cours.get("part_du_coup", 1.0))
	return sorts_talents.magie.force(_en_cours, force) if sorts_talents != null else force


# Évènement sonore du sort, au moment où il part. Avec la table de sons complète
# (signal "capacite_lancee"), c'est elle qui le joue : rien à faire ici.
func _jouer_son() -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null and _en_cours.get("type", "") == "magique" \
			and not has_signal("capacite_lancee"):
		sons.jouer(_en_cours["id"], _joueur.global_position)


# À 0 PV, l'action en cours est annulée et les ennemis lâchent le joueur : il
# revient au spawn dans la même image (retour_au_spawn.gd), ils ne le verraient
# donc jamais mort et le poursuivraient jusque-là.
func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_annuler_incantation("mort")
	_sort_suspendu = {}
	if bouclier_leve():
		_baisser_le_bouclier()
	_effet_dans = -1.0
	_occupe = 0.0
	_dash_restant = 0.0
	_appui_garde = ""
	_apres_la_garde = ""
	_cible = null
	if pouvoirs != null:
		pouvoirs.tout_arreter()
	if sorts_talents != null:
		sorts_talents.tout_arreter()
	_demander(&"tout_arreter", [], null)
	get_tree().call_group("projectiles_joueur", "queue_free")
	get_tree().call_group("projectiles_ennemis", "queue_free")
	get_tree().call_group("ennemis", "oublier_joueur")


## [param imparable] : le bouclier n'y peut rien. [param attaque] : son nom, pour la
## ligne de fin d'un combat contre Cethiel.
func recevoir_degats(montant: int, imparable := false, attaque := "") -> void:
	get_node("/root/Debug").noter_coup_recu(montant)
	if _en_mort() or _pas_encore_ouvert():
		return
	var plafond := -1
	if montant > 0 and not imparable and bloque_le_coup():
		plafond = _plafond_de_parade()
		if part_subie() <= 0.0:
			return
		montant = maxi(roundi(montant * part_subie()), 1)
	if montant > 0:
		derniere_attaque = attaque
		montant = ceili(montant * float(_demander(&"part_recue", [], 1.0)))
		var joueur := get_node("/root/Joueur")
		var passe: float = (1.0 - reduction_armure()) * (1.0 - protection) \
			* joueur.personnage.effets.facteur("degats_recus")
		if pouvoirs != null:
			passe *= pouvoirs.part_recue()
		if sorts_talents != null:
			passe *= sorts_talents.part_du_moment()
		montant = maxi(roundi(joueur.talents.valeur("degats_recus", montant * passe)), 1)
		if plafond > 0:
			montant = mini(montant, plafond)
	stats.blesser(montant)


## Retire [param part] de la vie maximale, sans compter l'armure (la Brute). Bouclier,
## parade, bulle et esquive l'arrêtent ; la charge et le Géant l'affaiblissent.
func recevoir_part_de_vie(part: float, attaque := "") -> void:
	var vie: int = get_node("/root/Joueur").personnage.obtenir_pv_max()
	get_node("/root/Debug").noter_coup_recu(roundi(vie * part))
	if _en_mort() or _pas_encore_ouvert() or bloque_le_coup():
		return
	part *= float(_demander(&"part_recue", [], 1.0))
	derniere_attaque = attaque
	if pouvoirs != null:
		part *= pouvoirs.part_du_moment()
	if sorts_talents != null:
		part *= sorts_talents.part_du_moment()
	stats.blesser(roundi(vie * part))


## Part des dégâts arrêtée par ce qui est porté (calcul : personnage.gd).
func reduction_armure() -> float:
	return get_node("/root/Joueur").personnage.reduction_armure()


func est_vivant() -> bool:
	return stats != null and not stats.est_mort() and not ignore_des_ennemis


func _barre() -> Array:
	# Par son chemin : voir stats_vitales_joueur.gd.
	return get_node("/root/Joueur").personnage.sorts.obtenir_barre()


## Enlève [param secondes] d'attente à un sort qui recharge. Déjà prêt : rien.
func avancer_la_recharge(id: String, secondes: float) -> void:
	if recharge_restante(id) <= 0.0:
		return
	_recharges[id] = maxf(_recharges[id] - secondes, 0.0)
	_signaler_recharge(id)
	recharge_avancee.emit(_barre().find(id))


func _signaler_recharge(id: String) -> void:
	var index := _barre().find(id)
	if index >= 0:
		recharge_change.emit(index, _recharges[id])


## Direction horizontale du héros : son cap, pas l'ennemi qu'il regarde.
func _devant() -> Vector3:
	return _joueur.devant()


func _tourner_vers(direction: Vector3) -> void:
	var chevalier := _joueur.get_node_or_null("Knight") as Node3D
	if chevalier != null:
		chevalier.rotation.y = atan2(direction.x, direction.z)


func _distance(ennemi: Node3D) -> float:
	var vers := ennemi.global_position - _joueur.global_position
	return Vector2(vers.x, vers.z).length() - _epaisseur(ennemi)


# Un gros corps se touche depuis son bord, pas depuis son axe.
func _epaisseur(ennemi: Node3D) -> float:
	if not ennemi.has_method("distance_bord"):
		return 0.0
	return Vector2(ennemi.global_position.x - _joueur.global_position.x,
		ennemi.global_position.z - _joueur.global_position.z).length() \
		- ennemi.distance_bord(_joueur.global_position)


func _portee_auto(capacite: Dictionary) -> float:
	return capacite.get("portee_auto", capacite.get("portee", 0.0))


func _a_portee(ennemi: Node3D, portee: float, hauteur := HAUTEUR_MELEE) -> bool:
	# En vol, l'épée se mesure dans les trois dimensions.
	if _en_vol_de_combat() or porte:
		return _joueur.global_position.distance_to(ennemi.global_position) \
			- _epaisseur(ennemi) <= portee + allonge
	return _distance(ennemi) <= portee \
		and absf(ennemi.global_position.y - _joueur.global_position.y) < hauteur


func _cible_du_clic() -> Node3D:
	var ciblage := _joueur.get_node_or_null("Ciblage")
	return ciblage.cible_actuelle() if ciblage != null else null


func _a_distance(capacite: Dictionary) -> bool:
	return capacite.get("effet", "") in ["projectile", "eclair"] or capacite.get("a_distance", false)


func _refus_de_visee(ennemi: Node3D, capacite: Dictionary) -> String:
	# Au millimètre près : la limite de portée reste à portée.
	if _trop_loin(ennemi, _joueur.global_position, capacite.get("portee", 0.0) + 0.01):
		return "Trop loin"
	if _en_vue(ennemi):
		return ""
	_noter_ce_qui_bouche(ennemi)
	return "Pas de vue"


# Chaque « Pas de vue » dit au journal ce qui bouche, et où.
func _noter_ce_qui_bouche(ennemi: Node3D) -> void:
	var debug := get_node("/root/Debug")
	var depart := _oeil(ennemi.global_position)
	var bouche := Explosion.obstacle(_joueur.get_parent(), depart, ennemi.global_position + HAUTEUR_TIR, ennemi)
	var quoi := "rien"
	if not bouche.is_empty():
		var corps: Object = bouche["collider"]
		var forme: Node = corps.shape_owner_get_owner(corps.shape_find_owner(bouche["shape"])) if corps is CollisionObject3D else null
		quoi = "%s (%s) en (%.1f, %.1f, %.1f)" % [corps.get("name"), forme.name if forme != null else "?", bouche["position"].x, bouche["position"].y, bouche["position"].z]
	debug.noter("combat", "pas de vue sur %s depuis (%.1f, %.1f, %.1f) : %s bouche" % [debug.id_de(ennemi), depart.x, depart.y, depart.z, quoi])


# Pour un sort à distance, depuis les pieds du tireur. Pour le dragon toujours
# ciblable, la portée du sort est la distance réelle jusqu'au bord du corps.
func _trop_loin(ennemi: Node3D, depuis: Vector3, portee: float) -> bool:
	if ennemi.get("toujours_ciblable") == true:
		return ennemi.distance_reelle(depuis) > portee
	return ennemi.global_position.distance_to(depuis) - _epaisseur(ennemi) > portee


func _en_vue(ennemi: Node3D) -> bool:
	return Explosion.voit(_joueur.get_parent(), _oeil(ennemi.global_position),
		ennemi.global_position + HAUTEUR_TIR, ennemi)


## D'où le héros regarde vers [param vers] : à hauteur de tir, ou penché par-dessus le
## créneau qu'il a juste devant lui, à la ceinture (Calques.CRENEAUX).
func _oeil(vers: Vector3) -> Vector3:
	var tir := _joueur.global_position + HAUTEUR_TIR
	var plat := Vector3(vers.x - tir.x, 0.0, vers.z - tir.z)
	if plat.length() < 0.01 or not _joueur.is_inside_tree():
		return tir
	plat = plat.normalized()
	var ceinture := _joueur.global_position + Vector3.UP * 0.6
	var requete := PhysicsRayQueryParameters3D.create(ceinture, ceinture + plat * PENCHE_M, Calques.CRENEAUX)
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(requete)
	if touche.is_empty():
		return tir
	# Dans une meurtrière, il avance dans l'axe de la fente, pas vers la cible : de biais, son œil serait dans la pierre.
	var forme: Object = touche["collider"].shape_owner_get_owner(touche["collider"].shape_find_owner(touche["shape"])) \
		if touche["collider"] is CollisionObject3D else null
	if forme is Node and (String(forme.name).begins_with("CollisionMeurtriere") or forme.has_meta("meurtriere")):
		var axe := -Vector3(touche["normal"].x, 0.0, touche["normal"].z)
		if axe.length() > 0.5:
			plat = axe.normalized()
	return _joueur.global_position + Vector3.UP * HAUTEUR_OEIL + plat * PENCHE_M


# Un sort à distance monte et descend, mais ne traverse pas le décor ; la mêlée,
# elle, reste limitée en hauteur.
func _peut_viser(ennemi: Node3D, capacite: Dictionary, automatique := false) -> bool:
	var portee: float = _portee_auto(capacite) if automatique else capacite.get("portee", 0.0)
	if not _a_distance(capacite):
		return _a_portee(ennemi, portee, capacite.get("hauteur_max", HAUTEUR_MELEE))
	var depart := _joueur.global_position + HAUTEUR_TIR
	var but := ennemi.global_position + HAUTEUR_TIR
	if capacite.has("angle_visee"):  # seulement devant le joueur
		var vers := Vector3(but.x - depart.x, 0.0, but.z - depart.z).normalized()
		if vers.dot(_devant()) < cos(deg_to_rad(capacite["angle_visee"])):
			return false
	return not _trop_loin(ennemi, depart - HAUTEUR_TIR, portee + 0.01) and _en_vue(ennemi)


# Une créature neutre ne s'attaque pas toute seule : il faut la désigner.
func _attaquable(ennemi: Node3D) -> bool:
	if ennemi.has_method("est_neutre") and ennemi.est_neutre() \
			or ennemi.has_method("hors_d_atteinte") and ennemi.hors_d_atteinte():
		return false
	return ennemi.est_vivant() and not Coulisses.y_est(ennemi) and not (ennemi.has_method("refuser") and ennemi.epargne != "")


func _ennemi_le_plus_proche(capacite: Dictionary) -> Node3D:
	var meilleur: Node3D = null
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if _attaquable(ennemi) and _peut_viser(ennemi, capacite, true):
			if meilleur == null or _distance(ennemi) < _distance(meilleur):
				meilleur = ennemi
	return meilleur


# [param duree] : le geste est étiré ou pressé pour durer ce temps (0 : à l'allure
# [param allure], 1 : tel quel).
func _jouer(clip: String, duree := 0.0, allure := 1.0) -> void:
	var nom := "combat/" + clip
	if _lecteur == null or not _lecteur.has_animation(nom):
		return
	_lecteur.stop()
	if duree > 0.0:
		allure = _lecteur.get_animation(nom).length / duree
	_lecteur.play(nom, -1, allure)
	geste_joue.emit(clip, duree)


# player.gd ne relance une animation que quand son état change : après le
# geste, on lui demande de rejouer celle de son état.
func _sur_animation_finie(nom: StringName) -> void:
	if String(nom).begins_with("combat/"):
		_joueur.reprendre_animation()
