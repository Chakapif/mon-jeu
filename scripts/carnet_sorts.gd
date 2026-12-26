## =============================================================================
## carnet_sorts.gd — Modèle de données : sorts connus + barre de raccourcis
## =============================================================================
## Deux choses séparées :
##   - les sorts CONNUS (appris un jour, pour toujours) ;
##   - la BARRE (4 emplacements), qui ne fait que pointer vers des sorts
##     déjà connus. Un sort ne peut occuper qu'UN SEUL emplacement à la fois.
##
## Générique (joueur ou PNJ) : réutilisable tel quel.
class_name CarnetSorts
extends RefCounted

const NOMBRE_EMPLACEMENTS_BARRE := 4

## String (id du sort) -> Sort
var _sorts_connus: Dictionary = {}

## 4 cases ; chacune contient l'id d'un sort connu, ou "" si vide.
var _barre: Array = ["", "", "", ""]


## Apprend [param sort] (ou le remplace si son id était déjà connu).
func apprendre_sort(sort: Sort) -> void:
	_sorts_connus[sort.id] = sort


func connait(id_sort: String) -> bool:
	return _sorts_connus.has(id_sort)


## Le Sort correspondant à [param id_sort], ou null si inconnu.
func obtenir_sort(id_sort: String) -> Sort:
	return _sorts_connus.get(id_sort, null)


## Tous les sorts connus (ordre non garanti), pour un futur menu de sorts.
func obtenir_sorts_connus() -> Array:
	return _sorts_connus.values()


## Place [param id_sort] dans [param emplacement] (0 à 3). Refuse si :
## l'emplacement est hors limites, le sort n'est pas connu, ou le sort est
## déjà placé dans un AUTRE emplacement de la barre (jamais deux fois).
func placer_dans_barre(emplacement: int, id_sort: String) -> bool:
	if emplacement < 0 or emplacement >= NOMBRE_EMPLACEMENTS_BARRE:
		push_warning("carnet_sorts.gd : emplacement de barre invalide (%d)" % emplacement)
		return false

	if not connait(id_sort):
		return false

	for i in range(NOMBRE_EMPLACEMENTS_BARRE):
		if i != emplacement and _barre[i] == id_sort:
			return false

	_barre[emplacement] = id_sort
	return true


## Vide un emplacement de la barre (sans effet s'il l'était déjà, ou si
## l'emplacement est hors limites).
func retirer_de_la_barre(emplacement: int) -> void:
	if emplacement >= 0 and emplacement < NOMBRE_EMPLACEMENTS_BARRE:
		_barre[emplacement] = ""


## Copie des 4 cases, dans l'ordre (ex. pour affichage).
func obtenir_barre() -> Array:
	return _barre.duplicate()


func vers_dictionnaire() -> Dictionary:
	var connus: Dictionary = {}
	for id_sort in _sorts_connus:
		connus[id_sort] = _sorts_connus[id_sort].vers_dictionnaire()
	return {
		"connus": connus,
		"barre": _barre.duplicate(),
	}


## Remplace le contenu actuel par celui lu dans [param donnees]. Ignore les
## entrées invalides plutôt que de planter sur un fichier corrompu.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_sorts_connus.clear()
	var connus = donnees.get("connus", {})
	if typeof(connus) == TYPE_DICTIONARY:
		for id_sort in connus:
			if typeof(connus[id_sort]) == TYPE_DICTIONARY:
				apprendre_sort(Sort.depuis_dictionnaire(connus[id_sort]))

	_barre = ["", "", "", ""]
	var barre_brute = donnees.get("barre", [])
	if typeof(barre_brute) == TYPE_ARRAY:
		for i in range(mini(barre_brute.size(), NOMBRE_EMPLACEMENTS_BARRE)):
			_barre[i] = String(barre_brute[i])
