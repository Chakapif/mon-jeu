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
## Le tour de caméra ne couvre que ce qui est visible depuis le point de départ. Avant lui, sur la carte
## d'essai, les matières de tout le jeu se préparent une par une (matieres/preparation.gd), même celles
## de ce qui n'existe pas encore ; prechauffage_effets.gd ajoute quelques effets entiers.

## Quarts de tour : le champ horizontal dépasse 90°, ils couvrent tout.
const DIRECTIONS := 4
const Effets := preload("res://scripts/prechauffage_effets.gd")
const Matieres := preload("res://scripts/matieres/preparation.gd")
const MatieresEnJeu := preload("res://scripts/matieres/matieres_en_jeu.gd")
const Etalement := preload("res://scripts/etalement.gd")
const Mots := preload("res://scripts/mots_du_chargement.gd")
const BarreDeChargement := preload("res://scripts/barre_de_chargement.gd")
## Au plus, en images, l'attente de ce qui se pose une chose par image (etalement.gd).
const ETALEMENT_MAX := 600
## Images sans nouvelle de la préparation des matières : au-delà, le jeu s'ouvre sans elle.
const SANS_NOUVELLE := 120

var pivot: Node3D
var _texte: Label  # null derrière l'écran de la mort : rien à dire, il a le sien
var _barre: BarreDeChargement
var _matieres_pretes := false
var _silence := 0


func _ready() -> void:
	# Sans écran (tests, --headless), il n'y a rien à compiler.
	if DisplayServer.get_name() == "headless" or pivot == null:
		queue_free()
		return
	add_to_group("prechauffage")
	process_mode = Node.PROCESS_MODE_ALWAYS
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
		_dire(Mots.dire("pose", [Etalement.en_attente()]), 0.1 * (1.0 - float(Etalement.en_attente()) / a_poser))
		await get_tree().process_frame
		images += 1
	if images > 0:
		get_node("/root/Debug").noter("ouverture", "écran de chargement : %d images pour ce qui se pose une chose par image%s" % [
			images, "" if Etalement.en_attente() == 0 else ", %d pas encore posés" % Etalement.en_attente()])
	get_viewport().disable_3d = false
	# Avant le tour de la caméra : lui les fabriquerait toutes en une image, et la fenêtre ne répondrait plus.
	if Catalogue.systeme_actif(Effets.SYSTEME) and get_tree().get_first_node_in_group("ecran_mort") == null:
		await _preparer_les_matieres()
	var depart := pivot.rotation.y
	for i in DIRECTIONS:
		_dire(Mots.dire("regard", [i + 1, DIRECTIONS]), 0.8 + 0.1 * float(i) / DIRECTIONS)
		pivot.rotation.y = depart + i * TAU / DIRECTIONS
		# Deux images : la première peut être celle d'avant la rotation.
		for j in 2:
			await get_tree().process_frame
	pivot.rotation.y = depart
	if Catalogue.systeme_actif(Effets.SYSTEME):
		_dire(Mots.dire("effets"), 0.9)
		await Effets.preparer(pivot)
		MatieresEnJeu.poser(get_tree())
		load("res://scripts/matieres/reserve_allegee.gd").tout_va_bien(get_node("/root/Debug"))
	queue_free()


# Un gain, jamais une condition pour jouer : arrêtée par une erreur, la préparation ne rendrait pas la main.
# Sans nouvelle d'elle, le jeu s'ouvre quand même, et le journal le dit. Le monde attend en pause : la nuit
# et les combats n'avancent pas derrière l'écran. La pause est rendue comme on l'a trouvée.
func _preparer_les_matieres() -> void:
	var en_pause := get_tree().paused
	get_tree().paused = true
	_matieres_pretes = false
	_silence = 0
	_lancer_les_matieres()
	while not _matieres_pretes and _silence < SANS_NOUVELLE:
		_silence += 1
		await get_tree().process_frame
	get_tree().paused = en_pause
	# Une erreur de script rend la main comme si tout allait bien : l'atelier, resté occupé, le dit.
	var atelier := get_tree().root.get_node_or_null(Matieres.NOM)
	if not _matieres_pretes or atelier != null and atelier.occupe:
		get_node("/root/Debug").noter("matieres", "PRÉPARATION ABANDONNÉE (%s) : le jeu s'ouvre quand même" % (
			"erreur en route" if _matieres_pretes else "plus de nouvelle depuis %d images" % SANS_NOUVELLE))
		if atelier != null:
			atelier.queue_free()


func _lancer_les_matieres() -> void:
	await Matieres.preparer(get_tree(), _avancer_les_matieres)
	_matieres_pretes = true


func _avancer_les_matieres(texte: String, part: float) -> void:
	_silence = 0
	_dire(texte, 0.1 + 0.7 * part)
