extends "res://scripts/test_oeuf_dragon.gd"
## =============================================================================
## test_nid_de_l_oeuf.gd — L'œuf attend dans son nid, au sommet des îles volantes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_nid_de_l_oeuf.gd
## Sur la carte d'essai : le nid monte avec les îles, loin du tremplin, du portail noir et des
## arbres ; l'œuf y est, on y monte à pied ; avant la quête dite il y reste, et le clic droit le
## dit ; le dragon abattu n'en laisse pas un second ; la quête venue, on l'emporte ; perdu, il y
## revient. Un œuf déjà porté se couve comme avant. Sans l'histoire, il se prend tout de suite ;
## sans « nid » dans les réglages, tout est comme avant. Les autres cartes n'ont pas de nid.
## Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const PlaceDuPortail := preload("res://scripts/boss_final/ossature/place_du_portail.gd")
const OeufVu := preload("res://scripts/oeuf_dragon.gd")
const QUETE := "15_celle_qui_attendait"
const VERIFIEES := 56

var _iles: Node3D
var _nid: Node3D
var _faites := 0


func _verifier(ok: bool, texte: String) -> void:
	_faites += 1
	super(ok, texte)


func _lancer() -> void:
	print("=== Le nid de l'œuf ===")
	_auto = root.get_node("Sauvegarde")
	_moi = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_nid.cfg"
	_nettoyer()
	_ouvrir_le_journal()
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	Catalogue.forcer_systeme("gardiens_iles", false)
	_moi.reinitialiser()
	await _le_nid_se_pose()
	await _avant_la_quete()
	await _on_y_monte()
	await _le_dragon_tombe()
	await _une_partie_d_avant()
	await _a_la_quete()
	await _sans_l_histoire()
	await _sans_nid()
	await _les_autres_cartes()
	_le_journal()
	_fermer_le_journal()
	_nettoyer()
	Catalogue.revenir_aux_differences()
	_verifier(_faites + 1 == VERIFIEES, "%d vérifications faites sur %d : aucune section n'a été sautée" % [_faites + 1, VERIFIEES])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Une carte quittée attend encore une image : on la décharge d'abord, comme cartes.gd.
func _ouvrir(carte: String) -> void:
	if current_scene != null:
		unload_current_scene()
	change_scene_to_file(Cartes.CARTES[carte]["scene"])


func _ouvrir_l_essai(avec_les_iles := true) -> void:
	_ouvrir("essai")
	await _attendre_la_carte()
	_moi.personnage.invulnerable = true
	_iles = current_scene.get_node("Essais/IlesVolantes")
	_nid = get_first_node_in_group("nid_de_l_oeuf")
	if not avec_les_iles:
		return
	await _lever_les_iles()


# Les îles sont sous la carte, cachées : l'évènement du lac les monte à leur place.
func _lever_les_iles() -> void:
	_iles.faire_surgir()
	for i in 1800:
		if _iles.presentes and (_nid == null or _nid.pret):
			break
		await physics_frame
	current_scene.get_node("Essais/EvenementManche")._presenter("iles", true)
	await _pas(90)  # le gardien de l'œuf regarde son nid une fois par seconde


func _oeufs() -> int:
	return current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.get_script() == OeufVu and not n.is_queued_for_deletion()).size()


func _sur_le_bord() -> void:
	var place: Vector3 = _nid.oeuf_ou()
	var cote: Vector3 = (_nid.global_position - place).slide(Vector3.UP)
	cote = cote.normalized() if cote.length() > 0.05 else Vector3.RIGHT
	_corps.global_position = place + cote * 1.2 + Vector3.UP * 1.0
	_corps.velocity = Vector3.ZERO
	await _pas(40)


# --- 1. Le nid ------------------------------------------------------------------

func _le_nid_se_pose() -> void:
	print("\n-- 1. Le nid monte avec les îles --")
	await _ouvrir_l_essai(false)
	await _pas(120)
	_verifier(_nid != null and not _nid.is_visible_in_tree() and not _carte.a_un_nid() and _oeufs() == 0,
		"les îles pas encore montées : le nid est caché avec elles, et il n'y a pas d'œuf")
	var tombe: Array = get_nodes_in_group("dragon_combat")
	tombe[0]._sol_chute = _carte._au_sol(current_scene.get_node("SpawnPoint").global_position + Vector3(12, 0, 0))
	_carte._sur_dragon_tue(tombe[0])
	await _pas(int(float(tombe[0].reglages["chute_s"]) * 60.0) + 40)
	_verifier(_oeufs() == 0 and _moi.dragon.is_empty(), "le dragon abattu avant qu'elles montent : pas d'œuf où il tombe non plus")
	await _lever_les_iles()
	var sommet: int = _iles.positions.size() - 1
	var milieu: Vector3 = _iles.to_global(_iles.centre(sommet))
	var ici: Vector3 = _nid.global_position
	var regle: Dictionary = Allie.reglages()["nid"]
	_verifier(_nid.pret and _nid.get_parent() == _iles and absf(ici.y - milieu.y) < 0.01 and absf(ici.y - 47.0) < 0.5 and sommet == 6,
		"posé sur l'île la plus haute, enfant des îles, à %.1f m de haut (en %s)" % [ici.y, ici.snappedf(0.1)])
	var du_bord: float = _iles.positions[sommet].w - (ici - milieu).length() - _nid.rayon()
	_verifier(du_bord > 2.0, "tout entier sur l'île : son pied (%.1f m de rayon) est à %.1f m du bord" % [_nid.rayon(), du_bord])
	var tremplin: Vector3 = _iles.to_global(_iles._point_tremplin())
	var portail := PlaceDuPortail.trouver(_iles)
	var coffre := PlaceDuPortail.du_coffre(_iles, portail)
	var arrivee: Vector3 = _iles.to_global(_iles.trajets[-1][2])
	for chose: Array in [["le tremplin", tremplin, 2.5], ["le portail noir", portail.origin, 3.0], ["le coffre du portail", coffre.origin, 2.0],
			["l'arrivée du passage", arrivee, 3.0]]:
		var libre: float = (chose[1] - ici).slide(Vector3.UP).length() - _nid.rayon()
		_verifier(libre > chose[2], "%s est à %.1f m de son pied" % [chose[0], libre])
	var pres := INF
	for nom: String in _iles.plantations:
		for place: Transform3D in _iles.plantations[nom]:
			if absf(place.origin.y - _iles.centre(sommet).y) < 5.0:
				pres = minf(pres, _iles.to_global(place.origin).distance_to(ici) - _nid.rayon())
	_verifier(pres > 0.5, "rien ne pousse dedans : l'arbre ou le rocher le plus proche est à %.1f m de son pied" % pres)
	var de_pres: MeshInstance3D = _nid.get_node("Pres")
	var de_loin: MeshInstance3D = _nid.get_node("Loin")
	@warning_ignore("integer_division")
	var t_pres := de_pres.mesh.get_faces().size() / 3
	@warning_ignore("integer_division")
	var t_loin := de_loin.mesh.get_faces().size() / 3
	_verifier(t_pres > 8000 and t_pres <= 16000 and t_loin <= 2000, "%d triangles de près, %d de loin" % [t_pres, t_loin])
	_verifier(de_pres.visibility_range_end == float(regle["loin_m"]) and de_loin.visibility_range_begin == float(regle["loin_m"])
		and de_loin.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "la version allégée prend la place à %.0f m, sans ombre" % regle["loin_m"])
	_verifier(is_instance_valid(_carte.oeuf) and _carte._au_nid and _carte.oeuf.global_position.distance_to(_nid.oeuf_ou()) < 0.01
		and _oeufs() == 1, "l'œuf y est, un seul, en %s" % (_carte.oeuf.global_position.snappedf(0.01) if is_instance_valid(_carte.oeuf) else Vector3.ZERO))
	if not is_instance_valid(_carte.oeuf):
		return
	var vu := PhysicsRayQueryParameters3D.create(_nid.oeuf_ou() + Vector3.UP * 2.0, _nid.oeuf_ou() + Vector3.DOWN * 3.0, Calques.DECOR)
	var sol := _nid.get_world_3d().direct_space_state.intersect_ray(vu)
	var ecart: float = _nid.oeuf_ou().y - sol["position"].y if not sol.is_empty() else INF
	_verifier(sol.get("collider") == _nid.get_node("Corps") and absf(ecart) < 0.15, "il est posé sur le fond de la cuvette (%.2f m au-dessus de ce que l'on touche)" % ecart)
	var bord := 0.0
	for k in 16:
		var p: Vector3 = _nid.oeuf_ou() + Vector3(cos(k * TAU / 16.0), 0.0, sin(k * TAU / 16.0)) * 2.0
		var touche := _nid.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 3.0, Calques.DECOR))
		bord += (touche["position"].y - _nid.oeuf_ou().y) / 16.0 if not touche.is_empty() else 0.0
	_verifier(bord > 0.1, "au fond d'un creux : le bord, à deux mètres, est %.2f m plus haut que lui" % bord)


# --- 2. Avant la quête ----------------------------------------------------------

func _avant_la_quete() -> void:
	print("\n-- 2. Avant la quête dite : il reste dans son nid --")
	var histoire := Histoire.ici(current_scene)
	var fiche: Dictionary = {} if histoire == null else Recit.quete(QUETE, histoire.deroulement.dossier)
	_verifier(histoire != null and not fiche.is_empty() and histoire.deroulement.situation(fiche) == "a_venir"
		and Allie.reglages()["nid"]["se_prend_des"] == QUETE, "l'histoire tourne, et la quête %s est à venir" % QUETE)
	_verifier(not _carte._nid_ouvert, "le nid est fermé")
	await _sur_le_bord()
	var loin := _corps.global_position.distance_to(_carte.oeuf.global_position)
	_verifier(_carte._prise._invite.visible and _carte._prise._invite.text == Allie.reglages()["nid"]["garde"],
		"à %.1f m de lui, on lit « %s »" % [loin, _carte._prise._invite.text])
	_verifier(_cliquer(), "le clic droit répond")
	await _pas(5)
	_verifier(_moi.dragon.is_empty() and is_instance_valid(_carte.oeuf) and _carte._au_nid, "mais l'œuf reste dans son nid : le héros ne porte rien")


# --- 3. On y monte --------------------------------------------------------------

func _marcher_vers_l_oeuf(secondes: float, en_sautant: bool) -> float:
	var pres := INF
	for i in roundi(secondes * 60.0):
		var vers: Vector3 = _carte.oeuf.global_position - _corps.global_position
		_corps.cap = atan2(vers.x, vers.z)
		Input.action_press("avancer")
		if en_sautant and i % 45 == 20:
			Input.action_press("sauter")
		elif en_sautant and i % 45 == 24:
			Input.action_release("sauter")
		await physics_frame
		pres = minf(pres, Vector2(vers.x, vers.z).length())
	Input.action_release("avancer")
	Input.action_release("sauter")
	await _pas(20)
	return pres


func _on_y_monte() -> void:
	print("\n-- 3. On y monte à pied --")
	var portee := float(Allie.reglages()["oeuf"]["portee_m"])
	var marches: Array[float] = []
	for k in 4:
		var cote := Vector3(cos(k * TAU / 4.0 + 0.4), 0.0, sin(k * TAU / 4.0 + 0.4))
		_corps.global_position = _nid.global_position + cote * (_nid.rayon() + 1.5) + Vector3.UP * 0.3
		_corps.velocity = Vector3.ZERO
		await _pas(30)
		marches.append(await _marcher_vers_l_oeuf(4.0, false))
	_verifier(marches.max() < portee - 0.5, "en marchant, de quatre côtés, sans sauter : le héros arrive à %s m de l'œuf (portée %.1f m)" % [
		marches.map(func(m: float) -> float: return snappedf(m, 0.1)), portee])
	_verifier(marches.max() < 1.5, "et jusqu'à lui, dans la cuvette (%.1f m au plus loin)" % marches.max())
	var haut := _corps.global_position.y - _nid.global_position.y
	_verifier(_corps.is_on_floor() and haut > 0.4, "il tient debout dessus, %.1f m plus haut que l'herbe" % haut)


# --- 4. Le dragon tombe ---------------------------------------------------------

func _le_dragon_tombe() -> void:
	print("\n-- 4. Le dragon abattu n'en laisse pas un second --")
	var combats := get_nodes_in_group("dragon_combat")
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	combats[0]._sol_chute = _carte._au_sol(depart + Vector3(12, 0, 0))
	_carte._sur_dragon_tue(combats[0])
	await _pas(int(float(combats[0].reglages["chute_s"]) * 60.0) + 40)
	_verifier(_oeufs() == 1 and is_instance_valid(_carte.oeuf) and _carte._au_nid and _carte.oeuf.global_position.distance_to(_nid.oeuf_ou()) < 0.01,
		"il tombe près du départ : un seul œuf, toujours dans son nid")
	_verifier(not _carte._nid_ouvert and _moi.dragon.is_empty(), "et toujours fermé : la quête n'est pas venue")


# --- 5. Une partie d'avant ------------------------------------------------------

func _une_partie_d_avant() -> void:
	print("\n-- 5. Une partie d'avant : l'œuf déjà porté se couve comme avant --")
	_moi.dragon = {"etape": "porte"}
	_carte._reprendre()
	await _pas(90)
	_verifier(_oeufs() == 0 and not is_instance_valid(_carte.oeuf), "l'œuf est avec le héros : le nid est vide")
	await _aller(_carte.feux[0].global_position + Vector3(0, 0, 2.4))
	_verifier(_cliquer() and _moi.dragon.get("etape") == "couve", "devant le feu, il se pose, avant même la quête %s" % QUETE)
	await _pas(90)
	_verifier(_oeufs() == 1 and not _carte._au_nid and _carte.oeuf.global_position.distance_to(_carte.feux[0].global_position) < 3.0,
		"un seul œuf, devant le feu")
	_moi.dragon = {}
	_carte._reprendre()
	await _pas(90)


# --- 6. La quête venue ----------------------------------------------------------

func _a_la_quete() -> void:
	print("\n-- 6. La quête venue : on l'emporte --")
	var histoire := Histoire.ici(current_scene)
	histoire.deroulement.preparer(15)
	await _pas(150)
	_verifier(histoire.deroulement.cle_de_l_etape() == QUETE + "/oeuf", "la quête %s commence (%s)" % [QUETE, histoire.deroulement.cle_de_l_etape()])
	_verifier(is_instance_valid(_carte.oeuf) and _carte._au_nid and _carte._nid_ouvert, "l'œuf est dans son nid, et le nid est ouvert")
	var objectif := str(histoire.deroulement.etape_en_cours().get("journal", ""))
	var repere: Variant = histoire.deroulement.etape_en_cours().get("repere")
	_verifier("nid" in objectif and repere is Array and Vector3(repere[0], repere[1], repere[2]).distance_to(_nid.oeuf_ou()) < 1.0,
		"l'objectif dit « %s », le repère est sur le nid" % objectif)
	await _sur_le_bord()
	_verifier(_carte._prise._invite.visible and "prendre l'œuf" in _carte._prise._invite.text, "on lit « %s »" % _carte._prise._invite.text)
	_verifier(_cliquer(), "le clic droit le prend")
	await _pas(90)
	_verifier(_moi.dragon.get("etape") == "porte" and _oeufs() == 0, "il est avec le héros, le nid est vide et le reste")
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	_verifier(ecrit["partie"]["joueur"].get("dragon", {}).get("etape") == "porte", "il est dans la partie enregistrée")
	_verifier("feu" in str(histoire.deroulement.etape_en_cours().get("journal", "")), "l'objectif passe au feu : « %s »" % histoire.deroulement.etape_en_cours().get("journal", ""))
	_moi.dragon = {}
	_carte._reprendre()
	await _pas(150)
	_verifier(_oeufs() == 1 and _carte._au_nid and _carte._nid_ouvert, "perdu : il est de nouveau dans son nid, à prendre")
	_verifier("nid" in str(histoire.deroulement.etape_en_cours().get("journal", "")), "et l'objectif le redit")


# --- 7. Sans l'histoire ---------------------------------------------------------

func _sans_l_histoire() -> void:
	print("\n-- 7. Sans l'histoire : il se prend tout de suite --")
	Catalogue.forcer_systeme("histoire", false)
	_moi.reinitialiser()
	await _ouvrir_l_essai()
	_verifier(Histoire.ici(current_scene) == null or not Histoire.actif(), "l'histoire est éteinte")
	_verifier(is_instance_valid(_carte.oeuf) and _carte._au_nid and _carte._nid_ouvert, "l'œuf est dans son nid, ouvert")
	if is_instance_valid(_carte.oeuf):
		await _sur_le_bord()
		_verifier(_cliquer() and _moi.dragon.get("etape") == "porte", "le clic droit le prend")
	Catalogue.forcer_systeme("histoire", true)


# --- 8. Sans nid ----------------------------------------------------------------

func _sans_nid() -> void:
	print("\n-- 8. Sans « nid » dans les réglages : comme avant --")
	var regle: Dictionary = Allie.reglages()["nid"]
	Allie.reglages().erase("nid")
	_moi.reinitialiser()
	await _ouvrir_l_essai()
	_verifier(_nid == null and _carte.nid == null and not _carte.a_un_nid() and _oeufs() == 0, "les îles là : ni nid, ni œuf")
	var combats := get_nodes_in_group("dragon_combat")
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	combats[0]._sol_chute = _carte._au_sol(depart + Vector3(12, 0, 0))
	_carte._sur_dragon_tue(combats[0])
	await _pas(int(float(combats[0].reglages["chute_s"]) * 60.0) + 40)
	_verifier(_oeufs() == 1 and is_instance_valid(_carte.oeuf) and _carte.oeuf.global_position.distance_to(combats[0]._sol_chute) < 8.0,
		"le dragon abattu laisse son œuf là où il tombe")
	if is_instance_valid(_carte.oeuf):
		await _aller(_carte.oeuf.global_position + Vector3(0, 0, 2))
		_verifier(_cliquer() and _moi.dragon.get("etape") == "porte", "et on le prend, sans attendre de quête")
	Allie.reglages()["nid"] = regle


# --- 9. Les autres cartes -------------------------------------------------------

func _les_autres_cartes() -> void:
	print("\n-- 9. Les autres cartes --")
	for carte: String in ["jeu", "jeanzantest"]:
		_ouvrir(carte)
		await _pas(60)
		_verifier(get_nodes_in_group("nid_de_l_oeuf").is_empty() and get_nodes_in_group("oeuf_de_la_carte").is_empty() and _oeufs() == 0,
			"carte « %s » : ni nid, ni œuf" % carte)


# --- Le journal -----------------------------------------------------------------

func _le_journal() -> void:
	print("\n-- Le journal --")
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for attendu: String in ["[œuf de dragon] nid posé au sommet des îles, à", "[œuf de dragon] œuf dans son nid, en",
			"il y reste jusqu'à la quête " + QUETE, "[œuf de dragon] refusé : l'œuf reste dans son nid",
			"[œuf de dragon] pas d'œuf où il tombe : il attend dans son nid, les îles pas encore montées",
			"[œuf de dragon] pas d'œuf où il tombe : il attend dans son nid\n", ": il se prend", "[œuf de dragon] étape : porte",
			"[œuf de dragon] œuf laissé en"]:
		_verifier(attendu in texte, "écrit : « %s »" % attendu)
	# Le nid est lu à l'ouverture de la carte : le poser, quand les îles arrivent, ne coûte presque rien.
	var poses: Array[float] = []
	for trouve: RegExMatch in RegEx.create_from_string("nid posé au sommet des îles[^\\n]* en ([0-9.]+) ms").search_all(texte):
		poses.append(float(trouve.get_string(1)))
	_verifier(not poses.is_empty() and poses.max() < 8.0, "le poser quand les îles arrivent : %s ms (moins de 8 : une demi-image)" % [poses])
