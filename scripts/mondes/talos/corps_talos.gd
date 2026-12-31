extends Node3D
## =============================================================================
## corps_talos.gd — La forme de bronze provisoire de Talos, faite de pièces du labyrinthe
## =============================================================================
## En attendant son modèle (choisi en galerie) : ses jambes sont des fûts de colonne, son
## torse un pilier, sa tête le buste de marbre, le tout en bronze verdi. talos.gd donne à
## chaque image où sont ses pieds, ses mains et son bassin (poser()) ; ce corps n'en fait
## que l'image. Aucune collision : on passe entre ses jambes.
##
## Ce qui se voit en plus : le bronze qui rougit (chauffer()), la lumière d'or au tibia
## (dorer()), le clou du talon qui luit quand le talon est découvert et sort d'un cran à
## chaque coup (clou()).

const FUT := "res://assets/lieux/labyrinthe/colonne-fut.glb"
const PILIER := "res://assets/lieux/labyrinthe/pilier.glb"
const BUSTE := "res://assets/lieux/labyrinthe/buste.glb"

var reglages: Dictionary
## Où sont les morceaux, dans le repère du monde (talos.gd les calcule).
var bassin := Vector3.ZERO
var pieds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var mains: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var devant := Vector3.FORWARD
var genoux := 0.0              # 0 debout, 1 à genoux
var penche := 0.0              # 0 droit, 1 penché en avant

var _bronze: StandardMaterial3D
var _tibias: Array[StandardMaterial3D] = []
var _or: StandardMaterial3D
var _cuisses: Array[MeshInstance3D] = []
var _jambes: Array[MeshInstance3D] = []
var _bras: Array[MeshInstance3D] = []
var _pieds: Array[MeshInstance3D] = []
var _mains: Array[MeshInstance3D] = []
var _clous: Array[MeshInstance3D] = []
var _torse: MeshInstance3D
var _tete: MeshInstance3D
var _fut: Mesh
var _haut_fut := 1.0
var _large_fut := 1.0
var _sortie_clou := 0.0


func _init(fiche: Dictionary) -> void:
	reglages = fiche
	name = "CorpsTalos"


func _ready() -> void:
	_bronze = StandardMaterial3D.new()
	var bronze := _couleur("bronze")
	_bronze.albedo_color = bronze.lerp(_couleur("vert_de_gris"), float(reglages["verdi"]))
	_bronze.metallic = 0.85
	_bronze.roughness = 0.42
	_bronze.emission_enabled = true
	_bronze.emission = Color.BLACK
	_or = StandardMaterial3D.new()
	_or.albedo_color = _couleur("or")
	_or.metallic = 1.0
	_or.roughness = 0.25
	_or.emission_enabled = true
	_or.emission = Color.BLACK
	var fut := _premier_maillage(FUT)
	_fut = fut if fut != null else CylinderMesh.new()
	var boite := _fut.get_aabb()
	_haut_fut = maxf(boite.size.y, 0.01)
	_large_fut = maxf(maxf(boite.size.x, boite.size.z), 0.01)
	for i in 2:
		var tibia: StandardMaterial3D = _bronze.duplicate()
		_tibias.append(tibia)
		_cuisses.append(_morceau(_fut, _bronze))
		_jambes.append(_morceau(_fut, tibia))
		_bras.append(_morceau(_fut, _bronze))
		var pied := BoxMesh.new()
		pied.size = Vector3(reglages["pied"][0], reglages["pied"][1], reglages["pied"][2])
		_pieds.append(_morceau(pied, _bronze))
		var main := BoxMesh.new()
		main.size = Vector3(0.9, 0.5, 1.2)
		_mains.append(_morceau(main, _bronze))
		var clou := CylinderMesh.new()
		clou.top_radius = 0.12
		clou.bottom_radius = 0.18
		clou.height = 0.5
		_clous.append(_morceau(clou, _or))
	var pilier := _premier_maillage(PILIER)
	_torse = _morceau(pilier if pilier != null else BoxMesh.new(), _bronze)
	var buste := _premier_maillage(BUSTE)
	_tete = _morceau(buste if buste != null else SphereMesh.new(), _bronze)


## Vrai si les pièces du labyrinthe ont été trouvées (sinon des formes simples).
func complet() -> bool:
	return _fut is ArrayMesh


## Le bronze rougit : 0 froid, 1 au plus chaud.
func chauffer(part: float) -> void:
	_bronze.emission = _couleur("cuivre_rouge") * clampf(part, 0.0, 1.0) * 1.6
	for tibia in _tibias:
		if tibia.emission.g < 0.3:  # le tibia doré garde son or
			tibia.emission = _bronze.emission


## La lumière d'or au tibia de [param jambe] (0 ou 1) ; -1 : aucune.
func dorer(jambe: int, part: float) -> void:
	for i in 2:
		_tibias[i].emission = _couleur("or") * clampf(part, 0.0, 1.0) * 2.5 if i == jambe else _bronze.emission


## Le clou du talon : [param luit] quand il est découvert ; [param sortie] de 0 à 1.
func clou(luit: bool, sortie: float) -> void:
	_or.emission = _couleur("or") * (2.0 if luit else 0.15)
	_sortie_clou = sortie


func _process(_delta: float) -> void:
	var cote := devant.cross(Vector3.UP).normalized()
	var epaules := bassin + Vector3.UP * lerpf(3.6, 2.8, penche) + devant * 2.2 * penche
	for i in 2:
		var signe := -1.0 if i == 0 else 1.0
		var hanche := bassin + cote * signe * 1.2
		var cheville := pieds[i] + Vector3.UP * 0.45
		var genou := (hanche + cheville) / 2.0 + devant * 0.5
		if genoux > 0.0:
			var a_genou := Vector3(hanche.x, pieds[i].y + 0.5, hanche.z) + devant * 1.4
			genou = genou.lerp(a_genou, genoux)
		_entre(_cuisses[i], hanche, genou, 1.25)
		_entre(_jambes[i], genou, cheville, 1.05)
		var pied := _pieds[i]
		pied.global_position = pieds[i] + Vector3.UP * float(reglages["pied"][1]) / 2.0
		pied.global_basis = _regard(devant.lerp(Vector3.DOWN, genoux * 0.8))
		var arriere := -devant.lerp(Vector3.DOWN, genoux * 0.8).normalized()
		var talon := pieds[i] + Vector3.UP * 0.3 + arriere * (float(reglages["pied"][2]) / 2.0 + 0.4 * _sortie_clou)
		_entre(_clous[i], talon - arriere * 0.25, talon + arriere * 0.25, 0.3)
		var epaule := epaules + cote * signe * 1.9
		_entre(_bras[i], epaule, mains[i], 0.85)
		_mains[i].global_position = mains[i]
		_mains[i].global_basis = _regard(devant)
	_entre(_torse, bassin, epaules + Vector3.UP * 0.4, 2.8)
	_tete.global_basis = _regard(devant)
	var boite := _tete.mesh.get_aabb()
	var echelle := 2.0 / maxf(boite.size.y, 0.01)
	_tete.global_basis = _tete.global_basis.scaled(Vector3.ONE * echelle)
	_tete.global_position = epaules + Vector3.UP * 0.3 - _tete.global_basis * Vector3(boite.get_center().x, boite.position.y, boite.get_center().z)


## Où sont les talons (pour la cible).
func talon(i: int) -> Vector3:
	return _clous[i].global_position


func hauteur_totale() -> float:
	return _tete.global_position.y + 2.0


# --- Outils ---------------------------------------------------------------------------

# Une colonne de [param a] à [param b], d'un diamètre de [param epais] m.
func _entre(morceau: MeshInstance3D, a: Vector3, b: Vector3, epais: float) -> void:
	var axe := b - a
	var longueur := maxf(axe.length(), 0.05)
	var haut := axe / longueur
	var droite := haut.cross(Vector3.FORWARD if absf(haut.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fond := droite.cross(haut).normalized()
	var base := Basis(droite * epais / _large_fut, haut * longueur / _haut_fut, fond * epais / _large_fut)
	if morceau.mesh != _fut:
		var b2 := morceau.mesh.get_aabb()
		base = Basis(droite * epais / maxf(b2.size.x, 0.01), haut * longueur / maxf(b2.size.y, 0.01), fond * epais / maxf(b2.size.z, 0.01))
	morceau.global_basis = base
	var centre := morceau.mesh.get_aabb().get_center()
	morceau.global_position = (a + b) / 2.0 - base * centre


func _regard(vers: Vector3) -> Basis:
	var avant := vers.normalized()
	if avant.length() < 0.01:
		avant = Vector3.FORWARD
	var haut := Vector3.UP if absf(avant.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	return Basis.looking_at(avant, haut, true)


func _morceau(maillage: Mesh, matiere: Material) -> MeshInstance3D:
	var morceau := MeshInstance3D.new()
	morceau.mesh = maillage
	morceau.material_override = matiere
	add_child(morceau)
	return morceau


static func _premier_maillage(fichier: String) -> Mesh:
	if not ResourceLoader.exists(fichier):
		return null
	var scene := (load(fichier) as PackedScene).instantiate()
	var trouves := ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
		func(n: Node) -> bool: return n is MeshInstance3D)
	var maillage: Mesh = trouves[0].mesh if not trouves.is_empty() else null
	scene.free()
	return maillage


func _couleur(cle: String) -> Color:
	var c: Array = reglages[cle]
	return Color(c[0], c[1], c[2])
