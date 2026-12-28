extends RefCounted
## =============================================================================
## logique.gd — Les sept portes, et le grand assemblage du sanctuaire
## =============================================================================
## Rien ne se voit ici, tout se calcule. Une porte est la liste de ses dessins qui
## ouvrent : pour deux entrées, dans l'ordre ○○, ○●, ●○, ●● (○ vaut 0, ● vaut 1) ;
## pour une seule, ○ puis ●. Le joueur ne voit jamais les noms, seulement les dessins.
##
## L'assemblage est une pyramide sur quatre entrées : trois portes, puis deux, puis
## une. Chaque porte lit ses deux voisines du dessous. La septième, NON, est posée
## sur un des douze fils et le retourne. Les fils sont numérotés dans l'ordre :
##   0 à 5   des entrées à la première rangée (gauche, droite, porte après porte)
##   6 à 9   de la première à la deuxième
##   10, 11  de la deuxième à celle du sommet

const NON := "non"
const DESSINS := {
	NON: [true, false],
	"ou": [false, true, true, true],
	"et": [false, false, false, true],
	"non_et": [true, true, true, false],
	"non_ou": [true, false, false, false],
	"ou_exclusif": [false, true, true, false],
	"egal": [true, false, false, true],
}
const ENTREES := 4
const FILS := 12
const ESSAIS_MAX := 5000

## Les six portes à deux entrées, de 0 (en bas à gauche) à 5 (au sommet).
var portes: Array = []
## Le fil que NON retourne.
var fil_retourne := 0
## Ce que valent les entrées quand l'assemblage apparaît.
var depart: Array = []


## Ce qui sort de la porte [param nom] : une valeur par entrée.
static func sort_un(nom: String, entrees: Array) -> bool:
	return DESSINS[nom][numero(entrees)]


## Le numéro du dessin que forment ces entrées : 0 pour ○○, 3 pour ●●.
static func numero(entrees: Array) -> int:
	var total := 0
	for entree in entrees:
		total = total * 2 + (1 if entree else 0)
	return total


## Les entrées du dessin [param rang], pour [param combien] entrées.
static func dessin(rang: int, combien: int) -> Array:
	return range(combien).map(func(i: int) -> bool: return (rang >> (combien - 1 - i)) & 1 == 1)


## Un assemblage au hasard, mais toujours possible : entre gagnants_min et
## gagnants_max combinaisons sur seize allument le sommet, et il faut changer au
## moins changements_min entrées. La même graine donne le même.
static func tirer(graine: int, reglages: Dictionary) -> RefCounted:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	var noms := DESSINS.keys().filter(func(nom: String) -> bool: return nom != NON)
	for essai in ESSAIS_MAX:
		var nouveau := new()
		nouveau.portes = _melanger(noms, hasard)
		nouveau.fil_retourne = hasard.randi_range(0, FILS - 1)
		var bons: int = nouveau.gagnants().size()
		if bons < int(reglages["gagnants_min"]) or bons > int(reglages["gagnants_max"]):
			continue
		var loin := range(1 << ENTREES).map(func(rang: int) -> Array: return dessin(rang, ENTREES)).filter(
			func(entrees: Array) -> bool:
				return nouveau.changements(entrees) >= maxi(int(reglages["changements_min"]), 1))
		if loin.is_empty():
			continue
		nouveau.depart = loin[hasard.randi_range(0, loin.size() - 1)]
		return nouveau
	push_error("logique.gd : aucun assemblage ne convient à ces réglages")
	return null


static func _melanger(noms: Array, hasard: RandomNumberGenerator) -> Array:
	var reste := noms.duplicate()
	var ordre := []
	while not reste.is_empty():
		ordre.append(reste.pop_at(hasard.randi_range(0, reste.size() - 1)))
	return ordre


## Tout ce qui se passe avec ces quatre entrées : « fils » (douze valeurs, telles
## qu'elles ARRIVENT aux portes), « avant » (avant que NON les retourne), « portes »
## (ce qui sort de chacune) et « sortie ».
func calculer(entrees: Array) -> Dictionary:
	var avant := []
	var fils := []
	var sorties := []
	var dessous := entrees
	var porte := 0
	for combien: int in [3, 2, 1]:
		var rangee := []
		for i in combien:
			var recues := []
			for cote in 2:
				var valeur: bool = dessous[i + cote]
				avant.append(valeur)
				recues.append(not valeur if avant.size() - 1 == fil_retourne else valeur)
			fils.append_array(recues)
			rangee.append(sort_un(portes[porte], recues))
			porte += 1
		sorties.append_array(rangee)
		dessous = rangee
	return {"fils": fils, "avant": avant, "portes": sorties, "sortie": dessous[0]}


## Les combinaisons d'entrées qui allument le sommet.
func gagnants() -> Array:
	return range(1 << ENTREES).map(func(rang: int) -> Array: return dessin(rang, ENTREES)).filter(
		func(entrees: Array) -> bool: return calculer(entrees)["sortie"])


## Combien d'entrées il faut changer, au moins, pour allumer le sommet.
func changements(entrees: Array) -> int:
	var moins := ENTREES + 1
	for gagnant: Array in gagnants():
		moins = mini(moins, range(ENTREES).filter(func(i: int) -> bool: return gagnant[i] != entrees[i]).size())
	return moins
