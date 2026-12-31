extends SceneTree
## =============================================================================
## test_appels_exportes.gd — Rien dans le jeu ne compte sur ce que seul l'éditeur sait faire
## =============================================================================
##   godot --headless --path . -s res://scripts/test_appels_exportes.gd
## Quelques fonctions de Godot répondent ici, et rendent vide ou refusent dans le jeu
## exporté, sans rien dire. Le jeu des joueurs peut alors se fermer net, alors que tous
## les essais sont verts : Vorndrak chez le montreur, au début de la quête 13.
## Ce contrôle relit le texte des scripts livrés, sans ouvrir de carte. Une exception a sa
## raison, et celle qui ne sert plus fait échouer aussi.
## Il ne voit pas tout : la preuve qu'une version marche reste de jouer son paquet.
## outils/verifier_scripts.gd fait le même contrôle, avec appels_refuses().

## Ce qui est refusé -> ce qui arrive une fois exporté (documentation et code de Godot 4.8).
const REFUSES := {
	"\\bget_property_default_value\\b": "rend vide ; mets la valeur dans une constante partagée",
	"\\b(has_)?source_code\\b": "vide : les scripts livrés n'ont plus leur texte",
	"\\bassert\\s*\\(": "retiré du programme livré, avec tout ce qu'il y a dedans",
	"\\bis_debug_build\\b": "faux chez le joueur, vrai dans tous nos essais",
	"\\b(get_stack|print_stack)\\s*\\(": "vide chez le joueur",
	"\\bEditor(Interface|Plugin|Script)\\b": "n'existe que dans l'éditeur",
	"\\.compress(_from_channels)?\\(\\s*Image\\.": "refusé, l'image reste comme elle était",
	"\\bImage\\.load_from_file\\(\\s*\"res://|(?<!\\bResourceLoader)\\.load\\(\\s*\"res://":
		"le fichier d'origine n'est pas dans le paquet ; passe par load() ou ResourceLoader",
}
## Script -> pourquoi il a le droit. Courte, et chaque ligne justifiée.
const EXCEPTIONS := {
	"res://scripts/sons.gd": "get_stack() : le nom du demandeur au journal ; « ? » chez le joueur",
	"res://scripts/portail_foudre.gd": "get_stack() : le nom du demandeur au journal ; rien chez le joueur",
	"res://scripts/galerie/modele_brut.gd": "compress() : s'il est refusé, l'image d'origine sert",
	"res://assets/effets/glacilux_fx/core/glacilux_effect_3d.gd": "EditorInterface : seulement si is_editor_hint()",
	"res://assets/effets/pyrolux_fx/core/pyrolux_effect_3d.gd": "EditorInterface : seulement si is_editor_hint()",
}
const DOSSIERS := ["res://scripts", "res://assets"]
## Ce que la fabrication du paquet laisse dehors : nos essais et nos bancs n'y sont pas.
const DEHORS := "res://outils/livraison/dehors.txt"
## Le code d'une ligne, sans le commentaire qui le suit : un # entre guillemets reste.
const CODE := "^(?:[^\"'#]|\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*')*"
## Le contrôle lui-même : ce qu'il doit voir, et ce qu'il doit laisser passer.
const VUS := ["var m = dragon.get_property_default_value(&\"modele\")", "assert(ouvrir())", "if OS.is_debug_build():",
	"for a in get_stack():", "script.source_code = \"\"", "image.compress(Image.COMPRESS_S3TC)", "Image.load_from_file(\"res://a.png\")",
	"image.load(\"res://a.png\")", "var c := \"#\"; assert(c)", "Engine.get_singleton(&\"EditorInterface\")"]
const LAISSES := ["# get_stack() : vide une fois exporté", "\t## assert(vrai)", "var a := 1  # assert(a)", "octets.compress(FileAccess.COMPRESSION_DEFLATE)",
	"ResourceLoader.load(\"res://a.tscn\")", "load(\"res://a.png\")", "Image.load_from_file(chemin)", "_assertion(1)", "fichier.load(chemin)"]

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	print("=== Ce que le jeu exporté ne sait pas faire ===")
	for ligne: String in VUS:
		_verifier(not trouver(ligne).is_empty(), "il voit : " + ligne)
	for ligne: String in LAISSES:
		_verifier(trouver(ligne).is_empty(), "il laisse : " + ligne.strip_edges())
	var livres := scripts_livres()
	_verifier(livres.size() > 900, "%d scripts livrés relus" % livres.size())
	_verifier(not livres.has("res://scripts/test_appels_exportes.gd") and livres.has("res://scripts/montrer.gd"), "les essais n'en sont pas, le jeu oui")
	for chemin: String in EXCEPTIONS:
		_verifier(livres.has(chemin) and not trouver(FileAccess.get_file_as_string(chemin)).is_empty(),
			"exception toujours utile : %s (%s)" % [chemin, EXCEPTIONS[chemin]])
	var refuses := appels_refuses()
	_verifier(refuses.is_empty(), "aucun script livré n'appelle ce qui est vide ou absent du jeu exporté%s" % (
		"" if refuses.is_empty() else ", sauf :\n          " + "\n          ".join(refuses)))
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


## Une ligne par appel refusé dans les scripts livrés, exceptions mises à part ; vide si tout va.
static func appels_refuses() -> PackedStringArray:
	var refuses: PackedStringArray = []
	for chemin in scripts_livres():
		if not EXCEPTIONS.has(chemin):
			for appel in trouver(FileAccess.get_file_as_string(chemin)):
				refuses.append(chemin.trim_prefix("res://") + appel)
	return refuses


## Les appels refusés de ce texte : « :ligne : appel, ce qui arrive une fois exporté ».
static func trouver(texte: String) -> PackedStringArray:
	var trouves: PackedStringArray = []
	var code := RegEx.create_from_string(CODE)
	for motif: String in REFUSES:
		var cherche := RegEx.create_from_string(motif)
		if cherche.search(texte) == null:
			continue
		var lignes := texte.split("\n")
		for i in lignes.size():
			var vu := cherche.search(code.search(lignes[i]).get_string())
			if vu != null:
				trouves.append(":%d : %s, %s" % [i + 1, vu.get_string(), REFUSES[motif]])
	return trouves


static func scripts_livres() -> PackedStringArray:
	var dehors := Array(FileAccess.get_file_as_string(DEHORS).split("\n")).map(
		func(l: String) -> String: return l.get_slice("#", 0).strip_edges()).filter(
		func(l: String) -> bool: return l != "" and not l.begins_with("+"))
	var livres: PackedStringArray = []
	var pile := DOSSIERS.duplicate()
	while not pile.is_empty():
		var ici: String = pile.pop_back()
		for sous in DirAccess.get_directories_at(ici):
			pile.append(ici.path_join(sous))
		for fichier in DirAccess.get_files_at(ici):
			var chemin := ici.path_join(fichier)
			var court := chemin.trim_prefix("res://")
			if fichier.ends_with(".gd") and not dehors.any(func(m: String) -> bool: return court.match(m) or court.begins_with(m + "/")):
				livres.append(chemin)
	livres.sort()
	return livres


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
