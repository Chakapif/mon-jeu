extends SceneTree
## =============================================================================
## test_deja_passe.gd — Ce qu'une étape attend est arrivé AVANT elle : elle se fait quand même
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_deja_passe.gd
## Sur la vraie carte d'essai, sans jamais la fermer : le héros fait d'abord la chose, pour de vrai,
## l'étape commence ensuite, et la refaire doit la finir. Rien n'est simulé au journal : une ligne que
## le jeu n'écrit qu'une fois par carte ouverte ne passerait pas. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
## Ce que dit le roi jusqu'à la quête 11, hors de son étape.
const ROI_AVANT := "Roland tient ces murs mieux que moi. Va, il t'attend."
const SOMMET_DE_LA_TOUR := 33.65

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
		await _les_choses_refaites()
		await _un_lieu_deja_gagne("7", "nuage", "orages", "voix")
		await _un_lieu_deja_gagne("9", "tumulus", "tumulus", "armee")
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
	# Avant l'étape : il ne finit rien, et un curieux a sa réponse.
	dialogue._ouvrir(roi)
	_verifier(_etape() == "thibault" and dialogue.texte.text == ROI_AVANT,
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
	_verifier(dialogue.nom.text == "Aldebrand" and "Même assis" in dialogue.texte.text and "Une couronne" in dialogue.texte.text and "Le vent du donjon te portera" in dialogue.texte.text,
		"%s : « %s »" % [dialogue.nom.text, dialogue.texte.text.replace("\n", " / ")])
	dialogue.fermer()
	_verifier(_etape() == "toit", "lui parler finit l'étape, sans fermer le jeu (%s)" % _etape())
	dialogue._ouvrir(roi)
	_verifier(_etape() == "toit" and dialogue.texte.text == ROI_AVANT, "lui reparler : « %s »" % dialogue.texte.text)
	dialogue.fermer()


# --- Les étapes finies par une ligne du jeu, sans script à elles -----------------------------

func _les_choses_refaites() -> void:
	await _refaire("1", "souffle", _sur_le_tremplin.bind("Essais/Tremplin"))
	await _refaire("2", "coffre", _ouvrir_le_coffre)
	await _refaire("4", "canon", _tirer_au_canon)
	await _refaire("8", "geant", _aux_pieds_du_geant)
	await _refaire("9", "toit", _sur_le_tremplin.bind("Chateau/Donjon/DonjonOuvert/Haut/Tremplin"))
	await _refaire("9", "rocher", _pousser_le_rocher)
	await _une_etape_retiree("14", "longue_vue", "vorndrak")
	await _refaire("15", "tour", _en_haut_de_la_tour)


# [param faire] avant la quête, puis l'étape, puis [param faire] encore : elle est faite.
func _refaire(quete: String, etape: String, faire: Callable) -> void:
	print("\n-- %s, %s --" % [quete, etape])
	var fiche: Dictionary = Recit.trouver(quete)
	var voulue: Dictionary = fiche["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == etape)[0]
	var ligne := RegEx.create_from_string(str(voulue["trace"]))
	var dite := func(t: String) -> bool: return ligne.search(t) != null
	_histoire.deroulement.preparer(3)  # une quête qui n'attend rien de tout cela
	_journal.clear()
	await faire.call()
	_verifier(_journal.any(dite), "faite une première fois, avant l'étape")
	await _poser(Vector3(0.0, 1.0, 0.0))
	_aller_a(quete, etape)
	await _attendre(2.0)
	_verifier(_etape() == etape, "l'étape commence (%s)" % _etape())
	_journal.clear()
	await faire.call()
	_verifier(_journal.any(dite) and _etape() != etape, "refaite, l'étape est finie (%s)" % _etape())


# Une étape retirée garde sa place dans la fiche : la quête commence droit à la suivante, même si le héros
# refait ce qu'elle attendait.
func _une_etape_retiree(quete: String, etape: String, suivante: String) -> void:
	print("\n-- %s, %s : étape retirée --" % [quete, etape])
	var retiree: Array = Recit.trouver(quete)["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == etape)
	_verifier(retiree.size() == 1 and retiree[0].get("retiree", false), "elle est toujours dans la fiche, marquée retirée")
	_histoire.deroulement.preparer(quete)
	await _attendre(1.0)
	_verifier(_etape() == suivante, "la quête commence à la suivante (%s)" % _etape())
	await _sortir_la_longue_vue()
	_verifier(_etape() == suivante, "la longue-vue sortie n'y change rien (%s)" % _etape())


# [param lieu] gagné bien avant la quête : y arriver suffit, son combat n'est pas attendu de nouveau.
func _un_lieu_deja_gagne(quete: String, etape: String, lieu: String, suivante: String) -> void:
	print("\n-- %s, %s : « %s » déjà gagné --" % [quete, etape, lieu])
	_histoire.deroulement.preparer(3)
	var la: Node3D = LieuVivant.trouver(self, lieu)
	_verifier(la.s_engager(), "il se bat là, avant l'étape %s" % la.pas_calme())
	la.se_degager(LieuVivant.GAGNE)
	await _attendre(1.0)
	_aller_a(quete, etape)
	await _attendre(1.0)
	_verifier(_etape() == etape, "l'étape commence, le lieu est « %s » (%s)" % [la.etape, _etape()])
	await _poser(la.global_position + Vector3(0.0, 1.0, 30.0))
	await _attendre(2.0)
	_verifier(_etape() == suivante, "il y arrive : le combat n'est pas attendu de nouveau (%s)" % _etape())


func _aller_a(quete: String, etape: String) -> void:
	_histoire.deroulement.preparer(quete)
	for garde in 12:
		if _etape() == etape:
			break
		_histoire.deroulement.finir_etape(_etape())


func _sur_le_tremplin(chemin: String) -> void:
	var tremplin := current_scene.get_node(chemin) as Node3D
	await _poser(tremplin.global_position + Vector3(0.0, 0.5, 4.0))
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, tremplin.global_position + Vector3.UP * 0.2))
	await _attendre(1.0)
	_heros.get_node("VolPlane").arreter("essai : la suite")


func _ouvrir_le_coffre() -> void:
	var fenetre: Node = current_scene.find_children("*", "CanvasLayer", true, false).filter(
		func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.ends_with("/fenetre_coffre.gd"))[0]
	fenetre.ouvrir()
	await _attendre(0.5)
	fenetre.fermer()


func _tirer_au_canon() -> void:
	var canon := current_scene.get_node("Essais/Canon") as Node3D
	await _poser(canon.global_position + Vector3(0.0, 0.3, 1.8))
	canon.entrer()
	canon.lacet = -PI / 2.0
	canon.angle = 42.0
	canon._orienter()
	await _attendre(0.3)
	canon.permis = true
	canon.tirer()
	await _attendre(0.3)
	_heros.get_node("VolPlane").arreter("essai : la suite")


# Puis il s'en va : l'allée se rallume derrière lui (tombe_du_geant.gd).
func _aux_pieds_du_geant() -> void:
	var tombe: Node3D = LieuVivant.trouver(self, "tombe_du_geant")
	await _poser(tombe.to_global(Vector3(0.0, 1.5, 7.0)))
	await _attendre(6.0)


func _pousser_le_rocher() -> void:
	var rocher: Node3D = null
	for un: Node3D in get_first_node_in_group("systeme_rochers_roulants").rochers:
		if rocher == null or un.maison().distance_to(Vector3(-78.0, 0.0, -10.0)) < rocher.maison().distance_to(Vector3(-78.0, 0.0, -10.0)):
			rocher = un
	await _attendre(3.0)
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, rocher.global_position + Vector3(rocher.rayon() + 0.8, 0.0, 0.0)))
	await physics_frame
	rocher._recevoir(_heros, 8.0)
	await _attendre(1.0)
	await _poser(Vector3(0.0, 1.0, 0.0))
	for i in 60:
		if not rocher.roule:
			break
		await _attendre(1.0)
	await _attendre(2.0)


func _sortir_la_longue_vue() -> void:
	var vue: Node = current_scene.find_children("*", "CanvasLayer", true, false).filter(
		func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.ends_with("/longue_vue.gd"))[0]
	vue.ouvrir()
	for i in 30:
		await process_frame
	vue.fermer()
	for i in 60:
		await process_frame


func _en_haut_de_la_tour() -> void:
	var tour := current_scene.find_child("TourSud", true, false) as Node3D
	await _poser(tour.to_global(Vector3(0.0, 1.0, 16.0)))
	await _poser(tour.to_global(Vector3(5.0, SOMMET_DE_LA_TOUR, 0.0)))
	await _attendre(1.0)
