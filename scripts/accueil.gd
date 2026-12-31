extends Control
## =============================================================================
## accueil.gd — Écran de démarrage : choisir la carte
## =============================================================================
## Scène de démarrage du projet (scenes/accueil.tscn). Arriver ici ferme la
## carte précédente (sauvegarde.gd). Pour sauter cet écran, après "--" :
##   --carte=jeu, --carte=essai, --carte=jeanzantest, ou le nom d'un monde (cartes.gd)
##   --decouverte ouvre la découverte guidée ; toutes les parties de ce lancement, jeu
##   libre compris, s'écrivent à part (sauvegarde.gd)
## Le pilotage et le banc d'essai (--scenario=, --agent-port=, --bench) vont
## sur la carte de jeu.
##
## Au-dessus des cartes, « Découverte guidée » (partie_decouverte.gd) ; les cartes, elles,
## sont le jeu libre. La version donnée à un testeur (outils/version_testeur) ne montre que
## ces deux choix.

const Cartes := preload("res://scripts/cartes.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const RelanceRendu := preload("res://scripts/relance_rendu.gd")
const ATTENTE := "Le monde se prépare.\n\nLa première fois, cela peut prendre une minute ou plus.\nL'image peut sembler arrêtée : c'est normal, laisse faire."

## Les scènes demandées en fond (_lire_en_fond) : chemin -> heure de la demande (ms).
var _en_fond := {}

## Le saut ne vaut qu'au lancement : ensuite, on revient ici pour choisir.
static var _saut_fait := false

## La dernière carte choisie. Rien sans fenêtre, sauf si un test le dit (#269).
static var chemin_choix := "" if DisplayServer.get_name() == "headless" else "user://accueil.cfg"

@onready var menu: Control = $Centre
@onready var chargement: Label = $Chargement
@onready var boutons := {
	"jeu": $Centre/Panneau/Marge/Colonne/Cartes/Jeu/Bouton,
	"essai": $Centre/Panneau/Marge/Colonne/Cartes/Essai/Bouton,
	"jeanzantest": $Centre/Panneau/Marge/Colonne/Cartes/Jeanzantest/Bouton,
}


func _ready() -> void:
	get_tree().paused = false
	var sauvegarde := get_node("/root/Sauvegarde")
	PartieDecouverte.finir()
	Cartes.quitter(get_tree())
	chargement.visible = false
	_ajouter_les_mondes()
	for carte in boutons:
		var bouton: Button = boutons[carte]
		var colonne := bouton.get_parent()
		bouton.text = Cartes.CARTES[carte]["nom"]
		bouton.pressed.connect(choisir.bind(carte))
		colonne.get_node("Explication").text = Cartes.CARTES[carte]["explication"]
		colonne.get_node("Etat").text = etat_sauvegarde(sauvegarde.chemin_de(carte))
	$Centre/Panneau/Marge/Colonne/Quitter.pressed.connect(func() -> void:
		get_node("/root/Debug").noter("carte", "le jeu se ferme, par le bouton de l'accueil")
		get_tree().quit())
	get_node("/root/Debug").noter("carte", "accueil ouvert : %s, la dernière %s" % [
		", ".join(boutons.keys()), dernier_choix()])
	boutons[dernier_choix()].grab_focus()
	_lire_en_fond()
	if PartieDecouverte.proposee():
		_proposer_la_decouverte()

	var demandee := carte_demandee(OS.get_cmdline_user_args())
	if not _saut_fait:
		RelanceRendu.noter_le_depart(get_node("/root/Debug"))
	if OS.get_cmdline_user_args().has(RelanceRendu.DECOUVERTE) and not _saut_fait:
		_saut_fait = true  # relancé pour la découverte guidée : on la rouvre
		ouvrir_la_decouverte.call_deferred()
	elif PartieDecouverte.demandee() and not _saut_fait:
		_saut_fait = true
		ouvrir_la_decouverte.call_deferred()
	elif demandee != "" and not _saut_fait:
		_saut_fait = true
		choisir.call_deferred(demandee)


# Une carte faite avec des données a sa colonne comme les autres, copiée de celle de l'essai.
func _ajouter_les_mondes() -> void:
	for carte: String in Cartes.CARTES:
		if boutons.has(carte) or not Cartes.CARTES[carte].get("menu", true):
			continue
		var modele := (boutons["essai"] as Button).get_parent()
		var colonne := modele.duplicate()
		colonne.name = carte.to_pascal_case()
		modele.get_parent().add_child(colonne)
		boutons[carte] = colonne.get_node("Bouton")
	if boutons.size() > 3:  # sinon la rangée déborde de l'écran
		for bouton: Button in boutons.values():
			for element: Control in [bouton, bouton.get_parent().get_node("Explication")]:
				element.custom_minimum_size.x = 260.0


## Les cartes dont le bloc « carte » demande « precharger » (cartes.gd) se lisent en fond pendant
## qu'on choisit : au clic, il ne reste qu'à les poser. Sans fenêtre (les tests), seulement la
## dernière choisie, pour ne charger personne d'autre.
func _lire_en_fond() -> void:
	for carte: String in Cartes.CARTES:
		var scene: String = Cartes.CARTES[carte]["scene"]
		if not Cartes.CARTES[carte].get("precharger", false) \
				or DisplayServer.get_name() == "headless" and carte != dernier_choix():
			continue
		var debut := Time.get_ticks_msec()
		var erreur := ResourceLoader.load_threaded_request(scene)
		_en_fond[scene] = debut
		get_node("/root/Debug").noter("carte", "%s se lit en fond pendant l'accueil : %s%s" % [
			carte, scene, "" if erreur == OK else " — refusé, erreur %d : elle se lira au clic" % erreur])
		if erreur != OK:
			_en_fond.erase(scene)
		for chemin: String in Cartes.CARTES[carte].get("lire_aussi", []):
			if ResourceLoader.exists(chemin):  # les outils d'essai manquent aux versions publiées
				ResourceLoader.load_threaded_request(chemin)  # gardés en cache : main.gd les retrouve


func _proposer_la_decouverte() -> void:
	var colonne := $Centre/Panneau/Marge/Colonne
	var cartes := colonne.get_node("Cartes")
	var decouverte := (boutons["essai"] as Button).get_parent().duplicate(DUPLICATE_SCRIPTS)  # sans ses signaux
	decouverte.name = "Decouverte"
	var bouton: Button = decouverte.get_node("Bouton")
	bouton.text = "Découverte guidée"
	bouton.pressed.connect(ouvrir_la_decouverte)
	decouverte.get_node("Explication").text = "Ce qu'il y a de nouveau, une chose à la fois. Mourir n'y fait rien perdre."
	decouverte.get_node("Etat").text = "Nouvelle découverte" if not FileAccess.file_exists(PartieDecouverte.chemin("avancee.json")) \
		else "Reprendre où tu en étais"
	if OS.has_feature("testeur"):
		for carte: String in boutons:
			boutons[carte].get_parent().visible = carte == PartieDecouverte.CARTE
		boutons[PartieDecouverte.CARTE].text = "Jeu libre"
		boutons[PartieDecouverte.CARTE].get_parent().get_node("Explication").text = "Tout le monde ouvert, sans guide. Ici, mourir fait tout perdre."
		cartes.add_child(decouverte)
		cartes.move_child(decouverte, 0)
		bouton.grab_focus()
		return
	decouverte.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	colonne.add_child(decouverte)
	colonne.move_child(decouverte, cartes.get_index())
	var libre := Label.new()
	libre.name = "JeuLibre"
	libre.text = "Jeu libre"
	libre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	libre.add_theme_font_size_override("font_size", 20)
	colonne.add_child(libre)
	colonne.move_child(libre, cartes.get_index())


## La carte d'essai, ou celle du chapitre en cours, avec la partie de la découverte à la place
## de celle du joueur.
func ouvrir_la_decouverte() -> void:
	if chargement.visible:
		return
	var carte := PartieDecouverte.carte_a_ouvrir()
	carte = carte if Cartes.CARTES.has(carte) else PartieDecouverte.CARTE
	if await _relancer_si_besoin(carte, true):
		return
	PartieDecouverte.commencer()
	_ouvrir(carte)


## La carte réclamée par la ligne de commande, ou "".
static func carte_demandee(arguments: PackedStringArray) -> String:
	var pilotage := false
	for argument in arguments:
		if argument.begins_with("--carte="):
			var carte := argument.substr("--carte=".length())
			if Cartes.CARTES.has(carte):
				return carte
		pilotage = pilotage or argument == "--bench" \
			or argument.begins_with("--scenario=") or argument.begins_with("--agent-port=")
	return "jeu" if pilotage else ""


func dernier_choix() -> String:
	var fichier := ConfigFile.new()
	fichier.load(chemin_choix)  # absent au premier lancement
	var carte := String(fichier.get_value("accueil", "carte", "essai"))
	return carte if Cartes.CARTES.has(carte) else "essai"


## « Niveau 4, jouée le 27/12 à 14:05 », « Nouvelle partie »...
static func etat_sauvegarde(chemin: String) -> String:
	if not FileAccess.file_exists(chemin):
		return "Nouvelle partie"
	var analyseur := JSON.new()  # sans erreur moteur sur un fichier abîmé
	var lu = analyseur.data if analyseur.parse(FileAccess.get_file_as_string(chemin)) == OK else null
	if lu is Dictionary and lu.has("compte") and not lu.has("partie"):
		return "Nouvelle partie"  # partie perdue : il ne reste que le coffre
	var partie = lu.get("partie", lu) if lu is Dictionary else null
	if partie is Dictionary and partie.get("quitter_tue") is bool and partie["quitter_tue"] \
			and partie.get("quitte_expres") is bool and partie["quitte_expres"]:
		return "Quitté en plein combat : tu es mort"
	var joueur = partie.get("joueur") if partie is Dictionary else null
	var personnage = joueur.get("personnage") if joueur is Dictionary else null
	if not personnage is Dictionary:
		return "Sauvegarde illisible"
	var fuseau: int = Time.get_time_zone_from_system()["bias"] * 60
	var date := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(chemin) + fuseau)
	return "Niveau %d, jouée le %02d/%02d à %02d:%02d" % [
		int(personnage.get("niveau", 1)), date["day"], date["month"], date["hour"], date["minute"]]


## La carte où l'on joue sera proposée d'abord au prochain lancement.
static func retenir(carte: String) -> void:
	if chemin_choix == "":
		return
	var fichier := ConfigFile.new()
	fichier.load(chemin_choix)
	fichier.set_value("accueil", "carte", carte)
	fichier.save(chemin_choix)


func choisir(carte: String) -> void:
	if chargement.visible:
		get_node("/root/Debug").noter("carte", "%s choisie à l'accueil : rien, une carte se charge déjà" % carte)
		return
	get_node("/root/Debug").noter("carte", "%s choisie à l'accueil, elle se charge : %s" % [
		carte, Cartes.CARTES[carte]["scene"]])
	retenir(carte)
	if await _relancer_si_besoin(carte, false):
		return
	_ouvrir(carte)


## Nos cartes s'ouvrent dans leur rendu (relance_rendu.gd) : vrai si le jeu se relance.
func _relancer_si_besoin(carte: String, decouverte: bool) -> bool:
	menu.visible = false
	chargement.visible = true
	chargement.text = ATTENTE
	return await RelanceRendu.avant_d_ouvrir(get_tree(), carte, decouverte, chargement)


func _ouvrir(carte: String) -> void:
	chargement.text = ATTENTE if RelanceRendu.echec == "" else RelanceRendu.echec + "\n\n" + ATTENTE
	menu.visible = false
	chargement.visible = true
	# Le texte doit s'afficher avant le long chargement de la carte.
	for i in 2:
		await get_tree().process_frame
	var scene: String = Cartes.CARTES[carte]["scene"]
	if _en_fond.has(scene):
		var pret := ResourceLoader.load_threaded_get_status(scene) == ResourceLoader.THREAD_LOAD_LOADED
		var attente := Time.get_ticks_msec()
		var paquet := ResourceLoader.load_threaded_get(scene) as PackedScene  # attend la fin, si besoin
		get_node("/root/Debug").noter("carte", "%s : lue en fond depuis %d ms, %s" % [carte, attente - int(_en_fond[scene]),
			"déjà prête" if pret else "attendue encore %d ms" % (Time.get_ticks_msec() - attente)])
		if paquet != null:
			get_tree().change_scene_to_packed(paquet)
			return
		get_node("/root/Debug").noter("carte", "%s : la lecture en fond a échoué, elle se lit maintenant" % carte)
	get_tree().change_scene_to_file(scene)
