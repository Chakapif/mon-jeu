extends "res://scripts/liste_par_emplacement.gd"
## =============================================================================
## rayon_marchand.gd — Ce que vend un marchand, par emplacement, avec les prix
## =============================================================================
## L'onglet « Acheter » de boutique_onglets.gd. Prix en rouge : la bourse ne suffit
## pas. Bord vert : l'objet vaut mieux que celui qui est porté. Ligne grise « à la
## réputation 5 » : pas encore en vente, elle s'ouvrira à cette réputation (l'onglet
## « À venir » n'a que celles-là).

## Clic sur un article.
signal demande(cle: String)

const AffichageMonnaie := preload("res://scripts/affichage_monnaie.gd")
const TROP_CHER := Color("#ff6659")
const MARGE_PRIX := 6.0

var _stock := {}
var _bourse := 0
var _niveau := ""  # ", niveau 60" : celui du joueur, écrit une seule fois par la fenêtre
var _a_venir := {}  # clé -> la réputation à laquelle elle sera en vente


## [param stock] : clé -> quantité restante. [param bourse] : ce qu'a le joueur.
## Le [param niveau] du joueur n'est pas répété à chaque ligne. Après un achat ou une
## vente, seules les lignes dont la quantité change sont refaites. [param a_venir] : clé ->
## réputation, ce qui n'est pas encore en vente ; chaque ligne suit celles de son emplacement.
func montrer_stock(stock: Dictionary, bourse: int, niveau: int, a_venir := {}) -> void:
	var suffixe := ", niveau %d" % niveau
	if suffixe != _niveau or a_venir != _a_venir:
		_montres.clear()
	_stock = stock
	_bourse = bourse
	_niveau = suffixe
	_a_venir = a_venir
	if montrer(stock.keys() + a_venir.keys().filter(func(cle: String) -> bool: return not stock.has(cle))):
		return
	for rang in boutons.size():
		if not stock.has(boutons[rang].get_meta("cle")):
			continue  # à venir : rien n'y change
		if boutons[rang].get_meta("quantite") != int(stock[boutons[rang].get_meta("cle")]):
			refaire(rang)
		elif boutons[rang].has_meta("prix"):
			selon_la_bourse(boutons[rang], bourse)


## Écrit un prix à droite de [param bouton], déjà dans la fenêtre.
static func poser_prix(bouton: Button, montant: int, bourse: int) -> void:
	var prix := AffichageMonnaie.new(true)
	prix.name = "Prix"
	prix.afficher(montant)
	_poser_a_droite(bouton, prix)
	bouton.set_meta("prix", montant)
	bouton.set_meta("trop_cher", false)
	bouton.set_meta("bulle", bouton.tooltip_text)
	bouton.set_meta("couleur", bouton.get_theme_color("font_color"))
	selon_la_bourse(bouton, bourse)


## Trop cher ou non, pour une ligne qui a déjà son prix.
static func selon_la_bourse(bouton: Button, bourse: int) -> void:
	var manque: int = bouton.get_meta("prix") - bourse
	var trop_cher := manque > 0
	bouton.tooltip_text = bouton.get_meta("bulle")
	if trop_cher:
		bouton.tooltip_text += "\nTrop cher : il manque %s." % Butin.texte_monnaie(manque)
	if trop_cher == bouton.get_meta("trop_cher"):
		return
	bouton.set_meta("trop_cher", trop_cher)
	var couleur: Color = bouton.get_meta("couleur")
	teinter(bouton, couleur.darkened(0.35) if trop_cher else couleur)
	bouton.get_node("Prix").modulate = TROP_CHER if trop_cher else Color.WHITE


func _texte(cle: String) -> String:
	var nom := Butin.nom(cle).trim_suffix(_niveau)
	if int(_stock.get(cle, 1)) > 1:
		nom += " ×%d" % _stock[cle]
	# La parenthèse des potions (« 30 % du maximum ») et toutes les caractéristiques ne
	# tiennent pas avec le prix : elles sont dans l'info-bulle.
	var effets: Array = _donnees.effets_courts(cle).map(func(effet: String) -> String: return effet.get_slice(" (", 0))
	return nom if effets.is_empty() else "%s — %s" % [nom, ", ".join(effets)]


func _adapter(bouton: Button, cle: String) -> void:
	bouton.tooltip_text = "\n".join([bouton.tooltip_text] + _donnees.effets_de(cle) + [_donnees.comparaison(cle)]).strip_edges()
	if not _stock.has(cle):
		_marquer_a_venir(bouton, int(_a_venir[cle]))
		return
	bouton.pressed.connect(demande.emit.bind(cle))
	bouton.set_meta("quantite", int(_stock[cle]))
	if int(_stock[cle]) <= 0:
		_marquer_epuise(bouton)
		return
	if _vaut_mieux(cle):
		_marquer_mieux(bouton)
	poser_prix(bouton, Marchand.prix_achat(cle), _bourse)
	_faire_tenir(bouton, bouton.get_node("Prix").get_combined_minimum_size().x + MARGE_PRIX)


# Deux places pour les anneaux : mieux que le moins bon des deux. Avec les
# caractéristiques : quelque chose monte et rien ne baisse.
func _vaut_mieux(cle: String) -> bool:
	if Caracteristiques.actif():
		return Caracteristiques.avis(get_node("/root/Joueur").comparer(cle).get("ecarts", {})) == "mieux"
	return Equipement.emplacements_pour(Catalogue.obtenir_objet(cle)["emplacement"]).any(func(place: String) -> bool:
		return Butin.force(cle) > Butin.force(_equipement.get(place, {}).get("cle", "")))


func _marquer_mieux(bouton: Button) -> void:
	bouton.set_meta("mieux", true)
	bouton.tooltip_text += "\nMieux que ce que vous portez."
	bouton.theme_type_variation = &"LigneMieux"


# Pas encore en vente : la ligne se lit, grise, et dit la réputation qui l'ouvrira.
func _marquer_a_venir(bouton: Button, reputation: int) -> void:
	bouton.disabled = true
	bouton.set_meta("a_venir", reputation)
	bouton.add_theme_color_override("font_disabled_color", bouton.get_theme_color("font_color").darkened(0.45))
	bouton.tooltip_text += "\nPas encore en vente : à la réputation %d (%s)." % [reputation, Catalogue.paliers_reputation()[reputation]]
	var mot := Label.new()
	mot.name = "AVenir"
	mot.text = "à la réputation %d" % reputation
	mot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mot.add_theme_font_size_override("font_size", TAILLE_PORTE)
	_poser_a_droite(bouton, mot)
	_faire_tenir(bouton, mot.get_combined_minimum_size().x + MARGE_PRIX)


# Un article épuisé garde sa place : un double clic ne prend pas le voisin.
func _marquer_epuise(bouton: Button) -> void:
	bouton.disabled = true
	var mot := Label.new()
	mot.text = "épuisé"
	mot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mot.add_theme_font_size_override("font_size", TAILLE_PORTE)
	_poser_a_droite(bouton, mot)
	_faire_tenir(bouton, mot.get_combined_minimum_size().x + MARGE_PRIX)


static func _poser_a_droite(bouton: Button, quoi: Control) -> void:
	quoi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bouton.add_child(quoi)
	quoi.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quoi.offset_right = -MARGE_PRIX
