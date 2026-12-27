extends Node3D
## =============================================================================
## boss_forme.gd — Forme provisoire du dragon, faite de volumes simples
## =============================================================================
## Sert tant que le modèle n'est pas là (ou s'il manque). Mêmes gestes, mimés
## grossièrement ; la tête qui recule et celle qui balance restent très
## visibles. La tête regarde vers +Z, les pieds sont à y = 0.

var _cou: Node3D
var _patte: Node3D
var _corps: Node3D
var _geste := "attente"
var _duree := 0.0
var _temps := 0.0


func _ready() -> void:
	_corps = Node3D.new()
	add_child(_corps)
	var peau := _matiere(Color(0.45, 0.1, 0.12))
	var corne := _matiere(Color(0.9, 0.85, 0.7))
	_volume(_corps, Vector3(2.6, 2.0, 4.0), Vector3(0.0, 2.2, -0.3), peau)
	_volume(_corps, Vector3(0.8, 0.8, 2.6), Vector3(0.0, 2.0, -3.4), peau)  # queue
	for x in [-1.1, 1.1]:
		_volume(_corps, Vector3(0.7, 1.4, 0.8), Vector3(x, 0.7, -1.6), peau)
	_volume(_corps, Vector3(0.7, 1.4, 0.8), Vector3(-1.1, 0.7, 1.2), peau)
	_patte = Node3D.new()
	_patte.position = Vector3(1.1, 1.4, 1.2)
	_corps.add_child(_patte)
	_volume(_patte, Vector3(0.7, 1.4, 0.8), Vector3(0.0, -0.7, 0.0), peau)
	_cou = Node3D.new()
	_cou.position = Vector3(0.0, 2.8, 1.5)
	_corps.add_child(_cou)
	_volume(_cou, Vector3(0.9, 0.9, 1.8), Vector3(0.0, 0.4, 0.6), peau)
	_volume(_cou, Vector3(1.3, 1.0, 1.4), Vector3(0.0, 0.9, 1.7), peau)  # tête
	for x in [-0.5, 0.5]:
		_volume(_cou, Vector3(0.22, 0.9, 0.22), Vector3(x, 1.7, 1.3), corne)


func poser(geste: String, duree := 0.0) -> void:
	_geste = geste
	_duree = duree
	_temps = 0.0


## Angle du cou, pour les tests : négatif quand la tête part en arrière.
func inclinaison_tete() -> float:
	return _cou.rotation.x


func _process(delta: float) -> void:
	_temps += delta
	var part := clampf(_temps / _duree, 0.0, 1.0) if _duree > 0.0 else 0.0
	var cou := Vector3.ZERO
	var patte := 0.0
	var corps := Vector3.ZERO
	var penche := 0.0
	match _geste:
		"attente":
			cou.x = sin(_temps * 1.5) * 0.05
		"marche":
			corps.y = absf(sin(_temps * 5.0)) * 0.12
		"coup_de_pied":
			patte = -1.3 * minf(part * 1.4, 1.0)
		"recul_tete":
			cou.x = -1.2 * minf(part * 2.0, 1.0)  # tête très en arrière
		"crache":
			cou.x = 0.45
		"balance_tete":
			cou.y = sin(_temps * 7.0) * 0.9
		"charge":
			cou.x = 0.6
			corps.y = absf(sin(_temps * 16.0)) * 0.25
		"essouffle":
			cou.x = 0.8 + sin(_temps * 8.0) * 0.15
		"mort":
			penche = minf(_temps, 1.0) * 1.4
	_cou.rotation = _cou.rotation.lerp(cou, minf(delta * 14.0, 1.0))
	_patte.rotation.x = patte
	_corps.position = corps
	_corps.rotation.z = penche


func _matiere(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	return matiere


func _volume(parent: Node3D, taille: Vector3, place: Vector3, matiere: Material) -> void:
	var forme := BoxMesh.new()
	forme.size = taille
	forme.material = matiere
	var volume := MeshInstance3D.new()
	volume.mesh = forme
	volume.position = place
	parent.add_child(volume)
