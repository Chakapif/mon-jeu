extends Node
## =============================================================================
## sauvegarde.gd — Lecture et écriture de la sauvegarde (user://sauvegarde.json)
## =============================================================================
## Sérialise la position du joueur et TOUT son Joueur (joueur.gd, qui
## contient lui-même son Personnage, son inventaire et ses quêtes). Ne
## connaît rien du nœud Player ni de la scène 3D : juste une position
## (Vector3) et un Joueur.
##
## Gère proprement :
##   - l'absence de sauvegarde (premier lancement) ;
##   - un fichier corrompu ou illisible (jamais de plantage) ;
##   - un numéro de version, pour refuser (ou migrer un jour) une
##     sauvegarde d'un ancien format ;
##   - une écriture atomique (fichier temporaire puis renommage), pour
##     qu'une coupure en cours d'écriture ne détruise pas l'ancienne
##     sauvegarde.
##
## Enregistré en autoload sous le nom "Sauvegarde" (voir project.godot). Rien
## ne l'appelle encore : le jeu ne sauvegarde et ne charge pas tout seul.

const Joueur := preload("res://scripts/joueur.gd")

const CHEMIN_SAUVEGARDE := "user://sauvegarde.json"

## Version du format de sauvegarde. À incrémenter dès que la structure du
## fichier change, pour pouvoir détecter (et migrer, un jour) les anciennes
## sauvegardes au lieu de les lire à l'aveugle.
##   1 : format d'origine
##   2 : ajout de la classe du personnage et du type des capacités
##   3 : ajout de l'expérience
##   4 : les capacités ne sont plus que des identifiants ; le sac et
##       l'équipement contiennent des identifiants d'objets, plus des noms
const VERSION_SAUVEGARDE := 4
## Les versions 1 à 3 se lisent encore : les champs absents prennent une valeur
## sûre (voir Personnage.charger_dictionnaire) et le reste est converti par
## _convertir ci-dessous.
const VERSION_MINIMALE := 1

## Fichier lu et écrit. Les tests le changent AVANT tout accès, pour ne jamais
## toucher à la partie du joueur.
var chemin: String = CHEMIN_SAUVEGARDE


## Écrit la sauvegarde. Écrit d'abord dans un fichier temporaire, puis le
## renomme en fichier final : si le jeu s'arrête pendant l'écriture,
## l'ancienne sauvegarde reste intacte (jamais de fichier à moitié écrit).
func sauvegarder(position: Vector3, joueur: Joueur) -> bool:
	var donnees := {
		"version": VERSION_SAUVEGARDE,
		"position": {"x": position.x, "y": position.y, "z": position.z},
		"joueur": joueur.vers_dictionnaire(),
	}

	var chemin_temporaire := chemin + ".tmp"
	var fichier := FileAccess.open(chemin_temporaire, FileAccess.WRITE)
	if fichier == null:
		push_error(
			"sauvegarde.gd : impossible de créer %s (erreur %d)"
			% [chemin_temporaire, FileAccess.get_open_error()]
		)
		return false

	fichier.store_string(JSON.stringify(donnees, "\t"))
	fichier.close()

	var erreur := DirAccess.rename_absolute(chemin_temporaire, chemin)
	if erreur != OK:
		push_error("sauvegarde.gd : impossible de finaliser la sauvegarde (erreur %d)" % erreur)
		return false

	return true


## Relit la sauvegarde et applique son contenu à [param joueur].
## Renvoie un dictionnaire :
##   - "existe"   : un fichier de sauvegarde a été trouvé sur le disque
##   - "reussite" : la lecture a réussi et joueur a été mis à jour
##   - "raison"   : "" si reussite, sinon une courte explication (ex.
##     "aucune_sauvegarde", "json_invalide", "version_incompatible"...)
##   - "position" : Vector3 du joueur (Vector3.ZERO si pas de réussite)
## Ne plante JAMAIS, quel que soit l'état du fichier : fichier absent,
## illisible ou corrompu renvoient juste reussite = false.
func charger(joueur: Joueur) -> Dictionary:
	var resultat := {
		"existe": false,
		"reussite": false,
		"raison": "",
		"position": Vector3.ZERO,
	}

	if not FileAccess.file_exists(chemin):
		resultat["raison"] = "aucune_sauvegarde"
		return resultat

	resultat["existe"] = true

	var fichier := FileAccess.open(chemin, FileAccess.READ)
	if fichier == null:
		push_warning(
			"sauvegarde.gd : impossible d'ouvrir %s (erreur %d)"
			% [chemin, FileAccess.get_open_error()]
		)
		resultat["raison"] = "fichier_illisible"
		return resultat

	var texte := fichier.get_as_text()
	fichier.close()

	var contenu = JSON.parse_string(texte)
	if typeof(contenu) != TYPE_DICTIONARY:
		push_warning("sauvegarde.gd : fichier corrompu (JSON invalide)")
		resultat["raison"] = "json_invalide"
		return resultat

	var donnees: Dictionary = contenu

	var version := int(donnees.get("version", -1))
	if version < VERSION_MINIMALE or version > VERSION_SAUVEGARDE:
		push_warning(
			"sauvegarde.gd : version de sauvegarde incompatible (%s, attendu %d)"
			% [donnees.get("version"), VERSION_SAUVEGARDE]
		)
		resultat["raison"] = "version_incompatible"
		return resultat

	if typeof(donnees.get("joueur")) != TYPE_DICTIONARY:
		push_warning("sauvegarde.gd : fichier corrompu (section joueur manquante)")
		resultat["raison"] = "structure_invalide"
		return resultat

	var position_brute = donnees.get("position", {})
	if typeof(position_brute) != TYPE_DICTIONARY:
		position_brute = {}
	resultat["position"] = Vector3(
		float(position_brute.get("x", 0.0)),
		float(position_brute.get("y", 0.0)),
		float(position_brute.get("z", 0.0))
	)

	joueur.charger_dictionnaire(_convertir(donnees["joueur"], version))

	resultat["reussite"] = true
	return resultat


## Met la section joueur d'une ancienne sauvegarde au format actuel.
func _convertir(joueur: Dictionary, version: int) -> Dictionary:
	# Avant la 3 : pas d'expérience. Le niveau est gardé, l'expérience part de 0.
	if version < 3 and typeof(joueur.get("personnage")) == TYPE_DICTIONARY:
		joueur["personnage"]["experience"] = 0
	if version < 4:
		_convertir_capacites(joueur)
		_convertir_objets(joueur)
	return joueur


## Avant la 4 : "connus" recopiait toutes les données de chaque capacité. On n'en
## garde que les identifiants (les clés).
func _convertir_capacites(joueur: Dictionary) -> void:
	var personnage = joueur.get("personnage")
	if typeof(personnage) != TYPE_DICTIONARY:
		return
	var sorts = personnage.get("sorts")
	if typeof(sorts) == TYPE_DICTIONARY and typeof(sorts.get("connus")) == TYPE_DICTIONARY:
		sorts["connus"] = sorts["connus"].keys()


## Avant la 4 : le sac et l'équipement contenaient des noms d'objets. Un nom
## introuvable ne peut pas être gardé : il est retiré et écrit dans les journaux.
func _convertir_objets(joueur: Dictionary) -> void:
	var inventaire = joueur.get("inventaire")
	if typeof(inventaire) == TYPE_DICTIONARY:
		var converti := {}
		for nom in inventaire:
			var id_objet := _id_objet(nom)
			if id_objet == "":
				push_warning("sauvegarde.gd : objet introuvable '%s' (quantité %d), retiré du sac" % [nom, int(inventaire[nom])])
				continue
			converti[id_objet] = int(converti.get(id_objet, 0)) + int(inventaire[nom])
		joueur["inventaire"] = converti

	var personnage = joueur.get("personnage")
	if typeof(personnage) != TYPE_DICTIONARY or typeof(personnage.get("equipement")) != TYPE_DICTIONARY:
		return
	var equipement: Dictionary = personnage["equipement"]
	for emplacement in equipement.keys():
		var nom := String(equipement[emplacement])
		var id_objet := _id_objet(nom)
		if id_objet == "":
			push_warning("sauvegarde.gd : objet introuvable '%s', retiré de l'emplacement '%s'" % [nom, emplacement])
			equipement.erase(emplacement)
		else:
			equipement[emplacement] = id_objet


## Identifiant correspondant à [param nom] (déjà un identifiant, ou le nom d'un
## objet : le premier du catalogue s'ils sont plusieurs à le porter), sinon "".
func _id_objet(nom: String) -> String:
	if not Catalogue.obtenir_objet(nom).is_empty():
		return nom
	var trouves := Catalogue.filtrer_objets(func(objet): return objet["nom"] == nom)
	return "" if trouves.is_empty() else trouves[0]["id"]
