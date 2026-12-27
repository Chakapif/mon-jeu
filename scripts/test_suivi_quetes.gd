extends SceneTree
## =============================================================================
## test_suivi_quetes.gd — Le suivi des objectifs, à gauche de l'écran
## =============================================================================
##   godot --headless --path . -s res://scripts/test_suivi_quetes.gd
## Vraie quête sur la carte d'essai, puis une source d'essai pour en montrer
## plusieurs : textes, éclat, couleurs, souris, et rien de recouvert.

const Cartes := preload("res://scripts/cartes.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const SuiviQuetes := preload("res://scripts/suivi_quetes.gd")
const QUETE := "quete_squelettes"
const TAILLES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 960)]

var _echecs := 0
var _scene: Node
var _suivi: CanvasLayer
var _quetes: GestionnaireQuetes


## Une source comme le seront les primes.
class Primes extends RefCounted:
	signal change
	var liste: Array = []

	func suivis() -> Array:
		return liste

	func montrer(nouvelle: Array) -> void:
		liste = nouvelle
		change.emit()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Suivi des quêtes ===")
	_quetes = root.get_node("Joueur").quetes
	await _ouvrir("essai")
	await _vraie_quete()
	await _plusieurs()
	await _recharger()
	await _carte_de_jeu()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	if _scene != null:
		_scene.free()
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_suivi = _scene.get_node_or_null("SuiviQuetes")
	await _images(20)


func _vraie_quete() -> void:
	print("-- La quête de Maëlle --")
	_verifier(not _suivi.panneau.visible, "sans quête : rien")
	_quetes.accepter(QUETE)
	await _images(2)
	_verifier(_textes() == ["Trop de squelettes", "Squelettes tués 0/10"], "acceptée : %s" % [_textes()])
	_verifier(_ligne(1).scale == Vector2.ONE, "elle apparaît sans éclat")
	for i in 4:
		_quetes.noter_mort("squelette")
	_verifier(_textes()[1] == "Squelettes tués 4/10", "à jour dans l'instant : %s" % _textes()[1])
	await _images(3)
	_verifier(_ligne(1).scale.x > 1.05 and _ligne(1).get_theme_color("font_color") != Color.WHITE,
		"le compte avance : la ligne grossit, en doré (%.2f)" % _ligne(1).scale.x)
	await create_timer(SuiviQuetes.DUREE_ECLAT + 0.2).timeout
	_verifier(_ligne(1).scale.is_equal_approx(Vector2.ONE)
		and _ligne(1).get_theme_color("font_color").is_equal_approx(Color.WHITE), "puis redevient normale")
	for i in 6:
		_quetes.noter_mort("squelette")
	await create_timer(SuiviQuetes.DUREE_ECLAT + 0.2).timeout
	_verifier(_textes() == ["Trop de squelettes", "Squelettes tués 10/10", "Maëlle arrive : parle-lui"]
		and _ligne(1).get_theme_color("font_color").is_equal_approx(SuiviQuetes.COULEUR_ATTEINT)
		and _ligne(2).get_theme_color("font_color") == SuiviQuetes.COULEUR_ATTEINT, "atteint, en vert : %s" % [_textes()])
	var joueur: Node = root.get_node("Joueur")
	_quetes.rendre(QUETE, joueur.personnage, joueur.inventaire, "epee:legendaire")
	await _images(2)
	_verifier(not _suivi.panneau.visible, "rendue : plus rien")


func _plusieurs() -> void:
	print("-- Plusieurs suivis --")
	var primes := Primes.new()
	_suivi.ajouter_source(primes)
	_quetes.accepter(QUETE)
	for i in 10:
		_quetes.noter_mort("squelette")
	var liste: Array = []
	for i in 3:
		liste.append({"id": "prime_%d" % i, "titre": "Prime %d" % (i + 1), "suite": "Va voir le tableau",
			"objectifs": [{"texte": "Loups vaincus", "fait": 3, "total": 3}]})
	primes.montrer(liste)
	await _images(2)
	_verifier(_textes().size() == 9 and "Prime 2" in _textes() and not "Prime 3" in _textes(),
		"quatre suivis : trois montrés, les uns sous les autres")
	_verifier(_controles(_suivi).all(func(c: Control) -> bool: return c.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		and _suivi.layer < _scene.get_node("Hud").layer, "il ne prend pas la souris et passe sous les panneaux")
	var souris := InputEventMouseMotion.new()
	souris.position = _suivi.panneau.get_global_rect().get_center()
	root.push_input(souris, true)
	await _images(2)
	_verifier(root.gui_get_hovered_control() == null, "la souris le traverse")
	var barre := BarreBoss.new()
	_scene.add_child(barre)
	barre.definir("Cethiel", 10)
	barre.visible = true
	var cible: CanvasLayer = get_first_node_in_group("joueur").get_node("Ciblage")._cadre
	var vagues: Node = get_first_node_in_group("vagues")
	var butin: Node = _scene.get_node("ButinJoueur")
	var terminal: Node = root.get_node("Debug")._terminal
	for taille: Vector2i in TAILLES:
		root.size = taille
		cible.montrer("Cethiel", 50, 100)
		cible.message("Hors de portée", 60.0)
		vagues._annoncer("VAGUE 10")
		butin.message("Reçu : Bouclier rond (Légendaire)")
		for i in 8:
			terminal._ajouter(terminal.ONGLET_ASSISTANT, "claude", "Une ligne du chat, %d" % i)
		await _images(3)
		var hud: Node = _scene.get_node("Hud/Racine")
		var voisins := {
			"barre de boss": barre.cadre, "cible": cible.cadre, "message": cible.etiquette_message,
			"vague": vagues._titre, "butin": butin._messages, "chat": terminal._historique,
			"vie": hud.get_node("ZoneVitales/BarrePV"), "mana": hud.get_node("ZoneVitales/BarreMana"),
			"sorts": hud.get_node("BarreSorts"), "boutons": hud.get_node("BarreActions"),
			"minimap": _scene.get_node("Minimap/ZoneMinimap")}
		var absents := voisins.keys().filter(func(nom: String) -> bool:
			return not voisins[nom].is_visible_in_tree() or not voisins[nom].get_global_rect().has_area())
		_verifier(absents.is_empty(), "%s : tous les voisins sont à l'écran %s" % [taille, absents])
		var ici: Rect2 = _suivi.panneau.get_global_rect()
		var couverts := voisins.keys().filter(func(nom: String) -> bool:
			var zone: Rect2 = voisins[nom].get_global_rect()
			# « VAGUE n » et le chat prennent toute la largeur : seule compte leur hauteur ou leur texte.
			if nom == "vague":
				var mots: float = voisins[nom].get_minimum_size().x
				zone = Rect2(zone.get_center().x - mots / 2.0, zone.position.y, mots, zone.size.y)
			return zone.has_area() and ici.intersects(zone))
		_verifier(couverts.is_empty() and root.get_visible_rect().encloses(ici), "%s : rien de recouvert %s (%s)" % [taille, couverts, ici])
	barre.free()
	primes.montrer([])
	await _images(2)
	_verifier(_textes().size() == 3 and _suivi.panneau.size.y < 90.0, "il rapetisse avec sa liste (%.0f px)" % _suivi.panneau.size.y)


## Mort de la carte d'essai, ou partie relue : le suivi repart de ce qui est vrai.
func _recharger() -> void:
	print("-- Recharger --")
	var joueur: Node = root.get_node("Joueur")
	var partie: Dictionary = JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire()))
	joueur.charger_dictionnaire(partie)
	await _ouvrir("essai")
	_verifier(_textes().size() == 3 and _textes()[1] == "Squelettes tués 10/10", "partie relue : %s" % [_textes()])
	partie["quetes"] = {}
	joueur.charger_dictionnaire(partie)
	_verifier(not _suivi.panneau.visible, "quêtes remises à zéro : rien")


func _carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	await _ouvrir("jeu")
	_quetes.accepter(QUETE)
	for i in 10:
		_quetes.noter_mort("squelette")
	_verifier(_suivi == null, "pas de suivi")
	_verifier(_quetes.suivis()[0]["suite"] == "Va voir Maëlle", "là où Maëlle ne vient pas : « Va voir Maëlle »")


# --- Outils -------------------------------------------------------------------

func _ligne(numero: int) -> Label:
	return _suivi._liste.get_child(numero)


func _textes() -> Array:
	return _suivi._liste.get_children().map(func(l: Label) -> String: return l.text)


func _controles(noeud: Node) -> Array:
	return noeud.find_children("*", "Control", true, false)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
