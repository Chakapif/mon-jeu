extends Node3D
## =============================================================================
## combat_final.gd — Le combat contre le Sorcier, du portail noir à l'arme
## =============================================================================
## Créé par main.gd quand le système « boss_final » est allumé. Il décide de tout
## l'enchaînement et ne dessine rien lui-même :
##
##   DUEL          on se bat jusqu'à la barrière suivante (80, 60, 40, 20, 0 %)
##   BARRIERE      il incante, chrono de 3 minutes ; l'arche d'un esprit s'allume. Aucun
##                 chemin jusqu'à elle, même en dashant : c'est perdu. Tomber en y allant tue
##   PLATEFORME    le miniboss, puis l'autel (l'élément et son bonus)
##   RETOUR        l'élément se pose, la barrière jaunit et éclate : parer
##   A_TERRE       10 s pour frapper librement, puis DUEL
##   DERNIER_DUEL  les cinq posés, 1 % de vie : 10 s à l'y garder, sinon il explose
##   FIN           les cinq esprits le font exploser, le Néant avec lui ; on se retrouve
##                 devant le portail, avec le coffre du Néant et ses six armes
##
## Chrono fini : un élément posé, au hasard, est détruit et il regagne un cinquième
## de vie ; sans élément, on meurt. Le compte est dans regles_combat.gd, les nombres
## dans ossature.json. La plateforme et le fantôme d'un module sont chargés dès que
## leur scène existe.
##
## On entre à tout niveau (« portail.niveau_min » : 1), et rien ne prévient. Quitter le
## jeu avant la fin compte comme une mort (« quitter_tue » dans sauvegarde.gd) : on se relève
## au château, la quête d'avant le combat à refaire, rien d'autre de perdu. Un essai
## par commande, « Invincible » (F1) et /immortel n'y risquent rien.

signal etape_changee(etape: Etape)
signal element_pose(element: String)
signal element_detruit(element: String)
## Le combat est fini : gagné, perdu ou arrêté.
signal termine(gagne: bool)

enum Etape { DEHORS, DUEL, BARRIERE, PLATEFORME, RETOUR, A_TERRE, DERNIER_DUEL, FIN }

const ETAPE_DU_PORTAIL := "16_les_cinq_prisonniers/portail"  # deroulement.gd, cle_de_l_etape()
const Regles := preload("res://scripts/boss_final/ossature/regles_combat.gd")
const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Barriere := preload("res://scripts/boss_final/ossature/barriere_neant.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const Place := preload("res://scripts/boss_final/ossature/place_du_portail.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const Bonus := preload("res://scripts/boss_final/ossature/bonus_elements.gd")
const PlateformeSimple := preload("res://scripts/boss_final/ossature/plateforme_simple.gd")
const SorcierSimple := preload("res://scripts/boss_final/ossature/sorcier_simple.gd")
const MortDuSorcier := preload("res://scripts/boss_final/ossature/mort_du_sorcier.gd")
const CoffreDuNeant := preload("res://scripts/boss_final/ossature/coffre_du_neant.gd")
const ArmeNeant := preload("res://scripts/boss_final/ossature/arme_neant.gd")
const Ecran := preload("res://scripts/boss_final/ossature/ecran_combat.gd")
const EssaiMJ := preload("res://scripts/boss_final/ossature/essai_mj.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const PasserLaScene := preload("res://scripts/passer_la_scene.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const EcranDePassage := preload("res://scripts/ecran_de_passage.gd")
const LectureDeFond := preload("res://scripts/lecture_de_fond.gd")
const SCENE_PLATEFORME := "res://scenes/boss_final/%s/plateforme.tscn"
const SCENE_SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const CLE_VAGUES := &"boss_final"
const CLE_ARMES := "armes_du_neant"  # dans le « compte » de la sauvegarde
const COFFRE_D_ESSAI_M := 60.0       # parti plus loin que ça, il disparaît

var etape := Etape.DEHORS
var regles := Regles.new()
var joueurs: Array = []
var chrono := 0.0
## Vrai : toujours des mannequins, même si la vraie plateforme existe (tests).
var mannequins := false
## Commande /chrono : le temps ne passe plus.
var chrono_arrete := false
## Le temps est fini, et l'esprit nous renvoie : on le regarde faire.
var _renvoi := false
## Une seule attaque du Sorcier, en boucle, seul (/boucle, essai_mj.gd) : au plancher, il
## reprend sa vie au lieu de changer de phase ; le sol tombe, puis la dalle se refait entière
## (« entrainement » d'ossature.json). Vide : le vrai combat.
var entrainement := ""

var portail: Passage          # le portail noir de l'île
var dalle: Dalle
var sorcier: SorcierCombat
var barriere: Barriere
var fantomes: Fantomes
var bonus: Bonus
var punitions: Punitions
var plateforme: PlateformeElement
var passage: Passage          # celui qui mène à l'esprit suivant : son arche, sur la dalle
var ecran: Ecran          # le temps qui reste, et la phrase de la fin
var passage_coupe := false    # plus aucun chemin jusqu'à lui : le combat se termine
var essai: EssaiMJ
var coffre: CoffreDuNeant     # la récompense, sur l'île
## Où l'on revient, sur l'île.
var sortie: Transform3D

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")
var _temps := 0.0        # ce qui reste de l'étape en cours, si elle a une durée
var _tour := 0           # change à chaque étape : une attente dépassée ne fait rien
var _soin := 0.0         # ce qu'il reprend par seconde pendant le dernier assaut
var _soin_du := 0.0      # le reste, moins d'un point de vie
var _surveille := 0.0
var _rappel := 0.0
var _partis := []        # ceux qui ont eu du sol sous les pieds depuis que l'arche est allumée
var _chemin_cherche := false
var _deja_gagne := false # le portail reste fermé jusqu'à la prochaine victoire
var _lectures := {}      # élément -> sa plateforme, lue d'avance (lecture_de_fond.gd)


func _init() -> void:
	name = "BossFinal"
	add_to_group("boss_final")


func _ready() -> void:
	PasserLaScene.proposer(self)
	add_child(ArmeNeant.new())
	bonus = Bonus.new()
	add_child(bonus)
	essai = EssaiMJ.new(self)
	add_child(essai)
	ecran = Ecran.new(_reglages["ecran"])
	add_child(ecran)
	essai.vaincu.connect(func() -> void: _recommencer_la_phase.call_deferred())
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv)


func _exit_tree() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage.pv_change.is_connected(_sur_pv):
		personnage.pv_change.disconnect(_sur_pv)
	_rendre_le_ciel()


func en_cours() -> bool:
	return etape != Etape.DEHORS


# --- Le portail noir ------------------------------------------------------------

## Ouvert après la victoire sur le dragon volant, tant que les îles sont là ; pendant l'histoire,
## à partir de sa quête (« portail_noir », data/horloge_du_monde.json).
func _surveiller_le_portail() -> void:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	var victoire: bool = evenement != null and evenement.victoire()
	_deja_gagne = _deja_gagne and victoire and not _l_histoire_l_attend()
	# Tant que l'histoire n'y envoie pas, y entrer commencerait ce combat trop tôt.
	var voulu: bool = victoire and not _deja_gagne and _iles_la(iles) and not HorlogeDuMonde.lieu_retenu(self, "portail_noir")
	if voulu and portail == null:
		var fiche: Dictionary = _reglages["portail"]
		portail = Passage.new()
		portail.name = "PortailNoir"
		portail.couleur = Dalle.VIOLET.darkened(0.75)
		portail.largeur = float(fiche["largeur"])
		portail.hauteur = float(fiche["hauteur"])
		portail.colonne = Vector2(float(fiche["colonne_hauteur"]), float(fiche["colonne_rayon"]))
		add_child(portail)
		portail.global_transform = Place.trouver(iles)
		portail.traverse.connect(func(_joueur: Node3D) -> void: entrer())
		portail.ouvrir()
		Punitions.noter("portail noir ouvert")
	elif not voulu and portail != null and not en_cours():
		portail.queue_free()
		portail = null
	if portail != null and not en_cours():
		portail.verrouille = not _assez_fort()


# Le Sorcier battu avant que l'histoire en parle, puis l'étape du portail : il se rouvre pour elle.
func _l_histoire_l_attend() -> bool:
	if not _deja_gagne or en_cours():
		return false
	var histoire: Node = load("res://scripts/histoire/histoire.gd").ici(self)
	return histoire != null and histoire.deroulement != null and histoire.deroulement.cle_de_l_etape() == ETAPE_DU_PORTAIL


# Construites ne suffit pas : cachées par l'évènement, elles n'ont pas de sol.
static func _iles_la(iles: Node3D) -> bool:
	return iles != null and iles.presentes and iles.is_visible_in_tree() and iles.can_process()


func _assez_fort() -> bool:
	return get_node("/root/Joueur").personnage.obtenir_niveau() >= int(_reglages["portail"]["niveau_min"]) \
		or _invincible()


# --- Quitter, c'est mourir ------------------------------------------------------

# La sauvegarde porte la marque tant qu'on peut perdre. Une fois le Sorcier vaincu, on
# ne risque plus rien.
func _tenir_la_marque() -> void:
	var sauvegarde := get_node("/root/Sauvegarde")
	var risque := en_cours() and etape != Etape.FIN and not essai.en_essai and not _sans_risque()
	if sauvegarde.quitter_tue == risque:
		return
	sauvegarde.quitter_tue = risque
	sauvegarde.demander_sauvegarde()
	Punitions.noter("quitter le jeu %s" % ("compte maintenant comme une mort" if risque else "ne coûte plus rien"))


# « Invincible », /immortel (immortel.gd), ou là où mourir ne fait rien perdre (retour_sur.gd).
func _sans_risque() -> bool:
	return _invincible() or get_node("/root/Joueur").personnage.immortel \
		or get_tree().get_first_node_in_group("mort_gratuite") != null


# La case « Invincible » de F1.
func _invincible() -> bool:
	return get_tree().get_nodes_in_group("joueur").any(func(joueur: Node) -> bool:
		return joueur.has_node("StatsVitales") and joueur.get_node("StatsVitales").invincible)


# Le jeu avait été quitté en plein combat : on le dit dès que la carte se voit.
func _dire_la_mort_en_quittant() -> void:
	var sauvegarde := get_node("/root/Sauvegarde")
	if not sauvegarde.mort_en_quittant or get_tree().get_first_node_in_group("prechauffage") != null:
		return
	sauvegarde.mort_en_quittant = false
	for joueur in get_tree().get_nodes_in_group("joueur"):
		joueur.get_node("Ciblage").message(_reglages["portail"]["texte_quitte"], float(_reglages["portail"]["message_s"]))


# --- Entrer, sortir -------------------------------------------------------------

## Tous les joueurs passent dans le Néant, au tout début du combat.
func entrer() -> void:
	if en_cours():
		return
	var abri: Node = get_tree().get_first_node_in_group("retour_sur")
	if abri != null and not essai.en_essai:
		abri.lever("vrai combat final")
	regles.aller_a(0)
	_preparer()
	_poser_sur_la_dalle()
	_duel()
	EcranDePassage.pendant(dalle, get_viewport().get_camera_3d())


# La dalle, le Sorcier et tout ce qui dure le temps du combat, d'après regles.poses.
func _preparer() -> void:
	joueurs = get_tree().get_nodes_in_group("joueur").filter(OutilsJoueur.vivant)
	if not en_cours():
		# On ressort devant le portail, pas dedans.
		sortie = joueurs[0].global_transform if portail == null \
			else portail.global_transform.translated_local(Vector3(0.0, 0.2, -3.0))
	var vagues := get_tree().get_first_node_in_group("vagues")
	if vagues != null:
		vagues.retenir_fin(CLE_VAGUES)
	dalle = Dalle.new()
	dalle.name = "Neant"
	add_child(dalle)
	dalle.global_position = _point(_reglages["lieu"]["neant"])
	punitions = Punitions.new()
	punitions.name = "Punitions"
	dalle.add_child(punitions)
	bonus.suivre(joueurs)
	fantomes = Fantomes.new()
	fantomes.joueurs = joueurs
	fantomes.mannequins = mannequins
	dalle.add_child(fantomes)
	if not mannequins and ResourceLoader.exists(SCENE_SORCIER):
		sorcier = (load(SCENE_SORCIER) as PackedScene).instantiate()
	else:
		sorcier = SorcierSimple.new()
	dalle.add_child(sorcier)
	sorcier.preparer(joueurs, maxi(roundi(ExamenDegats.vie_pour(self, float(_reglages["sorcier"]["morceau_s"]),
		ReglagesBossFinal.SORCIER) / _part_par_phase()), 10), punitions)
	sorcier.au_plancher.connect(_sur_plancher)
	if sorcier.has_signal("sol_efface"):
		sorcier.sol_efface.connect(_sur_sol_efface)
	sorcier.fin_gagnee = gagner
	barriere = Barriere.new()
	dalle.add_child(barriere)
	for element: String in regles.poses:
		_garnir(element)
	_mettre_a_jour()
	sorcier.grandir(regles.taille())


## Arrête tout, sans gagner. [param ramener] : faux après une mort, le jeu a déjà
## remis le joueur au départ.
func arreter(ramener := true) -> void:
	if en_cours():
		_demonter(ramener)
		termine.emit(false)


func _demonter(ramener := true) -> void:
	_passer_a(Etape.DEHORS)
	_retirer_la_plateforme()
	bonus.tout_retirer()
	_rendre_le_ciel()
	chrono_arrete = false
	entrainement = ""
	passage = null
	_proteger(false)
	dalle.queue_free()
	dalle = null
	sorcier = null
	var vagues := get_tree().get_first_node_in_group("vagues")
	if vagues != null:
		vagues.liberer_fin(CLE_VAGUES)
	for joueur in joueurs:
		if ramener and not essai.en_essai and OutilsJoueur.vivant(joueur):
			OutilsJoueur.poser(joueur, sortie)
	joueurs = []
	essai.finir()


# --- Les étapes -----------------------------------------------------------------

func _duel() -> void:
	_passer_a(Etape.DUEL)
	if "entrainement" in sorcier:
		sorcier.entrainement = entrainement
	if not mannequins and not regles.complet():
		_lire_d_avance(regles.suivant())  # le temps du duel suffit largement
	sorcier.touchable = true
	sorcier.se_battre()
	fantomes.activer(true)


# En boucle seulement : quelques secondes après, tout repart d'une dalle entière, le joueur
# dessus. Une chute, elle, relance l'essai tout de suite (essai_mj.gd, /immortel allumé).
func _sur_sol_efface(attaque: String, part: float) -> void:
	if entrainement == "":
		return
	var tour := _tour
	var attendre := float(_reglages["entrainement"]["dalle_refaite_s"])
	get_tree().create_timer(attendre, false, true).timeout.connect(func() -> void:
		if tour != _tour or entrainement == "" or not en_cours():
			return
		Punitions.noter("entraînement « %s » : %.0f %% de la dalle effacée, la dalle est refaite entière" % [attaque, part * 100.0])
		_recommencer(regles.poses.duplicate()))


func _sur_plancher() -> void:
	if entrainement != "" and etape == Etape.DUEL:
		Punitions.noter("entraînement « %s » : le Sorcier à son plancher reprend sa vie, la phase ne change pas" % entrainement)
		get_node("/root/Debug").annoncer_soin(sorcier.personnage, "entraînement")
		sorcier.personnage.restaurer_tout()
		return
	if etape == Etape.DUEL or etape == Etape.A_TERRE:
		_dresser_la_barriere.call_deferred()


func _dresser_la_barriere() -> void:
	if etape != Etape.DUEL and etape != Etape.A_TERRE:
		return
	_passer_a(Etape.BARRIERE)
	_barrer()
	chrono = float(_reglages["combat"]["chrono_s"])
	_ouvrir_le_passage()


# Derrière sa barrière, il ne craint rien et n'attaque plus.
func _barrer() -> void:
	sorcier.touchable = false
	sorcier.incanter()
	barriere.global_position = sorcier.global_position  # au milieu, ou à côté du trou qui y est
	fantomes.activer(false)
	barriere.dresser(regles.taille())


# L'arche de l'esprit suivant s'allume. Le mannequin n'en a pas : un simple portail s'ouvre.
func _ouvrir_le_passage() -> void:
	_fermer_le_passage()
	_partis.clear()
	_chemin_cherche = false
	passage_coupe = false
	var element := regles.suivant()
	if "arches" in sorcier:
		passage = sorcier.arches.allumer(element)
		if not passage.traverse.is_connected(_sur_passage):
			passage.traverse.connect(_sur_passage)
		for joueur in joueurs.filter(OutilsJoueur.vivant):
			sorcier.noter("arche %s allumée, %s" % [element, sorcier.arches.acces(element, joueur.global_position,
				OutilsJoueur.elan_du_dash(joueur, INF))])
		return
	passage = Passage.new()
	passage.name = "Passage"
	passage.couleur = Color(_reglages["couleurs"][element])
	passage.lieu = element
	dalle.add_child(passage)
	var lieu := dalle.lieu(element)
	passage.global_transform = Transform3D(Basis.looking_at(lieu - dalle.global_position), lieu)
	passage.traverse.connect(_sur_passage)
	passage.ouvrir()


func _sur_passage(_joueur: Node3D) -> void:
	_aller_a_la_plateforme.call_deferred()


# Une fois, quand chacun s'est posé : derrière sa barrière, le Sorcier ne casse plus rien. Un seul
# joueur qui peut encore passer suffit, il emmène les autres.
func _chercher_un_chemin() -> void:
	if etape != Etape.BARRIERE or passage == null:
		return
	for joueur in _vivants():
		if joueur.is_on_floor() and not joueur in _partis:
			_partis.append(joueur)
	if _chemin_cherche or not "arches" in sorcier or not _vivants().all(func(joueur: Node3D) -> bool: return joueur in _partis):
		return
	_chemin_cherche = true
	var element := regles.suivant()
	if not _vivants().any(func(joueur: Node3D) -> bool:
			return sorcier.arches.chemin_possible(element, joueur.global_position, OutilsJoueur.plus_long_saut(joueur))):
		_perdre_le_passage()


# Il a laissé casser son chemin. Une phrase le dit, et il voit l'arche allumée hors d'atteinte, elle
# s'éteint et se brise, et le Sorcier explose.
func _perdre_le_passage() -> void:
	passage_coupe = true
	var tour := _tour
	var fiche: Dictionary = _reglages["passage_coupe"]
	ecran.dire(_reglages["ecran"]["phrases"]["passage"])
	Punitions.noter("passage coupé : aucun chemin jusqu'à l'arche %s, le combat est perdu" % regles.suivant())
	for joueur in _vivants():
		_montrer(joueur, passage.global_position, float(fiche["regarde_s"]))
	await _attendre(float(fiche["regarde_s"]))
	if tour != _tour:
		return
	passage.briser(float(fiche["arche_s"]))
	await _attendre(float(fiche["arche_s"]))
	if tour != _tour:
		return
	for joueur in _vivants():
		_montrer(joueur, sorcier.global_position, float(fiche["explose_s"]) / 2.0)
	var gonfle := create_tween()
	gonfle.tween_method(sorcier.menacer, 0.0, 1.0, float(fiche["explose_s"]))
	await gonfle.finished
	if tour != _tour:
		return
	_faire_eclater_la_barriere("passage coupé")


# La vue se tourne vers ce point, comme pour la mort du Sorcier.
func _montrer(joueur: Node3D, point: Vector3, duree: float) -> void:
	var vers := point - joueur.global_position
	var vue: Node3D = joueur.camera_rig
	vue.create_tween().set_trans(Tween.TRANS_SINE).tween_property(vue, "rotation:y",
		vue.rotation.y + angle_difference(vue.rotation.y, atan2(vers.x, vers.z) + PI), duree)


func _fermer_le_passage() -> void:
	if passage == null:
		return
	if "arches" in sorcier:
		sorcier.arches.fermer_les_passages("franchie" if etape == Etape.PLATEFORME else "étape %s" % str(Etape.keys()[etape]).to_lower())
	else:
		passage.queue_free()
	passage = null


func _aller_a_la_plateforme() -> void:
	if etape != Etape.BARRIERE:
		return
	var element := regles.suivant()
	_passer_a(Etape.PLATEFORME)
	_fermer_le_passage()
	_rendre_le_ciel()
	if not mannequins and ResourceLoader.exists(SCENE_PLATEFORME % element):
		_lire_d_avance(element).attendre()
		plateforme = (load(SCENE_PLATEFORME % element) as PackedScene).instantiate()
	else:
		plateforme = PlateformeSimple.new()
	plateforme.element = element
	plateforme.position = _lieu_de_plateforme(element)
	plateforme.autel_touche.connect(_sur_autel)
	plateforme.a_dire.connect(ecran.dire)
	add_child(plateforme)
	for joueur in _vivants():
		joueur.get_node("Ciblage").perdre()
		OutilsJoueur.poser(joueur, plateforme.arrivee())
	plateforme.demarrer(joueurs, regles.poses.duplicate())
	_montrer_le_neant(false)
	EcranDePassage.pendant(plateforme, get_viewport().get_camera_3d())


# Les fichiers de cette plateforme, lus pendant qu'on se bat encore ; sa scène, en y arrivant.
func _lire_d_avance(element: String) -> LectureDeFond:
	if not _lectures.has(element):
		_lectures[element] = LectureDeFond.pour(self, element)
	return _lectures[element]


func _sur_autel(_element: String) -> void:
	if etape == Etape.PLATEFORME and not _renvoi:
		_revenir_avec_l_element.call_deferred()


func _revenir_avec_l_element() -> void:
	if etape != Etape.PLATEFORME:
		return
	var element := regles.suivant()
	_passer_a(Etape.RETOUR)
	plateforme.arreter()
	_retirer_la_plateforme()
	bonus.donner(element)
	_poser_sur_la_dalle()
	var tour := _tour
	await _attendre(float(_reglages["combat"]["retour_s"]))
	if tour != _tour:
		return
	regles.poser(element)
	dalle.poser(element)
	element_pose.emit(element)
	sorcier.elements = regles.poses
	sorcier.grandir(regles.taille(), float(_reglages["sorcier"]["grandit_en_s"]))
	await _attendre(float(_reglages["combat"]["pose_s"]))
	if tour != _tour:
		return
	var annonce := float(_reglages["combat"]["explosion_annonce_s"])
	barriere.jaunir(annonce)
	await _attendre(annonce)
	if tour != _tour:
		return
	_exploser(element)


# La même explosion à chaque fois. L'esprit de l'élément qu'on vient de poser n'aide
# pas encore : ratée, c'est toujours une grosse erreur.
func _exploser(element: String) -> void:
	barriere.eclater(float(_reglages["dalle"]["diametre"]) / 2.0)
	for joueur in _vivants():
		if OutilsJoueur.combat(joueur).bloque_le_coup():
			Punitions.noter("explosion parée")
			punitions.payer_la_parade(joueur, element, "explosion", "barriere")
		else:
			punitions.appliquer(joueur, element, "explosion", "barriere")
	if not _vivants().is_empty():
		fantomes.ajouter(element, dalle.lieu(element))
		_mettre_a_jour()
		if regles.complet():
			_dernier_duel()
		else:
			_a_terre()


func _a_terre() -> void:
	_passer_a(Etape.A_TERRE)
	_temps = float(_reglages["combat"]["a_terre_s"])
	sorcier.touchable = true
	sorcier.tomber()
	fantomes.activer(true)


## Le Sorcier a fini son sort.
func _chrono_fini() -> void:
	var phrases: Dictionary = _reglages["ecran"]["phrases"]
	ecran.dire(phrases["chrono"] if plateforme == null else phrases.get("chrono_" + plateforme.element, phrases["chrono"]))
	if plateforme != null:
		chrono = 0.0  # l'écran reste à 0:00 tant que l'esprit nous renvoie
		_renvoi = true
		var secondes := plateforme.renvoyer()
		if secondes > 0.0:
			var tour := _tour
			await _attendre(secondes)
			if tour != _tour:
				return
		_renvoi = false
		_retirer_la_plateforme()
		_poser_sur_la_dalle()
	_fermer_le_passage()
	punitions.tout_lever()
	var perdu := regles.echouer()
	Punitions.noter("chrono fini, élément détruit : %s" % (perdu if perdu != "" else "aucun, mort"))
	if perdu == "":
		_faire_eclater_la_barriere("chrono fini")
		return
	punitions.voix.dire(perdu, "detruit", 1)  # sa dernière phrase, coupée net
	dalle.retirer(perdu)
	bonus.retirer(perdu)
	fantomes.retirer(perdu)
	element_detruit.emit(perdu)
	_mettre_a_jour()
	get_node("/root/Debug").annoncer_soin(sorcier.personnage, "vie reprise")
	sorcier.personnage.definir_pv(_pv(regles.fin()))
	sorcier.grandir(regles.taille(), float(_reglages["sorcier"]["grandit_en_s"]))
	# Déjà derrière sa barrière : elle se redresse aussitôt, avec un nouveau chrono.
	_passer_a(Etape.BARRIERE)
	_barrer()
	chrono = float(_reglages["combat"]["chrono_s"])
	_ouvrir_le_passage()


# Plus d'esprit à perdre, ou plus de passage : sa barrière éclate et personne n'y survit.
func _faire_eclater_la_barriere(cause: String) -> void:
	_passer_a(Etape.BARRIERE)
	passage = null
	chrono = INF
	barriere.eclater(float(_reglages["dalle"]["diametre"]) / 2.0)
	for joueur in _vivants():
		Punitions.annoncer(sorcier, cause)
		OutilsJoueur.combat(joueur).tuer(true)
	# Qui ne peut pas mourir (/immortel) resterait là, sans arche ni chrono : il refait le duel.
	var tour := _tour
	await _attendre(float(_reglages["passage_coupe"]["repit_s"]))
	if tour == _tour and not _vivants().is_empty():
		Punitions.noter("il ne peut pas mourir : le duel recommence, dalles entières")
		_recommencer(regles.poses.duplicate())


# --- Le dernier assaut et la fin --------------------------------------------------

# Il est à 1 % et se soigne sans arrêt : chaque coup l'y ramène, jamais plus bas. S'il
# remonte trop, ou s'il n'y est pas à la fin, il explose.
func _dernier_duel() -> void:
	_passer_a(Etape.DERNIER_DUEL)
	var fiche: Dictionary = _reglages["assaut"]
	_temps = float(fiche["duree_s"])
	# Autant qu'il faut de dégâts pour réussir un examen de cette durée.
	_soin = ExamenDegats.seuil_pour(self, _temps, ReglagesBossFinal.SORCIER) / _temps * float(fiche["soin"])
	_soin_du = 0.0
	sorcier.plancher = _pv(float(fiche["garde_a"]))
	sorcier.barre_pleine = _pv(float(fiche["explose_a"]))
	get_node("/root/Debug").annoncer_soin(sorcier.personnage, "dernier assaut")
	sorcier.personnage.definir_pv(sorcier.plancher)
	sorcier.touchable = true
	sorcier.menacer(0.0)
	sorcier.se_battre()
	fantomes.activer(true)


func _tenir_l_assaut(delta: float) -> void:
	_temps -= delta
	_soin_du += _soin * delta
	var points := int(_soin_du)
	_soin_du -= points
	get_node("/root/Debug").annoncer_soin(sorcier.personnage, "dernier assaut")
	sorcier.personnage.modifier_pv(points)
	var avance := inverse_lerp(sorcier.plancher, sorcier.barre_pleine, sorcier.personnage.obtenir_pv())
	sorcier.menacer(clampf(avance, 0.0, 1.0))
	if avance >= 1.0:
		_exploser_pour_de_bon("il est remonté trop haut")
	elif _temps <= 0.0 and avance > float(_reglages["assaut"]["tenu_a"]):
		_exploser_pour_de_bon("il n'était pas à 1 % à la fin")
	elif _temps <= 0.0:
		Punitions.noter("dernier assaut tenu")
		_finir()


# Rien ne pare cette explosion. Qui ne peut pas mourir (essai) recommence l'assaut.
func _exploser_pour_de_bon(pourquoi: String) -> void:
	Punitions.noter("dernier assaut perdu : %s (%.1f %% de vie)" % [pourquoi, 100.0 * _part_de_vie()])
	ecran.dire(_reglages["ecran"]["phrases"]["assaut"])
	_passer_a(Etape.BARRIERE)
	chrono = INF
	var tour := _tour
	sorcier.touchable = false
	sorcier.cesser()
	sorcier.menacer(-1.0)
	fantomes.activer(false)
	barriere.eclater(float(_reglages["dalle"]["diametre"]) / 2.0)
	for joueur in _vivants():
		Punitions.annoncer(sorcier, "explosion du dernier assaut")
		OutilsJoueur.combat(joueur).tuer(true)
	await _attendre(float(_reglages["assaut"]["repit_s"]))
	if tour == _tour and not _vivants().is_empty():
		_dernier_duel()


func _part_de_vie() -> float:
	return float(sorcier.personnage.obtenir_pv()) / sorcier.personnage.obtenir_pv_max()


## Le combat finit ici, gagné, où qu'en soit l'étape (/kill). Depuis la plateforme d'un
## esprit, le Sorcier n'est pas là : c'est l'esprit que l'on tue.
func gagner() -> void:
	if not en_cours() or etape == Etape.FIN or etape == Etape.PLATEFORME:
		return
	_fermer_le_passage()
	barriere.effacer()
	chrono = INF
	_finir()


# Tenu : les cinq esprits le font exploser, et le Néant avec lui (mort_du_sorcier.gd).
# L'arme est due dès maintenant : quitter le jeu pendant la scène ne la perd pas.
func _finir() -> void:
	_passer_a(Etape.FIN)
	sorcier.menacer(-1.0)
	sorcier.touchable = false
	sorcier.cesser()
	for joueur in _vivants():
		joueur.get_node("Ciblage").perdre()  # sa barre de vie, vide, ne reste pas à l'écran
	fantomes.activer(false)
	punitions.tout_lever()
	_proteger(true)
	if not essai.en_essai:
		_devoir_des_armes(1)
	var scene := MortDuSorcier.new(self)
	add_child(scene)
	if not await scene.jouer():
		return
	# L'écran est blanc : on change de monde.
	var pour_de_vrai := not essai.en_essai
	_deja_gagne = pour_de_vrai
	_demonter()
	_briser_le_portail()
	_mener_au_coffre(not pour_de_vrai)
	scene.eclaircir()
	termine.emit(true)
	if pour_de_vrai:
		get_node("/root/Sauvegarde").demander_sauvegarde()
	PasserLaScene.fin(self)


## Pour passer_la_scene.gd. Le retour avec un élément n'en est pas une : son explosion se pare.
func scene_a_passer() -> String:
	return "la mort du Sorcier" if etape == Etape.FIN else ""


# Pendant la scène, rien ne peut lui enlever de vie.
func _proteger(oui: bool) -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	personnage.plancher_pv = personnage.obtenir_pv() if oui else (EssaiMJ.PLANCHER if essai.en_essai else 0)


# Il éclate derrière le joueur. S'il devait se rouvrir, ce serait un autre.
func _briser_le_portail() -> void:
	if portail == null or essai.en_essai or not _deja_gagne:
		return
	var brise := portail
	portail = null
	brise.name = "PortailBrise"
	brise.briser(float(_reglages["fin"]["portail_s"]))


# --- Le coffre du Néant -----------------------------------------------------------

# Combien d'armes sont dues. Gardé dans le « compte » : ni la mort ni un redémarrage ne
# les effacent.
func _armes_dues() -> int:
	return int(get_node("/root/Sauvegarde").compte.get(CLE_ARMES, 0))


func _devoir_des_armes(de_plus: int) -> void:
	var sauvegarde := get_node("/root/Sauvegarde")
	sauvegarde.compte[CLE_ARMES] = maxi(_armes_dues() + de_plus, 0)
	if sauvegarde.compte[CLE_ARMES] == 0:
		sauvegarde.compte.erase(CLE_ARMES)
	sauvegarde.demander_sauvegarde()


# Devant le portail noir, tant qu'une arme est due et que les îles sont là.
func _surveiller_le_coffre() -> void:
	if en_cours():
		return
	if is_instance_valid(coffre) and coffre.factice:
		if not get_tree().get_nodes_in_group("joueur").any(func(joueur: Node3D) -> bool:
				return joueur.global_position.distance_to(coffre.global_position) < COFFRE_D_ESSAI_M):
			_retirer_le_coffre()
		return
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	var voulu := _armes_dues() > 0 and _iles_la(iles)
	if voulu and not is_instance_valid(coffre):
		_poser_le_coffre(Place.du_coffre(iles, Place.trouver(iles)), false)
	elif not voulu and is_instance_valid(coffre):
		_retirer_le_coffre()


# Le combat gagné : le coffre est au sommet de l'île la plus haute, et le joueur devant lui.
# Sans les îles : à ses pieds pour un essai ; pour de vrai, l'arme attend qu'elles reviennent.
func _mener_au_coffre(factice: bool) -> void:
	_retirer_le_coffre()  # peut-être celui d'un essai d'avant
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	if _iles_la(iles):
		_poser_le_coffre(Place.du_coffre(iles, Place.trouver(iles)), factice)
		for joueur in get_tree().get_nodes_in_group("joueur").filter(OutilsJoueur.vivant):
			OutilsJoueur.poser(joueur, Place.face_au_coffre(coffre))
	elif factice:
		_poser_le_coffre(Place.devant(get_tree().get_first_node_in_group("joueur")), true)


func _poser_le_coffre(place: Transform3D, factice: bool) -> void:
	coffre = CoffreDuNeant.new()
	coffre.factice = factice
	add_child(coffre)
	coffre.global_transform = place
	coffre.vide.connect(_sur_coffre_vide.bind(factice))


func _sur_coffre_vide(factice: bool) -> void:
	coffre = null  # il s'efface tout seul
	if not factice:
		_devoir_des_armes(-1)


func _retirer_le_coffre() -> void:
	if is_instance_valid(coffre):
		coffre.queue_free()
	coffre = null


# --- Mort et chute --------------------------------------------------------------

# La mort suit la règle du jeu (retour_au_spawn.gd). Ici, tout s'arrête aussitôt, et
# le Néant disparaît quand l'écran est noir.
func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv > 0 or not en_cours():
		return
	_tour += 1
	set_physics_process(false)
	sorcier.touchable = false
	sorcier.cesser()
	fantomes.activer(false)
	punitions.tout_lever()
	if plateforme != null:
		plateforme.arreter()
	RetourAuSpawn.quand_sombre(self, func() -> void:
		set_physics_process(true)
		arreter(false), true)


func _surveiller_les_chutes() -> void:
	var ici: Vector3 = dalle.global_position
	for joueur in _vivants():
		if plateforme != null:
			# Chaque plateforme rattrape les siens ; ceci n'est qu'un filet.
			if joueur.global_position.y < plateforme.global_position.y - float(_reglages["filet"]):
				Punitions.noter_la_chute(joueur, "sous le monde « %s »" % plateforme.element, "reposé à l'arrivée")
				OutilsJoueur.poser(joueur, plateforme.arrivee())
		elif _emporte_par_le_demi_tour():
			continue  # au bord, son arc passe loin sous la dalle : il ne tombe pas, il est porté
		elif dalle.tombe(joueur.global_position):
			if etape == Etape.FIN:  # la scène ne punit plus personne
				OutilsJoueur.poser(joueur, dalle.rattrapage(joueur.global_position))
			elif "air" in regles.poses and not (etape == Etape.BARRIERE and joueur in _partis):
				Punitions.noter_la_chute(joueur, "de la dalle", "l'Esprit du vent le repose au bord")
				OutilsJoueur.poser(joueur, dalle.rattrapage(joueur.global_position))
				punitions.appliquer(joueur, "air", "bord", "neant")
			else:
				_tomber_dans_le_vide(joueur)
		elif joueur.global_position.distance_to(ici) > float(_reglages["lieu"]["nuit_rayon"]):
			Punitions.noter_la_chute(joueur, "trop loin du Néant", "reposé sur la dalle")
			OutilsJoueur.poser(joueur, dalle.arrivee())


# C'est la mort. Mais s'il ne peut pas mourir (/immortel, « Invincible »), il tomberait jusqu'à la
# carte et le combat continuerait sans lui : il revient sur la dalle, avec la vie qui lui reste.
func _tomber_dans_le_vide(joueur: Node3D) -> void:
	var depuis := joueur.global_position
	Punitions.annoncer("neant", sorcier.nom_de_la_chute(joueur))
	Punitions.noter_la_chute(joueur, "de la dalle", "le vide tue")
	OutilsJoueur.combat(joueur).tuer(true)
	if not OutilsJoueur.vivant(joueur) or essai.en_essai:
		return  # un essai recommence sa phase
	OutilsJoueur.poser(joueur, dalle.rattrapage(depuis))
	Punitions.noter_la_chute(joueur, "", "il ne peut pas mourir : remis sur la dalle")
	joueur.get_node("Ciblage").message(_reglages["portail"]["texte_chute"], float(_reglages["portail"]["message_s"]))


# Le Sorcier de l'ossature, lui, n'a pas de dalles qui se retournent.
func _emporte_par_le_demi_tour() -> bool:
	return "terrain" in sorcier and sorcier.terrain != null and sorcier.terrain.en_retournement


# --- Pour les essais ------------------------------------------------------------

## Le début de la phase [param numero] (1 à 6) : les éléments d'avant sont posés.
func aller_a_la_phase(numero: int) -> void:
	_replacer(numero - 1)
	if regles.complet():
		_dernier_duel()
	else:
		_duel()
	EcranDePassage.pendant(dalle, get_viewport().get_camera_3d())


func aller_a_la_plateforme(element: String) -> void:
	if not mannequins:
		await EcranDePassage.attendre(get_tree(), _lire_d_avance(element))
	_replacer(ReglagesBossFinal.ELEMENTS.find(element))
	_duel()
	get_node("/root/Debug").annoncer_soin(sorcier.personnage, "essai")
	sorcier.personnage.definir_pv(sorcier.plancher)
	_dresser_la_barriere()
	_aller_a_la_plateforme()


## Pose l'élément, ou le détruit s'il est là. Vrai s'il est posé maintenant. Le
## combat reprend au début de la phase qui correspond.
func basculer_element(element: String) -> bool:
	if element in regles.poses:
		regles.retirer(element)
	else:
		regles.poser(element)
	_recommencer(regles.poses.duplicate())
	return element in regles.poses


func _replacer(nombre: int) -> void:
	_recommencer_a_neuf(ReglagesBossFinal.ELEMENTS.slice(0, nombre))


func _recommencer_la_phase() -> void:
	# Plusieurs coups dans la même image : une seule reprise.
	if en_cours() and essai.en_essai and etape != Etape.FIN \
			and get_node("/root/Joueur").personnage.obtenir_pv() <= EssaiMJ.PLANCHER:
		# Dans un essai, c'est une mort : on le dit, partout où elle arrive.
		if entrainement != "":
			Punitions.noter("entraînement « %s » : le joueur est tombé ou à 1 point de vie, l'essai repart, la dalle est refaite entière" % entrainement)
		else:
			Punitions.noter("essai : plus qu'un point de vie %s, le duel recommence" % (
				"sur la plateforme « %s »" % plateforme.element if plateforme != null else "pendant l'étape %s" % Etape.keys()[etape]))
		ecran.dire(_reglages["ecran"]["phrases"]["tombe"])
		var vus: Array = sorcier.grands_vus() if sorcier.has_method("grands_vus") else []
		_recommencer(regles.poses.duplicate())
		if sorcier.has_method("reprendre_les_grands"):
			sorcier.reprendre_les_grands(vus)  # le grand sort qu'il n'a pas encore vu vient d'abord


func _recommencer(poses: Array) -> void:
	_recommencer_a_neuf(poses)
	if regles.complet():
		_dernier_duel()
	else:
		_duel()


# Le combat repart de zéro avec ces éléments, vie et mana pleines.
func _recommencer_a_neuf(poses: Array) -> void:
	var arrete := chrono_arrete
	if en_cours():
		_retirer_la_plateforme()
		bonus.tout_retirer()
		passage = null
		_proteger(false)
		dalle.free()
	regles.poses = poses
	_preparer()
	chrono_arrete = arrete
	get_node("/root/Debug").annoncer_soin(get_node("/root/Joueur").personnage, "essai")
	get_node("/root/Joueur").personnage.restaurer_tout()
	for joueur in joueurs:
		OutilsJoueur.relever(joueur)
	_poser_sur_la_dalle()


# --- Outils ---------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_surveille -= delta
	if _surveille <= 0.0:
		_surveille = 0.5
		_surveiller_le_portail()
		_surveiller_le_coffre()
		_tenir_la_marque()
		_dire_la_mort_en_quittant()
	_montrer_le_temps()
	if not en_cours():
		return
	match etape:
		Etape.A_TERRE:
			_temps -= delta
			if _temps <= 0.0:
				_duel()
		Etape.DERNIER_DUEL:
			_tenir_l_assaut(delta)
		Etape.BARRIERE, Etape.PLATEFORME:
			_chercher_un_chemin()
			if not chrono_arrete and not _renvoi and not passage_coupe:
				chrono -= delta
				_rappeler(delta)
				if chrono <= 0.0:
					_chrono_fini()
					return
	_surveiller_les_chutes()


# Ce qui reste, toujours à l'écran : on ne sort jamais d'ici sans avoir vu le temps passer.
func _montrer_le_temps() -> void:
	var textes: Dictionary = _reglages["ecran"]["temps"]
	match etape:
		Etape.BARRIERE, Etape.PLATEFORME:
			ecran.montrer_le_temps(textes["chrono"], chrono)
		Etape.A_TERRE:
			ecran.montrer_le_temps(textes["a_terre"], _temps)
		Etape.DERNIER_DUEL:
			ecran.montrer_le_temps(textes["assaut"], _temps)
		_:
			ecran.montrer_le_temps("", INF)


# Les dernières secondes s'entendent aussi, de plus en plus serrées.
func _rappeler(delta: float) -> void:
	var derniers := float(_reglages["combat"]["derniers_s"])
	if chrono > derniers or chrono <= 0.0:
		_rappel = 0.0
		return
	_rappel -= delta
	if _rappel > 0.0:
		return
	_rappel = lerpf(0.4, 2.0, chrono / derniers)
	var sons := get_node_or_null("/root/Sons")
	for joueur in _vivants():
		var haut: Vector3 = joueur.global_position + Vector3(randf_range(-15, 15), 30.0, randf_range(-15, 15))
		EffetsSorts.eclair(self, haut, haut + Vector3.DOWN * 12.0, "", null, "ennemi")
		if sons != null:
			sons.jouer("foudre_echo", joueur.global_position)


func _passer_a(nouvelle: Etape) -> void:
	_tour += 1
	_renvoi = false
	etape = nouvelle
	Punitions.noter("étape %s, posés : %s%s" % [Etape.keys()[etape], ", ".join(regles.poses),
		" (essai)" if essai.en_essai else ""])
	_tenir_la_marque()
	_cacher_les_cartes(en_cours())
	etape_changee.emit(etape)


# La minicarte (avec ce qui est écrit dessous) et la grande carte montreraient la
# forêt, et le combat laisse le moins possible à l'écran.
func _cacher_les_cartes(oui: bool) -> void:
	var minicarte := get_tree().get_first_node_in_group("zone_minimap")
	if minicarte != null:
		minicarte.visible = not oui
	var grande := get_tree().get_first_node_in_group("joueur").get_parent().get_node_or_null("Carte")
	if grande != null:
		grande.interdite = oui


# Ce qui dépend des éléments posés, quand leur nombre change.
func _mettre_a_jour() -> void:
	punitions.acquis = regles.poses.duplicate()
	sorcier.elements = regles.poses
	# À 0 %, il reste un point : seul le dernier assaut le tue.
	sorcier.plancher = maxi(_pv(regles.fin()), 1)


# Un élément déjà là au début (essais).
func _garnir(element: String) -> void:
	dalle.poser(element)
	bonus.donner(element)
	fantomes.ajouter(element, dalle.lieu(element))
	get_node("/root/Debug").annoncer_soin(sorcier.personnage, "essai")
	sorcier.personnage.definir_pv(maxi(_pv(regles.debut()), 1))


# Elle s'arrête tout de suite, et rend les joueurs : elle ne disparaît qu'à la fin de
# l'image, quand les punitions du Néant n'existent peut-être déjà plus.
func _retirer_la_plateforme() -> void:
	if plateforme != null:
		if plateforme.en_cours:
			plateforme.arreter()
		if _lectures.has(plateforme.element):  # quittée : sa lecture n'a plus rien à faire
			_lectures[plateforme.element].queue_free()
			_lectures.erase(plateforme.element)
		plateforme.queue_free()
		plateforme = null


# Depuis une plateforme, sa dalle flotterait dans le ciel, et le Sorcier serait une
# cible toujours trop loin : on ne le voit plus, on ne le vise plus.
func _montrer_le_neant(oui: bool) -> void:
	dalle.visible = oui
	if not oui:
		dalle.add_to_group(Coulisses.GROUPE)
	elif dalle.is_in_group(Coulisses.GROUPE):
		dalle.remove_from_group(Coulisses.GROUPE)


func _poser_sur_la_dalle() -> void:
	_montrer_le_neant(true)
	for joueur in _vivants():
		OutilsJoueur.poser(joueur, dalle.arrivee())
		dalle.ciel.montrer(joueur.camera_rig.spring_arm.get_node("Camera3D"))


func _rendre_le_ciel() -> void:
	for joueur in joueurs:
		if is_instance_valid(joueur):
			Dalle.Ciel.rendre(joueur.camera_rig.spring_arm.get_node("Camera3D"))


func _vivants() -> Array:
	return joueurs.filter(OutilsJoueur.vivant)


func _part_par_phase() -> float:
	return float(_reglages["combat"]["part_par_phase"])


func _pv(part: float) -> int:
	return roundi(sorcier.personnage.obtenir_pv_max() * part)


func _lieu_de_plateforme(element: String) -> Vector3:
	var lieu: Dictionary = _reglages["lieu"]
	var centre := _point(lieu["neant"])
	var rang := ReglagesBossFinal.ELEMENTS.find(element)
	return Vector3(centre.x, float(lieu["plateformes_y"]), centre.z) \
		+ Vector3.FORWARD.rotated(Vector3.UP, TAU * rang / ReglagesBossFinal.ELEMENTS.size()) * float(lieu["ecart"])


static func _point(liste: Array) -> Vector3:
	return Vector3(liste[0], liste[1], liste[2])


# En temps de jeu : la pause l'arrête.
func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes, false, true).timeout
