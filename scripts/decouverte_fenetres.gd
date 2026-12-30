extends CanvasLayer
## =============================================================================
## decouverte_fenetres.gd — Ce que la découverte guidée montre
## =============================================================================
## En jeu, deux petites fenêtres rangées avec celles de /fenetre (petites_fenetres.gd), qui
## leur trouve une place sans rien couvrir. Elles se tirent par leur titre :
##   « Ton objectif »  une seule chose à faire, « Y aller » et « Passer » ;
##   « Tes touches »   seulement celles qui sont nouvelles à cette étape, écrites comme sur le
##                     clavier du joueur ; un bouton montre toutes les autres.
## Jeu en pause, par-dessus :
##   « À tester »      tous les chapitres, un onglet chacun, avec ce qui est fait ;
##   le bilan          à la fin d'un chapitre : ce qu'il en a pensé, s'il le veut sur
##                     Jeanzantest, et les choix provisoires du sujet, avec leur issue.
## F1 montre ou cache les deux petites, F2 ouvre « À tester », Échap ferme.

const Petites := preload("res://scripts/petites_fenetres.gd")
const Suivi := preload("res://scripts/suivi_quetes.gd")
const PanneauEssais := preload("res://scripts/panneau_essais.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const GROUPE_FENETRES := &"fenetres_ouvertes"  # Échap n'ouvre pas le menu pendant ce temps
const LARGEUR := 300.0
const TAILLE_TITRE := 14
const TAILLE_OBJECTIF := 17
const TAILLE_TEXTE := 14
const COULEUR_TOUCHE := Color("#ffe9a8")
const NOTES := [["super", "Super"], ["moyen", "Moyen"], ["pas_bien", "Pas bien"]]
const CARTE := [["oui", "Oui"], ["non", "Non"], ["a_revoir", "À revoir"]]
const CHOIX := [["va", "Ça me va"], ["changer", "À changer"]]
const GRIS := Color(0.8, 0.83, 0.87)

static var _cachees := false  # ces choix tiennent quand la carte se recharge
static var _toutes := false   # toutes les touches

var _d: Node  # decouverte.gd
var _objectif: PanelContainer
var _touches: PanelContainer
var _voile: ColorRect
var _cadre: PanelContainer    # ce qui est montré par-dessus, ou null
var _pause_posee := false


func _init(decouverte: Node) -> void:
	_d = decouverte
	name = "DecouverteFenetres"
	layer = 55  # au-dessus du jeu, sous le menu Échap
	process_mode = PROCESS_MODE_ALWAYS


func _ready() -> void:
	_voile = ColorRect.new()
	_voile.color = Color(0, 0, 0, 0.55)
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.visible = false
	add_child(_voile)
	var petites := get_tree().get_first_node_in_group(Petites.GROUPE)
	_objectif = _petite("Objectif")
	_touches = _petite("Touches")
	_remplir()
	for fenetre: PanelContainer in [_objectif, _touches]:
		var ou: Variant = _d.avancee["places"].get(String(fenetre.name), _d.reglages["places"][String(fenetre.name)])
		petites.accueillir(fenetre, ou, fenetre.get_child(0).get_child(0), _d.garder_une_place.bind(String(fenetre.name)))
	petites.montrer_les_invitees(not _cachees)
	_d.change.connect(_remplir)
	_d.chapitre_fini.connect(_montrer_le_bilan)


# --- Les deux petites fenêtres ----------------------------------------------------------

# Un titre, qui sert de poignée, puis une colonne vide.
func _petite(nom: String) -> PanelContainer:
	var panneau := PanelContainer.new()
	panneau.name = nom
	panneau.theme_type_variation = &"FondSuivi"
	panneau.custom_minimum_size.x = LARGEUR
	panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colonne := _colonne(panneau, 5)
	var titre := Suivi.etiquette("", TAILLE_TITRE, Suivi.COULEUR_TITRE)
	titre.name = "Titre"
	titre.tooltip_text = "Tire-moi avec la souris"
	colonne.add_child(titre)
	var contenu := _colonne(colonne, 5)
	contenu.name = "Contenu"
	return panneau


func _colonne(parent: Control, ecart: int) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", ecart)
	parent.add_child(colonne)
	return colonne


func _remplir() -> void:
	_remplir_l_objectif()
	_remplir_les_touches()


func _vider(panneau: Control, titre: String) -> VBoxContainer:
	panneau.get_child(0).get_node("Titre").text = titre
	var contenu: VBoxContainer = panneau.get_child(0).get_node("Contenu")
	for ancien in contenu.get_children():
		contenu.remove_child(ancien)
		ancien.queue_free()
	return contenu


func _remplir_l_objectif() -> void:
	var c: Dictionary = _d.chapitre_en_cours()
	var e: Dictionary = _d.etape_en_cours()
	var contenu := _vider(_objectif, "Chapitre %d sur %d : %s" % [_d.chapitre + 1, _d.chapitres.size(), c["nom"]])
	if _d.etape == 0:
		contenu.add_child(_texte(c["differe"], TAILLE_TEXTE, Suivi.COULEUR_TITRE))
	contenu.add_child(_texte(e["texte"], TAILLE_OBJECTIF, Color.WHITE))
	if _d.but() > 0.0:
		contenu.add_child(_texte("%d sur %d%s" % [floori(_d.compte), roundi(_d.but()), e.get("unite", "")], TAILLE_TEXTE, Suivi.COULEUR_ATTEINT))
	if e.has("aide"):
		contenu.add_child(_texte(e["aide"], TAILLE_TEXTE, Color(0.85, 0.88, 0.92)))
	var rangee := HBoxContainer.new()
	rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rangee.add_theme_constant_override("separation", 6)
	contenu.add_child(rangee)
	if e.has("lieu") or e.has("commande"):
		_bouton(rangee, "Aller", e.get("bouton", "Y aller"), _d.y_aller)
	if e["fait"].has("bouton"):
		_bouton(rangee, "Fait", e["fait"]["bouton"], _d.c_est_fait)
	_bouton(rangee, "Passer", "Passer", _d.passer)
	if _d.aide_proposee:
		contenu.add_child(_texte("C'est dur ? Tu peux passer, ou réessayer avec un coup de main.", TAILLE_TEXTE, Suivi.COULEUR_ATTEINT))
		_bouton(contenu, "CoupDeMain", "Réessayer avec un coup de main", _d.coup_de_main)
	contenu.add_child(_texte("F1 : cacher  ·  F2 : tous les chapitres", 12, Color(0.75, 0.78, 0.82)))


func _remplir_les_touches() -> void:
	var contenu := _vider(_touches, "Tes touches")
	var grille := GridContainer.new()
	grille.columns = 2
	grille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grille.add_theme_constant_override("h_separation", 10)
	contenu.add_child(grille)
	var fiches: Array = _d.etape_en_cours()["touches"]
	for fiche: Dictionary in (_d.reglages["toutes_les_touches"] if _toutes else fiches):
		var touche := _texte(nom_de_touche(fiche), TAILLE_TEXTE + 1, COULEUR_TOUCHE)
		touche.autowrap_mode = TextServer.AUTOWRAP_OFF
		touche.custom_minimum_size.x = 0.0
		grille.add_child(touche)
		var sert := _texte(fiche["sert"], TAILLE_TEXTE, Color.WHITE)
		sert.custom_minimum_size.x = LARGEUR / 2.0
		sert.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grille.add_child(sert)
	if fiches.is_empty() and not _toutes:
		contenu.add_child(_texte("Rien de nouveau ici.", TAILLE_TEXTE, GRIS))
	_bouton(contenu, "Toutes", "Seulement les nouvelles" if _toutes else "Toutes les touches", func() -> void:
		_toutes = not _toutes
		_remplir_les_touches()).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## Ce qui est écrit sur la touche de ce clavier (W d'un clavier anglais est Z chez nous).
## {"actions": [...]} : des actions de project.godot ; {"sort": id} : sa case dans la barre ;
## {"cle": "H"} : une touche nommée par sa place sur un clavier anglais ; {"nom": "Clic droit"}.
func nom_de_touche(fiche: Dictionary) -> String:
	if fiche.has("sort"):
		var case: int = get_node("/root/Joueur").personnage.sorts.obtenir_barre().find(fiche["sort"])
		return str(case + 1) if case >= 0 else "?"
	if fiche.has("cle"):
		return _lettre(OS.find_keycode_from_string(fiche["cle"]))
	var noms: PackedStringArray = []
	for action: String in fiche.get("actions", []):
		for evenement in InputMap.action_get_events(action):
			if evenement is InputEventKey:
				noms.append(("Alt " if evenement.alt_pressed else "")
					+ _lettre(evenement.physical_keycode if evenement.physical_keycode != KEY_NONE else evenement.keycode))
				break
	return " ".join(noms) if not noms.is_empty() else str(fiche.get("nom", "?"))


static func _lettre(physique: Key) -> String:
	if physique in [KEY_SPACE, KEY_ESCAPE]:
		return "Espace" if physique == KEY_SPACE else "Échap"
	var code := physique if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(physique)
	return OS.get_keycode_string(code)


# --- Par-dessus, jeu en pause --------------------------------------------------------------

func est_ouvert() -> bool:
	return _cadre != null


func _ouvrir(nom: String, largeur: float) -> VBoxContainer:
	fermer()
	_voile.visible = true
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.add_child(centre)
	_cadre = PanelContainer.new()
	_cadre.name = nom
	_cadre.theme_type_variation = &"FenetreMenu"
	ThemeInterface.habiller(_cadre, "menu")
	_cadre.custom_minimum_size.x = largeur
	centre.add_child(_cadre)
	add_to_group(GROUPE_FENETRES)
	if not get_tree().paused:
		get_tree().paused = true
		_pause_posee = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return _colonne(_cadre, 10)


func fermer() -> void:
	if _cadre == null:
		return
	var centre := _cadre.get_parent()
	_cadre = null
	_voile.remove_child(centre)
	centre.queue_free()
	_voile.visible = false
	remove_from_group(GROUPE_FENETRES)
	if _pause_posee:
		get_tree().paused = false
		_pause_posee = false


## Pendant qu'une autre carte se charge : l'image se fige.
func montrer_l_attente(nom: String) -> void:
	var colonne := _ouvrir("Attente", 460.0)
	_titre(colonne, nom)
	colonne.add_child(_texte("On change de carte. L'image se fige, ça peut prendre une minute.", TAILLE_OBJECTIF, Color.WHITE))


func _exit_tree() -> void:
	if _pause_posee:
		get_tree().paused = false


## Un onglet par chapitre, une ligne par étape. « À tester » est le nom d'une autre liste
## (liste_a_tester.gd), qui ne s'ouvre pas ici.
func ouvrir_la_liste() -> void:
	var colonne := _ouvrir("Chapitres", 860.0)
	_titre(colonne, "Tous les chapitres")
	var onglets := TabContainer.new()
	onglets.name = "Onglets"
	onglets.custom_minimum_size.y = 330.0
	colonne.add_child(onglets)
	for i: int in _d.chapitres.size():
		var c: Dictionary = _d.chapitres[i]
		var page := MarginContainer.new()
		page.name = c["id"]
		for cote in ["left", "right", "top", "bottom"]:
			page.add_theme_constant_override("margin_" + cote, 10)
		onglets.add_child(page)
		var faites: int = c["etapes"].filter(func(e: Dictionary) -> bool: return _d.etat_de(c["id"], e["id"]) == "fait").size()
		onglets.set_tab_title(i, c["court"])
		if faites == c["etapes"].size():
			onglets.set_tab_icon(i, PanneauEssais.Case._faite)
		var lignes := _colonne(page, 5)
		lignes.add_child(_texte("%d. %s, environ %d minutes : %d sur %d" % [i + 1, c["nom"], int(c["minutes"]), faites, c["etapes"].size()], TAILLE_OBJECTIF, Suivi.COULEUR_TITRE))
		lignes.add_child(_texte(c["differe"], TAILLE_TEXTE, GRIS))
		for rang: int in c["etapes"].size():
			lignes.add_child(_ligne_d_etape(i, rang))
	onglets.current_tab = _d.chapitre
	var rangee := _rangee_du_bas(colonne)
	_bouton(rangee, "Envoyer", "Mon avis et le journal", _montrer_le_fichier)
	_bouton(rangee, "Fermer", "Retour au jeu", fermer).grab_focus()


func _ligne_d_etape(numero: int, rang: int) -> HBoxContainer:
	var c: Dictionary = _d.chapitres[numero]
	var e: Dictionary = c["etapes"][rang]
	var etat: String = _d.etat_de(c["id"], e["id"])
	var rangee := HBoxContainer.new()
	rangee.name = e["id"]
	rangee.add_theme_constant_override("separation", 6)
	var case := PanneauEssais.Case.new()  # la même que dans la liste à tester
	case.button_pressed = etat == "fait"
	case.focus_mode = Control.FOCUS_NONE
	case.mouse_filter = Control.MOUSE_FILTER_IGNORE  # cochée par le jeu
	case.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	rangee.add_child(case)
	var texte := _texte(e["texte"] + ("  (passé)" if etat == "passé" else ""), TAILLE_TEXTE,
		PanneauEssais.COULEUR_COCHEE if etat != "" else Color.WHITE)
	texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rangee.add_child(texte)
	var aller := _bouton(rangee, "Aller", "Y aller", func() -> void:
		fermer()
		_d.aller_au_chapitre(numero, rang))
	aller.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return rangee


func _montrer_le_bilan(id: String) -> void:
	var c: Dictionary = _d.chapitre_en_cours()
	var colonne := _ouvrir("Bilan", 520.0)
	_titre(colonne, "Chapitre fini : " + c["nom"])
	var donne := {"note": "", "carte": "", "choix": {}, "texte": "", "bug": false}
	donne.merge(_d.avancee["avis"].get(id, {}), true)
	colonne.add_child(_texte("Tu en as pensé quoi ?", TAILLE_OBJECTIF, Color.WHITE))
	_reponses(colonne, "Notes", NOTES, donne, "note")
	colonne.add_child(_texte("Tu le veux sur Jeanzantest ?", TAILLE_OBJECTIF, Color.WHITE))
	_reponses(colonne, "Carte", CARTE, donne, "carte")
	if not c["choix"].is_empty():
		colonne.add_child(_texte("Choisi en attendant, à toi de dire :", TAILLE_TEXTE, GRIS))
	for choix: Dictionary in c["choix"]:
		var issue := str(int(choix["issue"]))
		var rangee := HBoxContainer.new()
		colonne.add_child(rangee)
		var quoi := _texte("#%s  %s" % [issue, choix["quoi"]], TAILLE_TEXTE, Color.WHITE)
		quoi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quoi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rangee.add_child(quoi)
		_reponses(rangee, "Choix" + issue, CHOIX, donne["choix"], issue)
	var ligne := LineEdit.new()
	ligne.name = "Commentaire"
	ligne.placeholder_text = "Un mot de plus, si tu veux"
	ligne.max_length = 500
	ligne.text = donne["texte"]
	ligne.text_changed.connect(func(texte: String) -> void: donne["texte"] = texte)
	colonne.add_child(ligne)
	var bug := PanneauEssais.Case.new()
	bug.name = "Bug"
	bug.text = "J'ai rencontré un bug"
	bug.button_pressed = donne["bug"]
	bug.toggled.connect(func(oui: bool) -> void: donne["bug"] = oui)
	colonne.add_child(bug)
	colonne.add_child(_texte("Ton avis reste sur ton ordinateur : rien n'est envoyé, rien ne change sur aucune carte.", 13, GRIS))
	var suite := _rangee_du_bas(colonne)
	_bouton(suite, "Encore", "Refaire", func() -> void:
		_garder(id, donne)
		_d.aller_au_chapitre(_d.chapitre))
	if _d.reste_un_chapitre():
		_bouton(suite, "Suivant", "Chapitre suivant", func() -> void:
			_garder(id, donne)
			_d.aller_au_chapitre(_d.chapitre + 1)).grab_focus()
	else:
		_bouton(suite, "Finir", "Finir", func() -> void:
			_garder(id, donne)
			_demander_l_histoire()).grab_focus()


# Des boutons dont un seul reste enfoncé : sa valeur va dans [param ou][[param cle]].
func _reponses(parent: Control, nom: String, choix: Array, ou: Dictionary, cle: String) -> void:
	var rangee := HBoxContainer.new()
	rangee.name = nom
	rangee.add_theme_constant_override("separation", 8)
	parent.add_child(rangee)
	var groupe := ButtonGroup.new()
	for reponse: Array in choix:
		var bouton := _bouton(rangee, reponse[0], reponse[1], func() -> void: ou[cle] = reponse[0])
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouton.set_pressed_no_signal(ou.get(cle, "") == reponse[0])


func _rangee_du_bas(parent: Control) -> HBoxContainer:
	var rangee := HBoxContainer.new()
	rangee.alignment = BoxContainer.ALIGNMENT_CENTER
	rangee.add_theme_constant_override("separation", 10)
	parent.add_child(rangee)
	return rangee


# Après le dernier chapitre. L'histoire est au game designer : on demande, on n'invente rien.
func _demander_l_histoire() -> void:
	var colonne := _ouvrir("Histoire", 560.0)
	_titre(colonne, "Une dernière question")
	colonne.add_child(_texte(_d.reglages["question_finale"], TAILLE_OBJECTIF, Color.WHITE))
	var zone := TextEdit.new()
	zone.name = "Texte"
	zone.custom_minimum_size.y = 170.0
	zone.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	zone.text = _d.avancee["histoire"]
	colonne.add_child(zone)
	_bouton(_rangee_du_bas(colonne), "Suite", "C'est bon", func() -> void:
		_d.garder_l_histoire(zone.text.strip_edges())
		_montrer_le_fichier())


func _garder(id: String, donne: Dictionary) -> void:
	fermer()
	if donne["note"] != "" or donne["carte"] != "" or not donne["choix"].is_empty() or donne["texte"] != "" or donne["bug"]:
		_d.garder_un_avis(id, donne)


func _montrer_le_fichier() -> void:
	var colonne := _ouvrir("Fichier", 520.0)
	_titre(colonne, "Ton avis, dans un seul fichier")
	var chemin: String = _d.avis.preparer()
	if chemin == "":
		colonne.add_child(_texte("Le fichier n'a pas pu être écrit. Réessaie plus tard.", TAILLE_TEXTE, Color.WHITE))
	else:
		colonne.add_child(_texte("Le fichier est prêt sur ton ordinateur :", TAILLE_TEXTE, Color.WHITE))
		colonne.add_child(_texte(chemin.get_file(), TAILLE_OBJECTIF, Suivi.COULEUR_ATTEINT))
		colonne.add_child(_texte("Il contient tes avis et le journal de tes parties : ce que tu as fait dans le jeu, ta carte graphique et la taille de ta fenêtre. Le jeu ne l'envoie à personne : c'est toi qui choisis de le donner.", TAILLE_TEXTE, Color.WHITE))
	var rangee := _rangee_du_bas(colonne)
	if chemin != "":
		_bouton(rangee, "Dossier", "Ouvrir le dossier", func() -> void: OS.shell_show_in_file_manager(chemin))
	_bouton(rangee, "Fermer", "Retour au jeu", fermer).grab_focus()


# --- Morceaux --------------------------------------------------------------------------------

func _titre(parent: Control, texte: String) -> void:
	var titre := Label.new()
	titre.theme_type_variation = &"Titre"
	titre.add_theme_font_size_override("font_size", 22)
	titre.text = texte
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(titre)


# Avec son contour, il se lit sur le décor comme sur le papier des quatre styles.
func _texte(texte: String, taille: int, couleur: Color) -> Label:
	var ligne := Suivi.etiquette(texte, taille, couleur)
	ligne.custom_minimum_size.x = LARGEUR - 24.0 if _cadre == null else 60.0  # sans largeur, une lettre par ligne
	return ligne


func _bouton(parent: Control, nom: String, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.name = nom
	bouton.text = texte
	# En jeu, Espace saute : il ne doit pas aussi appuyer sur le dernier bouton cliqué.
	bouton.focus_mode = Control.FOCUS_ALL if _cadre != null else Control.FOCUS_NONE
	bouton.pressed.connect(action)
	BoutonCadre.habiller([bouton])
	parent.add_child(bouton)
	return bouton


func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or touche.echo:
		return
	if touche.physical_keycode == KEY_F1:
		_cachees = not _cachees
		get_tree().get_first_node_in_group(Petites.GROUPE).montrer_les_invitees(not _cachees)
		_d.noter("fenêtres %s" % ("cachées" if _cachees else "montrées"))
	elif touche.physical_keycode == KEY_F2:
		if est_ouvert():
			fermer()
		elif not get_tree().paused:
			ouvrir_la_liste()
	elif est_ouvert() and evenement.is_action_pressed("pause"):
		fermer()
	else:
		return
	get_viewport().set_input_as_handled()
