extends Node3D
## =============================================================================
## combat_final.gd — Le combat contre le Sorcier, du portail noir à l'arme
## =============================================================================
## Créé par main.gd quand le système « boss_final » est allumé. Il décide de tout
## l'enchaînement et ne dessine rien lui-même :
##
##   DUEL          on se bat jusqu'à la barrière suivante (80, 60, 40, 20, 0 %)
##   BARRIERE      il incante, chrono de 3 minutes ; un portail de couleur s'ouvre
##   PLATEFORME    le miniboss, puis l'autel (l'élément et son bonus)
##   RETOUR        l'élément se pose, la barrière jaunit et éclate : parer
##   A_TERRE       10 s pour frapper librement, puis DUEL
##   DERNIER_DUEL  les cinq posés, il est mortel : l'examen de 10 s
##   FIN           ses fantômes l'emportent, on choisit une arme
##
## Chrono fini : un élément posé, au hasard, est détruit et il regagne un cinquième
## de vie ; sans élément, on meurt. Le compte est dans regles_combat.gd, les nombres
## dans ossature.json. La plateforme et le fantôme d'un module sont chargés dès que
## leur scène existe.
##
## On n'entre qu'au niveau 60 (« portail.niveau_min »), et quitter le jeu avant la fin
## compte comme une mort (« quitter_tue » dans sauvegarde.gd). Un essai par commande,
## « Invincible » (F1) et /immortel n'y risquent rien.

signal etape_changee(etape: Etape)
signal element_pose(element: String)
signal element_detruit(element: String)
## Le combat est fini : gagné, perdu ou arrêté.
signal termine(gagne: bool)

enum Etape { DEHORS, DUEL, BARRIERE, PLATEFORME, RETOUR, A_TERRE, DERNIER_DUEL, FIN }

const Regles := preload("res://scripts/boss_final/ossature/regles_combat.gd")
const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Barriere := preload("res://scripts/boss_final/ossature/barriere_neant.gd")
const Passage := preload("res://scripts/boss_final/ossature/passage.gd")
const Place := preload("res://scripts/boss_final/ossature/place_du_portail.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const Bonus := preload("res://scripts/boss_final/ossature/bonus_elements.gd")
const PlateformeSimple := preload("res://scripts/boss_final/ossature/plateforme_simple.gd")
const SorcierSimple := preload("res://scripts/boss_final/ossature/sorcier_simple.gd")
const ChoixArme := preload("res://scripts/boss_final/ossature/choix_arme.gd")
const ArmeNeant := preload("res://scripts/boss_final/ossature/arme_neant.gd")
const EssaiMJ := preload("res://scripts/boss_final/ossature/essai_mj.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Butin := preload("res://scripts/butin.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const EcranDePassage := preload("res://scripts/ecran_de_passage.gd")
const SCENE_PLATEFORME := "res://scenes/boss_final/%s/plateforme.tscn"
const SCENE_SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const CLE_VAGUES := &"boss_final"

var etape := Etape.DEHORS
var regles := Regles.new()
var joueurs: Array = []
var chrono := 0.0
## Vrai : toujours des mannequins, même si la vraie plateforme existe (tests).
var mannequins := false
## Commande /chrono : le temps ne passe plus.
var chrono_arrete := false

var portail: Passage          # le portail noir de l'île
var dalle: Dalle
var sorcier: SorcierCombat
var barriere: Barriere
var fantomes: Fantomes
var bonus: Bonus
var punitions: Punitions
var examen: ExamenDegats
var plateforme: PlateformeElement
var passage: Passage          # le portail de couleur, sur la dalle
var essai: EssaiMJ
## Où l'on revient, sur l'île.
var sortie: Transform3D

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")
var _temps := 0.0        # ce qui reste de l'étape en cours, si elle a une durée
var _tour := 0           # change à chaque étape : une attente dépassée ne fait rien
var _surveille := 0.0
var _rappel := 0.0
var _deja_gagne := false # le portail reste fermé jusqu'à la prochaine victoire
var _panneau := ""       # ce que le portail dit au joueur tout proche
var _armes: Array = []


func _init() -> void:
	name = "BossFinal"
	add_to_group("boss_final")


func _ready() -> void:
	add_child(ArmeNeant.new())
	bonus = Bonus.new()
	add_child(bonus)
	essai = EssaiMJ.new(self)
	add_child(essai)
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

## Ouvert après la victoire sur le dragon volant, tant que les îles sont là.
func _surveiller_le_portail() -> void:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	var iles := get_tree().get_first_node_in_group("iles_volantes") as Node3D
	var victoire: bool = evenement != null and evenement.victoire()
	_deja_gagne = _deja_gagne and victoire
	# Construites ne suffit pas : cachées par l'évènement, elles n'ont pas de sol.
	var voulu: bool = victoire and not _deja_gagne and iles != null and iles.presentes \
		and iles.is_visible_in_tree() and iles.can_process()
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
		_prevenir_au_portail()


func _assez_fort() -> bool:
	return get_node("/root/Joueur").personnage.obtenir_niveau() >= int(_reglages["portail"]["niveau_min"]) \
		or _invincible()


# Dit avant d'entrer, à qui s'approche : trop faible, ou ce que coûte la fuite.
func _prevenir_au_portail() -> void:
	var fiche: Dictionary = _reglages["portail"]
	var proches := get_tree().get_nodes_in_group("joueur").filter(func(joueur: Node3D) -> bool:
		return OutilsJoueur.vivant(joueur) \
			and joueur.global_position.distance_to(portail.global_position) < float(fiche["prevenir_a_m"]))
	var texte := ""
	if portail.verrouille:
		texte = str(fiche["texte_ferme"]) % int(fiche["niveau_min"])
	elif not _sans_risque():
		texte = fiche["texte_risque"]
	if proches.is_empty() or texte == "":
		_panneau = ""
		return
	for joueur in proches:
		joueur.get_node("Ciblage").message(texte, float(fiche["message_s"]))
	if texte != _panneau:
		Punitions.noter("au portail : " + texte)
	_panneau = texte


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


# « Invincible » ou /immortel (immortel.gd).
func _sans_risque() -> bool:
	return _invincible() or get_node("/root/Joueur").personnage.immortel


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
	examen = ExamenDegats.new()
	examen.fini.connect(_sur_examen)
	examen.seuil_atteint.connect(examen.fermer)
	dalle.add_child(examen)
	if not mannequins and ResourceLoader.exists(SCENE_SORCIER):
		sorcier = (load(SCENE_SORCIER) as PackedScene).instantiate()
	else:
		sorcier = SorcierSimple.new()
	dalle.add_child(sorcier)
	sorcier.preparer(joueurs, maxi(roundi(ExamenDegats.vie_pour(self, float(_reglages["sorcier"]["morceau_s"]),
		ReglagesBossFinal.SORCIER) / _part_par_phase()), 10), punitions)
	sorcier.au_plancher.connect(_sur_plancher)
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
	passage = null
	_armes.clear()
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
	sorcier.touchable = true
	sorcier.se_battre()
	fantomes.activer(true)


func _sur_plancher() -> void:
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
	fantomes.activer(false)
	barriere.dresser(regles.taille())


func _ouvrir_le_passage() -> void:
	_fermer_le_passage()
	var element := regles.suivant()
	passage = Passage.new()
	passage.name = "Passage"
	passage.couleur = Color(_reglages["couleurs"][element])
	passage.lieu = element
	dalle.add_child(passage)
	var lieu := dalle.lieu(element)
	passage.global_transform = Transform3D(Basis.looking_at(lieu - dalle.global_position), lieu)
	passage.traverse.connect(func(_joueur: Node3D) -> void: _aller_a_la_plateforme.call_deferred())
	passage.ouvrir()


func _fermer_le_passage() -> void:
	if passage != null:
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
		plateforme = (load(SCENE_PLATEFORME % element) as PackedScene).instantiate()
	else:
		plateforme = PlateformeSimple.new()
	plateforme.element = element
	plateforme.position = _lieu_de_plateforme(element)
	plateforme.autel_touche.connect(_sur_autel)
	add_child(plateforme)
	for joueur in _vivants():
		joueur.get_node("Ciblage").perdre()
		OutilsJoueur.poser(joueur, plateforme.arrivee())
	plateforme.demarrer(joueurs, regles.poses.duplicate())
	_montrer_le_neant(false)
	EcranDePassage.pendant(plateforme, get_viewport().get_camera_3d())


func _sur_autel(_element: String) -> void:
	if etape == Etape.PLATEFORME:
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
	if plateforme != null:
		plateforme.renvoyer()
		_retirer_la_plateforme()
		_poser_sur_la_dalle()
	_fermer_le_passage()
	punitions.tout_lever()
	var perdu := regles.echouer()
	Punitions.noter("chrono fini, élément détruit : %s" % (perdu if perdu != "" else "aucun, mort"))
	if perdu == "":
		_passer_a(Etape.BARRIERE)
		chrono = INF
		barriere.eclater(float(_reglages["dalle"]["diametre"]) / 2.0)
		for joueur in _vivants():
			Punitions.annoncer(sorcier, "chrono fini")
			OutilsJoueur.combat(joueur).tuer(true)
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


# --- Le dernier duel et la fin --------------------------------------------------

func _dernier_duel() -> void:
	_passer_a(Etape.DERNIER_DUEL)
	sorcier.touchable = true
	sorcier.sans_perte = true
	sorcier.se_battre()
	fantomes.activer(true)
	examen.ouvrir(sorcier, float(_reglages["combat"]["duel_s"]), ReglagesBossFinal.SORCIER)


func _sur_examen(reussi: bool) -> void:
	if etape != Etape.DERNIER_DUEL:
		return
	Punitions.noter("dernier duel " + ("réussi" if reussi else "raté"))
	if reussi:
		_finir.call_deferred()
		return
	var tour := _tour
	await _attendre(float(_reglages["combat"]["duel_repit_s"]))
	if tour != _tour:
		return
	# Comme sur les plateformes, ce qui est fait reste fait.
	var deja := examen.infliges
	examen.ouvrir(sorcier, float(_reglages["combat"]["duel_s"]), ReglagesBossFinal.SORCIER)
	examen.infliges = deja


# Chaque esprit appelle son miniboss : les fantômes quittent le Sorcier un par un, il
# rapetisse, puis ils l'emportent.
func _finir() -> void:
	_passer_a(Etape.FIN)
	var tour := _tour
	sorcier.touchable = false
	sorcier.cesser()
	sorcier.jouer("RecieveHit")
	for joueur in _vivants():
		joueur.get_node("Ciblage").perdre()  # sa barre de vie ne reste pas, vide, pendant que les fantômes l'emportent
	fantomes.activer(false)
	punitions.tout_lever()
	var pas := float(_reglages["combat"]["depart_fantome_s"])
	var vers := _regard_vers_le_sorcier()
	for i in range(regles.poses.size() - 1, -1, -1):
		punitions.voix.dire(regles.poses[i], "appel", 1)
		var fantome := fantomes.de(regles.poses[i])
		fantome.se_montrer()
		var vol := fantome.create_tween()
		vol.tween_property(fantome, "global_position", sorcier.global_position + place_en_cercle(
			i, regles.poses.size(), vers, float(_reglages["combat"]["cercle_m"]),
			deg_to_rad(float(_reglages["combat"]["cercle_penche_deg"]))), pas)
		sorcier.grandir(float(_reglages["sorcier"]["taille"]) * pow(float(_reglages["sorcier"]["grandit"]), i), pas)
		await _attendre(pas)
		if tour != _tour:
			return
	var emporte := float(_reglages["combat"]["emporte_s"])
	var envol := sorcier.create_tween().set_parallel()
	envol.tween_property(sorcier, "global_position:y", sorcier.global_position.y + 60.0, emporte).set_ease(Tween.EASE_IN)
	envol.tween_property(fantomes, "position:y", 60.0, emporte).set_ease(Tween.EASE_IN)
	await _attendre(emporte)
	if tour != _tour:
		return
	fantomes.tout_retirer()
	sorcier.sans_perte = false
	sorcier.plancher = 0
	sorcier.touchable = true
	sorcier.subir_degats(sorcier.personnage.obtenir_pv())  # sa mort compte comme une autre
	sorcier.visible = false
	bonus.tout_retirer()
	_presenter_les_armes()


# Du joueur le plus proche vers le Sorcier, à plat.
func _regard_vers_le_sorcier() -> Vector3:
	var joueur := OutilsJoueur.plus_proche(joueurs, sorcier.global_position)
	var vers := Vector3.ZERO if joueur == null else (sorcier.global_position - joueur.global_position).slide(Vector3.UP)
	return vers.normalized() if vers.length() > 0.5 else Vector3.FORWARD


## La place du fantôme [param rang] sur [param combien], autour du Sorcier. Le cercle est
## penché vers celui qui regarde dans la direction [param vers] : le fond est plus haut.
## Un demi-pas de décalage : personne n'est juste derrière le Sorcier.
static func place_en_cercle(rang: int, combien: int, vers: Vector3, rayon: float, penche: float) -> Vector3:
	var angle := TAU * (rang + 0.5) / combien
	var fond := vers * cos(penche) + Vector3.UP * sin(penche)
	return Vector3.UP * (1.0 + rayon * sin(penche)) \
		+ (fond * cos(angle) + vers.cross(Vector3.UP) * sin(angle)) * rayon


func _presenter_les_armes() -> void:
	var fiche: Dictionary = _reglages["recompense"]
	var ids: Array = fiche["armes"]
	for i in ids.size():
		var socle := ChoixArme.new()
		socle.objet = ids[i]
		socle.couleur = Dalle.VIOLET
		dalle.add_child(socle)
		socle.position = Vector3.BACK.rotated(Vector3.UP, TAU * i / ids.size()) * float(fiche["rayon"])
		socle.touche.connect(_prendre.bind(socle))
		socle.ouvrir()
		_armes.append(socle)


func _prendre(joueur: Node3D, socle: ChoixArme) -> void:
	var donnees := get_node("/root/Joueur")
	var cle := Butin.au_niveau(donnees, socle.objet, _reglages["recompense"]["rarete"])
	if not donnees.inventaire.ramasser(cle):
		joueur.get_node("Ciblage").message("Sac plein")
		socle.ouvrir()
		Punitions.noter("arme refusée, sac plein : " + cle)
		return
	Punitions.noter("arme choisie : " + cle)
	for autre: ChoixArme in _armes:
		autre.queue_free()
	_armes.clear()
	_deja_gagne = not essai.en_essai
	_demonter.call_deferred()
	termine.emit(true)
	if not essai.en_essai:
		get_node("/root/Sauvegarde").demander_sauvegarde.call_deferred()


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
	examen.annuler()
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
				OutilsJoueur.poser(joueur, plateforme.arrivee())
		elif dalle.tombe(joueur.global_position):
			if "air" in regles.poses:
				OutilsJoueur.poser(joueur, dalle.rattrapage(joueur.global_position))
				punitions.appliquer(joueur, "air", "bord", "neant")
			else:
				Punitions.annoncer("neant", "chute mortelle")
				OutilsJoueur.combat(joueur).tuer(true)
		elif joueur.global_position.distance_to(ici) > float(_reglages["lieu"]["nuit_rayon"]):
			OutilsJoueur.poser(joueur, dalle.arrivee())


# --- Pour les essais ------------------------------------------------------------

## Le début de la phase [param numero] (1 à 6) : les éléments d'avant sont posés.
func aller_a_la_phase(numero: int) -> void:
	_replacer(numero - 1)
	if regles.complet():
		_dernier_duel()
	else:
		_duel()


func aller_a_la_plateforme(element: String) -> void:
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
		_recommencer(regles.poses.duplicate())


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
		_armes.clear()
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
		_tenir_la_marque()
		_dire_la_mort_en_quittant()
	if not en_cours():
		return
	match etape:
		Etape.A_TERRE:
			_temps -= delta
			if _temps <= 0.0:
				_duel()
		Etape.BARRIERE, Etape.PLATEFORME:
			if not chrono_arrete:
				chrono -= delta
				_rappeler(delta)
				if chrono <= 0.0:
					_chrono_fini()
					return
	_surveiller_les_chutes()


# Rien à l'écran : les dernières secondes s'entendent, de plus en plus serrées.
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
		EffetsSorts.eclair(self, haut, haut + Vector3.DOWN * 12.0)
		if sons != null:
			sons.jouer("foudre_echo", joueur.global_position)


func _passer_a(nouvelle: Etape) -> void:
	_tour += 1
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
	# À 0 %, il reste un point : seul le dernier duel le tue.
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
