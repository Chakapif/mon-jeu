extends "res://scripts/main.gd"
## =============================================================================
## carte.gd — La carte des châteaux (scenes/mondes/chateaux.tscn) : voir les modèles en vrai, et les noter
## =============================================================================
## Un outil d'essai, jamais une carte du jeu : pas dans le menu, et absente de la version des joueurs
## (outils/livraison/dehors.txt). Elle s'ouvre avec --carte=chateaux. Un sol plat (data/mondes/chateaux/), la
## lumière de la carte d'essai (ambiance.gd), et les modèles de la galerie alignés (allee.gd). Devant chacun,
## quelqu'un à qui parler (presentateur.gd, fenetre.gd). Réponses : reponses.gd.

const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const Classement := preload("res://scripts/carte_chateaux/classement.gd")
const Allee := preload("res://scripts/carte_chateaux/allee.gd")
const Fenetre := preload("res://scripts/carte_chateaux/fenetre.gd")
const Visite := preload("res://scripts/carte_chateaux/visite.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const MONDE := "chateaux"

var allee: Allee
var fenetre: Fenetre
var visite: Visite


func _enter_tree() -> void:
	Monde.ouvert = MONDE
	super()
	TerrainMonde.construire(self, MONDE)


func _ready() -> void:
	super()
	var debug := get_node("/root/Debug")
	var classement := Classement.new()
	debug.noter("chateaux", "classement de la galerie : %s" % (classement.heure if classement.heure != "" else "absent"))
	for rangee in classement.rangees:
		debug.noter("chateaux", "rangée %s : %s" % [rangee["cle"], ", ".join(rangee["modeles"].map(
			func(f: Dictionary) -> String: return "%d %s" % [int(f["place"]), f["nom"]]))])
	if not classement.ecartes.is_empty():
		debug.noter("chateaux", "pas montrés : " + ", ".join(classement.ecartes))
	if classement.manque != "":
		debug.noter("chateaux", classement.manque)
		_dire_ce_qui_manque(classement.manque)
		return
	allee = Allee.new(classement)
	add_child(allee)
	fenetre = Fenetre.new(allee)
	add_child(fenetre)
	visite = Visite.new(allee, $Player)
	add_child(visite)
	# Après ceux de main.gd, qui ferment toutes les autres fenêtres.
	$Dialogue.montreur_demande.connect(fenetre.ouvrir)
	$Dialogue.conversation_ouverte.connect(fenetre.fermer)
	$Carte.ouverte.connect(fenetre.fermer)
	# Chaque ouverture commence devant le premier : l'ordre a pu changer depuis la dernière fois.
	OutilsJoueur.poser.call_deferred($Player, allee.devant(allee.places[0]))


func _exit_tree() -> void:
	super()
	Monde.ouvert = ""


# Ni carte ni minicarte : la leur montre un autre pays.
func _raccorder_cartes() -> void:
	# Sa place reste : le bouton et la liste « À tester » y sont accrochés.
	$Minimap/ZoneMinimap/Cadre.visible = false
	$Minimap/ZoneMinimap/Cadre.process_mode = Node.PROCESS_MODE_DISABLED


func _dire_ce_qui_manque(phrase: String) -> void:
	var couche := CanvasLayer.new()
	couche.name = "Manque"
	var texte := Label.new()
	texte.text = phrase
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.add_theme_font_size_override("font_size", 22)
	texte.add_theme_constant_override("outline_size", 6)
	texte.add_theme_color_override("font_outline_color", Color.BLACK)
	texte.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 120)
	couche.add_child(texte)
	add_child(couche)
