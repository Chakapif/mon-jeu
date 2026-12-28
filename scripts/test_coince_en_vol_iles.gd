extends "res://scripts/test_coince_en_vol.gd"
## Suite de test_coince_en_vol.gd : les descentes ordinaires depuis les îles hautes, une
## fois la manche 10 gagnée (c'est elle qui fait monter les îles). Les îles 3, 5 et 6 ont
## été essayées une fois : personne n'y est ramené.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coince_en_vol_iles.gd

var _preparation := true


# L'autre fichier contrôle déjà la manche : ici, seul un échec se dit.
func _verifier(vrai: bool, quoi: String) -> void:
	if not _preparation or not vrai:
		super(vrai, quoi)


func _tout() -> void:
	await _preparer()
	await _jusqu_au_combat("préparation")
	await _tuer_et_decoller("préparation")
	await _tuer_le_dragon()
	_verifier(await _attendre(func(): return not _vol.actif(), 6000), "préparation : au sol")
	await _attendre_la_victoire()
	_preparation = false

	print("\n-- Descentes ordinaires depuis les îles hautes --")
	await _tester_descentes_ordinaires(_au_dessus_des_iles([1, 3, 6]))
	_verifier_sans_foudre()
	_finir()
