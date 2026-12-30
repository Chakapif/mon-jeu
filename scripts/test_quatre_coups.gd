extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_quatre_coups.gd — Quatre coups de la touche 1 allument les touches 2 et 4
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups.gd
## La règle commune à toutes les armes : compter, allumer, lancer, éteindre, garder les
## attentes, et ce qu'on voit. La base vient de test_six_sorts.gd.

const Calques := preload("res://scripts/calques.gd")
## Sorts du corps à corps sur les touches 2 et 4, avec la cuirasse.
const ALLUMEES := ["coup_brutal", "lancer_hache"]

var _quatre: Node:
	get:
		return _pouvoirs.quatre_coups


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_verifier(Catalogue.a_un_systeme("quatre_coups") and Catalogue.systeme_actif("quatre_coups"), "le système est allumé sur Jeanzantest")
	if not "quatre_coups" in _pouvoirs or _quatre == null:
		_verifier(false, "personne ne compte les coups")
		_conclure()
		return
	await _compter_les_coups()
	await _six_secondes()
	await _un_coup_ou_deux()
	await _les_coups_en_vol()
	await _ce_qui_remet_a_zero()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Cette arme et cette tenue, personne autour, aucun point, tout est prêt.
func _se_preparer(arme := "epee", tenue := "cuirasse", gauche := "") -> void:
	_s_equiper({"arme": arme, "torse": tenue, "bouclier": gauche, "casque": ""})
	await _preparer()


func _reste(id: String) -> float:
	return _combat.recharge_restante(id)


# Donne [param fois] coups de la touche 1 à ceux qui sont là, remis à leur première place
# avant chacun : un coup les repousse.
func _donner_des_coups(fois := 1, apres_s := 0.7) -> void:
	for i in fois:
		for ennemi in _ennemis:
			if not ennemi.has_meta("place"):
				ennemi.set_meta("place", ennemi.global_position)
			ennemi.global_position = ennemi.get_meta("place")
		_combat._recharges[_barre()[0]] = 0.0
		_combat.lancer_case(0)
		await _temps(apres_s)


func _compter_les_coups() -> void:
	print("\n-- Quatre coups qui touchent allument les touches 2 et 4 --")
	await _se_preparer()
	await _donner_des_coups(2)
	_verifier(_quatre.faits == 0, "un coup dans le vide ne compte pas")
	for i in 10:
		await _poser(Vector3(-1.0 + 0.2 * i, 0.0, 1.6), 900000)
	await _donner_des_coups(3)
	_verifier(_quatre.faits == 3 and _quatre.allumees() == [], "trois coups simples dans dix ennemis : trois points (%d)" % _quatre.faits)
	await _temps(30.0)
	_verifier(_quatre.faits == 3, "trente secondes plus tard, les trois points sont là")
	await _donner_des_coups()
	_verifier(_quatre.allumees() == ALLUMEES and _quatre.faits == 0, "le quatrième allume les touches 2 et 4 %s" % [_quatre.allumees()])
	_quatre.compter(Catalogue.obtenir_capacite("pluie_fleches"), _quatre.serie())
	_quatre.eteindre()
	_quatre.compter(Catalogue.obtenir_capacite("pluie_fleches"), _quatre.serie())
	_verifier(_quatre.faits == 0, "seule la touche 1 compte")
	await _se_preparer("epee", "")
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	await _donner_des_coups(4)
	_verifier(_quatre.allumees() == ["coup_brutal"], "sans tenue : la touche 2 seule %s" % [_quatre.allumees()])


func _six_secondes() -> void:
	print("\n-- Six secondes, puis tout s'éteint --")
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 1.8), 900000)
	_quatre.allumer()
	_verifier(_quatre.temps() == Vector2(6.0, 6.0) and _quatre.est_allumee("coup_brutal") and not _quatre.est_allumee("charge"), "allumées pour 6 s")
	await _donner_des_coups(2)
	_verifier(_quatre.faits == 0 and _perdu(_ennemis[0]) > 0, "les coups donnés pendant que c'est allumé ne comptent pas")
	await _temps(4.5)
	_verifier(_quatre.allumees() == ALLUMEES, "à 5,9 s, encore allumées")
	await _temps(0.2)
	_verifier(_quatre.allumees() == [], "à 6,1 s, tout est éteint")
	await _donner_des_coups()
	_verifier(_quatre.faits == 1, "et on recommence à compter")


func _tirer(attente := 1.6) -> void:
	_combat._recharges[_barre()[0]] = 0.0
	_combat.lancer_case(0)
	await _temps(attente)


func _un_coup_ou_deux() -> void:
	print("\n-- Ce que vaut un coup, arme par arme --")
	await _se_preparer("arc", "cape_elfe")
	for ecart: float in [5.0, 7.0, 9.0]:
		await _poser(Vector3(0.0, 0.0, ecart), 900000)
	await _temps(0.1)
	await _tirer()
	_verifier(_quatre.faits == 1 and _ennemis.map(_perdu).min() > 0, "à l'arc, une flèche qui en traverse trois : un point (%d)" % _quatre.faits)
	await _se_preparer("arbalete", "cape_elfe")
	await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	await _temps(0.1)
	await _tirer()
	_verifier(_quatre.faits == 2, "à l'arbalète, un tir : deux points (%d)" % _quatre.faits)
	_quatre.faits = 3
	await _tirer()
	_verifier(_quatre.allumees() == ["fleche_explosive", "pique"] and _quatre.faits == 1, "le coup en trop sert pour la fois suivante (%d)" % _quatre.faits)

	await _se_preparer("baton", "robe_magicien")
	await _poser(Vector3(0.0, 0.0, 6.0), 900000)
	_pouvoirs._instantanee_dans = 0.0
	await _temps(0.1)
	await _tirer()
	_verifier(_quatre.faits == 2, "la boule de feu instantanée : deux points (%d)" % _quatre.faits)
	await _tirer(3.0)
	_verifier(_quatre.faits == 3, "la boule préparée : un point (%d)" % _quatre.faits)

	# Contre un mur : personne n'est touché de plein fouet, l'explosion blesse à côté.
	await _se_preparer("baton", "cape_elfe")
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(1.0, 8.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(0.0, 2.0, 7.0)
	var a_cote := await _poser(Vector3(1.9, 0.0, 6.5), 900000)
	_joueur.get_node("Ciblage").choisir(null)
	await _temps(0.1)
	_combat.lancer_case(0)
	var de_plein_fouet := [false]
	for i in 240:
		for tir in get_nodes_in_group("projectiles_joueur"):
			if not tir.touche_ennemi.is_connected(_noter_plein_fouet):
				tir.cible = null
				tir.touche_ennemi.connect(_noter_plein_fouet.bind(de_plein_fouet))
				tir.direction = Vector3(0.0, 0.0, 1.0)
		await physics_frame
	_verifier(_perdu(a_cote) > 0 and not de_plein_fouet[0] and _quatre.faits == 1, "la boule éclate contre un mur, l'explosion blesse : un point (%d, blessé de %d)" % [_quatre.faits, _perdu(a_cote)])
	mur.free()


func _noter_plein_fouet(note: Array) -> void:
	note[0] = true


func _les_coups_en_vol() -> void:
	print("\n-- Les flèches encore en vol --")
	for cas in ["allumé puis éteint en route", "arme changée en route", "allumé en route"]:
		await _se_preparer("arc", "cape_elfe")
		var loin := await _poser(Vector3(0.0, 0.0, 30.0), 900000)
		_joueur.get_node("Ciblage").choisir(loin)
		await _temps(0.1)
		await _tirer(0.4)
		var en_vol: bool = not get_nodes_in_group("projectiles_joueur").is_empty() and _perdu(loin) == 0
		match cas:
			"allumé puis éteint en route":
				_quatre.allumer()
				_quatre.eteindre()
			"allumé en route":
				_quatre.allumer()
			_:
				_s_equiper({"arme": "epee"})
		await _temps(1.5)
		_verifier(en_vol and _perdu(loin) > 0 and _quatre.faits == 0, "%s : elle touche, sans compter (%d, %d)" % [cas, _perdu(loin), _quatre.faits])


func _ce_qui_remet_a_zero() -> void:
	print("\n-- Mourir, changer d'arme ou de tenue : zéro --")
	for cas in [["arme", "hache"], ["arme", "epee:rare"], ["torse", "cape_elfe"], ["torse", "cuirasse:rare"]]:
		await _se_preparer()
		_quatre.faits = 2
		_s_equiper({cas[0]: cas[1]})
		_verifier(_quatre.faits == 0, "après %s : zéro" % cas[1])
		_quatre.allumer()
		_s_equiper({"arme": "epee", "torse": "cuirasse"})
		_verifier(_quatre.allumees() == [], "%s ôté pendant que c'est allumé : éteint" % cas[1])
	for cas in [["casque", "casque"], ["bouclier", "ecu"], ["bouclier", "anneau_elfique"]]:
		await _se_preparer()
		_quatre.faits = 2
		_s_equiper({cas[0]: cas[1]})
		_verifier(_quatre.faits == 2, "après %s : gardés" % cas[1])
	await _se_preparer()
	_quatre.faits = 2
	_combat.tuer(true, "essai")
	_verifier(_quatre.faits == 0, "après une mort : zéro")
	await _revenir()
