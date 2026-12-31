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
const UNE_LIGNE := 40.0     # ce qui reste toujours des lignes, même sans place
const COULEUR_FAITE := Color(0.7, 0.73, 0.76, 0.85)
const COULEUR_A_VENIR := Color(0.85, 0.87, 0.9, 0.7)

## « Plus tard » : plus rien dans ce lancement.
static var plus_tard := false

var liste: PremiersPas
var _cadre: PanelContainer
var _titre: Label
var _defile: ScrollContainer  # les lignes, quand la place manque sous la minimap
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
		debug.noter("premiers_pas", "déjà tous faits (%d lignes) : rien à l'écran" % liste.de_depart().size())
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
		liste.de_depart().size(), _faites.values().count(true),
		"caché pendant ce temps" if _a_tester != null else "absent", _premiere()])


func _creer() -> void:
	_cadre = PanelContainer.new()
	_cadre.name = "Cadre"
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_cadre.offset_left = -MARGE - Suivi.LARGEUR
	_cadre.offset_right = -MARGE
	_cadre.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # la barre de défilement s'ajoute à gauche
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
	_defile = ScrollContainer.new()
	_defile.name = "Defile"
	_defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_defile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_defile.add_child(_lignes)
	colonne.add_child(_defile)
	var bouton := Button.new()
	bouton.name = "PlusTard"
	bouton.text = "Plus tard"
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_END
	bouton.pressed.connect(func() -> void:
		plus_tard = true
		get_node("/root/Debug").noter("premiers_pas", "bouton « Plus tard » : cachés pour ce lancement, %d/%d faites" % [
			_faites.values().count(true), liste.de_depart().size()])
		_fermer())
	colonne.add_child(bouton)
	_placer()
	get_viewport().size_changed.connect(_placer)
	_lignes.minimum_size_changed.connect(_placer)  # une ligne de plus, un autre style
	# L'objectif de l'histoire arrive sous la minimap après nous : la zone grandit, on descend.
	var zone := get_tree().get_first_node_in_group("zone_minimap") as Control
	if zone != null:
		zone.item_rect_changed.connect(_placer)


# Sous la minimap et ses boutons, comme le panneau « À tester », sans jamais les couvrir ni
# descendre plus bas que l'écran : si la place manque, les lignes défilent, et « Plus tard » reste
# en vue dessous.
func _placer() -> void:
	if not is_inside_tree():  # la minimap bouge encore pendant que la carte se ferme
		return
	var zone := get_tree().get_first_node_in_group("zone_minimap") as Control
	_cadre.offset_top = (zone.get_global_rect().end.y + ECART) if zone != null else 220.0
	var contenu := _lignes.get_combined_minimum_size().y
	var autour := _cadre.get_combined_minimum_size().y - _defile.get_combined_minimum_size().y  # titre, bouton, marges
	var place := get_viewport().get_visible_rect().size.y - PLACE_DU_BAS - _cadre.offset_top - autour
	_defile.custom_minimum_size.y = clampf(place, minf(contenu, UNE_LIGNE), contenu)
	# Il ne prend la molette que s'il y a de quoi défiler ; sinon les clics passent au jeu.
	_defile.mouse_filter = Control.MOUSE_FILTER_PASS if contenu > place else Control.MOUSE_FILTER_IGNORE


func _premiere() -> String:
	for ligne in liste.de_depart():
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
	for ligne in liste.de_depart():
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
	_titre.text = "Premiers pas  %d/%d" % [faites, liste.de_depart().size()]
	_montrer_la_premiere.call_deferred()
	if faites == liste.de_depart().size():
		debug.noter("premiers_pas", "tous faits (%d) : la liste se ferme" % faites)
		_fermer()


# La ligne à faire se voit, même quand les lignes défilent.
func _montrer_la_premiere() -> void:
	if not is_inside_tree():
		return
	for ligne in liste.de_depart():
		if not liste.est_cochee(ligne["id"]) and _lignes.has_node(NodePath(String(ligne["id"]))):
			_defile.ensure_control_visible(_lignes.get_node(NodePath(String(ligne["id"]))))
			return


func _fermer() -> void:
	if _a_tester != null and is_instance_valid(_a_tester):
		_a_tester.visible = true
		get_node("/root/Debug").noter("premiers_pas", "panneau « À tester » de retour")
	queue_free()
