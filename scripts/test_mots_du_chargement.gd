extends SceneTree
## =============================================================================
## test_mots_du_chargement.gd — Les écrans de chargement disent ce qui se passe
## =============================================================================
##   godot --headless --path . -s res://scripts/test_mots_du_chargement.gd
## Le train lui-même : test_voyage.gd ; la lecture de fond : test_ouverture_d_avance.gd.

const Mots := preload("res://scripts/mots_du_chargement.gd")
const Prechauffage := preload("res://scripts/prechauffage.gd")
const Accueil := preload("res://scripts/accueil.gd")
const Voyage := preload("res://scripts/voyage.gd")

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _lancer() -> void:
	var debug := root.get_node("Debug")
	debug.ligne_notee.connect(func(l: String) -> void: _journal.append(l))
	_verifier(Prechauffage != null and Accueil != null and Voyage != null, "l'écran noir, l'accueil et le train se lisent")
	_verifier(Mots.lecture(0.42).begins_with("Lecture du monde : 42 %") and Mots.lecture(1.7).begins_with("Lecture du monde : 100 %"),
		"l'accueil dit où en est la lecture (%s)" % Mots.lecture(0.42).get_slice("\n", 0))
	_verifier(Mots.dire("pose", [3]).ends_with("3") and Mots.dire("regard", [2, 4]).contains("2 sur 4"), "l'écran noir dit ce qu'il pose et prépare")
	_verifier(Mots.dire("installation").contains("rester arrêtée") and Mots.dire("installation").contains("attends"), "avant que l'image s'arrête, l'écran le dit")
	_verifier(Mots.dire("voyage", ["la carte d'essai"]) == "En route vers la carte d'essai", "le train dit où il va")
	for cle: String in Mots.mots():
		_verifier(cle.begins_with("_") or not String(Mots.mots()[cle]).is_empty(), "mot « %s » écrit" % cle)
	_journal.clear()
	Mots.noter(debug, "accueil", Mots.lecture(0.1))
	Mots.noter(debug, "accueil", Mots.lecture(0.5))
	Mots.noter(debug, "accueil", Mots.dire("installation"))
	var lignes := _journal.filter(func(l: String) -> bool: return l.contains("[chargement]"))
	_verifier(lignes.size() == 2, "une ligne au journal par étape, pas par pour cent (%d)" % lignes.size())
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
