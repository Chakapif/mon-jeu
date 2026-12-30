extends GridContainer
## =============================================================================
## grille_sac.gd — La grille du sac : toutes les cases, toujours, vides ou non
## =============================================================================
## Utilisable partout où l'on montre le sac (panneau du HUD, marchand) :
##     var grille = preload("res://scripts/grille_sac.gd").new()
##     grille.afficher(fournisseur.obtenir_inventaire(), 24)
##     grille.utilise.connect(...)  # clic droit sur un objet, avec sa clé
## Appelée de nouveau, elle ne refait que les cases qui changent.
## Chaque objet : {nom, quantite, icone, cle, couleur, rarete, detail, recharge,
## protege, cadre} (les sept derniers facultatifs), {} pour une case vide. "protege" : un
## cadenas dit qu'il ne se vend pas.
##
## RANGER À LA SOURIS : donner l'Inventaire montré à relier(), et afficher ses
## cases() dans l'ordre. Une case se glisse alors sur une autre, de cette grille
## ou d'une autre grille reliée (sac et coffre). Le glisser-déposer est celui de
## Godot (case_objet.gd), le déplacement est fait par l'Inventaire.

signal utilise(cle: String)
## Maj + clic droit, si « protege_avec_maj » : le protéger de la vente, ou non.
signal protection_demandee(cle: String)
## Clic droit aussi : la case, quand la pile précise compte.
signal case_choisie(rang: int)
## Un déplacement refusé, et pourquoi.
signal refuse(raison: String)

const CaseObjet := preload("res://scripts/case_objet.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const TAILLE_CASE := Vector2(48, 48)
## Quatre lignes : six colonnes jusqu'à 24 cases, huit pour un sac plus grand.
const COLONNES := 6
const COLONNES_GRAND_SAC := 8
const CASES_PETIT_SAC := 24
const CADENAS := preload("res://assets/icones/interface/cadenas.svg")
const TAILLE_CADENAS := 14
## Coin d'une case, selon Caracteristiques.avis() : rien ne baisserait, ou une chose
## monterait et une autre baisserait.
const SIGNES := {"mieux": ["▲", Color(0.45, 0.95, 0.45)], "autre": ["≠", Color(1.0, 0.85, 0.4)]}

var taille := TAILLE_CASE
## Vrai si les objets d'ici peuvent aller dans la barre d'objets, qui se sert
## dans le sac.
var vers_barre := true
## Faux : elle garde ses « columns », quel que soit le nombre de cases.
var s_elargit := true
var protege_avec_maj := false

var _inventaire: Inventaire  # null : la grille ne fait que montrer
var _montres: Array = []     # ce que montre chaque case


func _init() -> void:
	columns = COLONNES
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)


func afficher(objets: Array, cases: int) -> void:
	if s_elargit:
		columns = colonnes_pour(cases)
	var voulus := objets.duplicate()
	while voulus.size() < cases:
		voulus.append({})
	for rang in voulus.size():
		if rang < _montres.size():
			if _montres[rang] == voulus[rang]:
				continue
			_enlever(rang)
		var nouvelle := _case(voulus[rang])
		add_child(nouvelle)
		move_child(nouvelle, rang)
		var case := nouvelle as CaseObjet
		if case != null:
			case.grille = self
			case.rang = rang
	while get_child_count() > voulus.size():
		_enlever(get_child_count() - 1)
	_montres = voulus


static func colonnes_pour(cases: int) -> int:
	return COLONNES_GRAND_SAC if cases > CASES_PETIT_SAC else COLONNES


## « x3 » ; rien pour un seul exemplaire quand le sac est grand (carte d'essai) : l'icône suffit.
## Avec un petit sac, « x1 » reste écrit, comme avant.
static func nombre_a_dire(quantite: int) -> String:
	var grand := int(Catalogue.reglages_butin().get("cases_sac", 0)) > CASES_PETIT_SAC
	return "" if grand and quantite == 1 else "x%d" % quantite


func _enlever(rang: int) -> void:
	var case := get_child(rang)
	remove_child(case)
	case.queue_free()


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
		if ObjetsRealistes.est_une_photo(chemin):
			icone.photo = true
		else:
			icone.self_modulate = icone.couleur
		icone.recharge = objet.get("recharge", Callable())
		icone.dore = String(objet.get("cadre", ""))
	if SIGNES.has(objet.get("avis", "")):
		var signe := Label.new()
		signe.name = "Avis"
		signe.text = SIGNES[objet["avis"]][0]
		signe.add_theme_color_override("font_color", SIGNES[objet["avis"]][1])
		signe.add_theme_constant_override("outline_size", 6)
		signe.add_theme_color_override("font_outline_color", Color.BLACK)
		signe.position = Vector2(TAILLE_CASE.x - 19.0, -4.0)  # le cadenas est à gauche
		icone.add_child(signe)
	return icone


## [param titre], puis la rareté et le détail de l'objet quand il en a.
static func infobulle(titre: String, objet: Dictionary) -> String:
	var lignes: Array = [titre]
	for cle in ["rarete", "detail"]:
		if String(objet.get(cle, "")) != "":
			lignes.append(String(objet[cle]))
	return "\n".join(lignes)


## À poser sur ce qui contient des info-bulles : un fond presque opaque. Avec les
## styles, elles passent par-dessus la jauge et les cartes et ne se lisaient plus.
## null ailleurs : le fond de Godot.
static func theme_des_infobulles() -> Theme:
	if not Styles.actif():
		return null
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.06, 0.06, 0.09, 0.95)
	fond.border_color = Color(0.45, 0.38, 0.2)
	fond.set_border_width_all(1)
	fond.set_corner_radius_all(4)
	fond.set_content_margin_all(10)
	var theme := Theme.new()
	theme.set_stylebox("panel", "TooltipPanel", fond)
	return theme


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
	icone.protection_demandee.connect(protection_demandee.emit)
	var nombre := nombre_a_dire(quantite)
	icone.tooltip_text = infobulle(nom if nombre == "" else "%s  %s" % [nom, nombre], objet)

	var etiquette := Label.new()
	etiquette.text = nombre
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	etiquette.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	etiquette.add_theme_constant_override("outline_size", 4)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	icone.add_child(etiquette)
	etiquette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if texture == null:
		etiquette.text = nom
		etiquette.clip_text = true
	if objet.get("protege", false):
		icone.add_child(_cadenas())
		icone.tooltip_text += "\nProtégé de la vente"
	return icone


# En haut à gauche, sur fond sombre : lisible sur toutes les couleurs de rareté.
static func _cadenas() -> Control:
	var fond := PanelContainer.new()
	fond.name = "Cadenas"
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.8)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(2)
	fond.add_theme_stylebox_override("panel", style)
	var dessin := TextureRect.new()
	dessin.texture = CADENAS
	dessin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dessin.custom_minimum_size = Vector2.ONE * TAILLE_CADENAS
	dessin.self_modulate = Color("#ffd54a")
	dessin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(dessin)
	return fond


func _sur_clic_droit(cle: String, case: CaseObjet) -> void:
	utilise.emit(cle)
	case_choisie.emit(case.rang)
