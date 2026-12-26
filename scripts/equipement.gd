## =============================================================================
## equipement.gd — Modèle de données : emplacements d'équipement
## =============================================================================
## Mémorise simplement ce qui est équipé dans chaque emplacement (arme,
## bouclier, casque, torse). C'est du pur rangement : ce script ne sait pas
## d'où vient l'objet équipé ni où va l'objet retiré.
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

## Émis quand le contenu change.
signal contenu_change

## Emplacements valides. À étendre ici (et nulle part ailleurs) si un jour
## on ajoute des bottes, des gants, etc.
const EMPLACEMENTS := ["arme", "bouclier", "casque", "torse"]

## String (emplacement) -> String (identifiant de l'objet équipé). Un emplacement
## absent du dictionnaire est considéré vide.
var _objets_equipes: Dictionary = {}


## Place [param id_objet] dans [param emplacement], en écrasant l'objet
## précédent s'il y en avait un (il est perdu : c'est à l'appelant de le
## récupérer AVANT, via retirer_objet(), s'il doit être conservé).
## Refuse si l'emplacement n'existe pas.
func equiper_objet(emplacement: String, id_objet: String) -> bool:
	if not EMPLACEMENTS.has(emplacement):
		push_warning("equipement.gd : emplacement inconnu '%s'" % emplacement)
		return false
	_objets_equipes[emplacement] = id_objet
	contenu_change.emit()
	return true


## Vide [param emplacement] et renvoie l'identifiant de l'objet qui y était équipé
## (chaîne vide "" si l'emplacement était déjà vide ou n'existe pas).
func retirer_objet(emplacement: String) -> String:
	if not _objets_equipes.has(emplacement):
		return ""
	var id_objet: String = _objets_equipes[emplacement]
	_objets_equipes.erase(emplacement)
	contenu_change.emit()
	return id_objet


## Identifiant de l'objet équipé dans [param emplacement] ("" si vide).
func obtenir(emplacement: String) -> String:
	return _objets_equipes.get(emplacement, "")


## Copie du contenu, prête à être sérialisée.
func vers_dictionnaire() -> Dictionary:
	return _objets_equipes.duplicate()


## Remplace le contenu actuel par celui lu dans [param donnees]. Ignore les
## emplacements inconnus plutôt que de planter sur un fichier corrompu.
func charger_dictionnaire(donnees: Dictionary) -> void:
	_objets_equipes.clear()
	for emplacement in donnees:
		if EMPLACEMENTS.has(emplacement):
			_objets_equipes[emplacement] = String(donnees[emplacement])
	contenu_change.emit()
