extends GridContainer
## =============================================================================
## grille_sac.gd — La grille du sac : toutes les cases, toujours, vides ou non
## =============================================================================
## Utilisable partout où l'on montre le sac (panneau du HUD, marchand) :
##     var grille = preload("res://scripts/grille_sac.gd").new()
##     grille.afficher(fournisseur.obtenir_inventaire(), 24)
##     grille.utilise.connect(...)  # clic droit sur un objet, avec sa clé
## Chaque objet : {nom, quantite, icone, cle, couleur, rarete, detail, recharge}
## (les cinq derniers facultatifs).

signal utilise(cle: String)

const CaseObjet := preload("res://scripts/case_objet.gd")
const TAILLE_CASE := Vector2(48, 48)


func _init() -> void:
	columns = 6
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)


func afficher(objets: Array, cases: int) -> void:
	for enfant in get_children():
		remove_child(enfant)
		enfant.queue_free()
	for objet in objets:
		add_child(_case(objet))
	while get_child_count() < cases:
		add_child(_case({}))


## La case d'un objet, icône et bord à la couleur de sa rareté ({} : case vide).
## Sert aussi au profil (hud.gd, panneau_equipement.gd), pour les objets équipés.
static func case_icone(objet: Dictionary) -> TextureRect:
	var icone := CaseObjet.new()
	var chemin := String(objet.get("icone", ""))
	if chemin != "" and ResourceLoader.exists(chemin):
		icone.texture = load(chemin) as Texture2D
	icone.custom_minimum_size = TAILLE_CASE
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not objet.is_empty():
		icone.couleur = Color(String(objet.get("couleur", "#ffffff")))
		icone.self_modulate = icone.couleur
		icone.recharge = objet.get("recharge", Callable())
	return icone


## [param titre], puis la rareté et le détail de l'objet quand il en a.
static func infobulle(titre: String, objet: Dictionary) -> String:
	var lignes: Array = [titre]
	for cle in ["rarete", "detail"]:
		if String(objet.get(cle, "")) != "":
			lignes.append(String(objet[cle]))
	return "\n".join(lignes)


# L'icône de l'objet, quantité en surimpression et nom en info-bulle ; sans
# icône utilisable, le nom en texte.
func _case(objet: Dictionary) -> Control:
	var nom := String(objet.get("nom", "?"))
	var quantite := int(objet.get("quantite", 0))
	var chemin := String(objet.get("icone", ""))
	var texture: Texture2D = null
	if chemin != "" and ResourceLoader.exists(chemin):
		texture = load(chemin) as Texture2D
	if texture == null and not objet.is_empty():
		var texte := Label.new()
		texte.text = "%s  x%d" % [nom, quantite]
		texte.custom_minimum_size = TAILLE_CASE
		texte.clip_text = true
		return texte

	var icone := case_icone(objet)
	if objet.is_empty():
		return icone
	icone.cle = String(objet.get("cle", ""))
	icone.utilise.connect(utilise.emit)
	icone.tooltip_text = infobulle("%s  x%d" % [nom, quantite], objet)

	var etiquette := Label.new()
	etiquette.text = "x%d" % quantite
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	etiquette.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	etiquette.add_theme_constant_override("outline_size", 4)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	icone.add_child(etiquette)
	etiquette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return icone
