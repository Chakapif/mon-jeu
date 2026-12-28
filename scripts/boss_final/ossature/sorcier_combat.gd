class_name SorcierCombat
extends "res://scripts/boss_final/ossature/cible.gd"
## =============================================================================
## sorcier_combat.gd — Le Sorcier dans le Néant, vu par le combat final
## =============================================================================
## Le combat final (combat_final.gd) lui dit quoi faire ; il dit seulement quand sa
## vie touche la barrière suivante (signal au_plancher). Racine attendue de
## scenes/boss_final/sorcier/sorcier.tscn : le module « sorcier » hérite de cette
## classe et complète surtout _attaquer(delta) et _cesser(). Sans cette scène, c'est
## sorcier_simple.gd qui joue.

## Sa vie est arrivée à la barrière : le combat final la dresse.
signal au_plancher

const Modele := preload("res://scripts/sorcier.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

## Ceux qui se battent contre lui.
var joueurs: Array = []
## Les éléments posés dans le Néant (la liste du combat, tenue à jour).
var elements: Array = []
var punitions: Punitions
## En mètres : 2 au début, une quinzaine au dernier duel.
var taille := 2.0
var se_bat := false

var _croissance: Tween


func _init() -> void:
	super({"nom": _fiche()["nom"], "points_de_vie": 1, "rayon_corps": 0.5,
		"niveaux_donnes": _fiche()["niveaux_donnes"]})
	name = "Sorcier"


func _ready() -> void:
	apparence = _creer_apparence()
	add_child(apparence)
	blesse.connect(_verifier_le_plancher.unbind(1))


## Avant le premier coup.
func preparer(les_joueurs: Array, vie: int, les_punitions: Punitions) -> void:
	joueurs = les_joueurs
	punitions = les_punitions
	personnage.definir_pv_max(vie)
	personnage.definir_pv(vie)


## Il se bat jusqu'à cesser().
func se_battre() -> void:
	se_bat = true
	jouer("Idle_Attacking")


func cesser() -> void:
	se_bat = false
	_cesser()


## Le sort de 3 minutes, derrière sa barrière.
func incanter() -> void:
	cesser()
	apparence.tenir_le_geste()


## À terre après l'explosion parée ; se_battre() le relève.
func tomber() -> void:
	cesser()
	jouer("Death")


func jouer(nom: String) -> void:
	apparence.jouer(nom)


## Change de taille en [param duree] secondes (0 : tout de suite).
func grandir(voulue: float, duree := 0.0) -> void:
	if _croissance != null:
		_croissance.kill()
	if duree <= 0.0:
		_a_la_taille(voulue)
		return
	_croissance = create_tween()
	_croissance.tween_method(_a_la_taille, taille, voulue, duree).set_trans(Tween.TRANS_BACK)


# --- À écrire dans le module --------------------------------------------------

## Appelée à chaque image tant qu'il se bat.
func _attaquer(_delta: float) -> void:
	pass


## Coupe l'attaque en cours et retire ce qu'elle a dessiné.
func _cesser() -> void:
	pass


## Son corps : un nœud avec jouer(nom) et tenir_le_geste(), de « taille » mètres au
## départ, qui regarde +Z.
func _creer_apparence() -> Node3D:
	var modele := Modele.new()
	modele.taille = float(_fiche()["taille"])
	return modele


# ------------------------------------------------------------------------------

static func _fiche() -> Dictionary:
	return ReglagesBossFinal.lire("ossature")["sorcier"]


func _a_la_taille(metres: float) -> void:
	taille = metres
	apparence.scale = Vector3.ONE * metres / float(_fiche()["taille"])
	grossir(metres * float(_fiche()["rayon_par_metre"]), metres * 0.85)


func _physics_process(delta: float) -> void:
	if not se_bat:
		return
	var joueur := OutilsJoueur.plus_proche(joueurs, global_position)
	if joueur == null:
		return
	var vers := joueur.global_position - global_position
	apparence.rotation.y = lerp_angle(apparence.rotation.y, atan2(vers.x, vers.z), minf(4.0 * delta, 1.0))
	_attaquer(delta)


func _verifier_le_plancher() -> void:
	if not sans_perte and personnage.obtenir_pv() <= plancher:
		au_plancher.emit()
