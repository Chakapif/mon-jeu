extends Control
## =============================================================================
## accueil.gd — Écran de démarrage : choisir la carte
## =============================================================================
## Scène de démarrage du projet (scenes/accueil.tscn). Arriver ici ferme la
## carte précédente (sauvegarde.gd). Pour sauter cet écran, après "--" :
##   --carte=jeu, --carte=essai, --carte=jeanzantest, ou le nom d'un monde (cartes.gd)
## Le pilotage et le banc d'essai (--scenario=, --agent-port=, --bench) vont
## sur la carte de jeu.

const Cartes := preload("res://scripts/cartes.gd")
const ChargementCarte := preload("res://scripts/chargement_carte.gd")
const Barre := preload("res://scripts/barre_de_chargement.gd")

## Le saut ne vaut qu'au lancement : ensuite, on revient ici pour choisir.
static var _saut_fait := false

## La dernière carte choisie. Rien sans fenêtre, sauf si un test le dit (#269).
var chemin_choix := "" if DisplayServer.get_name() == "headless" else "user://accueil.cfg"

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
	Catalogue.choisir_reglages("")  # avant que le Joueur redevienne neuf
	sauvegarde.fermer_carte()
	chargement.visible = false
	_ajouter_les_mondes()
	for carte in boutons:
		var bouton: Button = boutons[carte]
		var colonne := bouton.get_parent()
		bouton.text = Cartes.CARTES[carte]["nom"]
		bouton.pressed.connect(choisir.bind(carte))
		colonne.get_node("Explication").text = Cartes.CARTES[carte]["explication"]
		colonne.get_node("Etat").text = etat_sauvegarde(sauvegarde.chemin_de(carte))
	$Centre/Panneau/Marge/Colonne/Quitter.pressed.connect(get_tree().quit)
	boutons[dernier_choix()].grab_focus()

	var demandee := carte_demandee(OS.get_cmdline_user_args())
	if demandee != "" and not _saut_fait:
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
	if partie is Dictionary and partie.get("quitter_tue") is bool and partie["quitter_tue"]:
		return "Combat final quitté : tu es mort"
	var joueur = partie.get("joueur") if partie is Dictionary else null
	var personnage = joueur.get("personnage") if joueur is Dictionary else null
	if not personnage is Dictionary:
		return "Sauvegarde illisible"
	var fuseau: int = Time.get_time_zone_from_system()["bias"] * 60
	var date := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(chemin) + fuseau)
	return "Niveau %d, jouée le %02d/%02d à %02d:%02d" % [
		int(personnage.get("niveau", 1)), date["day"], date["month"], date["hour"], date["minute"]]


func choisir(carte: String) -> void:
	if chargement.visible:
		return
	if chemin_choix != "":
		var fichier := ConfigFile.new()
		fichier.load(chemin_choix)
		fichier.set_value("accueil", "carte", carte)
		fichier.save(chemin_choix)
	menu.visible = false
	chargement.visible = true
	# Le texte doit s'afficher avant le long chargement de la carte.
	for i in 2:
		await get_tree().process_frame
	if not ChargementCarte.liste(carte).is_empty():
		var barre := Barre.new()
		chargement.add_child(barre)
		barre.position.y += 40.0  # sous le texte
		await ChargementCarte.lire(get_tree(), carte, Cartes.CARTES[carte]["scene"], barre.avancer)
	get_tree().change_scene_to_file(Cartes.CARTES[carte]["scene"])
