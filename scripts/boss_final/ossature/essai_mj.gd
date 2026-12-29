extends Node
## =============================================================================
## essai_mj.gd — Essayer un morceau du combat sans rien perdre ni sauvegarder
## =============================================================================
## Les commandes du maître du jeu (onglet 1 du terminal) :
##     /phase 3            se battre à partir de la 3e phase (6 : dernier duel, 0 : arrêter)
##     /plateforme feu     aller tout de suite sur la plateforme du feu
##     /element eau        poser l'eau dans le Néant, ou la détruire si elle y est
##     /chrono             arrêter le chrono de 3 minutes, ou le relancer
##
## L'essai commence par une vraie sauvegarde, puis plus rien n'est écrit. À la fin
## (combat fini, /phase 0 ou carte quittée), le joueur retrouve tout ce qu'il avait,
## et sa place. Il ne meurt pas : à 1 point de vie, la phase recommence.

signal vaincu

const Commandes := preload("res://scripts/commandes_terminal.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const Immortel := preload("res://scripts/immortel.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
## Points de vie sous lesquels on ne descend pas pendant un essai.
const PLANCHER := 1
const PAS_MAINTENANT := "Pas maintenant : il faut être vivant."

var en_essai := false

var _combat: Node       # combat_final.gd
var _donnees := {}
var _cases: Array = []  # le rangement du sac
var _places := {}       # joueur -> sa place d'avant
var _sauvegardait := false
var lieu_du_retour := ""  # « au départ »... "" : à sa place, sans avoir vérifié


func _init(combat: Node) -> void:
	name = "EssaiMJ"
	_combat = combat


func _ready() -> void:
	Commandes.ajouter("phase", "boss final : se battre à partir de cette phase (1 à 6) ; 0 arrête l'essai", _phase)
	Commandes.ajouter("plateforme", "boss final : aller à une plateforme (air, eau, feu, terre, foudre)", _plateforme)
	Commandes.ajouter("element", "boss final : poser un élément dans le Néant, ou le détruire s'il y est", _element)
	Commandes.ajouter("chrono", "boss final : arrêter ou relancer le chrono de 3 minutes", _chrono)


## [param retour] : où rendre le héros à la fin, si l'endroit est sûr ; sinon, là où il est.
func commencer(retour := Vector3.INF) -> void:
	if en_essai:
		return
	var sauvegarde := get_node("/root/Sauvegarde")
	_sauvegardait = sauvegarde.actif
	# Lancé pendant le vrai combat, l'essai en retire la marque : il ne coûte rien.
	sauvegarde.quitter_tue = false
	if _sauvegardait and _combat.en_cours():
		sauvegarde.sauvegarder(_combat.sortie.origin, get_node("/root/Joueur"))
	elif _sauvegardait:
		sauvegarde._sauvegarder_partie()
	sauvegarde.garder_une_copie("essai")
	sauvegarde.actif = false
	var joueur_donnees := get_node("/root/Joueur")
	_donnees = joueur_donnees.vers_dictionnaire().duplicate(true)
	_cases = joueur_donnees.inventaire.cases().duplicate(true)
	_places.clear()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		_places[joueur] = _combat.sortie if _combat.en_cours() else joueur.global_transform
		if retour.is_finite():
			_places[joueur].origin = retour
	var personnage: Personnage = get_node("/root/Joueur").personnage
	personnage.plancher_pv = PLANCHER
	personnage.pv_change.connect(_sur_pv)
	en_essai = true


## Tout revient comme avant l'essai. Avec « retour_sur » : vie et mana pleines, et sa place
## seulement si elle est sûre. [param en_partant] : la carte se ferme, sa place sera
## jugée à la réouverture (sauvegarde.gd).
func finir(en_partant := false) -> void:
	if not en_essai:
		return
	en_essai = false
	var joueur := get_node("/root/Joueur")
	joueur.personnage.pv_change.disconnect(_sur_pv)
	joueur.personnage.plancher_pv = 0
	joueur.charger_dictionnaire(_donnees)
	if joueur.inventaire.se_range():
		joueur.inventaire.ranger_comme(_cases)
	var abri := RetourSur.de(self)
	if RetourSur.actif():
		get_node("/root/Debug").annoncer_soin(joueur.personnage, "fin de l'essai")
		joueur.personnage.restaurer_tout()
	lieu_du_retour = ""
	for corps in _places:
		if not is_instance_valid(corps) or not corps.is_inside_tree():
			continue
		OutilsJoueur.relever(corps)
		if abri != null and not en_partant:
			lieu_du_retour = abri.mettre_a_l_abri(corps, _places[corps].origin)
			corps.get_node("Ciblage").message(_dire_la_fin())
		else:
			OutilsJoueur.poser(corps, Transform3D(Basis(Vector3.UP, corps.cap + PI), _places[corps].origin))
	_donnees = {}
	_places.clear()
	get_node("/root/Sauvegarde").actif = _sauvegardait
	if abri != null and not en_partant:
		Immortel.reprendre(get_tree())
		abri.proteger("essai fini, vie %d sur %d, %s" % [joueur.personnage.obtenir_pv(), joueur.personnage.obtenir_pv_max(),
			"immortel" if joueur.personnage.immortel else "pas immortel"], true)
		get_node("/root/Sauvegarde").demander_sauvegarde()


func _dire_la_fin() -> String:
	if lieu_du_retour == "":
		return "Essai fini : tout est comme avant."
	return "Essai fini : tes affaires sont revenues, ta vie est pleine. Tu es %s." % lieu_du_retour


# La carte se ferme : ce nœud part avant le joueur, dont le départ sauvegarde.
func _exit_tree() -> void:
	finir(true)


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv <= PLANCHER:
		vaincu.emit()


func _pret() -> bool:
	return get_tree().get_nodes_in_group("joueur").any(OutilsJoueur.vivant)


func _phase(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].is_valid_int() or not int(arguments[0]) in range(0, 7):
		return "/phase 1 à 6 (6 : dernier duel), /phase 0 pour arrêter l'essai."
	var voulue := int(arguments[0])
	if voulue == 0:
		if not en_essai:
			return "Aucun essai en cours."
		_combat.arreter()
		return _dire_la_fin()
	if not _pret():
		return PAS_MAINTENANT
	commencer()
	_combat.aller_a_la_phase(voulue)
	return "Phase %d. Rien n'est perdu ni sauvegardé (/phase 0 pour arrêter)." % voulue


func _plateforme(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].to_lower() in ReglagesBossFinal.ELEMENTS:
		return "/plateforme air, eau, feu, terre ou foudre."
	if not _pret():
		return PAS_MAINTENANT
	commencer()
	_combat.aller_a_la_plateforme(arguments[0].to_lower())
	return "Plateforme : %s. Rien n'est perdu ni sauvegardé (/phase 0 pour arrêter)." % arguments[0].to_lower()


func _element(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].to_lower() in ReglagesBossFinal.ELEMENTS:
		return "/element air, eau, feu, terre ou foudre."
	if not _combat.en_cours():
		return "D'abord /phase ou /plateforme : il faut être dans le Néant."
	commencer()
	var element := arguments[0].to_lower()
	return "%s : %s." % [element, "posé" if _combat.basculer_element(element) else "détruit"]


func _chrono(_arguments: PackedStringArray) -> String:
	if not _combat.en_cours():
		return "Aucun chrono : le combat n'a pas commencé."
	commencer()
	_combat.chrono_arrete = not _combat.chrono_arrete
	return "Chrono %s." % ("arrêté" if _combat.chrono_arrete else "relancé")
