## =============================================================================
## personnage.gd — Modèle de données GÉNÉRIQUE : identité + stats + équipement
## + sorts d'UN personnage, joueur ou PNJ
## =============================================================================
## Ce script ne sait pas s'il représente le joueur ou un PNJ, et c'est fait
## exprès : il ne contient QUE ce que tout personnage a en commun.
##   - identité : nom, niveau
##   - statistiques vitales : points de vie, mana (avec signaux de
##     changement, pour qu'une interface puisse s'abonner sans interroger
##     le modèle à chaque frame)
##   - équipement (voir equipement.gd)
##   - sorts connus + barre de sorts (voir carnet_sorts.gd)
##
## Ce qui N'EST PAS ici, volontairement : l'inventaire (sac à objets) et la
## progression des quêtes. Ça n'a de sens QUE pour le joueur, et ça se
## trouve dans joueur.gd, qui COMPOSE un Personnage plutôt que d'en hériter
## (pas d'héritage ici : un PNJ aura son propre petit script qui composera
## lui aussi un Personnage, cf. scripts/README_donnees.md).
##
## Plusieurs Personnage peuvent exister en même temps (le joueur, chaque
## PNJ, chaque ennemi) : ce n'est PAS un singleton/autoload.
class_name Personnage
extends RefCounted

## Émis à chaque changement de nom.
signal nom_change(nom: String)
## Émis à chaque changement de niveau.
signal niveau_change(niveau: int)
## Émis à chaque changement des points de vie (valeur courante ET maximum).
signal pv_change(pv: int, pv_max: int)
## Émis à chaque changement de mana (valeur courante ET maximum).
signal mana_change(mana: int, mana_max: int)

var equipement: Equipement
var sorts: CarnetSorts

var _nom: String
var _niveau: int
var _points_de_vie: int
var _points_de_vie_max: int
var _mana: int
var _mana_max: int


## Les valeurs par défaut suffisent pour un essai rapide ; un PNJ passera
## plutôt ses propres valeurs (ex. Personnage.new("Gobelin", 2, 12, 0)).
func _init(nom: String = "Personnage", niveau: int = 1, pv_max: int = 20, mana_max: int = 10) -> void:
	equipement = Equipement.new()
	sorts = CarnetSorts.new()
	_nom = nom
	_niveau = maxi(niveau, 1)
	_points_de_vie_max = maxi(pv_max, 1)
	_points_de_vie = _points_de_vie_max
	_mana_max = maxi(mana_max, 0)
	_mana = _mana_max


# --- Identité ----------------------------------------------------------

func obtenir_nom() -> String:
	return _nom


func definir_nom(nom: String) -> void:
	_nom = nom
	nom_change.emit(_nom)


func obtenir_niveau() -> int:
	return _niveau


func definir_niveau(niveau: int) -> void:
	_niveau = maxi(niveau, 1)
	niveau_change.emit(_niveau)


# --- Points de vie -------------------------------------------------------

func obtenir_pv() -> int:
	return _points_de_vie


func obtenir_pv_max() -> int:
	return _points_de_vie_max


func est_vivant() -> bool:
	return _points_de_vie > 0


## Fixe les PV courants à une valeur précise (ex. relecture de sauvegarde).
## Toujours borné entre 0 et le maximum actuel : impossible de sortir de
## cette plage par ce chemin.
func definir_pv(valeur: int) -> void:
	_points_de_vie = clampi(valeur, 0, _points_de_vie_max)
	pv_change.emit(_points_de_vie, _points_de_vie_max)


## Ajoute ou retire des PV (delta positif = soin, négatif = dégâts).
## C'est la méthode que le futur système de combat utilisera.
func modifier_pv(delta: int) -> void:
	definir_pv(_points_de_vie + delta)


## Change le maximum de PV. Reclampe aussitôt les PV courants si le nouveau
## maximum est plus bas qu'avant.
func definir_pv_max(valeur: int) -> void:
	_points_de_vie_max = maxi(valeur, 1)
	definir_pv(_points_de_vie)


# --- Mana ------------------------------------------------------------------

func obtenir_mana() -> int:
	return _mana


func obtenir_mana_max() -> int:
	return _mana_max


func definir_mana(valeur: int) -> void:
	_mana = clampi(valeur, 0, _mana_max)
	mana_change.emit(_mana, _mana_max)


func modifier_mana(delta: int) -> void:
	definir_mana(_mana + delta)


func definir_mana_max(valeur: int) -> void:
	_mana_max = maxi(valeur, 0)
	definir_mana(_mana)


# --- Sérialisation -----------------------------------------------------

func vers_dictionnaire() -> Dictionary:
	return {
		"nom": _nom,
		"niveau": _niveau,
		"points_de_vie": _points_de_vie,
		"points_de_vie_max": _points_de_vie_max,
		"mana": _mana,
		"mana_max": _mana_max,
		"equipement": equipement.vers_dictionnaire(),
		"sorts": sorts.vers_dictionnaire(),
	}


func charger_dictionnaire(donnees: Dictionary) -> void:
	definir_nom(String(donnees.get("nom", _nom)))
	definir_niveau(int(donnees.get("niveau", _niveau)))
	definir_pv_max(int(donnees.get("points_de_vie_max", _points_de_vie_max)))
	definir_pv(int(donnees.get("points_de_vie", _points_de_vie)))
	definir_mana_max(int(donnees.get("mana_max", _mana_max)))
	definir_mana(int(donnees.get("mana", _mana)))

	var donnees_equipement = donnees.get("equipement", {})
	if typeof(donnees_equipement) == TYPE_DICTIONARY:
		equipement.charger_dictionnaire(donnees_equipement)

	var donnees_sorts = donnees.get("sorts", {})
	if typeof(donnees_sorts) == TYPE_DICTIONARY:
		sorts.charger_dictionnaire(donnees_sorts)
