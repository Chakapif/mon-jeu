extends Node3D
## =============================================================================
## cloche.gd — La cloche de la cour : elle sonne quand le château est ouvert
## =============================================================================
## Une cloche pendue à un portique de bois : en bronze terni quand « objets_realistes »
## est allumé, aux mêmes cotes et avec la même collision. sonner() la fait balancer. Son évènement
## sonore est un réglage, vide tant que le son n'est pas fourni.

## Sur la carte d'essai, la cloche de bronze remplace l'ancienne, même sans les objets réalistes (remplacements.json).
const MODELE := "res://assets/quaternius/chateau/cloche.glb"
const BOIS := preload("res://assets/quaternius/maison-modulaire/T_WoodTrim_BaseColor.png")
const Calques := preload("res://scripts/calques.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const ECHELLE := 1.5
const HAUTEUR_POUTRE := 2.7  # m
const ECART := 0.95          # m, du milieu à un poteau
const BALANCEMENT := 38.0    # degrés, au plus fort
const ALLER_RETOUR := 0.9    # s

## "position", "cap_degres", "duree_s", "son" (data/chateau_cassable.json).
var reglages: Dictionary

var _battant: Node3D
var _restant := 0.0


func _ready() -> void:
	name = "Cloche"
	var ou: Array = reglages["position"]
	position = Vector3(ou[0], ou[1], ou[2])
	rotation_degrees.y = reglages["cap_degres"]
	_monter_le_portique()
	_battant = Node3D.new()
	_battant.position.y = HAUTEUR_POUTRE - 0.12
	add_child(_battant)
	var cloche: Node3D
	if ObjetsRealistes.actif():
		cloche = ObjetsRealistes.decor("cloche")  # son origine est à l'axe
		get_node("/root/Debug").noter("objets", "Cloche : modèle %s" % cloche.scene_file_path.get_file())
	else:
		var chemin := Remplacements.chemin(MODELE)
		cloche = (load(chemin) as PackedScene).instantiate()
		if chemin == MODELE:
			cloche.scale = Vector3.ONE * ECHELLE
			cloche.position.y = -0.73 * ECHELLE
		# sinon la cloche de bronze : son origine est à l'axe, à la taille de l'ancienne agrandie de ECHELLE
	_battant.add_child(cloche)


# Deux poteaux, une poutre, des pieds et des écharpes ; un seul corps à contourner.
func _monter_le_portique() -> void:
	var corps := StaticBody3D.new()
	corps.name = "Portique"
	add_child(corps)
	if ObjetsRealistes.actif():
		corps.add_child(ObjetsRealistes.decor("portique"))
	else:
		_clouer(corps)
	for cote: float in [-1.0, 1.0]:
		var forme := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = Vector3(0.24, HAUTEUR_POUTRE, 0.5)
		forme.shape = boite
		forme.position = Vector3(cote * ECART, HAUTEUR_POUTRE / 2.0, 0)
		corps.add_child(forme)


# L'ancien portique, en blocs.
func _clouer(corps: Node3D) -> void:
	var bois := StandardMaterial3D.new()
	bois.albedo_texture = BOIS
	bois.albedo_color = Color(0.62, 0.55, 0.48)
	bois.uv1_triplanar = true
	bois.uv1_scale = Vector3.ONE * 0.6
	for cote: float in [-1.0, 1.0]:
		_poutre(corps, bois, Vector3(cote * ECART, HAUTEUR_POUTRE / 2.0, 0), Vector3(0.2, HAUTEUR_POUTRE, 0.2))
		_poutre(corps, bois, Vector3(cote * ECART, 0.1, 0), Vector3(0.24, 0.2, 1.3))
		for face: float in [-1.0, 1.0]:
			_poutre(corps, bois, Vector3(cote * ECART, 0.5, face * 0.33), Vector3(0.12, 0.95, 0.12), Vector3(-face * 38.0, 0, 0))
	_poutre(corps, bois, Vector3(0, HAUTEUR_POUTRE, 0), Vector3(ECART * 2.0 + 0.7, 0.24, 0.24))


func _poutre(parent: Node3D, bois: Material, centre: Vector3, taille: Vector3, angles := Vector3.ZERO) -> void:
	var maille := BoxMesh.new()
	maille.size = taille
	maille.material = bois
	var piece := MeshInstance3D.new()
	piece.mesh = maille
	piece.position = centre
	piece.rotation_degrees = angles
	parent.add_child(piece)


func sonne() -> bool:
	return _restant > 0.0


func sonner() -> void:
	_restant = reglages["duree_s"]
	get_node("/root/Debug").noter("château", "la cloche sonne")
	var sons := get_node_or_null("/root/Sons")
	# Un son provisoire n'existe que là où sa couche est allumée : ailleurs, rien.
	if reglages["son"] != "" and sons != null and sons.evenements.has(reglages["son"]):
		sons.jouer(reglages["son"], global_position)


func _process(delta: float) -> void:
	if _restant <= 0.0:
		return
	_restant = maxf(_restant - delta, 0.0)
	var duree: float = reglages["duree_s"]
	var force := minf(_restant / (duree * 0.6), 1.0)  # il s'éteint doucement
	_battant.rotation_degrees.x = sin((duree - _restant) / ALLER_RETOUR * TAU) * BALANCEMENT * force
