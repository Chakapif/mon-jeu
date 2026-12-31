extends SceneTree
## =============================================================================
## essai_trame_include.gd — La copie tramée d'un shader garde ses #include
## =============================================================================
##   godot --headless --path . -s res://outils/pannes/essai_trame_include.gd
## fondu_arbres.gd efface le décor devant le héros avec une copie de son shader
## (_variante_tramee). Un shader qui inclut un fichier voisin (#include "terre.gdshaderinc")
## ne compile plus dans sa copie, qui n'a pas de chemin : « SHADER ERROR : Unknown character
## '#' ». Ici : chaque .gdshader du jeu qui a un #include relatif, copié comme le fait
## fondu_arbres.gd ; une seule erreur, et l'essai rougit (code 1).

const FonduArbres := preload("res://scripts/fondu_arbres.gd")


class Oreille extends Logger:
	var vues: Array[String] = []
	var verrou := Mutex.new()

	func _log_error(_f: String, fichier: String, ligne: int, code: String, raison: String,
			_e: bool, genre: int, _p: Array[ScriptBacktrace]) -> void:
		if genre == ERROR_TYPE_WARNING:
			return
		verrou.lock()
		vues.append("%s (%s:%d)" % [raison if raison != "" else code, fichier, ligne])
		verrou.unlock()


func _initialize() -> void:
	var oreille := Oreille.new()
	OS.add_logger(oreille)
	var shaders: Array[String] = []
	_chercher("res://scripts", shaders)
	var essayes := 0
	var rouges := 0
	for chemin in shaders:
		var shader := load(chemin) as Shader
		if shader == null or not shader.code.contains("#include \""):
			continue
		# Comme _copie_qui_s_efface : seulement ce qui ne sait pas déjà s'effacer.
		var matiere := ShaderMaterial.new()
		matiere.shader = shader
		if FonduArbres._sait_s_effacer(matiere) or FonduArbres._a_ses_bornes(matiere):
			continue
		var avant := oreille.vues.size()
		var copie: Shader = FonduArbres._variante_tramee(shader)
		copie.get_rid()  # le shader ne se compile qu'à sa première demande, comme sur un maillage
		RenderingServer.force_sync()
		essayes += 1
		var ok := oreille.vues.size() == avant and copie != null
		if not ok:
			rouges += 1
		print("[OK]    " if ok else "[ECHEC] ", chemin)
	print("%d shader(s) à #include copiés, %d en erreur" % [essayes, rouges])
	quit(1 if rouges > 0 or essayes == 0 else 0)


func _chercher(dossier: String, liste: Array[String]) -> void:
	for nom in DirAccess.get_files_at(dossier):
		if nom.ends_with(".gdshader"):
			liste.append(dossier.path_join(nom))
	for sous in DirAccess.get_directories_at(dossier):
		_chercher(dossier.path_join(sous), liste)
