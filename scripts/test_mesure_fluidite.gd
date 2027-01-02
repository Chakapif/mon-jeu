extends SceneTree
## =============================================================================
## test_mesure_fluidite.gd — La mesure à bouton : elle ne touche à rien du joueur et remet tout en place
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mesure_fluidite.gd
## Le trajet entier (le jeu fermé puis rouvert trois fois) se joue avec un écran, hors des tests.

const Relance := preload("res://scripts/mesure/relance.gd")
const Mesure := preload("res://scripts/mesure/mesure_fluidite.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _lancer() -> void:
	print("=== Mesurer la fluidité ===")
	_verifier(Relance.demandee(PackedStringArray(["--carte=essai"])).is_empty(), "un lancement ordinaire n'est pas une mesure")
	_verifier(Relance.demandee(PackedStringArray(["--debug", "--mesure-fluidite=avec:C:/Dossier à moi/x"])) == PackedStringArray(["avec", "C:/Dossier à moi/x"]), "un chemin Windows, avec ses deux points et ses espaces, se lit en entier")
	_verifier(Relance.demandee(PackedStringArray(["--mesure-fluidite=autre:/x"])).is_empty(), "ni « sans » ni « avec » : ignoré")

	var chemin := Relance._fichier_de_la_limite()
	var avant: Variant = FileAccess.get_file_as_string(chemin) if FileAccess.file_exists(chemin) else null
	for deja: Variant in [null, "[autoload]\n\nA=\"*res://a.gd\"\n"]:
		if deja == null:
			DirAccess.remove_absolute(chemin)
		else:
			FileAccess.open(chemin, FileAccess.WRITE).store_string(deja)
		var dossier := Relance.preparer()
		_verifier(dossier != "" and Relance._changer_la_limite(dossier, Relance.lire(dossier)), "la limite change")
		var lu := ConfigFile.new()
		lu.load(chemin)
		_verifier(int(lu.get_value("rendering", "limits/opengl/max_decals", 0)) >= 65 and (deja == null or lu.has_section_key("autoload", "A")), "écrite, sans perdre ce qui y était")
		Relance.remettre_la_limite(dossier)
		_verifier((not FileAccess.file_exists(chemin)) if deja == null else FileAccess.get_file_as_string(chemin) == deja, "remise comme avant")
		Relance.effacer(dossier)
		_verifier(not DirAccess.dir_exists_absolute(dossier), "le dossier de la mesure s'efface")
	if avant == null:
		DirAccess.remove_absolute(chemin)
	else:
		FileAccess.open(chemin, FileAccess.WRITE).store_string(avant)
	var a_lui := OS.get_user_data_dir().path_join("a_garder")
	DirAccess.make_dir_recursive_absolute(a_lui)
	Relance.effacer(a_lui)
	_verifier(DirAccess.dir_exists_absolute(a_lui), "aucun autre dossier ne s'efface")
	DirAccess.remove_absolute(a_lui)

	var essai := {"temoin_ms": 0.07, "temoin_pire_ms": 0.08}
	_verifier(Mesure.doute({"sans": essai, "avec": essai}) == "", "un PC régulier : le résultat se compare")
	_verifier("ralenti" in Mesure.doute({"sans": essai, "avec": {"temoin_ms": 0.07, "temoin_pire_ms": 0.3}}), "le calcul témoin ralenti : le résultat est à refaire")
	_verifier(Mesure.doute({"sans": essai}) != "", "un seul passage : rien à comparer")
	var duree: float = Mesure.LIEUX.size() * Mesure.REGARDS * Mesure.REGARD_S
	_verifier(duree < Mesure.PARCOURS_S and Mesure.PARCOURS_S * 2.0 <= 120.0, "deux minutes au plus à deux passages (%d s sans arrêt, %d s au plus chacun)" % [roundi(duree), roundi(Mesure.PARCOURS_S)])
	_verifier("fenêtre" in Mesure._pourquoi_pas(self), "sans fenêtre, elle se refuse")
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
