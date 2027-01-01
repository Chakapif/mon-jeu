extends SceneTree
## =============================================================================
## test_dix_vagues_en_jeu.gd — Quête 10 : les dix vagues viennent vraiment, jusqu'à la dernière
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dix_vagues_en_jeu.gd
## Sur la vraie carte d'essai, les pauses entre deux vagues raccourcies. Chaque vague est abattue
## dès qu'elle est là. Avant : la paille, la statue. Après la sixième, un étal brûle et se rebâtit ; après la quatrième, la carte est rouverte, comme un jeu fermé puis relancé :
## les vagues reprennent où elles en étaient. Aucune étape ne passe par un repère de secours. À la
## dixième, l'histoire dit si Thibault revient. Code 1 si échec.
## Essai ciblé, pas un pilote : il ne prouve pas que la quête se joue comme un joueur. La quête 10
## est préparée d'un coup (preparer), l'étape « mur » passée, les ennemis abattus par le code, les
## pauses raccourcies : jouées pour de vrai, dix vagues dureraient une demi-heure. Il s'arrête à
## l'étape « noms ».

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const QUETE := "10_les_dix_vagues"

var _echecs := 0
var _abattus := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _tenues() -> int:
	return _lignes.filter(func(l: String) -> bool: return l.contains("passage : vague ") and l.contains(" tenue") and not l.contains("comptée après")).size()


func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _secondes(3.0)
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	heros.get_node("CombatJoueur").intouchable = true
	heros.global_position = Vector3(81.0, 0.5, 9.0)  # dans la cour, au repère de l'étape


# Abat ceux de la vague, et eux seuls, jusqu'à [param voulues] vagues tenues.
func _tenir(voulues: int) -> void:
	for i in 900:
		if _tenues() >= voulues:
			return
		var vagues := get_first_node_in_group("vagues")
		if vagues != null and vagues.en_cours():
			for e: Variant in vagues.ennemis_vivants():
				if is_instance_valid(e) and e.est_vivant():
					e.subir_degats(10000000)
					_abattus += int(not e.est_vivant())
		await _secondes(0.5)


# La paille sous un vrai coup, puis les pas du héros jusqu'à la statue du cavalier.
func _avant_l_armee(d) -> void:
	_verifier(str(d.etape_en_cours().get("id", "")) == "paille", "Roland veut voir le bras du héros")
	var paille: Node = current_scene.find_child("MannequinGauche", true, false)
	_verifier(paille != null, "ses mannequins sont là")
	if paille != null:
		paille.subir_degats(12)
	_verifier(str(d.etape_en_cours().get("id", "")) == "cavalier", "un coup sur la paille, et c'est la statue")
	var statue: Node3D = current_scene.get_node("Essais/StatueCavalier")
	_poser(statue.global_position + Vector3(0.0, 0.0, 4.5))
	await _secondes(1.5)


# Après la sixième, un étal brûle ; dix-huit bûches et un vrai clic le rebâtissent avant la vague suivante.
func _l_etal(d) -> void:
	await _secondes(1.0)
	_verifier(str(d.etape_en_cours().get("id", "")) == "etal", "la sixième tenue : un étal (« %s »)" % d.etape_en_cours().get("id", ""))
	var brules: Array = get_first_node_in_group("etals_pilles").etals.values().filter(func(e: Node) -> bool: return e.est_pille())
	_verifier(brules.size() >= 1, "il brûle : %s" % [brules.map(func(e: Node) -> String: return e.fiche["nom"])])
	if brules.is_empty():
		return
	var arbres := current_scene.find_children("Tree*", "StaticBody3D", true, false).filter(func(a: StaticBody3D) -> bool: return a.collision_layer != 0)
	var loins: Array = arbres.map(func(a: Node3D) -> float: return a.global_position.distance_to(brules[0].global_position))
	loins.sort()
	print("   les arbres les plus proches de l'étal, en mètres : %s" % [loins.slice(0, 4).map(func(m: float) -> int: return roundi(m))])
	root.get_node("Joueur").inventaire.ajouter("buche", 18)
	var place: Node = brules[0].find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("raison_du_refus"))[0]
	_poser(Vector3(brules[0].fiche["devant"][0], 0.0, brules[0].fiche["devant"][1]))
	# Une minute de feu, à l'heure du monde : sous un outil, l'horloge ne bouge pas toute seule.
	get_first_node_in_group("horloge_du_monde").memoire["temps_s"] += 61.0
	for i in 60:
		await _secondes(0.5)
		if int(place.quoi["combien"].call()) > 0 and place.clic_droit():
			break
	for i in 60:
		await _secondes(0.5)
		if not brules[0].est_pille():
			break
	_verifier(not brules[0].est_pille() and root.get_node("Joueur").histoire.valeur("choix:etal") == "rebati" and str(d.etape_en_cours().get("id", "")) == "dernieres",
		"rebâti avec dix-huit bûches, avant la septième (%s, « %s »)" % [root.get_node("Joueur").histoire.valeur("choix:etal"), d.etape_en_cours().get("id", "")])


func _poser(ou: Vector3) -> void:
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	heros.velocity = Vector3.ZERO
	heros.global_position = ou + Vector3.UP * 0.3
	heros.reset_physics_interpolation()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var reglages: Dictionary = Recit.quete(QUETE)["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == "armee")[0]["reglages"]
	_verifier(float(reglages["pause_s"]) == 15.0 and float(reglages["pauses_longues"]["6"]) == 45.0, "15 s entre deux vagues, 45 après la sixième (%.0f, %.0f)" % [reglages["pause_s"], reglages["pauses_longues"]["6"]])
	reglages["pause_s"] = 1.0
	reglages["premiere_pause_s"] = 1.0
	root.get_node("Joueur").personnage.immortel = true
	await _ouvrir_la_carte()
	var d = root.get_node("Histoire").deroulement
	_verifier(root.get_node("Sons").evenements.has(reglages["cor"]), "le cor est un son du jeu")
	d.preparer(10)
	d.finir_etape("mur")
	await _avant_l_armee(d)
	_verifier(str(d.etape_en_cours().get("id", "")) == "armee", "l'étape de l'armée")
	await _tenir(1)
	reglages["pause_s"] = 8.0  # la pause d'après la deuxième, assez longue pour être lue
	await _tenir(2)
	await _secondes(1.0)
	var dit := str(d.etape_en_cours().get("journal", ""))
	_verifier(dit == "Ils reviennent. Soigne-toi, tiens-toi prêt.", "entre deux vagues, l'objectif : « %s »" % dit)
	var cors := func() -> int: return _lignes.filter(func(l: String) -> bool: return l.contains("un cor : la vague 3 sur 10 vient dans 5 s")).size()
	_verifier(cors.call() == 0, "pas encore de cor")
	await _secondes(3.0)
	_verifier(cors.call() == 1, "un cor, cinq secondes avant, une fois")
	for i in 20:
		await _secondes(0.5)
		if get_first_node_in_group("vagues").en_cours():
			break
	_verifier(str(d.etape_en_cours().get("journal", "")) == "Tiens le château.", "la vague là, l'objectif redevient le sien : « %s »" % d.etape_en_cours().get("journal", ""))
	reglages["pause_s"] = 1.0
	await _tenir(4)
	_verifier(_tenues() == 4, "quatre vagues tenues (%d), étape « %s »" % [_tenues(), d.etape_en_cours().get("id", "")])
	print("   la carte est rouverte")
	await _ouvrir_la_carte()
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("les dix vagues reprennent : 4 déjà tenues")), "rouverte, les vagues reprennent après la quatrième")
	_verifier(str(d.etape_en_cours().get("id", "")) == "mercenaires", "la quatrième est venue, et le choix reste à faire (« %s »)" % d.etape_en_cours().get("id", ""))
	d.replique("pnj_maitre_d_armes")
	await _secondes(0.5)
	_verifier(root.get_node("Joueur").histoire.valeur("choix:mercenaires") == "sans" and d.compte_de_l_etape() == 1,
		"dit non à Roland : la quatrième compte, rouverte au milieu ou non (« %s », %d)" % [d.etape_en_cours().get("id", ""), d.compte_de_l_etape()])
	await _tenir(6)
	await _l_etal(d)
	await _tenir(10)
	_verifier(_tenues() == 10, "dix vagues tenues (%d), %d ennemis abattus" % [_tenues(), _abattus])
	await _secondes(2.0)
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("passage : Thibault ")), "l'histoire dit si Thibault revient")
	_verifier(str(d.etape_en_cours().get("id", "")) == "portions", "puis Gaspard partage ce qui reste (« %s »)" % d.etape_en_cours().get("id", ""))
	_verifier(not _lignes.any(func(l: String) -> bool: return l.contains("de secours")), "aucun repère de secours")
	for l: String in _lignes:
		if l.contains("[histoire]") and (l.contains("vague ") or l.contains("Thibault") or l.contains("étape ") or l.contains("mercenaires")):
			print("   journal : ", l.left(170))
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
