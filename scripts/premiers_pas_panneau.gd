extends CanvasLayer
## =============================================================================
## premiers_pas_panneau.gd — « Premiers pas » à l'écran dans une partie neuve
## =============================================================================
## Créé par main.gd sur une carte qui a des Premiers pas (data/premiers_pas.json), hors découverte
## guidée, tant que le héros est au niveau 1 et qu'il reste une ligne à faire. Il montre la liste
## de premiers_pas.gd : ses lignes, avec les touches du joueur relues chaque seconde, se cochent
## seules par le journal. Il ne dépend pas du panneau « À tester » (panneau_essais.gd) : s'il est
## là, il est caché tant que les Premiers pas sont à l'écran, et revient quand ils sont finis ou
## que le joueur appuie sur « Plus tard ». Tout va au journal (catégorie « premiers_pas »).
## Choix provisoire (31/12) : la place (celle du panneau « À tester »), le niveau 1 comme
## « partie neuve », « Plus tard » qui vaut pour ce lancement.

const PremiersPas := preload("res://scripts/premiers_pas.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const Suivi := preload("res://scripts/suivi_quetes.gd")
const MARGE := 16.0
const ECART := 8.0
const PLACE_DU_BAS := 80.0  # les boutons Journal, Sac, Profil et Carte
const COULEUR_FAITE := Color(0.7, 0.73, 0.76, 0.85)
const COULEUR_A_VENIR := Color(0.85, 0.87, 0.9, 0.7)

## « Plus tard » : plus rien dans ce lancement.
static var plus_tard := false

var liste: PremiersPas
var _cadre: PanelContainer
var _titre: Label
var _lignes: VBoxContainer
var _textes := {}   # id -> le texte montré
var _faites := {}   # id -> déjà vue cochée
var _a_tester: CanvasLayer  # le panneau « À tester », caché pendant ce temps


## Vrai si la carte [param carte] doit montrer les Premiers pas à ce héros.
static func voulu(carte: String, niveau: int) -> bool:
	return not PremiersPas.lignes_de(carte).is_empty() and not PartieDecouverte.en_cours \
		and niveau <= 1 and not plus_tard


func _ready() -> void:
	name = "PremiersPasPanneau"
	layer = 1  # au-dessus du panneau « À tester », sous le HUD et les fenêtres
	process_mode = PROCESS_MODE_ALWAYS
	liste = PremiersPas.new()
	add_child(liste)
	var debug := get_node("/root/Debug")
	if liste.tout_fait():
		debug.noter("premiers_pas", "déjà tous faits (%d lignes) : rien à l'écran" % liste.lignes.size())
		queue_free()
		return
	_creer()
	for p: String in ["Essais/PanneauEssais", "PanneauEssais"]:
		if get_parent().has_node(p):
			_a_tester = get_parent().get_node(p) as CanvasLayer
	if _a_tester != null:
		_a_tester.visible = false
	liste.change.connect(_actualiser, CONNECT_DEFERRED)
	_actualiser()
	debug.noter("premiers_pas", "à l'écran : %d lignes, %d déjà faites ; panneau « À tester » %s ; première : %s" % [
		liste.lignes.size(), _faites.values().count(true),
		"caché pendant ce temps" if _a_tester != null else "absent", _premiere()])


func _creer() -> void:
	_cadre = PanelContainer.new()
	_cadre.name = "Cadre"
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_cadre.offset_left = -MARGE - Suivi.LARGEUR
	_cadre.offset_right = -MARGE
	_cadre.theme_type_variation = &"FondSuivi"
	add_child(_cadre)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 4)
	_cadre.add_child(colonne)
	_titre = Suivi.etiquette("Premiers pas", Suivi.TAILLE_TITRE, Suivi.COULEUR_TITRE)
	_titre.name = "Titre"
	colonne.add_child(_titre)
	_lignes = VBoxContainer.new()
	_lignes.name = "Lignes"
	_lignes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lignes.add_theme_constant_override("separation", 3)
	colonne.add_child(_lignes)
	var bouton := Button.new()
	bouton.name = "PlusTard"
	bouton.text = "Plus tard"
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_END
	bouton.pressed.connect(func() -> void:
		plus_tard = true
		get_node("/root/Debug").noter("premiers_pas", "bouton « Plus tard » : cachés pour ce lancement, %d/%d faites" % [
			_faites.values().count(true), liste.lignes.size()])
		_fermer())
	colonne.add_child(bouton)
	_placer()
	get_viewport().size_changed.connect(_placer)
	_cadre.minimum_size_changed.connect(_placer)  # une ligne de plus, un autre style : il remonte
	# L'objectif de l'histoire arrive sous la minimap après nous : la zone grandit, on descend.
	var zone := get_tree().get_first_node_in_group("zone_minimap") as Control
	if zone != null:
		zone.item_rect_changed.connect(_placer)


# Sous la minimap et ses boutons, comme le panneau « À tester » ; jamais plus bas que l'écran :
# « Plus tard » se clique toujours, même si l'objectif prend beaucoup de place au-dessus.
func _placer() -> void:
	if not is_inside_tree():  # la minimap bouge encore pendant que la carte se ferme
		return
	var zone := get_tree().get_first_node_in_group("zone_minimap") as Control
	var sous: float = (zone.get_global_rect().end.y + ECART) if zone != null else 220.0
	var bas := get_viewport().get_visible_rect().size.y - PLACE_DU_BAS
	_montrer_ce_qui_tient(bas - sous)
	var plus_bas := bas - _cadre.get_combined_minimum_size().y
	_cadre.offset_top = maxf(minf(sous, plus_bas), MARGE)


# Sans la place pour toutes, celles qui tiennent dans [param place] pixels : la première à faire, puis
# les suivantes, puis les faites. Le panneau n'a plus à remonter sur le bouton des essais.
func _montrer_ce_qui_tient(place: float) -> void:
	var a_faire: Array[Label] = []
	var faites: Array[Label] = []
	for texte: Label in _lignes.get_children():
		(faites if _faites.get(String(texte.name), false) else a_faire).append(texte)
	var bouton: Control = _cadre.find_child("PlusTard", true, false)
	var reste := place - _haut_de(_titre) - (bouton.get_combined_minimum_size().y if bouton != null else 0.0) \
		- _cadre.get_theme_stylebox("panel").get_minimum_size().y - 8.0
	var rang := 0
	var tient := true
	for texte: Label in a_faire + faites:
		reste -= _haut_de(texte) + 3.0
		tient = rang == 0 or tient and reste >= 0.0
		if texte.visible != tient:
			texte.visible = tient
		rang += 1


# La hauteur d'un texte dans la largeur du panneau, même caché.
static func _haut_de(texte: Label) -> float:
	return texte.get_theme_font("font").get_multiline_string_size(texte.text, HORIZONTAL_ALIGNMENT_LEFT,
		Suivi.LARGEUR - 16.0, texte.get_theme_font_size("font_size")).y


func _premiere() -> String:
	for ligne in liste.lignes:
		if not liste.est_cochee(ligne["id"]):
			return ligne["texte"]
	return ""


func _actualiser() -> void:
	if not is_inside_tree():  # demandé juste avant de quitter la carte
		return
	var debug := get_node("/root/Debug")
	var premiere := true
	for ancienne in _lignes.get_children():
		_lignes.remove_child(ancienne)  # tout de suite : la nouvelle prend son nom
		ancienne.queue_free()
	var faites := 0
	for ligne in liste.lignes:
		var id: String = ligne["id"]
		var faite := liste.est_cochee(id)
		faites += int(faite)
		if faite and not _faites.get(id, false) and _faites.has(id):
			debug.noter("premiers_pas", "ligne faite : %s (%s)" % [id, ligne["texte"]])
		_faites[id] = faite
		if _textes.get(id, ligne["texte"]) != ligne["texte"]:
			debug.noter("premiers_pas", "ligne %s récrite avec les touches du joueur : %s" % [id, ligne["texte"]])
		_textes[id] = ligne["texte"]
		var couleur := COULEUR_FAITE if faite else (Color.WHITE if premiere else COULEUR_A_VENIR)
		var texte := Suivi.etiquette(("✓ " if faite else ("▶ " if premiere else "• ")) + String(ligne["texte"]),
			Suivi.TAILLE_LIGNE, couleur)
		texte.name = id
		texte.custom_minimum_size.x = Suivi.LARGEUR - 16.0
		_lignes.add_child(texte)
		premiere = premiere and faite
	_titre.text = "Premiers pas  %d/%d" % [faites, liste.lignes.size()]
	_placer()
	if faites == liste.lignes.size():
		debug.noter("premiers_pas", "tous faits (%d) : la liste se ferme" % faites)
		_fermer()


func _fermer() -> void:
	if _a_tester != null and is_instance_valid(_a_tester):
		_a_tester.visible = true
		get_node("/root/Debug").noter("premiers_pas", "panneau « À tester » de retour")
	queue_free()
