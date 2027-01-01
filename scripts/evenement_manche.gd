extends Node3D
## Évènement de manche : à certaines manches (du départ à la mort), la carte
## déroule des étapes décrites dans les données. Poser le nœud dans une carte,
## puis lui donner le ciel, le soleil et ses acteurs (nom -> décor déjà posé).
## Un acteur absent est simplement sauté.
##
## Étapes : "quand" (rien, "pres_du_lac_m" ou "morts"), "protege" (le joueur ne
## peut pas mourir), "actions". Une étape finie est retenue : en reprenant la
## partie, ses effets durables sont rejoués d'un coup.
##
## Avec l'horloge du monde (carte d'essai), les dragons ne dépendent d'aucune vague : ils
## viennent à leur heure, et la mémoire de l'évènement est dans la partie. Loin du lac, les
## îles montent sans le héros ; la scène du sorcier, elle, l'attend. S'il ne vient jamais, le
## dragon volant ouvre un mur du château et repart. Les vagues lancées à la main (/vague 10)
## marchent comme avant.

const VICTOIRE := "victoire"  # dans memoire.acquis, à côté des îles
const Monde := preload("res://scripts/monde/monde.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Assaut := preload("res://scripts/assaut.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const EXTINCTION_S := 0.3  # la voix se tait à la mort
const Memoire := preload("res://scripts/memoire_evenement.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const DRAGONS := "dragons"  # son nom dans horloge_du_monde.json
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const CielSombre := preload("res://scripts/ciel_sombre.gd")
const Emergence := preload("res://scripts/emergence.gd")
const Portail := preload("res://scripts/portail_foudre.gd")
const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const MiseEnScene := preload("res://scripts/mise_en_scene.gd")
const Barriere := preload("res://scripts/barriere_foudre.gd")
const Calques := preload("res://scripts/calques.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Kill := preload("res://scripts/commande_kill.gd")
const HATE := 0.05  # /kill pendant une scène : elle va vingt fois plus vite, jusqu'au bout
const Vagues := preload("res://scripts/vagues.gd")
const PrechauffageEvenement := preload("res://scripts/prechauffage_evenement.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")
const PasserLaScene := preload("res://scripts/passer_la_scene.gd")
const PROTECTION_MAX_S := 60.0
const CHEMIN_DONNEES := "res://scripts/bdd/data/evenements_manche.json"
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

signal etape_finie(numero: int)

@export var identifiant := "manche_10"
@export var environnement: NodePath
@export var soleil: NodePath
@export var acteurs: Dictionary = {}

## Manche imposée au lancement (--manche=N, pour essayer) ; 0 : aucune.
static var manche_imposee := 0

var memoire: Memoire
## Laissé vide : à côté de la sauvegarde de la carte, ou rien sans sauvegarde.
var fichier_memoire := ""
## Multiplie toutes les durées (les tests le mettent presque à zéro).
var allure := 1.0

var _fiche := {}
var _lac := {}
var _ciel: CielSombre
var _emergences := {}
var _portail: Portail
var _sorcier: Sorcier
var _tour := 0  # change à chaque manche : une suite d'actions périmée s'arrête
var _en_cours := false
var _scene_jouee := ""  # le nom de la scène, tant que _en_cours
var _barriere: Barriere
var _attaques_suspendues := false
var _sans_compter := false
var _mise := MiseEnScene.new()
var _scene: Dictionary = {}
var journal: Array[String] = []
var _en_place := false
## Force la reprise d'une partie quittée, quel que soit le réglage des données.
var reprise_imposee := false
var _poses := {}       # nom : [fichier de scène, pose de départ, parent, nom du nœud]
var _servis := {}      # acteurs entrés en scène depuis leur dernière remise à neuf
var _attente_lac := 0.0        # temps passé près du lac sans que la scène parte
var _montee_en_cours := false   # les îles sortent encore de l'eau
var _barriere_attendue := false # la barrière se pose quand elles sont là
var _incante := false
var _victoire := false # gagné au moins une fois dans cette partie
var _joueur_mort := false  # jusqu'à la remise à neuf qui suit
var _vie_reprise := false  # le dragon volant a retrouvé sa vie de la manche
var _vol_refuse := false   # le dernier vol est parti sans que le boss soit vaincu
var _prechauffage: PrechauffageEvenement
var _horloge: Node          # null : la manche vient des vagues
var _trop_tot_vu := true    # _renvoyer_les_trop_tot(), une fois par ouverture : _brancher_declencheur()
var _a_son_heure := false   # cette manche-ci est venue de l'horloge
var _vie_du_boss := -1.0    # part de vie à lui rendre : partie quittée en plein combat
var _vie_notee_dans := 0.0
var _iles_rendues := false  # les gardiens battus avant de quitter le sont de nouveau
var _combat := {}      # le combat en cours contre le boss : {"nom", "niveau", "duree", "contact"}
var _baisses := []  # [bus, effet] posés pendant la voix
var _voix := []     # lecteurs de la voix en cours
var _voix_tweens: Array[Tween] = []  # la coupe et les baisses à venir
var _retenu := ""      # l'acteur que la scène fera entrer à son repère (_retenir_pour_la_scene)
var _entre_a := -1.0   # l'horloge de la scène quand il est entré
var _retenu_s := 0.0   # depuis combien de temps il attend la scène


func _ready() -> void:
	if Assaut.actif():  # vagues de Luthien : quitter en plein combat ne sauve de rien
		reprise_imposee = true
	add_to_group("evenement_manche")
	PasserLaScene.proposer(self)
	var table = Monde.donnees(CHEMIN_DONNEES)
	if not (table is Dictionary and table.get("evenements") is Dictionary \
			and table["evenements"].get(identifiant) is Dictionary):
		push_warning("evenement_manche.gd : « %s » absent des données" % identifiant)
		set_process(false)
		return
	_fiche = table["evenements"][identifiant]
	_lac = table.get("lac", {})
	_ciel = CielSombre.new()
	add_child(_ciel)
	_mise.allure = allure
	add_child(_mise)
	_brancher_ciel()
	_poser_repere()
	_brancher_morts()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--manche=") and manche_imposee == 0:
			manche_imposee = int(argument.get_slice("=", 1))
	# Sans reprise, rien n'est lu ni écrit : la carte s'ouvre vierge.
	memoire = Memoire.new(_chemin_memoire() if _reprise() else "")
	# Outil d'essai : revenir à la première manche rejoue tout depuis le début.
	if manche_imposee > 0 and manche_imposee <= int(_fiche.get("premiere_manche", 10)) \
			and memoire.manche != manche_imposee:
		memoire.acquis = {}
	var joueur := get_node_or_null("/root/Joueur")
	if joueur != null:
		joueur.personnage.pv_change.connect(_sur_pv)
	_brancher_declencheur.call_deferred()
	acteurs = acteurs.duplicate()
	for nom in acteurs:
		var acteur := _acteur(nom)
		if acteur != null and acteur.scene_file_path != "":
			_poses[nom] = [acteur.scene_file_path, acteur.transform, acteur.get_parent(), acteur.name]
	# Différé : les décors et le mécanisme des manches sont alors tous prêts.
	_premier_depart.call_deferred()


## La carte quittée ou rechargée en pleine scène : le joueur redevient mortel
## (la protection est dans les données du joueur, qui survivent à la carte).
func _exit_tree() -> void:
	_proteger(false)
	for baisse in _baisses:
		_retirer_l_effet(baisse[0], baisse[1])


# --- Le déclencheur : le seul endroit qui sait d'où vient le numéro -----------

## Le mécanisme des manches, s'il est dans la carte : groupe "vagues".
func _brancher_declencheur() -> void:
	var source := get_tree().get_first_node_in_group("vagues")
	_horloge = HorlogeDuMonde.de(self)
	if _horloge != null:
		_horloge.signes_commencent.connect(_sur_signes)
		_horloge.est_la.connect(_sur_heure)
		_horloge.pas.connect(_sur_pas)
		_horloge.fini.connect(_sur_horloge_finie)
		_trop_tot_vu = false
	if source != null and source.has_signal("vague_commencee"):
		source.connect("vague_commencee", _sur_vague_commencee)
	if source != null and source.has_signal("serie_arretee"):
		source.connect("serie_arretee", _sur_serie_arretee)
	if source != null and source.has_signal("vague_preparee"):
		source.connect("vague_preparee", _sur_vague_preparee)


func _venue_seule() -> bool:
	return get_tree().get_first_node_in_group("vagues").get("seule") == true


# Une vague venue seule ne change rien aux dragons.
func _sur_vague_commencee(numero: int) -> void:
	if _venue_seule():
		return
	commencer_un_essai()
	demarrer(numero)


func _sur_serie_arretee(_derniere: int) -> void:
	if _venue_seule():
		return
	# Différé : une mort arrête la série au beau milieu du coup porté, et
	# la remise à neuf retirerait celui qui est encore en train de le porter.
	(func() -> void:
		if not _reprendre_a_l_horloge():
			demarrer(0)).call_deferred()


## Pendant l'évènement, pas de troupe en plus.
func _sur_vague_preparee(numero: int, composition: Array) -> void:
	if _venue_seule():
		return
	if _est_manche(numero):
		composition.clear()
		_retenir(true)


# --- À leur heure (horloge_du_monde.gd) -----------------------------------------------

func _sur_signes(id: String, _rang: int) -> void:
	if id == DRAGONS:
		_noter("le ciel noircit")
		_ciel.assombrir(maxf(_horloge.dans(DRAGONS), 1.0))


func _sur_heure(id: String, rang: int) -> void:
	if id != DRAGONS:
		return
	_a_son_heure = true
	_vie_du_boss = -1.0
	memoire.oublier_la_manche(0)  # un essai a pu laisser le même numéro
	memoire.partie = _horloge.garde(DRAGONS)
	demarrer(_manche_de_la_venue(rang))
	_ciel.assombrir(0.0)


func _manche_de_la_venue(rang: int) -> int:
	return int(_fiche.get("premiere_manche", 10)) + (rang - 1) * int(_fiche.get("tous_les", 10))


# Arrêtés par /stop pendant leurs signes : le ciel se rend.
func _sur_horloge_finie(id: String, _rang: int) -> void:
	if id == DRAGONS and not est_la_manche():
		_ciel.eclaircir(4.0)


# Une fois par ouverture. Une partie d'avant la règle « pendant_l_histoire » peut les avoir déjà
# annoncés, ou déjà là, avant leur quête : ils s'en vont comme par /stop, sans rien donner ni casser.
# Pas s'ils ont été appelés (l'histoire, un bouton), ni pendant leurs quêtes, ni si l'un d'eux est
# déjà mort après la 14 : sa victoire attend peut-être que le héros se pose.
func _renvoyer_les_trop_tot() -> void:
	if _horloge == null or _horloge.etat(DRAGONS) == HorlogeDuMonde.ATTENTE \
			or _horloge.appele(DRAGONS) or not _horloge.retenu(DRAGONS):
		_trop_tot_vu = true
		return
	var histoire: Node = load("res://scripts/histoire/histoire.gd").ici(self)
	if histoire == null or histoire.deroulement == null:
		return  # elle s'ouvre encore : à l'image suivante
	_trop_tot_vu = true
	var leurs: Array = _horloge.reglages["evenements"][DRAGONS].get("quetes", [])
	if str(histoire.deroulement.quete_en_cours().get("id", "")) in leurs:
		return
	var apres: bool = not leurs.is_empty() and get_node("/root/Joueur").histoire.sait("fait:" + str(leurs[-1]))
	if apres and not memoire.etat.get("morts", []).is_empty():
		return
	_noter("venus avant leur quête, dans une partie d'avant : ils s'en vont")
	if not arreter_la_venue():
		_horloge.finir(DRAGONS)  # encore à leurs signes : le ciel se rend


## Un essai (/vague, /dragons) se sert de l'évènement : ce qui est dans la partie n'est plus
## touché, et _reprendre_a_l_horloge() le rendra.
func commencer_un_essai() -> void:
	if _a_son_heure:
		_a_son_heure = false
		memoire.partie = null
		memoire.oublier_la_manche(0)


## La partie rouverte, ou un essai fini : l'évènement tel qu'il est dans la partie. Faux si
## les dragons ne sont pas encore venus.
func _reprendre_a_l_horloge() -> bool:
	if _horloge == null:
		return false
	var garde: Dictionary = _horloge.garde(DRAGONS)
	if _horloge.etat(DRAGONS) == HorlogeDuMonde.SIGNES:
		_ciel.assombrir.call_deferred(maxf(_horloge.dans(DRAGONS), 1.0))
	if not memoire.relire(garde):
		return false
	_a_son_heure = true
	if memoire.etat.get("cycle_fini", false):
		memoire.acquis[VICTOIRE] = true  # une partie d'avant : la victoire n'y était que dans « etat »
	_victoire = memoire.acquis.get(VICTOIRE, false)
	var vie: Variant = memoire.etat.get("vie_boss", -1.0)
	_vie_du_boss = float(vie) if vie is float else -1.0
	_noter("reprise dans la partie : manche %d, étape %d" % [memoire.manche, int(memoire.etat.get("etape", 0))])
	_commencer()
	if _horloge.etat(DRAGONS) == HorlogeDuMonde.LA:
		if not est_la_manche() or _tout_est_joue():
			_horloge.finir(DRAGONS)
		else:
			_ciel.assombrir(0.0)
	return true


func _tout_est_joue() -> bool:
	return int(memoire.etat.get("etape", 0)) >= _fiche.get("etapes", []).size()


# Le temps du monde, arrêté pendant une scène ou un combat.
func _sur_pas(_secondes: float) -> void:
	if _horloge.etat(DRAGONS) != HorlogeDuMonde.LA or _en_cours:
		return
	if not _a_son_heure:  # un essai gagné n'a rien rendu
		_reprendre_a_l_horloge()
		return
	if int(memoire.etat.get("etape", 0)) != 1:
		return
	var depuis: float = _horloge.depuis(DRAGONS)
	var toutes := Catalogue.reglages_horloge()
	if depuis >= float(toutes["evenements"][DRAGONS]["reste_s"]):
		_repartir_sans_combat(int(toutes["dragons"]["murs"]))
	elif depuis >= float(toutes["dragons"]["iles_apres_s"]):
		_lever_les_iles_sans_le_heros()


func _lever_les_iles_sans_le_heros() -> void:
	var nom: String = _cycle().get("iles", "iles")
	var iles := _acteur(nom)
	if iles == null or memoire.acquis.get(nom, false):
		return
	_noter("îles : elles montent sans le héros")
	memoire.acquis[nom] = true
	memoire.enregistrer()
	_entrer_en_scene(nom, iles)
	var tour := _tour
	var emergence := _emergence(nom, iles)
	emergence.duree = float(_fiche["acteurs"][nom].get("emerge_s", 6.0)) * allure
	emergence.lancer()
	await emergence.terminee
	if tour == _tour and is_inside_tree():
		_fermer_le_chemin()


## /stop : les dragons venus à leur heure s'en vont, sans rien casser ; ils reviendront. Faux
## s'il n'y en a pas : une vague lancée à la main s'arrête par vagues.gd.
func arreter_la_venue() -> bool:
	if not _a_son_heure or _horloge.etat(DRAGONS) != HorlogeDuMonde.LA:
		return false
	var duel := get_tree().get_first_node_in_group("duel_dragons")
	if duel != null:
		duel._tout_lacher()  # leurs murs de feu brûleraient encore
	memoire.oublier_la_manche(0)
	_commencer()
	_horloge.finir(DRAGONS)
	return true


# Personne n'est venu : le mal est fait, et ils reviendront.
func _repartir_sans_combat(murs: int) -> void:
	var dragon := _acteur(_cycle().get("dragon", "dragon_volant"))
	var depuis: Vector3 = dragon.corps().global_position if dragon != null and dragon.has_method("corps") else global_position
	for i in murs:
		var mur := ChateauFrappe.frapper(get_tree(), depuis, 1000, true)
		_noter("personne n'est venu : %s" % ("il ouvre %s" % mur if mur != "" else "plus un mur à ouvrir"))
	memoire.oublier_la_manche(0)
	_commencer()  # les îles restent : elles sont acquises
	_horloge.finir(DRAGONS)


## Une manche commence (ou reprend) : c'est ici que tout part.
func demarrer(numero: int) -> void:
	if numero != memoire.manche:
		_achever_le_boss()
		if not _reprise() and not _victoire and not _a_son_heure:
			memoire.acquis = {}  # abandon avant la victoire : les îles aussi
		memoire.oublier_la_manche(numero)
	elif _en_place:
		return  # déjà installé : ne pas interrompre ce qui se déroule
	_commencer()


func numero_de_manche() -> int:
	if manche_imposee > 0:
		return manche_imposee
	var source := get_tree().get_first_node_in_group("vagues")
	if source != null and int(source.get("numero")) > 0 and not _venue_seule():
		return source.numero
	# Vagues de Luthien : la partie sait si une vague est en cours. Sans elle, le combat
	# en mémoire est celui d'une partie perdue.
	return 0 if Assaut.actif() else memoire.manche


## Vrai depuis la victoire sur le dragon volant, jusqu'à la prochaine mort.
func victoire() -> bool:
	return _victoire or memoire != null and memoire.etat.get("cycle_fini", false)


## La manche ne finit pas tant que l'évènement n'est pas gagné.
func _retenir(oui: bool) -> void:
	if oui and _a_son_heure:
		return  # venus de l'horloge : aucune série à retenir, et une vague libre peut finir de son côté
	var source := get_tree().get_first_node_in_group("vagues")
	if source == null or not source.has_method("retenir_fin"):
		return
	if oui:
		source.retenir_fin(StringName(identifiant))
	else:
		source.liberer_fin(StringName(identifiant))


## Vrai si la manche en cours est une manche de l'évènement.
func est_la_manche() -> bool:
	return _est_manche(memoire.manche)


func _est_manche(numero: int) -> bool:
	if Assaut.actif():  # les vagues de Luthien ont leur table de boss
		return Assaut.boss_de(numero).get("genre", "") == "cethiel"
	var premiere := int(_fiche.get("premiere_manche", 10))
	var pas := maxi(int(_fiche.get("tous_les", 10)), 1)
	return numero >= premiere and (numero - premiere) % pas == 0


## Un acteur vient de mourir (branché tout seul sur son signal « mort »).
func signaler_mort(nom: String) -> void:
	var morts: Array = memoire.etat.get("morts", [])
	if _sans_compter or not est_la_manche() or nom in morts:
		return
	morts.append(nom)
	_noter("mort : %s" % nom)
	memoire.etat["morts"] = morts
	memoire.enregistrer()


func _process(delta: float) -> void:
	if not _trop_tot_vu:
		_renvoyer_les_trop_tot()
	if memoire != null:
		_suivre_la_vie_du_boss(delta)
		_suivre_le_dragon()
		_suivre_les_gardiens()
		_suivre_le_combat(delta)
	if memoire == null or _en_cours or not est_la_manche():
		return
	if _retenu != "":
		_retenu_s += delta
		if not _heros_au_lac():
			_faire_entrer_le_retenu("le héros s'éloigne")
		elif _retenu_s > float(_arrivee_a_deux().get("attend_au_plus_s", 5.0)) * allure:
			_faire_entrer_le_retenu("la scène tarde")
	_avancer_le_cycle()
	var etapes: Array = _fiche.get("etapes", [])
	var numero := int(memoire.etat.get("etape", 0))
	if numero >= etapes.size():
		return
	var quand: Dictionary = etapes[numero].get("quand", {})
	if quand.has("pres_du_lac_m"):
		if not _scene_prete(quand, delta):
			return
		_tourner_vers_la_scene()
	elif not _condition(quand):
		return
	_jouer_etape(numero)


## Près du lac, la scène part toujours : au mieux cadrée tout de suite, sinon
## après « delai_ideal_s » à la meilleure place autour du joueur.
func _scene_prete(quand: Dictionary, delta: float) -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or VolMJ.en_vol(joueur) \
			or distance_a_la_rive(joueur.global_position) > float(quand["pres_du_lac_m"]):
		_attente_lac = 0.0
		return false
	_attente_lac += delta
	if _condition(quand):
		return true
	if _attente_lac < float(quand.get("delai_ideal_s", 2.0)) * allure:
		return false
	_scene = _mise.place_forcee(joueur.global_position, _centre_du_lac(), float(_lac.get("rayon", 25.0)))
	return true


## La caméra se tourne en douceur vers la scène, si elle ne la regarde pas.
func _tourner_vers_la_scene() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur")
	if joueur == null or _scene.is_empty() or not "camera_rig" in joueur:
		return
	var rig: Node3D = joueur.camera_rig
	var vers: Vector3 = (_scene["sorcier"] + _scene["boss"]) / 2.0 - joueur.global_position
	var ecart := angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z))
	if absf(ecart) < deg_to_rad(20.0):
		return
	var fait := [0.0]
	rig.create_tween().tween_method(func(part: float):
		rig.tourner(ecart * (part - fait[0]), 0.0, true)
		fait[0] = part,
		0.0, 1.0, maxf(1.0 * allure, 0.01)).set_trans(Tween.TRANS_SINE)


func _premier_depart() -> void:
	_faire_le_premier_depart()
	if Assaut.actif():
		reprise_imposee = false  # la partie rouverte est reprise ; ensuite, une mort remet tout à neuf


func _faire_le_premier_depart() -> void:
	# Une série gardée avec le personnage sur une manche de l'évènement le
	# relancerait seule. Les autres séries se reprennent comme avant.
	var source := get_tree().get_first_node_in_group("vagues")
	if not _reprise() and manche_imposee == 0 and source != null \
			and source.has_method("arreter") and _est_manche(int(source.get("numero"))):
		source.arreter()
	if not _reprendre_a_l_horloge():
		demarrer(numero_de_manche())


func _reprise() -> bool:
	return reprise_imposee or bool(_fiche.get("reprise", false))


## Un essai est arrêté (/dragons) : plus de dragons, plus d'îles, sauf celles qui étaient déjà
## là. [param acquis] : ce que la mémoire gardait avant lui.
func finir_l_essai(acquis: Dictionary) -> void:
	if not _reprendre_a_l_horloge():
		_tout_oublier(acquis)


## Après une mort : tout est oublié, jusqu'à la prochaine manche de l'évènement.
func _tout_oublier(acquis := {}) -> void:
	# La carte a pu être quittée pendant la scène de la mort.
	if not is_inside_tree():
		memoire.acquis = {}
		return
	var source := get_tree().get_first_node_in_group("vagues")
	var numero := memoire.manche if _a_son_heure else manche_imposee
	if numero == 0:
		numero = int(source.get("numero")) if source != null else memoire.manche
	# Ils étaient repartis, ou vaincus : une mort du héros ne les ramène pas, l'histoire les rappelle.
	if _a_son_heure and _l_histoire_dure() and _horloge.etat(DRAGONS) != HorlogeDuMonde.LA \
			and not _mort_dans_l_histoire(_cycle().get("dragon", "dragon_volant")):
		numero = 0
	_victoire = false
	memoire.acquis = acquis
	memoire.oublier_la_manche(numero)
	_commencer()


## Un acteur qui a déjà servi est remplacé par un neuf : boss entier, îles
## rentrées, dragon sur son circuit.
func _remettre_a_neuf(nom: String) -> void:
	var ancien := _acteur(nom)
	if ancien == null and _poses.has(nom) and _l_histoire_dure() and is_instance_valid(_poses[nom][2]):
		_en_mettre_un_neuf(nom)  # son corps fouillé est parti, et rien d'autre ne le ramène
		return
	if ancien == null or not _poses.has(nom) or not _servis.get(nom, false):
		return
	_servis.erase(nom)
	if _emergences.has(nom):
		_emergences[nom].queue_free()
		_emergences.erase(nom)
	var parent := ancien.get_parent()
	var rang := ancien.get_index()
	CorpsBoss.recueillir(ancien)  # un corps pas encore fouillé ne part pas avec lui
	var neuf: Node3D = (load(_poses[nom][0]) as PackedScene).instantiate()
	neuf.name = ancien.name
	neuf.transform = _poses[nom][1]
	parent.remove_child(ancien)
	ancien.queue_free()
	parent.add_child(neuf)
	parent.move_child(neuf, rang)
	_ecouter(nom, neuf)


func _en_mettre_un_neuf(nom: String) -> void:
	var neuf: Node3D = (load(_poses[nom][0]) as PackedScene).instantiate()
	neuf.name = _poses[nom][3]
	neuf.transform = _poses[nom][1]
	(_poses[nom][2] as Node).add_child(neuf)
	_ecouter(nom, neuf)


# --- Ce que l'histoire sait des deux dragons -----------------------------------------
# Tués par elle, ils ne reviennent pas tant qu'elle dure. On lit seulement sa mémoire (« fait » de
# chaque acteur, evenements_manche.json), rien n'est gardé ici : une quête recommencée, dont les
# faits sont effacés, ramène ceux qu'elle a tués, et eux seuls.

func _l_histoire_dure() -> bool:
	return _horloge != null and _horloge.retenu(DRAGONS)


func _mort_dans_l_histoire(nom: String) -> bool:
	var fait := str(_fiche.get("acteurs", {}).get(nom, {}).get("fait", ""))
	return fait != "" and _l_histoire_dure() and get_node("/root/Joueur").histoire.sait(fait)


# Une venue qui commence, ou qui recommence après une mort du héros : Cethiel déjà morte, seul
# Vorndrak est là, les îles levées. Les deux morts : tout est joué, et la victoire reste, avec les
# îles (le portail noir de la quête 16 en a besoin).
func _suivre_l_histoire() -> void:
	var boss: String = _cycle().get("boss", "boss")
	var dragon: String = _cycle().get("dragon", "dragon_volant")
	if not _a_son_heure or not est_la_manche() or not memoire.etat.is_empty() or not _mort_dans_l_histoire(boss):
		return
	memoire.acquis[_cycle().get("iles", "iles")] = true
	if _mort_dans_l_histoire(dragon):
		_victoire = true
		memoire.acquis[VICTOIRE] = true
		memoire.etat = {"etape": _fiche.get("etapes", []).size(), "morts": [boss, dragon], "phase": "combat", "cycle_fini": true}
	else:
		memoire.etat = {"etape": 2, "morts": [boss], "phase": "montee"}
	_noter("l'histoire sait déjà mort : %s" % ", ".join(memoire.etat["morts"]))
	memoire.enregistrer()


## L'histoire attend la mort de [param nom] (« boss », « dragon_volant »), et il est déjà mort ici :
## la quête a été recommencée. La venue repart, avec ceux que l'histoire ne sait pas morts.
func deja_mort(nom: String) -> bool:
	return memoire != null and est_la_manche() and not _en_cours and _est_mort(nom) and not _mort_dans_l_histoire(nom)


func recommencer() -> void:
	_noter("la quête recommence, la venue aussi")
	memoire.oublier_la_manche(memoire.manche)
	_commencer()


func _commencer() -> void:
	_suivre_l_histoire()
	_taire_la_voix()
	_oublier_la_barriere()
	_tour += 1
	_en_place = true
	_joueur_mort = false
	_en_cours = false
	_attente_lac = 0.0
	_vie_reprise = false
	_montee_en_cours = false
	_barriere_attendue = false
	_incante = false
	_vol_refuse = false
	_iles_rendues = false
	_retenu = ""
	_entre_a = -1.0
	_proteger(false)
	# Hors du cycle (mort, abandon), le tremplin redevient ordinaire.
	_preparer_le_tremplin(false)
	_retirer_le_sorcier()
	_ciel.eclaircir(0.0)
	var reglages: Dictionary = _fiche.get("acteurs", {})
	for nom in reglages:
		if not _reprise() and not (reglages[nom].get("reste", false) and memoire.acquis.get(nom, false)):
			_remettre_a_neuf(nom)
		_hors_carte_si_besoin(nom)
		if reglages[nom].get("reste", false) and memoire.acquis.get(nom, false):
			_presenter(nom, true)
		elif not est_la_manche() and reglages[nom].get("rendre", false):
			_rendre(nom)
		else:
			_cacher(nom)
	var etapes: Array = _fiche.get("etapes", [])
	var gagnee: bool = est_la_manche() and int(memoire.etat.get("etape", 0)) >= etapes.size()
	_retenir(est_la_manche() and not gagnee)
	if not est_la_manche():
		return
	_prechauffer()
	for i in mini(int(memoire.etat.get("etape", 0)), etapes.size()):
		for action in etapes[i].get("actions", []):
			_faire(action, true)
	for nom in memoire.etat.get("morts", []):
		_cacher(nom)
	_reprendre_le_cycle()


## Derrière l'écran de chargement (prechauffage_effets.gd), pas en plein jeu.
func preparer_d_avance() -> void:
	if not _fiche.is_empty():
		_prechauffer()


## Pendant la chasse : tout ce qui paraîtra est dessiné une fois, hors de vue.
func _prechauffer() -> void:
	if _prechauffage != null:
		return
	_prechauffage = PrechauffageEvenement.new()
	add_child(_prechauffage)
	var modeles := []
	for nom in _fiche.get("acteurs", {}):
		var acteur := _acteur(nom)
		if acteur != null:
			modeles.append(acteur)
	_prechauffage.preparer(modeles)


## Aucun repère sur les cartes pour les acteurs, le temps de l'évènement.
func _hors_carte_si_besoin(nom: String) -> void:
	if est_la_manche():
		_hors_carte(_acteur(nom))


## Hors de l'évènement, la carte garde ses dragons comme avant.
func _rendre(nom: String) -> void:
	var acteur := _acteur(nom)
	if acteur == null:
		return
	_entrer_en_scene(nom, acteur)
	acteur.visible = true
	acteur.process_mode = Node.PROCESS_MODE_INHERIT
	get_node("/root/Debug").noter_entree(acteur, "sur la carte")
	_montrer_sur_la_carte(acteur)
	var corps := _corps(acteur)
	if corps != null and "retenir_mort" in corps:
		corps.retenir_mort = false
	var attaques := get_tree().get_first_node_in_group("dragon_attaques")
	if attaques != null:
		attaques.set("en_evenement", false)
	if attaques != null and _attaques_suspendues:
		_attaques_suspendues = false
		attaques.reprendre()


func _montrer_sur_la_carte(noeud: Node) -> void:
	if noeud.is_in_group("hors_carte"):
		noeud.remove_from_group("hors_carte")
	for enfant in noeud.get_children():
		_montrer_sur_la_carte(enfant)


func _jouer_etape(numero: int) -> void:
	var tour := _tour
	_noter("étape %d, manche %d" % [numero, memoire.manche])
	var etape: Dictionary = _fiche["etapes"][numero]
	_en_cours = true
	_scene_jouee = "l'arrivée de Cethiel" if etape.get("protege", false) else ""
	if etape.get("protege", false):
		_proteger(true)
		# Filet : même si la scène s'interrompt sur une erreur, on redevient mortel.
		get_tree().create_timer(PROTECTION_MAX_S * allure, false).timeout.connect(_fin_de_protection.bind(tour))
	for action in etape.get("actions", []):
		await _faire(action, false)
		if tour != _tour or not is_inside_tree():
			return
	if _retenu != "" and etape.get("protege", false):
		_faire_entrer_le_retenu("la scène est finie")  # filet : une scène sans sorcier, sans repère
	_proteger(false)
	_en_cours = false
	memoire.etat["etape"] = numero + 1
	_retenir_le_boss()  # avant tout coup : sa mort se met en sursis
	if numero + 1 >= _fiche["etapes"].size():
		_retenir(false)
	memoire.enregistrer()
	PasserLaScene.fin(self)
	etape_finie.emit(numero)
	if _a_son_heure and _tout_est_joue():
		_horloge.finir(DRAGONS)


## Une action. [param d_un_coup] : reprise d'une partie, sans mise en scène.
func _faire(action: Array, d_un_coup: bool) -> void:
	match action[0]:
		"presenter":
			if d_un_coup or not _retenir_pour_la_scene(action[1]):
				await _presenter(action[1], d_un_coup)
		"retirer":
			if not _laisser_le_corps(action[1]):
				_cacher(action[1])
		"assombrir":
			_ciel.assombrir(0.0 if d_un_coup else action[1] * allure)
		"eclaircir":
			_ciel.eclaircir(0.0 if d_un_coup else action[1] * allure)
		"attaques", "viser":
			var attaques := get_tree().get_first_node_in_group("dragon_attaques")
			if attaques != null:
				if action[0] == "viser":
					attaques.choisir_cible(StringName(action[1]), action[2])
				elif action[1] == "reprendre":
					attaques.set("en_evenement", true)
					attaques.reprendre(action[2] if action.size() > 2 else -1.0)
				else:
					attaques.suspendre()
					_attaques_suspendues = true
		"barriere":
			if _montee_en_cours:
				_barriere_attendue = true
			else:
				_fermer_le_chemin()
			if not d_un_coup:
				await _mise.attendre(_reglage_scene("barriere_s", 0.0))
		"sorcier_arrive":
			if not d_un_coup:
				_mise.top_depart()
				_jouer_la_voix()
				_faire_entrer_a_son_repere()  # sans attendre : la scène continue
				await _sorcier_arrive(true)
				_dire("je_vous_vois")
		"sorcier_part":
			if not d_un_coup:
				await _sorcier_part()
		_:
			push_warning("evenement_manche.gd : action inconnue %s" % [action[0]])


# Le dragon volant mort ne se retire pas : il finit sa chute, et son corps reste jusqu'à la fouille
# (dragon_combat.gd). Caché à cet instant, il s'arrêtait en l'air, invisible, sans son butin.
func _laisser_le_corps(nom: String) -> bool:
	var acteur := _acteur(nom)
	var combat := acteur.get_node_or_null("Combat") if acteur != null else null
	if combat == null or not "sans_retour" in combat or combat.situation == combat.Situation.VIVANT:
		return false
	combat.sans_retour = true
	_noter("%s n'est pas retiré : son corps attend la fouille" % nom)
	return true


func _presenter(nom: String, d_un_coup: bool) -> void:
	var reglage: Dictionary = _fiche.get("acteurs", {}).get(nom, {})
	if reglage.get("reste", false) and not memoire.acquis.get(nom, false):
		memoire.acquis[nom] = true
		memoire.enregistrer()
	var noeud := _acteur(nom)
	if noeud == null:
		if not d_un_coup:
			await _attendre(1.5)
		return
	_entrer_en_scene(nom, noeud)
	var deja_la := noeud.visible and noeud.process_mode != Node.PROCESS_MODE_DISABLED
	if reglage.get("par_le_portail", false):
		await _sortir_du_portail(noeud, d_un_coup)
		return
	get_node("/root/Debug").noter_entree(noeud, "évènement")
	if reglage.get("une_par_une", false) and not d_un_coup and not deja_la:
		_lever_les_iles(noeud)  # sans attendre : la scène continue derrière
		return
	if not d_un_coup and is_instance_valid(_sorcier):
		_sorcier.incanter()
	if reglage.has("emerge_s") and not deja_la:
		var emergence: Emergence = _emergence(nom, noeud)
		emergence.profondeur = float(reglage.get("profondeur_m", 60.0))
		if reglage.get("portail", false) and not d_un_coup:
			_portail_d_arrivee(noeud, float(reglage["emerge_s"]) + 1.5)
		emergence.duree = float(reglage["emerge_s"]) * allure
		if d_un_coup:
			emergence.poser()
		else:
			emergence.lancer()
			await emergence.terminee
		return
	noeud.visible = true
	noeud.process_mode = Node.PROCESS_MODE_INHERIT
	if not d_un_coup:
		await _attendre(1.5)


# --- Arriver à deux (système « duel_dragons », « arrivee » de duel_dragons.json) ----------
# Les deux dragons se battent ensemble : ils arrivent ensemble. Le héros déjà au lac quand ils
# viennent, le dragon volant n'entre pas avant la scène du sorcier mais pendant, à son repère, sur
# la même horloge que la voix : aucune seconde de la scène ni de la voix ne bouge. Sans ce combat
# (carte de jeu, Jeanzantest), ou le héros au loin : il entre d'abord, comme avant.

## Les réglages de l'arrivée à deux ; vide sans le combat à deux.
func _arrivee_a_deux() -> Dictionary:
	var duel := _duel()
	var arrivee: Variant = duel.reglages.get("arrivee") if duel != null and duel.get("reglages") is Dictionary else null
	return arrivee if arrivee is Dictionary else {}


# Assez près de la rive pour que la scène parte (le « quand » de son étape).
func _heros_au_lac() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	for etape: Dictionary in _fiche.get("etapes", []):
		var quand: Dictionary = etape.get("quand", {})
		if quand.has("pres_du_lac_m"):
			return joueur != null and distance_a_la_rive(joueur.global_position) <= float(quand["pres_du_lac_m"])
	return false


# Vrai : [param nom] attend la scène, et n'est pas présenté maintenant.
func _retenir_pour_la_scene(nom: String) -> bool:
	var arrivee := _arrivee_a_deux()
	if not arrivee.has("vorndrak_a_s") or nom != _cycle().get("dragon", "dragon_volant") \
			or _est_mort(_cycle().get("boss", "boss")) or not _heros_au_lac():
		return false
	_retenu = nom
	_retenu_s = 0.0
	_noter("%s attend la scène : il y entrera au bout de %.1f s" % [nom, float(arrivee["vorndrak_a_s"])])
	return true


func _faire_entrer_a_son_repere() -> void:
	if _retenu == "":
		return
	var tour := _tour
	await _mise.jusqu_a(float(_arrivee_a_deux().get("vorndrak_a_s", 0.0)))
	if tour == _tour and is_inside_tree():
		_faire_entrer_le_retenu("à son repère")


func _faire_entrer_le_retenu(pourquoi: String) -> void:
	var nom := _retenu
	_retenu = ""
	if nom == "":
		return
	_entre_a = _mise._horloge if _en_cours else -1.0
	_noter("%s entre, %s" % [nom, pourquoi])
	_presenter(nom, true)  # d'un coup : ni attente, ni geste du sorcier


## Un second portail, rouge, là où un acteur surgit : on le voit de loin.
func _portail_d_arrivee(noeud: Node3D, duree: float) -> void:
	var corps := noeud.get_child(0) as Node3D if noeud.get_child_count() > 0 else noeud
	if corps == null:
		return
	var portail: Portail = PortailCrocs.nouveau("braise")
	portail.couleur = Color(1.0, 0.35, 0.3)
	portail.largeur = 9.0
	portail.hauteur = 11.0
	add_child(portail)
	portail.global_position = Vector3(corps.global_position.x, 0.0, corps.global_position.z)
	portail.look_at(Vector3(_centre_du_lac().x, 0.0, _centre_du_lac().y), Vector3.UP, true)
	portail.ouvrir()
	await _attendre(duree)
	if is_instance_valid(portail):
		portail.ferme.connect(portail.queue_free)
		portail.fermer()


func _lever_les_iles(noeud: Node3D) -> void:
	var tour := _tour
	var emergence := _emergence("iles", noeud)
	emergence._cible()
	_montee_en_cours = true
	await _repere("iles")
	if tour != _tour:
		return
	_incanter_sans_arret(tour)
	var copies: Array = await _mise.iles_montent(noeud, emergence._hauteur, _fiche.get("scene", {}))
	if tour != _tour:
		return
	emergence.poser()
	for copie in copies:
		copie.queue_free()
	_noter("îles en place")
	_montee_en_cours = false
	if _barriere_attendue:
		_barriere_attendue = false
		_fermer_le_chemin()


## Le sorcier se tourne vers le lac et ne s'arrête plus d'incanter jusqu'à la
## sortie du boss.
func _incanter_sans_arret(tour: int) -> void:
	if not is_instance_valid(_sorcier):
		return
	_incante = true
	var lac := _centre_du_lac()
	await _tourner_le_sorcier(Vector3(lac.x, _sorcier.global_position.y, lac.y) - _sorcier.global_position)
	while tour == _tour and _incante and is_instance_valid(_sorcier):
		_sorcier.incanter()
		await _mise.attendre(_reglage_scene("incantation_s", 1.5))


func _tourner_le_sorcier(direction: Vector3) -> void:
	if not is_instance_valid(_sorcier):
		return
	var sorcier := _sorcier
	var depart := sorcier.rotation.y
	var but := atan2(direction.x, direction.z)
	var animation := sorcier.create_tween()
	animation.tween_method(func(part: float): sorcier.rotation.y = lerp_angle(depart, but, part),
			0.0, 1.0, maxf(0.6 * allure, 0.01)).set_trans(Tween.TRANS_SINE)
	await animation.finished


## Le boss arrive par son propre portail, entre le joueur et le lac.
func _sortir_du_portail(noeud: Node3D, d_un_coup: bool) -> void:
	var tour := _tour
	var corps := _corps(noeud)
	# Avant qu'on puisse le frapper : au portail et pendant son rugissement, il l'est déjà.
	if not _est_mort(_cycle().get("boss", "boss")) and not corps.has_meta("vie_reglee"):
		_regler_la_vie(corps)
	if d_un_coup or _scene.is_empty():
		noeud.visible = true
		var lieu: Array = memoire.etat.get("lieu_boss", [])
		if lieu.size() == 3:
			corps.global_position = Vector3(lieu[0], lieu[1], lieu[2])
		noeud.process_mode = Node.PROCESS_MODE_INHERIT
		get_node("/root/Debug").noter_entree(noeud, "évènement")
		_lancer_la_traque.call_deferred(corps)
		return
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	var fin: Vector3 = _scene["boss"]
	var normale: Vector3 = _scene["normale"]
	memoire.etat["lieu_boss"] = [fin.x, fin.y, fin.z]
	var taille: Array = _fiche.get("scene", {}).get("portail_boss_taille", [10.0, 11.0])
	await _repere("portail_boss")
	if tour != _tour or not is_inside_tree():
		return
	var porte: Portail = PortailCrocs.nouveau("braise")
	porte.sons_ouverture = ["portail_grave_ouverture"] as Array[String]
	porte.sons_fermeture = ["portail_grave_fermeture"] as Array[String]
	porte.duree_ouverture = _reglage_scene("ouverture_portail_boss_s", 2.5) * allure
	porte.couleur = Color(1.0, 0.35, 0.3)
	porte.largeur = taille[0]
	porte.hauteur = taille[1]
	add_child(porte)
	porte.global_position = _scene["portail"]
	porte.rotation.y = atan2(normale.x, normale.z)
	porte.ouvrir()
	if is_instance_valid(_sorcier):
		_tourner_le_sorcier(porte.global_position - _sorcier.global_position)
	_dire("neant")
	await _repere("sortie_boss")
	if tour != _tour or not is_inside_tree():
		porte.queue_free()
		return
	noeud.visible = true
	_incante = false
	if is_instance_valid(_sorcier):
		_sorcier.jouer("Idle_Weapon")
	_dire("mort")
	await _mise.boss_sort(corps, _scene, joueur.global_position if joueur != null else fin,
			_fiche.get("scene", {}))
	porte.ferme.connect(porte.queue_free)
	porte.fermer()
	if tour != _tour:
		return
	# C'est ce rugissement qui lance le combat ; le sorcier repart pendant.
	_sorcier_part()
	await _rugir(corps, _reglage_scene("rugissement_s", 2.0))
	if tour != _tour:
		return
	noeud.process_mode = Node.PROCESS_MODE_INHERIT
	get_node("/root/Debug").noter_entree(noeud, "évènement")
	_noter("boss en place %s" % [fin])
	if _entre_a >= 0.0:
		_noter("arrivée à deux : Cethiel en place %.1f s après Vorndrak" % ((_mise._horloge - _entre_a) / maxf(allure, 0.001)))
		_entre_a = -1.0
	_lancer_la_traque(corps)


func _rugir(corps: Node3D, duree: float) -> void:
	_noter("rugissement")
	_mise.rugissement(corps, duree, _fiche.get("scene", {}))
	await _mise.attendre(duree)


## Le corps (la créature elle-même) d'un acteur, ou l'acteur.
func _corps(acteur: Node3D) -> Node3D:
	if acteur == null:
		return null
	for enfant in acteur.get_children():
		if enfant is Node3D and enfant.has_method("est_vivant"):
			return enfant
	return acteur


## Le boss s'en prend au joueur sans attendre qu'on le frappe.
func _lancer_la_traque(corps: Node3D) -> void:
	if _est_mort(_cycle().get("boss", "boss")):
		return
	if is_instance_valid(corps) and corps.has_method("traquer"):
		corps.traquer()


## Ce qui se passe, dans le journal de la partie. Rien à l'écran.
func _noter(texte: String) -> void:
	journal.append(texte)
	print("[partie] ", texte)
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("combat", "Évènement : " + texte)  # même sans --debug : l'histoire écoute (deroulement.gd)


func _entrer_en_scene(nom: String, noeud: Node) -> void:
	_servis[nom] = true
	if noeud.is_in_group(Coulisses.GROUPE):
		noeud.remove_from_group(Coulisses.GROUPE)


func _cacher(nom: String) -> void:
	var noeud := _acteur(nom)
	if noeud == null:
		return
	noeud.add_to_group(Coulisses.GROUPE)
	if _fiche.get("acteurs", {}).get(nom, {}).has("emerge_s"):
		var emergence := _emergence(nom, noeud)
		emergence.profondeur = float(_fiche["acteurs"][nom].get("profondeur_m", 60.0))
		emergence.preparer()
	else:
		noeud.visible = false
		noeud.process_mode = Node.PROCESS_MODE_DISABLED


## Les acteurs n'ont aucun repère sur la minimap ni sur la carte.
func _hors_carte(noeud: Node) -> void:
	if noeud == null:
		return
	if noeud.is_in_group("ennemis"):
		noeud.add_to_group("hors_carte")
	for enfant in noeud.get_children():
		_hors_carte(enfant)


func _acteur(nom: String) -> Node3D:
	return get_node_or_null(acteurs.get(nom, NodePath())) as Node3D


func _emergence(nom: String, noeud: Node3D) -> Emergence:
	if not _emergences.has(nom):
		var emergence := Emergence.new()
		add_child(emergence)
		emergence.cible = emergence.get_path_to(noeud)
		_emergences[nom] = emergence
	return _emergences[nom]


func _condition(quand: Dictionary) -> bool:
	if quand.has("pres_du_lac_m"):
		var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
		if joueur == null or distance_a_la_rive(joueur.global_position) > float(quand["pres_du_lac_m"]):
			return false
		# Le joueur a le lac devant lui, et la place est dégagée.
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var regard := -camera.global_basis.z
			var lac := _centre_du_lac() - Vector2(joueur.global_position.x, joueur.global_position.z)
			if Vector2(regard.x, regard.z).normalized().dot(lac.normalized()) < 0.82:
				return false
		var trouvee: Variant = _mise.place(joueur.global_position, _centre_du_lac(),
				float(_lac.get("rayon", 25.0)))
		if trouvee == null:
			return false
		_scene = trouvee
		return true
	if quand.has("cycle_fini"):
		return memoire.etat.get("cycle_fini", false)
	if quand.has("morts"):
		var morts: Array = memoire.etat.get("morts", [])
		return quand["morts"].all(func(nom): return nom in morts)
	return true


## Distance horizontale jusqu'au bord du lac (0 sur l'eau).
func distance_a_la_rive(point: Vector3) -> float:
	return maxf(Vector2(point.x, point.z).distance_to(_centre_du_lac()) - float(_lac.get("rayon", 25.0)), 0.0)


func _centre_du_lac() -> Vector2:
	var centre: Array = _lac.get("centre", [0.0, 0.0])
	return Vector2(centre[0], centre[1])


## Vrai pendant une mise en scène (le sorcier) : le dragon volant ne se blesse pas.
func scene_en_cours() -> bool:
	return _en_cours


## Pour passer_la_scene.gd : la scène que le joueur peut passer.
func scene_a_passer() -> String:
	return _scene_jouee if _en_cours else ""


## Il la passe : le sorcier se tait. Le dragon volant qui attendait son repère entre tout de suite,
## avant que le passage ne retienne l'état de chacun (a_figer) : retenu caché et arrêté, il le
## resterait après, en plein combat.
func scene_passee() -> void:
	_taire_la_voix()
	_faire_entrer_le_retenu("la scène est passée")
	_entre_a = -1.0  # l'écart entre les deux arrivées ne se dit pas : la fin de la scène ne dure plus rien


## Le dragon volant tourne au loin : il attend la fin.
func a_figer() -> Array:
	var dragon := _acteur(_cycle().get("dragon", "dragon_volant"))
	return [dragon] if dragon != null else []


func _fin_de_protection(tour: int) -> void:
	if tour == _tour:
		_proteger(false)


# --- Le sorcier ---------------------------------------------------------------

func _sorcier_arrive(premiere := false) -> void:
	if _scene.is_empty():
		return
	var tour := _tour
	var porte: Vector3 = _scene["porte_sorcier"]
	var droite: Vector3 = _scene["droite"]
	_retirer_le_sorcier()
	if premiere:
		await _repere("portail_sorcier")
		if tour != _tour:
			return
	_portail = PortailCrocs.nouveau("vide")
	add_child(_portail)
	_portail.global_position = porte
	# Derrière le sorcier, ouvert vers lui et un peu vers le joueur.
	var face := (droite - droite.cross(Vector3.UP).rotated(Vector3.UP, PI)).normalized()
	_portail.rotation.y = atan2(face.x, face.z)
	_portail.ouvrir()
	if premiere:
		await _repere("sortie_sorcier")
	else:
		await _mise.attendre(_reglage_scene("portail_s", 0.8))
	if tour != _tour:
		return
	_sorcier = Sorcier.creer()
	add_child(_sorcier)
	_sorcier.global_position = porte
	await _sorcier.marcher(_scene["sorcier"], _reglage_scene("sortie_s", 1.5) * allure).finished
	if tour != _tour:
		return
	_sorcier.regarder(droite)


func _sorcier_part() -> void:
	if not is_instance_valid(_sorcier) or not is_instance_valid(_portail):
		return
	var tour := _tour
	await _sorcier.marcher(_portail.global_position, _reglage_scene("retour_s", 1.5) * allure).finished
	if tour != _tour:
		return
	_sorcier.queue_free()
	_portail.fermer()
	if _portail is PortailCrocs:
		# Ses crocs mettent plus longtemps à rentrer que la suite : il se retire seul.
		_portail.ferme.connect(_portail.queue_free)
		_portail = null
	await _mise.attendre(0.5)
	if tour == _tour:
		_retirer_le_sorcier()


## Les temps de la première arrivée, en secondes depuis son début (données).
func _repere(nom: String) -> void:
	var reperes: Dictionary = _fiche.get("reperes_s", {})
	if reperes.has(nom):
		await _mise.jusqu_a(float(reperes[nom]))


func _reglage_scene(nom: String, defaut: float) -> float:
	return float(_fiche.get("scene", {}).get(nom, defaut))


## Une phrase du sorcier : un son seul, rien à l'écran (vide : silence).
func _dire(phrase: String) -> void:
	_noter("phrase : %s" % phrase)
	var lieu := _sorcier.global_position if is_instance_valid(_sorcier) else global_position
	_mise.sonner(_fiche.get("voix", {}).get(phrase, ""), lieu)


func _retirer_le_sorcier() -> void:
	for noeud in [_sorcier, _portail]:
		if is_instance_valid(noeud):
			noeud.queue_free()
	_sorcier = null
	_portail = null


func _au_sol(point: Vector3, defaut: float) -> Vector3:
	return _mise._au_sol(point, defaut)


# --- Manches et branchements --------------------------------------------------

func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes * allure, false).timeout


func _proteger(oui: bool) -> void:
	var joueur := get_node_or_null("/root/Joueur")
	if joueur != null:
		joueur.personnage.invulnerable = oui


## Le joueur meurt : la manche est perdue, l'évènement repartira de zéro.
func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_noter_le_combat("perdu")  # tout de suite : sa tenue et son niveau vont partir
	_joueur_mort = true
	_taire_la_voix()
	if not _reprise():
		_tour += 1
		_proteger(false)
		# Différé : les vagues ont alors fini de s'arrêter.
		RetourAuSpawn.quand_sombre(self, _tout_oublier, true)
		return
	if not est_la_manche():
		return
	_noter("mort du joueur")
	_tour += 1
	_proteger(false)
	RetourAuSpawn.quand_sombre(self, _recommencer_la_manche, true)


func _recommencer_la_manche() -> void:
	memoire.oublier_la_manche(memoire.manche)
	if is_inside_tree():
		_commencer()


func _chemin_memoire() -> String:
	if fichier_memoire != "":
		return fichier_memoire
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	if sauvegarde == null or not sauvegarde.actif:
		return ""
	return sauvegarde.chemin.get_basename() + "_evenements.json"


func _brancher_ciel() -> void:
	var monde := get_node_or_null(environnement)
	var lumiere := get_node_or_null(soleil)
	if monde != null and lumiere != null:
		_ciel.environnement = _ciel.get_path_to(monde)
		_ciel.soleil = _ciel.get_path_to(lumiere)


## Un repère au bord du lac, que les murs de feu peuvent viser.
func _poser_repere() -> void:
	var repere: Dictionary = _fiche.get("repere", {})
	if not repere.has("position"):
		return
	var marque := Marker3D.new()
	add_child(marque)
	marque.global_position = Vector3(repere["position"][0], 0.0, repere["position"][1])
	marque.add_to_group(repere.get("groupe", "repere_lac_evenement"))


## Tout ce qui, dans un acteur, annonce sa mort.
func _brancher_morts() -> void:
	for nom in acteurs:
		_ecouter(nom, _acteur(nom))


func _ecouter(nom: String, noeud: Node) -> void:
	if noeud == null:
		return
	for annonce in ["mort", "dragon_mort"]:
		if noeud.has_signal(annonce):
			noeud.connect(annonce, signaler_mort.bind(nom))
	for enfant in noeud.get_children():
		_ecouter(nom, enfant)


# --- Le cycle : tuer le boss, monter, voler, le boss est relevé ---------------

func _cycle() -> Dictionary:
	return _fiche.get("cycle", {})


## Le cycle tourne entre la scène du sorcier et la victoire.
func _cycle_ouvert() -> bool:
	return not _cycle().is_empty() and est_la_manche() \
			and int(memoire.etat.get("etape", 0)) == 2 and not memoire.etat.get("cycle_fini", false)


func _est_mort(nom: String) -> bool:
	return nom in memoire.etat.get("morts", [])


## La seule clé de l'étape suivante (le vol, puis le retour du boss) : il est
## vaincu, et pas encore rappelé. Le lieu du joueur et sa façon de voler
## (tremplin, canon, vol libre) n'y changent rien.
func _boss_vaincu() -> bool:
	return _cycle_ouvert() and not _en_cours \
			and memoire.etat.get("phase", "combat") == "montee" \
			and _est_mort(_cycle().get("boss", "boss"))


func _reprendre_le_cycle() -> void:
	# Déjà gagné : les scènes rejouées à l'ouverture ont refermé l'escalier, et plus rien ne le rouvrirait.
	if memoire.etat.get("cycle_fini", false):
		_oublier_la_barriere()
		_preparer_le_tremplin(false)
	if not _cycle_ouvert():
		return
	# Partie quittée pendant qu'il se relevait : il est debout, le combat reprend.
	if memoire.etat.get("phase", "combat") == "montee" and not _est_mort(_cycle().get("boss", "boss")):
		memoire.etat["phase"] = "combat"
	_preparer_le_tremplin(true)
	if memoire.etat.get("phase", "combat") == "montee":
		_ouvrir_le_chemin(true)
	elif not _est_mort(_cycle().get("boss", "boss")):
		_fermer_le_chemin()


func _avancer_le_cycle() -> void:
	if not _cycle_ouvert():
		return
	# Les deux morts : il n'y a plus personne à aller chercher là-haut, le cycle conclut.
	if _est_mort(_cycle().get("boss", "boss")) and _est_mort(_cycle().get("dragon", "dragon_volant")) \
			and (memoire.etat.get("tues_d_office", false) or _rien_a_attendre_du_vol()):
		memoire.etat["phase"] = "combat"
	var boss: String = _cycle().get("boss", "boss")
	_retenir_le_boss()
	var arrive := _corps_du_boss()
	if arrive != null and not _est_mort(boss) and arrive.get_meta("vie_reglee", 0.0) != _part_du_duel():
		_regler_la_vie(arrive)
	# À chaque image : la barrière peut avoir été posée par la scène, et le
	# tremplin n'apparaître qu'après les îles.
	_preparer_le_tremplin(true)
	if _barriere == null and memoire.etat.get("phase", "combat") == "combat":
		_fermer_le_chemin()
	# Dragon volant mort, le sorcier ne relèvera plus le boss (_sur_atterrissage).
	# À deux, elle ne se relève jamais : un seul long combat (duel_dragons.gd).
	if _duel() != null or _est_mort(_cycle().get("dragon", "dragon_volant")) \
			and Catalogue.systeme_actif("vie_selon_niveau"):
		_achever_le_boss()
	if memoire.etat.get("phase", "combat") != "combat" or not _est_mort(boss):
		return
	if _est_mort(_cycle().get("dragon", "dragon_volant")):
		memoire.etat["cycle_fini"] = true
		_victoire = true
		# Les dragons reviennent à leur heure et effacent « etat ». La victoire, elle, reste avec la
		# partie, jusqu'à la mort : le portail noir ne se referme pas sur qui n'y est pas encore entré.
		memoire.acquis[VICTOIRE] = true
		_noter("victoire")
		_achever_le_boss()
		_oublier_la_barriere()
		_preparer_le_tremplin(false)
	else:
		memoire.etat["phase"] = "montee"
		_noter("barrière ouverte")
		_ouvrir_le_chemin(false)
	memoire.enregistrer()


## Vorndrak peut mourir sans que le héros se soit envolé, tué de la rive : aucun atterrissage ne
## viendrait conclure (_sur_atterrissage). Le héros en l'air, on attend qu'il se pose ; Vorndrak qui
## tombe, on attend qu'il s'écrase : sa récompense vient là. Faux là où le sorcier relève encore
## Cethiel une dernière fois, au retour du vol.
func _rien_a_attendre_du_vol() -> bool:
	if _joueur_mort or _duel() == null and not Catalogue.systeme_actif("vie_selon_niveau"):
		return false
	var dragon := _acteur(_cycle().get("dragon", "dragon_volant"))
	var combat := dragon.get_node_or_null("Combat") if dragon != null else null
	if combat != null and "situation" in combat and combat.situation == combat.Situation.CHUTE:
		return false
	var joueur := get_tree().get_first_node_in_group("joueur")
	var vol := joueur.get_node_or_null("VolPlane") if joueur != null else null
	return joueur != null and (vol == null or not vol.actif())


## Plus personne ne relèvera le boss tué : sa mort devient définitive, et son corps
## se fouille. Rien si le joueur vient de mourir : là, tout est oublié.
func _achever_le_boss() -> void:
	if _joueur_mort or not est_la_manche() or not _est_mort(_cycle().get("boss", "boss")):
		return
	var vaincu := _corps_du_boss()
	if vaincu != null and vaincu.has_method("achever") and vaincu.achever():
		_noter("boss achevé : son corps se fouille")


## Le boss est mort : le seul chemin mène là-haut.
func _ouvrir_le_chemin(en_silence: bool) -> void:
	if _barriere != null:
		_barriere.ouvrir(en_silence)
	_faire(["viser", "emplacement_tremplin", 0.0], true)


func _fermer_le_chemin() -> void:
	if _barriere == null:
		var iles := _acteur(_cycle().get("iles", "iles"))
		if iles == null or not "trajets" in iles or iles.trajets.is_empty():
			return
		# Au pied de l'escalier, là où il sort de terre, face au dehors.
		var bas: Vector3 = iles.to_global(iles.trajets[0][0])
		var haut: Vector3 = iles.to_global(iles.trajets[0][2])
		var vers := Vector3(haut.x - bas.x, 0.0, haut.z - bas.z).normalized()
		var pied := bas.lerp(haut, clampf((0.0 - bas.y) / maxf(haut.y - bas.y, 0.1), 0.0, 1.0)) - vers
		_barriere = Barriere.new()
		_barriere.largeur_passage = iles.LARGEUR
		# Au-delà, les rampes sont trop hautes pour être sautées.
		_barriere.profondeur = 4.0
		# Presque toujours solide : elle ne doit retenir que le joueur.
		_barriere.calque = Calques.FEU
		_barriere.add_to_group("barriere_des_iles")  # lu par vol_plane.gd
		add_child(_barriere)
		_barriere.global_position = pied
		_barriere.rotation.y = atan2(-vers.x, -vers.z)
		var marque := Marker3D.new()
		_barriere.add_child(marque)
		marque.add_to_group("pied_escalier_iles")
	if not _barriere.fermee:
		_noter("barrière fermée %s" % [_barriere.global_position])
	_barriere.fermer()
	_preparer_le_tremplin(true)


## La barrière fermée, l'escalier ne se monte plus : qui s'y pose quand même (vol
## plané, canon) est ramené doucement devant elle, qu'il coure ou qu'il saute. On
## peut le survoler, et les îles gardent ceux qui y sont.
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_barriere) or not _barriere.fermee:
		return
	var iles := _acteur(_cycle().get("iles", "iles"))
	if iles == null or not iles.has_method("sur_l_escalier"):
		return
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		var vol := joueur.get_node_or_null("VolPlane")
		if vol != null and vol.actif() or not iles.sur_l_escalier(joueur.global_position) \
				or not _barriere.derriere(joueur):
			continue
		var pente: Vector3 = (iles.to_global(iles.trajets[0][2]) - iles.to_global(iles.trajets[0][0])).normalized()
		# Sa propre course est rattrapée : il descend toujours à la même allure.
		var allure := maxf(float(_cycle().get("redescente_m_s", 8.0)) + joueur.velocity.dot(pente), 0.0)
		var au_milieu: Vector3 = _barriere.global_basis.x * clampf(-_barriere.to_local(joueur.global_position).x, -1.0, 1.0)
		_pousser(joueur, (au_milieu * 3.0 - pente * allure) * delta)


# Comme move_and_slide, pour un seul déplacement : il glisse sur ce qu'il touche.
func _pousser(corps: CharacterBody3D, trajet: Vector3) -> void:
	for i in 3:
		var choc := corps.move_and_collide(trajet)
		if choc == null:
			return
		trajet = choc.get_remainder().slide(choc.get_normal())


func _oublier_la_barriere() -> void:
	if is_instance_valid(_barriere):
		_barriere.queue_free()
	_barriere = null


## Ce que la manche ajoute à ses boss et à leurs monstres (data/vagues.json) :
## rien à la première manche de l'évènement, puis autant qu'aux squelettes. Venus à leur heure, leur
## force suit leurs venues, sauf celles de l'histoire (rang_de_force(), horloge_du_monde.gd).
func _renfort(reglage: String) -> float:
	if not est_la_manche():
		return 1.0
	if Assaut.actif():  # la vie, elle, est dans vie_selon_niveau.gd
		return float(Assaut.boss_de(memoire.manche).get("degats", 1.0)) if reglage == "degats_par_vague" else 1.0
	var manche: int = _manche_de_la_venue(_horloge.rang_de_force(DRAGONS)) if _a_son_heure and _horloge != null else memoire.manche
	return Vagues.renfort(reglage, manche, int(_fiche.get("premiere_manche", 10)))


## La vie de Cethiel, gardée avec la partie : quitter en plein combat ne la soigne pas.
func _suivre_la_vie_du_boss(delta: float) -> void:
	if not _a_son_heure or not _cycle_ouvert() or _en_cours:
		return
	var corps := _corps_du_boss()
	if corps == null or not corps.has_meta("vie_reglee") or not corps.has_method("est_vivant") or not corps.est_vivant():
		return
	if _vie_du_boss > 0.0:
		corps.personnage.definir_pv(maxi(roundi(corps.pv_max * _vie_du_boss), 1))
		_noter("vie de Cethiel reprise à %d %%" % roundi(_vie_du_boss * 100.0))
		_vie_du_boss = -1.0
	_vie_notee_dans -= delta
	if _vie_notee_dans > 0.0:
		return
	_vie_notee_dans = 1.0
	var part := snappedf(float(corps.personnage.obtenir_pv()) / corps.pv_max, 0.001)
	if memoire.etat.get("vie_boss") != part:
		memoire.etat["vie_boss"] = part
		memoire.enregistrer()


## La vie du dragon volant tient toute la manche : pas de soin, et elle est
## gardée avec la partie. Une mort du joueur la rend entière.
func _suivre_le_dragon() -> void:
	var acteur := _acteur(_cycle().get("dragon", "dragon_volant"))
	var combat := acteur.get_node_or_null("Combat") if acteur != null else null
	if combat == null or not combat.has_method("vie_gardee"):
		return
	var tenue: bool = est_la_manche() and not memoire.etat.get("cycle_fini", false)
	combat.sans_soin = tenue
	combat.vol_compte = not (tenue and _vol_refuse)
	combat.renfort_vie = _renfort("vie_par_vague")
	combat.force = _renfort("degats_par_vague")
	if not tenue:
		return
	var actuelle: Array = combat.vie_gardee()
	if actuelle.is_empty():
		return
	var gardee: Array = memoire.etat.get("vie_dragon", [])
	if not _vie_reprise:
		_vie_reprise = true
		if gardee.size() == 2:
			combat.reprendre_vie(roundi(int(gardee[0]) * combat.renfort_vie / _renfort_gardee(combat.renfort_vie)), int(gardee[1]))
			memoire.etat["vie_dragon_renfort"] = combat.renfort_vie
		else:
			combat.reprendre_vie()
	elif gardee.size() != 2 or int(gardee[0]) != actuelle[0] or int(gardee[1]) != actuelle[1]:
		memoire.etat["vie_dragon"] = actuelle
		memoire.etat["vie_dragon_renfort"] = combat.renfort_vie
		memoire.enregistrer()


# Avec quelle hausse sa vie a été écrite. Une partie d'avant cette règle comptait toutes les venues : il
# reprend la même part de sa vie, pas les mêmes points.
func _renfort_gardee(sinon: float) -> float:
	if memoire.etat.has("vie_dragon_renfort"):
		return float(memoire.etat["vie_dragon_renfort"])
	if not _a_son_heure or Assaut.actif():
		return sinon
	return Vagues.renfort("vie_par_vague", memoire.manche, int(_fiche.get("premiere_manche", 10)))


## Le sorcier n'appelle de monstres sur les îles que tant qu'il faut y monter :
## pendant l'évènement, le dragon volant encore en vie. Les îles, elles, restent.
func _suivre_les_gardiens() -> void:
	var iles := _acteur(_cycle().get("iles", "iles"))
	var gardiens := iles.get_node_or_null("Gardiens") if iles != null else null
	if gardiens != null:
		gardiens.renfort_vie = _renfort("vie_par_vague")
		gardiens.force = _renfort("degats_par_vague")
		gardiens.garder_les_gagnees = _duel() != null
		_garder_les_iles_gagnees(gardiens)
		gardiens.veiller(est_la_manche() and not _est_mort(_cycle().get("dragon", "dragon_volant")))


# Les gardiens battus restent battus quand la partie est rouverte.
func _garder_les_iles_gagnees(gardiens: Node) -> void:
	if not _a_son_heure or not _cycle_ouvert() or gardiens.barrieres.is_empty():
		return
	var gardees: Array = memoire.etat.get("iles_gagnees", [])
	if not _iles_rendues:
		_iles_rendues = true
		for ile: Variant in gardees:
			gardiens.rouvrir(int(ile))
	elif gardees.size() != gardiens.gagnees.size():
		memoire.etat["iles_gagnees"] = gardiens.gagnees.keys()
		memoire.enregistrer()


## Le tremplin des îles donne le vol de combat pendant l'évènement seulement, et
## s'éteint alors tant que le boss n'est pas vaincu.
func _preparer_le_tremplin(combat: bool) -> void:
	var iles := _acteur(_cycle().get("iles", "iles"))
	if iles != null:
		for noeud in iles.get_children():
			if "vol_de_combat" in noeud:
				noeud.vol_de_combat = combat
				if _duel() != null:
					noeud.reglages_propres["duree_combat"] = _duel().vol.reglage("duree_s")
				noeud.eteint = combat and not _boss_vaincu()
				if not noeud.refuse.is_connected(_dire_pourquoi):
					noeud.refuse.connect(_dire_pourquoi)
	var joueur := get_tree().get_first_node_in_group("joueur")
	var vol := joueur.get_node_or_null("VolPlane") if joueur != null else null
	if vol == null or not vol.has_method("definir_point_de_chute"):
		return
	if not vol.atterrissage.is_connected(_sur_atterrissage):
		vol.atterrissage.connect(_sur_atterrissage)
		vol.vol_change.connect(_sur_vol)
	# Fouillé, son corps a pu partir : il ne reste alors que le nœud qui le portait.
	var corps := _corps_du_boss()
	vol.definir_point_de_chute(corps if combat and corps != null
			and corps.has_method("est_vivant") else null)


## Un joueur entre dans le tremplin éteint.
func _dire_pourquoi(corps: Node3D) -> void:
	var ciblage := corps.get_node_or_null("Ciblage")
	if ciblage != null:
		ciblage.message(_cycle().get("tremplin_eteint", ""), float(_cycle().get("tremplin_eteint_s", 4.0)))


## Tout se décide au décollage, d'où qu'il vienne : parti sans que le boss soit
## vaincu, un vol ne compte ni pour le dragon, ni à l'atterrissage.
func _sur_vol(en_vol: bool) -> void:
	if en_vol:
		_vol_refuse = not _boss_vaincu()
		_suivre_le_dragon()


func _corps_du_boss() -> Node3D:
	return _corps(_acteur(_cycle().get("boss", "boss")))


# --- /kill (commande_kill.gd) ---------------------------------------------------

## Les deux dragons encore en vie, tant que leur combat dure ; vide sinon. Sans ceux que la
## scène garde encore cachés.
func dragons_du_combat() -> Array:
	return _les_deux_dragons().filter(func(d: Node) -> bool: return not Coulisses.y_est(d))


func _les_deux_dragons() -> Array:
	if memoire == null or not est_la_manche() or memoire.etat.get("cycle_fini", false) \
			or not _en_cours and not _cycle_ouvert():
		return []
	var dragon := _acteur(_cycle().get("dragon", "dragon_volant"))
	var combat := dragon.get_node_or_null("Combat") if dragon != null else null
	return [_corps_du_boss(), combat.cible if combat != null else null].filter(func(d: Variant) -> bool:
		return is_instance_valid(d) and d.est_vivant())


## Vrai si la mort de [param ennemi] par /kill passe par tuer_par_commande().
func tient(ennemi: Node) -> bool:
	return ennemi in _les_deux_dragons()


## Il meurt pour de bon, sans palier ni relevé. Les deux morts, dans n'importe quel ordre,
## c'est la victoire. Pendant une scène du sorcier, elle se hâte d'abord jusqu'au bout.
func tuer_par_commande(ennemi: Node) -> void:
	if _en_cours:
		await _hater_la_scene()
		if not is_inside_tree() or not is_instance_valid(ennemi) or not ennemi.est_vivant():
			return
	memoire.etat["tues_d_office"] = true
	_retenir_le_boss()
	Kill.achever(ennemi)
	memoire.enregistrer()


func _hater_la_scene() -> void:
	var avant := [allure, _mise.allure]
	allure = HATE
	_mise.allure = HATE
	var tour := _tour
	var fin := Time.get_ticks_msec() + 20000
	while is_inside_tree() and tour == _tour and Time.get_ticks_msec() < fin \
			and (_en_cours or int(memoire.etat.get("etape", 0)) < 2):
		await get_tree().process_frame
	allure = avant[0]
	_mise.allure = avant[1]


## Retour du vol : le sorcier relève le boss.
func _sur_atterrissage(_position := Vector3.ZERO) -> void:
	# Tuée par /kill, elle ne se relève pas : il ne reste que le dragon volant.
	if memoire.etat.get("tues_d_office", false) and not _est_mort(_cycle().get("dragon", "dragon_volant")):
		return
	if _vol_refuse or not _boss_vaincu():
		return
	if _duel() != null:
		if _est_mort(_cycle().get("dragon", "dragon_volant")):
			memoire.etat["phase"] = "combat"  # le cycle conclut sur la victoire
			memoire.enregistrer()
		else:
			var bord := get_tree().get_first_node_in_group(String(_fiche["repere"]["groupe"])) as Node3D
			if bord != null:
				_duel().vol.apres_un_vol(bord.global_position)
		return
	# Troisième vol : le dragon volant est mort, pas de dernier boss. Le cycle
	# conclut sur la victoire.
	if Catalogue.systeme_actif("vie_selon_niveau") \
			and _est_mort(_cycle().get("dragon", "dragon_volant")):
		memoire.etat["phase"] = "combat"
		memoire.enregistrer()
		return
	var tour := _tour
	_en_cours = true
	_scene_jouee = "le retour de Cethiel"
	_preparer_le_tremplin(true)  # éteint dès maintenant : le boss va revenir
	_proteger(true)
	get_tree().create_timer(PROTECTION_MAX_S * allure, false).timeout.connect(_fin_de_protection.bind(tour))
	_faire(["attaques", "suspendre"], false)
	var corps := _corps_du_boss()
	var lieu := corps.global_position if corps != null else Vector3.ZERO
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	_scene = _mise.place_du_retour(joueur.global_position if joueur != null else lieu + Vector3.BACK * 20.0, lieu)
	await _sorcier_arrive()
	if tour != _tour:
		return
	# Le temps que le joueur se tourne vers le bruit.
	await _mise.attendre(_reglage_scene("attente_regard_s", 1.5))
	if tour != _tour:
		return
	if is_instance_valid(_sorcier):
		_sorcier.incanter()
	_dire("leve_toi")
	await _mise.attendre(0.8)
	if tour != _tour:
		return
	_relever_le_boss(lieu)
	_sorcier_part()
	var releve := _corps_du_boss()
	if releve != null:
		await _rugir(releve, _reglage_scene("rugissement_retour_s", 1.0))
	if tour != _tour:
		return
	_fermer_le_chemin()
	memoire.etat["phase"] = "combat"
	memoire.enregistrer()
	_proteger(false)
	_en_cours = false
	_lancer_la_traque(releve)
	# Dragon volant mort : un dernier boss, sans feu ni piqué.
	if not _est_mort(_cycle().get("dragon", "dragon_volant")):
		_faire(["viser", "pied_escalier_iles", 15.0], false)
		_faire(["attaques", "reprendre"], false)
	PasserLaScene.fin(self)


func _relever_le_boss(lieu: Vector3) -> void:
	var nom: String = _cycle().get("boss", "boss")
	var morts: Array = memoire.etat.get("morts", [])
	morts.erase(nom)
	memoire.etat["morts"] = morts
	var releves := int(memoire.etat.get("releves", 0)) + 1
	memoire.etat["releves"] = releves
	memoire.etat.erase("vie_boss")
	_noter("résurrection %d de %s %s" % [releves, nom, lieu])
	var corps := _corps_du_boss()
	if corps == null or not corps.has_method("relever"):
		return
	var part := float(_cycle().get("vie_relevee", 0.5))
	var allure_boss := pow(float(_cycle().get("vitesse_relevee", 1.15)), releves)
	# La vie calculée va avec une résurrection entière.
	if Catalogue.systeme_actif("vie_selon_niveau"):
		part = 1.0
	if Assaut.actif():
		part = VieSelonNiveau.part_relevee(releves)
	_regler_la_vie(corps)
	if corps.relever(part, allure_boss):
		return
	# Après une reprise, le corps n'est plus là : il revient à sa place.
	var acteur := _acteur(nom)
	acteur.visible = true
	acteur.process_mode = Node.PROCESS_MODE_INHERIT
	corps.global_position = lieu
	corps.retenir_mort = true
	_sans_compter = true
	corps._mourir()
	_sans_compter = false
	corps.relever(part, allure_boss)


## Cethiel dure « cethiel_duree_s » pour un joueur moyen de ce niveau, à son
## arrivée comme à chaque résurrection. Ni minuteur, ni invincibilité. Les
## manches suivantes multiplient cette vie, et ses coups.
func _regler_la_vie(corps: Node3D) -> void:
	if not "pv_max" in corps or not "force" in corps:
		return
	var joueur := get_tree().get_first_node_in_group("joueur")
	if joueur == null:
		return
	corps.force = _renfort("degats_par_vague")
	var pv: int = VieSelonNiveau.vie_pour(joueur, VieSelonNiveau.reglage("cethiel_duree_s"), corps.rarete_de_reference()) \
			if Catalogue.systeme_actif("vie_selon_niveau") else int(corps.donnees["points_de_vie"])
	pv = roundi(pv * _renfort("vie_par_vague"))
	pv = roundi(pv * _part_du_duel() * VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur")))
	var du_final := VieSelonNiveau.vie_du_final(joueur, "cethiel")
	if du_final > 0:
		pv = du_final  # remplace tout le calcul : rien ne se multiplie deux fois
	corps.set_meta("vie_reglee", _part_du_duel())
	corps.pv_max = pv
	corps.personnage.definir_pv_max(pv)
	corps.personnage.definir_pv(pv)
	var barre = corps.get("_barre")
	if barre != null:
		barre.definir(corps.personnage.obtenir_nom(), pv)
	var rarete: String = corps.rarete_de_reference()
	_noter("vie de %s : %d%s" % [get_node("/root/Debug").id_de(corps), pv,
		"" if rarete == "" else ", réglée pour un équipement " + rarete])


# À deux, sa roche arrête une partie des coups (duel_dragons.gd). 1 sans ce combat.
func _part_du_duel() -> float:
	return 1.0 if _duel() == null else float(_duel().part_de_vie())


# Le combat à deux de Cethiel et Vorndrak, ou null.
func _duel() -> Node:
	return get_tree().get_first_node_in_group("duel_dragons")


# Avec les styles : ce que dure le combat contre le boss, et la part de ce temps où
# une épée le toucherait. Il oublie le joueur : ce combat ne compte pas.
func _suivre_le_combat(delta: float) -> void:
	var boss := _corps_du_boss()
	if not Styles.actif() or boss == null or not boss.has_method("en_combat"):
		return
	if not boss.en_combat():
		if not boss.est_vivant():
			_noter_le_combat("gagné")
		_combat = {}
		return
	var joueur := get_tree().get_first_node_in_group("joueur")
	if joueur == null:
		return
	var epee := Catalogue.obtenir_capacite("coup_simple")
	_combat["nom"] = boss.personnage.obtenir_nom()
	_combat["niveau"] = get_node("/root/Joueur").personnage.obtenir_niveau()  # avant ceux que sa mort donne
	_combat["duree"] = float(_combat.get("duree", 0.0)) + delta
	if joueur.get_node("CombatJoueur")._a_portee(boss, epee["portee"], epee["hauteur_max"]):
		_combat["contact"] = float(_combat.get("contact", 0.0)) + delta


# Une ligne au journal : elle dira si les trois styles se valent en vrai.
func _noter_le_combat(issue: String) -> void:
	if _combat.is_empty():
		return
	var duree: float = _combat["duree"]
	var contact := float(_combat.get("contact", 0.0))
	var nom: String = _combat["nom"]
	var niveau: int = _combat["niveau"]
	_combat = {}
	var donnees := get_node("/root/Joueur")
	var equipement: Equipement = donnees.personnage.equipement
	var style := Styles.style_de(equipement)
	var arme := Catalogue.obtenir_objet(equipement.obtenir("arme"))
	var cartes: Array = donnees.ameliorations.acquises().map(func(id: String) -> String:
		return "%s x%d" % [id, donnees.ameliorations.nombre(id)])
	var ligne := "combat contre %s %s : %s, %s (%s), niveau %d, %d s, %d %% du temps à portée d'épée, cartes : %s" % [
		nom, issue, Styles.reglages()["noms"].get(style, "sans tenue"),
		arme.get("nom", "mains nues"), arme.get("rarete", "aucune"), niveau,
		roundi(duree), roundi(100.0 * contact / maxf(duree, 0.001)), "aucune" if cartes.is_empty() else ", ".join(cartes)]
	if issue == "perdu":
		var attaque: String = get_tree().get_first_node_in_group("joueur").get_node("CombatJoueur").derniere_attaque
		ligne += ", tué par : %s" % (attaque if attaque != "" else "autre coup")
	_noter(ligne)


## Le boss tombe en sursis : sa récompense n'est donnée qu'à la fin.
func _retenir_le_boss() -> void:
	var corps := _corps_du_boss()
	if corps != null and "retenir_mort" in corps:
		corps.retenir_mort = true


# --- La voix de la scène : un son remplaçable par un fichier local ----------

## Un son remplaçable par un fichier local ; sinon celui du projet, à
## l'emplacement donné par les données ; sinon rien.
func _voix_de_la_scene() -> AudioStream:
	var du_jeu: String = _fiche.get("voix_de_la_scene", "")
	for base: String in ["user://voix_essai/scene_sorcier", du_jeu.get_basename()]:
		if base == "":
			continue
		for extension: String in ["ogg", "wav"]:
			var chemin: String = base + "." + extension
			# Importé, ou posé tel quel et pas encore importé.
			if chemin.begins_with("res://") and ResourceLoader.exists(chemin):
				return load(chemin) as AudioStream
			if FileAccess.file_exists(chemin):
				return AudioStreamOggVorbis.load_from_file(chemin) if extension == "ogg" \
						else AudioStreamWAV.load_from_file(chemin)
	return null


func _jouer_la_voix() -> void:
	var flux := _voix_de_la_scene()
	if flux == null:
		return
	var lecteur := _lecteur_de_voix(flux)
	lecteur.play()
	var coupe := _coupe_de_la_voix(flux)
	if not coupe.is_empty():
		_sauter_le_vide(lecteur, flux, coupe)
	_baisser_le_reste()


## La coupe à faire dans ce son, ou rien : un son déjà raccourci (trop court
## pour contenir le vide et la dernière phrase) se lit d'un trait.
func _coupe_de_la_voix(flux: AudioStream) -> Dictionary:
	var coupe: Dictionary = _fiche.get("voix_coupe", {})
	var phrases: Array = _fiche.get("phrases_s", [])
	if coupe.is_empty() or phrases.is_empty() \
			or flux.get_length() < float(phrases[-1][1]) + float(coupe.get("saut_s", 0.0)):
		return {}
	return coupe


## Deux lecteurs du même son : le second reprend "saut_s" plus loin, en fondu
## à puissance égale, pour que le fond ne fasse pas de trou.
func _sauter_le_vide(premier: AudioStreamPlayer, flux: AudioStream, coupe: Dictionary) -> void:
	var fondu := float(coupe.get("fondu_s", 0.6))
	var debut := float(coupe.get("a_s", 0.0)) - fondu / 2.0
	var volume := float(_fiche.get("voix_db", 3.0))
	var second := _lecteur_de_voix(flux)
	var animation := second.create_tween()
	_voix_tweens.append(animation)
	animation.tween_interval(maxf(debut * allure, 0.001))
	animation.tween_callback(second.play.bind(debut + float(coupe.get("saut_s", 0.0))))
	animation.tween_method(func(part: float):
		if is_instance_valid(premier):
			premier.volume_db = volume + linear_to_db(maxf(cos(part * PI / 2.0), 0.001))
		second.volume_db = volume + linear_to_db(maxf(sin(part * PI / 2.0), 0.001)),
		0.0, 1.0, maxf(fondu * allure, 0.001))
	animation.tween_callback(func():
		if is_instance_valid(premier):
			premier.queue_free())


# Sans position : la voix emplit tout. Sur "Master" : le réglage général du
# joueur s'applique.
func _lecteur_de_voix(flux: AudioStream) -> AudioStreamPlayer:
	var lecteur := AudioStreamPlayer.new()
	lecteur.stream = flux
	lecteur.volume_db = float(_fiche.get("voix_db", 3.0))
	lecteur.finished.connect(lecteur.queue_free)
	add_child(lecteur)
	_voix.append(lecteur)
	return lecteur


## Mort ou remise à zéro : la voix s'éteint vite et le reste retrouve son
## volume. (En quittant la carte, ses lecteurs partent avec elle.)
func _taire_la_voix() -> void:
	for animation in _voix_tweens:
		if animation.is_valid():
			animation.kill()
	_voix_tweens.clear()
	for lecteur in _voix:
		if not is_instance_valid(lecteur):
			continue
		if not lecteur.playing:
			lecteur.queue_free()
			continue
		var fondu: Tween = lecteur.create_tween()
		fondu.tween_property(lecteur, "volume_db", -60.0, EXTINCTION_S)
		fondu.tween_callback(lecteur.queue_free)
	_voix.clear()
	for baisse in _baisses:
		var retour := create_tween()
		retour.tween_property(baisse[1], "volume_db", 0.0, EXTINCTION_S)
		retour.tween_callback(_retirer_l_effet.bind(baisse[0], baisse[1]))


## Pendant chaque phrase, le reste se tait presque. Un effet ajouté à chaque
## bus : les volumes réglés par le joueur ne sont pas touchés.
func _baisser_le_reste() -> void:
	var phrases: Array = _fiche.get("phrases_s", [])
	for nom in ["Musique", "Bruitages", "Ambiance"]:
		var bus := AudioServer.get_bus_index(nom)
		if bus < 0 or phrases.is_empty():
			continue
		var effet := AudioEffectAmplify.new()
		AudioServer.add_bus_effect(bus, effet)
		var animation := create_tween()
		_voix_tweens.append(animation)
		var passe := 0.0
		for phrase: Array in phrases:
			animation.tween_interval(maxf((phrase[0] - 0.3 - passe) * allure, 0.001))
			animation.tween_property(effet, "volume_db", float(_fiche.get("baisse_db", -11.0)), 0.3 * allure)
			animation.tween_interval((phrase[1] - phrase[0]) * allure)
			animation.tween_property(effet, "volume_db", 0.0, 1.0 * allure)
			passe = phrase[1] + 1.0
		_baisses.append([nom, effet])
		animation.tween_callback(_retirer_l_effet.bind(nom, effet))


func _retirer_l_effet(nom: String, effet: AudioEffect) -> void:
	var bus := AudioServer.get_bus_index(nom)
	for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, i) == effet:
			AudioServer.remove_bus_effect(bus, i)
