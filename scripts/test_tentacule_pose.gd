extends SceneTree
## =============================================================================
## test_tentacule_pose.gd — Un bras du Kraken se pose sans erreur du moteur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tentacule_pose.gd
## Dans un virage, la déformation d'un os passe au suivant et grossit jusqu'au bout du bras.
## Le repère d'un os peut finir presque à plat, et le moteur refusait sa rotation : « Basis
## […] must be normalized ». On repose ici un bras sur deux courbes relevées pendant un coup,
## qui faisaient l'erreur, et sur une ordinaire, dont la pose ne doit pas bouger.
##   -- --relever    écrit la pose de la courbe ordinaire, pour remplir AVANT

const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const Tentacule := preload("res://scripts/boss_final/ossature/tentacule.gd")
# Écrites comme var_to_str les donne : une constante ne sait pas construire ces types.
const REFUSEES := {
	"elle s'abat, os 20 et 21": {
		"monde": "Transform3D(0.032582644, -0.98388076, -0.1758312, 0.81724983, -0.07504717, 0.5713755, -0.57536113, -0.16231495, 0.80163133, -554.083, 685.4898, -202.03542)",
		"points": "PackedVector3Array(-554.0837, 685.4933, -202.03784, -554.9852, 685.47974, -202.18071, -555.6839, 685.7364, -202.26332, -556.0341, 686.34546, -202.24915, -556.00085, 687.2267, -202.13602, -555.6994, 688.17993, -201.96408, -555.4209, 688.91925, -201.81873, -555.4381, 689.27264, -201.77324, -555.46796, 689.54614, -201.75285, -555.4931, 689.7709, -201.75618, -555.52344, 689.95233, -201.78796, -555.568, 690.0954, -201.85081, -555.6351, 690.2048, -201.94487, -555.732, 690.2853, -202.06766, -555.86523, 690.34106, -202.21391, -556.0406, 690.37634, -202.37598, -556.2627, 690.3949, -202.54399, -556.53564, 690.40015, -202.70663, -556.86273, 690.39575, -202.85179, -557.24677, 690.38464, -202.96739, -557.68945, 690.36975, -203.04237, -558.1925, 690.3535, -203.06737)",
		"grosseurs": "PackedFloat32Array(1, 1.038306, 1.1350911, 1.2631555, 1.3953, 1.5043249, 1.5630306, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639, 1.5667639)",
	},
	"elle balaie, os 21": {
		"monde": "Transform3D(0.041771956, -0.98122525, -0.18828662, 0.80658424, -0.078097716, 0.58593667, -0.5896408, -0.17634477, 0.7881787, -554.0619, 685.307, -201.93182)",
		"points": "PackedVector3Array(-554.06213, 685.3112, -201.93382, -554.94727, 685.2819, -202.08662, -555.55884, 685.46484, -202.17036, -555.71533, 685.92896, -202.16647, -555.38605, 686.6158, -202.09918, -554.7342, 687.3689, -202.02411, -554.1418, 687.9588, -202.01634, -553.95465, 688.24286, -202.11775, -553.80347, 688.4634, -202.2555, -553.6663, 688.6443, -202.42438, -553.5563, 688.7886, -202.6244, -553.4835, 688.8992, -202.85417, -553.45636, 688.9787, -203.11082, -553.48035, 689.03033, -203.38983, -553.5582, 689.0566, -203.68513, -553.6905, 689.06006, -203.98915, -553.8755, 689.0432, -204.29317, -554.1099, 689.00854, -204.58774, -554.3898, 688.9583, -204.86322, -554.7105, 688.89465, -205.11026, -555.0678, 688.81995, -205.32037, -555.4585, 688.7359, -205.48656)",
		"grosseurs": "PackedFloat32Array(1, 1.0405524, 1.143013, 1.2785875, 1.4184812, 1.5338995, 1.5960479, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6, 1.6)",
	},
}
# Une courbe ordinaire, et la rotation de quelques os avant la réparation.
const ORDINAIRE: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(0.0, 9.0, 0.0), Vector3(6.0, 16.0, 2.0), Vector3(18.0, 18.0, 5.0)]
const AVANT: Dictionary[int, Quaternion] = {
	1: Quaternion(0.0054770187, 2.6830264e-08, -0.015931392, 0.9998581),
	4: Quaternion(0.010779459, 1.1882953e-08, -0.036458436, 0.99927706),
	8: Quaternion(0.010167562, -2.3190604e-07, -0.038210023, 0.999218),
	12: Quaternion(0.00910236, -1.19717e-07, -0.03324994, 0.9994056),
	16: Quaternion(0.0078029917, 2.4679125e-07, -0.025109574, 0.99965423),
	21: Quaternion(0.0032387124, 7.4941504e-08, -0.0079810005, 0.9999629),
}


class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(_fonction: String, _fichier: String, _ligne: int, code: String, raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte != ERROR_TYPE_WARNING:
			erreurs.append(raison if raison != "" else code)


var _echecs := 0
var _oreille := Oreille.new()
var _bras: Tentacule
var _tours: Array[Quaternion] = []  # la pose que le bras vient de prendre, os par os
var _valable := false


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_bras = Tentacule.new()
	root.add_child(_bras)
	_bras.preparer(Kraken.modele(Kraken.tentacule(), float(ReglagesBossFinal.lire("eau")["kraken"]["longueur_tentacule_m"])),
		ReglagesBossFinal.lire("ossature")["tentacules"])
	_bras._lecteur.active = false
	_bras._plieur.influence = 1.0
	# Après l'image, Godot rend aux os leur pose d'avant : on la lit tout de suite.
	_bras._plieur.modification_processed.connect(_lire)
	OS.add_logger(_oreille)
	for nom: String in REFUSEES:
		var cas: Dictionary = REFUSEES[nom]
		await _poser(str_to_var(cas["monde"]), str_to_var(cas["points"]), str_to_var(cas["grosseurs"]))
		_verifier(_oreille.erreurs.is_empty(), "%s : %d erreur(s) du moteur %s" % [nom, _oreille.erreurs.size(), _oreille.erreurs.slice(0, 1)])
		_verifier(_tours.size() == 22 and _valable, "%s : les 22 os ont une pose valable" % nom)
	var points := PackedVector3Array()
	var grosseurs := PackedFloat32Array()
	for part: float in _bras._parts:
		points.append(ORDINAIRE[0].bezier_interpolate(ORDINAIRE[1], ORDINAIRE[2], ORDINAIRE[3], part))
		grosseurs.append(1.3)
	await _poser(Transform3D.IDENTITY, points, grosseurs)
	if "--relever" in OS.get_cmdline_user_args():
		for os in [1, 4, 8, 12, 16, 21]:
			print("	%d: %s," % [os, var_to_str(_tours[os])])
	# Chiffre par chiffre : angle_to() arrondit les tout petits angles.
	var ecart := 0.0
	for os in AVANT:
		var de := _tours[os] - AVANT[os]
		ecart = maxf(ecart, de.length())
	_verifier(_oreille.erreurs.is_empty() and ecart < 0.000001,
		"courbe ordinaire : la même pose qu'avant la réparation (écart : %.7f)" % ecart)
	OS.remove_logger(_oreille)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _poser(monde: Transform3D, points: PackedVector3Array, grosseurs: PackedFloat32Array) -> void:
	_bras._squelette.global_transform = monde
	_bras._plieur.points = points
	_bras._plieur.grosseurs = grosseurs
	_tours.clear()
	_oreille.erreurs.clear()
	_bras._plieur.active = true
	for i in 3:
		await physics_frame
	_bras._plieur.active = false


func _lire() -> void:
	_tours.clear()
	_valable = true
	for os in _bras._plieur.os:
		_tours.append(_bras._squelette.get_bone_pose_rotation(os))
		_valable = _valable and _bras._squelette.get_bone_pose(os).is_finite() and _tours[-1].is_normalized()
