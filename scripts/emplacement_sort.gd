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

## Émis quand on déclenche cet emplacement (clic souris OU touche clavier
## correspondante côté HUD), seulement s'il contient un sort. Le HUD relaie
## ceci via son propre signal `sort_demande(index)` : un futur système de
## sorts n'a qu'à s'abonner à hud.sort_demande pour savoir qu'un lancer a
## été demandé.
signal sort_declenche(emplacement: EmplacementSort)

## Émis quand le sort d'une autre case vient d'être lâché sur celle-ci.
signal sort_pose(id_sort: String, emplacement: EmplacementSort)

const GrilleSac := preload("res://scripts/grille_sac.gd")
## Opacité de la case dont le sort est au bout de la souris.
const PALE := 0.35

## Index dans la barre de sorts, à partir de 0 (0 = touche 1).
@export var index_emplacement: int = 0

## Dernières données reçues via definir_sort() ; voir le format documenté
## dans obtenir_sorts(). Dictionnaire vide = emplacement vide.
var sort_actuel: Dictionary = {}

## Voile de recharge et temps restant. Créés ici : toute case qui porte ce
## script les a, sans rien ajouter dans la scène.
var voile: TextureProgressBar
var etiquette_recharge: Label

@onready var image_icone: TextureRect = $Icone
@onready var etiquette_numero: Label = $EtiquetteNumero
@onready var etiquette_nom: Label = $EtiquetteNom
@onready var etiquette_info: Label = $EtiquetteInfo

func _ready() -> void:
	pressed.connect(declencher)
	etiquette_numero.text = str(index_emplacement + 1)
	_creer_voile()
	_rafraichir_affichage()

func _creer_voile() -> void:
	# Une case obtenue par duplicate() arrive avec les nœuds de son modèle.
	for nom in ["Voile", "EtiquetteRecharge"]:
		var copie := get_node_or_null(nom)
		if copie != null:
			remove_child(copie)
			copie.free()

	var noir := GradientTexture2D.new()
	noir.gradient = Gradient.new()
	noir.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	noir.gradient.offsets = PackedFloat32Array([0.0, 1.0])

	voile = TextureProgressBar.new()
	voile.name = "Voile"
	voile.texture_progress = noir
	voile.tint_progress = Color(0, 0, 0, 0.7)
	voile.fill_mode = TextureProgressBar.FILL_COUNTER_CLOCKWISE
	voile.nine_patch_stretch = true
	voile.step = 0.0
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(voile)
	voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Au-dessus de l'icône, sous les textes.
	move_child(voile, image_icone.get_index() + 1)

	etiquette_recharge = Label.new()
	etiquette_recharge.name = "EtiquetteRecharge"
	etiquette_recharge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette_recharge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiquette_recharge.add_theme_font_size_override("font_size", 18)
	etiquette_recharge.add_theme_color_override("font_outline_color", Color.BLACK)
	etiquette_recharge.add_theme_constant_override("outline_size", 5)
	add_child(etiquette_recharge)
	etiquette_recharge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	disabled = sort_actuel.is_empty()
	var restant := float(sort_actuel.get("temps_recharge_restant", 0.0))
	voile.max_value = maxf(float(sort_actuel.get("temps_recharge", 0.0)), restant)
	voile.value = restant
	voile.visible = restant > 0.0
	# Arrondi au-dessus : jamais « 0s » tant que la case n'est pas prête.
	etiquette_recharge.text = "%ds" % ceili(restant) if restant > 0.0 else ""
	if sort_actuel.is_empty():
		etiquette_nom.visible = true
		etiquette_nom.text = "Vide"
		etiquette_info.text = ""
		tooltip_text = ""
		return
	etiquette_nom.text = String(sort_actuel.get("nom", "?"))
	etiquette_nom.visible = image_icone.texture == null
	tooltip_text = etiquette_nom.text
	etiquette_info.text = "%d mana" % int(sort_actuel.get("cout_mana", 0))

## Déclenche l'emplacement (no-op si vide). Appelé par le clic (signal
## `pressed`) et par le raccourci clavier correspondant (touches 1 à 4,
## gérées par hud.gd).
func declencher() -> void:
	if sort_actuel.is_empty():
		return
	sort_declenche.emit(self)


# Glisser-déposer de Godot, même geste que dans le sac. Dès qu'il commence,
# Godot annule l'appui sur le bouton : un glisser ne lance jamais le sort.
func _get_drag_data(_position: Vector2) -> Variant:
	if not sort_actuel.has("id") or not Catalogue.systeme_actif("deplacer_sorts"):
		return null
	set_drag_preview(GrilleSac.case_icone(sort_actuel))
	modulate.a = PALE
	return {"sort": sort_actuel["id"]}


func _can_drop_data(_position: Vector2, donnees: Variant) -> bool:
	return donnees is Dictionary and donnees.has("sort")


func _drop_data(_position: Vector2, donnees: Variant) -> void:
	sort_pose.emit(String(donnees["sort"]), self)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END:
		modulate.a = 1.0


func _get_tooltip(_position: Vector2) -> String:
	var detail: Callable = sort_actuel.get("detail", Callable())
	var lignes: String = detail.call() if detail.is_valid() else ""
	return tooltip_text if lignes == "" else tooltip_text + "\n" + lignes
