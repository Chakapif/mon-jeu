extends CanvasLayer
## =============================================================================
## credits.gd — Échap > Crédits : qui a fait quoi, sous quelle licence, et où est le code
## =============================================================================
## Ouvert par menu_pause.gd. Rien n'est écrit ici : les auteurs sont ceux de assets/CREDITS.md,
## de assets/icones/CREDITS.md et de assets/sons/provisoires/CREDITS.md. Dans la version des joueurs, outils/livraison/fabriquer.py les
## range dans res://credits/ (en .txt, car les .md ne partent pas) ; chez nous, on lit les .md.
## Le lien vers le code de cette version est là, comme l'AGPL le demande. Le texte des licences
## est dans le dossier Licences du jeu. Ouvrir et fermer : une ligne au journal.

const SOURCES := [["res://credits/assets.txt", "res://assets/CREDITS.md"],
	["res://credits/icones.txt", "res://assets/icones/CREDITS.md"],
	["res://credits/sons.txt", "res://assets/sons/provisoires/CREDITS.md"]]
## Une ligne ainsi marquée montre l'auteur, la page et la licence, sans le titre de l'œuvre.
const SANS_TITRE := "(à l’écran : sans titre)"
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
		"Certaines voix sont des voix de synthèse, faites par une machine.",
		"",
		"Ce que d'autres ont fait, et que le jeu reprend, souvent modifié, par auteur :",
		"",
	])
	lignes.append_array(auteurs())
	return "\n".join(lignes)


## Le même texte, sans BBCode (Licences/AUTEURS.txt et CREDITS.txt de la release).
static func texte_brut() -> String:
	var t := RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]").sub(texte(), "", true)
	return t + "\n"


## Une seule liste, rangée par nom d'auteur : « Auteur — « titre » (page) — licence ».
## Ni nos chemins de dossiers, ni rubriques : rien ne dit ce que le jeu contient ni où.
static func auteurs() -> PackedStringArray:
	var par_auteur := {}
	for paire: Array in SOURCES:
		var chemin: String = paire[0] if FileAccess.file_exists(paire[0]) else paire[1]
		for entree: Array in lire(FileAccess.get_file_as_string(chemin)):
			var qui: String = entree[0]
			if not par_auteur.has(qui):
				par_auteur[qui] = {"oeuvres": PackedStringArray(), "licences": PackedStringArray()}
			for o: String in entree[1]:
				if not o in par_auteur[qui]["oeuvres"]:
					par_auteur[qui]["oeuvres"].append(o)
			if entree[2] != "" and not entree[2] in par_auteur[qui]["licences"]:
				par_auteur[qui]["licences"].append(entree[2])
	var noms := par_auteur.keys()
	noms.sort_custom(func(a: String, b: String) -> bool: return a.to_lower() < b.to_lower())
	var lignes := PackedStringArray()
	for qui: String in noms:
		var e: Dictionary = par_auteur[qui]
		var morceaux := PackedStringArray([qui])
		if not e["oeuvres"].is_empty():
			morceaux.append(", ".join(e["oeuvres"]))
		if not e["licences"].is_empty():
			morceaux.append(", ".join(e["licences"]))
		lignes.append("• " + " — ".join(morceaux))
	return lignes


## Un fichier de crédits (Markdown) : [[auteur, [« titre » (page)…], licence]…], sans chemin.
## Un tableau « Élément | Auteur | Licence | … » donne une entrée par ligne ; le tableau des icônes
## (« Fichier | Icône d'origine | Auteur ») et celui des sons (« Titre d'origine | Auteur | Licence |
## Page ») aussi ; « Icons made by A, B and C. » une entrée par nom.
static func lire(md: String) -> Array:
	var entrees := []
	var colonnes := PackedStringArray()
	var licence_du_texte := ""
	var titre := RegEx.create_from_string("«\\s*([^»]+?)\\s*»(\\s*\\((https?://[^)\\s]+)\\))?")
	var lien_md := RegEx.create_from_string("\\[([^\\]]+)\\]\\((https?://[^)]+)\\)")
	var toutes := md.split("\n")
	for n in toutes.size():
		var l := toutes[n].strip_edges()
		if not l.begins_with("|"):
			if "CC BY 3.0" in l or "CC-BY 3.0" in l:
				licence_du_texte = "CC BY 3.0"
			if l.begins_with("**Icons made by"):
				var liste := l.replace("**", "").trim_prefix("Icons made by").trim_suffix(".").replace(" and ", ", ")
				for nom: String in liste.split(","):
					if nom.strip_edges() != "":
						entrees.append([nom.strip_edges(), ["icônes de game-icons.net"], licence_du_texte])
			elif l.begins_with("Merci tout de même à"):
				for nom: String in l.trim_prefix("Merci tout de même à").trim_suffix(".").replace(" et ", ", ").split(","):
					nom = RegEx.create_from_string("\\s*\\(www\\.[^)]*\\)").sub(nom, "").strip_edges()
					if nom != "":
						entrees.append([nom, [], "CC0"])
			continue
		var cases := PackedStringArray(Array(l.trim_prefix("|").trim_suffix("|").split("|")).map(
			func(c: String) -> String: return c.strip_edges()))
		if _separation(l):
			continue
		# Une ligne suivie de |---| est un en-tête ; il vaut jusqu'au tableau suivant, même après du texte.
		if n + 1 < toutes.size() and _separation(toutes[n + 1].strip_edges()):
			colonnes = cases
			continue
		var i_auteur := colonnes.find("Auteur")
		if i_auteur < 0 or i_auteur >= cases.size():
			continue
		var qui := _propre(cases[i_auteur])
		if qui == "" or qui.begins_with("voir ") or qui.begins_with("ceux ") or qui.begins_with("celles ") \
				or qui.ends_with(" de") or qui in ["nous", "le projet", "licence du projet", "mon-jeu", "voir"]:
			continue
		var oeuvres := []
		if colonnes.has("Icône d'origine"):
			entrees.append([qui, ["icônes de game-icons.net"], licence_du_texte])
			continue
		var des_sons := colonnes.has("Titre d'origine")
		if SANS_TITRE in l:
			var page := RegEx.create_from_string("https?://[^)\\s]+").search(cases[colonnes.find("Page")] if des_sons else cases[0])
			if page != null:
				oeuvres.append("%s (%s)" % ["un son" if des_sons else "un modèle", _page_courte(page.get_string())])
		elif des_sons and not "voix de synthèse" in l:  # une voix faite pour le jeu : son texte n'est pas un titre
			var ou: String = cases[colonnes.find("Page")]
			oeuvres.append("« %s »%s" % [_propre(cases[colonnes.find("Titre d'origine")]), " (%s)" % ou if ou.begins_with("http") else ""])
		for c in (cases.slice(0, i_auteur) if not des_sons and not SANS_TITRE in l else PackedStringArray()):
			for m in titre.search_all(c):
				oeuvres.append("« %s »%s" % [_sans_crochets(m.get_string(1)), " (%s)" % m.get_string(3) if m.get_string(3) != "" else ""])
			for m in lien_md.search_all(c):
				oeuvres.append("« %s » (%s)" % [_sans_crochets(m.get_string(1)), m.get_string(2)])
		var i_licence := colonnes.find("Licence")
		var licence := _propre(cases[i_licence]) if i_licence >= 0 and i_licence < cases.size() else licence_du_texte
		entrees.append([qui, oeuvres, RegEx.create_from_string("\\s*\\([^)]*\\)").sub(licence, "", true)])
	return entrees


static func _separation(l: String) -> bool:
	return l.begins_with("|") and l.replace("|", "").replace("-", "").replace(":", "").strip_edges() == "" and "-" in l


## La page d'un modèle Sketchfab sans son titre : son numéro suffit.
static func _page_courte(page: String) -> String:
	var numero := RegEx.create_from_string("^(https://sketchfab\\.com/3d-models/)\\S*?([0-9a-f]{32})$").search(page)
	return numero.get_string(1) + numero.get_string(2) if numero != null else page


## Un crochet serait lu comme du BBCode.
static func _sans_crochets(c: String) -> String:
	return c.replace("[", "(").replace("]", ")")


static func _propre(c: String) -> String:
	c = c.strip_edges().replace("**", "")
	c = RegEx.create_from_string("`[^`]*`").sub(c, "", true)  # nos chemins de dossiers
	c = RegEx.create_from_string("\\[([^\\]]*)\\]\\(([^)]*)\\)").sub(c, "$1", true)
	return c.replace("[", "(").replace("]", ")").strip_edges(true, true).trim_suffix(";").strip_edges()
