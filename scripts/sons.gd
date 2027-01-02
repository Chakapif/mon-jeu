extends Node
## =============================================================================
## sons.gd — Autoload "Sons" : musique, bruitages et ambiance
## =============================================================================
## Quel fichier joue pour quel évènement : scripts/bdd/data/sons.json.
## Changer un son = changer une ligne de ce fichier. Une carte peut en changer pour elle
## seule, un par un : sons.json ou sons_*.json dans son dossier (ouvrir_la_carte).
##
## Les évènements du jeu sont écoutés par sons_jeu.gd (enfant de ce nœud), à
## partir des signaux existants. Un autre script peut aussi demander un son :
##
##     get_node("/root/Sons").jouer("quete_acceptee")
##     get_node("/root/Sons").jouer("foudre", cible.global_position)
##
## (par son chemin : écrit "Sons.", le contrôle de syntaxe de
## outils/verifier.sh échouerait, il ne connaît pas les autoloads).
##
## Un fichier absent ou un évènement inconnu ne fait rien d'autre qu'un
## avertissement, écrit une seule fois.
##
## Les sons provisoires (scripts/bdd/data/sons_provisoires.json) s'ajoutent à la
## table là où le système « sons_provisoires » est allumé, et s'en vont ailleurs.
## Un provisoire marqué « remplace » prend la place de l'évènement de sons.json du même
## nom, qui revient quand le système s'éteint ; les autres ne remplissent que les vides.

const SonsJeu := preload("res://scripts/sons_jeu.gd")
const SonsQuiJouent := preload("res://scripts/sons_qui_jouent.gd")

## Chaque son qui part (jouer, attacher) : ce qui l'écoute peut en dresser la liste.
signal joue(evenement: String)
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN_TABLE := "res://scripts/bdd/data/sons.json"
const CHEMIN_PROVISOIRES := "res://scripts/bdd/data/sons_provisoires.json"
const SYSTEME_PROVISOIRES := "sons_provisoires"
## nom dans reglages.cfg -> bus
const BUS := {
	"general": "Master",
	"musique": "Musique",
	"bruitages": "Bruitages",
	"ambiance": "Ambiance",
	"voix": "Voix",
}
## Lecteurs réutilisés : leur nombre ne change jamais.
const NB_LECTEURS := 12
const AVERTISSEMENTS := &"Avertissements"  # le bus de donner_une_voix()
const BOUCLES := ["musique_exploration", "musique_combat", "ambiance_foret", "ambiance_eau"]
const SILENCE_DB := -60.0
## Écart de volume (dB) en dessous duquel on ne réécrit rien.
const PAS_AUDIBLE_DB := 0.25

var chemin_reglages := "user://reglages.cfg"
var evenements := {}
var reglages := {}

var muet := false
var _volumes_choisis := {}  # seuls ceux-là sont écrits dans reglages.cfg

var _provisoires := {}         # les évènements de sons_provisoires.json
var _provisoires_poses := false
var _remplaces := {}           # évènement -> sa fiche de sons.json, mise de côté par un provisoire « remplace »
var _demandes := {}            # chemins en cours de lecture, sur un autre fil

var _de_la_carte := PackedStringArray()  # les fichiers de la carte ouverte lus dans la table
var _flux := {}      # chemin -> AudioStream (null = introuvable)
var _avertis := {}
var _dernier := {}   # évènement -> instant du dernier départ (ms)

var _lecteurs: Array[AudioStreamPlayer] = []
var _qui_boucles := {}         # boucle -> le script et la ligne qui l'ont fait entendre
var _lecteurs_3d: Array[AudioStreamPlayer3D] = []
var _tour := 0
var _tour_3d := 0
var _image := -1       # image de jeu en cours, et sons situés déjà demandés dedans
var _dans_l_image := 0

## Lecteurs en boucle : évènement -> AudioStreamPlayer, et volume voulu (0 à 1).
var _boucles := {}
var _cibles := {}
var _gains := {}

## Le relevé des sons, au journal de partie : les plus joués de la minute, et où. Un son qui se
## répète sans fin s'y voit tout de suite.
const RELEVE_S := 60.0
const RELEVE_SONS := 5
const RELEVE_CASE_M := 5.0       # deux sons à moins de ça comptent au même endroit
const ATTACHES := &"sons_attaches"
var _joues := {}                 # « évènement en (x, z) » -> combien de fois
var _releve_dans := RELEVE_S

var _sans_fenetre := DisplayServer.get_name() == "headless"


func _ready() -> void:
	_creer_les_bus()
	for i in NB_LECTEURS:
		var lecteur := AudioStreamPlayer.new()
		add_child(lecteur)
		_lecteurs.append(lecteur)
		var lecteur_3d := AudioStreamPlayer3D.new()
		add_child(lecteur_3d)
		_lecteurs_3d.append(lecteur_3d)
	charger_table(_lire_table())
	charger_reglages()
	var jeu := SonsJeu.new()
	jeu.name = "Jeu"
	add_child(jeu)
	# Tout lecteur de l'arbre, même hors d'ici : « Quel est ce bruit ? », et ce qui dure au journal.
	var qui_joue := SonsQuiJouent.new()
	qui_joue.name = "QuiJoue"
	add_child(qui_joue)


# A la fermeture, un son arrêté reste tenu par le serveur audio tant que le
# fil audio n'a pas mixé une fois de plus ; sinon le moteur signale « resources
# still in use at exit » (#144). On arrête tout, puis on attend ce mixage.
func _exit_tree() -> void:
	var lecteurs: Array = _boucles.values() + _lecteurs + _lecteurs_3d
	var sonnait := false
	for lecteur in lecteurs:
		sonnait = sonnait or lecteur.stream != null
		lecteur.stop()
		lecteur.stream = null
	if not sonnait:
		return
	var arret := Time.get_ticks_usec()
	# Attend qu'un mixage ait commencé après l'arrêt (0,5 s au plus)…
	while AudioServer.get_time_since_last_mix() * 1e6 > Time.get_ticks_usec() - arret \
			and Time.get_ticks_usec() - arret < 500000:
		OS.delay_msec(2)
	# … puis qu'il soit fini.
	AudioServer.lock()
	AudioServer.unlock()


func _creer_les_bus() -> void:
	for nom in ["Musique", "Bruitages", "Ambiance", "Voix"]:
		if AudioServer.get_bus_index(nom) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, nom)
		AudioServer.set_bus_send(index, "Master")


func _lire_table() -> Dictionary:
	var donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_TABLE))
	if typeof(donnees) != TYPE_DICTIONARY:
		push_warning("sons.gd : table illisible : %s" % CHEMIN_TABLE)
		return {}
	var provisoires = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_PROVISOIRES))
	if typeof(provisoires) == TYPE_DICTIONARY:
		donnees["provisoires"] = provisoires.get("evenements", {})
	else:
		push_warning("sons.gd : table illisible : %s" % CHEMIN_PROVISOIRES)
	for fichier in _de_la_carte:
		var change = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_TABLE.get_base_dir().path_join(fichier)))
		if typeof(change) != TYPE_DICTIONARY:
			push_warning("sons.gd : table illisible : %s" % fichier)
			continue
		for partie in ["reglages", "evenements"]:
			donnees[partie].merge(change.get(partie, {}), true)
	return donnees


## La carte vient de changer (main.gd) : ses sons à elle remplacent les communs. Une carte
## qui n'en change aucun garde la table telle quelle, et sa musique ne s'arrête pas.
func ouvrir_la_carte() -> void:
	var fichiers := Catalogue.fichiers_de_la_carte(CHEMIN_TABLE)
	if fichiers == _de_la_carte:
		return
	_de_la_carte = fichiers
	charger_table(_lire_table())


## Remplace la table des sons (les tests s'en servent).
func charger_table(table: Dictionary) -> void:
	for lecteur in _boucles.values():
		lecteur.free()
	_boucles.clear()
	_cibles.clear()
	_gains.clear()
	_avertis.clear()
	_dernier.clear()
	evenements = table.get("evenements", {})
	_provisoires = table.get("provisoires", {})
	_provisoires_poses = false
	_remplaces.clear()
	reglages = table.get("reglages", {})
	# Créés tout de suite : le nombre de nœuds ne change pas en cours de jeu.
	for evenement in BOUCLES:
		if evenements.has(evenement):
			_creer_boucle(evenement)


# --- Sons provisoires --------------------------------------------------------

# La carte ouverte peut changer, et F1 aussi : on regarde à chaque image. Un évènement de
# sons.json n'est remplacé que si le provisoire le demande (« remplace ») ; il revient quand
# le système s'éteint. Les autres ne font que remplir des emplacements vides.
func _suivre_les_provisoires() -> void:
	if _provisoires.is_empty():
		return
	var voulus := Catalogue.systeme_actif(SYSTEME_PROVISOIRES)
	if voulus == _provisoires_poses:
		return
	_provisoires_poses = voulus
	if not voulus:
		Commandes.oublier("son")
		for evenement in _provisoires:
			if is_same(evenements.get(evenement), _provisoires[evenement]):
				evenements.erase(evenement)
				if _remplaces.has(evenement):
					evenements[evenement] = _remplaces[evenement]
					_remplaces.erase(evenement)
					_oublier_la_boucle(evenement)
					continue  # sa boucle à elle revient avec sa fiche
				# Une boucle provisoire (la pluie du siège) s'en va avec sa fiche.
				_cibles.erase(evenement)
				_gains.erase(evenement)
				if _boucles.has(evenement):
					_boucles[evenement].queue_free()
					_boucles.erase(evenement)
		return
	for evenement in _provisoires:
		if evenements.has(evenement):
			if not _provisoires[evenement].get("remplace", false) or is_same(evenements[evenement], _provisoires[evenement]):
				continue
			_remplaces[evenement] = evenements[evenement]
			_oublier_la_boucle(evenement)  # la musique d'avant laisse place à la provisoire
		evenements[evenement] = _provisoires[evenement]
		for chemin in _provisoires[evenement].get("fichiers", []):
			_demander(chemin)
	Commandes.ajouter("son", "écouter un son provisoire, ici, sans rien lancer : /son cloche_du_chateau (sans nom : la liste)", _commande_son)
	get_node("/root/Debug").noter("sons", "sons provisoires posés : %d évènements, dont %d à la place des anciens (%s)" % [
		_provisoires.size(), _remplaces.size(), ", ".join(PackedStringArray(_remplaces.keys()))])


## /son <nom> : pour les lignes « À tester », un son provisoire joué tel quel, non situé.
func _commande_son(arguments: PackedStringArray) -> String:
	var nom := arguments[0] if not arguments.is_empty() else ""
	if "/" in nom:
		return _ecouter_la_voix(nom)
	if not _provisoires.has(nom) or not evenements.has(nom):
		# La liste ne dit pas tout : ce que le jeu garde en surprise n'y est pas.
		var montres := _provisoires.keys().filter(func(n: String) -> bool: return not n.begins_with("soldat_"))
		return "Sons provisoires : " + ", ".join(PackedStringArray(montres))
	_dernier.erase(nom)   # un second clic s'entend aussi
	var lecteur := jouer(nom)   # sans position : entendu tel quel, où qu'on soit
	if lecteur == null:
		return "Fichier introuvable pour « %s »" % nom
	get_node("/root/Debug").noter("sons", "son provisoire écouté : %s" % nom)
	return "« %s » (son provisoire) : %s" % [nom, lecteur.stream.resource_path.get_file()]


const DOSSIER_VOIX := "res://assets/voix/boss_final/"
var _voix_ecoutee: AudioStreamPlayer


## /son air/chute : les trois indices d'une voix d'esprit, l'un après l'autre, sur le bus Voix.
func _ecouter_la_voix(nom: String) -> String:
	var chemins := []
	for i in range(1, 4):
		if ResourceLoader.exists("%s%s_%d.ogg" % [DOSSIER_VOIX, nom, i]):
			chemins.append("%s%s_%d.ogg" % [DOSSIER_VOIX, nom, i])
	if chemins.is_empty():
		return "Aucune voix pour « %s » (esprit/erreur, comme air/chute)" % nom
	if _voix_ecoutee == null:
		_voix_ecoutee = AudioStreamPlayer.new()
		_voix_ecoutee.bus = &"Voix"
		add_child(_voix_ecoutee)
	_dire_a_la_suite(chemins)
	get_node("/root/Debug").noter("sons", "son provisoire écouté : %s" % nom)
	return "« %s » : %d phrases (voix de synthèse, provisoire)" % [nom, chemins.size()]


func _dire_a_la_suite(chemins: Array) -> void:
	for chemin: String in chemins:
		_voix_ecoutee.stream = load(chemin)
		_voix_ecoutee.play()
		await _voix_ecoutee.finished
		await get_tree().create_timer(0.6).timeout


# Lu sur un autre fil, avant qu'on en ait besoin : aucun arrêt d'image au premier coup.
func _demander(chemin: String) -> void:
	if not _flux.has(chemin) and not _demandes.has(chemin) and ResourceLoader.exists(chemin) \
			and ResourceLoader.load_threaded_request(chemin) == OK:
		_demandes[chemin] = true


func _ranger_les_demandes() -> void:
	for chemin in _demandes.keys():
		if ResourceLoader.load_threaded_get_status(chemin) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			obtenir_flux(chemin)


# --- Réglages gardés d'une partie à l'autre ----------------------------------

func charger_reglages() -> void:
	var fichier := ConfigFile.new()
	fichier.load(chemin_reglages)  # absent au premier lancement
	muet = bool(fichier.get_value("son", "muet", false))
	_volumes_choisis.clear()
	for nom in BUS:
		if fichier.has_section_key("son", "volume_" + nom):
			_volumes_choisis[nom] = float(fichier.get_value("son", "volume_" + nom))
		_appliquer_volume(nom)
	AudioServer.set_bus_mute(0, muet)


func _sauver_reglages() -> void:
	var fichier := ConfigFile.new()
	fichier.load(chemin_reglages)  # garde les autres sections
	fichier.set_value("son", "muet", muet)
	for nom in _volumes_choisis:
		fichier.set_value("son", "volume_" + nom, _volumes_choisis[nom])
	var erreur := fichier.save(chemin_reglages)
	if erreur != OK:
		push_warning("sons.gd : réglages non enregistrés (erreur %d)" % erreur)


## [param volume] de 0 (silence) à 1 ; [param nom] : une clé de BUS. Sans [param garder], rien
## n'est écrit : pour une réglette qu'on fait glisser, garder_les_volumes() à la fin.
func definir_volume(nom: String, volume: float, garder := true) -> void:
	if not BUS.has(nom):
		return
	_volumes_choisis[nom] = clampf(volume, 0.0, 1.0)
	_appliquer_volume(nom)
	if garder:
		_sauver_reglages()


func garder_les_volumes() -> void:
	_sauver_reglages()


func obtenir_volume(nom: String) -> float:
	return _volumes_choisis.get(nom, reglages.get("volumes", {}).get(nom, 1.0))


func _appliquer_volume(nom: String) -> void:
	AudioServer.set_bus_volume_db(
		AudioServer.get_bus_index(BUS[nom]), _decibels(obtenir_volume(nom)))
	var avertissements := AudioServer.get_bus_index(AVERTISSEMENTS)
	if nom == "bruitages" and avertissements >= 0:
		AudioServer.set_bus_volume_db(avertissements, _decibels(obtenir_volume(nom)))


func basculer_muet() -> void:
	muet = not muet
	AudioServer.set_bus_mute(0, muet)
	_sauver_reglages()


func _input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("couper_son"):  # sans les répétitions
		basculer_muet()
		get_viewport().set_input_as_handled()


# --- Bruitages ---------------------------------------------------------------

## Joue un des sons de [param evenement]. Avec une [param position] (Vector3)
## et une "portee" dans la table, le son est situé dans l'espace. Renvoie le
## lecteur utilisé, ou null si rien n'a été joué.
func jouer(evenement: String, position = null) -> Node:
	var fiche := _fiche(evenement)
	var flux := _choisir_flux(evenement, fiche)
	if flux == null:
		return null
	var situe: bool = position != null and fiche.has("portee")
	if situe and _trop_dans_cette_image():
		return null
	if not situe:
		# Le même son demandé deux fois au même instant ne part qu'une fois.
		var maintenant := Time.get_ticks_msec()
		var repos := int(fiche.get("anti_doublon_ms", reglages.get("anti_doublon_ms", 0)))
		if maintenant - _dernier.get(evenement, -100000) < repos:
			return null
		_dernier[evenement] = maintenant

	var lecteur: Node
	if situe:
		lecteur = _libre(_lecteurs_3d, _tour_3d)
		_tour_3d = (_tour_3d + 1) % NB_LECTEURS
		lecteur.max_distance = float(fiche["portee"])
		lecteur.unit_size = float(fiche["portee"]) / 4.0
		lecteur.position = position
	else:
		lecteur = _libre(_lecteurs, _tour)
		_tour = (_tour + 1) % NB_LECTEURS
	var hauteur := float(fiche.get("hauteur", 0.0))
	lecteur.stream = flux
	lecteur.set_meta("evenement", evenement)  # pour « Quel est ce bruit ? » (sons_qui_jouent.gd)
	lecteur.bus = fiche.get("bus", "Bruitages")
	lecteur.volume_db = float(fiche.get("volume_db", 0.0))
	lecteur.pitch_scale = float(fiche.get("ton", 1.0)) * (1.0 + randf_range(-hauteur, hauteur))
	lecteur.play()
	_compter(evenement, position if situe else null)
	_compter_la_seconde(evenement)
	joue.emit(evenement)
	if fiche.get("provisoire", false):
		var ou := " en (%.1f, %.1f, %.1f)" % [position.x, position.y, position.z] if situe else ""
		get_node("/root/Debug").noter("sons", "son provisoire : %s%s, %s, %.1f dB" % [
			evenement, ou, flux.resource_path.get_file(), lecteur.volume_db])
	return lecteur


## Joue [param evenement] s'il est dans la table (un son provisoire, là où ils sont posés),
## sinon [param repli] ; sans l'un ni l'autre, rien, et une ligne au journal la première fois.
func jouer_ou(evenement: String, repli: String, position = null) -> Node:
	if evenements.has(evenement):
		return jouer(evenement, position)
	if repli != "":
		return jouer(repli, position)
	if not _avertis.has(evenement):
		_avertis[evenement] = true
		get_node("/root/Debug").noter("sons", "%s : pas de son ici (sons provisoires éteints), rien n'est joué" % evenement)
	return null


# Trente coups portés ensemble demandent 90 sons, et chacun coûte une demi-milliseconde :
# au-delà de « sons_par_image », les suivants se tairaient l'un l'autre. 0 : aucune limite.
func _trop_dans_cette_image() -> bool:
	var plafond := int(Catalogue.reglage("sons_par_image"))
	if plafond <= 0:
		return false
	if _image != Engine.get_physics_frames():
		_image = Engine.get_physics_frames()
		_dans_l_image = 0
	_dans_l_image += 1
	return _dans_l_image > plafond


## Fait suivre à [param noeud] un son situé, en boucle, qui disparaît avec lui.
func attacher(evenement: String, noeud: Node3D) -> AudioStreamPlayer3D:
	var lecteur := _lecteur_a_part(evenement)
	if lecteur == null:
		return null
	lecteur.stream = _en_boucle(lecteur.stream)
	lecteur.set_meta("evenement", evenement)
	lecteur.add_to_group(ATTACHES)
	noeud.add_child(lecteur)
	lecteur.play()
	var qui := _qui_demande()
	lecteur.set_meta("qui", "%s, accroché à %s" % [qui, noeud.name])
	var debut := Time.get_ticks_msec()
	var debug := get_node("/root/Debug")
	var sur := str(noeud.name)
	debug.noter("sons", "boucle %s : commence, sur %s (%s)" % [evenement, sur, qui])
	joue.emit(evenement)
	lecteur.tree_exiting.connect(func() -> void:
		if is_instance_valid(debug):
			debug.noter("sons", "boucle %s : finie, sur %s, après %.1f s (%s)" % [
				evenement, sur, (Time.get_ticks_msec() - debut) / 1000.0, qui]))
	return lecteur


## Donne à [param noeud] une voix à lui, qui attend play() et disparaît avec lui. Les autres
## sons ne la coupent jamais, et « sons_par_image » ne la compte pas : pour un avertissement.
## Elle passe au-dessus d'eux : un limiteur la pousse sans saturer, et les bruitages baissent
## tant qu'elle sonne.
func donner_une_voix(evenement: String, noeud: Node) -> AudioStreamPlayer3D:
	var lecteur := _lecteur_a_part(evenement)
	if lecteur == null:
		return null
	var hauteur := float(evenements[evenement].get("hauteur", 0.0))
	lecteur.pitch_scale *= 1.0 + randf_range(-hauteur, hauteur)
	lecteur.bus = _bus_des_avertissements()
	noeud.add_child(lecteur)
	return lecteur


# Créé par la première voix : sans elle, les bus restent comme avant. Chiffres : sons.json.
func _bus_des_avertissements() -> StringName:
	if AudioServer.get_bus_index(AVERTISSEMENTS) >= 0:
		return AVERTISSEMENTS
	var fiche: Dictionary = reglages.get("avertissements", {})
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, AVERTISSEMENTS)
	AudioServer.set_bus_send(bus, "Master")
	var limiteur := AudioEffectHardLimiter.new()
	limiteur.pre_gain_db = float(fiche.get("pousse_db", 0.0))
	limiteur.ceiling_db = float(fiche.get("plafond_db", -1.0))
	AudioServer.add_bus_effect(bus, limiteur)
	var baisse := AudioEffectCompressor.new()
	baisse.sidechain = AVERTISSEMENTS
	baisse.threshold = float(fiche.get("baisse_des_db", 0.0))
	baisse.ratio = float(fiche.get("baisse_taux", 1.0))
	baisse.release_ms = float(fiche.get("retour_ms", 250.0))
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Bruitages"), baisse)
	_appliquer_volume("bruitages")
	return AVERTISSEMENTS


# « max_db » : jamais plus fort, même tout près. Celui de Godot sinon, 3.
func _lecteur_a_part(evenement: String) -> AudioStreamPlayer3D:
	var fiche := _fiche(evenement)
	var flux := _choisir_flux(evenement, fiche)
	if flux == null:
		return null
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = flux
	lecteur.bus = fiche.get("bus", "Bruitages")
	lecteur.volume_db = float(fiche.get("volume_db", 0.0))
	lecteur.max_db = float(fiche.get("max_db", 3.0))
	lecteur.pitch_scale = float(fiche.get("ton", 1.0))
	lecteur.max_distance = float(fiche.get("portee", 30.0))
	lecteur.unit_size = lecteur.max_distance / 4.0
	return lecteur


func _en_boucle(flux: AudioStream) -> AudioStream:
	var copie: AudioStream = flux.duplicate()
	if copie.resource_name == "":
		copie.resource_name = flux.resource_path  # la copie perd son chemin
	if copie is AudioStreamWAV:
		copie.loop_mode = AudioStreamWAV.LOOP_FORWARD
		copie.loop_end = int(copie.get_length() * copie.mix_rate)
	else:
		copie.loop = true  # ogg et mp3
	return copie


# Le premier lecteur libre ; s'ils sont tous pris, le plus ancien.
func _libre(lecteurs: Array, depart: int) -> Node:
	for i in NB_LECTEURS:
		var lecteur: Node = lecteurs[(depart + i) % NB_LECTEURS]
		if not lecteur.playing:
			return lecteur
	return lecteurs[depart]


func _fiche(evenement: String) -> Dictionary:
	if not evenements.has(evenement):
		_avertir(evenement, "évènement sans son : '%s'" % evenement)
		return {}
	return evenements[evenement]


func _choisir_flux(evenement: String, fiche: Dictionary) -> AudioStream:
	var disponibles: Array[AudioStream] = []
	for chemin in fiche.get("fichiers", []):
		var flux := obtenir_flux(chemin)
		if flux != null:
			disponibles.append(flux)
	if disponibles.is_empty():
		if not fiche.is_empty():
			_avertir(evenement, "aucun fichier disponible pour '%s'" % evenement)
		return null
	return disponibles.pick_random()


func obtenir_flux(chemin: String) -> AudioStream:
	if not _flux.has(chemin):
		var flux: AudioStream = null
		if _demandes.erase(chemin):
			flux = ResourceLoader.load_threaded_get(chemin) as AudioStream
		elif ResourceLoader.exists(chemin):
			flux = load(chemin) as AudioStream
		if flux == null:
			_avertir(chemin, "fichier absent ou illisible : %s" % chemin)
		_flux[chemin] = flux
	return _flux[chemin]


## Met un son en mémoire sous [param chemin] (sons factices des tests).
func enregistrer_flux(chemin: String, flux: AudioStream) -> void:
	_flux[chemin] = flux


func _avertir(cle: String, message: String) -> void:
	if not _avertis.has(cle):
		_avertis[cle] = true
		push_warning("sons.gd : " + message)


# --- Le relevé ----------------------------------------------------------------

# --- Au journal : qui joue quoi -----------------------------------------------
# Chaque seconde où quelque chose a sonné, une ligne : « auto_attaque ×3 (coup_automatique.gd:131) ».
# Un son court relancé sans arrêt s'y voit, même quand rien d'autre ne l'écrit.

const SECONDE_S := 1.0
var _cette_seconde := {}   # évènement -> {"fois": n, "par": {source: true}}
var _seconde_dans := SECONDE_S


func _compter_la_seconde(evenement: String) -> void:
	var fiche: Dictionary = _cette_seconde.get_or_add(evenement, {"fois": 0, "par": {}})
	fiche["fois"] += 1
	if fiche["fois"] <= 3:   # qui le demande : les trois premiers suffisent, la pile coûte
		fiche["par"][_qui_demande()] = true


func _ecrire_la_seconde(delta: float) -> void:
	_seconde_dans -= delta
	if _seconde_dans > 0.0:
		return
	_seconde_dans = SECONDE_S
	if _cette_seconde.is_empty():
		return
	var morceaux: PackedStringArray = []
	for evenement: String in _cette_seconde:
		morceaux.append("%s ×%d (%s)" % [evenement, _cette_seconde[evenement]["fois"],
			", ".join(PackedStringArray(_cette_seconde[evenement]["par"].keys()))])
	_cette_seconde.clear()
	get_node("/root/Debug").noter("sons", "joués en 1 s : " + ", ".join(morceaux))


# Le script et la ligne qui ont demandé le son, hors de sons.gd (« ? » dans un jeu exporté).
func _qui_demande() -> String:
	for appel: Dictionary in get_stack():
		var fichier := str(appel.get("source", "")).get_file()
		if fichier != "" and fichier != "sons.gd":
			return "%s:%d" % [fichier, int(appel.get("line", 0))]
	return "?"


func _compter(evenement: String, position: Variant) -> void:
	var ou := ""
	if position != null:
		var ici: Vector3 = (position as Vector3).snappedf(RELEVE_CASE_M)
		ou = " en (%d, %d)" % [ici.x, ici.z]
	_joues[evenement + ou] = _joues.get(evenement + ou, 0) + 1


## Les sons les plus joués depuis le dernier relevé, puis ceux en boucle à portée d'oreille.
## "" si rien n'a sonné. Repart de zéro.
func relever() -> String:
	var noms := _joues.keys()
	noms.sort_custom(func(a: String, b: String) -> bool: return _joues[a] > _joues[b])
	var morceaux: PackedStringArray = []
	for nom: String in noms.slice(0, RELEVE_SONS):
		morceaux.append("%s, %d fois" % [nom, _joues[nom]])
	_joues.clear()
	var camera := get_viewport().get_camera_3d()
	var boucles: PackedStringArray = []
	for lecteur: AudioStreamPlayer3D in get_tree().get_nodes_in_group(ATTACHES):
		if boucles.size() < RELEVE_SONS and lecteur.playing and (camera == null
				or camera.global_position.distance_to(lecteur.global_position) < lecteur.max_distance):
			var ici := lecteur.global_position.snappedf(1.0)
			boucles.append("%s en (%d, %d)" % [lecteur.get_meta("evenement"), ici.x, ici.z])
	if not boucles.is_empty():
		morceaux.append("en boucle : " + ", ".join(boucles))
	return "" if morceaux.is_empty() else "en une minute : " + " ; ".join(morceaux)


# --- Sons qui reviennent ------------------------------------------------------
# La seule façon de faire revenir un son de lui-même, au même endroit (un crépitement,
# une alerte) : le temps y compte en vrai, pause comprise ; pendant une pause (chat,
# fenêtre, menu : l'arbre arrêté) ou si son lieu est arrêté (un autre monde visité), il
# se tait ; il s'arrête à la fin de sa durée, et quand son porteur quitte l'arbre.

var _revenants := {}   # numéro -> {evenement, porteur, tous_les_ms, fin_ms, prochain_ms, au_hasard, fois, debut_ms, qui, tu}
var _numero_revenant := 0
var _image_ms := 0     # la dernière image où ils ont été suivis : un trou, c'est une pause


## Fait revenir [param evenement] tous les [param tous_les_s] secondes, sur [param porteur],
## pendant [param pendant_s] secondes vraies (INF : jusqu'à cesser()). [param au_hasard] :
## la part d'écart sur l'intervalle. Le premier part tout de suite. Renvoie son numéro.
func repeter(evenement: String, porteur: Node3D, tous_les_s: float, pendant_s := INF, au_hasard := 0.0) -> int:
	_numero_revenant += 1
	var maintenant := Time.get_ticks_msec()
	_revenants[_numero_revenant] = {"evenement": evenement, "porteur": porteur, "tous_les_ms": maxi(roundi(tous_les_s * 1000.0), 50),
		"fin_ms": INF if is_inf(pendant_s) else maintenant + roundi(pendant_s * 1000.0), "prochain_ms": maintenant,
		"au_hasard": au_hasard, "fois": 0, "debut_ms": maintenant, "qui": _qui_demande(), "tu": false}
	get_node("/root/Debug").noter("sons", "revient : %s sur %s, toutes les %.1f s, %s (%s)" % [evenement, porteur.name,
		tous_les_s, "sans fin" if is_inf(pendant_s) else "pendant %.1f s vraies" % pendant_s, _revenants[_numero_revenant]["qui"]])
	_faire_revenir()
	return _numero_revenant


## Arrête le son [param numero] de repeter() (0 ou déjà fini : rien).
func cesser(numero: int, pourquoi := "arrêté") -> void:
	if _revenants.has(numero):
		_finir_le_revenant(numero, pourquoi)


## Les sons qui reviennent encore : [evenement, porteur].
func revenants() -> Array:
	return _revenants.values().map(func(r: Dictionary) -> Array: return [r["evenement"], r["porteur"]])


func _faire_revenir() -> void:
	if _revenants.is_empty():
		_image_ms = 0
		return
	var maintenant := Time.get_ticks_msec()
	var arret := get_tree().paused
	if _image_ms > 0 and maintenant - _image_ms > 300:
		get_node("/root/Debug").noter("sons", "%.1f s de pause : %s se sont tus, leur temps a compté" % [
			(maintenant - _image_ms) / 1000.0, ", ".join(PackedStringArray(_revenants.values().map(
				func(r: Dictionary) -> String: return r["evenement"])))])
	_image_ms = maintenant
	for numero: int in _revenants.keys():
		var r: Dictionary = _revenants[numero]
		var porteur = r["porteur"]
		if not is_instance_valid(porteur) or not porteur.is_inside_tree():
			_finir_le_revenant(numero, "son porteur est parti")
		elif maintenant >= r["fin_ms"]:
			_finir_le_revenant(numero, "fini")
		elif maintenant >= r["prochain_ms"]:
			var ecart := 1.0 + randf_range(-r["au_hasard"], r["au_hasard"])
			r["prochain_ms"] = maintenant + roundi(r["tous_les_ms"] * ecart)
			if arret or not porteur.can_process() or not porteur.is_visible_in_tree():
				if not r["tu"]:
					r["tu"] = true
					get_node("/root/Debug").noter("sons", "se tait : %s sur %s, %s" % [r["evenement"], porteur.name,
						"jeu en pause" if arret else "son lieu est arrêté ou caché"])
				continue
			r["tu"] = false
			r["fois"] += 1
			jouer(r["evenement"], porteur.global_position)


func _finir_le_revenant(numero: int, pourquoi: String) -> void:
	var r: Dictionary = _revenants[numero]
	_revenants.erase(numero)
	get_node("/root/Debug").noter("sons", "ne revient plus : %s, %s, après %.1f s vraies et %d fois (%s)" % [r["evenement"],
		pourquoi, (Time.get_ticks_msec() - r["debut_ms"]) / 1000.0, r["fois"], r["qui"]])


# --- Boucles (musique et ambiance) -------------------------------------------

## Amène la boucle [param evenement] vers le volume [param cible] (0 à 1), en
## fondu. Elle démarre quand elle devient audible et ne redémarre pas tant
## qu'elle joue.
func regler_boucle(evenement: String, cible: float) -> void:
	var avant: float = _cibles.get(evenement, 0.0)
	_cibles[evenement] = clampf(cible, 0.0, 1.0)
	# Au journal : une boucle qu'on fait entendre, ou taire, et qui le demande.
	if (avant > 0.0) != (_cibles[evenement] > 0.0):
		var qui := _qui_demande()
		if _cibles[evenement] > 0.0:
			_qui_boucles[evenement] = qui
		get_node("/root/Debug").noter("sons", "boucle %s : %s (%s)" % [evenement,
			"commence, vers %.2f" % _cibles[evenement] if _cibles[evenement] > 0.0 else "se tait", qui])


func lecteur_boucle(evenement: String) -> AudioStreamPlayer:
	return _boucles.get(evenement)


func _process(delta: float) -> void:
	_ecrire_la_seconde(delta)
	_faire_revenir()
	_suivre_les_provisoires()
	_ranger_les_demandes()
	_releve_dans -= delta
	if _releve_dans <= 0.0:
		_releve_dans = RELEVE_S
		var releve := relever()
		if releve != "":
			get_node("/root/Debug").noter("sons", releve)
	# Défaut de Godot 4.8 (AudioServer::_mix_step) : le fil audio copie les
	# réglages d'un son sans protection, et le fil principal les libère deux
	# images après leur remplacement. Attendre ici la fin du mixage en cours,
	# à chaque image, garantit qu'il n'en lit plus : sans cela, les tests
	# plantent parfois (signal 11). Sans fenêtre seulement : en jeu, les images
	# durent bien plus longtemps. À retirer quand le moteur sera corrigé.
	if _sans_fenetre:
		AudioServer.lock()
		AudioServer.unlock()
	var fondu := maxf(float(reglages.get("fondu", 1.5)), 0.01)
	for evenement in _cibles:
		var cible: float = _cibles[evenement]
		var gain: float = move_toward(_gains.get(evenement, 0.0), cible, delta / fondu)
		_gains[evenement] = gain
		var lecteur: AudioStreamPlayer = _boucles.get(evenement)
		if lecteur == null:
			if cible <= 0.0:
				continue
			lecteur = _creer_boucle(evenement)
			if lecteur == null:
				continue
		if lecteur.has_meta(SonsQuiJouent.COUPE):
			continue  # coupée au bouton « Quel est ce bruit ? » : elle attend qu'on la remette
		var fiche: Dictionary = evenements[evenement]
		# Chaque écriture remplace ces réglages : seulement si cela s'entend.
		var volume := float(fiche.get("volume_db", 0.0)) + _decibels(gain)
		if absf(lecteur.volume_db - volume) >= PAS_AUDIBLE_DB \
				or (gain == cible and not is_equal_approx(lecteur.volume_db, volume)):
			lecteur.volume_db = volume
		if gain > 0.0 and not lecteur.playing:
			if fiche.get("morceaux", false):
				_morceau_suivant(evenement, lecteur, fiche)
			else:
				lecteur.play()
		elif gain <= 0.0 and cible <= 0.0 and lecteur.playing and not fiche.get("continue", false):
			lecteur.stop()


# Une musique « en morceaux » ne tourne pas sans fin : un morceau, une à trois minutes de
# silence (« musique_silence_s » de sons.json, l'ambiance seule), puis un autre morceau.
var _reprises := {}   # musique en morceaux -> l'heure (ms, en vrai) où elle reprend ; 0 : pas de silence en cours

func _morceau_suivant(evenement: String, lecteur: AudioStreamPlayer, fiche: Dictionary) -> void:
	var maintenant := Time.get_ticks_msec()
	var reprise: int = _reprises.get(evenement, 0)
	if reprise == 0 and lecteur.has_meta("a_joue"):
		var bornes: Array = reglages.get("musique_silence_s", [60.0, 180.0])
		var silence := randf_range(float(bornes[0]), float(bornes[-1]))
		_reprises[evenement] = maintenant + roundi(silence * 1000.0)
		get_node("/root/Debug").noter("sons", "musique %s : se tait %.0f s, l'ambiance seule" % [evenement, silence])
		return
	if maintenant < reprise:
		return
	_reprises.erase(evenement)
	# Un autre morceau que le dernier, s'il y en a plusieurs.
	var avant := lecteur.stream.resource_path if lecteur.stream != null else ""
	var chemins: Array = fiche.get("fichiers", []).filter(func(c: String) -> bool: return c != avant)
	var flux := obtenir_flux(chemins.pick_random() if not chemins.is_empty() else avant)
	if flux == null:
		return
	lecteur.stream = flux
	lecteur.set_meta("a_joue", true)
	lecteur.play()
	get_node("/root/Debug").noter("sons", "musique %s : un morceau, %s, %.0f s" % [evenement, flux.resource_path.get_file(), flux.get_length()])


# Le lecteur d'une boucle dont la fiche change : il sera refait, au même volume.
func _oublier_la_boucle(evenement: String) -> void:
	if _boucles.has(evenement):
		_boucles[evenement].queue_free()
		_boucles.erase(evenement)
	_reprises.erase(evenement)


func _creer_boucle(evenement: String) -> AudioStreamPlayer:
	var fiche := _fiche(evenement)
	var flux := _choisir_flux(evenement, fiche)
	if flux == null:
		return null
	var lecteur := AudioStreamPlayer.new()
	# En morceaux : _morceau_suivant() choisit et lance chacun, sans boucle.
	lecteur.stream = null if fiche.get("morceaux", false) else _en_boucle(flux)
	lecteur.bus = fiche.get("bus", "Ambiance")
	lecteur.set_meta("evenement", evenement)
	lecteur.set_meta("qui", "sons.gd, boucle demandée par %s" % _qui_boucles.get(evenement, "?"))
	add_child(lecteur)
	_boucles[evenement] = lecteur
	return lecteur


func _decibels(volume: float) -> float:
	return maxf(linear_to_db(volume), SILENCE_DB) if volume > 0.0 else SILENCE_DB
