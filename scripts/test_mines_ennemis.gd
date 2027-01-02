extends SceneTree
## =============================================================================
## test_mines_ennemis.gd — Les gobelins et les trolls des mines, dans une vraie manche
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mines_ennemis.gd
## L'allure de chacun, les trois galeries qui arrivent ensemble, le troll qui casse la herse
## d'un coup, cherche le héros, et son annonce au-dessus de la foule, la ligne de l'archer, la
## charge du grand troll contre une colonne et contre le héros, la porte fermée devant laquelle
## il attend, la danse, les coups au journal.
## Code de sortie 1 si un test échoue. Une seule partie : ajouter « -- _la_herse ».

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Ennemi := preload("res://scripts/ennemi.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const FOULE := ["gobelin_des_mines", "gobelin_rapide", "gobelin_tetu", "gobelin_archer"]
const A_L_ABRI := "coffre"

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _heros: Personnage
var _place := Vector3.ZERO
var _oreille := Oreille.new()


## Aucune erreur de script n'est permise, même sans effet visible.
class Oreille extends Logger:
	var erreurs: Array[String] = []
	var partie: Array[String] = []

	func _log_message(message: String, _erreur: bool) -> void:
		if message.begins_with("[partie]"):
			partie.append(message.strip_edges())

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_editeur: bool, genre: int, _traces: Array[ScriptBacktrace]) -> void:
		if genre != ERROR_TYPE_WARNING:
			erreurs.append("%s:%d %s %s" % [fichier, ligne, code, raison])


func _init() -> void:
	await process_frame
	_joueur = root.get_node("Joueur")
	change_scene_to_file(Cartes.CARTES["mines"]["scene"])
	await process_frame
	await _tenir(30)
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_heros = _joueur.personnage
	while not _vagues._navigation.est_prete():
		await physics_frame
		OS.delay_msec(10)
	_joueur.ameliorations.charger_dictionnaire({"paliers_choisis": 12})  # aucune carte à choisir
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	OS.add_logger(_oreille)
	var choix := OS.get_cmdline_user_args()
	for partie: Callable in [_l_allure, _les_galeries, _la_herse, _le_troll_cherche, _l_annonce, _l_archer, _le_grand_troll,
			_il_attend_dehors, _sa_charge, _le_journal, _la_danse]:
		if choix.is_empty() or partie.get_method() in choix:
			await partie.call()
	OS.remove_logger(_oreille)
	_verifier(_oreille.erreurs.is_empty(), "aucune erreur dans le journal %s" % [_oreille.erreurs.slice(0, 3)])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


# Le héros reste à sa place, en vie, pendant [param images] images.
func _tenir(images: int) -> void:
	for i in images:
		await physics_frame
		if _corps != null and _place != Vector3.ZERO:
			_corps.global_position = _place
			_corps.velocity = Vector3.ZERO
			_heros.definir_pv(_heros.obtenir_pv_max())


# [param ennemis] d'une manche 9, posés à [param distance] m autour du héros, lui en [param place].
func _poser(ennemis: Dictionary, place: Vector3, distance: float) -> Array:
	_vagues._retirer_les_ennemis()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.vie = 1.0
	_heros.restaurer_tout()
	_place = place + Vector3.UP * 0.1
	Assaut.reglages()["vagues"]["9"] = [{"route": "nord", "apres_s": 0, "ennemis": ennemis}]
	_vagues.lancer(9)
	for i in 600:
		await _tenir(1)
		if _vagues._total > 0 and _vagues._vivants.size() == _vagues._total:
			break
	var foule: Array = _vagues.ennemis_vivants()
	for i in foule.size():
		foule[i].global_position = _place + Vector3(0.0, 0.0, -distance).rotated(Vector3.UP, i * TAU / foule.size())
		foule[i].velocity = Vector3.ZERO
		foule[i].reset_physics_interpolation()
	return foule


func _le_premier(foule: Array, id: String) -> Node3D:
	return foule.filter(func(e: Node3D) -> bool: return e.id_pnj == id)[0]


func _maille(ennemi: Node3D) -> MeshInstance3D:
	return ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false)[0]


# Sculptée avec lui, son arme est la part de son corps qui suit l'os « Arme ». Sa longueur, en mètres : 0 sans arme.
func _longueur_de_l_arme(ennemi: Node3D) -> float:
	var maille := _maille(ennemi)
	var tableaux := maille.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var liens: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
	var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
	var par := liens.size() / points.size()
	var arme: Array[Vector3] = []
	for i in liens.size():
		if poids[i] > 0.5 and maille.skin.get_bind_name(liens[i]) == "Arme":
			arme.append(points[i / par])
	if arme.is_empty():
		return 0.0
	var boite := AABB(arme[0], Vector3.ZERO)
	for point in arme:
		boite = boite.expand(point)
	return boite.size.length() * maille.global_basis.get_scale().y


func _arme_dans_le_corps(ennemi: Node3D) -> bool:
	return _longueur_de_l_arme(ennemi) > 0.4 and ennemi.find_children("*", "BoneAttachment3D", true, false).is_empty()


func _saute(ennemi: Variant) -> bool:
	return is_instance_valid(ennemi) and ennemi.danse() and ennemi.lecteur.is_playing() and ennemi.lecteur.current_animation.ends_with("Jump")


func _l_allure() -> void:
	print("\n-- L'allure --")
	var demande := {}
	for id: String in FOULE:
		demande[id] = 3
	var foule := await _poser(demande, Lieu.place(A_L_ABRI), 6.0)
	_verifier(foule.size() == 12, "douze gobelins de quatre sortes")
	_verifier(foule.all(func(e: Node3D) -> bool: return e.get_script() == Ennemi), "des ennemis ordinaires : la herse les arrête")
	_verifier(foule.all(func(e: Node) -> bool: return e._debout_leger), "immobiles, ils demandent moins de calculs")
	_verifier(foule.all(_arme_dans_le_corps), "chacun est armé, sans morceau accroché en plus (%s m)" % [
		FOULE.map(func(id: String) -> float: return snappedf(_longueur_de_l_arme(_le_premier(foule, id)), 0.01))])
	var corps := {}
	for ennemi: Node3D in foule:
		corps[_maille(ennemi).mesh] = true
	_verifier(corps.size() <= 6, "%d corps différents pour toute la foule" % corps.size())
	var presse: float = _le_premier(foule, "gobelin_rapide").marche.course
	var autre: float = _le_premier(foule, "gobelin_des_mines").marche.course
	_verifier(presse > autre * 1.5, "le gobelin pressé court à %.1f m/s, les autres à %.1f" % [presse, autre])
	_verifier(presse > _corps.vitesse and autre >= 7.0, "il rattrape le héros, qui court à %.1f" % _corps.vitesse)
	_verifier(foule.all(func(e: Node3D) -> bool: return is_equal_approx(e.marche.allure(), 3.5)), "vers la porte, ils marchent tous au même pas")
	_verifier(foule.all(func(e: Node3D) -> bool: return e.marche.tetu == (e.id_pnj == "gobelin_tetu")), "seul le têtu ignore le héros")
	var ici := foule.map(func(e: Node3D) -> Vector3: return e.global_position)
	for ennemi: Node3D in foule:
		while ennemi.est_vivant():
			ennemi.subir_degats(ennemi.pv_max)
	await _tenir(45)
	var loin := 0.0
	var haut := 0.0
	for i in foule.size():
		var ecart: Vector3 = foule[i].modele_racine.global_position - ici[i]
		loin = maxf(loin, Vector2(ecart.x, ecart.z).length())
		haut = maxf(haut, absf(ecart.y))
	_verifier(loin > 1.0 and haut < 0.2, "morts, ils s'envolent jusqu'à %.1f m et retombent au sol" % loin)


# Un paquet par galerie, à chaque départ : les trois se rejoignent devant la porte.
func _les_galeries() -> void:
	print("\n-- Les trois galeries --")
	var groupes := Assaut.composition(3, 7)
	var departs := {}
	for groupe: Dictionary in groupes:
		departs[groupe["apres_s"]] = departs.get(groupe["apres_s"], []) + [groupe["route"]]
	_verifier(groupes.all(func(g: Dictionary) -> bool: return g["recul_m"] == 0.0)
		and departs.values().all(func(routes: Array) -> bool: return routes.size() == 3), "à chaque départ, une troupe par galerie, à la même distance (%s)" % [departs.keys()])
	_vagues._retirer_les_ennemis()
	_joueur.assaut.nouvelle_partie()
	_place = Lieu.place(A_L_ABRI) + Vector3(4.0, 0.1, 8.0)
	_vagues.lancer(3)
	var arrives := {}  # galerie -> à quelle seconde sa première troupe est devant la porte
	for i in 3600:
		await _tenir(1)
		for rang in mini(3, _vagues._paquets.size()):
			var paquet: Dictionary = _vagues._paquets[rang]
			if not arrives.has(rang) and paquet["membres"].any(func(e: Node3D) -> bool: return e.global_position.length() < 12.0):
				arrives[rang] = i / 60.0
		if arrives.size() == 3:
			break
	var quand := arrives.values()
	_verifier(arrives.size() == 3 and quand.max() - quand.min() < 2.0, "devant la porte ensemble : %s s" % [quand.map(func(s: float) -> float: return snappedf(s, 0.1))])


func _la_herse() -> void:
	print("\n-- Le troll devant la herse --")
	var troll: Node3D = (await _poser({"troll": 1}, Lieu.place(A_L_ABRI), 6.0))[0]
	var porte := Lieu.place("porte")
	troll.global_position = porte + Vector3(0.0, 0.05, -14.0)
	troll.marche.reprendre_au_plus_pres()
	var herse: Node3D = _vagues.get_node("Herse")
	var coups := [0]
	var annonces := [0]
	herse.frappee.connect(func() -> void: coups[0] += 1)
	troll.coup_donne.connect(func() -> void: annonces[0] += 1)
	var annonce := false
	for i in 1200:
		await _tenir(1)
		annonce = annonce or troll.has_node("RideauDuTroll")
		if not herse.baissee():
			break
	_verifier(not herse.baissee() and coups[0] == 0 and annonces[0] == 1, "il la casse d'un seul coup (%d)" % annonces[0])
	_verifier(annonce, "le rideau rouge s'est levé avant")
	for i in 900:
		await _tenir(1)
		if Assaut.dans_la_cour(troll.global_position):
			break
	_verifier(Assaut.dans_la_cour(troll.global_position), "il passe la porte et entre dans le tombeau")


# Un gobelin, passé la porte, ne pense plus qu'au tombeau. Le troll, lui, veut le héros.
func _le_troll_cherche() -> void:
	print("\n-- Le troll cherche le héros --")
	var foule := await _poser({"troll": 1, "gobelin_des_mines": 1}, Lieu.place("salle"), 18.0)
	var troll := _le_premier(foule, "troll_des_mines")
	var gobelin := _le_premier(foule, "gobelin_des_mines")
	await _tenir(30)
	_verifier(troll.marche.en_poursuite() and troll.marche.course >= 7.0, "il le voit à 18 m et court à %.1f m/s" % troll.marche.course)
	_place = Lieu.place("tombeau") + Vector3(9.0, 0.1, -2.0)
	troll.marche.oublier()
	troll.global_position = Lieu.place("porte") + Vector3(0.0, 0.05, -10.0)
	troll.marche.reprendre_au_plus_pres()
	gobelin.global_position = Lieu.place("porte") + Vector3(1.0, 0.05, 6.0)
	gobelin.marche.oublier()
	gobelin.marche.reprendre_au_plus_pres()
	var pres := INF
	var ignore := true
	for i in 900:
		await _tenir(1)
		pres = minf(pres, troll.global_position.distance_to(_place))
		ignore = ignore and not (gobelin.marche.en_poursuite() and gobelin.global_position.distance_to(_place) > 4.0)
		if troll.has_node("RideauDuTroll") and pres < 4.0:
			break
	_verifier(not _vagues.get_node("Herse").baissee() and pres < 4.0, "derrière la porte, il la casse et entre le chercher (à %.1f m)" % pres)
	_verifier(ignore, "le gobelin, lui, va au tombeau")
	_place = Lieu.place(A_L_ABRI) + Vector3(8.0, 0.1, 14.0)
	troll.global_position = Lieu.place("porte") + Vector3(-6.0, 0.05, 6.0)
	await _tenir(420)
	_verifier(not troll.marche.en_poursuite(), "à plus de 30 m, il se rabat sur le tombeau")


func _l_annonce() -> void:
	print("\n-- Son coup, au milieu de la foule --")
	var foule := await _poser({"troll": 1, "gobelin_des_mines": 8}, Lieu.place("salle"), 2.4)
	var troll := _le_premier(foule, "troll_des_mines")
	for ennemi: Node3D in foule:
		ennemi.marche.frappe()
	for i in 900:
		await _tenir(1)
		if troll.has_node("RideauDuTroll"):
			break
	var fiche: Dictionary = Assaut.reglages()["speciaux"]["troll"]["coup"]
	var rideau: MeshInstance3D = troll.get_node_or_null("RideauDuTroll")
	_verifier(rideau != null and troll.has_node("SigneDuTroll"), "un rideau et un signe, pendant qu'il lève sa masse")
	if rideau == null:
		return
	var loin := 0.0
	for sommet: Vector3 in rideau.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		loin = maxf(loin, Vector2(sommet.x, sommet.z).length())
	_verifier(absf(loin - float(fiche["rayon_m"])) < 0.01, "exactement au bord de ce qui touche (%.1f m)" % loin)
	await _tenir(roundi(float(fiche["leve_s"]) * 60.0) - 5)
	var gobelin := _le_premier(foule, "gobelin_des_mines")
	_verifier(rideau.mesh.get_aabb().size.y * rideau.scale.y > gobelin.get_node("BarreVie").position.y + 0.5, "plus haut que les gobelins et leur barre de vie")
	var vie := _heros.obtenir_pv_max()
	_heros.definir_pv(vie)
	for i in 15:
		await physics_frame
	_verifier(_heros.obtenir_pv() < vie * 0.25, "resté dedans, le héros perd %d %% de sa vie" % roundi(100.0 * (vie - _heros.obtenir_pv()) / vie))
	await _tenir(30)
	_verifier(not troll.has_node("RideauDuTroll") and not troll.has_node("SigneDuTroll"), "puis tout s'efface")


func _l_archer() -> void:
	print("\n-- L'archer --")
	var archer: Node3D = (await _poser({"gobelin_archer": 1}, Lieu.place("salle"), 9.0))[0]
	archer.marche.frappe()
	var ligne := false
	var fleche := false
	for i in 900:
		await _tenir(1)
		ligne = ligne or not get_nodes_in_group("lignes_de_tir").is_empty()
		fleche = fleche or not get_nodes_in_group("projectiles_ennemis").is_empty()
		if fleche:
			break
	_verifier(ligne, "une ligne jaune au sol annonce son tir")
	_verifier(fleche, "et la flèche part")


func _le_grand_troll() -> void:
	print("\n-- Le grand troll --")
	var salle := Lieu.place("salle")
	var troll: Node3D = (await _poser({"grand_troll": 1}, salle + Vector3(8.0, 0.0, 1.0), 6.0))[0]
	_verifier(troll.equipage.size() == 2 and troll.equipage.all(func(a: Node3D) -> bool: return a.id_pnj == "gobelin_archer"), "deux archers sur ses épaules")
	_verifier(troll.pv_max > 600, "%d points de vie" % troll.pv_max)
	troll.global_position = salle + Vector3(-6.0, 0.05, 1.0)  # le héros entre lui et une colonne
	troll.marche.frappe()
	var fins := []
	troll.charge_finie.connect(func(resultat: String, _contre: Node) -> void: fins.append(resultat))
	_verifier(["charge", "sonne"].all(func(geste: String) -> bool: return troll.lecteur.has_animation(troll.bibliotheque_animations + "/" + geste)),
		"il a sa course et son vertige à lui")
	var annonce := false
	for i in 3000:
		await _tenir(1)
		if not troll._navigation.est_prete():
			OS.delay_msec(10)
		if troll.charge == troll.Charge.ANNONCE and troll.has_node("RideauDuTroll"):
			annonce = true
			_place = salle + Vector3(8.0, 0.1, -9.0)  # il s'écarte
		if not fins.is_empty():
			break
	_verifier(annonce, "sa charge s'annonce par un rideau tout le long du couloir")
	_verifier(fins == ["mur"], "il s'écrase contre la colonne et reste sonné %s" % [fins])
	await _tenir(120)
	_verifier(troll.charge == troll.Charge.SONNE, "sonné encore deux secondes après")
	var avant: int = _vagues.restants()
	while troll.est_vivant():  # un seul coup n'enlève jamais tout (« os_ensorceles »)
		troll.subir_degats(troll.pv_max)
	await _tenir(90)
	_verifier(_vagues.restants() == avant + 1 and _vagues.ennemis_vivants().all(func(e: Node3D) -> bool: return e.id_pnj == "gobelin_archer"),
		"lui mort, ses deux archers se battent à pied, comptés dans la manche")


# Trop gros pour la porte : le héros caché dans le tombeau, il ne vient pas l'y chercher.
func _il_attend_dehors() -> void:
	print("\n-- Le grand troll devant la porte fermée --")
	var troll: Node3D = (await _poser({"grand_troll": 1}, Lieu.place(A_L_ABRI) + Vector3(4.0, 0.0, 8.0), 6.0))[0]
	var herse: Node3D = _vagues.get_node("Herse")
	var seuil: Array = Assaut.reglages()["porte"][0]
	troll.global_position = Lieu.place("porte") + Vector3(0.0, 0.05, -40.0)
	troll.marche.reprendre_au_plus_pres()
	var coups := [0]
	troll.coup_donne.connect(func() -> void: coups[0] += 1)
	var entre := false
	for i in 1800:
		await _tenir(1)
		entre = entre or not herse.dehors(troll.global_position)
	var loin := Vector2(troll.global_position.x - seuil[0], troll.global_position.z - seuil[1]).length()
	_verifier(herse.baissee() and not entre and coups[0] == 0, "en 30 s, il n'entre pas et ne touche pas le héros")
	var arret := float(Assaut.reglages()["chasseurs"]["arret_m"])
	_verifier(absf(loin - arret) <= troll.marche.LARGE_M + 0.5 and troll.marche.arrive(), "il attend dehors, à %.1f m du seuil et %.1f m de la porte" % [loin, herse.distance(troll.global_position)])
	_place = Lieu.place("salle") + Vector3(6.0, 0.1, 0.0)
	await _tenir(30)
	_verifier(troll.marche.en_poursuite(), "le héros ressort : il le reprend en chasse")


# Armure ou pas, sa charge prend la même part de la vie.
func _sa_charge() -> void:
	print("\n-- Sa charge, sur le héros --")
	var salle := Lieu.place("salle")
	var parts := []
	var coups := []
	var stats := _corps.get_node("StatsVitales")
	var noter := func(perdu: int) -> void: coups.append(float(perdu) / _heros.obtenir_pv_max())
	for habit: String in ["rien", "guerrier"]:
		current_scene.get_node("CommandesStyles").style(PackedStringArray([habit, "legendaire"]))
		var troll: Node3D = (await _poser({"grand_troll": 1}, salle, 14.0))[0]
		troll.equipage.map(func(a: Node3D) -> void: a.peut_frapper = func(_a: Node3D) -> bool: return false)
		troll.marche.frappe()
		var fins := []
		troll.charge_finie.connect(func(resultat: String, _contre: Node) -> void: fins.append(resultat))
		coups.clear()
		stats.blesse.connect(noter)
		var vite := 0.0
		for i in 1800:
			await _tenir(1)
			if troll.charge == troll.Charge.COURSE:
				vite = maxf(vite, Vector2(troll.velocity.x, troll.velocity.z).length())
			if not fins.is_empty():
				break
		stats.blesse.disconnect(noter)
		parts.append(snappedf(coups.max() if not coups.is_empty() else 0.0, 0.01))
		if habit == "rien":
			_verifier(absf(vite - 15.3) < 0.5, "il charge à %.1f m/s" % vite)
	_verifier(parts == [0.6, 0.6], "elle prend 60 %% de la vie, sans armure puis en armure : %s" % [parts])


# Pour régler la mine avec de vrais chiffres.
func _le_journal() -> void:
	print("\n-- Le journal --")
	var foule := await _poser({"gobelin_des_mines": 4}, Lieu.place("salle"), 2.0)
	for ennemi: Node3D in foule:
		ennemi.marche.frappe()
	var recus := []
	var noter := func(perdu: int) -> void: recus.append(perdu)
	_corps.get_node("StatsVitales").blesse.connect(noter)
	_oreille.partie.clear()
	await _tenir(300)
	_corps.get_node("StatsVitales").blesse.disconnect(noter)
	var lignes := _oreille.partie.filter(func(l: String) -> bool: return " coup reçu : " in l)
	print("  ", lignes.slice(0, 2))
	var forme := RegEx.create_from_string("^\\[partie\\] \\d\\d:\\d\\d:\\d\\d coup reçu : Gobelin des mines, (\\d+), vie \\d+ sur %d, manche 9$" % _heros.obtenir_pv_max())
	_verifier(recus.size() > 1 and lignes.map(func(l: String) -> int:
		var lu := forme.search(l)
		return int(lu.get_string(1)) if lu != null else -1) == recus, "une ligne par coup reçu : qui, combien (%d)" % recus.size())
	_oreille.partie.clear()
	_vagues.get_node("Herse").casser()
	await _tenir(2)
	lignes = _oreille.partie.filter(func(l: String) -> bool: return " porte : " in l)
	_verifier(lignes.size() == 1 and RegEx.create_from_string("porte : elle cède après \\d+ s, manche 9$").search(lignes[0]) != null, "et l'instant où la porte cède %s" % [lignes])
	var journal: Node = _vagues.get_node("JournalDesCoups")
	var debut := Time.get_ticks_usec()
	for i in 200:
		journal._sur_blesse(1)
	var cout := (Time.get_ticks_usec() - debut) / 200.0
	_verifier(cout < 1000.0, "une ligne coûte %.0f millionièmes de seconde" % cout)


func _la_danse() -> void:
	print("\n-- Le héros tombe --")
	var foule := await _poser({"gobelin_des_mines": 6}, Lieu.place("salle"), 5.0)
	_place = Vector3.ZERO
	_heros.definir_pv(0)
	for i in 20:
		await physics_frame
	var dansent := foule.filter(_saute)
	_verifier(dansent.size() == 6, "%d gobelins sautent de joie autour de lui" % dansent.size())
