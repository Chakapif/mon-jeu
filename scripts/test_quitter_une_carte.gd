extends SceneTree
## =============================================================================
## test_quitter_une_carte.gd — Quitter une carte ne laisse rien derrière elle
## =============================================================================
##   godot --headless --path . -s res://scripts/test_quitter_une_carte.gd
## Le jeu exporté plante là où l'éditeur n'écrit qu'une erreur. Deux fautes vues dans un paquet, le 31/12 :
## un script qui attend l'image suivante et reprend quand sa carte est déjà hors de l'arbre (get_tree() est
## null) ; une étiquette jamais mise dans l'arbre, donc jamais rendue, que le moteur détruit en fermant
## alors que son maillage est déjà parti.
## 1. Le témoin : change_scene_to_file() seul fait bien reprendre un script sans arbre.
## 2. Cartes.aller(), à chaque moment d'une image : plus jamais. Et la scène demandée est là.
## 3. Aucun script du jeu ne change de scène sans passer par lui.
## 4. Le porteur d'objets rend son étiquette, montrée ou non.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const SCENE := "user://test_quitter_une_carte_%d.tscn"
## Ceux qui n'ont pas de carte derrière eux (l'accueil), ou qui la rendent eux-mêmes (cartes.gd, le train).
const A_PART := ["accueil.gd", "cartes.gd", "voyage.gd"]
const ATTEND := """extends Node
func _ready():
	while true:
		await Engine.get_main_loop().process_frame
		if not is_inside_tree():
			Engine.set_meta(&"sans_arbre", int(Engine.get_meta(&"sans_arbre", 0)) + 1)
			return
"""

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var script := GDScript.new()
	script.source_code = ATTEND
	script.reload()
	for i in 2:
		var carte := Node.new()
		carte.name = "Carte%d" % i
		carte.set_script(script)
		var emballee := PackedScene.new()
		emballee.pack(carte)
		ResourceSaver.save(emballee, SCENE % i)
		carte.free()

	_verifier(await _reprises(physics_frame, change_scene_to_file) > 0,
		"le témoin : change_scene_to_file() seul fait reprendre un script sans arbre")
	for moment: Array in [["le pas de physique", physics_frame], ["l'image", process_frame], ["le dessin", null]]:
		var fois := await _reprises(moment[1], func(chemin: String) -> void: Cartes.aller(self, chemin))
		_verifier(fois == 0, "Cartes.aller() pendant %s : %d reprise(s) sans arbre" % [moment[0], fois])
	_les_scripts_passent_par_la()
	await _l_etiquette_du_porteur()

	for i in 2:
		DirAccess.remove_absolute(SCENE % i)
	print("--- %d echec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Combien de scripts reprennent hors de l'arbre, en passant d'une scène à l'autre après [param moment]
## (null : une minuterie, en fin d'image).
func _reprises(moment: Variant, partir: Callable) -> int:
	change_scene_to_file(SCENE % 0)
	for i in 5:
		await process_frame
	Engine.set_meta(&"sans_arbre", 0)
	if moment == null:
		await create_timer(0.05).timeout
	else:
		await moment
	partir.call(SCENE % 1)
	for i in 5:
		await process_frame
	_verifier(current_scene != null and current_scene.name == "Carte1", "la scène demandée est ouverte")
	return Engine.get_meta(&"sans_arbre")


func _les_scripts_passent_par_la() -> void:
	var dehors := PackedStringArray()
	for chemin in _scripts("res://scripts"):
		var nom := chemin.get_file()
		if nom in A_PART or nom.begins_with("test_") or nom.begins_with("photos_") or nom.begins_with("banc_") \
				or nom == "gestes_longue_vue.gd":  # des outils à nous, jamais dans une partie
			continue
		var texte := FileAccess.get_file_as_string(chemin)
		for ligne in texte.split("\n"):
			if not ligne.strip_edges().begins_with("#") and (ligne.contains(".change_scene_to_") or ligne.contains(".reload_current_scene")):
				dehors.append(chemin)
	_verifier(dehors.is_empty(), "tout le jeu change de carte par Cartes.aller() %s" % ", ".join(dehors))


func _scripts(dossier: String) -> PackedStringArray:
	var tous := PackedStringArray()
	for f in DirAccess.get_files_at(dossier):
		if f.ends_with(".gd"):
			tous.append(dossier + "/" + f)
	for d in DirAccess.get_directories_at(dossier):
		tous.append_array(_scripts(dossier + "/" + d))
	return tous


func _l_etiquette_du_porteur() -> void:
	var porteur: Node = (load("res://scripts/lieux/porteur.gd") as GDScript).new()
	var jamais_montree: Label3D = porteur.consigne
	porteur.free()
	_verifier(not is_instance_valid(jamais_montree), "l'étiquette jamais montrée part avec son porteur")
	porteur = (load("res://scripts/lieux/porteur.gd") as GDScript).new()
	var heros := Node3D.new()
	var montree: Label3D = porteur.consigne
	heros.add_child(montree)
	porteur.free()
	_verifier(is_instance_valid(montree), "montrée, elle part avec le héros, pas avant")
	heros.free()
	await process_frame
