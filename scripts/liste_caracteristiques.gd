extends GridContainer
## Les six caractéristiques et l'armure, dans le profil (hud.gd, système
## « caracteristiques ») : le nom à gauche, la valeur à droite, d'où elle vient en
## info-bulle. Les lignes sont gardées : le profil se relit plusieurs fois par
## seconde, et refaire une ligne fermerait son info-bulle.

const TAILLE := 14


func _init() -> void:
	name = "Caracteristiques"
	columns = 2
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("h_separation", 24)
	add_theme_constant_override("v_separation", 0)


## [param lignes] : [{"nom", "valeur", "detail"}].
func afficher(lignes: Array) -> void:
	while get_child_count() < lignes.size() * 2:
		var texte := Label.new()
		texte.add_theme_font_size_override("font_size", TAILLE)
		texte.mouse_filter = Control.MOUSE_FILTER_STOP
		if get_child_count() % 2 == 1:
			texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(texte)
	for i in lignes.size():
		for cote in 2:
			var texte: Label = get_child(i * 2 + cote)
			texte.text = lignes[i][["nom", "valeur"][cote]]
			texte.tooltip_text = lignes[i]["detail"]
