extends Node3D
## =============================================================================
## decor_monde.gd — Les arbres et les rochers d'un monde, d'après decor.json
## =============================================================================
##     DecorMonde.semer(self, "nord")
##
## decor.json (écrit par outils/mondes/fabriquer.py) : [modèle, x, z, angle, taille].
## Le nœud s'appelle « Decors » et se range comme scenes/forest_far.tscn : un corps par
## tronc, et des paquets MultiMesh « Arbres_… ». Couper, miner, contourner et s'effacer
## devant la caméra passent donc par arbres.gd, sans rien de neuf. Les paquets sont
## découpés en cases de CASE mètres : ce qui est derrière la caméra ne se dessine pas.

const Monde := preload("res://scripts/monde/monde.gd")
const Calques := preload("res://scripts/calques.gd")
const Arbres := preload("res://scripts/arbres.gd")
const DOSSIER := "res://assets/kaykit/forest/Assets/gltf/"
## La forme de chaque sorte de rocher, calculée d'avance (outils/mondes/cuire_formes.gd) : jusqu'à 100 ms
## pièce, elle arrêterait l'image. Pas dans un autre fil : le moteur y attend le fil du jeu, et tout se bloque.
const FORMES := "res://assets/mondes/formes_du_decor.res"
const CASE := 128.0        # m
const VUS_JUSQU_A := 420.0 # m : plus loin, le brouillard et le relief suffisent
const RAYON_TRONC := 0.22  # m, pour un modèle à sa taille d'origine
const HAUTEUR_TRONC := 3.5
const PIERRE_BASSE := 0.6  # une pierre plus petite que cette taille ne bloque rien : on marche dessus

const CORPS_PAR_ETAPE := 60  # quand on le pose pendant le jeu (pays_voisin.gd)

var _maillages := {}
var _formes := {}
var _corps: Array = []     # [modèle, repère] de ce qui bloque
var _paquets := {}         # case et modèle -> [modèle, repères]


static func semer(parent: Node, nom: String) -> Node3D:
	var decor := neuf()
	decor.preparer(nom, Monde.relief(nom))
	for etape: Callable in decor.etapes():
		etape.call()
	parent.add_child(decor)
	return decor


static func neuf() -> Node3D:
	var decor := (load("res://scripts/monde/decor_monde.gd") as GDScript).new() as Node3D
	decor.name = "Decors"
	return decor


## La place de chaque chose, sans toucher aux nœuds : peut tourner dans un autre fil.
func preparer(nom: String, relief: Monde.Relief) -> void:
	var chemin := Monde.DONNEES + nom + "/decor.json"
	if not FileAccess.file_exists(chemin):
		return
	for chose: Array in JSON.parse_string(FileAccess.get_file_as_string(chemin)):
		var modele: String = chose[0]
		var taille := float(chose[4])
		var pied := Vector3(chose[1], relief.hauteur(chose[1], chose[2]) - 0.05 * taille, chose[2])
		var t := Transform3D(Basis(Vector3.UP, deg_to_rad(chose[3])).scaled(Vector3.ONE * taille), pied)
		var case := "%d_%d_%s" % [floori(pied.x / CASE), floori(pied.z / CASE), modele]
		if not _paquets.has(case):
			_paquets[case] = [modele, []]
		_paquets[case][1].append(t)
		if modele.begins_with(Arbres.ARBRE) or taille >= PIERRE_BASSE:
			_corps.append([modele, t])


## Ce qui reste à faire dans le fil du jeu, en petits morceaux.
func etapes() -> Array[Callable]:
	var liste: Array[Callable] = []
	for debut in range(0, _corps.size(), CORPS_PAR_ETAPE):
		liste.append(_poser_des_corps.bind(debut))
	for case: String in _paquets:
		liste.append(_poser_un_paquet.bind(case))
	return liste


func _poser_des_corps(debut: int) -> void:
	for un: Array in _corps.slice(debut, debut + CORPS_PAR_ETAPE):
		_poser_le_corps(un[0], un[1])


func _poser_un_paquet(case: String) -> void:
	_poser_le_paquet(case, _paquets[case][0], _paquets[case][1])


func _poser_le_corps(modele: String, t: Transform3D) -> void:
	var arbre := modele.begins_with(Arbres.ARBRE)
	var corps := StaticBody3D.new()
	corps.name = "%s_%d" % ["TreeMonde" if arbre else Arbres.ROCHER, get_child_count()]
	corps.collision_layer = Calques.ARBRES if arbre else Calques.DECOR
	corps.transform = t
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = _forme(modele)
	if arbre:
		collision.position.y = HAUTEUR_TRONC / 2.0
	corps.add_child(collision)
	add_child(corps)


func _forme(modele: String) -> Shape3D:
	if not _formes.has(modele):
		_formes[modele] = _tronc() if modele.begins_with(Arbres.ARBRE) else _forme_de_rocher(modele)
	return _formes[modele]


func _forme_de_rocher(modele: String) -> Shape3D:
	if ResourceLoader.exists(FORMES):
		var cuites: Dictionary = load(FORMES).get_meta("formes")
		if cuites.has(modele):
			return cuites[modele]
	return calculer_la_forme(modele)


func calculer_la_forme(modele: String) -> ConvexPolygonShape3D:
	return _maillage(modele).create_convex_shape(true, true)


func _tronc() -> CapsuleShape3D:
	var tronc := CapsuleShape3D.new()
	tronc.radius = RAYON_TRONC
	tronc.height = HAUTEUR_TRONC
	return tronc


func _poser_le_paquet(case: String, modele: String, places: Array) -> void:
	var paquet := MultiMeshInstance3D.new()
	paquet.name = "Arbres_" + case
	paquet.multimesh = MultiMesh.new()
	paquet.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	paquet.multimesh.mesh = _maillage(modele)
	paquet.multimesh.instance_count = places.size()
	# D'un bloc : nature.gd relit ce tampon, et sans écran Godot ne garde que celui-là.
	var tampon := PackedFloat32Array()
	for t: Transform3D in places:
		var b := t.basis
		tampon.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y,
			b.x.z, b.y.z, b.z.z, t.origin.z]))
	paquet.multimesh.buffer = tampon
	paquet.visibility_range_end = VUS_JUSQU_A
	add_child(paquet)


func _maillage(modele: String) -> Mesh:
	if not _maillages.has(modele):
		# Les arbres ont une lettre de variante en plus : Tree_1_A.
		var fichier := modele + ("_A" if modele.begins_with(Arbres.ARBRE) else "") + "_Color1.gltf"
		var scene := (load(DOSSIER + fichier) as PackedScene).instantiate()
		var dessins := scene.find_children("*", "MeshInstance3D", true, false)
		_maillages[modele] = ((scene if scene is MeshInstance3D else dessins[0]) as MeshInstance3D).mesh
		scene.free()
	return _maillages[modele]
