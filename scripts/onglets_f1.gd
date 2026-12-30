extends VBoxContainer
## =============================================================================
## onglets_f1.gd — F1 rangé en onglets : « Lancer », puis les réglages par sujet
## =============================================================================
## Système « f1_lancer » (carte d'essai). Il ne crée aucun réglage : il range ce que
## panneau_f1.gd construit, les systèmes et les différences du Catalogue. La place de chacun
## vient des données : « f1 » dans sa fiche d'essai, sinon data/panneau_f1.json. Noms et
## phrases sont ceux des fiches.
## Ce qui agit tout de suite est en haut de chaque groupe. Ce qui recharge la carte attend
## « Appliquer » : plusieurs choix ne la rechargent qu'une fois.
## Rien n'est construit avant d'ouvrir F1, puis seulement les groupes dépliés de l'onglet montré.

const Lancer := preload("res://scripts/onglet_lancer.gd")
const ChoixAllume := preload("res://scripts/choix_allume.gd")
const Fiches := preload("res://scripts/fiches_essais.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const CHEMIN := "res://scripts/bdd/data/panneau_f1.json"
const LANCER := "lancer"
const TOUT := "tout"
const A_RANGER := "essais/a_ranger"
const VALEURS := "Valeurs de la carte d'essai"
const CORPS := Vector2(900, 480)
const PHRASE_MAX := 170
const TROUVES_MAX := 60

static var _table := {}
static var _epingles: Array = []  # clés de réglages, dans l'ordre où on les a choisis
static var _lu := false

var lancer: Lancer
var _panneau: Node
var _onglet := LANCER
var _colonne: VBoxContainer
var _page: VBoxContainer
var _defilement: ScrollContainer
var _reserve: Control       # les rangées de panneau_f1.gd qui ne sont pas à l'écran
var _barre: HBoxContainer
var _attente: Label
var _entrees: Array = []    # tout ce qui se règle, voir _lister()
var _prevenu := false       # la page dit déjà ce que veut dire le trait
var _en_attente := {}       # clé -> valeur voulue, avant « Appliquer »
var _allumes: Array = []    # les systèmes allumés au départ sur cette carte


# --- D'où vient le rangement ------------------------------------------------------

static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _table


## « onglet/groupe » d'une fiche. "" : personne ne l'a dit.
static func place_de_la_fiche(fiche: Dictionary) -> String:
	if fiche.is_empty():
		return ""
	if str(fiche.get("f1", "")) != "":
		return fiche["f1"]
	for place: String in table()["fiches"]:
		if fiche["id"] in table()["fiches"][place]:
			return place
	return ""


static func place_connue(place: String) -> bool:
	return table()["onglets"].any(func(o: Dictionary) -> bool:
		return o["id"] == place.get_slice("/", 0) and o["groupes"].has(place.get_slice("/", 1)))


## Tout ce qui recharge la carte : [{"cle", "nom", "phrase", "technique", "place"}], sans les
## rangées de panneau_f1.gd. « place » vide : à ranger.
static func lister(carte := "essai") -> Array:
	var fiches := Fiches.lire(carte)
	var trouvees := []
	for nom: String in Catalogue.lister_systemes():
		var fiche := {}
		for f: Dictionary in fiches:  # celle qui porte son nom d'abord
			if f["systeme"] == nom and (fiche.is_empty() or f["id"] == nom):
				fiche = f
		var sans: Dictionary = table()["systemes"].get(nom, {})
		trouvees.append({"cle": "systeme:" + nom, "technique": nom, "sorte": "systeme",
			"nom": sans.get("nom", fiche.get("nom", "Système « %s »" % nom)),
			"phrase": sans.get("phrase", _premiere_phrase(fiche.get("description", ""))),
			"place": sans.get("place", place_de_la_fiche(fiche))})
	for difference: Dictionary in Catalogue.lister_differences():
		var cle := "%s:%s" % [difference["fichier"], difference["cle"]]
		var sans: Dictionary = table()["reglages"].get(cle, {})
		var trouve := _fiche_du_reglage(fiches, difference)
		trouvees.append({"cle": "reglage:" + cle, "technique": cle, "sorte": "reglage",
			"nom": sans.get("nom", trouve.get("nom", difference["cle"])),
			"phrase": "Coché : la valeur de la carte d'essai. Décoché : celle de la carte de jeu.",
			"place": sans.get("place", place_de_la_fiche(trouve.get("fiche", {})))})
	return trouvees


# La fiche qui cite ce réglage, ou un de ses champs, et le nom qu'elle lui donne.
static func _fiche_du_reglage(fiches: Array, difference: Dictionary) -> Dictionary:
	var voulue: String = difference["cle"]
	var autour := {}
	for fiche: Dictionary in fiches:
		for r: Dictionary in fiche["reglages"]:
			var cle: String = r.get("cle", "")
			if String(r["fichier"]).get_file() != difference["fichier"]:
				continue
			if cle == voulue:
				return {"fiche": fiche, "nom": "%s : %s" % [fiche["nom"], r["nom"]]}
			if autour.is_empty() and cle.begins_with(voulue + "."):
				autour = {"fiche": fiche, "nom": "%s (%s)" % [fiche["nom"], voulue]}
	return autour


static func _premiere_phrase(texte: String) -> String:
	var fin := texte.find(". ")
	var phrase := texte.left(fin + 1) if fin > 0 else texte
	return phrase if phrase.length() <= PHRASE_MAX else phrase.left(phrase.rfind(" ", PHRASE_MAX)) + "…"


## La place d'une rangée de panneau_f1.gd, d'après le nom de son premier bouton. "" : à ranger.
static func place_de_la_rangee(nom: String) -> String:
	return table()["rangees"].get(nom.get_slice("_", 0), "")


# --- La fenêtre --------------------------------------------------------------------

func _init(panneau: Node) -> void:
	_panneau = panneau
	name = "Onglets"
	lancer = Lancer.new(panneau)
	_prendre(lancer.tete, self)
	_prendre(lancer.arret, self)
	lancer.recherche.text_changed.connect(_montrer.unbind(1))
	lancer.recherche.placeholder_text = "Chercher partout : vague, brume, planeur…"
	var corps := HBoxContainer.new()
	corps.custom_minimum_size = CORPS
	corps.add_theme_constant_override("separation", 12)
	add_child(corps)
	_colonne = VBoxContainer.new()
	_colonne.custom_minimum_size.x = 142.0  # l'onglet choisi, au bord plus large, garde sa dernière lettre
	corps.add_child(_colonne)
	var groupe := ButtonGroup.new()
	for onglet: Dictionary in [{"id": LANCER, "nom": "Lancer"}] + table()["onglets"] + [{"id": TOUT, "nom": "Tout"}]:
		var bouton := Button.new()
		bouton.name = "Onglet_" + onglet["id"]
		bouton.text = onglet["nom"]
		bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bouton.tooltip_text = "Page haut, Page bas : changer d'onglet"
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.focus_mode = Control.FOCUS_NONE
		ChoixAllume.dorer(bouton)
		bouton.pressed.connect(choisir.bind(onglet["id"]))
		_colonne.add_child(bouton)
	var droite := VBoxContainer.new()
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corps.add_child(droite)
	lancer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	droite.add_child(lancer)
	_defilement = ScrollContainer.new()
	_defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	droite.add_child(_defilement)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_defilement.add_child(_page)
	_reserve = Control.new()
	_reserve.visible = false
	add_child(_reserve)
	_barre = HBoxContainer.new()
	_barre.name = "EnAttente"
	add_child(_barre)
	_attente = Label.new()
	_attente.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_barre.add_child(_attente)
	for choix: Array in [["Appliquer", appliquer], ["Annuler", annuler]]:
		var bouton := Button.new()
		bouton.name = choix[0]
		bouton.text = choix[0]
		bouton.focus_mode = Control.FOCUS_NONE
		bouton.pressed.connect(choix[1])
		_barre.add_child(bouton)
	_dire_l_attente()


static func _prendre(noeud: Control, parent: Control) -> void:
	noeud.get_parent().remove_child(noeud)
	parent.add_child(noeud)


## Range les rangées que panneau_f1.gd vient de construire dans [param colonne] : un titre
## puis ses boutons, ou une case seule. [param habit] : l'allure des cases.
func ranger(colonne: Control, habit: Theme) -> void:
	theme = habit
	var titre: Label = null
	for enfant: Control in colonne.get_children():
		if enfant is Label and enfant.name != "Touches":
			titre = enfant
			continue
		if enfant.name == "Reglages_du_catalogue":
			continue
		var premier: String = enfant.get_child(0).name if enfant is Container and enfant.get_child_count() > 0 else enfant.name
		var bloc := VBoxContainer.new()
		bloc.name = "Rangee_" + premier.get_slice("_", 0)
		if titre != null:
			_prendre(titre, bloc)
		_prendre(enfant, bloc)
		_reserve.add_child(bloc)
		var place := place_de_la_rangee(premier)
		_entrees.append({"cle": "rangee:" + premier, "technique": "", "sorte": "rangee", "noeud": bloc, "rangee": enfant,
			"nom": titre.text if titre != null else str(enfant.get("text")), "phrase": "",
			"place": place if place_connue(place) else A_RANGER,
			"cherche": Mots.simple(" ".join(_mots_de(bloc)))})
		titre = null


static func _mots_de(noeud: Node) -> Array:
	var mots := [str(noeud.get("text"))] if noeud is Label or noeud is Button else []
	for enfant in noeud.get_children():
		mots.append_array(_mots_de(enfant))
	return mots


## Le panneau s'ouvre ou se ferme.
func montrer(ouvert: bool) -> void:
	_effacer_l_historique(ouvert)
	lancer.montrer(ouvert)
	if not ouvert:
		return
	if _allumes.is_empty():
		_lire_les_epingles()
		var carte: String = get_node("/root/Sauvegarde").carte
		_allumes = Fiches.systemes_allumes(carte)
		for entree: Dictionary in lister(carte):
			if not place_connue(entree["place"]):
				entree["place"] = A_RANGER
			entree["cherche"] = Mots.simple("%s %s %s" % [entree["nom"], entree["phrase"], entree["technique"].replace(":", " ").replace(".", " ")])
			_entrees.append(entree)
		var garde := Lancer.onglet_garde()
		_onglet = garde if _colonne.has_node("Onglet_" + garde) else LANCER
	_montrer()


func _exit_tree() -> void:
	_effacer_l_historique(false)


func _effacer_l_historique(oui: bool) -> void:
	var terminal := get_tree().get_first_node_in_group("terminal")
	if terminal != null:
		terminal.effacer_l_historique(oui)


func relire() -> void:
	lancer.relire()


## Change d'onglet, et retient lequel.
func choisir(id: String) -> void:
	_onglet = id
	lancer.recherche.text = ""
	lancer.filtrer()
	Lancer.garder("onglet", id)
	_montrer()


func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or not is_visible_in_tree() or touche.keycode not in [KEY_PAGEUP, KEY_PAGEDOWN]:
		return
	var boutons := _colonne.get_children()
	var rang: int = _colonne.get_node("Onglet_" + _onglet).get_index() + (1 if touche.keycode == KEY_PAGEDOWN else -1)
	choisir(String(boutons[posmod(rang, boutons.size())].name).trim_prefix("Onglet_"))
	get_viewport().set_input_as_handled()


# --- La page -----------------------------------------------------------------------

func _montrer() -> void:
	_vider()
	var cherches := Mots.simple(lancer.recherche.text).split(" ", false)
	# Une recherche regarde partout : c'est « Tout » qui s'allume, le temps qu'elle dure.
	(_colonne.get_node("Onglet_" + (_onglet if cherches.is_empty() else TOUT)) as Button).button_pressed = true
	lancer.entree_lance = _onglet == LANCER
	if not cherches.is_empty():
		_montrer_les_trouves(cherches)
		return
	lancer.visible = _onglet == LANCER
	_defilement.visible = _onglet != LANCER
	_defilement.scroll_vertical = 0
	if _onglet == LANCER:
		return
	for onglet: Dictionary in table()["onglets"]:
		if _onglet not in [onglet["id"], TOUT]:
			continue
		for groupe: String in onglet["groupes"]:
			var titre: String = onglet["groupes"][groupe]
			if onglet["id"] == "essais" and groupe in ["favoris", "modifies"]:
				if _onglet != TOUT:
					_section(titre, _epinglees() if groupe == "favoris" else _modifiees(), false,
						"Un clic sur l'étoile d'un réglage le met ici." if groupe == "favoris" else "Tout est à sa valeur de départ.")
				continue
			var ici := _entrees.filter(func(e: Dictionary) -> bool: return e["place"] == onglet["id"] + "/" + groupe)
			if not ici.is_empty():
				_section("%s : %s" % [onglet["nom"], titre] if _onglet == TOUT else titre, ici, _onglet == TOUT)


# Les rangées de panneau_f1.gd resservent : elles repartent en réserve, le reste s'efface.
func _vider() -> void:
	_prevenu = false
	for entree: Dictionary in _entrees:
		if entree["sorte"] == "rangee" and entree["noeud"].get_parent() != _reserve:
			_prendre(entree["noeud"], _reserve)
	for enfant in _page.get_children():
		_page.remove_child(enfant)
		enfant.queue_free()


func _montrer_les_trouves(cherches: PackedStringArray) -> void:
	var trouves := _entrees.filter(func(e: Dictionary) -> bool: return Lancer.correspond(e["cherche"], cherches))
	lancer.visible = lancer.trouve_quelque_chose()
	_defilement.visible = not trouves.is_empty() or not lancer.visible
	_defilement.scroll_vertical = 0
	if trouves.is_empty():
		if not lancer.visible:
			_page.add_child(_texte("Rien trouvé. Essaie un autre mot, ou l'onglet « Tout ».", 16))
		return
	var titre := "À régler : %d" % trouves.size()
	if trouves.size() > TROUVES_MAX:
		titre += ", les %d premiers sont ici" % TROUVES_MAX
	_section(titre, trouves.slice(0, TROUVES_MAX), false)


# Un groupe repliable, rempli quand on le déplie. [param vide] : ce qu'il dit s'il n'a rien.
func _section(titre: String, entrees: Array, replie: bool, vide := "") -> void:
	var groupe := Lancer.groupe_pliable(titre, get_theme_color("font_color", "Rubrique"))
	groupe.folded = replie or lancer.est_replie(titre)
	_page.add_child(groupe)
	var colonne := VBoxContainer.new()
	groupe.add_child(colonne)
	var remplir := func() -> void:
		if colonne.get_child_count() > 0:
			return
		if entrees.is_empty() and vide != "":
			colonne.add_child(_texte(vide, 14))
		_remplir(colonne, entrees)
	if not groupe.folded:
		remplir.call()
	groupe.folding_changed.connect(func(plie: bool) -> void:
		if not plie:
			remplir.call()
		if not replie:
			lancer.retenir_le_pli(plie, titre))


func _remplir(colonne: VBoxContainer, entrees: Array) -> void:
	for entree: Dictionary in entrees:
		if entree["sorte"] == "rangee":
			if entree.get("modifiee", false):
				colonne.add_child(_ligne_modifiee(entree))
			else:
				_prendre(entree["noeud"], colonne)
	var rechargent := entrees.filter(func(e: Dictionary) -> bool: return e["sorte"] != "rangee")
	if rechargent.is_empty():
		return
	colonne.add_child(HSeparator.new())
	if not _prevenu:  # une fois par page suffit : le trait revient dans chaque groupe
		_prevenu = true
		colonne.add_child(_texte("Sous un trait, les choix rechargent la carte : ils attendent « Appliquer ».", 13))
	for entree: Dictionary in rechargent.filter(func(e: Dictionary) -> bool: return e["sorte"] == "systeme"):
		colonne.add_child(_ligne(entree))
	var valeurs := rechargent.filter(func(e: Dictionary) -> bool: return e["sorte"] == "reglage")
	if valeurs.is_empty():
		return
	if valeurs.size() == rechargent.size() or _onglet == "essais" or lancer.recherche.text != "":
		for entree: Dictionary in valeurs:
			colonne.add_child(_ligne(entree))
		return
	# Des nombres, pour qui veut comparer : repliés.
	var groupe := Lancer.groupe_pliable("%s : %d" % [VALEURS, valeurs.size()], get_theme_color("font_color", "Label"))
	groupe.folded = true
	colonne.add_child(groupe)
	var dedans := VBoxContainer.new()
	groupe.add_child(dedans)
	groupe.folding_changed.connect(func(plie: bool) -> void:
		if not plie and dedans.get_child_count() == 0:
			for entree: Dictionary in valeurs:
				dedans.add_child(_ligne(entree)))


# Une case, son étoile, et dessous sa phrase ; le nom technique en petit.
func _ligne(entree: Dictionary) -> Control:
	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", 0)
	var haut := HBoxContainer.new()
	bloc.add_child(haut)
	var coche := CheckBox.new()
	coche.name = nom_de_la_case(entree)
	coche.text = entree["nom"]
	coche.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coche.focus_mode = Control.FOCUS_NONE
	coche.button_pressed = _en_attente.get(entree["cle"], _valeur(entree))
	coche.toggled.connect(func(oui: bool) -> void: demander(entree["cle"], oui))
	haut.add_child(coche)
	if _onglet == "essais" and _valeur(entree) != _depart(entree):
		haut.add_child(_petit_bouton("Revenir", "Remet la valeur de départ, après « Appliquer ».",
			func() -> void: coche.button_pressed = _depart(entree)))
	var etoile := _petit_bouton("", "Mettre dans mes favoris, ou l'en retirer", Callable())
	etoile.name = "Etoile"
	etoile.icon = ChoixAllume.icone("etoile_pleine" if entree["cle"] in _epingles else "etoile_vide")
	etoile.pressed.connect(func() -> void:
		epingler(entree["cle"])
		etoile.icon = ChoixAllume.icone("etoile_pleine" if entree["cle"] in _epingles else "etoile_vide"))
	haut.add_child(etoile)
	bloc.add_child(_texte("%s  (%s)" % [entree["phrase"], entree["technique"]], 12))
	return bloc


# Un choix qui agit tout de suite et n'est plus à sa valeur de départ.
func _ligne_modifiee(entree: Dictionary) -> Control:
	var ligne := HBoxContainer.new()
	var texte := _texte("%s : %s" % [entree["nom"], entree["maintenant"]], 15)
	texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(texte)
	ligne.add_child(_petit_bouton("Revenir", "Remet « %s », tout de suite." % entree["au_depart"], func() -> void:
		entree["revenir"].call()
		_montrer.call_deferred()))
	return ligne


func _petit_bouton(texte: String, aide: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.tooltip_text = aide
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bouton.add_theme_font_size_override("font_size", 12)
	if action.is_valid():
		bouton.pressed.connect(action)
	return bouton


func _texte(texte: String, taille: int) -> Label:
	var label := Label.new()
	label.text = texte
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", taille)
	return label


# --- Les valeurs --------------------------------------------------------------------

static func _valeur(entree: Dictionary) -> bool:
	if entree["sorte"] == "systeme":
		return Catalogue.systeme_actif(entree["technique"])
	return not Catalogue.est_ecarte(entree["technique"].get_slice(":", 0), entree["technique"].get_slice(":", 1))


func _depart(entree: Dictionary) -> bool:
	return entree["technique"] in _allumes if entree["sorte"] == "systeme" else true


func _epinglees() -> Array:
	var ici := []
	for cle: String in _epingles:
		ici.append_array(_entrees.filter(func(e: Dictionary) -> bool: return e["cle"] == cle and e["sorte"] != "rangee"))
	return ici


## Ce qui n'est plus à sa valeur de départ.
func _modifiees() -> Array:
	var ici := []
	for entree: Dictionary in _entrees:
		if entree["sorte"] != "rangee":
			if _valeur(entree) != _depart(entree):
				ici.append(entree)
			continue
		var rangee: Control = entree["rangee"]
		if rangee.has_meta("en_cours"):
			var maintenant := rangee.get_node_or_null(NodePath(str(rangee.get_meta("en_cours").call()))) as Button
			var depart := rangee.get_node_or_null(NodePath(str(rangee.get_meta("depart")))) as Button
			if maintenant != null and depart != null and maintenant != depart:
				ici.append(entree.merged({"modifiee": true, "maintenant": maintenant.text, "au_depart": depart.text,
					"revenir": func() -> void: depart.pressed.emit()}, true))
		for aide: String in ["Invincible", "Immortel", "SansAttente"]:
			var coche := rangee.get_node_or_null(aide) as CheckBox
			if coche != null and coche.button_pressed:
				ici.append(entree.merged({"modifiee": true, "nom": coche.text.get_slice(" : ", 0), "maintenant": "allumé",
					"au_depart": "éteint", "revenir": func() -> void: coche.button_pressed = false}, true))
	return ici


## Un choix qui recharge la carte : il attend « Appliquer ».
func demander(cle: String, voulu: bool) -> void:
	for entree: Dictionary in _entrees:
		if entree["cle"] == cle:
			if _valeur(entree) == voulu:
				_en_attente.erase(cle)
			else:
				_en_attente[cle] = voulu
	_dire_l_attente()


func _dire_l_attente() -> void:
	var n := _en_attente.size()
	_barre.visible = n > 0
	_attente.text = "%d choix à appliquer. La carte se recharge une seule fois, ta partie est gardée." % n


func appliquer() -> void:
	var choix := _en_attente.duplicate()
	_en_attente.clear()
	_dire_l_attente()
	_panneau.appliquer_ensemble(choix)


func annuler() -> void:
	_en_attente.clear()
	_dire_l_attente()
	_montrer()


# --- Épinglés, gardés d'une partie à l'autre --------------------------------------------

func epingler(cle: String) -> void:
	if cle in _epingles:
		_epingles.erase(cle)
	else:
		_epingles.append(cle)
	Lancer.garder("epingles", _epingles)
	get_node("/root/Debug").noter("interface", "F1, réglages épinglés : %s" % ", ".join(_epingles))


static func _lire_les_epingles() -> void:
	if not _lu:
		_lu = true
		_epingles = Array(Lancer.lire_garde("epingles", [])).duplicate()


## Le nom de la case d'un réglage, celui d'avant les onglets.
static func nom_de_la_case(entree: Dictionary) -> String:
	if entree["sorte"] == "systeme":
		return "Systeme_" + entree["technique"]
	return "Reglage_" + String(entree["technique"]).get_slice(":", 1).replace(".", "_")


## Tous les réglages qui attendent « Appliquer », par le nom de leur case.
func noms_des_cases() -> Array:
	return _entrees.filter(func(e: Dictionary) -> bool: return e["sorte"] != "rangee").map(nom_de_la_case)


## Demande un réglage par le nom de sa case. Faux s'il n'existe pas.
func demander_par_nom(nom: String, voulu: bool) -> bool:
	for entree: Dictionary in _entrees:
		if entree["sorte"] != "rangee" and nom_de_la_case(entree) == nom:
			demander(entree["cle"], voulu)
			return true
	return false
