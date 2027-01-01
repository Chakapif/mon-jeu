extends SceneTree
## =============================================================================
## test_effets_dragons.gd — Les effets des dragons montrent la zone qui tue, rien d'autre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_dragons.gd
##
## Le bord dessiné est comparé, point par point, à la fonction qui tue. Le mur de feu garde
## ses places, ses heures et ses barrières. Vorndrak vole mieux sans changer de place. Les
## autres cartes gardent leurs dessins.

const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const Arc := preload("res://scripts/arc_de_feu.gd")
const BORD := "res://scripts/effets_dragons/bord.gdshaderinc"
const ATTENTE_MAX_MS := 240000

var _echecs := 0
var _scene: Node
var _boss: CharacterBody3D
var _joueur: CharacterBody3D
var _etape := "chargement de la carte"
var _fini_avant := 0


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + ATTENTE_MAX_MS
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Effets des dragons ===")
	_autres_cartes()
	Catalogue.choisir_reglages("essai")
	_verifier(EffetsDragons.actif(), "carte d'essai : effets_dragons allumé")
	# Cethiel seule : à deux, c'est duel_dragons.gd qui choisit quand elle souffle (test_duel_dragons.gd).
	Catalogue.forcer_systeme("duel_dragons", false)
	_scene = load("res://scenes/essai.tscn").instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	_boss = get_first_node_in_group("boss")
	_joueur.set_physics_process(false)
	_boss.set_physics_process(false)
	_etape = "coup de pied"
	await _coup_de_pied()
	_etape = "souffle"
	await _souffle()
	_etape = "arrêt"
	await _attaque_coupee()
	_etape = "mur de feu"
	_mur_de_feu()
	_etape = "flaque"
	_flaque_variee()
	_etape = "flammes légères"
	_flammes_legeres()
	_etape = "brèche dans un mur"
	await _breche()
	_etape = "rayon et griffes"
	await _rayon_et_griffes()
	_etape = "pont"
	await _sur_un_pont()
	_etape = "eau qui bout"
	await _eau_qui_bout()
	_etape = "vapeur"
	await _sur_l_eau()
	_etape = "plaie et roche ouverte"
	await _plaie_et_roche()
	_etape = "météorites"
	await _meteorites()
	_etape = "Vorndrak"
	await _vorndrak()
	_etape = "vol naturel"
	await _vol_naturel()
	_etape = "système coupé"
	_coupe()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé à l'étape : " + _etape)
		quit(1)


func _autres_cartes() -> void:
	for carte: String in ["", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		for systeme: String in ["effets_dragons", "vol_naturel", "dragon_nomme"]:
			_verifier(not Catalogue.systeme_actif(systeme), "carte « %s » : %s éteint" % [carte, systeme])
	_verifier(not ResourceLoader.has_cached("res://scripts/effets_dragons/nuees.gd"),
		"les autres cartes ne chargent ni les planches ni les shaders")


func _coup_de_pied() -> void:
	_boss.preparer_coup_de_pied()
	var zone: Node3D = _boss._zone
	_verifier(zone.has_method("frapper"), "coup de pied : la zone vivante est posée")
	var debut := Time.get_ticks_usec()
	zone._recevoir()
	print("   découpe reçue en %.1f ms, %d morceaux" % [(Time.get_ticks_usec() - debut) / 1000.0, zone.pieces.size()])
	_comparer("coup de pied", zone, 7.0, func(p: Vector3) -> bool: return _boss.dans_le_coup_de_pied(p), 0.0)
	_limite_brisee("coup de pied", zone)
	zone.frapper()
	_boss._annuler_attaque()
	await _images(2)
	_verifier(is_instance_valid(zone) and zone.age >= 0.0, "le coup donné, les pics restent un moment")
	await _images(ceili(float(zone.fiche["reste_s"]) * 60.0) + 10)
	_verifier(not is_instance_valid(zone), "puis la trace disparaît toute seule")


func _souffle() -> void:
	_boss.traque = true
	_boss._joueur = _joueur
	_boss._frapper_le_sol()
	var zone: Node3D = _boss._zone
	var marge: float = _boss.reglages["souffle"]["marge_joueur"]
	_comparer("souffle", zone, 24.0, func(p: Vector3) -> bool: return _boss.dans_le_souffle(p), marge)
	_limite_brisee("souffle", zone)
	await _images(3)
	_boss._cracher()
	_verifier(zone.age >= 0.0 and _boss._zone == zone, "le feu part de la zone annoncée")
	await _images(12)
	_verifier(zone._rayon != null and zone._rayon.visible, "souffle : un rayon continu, de la gueule au sol")
	await _images(58)
	_boss._annuler_attaque()
	_verifier(is_instance_valid(zone), "après le souffle, le sol fume encore")
	zone.queue_free()


func _attaque_coupee() -> void:
	_boss.preparer_coup_de_pied()
	var zone: Node3D = _boss._zone
	_boss._annuler_attaque()
	await _images(2)
	_verifier(not is_instance_valid(zone), "attaque coupée avant le coup : tout disparaît")


# La limite dessinée suit les fissures : elle déborde un peu, jamais vers le dedans, et le sol
# abîmé dépasse la zone sans qu'une motte s'y lève loin dehors.
func _limite_brisee(nom: String, zone: Node3D) -> void:
	zone._recevoir()
	var ecart := 0.0  # le relevé rapide dit la même chose que la mesure exacte, là où le bord se dessine
	for i in zone._bords.size():
		var exact: float = zone._au_bord(zone._coin + Vector2(i % zone._cotes.x, i / zone._cotes.x) * zone.PAS_FIN)
		if absf(exact) < 1.0:
			ecart = maxf(ecart, absf(exact - zone._bords[i]))
	_verifier(ecart < 0.05, "%s : le bord dessiné est exact à %.3f m près" % [nom, ecart])
	# Sans fenêtre, Godot ne compile pas les shaders : on lit la valeur dans leur texte.
	var lue := RegEx.create_from_string("deborde_m = ([0-9.]+);").search((load(BORD) as ShaderInclude).code)
	var deborde := float(lue.get_string(1)) if lue != null else INF
	for shader: String in ["terre", "sillon", "bord_devant"]:
		var code := (load("res://scripts/effets_dragons/%s.gdshader" % shader) as Shader).code
		_verifier(code.contains("\"bord.gdshaderinc\"") and deborde <= 0.35, "%s : la limite dessinée déborde de %s m au plus" % [shader, deborde])
	var plus_loin := 0.0
	var levees_dehors := 0
	for piece: Array in zone._morceaux_du_sol():
		var pire := 0.0
		for point: Vector2 in piece[0]:
			pire = minf(pire, zone._au_bord(point))
		plus_loin = maxf(plus_loin, -pire)
		if fposmod(piece[2] * 3.77, 1.0) < float(zone.fiche["levees"]) and -pire > zone.MOTTE_DEHORS:
			levees_dehors += 1
	_verifier(plus_loin > 0.5 and plus_loin < zone.MARGE, "%s : le sol abîmé se perd à %.1f m du bord" % [nom, plus_loin])
	_verifier(levees_dehors == 0, "%s : aucune motte levée loin du bord" % nom)


# Partout où l'on meurt, le sol est peint ; et là où il ne l'est pas, on ne meurt pas.
func _comparer(nom: String, zone: Node3D, loin: float, tue: Callable, marge: float) -> void:
	var hors := 0
	var oublies := 0
	var touches := 0
	for x in range(-int(loin * 2), int(loin * 2) + 1):
		for z in range(-int(loin * 2), int(loin * 2) + 1):
			var p := Vector3(x, 0.0, z) * 0.5
			var bord: float = zone._au_bord(Vector2(p.x, p.z))
			var ici: Vector3 = zone.global_position + p + Vector3.UP * zone.sol(Vector2(p.x, p.z))
			if tue.call(ici):
				touches += 1
				if bord < -0.06:
					hors += 1
			elif bord > marge + 0.35:
				oublies += 1
	_verifier(touches > 90 and hors == 0, "%s : %d points mortels, %d hors du bord dessiné" % [nom, touches, hors])
	_verifier(oublies <= touches / 25, "%s : %d points peints sans danger" % [nom, oublies])


# Une brèche coupe la bande : le reste brûle encore, sans se rallumer ni changer de place. Et
# beaucoup de feux à la fois se partagent peu de lampes.
func _breche() -> void:
	var murs := []
	for k in 8:
		var mur := Arc.new()
		mur.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
		mur.add_child(mur.allure)
		_scene.add_child(mur)
		var places := PackedVector3Array()
		var cotes := PackedVector3Array()
		var instants := PackedFloat32Array()
		var fume := PackedByteArray()
		for i in 20:
			places.append(Vector3(i, 0.0, k * 6.0))
			cotes.append(Vector3(i, 0.0, k * 6.0 - 2.0))
			cotes.append(Vector3(i, 0.0, k * 6.0 + 2.0))
			instants.append(1.0 + i * 0.05)
			fume.append(1)
		mur.poser(places, cotes, instants, {}, fume)
		mur.avancer(4.0)
		murs.append([mur, places, cotes, instants, fume])
	var lampes := get_nodes_in_group("lampes_de_mur").filter(func(l: Node3D) -> bool: return l.is_visible_in_tree()).size()
	_verifier(lampes > 0 and lampes <= int(EffetsDragons.reglages()["lampes_en_tout"]), "huit murs allumés : %d lampes en tout" % lampes)
	var arc: Node3D = murs[0][0]
	var avant := _pieds_des_flammes(arc.allure)
	var points: PackedVector3Array = murs[0][1]
	var bords: PackedVector3Array = murs[0][2]
	var heures: PackedFloat32Array = murs[0][3]
	var fumee: PackedByteArray = murs[0][4]
	for breche: Array in [["au milieu", 8, 4, {8: true}], ["au début", 0, 3, {5: true}]]:
		for k in int(breche[2]):
			var i: int = breche[1]
			points.remove_at(i)
			bords.remove_at(i * 2 + 1)
			bords.remove_at(i * 2)
			heures.remove_at(i)
			fumee.remove_at(i)
		arc.poser(points, bords, heures, breche[3], fumee)
		_verifier(not arc.allure._feux.is_empty(), "brèche %s : le reste du mur brûle aussitôt" % breche[0])
		if arc.allure._feux.is_empty():
			continue
		var apres := _pieds_des_flammes(arc.allure)
		var bougees := 0
		for pied: Vector3 in apres:
			bougees += 0 if avant.has(pied) else 1
		_verifier(bougees == 0 and apres.size() > 0 and apres.size() < avant.size(),
			"brèche %s : %d flammes sur %d, %d ont bougé" % [breche[0], apres.size(), avant.size(), bougees])
	# À plusieurs, chacun fume moins ; le dernier qui brûle retrouve toute sa fumée.
	var seul := float(EffetsDragons.reglages()["attaques"]["mur"]["fumee_opacite"])
	var dernier: Node3D = murs[7][0].allure
	var ensemble: float = dernier._fumee_voulue
	# Les murs ouverts d'une brèche ont moins de flammes que les autres : on les compte toutes.
	var semees: int = murs.reduce(func(somme: int, mur: Array) -> int: return somme + mur[0].allure._combien, 0)
	var montrees: float = dernier._serrees_voulues * semees
	_verifier(montrees <= maxf(float(EffetsDragons.reglages()["flammes_en_tout"]), 0.3 * semees) + 1.0, "huit murs : %d flammes montrées en tout" % montrees)
	for k in 7:
		murs[k][0].allure.retirer()
	_verifier(is_equal_approx(dernier._serrees_voulues, 1.0), "un mur seul montre toutes ses flammes")
	_verifier(ensemble < seul * 0.5 and is_equal_approx(dernier._fumee_voulue, seul), "fumée d'un mur : %.2f à huit, %.2f seul" % [ensemble, dernier._fumee_voulue])
	for mur: Array in murs:
		mur[0].queue_free()
	await _images(2)


func _pieds_des_flammes(allure: Node3D) -> Dictionary:
	var pieds := {}
	var grains: PackedFloat32Array = allure._feux[2].multimesh.buffer
	for i in range(0, grains.size(), 16):
		pieds[Vector3(grains[i + 3], grains[i + 7], grains[i + 11]).snapped(Vector3.ONE * 0.02)] = true  # déjà dans le monde
	return pieds


func _rayon_et_griffes() -> void:
	for attaque: Array in [["souffle_long", 45.0, 9.0], ["griffes", 8.0, 45.0]]:
		var ici := _boss.global_position
		var tour := EffetsDragons.tour_du_souffle(_boss, _boss.avant(), attaque[1], attaque[2])
		var zone := EffetsDragons.annoncer(_boss, attaque[0], "cethiel", tour, ici, 0.8)
		_verifier(zone != null, "%s : annoncé" % attaque[0])
		await _images(48)
		# Sans fenêtre, 48 images passent plus vite que la découpe, faite dans un fil.
		var limite := Time.get_ticks_msec() + 5000
		while zone._tache >= 0 and Time.get_ticks_msec() < limite:
			await _images(1)
		_verifier(zone.pieces.size() > 5, "%s : %d morceaux de sol" % [attaque[0], zone.pieces.size()])
		if attaque[0] == "griffes":
			_les_trois_sillons(zone)
		zone.frapper()
		await _images(20)
		_verifier(is_instance_valid(zone) and zone.age > 0.0, "%s : le coup est montré" % attaque[0])
		if attaque[0] == "souffle_long":
			_corps_coupe(zone)
		zone.queue_free()
		await _images(2)


# Un portail coupe son corps (mise_en_scene.gd) pendant qu'elle souffle : le corps est coupé en
# entier, le feu garde son dessin.
func _corps_coupe(zone: Node3D) -> void:
	var mise: Node3D = (load("res://scripts/mise_en_scene.gd") as GDScript).new()
	var rayon: Material = zone._rayon.material_override
	var avant: Array = mise._couper(_boss, _boss.global_position, Vector3.RIGHT)
	var peaux: Array = _boss.modele_racine.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return m.mesh != null)
	_verifier(rayon != null and zone._rayon.material_override == rayon, "corps coupé par un portail : le rayon garde son dessin")
	_verifier(not peaux.is_empty() and peaux.all(func(m: MeshInstance3D) -> bool:
		return m.material_override == null and (m.get_active_material(0) as ShaderMaterial).shader == mise._programme), "et tout son corps est coupé (%d morceaux)" % peaux.size())
	mise._decouper(avant)
	mise.free()


# Un mur à moitié sur l'herbe, à moitié posé à la surface du lac : l'eau bout sans flamme, l'herbe
# brûle, et la bande dessinée reste entière.
func _eau_qui_bout() -> void:
	const NIVEAU := -0.6
	const LOIN := Vector3(0.0, 0.0, 9000.0)  # aucun sol sous ces points
	var mur := Arc.new()
	mur.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
	mur.allure.niveau_eau = NIVEAU
	mur.add_child(mur.allure)
	_scene.add_child(mur)
	var places := PackedVector3Array()
	var cotes := PackedVector3Array()
	var instants := PackedFloat32Array()
	var fume := PackedByteArray()
	for i in 20:
		var p := LOIN + Vector3(i, NIVEAU + 0.05 if i >= 10 else 0.6, 0.0)
		places.append(p)
		cotes.append(p + Vector3(0, 0, -2))
		cotes.append(p + Vector3(0, 0, 2))
		instants.append(2.0 + i * 0.05)
		fume.append(1)
	mur.poser(places, cotes, instants, {}, fume)
	mur.avancer(1.0)
	var dessin: Node3D = mur.allure
	var tuiles: int = dessin._bande.multimesh.instance_count
	var nappe: int = dessin._nappe.multimesh.instance_count
	_verifier(nappe == 9 and tuiles == 10, "mur au bord du lac : %d tronçons d'eau, %d de terre, aucun trou" % [nappe, tuiles])
	_verifier(dessin._vapeur.multimesh.instance_count == 10 * int(dessin.fiche["eau"]["vapeurs_par_point"]), "la vapeur monte dès l'annonce, sur l'eau seulement")
	var avant: float = dessin._vapeur.material_override.get_shader_parameter("force")
	mur.avancer(6.0)
	var mouillees := 0
	for pied: Vector3 in _pieds_des_flammes(dessin):
		mouillees += int(pied.x >= 10.0 + LOIN.x)  # l'eau commence là ; sur l'herbe, une flamme penche de 0,8 m au plus
	_verifier(mouillees == 0 and dessin._combien > 0, "pas une flamme sur l'eau")
	_verifier(dessin._vapeur.material_override.get_shader_parameter("force") > avant and dessin._nappe.material_override.get_shader_parameter("force") == 1.0, "puis elle bout")
	mur.eteindre(6.0, 1.0)
	mur.avancer(6.5)
	_verifier(is_equal_approx(dessin._nappe.material_override.get_shader_parameter("force"), 0.5), "elle retombe avec le feu")
	mur.avancer(8.0)
	_verifier(not dessin.visible, "et disparaît")
	mur.queue_free()
	await _images(2)


# Le même souffle au sec, puis comme si l'eau couvrait tout.
func _sur_l_eau() -> void:
	var ici := _boss.global_position
	var tour := EffetsDragons.tour_du_souffle(_boss, _boss.avant(), 22.0, 45.0)
	for eau: float in [ici.y - 50.0, ici.y + 20.0]:
		var zone := EffetsDragons.annoncer(_boss, "souffle", "cethiel", tour, ici, 0.8, {"eau": eau})
		await _images(48)
		zone.frapper()
		var bouffees: int = zone._vapeur["jaillit"].size() / 16 if not zone._vapeur.is_empty() else 0
		_verifier(bouffees == (0 if eau < ici.y else int(zone.fiche["vapeur"])), "souffle %s : %d bouffées de vapeur" % ["au sec" if eau < ici.y else "sur l'eau", bouffees])
		zone.queue_free()
		await _images(2)


# Un piqué sur un pont étroit, loin au-dessus du sol : la terre et le bord restent sur le tablier.
func _sur_un_pont() -> void:
	const DEMI := 1.75
	const DEHORS := 0.8  # un morceau de 1 m dont le milieu est encore sur le pont
	var pont := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(DEMI * 2.0, 1.0, 40.0)
	pont.add_child(forme)
	_scene.add_child(pont)
	var ici := Vector3(0.0, 150.0, 0.0)
	pont.global_position = ici + Vector3.DOWN * 0.5
	await _images(3)
	var zone: Node3D = EffetsDragons.annoncer(_boss, "pique", "vorndrak", EffetsDragons.tour_rond(ici, 6.0), ici, 2.0)
	zone._recevoir()
	_verifier(not zone.pieces.is_empty() and zone.pieces.all(func(piece: Array) -> bool: return absf(piece[1].x) <= DEMI + 0.3),
			"pont : aucune motte au-dessus du vide (%d mottes)" % zone.pieces.size())
	_verifier(zone.pieces.any(func(piece: Array) -> bool: return piece[1].y > 4.0) and zone.pieces.any(func(piece: Array) -> bool: return piece[1].y < -4.0),
			"pont : la zone va d'un bout à l'autre du disque")
	for i in 2:
		var points: PackedVector3Array = zone.get_child(i).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var indices: Variant = zone.get_child(i).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var loin := 0.0
		var ecart := 0.0
		for k in (indices.size() if indices != null and not indices.is_empty() else points.size()):
			var p := points[indices[k] if indices != null and not indices.is_empty() else k]
			loin = maxf(loin, absf(p.x))
			ecart = maxf(ecart, absf(p.y - zone.AU_DESSUS))
		_verifier(loin <= DEMI + DEHORS + 0.2, "pont : dessin %d, à %.1f m du milieu au plus" % [i, loin])
		_verifier(ecart < 0.05, "pont : dessin %d, à plat sur le tablier (écart %.2f m)" % [i, ecart])
	zone.free()
	pont.free()


# Tracés dès l'annonce, d'un côté à l'autre, sans jamais sortir de ce qui blesse.
func _les_trois_sillons(zone: Node3D) -> void:
	var dedans := true
	var long := INF
	for ligne: PackedVector3Array in zone._lignes:
		long = minf(long, ligne[0].distance_to(ligne[-1]))
		for p in ligne:
			dedans = dedans and zone._au_bord(Vector2(p.x, p.z)) > -0.05
	_verifier(zone._lignes.size() == 3 and dedans and long > 1.0, "griffes : trois sillons dans la zone, le plus court fait %.1f m" % long)


func _plaie_et_roche() -> void:
	var plaie := EffetsDragons.plaie(_boss, "vorndrak", Vector3(0, 2, 0), 0.5)
	var roche := EffetsDragons.ouvrir_la_roche(_boss, "cethiel", 0.5)
	_verifier(EffetsDragons.ouvrir_la_roche(_boss, "cethiel", 0.6) == roche, "roche déjà ouverte : prolongée, pas doublée")
	_verifier(roche._peaux.size() > 0, "roche ouverte : la braise paraît sur le corps")
	await _images(160)
	_verifier(not is_instance_valid(plaie) and not is_instance_valid(roche), "la plaie s'éteint et la roche se referme seules")
	var reste := _boss.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.material_overlay != null).size()
	_verifier(reste == 0, "roche refermée : la peau est comme avant")


func _mur_de_feu() -> void:
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	for i in 30:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * 0.12)
		points.append(sens * 15.0)
		bords.append(sens * 13.0)
		bords.append(sens * 17.0)
		heures.append(10.0 + i * 0.04)
		fumee.append(1)
	var avant := Arc.new()
	var apres := Arc.new()
	apres.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
	apres.add_child(apres.allure)
	var identiques := true
	for arc in [avant, apres]:
		arc.bloquant = true
		_scene.add_child(arc)
		arc.poser(points, bords, heures, {12: true}, fumee)
	for temps: float in [8.0, 10.5, 12.0]:
		for arc in [avant, apres]:
			arc.avancer(temps)
		for x in range(-20, 21):
			for z in range(-20, 21):
				var p := Vector3(x, 0.5, z)
				if avant.touche(p, p, temps, 0.3, 0.2, 8.0) != apres.touche(p, p, temps, 0.3, 0.2, 8.0) \
						or avant.menace(p, temps, 1.0) != apres.menace(p, temps, 1.0):
					identiques = false
		for k in avant._formes.size():
			identiques = identiques and avant._formes[k].disabled == apres._formes[k].disabled
	_verifier(identiques and avant._formes.size() == apres._formes.size(), "mur de feu : même feu et mêmes barrières qu'avant")
	apres.eteindre(12.0)
	apres.avancer(13.0)
	_verifier(apres.libre() and not apres.allure.visible, "mur éteint : plus rien à l'écran")
	avant.queue_free()
	apres.queue_free()


# Une flaque prend d'un coup : ses flammes ne sont pas pour autant toutes pareilles.
func _flaque_variee() -> void:
	var arc := Arc.new()
	arc.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
	arc.allure.attaque = "flaque"
	arc.add_child(arc.allure)
	_scene.add_child(arc)
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	for i in 18:
		var dehors := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 18.0)
		points.append(dehors * 3.0)
		bords.append(Vector3.ZERO)
		bords.append(dehors * 6.0)
		heures.append(1.0)
		fumee.append(0)
	arc.poser(points, bords, heures, {}, fumee)
	arc.avancer(2.0)
	var tirages := {}
	var grains: PackedFloat32Array = arc.allure._feux[2].multimesh.buffer
	for i in range(0, grains.size(), 16):
		tirages[grains[i + 12]] = true
	_verifier(tirages.size() == grains.size() / 16, "flaque : %d flammes, %d formes" % [grains.size() / 16, tirages.size()])
	arc.free()


# Moins de flammes, mais aux mêmes endroits ; ce qui brûle ne change pas (_mur_de_feu).
func _flammes_legeres() -> void:
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	for i in 19:
		var dehors := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 18.0)
		points.append(dehors * 3.0)
		bords.append(Vector3.ZERO)
		bords.append(dehors * 6.0)
		heures.append(1.0 + i * 0.01)
		fumee.append(0)
	var etait: bool = Catalogue.systeme_actif("flammes_legeres")
	var dites: Array[String] = []
	var noter := func(ligne: String) -> void:
		if "flammes légères" in ligne:
			dites.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	var pieds := {}
	var shaders := {}
	for legeres: bool in [false, true]:
		Catalogue.forcer_systeme("flammes_legeres", legeres)
		var arc := Arc.new()
		arc.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
		arc.allure.attaque = "flaque"
		arc.add_child(arc.allure)
		_scene.add_child(arc)
		arc.poser(points, bords, heures, {}, fumee)
		arc.avancer(2.0)
		pieds[legeres] = _pieds_des_flammes(arc.allure)
		shaders[legeres] = arc.allure._feux[2].material_override.shader.resource_path.get_file()
		arc.free()
	Catalogue.forcer_systeme("flammes_legeres", etait)
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_verifier(dites.size() == 1, "flammes légères : une ligne au journal (%s)" % [dites])
	_verifier(shaders == {false: "flammes.gdshader", true: "flammes_legeres.gdshader"}, "flammes légères : leur propre dessin")
	_verifier(pieds[true].size() * 2 == pieds[false].size(), "flammes légères : %d au lieu de %d" % [pieds[true].size(), pieds[false].size()])


func _meteorites() -> void:
	var salve: Node = _boss._salve
	salve.tirage.seed = 4
	_verifier(salve.lancer(), "météorites : la salve part")
	salve._craches = int(salve._reglages["nombre"])
	salve.temps = 100.0
	salve._cracher()
	_verifier(salve._ancres.size() == int(salve._reglages["nombre"]) and salve._ancres[0].has_method("tomber"), "météorites : une zone vivante par impact")
	var zone: Node3D = salve._ancres[0]
	_comparer("météorite", zone, 4.0, func(p: Vector3) -> bool: return salve.dans_la_zone(0, p), float(salve._reglages["marge_joueur"]))
	_joueur.global_position += Vector3(0.0, 30.0, 0.0)
	salve.temps = float(salve._reglages["annonce"]) - 0.9
	salve._faire_tomber()
	_verifier(is_instance_valid(zone._rocher), "météorites : le rocher arrive pendant l'annonce")
	salve.temps = 100.0
	salve._faire_tomber()
	await _images(3)
	_verifier(is_instance_valid(zone) and zone.age >= 0.0 and salve.zones.is_empty(), "météorites : le cratère reste, la salve est finie")
	_joueur.global_position -= Vector3(0.0, 30.0, 0.0)
	_boss._annuler_attaque()
	for reste in get_nodes_in_group("effets_dragons"):
		reste.queue_free()
	await _images(2)


func _vorndrak() -> void:
	var attaques: Node = get_first_node_in_group("dragon_attaques")
	var combat: Node = attaques.get_parent().get_node("Combat")
	attaques.set_physics_process(false)
	_verifier(combat.reglages["nom"] == "Vorndrak" and combat._barre.find_children("*", "Label", true, false).any(
		func(l: Label) -> bool: return l.text == "Vorndrak"), "le dragon volant s'appelle Vorndrak")
	for flaque in attaques.flaques:
		_verifier(flaque.allure != null and flaque.allure.attaque == "flaque", "le feu du piqué a son dessin")
	attaques.lancer_pique()
	var zone: Node3D = attaques._zone_vivante
	var rayon: float = attaques.reglages["pique"]["rayon_m"]
	_verifier(zone != null and attaques._zones.is_empty(), "piqué : la zone vivante remplace le disque rouge")
	_comparer("piqué", zone, rayon + 3.0, func(p: Vector3) -> bool:
		return Vector2(p.x - attaques.zone_centre.x, p.z - attaques.zone_centre.z).length() <= rayon, 0.0)
	_joueur.global_position += Vector3(60.0, 0.0, 0.0)
	attaques._impact()
	_joueur.global_position -= Vector3(60.0, 0.0, 0.0)
	await _images(2)
	_verifier(is_instance_valid(zone) and zone.age >= 0.0, "piqué : le cratère reste après l'impact")
	attaques.annuler()
	# Au départ du héros et près du lac, le jeu ne laisse rien brûler : on cherche plus loin.
	var brulables := []
	for k in 48:
		var p: Vector3 = attaques._sol(_joueur.global_position + Vector3.UP * 30.0 + Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4.0) * (30.0 + 20.0 * (k / 8)))
		if attaques._peut_bruler(p) and not attaques._sur_la_montee(p, 6.0, false):
			brulables.append(p)
	_verifier(not brulables.is_empty(), "%d places sur 48 peuvent brûler" % brulables.size())
	if brulables.is_empty():
		return
	attaques.zone_centre = brulables[0]
	attaques._allumer_la_flaque()
	_verifier(attaques.flaques.any(func(f: Node) -> bool: return not f.libre() and f.allure.visible), "piqué : le feu qu'il laisse se voit")
	attaques._vol = {"centre": _joueur.global_position, "rayon": 16.0, "sens": 1.0, "sortie": Vector3.FORWARD, "en_hauteur": false}
	attaques._cracher()
	_verifier(is_instance_valid(attaques._jet) and not is_instance_valid(attaques._souffle), "mur : le feu tombe de sa gueule")
	var jet: Node3D = attaques._jet
	await _images(12)
	_verifier(jet._rayon.visible and jet._place(jet._gueules, 0.0).length() < 0.01, "mur : son feu est un rayon continu, il part de la gueule")
	jet.couper()
	await _images(40)
	_verifier(not is_instance_valid(jet) or not jet._rayon.visible, "mur : coupé, le rayon quitte la gueule puis disparaît")
	attaques._vol = {}
	combat._visee = _joueur.global_position + Vector3.UP
	combat._cracher(Vector3.FORWARD, combat.reglages["vol"]["attaques"]["crachat"])
	_verifier(combat._boules.size() == 1 and combat._boules[0].get_child_count() == 1 and combat._boules[0].get_child(0).has_method("bruler"), "crachat : sa boule de feu")
	combat._boules[0].global_position = combat._visee
	combat._suivre_les_boules(combat.reglages["vol"]["attaques"]["crachat"])
	_verifier(combat._boules.is_empty(), "crachat : la boule touche là où elle touchait")
	combat._arreter_les_attaques()
	attaques.eteindre_tout()
	await _images(5)


# Pour l'œil seulement : la place du corps, qu'on frappe, ne change pas d'un cheveu.
func _vol_naturel() -> void:
	var dragon: Node3D = get_first_node_in_group("dragon_attaques").get_parent()
	var naturel: SkeletonModifier3D = dragon._naturel
	_verifier(naturel != null, "carte d'essai : vol_naturel allumé")
	dragon.set_process(false)
	naturel.set_physics_process(false)
	var corps: Node3D = naturel.corps
	var garde := corps.global_transform
	var vitesses := PackedFloat32Array()
	var penche := 0.0
	var bouge := false
	for i in 600:
		var angle := i / 60.0 * 0.5  # un virage serré : 25 m de rayon à 12 m/s
		corps.global_transform = Transform3D(Basis(Vector3.UP, angle + PI / 2.0), Vector3(sin(angle), 1.0, cos(angle)) * 25.0)
		var pose := corps.global_transform
		naturel.avancer(1.0 / 60.0)
		bouge = bouge or not pose.is_equal_approx(corps.global_transform)
		vitesses.append(naturel.animation.speed_scale)
		penche = naturel.roulis
	vitesses.sort()
	print("   battements de %.2f à %.2f, penché de %.0f°" % [vitesses[0], vitesses[-1], rad_to_deg(penche)])
	_verifier(not bouge, "vol naturel : le corps à frapper reste sur son trajet")
	_verifier(vitesses[0] >= 0.6 and vitesses[-1] - vitesses[0] > 0.15, "vol naturel : battements irréguliers, jamais arrêtés")
	_verifier(absf(penche) > deg_to_rad(15.0) and absf(penche) <= naturel.penche_max + 0.2, "vol naturel : il penche dans le virage")
	# Le côté de l'aile basse est celui du virage.
	var droite := Basis(Vector3.BACK, penche).x
	var centre := corps.global_basis.inverse() * Vector3(-corps.global_position.x, 0.0, -corps.global_position.z)
	_verifier(droite.y * centre.x < 0.0, "vol naturel : du bon côté")
	corps.global_transform = garde
	dragon.set_process(true)


func _coupe() -> void:
	Catalogue.forcer_systeme("effets_dragons", false)
	_boss.preparer_coup_de_pied()
	_verifier(_boss._zone is MeshInstance3D, "système coupé : la zone plate d'avant")
	_boss._annuler_attaque()


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
