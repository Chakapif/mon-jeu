extends SceneTree
## =============================================================================
## test_vie_hors_combat.gd — Hors combat, une barre de vie vide se remplit en deux minutes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_vie_hors_combat.gd
## Réglages de la carte d'essai (vie_barre_pleine_s), quel que soit le maximum du héros. Les autres
## cartes gardent leur vitesse en points, Jeanzantest comprise, qui reprend pourtant ses réglages.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


# Secondes pour passer d'un point de vie au plein, les cinq d'attente en moins.
func _secondes(maximum: int) -> float:
	var perso := Personnage.depuis_classe("Testeur", "mj")
	perso.definir_pv_max(maximum)
	var regen := Regeneration.new()
	regen.personnage = perso
	root.add_child(regen)
	regen.set_physics_process(false)
	perso.definir_pv(maximum)
	perso.definir_pv(1)
	regen.avancer_temps(Regeneration.DELAI_SANS_COMBAT)
	var s := 0.0
	while perso.obtenir_pv() < perso.obtenir_pv_max() and s < 3000.0:
		regen.avancer_temps(0.1)
		s += 0.1
	regen.free()
	return s


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	for maximum: int in [150, 1000, 9398]:
		var s := _secondes(maximum)
		_verifier(absf(s - 120.0) < 1.5, "carte d'essai, %d points de vie : pleine en %.0f s" % [maximum, s])
	Catalogue.choisir_reglages("")
	_verifier(absf(_secondes(1000) - 200.0) < 1.5, "carte de jeu : toujours 5 points par seconde")
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	for maximum: int in [150, 1000, 9398]:
		var s := _secondes(maximum)
		_verifier(absf(s - (maximum - 1) / 30.0) < 1.5, "Jeanzantest, %d points de vie : toujours 30 points par seconde, pleine en %.0f s" % [maximum, s])
	quit(1 if _echecs > 0 else 0)
