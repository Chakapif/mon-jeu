extends Node3D
## =============================================================================
## hache_volante.gd — La hache lancée : elle part, traverse la foule et revient
## =============================================================================
## Créée par pouvoirs.gd. Chaque ennemi prend un coup à l'aller et un au retour.
## Un mur ou un arbre lui fait faire demi-tour. Le retour suit le héros, sans
## jamais buter : on ne perd pas son arme.
##
## Avec des « rebonds » (touche allumée, quatre_coups.gd), elle va jusqu'au premier qu'elle
## touche, puis d'un ennemi à l'autre, et revient. Elle choisit le moins blessé, puis le plus
## loin : elle traverse ainsi tous ceux qui sont entre les deux. Sans personne d'autre à
## atteindre, elle file tout droit, comme éteinte.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Explosion := preload("res://scripts/explosion.gd")
const HAUTEUR := Vector3(0.0, 1.1, 0.0)
const TOURS_PAR_S := 3.5
const RETOUR_MAX_S := 3.0

var direction := Vector3.FORWARD
var distance := 14.0
var vitesse := 22.0
var rayon := 1.5
var degats := 0
var recul := 1.0
var chemin_modele := ""
var rebonds := 0          # 0 : tout droit, puis elle revient
var portee_rebond := 0.0  # mètres, d'un ennemi à l'autre
var passages := 0         # combien de fois au plus elle blesse le même, 0 : sans limite
## La capacité qui la lance, pour le fichier de partie.
var sort := ""
## Le compte de la touche allumée, {} éteinte (quatre_coups.gd).
var lancer := {}
var heros: Node3D
## Qui peut être touché : donné par pouvoirs.gd, qui connaît les règles.
var ennemis: Callable

var _parcouru := 0.0
var _revient := false
var _retour_depuis := 0.0
var _deja := {}  # identifiant d'ennemi -> true, vidé au demi-tour
var _coups := {}  # identifiant d'ennemi -> combien de fois elle l'a blessé
var _rebonds := 0
var _cible: Node3D  # celui où elle va, ou qu'elle vient de toucher
var _but := Vector3.INF  # là où il est, INF : elle file tout droit
var _lame: Node3D


func _ready() -> void:
	add_to_group("projectiles_joueur")
	_lame = Node3D.new()
	add_child(_lame)
	if chemin_modele != "":
		var modele := (load(chemin_modele) as PackedScene).instantiate() as Node3D
		modele.scale = Vector3.ONE * 1.6
		modele.rotation.z = PI / 2.0  # à plat : elle tourne comme une hélice
		_lame.add_child(modele)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(heros):
		queue_free()
		return
	_lame.rotate_y(TAU * TOURS_PAR_S * delta)
	var pas := vitesse * delta
	if _revient:
		_retour_depuis += delta
		var vers := heros.global_position + HAUTEUR - global_position
		if vers.length() <= pas + 0.5 or _retour_depuis > RETOUR_MAX_S:
			queue_free()
			return
		global_position += vers.normalized() * pas
	else:
		if _but != Vector3.INF:
			_suivre_sa_cible()
		var arrivee := global_position + direction * pas
		var mur := Explosion.obstacle(get_parent(), global_position, arrivee + direction * 0.3)
		_parcouru += pas
		if not mur.is_empty() or _parcouru >= distance:
			_repartir()
		else:
			global_position = arrivee
	for ennemi: Node3D in ennemis.call():
		var id := ennemi.get_instance_id()
		if _deja.has(id) or passages > 0 and _coups.get(id, 0) >= passages or Explosion.distance_au_corps(global_position, ennemi) > rayon:
			continue
		if rebonds > 0 and _but == Vector3.INF and not _revient:
			_cible = ennemi
			if _un_autre() != null:
				_aller_vers(ennemi)
		_deja[id] = true
		_coups[id] = _coups.get(id, 0) + 1
		get_node("/root/Debug").annoncer_coup(sort, lancer)
		CoupDonne.porter(ennemi, roundi(degats * Styles.facteur_contre(get_node("/root/Joueur"), ennemi)))
		if is_instance_valid(ennemi) and ennemi.has_method("repousser"):
			ennemi.repousser(direction if not _revient else -direction, recul)


# --- D'un ennemi à l'autre ------------------------------------------------------------

# Au bout de sa course : vers un autre s'il lui reste des rebonds, sinon vers le héros.
func _repartir() -> void:
	var suivant := _un_autre() if _rebonds < rebonds else null
	if suivant != null:
		_rebonds += 1
		_aller_vers(suivant)
		return
	_revient = true
	_deja.clear()
	if rebonds > 0:
		direction = (global_position - heros.global_position).normalized()  # au retour, il pousse à l'envers
		get_node("/root/Debug").noter("combat", "hache allumée : %d rebond(s), %d ennemi(s) touché(s)" % [_rebonds, _coups.size()])


# Celui qu'elle a le moins blessé, puis le plus loin. Jamais celui qu'elle quitte, ni derrière
# un mur. null : personne.
func _un_autre() -> Node3D:
	var choisi: Node3D = null
	var mieux := Vector2(INF, 0.0)
	for ennemi: Node3D in ennemis.call():
		var ecart := Explosion.distance_au_corps(global_position, ennemi)
		var note := Vector2(_coups.get(ennemi.get_instance_id(), 0), -ecart)
		if ennemi != _cible and ecart <= portee_rebond and note.x < passages and note < mieux \
				and Explosion.voit(get_parent(), global_position, ennemi.global_position + Explosion.HAUTEUR_CORPS, ennemi):
			choisi = ennemi
			mieux = note
	return choisi


# Ceux qu'elle frôle encore viennent d'être blessés : ils ne le sont pas deux fois de suite.
func _aller_vers(ennemi: Node3D) -> void:
	_cible = ennemi
	_but = ennemi.global_position + HAUTEUR
	_parcouru = 0.0
	for id: int in _deja.keys():
		var frole := instance_from_id(id) as Node3D
		if frole == null or Explosion.distance_au_corps(global_position, frole) > rayon:
			_deja.erase(id)


# Mort en route, elle va jusqu'où il était. Plus rapide qu'elle, elle le laisse.
func _suivre_sa_cible() -> void:
	var reste := global_position.distance_to(_but)
	if is_instance_valid(_cible) and _cible.est_vivant():
		_but = _cible.global_position + HAUTEUR
		reste = Explosion.distance_au_corps(global_position, _cible)
	direction = (_but - global_position).normalized()
	distance = minf(_parcouru + reste, 2.0 * portee_rebond)
