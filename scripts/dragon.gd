extends Path3D
## =============================================================================
## dragon.gd — Un gros dragon qui tourne en rond au-dessus du joueur
## =============================================================================
## À poser dans une carte : ajouter `scenes/dragon_volant.tscn` n'importe où
## dans la scène. Il trouve le joueur par son groupe, et le décor autour de lui.
## Le retirer suffit à l'enlever.
## Pur décor : aucune collision, aucun groupe, il n'attaque pas et ne se cible pas.
##
## Le cercle est ce Path3D ; le dragon le suit avec un PathFollow3D. Le centre du
## cercle rattrape le joueur en douceur, et l'altitude monte devant le relief,
## les arbres, le château et les nœuds du groupe `GROUPE_OBSTACLES`.
##
## Un nœud de ce groupe est posé au centre horizontal de l'obstacle et porte les
## métadonnées "rayon" (m) et "sommet" (altitude monde du point le plus haut).

## Tout ce qui dépend du modèle est ici. Pour en changer : ajouter une entrée et
## choisir son nom dans `modele`.
const MODELES := {
	"na3ee1": {
		"scene": "res://assets/dragons/na3ee1/dragon.glb",
		"battement": "vol",
		"plane": "plane",
		"envergure": 14.6,      ## à l'échelle 1
		"centre": 2.5,          ## hauteur du milieu du corps : c'est lui qui suit le cercle
		"orientation_deg": 0.0, ## tour à ajouter pour que la tête regarde vers +Z
	},
}
const GROUPE_OBSTACLES := "obstacles_volants"
const GROUPE_JOUEUR := "joueur"
## Voisins du joueur qui bougent : ce ne sont pas des obstacles.
const IGNORES := ["Player", "Ennemis", "BulleEnnemis", "Pnjs"]
const CASE := 10.0
const DEMI_CARTE := 260.0

@export var modele := "na3ee1"
@export_group("Vol")
## Envergure à l'écran, en mètres.
@export var envergure := 28.0
## Altitude au-dessus du joueur, en mètres.
@export var hauteur := 30.0
## Rayon du cercle, en mètres.
@export var rayon := 40.0
## Durée d'un tour, en secondes.
@export var duree_tour := 25.0
## Distance minimale entre le milieu du corps et ce qui est dessous.
@export var garde := 12.0
@export var inclinaison_deg := 20.0
@export_group("Battements")
## 1 = un battement toutes les 2,8 s.
@export var vitesse_battement := 1.0
@export var battements_avant_plane := 3
@export var duree_plane := 5.0
## Fondu entre le battement et le vol plané, en secondes.
@export var fondu := 1.2
@export_group("")

var _joueur: Node3D
var _suiveur := PathFollow3D.new()
var _animation: AnimationPlayer
var _fiche: Dictionary
var _centre := Vector3.ZERO
var _vitesse := Vector3.ZERO
var _altitude_voulue := 0.0
var _attente_mesure := 0.0
var _sommets := PackedFloat32Array()
var _cote := int(2.0 * DEMI_CARTE / CASE)
var _battements := 0
var _plane_restant := 0.0
var _position_clip := 0.0


func _ready() -> void:
	_construire_cercle()
	_construire_dragon()
	set_process(false)
	# Le joueur et le décor doivent être en place avant d'être cherchés.
	await get_tree().process_frame
	_joueur = get_tree().get_first_node_in_group(GROUPE_JOUEUR) as Node3D
	if _joueur == null:
		push_error("dragon.gd : aucun nœud dans le groupe « %s », le dragon reste au sol."
				% GROUPE_JOUEUR)
		return
	relever_obstacles()
	_centre = _joueur.global_position
	_centre.y = _altitude_cible()
	_altitude_voulue = _centre.y
	global_position = _centre
	set_process(true)


func _construire_cercle() -> void:
	# Quatre arcs de Bézier : la constante donne un cercle à 0,03 % près.
	var c := Curve3D.new()
	var t := rayon * 0.5523
	for i in 5:
		var a := i * PI / 2.0
		var point := Vector3(cos(a), 0.0, sin(a)) * rayon
		var tangente := Vector3(-sin(a), 0.0, cos(a)) * t
		c.add_point(point, -tangente, tangente)
	curve = c
	_suiveur.rotation_mode = PathFollow3D.ROTATION_Y
	_suiveur.use_model_front = true
	add_child(_suiveur)


func _construire_dragon() -> void:
	# Le virage va vers la droite du dragon : il penche de ce côté.
	var penche := Node3D.new()
	penche.name = "Inclinaison"
	penche.rotation.z = deg_to_rad(inclinaison_deg)
	_suiveur.add_child(penche)
	_fiche = MODELES[modele]
	var dragon: Node3D = load(_fiche["scene"]).instantiate()
	var echelle: float = envergure / _fiche["envergure"]
	dragon.scale = Vector3.ONE * echelle
	dragon.position.y = -_fiche["centre"] * echelle
	dragon.rotation.y = deg_to_rad(_fiche["orientation_deg"])
	penche.add_child(dragon)
	_animation = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	_animation.play(_fiche["battement"], -1, vitesse_battement)


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_suiveur.progress_ratio = fposmod(_suiveur.progress_ratio + delta / duree_tour, 1.0)

	_attente_mesure -= delta
	if _attente_mesure <= 0.0:
		_attente_mesure = 0.25
		_altitude_voulue = _altitude_cible()

	# Ressort amorti : la vitesse du centre ne saute jamais.
	var but := _joueur.global_position
	_vitesse.x += (6.25 * (but.x - _centre.x) - 5.0 * _vitesse.x) * delta
	_vitesse.z += (6.25 * (but.z - _centre.z) - 5.0 * _vitesse.z) * delta
	_vitesse.y += (1.44 * (_altitude_voulue - _centre.y) - 2.4 * _vitesse.y) * delta
	_centre += _vitesse * delta
	global_position = _centre
	# Dernier filet, si le joueur file droit sur une montagne.
	var dragon := _suiveur.global_position
	var plancher := sommet_sous(dragon, envergure / 2.0) + garde * 0.5
	if dragon.y < plancher:
		_centre.y += plancher - dragon.y
		_vitesse.y = maxf(_vitesse.y, 0.0)
		global_position = _centre

	_battre_des_ailes(delta)


## Plus haute des deux : au-dessus du joueur, ou au-dessus des obstacles que le
## dragon va survoler dans les huit prochaines secondes.
func _altitude_cible() -> float:
	var voulue := _joueur.global_position.y + hauteur
	var avance := Vector3(_vitesse.x, 0.0, _vitesse.z)
	var longueur := curve.get_baked_length()
	for seconde in 9:
		var p := curve.sample_baked(fposmod(
				_suiveur.progress + longueur * seconde / duree_tour, longueur))
		p += _centre + avance * minf(seconde, 2.0)
		voulue = maxf(voulue, sommet_sous(p, envergure / 2.0) + garde)
	return voulue


## Quelques battements, puis un moment de vol plané, en fondu.
func _battre_des_ailes(delta: float) -> void:
	if _plane_restant > 0.0:
		_plane_restant -= delta
		if _plane_restant <= 0.0:
			_animation.play(_fiche["battement"], fondu, vitesse_battement)
			_position_clip = 0.0
		return
	var position_clip := _animation.current_animation_position
	if position_clip < _position_clip:
		_battements += 1
	_position_clip = position_clip
	if _battements >= battements_avant_plane:
		_battements = 0
		_plane_restant = duree_plane
		_animation.play(_fiche["plane"], fondu)


## Altitude du plus haut obstacle à moins de `marge` mètres (à la case près).
func sommet_sous(point: Vector3, marge: float) -> float:
	var haut := 0.0
	for x in range(_indice(point.x - marge), _indice(point.x + marge) + 1):
		for z in range(_indice(point.z - marge), _indice(point.z + marge) + 1):
			haut = maxf(haut, _sommets[x * _cote + z])
	for noeud in get_tree().get_nodes_in_group(GROUPE_OBSTACLES):
		var ecart: Vector3 = noeud.global_position - point
		if Vector2(ecart.x, ecart.z).length() <= marge + float(noeud.get_meta("rayon", 0.0)):
			haut = maxf(haut, float(noeud.get_meta("sommet", 0.0)))
	return haut


func _indice(v: float) -> int:
	return clampi(int((v + DEMI_CARTE) / CASE), 0, _cote - 1)


## Note, pour chaque case de la carte, l'altitude du plus haut élément du décor.
func relever_obstacles() -> void:
	_sommets.resize(_cote * _cote)
	_sommets.fill(0.0)
	if _joueur == null:
		return
	# La carte est la scène qui contient le joueur.
	var carte := _joueur.get_parent()
	for forme in carte.find_children("*", "GeometryInstance3D", true, false):
		if not _est_du_decor(forme, carte):
			continue
		if forme is MultiMeshInstance3D and forme.multimesh != null:
			var boite: AABB = forme.multimesh.mesh.get_aabb()
			for i in forme.multimesh.instance_count:
				_noter(forme.global_transform
						* forme.multimesh.get_instance_transform(i) * boite)
		elif forme is MeshInstance3D and forme.mesh != null:
			var boite: AABB = forme.global_transform * forme.get_aabb()
			if maxf(boite.size.x, boite.size.z) <= 4.0 * CASE:
				_noter(boite)
				continue
			# Grand maillage (le relief) : sommet par sommet.
			for s in forme.mesh.get_surface_count():
				for v: Vector3 in forme.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					_noter(AABB(forme.global_transform * v, Vector3.ZERO))


# Faux pour ce dragon, les personnages, l'interface et ce qui bouge.
func _est_du_decor(forme: Node, carte: Node) -> bool:
	var noeud := forme
	while noeud != carte and noeud != null:
		if noeud == self or noeud is CharacterBody3D or noeud is CanvasLayer \
				or (noeud.get_parent() == carte and String(noeud.name) in IGNORES):
			return false
		noeud = noeud.get_parent()
	return true


func _noter(boite: AABB) -> void:
	for x in range(_indice(boite.position.x), _indice(boite.end.x) + 1):
		for z in range(_indice(boite.position.z), _indice(boite.end.z) + 1):
			_sommets[x * _cote + z] = maxf(_sommets[x * _cote + z], boite.end.y)
