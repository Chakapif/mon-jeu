extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_elfe.gd — L'elfe au milieu de la foule, avant son coup ultime
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elfe.gd
## La flèche qui traverse la file. La base vient de test_six_sorts.gd.

const Calques := preload("res://scripts/calques.gd")
const TIRS := {"arc": "tir_puissant", "arbalete": "tir_rapide"}


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _la_fleche_traverse()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Un mur en travers, devant le héros.
func _dresser_un_mur(devant: float) -> StaticBody3D:
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(12.0, 8.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(0.0, 2.0, devant)
	return mur


# Tire le premier sort de l'arme et attend que la flèche soit au bout.
func _tirer_le_premier_sort() -> void:
	_combat.lancer_case(0)
	await _temps(2.0)


func _la_fleche_traverse() -> void:
	print("\n-- La flèche du premier sort traverse la file --")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		_verifier(_barre()[0] == TIRS[arme], "%s : le premier sort est %s" % [arme, _barre()[0]])
		var file := []
		for ecart: float in [5.0, 7.0, 9.0, 11.0]:
			file.append(await _poser(Vector3(0.0, 0.0, ecart)))
		var a_cote := await _poser(Vector3(4.0, 0.0, 9.0))
		var abrite := await _poser(Vector3(0.0, 0.0, 17.0))
		var mur := _dresser_un_mur(14.0)
		await _temps(0.1)
		await _tirer_le_premier_sort()
		var pris := file.map(_perdu)
		_verifier(pris.min() > 0, "%s : les quatre de la file sont touchés %s" % [arme, pris])
		var fiche := Catalogue.obtenir_capacite(TIRS[arme])
		var au_plus: float = _pouvoirs.degats(int(fiche["degats"]), fiche) * 3.0
		_verifier(pris.max() < au_plus, "%s : une seule fois chacun %s" % [arme, pris])
		_verifier(_perdu(a_cote) == 0, "%s : celui d'à côté n'a rien" % arme)
		_verifier(_perdu(abrite) == 0, "%s : le mur arrête la flèche" % arme)
		_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "%s : il ne reste aucune flèche" % arme)
		mur.free()
		# Il vise le dernier de la file : ceux de devant la prennent aussi.
		await _preparer()
		file.clear()
		for ecart: float in [5.0, 7.0, 9.0]:
			file.append(await _poser(Vector3(0.0, 0.0, ecart)))
		_joueur.get_node("Ciblage").choisir(file[2])
		await _temps(0.1)
		await _tirer_le_premier_sort()
		pris = file.map(_perdu)
		_verifier(pris.min() > 0, "%s : en visant le dernier, ceux de devant sont touchés %s" % [arme, pris])
