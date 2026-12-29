extends SceneTree
## =============================================================================
## gestes_phenix.gd — Prépare les gestes du corps du Phénix
## =============================================================================
##     godot --headless --path . -s outils/gestes_phenix.gd
## À relancer après un changement de « gestes », « os » ou « retard » dans corps_phenix.json.
## Les deux gestes du modèle (il bat des ailes, il plane) sont recopiés ; les autres sont
## des poses écrites par rapport au vol plané. Les bouts d'aile, la tête et la queue suivent
## avec du retard : c'est ce qui donne du poids.

const PAR_SECONDE := 30.0

var _fiche: Dictionary = ReglagesBossFinal.lire("corps_phenix")
var _corps: Skeleton3D
var _chemin := ""
var _repos := {}  # os -> son angle en vol plané
var _monde := {}  # os -> le même, vu du corps entier


func _init() -> void:
	_faire.call_deferred()


func _faire() -> void:
	var modele: Node3D = (load(_fiche["modele"]) as PackedScene).instantiate()
	root.add_child(modele)
	_corps = modele.find_children("*", "Skeleton3D", true, false)[0]
	_chemin = str(modele.get_path_to(_corps))
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	lecteur.play(_fiche["gestes"]["plane"]["clip"])
	lecteur.seek(0.0, true)
	for os in _corps.get_bone_count():
		_repos[os] = _corps.get_bone_pose_rotation(os)
		_monde[os] = _corps.get_bone_global_pose(os).basis.orthonormalized()
	var gestes := AnimationLibrary.new()
	for nom: String in _fiche["gestes"]:
		var geste: Dictionary = _fiche["gestes"][nom]
		var anim: Animation = lecteur.get_animation(geste["clip"]).duplicate() if geste.has("clip") else _composer(geste)
		anim.loop_mode = Animation.LOOP_LINEAR if geste.get("boucle", false) else Animation.LOOP_NONE
		gestes.add_animation(nom, anim)
		print("%s : %.2f s, %d os" % [nom, anim.length, anim.get_track_count()])
	var erreur := ResourceSaver.save(gestes, _fiche["gestes_prets"], ResourceSaver.FLAG_COMPRESS)
	print("gestes -> ", error_string(erreur))
	quit(0 if erreur == OK else 1)


func _composer(geste: Dictionary) -> Animation:
	var anim := Animation.new()
	anim.length = float(geste["duree_s"])
	var pistes := {}
	for os in _corps.get_bone_count():
		pistes[os] = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(pistes[os], "%s:%s" % [_chemin, _corps.get_bone_name(os)])
		if _corps.get_bone_name(os) == _fiche["os"]["bassin"]:
			var place := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(place, "%s:%s" % [_chemin, _corps.get_bone_name(os)])
			anim.position_track_insert_key(place, 0.0, _corps.get_bone_pose_position(os))
	for image in ceili(anim.length * PAR_SECONDE) + 1:
		var t := minf(image / PAR_SECONDE, anim.length)
		var tours := {}
		for nom: String in _fiche["os"]:
			var tard := t - float(_fiche["retard"].get(nom, 0.0)) * float(geste["traine_s"])
			tard = fposmod(tard, anim.length) if geste.get("boucle", false) and tard < 0.0 else maxf(tard, 0.0)
			var noms = _fiche["os"][nom]
			if noms is String:
				tours[_corps.find_bone(noms)] = _tourner(_angles(geste["cles"], nom, "", tard), 1.0)
			else:
				tours[_corps.find_bone(noms[0])] = _tourner(_angles(geste["cles"], nom, "_g", tard), -1.0)
				tours[_corps.find_bone(noms[1])] = _tourner(_angles(geste["cles"], nom, "_d", tard), 1.0)
		for os: int in pistes:
			var tour: Basis = tours.get(os, Basis.IDENTITY)
			var ici: Quaternion = _repos[os] * (_monde[os].inverse() * tour * _monde[os]).get_rotation_quaternion()
			anim.rotation_track_insert_key(pistes[os], t, ici)
	anim.optimize()
	return anim


# [param sens] : -1 pour l'aile gauche, qui part vers -X ; l'autre est son reflet.
func _tourner(angles: Vector3, sens: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(angles.x), deg_to_rad(angles.y) * sens, deg_to_rad(angles.z) * sens))


func _angles(cles: Array, os: String, cote: String, t: float) -> Vector3:
	var avant: Dictionary = cles[0]
	for cle: Dictionary in cles:
		if float(cle["t"]) >= t:
			if cle == avant:
				return _lire(cle, os, cote)
			var part := (t - float(avant["t"])) / (float(cle["t"]) - float(avant["t"]))
			match cle.get("va", "doux"):
				"doux":
					part = smoothstep(0.0, 1.0, part)
				"tombe":
					part = part * part
				"freine":
					part = 1.0 - (1.0 - part) * (1.0 - part)
			return _lire(avant, os, cote).lerp(_lire(cle, os, cote), part)
		avant = cle
	return _lire(cles[-1], os, cote)


func _lire(cle: Dictionary, os: String, cote: String) -> Vector3:
	var a: Array = cle["os"].get(os + cote, cle["os"].get(os, [0, 0, 0]))
	return Vector3(a[0], a[1], a[2])
