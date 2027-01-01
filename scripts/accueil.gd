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
## ces deux choix. La version des joueurs met par-dessus un écran à elle
## (livraison/accueil_joueurs.gd) : « Jouer », puis « Autres mondes ».

const Cartes := preload("res://scripts/cartes.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const RelanceRendu := preload("res://scripts/relance_rendu.gd")
const CarteGraphique := preload("res://scripts/carte_graphique.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const AccueilJoueurs := preload("res://scripts/livraison/accueil_joueurs.gd")
const OuvertureDAvance := preload("res://scripts/ouverture_d_avance.gd")
const BarreDeChargement := preload("res://scripts/barre_de_chargement.gd")
const Mots := preload("res://scripts/mots_du_chargement.gd")
const Passage := preload("res://scripts/passage_de_carte.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Matieres := preload("res://scripts/matieres/preparation.gd")
const ReserveAllegee := preload("res://scripts/matieres/reserve_allegee.gd")
## Sans fenêtre, la carte se lit d'un coup comme avant, sauf avec cette option (mesures).
const FORCER_D_AVANCE := "--ouverture-d-avance"
## Un test sans fenêtre l'allume aussi.
static var d_avance_sans_fenetre := false
const ATTENTE := "Le monde se prépare.\n\nLa première fois, cela peut prendre une minute ou plus.\nL'image peut sembler arrêtée : c'est normal, laisse faire."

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
	$Centre/Panneau/Marge/Colonne/Titre.text = ProjectSettings.get_setting("application/config/name")
	get_tree().paused = false
	var sauvegarde := get_node("/root/Sauvegarde")
	PartieDecouverte.finir()
	Cartes.quitter(get_tree())
	chargement.visible = false
	CarteGraphique.au_lancement(self)  # une fois par lancement : la qualité d'après la carte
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
		load("res://scripts/dossier_de_test.gd").quitter(get_tree()))
	get_node("/root/Debug").noter("carte", "accueil ouvert : %s, la dernière %s" % [
		", ".join(boutons.keys()), dernier_choix()])
	boutons[dernier_choix()].grab_focus()
	if PartieDecouverte.proposee():
		_proposer_la_decouverte()
	if VersionJoueurs.actif():
		add_child(AccueilJoueurs.new())

	var demandee := carte_demandee(OS.get_cmdline_user_args())
	if lire_d_avance():
		var probable := demandee if demandee != "" and not _saut_fait else dernier_choix()
		if OuvertureDAvance.pour(probable):
			OuvertureDAvance.demander(probable, Cartes.CARTES[probable]["scene"], get_node("/root/Debug"))
	else:
		set_process(false)
	if DisplayServer.get_name() != "headless":
		ReserveAllegee.alleger()
		add_to_group(Matieres.CALME)  # le joueur lit l'accueil : les matières avancent (est_calme)
		Matieres.atelier.call_deferred(get_tree())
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


## Rien ne se charge, et c'est pour une de nos cartes : celles du game designer ne préparent rien.
func est_calme() -> bool:
	var reglages := String(Cartes.CARTES[dernier_choix()].get("reglages", ""))
	return not chargement.visible and (reglages == "essai" or reglages.begins_with("essai+" + Monde.PREFIXE))


# Rien d'autre ne se lit ici : la carte se lit en tâche de fond sans risque (ouverture_d_avance.gd).
func _process(_delta: float) -> void:
	OuvertureDAvance.avancer(get_node("/root/Debug"))


## La carte se lit en tâche de fond pendant l'accueil : pas sans fenêtre, sauf pour une mesure.
static func lire_d_avance() -> bool:
	return OuvertureDAvance.active() and (DisplayServer.get_name() != "headless"
		or d_avance_sans_fenetre or OS.get_cmdline_user_args().has(FORCER_D_AVANCE))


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
		boutons[PartieDecouverte.CARTE].get_parent().get_node("Explication").text = "Tout le monde ouvert, sans guide. Ici, mourir ramène au château."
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
	await _attendre_la_lecture(carte)  # commencer() lit des scripts : la lecture de fond d'abord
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
		return "Quitté en plein combat : il est à refaire"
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
	var chemin: String = Cartes.CARTES[carte]["scene"]
	if not lire_d_avance():
		get_tree().change_scene_to_file(chemin)
		return
	await _attendre_la_lecture(carte)
	ReserveAllegee.attendre(get_node("/root/Debug"))  # avant la première matière de la carte
	# La carte s'installe d'un coup : l'image va s'arrêter, l'écran le dit avant.
	chargement.text = Mots.dire("installation")
	Mots.noter(get_node("/root/Debug"), "accueil, %s" % carte, chargement.text)
	Passage.couvrir(get_tree())  # il reste jusqu'au jeu rendu, et retient les touches
	for i in 2:
		await get_tree().process_frame
	# La scène et ses scripts se lisent ici, dans le jeu (jamais dans un fil) ; le lourd est déjà là.
	var journal := get_node("/root/Debug")
	var lue := OuvertureDAvance.lue(chemin) as PackedScene
	if lue == null:
		var debut := Time.get_ticks_msec()
		lue = load(chemin) as PackedScene
		journal.noter("ouverture", "%s : scène lue dans le jeu en %d ms" % [carte, Time.get_ticks_msec() - debut])
		if OuvertureDAvance.pour(carte):
			OuvertureDAvance.garder(carte, chemin, lue)
	else:
		journal.noter("ouverture", "%s : scène déjà en mémoire" % carte)
	if lue != null:
		get_tree().change_scene_to_packed(lue)
	else:
		get_tree().change_scene_to_file(chemin)


## Au clic, avant que le jeu lise quoi que ce soit lui-même : ce qui se lit en tâche de fond finit,
## pendant que l'écran vit et que sa barre avance. Une carte qui ne se lit pas d'avance attend
## seulement les fichiers en cours. Sortie de secours : au-delà de « clic_max_s » (ouverture.json),
## on n'attend plus, le journal le dit, et la carte se lit à l'ancienne.
func _attendre_la_lecture(carte: String) -> void:
	if not lire_d_avance():
		return
	var journal := get_node("/root/Debug")
	var chemin: String = Cartes.CARTES[carte]["scene"]
	if OuvertureDAvance.pour(carte):
		OuvertureDAvance.demander(carte, chemin, journal)
	else:
		OuvertureDAvance.arreter(journal)
	OuvertureDAvance.avancer(journal)
	if OuvertureDAvance.finie():
		journal.noter("ouverture", "%s : déjà lue en tâche de fond, rien à attendre" % carte)
		return
	var barre := BarreDeChargement.new()
	add_child(barre)
	barre.offset_top += 150.0
	barre.offset_bottom += 150.0
	var depuis := Time.get_ticks_msec()
	var limite := float(OuvertureDAvance.reglages().get("clic_max_s", 60.0)) * 1000.0
	while not OuvertureDAvance.finie() and Time.get_ticks_msec() - depuis < limite:
		await get_tree().process_frame
		OuvertureDAvance.avancer(journal)
		barre.avancer(OuvertureDAvance.part())
		chargement.text = Mots.lecture(barre.part())
		Mots.noter(journal, "accueil, %s" % carte, chargement.text)
	if not OuvertureDAvance.finie():
		OuvertureDAvance.arreter(journal)
		journal.noter("ouverture", "%s : SECOURS, la lecture de fond dure plus de %.0f s : on n'attend plus, la carte se lit à l'ancienne" % [
			carte, limite / 1000.0])
	journal.noter("ouverture", "%s : l'écran de chargement a attendu la lecture %d ms, l'image vivante" % [
		carte, Time.get_ticks_msec() - depuis])
