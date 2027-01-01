class_name EmplacementSort
extends Button
## =========================================================================
## emplacement_sort.gd — Un emplacement de la barre de sorts (bas de l'écran)
## =========================================================================
## Affiche le sort assigné à cet emplacement (ou "Vide"). La structure
## prévoit déjà une place pour un coût en mana et un temps de recharge, même
## si rien ne se recharge encore réellement pour l'instant (aucun système de
## sorts n'existe) : voir definir_sort() et le format attendu dans
## fournisseur_donnees_personnage.gd (méthode obtenir_sorts()).

const VoileRecharge := preload("res://scripts/voile_recharge.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")

## Émis quand on déclenche cet emplacement (clic souris OU touche clavier
## correspondante côté HUD), seulement s'il contient un sort. Le HUD relaie
## ceci via son propre signal `sort_demande(index)` : un futur système de
## sorts n'a qu'à s'abonner à hud.sort_demande pour savoir qu'un lancer a
## été demandé.
signal sort_declenche(emplacement: EmplacementSort)

## Émis quand le sort d'une autre case vient d'être lâché sur celle-ci.
signal sort_pose(id_sort: String, emplacement: EmplacementSort)

## Émis au clic droit sur une case pleine.
signal vidage_demande(emplacement: EmplacementSort)

## Émis quand le sort de cette case a été lâché ailleurs que dans la barre.
signal glissement_rate(id_sort: String)

const CercleDuTemps := preload("res://scripts/cercle_du_temps.gd")
const GrilleSac := preload("res://scripts/grille_sac.gd")
## Opacité de la case dont le sort est au bout de la souris.
const PALE := 0.35
const LISERE := Color(1.0, 0.8, 0.25)
const DUREE_ECLAT := 0.3

## Index dans la barre de sorts, à partir de 0 (0 = touche 1).
@export var index_emplacement: int = 0

## Dernières données reçues via definir_sort() ; voir le format documenté
## dans obtenir_sorts(). Dictionnaire vide = emplacement vide.
var sort_actuel: Dictionary = {}

## Voile de recharge et temps restant. Créés ici : toute case qui porte ce
## script les a, sans rien ajouter dans la scène.
var voile: VoileRecharge
var etiquette_recharge: Label
var cercle: CercleDuTemps  # null tant qu'elle n'a jamais été allumée
var _motifs := {}  # pourquoi la case brille
var _glisse := ""  # le sort de cette case, au bout de la souris
var _eclat: Tween

@onready var image_icone: TextureRect = $Icone
@onready var etiquette_numero: Label = $EtiquetteNumero
@onready var etiquette_nom: Label = $EtiquetteNom
@onready var etiquette_info: Label = $EtiquetteInfo

func _ready() -> void:
	pressed.connect(declencher)
	_ecrire_la_touche("")
	var touches := get_node_or_null("/root/Touches")
	if touches != null:
		touches.changees.connect(_ecrire_la_touche)
	_creer_voile()
	_rafraichir_affichage()

# La touche de la case, celle du joueur (Options, Touches), écrite comme sur son clavier.
func _ecrire_la_touche(_action: String) -> void:
	etiquette_numero.text = NomsDeTouches.de_la_case(index_emplacement)

func _creer_voile() -> void:
	# Une case obtenue par duplicate() arrive avec les nœuds de son modèle.
	var copie := get_node_or_null("Voile")
	if copie != null:
		remove_child(copie)
		copie.free()

	voile = VoileRecharge.new(18)
	add_child(voile)
	# Au-dessus de l'icône, sous les textes.
	move_child(voile, image_icone.get_index() + 1)
	etiquette_recharge = voile.etiquette
	# Même zone que l'icône : le coût reste lisible dessous.
	etiquette_recharge.offset_bottom = image_icone.offset_bottom


## Assigne (ou vide) le sort affiché par cet emplacement.
## `donnees` suit le format de obtenir_sorts() : {} pour un emplacement vide,
## sinon { "nom", "cout_mana", "temps_recharge", "temps_recharge_restant" },
## plus "id" si le sort peut changer de case à la souris, et "icone" (chemin
## d'une image) si le sort en a une. Avec une icône, le nom passe en info-bulle :
## il ne tient pas avec elle dans la case.
func definir_sort(donnees: Dictionary) -> void:
	sort_actuel = donnees
	_rafraichir_affichage()

## Un liseré autour de la case, tant qu'il reste une raison de briller. Il a la couleur de
## la dernière.
func briller(oui: bool, motif := "pret", teinte := LISERE) -> void:
	if oui:
		_motifs[motif] = teinte
	else:
		_motifs.erase(motif)
	oui = not _motifs.is_empty()
	var lisere := get_node_or_null("Lisere") as Panel
	if lisere == null:
		if not oui:
			return
		lisere = Panel.new()
		lisere.name = "Lisere"
		lisere.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cadre := StyleBoxFlat.new()
		cadre.draw_center = false
		cadre.set_border_width_all(4)
		cadre.set_corner_radius_all(6)
		lisere.add_theme_stylebox_override("panel", cadre)
		add_child(lisere)
		lisere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lisere.visible = oui
	if oui:
		(lisere.get_theme_stylebox("panel") as StyleBoxFlat).border_color = _motifs.values()[-1]

## Allumée pour un temps (quatre_coups.gd) : elle brille, et un cercle montre la
## [param part] qu'il en reste, de 1 à 0. 0 : éteinte.
func montrer_le_temps(part: float) -> void:
	if cercle == null:
		if part <= 0.0:
			return
		cercle = CercleDuTemps.new()
		add_child(cercle)
		cercle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cercle.offset_bottom = image_icone.offset_bottom  # le coût reste lisible dessous
	if cercle.visible != (part > 0.0):
		briller(part > 0.0, "quatre_coups")
	cercle.part = part


## Brille un instant, pour qu'on voie sa recharge avancer d'un coup.
func eclairer() -> void:
	if _eclat != null:
		_eclat.kill()
	briller(true, "avance")
	_eclat = create_tween()
	_eclat.tween_interval(DUREE_ECLAT)
	_eclat.tween_callback(briller.bind(false, "avance"))


## Temps de recharge restant, en secondes (0 = prête).
func definir_recharge(restant: float) -> void:
	if sort_actuel.is_empty():
		return
	sort_actuel["temps_recharge_restant"] = restant
	_rafraichir_affichage()

func _rafraichir_affichage() -> void:
	if etiquette_nom == null:
		return
	var chemin := String(sort_actuel.get("icone", ""))
	image_icone.texture = load(chemin) if chemin != "" else null
	# « a_reprendre » : la case garde la place d'un sort rendu, grisée ; elle ne lance rien.
	var a_reprendre := sort_actuel.has("a_reprendre")
	image_icone.modulate = Color(0.45, 0.45, 0.45, 0.6) if a_reprendre else Color.WHITE
	disabled = sort_actuel.is_empty() or a_reprendre
	voile.definir(float(sort_actuel.get("temps_recharge_restant", 0.0)),
		float(sort_actuel.get("temps_recharge", 0.0)))
	if sort_actuel.is_empty():
		etiquette_nom.visible = true
		etiquette_nom.text = "Vide"
		etiquette_info.text = ""
		tooltip_text = ""
		return
	etiquette_nom.text = String(sort_actuel.get("nom", "?"))
	etiquette_nom.visible = image_icone.texture == null
	tooltip_text = etiquette_nom.text
	# « prix » : ce qu'il coûte vraiment, quand ce n'est pas de la mana (data/facons/).
	var prix := str(sort_actuel.get("prix", ""))
	etiquette_info.text = "À reprendre" if a_reprendre else prix if prix != "" else "%d mana" % int(sort_actuel.get("cout_mana", 0))

## Déclenche l'emplacement (no-op si vide). Appelé par le clic (signal
## `pressed`) et par le raccourci clavier correspondant (touches 1 à 4,
## gérées par hud.gd).
func declencher() -> void:
	if sort_actuel.is_empty() or sort_actuel.has("a_reprendre"):
		return
	sort_declenche.emit(self)


# Glisser-déposer de Godot, même geste que dans le sac. Dès qu'il commence,
# Godot annule l'appui sur le bouton : un glisser ne lance jamais le sort.
func _get_drag_data(_position: Vector2) -> Variant:
	if not sort_actuel.has("id") or not Catalogue.systeme_actif("deplacer_sorts"):
		return null
	set_drag_preview(GrilleSac.case_icone(sort_actuel))
	_glisse = sort_actuel["id"]
	modulate.a = PALE
	return {"sort": sort_actuel["id"]}


func _can_drop_data(_position: Vector2, donnees: Variant) -> bool:
	return donnees is Dictionary and donnees.has("sort")


func _drop_data(_position: Vector2, donnees: Variant) -> void:
	sort_pose.emit(String(donnees["sort"]), self)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END:
		modulate.a = 1.0
		if _glisse != "" and not is_drag_successful():
			glissement_rate.emit(_glisse)
		_glisse = ""


func _gui_input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton and evenement.pressed and evenement.button_index == MOUSE_BUTTON_RIGHT \
			and not sort_actuel.is_empty() and not sort_actuel.has("a_reprendre"):
		accept_event()
		vidage_demande.emit(self)


# Avec les styles, l'info-bulle a plusieurs lignes : le nom du sort en grand et en
# doré, le reste dessous. null : celle de Godot.
func _make_custom_tooltip(texte: String) -> Object:
	if not Styles.actif():
		return null
	var bulle := VBoxContainer.new()
	var nom := Label.new()
	nom.text = texte.get_slice("\n", 0)
	nom.add_theme_font_size_override("font_size", 20)
	nom.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	bulle.add_child(nom)
	if texte.contains("\n"):
		var suite := Label.new()
		suite.text = texte.substr(texte.find("\n") + 1)
		suite.add_theme_font_size_override("font_size", 16)
		bulle.add_child(suite)
	return bulle


func _get_tooltip(_position: Vector2) -> String:
	var detail: Callable = sort_actuel.get("detail", Callable())
	var lignes: String = detail.call() if detail.is_valid() else ""
	return tooltip_text if lignes == "" else tooltip_text + "\n" + lignes
