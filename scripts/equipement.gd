## =============================================================================
## equipement.gd — Modèle de données : emplacements d'équipement
## =============================================================================
## Mémorise simplement ce qui est équipé dans chaque emplacement. C'est du pur
## rangement : ce script ne sait pas d'où vient l'objet équipé ni où va l'objet
## retiré.
##
## Les emplacements sont dans data/emplacements.json : 4 sur la carte de jeu, 16
## avec le système "equipement_16". Un objet désigne une sorte ("anneau"), qui
## peut avoir plusieurs emplacements ("anneau_1", "anneau_2").
##
## Important : un PNJ n'a pas forcément d'inventaire (butin), mais aura un
## équipement (étape 2.2 et suivantes). C'est pour ça que ce script ne
## connaît pas Inventaire. La règle « équiper un objet le sort du sac, le
## déséquiper l'y remet » est propre au joueur : elle vit dans joueur.gd,
## qui connaît à la fois son Equipement (ci-dessous) et son Inventaire.
##
## Générique, réutilisable tel quel pour un PNJ plus tard.
class_name Equipement
extends RefCounted

## String (emplacement) -> String (identifiant de l'objet équipé). Un emplacement
## absent du dictionnaire est considéré vide.
var _objets_equipes: Dictionary = {}

## Émis quand un emplacement change.
signal change

## Ce que prête une façon de jouer (facons_de_jouer.gd), emplacement -> objet, "" pour une
## main vide. Le jeu le voit et s'en sert à la place des vrais objets, qui restent rangés
## dessous : ils ne bougent pas, et ce sont eux que la sauvegarde garde. null : rien.
var _pretes = null


## Montre [param objets] à la place de ce qui est porté aux mêmes emplacements.
func preter(objets: Dictionary) -> void:
	_pretes = objets.duplicate()
	change.emit()


## Les vrais objets reviennent. Sans effet si rien n'est prêté.
func rendre() -> void:
	if _pretes == null:
		return
	_pretes = null
	change.emit()


## Vrai si l'objet de [param emplacement] est prêté ; sans emplacement, si quelque chose l'est.
func est_pretee(emplacement := "") -> bool:
	return _pretes != null and (emplacement == "" or _pretes.has(emplacement))


## Les emplacements de cette carte.
static func emplacements() -> Array:
	return Catalogue.lister_emplacements().map(func(e: Dictionary) -> String: return e["id"])


## Ceux qui reçoivent les objets de la sorte [param sorte] (leur champ
## "emplacement" dans objets.json) ; aucun si cette carte n'en a pas.
static func emplacements_pour(sorte: String) -> Array:
	return Catalogue.lister_emplacements().filter(
		func(e: Dictionary) -> bool: return e["accepte"] == sorte).map(
		func(e: Dictionary) -> String: return e["id"])


## Vrai pour un emplacement de cette carte qui n'est pas une pièce d'équipement (la
## longue-vue) : il n'ajoute rien à la force du héros.
static func a_part(emplacement: String) -> bool:
	return Catalogue.lister_emplacements_a_part().any(func(e: Dictionary) -> bool: return e["id"] == emplacement)


## Place [param id_objet] dans [param emplacement], en écrasant l'objet
## précédent s'il y en avait un (il est perdu : c'est à l'appelant de le
## récupérer AVANT, via retirer_objet(), s'il doit être conservé).
## Refuse si l'emplacement n'existe pas.
func equiper_objet(emplacement: String, id_objet: String) -> bool:
	if not emplacements().has(emplacement) and not a_part(emplacement):
		push_warning("equipement.gd : emplacement inconnu '%s'" % emplacement)
		return false
	_objets_equipes[emplacement] = id_objet
	change.emit()
	return true


## Vide [param emplacement] et renvoie l'identifiant de l'objet qui y était équipé
## (chaîne vide "" si l'emplacement était déjà vide ou n'existe pas).
func retirer_objet(emplacement: String) -> String:
	if not _objets_equipes.has(emplacement):
		return ""
	var id_objet: String = _objets_equipes[emplacement]
	_objets_equipes.erase(emplacement)
	change.emit()
	return id_objet


## Identifiant de l'objet équipé dans [param emplacement] ("" si vide) ; celui du prêt s'il y
## en a un. C'est ce que le héros a sur lui : pour savoir ce qui est à lui, a_lui().
func obtenir(emplacement: String) -> String:
	return _pretes[emplacement] if est_pretee(emplacement) else a_lui(emplacement)


## Le vrai objet de [param emplacement], même pendant un prêt.
func a_lui(emplacement: String) -> String:
	return _objets_equipes.get(emplacement, "")


## Les objets portés qui comptent : un emplacement éteint sur cette carte garde
## le sien, sans effet.
func objets_actifs() -> Array:
	return emplacements().filter(func(e: String) -> bool:
		return obtenir(e) != "" if est_pretee(e) else _objets_equipes.has(e)).map(obtenir)


## Ce que l'on voit sur le héros, prêt compris : emplacement -> objet.
func portes() -> Dictionary:
	var vus := _objets_equipes.duplicate()
	for emplacement: String in _pretes if est_pretee() else {}:
		vus[emplacement] = _pretes[emplacement]
		if vus[emplacement] == "":
			vus.erase(emplacement)
	return vus


## Copie des vrais objets, prête à être sérialisée : jamais un prêt.
func vers_dictionnaire() -> Dictionary:
	return _objets_equipes.duplicate()


## Remplace le contenu actuel par celui lu dans [param donnees]. Ignore les
## emplacements inconnus plutôt que de planter sur un fichier corrompu.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_pretes = null  # une autre partie : sorts.pret_perdu le dit à la façon de jouer
	_objets_equipes.clear()
	for emplacement in donnees:
		if Catalogue.emplacement_connu(emplacement):
			_objets_equipes[emplacement] = String(donnees[emplacement])
	change.emit()
