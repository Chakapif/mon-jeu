extends ScrollContainer
## =============================================================================
## liste_par_emplacement.gd — Des objets rangés par emplacement d'équipement
## =============================================================================
## La base commune du choix d'une récompense (choix_recompense.gd) et de ce que
## vend un marchand (rayon_marchand.gd). Trois colonnes, celles du profil
## ("colonne" dans emplacements.json). Pour chaque emplacement : son nom, ce que le
## joueur y porte, et un bouton par objet avec ce qu'il apporte. Ce qui ne s'équipe
## pas a sa rubrique, dans la colonne la moins remplie (la nourriture et les sacs, chacun la sienne). Une colonne trop haute donne
## sa dernière rubrique à la moins remplie ; s'il y a vraiment trop d'objets, la
## liste défile.
## Une liste qui en hérite change _texte() et _adapter().
## Les mêmes objets montrés deux fois : les lignes restent, rien n'est recréé.

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const EffetsPotions := preload("res://scripts/effets_potions.gd")
const Sacs := preload("res://scripts/sacs.gd")
const Repas := preload("res://scripts/nourriture/repas.gd")
const COLONNES := ["gauche", "droite", "bas"]
const ECART := 12
const TAILLE_ICONE := 22
const TAILLE_TITRE := 14
const TAILLE_OBJET := 13
const TAILLE_PORTE := 12
const COULEURS_DU_TEXTE := ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]

## Au-delà, la liste défile. Par défaut, le panneau s'arrête au-dessus de la barre de
## sorts (1280 x 720).
var hauteur_max := 440.0
## Plus haute que cela, une colonne passe sa dernière rubrique à la moins remplie.
## 0 : comme hauteur_max.
var hauteur_colonne := 0.0
var largeur_colonne := 392.0
## Pixels entre deux lignes d'une colonne.
var entre_lignes := 2
## Le nom de la rubrique de ce qui ne s'équipe pas.
var titre_autres := "Potions et divers"
var boutons: Array[Button] = []

var _donnees: FournisseurJoueur
var _equipement := {}  # emplacement -> ce que le joueur y porte
var _colonnes := HBoxContainer.new()
var _montres := []  # les objets de la liste, et ce qui était porté


func _ready() -> void:
	_donnees = FournisseurJoueur.new(get_node("/root/Joueur"))
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_colonnes.add_theme_constant_override("separation", ECART)
	add_child(_colonnes)


## [param cles] : les objets à montrer (clés de butin.gd). Renvoie false si la liste
## les montrait déjà.
func montrer(cles: Array) -> bool:
	_equipement = _donnees.obtenir_equipement_detaille()
	if not _montres.is_empty() and _montres == [cles, _equipement]:
		return false
	_montres = [cles, _equipement]
	for ancienne in _colonnes.get_children():
		_colonnes.remove_child(ancienne)
		ancienne.queue_free()
	boutons.clear()
	var par_sorte := {}
	var sacs: Array = []  # les sacs à vendre (sacs.gd) : leur rubrique à eux
	var repas: Array = []  # la nourriture (nourriture/repas.gd) : la sienne aussi, sinon Gaspard défile
	for cle: String in cles:
		if Sacs.est_un_sac(cle):
			sacs.append(cle)
			continue
		if Repas.est_de_la_nourriture(cle):
			repas.append(cle)
			continue
		# La longue-vue a sa place à part : elle va avec les autres objets, sinon on ne la verrait pas.
		var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
		par_sorte.get_or_add("" if Equipement.emplacements_pour(sorte).is_empty() else sorte, []).append(cle)
	for cote: String in COLONNES:
		var colonne := VBoxContainer.new()
		colonne.custom_minimum_size.x = largeur_colonne
		colonne.add_theme_constant_override("separation", entre_lignes)
		_colonnes.add_child(colonne)
		var faites: Array = []
		for emplacement in Catalogue.lister_emplacements():
			var sorte: String = emplacement["accepte"]
			if emplacement["colonne"] == cote and not sorte in faites and par_sorte.has(sorte):
				faites.append(sorte)
				_rubrique(colonne, emplacement["nom"], sorte, par_sorte[sorte])
	_equilibrer(hauteur_colonne if hauteur_colonne > 0.0 else hauteur_max)
	if par_sorte.has(""):
		_rubrique(_la_moins_remplie(), titre_autres, "", par_sorte[""])
	if not repas.is_empty():
		_rubrique(_la_moins_remplie(), "Nourriture", "", repas)
	if not sacs.is_empty():
		_rubrique(_la_moins_remplie(), "Sacs", "", sacs)
	for colonne in _colonnes.get_children():
		if colonne.get_child_count() == 0:
			colonne.free()
	var besoin := _colonnes.get_combined_minimum_size()
	custom_minimum_size = Vector2(besoin.x + 12.0, minf(besoin.y, hauteur_max))
	return true


## Refait une seule ligne, à la même place.
func refaire(rang: int) -> void:
	var ancien := boutons[rang]
	var cle: String = ancien.get_meta("cle")
	var bouton := ligne(cle, _texte(cle))
	ancien.add_sibling(bouton)
	ancien.get_parent().remove_child(ancien)
	ancien.queue_free()
	boutons[rang] = bouton
	_adapter(bouton, cle)


# Une colonne trop haute pour l'écran : sa dernière rubrique passe dans la moins
# remplie, si elle y tient. Sinon la liste défile.
func _equilibrer(limite: float) -> void:
	for colonne: Control in _colonnes.get_children():
		while colonne.get_combined_minimum_size().y > limite:
			var lignes := colonne.get_children()
			var rubrique := lignes.slice(lignes.rfind_custom(func(l: Node) -> bool: return l.has_meta("sorte")))
			var voisine: Control = _la_moins_remplie()
			var hauteur := voisine.get_combined_minimum_size().y
			for l: Control in rubrique:
				hauteur += l.get_combined_minimum_size().y + colonne.get_theme_constant("separation")
			if voisine == colonne or rubrique.size() == lignes.size() or hauteur > limite:
				break
			for l: Control in rubrique:
				l.reparent(voisine, false)


func _la_moins_remplie() -> Node:
	return _colonnes.get_children().reduce(func(a: Control, b: Control) -> Control:
		return b if b.get_combined_minimum_size().y < a.get_combined_minimum_size().y else a)


func _rubrique(colonne: Node, nom: String, sorte: String, cles: Array) -> void:
	colonne.add_child(_entete(nom, sorte))
	for cle: String in cles:
		var bouton := ligne(cle, _texte(cle))
		boutons.append(bouton)
		colonne.add_child(bouton)
		_adapter(bouton, cle)


# « Anneau », et en face ce qui est porté : une ligne par place, deux pour les anneaux.
func _entete(nom: String, sorte: String) -> HBoxContainer:
	var entete := HBoxContainer.new()
	entete.set_meta("sorte", sorte)
	var titre := Label.new()
	titre.text = nom
	titre.add_theme_font_size_override("font_size", TAILLE_TITRE)
	titre.theme_type_variation = &"Rubrique"
	titre.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	entete.add_child(titre)
	var portes := VBoxContainer.new()
	portes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portes.add_theme_constant_override("separation", 0)
	entete.add_child(portes)
	for place: String in Equipement.emplacements_pour(sorte):
		var porte: Dictionary = _equipement.get(place, {})
		var etiquette := Label.new()
		etiquette.text = "rien de porté" if porte.is_empty() \
			else "porté : %s, %s" % [porte["nom"], porte["detail"].replace("\n", ", ")]
		etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		etiquette.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		etiquette.tooltip_text = etiquette.text
		etiquette.mouse_filter = Control.MOUSE_FILTER_PASS
		etiquette.add_theme_font_size_override("font_size", TAILLE_PORTE)
		etiquette.add_theme_color_override("font_color", Color(porte.get("couleur", "#9a9a9a")))
		portes.add_child(etiquette)
	return entete


## Un objet : son icône, [param texte] à la couleur de sa rareté, et sa description
## en info-bulle.
func ligne(cle: String, texte: String) -> Button:
	var apparence := _donnees.montrer_objet(cle)
	var bouton := Button.new()
	bouton.theme_type_variation = &"LigneObjet"
	bouton.set_meta("cle", cle)
	bouton.text = texte
	bouton.tooltip_text = "%s\n%s" % [apparence["rarete"], Catalogue.obtenir_objet(cle).get("description", "")]
	if EffetsPotions.duree(cle) > 0.0 and EffetsPotions.regle() != "":
		bouton.tooltip_text += "\n" + EffetsPotions.regle()
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bouton.add_theme_font_size_override("font_size", TAILLE_OBJET)
	teinter(bouton, Color(apparence["couleur"]))
	if apparence["icone"] != "" and ResourceLoader.exists(apparence["icone"]):
		bouton.icon = load(apparence["icone"])
		bouton.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bouton.add_theme_constant_override("icon_max_width", TAILLE_ICONE)
	return bouton


static func teinter(bouton: Button, couleur: Color) -> void:
	for etat: String in COULEURS_DU_TEXTE:
		bouton.add_theme_color_override(etat, couleur)


# Retire du texte d'un bouton, déjà dans la liste, les derniers effets qui dépassent :
# l'info-bulle les dit tous. [param pris] : la place déjà prise à droite, par un prix.
func _faire_tenir(bouton: Button, pris := 0.0) -> void:
	if not Caracteristiques.actif():
		return  # un ou deux effets : tout tient
	while _largeur(bouton) + pris > largeur_colonne and bouton.text.get_slice(" — ", 1).contains(", "):
		bouton.text = bouton.text.left(bouton.text.rfind(", "))


static func _largeur(bouton: Button) -> float:
	return bouton.get_theme_font("font").get_string_size(bouton.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			bouton.get_theme_font_size("font_size")).x \
		+ bouton.get_theme_stylebox("normal").get_minimum_size().x \
		+ bouton.get_theme_constant("h_separation") + bouton.get_theme_constant("icon_max_width")


# « Épée, niveau 60 — Dégâts +125 »
func _texte(cle: String) -> String:
	return "%s — %s" % [Butin.nom(cle), ", ".join(_donnees.effets_de(cle))]


# Ce que fait le bouton, déjà dans la liste, et ce qu'il montre en plus.
func _adapter(_bouton: Button, _cle: String) -> void:
	pass
