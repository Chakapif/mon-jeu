extends Node
## =============================================================================
## combat_du_portail.gd — Le combat contre Sauron, au bout d'un portail, pour de vrai
## =============================================================================
##     combat.preparer()             le portail s'ouvre : on lit le combat en tâche de fond
##     combat.assez_fort()           vrai, sauf si un niveau est demandé (« portail.niveau_min »)
##     combat.lancer(heros)          il y est ; mourir coûte ce que la mort coûte ailleurs
##     signal fini(gagne)            il en est sorti
##
## Rien n'est refait ici : le combat, sa mort, sa récompense et ce que coûte la fuite sont à
## boss_final/ossature/combat_final.gd, le même que par le portail noir des îles. Pour un essai
## où rien n'est perdu : /boss ou /phase (essai_mj.gd).
## Le système « boss_final » peut rester éteint : ce combat-là existe le temps d'être joué, et
## tant que l'arme gagnée attend dans son coffre.

signal fini(gagne: bool)

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const LectureDeFond := preload("res://scripts/lecture_de_fond.gd")
const EcranDePassage := preload("res://scripts/ecran_de_passage.gd")
const CODE := "res://scripts/boss_final/ossature/combat_final.gd"
const SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const ARMES_DUES := "armes_du_neant"  # CLE_ARMES de combat_final.gd, dans le « compte »
const RANGE_S := 8.0  # l'écran blanc de la victoire s'efface d'abord
const SUIVI_S := 3.0  # après l'entrée, le temps où l'on cherche l'image la plus longue

static var _possible := -1  # -1 : pas encore regardé

var _combat: Node
var _a_nous := false      # créé ici : c'est à nous de le retirer
var _lecture: LectureDeFond
var _entre_a := 0         # en ms, l'heure où il a franchi le portail ; 0 : rien à mesurer
var _derniere_image := 0
var _pire_ms := 0


func _ready() -> void:
	set_process(false)
	if _armes_dues() > 0:  # gagnée une autre fois, l'arme l'attend encore
		_trouver.call_deferred()


static func possible() -> bool:
	if _possible < 0:  # demandé à chaque pas de physique près du portail : une seule fois sur le disque
		_possible = int(ResourceLoader.exists(CODE) and ResourceLoader.exists(SORCIER))
	return _possible == 1


## Lit le combat sans arrêter le jeu. L'appeler plusieurs fois ne fait rien de plus.
func preparer() -> void:
	if _lecture == null:
		_lecture = LectureDeFond.pour(self, "sauron")


## Si le héros arrive avant la fin de la lecture : un écran noir dont la barre avance.
func attendre() -> void:
	preparer()
	await EcranDePassage.attendre(get_tree(), _lecture)


func en_cours() -> bool:
	return is_instance_valid(_combat) and _combat.en_cours()


## La même condition que le portail noir des îles (« portail.niveau_min », ossature.json).
func assez_fort() -> bool:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	return personnage.obtenir_niveau() >= int(ReglagesBossFinal.lire("ossature")["portail"]["niveau_min"]) or personnage.immortel


## Le héros doit déjà être là où il ressortira, devant le portail.
func lancer(heros: CharacterBody3D) -> bool:
	if not possible() or not OutilsJoueur.vivant(heros):
		return false
	var debut := Time.get_ticks_msec()
	preparer()
	var attendu := _lecture.attendre()
	_trouver()
	if _combat.en_cours():
		return false
	_combat.termine.connect(_sur_la_fin, CONNECT_ONE_SHOT)
	_combat.entrer()
	_mesurer(debut, attendu)
	return true


func _trouver() -> void:
	if not is_instance_valid(_combat):
		_combat = get_tree().get_first_node_in_group("boss_final")
	if _combat == null:
		_combat = (load(CODE) as GDScript).new()
		_a_nous = true
		_racine().add_child(_combat)


# Au journal : ce que l'entrée a coûté, puis l'image la plus longue des premières secondes, où tout
# se dessine pour la première fois.
func _mesurer(debut: int, attendu: int) -> void:
	_entre_a = debut
	_derniere_image = Time.get_ticks_msec()
	_pire_ms = 0
	set_process(true)
	get_node("/root/Debug").noter("lecture", "combat contre le Sorcier ouvert en %d ms, dont %d à attendre la lecture" % [_derniere_image - debut, attendu])


func _process(_delta: float) -> void:
	var maintenant := Time.get_ticks_msec()
	_pire_ms = maxi(_pire_ms, maintenant - _derniere_image)
	_derniere_image = maintenant
	if maintenant - _entre_a > SUIVI_S * 1000.0 + _pire_ms:
		set_process(false)
		get_node("/root/Debug").noter("lecture", "arrivée chez le Sorcier : image la plus longue %d ms" % _pire_ms)


func _sur_la_fin(gagne: bool) -> void:
	if _a_nous:
		get_tree().create_timer(RANGE_S, false).timeout.connect(_ranger)
	fini.emit(gagne)


# Reparti entre-temps, il finira par revenir : on le rangera à ce moment-là. Et jamais tant
# qu'une arme gagnée attend : c'est lui qui garde son coffre.
func _ranger() -> void:
	if _a_nous and is_instance_valid(_combat) and not _combat.en_cours() and _armes_dues() == 0:
		_combat.queue_free()
		_combat = null
		_a_nous = false


func _armes_dues() -> int:
	return int(get_node("/root/Sauvegarde").compte.get(ARMES_DUES, 0))


func _exit_tree() -> void:
	_ranger()


func _racine() -> Node:
	var racine: Node = self
	while racine.get_parent() != get_tree().root:
		racine = racine.get_parent()
	return racine
