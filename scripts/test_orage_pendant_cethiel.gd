extends SceneTree
## =============================================================================
## test_orage_pendant_cethiel.gd — Quête 13 : l'orage des îles se voit en passant, pendant Cethiel
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_orage_pendant_cethiel.gd
## Vraie carte d'essai. La ligne « À tester » de l'orage (« Jamais vu : ») existe, avec son bouton ;
## sa commande lance le combat du lac : la barrière de foudre ferme les îles, l'orage se lève
## au-dessus d'elles (orage_des_iles.gd), et c'est au journal. Aucune étape de plus dans la
## quête 13 : on le voit en combattant Cethiel. S'arrête seul au bout de 3 minutes.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const A_TESTER := "res://scripts/bdd/data/a_tester.json"
const TROP_LONG_MS := 180000

var _echecs := 0
var _lignes: Array[String] = []
var _limite := 0


func _initialize() -> void:
	_limite = Time.get_ticks_msec() + TROP_LONG_MS
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


func _surveiller() -> void:
	if Time.get_ticks_msec() > _limite:
		print("[ECHEC] plus de 3 minutes : arrêté")
		quit(1)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _a_vu(motif: String) -> String:
	var re := RegEx.create_from_string(motif)
	for l in _lignes:
		if re.search(l) != null:
			return l
	return ""


func _lancer() -> void:
	print("=== L'orage des îles, pendant Cethiel ===")
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	var ligne := _la_ligne()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.find_child("EvenementManche", true, false) != null:
			break
	await _images(60)
	var heros := get_first_node_in_group("joueur") as Node3D
	_verifier(heros != null, "le héros est sur la carte d'essai")
	if heros == null or ligne.is_empty():
		_finir()
		return
	root.get_node("Joueur").personnage.invulnerable = true
	var iles: Node3D = current_scene.get_node_or_null("Essais/IlesVolantes")
	_verifier(iles != null, "les îles volantes sont là")
	print("   ", Commandes.executer(str(ligne["commande"])))
	var vue := ""
	for i in 60 * 90:  # 90 s de jeu au plus
		await process_frame
		vue = _a_vu(str(ligne["trace"]))
		if vue != "":
			break
	_verifier(vue != "", "le combat du lac commencé, l'orage se lève : « %s »" % vue)
	_verifier(_a_vu("barrière fermée") != "", "au journal : la barrière de foudre ferme les îles")
	var orage: Node3D = iles.get_node_or_null("Orage") if iles != null else null
	await _images(120)
	_verifier(orage != null and orage.visible, "l'orage pèse sur les îles, on le voit")
	_finir()


# La ligne de la liste « À tester » : jamais vu, un bouton, une trace qui se coche seule.
func _la_ligne() -> Dictionary:
	var tout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(A_TESTER))
	var trouvees: Array = tout["listes"]["essai"]["lignes"].filter(func(l: Dictionary) -> bool: return l.get("id", "") == "orage_des_iles")
	_verifier(trouvees.size() == 1, "la liste « À tester » de la carte d'essai a sa ligne pour l'orage")
	if trouvees.is_empty():
		return {}
	var ligne: Dictionary = trouvees[0]
	_verifier(str(ligne.get("texte", "")).begins_with("Jamais vu : ") and str(ligne["texte"]).length() <= 60,
		"« Jamais vu : » en tête, 60 signes au plus : « %s »" % ligne.get("texte", ""))
	_verifier(str(ligne.get("commande", "")).begins_with("/") and ligne.has("trace"), "un bouton « Y aller », et elle se coche seule")
	return ligne


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _finir() -> void:
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
