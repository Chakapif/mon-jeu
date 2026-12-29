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
const Fissures := preload("res://scripts/boss_final/commun/fissures.gd")

## Ceux qui se battent contre lui.
var joueurs: Array = []
## Les éléments posés dans le Néant (la liste du combat, tenue à jour).
var elements: Array = []
var punitions: Punitions
## En mètres : 2 au début, 10 au dernier assaut.
var taille := 2.0
var se_bat := false

## Ce que montre sa barre de vie quand elle est pleine ; 0 : toute sa vie.
var barre_pleine := 0

var _croissance: Tween
var _fissures := Fissures.new()
var _gonfle := 0.0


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
	jouer("attente")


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
	jouer("a_terre")


## Un geste de la liste « gestes » d'ossature.json. [param _dans] : secondes avant son moment
## fort, pour un corps qui sait l'attendre.
func jouer(geste: String, _dans := -1.0) -> void:
	apparence.jouer(_fiche()["gestes"][geste])


## Change de taille en [param duree] secondes (0 : tout de suite).
func grandir(voulue: float, duree := 0.0) -> void:
	if _croissance != null:
		_croissance.kill()
	if duree <= 0.0:
		_a_la_taille(voulue)
		return
	_croissance = create_tween()
	_croissance.tween_method(_a_la_taille, taille, voulue, duree).set_trans(Tween.TRANS_BACK)


## Il va exploser, [param avance] de 0 à 1 : il gonfle et se fend. Moins de 0 : c'est fini.
## [param fiche] : « couleur » et « gonfle » ; sans elle, celles du dernier assaut.
func menacer(avance: float, fiche: Dictionary = ReglagesBossFinal.lire("ossature")["assaut"]) -> void:
	if avance < 0.0:
		_fissures.retirer()
	elif _gonfle == 0.0 and _fissures.vide():
		_fissures.poser(apparence, Color(fiche["couleur"]))
	_fissures.montrer(maxf(avance, 0.0))
	_gonfle = maxf(avance, 0.0) * float(fiche["gonfle"])
	_a_la_taille(taille)


## Vaincu : il s'écroule et reste à genoux.
func s_agenouiller() -> void:
	apparence.figer(_fiche()["gestes"]["a_terre"], float(_fiche()["genoux"]))


# --- À écrire dans le module --------------------------------------------------

## Il a explosé en [param centre] : tout le sol se brise en [param duree] secondes. Rien
## que l'image : personne ne tombe.
func briser_le_sol(_centre: Vector3, _duree: float) -> void:
	pass


## La vue garde le recul qu'elle a, même s'il rapetisse ; faux : elle reprend sa place.
func tenir_la_vue(_oui: bool) -> void:
	pass


## Ce que le journal de combat dit d'un joueur tombé du Néant sans l'Esprit du vent.
func nom_de_la_chute(_joueur: Node3D) -> String:
	return "chute mortelle"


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
	apparence.scale = Vector3.ONE * metres / float(_fiche()["taille"]) * (1.0 + _gonfle)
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
	if personnage.obtenir_pv() <= plancher:
		au_plancher.emit()
