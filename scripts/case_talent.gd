extends Button
## =============================================================================
## case_talent.gd — Une case de l'arbre : icône, nom, rang, effet et info-bulle
## =============================================================================
## Posée par panneau_talents.gd. Elle ne décide rien : elle montre ce que dit
## talents.gd et annonce les clics. Un sort appris se met dans la barre : voir pose_de_sort.gd.
## Un sort que ce héros savait avant l'arbre (Talents.perdus) porte « À reprendre », et
## son info-bulle dit comment.

## Clic gauche : mettre un point.
signal point_demande(id: String)
## Clic droit : reprendre un point, là où c'est permis.
signal reprise_demandee(id: String)
## Clic droit sur un sort appris, quand son point ne se reprend pas ici : choisir sa case.
signal pose_demandee(id_sort: String)
signal survol_change(id_sort: String, dessus: bool)
signal glissement_rate(id_sort: String, raison: String)

const FrappesTalents := preload("res://scripts/frappes_talents.gd")
const GrilleSac := preload("res://scripts/grille_sac.gd")
const TAILLE := Vector2(172, 78)
const COTE_ICONE := 20.0
const HAUT_DU_TEXTE := 23.0
const PALE := 0.45  # sauf si le thème en donne une (« pale » de « Talent », en %)
const OR := Color("#ffd75e")
const LIBRE := Color("#7fd46b")
const FERME := Color("#8a8a92")
const AUTRE_CHOIX := 0.7  # l'option d'à côté est prise : celle-ci se lit et se clique encore
## Le cadre de la case, dans le thème de l'interface.
const ASPECTS := {OR: &"TalentPris", LIBRE: &"TalentLibre", FERME: &"Talent"}

var _talents: RefCounted  # talents.gd
var _donnees: Dictionary
var _nom := Label.new()
var _effet := Label.new()
var _glisse := false

## Ce qu'on peut faire d'un sort appris, écrit par panneau_talents.gd.
var aide_du_sort := ""


func _init(talents: RefCounted, donnees: Dictionary) -> void:
	_talents = talents
	_donnees = donnees
	name = "Talent_" + String(donnees["id"])
	custom_minimum_size = TAILLE
	focus_mode = Control.FOCUS_NONE  # Espace saute, il ne dépense pas de point
	var icone := TextureRect.new()
	icone.texture = load(donnees["icone"])
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icone.position = Vector2(5, 3)
	icone.size = Vector2(COTE_ICONE, COTE_ICONE)
	add_child(icone)
	_nom.text = donnees["nom"]
	_nom.add_theme_font_size_override("font_size", 13)
	_nom.position = Vector2(29, 3)
	_nom.size = Vector2(TAILLE.x - 33, 18)
	_nom.clip_text = true
	_nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nom)
	_effet.name = "Effet"
	_effet.add_theme_font_size_override("font_size", 12)
	_effet.add_theme_constant_override("line_spacing", -4)
	_effet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effet.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_effet.position = Vector2(6, HAUT_DU_TEXTE)
	_effet.size = Vector2(TAILLE.x - 12, TAILLE.y - HAUT_DU_TEXTE - 2)
	_effet.modulate.a = 0.85
	_effet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_effet)
	tooltip_text = _nom.text  # le texte complet vient de _get_tooltip
	pressed.connect(func() -> void: point_demande.emit(_donnees["id"]))
	mouse_entered.connect(func() -> void: survol_change.emit(sort_a_poser(), true))
	mouse_exited.connect(func() -> void: survol_change.emit(sort_a_poser(), false))


## Le sort que ce talent a donné, "" : aucun, ou pas encore appris.
func sort_a_poser() -> String:
	if not _donnees.has("debloque") or _talents.rang(_donnees["id"]) == 0 or not Catalogue.systeme_actif("deplacer_sorts"):
		return ""
	return _donnees["debloque"]


func rafraichir() -> void:
	var id: String = _donnees["id"]
	var pris: bool = _talents.rang(id) > 0
	var couleur := FERME
	if pris:
		couleur = OR
	elif _a_reprendre() or _talents.refus(id) == "" and _talents.pris_a_la_place(id) == "":
		couleur = LIBRE
	_nom.add_theme_color_override("font_color", couleur if couleur != FERME else Color.WHITE)
	_effet.text = ("Bientôt. " if not _talents.est_pret(_donnees) else "À reprendre. " if _a_reprendre() else "") + _donnees["effet"]
	theme_type_variation = ASPECTS[couleur]
	# Pâle : rien à y faire pour l'instant. Un point déjà mis reste lisible.
	modulate.a = 1.0 if couleur != FERME else AUTRE_CHOIX if _talents.pris_a_la_place(id) != "" else paleur(self)
	if is_hovered():  # appris sous la souris : la touche marche tout de suite
		survol_change.emit(sort_a_poser(), true)


static func paleur(ou: Control) -> float:
	return ou.get_theme_constant("pale", "Talent") / 100.0 if ou.has_theme_constant("pale", "Talent") else PALE


func _gui_input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton and evenement.pressed \
			and evenement.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		if sort_a_poser() != "" and _talents.refus_de_reprise(_donnees["id"]) != "":
			pose_demandee.emit(sort_a_poser())
		else:
			reprise_demandee.emit(_donnees["id"])


# Relue à chaque ouverture : toujours l'état du moment.
func _get_tooltip(_position: Vector2) -> String:
	var id: String = _donnees["id"]
	var lignes: Array = [_donnees["nom"]] + _arme_demandee() + [_donnees["effet"]]
	if _a_reprendre():
		lignes.append("Tu savais ce sort : mets un point ici pour le reprendre.")
	var refus: String = _talents.refus(id)
	var autre: String = _talents.pris_a_la_place(id)
	if refus != "":
		lignes.append(refus)
	elif autre != "":
		lignes.append("Clic gauche : le prendre à la place de « %s », sans autre point" % _talents.talent(autre)["nom"])
	else:
		lignes.append("Clic gauche : mettre un point")
	if sort_a_poser() != "":
		lignes.append(aide_du_sort)
	if _talents.refus_de_reprise(id) == "":
		lignes.append("Clic droit : reprendre un point")
	return "\n".join(lignes)


func _a_reprendre() -> bool:
	return _donnees in _talents.talents_perdus()


# Le sort de ce talent demande une arme en main, quelle que soit la branche.
func _arme_demandee() -> Array:
	var demande: String = Catalogue.obtenir_capacite(_donnees.get("debloque", "")).get("demande_arme", "")
	return [FrappesTalents.REFUS[demande]] if FrappesTalents.REFUS.has(demande) else []


# Même contenu qu'une case de la barre de sorts : elle sait le recevoir.
func _get_drag_data(_position: Vector2) -> Variant:
	if sort_a_poser() == "":
		if _donnees.has("debloque"):
			glissement_rate.emit(_donnees["debloque"], "pas encore appris")
		return null
	set_drag_preview(GrilleSac.case_icone(_donnees))
	_glisse = true
	return {"sort": _donnees["debloque"]}


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END:
		if _glisse and not is_drag_successful():
			glissement_rate.emit(_donnees["debloque"], "lâché hors de la barre")
		_glisse = false
