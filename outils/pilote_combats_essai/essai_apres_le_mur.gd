extends "res://outils/pilote_alpha.gd"
## essai_apres_le_mur.gd — Quête 12 : le mur refermé, le héros est DEHORS. La carte des chemins du jeu passe-t-elle
## encore par l'ancien trou ? Et le pilote revient-il seul devant la porte du labyrinthe ? Sur une partie d'avant le
## mur, il le referme d'abord (pierres DONNÉES, héros POSÉ devant). ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.

const DEHORS := Vector3(85.0, 0.2, 31.6)
const COUR_DE_LA_12 := Vector3(66.5, 0.0, -8.0)


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | dehors, le mur refermé | NE PROUVE PAS UNE QUÊTE")
	var der = _histoire.deroulement
	_cle_en_cours = der.cle_de_l_etape()
	await _attendre(3.0)
	var choses = _choses()
	choses._der = der
	choses._cle = _cle_en_cours
	print("MUR | étape %s, héros en %s" % [_cle_en_cours, _arrondi(_joueur.global_position)])
	if _cle_en_cours == "12_le_visiteur/breche":
		_dire_le_chemin("mur ouvert")
		_joueur_commun.inventaire.ramasser("pierre", 40)
		_joueur.global_position = _au_sol(Vector3(86.3, 1.0, 32.6)) + Vector3.UP * 0.2  # dehors, de face
		await _attendre(0.5)
		await choses._reparer("pierre", Vector3(86.0, 0.0, 27.0), 90.0)  # le lieu de la fiche, côté cour
		print("MUR | refermé : %s, étape %s, héros en %s" % ["oui" if der.cle_de_l_etape() != "12_le_visiteur/breche" else "NON", der.cle_de_l_etape(), _arrondi(_joueur.global_position)])
	for t: float in [0.0, 1.0, 4.0, 15.0]:
		await _attendre(t)
		_dire_le_chemin("mur refermé, %d s de plus" % roundi(t))
	_cle_en_cours = der.cle_de_l_etape()
	var depuis := _temps
	await _devant_la_porte_de("labyrinthe", COUR_DE_LA_12)
	var la := _heros_la() and COUR.has_point(Vector2(_joueur.global_position.x, _joueur.global_position.z)) and _joueur.global_position.z < 28.0
	print("MUR | %s | le pilote : héros en %s, en %d s" % ["VERT" if la else "ROUGE", _arrondi(_joueur.global_position), roundi(_temps - depuis)])
	# Puis il ressort de la cour, jusqu'au lieu de la maison : par la porte, pas par l'ancien trou.
	choses._cle = _cle_en_cours
	_mur_referme(Vector3(86.3, 3.1, 30.0))
	depuis = _temps
	var maison := Node3D.new()
	_scene.add_child(maison)
	maison.global_position = _au_sol(Vector3(42.0, 0.0, 98.0))
	_joueur.global_position = _au_sol(Vector3(80.0, 1.0, 24.0)) + Vector3.UP * 0.2  # posé dans la cour, près du mur
	await _attendre(0.5)
	await _aller_vers(maison, 5.0, 120.0)
	var dehors := _heros_la() and _distance(maison) < 7.0
	print("MUR | %s | de la cour à la maison : héros en %s, en %d s" % ["VERT" if dehors else "ROUGE", _arrondi(_joueur.global_position), roundi(_temps - depuis)])
	quit(0 if la and dehors else 1)


func _dire_le_chemin(quand: String) -> void:
	for nav: Node in get_nodes_in_group("navigations_ennemis"):
		if nav.name == "NavigationEnnemis" and nav.has_method("chemin"):
			var route: PackedVector3Array = nav.chemin(DEHORS, nav.au_plus_pres(COUR_DE_LA_12))
			var par_le_trou := false
			for i in route.size() - 1:
				var a := route[i]
				var b := route[i + 1]
				if (a.z - 30.0) * (b.z - 30.0) <= 0.0 and absf(a.z - b.z) > 0.01:
					var x := lerpf(a.x, b.x, (30.0 - a.z) / (b.z - a.z))
					par_le_trou = par_le_trou or (x > 83.0 and x < 89.6)
			print("CHEMIN | %s | %d points, passe par le trou : %s, à jour : %s | %s" % [quand, route.size(), "OUI" if par_le_trou else "non", nav.est_a_jour() if nav.has_method("est_a_jour") else "?",
				", ".join(Array(route).slice(0, 14).map(func(v: Vector3) -> String: return str(_arrondi(v))))])
