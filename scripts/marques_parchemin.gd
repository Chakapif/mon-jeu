extends RefCounted
## =============================================================================
## marques_parchemin.gd — Les repères de la carte en parchemin : cire et encre
## =============================================================================
## Une goutte de cire rouge pour un ennemi, verte pour un ami (avec son icône s'il en
## a une), un fanion bleu au départ, un crâne pour un boss (pâle : ton
## fantôme, doré : le gardien d'un coin ouvert, ou ce qu'il a laissé), une pointe bleue pour le héros. Chacun a sa forme autant que sa couleur.
## vue_carte.gd les pose sur la minimap et la grande carte, legende_carte.gd dessous.
## Tailles, couleurs : « marques » de data/carte_parchemin.json.

const CarteParchemin := preload("res://scripts/carte_parchemin.gd")
const FANION := 13
const CIRE_ROUGE := 14
const CIRE_VERTE := 15
## Autour de l'encre : la marque se lit aussi sur un dessin chargé.
const LISERE := 2.0


## Pose tous les [param reperes] (vue_carte.gd). Le fanion du départ, les noms puis le
## héros viennent par-dessus : une goutte de cire voisine les couvrirait.
static func poser_tous(vue: Control, reperes: Array[Dictionary]) -> void:
	var dessus := {"depart": [], "joueur": []}
	for repere in reperes:
		if dessus.has(repere["genre"]):
			dessus[repere["genre"]].append(repere)
		else:
			poser(vue, repere)
	for repere: Dictionary in dessus["depart"]:
		poser(vue, repere)
	for repere in reperes:
		_nommer(vue, repere)
	for repere: Dictionary in dessus["joueur"]:
		poser(vue, repere)


## Pose [param repere] sur [param vue], là où il tombe.
static func poser(vue: Control, repere: Dictionary) -> void:
	var p: Vector2 = repere["ecran"]
	var m: Dictionary = CarteParchemin.reglages()["marques"]
	match repere["genre"]:
		_ when repere.has("icone"):
			dessin(vue, p, CIRE_VERTE, m["ami"] * 1.65)
			_icone(vue, p, repere["icone"], m["ami"] * 0.95)
		"depart":
			# La hampe est à gauche dans la case, le pied sur la place.
			dessin(vue, p + Vector2(0.16, -0.45) * float(m["depart"]) * 1.4, FANION, m["depart"] * 1.4)
		"ennemi":
			dessin(vue, p, CIRE_ROUGE, m["ennemi"])
		"boss":
			vue._dessiner_crane(p, Color(m["crane_neutre" if repere["symbole"] == "neutre" else "crane"]))
		"fantome":
			vue._dessiner_crane(p, Color(m["crane_fantome"]))
		"epreuve":
			vue._dessiner_crane(p, Color(m["quete"]))
		"pnj":
			dessin(vue, p, CIRE_VERTE, m["ami"])
			if repere["symbole"] != "":
				signe(vue, p - Vector2(0.0, m["ami"] * 0.5 + 1.0), repere["symbole"])
		"marchand":
			dessin(vue, p, CIRE_VERTE, m["ami"])
			signe(vue, p - Vector2(0.0, m["ami"] * 0.5 + 1.0), "$")
		"but":
			vue.dessiner_but(repere)
		"joueur":
			pointe(vue, p, vue.direction_joueur())


## Le château et le lac sont dessinés : seulement leur nom.
static func _nommer(vue: Control, repere: Dictionary) -> void:
	var p: Vector2 = repere["ecran"]
	match repere["genre"]:
		_ when repere.has("icone"):
			pass
		"depart":
			nom(vue, p, "Départ")
		"chateau":  # sous les remparts
			nom(vue, p + Vector2(0.0, 36.0 * vue.size.x / vue._zone_visible().size.x), "Château")
		"lac":
			nom(vue, p - Vector2(0.0, 18.0), "Lac")
		"boss":
			nom(vue, p, "Dragon")
		"epreuve":
			var largeur: float = vue.get_theme_font("font", "Titre").get_string_size(repere["nom"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			nom(vue, Vector2(vue.milieu_du_nom(p.x, largeur), p.y), repere["nom"])
		"marchand":
			nom(vue, p, "Marchand")


## Une case de encre.png, [param cote] pixels, au milieu de [param p].
static func dessin(vue: Control, p: Vector2, rang: int, cote: float) -> void:
	var par_ligne: int = CarteParchemin.COLONNES
	@warning_ignore("integer_division")
	vue.draw_texture_rect_region(CarteParchemin.ENCRE, Rect2(p - Vector2.ONE * cote / 2.0, Vector2.ONE * cote),
		Rect2(Vector2(rang % par_ligne, rang / par_ligne) * CarteParchemin.CASE, Vector2.ONE * CarteParchemin.CASE))


static func _icone(vue: Control, p: Vector2, chemin: String, cote: float) -> void:
	if not vue._icones.has(chemin):
		vue._icones[chemin] = load(chemin)
	vue.draw_texture_rect(vue._icones[chemin], Rect2(p - Vector2.ONE * cote / 2.0, Vector2.ONE * cote), false,
		CarteParchemin.couleur("papier").lightened(0.5))


## Le héros : une pointe d'encre bleue, cerclée de papier.
static func pointe(vue: Control, p: Vector2, direction: Vector2) -> void:
	var avant := direction * 12.0
	var cote := avant.orthogonal() * 0.66
	var forme := PackedVector2Array([p + avant, p - avant * 0.75 + cote, p - avant * 0.35, p - avant * 0.75 - cote])
	var tour := forme.duplicate()
	tour.append(forme[0])
	vue.draw_polyline(tour, CarteParchemin.couleur("papier").lightened(0.6), 2.0 * LISERE + 1.5, true)
	vue.draw_colored_polygon(forme, Color(CarteParchemin.reglages()["marques"]["joueur"]))
	vue.draw_polyline(tour, CarteParchemin.couleur("encre"), 1.2, true)


## « ! » et « ? » d'une quête : dorés, cernés d'encre.
static func signe(vue: Control, p: Vector2, texte: String) -> void:
	_ecrire(vue, p, texte, 21, Color(CarteParchemin.reglages()["marques"]["quete"]), CarteParchemin.couleur("encre"), 6)


## Le nom d'un lieu, sous [param p] : grande carte seulement.
static func nom(vue: Control, p: Vector2, texte: String) -> void:
	if vue.noms_des_lieux:
		_ecrire(vue, p + Vector2(0.0, 22.0), texte, 16, CarteParchemin.couleur("encre"), CarteParchemin.couleur("papier"), 7)


static func _ecrire(vue: Control, p: Vector2, texte: String, taille: int, encre: Color, tour: Color, large: int) -> void:
	var police := vue.get_theme_font("font", "Titre")
	var origine := p - Vector2(police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x / 2.0, 0.0)
	vue.draw_string_outline(police, origine, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, large, tour)
	vue.draw_string(police, origine, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, encre)
