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
## Enregistré en autoload sous le nom "Sauvegarde" (voir project.godot).
##
## SAUVEGARDE AUTOMATIQUE : la partie est relue au lancement, avant la scène,
## puis écrite chaque minute, à la mort, à chaque niveau, en quittant, et à
## chaque appel de demander_sauvegarde() (butin, achats, quêtes) :
##     get_node("/root/Sauvegarde").demander_sauvegarde()
## Rien n'est écrit tant que main.gd n'a pas appelé suivre().
##
## Arguments (après "--") :
##   --nouvelle-partie     ni lecture ni écriture : la sauvegarde reste intacte
##   --sauvegarde=CHEMIN   autre fichier (seul moyen d'activer en --headless)
## En --headless ou avec --scenario=, la sauvegarde automatique est coupée.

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

const INTERVALLE_AUTO := 60.0  # secondes
const SUFFIXE_SECOURS := ".precedent"

## Vrai si la partie se lit et s'écrit toute seule.
var actif := false

var _corps: CharacterBody3D
var _position_relue = null  # Vector3 à rendre au joueur, ou null
var _demandee := false
var _minuterie: Timer


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	var scenario := false
	var autre_chemin := ""
	for argument in arguments:
		if argument.begins_with("--sauvegarde="):
			autre_chemin = argument.substr("--sauvegarde=".length())
		scenario = scenario or argument.begins_with("--scenario=")
	if autre_chemin != "":
		chemin = autre_chemin

	_minuterie = Timer.new()
	_minuterie.wait_time = INTERVALLE_AUTO
	_minuterie.timeout.connect(demander_sauvegarde)
	add_child(_minuterie)

	if arguments.has("--nouvelle-partie"):
		return
	if autre_chemin != "" or (DisplayServer.get_name() != "headless" and not scenario):
		demarrer()


## Active la sauvegarde automatique et relit la partie. Un fichier abîmé est
## mis de côté (jamais écrasé) et une nouvelle partie commence.
func demarrer() -> void:
	actif = true
	_position_relue = null
	var joueur: Joueur = get_node("/root/Joueur")
	var resultat := charger(joueur)
	if resultat["reussite"]:
		_position_relue = resultat["position"]
		if not joueur.personnage.est_vivant():
			joueur.personnage.restaurer_tout()
			_position_relue = null  # mort : retour au départ
		return
	if not resultat["existe"]:
		return
	var mis_de_cote := "%s.abime-%d" % [chemin, int(Time.get_unix_time_from_system())]
	if DirAccess.rename_absolute(chemin, mis_de_cote) == OK:
		# Le secours aussi : les prochaines écritures le remplaceraient.
		if FileAccess.file_exists(chemin + SUFFIXE_SECOURS):
			DirAccess.copy_absolute(chemin + SUFFIXE_SECOURS, mis_de_cote + SUFFIXE_SECOURS)
		push_warning("sauvegarde.gd : sauvegarde illisible (%s), mise de côté dans %s. Nouvelle partie." % [resultat["raison"], mis_de_cote])
	else:
		actif = false  # ne surtout pas écraser ce qu'on n'a pas pu déplacer
		push_warning("sauvegarde.gd : sauvegarde illisible et impossible à déplacer, rien ne sera écrit")


## Appelé par main.gd : [param corps] est le nœud Player de la partie.
func suivre(corps: CharacterBody3D) -> void:
	if not actif:
		return
	if _position_relue != null:
		# Une image physique : le décor doit exister pour juger la position.
		await get_tree().physics_frame
		if not is_instance_valid(corps):
			return
		if position_valide(corps, _position_relue):
			corps.global_position = _position_relue
		else:
			push_warning("sauvegarde.gd : position enregistrée invalide %s, retour au départ" % _position_relue)
		_position_relue = null
	_corps = corps
	corps.tree_exiting.connect(_quitter_partie, CONNECT_ONE_SHOT)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if not personnage.niveau_monte.is_connected(_sur_niveau_monte):
		personnage.niveau_monte.connect(_sur_niveau_monte)
		personnage.pv_change.connect(_sur_pv_change)
	_minuterie.start()


## Vrai s'il y a du sol sous [param position] et que le décor n'y enferme pas.
func position_valide(corps: CharacterBody3D, position: Vector3) -> bool:
	if not position.is_finite() or position.length() > 10000.0:
		return false
	var espace := corps.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(
		position + Vector3.UP * 0.5, position + Vector3.DOWN * 30.0, corps.collision_mask, [corps.get_rid()]
	)
	if espace.intersect_ray(rayon).is_empty():
		return false
	var forme := CapsuleShape3D.new()
	forme.radius = 0.25
	forme.height = 1.2
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = forme
	requete.transform = Transform3D(Basis.IDENTITY, position + Vector3.UP * 0.95)
	requete.collision_mask = corps.collision_mask
	requete.exclude = [corps.get_rid()]
	for touche in espace.intersect_shape(requete):
		if touche["collider"] is StaticBody3D:
			return false
	return true


## Écrit la partie à la fin de l'image en cours : plusieurs demandes dans la
## même image ne donnent qu'une écriture. Sans effet hors partie.
func demander_sauvegarde() -> void:
	if _demandee or not actif:
		return
	_demandee = true
	_sauvegarder_partie.call_deferred()


func _sauvegarder_partie() -> void:
	_demandee = false
	if actif and is_instance_valid(_corps) and _corps.is_inside_tree():
		sauvegarder(_corps.global_position, get_node("/root/Joueur"))


func _quitter_partie() -> void:
	_sauvegarder_partie()
	_corps = null
	_minuterie.stop()


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST:
		_sauvegarder_partie()


func _sur_niveau_monte(_niveau: int) -> void:
	demander_sauvegarde()


# Deux fois différé : retour_au_spawn.gd doit d'abord avoir replacé le joueur,
# même si une autre sauvegarde était déjà demandée dans la même image.
func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		_sauvegarder_apres_retour.call_deferred()


func _sauvegarder_apres_retour() -> void:
	_sauvegarder_partie.call_deferred()


## Écrit la sauvegarde. Écrit d'abord dans un fichier temporaire, puis le
## renomme en fichier final : si le jeu s'arrête pendant l'écriture,
## l'ancienne sauvegarde reste intacte (jamais de fichier à moitié écrit).
func sauvegarder(position: Vector3, joueur: Joueur) -> bool:
	# Garde-fou : ni test ni vérification n'écrit dans la partie du joueur.
	if chemin == CHEMIN_SAUVEGARDE and DisplayServer.get_name() == "headless":
		push_warning("sauvegarde.gd : --headless, la partie du joueur n'est pas écrite")
		return false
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
	fichier.flush()
	var erreur_ecriture := fichier.get_error()
	fichier.close()
	if erreur_ecriture != OK:  # disque plein... : l'ancienne sauvegarde reste
		push_error("sauvegarde.gd : écriture incomplète (erreur %d)" % erreur_ecriture)
		return false

	# La sauvegarde précédente reste à côté, en secours.
	if FileAccess.file_exists(chemin) and DirAccess.copy_absolute(chemin, chemin + SUFFIXE_SECOURS) != OK:
		push_warning("sauvegarde.gd : copie de secours impossible")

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

	var analyseur := JSON.new()  # sans erreur moteur sur un fichier abîmé
	var contenu = analyseur.data if analyseur.parse(texte) == OK else null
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
	_retirer_objets_inconnus(joueur)

	resultat["reussite"] = true
	return resultat


## Un objet retiré du catalogue ne reste ni dans le sac ni sur le joueur.
func _retirer_objets_inconnus(joueur: Joueur) -> void:
	var sac := joueur.inventaire.vers_dictionnaire()
	for id_objet in sac:
		if Catalogue.obtenir_objet(id_objet).is_empty():
			push_warning("sauvegarde.gd : objet inconnu '%s' (quantité %d), ignoré" % [id_objet, sac[id_objet]])
			joueur.inventaire.retirer(id_objet, sac[id_objet])
	var equipement := joueur.personnage.equipement
	for emplacement in equipement.vers_dictionnaire():
		if Catalogue.obtenir_objet(equipement.obtenir(emplacement)).is_empty():
			push_warning("sauvegarde.gd : objet inconnu '%s' équipé, ignoré" % equipement.obtenir(emplacement))
			equipement.retirer_objet(emplacement)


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
