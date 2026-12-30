extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_offrandes.gd — Un gardien battu laisse trois objets, un par classe : on en prend un
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_offrandes.gd
## La vraie carte et le vrai fichier de partie : elle est quittée, le Joueur remis à neuf,
## puis rouverte. Le gardien est abattu d'un coup, là où on le pose.

const Epreuves := preload("res://scripts/epreuves.gd")
const Offrandes := preload("res://scripts/offrandes.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Butin := preload("res://scripts/butin.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_offrandes.json"
const TIRAGES := 10000

var _auto: Node
var _epreuves: Node
var _offrandes: Node


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_offrandes_manches.cfg"
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_les_couleurs()
	_les_trois_objets()
	_une_partie_abimee()
	_auto.chemin = CHEMIN
	_auto.demarrer()
	await _ouvrir()
	await _l_ogre_les_laisse()
	await _la_vague_part_sans_eux()
	await _quitte_juste_apres()
	await _le_sac_plein()
	await _un_seul_pris()
	await _une_place_vide()
	await _un_corps_a_fouiller()
	await _au_bord_de_l_eau()
	await _une_partie_neuve()
	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_offrandes"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir() -> void:
	await _ouvrir_la_carte()
	_epreuves = _vagues.get_node("Epreuves")
	_offrandes = current_scene.get_node("Offrandes")


# Fermer le jeu, puis le relancer.
func _quitter_et_revenir() -> void:
	_auto.conclure()
	await _a_l_accueil()
	await _ouvrir()


# La partie relue, la carte pas encore ouverte.
func _a_l_accueil() -> void:
	paused = false
	change_scene_to_file(Cartes.ACCUEIL)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL:
			break
	_auto.fermer_carte()
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_auto.chemin = CHEMIN
	_auto.demarrer()


# Le coin [param rang] ouvert, son gardien abattu à [param ou], le héros à deux pas.
func _abattre(rang: int, ou := Vector3.INF) -> void:
	Commandes.executer("/epreuve %d" % rang)
	await _secondes(0.2)
	var gardien: CharacterBody3D = _epreuves.gardien()
	if ou != Vector3.INF:
		gardien.global_position = ou
		gardien.reset_physics_interpolation()
	_poser(gardien.global_position + Vector3(0.0, 0.5, 1.5))
	gardien.subir_degats(gardien.personnage.obtenir_pv())


func _fiches_du_coin() -> Array:
	return _offrandes.posees().filter(func(fiche: Dictionary) -> bool: return fiche["cle"] == Epreuves.OFFRANDE)


func _vues_du_coin() -> Array:
	return _offrandes.get_children().filter(func(n: Node) -> bool:
		return n.has_meta("fiche") and n.get_meta("fiche")["cle"] == Epreuves.OFFRANDE and not n.is_queued_for_deletion())


func _cles(fiche: Dictionary) -> Array:
	return fiche["choix"].map(func(choix: Dictionary) -> String: return choix["objets"][0])


func _raretes(cles: Array) -> Array:
	var vues := {}
	for cle: String in cles:
		vues[Butin.objet_possede(cle)["rarete"]] = true
	return vues.keys()


func _touche_f() -> void:
	for appui in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F
		touche.keycode = KEY_F
		touche.pressed = appui
		root.push_input(touche)
	await _secondes(0.2)


func _message() -> String:
	return " | ".join(current_scene.get_node("ButinJoueur")._messages.get_children().map(func(l: Label) -> String: return l.text))


func _cranes() -> Array:
	return current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue").reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "epreuve")


# Le crâne doré est là, sur les trois objets, et le suivi dit d'en prendre un.
func _se_rappellent() -> bool:
	var cranes := _cranes()
	return cranes.size() == 1 and cranes[0].get("nom") == "Trois objets à prendre" and cranes[0]["monde"].distance_to(_a_plat(_fiches_du_coin()[0]["centre"])) < 4.0 \
		and "Ogre des cimes est vaincu : prends un objet" in _suivi()


func _a_plat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


# Plus rien à fouiller. Rend les corps des siens.
func _vider_les_corps() -> Array:
	var corps := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return str(e.get_meta("origine", "")).begins_with("coin") and e.repoussable() and not e.est_vivant())
	for mort in corps:
		mort.butin = {}
	return corps


# Un des siens, mort et plein, aux pieds du héros. Les autres corps sont vides.
func _un_corps(butin: Dictionary) -> Node3D:
	var corps := _vider_les_corps()
	corps[0].butin = butin
	corps[0].global_position = _corps.global_position + Vector3(1.0, 0.0, 0.0)
	return corps[0]


func _porte(emplacement: String) -> String:
	return _joueur.personnage.equipement.obtenir(emplacement)


# --- Sans la carte ------------------------------------------------------------------

func _les_couleurs() -> void:
	print("\n-- La couleur --")
	var tirees := {}
	for graine in range(1, TIRAGES + 1):
		var couleur := Epreuves.couleur(graine, 1)
		tirees[couleur] = tirees.get(couleur, 0) + 1
	var part := func(nom: String) -> float: return tirees.get(nom, 0) * 100.0 / TIRAGES
	_verifier(absf(part.call("epique") - 60.0) < 2.0 and absf(part.call("peu_commun") + part.call("rare") - 35.0) < 2.0
		and absf(part.call("peu_commun") - part.call("rare")) < 2.0 and absf(part.call("legendaire") - 5.0) < 1.0 and not tirees.has("commun"),
		"60 violets, 35 verts ou bleus à égalité, 5 oranges, jamais blanc %s" % [tirees])
	_verifier(Epreuves.couleur(7, 1) == Epreuves.couleur(7, 1), "même partie, même coin : même couleur")
	var differents := range(1, 101).filter(func(graine: int) -> bool: return Epreuves.couleur(graine, 1) != Epreuves.couleur(graine, 2)).size()
	_verifier(differents > 30, "chaque coin a son tirage (%d parties sur 100 où le deuxième diffère)" % differents)
	_verifier(Epreuves.reglages()["couleurs"].size() == 4, "les réglages n'ont pas bougé")


func _les_trois_objets() -> void:
	print("\n-- Les trois objets --")
	var voulus := [["epee", "arc", "baton"], ["cuirasse", "cape_elfe", "robe_magicien"], ["casque", "couronne_elfe", "chapeau_magicien"], ["ecu", "anneau_elfique", "livre_magicien"]]
	for rang in range(1, 5):
		var cles: Array = Epreuves.objets(rang, "epique")
		_verifier(cles.map(Styles.sans_rarete) == voulus[rang - 1] and _raretes(cles) == ["epique"]
			and cles.all(func(cle: String) -> bool: return not Catalogue.obtenir_objet(cle).is_empty()), "coin %d : un par classe, tous violets %s" % [rang, cles])


func _une_partie_abimee() -> void:
	print("\n-- Dans la partie écrite --")
	var bonne := {"rang": 1, "cles": Array(Epreuves.objets(1, "rare")), "x": 170.5, "z": -160.25}
	var assaut := Assaut.new()
	assaut.offrandes = [bonne.duplicate(true)]
	var relu := Assaut.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(assaut.vers_dictionnaire())))
	_verifier(relu.offrandes == [bonne] and relu.offrandes[0]["rang"] is int, "relue : la même")
	var abimees: Array = [null, 3, [], {}]
	for faute: Dictionary in [{"rang": 9}, {"rang": "un"}, {"cles": "epee"}, {"cles": []}, {"cles": ["epee", "arc"]}, {"cles": ["epee", "arc", "rien_de_tel"]}, {"cles": ["epee", 3, "arc"]}, {"x": null}, {"z": INF}]:
		abimees.append(bonne.merged(faute, true))
	relu.charger_dictionnaire({"offrandes": abimees + [bonne]})
	_verifier(relu.offrandes == [bonne], "les lignes abîmées partent, la bonne reste (%d mauvaises)" % abimees.size())
	relu.charger_dictionnaire({"offrandes": "rien"})
	_verifier(relu.offrandes.is_empty(), "et une liste illisible ne casse rien")


# --- Sur la carte -------------------------------------------------------------------

func _l_ogre_les_laisse() -> void:
	print("\n-- L'Ogre tombe --")
	await _abattre(1)
	var corps: Vector3 = _epreuves.centre(1)
	_verifier(_fiches_du_coin().size() == 1 and _joueur.assaut.offrandes.size() == 1, "il laisse trois objets")
	var ligne: Dictionary = _joueur.assaut.offrandes[0]
	var fiche: Dictionary = _fiches_du_coin()[0]
	var couleur := Epreuves.couleur(_joueur.assaut.graine_de_la_partie(), 1)
	_verifier(_cles(fiche) == ligne["cles"] and _cles(fiche) == Array(Epreuves.objets(1, couleur)), "de la couleur tirée au début de la partie (%s) %s" % [couleur, _cles(fiche)])
	_verifier(fiche["choix"].map(func(choix: Dictionary) -> String: return choix["nom"]) == ["Chevalier", "Elfe", "Magicien"], "chacun dit pour quelle classe il est")
	_verifier(_vues_du_coin().all(func(v: Node3D) -> bool: return v.get_node("SigneButin/Invite").text.begins_with("F : choisir\n")), "« F : choisir » : on n'en prend qu'un")
	_verifier(Bulle.distance_a_plat(fiche["centre"], corps) < 3.0, "là où il est tombé")
	_poser(_vues_du_coin()[0].global_position + Vector3.UP * 0.2)
	await _touche_f()
	_verifier(_fiches_du_coin().size() == 1, "F pendant qu'ils tombent du corps : rien n'est pris par erreur")
	await _secondes(2.0)
	_verifier(_vues_du_coin().size() == 3 and _vues_du_coin().all(func(v: Node3D) -> bool: return v.pret), "puis on peut en prendre un")
	_verifier(_se_rappellent(), "un crâne doré sur la minimap, et le suivi le dit : %s" % _suivi())


func _la_vague_part_sans_eux() -> void:
	print("\n-- La vague suivante part --")
	_joueur.assaut.prochaine = 2
	_vagues.partir_seule()
	await _secondes(0.5)
	_verifier(_vagues.en_cours() and not _epreuves.ouverte() and _fiches_du_coin().size() == 1, "l'épreuve est finie, les trois objets sont toujours là")
	_verifier(_se_rappellent() and "Vague 2" in _suivi(), "le crâne et la ligne aussi, à côté de la vague : %s" % _suivi())
	_verifier(_epreuves._balise == null and _epreuves._a_montrer().is_empty(), "sans colonne ni flèche")
	_vagues.arreter()
	await _secondes(0.2)


# Review Focus 1.
func _quitte_juste_apres() -> void:
	print("\n-- Quitter juste après sa mort --")
	var avant: Dictionary = _fiches_du_coin()[0]
	var places := _vues_du_coin().map(func(v: Node3D) -> Vector3: return v.global_position)
	await _quitter_et_revenir()
	_verifier(_fiches_du_coin().size() == 1 and _fiches_du_coin()[0]["choix"] == avant["choix"], "les trois objets attendent, les mêmes")
	var apres := _vues_du_coin().map(func(v: Node3D) -> Vector3: return v.global_position)
	_verifier(range(3).all(func(i: int) -> bool: return apres[i].distance_to(places[i]) < 0.5), "au même endroit")
	_verifier(_se_rappellent(), "le crâne et la ligne reviennent avec eux")
	_verifier(_epreuves.gardien() == null and _vues_du_coin().all(func(v: Node3D) -> bool: return v.pret), "l'Ogre, lui, ne revient pas")


func _le_sac_plein() -> void:
	print("\n-- Le sac plein --")
	while _joueur.inventaire.peut_recevoir("dague"):
		_joueur.inventaire.ajouter("dague")
	var avant: Array = _fiches_du_coin()[0]["choix"]
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire()
	_poser(_vues_du_coin()[1].global_position + Vector3.UP * 0.2)
	await _secondes(0.2)
	await _touche_f()
	_verifier(_fiches_du_coin().size() == 1 and _fiches_du_coin()[0]["choix"] == avant and _vues_du_coin().size() == 3
		and _joueur.inventaire.vers_dictionnaire() == sac and _joueur.assaut.offrandes.size() == 1, "sac plein : rien n'est perdu, les trois restent")
	_verifier("Sac plein" in _message() and not "Trop loin" in _message(), "et il le sait : %s" % _message())


func _un_seul_pris() -> void:
	print("\n-- Un seul --")
	_joueur.inventaire.vider()
	var cle: String = _joueur.assaut.offrandes[0]["cles"][1]
	await _touche_f()
	_verifier(_joueur.inventaire.possede(cle) and _joueur.inventaire.places_prises() == 1 and _porte("arme") != cle, "sa main est prise : l'objet va dans le sac")
	_verifier(_joueur.assaut.offrandes.is_empty() and _fiches_du_coin().is_empty() and _vues_du_coin().is_empty(), "un objet pris : les deux autres s'en vont")
	_verifier(_cranes().is_empty() and not "prends un objet" in _suivi(), "plus de crâne, plus de ligne")
	_verifier("Trouvé" in _message(), "le message : %s" % _message())
	await _touche_f()
	_verifier(_joueur.inventaire.places_prises() == 1, "F encore : plus rien à prendre")
	await _quitter_et_revenir()
	_verifier(_fiches_du_coin().is_empty() and _joueur.inventaire.compter(cle) == 1, "partie rouverte : ils ne reviennent pas")


func _une_place_vide() -> void:
	print("\n-- Une place vide --")
	await _abattre(3)
	await _secondes(2.0)
	_vider_les_corps()
	while _joueur.inventaire.peut_recevoir("dague"):
		_joueur.inventaire.ajouter("dague")
	var cle: String = _joueur.assaut.offrandes[0]["cles"][0]
	_poser(_vues_du_coin()[0].global_position + Vector3.UP * 0.2)
	await _secondes(0.2)
	await _touche_f()
	_verifier(_porte("casque") == cle and not _joueur.inventaire.possede(cle) and _joueur.assaut.offrandes.is_empty(), "rien sur la tête : %s y va tout de suite, même le sac plein" % cle)
	_joueur.inventaire.vider()


func _un_corps_a_fouiller() -> void:
	print("\n-- Un corps à fouiller tout près --")
	await _abattre(1)
	await _secondes(2.0)
	_poser(_vues_du_coin()[1].global_position + Vector3.UP * 0.2)
	await _secondes(0.2)
	var corps := _un_corps({"id": "piece", "rarete": "commun", "quantite": 10})
	var pieces: int = _joueur.inventaire.pieces
	await _touche_f()
	_verifier(corps.butin.is_empty() and _joueur.inventaire.pieces > pieces and _fiches_du_coin().size() == 1 and _vues_du_coin().size() == 3, "F fouille le corps, les trois objets restent")
	var cle: String = _joueur.assaut.offrandes[0]["cles"][1]
	await _touche_f()
	_verifier(_joueur.inventaire.possede(cle) and _fiches_du_coin().is_empty(), "F encore : il prend l'objet")
	_joueur.desequiper("casque")
	await _abattre(3)
	await _secondes(2.0)
	while _joueur.inventaire.peut_recevoir("dague"):
		_joueur.inventaire.ajouter("dague")
	cle = _joueur.assaut.offrandes[0]["cles"][1]
	_poser(_vues_du_coin()[1].global_position + Vector3.UP * 0.2)
	await _secondes(0.2)
	corps = _un_corps({"id": "arc", "rarete": "commun", "quantite": 1})
	await _touche_f()
	_verifier(not corps.butin.is_empty() and "Sac plein" in _message() and _vues_du_coin().size() == 3, "sac plein : F essaie le corps, les trois objets restent")
	await _touche_f()
	_verifier(_porte("casque") == cle and _fiches_du_coin().is_empty(), "F encore : le corps ne bloque pas l'objet, %s va sur la tête" % cle)
	_joueur.inventaire.vider()


# Le premier endroit au sec qui touche l'eau, en partant du lac.
func _une_rive() -> Vector3:
	for x in range(20, 140, 3):
		for z in range(-120, -30, 3):
			var ici: Vector3 = _vagues._au_sol(Vector3(x, 0.0, z))
			var nord: Vector3 = _vagues._au_sol(Vector3(x, 0.0, z - 3.0))
			if ici.y > -0.3 and ici.y < 1.0 and nord.y < -0.8:
				return ici
	return Vector3.INF


func _au_bord_de_l_eau() -> void:
	print("\n-- Tombé au bord de l'eau --")
	var rive := _une_rive()
	_verifier(rive != Vector3.INF, "témoin : une rive, l'eau au nord %s" % rive)
	await _abattre(1, rive)
	await _secondes(2.0)
	var fiche: Dictionary = _fiches_du_coin()[0]
	var vues := _vues_du_coin()
	_verifier(vues.all(func(v: Node3D) -> bool: return v.global_position.y > -0.45), "aucun dans l'eau %s" % [vues.map(func(v: Node3D) -> float: return snappedf(v.global_position.y, 0.01))])
	var loin := vues.map(func(v: Node3D) -> float:
		var chemin: PackedVector3Array = _vagues._navigation.chemin(rive, v.global_position)
		return INF if chemin.is_empty() else Bulle.distance_a_plat(chemin[-1], v.global_position))
	_verifier(loin.max() < 1.0, "on marche jusqu'à chacun %s" % [loin.map(func(m: float) -> float: return snappedf(m, 0.1))])
	_verifier(vues.all(func(v: Node3D) -> bool: return absf(v.global_position.y - _vagues._au_sol(v.global_position).y) < 0.1), "posés sur le sol")
	_verifier(Bulle.distance_a_plat(fiche["centre"], rive) < 12.0, "à %.1f m de lui" % Bulle.distance_a_plat(fiche["centre"], rive))


func _une_partie_neuve() -> void:
	print("\n-- Une partie neuve --")
	_joueur.assaut.nouvelle_partie()
	await _secondes(0.2)
	_verifier(_joueur.assaut.offrandes.is_empty() and _fiches_du_coin().is_empty() and _vues_du_coin().is_empty(), "les objets du coin s'en vont aussi")
