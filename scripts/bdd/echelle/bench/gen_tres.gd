extends SceneTree
## Outil jetable : lit data/json/entrees.json et écrit l'équivalent .tres
## (un seul fichier, sous-ressources intégrées — voir res_defs/liste_entrees.gd).
##
## Usage : godot --headless --script res://gen_tres.gd -- <sous_dossier>
## (sous_dossier est relatif à res://data/, ex: n000001000 ; doit contenir
## json/entrees.json ; le .tres est écrit dans res://data/<sous_dossier>/tres/entrees.tres)

const ListeEntreesScript = preload("res_defs/liste_entrees.gd")
const EntreeDefScript = preload("res_defs/entree_def.gd")


func _init():
	var args := OS.get_cmdline_user_args()
	if args.size() < 1:
		push_error("Usage: gen_tres.gd -- <sous_dossier>")
		quit(1)
		return
	var dossier := "res://data/" + args[0]

	var chemin_json := dossier + "/json/entrees.json"
	var brut = JSON.parse_string(FileAccess.get_file_as_string(chemin_json))

	var liste := ListeEntreesScript.new()
	liste.entrees.resize(brut.size())
	var i := 0
	for e in brut:
		var r := EntreeDefScript.new()
		r.id = e.id
		r.nom = e.nom
		r.type = e.type
		r.valeur = int(e.valeur)
		r.poids = float(e.poids)
		r.rarete = e.rarete
		r.degats = int(e.degats)
		r.armure = int(e.armure)
		r.description = e.description
		var tags: Array[String] = []
		for t in e.tags:
			tags.append(t)
		r.tags = tags
		liste.entrees[i] = r
		i += 1

	DirAccess.make_dir_recursive_absolute(dossier + "/tres")
	var chemin_tres := dossier + "/tres/entrees.tres"
	var err := ResourceSaver.save(liste, chemin_tres)
	if err != OK:
		push_error("Echec ResourceSaver.save: %d" % err)
		quit(1)
		return
	print("OK : %d entrees -> %s" % [brut.size(), chemin_tres])
	quit()
