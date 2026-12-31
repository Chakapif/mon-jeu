extends CanvasLayer
## =============================================================================
## credits.gd — Échap > Crédits : qui a fait quoi, sous quelle licence, et où est le code
## =============================================================================
## Ouvert par menu_pause.gd. Rien n'est écrit ici : les auteurs sont ceux de assets/CREDITS.md
## et de assets/icones/CREDITS.md. Dans la version des joueurs, outils/livraison/fabriquer.py les
## range dans res://credits/ (en .txt, car les .md ne partent pas) ; chez nous, on lit les .md.
## Le lien vers le code de cette version est là, comme l'AGPL le demande. Le texte des licences
## est dans le dossier Licences du jeu. Ouvrir et fermer : une ligne au journal.

const SOURCES := [["res://credits/assets.txt", "res://assets/CREDITS.md"],
	["res://credits/icones.txt", "res://assets/icones/CREDITS.md"]]
const DEPOT := "https://github.com/Chakapif/mon-jeu"

var _texte: RichTextLabel


func _init() -> void:
	name = "Credits"
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS


## Ouvre les crédits par-dessus [param parent] ; rend la fenêtre.
static func ouvrir(parent: Node) -> Node:
	var fenetre: Node = load("res://scripts/livraison/credits.gd").new()
	parent.add_child(fenetre)
	return fenetre


func _ready() -> void:
	var fond := ColorRect.new()
	fond.color = Color(0, 0, 0, 0.85)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var marge := MarginContainer.new()
	marge.set_anchors_preset(Control.PRESET_FULL_RECT)
	for cote in ["left", "right", "top", "bottom"]:
		marge.add_theme_constant_override("margin_" + cote, 60)
	fond.add_child(marge)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 12)
	marge.add_child(colonne)
	_texte = RichTextLabel.new()
	_texte.name = "Texte"
	_texte.bbcode_enabled = true
	_texte.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_texte.selection_enabled = true
	_texte.meta_clicked.connect(func(lien: Variant) -> void: OS.shell_open(str(lien)))
	_texte.text = texte()
	colonne.add_child(_texte)
	var fermer := Button.new()
	fermer.name = "Fermer"
	fermer.text = "Fermer"
	fermer.custom_minimum_size = Vector2(200, 40)
	fermer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fermer.pressed.connect(fermer_les_credits)
	colonne.add_child(fermer)
	fermer.grab_focus()
	_noter("crédits ouverts (%d lignes)" % _texte.text.count("\n"))


func _unhandled_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		fermer_les_credits()


func fermer_les_credits() -> void:
	_noter("crédits fermés")
	queue_free()


func _noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug:
		debug.noter("interface", message)


## Tout le texte des crédits, en BBCode.
static func texte() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var code := DEPOT + ("/tree/" + version if version != "" else "")
	var lignes := PackedStringArray([
		"[font_size=28][b]%s[/b][/font_size]%s" % [ProjectSettings.get_setting("application/config/name", ""),
			"  " + version if version != "" else ""],
		"",
		"Ce jeu est libre : son code est sous licence AGPL version 3. Le code de cette version :",
		"[url=%s]%s[/url]" % [code, code],
		"Fait avec Godot Engine (godotengine.org), sous licence MIT.",
		"Le texte de chaque licence est dans le dossier Licences, à côté du jeu.",
		"Ce jeu est gratuit. Certains modèles interdisent la vente : ne le vendez pas.",
		"",
		"[b]Ce que d'autres ont fait, et que le jeu reprend[/b]",
	])
	for paire: Array in SOURCES:
		var chemin: String = paire[0] if FileAccess.file_exists(paire[0]) else paire[1]
		lignes.append_array(lire(FileAccess.get_file_as_string(chemin)))
		lignes.append("")
	return "\n".join(lignes)


## Un fichier de crédits (Markdown) en lignes lisibles : un tableau devient « élément — auteur — licence ».
static func lire(md: String) -> PackedStringArray:
	var lignes := PackedStringArray()
	var entete: PackedStringArray = []
	for brute: String in md.split("\n"):
		var l := brute.strip_edges()
		if l.begins_with("|"):
			var cases := Array(l.trim_prefix("|").trim_suffix("|").split("|")).map(
				func(c: String) -> String: return _propre(c))
			if cases.all(func(c: String) -> bool: return c.replace("-", "").replace(":", "") == ""):
				continue
			if entete.is_empty():
				entete = PackedStringArray(cases)
				continue
			lignes.append("• " + " — ".join(PackedStringArray(cases.slice(0, 3).filter(func(c: String) -> bool: return c != ""))))
		else:
			if l == "":
				entete = PackedStringArray()
			if l.begins_with("#"):
				lignes.append("[b]%s[/b]" % _propre(l.lstrip("# ")))
			elif l != "":
				lignes.append(_propre(l))
	return lignes


static func _propre(c: String) -> String:
	c = c.strip_edges().replace("**", "").replace("`", "").replace("[", "⟦").replace("]", "⟧")
	# [texte](lien) du Markdown, devenu ⟦texte⟧(lien) : on garde « texte (lien) ».
	var lien := RegEx.create_from_string("⟦([^⟧]*)⟧\\(([^)]*)\\)")
	c = lien.sub(c, "$1 ($2)", true)
	return c.replace("⟦", "(").replace("⟧", ")")
