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
##   - une écriture sûre (fichier temporaire relu puis renommé) : coupure ou
##     disque plein laissent l'ancienne sauvegarde intacte ;
##   - un fichier refusé ou en partie abîmé, dont une copie "*.abime-*" est
##     toujours gardée.
##
## Le fichier sépare deux choses :
##   "partie" : la partie en cours (position, personnage, sac, quêtes), absente
##              juste après une partie perdue ;
##   "compte" : ce qui reste d'une partie à l'autre : le coffre personnel. Le
##              reste est recopié tel quel à chaque écriture.
## Sac et coffre s'écrivent ensemble : un objet passé de l'un à l'autre n'est
## jamais enregistré deux fois, ni perdu.
##
## Enregistré en autoload sous le nom "Sauvegarde" (voir project.godot).
##
## Chaque carte a son fichier (scripts/cartes.gd) : on ne passe jamais de
## butin ni de niveaux de l'une à l'autre.
##
## SAUVEGARDE AUTOMATIQUE : la partie est relue à l'ouverture d'une carte, avant
## que ses nœuds soient prêts, puis écrite chaque minute, à la mort, à chaque niveau, en quittant, et à
## chaque appel de demander_sauvegarde() (butin, achats, quêtes) :
##     get_node("/root/Sauvegarde").demander_sauvegarde()
## Rien n'est écrit tant que main.gd n'a pas appelé suivre().
##
## Arguments (après "--") :
##   --nouvelle-partie     ni lecture ni écriture : la sauvegarde reste intacte
##   --sauvegarde=CHEMIN   autre fichier (seul moyen d'activer en --headless) :
##                         celui de la carte d'essai ; la carte de jeu y ajoute "_jeu"
## En --headless ou avec --scenario=, la sauvegarde automatique est coupée.

const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Cartes := preload("res://scripts/cartes.gd")

const CHEMIN_SAUVEGARDE := "user://sauvegarde.json"

## Version du format de sauvegarde. À incrémenter dès que la structure du
## fichier change, pour pouvoir détecter (et migrer, un jour) les anciennes
## sauvegardes au lieu de les lire à l'aveugle.
##   1 : format d'origine
##   2 : ajout de la classe du personnage et du type des capacités
##   3 : ajout de l'expérience
##   4 : les capacités ne sont plus que des identifiants ; le sac et
##       l'équipement contiennent des identifiants d'objets, plus des noms
##   5 : "position" et "joueur" passent dans "partie" ; ajout de "compte"
const VERSION_SAUVEGARDE := 5
## Les versions 1 à 4 se lisent encore : les champs absents prennent une valeur
## sûre (voir Personnage.charger_dictionnaire) et le reste est converti par
## _convertir ci-dessous.
const VERSION_MINIMALE := 1

## Fichier lu et écrit. Les tests le changent AVANT tout accès, pour ne jamais
## toucher à la partie du joueur.
var chemin: String = CHEMIN_SAUVEGARDE

const INTERVALLE_AUTO := 60.0  # secondes

## Types attendus dans la section "joueur" (JSON : tout nombre est un float).
const FORME_JOUEUR := {
	"personnage": {
		"nom": TYPE_STRING, "classe": TYPE_STRING,
		"niveau": TYPE_FLOAT, "experience": TYPE_FLOAT,
		"points_de_vie": TYPE_FLOAT, "points_de_vie_max": TYPE_FLOAT,
		"mana": TYPE_FLOAT, "mana_max": TYPE_FLOAT,
		"equipement": {"*": TYPE_STRING},
		"sorts": {"connus": [], "barre": []},
	},
	"inventaire": {"*": TYPE_FLOAT},
	"pieces": TYPE_FLOAT,
	"vague": TYPE_FLOAT,
	"barre_objets": [],
	"marchand": {"cycle": TYPE_FLOAT, "stock": {"*": TYPE_FLOAT}},
	"quetes": {"*": {
		"id": TYPE_STRING, "nombre_etapes": TYPE_FLOAT, "etape_actuelle": TYPE_FLOAT,
		"statut": TYPE_FLOAT, "recompense_donnee": TYPE_BOOL, "fois_rendue": TYPE_FLOAT,
		"attend_reponse": TYPE_BOOL,
	}},
}
const SUFFIXE_SECOURS := ".precedent"
const SAUVEGARDE_MAX_MS := 100

## Vrai si la partie se lit et s'écrit toute seule.
var actif := false

## Émis avant de quitter ou de recharger la carte : un essai en cours rend au
## joueur son état d'avant (gestes_boss.gd).
signal bientot_fermee

## Émis quand une nouvelle manche commence, après une partie perdue.
signal manche_commencee(numero: int)

## La carte ouverte ("jeu" ou "essai"), "" sur l'accueil.
var carte := ""
## Ce qui survit à une partie effacée : numéros de manche et essais choisis.
var chemin_carnet := "user://manches.cfg"
# Copie d'un fichier ; les tests la remplacent pour simuler une écriture interrompue.
var copier := func(de: String, vers: String) -> int: return DirAccess.copy_absolute(de, vers)
## Copie de la partie d'une carte "abri" pendant qu'on y essaie de tout perdre.
const SUFFIXE_ABRI := ".abri"

## Le coffre personnel (scenes/coffre_personnel.tscn) : gardé d'une partie à
## l'autre, même quand la mort efface tout le reste.
var coffre := Inventaire.new("coffre_personnel_cases")
## Les objets jetés (objets_au_sol.gd) : {"cle", "quantite", "position": [x, y, z]}.
## Ils font partie de la partie, comme le sac, et s'écrivent avec lui.
var au_sol: Array = []
## Ce qui reste d'autre entre deux parties. Rien ne l'utilise encore.
var compte: Dictionary = {}

var _automatique := false  # vrai : ouvrir une carte lit et écrit sa partie
var _autre_chemin := ""    # --sauvegarde=
var _corps: CharacterBody3D
var _position_relue = null  # Vector3 à rendre au joueur, ou null
var _demandee := false
var _suspendue := false
var _minuterie: Timer


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	var scenario := false
	for argument in arguments:
		if argument.begins_with("--sauvegarde="):
			_autre_chemin = argument.substr("--sauvegarde=".length())
		scenario = scenario or argument.begins_with("--scenario=")
	if _autre_chemin != "":
		chemin = _autre_chemin

	_minuterie = Timer.new()
	_minuterie.wait_time = INTERVALLE_AUTO
	_minuterie.timeout.connect(demander_sauvegarde)
	add_child(_minuterie)

	_automatique = not arguments.has("--nouvelle-partie") \
		and (_autre_chemin != "" or (DisplayServer.get_name() != "headless" and not scenario))


## Fichier de la partie d'une carte ("jeu" ou "essai").
func chemin_de(carte: String) -> String:
	if _autre_chemin == "":
		return Cartes.CARTES[carte]["sauvegarde"]
	var suffixe: String = Cartes.CARTES[carte]["suffixe"]
	return "%s%s.%s" % [_autre_chemin.get_basename(), suffixe, _autre_chemin.get_extension()]


## Appelé par main.gd quand la scène d'une carte entre dans l'arbre. Sans
## sauvegarde automatique (tests, --headless), ne fait rien.
func ouvrir_carte(nom: String) -> void:
	carte = nom
	if not _automatique:
		return
	chemin = chemin_de(nom)
	# Essai coupé mais partie restée à l'abri (jeu fermé entre les deux) : la rendre.
	if partie_a_l_abri() and not tout_perdu() and FileAccess.file_exists(chemin + SUFFIXE_ABRI) \
			and not _rendre_la_partie():
		return  # rien n'est lu ni écrit : la vraie partie attend à l'abri
	demarrer()


## --- Tout perdre à la mort -------------------------------------------------
## Sur une carte "abri" (cartes.gd), seul l'essai choisi par le joueur compte,
## et sa partie est copiée avant : elle n'est jamais perdue. Ailleurs, c'est le
## système "tout_perdu_a_la_mort" de data/systemes.json.

func partie_a_l_abri() -> bool:
	return carte == "" or bool(Cartes.CARTES[carte].get("abri", false))


func tout_perdu() -> bool:
	if partie_a_l_abri():
		return bool(_carnet().get_value("essais", carte, false))
	return Catalogue.systeme_actif("tout_perdu_a_la_mort")


## Le bouton d'essai (carte "abri" seulement). Le couper rend la partie d'avant
## et recharge la carte.
func essayer_tout_perdu(allume: bool) -> void:
	if carte == "" or not partie_a_l_abri() or allume == tout_perdu():
		return
	bientot_fermee.emit()
	if allume:
		_sauvegarder_partie()
		var deja := FileAccess.file_exists(chemin + SUFFIXE_ABRI)
		if not _abriter():
			return  # pas de copie, pas d'essai
		if not _noter_au_carnet("essais", true) and not deja:
			# Essai non retenu : la copie reviendrait par-dessus les progrès.
			DirAccess.remove_absolute(chemin + SUFFIXE_ABRI)
		return
	if not FileAccess.file_exists(chemin + SUFFIXE_ABRI):
		_noter_au_carnet("essais", false)
		return
	if not _rendre_la_partie():
		return  # l'essai reste allumé : on réessaiera
	_noter_au_carnet("essais", false)
	actif = false  # la scène qui part ne doit rien écrire par-dessus
	_corps = null
	_recharger()


## Numéro de la manche en cours : 1 au départ, un de plus après chaque partie
## perdue. Une valeur par carte.
func manche() -> int:
	return int(_carnet().get_value("manches", carte, 1))


## À la mort : efface la partie si le réglage le demande, et le dit. Rien n'est
## plus écrit jusqu'à recommencer().
func perdre_la_partie() -> bool:
	if not tout_perdu():
		return false
	if actif and partie_a_l_abri() and not _abriter():
		push_warning("sauvegarde.gd : partie non mise à l'abri, rien n'est effacé")
		return false
	if actif:
		var fichiers := [chemin, chemin + SUFFIXE_SECOURS, chemin + ".tmp"]
		var reste := _compte_a_ecrire()
		if not reste.is_empty():
			# Un fichier sans "partie" remplace l'ancien d'un coup : même coupé ici,
			# le jeu retrouve soit l'ancienne partie, soit le coffre seul.
			if not _ecrire({"version": VERSION_SAUVEGARDE, "compte": reste}):
				push_warning("sauvegarde.gd : coffre non écrit, rien n'est effacé")
				return false
			fichiers.erase(chemin)
		for fichier in fichiers:
			if FileAccess.file_exists(fichier) and not _partie_reelle_interdite():
				DirAccess.remove_absolute(fichier)
		actif = false
		_minuterie.stop()
	return true


## Une nouvelle manche : joueur neuf, carte rechargée.
func recommencer() -> void:
	var suivante := manche() + 1
	_noter_au_carnet("manches", suivante)
	_corps = null
	manche_commencee.emit(suivante)
	# La liste de rachat survit à la partie perdue (choix provisoire).
	var marchand: Marchand = get_node("/root/Joueur").marchand
	var rachats := marchand.rachats.duplicate(true)
	_recharger()
	marchand.rachats = rachats


## Recharge la carte pour appliquer un choix, la partie gardée. Renvoie false,
## sans rien faire, si elle n'a pas pu être écrite.
func recharger_carte() -> bool:
	bientot_fermee.emit()
	var relue := false
	if actif:
		relue = _sauvegarder_partie()
		if not relue:
			return false
	_corps = null
	# Sans sauvegarde automatique, rien ne serait relu : le Joueur reste tel quel.
	_recharger(relue and _automatique)
	return true


func _recharger(joueur_neuf := true) -> void:
	if joueur_neuf:
		get_node("/root/Joueur").reinitialiser()
		au_sol = []
	get_tree().paused = false
	if get_tree().current_scene != null:
		get_tree().reload_current_scene.call_deferred()


# Copie la partie de côté. N'écrase jamais une copie déjà faite : c'est elle la
# vraie partie. La copie est relue avant d'être adoptée. Sans partie écrite, un
# fichier vide le retient.
func _abriter() -> bool:
	var abri := chemin + SUFFIXE_ABRI
	if _partie_reelle_interdite():
		return false
	if FileAccess.file_exists(abri):
		return true
	# Partie absente ou vide : le secours de l'écriture précédente la vaut.
	for source in [chemin, chemin + SUFFIXE_SECOURS]:
		if not FileAccess.file_exists(source):
			continue
		var contenu := FileAccess.open(source, FileAccess.READ)
		if contenu == null:
			push_warning("sauvegarde.gd : %s illisible, pas de mise à l'abri" % source)
			return false
		var octets := contenu.get_buffer(contenu.get_length())
		contenu.close()
		if octets.is_empty():
			continue
		var essai := abri + ".tmp"
		if copier.call(source, essai) != OK or FileAccess.get_file_as_bytes(essai) != octets \
				or DirAccess.rename_absolute(essai, abri) != OK:
			DirAccess.remove_absolute(essai)
			push_warning("sauvegarde.gd : copie à l'abri incomplète, rien n'est effacé")
			return false
		return true
	return FileAccess.open(abri, FileAccess.WRITE) != null


# Remet la partie à sa place en la renommant : la copie ne peut pas rester et
# revenir plus tard par-dessus les progrès. Illisible : on ne touche à rien.
func _rendre_la_partie() -> bool:
	var abri := chemin + SUFFIXE_ABRI
	if not FileAccess.file_exists(abri) or _partie_reelle_interdite():
		return false
	var contenu := FileAccess.open(abri, FileAccess.READ)
	if contenu == null:
		push_error("sauvegarde.gd : %s illisible, rien n'est touché" % abri)
		return false
	var vide := contenu.get_length() == 0
	contenu.close()
	if DirAccess.rename_absolute(abri, chemin) != OK:
		push_error("sauvegarde.gd : partie à l'abri non rendue, elle reste dans %s" % abri)
		return false
	if vide:  # il n'y avait pas de partie
		DirAccess.remove_absolute(chemin)
		DirAccess.remove_absolute(chemin + SUFFIXE_SECOURS)  # celui de l'essai
	return true


# Ni test ni vérification ne touche à la partie du joueur.
func _partie_reelle_interdite() -> bool:
	var reelle: bool = Cartes.CARTES.values().any(func(c): return chemin == c["sauvegarde"])
	return reelle and DisplayServer.get_name() == "headless"


func _carnet() -> ConfigFile:
	var fichier := ConfigFile.new()
	fichier.load(chemin_carnet)  # absent : vide
	return fichier


func _noter_au_carnet(section: String, valeur) -> bool:
	var fichier := _carnet()
	fichier.set_value(section, carte, valeur)
	if fichier.save(chemin_carnet) != OK:
		push_warning("sauvegarde.gd : %s non écrit" % chemin_carnet)
		return false
	return true


## Appelé en quittant une carte, sa partie déjà écrite : rien n'en reste en
## mémoire, ni ici ni dans le Joueur.
func fermer_carte() -> void:
	carte = ""
	actif = false
	_demandee = false
	_position_relue = null
	_corps = null
	_minuterie.stop()
	_lire_compte({})
	au_sol = []
	get_node("/root/Joueur").reinitialiser()


## Active la sauvegarde automatique et relit la partie. Un fichier abîmé est
## mis de côté (jamais écrasé) et une nouvelle partie commence.
func demarrer() -> void:
	actif = true
	_position_relue = null
	_lire_compte({})
	au_sol = []
	var joueur: Joueur = get_node("/root/Joueur")
	var resultat := charger(joueur)
	if resultat["reussite"]:
		# Mort enregistrée : retour au départ.
		_position_relue = null if resultat["mort"] else resultat["position"]
	elif resultat["existe"] and FileAccess.file_exists(chemin):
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
			corps.reset_physics_interpolation()  # pas de glissade depuis le départ
		else:
			push_warning("sauvegarde.gd : position enregistrée invalide %s, retour au départ" % _position_relue)
		_position_relue = null
	_corps = corps
	corps.tree_exiting.connect(_quitter_partie, CONNECT_ONE_SHOT)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if not personnage.niveau_monte.is_connected(_sur_niveau_monte):
		personnage.niveau_monte.connect(_sur_niveau_monte)
		personnage.pv_change.connect(_sur_pv_change)
	var quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes
	# Signal ajouté avec la première quête (#69).
	if quetes.has_signal("quete_rendue") and not quetes.is_connected("quete_rendue", _sur_quete_rendue):
		quetes.connect("quete_rendue", _sur_quete_rendue)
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


## Un essai commence (gestes_boss.gd) : la partie est écrite telle qu'elle est,
## puis plus rien ne s'écrit jusqu'à reprendre(). Le fichier ne contient donc ni
## position en l'air, ni perte, même si le jeu s'arrête net.
func suspendre() -> void:
	_sauvegarder_partie()
	_suspendue = true


func reprendre() -> void:
	_suspendue = false


func _sauvegarder_partie() -> bool:
	_demandee = false
	if _suspendue:
		return false
	if actif and is_instance_valid(_corps) and _corps.is_inside_tree():
		# En pleine scène de mort, rien à écrire : ce sera au noir.
		var retour := _corps.get_node_or_null("RetourAuSpawn")
		if retour != null and retour.en_cours() and not get_node("/root/Joueur").personnage.est_vivant():
			return false
		# En vol, on reprendra au départ du vol, pas en plein ciel.
		var position := _corps.global_position
		var vol := _corps.get_node_or_null("VolPlane")
		if vol != null and vol.actif():
			position = vol.point_de_depart
		return sauvegarder(position, get_node("/root/Joueur"))
	return false


func _quitter_partie() -> void:
	_abreger_la_mort()
	_sauvegarder_partie()
	_corps = null
	_minuterie.stop()


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST:
		bientot_fermee.emit()
		_abreger_la_mort()
		_sauvegarder_partie()


# Fermer en pleine chute ne doit pas faire échapper à ce que coûte la mort.
func _abreger_la_mort() -> void:
	if not is_instance_valid(_corps) or not _corps.is_inside_tree():
		return
	var retour := _corps.get_node_or_null("RetourAuSpawn")
	if retour != null and retour.en_cours():
		retour.terminer_maintenant()


func _sur_quete_rendue(_id_quete: String, _nombre: int) -> void:
	demander_sauvegarde()


func _sur_niveau_monte(_niveau: int) -> void:
	demander_sauvegarde()


# Deux fois différé : retour_au_spawn.gd doit d'abord avoir replacé le joueur,
# même si une autre sauvegarde était déjà demandée dans la même image.
func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		RetourAuSpawn.quand_sombre(self, _sauvegarder_apres_retour, true)


func _sauvegarder_apres_retour() -> void:
	_sauvegarder_partie.call_deferred()


## Écrit la partie et le compte.
func sauvegarder(position: Vector3, joueur: Joueur) -> bool:
	var partie := {
		"position": {"x": position.x, "y": position.y, "z": position.z},
		"joueur": joueur.vers_dictionnaire(),
	}
	if joueur.inventaire.se_range():
		partie["places_sac"] = joueur.inventaire.cases()
	if not au_sol.is_empty():
		partie["au_sol"] = au_sol
	return _ecrire({"version": VERSION_SAUVEGARDE, "compte": _compte_a_ecrire(), "partie": partie})


func _compte_a_ecrire() -> Dictionary:
	var tout := compte.duplicate()
	var cases := coffre.cases()
	if not cases.is_empty():
		tout["coffre"] = cases
	return tout


# Renvoie false s'il est abîmé (ce qui reste lisible est gardé).
func _lire_compte(lu) -> bool:
	compte = lu.duplicate() if lu is Dictionary else {}
	var cases = compte.get("coffre", [])
	compte.erase("coffre")
	return coffre.charger_cases(cases if cases is Array else []) \
		and lu is Dictionary and cases is Array


## Écrit d'abord dans un fichier temporaire, puis le renomme en fichier final :
## si le jeu s'arrête pendant l'écriture, l'ancienne sauvegarde reste intacte
## (jamais de fichier à moitié écrit).
func _ecrire(donnees: Dictionary) -> bool:
	# Garde-fou : ni test ni vérification n'écrit dans la partie du joueur.
	if _partie_reelle_interdite():
		push_warning("sauvegarde.gd : --headless, la partie du joueur n'est pas écrite")
		return false
	var debut := Time.get_ticks_msec()
	var chemin_temporaire := chemin + ".tmp"
	var fichier := FileAccess.open(chemin_temporaire, FileAccess.WRITE)
	if fichier == null:
		push_error(
			"sauvegarde.gd : impossible de créer %s (erreur %d)"
			% [chemin_temporaire, FileAccess.get_open_error()]
		)
		return false

	var texte := JSON.stringify(donnees, "\t")
	fichier.store_string(texte)
	fichier.flush()
	var erreur_ecriture := fichier.get_error()
	fichier.close()
	# Disque plein : Godot ne le signale pas toujours, on relit ce qui est écrit.
	if erreur_ecriture != OK or FileAccess.get_file_as_string(chemin_temporaire) != texte:
		DirAccess.remove_absolute(chemin_temporaire)
		push_error("sauvegarde.gd : écriture incomplète, l'ancienne sauvegarde est gardée")
		return false

	# La sauvegarde précédente reste à côté, en secours.
	if FileAccess.file_exists(chemin) and DirAccess.copy_absolute(chemin, chemin + SUFFIXE_SECOURS) != OK:
		push_warning("sauvegarde.gd : copie de secours impossible")

	var erreur := DirAccess.rename_absolute(chemin_temporaire, chemin)
	if erreur != OK:
		push_error("sauvegarde.gd : impossible de finaliser la sauvegarde (erreur %d)" % erreur)
		return false

	var duree := Time.get_ticks_msec() - debut
	if duree > SAUVEGARDE_MAX_MS:  # seuil de scripts/bdd/ECHELLE.md
		push_warning("sauvegarde.gd : écriture en %d ms (seuil %d ms)" % [duree, SAUVEGARDE_MAX_MS])
	return true


## Relit la sauvegarde et applique son contenu à [param joueur].
## Renvoie un dictionnaire :
##   - "existe"   : un fichier de sauvegarde a été trouvé sur le disque
##   - "reussite" : la lecture a réussi et joueur a été mis à jour
##   - "raison"   : "" si reussite, sinon une courte explication (ex.
##     "aucune_sauvegarde", "aucune_partie" (perdue, seul le compte reste),
##     "json_invalide", "version_incompatible"...)
##   - "position" : Vector3 du joueur (Vector3.ZERO si pas de réussite,
##     Vector3.INF si elle est abîmée)
##   - "mort"     : la partie avait été enregistrée à 0 PV
## Un fichier refusé est mis de côté. Ne plante JAMAIS, quel que soit son état.
func charger(joueur: Joueur) -> Dictionary:
	var resultat := {
		"existe": false,
		"reussite": false,
		"raison": "",
		"position": Vector3.ZERO,
		"mort": false,
	}

	if not FileAccess.file_exists(chemin):
		resultat["raison"] = "aucune_sauvegarde"
		return resultat

	resultat["existe"] = true

	var fichier := FileAccess.open(chemin, FileAccess.READ)
	if fichier == null:
		return _refuser(resultat, "fichier_illisible")

	var texte := fichier.get_as_text()
	fichier.close()

	var analyseur := JSON.new()  # sans erreur moteur sur un fichier abîmé
	var contenu = analyseur.data if analyseur.parse(texte) == OK else null
	if typeof(contenu) != TYPE_DICTIONARY:
		return _refuser(resultat, "json_invalide")

	var donnees: Dictionary = contenu

	var version_brute = donnees.get("version")
	var version := int(version_brute) if typeof(version_brute) == TYPE_FLOAT else -1
	if version < VERSION_MINIMALE or version > VERSION_SAUVEGARDE:
		return _refuser(resultat, "version_incompatible")

	# Avant la partie : le coffre se relit même si elle est perdue ou abîmée.
	var abimes: Array = []
	if not _lire_compte(donnees.get("compte", {})):
		abimes.append("compte")
	if version >= 5 and donnees.has("compte") and not donnees.has("partie"):
		resultat["existe"] = false
		resultat["raison"] = "aucune_partie"
		_garder_une_copie(abimes)
		return resultat

	var partie = donnees.get("partie") if version >= 5 else donnees
	if typeof(partie) != TYPE_DICTIONARY or typeof(partie.get("joueur")) != TYPE_DICTIONARY:
		return _refuser(resultat, "structure_invalide")

	var position_brute = partie.get("position", {})
	if typeof(position_brute) != TYPE_DICTIONARY:
		position_brute = {"x": null}
	var position := Vector3.ZERO
	for axe in 3:
		var valeur = position_brute.get(["x", "y", "z"][axe], 0.0)
		if typeof(valeur) == TYPE_FLOAT:
			position[axe] = valeur
		else:
			abimes.append("position")
			position = Vector3.INF
			break
	resultat["position"] = position

	var lu: Dictionary = _filtrer(partie["joueur"], FORME_JOUEUR, "joueur", abimes)
	joueur.charger_dictionnaire(_convertir(lu, version))
	_retirer_objets_inconnus(joueur)
	if typeof(partie.get("places_sac")) == TYPE_ARRAY:  # absent d'une ancienne sauvegarde
		joueur.inventaire.ranger_comme(partie["places_sac"])
	au_sol = _lire_au_sol(partie.get("au_sol", []), abimes)
	_garder_une_copie(abimes)

	if not joueur.personnage.est_vivant():
		joueur.personnage.restaurer_tout()
		resultat["mort"] = true

	resultat["reussite"] = true
	return resultat


# Un objet abîmé est ignoré et noté dans [param abimes].
func _lire_au_sol(lu, abimes: Array) -> Array:
	var bons: Array = (lu if lu is Array else []).filter(_est_au_sol)
	if not lu is Array or bons.size() < lu.size():
		abimes.append("au_sol")
	return bons.map(func(fiche: Dictionary) -> Dictionary:
		return {"cle": fiche["cle"], "quantite": int(fiche["quantite"]), "position": fiche["position"]})


func _est_au_sol(fiche) -> bool:
	if not fiche is Dictionary or not fiche.get("cle") is String or fiche["cle"] == "" \
			or not fiche.get("quantite") is float or fiche["quantite"] < 1.0 or fiche["quantite"] > 1 << 30 \
			or not fiche.get("position") is Array or fiche["position"].size() != 3:
		return false
	return fiche["position"].all(func(v) -> bool: return v is float and absf(v) < 10000.0)


# Des valeurs abîmées ont été ignorées : le fichier d'origine est gardé.
func _garder_une_copie(abimes: Array) -> void:
	if abimes.is_empty():
		return
	var copie := _nom_de_cote()
	DirAccess.copy_absolute(chemin, copie)
	push_warning("sauvegarde.gd : valeurs abîmées ignorées (%s). Fichier d'origine copié dans %s." % [", ".join(abimes), copie])


## Met le fichier refusé de côté, pour que la prochaine écriture ne l'écrase pas.
func _refuser(resultat: Dictionary, raison: String) -> Dictionary:
	resultat["raison"] = raison
	var mis_de_cote := _nom_de_cote()
	if DirAccess.rename_absolute(chemin, mis_de_cote) == OK:
		# Le secours aussi : les prochaines écritures le remplaceraient.
		if FileAccess.file_exists(chemin + SUFFIXE_SECOURS):
			DirAccess.copy_absolute(chemin + SUFFIXE_SECOURS, mis_de_cote + SUFFIXE_SECOURS)
		push_warning("sauvegarde.gd : sauvegarde refusée (%s), mise de côté dans %s" % [raison, mis_de_cote])
	return resultat


func _nom_de_cote() -> String:
	var base := "%s.abime-%d" % [chemin, int(Time.get_unix_time_from_system())]
	var nom := base
	var n := 1
	while FileAccess.file_exists(nom):
		n += 1
		nom = "%s-%d" % [base, n]
	return nom


## Copie de [param valeur] réduite à ce qui a le type attendu par [param forme] :
## les lecteurs (int(), String()...) s'arrêtent net sur un autre type. Ce qui est
## écarté est noté dans [param abimes] et prendra la valeur d'une partie neuve.
func _filtrer(valeur, forme, chemin_champ: String, abimes: Array):
	if typeof(forme) == TYPE_DICTIONARY:
		if typeof(valeur) != TYPE_DICTIONARY:
			abimes.append(chemin_champ)
			return null
		var propre := {}
		for cle in valeur:
			var attendu = forme.get(cle, forme.get("*"))
			if attendu == null:
				propre[cle] = valeur[cle]  # champ d'un autre système : gardé
				continue
			var lu = _filtrer(valeur[cle], attendu, "%s.%s" % [chemin_champ, cle], abimes)
			if lu != null:
				propre[cle] = lu
		return propre
	if typeof(forme) == TYPE_ARRAY:  # liste de textes, les cases gardent leur place
		if typeof(valeur) == TYPE_DICTIONARY:  # capacités d'avant la version 4
			return valeur
		if typeof(valeur) != TYPE_ARRAY:
			abimes.append(chemin_champ)
			return null
		var liste: Array = []
		for element in valeur:
			if typeof(element) != TYPE_STRING:
				abimes.append(chemin_champ)
			liste.append(element if typeof(element) == TYPE_STRING else "")
		return liste
	if typeof(valeur) != forme:
		abimes.append(chemin_champ)
		return null
	return valeur


## Un objet retiré du catalogue ne reste ni dans le sac ni sur le joueur.
func _retirer_objets_inconnus(joueur: Joueur) -> void:
	# Une faute dans objets.json ne doit pas coûter les objets du joueur.
	if Catalogue.table_abimee("objets"):
		return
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
