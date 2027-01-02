extends "res://outils/pilote_alpha.gd"
## essai_breche.gd — Quête 12 : d'où le mur fendu se referme-t-il ? Quarante pierres DONNÉES et héros POSÉ à chaque
## place (déclaré) ; ensuite, les touches et la souris seulement : il se tourne vers le mur et fait un clic droit.
## Pour chaque place : à portée ou non, ce que l'écran propose, le clic, ce que l'écran répond. Une réparation
## commencée est interrompue d'un pas (rien n'est dépensé), sauf la dernière, celle du pilote, venu de la
## place où le héros du paquet s'est arrêté. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.

const COLLE := Vector3(85.0, 0.2, 30.0)


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | la brèche de la 12 | pierres données, héros posé | NE PROUVE PAS UNE QUÊTE")
	_cle_en_cours = _histoire.deroulement.cle_de_l_etape()
	var choses = _choses()
	choses._cle = "12_le_visiteur/breche"
	choses._der = _histoire.deroulement
	await _attendre(3.0)
	_joueur_commun.inventaire.ramasser("pierre", 40)
	_personnage().immortel = true
	var lieu := Vector3(86.0, 0.0, 27.0)
	var place: Area3D = choses._a_reparer("pierre", lieu)
	if place == null:
		print("BRECHE | ROUGE | aucune place à réparer")
		quit(1)
		return
	print("BRECHE | étape %s | place « %s » en %s, boîte %s, il faut %d pierres, sur %s, état %s" % [_cle_en_cours, place.quoi["nom"], place.global_position.snappedf(0.1),
		place.taille.snappedf(0.1), int(place.quoi["combien"].call()), place.get_parent().name, place.get_parent().etat()])
	var combien := int(place.quoi["combien"].call())
	var t: Vector3 = place.taille
	var mince := Vector3.BACK if t.x >= t.z else Vector3.RIGHT
	var long := Vector3.RIGHT if t.x >= t.z else Vector3.BACK
	var cour := 1.0 if place.to_local(Vector3(lieu.x, place.global_position.y, lieu.z)).dot(mince) >= 0.0 else -1.0
	for essai: Array in [["de face, à 2 m, côté cour", mince * cour * 2.0], ["de face, à 3 m, côté cour", mince * cour * 3.0], ["de face, à 5 m, côté cour", mince * cour * 5.0],
			["de biais, à 3 m, côté cour", mince * cour * 2.5 + long * 2.0], ["de biais, à 4 m, côté cour", mince * cour * 3.0 + long * -3.0],
			["de face, à 3 m, dehors", mince * -cour * 3.0], ["collé, comme le héros arrêté", Vector3.INF]]:
		var ou: Vector3 = COLLE if essai[1] == Vector3.INF else place.to_global(essai[1])
		_joueur.global_position = _au_sol(Vector3(ou.x, 1.0, ou.z)) + Vector3.UP * 0.2
		_joueur.velocity = Vector3.ZERO
		await _attendre(0.6)
		await choses._regarder(place.global_position)
		var portee: bool = place.a_portee()
		var invite: String = place._invite.text if place._invite.visible else "rien"
		var resultats: Array[String] = []
		for vise: Array in [["au milieu", Vector3.ZERO], ["à hauteur d'homme", Vector3.UP * (-t.y / 2.0 + 1.4)], ["bas", Vector3.UP * (-t.y / 2.0 + 0.4)]]:
			var point: Vector3 = place.to_global(vise[1])
			var a_l_ecran: bool = not _camera.is_position_behind(point) and root.get_visible_rect().has_point(_camera.unproject_position(point))
			if a_l_ecran:
				await choses._cliquer(point)
				await _attendre(0.25)
			resultats.append("%s : %s" % [vise[0], ("PREND" if place.en_cours() else "ne prend pas") if a_l_ecran else "hors de l'écran"])
			if place.en_cours():
				var la := _joueur.global_position
				_joueur.global_position += Vector3(0.0, 0.0, -6.0)  # six mètres : la réparation s'arrête, rien n'est dépensé
				await _attendre(0.3)
				_joueur.global_position = la
				_joueur.velocity = Vector3.ZERO
				await _attendre(0.5)
				await choses._regarder(place.global_position)
			if place.en_cours() or int(place.quoi["combien"].call()) != combien:
				print("BRECHE | ESSAI NUL | la réparation ne s'est pas arrêtée : la suite ne dirait rien (%s)" % essai[0])
				quit(1)
				return
		print("BRECHE | %s | héros en %s | à portée %s | à l'écran : « %s » | %s" % [essai[0], _joueur.global_position.snappedf(0.1), "oui" if portee else "non", invite, " ; ".join(resultats)])
	_personnage().immortel = false
	_joueur.global_position = _au_sol(Vector3(COLLE.x, 1.0, COLLE.z)) + Vector3.UP * 0.2
	await _attendre(0.5)
	var depuis := _temps
	await choses._reparer("pierre", lieu, 60.0)
	var fini: bool = _histoire.deroulement.cle_de_l_etape() != "12_le_visiteur/breche"
	print("BRECHE | %s | le pilote, parti de la place du héros arrêté : %s en %d s, héros en %s" % ["VERT" if fini else "ROUGE", "mur refermé, étape passée" if fini else "PAS refermé", roundi(_temps - depuis), _arrondi(_joueur.global_position)])
	quit(0 if fini else 1)
