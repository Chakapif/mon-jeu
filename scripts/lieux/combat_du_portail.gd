extends Node
## =============================================================================
## combat_du_portail.gd — Le combat contre Sauron, au bout d'un portail, en essai
## =============================================================================
##     combat.preparer()                    le portail s'ouvre : on lit le combat en tâche de fond
##     combat.lancer(heros, 1, retour)      comme /phase 1 ; faux si c'est refusé
##     signal fini(gagne)                   il est revenu
##
## Rien n'est refait ici : le combat est à boss_final/ossature/combat_final.gd, la règle des
## essais (rien de perdu, rien d'enregistré, le retour en lieu sûr) à essai_mj.gd. Le système
## « boss_final » peut rester éteint : ce combat-là n'existe que le temps d'être joué, et le
## portail noir des îles ne s'ouvre pas pour autant.

signal fini(gagne: bool)

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const LectureDeFond := preload("res://scripts/lecture_de_fond.gd")
const EcranDePassage := preload("res://scripts/ecran_de_passage.gd")
const CODE := "res://scripts/boss_final/ossature/combat_final.gd"
const SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const RANGE_S := 5.0  # l'écran blanc de la victoire s'efface d'abord
const SUIVI_S := 3.0  # après l'entrée, le temps où l'on cherche l'image la plus longue

var _combat: Node
var _a_nous := false      # créé ici : c'est à nous de le retirer
var _retour := Vector3.INF
var _lecture: LectureDeFond
var _entre_a := 0         # en ms, l'heure où il a franchi le portail ; 0 : rien à mesurer
var _derniere_image := 0
var _pire_ms := 0


func _ready() -> void:
	set_process(false)


static func possible() -> bool:
	return ResourceLoader.exists(CODE) and ResourceLoader.exists(SORCIER)


## Lit le combat sans arrêter le jeu. L'appeler plusieurs fois ne fait rien de plus.
func preparer() -> void:
	if _lecture == null:
		var en_dernier: Array[String] = [CODE, SORCIER]
		_lecture = LectureDeFond.pour(self, "sauron", en_dernier)


## Si le héros arrive avant la fin de la lecture : un écran noir dont la barre avance.
func attendre() -> void:
	preparer()
	await EcranDePassage.attendre(get_tree(), _lecture)


func en_cours() -> bool:
	return is_instance_valid(_combat) and _combat.en_cours()


## [param retour] : où rendre le héros à la fin, au sol, si l'endroit est sûr.
func lancer(heros: CharacterBody3D, phase: int, retour: Vector3) -> bool:
	if not possible() or not OutilsJoueur.vivant(heros):
		return false
	var debut := Time.get_ticks_msec()
	preparer()
	var attendu := _lecture.attendre()
	if not is_instance_valid(_combat):
		_combat = get_tree().get_first_node_in_group("boss_final")
	if _combat == null:
		_combat = (load(CODE) as GDScript).new()
		_a_nous = true
		_racine().add_child(_combat)
	if _combat.en_cours():
		return false
	_retour = retour
	_combat.termine.connect(_sur_la_fin.bind(heros), CONNECT_ONE_SHOT)
	_combat.essai.commencer(retour)
	_combat.aller_a_la_phase(phase)
	_mesurer(debut, attendu)
	return true


# Au journal : ce que l'entrée a coûté, puis l'image la plus longue des premières secondes, où tout
# se dessine pour la première fois.
func _mesurer(debut: int, attendu: int) -> void:
	_entre_a = debut
	_derniere_image = Time.get_ticks_msec()
	_pire_ms = 0
	set_process(true)
	get_node("/root/Debug").noter("lecture", "combat contre Sauron ouvert en %d ms, dont %d à attendre la lecture" % [_derniere_image - debut, attendu])


func _process(_delta: float) -> void:
	var maintenant := Time.get_ticks_msec()
	_pire_ms = maxi(_pire_ms, maintenant - _derniere_image)
	_derniere_image = maintenant
	if maintenant - _entre_a > SUIVI_S * 1000.0 + _pire_ms:
		set_process(false)
		get_node("/root/Debug").noter("lecture", "arrivée chez Sauron : image la plus longue %d ms" % _pire_ms)


# Le retour est déjà fait (essai_mj.gd), sauf après une victoire : le combat mène alors au
# coffre du Néant, sur les îles, et ce portail-ci ramène devant lui.
func _sur_la_fin(gagne: bool, heros: CharacterBody3D) -> void:
	if gagne and OutilsJoueur.vivant(heros):
		var abri := RetourSur.de(self)
		if abri != null:
			abri.mettre_a_l_abri(heros, _retour, true)
		else:
			OutilsJoueur.poser(heros, Transform3D(Basis(Vector3.UP, heros.cap + PI), _retour))
	if _a_nous:
		get_tree().create_timer(RANGE_S, false).timeout.connect(_ranger)
	fini.emit(gagne)


# Reparti entre-temps, il finira par revenir : on le rangera à ce moment-là.
func _ranger() -> void:
	if _a_nous and is_instance_valid(_combat) and not _combat.en_cours():
		_combat.queue_free()
		_combat = null
		_a_nous = false


func _exit_tree() -> void:
	_ranger()


func _racine() -> Node:
	var racine: Node = self
	while racine.get_parent() != get_tree().root:
		racine = racine.get_parent()
	return racine
