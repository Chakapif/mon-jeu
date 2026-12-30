extends SceneTree
## Toutes les commandes du chat et de la porte MCP, carte par carte, avec ce qu'elles déclarent.
##   godot --headless --path . -s res://outils/lister_commandes.gd -- [sortie.json] [carte…]
## Sans carte : jeu, essai et jeanzantest. Une ligne par commande : carte(s), lecture,
## hors_partie, chat, change la partie (Commandes.change_la_partie), description. Rien n'est lancé.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PAR_DEFAUT := ["jeu", "essai", "jeanzantest"]

var _vues := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var args := OS.get_cmdline_user_args()
	var sortie: String = args[0] if args.size() > 0 and args[0].ends_with(".json") else ""
	var cartes: Array = args.slice(1 if sortie != "" else 0)
	if cartes.is_empty():
		cartes = PAR_DEFAUT
	for carte: String in cartes:
		if not Cartes.CARTES.has(carte):
			printerr("carte inconnue : ", carte)
			continue
		await _ouvrir(Cartes.CARTES[carte]["scene"])
		for nom: String in Commandes._table:
			var fiche: Dictionary = Commandes._table[nom]["fiche"]
			var vue: Dictionary = _vues.get(nom, {"nom": nom, "cartes": [], "description": Commandes.description(nom),
				"fiche": not fiche.is_empty(), "lecture": fiche.get("lecture", false),
				"hors_partie": fiche.get("hors_partie", false), "chat": fiche.get("chat", true),
				"change_la_partie": Commandes.change_la_partie(nom)})
			vue["cartes"].append(carte)
			_vues[nom] = vue
	var noms := _vues.keys()
	noms.sort()
	var liste := noms.map(func(n: String) -> Dictionary: return _vues[n])
	for v: Dictionary in liste:
		print("/%s | %s | %s | %s" % [v["nom"], ",".join(v["cartes"]),
			"change la partie" if v["change_la_partie"] else ("lecture" if v["lecture"] else "hors partie"),
			("" if v["chat"] else "porte seulement ; ") + v["description"]])
	print("%d commandes" % liste.size())
	if sortie != "":
		var f := FileAccess.open(sortie, FileAccess.WRITE)
		f.store_string(JSON.stringify(liste, "\t") + "\n")
	quit(0)


func _ouvrir(chemin: String) -> void:
	var ancienne := current_scene
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready():
			break
	for i in 60:
		await physics_frame
