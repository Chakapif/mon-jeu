extends SceneTree
## =============================================================================
## test_fiches_vides.gd — La réserve de Godot : on y ajoute, on n'y remplace rien, et au premier doute on s'éteint
## =============================================================================
##   godot --headless --path . -s res://scripts/test_fiches_vides.gd
## Ce que Godot en fait se prouve avec un écran (image pareille, fiches abîmées, versions fabriquées).

const Reserve := preload("res://scripts/matieres/reserve_allegee.gd")
const BASE := "user://essai_fiches/une_carte/"
const GODOT := "4.8-essai"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _fiche(nom: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(BASE + nom + ".cache")


func _mettre(nom: String, octets: PackedByteArray) -> void:
	var f := FileAccess.open(BASE + nom + ".cache", FileAccess.WRITE)
	f.store_buffer(octets)


func _a_neuf() -> void:
	DirAccess.make_dir_recursive_absolute(BASE)
	for nom in DirAccess.get_files_at(BASE):
		DirAccess.remove_absolute(BASE + nom)
	DirAccess.remove_absolute(Reserve.chemin_suivi)


func _lancer() -> void:
	print("=== Les fiches vides ===")
	Reserve.dossier = "user://essai_fiches"
	Reserve.chemin_suivi = "user://essai_fiches.cfg"
	Reserve.chemin_liste = "user://essai_empreintes.json"
	FileAccess.open(Reserve.chemin_liste, FileAccess.WRITE).store_string(JSON.stringify({"godot": GODOT, "empreintes": ["aaa", "bbb"]}))
	var vide := Reserve.fiche_vide()
	var pleine := vide.slice(0, 12)
	pleine.append_array("une vraie fiche de Godot, avec ses programmes dedans".to_utf8_buffer())
	_verifier(vide.size() == 28 and vide.slice(0, 4).get_string_from_ascii() == "GLSC" and vide.decode_u32(4) == 3 and vide.decode_u32(8) == 4, "la fiche vide a le format de Godot")

	_a_neuf()
	_mettre("aaa", pleine)
	var etat := Reserve.faire(GODOT)
	_verifier(etat.get("posees") == 1 and _fiche("aaa") == pleine and _fiche("bbb") == vide, "une fiche déjà là n'est pas touchée, l'autre est posée")
	_verifier("n'a pas ouvert sa carte" in Reserve.faire(GODOT).get("refus", "") and _fiche("aaa") == pleine and not FileAccess.file_exists(BASE + "bbb.cache"),
		"le jeu s'est arrêté avant la carte : nos fiches vides s'en vont, celles de Godot restent")
	_verifier("depuis un lancement" in Reserve.faire(GODOT).get("refus", "") and not FileAccess.file_exists(BASE + "bbb.cache"), "et c'est éteint sur ce PC")
	FileAccess.open(Reserve.chemin_liste, FileAccess.WRITE).store_string(JSON.stringify({"godot": "4.9", "empreintes": ["aaa", "bbb"]}))
	_verifier(Reserve.faire("4.9").get("posees") == 1, "un nouveau Godot, avec son relevé, a droit à un nouvel essai")
	Reserve.tout_va_bien(root.get_node("Debug"))
	_verifier(Reserve.faire("4.9").get("posees") == 0 and _fiche("bbb") == vide, "la carte ouverte, on continue, et il n'y a plus rien à poser")

	_a_neuf()
	_verifier("relevé fait pour" in Reserve.faire("5.0").get("refus", "") and DirAccess.get_files_at(BASE).is_empty(), "un autre Godot que celui du relevé : rien")
	var ailleurs := pleine.duplicate()
	ailleurs.encode_u32(4, 7)
	_mettre("ccc", ailleurs)
	_verifier("format attendu" in Reserve.faire("4.9").get("refus", "") and _fiche("ccc") == ailleurs and not FileAccess.file_exists(BASE + "aaa.cache"), "la réserve a un autre format : rien")
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Reserve.LISTE))
	_verifier(lu["empreintes"].size() > 150 and lu["empreintes"].all(func(e: String) -> bool: return e.length() == 40), "la vraie liste : %d empreintes" % lu["empreintes"].size())
	_verifier(lu["godot"] == Engine.get_version_info()["string"], "relevée avec le Godot d'aujourd'hui (%s)" % lu["godot"])
	_a_neuf()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
