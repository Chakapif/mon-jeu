extends "res://scripts/test_boss_final_foudre.gd"
## =============================================================================
## test_sorts_talents_foudre.gd — Charge et téléportation ne sautent aucun passage
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts_talents_foudre.gd
## Sur le vrai circuit de l'esprit de la foudre, gardiens morts et passages ouverts :
## de chaque morceau et de chaque nuage, dans toutes les directions. Les outils
## viennent de test_boss_final_foudre.gd.

const ArriveeTeleportation := preload("res://scripts/arrivee_teleportation.gd")
const DIRECTIONS := 24


func _lancer() -> void:
	print("=== Les sorts de l'arbre sur le circuit de la foudre ===")
	Catalogue.choisir_reglages("essai")
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_tuer_les_gardiens()
	await _secondes(0.5)
	_verifier(_combat.sorts_talents != null and _p.phase._nuages.size() == 4, "les sorts de l'arbre, et quatre nuages")
	_p.phase.set_physics_process(false)  # l'Élémentaire n'avance pas pendant les essais
	await _depuis_les_nuages()
	await _depuis_les_morceaux()
	await _depuis_le_rail()
	_monde.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _direction(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS)


# Ce qui porte ses pieds : un nuage, un morceau de l'arène.
func _sous(point: Vector3) -> Object:
	return ArriveeTeleportation.sol_sous(_joueur, point).get("collider")


func _depuis_les_nuages() -> void:
	var distance := float(Catalogue.obtenir_capacite("teleportation_mage")["distance"])
	for rang in 4:
		var nuage: Node3D = _p.phase._nuages[rang]
		var fuites := 0
		for i in DIRECTIONS:
			_poser(nuage.global_position + Vector3.UP * 0.35)
			await physics_frame
			var arrivee := ArriveeTeleportation.chercher(_joueur, _direction(i), distance)
			fuites += int(_sous(arrivee) != _sous(_joueur.global_position))
		_verifier(fuites == 0, "nuage %d : aucune téléportation n'en sort (%d sur %d)" % [rang + 1, fuites, DIRECTIONS])
		var tombes := 0
		for i in range(0, DIRECTIONS, 4):
			_neuf()
			_poser(nuage.global_position + Vector3.UP * 0.35)
			_joueur.cap = atan2(_direction(i).x, _direction(i).z)
			await _secondes(0.1)
			var ici := _sous(_joueur.global_position)
			_combat.lancer("charge_chevalier")
			await _secondes(0.7)
			tombes += int(_sous(_joueur.global_position) != ici)
		_verifier(tombes == 0, "nuage %d : aucune charge n'en sort ni n'en tombe (%d sur %d)" % [rang + 1, tombes, DIRECTIONS / 4])


# Du bord de chaque morceau, vers tous les autres.
func _depuis_les_morceaux() -> void:
	var distance := float(Catalogue.obtenir_capacite("teleportation_mage")["distance"])
	var milieu: float = _p.arene.demi_cote() / 2.0 + _p.arene.ecart
	var demi: float = _p.arene.demi_cote() / 2.0 - 1.0
	for coin: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var fuites := 0
		var essais := 0
		for place: Vector2 in [Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(0, -1), Vector2(0, 1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)]:
			_poser(_en(coin.x * milieu + place.x * demi, coin.y * milieu + place.y * demi))
			await physics_frame
			var ici: int = _p.arene.morceau_sous(_joueur.global_position)
			for i in DIRECTIONS:
				essais += 1
				var arrivee := ArriveeTeleportation.chercher(_joueur, _direction(i), distance)
				if _p.arene.morceau_sous(arrivee) != ici:
					fuites += 1
		_verifier(fuites == 0, "morceau %s : aucune téléportation ne change de morceau (%d sur %d)" % [coin, fuites, essais])


func _depuis_le_rail() -> void:
	_p.phase.set_physics_process(true)
	_aller_au_morceau(1)
	_poser(_p.phase.rail.depart())
	await _secondes(0.3)
	_verifier(_p.phase.rail.porte(_joueur), "le rail l'emporte")
	_verifier(not _combat.lancer("teleportation_mage") and not _combat.lancer("charge_chevalier"), "dessus : ni téléportation ni charge")
