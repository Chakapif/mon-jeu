## =============================================================================
## carnet_sorts.gd — Modèle de données : sorts connus + barre de raccourcis
## =============================================================================
## Deux choses séparées :
##   - les sorts CONNUS (appris un jour, pour toujours) ;
##   - la BARRE (4 emplacements par défaut, la classe peut en donner plus : voir
##     classes.json), qui ne fait que pointer vers des sorts
##     déjà connus. Un sort ne peut occuper qu'UN SEUL emplacement à la fois.
##
## Générique (joueur ou PNJ) : réutilisable tel quel.
class_name CarnetSorts
extends RefCounted

const EMPLACEMENTS_PAR_DEFAUT := 4

## Émis quand les sorts connus ou la barre changent.
signal change

## String (id du sort) -> Sort
var _sorts_connus: Dictionary = {}

## Chaque case contient l'id d'un sort connu, ou "" si vide.
var _barre: Array = ["", "", "", ""]

## Les sorts connus que le joueur a sortis de la barre : aucun ne reprend une case tout seul.
var _hors_barre: Array = []

## La barre prêtée par une façon de jouer (facons_de_jouer.gd) : elle se montre et se lance
## à la place de la vraie, qui ne bouge pas. Jamais sauvegardée.
signal pret_perdu
var _pretee = null
var _sorts_pretes: Dictionary = {}
var _pretee_entiere: Array = []  # ce que la façon prête, avant que l'arbre n'en retire


## Montre [param cases] à la place de la barre ("" : case vide). La vraie barre et les sorts
## connus restent tels quels, et ce sont eux que la sauvegarde garde. Avec l'arbre de talents,
## un sort qu'un talent prêt apprend reste vide tant qu'il n'est pas appris (le Soldat n'en a pas).
func preter(cases: Array) -> void:
	_pretee_entiere = cases.duplicate()
	_trier_la_pretee()


func _trier_la_pretee() -> void:
	var de_l_arbre := {}
	if Catalogue.systeme_actif("arbre_talents"):
		for t: Dictionary in Catalogue.arbre_talents().get("talents", []):
			if t.get("pret", true) and t.has("debloque"):
				de_l_arbre[t["debloque"]] = true
	_pretee = _pretee_entiere.map(func(id_sort: String) -> String:
		return "" if de_l_arbre.has(id_sort) and not a_appris(id_sort) else id_sort)
	_sorts_pretes.clear()
	for id_sort: String in _pretee:
		var capacite := Catalogue.obtenir_capacite(id_sort) if id_sort != "" else {}
		if not capacite.is_empty():
			_sorts_pretes[id_sort] = Sort.depuis_dictionnaire(capacite)
	change.emit()


## La vraie barre revient, telle qu'elle était. Sans effet si rien n'est prêté.
func rendre() -> void:
	if _pretee == null:
		return
	_pretee = null
	_sorts_pretes.clear()
	change.emit()


func est_pretee() -> bool:
	return _pretee != null


## La vraie barre, même pendant un prêt.
func barre_a_lui() -> Array:
	return _barre.duplicate()


## Vrai s'il a appris ce sort. Un sort seulement prêté ne compte pas.
func a_appris(id_sort: String) -> bool:
	return _sorts_connus.has(id_sort)


## Fixe le nombre de cases. Les cases gardées ne bougent pas ; en réduisant,
## celles de la fin disparaissent (les sorts restent connus).
func definir_nombre_emplacements(nombre: int) -> void:
	var avant := _barre.size()
	_barre.resize(maxi(nombre, 0))
	for i in range(avant, _barre.size()):
		_barre[i] = ""
	if _barre.size() != avant:
		change.emit()


## Apprend [param sort] (ou le remplace si son id était déjà connu).
func apprendre_sort(sort: Sort) -> void:
	_sorts_connus[sort.id] = sort
	change.emit()


## Retire [param id_sort] des sorts connus et de la barre.
func oublier_sort(id_sort: String) -> void:
	_sorts_connus.erase(id_sort)
	var i := _barre.find(id_sort)
	if i >= 0:
		_barre[i] = ""
	change.emit()


## Ne connaît plus que [param ids] (arbre de talents). [param barre], si elle est
## donnée, remet chaque sort à sa case ; un sort sans case prend la première vide, sauf si le
## joueur l'a sorti de la barre.
func connaitre_seulement(ids: Array, barre: Array = []) -> void:
	for id_sort: String in _sorts_connus.keys():
		if id_sort not in ids:
			oublier_sort(id_sort)
	for id_sort: String in ids:
		var capacite := Catalogue.obtenir_capacite(id_sort)
		if not a_appris(id_sort) and not capacite.is_empty():
			apprendre_sort(Sort.depuis_dictionnaire(capacite))
	if not barre.is_empty():
		_barre.fill("")
		for i in mini(barre.size(), _barre.size()):
			placer_dans_barre(i, barre[i])
	if est_pretee():
		_trier_la_pretee()  # un talent pris pendant le prêt : son sort y paraît
	for id_sort: String in ids:
		var case_vide := _barre.find("")
		if case_vide >= 0 and a_appris(id_sort) and id_sort not in _barre and id_sort not in _hors_barre:
			placer_dans_barre(case_vide, id_sort)


func connait(id_sort: String) -> bool:
	return a_appris(id_sort) or _sorts_pretes.has(id_sort)


## Le Sort correspondant à [param id_sort], ou null si inconnu.
func obtenir_sort(id_sort: String) -> Sort:
	return _sorts_pretes.get(id_sort, _sorts_connus.get(id_sort, null))


## Tous les sorts connus (ordre non garanti), pour un futur menu de sorts.
func obtenir_sorts_connus() -> Array:
	return _sorts_connus.values()


## Place [param id_sort] dans [param emplacement] (à partir de 0). Refuse si :
## l'emplacement est hors limites, le sort n'est pas connu, ou le sort est
## déjà placé dans un AUTRE emplacement de la barre (jamais deux fois).
func placer_dans_barre(emplacement: int, id_sort: String) -> bool:
	if emplacement < 0 or emplacement >= _barre.size():
		push_warning("carnet_sorts.gd : emplacement de barre invalide (%d)" % emplacement)
		return false

	if not a_appris(id_sort):
		return false

	for i in range(_barre.size()):
		if i != emplacement and _barre[i] == id_sort:
			return false

	_barre[emplacement] = id_sort
	_hors_barre.erase(id_sort)
	change.emit()
	return true


## Pose [param id_sort], connu, dans la case [param emplacement]. Déjà dans la barre, les deux
## cases s'échangent leur contenu ; sinon, le sort qui y était quitte la barre et reste connu.
## Renvoie true si la barre a changé.
func deplacer_dans_barre(emplacement: int, id_sort: String) -> bool:
	if est_pretee():
		return false
	var depuis := _barre.find(id_sort)
	if not a_appris(id_sort) or depuis == emplacement or emplacement < 0 or emplacement >= _barre.size():
		return false
	if depuis >= 0:
		_barre[depuis] = _barre[emplacement]
	elif _barre[emplacement] != "":
		_hors_barre.append(_barre[emplacement])
	_barre[emplacement] = id_sort
	_hors_barre.erase(id_sort)
	change.emit()
	return true


## Le joueur vide la case [param emplacement] : son sort reste connu, sans reprendre de case.
func ecarter_de_la_barre(emplacement: int) -> void:
	if emplacement >= 0 and emplacement < _barre.size() and _barre[emplacement] != "":
		_hors_barre.append(_barre[emplacement])
		retirer_de_la_barre(emplacement)


## Les sorts connus que le joueur a sortis de la barre.
func obtenir_hors_barre() -> Array:
	return _hors_barre.duplicate()


## Remet la barre [param cases] ("" : case vide). Un sort qu'on ne connaît plus laisse sa case
## vide. [param dehors] : ceux qui n'y reviennent pas tout seuls ; null : tous les autres.
func ranger(cases: Array, dehors = null) -> void:
	for i in _barre.size():
		var id_sort := str(cases[i]) if i < cases.size() else ""
		_barre[i] = id_sort if a_appris(id_sort) and cases.find(id_sort) == i else ""
	_hors_barre = _sorts_connus.keys().filter(func(id_sort: String) -> bool:
		return id_sort not in _barre and (dehors == null or id_sort in dehors))
	change.emit()


## [param id_sort] vient d'être appris : il peut de nouveau prendre une case vide.
func admettre_dans_la_barre(id_sort: String) -> void:
	_hors_barre.erase(id_sort)


## Ne garde que les capacités de [param cases] ("" : case vide), rangées telles
## quelles. Ne signale rien si la barre est déjà celle-là.
func remplacer(cases: Array) -> void:
	if cases == _barre and _sorts_connus.size() == cases.filter(func(id) -> bool: return id != "").size():
		return
	_sorts_connus.clear()
	_hors_barre.clear()
	_barre = []
	for id_sort: String in cases:
		var capacite := Catalogue.obtenir_capacite(id_sort) if id_sort != "" else {}
		_barre.append("" if capacite.is_empty() else id_sort)
		if not capacite.is_empty():
			_sorts_connus[id_sort] = Sort.depuis_dictionnaire(capacite)
	change.emit()


## Vide un emplacement de la barre (sans effet s'il l'était déjà, ou si
## l'emplacement est hors limites).
func retirer_de_la_barre(emplacement: int) -> void:
	if emplacement >= 0 and emplacement < _barre.size():
		_barre[emplacement] = ""
		change.emit()


## Copie des cases, dans l'ordre (ex. pour affichage) ; celles du prêt s'il y en a un.
func obtenir_barre() -> Array:
	return (_pretee if est_pretee() else _barre).duplicate()


## Seuls les identifiants sont gardés : le reste (nom, coût, recharge, type)
## est relu dans le catalogue, pour qu'un rééquilibrage touche aussi les
## anciennes parties.
func vers_dictionnaire() -> Dictionary:
	var donnees := {
		"connus": _sorts_connus.keys(),
		"barre": _barre.duplicate(),
	}
	if not _hors_barre.is_empty():
		donnees["hors_barre"] = _hors_barre.duplicate()
	return donnees


## Remplace le contenu actuel par celui lu dans [param donnees]. Un identifiant
## absent du catalogue est ignoré avec un avertissement, et sa case de barre
## reste vide. Ignore les entrées invalides plutôt que de planter.
func charger_dictionnaire(donnees: Dictionary) -> void:
	if est_pretee():
		rendre()
		pret_perdu.emit()
	_sorts_connus.clear()
	var connus = donnees.get("connus", [])
	if typeof(connus) == TYPE_ARRAY:
		for id_sort in connus:
			var capacite := Catalogue.obtenir_capacite(String(id_sort))
			if capacite.is_empty():
				push_warning("carnet_sorts.gd : capacité '%s' absente du catalogue, ignorée" % id_sort)
				continue
			apprendre_sort(Sort.depuis_dictionnaire(capacite))

	_barre.fill("")
	var barre_brute = donnees.get("barre", [])
	if typeof(barre_brute) == TYPE_ARRAY:
		for i in range(mini(barre_brute.size(), _barre.size())):
			placer_dans_barre(i, String(barre_brute[i]))
	_hors_barre.clear()
	var ecartes = donnees.get("hors_barre")
	for id_sort in ecartes if ecartes is Array else []:
		if id_sort is String and a_appris(id_sort) and id_sort not in _barre and id_sort not in _hors_barre:
			_hors_barre.append(id_sort)
	change.emit()
