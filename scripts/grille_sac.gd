extends GridContainer
## =============================================================================
## grille_sac.gd — La grille du sac : toutes les cases, toujours, vides ou non
## =============================================================================
## Utilisable partout où l'on montre le sac (panneau du HUD, marchand) :
##     var grille = preload("res://scripts/grille_sac.gd").new()
##     grille.afficher(fournisseur.obtenir_inventaire(), 24)
##     grille.utilise.connect(...)  # clic droit sur un objet, avec sa clé
## Chaque objet : {nom, quantite, icone, cle, couleur, rarete, detail, recharge}
## (les cinq derniers facultatifs), {} pour une case vide.
##
## RANGER À LA SOURIS : donner l'Inventaire montré à relier(), et afficher ses
## cases() dans l'ordre. Une case se glisse alors sur une autre, de cette grille
## ou d'une autre grille reliée (sac et coffre). Le glisser-déposer est celui de
## Godot (case_objet.gd), le déplacement est fait par l'Inventaire.

signal utilise(cle: String)
## Clic droit aussi : la case, quand la pile précise compte.
signal case_choisie(rang: int)
## Un déplacement refusé, et pourquoi.
signal refuse(raison: String)

const CaseObjet := preload("res://scripts/case_objet.gd")
const TAILLE_CASE := Vector2(48, 48)
## Coin d'une case, selon Caracteristiques.avis() : rien ne baisserait, ou une chose
## monterait et une autre baisserait.
const SIGNES := {"mieux": ["▲", Color(0.45, 0.95, 0.45)], "autre": ["≠", Color(1.0, 0.85, 0.4)]}

var taille := TAILLE_CASE
## Vrai si les objets d'ici peuvent aller dans la barre d'objets, qui se sert
## dans le sac.
var vers_barre := true

var _inventaire: Inventaire  # null : la grille ne fait que montrer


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
	for rang in get_child_count():
		var case := get_child(rang) as CaseObjet
		if case != null:
			case.grille = self
			case.rang = rang


## [param inventaire] : celui que la grille montre, ou null.
func relier(inventaire: Inventaire) -> void:
	_inventaire = inventaire


## Ce qu'emporte le glissement d'une case. "objet" est lu par la barre d'objets.
func prise(rang: int, cle: String) -> Dictionary:
	var donnees := {}
	if vers_barre:
		donnees["objet"] = cle
	if _inventaire != null:
		donnees.merge({"cle": cle, "rang": rang, "inventaire": _inventaire})
	return donnees


func peut_poser(donnees: Variant) -> bool:
	return _inventaire != null and donnees is Dictionary and donnees.get("inventaire") is Inventaire \
		and (donnees["inventaire"] != _inventaire or _inventaire.se_range())


func poser(donnees: Dictionary, rang: int) -> void:
	var depuis: Inventaire = donnees["inventaire"]
	var piles := depuis.cases()
	# Bu, vendu ou perdu pendant le glissement : il n'y a plus rien à poser.
	if donnees["rang"] >= piles.size() or piles[donnees["rang"]].get("cle") != donnees["cle"]:
		return
	var refus := depuis.deplacer(donnees["rang"], _inventaire, rang)
	if refus != "":
		refuse.emit(refus)
	else:
		get_node("/root/Sauvegarde").demander_sauvegarde()
		# Du sac au coffre et retour : fenetre_coffre.gd. Dans le coffre : rien.
		if depuis == _inventaire and depuis == get_node("/root/Joueur").inventaire:
			get_node("/root/Debug").noter("butin", "déplacé : %s, case %d -> case %d" % [
				donnees["cle"], donnees["rang"] + 1, rang + 1])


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
	if SIGNES.has(objet.get("avis", "")):
		var signe := Label.new()
		signe.name = "Avis"
		signe.text = SIGNES[objet["avis"]][0]
		signe.add_theme_color_override("font_color", SIGNES[objet["avis"]][1])
		signe.add_theme_constant_override("outline_size", 6)
		signe.add_theme_color_override("font_outline_color", Color.BLACK)
		signe.position = Vector2(3.0, -4.0)
		icone.add_child(signe)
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
	if texture == null and not objet.is_empty() and _inventaire == null:
		var texte := Label.new()
		texte.text = "%s  x%d" % [nom, quantite]
		texte.custom_minimum_size = TAILLE_CASE
		texte.clip_text = true
		return texte

	var icone := case_icone(objet)
	icone.custom_minimum_size = taille
	if objet.is_empty():
		return icone
	icone.cle = String(objet.get("cle", ""))
	icone.utilise.connect(_sur_clic_droit.bind(icone))
	icone.tooltip_text = infobulle("%s  x%d" % [nom, quantite], objet)

	var etiquette := Label.new()
	etiquette.text = "x%d" % quantite
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	etiquette.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	etiquette.add_theme_constant_override("outline_size", 4)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	icone.add_child(etiquette)
	etiquette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if texture == null:
		etiquette.text = nom
		etiquette.clip_text = true
	return icone


func _sur_clic_droit(cle: String, case: CaseObjet) -> void:
	utilise.emit(cle)
	case_choisie.emit(case.rang)
