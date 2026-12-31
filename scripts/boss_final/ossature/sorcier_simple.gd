extends SorcierCombat
## =============================================================================
## sorcier_simple.gd — Le Sorcier de l'ossature, en attendant le vrai
## =============================================================================
## Deux attaques à tour de rôle, annoncées 2,5 s : une zone rouge sous un joueur,
## dont on sort (dash ou course), puis une onde jaune sur toute la dalle, qu'on pare
## au bouclier. Il ne quitte pas le milieu.

const CoupDore := preload("res://scripts/coup_dore.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const ROUGE := Color(1.0, 0.1, 0.1, 0.45)
const JAUNE := Color(1.0, 0.85, 0.1, 0.35)

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")["sorcier_simple"]
var _attente := float(_reglages["entre_deux_s"])
var _jaune := true         # la prochaine passe à l'autre couleur : rouge d'abord
var _annonce: Node3D       # le dessin de l'attaque en cours
var _centre: Vector3


func _attaquer(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	if _annonce == null:
		_annoncer()
	else:
		_frapper()


func _annoncer() -> void:
	_jaune = not _jaune
	_attente = float(_reglages["annonce_s"])
	var vise := OutilsJoueur.plus_proche(joueurs, global_position)
	_centre = global_position if _jaune else vise.global_position
	var repere := Node3D.new()
	add_child(repere)
	repere.top_level = true
	repere.global_position = _centre
	# L'onde se dessine autour de lui : la dalle entière dirait qu'il faut fuir.
	EffetsDanger.disque(repere, taille * 1.5 if _jaune else float(_reglages["rouge_rayon"]),
		JAUNE if _jaune else ROUGE)
	_annonce = repere
	jouer("grand_sort" if _jaune else "frappe")


func _frapper() -> void:
	var rayon := float(_reglages["jaune_rayon" if _jaune else "rouge_rayon"])
	EffetsSorts.explosion(get_parent(), _centre, taille * 1.5 if _jaune else rayon)
	for joueur in joueurs:
		if not OutilsJoueur.vivant(joueur):
			continue
		var ecart: Vector3 = joueur.global_position - _centre
		if Vector2(ecart.x, ecart.z).length() > rayon or absf(ecart.y) > 4.0:
			continue
		if _jaune and OutilsJoueur.combat(joueur).bloque_le_coup():
			punitions.payer_la_parade(joueur, "eau", "touche", self)
			continue
		if _jaune:
			CoupDore.toucher(joueur, "coup doré", self, false)
		punitions.appliquer(joueur, "eau", "touche", self)
	_effacer()
	_attente = float(_reglages["entre_deux_s"])


func _cesser() -> void:
	_effacer()
	_attente = float(_reglages["entre_deux_s"])


func _effacer() -> void:
	if _annonce != null:
		_annonce.queue_free()
		_annonce = null
