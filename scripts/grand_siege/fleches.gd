extends MultiMeshInstance3D
## Les flèches des nôtres : un seul dessin pour toutes. Chacune va d'un point à l'autre en cloche,
## puis appelle ce qui doit arriver.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const AU_PLUS := 48
const VITESSE := 38.0   # m/s

var _vols: Array[Dictionary] = []


func _ready() -> void:
	name = "Fleches"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = Forteresse.maille("fleche")
	multimesh.instance_count = AU_PLUS
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-60, -30, -120), Vector3(120, 80, 220))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func tirer(de: Vector3, vers: Vector3, arrivee: Callable) -> void:
	if _vols.size() < AU_PLUS:
		_vols.append({"de": de, "vers": vers, "duree": maxf(de.distance_to(vers) / VITESSE, 0.05), "t": 0.0, "arrivee": arrivee})


func _physics_process(delta: float) -> void:
	for vol: Dictionary in _vols.duplicate():
		vol["t"] += delta / vol["duree"]
		if vol["t"] >= 1.0:
			_vols.erase(vol)
			if vol["arrivee"].is_valid():
				vol["arrivee"].call()


func _process(_delta: float) -> void:
	multimesh.visible_instance_count = _vols.size()
	for i in _vols.size():
		var ici := _ou(_vols[i], minf(_vols[i]["t"], 1.0))
		var sens := (ici - _ou(_vols[i], minf(_vols[i]["t"], 1.0) - 0.03)).normalized()
		multimesh.set_instance_transform(i, Transform3D(Basis(Quaternion(Vector3.UP, sens)), ici))


func _ou(vol: Dictionary, t: float) -> Vector3:
	var haut: float = vol["de"].distance_to(vol["vers"]) * 0.07
	return vol["de"].lerp(vol["vers"], t) + Vector3.UP * 4.0 * t * (1.0 - t) * haut
