extends SceneTree
## =============================================================================
## test_deja_passe.gd — Ce qu'une étape attend est arrivé AVANT elle : elle se fait quand même
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_deja_passe.gd
## Sur la vraie carte d'essai, sans jamais la fermer : le héros fait d'abord la chose, l'étape
## commence ensuite, et elle doit pouvoir se finir. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")

var _echecs := 0
var _journal: Array[String] = []
var _histoire: Node
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Déjà passé par là avant l'étape ===")
	Recit.oublier()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _attendre(3.0)
	_histoire = root.get_node_or_null("Histoire")
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	_verifier(_histoire != null and _heros != null, "la carte d'essai et son histoire")
	if _echecs == 0:
		await _le_vieux_roi()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils --------------------------------------------------------------------------------

func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _a_vu(debut: String) -> bool:
	return _journal.any(func(t: String) -> bool: return t.begins_with(debut))


func _poser(ou: Vector3) -> void:
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, ou))
	await _attendre(1.0)


# --- Quête 9, « trone » --------------------------------------------------------------------

func _le_vieux_roi() -> void:
	print("\n-- 9, trone : passé devant le trône bien avant, et encore là --")
	var devant := current_scene.find_children("Trone", "StaticBody3D", true, false).filter(
		func(n: Node) -> bool: return n.get_node_or_null("Devant") != null)[0].get_node("Devant") as Node3D
	await _poser(devant.global_position - Vector3.UP * 0.7)
	_verifier(_a_vu("[salle] devant le trône"), "il passe devant le trône, avant la quête")
	var rois := get_nodes_in_group("pnj_amicaux").filter(func(n: Node) -> bool: return n.get("id_pnj") == "pnj_vieux_roi")
	_verifier(rois.size() == 1, "un seul vieux roi à qui parler (%d)" % rois.size())
	if rois.is_empty():
		return
	var roi: Node3D = rois[0]
	_histoire.deroulement.preparer(9)
	var dialogue := current_scene.get_node("Dialogue")
	# Avant l'étape : il ne finit rien, et un curieux a sa description.
	dialogue._ouvrir(roi)
	_verifier(_etape() == "thibault" and dialogue.texte.text == "Il regarde la porte. Il ne te voit pas.",
		"lui parler avant l'étape ne change rien (%s) : « %s »" % [_etape(), dialogue.texte.text])
	dialogue.fermer()
	_histoire.replique("pnj_marchand_armures")
	await _attendre(1.0)
	_verifier(_etape() == "trone", "l'étape commence, le héros est déjà devant lui (%s)" % _etape())
	_verifier(roi.etat_quete() == "a_rendre" and roi.get_node("Marque").text == "?", "son signe « ? » est au-dessus de lui")
	var ecran := _histoire.get_node("EcranHistoire")
	var but: Variant = ecran.ou_aller()
	_verifier(but is Vector3 and Vector2(but.x - roi.global_position.x, but.z - roi.global_position.z).length() < dialogue.PORTEE,
		"le repère %s est à portée de voix de lui, en %s" % [but, roi.global_position.snappedf(0.1)])
	_verifier(dialogue._a_portee(roi), "d'où il est, on peut lui parler")
	# Le clic : ce que la souris trouve à l'écran, depuis les yeux du héros, et par-dessus son épaule.
	for recul: float in [0.0, 3.5]:
		var oeil := Camera3D.new()
		current_scene.add_child(oeil)
		oeil.global_position = _heros.global_position + Vector3.UP * (1.6 + recul * 0.3) \
			+ (_heros.global_position - roi.global_position).slide(Vector3.UP).normalized() * recul
		oeil.look_at(roi.global_position + Vector3.UP * 1.3)
		var avant := root.get_camera_3d()
		oeil.make_current()
		await physics_frame
		var vise: Node3D = dialogue.personnage_sous(oeil.unproject_position(roi.global_position + Vector3.UP * 1.3))
		_verifier(vise == roi, "le clic le trouve, à %.1f m derrière le héros, rien devant ne l'arrête : %s" % [recul, vise])
		if avant != null:
			avant.make_current()
		oeil.queue_free()
	dialogue._ouvrir(roi)
	_verifier(dialogue.nom.text == "Le vieux roi" and "couronne" in dialogue.texte.text and "Il ne répond pas" in dialogue.texte.text,
		"%s : « %s »" % [dialogue.nom.text, dialogue.texte.text.replace("\n", " / ")])
	dialogue.fermer()
	_verifier(_etape() == "toit", "lui parler finit l'étape, sans fermer le jeu (%s)" % _etape())
	dialogue._ouvrir(roi)
	_verifier(_etape() == "toit" and dialogue.texte.text != "…" and dialogue.texte.text != "", "lui reparler : « %s »" % dialogue.texte.text)
	dialogue.fermer()
