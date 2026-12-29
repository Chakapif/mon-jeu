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
const TAILLE := Vector2(362, 46)
const LARGEUR_DU_RANG := 74.0
const COTE_ICONE := 28.0
const PALE := 0.45  # sauf si le thème en donne une (« pale » de « Talent », en %)
const OR := Color("#ffd75e")
const LIBRE := Color("#7fd46b")
const FERME := Color("#8a8a92")
## Le cadre de la case, dans le thème de l'interface.
const ASPECTS := {OR: &"TalentPris", LIBRE: &"TalentLibre", FERME: &"Talent"}

var _talents: RefCounted  # talents.gd
var _donnees: Dictionary
var _nom := Label.new()
var _rang := Label.new()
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
	icone.position = Vector2(5, (TAILLE.y - COTE_ICONE) / 2.0)
	icone.size = Vector2(COTE_ICONE, COTE_ICONE)
	add_child(icone)
	_nom.text = donnees["nom"]
	_nom.add_theme_font_size_override("font_size", 13)
	_nom.position = Vector2(40, 0)
	_nom.size = Vector2(TAILLE.x - 44 - LARGEUR_DU_RANG, 17)
	_nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nom)
	_rang.add_theme_font_size_override("font_size", 11)
	_rang.position = Vector2(TAILLE.x - LARGEUR_DU_RANG - 6, 1)
	_rang.size = Vector2(LARGEUR_DU_RANG, 15)
	_rang.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rang.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rang)
	# Deux lignes au plus ; l'info-bulle dit toujours tout.
	_effet.name = "Effet"
	_effet.add_theme_font_size_override("font_size", 11)
	_effet.add_theme_constant_override("line_spacing", -3)
	_effet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_effet.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_effet.max_lines_visible = 2
	_effet.position = Vector2(40, 16)
	_effet.size = Vector2(TAILLE.x - 46, 28)
	_effet.modulate.a = 0.8
	_effet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_effet)
	tooltip_text = _nom.text  # le texte complet vient de _get_tooltip
	pressed.connect(func() -> void: point_demande.emit(_donnees["id"]))
	mouse_entered.connect(func() -> void: survol_change.emit(sort_a_poser(), true))
	mouse_exited.connect(func() -> void: survol_change.emit(sort_a_poser(), false))


## Le sort que ce talent a donné, "" : aucun, pas encore appris, ou sa branche dort.
func sort_a_poser() -> String:
	if not _donnees.has("debloque") or _talents.rang(_donnees["id"]) == 0 \
			or not _talents.est_eveillee(_donnees["branche"]) or not Catalogue.systeme_actif("deplacer_sorts"):
		return ""
	return _donnees["debloque"]


func rafraichir() -> void:
	var id: String = _donnees["id"]
	var pris: int = _talents.rang(id)
	var eveillee: bool = _talents.est_eveillee(_donnees["branche"])
	if not _talents.est_pret(_donnees):
		_rang.text = "Bientôt"
	else:
		_rang.text = "À reprendre" if _a_reprendre() else "%d / %d" % [pris, _talents.rang_max(_donnees)]
	var couleur := FERME
	if pris > 0:
		couleur = OR
	elif _talents.refus(id) == "" or _a_reprendre():
		couleur = LIBRE
	_rang.add_theme_color_override("font_color", couleur)
	_effet.text = _talents.texte_effet(_donnees, maxi(pris, 1))
	theme_type_variation = ASPECTS[couleur]
	# Pâle : rien à y faire pour l'instant. Un point déjà mis reste lisible.
	modulate.a = 1.0 if _a_reprendre() or eveillee and (pris > 0 or couleur == LIBRE) else paleur(self)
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
	var pris: int = _talents.rang(id)
	var maximum: int = _talents.rang_max(_donnees)
	var lignes: Array = [_donnees["nom"]] + _arme_demandee()
	if maximum == 1 or not _talents.est_pret(_donnees):
		lignes.append(_talents.texte_effet(_donnees, 1))
	else:
		if pris > 0:
			lignes.append("Maintenant : " + _talents.texte_effet(_donnees, pris))
		if pris < maximum:
			lignes.append("Avec un point de plus : " + _talents.texte_effet(_donnees, pris + 1))
	if _a_reprendre():
		lignes.append("Tu savais ce sort : mets un point ici pour le reprendre.")
		var tenue: String = _talents.branche(_donnees["branche"]).get("tenue", "")
		if tenue != "" and attend_une_place(tenue):
			lignes.append("Ton sac est plein : « %s » attend une place. Libère une case, puis rouvre la partie."
				% _talents.nom_de_la_tenue(_donnees["branche"]))
	var refus: String = _talents.refus(id)
	lignes.append("Clic gauche : mettre un point" if refus == "" else refus)
	if sort_a_poser() != "":
		lignes.append(aide_du_sort)
	if pris > 0 and _talents.refus_de_reprise(id) == "":
		lignes.append("Clic droit : reprendre un point")
	return "\n".join(lignes)


func _a_reprendre() -> bool:
	return _donnees in _talents.talents_perdus()


# Le sort de ce talent demande une arme en main, quelle que soit la branche.
func _arme_demandee() -> Array:
	var demande: String = Catalogue.obtenir_capacite(_donnees.get("debloque", "")).get("demande_arme", "")
	return [FrappesTalents.REFUS[demande]] if FrappesTalents.REFUS.has(demande) else []


## Vrai si [param tenue], donnée au départ (butin_joueur.gd), n'a pas encore été reçue et
## qu'elle compte : elle réveille sa branche.
static func attend_une_place(tenue: String) -> bool:
	if Catalogue.arbre_talents().get("toutes_les_branches", false):
		return false
	var joueur := (Engine.get_main_loop() as SceneTree).root.get_node("Joueur")
	return not (joueur.cadeaux != null and joueur.cadeaux.has(tenue)) \
		and not joueur.inventaire.vers_dictionnaire().keys().any(
			func(cle: String) -> bool: return cle.get_slice(":", 0) == tenue)


# Même contenu qu'une case de la barre de sorts : elle sait le recevoir.
func _get_drag_data(_position: Vector2) -> Variant:
	if sort_a_poser() == "":
		if _donnees.has("debloque"):
			glissement_rate.emit(_donnees["debloque"], "pas encore appris" if _talents.rang(_donnees["id"]) == 0 else "sa branche dort")
		return null
	set_drag_preview(GrilleSac.case_icone(_donnees))
	_glisse = true
	return {"sort": _donnees["debloque"]}


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_DRAG_END:
		if _glisse and not is_drag_successful():
			glissement_rate.emit(_donnees["debloque"], "lâché hors de la barre")
		_glisse = false
