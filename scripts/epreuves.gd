extends Node3D
## =============================================================================
## epreuves.gd — Les quatre coins de Jeanzantest, un gardien dans chacun
## =============================================================================
## Système « epreuves » (Jeanzantest). Après les vagues 1 à 4, un coin s'ouvre. Tous
## les chiffres sont dans bdd/data/epreuves.json.

const SYSTEME := "epreuves"
const CHEMIN := "res://scripts/bdd/data/epreuves.json"

static var _lus := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _lus.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		if lu is Dictionary:
			_lus = lu
		else:
			push_error("epreuves.gd : %s illisible" % CHEMIN)
	return _lus


## Le coin ouvert après la vague [param rang], de 1 à 4 ; {} s'il n'y en a pas.
static func coin(rang: int) -> Dictionary:
	var coins: Array = reglages().get("coins", [])
	return coins[rang - 1] if rang >= 1 and rang <= coins.size() else {}
