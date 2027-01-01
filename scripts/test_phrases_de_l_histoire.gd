extends SceneTree
## =============================================================================
## test_phrases_de_l_histoire.gd — Des objectifs et des phrases qui disent vrai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_phrases_de_l_histoire.gd
## Sur la vraie carte d'essai : l'avertissement avant deux duels, la pierre du lac, l'œuf qu'on regarde
## éclore, Maëlle là où on envoie le héros.
## Et un clic de plus pendant un geste long : une raison, pas « rien ne se passe ici ».

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Refus := preload("res://scripts/refus.gd")
const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const Trappe := preload("res://scripts/navire/trappe_clouee.gd")
const CONTINUE := "Continue, ne t'éloigne pas."
## Une touche du clavier dans une phrase de l'histoire.
const TOUCHES := "(?i)\\btouche\\b|\\bappuie\\b|\\bclic\\b|\\bespace\\b|\\btab\\b|\\bentrée\\b|« ?[A-Z] ?»"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _etape(quete: int, id: String) -> Dictionary:
	return Recit.par_numero(quete)["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == id)[0]


func _dites(phrases: Array) -> String:
	return " / ".join(phrases.map(func(p: Dictionary) -> String: return p["texte"]))


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	_les_textes()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and root.get_node_or_null("Histoire") != null:
			break
	await _secondes(3.0)
	for e: Node in get_nodes_in_group("ennemis"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	await _maelle()
	await _les_gestes()
	quit(1 if _echecs > 0 else 0)


func _les_textes() -> void:
	var touches := RegEx.create_from_string(TOUCHES)
	var textes := {
		"avant Talos": _dites(_etape(12, "labyrinthe").get("phrases", [])),
		"avant Garlon": _dites(_etape(12, "clairiere").get("phrases", [])),
		"la pierre": _etape(13, "pierre")["journal"],
		"l'œuf": _etape(15, "oeuf")["journal"],
		"la route": _etape(15, "route")["journal"]}
	var attendus := {"avant Talos": "un clou au talon", "avant Garlon": "La neige, elle, le voit",
		"la pierre": "Mélusine a trouvé une pierre gravée", "l'œuf": "Pose-le devant un feu de camp", "la route": "Va dire à Maëlle"}
	for quoi: String in textes:
		_verifier(attendus[quoi] in textes[quoi] and touches.search(textes[quoi]) == null, "%s, sans touche : « %s »" % [quoi, textes[quoi]])


# On envoie le héros la voir : elle y est, et le repère y mène.
func _maelle() -> void:
	var d = root.get_node("Histoire").deroulement
	d.preparer(15)
	for i in 10:
		if d.etape_en_cours().get("id", "") == "route":
			break
		d.finir_etape(str(d.etape_en_cours().get("id", "")))
		await _secondes(0.1)
	await _secondes(1.0)
	var elles := get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return Recit.qui_est(str(p.id_pnj)) == "maelle")
	_verifier(elles.size() == 1, "Maëlle est sur la carte")
	var buts := get_nodes_in_group("but_histoire")
	if elles.is_empty() or buts.is_empty():
		_verifier(false, "pas de repère")
		return
	var ecart := Vector2(elles[0].global_position.x - buts[0].global_position.x, elles[0].global_position.z - buts[0].global_position.z).length()
	_verifier(ecart < 5.0, "le repère de l'étape est à %.1f m d'elle, en %s" % [ecart, elles[0].global_position.snappedf(0.1)])


func _les_gestes() -> void:
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	heros.set_physics_process(false)
	var geste := GesteTenu.new("un mur", "abattre le mur", 5.0, 3.0, Vector3.ONE)
	current_scene.add_child(geste)
	geste.permis = true
	geste.global_position = heros.global_position + Vector3(1.0, 0.0, 0.0)
	await _secondes(0.1)
	_verifier(Refus.raison_de(geste) == Refus.RIEN, "avant le geste, rien à dire de plus")
	_verifier(geste.clic_droit(), "il commence")
	await _secondes(0.5)
	_verifier(not geste.clic_droit() and geste.en_cours and Refus.raison_de(geste) == CONTINUE, "un clic de plus : « %s », et il continue" % Refus.raison_de(geste))
	geste.queue_free()
	var trappe: Object = Trappe.new({"place": [0, 0, 0], "portee_m": 2.6, "planche_s": 1.5, "frappe_toutes_les_s": 1.8, "son": "", "lueur": {}}, [] as Array[Node3D])
	_verifier(trappe.raison_du_refus() == "", "la trappe, rien en cours : rien")
	trappe.arrache = true
	_verifier(trappe.raison_du_refus() == CONTINUE, "la trappe, pendant qu'il arrache : « %s »" % trappe.raison_du_refus())
	trappe.free()
