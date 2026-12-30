extends "res://scripts/marche_de_vague.gd"
## =============================================================================
## marche_de_coin.gd — Il garde son coin : il attend, poursuit, puis rentre
## =============================================================================
## Posé sur « marche » (ennemi.gd) du gardien d'un coin et de sa petite foule. Son but est
## le centre du coin. Il poursuit le héros tant que celui-ci est dans le coin. Frappé de plus
## loin, il va le chercher, sans jamais quitter son coin. Le château ne l'intéresse pas.
## Réglages : epreuves.json, « rayon_du_coin_m », et la rancune d'assauts.json.

## Les mêmes noms que marche_foule.gd, que lisent gardien_de_vague.gd et ennemi.gd.
var coince := 0.0
var pas_a_lui := 0.0
var chasseur := false


func doit_marcher(heros: Node3D, delta: float) -> bool:
	_rancune = maxf(_rancune - delta, 0.0)
	if not dans_son_coin(_ennemi.global_position):
		_rancune = 0.0  # au bout de son coin : il fait demi-tour
	_poursuit = heros != null and (_rancune > 0.0 or dans_son_coin(heros.global_position))
	return not _poursuit


func dans_son_coin(point: Vector3) -> bool:
	return _a_plat(point, _but) <= float(_reglages["rayon_m"])


func en_poursuite() -> bool:
	return _poursuit


func allure() -> float:
	return pas_a_lui if pas_a_lui > 0.0 else course
