extends CanvasLayer
## =========================================================================
## prechauffage.gd — Compile les shaders pendant l'écran « Chargement… »
## =========================================================================
## Sans cela, le jeu gèle la première fois qu'un matériau entre dans le champ.
## Avec gl_compatibility, Godot n'a pas de précompilation : sa documentation
## demande d'afficher les matériaux au moins une image pendant le chargement
## (« Reducing stutter from shader compilations »). On fait donc faire un tour
## à la caméra derrière un écran noir, puis ce nœud s'efface.
##
## Ne couvre que ce qui est visible depuis le point de départ : un effet qui
## n'existe pas encore (sort, montée de niveau) se compile à sa première vue.
## Sur la carte d'essai, prechauffage_effets.gd en prépare une partie.
##
## Une carte déjà préparée depuis le lancement (retour du grand siège, mort) garde ses programmes
## (matieres/programmes_gardes.gd) : on ne dessine plus que ce que le héros a devant lui.

## Quarts de tour : le champ horizontal dépasse 90°, ils couvrent tout.
const DIRECTIONS := 4
const Effets := preload("res://scripts/prechauffage_effets.gd")
const ProgrammesGardes := preload("res://scripts/matieres/programmes_gardes.gd")
const LecturesGardees := preload("res://scripts/lectures_gardees.gd")
const Etalement := preload("res://scripts/etalement.gd")
const Mots := preload("res://scripts/mots_du_chargement.gd")
const BarreDeChargement := preload("res://scripts/barre_de_chargement.gd")
## Au plus, en images, l'attente de ce qui se pose une chose par image (etalement.gd).
const ETALEMENT_MAX := 600

var pivot: Node3D
var _texte: Label  # null derrière l'écran de la mort : rien à dire, il a le sien
var _barre: BarreDeChargement


func _ready() -> void:
	# Sans écran (tests, --headless), il n'y a rien à compiler.
	if DisplayServer.get_name() == "headless" or pivot == null:
		queue_free()
		return
	add_to_group("prechauffage")
	_prechauffer()
	# Rechargée derrière l'écran noir de la mort, qui attend la fin de ce tour. Sa dernière ligne, s'il
	# en a une (retour_au_spawn.gd), dit où on en est.
	var ecran_mort := get_tree().get_first_node_in_group("ecran_mort")
	if ecran_mort != null:
		_texte = ecran_mort.get_node_or_null("Voile/Texte/Monde")
		return
	layer = 100
	var fond := ColorRect.new()
	fond.color = Color.BLACK
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	_texte = Label.new()
	_texte.name = "Texte"
	_texte.text = "Chargement…"
	_texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_texte)
	_barre = BarreDeChargement.new()
	add_child(_barre)
	_barre.offset_top += 110.0
	_barre.offset_bottom += 110.0


# Ce qui se passe, en mots, et la barre qui avance ; au journal à chaque étape.
func _dire(texte: String, part: float) -> void:
	if _texte == null:
		return
	_texte.text = texte
	if _barre != null:
		_barre.avancer(part)
	Mots.noter(get_node("/root/Debug"), "écran de chargement", texte)


func _prechauffer() -> void:
	# D'abord sans la 3D, pour que le texte soit affiché avant la longue image.
	get_viewport().disable_3d = true
	for i in 2:
		await get_tree().process_frame
	# Ce qui se pose une chose par image d'abord : le tour de caméra le verra.
	var images := 0
	var a_poser := maxi(Etalement.en_attente(), 1)
	while Etalement.en_attente() > 0 and images < ETALEMENT_MAX:
		_dire(Mots.dire("pose", [Etalement.en_attente()]), 0.5 * (1.0 - float(Etalement.en_attente()) / a_poser))
		await get_tree().process_frame
		images += 1
	if images > 0:
		get_node("/root/Debug").noter("ouverture", "écran de chargement : %d images pour ce qui se pose une chose par image%s" % [
			images, "" if Etalement.en_attente() == 0 else ", %d pas encore posés" % Etalement.en_attente()])
	get_viewport().disable_3d = false
	var depart := pivot.rotation.y
	var carte := get_tree().current_scene
	var effets: bool = Catalogue.systeme_actif(Effets.SYSTEME)
	var deja: bool = effets and ProgrammesGardes.prete(carte.scene_file_path)
	var debut := Time.get_ticks_msec()
	for i in 1 if deja else DIRECTIONS:
		_dire(Mots.dire("regard", [i + 1, 1 if deja else DIRECTIONS]), 0.5 + 0.5 * float(i) / DIRECTIONS)
		pivot.rotation.y = depart + i * TAU / DIRECTIONS
		# Deux images : la première peut être celle d'avant la rotation.
		for j in 2:
			await get_tree().process_frame
	pivot.rotation.y = depart
	if deja:
		get_node("/root/Debug").noter("matieres", "carte déjà préparée dans ce lancement : un regard au lieu de %d, pas d'effets, %d ms ; %d programmes gardés" % [
			DIRECTIONS, Time.get_ticks_msec() - debut, ProgrammesGardes.combien()])
	elif effets:
		_dire(Mots.dire("effets"), 0.95)
		await Effets.preparer(pivot)
		LecturesGardees.garder(get_node("/root/Debug"))
		var avant := Time.get_ticks_msec()
		var gardes: int = ProgrammesGardes.noter_prete(carte)
		get_node("/root/Debug").noter("matieres", "%d programmes gardés pour la prochaine ouverture de cette carte, en %d ms" % [gardes, Time.get_ticks_msec() - avant])
	queue_free()
