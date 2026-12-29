extends SceneTree
## =============================================================================
## test_effets_lances.gd — Les cinq objets à lancer, en plus réaliste (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_lances.gd
##
## Ces effets montrent la vraie zone, ne changent ni les dégâts ni les durées, et
## n'existent pas sur la carte de jeu. Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const EffetObjet := preload("res://scripts/effet_objet.gd")
const EffetsObjets := preload("res://scripts/effets_objets.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const OBJETS := ["bombe_feu", "bombe_choc", "fiole_givre", "bombe_fumigene", "aimant"]
const SOL := Vector3(0.0, 300.0, 0.0)
const VIE := 1000000

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _lances: Node
var _journal: Node
var _poses: Array = []


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	print("=== Effets des objets à lancer ===")
	# Le journal ne s'écrit qu'avec --debug : le test pose le sien.
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _ouvrir("jeu")
	_carte_de_jeu()
	await _ouvrir("essai", false)
	var avant := await _mesurer()
	_sans_beaux_sorts()
	await _ouvrir("essai", true)
	_verifier(_lances != null, "« beaux_sorts » actif : les nouveaux effets sont là")
	if _lances != null:
		var apres := await _mesurer()
		_verifier(avant == apres, "mêmes dégâts, mêmes touchés avec et sans eux : %s" % [apres])
		await _zone_exacte()
		await _mur()
		await _dans_la_zone()
		await _durees()
		await _poids()
		await _heros_visible()
		await _pics_de_glace()
		await _pris_par_la_glace()
		await _choc_de_l_aimant()
		await _en_vol()
		await _visee_sur_le_relief()
		_au_journal()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(carte: String, beaux = null) -> void:
	_poses.clear()
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	if beaux != null:
		Catalogue.forcer_systeme("beaux_sorts", beaux)
		for nom in ["vagues", "tout_perdu_a_la_mort", "meteores_boss", "meteorites"]:
			Catalogue.forcer_systeme(nom, false)
	if _scene != null:
		_scene.free()
		await process_frame
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(5)
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	_lances = get_first_node_in_group("effets_lances")
	_boite(SOL + Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))
	_joueur.global_position = SOL + Vector3(0.0, 0.05, -12.0)
	await _images(5)


func _boite(ou: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


func _poser(ecart: Vector3) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = "squelette_guerrier"
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e.pv_max = VIE
	e.personnage.definir_pv_max(VIE)
	e.personnage.definir_pv(VIE)
	e.vitesse = 0.001
	e.portee_attaque = 0.0
	e.set_physics_process(false)
	_poses.append(e)
	return e


func _vider() -> void:
	for e in _poses:
		if is_instance_valid(e):
			e.free()
	_poses.clear()
	# La poussière des ennemis projetés vit une seconde : elle compterait dans l'étape suivante.
	for e in get_nodes_in_group(EffetsObjets.GROUPE) + get_nodes_in_group("objets_lances") + get_nodes_in_group("grands_effets"):
		e.free()
	await _images(2)


func _lancer(cle: String) -> Dictionary:
	return Catalogue.obtenir_objet(cle)["lancer"]


func _montrer(cle: String, ou := SOL + Vector3(0.0, 0.3, 0.0)) -> Node3D:
	return _lances.montrer(_scene, _lancer(cle), ou, EffetsObjets.GROUPE)


# --- Cartes --------------------------------------------------------------------------

func _carte_de_jeu() -> void:
	_verifier(_lances == null and _scene.get_node_or_null("LancerObjets") == null,
		"carte de jeu : ni objets à lancer, ni nouveaux effets")
	_reserves("carte de jeu")
	# Jeanzantest reprend les réglages de la carte d'essai.
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_reserves("carte qui hérite de la carte d'essai")
	CarteHeritiere.ranger()
	Catalogue.choisir_reglages("")


func _reserves(carte: String) -> void:
	for systeme in ["beaux_sorts", "objets_a_lancer"]:
		Catalogue.forcer_systeme(systeme, true)
		_verifier(not Catalogue.systeme_actif(systeme), "%s : %s y reste éteint, même forcé" % [carte, systeme])
		Catalogue.forcer_systeme(systeme, false)


func _sans_beaux_sorts() -> void:
	_verifier(_lances == null, "« beaux_sorts » coupé (F1) : anciens effets")
	EffetsObjets.montrer(_scene, _lancer("fiole_givre"), SOL, 4)
	var effet := get_nodes_in_group(EffetsObjets.GROUPE)[-1] as Node3D
	_verifier(effet != null and not "age" in effet, "    l'ancien givre se montre toujours")


# [touchés, dégâts] de chaque objet, sur les quatre mêmes ennemis.
func _mesurer() -> Array:
	var bilan := []
	for cle: String in OBJETS:
		await _vider()
		for ou in [Vector3(0.5, 0, 0), Vector3(0, 0, 4.8), Vector3(-6.4, 0, 0), Vector3(0, 0, 9.0)]:
			_poser(ou)
		await _images(3)
		var point := SOL + Vector3(0.0, 0.3, 0.0)
		EffetsObjets.montrer(_scene, _lancer(cle), point, 4)
		var touches := EffetObjet.appliquer(_scene, _lancer(cle), 80, point, SOL + Vector3(0, 0, -10))
		bilan.append([touches.size(), VIE - _poses[0].personnage.obtenir_pv(), VIE - _poses[3].personnage.obtenir_pv()])
		await _images(2)
		if _lances != null and cle == "bombe_feu":
			_verifier(_scene.find_children("Explosion*", "Node3D", false, false).is_empty() \
				and _scene.find_children("BelleExplosion*", "Node3D", false, false).is_empty(),
				"bombe de feu : une seule explosion, pas l'ancienne par-dessus")
	await _vider()
	return bilan


# --- Ce qu'on voit ----------------------------------------------------------------------

# Le bord dessiné est celui où l'on est touché, au centimètre.
func _zone_exacte() -> void:
	for cle: String in OBJETS:
		var e := _montrer(cle)
		var trace := e.get_node_or_null("Sol") as MeshInstance3D
		_verifier(trace != null, "%s : il y a une trace au sol" % cle)
		if trace == null:
			continue
		var plus_loin := 0.0
		for uv: Vector2 in trace.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
			plus_loin = maxf(plus_loin, uv.length())
		var rayon: float = _lancer(cle)["rayon"]
		_verifier(absf(plus_loin - rayon) < 0.01 and is_equal_approx(trace.material_override.get_shader_parameter("rayon"), rayon),
			"%s : le bord dessiné est à %.2f m, la zone à %.2f m" % [cle, plus_loin, rayon])
		var nuages := e.find_children("Bouffees*", "MultiMeshInstance3D", true, false)
		var trop_loin: float = nuages.map(func(n: Node) -> float: return n.get_meta("bord")).max()
		_verifier(trop_loin > 1.0 and trop_loin <= rayon + 0.05,
			"%s : aucune fumée ni poussière posée au-delà (%.2f m)" % [cle, trop_loin])
	await _vider()


# Rien n'est montré là où un mur protège.
func _mur() -> void:
	var mur := _boite(SOL + Vector3(0.0, 3.0, 2.0), Vector3(30.0, 6.0, 0.4))
	await _images(2)
	var trace := _montrer("fiole_givre").get_node("Sol") as MeshInstance3D
	var donnees := trace.mesh.surface_get_arrays(0)
	var derriere := 0.0
	var devant := 0.0
	for i in donnees[Mesh.ARRAY_TEX_UV].size():
		var place: Vector2 = donnees[Mesh.ARRAY_TEX_UV][i]
		var vu: float = donnees[Mesh.ARRAY_COLOR][i].a
		if place.y > 2.5:
			derriere = maxf(derriere, vu)
		elif place.y < 0.0:
			devant = maxf(devant, vu)
	_verifier(derriere == 0.0 and devant == 1.0, "un mur coupe la zone : rien n'est dessiné derrière")
	mur.free()
	await _vider()


# Les anciens signes plats (disque bleu, boules brunes) ne reviennent pas par-dessus.
func _dans_la_zone() -> void:
	var pousse := _poser(Vector3(1.5, 0, 0))
	await _images(3)
	_montrer("bombe_choc")
	EffetObjet.appliquer(_scene, _lancer("bombe_choc"), 0, SOL + Vector3(0, 0.3, 0), SOL)
	await _images(3)
	var nuages := get_nodes_in_group("grands_effets")
	_verifier(nuages.size() == 1 and nuages[0].find_child("Bouffees*", true, false) != null,
		"projeté : de la vraie poussière sous lui, sans les boules brunes")
	_verifier(ControlesEnnemi.de(pousse).repousse(), "    et il est bien projeté")
	await _vider()


func _durees() -> void:
	for cle: String in OBJETS:
		var lancer := _lancer(cle)
		var e := _montrer(cle)
		var tient: float = lancer.get("duree_s", lancer.get("ralentir_s", 0.0) + lancer.get("immobiliser_s", 0.0))
		_verifier(e.duree >= tient and e.duree <= 9.0, "%s : agit %.1f s, tout est effacé à %.1f s" % [cle, tient, e.duree])
	await _images(roundi(9.2 * 60.0))
	_verifier(get_nodes_in_group(EffetsObjets.GROUPE).is_empty(), "tout s'efface")


# La carte graphique du joueur est ancienne : peu de dessins, peu de particules.
func _poids() -> void:
	for cle: String in OBJETS:
		var debut := Time.get_ticks_usec()
		var e := _montrer(cle)
		var temps := (Time.get_ticks_usec() - debut) / 1000.0
		e.avancer(3.0)  # avec ce qui se brise à la fin
		var formes := e.find_children("*", "GeometryInstance3D", true, false)
		var grains := 0
		for forme: GeometryInstance3D in formes:
			if forme is CPUParticles3D:
				grains += forme.amount
			elif forme is MultiMeshInstance3D:
				grains += forme.multimesh.instance_count
		_verifier(formes.size() <= 11 and grains <= 160, "%s : %d dessins, %d grains, préparé en %.1f ms" % [
			cle, formes.size(), grains, temps])
	await _vider()
	for i in 12:
		EffetsObjets.montrer(_scene, _lancer(OBJETS[i % 5]), SOL + Vector3(i, 0.3, 0.0), 4)
	await _images(2)
	_verifier(get_nodes_in_group(EffetsObjets.GROUPE).size() == 4, "douze d'un coup : quatre à l'écran au plus")
	_verifier(get_nodes_in_group(EffetsObjets.GROUPE).all(func(e: Node) -> bool:
		return e.find_children("*", "OmniLight3D", true, false).size() <= 1), "une lampe au plus par effet")
	await _vider()


# La fumée s'ouvre autour du héros : sa place est donnée à chaque image.
func _heros_visible() -> void:
	for cle in ["bombe_fumigene", "bombe_feu", "bombe_choc"]:
		var e := _montrer(cle, _joueur.global_position + Vector3(0.0, 0.3, 2.0))
		await _images(4)
		var bouffees := e.find_children("Bouffees*", "MultiMeshInstance3D", true, false)
		_verifier(not bouffees.is_empty() and bouffees.all(func(b: MultiMeshInstance3D) -> bool:
			var m := b.material_override as ShaderMaterial
			return m.get_shader_parameter("degage") >= 1.0 and m.get_shader_parameter("heros").distance_to(
				_joueur.global_position + Vector3.UP) < 0.5), "%s : la fumée s'ouvre autour du héros" % cle)
		await _vider()


# De grands pics dès l'impact, dans la zone, jusqu'à la fin de l'effet.
func _pics_de_glace() -> void:
	var e := _montrer("fiole_givre")
	await _images(15)
	var pics := e.get_node_or_null("Pics") as MeshInstance3D
	_verifier(pics != null, "givre : de grands pics de glace")
	if pics == null:
		return
	var m := pics.material_override as ShaderMaterial
	var bord: float = pics.mesh.get_meta("bord")
	_verifier(m.get_shader_parameter("gx_time") > 0.2, "    ils jaillissent à l'impact")
	_verifier(bord > 3.0 and bord < e.rayon, "    leurs pointes restent dans la zone (%.2f m)" % bord)
	var debout: float = m.get_shader_parameter("rise_time") + m.get_shader_parameter("hold_time")
	var lancer := _lancer("fiole_givre")
	var tient: float = lancer["ralentir_s"] + lancer["immobiliser_s"]
	_verifier(debout + m.get_shader_parameter("stagger") <= tient + 0.01 and debout > tient - 0.5,
		"    ils se brisent quand les ennemis sont libérés (%.1f s)" % tient)
	var haut: float = m.get_shader_parameter("height")
	_glace_serree(pics.mesh)
	_verifier(m.get_shader_parameter("leave_time") > 1.5 and tient + m.get_shader_parameter("leave_time") <= e.duree,
		"    elle éclate et fond pendant %.1f s, puis tout s'efface à %.1f s" % [m.get_shader_parameter("leave_time"), e.duree])
	await _vider()
	var pres := _montrer("fiole_givre", _joueur.global_position + Vector3(0.0, 0.3, 2.0)).get_node("Pics") as MeshInstance3D
	_verifier((pres.material_override as ShaderMaterial).get_shader_parameter("height") < haut * 0.5,
		"    plus bas quand le héros est dans la zone : on le voit")
	await _vider()


# Des touffes et des trous, pas une lame tous les mètres ; et chacune est en morceaux.
func _glace_serree(maille: Mesh) -> void:
	var donnees := maille.surface_get_arrays(0)
	var pieds: PackedFloat32Array = donnees[Mesh.ARRAY_CUSTOM0]
	var milieux: PackedFloat32Array = donnees[Mesh.ARRAY_CUSTOM1]
	var lames := {}
	for i in range(0, pieds.size(), 4):
		var pied := Vector3(pieds[i], pieds[i + 1], pieds[i + 2])
		if not lames.has(pied):
			lames[pied] = {}
		lames[pied][Vector3(milieux[i], milieux[i + 1], milieux[i + 2])] = true
	var ecarts := []
	for pied: Vector3 in lames:
		ecarts.append(lames.keys().filter(func(p: Vector3) -> bool: return p != pied).map(
			func(p: Vector3) -> float: return p.distance_to(pied)).min())
	ecarts.sort()
	_verifier(ecarts[ecarts.size() / 2] < 0.3 and ecarts[-1] < 1.2, "    %d lames en touffes : la voisine est à %.2f m au milieu du lot, %.2f m au pire" % [
		lames.size(), ecarts[ecarts.size() / 2], ecarts[-1]])
	_verifier(lames.values().all(func(morceaux: Dictionary) -> bool: return morceaux.size() >= 2), "    chaque lame casse en morceaux")
	_verifier(pieds.size() / 12 < 14000, "    %d triangles" % (pieds.size() / 12))


# Tout arrive au cœur, puis le choc : des étincelles, et tout retombe.
func _choc_de_l_aimant() -> void:
	var e := _montrer("aimant")
	var tas := (e.get_node("Attires") as MultiMeshInstance3D).material_override as ShaderMaterial
	var choc: float = tas.get_shader_parameter("rassemble_s")
	_verifier(choc < _lancer("aimant")["immobiliser_s"], "aimant : le choc (%.1f s) vient avant que l'aimant lâche" % choc)
	await _images(roundi(choc * 60.0) - 6)
	_verifier(e.find_children("*", "CPUParticles3D", true, false).is_empty(), "    rien avant")
	await _images(12)
	_verifier(e.find_children("*", "CPUParticles3D", true, false).size() == 1, "    puis le fer frappe le fer")
	await _vider()


func _givrees(ennemi: Node3D) -> int:
	return ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false).filter(
		func(p: MeshInstance3D) -> bool: return p.material_overlay != null).size()


func _pris_par_la_glace() -> void:
	var gele := _poser(Vector3(1.0, 0, 0))
	var voisin := _poser(Vector3(-2.0, 0, 0))
	await _images(3)
	_verifier(_givrees(gele) == 0, "avant la fiole : aucun givre sur lui")
	gele.set_physics_process(true)
	EffetsObjets.montrer(_scene, _lancer("fiole_givre"), SOL + Vector3(0, 0.3, 0), 4)
	EffetObjet.appliquer(_scene, _lancer("fiole_givre"), 0, SOL + Vector3(0, 0.3, 0), SOL)
	await _images(5)
	_verifier(gele.get_node_or_null("GlaceAuxPieds") != null and gele.find_child("Givre", true, false) == null,
		"gelé : de la glace aux pieds, plus de disque bleu")
	_verifier(_givrees(gele) > 0 and gele.find_child("GlaceDuBuste*", true, false) != null,
		"    du givre sur le corps (%d pièces) et des cristaux sur les épaules" % _givrees(gele))
	_verifier(voisin.get_node("GlaceAuxPieds").material_override == gele.get_node("GlaceAuxPieds").material_override,
		"    une seule matière pour tous ceux qu'elle prend")
	await _images(roundi(2.6 * 60.0))
	_verifier(ControlesEnnemi.de(gele)._ralenti > 0.0 and _givrees(gele) > 0, "    encore là tant qu'il est retenu")
	await _images(roundi(1.9 * 60.0))
	_verifier(gele.find_children("Glace*", "", true, false).is_empty() and _givrees(gele) == 0
		and gele.get_node_or_null("GivreDuCorps") == null, "libéré : tout a disparu, il a ses matières d'avant")
	await _vider()
	# Ralenti par autre chose qu'un objet lancé : son signe habituel.
	var autre := _poser(Vector3(1.0, 0, 0))
	await _images(3)
	ControlesEnnemi.de(autre).ralentir(0.5, 1.0)
	await _images(2)
	_verifier(autre.find_child("Givre", true, false) != null, "ralenti par un sort : le signe d'avant")
	await _vider()


func _en_vol() -> void:
	for cle: String in OBJETS:
		var vol: Node3D = load("res://scripts/objet_lance.gd").new()
		vol.chemin = PackedVector3Array([SOL + Vector3.UP * 2.0, SOL + Vector3(0, 2, 1), SOL + Vector3(0, 1, 2), SOL + Vector3(0, 0.3, 3)])
		vol.chemin_modele = Catalogue.obtenir_objet(cle)["modele"]
		vol.effet = _lancer(cle)["effet"]
		_scene.add_child(vol)
		await _images(2)
		var trainee := vol.find_children("*", "CPUParticles3D", true, false)
		await _images(12)
		var restes := trainee.filter(func(p) -> bool: return is_instance_valid(p) and not p.emitting)
		_verifier(not trainee.is_empty() and not is_instance_valid(vol) and restes.size() == trainee.size(),
			"%s : une traînée en vol, qui s'éteint après l'arrivée" % cle)
		await _images(60)
		_verifier(trainee.all(func(p) -> bool: return not is_instance_valid(p)), "    puis disparaît")


# Le trait est au bord exact de la zone et suit le sol.
func _visee_sur_le_relief() -> void:
	var marche := _boite(SOL + Vector3(4.0, 0.4, 0.0), Vector3(3.0, 0.8, 20.0))
	await _images(2)
	var apercu: Node3D = load("res://scripts/apercu_lancer.gd").new()
	_scene.add_child(apercu)
	apercu.montrer(PackedVector3Array([SOL + Vector3(0, 1.6, -8), SOL + Vector3(0, 3, -4), SOL + Vector3(0, 0.3, 0)]), 5.0)
	var bord := 0.0
	var plus_haut := -INF
	var plus_bas := INF
	for point: Vector3 in apercu._rond.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var loin := Vector2(point.x - SOL.x, point.z - SOL.z).length()
		bord = maxf(bord, loin)
		if loin > 4.9:
			plus_haut = maxf(plus_haut, point.y - SOL.y)
			plus_bas = minf(plus_bas, point.y - SOL.y)
	_verifier(absf(bord - 5.0) < 0.01, "visée : le trait est à %.2f m, pour une zone de 5 m" % bord)
	_verifier(plus_haut > 0.7 and plus_bas < 0.2, "visée : il monte sur une marche de 0,8 m (de %.2f à %.2f m)" % [plus_bas, plus_haut])
	apercu.free()
	marche.free()


func _au_journal() -> void:
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	_verifier("[effets] objet lancé (givre) : nouvel effet, zone de 5.0 m" in texte, "le journal note chaque effet")
	root.get_node("Debug")._modules.clear()
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
