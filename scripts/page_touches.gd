extends VBoxContainer
## =============================================================================
## page_touches.gd — Échap > Options > Touches : changer ses touches
## =============================================================================
## Une page du menu de pause (menu_pause.gd). Les actions de touches.json, par thème, un
## bouton par thème en haut ; le thème « Arme » n'est là que si le joueur l'a déjà eue en
## main (Touches.vus). Clic sur la touche d'une ligne : la touche ou le bouton de souris
## suivant est pris ; Échap annule, un clic gauche ou droit aussi (ils restent à la caméra).
## Une touche déjà prise dans le même contexte : la page le dit et propose d'échanger.
## « ↺ » remet une ligne d'origine, « Tout remettre d'origine » toutes. Tout est écrit par
## touches.gd (autoload Touches), qui tient aussi le journal des changements ; ici, au
## journal, ce que fait le joueur dans la page.

signal retour

const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const LARGEUR := 600.0
const HAUTEUR_LISTE := 330.0

var _touches: Node
var _theme := "bouger"
var _onglets: HBoxContainer
var _liste: GridContainer
var _message: Label
var _choix: HBoxContainer
var _attendue := ""           ## l'action qui attend sa touche
var _proposee: InputEvent     ## la touche du conflit, en attente d'« Échanger »
var _avec := ""               ## l'action qui l'avait


func _ready() -> void:
	name = "PageTouches"
	_touches = get_node("/root/Touches")
	custom_minimum_size.x = LARGEUR
	add_theme_constant_override("separation", 8)
	var titre := Label.new()
	titre.theme_type_variation = &"Titre"
	titre.add_theme_font_size_override("font_size", 20)
	titre.text = "Touches"
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(titre)
	_onglets = HBoxContainer.new()
	_onglets.name = "Themes"
	_onglets.add_theme_constant_override("separation", 4)
	add_child(_onglets)
	var defile := ScrollContainer.new()
	defile.custom_minimum_size.y = HAUTEUR_LISTE
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(defile)
	_liste = GridContainer.new()
	_liste.name = "Liste"
	_liste.columns = 3
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override("h_separation", 10)
	_liste.add_theme_constant_override("v_separation", 4)
	defile.add_child(_liste)
	_message = Label.new()
	_message.name = "Message"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.y = 44
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)
	_choix = HBoxContainer.new()
	_choix.name = "Conflit"
	_choix.alignment = BoxContainer.ALIGNMENT_CENTER
	_choix.add_theme_constant_override("separation", 12)
	_choix.visible = false
	add_child(_choix)
	_bouton(_choix, "Échanger", echanger).name = "Echanger"
	_bouton(_choix, "Annuler", annuler).name = "Annuler"
	var bas := HBoxContainer.new()
	bas.alignment = BoxContainer.ALIGNMENT_CENTER
	bas.add_theme_constant_override("separation", 12)
	add_child(bas)
	_bouton(bas, "Tout remettre d'origine", remettre_tout).name = "ToutRemettre"
	_bouton(bas, "Retour", func() -> void: retour.emit()).name = "Retour"
	_touches.changees.connect(func(_a: String) -> void: _remplir())
	visibility_changed.connect(_sur_la_vue)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("touches", message)


func _sur_la_vue() -> void:
	if not is_visible_in_tree():
		if _attendue != "" or _proposee != null:
			_finir("page fermée")
		return
	_creer_les_onglets()
	_message.text = "Clic sur une touche pour la changer."
	if not _touches.a_dire.is_empty():
		# Une surprise trouvée dont le joueur avait pris la touche : la sienne, désormais.
		var dites: PackedStringArray = []
		for a: String in _touches.a_dire:
			dites.append("« %s » : %s" % [_touches.ligne(a)["nom"], _touches.nom(a)])
		_message.text = "Nouvelles touches, la leur était prise : %s." % ", ".join(dites)
		_noter("dit au joueur : %s" % ", ".join(dites))
		_touches.a_dire.clear()
		_touches.sauver()
	_noter("page ouverte, thèmes : %s" % ", ".join(_touches.themes_montres().map(func(t: Dictionary) -> String: return t["titre"])))
	(_onglets.get_child(0) as Button).grab_focus()


func _creer_les_onglets() -> void:
	for ancien in _onglets.get_children():
		_onglets.remove_child(ancien)
		ancien.queue_free()
	var montres: Array = _touches.themes_montres()
	if not montres.any(func(t: Dictionary) -> bool: return t["id"] == _theme):
		_theme = montres[0]["id"]
	var groupe := ButtonGroup.new()
	for theme: Dictionary in montres:
		var bouton := _bouton(_onglets, theme["titre"], choisir_le_theme.bind(theme["id"]))
		bouton.name = "Theme_" + theme["id"]
		bouton.toggle_mode = true
		bouton.button_group = groupe
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bouton.custom_minimum_size.y = 34
		bouton.set_pressed_no_signal(theme["id"] == _theme)
	_remplir()


func choisir_le_theme(id: String) -> void:
	if _attendue != "" or _proposee != null:
		_finir("autre thème")
	_theme = id
	_noter("thème : %s" % id)
	_remplir()


func _remplir() -> void:
	for ancien in _liste.get_children():
		_liste.remove_child(ancien)
		ancien.queue_free()
	for theme: Dictionary in _touches.themes_montres():
		if theme["id"] != _theme:
			continue
		for a: Array in theme["actions"]:
			var action: String = a[0]
			var nom := Label.new()
			nom.text = a[1]
			nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_liste.add_child(nom)
			var touche := _bouton(_liste, _touches.nom(action), attendre.bind(action))
			touche.name = "Touche_" + action
			touche.custom_minimum_size = Vector2(170, 32)
			if action == _attendue:
				touche.text = "…"
			var origine := _bouton(_liste, "↺", remettre.bind(action))
			origine.name = "Origine_" + action
			origine.custom_minimum_size = Vector2(36, 32)
			origine.tooltip_text = "Remettre d'origine : %s" % _nom_d_origine(action)
			origine.disabled = _touches.d_origine(action)


func _nom_d_origine(action: String) -> String:
	var noms: PackedStringArray = []
	for e: InputEvent in _touches.origine(action):
		noms.append(_touches.nom_de(e))
	return " ou ".join(noms) if not noms.is_empty() else "aucune"


# --- Prendre une touche ----------------------------------------------------------------

## La ligne de [param action] attend sa touche.
func attendre(action: String) -> void:
	if _proposee != null:
		_finir("autre ligne")
	_attendue = action
	var ligne: Dictionary = _touches.ligne(action)
	_message.text = "« %s » : appuie sur la nouvelle touche%s. Échap annule." % [ligne["nom"],
		" ou un bouton de la souris" if _touches.prend_la_souris(action) else ""]
	_noter("%s attend sa touche (avant : %s)" % [action, _touches.nom(action)])
	_remplir()


func _input(evenement: InputEvent) -> void:
	if _attendue == "" or not is_visible_in_tree():
		return
	if _proposee != null:  # l'échange attend sa réponse : Échap la refuse
		if evenement is InputEventKey and evenement.pressed and evenement.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			annuler()
		return
	if evenement is InputEventMouseMotion:
		return
	if not evenement.is_pressed() or evenement.is_echo():
		if evenement is InputEventKey or evenement is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if evenement is InputEventKey and evenement.physical_keycode == KEY_ESCAPE:
		_finir("Échap")
		_message.text = "Annulé : rien n'a changé."
		return
	if evenement is InputEventMouseButton and evenement.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_finir("clic")
		_message.text = "Annulé : les clics gauche et droit restent à la caméra et au combat."
		return
	var prise: InputEvent = _touches.depuis_appui(evenement, _attendue)
	if prise == null:
		if evenement is InputEventMouseButton:
			_message.text = "Ce bouton de la souris ne se donne pas ici. Une touche du clavier, ou Échap."
			_noter("%s : bouton de souris %d refusé" % [_attendue, evenement.button_index])
		return  # Alt ou Ctrl seuls : on attend la touche qui va avec
	prendre(_attendue, prise)


## [param action] prend [param prise] ; déjà prise dans le même contexte : la page propose d'échanger.
func prendre(action: String, prise: InputEvent) -> void:
	# Une surprise pas encore trouvée ne refuse jamais rien : elle cède (touches.gd), sans un mot.
	var autres := Array(_touches.conflits(action, prise)).filter(func(a: String) -> bool: return not _touches.cachee(a))
	if autres.is_empty():
		_attendue = ""
		_touches.changer(action, prise)
		_message.text = "« %s » : %s." % [_touches.ligne(action)["nom"], _touches.nom(action)]
		return
	_attendue = action
	_proposee = prise
	_avec = autres[0]
	var autre: Dictionary = _touches.ligne(_avec)
	_message.text = "%s sert déjà à « %s » (%s). Échanger : « %s » prendra %s." % [_touches.nom_de(prise),
		autre["nom"], autre["theme"], autre["nom"], _touches.nom(action)]
	_choix.visible = true
	_noter("conflit : %s voulait %s, déjà à %s ; échange proposé" % [action, _touches.nom_de(prise), _avec])
	(_choix.get_node("Echanger") as Button).grab_focus()


func echanger() -> void:
	if _proposee == null:
		return
	var action := _attendue
	var autre := _avec
	var prise := _proposee
	_attendue = ""
	_proposee = null
	_avec = ""
	_choix.visible = false
	_touches.echanger(action, autre, prise)
	_message.text = "Échangées : « %s » %s, « %s » %s." % [_touches.ligne(action)["nom"], _touches.nom(action),
		_touches.ligne(autre)["nom"], _touches.nom(autre)]


func annuler() -> void:
	_finir("Annuler")
	_message.text = "Annulé : rien n'a changé."


func _finir(pourquoi: String) -> void:
	if _attendue == "" and _proposee == null:
		return
	_noter("%s : annulé (%s), garde %s" % [_attendue, pourquoi, _touches.nom(_attendue)])
	_attendue = ""
	_proposee = null
	_avec = ""
	_choix.visible = false
	_remplir()


func attend() -> bool:
	return _attendue != "" or _proposee != null


func remettre(action: String) -> void:
	_finir("remise d'origine")
	_touches.remettre(action)
	_message.text = "« %s » : %s, d'origine." % [_touches.ligne(action)["nom"], _touches.nom(action)]


func remettre_tout() -> void:
	_finir("tout d'origine")
	_touches.remettre_tout()
	_message.text = "Toutes les touches sont d'origine."


func _bouton(parent: Control, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.custom_minimum_size.y = 36
	bouton.focus_mode = Control.FOCUS_ALL
	bouton.pressed.connect(action)
	BoutonCadre.habiller([bouton])
	parent.add_child(bouton)
	return bouton
