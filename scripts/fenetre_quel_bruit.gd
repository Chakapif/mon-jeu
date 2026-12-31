extends CanvasLayer
## =============================================================================
## fenetre_quel_bruit.gd — « Quel est ce bruit ? » : tout ce qui sonne en ce moment
## =============================================================================
## Ouverte par le bouton du panneau « À tester » (panneau_essais.gd). Une ligne par son
## qui joue dans l'arbre, d'où qu'il vienne (sons_qui_jouent.gd) : son nom en clair, d'où
## il vient, depuis quand, son fichier, son volume et sa distance. « Couper » le fait taire,
## « Remettre » le rend ; « Tout remettre » rend tout. Chaque geste va au journal, et
## l'ouverture y écrit la liste entière. Elle se met à jour deux fois par seconde, pause
## comprise. Échap ou « Fermer » la ferment.

const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const GROUPE := &"fenetres_ouvertes"  # Échap la ferme au lieu d'ouvrir le menu
const INTERVALLE_S := 0.5
const LARGEUR := 760.0

var panneau: PanelContainer
var lignes: VBoxContainer
var bouton_tout_remettre: Button
var _vide: Label
var _attente := 0.0


func _ready() -> void:
	layer = 6
	process_mode = PROCESS_MODE_ALWAYS
	_construire()
	panneau.visible = false


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir() -> void:
	add_to_group(GROUPE)
	panneau.visible = true
	_remplir()
	var liste: Array = _qui_joue().lister() if _qui_joue() != null else []
	get_node("/root/Debug").noter("fenetre", "ouverte : quel est ce bruit ?")
	get_node("/root/Debug").noter("sons", "quel est ce bruit ? %d son(s) : %s" % [liste.size(),
		"; ".join(PackedStringArray(liste.map(_en_une_ligne))) if not liste.is_empty() else "rien"])


func fermer() -> void:
	remove_from_group(GROUPE)
	panneau.visible = false


func _qui_joue() -> Node:
	return get_node_or_null("/root/Sons/QuiJoue")


func _process(delta: float) -> void:
	if not panneau.visible:
		return
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	_remplir()


func _remplir() -> void:
	var qui_joue := _qui_joue()
	var liste: Array = qui_joue.lister() if qui_joue != null else []
	for ancienne in lignes.get_children():
		lignes.remove_child(ancienne)
		ancienne.queue_free()
	_vide.visible = liste.is_empty()
	for d: Dictionary in liste:
		lignes.add_child(_rangee(d))


func _rangee(d: Dictionary) -> HBoxContainer:
	var rangee := HBoxContainer.new()
	rangee.add_theme_constant_override("separation", 10)
	var texte := Label.new()
	texte.name = "Texte"
	texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.text = "%s\n%s" % [d["nom"].left(1).to_upper() + d["nom"].substr(1), _details(d)]
	if d["coupe"]:
		texte.add_theme_color_override("font_color", Color(0.65, 0.68, 0.72))
	rangee.add_child(texte)
	var bouton := Button.new()
	bouton.name = "Remettre" if d["coupe"] else "Couper"
	bouton.text = "Remettre" if d["coupe"] else "Couper"
	bouton.focus_mode = Control.FOCUS_NONE
	var lecteur: Node = d["noeud"]
	bouton.pressed.connect(func() -> void:
		var qui_joue := _qui_joue()
		if qui_joue == null:
			return
		if qui_joue.est_coupe(lecteur):
			qui_joue.remettre(lecteur)
		else:
			qui_joue.couper(lecteur)
		_remplir())
	rangee.add_child(bouton)
	BoutonCadre.habiller([bouton])
	return rangee


# La deuxième ligne : d'où, depuis quand, le fichier, le volume, la distance.
func _details(d: Dictionary) -> String:
	var morceaux := PackedStringArray(["de " + d["origine"], "depuis %s" % _duree(d["depuis_s"]), d["fichier"],
		"%.0f dB (%s)" % [d["volume_db"], d["bus"]]])
	if d["boucle"]:
		morceaux.append("en boucle")
	if d["distance"] >= 0.0:
		morceaux.append("à %.0f m%s" % [d["distance"], ", trop loin pour s'entendre" if d["trop_loin"] else ""])
	if d["en_pause"]:
		morceaux.append("en pause")
	if d["coupe"]:
		morceaux.append("coupé")
	return " · ".join(morceaux)


func _en_une_ligne(d: Dictionary) -> String:
	return "%s (%s, depuis %s, %s, %.0f dB%s%s)" % [d["nom"], d["origine"], _duree(d["depuis_s"]), d["fichier"], d["volume_db"],
		", en boucle" if d["boucle"] else "", ", à %.0f m" % d["distance"] if d["distance"] >= 0.0 else ""]


static func _duree(s: float) -> String:
	if s < 60.0:
		return "%d s" % roundi(s)
	return "%d min %02d s" % [floori(s / 60.0), roundi(s) % 60]


func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.name = "QuelBruit"
	panneau.add_to_group("panneaux")
	panneau.theme_type_variation = &"FenetrePleine"
	panneau.mouse_force_pass_scroll_events = false
	add_child(panneau)
	panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.custom_minimum_size.x = LARGEUR
	panneau.offset_top = 62.0
	panneau.offset_bottom = 62.0
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 12)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 8)
	marge.add_child(contenu)
	var entete := Label.new()
	entete.text = "Quel est ce bruit ?"
	entete.theme_type_variation = &"Titre"
	entete.add_theme_font_size_override("font_size", 20)
	contenu.add_child(entete)
	var phrase := Label.new()
	phrase.text = "Tout ce qui sonne en ce moment, le plus ancien d'abord. Coupe une ligne : si le bruit s'arrête, c'est lui."
	phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phrase.add_theme_color_override("font_color", Color("#b9cbd8"))
	contenu.add_child(phrase)
	var defilement := ScrollContainer.new()
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.custom_minimum_size.y = 360.0
	contenu.add_child(defilement)
	lignes = VBoxContainer.new()
	lignes.name = "Lignes"
	lignes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lignes.add_theme_constant_override("separation", 6)
	defilement.add_child(lignes)
	_vide = Label.new()
	_vide.text = "Rien ne sonne."
	contenu.add_child(_vide)
	var boutons := HBoxContainer.new()
	boutons.alignment = BoxContainer.ALIGNMENT_END
	boutons.add_theme_constant_override("separation", 10)
	contenu.add_child(boutons)
	bouton_tout_remettre = _bouton(boutons, "Tout remettre", func() -> void:
		if _qui_joue() != null:
			_qui_joue().tout_remettre()
		_remplir())
	var fermer_ := _bouton(boutons, "Fermer", fermer)
	BoutonCadre.habiller([bouton_tout_remettre, fermer_])


func _bouton(parent: Node, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	parent.add_child(bouton)
	return bouton
