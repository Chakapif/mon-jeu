extends SceneTree
## =============================================================================
## test_pilote_reserve.gd — Ce qui est réservé se trouve à pied, depuis une partie neuve
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pilote_reserve.gd
## Aucun nom ici : les lignes « réservé » de l'inventaire (outils/inventaire_release/
## inventaire.json) portent des empreintes, et ce pilote prend chaque fiche d'essai dont
## l'identifiant a l'une d'elles et qui a un lieu. Partie neuve sur la carte d'essai, le héros
## part de son point de départ et y va avec la seule touche « avancer » (il contourne ce qui
## l'arrête), puis appuie sur F. La trace de la fiche doit paraître au journal de partie.
## Aucune commande. Le héros ne prend pas de coups : on vérifie le chemin, pas un combat.

const Cartes := preload("res://scripts/cartes.gd")
const INVENTAIRE := "res://outils/inventaire_release/inventaire.json"
const FICHES := "res://scripts/bdd/data/fiches_essais/"
const ASSEZ_PRES_M := 1.5
const IMAGES_MAX := 60 * 240   # quatre minutes de marche au plus
const COINCE_M := 0.6          # moins que ça en une seconde : il contourne

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(vrai: bool, texte: String) -> void:
	print(("[OK]    " if vrai else "[ECHEC] ") + texte)
	_echecs += int(not vrai)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _empreinte(nom: String) -> String:
	return nom.sha256_text().left(16)


# Les fiches d'essai réservées qui ont un lieu : [identifiant caché, lieu, trace].
func _fiches_reservees() -> Array:
	var empreintes := {}
	for chose: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(INVENTAIRE))["choses"]:
		if chose.get("etat") == "réservé":
			for e: String in chose.get("empreintes", []):
				empreintes[e] = true
	var trouvees := []
	for fichier: String in DirAccess.get_files_at(FICHES):
		if not fichier.ends_with(".json"):
			continue
		var fiche: Variant = JSON.parse_string(FileAccess.get_file_as_string(FICHES + fichier))
		if fiche is Dictionary and empreintes.has(_empreinte(str(fiche.get("id", "")))) \
				and fiche.get("lieu") is Array and str(fiche.get("trace", "")) != "":
			var l: Array = fiche["lieu"]
			trouvees.append([_empreinte(fiche["id"]), Vector3(l[0], l[1], l[2]), str(fiche["trace"])])
	return trouvees


func _lancer() -> void:
	print("=== Le pilote du réservé ===")
	var fiches := _fiches_reservees()
	_verifier(not fiches.is_empty(), "au moins une fiche réservée a un lieu (%d)" % fiches.size())
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _lignes.append(texte))
	for fiche: Array in fiches:
		await _une_partie(fiche[0], fiche[1], RegEx.create_from_string(fiche[2]))
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _une_partie(cache: String, lieu: Vector3, trace: RegEx) -> void:
	print("\n-- réservé %s --" % cache)
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	var carte: Node = (load(Cartes.CARTES["essai"]["scene"]) as PackedScene).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _physique(30)
	var joueur: CharacterBody3D = carte.get_node("Player")
	var depart := joueur.global_position
	print("        départ %s, lieu à %.0f m" % [_xz(depart), _plat(depart, lieu)])
	_lignes.clear()

	var detour := 0          # images qui restent à contourner
	var cote := 1.0
	var avant := depart
	var images := 0
	Input.action_press("avancer")
	while images < IMAGES_MAX and _plat(joueur.global_position, lieu) > ASSEZ_PRES_M:
		root.get_node("Joueur").personnage.invulnerable = true
		var vers := lieu - joueur.global_position
		var cap := atan2(vers.x, vers.z)
		if detour > 0:
			cap += cote * deg_to_rad(75.0)
			detour -= 1
		joueur.cap = cap
		joueur.get_node("Knight").rotation.y = cap
		await physics_frame
		images += 1
		if images % 60 == 0:
			if _plat(joueur.global_position, avant) < COINCE_M and detour == 0:
				detour = 90
				cote = -cote
			avant = joueur.global_position
	Input.action_release("avancer")
	await _physique(20)
	var marche := images / 60.0
	_verifier(_plat(joueur.global_position, lieu) <= ASSEZ_PRES_M,
		"à pied, avec « avancer » seul : arrivé en %.0f s (reste %.1f m, à %s)" % [marche, _plat(joueur.global_position, lieu), _xz(joueur.global_position)])

	for enfonce: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_F
		e.physical_keycode = KEY_F
		e.pressed = enfonce
		root.push_input(e)
		await process_frame
	await _physique(10)
	var vue := _lignes.any(func(texte: String) -> bool: return trace.search(texte) != null)
	_verifier(vue, "F : la trace de sa fiche est au journal de partie")

	carte.queue_free()
	await _physique(5)


func _plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _xz(p: Vector3) -> String:
	return "(%.0f, %.0f)" % [p.x, p.z]
