extends CanvasLayer
## =============================================================================
## panneau_essais.gd — F2 : la liste à cocher, à droite sous la minimap
## =============================================================================
## Posé sur la carte d'essai et au grand siège (scenes/essais/panneau.tscn). Il montre liste_a_tester.gd :
## ce qu'il y a à tester, ou les fiches d'essai sur une carte sans liste. Une
## ligne se coche seule quand l'essai est fait. Ses deux boutons disent l'avis du joueur : ✓ ça
## va, ✗ ça ne va pas. La croix prend une photo et ouvre le chat pour dire quoi, si on veut
## (terminal_test.gd, capturer_et_commenter) ; tout part au chat et au journal. F2 et le
## bouton sous la minimap la montrent ou la cachent ; vide, elle disparaît. Quand un
## combat cache la minimap, la liste se cache avec elle. Là où une liste est livrée avec
## le jeu, F2 passe de cette liste au catalogue des fiches, puis cache tout. Une ligne qui a un
## « retour » change son bouton en « Revenir » ; si elle cache la liste, il reste seul à l'écran.
## Une quête a un combat en cours : sous le titre, « Arrêter ce combat » (ou « Reprendre ce
## combat ») et « Passer cette quête » (histoire.gd) ; rien à taper.
## Même allure que le suivi des quêtes, en face (suivi_quetes.gd). Elle passe sous les
## fenêtres et ne prend la souris que sur ses cases et ses boutons « Y aller ».

const ListeATester := preload("res://scripts/liste_a_tester.gd")
const Suivi := preload("res://scripts/suivi_quetes.gd")
const FenetreQuelBruit := preload("res://scripts/fenetre_quel_bruit.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"

const LARGEUR := Suivi.LARGEUR
const MARGE := 16.0           # du bord droit, comme la minimap
const ECART := 8.0            # sous la minimap et ses boutons
const SOUS_LES_IMAGES := 24.0 # « Revenir » : sous les images par seconde
const PLACE_DU_BAS := 80.0    # les boutons Journal, Sac, Profil et Carte
const LARGEUR_AIDE := 480.0
const TAILLE_AIDE := 13
const COULEUR_COCHEE := Color(0.7, 0.73, 0.76, 0.85)
const COULEUR_VA_PAS := Color(1.0, 0.62, 0.56)
## Les cases de Godot sont sombres : vides, elles ne se voient pas sur ce fond.
const DESSIN := "<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16' fill='none'>" \
	+ "<rect x='1.5' y='1.5' width='13' height='13' rx='2.5' fill='#000' fill-opacity='.4' stroke='#d5dae0'/>%s</svg>"
const COCHE := "<path d='M4.4 8.3l2.5 2.6 4.8-5.4' stroke='%s' stroke-width='2'/>"
const CROIX := "<path d='M5.2 5.2l5.6 5.6M10.8 5.2l-5.6 5.6' stroke='%s' stroke-width='2'/>"
const ETEINT := "#8a929c"  # le bouton qu'on n'a pas choisi : lisible, sans crier
const VERT := "#7dff8a"
const ROUGE := "#ff6b5e"

## Ce qu'il faut faire et regarder, ligne par ligne : au survol de ses boutons.
const DETAILS := "res://scripts/bdd/data/a_tester_details.json"

static var _details = null  # lu une fois : {id: {"faire", "regarder"}}
static var _cachee := false  # le choix tient quand la carte se recharge (mort, réglage)

var liste: ListeATester
var _bouton: Button
var _cadre: PanelContainer
var _titre: Label
var _journal: Label  # sous le titre : le fichier où tout va
var quel_bruit: Button  # « Quel est ce bruit ? » : tout ce qui sonne, à couper ligne par ligne
var fenetre_quel_bruit: CanvasLayer
var _defilement: ScrollContainer
var _contenu: VBoxContainer
var _zone: Control  # la minimap et ce qui est écrit dessous
var _voulue := false
var _cochees := {}  # déjà montrées cochées
var _a_rendre := {}  # la ligne lancée qui a un « retour », tant qu'on n'est pas revenu
var _parti := false  # elle a caché la minimap : la liste n'est plus là pour revenir
var _retour: Button  # « Revenir », seul à l'écran pendant ce temps
var _montrees: Array[Dictionary] = []  # les lignes dont les rangées sont posées
var _combat: HBoxContainer  # les boutons du combat d'une quête
var _arret: Button          # « Arrêter ce combat », ou « Reprendre ce combat »
var _veille_combat := 0.0


## Une case ; son info-bulle dit comment faire l'essai. Aussi dans la découverte guidée.
class Case extends CheckBox:
	static var _vide := DPITexture.create_from_string(DESSIN % "")
	static var _faite := DPITexture.create_from_string(DESSIN % (COCHE % VERT))

	func _init() -> void:
		_dessiner(_vide, _faite)

	func _dessiner(vide: Texture2D, faite: Texture2D) -> void:
		add_theme_icon_override("unchecked", vide)
		add_theme_icon_override("checked", faite)
		for etat in ["normal", "hover", "pressed", "hover_pressed"]:
			add_theme_stylebox_override(etat, StyleBoxEmpty.new())

	func _make_custom_tooltip(texte: String) -> Object:
		var aide := Label.new()
		aide.text = texte
		aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		aide.add_theme_font_size_override("font_size", TAILLE_AIDE)
		aide.add_theme_constant_override("line_spacing", 0)
		# Godot la place avant de replier le texte : sans sa hauteur, elle sort de l'écran.
		aide.custom_minimum_size = get_theme_font("font", "Label").get_multiline_string_size(
			texte, HORIZONTAL_ALIGNMENT_LEFT, LARGEUR_AIDE, TAILLE_AIDE).max(Vector2(LARGEUR_AIDE, 0))
		return aide


## Le ✓ d'une ligne : la coche se voit aussi avant d'être choisie.
class Oui extends Case:
	static var _propose := DPITexture.create_from_string(DESSIN % (COCHE % ETEINT))

	func _init() -> void:
		_dessiner(_propose, _faite)


## La ✗ d'une ligne.
class Croix extends Case:
	static var _sans := DPITexture.create_from_string(DESSIN % (CROIX % ETEINT))
	static var _dite := DPITexture.create_from_string(DESSIN % (CROIX % ROUGE))

	func _init() -> void:
		_dessiner(_sans, _dite)


func _ready() -> void:
	layer = 0  # sous le HUD et toutes les fenêtres
	process_mode = PROCESS_MODE_ALWAYS  # à jour pendant la pause du chat
	liste = ListeATester.new()
	add_child(liste)
	_creer_cadre()
	_bouton = Button.new()
	_bouton.name = "BoutonEssais"
	_bouton.text = "Essais (F2)"
	_bouton.focus_mode = Control.FOCUS_NONE
	_bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bouton.pressed.connect(basculer)
	_zone = get_tree().get_first_node_in_group("zone_minimap") as Control
	(_zone if _zone != null else self).add_child(_bouton)
	if _zone != null:
		_zone.item_rect_changed.connect(_placer)
		_zone.visibility_changed.connect(_montrer)
	_retour = Button.new()
	_retour.name = "Revenir"
	_retour.text = "Revenir"
	_retour.focus_mode = Control.FOCUS_NONE
	_retour.visible = false
	_retour.pressed.connect(revenir)
	_retour.add_to_group("coin_de_la_minimap")  # l'objectif de l'histoire se met dessous (ecran_histoire.gd)
	add_child(_retour)
	_retour.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGE))
	_retour.position.y += SOUS_LES_IMAGES
	get_viewport().size_changed.connect(_placer)
	_contenu.minimum_size_changed.connect(_placer)

	# Une liste à tester est là d'office ; le catalogue des fiches, sur demande.
	_voulue = liste.est_a_tester() and not _cachee
	for ligne in liste.lignes:
		_cochees[ligne["id"]] = liste.avis_de(ligne["id"])
	_actualiser()
	# Différé : une case cliquée ne disparaît pas pendant son propre clic.
	liste.change.connect(_actualiser, CONNECT_DEFERRED)


func _creer_cadre() -> void:
	_cadre = PanelContainer.new()
	_cadre.name = "Liste"
	_cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cadre.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_cadre.offset_left = -MARGE - LARGEUR
	_cadre.offset_right = -MARGE
	_cadre.theme_type_variation = &"FondSuivi"
	add_child(_cadre)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 2)
	_cadre.add_child(colonne)
	_titre = Suivi.etiquette("", Suivi.TAILLE_TITRE, Suivi.COULEUR_TITRE)
	colonne.add_child(_titre)
	_journal = Suivi.etiquette("", Suivi.TAILLE_LIGNE - 3, COULEUR_COCHEE)
	_journal.name = "Journal"
	_journal.text = fichier_du_journal()
	colonne.add_child(_journal)
	quel_bruit = Button.new()
	quel_bruit.name = "QuelBruit"
	quel_bruit.text = "Quel est ce bruit ?"
	quel_bruit.focus_mode = Control.FOCUS_NONE
	quel_bruit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quel_bruit.pressed.connect(ouvrir_quel_bruit)
	colonne.add_child(quel_bruit)
	_combat = HBoxContainer.new()
	_combat.name = "CombatDeQuete"
	_combat.visible = false
	colonne.add_child(_combat)
	_arret = Button.new()
	_arret.name = "ArreterCeCombat"
	_arret.focus_mode = Control.FOCUS_NONE
	_arret.pressed.connect(arreter_ou_reprendre)
	_combat.add_child(_arret)
	var passer := Button.new()
	passer.name = "PasserCetteQuete"
	passer.text = "Passer cette quête"
	passer.focus_mode = Control.FOCUS_NONE
	passer.pressed.connect(passer_la_quete)
	_combat.add_child(passer)
	_defilement = ScrollContainer.new()
	_defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(_defilement)
	_contenu = VBoxContainer.new()
	_contenu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contenu.add_theme_constant_override("separation", 3)
	_defilement.add_child(_contenu)


# Une ligne qui se coche en plein combat ne refait que sa rangée : les refaire toutes
# (plus de cent) coûte cher, même liste fermée.
func _actualiser() -> void:
	if liste.lignes != _montrees:
		_montrees = liste.lignes.duplicate()
		for ancienne in _contenu.get_children():
			_retirer(ancienne)
		for ligne in _montrees:
			_contenu.add_child(_rangee(ligne, _cochees.get(ligne["id"], "")))
	var faites := 0
	for i in _montrees.size():
		var id: String = _montrees[i]["id"]
		var avis: String = liste.avis_de(id)
		if avis != "":
			faites += 1
		if avis == _cochees.get(id, ""):
			continue
		_cochees[id] = avis
		_retirer(_contenu.get_child(i))
		var rangee := _rangee(_montrees[i], avis)
		_contenu.add_child(rangee)
		_contenu.move_child(rangee, i)
		if avis == ListeATester.VA:
			Suivi.eclat(rangee.get_node("Texte"))
	var tout := faites == liste.lignes.size()
	_titre.text = "%s  %d/%d" % ["À tester" if liste.est_a_tester() else "Essais jouables",
		faites, liste.lignes.size()]
	_titre.add_theme_color_override("font_color", Suivi.COULEUR_ATTEINT if tout else Suivi.COULEUR_TITRE)
	_bouton.visible = not liste.lignes.is_empty()
	_journal.visible = liste.est_a_tester()
	_journal.text = fichier_du_journal()  # le fichier s'ouvre après la liste
	_placer()  # sa ligne prend de la place au-dessus des autres
	_montrer()


## La liste de tout ce qui sonne (fenetre_quel_bruit.gd) ; un deuxième clic la referme.
func ouvrir_quel_bruit() -> void:
	if fenetre_quel_bruit == null:
		fenetre_quel_bruit = FenetreQuelBruit.new()
		fenetre_quel_bruit.name = "FenetreQuelBruit"
		add_child(fenetre_quel_bruit)
	if fenetre_quel_bruit.est_ouverte():
		fenetre_quel_bruit.fermer()
	else:
		fenetre_quel_bruit.ouvrir()


func _process(delta: float) -> void:
	_veille_combat -= delta
	if _veille_combat > 0.0:
		return
	_veille_combat = 0.5
	var histoire := get_node_or_null("/root/Histoire")
	var montre: bool = histoire != null and (histoire.combat_en_pause or histoire.combat_en_cours())
	if montre:
		_arret.text = "Reprendre ce combat" if histoire.combat_en_pause else "Arrêter ce combat"
	if montre != _combat.visible:
		_combat.visible = montre
		_placer()


## « Arrêter ce combat » : la vague s'en va, la quête attend ; « Reprendre ce combat ».
func arreter_ou_reprendre() -> void:
	var histoire := get_node_or_null("/root/Histoire")
	if histoire == null:
		return
	var texte: String = histoire.reprendre_le_combat("bouton « Reprendre ce combat »") if histoire.combat_en_pause \
		else histoire.arreter_le_combat("bouton « Arrêter ce combat »")
	_dire(texte)
	_veille_combat = 0.0


## « Passer cette quête » : toutes ses étapes faites, la suivante commence.
func passer_la_quete() -> void:
	var histoire := get_node_or_null("/root/Histoire")
	if histoire != null:
		_dire(histoire.passer_la_quete("bouton « Passer cette quête »"))
	_veille_combat = 0.0


func _dire(texte: String) -> void:
	var chat := get_tree().get_first_node_in_group("terminal")
	if chat != null:
		chat.noter(texte)


func _retirer(rangee: Node) -> void:
	_contenu.remove_child(rangee)
	rangee.queue_free()


func _rangee(ligne: Dictionary, avis: String) -> HBoxContainer:
	var fiche: Dictionary = liste.fiche_de(ligne)
	var rangee := HBoxContainer.new()
	rangee.name = ligne["id"]
	rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rangee.add_theme_constant_override("separation", 4)
	var detail := detail_de(ligne["id"])
	for bouton: Case in [Oui.new(), Croix.new()]:
		var le_sien := ListeATester.VA if bouton is not Croix else ListeATester.VA_PAS
		bouton.name = "Case" if le_sien == ListeATester.VA else "Croix"
		bouton.button_pressed = avis == le_sien
		bouton.focus_mode = Control.FOCUS_NONE
		bouton.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		bouton.tooltip_text = detail + ("Ça va" if le_sien == ListeATester.VA else "Ça ne va pas : une photo, et dis quoi si tu veux")
		if not fiche.is_empty():
			bouton.tooltip_text += "\n\n%s\n\n%s %s" % [fiche["description"], fiche["ou"], fiche["comment"]]
		bouton.pressed.connect(juger.bind(ligne, le_sien))
		rangee.add_child(bouton)
	var couleur := COULEUR_COCHEE if avis == ListeATester.VA else COULEUR_VA_PAS if avis == ListeATester.VA_PAS else Color.WHITE
	var texte := Suivi.etiquette(ligne["texte"], Suivi.TAILLE_LIGNE, couleur)
	texte.name = "Texte"
	texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rangee.add_child(texte)
	if not ligne["lieu"].is_empty() or ligne["commande"] != "":
		var aller := Button.new()
		aller.name = "Aller"
		aller.text = _nom_du_bouton(ligne)
		aller.focus_mode = Control.FOCUS_NONE
		aller.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		aller.add_theme_font_size_override("font_size", 12)
		aller.tooltip_text = detail + ligne["commande"]
		aller.pressed.connect(_appuyer.bind(ligne))
		rangee.add_child(aller)
	return rangee


## Le clic sur ✓ ou ✗ : le même bouton une seconde fois retire l'avis. ✗ prend une photo et ouvre le
## chat pour une phrase, facultative ; sans chat libre, l'avis reste au journal seul.
func juger(ligne: Dictionary, avis: String) -> void:
	var voulu := "" if liste.avis_de(ligne["id"]) == avis else avis
	liste.donner_avis(ligne["id"], voulu)
	if voulu != ListeATester.VA_PAS:
		return
	var chat := get_tree().get_first_node_in_group("terminal")
	var titre := "✗ " + str(ligne["texte"])
	if chat == null or not chat.capturer_et_commenter({"titre": titre, "a_tester": ligne["id"], "avis": voulu}):
		get_node("/root/Debug").noter("avis", "%s : sans photo ni phrase, le chat est occupé" % ligne["id"])


## Les deux phrases de la ligne [param id] (a_tester_details.json), une par ligne, puis une ligne
## vide ; "" si elle n'en a pas.
static func detail_de(id: String) -> String:
	if _details == null:
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(DETAILS)) if FileAccess.file_exists(DETAILS) else null
		_details = lu["lignes"] if lu is Dictionary and lu.get("lignes") is Dictionary else {}
	var sien: Dictionary = _details.get(id, {})
	return "" if sien.is_empty() else "%s\n%s\n\n" % [sien.get("faire", ""), sien.get("regarder", "")]


## En haut de la liste : où vont les ✓, les ✗ et les remarques. Un seul fichier à envoyer.
func fichier_du_journal() -> String:
	# La carte se referme : le panneau n'est déjà plus dans l'arbre.
	var debug := get_node_or_null("/root/Debug") if is_inside_tree() else null
	var journal: Node = debug.module("log") if debug != null else null
	if journal == null:
		return "Journal éteint : ✓ et ✗ restent dans la liste"
	return "✓, ✗ et remarques : logs/%s" % journal.chemin_a_cote("partie_", ".log").get_file()


# Entre la minimap et les boutons du bas. Trop longue, elle défile.
func _placer() -> void:
	if not is_inside_tree():
		return
	var haut := MARGE
	if _zone != null:
		haut = _zone.get_global_rect().end.y + ECART
	_cadre.offset_top = haut
	_cadre.offset_bottom = haut  # sa hauteur : celle de son contenu
	var place := get_viewport().get_visible_rect().size.y - haut - PLACE_DU_BAS \
		- _cadre.get_theme_stylebox("panel").get_minimum_size().y - _titre.get_combined_minimum_size().y \
		- (_journal.get_combined_minimum_size().y + 2.0 if _journal.visible else 0.0) \
		- (_combat.get_combined_minimum_size().y + 2.0 if _combat.visible else 0.0) \
		- (quel_bruit.get_combined_minimum_size().y + 2.0)  # 2 : l'écart de la colonne
	var contenu := _contenu.get_combined_minimum_size().y
	_defilement.custom_minimum_size.y = clampf(contenu, 0.0, maxf(place, 0.0))
	# Il ne prend la molette que s'il y a de quoi défiler ; les clics passent toujours.
	_defilement.mouse_filter = Control.MOUSE_FILTER_PASS if contenu > place else Control.MOUSE_FILTER_IGNORE


func est_ouvert() -> bool:
	return _cadre.visible


func _sans_minimap() -> bool:
	return _zone != null and not _zone.is_visible_in_tree()


func basculer() -> void:
	if _sans_minimap():
		return
	if liste.lignes.is_empty():
		var chat := get_tree().get_first_node_in_group("terminal")
		if chat != null:
			chat.noter("Rien à tester pour l'instant")
		return
	if liste.sorte == ListeATester.LIVREE and _voulue:
		liste.catalogue = true  # elle, puis toutes les fiches, puis rien
	else:
		liste.catalogue = false
		_voulue = not _voulue
	liste.relire()
	_cachee = not _voulue
	_montrer()


func _montrer() -> void:
	if _parti and not _sans_minimap():
		_parti = false  # revenu, par le bouton ou autrement
		_rendre({})
	_retour.visible = _parti
	_cadre.visible = _voulue and not liste.lignes.is_empty() and not _sans_minimap()
	_placer()
	# Le catalogue des fiches se ferme avec Échap ; la liste à tester reste en jeu.
	if _cadre.visible and not liste.est_a_tester():
		add_to_group(GROUPE)
	elif is_in_group(GROUPE):
		remove_from_group(GROUPE)


func _nom_du_bouton(ligne: Dictionary) -> String:
	return "Revenir" if _a_rendre.get("id", "") == ligne["id"] else "Y aller"


func _appuyer(ligne: Dictionary) -> void:
	if _a_rendre.get("id", "") == ligne["id"]:
		revenir()
	else:
		essayer(ligne)


# La ligne à défaire, {} s'il n'y en a plus : son bouton change de nom.
func _rendre(ligne: Dictionary) -> void:
	_a_rendre = ligne
	for i in mini(_montrees.size(), _contenu.get_child_count()):
		var aller := _contenu.get_child(i).get_node_or_null("Aller") as Button
		if aller != null:
			aller.text = _nom_du_bouton(_montrees[i])


## « Revenir » : lance la commande qui défait la ligne en cours.
func revenir() -> void:
	var commande: String = _a_rendre.get("retour", "")
	_rendre({})
	_parti = false
	_retour.visible = false
	var chat := get_tree().get_first_node_in_group("terminal")
	if commande != "" and chat != null:
		chat.lancer(commande, "bouton « Revenir »")


## Le bouton d'une ligne : le lieu d'abord, puis la commande, par le registre.
## Rejouer : le combat où il mène recommence toujours, boss debout, même déjà battu dans
## la partie (LieuVivant.remettre_debout : la partie garde sa victoire). La ligne qui choisit
## elle-même l'étape du lieu (« /lieu sorcier ouvert ») la garde, la partie aussi.
func essayer(ligne: Dictionary) -> void:
	var choisis := {}  # les lieux dont la ligne a choisi l'étape
	var gardes: Dictionary = get_node("/root/Sauvegarde").lieux.duplicate(true)  # avant la ligne
	var vivants := get_tree().get_nodes_in_group(LieuVivant.GROUPE)
	var notes := {}
	for vivant in vivants:
		notes[vivant] = func(_avant: String, _apres: String) -> void: choisis[vivant] = true
		vivant.etape_changee.connect(notes[vivant])
	var lieu: Array = ligne["lieu"]
	if not lieu.is_empty():
		y_aller(Vector3(lieu[0], lieu[1], lieu[2]))
	var chat := get_tree().get_first_node_in_group("terminal")
	if ligne["commande"] != "" and chat != null:
		_rendre(ligne if ligne["retour"] != "" else {})
		chat.lancer(ligne["commande"], "bouton « Y aller »")
		_parti = _sans_minimap() and not _a_rendre.is_empty()
		_montrer()
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	for vivant in vivants:  # sans type : la ligne a pu en effacer un (carte rechargée)
		if not is_instance_valid(vivant):
			continue
		vivant.etape_changee.disconnect(notes[vivant])
		if choisis.has(vivant) or joueur != null and vivant.y_est(joueur.global_position):
			vivant.remettre_debout("bouton « Y aller » de « %s »" % ligne["id"], gardes.get(vivant.id), not choisis.has(vivant))


## Le portail : pose le joueur au point demandé.
func y_aller(point: Vector3) -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null:
		return
	joueur.global_position = point
	joueur.velocity = Vector3.ZERO
	get_node("/root/Debug").noter("essai", "y aller : %s" % get_node("/root/Debug").lieu(point))


func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	var f2 := touche != null and touche.pressed and not touche.echo and touche.is_action_pressed("liste_essais")
	if f2 or (is_in_group(GROUPE) and evenement.is_action_pressed("pause")):
		basculer()
		get_viewport().set_input_as_handled()
