extends SceneTree
## =============================================================================
## test_longue_vue_gestes.gd — Ses gestes du 30/12, rejoués : la longue-vue marche partout
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_gestes.gd
## Avec des photos (en main, en vol, dans la visée) : sans --headless, et -- --photos=<dossier>.
## Dans l'ordre de son journal : la carte d'essai, le grand siège, retour, la dalle de Sauron,
## puis le dôme pendant que le combat continue. Rouge sur la version 8b631b21e, celle qu'il jouait :
## y copier ce fichier et gestes_longue_vue.gd. N'écrit que dans des fichiers à lui. Code 1 si échec.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const VUE := "longue_vue"
const FICHIER := "user://test_gestes_longue_vue.json"
const DOME := Vector3(-0.5, 212.0, 14.7)

var _echecs := 0
var _auto: Node
var _joueur: Node
var _gestes: RefCounted


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_gestes_longue_vue"):
			DirAccess.remove_absolute("user://" + fichier)


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_gestes = load("res://scripts/gestes_longue_vue.gd").new(self, _verifier)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--photos="):
			_gestes.photos = argument.trim_prefix("--photos=")
	_nettoyer()
	_auto.chemin_carnet = "user://test_gestes_longue_vue.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	root.size = Vector2i(1280, 720)

	await _sur("essai", "carte d'essai", false)
	await _sur("grand_siege", "grand siège", true)
	await _sur("essai", "de retour du siège", true)

	print("\n-- Le combat contre Sauron --")
	_joueur.personnage.immortel = true  # les coups portent, il ne meurt pas
	print("  ", Commandes.executer("/phase 1"))
	var combat := get_first_node_in_group("boss_final")
	_verifier(await _gestes.jusqu_a(func() -> bool: return combat.en_cours() and _gestes.heros().global_position.y > 700.0, 1200), "il est sur la dalle")
	await _gestes.comme_dans_son_journal("dalle de Sauron")
	_verifier(combat.en_cours(), "le combat continue")
	_gestes.heros().global_position = DOME
	_gestes.heros().velocity = Vector3.ZERO
	await _gestes.comme_dans_son_journal("dôme pendant le combat")

	_auto._automatique = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Ouvre la carte, avec la longue-vue en main si [param allumee], et rejoue les gestes.
func _sur(carte: String, nom: String, allumee: bool) -> void:
	print("\n-- %s --" % nom)
	if allumee:
		await _gestes.appuyer(KEY_V)
	await _gestes.changer_de_carte(carte)
	_joueur.personnage.immortel = true
	if allumee:
		_verifier(_joueur.longue_vue_en_main and _joueur.barre_objets[_gestes.CASE] == VUE, "%s : en main et en case 5, comme avant de partir" % nom)
	await _gestes.comme_dans_son_journal(nom)
