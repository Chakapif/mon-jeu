extends SceneTree
## =============================================================================
## test_foule_signes.gd — Ce qu'on voit et entend de la foule qui presse
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_foule_signes.gd
## Dans la vraie mine, ennemis figés et posés autour du héros, comme test_foule.gd (les
## règles). Sans fenêtre, rien n'est dessiné ni entendu : on contrôle ce qui est montré, où,
## quand, et quels sons partent, pas leur allure.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Butin := preload("res://scripts/butin.gd")
const EcranBilan := preload("res://scripts/ecran_bilan.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Vagues := preload("res://scripts/vagues_chateau.gd")
const SYSTEME := "foule_qui_presse"
const SIGNES := "res://scripts/foule_signes.gd"
const GROUPES := "res://scripts/coups_groupes.gd"
const PLACE := Vector3(0.0, 0.1, -25.0)
const AU_LOIN := Vector3(0.0, 0.1, -100.0)
const IMAGE := 1.0 / 60.0

var _echecs := 0
var _joueur: Node
var _heros: CharacterBody3D
var _combat: Node
var _vagues: Node3D
var _hud: CanvasLayer
var _sons: Node
var _foule: Node
var _signes: Node


func _init() -> void:
	await process_frame
	root.get_node("Sauvegarde").actif = false
	_sons = root.get_node("Sons")
	Catalogue.choisir_reglages(Cartes.CARTES["mines"]["reglages"])
	Catalogue.forcer_systeme(SYSTEME, false)
	await _ouvrir_la_mine()
	_eteint()
	Catalogue.forcer_systeme(SYSTEME, true)
	await _ouvrir_la_mine()
	_signes = _vagues.get("_signes")
	_verifier(_signes != null, "système allumé : la foule se voit et s'entend")
	if _signes != null:
		var lampes := _lampes()
		await _agrippe()
		await _les_touches()
		await _alerte()
		await _a_terre()
		await _feroces()
		await _coups_groupes()
		_causes()
		_verifier(_lampes() == lampes, "aucune lumière en plus (%d avant, %d après)" % [lampes, _lampes()])
		await _le_tombeau_tombe()
		await _mort()
		current_scene.free()
		_verifier(load(GROUPES).toutes_les_s == 0.0 and _etouffoirs() == 0, "la mine fermée, les autres cartes retrouvent leurs sons")
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


# --- La mine, le héros et la foule ---------------------------------------------------

func _ouvrir_la_mine() -> void:
	change_scene_to_file(Cartes.CARTES["mines"]["scene"])
	for i in 90:
		await physics_frame
	_joueur = root.get_node("Joueur")
	_heros = current_scene.get_node("Player")
	_combat = _heros.get_node("CombatJoueur")
	_vagues = current_scene.get_node("Vagues")
	_hud = current_scene.get_node("Hud")
	_foule = _vagues.get("_foule")
	while not _vagues._navigation.est_prete():
		await physics_frame
		OS.delay_msec(5)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	Assaut.reglages()["plaisirs"]["coup_de_foule"]["actif"] = false
	_joueur.ameliorations.charger_dictionnaire({"paliers_choisis": 30})
	_joueur.personnage.immortel = true
	_joueur.personnage.definir_niveau(1)
	for noeud in current_scene.get_children():
		if noeud.name == "CommandesStyles":
			noeud.style(PackedStringArray(["guerrier"]))
	var torse: String = Butin.creer_objet(_joueur, Styles.reglages()["tenues"].find_key("guerrier"))
	_joueur.inventaire.ajouter(torse)
	_joueur.equiper("torse", torse)
	_vagues.retenir_fin(&"test")
	_vagues.commande(PackedStringArray(["5"]))
	_heros.global_position = PLACE
	for i in 5:
		await physics_frame
	for paquet in _vagues._paquets:
		paquet["parti"] = true
	while _vagues.restants() > _vagues.ennemis_vivants().size():
		await physics_frame
	for ennemi: Node3D in _vagues.ennemis_vivants():
		ennemi.coup_subi = func(_lui: Node3D, _montant: int) -> int: return 0
	_vagues.numero = 1
	await _rien_autour()


func _secondes(duree: float) -> void:
	for i in roundi(duree / IMAGE):
		await physics_frame


func _rien_autour() -> void:
	for ennemi: Node3D in _vagues.ennemis_vivants():
		ennemi.set_physics_process(false)
		ennemi._impact_dans = -1.0
		ennemi._poussee_restante = 0.0
		if ennemi.coup_leve != null:
			ennemi.coup_leve.baisser()
		ennemi._changer_etat(ennemi.Etat.REPOS)
		ennemi.global_position = AU_LOIN
	_combat.interrompre()
	_combat.pouvoirs.tout_arreter()
	Etourdissement.lever(_heros)
	_combat.rendre_tous_les_sorts()
	_combat._charges = 4
	_joueur.personnage.restaurer_tout()
	_heros.global_position = PLACE
	_heros.velocity = Vector3.ZERO
	for tour in 2:
		if _foule != null:
			_foule.oublier()
		for i in 12:
			await physics_frame


func _de_la_sorte(id: String, combien: int) -> Array:
	return _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.get_meta("sorte") == id).slice(0, combien)


func _poser(ennemis: Array, rayon: float) -> Array:
	for i in ennemis.size():
		var ou := Vector3(rayon, 0.0, 0.0).rotated(Vector3.UP, i * TAU / ennemis.size())
		ennemis[i].global_position = _heros.global_position * Vector3(1, 0, 1) + Vector3(0.0, PLACE.y, 0.0) + ou
		ennemis[i].modele_racine.global_rotation.y = atan2(-ou.x, -ou.z)
		ennemis[i]._changer_etat(ennemis[i].Etat.POURSUITE)
	return ennemis


func _entourer(combien: int, rayon := 1.3) -> Array:
	return _poser(_de_la_sorte("gobelin_des_mines", combien), rayon)


func _sonne(evenement: String) -> int:
	var fois := 0
	for cle: String in _sons._joues:
		fois += _sons._joues[cle] if cle == evenement or cle.begins_with(evenement + " en ") else 0
	return fois


func _lampes() -> int:
	return current_scene.find_children("*", "Light3D", true, false).size()


func _etouffoirs() -> int:
	var nombre := 0
	for bus in AudioServer.bus_count:
		for i in AudioServer.get_bus_effect_count(bus):
			nombre += int(AudioServer.get_bus_effect(bus, i) is AudioEffectAmplify)
	return nombre


# Ce qui cerne les touches, de 1 à 6.
func _cernees() -> Array:
	return range(6).filter(func(case: int) -> bool:
		return _hud.emplacements_sorts[case]._motifs.has("foule")).map(func(case: int) -> int: return case + 1)


func _barre() -> Array:
	return _joueur.personnage.sorts.obtenir_barre()


# --- Système éteint --------------------------------------------------------------------

func _eteint() -> void:
	print("\n-- Système éteint : comme avant --")
	_verifier(_vagues.get("_signes") == null and _vagues.find_children("FouleSignes", "", true, false).is_empty(), "rien n'est créé")
	_verifier(not ResourceLoader.exists(GROUPES) or load(GROUPES).toutes_les_s == 0.0 and _etouffoirs() == 0, "chaque coup garde son bruit et sa secousse")
	_verifier(not _vagues._bilan_de_la_partie(false).has("phrase"), "l'écran de fin écrit la même cause")


# --- Agrippé -----------------------------------------------------------------------------

func _agrippe() -> void:
	print("\n-- Agrippé --")
	var texte: Label3D = _signes._texte
	var knight: Node3D = _heros.get_node("Knight")
	var debout := knight.position
	_verifier(not texte.visible and not _signes._cercle.visible and _cernees().is_empty(), "au calme, rien")
	var grogne := _sonne("foule_grogne")
	var gobelins := _entourer(12)
	await _secondes(0.35)
	_verifier(not _foule.est_agrippe() and _sonne("foule_grogne") == grogne + 1, "juste avant : un grognement, un seul")
	var bras: Array = _signes._bras.values().filter(func(b: SkeletonModifier3D) -> bool: return b.tendu)
	_verifier(bras.size() == int(_signes._reglages["bras"]), "%d tendent les bras, pas les douze" % bras.size())
	await _secondes(0.2)
	var vers := []
	for b: SkeletonModifier3D in bras:
		vers.append(b.vise_a())
	_verifier(vers.min() > 0.9, "leurs bras pointent vers lui (%.2f au moins, 1 : tout droit)" % vers.min())
	_verifier(_foule.est_agrippe() and texte.visible and texte.text == "AGRIPPÉ", "« %s » s'écrit au-dessus de lui" % texte.text)
	var tire := 0.0
	for i in 20:
		await physics_frame
		tire = maxf(tire, knight.position.distance_to(debout))
	_verifier(tire > 0.03 and tire < 0.2 and _heros.global_position.distance_to(PLACE) < 0.2, "il est tiré (%.0f cm), son corps ne change pas de place" % (tire * 100.0))
	gobelins[0]._impact_dans = 0.3
	await _secondes(0.25)
	var frappeur: SkeletonModifier3D = _signes._bras.get(gobelins[0])
	_verifier(frappeur == null or not frappeur.tendu or frappeur.force(1) < 0.1, "celui qui frappe garde son bras d'arme libre")
	_cadre(texte)
	await _rien_autour()
	await _secondes(0.3)
	_verifier(not texte.visible and _cernees().is_empty() and knight.position.is_equal_approx(debout), "libre : plus rien, il se tient droit")
	_verifier(_signes._bras.values().all(func(b: SkeletonModifier3D) -> bool: return not b.active), "les bras retombent")


# Une fenêtre de 1280 × 720 : le texte ne touche ni la vie ni les sorts.
func _cadre(texte: Label3D) -> void:
	var camera := root.get_camera_3d()
	var pixels := float(root.get_visible_rect().size.y) / 720.0
	var milieu := camera.unproject_position(texte.global_position)
	for dit: String in [_signes._reglages["mots"]["agrippe"], _signes._reglages["mots"]["alerte"]]:
		var police := texte.font if texte.font != null else ThemeDB.fallback_font
		var grand: Vector2 = police.get_string_size(dit, HORIZONTAL_ALIGNMENT_LEFT, -1, texte.font_size) * _signes.TAILLE * 1.15 \
			/ (2.0 * tan(deg_to_rad(camera.fov) / 2.0)) * 720.0 * pixels
		var place := Rect2(milieu - grand / 2.0, grand)
		var gene := []
		for noeud: Control in [_hud.barre_pv, _hud.get_node("Racine/ZoneVitales/BarreMana"), _hud.barre_sorts]:
			if place.intersects(noeud.get_global_rect()):
				gene.append(noeud.name)
		_verifier(gene.is_empty() and grand.x < 1280.0 * pixels * 0.6, "« %s » : %.0f × %.0f points, loin de la vie et des sorts %s" % [dit, grand.x / pixels, grand.y / pixels, gene])
	_verifier(texte.no_depth_test and texte.fixed_size, "il se lit à travers la foule, à la même taille de près et de loin")
	_verifier(_hud.layer > 0, "et il reste dessous tout ce qui est écrit à l'écran")


func _les_touches() -> void:
	print("\n-- Les touches qui sauvent --")
	await _rien_autour()
	_entourer(3)
	await _secondes(0.7)
	_verifier(_cernees() == [2, 3, 4, 5], "agrippé, tout est prêt : %s" % [_cernees()])
	_combat._recharges[_barre()[2]] = 5.0
	await _secondes(0.15)
	_verifier(_cernees() == [2, 4, 5], "la 3 se recharge : elle s'éteint %s" % [_cernees()])
	_combat._charges = 0
	await _secondes(0.15)
	_verifier(_cernees() == [4, 5], "le coup brutal n'est pas chargé : la 2 aussi %s" % [_cernees()])
	_combat.lancer_case(4)
	await _secondes(0.15)
	_verifier(_cernees().is_empty(), "une touche le libère : elles s'éteignent")


# --- L'alerte ------------------------------------------------------------------------------

func _alerte() -> void:
	print("\n-- Ils vont le renverser --")
	await _rien_autour()
	var bruitages := AudioServer.get_bus_index("Bruitages")
	var hurle := _sonne("foule_hurle")
	_entourer(8, 2.1)
	while not _foule.en_alerte():
		await physics_frame
	var rayons := []
	var visible := true
	var moins := 0.0
	for i in 46:
		await physics_frame
		visible = visible and _signes._cercle.visible
		rayons.append(_signes._cercle.rayon)
		moins = minf(moins, _signes._baisse)
	_verifier(_signes._texte.visible and _signes._texte.text == "ILS VONT TE RENVERSER", "« %s »" % _signes._texte.text)
	_verifier(_cernees() == [2, 3, 4, 5], "les touches s'allument %s" % [_cernees()])
	_verifier(visible and rayons[0] > 2.9 and rayons[-1] < 0.8, "le cercle rouge se ferme : %.1f m, puis %.1f m" % [rayons[0], rayons[-1]])
	_verifier(range(1, rayons.size()).all(func(i: int) -> bool: return rayons[i] <= rayons[i - 1]), "sans jamais se rouvrir")
	_verifier(Vector2(_signes._cercle.global_position.x - _heros.global_position.x, _signes._cercle.global_position.z - _heros.global_position.z).length() < 0.05,
		"il est sous ses pieds")
	_verifier(_sonne("foule_hurle") == hurle + 1, "toute la foule hurle, une fois")
	_verifier(moins <= -8.0 and _etouffoirs() == 3 and _hurleur() != null and _hurleur().bus == &"Master", "les autres sons baissent de %.0f dB pendant le cri" % -moins)
	_combat.lancer_case(1)
	await _secondes(0.2)
	_verifier(not _signes._cercle.visible and not _signes._texte.visible and _cernees().is_empty(), "un sort à temps : tout s'efface")
	await _secondes(1.6)
	_verifier(_signes._baisse == 0.0 and not AudioServer.is_bus_effect_enabled(bruitages, _signes._rang(bruitages)), "les sons reviennent")


func _hurleur() -> AudioStreamPlayer:
	for lecteur: AudioStreamPlayer in _sons._lecteurs:
		if lecteur.stream != null and "hurlement" in lecteur.stream.resource_path:
			return lecteur
	return null


# --- À terre, puis debout ------------------------------------------------------------------

func _a_terre() -> void:
	print("\n-- À terre, puis debout --")
	await _rien_autour()
	_entourer(8, 2.1)
	while not _foule.a_terre():
		await physics_frame
	await _secondes(0.15)
	_verifier(not _signes._texte.visible and _signes._cercle.sens != _signes._cercle.FERME, "à terre : le cercle s'efface, « Renversé » prend la place du texte")
	_verifier(_cernees() == [5], "seule la touche 5 s'allume %s" % [_cernees()])
	_combat._recharges[_barre()[4]] = 9.0
	await _secondes(0.15)
	_verifier(_cernees().is_empty(), "pas si elle se recharge")
	while _foule.a_terre():
		await physics_frame
	await _secondes(0.05)
	_verifier(_signes._cercle.visible and _signes._cercle.sens == _signes._cercle.OUVRE, "relevé : le cercle s'ouvre")
	await _secondes(0.6)
	_verifier(not _signes._cercle.visible, "puis disparaît")


# --- Féroces ---------------------------------------------------------------------------------

func _peau(ennemi: Node3D) -> Material:
	var maille: MeshInstance3D = ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false)[0]
	return maille.get_surface_override_material(0)


func _feroces() -> void:
	print("\n-- Féroces --")
	await _rien_autour()
	var tous: Array = _de_la_sorte("gobelin_des_mines", 8) + _de_la_sorte("gobelin_rapide", 2) + _de_la_sorte("gobelin_tetu", 2) + _de_la_sorte("gobelin_archer", 3)
	var peaux := tous.map(_peau)
	_signes._avant_de_crier = 0.0
	var crie := _sonne("foule_feroce")
	_poser(tous, 3.6)
	await _secondes(0.3)
	_verifier(_foule.est_feroce() and _sonne("foule_feroce") == crie + 1, "un cri")
	_verifier(tous.all(func(e: Node3D) -> bool: return _signes._yeux.rouges(e)), "les %d ont les yeux rouges, archers compris" % tous.size())
	var rouges := {}
	for ennemi: Node3D in tous.filter(func(e: Node3D) -> bool: return e.attaque.is_empty()):
		rouges[_peau(ennemi)] = true
	_verifier(rouges.size() <= 3 and rouges.keys().all(func(m: Material) -> bool: return m is ShaderMaterial and m.shader.get_shader_uniform_list().size() >= 4),
		"une matière par peau, pas une par gobelin (%d), et le dessin des yeux se lit" % rouges.size())
	var venu: Node3D = _de_la_sorte("gobelin_des_mines", 9)[8]
	venu.global_position = _heros.global_position + Vector3(12.0, 0.0, 0.0)
	venu._changer_etat(venu.Etat.POURSUITE)
	await _secondes(0.25)
	_verifier(_signes._yeux.rouges(venu), "un nouveau venu aussi")
	var loin: Node3D = _de_la_sorte("gobelin_des_mines", 10)[9]
	_verifier(not _signes._yeux.rouges(loin), "pas celui qui ne lui en veut pas")
	for ennemi: Node3D in tous.slice(3):
		ennemi.global_position = AU_LOIN
	tous[2]._impact_dans = 0.3
	await _secondes(0.12)
	_verifier(not _foule.est_feroce() and not tous.any(func(e: Node3D) -> bool: return _signes._yeux.rouges(e)) and tous.map(_peau) == peaux, "calmés : leurs yeux s'éteignent, leur peau est rendue")
	var pas: float = tous[0]._poussee.length() * tous[0].DUREE_POUSSEE
	_verifier(absf(pas - 0.8) < 0.01 and tous[0]._poussee.dot(tous[0].global_position - _heros.global_position) > 0.0, "ceux qui restent reculent d'un pas (%.1f m)" % pas)
	_verifier(tous[2]._poussee_restante <= 0.0 and tous[2]._impact_dans > 0.0, "sauf celui dont le coup est parti")


# --- Vingt coups par seconde ----------------------------------------------------------------

func _coups_groupes() -> void:
	print("\n-- Vingt coups par seconde --")
	await _rien_autour()
	await _secondes(0.3)
	_joueur.personnage.immortel = false
	var blesse := _sonne("joueur_blesse")
	var gobelin: Node3D = _de_la_sorte("gobelin_des_mines", 1)[0]
	gobelin.global_position = PLACE + Vector3(1.5, 0, 0)
	var souffle := _sonne("ennemi_coup")
	var baisses := 0
	for i in 20:
		var avant: int = _joueur.personnage.obtenir_pv()
		_combat.recevoir_degats(10, true, "Gobelin des mines")
		gobelin.coup_donne.emit()
		baisses += int(_joueur.personnage.obtenir_pv() < avant and is_equal_approx(_hud.barre_pv.value, _joueur.personnage.obtenir_pv()))
		await _secondes(0.05)
	_verifier(baisses == 20, "la vie baisse à chaque coup, sur la barre aussi (%d sur 20)" % baisses)
	blesse = _sonne("joueur_blesse") - blesse
	souffle = _sonne("ennemi_coup") - souffle
	_verifier(blesse >= 1 and blesse <= 11, "ses cris de douleur : %d, pas 20" % blesse)
	_verifier(souffle >= 8 and souffle <= 11, "les bruits de leurs coups : %d, pas 20" % souffle)
	var groupes: GDScript = load(GROUPES)
	var passes := 0
	for i in 60:
		passes += int(groupes.laisse("test"))
		await physics_frame
	_verifier(passes == 10, "au plus dix par seconde, secousses comprises (%d)" % passes)
	_joueur.personnage.immortel = true


# --- La cause de la mort --------------------------------------------------------------------

func _causes() -> void:
	print("\n-- La cause de la mort --")
	var dire := func(a_terre: bool, tenu: bool, dernier: String, autour: int) -> String:
		_foule._au_sol = a_terre
		_foule._tenu = tenu
		_signes._renverse_par = 12
		var bilan := {"genre": Vagues.genre_de_la_cause(dernier, autour), "autour": autour, "cause": dernier, "phrase": _signes.cause(dernier, autour)}
		_foule._au_sol = false
		_foule._tenu = false
		return EcranBilan._cause(bilan)
	for cas in [
			[true, false, "Gobelin des mines", 14, "Renversé par une foule de 12 gobelins"],
			[true, false, "Troll", 14, "Renversé par une foule de 12 gobelins, achevé par : Troll"],
			[false, true, "Gobelin des mines", 9, "Agrippé par une foule de 9 gobelins"],
			[false, false, "Grand troll des montagnes", 9, "Tué par : Grand troll des montagnes, avec 9 gobelins autour de toi"],
			[false, true, "Troll", 9, "Tué par : Troll, avec 9 gobelins autour de toi"],
			[false, false, "Gobelin des mines", 9, "Tué par : une foule de 9 gobelins"],
			[false, true, "Gobelin des mines", 3, "Tué par : Gobelin des mines, avec 3 gobelins autour de toi"]]:
		var dit: String = dire.call(cas[0], cas[1], cas[2], cas[3])
		var large := ThemeDB.fallback_font.get_string_size(dit, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		_verifier(dit == cas[4] and large < 1180.0, "« %s » (%.0f points)" % [dit, large])


# Le tombeau tombé tue le héros avec lui : la foule qui le tenait n'y est pour rien.
func _le_tombeau_tombe() -> void:
	print("\n-- Le tombeau tombe --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	for cas in [["agrippé", 1.5], ["à terre", 2.1]]:
		await _rien_autour()
		_entourer(8, cas[1])
		while not (_foule.a_terre() if cas[0] == "à terre" else _foule.est_agrippe()):
			await physics_frame
		_joueur.personnage.immortel = false
		_combat.tuer(true, Vagues.CHUTE)
		var dit := EcranBilan._cause(_vagues._bilan)
		_verifier(not _joueur.personnage.est_vivant() and dit == Assaut.mot("tombe"), "%s : « %s »" % [cas[0], dit])
		await _ouvrir_la_mine()
		_signes = _vagues._signes


# Pour de bon : à terre, sous leurs coups.
func _mort() -> void:
	print("\n-- Mort à terre --")
	await _rien_autour()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_entourer(8, 2.1)
	while not _foule.a_terre():
		await physics_frame
	_joueur.personnage.immortel = false
	_combat.recevoir_degats(100000, true, "Gobelin des mines")
	_verifier(_vagues._bilan.get("phrase", "") == "Renversé par une foule de 8 gobelins", "« %s »" % _vagues._bilan.get("phrase", "rien"))
	await _secondes(0.5)
	_verifier(not _signes._texte.visible and not _signes._cercle.visible and _cernees().is_empty() \
		and not _vagues.ennemis_vivants().any(func(e: Node3D) -> bool: return _signes._yeux.rouges(e)), "mort : tout s'efface")
	_verifier(_vagues.ennemis_vivants().all(func(e: Node3D) -> bool: return e._poussee_restante <= 0.0), "et personne ne recule")
