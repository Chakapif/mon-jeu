extends "res://scripts/test_donjon_ouvert.gd"
## La tour de guet ouverte (carte de jeu et carte d'essai) : un vrai joueur ouvre la
## porte, monte le colimaçon jusqu'au sommet, redescend, et n'est coincé nulle part.
## Les outils (trajet, caméra) sont ceux du test du donjon.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tour_ouverte.gd
## Code de sortie 1 si un test échoue.

const AXE := Vector2(0, -4.03)
const SOMMET := 18.5
const SOL_TOUR := 0.91

var _escalier: Node3D
var _porte: Node3D


func _lancer() -> void:
	# Les ennemis de cette carte : test_batiments_carte_de_jeu.gd.
	print("\n-- Carte de jeu --")
	await _ouvrir("jeu", "Tour_Guet")
	_calmer()
	var ici: Node3D = _donjon.get_node_or_null("TourOuverte")
	_verifier(ici != null and ici.ouvert, "la tour est ouverte")
	_escalier = ici.get_node("Salle/Escalier")
	await _tester_porte(ici.get_node("PorteBattante"), 3.0)
	await _tester_montee()
	_tester_reprise([["salle", _au(270, 2.0, 0.0)], ["escalier", _sur_marche(500, 2.4)], ["sommet", _au(300, 2.0, SOMMET - SOL_TOUR)]])
	await _tester_places(6, 0.7, [30.0, 17.5, 11.0, 6.0, 3.3], AXE)

	print("\n-- Carte d'essai --")
	# Ici, ils restent dehors. Quand ils entrent : test_ennemis_dans_les_tours.gd.
	Catalogue.choisir_reglages("essai")  # oublie ce qui était forcé
	Catalogue.forcer_systeme("ennemis_dans_les_tours", false)
	await _ouvrir("essai", "Tour_Guet")
	var ouvert: Node3D = _donjon.get_node_or_null("TourOuverte")
	_verifier(ouvert != null and ouvert.ouvert, "la tour est ouverte")
	if ouvert == null:
		quit(1)
		return
	_calmer()
	_escalier = ouvert.get_node("Salle/Escalier")
	_porte = ouvert.get_node("PorteBattante")
	await _tester_porte(_porte, 3.0)
	await _tester_montee()
	_tester_reprise([["salle", _au(270, 2.0, 0.0)], ["escalier", _sur_marche(500, 2.4)], ["sommet", _au(300, 2.0, SOMMET - SOL_TOUR)]])
	await _tester_chemins_vers([_au(270, 2.0, 0.0), _au(300, 2.0, SOMMET - SOL_TOUR)])
	await _tester_ennemi_dehors([["dans la salle", _au(270, 2.0, 0.1)], ["dans l'escalier", _sur_marche(500, 2.4)]], Vector3(8, 0.1, 7), Vector3(24, 0.1, -4))
	await _tester_places(6, 0.7, [30.0, 17.5, 11.0, 6.0, 3.3], AXE)
	_finir()


# Un point à [param haut] mètres du sol de la salle (repère du monde).
func _au(angle: float, rayon: float, haut: float) -> Vector3:
	var a := deg_to_rad(angle)
	return _monde(sin(a) * rayon + AXE.x, SOL_TOUR + haut, cos(a) * rayon + AXE.y)


func _sur_marche(angle: float, rayon: float) -> Vector3:
	return _escalier.global_transform * _escalier.point(angle, rayon)


func _dedans(ici: Vector3) -> bool:
	return Vector2(ici.x, ici.z).distance_to(AXE) < 4.0 and ici.y > 0.5 and ici.y < 15.5


func _derriere_un_mur(_tete: Vector3, vue: Vector3) -> bool:
	return vue.y < 18.0 and Vector2(vue.x, vue.z).distance_to(AXE) > 4.0 and not (absf(vue.x) < 1.5 and vue.z > -0.5)


func _tester_montee() -> void:
	print("\n-- Monter et redescendre --")
	var montee: Array = [Vector2(0, 8), Vector2(0, 1.5), Vector2(0, -0.6), Vector2(1.0, -1.6)]
	for angle in range(10, int(_escalier.angle_total) + 1, 15):
		var p: Vector3 = _escalier.position + _escalier.point(angle, 2.0)
		montee.append(Vector2(p.x, p.z))
	for souris: bool in [false, true]:
		_poser(_monde(0, 0.1, 8.6))  # plus loin, c'est le pied de l'escalier du mur
		_joueur.cap = PI
		_joueur.get_node("CameraPivot").rotation.y = 0.0
		var lu := await _suivre(montee, souris)
		_verifier(lu["arrive"] and absf(_local().y - SOMMET) < 0.3, "%s : de la cour au sommet en %.1f s, hauteur %.2f m, arrêt le plus long %d image(s)" % [
			"à la souris" if souris else "au clavier", lu["images"] / 60.0, _local().y, lu["blocage"]])
		_noter_camera("en montant", lu)
	var retour := montee.duplicate()
	retour.reverse()
	var lu := await _suivre(retour)
	_verifier(lu["arrive"] and _local().y < 0.5, "du sommet à la cour en %.1f s" % (lu["images"] / 60.0))
	_verifier(lu["en_l_air"] <= 10, "il garde les pieds sur les marches (%d image(s) en l'air sur %d)" % [lu["en_l_air"], lu["images"]])
	_noter_camera("en descendant", lu)
	# Le sommet : un sol plat, où le héros a sa place autour du canon.
	var espace := _joueur.get_world_3d().direct_space_state
	var libres := 0
	for angle in range(150, 400, 10):
		for rayon: float in [0.5, 1.0, 1.5, 2.0, 2.5]:
			var ou := _au(angle, rayon, SOMMET - SOL_TOUR)
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 2.0, ou + Vector3.DOWN, 1))
			if not touche.is_empty() and absf(touche["position"].y - ou.y) < 0.05:
				libres += 1
	_verifier(libres >= 55, "sommet plat : %d points sur 125 restent libres autour du canon" % libres)
