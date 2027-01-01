extends Node
## =============================================================================
## essai_mj.gd — Essayer un morceau du combat sans rien perdre ni sauvegarder
## =============================================================================
## Les commandes du maître du jeu (onglet 1 du terminal) :
##     /phase 3            se battre à partir de la 3e phase (6 : dernier duel, 0 : arrêter)
##     /plateforme feu     aller tout de suite sur la plateforme du feu
##     /element eau        poser l'eau dans le Néant, ou la détruire si elle y est
##     /chrono             arrêter le chrono de 3 minutes, ou le relancer
##     /boucle griffe      Sauron seul refait cette attaque en boucle, /immortel allumé
##
## L'essai commence par une vraie sauvegarde, puis plus rien n'est écrit. À la fin
## (combat fini, /phase 0 ou carte quittée), le joueur retrouve tout ce qu'il avait,
## et sa place. Il ne meurt pas : à 1 point de vie, la phase recommence.

signal vaincu

const Commandes := preload("res://scripts/commandes_terminal.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Immortel := preload("res://scripts/immortel.gd")
## Celles que /boucle refait en boucle (sorcier.json) : les boutons de la liste « À tester ».
const ATTAQUES := ["lances", "croix", "cercle", "griffe", "deux_griffes", "implosion", "rayon", "orbe", "sceau", "ombre", "regard"]
## Points de vie sous lesquels on ne descend pas pendant un essai.
const PLANCHER := 1
const PAS_MAINTENANT := "Pas maintenant : il faut être vivant."
const VRAI := "Ce combat contre le Sorcier est réel : aucune commande ne le change ni n'en fait sortir."

var en_essai := false

var _combat: Node       # combat_final.gd
var _donnees := {}
var _cases: Array = []  # le rangement du sac
var _places := {}       # joueur -> sa place d'avant
var _choisi := false     # le lieu du retour a été demandé : on ne l'en éloigne pas
var _sauvegardait := false
var _rendue := false     # le joueur quitte : la partie d'avant est déjà revenue
var lieu_du_retour := ""  # « au départ »... "" : à sa place, sans avoir vérifié


func _init(combat: Node) -> void:
	name = "EssaiMJ"
	_combat = combat
	add_to_group("essai_mj")


func _ready() -> void:
	Commandes.ajouter("phase", "boss final : se battre à partir de cette phase (1 à 6) ; 0 arrête l'essai", _phase)
	Commandes.ajouter("plateforme", "boss final : aller à une plateforme (air, eau, feu, terre, foudre)", _plateforme)
	Commandes.ajouter("element", "boss final : poser un élément dans le Néant, ou le détruire s'il y est", _element)
	Commandes.ajouter("chrono", "boss final : arrêter ou relancer le chrono de 3 minutes", _chrono)
	Commandes.ajouter("boucle", "boss final : le Sorcier seul refait une attaque en boucle (%s)" % ", ".join(ATTAQUES), _boucle)


## Vrai pendant un combat qui compte, jusqu'au retour sur la carte.
func vrai_combat() -> bool:
	return _combat.en_cours() and not en_essai


## Vrai si une commande peut finir ce combat sans rien changer d'autre : un essai, ou
## /immortel allumé, qui empêche déjà de mourir. Sinon on en sort en gagnant ou en mourant.
func peut_sortir() -> bool:
	return en_essai or get_node("/root/Joueur").personnage.immortel


## Fini par une commande, sans gagner ni perdre : le héros revient devant le portail.
func sortir() -> void:
	if not en_essai:
		get_node("/root/Debug").noter("boss final", "sorti du vrai combat par une commande, /immortel allumé")
	_combat.arreter()


## Le même, de n'importe où dans le jeu.
static func en_vrai_combat(arbre: SceneTree) -> bool:
	var combat := arbre.get_first_node_in_group("boss_final")
	return combat != null and combat.essai != null and combat.essai.vrai_combat()


## [param retour] : où rendre le héros à la fin, ou tout près ; sans lui, là où il est, si c'est sûr.
## Faux, et rien ne change, pendant un vrai combat : un essai en ferait sortir sans rien perdre.
func commencer(retour := Vector3.INF) -> bool:
	if en_essai:
		return true
	if vrai_combat():
		return false
	var sauvegarde := get_node("/root/Sauvegarde")
	_sauvegardait = sauvegarde.actif
	if _sauvegardait:
		sauvegarde._sauvegarder_partie()
	sauvegarde.garder_une_copie("essai")
	sauvegarde.actif = false
	var joueur_donnees := get_node("/root/Joueur")
	_donnees = joueur_donnees.vers_dictionnaire().duplicate(true)
	_cases = joueur_donnees.inventaire.cases().duplicate(true)
	_places.clear()
	_choisi = retour.is_finite()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		_places[joueur] = _combat.sortie if _combat.en_cours() else joueur.global_transform
		if retour.is_finite():
			_places[joueur].origin = retour
	var personnage: Personnage = get_node("/root/Joueur").personnage
	personnage.plancher_pv = PLANCHER
	personnage.pv_change.connect(_sur_pv)
	en_essai = true
	return true


## Tout revient comme avant l'essai. Avec « retour_sur » : vie et mana pleines, et sa place
## seulement si elle est sûre. [param en_partant] : la carte se ferme, sa place sera
## jugée à la réouverture (sauvegarde.gd).
func finir(en_partant := false) -> void:
	if not en_essai:
		return
	en_essai = false
	if not _rendue:
		_rendre(en_partant)
	_rendue = false


## Le joueur quitte la carte ou le jeu (sauvegarde.gd, conclure()) : la partie d'avant revient et
## s'écrit tant que tout est debout. Dans _exit_tree(), des nœuds qui l'écoutent sont déjà partis.
## Le combat s'arrête, mais reste un essai jusqu'au bout : il passerait pour un vrai (quitter_tue).
func rendre_avant_de_partir() -> void:
	if not en_essai or _rendue:
		return
	_rendue = true
	_rendre(true)
	_combat.process_mode = Node.PROCESS_MODE_DISABLED
	get_node("/root/Debug").noter("sauvegarde", "quitté pendant un essai : la partie d'avant est revenue, elle s'écrit")


func _rendre(en_partant: bool) -> void:
	var joueur := get_node("/root/Joueur")
	joueur.personnage.pv_change.disconnect(_sur_pv)
	joueur.personnage.plancher_pv = 0
	joueur.charger_dictionnaire(_donnees)
	if joueur.inventaire.se_range():
		joueur.inventaire.ranger_comme(_cases)
	var abri := RetourSur.de(self)
	if RetourSur.actif():  # aussi quand la carte se ferme : c'est cette vie-là qui s'écrit
		joueur.personnage.restaurer_tout()
	lieu_du_retour = ""
	for corps in _places:
		if not is_instance_valid(corps) or not corps.is_inside_tree():
			continue
		if abri != null and not en_partant:
			lieu_du_retour = abri.rendre(corps, _places[corps].origin, "essai fini", _choisi)
			corps.get_node("Ciblage").message(_dire_la_fin())
		else:
			OutilsJoueur.poser(corps, Transform3D(Basis(Vector3.UP, corps.cap + PI), _places[corps].origin))
	_donnees = {}
	_places.clear()
	get_node("/root/Sauvegarde").actif = _sauvegardait
	if abri != null and not en_partant:
		get_node("/root/Sauvegarde").demander_sauvegarde()


## Un fait gagné pour de bon pendant l'essai : un duel de l'histoire vaincu par sa porte
## (deroulement.gd, sur_duel_gagne). La partie d'avant le garde : rendue au retour, ou écrite quand
## le jeu se ferme.
func garder_le_fait(cle: String) -> void:
	if not en_essai:
		return
	if not _donnees.get("histoire") is Dictionary:
		_donnees["histoire"] = {"faits": {}, "compteurs": {}}
	_donnees["histoire"]["faits"][cle] = true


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
	if not commencer():
		return VRAI
	_combat.entrainement = ""
	_combat.aller_a_la_phase(voulue)
	return "Combat contre le Sorcier, phase %d. Rien n'est perdu ni sauvegardé : /phase 0 pour en sortir." % voulue


func _plateforme(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].to_lower() in ReglagesBossFinal.ELEMENTS:
		return "/plateforme air, eau, feu, terre ou foudre."
	if not _pret():
		return PAS_MAINTENANT
	if not commencer():
		return VRAI
	_combat.aller_a_la_plateforme(arguments[0].to_lower())
	return "Plateforme : %s. Rien n'est perdu ni sauvegardé (/phase 0 pour arrêter)." % arguments[0].to_lower()


func _element(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].to_lower() in ReglagesBossFinal.ELEMENTS:
		return "/element air, eau, feu, terre ou foudre."
	if not _combat.en_cours():
		return "D'abord /phase ou /plateforme : il faut être dans le Néant."
	if not commencer():
		return VRAI
	var element := arguments[0].to_lower()
	return "%s : %s." % [element, "posé" if _combat.basculer_element(element) else "détruit"]


func _chrono(_arguments: PackedStringArray) -> String:
	if not _combat.en_cours():
		return "Aucun chrono : le combat n'a pas commencé."
	if not commencer():
		return VRAI
	_combat.chrono_arrete = not _combat.chrono_arrete
	return "Chrono %s." % ("arrêté" if _combat.chrono_arrete else "relancé")


# Sauron seul, au premier duel : ni esprits, ni fantômes, ni bascule, ni sol qui tombe, ni
# changement de phase. Il refait cette attaque, avec son annonce et sa pause du vrai combat.
func _boucle(arguments: PackedStringArray) -> String:
	if arguments.is_empty() or not arguments[0].to_lower() in ATTAQUES:
		return "/boucle %s ; /phase 0 pour arrêter." % ", ".join(ATTAQUES)
	if not _pret():
		return PAS_MAINTENANT
	if not commencer():
		return VRAI
	var attaque := arguments[0].to_lower()
	if not get_node("/root/Joueur").personnage.immortel:
		Immortel.executer(get_tree())
	_combat.entrainement = attaque
	_combat.aller_a_la_phase(1)
	get_node("/root/Debug").noter("boss final", "entraînement : %s en boucle" % attaque)
	return "Le Sorcier refait « %s » en boucle, /immortel allumé. Rien n'est perdu ni sauvegardé : /phase 0 pour en sortir." % attaque
