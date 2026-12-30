class_name Fantome
extends Node3D
## =============================================================================
## fantome.gd — Le fantôme d'un miniboss vaincu, qui aide le Sorcier
## =============================================================================
## Racine de scenes/boss_final/<module>/fantome.tscn. Le combat final appelle
## attaquer(joueur) à son tour ; un cri l'annonce, l'attaque part « annonce_s »
## secondes plus tard, puis le signal finie. Une seule attaque par fantôme, celle
## apprise sur sa plateforme.
##
## Un module hérite de cette classe et écrit _annoncer() (le dessin au sol) et
## _frapper() (l'attaque ; « await » permis). Entre deux attaques il est caché.
## Il écrit aussi _silhouette() : à la fin, les fantômes emportent le Sorcier.

signal crie
signal finie

## « air », « eau », « feu », « terre » ou « foudre ».
@export var element := ""
## Son cri. Vide : silence.
@export var cri: AudioStream
## Secondes entre le cri et l'attaque (0 : la valeur commune, commun.json).
@export var annonce_s := 0.0

## Celui qu'il vise.
var cible: Node3D

var _attaque := 0  # rang de l'attaque en cours, 0 : au repos
var _rang := 0
var _attente := -1.0


func _ready() -> void:
	visible = false


func attaquer(joueur: Node3D) -> void:
	if en_attaque():
		return
	_rang += 1
	_attaque = _rang
	cible = joueur
	visible = true
	Punitions.noter("fantôme %s : il attaque" % element)
	_crier()
	_annoncer(joueur)
	_attente = annonce_s if annonce_s > 0.0 else float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"])


func en_attaque() -> bool:
	return _attaque > 0


## Coupe l'attaque en cours : il disparaît, sans le signal finie.
func arreter() -> void:
	_attaque = 0
	_attente = -1.0
	visible = false
	_effacer()


## Le Sorcier est vaincu : il se montre sans attaquer, pour partir avec lui. Son corps
## suit de nouveau ce nœud, car une attaque l'a souvent laissé au loin, ou caché.
func se_montrer() -> void:
	visible = true
	var corps := _silhouette()
	if corps == null:
		return
	corps.top_level = false
	corps.position = Vector3.ZERO
	corps.rotation = Vector3.ZERO
	corps.visible = true
	corps.reset_physics_interpolation()


# --- À écrire dans le module --------------------------------------------------

## L'annonce : dessin au sol, silhouette qui apparaît.
func _annoncer(_joueur: Node3D) -> void:
	pass


## L'attaque elle-même. Elle est finie quand la fonction rend la main.
func _frapper(_joueur: Node3D) -> void:
	pass


## Retire ce que _annoncer() et _frapper() ont dessiné.
func _effacer() -> void:
	pass


## Son corps, prêt à partir avec le Sorcier : 3 à 5 m, en vol, rien au sol. À écrire si
## _effacer() le cache ou s'il est en « top_level ». null : il suit déjà ce nœud.
func _silhouette() -> Node3D:
	return null


# ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _attente < 0.0:
		return
	_attente -= delta
	if _attente <= 0.0:
		_attente = -1.0
		_lancer()


func _lancer() -> void:
	var rang := _attaque
	if is_instance_valid(cible):
		@warning_ignore("redundant_await")  # un module peut attendre dans _frapper()
		await _frapper(cible)
	if rang != _attaque:
		return  # coupée entre-temps
	_attaque = 0
	visible = false
	_effacer()
	finie.emit()


func _crier() -> void:
	crie.emit()
	if cri == null:
		return
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = cri
	lecteur.bus = &"Bruitages"
	lecteur.unit_size = 30.0
	lecteur.finished.connect(lecteur.queue_free)
	add_child(lecteur)
	lecteur.play()
